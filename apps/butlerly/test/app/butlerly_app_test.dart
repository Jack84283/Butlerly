import 'dart:ui' show Tristate;

import 'package:butlerly/app/butlerly_app.dart';
import 'package:butlerly/app/router/app_router.dart';
import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_button.dart';
import 'package:butlerly/features/foundation/presentation/home_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => appRouter.go('/'));

  test('supported translations cover every English UI key', () {
    expect(AppLocalizations.missingKeysFor('es'), isEmpty);
    expect(AppLocalizations.missingKeysFor('zh'), isEmpty);
  });

  test('theme surfaces use the approved reference color palettes', () {
    final dark = AppTheme.dark;
    final light = AppTheme.light;
    final darkColors = dark.extension<ButlerlySemanticColors>()!;
    final lightColors = light.extension<ButlerlySemanticColors>()!;

    expect(dark.scaffoldBackgroundColor, darkColors.background);
    expect(dark.cardTheme.color, darkColors.cardSurface);
    expect(
      dark.colorScheme.surfaceContainerHighest,
      darkColors.elevatedSurface,
    );
    expect(dark.textTheme.bodyMedium?.color, darkColors.secondaryText);
    expect(dark.textTheme.bodySmall?.color, darkColors.secondaryText);
    expect(light.textTheme.bodyMedium?.color, lightColors.secondaryText);
    expect(light.textTheme.bodySmall?.color, lightColors.secondaryText);
    expect(light.scaffoldBackgroundColor, lightColors.background);
    expect(light.cardTheme.color, lightColors.cardSurface);
    expect(lightColors.dashboardSurface, const Color(0xFFF2F4F8));
    expect(darkColors.dashboardSurface, const Color(0xFF202020));
    expect(lightColors.cardDivider, const Color(0xFFD5DEE9));
    expect(darkColors.cardDivider, const Color(0xFF282C30));
  });

  test('button themes use centralized Butlerly geometry', () {
    final theme = AppTheme.light;
    expect(
      theme.filledButtonTheme.style?.padding?.resolve({}),
      const EdgeInsets.symmetric(
        horizontal: ButlerlyButtonTokens.horizontalPadding,
        vertical: ButlerlyButtonTokens.verticalPadding,
      ),
    );
    expect(
      theme.outlinedButtonTheme.style?.minimumSize?.resolve({}),
      const Size(
        ButlerlyButtonTokens.minimumWidth,
        ButlerlyButtonTokens.height,
      ),
    );
    expect(
      theme.textButtonTheme.style?.minimumSize?.resolve({}),
      const Size(
        ButlerlyButtonTokens.minimumWidth,
        ButlerlyButtonTokens.height,
      ),
    );
    expect(
      theme.textButtonTheme.style?.padding?.resolve({}),
      const EdgeInsets.symmetric(
        horizontal: ButlerlyButtonTokens.horizontalPadding,
        vertical: ButlerlyButtonTokens.verticalPadding,
      ),
    );
    expect(
      theme.iconButtonTheme.style?.minimumSize?.resolve({}),
      const Size.square(ButlerlyButtonTokens.iconVisualSize),
    );
    expect(
      theme.iconButtonTheme.style?.iconSize?.resolve({}),
      ButlerlyButtonTokens.iconSize,
    );
    expect(
      theme.iconButtonTheme.style?.foregroundColor?.resolve({}),
      theme.colorScheme.onSurface,
    );

    final dark = AppTheme.dark;
    expect(
      dark.textButtonTheme.style?.padding?.resolve({}),
      const EdgeInsets.symmetric(
        horizontal: ButlerlyButtonTokens.horizontalPadding,
        vertical: ButlerlyButtonTokens.verticalPadding,
      ),
    );
    expect(
      dark.iconButtonTheme.style?.foregroundColor?.resolve({}),
      dark.colorScheme.onSurface,
    );
  });

  test('selects a local-time greeting', () {
    expect(homeGreetingKey(DateTime(2026, 8, 14, 9)), 'greetingMorning');
    expect(homeGreetingKey(DateTime(2026, 8, 14, 14)), 'greetingAfternoon');
    expect(homeGreetingKey(DateTime(2026, 8, 14, 20)), 'greetingEvening');
  });

  testWidgets('shows the monthly spending Home and P0 navigation', (
    tester,
  ) async {
    HomePage.debugCurrentDate = DateTime(2026, 8, 13, 9);
    addTearDown(() => HomePage.debugCurrentDate = null);
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    expect(find.text('Butlerly'), findsOneWidget);
    expect(find.text('Aug 2026'), findsOneWidget);
    expect(find.text('Good morning'), findsOneWidget);
    for (final key in const [
      'home-summary-card',
      'home-trend-card',
      'home-category-card',
      'home-attention-card',
      'home-recent-card',
      'home-insight-card',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    expect(
      find.byKey(const ValueKey('home-empty-transactions-row')),
      findsOneWidget,
    );
    expect(find.text('Home'), findsAtLeastNWidgets(1));
    expect(find.text('Txns'), findsOneWidget);
    expect(find.bySemanticsLabel('Add transaction'), findsAtLeastNWidgets(1));
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('More'), findsAtLeastNWidgets(1));
    expect(find.text('More...'), findsNothing);
    expect(find.text('Local records'), findsNothing);
    expect(find.text('Add data'), findsNothing);
    expect(find.text('Quick actions'), findsNothing);
  });

  testWidgets('empty Home activity stays inside standard cards', (
    tester,
  ) async {
    HomePage.debugCurrentDate = DateTime(2026, 8, 13, 9);
    addTearDown(() => HomePage.debugCurrentDate = null);
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    for (final key in const [
      'home-summary-card',
      'home-trend-card',
      'home-category-card',
      'home-attention-card',
      'home-recent-card',
      'home-insight-card',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    expect(
      find.byKey(const ValueKey('home-empty-transactions-row')),
      findsOneWidget,
    );
  });

  testWidgets('Home month selector switches months and disables the future', (
    tester,
  ) async {
    HomePage.debugCurrentDate = DateTime(2026, 8, 13, 9);
    addTearDown(() => HomePage.debugCurrentDate = null);
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home-month-selector')));
    await tester.pumpAndSettle();
    expect(find.text('2026'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-month-2026-7')));
    await tester.pumpAndSettle();
    expect(find.text('Jul 2026'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-insight-card')), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-month-selector')));
    await tester.pumpAndSettle();
    final future = tester.widget<TextButton>(
      find.byKey(const Key('home-month-2026-9')),
    );
    expect(future.onPressed, isNull);
  });

  testWidgets('primary navigation selects each documented destination', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    for (final destination in const ['Home', 'Txns', 'Tools', 'More']) {
      await tester.tap(find.text(destination).last);
      await tester.pumpAndSettle();
      expect(
        tester
                .getSemantics(find.text(destination).last)
                .flagsCollection
                .isSelected ==
            Tristate.isTrue,
        isTrue,
      );
    }
    final addActions = find.bySemanticsLabel('Add transaction');
    await tester.tap(addActions.last);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(addActions.last).flagsCollection.isSelected ==
          Tristate.isTrue,
      isTrue,
    );
  });

  testWidgets('Tools cards preserve order and all direct routes', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    appRouter.go('/tools');
    await tester.pumpAndSettle();
    expect(find.text('Search'), findsNothing);
    final labels = ['Review', 'Analysis', 'Insights'];
    final positions = labels
        .map((label) => tester.getTopLeft(find.text(label).last).dy)
        .toList();
    expect(positions, orderedEquals([...positions]..sort()));
    for (final label in labels) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      switch (label) {
        case 'Review':
          expect(find.text('You’re all caught up'), findsOneWidget);
        case 'Analysis':
          expect(find.text('Analysis'), findsOneWidget);
        case 'Insights':
          expect(find.text('Insights'), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Add transaction'), findsNothing);
      appRouter.go('/tools');
      await tester.pumpAndSettle();
    }
    for (final route in const [
      '/search',
      '/review',
      '/review?view=duplicates',
      '/analysis',
      '/insights',
    ]) {
      appRouter.go(route);
      await tester.pumpAndSettle();
      switch (route) {
        case '/search':
          expect(find.byType(SearchBar), findsOneWidget);
        case '/review':
        case '/review?view=duplicates':
          expect(find.text('You’re all caught up'), findsOneWidget);
        case '/analysis':
          expect(find.text('Analysis'), findsOneWidget);
        case '/insights':
          expect(find.text('Insights'), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Add transaction'), findsNothing);
      appRouter.go('/tools');
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'More opens configuration without duplicate operational destinations',
    (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('More').last);
      await tester.pumpAndSettle();

      expect(find.text('More'), findsAtLeastNWidgets(1));
      expect(find.text('Add transaction'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Legal & licenses'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Optional features'), findsNothing);
      expect(find.text('Assistant'), findsNothing);
      expect(find.text('Insights'), findsNothing);
      expect(find.text('Notifications'), findsNothing);

      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
    },
  );

  testWidgets('dark Home preserves the approved monthly hierarchy', (
    tester,
  ) async {
    setPhoneViewport(tester);
    tester.view.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    addTearDown(
      tester.view.platformDispatcher.clearPlatformBrightnessTestValue,
    );
    HomePage.debugCurrentDate = DateTime(2026, 8, 13, 20);
    addTearDown(() => HomePage.debugCurrentDate = null);

    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    expect(find.text('Butlerly'), findsOneWidget);
    expect(find.text('Aug 2026'), findsOneWidget);
    expect(find.text('Good evening'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-insight-card')), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(390, 844), Size(430, 932)]) {
    testWidgets('Home has no layout overflow at ${size.width}x${size.height}', (
      tester,
    ) async {
      HomePage.debugCurrentDate = DateTime(2026, 8, 13, 9);
      addTearDown(() => HomePage.debugCurrentDate = null);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
      await tester.pumpAndSettle();

      final exception = tester.takeException();
      if (exception is FlutterError) {
        fail(exception.toStringDeep());
      }
      expect(exception, isNull);
      expect(find.text('Good morning'), findsOneWidget);
      // 320px Home uses a short month label to keep Help visible.
      expect(find.text(size.width < 360 ? 'Aug' : 'Aug 2026'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-trend-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-category-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-attention-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-recent-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-insight-card')), findsOneWidget);
    });
  }

  testWidgets('opens primary Tools while secondary Search remains routable', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tools').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Useful ways to explore and understand your records.'),
      findsOneWidget,
    );
    expect(find.text('Search'), findsNothing);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Analysis'), findsOneWidget);
    expect(find.text('Insights'), findsOneWidget);

    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('You’re all caught up'), findsOneWidget);
    expect(
      find.text('Resolve only the records that genuinely need attention.'),
      findsNothing,
    );

    appRouter.go('/search');
    await tester.pumpAndSettle();
    expect(find.byType(SearchBar), findsOneWidget);
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    expect(
      find.text('Search by merchant, date, amount, category, or notes.'),
      findsNothing,
    );
  });

  testWidgets('uses bottom navigation at medium tablet widths', (tester) async {
    tester.view.physicalSize = const Size(900, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsNothing);
    expect(
      find.byKey(const ValueKey('primary-medium-navigation')),
      findsOneWidget,
    );
  });

  testWidgets('allows the user to select dark appearance', (tester) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });

  testWidgets('allows the user to switch the interface to Simplified Chinese', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chinese (Simplified)').last);
    await tester.pumpAndSettle();

    expect(find.text('更多'), findsAtLeastNWidgets(1));
    expect(find.text('首页'), findsOneWidget);
    expect(find.text('交易'), findsAtLeastNWidgets(1));
    expect(find.text('简体中文'), findsOneWidget);
  });

  testWidgets('opens the offline Legal & licenses surface', (tester) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(const ProviderScope(child: ButlerlyApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More').last);
    await tester.pumpAndSettle();
    final moreScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Legal & licenses'),
      200,
      scrollable: moreScrollable,
    );
    await tester.drag(moreScrollable, const Offset(0, -80));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Legal & licenses'));
    await tester.pumpAndSettle();

    expect(find.text('Terms of Use'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Software License & Third-Party Notices'), findsOneWidget);
    expect(find.text('AI & Professional-Advice Disclosures'), findsOneWidget);
    expect(find.byType(Card), findsNWidgets(2));
    expect(find.byType(Divider), findsNWidgets(3));

    await tester.tap(find.text('Terms of Use'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      contains('BUTLERLY — TERMS OF USE'),
    );
  });
}

void setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
