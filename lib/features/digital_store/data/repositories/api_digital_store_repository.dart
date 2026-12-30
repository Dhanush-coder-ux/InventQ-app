import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../mappers/digital_store_dto_mapper.dart';
import '../models/digital_store_model.dart';
import 'digital_store_repository.dart';

/// Live API implementation of [IDigitalStoreRepository] backed by
/// `Hyperlocal-ShopEmp-Service` (`/shops/*`) and
/// `Hyperlocal-DigitalStoreUser-Service` (`/digitalstore/*`).
class ApiDigitalStoreRepository implements IDigitalStoreRepository {
  final ApiClient _apiClient;
  final IProductRepository _productRepository;
  final String? Function() _shopIdGetter;
  final String? Function()? _userIdGetter;

  final Map<String, Map<String, dynamic>> _cachedShopRawByShop =
      <String, Map<String, dynamic>>{};
  final Map<String, Set<String>> _pinnedAnnouncementIdsByShop =
      <String, Set<String>>{};
  final Map<String, Map<String, ProductOnlineOverride>> _productOverridesByShop =
      <String, Map<String, ProductOnlineOverride>>{};

  ApiDigitalStoreRepository({
    required ApiClient apiClient,
    required IProductRepository productRepository,
    required String? Function() shopIdGetter,
    String? Function()? userIdGetter,
  })  : _apiClient = apiClient,
        _productRepository = productRepository,
        _shopIdGetter = shopIdGetter,
        _userIdGetter = userIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for digital store operation.');
    }
    return shopId;
  }

  Set<String> _pinnedIdsFor(String shopId) =>
      _pinnedAnnouncementIdsByShop.putIfAbsent(shopId, () => <String>{});

  Map<String, ProductOnlineOverride> _overridesFor(String shopId) =>
      _productOverridesByShop.putIfAbsent(
        shopId,
        () => <String, ProductOnlineOverride>{},
      );

  Future<Map<String, dynamic>> _fetchRawShop(String shopId) async {
    final res = await _apiClient.get(ApiEndpoints.shopWithDigital(shopId));
    final map = ApiResponseParser.extractMap(res);
    if (map == null || map.isEmpty) {
      throw StateError('Shop record not found for $shopId.');
    }
    final copy = Map<String, dynamic>.from(map);
    _cachedShopRawByShop[shopId] = copy;
    return copy;
  }

  Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return Map<String, dynamic>.from(raw);
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> _ensureRawShop(String shopId) async {
    final cached = _cachedShopRawByShop[shopId];
    if (cached != null && cached.isNotEmpty) return cached;
    return _fetchRawShop(shopId);
  }

  Future<void> _putDigitalStore(
    String shopId,
    Map<String, dynamic> patch, {
    bool includeIdentity = true,
  }) async {
    final payload = <String, dynamic>{...patch};
    if (includeIdentity) {
      final existing = await _ensureRawShop(shopId);
      final ds = _asMap(existing['digital_store']);
      final storeDetails = _asMap(ds['store_details']);
      final basic = _asMap(existing['basic_details']);
      final fallbackName = (storeDetails['name'] ??
              ds['store_name'] ??
              basic['name'] ??
              existing['name'] ??
              'Store')
          .toString()
          .trim();
      final rawSlug = (storeDetails['slug'] ?? ds['store_slug'] ?? '')
          .toString()
          .trim();
      final slug = rawSlug.isNotEmpty
          ? rawSlug
          : fallbackName
                .toLowerCase()
                .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
                .replaceAll(RegExp(r'^-|-$'), '');
      payload.putIfAbsent('store_name', () => fallbackName);
      payload.putIfAbsent('store_slug', () => slug.isEmpty ? shopId : slug);
    }
    await _apiClient.put(
      ApiEndpoints.shopDigitalStore(shopId),
      data: payload,
    );
  }

  @override
  Future<DigitalStoreProfile> getStoreProfile() async {
    final shopId = _requireShopId();

    Map<String, dynamic>? followersMap;
    Future<void> loadFollowers() async {
      try {
        final res = await _apiClient.get(ApiEndpoints.shopFollowers(shopId));
        followersMap = ApiResponseParser.extractMap(res);
      } catch (_) {}
    }

    final shopFuture = _fetchRawShop(shopId);
    await Future.wait<dynamic>([shopFuture, loadFollowers()]);
    final shop = await shopFuture;

    int? followersCount;
    final fm = followersMap;
    if (fm != null) {
      final fc = fm['follower_count'] ?? fm['followers_count'] ?? fm['count'];
      if (fc is num) {
        followersCount = fc.toInt();
      } else if (fm['followers'] is List) {
        followersCount = (fm['followers'] as List).length;
      }
    }

    return DigitalStoreDtoMapper.profileFromApi(
      shop: shop,
      followersCount: followersCount,
    );
  }

  @override
  Future<DigitalStoreProfile> updateStoreDetails({
    required String name,
    required String tagline,
    required String description,
    required String address,
    required String contactPhone,
    required String contactEmail,
    required bool gstRegistered,
    String? gstNumber,
    String? category,
    String? website,
    String? instagram,
    String? facebook,
    double? latitude,
    double? longitude,
    String? logoUrl,
    String? bannerUrl,
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('Store name cannot be empty.');
    }
    final shopId = _requireShopId();
    final shopPatch = <String, dynamic>{
      'name': name.trim(),
      if (address.trim().isNotEmpty) 'address': address.trim(),
      if (contactPhone.trim().isNotEmpty) 'phone': contactPhone.trim(),
      'is_gst_registered': gstRegistered,
      'gst_number': gstRegistered && (gstNumber ?? '').trim().isNotEmpty
          ? gstNumber!.trim().toUpperCase()
          : null,
      if (latitude != null && longitude != null) ...{
        'latitude': latitude,
        'longitude': longitude,
      },
      if (category != null && category.trim().isNotEmpty)
        'categories': [category.trim()],
    };
    await _apiClient.patch(
      ApiEndpoints.shopById(shopId),
      data: shopPatch,
    );
    await _putDigitalStore(shopId, <String, dynamic>{
      'store_name': name.trim(),
      if (tagline.trim().isNotEmpty) 'tagline': tagline.trim(),
      if (description.trim().isNotEmpty) 'description': description.trim(),
      if (contactEmail.trim().isNotEmpty) 'email': contactEmail.trim(),
      if (website != null && website.trim().isNotEmpty)
        'website': website.trim(),
      if (instagram != null && instagram.trim().isNotEmpty)
        'instagram': instagram.trim(),
      if (facebook != null && facebook.trim().isNotEmpty)
        'facebook': facebook.trim(),
    });
    return getStoreProfile();
  }

  @override
  Future<String?> uploadStoreImage({
    required String filePath,
    required String imageType,
  }) async {
    final shopId = _requireShopId();
    final userId = _userIdGetter?.call()?.trim() ?? '';
    final formData = FormData.fromMap({
      'files': [await ApiClient.multipartFileFromPath(filePath)],
      'shop_id': shopId,
      'image_type': imageType,
      if (userId.isNotEmpty) 'user_id': userId,
    });
    final res = await _apiClient.postMultipart(
      ApiEndpoints.shopImages(shopId),
      formData: formData,
    );
    final map = ApiResponseParser.extractMap(res);
    if (map != null) {
      for (final key in [
        'url',
        'image_url',
        'banner_url',
        'logo_url',
      ]) {
        final v = (map[key] ?? '').toString().trim();
        if (v.isNotEmpty) return v;
      }
      final urls = map['urls'];
      if (urls is List && urls.isNotEmpty) {
        final first = urls.first?.toString().trim() ?? '';
        if (first.isNotEmpty) return first;
      }
    }
    return null;
  }

  @override
  Future<DigitalStoreProfile> setStoreVisibility(bool visible) async {
    final shopId = _requireShopId();
    await _putDigitalStore(shopId, <String, dynamic>{'is_active': visible});
    return getStoreProfile();
  }

  @override
  Future<DigitalStoreProfile> updateOperatingHours(
    List<StoreOperatingHour> hours,
  ) async {
    if (hours.length != 7) {
      throw ArgumentError('Operating hours must include all 7 days.');
    }
    final shopId = _requireShopId();
    const dayKeys = {
      WeekDay.monday: 'mon',
      WeekDay.tuesday: 'tue',
      WeekDay.wednesday: 'wed',
      WeekDay.thursday: 'thu',
      WeekDay.friday: 'fri',
      WeekDay.saturday: 'sat',
      WeekDay.sunday: 'sun',
    };
    String fmtHm(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    final workingHours = <String, dynamic>{
      for (final h in hours)
        dayKeys[h.day]!: <String, dynamic>{
          'open_time': fmtHm(h.openTime),
          'close_time': fmtHm(h.closeTime),
          'is_closed': !h.isOpen,
        },
    };
    await _putDigitalStore(shopId, <String, dynamic>{
      'working_hours': workingHours,
    });
    return getStoreProfile();
  }

  @override
  Future<DigitalStoreProfile> applyHoursPreset({required bool weekdaysOnly}) async {
    final profile = await getStoreProfile();
    final next = profile.operatingHours.map((h) {
      final isWeekday = h.day != WeekDay.saturday && h.day != WeekDay.sunday;
      return h.copyWith(
        isOpen: weekdaysOnly ? isWeekday : true,
        openTime: const TimeOfDay(hour: 9, minute: 0),
        closeTime: const TimeOfDay(hour: 21, minute: 0),
      );
    }).toList();
    return updateOperatingHours(next);
  }

  @override
  Future<DigitalStoreProfile> updateDeliveryConfig(
    StoreDeliveryConfig config,
  ) async {
    if (config.deliveryEnabled && config.maxRadiusKm <= 0) {
      throw ArgumentError(
        'Delivery radius must be greater than 0 km when delivery is active.',
      );
    }
    if (config.baseCharge < 0 ||
        config.extraChargePerStep < 0 ||
        config.freeDeliveryThreshold < 0) {
      throw ArgumentError('Delivery charges cannot be negative.');
    }

    final shopId = _requireShopId();
    final pickupPayload = <String, dynamic>{
      'type': 'PICKUP_ONLY',
      'enabled': config.pickupEnabled,
      'speed': config.pickupSpeed,
      'min_order_amount': config.pickupMinOrder,
      'free_shipping_amount': 0,
      'delivery_by': 'INHOUSE',
      'pricing_model': 'FLAT',
      'radius': config.pickupRadiusKm,
    };
    final deliveryPayload = <String, dynamic>{
      'type': 'DELIVERY',
      'enabled': config.deliveryEnabled,
      'pricing_model': config.pricingModel.apiValue,
      'delivery_charge': config.baseCharge,
      'base_distance': config.baseDistanceKm,
      'extra_distance_step': config.extraDistanceStepKm,
      'charge_per_km': config.extraChargePerStep,
      'free_shipping_amount': config.freeDeliveryThreshold,
      'radius': config.maxRadiusKm,
      'min_order_amount': config.minOrderAmount,
      'speed': config.estimatedSpeed,
      'delivery_by': config.deliveryBy.apiValue,
    };
    await _putDigitalStore(shopId, <String, dynamic>{
      'delivery_radius_km': config.maxRadiusKm,
      'delivery_options': [pickupPayload, deliveryPayload],
    });
    return getStoreProfile();
  }

  @override
  Future<DigitalStoreProfile> updateReturnPolicy(StoreReturnPolicy policy) async {
    final shopId = _requireShopId();
    await _putDigitalStore(shopId, <String, dynamic>{
      'return_policy': <String, dynamic>{
        'type': policy.preset.apiValue,
        'title': policy.preset.title,
        'subtitle': policy.preset.subtitle,
        'details': policy.details,
        'allow_returns': policy.allowReturns,
        'is_exchange_only': policy.isExchangeOnly,
        'updated_at': DateTime.now().toIso8601String(),
      },
    });
    return getStoreProfile();
  }

  @override
  Future<DigitalStoreProfile> updateVacationSettings(
    VacationSettings settings,
  ) async {
    final shopId = _requireShopId();
    await _putDigitalStore(shopId, <String, dynamic>{
      'vacation_mode': settings.enabled,
      'vacation_message': settings.message,
      'vacation_resume_date': settings.resumeDate,
    });
    return getStoreProfile();
  }

  @override
  Future<DigitalStoreProfile> requestStoreDeletion(String confirmationText) async {
    if (confirmationText.trim() != 'DELETE') {
      throw ArgumentError(
        'Please type DELETE in uppercase to confirm store deletion request.',
      );
    }
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Store deletion requests are not supported by inventq-shop-service.',
    );
  }

  @override
  Future<List<StoreAnnouncement>> getAnnouncements({
    StoreAnnouncementStatus? status,
    String query = '',
  }) async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(ApiEndpoints.shopAnnouncements(shopId));
    final map = ApiResponseParser.extractMap(res);
    final items = ApiResponseParser.extractList(map?['announcements'] ?? res)
        .map(DigitalStoreDtoMapper.announcementFromApi)
        .where((item) {
          if (status != null && item.status != status) return false;
          final q = query.trim().toLowerCase();
          if (q.isNotEmpty) {
            final hay =
                '${item.title ?? ''} ${item.message} ${item.type.label}'.toLowerCase();
            if (!hay.contains(q)) return false;
          }
          return true;
        })
        .toList();

    items.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }

  void _validateAnnouncementMessage(String message) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Announcement message cannot be empty.');
    }
    if (trimmed.length > StoreAnnouncement.maxCharLimit) {
      throw ArgumentError(
        'Announcement cannot exceed ${StoreAnnouncement.maxCharLimit} characters.',
      );
    }
  }

  @override
  Future<StoreAnnouncement> createAnnouncement({
    String? title,
    required String message,
    String? imageUrl,
    required StoreAnnouncementType type,
    StoreAnnouncementStatus status = StoreAnnouncementStatus.published,
    bool isPinned = false,
    DateTime? scheduleAt,
    DateTime? expireAt,
  }) async {
    _validateAnnouncementMessage(message);
    final shopId = _requireShopId();
    final cleanTitle = (title?.trim().isNotEmpty ?? false) ? title!.trim() : null;
    final cleanImg = (imageUrl?.trim().isNotEmpty ?? false) ? imageUrl!.trim() : null;

    final res = await _apiClient.post(
      ApiEndpoints.shopAnnouncements(shopId),
      data: <String, dynamic>{
        'title': (cleanTitle != null && cleanTitle.length >= 2)
            ? cleanTitle
            : (message.trim().length >= 2
                  ? message.trim().substring(
                      0,
                      message.trim().length > 150 ? 150 : message.trim().length,
                    )
                  : 'Announcement'),
        'message': message.trim(),
        'category': DigitalStoreDtoMapper.announcementTypeToApi(type),
        'image_url': ?cleanImg,
        'is_pinned': isPinned,
      },
    );
    final map = ApiResponseParser.extractMap(res);
    if (map == null) {
      throw StateError('Invalid announcement response from server.');
    }
    var created = DigitalStoreDtoMapper.announcementFromApi(map);
    if (isPinned && created.id.isNotEmpty) {
      _pinnedIdsFor(shopId).add(created.id);
      created = created.copyWith(isPinned: true);
    }
    return created;
  }

  @override
  Future<StoreAnnouncement> updateAnnouncement(
    StoreAnnouncement announcement,
  ) async {
    _validateAnnouncementMessage(announcement.message);
    final shopId = _requireShopId();
    final cleanTitle = (announcement.title?.trim().isNotEmpty ?? false)
        ? announcement.title!.trim()
        : null;
    final cleanImg = (announcement.imageUrl?.trim().isNotEmpty ?? false)
        ? announcement.imageUrl!.trim()
        : null;

    final res = await _apiClient.patch(
      ApiEndpoints.shopAnnouncementById(shopId, announcement.id),
      data: <String, dynamic>{
        'title': ?cleanTitle,
        'message': announcement.message.trim(),
        'category': DigitalStoreDtoMapper.announcementTypeToApi(announcement.type),
        'image_url': cleanImg,
        'is_pinned': announcement.isPinned,
        'is_active': announcement.status != StoreAnnouncementStatus.draft,
      },
    );
    final map = ApiResponseParser.extractMap(res);
    if (map == null) return announcement;
    return DigitalStoreDtoMapper.announcementFromApi(map)
        .copyWith(isPinned: announcement.isPinned);
  }

  Future<StoreAnnouncement> uploadAnnouncementImage({
    required String shopId,
    required String announcementId,
    required String filePath,
  }) async {
    final cleanShopId = shopId.trim();
    final cleanAnnouncementId = announcementId.trim();
    if (cleanShopId.isEmpty || cleanShopId == 'string') {
      throw ArgumentError('A valid shopId is required.');
    }
    if (cleanAnnouncementId.isEmpty) {
      throw ArgumentError('A valid announcementId is required.');
    }
    final formData = FormData.fromMap({
      'image': await ApiClient.multipartFileFromPath(filePath),
    });
    final res = await _apiClient.postMultipart(
      ApiEndpoints.shopAnnouncementImage(cleanShopId, cleanAnnouncementId),
      formData: formData,
    );
    final map = ApiResponseParser.extractMap(res);
    if (map == null) {
      throw StateError('Unexpected empty response uploading announcement image.');
    }
    return DigitalStoreDtoMapper.announcementFromApi(map);
  }

  @override
  Future<void> deleteAnnouncement(String id) async {
    final shopId = _requireShopId();
    _pinnedIdsFor(shopId).remove(id);
    await _apiClient.delete('${ApiEndpoints.shops}/$shopId/announcements/$id');
  }

  @override
  Future<StoreAnnouncement> togglePinAnnouncement(String id) async {
    final shopId = _requireShopId();
    final pinnedIds = _pinnedIdsFor(shopId);
    final allBefore = await getAnnouncements();
    final target = allBefore.firstWhere(
      (a) => a.id == id,
      orElse: () => throw StateError('Announcement not found.'),
    );
    final nextPinned = !target.isPinned;
    if (nextPinned) {
      pinnedIds.add(id);
    } else {
      pinnedIds.remove(id);
    }

    await _apiClient.patch(
      ApiEndpoints.shopAnnouncementById(shopId, id),
      data: <String, dynamic>{
        'is_pinned': nextPinned,
      },
    );
    return target.copyWith(isPinned: nextPinned, updatedAt: DateTime.now());
  }

  @override
  Future<void> toggleProductOnlineVisibility(String productId) async {
    final shopId = _requireShopId();
    final product = await _productRepository.getProductById(productId);
    if (product == null) throw StateError('Product not found.');
    final nextVisible = !product.visibleOnline;
    if (nextVisible && product.imageUrls.isEmpty) {
      throw ArgumentError(
        'Product must have at least 1 image before being enabled in the Digital Store.',
      );
    }
    await _apiClient.patch(
      ApiEndpoints.productById(productId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: <String, dynamic>{'is_online': nextVisible},
    );
  }

  @override
  Future<void> updateProductOnlineSelection({
    required String productId,
    bool? isOnline,
    List<String>? onlineBatches,
    List<Map<String, dynamic>>? variants,
  }) async {
    final shopId = _requireShopId();
    final payload = <String, dynamic>{
      if (variants != null && variants.isNotEmpty)
        'variants': variants
      else ...{
        'is_online': ?isOnline,
        'online_batches': ?onlineBatches,
      },
    };
    if (payload.isEmpty) return;
    await _apiClient.patch(
      ApiEndpoints.productById(productId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: payload,
    );
    if (variants == null && isOnline != null) {
      try {
        await _apiClient.patch(
          ApiEndpoints.inventoryByProduct(productId),
          queryParameters: <String, dynamic>{'shop_id': shopId},
          data: <String, dynamic>{'visible_online': isOnline},
        );
      } catch (_) {
        // Product visibility patch succeeded; inventory sync may be handled server-side.
      }
    }
  }

  @override
  Future<({int updated, int skippedNoImage})> bulkToggleProductVisibility(
    List<String> productIds,
    bool visible,
  ) async {
    final shopId = _requireShopId();
    var updated = 0;
    var skipped = 0;
    for (final pid in productIds) {
      final product = await _productRepository.getProductById(pid);
      if (product == null) continue;
      if (visible && product.imageUrls.isEmpty) {
        skipped++;
        continue;
      }
      await _apiClient.patch(
        ApiEndpoints.productById(pid),
        queryParameters: <String, dynamic>{'shop_id': shopId},
        data: <String, dynamic>{'is_online': visible},
      );
      updated++;
    }
    return (updated: updated, skippedNoImage: skipped);
  }

  @override
  ProductOnlineOverride getProductOverride(String productId) {
    final shopId = _shopIdGetter()?.trim() ?? '';
    return _overridesFor(shopId)[productId] ?? const ProductOnlineOverride();
  }

  @override
  Future<void> updateProductOverride(
    String productId,
    ProductOnlineOverride override,
  ) async {
    final shopId = _requireShopId();
    if (override.visibleOnline == true) {
      final product = await _productRepository.getProductById(productId);
      if (product != null && product.imageUrls.isEmpty) {
        throw ArgumentError(
          'Product must have at least 1 image before being enabled online.',
        );
      }
    }

    _overridesFor(shopId)[productId] = override;

    final patchData = <String, dynamic>{
      if (override.visibleOnline != null) 'is_online': override.visibleOnline,
      if (override.description != null) 'description': override.description,
      if (override.onlineDiscountValue != null) ...{
        'online_discount_type':
            override.onlineDiscountType.toUpperCase() == 'AMOUNT'
                ? 'AMOUNT'
                : 'PERCENT',
        'online_discount_value': override.onlineDiscountValue! < 0
            ? 0.0
            : override.onlineDiscountValue,
      },
    };
    if (patchData.isNotEmpty) {
      await _apiClient.patch(
        ApiEndpoints.productById(productId),
        queryParameters: <String, dynamic>{'shop_id': shopId},
        data: patchData,
      );
    }
  }

  @override
  Future<List<StoreCustomerReview>> getReviews({
    String query = '',
    int? exactStars,
  }) async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      ApiEndpoints.shopReviews(shopId),
      queryParameters: const <String, dynamic>{'limit': 100, 'offset': 0},
    );
    final q = query.trim().toLowerCase();
    final map = ApiResponseParser.extractMap(res);
    return ApiResponseParser.extractList(map?['reviews'] ?? res)
        .map(DigitalStoreDtoMapper.reviewFromApi)
        .where((r) {
          if (exactStars != null && r.rating != exactStars) return false;
          if (q.isNotEmpty) {
            final match = r.userName.toLowerCase().contains(q) ||
                r.reviewText.toLowerCase().contains(q);
            if (!match) return false;
          }
          return true;
        })
        .toList();
  }

  @override
  Future<StoreReviewSummary> getReviewSummary() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      ApiEndpoints.shopReviews(shopId),
      queryParameters: const <String, dynamic>{'limit': 100, 'offset': 0},
    );
    final map = ApiResponseParser.extractMap(res);
    if (map != null &&
        (map.containsKey('average_rating') ||
            map.containsKey('review_count') ||
            map.containsKey('star_counts'))) {
      return DigitalStoreDtoMapper.reviewSummaryFromApi(map);
    }
    final reviews = ApiResponseParser.extractList(map?['reviews'] ?? res)
        .map(DigitalStoreDtoMapper.reviewFromApi)
        .toList();
    return DigitalStoreDtoMapper.reviewSummaryFromApi(
      const <String, dynamic>{},
      fallbackReviews: reviews,
    );
  }
}
