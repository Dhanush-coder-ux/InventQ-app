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
      legalBusinessName:
          (shop['name'] ?? 'Retail Business').toString().trim(),
      stateName: (addr['state'] ?? 'Karnataka').toString().trim(),
      defaultGstRate: _toDouble(gstInfos['default_gst_rate'], 18.0),
      includeGstOnInvoices: gstInfos['include_on_invoices'] != false,
    );
  }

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
      availablePlans: plans.map(planFromApi).toList(),
      transactions: transactions.map(transactionFromApi).toList(),
    );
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
    if (s.contains('CUST')) return AuditModule.customer;
    return AuditModule.settings;
  }

  static AuditLogEntry auditLogFromApi(Map<String, dynamic> json) {
    final actorName = (json['user_name'] ?? '').toString().trim();
    final isSystem = actorName.isEmpty || actorName.toLowerCase() == 'system';
    final rawRole = (json['user_role'] ?? '').toString().trim();
    final role = isSystem
        ? 'Automated'
        : (rawRole.isNotEmpty && rawRole.toLowerCase() != 'user'
            ? rawRole[0].toUpperCase() + rawRole.substring(1)
            : 'Owner');

    final changes = _asList(json['changes']).where((c) {
      final f = (c['field'] ?? '').toString().trim().toLowerCase();
      return f.isNotEmpty &&
          !const {'id', 'shop_id', 'user_id', 'cur_user_id', 'updated_at', 'created_at'}
              .contains(f);
    }).map((c) {
      return AuditFieldDiff(
        field: (c['field'] ?? '').toString(),
        beforeValue: (c['before'] ?? '—').toString(),
        afterValue: (c['after'] ?? '—').toString(),
      );
    }).toList();

    final service = (json['service'] ?? 'SETTINGS').toString();
    final action = (json['action'] ?? 'UPDATED').toString();
    final entityName = (json['entity_name'] ?? '').toString().trim();
    final actionTitle =
        entityName.isNotEmpty ? '$action · $entityName' : '$action ($service)';

    return AuditLogEntry(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      actorName: isSystem ? 'System' : actorName,
      actorRole: role,
      module: auditModuleFromService(service),
      actionTitle: actionTitle,
      summary: (json['description'] ?? '').toString(),
      timestamp: DateTime.tryParse(
            (json['created_at'] ?? json['timestamp'] ?? '').toString(),
          ) ??
          DateTime.now(),
      diffs: changes,
    );
  }
}
