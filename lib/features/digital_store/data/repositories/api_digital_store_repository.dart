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

  Map<String, dynamic> _cachedShopRaw = const <String, dynamic>{};
  final Map<String, int> _operatingHourIdsByDay = <String, int>{};
  int? _pickupDeliveryId;
  int? _standardDeliveryId;
  final Set<String> _pinnedAnnouncementIds = <String>{};
  final Map<String, ProductOnlineOverride> _productOverrides =
      <String, ProductOnlineOverride>{};

  ApiDigitalStoreRepository({
    required ApiClient apiClient,
    required IProductRepository productRepository,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
        _productRepository = productRepository,
        _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for digital store operation.');
    }
    return shopId;
  }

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
    _cachedShopRaw = Map<String, dynamic>.from(map);
    return _cachedShopRaw;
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

    _operatingHourIdsByDay.clear();
    for (final h in rawHours) {
      final day = (h['day'] ?? '').toString().trim().toUpperCase();
      final id = h['id'];
      if (day.isNotEmpty && id is num) {
        _operatingHourIdsByDay[day] = id.toInt();
      }
    }

    _pickupDeliveryId = null;
    _standardDeliveryId = null;
    const pickupTypes = {'PICKUP_ONLY', 'STORE_PICKUP', 'PICKUP'};
    for (final d in rawDelivery) {
      final t = (d['type'] ?? '').toString().trim().toUpperCase();
      final id = d['id'];
      if (id is! num) continue;
      if (pickupTypes.contains(t)) {
        _pickupDeliveryId ??= id.toInt();
      } else {
        _standardDeliveryId ??= id.toInt();
      }
    }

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
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('Store name cannot be empty.');
    }
    final shopId = _requireShopId();
    final existing =
        _cachedShopRaw.isNotEmpty ? _cachedShopRaw : await _fetchRawShop(shopId);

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

    final existingAddr = _asMap(existing['address']);
    existingAddr['full_address'] = address.trim();

    await _apiClient.put(
      ApiEndpoints.shops,
      data: <String, dynamic>{
        'id': shopId,
        'name': name.trim(),
        'tagline': tagline.trim(),
        'description': description.trim(),
        'address': existingAddr,
        'business_infos': bizInfos,
        'additional_infos': addInfos,
      },
    );
    return getStoreProfile();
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

    for (final h in hours) {
      final existingId = _operatingHourIdsByDay[h.day.apiValue];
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
    final pickupPayload = <String, dynamic>{
      'type': 'PICKUP_ONLY',
      'enabled': config.pickupEnabled,
      'speed': config.pickupSpeed,
      'min_order_amount': config.pickupMinOrder,
    };
    if (_pickupDeliveryId != null) {
      await _apiClient.put(
        '${ApiEndpoints.shops}/delivery/$_pickupDeliveryId',
        data: <String, dynamic>{'id': _pickupDeliveryId, ...pickupPayload},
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
    if (_standardDeliveryId != null) {
      await _apiClient.put(
        '${ApiEndpoints.shops}/delivery/$_standardDeliveryId',
        data: <String, dynamic>{'id': _standardDeliveryId, ...deliveryPayload},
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
    final existing =
        _cachedShopRaw.isNotEmpty ? _cachedShopRaw : await _fetchRawShop(shopId);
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
    final existing =
        _cachedShopRaw.isNotEmpty ? _cachedShopRaw : await _fetchRawShop(shopId);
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
    final res = await _apiClient.get('${ApiEndpoints.shops}/$shopId/announcements');
    final items = ApiResponseParser.extractList(res)
        .map((row) {
          final mapped = DigitalStoreDtoMapper.announcementFromApi(row);
          if (_pinnedAnnouncementIds.contains(mapped.id)) {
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
    required StoreAnnouncementType type,
    StoreAnnouncementStatus status = StoreAnnouncementStatus.published,
    bool isPinned = false,
  }) async {
    _validateAnnouncementMessage(message);
    final shopId = _requireShopId();
    final callToAction = (title?.trim().isNotEmpty ?? false) ? title!.trim() : null;

    final res = await _apiClient.post(
      '${ApiEndpoints.shops}/$shopId/announcements',
      data: <String, dynamic>{
        'type': DigitalStoreDtoMapper.announcementTypeToApi(type),
        'message': message.trim(),
        'call_to_action': ?callToAction,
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
      _pinnedAnnouncementIds.add(created.id);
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
    final callToAction = (announcement.title?.trim().isNotEmpty ?? false)
        ? announcement.title!.trim()
        : null;
    final parsedId = int.tryParse(announcement.id) ?? announcement.id;

    final res = await _apiClient.put(
      '${ApiEndpoints.shops}/$shopId/announcements',
      data: <String, dynamic>{
        'id': parsedId,
        'type': DigitalStoreDtoMapper.announcementTypeToApi(announcement.type),
        'message': announcement.message.trim(),
        'call_to_action': ?callToAction,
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
    _pinnedAnnouncementIds.remove(id);
    await _apiClient.delete('${ApiEndpoints.shops}/$shopId/announcements/$id');
  }

  @override
  Future<StoreAnnouncement> togglePinAnnouncement(String id) async {
    if (_pinnedAnnouncementIds.contains(id)) {
      _pinnedAnnouncementIds.remove(id);
    } else {
      _pinnedAnnouncementIds.add(id);
    }
    final all = await getAnnouncements();
    return all.firstWhere(
      (a) => a.id == id,
      orElse: () => throw StateError('Announcement not found.'),
    );
  }

  @override
  Future<void> toggleProductOnlineVisibility(String productId) async {
    final product = await _productRepository.getProductById(productId);
    if (product == null) throw StateError('Product not found.');
    await _productRepository.updateProduct(
      product.copyWith(
        visibleOnline: !product.visibleOnline,
        updatedAt: DateTime.now(),
      ),
    );
  }

  @override
  ProductOnlineOverride getProductOverride(String productId) {
    return _productOverrides[productId] ?? const ProductOnlineOverride();
  }

  @override
  void updateProductOverride(
    String productId,
    ProductOnlineOverride override,
  ) {
    _productOverrides[productId] = override;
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
