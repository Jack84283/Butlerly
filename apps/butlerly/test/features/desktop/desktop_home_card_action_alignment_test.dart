import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_inner_card.dart';
import 'package:butlerly/design_system/tokens/butlerly_button.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/desktop/presentation/desktop_home_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('en'));
  testWidgets('desktop financial subtitle shows matched month-to-date dates', (
    tester,
  ) async {
    late String subtitle;
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [AppLocalizations.delegate],
        home: Builder(
          builder: (context) {
            subtitle = desktopHomePeriodSubtitle(
              context,
              period: AnalysisPeriod(
                startDate: '2026-11-01',
                endDate: '2026-11-11',
                timeZoneId: 'UTC',
              ),
              baseline: AnalysisPeriod(
                startDate: '2026-10-01',
                endDate: '2026-10-11',
                timeZoneId: 'UTC',
              ),
              monthToDate: true,
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(subtitle, contains('Month to date'));
    expect(subtitle, contains('Nov'));
    expect(subtitle, contains('Oct'));
    expect(subtitle, contains('11'));
  });

  for (final platform in [TargetPlatform.macOS, TargetPlatform.iOS]) {
    final isIPad = platform == TargetPlatform.iOS;
    testWidgets('Home View all actions match Spending trend on $platform', (
      tester,
    ) async {
      tester.view.physicalSize = isIPad
          ? const Size(1366, 1024)
          : const Size(1500, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark.copyWith(platform: platform),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const Scaffold(body: DesktopHomePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final trendCard = find.byKey(const ValueKey('desktop-home-trend-card'));
      final categoryCard = find.byKey(
        const ValueKey('desktop-home-category-card'),
      );
      final recentCard = find.byKey(const ValueKey('desktop-home-recent-card'));
      final month = find.byKey(const ValueKey('desktop-home-trend-months'));
      final viewAll = find.byKey(
        const ValueKey('desktop-home-category-view-all'),
      );
      final recentViewAll = find.byKey(
        const ValueKey('desktop-home-recent-view-all'),
      );
      expect(trendCard, findsOneWidget);
      expect(categoryCard, findsOneWidget);
      expect(month, findsOneWidget);
      expect(viewAll, findsOneWidget);

      final expense = find.byKey(
        const ValueKey('desktop-home-summary-expenses'),
      );
      expect(expense, findsOneWidget);
      final comparison = find.descendant(
        of: expense,
        matching: find.text('N/A'),
      );
      expect(comparison, findsOneWidget);
      expect(tester.widget<Text>(comparison).maxLines, 1);
      expect(
        find.descendant(
          of: expense,
          matching: find.textContaining('Previous period:'),
        ),
        findsNothing,
      );

      expect(
        tester.widget<DropdownButton<int>>(month).alignment,
        AlignmentDirectional.centerEnd,
      );
      double contentInset(Finder card) {
        final inner = find.descendant(
          of: card,
          matching: find.byType(ButlerlyDesktopInnerCard),
        );
        return tester.getTopLeft(inner.first).dy - tester.getTopLeft(card).dy;
      }

      final trendHeader = contentInset(trendCard);
      for (final (card, button) in [
        (categoryCard, viewAll),
        (recentCard, recentViewAll),
      ]) {
        expect(contentInset(card), closeTo(trendHeader, 0.5));
        final action = tester.getRect(button);
        expect(
          action.height,
          closeTo(
            isIPad ? kMinInteractiveDimension : ButlerlyButtonTokens.height,
            0.5,
          ),
        );
        if (isIPad) {
          expect(
            action.width,
            greaterThanOrEqualTo(ButlerlySize.minimumTarget),
          );
        }
        expect(
          action.center.dy - tester.getTopLeft(card).dy,
          closeTo(
            tester.getCenter(month).dy - tester.getTopLeft(trendCard).dy,
            0.5,
          ),
        );
      }

      final trendRight = tester.getRect(trendCard).right;
      final categoryRight = tester.getRect(categoryCard).right;
      expect(
        trendRight - tester.getRect(month).right,
        closeTo(ButlerlyDesktopInnerCard.outerGutter, 1),
      );
      expect(
        categoryRight - tester.getRect(viewAll).right,
        closeTo(ButlerlyDesktopInnerCard.outerGutter, 1),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [1500.0, 850.0, 650.0]) {
    testWidgets('desktop Home uses 12px card gaps at $width', (tester) async {
      tester.view.physicalSize = Size(width, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const Scaffold(body: DesktopHomePage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Rect card(String name) =>
          tester.getRect(find.byKey(ValueKey('desktop-home-$name-card')));
      void verticalGap(Rect above, Rect below) {
        expect(below.top - above.bottom, closeTo(12, 0.5));
      }

      void horizontalGap(Rect left, Rect right) {
        expect(right.left - left.right, closeTo(12, 0.5));
      }

      final summary = card('summary');
      final budgets = card('budgets');
      final trend = card('trend');
      final category = card('category');
      final recent = card('recent');
      final actions = card('action-center');
      final insights = card('insights');

      verticalGap(summary, budgets);
      if (width >= 1000) {
        horizontalGap(budgets, trend);
        horizontalGap(trend, category);
      } else {
        verticalGap(budgets, trend);
        if (width >= 700) {
          horizontalGap(trend, category);
        } else {
          verticalGap(trend, category);
        }
      }
      final breakdownBottom = [
        budgets,
        trend,
        category,
      ].map((rect) => rect.bottom).reduce((a, b) => a > b ? a : b);
      expect(recent.top - breakdownBottom, closeTo(12, 0.5));
      verticalGap(recent, insights);
      if (width >= 700) {
        horizontalGap(insights, actions);
      } else {
        verticalGap(insights, actions);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('desktop Home Help matches standard header edge and Add gap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget app(Widget body) => ProviderScope(
      child: MaterialApp(
        theme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: ButlerlyDesktopHeaderScope(child: Scaffold(body: body)),
      ),
    );

    await tester.pumpWidget(app(const DesktopHomePage()));
    await tester.pumpAndSettle();
    final homeHeader = find.byKey(const ValueKey('desktop-home-header'));
    final homeAdd = find.byKey(const ValueKey('desktop-home-header-add'));
    final homeRefresh = find.byKey(
      const ValueKey('desktop-home-header-refresh'),
    );
    final homeHelp = find.byKey(const ValueKey('page-context-help-visual'));
    expect(homeHeader, findsOneWidget);
    expect(homeAdd, findsOneWidget);
    expect(homeRefresh, findsOneWidget);
    expect(homeHelp, findsOneWidget);
    await tester.tap(homeRefresh);
    await tester.pump();
    expect(tester.takeException(), isNull);
    final homeRightInset =
        tester.getRect(homeHeader).right - tester.getRect(homeHelp).right;
    final homeAddGap =
        tester.getRect(homeHelp).left - tester.getRect(homeAdd).right;

    // Mount a shared ButlerlyPage AppBar at the identical width to compare
    // the visible Help circle against the actual border, not just padding.
    await tester.pumpWidget(
      app(
        const ButlerlyPage(
          title: 'Rules',
          showContextHelp: false,
          actions: [
            ButlerlyHeaderAddButton(
              label: 'Add',
              onPressed: null,
              closeToHelp: true,
            ),
            ButlerlyContextHelpButton(
              articleId: 'ch-16',
              visualGapAfterAdd: ButlerlySpacing.small,
            ),
          ],
          children: [SizedBox(height: 40)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final sharedHelp = find.byKey(const ValueKey('page-context-help-visual'));
    expect(find.byType(SliverAppBar), findsOneWidget);
    expect(sharedHelp, findsOneWidget);
    final sharedRightInset =
        tester.getRect(find.byType(Scaffold).first).right -
        tester.getRect(sharedHelp).right;

    expect(homeAddGap, closeTo(ButlerlySpacing.small, 0.5));
    expect(homeRightInset, closeTo(sharedRightInset, 0.5));
    expect(tester.takeException(), isNull);
  });
}
