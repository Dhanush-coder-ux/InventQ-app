import 'package:intl/intl.dart';
import '../../../../core/network/api_response_parser.dart';
import '../models/dashboard_models.dart';

/// Translates the Gateway analytics responses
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
        final start = DateTime(
          weekStart.year,
          weekStart.month,
          weekStart.day,
          0,
          0,
          0,
        );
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
          final start = DateTime(
            customStart.year,
            customStart.month,
            customStart.day,
            0,
            0,
            0,
          );
          final end = DateTime(
            customEnd.year,
            customEnd.month,
            customEnd.day,
            23,
            59,
            59,
          );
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
        (
          start: DateTime(2000, 1, 1),
          end: DateTime(ref.year, ref.month, ref.day, 23, 59, 59),
        );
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
    dynamic serviceKpis,
    required DashboardPeriod period,
    DateTime? customStart,
    DateTime? customEnd,
    String? supplierId,
    bool isGstRegistered = true,
    List<Map<String, dynamic>> orders = const [],
    List<Map<String, dynamic>> purchases = const [],
    List<Map<String, dynamic>> products = const [],
    List<Map<String, dynamic>> suppliers = const [],
    List<Map<String, dynamic>> stock = const [],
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

    final summary = _asMap(root['summary']);
    final service = _asMap(ApiResponseParser.extractMap(serviceKpis)?['kpis']);
    final purchaseCard = _asMap(service['purchase']);
    final productCard = _asMap(service['product']);
    final inventoryCard = _asMap(service['inventory']);
    final orderCard = _asMap(service['order']);
    final isServiceDashboard = summary.isNotEmpty;
    final useServicePurchaseTotals =
        summary['total_purchase_amount'] != null ||
        purchaseCard['total_purchase_amount'] != null;
    final revenueRankedProducts = _asList(root['top_revenue_products']);
    final overview = isServiceDashboard
        ? <String, dynamic>{
            'sales': {
              'total_sales': summary['total_orders'],
              'total_sales_amounts': summary['total_revenue'],
              'total_profit': summary['total_profit'],
              'total_cost': summary['total_landed_cost'],
              'total_received_amount': summary['total_received_amount'],
              'total_offline_sales': summary['offline_orders'],
              'total_online_sales': summary['online_orders'],
            },
            'purchase': {
              'total_purchase_amounts':
                  summary['total_purchase_amount'] ??
                  purchaseCard['total_purchase_amount'],
              'gross_spend':
                  summary['total_purchase_gross'] ??
                  purchaseCard['total_purchase_gross'] ??
                  summary['total_purchase_amount'] ??
                  purchaseCard['total_purchase_amount'],
              'taxable_spend':
                  summary['total_purchase_taxable'] ??
                  purchaseCard['total_purchase_taxable'] ??
                  summary['total_purchase_amount'] ??
                  purchaseCard['total_purchase_amount'],
              'total_purchase':
                  summary['total_purchases'] ?? purchaseCard['total_purchases'],
              'total_returns':
                  summary['total_purchase_returns'] ??
                  purchaseCard['total_purchase_returns'],
              'returns_count':
                  summary['purchase_returns'] ??
                  purchaseCard['purchase_returns'],
              'total_outstanding_amounts':
                  purchaseCard['outstanding_purchase_amount'],
              'total_paid_amounts':
                  summary['total_paid_to_suppliers'] ??
                  purchaseCard['total_paid_to_suppliers'],
              'gst_amount':
                  summary['total_procurement_itc'] ??
                  purchaseCard['itc_input_gst'],
            },
            'inventory': {
              'total_active_products': productCard['active_products'],
              'total_inactive_product':
                  _toInt(productCard['total_products']) -
                  _toInt(productCard['active_products']),
              'total_stocks': inventoryCard['total_stock_units'],
              'total_low_stocks': inventoryCard['low_stock_items'],
              'total_no_stocks': inventoryCard['out_of_stock_items'],
            },
          }
        : _asMap(root['overview']);
    final dashboard = _asMap(root['dashboard']);
    final trends = _asMap(root['trends']);
    final inventorySection = _asMap(root['inventory']);
    final top = isServiceDashboard
        ? {
            'top_products': revenueRankedProducts.isNotEmpty
                ? revenueRankedProducts
                : root['top_selling_products'],
            'top_suppliers': root['top_suppliers'],
          }
        : _asMap(root['top']);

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
      final name =
          (s['name'] ??
                  s['supplier_name'] ??
                  s['business_name'] ??
                  s['full_name'] ??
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
    var canceledPurchaseAmountFromList = 0.0;
    var canceledPurchaseCountFromList = 0;
    var purchasePaidAmt = 0.0;
    var grossPurchaseGst = 0.0;
    var returnedPurchaseGst = 0.0;
    var totalPurchaseStocksFromList = 0;
    var filteredPurchaseCount = 0;
    final prodCostAcc = <String, ({double costSum, double qtySum})>{};
    final prodChargeAcc = <String, ({double chargeSum, double qtySum})>{};
    final batchChargeMap = <String, double>{};
    final filteredPurchases = <Map<String, dynamic>>[];

    for (final p in purchases) {
      final st = (p['status'] ?? '').toString().trim().toUpperCase();
      final sid = (p['supplier_id'] ?? p['supplier'] ?? '').toString().trim();
      if (cleanSupplierFilter.isNotEmpty && sid != cleanSupplierFilter) {
        continue;
      }

      final rawPDate =
          (p['purchase_date'] ?? p['created_at'] ?? p['date'] ?? '')
              .toString()
              .trim()
              .replaceAll(' ', 'T');
      final pDate =
          (rawPDate.isEmpty || rawPDate == 'null' || rawPDate == 'undefined')
          ? null
          : DateTime.tryParse(rawPDate)?.toLocal();
      if (range != null &&
          pDate != null &&
          (pDate.isBefore(range.start) || pDate.isAfter(range.end))) {
        continue;
      }

      if (st == 'CANCELLED' || st == 'CANCELED') {
        final pCalcC = _asMap(p['calculation_infos'] ?? p['calculations']);
        final pItemC = _asMap(p['item_infos']);
        final directC = _toDouble(p['total_amount'] ?? p['grand_total']);
        final calcC = _toDouble(pCalcC['grand_total'] ?? pCalcC['total']);
        final itemInfoC =
            _toDouble(pItemC['total_pur_cost']) +
            _toDouble(pItemC['total_gst_amount']);
        canceledPurchaseAmountFromList += directC > 0
            ? directC
            : (calcC > 0
                  ? calcC
                  : (itemInfoC > 0 ? itemInfoC : _toDouble(p['total'])));
        canceledPurchaseCountFromList++;
        continue;
      }
      if (st == 'DRAFT') continue;

      filteredPurchaseCount++;
      filteredPurchases.add(p);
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
      final itemInfoTotal =
          _toDouble(pItemInfos['total_pur_cost']) +
          _toDouble(pItemInfos['total_gst_amount']);
      final directTotal = _toDouble(p['total_amount'] ?? p['grand_total']);
      final pTotal = directTotal > 0
          ? directTotal
          : (calcTotal > 0
                ? calcTotal
                : (itemsTotal > 0
                      ? itemsTotal
                      : (itemInfoTotal > 0
                            ? itemInfoTotal
                            : _toDouble(p['total']))));
      purchaseGrossSpend += pTotal;

      var pRetAmt = 0.0;
      var pRetGst = 0.0;
      var pRetQty = 0;
      final rawPReturns = _asList(p['returns']).isNotEmpty
          ? _asList(p['returns'])
          : _asList(p['return_histories']);
      for (final ret in rawPReturns) {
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
          final rawQtyObj = it['quantity'];
          final rq = _toDouble(
            it['returned_qty'] ??
                it['returned_quantity'] ??
                (rawQtyObj is Map ? rawQtyObj['returned'] : null),
          );
          if (rq > 0) {
            pRetQty += rq.round();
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
      if (pRetAmt == 0) {
        pRetAmt = _toDouble(
          p['refund_amount'] ?? _asMap(p['return'])['refund_amount'],
        );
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
              p['total_gst_amount'] ??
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
          final rawQty = it['quantity'];
          final q = rawQty is Map
              ? _toInt(rawQty['ordered'] ?? rawQty['qty'], 0)
              : _toInt(rawQty ?? it['qty'] ?? it['stocks'], 1);
          orderStocks += q;
        }
      }
      if (orderStocks <= 0) {
        orderStocks = _toInt(p['total_items'], pItems.length);
      }
      totalPurchaseStocksFromList += (orderStocks - pRetQty).clamp(
        0,
        orderStocks,
      );
      final unitAllocCharge = orderStocks > 0 && pCharges > 0
          ? (pCharges / orderStocks)
          : 0.0;

      for (final it in pItems) {
        final pid = (it['product_id'] ?? it['inventory_id'] ?? it['id'] ?? '')
            .toString();
        if (pid.isEmpty) continue;
        final qty = _toInt(it['stocks'] ?? it['quantity'], 0);
        final retQty = _toInt(it['returned_quantity'], 0);
        final netQty = (qty - retQty).clamp(0, qty);
        final unitCost = _toDouble(
          it['unit_cost_with_gst'] ?? it['buy_price'] ?? it['cost_price'],
        );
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
      final recordType = (o['record_type'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      if (recordType == 'RETURN' || recordType == 'EXCHANGE') return false;
      if (range == null) return true;
      final dt = DateTime.tryParse(
        (o['created_at'] ?? o['date'] ?? '').toString(),
      );
      if (dt == null) return true;
      return !dt.isBefore(range.start) && !dt.isAfter(range.end);
    }).toList();

    // Aggregate payment breakdown, GST, returns, freight, category & product totals
    var orderGross = 0.0;
    var orderNet = 0.0;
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
    final prodAgg =
        <
          String,
          ({
            String name,
            String category,
            String sku,
            int qty,
            double rev,
            double cost,
          })
        >{};
    final catAgg = <String, ({double amount, int itemsSold})>{};

    for (final o in filteredOrders) {
      final calcInfo = _asMap(o['calculation_infos']);
      final itemInfos = _asMap(o['item_infos']);
      final chargesInfo = _asMap(o['charges_infos']);
      final settledTotal = o['grand_total'];
      final orderIsGstRegistered =
          isGstRegistered && o['is_gst_registered'] != false;
      final total = _toDouble(
        settledTotal ??
            calcInfo['grand_total'] ??
            calcInfo['total'] ??
            o['total_amount'] ??
            itemInfos['total_order_amount'] ??
            o['total_sellprice'] ??
            o['total'],
      );

      final billingType = (o['billing_type'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      final originRaw =
          (o['channel'] ?? o['origin'] ?? o['order_type'] ?? 'OFFLINE')
              .toString()
              .trim()
              .toUpperCase();
      final rawReturnsExchanges = _asList(o['returns_exchanges']);
      final hasExchangeRecord = rawReturnsExchanges.any(
        (re) => (re['record_type'] ?? '').toString().trim().toUpperCase() == 'EXCHANGE',
      );
      if (originRaw == 'EXCHANGE' ||
          billingType == 'EXCHANGE' ||
          o['status'] == 'EXCHANGED' ||
          _asList(o['exchanges']).isNotEmpty ||
          hasExchangeRecord) {
        exchangedOrdersCount++;
      }

      var orderRefund = 0.0;
      final returnedQtyByItem = <String, int>{};
      for (final ret in _asList(o['returns'])) {
        orderRefund += _toDouble(
          ret['total_refund_amount'] ?? ret['refund_amount'] ?? ret['amount'],
        );
        for (final ri in _asList(ret['items'])) {
          final key =
              (ri['order_item_id'] ?? ri['product_id'] ?? ri['id'] ?? '')
                  .toString();
          if (key.isNotEmpty) {
            returnedQtyByItem[key] =
                (returnedQtyByItem[key] ?? 0) + _toInt(ri['quantity'], 0);
          }
        }
      }
      for (final rr in _asList(o['return_requests'])) {
        final rSt = (rr['status'] ?? '').toString().trim().toUpperCase();
        if (rSt == 'ACCEPTED' ||
            rSt == 'APPROVED' ||
            rSt == 'COMPLETED' ||
            rSt == 'RETURNED') {
          orderRefund += _toDouble(
            rr['refund_amount'] ?? rr['total_refund_amount'],
          );
          for (final ri in _asList(rr['items'])) {
            final key =
                (ri['order_item_id'] ?? ri['product_id'] ?? ri['id'] ?? '')
                    .toString();
            if (key.isNotEmpty) {
              returnedQtyByItem[key] =
                  (returnedQtyByItem[key] ?? 0) + _toInt(ri['quantity'], 0);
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
      final isFullyReturned =
          status == 'RETURNED' ||
          status == 'REFUNDED' ||
          (status != 'EXCHANGED' &&
              settledTotal == null &&
              total > 0 &&
              orderRefund >= total - 0.01);
      final isPartiallyReturned =
          !isFullyReturned &&
          (status == 'PARTIALLY_RETURNED' || orderRefund > 0);
      final netOrderAmt = isFullyReturned
          ? 0.0
          : (settledTotal != null ? total : total - orderRefund).clamp(
              0.0,
              double.infinity,
            );
      orderGross += settledTotal != null ? netOrderAmt + orderRefund : total;
      orderNet += netOrderAmt;
      orderRefunds += orderRefund;
      if (isFullyReturned || isPartiallyReturned) returnedOrdersCount++;

      final isOnline = originRaw == 'ONLINE' || o['is_online'] == true;
      if (isOnline) {
        if (!isFullyReturned) onlineCnt++;
        onlineRev += netOrderAmt;
      } else {
        if (!isFullyReturned) offlineCnt++;
        offlineRev += netOrderAmt;
      }

      // Payment methods & collected amount
      final pInfosRaw =
          o['payment_splits'] ?? o['payment_infos'] ?? o['payments'];
      final outstanding = _toDouble(o['remaining_amount']);
      var orderReceived = 0.0;
      var hasCredit = false;
      if (isFullyReturned) {
        fullyReturnedOrdersCount++;
      } else if (isPartiallyReturned) {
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
          final amt = pMap.isNotEmpty
              ? _toDouble(pMap['amount'], total)
              : total;
          final method = normalizePaymentMethod(m);
          if (method != 'On Credit') {
            orderReceived += amt;
          } else {
            hasCredit = true;
          }
          tenders.add((method: method, amount: amt));
        }
      } else {
        final rawMethod =
            (o['payment_method'] ??
                    o['payment_mode'] ??
                    (outstanding > 0 ? 'ON_CREDIT' : 'CASH'))
                .toString();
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
        final totalTenderAmt = tenders.fold<double>(
          0.0,
          (s, t) => s + t.amount,
        );
        final refundToAllocate = settledTotal != null
            ? (totalTenderAmt - netOrderAmt).clamp(0.0, totalTenderAmt)
            : orderRefund;
        for (final t in tenders) {
          final allocatedRefund = (refundToAllocate > 0 && totalTenderAmt > 0)
              ? (refundToAllocate * (t.amount / totalTenderAmt))
              : 0.0;
          final eff = (t.amount - allocatedRefund).clamp(0.0, t.amount);
          final prev = paymentTotals[t.method] ?? (amount: 0.0, count: 0);
          paymentTotals[t.method] = (
            amount: prev.amount + eff,
            count: prev.count + 1,
          );
        }
        if (outstanding > 0 && !hasCredit) {
          final prev = paymentTotals['On Credit'] ?? (amount: 0.0, count: 0);
          paymentTotals['On Credit'] = (
            amount: prev.amount + outstanding,
            count: prev.count + 1,
          );
        }
      }

      if (orderReceived <= 0 && !hasCredit && total > 0) {
        orderReceived = total;
      }
      if (!isFullyReturned) {
        orderCollected += o['paid_amount'] != null
            ? _toDouble(o['paid_amount'])
            : (orderReceived - orderRefund).clamp(0.0, orderReceived);
      }

      // Item-level product, GST, ITC, freight & category aggregation
      final rawItems = _asList(calcInfo['items']).isNotEmpty
          ? _asList(calcInfo['items'])
          : _asList(o['items']);
      var itemLevelReturnedProfit = 0.0;
      for (final it in rawItems) {
        final pid = (it['product_id'] ?? it['inventory_id'] ?? it['id'] ?? '')
            .toString();
        if (pid.isEmpty) continue;
        final prod = productById[pid] ?? const <String, dynamic>{};
        final prodDatas = _asMap(prod['datas']);
        final name =
            (prod['name'] ?? prodDatas['name'] ?? it['name'] ?? 'Product')
                .toString();
        final categories = prod['categories'] is List
            ? (prod['categories'] as List)
            : (prodDatas['categories'] is List
                  ? prodDatas['categories'] as List
                  : const []);
        final cat = categories.isNotEmpty
            ? categories.first.toString()
            : (prod['category'] ?? it['category'] ?? 'General').toString();
        final sku = (prod['sku'] ?? prod['ui_id'] ?? it['sku'] ?? '')
            .toString();
                final rawQtyObj = it['qty'] ?? it['quantity'] ?? it['stocks'];
        final qty = _toDouble(
          rawQtyObj is Map ? (rawQtyObj['ordered'] ?? rawQtyObj['qty']) : rawQtyObj,
          1,
        );
        final mappedRetQty =
            returnedQtyByItem[(it['order_item_id'] ?? '').toString()] ??
            returnedQtyByItem[pid] ??
            0;
        final itemRetQty = _toDouble(
          it['returned_qty'] ?? it['returned_quantity'],
        );
        final retQty = isFullyReturned
            ? qty
            : (itemRetQty > mappedRetQty ? itemRetQty : mappedRetQty).clamp(
                0,
                qty,
              );
        final netQty = isFullyReturned ? 0.0 : (qty - retQty).clamp(0.0, qty);

        final unitSp = _toDouble(
          qty > 0 && it['final_inclusive'] != null
              ? _toDouble(it['final_inclusive']) / qty
              : it['unit_price'] ?? it['sell_price'] ?? it['price'],
          qty > 0
              ? (_toDouble(it['line_total'] ?? it['total_amount']) / qty)
              : 0.0,
        );

        final prodGstRate = _toDouble(
          it['gst_percent'] ??
              it['gst'] ??
              it['gst_rate'] ??
              prod['gst_percent'] ??
              prod['gst_rate'],
        );
        final salesGstRate = orderIsGstRegistered ? prodGstRate : 0.0;
        final lineTax = _toDouble(it['tax_amount'] ?? it['gst_amount']);
        final unitGst = !orderIsGstRegistered
            ? 0.0
            : (lineTax > 0 && qty > 0
                  ? lineTax / qty
                  : (salesGstRate > 0
                        ? unitSp - (unitSp / (1 + salesGstRate / 100))
                        : 0.0));

        final rawBp = _toDouble(
          it['raw_buy_price'] ?? it['buy_price'] ?? prod['buy_price'],
        );
        final costAtSale = _toDouble(it['cost_at_sale'] ?? it['cost_price']);
        var unitCost =
            productPurchaseUnitCostMap[pid] ??
            (costAtSale > 0 ? costAtSale : rawBp);
        if (productPurchaseUnitCostMap[pid] == null &&
            it['cost_includes_gst'] != true &&
            prodGstRate > 0 &&
            rawBp > 0 &&
            (unitCost - rawBp).abs() < 1) {
          unitCost = unitCost * (1 + prodGstRate / 100);
        }

        final unitItc =
            !orderIsGstRegistered || prodGstRate <= 0 || unitCost <= 0
            ? 0.0
            : unitCost - (unitCost / (1 + prodGstRate / 100));
        final batchKey = '$pid|${(it['batch_id'] ?? '').toString().trim()}';
        final unitFreight =
            batchChargeMap[batchKey] ?? productAllocatedChargesMap[pid] ?? 0.0;

        if (retQty > 0) {
          itemLevelReturnedProfit +=
              (unitSp - unitGst - unitCost + unitItc - unitFreight) * retQty;
        }

        if (netQty <= 0) continue;

        final rev = unitSp * netQty;
        soldItemsQty += netQty.toInt();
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
          qty: (prevP?.qty ?? 0) + netQty.toInt(),
          rev: (prevP?.rev ?? 0.0) + rev,
          cost: (prevP?.cost ?? 0.0) + cost,
        );

        final prevC = catAgg[cat] ?? (amount: 0.0, itemsSold: 0);
        catAgg[cat] = (
          amount: prevC.amount + rev,
          itemsSold: prevC.itemsSold + netQty.toInt(),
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
    final backendOfflineAmt = _toDouble(
      salesOverall['total_offline_sales_amount'],
    );
    final backendOfflineCnt = _toInt(salesOverall['total_offline_sales']);
    final backendOnlineAmt = _toDouble(
      salesOverall['total_online_sales_amount'],
    );
    final backendOnlineCnt = _toInt(salesOverall['total_online_sales']);
    final useServiceSales =
        isServiceDashboard &&
        (backendTotalOrders > 0 ||
            backendSalesAmount != 0 ||
            filteredOrders.isEmpty ||
            cleanSupplierFilter.isNotEmpty);

    double round2(double v) =>
        (v.isNaN || v.isInfinite) ? 0.0 : (v * 100).roundToDouble() / 100.0;

    final netRevenue = !useServiceSales && filteredOrders.isNotEmpty
        ? orderNet
        : backendSalesAmount;
    final totalOrders = !useServiceSales && filteredOrders.isNotEmpty
        ? (filteredOrders.length - fullyReturnedOrdersCount).clamp(
            0,
            filteredOrders.length,
          )
        : backendTotalOrders;
    final effectiveCost = useServiceSales
        ? backendCost
        : activeCostWithGst > 0
        ? activeCostWithGst
        : (backendCost > 0
              ? backendCost
              : (netRevenue - backendProfit).clamp(0.0, netRevenue));
    final grossProfit = useServiceSales
        ? (backendSalesAmount - backendCost)
        : (netRevenue > 0 && effectiveCost > 0)
        ? (netRevenue - effectiveCost)
        : (salesOverall['total_profit'] != null
              ? backendProfit
              : (netRevenue - effectiveCost));

    final listPurchaseGst = (grossPurchaseGst - returnedPurchaseGst).clamp(
      0.0,
      grossPurchaseGst,
    );
    final purchaseGstAmount = isGstRegistered
        ? (purchaseOverall['gst_amount'] != null
              ? _toDouble(purchaseOverall['gst_amount'])
              : listPurchaseGst)
        : 0.0;
    final listNetPurchase = (purchaseGrossSpend - purchaseReturns).clamp(
      0.0,
      purchaseGrossSpend,
    );
    final poPurchaseAmt = _toDouble(purchaseOverall['total_purchase_amounts']);
    final totalPurchaseAmt = useServicePurchaseTotals
        ? poPurchaseAmt
        : (listNetPurchase > 0 ? listNetPurchase : poPurchaseAmt);
    final poPurchaseCnt = _toInt(purchaseOverall['total_purchase']);
    final totalPurchaseCount =
        purchaseOverall['total_purchase'] != null && isServiceDashboard
        ? poPurchaseCnt
        : (filteredPurchaseCount > 0 ? filteredPurchaseCount : poPurchaseCnt);
    final poStocks = _toInt(purchaseOverall['total_purchase_stocks']);
    final totalPurchaseStocks = poStocks > 0
        ? poStocks
        : totalPurchaseStocksFromList;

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
    final itcAmount = isGstRegistered && !hasNoSales
        ? (useServiceSales
              ? _toDouble(
                  summary['sold_items_itc'] ?? purchaseGstClaimed,
                )
              : purchaseGstClaimed)
        : 0.0;
    final outputGstAmount = isGstRegistered
        ? (useServiceSales ? _toDouble(summary['output_gst']) : activeSalesGst)
        : 0.0;
    final salesTaxableRevenue = isGstRegistered && !useServiceSales
        ? (netRevenue - outputGstAmount).clamp(0.0, netRevenue)
        : netRevenue;
    final netGstPayable = isGstRegistered
        ? (hasNoSales && outputGstAmount == 0
              ? 0.0
              : (useServiceSales && summary['net_gst_payable'] != null
                    ? (outputGstAmount - itcAmount).clamp(0.0, double.infinity)
                    : (outputGstAmount - itcAmount).clamp(0.0, double.infinity)))
        : 0.0;
    // ITC surplus is only surfaced after sales occur (matches React workflow).
    final itcSurplus = isGstRegistered && !hasNoSales
        ? (itcAmount - outputGstAmount).clamp(0.0, double.infinity)
        : 0.0;

    final netRealizedProfit = useServiceSales
        ? backendProfit
        : (outputGstAmount > 0 || activeTransportCharges > 0 || itcAmount > 0)
        ? (grossProfit - outputGstAmount - activeTransportCharges + itcAmount)
        : (backendProfit != 0.0 ? backendProfit : grossProfit);
    final displayedNetRevenue = isGstRegistered
        ? salesTaxableRevenue
        : netRevenue;
    final grossSales = useServiceSales
        ? _toDouble(salesOverall['gross_revenue'], netRevenue)
        : filteredOrders.isNotEmpty
        ? orderGross
        : _toDouble(salesOverall['gross_revenue'], netRevenue);

    final effectiveOfflineAmt = filteredOrders.isNotEmpty
        ? offlineRev
        : backendOfflineAmt;
    final effectiveOfflineCnt = !useServiceSales && filteredOrders.isNotEmpty
        ? offlineCnt
        : backendOfflineCnt;
    final effectiveOnlineAmt = filteredOrders.isNotEmpty
        ? onlineRev
        : backendOnlineAmt;
    final effectiveOnlineCnt = !useServiceSales && filteredOrders.isNotEmpty
        ? onlineCnt
        : backendOnlineCnt;
    final aov = totalOrders > 0
        ? round2(displayedNetRevenue / totalOrders)
        : 0.0;

    final receivables = round2(
      isServiceDashboard
          ? filteredOrders
                .where((order) {
                  final status = (order['status'] ?? '')
                      .toString()
                      .toUpperCase();
                  return status != 'RETURNED' && status != 'REFUNDED';
                })
                .fold<double>(
                  0,
                  (sum, order) => sum + _toDouble(order['remaining_amount']),
                )
          : _toDouble(customerOverall['total_outstandings']),
    );
    final poOut = _toDouble(purchaseOverall['total_outstanding_amounts']);
    final supOut = _toDouble(supplierOverall['total_outstandings']);
    final purchaseSettlementTotal = _toDouble(
      summary['total_purchase_gross'],
      listNetPurchase > 0 ? listNetPurchase : totalPurchaseAmt,
    );
    final fallbackPaid = _toDouble(
      purchaseOverall['total_paid_amounts'],
      purchasePaidAmt,
    );
    final fallbackOut = (purchaseSettlementTotal - fallbackPaid).clamp(
      0.0,
      purchaseSettlementTotal,
    );
    final payables = round2(
      useServicePurchaseTotals &&
              purchaseCard['outstanding_purchase_amount'] != null
          ? poOut
          : (poOut > 0 ? poOut : (supOut > 0 ? supOut : fallbackOut)),
    );
    final totalCollected = round2(
      useServiceSales && salesOverall['total_received_amount'] != null
          ? _toDouble(salesOverall['total_received_amount'])
          : filteredOrders.isNotEmpty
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
      useServicePurchaseTotals && purchaseOverall['total_paid_amounts'] != null
          ? _toDouble(purchaseOverall['total_paid_amounts'])
          : filteredPurchaseCount > 0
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
      totalReturnsRefunds: round2(
        useServiceSales && summary['total_sales_returns_amount'] != null
            ? _toDouble(summary['total_sales_returns_amount'])
            : orderRefunds,
      ),
      salesTaxableRevenue: round2(salesTaxableRevenue),
      outputGstAmount: round2(outputGstAmount),
      inputTaxCredit: round2(itcAmount),
      netGstPayable: round2(netGstPayable),
      itcSurplus: round2(itcSurplus),
      transportCharges: round2(activeTransportCharges),
      totalCostOfGoods: round2(effectiveCost),
      grossProfit: round2(grossProfit),
      totalPurchaseAmount: round2(
        isGstRegistered && !useServicePurchaseTotals
            ? (totalPurchaseAmt - purchaseGstAmount).clamp(
                0.0,
                totalPurchaseAmt,
              )
            : totalPurchaseAmt,
      ),
      purchaseGrossSpend: round2(
        purchaseOverall['gross_spend'] != null
            ? _toDouble(purchaseOverall['gross_spend'])
            : (purchaseGrossSpend > 0 ? purchaseGrossSpend : totalPurchaseAmt),
      ),
      purchaseTaxableSpend: round2(
        purchaseOverall['taxable_spend'] != null
            ? _toDouble(purchaseOverall['taxable_spend'])
            : (isGstRegistered
                  ? (totalPurchaseAmt - purchaseGstAmount).clamp(
                      0.0,
                      totalPurchaseAmt,
                    )
                  : totalPurchaseAmt),
      ),
      totalPurchaseCount: totalPurchaseCount,
      totalPurchaseStocks: totalPurchaseStocks,
      totalPurchaseReturns: round2(
        purchaseOverall['total_returns'] != null
            ? _toDouble(purchaseOverall['total_returns'])
            : purchaseReturns,
      ),
      totalPurchaseReturnsCount:
          purchaseOverall['returns_count'] != null
              ? _toInt(purchaseOverall['returns_count'])
              : purchaseReturnsCount,
      canceledPurchaseAmount: round2(
        _toDouble(
                  purchaseOverall['canceled_purchase_amount'] ??
                      purchaseOverall['canceled_amount'],
                ) >
                0
            ? _toDouble(
                purchaseOverall['canceled_purchase_amount'] ??
                    purchaseOverall['canceled_amount'],
              )
            : canceledPurchaseAmountFromList,
      ),
      canceledPurchaseCount:
          _toInt(
                purchaseOverall['canceled_purchase_count'] ??
                    purchaseOverall['canceled_count'],
              ) >
              0
          ? _toInt(
              purchaseOverall['canceled_purchase_count'] ??
                  purchaseOverall['canceled_count'],
            )
          : canceledPurchaseCountFromList,
      purchaseInputGst: round2(purchaseGstAmount),
      purchasePaidAmount: effectivePurchasePaid,
      supplierPayables: payables,
      customerReceivables: receivables,
      receivedAmount: totalCollected,
      salesReturnedProfit: round2(
        useServiceSales && summary['returned_profit'] != null
            ? _toDouble(summary['returned_profit'])
            : salesReturnedProfit,
      ),
      partiallyReturnedOrdersCount:
          useServiceSales && summary['partially_returned_orders'] != null
              ? _toInt(summary['partially_returned_orders'])
              : partiallyReturnedOrdersCount,
      fullyReturnedOrdersCount:
          useServiceSales && summary['fully_returned_orders'] != null
              ? _toInt(summary['fully_returned_orders'])
              : fullyReturnedOrdersCount,
      exchangedOrdersCount: _toInt(orderCard['order_exchanges']) > 0
          ? _toInt(orderCard['order_exchanges'])
          : exchangedOrdersCount,
      returnedOrdersCount: _toInt(orderCard['order_returns']) > 0
          ? _toInt(orderCard['order_returns'])
          : returnedOrdersCount,
    );

    int available(Map<String, dynamic> row) => _toInt(
      row['available_qty'],
      _toInt(row['stock_qty']) - _toInt(row['reserved_qty']),
    );
    final lowStock = stock
        .where(
          (row) =>
              available(row) > 0 &&
              available(row) <= _toInt(row['offline_rop']),
        )
        .toList();
    final activeProds = _toInt(inventoryOverall['total_active_products']);
    final nonTracking = _toInt(inventoryOverall['total_non_tracking_products']);
    final inventory = InventoryOverview(
      totalProducts: products.isNotEmpty && isServiceDashboard
          ? products.length
          : activeProds + _toInt(inventoryOverall['total_inactive_product']),
      activeSkus: products.isNotEmpty && isServiceDashboard
          ? products.where((row) => row['is_active'] == true).length
          : activeProds + nonTracking,
      totalStockUnits: stock.isNotEmpty
          ? stock.fold<int>(0, (sum, row) => sum + _toInt(row['stock_qty']))
          : _toInt(inventoryOverall['total_stocks']),
      lowStockCount: stock.isNotEmpty
          ? lowStock.length
          : _toInt(inventoryOverall['total_low_stocks']),
      outOfStockCount: stock.isNotEmpty
          ? stock.where((row) => available(row) <= 0).length
          : _toInt(inventoryOverall['total_no_stocks']),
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
    final rawSalesTrend = useServiceSales
        ? _asList(root['sales_trend'])
        : isServiceDashboard
        ? const <Map<String, dynamic>>[]
        : _asList(trends['sales']).isNotEmpty
        ? _asList(trends['sales'])
        : _asList(dashSales['trend']);
    String trendDate(Map<String, dynamic> row) =>
        (row['_id'] ?? row['date'] ?? '').toString();
    final sortedSalesTrend =
        rawSalesTrend.where((row) => trendDate(row).isNotEmpty).toList()
          ..sort((a, b) => trendDate(a).compareTo(trendDate(b)));
    final trendPoints = sortedSalesTrend.map((t) {
      final rawRev = _toDouble(t['revenue'] ?? t['total_sales_amounts']);
      final cost = _toDouble(t['total_cost']);
      final rawProf = _toDouble(
        t['profit'] ?? t['total_profit'],
        rawRev - cost,
      );
      final scaledRev =
          !useServiceSales &&
              isGstRegistered &&
              netRevenue > 0 &&
              outputGstAmount > 0
          ? (rawRev - (rawRev / netRevenue) * outputGstAmount).clamp(
              0.0,
              rawRev,
            )
          : rawRev;
      final hasAdjustments =
          outputGstAmount > 0 || activeTransportCharges > 0 || itcAmount > 0;
      final scaledProf = !useServiceSales && hasAdjustments
          ? (grossProfit != 0
                ? (rawProf / grossProfit) * netRealizedProfit
                : rawProf -
                      (rawRev > 0 && netRevenue > 0
                          ? (rawRev / netRevenue) *
                                (outputGstAmount +
                                    activeTransportCharges -
                                    itcAmount)
                          : 0.0))
          : rawProf;
      return TrendPoint(
        label: _formatTrendLabel(trendDate(t)),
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

    // Payment breakdown: prefer backend summary/salesOverall breakdown when
    // using Analytics Service totals (matches React AnalyticDashboard.tsx).
    final backendBreakdown = _asList(summary['payment_breakdown']).isNotEmpty
        ? _asList(summary['payment_breakdown'])
        : _asList(salesOverall['payment_breakdown']);
    if (useServiceSales && backendBreakdown.isNotEmpty) {
      paymentTotals.clear();
      for (final item in backendBreakdown) {
        final method = normalizePaymentMethod(
          (item['name'] ?? item['_id'] ?? '').toString(),
        );
        final amt = _toDouble(item['amount'] ?? item['value']);
        final cnt = _toInt(item['count']);
        final prev = paymentTotals[method] ?? (amount: 0.0, count: 0);
        paymentTotals[method] = (
          amount: prev.amount + amt,
          count: prev.count + cnt,
        );
      }
    } else if (paymentTotals.isEmpty && backendBreakdown.isNotEmpty) {
      for (final item in backendBreakdown) {
        final method = normalizePaymentMethod(
          (item['name'] ?? item['_id'] ?? '').toString(),
        );
        final amt = _toDouble(item['amount'] ?? item['value']);
        final cnt = _toInt(item['count']);
        final prev = paymentTotals[method] ?? (amount: 0.0, count: 0);
        paymentTotals[method] = (
          amount: prev.amount + amt,
          count: prev.count + cnt,
        );
      }
    }
    final totalPaymentAmt = paymentTotals.values.fold<double>(
      0.0,
      (s, e) => s + e.amount,
    );
    final paymentBreakdown =
        paymentTotals.entries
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
    if (!useServiceSales && prodAgg.isNotEmpty) {
      topProducts =
          prodAgg.entries.map((e) {
            final v = e.value;
            final profitVal = round2(v.rev - v.cost);
            final margin = v.rev > 0 ? (profitVal / v.rev) * 100 : 0.0;
            final prod = productById[e.key] ?? const <String, dynamic>{};
            return TopProductItem(
              id: e.key,
              name: v.name,
              category: v.category,
              sku: v.sku,
              unitsSold: v.qty,
              unit: (prod['unit'] ?? '').toString(),
              revenue: v.rev,
              profit: profitVal,
              profitMargin: double.parse(margin.toStringAsFixed(1)),
            );
          }).toList()..sort((a, b) {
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
      topProducts =
          rawTopProds
              .map((p) {
                final pid = (p['product_id'] ?? p['id'] ?? '').toString();
                final prod = productById[pid] ?? const <String, dynamic>{};
                final prodDatas = _asMap(prod['datas']);
                final categories = prod['categories'] is List
                    ? (prod['categories'] as List)
                    : (prodDatas['categories'] is List
                          ? prodDatas['categories'] as List
                          : const []);
                final cat = categories.isNotEmpty
                    ? categories.first.toString()
                    : (p['category'] ?? prod['category'] ?? 'General')
                          .toString();
                final rev = _toDouble(
                  p['revenue'] ??
                      p['total_sales_amounts'] ??
                      p['total_revenue'],
                );
                final units = _toInt(
                  p['qty_sold'] ?? p['total_sales_stocks'] ?? p['total_qty'],
                  rev > 0 ? 1 : 0,
                );
                final prof = _toDouble(p['profit'] ?? p['total_profit']);
                final margin = rev > 0 ? (prof / rev) * 100 : 0.0;
                return TopProductItem(
                  id: pid,
                  name: (prod['name'] ?? p['product_name'] ?? p['name'] ?? pid)
                      .toString(),
                  category: cat,
                  sku: (prod['sku'] ?? prod['ui_id'] ?? p['sku'] ?? '')
                      .toString(),
                  unitsSold: units,
                  unit: (p['unit'] ?? prod['unit'] ?? '').toString(),
                  revenue: rev,
                  profit: round2(prof),
                  profitMargin: double.parse(margin.toStringAsFixed(1)),
                );
              })
              .where((product) => product.revenue > 0 || product.unitsSold > 0)
              .toList()
            ..sort((a, b) {
              final qty = b.unitsSold.compareTo(a.unitsSold);
              return qty != 0 ? qty : b.revenue.compareTo(a.revenue);
            });
    }

    // Category breakdown
    if (useServiceSales &&
        (topProducts.isNotEmpty || cleanSupplierFilter.isNotEmpty)) {
      catAgg.clear();
    }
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
    final categorySales = catAgg.entries.where((e) => e.value.amount > 0).map((
      e,
    ) {
      final pct = totalCatAmt > 0 ? (e.value.amount / totalCatAmt) * 100 : 0.0;
      return CategorySalesItem(
        categoryName: e.key,
        amount: e.value.amount,
        percentage: double.parse(pct.toStringAsFixed(1)),
        itemsSold: e.value.itemsSold,
      );
    }).toList()..sort((a, b) => b.amount.compareTo(a.amount));

    // Top customers
    final rawTopCusts = _asList(top['top_customers']).isNotEmpty
        ? _asList(top['top_customers'])
        : _asList(dashCustomer['top_customers']);
    final topCustomers = rawTopCusts.map((c) {
      return TopCustomerItem(
        id: (c['customer_id'] ?? c['id'] ?? '').toString(),
        name:
            (c['customer_name'] ?? c['name'] ?? c['customer_id'] ?? 'Customer')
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
    final topSuppliers = rawTopSupps
        .map((s) {
          final sid = (s['supplier_id'] ?? s['id'] ?? '').toString();
          return TopSupplierItem(
            id: sid,
            name:
                supplierNameById[sid] ??
                (s['supplier_name'] ?? s['name'] ?? sid).toString(),
            contactPerson: (s['contact_person'] ?? s['mobile_number'] ?? '')
                .toString(),
            purchasesCount: _toInt(s['purchase_count'] ?? s['total_purchases']),
            totalVolume: _toDouble(
              s['total_purchase_amount'] ??
                  s['total_purchase_amounts'] ??
                  s['total_cleared_amounts'],
            ),
            pendingDues: _toDouble(
              s['outstanding_amount'] ?? s['total_outstandings'],
            ),
          );
        })
        .where(
          (s) =>
              (cleanSupplierFilter.isEmpty || s.id == cleanSupplierFilter) &&
              (s.totalVolume > 0 || s.purchasesCount > 0 || s.pendingDues > 0),
        )
        .toList();

    // Low stock items
    final rawLowStock = stock.isNotEmpty
        ? lowStock
        : _asList(inventorySection['low_stock']).isNotEmpty
        ? _asList(inventorySection['low_stock'])
        : _asList(dashInventory['low_stock']);
    final lowStockItems = rawLowStock.map((l) {
      final pid = (l['product_id'] ?? l['id'] ?? '').toString();
      final prod = productById[pid] ?? const <String, dynamic>{};
      final prodDatas = _asMap(prod['datas']);
      final categories = prod['categories'] is List
          ? (prod['categories'] as List)
          : (prodDatas['categories'] is List
                ? prodDatas['categories'] as List
                : const []);
      return LowStockItem(
        id: pid,
        name: (prod['name'] ?? l['product_name'] ?? l['name'] ?? pid)
            .toString(),
        category: categories.isNotEmpty
            ? categories.first.toString()
            : (l['category'] ?? prod['category'] ?? 'General').toString(),
        currentStock: _toInt(
          l['available_qty'] ??
              l['stocks'] ??
              l['current_stock'] ??
              l['low_stocks'],
        ),
        reorderLevel: _toInt(
          l['offline_rop'] ?? l['low_stock_threshold'] ?? l['reorder_level'],
          10,
        ),
        unit: (prod['unit'] ?? l['unit'] ?? 'pcs').toString(),
        supplierName: (l['supplier_name'] ?? '').toString(),
      );
    }).toList();

    // Recent sales & purchases
    final sortedOrders = [...filteredOrders]
      ..sort((a, b) {
        final da =
            DateTime.tryParse((a['created_at'] ?? '').toString()) ??
            DateTime(1970);
        final db =
            DateTime.tryParse((b['created_at'] ?? '').toString()) ??
            DateTime(1970);
        return db.compareTo(da);
      });
    final recentSales = sortedOrders.take(8).map((o) {
      final calcInfo = _asMap(o['calculation_infos']);
      final customerInfo = _asMap(o['customer_infos']);
      final dt = DateTime.tryParse(
        (o['created_at'] ?? o['date'] ?? '').toString(),
      );
      final items = _asList(o['items']);
      final rawMethod = (o['payment_method'] ?? o['payment_mode'] ?? '')
          .toString();
      return RecentSaleItem(
        invoiceNo: (o['ui_id'] ?? o['invoice_no'] ?? o['id'] ?? '').toString(),
        customerName:
            (customerInfo['name'] ?? o['customer_name'] ?? 'Walk-in Customer')
                .toString(),
        itemsCount: items.isNotEmpty
            ? items.length
            : _toInt(o['items_count'], 1),
        amount: _toDouble(
          o['grand_total'] ??
              calcInfo['grand_total'] ??
              o['total_amount'] ??
              o['total'],
        ),
        paymentMethod: normalizePaymentMethod(rawMethod),
        timeAgo: _formatTimeAgo(dt, clock),
        status: (o['status'] ?? 'COMPLETED').toString(),
      );
    }).toList();

    final sortedPurchases = filteredPurchases
      ..sort((a, b) {
        final da =
            DateTime.tryParse(
              (a['created_at'] ?? a['purchase_date'] ?? '').toString(),
            ) ??
            DateTime(1970);
        final db =
            DateTime.tryParse(
              (b['created_at'] ?? b['purchase_date'] ?? '').toString(),
            ) ??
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
        supplierName:
            supplierNameById[sid] ??
            (supplierInfo['name'] ?? p['supplier_name'] ?? 'Supplier')
                .toString(),
        itemsCount: items.isNotEmpty
            ? items.length
            : _toInt(p['total_items'], 1),
        amount: _toDouble(
          calcInfo['grand_total'] ?? p['total_amount'] ?? p['total'],
        ),
        date: parsedDate != null
            ? DateFormat('dd MMM yyyy').format(parsedDate)
            : rawDate,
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
      selectedSupplierId: cleanSupplierFilter.isEmpty
          ? null
          : cleanSupplierFilter,
      customStartDate: customStart,
      customEndDate: customEnd,
    );
  }
}
