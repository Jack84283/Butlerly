import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_desktop_transaction_table.dart';
import 'package:butlerly/design_system/components/butlerly_payment_source_icon.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_inner_card.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/foundation/presentation/review_page.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/features/foundation/presentation/transaction_record_list.dart';
import 'package:butlerly/features/foundation/presentation/transaction_row.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../transactions/transaction_lifecycle_test.dart'
    show
        MemoryCategories,
        MemoryDuplicateGroups,
        MemoryEvidence,
        MemoryMerchantAliases,
        MemoryMerchantMatchingConfiguration,
        MemoryMerchantPatterns,
        MemoryMerchants,
        MemoryPaymentSettlements,
        MemoryPaymentSources,
        MemoryStatements,
        MemoryTags,
        MemoryTransactionRepository,
        MemoryUserPreferences;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
  });

  final now = DateTime.utc(2026, 10, 15);
  final data = [
    TransactionDto(
      id: 'oct-1',
      amount: '25.00',
      currency: 'USD',
      direction: 'expense',
      status: 'active',
      reviewState: 'clear',
      transactionDate: '2026-10-15',
      createdAt: now,
      updatedAt: now,
      merchantId: 'store',
      categoryId: 'food',
      subcategoryId: 'dining',
      paymentSourceId: 'visa',
    ),
    TransactionDto(
      id: 'oct-2',
      amount: '12.00',
      currency: 'USD',
      direction: 'expense',
      status: 'active',
      reviewState: 'clear',
      transactionDate: '2026-10-10',
      createdAt: now,
      updatedAt: now,
      description: 'Cafe',
      categoryId: 'food',
    ),
    TransactionDto(
      id: 'sep-1',
      amount: '8.50',
      currency: 'USD',
      direction: 'expense',
      status: 'active',
      reviewState: 'clear',
      transactionDate: '2026-09-22',
      createdAt: now,
      updatedAt: now,
      description: 'September cafe',
      categoryId: 'food',
    ),
  ];
  const masterData = TransactionMasterData(
    merchantNames: {'store': 'Corner Store'},
    categoryNames: {'food': 'Food', 'dining': 'Dining'},
    paymentSourceNames: {'visa': 'Travel Visa •••• 8421'},
    paymentSourceMarks: {'visa': 'visa'},
  );

  testWidgets(
    'Wide Transactions keeps month cards, totals, and inner card tables',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? tapped;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: SingleChildScrollView(
              child: TransactionRecordList(
                transactions: data,
                masterData: masterData,
                groupByFinancialDate: true,
                collapsibleMonthSections: true,
                monthSectionsAsCards: true,
                dashboardRowStyle: true,
                desktopTableMode: true,
                onTap: (transaction) => tapped = transaction.id,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('September 2026'), findsOneWidget);
      expect(find.text('2 transactions'), findsOneWidget);
      expect(find.text('1 transaction'), findsOneWidget);
      expect(find.textContaining('37.00'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('transaction-month-card-2026-10')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('transaction-month-inner-card-2026-10')),
        findsOneWidget,
      );
      expect(find.byType(ButlerlyTransactionInnerCard), findsOneWidget);
      expect(find.byType(ButlerlyDesktopTransactionTable), findsOneWidget);
      expect(find.byType(TransactionRow), findsNothing);
      expect(find.text('Merchant'), findsOneWidget);
      expect(find.text('Subcategory'), findsOneWidget);
      expect(find.text('Payment source'), findsOneWidget);
      expect(find.text('Corner Store'), findsOneWidget);
      expect(find.text('Dining'), findsOneWidget);
      expect(find.text('Travel Visa •••• 8421'), findsOneWidget);
      expect(find.byType(ButlerlyPaymentMarkIcon), findsOneWidget);
      final cardMark = find.byKey(
        const ValueKey('transaction-row-card-mark-background'),
      );
      expect(cardMark, findsOneWidget);
      expect(tester.getSize(cardMark), const Size(32, 16));
      expect(find.text('September cafe'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('desktop-transaction-row-oct-1')),
      );
      expect(tapped, 'oct-1');

      await tester.tap(find.text('September 2026'));
      await tester.pumpAndSettle();
      expect(find.byType(ButlerlyDesktopTransactionTable), findsNWidgets(2));
      expect(find.text('September cafe'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('transaction-month-inner-card-2026-09')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('desktop payment identifiers wrap without hiding amounts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const source = 'Very long travel rewards credit card name •••• 0042';
    for (final prioritizeAmount in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: SizedBox(
              width: 760,
              child: ButlerlyDesktopTransactionTable(
                transactions: [data.first],
                masterData: const TransactionMasterData(
                  paymentSourceNames: {'visa': source},
                  paymentSourceMarks: {'visa': 'visa'},
                ),
                prioritizeAmount: prioritizeAmount,
                onTap: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = find.text(source);
      expect(label, findsOneWidget);
      final text = tester.widget<Text>(label);
      expect(text.maxLines, isNull);
      expect(text.overflow, TextOverflow.visible);
      expect(tester.getSize(label).height, greaterThan(30));
      expect(find.textContaining('25.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Reusable desktop tables accept independent page data and taps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? firstSelection;
    String? secondSelection;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 1000,
                child: ButlerlyDesktopTransactionTable(
                  transactions: [data[0]],
                  masterData: masterData,
                  onTap: (value) => firstSelection = value.id,
                ),
              ),
              SizedBox(
                width: 1000,
                child: ButlerlyDesktopTransactionTable(
                  transactions: [data[1]],
                  masterData: masterData,
                  onTap: (value) => secondSelection = value.id,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ButlerlyDesktopTransactionTable), findsNWidgets(2));
    expect(find.text('Merchant'), findsNWidgets(2));
    expect(
      tester.widget<Text>(find.text('Corner Store')).style?.fontWeight,
      FontWeight.w600,
    );
    expect(
      tester.widget<Text>(find.textContaining('25.00')).style?.color,
      AppTheme.light.colorScheme.error,
    );
    expect(
      tester.widget<Text>(find.textContaining('25.00')).style?.fontWeight,
      FontWeight.w600,
    );
    await tester.tap(
      find.byKey(const ValueKey('desktop-transaction-row-oct-1')),
    );
    expect(firstSelection, 'oct-1');
    expect(secondSelection, isNull);
    await tester.tap(
      find.byKey(const ValueKey('desktop-transaction-row-oct-2')),
    );
    expect(secondSelection, 'oct-2');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Review tables prioritize amount before secondary columns', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: SizedBox(
            width: 1000,
            child: ButlerlyDesktopTransactionTable(
              transactions: [data.first],
              masterData: masterData,
              prioritizeAmount: true,
              onTap: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final headers = {
      for (final label in [
        'Date',
        'Merchant',
        'Amount',
        'Category',
        'Subcategory',
        'Payment source',
      ])
        label: tester.getRect(find.text(label)),
    };
    expect(
      [
        headers['Date']!.left,
        headers['Merchant']!.left,
        headers['Amount']!.left,
        headers['Category']!.left,
        headers['Subcategory']!.left,
        headers['Payment source']!.left,
      ],
      orderedEquals([
        lessThan(headers['Merchant']!.left),
        lessThan(headers['Amount']!.left),
        lessThan(headers['Category']!.left),
        lessThan(headers['Subcategory']!.left),
        lessThan(headers['Payment source']!.left),
        greaterThan(headers['Subcategory']!.left),
      ]),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Review production path keeps long Amount visible at 1024px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1;
    tester.view.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

    final repository = await _registerReviewServices();
    addTearDown(() => services.reset());
    final finance = services<FinanceServices>();
    final created = await finance.createTransaction(
      CreateTransactionCommand(
        id: 'review-layout-long-amount',
        provenanceId: 'review-layout-long-amount-provenance',
        timing: KnownTransactionTime(DateTime.utc(2026, 10, 15)),
        money: Money(
          amount: DecimalValue.parse('123456789.67'),
          currency: CurrencyCode('EUR'),
        ),
        direction: TransactionDirection.expense,
        transactionDate: '2026-10-15',
        description: 'Production review amount',
      ),
    );
    expect(created, isA<ApplicationSuccess<TransactionDto>>());
    final stored = repository.values['review-layout-long-amount']!;
    final issueTime = stored.updatedAt.add(const Duration(seconds: 1));
    repository.values['review-layout-long-amount'] = stored.addReviewIssue(
      ReviewIssue(
        id: ReviewIssueId('review-layout-long-amount-issue'),
        transactionId: stored.id,
        reason: ReviewIssueReason.uncertain,
        createdAt: issueTime,
        detail: 'Needs review',
      ),
      issueTime,
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        theme: AppTheme.light,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const AdaptiveShell(
          location: '/review',
          child: ReviewPage(showNeedsReview: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rail = find.byKey(const ValueKey('primary-wide-navigation'));
    if (tester.getSize(rail).width ==
        ButlerlySize.wideNavigationCollapsedWidth) {
      await tester.tap(find.byIcon(Icons.keyboard_double_arrow_right_rounded));
      await tester.pumpAndSettle();
    }
    expect(
      tester.getSize(rail).width,
      ButlerlySize.wideNavigationExpandedWidth,
    );
    expect(find.byType(ReviewPage), findsOneWidget);
    expect(find.byType(ButlerlyPage), findsOneWidget);
    final section = tester.widget<ButlerlyDesktopTransactionSection>(
      find.byType(ButlerlyDesktopTransactionSection),
    );
    expect(section.prioritizeAmount, isTrue);

    final row = find.byKey(
      const ValueKey('desktop-transaction-row-review-layout-long-amount'),
    );
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('desktop-transaction-detail-panel')),
      findsOneWidget,
    );

    final horizontalScroll = find.byKey(
      const ValueKey('desktop-transaction-table-horizontal-scroll'),
    );
    expect(horizontalScroll, findsOneWidget);
    final viewport = tester.getRect(horizontalScroll);
    final amountHeader = tester.getRect(
      find.byKey(const ValueKey('desktop-transaction-header-amount')),
    );
    final amountCell = find.byKey(
      const ValueKey(
        'desktop-transaction-cell-amount-review-layout-long-amount',
      ),
    );
    final amountText = find.descendant(
      of: amountCell,
      matching: find.byType(Text),
    );
    final expectedAmount =
        '−${NumberFormat.simpleCurrency(name: 'EUR', locale: 'es').format(123456789.67)}';
    expect(amountText, findsOneWidget);
    expect(tester.widget<Text>(amountText).data, expectedAmount);
    expect(tester.widget<Text>(amountText).maxLines, isNull);
    expect(tester.widget<Text>(amountText).overflow, isNull);
    expect(
      tester.getSize(amountCell).width,
      greaterThan(ButlerlyDesktopTransactionTable.minimumAmountColumnWidth),
    );
    expect(amountHeader.right, lessThanOrEqualTo(viewport.right));
    expect(tester.getRect(amountCell).right, lessThanOrEqualTo(viewport.right));
    expect(
      amountHeader.left,
      closeTo(tester.getRect(amountCell).left, 0.1),
      reason: 'Amount header and row columns must align.',
    );
    expect(
      amountHeader.right,
      closeTo(tester.getRect(amountCell).right, 0.1),
      reason: 'Amount header and row columns must align.',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Default desktop tables keep Amount as the last column', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: TransactionRecordList(
            transactions: [data.first],
            masterData: masterData,
            groupByFinancialDate: true,
            collapsibleMonthSections: true,
            monthSectionsAsCards: true,
            dashboardRowStyle: true,
            desktopTableMode: true,
            onTap: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final date = tester
        .getRect(find.byKey(const ValueKey('desktop-transaction-header-date')))
        .left;
    final merchant = tester
        .getRect(
          find.byKey(const ValueKey('desktop-transaction-header-merchant')),
        )
        .left;
    final category = tester
        .getRect(
          find.byKey(const ValueKey('desktop-transaction-header-category')),
        )
        .left;
    final subcategory = tester
        .getRect(
          find.byKey(const ValueKey('desktop-transaction-header-subcategory')),
        )
        .left;
    final paymentSource = tester
        .getRect(
          find.byKey(
            const ValueKey('desktop-transaction-header-paymentSource'),
          ),
        )
        .left;
    final amount = tester
        .getRect(
          find.byKey(const ValueKey('desktop-transaction-header-amount')),
        )
        .left;
    expect(date, lessThan(merchant));
    expect(merchant, lessThan(category));
    expect(category, lessThan(subcategory));
    expect(subcategory, lessThan(paymentSource));
    expect(paymentSource, lessThan(amount));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Income amounts use the same red in the desktop table', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final income = TransactionDto(
      id: 'income-1',
      amount: '500.00',
      currency: 'USD',
      direction: 'income',
      status: 'active',
      reviewState: 'clear',
      transactionDate: '2026-10-15',
      createdAt: now,
      updatedAt: now,
      merchantId: 'store',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: ButlerlyDesktopTransactionTable(
            transactions: [data.first, income],
            masterData: masterData,
            onTap: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final expenseRow = find.byKey(
      const ValueKey('desktop-transaction-row-oct-1'),
    );
    final incomeRow = find.byKey(
      const ValueKey('desktop-transaction-row-income-1'),
    );
    for (final row in [expenseRow, incomeRow]) {
      final amount = find.descendant(
        of: row,
        matching: find.textContaining('00'),
      );
      // Both directions use red; merchant style is shared as well.
      expect(amount, findsOneWidget);
      expect(
        tester.widget<Text>(amount).style?.color,
        AppTheme.dark.colorScheme.error,
      );
      expect(tester.widget<Text>(amount).style?.fontWeight, FontWeight.w600);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reusable desktop table scrolls within a narrow side panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 430,
              child: ButlerlyDesktopTransactionTable(
                transactions: [data[0]],
                masterData: masterData,
                onTap: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('desktop-transaction-table-horizontal-scroll')),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('desktop-transactions-table')))
          .width,
      greaterThanOrEqualTo(ButlerlyDesktopTransactionTable.minimumTableWidth),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Desktop Search uses the Home inner-card geometry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: SingleChildScrollView(
            child: TransactionRecordList(
              transactions: data.take(2).toList(),
              masterData: masterData,
              groupByFinancialDate: true,
              collapsibleMonthSections: true,
              monthSectionsAsCards: true,
              dashboardRowStyle: true,
              desktopHomeInnerCardStyle: true,
              desktopTableMode: true,
              onTap: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final inner = find.byType(ButlerlyDesktopInnerCard);
    expect(inner, findsOneWidget);
    expect(
      find.byKey(const ValueKey('transaction-month-inner-card-2026-10')),
      findsOneWidget,
    );
    expect(find.byType(ButlerlyTransactionInnerCard), findsNothing);
    expect(find.byType(ButlerlyDesktopTransactionTable), findsOneWidget);
    expect(find.byType(TransactionRow), findsNothing);
    expect(find.text('Merchant'), findsOneWidget);
    expect(find.text('Payment source'), findsOneWidget);

    // Assert one canonical 12 px content inset on every side, not stacked
    // 12 px card padding plus another 12 px inside the table.
    final table = find.byKey(const ValueKey('desktop-transactions-table'));
    final cardRect = tester.getRect(inner);
    final tableRect = tester.getRect(table);
    expect(
      tableRect.left - cardRect.left,
      closeTo(ButlerlyDesktopInnerCard.contentPadding, 0.1),
    );
    expect(
      cardRect.right - tableRect.right,
      closeTo(ButlerlyDesktopInnerCard.contentPadding, 0.1),
    );
    expect(
      tableRect.top - cardRect.top,
      closeTo(ButlerlyDesktopInnerCard.contentPadding, 0.1),
    );
    expect(
      cardRect.bottom - tableRect.bottom,
      closeTo(ButlerlyDesktopInnerCard.contentPadding, 0.1),
    );

    final clipped = tester.widget<ClipRRect>(
      find.descendant(of: inner, matching: find.byType(ClipRRect)).first,
    );
    expect(
      clipped.borderRadius,
      BorderRadius.circular(ButlerlyDesktopInnerCard.cornerRadius),
    );
    final padding = tester.widget<Padding>(
      find.descendant(of: inner, matching: find.byType(Padding)).first,
    );
    expect(
      padding.padding,
      const EdgeInsets.all(ButlerlyDesktopInnerCard.contentPadding),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home and Search inner cards render identical table contents', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(
                  width: 1000,
                  child: ButlerlyDesktopTransactionSection(
                    key: const ValueKey('home-reference-outer'),
                    innerCardKey: const ValueKey('home-reference-inner'),
                    title: 'Recent transactions',
                    transactions: data.take(2).toList(),
                    masterData: masterData,
                    onTap: (_) {},
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 1020,
                  child: TransactionRecordList(
                    transactions: data.take(2).toList(),
                    masterData: masterData,
                    groupByFinancialDate: true,
                    collapsibleMonthSections: true,
                    monthSectionsAsCards: true,
                    desktopHomeInnerCardStyle: true,
                    desktopTableMode: true,
                    onTap: (_) {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ButlerlyDesktopTransactionTableCard), findsNWidgets(2));
    expect(find.byType(ButlerlyDesktopTransactionSection), findsNWidgets(2));
    final homeInner = find.byKey(const ValueKey('home-reference-inner'));
    final searchInner = find.byKey(
      const ValueKey('transaction-month-inner-card-2026-10'),
    );
    final homeTable = find.descendant(
      of: homeInner,
      matching: find.byKey(const ValueKey('desktop-transactions-table')),
    );
    final searchTable = find.descendant(
      of: searchInner,
      matching: find.byKey(const ValueKey('desktop-transactions-table')),
    );
    expect(homeTable, findsOneWidget);
    expect(searchTable, findsOneWidget);
    expect(
      find.descendant(
        of: homeInner,
        matching: find.byType(ButlerlyDesktopInnerCard),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: searchInner,
        matching: find.byType(ButlerlyDesktopInnerCard),
      ),
      findsOneWidget,
    );

    final homeOuter = find.byKey(const ValueKey('home-reference-outer'));
    final searchOuter = find.byKey(
      const ValueKey('transaction-month-card-2026-10'),
    );
    final homeOuterRect = tester.getRect(homeOuter);
    final searchOuterRect = tester.getRect(searchOuter);
    final homeCardRect = tester.getRect(homeInner);
    final searchCardRect = tester.getRect(searchInner);
    for (final offset in [
      homeCardRect.left - homeOuterRect.left,
      homeOuterRect.right - homeCardRect.right,
      searchCardRect.left - searchOuterRect.left,
      searchOuterRect.right - searchCardRect.right,
    ]) {
      expect(
        offset,
        closeTo(ButlerlyDesktopTransactionSection.outerPadding, 0.1),
      );
    }

    final homeHeader = find.descendant(
      of: homeOuter,
      matching: find.text('Recent transactions'),
    );
    final searchHeader = find.descendant(
      of: searchOuter,
      matching: find.text('October 2026'),
    );
    expect(
      tester.getTopLeft(homeHeader).dx - homeOuterRect.left,
      closeTo(ButlerlyDesktopTransactionSection.outerPadding, 0.1),
    );
    expect(
      tester.getTopLeft(searchHeader).dx - searchOuterRect.left,
      closeTo(ButlerlyDesktopTransactionSection.outerPadding, 0.1),
    );
    final homeInnerRect = tester.getRect(homeInner);
    final searchInnerRect = tester.getRect(searchInner);
    final homeTableRect = tester.getRect(homeTable);
    final searchTableRect = tester.getRect(searchTable);
    expect(
      tester.getSize(homeTable).height,
      tester.getSize(searchTable).height,
    );
    expect(
      homeTableRect.left - homeInnerRect.left,
      searchTableRect.left - searchInnerRect.left,
    );
    expect(
      homeInnerRect.right - homeTableRect.right,
      searchInnerRect.right - searchTableRect.right,
    );
    expect(
      homeTableRect.top - homeInnerRect.top,
      searchTableRect.top - searchInnerRect.top,
    );
    expect(
      homeInnerRect.bottom - homeTableRect.bottom,
      searchInnerRect.bottom - searchTableRect.bottom,
    );

    for (final label in ['Date', 'Merchant', 'Category', 'Amount']) {
      final homeCell = find.descendant(
        of: homeInner,
        matching: find.text(label),
      );
      final searchCell = find.descendant(
        of: searchInner,
        matching: find.text(label),
      );
      expect(homeCell, findsOneWidget);
      expect(searchCell, findsOneWidget);
      expect(
        tester.widget<Text>(homeCell).style,
        tester.widget<Text>(searchCell).style,
      );
    }
    for (final inner in [homeInner, searchInner]) {
      final merchant = find.descendant(
        of: inner,
        matching: find.text('Corner Store'),
      );
      final amount = find.descendant(
        of: inner,
        matching: find.textContaining('25.00'),
      );
      expect(merchant, findsOneWidget);
      expect(amount, findsOneWidget);
      expect(tester.widget<Text>(merchant).style?.fontWeight, FontWeight.w600);
      expect(
        tester.widget<Text>(amount).style?.color,
        AppTheme.dark.colorScheme.error,
      );
      expect(tester.widget<Text>(amount).style?.fontWeight, FontWeight.w600);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Desktop typography is identical under different parents', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                DefaultTextStyle(
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    color: Colors.red,
                  ),
                  child: SizedBox(
                    width: 1000,
                    child: ButlerlyDesktopTransactionSection(
                      title: 'Recent transactions',
                      transactions: data.take(2).toList(),
                      masterData: masterData,
                      onTap: (_) {},
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                DefaultTextStyle(
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w200,
                    color: Colors.green,
                  ),
                  child: SizedBox(
                    width: 1000,
                    child: TransactionRecordList(
                      transactions: data.take(2).toList(),
                      masterData: masterData,
                      groupByFinancialDate: true,
                      collapsibleMonthSections: true,
                      monthSectionsAsCards: true,
                      desktopHomeInnerCardStyle: true,
                      desktopTableMode: true,
                      onTap: (_) {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tables = find.byKey(const ValueKey('desktop-transactions-table'));
    expect(tables, findsNWidgets(2));
    final headers = find.descendant(of: tables, matching: find.text('Date'));
    final rows = find.descendant(
      of: tables,
      matching: find.text('Corner Store'),
    );
    expect(headers, findsNWidgets(2));
    expect(rows, findsNWidgets(2));

    final headerWidgets = tester.widgetList<Text>(headers).toList();
    final rowWidgets = tester.widgetList<Text>(rows).toList();
    expect(headerWidgets.first.style, headerWidgets.last.style);
    expect(rowWidgets.first.style, rowWidgets.last.style);
    expect(headerWidgets.first.style?.fontWeight, FontWeight.w600);
    expect(
      tester.getSize(headers.at(0)).height,
      tester.getSize(headers.at(1)).height,
    );
    expect(
      tester.getSize(rows.at(0)).height,
      tester.getSize(rows.at(1)).height,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Compact and Medium retain canonical transaction rows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          body: SingleChildScrollView(
            child: TransactionRecordList(
              transactions: data.take(2).toList(),
              masterData: masterData,
              groupByFinancialDate: true,
              collapsibleMonthSections: true,
              monthSectionsAsCards: true,
              dashboardRowStyle: true,
              onTap: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ButlerlyDesktopTransactionTable), findsNothing);
    expect(find.byType(TransactionRow), findsNWidgets(2));
    expect(find.text('2 transactions'), findsOneWidget);
    expect(find.text('Corner Store'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<MemoryTransactionRepository> _registerReviewServices() async {
  await services.reset();
  final transactions = MemoryTransactionRepository();
  final evidence = MemoryEvidence();
  final duplicateGroups = MemoryDuplicateGroups(transactions);
  final statements = MemoryStatements(transactions);
  final paymentSources = MemoryPaymentSources();
  final merchants = MemoryMerchants();
  final categories = MemoryCategories();
  final tags = MemoryTags();
  final userPreferences = MemoryUserPreferences();
  final merchantAliases = MemoryMerchantAliases();
  final merchantPatterns = MemoryMerchantPatterns();
  final merchantMatchingConfiguration = MemoryMerchantMatchingConfiguration(
    merchants,
    merchantAliases,
    merchantPatterns,
  );
  final paymentSettlements = MemoryPaymentSettlements()
    ..transactionRepository = transactions;
  services.registerSingleton<FinanceServices>(
    FinanceServices(
      transactions,
      paymentSources,
      merchants,
      categories,
      tags,
      evidence,
      userPreferences,
      duplicateGroups: duplicateGroups,
      statements: statements,
      merchantAliases: merchantAliases,
      merchantNormalizationPatterns: merchantPatterns,
      merchantMatchingConfiguration: merchantMatchingConfiguration,
      paymentSettlements: paymentSettlements,
    ),
  );
  return transactions;
}
