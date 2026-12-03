import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/product_model.dart';

class ProductCard extends StatelessWidget {
  final ProductModel product;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelect;

  const ProductCard({
    super.key,
    required this.product,
    required this.onTap,
    this.onEdit,
    this.onDelete,
    this.selectionMode = false,
    this.selected = false,
    this.onToggleSelect,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: selectionMode ? (onToggleSelect ?? onTap) : onTap,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Category, SKU, and Trailing Menu
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selectionMode) ...[
                Checkbox(
                  value: selected,
                  onChanged: (_) => onToggleSelect?.call(),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        child: Text(
                          product.categoryName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      'SKU: ${product.sku}',
                      style: AppTypography.caption.copyWith(
                        fontFamily: AppTypography.fontMono,
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _buildStockBadge(),
              if (onEdit != null || onDelete != null)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 18, color: AppColors.textSecondary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onSelected: (val) {
                    if (val == 'edit') onEdit?.call();
                    if (val == 'delete') onDelete?.call();
                  },
                  itemBuilder: (ctx) => [
                    if (onEdit != null)
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 16),
                            SizedBox(width: 8),
                            Text('Edit Product'),
                          ],
                        ),
                      ),
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, size: 16, color: AppColors.error),
                            SizedBox(width: 8),
                            Text('Delete', style: TextStyle(color: AppColors.error)),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),

          // Main Info: Thumbnail & Details
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail Box
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(color: AppColors.border),
                ),
                child: Center(
                  child: Icon(
                    product.hasVariants
                        ? Icons.style_outlined
                        : product.batchTracking
                            ? Icons.inventory_2_outlined
                            : product.serialTracking
                                ? Icons.qr_code_scanner
                                : Icons.shopping_bag_outlined,
                    color: AppColors.primary,
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),

              // Title & Brand
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: AppTypography.bodySmall.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          product.brand,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (product.barcode.isNotEmpty) ...[
                          const SizedBox(width: AppSpacing.xs),
                          const Text('•', style: TextStyle(color: AppColors.textSecondary)),
                          const SizedBox(width: AppSpacing.xs),
                          Flexible(
                            child: Text(
                              product.barcode,
                              style: AppTypography.caption.copyWith(
                                fontFamily: AppTypography.fontMono,
                                color: AppColors.textSecondary,
                                fontSize: 10,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),

          // Tracking Pills Row (Antaris v2 Attribute Labels & Stock tracking)
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: 4,
            children: [
              if (product.gstRate > 0)
                AttributeBadge.gst(
                  label: 'GST ${product.gstRate.toStringAsFixed(0)}%',
                ),
              if (product.hasVariants)
                AttributeBadge.variant(
                  label: 'Variant (${product.variants.length})',
                ),
              if (product.batchTracking)
                AttributeBadge.batch(
                  label: 'Batch (${product.batches.length})',
                ),
              if (product.serialTracking)
                AttributeBadge.serialTracked(
                  label: 'Serial tracked (${product.serials.length})',
                ),
              if (product.brand.isNotEmpty)
                AttributeBadge.brand(label: product.brand),
              if (product.location != null && product.location!.isNotEmpty)
                AttributeBadge.brand(label: product.location!),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.xs),

          // Footer: Prices, Stock, Margin
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Price
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  children: [
                    Text(
                      '₹${product.sellingPrice.toStringAsFixed(2)}',
                      style: AppTypography.titleSmall.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    Text(
                      'incl. GST',
                      style: AppTypography.caption.copyWith(
                        fontSize: 10,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (product.mrp != null && product.mrp! > product.sellingPrice)
                      Text(
                        '₹${product.mrp!.toStringAsFixed(0)}',
                        style: AppTypography.caption.copyWith(
                          fontSize: 11,
                          decoration: TextDecoration.lineThrough,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),

              // Stock & Margin
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (product.trackStock)
                    Text(
                      '${product.effectiveStock.toInt()} ${product.unitName}',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: product.isOutOfStock
                            ? StockStatusColors.outOfStock.effectiveTableText
                            : product.isLowStock
                                ? StockStatusColors.lowStock.effectiveTableText
                                : AppColors.textPrimary,
                      ),
                    ),
                  const SizedBox(width: AppSpacing.xs),
                  StatusBadge(
                    label: '${product.marginPercent.toStringAsFixed(0)}% mg',
                    style: product.marginPercent >= 20
                        ? PurchaseStatusColors.completed
                        : product.marginPercent >= 10
                            ? StockStatusColors.lowStock
                            : PurchaseStatusColors.draft,
                    compact: true,
                    showDot: false,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStockBadge() {
    if (!product.trackStock) {
      return const StockStatusBadge(
        state: SemanticStockState.notTracked,
        compact: true,
      );
    }
    if (product.isOutOfStock) {
      return const StockStatusBadge(
        state: SemanticStockState.outOfStock,
        compact: true,
      );
    }
    if (product.isLowStock) {
      return const StockStatusBadge(
        state: SemanticStockState.lowStock,
        compact: true,
      );
    }
    return const StockStatusBadge(
      state: SemanticStockState.inStock,
      compact: true,
    );
  }
}
