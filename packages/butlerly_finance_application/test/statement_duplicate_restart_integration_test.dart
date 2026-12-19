import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;
import 'package:test/test.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'deferred statement duplicate can resume after restart and link explicitly',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butlerly-statement-duplicate-',
      );
      final path = '${directory.path}/butlerly.db';
      final schema = await File(
        '../butlerly_database/database/schema/v1.sql',
      ).readAsString();
      final now = DateTime.utc(2026, 9, 1);
      try {
        var database = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          schemaSql: schema,
        );
        await database.open();
        final evidence = SqliteEvidenceRepository(database);
        await evidence.save(
          EvidenceItem(
            id: EvidenceId('statement-evidence'),
            type: EvidenceType.document,
            originalName: 'statement.pdf',
            mediaType: 'application/pdf',
            provenance: Provenance(
              id: ProvenanceId('statement-provenance'),
              sourceType: ProvenanceSourceType.scan,
              capturedAt: now,
              originalRepresentation: 'statement.pdf',
            ),
            createdAt: now,
          ),
        );
        final transactions = SqliteTransactionRepository(database);
        await transactions.save(_transaction('existing'));
        await SqlitePaymentSourceRepository(database).save(
          PaymentSource(
            id: PaymentSourceId('source'),
            name: 'Sanitized account',
            type: PaymentSourceType.account,
          ),
        );
        final statements = SqliteStatementRepository(database);
        final groups = SqliteDuplicateCandidateGroupRepository(database);
        final statement = _statement();
        final row = _row();
        await statements.saveStatementWithRows(statement, [row]);
        await statements.assignPaymentSource(statement.id, 'source', now);
        final services = StatementServices(
          statements,
          transactions,
          statements,
          _Clock(now),
          duplicateGroups: groups,
          duplicateChecker: DuplicateTransactionChecker(transactions),
        );

        final imported = await services.importBatch(statement, [row], 'source');
        expect(imported, isA<ApplicationSuccess<StatementImportSummary>>());
        expect((await groups.list()).single.statementRows.single.rowId, row.id);
        final interruptedGroup = (await groups.list()).single;
        await groups.remove(interruptedGroup.id);
        expect((await groups.list()), isEmpty);
        expect(
          await services.reviewExceptions(),
          isA<ApplicationSuccess<List<StatementReviewException>>>(),
        );
        expect((await groups.list()).single.statementRows.single.rowId, row.id);
        final unresolved = (await statements.listRows(statement.id)).single;
        expect(
          await services.setDisposition(
            unresolved,
            StatementRowStatus.deferred,
          ),
          isA<ApplicationSuccess<void>>(),
        );
        await database.close();

        database = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          schemaSql: schema,
        );
        await database.open();
        addTearDown(database.close);
        final restartedStatements = SqliteStatementRepository(database);
        final restartedTransactions = SqliteTransactionRepository(database);
        final restartedGroups = SqliteDuplicateCandidateGroupRepository(
          database,
        );
        final restartedServices = StatementServices(
          restartedStatements,
          restartedTransactions,
          restartedStatements,
          _Clock(now.add(const Duration(minutes: 1))),
          duplicateGroups: restartedGroups,
          duplicateChecker: DuplicateTransactionChecker(restartedTransactions),
        );
        final restoredRow = (await restartedStatements.listRows(
          statement.id,
        )).single;
        expect(restoredRow.status, StatementRowStatus.deferred);
        expect(restoredRow.originalText, row.originalText);
        final exceptions = await restartedServices.reviewExceptions();
        expect(
          (exceptions as ApplicationSuccess<List<StatementReviewException>>)
              .value
              .single
              .rowId,
          row.id,
        );
        expect(
          await restartedServices.setDisposition(
            restoredRow,
            StatementRowStatus.unresolved,
          ),
          isA<ApplicationSuccess<void>>(),
        );
        final reopened = (await restartedStatements.listRows(
          statement.id,
        )).single;
        expect(
          await restartedServices.link(reopened, 'existing'),
          isA<ApplicationSuccess<void>>(),
        );
        expect(
          (await restartedStatements.listRows(statement.id)).single.status,
          StatementRowStatus.linked,
        );
        expect(await restartedGroups.list(), isEmpty);

        final duplicate = _transaction('suppressed');
        await restartedTransactions.save(duplicate);
        final key = DuplicateTransactionKey.fromTransaction(duplicate)!;
        final existingId = TransactionId('existing');
        await restartedGroups.save(
          DuplicateCandidateGroup(
            id: 'duplicate:${key.canonical}',
            transactionIds: [existingId, duplicate.id],
            duplicateKey: key,
            status: DuplicateCandidateGroupStatus.consolidated,
            selectedTransactionId: existingId,
            createdAt: now,
            updatedAt: now,
          ),
        );
        StatementRow extraRow(String id, int position) => StatementRow(
          id: id,
          statementId: statement.id,
          position: position,
          originalText: 'Merchant 25 USD',
          description: 'Merchant',
          transactionDate: DateTime.utc(2026, 9, 1),
          amount: '25',
          currency: 'USD',
          direction: 'expense',
          status: StatementRowStatus.pending,
          createdAt: now,
          updatedAt: now,
        );
        final distinct = extraRow('distinct', 1);
        await restartedStatements.saveRows([distinct]);
        final saved = await restartedServices.save(
          distinct,
          'source',
          allowCreateNew: true,
        );
        final distinctId =
            (saved as ApplicationSuccess<TransactionDto>).value.id;
        final later = extraRow('later', 2);
        await restartedStatements.saveRows([later]);
        final preview = await restartedServices.assessMatches([
          later,
        ], 'source');
        final reviewed =
            (preview
                    as ApplicationSuccess<
                      Map<String, StatementMatchAssessment>
                    >)
                .value;
        final processed = await restartedServices.importBatch(
          statement,
          [later],
          'source',
          reviewedMatches: reviewed,
        );
        expect(processed, isA<ApplicationSuccess<StatementImportSummary>>());
        final preserved = (await restartedGroups.list()).single;
        expect(preserved.status, DuplicateCandidateGroupStatus.consolidated);
        expect(preserved.selectedTransactionId, existingId);
        expect(
          preserved.transactionIds,
          unorderedEquals([existingId, duplicate.id]),
        );
        expect(
          preserved.statementRows.single.candidateTransactionIds,
          contains(TransactionId(distinctId)),
        );
        await restartedGroups.save(
          DuplicateCandidateGroup(
            id: preserved.id,
            transactionIds: preserved.transactionIds,
            duplicateKey: preserved.duplicateKey,
            status: preserved.status,
            selectedTransactionId: preserved.selectedTransactionId,
            statementRows: [
              ...preserved.statementRows,
              DuplicateCandidateStatementRow(
                statementId: statement.id,
                rowId: row.id,
              ),
            ],
            createdAt: preserved.createdAt,
            updatedAt: preserved.updatedAt,
          ),
        );
        final visible = await ListDuplicateCandidateGroups(
          restartedGroups,
          statements: restartedStatements,
        )();
        expect(
          (visible as ApplicationSuccess<List<DuplicateCandidateGroup>>)
              .value
              .single
              .statementRows
              .single
              .rowId,
          later.id,
        );
        expect(
          await restartedServices.setDisposition(
            row,
            StatementRowStatus.deferred,
          ),
          isA<ApplicationFailure<void>>(),
        );
        expect(
          (await restartedStatements.listRows(
            statement.id,
          )).singleWhere((value) => value.id == row.id).transactionId,
          'existing',
        );
      } finally {
        await Directory(directory.path).delete(recursive: true);
      }
    },
  );

  test(
    'SQLite retry preserves corrections on an unresolved duplicate row',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butlerly-statement-retry-',
      );
      final path = '${directory.path}/butlerly.db';
      final schema = await File(
        '../butlerly_database/database/schema/v1.sql',
      ).readAsString();
      final now = DateTime.utc(2026, 9, 1);
      try {
        var database = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          schemaSql: schema,
        );
        await database.open();
        final evidence = SqliteEvidenceRepository(database);
        await evidence.save(
          EvidenceItem(
            id: EvidenceId('statement-evidence'),
            type: EvidenceType.document,
            originalName: 'statement.pdf',
            mediaType: 'application/pdf',
            provenance: Provenance(
              id: ProvenanceId('statement-retry-provenance'),
              sourceType: ProvenanceSourceType.scan,
              capturedAt: now,
              originalRepresentation: 'statement.pdf',
            ),
            createdAt: now,
          ),
        );
        final transactions = SqliteTransactionRepository(database);
        await transactions.save(_transaction('retry-existing'));
        final statements = SqliteStatementRepository(database);
        final groups = SqliteDuplicateCandidateGroupRepository(database);
        final statement = _statement();
        final row = _row();
        await statements.saveStatementWithRows(statement, [row]);
        final services = StatementServices(
          statements,
          transactions,
          statements,
          _Clock(now),
          duplicateGroups: groups,
          duplicateChecker: DuplicateTransactionChecker(transactions),
        );

        final first = await services.importBatch(statement, [row], 'source');
        expect(
          (first as ApplicationSuccess<StatementImportSummary>)
              .value
              .possibleDuplicates,
          1,
        );
        final pending = (await statements.listRows(statement.id)).single;
        final corrected = StatementRow(
          id: pending.id,
          statementId: pending.statementId,
          position: pending.position,
          originalText: pending.originalText,
          transactionDate: pending.transactionDate,
          description: 'Corrected persisted merchant',
          amount: pending.amount,
          currency: pending.currency,
          direction: pending.direction,
          confidence: pending.confidence,
          sourceContext: 'User correction survives retry',
          status: StatementRowStatus.unresolved,
          reviewReason: pending.reviewReason,
          createdAt: pending.createdAt,
          updatedAt: pending.updatedAt.add(const Duration(seconds: 1)),
        );
        expect(
          await services.correct(corrected),
          isA<ApplicationSuccess<void>>(),
        );

        final retry = await services.importBatch(statement, [row], 'source');
        expect(
          (retry as ApplicationSuccess<StatementImportSummary>)
              .value
              .possibleDuplicates,
          1,
        );
        final persisted = (await statements.listRows(statement.id)).single;
        expect(persisted.description, 'Corrected persisted merchant');
        expect(persisted.sourceContext, 'User correction survives retry');

        await database.close();
        database = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          schemaSql: schema,
        );
        await database.open();
        addTearDown(database.close);
        final restartedRows = await SqliteStatementRepository(
          database,
        ).listRows(statement.id);
        expect(
          restartedRows.single.description,
          'Corrected persisted merchant',
        );
        expect(
          restartedRows.single.sourceContext,
          'User correction survives retry',
        );
      } finally {
        await Directory(directory.path).delete(recursive: true);
      }
    },
  );
  test(
    'card and funding statements share one settlement across reload',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'statement-settlement-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/butlerly.db';
      final schema = await File(
        '../butlerly_database/database/schema/v1.sql',
      ).readAsString();
      final now = DateTime.utc(2026, 11, 19);
      final migrations = parseDeploymentMigrations(
        await File(
          '../butlerly_database/database/migrations/deployment.sql',
        ).readAsString(),
      );
      Future<ButlerlyDatabase> open({
        int version = ButlerlyDatabase.databaseVersion,
      }) async {
        final database = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          targetVersion: version,
          schemaSql: version == 19
              ? schema.replaceFirst(
                  '      funding_payment_source_id TEXT REFERENCES payment_sources(id) ON DELETE SET NULL,\n',
                  '',
                )
              : schema,
          migrations: migrations,
        );
        await database.open();
        return database;
      }

      StatementServices service(ButlerlyDatabase database) {
        final statements = SqliteStatementRepository(database);
        final transactions = SqliteTransactionRepository(database);
        return StatementServices(
          statements,
          transactions,
          statements,
          _Clock(now),
          duplicateGroups: SqliteDuplicateCandidateGroupRepository(database),
          duplicateChecker: DuplicateTransactionChecker(transactions),
          paymentSources: SqlitePaymentSourceRepository(database),
          paymentSettlements: SqlitePaymentSettlementRepository(database),
        );
      }

      FinancialStatement record(String id, String source) => FinancialStatement(
        id: id,
        paymentSourceId: source,
        evidenceId: '$id-evidence',
        status: StatementStatus.ready,
        createdAt: now,
        updatedAt: now,
      );
      StatementRow payment(
        FinancialStatement statement,
        DateTime date, {
        StatementRowKind kind = StatementRowKind.payment,
        DateTime? transactionDate,
        StatementRowStatus status = StatementRowStatus.unresolved,
        String? sourceReferenceId,
      }) => StatementRow(
        id: '${statement.id}-payment',
        statementId: statement.id,
        position: 0,
        originalText: 'Synthetic card payment',
        transactionDate: transactionDate,
        postingDate: date,
        amount: '542.90',
        currency: 'USD',
        direction: 'transfer',
        kind: kind,
        status: status,
        sourceReferenceId: sourceReferenceId,
        createdAt: now,
        updatedAt: now,
      );

      final cardStatement = record('card-statement', 'card');
      final bankStatement = record('bank-statement', 'bank');
      final cardRow = payment(
        cardStatement,
        DateTime(2026, 11, 15),
        kind: StatementRowKind.other,
        transactionDate: DateTime(2026, 11, 1),
      );
      final bankRow = payment(
        bankStatement,
        DateTime(2026, 11, 17),
        transactionDate: DateTime(2026, 11, 1),
      );
      final distinctStatement = record('distinct-card-statement', 'card');
      final distinctRow = payment(distinctStatement, DateTime(2026, 11, 16));
      final otherFundingRows = <(FinancialStatement, StatementRow)>[];
      var database = await open(version: 19);
      try {
        final sources = SqlitePaymentSourceRepository(database);
        await sources.save(
          PaymentSource(
            id: PaymentSourceId('card'),
            name: 'Example card',
            type: PaymentSourceType.card,
          ),
        );
        await sources.save(
          PaymentSource(
            id: PaymentSourceId('bank'),
            name: 'Example checking',
            type: PaymentSourceType.account,
          ),
        );
        for (final type in PaymentSourceType.values.where(
          (type) =>
              type != PaymentSourceType.account &&
              type != PaymentSourceType.card,
        )) {
          await sources.save(
            PaymentSource(
              id: PaymentSourceId(type.name),
              name: type.name,
              type: type,
            ),
          );
          final statement = record('${type.name}-statement', type.name);
          otherFundingRows.add((
            statement,
            payment(statement, DateTime(2026, 11, 17)),
          ));
        }
        for (final (statement, row) in [
          (cardStatement, cardRow),
          (bankStatement, bankRow),
          (distinctStatement, distinctRow),
          ...otherFundingRows,
        ]) {
          await SqliteEvidenceRepository(database).save(
            EvidenceItem(
              id: EvidenceId(statement.evidenceId),
              type: EvidenceType.document,
              originalName: 'synthetic.pdf',
              mediaType: 'application/pdf',
              provenance: Provenance(
                id: ProvenanceId('${statement.id}-provenance'),
                sourceType: ProvenanceSourceType.scan,
                capturedAt: now,
                originalRepresentation: 'Synthetic evidence',
              ),
              createdAt: now,
            ),
          );
          await SqliteStatementRepository(
            database,
          ).saveStatementWithRows(statement, [row]);
        }
        await database.close();
        database = await open();
        final before = service(database);
        final loadedCardRows =
            await before.rows(cardStatement.id)
                as ApplicationSuccess<List<StatementRow>>;
        expect(loadedCardRows.value.single.kind, StatementRowKind.payment);
        final batch = await before.importBatch(cardStatement, [
          cardRow,
        ], 'card');
        expect(
          (batch as ApplicationSuccess<StatementImportSummary>).value.imported,
          0,
        );
        expect(
          (await before.rows(cardStatement.id)
                  as ApplicationSuccess<List<StatementRow>>)
              .value
              .single
              .status,
          StatementRowStatus.unresolved,
        );
        expect(
          await before.settlePayment(
            statementId: cardStatement.id,
            rowId: cardRow.id,
            statementSourceId: 'card',
            receivingCardId: 'card',
            periodStart: '2026-09-20',
            periodEnd: '2026-10-19',
          ),
          isA<ApplicationFailure<void>>(),
        );
        expect(
          await before.settlePayment(
            statementId: cardStatement.id,
            rowId: cardRow.id,
            statementSourceId: 'card',
            receivingCardId: 'card',
            fundingSourceId: 'bank',
            periodStart: '2026-09-20',
            periodEnd: '2026-10-19',
          ),
          isA<ApplicationSuccess<void>>(),
        );

        for (final unsupportedFunding in [
          'debitCard',
          'cash',
          'wallet',
          'other',
        ]) {
          expect(
            await before.settlePayment(
              statementId: distinctStatement.id,
              rowId: distinctRow.id,
              statementSourceId: 'card',
              receivingCardId: 'card',
              fundingSourceId: unsupportedFunding,
              confirmDistinctPayment: true,
              periodStart: '2026-09-20',
              periodEnd: '2026-10-19',
            ),
            isA<ApplicationFailure<void>>(),
            reason: '$unsupportedFunding cannot be a bank funding source',
          );
        }
        for (final (statement, row) in otherFundingRows) {
          final sourceId = statement.paymentSourceId!;
          expect(
            await before.settlePayment(
              statementId: statement.id,
              rowId: row.id,
              statementSourceId: sourceId,
              receivingCardId: 'card',
              fundingSourceId: sourceId,
              periodStart: '2026-09-20',
              periodEnd: '2026-10-19',
            ),
            isA<ApplicationFailure<void>>(),
            reason: '$sourceId cannot be treated as a bank statement',
          );
        }

        await database.close();
        database = await open();
        final after = service(database);
        final matches = await after.matchingSettlements(bankRow, 'card');
        final existing =
            (matches as ApplicationSuccess<List<PaymentSettlementDto>>)
                .value
                .single;
        expect(existing.fundingPaymentSourceId, 'bank');
        for (final (_, row) in otherFundingRows) {
          final candidates = await after.matchingSettlements(row, 'card');
          expect(
            (candidates as ApplicationSuccess<List<PaymentSettlementDto>>)
                .value,
            isEmpty,
          );
        }
        expect(
          await after.setDisposition(bankRow, StatementRowStatus.deferred),
          isA<ApplicationSuccess<void>>(),
        );
        expect(
          await after.settlePayment(
            statementId: bankStatement.id,
            rowId: bankRow.id,
            statementSourceId: 'bank',
            receivingCardId: 'card',
            fundingSourceId: 'bank',
            periodStart: '2026-09-20',
            periodEnd: '2026-10-19',
          ),
          isA<ApplicationFailure<void>>(),
        );
        expect(
          await after.settlePayment(
            statementId: bankStatement.id,
            rowId: bankRow.id,
            statementSourceId: 'bank',
            receivingCardId: 'card',
            fundingSourceId: 'bank',
            existingSettlementId: existing.id,
          ),
          isA<ApplicationSuccess<void>>(),
        );

        await database.close();
        database = await open();
        final value = (await SqlitePaymentSettlementRepository(
          database,
        ).listAll()).single;
        expect(value.payment.amount, DecimalValue.parse('542.90'));
        expect(value.paymentSourceId.value, 'card');
        expect(value.fundingPaymentSourceId?.value, 'bank');
        expect(value.paymentDate, '2026-11-15');
        expect(await SqliteTransactionRepository(database).listAll(), isEmpty);
        final statements = SqliteStatementRepository(database);
        for (final statement in [cardStatement, bankStatement]) {
          final row = (await statements.listRows(statement.id)).single;
          expect(row.status, StatementRowStatus.settled);
          expect(row.sourceReferenceId, 'payment-settlement:${existing.id}');
          expect(row.transactionDate, DateTime(2026, 11, 1));
          expect(row.postingDate, isNotNull);
        }
        final paymentRepository = SqlitePaymentSettlementRepository(database);
        final paymentService = service(database);
        final duplicateCardStatement = record(
          'duplicate-card-statement',
          'card',
        );
        final duplicateCardRow = payment(
          duplicateCardStatement,
          DateTime(2026, 11, 15),
        );
        final duplicateBankStatement = record(
          'duplicate-bank-statement',
          'bank',
        );
        final duplicateBankRow = payment(
          duplicateBankStatement,
          DateTime(2026, 11, 17),
        );
        for (final statement in [
          duplicateCardStatement,
          duplicateBankStatement,
        ]) {
          await SqliteEvidenceRepository(database).save(
            EvidenceItem(
              id: EvidenceId(statement.evidenceId),
              type: EvidenceType.document,
              originalName: 'synthetic.pdf',
              mediaType: 'application/pdf',
              provenance: Provenance(
                id: ProvenanceId('${statement.id}-provenance'),
                sourceType: ProvenanceSourceType.scan,
                capturedAt: now,
                originalRepresentation: 'Synthetic evidence',
              ),
              createdAt: now,
            ),
          );
        }
        await statements.saveStatementWithRows(duplicateCardStatement, [
          duplicateCardRow,
        ]);
        await statements.saveStatementWithRows(duplicateBankStatement, [
          duplicateBankRow,
        ]);
        for (final (statement, row) in [
          (duplicateCardStatement, duplicateCardRow),
          (duplicateBankStatement, duplicateBankRow),
        ]) {
          expect(
            await paymentService.hasOccupiedMatchingSettlement(row, 'card'),
            isA<ApplicationSuccess<bool>>().having(
              (result) => result.value,
              'occupied match',
              isTrue,
            ),
          );
          final matches = await paymentService.matchingSettlements(row, 'card');
          expect(
            (matches as ApplicationSuccess<List<PaymentSettlementDto>>).value,
            isEmpty,
            reason: 'A linked settlement is already occupied for this side.',
          );
          expect(
            await paymentService.settlePayment(
              statementId: statement.id,
              rowId: row.id,
              statementSourceId: statement.paymentSourceId!,
              receivingCardId: 'card',
              fundingSourceId: 'bank',
              existingSettlementId: existing.id,
            ),
            isA<ApplicationFailure<void>>(),
          );
          await expectLater(
            statements.updateRow(
              payment(
                statement,
                row.postingDate!,
                status: StatementRowStatus.settled,
                sourceReferenceId: 'payment-settlement:${existing.id}',
              ),
            ),
            throwsA(isA<RepositoryException>()),
          );
        }
        expect(
          await paymentService.settlePayment(
            statementId: distinctStatement.id,
            rowId: distinctRow.id,
            statementSourceId: 'card',
            receivingCardId: 'card',
            fundingSourceId: 'bank',
            periodStart: '2026-09-20',
            periodEnd: '2026-10-19',
          ),
          isA<ApplicationFailure<void>>(),
        );
        expect(
          await paymentService.settlePayment(
            statementId: distinctStatement.id,
            rowId: distinctRow.id,
            statementSourceId: 'card',
            receivingCardId: 'card',
            fundingSourceId: 'bank',
            confirmDistinctPayment: true,
            periodStart: '2026-09-20',
            periodEnd: '2026-10-19',
          ),
          isA<ApplicationSuccess<void>>(),
        );
        expect(await paymentRepository.listAll(), hasLength(2));
        await expectLater(
          paymentRepository.save(
            PaymentSettlement(
              id: value.id,
              paymentSourceId: value.paymentSourceId,
              fundingPaymentSourceId: value.fundingPaymentSourceId,
              payment: Money(
                amount: DecimalValue.parse('100'),
                currency: CurrencyCode('USD'),
              ),
              paymentDate: value.paymentDate,
              periodStart: value.periodStart,
              periodEnd: value.periodEnd,
              status: value.status,
              createdAt: value.createdAt,
              updatedAt: value.updatedAt,
            ),
          ),
          throwsA(isA<RepositoryException>()),
        );
        await expectLater(
          statements.assignPaymentSource(cardStatement.id, 'bank', now),
          throwsA(isA<RepositoryException>()),
        );
        expect(
          (await statements.findStatement(cardStatement.id))!.paymentSourceId,
          'card',
        );
        final sourceRepository = SqlitePaymentSourceRepository(database);
        await expectLater(
          sourceRepository.save(
            PaymentSource(
              id: PaymentSourceId('card'),
              name: 'Example card',
              type: PaymentSourceType.account,
            ),
          ),
          throwsA(isA<RepositoryException>()),
        );
        expect(
          (await sourceRepository.findById(PaymentSourceId('card')))!.type,
          PaymentSourceType.card,
        );
        // A processed statement can now be deleted independently, but
        // retain it here to exercise the existing settlement correction flow.
        expect(await statements.canDeleteStatement(cardStatement.id), isTrue);
        expect(
          await service(database).unlinkPayment(cardStatement.id, cardRow.id),
          isA<ApplicationSuccess<void>>(),
        );
        final preview = (await statements.listRows(cardStatement.id)).single;
        final correction = StatementRow(
          id: preview.id,
          statementId: preview.statementId,
          position: preview.position,
          originalText: preview.originalText,
          transactionDate: preview.transactionDate,
          postingDate: preview.postingDate,
          description: preview.description,
          amount: '515.25',
          currency: preview.currency,
          direction: preview.direction,
          kind: preview.kind,
          status: StatementRowStatus.unresolved,
          createdAt: preview.createdAt,
          updatedAt: preview.updatedAt.add(const Duration(seconds: 1)),
        );
        expect(
          await service(database).correct(correction),
          isA<ApplicationSuccess<void>>(),
        );
        await database.close();
        database = await open();
        final retry = service(database);
        expect(
          await retry.settlePayment(
            statementId: cardStatement.id,
            rowId: cardRow.id,
            statementSourceId: 'card',
            receivingCardId: 'card',
            fundingSourceId: 'bank',
            confirmDistinctPayment: true,
            periodStart: value.periodStart,
            periodEnd: value.periodEnd,
          ),
          isA<ApplicationSuccess<void>>(),
        );
        final restartedPayments = SqlitePaymentSettlementRepository(database);
        expect(
          (await restartedPayments.findById(value.id))!.payment.amount,
          DecimalValue.parse('542.90'),
        );
        expect(await restartedPayments.listAll(), hasLength(3));
        final occupied = (await restartedPayments.listAll()).singleWhere(
          (settlement) =>
              settlement.payment.amount == DecimalValue.parse('515.25'),
        );
        final additional = StatementRow(
          id: 'another-payment-on-card-statement',
          statementId: cardStatement.id,
          position: 1,
          originalText: 'Second payment, same amount',
          postingDate: correction.postingDate,
          amount: correction.amount,
          currency: 'USD',
          direction: 'transfer',
          kind: StatementRowKind.payment,
          status: StatementRowStatus.pending,
          createdAt: now,
          updatedAt: now,
        );
        await SqliteStatementRepository(database).saveRows([additional]);
        final candidates = await retry.matchingSettlements(additional, 'card');
        expect(
          (candidates as ApplicationSuccess<List<PaymentSettlementDto>>).value,
          isEmpty,
        );
        expect(
          await retry.settlePayment(
            statementId: cardStatement.id,
            rowId: additional.id,
            statementSourceId: 'card',
            receivingCardId: 'card',
            fundingSourceId: 'bank',
            existingSettlementId: occupied.id.value,
          ),
          isA<ApplicationFailure<void>>(),
        );

        expect(
          await retry.unlinkPayment(cardStatement.id, cardRow.id),
          isA<ApplicationSuccess<void>>(),
        );
        final restartedStatements = SqliteStatementRepository(database);
        expect(
          await restartedStatements.canDeleteStatement(cardStatement.id),
          isTrue,
        );
        await SqlitePaymentSettlementRepository(database).remove(value.id);
        for (final statement in [cardStatement, bankStatement]) {
          final reopened = (await restartedStatements.listRows(
            statement.id,
          )).singleWhere((row) => row.position == 0);
          expect(reopened.status, StatementRowStatus.unresolved);
          expect(reopened.sourceReferenceId, isNull);
          expect(
            (await restartedStatements.findStatement(statement.id))!.status,
            StatementStatus.ready,
          );
        }
      } finally {
        await database.close();
      }
    },
  );
  test(
    'production catalog resolves statement descriptors without store identities',
    () async {
      final schema = await File(
        '../butlerly_database/database/schema/v1.sql',
      ).readAsString();
      final catalog = await File(
        '../butlerly_database/database/seed/catalog.sql',
      ).readAsString();
      final database = ButlerlyDatabase(
        factory: databaseFactoryFfi,
        path: ':memory:',
        schemaSql: schema,
        seedSql: [catalog],
      );
      await database.open();
      addTearDown(database.close);
      final merchants = SqliteMerchantRepository(database);
      final classify = ProposeTransactionClassification(
        SqliteTransactionRepository(database),
        merchants,
      );
      for (final (descriptor, merchantId) in [
        ('7-ELEVEN 14315 EXAMPLE CITY', 'merchant.7_eleven'),
        ('AMZN MKTP US', 'merchant.amazon'),
        ('ATT MOBILITY', 'merchant.att_wireless'),
        ('SAFEWAY #1682 EXAMPLE CITY', 'merchant.safeway'),
        ('THE HOME DEPOT 6603 EXAMPLE CITY', 'merchant.home_depot'),
        ('COSTCO WHSE #0143 EXAMPLE CITY', 'merchant.costco'),
        ('COSTCO GAS #0147', 'merchant.costco_gas'),
        ('STAR BUCKS', 'merchant.starbucks'),
        ('USPS PO 123456 EXAMPLE CITY', 'merchant.usps'),
        ('OPENAI *CHATGPT SUBSCR', 'merchant.openai_chatgpt'),
        ('APPLE.COM/BILL', 'merchant.apple'),
      ]) {
        final proposal =
            (await classify(description: descriptor)
                    as ApplicationSuccess<ClassificationProposal>)
                .value;
        expect(proposal.merchantId?.value, merchantId, reason: descriptor);
        if (merchantId == 'merchant.apple' ||
            merchantId == 'merchant.7_eleven') {
          expect(
            proposal.categoryId,
            CategoryId('category.uncategorized'),
            reason: descriptor,
          );
        }
      }
      final broad = await merchants.findById(MerchantId('merchant.costco'));
      final specific = await merchants.findById(
        MerchantId('merchant.costco_gas'),
      );
      expect(broad?.name, 'Costco');
      expect(specific?.name, 'Costco Gas');
    },
  );

  test(
    'statement workflow persists packaged-catalog recognition through restart and import',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butlerly-statement-merchant-',
      );
      final path = '${directory.path}/butlerly.db';
      final schema = await File(
        '../butlerly_database/database/schema/v1.sql',
      ).readAsString();
      final catalog = await File(
        '../butlerly_database/database/seed/catalog.sql',
      ).readAsString();
      final now = DateTime.utc(2026, 12, 1, 12);
      ButlerlyDatabase? database;
      try {
        database = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          schemaSql: schema,
          seedSql: [catalog],
        );
        await database.open();
        await SqliteEvidenceRepository(database).save(
          EvidenceItem(
            id: EvidenceId('merchant-statement-evidence'),
            type: EvidenceType.document,
            originalName: 'statement.pdf',
            mediaType: 'application/pdf',
            provenance: Provenance(
              id: ProvenanceId('merchant-statement-provenance'),
              sourceType: ProvenanceSourceType.scan,
              capturedAt: now,
              originalRepresentation: 'synthetic statement',
            ),
            createdAt: now,
          ),
        );
        await SqlitePaymentSourceRepository(database).save(
          PaymentSource(
            id: PaymentSourceId('merchant-source'),
            name: 'Synthetic account',
            type: PaymentSourceType.account,
          ),
        );
        final statements = SqliteStatementRepository(database);
        final transactions = SqliteTransactionRepository(database);
        final groups = SqliteDuplicateCandidateGroupRepository(database);
        final services = StatementServices(
          statements,
          transactions,
          statements,
          _Clock(now),
          merchants: SqliteMerchantRepository(database),
          merchantAliases: SqliteMerchantAliasRepository(database),
          duplicateGroups: groups,
          duplicateChecker: DuplicateTransactionChecker(transactions),
          classifier: ProposeTransactionClassification(
            transactions,
            SqliteMerchantRepository(database),
          ),
        );
        final statement = FinancialStatement(
          id: 'merchant-statement',
          evidenceId: 'merchant-statement-evidence',
          paymentSourceId: 'merchant-source',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        );
        StatementRow row(String id, String descriptor, int position) =>
            StatementRow(
              id: id,
              statementId: statement.id,
              position: position,
              originalText: '12/01 $descriptor 12.34 USD',
              transactionDate: DateTime.utc(2026, 12, 1),
              description: descriptor,
              merchantDescriptor: descriptor,
              amount: '12.34',
              currency: 'USD',
              direction: TransactionDirection.expense.name,
              status: StatementRowStatus.pending,
              createdAt: now,
              updatedAt: now,
            );
        final rows = [
          row('seven-row', '7-ELEVEN 14315', 0),
          row('costco-row', 'COSTCO WHSE #0147', 1),
          row('costco-gas-row', 'COSTCO GAS #0147', 2),
          row('unknown-row', 'LOCAL CORNER XYZ 9876', 3),
          row('explicit-clear-row', '7-ELEVEN 9999', 4),
        ];

        expect(
          await services.create(statement, rows),
          isA<ApplicationSuccess<void>>(),
        );
        expect(
          {
            for (final value in await statements.listRows(statement.id))
              value.id: value.merchantId,
          },
          {
            'seven-row': 'merchant.7_eleven',
            'costco-row': 'merchant.costco',
            'costco-gas-row': 'merchant.costco_gas',
            'unknown-row': null,
            'explicit-clear-row': 'merchant.7_eleven',
          },
        );
        final unknown = (await statements.listRows(
          statement.id,
        )).singleWhere((value) => value.id == 'unknown-row');
        expect(
          await services.correctAndRememberMerchant(
            StatementRow(
              id: unknown.id,
              statementId: unknown.statementId,
              position: unknown.position,
              originalText: unknown.originalText,
              transactionDate: unknown.transactionDate,
              description: unknown.description,
              merchantDescriptor: unknown.merchantDescriptor,
              amount: unknown.amount,
              currency: unknown.currency,
              direction: unknown.direction,
              kind: unknown.kind,
              confidence: unknown.confidence,
              sourceContext: unknown.sourceContext,
              status: unknown.status,
              merchantId: 'merchant.starbucks',
              dispositionReason: 'userCorrected',
              createdAt: unknown.createdAt,
              updatedAt: now.add(const Duration(seconds: 1)),
            ),
            rememberMapping: true,
            expectedUpdatedAt: unknown.updatedAt,
          ),
          isA<ApplicationSuccess<void>>(),
        );
        final clear = (await statements.listRows(
          statement.id,
        )).singleWhere((value) => value.id == 'explicit-clear-row');
        expect(
          await services.correctAndRememberMerchant(
            StatementRow(
              id: clear.id,
              statementId: clear.statementId,
              position: clear.position,
              originalText: clear.originalText,
              transactionDate: clear.transactionDate,
              postingDate: clear.postingDate,
              description: clear.description,
              merchantDescriptor: clear.merchantDescriptor,
              amount: clear.amount,
              currency: clear.currency,
              direction: clear.direction,
              kind: clear.kind,
              confidence: clear.confidence,
              sourceContext:
                  'Local extraction; merchantExplicitlyCleared; user corrected',
              status: clear.status,
              categoryId: clear.categoryId,
              subcategoryId: clear.subcategoryId,
              tagIds: clear.tagIds,
              paymentSourceId: clear.paymentSourceId,
              sourceReferenceId: clear.sourceReferenceId,
              reviewReason: clear.reviewReason,
              dispositionReason: 'userCorrected',
              createdAt: clear.createdAt,
              updatedAt: now.add(const Duration(seconds: 2)),
            ),
            rememberMapping: false,
            expectedUpdatedAt: clear.updatedAt,
          ),
          isA<ApplicationSuccess<void>>(),
        );
        await database.close();

        database = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          schemaSql: schema,
          seedSql: [catalog],
        );
        await database.open();
        final restartedStatements = SqliteStatementRepository(database);
        final restartedTransactions = SqliteTransactionRepository(database);
        final restartedGroups = SqliteDuplicateCandidateGroupRepository(
          database,
        );
        final restartedMerchants = SqliteMerchantRepository(database);
        final restartedServices = StatementServices(
          restartedStatements,
          restartedTransactions,
          restartedStatements,
          _Clock(now.add(const Duration(minutes: 1))),
          merchants: restartedMerchants,
          merchantAliases: SqliteMerchantAliasRepository(database),
          duplicateGroups: restartedGroups,
          duplicateChecker: DuplicateTransactionChecker(restartedTransactions),
          classifier: ProposeTransactionClassification(
            restartedTransactions,
            restartedMerchants,
          ),
        );
        final reopened =
            (await restartedServices.rows(statement.id)
                    as ApplicationSuccess<List<StatementRow>>)
                .value;
        expect(
          reopened.singleWhere((value) => value.id == 'seven-row').merchantId,
          'merchant.7_eleven',
        );
        expect(
          reopened
              .singleWhere((value) => value.id == 'explicit-clear-row')
              .merchantId,
          isNull,
        );
        expect(
          (await restartedServices.rows(statement.id)
                  as ApplicationSuccess<List<StatementRow>>)
              .value
              .singleWhere((value) => value.id == 'explicit-clear-row')
              .merchantId,
          isNull,
        );
        final repeated = row(
          'repeated-unknown-row',
          'LOCAL CORNER XYZ 9876',
          5,
        );
        expect(
          await restartedServices.addRows([repeated]),
          isA<ApplicationSuccess<void>>(),
        );
        expect(
          (await restartedStatements.listRows(
            statement.id,
          )).singleWhere((value) => value.id == repeated.id).merchantId,
          'merchant.starbucks',
        );
        final imported = await restartedServices.save(
          reopened.singleWhere((value) => value.id == 'seven-row'),
          'merchant-source',
          allowCreateNew: true,
        );
        expect(imported, isA<ApplicationSuccess<TransactionDto>>());
        expect(
          (await restartedTransactions.listAll()).single.merchantId?.value,
          'merchant.7_eleven',
        );
        expect(
          (await restartedStatements.listRows(
            statement.id,
          )).singleWhere((value) => value.id == 'seven-row').originalText,
          '12/01 7-ELEVEN 14315 12.34 USD',
        );
      } finally {
        await database?.close();
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'confirmed mapping survives four corrections across distinct rows',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butlerly-repeat-learn-',
      );
      final now = DateTime.utc(2026, 12, 17);
      final database = ButlerlyDatabase(
        factory: databaseFactoryFfi,
        path: '${directory.path}/butlerly.db',
        schemaSql: await File(
          '../butlerly_database/database/schema/v1.sql',
        ).readAsString(),
      );
      addTearDown(() async {
        await database.close();
        await directory.delete(recursive: true);
      });
      await database.open();
      final source = PaymentSourceId('card-repeat');
      final alpha = MerchantId('alpha');
      final beta = MerchantId('beta');
      final merchants = SqliteMerchantRepository(database);
      final aliases = SqliteMerchantAliasRepository(database);
      final patterns = SqliteMerchantNormalizationPatternRepository(database);
      final statements = SqliteStatementRepository(database);
      final transactions = SqliteTransactionRepository(database);
      final groups = SqliteDuplicateCandidateGroupRepository(database);
      final sources = SqlitePaymentSourceRepository(database);
      for (final owner in [alpha, beta]) {
        await merchants.save(Merchant(id: owner, name: owner.value));
      }
      await sources.save(
        PaymentSource(id: source, name: 'Card', type: PaymentSourceType.card),
      );
      await SqliteEvidenceRepository(database).save(
        EvidenceItem(
          id: EvidenceId('repeat-evidence'),
          type: EvidenceType.document,
          originalName: 'statement.pdf',
          mediaType: 'application/pdf',
          provenance: Provenance(
            id: ProvenanceId('repeat-provenance'),
            sourceType: ProvenanceSourceType.scan,
            capturedAt: now,
            originalRepresentation: 'statement.pdf',
          ),
          createdAt: now,
        ),
      );
      final statement = FinancialStatement(
        id: 'repeat-statement',
        evidenceId: 'repeat-evidence',
        paymentSourceId: source.value,
        status: StatementStatus.ready,
        createdAt: now,
        updatedAt: now,
      );
      final legacy = MerchantAlias(
        id: MerchantAliasId('statement-alias.legacy-row.alpha'),
        merchantId: alpha,
        alias: 'COSTCO WHSE #0147',
        paymentSourceId: source,
        provenance: MerchantAliasProvenance.userConfirmed,
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now,
      );
      await aliases.save(legacy);
      StatementRow row(int position, {MerchantId? owner}) => StatementRow(
        id: 'repeat-row-$position',
        statementId: statement.id,
        position: position,
        originalText: 'COSTCO WHSE #0147',
        description: 'COSTCO WHSE #0147',
        merchantDescriptor: 'COSTCO WHSE #0147',
        status: StatementRowStatus.pending,
        merchantId: owner?.value,
        dispositionReason: owner == null ? null : 'userCorrected',
        sourceContext: owner == null ? null : 'merchantExplicitlySelected',
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveStatementWithRows(statement, [
        for (var i = 0; i < 4; i++) row(i),
      ]);
      final services = StatementServices(
        statements,
        transactions,
        statements,
        _Clock(now),
        merchants: merchants,
        merchantAliases: aliases,
        merchantPatterns: patterns,
        paymentSources: sources,
        duplicateGroups: groups,
        duplicateChecker: DuplicateTransactionChecker(transactions),
      );
      final identities = <MerchantId, MerchantAliasId>{};
      final choices = [alpha, beta, alpha, beta];
      for (var index = 0; index < choices.length; index++) {
        final owner = choices[index];
        final current = (await statements.listRows(
          statement.id,
        )).singleWhere((item) => item.id == row(index).id);
        expect(
          await services.correctAndRememberMerchant(
            row(index, owner: owner),
            rememberMapping: true,
            expectedUpdatedAt: current.updatedAt,
          ),
          isA<ApplicationSuccess<void>>(),
          reason: 'correction $index',
        );
        final active = (await aliases.listForMerchant(owner))
            .where((alias) => alias.status == MerchantMatchingStatus.active)
            .single;
        expect(active.id, identities.putIfAbsent(owner, () => active.id));
        if (owner == alpha) {
          expect(active.id, legacy.id);
          expect(active.createdAt, legacy.createdAt);
        }
        final activeRule = (await patterns.listForMerchant(
          owner,
        )).where((rule) => rule.status == MerchantMatchingStatus.active).single;
        // Restore-compatible timestamp spelling, intentionally without .000.
        for (final entry in [
          ('merchant_aliases', active.id.value),
          ('merchant_normalization_patterns', activeRule.id.value),
        ]) {
          await database.connection.update(
            entry.$1,
            {'updated_at': '2026-12-17T00:00:00Z'},
            where: 'id = ?',
            whereArgs: [entry.$2],
          );
        }
        final all = [
          ...await aliases.listForMerchant(alpha),
          ...await aliases.listForMerchant(beta),
        ];
        expect(
          all
              .where((value) => value.status == MerchantMatchingStatus.active)
              .single
              .merchantId,
          owner,
        );
        expect(all, hasLength(index == 0 ? 1 : 2));
      }
      expect(await transactions.listAll(), isEmpty);
      final receipt = CreateReceiptTransaction(
        transactions,
        _Clock(now),
        classifier: ProposeTransactionClassification(
          transactions,
          merchants,
          paymentSources: sources,
        ),
      );
      final scanned = await receipt(
        ReceiptTransactionCommand(
          id: 'cross-channel-receipt',
          provenanceId: 'cross-channel-provenance',
          money: Money(
            amount: DecimalValue.parse('10.00'),
            currency: CurrencyCode('USD'),
          ),
          transactionDate: '2026-12-17',
          originalRepresentation: 'receipt.jpg',
          rawCounterparty: 'COSTCO WHSE #0422',
          paymentSourceId: source.value,
        ),
      );
      expect(scanned, isA<ApplicationSuccess<TransactionDto>>());
      expect(
        (scanned as ApplicationSuccess<TransactionDto>).value.merchantId,
        beta.value,
      );
      // Explicit receipt correction uses the same persisted ownership plan
      // as statement correction; the new owner is immediately recognizable.
      final learning = ConfirmedMerchantLearning(
        _Clock(now.add(const Duration(minutes: 1))),
        merchants: merchants,
        merchantAliases: aliases,
        merchantPatterns: patterns,
        paymentSources: sources,
      );
      const descriptor = 'COSTCO WHSE #0147';
      final plan = await learning.prepare(
        selected: alpha,
        descriptor: descriptor,
        paymentSourceId: source,
        explicitlySelected: true,
      );
      await learning.commit(
        plan: plan,
        merchantId: alpha,
        paymentSourceId: source,
        descriptor: descriptor,
      );
      expect(
        await services.addRows([row(4)]),
        isA<ApplicationSuccess<void>>(),
      );
      expect(
        (await statements.listRows(
          statement.id,
        )).singleWhere((item) => item.id == row(4).id).merchantId,
        alpha.value,
      );
      final resolver = MerchantResolutionService(
        merchants,
        paymentSources: sources,
      );
      expect(await resolver.resolve(descriptor), isNull);
      expect(
        await resolver.resolve(descriptor, paymentSourceId: source),
        isNotNull,
      );
      expect(await database.passesIntegrityCheck(), isTrue);
    },
  );
}

