import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../employees/data/models/role_permission_model.dart';
import '../../../employees/data/providers/employee_providers.dart';

class MoreNavigationSheet extends ConsumerWidget {
  const MoreNavigationSheet({super.key});

  static Future<void> show(BuildContext context) {
    return AppBottomSheet.show(
      context: context,
      title: 'All Modules',
      child: const MoreNavigationSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowedModules = ref.watch(allowedModulesProvider);
    final previewRole = ref.watch(activePreviewRoleProvider);

    final allModules = [
      const _ModuleItem(
        'Products',
        Icons.inventory_2_outlined,
        '/products',
        AppColors.primary,
        moduleKey: AppModuleKey.products,
      ),
      const _ModuleItem(
        'Live Stock',
        Icons.warehouse_outlined,
        '/inventory',
        AppColors.info,
        moduleKey: AppModuleKey.inventory,
      ),
      const _ModuleItem(
        'Purchases',
        Icons.shopping_bag_outlined,
        '/purchases',
        AppColors.accentGold,
        moduleKey: AppModuleKey.purchases,
      ),
      const _ModuleItem(
        'Customers',
        Icons.people_outline_rounded,
        '/customers',
        AppColors.primary,
        moduleKey: AppModuleKey.customers,
      ),
      const _ModuleItem(
        'Suppliers',
        Icons.local_shipping_outlined,
        '/suppliers',
        AppColors.info,
        moduleKey: AppModuleKey.suppliers,
      ),
      const _ModuleItem(
        'Staff & Roles',
        Icons.badge_outlined,
        '/employees',
        AppColors.textSecondary,
        moduleKey: AppModuleKey.employees,
      ),
      const _ModuleItem(
        'Storefront',
        Icons.storefront_outlined,
        '/digital-store',
        AppColors.primary,
        moduleKey: AppModuleKey.digitalStore,
      ),
      const _ModuleItem(
        'Settings',
        Icons.settings_outlined,
        '/settings',
        AppColors.textSecondary,
      ),
    ];

    final modules = allModules
        .where((m) => m.moduleKey == null || allowedModules.contains(m.moduleKey))
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (previewRole != null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Text(
                'Filtered for ${previewRole.label} permissions',
                style: AppTypography.captionBold,
                textAlign: TextAlign.center,
              ),
            ),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth < 340 ? 3 : 4;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: modules.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.85,
                ),
                itemBuilder: (context, index) {
                  final m = modules[index];
                  return InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(m.route);
                    },
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: m.color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(AppRadii.card),
                            border: Border.all(color: m.color.withValues(alpha: 0.2)),
                          ),
                          child: Icon(m.icon, color: m.color, size: 23),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          m.title,
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ModuleItem {
  final String title;
  final IconData icon;
  final String route;
  final Color color;
  final AppModuleKey? moduleKey;

  const _ModuleItem(
    this.title,
    this.icon,
    this.route,
    this.color, {
    this.moduleKey,
  });
}
