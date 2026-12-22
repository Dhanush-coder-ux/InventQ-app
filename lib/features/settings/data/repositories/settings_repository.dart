import 'dart:io';
import '../../../employees/data/repositories/employee_repository.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../mappers/settings_dto_mapper.dart';
import '../models/settings_model.dart';
import 'printer_settings_store.dart';

abstract class ISettingsRepository {
  // GST & Business Profile
  Future<GstConfigSettings> getGstConfig();
  Future<GstConfigSettings> saveGstConfig(GstConfigSettings config);

  // Shop Profile & Lifecycle
  Future<ShopProfileDetails> getShopProfile();
  Future<ShopProfileDetails> updateShopProfile(
    ShopProfileDetails profile, {
    List<String>? syncCategories,
  });
  Future<String> uploadShopImage(String filePath, {required String imageType});
  Future<List<ShopFollower>> getShopFollowers();
  Future<String> requestShopDeletion();
  Future<void> confirmShopDeletion({required String otp, String? reason});

  // Receipt & Invoice Templates
  Future<ReceiptTemplateConfig> getReceiptTemplate();
  Future<ReceiptTemplateConfig> saveReceiptTemplate(ReceiptTemplateConfig template);
  Future<InvoiceTemplateSettingsData> getInvoiceTemplateSettings();
  Future<InvoiceTemplateSettingsData> saveInvoiceTemplateSettings(
    InvoiceTemplateSettingsData config,
  );

  // Printers
  Future<List<PrinterDeviceConfig>> getPrinters();
  Future<PrinterDeviceConfig> savePrinter(PrinterDeviceConfig printer);
  Future<void> deletePrinter(String id);
  Future<void> setDefaultPrinter(String id);
  Future<PrinterDeviceConfig> runTestPrint(String id);
  Future<({bool success, String message})> pingNetworkPrinter({
    required String host,
    required int port,
  });

  // ID Prefixes & Catalog Dropdowns
  Future<List<IdPrefixConfig>> getIdPrefixes();
  Future<List<IdPrefixConfig>> saveIdPrefixes(List<IdPrefixConfig> prefixes);

  Future<List<String>> getCustomCategories();
  Future<List<String>> addCategory(String name);
  Future<List<String>> removeCategory(String name);
  Future<List<CatalogCategoryItem>> getCategoryItems();
  Future<List<CatalogCategoryItem>> createCategoryItem({
    required String name,
    String? description,
  });
  Future<List<CatalogCategoryItem>> updateCategoryItem({
    required String id,
    required String name,
  });
  Future<List<CatalogCategoryItem>> deleteCategoryItem(String id);
  Future<List<String>> getPredefinedShopCategories();

  Future<List<String>> getCustomUnits();
  Future<List<String>> addUnit(String name);
  Future<List<String>> removeUnit(String name);
  Future<List<CatalogUnitItem>> getUnitItems();
  Future<List<CatalogUnitItem>> createUnitItem({
    required String name,
    required String shortName,
    String? description,
    List<CatalogUnitSubUnit> subUnits = const [],
  });
  Future<List<CatalogUnitItem>> updateUnitItem({
    required String id,
    required String name,
    required String shortName,
    List<CatalogUnitSubUnit>? subUnits,
  });
  Future<List<CatalogUnitItem>> deleteUnitItem(String id);

  // Custom Fields (Products, Purchases, Suppliers, Customers)
  Future<List<CustomFieldDefinition>> getCustomFields(
    CustomFieldScope scope, {
    String? categoryId,
    String search = '',
    String? fieldType,
  });
  Future<CustomFieldDefinition> createCustomField(
    CustomFieldScope scope,
    CustomFieldDefinition field,
  );
  Future<CustomFieldDefinition> updateCustomField(
    CustomFieldScope scope,
    CustomFieldDefinition field,
  );
  Future<void> deleteCustomField(CustomFieldScope scope, String fieldId);

  // Keyboard Shortcuts
  Future<bool> getKeyboardShortcutsEnabled();
  Future<void> setKeyboardShortcutsEnabled(bool enabled);
  Future<List<KeyboardShortcutItem>> getKeyboardShortcuts();
  Future<List<KeyboardShortcutItem>> updateShortcutKey(String id, String combo);
  Future<List<KeyboardShortcutItem>> resetAllShortcuts();

  // Subscriptions & Billing
  Future<SubscriptionState> getSubscriptionState();
  Future<SubscriptionState> switchPlan(String planId, SubscriptionCycle cycle);
  Future<SubscriptionState> toggleCancelRenewal();
  Future<SubscriptionState> startFreeTrial({String planId = 'basic'});
  Future<RazorpayOrderInit> createRazorpayOrder({
    required String planId,
    required SubscriptionCycle cycle,
    Map<String, int> addons = const {},
  });
  Future<SubscriptionState> verifyRazorpayPayment({
    required String planId,
    required SubscriptionCycle cycle,
    Map<String, int> addons = const {},
    required String orderId,
    required String paymentId,
    required String signature,
  });

