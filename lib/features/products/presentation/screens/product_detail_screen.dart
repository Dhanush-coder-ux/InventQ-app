import 'package:mobile_app/core/notifications/toast_service.dart';

import 'dart:io';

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
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/models/product_model.dart';
import '../controllers/product_controller.dart';
import '../widgets/pricing_calculator_card.dart';

final _productCustomFieldsDefProvider =
    FutureProvider.autoDispose<List<CustomFieldDefinition>>((ref) async {
  try {
    return await ref
        .watch(settingsRepositoryProvider)
        .getCustomFields(CustomFieldScope.product);
  } catch (_) {
    return const [];
  }
});

class ProductDetailScreen extends ConsumerWidget {
  final String productId;
  final int initialTab;

  const ProductDetailScreen({
    super.key,
    required this.productId,
    this.initialTab = 0,
  });

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    ProductModel product,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Product?'),
        content: Text(
          'Permanently delete "${product.name}" (${product.sku})? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final ok = await ref
        .read(productActionControllerProvider.notifier)
        .deleteProduct(product.id);
    if (!context.mounted) return;
    if (ok) {
      ToastService.success('Product deleted successfully');
      context.pop();
    } else {
      final err = ref.read(productActionControllerProvider).errorMessage ??
          'Failed to delete product';
      ToastService.error(err);
    }
  }

