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
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController(text: 'Karnataka');
  final _zipCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();

  String _selectedCategory = 'Electronics & Mobiles';
  bool _gstRegistered = false;
  bool _visibleOnline = true;
  bool _saving = false;

  static const _categories = [
    'Electronics & Mobiles',
    'Groceries & Food',
    'Clothing & Apparel',
    'Home & Furniture',
    'Health & Beauty',
    'General Retail',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _zipCtrl.dispose();
    _gstinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);

    try {
      final created = await ref.read(authControllerProvider.notifier).createShop(
            ShopModel(
              id: '',
              name: _nameCtrl.text.trim(),
              category: _selectedCategory,
              addressLine: _addressCtrl.text.trim(),
              city: _cityCtrl.text.trim(),
              state: _stateCtrl.text.trim(),
              zipCode: _zipCtrl.text.trim(),
              gstin: _gstRegistered ? _gstinCtrl.text.trim().toUpperCase() : null,
              visibleOnline: _visibleOnline,
            ),
          );
      if (created == null || !mounted) return;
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
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Store Identity', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    label: 'Store Name *',
                    hint: 'e.g. Sharma Supermart Koramangala',
                    controller: _nameCtrl,
                    validator: (val) =>
                        (val == null || val.trim().isEmpty) ? 'Store name is required' : null,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text('Primary Category *', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _categories.map((cat) {
                      return ChoiceChip(
                        label: Text(cat),
                        selected: _selectedCategory == cat,
                        selectedColor: AppColors.primaryLighter,
                        onSelected: (_) => setState(() => _selectedCategory = cat),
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
                  Text('Location & Tax', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: AppTextField(
                          label: 'Street Address',
                          hint: '42 100 Ft Rd',
                          controller: _addressCtrl,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        flex: 2,
                        child: AppTextField(
                          label: 'PIN Code',
                          hint: '560038',
                          controller: _zipCtrl,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: 'City / Locality',
                          hint: 'Koramangala, Bengaluru',
                          controller: _cityCtrl,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppTextField(
                          label: 'State',
                          controller: _stateCtrl,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _gstRegistered,
                    activeTrackColor: AppColors.primary,
                    title: Text('GST Registered Entity', style: AppTypography.bodyMedium),
                    onChanged: (v) => setState(() => _gstRegistered = v),
                  ),
                  if (_gstRegistered) ...[
                    AppTextField(
                      label: '15-Digit GSTIN *',
                      hint: '29ABCDE1234F1Z5',
                      controller: _gstinCtrl,
                      validator: (val) {
                        if (!_gstRegistered) return null;
                        if (!GstConfigSettings.isValidGstin(val ?? '')) {
                          return 'Enter valid 15-character GSTIN (e.g. 29ABCDE1234F1Z5)';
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
                    title: Text('Enable Digital Storefront Online', style: AppTypography.bodyMedium),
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
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
