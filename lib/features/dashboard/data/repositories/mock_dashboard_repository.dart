import '../models/dashboard_models.dart';
import 'dashboard_repository.dart';

class MockDashboardRepository implements IDashboardRepository {
  static const _suppliers = [
    DashboardSupplierOption(id: 'supp_001', name: 'ITC Distribution Hub'),
    DashboardSupplierOption(id: 'supp_002', name: 'Amul Dairy Federation'),
    DashboardSupplierOption(id: 'supp_003', name: 'HUL Wholesale Supply'),
  ];

  @override
  Future<DashboardData> getDashboardData({
    required String shopId,
    required DashboardPeriod period,
    DateTime? customStart,
    DateTime? customEnd,
    String? supplierId,
    bool isGstRegistered = true,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));

    final DashboardData base;
    switch (period) {
      case DashboardPeriod.today:
        base = _getTodayData();
        break;
      case DashboardPeriod.week:
        base = _getWeekData();
        break;
      case DashboardPeriod.month:
        base = _getMonthData();
        break;
      case DashboardPeriod.year:
        base = _getYearData();
        break;
      case DashboardPeriod.all:
        base = _getAllTimeData();
        break;
      case DashboardPeriod.custom:
        base = _getCustomData(customStart, customEnd);
        break;
    }

    final cleanSupplier = (supplierId ?? '').trim();
    final filteredSuppliers = cleanSupplier.isEmpty
        ? base.topSuppliers
        : base.topSuppliers.where((s) => s.id == cleanSupplier).toList();
    final filteredPurchases = cleanSupplier.isEmpty
        ? base.recentPurchases
        : base.recentPurchases.take(1).toList();

    final k = base.kpis;
    final outputGst = isGstRegistered ? (k.netRevenue * 0.12).roundToDouble() : 0.0;
    final itc = isGstRegistered ? (k.netRevenue * 0.07).roundToDouble() : 0.0;
    final netGstPayable = isGstRegistered ? (outputGst - itc).clamp(0.0, double.infinity) : 0.0;
    final itcSurplus = isGstRegistered ? (itc - outputGst).clamp(0.0, double.infinity) : 0.0;
    final cogs = (k.netRevenue - k.totalProfit).clamp(0.0, double.infinity);

    final returnsRefunds = (k.grossSales - k.netRevenue).clamp(0.0, double.infinity);
    final taxableRev = isGstRegistered
        ? (k.netRevenue - outputGst).clamp(0.0, double.infinity)
        : k.netRevenue;
    final purchaseAmt = (k.netRevenue * 0.62).roundToDouble();
    final aov = k.totalOrders > 0
        ? double.parse((taxableRev / k.totalOrders).toStringAsFixed(2))
        : 0.0;