  // Activity Audit Log
  Future<List<AuditLogEntry>> getAuditLogs({
    AuditModule? module,
    AuditActionFilter actionFilter = AuditActionFilter.all,
    String query = '',
    bool sortDescending = true,
  });
}

class MockSettingsRepository implements ISettingsRepository {
  final IEmployeeRepository _employeeRepo;
  final IProductRepository _productRepo;
  final String? Function()? _shopIdGetter;
  final PrinterSettingsStore _printerStore;

  GstConfigSettings _gstConfig = const GstConfigSettings();
  ShopProfileDetails? _shopProfile;
  final List<ShopFollower> _mockFollowers = [
    ShopFollower(
      id: 'fol_1',
      name: 'Ananya Deshmukh',
      phone: '+91 98450 11223',
      email: 'ananya@example.com',
      followedAt: DateTime(2026, 10, 12),
    ),
    ShopFollower(
      id: 'fol_2',
      name: 'Vikram Patel',
      phone: '+91 99001 44556',
      email: 'vikram@example.com',
      followedAt: DateTime(2026, 11, 3),
    ),
  ];
  final Map<String, ReceiptTemplateConfig> _receiptTemplatesByShop = {};
  final Map<String, InvoiceTemplateSettingsData> _invoiceTemplatesByShop = {};
  final Map<String, List<PrinterDeviceConfig>> _printersByShop = {};
  List<IdPrefixConfig> _idPrefixes = [];
  final List<CatalogCategoryItem> _categoryItems = [
    const CatalogCategoryItem(
      id: 'cat_1',
      name: 'Electronics & Mobiles',
      isDefault: true,
      usageCount: 3,
    ),
    const CatalogCategoryItem(
      id: 'cat_2',
      name: 'Audio & Accessories',
      usageCount: 2,
    ),
    const CatalogCategoryItem(id: 'cat_3', name: 'Groceries & Staples'),
    const CatalogCategoryItem(id: 'cat_4', name: 'Personal Care'),
    const CatalogCategoryItem(id: 'cat_5', name: 'Beverages'),
  ];
  final List<CatalogUnitItem> _unitItems = [
    const CatalogUnitItem(
      id: 'unit_1',
      name: 'Pcs',
      shortName: 'Pcs',
      isDefault: true,
      usageCount: 5,
    ),
    const CatalogUnitItem(
      id: 'unit_2',
      name: 'Box',
      shortName: 'Box',
      subUnits: [CatalogUnitSubUnit(name: 'Piece', factor: 0.1)],
    ),
    const CatalogUnitItem(
      id: 'unit_3',
      name: 'Kg',
      shortName: 'Kg',
      subUnits: [CatalogUnitSubUnit(name: '500g', factor: 0.5)],
    ),
    const CatalogUnitItem(id: 'unit_4', name: 'Litre', shortName: 'Ltr'),
    const CatalogUnitItem(id: 'unit_5', name: 'Pack', shortName: 'Pkt'),
  ];
  final Map<CustomFieldScope, List<CustomFieldDefinition>> _customFieldsByScope = {
    CustomFieldScope.product: [
      const CustomFieldDefinition(
        id: 'cf_prod_1',
        fieldName: 'warranty_months',
        labelName: 'Warranty (Months)',
        type: 'number',
        usageCount: 2,
        hasValues: true,
      ),
      const CustomFieldDefinition(
        id: 'cf_prod_2',
        fieldName: 'brand_origin',
        labelName: 'Brand Origin',
        type: 'select',
        options: ['India', 'Imported'],
      ),
    ],
    CustomFieldScope.purchase: [
      const CustomFieldDefinition(
        id: 'cf_pur_1',
        fieldName: 'eway_bill_no',
        labelName: 'E-Way Bill Number',
        type: 'text',
      ),
    ],
    CustomFieldScope.supplier: [
      const CustomFieldDefinition(
        id: 'cf_sup_1',
        fieldName: 'payment_terms',
        labelName: 'Credit Days',
        type: 'number',
      ),
    ],
    CustomFieldScope.customer: [
      const CustomFieldDefinition(
        id: 'cf_cust_1',
        fieldName: 'gst_state_code',
        labelName: 'Customer State Code',
        type: 'text',
      ),
    ],
  };
  late SubscriptionState _subscription;
  final List<AuditLogEntry> _auditLogs = [];
  int _nextPrinterId = 4;
  int _nextTxSeq = 3;
  int _nextSeq = 10;

  MockSettingsRepository(
    this._employeeRepo,
    this._productRepo, {
    String? Function()? shopIdGetter,
    PrinterSettingsStore? printerStore,
  })  : _shopIdGetter = shopIdGetter,
        _printerStore = printerStore ?? PrinterSettingsStore() {
    _seedInitialSettings();
  }

  String _activeShopKey() {
    final sid = _shopIdGetter?.call()?.trim() ?? '';
    return sid.isEmpty ? 'mock-default' : sid;
  }

