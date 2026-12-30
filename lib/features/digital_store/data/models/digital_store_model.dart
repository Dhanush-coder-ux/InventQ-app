import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Announcement categories from `Announcement.tsx`.
enum StoreAnnouncementType {
  general('General', 'Store news & announcements', Icons.campaign_outlined),
  offer('Offer', 'Discounts & promotional sales', Icons.local_offer_outlined),
  urgent('Urgent', 'Critical alerts & urgent notices', Icons.error_outline_rounded),
  maintenance('Maintenance', 'Hours, holiday & logistics updates', Icons.sync_outlined);

  final String label;
  final String description;
  final IconData icon;

  const StoreAnnouncementType(this.label, this.description, this.icon);
}

enum StoreAnnouncementStatus {
  draft('Draft'),
  scheduled('Scheduled'),
  published('Published'),
  expired('Expired');

  final String label;

  const StoreAnnouncementStatus(this.label);
}

class StoreAnnouncement {
  static const int maxCharLimit = 200;

  final String id;
  final String? title;
  final String message;
  final String? imageUrl;
  final StoreAnnouncementType type;
  final StoreAnnouncementStatus status;
  final bool isPinned;
  final DateTime? scheduleAt;
  final DateTime? expireAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const StoreAnnouncement({
    required this.id,
    this.title,
    required this.message,
    this.imageUrl,
    this.type = StoreAnnouncementType.general,
    this.status = StoreAnnouncementStatus.published,
    this.isPinned = false,
    this.scheduleAt,
    this.expireAt,
    required this.createdAt,
    required this.updatedAt,
  });

