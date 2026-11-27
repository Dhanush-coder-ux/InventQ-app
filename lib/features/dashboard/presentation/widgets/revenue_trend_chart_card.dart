import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

class _YAxisScale {
  final double minY;
  final double maxY;
  final double interval;

  const _YAxisScale({
    required this.minY,
    required this.maxY,
    required this.interval,
  });
}

class RevenueTrendChartCard extends StatefulWidget {
  final List<TrendPoint> trendPoints;
  final DashboardPeriod period;

  const RevenueTrendChartCard({
    super.key,
    required this.trendPoints,
    required this.period,
  });

  @override
  State<RevenueTrendChartCard> createState() => _RevenueTrendChartCardState();
}

class _RevenueTrendChartCardState extends State<RevenueTrendChartCard> {
  static double _niceStep(double roughStep) {
    if (!roughStep.isFinite || roughStep <= 0) return 250.0;
    final magnitude =
        math.pow(10, (math.log(roughStep) / math.ln10).floor()).toDouble();
    final fraction = roughStep / magnitude;
    const steps = [1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 7.5, 10.0];
    for (final s in steps) {
      if (fraction <= s) return s * magnitude;
    }
    return 10.0 * magnitude;
  }

  static _YAxisScale _computeYScale(List<TrendPoint> points) {
    final values = <double>[];
    for (final p in points) {
      if (p.revenue.isFinite) values.add(p.revenue);
      if (p.profit.isFinite) values.add(p.profit);
    }
    if (values.isEmpty) {
      return const _YAxisScale(minY: 0.0, maxY: 1000.0, interval: 250.0);
    }

    final rawMin = values.reduce(math.min);
    final rawMax = values.reduce(math.max);
    final baseMin = math.min(0.0, rawMin);
    final baseMax = math.max(0.0, rawMax);
    final span = baseMax - baseMin;

    if (span <= 0) {
      return const _YAxisScale(minY: 0.0, maxY: 1000.0, interval: 250.0);
    }

    final paddedMax = baseMax > 0 ? baseMax + span * 0.14 : 0.0;
    final paddedMin = baseMin < 0 ? baseMin - span * 0.14 : 0.0;
    final interval = _niceStep((paddedMax - paddedMin) / 4);

    var minY = paddedMin < 0 ? (paddedMin / interval).floor() * interval : 0.0;
    var maxY = paddedMax > 0 ? (paddedMax / interval).ceil() * interval : 0.0;

    if (maxY - minY <= 0) {
      maxY = minY + interval;
    }

    return _YAxisScale(minY: minY, maxY: maxY, interval: interval);
  }

  static String _formatAxisValue(double value) {
    if (value.abs() < 0.005) return CurrencyFormatter.formatShort(0);
    return CurrencyFormatter.formatShort(value);
  }

  double _computeLeftReservedSize(_YAxisScale scale) {
    var maxChars = 3;
    for (var i = 0; i <= 12; i++) {
      final tick = scale.minY + i * scale.interval;
      if (tick > scale.maxY + scale.interval * 0.01) break;
      final label = _formatAxisValue(tick);
      if (label.length > maxChars) maxChars = label.length;
    }
    return (maxChars * 6.0 + 12.0).clamp(48.0, 74.0);
  }

  bool _shouldShowBottomLabel(int index, int count, int step) {
    if (count <= 1) return index == 0;
    if (index == 0 || index == count - 1) return true;
    if (index % step != 0) return false;
    // Avoid colliding with the final label at (count - 1).
    return (count - 1 - index) >= (step * 0.6).ceil();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.trendPoints.isEmpty) {
      return const SizedBox.shrink();
    }

    final scale = _computeYScale(widget.trendPoints);
    final leftReservedSize = _computeLeftReservedSize(scale);
    const rightReservedSize = 14.0;
    const topReservedSize = 10.0;
    const bottomReservedSize = 28.0;

