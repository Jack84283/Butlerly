import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

import 'support/deployment_sql.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('v26 migrates legacy patterns and persists scoped regex rules', () async {
    final directory = await Directory.systemTemp.createTemp('butlerly-v26-');
    final path = '${directory.path}/legacy.db';
    final current = await File('database/schema/v1.sql').readAsString();
    final legacySchema = current.replaceFirst(
      "      pattern_kind TEXT NOT NULL DEFAULT 'substring' CHECK(pattern_kind IN ('substring', 'regex')),\n"
          "      payment_source_id TEXT REFERENCES payment_sources(id) CHECK(pattern_kind = 'regex' OR payment_source_id IS NULL),\n"
          "      provenance TEXT NOT NULL DEFAULT 'unknown' CHECK(provenance IN ('unknown', 'userConfirmed', 'manual', 'inferred')),\n",
      '',
    );
    final legacy = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: legacySchema,
      targetVersion: 25,
    );
    final upgraded = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: path,
      schemaSql: current,
      migrations: {26: await migrationSqlForVersion(26)},
    );
    addTearDown(() async {
      await legacy.close();
      await upgraded.close();
      await directory.delete(recursive: true);
    });
    const time = '2026-12-17T00:00:00.000Z';
    await legacy.open();
    await legacy.connection.insert('merchants', {
      'id': 'merchant',
      'name': 'Merchant',
      'normalized_name': 'merchant',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('payment_sources', {
      'id': 'card',
      'name': 'Card',
      'type': 'card',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.connection.insert('merchant_normalization_patterns', {
      'id': 'legacy-pattern',
      'merchant_id': 'merchant',
      'pattern': 'legacy',
      'normalized_pattern': 'legacy',
      'status': 'active',
      'created_at': time,
      'updated_at': time,
    });
    await legacy.close();
    await upgraded.open();
    expect(await upgraded.connection.getVersion(), 26);
    final repository = SqliteMerchantNormalizationPatternRepository(upgraded);
    final old = (await repository.findById(
      MerchantNormalizationPatternId('legacy-pattern'),
    ))!;
    expect(old.kind, MerchantPatternKind.substring);
    expect(old.paymentSourceId, isNull);
    expect(old.provenance, MerchantAliasProvenance.unknown);
    await expectLater(
      upgraded.connection.update(
        'merchant_normalization_patterns',
        {'payment_source_id': 'card'},
        where: 'id = ?',
        whereArgs: ['legacy-pattern'],
      ),
      throwsA(isA<DatabaseException>()),
    );

    final expression = confirmedMerchantRegexCandidate('COSTCO WHSE #123')!;
    final rule = MerchantNormalizationPattern(
      id: MerchantNormalizationPatternId('regex-pattern'),
      merchantId: MerchantId('merchant'),
      pattern: expression,
      kind: MerchantPatternKind.regex,
      paymentSourceId: PaymentSourceId('card'),
      provenance: MerchantAliasProvenance.userConfirmed,
      createdAt: DateTime.parse(time),
      updatedAt: DateTime.parse(time),
    );
    await repository.save(rule);
    await upgraded.close();
    await upgraded.open();
    final restored = (await repository.findById(rule.id))!;
    expect(restored.pattern, expression);
    expect(restored.kind, MerchantPatternKind.regex);
    expect(restored.paymentSourceId, PaymentSourceId('card'));
    expect(restored.provenance, MerchantAliasProvenance.userConfirmed);
    expect(await upgraded.passesIntegrityCheck(), isTrue);
  });

  test('merchant rename preserves persisted mappings and history', () async {
    final directory = await Directory.systemTemp.createTemp('butlerly-rename-');
    final database = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: '${directory.path}/rename.db',
      schemaSql: await File('database/schema/v1.sql').readAsString(),
    );
    addTearDown(() async {
      await database.close();
      await directory.delete(recursive: true);
    });
    await database.open();
    final merchants = SqliteMerchantRepository(database);
    final id = MerchantId('merchant');
    final source = PaymentSourceId('card');
    final now = DateTime.utc(2026, 12, 17);
    await merchants.save(Merchant(id: id, name: 'Original'));
    await SqlitePaymentSourceRepository(database).save(
      PaymentSource(id: source, name: 'Card', type: PaymentSourceType.card),
    );
    final aliases = SqliteMerchantAliasRepository(database);
    for (final scope in [null, source]) {
      await aliases.save(
        MerchantAlias(
          id: MerchantAliasId('alias.${scope?.value ?? 'global'}'),
          merchantId: id,
          alias: 'COSTCO WHSE #123',
          paymentSourceId: scope,
          provenance: MerchantAliasProvenance.userConfirmed,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    final patterns = SqliteMerchantNormalizationPatternRepository(database);
    for (final status in MerchantMatchingStatus.values) {
      await patterns.save(
        MerchantNormalizationPattern(
          id: MerchantNormalizationPatternId('regex.${status.name}'),
          merchantId: id,
          pattern: confirmedMerchantRegexCandidate(
            status == MerchantMatchingStatus.active
                ? 'COSTCO WHSE #123'
                : 'COSTCO GAS #123',
          )!,
          kind: MerchantPatternKind.regex,
          paymentSourceId: source,
          provenance: MerchantAliasProvenance.userConfirmed,
          status: status,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await database.connection.insert('transactions', {
      'id': 'history',
      'occurred_at': now.toIso8601String(),
      'amount_coefficient': '100',
      'amount_scale': 2,
      'currency': 'USD',
      'direction': 'expense',
      'source_type': 'userEntry',
      'status': 'active',
      'merchant_id': id.value,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    const tables = [
      'merchant_aliases',
      'merchant_normalization_patterns',
      'transactions',
    ];
    final before = {
      for (final table in tables)
        table: await database.connection.query(table, orderBy: 'id'),
    };
    await merchants.save(Merchant(id: id, name: 'Renamed'));
    await database.close();
    await database.open();
    expect((await merchants.findById(id))!.name, 'Renamed');
    for (final table in tables) {
      expect(
        await database.connection.query(table, orderBy: 'id'),
        before[table],
        reason: table,
      );
    }
    expect(await database.passesIntegrityCheck(), isTrue);
  });

  test('learned ownership transfer rolls back on a failed regex write', () async {
    final directory = await Directory.systemTemp.createTemp('butlerly-learn-');
    final database = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: '${directory.path}/learning.db',
      schemaSql: await File('database/schema/v1.sql').readAsString(),
    );
    addTearDown(() async {
      await database.close();
      await directory.delete(recursive: true);
    });
    final now = DateTime.utc(2026, 12, 17);
    final source = PaymentSourceId('card');
    final oldOwner = MerchantId('old-owner');
    final newOwner = MerchantId('new-owner');
    final expression = confirmedMerchantRegexCandidate('COSTCO WHSE #123')!;
    await database.open();
    for (final id in [oldOwner, newOwner]) {
      await SqliteMerchantRepository(
        database,
      ).save(Merchant(id: id, name: id.value));
    }
    await SqlitePaymentSourceRepository(database).save(
      PaymentSource(id: source, name: 'Card', type: PaymentSourceType.card),
    );
    MerchantAlias aliasFor(MerchantId owner) => MerchantAlias(
      id: MerchantAliasId('statement-alias.${owner.value}'),
      merchantId: owner,
      alias: 'COSTCO WHSE #123',
      paymentSourceId: source,
      provenance: MerchantAliasProvenance.userConfirmed,
      createdAt: now,
      updatedAt: now,
    );
    MerchantNormalizationPattern patternFor(MerchantId owner) =>
        MerchantNormalizationPattern(
          id: MerchantNormalizationPatternId('learned-regex.${owner.value}'),
          merchantId: owner,
          pattern: expression,
          kind: MerchantPatternKind.regex,
          paymentSourceId: source,
          provenance: MerchantAliasProvenance.userConfirmed,
          createdAt: now,
          updatedAt: now,
        );
    final aliases = SqliteMerchantAliasRepository(database);
    final patterns = SqliteMerchantNormalizationPatternRepository(database);
    final oldAlias = aliasFor(oldOwner);
    final oldPattern = patternFor(oldOwner);
    final newAlias = aliasFor(newOwner);
    final newPattern = patternFor(newOwner);
    await aliases.save(oldAlias);
    await patterns.save(oldPattern);
    await database.connection.execute(
      "CREATE TRIGGER fail_learned_regex BEFORE INSERT ON "
      "merchant_normalization_patterns WHEN NEW.id = 'learned-regex.new-owner' "
      "BEGIN SELECT RAISE(ABORT, 'injected failure'); END;",
    );
    Future<void> transfer() => aliases.commitConfirmedMapping(
      merchantId: newOwner,
      paymentSourceId: source,
      descriptor: 'COSTCO WHSE #123',
      retiredAliases: [oldAlias],
      retiredPatterns: [oldPattern],
      alias: newAlias,
      pattern: newPattern,
      at: now.add(const Duration(seconds: 1)),
    );
    await expectLater(transfer(), throwsA(isA<RepositoryException>()));
    expect(
      (await aliases.findById(oldAlias.id))!.status,
      MerchantMatchingStatus.active,
    );
    expect(
      (await patterns.findById(oldPattern.id))!.status,
      MerchantMatchingStatus.active,
    );
    expect(await aliases.findById(newAlias.id), isNull);
    expect(await patterns.findById(newPattern.id), isNull);
    await database.connection.execute('DROP TRIGGER fail_learned_regex');
    await SqliteMerchantRepository(database).save(
      Merchant(
        id: oldOwner,
        name: oldOwner.value,
        status: MerchantStatus.archived,
      ),
    );
    await expectLater(transfer(), throwsA(isA<RepositoryException>()));
    expect(
      (await aliases.findById(oldAlias.id))!.status,
      MerchantMatchingStatus.active,
    );
    expect(
      (await patterns.findById(oldPattern.id))!.status,
      MerchantMatchingStatus.active,
    );
    expect(await aliases.findById(newAlias.id), isNull);
    expect(await patterns.findById(newPattern.id), isNull);
    await SqliteMerchantRepository(
      database,
    ).save(Merchant(id: oldOwner, name: oldOwner.value));
    // A restored revision can use a different ISO spelling without being stale.
    await database.connection.update(
      'merchant_aliases',
      {'updated_at': '2026-12-17T00:00:00Z'},
      where: 'id = ?',
      whereArgs: [oldAlias.id.value],
    );
    await database.connection.update(
      'merchant_normalization_patterns',
      {'updated_at': '2026-12-17T00:00:01Z'},
      where: 'id = ?',
      whereArgs: [oldPattern.id.value],
    );
    await expectLater(transfer(), throwsA(isA<RepositoryException>()));
    expect(
      (await aliases.findById(oldAlias.id))!.status,
      MerchantMatchingStatus.active,
    );
    expect(await aliases.findById(newAlias.id), isNull);
    await database.connection.update(
      'merchant_normalization_patterns',
      {'updated_at': '2026-12-17T00:00:00Z'},
      where: 'id = ?',
      whereArgs: [oldPattern.id.value],
    );
    // Simulate a catalog lookup that planned the transfer before another
    // writer introduced ownership for a different store number.
    final thirdOwner = MerchantId('third-owner');
    await SqliteMerchantRepository(
      database,
    ).save(Merchant(id: thirdOwner, name: thirdOwner.value));
    final competingAlias = MerchantAlias(
      id: MerchantAliasId('manual.third-owner'),
      merchantId: thirdOwner,
      alias: 'COSTCO WHSE #456',
      // A historical normalized key can differ from today's canonical key.
      normalizedAlias: 'legacy costco whse 456',
      paymentSourceId: source,
      provenance: MerchantAliasProvenance.manual,
      createdAt: now,
      updatedAt: now,
    );
    Future<void> expectTransferRejected() async {
      await expectLater(transfer(), throwsA(isA<RepositoryException>()));
      expect(
        (await aliases.findById(oldAlias.id))!.status,
        MerchantMatchingStatus.active,
      );
      expect(
        (await patterns.findById(oldPattern.id))!.status,
        MerchantMatchingStatus.active,
      );
      expect(await aliases.findById(newAlias.id), isNull);
      expect(await patterns.findById(newPattern.id), isNull);
    }

    await aliases.save(competingAlias);
    await expectTransferRejected();
    expect(
      (await aliases.findById(competingAlias.id))!.provenance,
      MerchantAliasProvenance.manual,
    );
    await aliases.remove(competingAlias.id);

    for (final scope in [source, null]) {
      final competingRule = MerchantNormalizationPattern(
        id: MerchantNormalizationPatternId('learned-regex.third-owner'),
        merchantId: thirdOwner,
        pattern: expression,
        kind: MerchantPatternKind.regex,
        paymentSourceId: scope,
        provenance: MerchantAliasProvenance.userConfirmed,
        createdAt: now,
        updatedAt: now,
      );
      await patterns.save(competingRule);
      await expectTransferRejected();
      expect(
        (await patterns.findById(competingRule.id))!.status,
        MerchantMatchingStatus.active,
      );
      await patterns.remove(competingRule.id);
    }

    // A conflicting canonical name also invalidates a generalized rule.
    await SqliteMerchantRepository(
      database,
    ).save(Merchant(id: thirdOwner, name: 'COSTCO WHSE #456'));
    await expectTransferRejected();
    await SqliteMerchantRepository(
      database,
    ).save(Merchant(id: thirdOwner, name: thirdOwner.value));

    // A different payment source does not compete.
    final otherSource = PaymentSourceId('other-card');
    await SqlitePaymentSourceRepository(database).save(
      PaymentSource(
        id: otherSource,
        name: 'Other card',
        type: PaymentSourceType.card,
      ),
    );
    final unrelatedRule = MerchantNormalizationPattern(
      id: MerchantNormalizationPatternId('learned-regex.third-owner.other'),
      merchantId: thirdOwner,
      pattern: expression,
      kind: MerchantPatternKind.regex,
      paymentSourceId: otherSource,
      provenance: MerchantAliasProvenance.userConfirmed,
      createdAt: now,
      updatedAt: now,
    );
    await patterns.save(unrelatedRule);
    await aliases.save(
      MerchantAlias(
        id: MerchantAliasId('manual.third-owner.other'),
        merchantId: thirdOwner,
        alias: oldAlias.alias,
        paymentSourceId: otherSource,
        provenance: MerchantAliasProvenance.manual,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await transfer();
    expect(
      (await patterns.findById(unrelatedRule.id))!.status,
      MerchantMatchingStatus.active,
    );
    expect(
      (await aliases.findById(oldAlias.id))!.status,
      MerchantMatchingStatus.archived,
    );
    expect(
      (await patterns.findById(oldPattern.id))!.status,
      MerchantMatchingStatus.archived,
    );
    expect(
      (await aliases.findById(newAlias.id))!.status,
      MerchantMatchingStatus.active,
    );
    expect(
      (await patterns.findById(newPattern.id))!.status,
      MerchantMatchingStatus.active,
    );
    await expectLater(transfer(), throwsA(isA<RepositoryException>()));

    // Older versions could leave a second active identity alongside an
    // archived learned alias for the same owner. Keep the archived identity.
    final predecessor = MerchantAlias(
      id: MerchantAliasId('statement-alias.legacy-new-owner'),
      merchantId: newOwner,
      alias: newAlias.alias,
      paymentSourceId: source,
      provenance: MerchantAliasProvenance.userConfirmed,
      status: MerchantMatchingStatus.archived,
      createdAt: now.subtract(const Duration(days: 1)),
      updatedAt: now,
    );
    await aliases.save(predecessor);
    await aliases.commitConfirmedMapping(
      merchantId: oldOwner,
      paymentSourceId: source,
      descriptor: 'COSTCO WHSE #123',
      retiredAliases: [(await aliases.findById(newAlias.id))!],
      retiredPatterns: [(await patterns.findById(newPattern.id))!],
      alias: oldAlias,
      pattern: oldPattern,
      at: now.add(const Duration(seconds: 2)),
    );
    expect(await aliases.findById(newAlias.id), isNull);
    final retained = (await aliases.findById(predecessor.id))!;
    expect(retained.status, MerchantMatchingStatus.archived);
    expect(retained.createdAt, predecessor.createdAt);
    expect(
      (await aliases.findById(oldAlias.id))!.status,
      MerchantMatchingStatus.active,
    );
    // Exact-only confirmation remains permitted over a competing regex.
    final exactCompetitor = MerchantNormalizationPattern(
      id: MerchantNormalizationPatternId('learned-regex.exact-competitor'),
      merchantId: oldOwner,
      pattern: confirmedMerchantRegexCandidate('SHOPPING PLAZA #123')!,
      kind: MerchantPatternKind.regex,
      paymentSourceId: source,
      provenance: MerchantAliasProvenance.userConfirmed,
      createdAt: now,
      updatedAt: now,
    );
    await patterns.save(exactCompetitor);
    final override = MerchantAlias(
      id: MerchantAliasId('statement-alias.exact-only'),
      merchantId: newOwner,
      alias: 'SHOPPING PLAZA #789',
      paymentSourceId: source,
      provenance: MerchantAliasProvenance.userConfirmed,
      createdAt: now,
      updatedAt: now,
    );
    Future<void> confirmExact(MerchantAlias? alias) =>
        aliases.commitConfirmedMapping(
          merchantId: newOwner,
          paymentSourceId: source,
          descriptor: override.alias,
          retiredAliases: const [],
          retiredPatterns: const [],
          alias: alias,
          pattern: null,
          at: now,
        );
    await confirmExact(override);
    await confirmExact(null);
    expect(
      (await patterns.findById(exactCompetitor.id))!.status,
      MerchantMatchingStatus.active,
    );
    // The alias was removed/reassigned after the caller's lookup; a no-op
    // confirmation must not report success using the stale ownership.
    await aliases.remove(override.id);
    final replacement = MerchantAlias(
      id: MerchantAliasId('manual.replacement'),
      merchantId: thirdOwner,
      alias: override.alias,
      paymentSourceId: source,
      provenance: MerchantAliasProvenance.manual,
      createdAt: now,
      updatedAt: now,
    );
    await aliases.save(replacement);
    await expectLater(confirmExact(null), throwsA(isA<RepositoryException>()));
    expect((await aliases.findById(replacement.id))!.merchantId, thirdOwner);
    expect(await database.passesIntegrityCheck(), isTrue);
  });

  for (final provenance in [
    MerchantAliasProvenance.manual,
    MerchantAliasProvenance.unknown,
  ]) {
    test(
      'transfer preserves a protected archived ${provenance.name} alias',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'butlerly-protected-',
        );
        final database = ButlerlyDatabase(
          factory: databaseFactoryFfi,
          path: '${directory.path}/learning.db',
          schemaSql: await File('database/schema/v1.sql').readAsString(),
        );
        addTearDown(() async {
          await database.close();
          await directory.delete(recursive: true);
        });
        await database.open();
        final now = DateTime.utc(2026, 12, 17);
        final source = PaymentSourceId('card');
        final alpha = MerchantId('alpha');
        final beta = MerchantId('beta');
        const descriptor = 'COSTCO WHSE #123';
        for (final owner in [alpha, beta]) {
          await SqliteMerchantRepository(
            database,
          ).save(Merchant(id: owner, name: owner.value));
        }
        await SqlitePaymentSourceRepository(database).save(
          PaymentSource(id: source, name: 'Card', type: PaymentSourceType.card),
        );
        final aliases = SqliteMerchantAliasRepository(database);
        final protected = MerchantAlias(
          id: MerchantAliasId('protected.alpha'),
          merchantId: alpha,
          alias: descriptor,
          paymentSourceId: source,
          provenance: provenance,
          status: MerchantMatchingStatus.archived,
          createdAt: now.subtract(const Duration(days: 1)),
          updatedAt: now,
        );
        MerchantAlias learned(MerchantId owner, DateTime at) => MerchantAlias(
          id: MerchantAliasId('statement-alias.mapping.${owner.value}'),
          merchantId: owner,
          alias: descriptor,
          paymentSourceId: source,
          provenance: MerchantAliasProvenance.userConfirmed,
          createdAt: at,
          updatedAt: at,
        );
        Future<Map<String, Object?>> protectedRow() async =>
            (await database.connection.query(
              'merchant_aliases',
              where: 'id = ?',
              whereArgs: [protected.id.value],
            )).single;
        await aliases.save(protected);
        final original = await protectedRow();
        var active = learned(alpha, now);
        await aliases.save(active);
        for (final owner in [beta, alpha, beta]) {
          final at = active.updatedAt.add(const Duration(seconds: 1));
          final next = learned(owner, at);
          await aliases.commitConfirmedMapping(
            merchantId: owner,
            paymentSourceId: source,
            descriptor: descriptor,
            retiredAliases: [active],
            retiredPatterns: const [],
            alias: next,
            pattern: null,
            at: at,
          );
          expect(await protectedRow(), original);
          final previous = await aliases.findById(active.id);
          if (active.merchantId == alpha) {
            expect(previous, isNull);
          } else {
            expect(previous!.status, MerchantMatchingStatus.archived);
          }
          active = (await aliases.findById(next.id))!;
          expect(active.status, MerchantMatchingStatus.active);
          expect(active.merchantId, owner);
        }
        expect(await database.passesIntegrityCheck(), isTrue);
      },
    );
  }
}
