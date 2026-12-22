import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/dashboard/data/mappers/dashboard_dto_mapper.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/dashboard/data/repositories/api_dashboard_repository.dart';
import 'package:mobile_app/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:mobile_app/features/dashboard/presentation/widgets/kpi_cards_section.dart';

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

void main() {
  group('Phase 4 — React Dashboard & Analytics Math & API Parity', () {
    test(
      'All Time sends explicit dates, supplier scope and net mode to Analytics',
      () async {
        final capturedRequests = <RequestOptions>[];
        final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
          ..httpClientAdapter = _FakeAdapter((opts) async {
            capturedRequests.add(opts);
            return _json({});
          })
          ..interceptors.add(ErrorInterceptor());

        final repo = ApiDashboardRepository(
          apiClient: ApiClient(dio),

          gstRegisteredGetter: () => true,
        );

        await repo.getDashboardData(
          shopId: 'shop_x',
          period: DashboardPeriod.all,
          supplierId: 'supp_12',
        );

        final allReq = capturedRequests.firstWhere(
          (r) => r.path == '/analytics/dashboard',
        );
        expect(allReq.queryParameters['shop_id'], 'shop_x');
        expect(allReq.queryParameters['supplier_id'], 'supp_12');
        expect(allReq.queryParameters['include_gst'], false);
        final kpiReq = capturedRequests.firstWhere(
          (r) => r.path == '/analytics/kpi-cards',
        );
        expect(kpiReq.queryParameters, allReq.queryParameters);
        expect(allReq.queryParameters['start_date'], '1970-01-01');
        expect(
          allReq.queryParameters['end_date'],
          DashboardDtoMapper.formatYmd(DateTime.now()),
        );

        capturedRequests.clear();
        await repo.getDashboardData(
          shopId: 'shop_x',
          period: DashboardPeriod.custom,
          customStart: DateTime(2026, 11, 1),
          customEnd: DateTime(2026, 11, 15),
        );
        final customReq = capturedRequests.firstWhere(
          (r) => r.path == '/analytics/dashboard',
        );
        expect(customReq.queryParameters['start_date'], '2026-11-01');
        expect(customReq.queryParameters['end_date'], '2026-11-15');
      },
    );

    test(
      'computes GST Output, ITC, Freight, Returns & Net Realized Profit matching React',
      () {
        final now = DateTime(2026, 11, 20, 14, 0);
        final orders = [
          {
            'id': 'ord_1',
            'status': 'COMPLETED',
            'created_at': now.toIso8601String(),
            'calculation_infos': {'grand_total': 1180.0, 'delivery_fee': 20.0},
            'payment_method': 'UPI',
            'items': [
              {
                'product_id': 'prod_1',
                'quantity': 1,
                'sell_price': 1180.0,
                'gst_rate': 18.0,
                'gst': 18.0,
                'buy_price': 500.0,
                'cost_includes_gst': false,
              },
            ],
          },
          {
            'id': 'ord_cancelled',
            'status': 'CANCELLED',
            'created_at': now.toIso8601String(),
            'calculation_infos': {'grand_total': 9999.0},
          },
        ];
        final purchases = [
          {
            'id': 'pur_1',
            'supplier_id': 'supp_1',
            'status': 'RECEIVED',
            'purchase_date': now.toIso8601String(),
            'total_amount': 1180.0,
            'calculation_infos': {
              'grand_total': 1180.0,
              'total_tax': 180.0,
              'total_charges': 40.0,
            },
            'items': [
              {
                'product_id': 'prod_1',
                'stocks': 2,
                'unit_cost_with_gst': 590.0,
              },
            ],
          },
        ];

        final gstData = DashboardDtoMapper.fromUnifiedPayload(
          const <String, dynamic>{},
          period: DashboardPeriod.today,
          isGstRegistered: true,
          orders: orders,
          purchases: purchases,
          suppliers: const [
            {'id': 'supp_1', 'name': 'Metro Supplier'},
          ],
          now: now,
        );

        // Output GST on ₹1180 @ 18% inclusive = ₹180; Cost = ₹590 -> ITC = ₹90;
        // Transport = ₹20 (delivery_fee) + ₹20 (₹40 freight / 2 stocks * 1 sold) = ₹40.
        expect(gstData.kpis.outputGstAmount, closeTo(180.0, 0.01));
        expect(gstData.kpis.inputTaxCredit, closeTo(90.0, 0.01));
        expect(gstData.kpis.netGstPayable, closeTo(90.0, 0.01));
        expect(gstData.kpis.transportCharges, closeTo(40.0, 0.01));
        // Net taxable revenue = 1180 - 180 = 1000
        expect(gstData.kpis.netRevenue, closeTo(1000.0, 0.01));
        // Gross profit = 1180 - 590 = 590; Net profit = 590 - 180 - 40 + 90 = 460
        expect(gstData.kpis.totalProfit, closeTo(460.0, 0.01));
        expect(gstData.supplierOptions.single.name, 'Metro Supplier');

        // Non-GST mode zeroes output GST, ITC & GST payable.
        final nonGstData = DashboardDtoMapper.fromUnifiedPayload(
          const <String, dynamic>{},
          period: DashboardPeriod.today,
          isGstRegistered: false,
          orders: orders,
          purchases: purchases,
          now: now,
        );
        expect(nonGstData.kpis.outputGstAmount, 0.0);
        expect(nonGstData.kpis.inputTaxCredit, 0.0);
        expect(nonGstData.kpis.netGstPayable, 0.0);
        expect(nonGstData.kpis.netRevenue, closeTo(1180.0, 0.01));
        expect(nonGstData.kpis.totalProfit, closeTo(550.0, 0.01));
      },
    );

    testWidgets(
      'ProfitBreakdownSheet & Non-GST mode KPI cards behave accurately',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: KpiCardsSection(
                  kpis: DashboardKpis(
                    netRevenue: 10000,
                    revenueGrowth: 10,
                    totalProfit: 2200,
                    profitGrowth: 5,
                    grossSales: 11800,
                    offlineSalesAmount: 8000,
                    offlineOrdersCount: 8,
                    onlineSalesAmount: 2000,
                    onlineOrdersCount: 2,
                    averageOrderValue: 1000,
                    totalOrders: 10,
                    ordersGrowth: 4,
                    isGstRegistered: false,
                    totalPurchaseAmount: 6200,
                    totalPurchaseCount: 4,
                    totalCostOfGoods: 7600,
                    transportCharges: 200,
                    grossProfit: 2400,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Non-GST shop must hide GST PAYABLE card
        expect(find.text('NET PURCHASE'), findsOneWidget);
        expect(find.text('GST PAYABLE'), findsNothing);

        // Tap Profit card -> opens Profit & Tax Breakdown modal sheet
        await tester.tap(find.text('TOTAL PROFIT'));
        await tester.pumpAndSettle();
        expect(find.text('Profit & Tax Breakdown'), findsOneWidget);
        expect(find.text('Net Realized Profit'), findsOneWidget);
        expect(find.textContaining('Output GST'), findsNothing);
      },
    );

    testWidgets(
      'Dashboard renders cleanly across 320/360/393/412px and opens Top Suppliers BI tab',
      (tester) async {
        for (final size in const [
          Size(320, 720),
          Size(360, 800),
          Size(393, 873),
          Size(412, 915),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            const ProviderScope(child: MaterialApp(home: DashboardScreen())),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow on DashboardScreen at $size',
          );
        }

        tester.view.physicalSize = const Size(393, 873);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        expect(find.byIcon(Icons.sync_rounded), findsOneWidget);
        expect(find.text('All Time'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Suppliers'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Suppliers'));
        await tester.pumpAndSettle();
        expect(find.text('ITC Distribution Hub'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
