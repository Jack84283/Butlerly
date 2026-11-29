import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common/sqlite_api.dart' hide Transaction;

import '../database/butlerly_database.dart';
import 'sqlite_statement_repository.dart';
import 'sqlite_transaction_repository.dart';

final class SqlitePaymentSettlementRepository
    implements PaymentSettlementRepository {
  const SqlitePaymentSettlementRepository(this.database);

  final ButlerlyDatabase database;

  @override
  Future<void> save(PaymentSettlement value) async {
    try {
      await database.transaction((tx) async {
        final existing = await tx.query(
          'payment_settlements',
          where: 'id = ?',
          whereArgs: [value.id.value],
          limit: 1,
        );
        if (existing.isEmpty) {
          await tx.insert('payment_settlements', _row(value));
          return;
        }
        final current = _fromRow(existing.single);
        if (current.payment != value.payment ||
            current.paymentDate != value.paymentDate ||
            current.fundingPaymentSourceId != value.fundingPaymentSourceId) {
          final linked = await tx.query(
            'statement_rows',
            columns: ['id'],
            where: 'status = ? AND source_reference_id = ?',
            whereArgs: [
              StatementRowStatus.settled.name,
              'payment-settlement:${value.id.value}',
            ],
            limit: 1,
          );
          if (linked.isNotEmpty) {
            throw const RepositoryException(
              RepositoryFailureCode.constraint,
              'unlink statement payment evidence before changing settlement facts',
            );
          }
        }
        final updated = await tx.update(
          'payment_settlements',
          _row(value)..remove('payment_source_id'),
          where: 'id = ? AND payment_source_id = ?',
          whereArgs: [value.id.value, value.paymentSourceId.value],
        );
        if (updated != 1) {
          throw const RepositoryException(
            RepositoryFailureCode.constraint,
            'update settlement with its original payment source',
          );
        }
      });
    } on DatabaseException catch (error) {
      throw mapDatabaseException(error, 'save payment settlement');
    }
  }

  @override
  Future<PaymentSettlement?> findById(PaymentSettlementId id) async {
    try {
      final rows = await database.connection.query(
        'payment_settlements',
        where: 'id = ?',
        whereArgs: [id.value],
        limit: 1,
      );
      return rows.isEmpty ? null : _fromRow(rows.single);
    } on DatabaseException catch (error) {
      throw mapDatabaseException(error, 'find payment settlement');
    }
  }

  @override
  Future<List<PaymentSettlement>> listAll() async {
    try {
      final rows = await database.connection.query(
        'payment_settlements',
        orderBy: 'payment_date DESC, id',
      );
      return rows.map(_fromRow).toList(growable: false);
    } on DatabaseException catch (error) {
      throw mapDatabaseException(error, 'list payment settlements');
    }
  }

  @override
  Future<List<Transaction>> listTransactions(
    PaymentSettlement settlement, {
    DateTime? occurredAtFrom,
    DateTime? occurredAtToExclusive,
  }) async {
    final values = await SqliteTransactionRepository(database).query(
      TransactionRepositoryQuery(
        from: DateTime.parse(settlement.periodStart),
        to: DateTime.parse(settlement.periodEnd),
        occurredAtFrom: occurredAtFrom,
        occurredAtToExclusive: occurredAtToExclusive,
        paymentSourceId: settlement.paymentSourceId,
        status: TransactionStatus.active,
      ),
    );
    return values
        .where((value) => value.direction != TransactionDirection.transfer)
        .toList(growable: false);
  }

  @override
  Future<void> remove(PaymentSettlementId id) async {
    try {
      await database.transaction((tx) async {
        final removed = await tx.delete(
          'payment_settlements',
          where: 'id = ?',
          whereArgs: [id.value],
        );
        if (removed == 0) return;
        final reference = 'payment-settlement:${id.value}';
        final statements = await tx.query(
          'statement_rows',
          distinct: true,
          columns: ['statement_id'],
          where: 'status = ? AND source_reference_id = ?',
          whereArgs: [StatementRowStatus.settled.name, reference],
        );
        if (statements.isEmpty) return;
        final now = DateTime.now().toUtc();
        await tx.update(
          'statement_rows',
          {
            'status': StatementRowStatus.unresolved.name,
            'source_reference_id': null,
            'updated_at': now.toIso8601String(),
          },
          where: 'status = ? AND source_reference_id = ?',
          whereArgs: [StatementRowStatus.settled.name, reference],
        );
        for (final statement in statements) {
          await SqliteStatementRepository.refreshStatementStatus(
            tx,
            statement['statement_id']! as String,
            now,
          );
        }
      });
    } on DatabaseException catch (error) {
      throw mapDatabaseException(error, 'remove payment settlement');
    }
  }

  Map<String, Object?> _row(PaymentSettlement value) => {
    'id': value.id.value,
    'payment_source_id': value.paymentSourceId.value,
    if (database.targetVersion >= 20)
      'funding_payment_source_id': value.fundingPaymentSourceId?.value,
    'payment_amount_coefficient': value.payment.amount.coefficient.toString(),
    'payment_amount_scale': value.payment.amount.scale,
    'payment_currency': value.payment.currency.value,
    'payment_date': value.paymentDate,
    'period_start': value.periodStart,
    'period_end': value.periodEnd,
    'statement_balance_coefficient': value.statementBalance?.amount.coefficient
        .toString(),
    'statement_balance_scale': value.statementBalance?.amount.scale,
    'statement_balance_currency': value.statementBalance?.currency.value,
    'status': value.status.name,
    'description': value.description,
    'external_reference': value.externalReference,
    'created_at': value.createdAt.toIso8601String(),
    'updated_at': value.updatedAt.toIso8601String(),
  };

  static PaymentSettlement _fromRow(Map<String, Object?> row) {
    final statementCoefficient =
        row['statement_balance_coefficient'] as String?;
    final statementScale = row['statement_balance_scale'] as int?;
    final statementCurrency = row['statement_balance_currency'] as String?;
    return PaymentSettlement(
      id: PaymentSettlementId(row['id']! as String),
      paymentSourceId: PaymentSourceId(row['payment_source_id']! as String),
      fundingPaymentSourceId: switch (row['funding_payment_source_id']) {
        final String id => PaymentSourceId(id),
        _ => null,
      },
      payment: Money(
        amount: DecimalValue.fromParts(
          coefficient: BigInt.parse(
            row['payment_amount_coefficient']! as String,
          ),
          scale: row['payment_amount_scale']! as int,
        ),
        currency: CurrencyCode(row['payment_currency']! as String),
      ),
      paymentDate: row['payment_date']! as String,
      periodStart: row['period_start']! as String,
      periodEnd: row['period_end']! as String,
      statementBalance:
          statementCoefficient == null ||
              statementScale == null ||
              statementCurrency == null
          ? null
          : Money(
              amount: DecimalValue.fromParts(
                coefficient: BigInt.parse(statementCoefficient),
                scale: statementScale,
              ),
              currency: CurrencyCode(statementCurrency),
            ),
      status: PaymentSettlementStatus.values.byName(row['status']! as String),
      description: row['description'] as String?,
      externalReference: row['external_reference'] as String?,
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }
}
