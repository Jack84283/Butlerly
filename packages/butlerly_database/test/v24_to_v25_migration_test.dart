import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

import 'support/deployment_sql.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('v25 preserves v24 aliases as global and adds stable source scope', () async {
    final directory = await Directory.systemTemp.createTemp('butlerly-v25-');
    final path = '${directory.path}/legacy.db';
    final current = await File('database/schema/v1.sql').readAsString();
    final legacySchema = withoutV24MerchantGuards(current)
        .replaceFirst(
          '      normalized_alias TEXT NOT NULL,\n'
              '      payment_source_id TEXT REFERENCES payment_sources(id),\n',
          '      normalized_alias TEXT NOT NULL,\n',
        )
        .replaceFirst(
          '      updated_at TEXT NOT NULL\n    );\n\nCREATE TABLE merchant_normalization_patterns',
          '      updated_at TEXT NOT NULL,\n'
              '      UNIQUE(merchant_id, normalized_alias)\n'
              '    );\n\nCREATE TABLE merchant_normalization_patterns',
        )
        .replaceFirst(
          'CREATE INDEX idx_merchant_aliases_descriptor\n'
              '  ON merchant_aliases(normalized_alias, payment_source_id, status, merchant_id);\n',
          '',
        );
    final legacy = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: legacySchema,
      targetVersion: 24,
    );
    final upgraded = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: current,
      migrations: {25: await migrationSqlForVersion(25)},
    );
    addTearDown(() async {
      await legacy.close();
      await upgraded.close();
      await directory.delete(recursive: true);
    });
    const time = '2026-12-01T00:00:00.000Z';

    await legacy.open();
    await legacy.connection.execute(
      'CREATE TABLE merchant_alias_restore_context ('
      'id INTEGER PRIMARY KEY NOT NULL CHECK(id = 1))',
    );
    for (final merchant in [('global', 'Global'), ('scoped', 'Scoped')]) {
      await legacy.connection.insert('merchants', {
        'id': merchant.$1,
        'name': merchant.$2,
        'normalized_name': merchant.$2.toLowerCase(),
        'status': 'active',
        'created_at': time,
        'updated_at': time,
      });
    }
    await legacy.connection.insert('payment_sources', {
      'id': 'source-stable',
      'name': 'Historical Card',
      'type': 'card',
      'status': 'archived',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('merchant_aliases', {
      'id': 'alias.legacy',
      'merchant_id': 'global',
      'alias': 'ABC Services',
      'normalized_alias': 'abc services',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.close();

    await upgraded.open();
    expect(await upgraded.connection.getVersion(), 25);
    final legacyAlias = (await upgraded.connection.query(
      'merchant_aliases',
      where: 'id = ?',
      whereArgs: ['alias.legacy'],
    )).single;
    expect(legacyAlias['payment_source_id'], isNull);
    expect(legacyAlias['created_at'], time);
    expect(legacyAlias['updated_at'], time);

    final aliases = SqliteMerchantAliasRepository(upgraded);
    await aliases.save(
      MerchantAlias(
        id: MerchantAliasId('alias.scoped'),
        merchantId: MerchantId('scoped'),
        alias: 'ABC Services',
        paymentSourceId: PaymentSourceId('source-stable'),
        createdAt: DateTime.parse(time),
        updatedAt: DateTime.parse(time),
      ),
    );
    final lookup = SqliteMerchantRepository(upgraded);
    expect(
      (await lookup.findExactDescriptorOwners('abc services')).single.id,
      MerchantId('global'),
    );
    expect(
      (await lookup.findExactDescriptorOwners(
        'abc services',
        paymentSourceId: PaymentSourceId('source-stable'),
      )).single.id,
      MerchantId('scoped'),
    );
    expect(await upgraded.passesIntegrityCheck(), isTrue);
  });
}