    final pointCount = widget.trendPoints.length;
    final minX = pointCount == 1 ? -0.5 : 0.0;
    final maxX = pointCount == 1 ? 0.5 : (pointCount - 1).toDouble();

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Revenue & Profit Trends', style: AppTypography.h4),
        const SizedBox(height: 2),
        Text(
          'Performance overview',
          style: AppTypography.caption.copyWith(color: AppColors.textTertiary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    final legend = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: 4,
      children: [
        _legendItem('Revenue', AppColors.primary),
        _legendItem('Profit', AppColors.accentGold),
      ],
    );

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactHeader = constraints.maxWidth < 275;
          final chartHeight =
              (constraints.maxWidth * 0.54).clamp(178.0, 224.0);
          final plotWidth = math.max(
            120.0,
            constraints.maxWidth - leftReservedSize - rightReservedSize,
          );
          final maxReadableLabels = (plotWidth / 56.0).floor().clamp(2, 7);
          final xStep = pointCount <= maxReadableLabels
              ? 1
              : (pointCount / maxReadableLabels).ceil();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isCompactHeader) ...[
                titleBlock,
                const SizedBox(height: AppSpacing.xs),
                legend,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: titleBlock),
                    const SizedBox(width: AppSpacing.sm),
                    legend,
                  ],
                ),
              const SizedBox(height: AppSpacing.md),

              // Clipped Line Chart
              ClipRect(
                child: SizedBox(
                  height: chartHeight,
                  width: double.infinity,
                  child: LineChart(
                    LineChartData(
                      minX: minX,
                      maxX: maxX,
                      minY: scale.minY,
                      maxY: scale.maxY,
                      clipData: const FlClipData.all(),
                      extraLinesData: scale.minY < 0
                          ? ExtraLinesData(
                              horizontalLines: [
                                HorizontalLine(
                                  y: 0,
                                  color: AppColors.border,
                                  strokeWidth: 1,
                                ),
                              ],
                            )
                          : const ExtraLinesData(),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: scale.interval,
                        getDrawingHorizontalLine: (value) => FlLine(
                          color: AppColors.borderLight,
                          strokeWidth: 1,
                          dashArray: [4, 4],
                        ),
                      ),
                      titlesData: FlTitlesData(
                        show: true,
                        topTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: topReservedSize,
                            getTitlesWidget: (_, _) => const SizedBox.shrink(),
                          ),
                        ),
                        rightTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: rightReservedSize,
                            getTitlesWidget: (_, _) => const SizedBox.shrink(),
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: leftReservedSize,
                            interval: scale.interval,
                            getTitlesWidget: (value, meta) {
                              if (value < scale.minY - 0.01 ||
                                  value > scale.maxY + 0.01) {
                                return const SizedBox.shrink();
                              }
                              return SideTitleWidget(
                                meta: meta,
                                space: 6,
                                child: Text(
                                  _formatAxisValue(value),
                                  maxLines: 1,
                                  softWrap: false,
                                  textAlign: TextAlign.right,
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 9.5,
                                    color: AppColors.textTertiary,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: bottomReservedSize,
                            interval: 1,
                            getTitlesWidget: (value, meta) {
                              if ((value - value.roundToDouble()).abs() > 0.01) {
                                return const SizedBox.shrink();
                              }
                              final index = value.round();
                              if (index < 0 || index >= pointCount) {
                                return const SizedBox.shrink();
                              }
                              if (!_shouldShowBottomLabel(index, pointCount, xStep)) {
                                return const SizedBox.shrink();
                              }
                              return SideTitleWidget(
                                meta: meta,
                                space: 8,
                                fitInside: SideTitleFitInsideData.fromTitleMeta(
                                  meta,
                                  enabled: true,
                                  distanceFromEdge: 0,
                                ),
                                child: Text(
                                  widget.trendPoints[index].label,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 10,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          getTooltipColor: (_) => AppColors.surface,
                          tooltipBorder: const BorderSide(color: AppColors.borderLight),
                          tooltipBorderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                          getTooltipItems: (touchedSpots) {
                            return touchedSpots.map((spot) {
                              final isRevenue = spot.barIndex == 0;
                              final label = isRevenue ? 'Rev' : 'Profit';
                              return LineTooltipItem(
                                '$label: ${CurrencyFormatter.format(spot.y)}',
                                AppTypography.captionBold.copyWith(
                                  color: isRevenue
                                      ? AppColors.primary
                                      : AppColors.accentGold,
                                  fontSize: 11,
                                ),
                              );
                            }).toList();
                          },
                        ),
                      ),
                      lineBarsData: [
                        // Revenue Line
                        LineChartBarData(
                          spots: widget.trendPoints.asMap().entries.map((entry) {
                            return FlSpot(entry.key.toDouble(), entry.value.revenue);
                          }).toList(),
                          isCurved: pointCount > 2,
                          curveSmoothness: 0.3,
                          preventCurveOverShooting: true,
                          color: AppColors.primary,
                          barWidth: 2.8,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: pointCount <= 8,
                            getDotPainter: (spot, percent, barData, index) =>
                                FlDotCirclePainter(
                              radius: 3,
                              color: AppColors.primary,
                              strokeWidth: 1.5,
                              strokeColor: Colors.white,
                            ),
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            applyCutOffY: true,
                            cutOffY: 0,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                AppColors.primary.withAlpha(50),
                                AppColors.primary.withAlpha(0),
                              ],
                            ),
                          ),
                        ),
                        // Profit Line
                        LineChartBarData(
                          spots: widget.trendPoints.asMap().entries.map((entry) {
                            return FlSpot(entry.key.toDouble(), entry.value.profit);
                          }).toList(),
                          isCurved: pointCount > 2,
                          curveSmoothness: 0.3,
                          preventCurveOverShooting: true,
                          color: AppColors.accentGold,
                          barWidth: 2.2,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: pointCount <= 8,
                            getDotPainter: (spot, percent, barData, index) =>
                                FlDotCirclePainter(
                              radius: 2.5,
                              color: AppColors.accentGold,
                              strokeWidth: 1.2,
                              strokeColor: Colors.white,
                            ),
                          ),
                          belowBarData: BarAreaData(show: false),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTypography.captionBold.copyWith(
            color: AppColors.textSecondary,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}
