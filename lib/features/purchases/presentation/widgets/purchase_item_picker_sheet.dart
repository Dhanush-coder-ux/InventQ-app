import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../products/data/models/product_filter.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../../suppliers/data/models/supplier_model.dart';
import '../../../suppliers/data/repositories/supplier_repository.dart';
import '../../data/models/purchase_model.dart';
import '../../utils/purchase_calculator.dart';

/// Shared Supplier Selector Bottom Sheet with Quick-Add Supplier.
Future<SupplierModel?> pickSupplierSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  String query = '';
  return AppBottomSheet.show<SupplierModel>(
    context: context,
    title: 'Select Supplier',
    trailing: TextButton.icon(
      onPressed: () async {
        final created = await context.push<SupplierModel>('/suppliers/add');
        if (created != null && context.mounted) {
          Navigator.of(context).pop(created);
        }
      },
      icon: const Icon(Icons.add_rounded, size: 16),
      label: const Text('New'),
    ),
    child: StatefulBuilder(
      builder: (ctx, setState) {
        final media = MediaQuery.of(ctx);
        final sheetH = ((media.size.height - media.viewInsets.bottom) * 0.65)
            .clamp(220.0, media.size.height * 0.72);
        return SizedBox(
          height: sheetH,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: AppSearchBar(
                  hint: 'Search supplier name, phone, GST...',
                  onChanged: (q) => setState(() => query = q),
                  onClear: () => setState(() => query = ''),
                ),
              ),
              Expanded(
                child: FutureBuilder<List<SupplierModel>>(
                  future: ref
                      .read(supplierRepositoryProvider)
                      .getSuppliers(
                        filter: SupplierFilterModel(
                          searchQuery: query,
                          activeOnly: true,
                        ),
                      ),
                  builder: (_, snap) {
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final list = snap.data!;
                    if (list.isEmpty) {
                      return const Center(
                        child: Text('No suppliers match your search.'),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final s = list[i];
                        return AppCard(
                          onTap: () => Navigator.of(ctx).pop(s),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: AppColors.primaryLighter,
                                child: Text(
                                  s.initials,
                                  style: AppTypography.captionBold.copyWith(
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.name,
                                      style: AppTypography.bodyMedium.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${s.phone}${s.address.city.isNotEmpty ? ' · ${s.address.city}' : ''}',
                                      style: AppTypography.caption,
                                    ),
                                  ],
                                ),
                              ),
                              AppBadge(
                                label: s.type.label,
                                type: AppBadgeType.info,
                                showDot: false,
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Shared Product / Variant / Batch Picker Sheet for Direct Purchases & POs.
Future<PurchaseItemModel?> pickProductForPurchaseSheet(
  BuildContext context,
  WidgetRef ref, {
  required List<PurchaseItemModel> existingItems,
  bool isPoMode = false,
  bool trackedOnly = false,
}) async {
  String query = '';
  final productsFuture = ref
      .read(productRepositoryProvider)
      .getProducts(
        filter: trackedOnly
            ? const ProductFilter(excludeNonTracking: true)
            : null,
      );
  final selectedProduct = await AppBottomSheet.show<ProductModel>(
    context: context,
    title: 'Select Inventory Product',
    child: StatefulBuilder(
      builder: (ctx, setState) {
        final media = MediaQuery.of(ctx);
        final sheetH = ((media.size.height - media.viewInsets.bottom) * 0.68)
            .clamp(220.0, media.size.height * 0.75);
        return SizedBox(
          height: sheetH,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: AppSearchBar(
                  hint: 'Search product name, SKU or barcode...',
                  onChanged: (q) => setState(() => query = q),
                  onClear: () => setState(() => query = ''),
                ),
              ),
              Expanded(
                child: FutureBuilder<List<ProductModel>>(
                  future: productsFuture,
                  builder: (_, snap) {
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final q = query.trim().toLowerCase();
                    final products = snap.data!.where((p) {
                      if (q.isEmpty) return true;
                      return p.name.toLowerCase().contains(q) ||
                          p.sku.toLowerCase().contains(q) ||
                          p.barcode.toLowerCase().contains(q);
                    }).toList();

                    if (products.isEmpty) {
                      return const Center(
                        child: Text('No matching products found.'),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: products.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final p = products[i];
                        return AppCard(
                          onTap: () => Navigator.of(ctx).pop(p),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.name,
                                      style: AppTypography.bodyMedium.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'SKU: ${p.sku} · Stock: ${p.effectiveStock.toStringAsFixed(0)} ${p.unitName}',
                                      style: AppTypography.caption,
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (p.hasVariants)
                                          const AttributeBadge.variant(),
                                        if (p.batchTracking)
                                          const AttributeBadge.batch(),
                                        if (p.serialTracking)
                                          const AttributeBadge.serialTracked(),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '₹${p.costPrice.toStringAsFixed(0)}',
                                style: AppTypography.monoBold,
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  if (selectedProduct == null || !context.mounted) return null;

  // Variant check
  ProductVariantModel? chosenVariant;
  if (selectedProduct.hasVariants) {
    if (selectedProduct.variants.isEmpty) {
      ToastService.info(
        'This product has variants enabled, but no variants are generated yet.',
      );
      return null;
    }
    chosenVariant = await _pickVariantSheet(context, selectedProduct);
    if (chosenVariant == null || !context.mounted) return null;
  }

  // Duplicate check unless batch/serial tracked
  if (!selectedProduct.batchTracking && !selectedProduct.serialTracking) {
    final duplicate = existingItems.any(
      (e) =>
          e.productId == selectedProduct.id && e.variantId == chosenVariant?.id,
    );
    if (duplicate) {
      ToastService.info(
        '${selectedProduct.name}${chosenVariant != null ? ' (${chosenVariant.displayName})' : ''} is already in the list.',
      );
      return null;
    }
  }

  final initialBuy = chosenVariant?.costPrice ?? selectedProduct.costPrice;
  final rawSp = chosenVariant?.sellingPrice ?? selectedProduct.sellingPrice;
  final mrp = chosenVariant?.mrp ?? selectedProduct.mrp;
  final initialSp = PurchaseCalculator.resolveInitialSellingPrice(rawSp, mrp);

  String? batchId;
  String? batchNum;
  bool batchReadOnly = false;
  DateTime? mfg;
  DateTime? exp;
  double resolvedBuy = initialBuy;
  double resolvedSp = initialSp;

  if (!isPoMode && selectedProduct.batchTracking) {
    final batchChoice = await _pickOrNewBatchSheet(
      context,
      product: selectedProduct,
      variantName: chosenVariant?.displayName,
    );
    if (batchChoice == null) return null;
    if (batchChoice.existingBatch != null) {
      final b = batchChoice.existingBatch!;
      batchId = b.id;
      batchNum = b.batchNumber;
      batchReadOnly = true;
      mfg = b.mfgDate;
      exp = b.expDate;
      if (b.costPrice > 0) resolvedBuy = b.costPrice;
    }
  }

  return PurchaseItemModel(
    id: 'row-${DateTime.now().microsecondsSinceEpoch}',
    productId: selectedProduct.id,
    variantId: chosenVariant?.id,
    name: selectedProduct.name,
    variantName: chosenVariant?.displayName,
    sku: chosenVariant?.sku ?? selectedProduct.sku,
    barcode: chosenVariant?.barcode ?? selectedProduct.barcode,
    category: selectedProduct.categoryName,
    unit: selectedProduct.unitName,
    quantity: 1,
    buyPrice: resolvedBuy,
    buyPriceIsDefault:
        resolvedBuy == 0 &&
        batchId == null &&
        (chosenVariant?.costPriceIsDefault ??
            selectedProduct.costPriceIsDefault),
    sellingPrice: resolvedSp,
    mrp: mrp,
    gstRate: selectedProduct.gstRate,
    batchTracking: selectedProduct.batchTracking,
    batchId: batchId,
    batchNumber: batchNum,
    batchReadOnly: batchReadOnly,
    mfgDate: mfg,
    expDate: exp,
    serialTracking: !isPoMode && selectedProduct.serialTracking,
    storageLocation: selectedProduct.location,
    reorderPoint: chosenVariant?.reorderPoint ?? selectedProduct.reorderPoint,
  );
}

Future<ProductVariantModel?> _pickVariantSheet(
  BuildContext context,
  ProductModel product,
) {
  return AppBottomSheet.show<ProductVariantModel>(
    context: context,
    title: 'Select Variant · ${product.name}',
    child: ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      itemCount: product.variants.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final v = product.variants[i];
        return AppCard(
          onTap: () => Navigator.of(ctx).pop(v),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.displayName, style: AppTypography.h4),
                    Text(
                      'SKU: ${v.sku} · In Stock: ${v.stock.toStringAsFixed(0)}',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              Text(
                'Buy ₹${v.costPrice.toStringAsFixed(0)}',
                style: AppTypography.monoBold,
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<({ProductBatchModel? existingBatch, bool createNew})?>
_pickOrNewBatchSheet(
  BuildContext context, {
  required ProductModel product,
  String? variantName,
}) {
  return AppBottomSheet.show<
    ({ProductBatchModel? existingBatch, bool createNew})
  >(
    context: context,
    title:
        'Select Batch · ${product.name}${variantName != null ? ' ($variantName)' : ''}',
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warningBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Pricing notice: Selling price & MRP updates apply across all batches, while storage location remains batch-specific.',
              style: AppTypography.caption.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(
              context,
            ).pop((existingBatch: null, createNew: true)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create New Batch'),
          ),
          const SizedBox(height: 14),
          if (product.batches.isNotEmpty) ...[
            Text('Existing Batches', style: AppTypography.label),
            const SizedBox(height: 8),
            ...product.batches.map((b) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  onTap: () => Navigator.of(
                    context,
                  ).pop((existingBatch: b, createNew: false)),
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(b.batchNumber, style: AppTypography.monoBold),
                            Text(
                              'Mfg: ${DateFormat('dd MMM yy').format(b.mfgDate)} · Exp: ${DateFormat('dd MMM yy').format(b.expDate)}',
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${b.currentQty.toStringAsFixed(0)} in stock',
                        style: AppTypography.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    ),
  );
}

/// Modal editor for a single purchase line item (Qty, Buy Price, Margin/SP, MRP, Batch, Serials).
Future<PurchaseItemModel?> editPurchaseLineSheet(
  BuildContext context, {
  required PurchaseItemModel item,
  bool isPoMode = false,
  bool clearDefaultBuyPrice = false,
}) {
  final qtyCtrl = TextEditingController(text: item.quantity.toStringAsFixed(0));
  final buyCtrl = TextEditingController(
    text: (clearDefaultBuyPrice && item.buyPrice == 0)
        ? ''
        : item.buyPrice.toStringAsFixed(2),
  );
  var showingBuyPriceDefault =
      clearDefaultBuyPrice && item.buyPriceIsDefault && item.buyPrice == 0;
  final gstText = item.gstRate == item.gstRate.roundToDouble()
      ? item.gstRate.toInt().toString()
      : item.gstRate.toString();
  final gstCtrl = TextEditingController(text: gstText);
  final mrpCtrl = TextEditingController(
    text: (item.mrp != null && item.mrp! > 0)
        ? item.mrp!.toStringAsFixed(2)
        : '',
  );
  final storageCtrl = TextEditingController(text: item.storageLocation ?? '');
  final batchCtrl = TextEditingController(text: item.batchNumber ?? '');
  final serialInputCtrl = TextEditingController();

  MarginInputMode marginMode = item.marginType;
  final sellingPriceCtrl = TextEditingController(
    text: item.sellingPrice > 0 ? item.sellingPrice.toStringAsFixed(2) : '',
  );
  final marginCtrl = TextEditingController(
    text: (item.marginValue != null && item.marginValue! > 0)
        ? item.marginValue!.toStringAsFixed(2)
        : '',
  );
  DateTime? mfg = item.mfgDate;
  DateTime? exp = item.expDate;
  final List<String> serials = List<String>.from(item.serialNumbers);
  String? errorMsg;

  return AppBottomSheet.show<PurchaseItemModel>(
    context: context,
    title: item.name,
    child: StatefulBuilder(
      builder: (ctx, setState) {
        double? parseDec(String raw) {
          final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
          if (cleaned.isEmpty) return null;
          return double.tryParse(cleaned);
        }

        double computeSpFromMargin(
          double buy,
          double gst,
          MarginInputMode mode,
          double margin,
        ) {
          if (mode == MarginInputMode.sellingPrice) return margin;
          if (buy <= 0 || margin <= 0) return 0.0;
          final baseCost = gst > 0 ? buy / (1.0 + gst / 100.0) : buy;
          final computedBase = mode == MarginInputMode.percent
              ? (margin < 100
                    ? baseCost / (1.0 - margin / 100.0)
                    : baseCost * (1.0 + margin / 100.0))
              : (baseCost + margin);
          final sp = computedBase * (1.0 + gst / 100.0);
          return (sp * 100).round() / 100.0;
        }

        final q = parseDec(qtyCtrl.text) ?? 0.0;
        final buyPreview = parseDec(buyCtrl.text) ?? 0.0;
        final gstPreview = parseDec(gstCtrl.text) ?? 0.0;
        final spInput = parseDec(sellingPriceCtrl.text) ?? 0.0;
        final marginInput = parseDec(marginCtrl.text) ?? 0.0;
        final computedPreviewSp = marginMode == MarginInputMode.sellingPrice
            ? spInput
            : computeSpFromMargin(
                buyPreview,
                gstPreview,
                marginMode,
                marginInput,
              );

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.variantName != null) ...[
                AttributeBadge.variant(label: 'Variant: ${item.variantName}'),
                const SizedBox(height: 10),
              ],
              if (errorMsg != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    errorMsg!,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Qty (${item.unit}) *',
                      controller: qtyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() => errorMsg = null),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Focus(
                      onFocusChange: (hasFocus) {
                        if (!hasFocus || !showingBuyPriceDefault) return;
                        showingBuyPriceDefault = false;
                        buyCtrl.clear();
                      },
                      child: AppTextField(
                        label: 'Buy Price *',
                        controller: buyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Tax GST %',
                      controller: gstCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppTextField(
                      label: 'MRP (Global)',
                      controller: mrpCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() => errorMsg = null),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Pricing & Margin Mode', style: AppTypography.label),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: MarginInputMode.values.map((m) {
                  return ChoiceChip(
                    label: Text(m.shortLabel),
                    selected: marginMode == m,
                    onSelected: (_) => setState(() {
                      if (marginMode != MarginInputMode.sellingPrice &&
                          m == MarginInputMode.sellingPrice &&
                          computedPreviewSp > 0) {
                        sellingPriceCtrl.text = computedPreviewSp
                            .toStringAsFixed(2);
                      }
                      marginMode = m;
                      errorMsg = null;
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              AppTextField(
                label: marginMode == MarginInputMode.sellingPrice
                    ? 'Sell Price (₹)'
                    : marginMode == MarginInputMode.percent
                    ? 'Margin (%)'
                    : 'Margin Amount (₹)',
                hint: marginMode == MarginInputMode.sellingPrice
                    ? 'Sell Price'
                    : 'Margin',
                controller: marginMode == MarginInputMode.sellingPrice
                    ? sellingPriceCtrl
                    : marginCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() => errorMsg = null),
              ),
              if (marginMode != MarginInputMode.sellingPrice &&
                  computedPreviewSp > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'Calculated Sell Price: ₹${computedPreviewSp.toStringAsFixed(2)}',
                  style: AppTypography.captionBold.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              AppTextField(
                label: 'Storage Location',
                hint: 'e.g. Rack A1',
                controller: storageCtrl,
              ),
              if (!isPoMode && item.batchTracking) ...[
                const Divider(height: 22),
                Text('Batch Details', style: AppTypography.h4),
                const SizedBox(height: 8),
                AppTextField(
                  label: 'Batch Number *',
                  controller: batchCtrl,
                  enabled: !item.batchReadOnly,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: item.batchReadOnly
                            ? null
                            : () async {
                                final d = await showDatePicker(
                                  context: ctx,
                                  initialDate: mfg ?? DateTime.now(),
                                  firstDate: DateTime(2015),
                                  lastDate: DateTime(2040),
                                );
                                if (d != null) setState(() => mfg = d);
                              },
                        icon: const Icon(
                          Icons.calendar_today_outlined,
                          size: 15,
                        ),
                        label: Text(
                          mfg != null
                              ? 'Mfg: ${DateFormat('dd/MM/yy').format(mfg!)}'
                              : 'Mfg Date',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: item.batchReadOnly
                            ? null
                            : () async {
                                final d = await showDatePicker(
                                  context: ctx,
                                  initialDate:
                                      exp ??
                                      DateTime.now().add(
                                        const Duration(days: 180),
                                      ),
                                  firstDate: DateTime(2015),
                                  lastDate: DateTime(2045),
                                );
                                if (d != null) setState(() => exp = d);
                              },
                        icon: const Icon(Icons.event_busy_outlined, size: 15),
                        label: Text(
                          exp != null
                              ? 'Exp: ${DateFormat('dd/MM/yy').format(exp!)}'
                              : 'Exp Date',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (!isPoMode && item.serialTracking) ...[
                const Divider(height: 22),
                Text(
                  'Serial Numbers (${serials.length} / ${q.toStringAsFixed(0)} required)',
                  style: AppTypography.h4,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        hint: 'Enter serial or comma-separated list',
                        controller: serialInputCtrl,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      text: 'Add',
                      onPressed: () {
                        final tokens = serialInputCtrl.text
                            .split(RegExp(r'[\n,\s]+'))
                            .map((s) => s.trim())
                            .where((s) => s.isNotEmpty);
                        setState(() {
                          for (final t in tokens) {
                            if (!serials.contains(t)) serials.add(t);
                          }
                          serialInputCtrl.clear();
                          errorMsg = null;
                        });
                      },
                    ),
                  ],
                ),
                if (serials.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: serials
                        .map(
                          (sn) => InputChip(
                            label: Text(sn, style: AppTypography.caption),
                            onDeleted: () => setState(() => serials.remove(sn)),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              AppButton(
                text: 'Save Item',
                isFullWidth: true,
                onPressed: () {
                  final buyVal = parseDec(buyCtrl.text) ?? 0.0;
                  final gstVal = parseDec(gstCtrl.text) ?? 0.0;
                  final parsedMrp = parseDec(mrpCtrl.text);
                  final parsedSp = parseDec(sellingPriceCtrl.text) ?? 0.0;
                  final parsedMargin = parseDec(marginCtrl.text) ?? 0.0;
                  if (q <= 0) {
                    setState(
                      () => errorMsg = 'Quantity must be greater than 0.',
                    );
                    return;
                  }
                  if (!isPoMode && item.batchTracking) {
                    if (batchCtrl.text.trim().isEmpty && item.batchId == null) {
                      setState(() => errorMsg = 'Batch number is required.');
                      return;
                    }
                    if (mfg != null && exp != null && exp!.isBefore(mfg!)) {
                      setState(
                        () => errorMsg =
                            'Expiry date cannot be earlier than manufacturing date.',
                      );
                      return;
                    }
                  }
                  if (!isPoMode &&
                      item.serialTracking &&
                      serials.length != q.round()) {
                    setState(
                      () =>
                          errorMsg = 'Enter exact ${q.round()} serial numbers.',
                    );
                    return;
                  }
                  final double nextSp =
                      marginMode == MarginInputMode.sellingPrice
                      ? parsedSp
                      : (() {
                          final calc = computeSpFromMargin(
                            buyVal,
                            gstVal,
                            marginMode,
                            parsedMargin,
                          );
                          return calc > 0 ? calc : item.sellingPrice;
                        })();
                  if (parsedMrp != null &&
                      parsedMrp > 0 &&
                      nextSp > parsedMrp) {
                    setState(
                      () => errorMsg =
                          'Selling price cannot exceed MRP (₹${parsedMrp.toStringAsFixed(2)}).',
                    );
                    return;
                  }

                  FocusManager.instance.primaryFocus?.unfocus();
                  Navigator.of(ctx).pop(
                    item.copyWith(
                      quantity: q,
                      buyPrice: buyVal,
                      gstRate: gstVal,
                      mrp: parsedMrp,
                      clearMrp: mrpCtrl.text.trim().isEmpty,
                      marginType: marginMode,
                      marginValue: marginMode == MarginInputMode.sellingPrice
                          ? null
                          : parsedMargin,
                      clearMarginValue:
                          marginMode == MarginInputMode.sellingPrice,
                      sellingPrice: nextSp,
                      storageLocation: storageCtrl.text.trim().isEmpty
                          ? null
                          : storageCtrl.text.trim(),
                      batchNumber: batchCtrl.text.trim().isEmpty
                          ? null
                          : batchCtrl.text.trim(),
                      mfgDate: mfg,
                      expDate: exp,
                      serialNumbers: serials,
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}
