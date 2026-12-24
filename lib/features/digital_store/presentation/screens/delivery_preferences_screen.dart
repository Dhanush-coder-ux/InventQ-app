import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/digital_store_model.dart';
import '../../data/providers/digital_store_providers.dart';
import '../widgets/delivery_samples.dart';

class DeliveryPreferencesScreen extends ConsumerStatefulWidget {
  const DeliveryPreferencesScreen({super.key});

  @override
  ConsumerState<DeliveryPreferencesScreen> createState() => _DeliveryPreferencesScreenState();
}

class _DeliveryPreferencesScreenState extends ConsumerState<DeliveryPreferencesScreen> {
  final _formKey = GlobalKey<FormState>();
  final _baseChargeCtrl = TextEditingController();
  final _baseKmCtrl = TextEditingController();
  final _extraStepKmCtrl = TextEditingController();
  final _extraChargeCtrl = TextEditingController();
  final _freeAboveCtrl = TextEditingController();
  final _radiusCtrl = TextEditingController();
  final _minOrderCtrl = TextEditingController();
  final _speedCtrl = TextEditingController();
  final _pickupSpeedCtrl = TextEditingController();
  final _pickupRadiusCtrl = TextEditingController();

  static const _speedPresets = [
    'Within 30 mins',
    'Within 1 hour',
    'Within 2 hours',
    'Same Day',
    'Next Day',
  ];

  bool _initialized = false;
  bool _pickupEnabled = true;
  bool _deliveryEnabled = true;
  DeliveryPricingModel _pricingModel = DeliveryPricingModel.distanceTiered;
  DeliveryFulfillmentMode _fulfillmentMode = DeliveryFulfillmentMode.inhouse;
  double _previewDistanceKm = 5.0;
  double _previewOrderTotal = 350.0;
  bool _saving = false;

  @override
  void dispose() {
    _baseChargeCtrl.dispose();
    _baseKmCtrl.dispose();
    _extraStepKmCtrl.dispose();
    _extraChargeCtrl.dispose();
    _freeAboveCtrl.dispose();
    _radiusCtrl.dispose();
    _minOrderCtrl.dispose();
    _speedCtrl.dispose();
    _pickupSpeedCtrl.dispose();
    _pickupRadiusCtrl.dispose();
    super.dispose();
  }

  void _initFromConfig(StoreDeliveryConfig cfg) {
    if (_initialized) return;
    _initialized = true;
    _pickupEnabled = cfg.pickupEnabled;
    _deliveryEnabled = cfg.deliveryEnabled;
    _pricingModel = cfg.pricingModel;
    _fulfillmentMode = cfg.deliveryBy;
    _baseChargeCtrl.text = cfg.baseCharge.toStringAsFixed(0);
    _baseKmCtrl.text = cfg.baseDistanceKm.toStringAsFixed(0);
    _extraStepKmCtrl.text = cfg.extraDistanceStepKm.toStringAsFixed(0);
    _extraChargeCtrl.text = cfg.extraChargePerStep.toStringAsFixed(0);
    _freeAboveCtrl.text = cfg.freeDeliveryThreshold.toStringAsFixed(0);
    _radiusCtrl.text = cfg.maxRadiusKm.toStringAsFixed(0);
    _minOrderCtrl.text = cfg.minOrderAmount.toStringAsFixed(0);
    _speedCtrl.text = cfg.estimatedSpeed;
    _pickupSpeedCtrl.text = cfg.pickupSpeed;
    _pickupRadiusCtrl.text = cfg.pickupRadiusKm.toStringAsFixed(0);
  }

