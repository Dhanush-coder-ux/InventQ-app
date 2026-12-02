import 'dart:convert';
import '../models/settings_model.dart';

/// Translates `Hyperlocal-ShopEmp-Service` (shop GST, subscriptions) and
/// `Hyperlocal-Utility-Service` (ID prefix config, categories, units, activity logs)
/// JSON responses to/from Flutter [SettingsModel] objects.
class SettingsDtoMapper {
  SettingsDtoMapper._();

  static const List<({String moduleId, String label, String defaultPrefix})>
      defaultModules = [
    (moduleId: 'purchase', label: 'Purchase', defaultPrefix: 'PUR'),
    (moduleId: 'stock_movement', label: 'Stock Movement', defaultPrefix: 'SMV'),
    (moduleId: 'inventory', label: 'Inventory Adjustment', defaultPrefix: 'INV'),
    (moduleId: 'customer', label: 'Customer', defaultPrefix: 'CUS'),
    (moduleId: 'supplier', label: 'Supplier', defaultPrefix: 'SUP'),
    (moduleId: 'employee', label: 'Employee', defaultPrefix: 'EMP'),
    (moduleId: 'order', label: 'Order', defaultPrefix: 'ORD'),
    (moduleId: 'billing', label: 'Billing', defaultPrefix: 'BIL'),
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

  static int _toInt(dynamic v, [int fallback = 0]) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? fallback;
    return fallback;
  }

  static double _toDouble(dynamic v, [double fallback = 0.0]) {
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? fallback;
    return fallback;
  }

