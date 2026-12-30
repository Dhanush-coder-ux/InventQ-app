class ShopModel {
  final String id;
  final String name;
  final String? tagline;
  final String? description;
  final String? logoUrl;
  final String? bannerUrl;
  final String? category;
  final List<String> categories;
  final String? addressLine;
  final String? city;
  final String? state;
  final String? zipCode;
  final String? landmark;
  final double? latitude;
  final double? longitude;
  final List<String> mobileNumbers;
  final List<String> emails;
  final String? website;
  final String? gstin;
  final String businessType;
  final bool visibleOnline;

  const ShopModel({
    required this.id,
    required this.name,
    this.tagline,
    this.description,
    this.logoUrl,
    this.bannerUrl,
    this.category,
    this.categories = const [],
    this.addressLine,
    this.city,
    this.state,
    this.zipCode,
    this.landmark,
    this.latitude,
    this.longitude,
    this.mobileNumbers = const [],
    this.emails = const [],
    this.website,
    this.gstin,
    this.businessType = 'SOLO_PROPRIETOR',
    this.visibleOnline = true,
  });

  ShopModel copyWith({
    String? id,
    String? name,
    String? tagline,
    String? description,
    String? logoUrl,
    String? bannerUrl,
    String? category,
    List<String>? categories,
    String? addressLine,
    String? city,
    String? state,
    String? zipCode,
    String? landmark,
    double? latitude,
    double? longitude,
    List<String>? mobileNumbers,
    List<String>? emails,
    String? website,
    String? gstin,
    bool clearGstin = false,
    String? businessType,
    bool? visibleOnline,
  }) {
    return ShopModel(
      id: id ?? this.id,
      name: name ?? this.name,
      tagline: tagline ?? this.tagline,
      description: description ?? this.description,
      logoUrl: logoUrl ?? this.logoUrl,
      bannerUrl: bannerUrl ?? this.bannerUrl,
      category: category ?? this.category,
      categories: categories ?? this.categories,
      addressLine: addressLine ?? this.addressLine,
      city: city ?? this.city,
      state: state ?? this.state,
      zipCode: zipCode ?? this.zipCode,
      landmark: landmark ?? this.landmark,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      mobileNumbers: mobileNumbers ?? this.mobileNumbers,
      emails: emails ?? this.emails,
      website: website ?? this.website,
      gstin: clearGstin ? null : (gstin ?? this.gstin),
      businessType: businessType ?? this.businessType,
      visibleOnline: visibleOnline ?? this.visibleOnline,
    );
  }

  static double? _toDouble(dynamic val) {
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString().trim());
  }

  static List<String> _stringList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) => e?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty && s != 'null' && s != 'undefined')
        .toList();
  }

  factory ShopModel.fromJson(Map<String, dynamic> json) {
    final addressMap = json['address'] is Map
        ? Map<String, dynamic>.from(json['address'] as Map)
        : const <String, dynamic>{};
    final businessInfos = json['business_infos'] is Map
        ? Map<String, dynamic>.from(json['business_infos'] as Map)
        : const <String, dynamic>{};
    final gstInfos = businessInfos['gst_infos'] is Map
        ? Map<String, dynamic>.from(businessInfos['gst_infos'] as Map)
        : const <String, dynamic>{};
    final additionalInfos = json['additional_infos'] is Map
        ? Map<String, dynamic>.from(json['additional_infos'] as Map)
        : const <String, dynamic>{};

    final categories = _stringList(json['categories']);
    final resolvedCategory =
        _clean(json['category']) ??
        (categories.isNotEmpty ? categories.first : null);

    final addressValue = json['address'];
    final flatAddress = addressValue is String ? _clean(addressValue) : null;
    final fullAddress = flatAddress ?? _clean(addressMap['full_address']);
    final flatPhone = _clean(json['phone']);
    final mobileNumbers = _stringList(additionalInfos['mobile_numbers']);
    final resolvedMobileNumbers = mobileNumbers.isNotEmpty
        ? mobileNumbers
        : (flatPhone != null ? [flatPhone] : const <String>[]);
    final bizSettings = json['business_settings'] is Map
        ? Map<String, dynamic>.from(json['business_settings'] as Map)
        : const <String, dynamic>{};
    final bizGst = bizSettings['gst'] is Map
        ? Map<String, dynamic>.from(bizSettings['gst'] as Map)
        : const <String, dynamic>{};
    final digitalStore = json['digital_store'] is Map
        ? Map<String, dynamic>.from(json['digital_store'] as Map)
        : const <String, dynamic>{};
    final gstNumber =
        _clean(json['gst_number']) ??
        _clean(bizGst['gst_number']) ??
        _clean(digitalStore['gst_number']);
    final isGstRegistered =
        (json['is_gst_registered'] as bool?) ??
        (bizGst['is_registered'] as bool?) ??
        (digitalStore['is_gst_registered'] as bool?) ??
        (gstInfos['registered'] as bool?) ??
        false;
    final resolvedGstin =
        (isGstRegistered ||
                gstNumber != null ||
                json['gst_number'] != null)
        ? gstNumber
        : (_clean(gstInfos['number']) ?? _clean(json['gstin']));
    final city =
        _clean(json['city']) ??
        (addressValue is String
            ? flatAddress
            : _clean(addressMap['city']) ?? _clean(addressMap['landmark']));

    return ShopModel(
      id: (json['id'] ?? json['_id'] ?? json['shop_id'] ?? '').toString(),
      name: json['name']?.toString() ?? 'My Shop',
      tagline: _clean(json['tagline']) ?? _clean(additionalInfos['tagline']),
      description:
          _clean(json['description']) ?? _clean(additionalInfos['description']),
      logoUrl:
          _clean(json['profile_image_path']) ??
          _clean(json['logo_url']) ??
          _clean(additionalInfos['logo_url']),
      bannerUrl:
          _clean(json['banner_image_path']) ??
          _clean(json['banner_url']) ??
          _clean(additionalInfos['banner_url']),
      category: resolvedCategory,
      categories: categories.isNotEmpty ? categories : [?resolvedCategory],
      addressLine: fullAddress,
      city: city,
      state: _clean(json['state']) ?? _clean(addressMap['state']),
      zipCode: _clean(json['zip_code']) ?? _clean(addressMap['zip_code']),
      landmark: _clean(json['landmark']) ?? _clean(addressMap['landmark']),
      latitude:
          _toDouble(json['latitude']) ?? _toDouble(addressMap['latitude']),
      longitude:
          _toDouble(json['longitude']) ?? _toDouble(addressMap['longitude']),
      mobileNumbers: resolvedMobileNumbers,
      emails: _stringList(json['emails']).isNotEmpty
          ? _stringList(json['emails'])
          : _stringList(additionalInfos['emails']),
      website: _clean(json['website']) ?? _clean(additionalInfos['website']),
      gstin: resolvedGstin,
      businessType:
          _clean(json['business_type']) ??
          _clean(businessInfos['type']) ??
          'SOLO_PROPRIETOR',
      visibleOnline:
          json['visible_online'] as bool? ??
          json['has_digital_store'] as bool? ??
          true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (tagline != null) 'tagline': tagline,
    if (description != null) 'description': description,
    'logo_url': logoUrl,
    'banner_url': bannerUrl,
    'category': category,
    if (categories.isNotEmpty) 'categories': categories,
    'address_line': addressLine,
    'city': city,
    'state': state,
    'zip_code': zipCode,
    if (landmark != null) 'landmark': landmark,
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
    if (mobileNumbers.isNotEmpty) 'mobile_numbers': mobileNumbers,
    if (emails.isNotEmpty) 'emails': emails,
    if (website != null) 'website': website,
    'gstin': gstin,
    'business_type': businessType,
    'visible_online': visibleOnline,
  };

  /// Builds `ShopCreateRequest` for `POST /shops`
  /// (`inventq-shop-service/app/schemas/entities.py`).
  Map<String, dynamic> toCreatePayload({String? userId}) {
    final resolvedCategories = categories
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    if (resolvedCategories.isEmpty && (category ?? '').trim().isNotEmpty) {
      resolvedCategories.add(category!.trim());
    }
    if (resolvedCategories.isEmpty) {
      resolvedCategories.add('general');
    }

    final cleanCity = (city ?? '').trim();
    final cleanState = (state ?? '').trim();
    final cleanAddress = (addressLine ?? '').trim();
    final composedAddress = cleanAddress.isNotEmpty
        ? cleanAddress
        : [cleanCity, cleanState].where((p) => p.isNotEmpty).join(', ');
    final cleanGstin = (gstin ?? '').trim().toUpperCase();
    final hasGstin = cleanGstin.isNotEmpty;
    final cleanPhone = mobileNumbers.isNotEmpty
        ? mobileNumbers.first.trim()
        : '';
    final fallbackCity = cleanCity.isNotEmpty
        ? cleanCity
        : (cleanAddress.isNotEmpty ? cleanAddress : 'Unknown');

    return {
      'name': name.trim(),
      'user_id': userId ?? '',
      'city': fallbackCity,
      'category': resolvedCategories.first,
      'categories': resolvedCategories,
      if (composedAddress.isNotEmpty) 'address': composedAddress,
      if (cleanState.isNotEmpty) 'state': cleanState,
      if ((zipCode ?? '').trim().isNotEmpty) 'zip_code': zipCode!.trim(),
      if ((landmark ?? '').trim().isNotEmpty) 'landmark': landmark!.trim(),
      if ((description ?? '').trim().isNotEmpty)
        'description': description!.trim(),
      if (latitude != null && longitude != null) ...{
        'latitude': latitude,
        'longitude': longitude,
      },
      if (cleanPhone.isNotEmpty) 'phone': cleanPhone,
      'is_active': true,
      'is_gst_registered': hasGstin,
      if (hasGstin) 'gst_number': cleanGstin,
      'has_verified_badge': false,
      'has_digital_store': false,
    };
  }

  static String? _clean(dynamic val) {
    if (val == null) return null;
    final s = val.toString().trim();
    return (s.isEmpty || s == 'null' || s == 'undefined') ? null : s;
  }
}
