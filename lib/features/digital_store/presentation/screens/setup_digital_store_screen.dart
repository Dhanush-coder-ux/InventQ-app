import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/digital_store_model.dart';
import '../../data/providers/digital_store_providers.dart';
import '../widgets/delivery_samples.dart';

/// 5-step Digital Store Setup / Edit Wizard matching `DigitalStoreForm.tsx`.
class SetupDigitalStoreScreen extends ConsumerStatefulWidget {
  final bool isEditMode;

  const SetupDigitalStoreScreen({super.key, this.isEditMode = false});

  @override
  ConsumerState<SetupDigitalStoreScreen> createState() =>
      _SetupDigitalStoreScreenState();
}

class _SetupDigitalStoreScreenState
    extends ConsumerState<SetupDigitalStoreScreen> {
  int _step = 0;
  bool _initialized = false;
  bool _launching = false;

  final _nameCtrl = TextEditingController();
  final _taglineCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _addrCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController(text: 'Grocery & Essentials');
  final _websiteCtrl = TextEditingController();
  final _instagramCtrl = TextEditingController();
  final _facebookCtrl = TextEditingController();
  final _gstCtrl = TextEditingController();

  bool _gstRegistered = false;
  String? _logoUrl;
  String? _bannerUrl;
  late List<StoreOperatingHour> _hours;
  StoreDeliveryConfig _delivery = const StoreDeliveryConfig();
  final Map<String, bool> _productSelection = {};

  @override
  void initState() {
    super.initState();
    _hours = WeekDay.values
        .map(
          (d) => StoreOperatingHour(
            day: d,
            isOpen: true,
            openTime: const TimeOfDay(hour: 9, minute: 0),
            closeTime: const TimeOfDay(hour: 21, minute: 0),
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _taglineCtrl,
      _descCtrl,
      _addrCtrl,
      _phoneCtrl,
      _emailCtrl,
      _categoryCtrl,
      _websiteCtrl,
      _instagramCtrl,
      _facebookCtrl,
      _gstCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _initFromProfile(
    DigitalStoreProfile profile,
    List<StoreCatalogEntry> entries,
  ) {
    if (_initialized) return;
    _initialized = true;
    _nameCtrl.text = profile.name;
    _taglineCtrl.text = profile.tagline;
    _descCtrl.text = profile.description;
    _addrCtrl.text = profile.address;
    _phoneCtrl.text = profile.contactPhone;
    _emailCtrl.text = profile.contactEmail;
    _categoryCtrl.text = profile.category;
    _websiteCtrl.text = profile.website ?? '';
    _instagramCtrl.text = profile.instagram ?? '';
    _facebookCtrl.text = profile.facebook ?? '';
    _gstRegistered = profile.gstRegistered;
    _gstCtrl.text = profile.gstNumber ?? '';
    _logoUrl = profile.logoUrl;
    _bannerUrl = profile.bannerUrl;
    _hours = List.from(profile.operatingHours);
    _delivery = profile.deliveryConfig;
    for (final e in entries) {
      _productSelection[e.product.id] = e.product.visibleOnline;
    }
  }

  Future<void> _pickAndUploadImage(String imageType) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null || !mounted) return;
    try {
      final url = await ref
          .read(digitalStoreRepositoryProvider)
          .uploadStoreImage(filePath: picked.path, imageType: imageType);
      if (!mounted) return;
      setState(() {
        if (imageType == 'logo') {
          _logoUrl = url ?? picked.path;
        } else {
          _bannerUrl = url ?? picked.path;
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Image upload failed: $e')),
      );
    }
  }

  Future<void> _finishWizard() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Store Name is required before launching.')),
      );
      setState(() => _step = 0);
      return;
    }

    setState(() => _launching = true);
    try {
      final repo = ref.read(digitalStoreRepositoryProvider);
      await repo.updateStoreDetails(
        name: _nameCtrl.text,
        tagline: _taglineCtrl.text,
        description: _descCtrl.text,
        address: _addrCtrl.text,
        contactPhone: _phoneCtrl.text,
        contactEmail: _emailCtrl.text,
        gstRegistered: _gstRegistered,
        gstNumber: _gstCtrl.text,
        category: _categoryCtrl.text,
        website: _websiteCtrl.text,
        instagram: _instagramCtrl.text,
        facebook: _facebookCtrl.text,
        logoUrl: _logoUrl,
        bannerUrl: _bannerUrl,
      );
      await repo.updateOperatingHours(_hours);
      await repo.updateDeliveryConfig(_delivery);

      final publishIds = _productSelection.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList();
      final hideIds = _productSelection.entries
          .where((e) => !e.value)
          .map((e) => e.key)
          .toList();
      if (publishIds.isNotEmpty) {
        await repo.bulkToggleProductVisibility(publishIds, true);
      }
      if (hideIds.isNotEmpty) {
        await repo.bulkToggleProductVisibility(hideIds, false);
      }
      await repo.setStoreVisibility(true);

      ref.read(digitalStoreVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Digital Store setup saved & launched live!'),
          backgroundColor: AppColors.success,
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Setup failed: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  Widget _previewThumb(String? pathOrUrl, IconData fallbackIcon) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) {
      return Icon(fallbackIcon, color: AppColors.primary, size: 28);
    }
    final isHttp = pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://');
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: isHttp
          ? Image.network(
              pathOrUrl,
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Icon(fallbackIcon, size: 28),
            )
          : Image.file(
              File(pathOrUrl),
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Icon(fallbackIcon, size: 28),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(digitalStoreProfileProvider);
    final entriesAsync = ref.watch(storeCatalogEntriesProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.isEditMode ? 'Edit Store Setup' : 'Digital Store Setup'),
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (profile) {
          final entries = entriesAsync.valueOrNull ?? const <StoreCatalogEntry>[];
          _initFromProfile(profile, entries);

          return Stepper(
            currentStep: _step,
            onStepTapped: (i) => setState(() => _step = i),
            controlsBuilder: (ctx, details) {
              final isLast = _step == 4;
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      Expanded(
                        child: AppButton(
                          text: 'Back',
                          variant: AppButtonVariant.outline,
                          onPressed: () => setState(() => _step -= 1),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: AppButton(
                        text: isLast ? 'Confirm & Launch' : 'Next Step',
                        isLoading: _launching,
                        onPressed: isLast
                            ? _finishWizard
                            : () => setState(() => _step += 1),
                      ),
                    ),
                  ],
                ),
              );
            },
            steps: [
              Step(
                title: const Text('1. Basic Details & Media'),
                isActive: _step >= 0,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(labelText: 'Store Name *'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _taglineCtrl,
                      decoration: const InputDecoration(labelText: 'Tagline'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _categoryCtrl,
                      decoration: const InputDecoration(labelText: 'Category'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _addrCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Store Address'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _phoneCtrl,
                            decoration: const InputDecoration(labelText: 'Phone'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _emailCtrl,
                            decoration: const InputDecoration(labelText: 'Email'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _websiteCtrl,
                      decoration: const InputDecoration(labelText: 'Website URL'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickAndUploadImage('logo'),
                            icon: _previewThumb(_logoUrl, Icons.storefront_outlined),
                            label: const Text('Store Logo'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickAndUploadImage('banner'),
                            icon: _previewThumb(_bannerUrl, Icons.panorama_outlined),
                            label: const Text('Cover Banner'),
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('GST Registered Business'),
                      value: _gstRegistered,
                      onChanged: (v) => setState(() => _gstRegistered = v),
                    ),
                    if (_gstRegistered)
                      TextFormField(
                        controller: _gstCtrl,
                        decoration: const InputDecoration(labelText: 'GSTIN'),
                      ),
                  ],
                ),
              ),
              Step(
                title: const Text('2. Operating Hours'),
                isActive: _step >= 1,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: const Text('Mon–Fri Only'),
                          onPressed: () {
                            setState(() {
                              _hours = _hours
                                  .map(
                                    (h) => h.copyWith(
                                      isOpen: h.day != WeekDay.saturday &&
                                          h.day != WeekDay.sunday,
                                    ),
                                  )
                                  .toList();
                            });
                          },
                        ),
                        ActionChip(
                          label: const Text('All 7 Days'),
                          onPressed: () {
                            setState(() {
                              _hours = _hours
                                  .map((h) => h.copyWith(isOpen: true))
                                  .toList();
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ..._hours.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final h = entry.value;
                      return SwitchListTile.adaptive(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(h.day.label),
                        subtitle: Text(h.formattedRange),
                        value: h.isOpen,
                        onChanged: (v) {
                          setState(() => _hours[idx] = h.copyWith(isOpen: v));
                        },
                      );
                    }),
                  ],
                ),
              ),
              Step(
                title: const Text('3. Delivery & Pickup'),
                isActive: _step >= 2,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Store Pickup'),
                      value: _delivery.pickupEnabled,
                      onChanged: (v) => setState(
                        () => _delivery = _delivery.copyWith(pickupEnabled: v),
                      ),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Local Delivery'),
                      subtitle: Text(
                        '${_delivery.pricingModel.label} · Up to ${_delivery.maxRadiusKm.toStringAsFixed(0)} km',
                      ),
                      value: _delivery.deliveryEnabled,
                      onChanged: (v) => setState(
                        () => _delivery = _delivery.copyWith(deliveryEnabled: v),
                      ),
                    ),
                    if (_delivery.deliveryEnabled) ...[
                      TextFormField(
                        initialValue: _delivery.maxRadiusKm.toStringAsFixed(0),
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Delivery Radius (km)'),
                        onChanged: (val) {
                          final v = double.tryParse(val.trim());
                          if (v != null && v > 0) {
                            setState(
                              () => _delivery = _delivery.copyWith(maxRadiusKm: v),
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: _delivery.baseCharge.toStringAsFixed(0),
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Base Delivery Fee (₹)'),
                        onChanged: (val) {
                          final v = double.tryParse(val.trim());
                          if (v != null && v >= 0) {
                            setState(
                              () => _delivery = _delivery.copyWith(baseCharge: v),
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      DeliverySamples(
                        base: _delivery.baseDistanceKm,
                        step: _delivery.extraDistanceStepKm,
                        fee: _delivery.baseCharge,
                        extra: _delivery.extraChargePerStep,
                        radius: _delivery.maxRadiusKm,
                      ),
                    ],
                  ],
                ),
              ),
              Step(
                title: const Text('4. Online Products'),
                isActive: _step >= 3,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select products to list online (requires at least 1 product photo).',
                      style: AppTypography.caption,
                    ),
                    const SizedBox(height: 8),
                    if (entries.isEmpty)
                      Text('No products in catalog yet.', style: AppTypography.caption)
                    else
                      ...entries.take(25).map((entry) {
                        final p = entry.product;
                        final selected = _productSelection[p.id] ?? p.visibleOnline;
                        final hasImage = p.imageUrls.isNotEmpty;
                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: selected,
                          title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            hasImage
                                ? '${p.categoryName} · ₹${p.sellingPrice.toStringAsFixed(0)}'
                                : 'Missing image — upload photo before enabling',
                            style: TextStyle(
                              fontSize: 11,
                              color: hasImage ? AppColors.textSecondary : AppColors.error,
                            ),
                          ),
                          onChanged: (val) {
                            if (val == true && !hasImage) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Upload at least 1 photo on "${p.name}" before publishing online.',
                                  ),
                                ),
                              );
                              return;
                            }
                            setState(() => _productSelection[p.id] = val ?? false);
                          },
                        );
                      }),
                  ],
                ),
              ),
              Step(
                title: const Text('5. Review & Launch'),
                isActive: _step >= 4,
                content: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(_nameCtrl.text.trim(), style: AppTypography.h4)),
                          const AppBadge(label: 'READY', type: AppBadgeType.success),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('Category: ${_categoryCtrl.text.trim()}'),
                      Text('Address: ${_addrCtrl.text.trim()}'),
                      Text('Open Days: ${_hours.where((h) => h.isOpen).length}/7 days'),
                      Text(
                        'Delivery: ${_delivery.deliveryEnabled ? '${_delivery.maxRadiusKm.toStringAsFixed(0)} km (₹${_delivery.baseCharge.toStringAsFixed(0)})' : 'Disabled'} · Pickup: ${_delivery.pickupEnabled ? 'On' : 'Off'}',
                      ),
                      Text(
                        'Online Products: ${_productSelection.values.where((v) => v).length}',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
