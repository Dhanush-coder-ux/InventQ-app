class ShopModel {
  final String id;
  final String name;
  final String? logoUrl;
  final String? bannerUrl;
  final String? category;
  final String? addressLine;
  final String? city;
  final String? state;
  final String? zipCode;
  final String? gstin;
  final String businessType;
  final bool visibleOnline;

  const ShopModel({
    required this.id,
    required this.name,
    this.logoUrl,
    this.bannerUrl,
    this.category,
    this.addressLine,
    this.city,
    this.state,
    this.zipCode,
    this.gstin,
    this.businessType = 'SOLO_PROPRIETOR',
    this.visibleOnline = true,
  });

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

    final categories = json['categories'];
    final resolvedCategory = (categories is List && categories.isNotEmpty)
        ? categories.first.toString()
        : (json['category']?.toString() ?? 'General Retail');

    final fullAddress = addressMap['full_address']?.toString();
    final cityFromJson = json['city']?.toString() ??
        addressMap['city']?.toString() ??
        addressMap['landmark']?.toString() ??
        fullAddress;

    return ShopModel(
      id: (json['id'] ?? json['_id'] ?? json['shop_id'] ?? '').toString(),
      name: json['name']?.toString() ?? 'My Shop',
      logoUrl: _clean(json['logo_url']) ?? _clean(additionalInfos['logo_url']),
      bannerUrl:
          _clean(json['banner_url']) ?? _clean(additionalInfos['banner_url']),
      category: resolvedCategory,
      addressLine: _clean(fullAddress),
      city: _clean(cityFromJson) ?? 'Bengaluru',
      state: _clean(json['state']) ?? _clean(addressMap['state']) ?? 'Karnataka',
      zipCode: _clean(addressMap['zip_code']) ?? _clean(json['zip_code']),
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
    'logo_url': logoUrl,
    'banner_url': bannerUrl,
    'category': category,
    'address_line': addressLine,
    'city': city,
    'state': state,
    'zip_code': zipCode,
    'gstin': gstin,
    'business_type': businessType,
    'visible_online': visibleOnline,
  };

  /// Matches `Hyperlocal-ShopEmp-Service` `CreateShopSchema` + `ShopBusinessInfoTypDict`
  /// + `ShopAddressTypDict` verbatim.
  Map<String, dynamic> toCreatePayload({String? userId}) {
    final cleanCategory = (category ?? '').trim().isNotEmpty
        ? category!.trim()
        : 'General Retail';
    final cleanCity = (city ?? '').trim();
    final cleanState = (state ?? '').trim();
    final composedAddress = (addressLine ?? '').trim().isNotEmpty
        ? addressLine!.trim()
        : [cleanCity, cleanState].where((p) => p.isNotEmpty).join(', ');
    final cleanGstin = (gstin ?? '').trim().toUpperCase();
    final hasGstin = cleanGstin.isNotEmpty;

    return {
      'name': name.trim(),
      'categories': [cleanCategory],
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
        'full_address': composedAddress.isNotEmpty ? composedAddress : 'India',
        'zip_code': (zipCode ?? '').trim().isNotEmpty ? zipCode!.trim() : '560001',
        'landmark': cleanCity.isNotEmpty ? cleanCity : 'Main Market',
        'latitude': 0.0,
        'longitude': 0.0,
      },
    };
  }

  static String? _clean(dynamic val) {
    if (val == null) return null;
    final s = val.toString().trim();
    return (s.isEmpty || s == 'null' || s == 'undefined') ? null : s;
  }
}
