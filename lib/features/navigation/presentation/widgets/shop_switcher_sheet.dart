import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

class ShopSwitcherSheet extends ConsumerWidget {
  const ShopSwitcherSheet({super.key});

  static Future<void> show(BuildContext context) {
    return AppBottomSheet.show(
      context: context,
      title: 'Switch Store',
      child: const ShopSwitcherSheet(),
    );
  }

  static String _formatShopSubtitle(String? category, String? city) {
    final cleanCat = (category ?? '').trim();
    final cleanCity = (city ?? '').trim();
    final parts = <String>[
      if (cleanCat.isNotEmpty && cleanCat.toLowerCase() != 'null') cleanCat,
      if (cleanCity.isNotEmpty && cleanCity.toLowerCase() != 'null') cleanCity,
    ];
    return parts.isEmpty ? 'Active retail store' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final currentShop = authState.currentShop;
    final shops = authState.availableShops;

    return Material(
      color: Colors.white,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: shops.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final shop = shops[index];
                final isSelected = shop.id == currentShop?.id;
                final subtitle = _formatShopSubtitle(shop.category, shop.city);

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primaryLight : AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(
                        color: isSelected ? AppColors.primary : AppColors.border,
                      ),
                    ),
                    child: Icon(
                      Icons.storefront_rounded,
                      color: isSelected ? AppColors.primary : AppColors.textSecondary,
                    ),
                  ),
                  title: Text(
                    shop.name,
                    style: AppTypography.bodyMedium.copyWith(
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? AppColors.primaryDark : AppColors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    subtitle,
                    style: AppTypography.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 22)
                      : null,
                  onTap: () async {
                    await ref.read(authControllerProvider.notifier).switchShop(shop);
                    if (!context.mounted) return;
                    Navigator.of(context).pop();
                  },
                );
              },
            ),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
            leading: const Icon(Icons.add_business_outlined, color: AppColors.primary),
            title: Text(
              'Open a New Store',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: () {
              Navigator.of(context).pop();
              context.push('/create-shop');
            },
          ),
        ],
      ),
    );
  }
}
