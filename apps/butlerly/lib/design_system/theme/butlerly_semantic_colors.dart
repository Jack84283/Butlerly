import 'package:flutter/material.dart';

enum ButlerlyColorTheme { butlerRed, skyBlue, green }

/// Tonal surfaces for the local-data protection status.
abstract final class ButlerlyProtectionColors {
  static ({Color surface, Color border, Color iconSurface}) of(
    Brightness brightness,
  ) => brightness == Brightness.dark
      ? (
          surface: const Color(0xFF1E342B),
          border: const Color(0xFF2A4438),
          iconSurface: const Color(0xFF2E875C),
        )
      : (
          surface: const Color(0xFFE5F7ED),
          border: const Color(0xFFCBE6D7),
          iconSurface: const Color(0xFFB6E9CD),
        );
}

@immutable
class ButlerlySemanticColors extends ThemeExtension<ButlerlySemanticColors> {
  const ButlerlySemanticColors({
    required this.background,
    required this.surface,
    required this.dashboardSurface,
    required this.elevatedSurface,
    required this.subtleSurface,
    required this.overlaySurface,
    required this.sheetSurface,
    required this.footerSurface,
    required this.primaryText,
    required this.secondaryText,
    required this.tertiaryText,
    required this.cardDivider,
    required this.border,
    required this.inputBorder,
    required this.focusRing,
    required this.secondaryActionSurface,
    required this.brand,
    required this.brandStrong,
    required this.interactive,
    this.navigationSelectedIcon = const Color(0xFFBD6384),
    required this.controlPrimary,
    this.controlPrimaryText,
    required this.interactiveStrong,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.selection,
    required this.review,
  });

  final Color background;
  final Color surface;
  final Color dashboardSurface;

  /// Canonical surface for card containers across Butlerly.
  Color get cardSurface => dashboardSurface;

  final Color elevatedSurface;
  final Color subtleSurface;

  /// Input and control surfaces are independent of floating overlays.
  Color get inputSurface => secondaryActionSurface;
  Color get tertiaryActionSurface => subtleSurface;
  Color get chipSurface => tertiaryActionSurface;
  Color get segmentSurface => surface;
  Color get destructiveBaseSurface => cardSurface;

  /// Dedicated colors for dialogs, sheets and the floating navigation pill.
  final Color overlaySurface;
  final Color sheetSurface;
  final Color footerSurface;
  final Color primaryText;
  final Color secondaryText;
  final Color tertiaryText;
  final Color cardDivider;
  final Color border;
  final Color inputBorder;
  final Color focusRing;
  final Color secondaryActionSurface;
  final Color brand;
  final Color brandStrong;
  final Color interactive;

  /// Selected footer icon accent shared by light and dark mode.
  /// Independent of text colors for contrast on both navigation surfaces.
  final Color navigationSelectedIcon;

  final Color controlPrimary;
  final Color? controlPrimaryText;
  final Color interactiveStrong;
  final Color success;
  final Color warning;
  final Color error;
  final Color info;
  final Color selection;
  final Color review;

  /// Quiet-premium neutral foundation. Brand palettes only replace the accent
  /// roles so financial semantic colors remain stable and meaningful.
  static const dark = ButlerlySemanticColors(
    background: Color(0xFF0D0D0D),
    surface: Color(0xFF202020),
    dashboardSurface: Color(0xFF202020),
    elevatedSurface: Color(0xFF404040),
    subtleSurface: Color(0xFF333333),
    overlaySurface: Color(0xFF404040),
    sheetSurface: Color(0xFF404040),
    footerSurface: Color(0xFF202020),
    primaryText: Color(0xFFF2F2F2),
    secondaryText: Color(0xFFB4B4B4),
    tertiaryText: Color(0xFFB8B8B8),
    cardDivider: Color(0xFF282C30),
    border: Color(0xFF282C30),
    inputBorder: Color(0xFF858585),
    focusRing: Color(0xFFF6F7F8),
    secondaryActionSurface: Color(0xFF222222),
    brand: Color(0xFF7A1E3A),
    brandStrong: Color(0xFF541127),
    interactive: Color(0xFFF6F7F8),
    navigationSelectedIcon: Color(0xFFBD6384),
    controlPrimary: Color(0xFFC76F8B),
    interactiveStrong: Color(0xFF9A3655),
    success: Color(0xFF4DBA7A),
    warning: Color(0xFFD4A85B),
    error: Color(0xFFEF858B),
    info: Color(0xFF6DA7D8),
    selection: Color(0xFF24141A),
    review: Color(0xFFFFFFFF),
  );