  List<PrinterDeviceConfig> _defaultSeedPrinters() {
    final now = DateTime.now();
    return [
      PrinterDeviceConfig(
        id: 'prt_1',
        name: 'Epson TM-T82 Thermal',
        role: PrinterRole.receipt,
        connectionType: PrinterConnectionType.bluetooth,
        addressOrIp: 'BT-00:1A:7D:DA:71:13',
        paperWidth: PaperWidth.mm80,
        isDefault: true,
        autoCut: true,
        playSoundAlert: true,
        lastTestedAt: now.subtract(const Duration(hours: 3)),
      ),
      const PrinterDeviceConfig(
        id: 'prt_2',
        name: 'Counter LAN Printer',
        role: PrinterRole.backup,
        connectionType: PrinterConnectionType.network,
        addressOrIp: '192.168.1.50',
        port: 9100,
        paperWidth: PaperWidth.mm80,
      ),
      const PrinterDeviceConfig(
        id: 'prt_3',
        name: 'TSC TDP-225 Barcode',
        role: PrinterRole.barcodeLabel,
        connectionType: PrinterConnectionType.usb,
        addressOrIp: 'USB-PORT-01',
        paperWidth: PaperWidth.mm58,
      ),
    ];
  }

  void _seedInitialSettings() {
    final now = DateTime.now();

    _idPrefixes = const [
      IdPrefixConfig(moduleId: 'product', label: 'Product', prefix: 'PROD', startFrom: 1),
      IdPrefixConfig(
        moduleId: 'inventory',
        label: 'Inventory Adjustment',
        prefix: 'INV',
        startFrom: 1,
      ),
      IdPrefixConfig(
        moduleId: 'stock_movement',
        label: 'Stock Movement',
        prefix: 'STK',
        startFrom: 1,
      ),
      IdPrefixConfig(moduleId: 'purchase', label: 'Purchase', prefix: 'PUR', startFrom: 1),
      IdPrefixConfig(moduleId: 'customer', label: 'Customer', prefix: 'CUST', startFrom: 1),
      IdPrefixConfig(moduleId: 'supplier', label: 'Supplier', prefix: 'SUP', startFrom: 1),
      IdPrefixConfig(moduleId: 'employee', label: 'Employee', prefix: 'EMP', startFrom: 1),
      IdPrefixConfig(moduleId: 'order', label: 'Order', prefix: 'ORD', startFrom: 1),
      IdPrefixConfig(moduleId: 'shop', label: 'Shop', prefix: 'SHOP', startFrom: 1),
    ];

    const plans = [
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
          'Store profile & business information',
          'Marketplace visibility & customer reviews',
          '1 user · Email Support',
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
          'Sales, billing & purchase management',
          'Inventory management & stock movements',
          'Customer & supplier outstanding tracking',
          'GST bills and Business reports',
          'Email + WhatsApp Support',
        ],
      ),
      SubscriptionPlanItem(
        id: 'pro',
        name: 'Pro Retail Plan',
        tagline:
            'For growing businesses that manage multiple locations and larger product catalogues.',
        monthlyPrice: 1499,
        annualPrice: 7990,
        biennialPrice: 15980,
        maxUsers: 5,
        maxLocations: 3,
        maxSkus: 1000,
        maxDigitalStores: 2,
        buttonText: 'Go Pro',
        annualSavingsText: 'Save 56% vs ₹17,988 monthly billing',
        features: [
          'Up to 5 team members & RBAC',
          'Multi-branch support (3 shops)',
          'Up to 1,000 SKUs for each store',
          '2 digital stores',
          'Store-wise inventory, sales & reports',
          'Priority call support',
        ],
      ),
    ];

    _subscription = SubscriptionState(
      activePlanId: 'pro',
      planName: 'Pro Retail Plan',
      status: SubscriptionStatus.active,
      cycle: SubscriptionCycle.annual,
      nextBillingDate: now.add(const Duration(days: 245)),
      basePrice: 7990,
      totalPrice: 9428.20,
      gstRate: 18.0,
      marketplacePolicy:
          'No commission on retailer sales. Customers see the retailer\'s selling price; applicable delivery or payment-processing costs are handled separately according to the platform\'s payment and delivery terms.',
      promotionalOffers: SettingsDtoMapper.defaultFirst100Offers(),
      usage: const PlanUsageMetrics(
        currentUsers: 4,
        maxUsers: 5,
        currentLocations: 2,
        maxLocations: 3,
        currentSkus: 8,
        maxSkus: 1000,
        currentDigitalStores: 1,
        maxDigitalStores: 2,
      ),
      availablePlans: plans,
      availableAddons: SettingsDtoMapper.reactAddonsCatalog,
      transactions: [
        SubscriptionTransaction(
          id: 'tx_1',
          receiptNo: 'SUB-2026-0092',
          planName: 'Pro Retail Plan',
          cycle: SubscriptionCycle.annual,
          amount: 9428,
          gstAmount: 1438,
          taxNote: 'Incl. 18% GST',
          status: 'PAID',
          createdAt: now.subtract(const Duration(days: 120)),
          planId: 'pro',
          paymentMethod: 'Razorpay Online',
          paymentReference: 'pay_mock_2026_0092',
        ),
        SubscriptionTransaction(
          id: 'tx_2',
          receiptNo: 'SUB-2025-0411',
          planName: 'Basic',
          cycle: SubscriptionCycle.monthly,
          amount: 825,
          gstAmount: 126,
          taxNote: 'Incl. 18% GST',
          status: 'PAID',
          createdAt: now.subtract(const Duration(days: 150)),
          planId: 'basic',
          paymentMethod: 'Razorpay Online',
          paymentReference: 'pay_mock_2025_0411',
        ),
      ],
    );

    _auditLogs.addAll([
      AuditLogEntry(
        id: 'log_1',
        actorName: 'Rajesh Sharma',
        actorRole: 'Owner',
        module: AuditModule.settings,
        actionTitle: 'Updated GST Configuration',
        summary: 'Verified 15-digit GSTIN and enabled invoice tax breakup.',
        timestamp: now.subtract(const Duration(hours: 2)),
        diffs: const [
          AuditFieldDiff(
            field: 'GST Breakup',
            beforeValue: 'Disabled',
            afterValue: 'Enabled (18% Default)',
          ),
        ],
      ),
      AuditLogEntry(
        id: 'log_2',
        actorName: 'Karthik N',
        actorRole: 'Admin',
        module: AuditModule.purchase,
        actionTitle: 'Posted Goods Receipt (GRN-004)',
        summary: 'Received 25 units against PO-2026-011 from Metro Distributors.',
        timestamp: now.subtract(const Duration(hours: 5)),
        diffs: const [
          AuditFieldDiff(field: 'PO Status', beforeValue: 'ISSUED', afterValue: 'RECEIVED'),
          AuditFieldDiff(field: 'Stock Qty', beforeValue: '10 pcs', afterValue: '35 pcs'),
        ],
      ),
      AuditLogEntry(
        id: 'log_3',
        actorName: 'Manjunath R',
        actorRole: 'Biller',
        module: AuditModule.billing,
        actionTitle: 'Generated POS Bill #BIL-0148',
        summary: 'Completed UPI checkout of ₹2,450 for walk-in customer.',
        timestamp: now.subtract(const Duration(days: 1, hours: 1)),
      ),
      AuditLogEntry(
        id: 'log_4',
        actorName: 'Rajesh Sharma',
        actorRole: 'Owner',
        module: AuditModule.employee,
        actionTitle: 'Invited Staff Member',
        summary: 'Sent invitation to Sneha Kulkarni (BILLER role).',
        timestamp: now.subtract(const Duration(days: 1, hours: 6)),
        diffs: const [
          AuditFieldDiff(field: 'Role', beforeValue: '—', afterValue: 'BILLER'),
          AuditFieldDiff(field: 'Invite Status', beforeValue: '—', afterValue: 'Pending'),
        ],
      ),
      AuditLogEntry(
        id: 'log_5',
        actorName: 'Karthik N',
        actorRole: 'Admin',
        module: AuditModule.inventory,
        actionTitle: 'Stock Adjustment Logged',
        summary: 'Adjusted damaged stock (-2 units) for Glass Screen Protector.',
        timestamp: now.subtract(const Duration(days: 2)),
        diffs: const [
          AuditFieldDiff(field: 'Quantity', beforeValue: '42', afterValue: '40'),
          AuditFieldDiff(field: 'Reason', beforeValue: '—', afterValue: 'Damaged in Transit'),
        ],
      ),
    ]);
  }

  void _recordAudit({
    required AuditModule module,
    required String actionTitle,
    required String summary,
    List<AuditFieldDiff> diffs = const [],
  }) {
    _auditLogs.insert(
      0,
      AuditLogEntry(
        id: 'log_${DateTime.now().microsecondsSinceEpoch}',
        actorName: 'Rajesh Sharma',
        actorRole: 'Owner',
        module: module,
        actionTitle: actionTitle,
        summary: summary,
        timestamp: DateTime.now(),
        diffs: diffs,
      ),
    );
  }

  @override
  Future<GstConfigSettings> getGstConfig() async => _gstConfig;

  @override
  Future<GstConfigSettings> saveGstConfig(GstConfigSettings config) async {
    final normalizedGstin = config.gstin.trim().toUpperCase();
    if (config.isGstRegistered && !GstConfigSettings.isValidGstin(normalizedGstin)) {
      throw ArgumentError(
        'Invalid GSTIN format. Must be 15 alphanumeric characters (e.g. 29ABCDE1234F1Z5).',
      );
    }
    if (config.legalBusinessName.trim().isEmpty) {
      throw ArgumentError('Legal business name is required.');
    }

    final prevMode = _gstConfig.isGstRegistered ? 'Registered' : 'Non-GST';
    final nextMode = config.isGstRegistered ? 'Registered' : 'Non-GST';
    _gstConfig = config.copyWith(
      gstin: config.isGstRegistered ? normalizedGstin : '',
      legalBusinessName: config.legalBusinessName.trim(),
      stateName: config.stateName.trim(),
      defaultGstRate: config.defaultGstRate,
      includeGstOnInvoices:
          config.isGstRegistered ? config.includeGstOnInvoices : false,
    );

    _recordAudit(
      module: AuditModule.settings,
      actionTitle: 'Updated Business & GST Settings',
      summary: 'Saved GST mode ($nextMode) for ${_gstConfig.legalBusinessName}.',
      diffs: [
        AuditFieldDiff(field: 'GST Mode', beforeValue: prevMode, afterValue: nextMode),
        if (config.isGstRegistered)
          AuditFieldDiff(field: 'GSTIN', beforeValue: '—', afterValue: normalizedGstin),
      ],
    );
    return _gstConfig;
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
  Future<ReceiptTemplateConfig> saveReceiptTemplate(ReceiptTemplateConfig template) async {
    final shopKey = _activeShopKey();
    _receiptTemplatesByShop[shopKey] = template;
    await _printerStore.saveReceiptTemplate(shopKey, template);
    _recordAudit(
      module: AuditModule.settings,
      actionTitle: 'Updated Receipt Template',
      summary: 'Configured ${template.paperWidth.label} receipt (${template.copies} copy/copies).',
    );
    return template;
  }

  Future<List<PrinterDeviceConfig>> _loadShopPrinters(String shopKey) async {
    final stored = await _printerStore.loadPrinters(shopKey);
    if (stored != null) {
      _printersByShop[shopKey] = List<PrinterDeviceConfig>.from(stored);
      return _printersByShop[shopKey]!;
    }
    return _printersByShop.putIfAbsent(shopKey, _defaultSeedPrinters);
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
  Future<List<IdPrefixConfig>> getIdPrefixes() async => List.unmodifiable(_idPrefixes);

  @override
  Future<List<IdPrefixConfig>> saveIdPrefixes(List<IdPrefixConfig> prefixes) async {
    _idPrefixes = prefixes
        .map(
          (p) => p.copyWith(
            prefix: p.prefix.trim().toUpperCase(),
            startFrom: p.startFrom < 1 ? 1 : p.startFrom,
          ),
        )
        .toList();
    _recordAudit(
      module: AuditModule.settings,
      actionTitle: 'Updated ID Sequence Prefixes',
      summary: 'Updated numbering prefixes for ${_idPrefixes.length} modules.',
    );
    return List.unmodifiable(_idPrefixes);
  }

  @override
  Future<ShopProfileDetails> getShopProfile() async {
    _shopProfile ??= ShopProfileDetails(
      id: _activeShopKey(),
      name: _gstConfig.legalBusinessName,
      tagline: 'Neighborhood Smart Retail & Electronics',
      description: 'Authorized retail storefront with instant POS billing and local delivery.',
      categories: const ['Electronics & Mobiles', 'Audio & Accessories'],
      fullAddress: '42 100 Feet Road, Indiranagar, Bengaluru',
      zipCode: '560038',
      landmark: 'Near CMH Road Metro Station',
      latitude: 12.9784,
      longitude: 77.6408,
      mobileNumbers: const ['+91 98765 43210'],
      emails: const ['support@inventq.io'],
      isGstRegistered: _gstConfig.isGstRegistered,
      gstin: _gstConfig.gstin,
      defaultGstRate: _gstConfig.defaultGstRate,
      includeGstOnInvoices: _gstConfig.includeGstOnInvoices,
    );
    return _shopProfile!;
  }

  @override
  Future<ShopProfileDetails> updateShopProfile(
    ShopProfileDetails profile, {
    List<String>? syncCategories,
  }) async {
    if (profile.name.trim().isEmpty) {
      throw ArgumentError('Shop display name is required.');
    }
    _shopProfile = profile.copyWith(
      categories: syncCategories ?? profile.categories,
    );
    _gstConfig = _gstConfig.copyWith(
      legalBusinessName: profile.name.trim(),
      isGstRegistered: profile.isGstRegistered,
      gstin: profile.gstin.trim().toUpperCase(),
      defaultGstRate: profile.defaultGstRate,
      includeGstOnInvoices: profile.includeGstOnInvoices,
    );
    _recordAudit(
      module: AuditModule.settings,
      actionTitle: 'Updated Shop Profile',
      summary: 'Updated store profile and contact details for ${profile.name}.',
    );
    return _shopProfile!;
  }

  @override
  Future<String> uploadShopImage(
    String filePath, {
    required String imageType,
  }) async {
    if (filePath.trim().isEmpty) {
      throw ArgumentError('Select a valid image file.');
    }
    return filePath;
  }

  @override
  Future<List<ShopFollower>> getShopFollowers() async =>
      List.unmodifiable(_mockFollowers);

  @override
  Future<String> requestShopDeletion() async => 'r***r@inventq.io';

  @override
  Future<void> confirmShopDeletion({
    required String otp,
    String? reason,
  }) async {
    final digits = otp.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 6) {
      throw ArgumentError('Enter the complete 6-digit verification code.');
    }
    _recordAudit(
      module: AuditModule.settings,
      actionTitle: 'Shop Deletion Confirmed',
      summary: reason?.trim().isNotEmpty == true
          ? reason!.trim()
          : 'Owner requested shop deletion',
    );
  }

  @override
  Future<InvoiceTemplateSettingsData> getInvoiceTemplateSettings() async {
    final shopKey = _activeShopKey();
    final stored = await _printerStore.loadInvoiceTemplate(shopKey);
    if (stored != null) {
      _invoiceTemplatesByShop[shopKey] = stored;
      return stored;
    }
    return _invoiceTemplatesByShop[shopKey] ?? const InvoiceTemplateSettingsData();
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
    _invoiceTemplatesByShop[shopKey] = config;
    await _printerStore.saveInvoiceTemplate(shopKey, config);
    _recordAudit(
      module: AuditModule.settings,
      actionTitle: 'Updated Invoice Template',
      summary:
          'Saved ${config.template.label} (${config.paperSize.label}, ${config.orientation.label}).',
    );
    return config;
  }

  @override
  Future<({bool success, String message})> pingNetworkPrinter({
    required String host,
    required int port,
  }) async {
    final cleanHost = host.trim();
    if (cleanHost.isEmpty) {
      return (success: false, message: 'IP address is required.');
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

  @override
  Future<List<String>> getCustomCategories() async =>
      _categoryItems.map((c) => c.name).toList(growable: false);

  @override
  Future<List<String>> addCategory(String name) async {
    await createCategoryItem(name: name);
    return getCustomCategories();
  }

  @override
  Future<List<String>> removeCategory(String name) async {
    _categoryItems.removeWhere((c) => c.name == name);
    return getCustomCategories();
  }

  @override
  Future<List<CatalogCategoryItem>> getCategoryItems() async =>
      List.unmodifiable(_categoryItems);

  @override
  Future<List<CatalogCategoryItem>> createCategoryItem({
    required String name,
    String? description,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Category name is required.');
    if (_categoryItems.any((c) => c.name.toLowerCase() == trimmed.toLowerCase())) {
      throw ArgumentError('Category "$trimmed" already exists.');
    }
    _categoryItems.add(
      CatalogCategoryItem(
        id: 'cat_${_nextSeq++}',
        name: trimmed,
        description: description?.trim() ?? '',
      ),
    );
    return List.unmodifiable(_categoryItems);
  }

  @override
  Future<List<CatalogCategoryItem>> updateCategoryItem({
    required String id,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Category name is required.');
    final duplicate = _categoryItems.any(
      (c) => c.id != id && c.name.toLowerCase() == trimmed.toLowerCase(),
    );
    if (duplicate) {
      throw ArgumentError('Category "$trimmed" already exists.');
    }
    final idx = _categoryItems.indexWhere((c) => c.id == id);
    if (idx == -1) throw StateError('Category not found.');
    _categoryItems[idx] = _categoryItems[idx].copyWith(name: trimmed);
    return List.unmodifiable(_categoryItems);
  }

  @override
  Future<List<CatalogCategoryItem>> deleteCategoryItem(String id) async {
    final target = _categoryItems.where((c) => c.id == id).firstOrNull;
    if (target != null && target.isDefault) {
      throw ArgumentError('Default system categories cannot be deleted.');
    }
    _categoryItems.removeWhere((c) => c.id == id);
    return List.unmodifiable(_categoryItems);
  }

  @override
  Future<List<String>> getPredefinedShopCategories() async => const [
        'Electronics & Mobiles',
        'Groceries & Supermart',
        'Pharmacy & Wellness',
        'Fashion & Apparel',
        'Hardware & Electrical',
        'Stationery & Books',
        'Bakery & Dairy',
        'Home & Kitchen',
      ];

  @override
  Future<List<String>> getCustomUnits() async =>
      _unitItems.map((u) => u.name).toList(growable: false);

  @override
  Future<List<String>> addUnit(String name) async {
    await createUnitItem(name: name, shortName: name);
    return getCustomUnits();
  }

  @override
  Future<List<String>> removeUnit(String name) async {
    _unitItems.removeWhere((u) => u.name == name);
    return getCustomUnits();
  }

  @override
  Future<List<CatalogUnitItem>> getUnitItems() async =>
      List.unmodifiable(_unitItems);

  @override
  Future<List<CatalogUnitItem>> createUnitItem({
    required String name,
    required String shortName,
    String? description,
    List<CatalogUnitSubUnit> subUnits = const [],
  }) async {
    final trimmed = name.trim();
    final trimmedShort = shortName.trim().isEmpty ? trimmed : shortName.trim();
    if (trimmed.isEmpty) throw ArgumentError('Unit name is required.');
    if (_unitItems.any((u) => u.name.toLowerCase() == trimmed.toLowerCase())) {
      throw ArgumentError('Unit "$trimmed" already exists.');
    }
    _unitItems.add(
      CatalogUnitItem(
        id: 'unit_${_nextSeq++}',
        name: trimmed,
        shortName: trimmedShort,
        description: description?.trim() ?? '',
        subUnits: subUnits,
      ),
    );
    return List.unmodifiable(_unitItems);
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
    final duplicate = _unitItems.any(
      (u) => u.id != id && u.name.toLowerCase() == trimmed.toLowerCase(),
    );
    if (duplicate) {
      throw ArgumentError('Unit "$trimmed" already exists.');
    }
    final idx = _unitItems.indexWhere((u) => u.id == id);
    if (idx == -1) throw StateError('Unit not found.');
    _unitItems[idx] = _unitItems[idx].copyWith(
      name: trimmed,
      shortName: shortName.trim().isEmpty ? trimmed : shortName.trim(),
      subUnits: subUnits,
    );
    return List.unmodifiable(_unitItems);
  }

  @override
  Future<List<CatalogUnitItem>> deleteUnitItem(String id) async {
    final target = _unitItems.where((u) => u.id == id).firstOrNull;
    if (target != null && target.isDefault) {
      throw ArgumentError('Default system units cannot be deleted.');
    }
    _unitItems.removeWhere((u) => u.id == id);
    return List.unmodifiable(_unitItems);
  }

  @override
  Future<List<CustomFieldDefinition>> getCustomFields(
    CustomFieldScope scope, {
    String? categoryId,
    String search = '',
    String? fieldType,
  }) async {
    final list = _customFieldsByScope[scope] ?? const <CustomFieldDefinition>[];
    final q = search.trim().toLowerCase();
    return list.where((f) {
      if (categoryId == 'global' && f.categoryId != null) return false;
      if (categoryId != null &&
          categoryId != 'ALL' &&
          categoryId != 'global' &&
          f.categoryId != categoryId) {
        return false;
      }
      if (fieldType != null &&
          fieldType != 'ALL' &&
          f.type != fieldType) {
        return false;
      }
      if (q.isNotEmpty &&
          !f.labelName.toLowerCase().contains(q) &&
          !f.fieldName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  @override
  Future<CustomFieldDefinition> createCustomField(
    CustomFieldScope scope,
    CustomFieldDefinition field,
  ) async {
    final label = field.labelName.trim();
    if (label.isEmpty) {
      throw ArgumentError('Field label is required.');
    }
    if (field.type == 'select' && field.options.isEmpty) {
      throw ArgumentError('Provide at least one option for dropdown fields.');
    }
    final list = _customFieldsByScope.putIfAbsent(scope, () => []);
    final slug = field.fieldName.trim().isEmpty
        ? CustomFieldDefinition.toSnakeCase(label)
        : field.fieldName.trim();
    final duplicate = list.any(
      (f) =>
          f.labelName.trim().toLowerCase() == label.toLowerCase() ||
          f.fieldName.trim().toLowerCase() == slug.toLowerCase(),
    );
    if (duplicate) {
      throw ArgumentError('Custom field "$label" ($slug) already exists.');
    }
    final created = field.copyWith(
      id: 'cf_${_nextSeq++}',
      fieldName: slug,
      labelName: label,
    );
    list.add(created);
    return created;
  }

  @override
  Future<CustomFieldDefinition> updateCustomField(
    CustomFieldScope scope,
    CustomFieldDefinition field,
  ) async {
    final list = _customFieldsByScope[scope] ?? [];
    final idx = list.indexWhere((f) => f.id == field.id);
    if (idx == -1) throw StateError('Custom field not found.');
    final existing = list[idx];
    final next = field.copyWith(
      type: existing.isInUse ? existing.type : field.type,
    );
    list[idx] = next;
    return next;
  }

  @override
  Future<void> deleteCustomField(CustomFieldScope scope, String fieldId) async {
    final list = _customFieldsByScope[scope] ?? [];
    list.removeWhere((f) => f.id == fieldId);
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
  Future<SubscriptionState> startFreeTrial({String planId = 'basic'}) async {
    final plan = _subscription.availablePlans.firstWhere(
      (p) => p.id == planId,
      orElse: () => _subscription.availablePlans.first,
    );
    await _employeeRepo.updateSeatQuotaForTest(
      maxUsers: plan.maxUsers,
      isExpired: false,
    );
    _subscription = _subscription.copyWith(
      activePlanId: plan.id,
      planName: plan.name,
      status: SubscriptionStatus.trialing,
      cycle: SubscriptionCycle.monthly,
      trialAvailable: false,
      cancelAtPeriodEnd: false,
      nextBillingDate: DateTime.now().add(const Duration(days: 14)),
    );
    return getSubscriptionState();
  }

  @override
  Future<RazorpayOrderInit> createRazorpayOrder({
    required String planId,
    required SubscriptionCycle cycle,
    Map<String, int> addons = const {},
  }) async {
    final plan = _subscription.availablePlans.firstWhere(
      (p) => p.id == planId,
      orElse: () => throw ArgumentError('Selected plan does not exist.'),
    );
    var subtotal = plan.priceForCycle(cycle);
    for (final entry in addons.entries) {
      if (entry.value <= 0) continue;
      final addon = _subscription.availableAddons
          .where((a) => a.id == entry.key)
          .firstOrNull;
      if (addon == null) continue;
      final isComplimentary =
          addon.id == 'verified_badge' &&
          plan.id == 'basic' &&
          (cycle == SubscriptionCycle.annual ||
              cycle == SubscriptionCycle.biennial);
      if (isComplimentary) continue;
      var unitCost = addon.price;
      if (addon.billingCycle == 'monthly') {
        if (cycle == SubscriptionCycle.annual) unitCost *= 10;
        if (cycle == SubscriptionCycle.biennial) unitCost *= 20;
      } else if (addon.billingCycle == 'year' &&
          cycle == SubscriptionCycle.biennial) {
        unitCost *= 2;
      }
      subtotal += unitCost * entry.value;
    }
    final totalWithGst = subtotal * (1 + (_subscription.gstRate / 100.0));
    return RazorpayOrderInit(
      orderId: 'order_mock_${DateTime.now().millisecondsSinceEpoch}',
      keyId: 'rzp_test_inventq',
      amountInPaise: (totalWithGst * 100).round(),
      mockPayment: true,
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
    if (orderId.trim().isEmpty || paymentId.trim().isEmpty) {
      throw ArgumentError('Payment verification credentials are incomplete.');
    }
    final activeItems = <SubscriptionActiveAddon>[];
    for (final entry in addons.entries) {
      if (entry.value <= 0) continue;
      final meta = _subscription.availableAddons
          .where((a) => a.id == entry.key)
          .firstOrNull;
      activeItems.add(
        SubscriptionActiveAddon(
          addonId: entry.key,
          name: meta?.name ?? entry.key,
          quantity: entry.value,
          price: meta?.price ?? 0,
        ),
      );
    }
    _subscription = _subscription.copyWith(
      activeAddons: addons,
      activeAddonItems: activeItems,
    );
    return switchPlan(planId, cycle);
  }

  @override
  Future<SubscriptionState> getSubscriptionState() async {
    final staff = await _employeeRepo.getEmployees();
    final products = await _productRepo.getProducts();
    final currentPlan = _subscription.availablePlans
        .where((p) => p.id == _subscription.activePlanId)
        .firstOrNull;

    final updatedUsage = PlanUsageMetrics(
      currentUsers: staff.length,
      maxUsers: currentPlan?.maxUsers ?? _subscription.usage.maxUsers,
      currentLocations: _subscription.usage.currentLocations,
      maxLocations: currentPlan?.maxLocations ?? _subscription.usage.maxLocations,
      currentSkus: products.length,
      maxSkus: currentPlan?.maxSkus ?? _subscription.usage.maxSkus,
      currentDigitalStores: _subscription.usage.currentDigitalStores,
      maxDigitalStores:
          currentPlan?.maxDigitalStores ?? _subscription.usage.maxDigitalStores,
    );

    _subscription = _subscription.copyWith(usage: updatedUsage);
    return _subscription;
  }

  @override
  Future<SubscriptionState> switchPlan(String planId, SubscriptionCycle cycle) async {
    final plan = _subscription.availablePlans.firstWhere(
      (p) => p.id == planId,
      orElse: () => throw ArgumentError('Selected plan does not exist.'),
    );
    final prevPlanName = _subscription.planName;
    final price = plan.priceForCycle(cycle);
    final gstAmount = double.parse((price * (_subscription.gstRate / 100.0)).toStringAsFixed(2));
    final totalWithGst = double.parse((price + gstAmount).toStringAsFixed(2));

    await _employeeRepo.updateSeatQuotaForTest(maxUsers: plan.maxUsers, isExpired: false);

    final tx = SubscriptionTransaction(
      id: 'tx_$_nextTxSeq',
      receiptNo: 'SUB-2026-0${100 + _nextTxSeq}',
      planName: plan.name,
      cycle: cycle,
      amount: totalWithGst,
      gstAmount: gstAmount,
      taxNote: 'Incl. ${_subscription.gstRate.toStringAsFixed(0)}% GST',
      status: 'PAID',
      createdAt: DateTime.now(),
      planId: plan.id,
      paymentMethod: 'Razorpay Online',
      paymentReference: 'pay_mock_${DateTime.now().millisecondsSinceEpoch}',
    );
    _nextTxSeq++;

    _subscription = _subscription.copyWith(
      activePlanId: plan.id,
      planName: plan.name,
      status: SubscriptionStatus.active,
      cycle: cycle,
      basePrice: price,
      totalPrice: totalWithGst,
      cancelAtPeriodEnd: false,
      nextBillingDate: DateTime.now().add(
        Duration(
          days: cycle == SubscriptionCycle.monthly
              ? 30
              : cycle == SubscriptionCycle.annual
                  ? 365
                  : 730,
        ),
      ),
      transactions: [tx, ..._subscription.transactions],
    );

    _recordAudit(
      module: AuditModule.settings,
      actionTitle: 'Changed Subscription Plan',
      summary: 'Switched to ${plan.name} (${cycle.label}).',
      diffs: [
        AuditFieldDiff(field: 'Plan', beforeValue: prevPlanName, afterValue: plan.name),
      ],
    );
    return getSubscriptionState();
  }

  @override
  Future<SubscriptionState> toggleCancelRenewal() async {
    _subscription = _subscription.copyWith(
      cancelAtPeriodEnd: !_subscription.cancelAtPeriodEnd,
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
    final q = query.trim().toLowerCase();
    final filtered = _auditLogs.where((entry) {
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
        final haystack =
            '${entry.actorName} ${entry.actionTitle} ${entry.summary} ${entry.module.label}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
    filtered.sort(
      (a, b) => sortDescending
          ? b.timestamp.compareTo(a.timestamp)
          : a.timestamp.compareTo(b.timestamp),
    );
    return filtered;
  }
}
