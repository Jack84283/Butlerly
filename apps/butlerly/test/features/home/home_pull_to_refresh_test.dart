import 'dart:async';
import 'dart:io';

import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_transaction_item.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/foundation/presentation/home_page.dart';
import 'package:butlerly/features/foundation/presentation/review_page.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _summaryTestFontFamily = 'ButlerlyTestSans';

Future<void> _loadSummaryTestFont() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  final candidates = [
    if (flutterRoot != null)
      '$flutterRoot/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
    '${File(Platform.resolvedExecutable).parent.parent.parent.path}'
        '/artifacts/material_fonts/Roboto-Regular.ttf',
  ];
  String? fontPath;
  for (final candidate in candidates) {
    if (File(candidate).existsSync()) {
      fontPath = candidate;
      break;
    }
  }
  if (fontPath == null) {
    throw StateError('Flutter Roboto test font was not found');
  }
  final bytes = await File(fontPath).readAsBytes();
  final loader = FontLoader(_summaryTestFontFamily)
    ..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(bytes))));
  await loader.load();
}

ThemeData _summaryTestTheme() {
  final base = AppTheme.light;
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: _summaryTestFontFamily),
  );
}

Widget _summaryTestApp(Widget child, {Locale? locale}) => MaterialApp(
  theme: _summaryTestTheme(),
  locale: locale,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ButlerlySize.contentGutter,
      ),
      child: child,
    ),
  ),
);

