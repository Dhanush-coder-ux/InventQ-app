import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../products/presentation/controllers/product_controller.dart';
import '../../data/models/digital_store_model.dart';
import '../../data/providers/digital_store_providers.dart';

class StoreProductsTab extends ConsumerStatefulWidget {
  const StoreProductsTab({super.key});

  @override
  ConsumerState<StoreProductsTab> createState() => _StoreProductsTabState();
}

class _StoreProductsTabState extends ConsumerState<StoreProductsTab> {
  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};
  String _selectedCategory = 'All';

  Future<void> _openProductOverrideSheet(
    BuildContext context,
    StoreCatalogEntry entry,
  ) async {
    final p = entry.product;
    final initialPrice = entry.override.onlineSellingPrice ?? p.onlineSellingPrice;
    final priceCtrl = TextEditingController(
      text: initialPrice != null ? initialPrice.toStringAsFixed(0) : '',
    );
    var onlineDiscType = entry.override.onlineDiscountType.toUpperCase() == 'AMOUNT'
        ? 'AMOUNT'
        : 'PERCENT';
    final onlineDiscCtrl = TextEditingController(
      text: entry.override.onlineDiscountValue != null &&
              entry.override.onlineDiscountValue! > 0
          ? entry.override.onlineDiscountValue!.toStringAsFixed(
              entry.override.onlineDiscountValue! ==
                      entry.override.onlineDiscountValue!.roundToDouble()
                  ? 0
                  : 2,
            )
          : '',
    );
    final descCtrl = TextEditingController(
      text: entry.override.description ?? p.description ?? '',
    );
    final detailCtrls = <({
      String id,
      TextEditingController title,
      TextEditingController content,
    })>[
      for (final d in entry.override.additionalDetails.take(3))
        (
          id: d.id,
          title: TextEditingController(text: d.title),
          content: TextEditingController(text: d.content),
        ),
    ];
    var selectedPolicy = entry.override.returnPolicyOverride;
    var isSaving = false;

    try {
      await AppBottomSheet.show(
        context: context,
        title: 'Online Listing: ${p.name}',
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Store Price: ${_inr.format(p.sellingPrice)}  ·  SKU: ${p.sku}',
                    style: AppTypography.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Custom Online Price (₹)', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  TextField(
                    controller: priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setSheetState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Leave blank to use Store Price (${p.sellingPrice.toStringAsFixed(0)})',
                      prefixText: '₹ ',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Online Discount (Optional)', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('%'),
                        selected: onlineDiscType == 'PERCENT',
                        onSelected: (_) =>
                            setSheetState(() => onlineDiscType = 'PERCENT'),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('₹'),
                        selected: onlineDiscType == 'AMOUNT',
                        onSelected: (_) =>
                            setSheetState(() => onlineDiscType = 'AMOUNT'),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: onlineDiscCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            hintText: onlineDiscType == 'PERCENT'
                                ? '0 – 100'
                                : 'Amount in ₹',
                            prefixText:
                                onlineDiscType == 'AMOUNT' ? '₹ ' : null,
                            suffixText:
                                onlineDiscType == 'PERCENT' ? '%' : null,
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Builder(
                    builder: (_) {
                      final rawBase = double.tryParse(priceCtrl.text.trim());
                      final rawDisc = double.tryParse(onlineDiscCtrl.text.trim());
                      final preview = ProductOnlineOverride(
                        onlineSellingPrice:
                            (rawBase != null && rawBase > 0) ? rawBase : null,
                        onlineDiscountType: onlineDiscType,
                        onlineDiscountValue:
                            (rawDisc != null && rawDisc > 0) ? rawDisc : null,
                      ).effectivePrice(p.sellingPrice);
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Effective Online Price: ${_inr.format(preview)}',
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Online Product Description', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Describe highlights shown to online buyers...',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Additional Highlights (${detailCtrls.length}/3)', style: AppTypography.label),
                      if (detailCtrls.length < 3)
                        TextButton.icon(
                          onPressed: () {
                            setSheetState(() {
                              detailCtrls.add((
                                id: 'detail-${DateTime.now().microsecondsSinceEpoch}',
                                title: TextEditingController(),
                                content: TextEditingController(),
                              ));
                            });
                          },
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Add Section'),
                        ),
                    ],
                  ),
                  for (var i = 0; i < detailCtrls.length; i++) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: detailCtrls[i].title,
                                  decoration: const InputDecoration(
                                    labelText: 'Heading',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                                onPressed: () {
                                  setSheetState(() {
                                    final removed = detailCtrls.removeAt(i);
                                    removed.title.dispose();
                                    removed.content.dispose();
                                  });
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: detailCtrls[i].content,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Details',
                              isDense: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  Text('Return Policy Override', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  RadioGroup<ReturnPolicyPreset?>(
                    groupValue: selectedPolicy,
                    onChanged: (val) => setSheetState(() => selectedPolicy = val),
                    child: Column(
                      children: [
                        RadioListTile<ReturnPolicyPreset?>(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Inherit Store Default Policy'),
                          value: null,
                        ),
                        ...ReturnPolicyPreset.values.map(
                          (preset) => RadioListTile<ReturnPolicyPreset?>(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: Text(preset.title),
                            subtitle: Text(preset.subtitle, style: AppTypography.caption),
                            value: preset,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    text: 'Save Online Settings',
                    isFullWidth: true,
                    isLoading: isSaving,
                    onPressed: () async {
                      setSheetState(() => isSaving = true);
                      try {
                        final parsed = double.tryParse(priceCtrl.text.trim());
                        final parsedDisc =
                            double.tryParse(onlineDiscCtrl.text.trim());
                        final details = detailCtrls
                            .where(
                              (c) => c.title.text.trim().isNotEmpty || c.content.text.trim().isNotEmpty,
                            )
                            .map(
                              (c) => StoreAdditionalDetail(
                                id: c.id,
                                title: c.title.text.trim(),
                                content: c.content.text.trim(),
                              ),
                            )
                            .toList();
                        await ref.read(digitalStoreRepositoryProvider).updateProductOverride(
                              p.id,
                              ProductOnlineOverride(
                                onlineSellingPrice: (parsed != null && parsed > 0) ? parsed : null,
                                onlineDiscountType: onlineDiscType,
                                onlineDiscountValue:
                                    (parsedDisc != null && parsedDisc >= 0)
                                        ? parsedDisc
                                        : null,
                                returnPolicyOverride: selectedPolicy,
                                description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
                                additionalDetails: details,
                                visibleOnline: p.visibleOnline,
                              ),
                            );
                        ref.invalidate(productsListProvider);
                        ref.read(digitalStoreVersionProvider.notifier).state++;
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                      } catch (e) {
                        setSheetState(() => isSaving = false);
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text('Failed to update product: $e'), backgroundColor: AppColors.error),
                        );
                      }
                    },
                  ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      priceCtrl.dispose();
      onlineDiscCtrl.dispose();
      descCtrl.dispose();
      for (final c in detailCtrls) {
        c.title.dispose();
        c.content.dispose();
      }
    }
  }

  Future<void> _openVisibilitySelectorSheet(
    BuildContext context,
    StoreCatalogEntry entry,
    bool targetVisible,
  ) async {
    final p = entry.product;
    final hasVarList = p.variants.isNotEmpty;
    final anyVarOnline = p.variants.any((v) => v.visibleOnline);

    final varStates = <Map<String, dynamic>>[
      for (final v in p.variants)
        <String, dynamic>{
          'id': v.id,
          'name': v.displayName,
          'stock': v.stock,
          'selected': targetVisible
              ? (anyVarOnline ? v.visibleOnline : (!p.trackStock || v.stock > 0))
              : v.visibleOnline,
          'batches': <Map<String, dynamic>>[
            for (final b in v.batches)
              <String, dynamic>{
                'name': b.batchNumber,
                'stock': b.currentQty,
                'selected': v.onlineBatches.isNotEmpty
                    ? v.onlineBatches.contains(b.batchNumber)
                    : (targetVisible
                          ? (anyVarOnline
                                ? v.visibleOnline
                                : (!p.trackStock || v.stock > 0))
                          : v.visibleOnline),
              },
          ],
        },
    ];
    final prodBatchStates = <Map<String, dynamic>>[
      for (final b in p.batches)
        <String, dynamic>{
          'name': b.batchNumber,
          'stock': b.currentQty,
          'selected': p.onlineBatches.isNotEmpty
              ? p.onlineBatches.contains(b.batchNumber)
              : (targetVisible ? true : p.visibleOnline),
        },
    ];
    var saving = false;

    await AppBottomSheet.show(
      context: context,
      title: 'Choose ${hasVarList ? "Variants" : "Batches"} for Online Store',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(p.name, style: AppTypography.bodySmall),
                const SizedBox(height: AppSpacing.md),
                if (hasVarList)
                  for (var vi = 0; vi < varStates.length; vi++) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: varStates[vi]['selected'] == true
                            ? AppColors.primaryLighter
                            : Colors.white,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(
                          color: varStates[vi]['selected'] == true
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: varStates[vi]['selected'] == true,
                            title: Text(
                              '${varStates[vi]['name']}',
                              style: AppTypography.bodySmall.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              'Stock: ${(varStates[vi]['stock'] as double).toStringAsFixed(0)} ${p.unitName}',
                              style: AppTypography.caption,
                            ),
                            onChanged: (val) {
                              setSheetState(() {
                                final next = val == true;
                                varStates[vi]['selected'] = next;
                                for (final b in (varStates[vi]['batches']
                                    as List<Map<String, dynamic>>)) {
                                  b['selected'] = next;
                                }
                              });
                            },
                          ),
                          if ((varStates[vi]['batches'] as List).isNotEmpty)
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final b in (varStates[vi]['batches']
                                    as List<Map<String, dynamic>>))
                                  FilterChip(
                                    label: Text(
                                      '${b['name']}: ${(b['stock'] as double).toStringAsFixed(0)}',
                                      style: AppTypography.caption,
                                    ),
                                    selected: b['selected'] == true,
                                    onSelected: (val) {
                                      setSheetState(() {
                                        b['selected'] = val;
                                        varStates[vi]['selected'] =
                                            (varStates[vi]['batches']
                                                    as List<Map<String, dynamic>>)
                                                .any((bi) => bi['selected'] == true);
                                      });
                                    },
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ]
                else
                  for (var bi = 0; bi < prodBatchStates.length; bi++)
                    CheckboxListTile(
                      value: prodBatchStates[bi]['selected'] == true,
                      title: Text(
                        '${prodBatchStates[bi]['name']}',
                        style: AppTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        'Stock: ${(prodBatchStates[bi]['stock'] as double).toStringAsFixed(0)} ${p.unitName}',
                        style: AppTypography.caption,
                      ),
                      onChanged: (val) => setSheetState(
                        () => prodBatchStates[bi]['selected'] = val == true,
                      ),
                    ),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  text: saving ? 'Saving...' : 'Apply Visibility',
                  isFullWidth: true,
                  isLoading: saving,
                  onPressed: () async {
                    setSheetState(() => saving = true);
                    try {
                      final repo = ref.read(digitalStoreRepositoryProvider);
                      if (hasVarList) {
                        await repo.updateProductOnlineSelection(
                          productId: p.id,
                          variants: [
                            for (final vs in varStates)
                              <String, dynamic>{
                                'id': vs['id'],
                                'is_online': vs['selected'] == true,
                                'online_batches': [
                                  for (final b in (vs['batches']
                                      as List<Map<String, dynamic>>))
                                    if (b['selected'] == true) b['name'],
                                ],
                              },
                          ],
                        );
                      } else {
                        final selectedBatches = [
                          for (final b in prodBatchStates)
                            if (b['selected'] == true) b['name'].toString(),
                        ];
                        await repo.updateProductOnlineSelection(
                          productId: p.id,
                          isOnline: selectedBatches.isNotEmpty,
                          onlineBatches: selectedBatches,
                        );
                      }
                      ref.invalidate(productsListProvider);
                      ref.read(digitalStoreVersionProvider.notifier).state++;
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                    } catch (e) {
                      setSheetState(() => saving = false);
                      if (!ctx.mounted) return;
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text('Failed to update visibility: $e'),
                          backgroundColor: AppColors.error,
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _runBulkToggle(bool visible) async {
    if (_selectedIds.isEmpty) return;
    if (_selectedIds.length == 1) {
      final singleId = _selectedIds.first;
      final entries = ref.read(storeCatalogEntriesProvider).valueOrNull ?? const [];
      final match = entries.cast<StoreCatalogEntry?>().firstWhere(
            (e) => e?.product.id == singleId,
            orElse: () => null,
          );
      if (match != null &&
          (match.product.variants.isNotEmpty ||
              match.product.batches.isNotEmpty)) {
        if (visible && match.product.imageUrls.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Add at least one product image before publishing "${match.product.name}" online.',
              ),
              backgroundColor: AppColors.warning,
            ),
          );
          return;
        }
        await _openVisibilitySelectorSheet(context, match, visible);
        if (!mounted) return;
        setState(() {
          _selectedIds.clear();
          _selectionMode = false;
        });
        return;
      }
    }
    try {
      final result = await ref
          .read(digitalStoreRepositoryProvider)
          .bulkToggleProductVisibility(_selectedIds.toList(), visible);
      ref.invalidate(productsListProvider);
      ref.read(digitalStoreVersionProvider.notifier).state++;
      if (!mounted) return;
      setState(() {
        _selectedIds.clear();
        _selectionMode = false;
      });
      final skippedNote = result.skippedNoImage > 0
          ? ' (${result.skippedNoImage} skipped: image required)'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${result.updated} products updated$skippedNote'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bulk update failed: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(storeProductFilterProvider);
    final entriesAsync = ref.watch(storeCatalogEntriesProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(productsListProvider);
        ref.read(digitalStoreVersionProvider.notifier).state++;
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
        children: [
          AppSearchBar(
            hint: 'Search online products, SKU, category...',
            onChanged: (val) => ref.read(storeProductSearchProvider.notifier).state = val,
            onClear: () => ref.read(storeProductSearchProvider.notifier).state = '',
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _chip('All Products', filter == StoreProductVisibilityFilter.all, () {
                        ref.read(storeProductFilterProvider.notifier).state =
                            StoreProductVisibilityFilter.all;
                      }),
                      const SizedBox(width: AppSpacing.xs),
                      _chip('Visible Online', filter == StoreProductVisibilityFilter.visibleOnly, () {
                        ref.read(storeProductFilterProvider.notifier).state =
                            StoreProductVisibilityFilter.visibleOnly;
                      }),
                      const SizedBox(width: AppSpacing.xs),
                      _chip('Hidden', filter == StoreProductVisibilityFilter.hiddenOnly, () {
                        ref.read(storeProductFilterProvider.notifier).state =
                            StoreProductVisibilityFilter.hiddenOnly;
                      }),
                    ],
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _selectionMode = !_selectionMode;
                    if (!_selectionMode) _selectedIds.clear();
                  });
                },
                icon: Icon(
                  _selectionMode ? Icons.close_rounded : Icons.checklist_rounded,
                  size: 16,
                ),
                label: Text(_selectionMode ? 'Cancel' : 'Bulk'),
              ),
            ],
          ),
          if (_selectionMode && _selectedIds.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primaryLighter,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.primaryLight),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_selectedIds.length} selected',
                      style: AppTypography.captionBold.copyWith(color: AppColors.primaryDark),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _runBulkToggle(true),
                    child: const Text('Publish'),
                  ),
                  TextButton(
                    onPressed: () => _runBulkToggle(false),
                    style: TextButton.styleFrom(foregroundColor: AppColors.warning),
                    child: const Text('Hide'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          entriesAsync.when(
            data: (entries) {
              final categories = <String>{
                'All',
                ...entries
                    .map((e) => e.product.categoryName.trim())
                    .where((c) => c.isNotEmpty),
              };
              final visibleEntries = _selectedCategory == 'All'
                  ? entries
                  : entries
                      .where((e) => e.product.categoryName.trim() == _selectedCategory)
                      .toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (categories.length > 2) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: categories
                            .map(
                              (cat) => Padding(
                                padding: const EdgeInsets.only(right: AppSpacing.xs),
                                child: _chip(cat, _selectedCategory == cat, () {
                                  setState(() => _selectedCategory = cat);
                                }),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  if (visibleEntries.isEmpty)
                    const AppEmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'No matching products',
                      description: 'Adjust your search or visibility filter to inspect catalog items.',
                    )
                  else
                    Column(
                      children: visibleEntries.map((entry) => _buildProductCard(context, entry)).toList(),
                    ),
                ],
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Text('Error loading catalog: $e'),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildProductCard(BuildContext context, StoreCatalogEntry entry) {
    final p = entry.product;
    final onlinePrice = entry.override.onlineSellingPrice ?? p.onlineSellingPrice ?? p.sellingPrice;
    final policyOverride = entry.override.returnPolicyOverride;
    final hasImage = p.imageUrls.isNotEmpty;
    final isSelected = _selectedIds.contains(p.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Opacity(
        opacity: p.visibleOnline ? 1.0 : 0.72,
        child: AppCard(
          borderColor: isSelected ? AppColors.primary : AppColors.border,
          onTap: () {
            if (_selectionMode) {
              setState(() {
                if (isSelected) {
                  _selectedIds.remove(p.id);
                } else {
                  _selectedIds.add(p.id);
                }
              });
              return;
            }
            _openProductOverrideSheet(context, entry);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (_selectionMode)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xs),
                      child: Checkbox(
                        value: isSelected,
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _selectedIds.add(p.id);
                            } else {
                              _selectedIds.remove(p.id);
                            }
                          });
                        },
                      ),
                    ),
                  Container(
                    width: 44,
                    height: 44,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: p.visibleOnline ? AppColors.primaryLighter : AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    child: hasImage
                        ? Image.network(
                            p.imageUrls.first,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              p.visibleOnline
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 19,
                              color: p.visibleOnline ? AppColors.primary : AppColors.textMuted,
                            ),
                          )
                        : Icon(
                            p.visibleOnline
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 19,
                            color: p.visibleOnline ? AppColors.primary : AppColors.textMuted,
                          ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: AppTypography.h4,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_inr.format(onlinePrice)} · ${p.categoryName}',
                          style: AppTypography.bodySmall.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Switch.adaptive(
                        value: p.visibleOnline,
                        activeTrackColor: AppColors.primary,
                        onChanged: (_) async {
                          if (!p.visibleOnline && !hasImage) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Add at least one product image before publishing "${p.name}" online.',
                                ),
                                backgroundColor: AppColors.warning,
                              ),
                            );
                            return;
                          }
                          if (p.variants.isNotEmpty || p.batches.isNotEmpty) {
                            await _openVisibilitySelectorSheet(
                              context,
                              entry,
                              !p.visibleOnline,
                            );
                            return;
                          }
                          try {
                            await ref
                                .read(digitalStoreRepositoryProvider)
                                .toggleProductOnlineVisibility(p.id);
                            ref.invalidate(productsListProvider);
                            ref.read(digitalStoreVersionProvider.notifier).state++;
                          } catch (e) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(e.toString()),
                                backgroundColor: AppColors.error,
                              ),
                            );
                          }
                        },
                      ),
                      Text(
                        p.visibleOnline ? 'Visible' : 'Hidden',
                        style: AppTypography.caption.copyWith(
                          color: p.visibleOnline ? AppColors.primary : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusBadge.digitalStore(isListed: p.visibleOnline, compact: true),
                  StockStatusBadge(
                    state: !p.trackStock
                        ? SemanticStockState.notTracked
                        : (p.isOutOfStock
                            ? SemanticStockState.outOfStock
                            : (p.isLowStock
                                ? SemanticStockState.lowStock
                                : SemanticStockState.inStock)),
                    label: p.trackStock
                        ? '${p.effectiveStock.toStringAsFixed(0)} ${p.unitName}'
                        : 'Not tracked',
                    compact: true,
                  ),
                  if (!hasImage)
                    const StatusBadge(
                      label: 'No Image',
                      style: StockStatusColors.lowStock,
                      compact: true,
                      showDot: false,
                    ),
                  if (policyOverride != null)
                    StatusBadge(
                      label: policyOverride.title,
                      style: DigitalStoreStatusColors.onStore,
                      compact: true,
                      showDot: false,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
