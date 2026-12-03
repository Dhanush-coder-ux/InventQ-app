import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

class InventoryOverviewCard extends StatelessWidget {
  final InventoryOverview inventory;

  const InventoryOverviewCard({
    super.key,
    required this.inventory,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with navigation action
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.primarySubtle,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: const Icon(
                        Icons.inventory_2_outlined,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        'Inventory Health',
                        style: AppTypography.h4,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              InkWell(
                onTap: () => context.push('/inventory'),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    children: [
                      Text(
                        'View Stock',
                        style: AppTypography.captionBold.copyWith(color: AppColors.primary),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: AppColors.primary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Metrics 3-column row
          Row(
            children: [
              Expanded(
                child: _stockMetric(
                  label: 'PRODUCTS',
                  value: inventory.totalProducts.toString(),
                  icon: Icons.all_inbox_rounded,
                ),
              ),
              Container(width: 1, height: 36, color: AppColors.borderLight),
              Expanded(
                child: _stockMetric(
                  label: 'SKUS',
                  value: inventory.activeSkus.toString(),
                  icon: Icons.qr_code_2_rounded,
                ),
              ),
              Container(width: 1, height: 36, color: AppColors.borderLight),
              Expanded(
                child: _stockMetric(
                  label: 'UNITS',
                  value: inventory.totalStockUnits >= 1000
                      ? '${(inventory.totalStockUnits / 1000).toStringAsFixed(1)}K'
                      : inventory.totalStockUnits.toString(),
                  icon: Icons.layers_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Alert Pills
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => context.push('/inventory'),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: StockStatusColors.lowStock.background,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      border: Border.all(color: StockStatusColors.lowStock.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: StockStatusColors.lowStock.dot,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${inventory.lowStockCount} Low Stock',
                                style: AppTypography.captionBold.copyWith(
                                  color: StockStatusColors.lowStock.text,
                                ),
                              ),
                              Text(
                                'Needs reorder',
                                style: AppTypography.caption.copyWith(
                                  color: StockStatusColors.lowStock.effectiveTableText,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: StockStatusColors.lowStock.effectiveTableText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: InkWell(
                  onTap: () => context.push('/inventory'),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: StockStatusColors.outOfStock.background,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      border: Border.all(color: StockStatusColors.outOfStock.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: StockStatusColors.outOfStock.dot,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${inventory.outOfStockCount} Out of Stock',
                                style: AppTypography.captionBold.copyWith(
                                  color: StockStatusColors.outOfStock.text,
                                ),
                              ),
                              Text(
                                'Zero availability',
                                style: AppTypography.caption.copyWith(
                                  color: StockStatusColors.outOfStock.effectiveTableText,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: StockStatusColors.outOfStock.effectiveTableText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stockMetric({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: AppColors.textTertiary),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                label,
                style: AppTypography.caption.copyWith(fontSize: 10, color: AppColors.textTertiary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(value, style: AppTypography.monoBold.copyWith(fontSize: 15)),
      ],
    );
  }
}
