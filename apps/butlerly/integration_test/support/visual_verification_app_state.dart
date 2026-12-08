import 'package:butlerly/design_system/components/butlerly_compact_section_selector.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/features/analysis/presentation/analysis_page.dart';
import 'package:butlerly/features/analysis/presentation/widgets/analysis_activity.dart';
import 'package:butlerly/features/analysis/presentation/widgets/analysis_skeleton.dart';
import 'package:butlerly/features/analysis/presentation/widgets/analysis_summary.dart';
import 'package:butlerly/features/foundation/presentation/home_page.dart';
import 'package:butlerly/features/foundation/presentation/review_page.dart';
import 'package:butlerly/features/foundation/presentation/transaction_record_list.dart';
import 'package:butlerly/features/foundation/presentation/transactions_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/finance_formatters.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'v1_integration_harness.dart';
import 'visual_verification_fixture.dart';
import 'visual_verification_runtime.dart';
import 'visual_verification_scenarios.dart';

Future<Map<String, Object?>> verifyExpectedFinancialState({
  required V1IntegrationHarness harness,
  required VisualVerificationScenario scenario,
}) {
  if (scenario.applicationState.startsWith('feedback-')) {
    return scenario.layout == 'wide'
        ? _verifyTransactionsState(harness, scenario)
        : _verifyHomeState(harness, scenario);
  }
  return switch (scenario.applicationState) {
    'home-populated-january-2026' => _verifyHomeState(harness, scenario),
    'transactions-populated' => _verifyTransactionsState(harness, scenario),
    'analysis-populated-january-2026' => _verifyAnalysisState(
      harness,
      scenario,
    ),
    'review-uncategorized' => _verifyReviewState(harness, scenario),
    _ => throw StateError(
      'Scenario ${scenario.id} has unsupported application state '
      '${scenario.applicationState}.',
    ),
  };
}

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
    final state when state.startsWith('feedback-') =>
      scenario.layout == 'wide'
          ? required(find.byType(TransactionsPage), 'transactionsPage') &&
                required(
                  find.byKey(
                    const ValueKey('transactions-active-filter-summary'),
                  ),
                  'dateRangeSummary',
                ) &&
                required(
                  find.text('Synthetic review purchase'),
                  'syntheticTransaction',
                )
          : required(find.byType(HomePage), 'homePage') &&
                required(
                  find.byKey(const ValueKey('home-summary-card')),
                  'summaryCard',
                ) &&
                required(
                  find.text('Synthetic review purchase'),
                  'syntheticRecentTransaction',
                ),
    _ => false,
  };

  if (!commonReady || !pageReady) {
    return VisualReadinessObservation.pending(observed.toString());
  }
  final financial = observeRenderedFinancialState(
    tester: tester,
    scenario: scenario,
    verifiedFinancialState: verifiedFinancialState,
  );
  if (!financial.ready) {
    return VisualReadinessObservation.pending(
      '${observed.toString()}; ${financial.summary}',
    );
  }
  return VisualReadinessObservation.ready(
    summary: 'verified ${scenario.applicationState}',
    verifiedState: <String, Object?>{
      'state': scenario.applicationState,
      'renderedStructure': observed,
      'renderedFinancialState': financial.verifiedState,
      'status': 'ready',
    },
  );
}

/// Reads the observable financial output of the mounted production widgets.
///
/// Kept separate from structural readiness so focused widget tests can prove
/// that a present metric widget with stale or unavailable text is not ready.
@visibleForTesting
VisualReadinessObservation observeRenderedFinancialState({
  required WidgetTester tester,
  required VisualVerificationScenario scenario,
  required Map<String, Object?> verifiedFinancialState,
}) {
  final verifier = _RenderedFinancialVerifier(scenario.id);
  switch (scenario.applicationState) {
    case 'home-populated-january-2026':
      _observeHomeFinancialState(tester, verifiedFinancialState, verifier);
    case 'transactions-populated':
      _observeTransactionsFinancialState(
        tester,
        verifiedFinancialState,
        verifier,
      );
    case 'analysis-populated-january-2026':
      _observeAnalysisFinancialState(tester, verifiedFinancialState, verifier);
    case 'review-uncategorized':
      _observeReviewFinancialState(tester, verifiedFinancialState, verifier);
    case final state when state.startsWith('feedback-'):
      if (scenario.layout == 'wide') {
        _observeTransactionsFinancialState(
          tester,
          verifiedFinancialState,
          verifier,
        );
      } else {
        _observeHomeFinancialState(tester, verifiedFinancialState, verifier);
      }
    default:
      verifier.mismatch(
        'application state',
        scenario.applicationState,
        'unsupported',
      );
  }
  return verifier.observation(scenario.applicationState);
}

