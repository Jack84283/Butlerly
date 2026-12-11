import 'package:butlerly/design_system/theme/butlerly_button_palette.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_button.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:flutter/material.dart';

abstract final class AppTheme {
  static ThemeData get light => lightFor(ButlerlyColorTheme.butlerRed);

  static ThemeData lightFor(ButlerlyColorTheme theme) => _build(
    brightness: Brightness.light,
    colors: ButlerlySemanticColors.palette(Brightness.light, theme),
  );

  static ThemeData get dark => darkFor(ButlerlyColorTheme.butlerRed);

  static ThemeData darkFor(ButlerlyColorTheme theme) => _build(
    brightness: Brightness.dark,
    colors: ButlerlySemanticColors.palette(Brightness.dark, theme),
  );

  static ThemeData get navy => navyFor(ButlerlyColorTheme.butlerRed);

  static ThemeData navyFor(ButlerlyColorTheme theme) => _build(
    brightness: Brightness.dark,
    colors: ButlerlySemanticColors.palette(Brightness.dark, theme, navy: true),
  );

  static ThemeData _build({
    required Brightness brightness,
    required ButlerlySemanticColors colors,
  }) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: null,
    );
    final textTheme = ButlerlyTypography.apply(
      base.textTheme,
      primaryText: colors.primaryText,
      secondaryText: colors.secondaryText,
      bodySmallText: colors.secondaryText,
    );

    final buttonLabel = ButlerlyTypography.buttonLabel(textTheme.labelLarge!);
    final buttons = ButlerlyButtonPalette.resolve(
      colors: colors,
      brightness: brightness,
    );
    final scheme = ColorScheme(
      brightness: brightness,
      primary: buttons.primaryFill,
      onPrimary: colors.controlPrimaryText ?? _onColor(buttons.primaryFill),
      primaryContainer: colors.selection,
      onPrimaryContainer: colors.primaryText,
      secondary: colors.brand,
      onSecondary: _onColor(colors.brand),
      secondaryContainer: colors.brand.withValues(alpha: 0.16),
      onSecondaryContainer: colors.primaryText,
      tertiary: colors.info,
      onTertiary: _onColor(colors.info),
      error: colors.error,
      onError: _onColor(colors.error),
      surface: colors.surface,
      onSurface: colors.primaryText,
      surfaceContainerHighest: colors.elevatedSurface,
      outline: colors.border,
      outlineVariant: colors.cardDivider,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: colors.primaryText,
      onInverseSurface: colors.background,
      inversePrimary: colors.interactiveStrong,
    );

    final standardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ButlerlyButtonTokens.radius),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.background,
      canvasColor: colors.background,
      textTheme: textTheme,
      extensions: [colors],
      visualDensity: VisualDensity.standard,
      dividerColor: colors.cardDivider,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: colors.background,
        foregroundColor: colors.primaryText,
        titleSpacing: ButlerlySize.contentGutter,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        elevation: ButlerlyElevation.card,
        margin: EdgeInsets.zero,
        color: colors.cardSurface,
        shadowColor: scheme.shadow.withValues(alpha: 0.22),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ButlerlyRadius.card),
          side: BorderSide.none,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.inputSurface,
        constraints: const BoxConstraints(
          minHeight: ButlerlySize.formFieldMinHeight,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: ButlerlySpacing.standard,
          vertical: ButlerlySpacing.standard,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
          borderSide: BorderSide(color: colors.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
          borderSide: BorderSide(color: colors.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
          borderSide: BorderSide(color: colors.focusRing, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
          borderSide: BorderSide(color: colors.error),
        ),
        labelStyle: TextStyle(color: colors.secondaryText),
        hintStyle: TextStyle(
          color: brightness == Brightness.light
              ? colors.secondaryText
              : colors.tertiaryText,
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(colors.inputSurface),
        elevation: const WidgetStatePropertyAll(0),
        side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
        hintStyle: WidgetStatePropertyAll(
          TextStyle(color: colors.secondaryText),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        labelColor: colors.interactive,
        unselectedLabelColor: colors.secondaryText,
        labelStyle: textTheme.labelLarge,
        unselectedLabelStyle: textTheme.labelLarge,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: colors.selection,
          borderRadius: BorderRadius.circular(ButlerlyRadius.full),
          border: Border.all(color: colors.interactive.withValues(alpha: 0.28)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: colors.tertiaryText.withValues(
            alpha: brightness == Brightness.dark ? 0.24 : 0.16,
          ),
          disabledForegroundColor: colors.tertiaryText,
          padding: const EdgeInsets.symmetric(
            horizontal: ButlerlyButtonTokens.horizontalPadding,
            vertical: ButlerlyButtonTokens.verticalPadding,
          ),
          shape: buttonShape,
          minimumSize: const Size(
            ButlerlyButtonTokens.minimumWidth,
            ButlerlyButtonTokens.height,
          ),
          elevation: 0,
          textStyle: buttonLabel,
          alignment: Alignment.center,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(
            ButlerlyButtonTokens.minimumWidth,
            ButlerlyButtonTokens.height,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: ButlerlyButtonTokens.horizontalPadding,
            vertical: ButlerlyButtonTokens.verticalPadding,
          ),
          shape: buttonShape,
          backgroundColor: buttons.secondaryFill,
          foregroundColor: buttons.secondaryText,
          disabledBackgroundColor: colors.tertiaryText.withValues(
            alpha: brightness == Brightness.dark ? 0.24 : 0.16,
          ),
          disabledForegroundColor: colors.tertiaryText,
          side: BorderSide(color: buttons.secondaryBorder),
          textStyle: buttonLabel,
          alignment: Alignment.center,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(
            ButlerlyButtonTokens.minimumWidth,
            ButlerlyButtonTokens.height,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: ButlerlyButtonTokens.horizontalPadding,
            vertical: ButlerlyButtonTokens.verticalPadding,
          ),
          backgroundColor: buttons.tertiaryFill,
          foregroundColor: buttons.tertiaryText,
          disabledBackgroundColor: colors.tertiaryText.withValues(
            alpha: brightness == Brightness.dark ? 0.24 : 0.16,
          ),
          disabledForegroundColor: colors.tertiaryText,
          shape: buttonShape,
          side: BorderSide.none,
          textStyle: buttonLabel,
          alignment: Alignment.center,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(buttonLabel),
          alignment: Alignment.center,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(ButlerlyButtonTokens.iconVisualSize),
          iconSize: ButlerlyButtonTokens.iconSize,
          padding: const EdgeInsets.all(7),
          tapTargetSize: MaterialTapTargetSize.padded,
          backgroundColor: Colors.transparent,
          shape: const CircleBorder(),
          foregroundColor: colors.primaryText,
          disabledForegroundColor: colors.tertiaryText,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.overlaySurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ButlerlyRadius.large),
          side: BorderSide(color: colors.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.sheetSurface,
        modalBackgroundColor: colors.sheetSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(ButlerlyRadius.large),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: ButlerlySize.navigationBarHeight,
        backgroundColor: colors.background,
        indicatorColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => ButlerlyTypography.navigationLabel(
            textTheme.labelSmall!,
            color: states.contains(WidgetState.selected)
                ? colors.interactive
                : colors.tertiaryText,
            selected: states.contains(WidgetState.selected),
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? colors.interactive
                : colors.tertiaryText,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.background,
        indicatorColor: colors.selection,
        selectedIconTheme: IconThemeData(color: colors.interactive),
        unselectedIconTheme: IconThemeData(color: colors.tertiaryText),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.overlaySurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colors.primaryText,
        ),
        shape: standardShape,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: buttons.chipFill,
        selectedColor: colors.selection,
        side: BorderSide(color: buttons.chipBorder),
        labelStyle: textTheme.labelLarge?.copyWith(color: colors.primaryText),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ButlerlyRadius.full),
        ),
      ),
    );
  }
}

Color _onColor(Color background) {
  final whiteContrast = _contrast(background, Colors.white);
  return whiteContrast >= 4.5 ? Colors.white : Colors.black;
}

double _contrast(Color first, Color second) {
  final firstLuminance = first.computeLuminance();
  final secondLuminance = second.computeLuminance();
  final lighter = firstLuminance > secondLuminance
      ? firstLuminance
      : secondLuminance;
  final darker = firstLuminance > secondLuminance
      ? secondLuminance
      : firstLuminance;
  return (lighter + .05) / (darker + .05);
}
