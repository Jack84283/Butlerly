import 'package:butlerly/design_system/category/butlerly_category_identity.dart';
import 'package:butlerly/design_system/tokens/butlerly_category_colors.dart';
import 'package:flutter/material.dart';

/// Gold is a permanent Butlerly identity, not a selectable brand accent or
/// a financial warning. Preserve both navigation stops in every appearance.
abstract final class ButlerlyGoldColors {
  static const navigationStart = Color(0xFFC0974C);
  static const navigationEnd = Color(0xFFF3C670);
  static const navigationGradient = [navigationStart, navigationEnd];
  static const taglineLight = Color(0xFF784B0B);
  static const taglineDark = Color(0xFFFFE3A3);

  static Color tagline(Brightness brightness) =>
      brightness == Brightness.dark ? taglineDark : taglineLight;
}

/// Operational identity colors, separate from financial outcome and selection.
abstract final class ButlerlyOperationalColors {
  static Color unusual(Color surface) =>
      ButlerlyChartColors.forSurface(const Color(0xFFE64A4F), surface);
  static Color importSource(Color surface) =>
      ButlerlyChartColors.forSurface(const Color(0xFF216FE8), surface);
  static Color payment(Color surface) =>
      ButlerlyChartColors.forSurface(const Color(0xFF159D72), surface);
  static Color other(Color surface) =>
      ButlerlyChartColors.forSurface(const Color(0xFF8560D4), surface);
  static Color largePurchase(Color surface) =>
      ButlerlyChartColors.forSurface(const Color(0xFFC65D00), surface);
  static Color subcategory(Color surface) =>
      ButlerlyChartColors.forSurface(const Color(0xFF2878B5), surface);
  static Color tag(Color surface) =>
      ButlerlyChartColors.forSurface(const Color(0xFF007C83), surface);
  static Color merchant(Color surface) =>
      ButlerlyChartColors.forSurface(const Color(0xFF8A6411), surface);
}

abstract final class ButlerlySpacing {
  static const none = 0.0;
  static const xxs = 2.0;
  static const xs = micro;
  static const sm = compact;
  static const md = standard;
  static const lg = section;
  static const xl = large;
  static const xxl = major;
  static const nanoSmall = 3.0;
  static const micro = 4.0;
  static const microSmall = 6.0;
  static const compact = 8.0;
  static const small = 12.0;
  static const standard = 16.0;
  static const section = 24.0;
  static const large = 32.0;
  static const major = 48.0;
  static const structural = 64.0;
  static const modalHorizontal = standard;
  static const modalBottom = standard;
  static const modalItem = standard;

  static const pagePadding = small;
  static const contentPadding = standard;
  static const cardPadding = standard;
  static const cardGap = small;
  static const sectionSpacing = section;
  static const compactActionSpacing = compact;
  static const bottomActionSpacing = section;
  static const primaryNavigationBottomLift = 12.0;
  static const primaryNavigationIconDrop = 4.0;
  static const pinnedControlTopGap = compact;
  static const periodSelectorGap = standard;
  static const pinnedPageHeaderBottomGap = nanoSmall;
  static const pinnedPageTopGap = nanoSmall;
  static const pinnedPageBottomGap = nanoSmall;
  static const pinnedPageBodyTopGap = small;
  static const headerActionTrailing = standard;
}

/// Compact layout shared by desktop transaction and payment-source tables.
abstract final class ButlerlyTableTokens {
  static const rowHeight = 32.0;
  static const headingHeight = 32.0;
  static const rowVerticalPadding = 7.0;

  /// Clear space below the header text, independent of divider height.
  static const headerToRowsGap = ButlerlySpacing.small;

  static Color dividerColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF52565B)
      : Theme.of(context).dividerColor;
  static const outerPadding = ButlerlySpacing.small;
  static const innerHorizontalPadding = ButlerlySpacing.small;
  static const innerVerticalPadding = ButlerlySpacing.none;
  static const horizontalMargin = ButlerlySpacing.small;
  static const columnSpacing = ButlerlySpacing.standard;
  static const dividerThickness = 0.5;

  static TextStyle headerTextStyle(BuildContext context) =>
      (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: Theme.of(context).colorScheme.onSurface,
        fontWeight: FontWeight.w600,
      );
}

/// Shared geometry for standard Butlerly modal bottom sheets.
abstract final class ButlerlySheetTokens {
  static const maxHeightFactor = .9;
  static const horizontalPadding = ButlerlySpacing.modalHorizontal;
  static const bottomPadding = ButlerlySpacing.modalBottom;
  static const titleContentGap = ButlerlySpacing.section;
  static const contentActionsGap = ButlerlySpacing.section;
  static const actionGap = ButlerlySpacing.compact;
  static const dragHandleWidth = 32.0;
  static const dragHandleHeight = 4.0;
  static const dragHandleVerticalPadding = ButlerlySpacing.compact;
}

