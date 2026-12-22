import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/theme/app_typography.dart';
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
  // Exact colors from React AnalyticDashboard.tsx Revenue & Profit Trend section
  static const Color _revenueColor = Color(0xFF286038);
  static const Color _profitColor = Color(0xFF0D9F6E);
  static const Color _gridColor = Color(0xFFE5EAF0);
  static const Color _axisTextColor = Color(0xFF74839A);
  static const Color _titleColor = Color(0xFF27364B);

  static double _niceStep(double roughStep) {
    if (!roughStep.isFinite || roughStep <= 0) return 250.0;
    final magnitude = math
        .pow(10, (math.log(roughStep) / math.ln10).floor())
        .toDouble();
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

  double _labelWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  bool _shouldShowBottomLabel(int index, int count, int step) {
    if (count <= 1) return index == 0;
    if (index == 0 || index == count - 1) return true;
    if (index % step != 0) return false;
    // Avoid colliding with the final label at (count - 1).
    return (count - 1 - index) >= step;
  }

  @override
  Widget build(BuildContext context) {
    final legend = Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _gridColor)),
      ),
      child: Wrap(
        spacing: 20,
        runSpacing: 8,
        children: [
          _legendItem('Revenue', _revenueColor),
          _legendItem('Profit', _profitColor),
        ],
      ),
    );

    if (widget.trendPoints.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Revenue & Profit Trend',
              style: AppTypography.h4.copyWith(
                color: _titleColor,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              width: double.infinity,
              child: Center(
                child: Text(
                  'No trend data available for this range',
                  style: AppTypography.caption.copyWith(
                    color: _axisTextColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            legend,
          ],
        ),
      );
    }

    final scale = _computeYScale(widget.trendPoints);
    final yLabelStyle = AppTypography.caption.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: _axisTextColor,
    );
    final dateLabelStyle = AppTypography.caption.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: _axisTextColor,
    );
    final tickCount = ((scale.maxY - scale.minY) / scale.interval).round();
    final leftReservedSize =
        List.generate(tickCount + 1, (index) {
          final tick = scale.minY + index * scale.interval;
          return _labelWidth(context, _formatAxisValue(tick), yLabelStyle);
        }).reduce(math.max).ceilToDouble() +
        8;
    const rightReservedSize = 10.0;
    final scaledLabelSize = MediaQuery.textScalerOf(context).scale(11);
    final topReservedSize = math.max(12.0, scaledLabelSize * 0.8);
    final bottomReservedSize = math.max(28.0, scaledLabelSize * 1.4 + 8);

    final pointCount = widget.trendPoints.length;
    final dateLabelWidth = widget.trendPoints
        .map((point) => _labelWidth(context, point.label, dateLabelStyle))
        .reduce(math.max);

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final chartHeight = (constraints.maxWidth * 0.56).clamp(210.0, 290.0);
          final plotWidth = math.max(
            1.0,
            constraints.maxWidth - leftReservedSize - rightReservedSize,
          );
          final inset = math.min(dateLabelWidth / 2 + 4, plotWidth / 4);
          final xPadding = pointCount == 1
              ? 0.5
              : (pointCount - 1) * inset / (plotWidth - 2 * inset);
          final pointSpacing =
              (plotWidth - 2 * inset) / math.max(1, pointCount - 1);
          final xStep = math.max(
            1,
            ((dateLabelWidth + 12) / pointSpacing).ceil(),
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Revenue & Profit Trend',
                style: AppTypography.h4.copyWith(
                  color: _titleColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),

              // Area Chart matching React Recharts AreaChart
              ClipRect(
                child: SizedBox(
                  height: chartHeight,
                  width: double.infinity,
                  child: LineChart(
                    LineChartData(
                      minX: -xPadding,
                      maxX: pointCount - 1 + xPadding,
                      baselineX: 0,
                      minY: scale.minY,
                      maxY: scale.maxY,
                      clipData: const FlClipData.all(),
                      extraLinesData: scale.minY < 0
                          ? ExtraLinesData(
                              horizontalLines: [
                                HorizontalLine(
                                  y: 0,
                                  color: _gridColor,
                                  strokeWidth: 1,
                                ),
                              ],
                            )
                          : const ExtraLinesData(),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: scale.interval,
                        getDrawingHorizontalLine: (value) => const FlLine(
                          color: _gridColor,
                          strokeWidth: 1,
                          dashArray: [3, 3],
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
                                  style: yLabelStyle,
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
                            minIncluded: false,
                            maxIncluded: false,
                            getTitlesWidget: (value, meta) {
                              if ((value - value.roundToDouble()).abs() >
                                  0.01) {
                                return const SizedBox.shrink();
                              }
                              final index = value.round();
                              if (index < 0 || index >= pointCount) {
                                return const SizedBox.shrink();
                              }
                              if (!_shouldShowBottomLabel(
                                index,
                                pointCount,
                                xStep,
                              )) {
                                return const SizedBox.shrink();
                              }
                              return SideTitleWidget(
                                meta: meta,
                                space: 8,
                                child: Text(
                                  widget.trendPoints[index].label,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: dateLabelStyle,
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
                          tooltipPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          getTooltipColor: (_) => Colors.white,
                          tooltipBorder: const BorderSide(color: _gridColor),
                          tooltipBorderRadius: BorderRadius.circular(8),
                          getTooltipItems: (touchedSpots) {
                            return touchedSpots.asMap().entries.map((entry) {
                              final spot = entry.value;
                              final isRevenue = spot.barIndex == 0;
                              final idx = spot.x.round();
                              final dateLabel =
                                  (entry.key == 0 &&
                                      idx >= 0 &&
                                      idx < widget.trendPoints.length)
                                  ? '${widget.trendPoints[idx].label}\n'
                                  : '';
                              final label = isRevenue ? 'Revenue' : 'Profit';
                              final dotColor = isRevenue
                                  ? _revenueColor
                                  : _profitColor;
                              return LineTooltipItem(
                                dateLabel,
                                const TextStyle(
                                  color: _titleColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                  height: 1.5,
                                ),
                                children: [
                                  TextSpan(
                                    text: '● ',
                                    style: TextStyle(
                                      color: dotColor,
                                      fontSize: 10,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '$label  ',
                                    style: const TextStyle(
                                      color: _axisTextColor,
                                      fontWeight: FontWeight.w500,
                                      fontSize: 11,
                                    ),
                                  ),
                                  TextSpan(
                                    text: CurrencyFormatter.format(spot.y),
                                    style: const TextStyle(
                                      color: _titleColor,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              );
                            }).toList();
                          },
                        ),
                      ),
                      lineBarsData: [
                        // Revenue Area (#286038)
                        LineChartBarData(
                          spots: widget.trendPoints.asMap().entries.map((
                            entry,
                          ) {
                            return FlSpot(
                              entry.key.toDouble(),
                              entry.value.revenue,
                            );
                          }).toList(),
                          isCurved: pointCount > 2,
                          curveSmoothness: 0.3,
                          preventCurveOverShooting: true,
                          color: _revenueColor,
                          barWidth: 2.0,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: pointCount <= 8,
                            getDotPainter: (spot, percent, barData, index) =>
                                FlDotCirclePainter(
                                  radius: 3,
                                  color: _revenueColor,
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
                                _revenueColor.withValues(alpha: 0.16),
                                _revenueColor.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                        // Profit Area (#0D9F6E)
                        LineChartBarData(
                          spots: widget.trendPoints.asMap().entries.map((
                            entry,
                          ) {
                            return FlSpot(
                              entry.key.toDouble(),
                              entry.value.profit,
                            );
                          }).toList(),
                          isCurved: pointCount > 2,
                          curveSmoothness: 0.3,
                          preventCurveOverShooting: true,
                          color: _profitColor,
                          barWidth: 2.0,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: pointCount <= 8,
                            getDotPainter: (spot, percent, barData, index) =>
                                FlDotCirclePainter(
                                  radius: 3,
                                  color: _profitColor,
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
                                _profitColor.withValues(alpha: 0.18),
                                _profitColor.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              legend,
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
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: AppTypography.caption.copyWith(
            color: _titleColor,
            fontWeight: FontWeight.w500,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