    return DashboardData(
      period: period,
      lastUpdated: base.lastUpdated,
      kpis: DashboardKpis(
        netRevenue: taxableRev,
        revenueGrowth: k.revenueGrowth,
        totalProfit: k.totalProfit,
        profitGrowth: k.profitGrowth,
        grossSales: k.grossSales,
        offlineSalesAmount: k.offlineSalesAmount,
        offlineOrdersCount: k.offlineOrdersCount,
        onlineSalesAmount: k.onlineSalesAmount,
        onlineOrdersCount: k.onlineOrdersCount,
        averageOrderValue: aov,
        totalOrders: k.totalOrders,
        ordersGrowth: k.ordersGrowth,
        isGstRegistered: isGstRegistered,
        totalReturnsRefunds: returnsRefunds,
        salesTaxableRevenue: taxableRev,
        outputGstAmount: outputGst,
        inputTaxCredit: itc,
        netGstPayable: netGstPayable,
        itcSurplus: itcSurplus,
        transportCharges: (k.netRevenue * 0.01).roundToDouble(),
        totalCostOfGoods: cogs,
        grossProfit: k.totalProfit + outputGst - itc,
        totalPurchaseAmount: purchaseAmt,
        totalPurchaseCount: 12,
        totalPurchaseStocks: 148,
        totalPurchaseReturns: (purchaseAmt * 0.03).roundToDouble(),
        totalPurchaseReturnsCount: 1,
        purchasePaidAmount:
            (purchaseAmt - base.financial.supplierPayables).clamp(0.0, purchaseAmt),
        supplierPayables: base.financial.supplierPayables,
        customerReceivables: base.financial.customerReceivables,
        receivedAmount: base.financial.totalCollected,
        salesReturnedProfit: (returnsRefunds * 0.18).roundToDouble(),
        partiallyReturnedOrdersCount: returnsRefunds > 0 ? 1 : 0,
        fullyReturnedOrdersCount: returnsRefunds > 0 ? 1 : 0,
        returnedOrdersCount: returnsRefunds > 0 ? 2 : 0,
      ),
      inventory: base.inventory,
      financial: base.financial,
      trendPoints: base.trendPoints,
      paymentBreakdown: base.paymentBreakdown,
      categorySales: base.categorySales,
      topProducts: base.topProducts,
      topCustomers: base.topCustomers,
      topSuppliers: filteredSuppliers,
      lowStockItems: base.lowStockItems,
      recentSales: base.recentSales,
      recentPurchases: filteredPurchases,
      supplierOptions: _suppliers,
      selectedSupplierId: cleanSupplier.isEmpty ? null : cleanSupplier,
      customStartDate: customStart,
      customEndDate: customEnd,
    );
  }

  DashboardData _getAllTimeData() {
    final y = _getYearData();
    return DashboardData(
      period: DashboardPeriod.all,
      lastUpdated: y.lastUpdated,
      kpis: DashboardKpis(
        netRevenue: y.kpis.netRevenue * 1.45,
        revenueGrowth: 24.5,
        totalProfit: y.kpis.totalProfit * 1.45,
        profitGrowth: 20.1,
        grossSales: y.kpis.grossSales * 1.45,
        offlineSalesAmount: y.kpis.offlineSalesAmount * 1.45,
        offlineOrdersCount: (y.kpis.offlineOrdersCount * 1.45).round(),
        onlineSalesAmount: y.kpis.onlineSalesAmount * 1.45,
        onlineOrdersCount: (y.kpis.onlineOrdersCount * 1.45).round(),
        averageOrderValue: y.kpis.averageOrderValue,
        totalOrders: (y.kpis.totalOrders * 1.45).round(),
        ordersGrowth: 24.0,
      ),
      inventory: y.inventory,
      financial: y.financial,
      trendPoints: y.trendPoints,
      paymentBreakdown: y.paymentBreakdown,
      categorySales: y.categorySales,
      topProducts: y.topProducts,
      topCustomers: y.topCustomers,
      topSuppliers: y.topSuppliers,
      lowStockItems: y.lowStockItems,
      recentSales: y.recentSales,
      recentPurchases: y.recentPurchases,
    );
  }

  DashboardData _getCustomData(DateTime? start, DateTime? end) {
    final m = _getMonthData();
    return DashboardData(
      period: DashboardPeriod.custom,
      lastUpdated: m.lastUpdated,
      kpis: m.kpis,
      inventory: m.inventory,
      financial: m.financial,
      trendPoints: m.trendPoints,
      paymentBreakdown: m.paymentBreakdown,
      categorySales: m.categorySales,
      topProducts: m.topProducts,
      topCustomers: m.topCustomers,
      topSuppliers: m.topSuppliers,
      lowStockItems: m.lowStockItems,
      recentSales: m.recentSales,
      recentPurchases: m.recentPurchases,
      customStartDate: start,
      customEndDate: end,
    );
  }

  @override
  Future<void> syncDashboard({required String shopId}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  DashboardData _getTodayData() {
    return DashboardData(
      period: DashboardPeriod.today,
      lastUpdated: DateTime.now(),
      kpis: const DashboardKpis(
        netRevenue: 48450.00,
        revenueGrowth: 14.8,
        totalProfit: 12620.00,
        profitGrowth: 9.2,
        grossSales: 51200.00,
        offlineSalesAmount: 36800.00,
        offlineOrdersCount: 29,
        onlineSalesAmount: 11650.00,
        onlineOrdersCount: 9,
        averageOrderValue: 1275.00,
        totalOrders: 38,
        ordersGrowth: 18.5,
      ),
      inventory: const InventoryOverview(
        totalProducts: 1420,
        activeSkus: 1385,
        totalStockUnits: 28450,
        lowStockCount: 14,
        outOfStockCount: 3,
      ),
      financial: const FinancialOverview(
        customerReceivables: 42800.00,
        supplierPayables: 118400.00,
        netOutstanding: 75600.00,
        totalCollected: 48450.00,
        collectionPercentage: 88.5,
      ),
      trendPoints: const [
        TrendPoint(label: '9 AM', revenue: 3200, profit: 850),
        TrendPoint(label: '11 AM', revenue: 7800, profit: 2100),
        TrendPoint(label: '1 PM', revenue: 14500, profit: 3900),
        TrendPoint(label: '3 PM', revenue: 21400, profit: 5600),
        TrendPoint(label: '5 PM', revenue: 32100, profit: 8400),
        TrendPoint(label: '7 PM', revenue: 41800, profit: 10900),
        TrendPoint(label: '9 PM', revenue: 48450, profit: 12620),
      ],
      paymentBreakdown: const [
        PaymentMethodItem(method: 'UPI', amount: 26160.00, count: 21, percentage: 54.0),
        PaymentMethodItem(method: 'Cash', amount: 13560.00, count: 11, percentage: 28.0),
        PaymentMethodItem(method: 'Card', amount: 6300.00, count: 4, percentage: 13.0),
        PaymentMethodItem(method: 'On Credit', amount: 2430.00, count: 2, percentage: 5.0),
      ],
      categorySales: const [
        CategorySalesItem(categoryName: 'Grocery & Staples', amount: 19800.00, percentage: 40.9, itemsSold: 64),
        CategorySalesItem(categoryName: 'Dairy & Beverages', amount: 12400.00, percentage: 25.6, itemsSold: 48),
        CategorySalesItem(categoryName: 'Personal Care', amount: 7650.00, percentage: 15.8, itemsSold: 22),
        CategorySalesItem(categoryName: 'Household Essentials', amount: 5400.00, percentage: 11.1, itemsSold: 18),
        CategorySalesItem(categoryName: 'Snacks & Sweets', amount: 3200.00, percentage: 6.6, itemsSold: 26),
      ],
      topProducts: const [
        TopProductItem(
          id: 'prod_001',
          name: 'Fortune Sunlite Refined Sunflower Oil 1L',
          category: 'Grocery & Staples',
          sku: 'SKU-OIL-101',
          unitsSold: 24,
          revenue: 3360.00,
          profitMargin: 16.5,
        ),
        TopProductItem(
          id: 'prod_002',
          name: 'Aashirvaad Shudh Chakki Atta 5kg',
          category: 'Grocery & Staples',
          sku: 'SKU-ATT-205',
          unitsSold: 18,
          revenue: 4410.00,
          profitMargin: 14.0,
        ),
        TopProductItem(
          id: 'prod_003',
          name: 'Amul Butter Pasteurised 500g',
          category: 'Dairy & Beverages',
          sku: 'SKU-BUT-302',
          unitsSold: 22,
          revenue: 6050.00,
          profitMargin: 12.5,
        ),
        TopProductItem(
          id: 'prod_004',
          name: 'Surf Excel Easy Wash Detergent Powder 1kg',
          category: 'Household Essentials',
          sku: 'SKU-DET-401',
          unitsSold: 15,
          revenue: 2175.00,
          profitMargin: 21.0,
        ),
        TopProductItem(
          id: 'prod_005',
          name: 'Tata Tea Gold Leaf 500g',
          category: 'Dairy & Beverages',
          sku: 'SKU-TEA-505',
          unitsSold: 12,
          revenue: 3300.00,
          profitMargin: 19.0,
        ),
      ],
      topCustomers: const [
        TopCustomerItem(
          id: 'cust_001',
          name: 'Sneha Patel',
          phone: '+91 98765 43210',
          ordersCount: 3,
          totalSpent: 4250.00,
          outstanding: 0.0,
        ),
        TopCustomerItem(
          id: 'cust_002',
          name: 'Rahul Sharma',
          phone: '+91 98220 11234',
          ordersCount: 2,
          totalSpent: 3680.00,
          outstanding: 1200.00,
        ),
        TopCustomerItem(
          id: 'cust_003',
          name: 'Priya Sundaram',
          phone: '+91 99401 55678',
          ordersCount: 2,
          totalSpent: 2950.00,
          outstanding: 0.0,
        ),
        TopCustomerItem(
          id: 'cust_004',
          name: 'Vikram Malhotra',
          phone: '+91 97112 88990',
          ordersCount: 1,
          totalSpent: 2480.00,
          outstanding: 850.00,
        ),
      ],
      topSuppliers: const [
        TopSupplierItem(
          id: 'supp_001',
          name: 'ITC Distribution Hub',
          contactPerson: 'Manoj Tiwari',
          purchasesCount: 4,
          totalVolume: 64200.00,
          pendingDues: 22000.00,
        ),
        TopSupplierItem(
          id: 'supp_002',
          name: 'Amul Dairy Federation',
          contactPerson: 'Suresh Patel',
          purchasesCount: 6,
          totalVolume: 48500.00,
          pendingDues: 14500.00,
        ),
        TopSupplierItem(
          id: 'supp_003',
          name: 'Hindustan Unilever Depot',
          contactPerson: 'Rajiv Chawla',
          purchasesCount: 3,
          totalVolume: 38900.00,
          pendingDues: 18000.00,
        ),
      ],
      lowStockItems: const [
        LowStockItem(
          id: 'low_001',
          name: 'India Gate Basmati Rice Feast Rozzana 5kg',
          category: 'Grocery & Staples',
          currentStock: 3,
          reorderLevel: 15,
          unit: 'bags',
          supplierName: 'KRBL Foods Ltd',
        ),
        LowStockItem(
          id: 'low_002',
          name: 'Dettol Antiseptic Liquid 550ml',
          category: 'Personal Care',
          currentStock: 4,
          reorderLevel: 20,
          unit: 'bottles',
          supplierName: 'Reckitt Distribution',
        ),
        LowStockItem(
          id: 'low_003',
          name: 'Tata Salt Vacuum Evaporated 1kg',
          category: 'Grocery & Staples',
          currentStock: 6,
          reorderLevel: 30,
          unit: 'packets',
          supplierName: 'Tata Consumer Logistics',
        ),
        LowStockItem(
          id: 'low_004',
          name: 'Cadbury Dairy Milk Silk 150g',
          category: 'Snacks & Sweets',
          currentStock: 2,
          reorderLevel: 12,
          unit: 'bars',
          supplierName: 'Mondelez India Hub',
        ),
      ],
      recentSales: const [
        RecentSaleItem(
          invoiceNo: 'INV-2026-0842',
          customerName: 'Sneha Patel',
          itemsCount: 4,
          amount: 2450.00,
          paymentMethod: 'UPI',
          timeAgo: '12 min ago',
          status: 'Completed',
        ),
        RecentSaleItem(
          invoiceNo: 'INV-2026-0841',
          customerName: 'Rajesh Gupta',
          itemsCount: 2,
          amount: 890.00,
          paymentMethod: 'Cash',
          timeAgo: '35 min ago',
          status: 'Completed',
        ),
        RecentSaleItem(
          invoiceNo: 'INV-2026-0840',
          customerName: 'Rahul Sharma',
          itemsCount: 7,
          amount: 3680.00,
          paymentMethod: 'Card',
          timeAgo: '1 hr ago',
          status: 'Completed',
        ),
        RecentSaleItem(
          invoiceNo: 'INV-2026-0839',
          customerName: 'Ananya Verma',
          itemsCount: 3,
          amount: 1420.00,
          paymentMethod: 'On Credit',
          timeAgo: '2 hrs ago',
          status: 'Pending Due',
        ),
      ],
      recentPurchases: const [
        RecentPurchaseItem(
          poNumber: 'PO-2026-0194',
          supplierName: 'ITC Distribution Hub',
          itemsCount: 45,
          amount: 32400.00,
          date: 'Today, 11:30 AM',
          status: 'Received',
        ),
        RecentPurchaseItem(
          poNumber: 'PO-2026-0193',
          supplierName: 'Amul Dairy Federation',
          itemsCount: 60,
          amount: 18200.00,
          date: 'Today, 08:15 AM',
          status: 'Received',
        ),
        RecentPurchaseItem(
          poNumber: 'PO-2026-0192',
          supplierName: 'Tata Consumer Logistics',
          itemsCount: 25,
          amount: 14850.00,
          date: 'Yesterday',
          status: 'In Transit',
        ),
      ],
    );
  }

  DashboardData _getWeekData() {
    return DashboardData(
      period: DashboardPeriod.week,
      lastUpdated: DateTime.now(),
      kpis: const DashboardKpis(
        netRevenue: 342800.00,
        revenueGrowth: 12.4,
        totalProfit: 89150.00,
        profitGrowth: 10.1,
        grossSales: 362400.00,
        offlineSalesAmount: 260500.00,
        offlineOrdersCount: 206,
        onlineSalesAmount: 82300.00,
        onlineOrdersCount: 68,
        averageOrderValue: 1251.00,
        totalOrders: 274,
        ordersGrowth: 14.2,
      ),
      inventory: const InventoryOverview(
        totalProducts: 1420,
        activeSkus: 1385,
        totalStockUnits: 28450,
        lowStockCount: 14,
        outOfStockCount: 3,
      ),
      financial: const FinancialOverview(
        customerReceivables: 42800.00,
        supplierPayables: 118400.00,
        netOutstanding: 75600.00,
        totalCollected: 312000.00,
        collectionPercentage: 91.0,
      ),
      trendPoints: const [
        TrendPoint(label: 'Mon', revenue: 42000, profit: 10800),
        TrendPoint(label: 'Tue', revenue: 46500, profit: 12100),
        TrendPoint(label: 'Wed', revenue: 44200, profit: 11500),
        TrendPoint(label: 'Thu', revenue: 48900, profit: 12700),
        TrendPoint(label: 'Fri', revenue: 53400, profit: 13900),
        TrendPoint(label: 'Sat', revenue: 59400, profit: 15450),
        TrendPoint(label: 'Sun', revenue: 48450, profit: 12620),
      ],
      paymentBreakdown: const [
        PaymentMethodItem(method: 'UPI', amount: 185112.00, count: 148, percentage: 54.0),
        PaymentMethodItem(method: 'Cash', amount: 95984.00, count: 77, percentage: 28.0),
        PaymentMethodItem(method: 'Card', amount: 44564.00, count: 36, percentage: 13.0),
        PaymentMethodItem(method: 'On Credit', amount: 17140.00, count: 13, percentage: 5.0),
      ],
      categorySales: const [
        CategorySalesItem(categoryName: 'Grocery & Staples', amount: 140200.00, percentage: 40.9, itemsSold: 450),
        CategorySalesItem(categoryName: 'Dairy & Beverages', amount: 87750.00, percentage: 25.6, itemsSold: 340),
        CategorySalesItem(categoryName: 'Personal Care', amount: 54160.00, percentage: 15.8, itemsSold: 160),
        CategorySalesItem(categoryName: 'Household Essentials', amount: 38050.00, percentage: 11.1, itemsSold: 125),
        CategorySalesItem(categoryName: 'Snacks & Sweets', amount: 22640.00, percentage: 6.6, itemsSold: 180),
      ],
      topProducts: _getTodayData().topProducts,
      topCustomers: _getTodayData().topCustomers,
      topSuppliers: _getTodayData().topSuppliers,
      lowStockItems: _getTodayData().lowStockItems,
      recentSales: _getTodayData().recentSales,
      recentPurchases: _getTodayData().recentPurchases,
    );
  }

  DashboardData _getMonthData() {
    return DashboardData(
      period: DashboardPeriod.month,
      lastUpdated: DateTime.now(),
      kpis: const DashboardKpis(
        netRevenue: 1485600.00,
        revenueGrowth: 15.6,
        totalProfit: 386250.00,
        profitGrowth: 13.4,
        grossSales: 1572000.00,
        offlineSalesAmount: 1129000.00,
        offlineOrdersCount: 896,
        onlineSalesAmount: 356600.00,
        onlineOrdersCount: 284,
        averageOrderValue: 1258.00,
        totalOrders: 1180,
        ordersGrowth: 16.8,
      ),
      inventory: const InventoryOverview(
        totalProducts: 1420,
        activeSkus: 1385,
        totalStockUnits: 28450,
        lowStockCount: 14,
        outOfStockCount: 3,
      ),
      financial: const FinancialOverview(
        customerReceivables: 42800.00,
        supplierPayables: 118400.00,
        netOutstanding: 75600.00,
        totalCollected: 1380000.00,
        collectionPercentage: 92.8,
      ),
      trendPoints: const [
        TrendPoint(label: 'Week 1', revenue: 340000, profit: 88400),
        TrendPoint(label: 'Week 2', revenue: 365000, profit: 94900),
        TrendPoint(label: 'Week 3', revenue: 388000, profit: 100800),
        TrendPoint(label: 'Week 4', revenue: 392600, profit: 102150),
      ],
      paymentBreakdown: const [
        PaymentMethodItem(method: 'UPI', amount: 802224.00, count: 638, percentage: 54.0),
        PaymentMethodItem(method: 'Cash', amount: 415968.00, count: 330, percentage: 28.0),
        PaymentMethodItem(method: 'Card', amount: 193128.00, count: 153, percentage: 13.0),
        PaymentMethodItem(method: 'On Credit', amount: 74280.00, count: 59, percentage: 5.0),
      ],
      categorySales: const [
        CategorySalesItem(categoryName: 'Grocery & Staples', amount: 607610.00, percentage: 40.9, itemsSold: 1950),
        CategorySalesItem(categoryName: 'Dairy & Beverages', amount: 380313.00, percentage: 25.6, itemsSold: 1480),
        CategorySalesItem(categoryName: 'Personal Care', amount: 234725.00, percentage: 15.8, itemsSold: 690),
        CategorySalesItem(categoryName: 'Household Essentials', amount: 164901.00, percentage: 11.1, itemsSold: 540),
        CategorySalesItem(categoryName: 'Snacks & Sweets', amount: 98051.00, percentage: 6.6, itemsSold: 780),
      ],
      topProducts: _getTodayData().topProducts,
      topCustomers: _getTodayData().topCustomers,
      topSuppliers: _getTodayData().topSuppliers,
      lowStockItems: _getTodayData().lowStockItems,
      recentSales: _getTodayData().recentSales,
      recentPurchases: _getTodayData().recentPurchases,
    );
  }

  DashboardData _getYearData() {
    return DashboardData(
      period: DashboardPeriod.year,
      lastUpdated: DateTime.now(),
      kpis: const DashboardKpis(
        netRevenue: 18240000.00,
        revenueGrowth: 21.4,
        totalProfit: 4742400.00,
        profitGrowth: 18.2,
        grossSales: 19300000.00,
        offlineSalesAmount: 13860000.00,
        offlineOrdersCount: 10920,
        onlineSalesAmount: 4380000.00,
        onlineOrdersCount: 3280,
        averageOrderValue: 1284.00,
        totalOrders: 14200,
        ordersGrowth: 22.0,
      ),
      inventory: const InventoryOverview(
        totalProducts: 1420,
        activeSkus: 1385,
        totalStockUnits: 28450,
        lowStockCount: 14,
        outOfStockCount: 3,
      ),
      financial: const FinancialOverview(
        customerReceivables: 42800.00,
        supplierPayables: 118400.00,
        netOutstanding: 75600.00,
        totalCollected: 17150000.00,
        collectionPercentage: 94.0,
      ),
      trendPoints: const [
        TrendPoint(label: 'Apr', revenue: 1350000, profit: 351000),
        TrendPoint(label: 'May', revenue: 1420000, profit: 369200),
        TrendPoint(label: 'Jun', revenue: 1480000, profit: 384800),
        TrendPoint(label: 'Jul', revenue: 1510000, profit: 392600),
        TrendPoint(label: 'Aug', revenue: 1560000, profit: 405600),
        TrendPoint(label: 'Sep', revenue: 1610000, profit: 418600),
        TrendPoint(label: 'Oct', revenue: 1780000, profit: 462800),
        TrendPoint(label: 'Nov', revenue: 1850000, profit: 481000),
        TrendPoint(label: 'Dec', revenue: 1920000, profit: 499200),
        TrendPoint(label: 'Jan', revenue: 1540000, profit: 400400),
        TrendPoint(label: 'Feb', revenue: 1580000, profit: 410800),
        TrendPoint(label: 'Mar', revenue: 1640000, profit: 426400),
      ],
      paymentBreakdown: const [
        PaymentMethodItem(method: 'UPI', amount: 9849600.00, count: 7668, percentage: 54.0),
        PaymentMethodItem(method: 'Cash', amount: 5107200.00, count: 3976, percentage: 28.0),
        PaymentMethodItem(method: 'Card', amount: 2371200.00, count: 1846, percentage: 13.0),
        PaymentMethodItem(method: 'On Credit', amount: 912000.00, count: 710, percentage: 5.0),
      ],
      categorySales: const [
        CategorySalesItem(categoryName: 'Grocery & Staples', amount: 7460160.00, percentage: 40.9, itemsSold: 23800),
        CategorySalesItem(categoryName: 'Dairy & Beverages', amount: 4669440.00, percentage: 25.6, itemsSold: 18200),
        CategorySalesItem(categoryName: 'Personal Care', amount: 2881920.00, percentage: 15.8, itemsSold: 8400),
        CategorySalesItem(categoryName: 'Household Essentials', amount: 2024640.00, percentage: 11.1, itemsSold: 6700),
        CategorySalesItem(categoryName: 'Snacks & Sweets', amount: 1203840.00, percentage: 6.6, itemsSold: 9800),
      ],
      topProducts: _getTodayData().topProducts,
      topCustomers: _getTodayData().topCustomers,
      topSuppliers: _getTodayData().topSuppliers,
      lowStockItems: _getTodayData().lowStockItems,
      recentSales: _getTodayData().recentSales,
      recentPurchases: _getTodayData().recentPurchases,
    );
  }
}
