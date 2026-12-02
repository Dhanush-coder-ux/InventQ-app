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

  static ({DateTime start, DateTime end})? periodDateRangeOrNull(
    DashboardPeriod period, {
    DateTime? now,
    DateTime? customStart,
    DateTime? customEnd,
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
      case DashboardPeriod.all:
        return null;
      case DashboardPeriod.custom:
        if (customStart != null && customEnd != null) {
          final start = DateTime(customStart.year, customStart.month, customStart.day, 0, 0, 0);
          final end = DateTime(customEnd.year, customEnd.month, customEnd.day, 23, 59, 59);
          return (start: start, end: end.isBefore(start) ? start : end);
        }
        return (
          start: DateTime(ref.year, ref.month, 1, 0, 0, 0),
          end: DateTime(ref.year, ref.month + 1, 0, 23, 59, 59),
        );
    }
  }

  /// Mirrors `getRangeDate` in `AnalyticDashboard.tsx` for [DashboardPeriod].
  static ({DateTime start, DateTime end}) periodDateRange(
    DashboardPeriod period, {
    DateTime? now,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final ref = now ?? DateTime.now();
    return periodDateRangeOrNull(
          period,
          now: ref,
          customStart: customStart,
          customEnd: customEnd,
        ) ??
        (start: DateTime(2000, 1, 1), end: DateTime(ref.year, ref.month, ref.day, 23, 59, 59));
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
    DateTime? customStart,
    DateTime? customEnd,
    String? supplierId,
    bool isGstRegistered = true,
    List<Map<String, dynamic>> orders = const [],
    List<Map<String, dynamic>> purchases = const [],
    List<Map<String, dynamic>> products = const [],
    List<Map<String, dynamic>> suppliers = const [],
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final range = periodDateRangeOrNull(
      period,
      now: clock,
      customStart: customStart,
      customEnd: customEnd,
    );
    final cleanSupplierFilter = (supplierId ?? '').trim();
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
    final supplierOptions = <DashboardSupplierOption>[];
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
        supplierOptions.add(DashboardSupplierOption(id: id, name: name));
      }
    }

    // Procurement cost, GST ITC, and allocated freight maps from purchases
    var purchaseGrossSpend = 0.0;
    var purchaseReturns = 0.0;
    var purchaseReturnsCount = 0;
    var purchasePaidAmt = 0.0;
    var grossPurchaseGst = 0.0;
    var returnedPurchaseGst = 0.0;
    var totalPurchaseStocksFromList = 0;
    var filteredPurchaseCount = 0;
    final prodCostAcc = <String, ({double costSum, double qtySum})>{};
    final prodChargeAcc = <String, ({double chargeSum, double qtySum})>{};
    final batchChargeMap = <String, double>{};

    for (final p in purchases) {
      final st = (p['status'] ?? '').toString().trim().toUpperCase();
      if (st == 'CANCELLED' || st == 'CANCELED' || st == 'DRAFT') continue;
      final sid = (p['supplier_id'] ?? p['supplier'] ?? '').toString().trim();
      if (cleanSupplierFilter.isNotEmpty && sid != cleanSupplierFilter) continue;

      final rawPDate = (p['purchase_date'] ?? p['created_at'] ?? p['date'] ?? '')
          .toString()
          .trim()
          .replaceAll(' ', 'T');
      final pDate = (rawPDate.isEmpty ||
              rawPDate == 'null' ||
              rawPDate == 'undefined')
          ? null
          : DateTime.tryParse(rawPDate)?.toLocal();
      if (range != null &&
          pDate != null &&
          (pDate.isBefore(range.start) || pDate.isAfter(range.end))) {
        continue;
      }

      filteredPurchaseCount++;
      final pCalc = _asMap(p['calculation_infos'] ?? p['calculations']);
      final pItemInfos = _asMap(p['item_infos']);
      final pChargesInfos = _asMap(p['charges_infos']);
      final pItems = _asList(p['items']).isNotEmpty
          ? _asList(p['items'])
          : _asList(p['products']);

      var itemsTotal = 0.0;
      for (final it in pItems) {
        itemsTotal += _toDouble(it['total_amount']);
      }
      final calcTotal = _toDouble(pCalc['grand_total'] ?? pCalc['total']);
      final itemInfoTotal = _toDouble(pItemInfos['total_pur_cost']) +
          _toDouble(pItemInfos['total_gst_amount']);
      final directTotal = _toDouble(p['total_amount'] ?? p['grand_total']);
      final pTotal = directTotal > 0
          ? directTotal
          : (calcTotal > 0
              ? calcTotal
              : (itemsTotal > 0
                  ? itemsTotal
                  : (itemInfoTotal > 0 ? itemInfoTotal : _toDouble(p['total']))));
      purchaseGrossSpend += pTotal;

      var pRetAmt = 0.0;
      var pRetGst = 0.0;
      var pRetQty = 0;
      for (final ret in _asList(p['returns'])) {
        pRetAmt += _toDouble(
          ret['return_value'] ??
              ret['total_return_amount'] ??
              ret['refund_amount'] ??
              ret['total_amount'] ??
              ret['amount'],
        );
        pRetGst += _toDouble(ret['gst_amount'] ?? ret['total_gst_amount']);
        for (final ri in _asList(ret['items'])) {
          pRetQty += _toInt(ri['quantity'] ?? ri['returnQty'], 0);
        }
      }
      for (final dn in _asList(p['debit_notes'])) {
        pRetAmt += _toDouble(dn['amount'] ?? dn['total_amount'] ?? dn['value']);
      }
      if (pRetAmt == 0 && pItems.isNotEmpty) {
        for (final it in pItems) {
          final rq = _toInt(it['returned_quantity'], 0);
          if (rq > 0) {
            pRetQty += rq;
            final bp = _toDouble(
              it['buy_price'] ?? _asMap(it['pricing_infos'])['buy_price'],
            );
            final igst = _toDouble(
              it['gst']?.toString().replaceAll(RegExp(r'[^0-9.]'), ''),
            );
            final retLine = rq * bp * (igst > 0 ? (1 + igst / 100) : 1);
            pRetAmt += retLine;
            if (igst > 0) pRetGst += retLine - (retLine / (1 + igst / 100));
          }
        }
      }
      if (pRetAmt > 0) purchaseReturnsCount++;
      purchaseReturns += pRetAmt;
      final pNet = (pTotal - pRetAmt).clamp(0.0, pTotal);
      final rawPaid = p['paid_amount'] ?? p['amount_paid'];
      final paySt = (p['payment_status'] ?? '').toString().trim().toUpperCase();
      if (rawPaid != null) {
        purchasePaidAmt += _toDouble(rawPaid);
      } else if (paySt == 'PENDING' || paySt == 'UNPAID') {
        purchasePaidAmt += 0.0;
      } else {
        purchasePaidAmt += pNet;
      }

      final pTax = isGstRegistered
          ? _toDouble(
              pItemInfos['total_gst_amount'] ??
                  p['gst_amount'] ??
                  p['tax_amount'] ??
                  pChargesInfos['gst_amount'] ??
                  pCalc['total_tax'] ??
                  pCalc['gst_amount'] ??
                  p['total_gst'],
            )
          : 0.0;
      grossPurchaseGst += pTax;
      if (pRetGst > 0) {
        returnedPurchaseGst += pRetGst.clamp(0.0, pTax);
      } else if (pTotal > 0 && pRetAmt > 0 && pTax > 0) {
        returnedPurchaseGst += (pTax * (pRetAmt / pTotal)).clamp(0.0, pTax);
      }

      final pCharges = _toDouble(
        pCalc['total_charges'] ??
            (_toDouble(p['transport_charge']) +
                _toDouble(p['delivery_charge']) +
                _toDouble(p['other_charge']) +
                _toDouble(p['shipping_charge'])),
      );
      var orderStocks = _toInt(pItemInfos['total_stocks'], 0);
      if (orderStocks <= 0) {
        for (final it in pItems) {
          orderStocks += _toInt(it['quantity'] ?? it['stocks'], 1);
        }
      }
      if (orderStocks <= 0) orderStocks = _toInt(p['total_items'], pItems.length);
      totalPurchaseStocksFromList += (orderStocks - pRetQty).clamp(0, orderStocks);
      final unitAllocCharge = orderStocks > 0 && pCharges > 0 ? (pCharges / orderStocks) : 0.0;

      for (final it in pItems) {
        final pid = (it['product_id'] ?? it['inventory_id'] ?? it['id'] ?? '').toString();
        if (pid.isEmpty) continue;
        final qty = _toInt(it['stocks'] ?? it['quantity'], 0);
        final retQty = _toInt(it['returned_quantity'], 0);
        final netQty = (qty - retQty).clamp(0, qty);
        final unitCost = _toDouble(it['unit_cost_with_gst'] ?? it['buy_price'] ?? it['cost_price']);
        if (netQty > 0 && unitCost > 0) {
          final prev = prodCostAcc[pid] ?? (costSum: 0.0, qtySum: 0.0);
          prodCostAcc[pid] = (
            costSum: prev.costSum + (unitCost * netQty),
            qtySum: prev.qtySum + netQty,
          );
        }
        if (unitAllocCharge > 0 && netQty > 0) {
          final prevC = prodChargeAcc[pid] ?? (chargeSum: 0.0, qtySum: 0.0);
          prodChargeAcc[pid] = (
            chargeSum: prevC.chargeSum + (unitAllocCharge * netQty),
            qtySum: prevC.qtySum + netQty,
          );
          final bId = (it['batch_id'] ?? '').toString().trim();
          if (bId.isNotEmpty) {
            batchChargeMap['$pid|$bId'] = unitAllocCharge;
          }
        }
      }
    }

    final productPurchaseUnitCostMap = <String, double>{
      for (final e in prodCostAcc.entries)
        if (e.value.qtySum > 0) e.key: e.value.costSum / e.value.qtySum,
    };
    final productAllocatedChargesMap = <String, double>{
      for (final e in prodChargeAcc.entries)
        if (e.value.qtySum > 0) e.key: e.value.chargeSum / e.value.qtySum,
    };

    // Filter non-cancelled orders in range (mirrors AnalyticDashboard.tsx)
    final filteredOrders = orders.where((o) {
      final status = (o['status'] ?? '').toString().trim().toUpperCase();
      if (status == 'CANCELLED' || status == 'CANCELED') return false;
      if (range == null) return true;
      final dt = DateTime.tryParse((o['created_at'] ?? o['date'] ?? '').toString());
      if (dt == null) return true;
      return !dt.isBefore(range.start) && !dt.isAfter(range.end);
    }).toList();

    // Aggregate payment breakdown, GST, returns, freight, category & product totals
    var orderGross = 0.0;
    var orderRefunds = 0.0;
    var orderCollected = 0.0;
    var activeSalesGst = 0.0;
    var activeSoldInputGst = 0.0;
    var activeCostWithGst = 0.0;
    var activeTransportCharges = 0.0;
    var soldItemsQty = 0;
    var salesReturnedProfit = 0.0;
    var offlineRev = 0.0;
    var offlineCnt = 0;
    var onlineRev = 0.0;
    var onlineCnt = 0;
    var exchangedOrdersCount = 0;
    var returnedOrdersCount = 0;
    var fullyReturnedOrdersCount = 0;
    var partiallyReturnedOrdersCount = 0;

    final paymentTotals = <String, ({double amount, int count})>{};
    final prodAgg = <String, ({String name, String category, String sku, int qty, double rev, double cost})>{};
    final catAgg = <String, ({double amount, int itemsSold})>{};

    for (final o in filteredOrders) {
      final calcInfo = _asMap(o['calculation_infos']);
      final itemInfos = _asMap(o['item_infos']);
      final chargesInfo = _asMap(o['charges_infos']);
      final total = _toDouble(
        calcInfo['grand_total'] ??
            calcInfo['total'] ??
            o['total_amount'] ??
            itemInfos['total_order_amount'] ??
            o['total_sellprice'] ??
            o['total'],
      );
      orderGross += total;

      final billingType = (o['billing_type'] ?? '').toString().trim().toUpperCase();
      final originRaw = (o['origin'] ?? o['order_type'] ?? 'OFFLINE').toString().trim().toUpperCase();
      if (originRaw == 'EXCHANGE' || billingType == 'EXCHANGE' || _asList(o['exchanges']).isNotEmpty) {
        exchangedOrdersCount++;
      }

      var orderRefund = 0.0;
      final returnedQtyByItem = <String, int>{};
      for (final ret in _asList(o['returns'])) {
        orderRefund += _toDouble(
          ret['total_refund_amount'] ?? ret['refund_amount'] ?? ret['amount'],
        );
        for (final ri in _asList(ret['items'])) {
          final key = (ri['order_item_id'] ?? ri['product_id'] ?? ri['id'] ?? '').toString();
          if (key.isNotEmpty) {
            returnedQtyByItem[key] = (returnedQtyByItem[key] ?? 0) + _toInt(ri['quantity'], 0);
          }
        }
      }
      for (final rr in _asList(o['return_requests'])) {
        final rSt = (rr['status'] ?? '').toString().trim().toUpperCase();
        if (rSt == 'ACCEPTED' || rSt == 'APPROVED' || rSt == 'COMPLETED' || rSt == 'RETURNED') {
          orderRefund += _toDouble(rr['refund_amount'] ?? rr['total_refund_amount']);
          for (final ri in _asList(rr['items'])) {
            final key = (ri['order_item_id'] ?? ri['product_id'] ?? ri['id'] ?? '').toString();
            if (key.isNotEmpty) {
              returnedQtyByItem[key] = (returnedQtyByItem[key] ?? 0) + _toInt(ri['quantity'], 0);
            }
          }
        }
      }
      final directRefund = _toDouble(o['refund_amount'] ?? o['total_refund']);
      if (directRefund > orderRefund) orderRefund = directRefund;
      final status = (o['status'] ?? '').toString().trim().toUpperCase();
      if ((status == 'RETURNED' || status == 'REFUNDED') && orderRefund <= 0) {
        orderRefund = total;
      }
      orderRefund = orderRefund.clamp(0.0, total > 0 ? total : orderRefund);
      if (orderRefund > 0) returnedOrdersCount++;
      orderRefunds += orderRefund;
      final netOrderAmt = (total - orderRefund) < 0 ? 0.0 : (total - orderRefund);

      final isOnline = originRaw == 'ONLINE' || o['is_online'] == true;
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
      if (isFullyReturned) {
        fullyReturnedOrdersCount++;
      } else if (orderRefund > 0) {
        partiallyReturnedOrdersCount++;
      }

      if (!isFullyReturned) {
        activeTransportCharges += _toDouble(
          chargesInfo['transport_charge'] ??
              chargesInfo['shipping_charge'] ??
              chargesInfo['delivery_charge'] ??
              o['delivery_fee'] ??
              o['shipping_charge'] ??
              calcInfo['delivery_fee'] ??
              calcInfo['shipping_charge'],
        );
      }

      final tenders = <({String method, double amount})>[];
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
          tenders.add((method: method, amount: amt));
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
          tenders.add((method: method, amount: amt));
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

      if (!isFullyReturned && tenders.isNotEmpty) {
        final totalTenderAmt = tenders.fold<double>(0.0, (s, t) => s + t.amount);
        for (final t in tenders) {
          final allocatedRefund = (orderRefund > 0 && totalTenderAmt > 0)
              ? (orderRefund * (t.amount / totalTenderAmt))
              : 0.0;
          final eff = (t.amount - allocatedRefund).clamp(0.0, t.amount);
          final prev = paymentTotals[t.method] ?? (amount: 0.0, count: 0);
          paymentTotals[t.method] = (amount: prev.amount + eff, count: prev.count + 1);
        }
      }

      if (orderReceived <= 0 && !hasCredit && total > 0) {
        orderReceived = total;
      }
      orderCollected += (orderReceived - orderRefund).clamp(0.0, orderReceived);

      // Item-level product, GST, ITC, freight & category aggregation
      final rawItems = _asList(calcInfo['items']).isNotEmpty
          ? _asList(calcInfo['items'])
          : _asList(o['items']);
      var itemLevelReturnedProfit = 0.0;
      for (final it in rawItems) {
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
        final mappedRetQty = returnedQtyByItem[(it['order_item_id'] ?? '').toString()] ??
            returnedQtyByItem[pid] ??
            0;
        final itemRetQty = _toInt(it['returned_quantity'], 0);
        final retQty = isFullyReturned
            ? qty
            : (itemRetQty > mappedRetQty ? itemRetQty : mappedRetQty).clamp(0, qty);
        final netQty = isFullyReturned ? 0 : (qty - retQty).clamp(0, qty);

        final unitSp = _toDouble(
          qty > 0 && it['final_inclusive'] != null
              ? _toDouble(it['final_inclusive']) / qty
              : it['sell_price'] ?? it['price'],
          qty > 0 ? (_toDouble(it['total_amount']) / qty) : 0.0,
        );

        final prodGstRate = _toDouble(it['gst'] ?? it['gst_rate'] ?? prod['gst_rate']);
        final salesGstRate = isGstRegistered
            ? _toDouble(it['gst_rate'] ?? it['gst'] ?? prod['gst_rate'])
            : 0.0;
        final lineTax = _toDouble(it['tax_amount'] ?? it['gst_amount']);
        final unitGst = !isGstRegistered
            ? 0.0
            : (lineTax > 0 && qty > 0
                ? lineTax / qty
                : (salesGstRate > 0 ? unitSp - (unitSp / (1 + salesGstRate / 100)) : 0.0));

        final rawBp = _toDouble(it['raw_buy_price'] ?? it['buy_price'] ?? prod['buy_price']);
        final costAtSale = _toDouble(it['cost_at_sale'] ?? it['cost_price']);
        var unitCost = productPurchaseUnitCostMap[pid] ??
            (costAtSale > 0 ? costAtSale : rawBp);
        if (productPurchaseUnitCostMap[pid] == null &&
            it['cost_includes_gst'] != true &&
            prodGstRate > 0 &&
            rawBp > 0 &&
            (unitCost - rawBp).abs() < 1) {
          unitCost = unitCost * (1 + prodGstRate / 100);
        }

        final unitItc = !isGstRegistered || prodGstRate <= 0 || unitCost <= 0
            ? 0.0
            : unitCost - (unitCost / (1 + prodGstRate / 100));
        final batchKey = '$pid|${(it['batch_id'] ?? '').toString().trim()}';
        final unitFreight = batchChargeMap[batchKey] ?? productAllocatedChargesMap[pid] ?? 0.0;

        if (retQty > 0) {
          itemLevelReturnedProfit +=
              (unitSp - unitGst - unitCost + unitItc - unitFreight) * retQty;
        }

        if (netQty <= 0) continue;

        final rev = unitSp * netQty;
        soldItemsQty += netQty;
        activeSalesGst += unitGst * netQty;
        activeSoldInputGst += unitItc * netQty;
        activeCostWithGst += unitCost * netQty;
        activeTransportCharges += unitFreight * netQty;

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
      if (orderRefund > 0) {
        salesReturnedProfit += itemLevelReturnedProfit > 0
            ? itemLevelReturnedProfit
            : 0.0;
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

    double round2(double v) =>
        (v.isNaN || v.isInfinite) ? 0.0 : (v * 100).roundToDouble() / 100.0;

    final netRevenue = filteredOrders.isNotEmpty
        ? (orderGross - orderRefunds).clamp(0.0, orderGross)
        : backendSalesAmount;
    final grossSales = filteredOrders.isNotEmpty
        ? orderGross
        : _toDouble(salesOverall['gross_revenue'], backendSalesAmount);
    final totalOrders = filteredOrders.isNotEmpty
        ? (filteredOrders.length - fullyReturnedOrdersCount)
            .clamp(0, filteredOrders.length)
        : backendTotalOrders;
    final effectiveCost = activeCostWithGst > 0
        ? activeCostWithGst
        : (backendCost > 0 ? backendCost : (netRevenue - backendProfit).clamp(0.0, netRevenue));
    final grossProfit = (netRevenue > 0 && effectiveCost > 0)
        ? (netRevenue - effectiveCost)
        : (salesOverall['total_profit'] != null ? backendProfit : (netRevenue - effectiveCost));

    final listPurchaseGst =
        (grossPurchaseGst - returnedPurchaseGst).clamp(0.0, grossPurchaseGst);
    final purchaseGstAmount = isGstRegistered
        ? (purchaseOverall['gst_amount'] != null
            ? _toDouble(purchaseOverall['gst_amount'])
            : listPurchaseGst)
        : 0.0;
    final listNetPurchase =
        (purchaseGrossSpend - purchaseReturns).clamp(0.0, purchaseGrossSpend);
    final poPurchaseAmt = _toDouble(purchaseOverall['total_purchase_amounts']);
    final totalPurchaseAmt =
        listNetPurchase > 0 ? listNetPurchase : poPurchaseAmt;
    final poPurchaseCnt = _toInt(purchaseOverall['total_purchase']);
    final totalPurchaseCount =
        filteredPurchaseCount > 0 ? filteredPurchaseCount : poPurchaseCnt;
    final poStocks = _toInt(purchaseOverall['total_purchase_stocks']);
    final totalPurchaseStocks =
        poStocks > 0 ? poStocks : totalPurchaseStocksFromList;

    final hasNoSales = totalOrders == 0 || netRevenue <= 0;
    final purchaseGstClaimed = hasNoSales
        ? 0.0
        : (activeSoldInputGst > 0
            ? activeSoldInputGst
            : (totalPurchaseStocks > 0 && purchaseGstAmount > 0
                ? ((purchaseGstAmount / totalPurchaseStocks) *
                        (soldItemsQty > 0 ? soldItemsQty : totalOrders))
                    .clamp(0.0, purchaseGstAmount)
                : purchaseGstAmount));
    final itcAmount = isGstRegistered ? purchaseGstClaimed : 0.0;
    final outputGstAmount = isGstRegistered ? activeSalesGst : 0.0;
    final salesTaxableRevenue = isGstRegistered
        ? (netRevenue - outputGstAmount).clamp(0.0, netRevenue)
        : netRevenue;
    final netGstPayable = isGstRegistered
        ? (outputGstAmount - itcAmount).clamp(0.0, double.infinity)
        : 0.0;
    final itcSurplus = isGstRegistered
        ? (itcAmount - outputGstAmount).clamp(0.0, double.infinity)
        : 0.0;

    final netRealizedProfit = (outputGstAmount > 0 || activeTransportCharges > 0 || itcAmount > 0)
        ? (grossProfit - outputGstAmount - activeTransportCharges + itcAmount)
        : (backendProfit != 0.0 ? backendProfit : grossProfit);
    final displayedNetRevenue = isGstRegistered
        ? salesTaxableRevenue
        : netRevenue;

    final effectiveOfflineAmt = filteredOrders.isNotEmpty ? offlineRev : backendOfflineAmt;
    final effectiveOfflineCnt = filteredOrders.isNotEmpty ? offlineCnt : backendOfflineCnt;
    final effectiveOnlineAmt = filteredOrders.isNotEmpty ? onlineRev : backendOnlineAmt;
    final effectiveOnlineCnt = filteredOrders.isNotEmpty ? onlineCnt : backendOnlineCnt;
    final aov = totalOrders > 0 ? round2(displayedNetRevenue / totalOrders) : 0.0;

    final receivables = round2(_toDouble(customerOverall['total_outstandings']));
    final poOut = _toDouble(purchaseOverall['total_outstanding_amounts']);
    final supOut = _toDouble(supplierOverall['total_outstandings']);
    final fallbackOut =
        (totalPurchaseAmt - purchasePaidAmt).clamp(0.0, totalPurchaseAmt);
    final payables = round2(
      poOut > 0 ? poOut : (supOut > 0 ? supOut : fallbackOut),
    );
    final totalCollected = round2(
      filteredOrders.isNotEmpty
          ? orderCollected
          : _toDouble(
              salesOverall['total_received_amount'],
              _toDouble(
                customerOverall['total_cleared_amounts'],
                (netRevenue - receivables).clamp(0.0, netRevenue),
              ),
            ),
    );
    final effectivePurchasePaid = round2(
      filteredPurchaseCount > 0
          ? purchasePaidAmt
          : _toDouble(
              purchaseOverall['total_paid_amounts'],
              (totalPurchaseAmt - payables).clamp(0.0, totalPurchaseAmt),
            ),
    );

    final kpis = DashboardKpis(
      netRevenue: round2(displayedNetRevenue),
      revenueGrowth: _toDouble(salesOverall['revenue_growth']),
      totalProfit: round2(netRealizedProfit),
      profitGrowth: _toDouble(salesOverall['profit_growth']),
      grossSales: round2(grossSales),
      offlineSalesAmount: round2(effectiveOfflineAmt),
      offlineOrdersCount: effectiveOfflineCnt,
      onlineSalesAmount: round2(effectiveOnlineAmt),
      onlineOrdersCount: effectiveOnlineCnt,
      averageOrderValue: aov,
      totalOrders: totalOrders,
      ordersGrowth: _toDouble(salesOverall['orders_growth']),
      isGstRegistered: isGstRegistered,
      totalReturnsRefunds: round2(orderRefunds),
      salesTaxableRevenue: round2(salesTaxableRevenue),
      outputGstAmount: round2(outputGstAmount),
      inputTaxCredit: round2(itcAmount),
      netGstPayable: round2(netGstPayable),
      itcSurplus: round2(itcSurplus),
      transportCharges: round2(activeTransportCharges),
      totalCostOfGoods: round2(effectiveCost),
      grossProfit: round2(grossProfit),
      totalPurchaseAmount: round2(
        isGstRegistered
            ? (totalPurchaseAmt - purchaseGstAmount).clamp(0.0, totalPurchaseAmt)
            : totalPurchaseAmt,
      ),
      totalPurchaseCount: totalPurchaseCount,
      totalPurchaseStocks: totalPurchaseStocks,
      totalPurchaseReturns: round2(purchaseReturns),
      totalPurchaseReturnsCount: purchaseReturnsCount,
      purchasePaidAmount: effectivePurchasePaid,
      supplierPayables: payables,
      customerReceivables: receivables,
      receivedAmount: totalCollected,
      salesReturnedProfit: round2(salesReturnedProfit),
      partiallyReturnedOrdersCount: partiallyReturnedOrdersCount,
      fullyReturnedOrdersCount: fullyReturnedOrdersCount,
      exchangedOrdersCount: exchangedOrdersCount,
      returnedOrdersCount: returnedOrdersCount,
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
      final rawRev = _toDouble(t['total_sales_amounts']);
      final cost = _toDouble(t['total_cost']);
      final rawProf = t['total_profit'] != null ? _toDouble(t['total_profit']) : (rawRev - cost);
      final scaledRev = isGstRegistered && netRevenue > 0 && outputGstAmount > 0
          ? (rawRev - (rawRev / netRevenue) * outputGstAmount).clamp(0.0, rawRev)
          : rawRev;
      final hasAdjustments = outputGstAmount > 0 || activeTransportCharges > 0 || itcAmount > 0;
      final scaledProf = hasAdjustments
          ? (grossProfit != 0
              ? (rawProf / grossProfit) * netRealizedProfit
              : rawProf -
                  (rawRev > 0 && netRevenue > 0
                      ? (rawRev / netRevenue) *
                          (outputGstAmount + activeTransportCharges - itcAmount)
                      : 0.0))
          : rawProf;
      final rawDate = (t['_id'] ?? t['date'] ?? '').toString();
      return TrendPoint(
        label: _formatTrendLabel(rawDate),
        revenue: round2(scaledRev),
        profit: round2(scaledProf),
      );
    }).toList();

    if (trendPoints.isEmpty && displayedNetRevenue > 0) {
      trendPoints.add(
        TrendPoint(
          label: DateFormat('dd MMM').format(clock),
          revenue: displayedNetRevenue,
          profit: netRealizedProfit,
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
      supplierOptions: supplierOptions,
      selectedSupplierId: cleanSupplierFilter.isEmpty ? null : cleanSupplierFilter,
      customStartDate: customStart,
      customEndDate: customEnd,
    );
  }
}
