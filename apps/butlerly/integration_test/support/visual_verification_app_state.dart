import 'package:butlerly/design_system/components/butlerly_compact_section_selector.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/features/analysis/presentation/analysis_page.dart';
import 'package:butlerly/features/analysis/presentation/widgets/analysis_skeleton.dart';
import 'package:butlerly/features/analysis/presentation/widgets/analysis_summary.dart';
import 'package:butlerly/features/foundation/presentation/home_page.dart';
import 'package:butlerly/features/foundation/presentation/review_page.dart';
import 'package:butlerly/features/foundation/presentation/transaction_record_list.dart';
import 'package:butlerly/features/foundation/presentation/transactions_page.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'v1_integration_harness.dart';
import 'visual_verification_fixture.dart';
import 'visual_verification_runtime.dart';
import 'visual_verification_scenarios.dart';

Future<Map<String, Object?>> verifyExpectedFinancialState({
  required V1IntegrationHarness harness,
  required VisualVerificationScenario scenario,
}) => switch (scenario.applicationState) {
  'home-populated-january-2026' => _verifyHomeState(harness, scenario),
  'transactions-populated' => _verifyTransactionsState(harness, scenario),
  'analysis-populated-january-2026' => _verifyAnalysisState(harness, scenario),
  'review-uncategorized' => _verifyReviewState(harness, scenario),
  _ => throw StateError(
    'Scenario ${scenario.id} has unsupported application state '
    '${scenario.applicationState}.',
  ),
};

VisualReadinessObservation observeRenderedScenario({
  required WidgetTester tester,
  required VisualVerificationScenario scenario,
  required Map<String, Object?> verifiedFinancialState,
}) {
  final common = <String, Object?>{
    'loadingStates': find.byType(ButlerlyLoadingState).evaluate().length,
    'progressIndicators': find
        .byType(CircularProgressIndicator)
        .evaluate()
        .length,
    'errorStates': find.byType(ButlerlyErrorState).evaluate().length,
  };
  final commonReady = common.values.every((value) => value == 0);
  final observed = <String, Object?>{...common};

  bool required(Finder finder, String field) {
    final count = finder.evaluate().length;
    observed[field] = count;
    return count > 0;
  }

  final pageReady = switch (scenario.applicationState) {
    'home-populated-january-2026' =>
      required(find.byType(HomePage), 'homePage') &&
          required(
            find.byKey(const ValueKey('home-summary-card')),
            'summaryCard',
          ) &&
          required(
            find.byKey(const ValueKey('home-summary-metric-spending')),
            'spendingMetric',
          ) &&
          required(
            find.byKey(const ValueKey('home-summary-metric-transactions')),
            'transactionMetric',
          ) &&
          required(
            find.byKey(const ValueKey('home-summary-metric-income')),
            'incomeMetric',
          ) &&
          required(
            find.byKey(const ValueKey('home-summary-metric-net-position')),
            'netMetric',
          ) &&
          required(
            find.text('Synthetic review purchase'),
            'syntheticRecentTransaction',
          ),
    'transactions-populated' =>
      required(find.byType(TransactionsPage), 'transactionsPage') &&
          required(
            find.byKey(const ValueKey('transactions-active-filter-summary')),
            'dateRangeSummary',
          ) &&
          required(
            find.byKey(const ValueKey('transaction-month-2026-01')),
            'januarySection',
          ) &&
          required(
            find.text('Synthetic review purchase'),
            'syntheticTransaction',
          ),
    'analysis-populated-january-2026' =>
      required(find.byType(AnalysisPage), 'analysisPage') &&
          required(find.byType(AnalysisSummary), 'analysisSummary') &&
          required(
            find.byKey(const ValueKey('analysis-period-pinned-header')),
            'periodHeader',
          ) &&
          !required(find.byType(AnalysisSkeleton), 'analysisSkeleton'),
    'review-uncategorized' =>
      required(find.byType(ReviewPage), 'reviewPage') &&
          required(
            find.byType(ButlerlyCompactSectionSelector),
            'reviewSectionSelector',
          ) &&
          required(
            find.text('Synthetic review purchase'),
            'uncategorizedPurchase',
          ) &&
          required(
            find.byType(TransactionRecordList).evaluate().isNotEmpty
                ? find.byType(TransactionRecordList)
                : find.byKey(
                    const ValueKey(
                      'desktop-transaction-row-visual.transaction.uncategorized',
                    ),
                  ),
            'reviewActionSurface',
          ),
    _ => false,
  };

  if (!commonReady || !pageReady) {
    return VisualReadinessObservation.pending(observed.toString());
  }
  return VisualReadinessObservation.ready(
    summary: 'verified ${scenario.applicationState}',
    verifiedState: <String, Object?>{
      ...verifiedFinancialState,
      'renderedState': observed,
      'status': 'ready',
    },
  );
}

