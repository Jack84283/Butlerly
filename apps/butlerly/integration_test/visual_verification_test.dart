import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:butlerly/app/butlerly_app.dart';
import 'package:butlerly/app/locale/locale_provider.dart';
import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/app/shell/shared/primary_bottom_navigation.dart';
import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/analysis/presentation/analysis_page.dart';
import 'package:butlerly/features/foundation/presentation/home_page.dart';
import 'package:butlerly/features/foundation/presentation/review_page.dart';
import 'package:butlerly/features/foundation/presentation/transactions_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/v1_integration_harness.dart';
import 'support/visual_verification_app_state.dart';
import 'support/visual_verification_fixture.dart';
import 'support/visual_verification_runtime.dart';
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
const _flutterVersion = String.fromEnvironment(
  'BUTLERLY_FLUTTER_VERSION',
  defaultValue: 'unknown',
);
const _dartVersion = String.fromEnvironment(
  'BUTLERLY_DART_VERSION',
  defaultValue: 'unknown',
);
const _sourceStatus = String.fromEnvironment(
  'BUTLERLY_SOURCE_STATUS',
  defaultValue: 'unknown',
);
const _capturePixelRatio = 1.0;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late V1IntegrationHarness harness;

  setUpAll(() async {
    if ([
      _commitSha,
      _captureTarget,
      _flutterVersion,
      _dartVersion,
      _sourceStatus,
    ].contains('unknown')) {
      throw StateError(
        'Use tool/capture_visuals.sh so capture metadata includes source, '
        'toolchain, and target information.',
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
    binding.reportData!['requestedScenarioIds'] = scenarios
        .map((scenario) => scenario.id)
        .toList(growable: false);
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
      await tester.pump();
      final verifiedFinancialState = await verifyExpectedFinancialState(
        harness: harness,
        scenario: scenario,
      );
      final verifiedPageState = await waitForVisualReadiness(
        scenarioId: scenario.id,
        expectedState: scenario.applicationState,
        probe: () => observeRenderedScenario(
          tester: tester,
          scenario: scenario,
          verifiedFinancialState: verifiedFinancialState,
        ),
        pump: tester.pump,
      );
      final feedbackState = _feedbackState(scenario);
      final verifiedFeedbackState = feedbackState == null
          ? null
          : await _showAndVerifyFeedback(
              tester: tester,
              scenario: scenario,
              feedbackState: feedbackState,
            );
      final verifiedApplicationState = <String, Object?>{
        ...verifiedPageState,
        'renderedFeedbackState': ?verifiedFeedbackState,
      };
      final runtime = _readRuntimeConfiguration(tester, scenario);
      final verifiedRuntime = verifyVisualRuntimeConfiguration(
        scenario: scenario,
        snapshot: runtime,
      );
      final png = await _capturePng(captureKey, pixelRatio: _capturePixelRatio);
      screenshots.add(<String, Object?>{
        'screenshotName': scenario.id,
        'bytes': png,
      });
      metadata.add(<String, Object?>{
        'schemaVersion': 2,
        'scenarioId': scenario.id,
        'commitSha': _commitSha,
        'dataSeedVersion': visualVerificationSeedVersion,
        'capturePlatform': Platform.operatingSystem,
        'targetPlatform': defaultTargetPlatform.name,
        'captureTarget': _captureTarget,
        'flutterVersion': _flutterVersion,
        'dartVersion': _dartVersion,
        'sourceStatus': _sourceStatus,
        'requestedConfiguration': scenario.requestedConfiguration(),
        'verifiedRuntimeConfiguration': verifiedRuntime,
        'verifiedFinancialServiceState': verifiedFinancialState,
        'verifiedApplicationState': verifiedApplicationState,
        'applicationCaptureStatus': 'verified',
      });
    }
    binding.reportData!['visualVerification'] = <String, Object?>{
      'schemaVersion': 2,
      'requestedScenarioIds': scenarios
          .map((scenario) => scenario.id)
          .toList(growable: false),
      'captures': metadata,
    };
  });
}

Future<Uint8List> _capturePng(
  GlobalKey captureKey, {
  required double pixelRatio,
}) async {
  final boundary = captureKey.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary) {
    throw StateError('The visual verification root is not renderable.');
  }
  final image = await boundary.toImage(pixelRatio: pixelRatio);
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

