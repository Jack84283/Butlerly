import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

import 'support/deployment_sql.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  for (final hasTransactionId in [false, true]) {
    test(
      'v22 to v23 ${hasTransactionId ? 'retains' : 'restores'} the statement transaction reference',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'butlerly-v23-',
        );
        final path = '${directory.path}/legacy.db';
        final current = await File('database/schema/v1.sql').readAsString();
        final v22Schema = hasTransactionId
            ? current
            : current.replaceFirst('      transaction_id TEXT,\n', '');
        expect(v22Schema == current, hasTransactionId);
        final old = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          schemaSql: v22Schema,
          targetVersion: 22,
        );
        final upgraded = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: path,
          schemaSql: current,
          targetVersion: 23,
          migrations: {23: await migrationSqlForVersion(23)},
        );
        addTearDown(() async {
          await old.close();
          await upgraded.close();
          await directory.delete(recursive: true);
        });

        await old.open();
        const timestamp = '2026-12-03T12:00:00.000Z';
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
          'id': 'transaction',
          'occurred_at': timestamp,
          'amount_coefficient': '1200',
          'amount_scale': 2,
          'currency': 'USD',
          'direction': 'expense',
          'source_type': 'import',
          'status': 'active',
          'created_at': timestamp,
          'updated_at': timestamp,
          'transaction_date': '2026-12-03',
          'normalized_description': 'coffee',
        });
        await old.connection.insert('statement_rows', {
          'id': 'r',
          'statement_id': 's',
          'position': 0,
          'original_text': 'Coffee',
          'row_kind': 'purchase',
          'status': 'saved',
          if (hasTransactionId) 'transaction_id': 'transaction',
          'created_at': timestamp,
          'updated_at': timestamp,
        });
        await old.close();

        await upgraded.open();

        expect(await upgraded.connection.getVersion(), 23);
        final columns = await upgraded.connection.rawQuery(
          'PRAGMA table_info(statement_rows)',
        );
        expect(columns.map((row) => row['name']), contains('transaction_id'));
        final rows = await upgraded.connection.query('statement_rows');
        expect(rows, hasLength(1));
        expect(
          rows.single['transaction_id'],
          hasTransactionId ? 'transaction' : isNull,
        );
        expect(await upgraded.connection.query('transactions'), hasLength(1));
        expect(
          await SqliteDuplicateCandidateGroupRepository(
            upgraded,
          ).findActiveDuplicateGroups(),
          isEmpty,
        );
        expect(await upgraded.passesIntegrityCheck(), isTrue);
      },
    );
  }
}
