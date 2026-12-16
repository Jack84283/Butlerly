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
        "AND a.payment_source_id IS NULL "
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
    'scoped aliases isolate sources and survive archive and restart',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'butlerly-scope-',
      );
      final databasePath = '${directory.path}/butlerly.db';
      final schema = await File('database/schema/v1.sql').readAsString();
      final now = DateTime.utc(2026, 12, 15, 12);
      final sourceA = PaymentSource(
        id: PaymentSourceId('source-a'),
        name: 'Source A',
        type: PaymentSourceType.card,
      );
      final sourceB = PaymentSource(
        id: PaymentSourceId('source-b'),
        name: 'Source B',
        type: PaymentSourceType.card,
      );
      final global = Merchant(
        id: MerchantId('merchant.global'),
        name: 'Global',
      );
      final scopedA = Merchant(id: MerchantId('merchant.a'), name: 'Scoped A');
      final scopedB = Merchant(id: MerchantId('merchant.b'), name: 'Scoped B');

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
        final sources = SqlitePaymentSourceRepository(database);
        await sources.save(sourceA);
        await sources.save(sourceB);
        final merchants = SqliteMerchantRepository(database);
        for (final merchant in [global, scopedA, scopedB]) {
          await merchants.save(merchant);
        }
        final aliases = SqliteMerchantAliasRepository(database);
        await aliases.save(
          MerchantAlias(
            id: MerchantAliasId('alias.global'),
            merchantId: global.id,
            alias: 'ABC Services',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await aliases.save(
          MerchantAlias(
            id: MerchantAliasId('alias.a'),
            merchantId: scopedA.id,
            alias: 'ABC Services',
            paymentSourceId: sourceA.id,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await aliases.save(
          MerchantAlias(
            id: MerchantAliasId('alias.b'),
            merchantId: scopedB.id,
            alias: 'ABC Services',
            paymentSourceId: sourceB.id,
            createdAt: now,
            updatedAt: now,
          ),
        );

        expect(
          (await merchants.findExactDescriptorOwners(
            'abc services',
            paymentSourceId: sourceA.id,
          )).single.id,
          scopedA.id,
        );
        expect(
          (await merchants.findExactDescriptorOwners(
            'abc services',
            paymentSourceId: sourceB.id,
          )).single.id,
          scopedB.id,
        );
        expect(
          (await merchants.findExactDescriptorOwners('abc services')).single.id,
          global.id,
        );
        final legacySquareAlias = MerchantAlias(
          id: MerchantAliasId('alias.legacy-square'),
          merchantId: scopedA.id,
          alias: 'SQ *ABC Services',
          normalizedAlias: 'sq abc services',
          createdAt: now,
          updatedAt: now,
        );
        await aliases.save(legacySquareAlias);
        expect(
          await merchants.findExactDescriptorOwners('abc services'),
          hasLength(2),
        );
        await aliases.save(
          legacySquareAlias.archive(now.add(const Duration(seconds: 1))),
        );
        expect(
          (await merchants.findExactDescriptorOwners('abc services')).single.id,
          global.id,
        );
        final conflict = MerchantAlias(
          id: MerchantAliasId('alias.b.conflict'),
          merchantId: scopedA.id,
          alias: 'ABC Services',
          paymentSourceId: sourceB.id,
          createdAt: now,
          updatedAt: now,
        );
        await expectLater(
          aliases.save(conflict),
          throwsA(isA<RepositoryException>()),
        );
        await database.transaction((tx) async {
          await tx.insert('merchant_alias_restore_context', {'id': 1});
          await tx.insert('merchant_aliases', {
            'id': conflict.id.value,
            'merchant_id': conflict.merchantId.value,
            'alias': conflict.alias,
            'normalized_alias': conflict.normalizedAlias,
            'payment_source_id': conflict.paymentSourceId!.value,
            'status': conflict.status.name,
            'created_at': conflict.createdAt.toIso8601String(),
            'updated_at': conflict.updatedAt.toIso8601String(),
          });
          await tx.delete('merchant_alias_restore_context');
        });
        expect(
          await merchants.findExactDescriptorOwners(
            'abc services',
            paymentSourceId: sourceB.id,
          ),
          hasLength(2),
        );
        await aliases.save(
          conflict.archive(now.add(const Duration(minutes: 1))),
        );
        expect(
          (await merchants.findExactDescriptorOwners(
            'abc services',
            paymentSourceId: sourceB.id,
          )).single.id,
          scopedB.id,
        );
        await sources.save(sourceA.archive());
        expect(
          (await merchants.findExactDescriptorOwners(
            'abc services',
            paymentSourceId: sourceA.id,
          )).single.id,
          scopedA.id,
        );
        await database.close();

        database = await openDatabase();
        final reopened = SqliteMerchantRepository(database);
        expect(
          (await reopened.findExactDescriptorOwners(
            'abc services',
            paymentSourceId: sourceA.id,
          )).single.id,
          scopedA.id,
        );
        final loaded = await SqliteMerchantAliasRepository(
          database,
        ).findById(MerchantAliasId('alias.a'));
        expect(loaded?.paymentSourceId, sourceA.id);
        await database.close();
      } finally {
        await Directory(directory.path).delete(recursive: true);
      }
    },
  );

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
