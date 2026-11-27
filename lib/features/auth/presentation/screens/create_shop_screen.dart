import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/models/shop_model.dart';
import '../controllers/auth_controller.dart';

class CreateShopScreen extends ConsumerStatefulWidget {
  const CreateShopScreen({super.key});

  @override
  ConsumerState<CreateShopScreen> createState() => _CreateShopScreenState();
}

class _CreateShopScreenState extends ConsumerState<CreateShopScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _zipCtrl = TextEditingController();
  final _landmarkCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();

  final Set<String> _selectedCategories = {'Electronics & Mobiles'};
  String _businessType = 'SOLO_PROPRIETOR';
  bool _gstRegistered = false;
  bool _visibleOnline = true;
  bool _saving = false;
  String? _formError;

  static const _defaultCategories = [
    'Electronics & Mobiles',
    'Groceries & Food',
    'Clothing & Apparel',
    'Home & Furniture',
    'Health & Beauty',
    'Pharmacy & Wellness',
    'Hardware & Electrical',
    'Stationery & Books',
    'Bakery & Dairy',
    'General Retail',
  ];

  static const _businessTypes = [
    ('SOLO_PROPRIETOR', 'Sole Proprietorship'),
    ('PARTNERSHIP', 'Partnership Firm'),
    ('PRIVATE_LIMITED', 'Private Limited (Pvt Ltd)'),
    ('LLP', 'Limited Liability Partnership (LLP)'),
  ];

  List<String> _predefinedCategories = _defaultCategories;

  @override
  void initState() {
    super.initState();
    _loadPredefinedCategories();
  }

  Future<void> _loadPredefinedCategories() async {
    try {
      final fetched = await ref
          .read(settingsRepositoryProvider)
          .getPredefinedShopCategories();
      if (!mounted || fetched.isEmpty) return;
      setState(() {
        _predefinedCategories = {
          ...fetched,
          ..._defaultCategories,
        }.toList();
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _zipCtrl.dispose();
    _landmarkCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _gstinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _formError = null);

    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedCategories.isEmpty) {
      setState(() => _formError = 'Select at least one business category.');
      return;
    }

    final enteredName = _nameCtrl.text.trim();
    final existingShops = ref.read(authControllerProvider).availableShops;
    if (existingShops.any(
      (s) => s.name.trim().toLowerCase() == enteredName.toLowerCase(),
    )) {
      setState(
        () => _formError =
            'A store named "$enteredName" already exists in your workspace.',
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final phone = _phoneCtrl.text.trim();
      final email = _emailCtrl.text.trim();
      final categoriesList = _selectedCategories.toList();

      final created = await ref.read(authControllerProvider.notifier).createShop(
            ShopModel(
              id: '',
              name: enteredName,
              description: _descCtrl.text.trim().isEmpty
                  ? null
                  : _descCtrl.text.trim(),
              category: categoriesList.first,
              categories: categoriesList,
              businessType: _businessType,
              addressLine: _addressCtrl.text.trim(),
              city: _cityCtrl.text.trim(),
              state: _stateCtrl.text.trim(),
              zipCode: _zipCtrl.text.trim(),
              landmark: _landmarkCtrl.text.trim().isEmpty
                  ? null
                  : _landmarkCtrl.text.trim(),
              mobileNumbers: phone.isEmpty ? const [] : [phone],
              emails: email.isEmpty ? const [] : [email],
              gstin: _gstRegistered
                  ? _gstinCtrl.text.trim().toUpperCase()
                  : null,
              visibleOnline: _visibleOnline,
            ),
          );

      if (!mounted) return;
      if (created == null) {
        final serverErr = ref.read(authControllerProvider).error;
        setState(
          () => _formError =
              serverErr ?? 'Could not create shop. Please verify fields and retry.',
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Store "${created.name}" created and activated!'),
          backgroundColor: AppColors.success,
        ),
      );
      context.go('/');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Open a New Store')),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              if (_formError != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _formError!,
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Store Identity & Entity', style: AppTypography.h4),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      label: 'Store Name *',
                      hint: 'e.g. Sharma Supermart Koramangala',
                      controller: _nameCtrl,
                      validator: (val) {
                        final t = (val ?? '').trim();
                        if (t.isEmpty) return 'Store name is required';
                        if (t.length < 2) return 'Enter at least 2 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      label: 'Business Description (Optional)',
                      hint: 'Retail store specialties and products',
                      controller: _descCtrl,
                      maxLines: 2,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    DropdownButtonFormField<String>(
                      initialValue: _businessType,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Business Entity Type *'),
                      items: _businessTypes
                          .map(
                            (t) => DropdownMenuItem(
                              value: t.$1,
                              child: Text(t.$2, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _businessType = v);
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text('Business Categories *', style: AppTypography.label),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _predefinedCategories.map((cat) {
                        final selected = _selectedCategories.contains(cat);
                        return FilterChip(
                          label: Text(cat),
                          selected: selected,
                          selectedColor: AppColors.primaryLighter,
                          onSelected: (next) {
                            setState(() {
                              if (next) {
                                _selectedCategories.add(cat);
                              } else {
                                _selectedCategories.remove(cat);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Address & Contact Information', style: AppTypography.h4),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      label: 'Street / Full Address *',
                      hint: '42 100 Ft Rd, Indiranagar',
                      controller: _addressCtrl,
                      validator: (val) => (val == null || val.trim().isEmpty)
                          ? 'Street address is required'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: AppTextField(
                            label: 'PIN Code *',
                            hint: '560038',
                            controller: _zipCtrl,
                            keyboardType: TextInputType.number,
                            validator: (val) {
                              final t = (val ?? '').trim();
                              if (!RegExp(r'^\d{6}$').hasMatch(t)) {
                                return '6-digit PIN required';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: AppTextField(
                            label: 'Landmark',
                            hint: 'Near Metro Station',
                            controller: _landmarkCtrl,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: AppTextField(
                            label: 'City / Locality *',
                            hint: 'Bengaluru',
                            controller: _cityCtrl,
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                    ? 'City is required'
                                    : null,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: AppTextField(
                            label: 'State *',
                            hint: 'Karnataka',
                            controller: _stateCtrl,
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                    ? 'State is required'
                                    : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: AppTextField(
                            label: 'Store Phone',
                            hint: '+91 98765 43210',
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            validator: (val) {
                              final t = (val ?? '').trim();
                              if (t.isEmpty) return null;
                              if (t.replaceAll(RegExp(r'\D'), '').length < 10) {
                                return 'Min 10 digits';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: AppTextField(
                            label: 'Contact Email',
                            hint: 'store@company.in',
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            validator: (val) {
                              final t = (val ?? '').trim();
                              if (t.isEmpty) return null;
                              if (!t.contains('@') || !t.contains('.')) {
                                return 'Invalid email';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tax Registration & Storefront', style: AppTypography.h4),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: _gstRegistered,
                      activeTrackColor: AppColors.primary,
                      title: Text(
                        'GST Registered Entity',
                        style: AppTypography.bodyMedium,
                      ),
                      onChanged: (v) => setState(() => _gstRegistered = v),
                    ),
                    if (_gstRegistered) ...[
                      AppTextField(
                        label: '15-Digit GSTIN *',
                        hint: '29ABCDE1234F1Z5',
                        controller: _gstinCtrl,
                        onChanged: (val) {
                          final detectedState =
                              GstConfigSettings.stateNameForGstin(val);
                          if (detectedState != null &&
                              _stateCtrl.text.trim().isEmpty) {
                            _stateCtrl.text = detectedState;
                          }
                        },
                        validator: (val) {
                          if (!_gstRegistered) return null;
                          if (!GstConfigSettings.isValidGstin(val ?? '')) {
                            return 'Enter valid 15-char Indian GSTIN (e.g. 29ABCDE1234F1Z5)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: _visibleOnline,
                      activeTrackColor: AppColors.primary,
                      title: Text(
                        'Enable Digital Storefront Online',
                        style: AppTypography.bodyMedium,
                      ),
                      onChanged: (v) => setState(() => _visibleOnline = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                text: 'Launch Store',
                isFullWidth: true,
                isLoading: _saving,
                onPressed: _saving ? null : _submit,
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
