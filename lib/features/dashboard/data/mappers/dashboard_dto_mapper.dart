import 'package:intl/intl.dart';
import '../../../../core/network/api_response_parser.dart';
import '../models/dashboard_models.dart';

/// Translates `Hyperlocal-Analytics-Service` (`/analytics-dashboard/`) responses
/// plus optional order/purchase/product/supplier enrichment lists into
/// Flutter [DashboardData].
class DashboardDtoMapper {
  DashboardDtoMapper._();

  static double _toDouble(dynamic value, [double fallback = 0.0]) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    if (value is String) {
      final cleaned = value.replaceAll(RegExp(r'[^0-9.-]'), '');
      return double.tryParse(cleaned) ?? fallback;
    }
    return fallback;
  }

  static int _toInt(dynamic value, [int fallback = 0]) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      return int.tryParse(value.trim()) ??
          double.tryParse(value.trim())?.toInt() ??
          fallback;
    }
    return fallback;
  }

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const <String, dynamic>{};
  }

  static List<Map<String, dynamic>> _asList(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const <Map<String, dynamic>>[];
  }

  static String formatYmd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Mirrors `getRangeDate` in `AnalyticDashboard.tsx` for [DashboardPeriod].
  static ({DateTime start, DateTime end}) periodDateRange(
    DashboardPeriod period, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    switch (period) {
      case DashboardPeriod.today:
        return (
          start: DateTime(ref.year, ref.month, ref.day, 0, 0, 0),
          end: DateTime(ref.year, ref.month, ref.day, 23, 59, 59),
        );
      case DashboardPeriod.week:
        final weekStart = ref.subtract(Duration(days: ref.weekday - 1));
        final start = DateTime(weekStart.year, weekStart.month, weekStart.day, 0, 0, 0);
        final weekEnd = start.add(const Duration(days: 6));
        return (
          start: start,
          end: DateTime(weekEnd.year, weekEnd.month, weekEnd.day, 23, 59, 59),
        );
      case DashboardPeriod.month:
        return (
          start: DateTime(ref.year, ref.month, 1, 0, 0, 0),
          end: DateTime(ref.year, ref.month + 1, 0, 23, 59, 59),
        );
      case DashboardPeriod.year:
        return (
          start: DateTime(ref.year, 1, 1, 0, 0, 0),
          end: DateTime(ref.year, 12, 31, 23, 59, 59),
        );
    }
  }

  /// Normalizes payment labels identically to React `normalizePaymentMethod`.
  static String normalizePaymentMethod(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Cash';
    final u = raw.trim().toUpperCase();
    if (u == 'CASH') return 'Cash';
    if (u == 'CARD' ||
        u.contains('DEBIT') ||
        u.contains('CREDIT_CARD') ||
        u.contains('POS')) {
      return 'Card';
    }
    if (u == 'UPI' ||
        u == 'GPAY' ||
        u == 'G-PAY' ||
        u == 'PHONEPE' ||
        u == 'PAYTM' ||
        u == 'QR') {
      return 'UPI';
    }
    if (u.contains('BANK') ||
        u == 'NEFT' ||
        u == 'RTGS' ||
        u == 'IMPS' ||
        u.contains('NETBANKING') ||
        u.contains('NET_BANKING')) {
      return 'Bank Transfer';
    }
    if (u == 'CREDIT' ||
        u == 'ON_CREDIT' ||
        u == 'ON CREDIT' ||
        u.contains('CREDIT')) {
      return 'On Credit';
    }
    return 'Cash';
  }

  static String _formatTimeAgo(DateTime? dt, DateTime now) {
    if (dt == null) return 'Recently';
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('dd MMM').format(dt);
  }

  static String _formatTrendLabel(String rawDate) {
    final parsed = DateTime.tryParse(rawDate);
    if (parsed == null) return rawDate;
    return DateFormat('dd MMM').format(parsed);
  }

  static DashboardData fromUnifiedPayload(
    dynamic rawUnified, {
    required DashboardPeriod period,
    List<Map<String, dynamic>> orders = const [],
    List<Map<String, dynamic>> purchases = const [],
    List<Map<String, dynamic>> products = const [],
    List<Map<String, dynamic>> suppliers = const [],
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final range = periodDateRange(period, now: clock);
    final root = ApiResponseParser.extractMap(rawUnified) ?? _asMap(rawUnified);

    final overview = _asMap(root['overview']);
    final dashboard = _asMap(root['dashboard']);
    final trends = _asMap(root['trends']);
    final inventorySection = _asMap(root['inventory']);
    final top = _asMap(root['top']);

    final dashSales = _asMap(dashboard['sales']);
    final dashPurchase = _asMap(dashboard['purchase']);
    final dashCustomer = _asMap(dashboard['customer']);
    final dashSupplier = _asMap(dashboard['supplier']);
    final dashInventory = _asMap(dashboard['inventory']);

    final salesOverall = _asMap(
      overview['sales'] ?? dashSales['overall'] ?? dashSales,
    );
    final purchaseOverall = _asMap(
      overview['purchase'] ?? dashPurchase['overall'] ?? dashPurchase,
    );
    final customerOverall = _asMap(
      overview['customer'] ?? dashCustomer['overall'] ?? dashCustomer,
    );
    final supplierOverall = _asMap(
      overview['supplier'] ?? dashSupplier['overall'] ?? dashSupplier,
    );
    final inventoryOverall = _asMap(
      overview['inventory'] ??
          inventorySection['overall'] ??
          dashInventory['overall'],
    );

    // Lookup maps for products and suppliers
    final productById = <String, Map<String, dynamic>>{};
    for (final p in products) {
      final id = (p['id'] ?? p['product_id'] ?? '').toString();
      if (id.isNotEmpty) productById[id] = p;
    }

    final supplierNameById = <String, String>{};
    for (final s in suppliers) {
      final id = (s['id'] ?? s['supplier_id'] ?? '').toString();
      final datas = _asMap(s['datas']);
      final name = (s['name'] ??
              s['supplier_name'] ??
              s['business_name'] ??
              datas['supplier_name'] ??
              datas['name'] ??
              '')
          .toString()
          .trim();
      if (id.isNotEmpty && name.isNotEmpty) {
        supplierNameById[id] = name;
      }
    }

    // Filter non-cancelled orders in range (mirrors AnalyticDashboard.tsx)
    final filteredOrders = orders.where((o) {
      final status = (o['status'] ?? '').toString().trim().toUpperCase();
      if (status == 'CANCELLED' || status == 'CANCELED') return false;
      final dt = DateTime.tryParse((o['created_at'] ?? o['date'] ?? '').toString());
      if (dt == null) return true;
      return !dt.isBefore(range.start) && !dt.isAfter(range.end);
    }).toList();

    // Aggregate payment breakdown, category totals, product totals, offline/online
    var orderGross = 0.0;
    var orderRefunds = 0.0;
    var orderCollected = 0.0;
    var offlineRev = 0.0;
    var offlineCnt = 0;
    var onlineRev = 0.0;
    var onlineCnt = 0;

    final paymentTotals = <String, ({double amount, int count})>{};
    final prodAgg = <String, ({String name, String category, String sku, int qty, double rev, double cost})>{};
    final catAgg = <String, ({double amount, int itemsSold})>{};

    for (final o in filteredOrders) {
      final calcInfo = _asMap(o['calculation_infos']);
      final itemInfos = _asMap(o['item_infos']);
      final total = _toDouble(
        calcInfo['grand_total'] ??
            calcInfo['total'] ??
            o['total_amount'] ??
            itemInfos['total_order_amount'] ??
            o['total_sellprice'] ??
            o['total'],
      );
      orderGross += total;

      var orderRefund = 0.0;
      for (final ret in _asList(o['returns'])) {
        orderRefund += _toDouble(
          ret['total_refund_amount'] ?? ret['refund_amount'] ?? ret['amount'],
        );
      }
      final directRefund = _toDouble(o['refund_amount'] ?? o['total_refund']);
      if (directRefund > orderRefund) orderRefund = directRefund;
      final status = (o['status'] ?? '').toString().trim().toUpperCase();
      if ((status == 'RETURNED' || status == 'REFUNDED') && orderRefund <= 0) {
        orderRefund = total;
      }
      orderRefunds += orderRefund;
      final netOrderAmt = (total - orderRefund) < 0 ? 0.0 : (total - orderRefund);

      final origin = (o['origin'] ?? o['order_type'] ?? 'OFFLINE')
          .toString()
          .trim()
          .toUpperCase();
      final isOnline = origin == 'ONLINE' || o['is_online'] == true;
      if (isOnline) {
        onlineCnt++;
        onlineRev += netOrderAmt;
      } else {
        offlineCnt++;
        offlineRev += netOrderAmt;
      }

      // Payment methods & collected amount
      final pInfosRaw = o['payment_infos'] ?? o['payments'];
      var orderReceived = 0.0;
      var hasCredit = false;
      final isFullyReturned = status == 'RETURNED' ||
          status == 'REFUNDED' ||
          (total > 0 && orderRefund >= total - 0.01);

      if (pInfosRaw is Map && pInfosRaw.isNotEmpty) {
        for (final entry in pInfosRaw.entries) {
          final vMap = _asMap(entry.value);
          final amt = vMap.isNotEmpty
              ? _toDouble(vMap['amount'])
              : _toDouble(entry.value);
          final method = normalizePaymentMethod(entry.key.toString());
          if (method != 'On Credit') {
            orderReceived += amt;
          } else {
            hasCredit = true;
          }
          if (!isFullyReturned) {
            final eff = orderRefund > 0 ? (amt - orderRefund).clamp(0.0, amt) : amt;
            final prev = paymentTotals[method] ?? (amount: 0.0, count: 0);
            paymentTotals[method] = (amount: prev.amount + eff, count: prev.count + 1);
          }
        }
      } else if (pInfosRaw is List && pInfosRaw.isNotEmpty) {
        for (final p in pInfosRaw) {
          final pMap = _asMap(p);
          final m = p is String
              ? p
              : (pMap['method'] ?? pMap['payment_method'] ?? pMap['mode'] ?? '')
                  .toString();
          final amt = pMap.isNotEmpty ? _toDouble(pMap['amount'], total) : total;
          final method = normalizePaymentMethod(m);
          if (method != 'On Credit') {
            orderReceived += amt;
          } else {
            hasCredit = true;
          }
          if (!isFullyReturned) {
            final eff = orderRefund > 0 ? (amt - orderRefund).clamp(0.0, amt) : amt;
            final prev = paymentTotals[method] ?? (amount: 0.0, count: 0);
            paymentTotals[method] = (amount: prev.amount + eff, count: prev.count + 1);
          }
        }
      } else {
        final rawMethod = (o['payment_method'] ?? o['payment_mode'] ?? 'CASH').toString();
        final method = normalizePaymentMethod(rawMethod);
        if (method != 'On Credit') {
          orderReceived = total;
        } else {
          hasCredit = true;
        }
        if (!isFullyReturned) {
          final prev = paymentTotals[method] ?? (amount: 0.0, count: 0);
          paymentTotals[method] = (
            amount: prev.amount + netOrderAmt,
            count: prev.count + 1,
          );
        }
      }

      if (orderReceived <= 0 && !hasCredit && total > 0) {
        orderReceived = total;
      }
      orderCollected += (orderReceived - orderRefund).clamp(0.0, orderReceived);

      // Item-level product & category aggregation (skip refunded orders)
      if (!isFullyReturned) {
        for (final it in _asList(o['items'])) {
          final pid = (it['product_id'] ?? it['inventory_id'] ?? it['id'] ?? '').toString();
          if (pid.isEmpty) continue;
          final prod = productById[pid] ?? const <String, dynamic>{};
          final prodDatas = _asMap(prod['datas']);
          final name = (prod['name'] ?? prodDatas['name'] ?? it['name'] ?? 'Product').toString();
          final categories = prod['categories'] is List
              ? (prod['categories'] as List)
              : (prodDatas['categories'] is List ? prodDatas['categories'] as List : const []);
          final cat = categories.isNotEmpty
              ? categories.first.toString()
              : (prod['category'] ?? it['category'] ?? 'General').toString();
          final sku = (prod['sku'] ?? prod['ui_id'] ?? it['sku'] ?? '').toString();
          final qty = _toInt(it['quantity'] ?? it['stocks'], 1);
          final retQty = _toInt(it['returned_quantity']);
          final netQty = (qty - retQty).clamp(0, qty);
          if (netQty <= 0) continue;

          final unitSp = _toDouble(
            it['sell_price'],
            qty > 0 ? (_toDouble(it['total_amount']) / qty) : 0.0,
          );
          final rev = unitSp * netQty;
          final unitCost = _toDouble(it['cost_at_sale'] ?? it['buy_price'] ?? prod['buy_price']);
          final cost = unitCost * netQty;

          final prevP = prodAgg[pid];
          prodAgg[pid] = (
            name: name,
            category: cat,
            sku: sku,
            qty: (prevP?.qty ?? 0) + netQty,
            rev: (prevP?.rev ?? 0.0) + rev,
            cost: (prevP?.cost ?? 0.0) + cost,
          );

          final prevC = catAgg[cat] ?? (amount: 0.0, itemsSold: 0);
          catAgg[cat] = (
            amount: prevC.amount + rev,
            itemsSold: prevC.itemsSold + netQty,
          );
        }
      }
    }

    // Fallbacks from Analytics Service overall metrics when order list unavailable
    final backendTotalOrders = _toInt(salesOverall['total_sales']);
    final backendSalesAmount = _toDouble(salesOverall['total_sales_amounts']);
    final backendProfit = _toDouble(salesOverall['total_profit']);
    final backendCost = _toDouble(salesOverall['total_cost']);
    final backendOfflineAmt = _toDouble(salesOverall['total_offline_sales_amount']);
    final backendOfflineCnt = _toInt(salesOverall['total_offline_sales']);
    final backendOnlineAmt = _toDouble(salesOverall['total_online_sales_amount']);
    final backendOnlineCnt = _toInt(salesOverall['total_online_sales']);

    final netRevenue = filteredOrders.isNotEmpty
        ? (orderGross - orderRefunds).clamp(0.0, orderGross)
        : backendSalesAmount;
    final grossSales = filteredOrders.isNotEmpty ? orderGross : backendSalesAmount;
    final totalOrders = filteredOrders.isNotEmpty ? filteredOrders.length : backendTotalOrders;
    final totalProfit = backendProfit != 0.0
        ? backendProfit
        : (netRevenue - backendCost);
    final effectiveOfflineAmt = filteredOrders.isNotEmpty ? offlineRev : backendOfflineAmt;
    final effectiveOfflineCnt = filteredOrders.isNotEmpty ? offlineCnt : backendOfflineCnt;
    final effectiveOnlineAmt = filteredOrders.isNotEmpty ? onlineRev : backendOnlineAmt;
    final effectiveOnlineCnt = filteredOrders.isNotEmpty ? onlineCnt : backendOnlineCnt;
    final aov = totalOrders > 0 ? netRevenue / totalOrders : 0.0;

    final kpis = DashboardKpis(
      netRevenue: netRevenue,
      revenueGrowth: _toDouble(salesOverall['revenue_growth']),
      totalProfit: totalProfit,
      profitGrowth: _toDouble(salesOverall['profit_growth']),
      grossSales: grossSales,
      offlineSalesAmount: effectiveOfflineAmt,
      offlineOrdersCount: effectiveOfflineCnt,
      onlineSalesAmount: effectiveOnlineAmt,
      onlineOrdersCount: effectiveOnlineCnt,
      averageOrderValue: aov,
      totalOrders: totalOrders,
      ordersGrowth: _toDouble(salesOverall['orders_growth']),
    );

    final activeProds = _toInt(inventoryOverall['total_active_products']);
    final nonTracking = _toInt(inventoryOverall['total_non_tracking_products']);
    final inventory = InventoryOverview(
      totalProducts: activeProds + _toInt(inventoryOverall['total_inactive_product']),
      activeSkus: activeProds + nonTracking,
      totalStockUnits: _toInt(inventoryOverall['total_stocks']),
      lowStockCount: _toInt(inventoryOverall['total_low_stocks']),
      outOfStockCount: _toInt(inventoryOverall['total_no_stocks']),
    );

    final receivables = _toDouble(customerOverall['total_outstandings']);
    final payables = _toDouble(
      purchaseOverall['total_outstanding_amounts'],
      _toDouble(supplierOverall['total_outstandings']),
    );
    final totalCollected = filteredOrders.isNotEmpty
        ? orderCollected
        : _toDouble(
            salesOverall['total_received_amount'],
            _toDouble(
              customerOverall['total_cleared_amounts'],
              (netRevenue - receivables).clamp(0.0, netRevenue),
            ),
          );
    final collectionDenom = totalCollected + receivables;
    final collectionPct = collectionDenom > 0
        ? ((totalCollected / collectionDenom) * 100).clamp(0.0, 100.0)
        : 0.0;

    final financial = FinancialOverview(
      customerReceivables: receivables,
      supplierPayables: payables,
      netOutstanding: (payables - receivables).abs(),
      totalCollected: totalCollected,
      collectionPercentage: double.parse(collectionPct.toStringAsFixed(1)),
    );

    // Trend points
    final rawSalesTrend = _asList(trends['sales']).isNotEmpty
        ? _asList(trends['sales'])
        : _asList(dashSales['trend']);
    final trendPoints = rawSalesTrend.map((t) {
      final rev = _toDouble(t['total_sales_amounts']);
      final cost = _toDouble(t['total_cost']);
      final prof = t['total_profit'] != null ? _toDouble(t['total_profit']) : (rev - cost);
      final rawDate = (t['_id'] ?? t['date'] ?? '').toString();
      return TrendPoint(
        label: _formatTrendLabel(rawDate),
        revenue: rev,
        profit: prof,
      );
    }).toList();

    if (trendPoints.isEmpty && netRevenue > 0) {
      trendPoints.add(
        TrendPoint(
          label: DateFormat('dd MMM').format(clock),
          revenue: netRevenue,
          profit: totalProfit,
        ),
      );
    }

    // Payment breakdown (fallback to backend salesOverall.payment_breakdown if empty)
    if (paymentTotals.isEmpty) {
      final backendBreakdown = _asList(salesOverall['payment_breakdown']);
      for (final item in backendBreakdown) {
        final method = normalizePaymentMethod(
          (item['name'] ?? item['_id'] ?? '').toString(),
        );
        final amt = _toDouble(item['amount'] ?? item['value']);
        final cnt = _toInt(item['count']);
        final prev = paymentTotals[method] ?? (amount: 0.0, count: 0);
        paymentTotals[method] = (amount: prev.amount + amt, count: prev.count + cnt);
      }
    }
    final totalPaymentAmt = paymentTotals.values.fold<double>(0.0, (s, e) => s + e.amount);
    final paymentBreakdown = paymentTotals.entries
        .where((e) => e.value.amount > 0 || e.value.count > 0)
        .map((e) {
          final pct = totalPaymentAmt > 0
              ? (e.value.amount / totalPaymentAmt) * 100
              : 0.0;
          return PaymentMethodItem(
            method: e.key,
            amount: e.value.amount,
            count: e.value.count,
            percentage: double.parse(pct.toStringAsFixed(1)),
          );
        })
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    // Top products
    List<TopProductItem> topProducts;
    if (prodAgg.isNotEmpty) {
      topProducts = prodAgg.entries.map((e) {
        final v = e.value;
        final margin = v.rev > 0 ? ((v.rev - v.cost) / v.rev) * 100 : 0.0;
        return TopProductItem(
          id: e.key,
          name: v.name,
          category: v.category,
          sku: v.sku,
          unitsSold: v.qty,
          revenue: v.rev,
          profitMargin: double.parse(margin.toStringAsFixed(1)),
        );
      }).toList()
        ..sort((a, b) {
          final qtyCmp = b.unitsSold.compareTo(a.unitsSold);
          return qtyCmp != 0 ? qtyCmp : b.revenue.compareTo(a.revenue);
        });
      if (topProducts.length > 10) {
        topProducts = topProducts.sublist(0, 10);
      }
    } else {
      final rawTopProds = _asList(top['top_products']).isNotEmpty
          ? _asList(top['top_products'])
          : _asList(dashInventory['top_products']);
      topProducts = rawTopProds.map((p) {
        final pid = (p['product_id'] ?? p['id'] ?? '').toString();
        final prod = productById[pid] ?? const <String, dynamic>{};
        final prodDatas = _asMap(prod['datas']);
        final categories = prod['categories'] is List
            ? (prod['categories'] as List)
            : (prodDatas['categories'] is List ? prodDatas['categories'] as List : const []);
        final cat = categories.isNotEmpty
            ? categories.first.toString()
            : (p['category'] ?? prod['category'] ?? 'General').toString();
        final rev = _toDouble(p['total_sales_amounts'] ?? p['total_revenue']);
        final units = _toInt(p['total_sales_stocks'] ?? p['total_qty'], rev > 0 ? 1 : 0);
        final prof = _toDouble(p['total_profit']);
        final margin = rev > 0 && prof > 0 ? (prof / rev) * 100 : 0.0;
        return TopProductItem(
          id: pid,
          name: (prod['name'] ?? p['product_name'] ?? p['name'] ?? pid).toString(),
          category: cat,
          sku: (prod['sku'] ?? prod['ui_id'] ?? p['sku'] ?? '').toString(),
          unitsSold: units,
          revenue: rev,
          profitMargin: double.parse(margin.toStringAsFixed(1)),
        );
      }).toList();
    }

    // Category breakdown
    if (catAgg.isEmpty && topProducts.isNotEmpty) {
      for (final tp in topProducts) {
        final prev = catAgg[tp.category] ?? (amount: 0.0, itemsSold: 0);
        catAgg[tp.category] = (
          amount: prev.amount + tp.revenue,
          itemsSold: prev.itemsSold + tp.unitsSold,
        );
      }
    }
    final totalCatAmt = catAgg.values.fold<double>(0.0, (s, e) => s + e.amount);
    final categorySales = catAgg.entries
        .where((e) => e.value.amount > 0)
        .map((e) {
          final pct = totalCatAmt > 0 ? (e.value.amount / totalCatAmt) * 100 : 0.0;
          return CategorySalesItem(
            categoryName: e.key,
            amount: e.value.amount,
            percentage: double.parse(pct.toStringAsFixed(1)),
            itemsSold: e.value.itemsSold,
          );
        })
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    // Top customers
    final rawTopCusts = _asList(top['top_customers']).isNotEmpty
        ? _asList(top['top_customers'])
        : _asList(dashCustomer['top_customers']);
    final topCustomers = rawTopCusts.map((c) {
      return TopCustomerItem(
        id: (c['customer_id'] ?? c['id'] ?? '').toString(),
        name: (c['customer_name'] ?? c['name'] ?? c['customer_id'] ?? 'Customer')
            .toString(),
        phone: (c['mobile_number'] ?? c['phone'] ?? '').toString(),
        ordersCount: _toInt(c['total_sales'] ?? c['orders_count']),
        totalSpent: _toDouble(c['total_sales_amount'] ?? c['total_spent']),
        outstanding: _toDouble(c['total_outstandings'] ?? c['outstanding']),
      );
    }).toList();

    // Top suppliers
    final rawTopSupps = _asList(top['top_suppliers']).isNotEmpty
        ? _asList(top['top_suppliers'])
        : _asList(dashSupplier['top_suppliers']);
    final topSuppliers = rawTopSupps.map((s) {
      final sid = (s['supplier_id'] ?? s['id'] ?? '').toString();
      return TopSupplierItem(
        id: sid,
        name: supplierNameById[sid] ??
            (s['supplier_name'] ?? s['name'] ?? sid).toString(),
        contactPerson: (s['contact_person'] ?? s['mobile_number'] ?? '').toString(),
        purchasesCount: _toInt(s['total_purchases']),
        totalVolume: _toDouble(
          s['total_purchase_amounts'] ?? s['total_cleared_amounts'],
        ),
        pendingDues: _toDouble(s['total_outstandings']),
      );
    }).where((s) => s.totalVolume > 0 || s.purchasesCount > 0 || s.pendingDues > 0).toList();

    // Low stock items
    final rawLowStock = _asList(inventorySection['low_stock']).isNotEmpty
        ? _asList(inventorySection['low_stock'])
        : _asList(dashInventory['low_stock']);
    final lowStockItems = rawLowStock.map((l) {
      final pid = (l['product_id'] ?? l['id'] ?? '').toString();
      final prod = productById[pid] ?? const <String, dynamic>{};
      final prodDatas = _asMap(prod['datas']);
      final categories = prod['categories'] is List
          ? (prod['categories'] as List)
          : (prodDatas['categories'] is List ? prodDatas['categories'] as List : const []);
      return LowStockItem(
        id: pid,
        name: (prod['name'] ?? l['product_name'] ?? l['name'] ?? pid).toString(),
        category: categories.isNotEmpty
            ? categories.first.toString()
            : (l['category'] ?? prod['category'] ?? 'General').toString(),
        currentStock: _toInt(l['stocks'] ?? l['current_stock'] ?? l['low_stocks']),
        reorderLevel: _toInt(l['low_stock_threshold'] ?? l['reorder_level'], 10),
        unit: (prod['unit'] ?? l['unit'] ?? 'pcs').toString(),
        supplierName: (l['supplier_name'] ?? '').toString(),
      );
    }).toList();

    // Recent sales & purchases
    final sortedOrders = [...orders]
      ..sort((a, b) {
        final da = DateTime.tryParse((a['created_at'] ?? '').toString()) ?? DateTime(1970);
        final db = DateTime.tryParse((b['created_at'] ?? '').toString()) ?? DateTime(1970);
        return db.compareTo(da);
      });
    final recentSales = sortedOrders.take(8).map((o) {
      final calcInfo = _asMap(o['calculation_infos']);
      final customerInfo = _asMap(o['customer_infos']);
      final dt = DateTime.tryParse((o['created_at'] ?? o['date'] ?? '').toString());
      final items = _asList(o['items']);
      final rawMethod = (o['payment_method'] ?? o['payment_mode'] ?? '').toString();
      return RecentSaleItem(
        invoiceNo: (o['ui_id'] ?? o['invoice_no'] ?? o['id'] ?? '').toString(),
        customerName: (customerInfo['name'] ?? o['customer_name'] ?? 'Walk-in Customer').toString(),
        itemsCount: items.isNotEmpty ? items.length : _toInt(o['items_count'], 1),
        amount: _toDouble(calcInfo['grand_total'] ?? o['total_amount'] ?? o['total']),
        paymentMethod: normalizePaymentMethod(rawMethod),
        timeAgo: _formatTimeAgo(dt, clock),
        status: (o['status'] ?? 'COMPLETED').toString(),
      );
    }).toList();

    final sortedPurchases = purchases.where((p) {
      final st = (p['status'] ?? '').toString().trim().toUpperCase();
      return st != 'CANCELLED' && st != 'CANCELED' && st != 'DRAFT';
    }).toList()
      ..sort((a, b) {
        final da = DateTime.tryParse((a['created_at'] ?? a['purchase_date'] ?? '').toString()) ??
            DateTime(1970);
        final db = DateTime.tryParse((b['created_at'] ?? b['purchase_date'] ?? '').toString()) ??
            DateTime(1970);
        return db.compareTo(da);
      });
    final recentPurchases = sortedPurchases.take(8).map((p) {
      final sid = (p['supplier_id'] ?? '').toString();
      final supplierInfo = _asMap(p['supplier_infos']);
      final calcInfo = _asMap(p['calculation_infos']);
      final items = _asList(p['items']);
      final rawDate = (p['purchase_date'] ?? p['created_at'] ?? '').toString();
      final parsedDate = DateTime.tryParse(rawDate);
      return RecentPurchaseItem(
        poNumber: (p['ui_id'] ?? p['po_number'] ?? p['id'] ?? '').toString(),
        supplierName: supplierNameById[sid] ??
            (supplierInfo['name'] ?? p['supplier_name'] ?? 'Supplier').toString(),
        itemsCount: items.isNotEmpty ? items.length : _toInt(p['total_items'], 1),
        amount: _toDouble(calcInfo['grand_total'] ?? p['total_amount'] ?? p['total']),
        date: parsedDate != null ? DateFormat('dd MMM yyyy').format(parsedDate) : rawDate,
        status: (p['status'] ?? 'RECEIVED').toString(),
      );
    }).toList();

    return DashboardData(
      period: period,
      lastUpdated: clock,
      kpis: kpis,
      inventory: inventory,
      financial: financial,
      trendPoints: trendPoints,
      paymentBreakdown: paymentBreakdown,
      categorySales: categorySales,
      topProducts: topProducts,
      topCustomers: topCustomers,
      topSuppliers: topSuppliers,
      lowStockItems: lowStockItems,
      recentSales: recentSales,
      recentPurchases: recentPurchases,
    );
  }
}
