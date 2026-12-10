import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_category_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:flutter/material.dart';

/// Design values are resolved in one place from the current layout mode and
/// theme. Screens should use semantic roles instead of checking widths or
/// brightness for individual text, color, padding, or gutter decisions.
@immutable
class ButlerlyResponsiveDesignTokens {
  const ButlerlyResponsiveDesignTokens({
    required this.mode,
    required this.colors,
    required this.homeTypography,
    required this.homeSummaryGeometry,
    required this.homeColors,
    required this.transactionTypography,
    required this.transactionGeometry,
    required this.geometry,
  });

  final ButlerlyLayoutMode mode;
  final ButlerlySemanticColors colors;
  final ButlerlyHomeTypographyTokens homeTypography;
  final ButlerlyHomeSummaryGeometryTokens homeSummaryGeometry;
  final ButlerlyHomeColorTokens homeColors;
  final ButlerlyTransactionTypographyTokens transactionTypography;
  final ButlerlyTransactionGeometryTokens transactionGeometry;
  final ButlerlyGeometryTokens geometry;

  static ButlerlyResponsiveDesignTokens of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Match the shell's tablet-landscape promotion to Wide.
    final tabletLandscape =
        size.width > size.height &&
        size.shortestSide >= 500 &&
        size.width >= ButlerlySize.compactBreakpoint;
    final mode = ButlerlyLayout.modeForWidth(
      size.width,
      tabletLandscape: tabletLandscape,
    );
    return forMode(mode, colors: context.colors);
  }

  /// Injectable, deterministic resolver for unit and golden tests.
  static ButlerlyResponsiveDesignTokens forMode(
    ButlerlyLayoutMode mode, {
    required ButlerlySemanticColors colors,
  }) => ButlerlyResponsiveDesignTokens(
    mode: mode,
    colors: colors,
    homeTypography: ButlerlyHomeTypographyTokens.forMode(mode),
    homeSummaryGeometry: ButlerlyHomeSummaryGeometryTokens.forMode(mode),
    homeColors: ButlerlyHomeColorTokens.forColors(colors),
    transactionTypography: ButlerlyTransactionTypographyTokens.forMode(mode),
    transactionGeometry: ButlerlyTransactionGeometryTokens.forMode(mode),
    geometry: ButlerlyGeometryTokens.forMode(mode),
  );
}

extension ButlerlyResponsiveDesignContext on BuildContext {
  ButlerlyResponsiveDesignTokens get designTokens =>
      ButlerlyResponsiveDesignTokens.of(this);
}

/// Exact geometry for the Home monthly-summary metrics.
///
/// Compact follows the Design V2 two-by-two contract. Medium and Wide retain
/// the established single-row presentation.
@immutable
class ButlerlyHomeSummaryGeometryTokens {
  const ButlerlyHomeSummaryGeometryTokens({
    required this.tilePadding,
    required this.interTileGap,
    required this.iconLabelGap,
    required this.labelValueGap,
    required this.valueComparisonGap,
    required this.labelHeight,
    required this.valueHeight,
    required this.comparisonLineHeight,
    this.comparisonHeight,
  });

  final EdgeInsets tilePadding;
  final double interTileGap;
  final double iconLabelGap;
  final double labelValueGap;
  final double valueComparisonGap;
  final double labelHeight;
  final double valueHeight;
  final double comparisonLineHeight;
  final double? comparisonHeight;

  static const compact = ButlerlyHomeSummaryGeometryTokens(
    tilePadding: EdgeInsets.fromLTRB(
      ButlerlySpacing.micro,
      ButlerlySpacing.compact,
      ButlerlySpacing.micro,
      ButlerlySpacing.micro,
    ),
    interTileGap: ButlerlySpacing.micro,
    iconLabelGap: ButlerlySpacing.micro,
    labelValueGap: ButlerlySpacing.none,
    valueComparisonGap: ButlerlySpacing.none,
    labelHeight: 18,
    valueHeight: 24,
    comparisonLineHeight: 1.25,
  );

  static const standard = ButlerlyHomeSummaryGeometryTokens(
    tilePadding: EdgeInsets.fromLTRB(
      ButlerlySpacing.micro,
      10,
      ButlerlySpacing.micro,
      ButlerlySpacing.small,
    ),
    interTileGap: ButlerlySpacing.compact,
    iconLabelGap: ButlerlySpacing.microSmall,
    labelValueGap: ButlerlySpacing.micro,
    valueComparisonGap: ButlerlySpacing.micro,
    labelHeight: 20,
    valueHeight: 28,
    comparisonLineHeight: 1,
    comparisonHeight: 16,
  );

