import 'dart:math' as math;

import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:flutter/material.dart';

enum ButlerlyVisualizationDensity { compact, regular }

abstract final class ButlerlyVisualizationTokens {
  static const compactChartHeight = 96.0;
  static const regularChartHeight = 160.0;
  static const compactDonutSize = 96.0;
  static const regularDonutSize = 144.0;
  static const horizontalLabelWidth = 76.0;
  static const horizontalValueMinWidth = 72.0;
  static const horizontalTrackHeight = 8.0;
  static const signedTrackHeight = 12.0;
  static const trendAxisWidth = 1.0;
  static const trendStrokeWidth = 2.0;
  static const trendPointRadius = 4.0;
  static const donutStrokeRatio = 0.22;
  static const legendMarkerSize = 10.0;
  static const narrowLayoutWidth = 360.0;
}

final class ButlerlyChartDatum {
  const ButlerlyChartDatum({
    required this.label,
    required this.value,
    this.color,
    this.valueLabel,
  });

  final String label;
  final double value;
  final Color? color;
  final String? valueLabel;
}

class ButlerlyHorizontalValueRow extends StatelessWidget {
  const ButlerlyHorizontalValueRow({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String valueLabel;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
      final stacked =
          constraints.maxWidth <
              ButlerlyVisualizationTokens.narrowLayoutWidth ||
          largeText;
      final track = ClipRRect(
        borderRadius: BorderRadius.circular(ButlerlyRadius.small),
        child: LinearProgressIndicator(
          value: fraction.clamp(0.0, 1.0).toDouble(),
          minHeight: ButlerlyVisualizationTokens.horizontalTrackHeight,
          backgroundColor: context.colors.subtleSurface,
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      );

      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                const SizedBox(width: ButlerlySpacing.compact),
                Flexible(
                  child: Text(
                    valueLabel,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: ButlerlySpacing.micro),
            track,
          ],
        );
      }

      return Row(
        children: [
          SizedBox(
            width: ButlerlyVisualizationTokens.horizontalLabelWidth,
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(child: track),
          const SizedBox(width: ButlerlySpacing.small),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: ButlerlyVisualizationTokens.horizontalValueMinWidth,
            ),
            child: Text(
              valueLabel,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        ],
      );
    },
  );
}

class ButlerlySignedHorizontalValueRow extends StatelessWidget {
  const ButlerlySignedHorizontalValueRow({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.denominator,
    required this.color,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double denominator;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fraction = (value.abs() / denominator).clamp(0.0, 1.0).toDouble();
    final track = SizedBox(
      height: ButlerlyVisualizationTokens.signedTrackHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final half = constraints.maxWidth / 2;
          final width = half * fraction;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: ButlerlyVisualizationTokens.horizontalTrackHeight,
                decoration: BoxDecoration(
                  color: context.colors.subtleSurface,
                  borderRadius: BorderRadius.circular(ButlerlyRadius.small),
                ),
              ),
              Positioned(
                left: half,
                top: 0,
                bottom: 0,
                child: Container(
                  width: ButlerlyVisualizationTokens.trendAxisWidth,
                  color: context.colors.secondaryText,
                ),
              ),
              Positioned(
                left: value < 0 ? half - width : half,
                width: width,
                top: ButlerlySpacing.xxs,
                bottom: ButlerlySpacing.xxs,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(ButlerlyRadius.small),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
        final stacked =
            constraints.maxWidth <
                ButlerlyVisualizationTokens.narrowLayoutWidth ||
            largeText;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  const SizedBox(width: ButlerlySpacing.compact),
                  Flexible(
                    child: Text(
                      valueLabel,
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ButlerlySpacing.micro),
              track,
            ],
          );
        }
        return Row(
          children: [
            SizedBox(
              width: ButlerlyVisualizationTokens.horizontalLabelWidth,
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(child: track),
            const SizedBox(width: ButlerlySpacing.small),
            ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: ButlerlyVisualizationTokens.horizontalValueMinWidth,
              ),
              child: Text(
                valueLabel,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Keeps a financial label and amount inline only when both fit at the active
/// locale, font and text scale. Otherwise gives the amount its own full row.
class ButlerlyResponsiveLabelAmount extends StatelessWidget {
  const ButlerlyResponsiveLabelAmount({
    super.key,
    required this.leading,
    required this.leadingWidth,
    required this.label,
    required this.amount,
  });

  final Widget leading;
  final double leadingWidth;
  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final amountStyle = style.copyWith(
      fontFeatures: ButlerlyTypography.financialAmountFeatures,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);

    double textWidth(String value, TextStyle textStyle) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: textStyle),
        textDirection: direction,
        textScaler: scaler,
        locale: locale,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final requiredWidth =
            leadingWidth +
            ButlerlySpacing.compact * 2 +
            textWidth(label, style) +
            textWidth(amount, amountStyle);
        final fits = requiredWidth <= constraints.maxWidth;
        final labelRow = Row(
          children: [
            leading,
            const SizedBox(width: ButlerlySpacing.compact),
            Expanded(child: Text(label)),
            if (fits) ...[
              const SizedBox(width: ButlerlySpacing.compact),
              Text(amount, textAlign: TextAlign.end, style: amountStyle),
            ],
          ],
        );
        if (fits) return labelRow;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            labelRow,
            const SizedBox(height: ButlerlySpacing.xxs),
            Text(amount, textAlign: TextAlign.end, style: amountStyle),
          ],
        );
      },
    );
  }
}

