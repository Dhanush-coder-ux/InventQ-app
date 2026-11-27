import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../navigation/presentation/widgets/shop_switcher_sheet.dart';
import '../../data/providers/settings_providers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _search = '';

  Future<void> _openLegalSheet(BuildContext context, String title) {
    final content = title == 'Terms of Service'
        ? 'By using inventQ Merchant ERP & Digital Storefront, merchants are responsible for maintaining accurate GST invoices, inventory stock logs, and customer order fulfillment commitments.'
        : title == 'Privacy & Security Policy'
            ? 'Store business data, customer ledgers, and invoice history are isolated per merchant workspace. Session tokens and shop permissions follow role-based access control.'
            : 'Shop deletion requests are reviewed to prevent accidental removal of active tax records and open customer/supplier balances.';

    return AppBottomSheet.show(
      context: context,
      title: title,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(content, style: AppTypography.bodyMedium),
            const SizedBox(height: AppSpacing.md),
            Text(
              'inventQ Merchant ERP · v2.0 (Offline Sandbox Build)',
              style: AppTypography.caption,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Sign out of your inventQ merchant session on this device?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(authControllerProvider.notifier).logout();
    if (!context.mounted) return;
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final currentShop = auth.currentShop;
    final gstAsync = ref.watch(gstConfigProvider);
    final printersAsync = ref.watch(printersListProvider);
    final subAsync = ref.watch(subscriptionStateProvider);
    final logsAsync = ref.watch(auditLogsProvider);
    final q = _search.trim().toLowerCase();

    final gstDesc = gstAsync.when(
      data: (g) => g.isGstRegistered
          ? 'Registered · ${g.gstin} (${g.defaultGstRate.toStringAsFixed(0)}% default)'
          : 'Non-GST Registered Mode',
      loading: () => 'Loading tax configuration...',
      error: (_, _) => 'Configure GST & shop details',
    );

    final printersDesc = printersAsync.when(
      data: (list) {
        final def = list.where((p) => p.isDefault).firstOrNull;
        return def != null
            ? '${list.length} printers · Default: ${def.name}'
            : '${list.length} configured printer(s)';
      },
      loading: () => 'Thermal receipt & LAN setup',
      error: (_, _) => 'Printers & templates',
    );

    final planDesc = subAsync.when(
      data: (s) => '${s.planName} · ${s.usage.currentUsers}/${s.usage.maxUsers} seats used',
      loading: () => 'Plan limits & billing history',
      error: (_, _) => 'Manage subscription plan',
    );

    final auditDesc = logsAsync.when(
      data: (logs) => '${logs.length} recent tracked events',
      loading: () => 'Track staff edits & system changes',
      error: (_, _) => 'Track all staff entries & edits',
    );

    final shopName = (currentShop?.name ?? '').trim().isNotEmpty
        ? currentShop!.name
        : ((gstAsync.valueOrNull?.legalBusinessName ?? '').trim().isNotEmpty
            ? gstAsync.valueOrNull!.legalBusinessName
            : 'No Active Shop');
    final shopSubtitle = [
      if ((currentShop?.addressLine ?? '').trim().isNotEmpty)
        currentShop!.addressLine!,
      if ((currentShop?.city ?? '').trim().isNotEmpty) currentShop!.city!,
      if ((currentShop?.state ?? '').trim().isNotEmpty) currentShop!.state!,
    ].join(', ');

    bool matches(String title, String subtitle) =>
        q.isEmpty ||
        title.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Settings & Configuration')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // Searchable settings navigation
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: 'Search settings sections...',
                  suffixIcon: q.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => _search = ''),
                        )
                      : null,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),

            // Active Shop Summary Card
            AppCard(
              backgroundColor: AppColors.primaryLighter,
              borderColor: AppColors.primaryLight,
              onTap: () => context.push('/settings/shop-profile'),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shopName,
                          style: AppTypography.h4.copyWith(color: AppColors.primaryDark),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (shopSubtitle.isNotEmpty)
                          Text(
                            shopSubtitle,
                            style: AppTypography.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => ShopSwitcherSheet.show(context),
                    child: const Text('Switch'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            _settingGroup(
              'Storefront, Catalog & Tax',
              [
                if (matches('Shop Profile', 'Banner logo followers address OTP deletion'))
                  _settingItem(
                    'Shop Profile',
                    'Banner, logo, address, contacts, followers & lifecycle',
                    Icons.storefront_outlined,
                    onTap: () => context.push('/settings/shop-profile'),
                  ),
                if (matches('Dropdown Settings', 'Categories units sub-units'))
                  _settingItem(
                    'Dropdown Settings',
                    'Categories, measurement units & sub-units',
                    Icons.category_outlined,
                    onTap: () => context.push('/settings/dropdowns'),
                  ),
                if (matches('Custom Fields', 'Product purchase supplier customer attributes'))
                  _settingItem(
                    'Custom Fields',
                    'Product, purchase, supplier & customer attributes',
                    Icons.tune_rounded,
                    onTap: () => context.push('/settings/custom-fields'),
                  ),
                if (matches('Business Profile & GST', gstDesc))
                  _settingItem(
                    'Business Profile & GST',
                    gstDesc,
                    Icons.percent_rounded,
                    onTap: () => context.push('/settings/business'),
                  ),
                if (matches('Switch Active Branch', 'stores'))
                  _settingItem(
                    'Switch Active Branch',
                    '${auth.availableShops.length} connected store location(s)',
                    Icons.swap_horiz_rounded,
                    onTap: () => ShopSwitcherSheet.show(context),
                  ),
              ],
            ),

            _settingGroup(
              'Invoicing, Bills & Printers',
              [
                if (matches('Invoice Settings', 'A4 A5 templates signature QR'))
                  _settingItem(
                    'Invoice Settings',
                    'A4/A5 templates, 5 themes, signature & UPI/Store QR',
                    Icons.receipt_long_outlined,
                    onTap: () => context.push('/settings/invoice-templates'),
                  ),
                if (matches('Bill Settings', 'POS receipt 58mm 80mm thermal slip'))
                  _settingItem(
                    'Bill Settings',
                    'POS thermal receipts (58mm/80mm) & header/footer fields',
                    Icons.point_of_sale_outlined,
                    onTap: () => context.push('/settings/bill-settings'),
                  ),
                if (matches('Printers & Receipt Templates', printersDesc))
                  _settingItem(
                    'Printers & Receipt Templates',
                    printersDesc,
                    Icons.print_outlined,
                    onTap: () => context.push('/settings/printers'),
                  ),
                if (matches('ID Prefixes & Custom Lists', 'BIL-0001'))
                  _settingItem(
                    'ID Prefixes & Custom Lists',
                    'Sequence numbers (BIL-0001), categories & units',
                    Icons.tag_rounded,
                    onTap: () => context.push('/settings/prefixes'),
                  ),
              ],
            ),

            _settingGroup(
              'Workspace, Shortcuts & Audit',
              [
                if (matches('Activity Audit Log', auditDesc))
                  _settingItem(
                    'Activity Audit Log',
                    auditDesc,
                    Icons.history_rounded,
                    onTap: () => context.push('/settings/activity-log'),
                  ),
                if (matches('Keyboard Shortcuts', 'External keyboard POS shortcuts'))
                  _settingItem(
                    'Keyboard Shortcuts',
                    '23 POS & navigation shortcuts for hardware keyboards',
                    Icons.keyboard_outlined,
                    onTap: () => context.push('/settings/shortcuts'),
                  ),
                if (matches('Plans & Billing', planDesc))
                  _settingItem(
                    'Plans & Billing',
                    planDesc,
                    Icons.workspace_premium_outlined,
                    trailing: subAsync.valueOrNull != null
                        ? AppBadge(
                            label: subAsync.valueOrNull!.status.label,
                            type: AppBadgeType.success,
                            showDot: false,
                          )
                        : null,
                    onTap: () => context.push('/settings/subscription'),
                  ),
              ],
            ),

            _settingGroup(
              'Account & Legal',
              [
                if (matches('Terms of Service', 'Merchant agreement'))
                  _settingItem(
                    'Terms of Service',
                    'Merchant agreement & billing guidelines',
                    Icons.description_outlined,
                    onTap: () => _openLegalSheet(context, 'Terms of Service'),
                  ),
                if (matches('Privacy & Security Policy', 'RBAC audit'))
                  _settingItem(
                    'Privacy & Security Policy',
                    'Data protection, RBAC & audit safeguards',
                    Icons.shield_outlined,
                    onTap: () => _openLegalSheet(context, 'Privacy & Security Policy'),
                  ),
                if (matches('Sign Out', auth.user?.email ?? ''))
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: AppColors.error, size: 22),
                    title: Text(
                      'Sign Out',
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.error,
                      ),
                    ),
                    subtitle: Text(
                      auth.user?.email ?? 'Merchant session',
                      style: AppTypography.caption,
                    ),
                    onTap: () => _confirmSignOut(context, ref),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingGroup(String header, List<Widget> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    final withDividers = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) withDividers.add(const Divider(height: 1));
      withDividers.add(items[i]);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(header, style: AppTypography.caption.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: AppSpacing.xs),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: withDividers),
          ),
        ],
      ),
    );
  }

  Widget _settingItem(
    String title,
    String desc,
    IconData icon, {
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary, size: 22),
      title: Text(
        title,
        style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        desc,
        style: AppTypography.caption,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: trailing ??
          const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
      onTap: onTap,
    );
  }
}
