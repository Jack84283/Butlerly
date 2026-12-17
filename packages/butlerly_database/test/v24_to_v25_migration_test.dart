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
              '      payment_source_id TEXT REFERENCES payment_sources(id),\n'
              "      provenance TEXT NOT NULL DEFAULT 'unknown' CHECK(provenance IN ('unknown', 'userConfirmed', 'manual', 'inferred')),\n",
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
      targetVersion: 25,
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
    for (final merchant in [
      ('global', 'Global'),
      ('scoped', 'Scoped'),
      ('sq-solutions', 'SQ Solutions'),
      ('solutions', 'Solutions'),
    ]) {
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
    await legacy.connection.insert('merchant_aliases', {
      'id': 'alias.square-canonical',
      'merchant_id': 'global',
      'alias': 'ABC Cafe',
      'normalized_alias': 'abc cafe',
      'status': 'archived',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('merchant_aliases', {
      'id': 'alias.square',
      'merchant_id': 'global',
      'alias': 'SQ *ABC Cafe',
      'normalized_alias': 'sq abc cafe',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('merchant_aliases', {
      'id': 'alias.number',
      'merchant_id': 'global',
      'alias': '76 Gas',
      'normalized_alias': 'gas',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('merchant_aliases', {
      'id': 'alias.custom-key',
      'merchant_id': 'global',
      'alias': 'Club 54',
      'normalized_alias': 'nightlife club',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('merchant_aliases', {
      'id': 'alias.square-only',
      'merchant_id': 'scoped',
      'alias': 'SQ *Solo Cafe',
      'normalized_alias': 'sq solo cafe',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('merchant_aliases', {
      'id': 'alias.dependency-a',
      'merchant_id': 'scoped',
      'alias': 'SQ *Studio',
      'normalized_alias': 'sq studio',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('merchant_aliases', {
      'id': 'alias.dependency-b',
      'merchant_id': 'scoped',
      'alias': 'Studio 54',
      'normalized_alias': 'studio',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('categories', {
      'id': 'category.cafe',
      'name': 'Cafe',
      'origin': 'user',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('transactions', {
      'id': 'transaction.square',
      'occurred_at': time,
      'amount_coefficient': '1000',
      'amount_scale': 2,
      'currency': 'USD',
      'direction': 'expense',
      'source_type': 'manual',
      'status': 'active',
      'description': 'SQ *ABC Cafe',
      'category_id': 'category.cafe',
      'created_at': time,
      'updated_at': time,
      'normalized_description': 'sq abc cafe',
    });
    await legacy.connection.insert('provenances', {
      'id': 'provenance.square',
      'source_type': 'userEntry',
      'captured_at': time,
      'original_representation': 'SQ *ABC Cafe',
    });
    await legacy.connection.insert('transaction_provenances', {
      'transaction_id': 'transaction.square',
      'provenance_id': 'provenance.square',
    });
    await legacy.connection.insert('transactions', {
      'id': 'transaction.number',
      'occurred_at': time,
      'amount_coefficient': '2000',
      'amount_scale': 2,
      'currency': 'USD',
      'direction': 'expense',
      'source_type': 'manual',
      'status': 'active',
      'description': '76 Gas',
      'category_id': 'category.cafe',
      'created_at': time,
      'updated_at': time,
      'normalized_description': 'gas',
    });
    await legacy.connection.insert('provenances', {
      'id': 'provenance.number',
      'source_type': 'userEntry',
      'captured_at': time,
      'original_representation': '76 Gas',
    });
    await legacy.connection.insert('transaction_provenances', {
      'transaction_id': 'transaction.number',
      'provenance_id': 'provenance.number',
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
    expect(legacyAlias['provenance'], 'unknown');
    expect(legacyAlias['created_at'], time);
    expect(legacyAlias['updated_at'], time);
    final squareAlias = (await upgraded.connection.query(
      'merchant_aliases',
      where: 'id = ?',
      whereArgs: ['alias.square'],
    )).single;
    expect(squareAlias['normalized_alias'], 'abc cafe');
    final archivedSquareAlias = (await upgraded.connection.query(
      'merchant_aliases',
      where: 'id = ?',
      whereArgs: ['alias.square-canonical'],
    )).single;
    expect(archivedSquareAlias['status'], 'archived');
    expect(archivedSquareAlias['normalized_alias'], 'abc cafe');
    final squareTransaction = (await upgraded.connection.query(
      'transactions',
      where: 'id = ?',
      whereArgs: ['transaction.square'],
    )).single;
    expect(squareTransaction['normalized_description'], 'abc cafe');
    final numberedAlias = (await upgraded.connection.query(
      'merchant_aliases',
      where: 'id = ?',
      whereArgs: ['alias.number'],
    )).single;
    expect(numberedAlias['normalized_alias'], '76 gas');
    final customAlias = (await upgraded.connection.query(
      'merchant_aliases',
      where: 'id = ?',
      whereArgs: ['alias.custom-key'],
    )).single;
    expect(customAlias['normalized_alias'], 'nightlife club');
    final squareOnlyAlias = (await upgraded.connection.query(
      'merchant_aliases',
      where: 'id = ?',
      whereArgs: ['alias.square-only'],
    )).single;
    expect(squareOnlyAlias['normalized_alias'], 'solo cafe');
    final dependentAliases = await upgraded.connection.query(
      'merchant_aliases',
      columns: ['id', 'normalized_alias'],
      where: 'id IN (?, ?)',
      whereArgs: ['alias.dependency-a', 'alias.dependency-b'],
      orderBy: 'id',
    );
    expect(dependentAliases, [
      {'id': 'alias.dependency-a', 'normalized_alias': 'studio'},
      {'id': 'alias.dependency-b', 'normalized_alias': 'studio 54'},
    ]);
    final numberedTransaction = (await upgraded.connection.query(
      'transactions',
      where: 'id = ?',
      whereArgs: ['transaction.number'],
    )).single;
    expect(numberedTransaction['normalized_description'], '76 gas');
    final historical = SqliteTransactionRepository(upgraded);
    expect(
      await historical.findClassificationCandidates(
        normalizedDescription: normalizeMerchantName('SQ *ABC Cafe'),
      ),
      hasLength(1),
    );
    expect(
      (await historical.findClassificationCandidates(
        normalizedDescription: normalizeMerchantName('76 Gas'),
      )).single.id,
      TransactionId('transaction.number'),
    );

    final aliases = SqliteMerchantAliasRepository(upgraded);
    await aliases.save(
      MerchantAlias(
        id: MerchantAliasId('alias.scoped'),
        merchantId: MerchantId('scoped'),
        alias: 'ABC Services',
        paymentSourceId: PaymentSourceId('source-stable'),
        provenance: MerchantAliasProvenance.userConfirmed,
        createdAt: DateTime.parse(time),
        updatedAt: DateTime.parse(time),
      ),
    );
    await aliases.save(
      MerchantAlias(
        id: MerchantAliasId('alias.inferred-conflict'),
        merchantId: MerchantId('global'),
        alias: 'ABC Services',
        paymentSourceId: PaymentSourceId('source-stable'),
        provenance: MerchantAliasProvenance.inferred,
        createdAt: DateTime.parse(time),
        updatedAt: DateTime.parse(time),
      ),
    );
    final lookup = SqliteMerchantRepository(upgraded);
    expect(
      (await lookup.findExactDescriptorOwners(
        normalizeMerchantName('SQ *ABC Cafe'),
      )).single.id,
      MerchantId('global'),
    );
    expect(
      (await lookup.findExactDescriptorOwners('76 gas')).single.id,
      MerchantId('global'),
    );
    expect(
      (await lookup.findExactDescriptorOwners('solo cafe')).single.id,
      MerchantId('scoped'),
    );
    expect(
      (await lookup.findExactDescriptorOwners('solutions')).single.id,
      MerchantId('solutions'),
    );
    expect(
      (await lookup.findExactDescriptorOwners('sq solutions')).single.id,
      MerchantId('sq-solutions'),
    );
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
    final migratedMerchant = (await lookup.findById(MerchantId('global')))!;
    await SqliteMerchantMatchingConfigurationRepository(
      upgraded,
    ).saveConfiguration(
      merchant: migratedMerchant,
      aliases: migratedMerchant.aliases
          .where((alias) => alias.paymentSourceId == null)
          .toList(growable: false),
      patterns: migratedMerchant.normalizationPatterns.toList(growable: false),
    );
    expect(
      (await aliases.listForMerchant(
        MerchantId('global'),
      )).map((value) => value.id.value),
      containsAll(['alias.square-canonical', 'alias.square']),
    );
    final inferred = await aliases.findById(
      MerchantAliasId('alias.inferred-conflict'),
    );
    expect(inferred?.merchantId, MerchantId('global'));
    expect(inferred?.paymentSourceId, PaymentSourceId('source-stable'));
    expect(inferred?.provenance, MerchantAliasProvenance.inferred);
    expect(
      (await lookup.findExactDescriptorOwners(
        'abc services',
        paymentSourceId: PaymentSourceId('source-stable'),
      )).single.id,
      MerchantId('scoped'),
    );
    await upgraded.close();
    await upgraded.open();
    expect(
      (await aliases.findById(MerchantAliasId('alias.scoped')))?.provenance,
      MerchantAliasProvenance.userConfirmed,
    );
    expect(await upgraded.passesIntegrityCheck(), isTrue);
  });
}
