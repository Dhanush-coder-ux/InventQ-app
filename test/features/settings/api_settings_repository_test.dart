import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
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
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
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

void main() {
  group('ApiSettingsRepository & SettingsDtoMapper', () {
    test('getGstConfig and saveGstConfig preserve shop business_infos', () async {
      dynamic putData;
      final repo = _buildRepo((req) async {
        if (req.method == 'GET' && req.path == '/shops/by/shop_1') {
          return _json({
            'data': {
              'id': 'shop_1',
              'name': 'Sharma Mart',
              'address': {'state': 'Karnataka'},
              'business_infos': {
                'type': 'RETAIL',
                'gst_infos': {'registered': true, 'number': '29ABCDE1234F1Z5'},
              },
            },
          });
        }
        if (req.method == 'PUT' && req.path == '/shops') {
          putData = req.data;
          return _json({'data': putData});
        }
        return _json({});
      });

      final cfg = await repo.getGstConfig();
      expect(cfg.isGstRegistered, isTrue);
      expect(cfg.gstin, '29ABCDE1234F1Z5');
      expect(cfg.legalBusinessName, 'Sharma Mart');

      await expectLater(
        repo.saveGstConfig(cfg.copyWith(gstin: 'BADGST')),
        throwsA(isA<ArgumentError>()),
      );

      final saved = await repo.saveGstConfig(
        cfg.copyWith(gstin: '29AAAAA0000A1Z5', legalBusinessName: 'Sharma Enterprises'),
      );
      expect(saved.gstin, '29AAAAA0000A1Z5');
      expect(putData['business_infos']['type'], 'RETAIL');
      expect(putData['business_infos']['gst_infos']['number'], '29AAAAA0000A1Z5');
    });

    test('ID prefixes, custom categories, and custom units integrate Utility Service', () async {
      final calls = <String>[];
      final repo = _buildRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.method == 'GET' && req.path == '/utilities/shop-id-config/shop_1') {
          return _json({
            'data': {
              'config': {
                'billing': {'prefix': 'INV', 'start_from': 101},
              },
            },
          });
        }
        if (req.method == 'GET' && req.path == '/utilities/shop-categories') {
          return _json({
            'data': [
              {'id': 'cat_1', 'name': 'Grocery'},
              {'id': 'cat_2', 'name': 'Beverages'},
            ],
          });
        }
        if (req.method == 'GET' && req.path == '/utilities/shop-units') {
          return _json({
            'data': [
              {'id': 'u_1', 'name': 'Box', 'short_name': 'Box'},
            ],
          });
        }
        return _json({'data': {}});
      });

      final prefixes = await repo.getIdPrefixes();
      final billing = prefixes.firstWhere((p) => p.moduleId == 'billing');
      expect(billing.prefix, 'INV');
      expect(billing.startFrom, 101);
      await repo.saveIdPrefixes(prefixes);

      final cats = await repo.addCategory('Snacks');
      expect(cats, containsAll(['Grocery', 'Beverages']));
      await repo.removeCategory('Beverages');

      final units = await repo.addUnit('Litre');
      expect(units, contains('Box'));
      await repo.removeUnit('Box');

      expect(calls, contains('POST /utilities/shop-id-config'));
      expect(calls, contains('POST /utilities/shop-categories'));
      expect(calls, contains('DELETE /utilities/shop-categories'));
      expect(calls, contains('POST /utilities/shop-units'));
      expect(calls, contains('DELETE /utilities/shop-units'));
    });

    test('subscription state, switchPlan, toggleCancelRenewal & audit logs map cleanly', () async {
      final calls = <String>[];
      final repo = _buildRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.path == '/shops/subscriptions/current/shop_1') {
          return _json({
            'has_subscription': true,
            'plan_id': 'pro',
            'plan_name': 'Pro Retail Plan',
            'status': 'active',
            'billing_cycle': 'annual',
            'limits': {
              'max_users': 5,
              'max_locations': 3,
              'max_skus': 10000,
              'max_digital_stores': 2,
            },
            'usage': {
              'current_users': 2,
              'current_locations': 1,
              'current_skus': 15,
              'current_digital_stores': 1,
            },
          });
        }
        if (req.path == '/shops/subscriptions/plans') {
          return _json({
            'plans': [
              {
                'id': 'pro',
                'name': 'Pro Retail Plan',
                'description': 'Full retail ERP',
                'monthly_price': 1199,
                'annual_price': 11990,
                'limits': {
                  'max_users': 5,
                  'max_locations': 3,
                  'max_skus': 10000,
                  'max_digital_stores': 2,
                },
                'included_features': ['POS Billing', 'GRN'],
              },
            ],
          });
        }
        if (req.path == '/shops/subscriptions/transactions/shop_1') {
          return _json([
            {
              'id': 'tx_1',
              'razorpay_order_id': 'order_123',
              'plan_name': 'Pro Retail Plan',
              'billing_cycle': 'annual',
              'amount': 11990,
              'status': 'paid',
              'created_at': '2026-01-10T10:00:00Z',
            },
          ]);
        }
        if (req.path == '/employees/by/shop/shop_1') {
          return _json({
            'data': [{'id': 'e1'}, {'id': 'e2'}],
          });
        }
        if (req.path == '/inventories/by/shop/shop_1') {
          return _json({
            'data': [{'id': 'p1'}],
          });
        }
        if (req.path == '/shops/by/user/usr_1') {
          return _json({
            'data': [{'id': 'shop_1'}, {'id': 'shop_2'}],
          });
        }
        if (req.path == '/utilities/activity-logs/shop_1') {
          return _json({
            'data': [
              {
                'id': 'log_1',
                'user_name': 'Rajesh',
                'user_role': 'owner',
                'service': 'PURCHASE',
                'action': 'CREATED',
                'entity_name': 'PO-101',
                'description': 'Created PO for supplier',
                'created_at': '2026-02-18T12:00:00Z',
                'changes': [
                  {'field': 'status', 'before': 'DRAFT', 'after': 'RECEIVED'},
                ],
              },
            ],
          });
        }
        return _json({'success': true});
      });

      final sub = await repo.getSubscriptionState();
      expect(sub.activePlanId, 'pro');
      expect(sub.status, SubscriptionStatus.active);
      expect(sub.cycle, SubscriptionCycle.annual);
      expect(sub.usage.currentUsers, 2);
      expect(sub.usage.currentLocations, 2);
      expect(sub.transactions.single.amount, 11990);

      await repo.switchPlan('pro', SubscriptionCycle.monthly);
      await repo.toggleCancelRenewal();
      expect(calls, contains('POST /shops/subscriptions/razorpay/create-order'));
      expect(calls, contains('POST /shops/subscriptions/cancel/shop_1'));

      final logs = await repo.getAuditLogs(module: AuditModule.purchase);
      expect(logs, hasLength(1));
      expect(logs.single.actorRole, 'Owner');
      expect(logs.single.diffs.single.afterValue, 'RECEIVED');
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
