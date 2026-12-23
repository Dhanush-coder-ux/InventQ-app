import 'package:mobile_app/core/notifications/toast_service.dart';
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
  final Map<String, TextEditingController> _cfControllers = {};

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _gstinRegex = RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');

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
      ..._cfControllers.values,
    ]) {
      c.dispose();
    }
    _cfControllers.clear();
    super.dispose();
  }

  TextEditingController _cfControllerFor(CustomFieldDefinition def) {
    return _cfControllers.putIfAbsent(def.id, () {
      return TextEditingController(text: _customFieldValues[def.id] ?? '');
    });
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
    for (final v in s.customFields) {
      _customFieldValues[v.fieldId] = v.value;
      _cfControllers[v.fieldId]?.text = v.value;
    }
    if (s.contactPerson != null) {
      _pocNameCtrl.text = s.contactPerson!.name;
      _pocDesignationCtrl.text = s.contactPerson!.designation ?? '';
      _pocEmailCtrl.text = s.contactPerson!.email ?? '';
      _pocMobileCtrl.text = s.contactPerson!.mobileNumber ?? '';
    }
  }

  Future<void> _save(List<CustomFieldDefinition> defs) async {
    if (!_formKey.currentState!.validate()) return;

    // Contact person rule matching React SupplierForm.tsx
    if (_pocNameCtrl.text.trim().isNotEmpty &&
        _pocEmailCtrl.text.trim().isEmpty &&
        _pocMobileCtrl.text.trim().isEmpty) {
      ToastService.error('Provide contact person email or mobile number.');
      return;
    }

    // Validate required custom fields (boolean fields default to 'false' when untouched)
    for (final def in defs) {
      if (def.type == CustomFieldType.boolean) {
        _customFieldValues.putIfAbsent(def.id, () => 'false');
      }
      if (def.required) {
        final v = (_cfControllers[def.id]?.text ?? _customFieldValues[def.id] ?? '').trim();
        if (v.isEmpty) {
          ToastService.warning('${def.labelName} is required.');
          return;
        }
      }
    }

    setState(() => _saving = true);

    try {
      final repo = ref.read(supplierRepositoryProvider);
      final cfValues = defs
          .map((d) {
            final textVal = _cfControllers[d.id]?.text ?? _customFieldValues[d.id] ?? '';
            final clean = d.type == CustomFieldType.boolean
                ? (textVal.trim().isEmpty ? 'false' : textVal.trim())
                : textVal.trim();
            return CustomFieldValue(
              fieldId: d.id,
              label: d.labelName,
              value: clean,
            );
          })
          .where((cf) => cf.value.isNotEmpty)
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
        ToastService.success(_isEdit ? 'Supplier updated' : 'Supplier added');
        context.pop(saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ToastService.error('Error saving supplier: $e');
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
                    label: 'Mobile Number',
                    hint: '10-digit mobile number (required if no email)',
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    validator: (v) {
                      final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                      final emailClean = _emailCtrl.text.trim();
                      if (digits.isEmpty && emailClean.isEmpty) {
                        return 'Provide either a mobile number or an email address';
                      }
                      if (digits.isNotEmpty && (digits.length < 10 || digits.length > 15)) {
                        return 'Enter a valid 10–15 digit phone number';
                      }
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
                      if (clean.isNotEmpty && !_emailRegex.hasMatch(clean)) {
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
                      final clean = (v?.trim() ?? '').toUpperCase();
                      if (clean.isNotEmpty && !_gstinRegex.hasMatch(clean)) {
                        return 'Enter a valid 15-char GSTIN';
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
                          label: 'City *',
                          hint: 'Bengaluru',
                          controller: _cityCtrl,
                          validator: (v) =>
                              (v == null || v.trim().isEmpty)
                                  ? 'City is required'
                                  : null,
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
                          validator: (v) {
                            final clean = (v ?? '').trim();
                            if (clean.isNotEmpty &&
                                !RegExp(r'^\d{6}$').hasMatch(clean)) {
                              return 'Enter 6-digit pincode';
                            }
                            return null;
                          },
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
                      validator: (v) {
                        final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                        if (digits.isNotEmpty &&
                            (digits.length < 10 || digits.length > 15)) {
                          return 'Enter a valid 10–15 digit phone';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'Contact Email',
                      hint: 'name@supplier.com',
                      controller: _pocEmailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) {
                        final clean = v?.trim() ?? '';
                        if (clean.isNotEmpty && !_emailRegex.hasMatch(clean)) {
                          return 'Enter a valid contact email';
                        }
                        return null;
                      },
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
      case CustomFieldType.select:
        if (def.options.isNotEmpty) {
          final current = val.isNotEmpty ? val : def.defaultValue;
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: DropdownButtonFormField<String>(
              initialValue: def.options.contains(current) ? current : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: title),
              items: def.options
                  .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() => _customFieldValues[def.id] = v);
                }
              },
            ),
          );
        }
        final fallbackCtrl = _cfControllerFor(def);
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: AppTextField(
            label: title,
            hint: 'Enter ${def.labelName}',
            controller: fallbackCtrl,
            onChanged: (v) => _customFieldValues[def.id] = v,
          ),
        );
      case CustomFieldType.number:
      case CustomFieldType.text:
        final ctrl = _cfControllerFor(def);
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: AppTextField(
            label: title,
            hint: 'Enter ${def.labelName}',
            controller: ctrl,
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
    final optionsCtrl = TextEditingController();
    CustomFieldDefinition? editingDef;
    CustomFieldType selectedType = CustomFieldType.text;
    bool required = false;
    bool visibleOnline = false;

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
                      '${d.type.name.toUpperCase()}'
                      '${d.required ? ' · Required' : ''}'
                      '${d.visibleOnline ? ' · Online' : ''}'
                      '${d.hasValues ? ' · In use (type locked)' : ''}',
                      style: AppTypography.caption,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit field',
                          icon: const Icon(Icons.edit_outlined, size: 19),
                          onPressed: () {
                            setModalState(() {
                              editingDef = d;
                              labelCtrl.text = d.labelName;
                              selectedType = d.type;
                              required = d.required;
                              visibleOnline = d.visibleOnline;
                            });
                          },
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: d.hasValues ? AppColors.textMuted : AppColors.error,
                          ),
                          onPressed: d.hasValues
                              ? () {
                                  ToastService.warning('Cannot delete a custom field that already has values.');
                                }
                              : () async {
                                  await ref
                                      .read(supplierRepositoryProvider)
                                      .deleteCustomFieldDefinition(d.id);
                                  ref.invalidate(supplierCustomFieldDefinitionsProvider);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      editingDef != null ? 'Edit Field' : 'Add New Field',
                      style: AppTypography.h4,
                    ),
                    if (editingDef != null)
                      TextButton(
                        onPressed: () {
                          setModalState(() {
                            editingDef = null;
                            labelCtrl.clear();
                            selectedType = CustomFieldType.text;
                            required = false;
                            visibleOnline = false;
                          });
                        },
                        child: const Text('Cancel Edit'),
                      ),
                  ],
                ),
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
                    final locked = editingDef?.hasValues == true;
                    return ChoiceChip(
                      label: Text(t.name.toUpperCase()),
                      selected: selectedType == t,
                      onSelected: locked
                          ? null
                          : (_) => setModalState(() => selectedType = t),
                    );
                  }).toList(),
                ),
                if (selectedType == CustomFieldType.select) ...[
                  const SizedBox(height: 10),
                  AppTextField(
                    label: 'Dropdown Options (comma-separated)',
                    hint: 'Small, Medium, Large',
                    controller: optionsCtrl,
                  ),
                ],
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Required field', style: AppTypography.bodyMedium),
                  value: required,
                  onChanged: (v) => setModalState(() => required = v ?? false),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Visible Online', style: AppTypography.bodyMedium),
                  value: visibleOnline,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setModalState(() => visibleOnline = v),
                ),
                const SizedBox(height: 10),
                AppButton(
                  text: editingDef != null ? 'Update Field Definition' : 'Add Field Definition',
                  isFullWidth: true,
                  onPressed: () async {
                    final label = labelCtrl.text.trim();
                    if (label.isEmpty) return;
                    final fieldName = editingDef?.fieldName ??
                        label
                            .toLowerCase()
                            .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
                            .replaceAll(RegExp(r'^_|_$'), '');
                    final parsedOpts = optionsCtrl.text
                        .split(',')
                        .map((e) => e.trim())
                        .where((e) => e.isNotEmpty)
                        .toList();
                    await ref.read(supplierRepositoryProvider).upsertCustomFieldDefinition(
                          CustomFieldDefinition(
                            id: editingDef?.id ?? '',
                            fieldName: fieldName,
                            labelName: label,
                            type: selectedType,
                            required: required,
                            visibleOnline: visibleOnline,
                            hasValues: editingDef?.hasValues ?? false,
                            options: parsedOpts,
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
    ).whenComplete(() {
      labelCtrl.dispose();
      optionsCtrl.dispose();
    });
  }
}
