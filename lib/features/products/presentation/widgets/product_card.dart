import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/notifications/toast_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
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

  /// Formats selling/buy price matching React `ProductInfos.tsx`:
  /// - variant/batch products compute min–max range
  /// - tracked products with price == 0 show "Set on purchase"
  static String _formatPriceRange(
    List<double> values, {
    required double fallback,
    required bool showSetOnPurchase,
  }) {
    final valid = values.where((v) => v.isFinite && v > 0).toList();
    if (valid.isEmpty) {
      if (fallback > 0) return CurrencyFormatter.format(fallback);
      return showSetOnPurchase ? 'Set on purchase' : CurrencyFormatter.format(0);
    }
    valid.sort();
    final minVal = valid.first;
    final maxVal = valid.last;
    if ((maxVal - minVal).abs() < 0.01) {
      return CurrencyFormatter.format(minVal);
    }
    return '${CurrencyFormatter.format(minVal)} – ${CurrencyFormatter.format(maxVal)}';
  }

  String _resolveSellPriceLabel() {
    if (product.hasVariants && product.variants.isNotEmpty) {
      final active = product.variants.where((v) => v.isActive).toList();
      final source = active.isNotEmpty ? active : product.variants;
      return _formatPriceRange(
        source.map((v) => v.sellingPrice).toList(),
        fallback: product.sellingPrice,
        showSetOnPurchase: product.trackStock,
      );
    }
    if (product.sellingPrice <= 0 && product.trackStock) {
      return 'Set on purchase';
    }
    return CurrencyFormatter.format(product.sellingPrice);
  }

  String _resolveBuyPriceLabel() {
    if (product.hasVariants && product.variants.isNotEmpty) {
      final active = product.variants.where((v) => v.isActive).toList();
      final source = active.isNotEmpty ? active : product.variants;
      return _formatPriceRange(
        source.map((v) => v.costPrice).toList(),
        fallback: product.costPrice,
        showSetOnPurchase: product.trackStock,
      );
    }
    if (product.batchTracking && product.batches.isNotEmpty) {
      return _formatPriceRange(
        product.batches.map((b) => b.costPrice).toList(),
        fallback: product.costPrice,
        showSetOnPurchase: product.trackStock,
      );
    }
    if (product.costPrice <= 0 && product.trackStock) {
      return 'Set on purchase';
    }
    return CurrencyFormatter.format(product.costPrice);
  }

  bool get _hasAnySellPrice {
    if (product.sellingPrice > 0) return true;
    if (product.hasVariants) {
      return product.variants.any((v) => v.sellingPrice > 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final sellLabel = _resolveSellPriceLabel();
    final buyLabel = _resolveBuyPriceLabel();
    final isSetOnPurchase = sellLabel == 'Set on purchase';
    final hasDiscount =
        (product.discountType == 'price' && product.discountAmount > 0) ||
        (product.discountType != 'price' && product.discountPercent > 0);
    final imageUrl = product.imageUrls.isNotEmpty
        ? product.imageUrls.first.trim()
        : '';

    return AppCard(
      onTap: selectionMode ? (onToggleSelect ?? onTap) : onTap,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Category, SKU (+ copy), Stock Status, and Menu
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
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusSm,
                          ),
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
                    InkWell(
                      onTap: product.sku.trim().isEmpty
                          ? null
                          : () {
                              Clipboard.setData(
                                ClipboardData(text: product.sku.trim()),
                              );
                              ToastService.info(
                                'SKU copied: ${product.sku.trim()}',
                              );
                            },
                      borderRadius: BorderRadius.circular(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              'SKU: ${product.sku}',
                              style: AppTypography.caption.copyWith(
                                fontFamily: AppTypography.fontMono,
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (product.sku.trim().isNotEmpty) ...[
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.copy_rounded,
                              size: 11,
                              color: AppColors.textMuted,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _buildStockBadge(),
              if (onEdit != null || onDelete != null)
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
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
                            Icon(
                              Icons.delete_outline,
                              size: 16,
                              color: AppColors.error,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Delete',
                              style: TextStyle(color: AppColors.error),
                            ),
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
              // Thumbnail Box (loads real image with fallback icon)
              ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: imageUrl.isNotEmpty
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _fallbackIcon(),
                        )
                      : _fallbackIcon(),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),

              // Title, Brand & Barcode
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
                        if (product.brand.isNotEmpty)
                          Text(
                            product.brand,
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        if (product.brand.isNotEmpty &&
                            product.barcode.isNotEmpty) ...[
                          const SizedBox(width: AppSpacing.xs),
                          const Text(
                            '•',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                        ],
                        if (product.barcode.isNotEmpty)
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
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),

          // Attribute & Tracking Pills Row
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: 4,
            children: [
              if (product.gstRate > 0)
                AttributeBadge.gst(
                  label: 'GST ${product.gstRate.toStringAsFixed(0)}%',
                ),
              if (hasDiscount)
                StatusBadge(
                  label: product.discountType == 'price'
                      ? '₹${product.discountAmount.toStringAsFixed(0)} off'
                      : '${product.discountPercent.toStringAsFixed(0)}% off',
                  style: PurchaseStatusColors.completed,
                  compact: true,
                  showDot: false,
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
                  label: 'Serial (${product.serials.length})',
                ),
              if (product.visibleOnline)
                const StatusBadge(
                  label: 'Online',
                  style: PurchaseStatusColors.completed,
                  compact: true,
                  showDot: false,
                ),
              if (product.location != null && product.location!.isNotEmpty)
                AttributeBadge.brand(label: product.location!),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.xs),

          // Footer: Sell & Buy Prices, Stock (incl. Unlimited / Limited), Margin
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        Text(
                          sellLabel,
                          style: isSetOnPurchase
                              ? AppTypography.caption.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                  fontStyle: FontStyle.italic,
                                )
                              : AppTypography.titleSmall.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryDark,
                                ),
                        ),
                        if (!isSetOnPurchase)
                          Text(
                            'incl. GST',
                            style: AppTypography.caption.copyWith(
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        if (!product.hasVariants &&
                            product.mrp != null &&
                            product.mrp! > product.sellingPrice &&
                            product.sellingPrice > 0)
                          Text(
                            CurrencyFormatter.format(product.mrp!),
                            style: AppTypography.caption.copyWith(
                              fontSize: 11,
                              decoration: TextDecoration.lineThrough,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Buy: $buyLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (product.isUnlimitedNonTracked)
                    Text(
                      'Unlimited',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.info,
                      ),
                    )
                  else
                    Text(
                      '${product.effectiveStock % 1 == 0 ? product.effectiveStock.toInt() : product.effectiveStock.toStringAsFixed(2)} ${product.unitName}'
                      '${product.isLimitedNonTracked ? ' (Ltd)' : ''}',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: product.isOutOfStock
                            ? StockStatusColors.outOfStock.effectiveTableText
                            : product.isLowStock
                            ? StockStatusColors.lowStock.effectiveTableText
                            : AppColors.textPrimary,
                      ),
                    ),
                  if (_hasAnySellPrice && product.costPrice > 0) ...[
                    const SizedBox(height: 2),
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
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fallbackIcon() {
    return Center(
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
    );
  }

  Widget _buildStockBadge() {
    if (product.isUnlimitedNonTracked) {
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