void main() {
  late _Transactions transactions;
  late _Preferences preferences;
  late _Merchants merchants;
  late _DuplicateGroups duplicateGroups;
  late _Rules rules;
  late FinanceServices finance;

  setUpAll(_loadSummaryTestFont);

  setUp(() async {
    await services.reset();
    HomePage.debugCurrentDate = DateTime(2026, 9, 16, 15);
    transactions = _Transactions();
    preferences = _Preferences();
    merchants = _Merchants();
    duplicateGroups = _DuplicateGroups();
    rules = _Rules([_expenseRule()]);
    finance = FinanceServices(
      transactions,
      _PaymentSources(),
      merchants,
      _Categories(),
      _Tags(),
      _Evidence(),
      preferences,
      duplicateGroups: duplicateGroups,
      analysisRules: rules,
    );
    services.registerSingleton<FinanceServices>(finance);
    final seeded = await finance.createTransaction(
      CreateTransactionCommand(
        id: 'home-refresh-initial',
        provenanceId: 'home-refresh-initial-provenance',
        timing: KnownTransactionTime(DateTime.utc(2026, 9, 15, 12)),
        transactionDate: '2026-09-15',
        money: Money(
          amount: DecimalValue.parse('10.00'),
          currency: CurrencyCode('USD'),
        ),
        direction: TransactionDirection.expense,
        description: 'Initial Home spending',
      ),
    );
    expect(seeded, isA<ApplicationSuccess<TransactionDto>>());
  });

  testWidgets('Home starts master-data loading alongside its overview', (
    tester,
  ) async {
    final readGate = Completer<void>();
    final masterDataStarted = Completer<void>();
    transactions.readGate = readGate.future;
    merchants.onListAll = () {
      if (!masterDataStarted.isCompleted) masterDataStarted.complete();
    };

    await tester.pumpWidget(const _TestApp());
    await tester.pump();

    expect(masterDataStarted.isCompleted, isTrue);
    expect(transactions.queries, isNotEmpty);
    expect(find.text('Loading data…'), findsOneWidget);

    readGate.complete();
    transactions.readGate = null;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home uses the approved card order for useful activity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    final cards = [
      find.byKey(const ValueKey('home-summary-card')),
      find.byKey(const ValueKey('home-trend-card')),
      find.byKey(const ValueKey('home-category-card')),
      find.byKey(const ValueKey('home-attention-card')),
      find.byKey(const ValueKey('home-recent-card')),
      find.byKey(const ValueKey('home-insight-card')),
    ];
    for (final card in cards) {
      expect(card, findsOneWidget);
    }
    final summaryRect = tester.getRect(cards.first);
    expect(summaryRect.left, ButlerlySize.contentGutter);
    expect(summaryRect.right, 390 - ButlerlySize.contentGutter);
    final positions = cards.map((card) => tester.getTopLeft(card).dy).toList();
    expect(positions, orderedEquals([...positions]..sort()));
    expect(find.text('Monthly summary'), findsOneWidget);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Spending trend'), findsOneWidget);
    expect(find.text('Top categories'), findsOneWidget);
    expect(find.text('Savings'), findsNothing);
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('Net cash flow'), findsOneWidget);
    expect(find.text('Recent transactions'), findsOneWidget);
    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Sep 2026'), findsOneWidget);
    expect(
      find.text("Your financial data for September 2026."),
      findsOneWidget,
    );
    expect(find.textContaining('vs previous period'), findsWidgets);
    expect(find.byIcon(Icons.more_horiz_rounded), findsNWidgets(4));
    expect(find.byTooltip('View all categories'), findsOneWidget);
    expect(find.byTooltip('View all transactions'), findsOneWidget);
    expect(find.byTooltip('View all attention items'), findsOneWidget);
    expect(find.byTooltip('View all insights'), findsOneWidget);
    final monthSelector = find.byKey(const Key('home-month-selector'));
    expect(
      tester.getSize(monthSelector).height,
      greaterThanOrEqualTo(ButlerlySize.minimumTarget),
    );
    final monthSurface = find.descendant(
      of: monthSelector,
      matching: find.byType(Ink),
    );
    expect(monthSurface, findsOneWidget);
    expect(
      tester.getSize(monthSurface).height,
      lessThan(ButlerlySize.minimumTarget),
    );
    final monthSurfaceWidget = tester.widget<Ink>(monthSurface);
    expect(monthSurfaceWidget.decoration, isA<BoxDecoration>());
    expect((monthSurfaceWidget.decoration! as BoxDecoration).border, isNotNull);
    final summaryTitle = tester.widget<Text>(find.text('Monthly summary'));
    expect(
      summaryTitle.style?.fontFamily,
      isNot(ButlerlyTypography.editorialFontFamily),
    );
    expect(summaryTitle.style?.fontSize, 18);
    final summaryAmount = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-card')),
        matching: find.text('\$10.00'),
      ),
    );
    expect(
      summaryAmount.style?.fontFamily,
      isNot(ButlerlyTypography.editorialFontFamily),
    );
    expect(summaryAmount.style?.fontSize, 20);
    expect(summaryAmount.style?.fontWeight, FontWeight.w600);
    expect(
      summaryAmount.style?.color,
      AppTheme.light.extension<ButlerlySemanticColors>()!.primaryText,
    );
    expect(find.byKey(const ValueKey('home-attention-card')), findsOneWidget);
    expect(find.text('1 merchant to review'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-insight-card')), findsOneWidget);
    final transactionRow = find.byKey(
      const ValueKey('home-recent-transaction-home-refresh-initial'),
    );
    expect(transactionRow, findsOneWidget);
    final rowPadding = find.descendant(
      of: transactionRow,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Padding &&
            widget.padding ==
                EdgeInsets.fromLTRB(
                  ButlerlyTransactionItemTokens.horizontalInset,
                  ButlerlySpacing.micro,
                  ButlerlyTransactionItemTokens.horizontalInset,
                  ButlerlyTransactionItemTokens.bottomPadding,
                ),
      ),
    );
    expect(rowPadding, findsOneWidget);
    expect(ButlerlySpacing.micro, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home summary and categories follow the selected financial month',
    (tester) async {
      rules.values.addAll([
        _incomeRule(),
        _netCashFlowRule(),
        _transactionCountRule(),
        _categoryRule(),
      ]);
      for (final transaction in [
        CreateTransactionCommand(
          id: 'home-selected-expense-groceries',
          provenanceId: 'home-selected-expense-groceries-provenance',
          timing: KnownTransactionTime(DateTime.utc(2026, 8, 10, 12)),
          transactionDate: '2026-08-10',
          money: Money(
            amount: DecimalValue.parse('25.00'),
            currency: CurrencyCode('USD'),
          ),
          direction: TransactionDirection.expense,
          categoryId: 'groceries',
          description: 'Selected month groceries',
        ),
        CreateTransactionCommand(
          id: 'home-selected-expense-transport',
          provenanceId: 'home-selected-expense-transport-provenance',
          timing: KnownTransactionTime(DateTime.utc(2026, 8, 11, 12)),
          transactionDate: '2026-08-11',
          money: Money(
            amount: DecimalValue.parse('75.00'),
            currency: CurrencyCode('USD'),
          ),
          direction: TransactionDirection.expense,
          categoryId: 'transport',
          description: 'Selected month transport',
        ),
        CreateTransactionCommand(
          id: 'home-selected-income',
          provenanceId: 'home-selected-income-provenance',
          timing: KnownTransactionTime(DateTime.utc(2026, 8, 12, 12)),
          transactionDate: '2026-08-12',
          money: Money(
            amount: DecimalValue.parse('120.00'),
            currency: CurrencyCode('USD'),
          ),
          direction: TransactionDirection.income,
          description: 'Selected month income',
        ),
      ]) {
        final created = await finance.createTransaction(transaction);
        expect(created, isA<ApplicationSuccess<TransactionDto>>());
      }

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const _TestApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-month-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-month-2026-8')));
      await tester.pumpAndSettle();

      final summary = find.byKey(const ValueKey('home-summary-card'));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-metric-spending')),
          matching: find.text(r'$100.00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-metric-income')),
          matching: find.text(r'$120.00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-metric-transactions')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-metric-net-position')),
          matching: find.text(r'$20.00'),
        ),
        findsOneWidget,
      );
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(summary, findsOneWidget);
      expect(find.text(r'$0.00'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home keeps analysis-unavailable distinct from an empty period', (
    tester,
  ) async {
    await services.reset();
    HomePage.debugCurrentDate = DateTime(2026, 10, 16, 15);
    services.registerSingleton<FinanceServices>(
      FinanceServices(
        transactions,
        _PaymentSources(),
        merchants,
        _Categories(),
        _Tags(),
        _Evidence(),
        preferences,
      ),
    );

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    expect(find.text('Analysis is unavailable'), findsOneWidget);
    expect(find.text('Insights are unavailable'), findsOneWidget);
    expect(find.text('Nothing needs your attention'), findsNothing);
    for (final key in const [
      'home-category-view-all',
      'home-insight-view-all',
    ]) {
      expect(tester.widget<TextButton>(find.byKey(Key(key))).onPressed, isNull);
    }
    for (final key in const [
      'home-attention-view-all',
      'home-recent-view-all',
    ]) {
      expect(
        tester.widget<TextButton>(find.byKey(Key(key))).onPressed,
        isNotNull,
      );
    }
    expect(
      find.byKey(const ValueKey('home-empty-transactions-card')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home trend range keeps the other cards visible while loading locally',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const _TestApp());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-category-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-recent-card')), findsOneWidget);

      final trendReadGate = Completer<void>();
      transactions.readGate = trendReadGate.future;
      await tester.tap(find.byKey(const Key('home-trend-range-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last 12 months'));
      await tester.pump();

      expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-category-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-recent-card')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('home-trend-local-loading')),
        findsOneWidget,
      );
      expect(find.text('Sep 2026'), findsOneWidget);

      trendReadGate.complete();
      transactions.readGate = null;
      await tester.pumpAndSettle();

      expect(find.text('Last 12 months'), findsOneWidget);
      for (
        var month = DateTime(2025, 10);
        month.isBefore(DateTime(2026, 10));
        month = DateTime(month.year, month.month + 1)
      ) {
        expect(
          find.byKey(
            ValueKey('home-spending-trend-label-${month.year}-${month.month}'),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('Sep 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home trend does not turn missing FX data into zero spending', (
    tester,
  ) async {
    final foreign = await finance.createTransaction(
      CreateTransactionCommand(
        id: 'home-refresh-missing-fx',
        provenanceId: 'home-refresh-missing-fx-provenance',
        timing: KnownTransactionTime(DateTime.utc(2026, 8, 15, 12)),
        transactionDate: '2026-08-15',
        money: Money(
          amount: DecimalValue.parse('25.00'),
          currency: CurrencyCode('EUR'),
        ),
        direction: TransactionDirection.expense,
        description: 'Unconverted trend spending',
      ),
    );
    expect(foreign, isA<ApplicationSuccess<TransactionDto>>());

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Some spending trend values are unavailable because currency normalization is missing.',
      ),
      findsOneWidget,
    );
    expect(find.text('More activity is needed to show a trend.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home places attention and insight cards around recent activity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    rules.values.add(_homeInsightRule());
    final stored = transactions.values['home-refresh-initial']!;
    transactions.values['home-refresh-initial'] = stored.addReviewIssue(
      ReviewIssue(
        id: ReviewIssueId('home-review-issue'),
        transactionId: stored.id,
        reason: ReviewIssueReason.incomplete,
        createdAt: stored.updatedAt,
      ),
      stored.updatedAt.add(const Duration(seconds: 1)),
    );

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: HomePage()),
        ),
        GoRoute(
          path: '/review',
          builder: (_, state) => Scaffold(
            body: Text(state.uri.toString(), key: const Key('review-uri')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(_RouterTestApp(router: router));
    await tester.pumpAndSettle();

    final cards = [
      find.byKey(const ValueKey('home-summary-card')),
      find.byKey(const ValueKey('home-trend-card')),
      find.byKey(const ValueKey('home-category-card')),
      find.byKey(const ValueKey('home-attention-card')),
      find.byKey(const ValueKey('home-recent-card')),
      find.byKey(const ValueKey('home-insight-card')),
    ];
    for (final card in cards) {
      expect(card, findsOneWidget);
    }
    final insightCard = find.byKey(const ValueKey('home-insight-card'));
    expect(
      find.descendant(
        of: insightCard,
        matching: find.byKey(const ValueKey('home-insight-icon')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: insightCard,
        matching: find.textContaining('Current period:'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: insightCard,
        matching: find.textContaining('Previous period:'),
      ),
      findsNothing,
    );
    final positions = cards.map((card) => tester.getTopLeft(card).dy);
    expect(positions, orderedEquals([...positions]..sort()));

    await tester.ensureVisible(
      find.byKey(const ValueKey('home-attention-card')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-attention-card')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('review-uri'))).data,
      '/review?view=uncategorized&from=2026-09-01&to=2026-09-16&timeZoneId=UTC',
    );
  });

  testWidgets('Home exposes generic review issues in Needs Attention', (
    tester,
  ) async {
    final stored = transactions.values['home-refresh-initial']!;
    final at = stored.updatedAt.add(const Duration(seconds: 1));
    final merchantReviewIssue = stored.reviewIssues.first;
    transactions.values['home-refresh-initial'] = stored
        .resolveReviewIssue(merchantReviewIssue.id, at)
        .assignCategory(CategoryId('category.food'), at)
        .addReviewIssue(
          ReviewIssue(
            id: ReviewIssueId('home-generic-review'),
            transactionId: stored.id,
            reason: ReviewIssueReason.incomplete,
            createdAt: at,
          ),
          at,
        );

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-attention-card')), findsOneWidget);
    expect(find.text('1 item to review'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-attention-card')),
        matching: find.text('Needs review'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Home attention rows open their matching Review datasets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final matching = await finance.createTransaction(
      CreateTransactionCommand(
        id: 'home-attention-matching',
        provenanceId: 'home-attention-matching-provenance',
        timing: KnownTransactionTime(DateTime.utc(2026, 9, 14, 12)),
        transactionDate: '2026-09-15',
        money: Money(
          amount: DecimalValue.parse('10.00'),
          currency: CurrencyCode('USD'),
        ),
        direction: TransactionDirection.expense,
        description: 'Matching Home spending',
      ),
    );
    expect(matching, isA<ApplicationSuccess<TransactionDto>>());
    final initial = transactions.values['home-refresh-initial']!;
    final matchingTransaction = transactions.values['home-attention-matching']!;
    duplicateGroups.values.add(
      DuplicateCandidateGroup(
        id: 'home-attention-duplicate',
        transactionIds: [initial.id, matchingTransaction.id],
        duplicateKey: DuplicateTransactionKey(
          transactionDate: '2026-09-15',
          amount: DecimalValue.parse('10.00'),
          currency: 'USD',
          direction: 'expense',
        ),
        status: DuplicateCandidateGroupStatus.unresolved,
        createdAt: DateTime.utc(2026, 9, 15),
        updatedAt: DateTime.utc(2026, 9, 15),
      ),
    );

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: HomePage()),
        ),
        GoRoute(
          path: '/review',
          builder: (_, state) {
            final parameters = state.uri.queryParameters;
            final from = parameters['from'];
            final to = parameters['to'];
            final timeZoneId = parameters['timeZoneId'];
            final scope = from == null || to == null || timeZoneId == null
                ? const ReviewPeriodScope.invalid()
                : ReviewPeriodScope.fromDateValues(
                    startDate: from,
                    endDate: to,
                    timeZoneId: timeZoneId,
                  );
            final reason = ReviewIssueReason.values
                .where((value) => value.name == parameters['reason'])
                .firstOrNull;
            return Scaffold(
              body: ReviewPage(
                showPossibleDuplicates: parameters['view'] == 'duplicates',
                showUncategorized: parameters['view'] == 'uncategorized',
                showNeedsReview: parameters['view'] == 'needsReview',
                showReviewOverview: parameters['view'] == 'overview',
                reviewScope: scope,
                reviewReason: reason,
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(_RouterTestApp(router: router));
    await tester.pumpAndSettle();

    final uncategorizedRow = find.text('Uncategorised transactions');
    await tester.ensureVisible(
      find.byKey(const ValueKey('home-attention-card')),
    );
    await tester.pumpAndSettle();
    await tester.tap(uncategorizedRow);
    await tester.pumpAndSettle();
    expect(find.text('Initial Home spending'), findsOneWidget);
    expect(find.text('Matching Home spending'), findsOneWidget);

    router.go('/');
    await tester.pumpAndSettle();
    final duplicateRow = find.textContaining('possible duplicate');
    await tester.ensureVisible(
      find.byKey(const ValueKey('home-attention-card')),
    );
    await tester.pumpAndSettle();
    await tester.tap(duplicateRow);
    await tester.pumpAndSettle();
    expect(find.text('Possible duplicate group'), findsOneWidget);
    expect(find.text('Initial Home spending'), findsOneWidget);
    expect(find.text('Matching Home spending'), findsOneWidget);

    router.go('/');
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('home-attention-view-all')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-attention-view-all')));
    await tester.pumpAndSettle();
    expect(find.text('Not categorized'), findsWidgets);
    expect(find.textContaining('Possible duplicates'), findsWidgets);
    expect(find.text('Needs review'), findsWidgets);

    router.go('/');
    await tester.pumpAndSettle();
    final merchantRow = find
        .byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data?.contains('merchant') == true &&
              widget.data?.contains('review') == true,
        )
        .first;
    await tester.ensureVisible(
      find.byKey(const ValueKey('home-attention-card')),
    );
    await tester.pumpAndSettle();
    await tester.tap(merchantRow);
    await tester.pumpAndSettle();
    expect(find.text('Initial Home spending'), findsOneWidget);
    expect(find.text('Matching Home spending'), findsOneWidget);
    expect(find.text('Possible duplicate group'), findsNothing);

    await tester.tap(find.text('Initial Home spending').first);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Dismiss'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Resolve'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Dismiss'));
    await tester.pumpAndSettle();
    expect(
      transactions.values['home-refresh-initial']!.reviewIssues.first.status,
      ReviewIssueStatus.dismissed,
    );
  });

  testWidgets('Home cards remain readable at large text scale', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    // At 3x text scale the pinned header legitimately consumes more vertical
    // space. Scroll the sliver so its lazily-built cards enter the viewport.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-category-card')), findsOneWidget);
    final spending = find.byKey(const ValueKey('home-summary-metric-spending'));
    final transactions = find.byKey(
      const ValueKey('home-summary-metric-transactions'),
    );
    final income = find.byKey(const ValueKey('home-summary-metric-income'));
    final net = find.byKey(const ValueKey('home-summary-metric-net-position'));
    expect(
      tester.getTopLeft(spending).dy,
      closeTo(tester.getTopLeft(transactions).dy, 1),
    );
    expect(tester.getTopLeft(income).dy, closeTo(tester.getTopLeft(net).dy, 1));
    expect(
      tester.getTopLeft(income).dy,
      greaterThan(tester.getTopLeft(spending).dy),
    );
    for (final label in [
      'Expenses',
      'Transactions',
      'Income',
      'Net cash flow',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-card')),
        matching: find.text('\$10.00'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home Summary mirrors desktop metric content and colors', (
    tester,
  ) async {
    await tester.pumpWidget(
      _summaryTestApp(
        homeSummaryForTest(
          AnalysisOverview(
            insightUnavailable: false,
            trend: const [],
            categories: const [],
            qualityCount: 0,
            qualityEvaluated: true,
            qualityLimited: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final entry in [
      (
        'home-summary-inner-spending',
        'Expenses',
        const Color(0xFFA53C45),
        Icons.arrow_downward,
      ),
      (
        'home-summary-inner-transactions',
        'Transactions',
        const Color(0xFF4B5563),
        Icons.receipt_long_outlined,
      ),
      (
        'home-summary-inner-income',
        'Income',
        const Color(0xFF226D48),
        Icons.arrow_upward,
      ),
      (
        'home-summary-inner-net-position',
        'Net cash flow',
        const Color(0xFF2D638F),
        Icons.show_chart,
      ),
    ]) {
      final card = find.byKey(ValueKey(entry.$1));
      expect(card, findsOneWidget);
      final container = tester.widget<Container>(
        find.descendant(of: card, matching: find.byType(Container)).first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(
        decoration.color,
        AppTheme.light.extension<ButlerlySemanticColors>()!.subtleSurface,
      );
      expect(decoration.borderRadius, BorderRadius.circular(16));
      expect(
        find.descendant(of: card, matching: find.text(entry.$2)),
        findsOneWidget,
      );
      final icon = find.descendant(of: card, matching: find.byIcon(entry.$4));
      expect(icon, findsOneWidget);
      expect(
        tester.widget<Icon>(icon).color,
        entry.$3,
      );
      final avatar = find.descendant(
        of: card,
        matching: find.byType(CircleAvatar),
      );
      expect(avatar, findsOneWidget);
      expect(
        tester.widget<CircleAvatar>(avatar).backgroundColor,
        entry.$3.withValues(alpha: .18),
      );
      expect(
        find.descendant(of: card, matching: find.text('N/A')),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Compact summary metrics use the approved V2 geometry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _summaryTestApp(
        homeSummaryForTest(
          AnalysisOverview(
            insightUnavailable: false,
            trend: const [],
            categories: const [],
            qualityCount: 0,
            qualityEvaluated: true,
            qualityLimited: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final entry in const [
      (
        tile: 'home-summary-inner-spending',
        content: 'home-summary-metric-spending',
      ),
      (
        tile: 'home-summary-inner-transactions',
        content: 'home-summary-metric-transactions',
      ),
      (
        tile: 'home-summary-inner-income',
        content: 'home-summary-metric-income',
      ),
      (
        tile: 'home-summary-inner-net-position',
        content: 'home-summary-metric-net-position',
      ),
    ]) {
      final tile = find.byKey(ValueKey(entry.tile));
      final container = tester.widget<Container>(
        find.descendant(of: tile, matching: find.byType(Container)).first,
      );
      expect(
        container.padding,
        const EdgeInsets.fromLTRB(4, 8, 4, ButlerlySpacing.micro),
      );

      final content = tester.widget<Column>(
        find.byKey(ValueKey(entry.content)),
      );
      expect((content.children[1] as SizedBox).height, 4);
      expect((content.children[2] as SizedBox).height, closeTo(18.2, 0.01));
      expect((content.children[3] as SizedBox).height, 0);
      expect(
        (content.children[4] as ConstrainedBox).constraints.minHeight,
        greaterThanOrEqualTo(24),
      );
      expect((content.children[5] as SizedBox).height, 0);

      final comparison = find.descendant(of: tile, matching: find.text('N/A'));
      final text = tester.widget<Text>(comparison);
      expect(text.softWrap, isTrue);
      expect(text.maxLines, isNull);
      expect(text.textAlign, TextAlign.center);
      expect(text.style?.height, 1.25);
      expect(
        find.ancestor(of: comparison, matching: find.byType(FittedBox)),
        findsNothing,
      );
      expect(tester.getSize(comparison).height, greaterThan(10));
    }
    final cardHeights = [
      for (final key in const [
        'home-summary-inner-spending',
        'home-summary-inner-transactions',
        'home-summary-inner-income',
        'home-summary-inner-net-position',
      ])
        tester.getSize(find.byKey(ValueKey(key))).height,
    ];
    expect(cardHeights.toSet(), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Compact summary comparisons wrap naturally in every supported locale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

      final comparison = AnalysisComparison(
        currentValue: DecimalValue.parse('1634.17'),
        baselineValue: DecimalValue.parse('1530'),
        absoluteChange: DecimalValue.parse('104.17'),
        percentageChange: DecimalValue.parse('6.8'),
        availability: AnalysisDataAvailability.sufficient,
      );
      final model = AnalysisOverview(
        spending: _categoryMetric(value: '1634.17'),
        spendingComparison: comparison,
        insightUnavailable: false,
        trend: const [],
        categories: const [],
        qualityCount: 0,
        qualityEvaluated: true,
        qualityLimited: false,
      );

      for (final locale in const [Locale('en'), Locale('zh'), Locale('es')]) {
        await tester.pumpWidget(
          _summaryTestApp(homeSummaryForTest(model), locale: locale),
        );
        await tester.pumpAndSettle();

        final tile = find.byKey(const ValueKey('home-summary-inner-spending'));
        final comparisonText = find
            .descendant(of: tile, matching: find.byType(Text))
            .evaluate()
            .map((element) => element.widget)
            .whereType<Text>()
            .last;
        final comparisonFinder = find.byWidget(comparisonText);
        expect(comparisonText.softWrap, isTrue, reason: '$locale');
        expect(comparisonText.maxLines, isNull, reason: '$locale');
        expect(comparisonText.style?.height, 1.25, reason: '$locale');
        expect(
          tester.getSize(comparisonFinder).height,
          greaterThan(20),
          reason: '$locale comparison should occupy multiple readable lines',
        );
        expect(tester.takeException(), isNull, reason: '$locale');
      }
    },
  );

  testWidgets('Medium summary metrics remain single-line', (tester) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _summaryTestApp(
        homeSummaryForTest(
          AnalysisOverview(
            insightUnavailable: false,
            trend: const [],
            categories: const [],
            qualityCount: 0,
            qualityEvaluated: true,
            qualityLimited: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tile = find.byKey(const ValueKey('home-summary-inner-income'));
    final container = tester.widget<Container>(
      find.descendant(of: tile, matching: find.byType(Container)).first,
    );
    expect(
      container.padding,
      const EdgeInsets.fromLTRB(4, 10, 4, ButlerlySpacing.small),
    );
    final content = tester.widget<Column>(
      find.byKey(const ValueKey('home-summary-metric-income')),
    );
    expect((content.children[1] as SizedBox).height, 6);
    expect((content.children[2] as SizedBox).height, closeTo(20.8, 0.01));
    expect((content.children[3] as SizedBox).height, 4);
    expect((content.children[4] as SizedBox).height, greaterThanOrEqualTo(28));
    expect((content.children[5] as SizedBox).height, 4);
    final comparison = find.descendant(of: tile, matching: find.text('N/A'));
    expect(tester.widget<Text>(comparison).maxLines, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home Summary renders empty sum metrics as zero', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final context = AnalysisContext(
      period: AnalysisPeriod(
        startDate: '2026-09-01',
        endDate: '2026-09-16',
        timeZoneId: 'UTC',
      ),
      datasetMode: DatasetMode.allEligible,
      currencyBasis: CurrencyBasis.baseCurrency,
      baseCurrency: CurrencyCode('USD'),
    );
    final incomeOnly = AnalysisOverview(
      spending: _categoryMetric(
        value: '0',
        availability: AnalysisDataAvailability.empty,
      ),
      income: _categoryMetric(value: '100'),
      savings: AnalysisValue(
        value: DecimalValue.parse('100'),
        currency: CurrencyCode('USD'),
        context: context,
      ),
      savingsRate: DecimalValue.parse('1'),
      net: _categoryMetric(value: '100'),
      insightUnavailable: false,
      trend: const [],
      categories: const [],
      qualityCount: 0,
      qualityEvaluated: true,
      qualityLimited: false,
    );

    await tester.pumpWidget(_summaryTestApp(homeSummaryForTest(incomeOnly)));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-spending')),
        matching: find.text(r'$0.00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-income')),
        matching: find.text(r'$100.00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-net-position')),
        matching: find.text(r'$100.00'),
      ),
      findsOneWidget,
    );
    final expenseOnly = AnalysisOverview(
      spending: _categoryMetric(value: '60'),
      income: _categoryMetric(
        value: '0',
        availability: AnalysisDataAvailability.empty,
      ),
      savings: AnalysisValue(
        value: DecimalValue.parse('-60'),
        currency: CurrencyCode('USD'),
        context: context,
      ),
      savingsRate: null,
      net: _categoryMetric(value: '-60'),
      insightUnavailable: false,
      trend: const [],
      categories: const [],
      qualityCount: 0,
      qualityEvaluated: true,
      qualityLimited: false,
    );
    await tester.pumpWidget(_summaryTestApp(homeSummaryForTest(expenseOnly)));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-income')),
        matching: find.text(r'$0.00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-spending')),
        matching: find.text(r'$60.00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-net-position')),
        matching: find.text(r'-$60.00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-income')),
        matching: find.text('—'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-spending')),
        matching: find.text('—'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-net-position')),
        matching: find.text('—'),
      ),
      findsNothing,
    );
  });

  testWidgets('Home Summary preserves a dash for insufficient metrics', (
    tester,
  ) async {
    final model = AnalysisOverview(
      spending: _categoryMetric(
        availability: AnalysisDataAvailability.insufficient,
      ),
      income: _categoryMetric(
        availability: AnalysisDataAvailability.insufficient,
      ),
      insightUnavailable: false,
      trend: const [],
      categories: const [],
      qualityCount: 0,
      qualityEvaluated: true,
      qualityLimited: true,
    );

    await tester.pumpWidget(_summaryTestApp(homeSummaryForTest(model)));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-spending')),
        matching: find.text('—'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-income')),
        matching: find.text('—'),
      ),
      findsOneWidget,
    );
    expect(find.text(r'$0.00'), findsNothing);
  });

  testWidgets(
    'Home Summary does not render a missing monetary metric as zero',
    (tester) async {
      final model = AnalysisOverview(
        spending: _categoryMetric(
          value: '0',
          availability: AnalysisDataAvailability.empty,
        ),
        income: _categoryMetric(
          value: '0',
          availability: AnalysisDataAvailability.empty,
        ),
        insightUnavailable: false,
        trend: const [],
        categories: const [],
        qualityCount: 0,
        qualityEvaluated: true,
        qualityLimited: true,
      );

      await tester.pumpWidget(_summaryTestApp(homeSummaryForTest(model)));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-metric-spending')),
          matching: find.text(r'$0.00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-metric-income')),
          matching: find.text(r'$0.00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-metric-net-position')),
          matching: find.text('—'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-metric-net-position')),
          matching: find.text(r'$0.00'),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home Summary arranges four metrics in two rows on phones', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _summaryTestApp(
        homeSummaryForTest(
          AnalysisOverview(
            insightUnavailable: false,
            trend: const [],
            categories: const [],
            qualityCount: 0,
            qualityEvaluated: true,
            qualityLimited: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final spending = tester.getTopLeft(
      find.byKey(const ValueKey('home-summary-inner-spending')),
    );
    final transactions = tester.getTopLeft(
      find.byKey(const ValueKey('home-summary-inner-transactions')),
    );
    final income = tester.getTopLeft(
      find.byKey(const ValueKey('home-summary-inner-income')),
    );
    final net = tester.getTopLeft(
      find.byKey(const ValueKey('home-summary-inner-net-position')),
    );
    expect(spending.dy, closeTo(transactions.dy, 1));
    expect(income.dy, closeTo(net.dy, 1));
    expect(income.dy, greaterThan(spending.dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home Summary fits large text and amounts without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      _summaryTestApp(
        homeSummaryForTest(
          AnalysisOverview(
            spending: _categoryMetric(value: '99999999.99'),
            income: _categoryMetric(value: '4150.00'),
            net: _categoryMetric(value: '1809.82'),
            insightUnavailable: false,
            trend: const [],
            categories: const [],
            qualityCount: 0,
            qualityEvaluated: true,
            qualityLimited: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('99,999,999.99'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home Insight preview uses data-driven localized copy', (
    tester,
  ) async {
    final context = AnalysisContext(
      period: AnalysisPeriod(
        startDate: '2026-09-01',
        endDate: '2026-09-16',
        timeZoneId: 'UTC',
      ),
      datasetMode: DatasetMode.allEligible,
      currencyBasis: CurrencyBasis.baseCurrency,
      baseCurrency: CurrencyCode('USD'),
      periodType: 'selected_period',
    );
    final insight = InsightResult(
      outputType: InsightOutputType.pattern,
      rule: _homeInsightRule(grouping: RuleGrouping.category),
      context: context,
      baselineContext: context,
      percentageChange: DecimalValue.parse('28'),
      dimension: 'restaurants',
    );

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
          body: homeInsightForTest(
            insight,
            masterData: const TransactionMasterData(
              categoryNames: {'restaurants': 'Restaurants'},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Spending up 28%'), findsOneWidget);
    expect(
      find.textContaining(
        'Your Restaurants spending is 28% higher than the comparable previous period.',
      ),
      findsOneWidget,
    );
    expect(find.text('analysis.rule.r020.name'), findsNothing);
  });

  testWidgets('Home Insight uses same-period wording for current month', (
    tester,
  ) async {
    await _pumpHomeInsight(tester, 'current_month');

    expect(
      find.text(
        'Your Restaurants spending is 28% higher than the same period last month.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Home Insight uses same-period wording for selected month', (
    tester,
  ) async {
    await _pumpHomeInsight(tester, 'selected_month');

    expect(
      find.text(
        'Your Restaurants spending is 28% higher than the same period last month.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Home Summary and categories hide insufficient metric values', (
    tester,
  ) async {
    final context = AnalysisContext(
      period: AnalysisPeriod(
        startDate: '2026-09-01',
        endDate: '2026-09-16',
        timeZoneId: 'UTC',
      ),
      datasetMode: DatasetMode.allEligible,
      currencyBasis: CurrencyBasis.baseCurrency,
      baseCurrency: CurrencyCode('USD'),
    );
    final model = AnalysisOverview(
      spending: _categoryMetric(
        availability: AnalysisDataAvailability.insufficient,
      ),
      insightUnavailable: false,
      trend: const [],
      categories: [
        _categoryMetric(availability: AnalysisDataAvailability.insufficient),
      ],
      qualityCount: 0,
      qualityEvaluated: false,
      qualityLimited: false,
      savings: AnalysisValue(
        value: DecimalValue.parse('5'),
        currency: CurrencyCode('USD'),
        context: context,
        availability: AnalysisDataAvailability.insufficient,
      ),
    );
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
        home: Scaffold(body: homeSummaryForTest(model)),
      ),
    );

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-metric-spending')),
        matching: find.text('—'),
      ),
      findsOneWidget,
    );
    expect(find.text('\$1,234,567.89'), findsNothing);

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
          body: homeCategorySummaryItemForTest(
            metric: _categoryMetric(
              availability: AnalysisDataAvailability.insufficient,
            ),
          ),
        ),
      ),
    );

    expect(find.text('—'), findsOneWidget);
    expect(find.text('\$1,234,567.89'), findsNothing);
  });

  testWidgets('Home category amounts reflow at large text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: homeCategorySummaryItemForTest(metric: _categoryMetric()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('\$1,234,567.89'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home category summary uses compact semantic typography', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: homeCategorySummaryItemForTest(
            metric: _categoryMetric(),
            share: DecimalValue.parse('0.25'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final amount = tester.widget<Text>(find.text(r'$1,234,567.89'));
    final percentage = tester.widget<Text>(find.text('25%'));
    expect(amount.style?.fontSize, 13);
    expect(amount.style?.fontWeight, FontWeight.w600);
    expect(percentage.style?.fontSize, 13);
    expect(percentage.style?.fontWeight, FontWeight.w400);
  });

  tearDown(() async {
    HomePage.debugCurrentDate = null;
    await services.reset();
  });

  testWidgets(
    'Home keeps the pinned header and refreshes visible spending on a real iOS pull',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const _TestApp());
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-card')),
          matching: find.text('\$10.00'),
        ),
        findsOneWidget,
      );
      expect(
        transactions.queries,
        contains(
          isA<TransactionRepositoryQuery>()
              .having(
                (query) => query.status,
                'status',
                TransactionStatus.active,
              )
              .having((query) => query.from, 'from', isNotNull)
              .having((query) => query.to, 'to', isNotNull)
              .having(
                (query) => query.includeUndated,
                'includeUndated',
                isFalse,
              ),
        ),
      );

      final scrollFinder = find.byType(CustomScrollView);
      final scrollView = tester.widget<CustomScrollView>(scrollFinder);
      final headerIndex = scrollView.slivers.indexWhere(
        (sliver) => sliver is SliverPersistentHeader,
      );
      final refreshIndex = scrollView.slivers.indexWhere(
        (sliver) => sliver is CupertinoSliverRefreshControl,
      );
      expect(headerIndex, isNonNegative);
      expect(refreshIndex, isNonNegative);
      expect(headerIndex, lessThan(refreshIndex));
      expect(
        (scrollView.slivers[headerIndex] as SliverPersistentHeader).pinned,
        isTrue,
      );

      final refreshControl =
          scrollView.slivers[refreshIndex] as CupertinoSliverRefreshControl;
      expect(
        refreshControl.key,
        const ValueKey('home-cupertino-refresh-control'),
      );
      expect(refreshControl.onRefresh, isNotNull);
      expect(
        find.byKey(const ValueKey('home-refresh-indicator')),
        findsNothing,
      );

      final colors = AppTheme.light.extension<ButlerlySemanticColors>()!;
      final canvas = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('home-page-canvas')),
      );
      final bodySurface = tester.widget<DecoratedSliver>(
        find.byKey(const ValueKey('home-page-content-surface')),
      );
      final bodyColor = (bodySurface.decoration as BoxDecoration).color;
      expect(canvas.color, colors.background);
      expect(bodyColor, colors.background);
      expect(canvas.color, bodyColor);

      final bodyPadding = tester.widget<Padding>(
        find.byKey(const ValueKey('home-page-content-padding')),
      );
      expect(
        bodyPadding.padding,
        const EdgeInsets.fromLTRB(
          ButlerlySize.contentGutter,
          ButlerlySpacing.small,
          ButlerlySize.contentGutter,
          ButlerlySpacing.large,
        ),
      );

      final added = await finance.createTransaction(
        CreateTransactionCommand(
          id: 'home-refresh-added',
          provenanceId: 'home-refresh-added-provenance',
          timing: KnownTransactionTime(DateTime.utc(2026, 9, 16, 12)),
          transactionDate: '2026-09-16',
          money: Money(
            amount: DecimalValue.parse('5.00'),
            currency: CurrencyCode('USD'),
          ),
          direction: TransactionDirection.expense,
          description: 'Added Home spending',
        ),
      );
      expect(added, isA<ApplicationSuccess<TransactionDto>>());
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-card')),
          matching: find.text('\$10.00'),
        ),
        findsOneWidget,
      );
      expect(find.text('\$15.00'), findsNothing);

      final readGate = Completer<void>();
      transactions.readGate = readGate.future;
      final bodyFinder = find.byKey(const ValueKey('home-body-data'));
      final headerFinder = find.byKey(const ValueKey('home-header-surface'));
      final beforeRefresh = (tester.widget(bodyFinder) as FutureBuilder).future;
      final headerTopBefore = tester.getTopLeft(headerFinder).dy;

      await tester.drag(scrollFinder, const Offset(0, 320));
      await tester.pump();

      // While the refresh read is deliberately held open, keep the existing
      // spending snapshot visible and keep the pinned header stationary.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-card')),
          matching: find.text('\$10.00'),
        ),
        findsOneWidget,
      );
      expect(find.text('\$15.00'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester.getTopLeft(headerFinder).dy,
        closeTo(headerTopBefore, 0.01),
      );

      readGate.complete();
      transactions.readGate = null;
      await tester.pumpAndSettle();

      final afterRefresh = (tester.widget(bodyFinder) as FutureBuilder).future;
      expect(identical(beforeRefresh, afterRefresh), isFalse);
      expect(find.text('\$10.00'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-summary-card')),
          matching: find.text('\$15.00'),
        ),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester.getTopLeft(headerFinder).dy,
        closeTo(headerTopBefore, 0.01),
      );

      expect(scrollView.physics, isA<BouncingScrollPhysics>());
      expect(
        (scrollView.physics! as BouncingScrollPhysics).parent,
        isA<AlwaysScrollableScrollPhysics>(),
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'Home bounds current and historical queries in the persisted timezone',
    (tester) async {
      HomePage.debugCurrentDate = DateTime.utc(2026, 9, 16, 22);
      preferences.value = UserPreference(
        locale: 'en',
        baseCurrency: CurrencyCode('USD'),
        timeZoneId: 'America/Los_Angeles',
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const _TestApp());
      await tester.pumpAndSettle();

      final current = transactions.queries.last;
      expect(current.from, DateTime(2026, 9, 1));
      expect(current.to, DateTime(2026, 9, 16));
      expect(current.occurredAtFrom, DateTime.utc(2026, 9, 1, 7));
      expect(current.occurredAtToExclusive, DateTime.utc(2026, 9, 17, 7));

      await tester.tap(find.byKey(const Key('home-month-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-month-2026-8')));
      await tester.pumpAndSettle();

      final historical = transactions.queries.last;
      expect(historical.from, DateTime(2026, 8, 1));
      expect(historical.to, DateTime(2026, 8, 31));
      expect(historical.occurredAtFrom, DateTime.utc(2026, 8, 1, 7));
      expect(historical.occurredAtToExclusive, DateTime.utc(2026, 9, 1, 7));
    },
  );

  testWidgets(
    'Home disables period actions when persisted timezone resolution fails',
    (tester) async {
      preferences.value = UserPreference(
        locale: 'en',
        baseCurrency: CurrencyCode('USD'),
        timeZoneId: 'Invalid/Timezone',
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const _TestApp());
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
        find.byKey(const ValueKey('home-review-unavailable-retry')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('home-review-unavailable-content')),
        findsOneWidget,
      );
      expect(find.text('Data is unavailable for now'), findsNWidgets(7));
      expect(
        find.text(
          'Local calculations could not be completed. No records were changed.',
        ),
        findsNothing,
      );
      expect(transactions.queries, isEmpty);
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('home-category-view-all')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('home-recent-view-all')))
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('Home keeps a valid zero-transaction period distinct', (
    tester,
  ) async {
    rules.values.addAll([
      _incomeRule(),
      _netCashFlowRule(),
      _transactionCountRule(),
    ]);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-month-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-month-2026-8')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-trend-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-category-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-attention-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-recent-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-insight-card')), findsOneWidget);
    expect(find.text('\$0.00'), findsNWidgets(3));
    expect(find.text('No spending recorded in this period.'), findsOneWidget);
    expect(find.text('Nothing needs attention'), findsOneWidget);
    expect(
      tester
          .getSemantics(find.byKey(const ValueKey('home-attention-card')))
          .label,
      contains('Nothing needs attention'),
    );
    expect(find.text('No transactions yet'), findsOneWidget);
    expect(find.text('Nothing needs your attention'), findsOneWidget);
  });

  testWidgets(
    'Home shows the selected empty period despite earlier historical spending',
    (tester) async {
      final historical = await finance.createTransaction(
        CreateTransactionCommand(
          id: 'home-historical-spending',
          provenanceId: 'home-historical-spending-provenance',
          timing: KnownTransactionTime(DateTime.utc(2026, 6, 15, 12)),
          transactionDate: '2026-06-15',
          money: Money(
            amount: DecimalValue.parse('25.00'),
            currency: CurrencyCode('USD'),
          ),
          direction: TransactionDirection.expense,
          description: 'Earlier Home spending',
        ),
      );
      expect(historical, isA<ApplicationSuccess<TransactionDto>>());

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const _TestApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-month-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-month-2026-7')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('home-summary-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-recent-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-insight-card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home distinguishes transaction load failure from empty data', (
    tester,
  ) async {
    transactions.failQueries = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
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
      find.byKey(const ValueKey('home-recent-unavailable-retry')),
      findsOneWidget,
    );
    for (final key in const [
      'home-category-view-all',
      'home-attention-view-all',
      'home-recent-view-all',
      'home-insight-view-all',
    ]) {
      expect(tester.widget<TextButton>(find.byKey(Key(key))).onPressed, isNull);
    }
    expect(
      tester
          .getSemantics(
            find.byKey(const ValueKey('home-recent-unavailable-content')),
          )
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
  });

  testWidgets('Home distinguishes review load failure from no findings', (
    tester,
  ) async {
    transactions.failReviewQueries = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-attention-card')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('home-review-unavailable-retry')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-summary-card')),
        matching: find.text('\$10.00'),
      ),
      findsOneWidget,
    );
    expect(find.text('No findings'), findsNothing);
    expect(
      tester
          .getSemantics(
            find.byKey(const ValueKey('home-review-unavailable-content')),
          )
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
  });

  testWidgets(
    'Home preserves loaded review items when duplicate detection fails',
    (tester) async {
      duplicateGroups.fail = true;

      await tester.pumpWidget(const _TestApp());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('home-review-unavailable-card')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('home-attention-card')), findsOneWidget);
      expect(find.text('1 merchant to review'), findsOneWidget);
      expect(
        find.text('Possible duplicate detection unavailable'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Home preserves both review and duplicate failure states', (
    tester,
  ) async {
    transactions.failReviewQueries = true;
    duplicateGroups.fail = true;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const _TestApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-attention-card')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('home-review-unavailable-content')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-duplicate-unavailable-content')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-review-unavailable-retry')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-duplicate-unavailable-retry')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}

class _TestApp extends StatelessWidget {
  const _TestApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: AppTheme.light,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: const Scaffold(body: HomePage()),
  );
}

class _RouterTestApp extends StatelessWidget {
  const _RouterTestApp({required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    routerConfig: router,
    theme: AppTheme.light,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
  );
}

AnalysisRuleDefinition _expenseRule() => AnalysisRuleDefinition(
  identity: RuleIdentity('ANL-R001'),
  version: RuleVersion('1.0.0'),
  schemaVersion: '1.0.0',
  type: AnalysisRuleType.metric,
  nameKey: 'ANL-R001',
  descriptionKey: 'ANL-R001',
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
  surface: AnalysisSurface.overview,
  role: 'expenseTotal',
  filters: const [
    AnalysisFilter(kind: AnalysisFilterKind.direction, values: ['expense']),
  ],
  definitionHash: RuleDefinitionHash('b' * 64),
);

AnalysisRuleDefinition _summaryRule({
  required String id,
  required String role,
  required RuleOperation operation,
  required String hashCharacter,
  String? direction,
  List<RuleDependency> dependencies = const [],
}) => AnalysisRuleDefinition(
  identity: RuleIdentity(id),
  version: RuleVersion('1.0.0'),
  schemaVersion: '1.0.0',
  type: AnalysisRuleType.metric,
  nameKey: id,
  descriptionKey: id,
  enabled: true,
  status: AnalysisRuleStatus.active,
  period: 'selected_period',
  measure: RuleMeasure(
    operation: operation,
    field: operation == RuleOperation.count ? 'transaction' : 'amount',
    currencyBasis: CurrencyBasis.baseCurrency,
  ),
  grouping: RuleGrouping.none,
  baseline: RuleBaseline.none,
  condition: const RuleCondition(operator: 'none'),
  severity: RuleSeverity.info,
  surface: AnalysisSurface.overview,
  role: role,
  dependencies: dependencies,
  filters: direction == null
      ? const []
      : [
          AnalysisFilter(
            kind: AnalysisFilterKind.direction,
            values: [direction],
          ),
        ],
  definitionHash: RuleDefinitionHash(hashCharacter * 64),
);

AnalysisRuleDefinition _incomeRule() => _summaryRule(
  id: 'ANL-R002',
  role: AnalysisSemanticRole.incomeTotal,
  operation: RuleOperation.sum,
  direction: 'income',
  hashCharacter: 'e',
);

AnalysisRuleDefinition _netCashFlowRule() => _summaryRule(
  id: 'ANL-R003',
  role: AnalysisSemanticRole.netCashFlow,
  operation: RuleOperation.difference,
  dependencies: [
    RuleDependency(ruleId: RuleIdentity('ANL-R001')),
    RuleDependency(ruleId: RuleIdentity('ANL-R002')),
  ],
  hashCharacter: 'f',
);

AnalysisRuleDefinition _transactionCountRule() => _summaryRule(
  id: 'ANL-R004',
  role: AnalysisSemanticRole.eligibleTransactionCount,
  operation: RuleOperation.count,
  hashCharacter: 'c',
);

final class _Transactions implements TransactionRepository {
  final values = <String, Transaction>{};
  final queries = <TransactionRepositoryQuery>[];
  Future<void>? readGate;
  bool failQueries = false;
  bool failReviewQueries = false;

  Future<void> _waitForRead() async {
    if (readGate case final pending?) await pending;
  }

  @override
  Future<Transaction?> findById(TransactionId id) async => values[id.value];

  @override
  Future<List<Transaction>> listAll() async {
    await _waitForRead();
    return values.values.toList(growable: false);
  }

  @override
  Future<List<Transaction>> query(TransactionRepositoryQuery query) async {
    queries.add(query);
    if (failQueries || (failReviewQueries && query.needsReview == true)) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'list transactions',
      );
    }
    await _waitForRead();
    return values.values
        .where((transaction) {
          if (query.status != null && transaction.status != query.status) {
            return false;
          }
          if (query.from == null && query.to == null) return true;

          final businessDate = transaction.transactionDate?.trim();
          if (businessDate != null && businessDate.isNotEmpty) {
            final date = DateTime.tryParse(businessDate);
            if (date == null) return false;
            final calendarDate = DateTime.utc(date.year, date.month, date.day);
            final from = query.from == null
                ? null
                : DateTime.utc(
                    query.from!.year,
                    query.from!.month,
                    query.from!.day,
                  );
            final to = query.to == null
                ? null
                : DateTime.utc(query.to!.year, query.to!.month, query.to!.day);
            return (from == null || !calendarDate.isBefore(from)) &&
                (to == null || !calendarDate.isAfter(to));
          }

          final timing = transaction.timing;
          if (timing is KnownTransactionTime) {
            return (query.occurredAtFrom == null ||
                    !timing.occurredAt.isBefore(query.occurredAtFrom!)) &&
                (query.occurredAtToExclusive == null ||
                    timing.occurredAt.isBefore(query.occurredAtToExclusive!));
          }
          return query.includeUndated;
        })
        .toList(growable: false);
  }

  @override
  Future<void> removePermanently(TransactionId id) async {
    values.remove(id.value);
  }

  @override
  Future<void> save(Transaction transaction) async {
    values[transaction.id.value] = transaction;
  }
}

final class _Preferences implements UserPreferenceRepository {
  UserPreference value = UserPreference(
    locale: 'en',
    baseCurrency: CurrencyCode('USD'),
    timeZoneId: 'UTC',
  );

  @override
  Future<UserPreference?> load() async => value;

  @override
  Future<void> save(UserPreference preference) async {
    value = preference;
  }
}

final class _Rules implements AnalysisRuleRepository {
  _Rules(this.values);

  final List<AnalysisRuleDefinition> values;

  @override
  Future<List<AnalysisRuleDefinition>> listActive() async => values;

  @override
  Future<List<AnalysisRuleDefinition>> listDefinitions() async => values;

  @override
  Future<AnalysisRuleActivation?> existingActivation(RuleIdentity id) async =>
      null;

  @override
  Future<void> activate(
    RuleIdentity id,
    RuleVersion version,
    bool enabled,
    DateTime at,
  ) async {}

  @override
  Future<void> install(
    AnalysisRuleDefinition definition, {
    required String sourceType,
    required String canonicalDefinition,
  }) async {}
}

AnalysisRuleDefinition _homeInsightRule({
  RuleGrouping grouping = RuleGrouping.none,
}) => AnalysisRuleDefinition(
  identity: RuleIdentity('ANL-R099'),
  version: RuleVersion('1.0.0'),
  schemaVersion: '1.0.0',
  type: AnalysisRuleType.insight,
  nameKey: 'analysis.rule.r020.name',
  descriptionKey: 'analysis.rule.r020.description',
  enabled: true,
  status: AnalysisRuleStatus.active,
  period: 'selected_period',
  measure: const RuleMeasure(
    operation: RuleOperation.sum,
    field: 'amount',
    currencyBasis: CurrencyBasis.baseCurrency,
  ),
  grouping: grouping,
  baseline: RuleBaseline.previousEquivalentPeriod,
  condition: RuleCondition(
    operator: 'gt',
    left: 'currentTotal',
    value: DecimalValue.parse('0'),
  ),
  severity: RuleSeverity.info,
  surface: AnalysisSurface.insights,
  outputType: InsightOutputType.pattern,
  resultPersistence: ResultPersistencePolicy.finding,
  filters: const [
    AnalysisFilter(kind: AnalysisFilterKind.direction, values: ['expense']),
  ],
  definitionHash: RuleDefinitionHash('c' * 64),
);

AnalysisRuleDefinition _categoryRule() => AnalysisRuleDefinition(
  identity: RuleIdentity('ANL-R098'),
  version: RuleVersion('1.0.0'),
  schemaVersion: '1.0.0',
  type: AnalysisRuleType.metric,
  nameKey: 'analysis.rule.r010.name',
  descriptionKey: 'analysis.rule.r010.name',
  enabled: true,
  status: AnalysisRuleStatus.active,
  period: 'selected_period',
  measure: const RuleMeasure(
    operation: RuleOperation.sum,
    field: 'amount',
    currencyBasis: CurrencyBasis.baseCurrency,
  ),
  grouping: RuleGrouping.category,
  baseline: RuleBaseline.none,
  condition: const RuleCondition(operator: 'none'),
  severity: RuleSeverity.info,
  surface: AnalysisSurface.spending,
  role: 'categorySpending',
  filters: const [
    AnalysisFilter(kind: AnalysisFilterKind.direction, values: ['expense']),
  ],
  definitionHash: RuleDefinitionHash('d' * 64),
);

AnalysisMetric _categoryMetric({
  AnalysisDataAvailability availability = AnalysisDataAvailability.sufficient,
  String value = '1234567.89',
  String currency = 'USD',
}) {
  final context = AnalysisContext(
    period: AnalysisPeriod(
      startDate: '2026-09-01',
      endDate: '2026-09-16',
      timeZoneId: 'UTC',
    ),
    datasetMode: DatasetMode.allEligible,
    currencyBasis: CurrencyBasis.baseCurrency,
    baseCurrency: CurrencyCode(currency),
  );
  return AnalysisMetric(
    id: 'category-result',
    rule: _categoryRule(),
    context: context,
    value: DecimalValue.parse(value),
    currency: CurrencyCode(currency),
    dimension: 'CAT-001:categorySpending',
    availability: availability,
    calculatedAt: DateTime.utc(2026, 9, 16),
  );
}

AnalysisContext _homeInsightContext(String periodType) => AnalysisContext(
  period: AnalysisPeriod(
    startDate: '2026-09-01',
    endDate: '2026-09-16',
    timeZoneId: 'UTC',
  ),
  datasetMode: DatasetMode.allEligible,
  currencyBasis: CurrencyBasis.baseCurrency,
  baseCurrency: CurrencyCode('USD'),
  periodType: periodType,
);

Future<void> _pumpHomeInsight(WidgetTester tester, String periodType) async {
  final context = _homeInsightContext(periodType);
  final insight = InsightResult(
    outputType: InsightOutputType.pattern,
    rule: _homeInsightRule(grouping: RuleGrouping.category),
    context: context,
    baselineContext: context,
    percentageChange: DecimalValue.parse('28'),
    dimension: 'restaurants',
  );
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
        body: homeInsightForTest(
          insight,
          masterData: const TransactionMasterData(
            categoryNames: {'restaurants': 'Restaurants'},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final class _PaymentSources implements PaymentSourceRepository {
  @override
  Future<PaymentSource?> findById(PaymentSourceId id) async => null;

  @override
  Future<List<PaymentSource>> listAll() async => const [];

  @override
  Future<void> save(PaymentSource paymentSource) async {}
}

final class _Merchants implements MerchantRepository {
  VoidCallback? onListAll;

  @override
  Future<Merchant?> findById(MerchantId id) async => null;

  @override
  Future<List<Merchant>> listAll() async {
    onListAll?.call();
    return const [];
  }

  @override
  Future<void> save(Merchant merchant) async {}
}

final class _DuplicateGroups implements DuplicateCandidateGroupRepository {
  final values = <DuplicateCandidateGroup>[];
  bool fail = false;

  @override
  Future<List<DuplicateCandidateGroup>> list({
    DuplicateCandidateGroupStatus? status,
  }) async {
    if (fail) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'duplicate query failed',
      );
    }
    return values
        .where((group) => status == null || group.status == status)
        .toList(growable: false);
  }

  @override
  Future<List<DuplicateTransactionGroupMatch>>
  findActiveDuplicateGroups() async => const [];

  @override
  Future<List<TransactionId>> findActiveTransactionIdsForKey(
    DuplicateTransactionKey key,
  ) async => values
      .where((group) => group.duplicateKey.canonical == key.canonical)
      .expand((group) => group.transactionIds)
      .toList(growable: false);

  @override
  Future<void> save(DuplicateCandidateGroup group) async {
    values.removeWhere((value) => value.id == group.id);
    values.add(group);
  }

  @override
  Future<void> remove(String id) async {
    values.removeWhere((value) => value.id == id);
  }
}

final class _Categories implements CategoryRepository {
  @override
  Future<Category?> findById(CategoryId id) async => null;

  @override
  Future<List<Category>> listAll() async => const [];

  @override
  Future<void> save(Category category) async {}
}

final class _Tags implements TagRepository {
  @override
  Future<Tag?> findById(TagId id) async => null;

  @override
  Future<List<Tag>> listAll() async => const [];

  @override
  Future<void> save(Tag tag) async {}
}

final class _Evidence implements EvidenceRepository {
  @override
  Future<EvidenceItem?> findById(EvidenceId id) async => null;

  @override
  Future<void> link(AttachmentLink link) async {}
  @override
  Future<void> unlinkFromTransaction(
    TransactionId transactionId,
    EvidenceId evidenceId,
  ) async {}

  @override
  Future<List<EvidenceItem>> listForTransaction(TransactionId id) async =>
      const [];

  @override
  Future<void> remove(EvidenceId id) async {}

  @override
  Future<void> save(EvidenceItem evidence) async {}

  @override
  Future<void> saveExtraction(Extraction extraction) async {}
}
