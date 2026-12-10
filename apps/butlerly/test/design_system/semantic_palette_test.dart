import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/theme/butlerly_button_palette.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('surface hierarchy and control contrast across all nine palettes', () {
    for (final accent in ButlerlyColorTheme.values) {
      for (final theme in [
        AppTheme.lightFor(accent),
        AppTheme.navyFor(accent),
        AppTheme.darkFor(accent),
      ]) {
        final colors = theme.extension<ButlerlySemanticColors>()!;
        expect(
          colors.cardSurface.computeLuminance(),
          greaterThan(colors.background.computeLuminance()),
        );
        expect(
          colors.subtleSurface.computeLuminance(),
          greaterThan(colors.cardSurface.computeLuminance()),
        );
        expect(
          colors.elevatedSurface.computeLuminance(),
          greaterThanOrEqualTo(colors.subtleSurface.computeLuminance()),
        );
        for (final surface in [
          colors.background,
          colors.cardSurface,
          colors.subtleSurface,
          colors.elevatedSurface,
          colors.inputSurface,
        ]) {
          for (final text in [
            colors.primaryText,
            colors.secondaryText,
            colors.tertiaryText,
            colors.success,
            colors.error,
            colors.warning,
            colors.info,
          ]) {
            expect(_contrast(text, surface), greaterThanOrEqualTo(4.5));
          }
        }
        expect(
          _contrast(colors.inputBorder, colors.inputSurface),
          greaterThanOrEqualTo(3),
        );
      }
    }
  });

  test('dark mode uses near-black canvas and layered neutral surfaces', () {
    final colors = AppTheme.dark.extension<ButlerlySemanticColors>()!;
    expect(colors.background, const Color(0xFF0D0D0D));
    expect(colors.cardSurface, const Color(0xFF202020));
    expect(colors.surface, const Color(0xFF202020));
    expect(colors.elevatedSurface, const Color(0xFF404040));
    expect(colors.subtleSurface, const Color(0xFF333333));
    expect(colors.overlaySurface, const Color(0xFF404040));
    expect(colors.sheetSurface, const Color(0xFF404040));
    expect(colors.footerSurface, const Color(0xFF202020));
    expect(colors.primaryText, const Color(0xFFF2F2F2));
    expect(colors.secondaryText, const Color(0xFFB4B4B4));
    expect(colors.tertiaryText, const Color(0xFFACACAC));
    expect(colors.cardDivider, const Color(0xFF282C30));
    expect(colors.border, const Color(0xFF282C30));
    expect(
      _contrast(colors.secondaryText, colors.cardSurface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrast(colors.tertiaryText, colors.elevatedSurface),
      greaterThanOrEqualTo(4.5),
    );
  });

  test(
    'light mode matches the approved off-white background specification',
    () {
      final colors = AppTheme.light.extension<ButlerlySemanticColors>()!;
      expect(colors.background, const Color(0xFFE2E7EF));
      expect(colors.cardSurface, const Color(0xFFF2F4F8));
      expect(colors.surface, const Color(0xFFF2F4F8));
      expect(colors.elevatedSurface, const Color(0xFFFFFFFF));
      expect(colors.subtleSurface, const Color(0xFFFFFFFF));
      expect(colors.overlaySurface, const Color(0xFFFFFFFF));
      expect(colors.sheetSurface, const Color(0xFFFFFFFF));
      expect(colors.footerSurface, const Color(0xFFE2E7EF));
      expect(colors.primaryText, const Color(0xFF151E2B));
      expect(colors.secondaryText, const Color(0xFF516278));
      expect(colors.tertiaryText, const Color(0xFF59697F));
      expect(colors.cardDivider, const Color(0xFFD5DEE9));
      expect(colors.border, const Color(0xFFD5DEE9));
      expect(colors.brand, const Color(0xFF7A1E3A));
      expect(
        colors.cardSurface.computeLuminance(),
        greaterThan(colors.background.computeLuminance()),
      );
      expect(
        colors.subtleSurface.computeLuminance(),
        greaterThan(colors.cardSurface.computeLuminance()),
      );
    },
  );

  test('shared controls use the approved light and dark color roles', () {
    expect(
      ButlerlySemanticColors.light.controlPrimary,
      const Color(0xFF244D79),
    );
    expect(ButlerlySemanticColors.dark.controlPrimary, const Color(0xFFC76F8B));

    for (final colorTheme in ButlerlyColorTheme.values) {
      for (final theme in [
        AppTheme.lightFor(colorTheme),
        AppTheme.darkFor(colorTheme),
      ]) {
        final colors = theme.extension<ButlerlySemanticColors>()!;
        final buttons = ButlerlyButtonPalette.resolve(
          colors: colors,
          brightness: theme.brightness,
        );
        expect(buttons.primaryFill, colors.controlPrimary);
        expect(buttons.secondaryFill, colors.secondaryActionSurface);
        expect(buttons.secondaryBorder, colors.border);
        expect(buttons.secondaryText, colors.primaryText);
        expect(buttons.tertiaryFill, colors.tertiaryActionSurface);
        expect(buttons.chipFill, buttons.tertiaryFill);
        expect(buttons.chipBorder, colors.border);
        expect(buttons.segmentFill, colors.segmentSurface);
        expect(buttons.segmentBorder, colors.border);
        expect(
          _contrast(theme.colorScheme.primary, theme.colorScheme.onPrimary),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });

  test('light text and secondary actions use distinct contrasted surfaces', () {
    for (final palette in ButlerlyColorTheme.values) {
      final theme = AppTheme.lightFor(palette);
      final colors = theme.extension<ButlerlySemanticColors>()!;
      final buttons = ButlerlyButtonPalette.resolve(
        colors: colors,
        brightness: theme.brightness,
      );
      expect(
        theme.textButtonTheme.style?.backgroundColor?.resolve({}),
        buttons.tertiaryFill,
      );
      expect(
        theme.outlinedButtonTheme.style?.backgroundColor?.resolve({}),
        buttons.secondaryFill,
      );
      expect(buttons.tertiaryFill, isNot(buttons.secondaryFill));
      expect(theme.textButtonTheme.style?.side?.resolve({}), BorderSide.none);
      expect(
        theme.filledButtonTheme.style?.backgroundColor?.resolve({}),
        theme.colorScheme.primary,
      );
    }
  });

  test('dialogs, sheets, snackbars and pages use the dedicated colors', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final colors = theme.extension<ButlerlySemanticColors>()!;
      expect(theme.scaffoldBackgroundColor, colors.background);
      expect(theme.cardTheme.color, colors.cardSurface);
      expect(theme.dialogTheme.backgroundColor, colors.overlaySurface);
      expect(theme.bottomSheetTheme.backgroundColor, colors.sheetSurface);
      expect(theme.bottomSheetTheme.modalBackgroundColor, colors.sheetSurface);
      expect(theme.snackBarTheme.backgroundColor, colors.overlaySurface);
    }
  });

  test('semantic surface roles survive theme overrides and interpolation', () {
    const custom = Color(0xFF345678);
    final dark = ButlerlySemanticColors.dark;
    final light = ButlerlySemanticColors.light;
    expect(dark.copyWith(footerSurface: custom).footerSurface, custom);
    expect(dark.copyWith(sheetSurface: custom).sheetSurface, custom);
    expect(dark.copyWith(overlaySurface: custom).overlaySurface, custom);
    expect(dark.lerp(light, 0).sheetSurface, dark.sheetSurface);
    expect(dark.lerp(light, 1).overlaySurface, light.overlaySurface);
    expect(dark.lerp(light, 1).footerSurface, light.footerSurface);
  });

  test('footer icon accents have accessible contrast in both modes', () {
    for (final theme in ButlerlyColorTheme.values) {
      final lightTheme = AppTheme.lightFor(theme);
      final darkTheme = AppTheme.darkFor(theme);
      final light = lightTheme.extension<ButlerlySemanticColors>()!;
      final dark = darkTheme.extension<ButlerlySemanticColors>()!;
      expect(
        _contrast(light.navigationSelectedIcon, light.footerSurface),
        greaterThanOrEqualTo(3),
      );
      expect(
        _contrast(dark.navigationSelectedIcon, dark.footerSurface),
        greaterThanOrEqualTo(3),
      );
    }
  });

  testWidgets('cards use solid fills in light and dark mode', (tester) async {
    Widget card() => const Scaffold(
      body: Center(child: ButlerlyCard(child: Text('Sample card'))),
    );

    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(MaterialApp(theme: theme, home: card()));
      await tester.pumpAndSettle();
      final widget = tester.widget<Card>(find.byType(Card).first);
      final colors = theme.extension<ButlerlySemanticColors>()!;
      expect(widget.color ?? theme.cardTheme.color, colors.cardSurface);
      final ink = tester.widget<Ink>(
        find
            .descendant(of: find.byType(Card).first, matching: find.byType(Ink))
            .first,
      );
      expect((ink.decoration as BoxDecoration?)?.gradient, isNull);
      expect(tester.takeException(), isNull);
    }
  });
}

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  final light = a > b ? a : b;
  final dark = a > b ? b : a;
  return (light + 0.05) / (dark + 0.05);
}
