import 'dart:developer' as developer;
import 'dart:io';
import 'package:dio/dio.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../employees/data/models/employee_model.dart';
import '../../../employees/data/repositories/employee_repository.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../mappers/settings_dto_mapper.dart';
import '../models/settings_model.dart';
import 'printer_settings_store.dart';
import 'settings_repository.dart';

/// Live API implementation of [ISettingsRepository] backed by:
/// - `Hyperlocal-ShopEmp-Service` (`/shops/*`, `/shops/subscriptions/*`)
/// - `Hyperlocal-Utility-Service` (`/utilities/shop-id-config/*`, `/utilities/shop-categories`,
///   `/utilities/shop-units`, `/utilities/activity-logs/*`)
/// while persisting printer & receipt layout settings per shop locally.
class ApiSettingsRepository implements ISettingsRepository {
  final ApiClient _apiClient;
  final IEmployeeRepository _employeeRepo;
  final IProductRepository _productRepo;
  final String? Function() _shopIdGetter;
  final String? Function()? _userIdGetter;
  final PrinterSettingsStore _printerStore;

  final Map<String, ReceiptTemplateConfig> _receiptTemplatesByShop = {};
  final Map<String, List<PrinterDeviceConfig>> _printersByShop = {};
  final Map<String, Map<String, String>> _categoryIdsByShop = {};
  final Map<String, Map<String, String>> _unitIdsByShop = {};
  final Set<String> _verifiedOrderKeys = <String>{};
  final Set<String> _inFlightOrderKeys = <String>{};
  int _nextPrinterId = 1;

  ApiSettingsRepository({
    required ApiClient apiClient,
    required IEmployeeRepository employeeRepository,
    required IProductRepository productRepository,
    required String? Function() shopIdGetter,
    String? Function()? userIdGetter,
    PrinterSettingsStore? printerStore,
  })  : _apiClient = apiClient,
        _employeeRepo = employeeRepository,
        _productRepo = productRepository,
        _shopIdGetter = shopIdGetter,
        _userIdGetter = userIdGetter,
        _printerStore = printerStore ?? PrinterSettingsStore();

