import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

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
  int? touchedIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.trendPoints.isEmpty) {
      return const SizedBox.shrink();
    }

    final maxRevenue = widget.trendPoints
        .map((p) => p.revenue)
        .reduce((a, b) => a > b ? a : b);
    final maxY = maxRevenue > 0 ? maxRevenue * 1.25 : 1000.0;

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Title & Legend
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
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
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              // Legend
              Row(
                children: [
                  _legendItem('Revenue', AppColors.primary),
                  const SizedBox(width: AppSpacing.sm),
                  _legendItem('Profit', AppColors.accentGold),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Line Chart
          SizedBox(
            height: 190,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: AppColors.borderLight,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 42,
                      interval: maxY / 4,
                      getTitlesWidget: (value, meta) {
                        if (value == 0) return const SizedBox.shrink();
                        return Text(
                          CurrencyFormatter.formatShort(value),
                          style: AppTypography.caption.copyWith(
                            fontSize: 9,
                            color: AppColors.textTertiary,
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= widget.trendPoints.length) {
                          return const SizedBox.shrink();
                        }
                        // Skip some labels on tight screens if many points
                        if (widget.trendPoints.length > 7 && index % 2 != 0) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            widget.trendPoints[index].label,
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
                    getTooltipColor: (_) => AppColors.surface,
                    tooltipBorder: const BorderSide(color: AppColors.borderLight),
                    tooltipBorderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final isRevenue = spot.barIndex == 0;
                        final label = isRevenue ? 'Rev' : 'Profit';
                        return LineTooltipItem(
                          '$label: ${CurrencyFormatter.format(spot.y)}',
                          AppTypography.captionBold.copyWith(
                            color: isRevenue ? AppColors.primary : AppColors.accentGold,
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
                    isCurved: true,
                    curveSmoothness: 0.35,
                    color: AppColors.primary,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: widget.trendPoints.length <= 8,
                      getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                        radius: 3,
                        color: AppColors.primary,
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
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
                    isCurved: true,
                    curveSmoothness: 0.35,
                    color: AppColors.accentGold,
                    barWidth: 2,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(show: false),
                  ),
                ],
              ),
            ),
          ),
        ],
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
          style: AppTypography.captionBold.copyWith(color: AppColors.textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}
