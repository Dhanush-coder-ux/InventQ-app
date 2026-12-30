import 'dart:convert';
import '../models/settings_model.dart';

/// Translates `inventq-shop-service` (shop profile, GST, media, followers) and
/// `inventq-utility-service` (ID prefixes, catalog categories/units, custom
/// fields, activity logs) JSON payloads to/from Flutter settings models.
class SettingsDtoMapper {
  SettingsDtoMapper._();

  static const List<({String moduleId, String label, String defaultPrefix})>
      defaultModules = [
    (moduleId: 'product', label: 'Product', defaultPrefix: 'PROD'),
    (moduleId: 'inventory', label: 'Inventory Adjustment', defaultPrefix: 'INV'),
    (moduleId: 'stock_movement', label: 'Stock Movement', defaultPrefix: 'STK'),
    (moduleId: 'purchase', label: 'Purchase', defaultPrefix: 'PUR'),
    (moduleId: 'customer', label: 'Customer', defaultPrefix: 'CUST'),
    (moduleId: 'supplier', label: 'Supplier', defaultPrefix: 'SUP'),
    (moduleId: 'employee', label: 'Employee', defaultPrefix: 'EMP'),
    (moduleId: 'order', label: 'Order', defaultPrefix: 'ORD'),
    (moduleId: 'shop', label: 'Shop', defaultPrefix: 'SHOP'),
  ];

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

