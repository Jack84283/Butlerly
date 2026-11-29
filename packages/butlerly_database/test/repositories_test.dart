import 'dart:io';

import 'package:butlerly_database/butlerly_database.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:test/test.dart';

import 'support/deployment_sql.dart';

void main() {
  late ButlerlyDatabase database;
  late SqliteTransactionRepository transactions;
  final now = DateTime.utc(2026, 8, 9, 18);

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = ButlerlyDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
      schemaSql: await File('database/schema/v1.sql').readAsString(),
    );
    await database.open();
    transactions = SqliteTransactionRepository(database);
  });

  tearDown(() => database.close());

  test('persists recurring decisions for detector reconstruction', () async {
    final repository = SqliteRecurringPatternDecisionRepository(database);
    final decision = RecurringPatternDecision(
      id: 'recurring-decision:merchant|expense|USD||',
      patternKey: 'merchant|expense|USD||',
      status: RecurringPatternDecisionStatus.corrected,
      cadence: RecurringPatternDecisionCadence.monthly,
      intervalDays: 31,
      expectedAmount: DecimalValue.parse('42.50'),
      createdAt: now,
      updatedAt: now,
    );

    await repository.save(decision);

    expect(await repository.findByPatternKey(decision.patternKey), isNotNull);
    expect((await repository.list()).single.expectedAmount.toString(), '42.5');
    expect(
      (await database.connection.query('recurring_pattern_decisions')).single,
      containsPair('status', 'corrected'),
    );
  });

  test(
    'rejects malformed persisted recurring decisions as integrity failures',
    () async {
      final repository = SqliteRecurringPatternDecisionRepository(database);
      await database.connection.insert('recurring_pattern_decisions', {
        'id': 'malformed',
        'pattern_key': 'malformed',
        'status': 'corrected',
        'cadence': 'monthly',
        'interval_days': 31,
        'expected_amount_coefficient': 'not-a-number',
        'expected_amount_scale': 0,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      expect(
        repository.list(),
        throwsA(
          isA<RepositoryException>().having(
            (error) => error.code,
            'code',
            RepositoryFailureCode.integrity,
          ),
        ),
      );
    },
  );

  test(
    'reconstructs malformed duplicate decisions as unresolved quality data',
    () async {
      final first = duplicateTransaction(now, id: 'malformed-duplicate-a');
      final second = duplicateTransaction(now, id: 'malformed-duplicate-b');
      await transactions.save(first);
      await transactions.save(second);
      const groupId = 'duplicate:2026-08-09|25|USD|expense';
      await database.connection.insert('duplicate_candidate_groups', {
        'id': groupId,
        'transaction_date': '2026-08-09',
        'amount_coefficient': '25',
        'amount_scale': 0,
        'currency': 'USD',
        'direction': 'expense',
        'status': 'not-a-status',
        'selected_transaction_id': null,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      for (final id in [first.id, second.id]) {
        await database.connection.insert(
          'duplicate_candidate_group_transactions',
          {'group_id': groupId, 'transaction_id': id.value},
        );
      }

      final restored = (await SqliteDuplicateCandidateGroupRepository(
        database,
      ).list()).single;
      expect(restored.status, DuplicateCandidateGroupStatus.unresolved);
      expect(restored.integrityIssue?.code, 'malformedDuplicateGroup');
      expect(restored.transactionIds, [first.id, second.id]);

      final canonical = selectCanonicalTransactions(
        source: [first, second],
        duplicateGroups: [restored],
      );
      expect(canonical.transactions.map((value) => value.id), [first.id]);
      expect(
        canonical.qualityIssues.map((issue) => issue.code),
        contains('malformedDuplicateGroup'),
      );
    },
  );

  test(
    'reconstructs missing duplicate membership links and exposes quality data',
    () async {
      final first = duplicateTransaction(now, id: 'partial-duplicate-a');
      final second = duplicateTransaction(now, id: 'partial-duplicate-b');
      await transactions.save(first);
      await transactions.save(second);
      const groupId = 'duplicate:2026-08-09|25|USD|expense';
      await database.connection.insert('duplicate_candidate_groups', {
        'id': groupId,
        'transaction_date': '2026-08-09',
        'amount_coefficient': '25',
        'amount_scale': 0,
        'currency': 'USD',
        'direction': 'expense',
        'status': DuplicateCandidateGroupStatus.consolidated.name,
        'selected_transaction_id': first.id.value,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      await database.connection.insert(
        'duplicate_candidate_group_transactions',
        {'group_id': groupId, 'transaction_id': first.id.value},
      );

      final restored = (await SqliteDuplicateCandidateGroupRepository(
        database,
      ).list()).single;
      expect(restored.transactionIds, [first.id, second.id]);
      expect(restored.integrityIssue?.code, 'incompleteDuplicateGroup');
      final canonical = selectCanonicalTransactions(
        source: [first, second],
        duplicateGroups: [restored],
      );
      expect(canonical.transactions.map((value) => value.id), [first.id]);
      expect(
        canonical.qualityIssues.map((issue) => issue.code),
        contains('incompleteDuplicateGroup'),
      );
    },
  );

  test('reopens groups with malformed statement duplicate evidence', () async {
    final first = duplicateTransaction(now, id: 'malformed-statement-a');
    final second = duplicateTransaction(now, id: 'malformed-statement-b');
    await transactions.save(first);
    await transactions.save(second);
    const groupId = 'duplicate:malformed-statement-evidence';
    await database.connection.insert('duplicate_candidate_groups', {
      'id': groupId,
      'transaction_date': '2026-08-09',
      'amount_coefficient': '25',
      'amount_scale': 0,
      'currency': 'USD',
      'direction': 'expense',
      'status': DuplicateCandidateGroupStatus.keepBoth.name,
      'selected_transaction_id': null,
      'statement_rows': '[{"statementId":',
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    for (final id in [first.id, second.id]) {
      await database.connection.insert(
        'duplicate_candidate_group_transactions',
        {'group_id': groupId, 'transaction_id': id.value},
      );
    }

    final restored = (await SqliteDuplicateCandidateGroupRepository(
      database,
    ).list()).single;
    expect(restored.status, DuplicateCandidateGroupStatus.unresolved);
    expect(
      restored.integrityIssue?.code,
      'malformedStatementDuplicateEvidence',
    );
    expect(restored.transactionIds, [first.id, second.id]);
  });

  test(
    'reconstructs dangling statement evidence as repairable metadata',
    () async {
      final first = duplicateTransaction(now, id: 'dangling-statement-a');
      final second = duplicateTransaction(now, id: 'dangling-statement-b');
      await transactions.save(first);
      await transactions.save(second);
      const groupId = 'duplicate:dangling-statement-evidence';
      await database.connection.insert('duplicate_candidate_groups', {
        'id': groupId,
        'transaction_date': '2026-08-09',
        'amount_coefficient': '25',
        'amount_scale': 0,
        'currency': 'USD',
        'direction': 'expense',
        'status': DuplicateCandidateGroupStatus.keepBoth.name,
        'selected_transaction_id': null,
        'statement_rows':
            '[{"statementId":"deleted-statement","rowId":"deleted-row"}]',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      for (final id in [first.id, second.id]) {
        await database.connection.insert(
          'duplicate_candidate_group_transactions',
          {'group_id': groupId, 'transaction_id': id.value},
        );
      }

      final repository = SqliteDuplicateCandidateGroupRepository(database);
      final restored = (await repository.list()).single;
      expect(
        restored.integrityIssue?.code,
        'malformedStatementDuplicateEvidence',
      );
      expect(restored.status, DuplicateCandidateGroupStatus.unresolved);

      final repaired = await RepairDuplicateCandidateGroup(
        repository,
        const SystemApplicationClock(),
      )(groupId);
      expect(repaired, isA<ApplicationSuccess<void>>());
      expect(await repository.list(), isEmpty);
      expect(await transactions.findById(first.id), isNotNull);
      expect(await transactions.findById(second.id), isNotNull);
    },
  );

  test(
    'reopens a resolved duplicate group when a member key changes',
    () async {
      final first = duplicateTransaction(now, id: 'stale-key-a');
      final second = duplicateTransaction(now, id: 'stale-key-b');
      await transactions.save(first);
      await transactions.save(second);
      final repository = SqliteDuplicateCandidateGroupRepository(database);
      final key = DuplicateTransactionKey(
        transactionDate: '2026-08-09',
        amount: DecimalValue.parse('25'),
        currency: 'USD',
        direction: TransactionDirection.expense.name,
      );
      await repository.save(
        DuplicateCandidateGroup(
          id: 'duplicate:stale-key',
          transactionIds: [first.id, second.id],
          duplicateKey: key,
          status: DuplicateCandidateGroupStatus.consolidated,
          selectedTransactionId: first.id,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await database.connection.update(
        'transactions',
        {'amount_coefficient': '30'},
        where: 'id = ?',
        whereArgs: [second.id.value],
      );

      final restored = (await repository.list()).single;
      expect(restored.status, DuplicateCandidateGroupStatus.unresolved);
      expect(restored.selectedTransactionId, isNull);
      expect(restored.integrityIssue?.code, 'staleDuplicateGroup');
      expect(restored.transactionIds, [first.id, second.id]);
    },
  );

  test(
    'reconstructs an unresolved stale group after restart and keeps it reviewable',
    () async {
      final first = duplicateTransaction(now, id: 'reopened-unresolved-a');
      final second = duplicateTransaction(now, id: 'reopened-unresolved-b');
      await transactions.save(first);
      await transactions.save(second);
      final repository = SqliteDuplicateCandidateGroupRepository(database);
      const groupId = 'duplicate:reopened-unresolved';
      await repository.save(
        DuplicateCandidateGroup(
          id: groupId,
          transactionIds: [first.id, second.id],
          duplicateKey: DuplicateTransactionKey(
            transactionDate: '2026-08-09',
            amount: DecimalValue.parse('25'),
            currency: 'USD',
            direction: TransactionDirection.expense.name,
          ),
          status: DuplicateCandidateGroupStatus.unresolved,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await database.connection.update(
        'transactions',
        {'amount_coefficient': '30'},
        where: 'id = ?',
        whereArgs: [second.id.value],
      );

      final restored = (await repository.list()).single;
      expect(restored.status, DuplicateCandidateGroupStatus.unresolved);
      expect(restored.integrityIssue?.code, 'staleDuplicateGroup');
      final reviewable = await ListDuplicateCandidateGroups(repository)();
      expect(
        reviewable,
        isA<ApplicationSuccess<List<DuplicateCandidateGroup>>>(),
      );
      expect(
        (reviewable as ApplicationSuccess<List<DuplicateCandidateGroup>>).value,
        hasLength(1),
      );
      final canonical = selectCanonicalTransactions(
        source: [
          first,
          Transaction(
            id: second.id,
            timing: second.timing,
            money: Money(
              amount: DecimalValue.parse('30'),
              currency: second.money.currency,
            ),
            direction: second.direction,
            sourceType: second.sourceType,
            provenance: second.provenance,
            createdAt: second.createdAt,
            updatedAt: second.updatedAt,
            transactionDate: second.transactionDate,
          ),
        ],
        duplicateGroups: [restored],
      );
      expect(canonical.transactions, hasLength(2));
    },
  );

  test(
    'repairs a stale group durably without removing a separate valid group',
    () async {
      final first = duplicateTransaction(now, id: 'repair-stale-a');
      final second = duplicateTransaction(now, id: 'repair-stale-b');
      final validFirst = duplicateTransaction(now, id: 'repair-valid-a');
      final validSecond = duplicateTransaction(now, id: 'repair-valid-b');
      await transactions.save(first);
      await transactions.save(second);
      await transactions.save(validFirst);
      await transactions.save(validSecond);
      await database.connection.update(
        'transactions',
        {'transaction_date': '2026-08-10', 'amount_coefficient': '40'},
        where: 'id IN (?, ?)',
        whereArgs: [validFirst.id.value, validSecond.id.value],
      );

      final repository = SqliteDuplicateCandidateGroupRepository(database);
      final staleKey = DuplicateTransactionKey(
        transactionDate: '2026-08-09',
        amount: DecimalValue.parse('25'),
        currency: 'USD',
        direction: TransactionDirection.expense.name,
      );
      final validKey = DuplicateTransactionKey(
        transactionDate: '2026-08-10',
        amount: DecimalValue.parse('40'),
        currency: 'USD',
        direction: TransactionDirection.expense.name,
      );
      await repository.save(
        DuplicateCandidateGroup(
          id: 'duplicate:repair-stale',
          transactionIds: [first.id, second.id],
          duplicateKey: staleKey,
          status: DuplicateCandidateGroupStatus.consolidated,
          selectedTransactionId: first.id,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repository.save(
        DuplicateCandidateGroup(
          id: 'duplicate:repair-valid',
          transactionIds: [validFirst.id, validSecond.id],
          duplicateKey: validKey,
          status: DuplicateCandidateGroupStatus.consolidated,
          selectedTransactionId: validFirst.id,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await database.connection.update(
        'transactions',
        {'amount_coefficient': '30'},
        where: 'id = ?',
        whereArgs: [second.id.value],
      );

      final stale = (await repository.list()).singleWhere(
        (group) => group.id == 'duplicate:repair-stale',
      );
      expect(stale.integrityIssue?.code, 'staleDuplicateGroup');
      final repaired = await RepairDuplicateCandidateGroup(
        repository,
        const SystemApplicationClock(),
      )(stale.id);
      expect(repaired, isA<ApplicationSuccess<void>>());

      final restored = await repository.list();
      expect(restored.map((group) => group.id), ['duplicate:repair-valid']);
      expect(
        restored.single.status,
        DuplicateCandidateGroupStatus.consolidated,
      );
      expect(await transactions.findById(first.id), isNotNull);
      expect(await transactions.findById(second.id), isNotNull);
      expect(await transactions.findById(validFirst.id), isNotNull);
      expect(await transactions.findById(validSecond.id), isNotNull);
    },
  );

  test('reopens a resolved group when an archived member is edited', () async {
    final first = duplicateTransaction(now, id: 'archived-edit-a');
    final second = duplicateTransaction(now, id: 'archived-edit-b');
    await transactions.save(first);
    await transactions.save(second);
    final repository = SqliteDuplicateCandidateGroupRepository(database);
    final key = DuplicateTransactionKey(
      transactionDate: '2026-08-09',
      amount: DecimalValue.parse('25'),
      currency: 'USD',
      direction: TransactionDirection.expense.name,
    );
    await repository.save(
      DuplicateCandidateGroup(
        id: 'duplicate:archived-edit',
        transactionIds: [first.id, second.id],
        duplicateKey: key,
        status: DuplicateCandidateGroupStatus.consolidated,
        selectedTransactionId: first.id,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await database.connection.update(
      'transactions',
      {'status': 'archived', 'amount_coefficient': '30'},
      where: 'id = ?',
      whereArgs: [second.id.value],
    );

    final restored = (await repository.list()).single;
    expect(restored.status, DuplicateCandidateGroupStatus.unresolved);
    expect(restored.integrityIssue?.code, 'staleDuplicateGroup');
    final reviewable = await ListDuplicateCandidateGroups(repository)();
    expect(
      reviewable,
      isA<ApplicationSuccess<List<DuplicateCandidateGroup>>>(),
    );
    expect(
      (reviewable as ApplicationSuccess<List<DuplicateCandidateGroup>>).value,
      hasLength(1),
    );
  });

  test(
    'reopens a resolved group when a new matching transaction appears after restart',
    () async {
      final first = duplicateTransaction(now, id: 'new-match-a');
      final second = duplicateTransaction(now, id: 'new-match-b');
      final third = duplicateTransaction(now, id: 'new-match-c');
      await transactions.save(first);
      await transactions.save(second);
      final repository = SqliteDuplicateCandidateGroupRepository(database);
      final key = DuplicateTransactionKey(
        transactionDate: '2026-08-09',
        amount: DecimalValue.parse('25'),
        currency: 'USD',
        direction: TransactionDirection.expense.name,
      );
      await repository.save(
        DuplicateCandidateGroup(
          id: 'duplicate:new-match',
          transactionIds: [first.id, second.id],
          duplicateKey: key,
          status: DuplicateCandidateGroupStatus.consolidated,
          selectedTransactionId: first.id,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // This record has no persisted membership link until the group is
      // explicitly repaired.
      await transactions.save(third);

      final restored = (await repository.list()).single;
      expect(restored.status, DuplicateCandidateGroupStatus.unresolved);
      expect(restored.selectedTransactionId, isNull);
      expect(restored.integrityIssue?.code, 'incompleteDuplicateGroup');
      expect(restored.transactionIds, [first.id, second.id, third.id]);
      final canonical = selectCanonicalTransactions(
        source: [first, second, third],
        duplicateGroups: [restored],
      );
      expect(canonical.transactions, hasLength(1));
      expect(
        canonical.qualityIssues.map((issue) => issue.code),
        contains('incompleteDuplicateGroup'),
      );
    },
  );

  test('recalculation preserves acknowledged and dismissed findings', () async {
    final repository = SqliteAnalysisFindingRepository(database);
    final rule = AnalysisRuleDefinition(
      identity: RuleIdentity('ANL-R099'),
      version: RuleVersion('1.0.0'),
      schemaVersion: '1.0.0',
      type: AnalysisRuleType.insight,
      nameKey: 'test.name',
      descriptionKey: 'test.description',
      enabled: true,
      status: AnalysisRuleStatus.active,
      period: 'selected_period',
      measure: const RuleMeasure(operation: RuleOperation.sum, field: 'amount'),
      grouping: RuleGrouping.none,
      baseline: RuleBaseline.none,
      condition: const RuleCondition(operator: 'none'),
      severity: RuleSeverity.info,
      definitionHash: RuleDefinitionHash('b' * 64),
    );
    final context = AnalysisContext(
      period: AnalysisPeriod(
        startDate: '2026-08-01',
        endDate: '2026-08-31',
        timeZoneId: 'UTC',
      ),
      datasetMode: DatasetMode.allEligible,
      currencyBasis: CurrencyBasis.original,
    );
    AnalysisFinding finding(String id) => AnalysisFinding(
      id: id,
      rule: rule,
      context: context,
      severity: RuleSeverity.info,
      lifecycle: FindingLifecycle.active,
      generatedAt: now,
    );

    for (final lifecycle in [
      FindingLifecycle.acknowledged,
      FindingLifecycle.dismissed,
    ]) {
      final value = finding('finding-${lifecycle.name}');
      await repository.save(value);
      await repository.updateLifecycle(value.id, lifecycle, now);
      await repository.save(value);
    }

    final rows = await database.connection.query(
      'analysis_findings',
      orderBy: 'id',
    );
    expect(rows.map((row) => row['lifecycle']), [
      FindingLifecycle.acknowledged.name,
      FindingLifecycle.dismissed.name,
    ]);
  });

  test(
    'finding lifecycle is isolated by the canonical analysis context',
    () async {
      final repository = SqliteAnalysisFindingRepository(database);
      final rule = AnalysisRuleDefinition(
        identity: RuleIdentity('ANL-R099'),
        version: RuleVersion('1.0.0'),
        schemaVersion: '1.0.0',
        type: AnalysisRuleType.insight,
        nameKey: 'test.name',
        descriptionKey: 'test.description',
        enabled: true,
        status: AnalysisRuleStatus.active,
        period: 'selected_period',
        measure: const RuleMeasure(
          operation: RuleOperation.sum,
          field: 'amount',
        ),
        grouping: RuleGrouping.category,
        baseline: RuleBaseline.previousEquivalentPeriod,
        condition: const RuleCondition(operator: 'none'),
        severity: RuleSeverity.info,
        definitionHash: RuleDefinitionHash('f' * 64),
      );
      AnalysisContext context(String start) => AnalysisContext(
        period: AnalysisPeriod(
          startDate: start,
          endDate: '${start.substring(0, 7)}-28',
          timeZoneId: 'UTC',
        ),
        datasetMode: DatasetMode.allEligible,
        currencyBasis: CurrencyBasis.original,
      );
      AnalysisFinding finding(AnalysisContext value) {
        final id = AnalysisResultIdentity.forRule(
          rule: rule,
          context: value,
          dimension: 'dining',
        ).value;
        return AnalysisFinding(
          id: id,
          rule: rule,
          context: value,
          severity: RuleSeverity.info,
          lifecycle: FindingLifecycle.active,
          dimension: 'dining',
          generatedAt: now,
        );
      }

      final january = finding(context('2026-01-01'));
      final february = finding(context('2026-02-01'));
      expect(january.id, isNot(february.id));
      await repository.save(january);
      await repository.save(february);
      await repository.updateLifecycle(
        january.id,
        FindingLifecycle.acknowledged,
        now,
      );
      final stored = await database.connection.query(
        'analysis_findings',
        columns: ['id', 'lifecycle'],
        orderBy: 'id',
      );
      expect(stored, hasLength(2));
      expect(
        stored.singleWhere((value) => value['id'] == january.id)['lifecycle'],
        FindingLifecycle.acknowledged.name,
      );
      expect(
        stored.singleWhere((value) => value['id'] == february.id)['lifecycle'],
        FindingLifecycle.active.name,
      );
    },
  );

  test('persists materialized results and scopes stale invalidation', () async {
    final repository = SqliteAnalysisRuleResultRepository(database);
    final rule = AnalysisRuleDefinition(
      identity: RuleIdentity('ANL-R001'),
      version: RuleVersion('1.0.0'),
      schemaVersion: '1.0.0',
      type: AnalysisRuleType.metric,
      nameKey: 'test.name',
      descriptionKey: 'test.description',
      enabled: true,
      status: AnalysisRuleStatus.active,
      period: 'selected_period',
      measure: const RuleMeasure(operation: RuleOperation.sum, field: 'amount'),
      grouping: RuleGrouping.none,
      baseline: RuleBaseline.none,
      condition: const RuleCondition(operator: 'none'),
      severity: RuleSeverity.info,
      definitionHash: RuleDefinitionHash('c' * 64),
      resultPersistence: ResultPersistencePolicy.materialized,
    );
    AnalysisContext context(
      String month, {
      String periodType = 'selected_period',
    }) => AnalysisContext(
      period: AnalysisPeriod(
        startDate: '$month-01',
        endDate: '$month-31',
        timeZoneId: 'UTC',
      ),
      periodType: periodType,
      datasetMode: DatasetMode.allEligible,
      currencyBasis: CurrencyBasis.baseCurrency,
      baseCurrency: CurrencyCode('USD'),
    );
    AnalysisRuleResult result(
      String month, {
      String periodType = 'selected_period',
    }) => AnalysisRuleResult(
      id: 'result-$month',
      ruleId: rule.identity,
      ruleVersion: rule.version,
      definitionHash: rule.definitionHash,
      resultType: AnalysisResultType.metric,
      surface: AnalysisSurface.overview,
      context: context(month, periodType: periodType),
      payload: '{"value":"10"}',
      calculatedAt: now,
      sourceRevision: 1,
      freshness: AnalysisResultFreshness.fresh,
      createdAt: now,
      updatedAt: now,
    );
    await repository.save(result('2026-07'));
    await repository.save(result('2026-08'));
    await repository.save(result('2026-09', periodType: 'current_month'));
    expect(
      (await repository.find(
        rule: rule,
        context: context('2026-08'),
        sourceRevision: 1,
      ))?.freshness,
      AnalysisResultFreshness.fresh,
    );
    expect(
      (await repository.find(
        rule: rule,
        context: context('2026-09', periodType: 'current_month'),
        sourceRevision: 1,
      ))?.context.periodType,
      'current_month',
    );
    expect(
      await repository.find(
        rule: rule,
        context: context('2026-09'),
        sourceRevision: 1,
      ),
      isNull,
    );
    expect(
      await repository.find(
        rule: rule,
        context: context('2026-08'),
        sourceRevision: 2,
      ),
      isNull,
    );
    await repository.markStale(
      periodStart: '2026-08-01',
      periodEnd: '2026-08-31',
    );
    expect(
      (await repository.find(rule: rule, context: context('2026-08'))),
      isNull,
    );
    expect(
      await database.connection.query(
        'analysis_rule_results',
        where: 'id = ?',
        whereArgs: ['result-2026-07'],
      ),
      hasLength(1),
    );
    expect(
      (await database.connection.query(
        'analysis_rule_results',
        where: 'id = ?',
        whereArgs: ['result-2026-07'],
      )).single['freshness'],
      'fresh',
    );
  });

  test(
    'round-trips the bundled multi-measure R016 definition through SQLite',
    () async {
      final source = File(
        '../../apps/butlerly/assets/analysis_rules/metrics/ANL-R016.yaml',
      ).readAsStringSync();
      final parsed = const RestrictedRuleParser().parse(source);
      expect(parsed.diagnostics, isEmpty);
      final validated = const RuleDefinitionValidator().validate(
        parsed.document!,
      );
      expect(validated.diagnostics, isEmpty);
      final definition = validated.definition!;
      final repository = SqliteAnalysisRuleRepository(database);
      await repository.install(
        definition,
        sourceType: 'bundled',
        canonicalDefinition: canonicalize(parsed.document!.values),
      );
      await repository.activate(
        definition.identity,
        definition.version,
        true,
        now,
      );

      final reloaded = (await repository.listActive()).single;
      expect(reloaded.identity.value, 'ANL-R016');
      expect(reloaded.measures, hasLength(3));
      expect(reloaded.measure, reloaded.measures.first);
      expect(
        reloaded.measures[1].filters.single.kind,
        AnalysisFilterKind.direction,
      );
    },
  );

  test(
    'rule upgrades preserve historical versions and activate the new surface',
    () async {
      final repository = SqliteAnalysisRuleRepository(database);
      AnalysisRuleDefinition definition(
        String version,
        String hash,
        AnalysisSurface surface,
      ) => AnalysisRuleDefinition(
        identity: RuleIdentity('ANL-R010'),
        version: RuleVersion(version),
        schemaVersion: '1.0.0',
        type: AnalysisRuleType.metric,
        nameKey: 'analysis.rule.r010.name',
        descriptionKey: 'analysis.rule.r010.description',
        enabled: true,
        status: AnalysisRuleStatus.active,
        period: 'selected_period',
        measure: const RuleMeasure(
          operation: RuleOperation.sum,
          field: 'amount',
        ),
        grouping: RuleGrouping.category,
        baseline: RuleBaseline.none,
        condition: const RuleCondition(operator: 'none'),
        severity: RuleSeverity.info,
        surface: surface,
        definitionHash: RuleDefinitionHash(hash * 64),
      );
      const oldJson =
          '{"descriptionKey":"analysis.rule.r010.description","enabled":true,"grouping":"category","measure":{"field":"amount","operation":"sum"},"nameKey":"analysis.rule.r010.name","period":"selected_period","ruleId":"ANL-R010","ruleVersion":"1.0.0","schemaVersion":"1.0.0","type":"metric"}';
      const newJson =
          '{"descriptionKey":"analysis.rule.r010.description","enabled":true,"grouping":"category","measure":{"field":"amount","operation":"sum"},"nameKey":"analysis.rule.r010.name","period":"selected_period","ruleId":"ANL-R010","ruleVersion":"1.1.0","schemaVersion":"1.0.0","surface":"spending","type":"metric"}';
      await repository.install(
        definition('1.0.0', 'a', AnalysisSurface.overview),
        sourceType: 'bundled',
        canonicalDefinition: oldJson,
      );
      await repository.activate(
        RuleIdentity('ANL-R010'),
        RuleVersion('1.0.0'),
        true,
        now,
      );
      await repository.install(
        definition('1.1.0', 'b', AnalysisSurface.spending),
        sourceType: 'bundled',
        canonicalDefinition: newJson,
      );
      await repository.activate(
        RuleIdentity('ANL-R010'),
        RuleVersion('1.1.0'),
        true,
        now,
      );

      expect(await repository.listDefinitions(), hasLength(2));
      final active = (await repository.listActive()).single;
      expect(active.version.value, '1.1.0');
      expect(active.surface, AnalysisSurface.spending);
    },
  );

  test(
    'persists master-data lifecycle fields without changing stable IDs',
    () async {
      final merchants = SqliteMerchantRepository(database);
      final categories = SqliteCategoryRepository(database);
      final tags = SqliteTagRepository(database);
      final sources = SqlitePaymentSourceRepository(database);

      await merchants.save(
        Merchant(
          id: MerchantId('merchant-stable'),
          name: 'Old Name',
          rawName: 'OLD NAME #123',
        ),
      );
      await categories.save(
        Category(
          id: CategoryId('category-parent'),
          name: 'Food',
          origin: CategoryOrigin.system,
        ),
      );
      await categories.save(
        Category(
          id: CategoryId('category-child'),
          name: 'Dining',
          origin: CategoryOrigin.user,
          parentId: CategoryId('category-parent'),
        ),
      );
      await tags.save(Tag(id: TagId('tag-stable'), name: 'Travel'));
      await sources.save(
        PaymentSource(
          id: PaymentSourceId('source-card'),
          name: 'Visa',
          type: PaymentSourceType.card,
          displayIdentity: 'Personal Visa',
          lastFour: '1234',
        ),
      );

      final storedMerchant = await merchants.findById(
        MerchantId('merchant-stable'),
      );
      final storedTag = await tags.findById(TagId('tag-stable'));
      final storedSource = await sources.findById(
        PaymentSourceId('source-card'),
      );
      await merchants.save(storedMerchant!.archive());
      await tags.save(storedTag!.archive());
      await sources.save(storedSource!.archive());

      final archivedMerchant = await merchants.findById(
        MerchantId('merchant-stable'),
      );
      final storedChild = await categories.findById(
        CategoryId('category-child'),
      );
      final archivedTag = await tags.findById(TagId('tag-stable'));
      final archivedSource = await sources.findById(
        PaymentSourceId('source-card'),
      );
      expect(archivedMerchant!.id.value, 'merchant-stable');
      expect(archivedMerchant.status, MerchantStatus.archived);
      expect(storedChild!.parentId!.value, 'category-parent');
      expect(archivedTag!.status, TagStatus.archived);
      expect(archivedSource!.lastFour, '1234');
    },
  );

  test(
    'blocks a funding source type change while a card statement row is settled',
    () async {
      final sources = SqlitePaymentSourceRepository(database);
      final card = PaymentSource(
        id: PaymentSourceId('linked-card'),
        name: 'Credit card',
        type: PaymentSourceType.card,
      );
      final bank = PaymentSource(
        id: PaymentSourceId('linked-bank'),
        name: 'Checking account',
        type: PaymentSourceType.account,
      );
      await sources.save(card);
      await sources.save(bank);
      await SqliteEvidenceRepository(database).save(
        EvidenceItem(
          id: EvidenceId('linked-card-evidence'),
          type: EvidenceType.document,
          originalName: 'synthetic-statement.pdf',
          mediaType: 'application/pdf',
          provenance: Provenance(
            id: ProvenanceId('linked-card-provenance'),
            sourceType: ProvenanceSourceType.scan,
            capturedAt: now,
            originalRepresentation: 'Synthetic statement',
          ),
          createdAt: now,
        ),
      );
      final statement = FinancialStatement(
        id: 'linked-card-statement',
        evidenceId: 'linked-card-evidence',
        paymentSourceId: card.id.value,
        status: StatementStatus.ready,
        createdAt: now,
        updatedAt: now,
      );
      final row = StatementRow(
        id: 'linked-card-payment-row',
        statementId: statement.id,
        position: 0,
        originalText: 'AUTOPAY',
        postingDate: DateTime.utc(2026, 8, 9),
        amount: '-10.00',
        currency: 'USD',
        direction: TransactionDirection.transfer.name,
        kind: StatementRowKind.payment,
        status: StatementRowStatus.unresolved,
        createdAt: now,
        updatedAt: now,
      );
      final statementRepository = SqliteStatementRepository(database);
      await statementRepository.saveStatementWithRows(statement, [row]);
      await SqlitePaymentSettlementRepository(database).save(
        PaymentSettlement(
          id: PaymentSettlementId('linked-card-settlement'),
          paymentSourceId: card.id,
          fundingPaymentSourceId: bank.id,
          payment: Money(
            amount: DecimalValue.parse('10.00'),
            currency: CurrencyCode('USD'),
          ),
          paymentDate: '2026-08-09',
          periodStart: '2026-07-01',
          periodEnd: '2026-07-31',
          status: PaymentSettlementStatus.open,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await statementRepository.updateRow(
        StatementRow(
          id: row.id,
          statementId: row.statementId,
          position: row.position,
          originalText: row.originalText,
          postingDate: row.postingDate,
          amount: row.amount,
          currency: row.currency,
          direction: row.direction,
          kind: row.kind,
          status: StatementRowStatus.settled,
          sourceReferenceId: 'payment-settlement:linked-card-settlement',
          createdAt: row.createdAt,
          updatedAt: now,
        ),
      );

      await expectLater(
        sources.save(
          PaymentSource(
            id: bank.id,
            name: bank.name,
            type: PaymentSourceType.debitCard,
          ),
        ),
        throwsA(isA<RepositoryException>()),
      );
      expect(
        (await sources.findById(bank.id))?.type,
        PaymentSourceType.account,
      );
    },
  );

  test('round-trips a complete transaction aggregate', () async {
    final paymentSource = PaymentSource(
      id: PaymentSourceId('source-1'),
      name: 'Wallet',
      type: PaymentSourceType.wallet,
    );
    final merchant = Merchant(id: MerchantId('merchant-1'), name: 'Café 東京');
    final category = Category(
      id: CategoryId('category-1'),
      name: 'Dining',
      origin: CategoryOrigin.user,
    );
    final tag = Tag(id: TagId('tag-1'), name: '旅行');
    await SqlitePaymentSourceRepository(database).save(paymentSource);
    await SqliteMerchantRepository(database).save(merchant);
    await SqliteCategoryRepository(database).save(category);
    await SqliteTagRepository(database).save(tag);

    final original = Money(
      amount: DecimalValue.parse('1250.50'),
      currency: CurrencyCode('JPY'),
    );
    var value = Transaction(
      id: TransactionId('transaction-1'),
      timing: KnownTransactionTime(now),
      money: original,
      direction: TransactionDirection.expense,
      sourceType: TransactionSourceType.import,
      description: '昼ご飯',
      rawCounterparty: 'CAFE TOKYO',
      sourceLanguage: 'ja',
      paymentSourceId: paymentSource.id,
      merchantId: merchant.id,
      categoryId: category.id,
      tagIds: [tag.id],
      provenance: [importProvenance(now)],
      createdAt: now,
      updatedAt: now,
      transactionDate: '2026-08-09',
    );
    value = value.addReviewIssue(
      ReviewIssue(
        id: ReviewIssueId('review-1'),
        transactionId: value.id,
        reason: ReviewIssueReason.uncertain,
        createdAt: now,
      ),
      now,
    );
    value = value.addNormalizedMoney(
      NormalizedMoney(
        original: original,
        converted: Money(
          amount: DecimalValue.parse('8.45'),
          currency: CurrencyCode('USD'),
        ),
        exchangeRate: ExchangeRate(
          id: ExchangeRateId('rate-1'),
          fromCurrency: CurrencyCode('JPY'),
          toCurrency: CurrencyCode('USD'),
          rate: DecimalValue.parse('0.00676'),
          effectiveAt: now,
          source: 'Test rate source',
        ),
      ),
      now,
    );

    await transactions.save(value);
    final restored = await transactions.findById(value.id);

    expect(restored, isNotNull);
    expect(restored!.money, original);
    expect(restored.description, '昼ご飯');
    expect(restored.sourceLanguage, 'ja');
    expect(restored.paymentSourceId, paymentSource.id);
    expect(restored.tagIds, [tag.id]);
    expect(restored.reviewState, TransactionReviewState.needsReview);
    expect(
      restored.normalizedMoney.single.converted.currency,
      CurrencyCode('USD'),
    );
    expect(restored.provenance.single.originalRepresentation, '元の取引');
  });

  test(
    'bulk review query hydrates each matching transaction and children',
    () async {
      final tag = Tag(id: TagId('bulk-tag'), name: 'Bulk');
      await SqliteTagRepository(database).save(tag);
      final first = minimalTransaction(now, id: 'transaction-1').addReviewIssue(
        ReviewIssue(
          id: ReviewIssueId('review-bulk-0'),
          transactionId: TransactionId('transaction-1'),
          reason: ReviewIssueReason.uncertain,
          createdAt: now,
        ),
        now,
      );
      final second = minimalTransaction(now, id: 'transaction-2')
          .addReviewIssue(
            ReviewIssue(
              id: ReviewIssueId('review-bulk-1'),
              transactionId: TransactionId('transaction-2'),
              reason: ReviewIssueReason.incomplete,
              createdAt: now,
            ),
            now,
          );
      await transactions.save(
        Transaction(
          id: first.id,
          timing: first.timing,
          money: first.money,
          direction: first.direction,
          sourceType: first.sourceType,
          provenance: first.provenance,
          tagIds: [tag.id],
          reviewIssues: first.reviewIssues,
          createdAt: first.createdAt,
          updatedAt: first.updatedAt,
        ),
      );
      await transactions.save(second);

      final reviewTransactions = await transactions
          .queryTransactionsForReview();
      expect(reviewTransactions, hasLength(2));
      expect(reviewTransactions.map((value) => value.id.value), [
        'transaction-1',
        'transaction-2',
      ]);
      final restored = reviewTransactions.firstWhere(
        (value) => value.id == TransactionId('transaction-1'),
      );
      expect(restored.tagIds, [tag.id]);
      expect(restored.provenance.single.id, ProvenanceId('manual-provenance'));
      expect(
        reviewTransactions.last.reviewIssues.single.id,
        ReviewIssueId('review-bulk-1'),
      );
    },
  );

  test('maps bulk review query database failures', () async {
    await database.close();

    await expectLater(
      transactions.queryTransactionsForReview(),
      throwsA(
        isA<RepositoryException>().having(
          (error) => error.code,
          'code',
          RepositoryFailureCode.unavailable,
        ),
      ),
    );
  });

  test('maps foreign-key failures without leaking SQLite details', () async {
    final value = minimalTransaction(
      now,
    ).assignMerchant(MerchantId('missing'), now);

    await expectLater(
      transactions.save(value),
      throwsA(
        isA<RepositoryException>().having(
          (error) => error.operation,
          'operation',
          isNot(contains('FOREIGN KEY')),
        ),
      ),
    );
    expect(await transactions.findById(value.id), isNull);
  });

  test(
    'creates, lists, archives, and permanently removes transactions',
    () async {
      final value = minimalTransaction(now);
      await transactions.save(value);
      await transactions.save(
        value.archive(now.add(const Duration(minutes: 1))),
      );

      expect(
        (await transactions.listAll()).single.status,
        TransactionStatus.archived,
      );

      await transactions.removePermanently(value.id);
      expect(await transactions.findById(value.id), isNull);
    },
  );

  test(
    'permanent deletion clears a selected duplicate reference before removing a transaction',
    () async {
      final selected = duplicateTransaction(now, id: 'selected-duplicate');
      final other = duplicateTransaction(now, id: 'other-duplicate');
      final third = duplicateTransaction(now, id: 'third-duplicate');
      await transactions.save(selected);
      await transactions.save(other);
      await transactions.save(third);
      await database.connection.insert('duplicate_candidate_groups', {
        'id': 'duplicate:2026-08-09|25|USD|expense',
        'transaction_date': '2026-08-09',
        'amount_coefficient': '25',
        'amount_scale': 0,
        'currency': 'USD',
        'direction': 'expense',
        'status': DuplicateCandidateGroupStatus.consolidated.name,
        'selected_transaction_id': selected.id.value,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      for (final id in [selected.id, other.id, third.id]) {
        await database.connection
            .insert('duplicate_candidate_group_transactions', {
              'group_id': 'duplicate:2026-08-09|25|USD|expense',
              'transaction_id': id.value,
            });
      }
      await database.connection.insert('reconciliation_candidates', {
        'id': 'candidate-selected-duplicate',
        'receipt_transaction_id': selected.id.value,
        'payment_transaction_id': other.id.value,
        'score': 0.9,
        'reasons_json': '[]',
        'status': 'proposed',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });
      await database.connection.insert('reconciliation_links', {
        'id': 'link-selected-duplicate',
        'candidate_id': 'candidate-selected-duplicate',
        'receipt_transaction_id': selected.id.value,
        'payment_transaction_id': other.id.value,
        'created_at': now.toIso8601String(),
      });

      await transactions.removePermanently(selected.id);

      expect(await transactions.findById(selected.id), isNull);
      expect(
        (await database.connection.query('duplicate_candidate_groups')).single,
        allOf(
          containsPair('selected_transaction_id', isNull),
          containsPair('status', DuplicateCandidateGroupStatus.unresolved.name),
          containsPair('updated_at', isNot(now.toIso8601String())),
        ),
      );
      expect(await database.connection.query('reconciliation_links'), isEmpty);
      expect(
        await database.connection.query('reconciliation_candidates'),
        isEmpty,
      );

      final restored = (await SqliteDuplicateCandidateGroupRepository(
        database,
      ).list()).single;
      expect(restored.transactionIds, [other.id, third.id]);
      expect(restored.status, DuplicateCandidateGroupStatus.unresolved);
      expect(restored.integrityIssue, isNull);
    },
  );

  test(
    'reconciliation confirmation rejects caller endpoints that differ from SQLite',
    () async {
      final receipt = duplicateTransaction(now, id: 'reconciliation-receipt');
      final payment = duplicateTransaction(now, id: 'reconciliation-payment');
      final other = duplicateTransaction(now, id: 'reconciliation-other');
      await transactions.save(receipt);
      await transactions.save(payment);
      await transactions.save(other);
      await database.connection.insert('reconciliation_candidates', {
        'id': 'reconciliation-endpoint-candidate',
        'receipt_transaction_id': receipt.id.value,
        'payment_transaction_id': payment.id.value,
        'score': 0.9,
        'reasons_json': '[]',
        'status': ReconciliationCandidateStatus.proposed.name,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      final candidate = ReconciliationCandidate(
        id: 'reconciliation-endpoint-candidate',
        receiptTransactionId: other.id,
        paymentTransactionId: payment.id,
        score: 0.9,
        reasons: const [],
      );
      final link = ReconciliationLink(
        id: 'reconciliation-endpoint-link',
        candidateId: candidate.id,
        receiptTransactionId: candidate.receiptTransactionId,
        paymentTransactionId: candidate.paymentTransactionId,
        createdAt: now,
      );

      await expectLater(
        SqliteReconciliationWorkflowRepository(
          database,
        ).confirm(candidate, link),
        throwsA(
          isA<RepositoryException>().having(
            (error) => error.code,
            'code',
            RepositoryFailureCode.constraint,
          ),
        ),
      );
      expect(
        (await database.connection.query(
          'reconciliation_candidates',
          where: 'id = ?',
          whereArgs: [candidate.id],
        )).single['status'],
        ReconciliationCandidateStatus.proposed.name,
      );
      expect(await database.connection.query('reconciliation_links'), isEmpty);
    },
  );

  test(
    'reconciliation confirmation rejects reused receipt or payment endpoints',
    () async {
      final receipt = duplicateTransaction(now, id: 'reused-receipt');
      final payment = duplicateTransaction(now, id: 'reused-payment');
      final otherPayment = duplicateTransaction(
        now,
        id: 'reused-other-payment',
      );
      await transactions.save(receipt);
      await transactions.save(payment);
      await transactions.save(otherPayment);
      for (final candidate in [('first', payment), ('second', otherPayment)]) {
        await database.connection.insert('reconciliation_candidates', {
          'id': 'reused-${candidate.$1}',
          'receipt_transaction_id': receipt.id.value,
          'payment_transaction_id': candidate.$2.id.value,
          'score': 0.9,
          'reasons_json': '[]',
          'status': ReconciliationCandidateStatus.proposed.name,
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        });
      }
      final workflow = SqliteReconciliationWorkflowRepository(database);
      await workflow.confirm(
        ReconciliationCandidate(
          id: 'reused-first',
          receiptTransactionId: receipt.id,
          paymentTransactionId: payment.id,
          score: .9,
          reasons: const [],
        ),
        ReconciliationLink(
          id: 'reused-first-link',
          candidateId: 'reused-first',
          receiptTransactionId: receipt.id,
          paymentTransactionId: payment.id,
          createdAt: now,
        ),
      );

      await expectLater(
        workflow.confirm(
          ReconciliationCandidate(
            id: 'reused-second',
            receiptTransactionId: receipt.id,
            paymentTransactionId: otherPayment.id,
            score: .9,
            reasons: const [],
          ),
          ReconciliationLink(
            id: 'reused-second-link',
            candidateId: 'reused-second',
            receiptTransactionId: receipt.id,
            paymentTransactionId: otherPayment.id,
            createdAt: now,
          ),
        ),
        throwsA(
          isA<RepositoryException>().having(
            (error) => error.code,
            'code',
            RepositoryFailureCode.constraint,
          ),
        ),
      );
      expect(
        (await database.connection.query('reconciliation_links')).length,
        1,
      );
    },
  );

  test('searches and filters transactions locally', () async {
    final paymentSource = PaymentSource(
      id: PaymentSourceId('search-source'),
      name: 'Everyday Card',
      type: PaymentSourceType.card,
      displayIdentity: 'Visa •••• 1234',
      issuer: 'Search Bank',
      note: 'Household spending',
    );
    final merchant = Merchant(
      id: MerchantId('search-merchant'),
      name: 'Costco Wholesale',
    );
    final category = Category(
      id: CategoryId('search-category'),
      name: 'Groceries',
      origin: CategoryOrigin.system,
    );
    final tag = Tag(id: TagId('search-tag'), name: 'Household');
    await SqlitePaymentSourceRepository(database).save(paymentSource);
    await SqliteMerchantRepository(database).save(merchant);
    await SqliteCategoryRepository(database).save(category);
    await SqliteTagRepository(database).save(tag);
    await SqliteMasterTranslationRepository(database).saveAll([
      const MasterTranslation(
        masterType: 'category',
        masterId: 'search-category',
        locale: 'zh-Hans',
        label: '杂货',
      ),
      const MasterTranslation(
        masterType: 'tag',
        masterId: 'search-tag',
        locale: 'zh-Hans',
        label: '家庭',
      ),
    ]);
    final value = Transaction(
      id: TransactionId('searchable-transaction'),
      timing: KnownTransactionTime(now),
      money: Money(
        amount: DecimalValue.parse('42.25'),
        currency: CurrencyCode('EUR'),
      ),
      direction: TransactionDirection.expense,
      sourceType: TransactionSourceType.manual,
      description: 'Déjeuner à Paris',
      rawCounterparty: 'Café 東京',
      externalReference: 'receipt-東京-42',
      notes: 'Client meeting',
      merchantId: merchant.id,
      categoryId: category.id,
      tagIds: [tag.id],
      paymentSourceId: paymentSource.id,
      provenance: [
        Provenance(
          id: ProvenanceId('search-provenance'),
          sourceType: ProvenanceSourceType.userEntry,
          capturedAt: now,
        ),
      ],
      createdAt: now,
      updatedAt: now,
      transactionDate: '2026-08-09',
    );
    await transactions.save(value);
    final evidence = SqliteEvidenceRepository(database);
    await evidence.save(
      EvidenceItem(
        id: EvidenceId('search-evidence'),
        type: EvidenceType.document,
        originalName: 'costco-receipt.pdf',
        mediaType: 'application/pdf',
        provenance: Provenance(
          id: ProvenanceId('search-evidence-provenance'),
          sourceType: ProvenanceSourceType.userEntry,
          capturedAt: now,
        ),
        createdAt: now,
      ),
    );
    await evidence.saveExtraction(
      Extraction(
        id: ExtractionId('search-extraction'),
        evidenceId: EvidenceId('search-evidence'),
        values: {'rawText': '原始收据文本'},
        provenance: Provenance(
          id: ProvenanceId('search-extraction-provenance'),
          sourceType: ProvenanceSourceType.userEntry,
          capturedAt: now,
        ),
        createdAt: now,
      ),
    );
    await evidence.link(
      AttachmentLink(
        id: AttachmentLinkId('search-attachment'),
        transactionId: value.id,
        evidenceId: EvidenceId('search-evidence'),
        createdAt: now,
      ),
    );

    for (final term in [
      'déjeuner',
      'café 東京',
      'client meeting',
      'costco',
      'groceries',
      'household',
      'everyday card',
      'receipt-東京-42',
      'costco-receipt.pdf',
      '原始收据文本',
      '杂货',
      '家庭',
    ]) {
      final match = await transactions.query(
        TransactionRepositoryQuery(text: term),
      );
      expect(
        match.map((transaction) => transaction.id),
        contains(value.id),
        reason: term,
      );
    }

    final matching = await transactions.query(
      TransactionRepositoryQuery(
        text: 'costco',
        from: DateTime.utc(2026, 8, 9),
        to: DateTime.utc(2026, 8, 9),
        currency: 'eur',
        direction: TransactionDirection.expense,
        categoryId: category.id,
        paymentSourceId: paymentSource.id,
        status: TransactionStatus.active,
        needsReview: false,
      ),
    );
    final excluded = await transactions.query(
      const TransactionRepositoryQuery(text: 'missing'),
    );

    expect(matching.single.id, value.id);
    expect(excluded, isEmpty);

    final undated = minimalTransaction(now, id: 'undated-transaction');
    final occurredFallback = timedTransaction(
      id: 'occurred-fallback-transaction',
      occurredAt: DateTime.utc(2026, 8, 9, 12),
      now: now,
    );
    await transactions.save(undated);
    await transactions.save(occurredFallback);
    final boundedWithoutUndated = await transactions.query(
      TransactionRepositoryQuery(
        from: DateTime.utc(2026, 8, 9),
        to: DateTime.utc(2026, 8, 9),
        occurredAtFrom: DateTime.utc(2026, 8, 9),
        occurredAtToExclusive: DateTime.utc(2026, 8, 10),
        status: TransactionStatus.active,
      ),
    );
    final boundedWithUndated = await transactions.query(
      TransactionRepositoryQuery(
        from: DateTime.utc(2026, 8, 9),
        to: DateTime.utc(2026, 8, 9),
        occurredAtFrom: DateTime.utc(2026, 8, 9),
        occurredAtToExclusive: DateTime.utc(2026, 8, 10),
        status: TransactionStatus.active,
        includeUndated: true,
      ),
    );

    expect(
      boundedWithoutUndated.map((transaction) => transaction.id),
      isNot(contains(undated.id)),
    );
    expect(
      boundedWithoutUndated.map((transaction) => transaction.id),
      contains(occurredFallback.id),
    );
    expect(
      boundedWithUndated.map((transaction) => transaction.id),
      contains(undated.id),
    );

    final uncategorized = minimalTransaction(
      now,
      id: 'uncategorized-transaction',
    );
    await transactions.save(uncategorized);
    final authoritative = await transactions.query(
      TransactionRepositoryQuery(
        transactionIds: [uncategorized.id],
        categoryId: CategoryId('uncategorized'),
      ),
    );
    expect(authoritative.map((transaction) => transaction.id), [
      uncategorized.id,
    ]);
  });

  test('stores evidence links and suggestions separately', () async {
    final transaction = minimalTransaction(now);
    await transactions.save(transaction);
    final evidenceRepository = SqliteEvidenceRepository(database);
    final evidence = EvidenceItem(
      id: EvidenceId('evidence-1'),
      type: EvidenceType.receiptImage,
      originalName: '領収書.jpg',
      mediaType: 'image/jpeg',
      provenance: Provenance(
        id: ProvenanceId('evidence-provenance'),
        sourceType: ProvenanceSourceType.scan,
        capturedAt: now,
        originalRepresentation: '領収書.jpg',
        sourceLanguage: 'ja',
      ),
      createdAt: now,
      sourceLanguage: 'ja',
      localFileName: 'evidence-1.jpg',
    );
    await evidenceRepository.save(evidence);
    await evidenceRepository.link(
      AttachmentLink(
        id: AttachmentLinkId('link-1'),
        transactionId: transaction.id,
        evidenceId: evidence.id,
        createdAt: now,
      ),
    );
    await evidenceRepository.saveExtraction(
      Extraction(
        id: ExtractionId('evidence-extraction'),
        evidenceId: evidence.id,
        values: const {'rawText': 'sensitive OCR text'},
        provenance: Provenance(
          id: ProvenanceId('extraction-provenance'),
          sourceType: ProvenanceSourceType.evidenceExtraction,
          capturedAt: now,
          originalRepresentation: 'sensitive OCR text',
        ),
        createdAt: now,
      ),
    );
    await evidenceRepository.link(
      AttachmentLink(
        id: AttachmentLinkId('link-duplicate'),
        transactionId: transaction.id,
        evidenceId: evidence.id,
        createdAt: now,
      ),
    );
    await transactions.save(
      transaction.assignMerchant(null, now.add(const Duration(minutes: 1))),
    );
    expect(
      (await evidenceRepository.listForTransaction(transaction.id)).single.id,
      evidence.id,
    );
    final suggestions = SqliteSuggestionRepository(database);
    final suggestion = Suggestion(
      id: SuggestionId('suggestion-1'),
      transactionId: transaction.id,
      target: SuggestionTarget.category,
      proposedValue: 'Dining',
      method: SuggestionMethod.localAi,
      provenance: Provenance(
        id: ProvenanceId('suggestion-provenance'),
        sourceType: ProvenanceSourceType.localAi,
        capturedAt: now,
        originalRepresentation: 'Dining',
      ),
      createdAt: now,
      confidence: 0.8,
    );
    await suggestions.save(suggestion);

    expect(
      (await evidenceRepository.listForTransaction(
        transaction.id,
      )).single.localFileName,
      'evidence-1.jpg',
    );
    expect(
      (await suggestions.listForTransaction(transaction.id)).single.status,
      SuggestionStatus.proposed,
    );
    await evidenceRepository.remove(evidence.id);
    expect(await evidenceRepository.findById(evidence.id), isNull);
    expect(
      await evidenceRepository.listForTransaction(transaction.id),
      isEmpty,
    );
    expect(
      await database.connection.query(
        'provenances',
        where: 'id = ?',
        whereArgs: ['evidence-provenance'],
      ),
      isEmpty,
    );
    expect(
      await database.connection.query(
        'provenances',
        where: 'id = ?',
        whereArgs: ['extraction-provenance'],
      ),
      isEmpty,
      reason:
          'Permanent evidence deletion must remove orphaned OCR provenance.',
    );
  });

  test(
    'permanent deletion removes only exclusively owned evidence files',
    () async {
      final exclusiveTransaction = minimalTransaction(
        now,
        id: 'evidence-owner',
      );
      final sharedTransaction = minimalTransaction(now, id: 'evidence-shared');
      final statementTransaction = minimalTransaction(
        now,
        id: 'evidence-statement-owner',
      );
      await transactions.save(exclusiveTransaction);
      await transactions.save(sharedTransaction);
      await transactions.save(statementTransaction);

      final evidenceRepository = SqliteEvidenceRepository(database);
      Future<EvidenceItem> saveEvidence(String id) async {
        final value = EvidenceItem(
          id: EvidenceId(id),
          type: EvidenceType.document,
          originalName: '$id.pdf',
          mediaType: 'application/pdf',
          provenance: Provenance(
            id: ProvenanceId('$id-provenance'),
            sourceType: ProvenanceSourceType.scan,
            capturedAt: now,
            originalRepresentation: '$id.pdf',
          ),
          createdAt: now,
          localFileName: '$id.pdf',
        );
        await evidenceRepository.save(value);
        return value;
      }

      final exclusive = await saveEvidence('evidence-exclusive');
      final shared = await saveEvidence('evidence-shared');
      final statementOwned = await saveEvidence('evidence-statement');
      await evidenceRepository.link(
        AttachmentLink(
          id: AttachmentLinkId('attachment-exclusive'),
          transactionId: exclusiveTransaction.id,
          evidenceId: exclusive.id,
          createdAt: now,
        ),
      );
      await evidenceRepository.link(
        AttachmentLink(
          id: AttachmentLinkId('attachment-shared-one'),
          transactionId: exclusiveTransaction.id,
          evidenceId: shared.id,
          createdAt: now,
        ),
      );
      await evidenceRepository.link(
        AttachmentLink(
          id: AttachmentLinkId('attachment-shared-two'),
          transactionId: sharedTransaction.id,
          evidenceId: shared.id,
          createdAt: now,
        ),
      );
      await evidenceRepository.link(
        AttachmentLink(
          id: AttachmentLinkId('attachment-statement'),
          transactionId: statementTransaction.id,
          evidenceId: statementOwned.id,
          createdAt: now,
        ),
      );
      await SqliteStatementRepository(database).saveStatement(
        FinancialStatement(
          id: 'statement-owned-evidence',
          evidenceId: statementOwned.id.value,
          status: StatementStatus.needsSource,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final deletedFiles = <String>[];
      final delete = DeleteTransactionPermanently(
        transactions,
        evidence: evidenceRepository,
        deleteEvidenceFile: (value) async {
          deletedFiles.add(value.id.value);
        },
      );
      expect(
        await delete(exclusiveTransaction.id.value),
        isA<ApplicationSuccess<void>>(),
      );
      expect(await evidenceRepository.findById(exclusive.id), isNull);
      expect(deletedFiles, [exclusive.id.value]);
      expect(await evidenceRepository.findById(shared.id), isNotNull);
      expect(await evidenceRepository.findById(statementOwned.id), isNotNull);
      expect(
        (await evidenceRepository.listForTransaction(
          sharedTransaction.id,
        )).single.id,
        shared.id,
      );

      final cleanupFailureTransaction = minimalTransaction(
        now,
        id: 'cleanup-failure-transaction',
      );
      final cleanupFailureEvidence = testEvidence(
        'cleanup-failure-evidence',
        now,
      );
      await transactions.save(cleanupFailureTransaction);
      await evidenceRepository.save(cleanupFailureEvidence);
      await evidenceRepository.link(
        AttachmentLink(
          id: AttachmentLinkId('attachment-cleanup-failure'),
          transactionId: cleanupFailureTransaction.id,
          evidenceId: cleanupFailureEvidence.id,
          createdAt: now,
        ),
      );
      final cleanupFailureDelete = DeleteTransactionPermanently(
        transactions,
        evidence: evidenceRepository,
        deleteEvidenceFile: (_) async {
          throw const FileSystemException('forced evidence cleanup failure');
        },
      );
      expect(
        await cleanupFailureDelete(cleanupFailureTransaction.id.value),
        isA<ApplicationFailure<void>>(),
      );
      expect(
        await evidenceRepository.findById(cleanupFailureEvidence.id),
        isNotNull,
        reason: 'Failed file cleanup must retain metadata for recovery.',
      );
      final recovery = CleanupUnreferencedEvidence(
        evidenceRepository,
        deleteEvidenceFile: (_) async {},
      );
      final recovered = await recovery(cleanupFailureEvidence.id.value);
      expect(recovered, isA<ApplicationSuccess<bool>>());
      expect((recovered as ApplicationSuccess<bool>).value, isTrue);
      expect(
        await evidenceRepository.findById(cleanupFailureEvidence.id),
        isNull,
      );
    },
  );

  test(
    'bounds null-date occurred_at fallback rows at the database query boundary',
    () async {
      final inside = timedTransaction(
        id: 'financial-period-inside',
        occurredAt: DateTime.utc(2026, 10, 1, 6, 30),
        now: now,
      );
      final outside = timedTransaction(
        id: 'financial-period-outside',
        occurredAt: DateTime.utc(2026, 10, 1, 7, 30),
        now: now,
      );
      final newerInside = timedTransaction(
        id: 'financial-period-newer-inside',
        occurredAt: DateTime.utc(2026, 10, 1, 6, 45),
        now: now,
      );
      final legacyBlank = timedTransaction(
        id: 'financial-period-legacy-blank',
        occurredAt: DateTime.utc(2026, 10, 1, 6, 40),
        now: now,
      );
      final archived = timedTransaction(
        id: 'financial-period-archived',
        occurredAt: DateTime.utc(2026, 9, 15, 12),
        now: now,
      ).archive(now.add(const Duration(minutes: 1)));
      await transactions.save(inside);
      await transactions.save(outside);
      await transactions.save(newerInside);
      await transactions.save(legacyBlank);
      // A pre-existing database may contain blank text instead of NULL.
      await database.connection.update(
        'transactions',
        {'transaction_date': '  '},
        where: 'id = ?',
        whereArgs: [legacyBlank.id.value],
      );
      await transactions.save(archived);

      final result = await transactions.query(
        TransactionRepositoryQuery(
          from: DateTime.utc(2026, 9, 1),
          to: DateTime.utc(2026, 9, 30),
          includeUndated: true,
          occurredAtFrom: DateTime.utc(2026, 9, 1, 7),
          occurredAtToExclusive: DateTime.utc(2026, 10, 1, 7),
          status: TransactionStatus.active,
        ),
      );

      expect(result.map((value) => value.id), [
        newerInside.id,
        legacyBlank.id,
        inside.id,
      ]);
    },
  );

  test('compares migrated legacy offset timestamps by instant', () async {
    final legacy = timedTransaction(
      id: 'legacy-offset-timestamp',
      occurredAt: DateTime.utc(2026, 10, 1, 7, 30),
      now: now,
    );
    await transactions.save(legacy);
    await database.connection.update(
      'transactions',
      {
        'occurred_at': '2026-10-01T00:30:00.000-07:00',
        'occurred_at_utc': '2026-10-01T00:30:00.000-07:00',
      },
      where: 'id = ?',
      whereArgs: [legacy.id.value],
    );

    for (final statement in splitSqlStatements(
      await migrationSqlForVersion(12),
    )) {
      await database.connection.execute(statement);
    }
    final result = await transactions.query(
      TransactionRepositoryQuery(
        from: DateTime.utc(2026, 10, 1),
        to: DateTime.utc(2026, 10, 1),
        occurredAtFrom: DateTime.utc(2026, 10, 1, 7),
        occurredAtToExclusive: DateTime.utc(2026, 10, 1, 8),
        status: TransactionStatus.active,
      ),
    );

    expect(result.map((value) => value.id), contains(legacy.id));
  });

  test('trims legacy transaction dates for bounded queries', () async {
    final legacy = timedTransaction(
      id: 'legacy-whitespace-date',
      occurredAt: DateTime.utc(2026, 10, 1, 7, 30),
      now: now,
    );
    await transactions.save(legacy);
    await database.connection.update(
      'transactions',
      {'transaction_date': ' 2026-10-01 '},
      where: 'id = ?',
      whereArgs: [legacy.id.value],
    );

    final result = await transactions.query(
      TransactionRepositoryQuery(
        from: DateTime.utc(2026, 10, 1),
        to: DateTime.utc(2026, 10, 1),
        status: TransactionStatus.active,
      ),
    );

    expect(result.map((value) => value.id), contains(legacy.id));
    expect(result.single.transactionDate, '2026-10-01');
  });

  test('normalizes newly persisted transaction instants to UTC', () async {
    final value = timedTransaction(
      id: 'new-local-timestamp',
      occurredAt: DateTime.parse('2026-10-01T00:30:00-07:00'),
      now: now,
    );
    await transactions.save(value);

    final row = (await database.connection.query(
      'transactions',
      columns: ['occurred_at', 'occurred_at_utc'],
      where: 'id = ?',
      whereArgs: [value.id.value],
    )).single;
    expect(row['occurred_at'], '2026-10-01T07:30:00.000Z');
    expect(row['occurred_at_utc'], '2026-10-01T07:30:00.000Z');
  });
}

Transaction minimalTransaction(
  DateTime now, {
  String id = 'transaction-minimal',
}) => Transaction(
  id: TransactionId(id),
  timing: const UnknownTransactionTime(UnknownTransactionTimeReason.pending),
  money: Money(amount: DecimalValue.parse('10'), currency: CurrencyCode('EUR')),
  direction: TransactionDirection.expense,
  sourceType: TransactionSourceType.manual,
  provenance: [
    Provenance(
      id: ProvenanceId('manual-provenance'),
      sourceType: ProvenanceSourceType.userEntry,
      capturedAt: now,
    ),
  ],
  createdAt: now,
  updatedAt: now,
);

Transaction duplicateTransaction(DateTime now, {required String id}) =>
    Transaction(
      id: TransactionId(id),
      timing: KnownTransactionTime(now),
      money: Money(
        amount: DecimalValue.parse('25'),
        currency: CurrencyCode('USD'),
      ),
      direction: TransactionDirection.expense,
      sourceType: TransactionSourceType.manual,
      provenance: [
        Provenance(
          id: ProvenanceId('$id-provenance'),
          sourceType: ProvenanceSourceType.userEntry,
          capturedAt: now,
        ),
      ],
      createdAt: now,
      updatedAt: now,
      transactionDate: '2026-08-09',
    );

Transaction timedTransaction({
  required String id,
  required DateTime occurredAt,
  required DateTime now,
}) => Transaction(
  id: TransactionId(id),
  timing: KnownTransactionTime(occurredAt),
  money: Money(amount: DecimalValue.parse('10'), currency: CurrencyCode('USD')),
  direction: TransactionDirection.expense,
  sourceType: TransactionSourceType.manual,
  provenance: [
    Provenance(
      id: ProvenanceId('$id-provenance'),
      sourceType: ProvenanceSourceType.userEntry,
      capturedAt: now,
    ),
  ],
  createdAt: now,
  updatedAt: now,
);

Provenance importProvenance(DateTime now) => Provenance(
  id: ProvenanceId('import-provenance'),
  sourceType: ProvenanceSourceType.import,
  capturedAt: now,
  sourceId: 'file-row-1',
  originalRepresentation: '元の取引',
  sourceLanguage: 'ja',
);

EvidenceItem testEvidence(String id, DateTime now) => EvidenceItem(
  id: EvidenceId(id),
  type: EvidenceType.receiptImage,
  originalName: '$id.png',
  mediaType: 'image/png',
  localFileName: '$id.png',
  provenance: Provenance(
    id: ProvenanceId('$id-provenance'),
    sourceType: ProvenanceSourceType.scan,
    capturedAt: now,
    originalRepresentation: '$id.png',
  ),
  createdAt: now,
);