/// Stable categorical colors shared by charts and their legends.
abstract final class ButlerlyChartColors {
  static const _stableCategoryPaletteLength = 32;

  static const categoryPalette = <Color>[
    Color(0xFF0072B2),
    Color(0xFFE69F00),
    Color(0xFF009E73),
    Color(0xFFD55E00),
    Color(0xFFCC79A7),
    Color(0xFF56B4E9),
    Color(0xFFF0E442),
    Color(0xFF882255),
    Color(0xFF332288),
    Color(0xFF117733),
    Color(0xFF44AA99),
    Color(0xFF88CCEE),
    Color(0xFFDDCC77),
    Color(0xFFAA4499),
    Color(0xFF661100),
    Color(0xFF999933),
    Color(0xFF1B9E77),
    Color(0xFFD95F02),
    Color(0xFF7570B3),
    Color(0xFFE7298A),
    Color(0xFF66A61E),
    Color(0xFFE6AB02),
    Color(0xFFA6761D),
    Color(0xFF666666),
    Color(0xFF3B5BA5),
    Color(0xFFB2182B),
    Color(0xFF2166AC),
    Color(0xFF762A83),
    Color(0xFF1B7837),
    Color(0xFFB35806),
    Color(0xFF5E3C99),
    Color(0xFF4D9221),
    Color(0xFF1F77B4),
    Color(0xFFFF7F0E),
    Color(0xFF2CA02C),
    Color(0xFFD62728),
    Color(0xFF9467BD),
    Color(0xFF8C564B),
    Color(0xFFE377C2),
    Color(0xFF17BECF),
    Color(0xFF393B79),
    Color(0xFF637939),
    Color(0xFF8C6D31),
    Color(0xFF843C39),
    Color(0xFF7B4173),
    Color(0xFF3182BD),
    Color(0xFF31A354),
    Color(0xFF756BB1),
  ];

  static Color category(String categoryId) {
    return categoryPalette[_paletteIndex(categoryId)];
  }

  /// Known categories keep their identity hue; unknown categories keep their
  /// deterministic series assignment and receive a contrasted presentation.
  static Color categoryForSurface(String categoryId, Color surface) {
    final identity = ButlerlyCategoryIdentity.forBuiltInId(categoryId);
    if (identity != null) {
      return forSurface(
        ButlerlyCategoryColors.chartColor(identity.categoryColorId, surface),
        surface,
      );
    }
    return forSurface(category(categoryId), surface);
  }

  static Color forSurface(Color color, Color surface) {
    final background = surface.computeLuminance();
    final target = background > 0.5 ? Colors.black : Colors.white;
    var result = color;
    for (var step = 0; step <= 20; step++) {
      final luminance = result.computeLuminance();
      final ratio = luminance > background
          ? (luminance + 0.05) / (background + 0.05)
          : (background + 0.05) / (luminance + 0.05);
      if (ratio >= 3) return result;
      result = Color.lerp(color, target, (step + 1).clamp(0, 20) / 20)!;
    }
    return target;
  }

  static List<Color> distinctSeriesColors(
    Iterable<Color?> requestedColors, {
    Color? surface,
  }) {
    Color resolve(Color color) =>
        surface == null ? color : forSurface(color, surface);
    final palette = categoryPalette.map(resolve).toSet().toList();
    final resolved = <Color>[];
    final used = <Color>{};

    bool isSeparated(Color candidate) =>
        !used.contains(candidate) &&
        used.every((color) => !_colorsTooClose(color, candidate));

    Color nextPaletteColor() {
      for (final candidate in palette) {
        if (isSeparated(candidate)) return candidate;
      }
      for (final candidate in palette) {
        if (!used.contains(candidate)) return candidate;
      }
      return palette[resolved.length % palette.length];
    }

    for (final requested in requestedColors) {
      final candidate = requested == null ? null : resolve(requested);
      final color = candidate != null && isSeparated(candidate)
          ? candidate
          : nextPaletteColor();
      resolved.add(color);
      used.add(color);
    }
    return resolved;
  }

  static bool _colorsTooClose(Color left, Color right) {
    final red = (left.r - right.r) * 255;
    final green = (left.g - right.g) * 255;
    final blue = (left.b - right.b) * 255;
    return red * red + green * green + blue * blue < 3600;
  }

  static Map<String, Color> forCategories(Iterable<String> categoryIds) {
    final ids = categoryIds.toSet().toList()..sort();
    final assigned = <String, Color>{};
    final used = <int>{};
    for (final id in ids) {
      final base = _paletteIndex(id);
      var index = base;
      while (used.contains(index) &&
          used.length < _stableCategoryPaletteLength) {
        index = (index + 1) % _stableCategoryPaletteLength;
      }
      assigned[id] = categoryPalette[index];
      used.add(index);
    }
    return assigned;
  }