  static ButlerlyHomeSummaryGeometryTokens forMode(ButlerlyLayoutMode mode) =>
      switch (mode) {
        ButlerlyLayoutMode.compact => compact,
        ButlerlyLayoutMode.medium || ButlerlyLayoutMode.wide => standard,
      };
}

/// Semantic Home typography. Compact is one step smaller; Medium retains its
/// approved sizes and desktop/Wide keeps its separate header hierarchy.
/// Colors and weights are inherited from the canonical theme typography.
@immutable
class ButlerlyHomeTypographyTokens {
  const ButlerlyHomeTypographyTokens({
    required this.brand,
    required this.greeting,
    required this.description,
    required this.cardTitle,
    required this.summaryLabel,
    required this.summaryAmount,
    required this.trendAmount,
    required this.trendChange,
    required this.chartLabel,
    required this.categoryText,
    required this.categoryMetadata,
    required this.attentionTitle,
    required this.attentionSubtitle,
  });

  final double brand;
  final double greeting;
  final double description;
  final double cardTitle;
  final double summaryLabel;
  final double summaryAmount;
  final double trendAmount;
  final double trendChange;
  final double chartLabel;
  final double categoryText;
  final double categoryMetadata;
  final double attentionTitle;
  final double attentionSubtitle;

  static const compact = ButlerlyHomeTypographyTokens(
    brand: 24,
    greeting: 20,
    description: ButlerlyTypography.controlLabelSize,
    cardTitle: ButlerlyTypography.cardHeadingSize,
    summaryLabel: 14,
    summaryAmount: ButlerlyTypography.compactSummaryAmountSize,
    trendAmount: ButlerlyTypography.metricSize,
    trendChange: ButlerlyTypography.controlLabelSize,
    chartLabel: ButlerlyTypography.supportingSize,
    categoryText: 13,
    categoryMetadata: ButlerlyTypography.supportingSize,
    attentionTitle: 14,
    attentionSubtitle: 13,
  );

  static const medium = ButlerlyHomeTypographyTokens(
    brand: 32,
    greeting: 24,
    description: 14,
    cardTitle: ButlerlyTypography.cardHeadingSize,
    summaryLabel: 16,
    summaryAmount: ButlerlyTypography.metricSize,
    trendAmount: ButlerlyTypography.metricSize,
    trendChange: ButlerlyTypography.controlLabelSize,
    chartLabel: ButlerlyTypography.supportingSize,
    categoryText: 14,
    categoryMetadata: 13,
    attentionTitle: 16,
    attentionSubtitle: 14,
  );

  // The desktop greeting lives in the toolbar rather than the page hero.
  static const wide = ButlerlyHomeTypographyTokens(
    brand: 32,
    greeting: 16,
    description: 14,
    cardTitle: ButlerlyTypography.cardHeadingSize,
    summaryLabel: 16,
    summaryAmount: ButlerlyTypography.metricSize,
    trendAmount: ButlerlyTypography.metricSize,
    trendChange: ButlerlyTypography.controlLabelSize,
    chartLabel: ButlerlyTypography.supportingSize,
    categoryText: 14,
    categoryMetadata: 13,
    attentionTitle: 16,
    attentionSubtitle: 14,
  );

  static ButlerlyHomeTypographyTokens forMode(ButlerlyLayoutMode mode) =>
      switch (mode) {
        ButlerlyLayoutMode.compact => compact,
        ButlerlyLayoutMode.medium => medium,
        ButlerlyLayoutMode.wide => wide,
      };

  TextStyle appTitle(TextStyle base) => ButlerlyTypography.editorialText(
    ButlerlyTypography.pageHeroTitle(base),
  ).copyWith(fontSize: brand);

  TextStyle greetingTitle(TextStyle base) =>
      ButlerlyTypography.homeGreetingTitle(base).copyWith(fontSize: greeting);

  TextStyle subtitle(TextStyle base) =>
      ButlerlyTypography.cardSubtitle(base).copyWith(fontSize: description);