  StoreDeliveryConfig _buildDraftConfig() {
    return StoreDeliveryConfig(
      pickupEnabled: _pickupEnabled,
      pickupSpeed: _pickupSpeedCtrl.text.trim().isEmpty ? 'Same Day' : _pickupSpeedCtrl.text.trim(),
      pickupRadiusKm: double.tryParse(_pickupRadiusCtrl.text.trim()) ?? 5,
      deliveryEnabled: _deliveryEnabled,
      pricingModel: _pricingModel,
      baseCharge: double.tryParse(_baseChargeCtrl.text.trim()) ?? 0,
      baseDistanceKm: double.tryParse(_baseKmCtrl.text.trim()) ?? 0,
      extraDistanceStepKm: double.tryParse(_extraStepKmCtrl.text.trim()) ?? 1,
      extraChargePerStep: double.tryParse(_extraChargeCtrl.text.trim()) ?? 0,
      freeDeliveryThreshold: double.tryParse(_freeAboveCtrl.text.trim()) ?? 0,
      maxRadiusKm: double.tryParse(_radiusCtrl.text.trim()) ?? 0,
      minOrderAmount: double.tryParse(_minOrderCtrl.text.trim()) ?? 0,
      estimatedSpeed: _speedCtrl.text.trim().isEmpty ? 'Within a day' : _speedCtrl.text.trim(),
      deliveryBy: _fulfillmentMode,
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref.read(digitalStoreRepositoryProvider).updateDeliveryConfig(_buildDraftConfig());
      ref.read(digitalStoreVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Delivery & Pickup settings saved.'),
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
    final profileAsync = ref.watch(digitalStoreProfileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Delivery & Pickup')),
      body: profileAsync.when(
        data: (profile) {
          _initFromConfig(profile.deliveryConfig);
          final previewConfig = _buildDraftConfig();
          final estimate = previewConfig.calculateFee(
            orderTotal: _previewOrderTotal,
            distanceKm: _previewDistanceKm,
          );

          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                // 1. Store Pickup Card
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.shopping_bag_outlined, color: AppColors.primary),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: Text('Store Pickup', style: AppTypography.h4)),
                          Switch.adaptive(
                            value: _pickupEnabled,
                            activeTrackColor: AppColors.primary,
                            onChanged: (v) => setState(() => _pickupEnabled = v),
                          ),
                        ],
                      ),
                      if (_pickupEnabled) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: _pickupSpeedCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Ready Time for Pickup',
                                  hintText: 'e.g. Ready in 30 mins',
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: TextFormField(
                                controller: _pickupRadiusCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Pickup Radius (km)',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // 2. Local Delivery Card
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.local_shipping_outlined, color: AppColors.info),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: Text('Local Delivery', style: AppTypography.h4)),
                          Switch.adaptive(
                            value: _deliveryEnabled,
                            activeTrackColor: AppColors.primary,
                            onChanged: (v) => setState(() => _deliveryEnabled = v),
                          ),
                        ],
                      ),
                      if (_deliveryEnabled) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text('Pricing Model', style: AppTypography.label),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: 8,
                          children: DeliveryPricingModel.values.map((m) {
                            return ChoiceChip(
                              label: Text(m.label),
                              selected: _pricingModel == m,
                              onSelected: (_) => setState(() => _pricingModel = m),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _baseChargeCtrl,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Base Fee (₹)',
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: TextFormField(
                                controller: _radiusCtrl,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Max Radius (km) *',
                                ),
                                validator: (val) {
                                  if (!_deliveryEnabled) return null;
                                  final r = double.tryParse((val ?? '').trim());
                                  if (r == null || r <= 0) return 'Must be > 0 km';
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                        if (_pricingModel == DeliveryPricingModel.distanceTiered) ...[
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _baseKmCtrl,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Base Distance (km)',
                                    helperText: 'Use km. Enter 0.5 for 500 m.',
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: TextFormField(
                                  controller: _extraStepKmCtrl,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Extra Step (km)',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            controller: _extraChargeCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Fee per extra step (₹)',
                              helperText: 'Charged once per started distance step',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          DeliverySamples(
                            base: previewConfig.baseDistanceKm,
                            step: previewConfig.extraDistanceStepKm,
                            fee: previewConfig.baseCharge,
                            extra: previewConfig.extraChargePerStep,
                            radius: previewConfig.maxRadiusKm,
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _freeAboveCtrl,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Free Above (₹)',
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: TextFormField(
                                controller: _minOrderCtrl,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Min Order (₹)',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text('Estimated Delivery Time', style: AppTypography.label),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _speedPresets.map((preset) {
                            return ChoiceChip(
                              label: Text(preset),
                              selected: _speedCtrl.text.trim() == preset,
                              onSelected: (_) => setState(() => _speedCtrl.text = preset),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextFormField(
                          controller: _speedCtrl,
                          decoration: const InputDecoration(labelText: 'Custom Estimated Time'),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text('Fulfillment By', style: AppTypography.label),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: 8,
                          children: DeliveryFulfillmentMode.values.map((mode) {
                            return ChoiceChip(
                              label: Text(mode.label),
                              selected: _fulfillmentMode == mode,
                              onSelected: (_) => setState(() => _fulfillmentMode = mode),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),

                if (_deliveryEnabled) ...[
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    backgroundColor: AppColors.primaryLighter.withValues(alpha: 0.45),
                    borderColor: AppColors.primaryLight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.calculate_outlined, size: 18, color: AppColors.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('Live Fee Calculator Preview', style: AppTypography.h4),
                            ),
                            AppBadge(
                              label: estimate.deliverable
                                  ? 'Fee: ₹${estimate.fee.toStringAsFixed(0)}'
                                  : 'Unavailable',
                              type: estimate.deliverable ? AppBadgeType.success : AppBadgeType.error,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(estimate.summary, style: AppTypography.bodySmall),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Distance: ${_previewDistanceKm.toStringAsFixed(1)} km · Cart Total: ₹${_previewOrderTotal.toStringAsFixed(0)}',
                          style: AppTypography.captionBold,
                        ),
                        Slider(
                          value: _previewDistanceKm,
                          min: 0.5,
                          max: 15,
                          divisions: 29,
                          activeColor: AppColors.primary,
                          onChanged: (v) => setState(() => _previewDistanceKm = v),
                        ),
                        Wrap(
                          spacing: 6,
                          children: [200.0, 350.0, 600.0].map((amt) {
                            return ChoiceChip(
                              label: Text('Cart ₹${amt.toStringAsFixed(0)}'),
                              selected: _previewOrderTotal == amt,
                              onSelected: (_) => setState(() => _previewOrderTotal = amt),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                AppButton(
                  text: 'Save Delivery Settings',
                  isFullWidth: true,
                  isLoading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}
