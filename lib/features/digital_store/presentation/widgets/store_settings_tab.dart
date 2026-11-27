import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/digital_store_model.dart';
import '../../data/providers/digital_store_providers.dart';

class StoreSettingsTab extends ConsumerWidget {
  final DigitalStoreProfile profile;

  const StoreSettingsTab({super.key, required this.profile});

  Future<void> _openStoreDetailsSheet(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController(text: profile.name);
    final taglineCtrl = TextEditingController(text: profile.tagline);
    final descCtrl = TextEditingController(text: profile.description);
    final addrCtrl = TextEditingController(text: profile.address);
    final phoneCtrl = TextEditingController(text: profile.contactPhone);
    final emailCtrl = TextEditingController(text: profile.contactEmail);
    final gstCtrl = TextEditingController(text: profile.gstNumber ?? '');
    var gstReg = profile.gstRegistered;
    final formKey = GlobalKey<FormState>();

    await AppBottomSheet.show(
      context: context,
      title: 'Store Profile Details',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Store Name *'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: taglineCtrl,
                    decoration: const InputDecoration(labelText: 'Tagline'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: addrCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Store Address'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Contact Phone'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Contact Email'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: gstReg,
                    activeTrackColor: AppColors.primary,
                    title: Text('GST Registered Business', style: AppTypography.bodyMedium),
                    onChanged: (v) => setSheetState(() => gstReg = v),
                  ),
                  if (gstReg) ...[
                    TextFormField(
                      controller: gstCtrl,
                      decoration: const InputDecoration(labelText: 'GSTIN'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    text: 'Save Store Details',
                    isFullWidth: true,
                    onPressed: () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      await ref.read(digitalStoreRepositoryProvider).updateStoreDetails(
                            name: nameCtrl.text,
                            tagline: taglineCtrl.text,
                            description: descCtrl.text,
                            address: addrCtrl.text,
                            contactPhone: phoneCtrl.text,
                            contactEmail: emailCtrl.text,
                            gstRegistered: gstReg,
                            gstNumber: gstCtrl.text,
                          );
                      ref.read(digitalStoreVersionProvider.notifier).state++;
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Store details updated.')),
                      );
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openReturnPolicySheet(BuildContext context, WidgetRef ref) async {
    var selected = profile.returnPolicy.preset;
    final detailsCtrl = TextEditingController(text: profile.returnPolicy.details);
    var allowReturns = profile.returnPolicy.allowReturns;
    var exchangeOnly = profile.returnPolicy.isExchangeOnly;

    await AppBottomSheet.show(
      context: context,
      title: 'Return & Refund Policy',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Policy Template', style: AppTypography.label),
                const SizedBox(height: AppSpacing.sm),
                ...ReturnPolicyPreset.values.map((preset) {
                  final active = preset == selected;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: AppCard(
                      padding: const EdgeInsets.all(12),
                      borderColor: active ? AppColors.primary : AppColors.border,
                      backgroundColor: active ? AppColors.primaryLighter : AppColors.surface,
                      onTap: () {
                        setSheetState(() {
                          selected = preset;
                          detailsCtrl.text = preset.defaultDetails;
                          allowReturns = preset.defaultAllowReturns;
                          exchangeOnly = preset.defaultExchangeOnly;
                        });
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(preset.title, style: AppTypography.h4),
                          const SizedBox(height: 2),
                          Text(preset.subtitle, style: AppTypography.caption),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: AppSpacing.sm),
                Text('Customer Policy Terms', style: AppTypography.label),
                const SizedBox(height: AppSpacing.xs),
                TextField(controller: detailsCtrl, maxLines: 3),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  text: 'Save Return Policy',
                  isFullWidth: true,
                  onPressed: () async {
                    await ref.read(digitalStoreRepositoryProvider).updateReturnPolicy(
                          StoreReturnPolicy(
                            preset: selected,
                            details: detailsCtrl.text.trim(),
                            allowReturns: allowReturns,
                            isExchangeOnly: exchangeOnly,
                            updatedAt: DateTime.now(),
                          ),
                        );
                    ref.read(digitalStoreVersionProvider.notifier).state++;
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Return & Refund policy saved.')),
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

  Future<void> _openVacationSheet(BuildContext context, WidgetRef ref) async {
    var enabled = profile.vacation.enabled;
    final msgCtrl = TextEditingController(text: profile.vacation.message);
    String? resumeDate = profile.vacation.resumeDate;

    await AppBottomSheet.show(
      context: context,
      title: 'Vacation Mode',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: enabled,
                  activeTrackColor: AppColors.warning,
                  title: Text('Pause Online Orders', style: AppTypography.h4),
                  subtitle: Text(
                    enabled
                        ? 'Customers see your vacation notice and cannot place orders.'
                        : 'Storefront is actively accepting customer orders.',
                    style: AppTypography.caption,
                  ),
                  onChanged: (v) => setSheetState(() => enabled = v),
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Vacation Notice Message', style: AppTypography.label),
                const SizedBox(height: AppSpacing.xs),
                TextField(controller: msgCtrl, maxLines: 3),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text(
                    resumeDate != null ? 'Resume Date: $resumeDate' : 'Set Expected Resume Date',
                  ),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.now().add(const Duration(days: 3)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 180)),
                    );
                    if (picked != null) {
                      setSheetState(
                        () => resumeDate = DateFormat('yyyy-MM-dd').format(picked),
                      );
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  text: 'Save Vacation Settings',
                  isFullWidth: true,
                  onPressed: () async {
                    await ref.read(digitalStoreRepositoryProvider).updateVacationSettings(
                          VacationSettings(
                            enabled: enabled,
                            message: msgCtrl.text.trim(),
                            resumeDate: resumeDate,
                          ),
                        );
                    ref.read(digitalStoreVersionProvider.notifier).state++;
                    if (!ctx.mounted) return;
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          enabled
                              ? 'Vacation mode enabled — online orders paused.'
                              : 'Vacation mode turned off.',
                        ),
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

  Future<void> _openDangerZoneSheet(BuildContext context, WidgetRef ref) async {
    final confirmCtrl = TextEditingController();

    await AppBottomSheet.show(
      context: context,
      title: 'Danger Zone',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          final canDelete = confirmCtrl.text.trim() == 'DELETE';
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Taking your store offline hides it temporarily without losing products or settings. Requesting store deletion disables your online storefront.',
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: confirmCtrl,
                  onChanged: (_) => setSheetState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Type "DELETE" to confirm request',
                    hintText: 'DELETE',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  text: 'Submit Deletion Request',
                  isFullWidth: true,
                  onPressed: canDelete
                      ? () async {
                          await ref
                              .read(digitalStoreRepositoryProvider)
                              .requestStoreDeletion(confirmCtrl.text);
                          ref.read(digitalStoreVersionProvider.notifier).state++;
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Delete store request submitted.'),
                              backgroundColor: AppColors.error,
                            ),
                          );
                        }
                      : null,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final delivery = profile.deliveryConfig;
    final deliverySummary = [
      if (delivery.pickupEnabled) 'Pickup',
      if (delivery.deliveryEnabled) 'Delivery (${delivery.maxRadiusKm.toStringAsFixed(0)} km)',
    ].join(' · ');

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _settingTile(
          icon: Icons.storefront_outlined,
          title: 'Store Details',
          subtitle: '${profile.name} · ${profile.contactPhone}',
          onTap: () => _openStoreDetailsSheet(context, ref),
        ),
        _settingTile(
          icon: Icons.schedule_outlined,
          title: 'Operating Hours',
          subtitle: '${profile.openDaysCount}/7 days open · Mon–Sat 9:00 AM – 9:00 PM',
          onTap: () => context.push('/digital-store/hours'),
        ),
        _settingTile(
          icon: Icons.delivery_dining_outlined,
          title: 'Delivery & Pickup',
          subtitle: deliverySummary.isEmpty ? 'Both turned off' : deliverySummary,
          onTap: () => context.push('/digital-store/delivery'),
        ),
        _settingTile(
          icon: Icons.assignment_return_outlined,
          title: 'Return & Refund Policy',
          subtitle: profile.returnPolicy.preset.title,
          onTap: () => _openReturnPolicySheet(context, ref),
        ),
        _settingTile(
          icon: Icons.beach_access_outlined,
          title: 'Vacation Mode',
          subtitle: profile.vacation.enabled
              ? 'Paused${profile.vacation.resumeDate != null ? ' until ${profile.vacation.resumeDate}' : ''}'
              : 'Accepting online orders',
          badge: profile.vacation.enabled
              ? const AppBadge(label: 'PAUSED', type: AppBadgeType.warning)
              : null,
          onTap: () => _openVacationSheet(context, ref),
        ),
        _settingTile(
          icon: Icons.warning_amber_rounded,
          iconColor: AppColors.error,
          iconBgColor: AppColors.errorBg,
          title: 'Danger Zone',
          subtitle: profile.deletionRequested
              ? 'Deletion request submitted'
              : 'Deactivate or request store deletion',
          onTap: () => _openDangerZoneSheet(context, ref),
        ),
      ],
    );
  }

  Widget _settingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? badge,
    Color? iconColor,
    Color? iconBgColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBgColor ?? AppColors.primaryLighter,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Icon(icon, size: 20, color: iconColor ?? AppColors.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(title, style: AppTypography.h4)),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        badge,
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
