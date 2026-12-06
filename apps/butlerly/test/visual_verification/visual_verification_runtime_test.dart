import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/support/visual_verification_runtime.dart';
import '../../integration_test/support/visual_verification_scenarios.dart';

void main() {
  test(
    'bounded readiness returns verified state after observable success',
    () async {
      var probes = 0;
      var pumps = 0;
      final state = await waitForVisualReadiness(
        scenarioId: 'ready-scenario',
        expectedState: 'populated',
        timeout: const Duration(milliseconds: 30),
        interval: const Duration(milliseconds: 10),
        probe: () {
          probes++;
          return probes < 3
              ? const VisualReadinessObservation.pending('still loading')
              : const VisualReadinessObservation.ready(
                  summary: 'populated',
                  verifiedState: {'status': 'ready', 'records': 6},
                );
        },
        pump: (_) async => pumps++,
      );
      expect(state, containsPair('records', 6));
      expect(probes, 3);
      expect(pumps, 2);
    },
  );

  test(
    'bounded readiness failure identifies scenario and observation',
    () async {
      await expectLater(
        waitForVisualReadiness(
          scenarioId: 'slow-scenario',
          expectedState: 'populated transactions',
          timeout: const Duration(milliseconds: 20),
          interval: const Duration(milliseconds: 10),
          probe: () => const VisualReadinessObservation.pending('empty list'),
          pump: (_) async {},
        ),
        throwsA(
          isA<StateError>()
              .having(
                (error) => error.message,
                'message',
                contains('slow-scenario'),
              )
              .having(
                (error) => error.message,
                'message',
                contains('empty list'),
              ),
        ),
      );
    },
  );

  test('runtime verification accepts matching promoted tablet landscape', () {
    final scenario = visualVerificationScenarios.firstWhere(
      (value) => value.id == 'promoted-834x600-navy-red-review-en',
    );
    final verified = verifyVisualRuntimeConfiguration(
      scenario: scenario,
      snapshot: _matchingSnapshot(scenario, layoutMode: 'wide', promoted: true),
    );
    expect(verified, containsPair('tabletLandscapePromoted', true));
    expect(verified, containsPair('layoutMode', 'wide'));
  });

  test('runtime verification rejects configuration mismatches', () {
    final scenario = visualVerificationScenarios.first;
    expect(
      () => verifyVisualRuntimeConfiguration(
        scenario: scenario,
        snapshot: const VisualRuntimeSnapshot(
          logicalWidth: 390,
          logicalHeight: 700,
          devicePixelRatio: 1,
          capturePixelRatio: 1,
          layoutMode: 'wide',
          tabletLandscapePromoted: true,
          appearance: 'dark',
          accent: 'green',
          themeBrightness: 'dark',
          locale: 'es',
          formattingLocale: 'es-ES',
          textScale: 2,
          animationsDisabled: false,
          systemInsetsNormalized: false,
          route: '/wrong',
        ),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          allOf(contains('runtime configuration mismatch'), contains('locale')),
        ),
      ),
    );
  });
}

VisualRuntimeSnapshot _matchingSnapshot(
  VisualVerificationScenario scenario, {
  required String layoutMode,
  bool promoted = false,
}) => VisualRuntimeSnapshot(
  logicalWidth: scenario.viewport.width,
  logicalHeight: scenario.viewport.height,
  devicePixelRatio: 1,
  capturePixelRatio: 1,
  layoutMode: layoutMode,
  tabletLandscapePromoted: promoted,
  appearance: scenario.appearance,
  accent: scenario.accent,
  themeBrightness: scenario.appearance == 'light' ? 'light' : 'dark',
  locale: scenario.locale,
  formattingLocale: scenario.formattingLocale,
  textScale: scenario.textScale,
  animationsDisabled: true,
  systemInsetsNormalized: true,
  route: scenario.route,
);
