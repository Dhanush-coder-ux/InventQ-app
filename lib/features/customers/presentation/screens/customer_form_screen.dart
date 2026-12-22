import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../billing/data/providers/customer_controller.dart';
import '../../data/models/custom_field.dart';
import '../../data/models/customer_model.dart';
import '../../data/providers/customer_providers.dart';
import '../../data/repositories/customer_repository.dart';

class CustomerFormScreen extends ConsumerStatefulWidget {
  final String? customerId;

  const CustomerFormScreen({super.key, this.customerId});

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends ConsumerState<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _companyController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _gstController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _zipcodeController = TextEditingController();
  final _countryController = TextEditingController(text: 'India');
  final _creditLimitController = TextEditingController();
  final _notesController = TextEditingController();

  String _customerType = 'Normal';
  bool _canHaveCredit = false;
  String _creditTerms = '30_DAYS';
  bool _loadingInitial = false;
  bool _submitting = false;
  CustomerModel? _existingCustomer;

  final Map<String, String> _customFieldValues = {};

  bool get isEdit => widget.customerId != null;

  @override
  void initState() {
    super.initState();
    if (isEdit) {
      _loadExistingCustomer();
    }
  }

  Future<void> _loadExistingCustomer() async {
    setState(() => _loadingInitial = true);
    final cust = await ref
        .read(customerRepositoryProvider)
        .getCustomerById(widget.customerId!);
    if (cust != null && mounted) {
      _existingCustomer = cust;
      _nameController.text = cust.name;
      _companyController.text = cust.company ?? '';
      _phoneController.text = cust.phone ?? '';
      _emailController.text = cust.email ?? '';
      _gstController.text = cust.gstNumber ?? '';
      _addressController.text = cust.address.fullAddress;
      _cityController.text = cust.address.city;
      _stateController.text = cust.address.state;
      _zipcodeController.text = cust.address.zipcode;
      _countryController.text = cust.address.country;
      _customerType = cust.customerType;
      _canHaveCredit = cust.creditInfo.enabled;
      _creditTerms = cust.creditInfo.terms;
      _creditLimitController.text =
          cust.creditInfo.limit > 0 ? cust.creditInfo.limit.toStringAsFixed(0) : '';
      _notesController.text = cust.notes ?? cust.creditInfo.notes ?? '';
      for (final cf in cust.customFields) {
        _customFieldValues[cf.fieldId] = cf.value;
      }
    }
    if (mounted) {
      setState(() => _loadingInitial = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _companyController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _gstController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _zipcodeController.dispose();
    _countryController.dispose();
    _creditLimitController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _addCustomFieldDialog() async {
    final labelCtrl = TextEditingController();
    final optionsCtrl = TextEditingController();
    var selectedType = CustomFieldType.text;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Custom Field'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Field Label *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<CustomFieldType>(
                initialValue: selectedType,
                decoration: const InputDecoration(
                  labelText: 'Field Type',
                  border: OutlineInputBorder(),
                ),
                items: CustomFieldType.values
                    .map((t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.name.toUpperCase()),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedType = v);
                },
              ),
              if (selectedType == CustomFieldType.select) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: optionsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dropdown Options (comma-separated) *',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );

    if (created == true && labelCtrl.text.trim().isNotEmpty) {
      final opts = optionsCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await ref.read(customerRepositoryProvider).upsertCustomFieldDefinition(
            CustomFieldDefinition(
              id: '',
              fieldName: '',
              labelName: labelCtrl.text.trim(),
              type: selectedType,
              options: opts,
            ),
          );
      ref.invalidate(customFieldDefinitionsProvider);
    }
    labelCtrl.dispose();
    optionsCtrl.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final phone = normalizeOptionalString(_phoneController.text);
    final email = normalizeOptionalString(_emailController.text);

    if (phone == null && email == null) {
      ToastService.error('Please provide at least a mobile number or email address');
      return;
    }

    final limit = double.tryParse(_creditLimitController.text.trim()) ?? 0.0;
    if (_canHaveCredit && limit <= 0) {
      ToastService.error('Credit limit must be greater than 0 when credit is enabled');
      return;
    }

    setState(() => _submitting = true);
    try {
      final defs = ref.read(customFieldDefinitionsProvider).valueOrNull ?? const [];
      final cfValues = _customFieldValues.entries
          .where((e) => e.value.trim().isNotEmpty)
          .map((e) {
            final defMatch = defs.where((d) => d.id == e.key);
            return CustomFieldValue(
              fieldId: e.key,
              label: defMatch.isNotEmpty ? defMatch.first.labelName : null,
              value: e.value.trim(),
            );
          })
          .toList();

      final model = CustomerModel(
        id: _existingCustomer?.id ?? '',
        uiId: _existingCustomer?.uiId ?? '',
        name: _nameController.text.trim(),
        company: _companyController.text,
        phone: phone,
        email: email,
        customerType: _customerType,
        gstNumber: _gstController.text.trim().toUpperCase(),
        address: CustomerAddress(
          fullAddress: _addressController.text.trim(),
          city: _cityController.text.trim(),
          state: _stateController.text.trim(),
          country: _countryController.text.trim().isEmpty
              ? 'India'
              : _countryController.text.trim(),
          zipcode: _zipcodeController.text.trim(),
        ),
        creditInfo: CreditInfo(
          enabled: _canHaveCredit,
          limit: _canHaveCredit ? limit : 0.0,
          terms: _creditTerms,
          notes: _notesController.text,
        ),
        outstanding: _existingCustomer?.outstanding ?? 0.0,
        totalSpent: _existingCustomer?.totalSpent ?? 0.0,
        createdAt: _existingCustomer?.createdAt ?? DateTime.now(),
        notes: _notesController.text,
        customFields: cfValues,
      );

      final repo = ref.read(customerRepositoryProvider);
      final saved = isEdit
          ? await repo.updateCustomer(model)
          : await repo.createCustomer(model);

      if (cfValues.isNotEmpty) {
        await repo.upsertCustomFieldValues(saved.id, cfValues);
      }

      ref.invalidate(customersListProvider);
      ref.invalidate(customerDirectoryStatsProvider);
      ref.invalidate(customerDetailProvider(saved.id));
      ref.invalidate(customerSearchResultsProvider);

      if (mounted) {
        ToastService.success(isEdit ? 'Customer updated' : 'Customer created');
        context.pop(saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ToastService.error(e.toString().replaceFirst('Invalid argument(s): ', ''));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final defsAsync = ref.watch(customFieldDefinitionsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Customer' : 'Register Customer'),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: AppButton(
            text: _submitting
                ? 'Saving...'
                : (isEdit ? 'Update Customer' : 'Register Customer'),
            variant: AppButtonVariant.primary,
            onPressed: _submitting ? null : _submit,
          ),
        ),
      ),
      body: _loadingInitial
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Basic & Business Identity', style: AppTypography.h4),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _nameController,
                          label: 'Full Name *',
                          hint: 'Enter customer full name',
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Customer name is required'
                              : null,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _companyController,
                          label: 'Company / Firm Name',
                          hint: 'Optional business name',
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DropdownButtonFormField<String>(
                          initialValue: _customerType,
                          decoration: const InputDecoration(
                            labelText: 'Customer Type',
                            border: OutlineInputBorder(),
                          ),
                          items: const ['Normal', 'Wholesale', 'VIP']
                              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _customerType = v);
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _gstController,
                          label: 'GST Number (GSTIN)',
                          hint: 'e.g. 27AABCS1429B1Z1',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Contact Details', style: AppTypography.h4),
                        const SizedBox(height: 4),
                        Text(
                          'Provide at least a mobile number or email address.',
                          style: AppTypography.caption,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _phoneController,
                          label: 'Mobile Number',
                          hint: '9876543210',
                          keyboardType: TextInputType.phone,
                          validator: (v) {
                            final trimmed = v?.trim() ?? '';
                            if (trimmed.isEmpty) return null;
                            if (!RegExp(r'^\+?[0-9\s\-]{10,15}$').hasMatch(trimmed)) {
                              return 'Enter a valid mobile number (10+ digits)';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _emailController,
                          label: 'Email Address',
                          hint: 'customer@example.com',
                          keyboardType: TextInputType.emailAddress,
                          validator: (v) {
                            final trimmed = v?.trim() ?? '';
                            if (trimmed.isEmpty) return null;
                            if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
                              return 'Enter a valid email address';
                            }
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
                        Text('Registered Address', style: AppTypography.h4),
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _addressController,
                          label: 'Full Address',
                          hint: 'Street, building, landmark',
                          maxLines: 2,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: AppTextField(
                                controller: _cityController,
                                label: isEdit ? 'City' : 'City *',
                                hint: 'Bengaluru',
                                validator: (value) =>
                                    !isEdit && (value?.trim().isEmpty ?? true)
                                    ? 'City is required'
                                    : null,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: AppTextField(
                                controller: _stateController,
                                label: 'State',
                                hint: 'Karnataka',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: AppTextField(
                                controller: _zipcodeController,
                                label: 'Zip Code',
                                hint: '560001',
                                keyboardType: TextInputType.number,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: AppTextField(
                                controller: _countryController,
                                label: 'Country',
                                hint: 'India',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('Enable Credit Account', style: AppTypography.h4),
                          subtitle: Text(
                            'Allow customer to purchase on credit up to a set limit',
                            style: AppTypography.caption,
                          ),
                          value: _canHaveCredit,
                          onChanged: (val) => setState(() => _canHaveCredit = val),
                        ),
                        if (_canHaveCredit) ...[
                          const SizedBox(height: AppSpacing.sm),
                          AppTextField(
                            controller: _creditLimitController,
                            label: 'Credit Limit (₹) *',
                            hint: '25000',
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            validator: (v) {
                              if (!_canHaveCredit) return null;
                              final parsed = double.tryParse(v?.trim() ?? '');
                              if (parsed == null || parsed <= 0) {
                                return 'Credit limit must be greater than 0';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.md),
                          DropdownButtonFormField<String>(
                            initialValue: _creditTerms,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Credit Terms',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(value: '7_DAYS', child: Text('7 Days')),
                              DropdownMenuItem(value: '15_DAYS', child: Text('15 Days')),
                              DropdownMenuItem(value: '30_DAYS', child: Text('30 Days')),
                              DropdownMenuItem(value: '45_DAYS', child: Text('45 Days')),
                              DropdownMenuItem(value: '60_DAYS', child: Text('60 Days')),
                              DropdownMenuItem(value: '90_DAYS', child: Text('90 Days')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _creditTerms = v);
                            },
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          controller: _notesController,
                          label: 'Internal Notes',
                          hint: 'Payment preferences or account remarks',
                          maxLines: 2,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Custom Fields Section
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text('Additional Information', style: AppTypography.h4),
                            ),
                            TextButton.icon(
                              onPressed: _addCustomFieldDialog,
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('New Field'),
                            ),
                          ],
                        ),
                        defsAsync.when(
                          loading: () => const LinearProgressIndicator(),
                          error: (_, _) => const SizedBox.shrink(),
                          data: (defs) {
                            if (defs.isEmpty) {
                              return Text(
                                'No custom fields configured.',
                                style: AppTypography.caption,
                              );
                            }
                            return Column(
                              children: defs.map((def) {
                                final current =
                                    _customFieldValues[def.id] ?? def.defaultValue;
                                final label = def.labelName + (def.required ? ' *' : '');
                                if (def.type == CustomFieldType.boolean) {
                                  return SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(label, style: AppTypography.bodySmall),
                                    value: current.toLowerCase() == 'true',
                                    onChanged: (val) => setState(() {
                                      _customFieldValues[def.id] = val ? 'true' : 'false';
                                    }),
                                  );
                                }
                                if (def.type == CustomFieldType.select &&
                                    def.options.isNotEmpty) {
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: DropdownButtonFormField<String>(
                                      initialValue: def.options.contains(current)
                                          ? current
                                          : null,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        labelText: label,
                                        border: const OutlineInputBorder(),
                                      ),
                                      items: def.options
                                          .map(
                                            (o) => DropdownMenuItem(
                                              value: o,
                                              child: Text(o),
                                            ),
                                          )
                                          .toList(),
                                      validator: def.required
                                          ? (v) => (v == null || v.trim().isEmpty)
                                              ? '${def.labelName} is required'
                                              : null
                                          : null,
                                      onChanged: (v) {
                                        if (v != null) {
                                          setState(() => _customFieldValues[def.id] = v);
                                        }
                                      },
                                    ),
                                  );
                                }
                                if (def.type == CustomFieldType.date) {
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: FormField<String>(
                                      initialValue: current,
                                      validator: def.required
                                          ? (v) => (v == null || v.trim().isEmpty)
                                              ? '${def.labelName} is required'
                                              : null
                                          : null,
                                      builder: (fieldState) => InkWell(
                                        onTap: () async {
                                          final picked = await showDatePicker(
                                            context: context,
                                            initialDate:
                                                DateTime.tryParse(current) ??
                                                    DateTime.now(),
                                            firstDate: DateTime(1920),
                                            lastDate: DateTime(2100),
                                          );
                                          if (picked != null && mounted) {
                                            final formatted =
                                                '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                            setState(() {
                                              _customFieldValues[def.id] = formatted;
                                            });
                                            fieldState.didChange(formatted);
                                          }
                                        },
                                        child: InputDecorator(
                                          decoration: InputDecoration(
                                            labelText: label,
                                            errorText: fieldState.errorText,
                                            border: const OutlineInputBorder(),
                                            suffixIcon: const Icon(
                                              Icons.calendar_today_outlined,
                                              size: 18,
                                            ),
                                          ),
                                          child: Text(
                                            current.isEmpty ? 'Select date' : current,
                                            style: AppTypography.bodyMedium,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: TextFormField(
                                    key: ValueKey('cust_cf_${def.id}_$current'),
                                    initialValue: current,
                                    keyboardType: def.type == CustomFieldType.number
                                        ? const TextInputType.numberWithOptions(decimal: true)
                                        : TextInputType.text,
                                    decoration: InputDecoration(
                                      labelText: label,
                                      border: const OutlineInputBorder(),
                                    ),
                                    validator: def.required
                                        ? (v) => (v == null || v.trim().isEmpty)
                                            ? '${def.labelName} is required'
                                            : null
                                        : null,
                                    onChanged: (v) => _customFieldValues[def.id] = v,
                                  ),
                                );
                              }).toList(),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}