Future<Map<String, Object?>> _verifyHomeState(
  V1IntegrationHarness harness,
  VisualVerificationScenario scenario,
) async {
  final result = await harness.finance.loadHomeOverview(
    instant: DateTime.utc(2026, 1, 15, 12),
    forceAnalysisRefresh: true,
  );
  final overview = _requireSuccess(result, scenario, 'Home overview');
  _require(
    overview.status == HomeOverviewStatus.available,
    scenario,
    'Home overview status available',
    overview.status.name,
  );
  _verifyPeriod(
    overview.context?.period,
    scenario,
    expectedEnd: visualVerificationCurrentPeriodEnd,
  );
  _verifyOverview(
    overview.analysis,
    scenario,
    expectedTransactionCount: visualVerificationExpectedCurrentTransactionCount,
  );
  _require(
    overview.uncategorizedTransactionCount == 1,
    scenario,
    'one uncategorized transaction',
    overview.uncategorizedTransactionCount,
  );
  _require(
    overview.recentTransactions.any(
      (transaction) =>
          transaction.id == visualVerificationUncategorizedTransactionId,
    ),
    scenario,
    'synthetic review purchase in recent transactions',
    overview.recentTransactions.map((transaction) => transaction.id).toList(),
  );
  return <String, Object?>{
    'state': scenario.applicationState,
    'periodStart': overview.context!.period.startDate,
    'periodEnd': overview.context!.period.endDate,
    ..._overviewValues(overview.analysis!),
    'uncategorizedCount': overview.uncategorizedTransactionCount,
    'recentTransactionIds': overview.recentTransactions
        .map((transaction) => transaction.id)
        .toList(growable: false),
  };
}

Future<Map<String, Object?>> _verifyTransactionsState(
  V1IntegrationHarness harness,
  VisualVerificationScenario scenario,
) async {
  final result = await harness.finance.listTransactions(
    ListTransactionsQuery(
      from: DateTime.utc(2026, 1, 1),
      to: DateTime.utc(2026, 1, 31),
      timeZoneId: 'UTC',
      status: TransactionStatus.active,
    ),
  );
  final transactions = _requireSuccess(result, scenario, 'Transactions list');
  final ids = transactions.map((transaction) => transaction.id).toSet();
  _require(
    setEquals(ids, visualVerificationTransactionIds),
    scenario,
    'exact January 2026 synthetic transaction set',
    ids.toList()..sort(),
  );
  _require(
    transactions.every(
      (transaction) =>
          transaction.transactionDate != null &&
          transaction.transactionDate!.compareTo(
                visualVerificationPeriodStart,
              ) >=
              0 &&
          transaction.transactionDate!.compareTo(visualVerificationPeriodEnd) <=
              0,
    ),
    scenario,
    'transactions within the requested January 2026 range',
    transactions
        .map((transaction) => transaction.transactionDate)
        .toList(growable: false),
  );
  return <String, Object?>{
    'state': scenario.applicationState,
    'dateRangeStart': visualVerificationPeriodStart,
    'dateRangeEnd': visualVerificationPeriodEnd,
    'transactionCount': transactions.length,
    'transactionIds': ids.toList()..sort(),
  };
}