  /// FinIntel light foundation; accents remain independent.
  static const light = ButlerlySemanticColors(
    background: Color(0xFFE2E7EF),
    surface: Color(0xFFF2F4F8),
    dashboardSurface: Color(0xFFF2F4F8),
    elevatedSurface: Color(0xFFFFFFFF),
    subtleSurface: Color(0xFFFFFFFF),
    overlaySurface: Color(0xFFFFFFFF),
    sheetSurface: Color(0xFFFFFFFF),
    footerSurface: Color(0xFFE2E7EF),
    primaryText: Color(0xFF151E2B),
    secondaryText: Color(0xFF516278),
    tertiaryText: Color(0xFF5E6D83),
    cardDivider: Color(0xFFD5DEE9),
    border: Color(0xFFD5DEE9),
    inputBorder: Color(0xFF7B899B),
    focusRing: Color(0xFF225DA2),
    secondaryActionSurface: Color(0xFFE3EBF6),
    brand: Color(0xFF7A1E3A),
    brandStrong: Color(0xFF541127),
    interactive: Color(0xFF7A1E3A),
    navigationSelectedIcon: Color(0xFF7A1E3A),
    controlPrimary: Color(0xFF244D79),
    interactiveStrong: Color(0xFF64162F),
    success: Color(0xFF287A52),
    warning: Color(0xFF916814),
    error: Color(0xFFB5444C),
    info: Color(0xFF356F9F),
    selection: Color(0xFFF0E2E6),
    review: Color(0xFF64162F),
  );

  /// Navy is a separate dark-brightness appearance, never System.
  static const navy = ButlerlySemanticColors(
    background: Color(0xFF0C1118),
    surface: Color(0xFF1B2838),
    dashboardSurface: Color(0xFF1B2838),
    elevatedSurface: Color(0xFF34465A),
    subtleSurface: Color(0xFF2A394B),
    overlaySurface: Color(0xFF34465A),
    sheetSurface: Color(0xFF34465A),
    footerSurface: Color(0xFF1B2838),
    primaryText: Color(0xFFE8EEF6),
    secondaryText: Color(0xFFA5B4C7),
    tertiaryText: Color(0xFFB0C0D2),
    cardDivider: Color(0xFF2B394B),
    border: Color(0xFF2B394B),
    inputBorder: Color(0xFF7899B9),
    focusRing: Color(0xFF8CC1FF),
    secondaryActionSurface: Color(0xFF202F46),
    brand: Color(0xFF7A1E3A),
    brandStrong: Color(0xFF541127),
    interactive: Color(0xFF8CC1FF),
    navigationSelectedIcon: Color(0xFF8CC1FF),
    controlPrimary: Color(0xFF294767),
    controlPrimaryText: Color(0xFFDBE9FF),
    interactiveStrong: Color(0xFF8CC1FF),
    success: Color(0xFF4DBA7A),
    warning: Color(0xFFD4A85B),
    error: Color(0xFFEF858B),
    info: Color(0xFF8CC1FF),
    selection: Color(0xFF202F46),
    review: Color(0xFFDBE9FF),
  );

