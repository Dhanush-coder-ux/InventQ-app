import 'package:mobile_app/core/notifications/toast_service.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../inventory/data/models/stock_adjustment_model.dart';
import '../../../inventory/data/repositories/inventory_repository.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/models/product_model.dart';
import '../../utils/pricing_calculator.dart';
import '../controllers/product_controller.dart';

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
        title: const Text('Delete Product'),
        content: Text(
          'Are you sure you want to delete "${product.name}"? This action will permanently delete it and cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete Product'),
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
      final err =
          ref.read(productActionControllerProvider).errorMessage ??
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
      final isHttp =
          cover.startsWith('http://') || cover.startsWith('https://');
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

  Future<void> _pickAndUploadImages(
    BuildContext context,
    WidgetRef ref,
    ProductModel product,
  ) async {
    final remaining = (3 - product.imageUrls.length).clamp(0, 3);
    if (remaining <= 0) {
      ToastService.warning('Maximum 3 product images allowed.');
      return;
    }
    try {
      final picker = ImagePicker();
      final picked = await picker.pickMultiImage(imageQuality: 85);
      if (picked.isEmpty) return;
      final toUpload = picked.take(remaining).map((f) => f.path).toList();
      if (picked.length > remaining) {
        ToastService.warning(
          'Only $remaining more image(s) allowed (max 3). Uploading first ${toUpload.length}.',
        );
      }
      await ref
          .read(productActionControllerProvider.notifier)
          .uploadProductImages(product.id, toUpload);
      if (context.mounted) {
        ToastService.success('Product image(s) uploaded successfully');
      }
    } catch (e) {
      if (context.mounted) {
        ToastService.error('Failed to upload product images: $e');
      }
    }
  }

  Future<void> _toggleVariantActive(
    BuildContext context,
    WidgetRef ref,
    ProductModel product,
    ProductVariantModel variant,
    bool nextActive,
  ) async {
    if (!nextActive && product.trackStock && variant.stock > 0) {
      ToastService.error(
        'Cannot deactivate variant while stock is ${_fmtQty(variant.stock)}. Stock must be 0 first.',
      );
      return;
    }
    final updated = product.copyWith(
      variants: [
        for (final v in product.variants)
          if (v.id == variant.id) v.copyWith(isActive: nextActive) else v,
      ],
    );
    final saved = await ref
        .read(productActionControllerProvider.notifier)
        .saveProduct(updated, isEdit: true);
    if (!context.mounted) return;
    if (saved != null) {
      ToastService.success(
        nextActive ? 'Variant activated' : 'Variant deactivated',
      );
    } else {
      ToastService.error(
        ref.read(productActionControllerProvider).errorMessage ??
            'Failed to update variant status',
      );
    }
  }

  Future<void> _toggleVariantOnline(
    BuildContext context,
    WidgetRef ref,
    ProductModel product,
    ProductVariantModel variant,
    bool nextOnline,
  ) async {
    final updated = product.copyWith(
      variants: [
        for (final v in product.variants)
          if (v.id == variant.id) v.copyWith(visibleOnline: nextOnline) else v,
      ],
    );
    final saved = await ref
        .read(productActionControllerProvider.notifier)
        .saveProduct(updated, isEdit: true);
    if (!context.mounted) return;
    if (saved != null) {
      ToastService.success(
        nextOnline
            ? 'Variant visible online'
            : 'Variant hidden from online store',
      );
    } else {
      ToastService.error(
        ref.read(productActionControllerProvider).errorMessage ??
            'Failed to update online visibility',
      );
    }
  }

  Future<void> _showUpdateStockSheet(
    BuildContext context,
    WidgetRef ref,
    ProductModel product,
  ) async {
    final hasVarList = product.hasVariants && product.variants.isNotEmpty;
    String selectedVarId = hasVarList ? product.variants.first.id : '';
    List<ProductBatchModel> batchesForVar(String vid) {
      if (hasVarList) {
        final v = product.variants.firstWhere(
          (item) => item.id == vid,
          orElse: () => product.variants.first,
        );
        return v.batches;
      }
      return product.batches;
    }

    String selectedBatchName = batchesForVar(selectedVarId).isNotEmpty
        ? batchesForVar(selectedVarId).first.batchNumber
        : '';
    var isIncrease = true;
    final qtyCtrl = TextEditingController();
    var saving = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final selectedVar = hasVarList
                ? product.variants.firstWhere(
                    (v) => v.id == selectedVarId,
                    orElse: () => product.variants.first,
                  )
                : null;
            final candidateBatches = batchesForVar(selectedVar?.id ?? '');
            final selectedBatch = candidateBatches.isNotEmpty
                ? candidateBatches.firstWhere(
                    (b) => b.batchNumber == selectedBatchName,
                    orElse: () => candidateBatches.first,
                  )
                : null;
            final currentStock = selectedBatch != null
                ? selectedBatch.currentQty
                : (selectedVar != null
                      ? selectedVar.stock
                      : product.effectiveStock);
            final delta = (double.tryParse(qtyCtrl.text.trim()) ?? 0.0).clamp(
              0.0,
              double.infinity,
            );
            final exceedsDecrease = !isIncrease && delta > currentStock;
            final projected = isIncrease
                ? currentStock + delta
                : (currentStock - delta).clamp(0.0, double.infinity);

            return AlertDialog(
              title: const Text('Update Stock'),
              content: SizedBox(
                width: 340,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hasVarList) ...[
                        DropdownButtonFormField<String>(
                          initialValue: selectedVar?.id,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Select Variant',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: product.variants
                              .map(
                                (v) => DropdownMenuItem(
                                  value: v.id,
                                  child: Text(
                                    '${v.displayName} (Stock: ${_fmtQty(v.stock)} ${product.unitName})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (nextVid) {
                            if (nextVid == null) return;
                            final nextBatches = batchesForVar(nextVid);
                            setDialogState(() {
                              selectedVarId = nextVid;
                              selectedBatchName = nextBatches.isNotEmpty
                                  ? nextBatches.first.batchNumber
                                  : '';
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (candidateBatches.isNotEmpty) ...[
                        DropdownButtonFormField<String>(
                          initialValue: selectedBatch?.batchNumber,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Select Batch',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: candidateBatches
                              .map(
                                (b) => DropdownMenuItem(
                                  value: b.batchNumber,
                                  child: Text(
                                    '${b.batchNumber} (Stock: ${_fmtQty(b.currentQty)} ${product.unitName})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (nextBatch) {
                            if (nextBatch == null) return;
                            setDialogState(() => selectedBatchName = nextBatch);
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('+ Increase Stock'),
                              selected: isIncrease,
                              selectedColor: AppColors.primaryLighter,
                              onSelected: (_) =>
                                  setDialogState(() => isIncrease = true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('− Decrease Stock'),
                              selected: !isIncrease,
                              selectedColor: AppColors.errorBg,
                              onSelected: (_) =>
                                  setDialogState(() => isIncrease = false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Current Stock', style: AppTypography.caption),
                            Text(
                              '${_fmtQty(currentStock)} ${product.unitName}',
                              style: AppTypography.monoBold,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: qtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          labelText:
                              '${isIncrease ? "Increase" : "Decrease"} Stock By (${product.unitName})',
                          hintText: 'Enter quantity (e.g. 5)',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: exceedsDecrease
                              ? AppColors.errorBg
                              : (isIncrease
                                    ? AppColors.successBg
                                    : AppColors.warningBg),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          exceedsDecrease
                              ? 'Cannot decrease by ${_fmtQty(delta)} — current stock is only ${_fmtQty(currentStock)} ${product.unitName}.'
                              : 'New Stock: ${_fmtQty(currentStock)} ${isIncrease ? "+" : "−"} ${_fmtQty(delta)} = ${_fmtQty(projected)} ${product.unitName}',
                          style: AppTypography.captionBold.copyWith(
                            color: exceedsDecrease
                                ? AppColors.error
                                : (isIncrease
                                      ? AppColors.primaryDark
                                      : const Color(0xFF92400E)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                  onPressed: (saving || delta <= 0 || exceedsDecrease)
                      ? null
                      : () async {
                          setDialogState(() => saving = true);
                          try {
                            if (product.isLimitedNonTracked) {
                              final updated = hasVarList
                                  ? product.copyWith(
                                      variants: [
                                        for (final v in product.variants)
                                          v.id == selectedVar?.id
                                              ? v.copyWith(stock: projected)
                                              : v,
                                      ],
                                    )
                                  : product.copyWith(currentStock: projected);
                              final saved = await ref
                                  .read(
                                    productActionControllerProvider.notifier,
                                  )
                                  .saveProduct(updated, isEdit: true);
                              if (saved == null) {
                                throw StateError(
                                  ref
                                          .read(productActionControllerProvider)
                                          .errorMessage ??
                                      'Failed to update stock',
                                );
                              }
                            } else {
                              await ref
                                  .read(inventoryRepositoryProvider)
                                  .submitStockAdjustment(
                                    StockAdjustmentSubmission(
                                      id: 'adj-${DateTime.now().microsecondsSinceEpoch}',
                                      date: DateTime.now(),
                                      items: [
                                        StockAdjustmentItem(
                                          productId: product.id,
                                          productName: product.name,
                                          variantId: selectedVar?.id,
                                          variantName: selectedVar?.displayName,
                                          batchName: selectedBatch?.batchNumber,
                                          type: isIncrease
                                              ? StockAdjustmentType.increment
                                              : StockAdjustmentType.decrement,
                                          quantity: delta,
                                          currentStock: currentStock,
                                          reason: StockAdjustmentReason
                                              .stockCorrection,
                                          notes:
                                              'Stock updated from Product Detail',
                                        ),
                                      ],
                                    ),
                                  );
                              ref.invalidate(productDetailProvider(product.id));
                              ref.invalidate(productsListProvider);
                            }
                            if (!ctx.mounted) return;
                            Navigator.of(ctx).pop();
                            ToastService.success('Stock updated successfully');
                          } catch (e) {
                            setDialogState(() => saving = false);
                            ToastService.error(e.toString());
                          }
                        },
                  child: Text(saving ? 'Updating...' : 'Save Stock'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      qtyCtrl.dispose();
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
                style: AppTypography.titleMedium.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              actions: [
                if (product.isLimitedNonTracked ||
                    (product.trackStock && !product.serialTracking))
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
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.error,
                  ),
                  tooltip: 'Delete Product',
                  onPressed: () => _confirmDelete(context, ref, product),
                ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const [
                  Tab(text: 'General Info'),
                  Tab(text: 'Batch & Variants'),
                  Tab(text: 'Stock Movements'),
                  Tab(text: 'Purchases'),
                  Tab(text: 'Images'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _buildGeneralTab(context, ref, product, applicableDefs),
                _buildVariantsBatchesTab(context, ref, product),
                _buildMovementsTab(context, product),
                _buildPurchasesTab(context, product),
                _buildImagesTab(context, ref, product),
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

  Widget _availableInBatchVariantsPill(BuildContext context) {
    return InkWell(
      onTap: () => DefaultTabController.maybeOf(context)?.animateTo(1),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF2FF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE0E7FF)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.layers_outlined, size: 12, color: Color(0xFF6366F1)),
            SizedBox(width: 5),
            Flexible(
              child: Text(
                'Available in Batch & Variants tab',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4F46E5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reactSectionHeader({
    required IconData icon,
    required Color iconBg,
    required String title,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: AppTypography.titleSmall.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: 12.5,
              color: AppColors.textPrimary,
              letterSpacing: 0.3,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }

  Widget _infoGridCell({
    required IconData icon,
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: const Color(0xFF60A5FA)),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }

  Widget _infoValueText(String value, {Color? color}) {
    return Text(
      value,
      style: AppTypography.bodySmall.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: color ?? AppColors.textPrimary,
      ),
    );
  }

  Widget _twoColRow(Widget left, Widget right) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: right),
      ],
    );
  }

  ({double base, double gst, double inclusive}) _buyBreakdown(
    double cost,
    double gstRate,
    bool isInclusive,
  ) {
    if (cost <= 0) return (base: 0.0, gst: 0.0, inclusive: 0.0);
    if (gstRate <= 0) return (base: cost, gst: 0.0, inclusive: cost);
    if (isInclusive) {
      final split = PricingCalculator.calculateTaxSplit(cost, gstRate);
      return (
        base: split.taxableValue,
        gst: split.gstAmount,
        inclusive: split.inclusivePrice,
      );
    }
    final gst = ((cost * gstRate / 100.0) * 100).round() / 100.0;
    return (
      base: ((cost * 100).round()) / 100.0,
      gst: gst,
      inclusive: (((cost + gst) * 100).round()) / 100.0,
    );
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
        : '${_fmtQty(p.effectiveStock)} ${p.unitName}${p.isLimitedNonTracked ? ' (Ltd)' : ''}';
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
    final displayProductId = (p.uiId ?? '').trim().isNotEmpty
        ? p.uiId!.trim()
        : p.id;
    final gstLabel = p.gstRate == p.gstRate.roundToDouble()
        ? '${p.gstRate.toInt()}%'
        : '${p.gstRate}%';

    // Exact React Pricing & Compliance calculations
    final buyBreakdown = p.costPrice > 0
        ? _buyBreakdown(p.costPrice, p.gstRate, p.buyPriceTaxInclusive)
        : null;
    final buyPriceWithGst = buyBreakdown?.inclusive ?? 0.0;
    final baseBuyExcl = buyBreakdown?.base ?? 0.0;
    final buyGstAmt = buyBreakdown?.gst ?? 0.0;
    final sellBreakdown = p.sellingPrice > 0
        ? PricingCalculator.calculateTaxSplit(p.sellingPrice, p.gstRate)
        : null;
    final spTaxableValue = sellBreakdown?.taxableValue ?? 0.0;
    final profitCalc = (!p.hasVariants && p.sellingPrice > 0)
        ? PricingCalculator.calculateProductEffectivePrice(
            mrp: p.mrp,
            sellingPrice: p.sellingPrice,
            costPrice: p.costPrice > 0 ? p.costPrice : null,
            gstRate: p.gstRate,
            costGstInclusive: p.buyPriceTaxInclusive,
            discountType: p.discountType,
            discountPercent: p.discountPercent,
            discountAmount: p.discountAmount,
            offerValidUntil: p.offerValidUntil,
          )
        : null;
    final hasCostBasis = p.costPrice > 0;
    final profitAmount = profitCalc?.profit ?? 0.0;
    final marginPercent = profitCalc?.marginPercent ?? 0.0;
    final offerExpired =
        p.offerValidUntil != null &&
        p.offerValidUntil!.isBefore(
          DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          ),
        );
    final hasAnyOffer = hasDiscount || p.offerValidUntil != null;
    final discText = hasDiscount
        ? (p.discountType == 'price'
              ? '₹${p.discountAmount.toStringAsFixed(2)} Off'
              : '${p.discountPercent.toStringAsFixed(p.discountPercent == p.discountPercent.roundToDouble() ? 0 : 1)}% Off')
        : 'No Discount';
    final offerValidText = p.offerValidUntil != null
        ? ' (${offerExpired ? 'Expired' : 'Valid until'} ${DateFormat('dd MMM yyyy').format(p.offerValidUntil!)})'
        : '';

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
                            AttributeBadge.gst(label: 'GST $gstLabel'),
                            if (displayProductId.isNotEmpty)
                              _monoChip(
                                'ID: $displayProductId',
                                icon: Icons.fingerprint_rounded,
                              ),
                            if (p.hasVariants) const AttributeBadge.variant(),
                            if (p.batchTracking) const AttributeBadge.batch(),
                            if (p.serialTracking)
                              const AttributeBadge.serialTracked(),
                            if (hasDiscount)
                              StatusBadge(
                                label: p.discountType == 'price'
                                    ? '₹${p.discountAmount.toStringAsFixed(0)} off'
                                    : '${p.discountPercent.toStringAsFixed(0)}% off',
                                style: PurchaseStatusColors.completed,
                                compact: true,
                                showDot: false,
                              ),
                            if (p.sku.isNotEmpty) _monoChip('SKU: ${p.sku}'),
                            if (p.barcode.isNotEmpty)
                              _monoChip(
                                p.barcode,
                                icon: Icons.qr_code_2_rounded,
                              ),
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
                          label: 'Available',
                          value: stockDisplay,
                          valueColor: stockColor,
                        ),
                      ),
                      const VerticalDivider(width: 16, color: AppColors.border),
                      Expanded(
                        child: _metricTile(
                          label: 'Sell Price',
                          value: sellPriceDisplay,
                        ),
                      ),
                      const VerticalDivider(width: 16, color: AppColors.border),
                      Expanded(
                        child: _metricTile(
                          label: 'Reorder Point',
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

        // 1. Product Information Card (React ProductDetail.tsx parity)
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _reactSectionHeader(
                icon: Icons.inventory_2_outlined,
                iconBg: const Color(0xFF2563EB),
                title: 'Product Information',
              ),
              const SizedBox(height: AppSpacing.md),
              _twoColRow(
                _infoGridCell(
                  icon: Icons.inventory_2_outlined,
                  label: 'Product Name',
                  child: _infoValueText(p.name),
                ),
                _infoGridCell(
                  icon: Icons.local_offer_outlined,
                  label: 'Category',
                  child: _infoValueText(
                    p.categoryName.isNotEmpty ? p.categoryName : '—',
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _twoColRow(
                _infoGridCell(
                  icon: Icons.tag_rounded,
                  label: 'Brand',
                  child: _infoValueText(p.brand.isNotEmpty ? p.brand : '—'),
                ),
                _infoGridCell(
                  icon: Icons.info_outline_rounded,
                  label: 'Unit',
                  child: _infoValueText(
                    p.unitName.isNotEmpty ? p.unitName : '—',
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _twoColRow(
                _infoGridCell(
                  icon: Icons.tag_rounded,
                  label: 'SKU',
                  child: _infoValueText(p.sku.isNotEmpty ? p.sku : '—'),
                ),
                _infoGridCell(
                  icon: Icons.qr_code_2_rounded,
                  label: 'Barcode',
                  child: p.barcode.isNotEmpty
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _infoValueText(p.barcode),
                            if (p.hasVariants || p.batchTracking)
                              InkWell(
                                onTap: () => DefaultTabController.maybeOf(
                                  context,
                                )?.animateTo(1),
                                child: const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: Text(
                                    'Batch & Variant barcodes →',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF4F46E5),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        )
                      : (p.hasVariants || p.batchTracking)
                      ? _availableInBatchVariantsPill(context)
                      : _infoValueText('—', color: AppColors.textMuted),
                ),
              ),
              if (displayProductId.isNotEmpty && displayProductId != p.sku) ...[
                const SizedBox(height: AppSpacing.md),
                _infoGridCell(
                  icon: Icons.tag_rounded,
                  label: 'Product ID',
                  child: _infoValueText(displayProductId),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              _infoGridCell(
                icon: Icons.info_outline_rounded,
                label: 'Description',
                child: _infoValueText(
                  (p.description ?? '').trim().isNotEmpty
                      ? p.description!.trim()
                      : '—',
                  color: (p.description ?? '').trim().isNotEmpty
                      ? AppColors.textPrimary
                      : AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(height: 1, color: AppColors.borderLight),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: 145,
                    child: _infoGridCell(
                      icon: Icons.layers_outlined,
                      label: 'Variants',
                      child: p.hasVariants
                          ? _availableInBatchVariantsPill(context)
                          : _infoValueText(
                              'No variants',
                              color: AppColors.textMuted,
                            ),
                    ),
                  ),
                  SizedBox(
                    width: 145,
                    child: _infoGridCell(
                      icon: Icons.layers_outlined,
                      label: 'Batches',
                      child: p.batchTracking
                          ? InkWell(
                              onTap: () => DefaultTabController.maybeOf(
                                context,
                              )?.animateTo(1),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFFDE68A),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.layers_outlined,
                                      size: 12,
                                      color: Color(0xFFD97706),
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        p.batches.isNotEmpty
                                            ? '${p.batches.length} batch${p.batches.length != 1 ? 'es' : ''} active'
                                            : 'Batch tracking active',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF92400E),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : _infoValueText(
                              'No batches',
                              color: AppColors.textMuted,
                            ),
                    ),
                  ),
                  SizedBox(
                    width: 145,
                    child: _infoGridCell(
                      icon: Icons.description_outlined,
                      label: 'Serial Numbers',
                      child: p.serials.isNotEmpty
                          ? _infoValueText(
                              '${p.serials.length} serial${p.serials.length != 1 ? 's' : ''}',
                            )
                          : p.serialTracking
                          ? _availableInBatchVariantsPill(context)
                          : _infoValueText(
                              'No serial numbers',
                              color: AppColors.textMuted,
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // 2. Pricing & Compliance Card (React ProductDetail.tsx parity)
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _reactSectionHeader(
                icon: Icons.currency_rupee_rounded,
                iconBg: const Color(0xFF059669),
                title: 'Pricing & Compliance',
              ),
              const SizedBox(height: AppSpacing.md),
              _twoColRow(
                _infoGridCell(
                  icon: Icons.download_rounded,
                  label: 'Buy Price',
                  child: p.hasVariants
                      ? _availableInBatchVariantsPill(context)
                      : p.costPrice > 0
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _infoValueText(
                              '₹${buyPriceWithGst.toStringAsFixed(2)}',
                            ),
                            if (buyGstAmt > 0)
                              Text(
                                '₹${baseBuyExcl.toStringAsFixed(2)} + ₹${buyGstAmt.toStringAsFixed(2)} GST',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 10,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                          ],
                        )
                      : _infoValueText('—', color: AppColors.textMuted),
                ),
                _infoGridCell(
                  icon: Icons.upload_rounded,
                  label: 'Sell Price',
                  child: p.hasVariants
                      ? _availableInBatchVariantsPill(context)
                      : p.sellingPrice > 0
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _infoValueText(
                              '₹${p.sellingPrice.toStringAsFixed(2)}',
                            ),
                            if (spTaxableValue > 0)
                              Text(
                                'Taxable: ₹${spTaxableValue.toStringAsFixed(2)}',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 10,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                          ],
                        )
                      : _infoValueText('—', color: AppColors.textMuted),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _twoColRow(
                _infoGridCell(
                  icon: Icons.local_offer_outlined,
                  label: 'MRP',
                  child: p.hasVariants
                      ? _availableInBatchVariantsPill(context)
                      : (p.mrp != null && p.mrp! > 0)
                      ? _infoValueText('₹${p.mrp!.toStringAsFixed(2)}')
                      : _infoValueText('—', color: AppColors.textMuted),
                ),
                _infoGridCell(
                  icon: Icons.tag_rounded,
                  label: 'HSN Code',
                  child: _infoValueText(
                    (p.hsnCode ?? '').trim().isNotEmpty ? p.hsnCode! : '—',
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _twoColRow(
                _infoGridCell(
                  icon: Icons.bar_chart_rounded,
                  label: 'GST Rate',
                  child: p.hasVariants
                      ? _availableInBatchVariantsPill(context)
                      : _infoValueText(gstLabel),
                ),
                (!p.hasVariants && p.sellingPrice > 0)
                    ? _infoGridCell(
                        icon: Icons.trending_up_rounded,
                        label: 'Margin & Profit',
                        child: hasCostBasis
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${marginPercent.toStringAsFixed(1)}% (${profitAmount >= 0 ? '+' : ''}₹${profitAmount.toStringAsFixed(2)})',
                                    style: AppTypography.bodySmall.copyWith(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: profitAmount >= 0
                                          ? const Color(0xFF059669)
                                          : const Color(0xFFE11D48),
                                    ),
                                  ),
                                  Text(
                                    'Taxable: ₹${spTaxableValue.toStringAsFixed(2)} · Base Cost: ₹${baseBuyExcl.toStringAsFixed(2)}',
                                    style: AppTypography.caption.copyWith(
                                      fontSize: 10,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _infoValueText(
                                    '0% (₹0.00)',
                                    color: AppColors.textMuted,
                                  ),
                                  Text(
                                    'Taxable: ₹${spTaxableValue.toStringAsFixed(2)} · Base Cost: —',
                                    style: AppTypography.caption.copyWith(
                                      fontSize: 10,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                      )
                    : _infoGridCell(
                        icon: Icons.info_outline_rounded,
                        label: 'Reorder Point',
                        child: p.hasVariants
                            ? _availableInBatchVariantsPill(context)
                            : _infoValueText('${p.reorderPoint.toInt()}'),
                      ),
              ),
              if (!p.hasVariants && p.sellingPrice > 0) ...[
                const SizedBox(height: AppSpacing.md),
                _twoColRow(
                  _infoGridCell(
                    icon: Icons.info_outline_rounded,
                    label: 'Reorder Point',
                    child: _infoValueText('${p.reorderPoint.toInt()}'),
                  ),
                  _infoGridCell(
                    icon: Icons.location_on_outlined,
                    label: 'Storage Location',
                    child: _infoValueText(
                      (p.location ?? '').trim().isNotEmpty ? p.location! : '—',
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: AppSpacing.md),
                _infoGridCell(
                  icon: Icons.location_on_outlined,
                  label: 'Storage Location',
                  child: p.hasVariants
                      ? _availableInBatchVariantsPill(context)
                      : _infoValueText(
                          (p.location ?? '').trim().isNotEmpty
                              ? p.location!
                              : '—',
                        ),
                ),
              ],
              if (hasAnyOffer) ...[
                const SizedBox(height: AppSpacing.md),
                _infoGridCell(
                  icon: Icons.local_offer_outlined,
                  label: 'Product Offer',
                  child: _infoValueText('$discText$offerValidText'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // 3. Classification Card (React ProductDetail.tsx parity)
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _reactSectionHeader(
                icon: Icons.local_offer_outlined,
                iconBg: const Color(0xFFF59E0B),
                title: 'Classification',
              ),
              const SizedBox(height: AppSpacing.sm),
              _buildDetailRow(
                'PRODUCT ID',
                displayProductId.isNotEmpty ? displayProductId : '—',
              ),
              _rowDivider(),
              _buildDetailRow(
                'TYPE',
                p.trackStock ? 'Purchase Track' : 'Purchase Not Track',
              ),
              _rowDivider(),
              _buildDetailRow(
                'CREATED',
                DateFormat('dd MMM yyyy').format(p.createdAt),
              ),
              _rowDivider(),
              _buildDetailRow('GST', gstLabel),
              _rowDivider(),
              _buildClassificationPillRow(
                'STATUS',
                p.isOutOfStock && p.trackStock ? 'Out of Stock' : 'Active',
                isPositive: !(p.isOutOfStock && p.trackStock),
                positiveBg: const Color(0xFFECFDF5),
                positiveFg: const Color(0xFF059669),
                negativeBg: const Color(0xFFFFF1F2),
                negativeFg: const Color(0xFFE11D48),
              ),
              _rowDivider(),
              _buildClassificationPillRow(
                'ONLINE',
                p.visibleOnline ? 'Visible' : 'Hidden',
                isPositive: p.visibleOnline,
                positiveBg: const Color(0xFFEFF6FF),
                positiveFg: const Color(0xFF2563EB),
                negativeBg: const Color(0xFFF1F5F9),
                negativeFg: const Color(0xFF64748B),
              ),
              _rowDivider(),
              _buildDetailRow(
                'VARIANTS',
                p.hasVariants
                    ? '${p.variants.length} combo${p.variants.length != 1 ? 's' : ''}'
                    : 'None',
              ),
              _rowDivider(),
              _buildDetailRow(
                'BATCHES',
                p.batchTracking
                    ? '${p.batches.length} batch${p.batches.length != 1 ? 'es' : ''}'
                    : 'None',
              ),
              _rowDivider(),
              _buildDetailRow(
                'SERIALS',
                p.serialTracking ? 'Tracked' : 'Not tracked',
              ),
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
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusSm,
                        ),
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
                  final rawVal =
                      p.customFieldValues[def.id] ?? def.defaultValue;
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

  Widget _rowDivider() =>
      const Divider(height: 18, color: AppColors.borderLight);

  Widget _buildImagesTab(BuildContext context, WidgetRef ref, ProductModel p) {
    final remaining = (3 - p.imageUrls.length).clamp(0, 3);
    if (p.imageUrls.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.photo_library_outlined,
              size: 48,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text('No images uploaded', style: AppTypography.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Upload up to 3 product images directly here',
              style: AppTypography.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: () => _pickAndUploadImages(context, ref, p),
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
              label: const Text('Add Images'),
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
                '${p.imageUrls.length} / 3 Product Photos',
                style: AppTypography.label,
              ),
              if (remaining > 0)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _pickAndUploadImages(context, ref, p),
                  icon: const Icon(Icons.upload_rounded, size: 16),
                  label: const Text('Add Images'),
                )
              else
                TextButton.icon(
                  onPressed: () => context.push('/products/${p.id}/edit'),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit Photos'),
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
                      borderRadius: BorderRadius.circular(
                        AppSpacing.cardRadius,
                      ),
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

  Widget _buildVariantsBatchesTab(
    BuildContext context,
    WidgetRef ref,
    ProductModel p,
  ) {
    final hasAnyTracking = p.hasVariants || p.batchTracking || p.serialTracking;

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
                Text('Standard Inventory Item', style: AppTypography.h4),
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

    // Derive Variant Types from variant attributes (React ProductDetail.tsx parity)
    final variantTypes = <String, Set<String>>{};
    for (final v in p.variants) {
      v.attributes.forEach((key, val) {
        final k = key.trim();
        final vStr = val.trim();
        if (k.isNotEmpty && vStr.isNotEmpty) {
          variantTypes.putIfAbsent(k, () => <String>{}).add(vStr);
        }
      });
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
          if (variantTypes.isNotEmpty) ...[
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _reactSectionHeader(
                    icon: Icons.layers_outlined,
                    iconBg: const Color(0xFF7C3AED),
                    title: 'Variant Types',
                  ),
                  const SizedBox(height: AppSpacing.sm + 4),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: variantTypes.entries
                        .map(
                          (e) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  e.key,
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  e.value.join(', '),
                                  style: AppTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _reactSectionHeader(
                  icon: Icons.local_offer_outlined,
                  iconBg: const Color(0xFF4F46E5),
                  title: 'Combinations (${p.variants.length})',
                  trailing: TextButton.icon(
                    onPressed: () => context.push('/products/${p.id}/edit'),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Manage'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (p.variants.isEmpty)
                  Text(
                    'No variant combinations configured yet.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  )
                else
                  ...List.generate(p.variants.length, (i) {
                    final v = p.variants[i];
                    final vSellSplit = v.sellingPrice > 0
                        ? PricingCalculator.calculateTaxSplit(
                            v.sellingPrice,
                            p.gstRate,
                          )
                        : null;
                    final vBuySplit = v.costPrice > 0
                        ? _buyBreakdown(
                            v.costPrice,
                            p.gstRate,
                            p.buyPriceTaxInclusive,
                          )
                        : null;
                    final vProfit = (v.sellingPrice > 0 && v.costPrice > 0)
                        ? PricingCalculator.calculateProductEffectivePrice(
                            mrp: v.mrp,
                            sellingPrice: v.sellingPrice,
                            costPrice: v.costPrice,
                            gstRate: p.gstRate,
                            costGstInclusive: p.buyPriceTaxInclusive,
                          )
                        : null;

                    return Container(
                      margin: EdgeInsets.only(
                        bottom: i < p.variants.length - 1 ? 12 : 0,
                      ),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.borderLight),
                      ),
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
                                    ? '${_fmtQty(v.stock)} in stock'
                                    : 'Out of stock',
                                compact: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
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
                              if (v.reorderPoint > 0)
                                _monoChip(
                                  'Reorder Pt: ${_fmtQty(v.reorderPoint)}',
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                              border: Border.all(color: AppColors.borderLight),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _metricTile(
                                            label: 'Buy Price',
                                            value: vBuySplit != null
                                                ? '₹${vBuySplit.inclusive.toStringAsFixed(2)}'
                                                : '—',
                                          ),
                                          if (vBuySplit != null &&
                                              vBuySplit.gst > 0)
                                            Text(
                                              '₹${vBuySplit.base.toStringAsFixed(2)} + ₹${vBuySplit.gst.toStringAsFixed(2)} GST',
                                              style: AppTypography.caption
                                                  .copyWith(
                                                    fontSize: 9.5,
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _metricTile(
                                            label: 'Sell Price',
                                            value:
                                                '₹${v.sellingPrice.toStringAsFixed(2)}',
                                            valueColor: AppColors.primary,
                                          ),
                                          if (vSellSplit != null &&
                                              vSellSplit.taxableValue > 0)
                                            Text(
                                              'Taxable: ₹${vSellSplit.taxableValue.toStringAsFixed(2)}',
                                              style: AppTypography.caption
                                                  .copyWith(
                                                    fontSize: 9.5,
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (v.mrp != null && v.mrp! > 0) ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: _metricTile(
                                          label: 'MRP',
                                          value:
                                              '₹${v.mrp!.toStringAsFixed(2)}',
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (vProfit != null &&
                                    vProfit.profit != null &&
                                    vProfit.marginPercent != null) ...[
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Margin: ${vProfit.marginPercent!.toStringAsFixed(1)}% (${vProfit.profit! >= 0 ? '+' : ''}₹${vProfit.profit!.toStringAsFixed(2)})',
                                      style: AppTypography.caption.copyWith(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: vProfit.profit! >= 0
                                            ? const Color(0xFF059669)
                                            : const Color(0xFFE11D48),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (!p.trackStock || v.stock > 0) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              runSpacing: 2,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Active',
                                      style: AppTypography.captionBold,
                                    ),
                                    Transform.scale(
                                      scale: 0.78,
                                      child: Switch.adaptive(
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        value: v.isActive,
                                        activeTrackColor: AppColors.primary,
                                        onChanged: (val) =>
                                            _toggleVariantActive(
                                              context,
                                              ref,
                                              p,
                                              v,
                                              val,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Online',
                                      style: AppTypography.captionBold,
                                    ),
                                    Transform.scale(
                                      scale: 0.78,
                                      child: Switch.adaptive(
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        value: v.visibleOnline,
                                        activeTrackColor: const Color(
                                          0xFF4F46E5,
                                        ),
                                        onChanged: (val) =>
                                            _toggleVariantOnline(
                                              context,
                                              ref,
                                              p,
                                              v,
                                              val,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                          if (v.batches.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            const Divider(
                              height: 1,
                              color: AppColors.borderLight,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Batches (${v.batches.length})',
                              style: AppTypography.captionBold.copyWith(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ...v.batches.map(
                              (b) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: _buildBatchItemCard(b, p.unitName),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
          if (p.batchTracking || p.serialTracking)
            const SizedBox(height: AppSpacing.md),
        ],
        if (p.batchTracking) ...[
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _reactSectionHeader(
                  icon: Icons.local_offer_outlined,
                  iconBg: const Color(0xFFD97706),
                  title: 'Batch Tracking (${p.batches.length})',
                ),
                const SizedBox(height: AppSpacing.sm),
                if (p.batches.isEmpty)
                  Text(
                    'No batches recorded yet.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  )
                else
                  ...List.generate(
                    p.batches.length,
                    (idx) => Padding(
                      padding: EdgeInsets.only(
                        bottom: idx < p.batches.length - 1 ? 10 : 0,
                      ),
                      child: _buildBatchItemCard(p.batches[idx], p.unitName),
                    ),
                  ),
              ],
            ),
          ),
          if (p.serialTracking) const SizedBox(height: AppSpacing.md),
        ],
        if (p.serialTracking) ...[
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _reactSectionHeader(
                  icon: Icons.qr_code_scanner_rounded,
                  iconBg: AppColors.primary,
                  title: 'Serial Numbers (${p.serials.length})',
                ),
                const SizedBox(height: AppSpacing.sm),
                if (p.serials.isEmpty)
                  Text(
                    'No serial numbers recorded yet.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  )
                else
                  Wrap(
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
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusSm,
                          ),
                          border: Border.all(
                            color: isAvail
                                ? AppColors.primary
                                : AppColors.border,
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
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBatchItemCard(ProductBatchModel b, String unitName) {
    final statusColor = b.isExpired
        ? AppColors.error
        : b.isNearExpiry
        ? AppColors.warning
        : AppColors.primary;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.inventory_2_outlined,
                  size: 16,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  b.batchNumber,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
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
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(6),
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
                    valueColor: b.isExpired || b.isNearExpiry
                        ? statusColor
                        : null,
                  ),
                ),
                Expanded(
                  child: _metricTile(
                    label: 'Stock / Buy',
                    value:
                        '${_fmtQty(b.currentQty)} $unitName · ₹${b.costPrice.toStringAsFixed(0)}',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _fmtQty(double q) => (q - q.roundToDouble()).abs() < 0.001
      ? q.round().toString()
      : q.toStringAsFixed(2);

  Widget _buildMovementsTab(BuildContext context, ProductModel p) {
    if (p.stockMovements.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.trending_up_rounded,
                size: 42,
                color: Color(0xFFCBD5E1),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'No Movements Recorded',
                style: AppTypography.titleSmall.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'This product does not have any inventory logs recorded yet.',
                textAlign: TextAlign.center,
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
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
        // Summary strip (Movements, Total In, Total Out)
        Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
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
                        fontWeight: FontWeight.w800,
                        color: AppColors.textSecondary,
                        letterSpacing: 0.4,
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
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF059669),
                        letterSpacing: 0.4,
                      ),
                    ),
                    Text(
                      '+${_fmtQty(totalIn)} ${p.unitName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 13,
                        color: const Color(0xFF059669),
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
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFFE11D48),
                        letterSpacing: 0.4,
                      ),
                    ),
                    Text(
                      '−${_fmtQty(totalOut)} ${p.unitName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 13,
                        color: const Color(0xFFE11D48),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // React StockMovementsTable mobile list container
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderLight),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: List.generate(p.stockMovements.length, (index) {
              final m = p.stockMovements[index];
              final isIn = m.quantity >= 0;
              final isPurchase = m.sourceCategory == 'purchase';
              final borderAccent = isPurchase
                  ? const Color(0xFF818CF8)
                  : isIn
                  ? const Color(0xFF34D399)
                  : const Color(0xFFFB7185);
              final qtyColor = isIn
                  ? const Color(0xFF059669)
                  : const Color(0xFFE11D48);
              final badgeBg = switch (m.sourceCategory) {
                'purchase' => const Color(0xFFEEF2FF),
                'sales' => const Color(0xFFEFF6FF),
                'return' => const Color(0xFFFFF1F2),
                'exchange' => const Color(0xFFF5F3FF),
                _ => isIn ? const Color(0xFFECFDF5) : const Color(0xFFFFF1F2),
              };
              final badgeFg = switch (m.sourceCategory) {
                'purchase' => const Color(0xFF4F46E5),
                'sales' => const Color(0xFF2563EB),
                'return' => const Color(0xFFE11D48),
                'exchange' => const Color(0xFF7C3AED),
                _ => qtyColor,
              };
              final afterVal =
                  m.afterQty ??
                  (m.beforeQty != null ? m.beforeQty! + m.quantity : null);

              return Container(
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: borderAccent, width: 3.5),
                    bottom: index < p.stockMovements.length - 1
                        ? const BorderSide(color: Color(0xFFF1F5F9), width: 1)
                        : BorderSide.none,
                  ),
                ),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top row: TypeBadge + date | +qty / After: X
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isIn
                                          ? Icons.arrow_upward_rounded
                                          : Icons.arrow_downward_rounded,
                                      size: 11,
                                      color: badgeFg,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        m.type,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: badgeFg,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                DateFormat('dd MMM yyyy').format(m.timestamp),
                                style: AppTypography.caption.copyWith(
                                  fontSize: 11,
                                  color: const Color(0xFF94A3B8),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${isIn ? '+' : '-'}${_fmtQty(m.quantity.abs())}',
                              style: AppTypography.monoBold.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: qtyColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'After: ${afterVal != null ? _fmtQty(afterVal) : '—'}',
                              style: AppTypography.caption.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                fontFamily: AppTypography.fontMono,
                                color: const Color(0xFF2563EB),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Product name
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    // Variant / Reference / Before→After pills
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (m.variantName != null && m.variantName!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F3FF),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: const Color(0xFFDDD6FE),
                              ),
                            ),
                            child: Text(
                              'V: ${m.variantName}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF6D28D9),
                              ),
                            ),
                          ),
                        if (m.referenceNo.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              'Ref: ${m.referenceNo}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                fontFamily: AppTypography.fontMono,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ),
                        if (m.beforeQty != null && afterVal != null)
                          Text(
                            '${_fmtQty(m.beforeQty!)} → ${_fmtQty(afterVal)} ${p.unitName}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: AppTypography.fontMono,
                              color: Color(0xFF64748B),
                            ),
                          ),
                      ],
                    ),
                    if (m.note != null && m.note!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        m.note!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildPurchasesTab(BuildContext context, ProductModel p) {
    if (p.purchaseHistory.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.shopping_cart_outlined,
                size: 42,
                color: Color(0xFFCBD5E1),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'No Purchase History',
                style: AppTypography.titleSmall.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'There are no registered supplier purchases for this product.',
                textAlign: TextAlign.center,
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final totalQty = p.purchaseHistory.fold<double>(0.0, (s, ph) => s + ph.qty);
    final totalSpend = p.purchaseHistory.fold<double>(
      0.0,
      (s, ph) => s + (ph.landedCost * ph.qty),
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        // Compact Purchases Summary Strip
        Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PURCHASES',
                      style: AppTypography.caption.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textSecondary,
                        letterSpacing: 0.4,
                      ),
                    ),
                    Text(
                      '${p.purchaseHistory.length}',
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
                      'TOTAL QTY',
                      style: AppTypography.caption.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF4F46E5),
                        letterSpacing: 0.4,
                      ),
                    ),
                    Text(
                      '+${_fmtQty(totalQty)} ${p.unitName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 13,
                        color: const Color(0xFF4F46E5),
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
                      'TOTAL SPEND',
                      style: AppTypography.caption.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                        letterSpacing: 0.4,
                      ),
                    ),
                    Text(
                      '₹${totalSpend.toStringAsFixed(2)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 13,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // React ProductPurchasesTable mobile list container
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderLight),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: List.generate(p.purchaseHistory.length, (index) {
              final ph = p.purchaseHistory[index];
              final isInclusiveGst = ph.gstType != null
                  ? ph.gstType == 'INCLUSIVE'
                  : p.buyPriceTaxInclusive;
              final buyBreakdown = _buyBreakdown(
                ph.unitPrice,
                p.gstRate,
                isInclusiveGst,
              );
              final sellBreakdown = (ph.sellPrice != null && ph.sellPrice! > 0)
                  ? PricingCalculator.calculateTaxSplit(
                      ph.sellPrice!,
                      p.gstRate,
                    )
                  : null;
              final qtyColor = ph.isReturn
                  ? const Color(0xFFE11D48)
                  : const Color(0xFF059669);
              final showInvoice =
                  ph.invoiceNo != null &&
                  ph.invoiceNo!.trim().isNotEmpty &&
                  ph.invoiceNo != '—' &&
                  ph.invoiceNo != ph.poNumber;

              return InkWell(
                onTap: ph.id.isNotEmpty
                    ? () => context.push('/purchases/${ph.id}')
                    : null,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      left: const BorderSide(
                        color: Color(0xFF818CF8),
                        width: 3.5,
                      ),
                      bottom: index < p.purchaseHistory.length - 1
                          ? const BorderSide(color: Color(0xFFF1F5F9), width: 1)
                          : BorderSide.none,
                    ),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top row: Purchase ID • Invoice No + Supplier + Date | Stock In/Out + After
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 3,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      ph.poNumber,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w900,
                                        fontFamily: AppTypography.fontMono,
                                        color: Color(0xFF4F46E5),
                                      ),
                                    ),
                                    if (ph.version != null &&
                                        ph.version!.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          ph.version!,
                                          style: const TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                    if (showInvoice)
                                      Text(
                                        '• ${ph.invoiceNo}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontFamily: AppTypography.fontMono,
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  ph.vendorName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodySmall.copyWith(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  DateFormat('dd MMM yyyy').format(ph.date),
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 11,
                                    color: const Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${ph.isReturn ? '-' : '+'}${_fmtQty(ph.qty)}',
                                style: AppTypography.monoBold.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: qtyColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'After: ${ph.stockAfter != null ? _fmtQty(ph.stockAfter!) : '—'}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: AppTypography.fontMono,
                                  color: Color(0xFF2563EB),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      // Variant / Batch / Payment badges row (matches React ProductPurchasesTable)
                      if ((ph.variantName != null &&
                              ph.variantName!.isNotEmpty) ||
                          (ph.batchName != null && ph.batchName!.isNotEmpty) ||
                          (ph.paymentMethod != null &&
                              ph.paymentMethod!.isNotEmpty)) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (ph.variantName != null &&
                                ph.variantName!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF5F3FF),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: const Color(0xFFDDD6FE),
                                  ),
                                ),
                                child: Text(
                                  'V: ${ph.variantName}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF6D28D9),
                                  ),
                                ),
                              ),
                            if (ph.batchName != null &&
                                ph.batchName!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: const Color(0xFFFDE68A),
                                  ),
                                ),
                                child: Text(
                                  'B: ${ph.batchName}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF92400E),
                                  ),
                                ),
                              ),
                            if (ph.paymentMethod != null &&
                                ph.paymentMethod!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  ph.paymentMethod!.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      const SizedBox(height: 8),
                      // Bottom row: Buy / Sell (matching React ProductPurchasesTable exact labels)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                RichText(
                                  text: TextSpan(
                                    style: const TextStyle(fontSize: 11.5),
                                    children: [
                                      const TextSpan(
                                        text: 'Buy: ',
                                        style: TextStyle(
                                          color: Color(0xFF94A3B8),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      TextSpan(
                                        text:
                                            '₹${buyBreakdown.inclusive.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')}',
                                        style: const TextStyle(
                                          color: Color(0xFF334155),
                                          fontWeight: FontWeight.w700,
                                          fontFamily: AppTypography.fontMono,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (buyBreakdown.gst > 0)
                                  Text(
                                    '₹${buyBreakdown.base.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')} + ₹${buyBreakdown.gst.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')} GST',
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      color: Color(0xFF94A3B8),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                RichText(
                                  text: TextSpan(
                                    style: const TextStyle(fontSize: 11.5),
                                    children: [
                                      const TextSpan(
                                        text: 'Sell: ',
                                        style: TextStyle(
                                          color: Color(0xFF94A3B8),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      TextSpan(
                                        text: ph.sellPrice != null
                                            ? '₹${ph.sellPrice!.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')}'
                                            : '—',
                                        style: const TextStyle(
                                          color: Color(0xFF047857),
                                          fontWeight: FontWeight.w700,
                                          fontFamily: AppTypography.fontMono,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (sellBreakdown != null &&
                                    sellBreakdown.gstAmount > 0)
                                  Text(
                                    '₹${sellBreakdown.taxableValue.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')} + ₹${sellBreakdown.gstAmount.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '')} GST',
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      color: Color(0xFF059669),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildClassificationPillRow(
    String label,
    String pillText, {
    required bool isPositive,
    required Color positiveBg,
    required Color positiveFg,
    required Color negativeBg,
    required Color negativeFg,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: AppTypography.bodySmall.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: isPositive ? positiveBg : negativeBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            pillText,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: isPositive ? positiveFg : negativeFg,
            ),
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
