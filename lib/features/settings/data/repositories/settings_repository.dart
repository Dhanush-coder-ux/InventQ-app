import '../../../employees/data/repositories/employee_repository.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../models/settings_model.dart';

abstract class ISettingsRepository {
  Future<GstConfigSettings> getGstConfig();
  Future<GstConfigSettings> saveGstConfig(GstConfigSettings config);

  Future<ReceiptTemplateConfig> getReceiptTemplate();
  Future<ReceiptTemplateConfig> saveReceiptTemplate(ReceiptTemplateConfig template);

  Future<List<PrinterDeviceConfig>> getPrinters();
  Future<PrinterDeviceConfig> savePrinter(PrinterDeviceConfig printer);
  Future<void> deletePrinter(String id);
  Future<void> setDefaultPrinter(String id);
  Future<PrinterDeviceConfig> runTestPrint(String id);

  Future<List<IdPrefixConfig>> getIdPrefixes();
  Future<List<IdPrefixConfig>> saveIdPrefixes(List<IdPrefixConfig> prefixes);

  Future<List<String>> getCustomCategories();
  Future<List<String>> addCategory(String name);
  Future<List<String>> removeCategory(String name);

  Future<List<String>> getCustomUnits();
  Future<List<String>> addUnit(String name);
  Future<List<String>> removeUnit(String name);

  Future<SubscriptionState> getSubscriptionState();
  Future<SubscriptionState> switchPlan(String planId, SubscriptionCycle cycle);
  Future<SubscriptionState> toggleCancelRenewal();

  Future<List<AuditLogEntry>> getAuditLogs({AuditModule? module, String query = ''});
}

class MockSettingsRepository implements ISettingsRepository {
  final IEmployeeRepository _employeeRepo;
  final IProductRepository _productRepo;

  GstConfigSettings _gstConfig = const GstConfigSettings();
  ReceiptTemplateConfig _receiptTemplate = const ReceiptTemplateConfig();
  final List<PrinterDeviceConfig> _printers = [];
  List<IdPrefixConfig> _idPrefixes = [];
  final List<String> _categories = [
    'Electronics & Mobiles',
    'Audio & Accessories',
    'Groceries & Staples',
    'Personal Care',
    'Beverages',
  ];
  final List<String> _units = ['Pcs', 'Box', 'Kg', 'Litre', 'Pack'];
  late SubscriptionState _subscription;
  final List<AuditLogEntry> _auditLogs = [];
  int _nextPrinterId = 4;
  int _nextTxSeq = 3;

  MockSettingsRepository(this._employeeRepo, this._productRepo) {
    _seedInitialSettings();
  }

