import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_payment_source_icon.dart';
import 'package:butlerly/design_system/theme/butlerly_responsive_design_tokens.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_category_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_transaction_item.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('large text preserves localized transaction identity', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.platformDispatcher.textScaleFactorTestValue = 2;
    const title = '很长的商户名称用于验证交易记录的完整显示';
    const category = '家庭日常生活费用';
    const subcategory = '超市购物及其他家庭日常用品';
    const source = 'Travel Visa •••• 0042';
    const date = '2026年12月11日 星期五';
    for (final width in [320.0, 390.0]) {
      tester.view.physicalSize = Size(width, 1200);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: ButlerlyRecordRow(
                title: title,
                amount: '123456.78',
                currency: 'USD',
                categoryLabel: category,
                subcategoryLabel: subcategory,
                paymentSource: source,
                meta: date,
                showDate: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final value in [title, category, subcategory, source, date]) {
        final label = find.text(value);
        expect(label, findsOneWidget);
        final text = tester.widget<Text>(label);
        expect(text.maxLines, isNull);
        expect(text.softWrap, isTrue);
        expect(text.overflow, isNot(TextOverflow.ellipsis));
        expect(tester.getSize(label).width, greaterThan(0));
      }
      final amount = tester.widget<Text>(find.text('−123456.78 USD'));
      expect(amount.maxLines, isNull);
      expect(amount.softWrap, isTrue);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('narrow payment labels retain the stored card identifier', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 840);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);
    for (final scale in [1.0, 2.0]) {
      tester.view.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.navy,
          home: const Scaffold(
            body: ButlerlyRecordRow(
              title: 'Costco',
              amount: '35.00',
              currency: 'USD',
              categoryLabel: 'Dining',
              paymentSource: 'Very long credit card name •••• 9988',
              compactPaymentSource: 'Very long credit card name •9988',
              paymentSourceMark: 'visa',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = find.text(
        scale == 1.0
            ? 'Very long credit card name •9988'
            : 'Very long credit card name •••• 9988',
      );
      expect(label, findsOneWidget);
      final text = tester.widget<Text>(label);
      expect(text.softWrap, isTrue);
      expect(text.maxLines, isNull);
      expect(text.overflow, isNull);
      expect(tester.getSize(label).width, greaterThan(0));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('compact row aligns identity and financial columns', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: ButlerlyRecordRow(
            title: 'ARCO',
            amount: '65.00',
            currency: 'USD',
            categoryLabel: 'Transportation',
            subcategoryLabel: 'Fuel',
            paymentSource: 'Cash',
            meta: 'Dec 8, 2026',
            showDate: true,
          ),
        ),
      ),
    );
    final amount = find.text('−65.00 USD');
    final date = find.text('Dec 8, 2026');
    expect(
      tester.getTopRight(amount).dx,
      closeTo(tester.getTopRight(date).dx, 1),
    );
    expect(
      tester.getTopLeft(amount).dy,
      closeTo(tester.getTopLeft(find.text('ARCO')).dy, 1),
    );
    final source = find.byKey(const ValueKey('transaction-row-payment-source'));
    final classification = find.text('Transportation · Fuel');
    expect(classification, findsOneWidget);
    expect(find.byType(ButlerlyCategoryBadge), findsNothing);
    expect(tester.getCenter(date).dy, closeTo(tester.getCenter(source).dy, 1));
    expect(
      tester.getTopLeft(source).dx,
      closeTo(tester.getTopLeft(classification).dx, 1),
    );
    expect(
      tester.getTopLeft(source).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(classification).dy),
    );
    expect(
      find.byKey(const ValueKey('transaction-row-vertical-separator')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('transaction-row-gradient')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    tester.view.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(amount).maxLines, isNull);
    expect(tester.widget<Text>(amount).softWrap, isTrue);
    expect(find.byType(ButlerlyCategoryBadge), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('payment marks use responsive metadata lines', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [
      const Size(390, 840),
      const Size(900, 1000),
      const Size(1200, 900),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: ButlerlyRecordRow(
              title: 'Restaurant',
              amount: '35.00',
              currency: 'USD',
              categoryLabel: 'Dining',
              subcategoryLabel: 'Restaurants',
              paymentSource: 'WeChat Pay',
              paymentSourceMark: 'wechatPay',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final category = find.text(
        size.width < ButlerlySize.compactBreakpoint
            ? 'Dining · Restaurants'
            : 'Dining · Restaurants ·',
      );
      final payment = find.text('WeChat Pay');
      final sourceRow = find.byKey(
        const ValueKey('transaction-row-payment-source'),
      );
      expect(category, findsOneWidget);
      expect(payment, findsOneWidget);
      expect(sourceRow, findsOneWidget);
      final paymentIcon = tester.widget<ButlerlyPaymentMarkIcon>(
        find.descendant(
          of: sourceRow,
          matching: find.byType(ButlerlyPaymentMarkIcon),
        ),
      );
      expect(paymentIcon.mark, 'wechatPay');
      expect(
        paymentIcon.size,
        size.width < ButlerlySize.compactBreakpoint ? 24 : 18,
      );
      if (size.width < ButlerlySize.compactBreakpoint) {
        expect(
          tester.getTopLeft(sourceRow).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(category).dy),
        );
      } else {
        expect(
          tester.getTopLeft(sourceRow).dy,
          closeTo(tester.getTopLeft(category).dy, 4),
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('compact card marks use a 32 by 16 background', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 840);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final (mark, inset) in [
      ('visa', 4.0),
      ('discover', 2.0),
      ('mastercard', 6.0),
      ('americanExpress', 9.0),
      ('wechatPay', 9.0),
      ('paypal', 9.0),
      ('alipay', 9.0),
      ('venmo', 1.0),
      ('cash', 4.0),
      ('account', 4.0),
      ('wallet', 4.0),
      ('other', 4.0),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.navy,
          home: Scaffold(
            body: ButlerlyRecordRow(
              title: 'Costco',
              amount: '35.00',
              currency: 'USD',
              categoryLabel: 'Dining',
              paymentSource: 'Card',
              paymentSourceMark: mark,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final background = find.byKey(
        const ValueKey('transaction-row-card-mark-background'),
      );
      expect(tester.getSize(background), const Size(32, 16));
      final decoration =
          tester.widget<Container>(background).decoration as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(3));
      final padding = find.descendant(
        of: background,
        matching: find.byKey(const ValueKey('payment-source-artwork-padding')),
      );
      expect(
        tester.widget<Padding>(padding).padding,
        EdgeInsets.symmetric(
          horizontal: inset,
          vertical:
              const {
                'americanExpress',
                'wechatPay',
                'paypal',
                'alipay',
              }.contains(mark)
              ? 1
              : 0,
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('payment icon is absent without a payment source', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: ButlerlyRecordRow(
            title: 'Cashless unknown',
            amount: '10.00',
            currency: 'USD',
            categoryLabel: 'Other',
          ),
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey('transaction-row-payment-source')),
      findsNothing,
    );
    expect(find.byType(ButlerlyPaymentMarkIcon), findsNothing);
  });

  testWidgets('possible duplicate indicator is accessible and navigable', (
    tester,
  ) async {
    var openedReview = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyRecordRow(
            title: 'Coffee',
            amount: '25.00',
            currency: 'USD',
            possibleDuplicate: true,
            possibleDuplicateLabel: 'Possible duplicate',
            onPossibleDuplicateTap: () => openedReview = true,
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Possible duplicate'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.warning_amber_rounded));
    expect(openedReview, isTrue);
  });

  testWidgets('non-duplicate rows do not render the indicator', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: ButlerlyRecordRow(
            title: 'Coffee',
            amount: '25.00',
            currency: 'USD',
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
  });

  testWidgets('common item renders compact three-line expense metadata', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyTransactionListItem(
            title: 'Safeway Store',
            subtitle: 'Food & Dining · Groceries · Personal',
            meta: 'Aug 14, 2026',
            amount: '42.19',
            currency: 'USD',
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    expect(find.text('42.19 USD'), findsOneWidget);
    expect(find.text('Safeway Store'), findsOneWidget);
    expect(find.text('Food & Dining · Groceries · Personal'), findsOneWidget);
    expect(find.text('Aug 14, 2026'), findsOneWidget);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('canonical item uses signed amounts and renders optional tags', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyRecordRow(
            title: 'Whole Foods',
            amount: '82.47',
            currency: 'USD',
            categoryLabel: 'Groceries',
            subcategoryLabel: 'Supermarket',
            paymentSource: 'Visa ••••8421',
            tags: const ['Vacation', 'Family'],
            meta: 'Sep 2, 2026',
            showDate: true,
            possibleDuplicate: true,
            possibleDuplicateLabel: 'Possible duplicate',
          ),
        ),
      ),
    );

    expect(find.text('−82.47 USD'), findsOneWidget);
    expect(find.text('Groceries · Supermarket'), findsOneWidget);
    expect(find.text('Visa ••••8421'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('transaction-row-payment-source')),
      findsOneWidget,
    );
    expect(find.text('Vacation · Family'), findsOneWidget);
    expect(find.text('Sep 2, 2026'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Sep 2, 2026')).dy,
      closeTo(
        tester
            .getCenter(
              find.byKey(const ValueKey('transaction-row-payment-source')),
            )
            .dy,
        1,
      ),
    );
    expect(find.byIcon(Icons.arrow_downward_rounded), findsNothing);
    expect(
      tester.getTopLeft(find.text('Possible duplicate')).dy,
      greaterThan(tester.getTopLeft(find.text('Vacation · Family')).dy),
    );
    expect(
      tester.getTopLeft(find.byIcon(Icons.warning_amber_rounded)).dy,
      greaterThan(tester.getTopLeft(find.text('−82.47 USD')).dy),
    );
  });

  testWidgets(
    'canonical item keeps amount trailing with selection control and date below',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ButlerlyRecordRow(
              title: 'Whole Foods',
              amount: '82.47',
              currency: 'USD',
              categoryLabel: 'Groceries',
              meta: 'Sep 2, 2026',
              showDate: true,
              selectionControl: const SizedBox(
                width: ButlerlySize.minimumTarget,
                height: ButlerlySize.minimumTarget,
                child: Icon(Icons.check_box_outline_blank),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.getTopRight(find.text('−82.47 USD')).dx,
        closeTo(
          tester.getTopLeft(find.byIcon(Icons.check_box_outline_blank)).dx,
          0.01,
        ),
      );
      expect(
        tester.getTopLeft(find.text('Sep 2, 2026')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text('Groceries')).dy),
      );
    },
  );

  testWidgets('long canonical titles wrap above date metadata', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyRecordRow(
            title: 'A very long merchant description that must be truncated',
            amount: '82.47',
            currency: 'USD',
            categoryLabel: 'Groceries',
            meta: 'Sep 2, 2026',
            showDate: true,
            tags: const ['Vacation', 'Family'],
            possibleDuplicate: true,
            possibleDuplicateLabel: 'Possible duplicate',
          ),
        ),
      ),
    );

    final title = tester.widget<Text>(
      find.textContaining('A very long merchant description'),
    );
    final date = tester.widget<Text>(find.text('Sep 2, 2026'));
    expect(title.maxLines, isNull);
    expect(title.softWrap, isTrue);
    expect(date.maxLines, isNull);
    expect(date.softWrap, isTrue);
    expect(
      tester.getTopLeft(find.text('−82.47 USD')).dy,
      lessThan(tester.getTopLeft(find.text('Sep 2, 2026')).dy),
    );
    expect(
      tester.getTopRight(find.text('−82.47 USD')).dx,
      closeTo(tester.getTopRight(find.text('Sep 2, 2026')).dx, 1),
    );
    expect(
      tester.getSize(find.byType(ButlerlyRecordRow)).height,
      greaterThanOrEqualTo(ButlerlyTransactionItemTokens.minTouchHeight),
    );
  });

  testWidgets(
    'canonical item keeps needs-review visible without duplicate line',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ButlerlyRecordRow(
              title: 'Pending merchant',
              amount: '10.00',
              currency: 'USD',
              categoryLabel: 'Groceries',
              needsReview: true,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.text('Needs review'), findsOneWidget);
    },
  );

  testWidgets('canonical income item uses a plus sign', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyRecordRow(
            title: 'Payroll',
            amount: '4820.00',
            currency: 'USD',
            categoryLabel: 'Income',
            isIncome: true,
          ),
        ),
      ),
    );

    expect(find.text('+4820.00 USD'), findsOneWidget);
  });

  testWidgets('navigable item preserves tap behavior with a chevron', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyTransactionListItem(
            title: 'Coffee',
            amount: '4.00',
            currency: 'USD',
            meta: 'Aug 14, 2026',
            onTap: () => tapped = true,
            showNavigationIndicator: true,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    await tester.tap(find.text('Coffee'));
    expect(tapped, isTrue);
  });

  testWidgets('dashboard item orders title, category, metadata, and date', (
    tester,
  ) async {
    const category =
        'Very long localized category label that should remain readable';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: ButlerlyTransactionListItem(
              title: 'Coffee shop purchase',
              amount: '42.19',
              currency: 'USD',
              categoryLabel: category,
              subcategoryLabel: 'Restaurants',
              paymentSource: 'Visa ••••8421',
              meta: 'Aug 14, 2026',
              showDate: true,
              showCategoryPill: true,
              showNavigationIndicator: true,
              needsReview: true,
              variant: ButlerlyTransactionRowVariant.dashboard,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('$category · Restaurants'), findsOneWidget);
    expect(find.textContaining('Restaurants'), findsOneWidget);
    expect(find.textContaining('Visa ••••8421'), findsOneWidget);
    expect(find.text('Aug 14, 2026'), findsOneWidget);
    expect(find.text('Needs review'), findsNothing);
    expect(find.text('−42.19 USD'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(ButlerlyTransactionListItem)).label,
      contains('Coffee shop purchase'),
    );
    expect(
      tester.getSemantics(find.byType(ButlerlyTransactionListItem)).label,
      contains(category),
    );
    expect(
      tester.getSemantics(find.byType(ButlerlyTransactionListItem)).label,
      contains('Aug 14, 2026'),
    );
    final categoryText = tester.widget<Text>(
      find.text('$category · Restaurants'),
    );
    expect(categoryText.maxLines, isNull);
    expect(categoryText.overflow, isNull);
    expect(categoryText.softWrap, isTrue);
    expect(
      tester.getTopLeft(find.text('−42.19 USD')).dy,
      closeTo(tester.getTopLeft(find.text('Coffee shop purchase')).dy, 0.1),
    );
    expect(
      tester.getTopLeft(find.text('$category · Restaurants')).dy,
      greaterThan(tester.getTopLeft(find.text('Coffee shop purchase')).dy),
    );
    expect(
      tester.getTopLeft(find.textContaining('Visa ••••8421')).dy,
      greaterThan(tester.getTopLeft(find.textContaining('Restaurants')).dy),
    );
    expect(
      tester.getCenter(find.text('Aug 14, 2026')).dy,
      closeTo(
        tester
            .getCenter(
              find.byKey(const ValueKey('transaction-row-payment-source')),
            )
            .dy,
        1,
      ),
    );
  });

  testWidgets('dashboard row forwards persisted custom category color', (
    tester,
  ) async {
    const customColorId = ButlerlyCategoryColorId.teal;
    final categoryColor = ButlerlyCategoryColors.color(customColorId);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: ButlerlyTransactionListItem(
            title: 'Custom purchase',
            amount: '18.00',
            currency: 'USD',
            categoryId: 'custom.category.work',
            categoryColorId: customColorId,
            categoryLabel: 'Work projects',
            showCategoryPill: true,
            variant: ButlerlyTransactionRowVariant.dashboard,
          ),
        ),
      ),
    );

    expect(find.byType(ButlerlyCategoryBadge), findsNothing);
    final icon = find.byKey(const Key('transaction-leading-icon'));
    final decoratedBox = tester.widget<DecoratedBox>(
      find.descendant(of: icon, matching: find.byType(DecoratedBox)),
    );
    final decoration = decoratedBox.decoration as BoxDecoration;
    expect(
      decoration.gradient,
      ButlerlyTransactionItemTokens.iconGradient(categoryColor),
    );
    expect(find.text('Work projects'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard metadata omits separators for missing values', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              ButlerlyTransactionListItem(
                title: 'Subcategory only',
                amount: '10.00',
                currency: 'USD',
                categoryLabel: 'Food',
                subcategoryLabel: 'Restaurants',
                meta: 'Sep 12, 2026',
                showDate: true,
                showCategoryPill: true,
                variant: ButlerlyTransactionRowVariant.dashboard,
              ),
              ButlerlyTransactionListItem(
                title: 'Payment source only',
                amount: '11.00',
                currency: 'USD',
                categoryLabel: 'Food',
                paymentSource: 'Visa',
                meta: 'Sep 11, 2026',
                showDate: true,
                showCategoryPill: true,
                variant: ButlerlyTransactionRowVariant.dashboard,
              ),
              ButlerlyTransactionListItem(
                title: 'No metadata',
                amount: '12.00',
                currency: 'USD',
                categoryLabel: 'Food',
                meta: 'Sep 10, 2026',
                showDate: true,
                showCategoryPill: true,
                variant: ButlerlyTransactionRowVariant.dashboard,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Food · Restaurants'), findsOneWidget);
    expect(find.text('Visa'), findsOneWidget);
    expect(find.text('Restaurants · Visa'), findsNothing);
    expect(find.text(' · '), findsNothing);
  });

  testWidgets('non-navigable item omits the trailing chevron', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: ButlerlyTransactionListItem(
            title: 'Coffee',
            amount: '4.00',
            currency: 'USD',
            meta: 'Aug 14, 2026',
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
  });

  testWidgets('non-navigation tap does not imply a trailing chevron', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyTransactionListItem(
            title: 'Select me',
            amount: '4.00',
            currency: 'USD',
            onTap: () {},
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
  });

  testWidgets('transaction direction and review semantics are localized', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: ButlerlyTransactionListItem(
            title: 'Compra',
            amount: '4.00',
            currency: 'EUR',
            isIncome: true,
            needsReview: true,
          ),
        ),
      ),
    );

    expect(
      tester
          .widget<Icon>(find.byIcon(Icons.arrow_upward_rounded))
          .semanticLabel,
      'Ingresos',
    );
    expect(find.bySemanticsLabel('Necesita revisión'), findsOneWidget);
  });

  testWidgets('income uses upward direction and list rows use spacing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyTransactionList(
            children: const [
              ButlerlyTransactionListItem(
                title: 'Salary',
                amount: '100.00',
                currency: 'USD',
                isIncome: true,
              ),
              ButlerlyTransactionListItem(
                title: 'Coffee',
                amount: '4.00',
                currency: 'USD',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
    final rows = find.byKey(const ValueKey('transaction-row-gradient'));
    expect(rows, findsNWidgets(2));
    expect(
      tester.getTopLeft(rows.last).dy - tester.getBottomLeft(rows.first).dy,
      closeTo(ButlerlyTransactionItemTokens.rowGap, 1),
    );
  });

  testWidgets('item typography comes from semantic transaction styles', (
    tester,
  ) async {
    final theme = AppTheme.light.copyWith(
      textTheme: AppTheme.light.textTheme.copyWith(
        titleMedium: const TextStyle(fontSize: 31, fontWeight: FontWeight.w300),
        bodyMedium: const TextStyle(fontSize: 23),
        bodySmall: const TextStyle(fontSize: 17),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: const ButlerlyTransactionListItem(
            title: 'Description',
            subtitle: 'Metadata',
            meta: 'Jan 1, 2026',
            amount: '1.00',
            currency: 'USD',
          ),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.text('1.00 USD')).style?.fontSize,
      ButlerlyTransactionTypographyTokens.compact.amount,
    );
    expect(
      tester.widget<Text>(find.text('Description')).style?.fontSize,
      ButlerlyTransactionTypographyTokens.compact.title,
    );
    expect(
      tester.widget<Text>(find.text('Description')).style?.fontWeight,
      FontWeight.w600,
    );
    expect(
      tester.widget<Text>(find.text('Description')).style?.color,
      AppTheme.light.extension<ButlerlySemanticColors>()!.primaryText,
    );
    expect(
      tester.widget<Text>(find.text('Metadata')).style?.fontSize,
      ButlerlyTransactionTypographyTokens.compact.metadata,
    );
    expect(
      ButlerlyTransactionItemTokens.horizontalInset,
      ButlerlySpacing.compact,
    );
    expect(ButlerlyTransactionItemTokens.topPadding, ButlerlySpacing.small);
    expect(ButlerlyTransactionItemTokens.bottomPadding, ButlerlySpacing.small);
    expect(ButlerlyTransactionItemTokens.dividerInset, ButlerlySpacing.compact);
    expect(
      ButlerlyTransactionItemTokens.minTouchHeight,
      ButlerlyTransactionItemTokens.leadingIconSize +
          ButlerlyTransactionItemTokens.topPadding +
          ButlerlyTransactionItemTokens.bottomPadding,
    );
  });

  testWidgets('shared transaction rows adapt to Compact Medium and Wide', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final entry in [
      (size: const Size(390, 844), title: 15.0, meta: 12.0, badge: 12.0),
      (size: const Size(900, 1200), title: 15.0, meta: 14.0, badge: 12.0),
      (size: const Size(1200, 800), title: 15.0, meta: 14.0, badge: 12.0),
    ]) {
      tester.view.physicalSize = entry.size;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: ButlerlyRecordRow(
              title: 'Coffee',
              amount: '20.00',
              currency: 'USD',
              categoryLabel: 'Food',
              showCategoryPill: true,
              paymentSource: 'Visa',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.text('Coffee')).style?.fontSize,
        entry.title,
      );
      expect(
        tester.widget<Text>(find.text('−20.00 USD')).style?.fontSize,
        entry.size.width < ButlerlySize.compactBreakpoint ? 15.0 : 16.0,
      );
      expect(
        tester.widget<Text>(find.text('Visa')).style?.fontSize,
        entry.meta,
      );
      expect(
        tester.widget<Text>(find.text('Food')).style?.fontSize,
        entry.size.width < ButlerlySize.compactBreakpoint
            ? entry.meta
            : entry.badge,
      );
      expect(
        tester.getSize(find.byType(ButlerlyRecordRow)).height,
        greaterThanOrEqualTo(72),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('combined metadata and tags use semantic compact spacing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyRecordRow(
            title: 'Whole Foods',
            amount: '20.00',
            currency: 'USD',
            categoryLabel: 'Food',
            paymentSource: 'Visa',
            tags: const ['Groceries'],
          ),
        ),
      ),
    );

    final metadata = tester.getRect(
      find.byKey(const ValueKey('transaction-row-payment-source')),
    );
    final tags = tester.getRect(find.text('Groceries'));
    expect(
      tester.getTopLeft(find.text('Visa')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text('Food')).dy),
    );
    expect(
      tags.top - metadata.bottom,
      greaterThanOrEqualTo(ButlerlyTransactionItemTokens.metadataSpacing),
    );
    expect(ButlerlyTransactionItemTokens.metadataSpacing, ButlerlySpacing.xxs);
  });
}
