import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../customers/data/models/custom_field.dart';
import '../../../purchases/data/providers/purchase_sync_helper.dart';
import '../../data/models/supplier_model.dart';
import '../../data/providers/supplier_providers.dart';
import '../../data/repositories/supplier_repository.dart';

class SupplierFormScreen extends ConsumerStatefulWidget {
  final String? supplierId;

  const SupplierFormScreen({super.key, this.supplierId});

  @override
  ConsumerState<SupplierFormScreen> createState() => _SupplierFormScreenState();
}

class _SupplierFormScreenState extends ConsumerState<SupplierFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _gstCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _zipcodeCtrl = TextEditingController();
  final _countryCtrl = TextEditingController(text: 'India');
  final _notesCtrl = TextEditingController();

  final _pocNameCtrl = TextEditingController();
  final _pocDesignationCtrl = TextEditingController();
  final _pocEmailCtrl = TextEditingController();
  final _pocMobileCtrl = TextEditingController();

  SupplierType _type = SupplierType.vendor;
  SupplierModel? _existing;
  bool _loaded = false;
  bool _saving = false;
  final Map<String, String> _customFieldValues = {};

  bool get _isEdit => widget.supplierId != null;

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _phoneCtrl,
      _emailCtrl,
      _gstCtrl,
      _addressCtrl,
      _cityCtrl,
      _stateCtrl,
      _zipcodeCtrl,
      _countryCtrl,
      _notesCtrl,
      _pocNameCtrl,
      _pocDesignationCtrl,
      _pocEmailCtrl,
      _pocMobileCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _populateFromExisting(SupplierModel s) {
    if (_loaded) return;
    _loaded = true;
    _existing = s;
    _nameCtrl.text = s.name;
    _phoneCtrl.text = s.phone;
    _emailCtrl.text = s.email ?? '';
    _gstCtrl.text = s.gstNumber ?? '';
    _type = s.type;
    _addressCtrl.text = s.address.fullAddress;
    _cityCtrl.text = s.address.city;
    _stateCtrl.text = s.address.state;
    _zipcodeCtrl.text = s.address.zipcode;
    _countryCtrl.text = s.address.country.isEmpty ? 'India' : s.address.country;
    _notesCtrl.text = s.internalNotes ?? '';
    if (s.contactPerson != null) {
      _pocNameCtrl.text = s.contactPerson!.name;
      _pocDesignationCtrl.text = s.contactPerson!.designation ?? '';
      _pocEmailCtrl.text = s.contactPerson!.email ?? '';
      _pocMobileCtrl.text = s.contactPerson!.mobileNumber ?? '';
    }
    for (final v in s.customFields) {
      _customFieldValues[v.fieldId] = v.value;
    }
  }

  Future<void> _save(List<CustomFieldDefinition> defs) async {
    if (!_formKey.currentState!.validate()) return;

    // Validate required custom fields
    for (final def in defs) {
      if (def.required) {
        final v = _customFieldValues[def.id]?.trim() ?? '';
        if (v.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${def.labelName} is required.')),
          );
          return;
        }
      }
    }

    setState(() => _saving = true);

    try {
      final repo = ref.read(supplierRepositoryProvider);
      final cfValues = defs
          .where((d) => (_customFieldValues[d.id]?.trim() ?? '').isNotEmpty)
          .map(
            (d) => CustomFieldValue(
              fieldId: d.id,
              label: d.labelName,
              value: _customFieldValues[d.id]!.trim(),
            ),
          )
          .toList();

      final poc = _pocNameCtrl.text.trim().isEmpty
          ? null
          : SupplierContactPerson(
              name: _pocNameCtrl.text,
              designation: _pocDesignationCtrl.text,
              email: _pocEmailCtrl.text,
              mobileNumber: _pocMobileCtrl.text,
            );

      final address = SupplierAddress(
        fullAddress: _addressCtrl.text,
        city: _cityCtrl.text,
        state: _stateCtrl.text,
        zipcode: _zipcodeCtrl.text,
        country: _countryCtrl.text.trim().isEmpty ? 'India' : _countryCtrl.text,
      );

      final model = SupplierModel(
        id: _existing?.id ?? '',
        uiId: _existing?.uiId ?? '',
        name: _nameCtrl.text,
        phone: _phoneCtrl.text,
        email: _emailCtrl.text,
        gstNumber: _gstCtrl.text,
        type: _type,
        address: address,
        contactPerson: poc,
        internalNotes: _notesCtrl.text,
        outstanding: _existing?.outstanding ?? 0.0,
        totalPurchasesCount: _existing?.totalPurchasesCount ?? 0,
        totalPurchasedAmount: _existing?.totalPurchasedAmount ?? 0.0,
        totalPaidAmount: _existing?.totalPaidAmount ?? 0.0,
        customFields: cfValues,
        createdAt: _existing?.createdAt,
      );

      final saved = _isEdit ? await repo.updateSupplier(model) : await repo.createSupplier(model);
      invalidatePurchaseAndSupplierProviders(ref, supplierId: saved.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_isEdit ? 'Supplier updated' : 'Supplier added')),
        );
        context.pop(saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving supplier: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final defsAsync = ref.watch(supplierCustomFieldDefinitionsProvider);

    if (_isEdit && !_loaded) {
      final existingAsync = ref.watch(supplierDetailProvider(widget.supplierId!));
      return existingAsync.when(
        loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (e, _) => Scaffold(appBar: AppBar(), body: Center(child: Text('Error: $e'))),
        data: (sup) {
          if (sup == null) {
            return Scaffold(appBar: AppBar(), body: const Center(child: Text('Supplier not found')));
          }
          _populateFromExisting(sup);
          return _buildScaffold(defsAsync);
        },
      );
    }

    return _buildScaffold(defsAsync);
  }

  Widget _buildScaffold(AsyncValue<List<CustomFieldDefinition>> defsAsync) {
    final defs = defsAsync.valueOrNull ?? const <CustomFieldDefinition>[];
    final pocHasName = _pocNameCtrl.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(_isEdit ? 'Edit Supplier' : 'Add Supplier')),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: AppButton(
            text: _isEdit ? 'Update Supplier' : 'Save Supplier',
            isFullWidth: true,
            isLoading: _saving,
            onPressed: () => _save(defs),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Basic Information', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Supplier Name *',
                    hint: 'e.g. Metro Cash & Carry',
                    controller: _nameCtrl,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Supplier name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Mobile Number *',
                    hint: '10-digit mobile number',
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    validator: (v) {
                      final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                      if (digits.isEmpty) return 'Mobile number is required';
                      if (digits.length < 10) return 'Enter at least 10 digits';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Email',
                    hint: 'billing@supplier.com',
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    validator: (v) {
                      final clean = v?.trim() ?? '';
                      if (clean.isNotEmpty && !clean.contains('@')) {
                        return 'Enter a valid email address';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'GSTIN (optional)',
                    hint: '15-character GST number',
                    controller: _gstCtrl,
                    onChanged: (val) {
                      final upper = val.toUpperCase();
                      if (upper != val) {
                        _gstCtrl.value = TextEditingValue(
                          text: upper,
                          selection: TextSelection.collapsed(offset: upper.length),
                        );
                      }
                    },
                    validator: (v) {
                      final clean = v?.trim() ?? '';
                      if (clean.isNotEmpty && clean.length != 15) {
                        return 'GSTIN must be 15 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  Text('Supplier Type', style: AppTypography.label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: SupplierType.values.map((t) {
                      return ChoiceChip(
                        label: Text(t.label),
                        selected: _type == t,
                        selectedColor: AppColors.primaryLighter,
                        onSelected: (_) => setState(() => _type = t),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Address Section
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Address Details', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Street / Full Address',
                    hint: 'Building, Industrial Area, Road',
                    controller: _addressCtrl,
                    maxLines: 2,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: 'City',
                          hint: 'Bengaluru',
                          controller: _cityCtrl,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppTextField(
                          label: 'State',
                          hint: 'Karnataka',
                          controller: _stateCtrl,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: 'Pincode',
                          hint: '560022',
                          controller: _zipcodeCtrl,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppTextField(
                          label: 'Country',
                          hint: 'India',
                          controller: _countryCtrl,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Point of Contact Section
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Point of Contact (optional)', style: AppTypography.h4),
                  const SizedBox(height: 2),
                  Text(
                    'Additional POC fields activate when a contact name is entered.',
                    style: AppTypography.caption,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Contact Person Name',
                    hint: 'e.g. Naveen Rao',
                    controller: _pocNameCtrl,
                    onChanged: (_) => setState(() {}),
                  ),
                  if (pocHasName) ...[
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'Designation',
                      hint: 'Accounts Manager',
                      controller: _pocDesignationCtrl,
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'Contact Mobile',
                      hint: 'Phone number',
                      controller: _pocMobileCtrl,
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'Contact Email',
                      hint: 'name@supplier.com',
                      controller: _pocEmailCtrl,
                      keyboardType: TextInputType.emailAddress,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Notes & Custom Fields
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppTextField(
                    label: 'Internal Notes',
                    hint: 'Credit terms, dispatch preferences...',
                    controller: _notesCtrl,
                    maxLines: 3,
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text('Custom Fields', style: AppTypography.h4)),
                      TextButton.icon(
                        onPressed: () => _openManageCustomFields(defs),
                        icon: const Icon(Icons.settings_outlined, size: 16),
                        label: const Text('Manage'),
                      ),
                    ],
                  ),
                  if (defs.isEmpty)
                    Text('No custom fields configured.', style: AppTypography.caption)
                  else
                    ...defs.map((def) => _buildCustomFieldInput(def)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomFieldInput(CustomFieldDefinition def) {
    final val = _customFieldValues[def.id] ?? '';
    final title = def.required ? '${def.labelName} *' : def.labelName;

    switch (def.type) {
      case CustomFieldType.boolean:
        final boolVal = val.toLowerCase() == 'true';
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title, style: AppTypography.bodyMedium),
          value: boolVal,
          activeThumbColor: AppColors.primary,
          onChanged: (checked) =>
              setState(() => _customFieldValues[def.id] = checked ? 'true' : 'false'),
        );
      case CustomFieldType.date:
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.tryParse(val) ?? DateTime.now(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) {
                setState(() => _customFieldValues[def.id] = DateFormat('yyyy-MM-dd').format(picked));
              }
            },
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: title,
                suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
              ),
              child: Text(val.isEmpty ? 'Select date' : val, style: AppTypography.bodyMedium),
            ),
          ),
        );
      case CustomFieldType.number:
      case CustomFieldType.text:
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: AppTextField(
            label: title,
            hint: 'Enter ${def.labelName}',
            controller: TextEditingController(text: val)
              ..selection = TextSelection.collapsed(offset: val.length),
            keyboardType: def.type == CustomFieldType.number
                ? const TextInputType.numberWithOptions(decimal: true)
                : TextInputType.text,
            onChanged: (v) => _customFieldValues[def.id] = v,
          ),
        );
    }
  }

  void _openManageCustomFields(List<CustomFieldDefinition> defs) {
    final labelCtrl = TextEditingController();
    CustomFieldType selectedType = CustomFieldType.text;
    bool required = false;

    AppBottomSheet.show(
      context: context,
      title: 'Supplier Custom Fields',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...defs.map((d) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(d.labelName, style: AppTypography.bodyMedium),
                    subtitle: Text(
                      '${d.type.name.toUpperCase()}${d.required ? ' · Required' : ''}${d.hasValues ? ' · In use (locked)' : ''}',
                      style: AppTypography.caption,
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: d.hasValues ? AppColors.textMuted : AppColors.error,
                      ),
                      onPressed: d.hasValues
                          ? () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Cannot delete a custom field that already has values.'),
                                ),
                              );
                            }
                          : () async {
                              await ref
                                  .read(supplierRepositoryProvider)
                                  .deleteCustomFieldDefinition(d.id);
                              ref.invalidate(supplierCustomFieldDefinitionsProvider);
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                    ),
                  );
                }),
                const Divider(height: 24),
                Text('Add New Field', style: AppTypography.h4),
                const SizedBox(height: 10),
                AppTextField(
                  label: 'Field Label',
                  hint: 'e.g. Bank IFSC Code',
                  controller: labelCtrl,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: CustomFieldType.values.map((t) {
                    return ChoiceChip(
                      label: Text(t.name.toUpperCase()),
                      selected: selectedType == t,
                      onSelected: (_) => setModalState(() => selectedType = t),
                    );
                  }).toList(),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Required field', style: AppTypography.bodyMedium),
                  value: required,
                  onChanged: (v) => setModalState(() => required = v ?? false),
                ),
                const SizedBox(height: 10),
                AppButton(
                  text: 'Add Field Definition',
                  isFullWidth: true,
                  onPressed: () async {
                    final label = labelCtrl.text.trim();
                    if (label.isEmpty) return;
                    final fieldName = label
                        .toLowerCase()
                        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
                        .replaceAll(RegExp(r'^_|_$'), '');
                    await ref.read(supplierRepositoryProvider).upsertCustomFieldDefinition(
                          CustomFieldDefinition(
                            id: '',
                            fieldName: fieldName,
                            labelName: label,
                            type: selectedType,
                            required: required,
                          ),
                        );
                    ref.invalidate(supplierCustomFieldDefinitionsProvider);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
