import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/models/shop_model.dart';
import '../../data/repositories/shop_location_search.dart';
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

  final _locationCtrl = TextEditingController();
  final _selectedCategories = <String>{};
  Map<String, String> _categories = {};
  bool _categoriesLoading = true;
  bool _categoryLoadFailed = false;
  List<ShopLocation> _locations = [];
  ShopLocation? _selectedLocation;
  String? _locationMessage;
  int _searchVersion = 0;
  bool _searching = false;
  bool _gstRegistered = false;
  bool _visibleOnline = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _categoriesLoading = true;
      _categoryLoadFailed = false;
    });
    try {
      final Map<String, String> categories;
      if (ref.read(appDataModeProvider) == DataSourceMode.mock) {
        final names = await ref
            .read(settingsRepositoryProvider)
            .getPredefinedShopCategories();
        categories = {for (final name in names) name: name};
      } else {
        final response = await ref
            .read(apiClientProvider)
            .get(ApiEndpoints.catalogShopCategories);
        categories = {
          for (final row in ApiResponseParser.extractList(response))
            if (row['code'] case final String code when code.trim().isNotEmpty)
              code: (row['name'] as String?) ?? code,
        };
      }
      if (mounted) setState(() => _categories = categories);
    } catch (_) {
      if (mounted) setState(() => _categoryLoadFailed = true);
    } finally {
      if (mounted) setState(() => _categoriesLoading = false);
    }
  }

  Future<void> _pickCategories(FormFieldState<Set<String>> field) async {
    final draft = {..._selectedCategories};
    var query = '';
    final selection = await AppBottomSheet.show<Set<String>>(
      context: context,
      title: 'Business Categories',
      child: StatefulBuilder(
        builder: (context, updateSheet) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            children: [
              AppTextField(
                hint: 'Search categories',
                prefixIcon: const Icon(Icons.search),
                onChanged: (value) =>
                    updateSheet(() => query = value.trim().toLowerCase()),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final option in _categories.entries)
                      if (option.value.toLowerCase().contains(query))
                        CheckboxListTile(
                          title: Text(option.value),
                          value: draft.contains(option.key),
                          onChanged: (checked) => updateSheet(() {
                            if (checked == true) {
                              draft.add(option.key);
                            } else {
                              draft.remove(option.key);
                            }
                          }),
                        ),
                  ],
                ),
              ),
              AppButton(
                text: 'Apply',
                onPressed: () => Navigator.pop(context, draft),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || !field.mounted || selection == null) return;
    setState(
      () => _selectedCategories
        ..clear()
        ..addAll(selection),
    );
    field.didChange(selection);
  }

  Future<void> _searchLocation() async {
    final query = _locationCtrl.text.trim();
    if (_searching) return;
    if (query.length < 3) {
      setState(
        () => _locationMessage = 'Enter at least 3 characters to search.',
      );
      return;
    }
    final version = ++_searchVersion;
    setState(() {
      _searching = true;
      _locations = [];
      _locationMessage = null;
    });
    try {
      final results = await ref.read(shopLocationSearchProvider)(query);
      if (!mounted || version != _searchVersion) return;
      setState(() {
        _locations = results;
        if (results.isEmpty) {
          _locationMessage = 'No places found. Try a nearby landmark or city.';
        }
      });
    } catch (_) {
      if (!mounted || version != _searchVersion) return;
      setState(
        () => _locationMessage =
            'Location search is unavailable. You can enter the address manually.',
      );
    } finally {
      if (mounted && version == _searchVersion) {
        setState(() => _searching = false);
      }
    }
  }

  void _selectLocation(ShopLocation location) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedLocation = location;
      _locations = [];
      _addressCtrl.text = location.address;
      _cityCtrl.text = location.city;
      _stateCtrl.text = location.state;
      _zipCtrl.text = location.postcode;
    });
  }

  @override
  void dispose() {
    _locationCtrl.dispose();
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
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedCategories.isEmpty) {
      ToastService.warning('Select at least one business category.');
      return;
    }

    final enteredName = _nameCtrl.text.trim();
    final existingShops = ref.read(authControllerProvider).availableShops;
    if (existingShops.any(
      (s) => s.name.trim().toLowerCase() == enteredName.toLowerCase(),
    )) {
      ToastService.warning(
        'A store named "$enteredName" already exists in your workspace.',
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final phone = _phoneCtrl.text.trim();
      final email = _emailCtrl.text.trim();
      final categoriesList = _selectedCategories.toList();

      final created = await ref
          .read(authControllerProvider.notifier)
          .createShop(
            ShopModel(
              id: '',
              name: enteredName,
              description: _descCtrl.text.trim().isEmpty
                  ? null
                  : _descCtrl.text.trim(),
              category: categoriesList.first,
              categories: categoriesList,
              latitude: _selectedLocation?.latitude,
              longitude: _selectedLocation?.longitude,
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
        ToastService.error(
          serverErr ?? 'Could not create shop. Please verify fields and retry.',
        );
        return;
      }

      ToastService.success('Store "${created.name}" created and activated!');
      context.go('/');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Create Shop')),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Shop Identity', style: AppTypography.h4),
                      const SizedBox(height: AppSpacing.sm),
                      AppTextField(
                        label: 'Store Name *',
                        hint: 'e.g. Sharma Supermart Koramangala',
                        controller: _nameCtrl,
                        validator: (val) {
                          final t = (val ?? '').trim();
                          if (t.isEmpty) return 'Store name is required';
                          if (t.length < 2) {
                            return 'Enter at least 2 characters';
                          }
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
                      FormField<Set<String>>(
                        validator: (_) => _selectedCategories.isEmpty
                            ? 'Select at least one business category'
                            : null,
                        builder: (field) => InkWell(
                          onTap: _categoriesLoading
                              ? null
                              : _categoryLoadFailed
                              ? _loadCategories
                              : _categories.isEmpty
                              ? null
                              : () => _pickCategories(field),
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: 'Business Categories *',
                              errorText: field.errorText,
                              suffixIcon: const Icon(Icons.arrow_drop_down),
                            ),
                            child: Text(
                              _categoriesLoading
                                  ? 'Loading categories…'
                                  : _categoryLoadFailed
                                  ? 'Could not load categories. Tap to retry.'
                                  : _categories.isEmpty
                                  ? 'No business categories available'
                                  : _selectedCategories.isEmpty
                                  ? 'Select categories'
                                  : _selectedCategories
                                        .map(
                                          (code) => _categories[code] ?? code,
                                        )
                                        .join(', '),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Contact & Location', style: AppTypography.h4),
                      const SizedBox(height: AppSpacing.sm),
                      AppTextField(
                        label: 'Search Location',
                        hint: 'Search for a place, street, or landmark',
                        controller: _locationCtrl,
                        suffixIcon: IconButton(
                          tooltip: 'Search location',
                          onPressed: _searching ? null : _searchLocation,
                          icon: const Icon(Icons.search),
                        ),
                        onSubmitted: (_) => _searchLocation(),
                        onChanged: (_) => setState(() {
                          _searchVersion++;
                          _searching = false;
                          _locations = [];
                          _locationMessage = null;
                        }),
                      ),
                      if (_searching) const LinearProgressIndicator(),
                      if (_locationMessage case final message?)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xs),
                          child: Text(message),
                        ),
                      for (final location in _locations)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.place_outlined),
                          title: Text(location.address),
                          onTap: () => _selectLocation(location),
                        ),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () => launchUrl(
                              Uri.https('www.openstreetmap.org', '/copyright'),
                            ),
                            child: const Text('© OpenStreetMap contributors'),
                          ),
                          if (_selectedLocation case final location?)
                            TextButton.icon(
                              onPressed: () => launchUrl(
                                Uri.https('www.openstreetmap.org', '/', {
                                  'mlat': '${location.latitude}',
                                  'mlon': '${location.longitude}',
                                }),
                              ),
                              icon: const Icon(Icons.map_outlined),
                              label: const Text('View on map'),
                            ),
                        ],
                      ),
                      AppTextField(
                        label: 'Street / Full Address *',
                        hint: '42 100 Ft Rd, Indiranagar',
                        controller: _addressCtrl,
                        maxLines: 2,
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
                                if (t.replaceAll(RegExp(r'\D'), '').length <
                                    10) {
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
                      Text('Legal & Tax', style: AppTypography.h4),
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
