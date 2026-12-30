import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

class PaymentMethodsChartCard extends StatefulWidget {
  final List<PaymentMethodItem> paymentMethods;

  const PaymentMethodsChartCard({super.key, required this.paymentMethods});

  @override
  State<PaymentMethodsChartCard> createState() =>
      _PaymentMethodsChartCardState();
}

class _PaymentMethodsChartCardState extends State<PaymentMethodsChartCard> {
  static const Color _borderColor = Color(0xFFE5EAF0);
  static const Color _titleColor = Color(0xFF27364B);
  static const Color _mutedColor = Color(0xFF74839A);

  int touchedIndex = -1;

  Color _getMethodColor(String method) {
    switch (method.toLowerCase()) {
      case 'cash':
        return const Color(0xFF286038);
      case 'upi':
        return const Color(0xFF0D9F6E);
      case 'card':
        return const Color(0xFF27364B);
      case 'bank transfer':
      case 'bank':
        return const Color(0xFF88B878);
      case 'on credit':
      case 'credit':
        return const Color(0xFFD69A35);
      default:
        return const Color(0xFF286038);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalAmount = widget.paymentMethods
        .map((p) => p.amount)
        .fold(0.0, (sum, val) => sum + val);

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header matching React SectionCard
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _borderColor)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Sales by Payment',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.h4.copyWith(
                      color: _titleColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.paymentMethods.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    CurrencyFormatter.formatShort(totalAmount),
                    style: AppTypography.monoBold.copyWith(
                      color: const Color(0xFF286038),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),

          if (widget.paymentMethods.isEmpty)
            SizedBox(
              height: 160,
              width: double.infinity,
              child: Center(
                child: Text(
                  'No payment data for this period',
                  style: AppTypography.caption.copyWith(
                    color: _mutedColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  SizedBox(
                    height: 180,
                    child: Center(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 170,
                            height: 170,
                            child: PieChart(
                              PieChartData(
                                pieTouchData: PieTouchData(
                                  touchCallback:
                                      (FlTouchEvent event, pieTouchResponse) {
                                        setState(() {
                                          if (!event
                                                  .isInterestedForInteractions ||
                                              pieTouchResponse == null ||
                                              pieTouchResponse.touchedSection ==
                                                  null) {
                                            touchedIndex = -1;
                                            return;
                                          }
                                          touchedIndex = pieTouchResponse
                                              .touchedSection!
                                              .touchedSectionIndex;
                                        });
                                      },
                                ),
                                borderData: FlBorderData(show: false),
                                sectionsSpace: 3,
                                centerSpaceRadius: 52,
                                sections: widget.paymentMethods
                                    .asMap()
                                    .entries
                                    .map((entry) {
                                      final i = entry.key;
                                      final item = entry.value;
                                      final isTouched = i == touchedIndex;
                                      return PieChartSectionData(
                                        color: _getMethodColor(item.method),
                                        value: item.amount,
                                        title: '',
                                        radius: isTouched ? 25.0 : 20.0,
                                      );
                                    })
                                    .toList(),
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${widget.paymentMethods.length}',
                                style: AppTypography.monoBold.copyWith(
                                  color: _titleColor,
                                  fontSize: 18,
                                ),
                              ),
                              Text(
                                widget.paymentMethods.length == 1
                                    ? 'Method'
                                    : 'Methods',
                                style: AppTypography.caption.copyWith(
                                  color: _mutedColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.only(top: 12),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: _borderColor)),
                    ),
                    child: Column(
                      children: widget.paymentMethods.map((item) {
                        final color = _getMethodColor(item.method);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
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
                                  style: AppTypography.caption.copyWith(
                                    color: _titleColor,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Text(
                                '${CurrencyFormatter.format(item.amount)} ',
                                style: AppTypography.caption.copyWith(
                                  color: _titleColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                '(${item.count})',
                                style: AppTypography.caption.copyWith(
                                  color: _mutedColor,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
