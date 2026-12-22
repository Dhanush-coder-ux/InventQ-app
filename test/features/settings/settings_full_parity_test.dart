import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/services/document_field_resolver.dart';
import 'package:mobile_app/features/billing/data/services/receipt_print_service.dart';
import 'package:mobile_app/features/billing/presentation/screens/invoice_preview_screen.dart';
import 'package:mobile_app/features/billing/presentation/widgets/thermal_receipt_view.dart';
import 'package:mobile_app/features/customers/data/models/custom_field.dart' as cf;
import 'package:mobile_app/features/employees/data/repositories/api_employee_repository.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/products/presentation/controllers/product_controller.dart';
import 'package:mobile_app/features/purchases/data/providers/purchase_providers.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_form_screen.dart';
import 'package:mobile_app/features/sales/data/models/sale_record_model.dart';
import 'package:mobile_app/features/settings/data/mappers/settings_dto_mapper.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/providers/settings_providers.dart';
import 'package:mobile_app/features/settings/data/repositories/api_settings_repository.dart';
import 'package:mobile_app/features/settings/data/repositories/printer_settings_store.dart';
import 'package:mobile_app/features/settings/presentation/screens/activity_log_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/custom_fields_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/receipt_printer_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/subscription_plans_screen.dart';

typedef _ReqHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttp implements HttpClientAdapter {
  final _ReqHandler handler;

  _FakeHttp(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(dynamic body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ApiSettingsRepository _buildApiRepo(_ReqHandler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeHttp(handler)
    ..interceptors.add(ErrorInterceptor());
  final client = ApiClient(dio);
  return ApiSettingsRepository(
    apiClient: client,
    employeeRepository: ApiEmployeeRepository(
      apiClient: client,
      shopIdGetter: () => 'shop_1',
    ),
    productRepository: ApiProductRepository(
      apiClient: client,
      shopIdGetter: () => 'shop_1',
    ),
    shopIdGetter: () => 'shop_1',
    userIdGetter: () => 'usr_1',
    printerStore: PrinterSettingsStore(),
  );
}

class _MutableMockProductRepo extends MockProductRepository {
  final List<String> _cats = ['Electronics', 'Grocery'];
  final List<String> _units = ['Piece', 'Kilogram'];

  @override
  Future<List<String>> getCategories() async => List.unmodifiable(_cats);

  @override
  Future<List<String>> getUnits() async => List.unmodifiable(_units);

  void addDynamicCategory(String name) => _cats.add(name);
  void addDynamicUnit(String name) => _units.add(name);
}

SaleRecordModel _sampleSale({Map<String, String> customValues = const {}}) {
  return SaleRecordModel(
    id: 'sale_1',
    uiId: 'INV-2026-0001',
    date: DateTime(2026, 12, 2, 10, 30),
    billingType: 'INVOICE',
    items: const [
      SaleItemModel(
        id: 'line_1',
        productId: 'prod_1',
        name: 'Thermal Barcode Scanner',
        barcode: 'SCAN889',
        hsnCode: '84716090',
        mrp: 2499.0,
        batchName: 'B09',
        quantity: 2,
        unitPrice: 1000.0,
        finalInclusive: 2000.0,
        taxableValue: 1694.92,
        gstRate: 18.0,
        gstAmount: 305.08,
        unit: 'pcs',
      ),
    ],
    calculationInfos: const BillTotals(
      baseSubtotal: 2000.0,
      subtotal: 2000.0,
      productDiscountTotal: 0.0,
      lineDiscountTotal: 0.0,
      billDiscountTotal: 0.0,
      totalDiscountGiven: 0.0,
      totalTaxable: 1694.92,
      totalGst: 305.08,
      gross: 2000.0,
      roundOff: 0.0,
      payable: 2000.0,
      totalMrp: 4998.0,
      totalSavings: 0.0,
      totalQty: 2,
      taxGroups: [
        TaxGroupBreakdown(
          rate: 18.0,
          taxable: 1694.92,
          gstAmount: 305.08,
          cgst: 152.54,
          sgst: 152.54,
        ),
      ],
    ),
    paymentInfos: const {'UPI': 2000.0},
    additionalInfos: customValues.isEmpty
        ? const {}
        : {'custom_field_values': customValues},
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Phase 2–5 Settings Parity & Cross-Module Integration', () {
    test('ShopProfile update payload is flat (PATCH contract) and excludes legacy blobs', () {
      const profile = ShopProfileDetails(
        id: 'shop_1',
        name: 'Fresh Mart',
        categories: ['Grocery'],
        fullAddress: '42 MG Road',
        mobileNumbers: ['9876543210'],
        isGstRegistered: true,
        gstin: '29abcde1234f1z5',
        description: 'Daily needs',
        zipCode: '560001',
        landmark: 'Near Metro',
        latitude: 12.9,
        longitude: 77.6,
        rawAdditionalInfos: {
          'logo_url': 'https://cdn.example/logo.png',
          'banner_url': 'https://cdn.example/banner.png',
        },
      );
      final payload = SettingsDtoMapper.shopProfileToUpdatePayload(profile);
      expect(payload['name'], 'Fresh Mart');
      expect(payload['category'], 'Grocery');
      expect(payload['categories'], ['Grocery']);
      expect(payload['address'], '42 MG Road');
      expect(payload['phone'], '9876543210');
      expect(payload['is_gst_registered'], isTrue);
      expect(payload['gst_number'], '29ABCDE1234F1Z5');
      expect(payload['description'], 'Daily needs');
      expect(payload['zip_code'], '560001');
      expect(payload['landmark'], 'Near Metro');
      expect(payload['latitude'], 12.9);
      expect(payload['longitude'], 77.6);
      expect(payload.containsKey('logo_url'), isFalse);
      expect(payload.containsKey('banner_url'), isFalse);
      expect(payload.containsKey('business_infos'), isFalse);
      expect(payload.containsKey('additional_infos'), isFalse);
      expect(payload.containsKey('id'), isFalse);
    });

    test('Dropdown Settings duplicate check & unit sub-unit editing + Product provider refresh', () async {
      final prodRepo = _MutableMockProductRepo();
      final container = ProviderContainer(
        overrides: [productRepositoryProvider.overrideWithValue(prodRepo)],
      );
      addTearDown(container.dispose);

      final repo = container.read(settingsRepositoryProvider);
      await repo.createCategoryItem(name: 'Frozen Foods');
      await expectLater(
        repo.createCategoryItem(name: 'frozen foods'),
        throwsArgumentError,
      );

      final units = await repo.createUnitItem(
        name: 'Crate',
        shortName: 'CRT',
        subUnits: const [CatalogUnitSubUnit(name: 'Half Crate', factor: 0.5)],
      );
      final created = units.last;
      final updatedUnits = await repo.updateUnitItem(
        id: created.id,
        name: 'Master Crate',
        shortName: 'MCRT',
        subUnits: const [CatalogUnitSubUnit(name: 'Dozen Pack', factor: 12)],
      );
      final edited = updatedUnits.firstWhere((u) => u.id == created.id);
      expect(edited.name, 'Master Crate');
      expect(edited.shortName, 'MCRT');
      expect(edited.subUnits.single.name, 'Dozen Pack');
      expect(edited.subUnits.single.factor, 12);

      // Verify productCategoriesProvider & productUnitsProvider re-fetch on settingsDataVersionProvider bump
      expect(await container.read(productCategoriesProvider.future), ['Electronics', 'Grocery']);
      prodRepo.addDynamicCategory('Beverages');
      prodRepo.addDynamicUnit('Master Crate');
      container.read(settingsDataVersionProvider.notifier).state++;
      expect(await container.read(productCategoriesProvider.future), contains('Beverages'));
      expect(await container.read(productUnitsProvider.future), contains('Master Crate'));
    });

    test('Custom Fields support cascade delete, duplicate protection, and select options in customer/purchase model', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final repo = container.read(settingsRepositoryProvider);

      final created = await repo.createCustomField(
        CustomFieldScope.product,
        const CustomFieldDefinition(
          id: '',
          fieldName: 'batch_grade',
          labelName: 'Batch Grade',
          type: 'select',
          options: ['A', 'B'],
          hasValues: true,
          usageCount: 3,
        ),
      );
      await expectLater(
        repo.createCustomField(
          CustomFieldScope.product,
          const CustomFieldDefinition(
            id: '',
            fieldName: 'batch_grade',
            labelName: 'Batch Grade',
          ),
        ),
        throwsArgumentError,
      );

      // Cascade delete succeeds (matching React behavior where modal warns instead of blocking)
      await repo.deleteCustomField(CustomFieldScope.product, created.id);
      final remaining = await repo.getCustomFields(CustomFieldScope.product);
      expect(remaining.any((f) => f.id == created.id), isFalse);

      // Verify cf.CustomFieldDefinition parses select & options
      final custCf = cf.CustomFieldDefinition.fromJson({
        'id': 'cf_sel',
        'field_name': 'tier',
        'label_name': 'Customer Tier',
        'type': 'select',
        'options': ['Gold', 'Silver'],
        'default_value': 'Silver',
        'required': true,
      });
      expect(custCf.type, cf.CustomFieldType.select);
      expect(custCf.options, ['Gold', 'Silver']);
      expect(custCf.defaultValue, 'Silver');
    });

    test('GST Configuration automatically syncs purchaseSettingsProvider', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(settingsRepositoryProvider).saveGstConfig(
        const GstConfigSettings(
          isGstRegistered: false,
          legalBusinessName: 'Exempt Traders',
        ),
      );
      container.read(settingsDataVersionProvider.notifier).state++;
      await container.read(gstConfigProvider.future);
      expect(container.read(purchaseSettingsProvider).isGstRegistered, isFalse);
    });

    test('Invoice & Bill PDF generation honors InvoiceTemplateSettingsData, custom fields, QR & GST', () async {
      late PdfPageFormat capturedFormat;
      late Uint8List capturedBytes;
      final svc = ReceiptPrintService(
        layoutPdf: ({required bytes, required name, required format}) async {
          capturedBytes = bytes;
          capturedFormat = format;
          return true;
        },
      );
      final sale = _sampleSale(customValues: {'veh_1': 'KA-01-XY-9999'});
      const invCfg = InvoiceTemplateSettingsData(
        template: InvoiceTemplateStyle.forestGreen,
        paperSize: InvoicePaperSize.a5,
        orientation: InvoiceOrientation.landscape,
        showUpiQr: true,
        upiId: 'freshmart@okaxis',
        amountInWords: true,
        fields: [
          DocumentCustomField(
            id: 'veh_1',
            label: 'Vehicle No',
            placement: 'customer',
            mode: 'ask',
          ),
          DocumentCustomField(
            id: 'hsn_col',
            label: 'HSN',
            placement: 'item',
            itemSource: 'product',
            attr: 'hsn',
            itemShow: 'column',
          ),
        ],
      );

      final res = await svc.printSale(
        sale: sale,
        shopInfo: const ShopPrintMetadata(
          name: 'Fresh Mart',
          address: 'MG Road',
          gstin: '29ABCDE1234F1Z5',
          phone: '9876543210',
        ),
        invoiceSettings: invCfg,
        gstConfig: const GstConfigSettings(isGstRegistered: true),
        isInvoice: true,
      );
      expect(res.success, isTrue);
      expect(capturedFormat, PdfPageFormat.a5.landscape);
      expect(utf8.decode(capturedBytes.take(4).toList(), allowMalformed: true), '%PDF');

      // Thermal Bill PDF honors ReceiptTemplateConfig & 58mm paper
      late PdfPageFormat billFormat;
      final billSvc = ReceiptPrintService(
        layoutPdf: ({required bytes, required name, required format}) async {
          billFormat = format;
          return bytes.length > 500;
        },
      );
      final billRes = await billSvc.printSale(
        sale: sale,
        shopInfo: const ShopPrintMetadata(name: 'Fresh Mart', address: 'MG Road'),
        template: const ReceiptTemplateConfig(
          paperWidth: PaperWidth.mm58,
          showCashier: true,
          cashierName: 'Asha',
          showTokenNo: true,
          showWords: true,
          showUpiQr: true,
          upiId: 'freshmart@okaxis',
        ),
        isInvoice: false,
      );
      expect(billRes.success, isTrue);
      expect(billFormat, PdfPageFormat.roll57);

      expect(DocumentFieldResolver.amountInWordsInr(2000), 'Two Thousand Rupees Only');
    });

    test('Activity Log mapper unpacks details changes, Python literals, lines and metadata', () async {
      final repo = _buildApiRepo((req) async {
        if (req.path == '/activity-logs/shop/shop_1') {
          return _jsonBody({
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'evt_1',
                'shop_id': 'shop_1',
                'actor_id': 'u1',
                'actor_name': 'Dhanush',
                'actor_role': 'owner',
                'service_name': 'supplier',
                'action': 'UPDATE',
                'entity_type': 'Supplier',
                'entity_id': 'sup_1',
                'entity_ui_id': 'SUP-0012',
                'summary': 'Updated supplier',
                'created_at': '2026-12-02T10:00:00Z',
                'details': {
                  'entity_name': 'Metro Wholesale',
                  'changes': [
                    {
                      'field': 'contact_infos',
                      'before': "{'gst_number': '29AAAAA0000A1Z5'}",
                      'after': "{'gst_number': '33BBBBB1111B1Z6'}",
                    },
                    {'field': 'status', 'before': 'DRAFT', 'after': 'ACTIVE'},
                  ],
                  'lines': [
                    {'name': 'Rice', 'qty': '2', 'value': '100'},
                  ],
                  'meta': {'customer_name': 'Ravi', 'payment_mode': 'UPI'},
                },
              },
            ],
          });
        }
        return _jsonBody({});
      });

      final logs = await repo.getAuditLogs();
      final log = logs.single;
      expect(log.recordUiId, 'SUP-0012');
      expect(log.entityName, 'Metro Wholesale');
      expect(log.actorRole, 'Owner');
      expect(log.module, AuditModule.customer);
      expect(log.action, 'update');
      expect(log.customerName, 'Ravi');
      expect(log.paymentSummary, 'UPI');
      expect(log.detailLines.single, contains('Rice × 2'));
      final gstDiff = log.diffs.firstWhere((d) => d.field == 'Gst Number');
      expect(gstDiff.beforeValue, '29AAAAA0000A1Z5');
      expect(gstDiff.afterValue, '33BBBBB1111B1Z6');
      expect(
        log.diffs.any((d) => d.field == 'Status' && d.afterValue == 'ACTIVE'),
        isTrue,
      );
    });

    test('Keyboard Shortcuts blocks conflicting key combinations', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final repo = container.read(settingsRepositoryProvider);
      await expectLater(
        repo.updateShortcutKey('nav_products', 'alt+d'),
        throwsArgumentError,
      );
    });
  });

  group('Widget Integration Verification', () {
    testWidgets('PurchaseFormScreen renders Purchase Custom Fields configured in Settings', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: PurchaseFormScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Custom Fields (2)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Custom Fields (2)'), findsOneWidget);
      expect(find.text('E-Way Bill Number'), findsOneWidget);
    });

    testWidgets('CustomFieldsSettingsScreen shows Cascade Delete warning for in-use field', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(settingsRepositoryProvider).createCustomField(
        CustomFieldScope.product,
        const CustomFieldDefinition(
          id: '',
          fieldName: 'warranty_note',
          labelName: 'Warranty Note',
          hasValues: true,
          usageCount: 4,
        ),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CustomFieldsSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Warranty Note'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final deleteIcons = find.byIcon(Icons.delete_outline);
      await tester.tap(deleteIcons.last);
      await tester.pumpAndSettle();

      expect(find.text('Cascade Delete Custom Field?'), findsOneWidget);
      expect(find.textContaining('Used in 4 record(s)'), findsOneWidget);
      await tester.tap(find.text('Permanently Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Warranty Note'), findsNothing);
    });

    testWidgets('InvoicePreviewScreen & ThermalReceiptView reflect template settings and ActivityLogScreen expands diffs', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: InvoicePreviewScreen(sale: _sampleSale())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await container.read(settingsRepositoryProvider).saveInvoiceTemplateSettings(
          const InvoiceTemplateSettingsData(
            template: InvoiceTemplateStyle.classic,
            paperSize: InvoicePaperSize.a5,
            orientation: InvoiceOrientation.landscape,
            signatureName: 'Karthik Rao',
            amountInWords: true,
            footerThanks: 'Appreciate your business!',
          ),
        );
      });
      container.read(settingsDataVersionProvider.notifier).state++;
      await tester.runAsync(() => container.read(invoiceTemplateProvider.future));
      await tester.pumpAndSettle();
      expect(find.textContaining('A5 Compact · Landscape'), findsOneWidget);
      expect(find.text('Karthik Rao'), findsOneWidget);
      expect(find.text('Appreciate your business!'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ThermalReceiptView(
                  sale: _sampleSale(),
                  template: const ReceiptTemplateConfig(
                    showCashier: true,
                    cashierName: 'Ramesh',
                    showTokenNo: true,
                    footerNote: 'Visit Soon!',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Cashier: Ramesh'), findsOneWidget);
      expect(find.textContaining('Token:'), findsOneWidget);
      expect(find.text('Visit Soon!'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ActivityLogScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All Actions'), findsOneWidget);
      expect(find.text('Total Events'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ReceiptPrinterSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Native BT/USB SDK Missing'), findsWidgets);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SubscriptionPlansScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Billing History').first);
      await tester.pumpAndSettle();
      expect(find.text('Active Plan'), findsOneWidget);
      expect(find.text('Next Renewal'), findsOneWidget);
    });
  });
}
