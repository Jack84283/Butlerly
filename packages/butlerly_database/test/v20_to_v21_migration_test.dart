import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

import 'support/deployment_sql.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'v20 to v21 preserves unknown historical merchant descriptors',
    () async {
      final directory = await Directory.systemTemp.createTemp('butlerly-v21-');
      final path = '${directory.path}/legacy.db';
      final current = await File('database/schema/v1.sql').readAsString();
      final legacy = current.replaceFirst(
        '      merchant_descriptor TEXT,\n',
        '',
      );
      expect(legacy, isNot(current));
      final old = ButlerlyDatabase(
        factory: databaseFactoryFfi,
        path: path,
        schemaSql: legacy,
        targetVersion: 20,
      );
      final upgraded = ButlerlyDatabase(
        factory: databaseFactoryFfi,
        path: path,
        schemaSql: current,
        migrations: {21: await migrationSqlForVersion(21)},
        targetVersion: 21,
      );
      addTearDown(() async {
        await old.close();
        await upgraded.close();
        await directory.delete(recursive: true);
      });
      await old.open();
      const timestamp = '2026-08-20T12:00:00.000Z';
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
        'status': 'ready',
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      await old.connection.insert('statement_rows', {
        'id': 'r',
        'statement_id': 's',
        'position': 0,
        'original_text': '08/20 ORIGINAL SHOP 12.00',
        'description': 'Edited description',
        'row_kind': 'purchase',
        'status': 'pending',
        'disposition_reason': 'userCorrected',
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      await old.close();

      await upgraded.open();
      expect(await upgraded.connection.getVersion(), 21);
      final repository = SqliteStatementRepository(upgraded);
      final row = (await repository.listRows('s')).single;
      expect(row.merchantDescriptor, isNull);
      expect(row.description, 'Edited description');
      expect(row.originalText, '08/20 ORIGINAL SHOP 12.00');
      expect(row.dispositionReason, 'userCorrected');
      await repository.updateRow(row);
      await upgraded.close();
      await upgraded.open();
      final reloaded = (await repository.listRows('s')).single;
      expect(reloaded.merchantDescriptor, isNull);
      expect(reloaded.description, row.description);
      expect(reloaded.originalText, row.originalText);
      expect(await upgraded.passesIntegrityCheck(), isTrue);
    },
  );
}