  static ButlerlySemanticColors palette(
    Brightness brightness,
    ButlerlyColorTheme theme, {
    bool navy = false,
  }) {
    final base = navy
        ? ButlerlySemanticColors.navy
        : (brightness == Brightness.dark ? dark : light);
    return switch (theme) {
      // The Navy appearance changes surface colors, not the selected
      // accent theme. Keep Butler Red's interactive, focused, and primary
      // controls red in Light, Dark, and Navy instead of inheriting the
      // neutral white or FinIntel-blue appearance defaults.
      ButlerlyColorTheme.butlerRed =>
        brightness == Brightness.light
            ? base.copyWith(
                controlPrimary: const Color(0xFF7A1E3A),
                focusRing: const Color(0xFF7A1E3A),
              )
            : navy
            ? base.copyWith(
                interactive: const Color(0xFFCF7F9A),
                navigationSelectedIcon: const Color(0xFFCF7F9A),
                focusRing: const Color(0xFFCF7F9A),
                controlPrimary: const Color(0xFF813353),
                controlPrimaryText: Colors.white,
                interactiveStrong: const Color(0xFFD58DA5),
                selection: const Color(0xFF2F1723),
              )
            : base.copyWith(
                interactive: const Color(0xFFCF7F9A),
                navigationSelectedIcon: const Color(0xFFCF7F9A),
                focusRing: const Color(0xFFCF7F9A),
                interactiveStrong: const Color(0xFFD58DA5),
              ),
      ButlerlyColorTheme.skyBlue => base.copyWith(
        brand: brightness == Brightness.dark
            ? const Color(0xFF315B82)
            : const Color(0xFF315B82),
        brandStrong: brightness == Brightness.dark
            ? const Color(0xFF1E3E5C)
            : const Color(0xFF234563),
        interactive: brightness == Brightness.dark
            ? const Color(0xFF7DB7E8)
            : const Color(0xFF315B82),
        focusRing: navy
            ? const Color(0xFF8CC1FF)
            : brightness == Brightness.dark
            ? const Color(0xFF7DB7E8)
            : const Color(0xFF225DA2),
        navigationSelectedIcon: brightness == Brightness.dark
            ? const Color(0xFF6686A3)
            : const Color(0xFF315B82),
        controlPrimary: brightness == Brightness.dark
            ? const Color(0xFF1E3E5C)
            : const Color(0xFF234563),
        interactiveStrong: brightness == Brightness.dark
            ? const Color(0xFF4F82AF)
            : const Color(0xFF284E70),
        selection: brightness == Brightness.dark
            ? const Color(0xFF111F2B)
            : const Color(0xFFE2EAF1),
        review: brightness == Brightness.dark
            ? const Color(0xFFA9D5FF)
            : const Color(0xFF284E70),
      ),
      ButlerlyColorTheme.green => base.copyWith(
        brand: brightness == Brightness.dark
            ? const Color(0xFF246B57)
            : const Color(0xFF246B57),
        brandStrong: brightness == Brightness.dark
            ? const Color(0xFF16483B)
            : const Color(0xFF16483B),
        interactive: brightness == Brightness.dark
            ? const Color(0xFF66C7A0)
            : const Color(0xFF1D5B4B),
        focusRing: navy
            ? const Color(0xFF8CC1FF)
            : brightness == Brightness.dark
            ? const Color(0xFF66C7A0)
            : const Color(0xFF225DA2),
        navigationSelectedIcon: brightness == Brightness.dark
            ? const Color(0xFF618B7C)
            : const Color(0xFF246B57),
        controlPrimary: brightness == Brightness.dark
            ? const Color(0xFF16483B)
            : const Color(0xFF16483B),
        interactiveStrong: brightness == Brightness.dark
            ? const Color(0xFF3B8E73)
            : const Color(0xFF1D5B4B),
        selection: brightness == Brightness.dark
            ? const Color(0xFF10251F)
            : const Color(0xFFE1EEE9),
        review: brightness == Brightness.dark
            ? const Color(0xFFA0E8C8)
            : const Color(0xFF175241),
      ),
    };
  }

