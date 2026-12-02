import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../purchases/data/providers/purchase_providers.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class GstBusinessSettingsScreen extends ConsumerStatefulWidget {
  const GstBusinessSettingsScreen({super.key});

  @override
  ConsumerState<GstBusinessSettingsScreen> createState() =>
      _GstBusinessSettingsScreenState();
}

class _GstBusinessSettingsScreenState
    extends ConsumerState<GstBusinessSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _legalNameCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();

  String? _lastConfigKey;
  bool _initiallyGstRegistered = true;
  bool _isGstRegistered = true;
  double _defaultGstRate = 18.0;
  bool _includeGstOnInvoices = true;
  bool _saving = false;

  @override
  void dispose() {
    _legalNameCtrl.dispose();
    _gstinCtrl.dispose();
    _stateCtrl.dispose();
    super.dispose();
  }

  void _populate(GstConfigSettings cfg) {
    final key =
        '${cfg.isGstRegistered}|${cfg.gstin}|${cfg.legalBusinessName}|${cfg.stateName}|${cfg.defaultGstRate}|${cfg.includeGstOnInvoices}';
    if (_lastConfigKey == key) return;
    _lastConfigKey = key;
    _initiallyGstRegistered = cfg.isGstRegistered;
    _isGstRegistered = cfg.isGstRegistered;
    _legalNameCtrl.text = cfg.legalBusinessName;
    _gstinCtrl.text = cfg.gstin;
    _stateCtrl.text = cfg.stateName;
    _defaultGstRate = cfg.defaultGstRate;
    _includeGstOnInvoices = cfg.includeGstOnInvoices;
  }

  Future<bool> _confirmDisableGst() async {
    final confirmCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isMatch = confirmCtrl.text.trim().toUpperCase() == 'CONFIRM';
          return AlertDialog(
            title: const Text('Switch to Non-GST Mode?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Disabling GST registration removes GST tax computation across POS billing and invoices. Type CONFIRM to proceed.',
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Type CONFIRM *',
                    hintText: 'CONFIRM',
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                onPressed: isMatch ? () => Navigator.of(ctx).pop(true) : null,
                child: const Text('Switch to Non-GST'),
              ),
            ],
          );
        },
      ),
    );
    confirmCtrl.dispose();
    return ok == true;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_initiallyGstRegistered && !_isGstRegistered) {
      final confirmed = await _confirmDisableGst();
      if (!confirmed || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      final saved = await ref.read(settingsRepositoryProvider).saveGstConfig(
            GstConfigSettings(
              isGstRegistered: _isGstRegistered,
              gstin: _gstinCtrl.text.trim().toUpperCase(),
              legalBusinessName: _legalNameCtrl.text.trim(),
              stateName: _stateCtrl.text.trim(),
              defaultGstRate: _defaultGstRate,
              includeGstOnInvoices:
                  _isGstRegistered ? _includeGstOnInvoices : false,
            ),
          );
      final currentShop = ref.read(authControllerProvider).currentShop;
      if (currentShop != null) {
        ref.read(authControllerProvider.notifier).updateCurrentShopInMemory(
              currentShop.copyWith(
                name: saved.legalBusinessName,
                state: saved.stateName.isNotEmpty ? saved.stateName : currentShop.state,
                gstin: saved.isGstRegistered ? saved.gstin : null,
                clearGstin: !saved.isGstRegistered,
              ),
            );
      }
      ref.read(purchaseSettingsProvider.notifier).state = ref
          .read(purchaseSettingsProvider)
          .copyWith(isGstRegistered: saved.isGstRegistered);
      ref.invalidate(shopProfileProvider);
      ref.read(settingsDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Business & GST settings saved.'),
          backgroundColor: AppColors.success,
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Invalid argument(s): ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gstAsync = ref.watch(gstConfigProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Business & GST Settings')),
      body: gstAsync.when(
        data: (cfg) {
          _populate(cfg);
          return SafeArea(
            top: false,
            child: Form(
              key: _formKey,
              child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Text('Tax Registration Mode', style: AppTypography.label),
                const SizedBox(height: AppSpacing.sm),
                _modeCard(
                  title: 'GST Registered Entity',
                  desc:
                      'Enable if you hold a valid 15-digit GSTIN. Product GST slabs and CGST/SGST breakups appear on invoices.',
                  selected: _isGstRegistered,
                  onTap: () => setState(() => _isGstRegistered = true),
                ),
                const SizedBox(height: AppSpacing.sm),
                _modeCard(
                  title: 'Non-GST Registered',
                  desc:
                      'Operate as an unregistered composition/exempt store without GSTIN or tax breakup on customer bills.',
                  selected: !_isGstRegistered,
                  onTap: () => setState(() => _isGstRegistered = false),
                ),
                const SizedBox(height: AppSpacing.md),

                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Business Entity Details', style: AppTypography.h4),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        label: 'Legal Business Name *',
                        controller: _legalNameCtrl,
                        validator: (val) =>
                            (val == null || val.trim().isEmpty) ? 'Business name required' : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        label: 'Registered State',
                        controller: _stateCtrl,
                      ),
                      if (_isGstRegistered) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppTextField(
                          label: '15-Digit GSTIN (${_gstinCtrl.text.trim().length}/15) *',
                          hint: '29ABCDE1234F1Z5',
                          controller: _gstinCtrl,
                          onChanged: (_) => setState(() {}),
                          validator: (val) {
                            if (!_isGstRegistered) return null;
                            final trimmed = (val ?? '').trim().toUpperCase();
                            if (!GstConfigSettings.isValidGstin(trimmed)) {
                              return 'Enter valid 15-character GSTIN (e.g. 29ABCDE1234F1Z5)';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text('Default Product GST Slab', style: AppTypography.label),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: 8,
                          children: [0.0, 5.0, 12.0, 18.0, 28.0].map((rate) {
                            final active = _defaultGstRate == rate;
                            return ChoiceChip(
                              label: Text('${rate.toStringAsFixed(0)}%'),
                              selected: active,
                              selectedColor: AppColors.primaryLighter,
                              onSelected: (_) => setState(() => _defaultGstRate = rate),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          value: _includeGstOnInvoices,
                          activeTrackColor: AppColors.primary,
                          title: Text(
                            'Show CGST / SGST breakup on invoices',
                            style: AppTypography.bodyMedium,
                          ),
                          onChanged: (v) => setState(() => _includeGstOnInvoices = v),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                AppButton(
                  text: 'Save Tax Settings',
                  isFullWidth: true,
                  isLoading: _saving,
                  onPressed: _save,
                ),
                ],
              ),
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  Widget _modeCard({
    required String title,
    required String desc,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return AppCard(
      borderColor: selected ? AppColors.primary : AppColors.border,
      backgroundColor: selected ? AppColors.primaryLighter.withValues(alpha: 0.55) : AppColors.surface,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
            color: selected ? AppColors.primary : AppColors.textMuted,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.h4),
                const SizedBox(height: 3),
                Text(desc, style: AppTypography.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
