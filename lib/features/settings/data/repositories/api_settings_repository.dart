import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../employees/data/models/employee_model.dart';
import '../../../employees/data/repositories/employee_repository.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../mappers/settings_dto_mapper.dart';
import '../models/settings_model.dart';
import 'settings_repository.dart';

/// Live API implementation of [ISettingsRepository] backed by:
/// - `Hyperlocal-ShopEmp-Service` (`/shops/*`, `/shops/subscriptions/*`)
/// - `Hyperlocal-Utility-Service` (`/utilities/shop-id-config/*`, `/utilities/shop-categories`,
///   `/utilities/shop-units`, `/utilities/activity-logs/*`)
/// while retaining hardware-local printer & thermal receipt layout state matching React.
class ApiSettingsRepository implements ISettingsRepository {
  final ApiClient _apiClient;
  final IEmployeeRepository _employeeRepo;
  final IProductRepository _productRepo;
  final String? Function() _shopIdGetter;
  final String? Function()? _userIdGetter;

  ReceiptTemplateConfig _receiptTemplate = const ReceiptTemplateConfig();
  final List<PrinterDeviceConfig> _printers = <PrinterDeviceConfig>[];
  final Map<String, String> _categoryIdsByNameLower = <String, String>{};
  final Map<String, String> _unitIdsByNameLower = <String, String>{};
  int _nextPrinterId = 1;

