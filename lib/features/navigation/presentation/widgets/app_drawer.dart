import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../employees/data/models/role_permission_model.dart';
import '../../../employees/data/providers/employee_providers.dart';

class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowedModules = ref.watch(allowedModulesProvider);
    final previewRole = ref.watch(activePreviewRoleProvider);

    bool has(AppModuleKey key) => allowedModules.contains(key);

    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drawer Header
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(AppRadii.md),
                        ),
                        child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('inventQ', style: AppTypography.h3.copyWith(color: Colors.white)),
                          Text(
                            'Business Retail ERP',
                            style: AppTypography.caption.copyWith(color: AppColors.primaryLight),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (previewRole != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Role Preview: ${previewRole.label}',
                              style: AppTypography.captionBold.copyWith(color: Colors.white),
                            ),
                          ),
                          InkWell(
                            onTap: () => ref.read(activePreviewRoleProvider.notifier).state = null,
                            child: Text(
                              'Exit',
                              style: AppTypography.captionBold.copyWith(
                                color: AppColors.accentGoldLight,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Navigation Items gated by `allowedModulesProvider` (mirrors `Sidebar.tsx` `MODULE_MAP`)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  if (has(AppModuleKey.dashboard))
                    _drawerTile(context, 'Dashboard', Icons.dashboard_outlined, '/'),
                  if (has(AppModuleKey.sales))
                    _drawerTile(context, 'Sales List', Icons.receipt_long_outlined, '/sales'),
                  if (has(AppModuleKey.billing))
                    _drawerTile(context, 'Billing POS', Icons.point_of_sale_rounded, '/billing'),
                  if (has(AppModuleKey.onlineOrders))
                    _drawerTile(context, 'Online Orders', Icons.shopping_cart_outlined, '/orders'),
                  if (has(AppModuleKey.products) ||
                      has(AppModuleKey.inventory) ||
                      has(AppModuleKey.purchases) ||
                      has(AppModuleKey.customers) ||
                      has(AppModuleKey.suppliers) ||
                      has(AppModuleKey.employees))
                    const Divider(),
                  if (has(AppModuleKey.products))
                    _drawerTile(context, 'Products', Icons.inventory_2_outlined, '/products'),
                  if (has(AppModuleKey.inventory))
                    _drawerTile(context, 'Live Stock', Icons.warehouse_outlined, '/inventory'),
                  if (has(AppModuleKey.purchases))
                    _drawerTile(context, 'Purchases', Icons.shopping_bag_outlined, '/purchases'),
                  if (has(AppModuleKey.customers))
                    _drawerTile(context, 'Customers', Icons.people_outline_rounded, '/customers'),
                  if (has(AppModuleKey.suppliers))
                    _drawerTile(context, 'Suppliers', Icons.local_shipping_outlined, '/suppliers'),
                  if (has(AppModuleKey.employees))
                    _drawerTile(context, 'Employees', Icons.badge_outlined, '/employees'),
                  const Divider(),
                  if (has(AppModuleKey.digitalStore))
                    _drawerTile(
                      context,
                      'Digital Store',
                      Icons.storefront_outlined,
                      '/digital-store',
                    ),
                  _drawerTile(
                    context,
                    'Notifications',
                    Icons.notifications_outlined,
                    '/notifications',
                  ),
                  _drawerTile(context, 'Settings', Icons.settings_outlined, '/settings'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerTile(BuildContext context, String title, IconData icon, String route) {
    return ListTile(
      leading: Icon(icon, color: AppColors.textSecondary, size: 20),
      title: Text(title, style: AppTypography.bodyMedium),
      onTap: () {
        Navigator.of(context).pop();
        context.go(route);
      },
    );
  }
}
