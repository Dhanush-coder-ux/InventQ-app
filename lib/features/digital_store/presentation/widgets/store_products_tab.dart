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
import '../../../products/data/models/product_model.dart';
import '../../../products/presentation/controllers/product_controller.dart';
import '../../data/models/digital_store_model.dart';
import '../../data/providers/digital_store_providers.dart';

class StoreProductsTab extends ConsumerWidget {
  const StoreProductsTab({super.key});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  Future<void> _openProductOverrideSheet(
    BuildContext context,
    WidgetRef ref,
    StoreCatalogEntry entry,
  ) async {
    final p = entry.product;
    final priceCtrl = TextEditingController(
      text: entry.override.onlineSellingPrice?.toStringAsFixed(0) ?? '',
    );
    var selectedPolicy = entry.override.returnPolicyOverride;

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
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: 'Leave blank to use Store Price (${p.sellingPrice.toStringAsFixed(0)})',
                    prefixText: '₹ ',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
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
                  onPressed: () {
                    final parsed = double.tryParse(priceCtrl.text.trim());
                    ref.read(digitalStoreRepositoryProvider).updateProductOverride(
                          p.id,
                          ProductOnlineOverride(
                            onlineSellingPrice: (parsed != null && parsed > 0) ? parsed : null,
                            returnPolicyOverride: selectedPolicy,
                          ),
                        );
                    ref.read(digitalStoreVersionProvider.notifier).state++;
                    Navigator.of(ctx).pop();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  AppBadgeType _stockBadgeType(ProductModel p) {
    if (!p.trackStock) return AppBadgeType.neutral;
    if (p.isOutOfStock) return AppBadgeType.error;
    if (p.isLowStock) return AppBadgeType.warning;
    return AppBadgeType.success;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(storeProductFilterProvider);
    final entriesAsync = ref.watch(storeCatalogEntriesProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      children: [
        AppSearchBar(
          hint: 'Search online products, SKU, category...',
          onChanged: (val) => ref.read(storeProductSearchProvider.notifier).state = val,
          onClear: () => ref.read(storeProductSearchProvider.notifier).state = '',
        ),
        const SizedBox(height: AppSpacing.sm),
        SingleChildScrollView(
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
        const SizedBox(height: AppSpacing.sm),
        entriesAsync.when(
          data: (entries) {
            if (entries.isEmpty) {
              return const AppEmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'No matching products',
                description: 'Adjust your search or visibility filter to inspect catalog items.',
              );
            }
            return Column(
              children: entries.map((entry) => _buildProductCard(context, ref, entry)).toList(),
            );
          },
          loading: () => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Text('Error loading catalog: $e'),
        ),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primaryLighter,
      labelStyle: AppTypography.captionBold.copyWith(
        color: selected ? AppColors.primaryDark : AppColors.textSecondary,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildProductCard(BuildContext context, WidgetRef ref, StoreCatalogEntry entry) {
    final p = entry.product;
    final onlinePrice = entry.override.onlineSellingPrice ?? p.sellingPrice;
    final policyOverride = entry.override.returnPolicyOverride;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Opacity(
        opacity: p.visibleOnline ? 1.0 : 0.72,
        child: AppCard(
          onTap: () => _openProductOverrideSheet(context, ref, entry),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: p.visibleOnline ? AppColors.primaryLighter : AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    child: Icon(
                      p.visibleOnline ? Icons.visibility_outlined : Icons.visibility_off_outlined,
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
                          await ref
                              .read(digitalStoreRepositoryProvider)
                              .toggleProductOnlineVisibility(p.id);
                          ref.invalidate(productsListProvider);
                          ref.read(digitalStoreVersionProvider.notifier).state++;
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
                children: [
                  AppBadge(
                    label: p.trackStock
                        ? '${p.effectiveStock.toStringAsFixed(0)} ${p.unitName}'
                        : 'Untracked',
                    type: _stockBadgeType(p),
                  ),
                  if (policyOverride != null)
                    AppBadge(
                      label: policyOverride.title,
                      type: AppBadgeType.info,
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
