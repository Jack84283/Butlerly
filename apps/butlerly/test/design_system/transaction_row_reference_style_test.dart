import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/theme/butlerly_responsive_design_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_transaction_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('canonical transaction row follows reference hierarchy', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SizedBox(
            width: 390,
            child: ButlerlyRecordRow(
              title: 'Whole Foods Market',
              amount: '82.47',
              currency: 'USD',
              categoryLabel: 'Groceries',
              subcategoryLabel: 'Supermarket',
              paymentSource: 'Visa ••••8421',
              meta: 'Sep 2, 2026',
              showDate: true,
            ),
          ),
        ),
      ),
    );

    final title = find.text('Whole Foods Market');
    final amount = find.text('−82.47 USD');
    final metadata = find.text('Groceries · Supermarket');
    final source = find.byKey(const ValueKey('transaction-row-payment-source'));
    final date = find.text('Sep 2, 2026');
    final leadingIcon = find.byKey(const Key('transaction-leading-icon'));

    expect(title, findsOneWidget);
    expect(amount, findsOneWidget);
    expect(find.byType(ButlerlyCategoryBadge), findsNothing);
    expect(metadata, findsOneWidget);
    expect(find.text('Visa ••••8421'), findsOneWidget);
    expect(source, findsOneWidget);
    expect(date, findsOneWidget);
    expect(leadingIcon, findsOneWidget);

    final leadingSize = tester.getSize(leadingIcon);
    expect(
      leadingSize.width,
      ButlerlyTransactionItemTokens.compactLeadingIconSize,
    );
    expect(
      leadingSize.height,
      ButlerlyTransactionItemTokens.compactLeadingIconSize,
    );

    final titleText = tester.widget<Text>(title);
    final amountText = tester.widget<Text>(amount);
    final metadataText = tester.widget<Text>(metadata);
    final dateText = tester.widget<Text>(date);

    expect(
      titleText.style?.fontSize,
      ButlerlyTransactionTypographyTokens.compact.title,
    );
    expect(titleText.style?.fontWeight, FontWeight.w600);
    expect(
      amountText.style?.fontSize,
      ButlerlyTransactionTypographyTokens.compact.amount,
    );
    expect(amountText.style?.fontWeight, FontWeight.w600);
    expect(
      metadataText.style?.fontSize,
      ButlerlyTransactionTypographyTokens.compact.metadata,
    );
    expect(
      dateText.style?.fontSize,
      ButlerlyTransactionTypographyTokens.compact.metadata,
    );

    expect(
      tester.getTopLeft(title).dy,
      closeTo(tester.getTopLeft(amount).dy, 1.0),
    );
    expect(
      tester.getTopLeft(metadata).dy,
      greaterThan(tester.getBottomLeft(title).dy),
    );
    expect(tester.getCenter(date).dy, closeTo(tester.getCenter(source).dy, 1));
    expect(
      tester.getTopLeft(source).dy,
      greaterThanOrEqualTo(
        tester.getBottomLeft(metadata).dy +
            ButlerlyTransactionItemTokens.compactPaymentRowSpacing,
      ),
    );
    expect(
      tester.getTopLeft(source).dx,
      closeTo(tester.getTopLeft(metadata).dx, 1),
    );
  });

  testWidgets('dashboard transaction row preserves Home content order', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SizedBox(
            width: 390,
            child: ButlerlyRecordRow(
              title: 'Whole Foods Market',
              amount: '82.47',
              currency: '',
              amountIncludesCurrency: true,
              categoryLabel: 'Food & Drink',
              subcategoryLabel: 'Restaurants',
              paymentSource: 'Visa',
              meta: 'Sep 2, 2026',
              showDate: true,
              showCategoryPill: true,
              variant: ButlerlyTransactionRowVariant.dashboard,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Whole Foods Market'), findsOneWidget);
    expect(find.text('-82.47'), findsOneWidget);
    expect(find.text('Food & Drink · Restaurants'), findsOneWidget);
    expect(find.byType(ButlerlyCategoryBadge), findsNothing);
    expect(find.text('Visa'), findsOneWidget);
    expect(find.text('Sep 2, 2026'), findsOneWidget);

    final rowPadding = find.byWidgetPredicate(
      (widget) =>
          widget is Padding &&
          widget.padding ==
              EdgeInsets.fromLTRB(
                ButlerlyTransactionItemTokens.horizontalInset,
                ButlerlyTransactionItemTokens.compactVerticalPadding,
                ButlerlyTransactionItemTokens.horizontalInset,
                ButlerlyTransactionItemTokens.compactBottomPadding,
              ),
    );
    expect(rowPadding, findsOneWidget);
  });
}
