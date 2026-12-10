import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/theme/butlerly_responsive_design_tokens.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('financial metrics and performance follow appearance, not accent', () {
    for (final accent in ButlerlyColorTheme.values) {
      for (final theme in [
        AppTheme.lightFor(accent),
        AppTheme.navyFor(accent),
        AppTheme.darkFor(accent),
      ]) {
        final colors = theme.extension<ButlerlySemanticColors>()!;
        final metrics = ButlerlyHomeColorTokens.forColors(colors);
        expect(metrics.income, colors.success);
        expect(metrics.spending, colors.error);
        expect(metrics.net, colors.info);
        expect(metrics.onMetric, colors.primaryText);
        expect(metrics.performance(10), metrics.income);
        expect(metrics.performance(-10), metrics.spending);
        expect(metrics.performance(10, isSpending: true), metrics.spending);
        expect(metrics.performance(-10, isSpending: true), metrics.income);
        expect(metrics.performance(10, isCount: true), colors.secondaryText);
        expect(metrics.performance(0), colors.secondaryText);
        expect(metrics.performance(null), colors.secondaryText);
      }
    }
  });

  test('Home uses consistent financial and card typography across modes', () {
    final compact = ButlerlyHomeTypographyTokens.forMode(
      ButlerlyLayoutMode.compact,
    );
    final medium = ButlerlyHomeTypographyTokens.forMode(
      ButlerlyLayoutMode.medium,
    );
    final wide = ButlerlyHomeTypographyTokens.forMode(ButlerlyLayoutMode.wide);

    expect(compact.brand, 24);
    expect(compact.greeting, 20);
    expect(compact.cardTitle, 18);
    expect(compact.summaryAmount, 20);
    expect(
      compact.summaryAmountStyle(const TextStyle()).fontWeight,
      FontWeight.w600,
    );
    expect(compact.summaryComparisonStyle(const TextStyle()).fontSize, 12);
    expect(compact.categoryText, 13);
    expect(compact.chartLabel, 13);
    expect(medium.brand, 32);
    expect(medium.greeting, 24);
    expect(medium.cardTitle, 18);
    expect(medium.summaryAmount, 24);
    expect(wide.greeting, 16);
    expect(wide.cardTitle, medium.cardTitle);
    expect(wide.summaryAmount, medium.summaryAmount);
  });

  test('Semantic gutters, inner card padding and card gaps remain aligned', () {
    for (final mode in ButlerlyLayoutMode.values) {
      final spacing = ButlerlyGeometryTokens.forMode(mode);
      expect(spacing.pageGutter, ButlerlySize.contentGutter);
      expect(spacing.cardPadding, ButlerlySpacing.cardPadding);
      expect(spacing.cardGap, ButlerlySpacing.cardGap);
      expect(spacing.innerCardGutter, 8);
      expect(spacing.innerCardPadding, 4);
    }
  });

  test('Home summary geometry preserves Compact V2 and desktop contracts', () {
    final compact = ButlerlyHomeSummaryGeometryTokens.forMode(
      ButlerlyLayoutMode.compact,
    );
    final medium = ButlerlyHomeSummaryGeometryTokens.forMode(
      ButlerlyLayoutMode.medium,
    );
    final wide = ButlerlyHomeSummaryGeometryTokens.forMode(
      ButlerlyLayoutMode.wide,
    );

    expect(compact.tilePadding, const EdgeInsets.fromLTRB(4, 8, 4, 4));
    expect(compact.interTileGap, 4);
    expect(compact.iconLabelGap, 4);
    expect(compact.labelValueGap, 0);
    expect(compact.valueComparisonGap, 0);
    expect(compact.labelHeight, 18);
    expect(compact.valueHeight, 24);
    expect(compact.comparisonLineHeight, 1.25);
    expect(compact.comparisonHeight, isNull);

    expect(medium.tilePadding, const EdgeInsets.fromLTRB(4, 10, 4, 12));
    expect(medium.interTileGap, 8);
    expect(medium.iconLabelGap, 6);
    expect(medium.labelValueGap, 4);
    expect(medium.valueComparisonGap, 4);
    expect(medium.labelHeight, 20);
    expect(medium.valueHeight, 28);
    expect(medium.comparisonHeight, 16);
    expect(wide, same(medium));
  });

  test(
    'Transaction row scale varies by mode without shrinking touch targets',
    () {
      final compact = ButlerlyTransactionTypographyTokens.forMode(
        ButlerlyLayoutMode.compact,
      );
      final medium = ButlerlyTransactionTypographyTokens.forMode(
        ButlerlyLayoutMode.medium,
      );
      final wide = ButlerlyTransactionTypographyTokens.forMode(
        ButlerlyLayoutMode.wide,
      );

      expect(compact.title, 15);
      expect(compact.amount, 15);
      expect(compact.metadata, 12);
      expect(compact.badge, 12);
      expect(medium.title, 15);
      expect(medium.amount, 16);
      expect(medium.metadata, 14);
      expect(medium.badge, 12);
      expect(wide.title, medium.title);

      for (final mode in ButlerlyLayoutMode.values) {
        final geometry = ButlerlyTransactionGeometryTokens.forMode(mode);
        expect(geometry.horizontalInset, 8);
        expect(geometry.verticalPadding, 12);
        expect(geometry.dividerInset, 8);
        expect(geometry.minimumRowHeight, 72);
      }
    },
  );

  testWidgets('Resolved design uses the active light/dark palette', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      ButlerlyResponsiveDesignTokens? design;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) {
              design = context.designTokens;
              return const Scaffold(body: SizedBox.shrink());
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final colors = theme.extension<ButlerlySemanticColors>()!;
      expect(design?.colors.background, colors.background);
      expect(design?.colors.primaryText, colors.primaryText);
      expect(design?.colors.interactive, colors.interactive);
      expect(design?.homeColors.onMetric, colors.primaryText);
      expect(design?.geometry.cardGap, ButlerlySpacing.cardGap);
    }
  });
}
