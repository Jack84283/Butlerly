import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:test/test.dart';

void main() {
  late ButlerlyDatabase database;
  late SqliteStatementRepository statements;
  late SqliteTransactionRepository transactions;
  setUp(() async {
    sqfliteFfiInit();
    database = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
      schemaSql: await File('database/schema/v1.sql').readAsString(),
    );
    await database.open();
    statements = SqliteStatementRepository(database);
    transactions = SqliteTransactionRepository(database);
    final evidence = SqliteEvidenceRepository(database);
    await evidence.save(
      EvidenceItem(
        id: EvidenceId('evidence'),
        type: EvidenceType.document,
        originalName: 'statement.pdf',
        mediaType: 'application/pdf',
        provenance: Provenance(
          id: ProvenanceId('evidence-p'),
          sourceType: ProvenanceSourceType.scan,
          capturedAt: DateTime.utc(2026),
          originalRepresentation: 'statement.pdf',
        ),
        createdAt: DateTime.utc(2026),
      ),
    );
    await SqlitePaymentSourceRepository(database).save(
      PaymentSource(
        id: PaymentSourceId('source'),
        name: 'Card',
        type: PaymentSourceType.card,
        lastFour: '1234',
      ),
    );
  });
  tearDown(() => database.close());

  test(
    'merchant recognition compare-and-set preserves unrelated row state',
    () async {
      final now = DateTime.utc(2026, 8, 26);
      final recognizedAt = now.add(const Duration(minutes: 1));
      final merchants = SqliteMerchantRepository(database);
      await merchants.save(
        Merchant(id: MerchantId('merchant.old'), name: 'Old merchant'),
      );
      await merchants.save(
        Merchant(id: MerchantId('merchant.7_eleven'), name: '7-Eleven'),
      );
      await statements.saveStatementWithRows(
        FinancialStatement(
          id: 'merchant-cas-statement',
          evidenceId: 'evidence',
          paymentSourceId: 'source',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        ),
        [
          StatementRow(
            id: 'merchant-cas-row',
            statementId: 'merchant-cas-statement',
            position: 3,
            originalText: 'immutable evidence',
            transactionDate: DateTime.utc(2026, 8, 20),
            postingDate: DateTime.utc(2026, 8, 21),
            description: 'Editable description',
            merchantDescriptor: '7-ELEVEN 14315',
            amount: '12.34',
            currency: 'USD',
            direction: TransactionDirection.expense.name,
            kind: StatementRowKind.purchase,
            confidence: 0.93,
            sourceContext: 'Local extraction',
            status: StatementRowStatus.unresolved,
            merchantId: 'merchant.old',
            tagIds: const ['tag'],
            paymentSourceId: 'source',
            sourceReferenceId: 'reference',
            reviewReason: 'review',
            dispositionReason: 'needsReview',
            statusBeforeSkip: StatementRowStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );

      await database.connection.update(
        'statement_rows',
        {'updated_at': '2026-08-26T00:00:00Z'},
        where: 'id = ?',
        whereArgs: ['merchant-cas-row'],
      );
      final updated = await statements.compareAndSetInferredMerchant(
        statementId: 'merchant-cas-statement',
        rowId: 'merchant-cas-row',
        expectedUpdatedAt: now,
        merchantId: 'merchant.7_eleven',
        sourceContext: 'Local extraction; merchantInferred',
        updatedAt: recognizedAt,
      );

      expect(updated?.merchantId, 'merchant.7_eleven');
      expect(updated?.updatedAt, recognizedAt);
      expect(updated?.position, 3);
      expect(updated?.originalText, 'immutable evidence');
      expect(
        updated?.transactionDate?.toIso8601String().substring(0, 10),
        '2026-08-20',
      );
      expect(
        updated?.postingDate?.toIso8601String().substring(0, 10),
        '2026-08-21',
      );
      expect(updated?.description, 'Editable description');
      expect(updated?.amount, '12.34');
      expect(updated?.currency, 'USD');
      expect(updated?.tagIds, ['tag']);
      expect(updated?.status, StatementRowStatus.unresolved);
      expect(updated?.dispositionReason, 'needsReview');
      expect(updated?.sourceReferenceId, 'reference');
    },
  );

  test(
    'statement correction compares the revision and editable status',
    () async {
      final now = DateTime.utc(2026, 8, 26);
      final later = now.add(const Duration(minutes: 1));
      StatementRow row(StatementRowStatus status, DateTime revision) =>
          StatementRow(
            id: 'correction-row',
            statementId: 'correction-statement',
            position: 0,
            originalText: 'Merchant',
            status: status,
            createdAt: now,
            updatedAt: revision,
          );
      await statements.saveStatementWithRows(
        FinancialStatement(
          id: 'correction-statement',
          evidenceId: 'evidence',
          paymentSourceId: 'source',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        ),
        [row(StatementRowStatus.pending, now)],
      );
      // A valid historical backup may preserve this noncanonical timestamp.
      await database.connection.update(
        'statement_rows',
        {'updated_at': '2026-08-26T00:00:00Z'},
        where: 'id = ?',
        whereArgs: ['correction-row'],
      );
      expect(
        await statements.compareAndSetCorrection(
          row: row(StatementRowStatus.unresolved, later),
          expectedUpdatedAt: now,
        ),
        isTrue,
      );
      expect(
        await statements.compareAndSetCorrection(
          row: row(StatementRowStatus.pending, later),
          expectedUpdatedAt: now,
        ),
        isFalse,
      );
      await statements.updateRow(row(StatementRowStatus.skipped, later));
      // Exercise the persisted-status guard independently of the revision guard.
      await database.connection.update(
        'statement_rows',
        {
          'status': StatementRowStatus.saved.name,
          'transaction_id': 'existing-transaction',
        },
        where: 'id = ?',
        whereArgs: ['correction-row'],
      );
      expect(
        await statements.compareAndSetCorrection(
          row: row(StatementRowStatus.pending, later),
          expectedUpdatedAt: later,
        ),
        isFalse,
      );
      expect(
        (await statements.listRows('correction-statement')).single.status,
        StatementRowStatus.saved,
      );
    },
  );

  test(
    'merchant recognition compare-and-set accepts nullable legacy guards',
    () async {
      final now = DateTime.utc(2026, 8, 26);
      final recognizedAt = now.add(const Duration(minutes: 1));
      final merchants = SqliteMerchantRepository(database);
      await merchants.save(
        Merchant(id: MerchantId('merchant.legacy'), name: 'Legacy merchant'),
      );
      await merchants.save(
        Merchant(id: MerchantId('merchant.7_eleven'), name: '7-Eleven'),
      );
      await statements.saveStatementWithRows(
        FinancialStatement(
          id: 'merchant-nullable-guards-statement',
          evidenceId: 'evidence',
          paymentSourceId: 'source',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        ),
        [
          StatementRow(
            id: 'merchant-null-disposition-row',
            statementId: 'merchant-nullable-guards-statement',
            position: 0,
            originalText: '7-ELEVEN 14315',
            merchantDescriptor: '7-ELEVEN 14315',
            status: StatementRowStatus.pending,
            merchantId: 'merchant.legacy',
            createdAt: now,
            updatedAt: now,
          ),
          StatementRow(
            id: 'merchant-null-source-row',
            statementId: 'merchant-nullable-guards-statement',
            position: 1,
            originalText: '7-ELEVEN 14315',
            merchantDescriptor: '7-ELEVEN 14315',
            status: StatementRowStatus.unresolved,
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );

      final replaced = await statements.compareAndSetInferredMerchant(
        statementId: 'merchant-nullable-guards-statement',
        rowId: 'merchant-null-disposition-row',
        expectedUpdatedAt: now,
        merchantId: 'merchant.7_eleven',
        sourceContext: 'merchantInferred',
        updatedAt: recognizedAt,
      );
      final assigned = await statements.compareAndSetInferredMerchant(
        statementId: 'merchant-nullable-guards-statement',
        rowId: 'merchant-null-source-row',
        expectedUpdatedAt: now,
        merchantId: 'merchant.7_eleven',
        sourceContext: 'merchantInferred',
        updatedAt: recognizedAt,
      );

      expect(replaced?.merchantId, 'merchant.7_eleven');
      expect(replaced?.sourceContext, 'merchantInferred');
      expect(replaced?.updatedAt, recognizedAt);
      expect(assigned?.merchantId, 'merchant.7_eleven');
      expect(assigned?.sourceContext, 'merchantInferred');
      expect(assigned?.updatedAt, recognizedAt);
    },
  );

  test(
    'merchant recognition compare-and-set rejects stale and closed rows',
    () async {
      final now = DateTime.utc(2026, 8, 26);
      final correctedAt = now.add(const Duration(minutes: 1));
      final merchants = SqliteMerchantRepository(database);
      await merchants.save(
        Merchant(id: MerchantId('merchant.manual'), name: 'Manual merchant'),
      );
      await merchants.save(
        Merchant(id: MerchantId('merchant.saved'), name: 'Saved merchant'),
      );
      await merchants.save(
        Merchant(id: MerchantId('merchant.7_eleven'), name: '7-Eleven'),
      );
      await statements.saveStatementWithRows(
        FinancialStatement(
          id: 'merchant-guard-statement',
          evidenceId: 'evidence',
          paymentSourceId: 'source',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        ),
        [
          StatementRow(
            id: 'merchant-stale-row',
            statementId: 'merchant-guard-statement',
            position: 0,
            originalText: '7-ELEVEN 14315',
            merchantDescriptor: '7-ELEVEN 14315',
            sourceContext:
                'Local extraction; merchantExplicitlySelected; user corrected',
            status: StatementRowStatus.pending,
            merchantId: 'merchant.manual',
            dispositionReason: 'userCorrected',
            createdAt: now,
            updatedAt: correctedAt,
          ),
          StatementRow(
            id: 'merchant-closed-row',
            statementId: 'merchant-guard-statement',
            position: 1,
            originalText: '7-ELEVEN 14315',
            merchantDescriptor: '7-ELEVEN 14315',
            status: StatementRowStatus.saved,
            transactionId: 'transaction.saved',
            merchantId: 'merchant.saved',
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );

      final stale = await statements.compareAndSetInferredMerchant(
        statementId: 'merchant-guard-statement',
        rowId: 'merchant-stale-row',
        expectedUpdatedAt: now,
        merchantId: 'merchant.7_eleven',
        sourceContext: 'Local extraction; merchantInferred',
        updatedAt: now.add(const Duration(minutes: 2)),
      );
      final closed = await statements.compareAndSetInferredMerchant(
        statementId: 'merchant-guard-statement',
        rowId: 'merchant-closed-row',
        expectedUpdatedAt: now,
        merchantId: 'merchant.7_eleven',
        sourceContext: 'merchantInferred',
        updatedAt: now.add(const Duration(minutes: 2)),
      );

      expect(stale?.merchantId, 'merchant.manual');
      expect(stale?.updatedAt, correctedAt);
      expect(stale?.dispositionReason, 'userCorrected');
      expect(closed?.status, StatementRowStatus.saved);
      expect(closed?.transactionId, 'transaction.saved');
      expect(closed?.merchantId, 'merchant.saved');
      expect(closed?.updatedAt, now);
    },
  );

  test('skipped rows retain the reassigned source when reopened', () async {
    final now = DateTime.utc(2026, 8, 26);
    const id = 'reassign-statement';
    await SqlitePaymentSourceRepository(database).save(
      PaymentSource(
        id: PaymentSourceId('replacement'),
        name: 'Replacement',
        type: PaymentSourceType.card,
      ),
    );
    await statements.saveStatementWithRows(
      FinancialStatement(
        id: id,
        evidenceId: 'evidence',
        paymentSourceId: 'source',
        status: StatementStatus.ready,
        createdAt: now,
        updatedAt: now,
      ),
      [
        StatementRow(
          id: 'skipped',
          statementId: id,
          position: 0,
          originalText: 'Shop',
          status: StatementRowStatus.skipped,
          statusBeforeSkip: StatementRowStatus.pending,
          paymentSourceId: 'source',
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );
    await statements.assignPaymentSource(id, 'replacement', now);
    final excluded = (await statements.listRows(id)).single;
    expect(excluded.status, StatementRowStatus.skipped);
    expect(excluded.statusBeforeSkip, StatementRowStatus.pending);
    expect(excluded.paymentSourceId, 'replacement');
  });

  test(
    'persists statement progress and atomically completes one row once',
    () async {
      final now = DateTime.utc(2026, 8, 26);
      await statements.saveStatement(
        FinancialStatement(
          id: 'statement',
          evidenceId: 'evidence',
          status: StatementStatus.needsSource,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final pending = StatementRow(
        id: 'row',
        statementId: 'statement',
        position: 0,
        originalText: '08/20 SHOP 12.00',
        transactionDate: DateTime.utc(2026, 8, 20),
        amount: '12.00',
        currency: 'USD',
        direction: TransactionDirection.expense.name,
        status: StatementRowStatus.pending,
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveRows([pending]);
      await statements.assignPaymentSource('statement', 'source', now);
      final transaction = Transaction(
        id: TransactionId('transaction'),
        timing: const UnknownTransactionTime(
          UnknownTransactionTimeReason.unknown,
        ),
        money: Money(
          amount: DecimalValue.parse('12'),
          currency: CurrencyCode('USD'),
        ),
        direction: TransactionDirection.expense,
        sourceType: TransactionSourceType.import,
        transactionDate: '2026-08-20',
        paymentSourceId: PaymentSourceId('source'),
        provenance: [
          Provenance(
            id: ProvenanceId('transaction-p'),
            sourceType: ProvenanceSourceType.import,
            capturedAt: now,
            sourceId: 'statement',
            originalRepresentation: pending.originalText,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      final completed = StatementRow(
        id: pending.id,
        statementId: pending.statementId,
        position: pending.position,
        originalText: pending.originalText,
        transactionDate: pending.transactionDate,
        amount: pending.amount,
        currency: pending.currency,
        direction: pending.direction,
        status: StatementRowStatus.saved,
        transactionId: transaction.id.value,
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveRowTransaction(completed, transaction);
      expect(
        (await statements.listRows('statement')).single.status,
        StatementRowStatus.saved,
      );
      expect(
        (await statements.findStatement('statement'))?.status,
        StatementStatus.completed,
      );
      expect(
        await SqliteTransactionRepository(database).findById(transaction.id),
        isNotNull,
      );
      await expectLater(
        statements.saveRowTransaction(completed, transaction),
        throwsA(isA<RepositoryException>()),
      );
      expect((await SqliteTransactionRepository(database).listAll()).length, 1);
    },
  );

  test(
    'batch statement commit rolls back every row when one row cannot complete',
    () async {
      final now = DateTime.utc(2026, 8, 26);
      await statements.saveStatement(
        FinancialStatement(
          id: 'batch-statement',
          evidenceId: 'evidence',
          paymentSourceId: 'source',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        ),
      );
      StatementRow pending(String id, int position) => StatementRow(
        id: id,
        statementId: 'batch-statement',
        position: position,
        originalText: '$id source text',
        transactionDate: DateTime.utc(2026, 8, 20),
        amount: '12.00',
        currency: 'USD',
        direction: TransactionDirection.expense.name,
        status: StatementRowStatus.pending,
        createdAt: now,
        updatedAt: now,
      );
      Transaction transactionFor(String id, StatementRow row) => Transaction(
        id: TransactionId(id),
        timing: const UnknownTransactionTime(
          UnknownTransactionTimeReason.unknown,
        ),
        money: Money(
          amount: DecimalValue.parse('12.00'),
          currency: CurrencyCode('USD'),
        ),
        direction: TransactionDirection.expense,
        sourceType: TransactionSourceType.import,
        transactionDate: '2026-08-20',
        paymentSourceId: PaymentSourceId('source'),
        provenance: [
          Provenance(
            id: ProvenanceId('provenance-$id'),
            sourceType: ProvenanceSourceType.import,
            capturedAt: now,
            sourceId: row.statementId,
            originalRepresentation: row.originalText,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      StatementRow completed(
        StatementRow row,
        Transaction transaction, {
        StatementRowStatus status = StatementRowStatus.saved,
        String? dispositionReason,
      }) => StatementRow(
        id: row.id,
        statementId: row.statementId,
        position: row.position,
        originalText: row.originalText,
        transactionDate: row.transactionDate,
        amount: row.amount,
        currency: row.currency,
        direction: row.direction,
        status: status,
        dispositionReason: dispositionReason,
        transactionId: transaction.id.value,
        createdAt: row.createdAt,
        updatedAt: now,
      );

      final first = pending('batch-row-a', 0);
      final second = pending('batch-row-b', 1);
      await statements.saveRows([first, second]);
      final firstTransaction = transactionFor('batch-tx-a', first);
      final secondTransaction = transactionFor('batch-tx-b', second);
      final completedSecond = completed(second, secondTransaction);
      await statements.saveRowTransaction(completedSecond, secondTransaction);
      await SqlitePaymentSourceRepository(database).save(
        PaymentSource(
          id: PaymentSourceId('other-source'),
          name: 'Other card',
          type: PaymentSourceType.card,
        ),
      );
      await expectLater(
        statements.assignPaymentSource('batch-statement', 'other-source', now),
        throwsA(isA<RepositoryException>()),
      );
      expect(
        (await statements.findStatement('batch-statement'))?.paymentSourceId,
        'source',
      );

      await expectLater(
        statements.saveRowTransactions([
          StatementRowTransaction(
            row: completed(first, firstTransaction),
            transaction: firstTransaction,
          ),
          StatementRowTransaction(
            row: completedSecond,
            transaction: secondTransaction,
          ),
        ]),
        throwsA(isA<RepositoryException>()),
      );
      expect(await transactions.findById(firstTransaction.id), isNull);
      await expectLater(
        statements.saveRowTransactions([
          StatementRowTransaction(
            row: completed(first, firstTransaction),
            transaction: firstTransaction,
          ),
          StatementRowTransaction.link(row: completedSecond),
        ]),
        throwsA(isA<RepositoryException>()),
      );
      expect(await transactions.findById(firstTransaction.id), isNull);
      expect(
        (await statements.listRows(
          'batch-statement',
        )).firstWhere((row) => row.id == first.id).status,
        StatementRowStatus.pending,
      );
      expect(
        (await statements.listRows(
          'batch-statement',
        )).firstWhere((row) => row.id == second.id).status,
        StatementRowStatus.saved,
      );
      final third = pending('batch-row-c', 2);
      await statements.saveRows([third]);
      final existing = transactionFor('existing-tx', third);
      await transactions.save(existing);
      final key = DuplicateTransactionKey.fromTransaction(existing)!;
      final groups = SqliteDuplicateCandidateGroupRepository(database);
      await groups.save(
        DuplicateCandidateGroup(
          id: 'duplicate:${key.canonical}',
          transactionIds: [existing.id, secondTransaction.id],
          duplicateKey: key,
          status: DuplicateCandidateGroupStatus.consolidated,
          selectedTransactionId: existing.id,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final before = await transactions.findById(existing.id);
      await statements.saveRowTransactions([
        StatementRowTransaction(
          row: completed(
            first,
            firstTransaction,
            dispositionReason: key.distinctStatementDisposition,
          ),
          transaction: firstTransaction,
        ),
        StatementRowTransaction.link(
          row: completed(third, existing, status: StatementRowStatus.linked),
        ),
      ]);
      final after = await transactions.findById(existing.id);
      expect(after?.updatedAt, before?.updatedAt);
      expect(after?.money, before?.money);
      expect(await transactions.findById(firstTransaction.id), isNotNull);
      final consolidated = (await groups.list()).single;
      expect(consolidated.status, DuplicateCandidateGroupStatus.consolidated);
      expect(consolidated.selectedTransactionId, existing.id);
      expect(
        consolidated.transactionIds,
        unorderedEquals([existing.id, secondTransaction.id]),
      );
      expect(
        await groups.findActiveTransactionIdsForKey(key),
        unorderedEquals([existing.id, secondTransaction.id]),
      );
      await groups.remove(consolidated.id);
      expect(
        (await groups.findActiveDuplicateGroups()).single.transactionIds,
        unorderedEquals([
          existing.id,
          secondTransaction.id,
          firstTransaction.id,
        ]),
      );
      expect(
        (await statements.listRows(
          'batch-statement',
        )).firstWhere((row) => row.id == third.id).transactionId,
        existing.id.value,
      );
    },
  );

  test(
    'statement link targets a receipt-created transaction and preserves one canonical record',
    () async {
      final now = DateTime.utc(2026, 8, 26);
      await statements.saveStatement(
        FinancialStatement(
          id: 'multi-evidence-statement',
          evidenceId: 'evidence',
          paymentSourceId: 'source',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final row = StatementRow(
        id: 'multi-evidence-row',
        statementId: 'multi-evidence-statement',
        position: 0,
        originalText: 'Cafe 12.00',
        amount: '12.00',
        currency: 'USD',
        direction: TransactionDirection.expense.name,
        status: StatementRowStatus.pending,
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveRows([row]);
      final transaction = Transaction(
        id: TransactionId('multi-evidence-transaction'),
        timing: const UnknownTransactionTime(
          UnknownTransactionTimeReason.unknown,
        ),
        money: Money(
          amount: DecimalValue.parse('99.00'),
          currency: CurrencyCode('USD'),
        ),
        direction: TransactionDirection.expense,
        sourceType: TransactionSourceType.evidenceCapture,
        transactionDate: '2026-08-26',
        description: 'Canonical value',
        paymentSourceId: PaymentSourceId('source'),
        provenance: [
          Provenance(
            id: ProvenanceId('multi-evidence-tx-p'),
            sourceType: ProvenanceSourceType.scan,
            capturedAt: now,
            originalRepresentation: 'receipt.jpg',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      await transactions.save(transaction);
      await statements.linkRow(
        StatementRow(
          id: row.id,
          statementId: row.statementId,
          position: row.position,
          originalText: row.originalText,
          amount: row.amount,
          currency: row.currency,
          direction: row.direction,
          status: StatementRowStatus.linked,
          transactionId: transaction.id.value,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final evidenceRepository = SqliteEvidenceRepository(database);
      await evidenceRepository.save(
        EvidenceItem(
          id: EvidenceId('receipt-evidence'),
          type: EvidenceType.receiptImage,
          originalName: 'receipt.jpg',
          mediaType: 'image/jpeg',
          provenance: Provenance(
            id: ProvenanceId('receipt-evidence-p'),
            sourceType: ProvenanceSourceType.scan,
            capturedAt: now,
            originalRepresentation: 'receipt.jpg',
          ),
          createdAt: now,
        ),
      );
      await evidenceRepository.link(
        AttachmentLink(
          id: AttachmentLinkId('receipt-link'),
          transactionId: transaction.id,
          evidenceId: EvidenceId('receipt-evidence'),
          createdAt: now,
        ),
      );
      await evidenceRepository.link(
        AttachmentLink(
          id: AttachmentLinkId('receipt-link-duplicate'),
          transactionId: transaction.id,
          evidenceId: EvidenceId('receipt-evidence'),
          createdAt: now,
        ),
      );
      expect((await transactions.listAll()), hasLength(1));
      expect(
        (await statements.listRows(row.statementId)).single.transactionId,
        transaction.id.value,
      );
      expect(
        (await evidenceRepository.listForTransaction(transaction.id)),
        hasLength(1),
      );
      expect(
        (await transactions.findById(transaction.id))?.description,
        'Canonical value',
      );
    },
  );

  test('round-trips statement metadata and reviewed row fields', () async {
    final now = DateTime.utc(2026, 8, 26);
    await statements.saveStatement(
      FinancialStatement(
        id: 'metadata-statement',
        evidenceId: 'evidence',
        paymentSourceId: 'source',
        status: StatementStatus.partial,
        institution: 'Issuer',
        maskedAccountIdentifier: '••••1234',
        periodStart: DateTime.utc(2026, 8, 1),
        periodEnd: DateTime.utc(2026, 8, 31),
        statementDate: DateTime.utc(2026, 9, 1),
        currency: 'USD',
        openingBalance: '100.00',
        closingBalance: '88.00',
        originalFilename: 'statement.pdf',
        rawTextReference: 'evidence/raw-text',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await statements.saveRows([
      StatementRow(
        id: 'metadata-row',
        statementId: 'metadata-statement',
        position: 0,
        originalText: '08/20 SHOP -12.00 USD',
        transactionDate: DateTime.utc(2026, 8, 20),
        postingDate: DateTime.utc(2026, 8, 21),
        description: 'SHOP',
        amount: '12.00',
        currency: 'USD',
        direction: TransactionDirection.expense.name,
        status: StatementRowStatus.skipped,
        statusBeforeSkip: StatementRowStatus.deferred,
        tagIds: const ['tag-1', 'tag-2'],
        paymentSourceId: 'source',
        sourceReferenceId: 'row-ref',
        reviewReason: 'low confidence',
        dispositionReason: 'user skipped',
        createdAt: now,
        updatedAt: now,
      ),
    ]);

    final savedStatement = await statements.findStatement('metadata-statement');
    final savedRow = (await statements.listRows('metadata-statement')).single;
    expect(savedStatement?.currency, 'USD');
    expect(savedStatement?.openingBalance, '100.00');
    expect(savedStatement?.originalFilename, 'statement.pdf');
    expect(savedStatement?.rawTextReference, 'evidence/raw-text');
    expect(
      savedRow.postingDate?.toIso8601String().substring(0, 10),
      '2026-08-21',
    );
    expect(savedRow.tagIds, ['tag-1', 'tag-2']);
    expect(savedRow.dispositionReason, 'user skipped');
    expect(savedRow.statusBeforeSkip, StatementRowStatus.deferred);
  });

  test('close and reopen preserves both evidence relationships', () async {
    final directory = await Directory.systemTemp.createTemp('butlerly-reopen-');
    final path = '${directory.path}/finance.sqlite';
    final first = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: await File('database/schema/v1.sql').readAsString(),
    );
    await first.open();
    final txRepo = SqliteTransactionRepository(first);
    final statementRepo = SqliteStatementRepository(first);
    final evidenceRepo = SqliteEvidenceRepository(first);
    final now = DateTime.utc(2026, 8, 27);
    final tx = Transaction(
      id: TransactionId('reopen-transaction'),
      timing: const UnknownTransactionTime(
        UnknownTransactionTimeReason.unknown,
      ),
      money: Money(
        amount: DecimalValue.parse('42'),
        currency: CurrencyCode('USD'),
      ),
      direction: TransactionDirection.expense,
      sourceType: TransactionSourceType.manual,
      transactionDate: '2026-08-27',
      description: 'Canonical purchase',
      provenance: [
        Provenance(
          id: ProvenanceId('reopen-tx-p'),
          sourceType: ProvenanceSourceType.userEntry,
          capturedAt: now,
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    await txRepo.save(tx);
    await evidenceRepo.save(
      EvidenceItem(
        id: EvidenceId('reopen-receipt'),
        type: EvidenceType.receiptImage,
        originalName: 'receipt.jpg',
        mediaType: 'image/jpeg',
        provenance: Provenance(
          id: ProvenanceId('reopen-receipt-p'),
          sourceType: ProvenanceSourceType.scan,
          capturedAt: now,
          originalRepresentation: 'receipt.jpg',
        ),
        createdAt: now,
      ),
    );
    await evidenceRepo.link(
      AttachmentLink(
        id: AttachmentLinkId('reopen-link'),
        transactionId: tx.id,
        evidenceId: EvidenceId('reopen-receipt'),
        createdAt: now,
      ),
    );
    await statementRepo.saveStatement(
      FinancialStatement(
        id: 'reopen-statement',
        evidenceId: 'reopen-receipt',
        status: StatementStatus.ready,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final row = StatementRow(
      id: 'reopen-row',
      statementId: 'reopen-statement',
      position: 0,
      originalText: 'source row',
      status: StatementRowStatus.pending,
      createdAt: now,
      updatedAt: now,
    );
    await statementRepo.saveRows([row]);
    await statementRepo.linkRow(
      StatementRow(
        id: row.id,
        statementId: row.statementId,
        position: row.position,
        originalText: row.originalText,
        status: StatementRowStatus.linked,
        transactionId: tx.id.value,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await first.close();

    final second = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: await File('database/schema/v1.sql').readAsString(),
    );
    await second.open();
    final reopenedTx = SqliteTransactionRepository(second);
    final reopenedStatements = SqliteStatementRepository(second);
    final reopenedEvidence = SqliteEvidenceRepository(second);
    expect(await reopenedTx.findById(tx.id), isNotNull);
    expect((await reopenedTx.listAll()), hasLength(1));
    expect((await reopenedEvidence.listForTransaction(tx.id)), hasLength(1));
    expect(
      (await reopenedStatements.listRows(
        'reopen-statement',
      )).single.transactionId,
      tx.id.value,
    );
    await second.close();
    await directory.delete(recursive: true);
  });

  test(
    'recalculates parent progress without losing setup or archive state',
    () async {
      final now = DateTime.utc(2026, 8, 26);
      await statements.saveStatement(
        FinancialStatement(
          id: 'progress-statement',
          evidenceId: 'evidence',
          status: StatementStatus.needsSource,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final first = StatementRow(
        id: 'progress-row-1',
        statementId: 'progress-statement',
        position: 0,
        originalText: 'row 1',
        status: StatementRowStatus.pending,
        createdAt: now,
        updatedAt: now,
      );
      final second = StatementRow(
        id: 'progress-row-2',
        statementId: 'progress-statement',
        position: 1,
        originalText: 'row 2',
        status: StatementRowStatus.pending,
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveRows([first, second]);
      await statements.updateRow(
        StatementRow(
          id: first.id,
          statementId: first.statementId,
          position: first.position,
          originalText: first.originalText,
          status: StatementRowStatus.skipped,
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(
        (await statements.findStatement('progress-statement'))?.status,
        StatementStatus.needsSource,
      );

      await statements.assignPaymentSource('progress-statement', 'source', now);
      await database.connection.update(
        'financial_statements',
        {'status': StatementStatus.partial.name},
        where: 'id = ?',
        whereArgs: ['progress-statement'],
      );
      expect(
        (await statements.findStatement('progress-statement'))?.status,
        StatementStatus.ready,
      );
      await statements.updateRow(
        StatementRow(
          id: second.id,
          statementId: second.statementId,
          position: second.position,
          originalText: second.originalText,
          status: StatementRowStatus.skipped,
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(
        (await statements.findStatement('progress-statement'))?.status,
        StatementStatus.completedWithExclusions,
      );
      await database.connection.update(
        'financial_statements',
        {'status': StatementStatus.completed.name},
        where: 'id = ?',
        whereArgs: ['progress-statement'],
      );
      expect(
        (await statements.listStatements()).single.status,
        StatementStatus.completedWithExclusions,
      );
      await database.connection.update(
        'financial_statements',
        {'status': StatementStatus.archived.name},
        where: 'id = ?',
        whereArgs: ['progress-statement'],
      );
      await statements.updateRow(
        StatementRow(
          id: second.id,
          statementId: second.statementId,
          position: second.position,
          originalText: second.originalText,
          status: StatementRowStatus.skipped,
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(
        (await statements.findStatement('progress-statement'))?.status,
        StatementStatus.archived,
      );
    },
  );

  test(
    'deleting statement removes candidates but preserves canonical transaction',
    () async {
      final now = DateTime.utc(2026);
      await statements.saveStatement(
        FinancialStatement(
          id: 'statement',
          evidenceId: 'evidence',
          status: StatementStatus.needsSource,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await SqliteEvidenceRepository(database).saveExtraction(
        Extraction(
          id: ExtractionId('statement-extraction'),
          evidenceId: EvidenceId('evidence'),
          values: const {'rawText': 'sensitive OCR text'},
          provenance: Provenance(
            id: ProvenanceId('statement-extraction-p'),
            sourceType: ProvenanceSourceType.evidenceExtraction,
            capturedAt: now,
            originalRepresentation: 'sensitive OCR text',
          ),
          createdAt: now,
        ),
      );
      expect(await statements.canDeleteStatement('statement'), isTrue);
      await statements.removeStatement('statement');
      expect(await statements.findStatement('statement'), isNull);
      expect(
        (await database.connection.query(
          'statement_rows',
          where: 'statement_id = ?',
          whereArgs: ['statement'],
        )),
        isEmpty,
      );
      expect(
        (await database.connection.query(
          'provenances',
          where: 'id = ?',
          whereArgs: ['statement-extraction-p'],
        )),
        isEmpty,
      );
      expect(
        (await database.connection.query(
          'evidence_items',
          where: 'id = ?',
          whereArgs: ['evidence'],
        )),
        isEmpty,
      );
      expect(
        (await database.connection.query(
          'provenances',
          where: 'id = ?',
          whereArgs: ['provenance'],
        )),
        isEmpty,
      );
    },
  );

  test(
    'statement removal preserves rows already imported as transactions',
    () async {
      final now = DateTime.utc(2026);
      await statements.saveStatement(
        FinancialStatement(
          id: 'protected-statement',
          evidenceId: 'evidence',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await transactions.save(
        Transaction(
          id: TransactionId('existing-transaction'),
          timing: const UnknownTransactionTime(
            UnknownTransactionTimeReason.unknown,
          ),
          money: Money(
            amount: DecimalValue.parse('10'),
            currency: CurrencyCode('USD'),
          ),
          direction: TransactionDirection.expense,
          sourceType: TransactionSourceType.import,
          transactionDate: '2026-08-12',
          paymentSourceId: PaymentSourceId('source'),
          provenance: [
            Provenance(
              id: ProvenanceId('existing-transaction-p'),
              sourceType: ProvenanceSourceType.import,
              capturedAt: now,
              sourceId: 'protected-statement',
              originalRepresentation: '08/12 Store 10.00',
            ),
          ],
          createdAt: now,
          updatedAt: now,
        ),
      );
      await statements.saveRows([
        StatementRow(
          id: 'protected-row',
          statementId: 'protected-statement',
          position: 0,
          originalText: '08/12 Store 10.00',
          amount: '10',
          currency: 'USD',
          transactionDate: DateTime.utc(2026, 8, 12),
          direction: TransactionDirection.expense.name,
          status: StatementRowStatus.linked,
          transactionId: 'existing-transaction',
          createdAt: now,
          updatedAt: now,
        ),
      ]);
      await SqliteEvidenceRepository(database).link(
        AttachmentLink(
          id: AttachmentLinkId('statement-link'),
          transactionId: TransactionId('existing-transaction'),
          evidenceId: EvidenceId('evidence'),
          createdAt: now,
        ),
      );
      expect(
        await statements.canDeleteStatement('protected-statement'),
        isTrue,
      );
      await statements.removeStatement('protected-statement');
      expect(await statements.findStatement('protected-statement'), isNull);
      expect(
        await transactions.findById(TransactionId('existing-transaction')),
        isNotNull,
      );
      expect(await database.connection.query('attachment_links'), isEmpty);
    },
  );

  test(
    'statement deletion eligibility includes provenance dependencies',
    () async {
      final now = DateTime.utc(2026);
      await statements.saveStatement(
        FinancialStatement(
          id: 'provenance-statement',
          evidenceId: 'evidence',
          status: StatementStatus.completed,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await transactions.save(
        Transaction(
          id: TransactionId('provenance-transaction'),
          timing: const UnknownTransactionTime(
            UnknownTransactionTimeReason.unknown,
          ),
          money: Money(
            amount: DecimalValue.parse('10'),
            currency: CurrencyCode('USD'),
          ),
          direction: TransactionDirection.expense,
          sourceType: TransactionSourceType.import,
          transactionDate: '2026-08-12',
          paymentSourceId: PaymentSourceId('source'),
          provenance: [
            Provenance(
              id: ProvenanceId('provenance-transaction-origin'),
              sourceType: ProvenanceSourceType.import,
              capturedAt: now,
              originalRepresentation: 'source',
            ),
          ],
          createdAt: now,
          updatedAt: now,
        ),
      );
      await database.connection.insert('transaction_provenances', {
        'transaction_id': 'provenance-transaction',
        'provenance_id': 'evidence-p',
      });
      expect(
        await statements.canDeleteStatement('provenance-statement'),
        isFalse,
      );
    },
  );

  test('permanent transaction deletion reopens its statement row', () async {
    final now = DateTime.utc(2026, 8, 26);
    await statements.saveStatement(
      FinancialStatement(
        id: 'statement',
        evidenceId: 'evidence',
        paymentSourceId: 'source',
        status: StatementStatus.ready,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final transaction = Transaction(
      id: TransactionId('linked-transaction'),
      timing: const UnknownTransactionTime(
        UnknownTransactionTimeReason.unknown,
      ),
      money: Money(
        amount: DecimalValue.parse('12'),
        currency: CurrencyCode('USD'),
      ),
      direction: TransactionDirection.expense,
      sourceType: TransactionSourceType.import,
      transactionDate: '2026-08-20',
      paymentSourceId: PaymentSourceId('source'),
      provenance: [
        Provenance(
          id: ProvenanceId('linked-transaction-p'),
          sourceType: ProvenanceSourceType.import,
          capturedAt: now,
          originalRepresentation: '2026-08-20 SHOP -12.00 USD',
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
    final linked = StatementRow(
      id: 'linked-row',
      statementId: 'statement',
      position: 0,
      originalText: '2026-08-20 SHOP -12.00 USD',
      transactionDate: DateTime.utc(2026, 8, 20),
      amount: '12',
      currency: 'USD',
      direction: TransactionDirection.expense.name,
      status: StatementRowStatus.saved,
      transactionId: transaction.id.value,
      createdAt: now,
      updatedAt: now,
    );
    await SqliteTransactionRepository(database).save(transaction);
    await statements.saveRows([linked]);

    await SqliteTransactionRepository(
      database,
    ).removePermanently(transaction.id);

    final reopened = (await statements.listRows('statement')).single;
    expect(reopened.status, StatementRowStatus.pending);
    expect(reopened.transactionId, isNull);
    expect(
      await SqliteTransactionRepository(database).findById(transaction.id),
      isNull,
    );
  });

  test('statement and rows roll back together when a row fails', () async {
    final now = DateTime.utc(2026);
    final statement = FinancialStatement(
      id: 'atomic-statement',
      evidenceId: 'evidence',
      status: StatementStatus.needsSource,
      createdAt: now,
      updatedAt: now,
    );
    final invalidRow = StatementRow(
      id: 'atomic-row',
      statementId: 'missing-statement',
      position: 0,
      originalText: 'invalid',
      status: StatementRowStatus.pending,
      createdAt: now,
      updatedAt: now,
    );
    await expectLater(
      statements.saveStatementWithRows(statement, [invalidRow]),
      throwsA(isA<RepositoryException>()),
    );
    expect(await statements.findStatement(statement.id), isNull);
  });

  test(
    'settled statement payment must reference a bank account funding source',
    () async {
      final now = DateTime.utc(2026, 11, 28);
      await SqlitePaymentSourceRepository(database).save(
        PaymentSource(
          id: PaymentSourceId('cash'),
          name: 'Cash',
          type: PaymentSourceType.cash,
        ),
      );
      await statements.saveStatement(
        FinancialStatement(
          id: 'card-payment-statement',
          evidenceId: 'evidence',
          paymentSourceId: 'source',
          status: StatementStatus.ready,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final row = StatementRow(
        id: 'card-payment-row',
        statementId: 'card-payment-statement',
        position: 0,
        originalText: 'AUTOPAY',
        postingDate: DateTime.utc(2026, 11, 15),
        description: 'AUTOPAY',
        amount: '-542.90',
        currency: 'USD',
        direction: TransactionDirection.transfer.name,
        kind: StatementRowKind.payment,
        status: StatementRowStatus.unresolved,
        createdAt: now,
        updatedAt: now,
      );
      await statements.saveRows([row]);
      await SqlitePaymentSettlementRepository(database).save(
        PaymentSettlement(
          id: PaymentSettlementId('cash-funded-settlement'),
          paymentSourceId: PaymentSourceId('source'),
          fundingPaymentSourceId: PaymentSourceId('cash'),
          payment: Money(
            amount: DecimalValue.parse('542.90'),
            currency: CurrencyCode('USD'),
          ),
          paymentDate: '2026-11-15',
          periodStart: '2026-10-20',
          periodEnd: '2026-11-19',
          status: PaymentSettlementStatus.open,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await expectLater(
        statements.updateRow(
          StatementRow(
            id: row.id,
            statementId: row.statementId,
            position: row.position,
            originalText: row.originalText,
            postingDate: row.postingDate,
            description: row.description,
            amount: row.amount,
            currency: row.currency,
            direction: row.direction,
            kind: row.kind,
            status: StatementRowStatus.settled,
            sourceReferenceId: 'payment-settlement:cash-funded-settlement',
            createdAt: row.createdAt,
            updatedAt: now,
          ),
        ),
        throwsA(isA<RepositoryException>()),
      );
    },
  );
}
