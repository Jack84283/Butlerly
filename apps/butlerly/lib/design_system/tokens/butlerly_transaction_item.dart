import 'package:butlerly/design_system/theme/butlerly_responsive_design_tokens.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_payment_source.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:flutter/material.dart';

/// Layout values shared by every transaction-record list presentation.
abstract final class ButlerlyTransactionItemTokens {
  /// Reference-inspired row geometry. Components consume these semantic values
  /// instead of embedding presentation numbers in individual transaction rows.
  static const rowRadius = 12.0;
  static const rowGap = 6.0;
  static const iconRadius = 12.0;
  static const gradientBlend = 0.08;

  static LinearGradient rowGradient(ButlerlySemanticColors colors) =>
      LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(
            colors.cardSurface,
            colors.elevatedSurface,
            gradientBlend,
          )!,
          Color.lerp(colors.cardSurface, colors.background, gradientBlend)!,
        ],
      );

  static LinearGradient iconGradient(Color color) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.lerp(color, Colors.white, gradientBlend)!,
      Color.lerp(color, Colors.black, 0.18)!,
    ],
  );

  static const horizontalInset = ButlerlySpacing.compact;
  static const topPadding = ButlerlySpacing.small;
  static const bottomPadding = ButlerlySpacing.small;
  static const categoryIconLeadingInset = ButlerlySpacing.none;
  static const leadingIconSize = ButlerlySize.preferredTarget;
  static const compactLeadingIconSize = ButlerlySize.categoryIconContainer;
  static const compactMinimumRowHeight = 72.0;
  static const compactVerticalPadding = ButlerlySpacing.compact;
  static const compactBottomPadding = ButlerlySpacing.compact;
  static const compactPaymentRowSpacing = ButlerlySpacing.microSmall;
  static const compactPaymentMarkSize = ButlerlySize.standardIcon;
  static const compactPaymentMarkWidth =
      ButlerlyPaymentSourceTokens.compactWidth;
  static const compactPaymentMarkHeight =
      ButlerlyPaymentSourceTokens.compactHeight;
  static const compactPaymentMarkRadius =
      ButlerlyPaymentSourceTokens.compactRadius;

  static const compactDividerOpacity = 0.28;
  static const identityColumnFlex = 3;
  static const financialColumnFlex = 2;
  static const leadingIconGlyphSize = ButlerlySize.categoryIconGlyph;
  static const leadingIconTopInset = ButlerlySpacing.xxs;
  static const leadingToContentSpacing = ButlerlySpacing.compact;
  static const titleAmountSpacing = ButlerlySpacing.compact;
  static const categoryBadgeFontSize = 12.0;
  static const categoryBadgeLineHeight = 16 / 12;
  static const categoryBadgeHorizontalPadding = ButlerlySpacing.small;
  static const categoryBadgeVerticalPadding = ButlerlySpacing.xxs;
  static const categoryBadgeBackgroundOpacityLight = 0.22;
  static const categoryBadgeBackgroundOpacityDark = 0.34;
  static const categoryBadgeBorderOpacityLight = 0.55;
  static const categoryBadgeBorderOpacityDark = 0.85;
  static const headerSpacing = ButlerlySpacing.xxs;
  static const metadataSpacing = ButlerlySpacing.xxs;
  static const metadataTrailingInset = ButlerlySpacing.none;

  /// Typography roles measured from the transaction-list reference.
  static const titleFontSize = 15.0;
  static const titleLineHeight = 20 / 15;
  static const metadataFontSize = 14.0;
  static const metadataLineHeight = 18 / 14;
  static const amountFontSize = titleFontSize;
  static const amountLineHeight = titleLineHeight;

  static const directionIconSize = 18.0;
  static const warningIconSize = 18.0;
  static const navigationIconSize = 18.0;
  static const dividerThickness = 1.0;
  static const dividerInset = horizontalInset;
  static const minTouchHeight = leadingIconSize + topPadding + bottomPadding;
  static const selectionControlTapTargetSize = MaterialTapTargetSize.shrinkWrap;
  static const selectionControlDensity = VisualDensity.compact;
  static const textHeightBehavior = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
  );
}

/// Semantic styles for the transaction title, amount, and supporting metadata.
extension ButlerlyTransactionItemStyles on BuildContext {
  TextStyle get transactionItemAmount {
    final base = Theme.of(this).textTheme.titleMedium!;
    return designTokens.transactionTypography
        .amountStyle(base)
        .copyWith(
          color: colors.primaryText,
          fontFamily: base.fontFamily,
          fontFamilyFallback: base.fontFamilyFallback,
        );
  }

  TextStyle get transactionItemDate =>
      Theme.of(this).textTheme.bodyMedium!.copyWith(
        fontSize: designTokens.transactionTypography.metadata,
        height: designTokens.transactionTypography.metadataLineHeight,
        fontWeight: FontWeight.w400,
        color: colors.secondaryText,
      );

  TextStyle get transactionItemDescription {
    final base = Theme.of(this).textTheme.bodyMedium!;
    return designTokens.transactionTypography
        .titleStyle(base)
        .copyWith(
          color: colors.primaryText,
          fontFamily: base.fontFamily,
          fontFamilyFallback: base.fontFamilyFallback,
        );
  }

  TextStyle get transactionItemMetadata =>
      Theme.of(this).textTheme.bodyMedium!.copyWith(
        fontSize: designTokens.transactionTypography.metadata,
        height: designTokens.transactionTypography.metadataLineHeight,
        fontWeight: FontWeight.w400,
        color: colors.secondaryText,
      );

  Color transactionItemDirectionIcon(bool isIncome) =>
      isIncome ? colors.success : colors.primaryText;

  Color get transactionItemWarningIcon => colors.warning;

  Color get transactionItemNavigationIcon => colors.secondaryText;

  Color get transactionItemDivider =>
      designTokens.mode == ButlerlyLayoutMode.compact
      ? Color.alphaBlend(
          colors.secondaryText.withValues(
            alpha: ButlerlyTransactionItemTokens.compactDividerOpacity,
          ),
          colors.cardSurface,
        )
      : colors.cardDivider;
}

extension ButlerlyTransactionDetailStyles on BuildContext {
  TextStyle get transactionDetailAmount =>
      ButlerlyTypography.financialDetailAmount(
        Theme.of(this).textTheme.titleLarge!,
      );

  TextStyle get transactionDetailDescription =>
      Theme.of(this).textTheme.bodyMedium!;
}