class ButlerlyDonutVisualization extends StatelessWidget {
  const ButlerlyDonutVisualization({
    super.key,
    required this.data,
    required this.valueLabel,
    this.density = ButlerlyVisualizationDensity.compact,
    this.legendBelow = false,
    this.equalWidthColumns = false,
    this.compactLegendRows = false,
    this.onDatumTap,
  });

  final List<ButlerlyChartDatum> data;
  final String Function(double value, double total) valueLabel;
  final ButlerlyVisualizationDensity density;
  final bool legendBelow;

  /// Give the donut and legend one half of the available width each when
  /// side by side. Narrow layouts and large text still stack vertically.
  final bool equalWidthColumns;

  /// Use an 8px gap between legend rows, with no trailing gap. Colors,
  /// labels, actions, and semantics remain unchanged.
  final bool compactLegendRows;
  final ValueChanged<ButlerlyChartDatum>? onDatumTap;

  @override
  Widget build(BuildContext context) {
    final usable = data.where((item) => item.value > 0).toList(growable: false);
    final total = usable.fold<double>(0, (sum, item) => sum + item.value);
    if (usable.isEmpty || total <= 0) return const SizedBox.shrink();

    final colors =
        ButlerlyChartColors.distinctSeriesColors(
              usable.map((item) => item.color),
            )
            .map(
              (color) => ButlerlyChartColors.forSurface(
                color,
                context.colors.cardSurface,
              ),
            )
            .toList(growable: false);
    final size = switch (density) {
      ButlerlyVisualizationDensity.compact =>
        ButlerlyVisualizationTokens.compactDonutSize,
      ButlerlyVisualizationDensity.regular =>
        ButlerlyVisualizationTokens.regularDonutSize,
    };
    final semanticLabel = usable
        .map(
          (item) =>
              '${item.label}: ${item.valueLabel ?? valueLabel(item.value, total)}',
        )
        .join(', ');

    return Semantics(
      label: onDatumTap == null ? semanticLabel : null,
      child: ExcludeSemantics(
        excluding: onDatumTap == null,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
            final stacked =
                legendBelow ||
                constraints.maxWidth <
                    ButlerlyVisualizationTokens.narrowLayoutWidth ||
                largeText;
            final chart = SizedBox.square(
              key: const ValueKey('butlerly-donut-chart'),
              dimension: size,
              child: CustomPaint(
                painter: _ButlerlyDonutPainter(
                  values: usable.map((item) => item.value).toList(),
                  colors: colors,
                ),
              ),
            );
            final legend = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = 0; index < usable.length; index++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: compactLegendRows
                          ? (index < usable.length - 1
                                ? ButlerlySpacing.compact
                                : ButlerlySpacing.none)
                          : ButlerlySpacing.micro,
                    ),
                    child: _legendRow(usable[index], colors[index], total),
                  ),
              ],
            );

            if (stacked) {
              return Column(
                children: [
                  chart,
                  const SizedBox(height: ButlerlySpacing.standard),
                  legend,
                ],
              );
            }
            if (equalWidthColumns) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    key: const ValueKey('butlerly-donut-chart-column'),
                    child: Center(child: chart),
                  ),
                  Expanded(
                    key: const ValueKey('butlerly-donut-legend-column'),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: ButlerlySpacing.compact,
                      ),
                      child: legend,
                    ),
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                chart,
                const SizedBox(width: ButlerlySpacing.standard),
                Expanded(child: legend),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _legendRow(ButlerlyChartDatum datum, Color color, double total) {
    final amount = datum.valueLabel ?? valueLabel(datum.value, total);
    final onTap = onDatumTap == null ? null : () => onDatumTap!(datum);
    return Semantics(
      container: true,
      button: onTap != null,
      label: '${datum.label}: $amount',
      onTap: onTap,
      child: InkWell(
        excludeFromSemantics: true,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: compactLegendRows
                ? ButlerlySpacing.none
                : ButlerlySpacing.xxs,
          ),
          child: ExcludeSemantics(
            child: ButlerlyResponsiveLabelAmount(
              leadingWidth: ButlerlyVisualizationTokens.legendMarkerSize,
              leading: Container(
                width: ButlerlyVisualizationTokens.legendMarkerSize,
                height: ButlerlyVisualizationTokens.legendMarkerSize,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              label: datum.label,
              amount: amount,
            ),
          ),
        ),
      ),
    );
  }
}