VisualRuntimeSnapshot _readRuntimeConfiguration(
  WidgetTester tester,
  VisualVerificationScenario scenario,
) {
  final finder = switch (scenario.applicationState) {
    'home-populated-january-2026' => find.byType(HomePage),
    'transactions-populated' => find.byType(TransactionsPage),
    'analysis-populated-january-2026' => find.byType(AnalysisPage),
    'review-uncategorized' => find.byType(ReviewPage),
    final state when state.startsWith('feedback-') =>
      scenario.layout == 'wide'
          ? find.byType(TransactionsPage)
          : find.byType(HomePage),
    _ => throw StateError(
      'Scenario ${scenario.id} has no runtime configuration root.',
    ),
  };
  if (finder.evaluate().length != 1) {
    throw StateError(
      'Scenario ${scenario.id} expected one rendered page root; observed '
      '${finder.evaluate().length}.',
    );
  }
  final context = tester.element(finder);
  final media = MediaQuery.of(context);
  final effectiveLayout = effectiveButlerlyLayoutMode(
    context,
    media.size.width,
  );
  final widthOnlyLayout = ButlerlyLayout.modeForWidth(media.size.width);
  final theme = Theme.of(context);
  final resolvedTheme = _resolveTheme(theme, scenario.id);
  final formattingLocale = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(formattingLocaleProvider);

  return VisualRuntimeSnapshot(
    logicalWidth: media.size.width,
    logicalHeight: media.size.height,
    devicePixelRatio: media.devicePixelRatio,
    capturePixelRatio: _capturePixelRatio,
    layoutMode: effectiveLayout.name,
    tabletLandscapePromoted:
        effectiveLayout == ButlerlyLayoutMode.wide &&
        widthOnlyLayout != ButlerlyLayoutMode.wide,
    appearance: resolvedTheme.appearance,
    accent: resolvedTheme.accent,
    themeBrightness: theme.brightness.name,
    locale: Localizations.localeOf(context).languageCode,
    formattingLocale: formattingLocale ?? 'unresolved',
    textScale: media.textScaler.scale(1),
    animationsDisabled: media.disableAnimations,
    systemInsetsNormalized:
        media.padding == EdgeInsets.zero &&
        media.viewPadding == EdgeInsets.zero &&
        media.viewInsets == EdgeInsets.zero,
    route: appRouter.routeInformationProvider.value.uri.toString(),
  );
}

String? _feedbackState(VisualVerificationScenario scenario) {
  final state = scenario.applicationState;
  return state.startsWith('feedback-')
      ? state.substring('feedback-'.length)
      : null;
}

