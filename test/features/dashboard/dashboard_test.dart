import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/dashboard/data/repositories/mock_dashboard_repository.dart';
import 'package:mobile_app/features/dashboard/presentation/screens/dashboard_screen.dart';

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
      expect(data.kpis.netRevenue, equals(48450.00));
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
    });

    test('getDashboardData returns different metrics for week, month and year', () async {
      final weekData = await repository.getDashboardData(
        shopId: 'shop_001',
        period: DashboardPeriod.week,
      );
      final monthData = await repository.getDashboardData(
        shopId: 'shop_001',
        period: DashboardPeriod.month,
      );
      final yearData = await repository.getDashboardData(
        shopId: 'shop_001',
        period: DashboardPeriod.year,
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
      expect(find.text('Live POS'), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);

      // 2. Verify KPI Cards
      expect(find.text('NET REVENUE'), findsOneWidget);
      expect(find.text('TOTAL PROFIT'), findsOneWidget);
      expect(find.text('GROSS SALES'), findsOneWidget);
      expect(find.text('TOTAL ORDERS'), findsOneWidget);
      expect(find.text('In-Store POS'), findsOneWidget);
      expect(find.text('Online App'), findsOneWidget);

      // 3. Verify Inventory and Financial Cards
      expect(find.text('Inventory Health'), findsOneWidget);
      expect(find.text('Financial Balance'), findsOneWidget);
      expect(find.text('Collection Efficiency'), findsOneWidget);

      // 4. Verify Charts
      expect(find.text('Revenue & Profit Trends'), findsOneWidget);
      expect(find.text('Payment Methods'), findsOneWidget);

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
}