  TextStyle sectionTitle(TextStyle base) =>
      ButlerlyTypography.compactCardTitle(base).copyWith(fontSize: cardTitle);

  TextStyle summaryLabelStyle(TextStyle base) =>
      ButlerlyTypography.metricLabel(base).copyWith(fontSize: summaryLabel);

  TextStyle summaryAmountStyle(TextStyle base) =>
      identical(this, compact)
      ? ButlerlyTypography.compactSummaryAmount(base)
      : ButlerlyTypography.metricValue(base);

  TextStyle summaryComparisonStyle(TextStyle base) =>
      identical(this, compact)
      ? ButlerlyTypography.compactSummaryComparison(base)
      : ButlerlyTypography.metricChange(base);

  TextStyle trendValue(TextStyle base) =>
      ButlerlyTypography.metricValue(base).copyWith(fontSize: trendAmount);

  TextStyle trendComparison(TextStyle base) =>
      ButlerlyTypography.metricChange(base).copyWith(fontSize: trendChange);

  TextStyle axisLabel(TextStyle base) =>
      ButlerlyTypography.badgeLabel(base).copyWith(fontSize: chartLabel);

  TextStyle categoryTitle(TextStyle base) =>
      ButlerlyTypography.compactRowTitle(base).copyWith(fontSize: categoryText);

  TextStyle categoryAmount(TextStyle base) =>
      ButlerlyTypography.compactRowAmount(
        base,
      ).copyWith(fontSize: categoryText);

  TextStyle categoryDetails(TextStyle base) =>
      ButlerlyTypography.compactRowMetadata(
        base,
      ).copyWith(fontSize: categoryMetadata);

  TextStyle reviewTitle(TextStyle base) =>
      ButlerlyTypography.rowTitle(base).copyWith(fontSize: attentionTitle);

  TextStyle reviewSubtitle(TextStyle base) => ButlerlyTypography.rowMetadata(
    base,
  ).copyWith(fontSize: attentionSubtitle);
}

/// Appearance-aware, accent-independent financial metric presentation.
@immutable
class ButlerlyHomeColorTokens {
  const ButlerlyHomeColorTokens({
    required this.income,
    required this.spending,
    required this.transactions,
    required this.net,
    required this.onMetric,
    required this.onMetricMuted,
  });

  final Color income;
  final Color spending;
  final Color transactions;
  final Color net;
  final Color onMetric;
  final Color onMetricMuted;

  static ButlerlyHomeColorTokens forColors(ButlerlySemanticColors colors) =>
      ButlerlyHomeColorTokens(
        income: colors.success,
        spending: colors.error,
        transactions: colors.background.computeLuminance() > 0.5
            ? ButlerlyCategoryColors.color(ButlerlyCategoryColorId.slate)
            : colors.secondaryText,
        net: colors.info,
        onMetric: colors.primaryText,
        onMetricMuted: colors.secondaryText,
      );

  /// Financial outcome is independent of mathematical sign and brand accent.
  /// Missing, zero and transaction-count comparisons are neutral.
  Color performance(
    double? change, {
    bool isSpending = false,
    bool isCount = false,
  }) {
    if (change == null || !change.isFinite || change == 0 || isCount) {
      return onMetricMuted;
    }
    return (change > 0) != isSpending ? income : spending;
  }
}

/// Typography for the *shared* transaction row across Home, Transactions,
/// Search, and Review. Compact reduces the reading scale one step; Medium and
/// Wide preserve the approved transaction-list sizes.
@immutable
class ButlerlyTransactionTypographyTokens {
  const ButlerlyTransactionTypographyTokens({
    required this.title,
    required this.amount,
    required this.metadata,
    required this.badge,
    required this.primaryLineHeight,
    required this.metadataLineHeight,
    required this.badgeLineHeight,
  });

  final double title;
  final double amount;
  final double metadata;
  final double badge;
  final double primaryLineHeight;
  final double metadataLineHeight;
  final double badgeLineHeight;

  static const compact = ButlerlyTransactionTypographyTokens(
    title: ButlerlyTypography.transactionTitleSize,
    amount: ButlerlyTypography.transactionTitleSize,
    metadata: ButlerlyTypography.statusBadgeSize,
    badge: ButlerlyTypography.statusBadgeSize,
    primaryLineHeight: 1.33,
    metadataLineHeight: 16 / ButlerlyTypography.statusBadgeSize,
    badgeLineHeight: 16 / ButlerlyTypography.statusBadgeSize,
  );