void _observeHomeFinancialState(
  WidgetTester tester,
  Map<String, Object?> serviceState,
  _RenderedFinancialVerifier verifier,
) {
  const cardKey = ValueKey('home-summary-card');
  final card = find.byKey(cardKey);
  final context = _contextFor(card);
  if (context == null) {
    verifier.mismatch('monthly summary', 'rendered card', 'missing');
    return;
  }

  final currency = _serviceString(serviceState, 'currency');
  final fields = <(String, Key, String, bool)>[
    (
      'spending',
      const ValueKey('home-summary-metric-spending'),
      _serviceString(serviceState, 'spending'),
      false,
    ),
    (
      'income',
      const ValueKey('home-summary-metric-income'),
      _serviceString(serviceState, 'income'),
      false,
    ),
    (
      'net cash flow',
      const ValueKey('home-summary-metric-net-position'),
      _serviceString(serviceState, 'netCashFlow'),
      false,
    ),
    (
      'transaction count',
      const ValueKey('home-summary-metric-transactions'),
      _serviceString(serviceState, 'eligibleTransactionCount'),
      true,
    ),
  ];
  for (final (field, key, canonical, isCount) in fields) {
    final expected = isCount
        ? localizedCount(context, canonical)
        : localizedCompactMoney(context, canonical, currency);
    verifier.exactText(field, expected, _renderedText(tester, find.byKey(key)));
  }

  final expectedPeriod = localizedPeriodRange(
    context,
    startDate: _serviceString(serviceState, 'periodStart'),
    endDate: _serviceString(serviceState, 'periodEnd'),
  );
  verifier.containingText(
    'financial period',
    expectedPeriod,
    _renderedText(tester, card),
  );
  verifier.exactText(
    'recent transaction identity',
    'Synthetic review purchase',
    _renderedText(
      tester,
      find.byType(HomePage).evaluate().isEmpty
          ? find.byKey(const ValueKey('rendered-financial-test-scope'))
          : find.byType(HomePage),
    ),
  );
}

void _observeAnalysisFinancialState(
  WidgetTester tester,
  Map<String, Object?> serviceState,
  _RenderedFinancialVerifier verifier,
) {
  final summary = find.byType(AnalysisSummary);
  final context = _contextFor(summary);
  if (context == null) {
    verifier.mismatch('analysis summary', 'rendered summary', 'missing');
    return;
  }
  final currency = _serviceString(serviceState, 'currency');
  String expectedAmount(String key) =>
      '${localizedDecimal(context, _serviceString(serviceState, key))} '
      '$currency';
  final summaryTexts = _renderedText(tester, summary);
  _verifyAdjacentMetric(
    verifier: verifier,
    field: 'spending',
    label: context.l10n.text('totalSpending'),
    expected: expectedAmount('spending'),
    values: summaryTexts,
    valueBeforeLabel: true,
  );
  _verifySemanticMetric(
    tester: tester,
    summary: summary,
    verifier: verifier,
    field: 'income',
    label: context.l10n.text('income'),
    expected: expectedAmount('income'),
  );
  _verifySemanticMetric(
    tester: tester,
    summary: summary,
    verifier: verifier,
    field: 'net cash flow',
    label: context.l10n.text('netCashFlow'),
    expected: expectedAmount('netCashFlow'),
  );

  final periodHeader = find.byKey(
    const ValueKey('analysis-period-pinned-header'),
  );
  final expectedPeriod = localizedPeriodRange(
    context,
    startDate: _serviceString(serviceState, 'periodStart'),
    endDate: _serviceString(serviceState, 'periodEnd'),
  );
  verifier.containingText(
    'financial period',
    expectedPeriod,
    _renderedText(tester, periodHeader),
  );

  final expectedCount = int.parse(
    _serviceString(serviceState, 'eligibleTransactionCount'),
  );
  final activitySummary = find.byType(AnalysisActivitySummary);
  if (activitySummary.evaluate().isNotEmpty) {
    final observedCount = _localizedMetricCount(
      context,
      _renderedText(tester, activitySummary),
      context.l10n.text('transactions'),
    );
    verifier.same('transaction count', expectedCount, observedCount);
  } else {
    final labels = _semanticLabels(
      tester,
      find.byKey(
        const ValueKey('analysis-financial-calendar-card'),
        skipOffstage: false,
      ),
      skipOffstage: false,
    );
    final observedCount = labels
        .map(_calendarTransactionCount)
        .whereType<int>()
        .fold<int>(0, (total, value) => total + value);
    verifier.same('transaction count', expectedCount, observedCount);
  }
  verifier.record('availability', 'available');
}