  @override
  ButlerlySemanticColors copyWith({
    Color? background,
    Color? surface,
    Color? dashboardSurface,
    Color? elevatedSurface,
    Color? subtleSurface,
    Color? overlaySurface,
    Color? sheetSurface,
    Color? footerSurface,
    Color? primaryText,
    Color? secondaryText,
    Color? tertiaryText,
    Color? cardDivider,
    Color? border,
    Color? inputBorder,
    Color? focusRing,
    Color? secondaryActionSurface,
    Color? brand,
    Color? brandStrong,
    Color? interactive,
    Color? navigationSelectedIcon,
    Color? controlPrimary,
    Color? controlPrimaryText,
    Color? interactiveStrong,
    Color? success,
    Color? warning,
    Color? error,
    Color? info,
    Color? selection,
    Color? review,
  }) => ButlerlySemanticColors(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    dashboardSurface: dashboardSurface ?? this.dashboardSurface,
    elevatedSurface: elevatedSurface ?? this.elevatedSurface,
    subtleSurface: subtleSurface ?? this.subtleSurface,
    overlaySurface: overlaySurface ?? this.overlaySurface,
    sheetSurface: sheetSurface ?? this.sheetSurface,
    footerSurface: footerSurface ?? this.footerSurface,
    primaryText: primaryText ?? this.primaryText,
    secondaryText: secondaryText ?? this.secondaryText,
    tertiaryText: tertiaryText ?? this.tertiaryText,
    cardDivider: cardDivider ?? this.cardDivider,
    border: border ?? this.border,
    inputBorder: inputBorder ?? this.inputBorder,
    focusRing: focusRing ?? this.focusRing,
    secondaryActionSurface:
        secondaryActionSurface ?? this.secondaryActionSurface,
    brand: brand ?? this.brand,
    brandStrong: brandStrong ?? this.brandStrong,
    interactive: interactive ?? this.interactive,
    navigationSelectedIcon:
        navigationSelectedIcon ?? this.navigationSelectedIcon,
    controlPrimary: controlPrimary ?? this.controlPrimary,
    controlPrimaryText: controlPrimaryText ?? this.controlPrimaryText,
    interactiveStrong: interactiveStrong ?? this.interactiveStrong,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    info: info ?? this.info,
    selection: selection ?? this.selection,
    review: review ?? this.review,
  );

  @override
  ButlerlySemanticColors lerp(
    covariant ThemeExtension<ButlerlySemanticColors>? other,
    double t,
  ) {
    if (other is! ButlerlySemanticColors) return this;
    return ButlerlySemanticColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      dashboardSurface: Color.lerp(
        dashboardSurface,
        other.dashboardSurface,
        t,
      )!,
      elevatedSurface: Color.lerp(elevatedSurface, other.elevatedSurface, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
      overlaySurface: Color.lerp(overlaySurface, other.overlaySurface, t)!,
      sheetSurface: Color.lerp(sheetSurface, other.sheetSurface, t)!,
      footerSurface: Color.lerp(footerSurface, other.footerSurface, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      tertiaryText: Color.lerp(tertiaryText, other.tertiaryText, t)!,
      cardDivider: Color.lerp(cardDivider, other.cardDivider, t)!,
      border: Color.lerp(border, other.border, t)!,
      inputBorder: Color.lerp(inputBorder, other.inputBorder, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
      secondaryActionSurface: Color.lerp(
        secondaryActionSurface,
        other.secondaryActionSurface,
        t,
      )!,
      brand: Color.lerp(brand, other.brand, t)!,
      brandStrong: Color.lerp(brandStrong, other.brandStrong, t)!,
      interactive: Color.lerp(interactive, other.interactive, t)!,
      navigationSelectedIcon: Color.lerp(
        navigationSelectedIcon,
        other.navigationSelectedIcon,
        t,
      )!,
      controlPrimary: Color.lerp(controlPrimary, other.controlPrimary, t)!,
      controlPrimaryText: Color.lerp(
        controlPrimaryText,
        other.controlPrimaryText,
        t,
      ),
      interactiveStrong: Color.lerp(
        interactiveStrong,
        other.interactiveStrong,
        t,
      )!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      info: Color.lerp(info, other.info, t)!,
      selection: Color.lerp(selection, other.selection, t)!,
      review: Color.lerp(review, other.review, t)!,
    );
  }
}

extension ButlerlyThemeContext on BuildContext {
  ButlerlySemanticColors get colors =>
      Theme.of(this).extension<ButlerlySemanticColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? ButlerlySemanticColors.dark
          : ButlerlySemanticColors.light);
}
