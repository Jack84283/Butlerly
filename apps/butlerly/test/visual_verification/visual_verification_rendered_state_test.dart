import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/finance_formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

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
