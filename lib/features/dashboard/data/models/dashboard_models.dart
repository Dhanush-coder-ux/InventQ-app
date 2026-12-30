import 'package:flutter/foundation.dart';

enum DashboardPeriod {
  today('Today', 'Real-time updates'),
  week('This Week', 'Mon - Sun'),
  month('This Month', '1st - End of Month'),
  year('This Year', 'Jan - Dec'),
  all('All Time', 'Complete History'),
  custom('Custom', 'Custom Range');

  final String label;
  final String subtitle;
  const DashboardPeriod(this.label, this.subtitle);
}

@immutable
class DashboardSupplierOption {
  final String id;
  final String name;

  const DashboardSupplierOption({
    required this.id,
    required this.name,
  });
}

@immutable
class DashboardKpis {
  final double netRevenue;
  final double revenueGrowth;
  final double totalProfit;
  final double profitGrowth;
  final double grossSales;
  final double offlineSalesAmount;
  final int offlineOrdersCount;
  final double onlineSalesAmount;
  final int onlineOrdersCount;
  final double averageOrderValue;
  final int totalOrders;
  final double ordersGrowth;
  final bool isGstRegistered;
  final double totalReturnsRefunds;
  final double salesTaxableRevenue;
  final double outputGstAmount;
  final double inputTaxCredit;
  final double netGstPayable;
  final double itcSurplus;
  final double transportCharges;
  final double totalCostOfGoods;
  final double grossProfit;
  final double totalPurchaseAmount;
  final double purchaseGrossSpend;
  final double purchaseTaxableSpend;
  final int totalPurchaseCount;
  final int totalPurchaseStocks;
  final double totalPurchaseReturns;
  final int totalPurchaseReturnsCount;
  final double canceledPurchaseAmount;
  final int canceledPurchaseCount;
  final double purchaseInputGst;
  final double purchasePaidAmount;
  final double supplierPayables;
  final double customerReceivables;
  final double receivedAmount;
  final double salesReturnedProfit;
  final int partiallyReturnedOrdersCount;
  final int fullyReturnedOrdersCount;
  final int exchangedOrdersCount;
  final int returnedOrdersCount;

  const DashboardKpis({
    required this.netRevenue,
    required this.revenueGrowth,
    required this.totalProfit,
    required this.profitGrowth,
    required this.grossSales,
    required this.offlineSalesAmount,
    required this.offlineOrdersCount,
    required this.onlineSalesAmount,
    required this.onlineOrdersCount,
    required this.averageOrderValue,
    required this.totalOrders,
    required this.ordersGrowth,
    this.isGstRegistered = true,
    this.totalReturnsRefunds = 0.0,
    this.salesTaxableRevenue = 0.0,
    this.outputGstAmount = 0.0,
    this.inputTaxCredit = 0.0,
    this.netGstPayable = 0.0,
    this.itcSurplus = 0.0,
    this.transportCharges = 0.0,
    this.totalCostOfGoods = 0.0,
    this.grossProfit = 0.0,
    this.totalPurchaseAmount = 0.0,
    this.purchaseGrossSpend = 0.0,
    this.purchaseTaxableSpend = 0.0,
    this.totalPurchaseCount = 0,
    this.totalPurchaseStocks = 0,
    this.totalPurchaseReturns = 0.0,
    this.totalPurchaseReturnsCount = 0,
    this.canceledPurchaseAmount = 0.0,
    this.canceledPurchaseCount = 0,
    this.purchaseInputGst = 0.0,
    this.purchasePaidAmount = 0.0,
    this.supplierPayables = 0.0,
    this.customerReceivables = 0.0,
    this.receivedAmount = 0.0,
    this.salesReturnedProfit = 0.0,
    this.partiallyReturnedOrdersCount = 0,
    this.fullyReturnedOrdersCount = 0,
    this.exchangedOrdersCount = 0,
    this.returnedOrdersCount = 0,
  });

  /// Net purchase spend matching React `AnalyticDashboard.tsx` (`displayedPurchase`).
  /// `totalPurchaseAmount` is already GST-excluded when `isGstRegistered` is true.
  double get displayedPurchase => totalPurchaseAmount;

  /// Net revenue matching React `AnalyticDashboard.tsx` (`displayedRevenue`).
  double get displayedRevenue {
    if (!isGstRegistered) return netRevenue;
    if (salesTaxableRevenue > 0) return salesTaxableRevenue;
    final net = netRevenue - outputGstAmount;
    return net > 0 ? net : 0.0;
  }

  /// Profit margin percentage matching React `AnalyticDashboard.tsx`.
  double get profitMarginPct {
    final rev = displayedRevenue;
    if (rev <= 0) return 0.0;
    return (totalProfit / rev) * 100.0;
  }
}

@immutable
class InventoryOverview {
  final int totalProducts;
  final int activeSkus;
  final int totalStockUnits;
  final int lowStockCount;
  final int outOfStockCount;

