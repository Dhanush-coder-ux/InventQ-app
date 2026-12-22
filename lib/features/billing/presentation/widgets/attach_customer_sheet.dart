import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/notifications/toast_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/providers/customer_controller.dart';
import '../../data/providers/pos_controller.dart';
import '../../../customers/data/providers/customer_providers.dart';

class AttachCustomerSheet extends ConsumerStatefulWidget {
  const AttachCustomerSheet({super.key});

  @override
  ConsumerState<AttachCustomerSheet> createState() => _AttachCustomerSheetState();
}

class _AttachCustomerSheetState extends ConsumerState<AttachCustomerSheet> {
  final _searchController = TextEditingController();
  bool _isCreating = false;

  // New Customer Form Controllers
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cityController = TextEditingController();
  final _emailController = TextEditingController();
  final _creditController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _cityController.dispose();
    _emailController.dispose();
    _creditController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final searchResults = ref.watch(customerSearchResultsProvider);
    final createState = ref.watch(customerCreateControllerProvider);
    final emailRequired = ref.watch(appDataModeProvider) == DataSourceMode.live;
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final maxH = (media.size.height - bottomInset) * 0.85;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        bottom: bottomInset == 0,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: maxH > 260 ? maxH : media.size.height * 0.85,
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Header
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isCreating ? 'Create New Customer' : 'Select Customer',
                      style: AppTypography.h3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20, color: AppColors.textSecondary),
                    onPressed: createState.isLoading ? null : () => Navigator.pop(context),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
          const SizedBox(height: AppSpacing.sm),

          if (!_isCreating) ...[
            // Search Input + Create Toggle
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    controller: _searchController,
                    hint: 'Search name, phone or ID...',
                    prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.textMuted),
                    onChanged: (val) {
                      ref.read(customerSearchQueryProvider.notifier).state = val;
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                IconButton(
                  onPressed: () => setState(() => _isCreating = true),
                  icon: const Icon(Icons.person_add_alt_1, color: AppColors.primary),
                  tooltip: 'Create New Customer',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Walk-in Quick Select
            InkWell(
              onTap: () {
                ref.read(posControllerProvider.notifier).detachCustomer();
                Navigator.pop(context);
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.border,
                      child: Icon(Icons.person_outline, size: 18, color: AppColors.textSecondary),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Walk-in Customer (Default)', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                          Text('Standard retail checkout without credit account', style: AppTypography.caption),
                        ],
                      ),
                    ),
                    const Icon(Icons.check, size: 18, color: AppColors.textMuted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Results List
            Expanded(
              child: searchResults.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('Error: $err', style: AppTypography.bodySmall)),
                data: (customers) {
                  final filtered = customers.where((c) => !c.isWalkIn).toList();
                  if (filtered.isEmpty) {
                    return Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.person_off_outlined, size: 40, color: AppColors.textMuted),
                            const SizedBox(height: 8),
                            Text('No customers found', style: AppTypography.bodyMedium),
                            const SizedBox(height: 12),
                            AppButton(
                              text: 'Create Customer',
                              variant: AppButtonVariant.outline,
                              onPressed: () => setState(() => _isCreating = true),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final c = filtered[idx];
                      final trimmedName = c.name.trim();
                      final initials = trimmedName.isEmpty
                          ? '?'
                          : trimmedName.substring(0, trimmedName.length >= 2 ? 2 : 1).toUpperCase();
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                          child: Text(
                            initials,
                            style: AppTypography.bodySmall.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        title: Text(c.name, style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${c.phone} · Outstanding: ₹${c.outstanding.toStringAsFixed(0)} / Limit: ₹${c.creditLimit.toStringAsFixed(0)}',
                          style: AppTypography.caption,
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: c.availableCredit > 0
                                ? AppColors.success.withValues(alpha: 0.1)
                                : AppColors.error.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Avail: ₹${c.availableCredit.toStringAsFixed(0)}',
                            style: AppTypography.caption.copyWith(
                              fontWeight: FontWeight.bold,
                              color: c.availableCredit > 0 ? AppColors.success : AppColors.error,
                            ),
                          ),
                        ),
                        onTap: () {
                          ref.read(posControllerProvider.notifier).attachCustomer(c);
                          Navigator.pop(context);
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ] else ...[
            // Inline Customer Creation Form
            Expanded(
              child: SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      AppTextField(
                        controller: _nameController,
                        label: 'Full Name *',
                        hint: 'Enter customer name',
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Full name is required' : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _phoneController,
                        label: 'Mobile Number * (10 digits)',
                        hint: '9876543210',
                        keyboardType: TextInputType.phone,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Mobile number is required';
                          if (!RegExp(r'^\d{10}$').hasMatch(v.trim())) return 'Enter a valid 10-digit number';
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _cityController,
                        label: 'City *',
                        validator: (value) => value == null || value.trim().isEmpty
                            ? 'City is required'
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _emailController,
                        label: emailRequired ? 'Email *' : 'Email (Optional)',
                        hint: 'customer@example.com',
                        keyboardType: TextInputType.emailAddress,
                        validator: (value) {
                          final email = value?.trim() ?? '';
                          if (email.isEmpty) {
                            return emailRequired ? 'Email is required' : null;
                          }
                          return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
                              ? null
                              : 'Enter a valid email address';
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _creditController,
                        label: 'Credit Limit (₹)',
                        hint: '0.00',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      Row(
                        children: [
                          Expanded(
                            child: AppButton(
                              text: 'Back to List',
                              variant: AppButtonVariant.outline,
                              onPressed: createState.isLoading ? null : () => setState(() {
                                _isCreating = false;
                              }),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: AppButton(
                              text: 'Save & Attach',
                              variant: AppButtonVariant.primary,
                              isLoading: createState.isLoading,
                              onPressed: () async {
                                if (!_formKey.currentState!.validate()) return;
                                final credit = double.tryParse(_creditController.text.trim()) ?? 0.0;
                                final customer = await ref.read(customerCreateControllerProvider.notifier).createCustomer(
                                  name: _nameController.text.trim(),
                                  phone: _phoneController.text.trim(),
                                  city: _cityController.text.trim(),
                                  email: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
                                  creditLimit: credit,
                                );
                                if (!context.mounted) return;
                                if (customer == null) {
                                  final error = ref.read(customerCreateControllerProvider).errorMessage;
                                  if (error != null) ToastService.error(error);
                                } else {
                                  ref.invalidate(customersListProvider);
                                  ref.invalidate(customerDirectoryStatsProvider);
                                  ref.invalidate(customerSearchResultsProvider);
                                  ref.read(posControllerProvider.notifier).attachCustomer(customer);
                                  Navigator.pop(context);
                                  ToastService.success('Customer created and attached.');
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          ],
          ),
        ),
      ),
    );
  }
}
