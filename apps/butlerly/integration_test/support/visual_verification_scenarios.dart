import 'package:flutter/material.dart';

import 'visual_verification_selection.dart';

const visualVerificationSeedVersion = 'quiet-ledger-v2';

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

  Map<String, Object?> requestedConfiguration() => <String, Object?>{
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
    id: 'compact-390-navy-green-home-es',
    viewport: Size(390, 844),
    layout: 'compact',
    appearance: 'navy',
    accent: 'green',
    locale: 'es',
    formattingLocale: 'es-ES',
    textScale: 1,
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
  VisualVerificationScenario(
    id: 'feedback-compact-320-light-red-success-en',
    viewport: Size(320, 700),
    layout: 'compact',
    appearance: 'light',
    accent: 'butlerRed',
    locale: 'en',
    formattingLocale: 'en-US',
    textScale: 1,
    route: '/',
    applicationState: 'feedback-success',
  ),
  VisualVerificationScenario(
    id: 'feedback-compact-390-navy-green-information-es',
    viewport: Size(390, 844),
    layout: 'compact',
    appearance: 'navy',
    accent: 'green',
    locale: 'es',
    formattingLocale: 'es-ES',
    textScale: 1,
    route: '/',
    applicationState: 'feedback-information',
  ),
  VisualVerificationScenario(
    id: 'feedback-medium-834-dark-green-warning-zh',
    viewport: Size(834, 1112),
    layout: 'medium',
    appearance: 'dark',
    accent: 'green',
    locale: 'zh',
    formattingLocale: 'zh-CN',
    textScale: 1,
    route: '/',
    applicationState: 'feedback-warning',
  ),
  VisualVerificationScenario(
    id: 'feedback-wide-1024-navy-blue-error-en',
    viewport: Size(1024, 768),
    layout: 'wide',
    appearance: 'navy',
    accent: 'skyBlue',
    locale: 'en',
    formattingLocale: 'en-US',
    textScale: 1,
    route: '/transactions?from=2026-01-01&to=2026-01-31',
    applicationState: 'feedback-error',
  ),
  VisualVerificationScenario(
    id: 'feedback-wide-1280-dark-green-action-es',
    viewport: Size(1280, 800),
    layout: 'wide',
    appearance: 'dark',
    accent: 'green',
    locale: 'es',
    formattingLocale: 'es-ES',
    textScale: 1,
    route: '/transactions?from=2026-01-01&to=2026-01-31',
    applicationState: 'feedback-action',
  ),
  VisualVerificationScenario(
    id: 'feedback-compact-390-dark-blue-multiline-zh-large',
    viewport: Size(390, 844),
    layout: 'compact',
    appearance: 'dark',
    accent: 'skyBlue',
    locale: 'zh',
    formattingLocale: 'zh-CN',
    textScale: 1.3,
    route: '/',
    applicationState: 'feedback-multiline',
  ),
  VisualVerificationScenario(
    id: 'feedback-wide-1440-light-red-persistent-en',
    viewport: Size(1440, 900),
    layout: 'wide',
    appearance: 'light',
    accent: 'butlerRed',
    locale: 'en',
    formattingLocale: 'en-US',
    textScale: 1,
    route: '/transactions?from=2026-01-01&to=2026-01-31',
    applicationState: 'feedback-persistent-error',
  ),
  VisualVerificationScenario(
    id: 'feedback-wide-1024-dark-red-persistent-toast-protected-en',
    viewport: Size(1024, 768),
    layout: 'wide',
    appearance: 'dark',
    accent: 'butlerRed',
    locale: 'en',
    formattingLocale: 'en-US',
    textScale: 1,
    route: '/transactions?from=2026-01-01&to=2026-01-31',
    applicationState: 'feedback-persistent-toast-protected',
  ),
];

List<VisualVerificationScenario> selectVisualVerificationScenarios(
  String selection,
) {
  final selectedIds = selectVisualVerificationScenarioIds(selection).toSet();
  return visualVerificationScenarios
      .where((scenario) => selectedIds.contains(scenario.id))
      .toList(growable: false);
}
