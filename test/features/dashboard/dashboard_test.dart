import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/core/utils/currency_formatter.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/dashboard/data/repositories/mock_dashboard_repository.dart';
import 'package:mobile_app/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:mobile_app/features/dashboard/presentation/widgets/inventory_overview_card.dart';
import 'package:mobile_app/features/dashboard/presentation/widgets/revenue_trend_chart_card.dart';

void main() {
  group('MockDashboardRepository Tests', () {
    late MockDashboardRepository repository;

    setUp(() {
      repository = MockDashboardRepository();
    });

    test('getDashboardData returns correct data for today', () async {
      final data = await repository.getDashboardData(
        shopId: 'shop_001',
        period: DashboardPeriod.today,
      );

      expect(data.period, equals(DashboardPeriod.today));
      // GST-registered default deducts 12% output GST from mock gross netRevenue (48450 - 5814 = 42636)
      expect(data.kpis.netRevenue, equals(42636.00));
      expect(data.kpis.totalProfit, equals(12620.00));
      expect(data.kpis.totalOrders, equals(38));
      expect(data.inventory.totalProducts, equals(1420));
      expect(data.inventory.lowStockCount, equals(14));
      expect(data.financial.customerReceivables, equals(42800.00));
      expect(data.trendPoints.length, equals(7));
      expect(data.paymentBreakdown.length, equals(4));
      expect(data.categorySales.length, equals(5));
      expect(data.topProducts.isNotEmpty, isTrue);
      expect(data.lowStockItems.isNotEmpty, isTrue);
      expect(data.recentSales.isNotEmpty, isTrue);

      final nonGstData = await repository.getDashboardData(
        shopId: 'shop_001',
        period: DashboardPeriod.today,
        isGstRegistered: false,
      );
      expect(nonGstData.kpis.netRevenue, equals(48450.00));
    });

    test('getDashboardData returns different metrics for week, month and year', () async {
      final weekData = await repository.getDashboardData(
        shopId: 'shop_001',
        period: DashboardPeriod.week,
        isGstRegistered: false,
      );
      final monthData = await repository.getDashboardData(
        shopId: 'shop_001',
        period: DashboardPeriod.month,
        isGstRegistered: false,
      );
      final yearData = await repository.getDashboardData(
        shopId: 'shop_001',
        period: DashboardPeriod.year,
        isGstRegistered: false,
      );

      expect(weekData.kpis.netRevenue, equals(342800.00));
      expect(monthData.kpis.netRevenue, equals(1485600.00));
      expect(yearData.kpis.netRevenue, equals(18240000.00));
    });
  });

  group('DashboardScreen Widget Tests', () {
    testWidgets('Dashboard renders all sections and handles tab switching', (WidgetTester tester) async {
      // Set test screen size large enough for mobile viewport
      tester.view.physicalSize = const Size(412, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: DashboardScreen(),
          ),
        ),
      );

      // Settle async riverpod provider
      await tester.pumpAndSettle();

      // 1. Verify Header
      expect(find.text('Live Billing'), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

      // 2. Verify React-parity KPI Cards (and absence of Flutter-only cards)
      expect(find.text('NET PURCHASE'), findsOneWidget);
      expect(find.text('NET REVENUE'), findsOneWidget);
      expect(find.text('NET PROFIT'), findsOneWidget);
      expect(find.text('GST PAYABLE'), findsOneWidget);
      expect(find.text('TOTAL ORDERS'), findsWidgets);
      expect(find.text('GROSS SALES'), findsNothing);
      expect(find.text('In-Store POS'), findsNothing);
      expect(find.text('Online App'), findsNothing);

      // 3. Verify React Row 2 Profitability & Quick Stats (and absence of Flutter-only cards)
      expect(find.text('Profitability'), findsOneWidget);
      expect(find.text('Quick Stats'), findsOneWidget);
      expect(find.text('Inventory Health'), findsNothing);
      expect(find.text('Financial Balance'), findsNothing);

      // 4. Verify Charts
      expect(find.text('Revenue & Profit Trend'), findsOneWidget);
      expect(find.text('Sales by Payment'), findsOneWidget);

      // Scroll down to Business Intelligence Section
      await tester.scrollUntilVisible(
        find.text('Business Intelligence'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      // 5. Verify Business Intelligence Section
      expect(find.text('Business Intelligence'), findsOneWidget);
      expect(find.text('Top Products'), findsOneWidget);
      expect(find.text('Low Stock'), findsOneWidget);
      expect(find.text('Recent Sales'), findsOneWidget);

      // Switch to Low Stock Tab
      await tester.tap(find.text('Low Stock'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('India Gate Basmati Rice Feast Rozzana 5kg'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('India Gate Basmati Rice Feast Rozzana 5kg'), findsOneWidget);

      // Switch to Recent Sales Tab
      await tester.scrollUntilVisible(
        find.text('Recent Sales'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recent Sales'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('INV-2026-0842'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('INV-2026-0842'), findsOneWidget);
    });
  });

  group('RevenueTrendChartCard Alignment & Boundary Tests', () {
    test('CurrencyFormatter.formatShort formats negative values compactly', () {
      expect(CurrencyFormatter.formatShort(-1500000), equals('-₹15.00 L'));
      expect(CurrencyFormatter.formatShort(-5200), equals('-₹5.2 K'));
      expect(CurrencyFormatter.formatShort(2000000), equals('₹20.00 L'));
    });

    testWidgets(
        'includes negative profit inside Y-axis bounds, enables clipping, and stays above Inventory Health across target widths',
        (WidgetTester tester) async {
      final points = [
        const TrendPoint(label: '13 Nov', revenue: 1620000, profit: -1850000),
        const TrendPoint(label: '19 Nov', revenue: 460000, profit: -920000),
        const TrendPoint(label: '20 Nov', revenue: 140000, profit: 35000),
      ];
      const inventory = InventoryOverview(
        totalProducts: 2,
        activeSkus: 3,
        totalStockUnits: 1800,
        lowStockCount: 0,
        outOfStockCount: 0,
      );

      for (final width in [320.0, 360.0, 393.0, 412.0]) {
        tester.view.physicalSize = Size(width, 840);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      RevenueTrendChartCard(
                        trendPoints: points,
                        period: DashboardPeriod.month,
                      ),
                      const SizedBox(height: 16),
                      const InventoryOverviewCard(inventory: inventory),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Revenue & Profit Trend'), findsOneWidget);
        expect(find.text('13 Nov'), findsOneWidget);
        expect(find.text('20 Nov'), findsOneWidget);

        final lineChart = tester.widget<LineChart>(find.byType(LineChart));
        final data = lineChart.data;
        final plot = tester.getRect(find.byType(LineChart));
        final plotLeft =
            plot.left + data.titlesData.leftTitles.sideTitles.reservedSize;
        final plotRight =
            plot.right - data.titlesData.rightTitles.sideTitles.reservedSize;
        Rect? previousLabel;
        for (final (index, point) in points.indexed) {
          final labelFinder = find.text(point.label);
          if (labelFinder.evaluate().isEmpty) continue;
          final x =
              plotLeft +
              (index - data.minX) /
                  (data.maxX - data.minX) *
                  (plotRight - plotLeft);
          final label = tester.getRect(labelFinder);
          expect(label.center.dx, closeTo(x, 1));
          expect(label.left, greaterThanOrEqualTo(plotLeft - 2.0));
          expect(label.right, lessThanOrEqualTo(plotRight + 2.0));
          if (previousLabel != null) {
            expect(label.left, greaterThan(previousLabel.right));
          }
          previousLabel = label;
        }
        expect(
          tester.getTopLeft(find.text('Revenue')).dy,
          greaterThan(
            tester.getBottomLeft(find.text('Revenue & Profit Trend')).dy,
          ),
        );
        expect(data.minY, lessThanOrEqualTo(-1850000));
        expect(data.maxY, greaterThanOrEqualTo(1620000));
        expect(data.clipData, equals(const FlClipData.all()));
        expect(data.lineBarsData.length, equals(2));
        expect(data.lineBarsData[0].preventCurveOverShooting, isTrue);
        expect(data.lineBarsData[1].preventCurveOverShooting, isTrue);

        // Verify chart card and Inventory Health card do not overlap vertically.
        final chartRect =
            tester.getRect(find.byType(RevenueTrendChartCard));
        final invRect =
            tester.getRect(find.byType(InventoryOverviewCard));
        expect(invRect.top, greaterThanOrEqualTo(chartRect.bottom + 15.0));
      }

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    testWidgets(
        'scales cleanly when profit exceeds revenue or only a single point exists',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: RevenueTrendChartCard(
                trendPoints: [
                  TrendPoint(label: '27 Nov', revenue: 5000, profit: 12000),
                ],
                period: DashboardPeriod.today,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final lineChart = tester.widget<LineChart>(find.byType(LineChart));
      expect(lineChart.data.minX, equals(-0.5));
      expect(lineChart.data.maxX, equals(0.5));
      expect(lineChart.data.maxY, greaterThanOrEqualTo(12000));
      expect(find.text('27 Nov'), findsOneWidget);
    });
  });
}
