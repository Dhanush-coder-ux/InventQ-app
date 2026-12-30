import 'package:dio/dio.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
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
/// - `inventq-shop-service` (`/shops/*` profile, GST, followers, images)
/// - `inventq-utility-service` (`/catalog/*`, `/sequences/*`,
///   `/custom-fields/*`, `/activity-logs/*`)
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
    final current = SettingsDtoMapper.gstConfigFromShop(shop);
    final stateName = config.stateName.trim().isNotEmpty
        ? config.stateName.trim()
        : (GstConfigSettings.stateNameForGstin(normalizedGstin) ??
            current.stateName);

    await _apiClient.patch(
      ApiEndpoints.shopById(shopId),
      data: <String, dynamic>{
        'name': config.legalBusinessName.trim(),
        'is_gst_registered': config.isGstRegistered,
        'gst_number': config.isGstRegistered && normalizedGstin.isNotEmpty
            ? normalizedGstin
            : null,
      },
    );

    return config.copyWith(
      gstin: config.isGstRegistered ? normalizedGstin : '',
      legalBusinessName: config.legalBusinessName.trim(),
      stateName: stateName,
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

    await _apiClient.patch(
      ApiEndpoints.shopById(shopId),
      data: SettingsDtoMapper.shopProfileToUpdatePayload(effectiveProfile),
    );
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
    final isProfile = imageType == 'profile' || imageType == 'logo';
    final formData = FormData.fromMap(<String, dynamic>{
      isProfile ? 'profile_image' : 'banner_image':
          await ApiClient.multipartFileFromPath(cleanPath),
    });
    final res = await _apiClient.postMultipart(
      ApiEndpoints.shopImages(shopId),
      formData: formData,
    );
    final map = ApiResponseParser.extractMap(res);
    final url = (isProfile
            ? (map?['profile_image_url'] ??
                map?['url'] ??
                map?['image_url'] ??
                map?['logo_url'])
            : (map?['banner_image_url'] ??
                map?['url'] ??
                map?['image_url'] ??
                map?['banner_url']))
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
    final map = ApiResponseParser.extractMap(res);
    final rawFollowers = map?['followers'];
    final rows = rawFollowers is List
        ? rawFollowers.whereType<Map>().map((e) => Map<String, dynamic>.from(e))
        : ApiResponseParser.extractList(res);
    return rows
        .map(SettingsDtoMapper.followerFromApi)
        .where((f) => f.id.isNotEmpty)
        .toList();
  }

  @override
  Future<String> requestShopDeletion() async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Shop deletion is not supported by the inventq-shop-service API.',
    );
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
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Shop deletion is not supported by the inventq-shop-service API.',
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
      throw ArgumentError('Host or IP address is required.');
    }
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Network printer ping is not supported by the inventq backend API.',
    );
  }

  static const int maxCustomFieldsPageLimit = 100;
  static const int defaultCustomFieldsPageSize = 50;

  String _customFieldEntityType(CustomFieldScope scope) {
    switch (scope) {
      case CustomFieldScope.product:
        return 'product';
      case CustomFieldScope.supplier:
        return 'supplier';
      case CustomFieldScope.customer:
        return 'customer';
      case CustomFieldScope.purchase:
        throw const ApiException(
          statusCode: 501,
          title: 'Not Supported',
          message:
              'Purchase custom fields are not supported by the inventq-utility-service API.',
        );
    }
  }

  static String _uiToBackendDataType(String uiType) {
    switch (uiType.trim().toUpperCase()) {
      case 'NUMBER':
      case 'INT':
      case 'FLOAT':
        return 'NUMBER';
      case 'DATE':
        return 'DATE';
      case 'BOOLEAN':
      case 'BOOL':
        return 'BOOLEAN';
      case 'SELECT':
      case 'DROPDOWN':
        return 'DROPDOWN';
      case 'TEXT':
      default:
        return 'TEXT';
    }
  }

  @override
  Future<List<CustomFieldDefinition>> getCustomFields(
    CustomFieldScope scope, {
    String? categoryId,
    String search = '',
    String? fieldType,
  }) async {
    final shopId = _requireShopId();
    final entityType = _customFieldEntityType(scope);
    final hasCategoryFilter = categoryId != null &&
        categoryId != 'ALL' &&
        categoryId != 'global';

    final res = await _apiClient.get(
      ApiEndpoints.customFieldDefinitionsByShop(shopId),
      queryParameters: <String, dynamic>{
        'entity_type': entityType,
        if (hasCategoryFilter) 'category': categoryId,
      },
    );

    final collected = <CustomFieldDefinition>[];
    final seenKeys = <String>{};
    for (final item in ApiResponseParser.extractList(res)) {
      final def = SettingsDtoMapper.customFieldFromApi(item);
      final key = def.id.isNotEmpty ? def.id : '${scope.name}:${def.fieldName}';
      if (seenKeys.add(key)) collected.add(def);
    }

    final q = search.trim().toLowerCase();
    return collected.where((f) {
      if (categoryId == 'global' && f.categoryId != null) return false;
      if (hasCategoryFilter && f.categoryId != categoryId) return false;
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

  @override
  Future<CustomFieldDefinition> createCustomField(
    CustomFieldScope scope,
    CustomFieldDefinition field,
  ) async {
    final entityType = _customFieldEntityType(scope);
    if (field.labelName.trim().isEmpty) {
      throw ArgumentError('Field label is required.');
    }
    if (field.type == 'select' && field.options.isEmpty) {
      throw ArgumentError('Provide options for select dropdown fields.');
    }
    final shopId = _requireShopId();
    final category = field.categoryId?.trim();
    final hasCategory = scope == CustomFieldScope.product &&
        category != null &&
        category.isNotEmpty &&
        category != 'ALL' &&
        category != 'global';

    final res = await _apiClient.post(
      ApiEndpoints.customFieldDefinitions,
      data: <String, dynamic>{
        'shop_id': shopId,
        'entity_type': entityType,
        'field_name': field.labelName.trim(),
        'data_type': _uiToBackendDataType(field.type),
        'is_required': field.required,
        'visible_online': scope == CustomFieldScope.product && field.visibleOnline,
        'options': field.type == 'select' ? field.options : <String>[],
        if (hasCategory) 'category': category,
      },
    );
    final map = ApiResponseParser.extractMap(res);
    if (map != null && (map['id'] != null || map['field_key'] != null)) {
      return SettingsDtoMapper.customFieldFromApi(map);
    }
    return field.copyWith(
      fieldName: CustomFieldDefinition.toSnakeCase(field.labelName),
    );
  }

  @override
  Future<CustomFieldDefinition> updateCustomField(
    CustomFieldScope scope,
    CustomFieldDefinition field,
  ) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Editing custom field definitions is not supported by the inventq-utility-service API.',
    );
  }

  @override
  Future<void> deleteCustomField(CustomFieldScope scope, String fieldId) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Deleting custom field definitions is not supported by the inventq-utility-service API.',
    );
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
    final results = await Future.wait<dynamic>([
      _apiClient.get(ApiEndpoints.sequencePrefixes),
      _apiClient.get(ApiEndpoints.sequencesByShop(shopId)),
    ]);
    final shopMap = ApiResponseParser.extractMap(results[1]) ?? {};
    final shopSequences = shopMap['sequences'] is List
        ? (shopMap['sequences'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];
    return SettingsDtoMapper.idPrefixesFromApi(
      ApiResponseParser.extractList(results[0]),
      shopSequences: shopSequences,
    );
  }

  @override
  Future<List<IdPrefixConfig>> saveIdPrefixes(
    List<IdPrefixConfig> prefixes,
  ) async {
    _requireShopId();
    for (final p in prefixes) {
      final prefix = p.prefix.trim().toUpperCase();
      if (prefix.isEmpty) {
        throw ArgumentError('Prefix for ${p.label} cannot be empty.');
      }
      if (prefix.length > 20) {
        throw ArgumentError('Prefix for ${p.label} must be 20 characters or less.');
      }
      await _apiClient.put(
        ApiEndpoints.sequencePrefix(p.moduleId),
        data: SettingsDtoMapper.idPrefixPayload(p),
      );
    }
    return getIdPrefixes();
  }

  String _slugifyCode(
    String input,
    String fallback, {
    int maxLength = 64,
  }) {
    final slug = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    var resolved = slug;
    if (resolved.length < 2) {
      resolved = slug.length == 1 ? '${slug}_1' : fallback;
    }
    return resolved.length > maxLength
        ? resolved.substring(0, maxLength)
        : resolved;
  }

  String _unitCode(String source, String fallbackName) {
    final raw = source
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '_');
    final code = raw.isEmpty ? _slugifyCode(fallbackName, 'unit') : raw;
    return code.length > 32 ? code.substring(0, 32) : code;
  }

  @override
  Future<List<String>> getCustomCategories() async {
    final items = await getCategoryItems();
    return items.where((c) => !c.isDefault).map((c) => c.name).toList();
  }

  @override
  Future<List<String>> addCategory(String name) async {
    await createCategoryItem(name: name);
    return getCustomCategories();
  }

  @override
  Future<List<String>> removeCategory(String name) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Deleting product categories is not supported by the inventq-utility-service API.',
    );
  }

  @override
  Future<List<CatalogCategoryItem>> getCategoryItems() async {
    final shopId = _requireShopId();
    final res = await _apiClient.get(
      ApiEndpoints.catalogProductCategories,
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    return ApiResponseParser.extractList(res)
        .map(SettingsDtoMapper.categoryItemFromApi)
        .where((item) => item.name.isNotEmpty)
        .toList();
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
      ApiEndpoints.catalogCustomCategories(shopId),
      data: <String, dynamic>{
        'code': _slugifyCode(trimmed, 'custom_cat'),
        'name': trimmed,
        'shop_category_code': 'custom',
      },
    );
    return getCategoryItems();
  }

  @override
  Future<List<CatalogCategoryItem>> updateCategoryItem({
    required String id,
    required String name,
  }) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Updating product categories is not supported by the inventq-utility-service API.',
    );
  }

  @override
  Future<List<CatalogCategoryItem>> deleteCategoryItem(String id) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Deleting product categories is not supported by the inventq-utility-service API.',
    );
  }

  @override
  Future<List<String>> getPredefinedShopCategories() async {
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
    final res = await _apiClient.get(ApiEndpoints.catalogUnits);
    return ApiResponseParser.extractList(res)
        .map(SettingsDtoMapper.unitItemFromApi)
        .where((item) => item.name.isNotEmpty)
        .toList();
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
    final rawSymbol = shortName.trim().isEmpty ? trimmed : shortName.trim();
    final symbol = rawSymbol.length > 20
        ? rawSymbol.substring(0, 20)
        : rawSymbol;
    final validSubs = subUnits
        .where((s) => s.name.trim().isNotEmpty && s.factor > 0)
        .map(
          (s) => <String, dynamic>{
            'sub_unit_code': s.name.trim().toLowerCase(),
            'conversion_factor': s.factor,
          },
        )
        .toList();
    await _apiClient.post(
      ApiEndpoints.catalogUnits,
      data: <String, dynamic>{
        'code': _unitCode(rawSymbol, trimmed),
        'name': trimmed,
        'symbol': symbol,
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
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Updating units is not supported by the inventq-utility-service API.',
    );
  }

  @override
  Future<List<CatalogUnitItem>> deleteUnitItem(String id) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Deleting units is not supported by the inventq-utility-service API.',
    );
  }

  @override
  Future<List<String>> getCustomUnits() async {
    final items = await getUnitItems();
    return items.map((u) => u.name).toList();
  }

  @override
  Future<List<String>> addUnit(String name) async {
    await createUnitItem(name: name, shortName: name);
    return getCustomUnits();
  }

  @override
  Future<List<String>> removeUnit(String name) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Deleting units is not supported by the inventq-utility-service API.',
    );
  }

  static const String _subscriptionUnsupportedMessage =
      'Subscription management is not supported by the inventq backend API.';

  @override
  Future<SubscriptionState> getSubscriptionState() async {
    _requireShopId();
    final userId = _userIdGetter?.call()?.trim();

    List<EmployeeModel> employees = const [];
    try {
      employees = await _employeeRepo.getEmployees();
    } catch (_) {}

    List<ProductModel> products = const [];
    try {
      products = await _productRepo.getProducts();
    } catch (_) {}

    List<Map<String, dynamic>> shops = const [];
    if (userId != null && userId.isNotEmpty) {
      try {
        final res = await _apiClient.get(ApiEndpoints.shopsByUser(userId));
        shops = ApiResponseParser.extractList(res);
      } catch (_) {}
    }

    // The inventq backend does not expose subscription endpoints; derive the
    // local state from the React fallback catalog plus live usage counts.
    return SettingsDtoMapper.subscriptionStateFromApi(
      current: const <String, dynamic>{},
      plans: const <Map<String, dynamic>>[],
      transactions: const <Map<String, dynamic>>[],
      liveUsers: employees.isNotEmpty ? employees.length : null,
      liveSkus: products.isNotEmpty ? products.length : null,
      liveLocations: shops.isNotEmpty ? shops.length : 1,
    );
  }

  @override
  Future<SubscriptionState> switchPlan(
    String planId,
    SubscriptionCycle cycle,
  ) async {
    if (planId.trim().isEmpty) throw ArgumentError('Plan ID is required.');
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message: _subscriptionUnsupportedMessage,
    );
  }

  @override
  Future<SubscriptionState> startFreeTrial({String planId = 'basic'}) async {
    if (planId.trim().isEmpty) throw ArgumentError('Plan ID is required.');
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message: _subscriptionUnsupportedMessage,
    );
  }

  @override
  Future<RazorpayOrderInit> createRazorpayOrder({
    required String planId,
    required SubscriptionCycle cycle,
    Map<String, int> addons = const {},
  }) async {
    if (planId.trim().isEmpty) throw ArgumentError('Plan ID is required.');
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message: _subscriptionUnsupportedMessage,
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
    if (orderId.trim().isEmpty ||
        paymentId.trim().isEmpty ||
        signature.trim().isEmpty) {
      throw ArgumentError(
        'Order ID, Razorpay payment ID, and signature are required for backend verification.',
      );
    }
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message: _subscriptionUnsupportedMessage,
    );
  }

  @override
  Future<SubscriptionState> toggleCancelRenewal() async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message: _subscriptionUnsupportedMessage,
    );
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

    final res = await _apiClient.get(
      ApiEndpoints.activityLogsByShop(shopId),
      queryParameters: <String, dynamic>{'limit': 200, 'offset': 0},
    );

    final idLookup = await _buildAuditIdLookup(shopId);

    final mapped = ApiResponseParser.extractList(res)
        .map((raw) => SettingsDtoMapper.auditLogFromApi(raw, idLookup: idLookup))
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

  Future<Map<String, String>> _buildAuditIdLookup(String shopId) async {
    final lookup = <String, String>{};
    Future<void> collect(
      String path, {
      required List<String> nameKeys,
      bool includeVariants = false,
    }) async {
      try {
        final raw = await _apiClient.get(
          path,
          queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
        );
        for (final row in ApiResponseParser.extractList(raw)) {
          final id = (row['id'] ?? row['_id'] ?? '').toString().trim();
          String? name;
          for (final k in nameKeys) {
            final v = row[k]?.toString().trim();
            if (v != null && v.isNotEmpty) {
              name = v;
              break;
            }
          }
          if (id.isNotEmpty && name != null) {
            lookup[id] = name;
            lookup[id.toLowerCase()] = name;
          }
          if (includeVariants && row['variants'] is List) {
            for (final rv in (row['variants'] as List).whereType<Map>()) {
              final vid = (rv['id'] ?? rv['variant_id'] ?? '').toString().trim();
              final vName = (rv['name'] ?? rv['variant_name'] ?? '').toString().trim();
              if (vid.isNotEmpty && vName.isNotEmpty) {
                lookup[vid] = vName;
                lookup[vid.toLowerCase()] = vName;
              }
            }
          }
        }
      } catch (_) {
        // Ignore individual lookup errors (e.g. role-restricted endpoints).
      }
    }

    await Future.wait([
      collect(
        ApiEndpoints.customFieldDefinitionsByShop(shopId),
        nameKeys: const ['label_name', 'label', 'name'],
      ),
      collect(
        ApiEndpoints.productsByShop(shopId),
        nameKeys: const ['name', 'product_name'],
        includeVariants: true,
      ),
      collect(
        ApiEndpoints.customersByShop(shopId),
        nameKeys: const ['name', 'full_name', 'customer_name'],
      ),
      collect(
        ApiEndpoints.suppliersByShop(shopId),
        nameKeys: const ['name', 'supplier_name'],
      ),
      collect(
        ApiEndpoints.employeesByShop(shopId),
        nameKeys: const ['name', 'full_name', 'email'],
      ),
    ]);

    return lookup;
  }
}
