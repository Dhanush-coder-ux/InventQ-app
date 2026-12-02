import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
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
  final Map<String, Map<String, int>> _operatingHourIdsByShop =
      <String, Map<String, int>>{};
  final Map<String, int?> _pickupDeliveryIdByShop = <String, int?>{};
  final Map<String, int?> _standardDeliveryIdByShop = <String, int?>{};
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

  Map<String, int> _hourIdsFor(String shopId) =>
      _operatingHourIdsByShop.putIfAbsent(shopId, () => <String, int>{});

  Set<String> _pinnedIdsFor(String shopId) =>
      _pinnedAnnouncementIdsByShop.putIfAbsent(shopId, () => <String>{});

  Map<String, ProductOnlineOverride> _overridesFor(String shopId) =>
      _productOverridesByShop.putIfAbsent(
        shopId,
        () => <String, ProductOnlineOverride>{},
      );

  Future<List<Map<String, dynamic>>> _safeGetList(String path) async {
    try {
      final res = await _apiClient.get(path);
      return ApiResponseParser.extractList(res);
    } catch (_) {
      return const <Map<String, dynamic>>[];
    }
  }

  Future<Map<String, dynamic>> _fetchRawShop(String shopId) async {
    final res = await _apiClient.get(ApiEndpoints.shopById(shopId));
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

  @override
  Future<DigitalStoreProfile> getStoreProfile() async {
    final shopId = _requireShopId();

    final results = await Future.wait<dynamic>([
      _fetchRawShop(shopId),
      _safeGetList('${ApiEndpoints.shops}/$shopId/operating-hours'),
      _safeGetList('${ApiEndpoints.shops}/$shopId/delivery'),
      _safeGetList('${ApiEndpoints.shops}/followers/shop/$shopId'),
    ]);

    final shop = results[0] as Map<String, dynamic>;
    final rawHours = results[1] as List<Map<String, dynamic>>;
    final rawDelivery = results[2] as List<Map<String, dynamic>>;
    final followers = results[3] as List<Map<String, dynamic>>;

    final hourIds = _hourIdsFor(shopId)..clear();
    for (final h in rawHours) {
      final day = (h['day'] ?? '').toString().trim().toUpperCase();
      final id = h['id'];
      if (day.isNotEmpty && id is num) {
        hourIds[day] = id.toInt();
      }
    }

    int? pickupId;
    int? deliveryId;
    const pickupTypes = {'PICKUP_ONLY', 'STORE_PICKUP', 'PICKUP'};
    for (final d in rawDelivery) {
      final t = (d['type'] ?? '').toString().trim().toUpperCase();
      final id = d['id'];
      if (id is! num) continue;
      if (pickupTypes.contains(t)) {
        pickupId ??= id.toInt();
      } else {
        deliveryId ??= id.toInt();
      }
    }
    _pickupDeliveryIdByShop[shopId] = pickupId;
    _standardDeliveryIdByShop[shopId] = deliveryId;

    return DigitalStoreDtoMapper.profileFromApi(
      shop: shop,
      operatingHours: rawHours,
      deliveryOptions: rawDelivery,
      followersCount: followers.isNotEmpty ? followers.length : null,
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
    final cached = _cachedShopRawByShop[shopId];
    final existing =
        (cached != null && cached.isNotEmpty) ? cached : await _fetchRawShop(shopId);

    final bizInfos = _asMap(existing['business_infos']);
    final gstInfos = _asMap(bizInfos['gst_infos']);
    gstInfos['registered'] = gstRegistered;
    if (gstRegistered && gstNumber != null && gstNumber.trim().isNotEmpty) {
      gstInfos['number'] = gstNumber.trim().toUpperCase();
    } else if (!gstRegistered) {
      gstInfos.remove('number');
    }
    bizInfos['gst_infos'] = gstInfos;

    final addInfos = _asMap(existing['additional_infos']);
    if (contactEmail.trim().isNotEmpty) {
      addInfos['emails'] = [contactEmail.trim()];
    }
    if (contactPhone.trim().isNotEmpty) {
      addInfos['mobile_numbers'] = [contactPhone.trim()];
    }
    if (website != null) {
      addInfos['website'] = website.trim().isEmpty ? null : website.trim();
    }
    if (instagram != null) {
      addInfos['instagram'] = instagram.trim().isEmpty ? null : instagram.trim();
    }
    if (facebook != null) {
      addInfos['facebook'] = facebook.trim().isEmpty ? null : facebook.trim();
    }
    if (logoUrl != null && logoUrl.trim().isNotEmpty) {
      addInfos['logo_url'] = logoUrl.trim();
    }
    if (bannerUrl != null && bannerUrl.trim().isNotEmpty) {
      addInfos['banner_url'] = bannerUrl.trim();
    }

    final existingAddr = _asMap(existing['address']);
    existingAddr['full_address'] = address.trim();
    if (latitude != null) existingAddr['latitude'] = latitude;
    if (longitude != null) existingAddr['longitude'] = longitude;

    final payload = <String, dynamic>{
      'id': shopId,
      'name': name.trim(),
      'tagline': tagline.trim(),
      'description': description.trim(),
      'address': existingAddr,
      'business_infos': bizInfos,
      'additional_infos': addInfos,
      if (category != null && category.trim().isNotEmpty)
        'categories': [category.trim()],
      if (logoUrl != null && logoUrl.trim().isNotEmpty)
        'logo_url': logoUrl.trim(),
      if (bannerUrl != null && bannerUrl.trim().isNotEmpty)
        'banner_url': bannerUrl.trim(),
    };

    await _apiClient.put(ApiEndpoints.shops, data: payload);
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
      ApiEndpoints.shopsUploadImages,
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
    await _apiClient.put(
      ApiEndpoints.shops,
      data: <String, dynamic>{
        'id': shopId,
        'visible_online': visible,
      },
    );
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
    final hourIds = _hourIdsFor(shopId);

    for (final h in hours) {
      final existingId = hourIds[h.day.apiValue];
      if (h.isOpen) {
        final payload = <String, dynamic>{
          'day': h.day.apiValue,
          'open_at': DigitalStoreDtoMapper.formatApiTime(h.openTime),
          'close_at': DigitalStoreDtoMapper.formatApiTime(h.closeTime),
        };
        if (existingId != null) {
          await _apiClient.put(
            '${ApiEndpoints.shops}/operating-hours/$existingId',
            data: <String, dynamic>{'id': existingId, ...payload},
          );
        } else {
          await _apiClient.post(
            '${ApiEndpoints.shops}/$shopId/operating-hours',
            data: payload,
          );
        }
      } else if (existingId != null) {
        await _apiClient.delete(
          '${ApiEndpoints.shops}/operating-hours/$existingId',
        );
      }
    }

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
    final pickupId = _pickupDeliveryIdByShop[shopId];
    final deliveryId = _standardDeliveryIdByShop[shopId];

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
    if (pickupId != null) {
      await _apiClient.put(
        '${ApiEndpoints.shops}/delivery/$pickupId',
        data: <String, dynamic>{'id': pickupId, ...pickupPayload},
      );
    } else {
      await _apiClient.post(
        '${ApiEndpoints.shops}/$shopId/delivery',
        data: pickupPayload,
      );
    }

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
    if (deliveryId != null) {
      await _apiClient.put(
        '${ApiEndpoints.shops}/delivery/$deliveryId',
        data: <String, dynamic>{'id': deliveryId, ...deliveryPayload},
      );
    } else {
      await _apiClient.post(
        '${ApiEndpoints.shops}/$shopId/delivery',
        data: deliveryPayload,
      );
    }

    return getStoreProfile();
  }

  @override
  Future<DigitalStoreProfile> updateReturnPolicy(StoreReturnPolicy policy) async {
    final shopId = _requireShopId();
    final cached = _cachedShopRawByShop[shopId];
    final existing =
        (cached != null && cached.isNotEmpty) ? cached : await _fetchRawShop(shopId);
    final addInfos = _asMap(existing['additional_infos']);
    addInfos.remove('refund_policy');
    addInfos['return_policy'] = <String, dynamic>{
      'type': policy.preset.apiValue,
      'title': policy.preset.title,
      'subtitle': policy.preset.subtitle,
      'details': policy.details,
      'allow_returns': policy.allowReturns,
      'is_exchange_only': policy.isExchangeOnly,
      'updated_at': DateTime.now().toIso8601String(),
    };

    await _apiClient.put(
      ApiEndpoints.shops,
      data: <String, dynamic>{
        'id': shopId,
        'additional_infos': addInfos,
      },
    );
    return getStoreProfile();
  }

  @override
  Future<DigitalStoreProfile> updateVacationSettings(
    VacationSettings settings,
  ) async {
    final shopId = _requireShopId();
    final cached = _cachedShopRawByShop[shopId];
    final existing =
        (cached != null && cached.isNotEmpty) ? cached : await _fetchRawShop(shopId);
    final addInfos = _asMap(existing['additional_infos']);
    final resumeDate = settings.resumeDate;

    addInfos['vacation_mode'] = settings.enabled;
    addInfos['vacation_message'] = settings.message;
    addInfos['vacation_resume_date'] = resumeDate;
    addInfos['vacation_infos'] = <String, dynamic>{
      'enabled': settings.enabled,
      'message': settings.message,
      'resume_date': resumeDate,
    };

    await _apiClient.put(
      ApiEndpoints.shops,
      data: <String, dynamic>{
        'id': shopId,
        'additional_infos': addInfos,
      },
    );
    return getStoreProfile();
  }

  @override
  Future<DigitalStoreProfile> requestStoreDeletion(String confirmationText) async {
    if (confirmationText.trim() != 'DELETE') {
      throw ArgumentError(
        'Please type DELETE in uppercase to confirm store deletion request.',
      );
    }
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.shops}/$shopId/request-deletion',
      data: const <String, dynamic>{},
    );
    final profile = await getStoreProfile();
    return profile.copyWith(deletionRequested: true, visibleOnline: false);
  }

  @override
  Future<List<StoreAnnouncement>> getAnnouncements({
    StoreAnnouncementStatus? status,
    String query = '',
  }) async {
    final shopId = _requireShopId();
    final pinnedIds = _pinnedIdsFor(shopId);
    final res = await _apiClient.get('${ApiEndpoints.shops}/$shopId/announcements');
    final items = ApiResponseParser.extractList(res)
        .map((row) {
          final mapped = DigitalStoreDtoMapper.announcementFromApi(row);
          if (pinnedIds.contains(mapped.id)) {
            return mapped.copyWith(isPinned: true);
          }
          return mapped;
        })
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
      '${ApiEndpoints.shops}/$shopId/announcements',
      data: <String, dynamic>{
        'type': DigitalStoreDtoMapper.announcementTypeToApi(type),
        'message': message.trim(),
        'title': ?cleanTitle,
        'call_to_action': null,
        'image_url': ?cleanImg,
        if (scheduleAt != null) 'schedule_at': scheduleAt.toIso8601String(),
        if (expireAt != null) 'expire_at': expireAt.toIso8601String(),
        'is_pinned': isPinned,
        'send_to': 'ALL_FOLLOWED_USERS',
        'status': DigitalStoreDtoMapper.announcementStatusToApi(status),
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
    final parsedId = int.tryParse(announcement.id) ?? announcement.id;

    final res = await _apiClient.put(
      '${ApiEndpoints.shops}/$shopId/announcements',
      data: <String, dynamic>{
        'id': parsedId,
        'type': DigitalStoreDtoMapper.announcementTypeToApi(announcement.type),
        'message': announcement.message.trim(),
        'title': ?cleanTitle,
        'call_to_action': null,
        'image_url': ?cleanImg,
        if (announcement.scheduleAt != null)
          'schedule_at': announcement.scheduleAt!.toIso8601String(),
        if (announcement.expireAt != null)
          'expire_at': announcement.expireAt!.toIso8601String(),
        'is_pinned': announcement.isPinned,
        'status': DigitalStoreDtoMapper.announcementStatusToApi(announcement.status),
        'send_to': 'ALL_FOLLOWED_USERS',
      },
    );
    final map = ApiResponseParser.extractMap(res);
    if (map == null) return announcement;
    return DigitalStoreDtoMapper.announcementFromApi(map)
        .copyWith(isPinned: announcement.isPinned);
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

    final parsedId = int.tryParse(id) ?? id;
    await _apiClient.put(
      '${ApiEndpoints.shops}/$shopId/announcements',
      data: <String, dynamic>{
        'id': parsedId,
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
    await _apiClient.put(
      ApiEndpoints.inventories,
      data: <String, dynamic>{
        'id': productId,
        'shop_id': shopId,
        'visible_online': nextVisible,
      },
    );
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
      await _apiClient.put(
        ApiEndpoints.inventories,
        data: <String, dynamic>{
          'id': pid,
          'shop_id': shopId,
          'visible_online': visible,
        },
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

    final detailsList = override.additionalDetails
        .take(3)
        .map((d) => d.toJson())
        .toList();
    final policyPreset = override.returnPolicyOverride;
    final policyPayload = policyPreset == null
        ? null
        : <String, dynamic>{
            'type': policyPreset.apiValue,
            'title': policyPreset.title,
            'subtitle': policyPreset.subtitle,
            'details': policyPreset.defaultDetails,
            'allow_returns': policyPreset.defaultAllowReturns,
            'is_exchange_only': policyPreset.defaultExchangeOnly,
          };

    await _apiClient.put(
      ApiEndpoints.inventories,
      data: <String, dynamic>{
        'id': productId,
        'shop_id': shopId,
        if (override.visibleOnline != null)
          'visible_online': override.visibleOnline,
        if (override.description != null) 'description': override.description,
        'online_sell_price': override.onlineSellingPrice,
        'return_policy': policyPayload,
        'additional_details': detailsList,
        'additional_infos': <String, dynamic>{
          'additional_details': detailsList,
        },
      },
    );
  }

  @override
  Future<List<StoreCustomerReview>> getReviews({
    String query = '',
    int? exactStars,
  }) async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      '${ApiEndpoints.digitalStore}/shops/$shopId/reviews',
      queryParameters: const <String, dynamic>{'limit': 100, 'offset': 0},
    );
    final q = query.trim().toLowerCase();
    return ApiResponseParser.extractList(res)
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
    try {
      final res = await _apiClient.get(
        '${ApiEndpoints.digitalStore}/shops/$shopId/reviews/summary',
      );
      final map = ApiResponseParser.extractMap(res);
      if (map != null) {
        return DigitalStoreDtoMapper.reviewSummaryFromApi(map);
      }
    } catch (_) {}
    final reviews = await getReviews();
    return DigitalStoreDtoMapper.reviewSummaryFromApi(
      const <String, dynamic>{},
      fallbackReviews: reviews,
    );
  }
}
