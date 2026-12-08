import 'package:butlerly/design_system/components/butlerly_financial_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('financial fields retain caller-owned text and validation', (
    tester,
  ) async {
    final amount = TextEditingController(text: '001.2300');
    final currency = TextEditingController(text: 'usd');
    final form = GlobalKey<FormState>();
    addTearDown(amount.dispose);
    addTearDown(currency.dispose);
    String? amountSeen;
    String? currencySeen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            key: form,
            child: Column(
              children: [
                ButlerlyAmountField(
                  controller: amount,
                  decoration: const InputDecoration(labelText: 'Amount'),
                  validator: (value) {
                    amountSeen = value;
                    return value == 'bad' ? 'Invalid amount' : null;
                  },
                ),
                ButlerlyCurrencyField(
                  controller: currency,
                  decoration: const InputDecoration(labelText: 'Currency'),
                  validator: (value) {
                    currencySeen = value;
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(form.currentState!.validate(), isTrue);
    expect(amountSeen, '001.2300');
    expect(currencySeen, 'usd');
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(
      fields.first.keyboardType,
      const TextInputType.numberWithOptions(decimal: true),
    );
    expect(fields.last.textCapitalization, TextCapitalization.characters);
    await tester.enterText(find.byType(TextField).first, 'bad');
    expect(form.currentState!.validate(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Invalid amount'), findsOneWidget);
    expect(amount.text, 'bad');
    expect(currency.text, 'usd');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('money layout preserves the 280 pixel content threshold', (
    tester,
  ) async {
    const amountKey = ValueKey('amount');
    const currencyKey = ValueKey('currency');
    for (final width in [279.0, 280.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: const ButlerlyMoneyField(
                  amountField: SizedBox(key: amountKey, height: 40),
                  currencyField: SizedBox(key: currencyKey, height: 40),
                ),
              ),
            ),
          ),
        ),
      );
      final a = tester.getTopLeft(find.byKey(amountKey));
      final c = tester.getTopLeft(find.byKey(currencyKey));
      if (width < 280) {
        expect(c.dy - a.dy, 56);
      } else {
        expect(c.dy, a.dy);
        expect(tester.getSize(find.byKey(currencyKey)).width, 112);
      }
    }
  });

  testWidgets('real financial fields reflow with large text', (tester) async {
    final amount = TextEditingController(text: '1250.50');
    final currency = TextEditingController(text: 'USD');
    addTearDown(amount.dispose);
    addTearDown(currency.dispose);
    const amountKey = ValueKey('large-amount');
    const currencyKey = ValueKey('large-currency');
    for (final width in [280.0, 500.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: Center(
                child: SizedBox(
                  width: width,
                  child: ButlerlyMoneyField(
                    amountField: ButlerlyAmountField(
                      fieldKey: amountKey,
                      controller: amount,
                      decoration: const InputDecoration(labelText: 'Importe'),
                      validator: (_) => null,
                    ),
                    currencyField: ButlerlyCurrencyField(
                      fieldKey: currencyKey,
                      controller: currency,
                      decoration: const InputDecoration(labelText: 'Moneda'),
                      validator: (_) => null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final a = tester.getRect(find.byKey(amountKey));
      final c = tester.getRect(find.byKey(currencyKey));
      if (width == 280) {
        expect(c.top, greaterThan(a.bottom));
      } else {
        expect(c.top, a.top);
        expect(c.width, closeTo(145.6, 0.01));
      }
      expect(amount.text, '1250.50');
      expect(currency.text, 'USD');
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('fields preserve read-only and disabled distinctions', (
    tester,
  ) async {
    final amount = TextEditingController(text: '0');
    final currency = TextEditingController(text: 'USD');
    final focus = FocusNode();
    addTearDown(amount.dispose);
    addTearDown(currency.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ButlerlyAmountField(
                controller: amount,
                focusNode: focus,
                readOnly: true,
                decoration: const InputDecoration(labelText: 'Amount'),
                validator: (_) => null,
              ),
              ButlerlyCurrencyField(
                controller: currency,
                enabled: false,
                decoration: const InputDecoration(labelText: 'Currency'),
                validator: (_) => null,
              ),
            ],
          ),
        ),
      ),
    );
    final amountField = tester.widget<TextField>(find.byType(TextField).first);
    final currencyField = tester.widget<TextField>(find.byType(TextField).last);
    expect(amountField.readOnly, isTrue);
    expect(amountField.enabled, isNot(false));
    expect(amountField.focusNode, same(focus));
    expect(currencyField.enabled, isFalse);
    expect(amount.text, '0');
    expect(currency.text, 'USD');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
