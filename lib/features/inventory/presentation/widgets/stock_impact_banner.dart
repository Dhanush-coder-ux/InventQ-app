import 'package:flutter/material.dart';
import 'package:mobile_app/core/theme/app_colors.dart';

class StockImpactBanner extends StatelessWidget {
  final double currentStock;
  final double changeQuantity;
  final bool isIncrement;

  const StockImpactBanner({
    super.key,
    required this.currentStock,
    required this.changeQuantity,
    required this.isIncrement,
  });

  @override
  Widget build(BuildContext context) {
    final netChange = isIncrement ? changeQuantity : -changeQuantity;
    final resultingStock = (currentStock + netChange).clamp(0, double.infinity);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isIncrement
            ? TransactionTypeColors.purchase.background
            : StockStatusColors.outOfStock.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isIncrement
              ? TransactionTypeColors.purchase.border
              : StockStatusColors.outOfStock.border,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'LIVE STOCK IMPACT PREVIEW',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  isIncrement ? 'Inbound (+)' : 'Outbound (−)',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: isIncrement
                        ? TransactionTypeColors.positiveQtyText
                        : TransactionTypeColors.negativeQtyText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _metricColumn('Opening Stock', currentStock.toInt().toString(), AppColors.textSecondary)),
              Icon(
                isIncrement ? Icons.add_circle_outline_rounded : Icons.remove_circle_outline_rounded,
                size: 20,
                color: isIncrement
                    ? TransactionTypeColors.positiveQtyText
                    : TransactionTypeColors.negativeQtyText,
              ),
              Expanded(
                child: _metricColumn(
                  'Adjustment',
                  '${isIncrement ? '+' : '−'}${changeQuantity.toInt()}',
                  isIncrement
                      ? TransactionTypeColors.positiveQtyText
                      : TransactionTypeColors.negativeQtyText,
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.textLight),
              Expanded(child: _metricColumn('Closing Stock', resultingStock.toInt().toString(), AppColors.primary)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricColumn(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}
