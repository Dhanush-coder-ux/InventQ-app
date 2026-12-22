// Phase 3 Complete Settings Module Parity Regression Tests
// Covers all 10 Settings sections, live Gateway payloads, shop-scoped persistence,
// and responsive 320px / 360px / 393px / 412px mobile layout verification.
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/employees/data/repositories/api_employee_repository.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/settings/data/mappers/settings_dto_mapper.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/repositories/api_settings_repository.dart';
import 'package:mobile_app/features/settings/data/repositories/printer_settings_store.dart';
import 'package:mobile_app/features/settings/presentation/screens/activity_log_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/bill_receipt_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/custom_fields_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/dropdown_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/gst_business_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/invoice_template_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/receipt_printer_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/shop_profile_screen.dart';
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
      shopIdGetter: () => 'shop_live_1',
    ),
    productRepository: ApiProductRepository(
      apiClient: client,
      shopIdGetter: () => 'shop_live_1',
    ),
    shopIdGetter: () => 'shop_live_1',
    userIdGetter: () => 'usr_live_1',
    printerStore: PrinterSettingsStore(),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('API & Mapper Parity — Sections 1..10', () {
    test('ShopModel.fromJson never injects fake city or state when missing', () {
      final shop = ShopModel.fromJson({
        'id': 's_1',
        'name': 'Clean Store',
        'address': {'zip_code': '600001'},
      });
      expect(shop.city, isNull);
      expect(shop.state, isNull);
      expect(shop.zipCode, '600001');
      expect(shop.categories, isEmpty);
    });

    test('saveGstConfig PATCHes flat GST fields on the shop record', () async {
      dynamic patchPayload;
      final repo = _buildApiRepo((req) async {
        if (req.method == 'GET' && req.path == '/shops/shop_live_1') {
          return _jsonBody({
            'id': 'shop_live_1',
            'name': 'Saravanas Stores',
            'is_gst_registered': true,
            'gst_number': '33ABCDE1234F1Z5',
          });
        }
        if (req.method == 'PATCH' && req.path == '/shops/shop_live_1') {
          patchPayload = req.data;
          return _jsonBody({'id': 'shop_live_1'});
        }
        return _jsonBody({'data': {}});
      });

      final loaded = await repo.getGstConfig();
      expect(loaded.isGstRegistered, isTrue);
      expect(loaded.gstin, '33ABCDE1234F1Z5');
      expect(loaded.defaultGstRate, 18.0);

      await repo.saveGstConfig(
        loaded.copyWith(gstin: '29AAAAA0000A1Z5'),
      );
      expect(patchPayload['name'], 'Saravanas Stores');
      expect(patchPayload['is_gst_registered'], isTrue);
      expect(patchPayload['gst_number'], '29AAAAA0000A1Z5');
      expect(patchPayload.containsKey('business_infos'), isFalse);
      expect(patchPayload.containsKey('address'), isFalse);
    });

    test('Shop Profile load, flat PATCH update, followers map envelope & unsupported deletion', () async {
      final calls = <String>[];
      dynamic patchPayload;
      final repo = _buildApiRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.method == 'GET' && req.path == '/shops/shop_live_1') {
          return _jsonBody({
            'id': 'shop_live_1',
            'name': 'Saravanas Stores',
            'categories': ['Groceries', 'Dairy'],
            'address': '10 Anna Salai',
            'zip_code': '600002',
            'landmark': 'Spencer Plaza',
            'latitude': 13.0604,
            'longitude': 80.2640,
            'phone': '9876543210',
            'tagline': 'Fresh Daily Goods',
            'emails': ['care@saravanas.in'],
            'is_gst_registered': true,
            'gst_number': '33ABCDE1234F1Z5',
          });
        }
        if (req.method == 'PATCH' && req.path == '/shops/shop_live_1') {
          patchPayload = req.data;
          return _jsonBody({'id': 'shop_live_1'});
        }
        if (req.method == 'GET' &&
            req.path == '/shops/shop_live_1/followers') {
          return _jsonBody({
            'shop_id': 'shop_live_1',
            'follower_count': 1,
            'followers': [
              {'customer_id': 'c1', 'followed_at': '2026-01-02T00:00:00Z'},
            ],
          });
        }
        return _jsonBody({'data': {}});
      });

      final profile = await repo.getShopProfile();
      expect(profile.name, 'Saravanas Stores');
      expect(profile.tagline, 'Fresh Daily Goods');
      expect(profile.latitude, closeTo(13.0604, 0.0001));
      expect(profile.mobileNumbers, ['9876543210']);

      await repo.updateShopProfile(
        profile.copyWith(tagline: 'Updated Tagline'),
        syncCategories: ['Groceries', 'Dairy'],
      );
      expect(calls, contains('PATCH /shops/shop_live_1'));
      expect(calls, isNot(contains('PUT /shops')));
      expect(calls, isNot(contains('POST /utilities/shop-categories/shop_live_1')));
      expect(patchPayload['categories'], ['Groceries', 'Dairy']);
      expect(patchPayload['category'], 'Groceries');
      expect(patchPayload['address'], '10 Anna Salai');

      final followers = await repo.getShopFollowers();
      expect(followers.single.id, 'c1');
      expect(followers.single.followedAt, isNotNull);

      await expectLater(
        repo.requestShopDeletion(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 501)),
      );
      await expectLater(
        () => repo.confirmShopDeletion(otp: '123'),
        throwsArgumentError,
      );
      await expectLater(
        repo.confirmShopDeletion(otp: '654321', reason: 'Closing branch'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 501)),
      );
    });

    test('Dropdown Categories, Units + Sub-Units, Custom Fields & Printer Ping follow utility contracts', () async {
      final paths = <String>[];
      dynamic createdUnitData;
      final repo = _buildApiRepo((req) async {
        paths.add('${req.method} ${req.path}');
        if (req.method == 'GET' && req.path == '/catalog/units') {
          return _jsonBody([
            {'code': 'box', 'name': 'Box', 'symbol': 'Box', 'sub_units': []},
          ]);
        }
        if (req.method == 'POST' && req.path == '/catalog/units') {
          createdUnitData = req.data;
          return _jsonBody({
            'code': 'kg',
            'name': 'Kilogram',
            'symbol': 'Kg',
            'sub_units': [],
          });
        }
        if (req.method == 'GET' &&
            req.path == '/custom-fields/definitions/shop/shop_live_1') {
          return _jsonBody({
            'shop_id': 'shop_live_1',
            'count': 1,
            'items': [
              {
                'id': 'cf1',
                'field_name': 'Brand Warranty',
                'field_key': 'brand_warranty',
                'data_type': 'NUMBER',
                'is_required': false,
                'visible_online': false,
                'options': [],
                'is_active': true,
              },
            ],
          });
        }
        return _jsonBody([]);
      });

      await repo.createUnitItem(
        name: 'Kilogram',
        shortName: 'Kg',
        subUnits: const [CatalogUnitSubUnit(name: '500g', factor: 0.5)],
      );
      expect(createdUnitData['code'], 'kg');
      expect(createdUnitData['symbol'], 'Kg');
      expect(createdUnitData['sub_units'], [
        {'sub_unit_code': '500g', 'conversion_factor': 0.5},
      ]);

      final fields = await repo.getCustomFields(CustomFieldScope.product);
      expect(fields.single.labelName, 'Brand Warranty');
      expect(fields.single.fieldName, 'brand_warranty');
      expect(fields.single.type, 'number');

      await expectLater(
        repo.createCustomField(
          CustomFieldScope.purchase,
          const CustomFieldDefinition(
            id: '',
            fieldName: '',
            labelName: 'Vehicle Number',
          ),
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 501)),
      );
      expect(paths, isNot(contains('POST /purchase-fields')));

      await expectLater(
        repo.pingNetworkPrinter(host: '192.168.1.50', port: 9100),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 501)),
      );
      expect(paths, isNot(contains('POST /printer/network-ping')));
    });

    test('Invoice Templates & Keyboard Shortcuts persist cleanly', () async {
      final store = PrinterSettingsStore();
      const inv = InvoiceTemplateSettingsData(
        template: InvoiceTemplateStyle.forestGreen,
        paperSize: InvoicePaperSize.a5,
        orientation: InvoiceOrientation.landscape,
        showUpiQr: true,
        upiId: 'saravanas@okhdfcbank',
      );
      await store.saveInvoiceTemplate('shop_A', inv);
      final loadedInv = await store.loadInvoiceTemplate('shop_A');
      expect(loadedInv?.paperSize, InvoicePaperSize.a5);
      expect(loadedInv?.upiId, 'saravanas@okhdfcbank');
      expect(InvoiceTemplateSettingsData.isValidUpi('saravanas@okhdfcbank'), isTrue);
      expect(InvoiceTemplateSettingsData.isValidUpi('bad-upi'), isFalse);

      expect(SettingsDtoMapper.defaultKeyboardShortcuts, hasLength(23));
      expect(
        SettingsDtoMapper.defaultKeyboardShortcuts
            .firstWhere((s) => s.id == 'close_overlay')
            .isCustomizable,
        isFalse,
      );
    });

    test('Activity Log uses the shop activity endpoint & subscription mutations are unsupported', () async {
      final calls = <String>[];
      Map<String, dynamic>? logQuery;
      final repo = _buildApiRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.path == '/activity-logs/shop/shop_live_1') {
          logQuery = Map<String, dynamic>.from(req.queryParameters);
          return _jsonBody({
            'shop_id': 'shop_live_1',
            'count': 1,
            'items': [
              {
                'id': 'l1',
                'actor_name': 'Karthik',
                'actor_role': 'admin',
                'service_name': 'order',
                'action': 'CREATE',
                'entity_type': 'SALES_ORDER',
                'entity_ui_id': 'BIL-0042',
                'summary': 'Completed bill',
                'created_at': '2026-11-26T10:00:00Z',
                'details': {
                  'entity_name': 'BIL-0042',
                  'changes': [
                    {
                      'field': 'category',
                      'old_value': 'cat_uuid_1',
                      'new_value': 'Audio',
                    },
                  ],
                },
              },
            ],
          });
        }
        return _jsonBody({'data': {}});
      });

      final logs = await repo.getAuditLogs(actionFilter: AuditActionFilter.sales);
      expect(logQuery?['limit'], 200);
      expect(logQuery?['offset'], 0);
      expect(logQuery?.containsKey('exclude_system'), isFalse);
      expect(logQuery?.containsKey('q'), isFalse);
      expect(logs.single.isSalesEvent, isTrue);
      expect(logs.single.diffs.single.beforeValue, 'cat_uuid_1');
      expect(logs.single.diffs.single.afterValue, 'Audio');

      await expectLater(
        repo.createRazorpayOrder(
          planId: 'basic',
          cycle: SubscriptionCycle.annual,
          addons: {'extra_user': 1},
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 501)),
      );
      await expectLater(
        repo.verifyRazorpayPayment(
          planId: 'basic',
          cycle: SubscriptionCycle.annual,
          addons: {'extra_user': 1},
          orderId: 'order_rzp_99',
          paymentId: 'pay_test_1',
          signature: 'sig_test_1',
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 501)),
      );
      expect(
        calls,
        isNot(contains('POST /shops/subscriptions/razorpay/create-order')),
      );
      expect(
        calls,
        isNot(contains('POST /shops/subscriptions/razorpay/verify-payment')),
      );
    });
  });

  group('Multi-Viewport Layout Verification (320px, 360px, 393px, 412px)', () {
    const widths = [
      Size(320, 640),
      Size(360, 800),
      Size(393, 873),
      Size(412, 915),
    ];

    for (final size in widths) {
      testWidgets('Settings screens render without overflow at ${size.width.toInt()}px', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final screen in const <Widget>[
          SettingsScreen(),
          ShopProfileScreen(),
          DropdownSettingsScreen(),
          CustomFieldsSettingsScreen(),
          GstBusinessSettingsScreen(),
          InvoiceTemplateSettingsScreen(),
          BillReceiptSettingsScreen(),
          ReceiptPrinterSettingsScreen(),
          ActivityLogScreen(),
          SubscriptionPlansScreen(),
        ]) {
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(home: screen),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Failed rendering $screen at $size');
        }
      });
    }

    testWidgets('GstBusinessSettingsScreen requires CONFIRM before disabling GST', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: GstBusinessSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Non-GST Registered'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Save Tax Settings'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save Tax Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Switch to Non-GST Mode?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });
  });
}
