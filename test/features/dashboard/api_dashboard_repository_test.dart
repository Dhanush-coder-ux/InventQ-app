import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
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
  ) => handler(options);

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
  return ApiDashboardRepository(apiClient: ApiClient(dio));
}

class _DelayedDashboardRepository extends MockDashboardRepository {
  final pending = <DashboardPeriod, Completer<DashboardData>>{};

  @override
  Future<DashboardData> getDashboardData({
    required String shopId,
    required DashboardPeriod period,
    DateTime? customStart,
    DateTime? customEnd,
    String? supplierId,
    bool isGstRegistered = true,
  }) {
    return (pending[period] = Completer<DashboardData>()).future;
  }
}

void main() {
  group('ApiDashboardRepository & DashboardDtoMapper', () {
    test(
      'dashboard keeps the latest period when responses finish out of order',
      () async {
        final repository = _DelayedDashboardRepository();
        final container = ProviderContainer(
          overrides: [
            appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
            activeShopIdProvider.overrideWithValue('shop_1'),
            dashboardRepositoryProvider.overrideWithValue(repository),
          ],
        );
        addTearDown(container.dispose);
        final controller = container.read(dashboardControllerProvider.notifier);
        controller.setPeriod(DashboardPeriod.today);
        for (final period in [DashboardPeriod.today, DashboardPeriod.month]) {
          repository.pending[period]!.complete(
            DashboardDtoMapper.fromUnifiedPayload(const {}, period: period),
          );
        }
        await Future<void>.delayed(Duration.zero);
        expect(
          container.read(dashboardControllerProvider).requireValue.period,
          DashboardPeriod.today,
        );
      },
    );

    test(
      'manual analytics sync posts to /automations/jobs/analytics-sync',
      () async {
        RequestOptions? captured;
        final repo = _buildRepo((request) async {
          captured = request;
          return _json({'queued': true});
        });
        await repo.syncDashboard(shopId: 'shop_1');
        expect(captured?.method, 'POST');
        expect(captured?.path, '/automations/jobs/analytics-sync');
        expect(captured?.queryParameters['shop_id'], 'shop_1');
      },
    );
    test(
      'periodDateRange produces expected boundaries for each DashboardPeriod',
      () {
        final ref = DateTime(2026, 2, 18, 14, 30); // Wednesday
        final today = DashboardDtoMapper.periodDateRange(
          DashboardPeriod.today,
          now: ref,
        );
        expect(today.start, DateTime(2026, 2, 18, 0, 0, 0));
        expect(today.end, DateTime(2026, 2, 18, 23, 59, 59));

        final week = DashboardDtoMapper.periodDateRange(
          DashboardPeriod.week,
          now: ref,
        );
        expect(week.start, DateTime(2026, 2, 16, 0, 0, 0));
        expect(week.end, DateTime(2026, 2, 22, 23, 59, 59));

        final month = DashboardDtoMapper.periodDateRange(
          DashboardPeriod.month,
          now: ref,
        );
        expect(month.start, DateTime(2026, 2, 1, 0, 0, 0));
        expect(month.end, DateTime(2026, 2, 28, 23, 59, 59));
      },
    );

    test(
      'uses server dashboard totals and KPI cards with shop date and GST filters',
      () async {
        final calls = <RequestOptions>[];
        final repo = _buildRepo((req) async {
          calls.add(req);
          if (req.path == '/analytics/dashboard') {
            return _json({
              'summary': {
                'total_orders': 2,
                'total_revenue': 3000,
                'total_profit': 900,
                'total_landed_cost': 2100,
                'offline_orders': 1,
                'online_orders': 1,
                'total_purchases': 3,
                'total_purchase_amount': 1200,
              },
              'top_selling_products': [
                {
                  'product_id': 'p1',
                  'product_name': 'Olive Oil',
                  'qty_sold': 3,
                  'revenue': 600,
                },
              ],
              'top_suppliers': [
                {
                  'supplier_id': 's1',
                  'supplier_name': 'Metro',
                  'purchase_count': 3,
                  'total_purchase_amount': 1200,
                },
              ],
            });
          }
          if (req.path == '/analytics/kpi-cards') {
            return _json({
              'kpis': {
                'product': {'total_products': 45, 'active_products': 42},
                'inventory': {'low_stock_items': 3},
                'purchase': {'outstanding_purchase_amount': 500},
              },
            });
          }
          if (req.path == '/orders/shop/shop_1') {
            return _json({
              'items': [
                {'id': 'one', 'grand_total': 150},
              ],
            });
          }
          return _json({'items': []});
        });
        final data = await repo.getDashboardData(
          shopId: 'shop_1',
          period: DashboardPeriod.today,
          isGstRegistered: false,
        );
        for (final req in calls.where(
          (r) => r.path.startsWith('/analytics/'),
        )) {
          expect(req.queryParameters['shop_id'], 'shop_1');
          expect(
            req.queryParameters['start_date'],
            DashboardDtoMapper.formatYmd(DateTime.now()),
          );
          expect(req.queryParameters['include_gst'], false);
        }
        expect(data.kpis.totalOrders, 2);
        expect(data.kpis.netRevenue, 3000);
        expect(data.kpis.totalProfit, 900);
        expect(data.kpis.averageOrderValue, 1500);
        expect(data.inventory.totalProducts, 45);
        expect(data.inventory.activeSkus, 42);
        expect(data.inventory.lowStockCount, 3);
        expect(data.financial.supplierPayables, 500);
        expect(data.topProducts.single.name, 'Olive Oil');
        expect(data.topProducts.single.unitsSold, 3);
        expect(data.topSuppliers.single.totalVolume, 1200);
        expect(data.recentSales.single.amount, 150);
      },
    );

    test(
      'uses net Analytics figures and real daily points for a GST shop',
      () async {
        final repo = _buildRepo((request) async {
          if (request.path == '/analytics/kpi-cards') {
            return _json({'ui_msg': 'Unavailable'}, status: 503);
          }
          if (request.path != '/analytics/dashboard') return _json([]);
          expect(request.queryParameters['include_gst'], false);
          expect(request.queryParameters['supplier_id'], 's1');
          return _json({
            'include_gst': false,
            'summary': {
              'total_orders': 2,
              'total_revenue': 1500,
              'total_received_amount': 1700,
              'total_landed_cost': 1050,
              'total_profit': 450,
              'total_purchases': 1,
              'total_purchase_amount': 1000,
              'total_purchase_gross': 1180,
              'total_paid_to_suppliers': 800,
              'output_gst': 270,
              'itc_input_gst': 180,
              'total_procurement_itc': 180,
              'sold_items_itc': 100,
              'net_gst_payable': 170,
            },
            'sales_trend': [
              {'date': '2026-04-02', 'revenue': 500, 'profit': -50},
              {'date': '2026-04-01', 'revenue': 1000, 'profit': 500},
            ],
            'top_selling_products': [
              {'product_id': 'p2', 'qty_sold': 9, 'revenue': 400},
            ],
            'top_revenue_products': [
              {
                'product_id': 'p1',
                'qty_sold': 2,
                'revenue': 1100,
                'profit': -55,
              },
            ],
            'top_suppliers': [
              {
                'supplier_id': 's1',
                'purchase_count': 1,
                'outstanding_amount': 380,
              },
            ],
          });
        });
        final data = await repo.getDashboardData(
          shopId: 'shop_1',
          period: DashboardPeriod.all,
          supplierId: 's1',
        );
        expect(data.kpis.displayedRevenue, 1500);
        expect(data.kpis.displayedPurchase, 1000);
        expect(data.kpis.purchasePaidAmount, 800);
        expect(data.kpis.supplierPayables, 380);
        expect(data.kpis.receivedAmount, 1700);
        expect(data.kpis.averageOrderValue, 750);
        expect(data.kpis.totalProfit, 450);
        expect(data.kpis.inputTaxCredit, 100);
        expect(data.kpis.netGstPayable, 170);
        expect(data.trendPoints.map((p) => p.revenue), [1000, 500]);
        expect(data.trendPoints.map((p) => p.profit), [500, -50]);
        expect(data.topProducts.single.id, 'p1');
        expect(data.topProducts.single.profitMargin, -5);
        expect(data.topSuppliers.single.pendingDues, 380);
      },
    );

    test(
      'uses settled totals when Analytics has not projected recent orders',
      () {
        final data = DashboardDtoMapper.fromUnifiedPayload(
          {
            'summary': {'total_orders': 0, 'total_revenue': 0},
          },
          period: DashboardPeriod.all,
          isGstRegistered: false,
          orders: [
            {
              'id': 'order',
              'status': 'PARTIALLY_RETURNED',
              'grand_total': 60,
              'paid_amount': 40,
              'remaining_amount': 20,
              'refund_amount': 40,
              'payment_splits': [
                {'payment_method': 'CASH', 'amount': 40},
              ],
            },
            {'id': 'return', 'record_type': 'RETURN', 'grand_total': 40},
          ],
        );
        expect(data.kpis.totalOrders, 1);
        expect(data.kpis.displayedRevenue, 60);
        expect(data.kpis.partiallyReturnedOrdersCount, 1);
        expect(data.kpis.receivedAmount, 40);
        expect(data.kpis.customerReceivables, 20);
        expect(data.paymentBreakdown.map((item) => item.amount), [40, 20]);
      },
    );

    test(
      'retains server totals when optional lists fail and propagates dashboard failures',
      () async {
        var failDashboard = false;
        final repo = _buildRepo((req) async {
          if (req.path == '/analytics/dashboard' && !failDashboard) {
            return _json({
              'summary': {'total_orders': 3, 'total_revenue': 4500},
            });
          }
          if (req.path == '/analytics/kpi-cards') return _json({'kpis': {}});
          return _json({'detail': 'Unavailable'}, status: 500);
        });
        final data = await repo.getDashboardData(
          shopId: 'shop_1',
          period: DashboardPeriod.today,
        );
        expect(data.kpis.netRevenue, 4500);
        expect(data.recentSales, isEmpty);
        failDashboard = true;
        await expectLater(
          repo.getDashboardData(
            shopId: 'shop_1',
            period: DashboardPeriod.today,
          ),
          throwsA(isA<ApiException>()),
        );
      },
    );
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

    test('paginates orders beyond 100 records without truncation', () async {
      final nowIso = DateTime.now().toIso8601String();
      final requestedOffsets = <int>[];
      final repo = _buildRepo((req) async {
        if (req.path == '/analytics/dashboard') {
          return _json({'overview': {}, 'trends': {}});
        }
        if (req.path.startsWith('/orders/')) {
          final offset = (req.queryParameters['offset'] as int?) ?? 0;
          final limit = (req.queryParameters['limit'] as int?) ?? 200;
          requestedOffsets.add(offset);
          final count = offset == 0 ? limit : 50; // 200 + 50 = 250 total orders
          return _json(
            List.generate(count, (i) {
              final idx = offset + i + 1;
              return {
                'id': 'ord_$idx',
                'created_at': nowIso,
                'status': 'COMPLETED',
                'total_amount': 100.0,
                'payment_method': 'CASH',
                'items': [
                  {
                    'product_id': 'p1',
                    'name': 'Item',
                    'quantity': 1,
                    'sell_price': 100.0,
                    'buy_price': 60.0,
                  },
                ],
              };
            }),
          );
        }
        return _json([]);
      });

      final data = await repo.getDashboardData(
        shopId: 'shop_1',
        period: DashboardPeriod.today,
        isGstRegistered: false,
      );

      expect(requestedOffsets, equals([0, 200]));
      expect(data.kpis.totalOrders, 250);
      expect(data.kpis.displayedRevenue, 25000.0);
    });

    test(
      'allocates partial refund proportionally across split payments',
      () async {
        final nowIso = DateTime.now().toIso8601String();
        final repo = _buildRepo((req) async {
          if (req.path == '/analytics/dashboard') {
            return _json({'overview': {}, 'trends': {}});
          }
          if (req.path.startsWith('/orders/')) {
            return _json([
              {
                'id': 'ord_split',
                'created_at': nowIso,
                'status': 'PARTIALLY_RETURNED',
                'total_amount': 1000.0,
                'refund_amount': 200.0,
                'payment_infos': {
                  'CASH': {'amount': 600.0},
                  'UPI': {'amount': 400.0},
                },
                'items': [
                  {
                    'product_id': 'p1',
                    'name': 'Item A',
                    'quantity': 5,
                    'returned_quantity': 1,
                    'sell_price': 200.0,
                    'buy_price': 120.0,
                  },
                ],
              },
            ]);
          }
          return _json([]);
        });

        final data = await repo.getDashboardData(
          shopId: 'shop_1',
          period: DashboardPeriod.today,
          isGstRegistered: false,
        );

        final cash = data.paymentBreakdown.firstWhere(
          (e) => e.method == 'Cash',
        );
        final upi = data.paymentBreakdown.firstWhere((e) => e.method == 'UPI');
        // 200 refund split 60/40 => Cash 600 - 120 = 480, UPI 400 - 80 = 320
        expect(cash.amount, closeTo(480.0, 0.01));
        expect(upi.amount, closeTo(320.0, 0.01));
        expect(data.kpis.displayedRevenue, closeTo(800.0, 0.01));
        expect(data.kpis.partiallyReturnedOrdersCount, 1);
        expect(data.kpis.fullyReturnedOrdersCount, 0);
      },
    );

    test(
      'computes Net Purchase from {purchases: [...]} envelope, item_infos, string numbers, returns, and pending outstanding',
      () async {
        final nowIso = DateTime.now().toIso8601String();
        int? firstPurchaseOffset;
        final repo = _buildRepo((req) async {
          if (req.path == '/analytics/dashboard') {
            return _json({
              'overview': {
                'purchase': {
                  'total_purchase': 0,
                  'total_purchase_amounts': 0,
                  'total_purchase_stocks': 0,
                  'total_outstanding_amounts': 0,
                },
                'supplier': {'total_outstandings': '80000000.00'},
              },
              'trends': {},
            });
          }
          if (req.path.startsWith('/purchases/shop/')) {
            firstPurchaseOffset = req.queryParameters['offset'] as int?;
            return _json({
              'purchases': [
                {
                  'id': 'pur_1',
                  'purchase_date': nowIso,
                  'status': 'COMPLETED',
                  'payment_status': 'PENDING',
                  'item_infos': {
                    'total_pur_cost': '80000000.00',
                    'total_gst_amount': '0',
                    'total_stocks': '200',
                  },
                  'items': [
                    {
                      'product_id': 'p1',
                      'quantity': '120',
                      'total_amount': '48000000',
                    },
                    {
                      'product_id': 'p2',
                      'quantity': '80',
                      'total_amount': '32000000',
                    },
                  ],
                },
              ],
            });
          }
          return _json([]);
        });

        final data = await repo.getDashboardData(
          shopId: 'shop_1',
          period: DashboardPeriod.month,
          isGstRegistered: true,
        );

        expect(firstPurchaseOffset, 0);
        expect(data.kpis.displayedPurchase, closeTo(80000000.0, 0.01));
        expect(data.kpis.totalPurchaseCount, 1);
        expect(data.kpis.totalPurchaseStocks, 200);
        expect(data.kpis.supplierPayables, closeTo(80000000.0, 0.01));
      },
    );

    test(
      'computes Net Purchase excl. GST with GST-inclusive records, returns, debit notes, and empty/null safety',
      () async {
        final nowIso = DateTime.now().toIso8601String();
        final repo = _buildRepo((req) async {
          if (req.path == '/analytics/dashboard') {
            return _json({'overview': {}, 'trends': {}});
          }
          if (req.path.startsWith('/purchases/shop/')) {
            return _json([
              {
                'id': 'pur_gst_1',
                'created_at': nowIso,
                'status': 'COMPLETED',
                'payment_status': 'PENDING',
                'total_amount': '11800.00',
                'gst_amount': '1800.00',
                'items': [
                  {'product_id': 'p1', 'quantity': 10, 'total_amount': 11800},
                ],
                'returns': [
                  {
                    'total_return_amount': '1180.00',
                    'gst_amount': '180.00',
                    'items': [
                      {'quantity': 1},
                    ],
                  },
                ],
              },
              {
                'id': 'pur_gst_2',
                'created_at': nowIso,
                'status': 'COMPLETED',
                'payment_status': 'PAID',
                'grand_total': 5900,
                'tax_amount': 900,
                'items': [
                  {'product_id': 'p2', 'quantity': 5, 'total_amount': 5900},
                ],
                'debit_notes': [
                  {'amount': 590},
                ],
              },
              {
                // Null/missing fields should not crash
                'id': 'pur_empty_fields',
                'created_at': nowIso,
                'status': 'COMPLETED',
              },
            ]);
          }
          return _json([]);
        });

        final data = await repo.getDashboardData(
          shopId: 'shop_1',
          period: DashboardPeriod.month,
          isGstRegistered: true,
        );

        // pur_gst_1: 11800 - 1180 = 10620 (excl GST: 10620 - (1800 - 180) = 9000)
        // pur_gst_2: 5900 - 590 = 5310 (GST proportional: 900 - 90 = 810, excl GST: 4500)
        // Total excl GST = 13500
        expect(data.kpis.displayedPurchase, closeTo(13500.0, 0.01));
        expect(data.kpis.totalPurchaseReturns, closeTo(1770.0, 0.01));
        expect(data.kpis.totalPurchaseCount, 3);
        expect(data.kpis.totalPurchaseStocks, 14); // 10 - 1 + 5
        expect(
          data.kpis.supplierPayables,
          closeTo(10620.0, 0.01),
        ); // pur_gst_1 pending net

        // Empty dataset safety
        final emptyRepo = _buildRepo((_) async => _json([]));
        final emptyData = await emptyRepo.getDashboardData(
          shopId: 'shop_1',
          period: DashboardPeriod.month,
        );
        expect(emptyData.kpis.displayedPurchase, 0.0);
        expect(emptyData.kpis.totalPurchaseCount, 0);
        expect(emptyData.kpis.totalPurchaseStocks, 0);
        expect(emptyData.kpis.supplierPayables, 0.0);
      },
    );
  });
}