void _observeTransactionsFinancialState(
  WidgetTester tester,
  Map<String, Object?> serviceState,
  _RenderedFinancialVerifier verifier,
) {
  final summary = find.byKey(
    const ValueKey('transactions-active-filter-summary'),
  );
  final context = _contextFor(summary);
  if (context == null) {
    verifier.mismatch('transaction date range', 'rendered range', 'missing');
    return;
  }
  final start = _serviceString(serviceState, 'dateRangeStart');
  final end = _serviceString(serviceState, 'dateRangeEnd');
  final rangeTexts = _renderedText(tester, summary);
  verifier.containingText('date range start', start, rangeTexts);
  verifier.containingText('date range end', end, rangeTexts);

  final representatives = _serviceMaps(
    serviceState,
    'representativeTransactions',
  );
  final january = find.byKey(const ValueKey('transaction-month-2026-01'));
  for (final transaction in representatives) {
    final id = _serviceString(transaction, 'id');
    final row = find.byKey(ValueKey('desktop-transaction-row-$id'));
    final identity = _serviceString(transaction, 'renderedIdentity');
    final compactRow = _compactTransactionScope(january, identity);
    final scope = row.evaluate().isNotEmpty ? row : compactRow;
    final scopeCount = scope.evaluate().length;
    if (scopeCount != 1) {
      verifier.mismatch(
        'transaction $id identity',
        identity,
        scopeCount == 0
            ? 'missing transaction row'
            : 'ambiguous transaction rows ($scopeCount)',
      );
      continue;
    }
    final scopeTexts = _renderedText(tester, scope);
    verifier.exactText('transaction $id identity', identity, scopeTexts);
    final matchedAmount = verifier.oneOfExactText(
      'transaction $id amount',
      _transactionAmountCandidates(context, transaction),
      scopeTexts,
    );
    if (matchedAmount != null) {
      verifier.record(
        'transaction $id currency',
        _serviceString(transaction, 'currency'),
      );
      verifier.record(
        'transaction $id direction',
        _serviceString(transaction, 'direction'),
      );
    }
  }
  verifier.record('requestedPeriod', '$start – $end');
}

void _observeReviewFinancialState(
  WidgetTester tester,
  Map<String, Object?> serviceState,
  _RenderedFinancialVerifier verifier,
) {
  final transaction = _serviceMap(serviceState, 'representativeTransaction');
  final id = _serviceString(transaction, 'id');
  final desktopRow = find.byKey(ValueKey('desktop-transaction-row-$id'));
  final scope = desktopRow.evaluate().isEmpty
      ? find.byType(TransactionRecordList)
      : desktopRow;
  final context = _contextFor(scope);
  if (context == null) {
    verifier.mismatch('review transaction', id, 'missing');
    return;
  }
  final texts = _renderedText(tester, scope);
  verifier.exactText(
    'review transaction identity',
    _serviceString(transaction, 'renderedIdentity'),
    texts,
  );
  verifier.oneOfExactText(
    'review transaction amount',
    _transactionAmountCandidates(context, transaction),
    texts,
  );

  final selected = find.byKey(const ValueKey('compact-section-semantics-0'));
  final semantics = selected.evaluate().isEmpty
      ? null
      : tester.widget<Semantics>(selected);
  verifier.same(
    'selected review scope',
    _serviceString(serviceState, 'reviewView'),
    semantics?.properties.selected == true ? 'uncategorized' : 'not-selected',
  );
  verifier.same(
    'review action',
    _serviceString(serviceState, 'expectedAction'),
    scope.evaluate().isNotEmpty ? 'open-uncategorized-transaction' : 'missing',
  );
}