  const InventoryOverview({
    required this.totalProducts,
    required this.activeSkus,
    required this.totalStockUnits,
    required this.lowStockCount,
    required this.outOfStockCount,
  });
}

@immutable
class FinancialOverview {
  final double customerReceivables;
  final double supplierPayables;
  final double netOutstanding;
  final double totalCollected;
  final double collectionPercentage;

  const FinancialOverview({
    required this.customerReceivables,
    required this.supplierPayables,
    required this.netOutstanding,
    required this.totalCollected,
    required this.collectionPercentage,
  });
}

@immutable
class TrendPoint {
  final String label;
  final double revenue;
  final double profit;

  const TrendPoint({
    required this.label,
    required this.revenue,
    required this.profit,
  });
}

@immutable
class PaymentMethodItem {
  final String method;
  final double amount;
  final int count;
  final double percentage;

  const PaymentMethodItem({
    required this.method,
    required this.amount,
    required this.count,
    required this.percentage,
  });
}

@immutable
class CategorySalesItem {
  final String categoryName;
  final double amount;
  final double percentage;
  final int itemsSold;

  const CategorySalesItem({
    required this.categoryName,
    required this.amount,
    required this.percentage,
    required this.itemsSold,
  });
}

@immutable
class TopProductItem {
  final String id;
  final String name;
  final String category;
  final String sku;
  final int unitsSold;
  final String unit;
  final double revenue;
  final double profit;
  final double profitMargin;

  const TopProductItem({
    required this.id,
    required this.name,
    required this.category,
    required this.sku,
    required this.unitsSold,
    this.unit = '',
    required this.revenue,
    this.profit = 0.0,
    required this.profitMargin,
  });
}

@immutable
class TopCustomerItem {
  final String id;
  final String name;
  final String phone;
  final int ordersCount;
  final double totalSpent;
  final double outstanding;

  const TopCustomerItem({
    required this.id,
    required this.name,
    required this.phone,
    required this.ordersCount,
    required this.totalSpent,
    required this.outstanding,
  });
}

@immutable
class TopSupplierItem {
  final String id;
  final String name;
  final String contactPerson;
  final int purchasesCount;
  final double totalVolume;
  final double pendingDues;

  const TopSupplierItem({
    required this.id,
    required this.name,
    required this.contactPerson,
    required this.purchasesCount,
    required this.totalVolume,
    required this.pendingDues,
  });
}

@immutable
class LowStockItem {
  final String id;
  final String name;
  final String category;
  final int currentStock;
  final int reorderLevel;
  final String unit;
  final String supplierName;

  const LowStockItem({
    required this.id,
    required this.name,
    required this.category,
    required this.currentStock,
    required this.reorderLevel,
    required this.unit,
    required this.supplierName,
  });
}

@immutable
class RecentSaleItem {
  final String invoiceNo;
  final String customerName;
  final int itemsCount;
  final double amount;
  final String paymentMethod;
  final String timeAgo;
  final String status;

  const RecentSaleItem({
    required this.invoiceNo,
    required this.customerName,
    required this.itemsCount,
    required this.amount,
    required this.paymentMethod,
    required this.timeAgo,
    required this.status,
  });
}

@immutable
class RecentPurchaseItem {
  final String poNumber;
  final String supplierName;
  final int itemsCount;
  final double amount;
  final String date;
  final String status;

  const RecentPurchaseItem({
    required this.poNumber,
    required this.supplierName,
    required this.itemsCount,
    required this.amount,
    required this.date,
    required this.status,
  });
}

@immutable
class DashboardData {
  final DashboardPeriod period;
  final DateTime lastUpdated;
  final DashboardKpis kpis;
  final InventoryOverview inventory;
  final FinancialOverview financial;
  final List<TrendPoint> trendPoints;
  final List<PaymentMethodItem> paymentBreakdown;
  final List<CategorySalesItem> categorySales;
  final List<TopProductItem> topProducts;
  final List<TopCustomerItem> topCustomers;
  final List<TopSupplierItem> topSuppliers;
  final List<LowStockItem> lowStockItems;
  final List<RecentSaleItem> recentSales;
  final List<RecentPurchaseItem> recentPurchases;
  final List<DashboardSupplierOption> supplierOptions;
  final String? selectedSupplierId;
  final DateTime? customStartDate;
  final DateTime? customEndDate;

  const DashboardData({
    required this.period,
    required this.lastUpdated,
    required this.kpis,
    required this.inventory,
    required this.financial,
    required this.trendPoints,
    required this.paymentBreakdown,
    required this.categorySales,
    required this.topProducts,
    required this.topCustomers,
    required this.topSuppliers,
    required this.lowStockItems,
    required this.recentSales,
    required this.recentPurchases,
    this.supplierOptions = const [],
    this.selectedSupplierId,
    this.customStartDate,
    this.customEndDate,
  });
}