  void _seedInitialSettings() {
    final now = DateTime.now();

    _printers.addAll([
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
    ]);

    _idPrefixes = const [
      IdPrefixConfig(moduleId: 'purchase', label: 'Purchase', prefix: 'PUR', startFrom: 1),
      IdPrefixConfig(
        moduleId: 'stock_movement',
        label: 'Stock Movement',
        prefix: 'SMV',
        startFrom: 1,
      ),
      IdPrefixConfig(
        moduleId: 'inventory',
        label: 'Inventory Adjustment',
        prefix: 'INV',
        startFrom: 1,
      ),
      IdPrefixConfig(moduleId: 'customer', label: 'Customer', prefix: 'CUS', startFrom: 1),
      IdPrefixConfig(moduleId: 'supplier', label: 'Supplier', prefix: 'SUP', startFrom: 1),
      IdPrefixConfig(moduleId: 'employee', label: 'Employee', prefix: 'EMP', startFrom: 1),
      IdPrefixConfig(moduleId: 'order', label: 'Order', prefix: 'ORD', startFrom: 1),
      IdPrefixConfig(moduleId: 'billing', label: 'Billing', prefix: 'BIL', startFrom: 1),
    ];

    const plans = [
      SubscriptionPlanItem(
        id: 'digital_store',
        name: 'Digital Store',
        tagline: 'For online-only storefronts & local orders',
        monthlyPrice: 299,
        annualPrice: 2990,
        biennialPrice: 5380,
        maxUsers: 1,
        maxLocations: 1,
        maxSkus: 250,
        maxDigitalStores: 1,
        features: [
          'Live Digital Storefront & QR link',
          'Unlimited online orders',
          'Store pickup & local delivery zones',
        ],
      ),
      SubscriptionPlanItem(
        id: 'basic',
        name: 'Basic POS',
        tagline: '1 Admin + 1 Biller for single retail counters',
        monthlyPrice: 599,
        annualPrice: 5990,
        biennialPrice: 10780,
        maxUsers: 2,
        maxLocations: 1,
        maxSkus: 1000,
        maxDigitalStores: 1,
        features: [
          'POS Billing & GST Invoices',
          '1 Admin + 1 Biller seat',
          '1,000 SKUs with stock alerts',
        ],
      ),
      SubscriptionPlanItem(
        id: 'pro',
        name: 'Pro Retail Plan',
        tagline: 'Complete omnichannel ERP for growing stores',
        monthlyPrice: 1199,
        annualPrice: 11990,
        biennialPrice: 21580,
        maxUsers: 5,
        maxLocations: 3,
        maxSkus: 10000,
        maxDigitalStores: 2,
        badge: 'MOST POPULAR',
        features: [
          'Up to 5 team members & RBAC',
          'Multi-branch support (3 shops)',
          'Batch, Serial, PO & GRN workflows',
          'Thermal Bluetooth & LAN printers',
        ],
      ),
    ];

    _subscription = SubscriptionState(
      activePlanId: 'pro',
      planName: 'Pro Retail Plan',
      status: SubscriptionStatus.active,
      cycle: SubscriptionCycle.annual,
      nextBillingDate: now.add(const Duration(days: 245)),
      usage: const PlanUsageMetrics(
        currentUsers: 4,
        maxUsers: 5,
        currentLocations: 2,
        maxLocations: 3,
        currentSkus: 8,
        maxSkus: 10000,
        currentDigitalStores: 1,
        maxDigitalStores: 2,
      ),
      availablePlans: plans,
      transactions: [
        SubscriptionTransaction(
          id: 'tx_1',
          receiptNo: 'SUB-2026-0092',
          planName: 'Pro Retail Plan',
          cycle: SubscriptionCycle.annual,
          amount: 11990,
          status: 'PAID',
          createdAt: now.subtract(const Duration(days: 120)),
        ),
        SubscriptionTransaction(
          id: 'tx_2',
          receiptNo: 'SUB-2025-0411',
          planName: 'Basic POS',
          cycle: SubscriptionCycle.monthly,
          amount: 599,
          status: 'PAID',
          createdAt: now.subtract(const Duration(days: 150)),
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
  Future<ReceiptTemplateConfig> getReceiptTemplate() async => _receiptTemplate;

  @override
  Future<ReceiptTemplateConfig> saveReceiptTemplate(ReceiptTemplateConfig template) async {
    _receiptTemplate = template;
    _recordAudit(
      module: AuditModule.settings,
      actionTitle: 'Updated Receipt Template',
      summary: 'Configured ${template.paperWidth.label} receipt (${template.copies} copy/copies).',
    );
    return _receiptTemplate;
  }

  @override
  Future<List<PrinterDeviceConfig>> getPrinters() async => List.unmodifiable(_printers);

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
  Future<List<String>> getCustomCategories() async => List.unmodifiable(_categories);

  @override
  Future<List<String>> addCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Category name is required.');
    if (!_categories.any((c) => c.toLowerCase() == trimmed.toLowerCase())) {
      _categories.add(trimmed);
    }
    return List.unmodifiable(_categories);
  }

  @override
  Future<List<String>> removeCategory(String name) async {
    _categories.removeWhere((c) => c == name);
    return List.unmodifiable(_categories);
  }

  @override
  Future<List<String>> getCustomUnits() async => List.unmodifiable(_units);

  @override
  Future<List<String>> addUnit(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Unit name is required.');
    if (!_units.any((u) => u.toLowerCase() == trimmed.toLowerCase())) {
      _units.add(trimmed);
    }
    return List.unmodifiable(_units);
  }

  @override
  Future<List<String>> removeUnit(String name) async {
    _units.removeWhere((u) => u == name);
    return List.unmodifiable(_units);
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

    await _employeeRepo.updateSeatQuotaForTest(maxUsers: plan.maxUsers, isExpired: false);

    final tx = SubscriptionTransaction(
      id: 'tx_$_nextTxSeq',
      receiptNo: 'SUB-2026-0${100 + _nextTxSeq}',
      planName: plan.name,
      cycle: cycle,
      amount: price,
      status: 'PAID',
      createdAt: DateTime.now(),
    );
    _nextTxSeq++;

    _subscription = _subscription.copyWith(
      activePlanId: plan.id,
      planName: plan.name,
      status: SubscriptionStatus.active,
      cycle: cycle,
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
  Future<List<AuditLogEntry>> getAuditLogs({AuditModule? module, String query = ''}) async {
    final q = query.trim().toLowerCase();
    return _auditLogs.where((entry) {
      if (module != null && entry.module != module) return false;
      if (q.isNotEmpty) {
        final haystack =
            '${entry.actorName} ${entry.actionTitle} ${entry.summary} ${entry.module.label}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }
}
