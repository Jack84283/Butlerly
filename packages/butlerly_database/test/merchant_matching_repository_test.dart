import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('aliases, patterns, and rules survive database reload', () async {
    final directory = await Directory.systemTemp.createTemp('butlerly-match-');
    final databasePath = '${directory.path}/butlerly.db';
    final schema = await File('database/schema/v1.sql').readAsString();
    final now = DateTime.utc(2026, 9, 1, 12);
    final merchant = Merchant(
      id: MerchantId('merchant.costco'),
      name: 'Costco',
      rawName: 'COSTCO #1234',
    );

    Future<ButlerlyDatabase> openDatabase() async {
      final value = ButlerlyDatabase(
        factory: databaseFactoryFfi,
        path: databasePath,
        schemaSql: schema,
      );
      await value.open();
      return value;
    }

    try {
      var database = await openDatabase();
      await SqliteMerchantRepository(database).save(merchant);
      final aliases = SqliteMerchantAliasRepository(database);
      final patterns = SqliteMerchantNormalizationPatternRepository(database);
      final rules = SqliteTransactionRuleRepository(database);
      final alias = MerchantAlias(
        id: MerchantAliasId('alias.costco'),
        merchantId: merchant.id,
        alias: 'Costco Store 1234',
        createdAt: now,
        updatedAt: now,
      );
      final pattern = MerchantNormalizationPattern(
        id: MerchantNormalizationPatternId('pattern.costco'),
        merchantId: merchant.id,
        pattern: 'COSTCO #1234',
        createdAt: now,
        updatedAt: now,
      );
      final rule = TransactionRule(
        id: TransactionRuleId('rule.costco'),
        name: 'Classify Costco',
        priority: 2,
        descriptionContains: 'fuel',
        assignCategoryId: CategoryId('category.transport'),
        createdAt: now,
        updatedAt: now,
      );
      await aliases.save(alias);
      await expectLater(
        aliases.save(
          MerchantAlias(
            id: MerchantAliasId('alias.duplicate'),
            merchantId: merchant.id,
            alias: 'Costco Store 5678',
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsA(isA<RepositoryException>()),
      );
      expect((await aliases.listForMerchant(merchant.id)).single.id, alias.id);
      await aliases.save(alias);
      await patterns.save(pattern);
      await rules.save(rule);
      await database.connection.execute('DROP INDEX idx_merchants_descriptor');
      await database.close();

      database = await openDatabase();
      addTearDown(database.close);
      await SqliteMerchantRepository(database).save(
        Merchant(id: MerchantId('merchant.empty'), name: 'Empty merchant'),
      );
      final other = Merchant(
        id: MerchantId('merchant.empty'),
        name: 'Empty merchant',
      );
      final otherAlias = MerchantAlias(
        id: MerchantAliasId('alias.conflict'),
        merchantId: other.id,
        alias: 'Costco Store 9876',
        createdAt: now,
        updatedAt: now,
      );
      final lookup = SqliteMerchantRepository(database);
      expect(
        (await lookup.findExactDescriptorOwners(
          alias.normalizedAlias,
        )).single.id,
        merchant.id,
      );
      expect(
        (await lookup.findExactDescriptorOwners(
          merchant.normalizedName,
        )).single.id,
        merchant.id,
      );
      expect(
        await lookup.findExactDescriptorOwners('unmatched descriptor'),
        isEmpty,
      );
      final plan = await database.connection.rawQuery(
        "EXPLAIN QUERY PLAN SELECT DISTINCT m.* FROM merchant_aliases a "
        "JOIN merchants m ON m.id = a.merchant_id "
        "WHERE a.normalized_alias = ? AND a.status = 'active' "
        "UNION SELECT m.* FROM merchants m "
        "WHERE m.normalized_name = ? AND m.status = 'active'",
        [alias.normalizedAlias, alias.normalizedAlias],
      );
      final details = plan.map((row) => row['detail']).join(' ');
      expect(details, contains('idx_merchant_aliases_descriptor'));
      expect(details, contains('idx_merchants_descriptor'));
      final repository = SqliteMerchantAliasRepository(database);
      await expectLater(
        repository.save(otherAlias),
        throwsA(isA<RepositoryException>()),
      );
      await expectLater(
        SqliteMerchantMatchingConfigurationRepository(
          database,
        ).saveConfiguration(
          merchant: other,
          aliases: [otherAlias],
          patterns: const [],
        ),
        throwsA(isA<RepositoryException>()),
      );
      await expectLater(
        repository.save(
          MerchantAlias(
            id: alias.id,
            merchantId: other.id,
            alias: 'Different descriptor',
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsA(isA<RepositoryException>()),
      );
      expect(await repository.listForMerchant(other.id), isEmpty);
      expect((await repository.findById(alias.id))?.merchantId, merchant.id);
      final listedMerchants = await SqliteMerchantRepository(
        database,
      ).listAll();
      expect(listedMerchants, hasLength(2));
      expect(
        listedMerchants
            .singleWhere((value) => value.id == merchant.id)
            .aliases
            .single
            .alias,
        alias.alias,
      );
      final loadedMerchant = await SqliteMerchantRepository(
        database,
      ).findById(merchant.id);
      expect(loadedMerchant?.rawName, 'COSTCO #1234');
      expect(loadedMerchant?.aliases.single.alias, alias.alias);
      expect(
        loadedMerchant?.normalizationPatterns.single.pattern,
        pattern.pattern,
      );
      expect(
        (await SqliteMerchantAliasRepository(
          database,
        ).listForMerchant(merchant.id)).single.normalizedAlias,
        'costco',
      );
      expect(
        (await SqliteTransactionRuleRepository(database).listAll()).single,
        isA<TransactionRule>()
            .having((value) => value.name, 'name', rule.name)
            .having((value) => value.priority, 'priority', 2)
            .having(
              (value) => value.assignCategoryId,
              'assignCategoryId',
              CategoryId('category.transport'),
            ),
      );

      await SqliteMerchantAliasRepository(database).remove(alias.id);
      await SqliteMerchantNormalizationPatternRepository(
        database,
      ).remove(pattern.id);
      await SqliteTransactionRuleRepository(database).remove(rule.id);
      expect(
        await SqliteMerchantRepository(database).findById(merchant.id),
        isNotNull,
      );
      expect(
        await SqliteMerchantAliasRepository(
          database,
        ).listForMerchant(merchant.id),
        isEmpty,
      );
    } finally {
      await Directory(directory.path).delete(recursive: true);
    }
  });

  test(
    'merchant matching configuration rolls back on a constraint failure',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butlerly-match-',
      );
      final databasePath = '${directory.path}/butlerly.db';
      final schema = await File('database/schema/v1.sql').readAsString();
      final now = DateTime.utc(2026, 9, 1, 12);
      final merchant = Merchant(
        id: MerchantId('merchant.costco'),
        name: 'Costco',
        rawName: 'COSTCO #1234',
      );
      final originalAlias = MerchantAlias(
        id: MerchantAliasId('alias.original'),
        merchantId: merchant.id,
        alias: 'Costco original',
        createdAt: now,
        updatedAt: now,
      );

      final database = ButlerlyDatabase(
        factory: databaseFactoryFfi,
        path: databasePath,
        schemaSql: schema,
      );
      try {
        await database.open();
        await SqliteMerchantRepository(database).save(merchant);
        final configuration = SqliteMerchantMatchingConfigurationRepository(
          database,
        );
        await configuration.saveConfiguration(
          merchant: merchant,
          aliases: [originalAlias],
          patterns: const [],
        );

        final duplicateAlias = MerchantAlias(
          id: MerchantAliasId('alias.duplicate'),
          merchantId: merchant.id,
          alias: 'Costco original',
          createdAt: now,
          updatedAt: now,
        );
        final changedMerchant = Merchant(
          id: merchant.id,
          name: 'Changed Costco',
          rawName: merchant.rawName,
        );

        await expectLater(
          configuration.saveConfiguration(
            merchant: changedMerchant,
            aliases: [originalAlias, duplicateAlias],
            patterns: const [],
          ),
          throwsA(isA<RepositoryException>()),
        );

        final restored = await SqliteMerchantRepository(
          database,
        ).findById(merchant.id);
        expect(restored?.name, merchant.name);
        expect(restored?.aliases.single.alias, originalAlias.alias);
        expect(
          (await SqliteMerchantAliasRepository(
            database,
          ).listForMerchant(merchant.id)).single,
          isA<MerchantAlias>()
              .having((value) => value.id, 'id', originalAlias.id)
              .having((value) => value.alias, 'alias', originalAlias.alias),
        );
      } finally {
        await database.close();
        await Directory(directory.path).delete(recursive: true);
      }
    },
  );
}
