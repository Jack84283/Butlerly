import 'dart:async';

import 'package:flutter/foundation.dart';

import 'visual_verification_scenarios.dart';

typedef VisualReadinessProbe = FutureOr<VisualReadinessObservation> Function();
typedef VisualReadinessPump = FutureOr<void> Function(Duration interval);

@immutable
final class VisualReadinessObservation {
  const VisualReadinessObservation.pending(this.summary)
    : ready = false,
      verifiedState = const <String, Object?>{};

  const VisualReadinessObservation.ready({
    required this.summary,
    required this.verifiedState,
  }) : ready = true;

  final bool ready;
  final String summary;
  final Map<String, Object?> verifiedState;
}

Future<Map<String, Object?>> waitForVisualReadiness({
  required String scenarioId,
  required String expectedState,
  required VisualReadinessProbe probe,
  required VisualReadinessPump pump,
  Duration timeout = const Duration(seconds: 12),
  Duration interval = const Duration(milliseconds: 100),
}) async {
  if (timeout <= Duration.zero || interval <= Duration.zero) {
    throw ArgumentError('Readiness timeout and interval must be positive.');
  }
  final attempts = (timeout.inMicroseconds / interval.inMicroseconds).ceil();
  var last = const VisualReadinessObservation.pending('not observed');
  for (var attempt = 0; attempt <= attempts; attempt++) {
    last = await probe();
    if (last.ready) {
      if (last.verifiedState.isEmpty) {
        throw StateError(
          'Scenario $scenarioId reported readiness without verified state.',
        );
      }
      return Map<String, Object?>.unmodifiable(last.verifiedState);
    }
    if (attempt < attempts) await pump(interval);
  }
  throw StateError(
    'Scenario $scenarioId did not become ready within '
    '${timeout.inMilliseconds} ms. Expected: $expectedState. '
    'Last observed: ${last.summary}.',
  );
}

@immutable
final class VisualRuntimeSnapshot {
  const VisualRuntimeSnapshot({
    required this.logicalWidth,
    required this.logicalHeight,
    required this.devicePixelRatio,
    required this.capturePixelRatio,
    required this.layoutMode,
    required this.tabletLandscapePromoted,
    required this.appearance,
    required this.accent,
    required this.themeBrightness,
    required this.locale,
    required this.formattingLocale,
    required this.textScale,
    required this.animationsDisabled,
    required this.systemInsetsNormalized,
    required this.route,
  });

  final double logicalWidth;
  final double logicalHeight;
  final double devicePixelRatio;
  final double capturePixelRatio;
  final String layoutMode;
  final bool tabletLandscapePromoted;
  final String appearance;
  final String accent;
  final String themeBrightness;
  final String locale;
  final String formattingLocale;
  final double textScale;
  final bool animationsDisabled;
  final bool systemInsetsNormalized;
  final String route;

  int get expectedPngWidth => (logicalWidth * capturePixelRatio).round();
  int get expectedPngHeight => (logicalHeight * capturePixelRatio).round();

  Map<String, Object?> toMetadata() => <String, Object?>{
    'viewport': <String, Object?>{
      'logicalWidth': logicalWidth,
      'logicalHeight': logicalHeight,
      'devicePixelRatio': devicePixelRatio,
      'capturePixelRatio': capturePixelRatio,
      'expectedPngWidth': expectedPngWidth,
      'expectedPngHeight': expectedPngHeight,
    },
    'layoutMode': layoutMode,
    'tabletLandscapePromoted': tabletLandscapePromoted,
    'appearance': appearance,
    'accent': accent,
    'themeBrightness': themeBrightness,
    'locale': locale,
    'formattingLocale': formattingLocale,
    'textScale': textScale,
    'animationsDisabled': animationsDisabled,
    'systemInsetsNormalized': systemInsetsNormalized,
    'route': route,
  };
}

Map<String, Object?> verifyVisualRuntimeConfiguration({
  required VisualVerificationScenario scenario,
  required VisualRuntimeSnapshot snapshot,
}) {
  final expectedLayout = scenario.layout.startsWith('wide')
      ? 'wide'
      : scenario.layout;
  final expectedPromotion = scenario.layout == 'wide-promoted-tablet-landscape';
  final expectedBrightness = scenario.appearance == 'light' ? 'light' : 'dark';
  final mismatches = <String>[];

  void same(String field, Object? expected, Object? actual) {
    if (expected != actual) {
      mismatches.add('$field expected $expected, observed $actual');
    }
  }

  void close(String field, double expected, double actual) {
    if ((expected - actual).abs() > 0.001) {
      mismatches.add('$field expected $expected, observed $actual');
    }
  }

  close(
    'logical viewport width',
    scenario.viewport.width,
    snapshot.logicalWidth,
  );
  close(
    'logical viewport height',
    scenario.viewport.height,
    snapshot.logicalHeight,
  );
  if (snapshot.devicePixelRatio <= 0 || snapshot.capturePixelRatio <= 0) {
    mismatches.add('pixel ratios must be positive');
  }
  same('layout', expectedLayout, snapshot.layoutMode);
  same(
    'tablet-landscape promotion',
    expectedPromotion,
    snapshot.tabletLandscapePromoted,
  );
  same('appearance', scenario.appearance, snapshot.appearance);
  same('accent', scenario.accent, snapshot.accent);
  same('theme brightness', expectedBrightness, snapshot.themeBrightness);
  same('locale', scenario.locale, snapshot.locale);
  same(
    'formatting locale',
    scenario.formattingLocale,
    snapshot.formattingLocale,
  );
  close('text scale', scenario.textScale, snapshot.textScale);
  same('animations disabled', true, snapshot.animationsDisabled);
  same('normalized system insets', true, snapshot.systemInsetsNormalized);
  same('route', scenario.route, snapshot.route);

  if (mismatches.isNotEmpty) {
    throw StateError(
      'Scenario ${scenario.id} runtime configuration mismatch: '
      '${mismatches.join('; ')}.',
    );
  }
  return Map<String, Object?>.unmodifiable(snapshot.toMetadata());
}