Future<Map<String, Object?>> _verifyAnalysisState(
  V1IntegrationHarness harness,
  VisualVerificationScenario scenario,
) async {
  final calculate = harness.finance.calculateAnalysisOverview;
  _require(
    calculate != null,
    scenario,
    'installed analysis calculation service',
    'unavailable',
  );
  final contextResult = await calculate!.contextFor(
    'selected_month',
    customPeriod: AnalysisPeriod(
      startDate: visualVerificationPeriodStart,
      endDate: visualVerificationPeriodStart,
      timeZoneId: 'UTC',
    ),
  );
  final context = _requireSuccess(
    contextResult,
    scenario,
    'January 2026 analysis context',
  );
  _verifyPeriod(context.period, scenario);
  final result = await calculate(context, forceRefresh: true);
  final results = _requireSuccess(result, scenario, 'Analysis calculation');
  _require(
    results.isNotEmpty,
    scenario,
    'non-empty analysis results',
    results.length,
  );
  final overview = AnalysisOverview.fromResults(results);
  _verifyOverview(overview, scenario);
  return <String, Object?>{
    'state': scenario.applicationState,
    'periodStart': context.period.startDate,
    'periodEnd': context.period.endDate,
    'calculationResultCount': results.length,
    ..._overviewValues(overview),
  };
}

Future<Map<String, Object?>> _verifyReviewState(
  V1IntegrationHarness harness,
  VisualVerificationScenario scenario,
) async {
  final result = await harness.finance.listTransactions(
    const ListTransactionsQuery(
      uncategorized: true,
      status: TransactionStatus.active,
    ),
  );
  final transactions = _requireSuccess(
    result,
    scenario,
    'Uncategorized review list',
  );
  final ids = transactions.map((transaction) => transaction.id).toList();
  _require(
    ids.length == 1 &&
        ids.single == visualVerificationUncategorizedTransactionId,
    scenario,
    'only the synthetic uncategorized purchase',
    ids,
  );
  return <String, Object?>{
    'state': scenario.applicationState,
    'reviewView': 'uncategorized',
    'reviewScope': 'all-eligible',
    'transactionIds': ids,
    'expectedAction': 'open-uncategorized-transaction',
  };
}

T _requireSuccess<T>(
  ApplicationResult<T> result,
  VisualVerificationScenario scenario,
  String operation,
) {
  if (result case ApplicationSuccess<T>(:final value)) return value;
  throw StateError(
    'Scenario ${scenario.id} expected $operation to succeed; observed '
    '${result.runtimeType}.',
  );
}

void _verifyPeriod(
  AnalysisPeriod? period,
  VisualVerificationScenario scenario, {
  String expectedEnd = visualVerificationPeriodEnd,
}) {
  _require(
    period?.startDate == visualVerificationPeriodStart &&
        period?.endDate == expectedEnd,
    scenario,
    'January 2026 financial period ending $expectedEnd',
    period == null ? 'null' : '${period.startDate} – ${period.endDate}',
  );
}

void _verifyOverview(
  AnalysisOverview? overview,
  VisualVerificationScenario scenario, {
  String expectedTransactionCount = visualVerificationExpectedTransactionCount,
}) {
  _require(overview != null, scenario, 'available analysis overview', 'null');
  _requireMetric(
    overview!.spending,
    visualVerificationExpectedSpending,
    'spending',
    scenario,
  );
  _requireMetric(
    overview.income,
    visualVerificationExpectedIncome,
    'income',
    scenario,
  );
  _requireMetric(
    overview.net,
    visualVerificationExpectedNet,
    'net cash flow',
    scenario,
  );
  _requireMetric(
    overview.transactionCount,
    expectedTransactionCount,
    'transaction count',
    scenario,
  );
}

void _requireMetric(
  AnalysisMetric? metric,
  String expected,
  String label,
  VisualVerificationScenario scenario,
) {
  final expectedValue = DecimalValue.parse(expected);
  _require(
    metric?.value.compareTo(expectedValue) == 0,
    scenario,
    '$label value $expected',
    metric?.value.toString() ?? 'null',
  );
  _require(
    metric?.availability == AnalysisDataAvailability.sufficient,
    scenario,
    '$label availability sufficient',
    metric?.availability.name ?? 'null',
  );
}

Map<String, Object?> _overviewValues(AnalysisOverview overview) =>
    <String, Object?>{
      'spending': overview.spending!.value.toString(),
      'income': overview.income!.value.toString(),
      'netCashFlow': overview.net!.value.toString(),
      'eligibleTransactionCount': overview.transactionCount!.value.toString(),
    };

void _require(
  bool condition,
  VisualVerificationScenario scenario,
  String expected,
  Object? observed,
) {
  if (condition) return;
  throw StateError(
    'Scenario ${scenario.id} expected $expected; observed $observed.',
  );
}
