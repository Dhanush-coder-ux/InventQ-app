import 'package:flutter/material.dart';
import '../models/digital_store_model.dart';

/// Translates `Hyperlocal-ShopEmp-Service` (`/shops/*`) and
/// `Hyperlocal-DigitalStoreUser-Service` (`/digitalstore/*`) payloads to/from
/// Flutter [DigitalStoreProfile], [StoreAnnouncement], and review models.
class DigitalStoreDtoMapper {
  DigitalStoreDtoMapper._();

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const <String, dynamic>{};
  }

  static List<Map<String, dynamic>> _asList(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const <Map<String, dynamic>>[];
  }

  static double _toDouble(dynamic v, [double fallback = 0.0]) {
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? fallback;
    return fallback;
  }

  static int _toInt(dynamic v, [int fallback = 0]) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? fallback;
    return fallback;
  }

  static TimeOfDay parseTimeOfDay(
    String? raw, {
    TimeOfDay fallback = const TimeOfDay(hour: 9, minute: 0),
  }) {
    if (raw == null || raw.trim().isEmpty) return fallback;
    final clean = raw.replaceAll('+00:00', '').replaceAll('Z', '').trim();
    final parts = clean.split(':');
    if (parts.length < 2) return fallback;
    final h = int.tryParse(parts[0]) ?? fallback.hour;
    final m = int.tryParse(parts[1]) ?? fallback.minute;
    return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
  }

  static String formatApiTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}:00';

  static String formatShopAddress(dynamic rawAddress) {
    if (rawAddress is String) return rawAddress.trim();
    final addr = _asMap(rawAddress);
    if (addr.isEmpty) return '';
    final full = (addr['full_address'] ?? addr['fullAddress'] ?? '').toString().trim();
    if (full.isNotEmpty) return full;
    final parts = [
      addr['street'],
      addr['city'],
      addr['state'],
      addr['zip_code'] ?? addr['pincode'],
    ]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .map((e) => e.toString().trim())
        .toList();
    return parts.join(', ');
  }

  static List<StoreOperatingHour> operatingHoursFromApi(
    List<Map<String, dynamic>> rawHours,
  ) {
    final byDay = <String, Map<String, dynamic>>{};
    for (final row in rawHours) {
      final d = (row['day'] ?? '').toString().trim().toUpperCase();
      if (d.isNotEmpty) byDay[d] = row;
    }

    return WeekDay.values.map((day) {
      final matched = byDay[day.apiValue];
      if (matched == null) {
        return StoreOperatingHour(
          day: day,
          isOpen: false,
          openTime: const TimeOfDay(hour: 9, minute: 0),
          closeTime: const TimeOfDay(hour: 21, minute: 0),
        );
      }
      return StoreOperatingHour(
        day: day,
        isOpen: matched['is_open'] == false ? false : true,
        openTime: parseTimeOfDay(
          (matched['open_at'] ?? matched['open_time'])?.toString(),
          fallback: const TimeOfDay(hour: 9, minute: 0),
        ),
        closeTime: parseTimeOfDay(
          (matched['close_at'] ?? matched['close_time'])?.toString(),
          fallback: const TimeOfDay(hour: 21, minute: 0),
        ),
      );
    }).toList();
  }

  static StoreDeliveryConfig deliveryConfigFromApi(
    List<Map<String, dynamic>> options,
  ) {
    Map<String, dynamic>? pickup;
    Map<String, dynamic>? delivery;

    const pickupTypes = {'PICKUP_ONLY', 'STORE_PICKUP', 'PICKUP'};
    for (final opt in options) {
      final t = (opt['type'] ?? '').toString().trim().toUpperCase();
      if (pickupTypes.contains(t)) {
        pickup ??= opt;
      } else {
        delivery ??= opt;
      }
    }

    final pricingRaw =
        (delivery?['pricing_model'] ?? 'DISTANCE_TIERED').toString().trim().toUpperCase();
    final pricingModel = pricingRaw == 'FLAT'
        ? DeliveryPricingModel.flat
        : DeliveryPricingModel.distanceTiered;

    final delByRaw =
        (delivery?['delivery_by'] ?? 'INHOUSE').toString().trim().toUpperCase();
    final deliveryBy = delByRaw == 'PARTNERS'
        ? DeliveryFulfillmentMode.partners
        : DeliveryFulfillmentMode.inhouse;

    return StoreDeliveryConfig(
      pickupEnabled: pickup != null ? (pickup['enabled'] != false) : true,
      pickupSpeed: (pickup?['speed'] ?? 'Ready in 30 mins').toString(),
      pickupMinOrder: _toDouble(pickup?['min_order_amount'], 0),
      pickupRadiusKm: _toDouble(pickup?['radius'], 5),
      deliveryEnabled: delivery != null ? (delivery['enabled'] != false) : true,
      pricingModel: pricingModel,
      baseCharge: _toDouble(delivery?['delivery_charge'], 30),
      baseDistanceKm: _toDouble(delivery?['base_distance'], 3),
      extraDistanceStepKm: _toDouble(delivery?['extra_distance_step'], 1),
      extraChargePerStep: _toDouble(delivery?['charge_per_km'], 10),
      freeDeliveryThreshold: _toDouble(delivery?['free_shipping_amount'], 500),
      maxRadiusKm: _toDouble(delivery?['radius'], 10),
      minOrderAmount: _toDouble(delivery?['min_order_amount'], 100),
      estimatedSpeed: (delivery?['speed'] ?? 'Within 2 hours').toString(),
      deliveryBy: deliveryBy,
    );
  }

  static ReturnPolicyPreset _parsePolicyPreset(String? rawType) {
    final normalized = (rawType ?? '').trim().toLowerCase();
    for (final preset in ReturnPolicyPreset.values) {
      if (preset.apiValue == normalized) return preset;
    }
    return ReturnPolicyPreset.sevenDaysReturn;
  }

  static DigitalStoreProfile profileFromApi({
    required Map<String, dynamic> shop,
    List<Map<String, dynamic>> operatingHours = const [],
    List<Map<String, dynamic>> deliveryOptions = const [],
    int? followersCount,
  }) {
    final ds = _asMap(shop['digital_store']);
    final basic = _asMap(shop['basic_details']);
    final bizSettings = _asMap(shop['business_settings']);
    final gstSettings = _asMap(bizSettings['gst']);
    final loc = _asMap(shop['location']);
    final coords = _asMap(loc['coordinates']);
    final media = _asMap(shop['media']);
    final mediaProfile = _asMap(media['profile']);
    final mediaBanner = _asMap(media['banner']);
    final storeDetails = _asMap(ds['store_details']);
    final branding = _asMap(ds['branding']);
    final dsVacation = _asMap(ds['vacation']);
    final dsOrdering = _asMap(ds['ordering']);

    final shopId = (shop['id'] ?? shop['shop_id'] ?? '').toString();
    final bizInfos = _asMap(shop['business_infos'] ?? shop['businessInfos']);
    final gstInfos = _asMap(bizInfos['gst_infos'] ?? bizInfos['gstInfos']);
    final addInfos = _asMap(shop['additional_infos'] ?? shop['additionalInfos']);
    final categories = shop['categories'] is List
        ? (shop['categories'] as List).map((e) => e.toString()).toList()
        : const <String>[];

    final emails = addInfos['emails'] is List
        ? (addInfos['emails'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final phones = addInfos['mobile_numbers'] is List
        ? (addInfos['mobile_numbers'] as List).map((e) => e.toString()).toList()
        : const <String>[];

    final rawReturnPolicy = _asMap(
      ds['return_policy'] ??
          shop['return_policy'] ??
          shop['refund_policy'] ??
          addInfos['return_policy'] ??
          addInfos['refund_policy'],
    );
    final preset = _parsePolicyPreset(rawReturnPolicy['type']?.toString());
    final returnPolicy = StoreReturnPolicy(
      preset: preset,
      details: (rawReturnPolicy['details'] ?? preset.defaultDetails).toString(),
      allowReturns: rawReturnPolicy.containsKey('allow_returns')
          ? rawReturnPolicy['allow_returns'] == true
          : preset.defaultAllowReturns,
      isExchangeOnly: rawReturnPolicy.containsKey('is_exchange_only')
          ? rawReturnPolicy['is_exchange_only'] == true
          : preset.defaultExchangeOnly,
      updatedAt: DateTime.tryParse(
            (rawReturnPolicy['updated_at'] ?? '').toString(),
          ) ??
          DateTime.now(),
    );

    final vacInfos = _asMap(shop['vacation_infos'] ?? addInfos['vacation_infos']);
    final vacation = VacationSettings(
      enabled: (dsVacation['is_enabled'] ??
              ds['vacation_mode'] ??
              shop['vacation_mode'] ??
              addInfos['vacation_mode'] ??
              vacInfos['enabled']) ==
          true,
      message: (dsVacation['message'] ??
              ds['vacation_message'] ??
              addInfos['vacation_message'] ??
              vacInfos['message'] ??
              'We are temporarily taking a break. We will resume taking online orders shortly.')
          .toString(),
      resumeDate:
          (dsVacation['resume_date'] ??
                  ds['vacation_resume_date'] ??
                  addInfos['vacation_resume_date'] ??
                  vacInfos['resume_date'])
              ?.toString(),
    );

    final gstRegistered = (gstSettings['is_registered'] ??
            shop['is_gst_registered'] ??
            gstInfos['registered']) ==
        true;
    final gstNumber = (gstSettings['gst_number'] ??
            shop['gst_number'] ??
            gstInfos['number'] ??
            '')
        .toString()
        .trim();
    final name = (basic['name'] ?? shop['name'] ?? storeDetails['name'] ?? ds['store_name'] ?? 'Retail Store').toString();
    final explicitSlug = (storeDetails['slug'] ?? ds['store_slug'] ?? '').toString().trim();
    final slug = explicitSlug.isNotEmpty
        ? explicitSlug
        : name
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
            .replaceAll(RegExp(r'^-|-$'), '');
    final storeUrl = (shop['store_url'] ??
            addInfos['website'] ??
            'https://inventq.store/${slug.isEmpty ? shopId : slug}')
        .toString();

    List<Map<String, dynamic>> hoursFromWorkingHours(dynamic rawWh) {
      if (rawWh is! Map) return const [];
      const keyToDay = {
        'mon': 'MONDAY',
        'tue': 'TUESDAY',
        'wed': 'WEDNESDAY',
        'thu': 'THURSDAY',
        'fri': 'FRIDAY',
        'sat': 'SATURDAY',
        'sun': 'SUNDAY',
      };
      final rows = <Map<String, dynamic>>[];
      rawWh.forEach((k, v) {
        if (v is! Map) return;
        final mappedDay = keyToDay[k.toString().trim().toLowerCase()] ??
            k.toString().trim().toUpperCase();
        rows.add(<String, dynamic>{
          'day': mappedDay,
          'is_open': v['is_closed'] != true && v['is_open'] != false,
          'open_at': v['open_time'] ?? v['open_at'] ?? '09:00',
          'close_at': v['close_time'] ?? v['close_at'] ?? '21:00',
        });
      });
      return rows;
    }

    final embeddedHours = operatingHours.isNotEmpty
        ? operatingHours
        : (ds['working_hours'] is Map
              ? hoursFromWorkingHours(ds['working_hours'])
              : (shop['working_hours'] is Map
                    ? hoursFromWorkingHours(shop['working_hours'])
                    : _asList(shop['operating_hours'])));
    final dsDeliveryList = _asList(
      dsOrdering['delivery_options'] ?? ds['delivery_options'],
    );
    final embeddedDelivery = deliveryOptions.isNotEmpty
        ? deliveryOptions
        : (dsDeliveryList.isNotEmpty
              ? dsDeliveryList
              : _asList(shop['delivery_options']));
    String? cleanMedia(dynamic v) {
      final s = v?.toString().trim() ?? '';
      if (s.isEmpty || s.toLowerCase() == 'null' || s.toLowerCase() == 'undefined') {
        return null;
      }
      return s;
    }

    final rawAddr = _asMap(shop['address']);
    final logoUrl = cleanMedia(
      mediaProfile['url'] ??
          shop['profile_image_url'] ??
          shop['logo_url'] ??
          shop['logoUrl'] ??
          shop['logo'] ??
          addInfos['logo_url'] ??
          addInfos['logo'],
    );
    final bannerUrl = cleanMedia(
      mediaBanner['url'] ??
          shop['banner_image_url'] ??
          shop['banner_url'] ??
          shop['bannerUrl'] ??
          shop['banner'] ??
          addInfos['banner_url'] ??
          addInfos['banner'],
    );
    final hasDigitalStore = (bizSettings['has_digital_store'] ??
            shop['has_digital_store']) ==
        true;
    final dsActive = storeDetails['is_active'] ??
        ds['is_active'] ??
        shop['visible_online'];
    final isConfigured = hasDigitalStore ||
        ds.isNotEmpty ||
        dsActive == true ||
        shop['can_show_digital_store_dashboard'] == true ||
        shop['is_digital_store_configured'] == true ||
        shop['has_operating_hours'] == true ||
        shop['has_delivery_options'] == true ||
        embeddedHours.isNotEmpty ||
        embeddedDelivery.isNotEmpty;

    double? parseCoord(dynamic v) {
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v.trim());
      return null;
    }

    final resolvedLat =
        parseCoord(coords['latitude'] ?? shop['latitude'] ?? rawAddr['latitude']);
    final resolvedLng =
        parseCoord(coords['longitude'] ?? shop['longitude'] ?? rawAddr['longitude']);

    return DigitalStoreProfile(
      shopId: shopId,
      name: name,
      tagline: (branding['tagline'] ?? ds['tagline'] ?? shop['tagline'] ?? '').toString(),
      description: (ds['description'] ?? shop['description'] ?? '').toString(),
      address: formatShopAddress(shop['address']),
      contactPhone:
          (phones.isNotEmpty
                  ? phones.first
                  : (shop['phone'] ?? shop['mobile_number'] ?? ''))
              .toString(),
      contactEmail:
          (emails.isNotEmpty ? emails.first : (shop['email'] ?? '')).toString(),
      category: categories.isNotEmpty ? categories.join(', ') : 'General Retail',
      gstRegistered: gstRegistered,
      gstNumber: gstNumber.isNotEmpty ? gstNumber : null,
      storeUrl: storeUrl,
      logoUrl: (logoUrl != null && logoUrl.isNotEmpty) ? logoUrl : null,
      bannerUrl: (bannerUrl != null && bannerUrl.isNotEmpty) ? bannerUrl : null,
      website: (ds['website'] ?? addInfos['website'])?.toString(),
      instagram: (ds['instagram'] ?? addInfos['instagram'])?.toString(),
      facebook: (ds['facebook'] ?? addInfos['facebook'] ?? addInfos['twitter'])?.toString(),
      latitude: resolvedLat,
      longitude: resolvedLng,
      needsSetup: !isConfigured,
      visibleOnline: dsActive == true,
      followersCount: followersCount ??
          _toInt(shop['followers_count'] ?? shop['follower_count'], 0),
      operatingHours: operatingHoursFromApi(embeddedHours),
      deliveryConfig: deliveryConfigFromApi(embeddedDelivery),
      returnPolicy: returnPolicy,
      vacation: vacation,
      deletionRequested: shop['is_deleted'] == true ||
          addInfos['deletion_requested'] == true,
    );
  }

  static StoreAnnouncementType announcementTypeFromApi(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    if (normalized == 'OFFER') return StoreAnnouncementType.offer;
    if (normalized == 'URGENT') return StoreAnnouncementType.urgent;
    if (normalized == 'UPDATES' ||
        normalized == 'UPDATE' ||
        normalized == 'MAINTENANCE') {
      return StoreAnnouncementType.maintenance;
    }
    return StoreAnnouncementType.general;
  }

  static String announcementTypeToApi(StoreAnnouncementType type) {
    switch (type) {
      case StoreAnnouncementType.general:
        return 'GENERAL';
      case StoreAnnouncementType.offer:
        return 'OFFER';
      case StoreAnnouncementType.urgent:
        return 'URGENT';
      case StoreAnnouncementType.maintenance:
        return 'MAINTENANCE';
    }
  }

  static StoreAnnouncementStatus announcementStatusFromApi(
    String? raw, {
    DateTime? scheduleAt,
    DateTime? expireAt,
  }) {
    if (expireAt != null && expireAt.isBefore(DateTime.now())) {
      return StoreAnnouncementStatus.expired;
    }
    final normalized = (raw ?? '').trim().toUpperCase();
    switch (normalized) {
      case 'PUBLISHED':
      case 'ACTIVE':
      case 'LIVE':
        return StoreAnnouncementStatus.published;
      case 'SCHEDULED':
        return StoreAnnouncementStatus.scheduled;
      case 'EXPIRED':
        return StoreAnnouncementStatus.expired;
      case 'DRAFT':
      default:
        if (scheduleAt != null && scheduleAt.isAfter(DateTime.now())) {
          return StoreAnnouncementStatus.scheduled;
        }
        return StoreAnnouncementStatus.draft;
    }
  }

  static String announcementStatusToApi(StoreAnnouncementStatus status) {
    switch (status) {
      case StoreAnnouncementStatus.draft:
        return 'DRAFT';
      case StoreAnnouncementStatus.scheduled:
        return 'SCHEDULED';
      case StoreAnnouncementStatus.published:
        return 'PUBLISHED';
      case StoreAnnouncementStatus.expired:
        return 'EXPIRED';
    }
  }

  static StoreAnnouncement announcementFromApi(Map<String, dynamic> json) {
    final scheduleAt = DateTime.tryParse((json['schedule_at'] ?? '').toString());
    final expireAt = DateTime.tryParse((json['expire_at'] ?? '').toString());
    final createdAt = DateTime.tryParse((json['created_at'] ?? '').toString()) ??
        DateTime.now();
    final updatedAt = DateTime.tryParse((json['updated_at'] ?? '').toString()) ??
        createdAt;
    final rawTitle = (json['title'] ?? json['call_to_action'])?.toString().trim();
    final rawImg = (json['image_url'] ?? json['banner_url'])?.toString().trim();

    return StoreAnnouncement(
      id: (json['id'] ?? '').toString(),
      title: (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null,
      message: (json['message'] ?? '').toString(),
      imageUrl: (rawImg != null && rawImg.isNotEmpty) ? rawImg : null,
      type: announcementTypeFromApi((json['category'] ?? json['type'])?.toString()),
      status: announcementStatusFromApi(
        json['status']?.toString() ?? (json['is_active'] == false ? 'DRAFT' : 'PUBLISHED'),
        scheduleAt: scheduleAt,
        expireAt: expireAt,
      ),
      isPinned: json['is_pinned'] == true,
      scheduleAt: scheduleAt,
      expireAt: expireAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  static StoreCustomerReview reviewFromApi(Map<String, dynamic> json) {
    return StoreCustomerReview(
      id: (json['id'] ?? json['review_id'] ?? '').toString(),
      userName: (json['user_name'] ??
              json['customer_name'] ??
              json['userName'] ??
              'Customer')
          .toString(),
      rating: _toInt(json['rating'], 5).clamp(1, 5),
      reviewText: (json['review_text'] ??
              json['comment'] ??
              json['review'] ??
              '')
          .toString(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  static StoreReviewSummary reviewSummaryFromApi(
    Map<String, dynamic> json, {
    List<StoreCustomerReview> fallbackReviews = const [],
  }) {
    final avg = _toDouble(json['average_rating'] ?? json['avg_rating'], -1);
    final cnt = _toInt(json['review_count'] ?? json['total_reviews'], -1);
    final rawStars = _asMap(json['star_counts'] ?? json['rating_distribution']);
    if (avg >= 0 && cnt >= 0) {
      final starCounts = <int, int>{};
      for (final star in [5, 4, 3, 2, 1]) {
        starCounts[star] = _toInt(rawStars['$star'], 0);
      }
      return StoreReviewSummary(
        averageRating: double.parse(avg.toStringAsFixed(1)),
        reviewCount: cnt,
        starCounts: starCounts,
      );
    }

    if (fallbackReviews.isEmpty) {
      return const StoreReviewSummary(
        averageRating: 0,
        reviewCount: 0,
        starCounts: <int, int>{},
      );
    }
    final counts = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    var total = 0;
    for (final r in fallbackReviews) {
      total += r.rating;
      counts[r.rating] = (counts[r.rating] ?? 0) + 1;
    }
    return StoreReviewSummary(
      averageRating:
          double.parse((total / fallbackReviews.length).toStringAsFixed(1)),
      reviewCount: fallbackReviews.length,
      starCounts: counts,
    );
  }
}