List<String> _transactionAmountCandidates(
  BuildContext context,
  Map<String, Object?> transaction,
) {
  final amount = _serviceString(
    transaction,
    'amount',
  ).replaceFirst(RegExp(r'^[+-]'), '');
  final currency = _serviceString(transaction, 'currency');
  final direction = _serviceString(transaction, 'direction');
  final income = direction == TransactionDirection.income.name;
  final localized = localizedTransactionAmount(context, amount);
  final compactMoney = localizedCompactMoney(context, amount, currency);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final desktop = NumberFormat.simpleCurrency(
    name: currency,
    locale: locale,
  ).format(num.parse(amount));
  return <String>[
    '${income ? '+' : '-'}$localized $currency',
    '${income ? '+' : '−'}$localized $currency',
    '${income ? '+' : '-'}$compactMoney',
    '${income ? '+' : '−'}$compactMoney',
    '${income ? '+' : '−'}$desktop',
  ];
}

void _verifyAdjacentMetric({
  required _RenderedFinancialVerifier verifier,
  required String field,
  required String label,
  required String expected,
  required List<String> values,
  required bool valueBeforeLabel,
}) {
  final labelIndexes = <int>[
    for (var index = 0; index < values.length; index++)
      if (values[index] == label) index,
  ];
  if (labelIndexes.length != 1) {
    verifier.mismatch(field, expected, values);
    return;
  }
  final valueIndex = labelIndexes.single + (valueBeforeLabel ? -1 : 1);
  final observed = valueIndex >= 0 && valueIndex < values.length
      ? values[valueIndex]
      : null;
  verifier.same(field, expected, observed);
}

void _verifySemanticMetric({
  required WidgetTester tester,
  required Finder summary,
  required _RenderedFinancialVerifier verifier,
  required String field,
  required String label,
  required String expected,
}) {
  final scopes = find.descendant(
    of: summary,
    matching: find.byWidgetPredicate((widget) {
      if (widget is! Semantics) return false;
      final semanticsLabel = widget.properties.label;
      return semanticsLabel != null && semanticsLabel.startsWith('$label, ');
    }),
  );
  final count = scopes.evaluate().length;
  if (count != 1) {
    verifier.mismatch(
      field,
      expected,
      count == 0
          ? 'missing $label metric'
          : 'ambiguous $label metrics ($count)',
    );
    return;
  }
  _verifyAdjacentMetric(
    verifier: verifier,
    field: field,
    label: label,
    expected: expected,
    values: _renderedText(tester, scopes),
    valueBeforeLabel: false,
  );
}

Finder _compactTransactionScope(Finder month, String identity) =>
    find.descendant(
      of: month,
      matching: find.byWidgetPredicate((widget) {
        if (widget is! Semantics) return false;
        final label = widget.properties.label;
        return label != null &&
            (label == identity || label.startsWith('$identity, '));
      }, skipOffstage: false),
      skipOffstage: false,
    );

int? _localizedMetricCount(
  BuildContext context,
  List<String> values,
  String metricLabel,
) {
  final suffix = ' $metricLabel';
  final candidates = values
      .where((value) => value.endsWith(suffix))
      .map((value) => value.substring(0, value.length - suffix.length).trim())
      .toList(growable: false);
  if (candidates.length != 1 || candidates.single.isEmpty) return null;
  final canonical = parseLocalizedDecimal(
    candidates.single,
    locale: Localizations.localeOf(context).toLanguageTag(),
  );
  return canonical == null ? null : int.tryParse(canonical);
}

BuildContext? _contextFor(Finder finder) {
  final elements = finder.evaluate();
  return elements.isEmpty ? null : elements.first;
}

List<String> _renderedText(WidgetTester tester, Finder scope) {
  if (scope.evaluate().isEmpty) return const <String>[];
  return tester
      .widgetList<Text>(find.descendant(of: scope, matching: find.byType(Text)))
      .map((text) => text.data ?? text.textSpan?.toPlainText())
      .whereType<String>()
      .toList(growable: false);
}

List<String> _semanticLabels(
  WidgetTester tester,
  Finder scope, {
  bool skipOffstage = true,
}) {
  if (scope.evaluate().isEmpty) return const <String>[];
  return tester
      .widgetList<Semantics>(
        find.descendant(
          of: scope,
          matching: find.byType(Semantics, skipOffstage: skipOffstage),
          skipOffstage: skipOffstage,
        ),
      )
      .map((semantics) => semantics.properties.label)
      .whereType<String>()
      .toList(growable: false);
}

