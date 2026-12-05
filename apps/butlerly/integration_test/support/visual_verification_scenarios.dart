import 'package:flutter/material.dart';

const visualVerificationSeedVersion = 'quiet-ledger-v1';

@immutable
final class VisualVerificationScenario {
  const VisualVerificationScenario({
    required this.id,
    required this.viewport,
    required this.layout,
    required this.appearance,
    required this.accent,
    required this.locale,
    required this.formattingLocale,
    required this.textScale,
    required this.route,
    required this.applicationState,
  });

  final String id;
  final Size viewport;
  final String layout;
  final String appearance;
  final String accent;
  final String locale;
  final String formattingLocale;
  final double textScale;
  final String route;
  final String applicationState;

  Map<String, Object?> metadata({
    required String commitSha,
    required String platform,
    required String captureTarget,
  }) => <String, Object?>{
    'schemaVersion': 1,
    'scenarioId': id,
    'commitSha': commitSha,
    'dataSeed': visualVerificationSeedVersion,
    'platform': platform,
    'captureTarget': captureTarget,
    'viewportWidth': viewport.width,
    'viewportHeight': viewport.height,
    'layout': layout,
    'appearance': appearance,
    'accent': accent,
    'locale': locale,
    'formattingLocale': formattingLocale,
    'textScale': textScale,
    'route': route,
    'applicationState': applicationState,
  };
}

/// A bounded matrix that covers every approved appearance/accent pairing,
/// supported locale, large text, responsive width, and tablet promotion.
const visualVerificationScenarios = <VisualVerificationScenario>[
  VisualVerificationScenario(
    id: 'compact-320-light-red-home-en',
    viewport: Size(320, 700),
    layout: 'compact',
    appearance: 'light',
    accent: 'butlerRed',
    locale: 'en',
    formattingLocale: 'en-US',
    textScale: 1,
    route: '/',
    applicationState: 'home-populated-january-2026',
  ),
  VisualVerificationScenario(
    id: 'compact-390-light-blue-transactions-es',
    viewport: Size(390, 844),
    layout: 'compact',
    appearance: 'light',
    accent: 'skyBlue',
    locale: 'es',
    formattingLocale: 'es-ES',
    textScale: 1,
    route: '/transactions?from=2026-01-01&to=2026-01-31',
    applicationState: 'transactions-populated',
  ),
  VisualVerificationScenario(
    id: 'medium-834-light-green-analysis-zh',
    viewport: Size(834, 1112),
    layout: 'medium',
    appearance: 'light',
    accent: 'green',
    locale: 'zh',
    formattingLocale: 'zh-CN',
    textScale: 1,
    route: '/analysis?month=2026-01',
    applicationState: 'analysis-populated-january-2026',
  ),
  VisualVerificationScenario(
    id: 'promoted-834x600-navy-red-review-en',
    viewport: Size(834, 600),
    layout: 'wide-promoted-tablet-landscape',
    appearance: 'navy',
    accent: 'butlerRed',
    locale: 'en',
    formattingLocale: 'en-US',
    textScale: 1,
    route: '/review?view=uncategorized',
    applicationState: 'review-uncategorized',
  ),
  VisualVerificationScenario(
    id: 'wide-1024-navy-blue-transactions-zh',
    viewport: Size(1024, 768),
    layout: 'wide',
    appearance: 'navy',
    accent: 'skyBlue',
    locale: 'zh',
    formattingLocale: 'zh-CN',
    textScale: 1,
    route: '/transactions?from=2026-01-01&to=2026-01-31',
    applicationState: 'transactions-populated',
  ),
  VisualVerificationScenario(
    id: 'wide-1280-navy-green-transactions-es-large',
    viewport: Size(1280, 800),
    layout: 'wide',
    appearance: 'navy',
    accent: 'green',
    locale: 'es',
    formattingLocale: 'es-ES',
    textScale: 1.3,
    route: '/transactions?from=2026-01-01&to=2026-01-31',
    applicationState: 'transactions-populated',
  ),
  VisualVerificationScenario(
    id: 'wide-1440-dark-red-review-en',
    viewport: Size(1440, 900),
    layout: 'wide',
    appearance: 'dark',
    accent: 'butlerRed',
    locale: 'en',
    formattingLocale: 'en-US',
    textScale: 1,
    route: '/review?view=uncategorized',
    applicationState: 'review-uncategorized',
  ),
  VisualVerificationScenario(
    id: 'compact-390-dark-blue-home-zh-large',
    viewport: Size(390, 844),
    layout: 'compact',
    appearance: 'dark',
    accent: 'skyBlue',
    locale: 'zh',
    formattingLocale: 'zh-CN',
    textScale: 1.3,
    route: '/',
    applicationState: 'home-populated-january-2026',
  ),
  VisualVerificationScenario(
    id: 'wide-1024-dark-green-transactions-es',
    viewport: Size(1024, 768),
    layout: 'wide',
    appearance: 'dark',
    accent: 'green',
    locale: 'es',
    formattingLocale: 'es-ES',
    textScale: 1,
    route: '/transactions?from=2026-01-01&to=2026-01-31',
    applicationState: 'transactions-populated',
  ),
];

List<VisualVerificationScenario> selectVisualVerificationScenarios(
  String selection,
) {
  final normalized = selection.trim();
  if (normalized.isEmpty || normalized == 'all') {
    return visualVerificationScenarios;
  }
  final requested = normalized
      .split(',')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toSet();
  final selected = visualVerificationScenarios
      .where((scenario) => requested.remove(scenario.id))
      .toList(growable: false);
  if (requested.isNotEmpty) {
    throw ArgumentError.value(
      selection,
      'selection',
      'Unknown visual-verification scenarios: ${requested.join(', ')}',
    );
  }
  return selected;
}
