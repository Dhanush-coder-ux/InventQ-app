import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../data/models/dashboard_models.dart';
import '../../data/providers/dashboard_provider.dart';

class PeriodFilterBar extends ConsumerWidget {
  const PeriodFilterBar({super.key});

  Future<void> _pickCustomRange(BuildContext context, WidgetRef ref) async {
    final existing = ref.read(dashboardCustomRangeProvider);
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: existing ??
          DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: now,
          ),
    );
    if (picked != null) {
      ref.read(dashboardControllerProvider.notifier).setCustomRange(picked);
    }
  }

  Future<void> _openSupplierFilter(
    BuildContext context,
    WidgetRef ref,
    List<DashboardSupplierOption> suppliers,
    String? selectedId,
  ) {
    return AppBottomSheet.show(
      context: context,
      title: 'Filter by Supplier',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.clear_all_rounded),
            title: const Text('All Suppliers'),
            trailing: selectedId == null
                ? const Icon(Icons.check_circle, color: AppColors.primary)
                : null,
            onTap: () {
              ref.read(dashboardControllerProvider.notifier).setSupplierId(null);
              Navigator.of(context).pop();
            },
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: suppliers.length,
              itemBuilder: (ctx, i) {
                final s = suppliers[i];
                final isSelected = s.id == selectedId;
                return ListTile(
                  leading: const Icon(Icons.local_shipping_outlined, size: 20),
                  title: Text(s.name),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle, color: AppColors.primary)
                      : null,
                  onTap: () {
                    ref
                        .read(dashboardControllerProvider.notifier)
                        .setSupplierId(s.id);
                    Navigator.of(ctx).pop();
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentPeriod = ref.watch(dashboardPeriodProvider);
    final customRange = ref.watch(dashboardCustomRangeProvider);
    final selectedSupplierId = ref.watch(dashboardSupplierIdProvider);
    final dashData = ref.watch(dashboardControllerProvider).valueOrNull;
    final isGstRegistered = dashData?.kpis.isGstRegistered ?? true;
    final suppliers = dashData?.supplierOptions ?? const <DashboardSupplierOption>[];
    final selectedSupplierName = suppliers
        .where((s) => s.id == selectedSupplierId)
        .map((s) => s.name)
        .firstOrNull;

    final subtitleText = currentPeriod == DashboardPeriod.custom && customRange != null
        ? '${DateFormat('dd MMM').format(customRange.start)} - ${DateFormat('dd MMM yyyy').format(customRange.end)}'
        : currentPeriod.subtitle;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      color: AppColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: DashboardPeriod.values
                    .where((p) => p != DashboardPeriod.week)
                    .map((period) {
                  final isSelected = period == currentPeriod;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: InkWell(
                      onTap: () {
                        if (period == DashboardPeriod.custom) {
                          _pickCustomRange(context, ref);
                        } else if (!isSelected) {
                          ref
                              .read(dashboardControllerProvider.notifier)
                              .setPeriod(period);
                        }
                      },
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 12,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: AppColors.primary.withAlpha(50),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  )
                                ]
                              : null,
                        ),
                        child: Text(
                          period.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: isSelected
                              ? AppTypography.buttonSmall.copyWith(color: Colors.white)
                              : AppTypography.captionBold
                                  .copyWith(color: AppColors.textSecondary),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    subtitleText,
                    style: AppTypography.caption.copyWith(color: AppColors.textTertiary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (suppliers.isNotEmpty)
                        InkWell(
                          onTap: () => _openSupplierFilter(
                            context,
                            ref,
                            suppliers,
                            selectedSupplierId,
                          ),
                          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: selectedSupplierId != null
                                  ? AppColors.chipSelectedBg
                                  : AppColors.chipUnselectedBg,
                              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                              border: Border.all(
                                color: selectedSupplierId != null
                                    ? AppColors.chipSelectedBorder
                                    : AppColors.chipUnselectedBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.local_shipping_outlined,
                                  size: 12,
                                  color: selectedSupplierId != null
                                      ? AppColors.chipSelectedPrimary
                                      : AppColors.chipUnselectedIcon,
                                ),
                                const SizedBox(width: 4),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 110),
                                  child: Text(
                                    selectedSupplierName ?? 'All Suppliers',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.captionBold.copyWith(
                                      fontSize: 10.5,
                                      color: selectedSupplierId != null
                                          ? AppColors.chipSelectedText
                                          : AppColors.chipUnselectedText,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 14,
                                  color: selectedSupplierId != null
                                      ? AppColors.chipSelectedPrimary
                                      : AppColors.chipUnselectedIcon,
                                ),
                              ],
                            ),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: isGstRegistered
                              ? AttributeLabelColors.gst.background
                              : StockStatusColors.lowStock.background,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isGstRegistered
                                ? AttributeLabelColors.gst.border
                                : StockStatusColors.lowStock.border,
                          ),
                        ),
                        child: Text(
                          isGstRegistered ? 'GST Registered' : 'Non-GST',
                          style: AppTypography.captionBold.copyWith(
                            color: isGstRegistered
                                ? AttributeLabelColors.gst.text
                                : StockStatusColors.lowStock.text,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