int? _calendarTransactionCount(String label) {
  final match = RegExp(r'^2026-01-\d{2}, (\d+) ').firstMatch(label);
  return match == null ? null : int.tryParse(match.group(1)!);
}

String _serviceString(Map<String, Object?> state, String field) {
  final value = state[field];
  if (value is String && value.isNotEmpty) return value;
  throw StateError('Verified financial service state has invalid $field.');
}

Map<String, Object?> _serviceMap(Map<String, Object?> state, String field) {
  final value = state[field];
  if (value is! Map<Object?, Object?>) {
    throw StateError('Verified financial service state has invalid $field.');
  }
  return value.map((key, value) => MapEntry(key.toString(), value));
}

List<Map<String, Object?>> _serviceMaps(
  Map<String, Object?> state,
  String field,
) {
  final value = state[field];
  if (value is! List<Object?>) {
    throw StateError('Verified financial service state has invalid $field.');
  }
  return value
      .map((item) {
        if (item is! Map<Object?, Object?>) {
          throw StateError(
            'Verified financial service state has invalid $field entry.',
          );
        }
        return item.map((key, value) => MapEntry(key.toString(), value));
      })
      .toList(growable: false);
}

final class _RenderedFinancialVerifier {
  _RenderedFinancialVerifier(this.scenarioId);

  final String scenarioId;
  final Map<String, Object?> _observed = <String, Object?>{};
  String? _failure;

  void exactText(String field, String expected, List<String> values) {
    final match = values.where((value) => value == expected).firstOrNull;
    if (match == null) {
      mismatch(field, expected, values);
    } else {
      record(field, match);
    }
  }

  String? oneOfExactText(
    String field,
    List<String> expected,
    List<String> values,
  ) {
    final match = values.where(expected.contains).firstOrNull;
    if (match == null) {
      mismatch(field, expected, values);
    } else {
      record(field, match);
    }
    return match;
  }

  void containingText(String field, String expected, List<String> values) {
    final match = values.where((value) => value.contains(expected)).firstOrNull;
    if (match == null) {
      mismatch(field, expected, values);
    } else {
      record(field, match);
    }
  }

  void same(String field, Object? expected, Object? observed) {
    if (expected != observed) {
      mismatch(field, expected, observed);
    } else {
      record(field, observed);
    }
  }

  void mismatch(String field, Object? expected, Object? observed) {
    _observed[field] = observed;
    _failure ??=
        'Scenario $scenarioId rendered $field mismatch: expected $expected; '
        'observed $observed.';
  }

  void record(String field, Object? observed) {
    _observed[field] = observed;
  }

  VisualReadinessObservation observation(String state) => _failure == null
      ? VisualReadinessObservation.ready(
          summary: 'verified rendered financial state for $state',
          verifiedState: Map<String, Object?>.unmodifiable(<String, Object?>{
            'state': state,
            ..._observed,
            'status': 'ready',
          }),
        )
      : VisualReadinessObservation.pending(_failure!);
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
    'currency': _overviewCurrency(overview.analysis!),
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
    'representativeTransactions': [
      _transactionRenderContract(
        transactions.firstWhere(
          (transaction) =>
              transaction.id == visualVerificationUncategorizedTransactionId,
        ),
        renderedIdentity: 'Synthetic review purchase',
      ),
      _transactionRenderContract(
        transactions.firstWhere(
          (transaction) => transaction.id == 'visual.transaction.payroll',
        ),
        renderedIdentity: 'Synthetic Employer',
      ),
    ],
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
    'currency': _overviewCurrency(overview),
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
    'representativeTransaction': _transactionRenderContract(
      transactions.single,
      renderedIdentity: 'Synthetic review purchase',
    ),
  };
}

Map<String, Object?> _transactionRenderContract(
  TransactionDto transaction, {
  required String renderedIdentity,
}) => <String, Object?>{
  'id': transaction.id,
  'renderedIdentity': renderedIdentity,
  'amount': transaction.amount,
  'currency': transaction.currency,
  'direction': transaction.direction,
  'transactionDate': transaction.transactionDate,
};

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

String _overviewCurrency(AnalysisOverview overview) =>
    overview.spending?.currency?.value ??
    overview.income?.currency?.value ??
    overview.net?.currency?.value ??
    (throw StateError('Verified analysis overview has no currency.'));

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