FinancialStatement _statement() => FinancialStatement(
  id: 'statement',
  evidenceId: 'statement-evidence',
  status: StatementStatus.ready,
  createdAt: DateTime.utc(2026, 9, 1),
  updatedAt: DateTime.utc(2026, 9, 1),
);

StatementRow _row() => StatementRow(
  id: 'row-existing-duplicate',
  statementId: 'statement',
  position: 0,
  originalText: 'Merchant 25 USD',
  transactionDate: DateTime.utc(2026, 9, 1),
  description: 'Merchant',
  amount: '25',
  currency: 'USD',
  direction: TransactionDirection.expense.name,
  status: StatementRowStatus.pending,
  createdAt: DateTime.utc(2026, 9, 1),
  updatedAt: DateTime.utc(2026, 9, 1),
);

Transaction _transaction(String id) => Transaction(
  id: TransactionId(id),
  timing: const UnknownTransactionTime(UnknownTransactionTimeReason.unknown),
  money: Money(amount: DecimalValue.parse('25'), currency: CurrencyCode('USD')),
  direction: TransactionDirection.expense,
  sourceType: TransactionSourceType.manual,
  transactionDate: '2026-09-01',
  provenance: [
    Provenance(
      id: ProvenanceId('$id-provenance'),
      sourceType: ProvenanceSourceType.userEntry,
      capturedAt: DateTime.utc(2026, 9, 1),
    ),
  ],
  createdAt: DateTime.utc(2026, 9, 1),
  updatedAt: DateTime.utc(2026, 9, 1),
);

final class _Clock implements ApplicationClock {
  const _Clock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}