  String _activeShopKey() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') return 'default';
    return shopId;
  }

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
    final gstInfos = _asMap(bizInfos['gst_infos']);
    gstInfos['registered'] = config.isGstRegistered;
    if (config.isGstRegistered) {
      gstInfos['number'] = normalizedGstin;
    } else {
      gstInfos.remove('number');
    }
    gstInfos['default_gst_rate'] = config.defaultGstRate;
    gstInfos['include_on_invoices'] =
        config.isGstRegistered ? config.includeGstOnInvoices : false;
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
  Future<ReceiptTemplateConfig> getReceiptTemplate() async {
    final shopKey = _activeShopKey();
    final stored = await _printerStore.loadReceiptTemplate(shopKey);
    if (stored != null) {
      _receiptTemplatesByShop[shopKey] = stored;
      return stored;
    }
    return _receiptTemplatesByShop[shopKey] ?? const ReceiptTemplateConfig();
  }

  @override
  Future<ReceiptTemplateConfig> saveReceiptTemplate(
    ReceiptTemplateConfig template,
  ) async {
    final shopKey = _activeShopKey();
    _receiptTemplatesByShop[shopKey] = template;
    await _printerStore.saveReceiptTemplate(shopKey, template);
    return template;
  }

  Future<List<PrinterDeviceConfig>> _loadShopPrinters(String shopKey) async {
    final stored = await _printerStore.loadPrinters(shopKey);
    if (stored != null) {
      _printersByShop[shopKey] = List<PrinterDeviceConfig>.from(stored);
    }
    return _printersByShop.putIfAbsent(shopKey, () => <PrinterDeviceConfig>[]);
  }

  @override
  Future<List<PrinterDeviceConfig>> getPrinters() async {
    final list = await _loadShopPrinters(_activeShopKey());
    return List.unmodifiable(list);
  }

  @override
  Future<PrinterDeviceConfig> savePrinter(PrinterDeviceConfig printer) async {
    if (printer.name.trim().isEmpty) {
      throw ArgumentError('Printer name cannot be empty.');
    }
    if (printer.connectionType == PrinterConnectionType.network &&
        printer.addressOrIp.trim().isEmpty) {
      throw ArgumentError('IP address is required for Wi-Fi / LAN printers.');
    }
    final shopKey = _activeShopKey();
    final list = await _loadShopPrinters(shopKey);

    if (printer.isDefault) {
      for (var i = 0; i < list.length; i++) {
        list[i] = list[i].copyWith(isDefault: false);
      }
    }
    final existingIdx = list.indexWhere((p) => p.id == printer.id);
    late final PrinterDeviceConfig saved;
    if (existingIdx != -1) {
      saved = printer.copyWith(name: printer.name.trim());
      list[existingIdx] = saved;
    } else {
      saved = printer.copyWith(
        id: 'prt_$_nextPrinterId',
        name: printer.name.trim(),
      );
      _nextPrinterId++;
      list.add(saved);
    }
    await _printerStore.savePrinters(shopKey, list);
    return saved;
  }

  @override
  Future<void> deletePrinter(String id) async {
    final shopKey = _activeShopKey();
    final list = await _loadShopPrinters(shopKey);
    list.removeWhere((p) => p.id == id);
    await _printerStore.savePrinters(shopKey, list);
  }

  @override
  Future<void> setDefaultPrinter(String id) async {
    final shopKey = _activeShopKey();
    final list = await _loadShopPrinters(shopKey);
    for (var i = 0; i < list.length; i++) {
      list[i] = list[i].copyWith(isDefault: list[i].id == id);
    }
    await _printerStore.savePrinters(shopKey, list);
  }

  @override
  Future<PrinterDeviceConfig> runTestPrint(String id) async {
    final shopKey = _activeShopKey();
    final list = await _loadShopPrinters(shopKey);
    final idx = list.indexWhere((p) => p.id == id);
    if (idx == -1) throw StateError('Printer not found.');
    final updated = list[idx].copyWith(lastTestedAt: DateTime.now());
    list[idx] = updated;
    await _printerStore.savePrinters(shopKey, list);
    return updated;
  }

  @override
  Future<ShopProfileDetails> getShopProfile() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(ApiEndpoints.shopById(shopId));
    final map = ApiResponseParser.extractMap(res);
    if (map == null) throw StateError('Shop profile not found.');
    return SettingsDtoMapper.shopProfileFromApi(map);
  }

  @override
  Future<ShopProfileDetails> updateShopProfile(
    ShopProfileDetails profile, {
    List<String>? syncCategories,
  }) async {
    if (profile.name.trim().isEmpty) {
      throw ArgumentError('Shop display name is required.');
    }
    final shopId = _requireShopId();
    final effectiveProfile = profile.id.trim().isEmpty
        ? ShopProfileDetails(
            id: shopId,
            name: profile.name,
            tagline: profile.tagline,
            description: profile.description,
            bannerUrl: profile.bannerUrl,
            logoUrl: profile.logoUrl,
            categories: syncCategories ?? profile.categories,
            fullAddress: profile.fullAddress,
            zipCode: profile.zipCode,
            landmark: profile.landmark,
            latitude: profile.latitude,
            longitude: profile.longitude,
            mobileNumbers: profile.mobileNumbers,
            emails: profile.emails,
            website: profile.website,
            isGstRegistered: profile.isGstRegistered,
            gstin: profile.gstin,
            defaultGstRate: profile.defaultGstRate,
            includeGstOnInvoices: profile.includeGstOnInvoices,
            businessType: profile.businessType,
            visibleOnline: profile.visibleOnline,
            rawBusinessInfos: profile.rawBusinessInfos,
            rawAddress: profile.rawAddress,
            rawAdditionalInfos: profile.rawAdditionalInfos,
          )
        : profile.copyWith(categories: syncCategories ?? profile.categories);

    await _apiClient.put(
      ApiEndpoints.shops,
      data: SettingsDtoMapper.shopProfileToUpdatePayload(effectiveProfile),
    );
    if (syncCategories != null) {
      try {
        await _apiClient.post(
          ApiEndpoints.shopCategoriesSync(shopId),
          data: <String, dynamic>{'categories': syncCategories},
        );
      } catch (_) {}
    }
    return getShopProfile();
  }

  @override
  Future<String> uploadShopImage(
    String filePath, {
    required String imageType,
  }) async {
    final cleanPath = filePath.trim();
    if (cleanPath.isEmpty) throw ArgumentError('Select an image file first.');
    final shopId = _requireShopId();
    final userId = _userIdGetter?.call()?.trim() ?? '';
    final formData = FormData.fromMap(<String, dynamic>{
      'files': await ApiClient.multipartFileFromPath(cleanPath),
      'shop_id': shopId,
      'image_type': imageType,
      if (userId.isNotEmpty) 'user_id': userId,
    });
    final res = await _apiClient.postMultipart(
      ApiEndpoints.shopsUploadImages,
      formData: formData,
    );
    final map = ApiResponseParser.extractMap(res);
    final url = (map?['url'] ??
            map?['image_url'] ??
            map?['banner_url'] ??
            map?['logo_url'])
        ?.toString()
        .trim();
    if (url == null || url.isEmpty) {
      throw StateError('Image upload did not return a hosted URL.');
    }
    return url;
  }

  @override
  Future<List<ShopFollower>> getShopFollowers() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(ApiEndpoints.shopFollowers(shopId));
    return ApiResponseParser.extractList(res)
        .map(SettingsDtoMapper.followerFromApi)
        .toList();
  }

  @override
  Future<String> requestShopDeletion() async {
    final shopId = _requireShopId();
    final res = await _apiClient.post(
      ApiEndpoints.shopRequestDeletion(shopId),
      data: const <String, dynamic>{},
    );
    final map = ApiResponseParser.extractMap(res);
    return (map?['masked_email'] ?? 'your registered owner email')
        .toString()
        .trim();
  }

  @override
  Future<void> confirmShopDeletion({
    required String otp,
    String? reason,
  }) async {
    final digits = otp.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 6) {
      throw ArgumentError('Please enter the complete 6-digit verification code.');
    }
    final shopId = _requireShopId();
    await _apiClient.post(
      ApiEndpoints.shopConfirmDeletion(shopId),
      data: <String, dynamic>{
        'otp': digits,
        'reason': reason?.trim().isNotEmpty == true
            ? reason!.trim()
            : 'Owner requested shop deletion',
      },
    );
  }

  @override
  Future<InvoiceTemplateSettingsData> getInvoiceTemplateSettings() async {
    final shopKey = _activeShopKey();
    return (await _printerStore.loadInvoiceTemplate(shopKey)) ??
        const InvoiceTemplateSettingsData();
  }

  @override
  Future<InvoiceTemplateSettingsData> saveInvoiceTemplateSettings(
    InvoiceTemplateSettingsData config,
  ) async {
    if (config.showUpiQr &&
        !InvoiceTemplateSettingsData.isValidUpi(config.upiId)) {
      throw ArgumentError('Enter a valid UPI ID (e.g. store@okicici).');
    }
    final shopKey = _activeShopKey();
    await _printerStore.saveInvoiceTemplate(shopKey, config);
    return config;
  }

  @override
  Future<({bool success, String message})> pingNetworkPrinter({
    required String host,
    required int port,
  }) async {
    final cleanHost = host.trim();
    if (cleanHost.isEmpty) {
      return (success: false, message: 'Host or IP address is required.');
    }
    try {
      final res = await _apiClient.post(
        ApiEndpoints.printerNetworkPing,
        data: <String, dynamic>{
          'host': cleanHost,
          'port': port,
          'timeout': 3.5,
        },
      );
      final map = ApiResponseParser.extractMap(res);
      if (map != null && map.containsKey('success')) {
        return (
          success: map['success'] == true,
          message: (map['message'] ?? 'Network ping completed.').toString(),
        );
      }
    } catch (_) {
      // Fallback to direct TCP socket check from mobile device on local LAN.
    }
    try {
      final sock = await Socket.connect(
        cleanHost,
        port,
        timeout: const Duration(seconds: 3),
      );
      await sock.close();
      return (
        success: true,
        message: 'Network printer at $cleanHost:$port is reachable.',
      );
    } catch (e) {
      return (
        success: false,
        message: 'Could not reach $cleanHost:$port ($e).',
      );
    }
  }

  static const int maxCustomFieldsPageLimit = 100;
  static const int defaultCustomFieldsPageSize = 50;

  @override
  Future<List<CustomFieldDefinition>> getCustomFields(
    CustomFieldScope scope, {
    String? categoryId,
    String search = '',
    String? fieldType,
  }) async {
    final shopId = _requireShopId();
    final endpoint = _customFieldEndpoint(scope);
    final trimmedSearch = search.trim();
    final int safeLimit = defaultCustomFieldsPageSize.clamp(
      1,
      maxCustomFieldsPageLimit,
    );

    final collected = <CustomFieldDefinition>[];
    final seenKeys = <String>{};

    try {
      if (scope == CustomFieldScope.product) {
        const maxPagesGuard = 100;
        for (var page = 1; page <= maxPagesGuard; page++) {
          final query = <String, dynamic>{
            'page': page,
            'limit': safeLimit,
            if (categoryId != null && categoryId != 'ALL')
              'category_id': categoryId,
            if (trimmedSearch.isNotEmpty) 'search': trimmedSearch,
            if (fieldType != null && fieldType != 'ALL')
              'field_type': fieldType,
          };
          final res = await _apiClient.get(
            '$endpoint/$shopId',
            queryParameters: query,
          );
          final rawMap = ApiResponseParser.extractMap(res);
          final isPaginatedEnvelope =
              rawMap != null && rawMap['items'] is List;
          final rawList = isPaginatedEnvelope
              ? (rawMap['items'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
              : ApiResponseParser.extractList(res);

          for (final item in rawList) {
            final def = SettingsDtoMapper.customFieldFromApi(item);
            final key = def.id.isNotEmpty
                ? def.id
                : '${scope.name}:${def.fieldName}';
            if (seenKeys.add(key)) {
              collected.add(def);
            }
          }

          if (!isPaginatedEnvelope || rawList.isEmpty) {
            break;
          }

          final totalPages = _asPositiveInt(rawMap['total_pages']);
          final total = _asPositiveInt(rawMap['total']);
          if (totalPages > 0 && page >= totalPages) {
            break;
          }
          if (total > 0 && collected.length >= total) {
            break;
          }
          if (totalPages == 0 && total == 0 && rawList.length < safeLimit) {
            break;
          }
        }
      } else {
        final res = await _apiClient.get('$endpoint/$shopId');
        for (final item in ApiResponseParser.extractList(res)) {
          final def = SettingsDtoMapper.customFieldFromApi(item);
          final key = def.id.isNotEmpty
              ? def.id
              : '${scope.name}:${def.fieldName}';
          if (seenKeys.add(key)) {
            collected.add(def);
          }
        }
      }
    } catch (e, st) {
      developer.log(
        'Failed fetching custom fields for scope=${scope.name}, shop=$shopId',
        name: 'ApiSettingsRepository',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }

    final q = trimmedSearch.toLowerCase();
    return collected.where((f) {
      if (categoryId == 'global' && f.categoryId != null) return false;
      if (categoryId != null &&
          categoryId != 'ALL' &&
          categoryId != 'global' &&
          f.categoryId != categoryId) {
        return false;
      }
      if (fieldType != null && fieldType != 'ALL' && f.type != fieldType) {
        return false;
      }
      if (q.isNotEmpty &&
          !f.labelName.toLowerCase().contains(q) &&
          !f.fieldName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }

  int _asPositiveInt(dynamic raw) {
    if (raw is int) return raw > 0 ? raw : 0;
    if (raw is num) {
      final v = raw.toInt();
      return v > 0 ? v : 0;
    }
    if (raw is String) {
      final v = int.tryParse(raw.trim()) ?? 0;
      return v > 0 ? v : 0;
    }
    return 0;
  }

  String _customFieldEndpoint(CustomFieldScope scope) {
    switch (scope) {
      case CustomFieldScope.product:
        return ApiEndpoints.inventoryCustomFields;
      case CustomFieldScope.purchase:
        return ApiEndpoints.purchaseCustomFields;
      case CustomFieldScope.supplier:
        return ApiEndpoints.supplierCustomFields;
      case CustomFieldScope.customer:
        return ApiEndpoints.customerCustomFields;
    }
  }

  @override
  Future<CustomFieldDefinition> createCustomField(
    CustomFieldScope scope,
    CustomFieldDefinition field,
  ) async {
    if (field.labelName.trim().isEmpty) {
      throw ArgumentError('Field label is required.');
    }
    if (field.type == 'select' && field.options.isEmpty) {
      throw ArgumentError('Provide options for select dropdown fields.');
    }
    final shopId = _requireShopId();
    final endpoint = _customFieldEndpoint(scope);
    final slug = field.fieldName.trim().isEmpty
        ? CustomFieldDefinition.toSnakeCase(field.labelName)
        : field.fieldName.trim();
    final existing = await getCustomFields(scope);
    if (existing.any(
      (f) =>
          f.labelName.trim().toLowerCase() == field.labelName.trim().toLowerCase() ||
          f.fieldName.trim().toLowerCase() == slug.toLowerCase(),
    )) {
      throw ArgumentError(
        'Custom field "${field.labelName.trim()}" ($slug) already exists in ${scope.label}.',
      );
    }
    final fieldPayload = <String, dynamic>{
      'field_name': slug,
      'label_name': field.labelName.trim(),
      'type': field.type,
      if (field.categoryId != null && field.categoryId!.isNotEmpty)
        'category_id': field.categoryId,
      'required': field.required,
      'visible_online': field.visibleOnline,
      if (field.options.isNotEmpty) 'options': field.options,
      if (field.defaultValue.trim().isNotEmpty)
        'default_value': field.defaultValue.trim(),
    };
    final res = await _apiClient.post(
      endpoint,
      data: <String, dynamic>{
        'shop_id': shopId,
        'field_infos': [fieldPayload],
      },
    );
    final map = ApiResponseParser.extractMap(res);
    if (map != null && (map['id'] != null || map['field_id'] != null)) {
      return SettingsDtoMapper.customFieldFromApi(map);
    }
    return field.copyWith(id: slug, fieldName: slug);
  }

  @override
  Future<CustomFieldDefinition> updateCustomField(
    CustomFieldScope scope,
    CustomFieldDefinition field,
  ) async {
    final shopId = _requireShopId();
    final endpoint = _customFieldEndpoint(scope);
    await _apiClient.put(
      endpoint,
      data: <String, dynamic>{
        'field_id': field.id,
        'shop_id': shopId,
        'label_name': field.labelName.trim(),
        if (!field.isInUse) 'type': field.type,
        if (field.categoryId != null) 'category_id': field.categoryId,
        'required': field.required,
        'visible_online': field.visibleOnline,
        if (field.options.isNotEmpty) 'options': field.options,
        'default_value': field.defaultValue.trim(),
      },
    );
    return field;
  }

  @override
  Future<void> deleteCustomField(CustomFieldScope scope, String fieldId) async {
    final shopId = _requireShopId();
    final endpoint = _customFieldEndpoint(scope);
    await _apiClient.delete('$endpoint/$shopId/$fieldId');
  }

  @override
  Future<bool> getKeyboardShortcutsEnabled() async {
    return (await _printerStore.loadShortcutsEnabled()) ?? true;
  }

  @override
  Future<void> setKeyboardShortcutsEnabled(bool enabled) async {
    await _printerStore.saveShortcutsEnabled(enabled);
  }

  @override
  Future<List<KeyboardShortcutItem>> getKeyboardShortcuts() async {
    final overrides = await _printerStore.loadShortcutOverrides();
    return SettingsDtoMapper.defaultKeyboardShortcuts
        .map((s) => overrides.containsKey(s.id) && overrides[s.id]!.isNotEmpty
            ? s.copyWith(currentKey: overrides[s.id])
            : s)
        .toList(growable: false);
  }

  @override
  Future<List<KeyboardShortcutItem>> updateShortcutKey(
    String id,
    String combo,
  ) async {
    final trimmed = combo.trim().toLowerCase();
    if (trimmed.isEmpty) throw ArgumentError('Shortcut key cannot be empty.');
    final all = await getKeyboardShortcuts();
    final conflict = all.where(
      (s) => s.id != id && s.currentKey.trim().toLowerCase() == trimmed,
    );
    if (conflict.isNotEmpty) {
      throw ArgumentError(
        'Key combination "$trimmed" conflicts with "${conflict.first.label}".',
      );
    }
    final current = Map<String, String>.from(
      await _printerStore.loadShortcutOverrides(),
    );
    current[id] = trimmed;
    await _printerStore.saveShortcutOverrides(current);
    return getKeyboardShortcuts();
  }

  @override
  Future<List<KeyboardShortcutItem>> resetAllShortcuts() async {
    await _printerStore.saveShortcutOverrides(const {});
    return getKeyboardShortcuts();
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
    final shopCats = _categoryIdsByShop[shopId] = <String, String>{};
    final names = <String>[];
    for (final row in ApiResponseParser.extractList(res)) {
      final name = (row['name'] ?? '').toString().trim();
      final id = (row['id'] ?? '').toString().trim();
      if (name.isNotEmpty) {
        names.add(name);
        if (id.isNotEmpty) {
          shopCats[name.toLowerCase()] = id;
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
    final key = name.trim().toLowerCase();
    var id = _categoryIdsByShop[shopId]?[key];
    if (id == null) {
      await getCustomCategories();
      id = _categoryIdsByShop[shopId]?[key];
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
  Future<List<CatalogCategoryItem>> getCategoryItems() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      ApiEndpoints.shopCategories,
      queryParameters: <String, dynamic>{'shop_id': shopId, 'limit': 100},
    );
    final shopCats = _categoryIdsByShop[shopId] = <String, String>{};
    final items = <CatalogCategoryItem>[];
    for (final row in ApiResponseParser.extractList(res)) {
      final item = SettingsDtoMapper.categoryItemFromApi(row);
      if (item.name.isNotEmpty) {
        items.add(item);
        if (item.id.isNotEmpty) {
          shopCats[item.name.toLowerCase()] = item.id;
        }
      }
    }
    return items;
  }

  @override
  Future<List<CatalogCategoryItem>> createCategoryItem({
    required String name,
    String? description,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Category name is required.');
    final existing = await getCategoryItems();
    if (existing.any((c) => c.name.toLowerCase() == trimmed.toLowerCase())) {
      throw ArgumentError('Category "$trimmed" already exists.');
    }
    final shopId = _requireShopId();
    await _apiClient.post(
      ApiEndpoints.shopCategories,
      data: <String, dynamic>{
        'shop_id': shopId,
        'name': trimmed,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'is_active': true,
      },
    );
    return getCategoryItems();
  }

  @override
  Future<List<CatalogCategoryItem>> updateCategoryItem({
    required String id,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Category name is required.');
    final existing = await getCategoryItems();
    if (existing.any(
      (c) => c.id != id && c.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      throw ArgumentError('Category "$trimmed" already exists.');
    }
    final shopId = _requireShopId();
    await _apiClient.put(
      ApiEndpoints.shopCategories,
      data: <String, dynamic>{
        'id': id,
        'shop_id': shopId,
        'name': trimmed,
      },
    );
    return getCategoryItems();
  }

  @override
  Future<List<CatalogCategoryItem>> deleteCategoryItem(String id) async {
    final shopId = _requireShopId();
    try {
      await _apiClient.delete(
        ApiEndpoints.shopCategories,
        queryParameters: <String, dynamic>{'id': id, 'shop_id': shopId},
      );
      return getCategoryItems();
    } catch (e) {
      final msg = e.toString();
      if (msg.toLowerCase().contains('use') ||
          msg.toLowerCase().contains('product') ||
          msg.toLowerCase().contains('assigned') ||
          msg.contains('409') ||
          msg.contains('400')) {
        throw StateError(
          'Cannot delete this category while products are still assigned to it.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<List<String>> getPredefinedShopCategories() async {
    try {
      final res = await _apiClient.get(ApiEndpoints.predefinedShopCategories);
      final list = ApiResponseParser.extractList(res);
      if (list.isNotEmpty) {
        return list
            .map((e) => (e['name'] ?? e['label'] ?? '').toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
      if (res is Map && res['data'] is List) {
        return (res['data'] as List)
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [
      'Electronics & Mobiles',
      'Groceries & Supermart',
      'Pharmacy & Wellness',
      'Fashion & Apparel',
      'Hardware & Electrical',
      'Stationery & Books',
      'Bakery & Dairy',
      'Home & Kitchen',
    ];
  }

  @override
  Future<List<CatalogUnitItem>> getUnitItems() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      ApiEndpoints.shopUnits,
      queryParameters: <String, dynamic>{'shop_id': shopId, 'limit': 100},
    );
    final shopUnits = _unitIdsByShop[shopId] = <String, String>{};
    final items = <CatalogUnitItem>[];
    for (final row in ApiResponseParser.extractList(res)) {
      final item = SettingsDtoMapper.unitItemFromApi(row);
      if (item.name.isNotEmpty) {
        items.add(item);
        if (item.id.isNotEmpty) {
          shopUnits[item.name.toLowerCase()] = item.id;
        }
      }
    }
    return items;
  }

  @override
  Future<List<CatalogUnitItem>> createUnitItem({
    required String name,
    required String shortName,
    String? description,
    List<CatalogUnitSubUnit> subUnits = const [],
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Unit name is required.');
    final existing = await getUnitItems();
    if (existing.any((u) => u.name.toLowerCase() == trimmed.toLowerCase())) {
      throw ArgumentError('Unit "$trimmed" already exists.');
    }
    final trimmedShort = shortName.trim().isEmpty ? trimmed : shortName.trim();
    final shopId = _requireShopId();
    final validSubs = subUnits
        .where((s) => s.name.trim().isNotEmpty && s.factor > 0)
        .map((s) => s.toJson())
        .toList();
    await _apiClient.post(
      ApiEndpoints.shopUnits,
      data: <String, dynamic>{
        'shop_id': shopId,
        'name': trimmed,
        'short_name': trimmedShort,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'is_active': true,
        if (validSubs.isNotEmpty) 'sub_units': validSubs,
      },
    );
    return getUnitItems();
  }

  @override
  Future<List<CatalogUnitItem>> updateUnitItem({
    required String id,
    required String name,
    required String shortName,
    List<CatalogUnitSubUnit>? subUnits,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Unit name is required.');
    final existing = await getUnitItems();
    if (existing.any(
      (u) => u.id != id && u.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      throw ArgumentError('Unit "$trimmed" already exists.');
    }
    final trimmedShort = shortName.trim().isEmpty ? trimmed : shortName.trim();
    final shopId = _requireShopId();
    final validSubs = subUnits
        ?.where((s) => s.name.trim().isNotEmpty && s.factor > 0)
        .map((s) => s.toJson())
        .toList();
    await _apiClient.put(
      ApiEndpoints.shopUnits,
      data: <String, dynamic>{
        'id': id,
        'shop_id': shopId,
        'name': trimmed,
        'short_name': trimmedShort,
        'sub_units': ?validSubs,
      },
    );
    return getUnitItems();
  }

  @override
  Future<List<CatalogUnitItem>> deleteUnitItem(String id) async {
    final shopId = _requireShopId();
    try {
      await _apiClient.delete(
        ApiEndpoints.shopUnits,
        queryParameters: <String, dynamic>{'id': id, 'shop_id': shopId},
      );
      return getUnitItems();
    } catch (e) {
      final msg = e.toString();
      if (msg.toLowerCase().contains('use') ||
          msg.toLowerCase().contains('product') ||
          msg.toLowerCase().contains('assigned') ||
          msg.contains('409') ||
          msg.contains('400')) {
        throw StateError(
          'Cannot delete this unit while products are still using it.',
        );
      }
      rethrow;
    }
  }

  @override
  Future<List<String>> getCustomUnits() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      ApiEndpoints.shopUnits,
      queryParameters: <String, dynamic>{'shop_id': shopId, 'limit': 100},
    );
    final shopUnits = _unitIdsByShop[shopId] = <String, String>{};
    final names = <String>[];
    for (final row in ApiResponseParser.extractList(res)) {
      final name = (row['name'] ?? '').toString().trim();
      final id = (row['id'] ?? '').toString().trim();
      if (name.isNotEmpty) {
        names.add(name);
        if (id.isNotEmpty) {
          shopUnits[name.toLowerCase()] = id;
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
    final key = name.trim().toLowerCase();
    var id = _unitIdsByShop[shopId]?[key];
    if (id == null) {
      await getCustomUnits();
      id = _unitIdsByShop[shopId]?[key];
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
      plansCatalogMeta: plansMap,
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
  Future<SubscriptionState> startFreeTrial({String planId = 'basic'}) async {
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.subscriptions}/trial/start',
      data: <String, dynamic>{'shop_id': shopId, 'plan_id': planId},
    );
    return getSubscriptionState();
  }

  @override
  Future<RazorpayOrderInit> createRazorpayOrder({
    required String planId,
    required SubscriptionCycle cycle,
    Map<String, int> addons = const {},
  }) async {
    final shopId = _requireShopId();
    final addonsList = addons.entries
        .where((e) => e.value > 0)
        .map((e) => <String, dynamic>{'addon_id': e.key, 'quantity': e.value})
        .toList();
    final res = await _apiClient.post(
      '${ApiEndpoints.subscriptions}/razorpay/create-order',
      data: <String, dynamic>{
        'shop_id': shopId,
        'plan_id': planId,
        'billing_cycle': SettingsDtoMapper.cycleToApi(cycle),
        if (addonsList.isNotEmpty) 'addons': addonsList,
      },
    );
    final map = ApiResponseParser.extractMap(res) ?? <String, dynamic>{};
    return RazorpayOrderInit(
      orderId: (map['order_id'] ?? map['id'] ?? '').toString(),
      keyId: (map['key_id'] ?? '').toString(),
      amountInPaise: (map['amount_in_paise'] as num?)?.toInt() ?? 0,
      currency: (map['currency'] ?? 'INR').toString(),
      mockPayment: map['mock_payment'] == true,
    );
  }

  @override
  Future<SubscriptionState> verifyRazorpayPayment({
    required String planId,
    required SubscriptionCycle cycle,
    Map<String, int> addons = const {},
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final shopId = _requireShopId();
    final cleanOrderId = orderId.trim();
    final cleanPaymentId = paymentId.trim();
    final cleanSignature = signature.trim();
    if (cleanOrderId.isEmpty || cleanPaymentId.isEmpty || cleanSignature.isEmpty) {
      throw ArgumentError(
        'Order ID, Razorpay payment ID, and signature are required for backend verification.',
      );
    }

    final dedupKey = '$shopId|$cleanOrderId';
    if (_verifiedOrderKeys.contains(dedupKey) ||
        _inFlightOrderKeys.contains(dedupKey)) {
      throw StateError(
        'Payment verification for order $cleanOrderId has already been submitted.',
      );
    }

    _inFlightOrderKeys.add(dedupKey);
    try {
      final addonsList = addons.entries
          .where((e) => e.value > 0)
          .map((e) => <String, dynamic>{'addon_id': e.key, 'quantity': e.value})
          .toList();
      await _apiClient.post(
        '${ApiEndpoints.subscriptions}/razorpay/verify-payment',
        data: <String, dynamic>{
          'shop_id': shopId,
          'plan_id': planId,
          'billing_cycle': SettingsDtoMapper.cycleToApi(cycle),
          if (addonsList.isNotEmpty) 'addons': addonsList,
          'razorpay_order_id': cleanOrderId,
          'razorpay_payment_id': cleanPaymentId,
          'razorpay_signature': cleanSignature,
        },
      );
      _verifiedOrderKeys.add(dedupKey);
      return getSubscriptionState();
    } finally {
      _inFlightOrderKeys.remove(dedupKey);
    }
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
    AuditActionFilter actionFilter = AuditActionFilter.all,
    String query = '',
    bool sortDescending = true,
  }) async {
    final shopId = _requireShopId();
    final q = query.trim();

    Future<List<T>> safeList<T>(Future<List<T>> Function() fn) async {
      try {
        return await fn();
      } catch (_) {
        return <T>[];
      }
    }

    final lookups = await Future.wait([
      safeList(getCategoryItems),
      safeList(getUnitItems),
      safeList(() => getCustomFields(CustomFieldScope.product)),
      safeList(() => getCustomFields(CustomFieldScope.purchase)),
      safeList(() => getCustomFields(CustomFieldScope.supplier)),
      safeList(() => getCustomFields(CustomFieldScope.customer)),
    ]);
    final idLookup = <String, String>{};
    for (final c in lookups[0] as List<CatalogCategoryItem>) {
      if (c.id.isNotEmpty && c.name.isNotEmpty) idLookup[c.id] = c.name;
    }
    for (final u in lookups[1] as List<CatalogUnitItem>) {
      if (u.id.isNotEmpty && u.name.isNotEmpty) idLookup[u.id] = u.name;
    }
    for (final scopeList in [lookups[2], lookups[3], lookups[4], lookups[5]]) {
      for (final f in scopeList as List<CustomFieldDefinition>) {
        if (f.id.isNotEmpty && f.labelName.isNotEmpty) {
          idLookup[f.id] = f.labelName;
        }
      }
    }

    final res = await _apiClient.get(
      '${ApiEndpoints.activityLogs}/$shopId',
      queryParameters: <String, dynamic>{
        'limit': 200,
        'offset': 0,
        'exclude_system': 'true',
        if (q.isNotEmpty) 'q': q,
      },
    );

    final mapped = ApiResponseParser.extractList(res)
        .map((row) => SettingsDtoMapper.auditLogFromApi(row, idLookup: idLookup))
        .where((entry) {
          if (module != null && entry.module != module) return false;
          if (actionFilter == AuditActionFilter.sales && !entry.isSalesEvent) {
            return false;
          }
          if (actionFilter == AuditActionFilter.create &&
              entry.action != 'create') {
            return false;
          }
          if (actionFilter == AuditActionFilter.update &&
              entry.action != 'update') {
            return false;
          }
          if (actionFilter == AuditActionFilter.returnAction &&
              entry.action != 'return') {
            return false;
          }
          if (actionFilter == AuditActionFilter.delete &&
              entry.action != 'delete') {
            return false;
          }
          if (q.isNotEmpty) {
            final lower = q.toLowerCase();
            final haystack =
                '${entry.actorName} ${entry.actionTitle} ${entry.entityType} ${entry.entityName} ${entry.summary} ${entry.module.label}'
                    .toLowerCase();
            if (!haystack.contains(lower)) return false;
          }
          return true;
        })
        .toList();
    mapped.sort(
      (a, b) => sortDescending
          ? b.timestamp.compareTo(a.timestamp)
          : a.timestamp.compareTo(b.timestamp),
    );
    return mapped;
  }
}