Future<Map<String, Object?>> _showAndVerifyFeedback({
  required WidgetTester tester,
  required VisualVerificationScenario scenario,
  required String feedbackState,
}) async {
  // Preference/theme resolution can replace the routed messenger once after
  // structural readiness. Settle that application-owned rebuild, then resolve
  // a fresh routed context for the deterministic feedback trigger.
  await tester.pump(const Duration(milliseconds: 500));
  final page = scenario.layout == 'wide'
      ? find.byType(TransactionsPage)
      : find.byType(HomePage);
  if (page.evaluate().length != 1) {
    throw StateError(
      'Scenario ${scenario.id} cannot render feedback without one routed '
      'application page.',
    );
  }
  final context = tester.element(page);
  final l10n = context.l10n;
  switch (feedbackState) {
    case 'success':
      ButlerlyToast.success(context, l10n.text('financialProfileSaved'));
    case 'information':
      ButlerlyToast.info(context, l10n.text('statementAlreadyImported'));
    case 'warning':
      ButlerlyToast.warning(context, l10n.text('statementRecoveryWarning'));
    case 'error':
      ButlerlyToast.transientError(
        context,
        l10n.text('financialProfileSaveFailed'),
      );
    case 'action':
      ButlerlyToast.warning(
        context,
        l10n.text('transactionDeletedEvidenceCleanupPending'),
        duration: const Duration(seconds: 4),
        actionLabel: l10n.text('retry'),
        onAction: () {},
      );
    case 'multiline':
      ButlerlyToast.transientError(
        context,
        l10n.text('statementDuplicateCheckUnavailable'),
      );
    case 'persistent-error':
      unawaited(
        showButlerlyBottomSheet<void>(
          context: context,
          builder: (sheetContext) => ButlerlySheet(
            title: Text(l10n.text('statementRecoveryWarning')),
            content: ButlerlyErrorState(
              title: l10n.text('statementProcessingFailed'),
              message: null,
              preserved: l10n.text('dataPreserved'),
              actionLabel: l10n.text('retry'),
              onAction: () {},
            ),
          ),
        ),
      );
    case 'persistent-toast-protected':
      ButlerlyToast.error(
        context,
        l10n.text('financialProfileSaveFailed'),
        closeLabel: l10n.text('close'),
        detailsLabel: l10n.text('masterDataTableDetails'),
        onDetails: () {},
      );
      ButlerlyToast.success(context, l10n.text('financialProfileSaved'));
    default:
      throw StateError(
        'Scenario ${scenario.id} has unknown feedback state $feedbackState.',
      );
  }
  // A Snackbar enters on a later frame. Do not treat a mounted-but-unpainted
  // notification as visual evidence.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));

  return waitForVisualReadiness(
    scenarioId: scenario.id,
    expectedState: feedbackState,
    probe: () {
      if (feedbackState == 'persistent-error') {
        final errorState = find.byType(ButlerlyErrorState);
        final errorStates = errorState.evaluate().length;
        final toastCount = find.byType(SnackBar).evaluate().length;
        final errorRect = errorStates == 1
            ? tester.getRect(errorState)
            : Rect.zero;
        final onScreen =
            errorStates == 1 &&
            errorRect.width > 0 &&
            errorRect.height > 0 &&
            errorRect.left >= 0 &&
            errorRect.top >= 0 &&
            errorRect.right <= scenario.viewport.width &&
            errorRect.bottom <= scenario.viewport.height;
        if (errorStates != 1 || toastCount != 0 || !onScreen) {
          return VisualReadinessObservation.pending(
            'persistent error states: $errorStates; transient toasts: '
            '$toastCount; rect: $errorRect; on screen: $onScreen',
          );
        }
        return VisualReadinessObservation.ready(
          summary: 'verified persistent actionable error',
          verifiedState: <String, Object?>{
            'notificationType': 'persistent-actionable-error',
            'component': 'ButlerlyErrorState',
            'toastCount': 0,
            'paintedRect': <String, double>{
              'left': errorRect.left,
              'top': errorRect.top,
              'right': errorRect.right,
              'bottom': errorRect.bottom,
            },
          },
        );
      }
      if (feedbackState == 'persistent-toast-protected') {
        final snackbar = find.byType(SnackBar);
        final toast = find.byKey(
          const ValueKey('butlerly-error-toast-content'),
        );
        final details = find.byKey(const ValueKey('butlerly-toast-details'));
        final close = find.byKey(const ValueKey('butlerly-toast-close'));
        final unrelatedSuccess = find.text(l10n.text('financialProfileSaved'));
        final toastReady =
            snackbar.evaluate().length == 1 &&
            toast.evaluate().length == 1 &&
            details.evaluate().length == 1 &&
            close.evaluate().length == 1 &&
            unrelatedSuccess.evaluate().isEmpty;
        final toastRect = toastReady ? tester.getRect(toast) : Rect.zero;
        final onScreen =
            toastReady &&
            toastRect.width > 0 &&
            toastRect.height > 0 &&
            toastRect.left >= 0 &&
            toastRect.top >= 0 &&
            toastRect.right <= scenario.viewport.width &&
            toastRect.bottom <= scenario.viewport.height;
        if (!toastReady || !onScreen) {
          return VisualReadinessObservation.pending(
            'persistent toast count: ${snackbar.evaluate().length}; '
            'content: ${toast.evaluate().length}; '
            'details: ${details.evaluate().length}; '
            'close: ${close.evaluate().length}; '
            'unrelated success: ${unrelatedSuccess.evaluate().length}; '
            'rect: $toastRect; on screen: $onScreen',
          );
        }
        return VisualReadinessObservation.ready(
          summary: 'verified protected persistent actionable toast',
          verifiedState: <String, Object?>{
            'notificationType': 'persistent-actionable-toast',
            'component': 'ButlerlyToast',
            'semanticStatus': 'error',
            'detailsAction': true,
            'closeAction': true,
            'suppressedUnrelatedNotification': 'success',
            'paintedRect': <String, double>{
              'left': toastRect.left,
              'top': toastRect.top,
              'right': toastRect.right,
              'bottom': toastRect.bottom,
            },
          },
        );
      }
      final status = switch (feedbackState) {
        'information' => 'information',
        'action' || 'warning' => 'warning',
        'multiline' || 'error' => 'error',
        _ => 'success',
      };
      final snackbar = find.byType(SnackBar);
      final toast = find.byKey(ValueKey('butlerly-$status-toast-content'));
      final actionReady =
          feedbackState != 'action' ||
          find.text(l10n.text('retry')).evaluate().length == 1;
      final toastReady =
          snackbar.evaluate().length == 1 && toast.evaluate().length == 1;
      final toastRect = toastReady ? tester.getRect(toast) : Rect.zero;
      final viewport = scenario.viewport;
      final onScreen =
          toastReady &&
          toastRect.width > 0 &&
          toastRect.height > 0 &&
          toastRect.left >= 0 &&
          toastRect.top >= 0 &&
          toastRect.right <= viewport.width &&
          toastRect.bottom <= viewport.height;
      final navigation = find.byType(PrimaryBottomNavigation);
      final navigationClear = !onScreen || navigation.evaluate().isEmpty
          ? true
          : toastRect.bottom <= tester.getRect(navigation).top;
      if (!toastReady || !actionReady || !onScreen || !navigationClear) {
        return VisualReadinessObservation.pending(
          'toast $status count: ${snackbar.evaluate().length}; '
          'painted content count: ${toast.evaluate().length}; '
          'action ready: $actionReady; rect: $toastRect; '
          'on screen: $onScreen; navigation clear: $navigationClear',
        );
      }
      return VisualReadinessObservation.ready(
        summary: 'verified $feedbackState notification',
        verifiedState: <String, Object?>{
          'notificationType': feedbackState,
          'component': 'ButlerlyToast',
          'semanticStatus': status,
          'action': feedbackState == 'action' ? 'retry' : 'none',
          'paintedRect': <String, double>{
            'left': toastRect.left,
            'top': toastRect.top,
            'right': toastRect.right,
            'bottom': toastRect.bottom,
          },
          'navigationClear': navigationClear,
        },
      );
    },
    pump: tester.pump,
    timeout: const Duration(seconds: 3),
  );
}

