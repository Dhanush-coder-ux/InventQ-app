import 'package:flutter/material.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../models/digital_store_model.dart';

abstract class IDigitalStoreRepository {
  Future<DigitalStoreProfile> getStoreProfile();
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
  });
  Future<String?> uploadStoreImage({
    required String filePath,
    required String imageType, // 'logo' | 'banner'
  });
  Future<DigitalStoreProfile> setStoreVisibility(bool visible);
  Future<DigitalStoreProfile> updateOperatingHours(List<StoreOperatingHour> hours);
  Future<DigitalStoreProfile> applyHoursPreset({required bool weekdaysOnly});
  Future<DigitalStoreProfile> updateDeliveryConfig(StoreDeliveryConfig config);
  Future<DigitalStoreProfile> updateReturnPolicy(StoreReturnPolicy policy);
  Future<DigitalStoreProfile> updateVacationSettings(VacationSettings settings);
  Future<DigitalStoreProfile> requestStoreDeletion(String confirmationText);

  Future<List<StoreAnnouncement>> getAnnouncements({
    StoreAnnouncementStatus? status,
    String query = '',
  });
  Future<StoreAnnouncement> createAnnouncement({
    String? title,
    required String message,
    String? imageUrl,
    required StoreAnnouncementType type,
    StoreAnnouncementStatus status = StoreAnnouncementStatus.published,
    bool isPinned = false,
    DateTime? scheduleAt,
    DateTime? expireAt,
  });
  Future<StoreAnnouncement> updateAnnouncement(StoreAnnouncement announcement);
  Future<void> deleteAnnouncement(String id);
  Future<StoreAnnouncement> togglePinAnnouncement(String id);

  Future<void> toggleProductOnlineVisibility(String productId);
  Future<void> updateProductOnlineSelection({
    required String productId,
    bool? isOnline,
    List<String>? onlineBatches,
    List<Map<String, dynamic>>? variants,
  });
  Future<({int updated, int skippedNoImage})> bulkToggleProductVisibility(
    List<String> productIds,
    bool visible,
  );
  ProductOnlineOverride getProductOverride(String productId);
  Future<void> updateProductOverride(String productId, ProductOnlineOverride override);

  Future<List<StoreCustomerReview>> getReviews({String query = '', int? exactStars});
  Future<StoreReviewSummary> getReviewSummary();
}

class MockDigitalStoreRepository implements IDigitalStoreRepository {
  final IProductRepository _productRepository;
  late DigitalStoreProfile _profile;
  final List<StoreAnnouncement> _announcements = [];
  final List<StoreCustomerReview> _reviews = [];
  final Map<String, ProductOnlineOverride> _productOverrides = {};
  int _nextAnnId = 5;

  MockDigitalStoreRepository(this._productRepository) {
    _seedInitialData();
  }

