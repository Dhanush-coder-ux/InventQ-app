import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/models/employee_model.dart';
import '../../data/models/role_permission_model.dart';
import '../../data/providers/employee_providers.dart';

class EmployeeFormScreen extends ConsumerStatefulWidget {
  final String? employeeId;

  const EmployeeFormScreen({super.key, this.employeeId});

  @override
  ConsumerState<EmployeeFormScreen> createState() => _EmployeeFormScreenState();
}

class _EmployeeFormScreenState extends ConsumerState<EmployeeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _mobileController = TextEditingController();
  final _salaryController = TextEditingController();
  final _addressController = TextEditingController();
  final _zipController = TextEditingController();

  EmployeeRole _selectedRole = EmployeeRole.biller;
  DateTime _joinedDate = DateTime.now();
  EmployeeModel? _editingEmployee;
  bool _isSaving = false;
  bool _initializedFromExisting = false;

  bool get _isEditMode => widget.employeeId != null;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _mobileController.dispose();
    _salaryController.dispose();
    _addressController.dispose();
    _zipController.dispose();
    super.dispose();
  }

  void _populateExisting(EmployeeModel emp) {
    if (_initializedFromExisting) return;
    _initializedFromExisting = true;
    _editingEmployee = emp;
    _nameController.text = emp.name;
    _emailController.text = emp.email;
    _mobileController.text = emp.mobileNumber;
    _selectedRole = emp.role;
    _joinedDate = emp.joinedDate;
    if (emp.salaryRange != null) {
      _salaryController.text = emp.salaryRange!.toStringAsFixed(0);
    }
    _addressController.text = emp.address.fullAddress ?? '';
    _zipController.text = emp.address.zipCode ?? '';
  }

  Future<void> _pickJoinedDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _joinedDate,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (picked != null) {
      setState(() => _joinedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(employeeRepositoryProvider);
      final currentShop = ref.read(authControllerProvider).currentShop;
      final salaryText = _salaryController.text.trim();
      final parsedSalary = salaryText.isEmpty ? null : double.tryParse(salaryText);

      final address = EmployeeAddress(
        fullAddress: _addressController.text.trim().isEmpty ? null : _addressController.text.trim(),
        zipCode: _zipController.text.trim().isEmpty ? null : _zipController.text.trim(),
      );

      if (_isEditMode && _editingEmployee != null) {
        final updated = _editingEmployee!.copyWith(
          name: _nameController.text.trim(),
          mobileNumber: _mobileController.text.trim(),
          role: _editingEmployee!.role == EmployeeRole.owner
              ? EmployeeRole.owner
              : _selectedRole,
          joinedDate: _joinedDate,
          salaryRange: parsedSalary,
          clearSalary: parsedSalary == null,
          address: address,
        );
        await repo.updateEmployee(updated);
      } else {
        final now = DateTime.now();
        final newEmployee = EmployeeModel(
          id: '',
          uiId: '',
          shopId: currentShop?.id ?? 'shop_1',
          shopName: currentShop?.name ?? 'Sharma Retail & Mart',
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          mobileNumber: _mobileController.text.trim(),
          role: _selectedRole,
          joinedDate: _joinedDate,
          salaryRange: parsedSalary,
          address: address,
          createdAt: now,
          updatedAt: now,
        );
        await repo.createEmployee(newEmployee);
      }

      ref.read(employeeDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditMode ? 'Staff member updated.' : 'Staff invitation created.'),
          backgroundColor: AppColors.success,
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Bad state: ', '').replaceFirst('Invalid argument(s): ', ''),
          ),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quotaAsync = ref.watch(employeeSeatQuotaProvider);

    if (_isEditMode) {
      final detailAsync = ref.watch(employeeDetailProvider(widget.employeeId!));
      return detailAsync.when(
        data: (emp) {
          if (emp == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Edit Staff Member')),
              body: const Center(child: Text('Staff member not found.')),
            );
          }
          _populateExisting(emp);
          return _buildFormScaffold(quotaAsync.valueOrNull);
        },
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Edit Staff Member')),
          body: const Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => Scaffold(
          appBar: AppBar(title: const Text('Edit Staff Member')),
          body: Center(child: Text('Error: $err')),
        ),
      );
    }

    return _buildFormScaffold(quotaAsync.valueOrNull);
  }

  Widget _buildFormScaffold(EmployeeSeatQuota? quota) {
    final canWrite = ref.watch(canWriteModuleProvider(AppModuleKey.employees));
    final allEmployees =
        ref.watch(employeesListProvider).valueOrNull ?? const <EmployeeModel>[];
    final isBlockedOnCreate =
        !canWrite || (!_isEditMode && (quota?.isLimitReached ?? false));
    final isRoleLocked = _editingEmployee != null &&
        isProtectedAdminAccount(_editingEmployee!, allEmployees);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isEditMode ? 'Edit Staff Member' : 'Add Staff Member'),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            if (isBlockedOnCreate && quota != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.errorBg,
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 22),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            quota.isSubscriptionExpired
                                ? 'Subscription Expired'
                                : 'Staff / User Limit Reached (${quota.currentCount}/${quota.maxUsers} users)',
                            style: AppTypography.h4.copyWith(color: AppColors.error),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            quota.isSubscriptionExpired
                                ? 'Renew your store subscription to invite new staff members.'
                                : 'Your ${quota.planName} allows up to ${quota.maxUsers} team seats. Remove an inactive member or upgrade your plan to add more.',
                            style: AppTypography.bodySmall.copyWith(color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Identity & Contact', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Full Name *',
                    hint: 'e.g. Ananya Deshmukh',
                    controller: _nameController,
                    validator: (val) =>
                        (val == null || val.trim().isEmpty) ? 'Full name is required' : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Flexible(child: Text('Email Address *', style: AppTypography.label)),
                      if (_isEditMode) ...[
                        const SizedBox(width: 8),
                        const AppBadge(
                          label: 'Locked',
                          type: AppBadgeType.neutral,
                          showDot: false,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  TextFormField(
                    controller: _emailController,
                    enabled: !_isEditMode,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      hintText: 'staff@yourstore.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded, size: 18),
                    ),
                    validator: (val) {
                      final trimmed = (val ?? '').trim();
                      if (trimmed.isEmpty) return 'Email address is required';
                      if (!trimmed.contains('@') || !trimmed.contains('.')) {
                        return 'Enter a valid email address';
                      }
                      return null;
                    },
                  ),
                  if (_isEditMode) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Email address cannot be modified after invite creation.',
                      style: AppTypography.caption,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Mobile Number *',
                    hint: '+91 98765 43210',
                    controller: _mobileController,
                    keyboardType: TextInputType.phone,
                    prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                    validator: (val) {
                      final digits = (val ?? '').replaceAll(RegExp(r'\D'), '');
                      if (digits.length < 10) return 'Enter at least 10 digits';
                      return null;
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Access Role & Joining', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.md),
                  Text('Access Role *', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  DropdownButtonFormField<EmployeeRole>(
                    initialValue: isRoleLocked ? _editingEmployee!.role : _selectedRole,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.admin_panel_settings_outlined, size: 18),
                    ),
                    items: (isRoleLocked
                            ? [_editingEmployee!.role]
                            : EmployeeRole.selectableRoles)
                        .map(
                          (role) => DropdownMenuItem(
                            value: role,
                            child: Text(role.label),
                          ),
                        )
                        .toList(),
                    onChanged: isRoleLocked
                        ? null
                        : (val) {
                            if (val != null) setState(() => _selectedRole = val);
                          },
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(_selectedRole.description, style: AppTypography.caption),
                  const SizedBox(height: AppSpacing.md),
                  Text('Joining Date *', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  InkWell(
                    onTap: _pickJoinedDate,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                      ),
                      child: Text(
                        DateFormat('yyyy-MM-dd').format(_joinedDate),
                        style: AppTypography.bodyMedium,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Compensation & Address (Optional)', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Monthly Salary (₹)',
                    hint: 'e.g. 25000',
                    controller: _salaryController,
                    keyboardType: TextInputType.number,
                    prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 18),
                    validator: (val) {
                      final trimmed = (val ?? '').trim();
                      if (trimmed.isEmpty) return null;
                      final parsed = double.tryParse(trimmed);
                      if (parsed == null || parsed < 0) {
                        return 'Enter a valid non-negative salary amount';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Full Address',
                    hint: 'Street, locality, city',
                    controller: _addressController,
                    maxLines: 2,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Zip / Pincode',
                    hint: 'e.g. 560038',
                    controller: _zipController,
                    keyboardType: TextInputType.number,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            AppButton(
              text: _isEditMode ? 'Update Staff Member' : 'Create & Send Invite',
              isFullWidth: true,
              isLoading: _isSaving,
              onPressed: isBlockedOnCreate ? null : _submit,
            ),
            ],
          ),
        ),
      ),
    );
  }
}
