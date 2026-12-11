import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_payment_source_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('payment plates share geometry and colors in every appearance', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.navy, AppTheme.dark]) {
      for (final compact in [true, false]) {
        for (final mark in [
          ...cardPaymentNetworkLabels.keys,
          ...walletPaymentProviderLabels.keys,
          'cash',
          'account',
          'card',
          'wallet',
          'other',
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Center(
                  child: ButlerlyPaymentMarkIcon(mark: mark, compact: compact),
                ),
              ),
            ),
          );
          final plate = find.byKey(
            ValueKey(
              compact
                  ? 'transaction-row-card-mark-background'
                  : 'payment-source-mark-background',
            ),
          );
          expect(
            tester.getSize(plate),
            compact ? const Size(32, 16) : const Size(48, 32),
          );
          final decoration =
              tester.widget<Container>(plate).decoration! as BoxDecoration;
          expect(decoration.color, Colors.white);
          expect(
            decoration.borderRadius,
            BorderRadius.circular(compact ? 3 : 6),
          );
          if (mark == 'venmo') {
            final artwork = find.byType(SvgPicture);
            final width = tester.getTopRight(artwork).dx -
                tester.getTopLeft(artwork).dx;
            expect(width, closeTo(compact ? 30 : 36, 0.01));
            final padding = find.descendant(
              of: plate,
              matching: find.byKey(
                const ValueKey('payment-source-artwork-padding'),
              ),
            );
            expect(
              tester.widget<Padding>(padding).padding,
              EdgeInsets.symmetric(
                horizontal: compact ? 1 : 6,
                vertical: compact ? 0 : 2,
              ),
            );
          }
          if (mark == 'account') {
            expect(
              tester
                  .widget<Icon>(find.byIcon(Icons.account_balance_outlined))
                  .color,
              const Color(0xFF946B24),
            );
          }
          expect(tester.takeException(), isNull);
        }
      }
    }
  });

  testWidgets('standard plate scales uniformly in narrow form controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 36,
              height: 24,
              child: ButlerlyPaymentMarkIcon(mark: 'venmo'),
            ),
          ),
        ),
      ),
    );
    final plate = find.byKey(const ValueKey('payment-source-mark-background'));
    final painted = tester.getTopRight(plate) - tester.getBottomLeft(plate);
    expect(painted.dx, closeTo(36, 0.01));
    expect(painted.dy.abs(), closeTo(24, 0.01));
    expect(tester.takeException(), isNull);
  });
}
