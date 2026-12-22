import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/employees/data/repositories/api_employee_repository.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/providers/settings_providers.dart';
import 'package:mobile_app/features/settings/data/repositories/api_settings_repository.dart';
import 'package:mobile_app/features/settings/data/repositories/settings_repository.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  final _Handler handler;

  _FakeAdapter(this.handler);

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

ResponseBody _json(dynamic body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ApiSettingsRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'))
    ..httpClientAdapter = _FakeAdapter(handler)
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
  );
}

Matcher _unsupported() => isA<ApiException>()
    .having((e) => e.statusCode, 'statusCode', 501);

void main() {
  group('ApiSettingsRepository & SettingsDtoMapper', () {
    test('getGstConfig reads flat shop fields and saveGstConfig PATCHes /shops/{id}',
        () async {
      dynamic patchData;
      final repo = _buildRepo((req) async {
        if (req.method == 'GET' && req.path == '/shops/shop_1') {
          return _json({
            'id': 'shop_1',
            'name': 'Sharma Mart',
            'is_gst_registered': true,
            'gst_number': '29abcde1234f1z5',
          });
        }
        if (req.method == 'PATCH' && req.path == '/shops/shop_1') {
          patchData = req.data;
          return _json({'id': 'shop_1'});
        }
        return _json({});
      });

      final cfg = await repo.getGstConfig();
      expect(cfg.isGstRegistered, isTrue);
      expect(cfg.gstin, '29ABCDE1234F1Z5');
      expect(cfg.legalBusinessName, 'Sharma Mart');
      expect(cfg.stateName, isNotEmpty);

      await expectLater(
        repo.saveGstConfig(cfg.copyWith(gstin: 'BADGST')),
        throwsA(isA<ArgumentError>()),
      );

      final saved = await repo.saveGstConfig(
        cfg.copyWith(
          gstin: '29AAAAA0000A1Z5',
          legalBusinessName: 'Sharma Enterprises',
        ),
      );
      expect(saved.gstin, '29AAAAA0000A1Z5');
      expect(patchData['name'], 'Sharma Enterprises');
      expect(patchData['is_gst_registered'], isTrue);
      expect(patchData['gst_number'], '29AAAAA0000A1Z5');
      expect(patchData.containsKey('business_infos'), isFalse);
    });

    test('sequence prefixes and catalog use inventq utility routes', () async {
      final calls = <String>[];
      dynamic prefixPut;
      dynamic categoryPost;
      dynamic unitPost;
      final repo = _buildRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.method == 'GET' && req.path == '/sequences/prefixes') {
          return _json([
            {'service_name': 'product', 'prefix': 'PROD', 'separator': '-'},
            {'service_name': 'customer', 'prefix': 'CUST', 'separator': '-'},
          ]);
        }
        if (req.method == 'GET' && req.path == '/sequences/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'sequences': [
              {'service_name': 'product', 'prefix': 'PRD', 'last_number': 41},
              {'service_name': 'order', 'prefix': 'ORD', 'last_number': 7},
            ],
          });
        }
        if (req.method == 'PUT' && req.path == '/sequences/prefixes/product') {
          prefixPut = req.data;
          return _json({
            'service_name': 'product',
            'prefix': 'GOOD',
            'separator': '-',
          });
        }
        if (req.method == 'GET' &&
            req.path == '/catalog/product-categories') {
          return _json([
            {
              'id': 'uuid-1',
              'code': 'grocery',
              'name': 'Grocery',
              'shop_category_code': 'grocery',
              'shop_id': null,
              'is_custom': false,
            },
            {
              'id': 'uuid-2',
              'code': 'snacks',
              'name': 'Snacks',
              'shop_category_code': 'custom',
              'shop_id': 'shop_1',
              'is_custom': true,
            },
          ]);
        }
        if (req.method == 'POST' &&
            req.path == '/catalog/shops/shop_1/custom-categories') {
          categoryPost = req.data;
          return _json({
            'id': 'uuid-3',
            'code': 'frozen_foods',
            'name': 'Frozen Foods',
            'shop_category_code': 'custom',
            'shop_id': 'shop_1',
            'is_custom': true,
          });
        }
        if (req.method == 'GET' && req.path == '/catalog/units') {
          return _json([
            {
              'code': 'kg',
              'name': 'Kilogram',
              'symbol': 'kg',
              'sub_units': [
                {'sub_unit_code': 'g', 'conversion_factor': 1000},
              ],
            },
          ]);
        }
        if (req.method == 'POST' && req.path == '/catalog/units') {
          unitPost = req.data;
          return _json({
            'code': 'crt',
            'name': 'Crate',
            'symbol': 'CRT',
            'sub_units': [],
          });
        }
        return _json({});
      });

      final prefixes = await repo.getIdPrefixes();
      expect(prefixes, hasLength(9));
      final product = prefixes.firstWhere((p) => p.moduleId == 'product');
      expect(product.prefix, 'PROD');
      expect(product.startFrom, 42);
      final order = prefixes.firstWhere((p) => p.moduleId == 'order');
      expect(order.prefix, 'ORD');
      expect(order.startFrom, 8);
      expect(prefixes.map((p) => p.moduleId), isNot(contains('billing')));

      await repo.saveIdPrefixes([product.copyWith(prefix: 'good')]);
      expect(prefixPut['prefix'], 'GOOD');
      expect(prefixPut['separator'], '-');

      final cats = await repo.getCategoryItems();
      expect(cats.first.id, 'grocery');
      expect(cats.first.isDefault, isTrue);
      expect(cats.last.isDefault, isFalse);

      await repo.createCategoryItem(name: 'Frozen Foods');
      expect(categoryPost['code'], 'frozen_foods');
      expect(categoryPost['name'], 'Frozen Foods');
      expect(categoryPost['shop_category_code'], 'custom');

      final units = await repo.getUnitItems();
      expect(units.single.id, 'kg');
      expect(units.single.shortName, 'kg');
      expect(units.single.subUnits.single.name, 'g');
      expect(units.single.subUnits.single.factor, 1000);

      await repo.createUnitItem(
        name: 'Crate',
        shortName: 'CRT',
        subUnits: const [CatalogUnitSubUnit(name: 'Half Crate', factor: 0.5)],
      );
      expect(unitPost['code'], 'crt');
      expect(unitPost['symbol'], 'CRT');
      expect(unitPost['sub_units'], [
        {'sub_unit_code': 'half crate', 'conversion_factor': 0.5},
      ]);

      final predefined = await repo.getPredefinedShopCategories();
      expect(predefined, isNotEmpty);

      await expectLater(
        repo.updateCategoryItem(id: 'snacks', name: 'X'),
        throwsA(_unsupported()),
      );
      await expectLater(repo.deleteCategoryItem('snacks'), throwsA(_unsupported()));
      await expectLater(
        repo.updateUnitItem(id: 'kg', name: 'Kilo', shortName: 'kg'),
        throwsA(_unsupported()),
      );
      await expectLater(repo.deleteUnitItem('kg'), throwsA(_unsupported()));
      await expectLater(
        repo.pingNetworkPrinter(host: '192.168.1.50', port: 9100),
        throwsA(_unsupported()),
      );

      expect(calls, isNot(contains('GET /utilities/shop-categories')));
      expect(calls, isNot(contains('POST /utilities/shop-units')));
      expect(calls, isNot(contains('POST /printer/network-ping')));
    });

    test('subscription state is local-only and mutating ops throw 501', () async {
      final calls = <String>[];
      final repo = _buildRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.path == '/employees/shop/shop_1') {
          return _json({
            'data': [
              {'id': 'e1'},
              {'id': 'e2'},
            ],
          });
        }
        if (req.path == '/products/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'p1',
                'name': 'Rice',
                'category': 'grocery',
                'unit': 'kg',
                'mrp': 100,
                'sell_price': 90,
                'gst_percent': 5,
                'have_tracking': true,
                'is_active': true,
                'product_type': 'SIMPLE',
              },
            ],
          });
        }
        if (req.path == '/inventory/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'inv_1',
                'product_id': 'p1',
                'stock_qty': 4,
                'available_qty': 4,
                'offline_sell_price': 90,
                'buy_price': 70,
              },
            ],
          });
        }
        if (req.path == '/shops/user/usr_1') {
          return _json({
            'data': [
              {'id': 'shop_1'},
              {'id': 'shop_2'},
            ],
          });
        }
        if (req.path == '/activity-logs/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'log_1',
                'shop_id': 'shop_1',
                'actor_id': 'u1',
                'actor_name': 'Rajesh',
                'actor_role': 'owner',
                'service_name': 'purchase',
                'action': 'UPDATE',
                'entity_type': 'purchase',
                'entity_id': 'pur_1',
                'entity_ui_id': 'PO-101',
                'summary': 'Updated purchase order',
                'created_at': '2026-02-18T12:00:00Z',
                'details': {
                  'changes': [
                    {'field': 'status', 'before': 'DRAFT', 'after': 'RECEIVED'},
                  ],
                  'entity_name': 'PO-101',
                },
              },
            ],
          });
        }
        return _json({});
      });

      final sub = await repo.getSubscriptionState();
      expect(sub.activePlanId, 'basic');
      expect(sub.usage.currentUsers, 2);
      expect(sub.usage.currentSkus, 1);
      expect(sub.usage.currentLocations, 2);
      expect(
        calls,
        isNot(contains('GET /shops/subscriptions/current/shop_1')),
      );

      final mutations = <Future<dynamic> Function()>[
        () => repo.switchPlan('pro', SubscriptionCycle.monthly),
        () => repo.startFreeTrial(),
        () => repo.createRazorpayOrder(
              planId: 'pro',
              cycle: SubscriptionCycle.annual,
            ),
        () => repo.toggleCancelRenewal(),
        () => repo.verifyRazorpayPayment(
              planId: 'pro',
              cycle: SubscriptionCycle.annual,
              orderId: 'o',
              paymentId: 'p',
              signature: 's',
            ),
      ];
      for (final action in mutations) {
        await expectLater(action(), throwsA(_unsupported()));
      }
      expect(calls.where((c) => c.contains('subscriptions')), isEmpty);

      final logs = await repo.getAuditLogs(module: AuditModule.purchase);
      expect(logs, hasLength(1));
      expect(logs.single.actorRole, 'Owner');
      expect(logs.single.recordUiId, 'PO-101');
      expect(logs.single.diffs.single.field, 'Status');
      expect(logs.single.diffs.single.afterValue, 'RECEIVED');
      expect(calls, contains('GET /activity-logs/shop/shop_1'));
    });

    test('shop profile PATCH is flat and image upload uses /shops/{id}/images',
        () async {
      dynamic patchData;
      FormData? uploadData;
      final repo = _buildRepo((req) async {
        if (req.method == 'GET' && req.path == '/shops/shop_1') {
          return _json({
            'id': 'shop_1',
            'name': 'Sharma Mart',
            'address': '42 MG Road',
            'phone': '9845011220',
            'categories': ['Grocery'],
            'description': 'Daily needs',
            'zip_code': '560001',
            'landmark': 'Near Metro',
            'latitude': 12.9,
            'longitude': 77.6,
            'is_gst_registered': true,
            'gst_number': '29ABCDE1234F1Z5',
            'profile_image_url': 'https://cdn/logo.png',
          });
        }
        if (req.method == 'PATCH' && req.path == '/shops/shop_1') {
          patchData = req.data;
          return _json({'id': 'shop_1'});
        }
        if (req.method == 'POST' && req.path == '/shops/shop_1/images') {
          uploadData = req.data as FormData;
          return _json({
            'id': 'shop_1',
            'profile_image_url': 'https://cdn/new-logo.png',
          });
        }
        return _json({});
      });

      final profile = await repo.getShopProfile();
      expect(profile.fullAddress, '42 MG Road');
      expect(profile.mobileNumbers, ['9845011220']);
      expect(profile.logoUrl, 'https://cdn/logo.png');

      await repo.updateShopProfile(
        profile.copyWith(
          name: 'Sharma Mart Plus',
          categories: ['Grocery', 'Dairy'],
        ),
      );
      expect(patchData['name'], 'Sharma Mart Plus');
      expect(patchData['category'], 'Grocery');
      expect(patchData['categories'], ['Grocery', 'Dairy']);
      expect(patchData['address'], '42 MG Road');
      expect(patchData['phone'], '9845011220');
      expect(patchData['zip_code'], '560001');
      expect(patchData['landmark'], 'Near Metro');
      expect(patchData['latitude'], 12.9);
      expect(patchData.containsKey('business_infos'), isFalse);
      expect(patchData.containsKey('additional_infos'), isFalse);
      expect(patchData.containsKey('logo_url'), isFalse);

      final tempDir = await Directory.systemTemp.createTemp('inventq_test_');
      addTearDown(() async {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      });
      final file = File('${tempDir.path}/logo.png');
      await file.writeAsBytes([1, 2, 3, 4]);

      final url = await repo.uploadShopImage(file.path, imageType: 'logo');
      expect(url, 'https://cdn/new-logo.png');
      expect(uploadData!.files.map((f) => f.key), contains('profile_image'));
      expect(uploadData!.fields.map((f) => f.key), isNot(contains('shop_id')));
    });

    test('followers parse the map envelope and shop deletion is unsupported',
        () async {
      final repo = _buildRepo((req) async {
        if (req.path == '/shops/shop_1/followers') {
          return _json({
            'shop_id': 'shop_1',
            'follower_count': 1,
            'followers': [
              {'customer_id': 'c1', 'followed_at': '2026-01-02T00:00:00Z'},
            ],
          });
        }
        return _json({});
      });

      final followers = await repo.getShopFollowers();
      expect(followers.single.id, 'c1');
      expect(followers.single.name, 'Customer');
      expect(followers.single.followedAt, isNotNull);

      await expectLater(repo.requestShopDeletion(), throwsA(_unsupported()));
      await expectLater(
        repo.confirmShopDeletion(otp: '123'),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        repo.confirmShopDeletion(otp: '123456'),
        throwsA(_unsupported()),
      );
    });

    test('settingsRepositoryProvider switches mock vs live', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(
        mockContainer.read(settingsRepositoryProvider),
        isA<MockSettingsRepository>(),
      );

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(
        liveContainer.read(settingsRepositoryProvider),
        isA<ApiSettingsRepository>(),
      );
    });
  });
}
