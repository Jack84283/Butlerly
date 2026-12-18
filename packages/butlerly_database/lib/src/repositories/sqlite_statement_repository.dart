import 'dart:convert';

import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common/sqlite_api.dart' hide Transaction;
import 'package:sqflite_common/sqlite_api.dart' as sqflite;

import '../database/butlerly_database.dart';
import 'sqlite_transaction_repository.dart';

final class SqliteStatementRepository
    implements
        StatementRepository,
        StatementCorrectionRepository,
        StatementMerchantRecognitionRepository,
        StatementWorkflowRepository {
  const SqliteStatementRepository(this.database);
  final ButlerlyDatabase database;

  @override
  Future<void> saveStatement(FinancialStatement value) => _mapped(
    'save statement',
    () => database.connection.insert(
      'financial_statements',
      _statementRow(value),
      conflictAlgorithm: ConflictAlgorithm.replace,
    ),
  );

  @override
  Future<void> saveRows(List<StatementRow> rows) => _mapped(
    'save statement rows',
    () => database.transaction((tx) async {
      for (final row in rows) {
        await tx.insert(
          'statement_rows',
          _row(row),
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    }),
  );

  @override
  Future<void> saveStatementWithRows(
    FinancialStatement statement,
    List<StatementRow> rows,
  ) => _mapped(
    'save statement with rows',
    () => database.transaction((tx) async {
      await tx.insert(
        'financial_statements',
        _statementRow(statement),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      for (final row in rows) {
        await tx.insert(
          'statement_rows',
          _row(row),
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    }),
  );

  @override
  Future<FinancialStatement?> findStatement(String id) async {
    return _mapped('find statement', () async {
      final rows = await database.connection.rawQuery(
        '$_statementsWithProgress WHERE s.id = ?',
        [id],
      );
      return rows.isEmpty ? null : _statement(rows.single);
    });
  }

  @override
  Future<List<FinancialStatement>> listStatements({
    bool includeArchived = false,
  }) => _mapped(
    'list statements',
    () async => (await database.connection.rawQuery(
      '$_statementsWithProgress '
      '${includeArchived ? '' : 'WHERE s.status != ? '}'
      'ORDER BY s.updated_at DESC',
      includeArchived ? [] : [StatementStatus.archived.name],
    )).map(_statement).toList(growable: false),
  );

  // Derive progress on reads too, so legacy databases and restored backups
  // report exclusion-aware status without a migration or rewrite.
  static const _statementsWithProgress = """
    SELECT s.*, CASE
      WHEN s.status = 'archived' OR p.row_count IS NULL THEN s.status
      WHEN s.payment_source_id IS NULL THEN 'needsSource'
      WHEN p.outstanding = 0 AND p.excluded > 0 THEN 'completedWithExclusions'
      WHEN p.outstanding = 0 THEN 'completed'
      WHEN p.confirmed > 0 THEN 'partial'
      ELSE 'ready'
    END AS effective_status
    FROM financial_statements s
    LEFT JOIN (
      SELECT statement_id, COUNT(*) AS row_count,
        SUM(status = 'skipped') AS excluded,
        SUM(status IN ('saved', 'linked', 'settled')) AS confirmed,
        SUM(status NOT IN ('saved', 'linked', 'settled', 'skipped')) AS outstanding
      FROM statement_rows GROUP BY statement_id
    ) p ON p.statement_id = s.id
  """;

  @override
  Future<List<StatementRow>> listRows(String statementId) => _mapped(
    'list statement rows',
    () async => (await database.connection.query(
      'statement_rows',
      where: 'statement_id = ?',
      whereArgs: [statementId],
      orderBy: 'position',
    )).map(_statementRowFromDb).toList(growable: false),
  );

  @override
  Future<void> assignPaymentSource(
    String id,
    String paymentSourceId,
    DateTime updatedAt,
  ) async {
    try {
      await database.transaction((tx) async {
        final previous = await tx.query(
          'financial_statements',
          columns: ['payment_source_id'],
          where: 'id = ?',
          whereArgs: [id],
        );
        final oldSource = previous.firstOrNull?['payment_source_id'];
        if (oldSource != paymentSourceId) {
          final confirmed = await tx.query(
            'statement_rows',
            columns: ['id'],
            where: 'statement_id = ? AND status IN (?, ?, ?)',
            whereArgs: [
              id,
              StatementRowStatus.saved.name,
              StatementRowStatus.linked.name,
              StatementRowStatus.settled.name,
            ],
            limit: 1,
          );
          if (confirmed.isNotEmpty) {
            throw const RepositoryException(
              RepositoryFailureCode.constraint,
              'change payment source after confirmed statement rows',
            );
          }
        }
        final count = await tx.update(
          'financial_statements',
          {
            'payment_source_id': paymentSourceId,
            'status': StatementStatus.ready.name,
            'updated_at': updatedAt.toUtc().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        if (count != 1) {
          throw const RepositoryException(
            RepositoryFailureCode.notFound,
            'assign statement payment source',
          );
        }
        if (oldSource != null && oldSource != paymentSourceId) {
          await tx.update(
            'statement_rows',
            {
              'payment_source_id': paymentSourceId,
              'updated_at': updatedAt.toUtc().toIso8601String(),
            },
            where:
                'statement_id = ? AND payment_source_id = ? AND status IN (?, ?, ?, ?)',
            whereArgs: [
              id,
              oldSource,
              StatementRowStatus.pending.name,
              StatementRowStatus.unresolved.name,
              StatementRowStatus.deferred.name,
              StatementRowStatus.skipped.name,
            ],
          );
        }
        await refreshStatementStatus(tx, id, updatedAt);
      });
    } on DatabaseException catch (error) {
      throw mapDatabaseException(error, 'assign statement payment source');
    }
  }

  @override
  Future<void> updateRow(StatementRow row) async {
    try {
      await database.transaction((tx) async {
        if (row.status == StatementRowStatus.settled) {
          await _validateSettlementLink(tx, row);
        }
        final count = await tx.update(
          'statement_rows',
          _row(row),
          where: 'id = ?',
          whereArgs: [row.id],
        );
        if (count != 1) {
          throw const RepositoryException(
            RepositoryFailureCode.notFound,
            'update statement row',
          );
        }
        await refreshStatementStatus(tx, row.statementId, row.updatedAt);
      });
    } on DatabaseException catch (error) {
      throw mapDatabaseException(error, 'update statement row');
    }
  }

  @override
  Future<bool> compareAndSetCorrection({
    required StatementRow row,
    required DateTime expectedUpdatedAt,
  }) => _mapped('correct statement row revision', () async {
    return database.transaction((tx) async {
      final current = await tx.query(
        'statement_rows',
        columns: ['updated_at'],
        where: 'id = ? AND statement_id = ?',
        whereArgs: [row.id, row.statementId],
        limit: 1,
      );
      final rawRevision = current.firstOrNull?['updated_at'] as String?;
      if (rawRevision == null ||
          DateTime.tryParse(rawRevision)?.isAtSameMomentAs(expectedUpdatedAt) !=
              true) {
        return false;
      }
      final count = await tx.update(
        'statement_rows',
        _row(row),
        where:
            'id = ? AND statement_id = ? AND updated_at = ? '
            'AND status IN (?, ?, ?, ?)',
        whereArgs: [
          row.id,
          row.statementId,
          rawRevision,
          StatementRowStatus.pending.name,
          StatementRowStatus.unresolved.name,
          StatementRowStatus.deferred.name,
          StatementRowStatus.skipped.name,
        ],
      );
      if (count != 1) return false;
      await refreshStatementStatus(tx, row.statementId, row.updatedAt);
      return true;
    });
  });

  @override
  Future<StatementRow?> compareAndSetInferredMerchant({
    required String statementId,
    required String rowId,
    required DateTime expectedUpdatedAt,
    required String? merchantId,
    required String? sourceContext,
    required DateTime updatedAt,
  }) => _mapped('recognize statement row merchant', () async {
    return database.transaction((tx) async {
      final current = await tx.query(
        'statement_rows',
        where: 'id = ? AND statement_id = ?',
        whereArgs: [rowId, statementId],
        limit: 1,
      );
      if (current.isEmpty) return null;
      final rawRevision = current.single['updated_at']! as String;
      if (DateTime.tryParse(rawRevision)?.isAtSameMomentAs(expectedUpdatedAt) !=
          true) {
        return _statementRowFromDb(current.single);
      }
      await tx.update(
        'statement_rows',
        {
          'merchant_id': merchantId,
          'source_context': sourceContext,
          'updated_at': updatedAt.toUtc().toIso8601String(),
        },
        where: '''id = ? AND statement_id = ? AND updated_at = ?
          AND status IN (?, ?)
          AND (source_context IS NULL
            OR source_context NOT LIKE '%merchantExplicitlySelected%')
          AND COALESCE(source_context, '') NOT LIKE '%merchantMappingPending%'
          AND NOT (
            COALESCE(disposition_reason, '') = 'userCorrected'
            AND merchant_id IS NOT NULL
            AND COALESCE(source_context, '') NOT LIKE '%merchantInferred%'
          )
          AND NOT (
            merchant_id IS NULL
            AND COALESCE(source_context, '') LIKE '%merchantExplicitlyCleared%'
          )''',
        whereArgs: [
          rowId,
          statementId,
          rawRevision,
          StatementRowStatus.pending.name,
          StatementRowStatus.unresolved.name,
        ],
      );
      final rows = await tx.query(
        'statement_rows',
        where: 'id = ? AND statement_id = ?',
        whereArgs: [rowId, statementId],
        limit: 1,
      );
      return rows.isEmpty ? null : _statementRowFromDb(rows.single);
    });
  });

  static Future<void> _validateSettlementLink(
    DatabaseExecutor tx,
    StatementRow row,
  ) async {
    final settlementId = row.sourceReferenceId!.substring(
      'payment-settlement:'.length,
    );
    final matches = await tx.rawQuery(
      '''SELECT p.*, fs.payment_source_id AS statement_source_id,
                source.type AS statement_source_type,
                receiving.type AS receiving_type,
                funding.type AS funding_type
         FROM financial_statements fs
         JOIN payment_sources source ON source.id = fs.payment_source_id
         JOIN payment_settlements p ON p.id = ?
         JOIN payment_sources receiving ON receiving.id = p.payment_source_id
         LEFT JOIN payment_sources funding ON funding.id = p.funding_payment_source_id
         WHERE fs.id = ?
           AND NOT EXISTS (
             SELECT 1 FROM statement_rows occupied
             JOIN financial_statements occupied_statement
               ON occupied_statement.id = occupied.statement_id
             WHERE occupied.status = 'settled'
               AND occupied.source_reference_id = ? AND occupied.id != ?
               AND occupied_statement.payment_source_id = fs.payment_source_id
           )''',
      [settlementId, row.statementId, row.sourceReferenceId, row.id],
    );
    final match = matches.singleOrNull;
    final date = row.effectiveDate;
    if (match == null ||
        date == null ||
        row.amount == null ||
        match['receiving_type'] != PaymentSourceType.card.name ||
        match['funding_payment_source_id'] == null ||
        match['funding_type'] != PaymentSourceType.account.name ||
        match['payment_currency'] != row.currency ||
        (match['statement_source_type'] == PaymentSourceType.card.name
            ? match['payment_source_id'] != match['statement_source_id']
            : match['statement_source_type'] !=
                      PaymentSourceType.account.name ||
                  match['funding_payment_source_id'] !=
                      match['statement_source_id']) ||
        DecimalValue.fromParts(
              coefficient: BigInt.parse(
                match['payment_amount_coefficient']! as String,
              ),
              scale: match['payment_amount_scale']! as int,
            ).abs() !=
            DecimalValue.parse(row.amount!).abs() ||
        DateTime.parse('${match['payment_date']}T00:00:00Z')
                .difference(DateTime.utc(date.year, date.month, date.day))
                .inDays
                .abs() >
            3) {
      throw const RepositoryException(
        RepositoryFailureCode.constraint,
        'statement payment no longer matches the settlement',
      );
    }
  }

  /// Revalidates links after imports that reconcile tables independently.
  static Future<void> reconcileSettlementLinks(
    DatabaseExecutor tx,
    DateTime updatedAt,
  ) async {
    final settlements = await tx.query(
      'statement_rows',
      where: 'status = ?',
      whereArgs: [StatementRowStatus.settled.name],
    );
    final affected = <String>{};
    for (final raw in settlements) {
      final row = _statementRowFromDb(raw);
      try {
        await _validateSettlementLink(tx, row);
      } on RepositoryException catch (error) {
        if (error.code != RepositoryFailureCode.constraint) rethrow;
        await tx.update(
          'statement_rows',
          {
            'status': StatementRowStatus.unresolved.name,
            'source_reference_id': null,
            'updated_at': updatedAt.toUtc().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [row.id],
        );
        affected.add(row.statementId);
      }
    }
    for (final statementId in affected) {
      await refreshStatementStatus(tx, statementId, updatedAt);
    }
  }

  @override
  Future<bool> canDeleteStatement(String id) async {
    return database.transaction((tx) async {
      final statement = await tx.query(
        'financial_statements',
        columns: ['evidence_id'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (statement.isEmpty) return false;
      final evidenceId = statement.single['evidence_id']! as String;
      final evidence = await tx.query(
        'evidence_items',
        columns: ['provenance_id'],
        where: 'id = ?',
        whereArgs: [evidenceId],
        limit: 1,
      );
      if (evidence.isEmpty) return false;
      final provenanceId = evidence.single['provenance_id']! as String;
      final dependencies = await tx.rawQuery(
        '''SELECT 1 FROM transaction_provenances WHERE provenance_id = ?
           UNION ALL SELECT 1 FROM suggestions WHERE provenance_id = ?
           LIMIT 1''',
        [provenanceId, provenanceId],
      );
      return dependencies.isEmpty;
    });
  }

  @override
  Future<void> removeStatement(String id) async {
    try {
      await database.transaction((tx) async {
        final statement = await tx.query(
          'financial_statements',
          columns: ['evidence_id'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (statement.isEmpty) {
          throw const RepositoryException(
            RepositoryFailureCode.notFound,
            'remove statement',
          );
        }
        final evidenceId = statement.single['evidence_id']! as String;
        final evidence = await tx.query(
          'evidence_items',
          columns: ['provenance_id'],
          where: 'id = ?',
          whereArgs: [evidenceId],
          limit: 1,
        );
        final extractionProvenances = await tx.query(
          'extractions',
          columns: ['provenance_id'],
          where: 'evidence_id = ?',
          whereArgs: [evidenceId],
        );
        // Remove document attachments, not the financial transactions.
        await tx.delete(
          'attachment_links',
          where: 'evidence_id = ?',
          whereArgs: [evidenceId],
        );
        await tx.delete(
          'financial_statements',
          where: 'id = ?',
          whereArgs: [id],
        );
        await tx.delete(
          'evidence_items',
          where: 'id = ?',
          whereArgs: [evidenceId],
        );
        final provenanceIds = <String>{
          ...evidence.map((row) => row['provenance_id']! as String),
          ...extractionProvenances.map(
            (row) => row['provenance_id']! as String,
          ),
        };
        for (final provenanceId in provenanceIds) {
          final remaining = await tx.rawQuery(
            '''SELECT 1 FROM evidence_items WHERE provenance_id = ?
               UNION ALL SELECT 1 FROM extractions WHERE provenance_id = ?
               UNION ALL SELECT 1 FROM transaction_provenances WHERE provenance_id = ?
               UNION ALL SELECT 1 FROM suggestions WHERE provenance_id = ?
               LIMIT 1''',
            [provenanceId, provenanceId, provenanceId, provenanceId],
          );
          if (remaining.isEmpty) {
            await tx.delete(
              'provenances',
              where: 'id = ?',
              whereArgs: [provenanceId],
            );
          }
        }
      });
    } on DatabaseException catch (error) {
      throw mapDatabaseException(error, 'remove statement');
    }
  }

  @override
  Future<void> saveRowTransactions(
    List<StatementRowTransaction> values,
  ) => _mapped(
    'save statement row transactions',
    () => database.transaction((tx) async {
      final statementIds = <String>{};
      for (final value in values) {
        if (value.transaction case final transaction?) {
          await SqliteTransactionRepository.saveWithExecutor(tx, transaction);
        } else if (value.row.status == StatementRowStatus.linked) {
          final target = await tx.query(
            'transactions',
            columns: ['id'],
            where: 'id = ? AND status = ?',
            whereArgs: [value.row.transactionId, TransactionStatus.active.name],
          );
          final occupied = await tx.query(
            'statement_rows',
            columns: ['id'],
            where: 'transaction_id = ? AND status IN (?, ?)',
            whereArgs: [
              value.row.transactionId,
              StatementRowStatus.saved.name,
              StatementRowStatus.linked.name,
            ],
          );
          if (target.isEmpty || occupied.isNotEmpty) {
            throw const RepositoryException(
              RepositoryFailureCode.constraint,
              'link eligible statement transaction once',
            );
          }
        }
        if (value.evidenceLink case final link?) {
          await tx.insert('attachment_links', {
            'id': link.id.value,
            'transaction_id': link.transactionId.value,
            'evidence_id': link.evidenceId.value,
            'created_at': link.createdAt.toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        final count = await tx.update(
          'statement_rows',
          _row(value.row),
          where: 'id = ? AND status NOT IN (?, ?)',
          whereArgs: [
            value.row.id,
            StatementRowStatus.saved.name,
            StatementRowStatus.linked.name,
          ],
        );
        if (count != 1) {
          throw const RepositoryException(
            RepositoryFailureCode.constraint,
            'complete statement row once',
          );
        }
        statementIds.add(value.row.statementId);
      }
      for (final statementId in statementIds) {
        final latest = values
            .where((value) => value.row.statementId == statementId)
            .map((value) => value.row.updatedAt)
            .fold<DateTime?>(null, (current, value) {
              if (current == null || value.isAfter(current)) return value;
              return current;
            });
        if (latest != null) {
          await refreshStatementStatus(tx, statementId, latest);
        }
      }
    }),
  );

  @override
  Future<void> saveRowTransaction(StatementRow row, Transaction transaction) =>
      _mapped(
        'save statement row transaction',
        () => database.transaction((tx) async {
          await SqliteTransactionRepository.saveWithExecutor(tx, transaction);
          final count = await tx.update(
            'statement_rows',
            _row(row),
            where: 'id = ? AND status NOT IN (?, ?)',
            whereArgs: [
              row.id,
              StatementRowStatus.saved.name,
              StatementRowStatus.linked.name,
            ],
          );
          if (count != 1) {
            throw const RepositoryException(
              RepositoryFailureCode.constraint,
              'complete statement row once',
            );
          }
          await refreshStatementStatus(tx, row.statementId, row.updatedAt);
        }),
      );

  @override
  Future<void> linkRow(StatementRow row) async {
    try {
      await database.transaction((tx) async {
        final occupied = await tx.query(
          'statement_rows',
          columns: ['id'],
          where: 'statement_id = ? AND transaction_id = ? AND status IN (?, ?)',
          whereArgs: [
            row.statementId,
            row.transactionId,
            StatementRowStatus.saved.name,
            StatementRowStatus.linked.name,
          ],
        );
        if (occupied.isNotEmpty) {
          throw const RepositoryException(
            RepositoryFailureCode.constraint,
            'link eligible statement transaction once',
          );
        }
        final count = await tx.update(
          'statement_rows',
          _row(row),
          where: 'id = ? AND status NOT IN (?, ?)',
          whereArgs: [
            row.id,
            StatementRowStatus.saved.name,
            StatementRowStatus.linked.name,
          ],
        );
        if (count != 1) {
          throw const RepositoryException(
            RepositoryFailureCode.constraint,
            'link statement row once',
          );
        }
        await refreshStatementStatus(tx, row.statementId, row.updatedAt);
      });
    } on DatabaseException catch (error) {
      throw mapDatabaseException(error, 'link statement row');
    }
  }

  static Future<void> refreshStatementStatus(
    DatabaseExecutor tx,
    String statementId,
    DateTime updatedAt,
  ) async {
    final parents = await tx.rawQuery(
      '$_statementsWithProgress WHERE s.id = ?',
      [statementId],
    );
    final parent = parents.firstOrNull;
    if (parent == null || parent['status'] == StatementStatus.archived.name) {
      return;
    }
    final status = parent['effective_status'] as String;
    await tx.update(
      'financial_statements',
      {'status': status, 'updated_at': updatedAt.toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [statementId],
    );
  }

  static Map<String, Object?> _statementRow(FinancialStatement v) => {
    'id': v.id,
    'evidence_id': v.evidenceId,
    'payment_source_id': v.paymentSourceId,
    'status': v.status.name,
    'institution': v.institution,
    'masked_account_identifier': v.maskedAccountIdentifier,
    'period_start': _date(v.periodStart),
    'period_end': _date(v.periodEnd),
    'statement_date': _date(v.statementDate),
    'currency': v.currency,
    'opening_balance': v.openingBalance,
    'closing_balance': v.closingBalance,
    'original_filename': v.originalFilename,
    'raw_text_reference': v.rawTextReference,
    'extraction_message': v.extractionMessage,
    'created_at': v.createdAt.toUtc().toIso8601String(),
    'updated_at': v.updatedAt.toUtc().toIso8601String(),
  };

  static FinancialStatement _statement(Map<String, Object?> r) =>
      FinancialStatement(
        id: r['id']! as String,
        evidenceId: r['evidence_id']! as String,
        paymentSourceId: r['payment_source_id'] as String?,
        status: StatementStatus.values.byName(
          (r['effective_status'] ?? r['status'])! as String,
        ),
        institution: r['institution'] as String?,
        maskedAccountIdentifier: r['masked_account_identifier'] as String?,
        periodStart: _parseDate(r['period_start']),
        periodEnd: _parseDate(r['period_end']),
        statementDate: _parseDate(r['statement_date']),
        currency: r['currency'] as String?,
        openingBalance: r['opening_balance'] as String?,
        closingBalance: r['closing_balance'] as String?,
        originalFilename: r['original_filename'] as String?,
        rawTextReference: r['raw_text_reference'] as String?,
        extractionMessage: r['extraction_message'] as String?,
        createdAt: DateTime.parse(r['created_at']! as String),
        updatedAt: DateTime.parse(r['updated_at']! as String),
      );

  static Map<String, Object?> _row(StatementRow v) => {
    'id': v.id,
    'statement_id': v.statementId,
    'position': v.position,
    'original_text': v.originalText,
    'transaction_date': _date(v.transactionDate),
    'posting_date': _date(v.postingDate),
    'description': v.description,
    'merchant_descriptor': v.merchantDescriptor,
    'amount': v.amount,
    'currency': v.currency,
    'direction': v.direction,
    'row_kind': v.kind.name,
    'confidence': v.confidence,
    'source_context': v.sourceContext,
    'status': v.status.name,
    'transaction_id': v.transactionId,
    'merchant_id': v.merchantId,
    'category_id': v.categoryId,
    'subcategory_id': v.subcategoryId,
    'tag_ids': jsonEncode(v.tagIds),
    'payment_source_id': v.paymentSourceId,
    'source_reference_id': v.sourceReferenceId,
    'review_reason': v.reviewReason,
    'disposition_reason': v.dispositionReason,
    'status_before_skip': v.statusBeforeSkip?.name,
    'created_at': v.createdAt.toUtc().toIso8601String(),
    'updated_at': v.updatedAt.toUtc().toIso8601String(),
  };

  static StatementRow _statementRowFromDb(Map<String, Object?> r) =>
      StatementRow(
        id: r['id']! as String,
        statementId: r['statement_id']! as String,
        position: r['position']! as int,
        originalText: r['original_text']! as String,
        transactionDate: _parseDate(r['transaction_date']),
        postingDate: _parseDate(r['posting_date']),
        description: r['description'] as String?,
        merchantDescriptor: r['merchant_descriptor'] as String?,
        amount: r['amount'] as String?,
        currency: r['currency'] as String?,
        direction: r['direction'] as String?,
        // Earlier versions staged identified transfers with the default kind.
        // Preserve rows that already produced a canonical transaction.
        kind: switch (r) {
          {
            'row_kind': 'other',
            'direction': 'transfer',
            'transaction_id': null,
            'status': 'pending' || 'unresolved' || 'deferred' || 'skipped',
          } =>
            StatementRowKind.payment,
          _ => StatementRowKind.values.byName(r['row_kind']! as String),
        },
        confidence: (r['confidence'] as num?)?.toDouble(),
        sourceContext: r['source_context'] as String?,
        status: StatementRowStatus.values.byName(r['status']! as String),
        transactionId: r['transaction_id'] as String?,
        merchantId: r['merchant_id'] as String?,
        categoryId: r['category_id'] as String?,
        subcategoryId: r['subcategory_id'] as String?,
        tagIds: _decodeTags(r['tag_ids']),
        paymentSourceId: r['payment_source_id'] as String?,
        sourceReferenceId: r['source_reference_id'] as String?,
        reviewReason: r['review_reason'] as String?,
        dispositionReason: r['disposition_reason'] as String?,
        statusBeforeSkip: r['status_before_skip'] == null
            ? null
            : StatementRowStatus.values.byName(
                r['status_before_skip']! as String,
              ),
        createdAt: DateTime.parse(r['created_at']! as String),
        updatedAt: DateTime.parse(r['updated_at']! as String),
      );

  static String? _date(DateTime? value) =>
      value?.toIso8601String().substring(0, 10);
  static DateTime? _parseDate(Object? value) =>
      value == null ? null : DateTime.parse(value as String);

  static List<String> _decodeTags(Object? value) {
    if (value is! String || value.isEmpty) return const [];
    final decoded = jsonDecode(value);
    return decoded is List
        ? decoded.whereType<String>().toList(growable: false)
        : const [];
  }

  Future<T> _mapped<T>(String operation, Future<T> Function() action) async {
    try {
      return await action();
    } on DatabaseException catch (error) {
      final mapped = mapDatabaseException(error, operation);
      try {
        final version = await database.connection.getVersion();
        final columns = await database.connection.rawQuery(
          'PRAGMA table_info(statement_rows)',
        );
        final hasDispositionColumn = columns.any(
          (row) => row['name'] == 'status_before_skip',
        );
        throw RepositoryException(
          mapped.code,
          mapped.operation,
          detail:
              '${mapped.detail ?? 'sqlite error'}; '
              'db_version=$version; '
              'statement_rows.status_before_skip=$hasDispositionColumn',
        );
      } on RepositoryException {
        rethrow;
      } catch (_) {
        throw mapped;
      }
    }
  }
}
