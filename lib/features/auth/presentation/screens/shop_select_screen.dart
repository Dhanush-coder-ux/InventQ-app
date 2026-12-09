import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../controllers/auth_controller.dart';

class ShopSelectScreen extends ConsumerStatefulWidget {
  const ShopSelectScreen({super.key});

  @override
  ConsumerState<ShopSelectScreen> createState() => _ShopSelectScreenState();
}

class _ShopSelectScreenState extends ConsumerState<ShopSelectScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final shops = authState.availableShops;
    final currentShop = authState.currentShop;
    final q = _query.trim().toLowerCase();

    final filteredShops = shops.where((s) {
      if (q.isEmpty) return true;
      return '${s.name} ${s.category ?? ''} ${s.city ?? ''} ${s.state ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Select Store'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Sign Out',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).logout();
              if (!context.mounted) return;
              context.go('/login');
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/create-shop'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_business_outlined),
        label: const Text('Add Store'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          // Merchant Header Summary
          AppCard(
            backgroundColor: AppColors.primaryLighter,
            borderColor: AppColors.primaryLight,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.primary,
                  child: Text(
                    (authState.user?.name.isNotEmpty == true ? authState.user!.name[0] : 'M')
                        .toUpperCase(),
                    style: AppTypography.h4.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        authState.user?.name ?? 'Merchant Account',
                        style: AppTypography.h4.copyWith(color: AppColors.primaryDark),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        authState.user?.email ?? 'Choose a branch to open counter Billing',
                        style: AppTypography.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                AppBadge(
                  label: '${shops.length} Outlets',
                  type: AppBadgeType.success,
                  showDot: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          AppSearchBar(
            hint: 'Search stores by name, category or city...',
            onChanged: (val) => setState(() => _query = val),
            onClear: () => setState(() => _query = ''),
          ),
          const SizedBox(height: AppSpacing.md),

          if (filteredShops.isEmpty)
            AppEmptyState(
              icon: Icons.storefront_outlined,
              title: 'No matching storefronts',
              description: 'Try another search keyword or open a new retail branch.',
              actionText: q.isEmpty ? 'Open a New Store' : 'Clear Search',
              onActionPressed: () {
                if (q.isEmpty) {
                  context.push('/create-shop');
                } else {
                  setState(() => _query = '');
                }
              },
            )
          else
            ...List.generate(filteredShops.length, (idx) {
              final shop = filteredShops[idx];
              final isSelected = shop.id == currentShop?.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppCard(
                  borderColor: isSelected ? AppColors.primary : AppColors.border,
                  onTap: () async {
                    await ref.read(authControllerProvider.notifier).switchShop(shop);
                    if (!context.mounted) return;
                    context.go('/');
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.primaryLighter,
                              borderRadius: BorderRadius.circular(AppRadii.md),
                            ),
                            child: const Icon(Icons.store_rounded, color: AppColors.primaryDark),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shop.name,
                                  style: AppTypography.h4,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    if ((shop.category ?? '').trim().isNotEmpty)
                                      shop.category!.trim()
                                    else
                                      'General Retail',
                                    if ((shop.city ?? '').trim().isNotEmpty)
                                      shop.city!.trim(),
                                    if ((shop.state ?? '').trim().isNotEmpty)
                                      shop.state!.trim(),
                                  ].join(' · '),
                                  style: AppTypography.caption,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (isSelected)
                            const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 22),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          AppBadge(
                            label: 'Outlet #${idx + 1}',
                            type: AppBadgeType.info,
                            showDot: false,
                          ),
                          AppBadge(
                            label: shop.visibleOnline ? 'Digital Store Live' : 'Counter Billing Ready',
                            type: shop.visibleOnline ? AppBadgeType.success : AppBadgeType.neutral,
                          ),
                          if (shop.gstin != null && shop.gstin!.isNotEmpty)
                            AppBadge(
                              label: 'GST: ${shop.gstin}',
                              type: AppBadgeType.neutral,
                              showDot: false,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: AppSpacing.sm),
          AppCard(
            onTap: () => context.push('/create-shop'),
            borderColor: AppColors.primaryLight,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLighter,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  child: const Icon(Icons.add_rounded, color: AppColors.primary),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Open a New Store', style: AppTypography.h4),
                      Text(
                        'Launch a new branch with Billing and online catalog',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