  Future<void> _editCustomFieldValue(
    BuildContext context,
    WidgetRef ref,
    ProductModel product,
    CustomFieldDefinition def,
    String currentVal,
  ) async {
    var textValue = currentVal;
    var boolVal = currentVal.toLowerCase() == 'true';
    String dropdownVal = currentVal;
    try {
      final savedVal = await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: Text('Edit ${def.labelName}'),
            content: switch (def.type) {
              'boolean' => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(def.labelName),
                  value: boolVal,
                  onChanged: (v) => setModalState(() => boolVal = v),
                ),
              'select' when def.options.isNotEmpty =>
                DropdownButtonFormField<String>(
                  initialValue: def.options.contains(dropdownVal)
                      ? dropdownVal
                      : def.options.first,
                  items: def.options
                      .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => dropdownVal = v);
                  },
                ),
              _ => TextFormField(
                  initialValue: currentVal,
                  onChanged: (value) => textValue = value,
                  keyboardType: def.type == 'number'
                      ? const TextInputType.numberWithOptions(decimal: true)
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: def.labelName,
                    border: const OutlineInputBorder(),
                  ),
                ),
            },
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final out = switch (def.type) {
                    'boolean' => boolVal ? 'true' : 'false',
                    'select' when def.options.isNotEmpty =>
                      def.options.contains(dropdownVal)
                          ? dropdownVal
                          : def.options.first,
                    _ => textValue.trim(),
                  };
                  Navigator.of(ctx).pop(out);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
      if (savedVal == null || !context.mounted) return;
      await ref
          .read(productActionControllerProvider.notifier)
          .saveCustomFieldValues(product.id, {def.id: savedVal});
      if (context.mounted) {
        ToastService.success('Updated ${def.labelName}');
      }
    } catch (error) {
      if (context.mounted) {
        ToastService.error('Could not update ${def.labelName}: $error');
      }
    }
  }

  Widget _buildThumbnail(ProductModel p) {
    final cover = p.imageUrls.isNotEmpty ? p.imageUrls.first : null;
    if (cover != null && cover.isNotEmpty) {
      final isHttp = cover.startsWith('http://') || cover.startsWith('https://');
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: isHttp
            ? Image.network(
                cover,
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _fallbackThumbIcon(p),
              )
            : Image.file(
                File(cover),
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _fallbackThumbIcon(p),
              ),
      );
    }
    return _fallbackThumbIcon(p);
  }

  Widget _fallbackThumbIcon(ProductModel p) {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: AppColors.primaryLighter,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderLight),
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
          color: AppColors.primary,
          size: 32,
        ),
      ),
    );
  }

  Future<void> _showUpdateStockSheet(
    BuildContext context,
    WidgetRef ref,
    ProductModel product,
  ) async {
    final hasVariants = product.hasVariants && product.variants.isNotEmpty;
    final qtyCtrl = TextEditingController(
      text: product.currentStock % 1 == 0
          ? product.currentStock.toInt().toString()
          : product.currentStock.toString(),
    );
    final variantCtrls = <String, TextEditingController>{
      if (hasVariants)
        for (final v in product.variants)
          v.id: TextEditingController(
            text: v.stock % 1 == 0
                ? v.stock.toInt().toString()
                : v.stock.toString(),
          ),
    };
    var saving = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Update Stock'),
            content: SizedBox(
              width: 340,
              child: hasVariants
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final v in product.variants)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      v.displayName,
                                      style: AppTypography.bodySmall.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: 96,
                                    child: TextField(
                                      controller: variantCtrls[v.id],
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      textAlign: TextAlign.right,
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    )
                  : TextField(
                      controller: qtyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Available Stock (${product.unitName})',
                        hintText: 'Enter stock quantity',
                        border: const OutlineInputBorder(),
                      ),
                    ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                onPressed: saving
                    ? null
                    : () async {
                        setDialogState(() => saving = true);
                        final updated = hasVariants
                            ? product.copyWith(
                                variants: [
                                  for (final v in product.variants)
                                    v.copyWith(
                                      stock: (double.tryParse(
                                                variantCtrls[v.id]!.text.trim(),
                                              ) ??
                                              0.0)
                                          .clamp(0.0, double.infinity),
                                    ),
                                ],
                              )
                            : product.copyWith(
                                currentStock: (double.tryParse(
                                          qtyCtrl.text.trim(),
                                        ) ??
                                        0.0)
                                    .clamp(0.0, double.infinity),
                              );
                        final saved = await ref
                            .read(productActionControllerProvider.notifier)
                            .saveProduct(updated, isEdit: true);
                        if (!ctx.mounted) return;
                        if (saved != null) {
                          Navigator.of(ctx).pop();
                          ToastService.success('Stock updated successfully');
                        } else {
                          setDialogState(() => saving = false);
                          final err = ref
                                  .read(productActionControllerProvider)
                                  .errorMessage ??
                              'Failed to update stock';
                          ToastService.error(err);
                        }
                      },
                child: Text(saving ? 'Updating...' : 'Save Stock'),
              ),
            ],
          ),
        ),
      );
    } finally {
      qtyCtrl.dispose();
      for (final c in variantCtrls.values) {
        c.dispose();
      }
    }
  }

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

        final cfDefs =
            ref.watch(_productCustomFieldsDefProvider).valueOrNull ?? const [];
        final applicableDefs = cfDefs
            .where(
              (f) =>
                  f.categoryId == null ||
                  f.categoryId!.isEmpty ||
                  f.categoryId == product.categoryId,
            )
            .toList();

        return DefaultTabController(
          key: ValueKey('tab_${product.id}_$initialTab'),
          length: 5,
          initialIndex: initialTab.clamp(0, 4),
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Text(
                product.name,
                style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
              ),
              actions: [
                if (product.isLimitedNonTracked)
                  IconButton(
                    icon: const Icon(Icons.inventory_2_outlined),
                    tooltip: 'Update Stock',
                    onPressed: () =>
                        _showUpdateStockSheet(context, ref, product),
                  ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit Product',
                  onPressed: () => context.push('/products/${product.id}/edit'),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: AppColors.error),
                  tooltip: 'Delete Product',
                  onPressed: () => _confirmDelete(context, ref, product),
                ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  const Tab(text: 'General & Pricing'),
                  const Tab(text: 'Variants & Batches'),
                  const Tab(text: 'Stock Movements'),
                  const Tab(text: 'Purchases & Landed Cost'),
                  Tab(text: 'Images (${product.imageUrls.length})'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _buildGeneralTab(context, ref, product, applicableDefs),
                _buildVariantsBatchesTab(context, product),
                _buildMovementsTab(context, product),
                _buildPurchasesTab(context, product),
                _buildImagesTab(context, product),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatPriceRange(
    List<double> values, {
    required double fallback,
    required bool showSetOnPurchase,
  }) {
    final valid = values.where((v) => v.isFinite && v > 0).toList();
    if (valid.isEmpty) {
      if (fallback > 0) return '₹${fallback.toStringAsFixed(2)}';
      return showSetOnPurchase ? 'Set on purchase' : '₹0.00';
    }
    valid.sort();
    final minVal = valid.first;
    final maxVal = valid.last;
    if ((maxVal - minVal).abs() < 0.01) {
      return '₹${minVal.toStringAsFixed(2)}';
    }
    return '₹${minVal.toStringAsFixed(2)} – ₹${maxVal.toStringAsFixed(2)}';
  }

  Widget _buildGeneralTab(
    BuildContext context,
    WidgetRef ref,
    ProductModel p,
    List<CustomFieldDefinition> cfDefs,
  ) {
    final stockColor = p.isUnlimitedNonTracked
        ? AppColors.info
        : p.isOutOfStock
        ? AppColors.error
        : p.isLowStock
            ? AppColors.warning
            : AppColors.primary;
    final stockDisplay = p.isUnlimitedNonTracked
        ? 'Unlimited'
        : '${p.effectiveStock % 1 == 0 ? p.effectiveStock.toInt() : p.effectiveStock.toStringAsFixed(2)} ${p.unitName}${p.isLimitedNonTracked ? ' (Ltd)' : ''}';
    final sellPriceDisplay = p.hasVariants && p.variants.isNotEmpty
        ? _formatPriceRange(
            (p.variants.where((v) => v.isActive).isNotEmpty
                    ? p.variants.where((v) => v.isActive)
                    : p.variants)
                .map((v) => v.sellingPrice)
                .toList(),
            fallback: p.sellingPrice,
            showSetOnPurchase: p.trackStock,
          )
        : (p.sellingPrice <= 0 && p.trackStock
              ? 'Set on purchase'
              : '₹${p.sellingPrice.toStringAsFixed(2)}');
    final hasDiscount =
        (p.discountType == 'price' && p.discountAmount > 0) ||
        (p.discountType != 'price' && p.discountPercent > 0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: [
        // Hero Summary Card
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildThumbnail(p),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: AppTypography.h4.copyWith(height: 1.25),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${p.brand} · ${p.categoryName}',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            StatusBadge.digitalStore(isListed: p.visibleOnline, compact: true),
                            if (p.gstRate > 0)
                              AttributeBadge.gst(
                                label: 'GST ${p.gstRate.toStringAsFixed(0)}%',
                              ),
                            if (p.hasVariants) const AttributeBadge.variant(),
                            if (p.batchTracking) const AttributeBadge.batch(),
                            if (p.serialTracking) const AttributeBadge.serialTracked(),
                            if (hasDiscount)
                              StatusBadge(
                                label: p.discountType == 'price'
                                    ? '₹${p.discountAmount.toStringAsFixed(0)} off'
                                    : '${p.discountPercent.toStringAsFixed(0)}% off',
                                style: PurchaseStatusColors.completed,
                                compact: true,
                                showDot: false,
                              ),
                            if (!p.trackStock)
                              StatusBadge(
                                label: p.isLimitedNonTracked
                                    ? 'Limited'
                                    : 'Unlimited',
                                style: PurchaseStatusColors.draft,
                                compact: true,
                                showDot: false,
                              ),
                            if (p.sku.isNotEmpty)
                              _monoChip('SKU: ${p.sku}'),
                            if (p.barcode.isNotEmpty)
                              _monoChip(p.barcode, icon: Icons.qr_code_2_rounded),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.sm + 2,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _metricTile(
                          label: 'In Stock',
                          value: stockDisplay,
                          valueColor: stockColor,
                        ),
                      ),
                      const VerticalDivider(
                        width: 16,
                        color: AppColors.border,
                      ),
                      Expanded(
                        child: _metricTile(
                          label: 'Selling Price',
                          value: sellPriceDisplay,
                        ),
                      ),
                      const VerticalDivider(
                        width: 16,
                        color: AppColors.border,
                      ),
                      Expanded(
                        child: _metricTile(
                          label: 'Reorder At',
                          value: '${p.reorderPoint.toInt()} ${p.unitName}',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Pricing Engine Breakdown Card
        PricingCalculatorCard(
          sellingPrice: p.sellingPrice,
          mrp: p.mrp,
          costPrice: p.costPrice,
          gstRate: p.gstRate,
          costGstInclusive: p.buyPriceTaxInclusive,
          discountType: p.discountType,
          discountPercent: p.discountPercent,
          discountAmount: p.discountAmount,
          offerValidUntil: p.offerValidUntil,
        ),
        const SizedBox(height: AppSpacing.md),

        // Inventory Limits & Storage Card
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLighter,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: const Icon(
                      Icons.warehouse_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Inventory & Storage Location',
                      style: AppTypography.titleSmall.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _buildDetailRow(
                'Purchase Tracking',
                p.trackStock
                    ? 'Enabled (Stocked Item)'
                    : p.isLimitedNonTracked
                        ? 'Disabled · Limited ($stockDisplay)'
                        : 'Disabled · Unlimited',
              ),
              _rowDivider(),
              _buildDetailRow(
                'Opening Stock',
                '${p.openingStock.toInt()} ${p.unitName}',
              ),
              _rowDivider(),
              _buildDetailRow(
                'Current Stock',
                '${p.currentStock.toInt()} ${p.unitName}',
              ),
              _rowDivider(),
              _buildDetailRow(
                'Reorder Point',
                '${p.reorderPoint.toInt()} ${p.unitName}',
              ),
              _rowDivider(),
              _buildDetailRow(
                'Maximum Stock Limit',
                p.maxStock != null
                    ? '${p.maxStock!.toInt()} ${p.unitName}'
                    : 'Not configured',
              ),
              _rowDivider(),
              _buildDetailRow(
                'Shelf / Bin Location',
                (p.location ?? '').trim().isNotEmpty ? p.location! : 'Unassigned',
              ),
              _rowDivider(),
              _buildDetailRow(
                'HSN / SAC Code',
                (p.hsnCode ?? '').trim().isNotEmpty ? p.hsnCode! : 'None',
              ),
              if (p.description != null && p.description!.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.sm + 2),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Description',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        p.description!.trim(),
                        style: AppTypography.bodySmall.copyWith(height: 1.45),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (cfDefs.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLighter,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: const Icon(
                        Icons.tune_rounded,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Additional Product Attributes',
                        style: AppTypography.titleSmall.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                ...List.generate(cfDefs.length, (idx) {
                  final def = cfDefs[idx];
                  final rawVal = p.customFieldValues[def.id] ?? def.defaultValue;
                  final displayVal = rawVal.trim().isEmpty ? 'Not set' : rawVal;
                  return Column(
                    children: [
                      if (idx > 0) _rowDivider(),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  def.labelName,
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  displayVal,
                                  style: AppTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit ${def.labelName}',
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            onPressed: () => _editCustomFieldValue(
                              context,
                              ref,
                              p,
                              def,
                              rawVal,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _monoChip(String text, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: AppColors.textSecondary),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                fontFamily: AppTypography.fontMono,
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricTile({
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.caption.copyWith(
            color: AppColors.textSecondary,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodyMedium.copyWith(
            fontFamily: AppTypography.fontMono,
            fontWeight: FontWeight.w700,
            color: valueColor ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _rowDivider() => const Divider(height: 18, color: AppColors.borderLight);

  Widget _buildImagesTab(BuildContext context, ProductModel p) {
    if (p.imageUrls.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.photo_library_outlined, size: 48, color: AppColors.textSecondary),
            const SizedBox(height: AppSpacing.sm),
            Text('No product images uploaded', style: AppTypography.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () => context.push('/products/${p.id}/edit'),
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
              label: const Text('Add Images in Edit'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            0,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${p.imageUrls.length}/3 Product Photos',
                style: AppTypography.label,
              ),
              TextButton.icon(
                onPressed: () => context.push('/products/${p.id}/edit'),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Add / Edit Photos'),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(AppSpacing.md),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: p.imageUrls.length,
            itemBuilder: (context, idx) {
              final url = p.imageUrls[idx];
              final isHttp =
                  url.startsWith('http://') || url.startsWith('https://');
              return AppCard(
                padding: EdgeInsets.zero,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                      child: isHttp
                          ? Image.network(
                              url,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  size: 32,
                                ),
                              ),
                            )
                          : Image.file(
                              File(url),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  size: 32,
                                ),
                              ),
                            ),
                    ),
                    if (idx == 0)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'COVER',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildVariantsBatchesTab(BuildContext context, ProductModel p) {
    final hasAnyTracking =
        p.hasVariants || p.batchTracking || p.serialTracking;

    if (!hasAnyTracking) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.all_inclusive_rounded,
                    size: 36,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Standard Inventory Item',
                  style: AppTypography.h4,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'This product does not use sub-variants, batch expiry, or IMEI serial tracking.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: [
        if (p.hasVariants) ...[
          _sectionHeader(
            icon: Icons.style_outlined,
            title: 'Variant Combinations (${p.variants.length})',
            subtitle:
                'Independent stock, SKU, barcode, and pricing per variant.',
            trailing: TextButton.icon(
              onPressed: () => context.push('/products/${p.id}/edit'),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Manage'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (p.variants.isEmpty)
            _emptyTrackingCard('No variant combinations configured yet.')
          else
            ...p.variants.map((v) {
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              v.displayName,
                              style: AppTypography.bodyMedium.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          StockStatusBadge(
                            state: v.stock > 0
                                ? SemanticStockState.inStock
                                : SemanticStockState.outOfStock,
                            label: v.stock > 0
                                ? '${v.stock.toInt()} in stock'
                                : 'Out of stock',
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (v.sku.isNotEmpty) _monoChip('SKU: ${v.sku}'),
                          if (v.barcode != null && v.barcode!.isNotEmpty)
                            _monoChip(
                              v.barcode!,
                              icon: Icons.qr_code_2_rounded,
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.sm,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _metricTile(
                                label: 'Selling',
                                value: '₹${v.sellingPrice.toStringAsFixed(2)}',
                                valueColor: AppColors.primary,
                              ),
                            ),
                            Expanded(
                              child: _metricTile(
                                label: 'Cost',
                                value: '₹${v.costPrice.toStringAsFixed(2)}',
                              ),
                            ),
                            if (v.mrp != null)
                              Expanded(
                                child: _metricTile(
                                  label: 'MRP',
                                  value: '₹${v.mrp!.toStringAsFixed(0)}',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          if (p.batchTracking || p.serialTracking)
            const SizedBox(height: AppSpacing.md),
        ],
        if (p.batchTracking) ...[
          _sectionHeader(
            icon: Icons.inventory_2_outlined,
            title: 'Inventory Batches (${p.batches.length})',
            subtitle:
                'Sorted in FIFO order. Batches near expiry trigger sell-down alerts.',
          ),
          const SizedBox(height: AppSpacing.sm),
          if (p.batches.isEmpty)
            _emptyTrackingCard('No batches recorded yet.')
          else
            ...p.batches.map((b) {
              final statusColor = b.isExpired
                  ? AppColors.error
                  : b.isNearExpiry
                      ? AppColors.warning
                      : AppColors.primary;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: Icon(
                              Icons.inventory_2_outlined,
                              size: 20,
                              color: statusColor,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              b.batchNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyMedium.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          if (b.isExpired)
                            const StatusBadge(
                              label: 'EXPIRED',
                              style: PurchaseStatusColors.cancelled,
                              compact: true,
                            )
                          else if (b.isNearExpiry)
                            StatusBadge(
                              label: 'Exp in ${b.daysUntilExpiry}d',
                              style: StockStatusColors.lowStock,
                              compact: true,
                            )
                          else
                            StatusBadge.product(isActive: true, compact: true),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.sm,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _metricTile(
                                label: 'Mfg Date',
                                value: DateFormat('dd MMM yy').format(b.mfgDate),
                              ),
                            ),
                            Expanded(
                              child: _metricTile(
                                label: 'Exp Date',
                                value: DateFormat('dd MMM yy').format(b.expDate),
                                valueColor:
                                    b.isExpired || b.isNearExpiry ? statusColor : null,
                              ),
                            ),
                            Expanded(
                              child: _metricTile(
                                label: 'Stock / Cost',
                                value:
                                    '${b.currentQty.toInt()} · ₹${b.costPrice.toStringAsFixed(0)}',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          if (p.serialTracking) const SizedBox(height: AppSpacing.md),
        ],
        if (p.serialTracking) ...[
          _sectionHeader(
            icon: Icons.qr_code_scanner_rounded,
            title: 'Registered Serials / IMEIs (${p.serials.length})',
            subtitle:
                'Individual unit tracking for high-value appliances & electronics.',
          ),
          const SizedBox(height: AppSpacing.sm),
          if (p.serials.isEmpty)
            _emptyTrackingCard('No serial numbers recorded yet.')
          else
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: p.serials.map((s) {
                  final isAvail = s.status == SerialStatus.available;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isAvail
                          ? AppColors.surface
                          : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      border: Border.all(
                        color: isAvail ? AppColors.primary : AppColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isAvail
                              ? Icons.check_circle_outline
                              : Icons.shopping_bag_outlined,
                          size: 14,
                          color: isAvail
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          s.serialNumber,
                          style: AppTypography.captionBold.copyWith(
                            fontFamily: AppTypography.fontMono,
                            color: isAvail
                                ? AppColors.textPrimary
                                : AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        StatusBadge(
                          label: s.status.name.toUpperCase(),
                          style: isAvail
                              ? StockStatusColors.inStock
                              : PurchaseStatusColors.draft,
                          compact: true,
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ],
    );
  }

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.primaryLighter,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          child: Icon(icon, size: 18, color: AppColors.primary),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.h4,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }

  Widget _emptyTrackingCard(String message) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 18, color: AppColors.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtQty(double q) =>
      (q - q.roundToDouble()).abs() < 0.001
          ? q.round().toString()
          : q.toStringAsFixed(2);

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

    final totalIn = p.stockMovements
        .where((m) => m.quantity > 0)
        .fold<double>(0.0, (s, m) => s + m.quantity);
    final totalOut = p.stockMovements
        .where((m) => m.quantity < 0)
        .fold<double>(0.0, (s, m) => s + m.quantity.abs());

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        // Summary Strip (Records, Total In, Total Out)
        Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MOVEMENTS',
                      style: AppTypography.caption.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      '${p.stockMovements.length}',
                      style: AppTypography.monoBold.copyWith(fontSize: 14),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      'TOTAL IN',
                      style: AppTypography.caption.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.success,
                      ),
                    ),
                    Text(
                      '+${_fmtQty(totalIn)} ${p.unitName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 13,
                        color: AppColors.success,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'TOTAL OUT',
                      style: AppTypography.caption.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.error,
                      ),
                    ),
                    Text(
                      '−${_fmtQty(totalOut)} ${p.unitName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 13,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Movement Records
        ...List.generate(p.stockMovements.length, (index) {
          final m = p.stockMovements[index];
          final isIn = m.quantity >= 0;
          final accentColor = isIn ? AppColors.success : AppColors.error;
          final sourceColor = switch (m.sourceCategory) {
            'purchase' => AppColors.primary,
            'sales' => AppColors.info,
            'return' => AppColors.error,
            'exchange' => const Color(0xFF4F46E5),
            _ => AppColors.textSecondary,
          };

          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: AppCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: sourceColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      m.type,
                                      style: AppTypography.captionBold.copyWith(
                                        fontSize: 10,
                                        color: sourceColor,
                                      ),
                                    ),
                                  ),
                                  if (m.variantName != null &&
                                      m.variantName!.isNotEmpty)
                                    AttributeBadge.variant(
                                      label: m.variantName!,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${isIn ? '+' : '−'}${_fmtQty(m.quantity.abs())} ${p.unitName}',
                              style: AppTypography.monoBold.copyWith(
                                fontSize: 13,
                                color: accentColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (m.beforeQty != null || m.afterQty != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Text(
                              'Stock: ${m.beforeQty != null ? _fmtQty(m.beforeQty!) : '—'} → ${m.afterQty != null ? _fmtQty(m.afterQty!) : '—'} ${p.unitName}',
                              style: AppTypography.caption.copyWith(
                                fontFamily: AppTypography.fontMono,
                                fontWeight: FontWeight.w600,
                                fontSize: 11,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        if (m.note != null && m.note!.trim().isNotEmpty) ...[
                          Text(
                            m.note!.trim(),
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                        ],
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                'Ref: ${m.referenceNo}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption.copyWith(
                                  fontFamily: AppTypography.fontMono,
                                  fontSize: 10.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              DateFormat('dd MMM yyyy, hh:mm a')
                                  .format(m.timestamp),
                              style: AppTypography.caption.copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: AppTypography.bodySmall.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
