import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

class PaymentMethodsChartCard extends StatefulWidget {
  final List<PaymentMethodItem> paymentMethods;

  const PaymentMethodsChartCard({
    super.key,
    required this.paymentMethods,
  });

  @override
  State<PaymentMethodsChartCard> createState() => _PaymentMethodsChartCardState();
}

class _PaymentMethodsChartCardState extends State<PaymentMethodsChartCard> {
  int touchedIndex = -1;

  Color _getMethodColor(String method) {
    switch (method.toLowerCase()) {
      case 'upi':
        return const Color(0xFF6366F1); // Indigo / UPI purple
      case 'cash':
        return AppColors.primary; // Forest Green
      case 'card':
        return AppColors.accentTeal; // Teal / Blue
      case 'on credit':
      case 'credit':
        return AppColors.accentGold; // Amber / Gold
      default:
        return AppColors.info;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.paymentMethods.isEmpty) {
      return const SizedBox.shrink();
    }

    final totalAmount = widget.paymentMethods
        .map((p) => p.amount)
        .fold(0.0, (sum, val) => sum + val);

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Payment Methods',
                  style: AppTypography.h4,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Total: ${CurrencyFormatter.formatShort(totalAmount)}',
                style: AppTypography.monoBold.copyWith(
                  color: AppColors.primary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Donut Chart & Legend (stacked on compact screens < 320 inner width)
          LayoutBuilder(
            builder: (context, constraints) {
              final donut = SizedBox(
                width: 124,
                height: 124,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        pieTouchData: PieTouchData(
                          touchCallback: (FlTouchEvent event, pieTouchResponse) {
                            setState(() {
                              if (!event.isInterestedForInteractions ||
                                  pieTouchResponse == null ||
                                  pieTouchResponse.touchedSection == null) {
                                touchedIndex = -1;
                                return;
                              }
                              touchedIndex = pieTouchResponse
                                  .touchedSection!.touchedSectionIndex;
                            });
                          },
                        ),
                        borderData: FlBorderData(show: false),
                        sectionsSpace: 3,
                        centerSpaceRadius: 34,
                        sections: widget.paymentMethods.asMap().entries.map((entry) {
                          final i = entry.key;
                          final item = entry.value;
                          final isTouched = i == touchedIndex;
                          final radius = isTouched ? 22.0 : 17.0;
                          final color = _getMethodColor(item.method);

                          return PieChartSectionData(
                            color: color,
                            value: item.amount,
                            title: '',
                            radius: radius,
                          );
                        }).toList(),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.account_balance_wallet_rounded,
                          size: 16,
                          color: AppColors.textTertiary,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${widget.paymentMethods.length} Types',
                          style: AppTypography.caption.copyWith(
                            fontSize: 10,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );

              final legend = Column(
                children: widget.paymentMethods.map((item) {
                  final color = _getMethodColor(item.method);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.method,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.captionBold.copyWith(
                              color: AppColors.textPrimary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              CurrencyFormatter.formatShort(item.amount),
                              style: AppTypography.monoBold.copyWith(fontSize: 12),
                            ),
                            Text(
                              '${item.percentage.toStringAsFixed(0)}% (${item.count} orders)',
                              style: AppTypography.caption.copyWith(
                                fontSize: 10,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );

              if (constraints.maxWidth < 310) {
                return Column(
                  children: [
                    Center(child: donut),
                    const SizedBox(height: AppSpacing.md),
                    legend,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  donut,
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: legend),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
