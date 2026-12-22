import 'package:mobile_app/core/notifications/toast_service.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../auth/data/repositories/shop_location_search.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class ShopProfileScreen extends ConsumerStatefulWidget {
  const ShopProfileScreen({super.key});

  @override
  ConsumerState<ShopProfileScreen> createState() => _ShopProfileScreenState();
}

class _ShopProfileScreenState extends ConsumerState<ShopProfileScreen> {
  final _picker = ImagePicker();
  bool _uploadingLogo = false;
  bool _uploadingBanner = false;

  Future<void> _removeImage(
    ShopProfileDetails profile, {
    required String imageType,
  }) async {
    final label = imageType == 'banner' ? 'Shop Banner' : 'Shop Logo';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove $label?'),
        content: Text('Remove the current $label from your shop profile?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      if (imageType == 'banner') {
        _uploadingBanner = true;
      } else {
        _uploadingLogo = true;
      }
    });
    try {
      final repo = ref.read(settingsRepositoryProvider);
      final updated = imageType == 'banner'
          ? profile.copyWith(clearBanner: true)
          : profile.copyWith(clearLogo: true);
      final saved = await repo.updateShopProfile(updated);
      _syncAuthShop(saved);
      ref.read(settingsDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ToastService.success('$label removed.');
    } catch (e) {
      if (!mounted) return;
      ToastService.error('Failed to remove $label: $e');
    } finally {
      if (mounted) {
        setState(() {
          _uploadingBanner = false;
          _uploadingLogo = false;
        });
      }
    }
  }

  Future<void> _pickAndUploadImage(
    ShopProfileDetails profile, {
    required String imageType,
  }) async {
    final hasExisting = imageType == 'banner'
        ? (profile.bannerUrl ?? '').trim().isNotEmpty
        : (profile.logoUrl ?? '').trim().isNotEmpty;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.of(ctx).pop('gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a Photo'),
              onTap: () => Navigator.of(ctx).pop('camera'),
            ),
            if (hasExisting)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.error),
                title: Text(
                  'Remove ${imageType == 'banner' ? 'Banner' : 'Logo'}',
                  style: const TextStyle(color: AppColors.error),
                ),
                onTap: () => Navigator.of(ctx).pop('remove'),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'remove') {
      await _removeImage(profile, imageType: imageType);
      return;
    }

    final picked = await _picker.pickImage(
      source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: imageType == 'banner' ? 1600 : 800,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    final file = File(picked.path);
    final ext = picked.path.split('.').last.toLowerCase();
    const allowedExts = {'png', 'jpg', 'jpeg', 'webp'};
    if (!allowedExts.contains(ext)) {
      ToastService.error('Unsupported image format. Please choose PNG, JPG, or WEBP.');
      return;
    }
    if (await file.exists()) {
      final bytes = await file.length();
      if (bytes > 5 * 1024 * 1024) {
        if (!mounted) return;
        ToastService.error('Image size must be 5 MB or smaller.');
        return;
      }
    }

    setState(() {
      if (imageType == 'banner') {
        _uploadingBanner = true;
      } else {
        _uploadingLogo = true;
      }
    });

    try {
      final repo = ref.read(settingsRepositoryProvider);
      final uploadedUrl = await repo.uploadShopImage(
        picked.path,
        imageType: imageType,
      );
      final updated = imageType == 'banner'
          ? profile.copyWith(bannerUrl: uploadedUrl)
          : profile.copyWith(logoUrl: uploadedUrl);
      final saved = await repo.updateShopProfile(updated);
      _syncAuthShop(saved);
      ref.read(settingsDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ToastService.success('${imageType == 'banner' ? 'Shop banner' : 'Shop logo'} uploaded successfully.');
    } catch (e) {
      if (!mounted) return;
      ToastService.error('Image upload failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _uploadingBanner = false;
          _uploadingLogo = false;
        });
      }
    }
  }

  void _syncAuthShop(ShopProfileDetails saved) {
    final current = ref.read(authControllerProvider).currentShop;
    if (current == null) return;
    ref.read(authControllerProvider.notifier).updateCurrentShopInMemory(
          current.copyWith(
            name: saved.name,
            tagline: saved.tagline,
            description: saved.description,
            logoUrl: saved.logoUrl,
            bannerUrl: saved.bannerUrl,
            category: saved.categories.isNotEmpty
                ? saved.categories.first
                : current.category,
            categories: saved.categories,
            addressLine: saved.fullAddress,
            zipCode: saved.zipCode,
            landmark: saved.landmark,
            latitude: saved.latitude,
            longitude: saved.longitude,
            mobileNumbers: saved.mobileNumbers,
            emails: saved.emails,
            website: saved.website,
            gstin: saved.isGstRegistered ? saved.gstin : null,
            clearGstin: !saved.isGstRegistered,
            visibleOnline: saved.visibleOnline,
          ),
        );
  }

  Future<void> _openEditSheet(ShopProfileDetails profile) async {
    final updated = await AppBottomSheet.show<ShopProfileDetails>(
      context: context,
      title: 'Edit Shop Details',
      child: _ShopProfileEditForm(profile: profile),
    );
    if (updated == null || !mounted) return;
    _syncAuthShop(updated);
    ref.read(settingsDataVersionProvider.notifier).state++;
  }

  Future<void> _openFollowersSheet() async {
    await AppBottomSheet.show(
      context: context,
      title: 'Shop Followers',
      child: const _FollowersModalContent(),
    );
  }

  Future<void> _openDeleteShopDialog(ShopProfileDetails profile) async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteShopOtpDialog(
        shopId: profile.id,
        shopName: profile.name,
      ),
    );
    if (deleted == true && mounted) {
      await ref.read(authControllerProvider.notifier).handleShopDeleted(profile.id);
      if (!mounted) return;
      context.go('/shop-select');
    }
  }

  Widget _renderImageThumb(String? pathOrUrl, {required BoxFit fit}) {
    final raw = (pathOrUrl ?? '').trim();
    if (raw.isEmpty) return const SizedBox.shrink();
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return Image.network(
        raw,
        fit: fit,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    final file = File(raw);
    if (file.existsSync()) {
      return Image.file(
        file,
        fit: fit,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(shopProfileProvider);
    final followersAsync = ref.watch(shopFollowersProvider);
    final followerCount = followersAsync.valueOrNull?.length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Shop Profile'),
        actions: [
          if (profileAsync.valueOrNull != null)
            TextButton.icon(
              onPressed: () => _openEditSheet(profileAsync.valueOrNull!),
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: const Text('Edit'),
            ),
        ],
      ),
      body: profileAsync.when(
        data: (profile) => SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: () async {
              ref.read(settingsDataVersionProvider.notifier).state++;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              children: [
                // Banner + Logo Hero
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    border: Border.all(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        children: [
                          Container(
                            height: 128,
                            width: double.infinity,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  AppColors.primaryDarker,
                                  AppColors.primary,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: _renderImageThumb(
                              profile.bannerUrl,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            right: 10,
                            top: 10,
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                              ),
                              onPressed: _uploadingBanner
                                  ? null
                                  : () => _pickAndUploadImage(
                                        profile,
                                        imageType: 'banner',
                                      ),
                              icon: _uploadingBanner
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.photo_camera_outlined, size: 15),
                              label: const Text('Banner'),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Stack(
                                  children: [
                                    Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryLighter,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: AppColors.primaryLight,
                                        ),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: (profile.logoUrl ?? '').isNotEmpty
                                          ? _renderImageThumb(
                                              profile.logoUrl,
                                              fit: BoxFit.cover,
                                            )
                                          : const Icon(
                                              Icons.storefront_rounded,
                                              color: AppColors.primaryDark,
                                              size: 30,
                                            ),
                                    ),
                                    Positioned(
                                      right: -2,
                                      bottom: -2,
                                      child: InkWell(
                                        onTap: _uploadingLogo
                                            ? null
                                            : () => _pickAndUploadImage(
                                                  profile,
                                                  imageType: 'logo',
                                                ),
                                        child: Container(
                                          padding: const EdgeInsets.all(5),
                                          decoration: const BoxDecoration(
                                            color: AppColors.primary,
                                            shape: BoxShape.circle,
                                          ),
                                          child: _uploadingLogo
                                              ? const SizedBox(
                                                  width: 12,
                                                  height: 12,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: Colors.white,
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.camera_alt_rounded,
                                                  size: 12,
                                                  color: Colors.white,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        profile.name.isNotEmpty
                                            ? profile.name
                                            : 'Unnamed Shop',
                                        style: AppTypography.h3,
                                      ),
                                      if (profile.tagline.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          profile.tagline,
                                          style: AppTypography.bodySmall.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          if (profile.isGstRegistered)
                                            AttributeBadge.gst(
                                              label: 'GST: ${profile.gstin}',
                                            )
                                          else
                                            const StatusBadge(
                                              label: 'Non-GST Store',
                                              style: PurchaseStatusColors.draft,
                                              showDot: false,
                                              compact: true,
                                            ),
                                          StatusBadge.digitalStore(
                                            isListed: profile.visibleOnline,
                                            listedLabel: 'Online Store Active',
                                            unlistedLabel: 'Storefront Offline',
                                            compact: true,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _openFollowersSheet,
                                    icon: const Icon(Icons.group_outlined, size: 17),
                                    label: Text(
                                      followerCount != null
                                          ? 'Followers ($followerCount)'
                                          : 'Followers',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                    ),
                                    onPressed: () => _openEditSheet(profile),
                                    icon: const Icon(Icons.edit_outlined, size: 17),
                                    label: const Text('Edit Details'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // About & Business Categories
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Business Overview', style: AppTypography.h4),
                      const SizedBox(height: AppSpacing.sm),
                      _infoRow(
                        'Description',
                        profile.description.isNotEmpty
                            ? profile.description
                            : 'No business description added.',
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _infoRow('Business Type', profile.businessType),
                      if (profile.categories.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text('Shop Categories', style: AppTypography.captionBold),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: List.generate(profile.categories.length, (i) {
                            final label = i == 0
                                ? '${profile.categories[i]} · PRIMARY'
                                : profile.categories[i];
                            return AppBadge(
                              label: label,
                              type: i == 0
                                  ? AppBadgeType.success
                                  : AppBadgeType.neutral,
                              showDot: false,
                            );
                          }),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Location & Coordinates
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Location & Address', style: AppTypography.h4),
                      const SizedBox(height: AppSpacing.sm),
                      _infoRow(
                        'Physical Address',
                        profile.fullAddress.isNotEmpty
                            ? profile.fullAddress
                            : 'Not set',
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _infoRow(
                              'Postal Code',
                              profile.zipCode.isNotEmpty ? profile.zipCode : 'Not set',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _infoRow(
                              'Landmark',
                              profile.landmark.isNotEmpty ? profile.landmark : 'Not set',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: _infoRow(
                              'Latitude',
                              profile.latitude != null
                                  ? profile.latitude!.toStringAsFixed(6)
                                  : 'Not set',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _infoRow(
                              'Longitude',
                              profile.longitude != null
                                  ? profile.longitude!.toStringAsFixed(6)
                                  : 'Not set',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Contact Channels
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Contact & Support', style: AppTypography.h4),
                      const SizedBox(height: AppSpacing.sm),
                      _infoRow(
                        'Phone Numbers',
                        profile.mobileNumbers.isNotEmpty
                            ? profile.mobileNumbers.join(', ')
                            : 'Not set',
                      ),
                      const SizedBox(height: 6),
                      _infoRow(
                        'Support Emails',
                        profile.emails.isNotEmpty
                            ? profile.emails.join(', ')
                            : 'Not set',
                      ),
                      if (profile.website.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _infoRow('Website', profile.website),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Danger Zone (2-Step Email OTP Shop Deletion)
                AppCard(
                  borderColor: AppColors.error.withValues(alpha: 0.45),
                  backgroundColor: AppColors.errorBg.withValues(alpha: 0.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.error,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Danger Zone',
                            style: AppTypography.h4.copyWith(color: AppColors.error),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Permanently delete this shop workspace after 2-factor email OTP verification.',
                        style: AppTypography.caption,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: const BorderSide(color: AppColors.error),
                          minimumSize: const Size.fromHeight(44),
                        ),
                        onPressed: () => _openDeleteShopDialog(profile),
                        icon: const Icon(Icons.delete_forever_outlined, size: 18),
                        label: const Text('Delete Shop Workspace'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => AppEmptyState(
          icon: Icons.storefront_outlined,
          title: 'Unable to load shop profile',
          description: e.toString(),
          actionText: 'Retry',
          onActionPressed: () =>
              ref.read(settingsDataVersionProvider.notifier).state++,
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.captionBold),
        const SizedBox(height: 2),
        Text(value, style: AppTypography.bodySmall),
      ],
    );
  }
}

class _ShopProfileEditForm extends ConsumerStatefulWidget {
  final ShopProfileDetails profile;

  const _ShopProfileEditForm({required this.profile});

  @override
  ConsumerState<_ShopProfileEditForm> createState() =>
      _ShopProfileEditFormState();
}

class _ShopProfileEditFormState extends ConsumerState<_ShopProfileEditForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _taglineCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _zipCtrl;
  late final TextEditingController _landmarkCtrl;
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;
  late final TextEditingController _phonesCtrl;
  late final TextEditingController _emailsCtrl;
  late final TextEditingController _websiteCtrl;
  final _locationCtrl = TextEditingController();
  final List<String> _selectedCategories = [];
  Map<String, String> _categories = {};
  bool _categoriesLoading = true;
  bool _categoryLoadFailed = false;
  List<ShopLocation> _locations = [];
  String? _locationMessage;
  int _searchVersion = 0;
  bool _searching = false;
  late bool _visibleOnline;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _nameCtrl = TextEditingController(text: p.name);
    _taglineCtrl = TextEditingController(text: p.tagline);
    _descCtrl = TextEditingController(text: p.description);
    _addressCtrl = TextEditingController(text: p.fullAddress);
    _zipCtrl = TextEditingController(text: p.zipCode);
    _landmarkCtrl = TextEditingController(text: p.landmark);
    _latCtrl = TextEditingController(
      text: p.latitude != null ? p.latitude.toString() : '',
    );
    _lngCtrl = TextEditingController(
      text: p.longitude != null ? p.longitude.toString() : '',
    );
    _phonesCtrl = TextEditingController(text: p.mobileNumbers.join(', '));
    _emailsCtrl = TextEditingController(text: p.emails.join(', '));
    _websiteCtrl = TextEditingController(text: p.website);
    _selectedCategories.addAll(
      p.categories.map((c) => c.trim()).where((c) => c.isNotEmpty),
    );
    _visibleOnline = p.visibleOnline;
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
      if (!mounted) return;
      // Normalize existing saved categories (code or display name) to canonical codes
      final byLowerCode = {
        for (final e in categories.entries) e.key.toLowerCase(): e.key,
      };
      final byLowerName = {
        for (final e in categories.entries) e.value.toLowerCase(): e.key,
      };
      final normalized = <String>[];
      for (final raw in _selectedCategories) {
        final lower = raw.toLowerCase();
        final resolved = byLowerCode[lower] ?? byLowerName[lower] ?? raw;
        if (!normalized.contains(resolved)) normalized.add(resolved);
      }
      setState(() {
        _categories = categories;
        _selectedCategories
          ..clear()
          ..addAll(normalized);
      });
    } catch (_) {
      if (mounted) setState(() => _categoryLoadFailed = true);
    } finally {
      if (mounted) setState(() => _categoriesLoading = false);
    }
  }

  String _categoryLabel(String code) => _categories[code] ?? code;

  Future<void> _pickCategories(FormFieldState<List<String>> field) async {
    final draft = List<String>.from(_selectedCategories);
    var query = '';
    final selection = await AppBottomSheet.show<List<String>>(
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
                              if (!draft.contains(option.key)) {
                                draft.add(option.key);
                              }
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

  @override
  void dispose() {
    _nameCtrl.dispose();
    _taglineCtrl.dispose();
    _descCtrl.dispose();
    _addressCtrl.dispose();
    _zipCtrl.dispose();
    _landmarkCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _phonesCtrl.dispose();
    _emailsCtrl.dispose();
    _websiteCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  List<String> _splitList(String raw) => raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final cats = List<String>.from(_selectedCategories);
      final lat = double.tryParse(_latCtrl.text.trim());
      final lng = double.tryParse(_lngCtrl.text.trim());
      final updated = widget.profile.copyWith(
        name: _nameCtrl.text.trim(),
        tagline: _taglineCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        fullAddress: _addressCtrl.text.trim(),
        zipCode: _zipCtrl.text.trim(),
        landmark: _landmarkCtrl.text.trim(),
        latitude: lat,
        clearLatitude: lat == null,
        longitude: lng,
        clearLongitude: lng == null,
        mobileNumbers: _splitList(_phonesCtrl.text),
        emails: _splitList(_emailsCtrl.text),
        website: _websiteCtrl.text.trim(),
        categories: cats,
        visibleOnline: _visibleOnline,
      );
      final saved = await ref.read(settingsRepositoryProvider).updateShopProfile(
            updated,
            syncCategories: cats,
          );
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      ToastService.error(e.toString().replaceFirst('Invalid argument(s): ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Shop Display Name *',
                controller: _nameCtrl,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Shop name required' : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(label: 'Business Tagline', controller: _taglineCtrl),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                label: 'Description',
                controller: _descCtrl,
                maxLines: 2,
              ),
              const SizedBox(height: AppSpacing.sm),
              FormField<List<String>>(
                initialValue: _selectedCategories,
                validator: (value) => (value == null || value.isEmpty)
                    ? 'Select at least one business category'
                    : null,
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Business Categories *', style: AppTypography.label),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: _categoriesLoading || _categories.isEmpty
                          ? null
                          : () => _pickCategories(field),
                      icon: const Icon(Icons.category_outlined, size: 18),
                      label: Text(
                        _categoriesLoading
                            ? 'Loading categories...'
                            : _selectedCategories.isEmpty
                                ? 'Select business categories'
                                : 'Edit categories (${_selectedCategories.length})',
                      ),
                    ),
                    if (_categoryLoadFailed) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Could not load category catalog.',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.error,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _loadCategories,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ],
                    if (_selectedCategories.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: List.generate(_selectedCategories.length, (i) {
                          final code = _selectedCategories[i];
                          final label = i == 0
                              ? '${_categoryLabel(code)} · PRIMARY'
                              : _categoryLabel(code);
                          return Chip(
                            label: Text(label, style: const TextStyle(fontSize: 12)),
                            onDeleted: () {
                              setState(() => _selectedCategories.removeAt(i));
                              field.didChange(List<String>.from(_selectedCategories));
                            },
                          );
                        }),
                      ),
                    ],
                    if (field.hasError) ...[
                      const SizedBox(height: 4),
                      Text(
                        field.errorText!,
                        style: AppTypography.caption.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Search Location / Place',
                hint: 'Search area, landmark or city',
                controller: _locationCtrl,
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  onPressed: _searching ? null : _searchLocation,
                  icon: _searching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search),
                ),
              ),
              if (_locationMessage != null) ...[
                const SizedBox(height: 4),
                Text(
                  _locationMessage!,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (_locations.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 160),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _locations.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final loc = _locations[idx];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.place_outlined, size: 18),
                        title: Text(loc.address, maxLines: 2, overflow: TextOverflow.ellipsis),
                        onTap: () {
                          setState(() {
                            _addressCtrl.text = loc.address;
                            if (loc.postcode.isNotEmpty) {
                              _zipCtrl.text = loc.postcode;
                            }
                            _latCtrl.text = loc.latitude.toStringAsFixed(6);
                            _lngCtrl.text = loc.longitude.toStringAsFixed(6);
                            _locations = [];
                            _locationMessage = null;
                          });
                        },
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                label: 'Full Physical Address',
                controller: _addressCtrl,
                maxLines: 2,
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Postal Code',
                      controller: _zipCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (trimmed.isEmpty) return null;
                        if (!RegExp(r'^[A-Za-z0-9\-\s]{4,10}$').hasMatch(trimmed)) {
                          return 'Enter a valid postal code';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppTextField(
                      label: 'Landmark',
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
                      label: 'Latitude',
                      controller: _latCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true, signed: true),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final d = double.tryParse(v.trim());
                        if (d == null || d < -90 || d > 90) {
                          return 'Invalid lat (-90..90)';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppTextField(
                      label: 'Longitude',
                      controller: _lngCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true, signed: true),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final d = double.tryParse(v.trim());
                        if (d == null || d < -180 || d > 180) {
                          return 'Invalid lng (-180..180)';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                label: 'Contact Phone Numbers (comma-separated)',
                controller: _phonesCtrl,
                keyboardType: TextInputType.phone,
                validator: (v) {
                  final list = _splitList(v ?? '');
                  for (final item in list) {
                    final digits = item.replaceAll(RegExp(r'[^0-9]'), '');
                    if (digits.length < 7 || digits.length > 15) {
                      return 'Invalid phone number: $item';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                label: 'Support Emails (comma-separated)',
                controller: _emailsCtrl,
                keyboardType: TextInputType.emailAddress,
                validator: (v) {
                  final list = _splitList(v ?? '');
                  final rx = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                  for (final item in list) {
                    if (!rx.hasMatch(item)) {
                      return 'Invalid email address: $item';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                label: 'Website URL',
                controller: _websiteCtrl,
                validator: (v) {
                  final raw = (v ?? '').trim();
                  if (raw.isEmpty) return null;
                  final normalized = raw.contains('://') ? raw : 'https://$raw';
                  final uri = Uri.tryParse(normalized);
                  if (uri == null || !uri.host.contains('.')) {
                    return 'Enter a valid website URL (e.g. https://shop.com)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _visibleOnline,
                activeTrackColor: AppColors.primary,
                title: Text(
                  'Visible on Digital Storefront',
                  style: AppTypography.bodyMedium,
                ),
                onChanged: (v) => setState(() => _visibleOnline = v),
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                text: 'Save Shop Profile',
                isFullWidth: true,
                isLoading: _saving,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FollowersModalContent extends ConsumerStatefulWidget {
  const _FollowersModalContent();

  @override
  ConsumerState<_FollowersModalContent> createState() =>
      _FollowersModalContentState();
}

class _FollowersModalContentState
    extends ConsumerState<_FollowersModalContent> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final followersAsync = ref.watch(shopFollowersProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppSearchBar(
            hint: 'Search follower by name or phone...',
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            onClear: () => setState(() => _query = ''),
          ),
          const SizedBox(height: AppSpacing.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: followersAsync.when(
              data: (list) {
                final filtered = list.where((f) {
                  if (_query.isEmpty) return true;
                  return f.name.toLowerCase().contains(_query) ||
                      f.phone.toLowerCase().contains(_query) ||
                      f.email.toLowerCase().contains(_query);
                }).toList();
                if (filtered.isEmpty) {
                  return const AppEmptyState(
                    icon: Icons.group_off_outlined,
                    title: 'No followers found',
                    description: 'Customers who follow your storefront appear here.',
                  );
                }
                return ListView.separated(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final f = filtered[i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primaryLighter,
                        child: Text(
                          f.name.isNotEmpty ? f.name[0].toUpperCase() : '?',
                          style: AppTypography.label.copyWith(
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      title: Text(f.name, style: AppTypography.bodyMedium),
                      subtitle: Text(
                        [
                          if (f.phone.isNotEmpty) f.phone,
                          if (f.email.isNotEmpty) f.email,
                        ].join(' · '),
                        style: AppTypography.caption,
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Failed to load followers: $e'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeleteShopOtpDialog extends ConsumerStatefulWidget {
  final String shopId;
  final String shopName;

  const _DeleteShopOtpDialog({
    required this.shopId,
    required this.shopName,
  });

  @override
  ConsumerState<_DeleteShopOtpDialog> createState() =>
      _DeleteShopOtpDialogState();
}

class _DeleteShopOtpDialogState extends ConsumerState<_DeleteShopOtpDialog> {
  int _step = 1; // 1 = Warning & Reason, 2 = 6-digit OTP
  final _reasonCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  String _maskedEmail = '';
  bool _loading = false;
  String? _error;
  int _resendSeconds = 60;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _reasonCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _resendSeconds = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        t.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _requestOtp() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final masked =
          await ref.read(settingsRepositoryProvider).requestShopDeletion();
      if (!mounted) return;
      setState(() {
        _maskedEmail = masked;
        _step = 2;
        _loading = false;
      });
      _startTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _confirmDelete() async {
    final code = _otpCtrl.text.trim();
    if (code.length < 6) {
      setState(() => _error = 'Please enter the complete 6-digit verification code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(settingsRepositoryProvider).confirmShopDeletion(
            otp: code,
            reason: _reasonCtrl.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Invalid argument(s): ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _step == 1 ? 'Delete ${widget.shopName}?' : 'Verify Deletion OTP',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.errorBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _error!,
                  style: AppTypography.caption.copyWith(color: AppColors.error),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_step == 1) ...[
              Text(
                'Deleting this shop archives all storefront access, invoices, and active workspace settings. An OTP will be sent to the shop owner\'s email.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  hintText: 'Owner requested shop deletion',
                ),
                maxLines: 2,
              ),
            ] else ...[
              Text(
                'Enter the 6-digit verification code sent to $_maskedEmail.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: '6-Digit Verification OTP *',
                  hintText: '000000',
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: (_resendSeconds > 0 || _loading) ? null : _requestOtp,
                  child: Text(
                    _resendSeconds > 0
                        ? 'Resend OTP in ${_resendSeconds}s'
                        : 'Resend OTP',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        if (_step == 1)
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: _loading ? null : _requestOtp,
            child: _loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Send Deletion OTP'),
          )
        else
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: _loading ? null : _confirmDelete,
            child: _loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Confirm Deletion'),
          ),
      ],
    );
  }
}
