import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class SubscriptionPlansScreen extends ConsumerStatefulWidget {
  const SubscriptionPlansScreen({super.key});

  @override
  ConsumerState<SubscriptionPlansScreen> createState() => _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState extends ConsumerState<SubscriptionPlansScreen> {
  SubscriptionCycle _selectedCycle = SubscriptionCycle.annual;
  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  @override
  Widget build(BuildContext context) {
    final subAsync = ref.watch(subscriptionStateProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Plans & Billing')),
      body: subAsync.when(
        data: (sub) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // Active Plan Hero Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primaryDarker, AppColors.primaryDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(AppRadii.card),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppBadge(label: sub.status.label, type: AppBadgeType.success),
                      const SizedBox(width: 8),
                      if (sub.cancelAtPeriodEnd)
                        const AppBadge(
                          label: 'Ends at Renewal',
                          type: AppBadgeType.warning,
                          showDot: false,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(sub.planName, style: AppTypography.h2.copyWith(color: Colors.white)),
                  const SizedBox(height: 4),
                  Text(
                    'Next billing: ${DateFormat('dd MMM yyyy').format(sub.nextBillingDate)} (${sub.cycle.label})',
                    style: AppTypography.caption.copyWith(color: AppColors.primaryLight),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
                    ),
                    onPressed: () async {
                      await ref.read(settingsRepositoryProvider).toggleCancelRenewal();
                      ref.read(settingsDataVersionProvider.notifier).state++;
                    },
                    child: Text(
                      sub.cancelAtPeriodEnd ? 'Resume Auto-Renewal' : 'Cancel Auto-Renewal',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Plan Usage Meters
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Live Plan Usage', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.md),
                  _usageMeter('Team Members', sub.usage.currentUsers, sub.usage.maxUsers),
                  _usageMeter('Catalog SKUs', sub.usage.currentSkus, sub.usage.maxSkus),
                  _usageMeter('Store Locations', sub.usage.currentLocations, sub.usage.maxLocations),
                  _usageMeter(
                    'Digital Stores',
                    sub.usage.currentDigitalStores,
                    sub.usage.maxDigitalStores,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Billing Cycle Selector
            Text('Compare & Upgrade Plans', style: AppTypography.h4),
            const SizedBox(height: AppSpacing.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: SubscriptionCycle.values.map((c) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.label),
                      selected: _selectedCycle == c,
                      selectedColor: AppColors.primaryLighter,
                      onSelected: (_) => setState(() => _selectedCycle = c),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Available Plan Cards
            ...sub.availablePlans.map((plan) {
              final isCurrent = plan.id == sub.activePlanId;
              final price = plan.priceForCycle(_selectedCycle);
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppCard(
                  borderColor: isCurrent ? AppColors.primary : AppColors.border,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(plan.name, style: AppTypography.h3)),
                          if (plan.badge != null)
                            AppBadge(
                              label: plan.badge!,
                              type: AppBadgeType.warning,
                              showDot: false,
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(plan.tagline, style: AppTypography.caption),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        '${_inr.format(price)} / ${_selectedCycle.shortUnit}',
                        style: AppTypography.h2.copyWith(color: AppColors.primary),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ...plan.features.map(
                        (f) => Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_outline_rounded,
                                  size: 14, color: AppColors.success),
                              const SizedBox(width: 6),
                              Expanded(child: Text(f, style: AppTypography.bodySmall)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AppButton(
                        text: isCurrent ? 'Current Plan' : 'Select ${plan.name}',
                        isFullWidth: true,
                        variant: isCurrent ? AppButtonVariant.outline : AppButtonVariant.primary,
                        onPressed: isCurrent
                            ? null
                            : () async {
                                await ref
                                    .read(settingsRepositoryProvider)
                                    .switchPlan(plan.id, _selectedCycle);
                                ref.read(settingsDataVersionProvider.notifier).state++;
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Switched to ${plan.name}.'),
                                    backgroundColor: AppColors.success,
                                  ),
                                );
                              },
                      ),
                    ],
                  ),
                ),
              );
            }),

            const SizedBox(height: AppSpacing.md),
            Text('Payment History', style: AppTypography.h4),
            const SizedBox(height: AppSpacing.sm),
            ...sub.transactions.map(
              (tx) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tx.planName, style: AppTypography.h4),
                            Text(
                              '${tx.receiptNo} · ${DateFormat('dd MMM yyyy').format(tx.createdAt)}',
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(_inr.format(tx.amount), style: AppTypography.monoBold),
                          AppBadge(label: tx.status, type: AppBadgeType.success, showDot: false),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  Widget _usageMeter(String label, int current, int max) {
    final ratio = max <= 0 ? 0.0 : (current / max).clamp(0.0, 1.0);
    final barColor = ratio >= 1.0
        ? AppColors.error
        : ratio >= 0.8
            ? AppColors.warning
            : AppColors.success;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: AppTypography.bodySmall),
              Text('$current / $max', style: AppTypography.monoBold),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
            backgroundColor: AppColors.surfaceMuted,
            color: barColor,
          ),
        ],
      ),
    );
  }
}
