import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

import 'support/deployment_sql.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('v21 to v22 removes statement transaction relationships', () async {
    final directory = await Directory.systemTemp.createTemp('butlerly-v22-');
    final path = '${directory.path}/legacy.db';
    final current = await File('database/schema/v1.sql').readAsString();
    final legacy = current.replaceFirst(
      '      created_at TEXT NOT NULL,\n      updated_at TEXT NOT NULL,\n      merchant_id TEXT REFERENCES merchants(id),',
      '      transaction_id TEXT REFERENCES transactions(id),\n'
          '      created_at TEXT NOT NULL,\n      updated_at TEXT NOT NULL,\n'
          '      merchant_id TEXT REFERENCES merchants(id),',
    );
    final old = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: legacy,
      targetVersion: 21,
    );
    final upgraded = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: current,
      migrations: {22: await migrationSqlForVersion(22)},
    );
    addTearDown(() async {
      await old.close();
      await upgraded.close();
      await directory.delete(recursive: true);
    });
    await old.open();
    const timestamp = '2026-12-01T12:00:00.000Z';
    await old.connection.insert('provenances', {
      'id': 'p',
      'source_type': 'import',
      'captured_at': timestamp,
    });
    await old.connection.insert('evidence_items', {
      'id': 'e',
      'type': 'document',
      'original_name': 'statement.pdf',
      'media_type': 'application/pdf',
      'provenance_id': 'p',
      'created_at': timestamp,
    });
    await old.connection.insert('financial_statements', {
      'id': 's',
      'evidence_id': 'e',
      'status': 'completed',
      'created_at': timestamp,
      'updated_at': timestamp,
    });
    await old.connection.insert('transactions', {
      'id': 'legacy-transaction',
      'occurred_at': timestamp,
      'amount_coefficient': '1200',
      'amount_scale': 2,
      'currency': 'USD',
      'direction': 'expense',
      'source_type': 'statement',
      'status': 'active',
      'created_at': timestamp,
      'updated_at': timestamp,
      'transaction_date': '2026-12-01',
      'normalized_description': '',
    });
    await old.connection.insert('attachment_links', {
      'id': 'legacy-statement-link',
      'transaction_id': 'legacy-transaction',
      'evidence_id': 'e',
      'created_at': timestamp,
    });
    await old.connection.insert('statement_rows', {
      'id': 'r',
      'statement_id': 's',
      'position': 0,
      'original_text': 'Coffee',
      'row_kind': 'purchase',
      'status': 'saved',
      'transaction_id': 'legacy-transaction',
      'created_at': timestamp,
      'updated_at': timestamp,
    });
    await old.close();

    await upgraded.open();
    expect(await upgraded.connection.getVersion(), 22);
    final columns = await upgraded.connection.rawQuery(
      'PRAGMA table_info(statement_rows)',
    );
    expect(
      columns.map((row) => row['name']),
      isNot(contains('transaction_id')),
    );
    final row = (await SqliteStatementRepository(
      upgraded,
    ).listRows('s')).single;
    expect(row.status, StatementRowStatus.saved);
    expect(row.transactionId, isNull);
    expect(
      await upgraded.connection.query(
        'transactions',
        where: 'id = ?',
        whereArgs: ['legacy-transaction'],
      ),
      hasLength(1),
    );
    expect(
      await upgraded.connection.query(
        'attachment_links',
        where: 'evidence_id = ?',
        whereArgs: ['e'],
      ),
      isEmpty,
    );
    expect(await upgraded.passesIntegrityCheck(), isTrue);
  });
}
