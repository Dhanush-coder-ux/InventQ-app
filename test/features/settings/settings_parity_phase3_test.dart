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
import 'package:mobile_app/features/settings/presentation/screens/gst_business_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/invoice_template_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/keyboard_shortcuts_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/prefixes_catalog_settings_screen.dart';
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

    test('saveGstConfig persists default_gst_rate and include_on_invoices (audit fix)', () async {
      dynamic putPayload;
      final repo = _buildApiRepo((req) async {
        if (req.method == 'GET' && req.path == '/shops/by/shop_live_1') {
          return _jsonBody({
            'data': {
              'id': 'shop_live_1',
              'name': 'Saravanas Stores',
              'address': {'state': 'Tamil Nadu'},
              'business_infos': {
                'type': 'RETAIL',
                'gst_infos': {
                  'registered': true,
                  'number': '33ABCDE1234F1Z5',
                  'default_gst_rate': 12,
                  'include_on_invoices': true,
                },
              },
            },
          });
        }
        if (req.method == 'PUT' && req.path == '/shops') {
          putPayload = req.data;
          return _jsonBody({'data': putPayload});
        }
        return _jsonBody({'data': {}});
      });

      final loaded = await repo.getGstConfig();
      expect(loaded.defaultGstRate, 12.0);
      expect(loaded.includeGstOnInvoices, isTrue);

      await repo.saveGstConfig(
        loaded.copyWith(defaultGstRate: 5.0, includeGstOnInvoices: false),
      );
      final sentGst = putPayload['business_infos']['gst_infos'] as Map;
      expect(sentGst['default_gst_rate'], 5.0);
      expect(sentGst['include_on_invoices'], isFalse);
    });

    test('Shop Profile load, update, followers, and 2-step OTP deletion', () async {
      final calls = <String>[];
      dynamic deleteBody;
      final repo = _buildApiRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.method == 'GET' && req.path == '/shops/by/shop_live_1') {
          return _jsonBody({
            'data': {
              'id': 'shop_live_1',
              'name': 'Saravanas Stores',
              'categories': ['Groceries', 'Dairy'],
              'address': {
                'full_address': '10 Anna Salai',
                'zip_code': '600002',
                'landmark': 'Spencer Plaza',
                'latitude': 13.0604,
                'longitude': 80.2640,
              },
              'additional_infos': {
                'tagline': 'Fresh Daily Goods',
                'mobile_numbers': ['9876543210'],
                'emails': ['care@saravanas.in'],
              },
              'business_infos': {
                'gst_infos': {'registered': true, 'number': '33ABCDE1234F1Z5'},
              },
            },
          });
        }
        if (req.method == 'GET' &&
            req.path == '/shops/followers/shop/shop_live_1') {
          return _jsonBody({
            'data': [
              {
                'id': 'f1',
                'customer_name': 'Meera Nair',
                'mobile': '9840011223',
              },
            ],
          });
        }
        if (req.method == 'POST' &&
            req.path == '/shops/shop_live_1/request-deletion') {
          return _jsonBody({'data': {'masked_email': 'c***@saravanas.in'}});
        }
        if (req.method == 'POST' &&
            req.path == '/shops/shop_live_1/confirm-deletion') {
          deleteBody = req.data;
          return _jsonBody({'success': true});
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
      expect(calls, contains('PUT /shops'));
      expect(calls, contains('POST /utilities/shop-categories/shop_live_1'));

      final followers = await repo.getShopFollowers();
      expect(followers.single.name, 'Meera Nair');

      final masked = await repo.requestShopDeletion();
      expect(masked, 'c***@saravanas.in');

      await expectLater(
        () => repo.confirmShopDeletion(otp: '123'),
        throwsArgumentError,
      );
      await repo.confirmShopDeletion(otp: '654321', reason: 'Closing branch');
      expect(deleteBody['otp'], '654321');
      expect(deleteBody['reason'], 'Closing branch');
    });

    test('Dropdown Categories, Units + Sub-Units, Custom Fields & Printer Ping', () async {
      final paths = <String>[];
      dynamic createdUnitData;
      final repo = _buildApiRepo((req) async {
        paths.add('${req.method} ${req.path}');
        if (req.method == 'POST' && req.path == '/utilities/shop-units') {
          createdUnitData = req.data;
        }
        if (req.method == 'GET' && req.path == '/inventories/custom-fields/shop_live_1') {
          return _jsonBody({
            'data': {
              'items': [
                {
                  'id': 'cf1',
                  'field_name': 'brand_warranty',
                  'label_name': 'Brand Warranty',
                  'type': 'number',
                  'usage_count': 3,
                  'has_values': true,
                },
              ],
            },
          });
        }
        if (req.method == 'POST' && req.path == '/printer/network-ping') {
          return _jsonBody({'success': true, 'message': 'Printer online'});
        }
        return _jsonBody({'data': []});
      });

      await repo.createUnitItem(
        name: 'Kilogram',
        shortName: 'Kg',
        subUnits: const [CatalogUnitSubUnit(name: '500g', factor: 0.5)],
      );
      expect(createdUnitData['sub_units'], [
        {'name': '500g', 'factor': 0.5},
      ]);

      final fields = await repo.getCustomFields(CustomFieldScope.product);
      expect(fields.single.isInUse, isTrue);

      await repo.createCustomField(
        CustomFieldScope.purchase,
        const CustomFieldDefinition(
          id: '',
          fieldName: '',
          labelName: 'Vehicle Number',
        ),
      );
      expect(paths, contains('POST /purchase-fields'));

      final ping = await repo.pingNetworkPrinter(host: '192.168.1.50', port: 9100);
      expect(ping.success, isTrue);
      expect(ping.message, 'Printer online');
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

    test('Activity Log sends exclude_system=true, resolves UUID names & Razorpay verify flow', () async {
      final calls = <String>[];
      Map<String, dynamic>? logQuery;
      final repo = _buildApiRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.path == '/utilities/shop-categories') {
          return _jsonBody({
            'data': [{'id': 'cat_uuid_1', 'name': 'Smartphones'}],
          });
        }
        if (req.path == '/utilities/activity-logs/shop_live_1') {
          logQuery = Map<String, dynamic>.from(req.queryParameters);
          return _jsonBody({
            'data': [
              {
                'id': 'l1',
                'user_name': 'Karthik',
                'user_role': 'admin',
                'service': 'ORDER',
                'action': 'CREATED',
                'entity_type': 'SALES_ORDER',
                'entity_name': 'BIL-0042',
                'description': 'Completed bill',
                'created_at': '2026-11-26T10:00:00Z',
                'changes': [
                  {
                    'field': 'category_id',
                    'old_value': 'cat_uuid_1',
                    'new_value': 'Audio',
                  },
                ],
              },
            ],
          });
        }
        if (req.path == '/shops/subscriptions/razorpay/create-order') {
          return _jsonBody({
            'order_id': 'order_rzp_99',
            'key_id': 'rzp_test_1',
            'amount_in_paise': 350000,
            'mock_payment': true,
          });
        }
        if (req.path == '/shops/subscriptions/razorpay/verify-payment') {
          return _jsonBody({'status': 'active'});
        }
        return _jsonBody({'data': {}});
      });

      final logs = await repo.getAuditLogs(actionFilter: AuditActionFilter.sales);
      expect(logQuery?['exclude_system'], 'true');
      expect(logQuery?['limit'], 200);
      expect(logs.single.isSalesEvent, isTrue);
      expect(logs.single.diffs.single.beforeValue, 'Smartphones');

      final order = await repo.createRazorpayOrder(
        planId: 'basic',
        cycle: SubscriptionCycle.annual,
        addons: {'extra_user': 1},
      );
      expect(order.orderId, 'order_rzp_99');

      await repo.verifyRazorpayPayment(
        planId: 'basic',
        cycle: SubscriptionCycle.annual,
        addons: {'extra_user': 1},
        orderId: order.orderId,
        paymentId: 'pay_test_1',
        signature: 'sig_test_1',
      );
      expect(
        calls,
        contains('POST /shops/subscriptions/razorpay/verify-payment'),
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
          PrefixesCatalogSettingsScreen(),
          CustomFieldsSettingsScreen(),
          GstBusinessSettingsScreen(),
          InvoiceTemplateSettingsScreen(),
          BillReceiptSettingsScreen(),
          ReceiptPrinterSettingsScreen(),
          ActivityLogScreen(),
          KeyboardShortcutsScreen(),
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
