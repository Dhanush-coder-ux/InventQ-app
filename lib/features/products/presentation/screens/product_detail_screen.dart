
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../data/models/product_model.dart';
import '../controllers/product_controller.dart';
import '../widgets/pricing_calculator_card.dart';

class ProductDetailScreen extends ConsumerWidget {
  final String productId;
  final int initialTab;

  const ProductDetailScreen({
    super.key,
    required this.productId,
    this.initialTab = 0,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productAsync = ref.watch(productDetailProvider(productId));

    return productAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Product Details')),
        body: const Center(child: AppLoadingIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Product Details')),
        body: Center(child: Text('Error: $err')),
      ),
      data: (product) {
        if (product == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Product Details')),
            body: const Center(child: Text('Product not found')),
          );
        }

        return DefaultTabController(
          key: ValueKey('tab_${product.id}_$initialTab'),
          length: 4,
          initialIndex: initialTab,
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Text(
                product.name,
                style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit Product',
                  onPressed: () => context.push('/products/${product.id}/edit'),
                ),
              ],
              bottom: const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: 'General & Pricing'),
                  Tab(text: 'Variants & Batches'),
                  Tab(text: 'Stock Movements'),
                  Tab(text: 'Purchases & Landed Cost'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _buildGeneralTab(context, product),
                _buildVariantsBatchesTab(context, product),
                _buildMovementsTab(context, product),
                _buildPurchasesTab(context, product),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGeneralTab(BuildContext context, ProductModel p) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        // Summary Header Card
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Center(
                      child: Icon(
                        p.hasVariants
                            ? Icons.style_outlined
                            : p.batchTracking
                                ? Icons.inventory_2_outlined
                                : p.serialTracking
                                    ? Icons.qr_code_scanner
                                    : Icons.shopping_bag_outlined,
                        color: AppColors.primaryDark,
                        size: 32,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: AppTypography.titleMedium.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${p.brand} • ${p.categoryName}',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'SKU: ${p.sku}',
                              style: AppTypography.caption.copyWith(
                                fontFamily: AppTypography.fontMono,
                                fontSize: 11,
                              ),
                            ),
                            if (p.barcode.isNotEmpty)
                              Text(
                                '• Barcode: ${p.barcode}',
                                style: AppTypography.caption.copyWith(
                                  fontFamily: AppTypography.fontMono,
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              const Divider(),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Text('Stock: ', style: TextStyle(fontSize: 12)),
                      Text(
                        '${p.effectiveStock.toInt()} ${p.unitName}',
                        style: AppTypography.captionBold.copyWith(
                          color: p.isOutOfStock
                              ? AppColors.error
                              : p.isLowStock
                                  ? AppColors.warning
                                  : AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  if (p.visibleOnline)
                    const AppBadge(label: 'Online Store Active', variant: BadgeVariant.success)
                  else
                    const AppBadge(label: 'In-Store Only', variant: BadgeVariant.neutral),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),

        // Pricing Engine Breakdown Card
        PricingCalculatorCard(
          sellingPrice: p.sellingPrice,
          mrp: p.mrp,
          costPrice: p.costPrice,
          gstRate: p.gstRate,
          costGstInclusive: p.buyPriceTaxInclusive,
          discountPercent: p.discountPercent,
          offerValidUntil: p.offerValidUntil,
        ),
        const SizedBox(height: AppSpacing.sm),

        // Inventory Limits & Details
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Inventory & Storage Location',
                style: AppTypography.titleSmall.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _buildDetailRow('Tracking Status:', p.trackStock ? 'Stocked Item' : 'Service / Made-to-order'),
              _buildDetailRow('Opening Stock:', '${p.openingStock.toInt()} ${p.unitName}'),
              _buildDetailRow('Current Stock:', '${p.currentStock.toInt()} ${p.unitName}'),
              _buildDetailRow('Reorder Point (Threshold):', '${p.reorderPoint.toInt()} ${p.unitName}'),
              _buildDetailRow(
                'Maximum Stock Limit:',
                p.maxStock != null ? '${p.maxStock!.toInt()} ${p.unitName}' : 'Not configured',
              ),
              _buildDetailRow('Shelf / Bin Location:', p.location ?? 'Unassigned'),
              _buildDetailRow('HSN / SAC Code:', p.hsnCode ?? 'None'),
              if (p.description != null && p.description!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                const Divider(),
                const SizedBox(height: AppSpacing.xs),
                Text('Description:', style: AppTypography.captionBold),
                const SizedBox(height: 2),
                Text(p.description!, style: AppTypography.caption),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVariantsBatchesTab(BuildContext context, ProductModel p) {
    if (p.hasVariants) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(
            'Variant Combinations (${p.variants.length})',
            style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Each combination maintains independent stock, SKU, barcode, and pricing.',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          ...p.variants.map((v) {
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: AppCard(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(v.displayName, style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold)),
                        AppBadge(
                          label: v.stock > 0 ? '${v.stock.toInt()} in stock' : 'Out of stock',
                          variant: v.stock > 0 ? BadgeVariant.success : BadgeVariant.error,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SKU: ${v.sku} ${v.barcode != null ? '• Barcode: ${v.barcode}' : ''}',
                      style: AppTypography.caption.copyWith(fontFamily: AppTypography.fontMono, fontSize: 11),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Sell: ₹${v.sellingPrice.toStringAsFixed(2)}',
                          style: AppTypography.captionBold.copyWith(color: AppColors.primary),
                        ),
                        Text(
                          'Cost: ₹${v.costPrice.toStringAsFixed(2)}',
                          style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                        ),
                        if (v.mrp != null)
                          Text(
                            'MRP: ₹${v.mrp!.toStringAsFixed(0)}',
                            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      );
    }

    if (p.batchTracking) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(
            'Inventory Batches (${p.batches.length})',
            style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Sorted in FIFO order. Batches near expiry trigger early sell-down alerts.',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          ...p.batches.map((b) {
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: AppCard(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 28,
                      color: b.isExpired
                          ? AppColors.error
                          : b.isNearExpiry
                              ? AppColors.warning
                              : AppColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  b.batchNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              if (b.isExpired)
                                const AppBadge(label: 'EXPIRED', variant: BadgeVariant.error)
                              else if (b.isNearExpiry)
                                AppBadge(label: 'Exp in ${b.daysUntilExpiry}d', variant: BadgeVariant.warning)
                              else
                                const AppBadge(label: 'Active', variant: BadgeVariant.success),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Mfg: ${DateFormat('dd MMM yyyy').format(b.mfgDate)} | Exp: ${DateFormat('dd MMM yyyy').format(b.expDate)}',
                            style: AppTypography.caption.copyWith(fontSize: 11),
                          ),
                          Text(
                            'Stock: ${b.currentQty.toInt()} units • Cost: ₹${b.costPrice.toStringAsFixed(0)}',
                            style: AppTypography.captionBold.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      );
    }

    if (p.serialTracking) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(
            'Registered Serials / IMEIs (${p.serials.length})',
            style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Individual unit tracking for high-value appliances & electronics.',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: p.serials.map((s) {
              final isAvail = s.status == SerialStatus.available;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isAvail ? AppColors.surface : AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(color: isAvail ? AppColors.primary : AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isAvail ? Icons.check_circle_outline : Icons.shopping_bag_outlined,
                      size: 14,
                      color: isAvail ? AppColors.primary : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      s.serialNumber,
                      style: AppTypography.captionBold.copyWith(
                        fontFamily: AppTypography.fontMono,
                        color: isAvail ? AppColors.textPrimary : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    AppBadge(
                      label: s.status.name.toUpperCase(),
                      variant: isAvail ? BadgeVariant.success : BadgeVariant.neutral,
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.all_inclusive, size: 48, color: AppColors.textSecondary),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Standard Inventory Item',
              style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'This product does not use sub-variants, batch expiry or IMEI tracking.',
              style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMovementsTab(BuildContext context, ProductModel p) {
    if (p.stockMovements.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.history, size: 48, color: AppColors.textSecondary),
            const SizedBox(height: AppSpacing.sm),
            Text('No stock movements recorded yet', style: AppTypography.titleSmall),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: p.stockMovements.length,
      separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, index) {
        final m = p.stockMovements[index];
        final isIn = m.quantity > 0;

        return AppCard(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isIn ? AppColors.successLight : AppColors.errorLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isIn ? Icons.arrow_downward : Icons.arrow_upward,
                  size: 18,
                  color: isIn ? AppColors.success : AppColors.error,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            m.type.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.captionBold.copyWith(
                              color: isIn ? AppColors.success : AppColors.error,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${isIn ? '+' : ''}${m.quantity.toInt()} ${p.unitName}',
                          style: AppTypography.bodySmall.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isIn ? AppColors.success : AppColors.error,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ref: ${m.referenceNo}',
                      style: AppTypography.caption.copyWith(
                        fontFamily: AppTypography.fontMono,
                        fontSize: 11,
                      ),
                    ),
                    if (m.note != null)
                      Text(
                        m.note!,
                        style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                      ),
                    Text(
                      DateFormat('dd MMM yyyy, hh:mm a').format(m.timestamp),
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPurchasesTab(BuildContext context, ProductModel p) {
    if (p.purchaseHistory.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.receipt_long_outlined, size: 48, color: AppColors.textSecondary),
            const SizedBox(height: AppSpacing.sm),
            Text('No purchase receipts found', style: AppTypography.titleSmall),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: p.purchaseHistory.length,
      separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, index) {
        final ph = p.purchaseHistory[index];

        return AppCard(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      ph.poNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    DateFormat('dd MMM yyyy').format(ph.date),
                    style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text('Supplier: ${ph.vendorName}', style: AppTypography.caption),
              const SizedBox(height: AppSpacing.xs),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: _buildCostCol('Purchase Price', '₹${ph.unitPrice.toStringAsFixed(2)}')),
                  Expanded(child: _buildCostCol('Allocated Freight', '+₹${ph.allocatedCharges.toStringAsFixed(2)}')),
                  Expanded(
                    child: _buildCostCol(
                      'True Landed Cost',
                      '₹${ph.landedCost.toStringAsFixed(2)}',
                      isHighlight: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCostCol(String title, String val, {bool isHighlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.caption.copyWith(fontSize: 10, color: AppColors.textSecondary),
        ),
        Text(
          val,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.captionBold.copyWith(
            color: isHighlight ? AppColors.primary : AppColors.textPrimary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.captionBold,
            ),
          ),
        ],
      ),
    );
  }
}
