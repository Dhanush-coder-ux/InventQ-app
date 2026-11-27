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
    final resolvedCategory = categories.isNotEmpty
        ? categories.first
        : _clean(json['category']);

    final fullAddress = addressMap['full_address']?.toString();
    final cityFromJson = json['city']?.toString() ??
        addressMap['city']?.toString() ??
        addressMap['landmark']?.toString() ??
        fullAddress;

    return ShopModel(
      id: (json['id'] ?? json['_id'] ?? json['shop_id'] ?? '').toString(),
      name: json['name']?.toString() ?? 'My Shop',
      tagline: _clean(json['tagline']) ?? _clean(additionalInfos['tagline']),
      description: _clean(json['description']) ??
          _clean(additionalInfos['description']),
      logoUrl: _clean(json['logo_url']) ?? _clean(additionalInfos['logo_url']),
      bannerUrl:
          _clean(json['banner_url']) ?? _clean(additionalInfos['banner_url']),
      category: resolvedCategory,
      categories: categories.isNotEmpty
          ? categories
          : [?resolvedCategory],
      addressLine: _clean(fullAddress),
      city: _clean(cityFromJson),
      state: _clean(json['state']) ?? _clean(addressMap['state']),
      zipCode: _clean(addressMap['zip_code']) ?? _clean(json['zip_code']),
      landmark: _clean(addressMap['landmark']),
      latitude: _toDouble(addressMap['latitude']),
      longitude: _toDouble(addressMap['longitude']),
      mobileNumbers: _stringList(additionalInfos['mobile_numbers']),
      emails: _stringList(additionalInfos['emails']),
      website: _clean(additionalInfos['website']),
      gstin: _clean(gstInfos['number']) ??
          _clean(json['gstin']) ??
          _clean(json['gst_number']),
      businessType: _clean(businessInfos['type']) ?? 'SOLO_PROPRIETOR',
      visibleOnline: json['visible_online'] as bool? ?? true,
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

  /// Matches `Hyperlocal-ShopEmp-Service` `CreateShopSchema` + `ShopBusinessInfoTypDict`
  /// + `ShopAddressTypDict` verbatim.
  Map<String, dynamic> toCreatePayload({String? userId}) {
    final resolvedCategories = categories
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    if (resolvedCategories.isEmpty && (category ?? '').trim().isNotEmpty) {
      resolvedCategories.add(category!.trim());
    }
    if (resolvedCategories.isEmpty) {
      resolvedCategories.add('General Retail');
    }

    final cleanCity = (city ?? '').trim();
    final cleanState = (state ?? '').trim();
    final cleanLandmark = (landmark ?? '').trim();
    final composedAddress = (addressLine ?? '').trim().isNotEmpty
        ? addressLine!.trim()
        : [cleanCity, cleanState].where((p) => p.isNotEmpty).join(', ');
    final cleanGstin = (gstin ?? '').trim().toUpperCase();
    final hasGstin = cleanGstin.isNotEmpty;
    final cleanDescription = (description ?? '').trim();
    final cleanTagline = (tagline ?? '').trim();
    final cleanWebsite = (website ?? '').trim();

    return {
      'name': name.trim(),
      if (cleanDescription.isNotEmpty) 'description': cleanDescription,
      'categories': resolvedCategories,
      if (userId != null && userId.isNotEmpty) 'user_id': userId,
      'visible_online': visibleOnline,
      'is_ordering_enabled': true,
      'business_infos': {
        'type': businessType,
        'currency': 'INR',
        'gst_infos': {
          'registered': hasGstin,
          if (hasGstin) 'number': cleanGstin,
        },
      },
      'address': {
        'full_address': composedAddress,
        'zip_code': (zipCode ?? '').trim(),
        if (cleanCity.isNotEmpty) 'city': cleanCity,
        if (cleanState.isNotEmpty) 'state': cleanState,
        'landmark': cleanLandmark.isNotEmpty ? cleanLandmark : cleanCity,
        'latitude': latitude ?? 0.0,
        'longitude': longitude ?? 0.0,
      },
      if (cleanTagline.isNotEmpty ||
          cleanDescription.isNotEmpty ||
          mobileNumbers.isNotEmpty ||
          emails.isNotEmpty ||
          cleanWebsite.isNotEmpty)
        'additional_infos': {
          if (cleanTagline.isNotEmpty) 'tagline': cleanTagline,
          if (cleanDescription.isNotEmpty) 'description': cleanDescription,
          if (mobileNumbers.isNotEmpty) 'mobile_numbers': mobileNumbers,
          if (emails.isNotEmpty) 'emails': emails,
          if (cleanWebsite.isNotEmpty) 'website': cleanWebsite,
        },
    };
  }

  static String? _clean(dynamic val) {
    if (val == null) return null;
    final s = val.toString().trim();
    return (s.isEmpty || s == 'null' || s == 'undefined') ? null : s;
  }
}
