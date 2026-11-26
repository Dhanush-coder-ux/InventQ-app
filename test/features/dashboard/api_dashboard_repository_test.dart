import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/dashboard/data/mappers/dashboard_dto_mapper.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/dashboard/data/providers/dashboard_provider.dart';
import 'package:mobile_app/features/dashboard/data/repositories/api_dashboard_repository.dart';
import 'package:mobile_app/features/dashboard/data/repositories/mock_dashboard_repository.dart';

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

ApiDashboardRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiDashboardRepository(
    apiClient: ApiClient(dio),
    userIdGetter: () => 'usr_1',
  );
}

void main() {
  group('ApiDashboardRepository & DashboardDtoMapper', () {
    test('periodDateRange produces expected boundaries for each DashboardPeriod', () {
      final ref = DateTime(2026, 2, 18, 14, 30); // Wednesday
      final today = DashboardDtoMapper.periodDateRange(DashboardPeriod.today, now: ref);
      expect(today.start, DateTime(2026, 2, 18, 0, 0, 0));
      expect(today.end, DateTime(2026, 2, 18, 23, 59, 59));

      final week = DashboardDtoMapper.periodDateRange(DashboardPeriod.week, now: ref);
      expect(week.start, DateTime(2026, 2, 16, 0, 0, 0));
      expect(week.end, DateTime(2026, 2, 22, 23, 59, 59));

      final month = DashboardDtoMapper.periodDateRange(DashboardPeriod.month, now: ref);
      expect(month.start, DateTime(2026, 2, 1, 0, 0, 0));
      expect(month.end, DateTime(2026, 2, 28, 23, 59, 59));
    });

    test('getDashboardData aggregates /analytics-dashboard/ with enrichment lists', () async {
      RequestOptions? analyticsReq;
      final now = DateTime.now();
      final isoNow = now.toIso8601String();
      final ymd = DashboardDtoMapper.formatYmd(now);

      final repo = _buildRepo((req) async {
        if (req.path == '/analytics-dashboard/') {
          analyticsReq = req;
          return _json({
            'overview': {
              'sales': {
                'total_sales': 2,
                'total_sales_amounts': 3000,
                'total_cost': 2100,
                'total_profit': 900,
                'total_offline_sales': 1,
                'total_offline_sales_amount': 2000,
                'total_online_sales': 1,
                'total_online_sales_amount': 1000,
              },
              'inventory': {
                'total_active_products': 40,
                'total_inactive_product': 5,
                'total_non_tracking_products': 2,
                'total_stocks': 500,
                'total_low_stocks': 3,
                'total_no_stocks': 1,
              },
              'customer': {
                'total_outstandings': 500,
                'total_cleared_amounts': 2500,
              },
              'purchase': {
                'total_outstanding_amounts': 1200,
              },
              'supplier': {
                'total_outstandings': 1200,
              },
            },
            'trends': {
              'sales': [
                {
                  '_id': ymd,
                  'total_sales_amounts': 3000,
                  'total_profit': 900,
                },
              ],
            },
            'inventory': {
              'low_stock': [
                {
                  'product_id': 'p1',
                  'stocks': 4,
                  'low_stock_threshold': 10,
                },
              ],
            },
            'top': {
              'top_customers': [
                {
                  'customer_id': 'c1',
                  'customer_name': 'Asha Devi',
                  'mobile_number': '9999988888',
                  'total_sales': 4,
                  'total_sales_amount': 8000,
                  'total_outstandings': 500,
                },
              ],
              'top_suppliers': [
                {
                  'supplier_id': 's1',
                  'total_purchases': 3,
                  'total_purchase_amounts': 15000,
                  'total_outstandings': 1200,
                },
              ],
            },
          });
        }
        if (req.path == '/orders/shop_1') {
          return _json({
            'data': [
              {
                'id': 'ord_1',
                'ui_id': 'INV-001',
                'origin': 'OFFLINE',
                'status': 'COMPLETED',
                'created_at': isoNow,
                'calculation_infos': {'grand_total': 2000},
                'payment_infos': {'GPAY': 1500, 'CREDIT': 500},
                'customer_infos': {'name': 'Asha Devi'},
                'items': [
                  {
                    'product_id': 'p1',
                    'quantity': 2,
                    'sell_price': 1000,
                    'cost_at_sale': 700,
                  },
                ],
              },
              {
                'id': 'ord_2',
                'ui_id': 'ORD-002',
                'origin': 'ONLINE',
                'status': 'DELIVERED',
                'created_at': isoNow,
                'calculation_infos': {'grand_total': 1000},
                'payment_method': 'CASH',
                'customer_infos': {'name': 'Kiran'},
                'items': [
                  {
                    'product_id': 'p2',
                    'quantity': 1,
                    'sell_price': 1000,
                    'cost_at_sale': 700,
                  },
                ],
              },
            ],
          });
        }
        if (req.path == '/purchases/by/shop/shop_1') {
          return _json({
            'data': [
              {
                'id': 'pur_1',
                'ui_id': 'PO-101',
                'supplier_id': 's1',
                'total_amount': 5000,
                'created_at': isoNow,
                'status': 'RECEIVED',
                'items': [{'product_id': 'p1'}],
              },
            ],
          });
        }
        if (req.path == '/inventories/by/shop/shop_1') {
          return _json({
            'data': [
              {
                'id': 'p1',
                'ui_id': 'SKU-1',
                'name': 'Olive Oil 1L',
                'categories': ['Grocery'],
                'unit': 'btl',
              },
              {
                'id': 'p2',
                'ui_id': 'SKU-2',
                'name': 'Face Wash',
                'categories': ['Personal Care'],
                'unit': 'pcs',
              },
            ],
          });
        }
        if (req.path == '/suppliers/by/shop/shop_1') {
          return _json({
            'data': [
              {'id': 's1', 'name': 'Metro Wholesale'},
            ],
          });
        }
        return _json({});
      });

      final data = await repo.getDashboardData(
        shopId: 'shop_1',
        period: DashboardPeriod.today,
      );

      expect(analyticsReq?.queryParameters['shop_id'], 'shop_1');
      expect(analyticsReq?.queryParameters['start_date'], ymd);
      expect(data.kpis.netRevenue, 3000);
      expect(data.kpis.totalProfit, 900);
      expect(data.kpis.offlineOrdersCount, 1);
      expect(data.kpis.onlineOrdersCount, 1);
      expect(data.kpis.averageOrderValue, 1500);
      expect(data.inventory.totalProducts, 45);
      expect(data.inventory.activeSkus, 42);
      expect(data.inventory.lowStockCount, 3);
      expect(data.financial.customerReceivables, 500);
      expect(data.financial.supplierPayables, 1200);
      expect(data.financial.totalCollected, 2500);
      expect(data.paymentBreakdown.map((e) => e.method), containsAll(['UPI', 'Cash', 'On Credit']));
      expect(data.categorySales.first.categoryName, 'Grocery');
      expect(data.topProducts.first.name, 'Olive Oil 1L');
      expect(data.topSuppliers.first.name, 'Metro Wholesale');
      expect(data.lowStockItems.first.name, 'Olive Oil 1L');
      expect(data.recentPurchases.first.supplierName, 'Metro Wholesale');
    });

    test('getDashboardData tolerates enrichment failures and syncDashboard posts params', () async {
      RequestOptions? syncReq;
      final repo = _buildRepo((req) async {
        if (req.path == '/analytics-dashboard/') {
          return _json({
            'overview': {
              'sales': {
                'total_sales': 3,
                'total_sales_amounts': 4500,
                'total_cost': 3000,
                'total_profit': 1500,
              },
              'inventory': {'total_active_products': 10},
            },
            'top': {
              'top_products': [
                {
                  'product_id': 'p9',
                  'product_name': 'Basmati Rice',
                  'total_sales_stocks': 5,
                  'total_sales_amounts': 4500,
                  'total_profit': 1500,
                },
              ],
            },
          });
        }
        if (req.path == '/analytics-dashboard/sync') {
          syncReq = req;
          return _json({'success': true, 'job_id': 'job_1'});
        }
        return _json({'detail': {'msg': 'Unavailable'}}, status: 500);
      });

      final data = await repo.getDashboardData(
        shopId: 'shop_1',
        period: DashboardPeriod.month,
      );
      expect(data.kpis.netRevenue, 4500);
      expect(data.topProducts.first.name, 'Basmati Rice');
      expect(data.trendPoints, hasLength(1));

      await repo.syncDashboard(shopId: 'shop_1');
      expect(syncReq?.method, 'POST');
      expect(syncReq?.path, '/analytics-dashboard/sync');
      expect(syncReq?.queryParameters['shop_id'], 'shop_1');
      expect(syncReq?.queryParameters['user_id'], 'usr_1');
    });

    test('dashboardRepositoryProvider switches between mock and live', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(
        mockContainer.read(dashboardRepositoryProvider),
        isA<MockDashboardRepository>(),
      );

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(
        liveContainer.read(dashboardRepositoryProvider),
        isA<ApiDashboardRepository>(),
      );
    });
  });
}
