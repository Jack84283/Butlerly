import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/features/analysis/presentation/widgets/analysis_activity.dart';
import 'package:butlerly/features/analysis/presentation/widgets/analysis_summary.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/finance_formatters.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../../integration_test/support/visual_verification_app_state.dart';
import '../../integration_test/support/visual_verification_runtime.dart';
import '../../integration_test/support/visual_verification_scenarios.dart';

const _serviceState = <String, Object?>{
  'state': 'home-populated-january-2026',
  'periodStart': '2026-01-01',
  'periodEnd': '2026-01-15',
  'spending': '1634.17',
  'income': '4200',
  'netCashFlow': '2565.83',
  'eligibleTransactionCount': '5',
  'currency': 'USD',
};

const _analysisServiceState = <String, Object?>{
  'state': 'analysis-populated-january-2026',
  'periodStart': '2026-01-01',
  'periodEnd': '2026-01-31',
  'spending': '1634.17',
  'income': '4200',
  'netCashFlow': '2565.83',
  'eligibleTransactionCount': '6',
  'currency': 'USD',
};

const _transactionsServiceState = <String, Object?>{
  'state': 'transactions-populated',
  'dateRangeStart': '2026-01-01',
  'dateRangeEnd': '2026-01-31',
  'representativeTransactions': <Object?>[
    <String, Object?>{
      'id': 'visual.transaction.uncategorized',
      'renderedIdentity': 'Synthetic review purchase',
      'amount': '19.75',
      'currency': 'USD',
      'direction': 'expense',
    },
    <String, Object?>{
      'id': 'visual.transaction.payroll',
      'renderedIdentity': 'Synthetic Employer',
      'amount': '4200.00',
      'currency': 'USD',
      'direction': 'income',
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('correct service and rendered Home financial values pass', (
    tester,
  ) async {
    await _pumpHome(tester);

    final observation = _observeHome(tester);

    expect(observation.ready, isTrue);
    expect(observation.verifiedState, containsPair('status', 'ready'));
    expect(observation.verifiedState['spending'], isNotEmpty);
    expect(observation.verifiedState['financial period'], isNotEmpty);
  });

  for (final mismatch in const <(String, String, String)>[
    ('spending', 'spending', r'$99.00'),
    ('income', 'income', r'$99.00'),
    ('netCashFlow', 'net cash flow', r'$99.00'),
    ('eligibleTransactionCount', 'transaction count', '99'),
    ('period', 'financial period', 'Dec 1 – Dec 31, 2025'),
  ]) {
    testWidgets('incorrect rendered ${mismatch.$2} does not become ready', (
      tester,
    ) async {
      await _pumpHome(tester, overrides: {mismatch.$1: mismatch.$3});

      final observation = _observeHome(tester);

      expect(observation.ready, isFalse);
      expect(observation.verifiedState, isEmpty);
      expect(
        observation.summary,
        contains(visualVerificationScenarios.first.id),
      );
      expect(observation.summary, contains(mismatch.$2));
      expect(observation.summary, contains('expected'));
      expect(observation.summary, contains('observed'));
    });
  }

  for (final unexpected in const ['0', '—']) {
    testWidgets(
      'unexpected ${unexpected == '0' ? 'zero' : 'unavailable value'} fails',
      (tester) async {
        await _pumpHome(tester, overrides: {'spending': unexpected});

        final observation = _observeHome(tester);

        expect(observation.ready, isFalse);
        expect(observation.summary, contains('spending'));
        expect(observation.summary, contains(unexpected));
      },
    );
  }

  for (final locale in const [Locale('en'), Locale('zh'), Locale('es')]) {
    testWidgets(
      'localized rendered financial formatting passes for ${locale.languageCode}',
      (tester) async {
        await _pumpHome(tester, locale: locale);

        final observation = _observeHome(tester);

        expect(observation.ready, isTrue, reason: observation.summary);
      },
    );
  }

  group('Analysis rendered financial associations', () {
    testWidgets('correctly associated metrics and exact count pass', (
      tester,
    ) async {
      await _pumpAnalysis(tester);

      final observation = _observeAnalysis(tester);

      expect(observation.ready, isTrue, reason: observation.summary);
      expect(observation.verifiedState['spending'], isNotEmpty);
      expect(observation.verifiedState['income'], isNotEmpty);
      expect(observation.verifiedState['net cash flow'], isNotEmpty);
      expect(observation.verifiedState['transaction count'], 6);
    });

    for (final swap in const <(String, Map<String, String>)>[
      (
        'income and net cash flow',
        <String, String>{'income': '2565.83', 'netCashFlow': '4200'},
      ),
      (
        'spending and income',
        <String, String>{'spending': '4200', 'income': '1634.17'},
      ),
      (
        'spending and net cash flow',
        <String, String>{'spending': '2565.83', 'netCashFlow': '1634.17'},
      ),
    ]) {
      testWidgets('swapped ${swap.$1} fail their metric scopes', (
        tester,
      ) async {
        await _pumpAnalysis(tester, metricValues: swap.$2);

        final observation = _observeAnalysis(tester);

        expect(observation.ready, isFalse);
        expect(observation.verifiedState, isEmpty);
        expect(observation.summary, contains('expected'));
        expect(observation.summary, contains('observed'));
      });
    }

    testWidgets(
      'duplicate amount in an unrelated metric cannot satisfy income',
      (tester) async {
        await _pumpAnalysis(
          tester,
          metricValues: const {'income': '99', 'netCashFlow': '4200'},
        );

        final observation = _observeAnalysis(tester);

        expect(observation.ready, isFalse);
        expect(observation.summary, contains('income'));
        expect(observation.summary, contains('99.00 USD'));
      },
    );

    testWidgets('incorrect Analysis financial period fails', (tester) async {
      await _pumpAnalysis(tester, periodOverride: 'Dec 1 – Dec 31, 2025');

      final observation = _observeAnalysis(tester);

      expect(observation.ready, isFalse);
      expect(observation.summary, contains('financial period'));
    });

    for (final count in const ['16', '60', '66', '5', '0']) {
      testWidgets('expected 6 rejects rendered transaction count $count', (
        tester,
      ) async {
        await _pumpAnalysis(tester, countValue: count);

        final observation = _observeAnalysis(tester);

        expect(observation.ready, isFalse);
        expect(observation.summary, contains('transaction count'));
        expect(observation.summary, contains('expected 6'));
        expect(observation.summary, contains('observed $count'));
      });
    }

    testWidgets('missing Analysis transaction count fails', (tester) async {
      await _pumpAnalysis(tester, countUnavailable: true);

      final observation = _observeAnalysis(tester);

      expect(observation.ready, isFalse);
      expect(observation.summary, contains('transaction count'));
      expect(observation.summary, contains('observed null'));
    });

    testWidgets('unrelated numeric text cannot satisfy transaction count', (
      tester,
    ) async {
      await _pumpAnalysis(
        tester,
        countValue: '16',
        unrelatedText: '6 Transactions',
      );

      final observation = _observeAnalysis(tester);

      expect(observation.ready, isFalse);
      expect(observation.summary, contains('transaction count'));
      expect(observation.summary, contains('observed 16'));
    });

    for (final value in const ['0', 'unavailable']) {
      testWidgets('unexpected $value Analysis spending fails', (tester) async {
        await _pumpAnalysis(
          tester,
          metricValues: value == '0' ? const {'spending': '0'} : const {},
          unavailableMetrics: value == 'unavailable'
              ? const {'spending'}
              : const {},
        );

        final observation = _observeAnalysis(tester);

        expect(observation.ready, isFalse);
        expect(observation.summary, contains('spending'));
      });
    }

    for (final locale in const [Locale('en'), Locale('zh'), Locale('es')]) {
      testWidgets(
        'associated Analysis metrics pass in ${locale.languageCode}',
        (tester) async {
          await _pumpAnalysis(tester, locale: locale);

          final observation = _observeAnalysis(tester);

          expect(observation.ready, isTrue, reason: observation.summary);
          expect(observation.verifiedState['transaction count'], 6);
        },
      );
    }
  });

  group('Transactions rendered row associations', () {
    testWidgets('correct Compact transaction rows pass', (tester) async {
      await _pumpTransactions(tester, compact: true);

      final observation = _observeTransactions(tester, compact: true);

      expect(observation.ready, isTrue, reason: observation.summary);
    });

    testWidgets('correct Wide transaction rows pass', (tester) async {
      await _pumpTransactions(tester, compact: false);

      final observation = _observeTransactions(tester, compact: false);

      expect(observation.ready, isTrue, reason: observation.summary);
    });

    for (final compact in const [true, false]) {
      final layout = compact ? 'Compact' : 'Wide';
      testWidgets('$layout swapped transaction amounts fail', (tester) async {
        await _pumpTransactions(
          tester,
          compact: compact,
          overrides: const {
            'visual.transaction.uncategorized': {'amount': '4200.00'},
            'visual.transaction.payroll': {'amount': '19.75'},
          },
        );

        final observation = _observeTransactions(tester, compact: compact);

        expect(observation.ready, isFalse);
        expect(
          observation.summary,
          contains('visual.transaction.uncategorized'),
        );
        expect(observation.summary, contains('amount'));
      });
    }

    testWidgets('unrelated Compact row amount cannot satisfy target row', (
      tester,
    ) async {
      await _pumpTransactions(
        tester,
        compact: true,
        overrides: const {
          'visual.transaction.uncategorized': {'amount': '99'},
        },
        extraTransactions: const [
          <String, Object?>{
            'id': 'visual.transaction.unrelated',
            'renderedIdentity': 'Unrelated transaction',
            'amount': '19.75',
            'currency': 'USD',
            'direction': 'expense',
          },
        ],
      );

      final observation = _observeTransactions(tester, compact: true);

      expect(observation.ready, isFalse);
      expect(observation.summary, contains('visual.transaction.uncategorized'));
    });

    for (final compact in const [true, false]) {
      final layout = compact ? 'Compact' : 'Wide';
      testWidgets('incorrect $layout transaction currency fails', (
        tester,
      ) async {
        await _pumpTransactions(
          tester,
          compact: compact,
          overrides: const {
            'visual.transaction.uncategorized': {'currency': 'EUR'},
          },
        );

        final observation = _observeTransactions(tester, compact: compact);

        expect(observation.ready, isFalse);
        expect(observation.summary, contains('amount'));
        expect(observation.summary, contains(compact ? 'EUR' : '€'));
      });

      testWidgets('incorrect $layout transaction direction fails', (
        tester,
      ) async {
        await _pumpTransactions(
          tester,
          compact: compact,
          overrides: const {
            'visual.transaction.uncategorized': {'direction': 'income'},
          },
        );

        final observation = _observeTransactions(tester, compact: compact);

        expect(observation.ready, isFalse);
        expect(observation.summary, contains('amount'));
        expect(observation.summary, contains('+'));
      });
    }

    testWidgets('incorrect Compact transaction identity fails', (tester) async {
      await _pumpTransactions(
        tester,
        compact: true,
        overrides: const {
          'visual.transaction.uncategorized': {
            'renderedIdentity': 'Wrong transaction',
          },
        },
      );

      final observation = _observeTransactions(tester, compact: true);

      expect(observation.ready, isFalse);
      expect(observation.summary, contains('identity'));
      expect(observation.summary, contains('missing transaction row'));
    });
  });

  testWidgets('failed rendered assertion cannot produce capture metadata', (
    tester,
  ) async {
    await _pumpHome(tester, overrides: const {'spending': '—'});
    final failed = _observeHome(tester);
    expect(failed.ready, isFalse);

    await expectLater(
      waitForVisualReadiness(
        scenarioId: visualVerificationScenarios.first.id,
        expectedState: 'home-populated-january-2026',
        probe: () => failed,
        pump: (_) {},
        timeout: const Duration(milliseconds: 1),
        interval: const Duration(milliseconds: 1),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          allOf(contains('spending'), contains('observed')),
        ),
      ),
    );
  });
}

VisualReadinessObservation _observeHome(WidgetTester tester) =>
    observeRenderedFinancialState(
      tester: tester,
      scenario: visualVerificationScenarios.first,
      verifiedFinancialState: _serviceState,
    );

VisualReadinessObservation _observeAnalysis(WidgetTester tester) =>
    observeRenderedFinancialState(
      tester: tester,
      scenario: _scenarioFor('analysis-populated-january-2026'),
      verifiedFinancialState: _analysisServiceState,
    );

VisualReadinessObservation _observeTransactions(
  WidgetTester tester, {
  required bool compact,
}) => observeRenderedFinancialState(
  tester: tester,
  scenario: compact
      ? _scenarioFor('transactions-populated', layout: 'compact')
      : _scenarioFor('transactions-populated', layout: 'wide'),
  verifiedFinancialState: _transactionsServiceState,
);

VisualVerificationScenario _scenarioFor(String state, {String? layout}) =>
    visualVerificationScenarios.firstWhere(
      (scenario) =>
          scenario.applicationState == state &&
          (layout == null || scenario.layout == layout),
    );

Future<void> _pumpHome(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  Map<String, String> overrides = const {},
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: Builder(
          builder: (context) {
            String money(String field) =>
                overrides[field] ??
                localizedCompactMoney(
                  context,
                  _serviceState[field]! as String,
                  _serviceState['currency']! as String,
                );
            final period =
                overrides['period'] ??
                localizedPeriodRange(
                  context,
                  startDate: _serviceState['periodStart']! as String,
                  endDate: _serviceState['periodEnd']! as String,
                );
            return Column(
              key: const ValueKey('rendered-financial-test-scope'),
              children: [
                Container(
                  key: const ValueKey('home-summary-card'),
                  child: Text(period),
                ),
                Container(
                  key: const ValueKey('home-summary-metric-spending'),
                  child: Text(money('spending')),
                ),
                Container(
                  key: const ValueKey('home-summary-metric-transactions'),
                  child: Text(
                    overrides['eligibleTransactionCount'] ??
                        localizedCount(
                          context,
                          _serviceState['eligibleTransactionCount']! as String,
                        ),
                  ),
                ),
                Container(
                  key: const ValueKey('home-summary-metric-income'),
                  child: Text(money('income')),
                ),
                Container(
                  key: const ValueKey('home-summary-metric-net-position'),
                  child: Text(money('netCashFlow')),
                ),
                const Text('Synthetic review purchase'),
              ],
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpAnalysis(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  Map<String, String> metricValues = const {},
  Set<String> unavailableMetrics = const {},
  String? periodOverride,
  String countValue = '6',
  bool countUnavailable = false,
  String? unrelatedText,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(834, 1112);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: Builder(
          builder: (context) {
            final period =
                periodOverride ??
                localizedPeriodRange(
                  context,
                  startDate: _analysisServiceState['periodStart']! as String,
                  endDate: _analysisServiceState['periodEnd']! as String,
                );
            AnalysisMetric metric(String field) => _analysisMetric(
              field,
              metricValues[field] ?? _analysisServiceState[field]! as String,
              available: !unavailableMetrics.contains(field),
            );
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    key: const ValueKey('analysis-period-pinned-header'),
                    child: Text(period),
                  ),
                  AnalysisSummary(
                    model: AnalysisOverview(
                      spending: metric('spending'),
                      income: metric('income'),
                      net: metric('netCashFlow'),
                      transactionCount: countUnavailable
                          ? null
                          : _analysisMetric('transactionCount', countValue),
                      insightUnavailable: false,
                      trend: const [],
                      categories: const [],
                      qualityCount: 0,
                      qualityEvaluated: true,
                      qualityLimited: false,
                    ),
                  ),
                  AnalysisActivitySummary(
                    metric: countUnavailable
                        ? null
                        : _analysisMetric('transactionCount', countValue),
                  ),
                  if (unrelatedText != null) Text(unrelatedText),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

AnalysisMetric _analysisMetric(
  String id,
  String value, {
  bool available = true,
}) => AnalysisMetric(
  id: 'visual-test-$id',
  rule: AnalysisRuleDefinition(
    identity: RuleIdentity('ANL-R001'),
    version: RuleVersion('1.0.0'),
    schemaVersion: '1.0.0',
    type: AnalysisRuleType.metric,
    nameKey: 'analysis.rule.r001.name',
    descriptionKey: 'analysis.rule.r001.description',
    enabled: true,
    status: AnalysisRuleStatus.active,
    period: 'selected_period',
    measure: const RuleMeasure(operation: RuleOperation.sum, field: 'amount'),
    grouping: RuleGrouping.none,
    surface: AnalysisSurface.spending,
    baseline: RuleBaseline.none,
    condition: const RuleCondition(operator: 'none'),
    severity: RuleSeverity.info,
    role: AnalysisSemanticRole.expenseTotal,
    definitionHash: RuleDefinitionHash('1' * 64),
  ),
  context: AnalysisContext(
    period: AnalysisPeriod(
      startDate: '2026-01-01',
      endDate: '2026-01-31',
      timeZoneId: 'UTC',
    ),
    datasetMode: DatasetMode.allEligible,
    currencyBasis: CurrencyBasis.baseCurrency,
  ),
  value: DecimalValue.parse(value),
  currency: CurrencyCode('USD'),
  availability: available
      ? AnalysisDataAvailability.sufficient
      : AnalysisDataAvailability.insufficient,
  calculatedAt: DateTime.utc(2026, 1, 31),
);

Future<void> _pumpTransactions(
  WidgetTester tester, {
  required bool compact,
  Map<String, Map<String, String>> overrides = const {},
  List<Map<String, Object?>> extraTransactions = const [],
  Locale locale = const Locale('en'),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = compact
      ? const Size(390, 844)
      : const Size(1024, 768);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final representatives =
      (_transactionsServiceState['representativeTransactions']!
              as List<Object?>)
          .cast<Map<String, Object?>>();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(
                key: ValueKey('transactions-active-filter-summary'),
                child: Text('2026-01-01 – 2026-01-31'),
              ),
              Column(
                key: const ValueKey('transaction-month-2026-01'),
                children: [
                  for (final transaction in [
                    ...representatives,
                    ...extraTransactions,
                  ])
                    _testTransactionRow(
                      transaction,
                      compact: compact,
                      overrides:
                          overrides[transaction['id']! as String] ?? const {},
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _testTransactionRow(
  Map<String, Object?> transaction, {
  required bool compact,
  required Map<String, String> overrides,
}) => Builder(
  builder: (context) {
    String field(String name) =>
        overrides[name] ?? transaction[name]! as String;
    final id = field('id');
    final identity = field('renderedIdentity');
    final amount = field('amount').replaceFirst(RegExp(r'^[+-]'), '');
    final currency = field('currency');
    final income = field('direction') == TransactionDirection.income.name;
    if (compact) {
      return ButlerlyTransactionListItem(
        title: identity,
        amount: localizedTransactionAmount(context, amount),
        currency: currency,
        categoryLabel: 'Synthetic',
        isIncome: income,
        onTap: () {},
      );
    }
    final formatted = NumberFormat.simpleCurrency(
      name: currency,
      locale: Localizations.localeOf(context).toLanguageTag(),
    ).format(num.parse(amount));
    return Container(
      key: ValueKey('desktop-transaction-row-$id'),
      child: Row(
        children: [Text(identity), Text('${income ? '+' : '−'}$formatted')],
      ),
    );
  },
);
