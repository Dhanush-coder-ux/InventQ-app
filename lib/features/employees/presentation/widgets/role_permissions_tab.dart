import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/role_permission_model.dart';
import '../../data/providers/employee_providers.dart';

/// Interactive Role & Module Permission Matrix aligned with `Sidebar.tsx` `MODULE_MAP`.
class RolePermissionsTab extends ConsumerStatefulWidget {
  const RolePermissionsTab({super.key});

  @override
  ConsumerState<RolePermissionsTab> createState() => _RolePermissionsTabState();
}

class _RolePermissionsTabState extends ConsumerState<RolePermissionsTab> {
  EmployeeRole _selectedRole = EmployeeRole.biller;

  static const _rolesToConfigure = [
    EmployeeRole.owner,
    EmployeeRole.superAdmin,
    EmployeeRole.admin,
    EmployeeRole.biller,
  ];

  @override
  Widget build(BuildContext context) {
    final matrix = ref.watch(rolePermissionMatrixProvider);
    final activePreview = ref.watch(activePreviewRoleProvider);
    final effectiveRole = ref.watch(effectiveCurrentRoleProvider);
    final allowed = matrix.allowedModulesFor(_selectedRole);
    final isEditable = matrix.isRoleEditable(_selectedRole);
    final isPreviewingSelected = activePreview == _selectedRole;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text('Select Role to Inspect or Configure', style: AppTypography.label),
        const SizedBox(height: AppSpacing.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _rolesToConfigure.map((role) {
              final selected = role == _selectedRole;
              return Padding(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: ChoiceChip(
                  label: Text(role.label),
                  selected: selected,
                  selectedColor: AppColors.primaryLighter,
                  labelStyle: AppTypography.bodySmall.copyWith(
                    color: selected ? AppColors.primaryDark : AppColors.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                  side: BorderSide(
                    color: selected ? AppColors.primary : AppColors.border,
                  ),
                  onSelected: (_) => setState(() => _selectedRole = role),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(_selectedRole.label, style: AppTypography.h3),
                            AppBadge(
                              label: '${allowed.length}/${AppModuleKey.values.length} Modules',
                              type: isEditable ? AppBadgeType.info : AppBadgeType.success,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(_selectedRole.description, style: AppTypography.bodySmall),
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
                  AppButton(
                    text: isPreviewingSelected
                        ? 'Exit Preview'
                        : 'Preview ${_selectedRole.label}',
                    height: 38,
                    variant: isPreviewingSelected
                        ? AppButtonVariant.secondary
                        : AppButtonVariant.outline,
                    icon: Icon(
                      isPreviewingSelected
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                      color: isPreviewingSelected ? AppColors.primaryDark : AppColors.primary,
                    ),
                    onPressed: () {
                      ref.read(activePreviewRoleProvider.notifier).state =
                          isPreviewingSelected ? null : _selectedRole;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isPreviewingSelected
                                ? 'Restored active view to ${effectiveRole.label}.'
                                : 'Navigation now previewing ${_selectedRole.label} access.',
                          ),
                        ),
                      );
                    },
                  ),
                  if (isEditable)
                    AppButton(
                      text: 'Reset Defaults',
                      height: 38,
                      variant: AppButtonVariant.ghost,
                      onPressed: () {
                        ref.read(employeeRepositoryProvider).resetRolePermissions(_selectedRole);
                        ref.read(employeeDataVersionProvider.notifier).state++;
                      },
                    ),
                ],
              ),
              if (!isEditable) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLighter,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.primaryDark),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          '${_selectedRole.label} always retains full access to every store module.',
                          style: AppTypography.caption.copyWith(color: AppColors.primaryDark),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Allowed Store Modules', style: AppTypography.label),
        const SizedBox(height: AppSpacing.sm),
        ...AppModuleKey.values.map((module) {
          final isEnabled = allowed.contains(module);
          final isLockedDashboard = module == AppModuleKey.dashboard;
          final canToggle = isEditable && !isLockedDashboard;

          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: isEnabled ? AppColors.primaryLighter : AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    child: Icon(
                      module.icon,
                      size: 18,
                      color: isEnabled ? AppColors.primary : AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                module.label,
                                style: AppTypography.h4,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isLockedDashboard) ...[
                              const SizedBox(width: 6),
                              Text('(Core)', style: AppTypography.caption),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(module.description, style: AppTypography.caption),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: isEnabled,
                    activeTrackColor: AppColors.primary,
                    onChanged: canToggle
                        ? (nextValue) {
                            final updated = Set<AppModuleKey>.from(allowed);
                            if (nextValue) {
                              updated.add(module);
                            } else {
                              updated.remove(module);
                            }
                            ref
                                .read(employeeRepositoryProvider)
                                .updateRolePermissions(_selectedRole, updated);
                            ref.read(employeeDataVersionProvider.notifier).state++;
                          }
                        : null,
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
