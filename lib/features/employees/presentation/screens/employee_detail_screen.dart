import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/models/employee_model.dart';
import '../../data/models/role_permission_model.dart';
import '../../data/providers/employee_providers.dart';

class EmployeeDetailScreen extends ConsumerStatefulWidget {
  final String employeeId;

  const EmployeeDetailScreen({super.key, required this.employeeId});

  @override
  ConsumerState<EmployeeDetailScreen> createState() =>
      _EmployeeDetailScreenState();
}

class _EmployeeDetailScreenState extends ConsumerState<EmployeeDetailScreen> {
  bool _resendingInvite = false;
  String get employeeId => widget.employeeId;

  static final _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  Future<void> _inspectField(BuildContext context, String label, String value) {
    return AppBottomSheet.show(
      context: context,
      title: label,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.border),
              ),
              child: SelectableText(value, style: AppTypography.bodyLarge),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              text: 'Copy to Clipboard',
              icon: const Icon(
                Icons.copy_rounded,
                size: 16,
                color: Colors.white,
              ),
              isFullWidth: true,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: value));
                if (!context.mounted) return;
                Navigator.of(context).pop();
                ToastService.success('$label copied to clipboard.');
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    EmployeeModel emp,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Staff Member'),
        content: Text(
          'Are you sure you want to remove ${emp.name} (${emp.uiId})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(employeeRepositoryProvider).deleteEmployee(emp.id);
      ref.read(employeeDataVersionProvider.notifier).state++;
      if (!context.mounted) return;
      ToastService.success('${emp.name} removed.');
      context.pop();
    } catch (e) {
      if (!context.mounted) return;
      ToastService.error(e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> _confirmToggleActive(
    BuildContext context,
    WidgetRef ref,
    EmployeeModel emp,
  ) async {
    final nextActive = !emp.isActive;
    final action = nextActive ? 'Activate' : 'Deactivate';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$action Employee?'),
        content: Text(
          nextActive
              ? 'Restore active status for ${emp.name} (${emp.uiId})?'
              : 'Deactivating ${emp.name} (${emp.uiId}) marks them inactive across the shop.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: nextActive
                  ? AppColors.primary
                  : AppColors.warning,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(employeeRepositoryProvider)
          .setEmployeeActive(emp.id, nextActive);
      ref.read(employeeDataVersionProvider.notifier).state++;
      if (!context.mounted) return;
      ToastService.success(
        nextActive ? '${emp.name} activated.' : '${emp.name} deactivated.',
      );
    } catch (e) {
      if (!context.mounted) return;
      ToastService.error(e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(employeeDetailProvider(employeeId));
    final allEmployees =
        ref.watch(employeesListProvider).valueOrNull ?? const <EmployeeModel>[];
    final canWrite = ref.watch(canWriteModuleProvider(AppModuleKey.employees));
    final matrix = ref.watch(rolePermissionMatrixProvider);
    final currentShop = ref.watch(authControllerProvider).currentShop;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Staff Profile')),
      body: detailAsync.when(
        data: (emp) {
          if (emp == null) {
            return const Center(child: Text('Employee profile not found.'));
          }

          final allowedModules = emp.effectiveAllowedModules(matrix);
          final employeeUiId = emp.uiId.isNotEmpty
              ? emp.uiId
              : (emp.id.length >= 8
                    ? emp.id.substring(0, 8).toUpperCase()
                    : (emp.id.isNotEmpty ? emp.id : '—'));
          final shopDisplayName = emp.shopName.isNotEmpty
              ? emp.shopName
              : (currentShop?.name ?? '—');
          final departmentLabel = emp.department?.label ?? 'Operations';
          final joiningDateLabel = emp.joinedDate.millisecondsSinceEpoch <= 0
              ? '—'
              : DateFormat('dd MMM yyyy').format(emp.joinedDate);
          final cityLabel = emp.address.city?.trim().isNotEmpty == true
              ? emp.address.city!.trim()
              : '—';
          final isMockMode =
              ref.watch(appDataModeProvider) == DataSourceMode.mock;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              // Profile Header Card
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: AppColors.primaryLighter,
                          child: Text(
                            emp.initials,
                            style: AppTypography.h3.copyWith(
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(emp.name, style: AppTypography.h3),
                              const SizedBox(height: 2),
                              Text(
                                'Employee ID: $employeeUiId',
                                style: AppTypography.caption,
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  AppBadge(
                                    label: emp.role.label,
                                    type: AppBadgeType.info,
                                    showDot: false,
                                  ),
                                  AppBadge(
                                    label: emp.isActive ? 'Active' : 'Inactive',
                                    type: emp.isActive
                                        ? AppBadgeType.success
                                        : AppBadgeType.error,
                                  ),
                                  if (isMockMode)
                                    AppBadge(
                                      label: emp.accepted
                                          ? 'Accepted'
                                          : 'Pending',
                                      type: emp.accepted
                                          ? AppBadgeType.success
                                          : AppBadgeType.warning,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        if (canWrite && (!emp.isActive || !emp.accepted)) ...[
                          AppButton(
                            text: !emp.isActive
                                ? 'Resend Email'
                                : 'Resend Invite',
                            height: 38,
                            variant: AppButtonVariant.outline,
                            icon: const Icon(
                              Icons.mail_outline_rounded,
                              size: 15,
                              color: AppColors.primary,
                            ),
                            isLoading: _resendingInvite,
                            onPressed: _resendingInvite
                                ? null
                                : () async {
                                    if (_resendingInvite) return;
                                    setState(() => _resendingInvite = true);
                                    try {
                                      await ref
                                          .read(employeeRepositoryProvider)
                                          .resendVerificationInvite(emp.id);
                                      if (!context.mounted) return;
                                      ref
                                          .read(
                                            employeeDataVersionProvider
                                                .notifier,
                                          )
                                          .state++;
                                      ToastService.info(
                                        'Activation email resent to ${emp.email}.',
                                      );
                                    } catch (error) {
                                      if (!context.mounted) return;
                                      ToastService.error(
                                        error is ApiException
                                            ? error.message
                                            : 'Could not resend the activation email.',
                                      );
                                    } finally {
                                      if (mounted) {
                                        setState(
                                          () => _resendingInvite = false,
                                        );
                                      }
                                    }
                                  },
                          ),
                          if (isMockMode && !emp.accepted)
                            AppButton(
                              text: 'Verify Invite',
                              height: 38,
                              icon: const Icon(
                                Icons.verified_outlined,
                                size: 15,
                                color: Colors.white,
                              ),
                              onPressed: () async {
                                await ref
                                    .read(employeeRepositoryProvider)
                                    .verifyEmployeeInvite(emp.id);
                                ref
                                    .read(employeeDataVersionProvider.notifier)
                                    .state++;
                                if (!context.mounted) return;
                                ToastService.success(
                                  '${emp.name} verified & marked Accepted.',
                                );
                              },
                            ),
                        ],
                        if (canWrite)
                          AppButton(
                            text: 'Edit Profile',
                            height: 38,
                            variant: AppButtonVariant.secondary,
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 15,
                              color: AppColors.primaryDark,
                            ),
                            onPressed: () =>
                                context.push('/employees/${emp.id}/edit'),
                          ),
                        if (canWrite &&
                            !isProtectedAdminAccount(emp, allEmployees))
                          AppButton(
                            text: 'Remove',
                            height: 38,
                            variant: AppButtonVariant.outline,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 15,
                              color: AppColors.error,
                            ),
                            onPressed: () => _confirmDelete(context, ref, emp),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Professional Profile Information (Tap to inspect / copy)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Professional Profile Information',
                            style: AppTypography.h4,
                          ),
                        ),
                        Text('Tap to copy', style: AppTypography.caption),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _infoRow(
                      context,
                      'Full Name',
                      emp.name.isNotEmpty ? emp.name : '—',
                    ),
                    _infoRow(
                      context,
                      'Email Address',
                      emp.email.isNotEmpty ? emp.email : '—',
                    ),
                    _infoRow(
                      context,
                      'Phone Number',
                      emp.mobileNumber.isNotEmpty ? emp.mobileNumber : '—',
                    ),
                    _infoRow(context, 'Assigned Role', emp.role.apiValue),
                    _infoRow(context, 'Department', departmentLabel),
                    _infoRow(context, 'Joining Date', joiningDateLabel),
                    _infoRow(
                      context,
                      'Salary',
                      emp.salaryRange != null
                          ? _inr.format(emp.salaryRange)
                          : '—',
                    ),
                    _infoRow(context, 'City', cityLabel),
                    _infoRow(
                      context,
                      'Full Address',
                      emp.address.fullAddress?.isNotEmpty == true
                          ? emp.address.fullAddress!
                          : '—',
                    ),
                    _infoRow(
                      context,
                      'Zip Code',
                      emp.address.zipCode?.isNotEmpty == true
                          ? emp.address.zipCode!
                          : '—',
                      showDivider: false,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Authoritative Gateway Module Access (matching React EmployeeDetail.tsx)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Role Permissions & Module Access',
                            style: AppTypography.h4,
                          ),
                        ),
                        AppBadge(
                          label:
                              '${allowedModules.length}/${AppModuleKey.values.length}',
                          type: AppBadgeType.info,
                          showDot: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Permissions are determined by the access policy for the assigned role (${emp.role.apiValue}). Per-employee custom permission overrides are not exposed by the backend.',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ...AppModuleKey.values.map((m) {
                      final allowed = allowedModules.contains(m);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: allowed
                              ? AppColors.successBg.withValues(alpha: 0.5)
                              : AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          border: Border.all(
                            color: allowed
                                ? AppColors.success.withValues(alpha: 0.25)
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              m.icon,
                              size: 16,
                              color: allowed
                                  ? AppColors.success
                                  : AppColors.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                m.label,
                                style: AppTypography.bodySmall.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: allowed
                                      ? AppColors.textPrimary
                                      : AppColors.textMuted,
                                ),
                              ),
                            ),
                            AppBadge(
                              label: allowed ? 'Allowed' : 'Restricted',
                              type: allowed
                                  ? AppBadgeType.success
                                  : AppBadgeType.neutral,
                              showDot: false,
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // System Context
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('System Context', style: AppTypography.h4),
                    const SizedBox(height: AppSpacing.sm),
                    _infoRow(context, 'Employee ID', employeeUiId),
                    _infoRow(context, 'Shop Name', shopDisplayName),
                    _infoRow(
                      context,
                      'Status',
                      emp.isActive ? 'Active' : 'Inactive',
                    ),
                    _infoRow(
                      context,
                      'RBAC Role',
                      emp.role.apiValue,
                      showDivider: false,
                    ),
                  ],
                ),
              ),
              if (canWrite && emp.role != EmployeeRole.owner) ...[
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _confirmToggleActive(context, ref, emp),
                    icon: Icon(
                      emp.isActive
                          ? Icons.person_off_outlined
                          : Icons.person_add_alt_1_outlined,
                      size: 18,
                      color: emp.isActive
                          ? AppColors.warning
                          : AppColors.success,
                    ),
                    label: Text(
                      emp.isActive
                          ? 'Deactivate Employee'
                          : 'Activate Employee',
                      style: TextStyle(
                        color: emp.isActive
                            ? AppColors.warning
                            : AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 40,
                  color: AppColors.error,
                ),
                const SizedBox(height: 10),
                Text('Unable to Load Employee', style: AppTypography.h4),
                const SizedBox(height: 4),
                Text(
                  err.toString().replaceFirst('Bad state: ', ''),
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () =>
                          ref.invalidate(employeeDetailProvider(employeeId)),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Retry'),
                    ),
                    OutlinedButton(
                      onPressed: () => context.pop(),
                      child: const Text('Back to Directory'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(
    BuildContext context,
    String label,
    String value, {
    bool showDivider = true,
  }) {
    return Column(
      children: [
        InkWell(
          onTap: value == '—'
              ? null
              : () => _inspectField(context, label, value),
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 120,
                  child: Text(label, style: AppTypography.bodySmall),
                ),
                Expanded(
                  child: Text(
                    value,
                    style: AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider) const Divider(height: 1),
      ],
    );
  }
}