  static const medium = ButlerlyTransactionTypographyTokens(
    title: ButlerlyTypography.transactionTitleSize,
    amount: ButlerlyTypography.transactionAmountSize,
    metadata: 14,
    badge: ButlerlyTypography.statusBadgeSize,
    primaryLineHeight: 1.33,
    metadataLineHeight: 18 / 14,
    badgeLineHeight: 16 / ButlerlyTypography.statusBadgeSize,
  );

  static const wide = medium;

  static ButlerlyTransactionTypographyTokens forMode(ButlerlyLayoutMode mode) =>
      switch (mode) {
        ButlerlyLayoutMode.compact => compact,
        ButlerlyLayoutMode.medium => medium,
        ButlerlyLayoutMode.wide => wide,
      };

  TextStyle titleStyle(TextStyle base) => ButlerlyTypography.denseRowTitle(
    base,
  ).copyWith(fontSize: title, height: primaryLineHeight);

  TextStyle amountStyle(TextStyle base) => ButlerlyTypography.denseRowAmount(
    base,
  ).copyWith(fontSize: amount, height: primaryLineHeight);
}

/// Transaction-row geometry is deliberately stable between modes to preserve
/// touch targets and list alignment when the font size changes.
@immutable
class ButlerlyTransactionGeometryTokens {
  const ButlerlyTransactionGeometryTokens({
    required this.horizontalInset,
    required this.verticalPadding,
    required this.compactFirstRowTopPadding,
    required this.leadingIconSize,
    required this.badgeHorizontalPadding,
    required this.badgeVerticalPadding,
    required this.dividerInset,
    required this.dividerThickness,
  });

  final double horizontalInset;
  final double verticalPadding;
  final double compactFirstRowTopPadding;
  final double leadingIconSize;
  final double badgeHorizontalPadding;
  final double badgeVerticalPadding;
  final double dividerInset;
  final double dividerThickness;

  double get minimumRowHeight => leadingIconSize + verticalPadding * 2;

  static const compact = ButlerlyTransactionGeometryTokens(
    horizontalInset: ButlerlySpacing.compact,
    verticalPadding: ButlerlySpacing.small,
    compactFirstRowTopPadding: ButlerlySpacing.micro,
    leadingIconSize: ButlerlySize.preferredTarget,
    badgeHorizontalPadding: ButlerlySpacing.small,
    badgeVerticalPadding: ButlerlySpacing.xxs,
    dividerInset: ButlerlySpacing.compact,
    dividerThickness: ButlerlySize.dividerWidth,
  );

  static const medium = compact;
  static const wide = compact;

  static ButlerlyTransactionGeometryTokens forMode(ButlerlyLayoutMode mode) =>
      switch (mode) {
        ButlerlyLayoutMode.compact => compact,
        ButlerlyLayoutMode.medium => medium,
        ButlerlyLayoutMode.wide => wide,
      };
}

/// Semantic geometry for pages and reusable components. Geometry can vary by
/// mode without scattering conditionals or hard-coded pixels across screens.
/// The current values preserve the approved Home gutters and card spacing.
@immutable
class ButlerlyGeometryTokens {
  const ButlerlyGeometryTokens({
    required this.pageGutter,
    required this.cardPadding,
    required this.cardGap,
    required this.innerCardGutter,
    required this.innerCardPadding,
    required this.contentGap,
  });

  final double pageGutter;
  final double cardPadding;
  final double cardGap;
  final double innerCardGutter;
  final double innerCardPadding;
  final double contentGap;

  static const compact = ButlerlyGeometryTokens(
    pageGutter: ButlerlySize.contentGutter,
    cardPadding: ButlerlySpacing.cardPadding,
    cardGap: ButlerlySpacing.cardGap,
    innerCardGutter: ButlerlySpacing.compact,
    innerCardPadding: ButlerlySpacing.micro,
    contentGap: ButlerlySpacing.compact,
  );

  static const medium = compact;
  static const wide = compact;

  static ButlerlyGeometryTokens forMode(ButlerlyLayoutMode mode) =>
      switch (mode) {
        ButlerlyLayoutMode.compact => compact,
        ButlerlyLayoutMode.medium => medium,
        ButlerlyLayoutMode.wide => wide,
      };
}
