import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/features/inventory/utils/stock_calculator.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/core/theme/app_colors.dart';

class BatchStockCard extends StatelessWidget {
  final ProductBatchModel batch;

  const BatchStockCard({super.key, required this.batch});

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd MMM yyyy');
    final expiryStatus = StockCalculator.getExpiryStatus(batch.expDate, batch.currentQty);
    final days = StockCalculator.calculateDaysToExpiry(batch.expDate);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.tag_rounded, size: 14, color: AppColors.primary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        batch.batchNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: expiryStatus.backgroundColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: expiryStatus.color.withValues(alpha: 0.3)),
                ),
                child: Text(
                  expiryStatus.label(days),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: expiryStatus.color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'MFG: ${dateFormat.format(batch.mfgDate)}  ·  EXP: ${dateFormat.format(batch.expDate)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Stock: ${batch.currentQty.toInt()} units',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