class ButlerlyTrendVisualization extends StatelessWidget {
  const ButlerlyTrendVisualization({
    super.key,
    required this.data,
    required this.valueLabel,
    this.lineColor,
    this.showLabels = false,
    this.density = ButlerlyVisualizationDensity.compact,
  });

  final List<ButlerlyChartDatum> data;
  final String Function(double value) valueLabel;
  final Color? lineColor;
  final bool showLabels;
  final ButlerlyVisualizationDensity density;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();
    final height = switch (density) {
      ButlerlyVisualizationDensity.compact =>
        ButlerlyVisualizationTokens.compactChartHeight,
      ButlerlyVisualizationDensity.regular =>
        ButlerlyVisualizationTokens.regularChartHeight,
    };
    return Semantics(
      label: data
          .map(
            (item) =>
                '${item.label}: ${item.valueLabel ?? valueLabel(item.value)}',
          )
          .join(', '),
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox(
              height: height,
              width: double.infinity,
              child: CustomPaint(
                painter: _ButlerlyTrendPainter(
                  values: data
                      .map((item) => item.value)
                      .toList(growable: false),
                  lineColor: lineColor ?? context.colors.info,
                  axisColor: context.colors.cardDivider,
                  showPoints: density == ButlerlyVisualizationDensity.regular,
                ),
              ),
            ),
            if (showLabels) ...[
              const SizedBox(height: ButlerlySpacing.compact),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final item in data)
                    Flexible(
                      child: Text(
                        item.label,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.fade,
                        maxLines: 2,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ButlerlyDonutPainter extends CustomPainter {
  const _ButlerlyDonutPainter({required this.values, required this.colors});

  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) return;
    final rect = Offset.zero & size;
    final strokeWidth =
        size.shortestSide * ButlerlyVisualizationTokens.donutStrokeRatio;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    var start = -math.pi / 2;
    for (var index = 0; index < values.length; index++) {
      final sweep = values[index] / total * math.pi * 2;
      paint.color = colors[index % colors.length];
      canvas.drawArc(rect.deflate(strokeWidth / 2), start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _ButlerlyDonutPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.colors != colors;
}

class _ButlerlyTrendPainter extends CustomPainter {
  const _ButlerlyTrendPainter({
    required this.values,
    required this.lineColor,
    required this.axisColor,
    required this.showPoints,
  });

  final List<double> values;
  final Color lineColor;
  final Color axisColor;
  final bool showPoints;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final range = maxValue == minValue ? 1.0 : maxValue - minValue;
    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = ButlerlyVisualizationTokens.trendAxisWidth;
    canvas.drawLine(
      Offset(0, size.height - ButlerlyVisualizationTokens.trendAxisWidth),
      Offset(
        size.width,
        size.height - ButlerlyVisualizationTokens.trendAxisWidth,
      ),
      axisPaint,
    );

    final path = Path();
    final points = <Offset>[];
    for (var index = 0; index < values.length; index++) {
      final x = values.length == 1
          ? size.width / 2
          : size.width * index / (values.length - 1);
      final normalized = (values[index] - minValue) / range;
      final verticalInset = ButlerlySpacing.compact;
      final y =
          size.height -
          verticalInset -
          normalized * (size.height - verticalInset * 2);
      final point = Offset(x, y);
      points.add(point);
      if (index == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }

    if (values.length > 1) {
      canvas.drawPath(
        path,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = ButlerlyVisualizationTokens.trendStrokeWidth,
      );
    }
    if (showPoints) {
      final pointPaint = Paint()
        ..color = lineColor
        ..style = PaintingStyle.fill;
      for (final point in points) {
        canvas.drawCircle(
          point,
          ButlerlyVisualizationTokens.trendPointRadius,
          pointPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ButlerlyTrendPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.axisColor != axisColor ||
      oldDelegate.showPoints != showPoints;
}final colors = ButlerlyChartColors.distinctSeriesColors(
      usable.map((item) => item.color),
      surface: context.colors.cardSurface,
    );

import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:flutter/material.dart';

enum ButlerlyVisualizationDensity { compact, regular }

abstract final class ButlerlyVisualizationTokens {
  static const compactChartHeight = 96.0;
  static const regularChartHeight = 160.0;
  static const compactDonutSize = 96.0;
  static const regularDonutSize = 144.0;
  static const horizontalLabelWidth = 76.0;
  static const horizontalValueMinWidth = 72.0;
  static const horizontalTrackHeight = 8.0;
  static const signedTrackHeight = 12.0;
  static const trendAxisWidth = 1.0;
  static const trendStrokeWidth = 2.0;
  static const trendPointRadius = 4.0;
  static const donutStrokeRatio = 0.22;
  static const legendMarkerSize = 10.0;
  static const narrowLayoutWidth = 360.0;
}

final class ButlerlyChartDatum {
  const ButlerlyChartDatum({
    required this.label,
    required this.value,
    this.color,
    this.valueLabel,
  });

  final String label;
  final double value;
  final Color? color;
  final String? valueLabel;
}

class ButlerlyHorizontalValueRow extends StatelessWidget {
  const ButlerlyHorizontalValueRow({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String valueLabel;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
      final stacked =
          constraints.maxWidth <
              ButlerlyVisualizationTokens.narrowLayoutWidth ||
          largeText;
      final track = ClipRRect(
        borderRadius: BorderRadius.circular(ButlerlyRadius.small),
        child: LinearProgressIndicator(
          value: fraction.clamp(0.0, 1.0).toDouble(),
          minHeight: ButlerlyVisualizationTokens.horizontalTrackHeight,
          backgroundColor: context.colors.subtleSurface,
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      );

      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                const SizedBox(width: ButlerlySpacing.compact),
                Flexible(
                  child: Text(
                    valueLabel,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: ButlerlySpacing.micro),
            track,
          ],
        );
      }

      return Row(
        children: [
          SizedBox(
            width: ButlerlyVisualizationTokens.horizontalLabelWidth,
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(child: track),
          const SizedBox(width: ButlerlySpacing.small),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: ButlerlyVisualizationTokens.horizontalValueMinWidth,
            ),
            child: Text(
              valueLabel,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        ],
      );
    },
  );
}

class ButlerlySignedHorizontalValueRow extends StatelessWidget {
  const ButlerlySignedHorizontalValueRow({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.denominator,
    required this.color,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double denominator;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fraction = (value.abs() / denominator).clamp(0.0, 1.0).toDouble();
    final track = SizedBox(
      height: ButlerlyVisualizationTokens.signedTrackHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final half = constraints.maxWidth / 2;
          final width = half * fraction;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: ButlerlyVisualizationTokens.horizontalTrackHeight,
                decoration: BoxDecoration(
                  color: context.colors.subtleSurface,
                  borderRadius: BorderRadius.circular(ButlerlyRadius.small),
                ),
              ),
              Positioned(
                left: half,
                top: 0,
                bottom: 0,
                child: Container(
                  width: ButlerlyVisualizationTokens.trendAxisWidth,
                  color: context.colors.secondaryText,
                ),
              ),
              Positioned(
                left: value < 0 ? half - width : half,
                width: width,
                top: ButlerlySpacing.xxs,
                bottom: ButlerlySpacing.xxs,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(ButlerlyRadius.small),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
        final stacked =
            constraints.maxWidth <
                ButlerlyVisualizationTokens.narrowLayoutWidth ||
            largeText;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  const SizedBox(width: ButlerlySpacing.compact),
                  Flexible(
                    child: Text(
                      valueLabel,
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: ButlerlySpacing.micro),
              track,
            ],
          );
        }
        return Row(
          children: [
            SizedBox(
              width: ButlerlyVisualizationTokens.horizontalLabelWidth,
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(child: track),
            const SizedBox(width: ButlerlySpacing.small),
            ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: ButlerlyVisualizationTokens.horizontalValueMinWidth,
              ),
              child: Text(
                valueLabel,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Keeps a financial label and amount inline only when both fit at the active
/// locale, font and text scale. Otherwise gives the amount its own full row.
class ButlerlyResponsiveLabelAmount extends StatelessWidget {
  const ButlerlyResponsiveLabelAmount({
    super.key,
    required this.leading,
    required this.leadingWidth,
    required this.label,
    required this.amount,
  });

  final Widget leading;
  final double leadingWidth;
  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final amountStyle = style.copyWith(
      fontFeatures: ButlerlyTypography.financialAmountFeatures,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);

    double textWidth(String value, TextStyle textStyle) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: textStyle),
        textDirection: direction,
        textScaler: scaler,
        locale: locale,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final requiredWidth =
            leadingWidth +
            ButlerlySpacing.compact * 2 +
            textWidth(label, style) +
            textWidth(amount, amountStyle);
        final fits = requiredWidth <= constraints.maxWidth;
        final labelRow = Row(
          children: [
            leading,
            const SizedBox(width: ButlerlySpacing.compact),
            Expanded(child: Text(label)),
            if (fits) ...[
              const SizedBox(width: ButlerlySpacing.compact),
              Text(amount, textAlign: TextAlign.end, style: amountStyle),
            ],
          ],
        );
        if (fits) return labelRow;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            labelRow,
            const SizedBox(height: ButlerlySpacing.xxs),
            Text(amount, textAlign: TextAlign.end, style: amountStyle),
          ],
        );
      },
    );
  }
}

class ButlerlyDonutVisualization extends StatelessWidget {
  const ButlerlyDonutVisualization({
    super.key,
    required this.data,
    required this.valueLabel,
    this.density = ButlerlyVisualizationDensity.compact,
    this.legendBelow = false,
    this.equalWidthColumns = false,
    this.compactLegendRows = false,
    this.onDatumTap,
  });

  final List<ButlerlyChartDatum> data;
  final String Function(double value, double total) valueLabel;
  final ButlerlyVisualizationDensity density;
  final bool legendBelow;

  /// Give the donut and legend one half of the available width each when
  /// side by side. Narrow layouts and large text still stack vertically.
  final bool equalWidthColumns;

  /// Use an 8px gap between legend rows, with no trailing gap. Colors,
  /// labels, actions, and semantics remain unchanged.
  final bool compactLegendRows;
  final ValueChanged<ButlerlyChartDatum>? onDatumTap;

  @override
  Widget build(BuildContext context) {
    final usable = data.where((item) => item.value > 0).toList(growable: false);
    final total = usable.fold<double>(0, (sum, item) => sum + item.value);
    if (usable.isEmpty || total <= 0) return const SizedBox.shrink();

    final colors =
        ButlerlyChartColors.distinctSeriesColors(
              usable.map((item) => item.color),
            )
            .map(
              (color) => ButlerlyChartColors.forSurface(
                color,
                context.colors.cardSurface,
              ),
            )
            .toList(growable: false);
    final size = switch (density) {
      ButlerlyVisualizationDensity.compact =>
        ButlerlyVisualizationTokens.compactDonutSize,
      ButlerlyVisualizationDensity.regular =>
        ButlerlyVisualizationTokens.regularDonutSize,
    };
    final semanticLabel = usable
        .map(
          (item) =>
              '${item.label}: ${item.valueLabel ?? valueLabel(item.value, total)}',
        )
        .join(', ');

    return Semantics(
      label: onDatumTap == null ? semanticLabel : null,
      child: ExcludeSemantics(
        excluding: onDatumTap == null,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
            final stacked =
                legendBelow ||
                constraints.maxWidth <
                    ButlerlyVisualizationTokens.narrowLayoutWidth ||
                largeText;
            final chart = SizedBox.square(
              key: const ValueKey('butlerly-donut-chart'),
              dimension: size,
              child: CustomPaint(
                painter: _ButlerlyDonutPainter(
                  values: usable.map((item) => item.value).toList(),
                  colors: colors,
                ),
              ),
            );
            final legend = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = 0; index < usable.length; index++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: compactLegendRows
                          ? (index < usable.length - 1
                                ? ButlerlySpacing.compact
                                : ButlerlySpacing.none)
                          : ButlerlySpacing.micro,
                    ),
                    child: _legendRow(usable[index], colors[index], total),
                  ),
              ],
            );

            if (stacked) {
              return Column(
                children: [
                  chart,
                  const SizedBox(height: ButlerlySpacing.standard),
                  legend,
                ],
              );
            }
            if (equalWidthColumns) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    key: const ValueKey('butlerly-donut-chart-column'),
                    child: Center(child: chart),
                  ),
                  Expanded(
                    key: const ValueKey('butlerly-donut-legend-column'),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: ButlerlySpacing.compact,
                      ),
                      child: legend,
                    ),
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                chart,
                const SizedBox(width: ButlerlySpacing.standard),
                Expanded(child: legend),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _legendRow(ButlerlyChartDatum datum, Color color, double total) {
    final amount = datum.valueLabel ?? valueLabel(datum.value, total);
    final onTap = onDatumTap == null ? null : () => onDatumTap!(datum);
    return Semantics(
      container: true,
      button: onTap != null,
      label: '${datum.label}: $amount',
      onTap: onTap,
      child: InkWell(
        excludeFromSemantics: true,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: compactLegendRows
                ? ButlerlySpacing.none
                : ButlerlySpacing.xxs,
          ),
          child: ExcludeSemantics(
            child: ButlerlyResponsiveLabelAmount(
              leadingWidth: ButlerlyVisualizationTokens.legendMarkerSize,
              leading: Container(
                width: ButlerlyVisualizationTokens.legendMarkerSize,
                height: ButlerlyVisualizationTokens.legendMarkerSize,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              label: datum.label,
              amount: amount,
            ),
          ),
        ),
      ),
    );
  }
}

class ButlerlyTrendVisualization extends StatelessWidget {
  const ButlerlyTrendVisualization({
    super.key,
    required this.data,
    required this.valueLabel,
    this.lineColor,
    this.showLabels = false,
    this.density = ButlerlyVisualizationDensity.compact,
  });

  final List<ButlerlyChartDatum> data;
  final String Function(double value) valueLabel;
  final Color? lineColor;
  final bool showLabels;
  final ButlerlyVisualizationDensity density;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();
    final height = switch (density) {
      ButlerlyVisualizationDensity.compact =>
        ButlerlyVisualizationTokens.compactChartHeight,
      ButlerlyVisualizationDensity.regular =>
        ButlerlyVisualizationTokens.regularChartHeight,
    };
    return Semantics(
      label: data
          .map(
            (item) =>
                '${item.label}: ${item.valueLabel ?? valueLabel(item.value)}',
          )
          .join(', '),
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox(
              height: height,
              width: double.infinity,
              child: CustomPaint(
                painter: _ButlerlyTrendPainter(
                  values: data
                      .map((item) => item.value)
                      .toList(growable: false),
                  lineColor: lineColor ?? context.colors.info,
                  axisColor: context.colors.cardDivider,
                  showPoints: density == ButlerlyVisualizationDensity.regular,
                ),
              ),
            ),
            if (showLabels) ...[
              const SizedBox(height: ButlerlySpacing.compact),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final item in data)
                    Flexible(
                      child: Text(
                        item.label,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.fade,
                        maxLines: 2,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ButlerlyDonutPainter extends CustomPainter {
  const _ButlerlyDonutPainter({required this.values, required this.colors});

  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) return;
    final rect = Offset.zero & size;
    final strokeWidth =
        size.shortestSide * ButlerlyVisualizationTokens.donutStrokeRatio;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    var start = -math.pi / 2;
    for (var index = 0; index < values.length; index++) {
      final sweep = values[index] / total * math.pi * 2;
      paint.color = colors[index % colors.length];
      canvas.drawArc(rect.deflate(strokeWidth / 2), start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _ButlerlyDonutPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.colors != colors;
}

class _ButlerlyTrendPainter extends CustomPainter {
  const _ButlerlyTrendPainter({
    required this.values,
    required this.lineColor,
    required this.axisColor,
    required this.showPoints,
  });

  final List<double> values;
  final Color lineColor;
  final Color axisColor;
  final bool showPoints;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final range = maxValue == minValue ? 1.0 : maxValue - minValue;
    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = ButlerlyVisualizationTokens.trendAxisWidth;
    canvas.drawLine(
      Offset(0, size.height - ButlerlyVisualizationTokens.trendAxisWidth),
      Offset(
        size.width,
        size.height - ButlerlyVisualizationTokens.trendAxisWidth,
      ),
      axisPaint,
    );

    final path = Path();
    final points = <Offset>[];
    for (var index = 0; index < values.length; index++) {
      final x = values.length == 1
          ? size.width / 2
          : size.width * index / (values.length - 1);
      final normalized = (values[index] - minValue) / range;
      final verticalInset = ButlerlySpacing.compact;
      final y =
          size.height -
          verticalInset -
          normalized * (size.height - verticalInset * 2);
      final point = Offset(x, y);
      points.add(point);
      if (index == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }

    if (values.length > 1) {
      canvas.drawPath(
        path,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = ButlerlyVisualizationTokens.trendStrokeWidth,
      );
    }
    if (showPoints) {
      final pointPaint = Paint()
        ..color = lineColor
        ..style = PaintingStyle.fill;
      for (final point in points) {
        canvas.drawCircle(
          point,
          ButlerlyVisualizationTokens.trendPointRadius,
          pointPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ButlerlyTrendPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.axisColor != axisColor ||
      oldDelegate.showPoints != showPoints;
}
