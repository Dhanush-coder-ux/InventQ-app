import 'package:flutter/material.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/core/theme/app_colors.dart';

class VariantStockRow extends StatelessWidget {
  final ProductVariantModel variant;

  const VariantStockRow({super.key, required this.variant});

  @override
  Widget build(BuildContext context) {
    final isOutOfStock = variant.stock <= 0;
    final isLowStock = !isOutOfStock && variant.stock <= variant.reorderPoint;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  variant.displayName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'SKU: ${variant.sku}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontFamily: 'JetBrainsMono',
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${variant.sellingPrice.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (variant.mrp != null && variant.mrp! > 0)
                Text(
                  'MRP ₹${variant.mrp!.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: isOutOfStock
                          ? AppColors.error
                          : isLowStock
                              ? AppColors.accentGold
                              : AppColors.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${variant.stock.toInt()} units',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isOutOfStock
                          ? AppColors.error
                          : isLowStock
                              ? AppColors.accentGold
                              : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