  StoreAnnouncement copyWith({
    String? id,
    String? title,
    bool clearTitle = false,
    String? message,
    String? imageUrl,
    bool clearImageUrl = false,
    StoreAnnouncementType? type,
    StoreAnnouncementStatus? status,
    bool? isPinned,
    DateTime? scheduleAt,
    bool clearSchedule = false,
    DateTime? expireAt,
    bool clearExpire = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return StoreAnnouncement(
      id: id ?? this.id,
      title: clearTitle ? null : (title ?? this.title),
      message: message ?? this.message,
      imageUrl: clearImageUrl ? null : (imageUrl ?? this.imageUrl),
      type: type ?? this.type,
      status: status ?? this.status,
      isPinned: isPinned ?? this.isPinned,
      scheduleAt: clearSchedule ? null : (scheduleAt ?? this.scheduleAt),
      expireAt: clearExpire ? null : (expireAt ?? this.expireAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

enum WeekDay {
  monday('MONDAY', 'Monday', 'Mon'),
  tuesday('TUESDAY', 'Tuesday', 'Tue'),
  wednesday('WEDNESDAY', 'Wednesday', 'Wed'),
  thursday('THURSDAY', 'Thursday', 'Thu'),
  friday('FRIDAY', 'Friday', 'Fri'),
  saturday('SATURDAY', 'Saturday', 'Sat'),
  sunday('SUNDAY', 'Sunday', 'Sun');

  final String apiValue;
  final String label;
  final String shortLabel;

  const WeekDay(this.apiValue, this.label, this.shortLabel);
}

class StoreOperatingHour {
  final WeekDay day;
  final bool isOpen;
  final TimeOfDay openTime;
  final TimeOfDay closeTime;

  const StoreOperatingHour({
    required this.day,
    required this.isOpen,
    required this.openTime,
    required this.closeTime,
  });

  String get formattedRange {
    if (!isOpen) return 'Closed';
    return '${_formatTimeOfDay(openTime)} – ${_formatTimeOfDay(closeTime)}';
  }

  static String _formatTimeOfDay(TimeOfDay t) {
    final period = t.hour >= 12 ? 'PM' : 'AM';
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m $period';
  }

  StoreOperatingHour copyWith({
    bool? isOpen,
    TimeOfDay? openTime,
    TimeOfDay? closeTime,
  }) {
    return StoreOperatingHour(
      day: day,
      isOpen: isOpen ?? this.isOpen,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
    );
  }
}

enum DeliveryPricingModel {
  flat('FLAT', 'Flat Rate'),
  distanceTiered('DISTANCE_TIERED', 'Distance-Tiered');

  final String apiValue;
  final String label;

  const DeliveryPricingModel(this.apiValue, this.label);
}

enum DeliveryFulfillmentMode {
  inhouse('INHOUSE', 'In-House Staff'),
  partners('PARTNERS', 'Delivery Partners');

  final String apiValue;
  final String label;

  const DeliveryFulfillmentMode(this.apiValue, this.label);
}

typedef DeliveryFeeEstimate = ({
  bool deliverable,
  double fee,
  String summary,
});

/// Store Pickup & Local Delivery configuration matching `Deliveryinfo.tsx`.
class StoreDeliveryConfig {
  final bool pickupEnabled;
  final String pickupSpeed;
  final double pickupMinOrder;
  final double pickupRadiusKm;

  final bool deliveryEnabled;
  final DeliveryPricingModel pricingModel;
  final double baseCharge;
  final double baseDistanceKm;
  final double extraDistanceStepKm;
  final double extraChargePerStep;
  final double freeDeliveryThreshold;
  final double maxRadiusKm;
  final double minOrderAmount;
  final String estimatedSpeed;
  final DeliveryFulfillmentMode deliveryBy;

  const StoreDeliveryConfig({
    this.pickupEnabled = true,
    this.pickupSpeed = 'Same Day',
    this.pickupMinOrder = 0,
    this.pickupRadiusKm = 5,
    this.deliveryEnabled = true,
    this.pricingModel = DeliveryPricingModel.distanceTiered,
    this.baseCharge = 30,
    this.baseDistanceKm = 3,
    this.extraDistanceStepKm = 1,
    this.extraChargePerStep = 10,
    this.freeDeliveryThreshold = 500,
    this.maxRadiusKm = 10,
    this.minOrderAmount = 100,
    this.estimatedSpeed = 'Within a day',
    this.deliveryBy = DeliveryFulfillmentMode.inhouse,
  });

  /// Exact rate calculation preview aligned with `Deliveryinfo.tsx`.
  DeliveryFeeEstimate calculateFee({
    required double orderTotal,
    required double distanceKm,
  }) {
    if (!deliveryEnabled) {
      return (
        deliverable: false,
        fee: 0,
        summary: 'Local delivery is currently disabled.',
      );
    }
    if (minOrderAmount > 0 && orderTotal < minOrderAmount) {
      return (
        deliverable: false,
        fee: 0,
        summary: 'Minimum order of ₹${minOrderAmount.toStringAsFixed(0)} required.',
      );
    }
    if (maxRadiusKm > 0 && distanceKm > maxRadiusKm) {
      return (
        deliverable: false,
        fee: 0,
        summary: 'Distance exceeds max ${maxRadiusKm.toStringAsFixed(1)} km delivery radius.',
      );
    }
    if (freeDeliveryThreshold > 0 && orderTotal >= freeDeliveryThreshold) {
      return (
        deliverable: true,
        fee: 0,
        summary: 'Free delivery (order ≥ ₹${freeDeliveryThreshold.toStringAsFixed(0)}).',
      );
    }
    if (pricingModel == DeliveryPricingModel.flat) {
      return (
        deliverable: true,
        fee: baseCharge,
        summary: 'Flat delivery fee of ₹${baseCharge.toStringAsFixed(0)}.',
      );
    }

    final extraDist = math.max(0.0, distanceKm - baseDistanceKm);
    final steps = extraDistanceStepKm > 0 ? (extraDist / extraDistanceStepKm).ceil() : 0;
    final totalFee = baseCharge + (steps * extraChargePerStep);
    return (
      deliverable: true,
      fee: totalFee,
      summary: extraDist == 0
          ? 'Within base ${baseDistanceKm.toStringAsFixed(1)} km zone.'
          : 'Base ₹${baseCharge.toStringAsFixed(0)} + $steps extra step(s).',
    );
  }

  StoreDeliveryConfig copyWith({
    bool? pickupEnabled,
    String? pickupSpeed,
    double? pickupMinOrder,
    double? pickupRadiusKm,
    bool? deliveryEnabled,
    DeliveryPricingModel? pricingModel,
    double? baseCharge,
    double? baseDistanceKm,
    double? extraDistanceStepKm,
    double? extraChargePerStep,
    double? freeDeliveryThreshold,
    double? maxRadiusKm,
    double? minOrderAmount,
    String? estimatedSpeed,
    DeliveryFulfillmentMode? deliveryBy,
  }) {
    return StoreDeliveryConfig(
      pickupEnabled: pickupEnabled ?? this.pickupEnabled,
      pickupSpeed: pickupSpeed ?? this.pickupSpeed,
      pickupMinOrder: pickupMinOrder ?? this.pickupMinOrder,
      pickupRadiusKm: pickupRadiusKm ?? this.pickupRadiusKm,
      deliveryEnabled: deliveryEnabled ?? this.deliveryEnabled,
      pricingModel: pricingModel ?? this.pricingModel,
      baseCharge: baseCharge ?? this.baseCharge,
      baseDistanceKm: baseDistanceKm ?? this.baseDistanceKm,
      extraDistanceStepKm: extraDistanceStepKm ?? this.extraDistanceStepKm,
      extraChargePerStep: extraChargePerStep ?? this.extraChargePerStep,
      freeDeliveryThreshold: freeDeliveryThreshold ?? this.freeDeliveryThreshold,
      maxRadiusKm: maxRadiusKm ?? this.maxRadiusKm,
      minOrderAmount: minOrderAmount ?? this.minOrderAmount,
      estimatedSpeed: estimatedSpeed ?? this.estimatedSpeed,
      deliveryBy: deliveryBy ?? this.deliveryBy,
    );
  }
}

/// Return & Refund Policy presets matching `StoreSettingsLayout.tsx` & `StoreProductManagement.tsx`.
enum ReturnPolicyPreset {
  noReturns(
    'no_returns',
    'No returns',
    'For: bakeries, food, flowers, perishables',
    'Once sold, items cannot be returned or exchanged. Please check your order carefully before confirming.',
    false,
    false,
  ),
  exchangeOnly(
    'exchange_only',
    'Exchange only',
    'For: boutiques, footwear, textiles',
    'Items can be exchanged within 3 days if unused and in original packaging. Refunds are not available.',
    true,
    true,
  ),
  sevenDaysReturn(
    '7_days_return',
    'Return within 7 days',
    'For: general retail, electronics, accessories',
    'Items can be returned within 7 days of delivery if unused and in original packaging. Refund will be issued after inspection.',
    true,
    false,
  ),
  damagedOnly(
    'damaged_only',
    'Damaged or wrong items only',
    'For: groceries, kirana, pharmacy',
    'Returns are accepted only if the item is damaged or incorrect. Please report within 24 hours of delivery with a photo.',
    true,
    false,
  );

  final String apiValue;
  final String title;
  final String subtitle;
  final String defaultDetails;
  final bool defaultAllowReturns;
  final bool defaultExchangeOnly;

  const ReturnPolicyPreset(
    this.apiValue,
    this.title,
    this.subtitle,
    this.defaultDetails,
    this.defaultAllowReturns,
    this.defaultExchangeOnly,
  );
}

class StoreReturnPolicy {
  final ReturnPolicyPreset preset;
  final String details;
  final bool allowReturns;
  final bool isExchangeOnly;
  final DateTime updatedAt;

  const StoreReturnPolicy({
    required this.preset,
    required this.details,
    required this.allowReturns,
    required this.isExchangeOnly,
    required this.updatedAt,
  });

  factory StoreReturnPolicy.fromPreset(ReturnPolicyPreset preset) {
    return StoreReturnPolicy(
      preset: preset,
      details: preset.defaultDetails,
      allowReturns: preset.defaultAllowReturns,
      isExchangeOnly: preset.defaultExchangeOnly,
      updatedAt: DateTime.now(),
    );
  }

  StoreReturnPolicy copyWith({
    ReturnPolicyPreset? preset,
    String? details,
    bool? allowReturns,
    bool? isExchangeOnly,
    DateTime? updatedAt,
  }) {
    return StoreReturnPolicy(
      preset: preset ?? this.preset,
      details: details ?? this.details,
      allowReturns: allowReturns ?? this.allowReturns,
      isExchangeOnly: isExchangeOnly ?? this.isExchangeOnly,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class VacationSettings {
  final bool enabled;
  final String message;
  final String? resumeDate;

  const VacationSettings({
    this.enabled = false,
    this.message =
        'We are temporarily taking a break. We will resume taking online orders shortly.',
    this.resumeDate,
  });

  VacationSettings copyWith({
    bool? enabled,
    String? message,
    String? resumeDate,
    bool clearResumeDate = false,
  }) {
    return VacationSettings(
      enabled: enabled ?? this.enabled,
      message: message ?? this.message,
      resumeDate: clearResumeDate ? null : (resumeDate ?? this.resumeDate),
    );
  }
}

class StoreCustomerReview {
  final String id;
  final String userName;
  final int rating;
  final String reviewText;
  final DateTime createdAt;

  const StoreCustomerReview({
    required this.id,
    required this.userName,
    required this.rating,
    required this.reviewText,
    required this.createdAt,
  });
}

class StoreReviewSummary {
  final double averageRating;
  final int reviewCount;
  final Map<int, int> starCounts;

  const StoreReviewSummary({
    required this.averageRating,
    required this.reviewCount,
    required this.starCounts,
  });
}

class StoreAdditionalDetail {
  final String id;
  final String title;
  final String content;

  const StoreAdditionalDetail({
    required this.id,
    required this.title,
    required this.content,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
      };

  factory StoreAdditionalDetail.fromJson(Map<String, dynamic> json) {
    return StoreAdditionalDetail(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
    );
  }
}

class ProductOnlineOverride {
  final double? onlineSellingPrice;
  final String onlineDiscountType; // 'PERCENT' or 'AMOUNT'
  final double? onlineDiscountValue;
  final ReturnPolicyPreset? returnPolicyOverride; // null = inherit store default
  final String? description;
  final List<StoreAdditionalDetail> additionalDetails;
  final bool? visibleOnline;

  const ProductOnlineOverride({
    this.onlineSellingPrice,
    this.onlineDiscountType = 'PERCENT',
    this.onlineDiscountValue,
    this.returnPolicyOverride,
    this.description,
    this.additionalDetails = const [],
    this.visibleOnline,
  });

  /// Effective online price after applying online discount (matches React
  /// `StoreProductManagement.tsx`).
  double effectivePrice(double fallbackStorePrice) {
    final base = (onlineSellingPrice != null && onlineSellingPrice! > 0)
        ? onlineSellingPrice!
        : fallbackStorePrice;
    final val = onlineDiscountValue ?? 0.0;
    if (val <= 0 || base <= 0) return base;
    if (onlineDiscountType.toUpperCase() == 'AMOUNT') {
      final result = base - val;
      return result < 0 ? 0.0 : ((result * 100).roundToDouble() / 100.0);
    }
    final clampedPct = val > 100 ? 100.0 : val;
    final result = base - (base * clampedPct / 100.0);
    return result < 0 ? 0.0 : ((result * 100).roundToDouble() / 100.0);
  }
}

class DigitalStoreProfile {
  final String shopId;
  final String name;
  final String tagline;
  final String description;
  final String address;
  final String contactPhone;
  final String contactEmail;
  final String category;
  final bool gstRegistered;
  final String? gstNumber;
  final String storeUrl;
  final String? logoUrl;
  final String? bannerUrl;
  final String? website;
  final String? instagram;
  final String? facebook;
  final double? latitude;
  final double? longitude;
  final bool needsSetup;
  final bool visibleOnline;
  final int followersCount;
  final List<StoreOperatingHour> operatingHours;
  final StoreDeliveryConfig deliveryConfig;
  final StoreReturnPolicy returnPolicy;
  final VacationSettings vacation;
  final bool deletionRequested;

  const DigitalStoreProfile({
    required this.shopId,
    required this.name,
    required this.tagline,
    required this.description,
    required this.address,
    required this.contactPhone,
    required this.contactEmail,
    required this.category,
    this.gstRegistered = true,
    this.gstNumber,
    required this.storeUrl,
    this.logoUrl,
    this.bannerUrl,
    this.website,
    this.instagram,
    this.facebook,
    this.latitude,
    this.longitude,
    this.needsSetup = false,
    this.visibleOnline = true,
    this.followersCount = 148,
    required this.operatingHours,
    required this.deliveryConfig,
    required this.returnPolicy,
    this.vacation = const VacationSettings(),
    this.deletionRequested = false,
  });

  int get openDaysCount => operatingHours.where((h) => h.isOpen).length;

  String get formattedHoursSummary {
    final openHours = operatingHours.where((h) => h.isOpen).toList();
    if (openHours.isEmpty) return '0/7 days open · Store closed';
    final ranges = openHours.map((h) => h.formattedRange).toSet();
    final dayLabel = openHours.length == 7
        ? 'Daily'
        : '${openHours.first.day.shortLabel}${openHours.length > 1 ? '–${openHours.last.day.shortLabel}' : ''}';
    final timeLabel = ranges.length == 1 ? ranges.first : 'Hours vary by day';
    return '${openHours.length}/7 days open · $dayLabel $timeLabel';
  }

  DigitalStoreProfile copyWith({
    String? name,
    String? tagline,
    String? description,
    String? address,
    String? contactPhone,
    String? contactEmail,
    String? category,
    bool? gstRegistered,
    String? gstNumber,
    bool clearGstNumber = false,
    String? storeUrl,
    String? logoUrl,
    String? bannerUrl,
    String? website,
    String? instagram,
    String? facebook,
    double? latitude,
    double? longitude,
    bool? needsSetup,
    bool? visibleOnline,
    int? followersCount,
    List<StoreOperatingHour>? operatingHours,
    StoreDeliveryConfig? deliveryConfig,
    StoreReturnPolicy? returnPolicy,
    VacationSettings? vacation,
    bool? deletionRequested,
  }) {
    return DigitalStoreProfile(
      shopId: shopId,
      name: name ?? this.name,
      tagline: tagline ?? this.tagline,
      description: description ?? this.description,
      address: address ?? this.address,
      contactPhone: contactPhone ?? this.contactPhone,
      contactEmail: contactEmail ?? this.contactEmail,
      category: category ?? this.category,
      gstRegistered: gstRegistered ?? this.gstRegistered,
      gstNumber: clearGstNumber ? null : (gstNumber ?? this.gstNumber),
      storeUrl: storeUrl ?? this.storeUrl,
      logoUrl: logoUrl ?? this.logoUrl,
      bannerUrl: bannerUrl ?? this.bannerUrl,
      website: website ?? this.website,
      instagram: instagram ?? this.instagram,
      facebook: facebook ?? this.facebook,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      needsSetup: needsSetup ?? this.needsSetup,
      visibleOnline: visibleOnline ?? this.visibleOnline,
      followersCount: followersCount ?? this.followersCount,
      operatingHours: operatingHours ?? this.operatingHours,
      deliveryConfig: deliveryConfig ?? this.deliveryConfig,
      returnPolicy: returnPolicy ?? this.returnPolicy,
      vacation: vacation ?? this.vacation,
      deletionRequested: deletionRequested ?? this.deletionRequested,
    );
  }
}
