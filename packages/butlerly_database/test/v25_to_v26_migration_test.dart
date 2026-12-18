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
          '      payment_source_id TEXT REFERENCES payment_sources(id),\n'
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
}