  void _seedInitialData() {
    _profile = DigitalStoreProfile(
      shopId: 'shop_001',
      name: 'Sharma Retail & Electronics',
      tagline: 'Trusted electronics, groceries & daily essentials since 2016',
      description:
          'Fast neighborhood pickup & same-day home delivery across Indiranagar and nearby hubs.',
      address: '42 100 Feet Road, Indiranagar, Bengaluru 560038',
      contactPhone: '+91 98450 11220',
      contactEmail: 'retailer@inventq.io',
      category: 'Electronics & General Retail',
      gstRegistered: true,
      gstNumber: '29ABCDE1234F1Z5',
      storeUrl: 'https://inventq.store/sharma-retail',
      visibleOnline: true,
      followersCount: 148,
      operatingHours: [
        for (final day in WeekDay.values)
          StoreOperatingHour(
            day: day,
            isOpen: day != WeekDay.sunday,
            openTime: const TimeOfDay(hour: 9, minute: 0),
            closeTime: const TimeOfDay(hour: 21, minute: 0),
          ),
      ],
      deliveryConfig: const StoreDeliveryConfig(
        pickupEnabled: true,
        pickupSpeed: 'Ready in 30 mins',
        pickupMinOrder: 0,
        deliveryEnabled: true,
        pricingModel: DeliveryPricingModel.distanceTiered,
        baseCharge: 30,
        baseDistanceKm: 3,
        extraDistanceStepKm: 1,
        extraChargePerStep: 10,
        freeDeliveryThreshold: 500,
        maxRadiusKm: 10,
        minOrderAmount: 100,
        estimatedSpeed: 'Within 2 hours',
        deliveryBy: DeliveryFulfillmentMode.inhouse,
      ),
      returnPolicy: StoreReturnPolicy.fromPreset(ReturnPolicyPreset.sevenDaysReturn),
      vacation: const VacationSettings(enabled: false),
    );

    final now = DateTime.now();
    _announcements.addAll([
      StoreAnnouncement(
        id: 'ann_1',
        title: 'Weekend Festive Offer',
        message: 'Flat 10% instant savings on electronics accessories above ₹1,500 this weekend!',
        type: StoreAnnouncementType.offer,
        status: StoreAnnouncementStatus.published,
        isPinned: true,
        createdAt: now.subtract(const Duration(hours: 6)),
        updatedAt: now.subtract(const Duration(hours: 6)),
      ),
      StoreAnnouncement(
        id: 'ann_2',
        title: 'Free Local Delivery',
        message: 'Enjoy free home delivery on all online orders above ₹500 within 10 km.',
        type: StoreAnnouncementType.general,
        status: StoreAnnouncementStatus.published,
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      StoreAnnouncement(
        id: 'ann_3',
        title: 'Sunday Inventory Audit',
        message: 'Store counter opens at 11:00 AM this Sunday due to monthly stock audit.',
        type: StoreAnnouncementType.maintenance,
        status: StoreAnnouncementStatus.scheduled,
        scheduleAt: now.add(const Duration(days: 3)),
        createdAt: now.subtract(const Duration(days: 3)),
        updatedAt: now.subtract(const Duration(days: 3)),
      ),
      StoreAnnouncement(
        id: 'ann_4',
        title: 'Flash Stock Notice',
        message: 'Limited units left on fast-charging Type-C power banks — order before 6 PM.',
        type: StoreAnnouncementType.urgent,
        status: StoreAnnouncementStatus.draft,
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now.subtract(const Duration(days: 5)),
      ),
    ]);

    _reviews.addAll([
      StoreCustomerReview(
        id: 'rev_1',
        userName: 'Priya Sharma',
        rating: 5,
        reviewText: 'Excellent quality products and very fast local delivery! Everything neatly packed.',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      StoreCustomerReview(
        id: 'rev_2',
        userName: 'Rajesh Kumar',
        rating: 5,
        reviewText: 'Best store in the neighborhood. Reliable stock and super quick pickup.',
        createdAt: now.subtract(const Duration(days: 5)),
      ),
      StoreCustomerReview(
        id: 'rev_3',
        userName: 'Ananya Sundaram',
        rating: 5,
        reviewText: 'Clean packaging and helpful staff whenever calling about online orders.',
        createdAt: now.subtract(const Duration(days: 8)),
      ),
      StoreCustomerReview(
        id: 'rev_4',
        userName: 'Karthik Raja',
        rating: 4,
        reviewText: 'Good collection of electronics & daily needs. Pickup took less than 5 mins.',
        createdAt: now.subtract(const Duration(days: 12)),
      ),
      StoreCustomerReview(
        id: 'rev_5',
        userName: 'Sneha Patel',
        rating: 5,
        reviewText: 'Reasonable pricing and transparent GST invoices on every digital order.',
        createdAt: now.subtract(const Duration(days: 16)),
      ),
      StoreCustomerReview(
        id: 'rev_6',
        userName: 'Venkatesh S',
        rating: 4,
        reviewText: 'Smooth experience reordering essentials via the store link.',
        createdAt: now.subtract(const Duration(days: 21)),
      ),
    ]);
  }

  @override
  Future<DigitalStoreProfile> getStoreProfile() async => _profile;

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
    _profile = _profile.copyWith(
      name: name.trim(),
      tagline: tagline.trim(),
      description: description.trim(),
      address: address.trim(),
      contactPhone: contactPhone.trim(),
      contactEmail: contactEmail.trim(),
      gstRegistered: gstRegistered,
      gstNumber: gstRegistered ? gstNumber?.trim().toUpperCase() : null,
      clearGstNumber: !gstRegistered,
      category: category?.trim().isNotEmpty == true ? category!.trim() : null,
      website: website,
      instagram: instagram,
      facebook: facebook,
      latitude: latitude,
      longitude: longitude,
      logoUrl: logoUrl,
      bannerUrl: bannerUrl,
      needsSetup: false,
    );
    return _profile;
  }

  @override
  Future<String?> uploadStoreImage({
    required String filePath,
    required String imageType,
  }) async {
    return filePath;
  }

  @override
  Future<DigitalStoreProfile> setStoreVisibility(bool visible) async {
    _profile = _profile.copyWith(visibleOnline: visible);
    return _profile;
  }

  @override
  Future<DigitalStoreProfile> updateOperatingHours(List<StoreOperatingHour> hours) async {
    if (hours.length != 7) {
      throw ArgumentError('Operating hours must include all 7 days.');
    }
    _profile = _profile.copyWith(operatingHours: List<StoreOperatingHour>.from(hours));
    return _profile;
  }

  @override
  Future<DigitalStoreProfile> applyHoursPreset({required bool weekdaysOnly}) async {
    final next = _profile.operatingHours.map((h) {
      final isWeekday = h.day != WeekDay.saturday && h.day != WeekDay.sunday;
      final open = weekdaysOnly ? isWeekday : true;
      return h.copyWith(
        isOpen: open,
        openTime: const TimeOfDay(hour: 9, minute: 0),
        closeTime: const TimeOfDay(hour: 21, minute: 0),
      );
    }).toList();
    _profile = _profile.copyWith(operatingHours: next);
    return _profile;
  }

  @override
  Future<DigitalStoreProfile> updateDeliveryConfig(StoreDeliveryConfig config) async {
    if (config.deliveryEnabled && config.maxRadiusKm <= 0) {
      throw ArgumentError('Delivery radius must be greater than 0 km when delivery is active.');
    }
    if (config.baseCharge < 0 || config.extraChargePerStep < 0 || config.freeDeliveryThreshold < 0) {
      throw ArgumentError('Delivery charges cannot be negative.');
    }
    _profile = _profile.copyWith(deliveryConfig: config);
    return _profile;
  }

  @override
  Future<DigitalStoreProfile> updateReturnPolicy(StoreReturnPolicy policy) async {
    _profile = _profile.copyWith(
      returnPolicy: policy.copyWith(updatedAt: DateTime.now()),
    );
    return _profile;
  }

  @override
  Future<DigitalStoreProfile> updateVacationSettings(VacationSettings settings) async {
    _profile = _profile.copyWith(vacation: settings);
    return _profile;
  }

  @override
  Future<DigitalStoreProfile> requestStoreDeletion(String confirmationText) async {
    if (confirmationText.trim() != 'DELETE') {
      throw ArgumentError('Please type DELETE in uppercase to confirm store deletion request.');
    }
    _profile = _profile.copyWith(deletionRequested: true, visibleOnline: false);
    return _profile;
  }

  @override
  Future<List<StoreAnnouncement>> getAnnouncements({
    StoreAnnouncementStatus? status,
    String query = '',
  }) async {
    final q = query.trim().toLowerCase();
    final filtered = _announcements.where((item) {
      if (status != null && item.status != status) return false;
      if (q.isNotEmpty) {
        final haystack = '${item.title ?? ''} ${item.message} ${item.type.label}'.toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return filtered;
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
    final now = DateTime.now();
    final created = StoreAnnouncement(
      id: 'ann_$_nextAnnId',
      title: (title?.trim().isNotEmpty ?? false) ? title!.trim() : null,
      message: message.trim(),
      imageUrl: (imageUrl?.trim().isNotEmpty ?? false) ? imageUrl!.trim() : null,
      type: type,
      status: status,
      isPinned: isPinned,
      scheduleAt: scheduleAt,
      expireAt: expireAt,
      createdAt: now,
      updatedAt: now,
    );
    _nextAnnId++;
    _announcements.insert(0, created);
    return created;
  }

  @override
  Future<StoreAnnouncement> updateAnnouncement(StoreAnnouncement announcement) async {
    _validateAnnouncementMessage(announcement.message);
    final idx = _announcements.indexWhere((a) => a.id == announcement.id);
    if (idx == -1) throw StateError('Announcement not found.');
    final updated = announcement.copyWith(
      message: announcement.message.trim(),
      title: (announcement.title?.trim().isNotEmpty ?? false) ? announcement.title!.trim() : null,
      clearTitle: announcement.title?.trim().isEmpty ?? true,
      updatedAt: DateTime.now(),
    );
    _announcements[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteAnnouncement(String id) async {
    _announcements.removeWhere((a) => a.id == id);
  }

  @override
  Future<StoreAnnouncement> togglePinAnnouncement(String id) async {
    final idx = _announcements.indexWhere((a) => a.id == id);
    if (idx == -1) throw StateError('Announcement not found.');
    final updated = _announcements[idx].copyWith(
      isPinned: !_announcements[idx].isPinned,
      updatedAt: DateTime.now(),
    );
    _announcements[idx] = updated;
    return updated;
  }

  @override
  Future<void> toggleProductOnlineVisibility(String productId) async {
    final product = await _productRepository.getProductById(productId);
    if (product == null) throw StateError('Product not found.');
    await _productRepository.updateProduct(
      product.copyWith(visibleOnline: !product.visibleOnline, updatedAt: DateTime.now()),
    );
  }

  @override
  Future<void> updateProductOnlineSelection({
    required String productId,
    bool? isOnline,
    List<String>? onlineBatches,
    List<Map<String, dynamic>>? variants,
  }) async {
    final product = await _productRepository.getProductById(productId);
    if (product == null) throw StateError('Product not found.');
    final nextVisible = isOnline ??
        (variants != null
            ? variants.any((v) => v['is_online'] == true)
            : (onlineBatches != null ? onlineBatches.isNotEmpty : product.visibleOnline));
    final nextVariants = variants == null
        ? product.variants
        : product.variants.map((v) {
            final match = variants.cast<Map<String, dynamic>?>().firstWhere(
                  (mv) => mv?['id']?.toString() == v.id,
                  orElse: () => null,
                );
            if (match == null) return v;
            return v.copyWith(
              visibleOnline: match['is_online'] as bool? ?? v.visibleOnline,
              onlineBatches: (match['online_batches'] as List?)
                      ?.map((e) => e.toString())
                      .toList() ??
                  v.onlineBatches,
            );
          }).toList();
    await _productRepository.updateProduct(
      product.copyWith(
        visibleOnline: nextVisible,
        onlineBatches: onlineBatches ?? product.onlineBatches,
        variants: nextVariants,
        updatedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<({int updated, int skippedNoImage})> bulkToggleProductVisibility(
    List<String> productIds,
    bool visible,
  ) async {
    var updated = 0;
    var skipped = 0;
    for (final pid in productIds) {
      final product = await _productRepository.getProductById(pid);
      if (product == null) continue;
      if (visible && product.imageUrls.isEmpty) {
        skipped++;
        continue;
      }
      await _productRepository.updateProduct(
        product.copyWith(visibleOnline: visible, updatedAt: DateTime.now()),
      );
      updated++;
    }
    return (updated: updated, skippedNoImage: skipped);
  }

  @override
  ProductOnlineOverride getProductOverride(String productId) {
    return _productOverrides[productId] ?? const ProductOnlineOverride();
  }

  @override
  Future<void> updateProductOverride(String productId, ProductOnlineOverride override) {
    _productOverrides[productId] = override;
    return Future<void>.value();
  }

  @override
  Future<List<StoreCustomerReview>> getReviews({String query = '', int? exactStars}) async {
    final q = query.trim().toLowerCase();
    return _reviews.where((r) {
      if (exactStars != null && r.rating != exactStars) return false;
      if (q.isNotEmpty) {
        final match = r.userName.toLowerCase().contains(q) || r.reviewText.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<StoreReviewSummary> getReviewSummary() async {
    if (_reviews.isEmpty) {
      return const StoreReviewSummary(averageRating: 0, reviewCount: 0, starCounts: {});
    }
    final counts = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    var total = 0;
    for (final rev in _reviews) {
      total += rev.rating;
      counts[rev.rating] = (counts[rev.rating] ?? 0) + 1;
    }
    return StoreReviewSummary(
      averageRating: double.parse((total / _reviews.length).toStringAsFixed(1)),
      reviewCount: _reviews.length,
      starCounts: counts,
    );
  }
}