  ApiSettingsRepository({
    required ApiClient apiClient,
    required IEmployeeRepository employeeRepository,
    required IProductRepository productRepository,
    required String? Function() shopIdGetter,
    String? Function()? userIdGetter,
  })  : _apiClient = apiClient,
        _employeeRepo = employeeRepository,
        _productRepo = productRepository,
        _shopIdGetter = shopIdGetter,
        _userIdGetter = userIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for settings operation.');
    }
    return shopId;
  }

  Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return Map<String, dynamic>.from(raw);
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

  @override
  Future<GstConfigSettings> getGstConfig() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(ApiEndpoints.shopById(shopId));
    final map = ApiResponseParser.extractMap(res);
    if (map == null) return const GstConfigSettings();
    return SettingsDtoMapper.gstConfigFromShop(map);
  }

  @override
  Future<GstConfigSettings> saveGstConfig(GstConfigSettings config) async {
    final normalizedGstin = config.gstin.trim().toUpperCase();
    if (config.isGstRegistered &&
        !GstConfigSettings.isValidGstin(normalizedGstin)) {
      throw ArgumentError(
        'Invalid GSTIN format. Must be 15 alphanumeric characters (e.g. 29ABCDE1234F1Z5).',
      );
    }
    if (config.legalBusinessName.trim().isEmpty) {
      throw ArgumentError('Legal business name is required.');
    }

    final shopId = _requireShopId();
    final res = await _apiClient.get(ApiEndpoints.shopById(shopId));
    final shop = ApiResponseParser.extractMap(res) ?? <String, dynamic>{};
    final bizInfos = _asMap(shop['business_infos']);
    final gstInfos = <String, dynamic>{
      'registered': config.isGstRegistered,
      if (config.isGstRegistered) 'number': normalizedGstin,
    };
    bizInfos['gst_infos'] = gstInfos;

    final addr = _asMap(shop['address']);
    if (config.stateName.trim().isNotEmpty) {
      addr['state'] = config.stateName.trim();
    }

    await _apiClient.put(
      ApiEndpoints.shops,
      data: <String, dynamic>{
        'id': shopId,
        'name': config.legalBusinessName.trim(),
        'business_infos': bizInfos,
        if (addr.isNotEmpty) 'address': addr,
      },
    );

    return config.copyWith(
      gstin: config.isGstRegistered ? normalizedGstin : '',
      legalBusinessName: config.legalBusinessName.trim(),
      stateName: config.stateName.trim(),
    );
  }

  @override
  Future<ReceiptTemplateConfig> getReceiptTemplate() async => _receiptTemplate;

  @override
  Future<ReceiptTemplateConfig> saveReceiptTemplate(
    ReceiptTemplateConfig template,
  ) async {
    _receiptTemplate = template;
    return _receiptTemplate;
  }

  @override
  Future<List<PrinterDeviceConfig>> getPrinters() async =>
      List.unmodifiable(_printers);

  @override
  Future<PrinterDeviceConfig> savePrinter(PrinterDeviceConfig printer) async {
    if (printer.name.trim().isEmpty) {
      throw ArgumentError('Printer name cannot be empty.');
    }
    if (printer.connectionType == PrinterConnectionType.network &&
        printer.addressOrIp.trim().isEmpty) {
      throw ArgumentError('IP address is required for Wi-Fi / LAN printers.');
    }
    if (printer.isDefault) {
      for (var i = 0; i < _printers.length; i++) {
        _printers[i] = _printers[i].copyWith(isDefault: false);
      }
    }
    final existingIdx = _printers.indexWhere((p) => p.id == printer.id);
    if (existingIdx != -1) {
      _printers[existingIdx] = printer.copyWith(name: printer.name.trim());
      return _printers[existingIdx];
    }
    final created = printer.copyWith(
      id: 'prt_$_nextPrinterId',
      name: printer.name.trim(),
    );
    _nextPrinterId++;
    _printers.add(created);
    return created;
  }

  @override
  Future<void> deletePrinter(String id) async {
    _printers.removeWhere((p) => p.id == id);
  }

  @override
  Future<void> setDefaultPrinter(String id) async {
    for (var i = 0; i < _printers.length; i++) {
      _printers[i] = _printers[i].copyWith(isDefault: _printers[i].id == id);
    }
  }

  @override
  Future<PrinterDeviceConfig> runTestPrint(String id) async {
    final idx = _printers.indexWhere((p) => p.id == id);
    if (idx == -1) throw StateError('Printer not found.');
    final updated = _printers[idx].copyWith(lastTestedAt: DateTime.now());
    _printers[idx] = updated;
    return updated;
  }

  @override
  Future<List<IdPrefixConfig>> getIdPrefixes() async {
    final shopId = _requireShopId();
    try {
      final res = await _apiClient.get('${ApiEndpoints.shopIdConfig}/$shopId');
      return SettingsDtoMapper.idPrefixesFromApi(
        ApiResponseParser.extractMap(res),
      );
    } catch (_) {
      return SettingsDtoMapper.idPrefixesFromApi(null);
    }
  }

  @override
  Future<List<IdPrefixConfig>> saveIdPrefixes(
    List<IdPrefixConfig> prefixes,
  ) async {
    final shopId = _requireShopId();
    await _apiClient.post(
      ApiEndpoints.shopIdConfig,
      data: SettingsDtoMapper.idPrefixesToPayload(
        shopId: shopId,
        prefixes: prefixes,
      ),
    );
    return getIdPrefixes();
  }

  @override
  Future<List<String>> getCustomCategories() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      ApiEndpoints.shopCategories,
      queryParameters: <String, dynamic>{'shop_id': shopId, 'limit': 100},
    );
    _categoryIdsByNameLower.clear();
    final names = <String>[];
    for (final row in ApiResponseParser.extractList(res)) {
      final name = (row['name'] ?? '').toString().trim();
      final id = (row['id'] ?? '').toString().trim();
      if (name.isNotEmpty) {
        names.add(name);
        if (id.isNotEmpty) {
          _categoryIdsByNameLower[name.toLowerCase()] = id;
        }
      }
    }
    return names;
  }

  @override
  Future<List<String>> addCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Category name is required.');
    final shopId = _requireShopId();
    await _apiClient.post(
      ApiEndpoints.shopCategories,
      data: <String, dynamic>{
        'shop_id': shopId,
        'name': trimmed,
        'is_active': true,
      },
    );
    return getCustomCategories();
  }

  @override
  Future<List<String>> removeCategory(String name) async {
    final shopId = _requireShopId();
    var id = _categoryIdsByNameLower[name.trim().toLowerCase()];
    if (id == null) {
      await getCustomCategories();
      id = _categoryIdsByNameLower[name.trim().toLowerCase()];
    }
    if (id != null && id.isNotEmpty) {
      await _apiClient.delete(
        ApiEndpoints.shopCategories,
        queryParameters: <String, dynamic>{'id': id, 'shop_id': shopId},
      );
    }
    return getCustomCategories();
  }

  @override
  Future<List<String>> getCustomUnits() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      ApiEndpoints.shopUnits,
      queryParameters: <String, dynamic>{'shop_id': shopId, 'limit': 100},
    );
    _unitIdsByNameLower.clear();
    final names = <String>[];
    for (final row in ApiResponseParser.extractList(res)) {
      final name = (row['name'] ?? '').toString().trim();
      final id = (row['id'] ?? '').toString().trim();
      if (name.isNotEmpty) {
        names.add(name);
        if (id.isNotEmpty) {
          _unitIdsByNameLower[name.toLowerCase()] = id;
        }
      }
    }
    return names;
  }

  @override
  Future<List<String>> addUnit(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Unit name is required.');
    final shopId = _requireShopId();
    await _apiClient.post(
      ApiEndpoints.shopUnits,
      data: <String, dynamic>{
        'shop_id': shopId,
        'name': trimmed,
        'short_name': trimmed,
        'is_active': true,
      },
    );
    return getCustomUnits();
  }

  @override
  Future<List<String>> removeUnit(String name) async {
    final shopId = _requireShopId();
    var id = _unitIdsByNameLower[name.trim().toLowerCase()];
    if (id == null) {
      await getCustomUnits();
      id = _unitIdsByNameLower[name.trim().toLowerCase()];
    }
    if (id != null && id.isNotEmpty) {
      await _apiClient.delete(
        ApiEndpoints.shopUnits,
        queryParameters: <String, dynamic>{'id': id, 'shop_id': shopId},
      );
    }
    return getCustomUnits();
  }

  @override
  Future<SubscriptionState> getSubscriptionState() async {
    final shopId = _requireShopId();
    final userId = _userIdGetter?.call()?.trim();

    Future<dynamic> safeGet(String path) async {
      try {
        return await _apiClient.get(path);
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait<dynamic>([
      safeGet('${ApiEndpoints.subscriptions}/current/$shopId'),
      safeGet('${ApiEndpoints.subscriptions}/plans'),
      safeGet('${ApiEndpoints.subscriptions}/transactions/$shopId'),
      _employeeRepo.getEmployees().catchError((_) => const <EmployeeModel>[]),
      _productRepo.getProducts().catchError((_) => const <ProductModel>[]),
      if (userId != null && userId.isNotEmpty)
        safeGet(ApiEndpoints.shopsByUser(userId))
      else
        Future<dynamic>.value(null),
    ]);

    final current = ApiResponseParser.extractMap(results[0]) ?? <String, dynamic>{};
    final plansMap = ApiResponseParser.extractMap(results[1]);
    final plansList = plansMap != null && plansMap['plans'] is List
        ? (plansMap['plans'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : ApiResponseParser.extractList(results[1]);
    final txList = ApiResponseParser.extractList(results[2]);
    final employees = results[3] as List;
    final products = results[4] as List;
    final shopsList = ApiResponseParser.extractList(results[5]);

    return SettingsDtoMapper.subscriptionStateFromApi(
      current: current,
      plans: plansList,
      transactions: txList,
      liveUsers: employees.isNotEmpty ? employees.length : null,
      liveSkus: products.isNotEmpty ? products.length : null,
      liveLocations: shopsList.isNotEmpty ? shopsList.length : 1,
    );
  }

  @override
  Future<SubscriptionState> switchPlan(
    String planId,
    SubscriptionCycle cycle,
  ) async {
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.subscriptions}/razorpay/create-order',
      data: <String, dynamic>{
        'shop_id': shopId,
        'plan_id': planId,
        'billing_cycle': SettingsDtoMapper.cycleToApi(cycle),
      },
    );
    return getSubscriptionState();
  }

  @override
  Future<SubscriptionState> toggleCancelRenewal() async {
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.subscriptions}/cancel/$shopId',
      data: const <String, dynamic>{},
    );
    return getSubscriptionState();
  }

  @override
  Future<List<AuditLogEntry>> getAuditLogs({
    AuditModule? module,
    String query = '',
  }) async {
    final shopId = _requireShopId();
    final q = query.trim();
    final res = await _apiClient.get(
      '${ApiEndpoints.activityLogs}/$shopId',
      queryParameters: <String, dynamic>{
        'limit': 50,
        'offset': 0,
        if (q.isNotEmpty) 'q': q,
      },
    );

    final mapped = ApiResponseParser.extractList(res)
        .map(SettingsDtoMapper.auditLogFromApi)
        .where((entry) {
          if (module != null && entry.module != module) return false;
          if (q.isNotEmpty) {
            final lower = q.toLowerCase();
            final haystack =
                '${entry.actorName} ${entry.actionTitle} ${entry.summary} ${entry.module.label}'
                    .toLowerCase();
            if (!haystack.contains(lower)) return false;
          }
          return true;
        })
        .toList();
    return mapped;
  }
}
