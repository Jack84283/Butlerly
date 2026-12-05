import 'dart:ui' as ui;

import 'package:butlerly/app/butlerly_app.dart';
import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/features/foundation/presentation/home_page.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/v1_integration_harness.dart';
import 'support/visual_verification_fixture.dart';
import 'support/visual_verification_scenarios.dart';

const _commitSha = String.fromEnvironment(
  'BUTLERLY_COMMIT_SHA',
  defaultValue: 'unknown',
);
const _captureTarget = String.fromEnvironment(
  'BUTLERLY_CAPTURE_TARGET',
  defaultValue: 'unknown',
);
const _scenarioSelection = String.fromEnvironment(
  'BUTLERLY_VISUAL_SCENARIOS',
  defaultValue: 'all',
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late V1IntegrationHarness harness;

  setUpAll(() async {
    if (_commitSha == 'unknown' || _captureTarget == 'unknown') {
      throw StateError(
        'Use tool/capture_visuals.sh so capture metadata includes the current '
        'commit SHA and Flutter device target.',
      );
    }
    harness = await V1IntegrationHarness.create();
    await seedVisualVerificationData(harness);
    HomePage.debugCurrentDate = DateTime.utc(2026, 1, 15, 12);
  });

  tearDownAll(() async {
    HomePage.debugCurrentDate = null;
    appRouter.go('/');
    await harness.dispose();
  });

  testWidgets('captures the deterministic Design V2 scenario matrix', (
    tester,
  ) async {
    final scenarios = selectVisualVerificationScenarios(_scenarioSelection);
    final metadata = <Map<String, Object?>>[];
    binding.reportData ??= <String, dynamic>{};
    final screenshots = <Map<String, Object?>>[];
    binding.reportData!['screenshots'] = screenshots;
    tester.view.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          disableAnimations: true,
          reduceMotion: true,
        );
    addTearDown(
      tester.view.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.view.resetViewPadding);

    for (final scenario in scenarios) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final saved = await harness.finance.saveUserPreference(
        UserPreference(
          locale: scenario.locale,
          formattingLocale: scenario.formattingLocale,
          regionCode: switch (scenario.locale) {
            'es' => 'ES',
            'zh' => 'CN',
            _ => 'US',
          },
          baseCurrency: CurrencyCode('USD'),
          timeZoneId: 'UTC',
          transactionSaveSoundEnabled: false,
          firstUseCompleted: true,
          appearance: scenario.appearance,
          colorTheme: scenario.accent,
          displayName: 'Demo',
        ),
      );
      expect(saved, isA<ApplicationSuccess<UserPreference>>());

      tester.view.physicalSize = scenario.viewport;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewInsets = FakeViewPadding.zero;
      tester.view.viewPadding = FakeViewPadding.zero;
      tester.view.platformDispatcher.textScaleFactorTestValue =
          scenario.textScale;
      appRouter.go(scenario.route);
      final captureKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: captureKey,
          child: const ProviderScope(child: ButlerlyApp()),
        ),
      );
      await _pumpApplicationState(tester);

      expect(
        appRouter.routeInformationProvider.value.uri.toString(),
        scenario.route,
      );
      metadata.add(
        scenario.metadata(
            commitSha: _commitSha,
            platform: defaultTargetPlatform.name,
            captureTarget: _captureTarget,
          )
          ..['animationsDisabled'] = true
          ..['systemInsets'] = 'normalized-zero',
      );
      screenshots.add(<String, Object?>{
        'screenshotName': scenario.id,
        'bytes': await _capturePng(captureKey),
      });
    }
    binding.reportData!['visualVerification'] = <String, Object?>{
      'schemaVersion': 1,
      'captures': metadata,
    };
  });
}

Future<Uint8List> _capturePng(GlobalKey captureKey) async {
  final boundary = captureKey.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary) {
    throw StateError('The visual verification root is not renderable.');
  }
  final image = await boundary.toImage(pixelRatio: 1);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) {
      throw StateError('The visual verification frame could not be encoded.');
    }
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
  }
}

Future<void> _pumpApplicationState(WidgetTester tester) async {
  await tester.pump();
  for (var frame = 0; frame < 30; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