({String appearance, String accent}) _resolveTheme(
  ThemeData actual,
  String scenarioId,
) {
  final matches = <({String appearance, String accent})>[];
  for (final accent in ButlerlyColorTheme.values) {
    for (final appearance in const ['light', 'navy', 'dark']) {
      final expected = switch (appearance) {
        'light' => AppTheme.lightFor(accent),
        'navy' => AppTheme.navyFor(accent),
        _ => AppTheme.darkFor(accent),
      };
      if (_sameThemeIdentity(actual, expected)) {
        matches.add((appearance: appearance, accent: accent.name));
      }
    }
  }
  if (matches.length != 1) {
    throw StateError(
      'Scenario $scenarioId could not resolve one active Butlerly theme; '
      'observed ${matches.length} matches.',
    );
  }
  return matches.single;
}

bool _sameThemeIdentity(ThemeData actual, ThemeData expected) {
  final actualColors = actual.extension<ButlerlySemanticColors>();
  final expectedColors = expected.extension<ButlerlySemanticColors>();
  return actual.brightness == expected.brightness &&
      actual.scaffoldBackgroundColor == expected.scaffoldBackgroundColor &&
      actual.colorScheme.primary == expected.colorScheme.primary &&
      actualColors?.background == expectedColors?.background &&
      actualColors?.brand == expectedColors?.brand &&
      actualColors?.interactive == expectedColors?.interactive &&
      actualColors?.controlPrimary == expectedColors?.controlPrimary;
}