  static GstConfigSettings gstConfigFromShop(Map<String, dynamic> shop) {
    final bizInfos = _asMap(shop['business_infos']);
    final gstInfos = _asMap(bizInfos['gst_infos']);
    final addr = _asMap(shop['address']);
    return GstConfigSettings(
      isGstRegistered: gstInfos['registered'] == true,
      gstin: (gstInfos['number'] ?? '').toString().trim().toUpperCase(),
      legalBusinessName: (shop['name'] ?? '').toString().trim(),
      stateName: (addr['state'] ?? shop['state'] ?? '').toString().trim(),
      defaultGstRate: _toDouble(gstInfos['default_gst_rate'], 18.0),
      includeGstOnInvoices: gstInfos['include_on_invoices'] != false,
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

  static ShopProfileDetails shopProfileFromApi(Map<String, dynamic> shop) {
    final bizInfos = _asMap(shop['business_infos']);
    final gstInfos = _asMap(bizInfos['gst_infos']);
    final addr = _asMap(shop['address']);
    final addInfos = _asMap(shop['additional_infos']);
    final cats = _stringList(shop['categories']);
    final latRaw = addr['latitude'];
    final lngRaw = addr['longitude'];
    final lat = latRaw is num ? latRaw.toDouble() : double.tryParse('$latRaw');
    final lng = lngRaw is num ? lngRaw.toDouble() : double.tryParse('$lngRaw');

    return ShopProfileDetails(
      id: (shop['id'] ?? shop['_id'] ?? shop['shop_id'] ?? '').toString(),
      name: (shop['name'] ?? '').toString().trim(),
      tagline: _cleanStr(shop['tagline']) ?? _cleanStr(addInfos['tagline']) ?? '',
      description: _cleanStr(shop['description']) ?? _cleanStr(addInfos['description']) ?? '',
      bannerUrl: _cleanStr(shop['banner_url']) ?? _cleanStr(addInfos['banner_url']),
      logoUrl: _cleanStr(shop['logo_url']) ?? _cleanStr(addInfos['logo_url']),
      categories: cats.isNotEmpty
          ? cats
          : [if (_cleanStr(shop['category']) != null) _cleanStr(shop['category'])!],
      fullAddress: _cleanStr(addr['full_address']) ?? '',
      zipCode: _cleanStr(addr['zip_code']) ?? '',
      landmark: _cleanStr(addr['landmark']) ?? '',
      latitude: (lat != null && lat != 0) ? lat : null,
      longitude: (lng != null && lng != 0) ? lng : null,
      mobileNumbers: _stringList(addInfos['mobile_numbers']),
      emails: _stringList(addInfos['emails']),
      website: _cleanStr(addInfos['website']) ?? '',
      isGstRegistered: gstInfos['registered'] == true,
      gstin: (gstInfos['number'] ?? '').toString().trim().toUpperCase(),
      defaultGstRate: _toDouble(gstInfos['default_gst_rate'], 18.0),
      includeGstOnInvoices: gstInfos['include_on_invoices'] != false,
      businessType: _cleanStr(bizInfos['type']) ?? 'SOLO_PROPRIETOR',
      visibleOnline: shop['visible_online'] as bool? ?? true,
      rawBusinessInfos: bizInfos,
      rawAddress: addr,
      rawAdditionalInfos: addInfos,
    );
  }

  static Map<String, dynamic> shopProfileToUpdatePayload(
    ShopProfileDetails profile,
  ) {
    final addr = Map<String, dynamic>.from(profile.rawAddress);
    if (profile.fullAddress.trim().isNotEmpty) {
      addr['full_address'] = profile.fullAddress.trim();
    }
    if (profile.zipCode.trim().isNotEmpty) {
      addr['zip_code'] = profile.zipCode.trim();
    }
    if (profile.landmark.trim().isNotEmpty) {
      addr['landmark'] = profile.landmark.trim();
    }
    if (profile.latitude != null) addr['latitude'] = profile.latitude;
    if (profile.longitude != null) addr['longitude'] = profile.longitude;

    final addInfos = Map<String, dynamic>.from(profile.rawAdditionalInfos);
    addInfos['tagline'] = profile.tagline.trim();
    addInfos['description'] = profile.description.trim();
    addInfos['mobile_numbers'] = profile.mobileNumbers;
    addInfos['emails'] = profile.emails;
    if (profile.website.trim().isNotEmpty) {
      addInfos['website'] = profile.website.trim();
    }
    if (profile.logoUrl != null && profile.logoUrl!.trim().isNotEmpty) {
      addInfos['logo_url'] = profile.logoUrl!.trim();
    } else {
      addInfos.remove('logo_url');
    }
    if (profile.bannerUrl != null && profile.bannerUrl!.trim().isNotEmpty) {
      addInfos['banner_url'] = profile.bannerUrl!.trim();
    } else {
      addInfos.remove('banner_url');
    }

    final bizInfos = Map<String, dynamic>.from(profile.rawBusinessInfos);
    bizInfos['type'] = profile.businessType;
    final gstInfos = Map<String, dynamic>.from(_asMap(bizInfos['gst_infos']));
    gstInfos['registered'] = profile.isGstRegistered;
    if (profile.isGstRegistered && profile.gstin.trim().isNotEmpty) {
      gstInfos['number'] = profile.gstin.trim().toUpperCase();
    } else if (!profile.isGstRegistered) {
      gstInfos.remove('number');
    }
    gstInfos['default_gst_rate'] = profile.defaultGstRate;
    gstInfos['include_on_invoices'] =
        profile.isGstRegistered ? profile.includeGstOnInvoices : false;
    bizInfos['gst_infos'] = gstInfos;

    return <String, dynamic>{
      'id': profile.id,
      'name': profile.name.trim(),
      'description': profile.description.trim(),
      if (profile.categories.isNotEmpty) 'categories': profile.categories,
      'logo_url': (profile.logoUrl != null && profile.logoUrl!.trim().isNotEmpty)
          ? profile.logoUrl!.trim()
          : null,
      'banner_url':
          (profile.bannerUrl != null && profile.bannerUrl!.trim().isNotEmpty)
              ? profile.bannerUrl!.trim()
              : null,
      'visible_online': profile.visibleOnline,
      'address': addr,
      'additional_infos': addInfos,
      'business_infos': bizInfos,
    };
  }

  static ShopFollower followerFromApi(Map<String, dynamic> json) {
    return ShopFollower(
      id: (json['id'] ?? json['customer_id'] ?? json['user_id'] ?? '').toString(),
      name: _cleanStr(json['name']) ??
          _cleanStr(json['customer_name']) ??
          _cleanStr(json['user_name']) ??
          'Customer',
      phone: _cleanStr(json['mobile']) ??
          _cleanStr(json['phone']) ??
          _cleanStr(json['mobile_number']) ??
          '',
      email: _cleanStr(json['email']) ?? '',
      followedAt: DateTime.tryParse((json['created_at'] ?? '').toString()),
    );
  }

  static CatalogCategoryItem categoryItemFromApi(Map<String, dynamic> json) {
    return CatalogCategoryItem(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      isDefault: json['is_default'] == true,
      usageCount: _toInt(json['usage_count'] ?? json['product_count'], 0),
    );
  }

  static CatalogUnitItem unitItemFromApi(Map<String, dynamic> json) {
    final rawSub = json['sub_units'];
    final subs = rawSub is List
        ? rawSub
            .whereType<Map>()
            .map((e) => CatalogUnitSubUnit.fromJson(Map<String, dynamic>.from(e)))
            .where((u) => u.name.trim().isNotEmpty)
            .toList()
        : const <CatalogUnitSubUnit>[];
    return CatalogUnitItem(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString().trim(),
      shortName: (json['short_name'] ?? json['name'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      subUnits: subs,
      isDefault: json['is_default'] == true,
      usageCount: _toInt(json['usage_count'] ?? json['product_count'], 0),
    );
  }

  static CustomFieldDefinition customFieldFromApi(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final opts = rawOpts is List
        ? rawOpts.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : (rawOpts is String && rawOpts.trim().isNotEmpty
            ? rawOpts.split(',').map((e) => e.trim()).where((s) => s.isNotEmpty).toList()
            : const <String>[]);
    final rawType = (json['type'] ?? json['field_type'] ?? 'text')
        .toString()
        .trim()
        .toLowerCase();
    final normType = rawType == 'dropdown' ? 'select' : rawType;
    return CustomFieldDefinition(
      id: (json['id'] ?? json['field_id'] ?? json['_id'] ?? '').toString(),
      fieldName: (json['field_name'] ?? json['name'] ?? '').toString().trim(),
      labelName: (json['label_name'] ?? json['label'] ?? json['field_name'] ?? '')
          .toString()
          .trim(),
      type: normType.isEmpty ? 'text' : normType,
      categoryId: _cleanStr(json['category_id']),
      required: json['required'] == true || json['is_required'] == true,
      visibleOnline: json['visible_online'] != false,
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
      tagline: 'Online digital storefront & local pickup orders',
      monthlyPrice: 399,
      annualPrice: 3990,
      biennialPrice: 7180,
      maxUsers: 1,
      maxLocations: 1,
      maxSkus: 500,
      maxDigitalStores: 1,
      features: [
        '1 Store Location & 1 Team Member',
        'Up to 500 SKUs · 1 Digital Store',
        'Online orders & store QR link',
      ],
    ),
    SubscriptionPlanItem(
      id: 'basic',
      name: 'Basic',
      tagline: 'Core POS billing, inventory & digital store',
      monthlyPrice: 699,
      annualPrice: 3500,
      biennialPrice: 5999,
      maxUsers: 2,
      maxLocations: 1,
      maxSkus: 500,
      maxDigitalStores: 1,
      badge: 'MOST POPULAR',
      features: [
        '2 Team Members · 1 Store · 500 SKUs',
        'POS Billing, GST Invoices & Returns',
        'Free Verified Badge on Annual / 2-Year',
      ],
    ),
    SubscriptionPlanItem(
      id: 'pro',
      name: 'Pro',
      tagline: 'Multi-location ERP with staff RBAC & purchases',
      monthlyPrice: 1499,
      annualPrice: 7990,
      biennialPrice: 14380,
      maxUsers: 4,
      maxLocations: 2,
      maxSkus: 1000,
      maxDigitalStores: 2,
      features: [
        '4 Team Members · 2 Stores · 1,000 SKUs',
        '2 Digital Storefronts · Full GRN & Purchases',
        'Thermal LAN & Bluetooth receipt printing',
      ],
    ),
  ];

  static const List<SubscriptionAddonItem> reactAddonsCatalog = [
    SubscriptionAddonItem(
      id: 'extra_store',
      name: 'Extra Store / Location',
      description: 'Add another retail branch or warehouse location',
      price: 599,
      billingCycle: 'monthly',
    ),
    SubscriptionAddonItem(
      id: 'extra_user',
      name: 'Extra Team Member',
      description: 'Add an additional cashier or manager login',
      price: 199,
      billingCycle: 'monthly',
    ),
    SubscriptionAddonItem(
      id: 'sku_expansion',
      name: 'SKU Expansion (+500 SKUs)',
      description: 'Expand active product catalog capacity',
      price: 299,
      billingCycle: 'monthly',
    ),
    SubscriptionAddonItem(
      id: 'verified_badge',
      name: 'Verified Business Badge',
      description: 'Display trust badge on Digital Storefront (Free with Basic Annual)',
      price: 699,
      billingCycle: 'year',
      maxQuantity: 1,
    ),
  ];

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
      label: 'Go to POS Billing',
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
      label: 'New POS Bill',
      description: 'Start a fresh POS billing session',
      defaultKey: 'ctrl+n',
      currentKey: 'ctrl+n',
      category: ShortcutCategory.billing,
      route: '/pos',
    ),
    KeyboardShortcutItem(
      id: 'bill_complete',
      label: 'Complete Payment & Checkout',
      description: 'Confirm and finalize active POS bill',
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
      label: 'Focus POS Item Search',
      description: 'Jump to barcode / product search bar in POS',
      defaultKey: 'f2',
      currentKey: 'f2',
      category: ShortcutCategory.billing,
      allowInInputs: true,
    ),
    KeyboardShortcutItem(
      id: 'bill_attach_customer',
      label: 'Attach Customer in POS',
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
      label: 'Clean POS Mode',
      description: 'Open distraction-free POS billing screen',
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

  static List<IdPrefixConfig> idPrefixesFromApi(Map<String, dynamic>? raw) {
    final config = _asMap(raw?['config'] ?? raw);
    return defaultModules.map((m) {
      final mod = _asMap(config[m.moduleId]);
      final rawPrefix = mod['prefix']?.toString().trim();
      final startFrom = _toInt(mod['start_from'], 1);
      return IdPrefixConfig(
        moduleId: m.moduleId,
        label: m.label,
        prefix: (rawPrefix != null && rawPrefix.isNotEmpty)
            ? rawPrefix.toUpperCase()
            : m.defaultPrefix,
        startFrom: startFrom < 1 ? 1 : startFrom,
      );
    }).toList();
  }

  static Map<String, dynamic> idPrefixesToPayload({
    required String shopId,
    required List<IdPrefixConfig> prefixes,
  }) {
    final configMap = <String, dynamic>{};
    for (final p in prefixes) {
      configMap[p.moduleId] = <String, dynamic>{
        'prefix': p.prefix.trim().toUpperCase(),
        'start_from': p.startFrom < 1 ? 1 : p.startFrom,
      };
    }
    return <String, dynamic>{
      'shop_id': shopId,
      'config': configMap,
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
        return SubscriptionStatus.trialing;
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
        ? (json['included_features'] as List).map((e) => e.toString()).toList()
        : const <String>[];
    final monthly = _toDouble(json['monthly_price'], 0);
    final annual = _toDouble(json['annual_price'], monthly * 10);
    final biennial = _toDouble(json['biennial_price'], annual * 1.8);

    return SubscriptionPlanItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      tagline: (json['description'] ?? '').toString(),
      monthlyPrice: monthly,
      annualPrice: annual,
      biennialPrice: biennial,
      maxUsers: _toInt(limits['max_users'], 1),
      maxLocations: _toInt(limits['max_locations'], 1),
      maxSkus: _toInt(limits['max_skus'], 250),
      maxDigitalStores: _toInt(limits['max_digital_stores'], 1),
      badge: json['badge']?.toString(),
      features: features,
    );
  }

  static SubscriptionTransaction transactionFromApi(Map<String, dynamic> json) {
    final id = (json['id'] ?? json['razorpay_order_id'] ?? '').toString();
    return SubscriptionTransaction(
      id: id,
      receiptNo: (json['receipt_no'] ?? json['invoice_number'] ?? id).toString(),
      planName: (json['plan_name'] ?? json['plan_id'] ?? 'Subscription').toString(),
      cycle: cycleFromApi(json['billing_cycle']?.toString()),
      amount: _toDouble(json['amount'], 0),
      status: (json['status'] ?? 'PAID').toString().toUpperCase(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  static SubscriptionState subscriptionStateFromApi({
    required Map<String, dynamic> current,
    required List<Map<String, dynamic>> plans,
    required List<Map<String, dynamic>> transactions,
    int? liveUsers,
    int? liveSkus,
    int? liveLocations,
  }) {
    final limits = _asMap(current['limits']);
    final usage = _asMap(current['usage']);
    final resolvedPlans = plans.isNotEmpty
        ? plans.map(planFromApi).toList()
        : reactFallbackPlans;

    final rawAddons = _asList(current['addons'] ?? current['active_addons']);
    final activeAddons = <String, int>{};
    for (final a in rawAddons) {
      final aid = (a['addon_id'] ?? a['id'] ?? '').toString().trim();
      final qty = _toInt(a['quantity'], 0);
      if (aid.isNotEmpty && qty > 0) activeAddons[aid] = qty;
    }

    return SubscriptionState(
      activePlanId: (current['plan_id'] ?? 'basic').toString(),
      planName: (current['plan_name'] ?? 'Standard Plan').toString(),
      status: subscriptionStatusFromApi(current['status']?.toString()),
      cycle: cycleFromApi(current['billing_cycle']?.toString()),
      nextBillingDate: DateTime.tryParse(
            (current['current_period_end'] ?? current['trial_ends_at'] ?? '')
                .toString(),
          ) ??
          DateTime.now().add(const Duration(days: 30)),
      cancelAtPeriodEnd: current['cancel_at_period_end'] == true,
      trialAvailable: current['trial_available'] == true ||
          current['has_subscription'] == false,
      usage: PlanUsageMetrics(
        currentUsers: liveUsers ?? _toInt(usage['current_users'], 0),
        maxUsers: _toInt(limits['max_users'], 1),
        currentLocations: liveLocations ?? _toInt(usage['current_locations'], 1),
        maxLocations: _toInt(limits['max_locations'], 1),
        currentSkus: liveSkus ?? _toInt(usage['current_skus'], 0),
        maxSkus: _toInt(limits['max_skus'], 250),
        currentDigitalStores: _toInt(usage['current_digital_stores'], 1),
        maxDigitalStores: _toInt(limits['max_digital_stores'], 1),
      ),
      availablePlans: resolvedPlans,
      availableAddons: reactAddonsCatalog,
      activeAddons: activeAddons,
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

  static AuditLogEntry auditLogFromApi(
    Map<String, dynamic> json, {
    Map<String, String> idLookup = const {},
  }) {
    final actorName = (json['user_name'] ?? '').toString().trim();
    final isSystem = actorName.isEmpty || actorName.toLowerCase() == 'system';
    final rawRole = (json['user_role'] ?? '').toString().trim();
    final role = isSystem
        ? 'Automated'
        : (rawRole.isNotEmpty && rawRole.toLowerCase() != 'user'
            ? rawRole[0].toUpperCase() + rawRole.substring(1)
            : 'Owner');

    dynamic rawChanges = json['changes'];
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
            final itemName = (item['name'] ?? item['product_name'] ?? 'Item').toString();
            final qty = item['quantity'] ?? item['qty'] ?? '';
            final total = item['total'] ?? item['final_inclusive'] ?? item['amount'] ?? '';
            detailLines.add('$itemName × $qty${total.toString().isNotEmpty ? ' (₹$total)' : ''}');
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
            final bVal = _cleanLiteralValue(bMap is Map ? bMap[k] : null, idLookup: idLookup);
            final aVal = _cleanLiteralValue(aMap is Map ? aMap[k] : null, idLookup: idLookup);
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

    final metadata = _asMap(json['metadata'] ?? json['meta']);
    final metaLines = _tryDecodeStructured(metadata['lines'] ?? metadata['items']);
    if (detailLines.isEmpty && metaLines is List) {
      for (final item in metaLines.whereType<Map>()) {
        final itemName = (item['name'] ?? item['product_name'] ?? 'Item').toString();
        final qty = item['quantity'] ?? item['qty'] ?? '';
        final total = item['total'] ?? item['final_inclusive'] ?? item['amount'] ?? '';
        detailLines.add('$itemName × $qty${total.toString().isNotEmpty ? ' (₹$total)' : ''}');
      }
    }

    final service = (json['service'] ?? 'SETTINGS').toString();
    final rawAction = (json['action'] ?? 'UPDATED').toString();
    final normAction = _normalizeAction(rawAction);
    final entityType = (json['entity_type'] ?? '').toString().trim();
    final rawEntityName = (json['entity_name'] ?? '').toString().trim();
    final entityName = idLookup[rawEntityName] ?? rawEntityName;
    final recordUiId = _cleanStr(json['ui_id'] ?? metadata['ui_id']);
    final customerName = _cleanStr(json['customer_name'] ?? metadata['customer_name']);
    final paymentSummary = _cleanStr(json['payment_mode'] ?? metadata['payment_mode']);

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

    final rawSummary = (json['description'] ?? '').toString().trim();
    final computedSummary = rawSummary.isNotEmpty
        ? rawSummary
        : (changes.isNotEmpty
            ? 'Updated ${changes.map((c) => c.field).take(4).join(', ')}'
            : actionTitle);

    return AuditLogEntry(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      actorName: isSystem ? 'System' : actorName,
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
