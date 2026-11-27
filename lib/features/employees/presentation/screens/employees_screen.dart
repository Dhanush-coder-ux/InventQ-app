import 'dart:async';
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
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../data/models/employee_model.dart';
import '../../data/models/role_permission_model.dart';
import '../../data/providers/employee_providers.dart';
import '../widgets/role_permissions_tab.dart';

class EmployeesScreen extends ConsumerStatefulWidget {
  const EmployeesScreen({super.key});

  @override
  ConsumerState<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends ConsumerState<EmployeesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedIds = {};
  Timer? _debounce;
  int _selectedTab = 0; // 0: Team Directory, 1: Roles & Access
  bool _selectionMode = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      final current = ref.read(employeeFilterProvider);
      ref.read(employeeFilterProvider.notifier).state = current.copyWith(searchQuery: value);
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _selectionMode = false;
      } else {
        _selectionMode = true;
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _confirmAndDeleteSingle(EmployeeModel emp) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Staff Member'),
        content: Text('Remove ${emp.name} (${emp.uiId}) from your shop team?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(employeeRepositoryProvider).deleteEmployee(emp.id);
      ref.read(employeeDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${emp.name} removed from team.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Bad state: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _confirmAndBulkDelete() async {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove $count Selected Staff'),
        content: const Text(
          'Selected team members (except protected Shop Owner) will be permanently removed.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Remove Selected'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final result =
        await ref.read(employeeRepositoryProvider).bulkDeleteEmployees(_selectedIds.toList());
    ref.read(employeeDataVersionProvider.notifier).state++;
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });

    if (!mounted) return;
    final msg = result.failedCount > 0
        ? 'Removed ${result.deletedCount} member(s); ${result.failedCount} skipped (${result.errors.first}).'
        : 'Removed ${result.deletedCount} team member(s).';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: result.failedCount > 0 ? AppColors.warning : AppColors.success,
      ),
    );
  }

  Future<void> _resendInvite(EmployeeModel emp) async {
    try {
      await ref.read(employeeRepositoryProvider).resendVerificationInvite(emp.id);
      ref.read(employeeDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Verification invite resent to ${emp.email}.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Bad state: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _openFilterSheet() async {
    final initial = ref.read(employeeFilterProvider);
    EmployeeRole? selectedRole = initial.role;
    bool? acceptedFilter = initial.acceptedFilter;
    DateTime? fromDate = initial.fromDate;
    DateTime? toDate = initial.toDate;

    await AppBottomSheet.show(
      context: context,
      title: 'Filter Staff',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Access Role', style: AppTypography.label),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All Roles'),
                      selected: selectedRole == null,
                      onSelected: (_) => setSheetState(() => selectedRole = null),
                    ),
                    ...[
                      EmployeeRole.owner,
                      EmployeeRole.superAdmin,
                      EmployeeRole.admin,
                      EmployeeRole.biller,
                    ].map(
                      (r) => ChoiceChip(
                        label: Text(r.label),
                        selected: selectedRole == r,
                        onSelected: (_) => setSheetState(() => selectedRole = r),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Invitation Status', style: AppTypography.label),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: acceptedFilter == null,
                      onSelected: (_) => setSheetState(() => acceptedFilter = null),
                    ),
                    ChoiceChip(
                      label: const Text('Accepted'),
                      selected: acceptedFilter == true,
                      onSelected: (_) => setSheetState(() => acceptedFilter = true),
                    ),
                    ChoiceChip(
                      label: const Text('Pending'),
                      selected: acceptedFilter == false,
                      onSelected: (_) => setSheetState(() => acceptedFilter = false),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Joined Date Range', style: AppTypography.label),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.date_range_outlined, size: 16),
                        label: Text(
                          fromDate == null
                              ? 'From'
                              : DateFormat('dd MMM yy').format(fromDate!),
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: fromDate ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(const Duration(days: 30)),
                          );
                          if (picked != null) setSheetState(() => fromDate = picked);
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.date_range_outlined, size: 16),
                        label: Text(
                          toDate == null ? 'To' : DateFormat('dd MMM yy').format(toDate!),
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: toDate ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(const Duration(days: 30)),
                          );
                          if (picked != null) setSheetState(() => toDate = picked);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        text: 'Reset',
                        variant: AppButtonVariant.outline,
                        onPressed: () {
                          ref.read(employeeFilterProvider.notifier).state = EmployeeFilterModel(
                            searchQuery: initial.searchQuery,
                          );
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: AppButton(
                        text: 'Apply Filters',
                        onPressed: () {
                          ref.read(employeeFilterProvider.notifier).state = EmployeeFilterModel(
                            searchQuery: initial.searchQuery,
                            role: selectedRole,
                            acceptedFilter: acceptedFilter,
                            fromDate: fromDate,
                            toDate: toDate,
                          );
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(employeeFilterProvider);
    final previewRole = ref.watch(activePreviewRoleProvider);
    final canWrite = ref.watch(canWriteModuleProvider(AppModuleKey.employees));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Staff & Roles'),
        actions: [
          if (_selectedTab == 0) ...[
            if (canWrite)
              IconButton(
                icon: Icon(_selectionMode ? Icons.checklist_rtl_rounded : Icons.done_all_rounded),
                tooltip: _selectionMode ? 'Cancel selection' : 'Multi-select',
                onPressed: () {
                  setState(() {
                    _selectionMode = !_selectionMode;
                    if (!_selectionMode) _selectedIds.clear();
                  });
                },
              ),
            Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.tune_rounded),
                  tooltip: 'Filters',
                  onPressed: _openFilterSheet,
                ),
                if (filter.activeFilterCount > 0)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${filter.activeFilterCount}',
                        style: AppTypography.caption.copyWith(color: Colors.white, fontSize: 9),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: _selectedTab == 0 && !_selectionMode && canWrite
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/employees/add'),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Add Staff'),
            )
          : null,
      bottomNavigationBar: _selectedTab == 0 && _selectionMode && _selectedIds.isNotEmpty
          ? Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_selectedIds.length} member(s) selected',
                        style: AppTypography.h4,
                      ),
                    ),
                    AppButton(
                      text: 'Delete (${_selectedIds.length})',
                      height: 40,
                      onPressed: _confirmAndBulkDelete,
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: Column(
        children: [
          if (previewRole != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: AppColors.warningBg,
              child: Row(
                children: [
                  const Icon(Icons.visibility_outlined, size: 16, color: AppColors.warning),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Role Preview Active: ${previewRole.label}',
                      style: AppTypography.captionBold.copyWith(color: AppColors.textPrimary),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => ref.read(activePreviewRoleProvider.notifier).state = null,
                    child: const Text('Reset'),
                  ),
                ],
              ),
            ),
          // Segmented Tab Switch
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  _segmentButton(0, 'Team Directory', Icons.groups_outlined),
                  _segmentButton(1, 'Roles & Access', Icons.admin_panel_settings_outlined),
                ],
              ),
            ),
          ),
          Expanded(
            child: _selectedTab == 0 ? _buildTeamTab(filter) : const RolePermissionsTab(),
          ),
        ],
      ),
    );
  }

  Widget _segmentButton(int index, String label, IconData icon) {
    final active = _selectedTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() {
          _selectedTab = index;
          if (index == 1) {
            _selectionMode = false;
            _selectedIds.clear();
          }
        }),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            boxShadow: active ? AppShadows.subtle : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? AppColors.primary : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: AppTypography.buttonSmall.copyWith(
                    color: active ? AppColors.primaryDark : AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTeamTab(EmployeeFilterModel filter) {
    final statsAsync = ref.watch(employeeStatsProvider);
    final quotaAsync = ref.watch(employeeSeatQuotaProvider);
    final listAsync = ref.watch(employeesListProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.read(employeeDataVersionProvider.notifier).state++;
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
        children: [
          // KPI Row
          Row(
            children: [
              Expanded(
                child: statsAsync.when(
                  data: (stats) => StatCard(
                    title: 'Team Members',
                    value: '${stats.totalCount}',
                    icon: Icons.badge_outlined,
                    subtitle: '${stats.acceptedCount} active · ${stats.pendingCount} pending',
                  ),
                  loading: () => const StatCard(
                    title: 'Team Members',
                    value: '...',
                    icon: Icons.badge_outlined,
                  ),
                  error: (_, _) => const StatCard(
                    title: 'Team Members',
                    value: '0',
                    icon: Icons.badge_outlined,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: quotaAsync.when(
                  data: (quota) => StatCard(
                    title: 'Plan Seats',
                    value: '${quota.currentCount} / ${quota.maxUsers}',
                    icon: Icons.workspace_premium_outlined,
                    iconColor: quota.isLimitReached ? AppColors.error : AppColors.accentGold,
                    iconBgColor: quota.isLimitReached ? AppColors.errorBg : AppColors.warningBg,
                    subtitle: quota.isSubscriptionExpired
                        ? 'Subscription expired'
                        : '${quota.remainingSeats} seat(s) left · ${quota.planName}',
                  ),
                  loading: () => const StatCard(
                    title: 'Plan Seats',
                    value: '...',
                    icon: Icons.workspace_premium_outlined,
                  ),
                  error: (_, _) => const StatCard(
                    title: 'Plan Seats',
                    value: '—',
                    icon: Icons.workspace_premium_outlined,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Search Bar
          AppSearchBar(
            controller: _searchController,
            hint: 'Search name, ID, email, mobile or role...',
            onChanged: _onSearchChanged,
            onClear: () {
              final cur = ref.read(employeeFilterProvider);
              ref.read(employeeFilterProvider.notifier).state = cur.copyWith(searchQuery: '');
            },
          ),
          const SizedBox(height: AppSpacing.sm),

          // Quick Status Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _statusChip('All', filter.acceptedFilter == null, () {
                  ref.read(employeeFilterProvider.notifier).state =
                      filter.copyWith(clearAccepted: true);
                }),
                const SizedBox(width: AppSpacing.xs),
                _statusChip('Accepted', filter.acceptedFilter == true, () {
                  ref.read(employeeFilterProvider.notifier).state =
                      filter.copyWith(acceptedFilter: true);
                }),
                const SizedBox(width: AppSpacing.xs),
                _statusChip('Pending', filter.acceptedFilter == false, () {
                  ref.read(employeeFilterProvider.notifier).state =
                      filter.copyWith(acceptedFilter: false);
                }),
                if (filter.activeFilterCount > 0) ...[
                  const SizedBox(width: AppSpacing.sm),
                  TextButton(
                    onPressed: () {
                      _searchController.clear();
                      ref.read(employeeFilterProvider.notifier).state = const EmployeeFilterModel();
                    },
                    child: const Text('Clear Filters'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),

          // Directory Cards
          listAsync.when(
            data: (employees) {
              if (employees.isEmpty) {
                return AppEmptyState(
                  icon: Icons.groups_outlined,
                  title: 'No staff found',
                  description: 'No team members match your search or filters.',
                  actionText: filter.searchQuery.isEmpty && filter.activeFilterCount == 0
                      ? 'Add Staff Member'
                      : 'Reset Filters',
                  onActionPressed: () {
                    if (filter.searchQuery.isEmpty && filter.activeFilterCount == 0) {
                      context.push('/employees/add');
                    } else {
                      _searchController.clear();
                      ref.read(employeeFilterProvider.notifier).state = const EmployeeFilterModel();
                    }
                  },
                );
              }
              return Column(
                children: employees
                    .map(
                      (emp) => _buildEmployeeCard(
                        emp,
                        isProtectedAdmin: isProtectedAdminAccount(emp, employees),
                        canWrite: ref.read(
                          canWriteModuleProvider(AppModuleKey.employees),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Error loading staff: $err'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primaryLighter,
      labelStyle: AppTypography.captionBold.copyWith(
        color: selected ? AppColors.primaryDark : AppColors.textSecondary,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildEmployeeCard(
    EmployeeModel emp, {
    required bool isProtectedAdmin,
    required bool canWrite,
  }) {
    final isSelected = _selectedIds.contains(emp.id);
    final canSelectOrDelete = canWrite && !isProtectedAdmin;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        borderColor: isSelected ? AppColors.primary : AppColors.border,
        backgroundColor: isSelected ? AppColors.primaryLighter.withValues(alpha: 0.35) : AppColors.surface,
        onTap: () {
          if (_selectionMode && canSelectOrDelete) {
            _toggleSelection(emp.id);
          } else if (!_selectionMode) {
            context.push('/employees/${emp.id}');
          }
        },
        child: InkWell(
          onLongPress: canSelectOrDelete ? () => _toggleSelection(emp.id) : null,
          borderRadius: BorderRadius.circular(AppRadii.card),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selectionMode && canSelectOrDelete)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Checkbox(
                        value: isSelected,
                        activeColor: AppColors.primary,
                        onChanged: (_) => _toggleSelection(emp.id),
                      ),
                    ),
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: AppColors.primaryLighter,
                    child: Text(
                      emp.initials,
                      style: AppTypography.h4.copyWith(color: AppColors.primaryDark),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                emp.name,
                                style: AppTypography.h4,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            AppBadge(
                              label: emp.accepted ? 'Accepted' : 'Pending',
                              type: emp.accepted ? AppBadgeType.success : AppBadgeType.warning,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            AppBadge(
                              label: emp.role.label,
                              type: emp.isOwnerOrSuperAdmin
                                  ? AppBadgeType.info
                                  : AppBadgeType.neutral,
                              showDot: false,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                emp.uiId,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  const Icon(Icons.mail_outline_rounded, size: 14, color: AppColors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      emp.email,
                      style: AppTypography.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.phone_outlined, size: 14, color: AppColors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      emp.mobileNumber,
                      style: AppTypography.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (canWrite && !emp.accepted) ...[
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.send_outlined, size: 14),
                      label: const Text('Resend'),
                      onPressed: () => _resendInvite(emp),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (canWrite)
                    InkWell(
                      onTap: () => context.push('/employees/${emp.id}/edit'),
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
                      ),
                    ),
                  if (canWrite && !isProtectedAdmin)
                    InkWell(
                      onTap: () => _confirmAndDeleteSingle(emp),
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