  static int? _toIntOrNull(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) {
      final clean = v.trim().toLowerCase();
      if (clean == 'unlimited' || clean == 'infinity' || clean == 'inf') {
        return -1;
      }
      return int.tryParse(clean);
    }
    return null;
  }

  static int _toInt(dynamic v, [int fallback = 0]) {
    return _toIntOrNull(v) ?? fallback;
  }

  static String _stripHtmlTags(String input) {
    return input.replaceAll(RegExp(r'<[^>]*>'), '').replaceAll('&amp;', '&').trim();
  }

  static double _toDouble(dynamic v, [double fallback = 0.0]) {
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? fallback;
    return fallback;
  }

  static GstConfigSettings gstConfigFromShop(Map<String, dynamic> shop) {
    final gstNumber =
        (shop['gst_number'] ?? '').toString().trim().toUpperCase();
    final rawState = _cleanStr(shop['state']) ?? '';
    return GstConfigSettings(
      isGstRegistered: shop['is_gst_registered'] == true,
      gstin: gstNumber,
      legalBusinessName: (shop['name'] ?? '').toString().trim(),
      stateName: rawState.isNotEmpty
          ? rawState
          : (GstConfigSettings.stateNameForGstin(gstNumber) ?? ''),
      defaultGstRate: _toDouble(shop['default_gst_rate'], 18.0),
      includeGstOnInvoices: shop['include_gst_on_invoices'] != false,
    );
  }

  static List<String> _stringList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) => e?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty && s != 'null' && s != 'undefined')
        .toList();
  }

  static String? _cleanStr(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty || s == 'null' || s == 'undefined') return null;
    return s;
  }

  /// Parses the flat `inventq-shop-service` Shop record (`GET /shops/{id}` or
  /// `/shops/{id}/with-digital`). Legacy nested `address` / `business_infos` /
  /// `additional_infos` shapes are still tolerated for stored data.
  static ShopProfileDetails shopProfileFromApi(Map<String, dynamic> shop) {
    final bizInfos = _asMap(shop['business_infos']);
    final gstInfos = _asMap(bizInfos['gst_infos']);
    final addr = _asMap(shop['address']);
    final addInfos = _asMap(shop['additional_infos']);
    final digital = _asMap(shop['digital_store']);

    final cats = _stringList(shop['categories']);
    final latRaw = addr['latitude'] ?? shop['latitude'];
    final lngRaw = addr['longitude'] ?? shop['longitude'];
    final lat = latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');
    final lng = lngRaw is num ? lngRaw.toDouble() : double.tryParse('$lngRaw');

    final phones = <String>[
      ..._stringList(shop['mobile_numbers']),
      if (_cleanStr(shop['phone']) != null) _cleanStr(shop['phone'])!,
    ];
    final emails = <String>[
      ..._stringList(shop['emails']),
      if (_cleanStr(shop['email']) != null) _cleanStr(shop['email'])!,
    ];

    final isGstRegistered = shop.containsKey('is_gst_registered')
        ? shop['is_gst_registered'] == true
        : gstInfos['registered'] == true;
    final gstin = (_cleanStr(shop['gst_number']) ??
            _cleanStr(gstInfos['number']) ??
            '')
        .toUpperCase();

    final bool visibleOnline;
    if (digital.containsKey('is_active')) {
      visibleOnline = digital['is_active'] != false;
    } else if (shop['visible_online'] is bool) {
      visibleOnline = shop['visible_online'] as bool;
    } else {
      visibleOnline = true;
    }

    final rawAddress = <String, dynamic>{
      ...addr,
      if (addr.isEmpty && _cleanStr(shop['address']) != null)
        'full_address': _cleanStr(shop['address']),
      if (addr['zip_code'] == null && shop['zip_code'] != null)
        'zip_code': shop['zip_code'],
      if (addr['landmark'] == null && shop['landmark'] != null)
        'landmark': shop['landmark'],
      if (addr['latitude'] == null && shop['latitude'] != null)
        'latitude': shop['latitude'],
      if (addr['longitude'] == null && shop['longitude'] != null)
        'longitude': shop['longitude'],
    };

    final rawAdditionalInfos = <String, dynamic>{
      ...addInfos,
      if (shop['description'] != null) 'description': shop['description'],
      if (shop['tagline'] != null) 'tagline': shop['tagline'],
      if (shop['website'] != null) 'website': shop['website'],
    };

    return ShopProfileDetails(
      id: (shop['id'] ?? shop['_id'] ?? shop['shop_id'] ?? '').toString(),
      name: (shop['name'] ?? '').toString().trim(),
      tagline:
          _cleanStr(shop['tagline']) ?? _cleanStr(addInfos['tagline']) ?? '',
      description: _cleanStr(shop['description']) ??
          _cleanStr(addInfos['description']) ??
          '',
      bannerUrl: _cleanStr(shop['banner_image_url']) ??
          _cleanStr(shop['banner_url']) ??
          _cleanStr(addInfos['banner_url']),
      logoUrl: _cleanStr(shop['profile_image_url']) ??
          _cleanStr(shop['logo_url']) ??
          _cleanStr(addInfos['logo_url']),
      categories: cats.isNotEmpty
          ? cats
          : [
              if (_cleanStr(shop['category']) != null)
                _cleanStr(shop['category'])!,
            ],
      fullAddress: _cleanStr(addr['full_address']) ??
          _cleanStr(shop['address']) ??
          '',
      zipCode: _cleanStr(addr['zip_code']) ?? _cleanStr(shop['zip_code']) ?? '',
      landmark:
          _cleanStr(addr['landmark']) ?? _cleanStr(shop['landmark']) ?? '',
      latitude: (lat != null && lat != 0) ? lat : null,
      longitude: (lng != null && lng != 0) ? lng : null,
      mobileNumbers: phones,
      emails: emails,
      website: _cleanStr(shop['website']) ?? _cleanStr(addInfos['website']) ?? '',
      isGstRegistered: isGstRegistered,
      gstin: gstin,
      defaultGstRate: _toDouble(gstInfos['default_gst_rate'], 18.0),
      includeGstOnInvoices: gstInfos['include_on_invoices'] != false,
      businessType: _cleanStr(bizInfos['type']) ?? 'SOLO_PROPRIETOR',
      visibleOnline: visibleOnline,
      rawBusinessInfos: bizInfos,
      rawAddress: rawAddress,
      rawAdditionalInfos: rawAdditionalInfos,
    );
  }

  /// Builds the flat `PATCH /shops/{shop_id}` body used by
  /// `ProfileForm.tsx`. Media is uploaded separately via
  /// `POST /shops/{shop_id}/images`.
  static Map<String, dynamic> shopProfileToUpdatePayload(
    ShopProfileDetails profile,
  ) {
    final cats = profile.categories
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    final phone = profile.mobileNumbers
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .firstOrNull;
    final gstin = profile.gstin.trim().toUpperCase();
    final address = profile.fullAddress.trim();
    final description = profile.description.trim();
    final zip = profile.zipCode.trim();
    final landmark = profile.landmark.trim();

    return <String, dynamic>{
      'name': profile.name.trim(),
      if (cats.isNotEmpty) ...{
        'categories': cats,
        'category': cats.first,
      },
      'address': address.isEmpty ? null : address,
      'phone': phone,
      'is_gst_registered': profile.isGstRegistered,
      'gst_number':
          profile.isGstRegistered && gstin.isNotEmpty ? gstin : null,
      // Additional metadata preserved via extra="allow" on the backend.
      'description': description.isEmpty ? null : description,
      'zip_code': zip.isEmpty ? null : zip,
      'landmark': landmark.isEmpty ? null : landmark,
      'latitude': profile.latitude ?? 0,
      'longitude': profile.longitude ?? 0,
    };
  }

  static ShopFollower followerFromApi(Map<String, dynamic> json) {
    final followedRaw = json['followed_at'] ?? json['created_at'];
    return ShopFollower(
      id: (json['customer_id'] ?? json['id'] ?? json['user_id'] ?? '')
          .toString(),
      name: _cleanStr(json['name']) ??
          _cleanStr(json['customer_name']) ??
          _cleanStr(json['user_name']) ??
          'Customer',
      phone: _cleanStr(json['mobile']) ??
          _cleanStr(json['phone']) ??
          _cleanStr(json['mobile_number']) ??
          '',
      email: _cleanStr(json['email']) ?? '',
      followedAt: DateTime.tryParse(followedRaw?.toString() ?? ''),
    );
  }

  /// Maps a `/catalog/product-categories` row to the UI model. React
  /// (`toUiCategory`) uses the human `code` as the UI id and treats
  /// non-custom rows as defaults.
  static CatalogCategoryItem categoryItemFromApi(Map<String, dynamic> json) {
    final code = _cleanStr(json['code']);
    return CatalogCategoryItem(
      id: code ?? (json['id'] ?? json['_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      isDefault: json.containsKey('is_custom')
          ? json['is_custom'] != true
          : json['is_default'] == true,
      usageCount: _toInt(json['usage_count'] ?? json['product_count'], 0),
    );
  }

  /// Maps a `/catalog/units` row. React (`toUiUnit`) uses `code` as the UI id
  /// and `symbol` as the short name.
  static CatalogUnitItem unitItemFromApi(Map<String, dynamic> json) {
    final rawSub = json['sub_units'];
    final subs = rawSub is List
        ? rawSub
            .whereType<Map>()
            .map((e) {
              final m = Map<String, dynamic>.from(e);
              return CatalogUnitSubUnit(
                name: (m['sub_unit_code'] ?? m['name'] ?? '').toString().trim(),
                factor: _toDouble(m['conversion_factor'] ?? m['factor'], 1.0),
              );
            })
            .where((u) => u.name.trim().isNotEmpty)
            .toList()
        : const <CatalogUnitSubUnit>[];
    final code = _cleanStr(json['code']);
    final name = (json['name'] ?? '').toString().trim();
    return CatalogUnitItem(
      id: code ?? (json['id'] ?? json['_id'] ?? '').toString(),
      name: name,
      shortName: _cleanStr(json['symbol']) ??
          _cleanStr(json['short_name']) ??
          code ??
          name,
      description: (json['description'] ?? '').toString().trim(),
      subUnits: subs,
      isDefault: json['is_default'] == true,
      usageCount: _toInt(json['usage_count'] ?? json['product_count'], 0),
    );
  }

  /// Maps a `/custom-fields/definitions` row. The backend `field_name` is the
  /// display label while `field_key` is the auto-generated slug; React
  /// (`normalizeCustomFieldDefinition`) swaps them for the UI model.
  static CustomFieldDefinition customFieldFromApi(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final opts = rawOpts is List
        ? rawOpts
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList()
        : (rawOpts is String && rawOpts.trim().isNotEmpty
            ? rawOpts
                .split(',')
                .map((e) => e.trim())
                .where((s) => s.isNotEmpty)
                .toList()
            : const <String>[]);

    final hasNewShape = _cleanStr(json['field_key']) != null ||
        _cleanStr(json['data_type']) != null;

    final rawType = (hasNewShape
            ? json['data_type']
            : (json['type'] ?? json['field_type']))
        .toString()
        .trim()
        .toUpperCase();
    final String normType;
    switch (rawType) {
      case 'NUMBER':
        normType = 'number';
        break;
      case 'DATE':
        normType = 'date';
        break;
      case 'BOOLEAN':
        normType = 'boolean';
        break;
      case 'DROPDOWN':
      case 'SELECT':
        normType = 'select';
        break;
      case 'TEXT':
      default:
        normType = hasNewShape
            ? 'text'
            : rawType.toLowerCase().isEmpty
                ? 'text'
                : rawType.toLowerCase();
    }

    final fieldKey = _cleanStr(json['field_key']);
    final displayName = _cleanStr(json['field_name']) ??
        _cleanStr(json['name']) ??
        '';
    final label = fieldKey != null
        ? displayName
        : (_cleanStr(json['label_name']) ??
            _cleanStr(json['label']) ??
            displayName);

    final bool visibleOnline;
    if (json.containsKey('visible_online')) {
      visibleOnline = json['visible_online'] == true;
    } else {
      visibleOnline = true;
    }

    return CustomFieldDefinition(
      id: (json['id'] ?? json['field_id'] ?? json['_id'] ?? '').toString(),
      fieldName: fieldKey ?? displayName,
      labelName: label,
      type: normType,
      categoryId: _cleanStr(json['category']) ?? _cleanStr(json['category_id']),
      required: json['is_required'] == true || json['required'] == true,
      visibleOnline: visibleOnline,
      hasValues: json['has_values'] == true,
      usageCount: _toInt(json['usage_count'], 0),
      options: opts,
      defaultValue: (json['default_value'] ?? '').toString(),
    );
  }

  static const List<SubscriptionPlanItem> reactFallbackPlans = [
    SubscriptionPlanItem(
      id: 'digital_store',
      name: 'Digital Store',
      tagline:
          'For businesses that want to take their products online without changing their existing system.',
      monthlyPrice: 399,
      annualPrice: 3990,
      biennialPrice: 7980,
      maxUsers: 1,
      maxLocations: 1,
      maxSkus: 500,
      maxDigitalStores: 1,
      buttonText: 'Start Digital Store',
      annualSavingsText: 'Save 17% vs ₹4,788 monthly billing',
      features: [
        '1 digital store',
        'Up to 500 SKUs with 3 product images each',
        'Online product catalogue',
        'Online orders update your sales and stock automatically',
        'Post offers and new launches to your customers on ShopIQ',
        '0% commission on online orders',
        'Online orders from customers',
        'Store profile & business information',
        'Marketplace visibility',
        'Customer reviews',
        '1 user',
        'Email Support',
      ],
    ),
    SubscriptionPlanItem(
      id: 'basic',
      name: 'Basic',
      tagline:
          'Everything a single location business needs to run the business and grow online.',
      monthlyPrice: 699,
      annualPrice: 3500,
      biennialPrice: 5999,
      maxUsers: 2,
      maxLocations: 1,
      maxSkus: 500,
      maxDigitalStores: 1,
      badge: 'MOST POPULAR',
      buttonText: 'Start Business',
      annualSavingsText: 'Save 58% vs ₹8,388 at monthly billing',
      biennialSavingsText: 'Save 64% vs ₹16,776 monthly billing',
      features: [
        '1 business location',
        '2 users — 1 Admin + 1 Biller',
        'Up to 500 SKUs',
        'Dashboard & business overview',
        'Sales & billing',
        'Purchase management',
        'Inventory management & stock movements',
        'Supplier management & outstanding',
        'Customer management & outstanding',
        'Sales & purchase returns',
        'Custom bill fields, signature and QR codes on bills',
        'GST bills and Business reports',
        'Staff logins with their own access',
        'Email + WhatsApp Support',
      ],
    ),
    SubscriptionPlanItem(
      id: 'pro',
      name: 'Pro',
      tagline:
          'For growing businesses that manage multiple locations and larger product catalogues.',
      monthlyPrice: 1499,
      annualPrice: 7990,
      biennialPrice: 15980,
      maxUsers: 4,
      maxLocations: 2,
      maxSkus: 1000,
      maxDigitalStores: 2,
      buttonText: 'Go Pro',
      annualSavingsText: 'Save 56% vs ₹17,988 monthly billing',
      features: [
        '2 business locations',
        '4 users',
        'Up to 1000 SKUs for each store',
        '2 digital stores',
        'Multi-store management',
        'Store-wise inventory',
        'Store-wise sales & reports',
        'Priority call support',
      ],
    ),
  ];

  static const List<SubscriptionAddonItem> reactAddonsCatalog = [
    SubscriptionAddonItem(
      id: 'extra_store',
      name: 'Extra Store / Location',
      description: 'Add another business location with its own stock and billing.',
      price: 599,
      billingCycle: 'monthly',
      type: 'location',
      maxQuantity: 10,
    ),
    SubscriptionAddonItem(
      id: 'extra_user',
      name: 'Extra User',
      description: 'Add billing staff, managers or other business users.',
      price: 199,
      billingCycle: 'monthly',
      type: 'user',
      maxQuantity: 25,
    ),
    SubscriptionAddonItem(
      id: 'sku_expansion',
      name: 'SKU Expansion',
      description: 'Increase catalogue capacity from 500 to up to 5,000 SKUs.',
      price: 299,
      billingCycle: 'monthly',
      type: 'sku',
      maxQuantity: 10,
    ),
    SubscriptionAddonItem(
      id: 'verified_badge',
      name: 'Verified Business Badge',
      description:
          'Issued after successful business verification. Not automatically granted by payment.',
      price: 699,
      billingCycle: 'year',
      type: 'badge',
      maxQuantity: 1,
    ),
  ];

  static PromotionalOffersConfig defaultFirst100Offers({
    double? basicAnnualPrice,
    double? basicBiennialPrice,
    bool available = true,
  }) {
    return PromotionalOffersConfig(
      badgeLimit: 'First 100 Retailers',
      heading: 'First 100 Retailers: Basic Plan Offers',
      subtitle:
          'Choose annual billing or a 2-year term and get a complimentary verified badge.',
      termsNote:
          'Annual and 2-year Basic prices are limited to the first 100 retailers. Badge requires successful verification. Taxes extra.',
      items: [
        PromotionalOfferItem(
          id: 'first_100_basic_annual',
          badge: 'FIRST 100 ONLY',
          title: 'Basic Annual Plan',
          targetPlanId: 'basic',
          targetCycle: SubscriptionCycle.annual,
          price: basicAnnualPrice ?? 3500,
          periodLabel: '/ year + 18% GST',
          savingsText: 'Save 58% vs ₹8,388 at monthly billing',
          note: 'Annual Basic subscription · Tap to select',
          available: available,
        ),
        PromotionalOfferItem(
          id: 'first_100_basic_biennial',
          badge: 'FIRST 100 ONLY',
          title: 'Basic 2-Year Plan',
          targetPlanId: 'basic',
          targetCycle: SubscriptionCycle.biennial,
          price: basicBiennialPrice ?? 5999,
          periodLabel: '/ 2-year + 18% GST',
          subtext: 'total for 24 months',
          savingsText: 'Save 64% vs ₹16,776 monthly billing',
          note: 'Basic plan for full 2-year term · Tap to select',
          available: available,
        ),
        PromotionalOfferItem(
          id: 'first_100_verified_badge',
          badge: 'COMPLIMENTARY ADD-ON',
          title: 'Verified Business Badge',
          targetPlanId: 'basic',
          price: 0,
          worthPrice: 699,
          savingsText: 'Worth ₹699/year · ₹0 for first 100',
          note:
              'Issued after successful business verification. Not automatically granted by payment.',
          isComplimentary: true,
          available: available,
        ),
      ],
    );
  }

  static const List<KeyboardShortcutItem> defaultKeyboardShortcuts = [
    // General
    KeyboardShortcutItem(
      id: 'cmd_palette',
      label: 'Command Palette / Quick Search',
      description: 'Jump quickly to any module or search actions',
      defaultKey: 'ctrl+k',
      currentKey: 'ctrl+k',
      category: ShortcutCategory.general,
      allowInInputs: true,
    ),
    KeyboardShortcutItem(
      id: 'shortcuts_help',
      label: 'Keyboard Shortcuts Help',
      description: 'Open shortcuts cheat sheet',
      defaultKey: 'ctrl+/',
      currentKey: 'ctrl+/',
      category: ShortcutCategory.general,
      allowInInputs: true,
    ),
    KeyboardShortcutItem(
      id: 'quick_create',
      label: 'Quick Create Menu',
      description: 'Open quick creation menu',
      defaultKey: 'alt+n',
      currentKey: 'alt+n',
      category: ShortcutCategory.general,
    ),
    KeyboardShortcutItem(
      id: 'close_overlay',
      label: 'Close Active Modal / Sheet',
      description: 'Dismiss current overlay or dialog',
      defaultKey: 'esc',
      currentKey: 'esc',
      category: ShortcutCategory.general,
      allowInInputs: true,
      isCustomizable: false,
    ),
    KeyboardShortcutItem(
      id: 'focus_page_search',
      label: 'Focus Page Search',
      description: 'Jump to search input on current screen',
      defaultKey: 'ctrl+f',
      currentKey: 'ctrl+f',
      category: ShortcutCategory.general,
    ),
    // Navigation
    KeyboardShortcutItem(
      id: 'nav_dashboard',
      label: 'Go to Dashboard',
      description: 'Navigate to Home Dashboard',
      defaultKey: 'alt+d',
      currentKey: 'alt+d',
      category: ShortcutCategory.navigation,
      route: '/',
    ),
    KeyboardShortcutItem(
      id: 'nav_products',
      label: 'Go to Products',
      description: 'Navigate to Product Catalog',
      defaultKey: 'alt+p',
      currentKey: 'alt+p',
      category: ShortcutCategory.navigation,
      route: '/products',
    ),
    KeyboardShortcutItem(
      id: 'nav_inventory',
      label: 'Go to Live Stock',
      description: 'Navigate to Inventory & Stock',
      defaultKey: 'alt+i',
      currentKey: 'alt+i',
      category: ShortcutCategory.navigation,
      route: '/inventory',
    ),
    KeyboardShortcutItem(
      id: 'nav_customers',
      label: 'Go to Customers',
      description: 'Navigate to Customers list',
      defaultKey: 'alt+c',
      currentKey: 'alt+c',
      category: ShortcutCategory.navigation,
      route: '/customers',
    ),
    KeyboardShortcutItem(
      id: 'nav_suppliers',
      label: 'Go to Suppliers',
      description: 'Navigate to Suppliers directory',
      defaultKey: 'alt+s',
      currentKey: 'alt+s',
      category: ShortcutCategory.navigation,
      route: '/suppliers',
    ),
    KeyboardShortcutItem(
      id: 'nav_orders',
      label: 'Go to Online Orders',
      description: 'Navigate to Online Orders queue',
      defaultKey: 'alt+o',
      currentKey: 'alt+o',
      category: ShortcutCategory.navigation,
      route: '/orders',
    ),
    KeyboardShortcutItem(
      id: 'nav_sales',
      label: 'Go to Sales History',
      description: 'Navigate to Completed Sales',
      defaultKey: 'alt+r',
      currentKey: 'alt+r',
      category: ShortcutCategory.navigation,
      route: '/sales',
    ),
    KeyboardShortcutItem(
      id: 'nav_billing',
      label: 'Go to Billing',
      description: 'Open Point of Sale Billing',
      defaultKey: 'alt+b',
      currentKey: 'alt+b',
      category: ShortcutCategory.navigation,
      route: '/pos',
    ),
    KeyboardShortcutItem(
      id: 'nav_settings',
      label: 'Go to Settings',
      description: 'Open Settings & Configuration',
      defaultKey: 'alt+,',
      currentKey: 'alt+,',
      category: ShortcutCategory.navigation,
      route: '/settings',
    ),
    // Billing
    KeyboardShortcutItem(
      id: 'bill_new',
      label: 'New Bill',
      description: 'Start a fresh Billing session',
      defaultKey: 'ctrl+n',
      currentKey: 'ctrl+n',
      category: ShortcutCategory.billing,
      route: '/pos',
    ),
    KeyboardShortcutItem(
      id: 'bill_complete',
      label: 'Complete Payment & Checkout',
      description: 'Confirm and finalize active bill',
      defaultKey: 'ctrl+enter',
      currentKey: 'ctrl+enter',
      category: ShortcutCategory.billing,
      allowInInputs: true,
    ),
    KeyboardShortcutItem(
      id: 'bill_print',
      label: 'Print Last / Current Receipt',
      description: 'Print receipt for current or completed order',
      defaultKey: 'ctrl+p',
      currentKey: 'ctrl+p',
      category: ShortcutCategory.billing,
      allowInInputs: true,
    ),
    KeyboardShortcutItem(
      id: 'bill_focus_search',
      label: 'Focus Billing Item Search',
      description: 'Jump to barcode / product search bar in Billing',
      defaultKey: 'f2',
      currentKey: 'f2',
      category: ShortcutCategory.billing,
      allowInInputs: true,
    ),
    KeyboardShortcutItem(
      id: 'bill_attach_customer',
      label: 'Attach Customer in Billing',
      description: 'Open customer selector during checkout',
      defaultKey: 'f4',
      currentKey: 'f4',
      category: ShortcutCategory.billing,
      allowInInputs: true,
    ),
    KeyboardShortcutItem(
      id: 'bill_discount',
      label: 'Apply Bill Discount',
      description: 'Open bill-level discount dialog',
      defaultKey: 'f8',
      currentKey: 'f8',
      category: ShortcutCategory.billing,
      allowInInputs: true,
    ),
    KeyboardShortcutItem(
      id: 'bill_clean_mode',
      label: 'Clean Billing Mode',
      description: 'Open distraction-free Billing screen',
      defaultKey: 'ctrl+shift+n',
      currentKey: 'ctrl+shift+n',
      category: ShortcutCategory.billing,
      route: '/pos',
    ),
    // Inventory
    KeyboardShortcutItem(
      id: 'prod_add_new',
      label: 'Add New Product',
      description: 'Open New Product creation form',
      defaultKey: 'ctrl+shift+p',
      currentKey: 'ctrl+shift+p',
      category: ShortcutCategory.inventory,
      route: '/products/add',
    ),
    KeyboardShortcutItem(
      id: 'inventory_movement',
      label: 'New Stock Adjustment',
      description: 'Open Stock Adjustment / Movement screen',
      defaultKey: 'alt+m',
      currentKey: 'alt+m',
      category: ShortcutCategory.inventory,
      route: '/stock-adjustment',
    ),
  ];

  /// Combines `GET /sequences/prefixes` (workspace prefixes) with
  /// `GET /sequences/shop/{id}` (per-shop counters) exactly like
  /// `IdPrefixSettings.tsx`: prefix resolution is
  /// `prefixCfg.prefix || counterCfg.prefix || defaultPrefix`, and
  /// `startFrom` stores the next sequence number (`last_number + 1`).
  static List<IdPrefixConfig> idPrefixesFromApi(
    List<Map<String, dynamic>> prefixes, {
    List<Map<String, dynamic>> shopSequences = const [],
  }) {
    final prefixMap = <String, Map<String, dynamic>>{
      for (final p in prefixes)
        if ((p['service_name'] ?? '').toString().trim().isNotEmpty)
          (p['service_name'] ?? '').toString().trim(): p,
    };
    final counterMap = <String, Map<String, dynamic>>{
      for (final s in shopSequences)
        if ((s['service_name'] ?? '').toString().trim().isNotEmpty)
          (s['service_name'] ?? '').toString().trim(): s,
    };

    return defaultModules.map((m) {
      final prefixCfg = prefixMap[m.moduleId] ?? const <String, dynamic>{};
      final counterCfg = counterMap[m.moduleId] ?? const <String, dynamic>{};
      final rawPrefix =
          (prefixCfg['prefix'] ?? counterCfg['prefix'] ?? '').toString().trim();
      final lastNumber = _toIntOrNull(counterCfg['last_number']) ?? 0;
      return IdPrefixConfig(
        moduleId: m.moduleId,
        label: m.label,
        prefix: rawPrefix.isNotEmpty
            ? rawPrefix.toUpperCase()
            : m.defaultPrefix,
        startFrom: lastNumber + 1,
      );
    }).toList();
  }

  /// Body for `PUT /sequences/prefixes/{service_name}`.
  static Map<String, dynamic> idPrefixPayload(IdPrefixConfig prefix) {
    return <String, dynamic>{
      'prefix': prefix.prefix.trim().toUpperCase(),
      'separator': '-',
    };
  }

  static SubscriptionCycle cycleFromApi(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    switch (normalized) {
      case 'annual':
      case 'yearly':
      case 'year':
        return SubscriptionCycle.annual;
      case 'biennial':
      case '2yr':
      case 'two_year':
        return SubscriptionCycle.biennial;
      case 'monthly':
      default:
        return SubscriptionCycle.monthly;
    }
  }

  static String cycleToApi(SubscriptionCycle cycle) {
    switch (cycle) {
      case SubscriptionCycle.monthly:
        return 'monthly';
      case SubscriptionCycle.annual:
        return 'annual';
      case SubscriptionCycle.biennial:
        return 'biennial';
    }
  }

  static SubscriptionStatus subscriptionStatusFromApi(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    switch (normalized) {
      case 'trialing':
      case 'trial_available':
      case 'trial':
        return SubscriptionStatus.trialing;
      case 'pending':
      case 'pending_payment':
      case 'created':
      case 'awaiting_payment':
        return SubscriptionStatus.pending;
      case 'past_due':
      case 'pastdue':
      case 'grace_period':
        return SubscriptionStatus.pastDue;
      case 'expired':
        return SubscriptionStatus.expired;
      case 'cancelled':
      case 'canceled':
        return SubscriptionStatus.cancelled;
      case 'active':
      default:
        return SubscriptionStatus.active;
    }
  }

  static SubscriptionPlanItem planFromApi(Map<String, dynamic> json) {
    final limits = _asMap(json['limits']);
    final features = json['included_features'] is List
        ? (json['included_features'] as List)
              .map((e) => _stripHtmlTags(e.toString()))
              .where((s) => s.isNotEmpty)
              .toList()
        : const <String>[];
    final id = (json['id'] ?? '').toString();
    final fallback = reactFallbackPlans.where((p) => p.id == id).firstOrNull;
    final monthly = _toDouble(json['monthly_price'], fallback?.monthlyPrice ?? 0);
    final annual = _toDouble(
      json['annual_price'],
      fallback?.annualPrice ?? monthly * 10,
    );
    final biennial = _toDouble(
      json['biennial_price'],
      fallback?.biennialPrice ?? annual * 2,
    );

    return SubscriptionPlanItem(
      id: id,
      name: (json['name'] ?? fallback?.name ?? '').toString(),
      tagline: (json['description'] ?? fallback?.tagline ?? '').toString(),
      monthlyPrice: monthly,
      annualPrice: annual,
      biennialPrice: biennial,
      maxUsers: _toInt(limits['max_users'], fallback?.maxUsers ?? 1),
      maxLocations: _toInt(limits['max_locations'], fallback?.maxLocations ?? 1),
      maxSkus: _toInt(limits['max_skus'], fallback?.maxSkus ?? 500),
      maxDigitalStores: _toInt(
        limits['max_digital_stores'],
        fallback?.maxDigitalStores ?? 1,
      ),
      badge: _cleanStr(json['badge']) ?? fallback?.badge,
      buttonText: _cleanStr(json['button_text']) ?? fallback?.buttonText,
      currency: (json['currency'] ?? 'INR').toString().toUpperCase(),
      gstPercent: _toDouble(json['gst_percent'] ?? json['gst_rate'], 18.0),
      annualSavingsText:
          _cleanStr(json['annual_savings_text']) ?? fallback?.annualSavingsText,
      biennialSavingsText:
          _cleanStr(json['biennial_savings_text']) ??
          fallback?.biennialSavingsText,
      features: features.isNotEmpty ? features : (fallback?.features ?? const []),
    );
  }

  static SubscriptionAddonItem addonFromApi(Map<String, dynamic> json) {
    final id = (json['id'] ?? json['addon_id'] ?? '').toString().trim();
    final fallback = reactAddonsCatalog.where((a) => a.id == id).firstOrNull;
    return SubscriptionAddonItem(
      id: id.isNotEmpty ? id : (fallback?.id ?? 'addon'),
      name: (json['name'] ?? fallback?.name ?? id).toString(),
      description: (json['description'] ?? fallback?.description ?? '').toString(),
      price: _toDouble(json['price'], fallback?.price ?? 0),
      billingCycle: (json['billing_cycle'] ?? fallback?.billingCycle ?? 'monthly')
          .toString()
          .toLowerCase(),
      type: (json['type'] ?? fallback?.type ?? 'addon').toString().toLowerCase(),
      minQuantity: _toInt(json['min_quantity'], 0),
      maxQuantity: _toInt(json['max_quantity'], fallback?.maxQuantity ?? 10),
      gstPercent: _toDouble(json['gst_percent'] ?? json['gst_rate'], 18.0),
      isEligible: json['eligible'] != false && json['is_eligible'] != false,
      eligibilityNote: _cleanStr(json['eligibility_note']),
    );
  }

  static PromotionalOffersConfig promotionalOffersFromApi(
    Map<String, dynamic>? catalogMeta,
    Map<String, dynamic> current,
    List<SubscriptionPlanItem> plans,
  ) {
    final basic = plans.where((p) => p.id == 'basic').firstOrNull;
    final rawPromo = _asMap(
      current['promotional_offers'] ?? catalogMeta?['promotional_offers'],
    );
    if (rawPromo.isEmpty) {
      return defaultFirst100Offers(
        basicAnnualPrice: basic?.annualPrice,
        basicBiennialPrice: basic?.biennialPrice,
      );
    }

    final available = rawPromo['available'] != false && rawPromo['eligible'] != false;
    final annualPrice = _toDouble(
      rawPromo['basic_annual_price'],
      basic?.annualPrice ?? 3500,
    );
    final biennialPrice = _toDouble(
      rawPromo['basic_biennial_price'],
      basic?.biennialPrice ?? 5999,
    );
    final badgeFree = rawPromo['verified_badge_free'] != false;
    final customOffers = _asList(rawPromo['offers']);
    if (customOffers.isNotEmpty) {
      final items = customOffers
          .map(
            (o) => PromotionalOfferItem(
              id: (o['id'] ?? '').toString(),
              badge: (o['badge'] ?? rawPromo['badge_limit'] ?? 'FIRST 100 ONLY')
                  .toString(),
              title: (o['title'] ?? '').toString(),
              targetPlanId: (o['plan_id'] ?? 'basic').toString(),
              targetCycle: o['billing_cycle'] != null
                  ? cycleFromApi(o['billing_cycle'].toString())
                  : null,
              price: o['price'] != null ? _toDouble(o['price'], 0) : null,
              worthPrice:
                  o['worth_price'] != null ? _toDouble(o['worth_price'], 0) : null,
              periodLabel: _cleanStr(o['period_label']),
              subtext: _cleanStr(o['subtext']),
              savingsText: _cleanStr(o['savings_text']),
              note: _cleanStr(o['note']),
              isComplimentary: o['complimentary'] == true,
              available: o['available'] != false && available,
            ),
          )
          .toList();
      return PromotionalOffersConfig(
        badgeLimit: _cleanStr(rawPromo['badge_limit']) ?? 'First 100 Retailers',
        heading:
            _cleanStr(rawPromo['heading']) ??
            'First 100 Retailers: Basic Plan Offers',
        subtitle:
            _cleanStr(rawPromo['subtitle']) ??
            'Choose annual billing or a 2-year term and get a complimentary verified badge.',
        termsNote:
            _cleanStr(rawPromo['terms_note']) ??
            'Annual and 2-year Basic prices are limited to the first 100 retailers. Badge requires successful verification. Taxes extra.',
        items: items,
      );
    }

    final baseOffers = defaultFirst100Offers(
      basicAnnualPrice: annualPrice,
      basicBiennialPrice: biennialPrice,
      available: available,
    );
    if (!badgeFree) {
      return PromotionalOffersConfig(
        badgeLimit: _cleanStr(rawPromo['badge_limit']) ?? baseOffers.badgeLimit,
        heading: baseOffers.heading,
        subtitle: baseOffers.subtitle,
        termsNote: baseOffers.termsNote,
        items: baseOffers.items.where((i) => !i.isComplimentary).toList(),
      );
    }
    return baseOffers;
  }

  static SubscriptionTransaction transactionFromApi(Map<String, dynamic> json) {
    final id = (json['id'] ?? json['razorpay_order_id'] ?? '').toString();
    final rawReceipt =
        _cleanStr(json['receipt_no'] ?? json['receipt'] ?? json['invoice_number']);
    final fallbackReceipt = id.isEmpty
        ? 'SUB-001'
        : 'SUB-${id.substring(0, id.length > 8 ? 8 : id.length).toUpperCase()}';
    final txAddons = _asList(json['addons'])
        .map(
          (a) => SubscriptionAddonTransactionItem(
            addonId: (a['addon_id'] ?? a['id'] ?? '').toString(),
            name: (a['name'] ?? a['addon_id'] ?? 'Add-on').toString(),
            quantity: _toInt(a['quantity'], 1),
            price: _toDouble(a['price'], 0),
            billingCycle: (a['billing_cycle'] ?? 'monthly').toString(),
          ),
        )
        .toList();
    return SubscriptionTransaction(
      id: id,
      receiptNo: rawReceipt ?? fallbackReceipt,
      planName: (json['plan_name'] ?? json['plan_id'] ?? 'Subscription').toString(),
      cycle: cycleFromApi(json['billing_cycle']?.toString()),
      amount: _toDouble(json['amount'], 0),
      gstAmount: _toDouble(json['gst_amount'] ?? json['tax_amount'], 0),
      taxNote: _cleanStr(json['tax_note'] ?? json['gst_note']),
      status: (json['status'] ?? 'PAID').toString().toUpperCase(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      planId: _cleanStr(json['plan_id']),
      paymentMethod: _cleanStr(json['payment_method']) ?? 'Razorpay Online',
      paymentReference: _cleanStr(
        json['razorpay_payment_id'] ??
            json['payment_reference'] ??
            json['razorpay_order_id'],
      ),
      invoiceUrl: _cleanStr(json['invoice_url'] ?? json['pdf_url']),
      addons: txAddons,
    );
  }

  static SubscriptionState subscriptionStateFromApi({
    required Map<String, dynamic> current,
    required List<Map<String, dynamic>> plans,
    required List<Map<String, dynamic>> transactions,
    Map<String, dynamic>? plansCatalogMeta,
    int? liveUsers,
    int? liveSkus,
    int? liveLocations,
  }) {
    final limits = _asMap(current['limits']);
    final usage = _asMap(current['usage']);
    final resolvedPlans = plans.isNotEmpty
        ? plans.map(planFromApi).toList()
        : reactFallbackPlans;

    final rawCatalogAddons = _asList(plansCatalogMeta?['addons']);
    final resolvedAddons = rawCatalogAddons.isNotEmpty
        ? rawCatalogAddons.map(addonFromApi).toList()
        : reactAddonsCatalog;

    final activePlanId = (current['plan_id'] ?? 'basic').toString();
    final matchedPlan =
        resolvedPlans.where((p) => p.id == activePlanId).firstOrNull;

    final rawAddons = _asList(current['addons'] ?? current['active_addons']);
    final activeAddons = <String, int>{};
    final activeAddonItems = <SubscriptionActiveAddon>[];
    for (final a in rawAddons) {
      final aid = (a['addon_id'] ?? a['id'] ?? '').toString().trim();
      final qty = _toInt(a['quantity'], 0);
      if (aid.isNotEmpty && qty > 0) {
        activeAddons[aid] = qty;
        activeAddonItems.add(
          SubscriptionActiveAddon(
            addonId: aid,
            name: (a['name'] ?? aid).toString(),
            quantity: qty,
            price: _toDouble(a['price'], 0),
            status: (a['status'] ?? 'active').toString(),
          ),
        );
      }
    }

    final parsedMaxUsers = _toIntOrNull(limits['max_users']) ?? matchedPlan?.maxUsers;
    final parsedMaxLocations =
        _toIntOrNull(limits['max_locations']) ?? matchedPlan?.maxLocations;
    final parsedMaxSkus = _toIntOrNull(limits['max_skus']) ?? matchedPlan?.maxSkus;
    final parsedMaxStores =
        _toIntOrNull(limits['max_digital_stores']) ?? matchedPlan?.maxDigitalStores;

    final cycle = cycleFromApi(current['billing_cycle']?.toString());
    final fallbackBase = matchedPlan?.priceForCycle(cycle) ?? 0;

    return SubscriptionState(
      activePlanId: activePlanId,
      planName:
          (current['plan_name'] ?? matchedPlan?.name ?? 'Basic').toString(),
      status: subscriptionStatusFromApi(current['status']?.toString()),
      cycle: cycle,
      nextBillingDate: DateTime.tryParse(
            (current['current_period_end'] ?? current['trial_ends_at'] ?? '')
                .toString(),
          ) ??
          DateTime.now().add(const Duration(days: 30)),
      cancelAtPeriodEnd: current['cancel_at_period_end'] == true,
      trialAvailable: current['trial_available'] == true ||
          current['has_subscription'] == false,
      basePrice: _toDouble(current['base_price'], fallbackBase),
      totalPrice: _toDouble(current['total_price'], fallbackBase),
      gstRate: _toDouble(
        current['gst_rate'] ?? plansCatalogMeta?['gst_rate'],
        18.0,
      ),
      isVerifiedBadgeActive:
          limits['is_verified_badge'] == true ||
          current['is_verified_badge'] == true,
      marketplacePolicy: _cleanStr(plansCatalogMeta?['marketplace_policy']) ??
          'No commission on retailer sales. Customers see the retailer\'s selling price; applicable delivery or payment-processing costs are handled separately according to the platform\'s payment and delivery terms.',
      promotionalOffers: promotionalOffersFromApi(
        plansCatalogMeta,
        current,
        resolvedPlans,
      ),
      usage: PlanUsageMetrics(
        currentUsers: liveUsers ?? _toInt(usage['current_users'], 0),
        maxUsers: parsedMaxUsers,
        currentLocations: liveLocations ?? _toInt(usage['current_locations'], 1),
        maxLocations: parsedMaxLocations,
        currentSkus: liveSkus ?? _toInt(usage['current_skus'], 0),
        maxSkus: parsedMaxSkus,
        currentDigitalStores: _toInt(usage['current_digital_stores'], 1),
        maxDigitalStores: parsedMaxStores,
      ),
      availablePlans: resolvedPlans,
      availableAddons: resolvedAddons,
      activeAddons: activeAddons,
      activeAddonItems: activeAddonItems,
      transactions: transactions.map(transactionFromApi).toList(),
    );
  }

  static String _normalizeAction(String rawAction) {
    final lower = rawAction.trim().toLowerCase();
    if (lower.startsWith('create')) return 'create';
    if (lower.startsWith('update') || lower == 'edit') return 'update';
    if (lower.startsWith('delete') || lower == 'remove') return 'delete';
    if (lower.startsWith('return') || lower == 'refund') return 'return';
    return lower.isEmpty ? 'update' : lower;
  }

  static String _cleanLiteralValue(
    dynamic raw, {
    Map<String, String> idLookup = const {},
  }) {
    if (raw == null) return '— not set —';
    if (raw is bool) return raw ? 'Yes' : 'No';
    var str = raw.toString().trim();
    if (str.isEmpty || str == 'None' || str == 'null') return '— not set —';
    if (str == 'True' || str == 'true') return 'Yes';
    if (str == 'False' || str == 'false') return 'No';
    if (idLookup.containsKey(str)) return idLookup[str]!;

    // Strip Python enum prefixes like CustomFieldType.TEXT -> TEXT
    if (RegExp(r'^[A-Za-z_][A-Za-z0-9_]*\.[A-Z0-9_]+$').hasMatch(str)) {
      str = str.split('.').last;
    }

    // Handle Python-style dict / list literals
    if ((str.startsWith('{') && str.endsWith('}')) ||
        (str.startsWith('[') && str.endsWith(']'))) {
      try {
        final normalized = str
            .replaceAll(': None', ': null')
            .replaceAll(': True', ': true')
            .replaceAll(': False', ': false')
            .replaceAll("'", '"');
        final decoded = jsonDecode(normalized);
        if (decoded is Map) {
          if (decoded['name'] != null) return decoded['name'].toString();
          if (decoded['number'] != null) return decoded['number'].toString();
          if (decoded['label_name'] != null) {
            return decoded['label_name'].toString();
          }
          return decoded.entries
              .map(
                (e) =>
                    '${e.key}: ${_cleanLiteralValue(e.value, idLookup: idLookup)}',
              )
              .join(', ');
        }
        if (decoded is List) {
          if (decoded.isEmpty) return '— none —';
          return decoded
              .map((e) => _cleanLiteralValue(e, idLookup: idLookup))
              .join(', ');
        }
      } catch (_) {}
    }
    return str;
  }

  static dynamic _tryDecodeStructured(dynamic raw) {
    if (raw is Map || raw is List) return raw;
    if (raw is String) {
      final t = raw.trim();
      if ((t.startsWith('{') && t.endsWith('}')) ||
          (t.startsWith('[') && t.endsWith(']'))) {
        try {
          return jsonDecode(
            t
                .replaceAll(': None', ': null')
                .replaceAll(': True', ': true')
                .replaceAll(': False', ': false')
                .replaceAll("'", '"'),
          );
        } catch (_) {}
      }
    }
    return null;
  }

  static String _humanFieldLabel(
    String rawKey, {
    Map<String, String> idLookup = const {},
  }) {
    if (idLookup.containsKey(rawKey)) return idLookup[rawKey]!;
    return rawKey
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  static AuditModule auditModuleFromService(String? service) {
    final s = (service ?? '').trim().toUpperCase();
    if (s.contains('BILL') || s.contains('ORDER') || s.contains('SALE')) {
      return AuditModule.billing;
    }
    if (s.contains('INVENT') || s.contains('STOCK') || s.contains('PRODUCT')) {
      return AuditModule.inventory;
    }
    if (s.contains('PURCHASE')) return AuditModule.purchase;
    if (s.contains('EMP')) return AuditModule.employee;
    if (s.contains('CUST') || s.contains('SUPP')) return AuditModule.customer;
    return AuditModule.settings;
  }

  /// Maps an `inventq-utility-service` activity log record
  /// (`{id, shop_id, actor_id, actor_name, actor_role, service_name, action,
  static final RegExp _uuidRegex = RegExp(
    r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    caseSensitive: false,
  );

  static bool _isUuid(String? s) {
    if (s == null) return false;
    final t = s.trim();
    return t.length == 36 && _uuidRegex.hasMatch(t);
  }

  static String _replaceUuidsInText(String text, Map<String, String> idLookup) {
    if (text.isEmpty || idLookup.isEmpty) return text;
    return text.replaceAllMapped(_uuidRegex, (match) {
      final raw = match.group(0)!;
      return idLookup[raw] ?? idLookup[raw.toLowerCase()] ?? raw;
    });
  }

  /// Parses an Audit Log entry from `inventq-utility-service`
  /// (`{id, shop_id, service_name, action, actor_id, actor_name, actor_role,
  /// entity_type, entity_id, entity_ui_id, summary, details, created_at}`).
  /// Legacy flat `changes` / `metadata` shapes remain supported.
  static AuditLogEntry auditLogFromApi(
    Map<String, dynamic> json, {
    Map<String, String> idLookup = const {},
  }) {
    final details = _asMap(json['details']);
    final meta = _asMap(
      details['meta'] ?? json['metadata'] ?? json['meta'],
    );

    final rawActorName =
        (json['actor_name'] ?? json['user_name'] ?? '').toString().trim();
    final actorId =
        (json['actor_id'] ?? json['user_id'] ?? meta['user_id'] ?? '')
            .toString()
            .trim();
    final resolvedActorName = rawActorName.isNotEmpty && !_isUuid(rawActorName)
        ? (idLookup[rawActorName] ??
            idLookup[rawActorName.toLowerCase()] ??
            rawActorName)
        : (idLookup[actorId] ??
            idLookup[actorId.toLowerCase()] ??
            idLookup[rawActorName] ??
            idLookup[rawActorName.toLowerCase()] ??
            '');
    final isSystem = resolvedActorName.isEmpty ||
        resolvedActorName.toLowerCase() == 'system';
    final actorName = isSystem ? 'System' : resolvedActorName;
    final rawRole =
        (json['actor_role'] ?? json['user_role'] ?? '').toString().trim();
    final role = isSystem
        ? 'Automated'
        : (rawRole.isNotEmpty && rawRole.toLowerCase() != 'user'
            ? rawRole[0].toUpperCase() + rawRole.substring(1)
            : 'Owner');

    dynamic rawChanges = details['changes'] ?? json['changes'];
    if (rawChanges is String && rawChanges.trim().startsWith('[')) {
      try {
        rawChanges = jsonDecode(rawChanges);
      } catch (_) {}
    }

    const ignoredFields = {
      'id',
      'shop_id',
      'user_id',
      'cur_user_id',
      'updated_at',
      'created_at',
    };
    const unpackContainers = {
      'contact_infos',
      'credit_infos',
      'custom_fields',
      'additional_infos',
    };

    final changes = <AuditFieldDiff>[];
    final detailLines = <String>[];

    for (final c in _asList(rawChanges)) {
      final rawField = (c['field'] ?? '').toString().trim();
      final lowerField = rawField.toLowerCase();
      if (lowerField.isEmpty || ignoredFields.contains(lowerField)) continue;

      final beforeRaw = c['before'] ?? c['old_value'];
      final afterRaw = c['after'] ?? c['new_value'];

      if (lowerField == 'lines' || lowerField == 'items') {
        final lineSource = _tryDecodeStructured(afterRaw ?? beforeRaw);
        if (lineSource is List) {
          for (final item in lineSource.whereType<Map>()) {
            final itemName =
                (item['name'] ?? item['product_name'] ?? 'Item').toString();
            final qty = item['quantity'] ?? item['qty'] ?? '';
            final total =
                item['total'] ?? item['final_inclusive'] ?? item['amount'] ?? '';
            detailLines.add(
              '$itemName × $qty${total.toString().isNotEmpty ? ' (₹$total)' : ''}',
            );
          }
          continue;
        }
      }

      if (unpackContainers.contains(lowerField)) {
        final bMap = _tryDecodeStructured(beforeRaw);
        final aMap = _tryDecodeStructured(afterRaw);
        if (bMap is Map || aMap is Map) {
          final keys = <String>{
            if (bMap is Map) ...bMap.keys.map((k) => k.toString()),
            if (aMap is Map) ...aMap.keys.map((k) => k.toString()),
          };
          for (final k in keys) {
            final bVal =
                _cleanLiteralValue(bMap is Map ? bMap[k] : null, idLookup: idLookup);
            final aVal =
                _cleanLiteralValue(aMap is Map ? aMap[k] : null, idLookup: idLookup);
            if (bVal != aVal) {
              changes.add(
                AuditFieldDiff(
                  field: _humanFieldLabel(k, idLookup: idLookup),
                  beforeValue: bVal,
                  afterValue: aVal,
                ),
              );
            }
          }
          continue;
        }
      }

      final bVal = _cleanLiteralValue(beforeRaw, idLookup: idLookup);
      final aVal = _cleanLiteralValue(afterRaw, idLookup: idLookup);
      if (bVal != aVal) {
        changes.add(
          AuditFieldDiff(
            field: _humanFieldLabel(rawField, idLookup: idLookup),
            beforeValue: bVal,
            afterValue: aVal,
          ),
        );
      }
    }

    final rawLines = details['lines'];
    if (rawLines is List) {
      for (final item in rawLines.whereType<Map>()) {
        final itemName =
            (item['name'] ?? item['product_name'] ?? 'Item').toString();
        final qty = item['qty'] ?? item['quantity'] ?? '';
        final value = item['value'] ?? item['total'] ?? item['amount'] ?? '';
        detailLines.add(
          '$itemName × $qty${value.toString().isNotEmpty ? ' (₹$value)' : ''}',
        );
      }
    }

    final metaLines = _tryDecodeStructured(meta['lines'] ?? meta['items']);
    if (detailLines.isEmpty && metaLines is List) {
      for (final item in metaLines.whereType<Map>()) {
        final itemName =
            (item['name'] ?? item['product_name'] ?? 'Item').toString();
        final qty = item['quantity'] ?? item['qty'] ?? '';
        final total =
            item['total'] ?? item['final_inclusive'] ?? item['amount'] ?? '';
        detailLines.add(
          '$itemName × $qty${total.toString().isNotEmpty ? ' (₹$total)' : ''}',
        );
      }
    }

    final service =
        (json['service_name'] ?? json['service'] ?? 'SETTINGS').toString();
    final rawAction = (json['action'] ?? 'UPDATED').toString();
    final normAction = _normalizeAction(rawAction);
    final entityType = (json['entity_type'] ?? '').toString().trim();
    final entityId = (json['entity_id'] ?? '').toString().trim();
    final rawEntityName =
        (_cleanStr(details['entity_name']) ?? _cleanStr(json['entity_name']) ?? '')
            .trim();
    final lookupEntity = idLookup[rawEntityName] ??
        idLookup[rawEntityName.toLowerCase()] ??
        idLookup[entityId] ??
        idLookup[entityId.toLowerCase()];
    final entityName = (rawEntityName.isNotEmpty && !_isUuid(rawEntityName))
        ? rawEntityName
        : (lookupEntity ?? (_isUuid(rawEntityName) ? '' : rawEntityName));
    final rawRecordUiId = _cleanStr(
      json['entity_ui_id'] ?? json['ui_id'] ?? meta['ui_id'],
    );
    final recordUiId = (rawRecordUiId != null && _isUuid(rawRecordUiId))
        ? (idLookup[rawRecordUiId] ?? idLookup[rawRecordUiId.toLowerCase()])
        : rawRecordUiId;
    final rawCustomerName =
        _cleanStr(meta['customer_name'] ?? json['customer_name']);
    final customerName = rawCustomerName != null
        ? (idLookup[rawCustomerName] ??
            idLookup[rawCustomerName.toLowerCase()] ??
            (_isUuid(rawCustomerName) ? null : rawCustomerName))
        : null;
    final paymentSummary =
        _cleanStr(meta['payment_mode'] ?? json['payment_mode']);

    final entityUpper = entityType.toUpperCase();
    final serviceLower = service.trim().toLowerCase();
    final isSalesEvent = normAction == 'create' &&
        (entityUpper.contains('SALES') ||
            entityUpper == 'ORDER' ||
            serviceLower == 'order' ||
            serviceLower == 'sales-order');

    final actionTitle = entityName.isNotEmpty
        ? '$rawAction · $entityName'
        : '$rawAction ($service)';

    final rawSummary =
        (json['summary'] ?? json['description'] ?? '').toString().trim();
    final cleanedSummary = _replaceUuidsInText(rawSummary, idLookup);
    final computedSummary = cleanedSummary.isNotEmpty
        ? cleanedSummary
        : (changes.isNotEmpty
            ? 'Updated ${changes.map((c) => c.field).take(4).join(', ')}'
            : actionTitle);

    return AuditLogEntry(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      actorName: actorName,
      actorRole: role,
      module: auditModuleFromService(service),
      action: normAction,
      entityType: entityType,
      entityName: entityName,
      recordUiId: recordUiId,
      customerName: customerName,
      paymentSummary: paymentSummary,
      isSalesEvent: isSalesEvent,
      actionTitle: actionTitle,
      summary: computedSummary,
      timestamp: DateTime.tryParse(
            (json['created_at'] ?? json['timestamp'] ?? '').toString(),
          ) ??
          DateTime.now(),
      diffs: changes,
      detailLines: detailLines,
    );
  }
}