  static int _paletteIndex(String categoryId) {
    var hash = 0;
    for (final codeUnit in categoryId.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    return hash % _stableCategoryPaletteLength;
  }
}

abstract final class ButlerlyRadius {
  static const small = 6.0;
  static const standard = 12.0;
  static const large = 18.0;
  static const full = 999.0;
  static const control = small;
  static const input = standard;
  static const card = 16.0;
  static const dashboardCard = card;
  static const sheet = large;
  static const dialog = large;
  static const pill = full;
}

abstract final class ButlerlySize {
  static const minimumTarget = 44.0;
  static const preferredTarget = 48.0;
  static const pageToolbarHeight = 48.0;
  static const compactPageToolbarHeight = 40.0;
  static const refreshIndicatorDisplacement = compactPageToolbarHeight;
  static const compactBreakpoint = 801.0;
  static const wideBreakpoint = 1024.0;
  static const compactContentMaxWidth = compactBreakpoint;
  static const contentGutter = 12.0;
  static const readableWidth = 760.0;
  static const pageContentMaxWidth = readableWidth;

  /// Maximum width for wide action grids that benefit from breathing room
  /// without using the full desktop workspace.
  static const wideTaskGridMaxWidth = 1280.0;
  static const wideActionCardContentMinHeight = 148.0;
  static const stateContentWidth = 520.0;
  static const recordRowMinHeight = 68.0;
  static const standardIcon = 24.0;
  static const categoryIconGlyph = 24.0;
  static const categoryIconContainer = 40.0;
  static const compactActionIconSize = 18.0;
  static const compactSummaryIconRadius = 16.0;
  static const formFieldMinHeight = 52.0;
  static const formFieldIconSize = 20.0;
  static const navigationLabelGap = ButlerlySpacing.xxs;
  static const sourcePreviewWidth = 64.0;
  static const sourcePreviewHeight = 80.0;
  static const navigationBarHeight = 56.0;
  static const primaryNavigationBorderWidth = 2.0;
  static const primaryNavigationAddIconSize = 32.0;
  static const primaryNavigationAddGlyphSize = 20.0;
  static const wideNavigationExpandedWidth = 188.0;
  static const wideNavigationCollapsedWidth = 72.0;
  static const wideNavigationItemHeight = minimumTarget;
  static const wideNavigationBrandSize = 32.0;
  static const searchPinnedHeaderHeight = minimumTarget;
  static const analysisPeriodSelectorHeight =
      preferredTarget + ButlerlySpacing.section;
  static const dividerWidth = 1.0;
}

abstract final class ButlerlyOpacity {
  static const primaryNavigationSurface = 1.0;
  static const primaryNavigationBorder = 1.0;
  static const operationalTint = 0.18;
  static const operationalHighlight = 0.20;
}

enum ButlerlyLayoutMode { compact, medium, wide }

/// Width-driven responsive presentation policy.
///
/// Platform and device identity intentionally do not participate in this
/// classification. The same available width must produce the same mode on
/// every platform and device.
abstract final class ButlerlyLayout {
  static ButlerlyLayoutMode modeForWidth(
    double width, {
    bool tabletLandscape = false,
  }) {
    if (tabletLandscape) return ButlerlyLayoutMode.wide;
    if (width < ButlerlySize.compactBreakpoint) {
      return ButlerlyLayoutMode.compact;
    }
    if (width < ButlerlySize.wideBreakpoint) {
      return ButlerlyLayoutMode.medium;
    }
    return ButlerlyLayoutMode.wide;
  }

  static ButlerlyLayoutMode mode(Size viewport) => modeForWidth(viewport.width);

  static double contentMaxWidth(Size viewport) {
    return switch (mode(viewport)) {
      ButlerlyLayoutMode.compact => ButlerlySize.compactContentMaxWidth,
      ButlerlyLayoutMode.medium ||
      ButlerlyLayoutMode.wide => ButlerlySize.pageContentMaxWidth,
    };
  }
}

abstract final class ButlerlyMotion {
  static const fast = Duration(milliseconds: 120);
  static const standard = Duration(milliseconds: 200);
  static const deliberate = Duration(milliseconds: 300);
  static const long = deliberate;
  static const curve = Curves.easeInOut;

  static Duration responsive(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

abstract final class ButlerlyAccessibility {
  static const minimumContrastRatio = 4.5;
  static const minimumTouchTarget = ButlerlySize.minimumTarget;
}

abstract final class ButlerlyElevation {
  static const base = 0.0;
  static const raised = 0.0;
  static const card = 2.0;
  static const dashboardCard = card;
  static const overlay = 4.0;
  static const modal = 8.0;
  static const dialog = modal;
  static const bottomSheet = modal;
  static const floating = overlay;
}
