import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_brand_icon.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/theme/butlerly_spending_trend_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/desktop/presentation/desktop_home_page.dart';
import 'package:butlerly/features/foundation/presentation/home_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly/l10n/finance_formatters.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

void main() {
  late GoRouter router;

  setUp(() {
    HomePage.debugCurrentDate = DateTime(2026, 9, 14, 13);
    router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: HomePage()),
        ),
        GoRoute(
          path: '/search',
          builder: (_, state) => Scaffold(
            body: Text(state.uri.toString(), key: const Key('search-uri')),
          ),
        ),
        GoRoute(
          path: '/analysis',
          builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
        ),
        GoRoute(
          path: '/notifications',
          builder: (_, _) => const Scaffold(
            body: SizedBox.shrink(key: ValueKey('notifications-route')),
          ),
        ),
        GoRoute(
          path: '/add',
          builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
        ),
        GoRoute(
          path: '/review',
          builder: (_, state) => Scaffold(
            body: Text(state.uri.toString(), key: const Key('review-uri')),
          ),
        ),
        GoRoute(
          path: '/insights',
          builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
        ),
      ],
    );
  });

  tearDown(() {
    HomePage.debugCurrentDate = null;
    router.dispose();
  });

  test('brand name and tagline use the approved localized copy', () {
    const english = 'YOUR MONEY. YOUR DEVICE. YOUR CONTROL.';
    const chinese = '财务数据，尽在掌控。';
    const en = AppLocalizations(Locale('en'));
    const zh = AppLocalizations(Locale('zh', 'CN'));
    const es = AppLocalizations(Locale('es'));

    expect(en.text('appName'), 'Butlerly');
    expect(en.text('brandTagline'), english);
    expect(en.text('homeTagline'), english);
    expect(zh.text('appName'), '账房先生');
    expect(zh.text('brandTagline'), chinese);
    expect(zh.text('homeTagline'), chinese);
    expect(es.text('appName'), 'Butlerly');
    expect(es.text('brandTagline'), english);
    expect(
      es.text('homeTagline'),
      'Tu dinero. Tu dispositivo. Tú tienes el control.',
    );
  });

  testWidgets('Chinese Home header displays approved localized branding', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(router, locale: const Locale('zh', 'CN')));
    await tester.pumpAndSettle();

    final header = find.byKey(const ValueKey('home-header-context'));
    expect(
      find.descendant(of: header, matching: find.text('账房先生')),
      findsOneWidget,
    );
    final tagline = find.byKey(const ValueKey('home-brand-tagline'));
    expect(tester.widget<Text>(tagline).data, '财务数据，尽在掌控。');
    expect(
      tester.widget<Text>(tagline).style?.fontFamily,
      ButlerlyTypography.editorialFontFamily,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home header stays pinned with requested left and right content',
    (tester) async {
      tester.view.physicalSize = const Size(390, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_testApp(router));
      await tester.pumpAndSettle();

      expect(find.text('Butlerly'), findsOneWidget);
      expect(
        find.text('YOUR MONEY. YOUR DEVICE. YOUR CONTROL.'),
        findsOneWidget,
      );
      expect(find.text('Good afternoon'), findsOneWidget);
      expect(find.text('Sep 2026'), findsOneWidget);
      expect(
        find.text("Your financial data for September 2026."),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home-month-selector')), findsOneWidget);

      final headerContent = find.byKey(const ValueKey('home-header-content'));
      final monthSurface = find.descendant(
        of: find.byKey(const Key('home-month-selector')),
        matching: find.byType(Ink),
      );
      final monthDecoration =
          tester.widget<Ink>(monthSurface).decoration! as BoxDecoration;
      expect(monthDecoration.color, Colors.transparent);
      expect(monthDecoration.border, isNotNull);
      final monthButton = tester.widget<TextButton>(
        find.byKey(const Key('home-month-selector')),
      );
      expect(
        monthButton.style?.foregroundColor?.resolve({}),
        AppTheme.light.extension<ButlerlySemanticColors>()!.secondaryText,
      );
      expect(
        tester.getTopRight(find.byKey(const ValueKey('page-context-help'))).dx,
        closeTo(tester.getTopRight(headerContent).dx, 0.01),
      );
      final helpVisual = find.byKey(const ValueKey('page-context-help-visual'));
      expect(
        tester
                .getTopRight(find.byKey(const ValueKey('home-header-surface')))
                .dx -
            tester.getTopRight(helpVisual).dx,
        closeTo(
          ButlerlySize.contentGutter + (ButlerlySize.minimumTarget - 32) / 2,
          0.01,
        ),
      );
      final brand = find.text('Butlerly');
      final brandIcon = find.descendant(
        of: find.byKey(const ValueKey('home-header-context')),
        matching: find.byType(ButlerlyBrandIcon),
      );
      expect(brandIcon, findsOneWidget);
      expect(tester.widget<ButlerlyBrandIcon>(brandIcon).size, 28);
      expect(
        tester.getCenter(brandIcon).dy,
        closeTo(tester.getCenter(brand).dy, 1.0),
        reason: 'The brand mark should be vertically centered with the name',
      );
      expect(
        tester.getRect(brandIcon).right,
        lessThan(tester.getRect(brand).left),
      );
      final brandTagline = find.byKey(const ValueKey('home-brand-tagline'));
      final greeting = find.byKey(const ValueKey('home-greeting'));
      final intro = find.byKey(const ValueKey('home-intro'));
      expect(tester.widget<Text>(brand).style?.fontSize, 24);
      final taglineText = tester.widget<Text>(brandTagline);
      expect(taglineText.style?.fontSize, 14);
      expect(taglineText.style?.color, const Color(0xFF784B0B));
      expect(
        taglineText.style?.fontFamily,
        ButlerlyTypography.editorialFontFamily,
      );
      expect(
        taglineText.style?.fontFamilyFallback,
        ButlerlyTypography.editorialFontFallback,
      );
      expect(taglineText.maxLines, 1);
      expect(taglineText.softWrap, isFalse);
      final taglineLineHeight =
          taglineText.style!.fontSize! * taglineText.style!.height!;
      expect(
        tester.getSize(brandTagline).height,
        closeTo(taglineLineHeight, 1.0),
        reason: 'The device tagline should occupy one visual line',
      );
      final topRow = find.byKey(const ValueKey('home-brand-month-help-row'));
      final headerSurface = find.byKey(const ValueKey('home-header-surface'));
      expect(tester.getSize(topRow).height, ButlerlySize.pageToolbarHeight);
      expect(
        tester.getCenter(find.byKey(const ValueKey('page-context-help'))).dy -
            tester.getTopLeft(headerSurface).dy,
        closeTo(ButlerlySize.pageToolbarHeight / 2, 0.01),
      );
      expect(
        tester.getTopLeft(brandTagline).dy,
        closeTo(tester.getBottomLeft(topRow).dy, 1.0),
      );
      expect(
        tester.getCenter(monthSurface).dy,
        closeTo(tester.getCenter(brandIcon).dy, 1.1),
      );
      expect(tester.widget<Text>(greeting).style?.fontSize, 20);
      expect(tester.widget<Text>(intro).style?.fontSize, 14);
      expect(
        tester.getTopLeft(intro).dy - tester.getBottomLeft(greeting).dy,
        closeTo(ButlerlySpacing.micro, 0.01),
      );

      final initialHeaderTop = tester.getTopLeft(find.text('Butlerly')).dy;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -260));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('Butlerly')).dy,
        closeTo(initialHeaderTop, 0.1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home header follows the readable card width on wide layouts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(router));
    await tester.pumpAndSettle();

    final summaryCard = find.byKey(const ValueKey('home-summary-card'));
    expect(
      tester.getTopRight(find.byKey(const ValueKey('page-context-help'))).dx,
      closeTo(tester.getTopRight(summaryCard).dx, 0.01),
    );
  });

  testWidgets(
    'Home lets an oversized narrow accessibility header scroll away',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(_testApp(router));
      await tester.pumpAndSettle();

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final header = scrollView.slivers
          .whereType<SliverPersistentHeader>()
          .single;
      expect(header.pinned, isFalse);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('home-summary-card')),
        400,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home period introduction is localized outside English', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(router, locale: const Locale('es')));
    await tester.pumpAndSettle();

    expect(
      find.text('Tus datos financieros de septiembre de 2026.'),
      findsOneWidget,
    );
    expect(find.text("Your financial data for September 2026."), findsNothing);
  });

  testWidgets('Home keeps all dashboard cards when there is no activity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(router));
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
    expect(find.byKey(const Key('home-category-view-all')), findsOneWidget);
    expect(find.byKey(const Key('home-recent-view-all')), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz_rounded), findsNWidgets(4));
    expect(find.byKey(const Key('home-notification-action')), findsNothing);
  });

  testWidgets('Empty Spending Trend fills the Home content width', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in [const Size(390, 844), const Size(900, 1000)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(_testApp(router));
      await tester.pumpAndSettle();

      final trend = find.byKey(const ValueKey('home-trend-card'));
      final content = find.byKey(const ValueKey('home-page-content'));
      expect(trend, findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-spending-trend-chart')),
        findsNothing,
      );
      expect(
        tester.getRect(trend).width,
        closeTo(tester.getRect(content).width, 0.01),
        reason: 'The empty trend must use full width at ${size.width}px',
      );
      expect(
        tester.getTopLeft(trend).dx,
        closeTo(tester.getTopLeft(content).dx, 0.01),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Compact Monthly Summary has four tiles in a two-by-two grid', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.platformDispatcher.textScaleFactorTestValue = 1.2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_testApp(router));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('home-summary-card')),
      200,
    );
    await tester.pumpAndSettle();

    final spending = find.byKey(const ValueKey('home-summary-inner-spending'));
    final transactions = find.byKey(
      const ValueKey('home-summary-inner-transactions'),
    );
    final income = find.byKey(const ValueKey('home-summary-inner-income'));
    final net = find.byKey(const ValueKey('home-summary-inner-net-position'));
    expect(spending, findsOneWidget);
    expect(transactions, findsOneWidget);
    expect(income, findsOneWidget);
    expect(net, findsOneWidget);

    for (final metric in [spending, transactions, income, net]) {
      final container = tester.widget<Container>(
        find.descendant(of: metric, matching: find.byType(Container)).first,
      );
      final decoration = container.decoration! as BoxDecoration;
      final neutral = Theme.of(
        tester.element(metric),
      ).extension<ButlerlySemanticColors>()!.subtleSurface;
      expect(decoration.color, neutral);
    }

    expect(
      tester.getTopLeft(spending).dy,
      closeTo(tester.getTopLeft(transactions).dy, 1),
    );
    expect(tester.getTopLeft(income).dy, closeTo(tester.getTopLeft(net).dy, 1));
    final firstRowBottom = [
      tester.getBottomLeft(spending).dy,
      tester.getBottomLeft(transactions).dy,
    ]..sort();
    expect(
      tester.getTopLeft(income).dy - firstRowBottom.last,
      closeTo(ButlerlySpacing.micro, 0.01),
    );
    expect(
      tester.getTopLeft(transactions).dx - tester.getTopRight(spending).dx,
      closeTo(ButlerlySpacing.micro, 0.01),
    );
    expect(
      tester.getTopLeft(net).dx - tester.getTopRight(income).dx,
      closeTo(ButlerlySpacing.micro, 0.01),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home intro stays within an Android phone header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(router));
    await tester.pumpAndSettle();

    expect(
      find.text('Your financial data for September 2026.'),
      findsOneWidget,
    );
    final intro = find.byKey(const ValueKey('home-intro'));
    final header = find.byKey(const ValueKey('home-header-content'));
    expect(
      tester.getBottomLeft(intro).dy,
      lessThanOrEqualTo(tester.getBottomLeft(header).dy + 0.01),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Compact monthly summary removes only its outer card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(_testApp(router, theme: theme));
      await tester.pumpAndSettle();

      final section = find.byKey(const ValueKey('home-summary-card'));
      expect(section, findsOneWidget);
      expect(tester.widget<Semantics>(section).container, isTrue);
      expect(
        tester.getTopLeft(section).dx,
        closeTo(ButlerlySpacing.pagePadding, 0.01),
      );
      expect(
        find.descendant(of: section, matching: find.byType(ButlerlyCard)),
        findsNothing,
      );
      final spending = find.byKey(
        const ValueKey('home-summary-inner-spending'),
      );
      final transactions = find.byKey(
        const ValueKey('home-summary-inner-transactions'),
      );
      final income = find.byKey(const ValueKey('home-summary-inner-income'));
      final net = find.byKey(const ValueKey('home-summary-inner-net-position'));
      expect(
        tester.getTopLeft(spending).dx,
        closeTo(tester.getTopLeft(section).dx, 0.01),
      );
      expect(
        tester.getTopRight(transactions).dx,
        closeTo(tester.getTopRight(section).dx, 0.01),
      );
      expect(
        tester.getTopLeft(income).dx,
        closeTo(tester.getTopLeft(section).dx, 0.01),
      );
      expect(
        tester.getTopRight(net).dx,
        closeTo(tester.getTopRight(section).dx, 0.01),
      );
      for (final metric in [spending, transactions, income, net]) {
        final comparison = find.descendant(
          of: metric,
          matching: find.text('N/A'),
        );
        expect(comparison, findsOneWidget);
        expect(tester.widget<Text>(comparison).maxLines, isNull);
        expect(tester.widget<Text>(comparison).softWrap, isTrue);
        expect(
          find.ancestor(of: comparison, matching: find.byType(FittedBox)),
          findsNothing,
        );
        expect(
          find.descendant(
            of: metric,
            matching: find.textContaining('Previous period:'),
          ),
          findsNothing,
        );
      }
      final title = find.text('Monthly summary');
      final subtitle = find.text('vs previous period');
      final summaryTitle = tester.widget<Text>(title);
      expect(summaryTitle.style?.fontSize, 18);
      expect(
        tester.getTopLeft(title).dx,
        closeTo(tester.getTopLeft(section).dx, 0.01),
        reason: 'Compact summary title must align with the page content edge',
      );
      expect(
        tester.getTopLeft(subtitle).dx,
        closeTo(tester.getTopLeft(section).dx, 0.01),
      );
    }
  });

  testWidgets('Medium and Wide monthly summary retain the outer card', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in const [
      Size(900, 1000),
      Size(834, 600),
      Size(1024, 900),
    ]) {
      tester.view.physicalSize = size;
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(_testApp(router, theme: theme));
        await tester.pumpAndSettle();

        final summary = tester.widget<ButlerlyCard>(
          find.byKey(const ValueKey('home-summary-card')),
        );
        expect(summary.color, isNull, reason: '$size');
        expect(
          theme.cardTheme.color,
          theme.extension<ButlerlySemanticColors>()!.cardSurface,
        );
        final spending = find.byKey(
          const ValueKey('home-summary-inner-spending'),
        );
        final transactions = find.byKey(
          const ValueKey('home-summary-inner-transactions'),
        );
        final income = find.byKey(const ValueKey('home-summary-inner-income'));
        final net = find.byKey(
          const ValueKey('home-summary-inner-net-position'),
        );
        expect(
          tester.getTopLeft(transactions).dx - tester.getTopRight(spending).dx,
          closeTo(ButlerlySpacing.compact, 0.01),
          reason: '$size',
        );
        expect(
          tester.getTopLeft(income).dx - tester.getTopRight(transactions).dx,
          closeTo(ButlerlySpacing.compact, 0.01),
          reason: '$size',
        );
        expect(
          tester.getTopLeft(net).dx - tester.getTopRight(income).dx,
          closeTo(ButlerlySpacing.compact, 0.01),
          reason: '$size',
        );
      }
    }
  });

  testWidgets('Home header and outer canvas share page color in both themes', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(_testApp(router, theme: theme));
      await tester.pumpAndSettle();

      final pageColor = theme.extension<ButlerlySemanticColors>()!.background;
      final header = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('home-header-surface')),
      );
      final canvas = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('home-page-canvas')),
      );
      expect(header.color, pageColor);
      expect(canvas.color, pageColor);
    }
  });

  testWidgets('Home card titles share the canonical top inset', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(router));
    await tester.pumpAndSettle();

    for (final entry in const [
      (card: 'home-summary-card', title: 'Monthly summary'),
      (card: 'home-trend-card', title: 'Spending trend'),
      (card: 'home-category-card', title: 'Top categories'),
      (card: 'home-attention-card', title: 'Needs attention'),
      (card: 'home-recent-card', title: 'Recent transactions'),
      (card: 'home-insight-card', title: 'Insights'),
    ]) {
      final card = find.byKey(ValueKey(entry.card));
      final title = find.descendant(of: card, matching: find.text(entry.title));
      expect(card, findsOneWidget);
      expect(title, findsOneWidget);
      expect(
        tester.getTopLeft(title).dy - tester.getTopLeft(card).dy,
        closeTo(
          entry.card == 'home-summary-card'
              ? ButlerlySpacing.none
              : ButlerlySpacing.cardPadding,
          1.0,
        ),
        reason: '${entry.title} should use the canonical section top inset',
      );
    }
  });

  testWidgets('Home card ellipsis actions keep their visible glyph aligned', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(router));
    await tester.pumpAndSettle();

    for (final entry in const [
      (
        card: 'home-category-card',
        title: 'Top categories',
        action: 'home-category-view-all',
      ),
      (
        card: 'home-attention-card',
        title: 'Needs attention',
        action: 'home-attention-view-all',
      ),
      (
        card: 'home-recent-card',
        title: 'Recent transactions',
        action: 'home-recent-view-all',
      ),
      (
        card: 'home-insight-card',
        title: 'Insights',
        action: 'home-insight-view-all',
      ),
    ]) {
      final card = find.byKey(ValueKey(entry.card));
      final title = find.descendant(of: card, matching: find.text(entry.title));
      final action = find.descendant(
        of: card,
        matching: find.byKey(ValueKey(entry.action)),
      );
      final glyph = find.descendant(
        of: action,
        matching: find.byIcon(Icons.more_horiz_rounded),
      );
      expect(title, findsOneWidget);
      expect(action, findsOneWidget);
      expect(glyph, findsOneWidget);
      expect(tester.getSize(action).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(action).height, greaterThanOrEqualTo(44));
      final actionButton = tester.widget<TextButton>(action);
      expect(
        actionButton.style?.backgroundColor?.resolve({}),
        Colors.transparent,
      );
      expect(
        actionButton.style?.backgroundColor?.resolve({WidgetState.disabled}),
        Colors.transparent,
      );
      expect(actionButton.style?.side?.resolve({}), BorderSide.none);
      final titleParagraph = tester.renderObject<RenderParagraph>(title);
      final titleLine = titleParagraph
          .getBoxesForSelection(
            TextSelection(
              baseOffset: 0,
              extentOffset: titleParagraph.text.toPlainText().length,
            ),
          )
          .first
          .toRect();
      expect(
        (tester.getCenter(glyph).dy -
                titleParagraph.localToGlobal(titleLine.center).dy)
            .abs(),
        lessThan(3),
      );
    }
  });

  testWidgets('Home Recent ellipsis keeps the selected month in Search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(router));
    await tester.pumpAndSettle();

    final recentViewAll = find.byKey(const Key('home-recent-view-all'));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    final action = find.bySemanticsLabel('View all transactions');
    expect(action, findsOneWidget);
    final node = tester.getSemantics(action);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(recentViewAll, findsOneWidget);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pumpAndSettle();

    final uri = Uri.parse(
      tester.widget<Text>(find.byKey(const Key('search-uri'))).data!,
    );
    expect(uri.path, '/search');
    expect(uri.queryParameters['from'], '2026-09-01');
    expect(uri.queryParameters['to'], '2026-09-14');
    expect(uri.queryParameters['timeZoneId'], 'UTC');
    expect(uri.queryParameters['includeUndated'], isNull);
  });

  testWidgets(
    'Device and desktop Spending Trend share selected accent and disabled gray',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final months = [DateTime(2026, 6), DateTime(2026, 7), DateTime(2026, 8)];
      const activeMonth = 8;
      final appearances = [
        for (final colorTheme in ButlerlyColorTheme.values) ...[
          AppTheme.lightFor(colorTheme),
          AppTheme.darkFor(colorTheme),
          AppTheme.navyFor(colorTheme),
        ],
      ];

      for (final theme in appearances) {
        final device = homeSpendingTrendForTest([
          for (final month in months)
            (month: month, value: 42.0, selected: month.month == activeMonth),
        ]);
        final desktop = desktopHomeSpendingTrendForTest(
          points: [
            for (final month in months)
              MonthlySpendingTrendPoint(month: month, spending: _trendMetric()),
          ],
          selectedMonth: months.last,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    SizedBox(width: 760, child: device),
                    SizedBox(width: 760, child: desktop),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final semantic = theme.extension<ButlerlySemanticColors>()!;
        for (final month in [6, 7, 8]) {
          final selected = month == activeMonth;
          final expected = ButlerlySpendingTrendColors.bar(
            tester.element(
              find.byKey(ValueKey('home-spending-trend-bar-2026-$month')),
            ),
            selected: selected,
          );
          expect(
            expected,
            selected
                ? semantic.interactive
                : semantic.tertiaryText.withValues(alpha: 0.55),
          );
          final deviceBar = tester.widget<DecoratedBox>(
            find.byKey(ValueKey('home-spending-trend-bar-2026-$month')),
          );
          final desktopBar = tester.widget<Container>(
            find.byKey(ValueKey('desktop-home-trend-bar-2026-$month')),
          );
          expect((deviceBar.decoration as BoxDecoration).color, expected);
          expect((desktopBar.decoration as BoxDecoration).color, expected);

          final expectedLabel = selected
              ? semantic.interactive
              : semantic.tertiaryText;
          final deviceLabel = tester.widget<Text>(
            find.byKey(ValueKey('home-spending-trend-label-2026-$month')),
          );
          expect(deviceLabel.style?.color, expectedLabel);
          final desktopLabel = tester.widget<Text>(
            find.byKey(ValueKey('desktop-home-trend-label-2026-$month')),
          );
          expect(desktopLabel.style?.color, expectedLabel);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Home spending trend grid uses the bar baseline', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: homeSpendingTrendForTest([
            (month: DateTime(2026, 6), value: 20, selected: false),
            (month: DateTime(2026, 7), value: 32, selected: false),
            (month: DateTime(2026, 8), value: 42, selected: true),
            (month: DateTime(2026, 9), value: 28, selected: false),
            (month: DateTime(2026, 10), value: 18, selected: false),
            (month: DateTime(2026, 11), value: 36, selected: false),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final plot = find.byKey(const ValueKey('home-spending-trend-plot'));
    final chart = find.byKey(const ValueKey('home-spending-trend-chart'));
    final amount = find.text(r'$42.00');
    expect(chart, findsOneWidget);
    expect(tester.getSize(chart).height, closeTo(112, 0.1));
    if (amount.evaluate().isNotEmpty) {
      expect(tester.widget<Text>(amount).style?.fontSize, 24);
    }
    final baseline = find.byKey(
      const ValueKey('home-spending-trend-grid-line-4'),
    );
    final selectedBar = find.byKey(
      const ValueKey('home-spending-trend-bar-2026-8'),
    );
    expect(plot, findsOneWidget);
    expect(baseline, findsOneWidget);
    expect(selectedBar, findsOneWidget);
    expect(
      find.byKey(const ValueKey('home-spending-trend-axis-label-0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-spending-trend-axis-label-4')),
      findsOneWidget,
    );
    for (final month in [6, 7, 8, 9, 10, 11]) {
      expect(
        find.byKey(ValueKey('home-spending-trend-bar-2026-$month')),
        findsOneWidget,
      );
    }
    expect(
      tester.getBottomLeft(baseline).dy,
      closeTo(tester.getBottomLeft(plot).dy, 0.01),
    );
    expect(
      tester.getBottomLeft(selectedBar).dy,
      closeTo(tester.getBottomLeft(plot).dy, 0.01),
    );
    for (final month in [6, 8, 11]) {
      final barCenter = tester.getCenter(
        find.byKey(ValueKey('home-spending-trend-bar-2026-$month')),
      );
      final labelCenter = tester.getCenter(
        find.byKey(ValueKey('home-spending-trend-label-2026-$month')),
      );
      expect((barCenter.dx - labelCenter.dx).abs(), lessThan(1.0));
    }
  });

  testWidgets(
    'Home keeps available spending amounts when one trend month lacks FX data',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: homeSpendingTrendForTest(
              [
                (month: DateTime(2026, 6), value: 20, selected: false),
                (month: DateTime(2026, 7), value: 32, selected: false),
                (month: DateTime(2026, 8), value: 42, selected: true),
                (month: DateTime(2026, 9), value: 28, selected: false),
              ],
              unavailableMonths: [DateTime(2026, 7)],
              selectedMetric: _trendMetric(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('home-spending-trend-chart')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Some spending trend values are unavailable because currency normalization is missing.',
        ),
        findsOneWidget,
      );
      expect(find.text(r'$42.00'), findsOneWidget);
      expect(find.text(r'$0.00'), findsNothing);
      final unavailableBar = find.byKey(
        const ValueKey('home-spending-trend-bar-2026-7'),
      );
      expect(unavailableBar, findsOneWidget);
      expect(tester.getSize(unavailableBar).height, greaterThan(0));
      expect(find.byTooltip('July 2026, Not available'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-spending-trend-chart')),
          matching: find.byIcon(Icons.help_outline),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-spending-trend-chart')),
          matching: find.byIcon(Icons.remove),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home marks a missing trend result as unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: homeSpendingTrendForTest(
            [
              (month: DateTime(2026, 6), value: 20, selected: false),
              (month: DateTime(2026, 7), value: 32, selected: false),
              (month: DateTime(2026, 8), value: 42, selected: true),
            ],
            missingMonths: [DateTime(2026, 7)],
            selectedMetric: _trendMetric(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Some spending trend values are unavailable because currency normalization is missing.',
      ),
      findsOneWidget,
    );
    expect(find.text(r'$42.00'), findsOneWidget);
    expect(find.text(r'$0.00'), findsNothing);
    final missingBar = find.byKey(
      const ValueKey('home-spending-trend-bar-2026-7'),
    );
    expect(missingBar, findsOneWidget);
    expect(tester.getSize(missingBar).height, greaterThan(0));
    expect(find.byTooltip('July 2026, Not available'), findsOneWidget);
    expect(find.text('No spending in this period'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home trend unavailable values remain explicit across locales and themes',
    (tester) async {
      for (final locale in [
        const Locale('en'),
        const Locale('zh', 'CN'),
        const Locale('es'),
      ]) {
        for (final theme in [AppTheme.light, AppTheme.dark]) {
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              theme: theme,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: homeSpendingTrendForTest(
                  [
                    (month: DateTime(2026, 7), value: 12, selected: false),
                    (month: DateTime(2026, 8), value: 42, selected: true),
                  ],
                  unavailableMonths: [DateTime(2026, 7)],
                  selectedMetric: _trendMetric(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final localized = AppLocalizations(locale);
          expect(
            find.text(localized.text('spendingTrendPartial')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('home-spending-trend-chart')),
            findsOneWidget,
          );
          final chart = find.byKey(const ValueKey('home-spending-trend-chart'));
          final chartContext = tester.element(chart);
          expect(
            find.text(localizedCompactMoney(chartContext, '42', 'USD')),
            findsOneWidget,
          );
          expect(
            find.text(localizedCompactMoney(chartContext, '0', 'USD')),
            findsNothing,
          );
          expect(
            find.byTooltip(
              '${DateFormat.yMMMM(locale.toLanguageTag()).format(DateTime(2026, 7))}, ${localized.text('notAvailable')}',
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('home-spending-trend-chart')),
              matching: find.byIcon(Icons.help_outline),
            ),
            findsNothing,
          );
          expect(
            tester
                .getSize(
                  find.byKey(const ValueKey('home-spending-trend-bar-2026-7')),
                )
                .height,
            greaterThan(0),
          );
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets('Device spending trend shows thousands as lowercase k', (
    tester,
  ) async {
    for (final locale in [
      const Locale('en'),
      const Locale('zh', 'CN'),
      const Locale('es'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          theme: AppTheme.light,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: homeSpendingTrendForTest([
              (month: DateTime(2026, 6), value: 2400, selected: false),
              (month: DateTime(2026, 7), value: 3800, selected: true),
              (month: DateTime(2026, 8), value: 1200, selected: false),
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const expectedLabels = ['4k', '3k', '2k', '1k', '0'];
      for (var index = 0; index < expectedLabels.length; index++) {
        final axisLabel = tester.widget<Text>(
          find.byKey(ValueKey('home-spending-trend-axis-label-$index')),
        );
        expect(axisLabel.data, expectedLabels[index]);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Home trend range selector changes only trend points and keeps Home month',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_testApp(router));
      await tester.pumpAndSettle();
      expect(find.byType(ButlerlyCompactSelector), findsNWidgets(2));
      final monthSelector = find.byKey(const Key('home-month-selector'));
      final trendSelector = find.byKey(const Key('home-trend-range-selector'));
      expect(tester.getSize(monthSelector).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(monthSelector).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(trendSelector).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(trendSelector).width, greaterThanOrEqualTo(44));
      expect(
        tester.getSize(monthSelector).height,
        closeTo(tester.getSize(trendSelector).height, 0.1),
      );
      final monthSurface = find.descendant(
        of: monthSelector,
        matching: find.byType(Ink),
      );
      final trendSurface = find.descendant(
        of: trendSelector,
        matching: find.byType(Ink),
      );
      expect(monthSurface, findsOneWidget);
      expect(trendSurface, findsOneWidget);
      final monthDecoration =
          tester.widget<Ink>(monthSurface).decoration! as BoxDecoration;
      final trendDecoration =
          tester.widget<Ink>(trendSurface).decoration! as BoxDecoration;
      expect(monthDecoration.color, Colors.transparent);
      expect(trendDecoration.color, Colors.transparent);
      final monthButton = tester.widget<TextButton>(monthSelector);
      final trendButton = tester.widget<TextButton>(trendSelector);
      expect(
        monthButton.style?.foregroundColor?.resolve({}),
        AppTheme.light.extension<ButlerlySemanticColors>()!.secondaryText,
      );
      expect(
        trendButton.style?.foregroundColor?.resolve({}),
        monthButton.style?.foregroundColor?.resolve({}),
      );
      expect(
        monthButton.style?.backgroundColor?.resolve({}),
        Colors.transparent,
      );
      expect(
        trendButton.style?.backgroundColor?.resolve({}),
        Colors.transparent,
      );
      expect(tester.getSize(monthSurface).height, lessThan(44));
      expect(tester.getSize(trendSurface).height, lessThan(44));
      expect(
        tester.getSize(trendSurface).height,
        lessThanOrEqualTo(tester.getSize(monthSurface).height),
      );

      final headerTitle = find.descendant(
        of: find.byKey(const ValueKey('home-header-context')),
        matching: find.text('Butlerly'),
      );
      final trendTitle = find.descendant(
        of: find.byKey(const ValueKey('home-trend-card')),
        matching: find.text('Spending trend'),
      );
      expect(headerTitle, findsOneWidget);
      expect(trendTitle, findsOneWidget);
      await tester.ensureVisible(trendSelector);
      await tester.pumpAndSettle();
      final surfaceRect = tester.getRect(trendSurface);
      final selectorRect = tester.getRect(trendSelector);
      expect(surfaceRect.top, greaterThanOrEqualTo(selectorRect.top));
      expect(surfaceRect.bottom, lessThanOrEqualTo(selectorRect.bottom));
      await tester.tapAt(Offset(surfaceRect.center.dx, surfaceRect.top + 1));
      await tester.pumpAndSettle();

      expect(find.text('Last 3 months'), findsOneWidget);
      expect(find.text('Last 6 months'), findsWidgets);
      expect(find.text('Last 12 months'), findsOneWidget);
      await tester.tap(find.text('Last 3 months'));
      await tester.pumpAndSettle();

      expect(find.text('Sep 2026'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-trend-range-selector')),
        findsOneWidget,
      );

      await tester.tap(trendSelector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last 12 months'));
      await tester.pumpAndSettle();

      await tester.tap(trendSelector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last 6 months').last);
      await tester.pumpAndSettle();
      expect(find.text('Sep 2026'), findsOneWidget);
    },
  );

  testWidgets('Home spending trend uses a readable four-step currency scale', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: homeSpendingTrendForTest([
            (month: DateTime(2026, 6), value: 3300, selected: false),
            (month: DateTime(2026, 7), value: 2400, selected: false),
            (month: DateTime(2026, 8), value: 1800, selected: true),
            (month: DateTime(2026, 9), value: 1200, selected: false),
            (month: DateTime(2026, 10), value: 600, selected: false),
            (month: DateTime(2026, 11), value: 300, selected: false),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('4k'), findsOneWidget);
    expect(find.text('3k'), findsOneWidget);
    expect(find.text('2k'), findsOneWidget);
    expect(find.text('1k'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('Home spending trend uses the spending comparison', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: homeSpendingTrendForTest(
            [
              (month: DateTime(2026, 6), value: 20, selected: false),
              (month: DateTime(2026, 7), value: 32, selected: false),
              (month: DateTime(2026, 8), value: 42, selected: true),
              (month: DateTime(2026, 9), value: 28, selected: false),
              (month: DateTime(2026, 10), value: 18, selected: false),
              (month: DateTime(2026, 11), value: 36, selected: false),
            ],
            comparison: AnalysisComparison(
              currentValue: DecimalValue.parse('12'),
              baselineValue: DecimalValue.parse('10'),
              absoluteChange: DecimalValue.parse('2'),
              percentageChange: DecimalValue.parse('20'),
              availability: AnalysisDataAvailability.sufficient,
            ),
            selectedMetric: _trendMetric(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('↑ 20% vs. last month'), findsOneWidget);
  });

  testWidgets('Home distinguishes an unavailable trend from empty history', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: homeSpendingTrendForTest(const [], unavailable: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Local calculations could not be completed. No records were changed.',
      ),
      findsOneWidget,
    );
    expect(find.text('More activity is needed to show a trend.'), findsNothing);
  });

  testWidgets(
    'Home keeps essential header text readable at 3x accessibility scale',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.platformDispatcher.textScaleFactorTestValue = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(_testApp(router));
      await tester.pumpAndSettle();

      final brand = tester.widget<Text>(find.text('Butlerly'));
      final greeting = tester.widget<Text>(find.text('Good afternoon'));
      final intro = tester.widget<Text>(
        find.text("Your financial data for September 2026."),
      );
      final month = tester.widget<Text>(find.text('Sep 2026'));
      for (final text in [brand, greeting, intro, month]) {
        expect(text.overflow, isNot(TextOverflow.ellipsis));
      }
      expect(find.byKey(const Key('home-month-selector')), findsOneWidget);
      final monthSelector = find.byKey(const Key('home-month-selector'));
      expect(tester.getSize(monthSelector).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(monthSelector).height, greaterThanOrEqualTo(44));
      final monthSurface = find.descendant(
        of: monthSelector,
        matching: find.byType(Ink),
      );
      expect(tester.getSize(monthSurface).height, greaterThanOrEqualTo(44));
      final headerContent = find.byKey(const ValueKey('home-header-content'));
      expect(
        tester.getTopRight(find.byKey(const ValueKey('page-context-help'))).dx,
        closeTo(tester.getTopRight(headerContent).dx, 0.01),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('home-trend-card')),
        600,
      );
      await tester.pumpAndSettle();
      final trendSelector = find.byKey(
        const ValueKey('home-trend-range-selector'),
      );
      expect(trendSelector, findsOneWidget);
      expect(tester.getSize(trendSelector).height, greaterThanOrEqualTo(44));
      final trendSurface = find.descendant(
        of: trendSelector,
        matching: find.byType(Ink),
      );
      expect(trendSurface, findsOneWidget);
      expect(tester.getSize(trendSurface).height, greaterThanOrEqualTo(44));
      expect(tester.takeException(), isNull);
    },
  );
}

Widget _testApp(GoRouter router, {Locale? locale, ThemeData? theme}) {
  return MaterialApp.router(
    theme: theme ?? AppTheme.light,
    locale: locale,
    routerConfig: router,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
  );
}

AnalysisMetric _trendMetric() => AnalysisMetric(
  id: 'trend-result',
  rule: AnalysisRuleDefinition(
    identity: RuleIdentity('ANL-R098'),
    version: RuleVersion('1.0.0'),
    schemaVersion: '1.0.0',
    type: AnalysisRuleType.metric,
    nameKey: 'analysis.rule.r010.name',
    descriptionKey: 'analysis.rule.r010.description',
    enabled: true,
    status: AnalysisRuleStatus.active,
    period: 'selected_period',
    measure: const RuleMeasure(
      operation: RuleOperation.sum,
      field: 'amount',
      currencyBasis: CurrencyBasis.baseCurrency,
    ),
    grouping: RuleGrouping.none,
    baseline: RuleBaseline.none,
    condition: const RuleCondition(operator: 'none'),
    severity: RuleSeverity.info,
    surface: AnalysisSurface.trends,
    definitionHash: RuleDefinitionHash('c' * 64),
  ),
  context: AnalysisContext(
    period: AnalysisPeriod(
      startDate: '2026-09-01',
      endDate: '2026-09-16',
      timeZoneId: 'UTC',
    ),
    datasetMode: DatasetMode.allEligible,
    currencyBasis: CurrencyBasis.baseCurrency,
    baseCurrency: CurrencyCode('USD'),
  ),
  value: DecimalValue.parse('42'),
  currency: CurrencyCode('USD'),
  calculatedAt: DateTime.utc(2026, 9, 16),
);
