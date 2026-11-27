import 'dart:convert';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../billing/data/models/cart_item_model.dart';
import '../../../billing/data/models/customer_model.dart' as billing;
import '../../../billing/data/models/payment_split_model.dart';
import '../models/sale_record_model.dart';

/// Bidirectional DTO mapper translating between FastAPI `Hyperlocal-Order-Service`
/// (`/orders`, `/cart`, `/returns`, `/exchanges`) and Flutter billing/sales models.
class OrderDtoMapper {
  OrderDtoMapper._();

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {}
    }
    return const {};
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim());
  }

  static String? _str(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }

  static DateTime _parseDate(dynamic value) {
    if (value is DateTime) return value;
    if (value == null) return DateTime.now();
    var s = value.toString().trim().replaceAll(' ', 'T');
    if (s.isEmpty) return DateTime.now();
    if (s.contains('T') &&
        !s.endsWith('Z') &&
        !s.contains('+') &&
        !RegExp(r'\d-\d{2}:\d{2}$').hasMatch(s)) {
      final utcParsed = DateTime.tryParse('${s}Z');
      if (utcParsed != null) return utcParsed.toLocal();
    }
    return DateTime.tryParse(s)?.toLocal() ?? DateTime.now();
  }

  static String _normalizeStatusLabel(String? raw) {
    switch (raw?.trim().toUpperCase()) {
      case 'PENDING':
        return 'Pending';
      case 'ACCEPTED':
        return 'Accepted';
      case 'OUT_FOR_DELIVERY':
        return 'Out for Delivery';
      case 'DELIVERED':
        return 'Delivered';
      case 'CANCELED':
      case 'CANCELLED':
        return 'Cancelled';
      case 'CONFIRMED':
        return 'Confirmed';
      case 'REFUNDED':
        return 'Refunded';
      case 'EXCHANGED':
        return 'Exchanged';
      case 'RETURNED':
        return 'Returned';
      default:
        return 'Completed';
    }
  }

  static Map<String, double> extractPaymentMap(dynamic source) {
    final map = <String, double>{};
    if (source == null) return map;
    if (source is Map) {
      for (final entry in source.entries) {
        final key = entry.key.toString().trim().toUpperCase();
        final val = entry.value is Map
            ? _toDouble(_asMap(entry.value)['amount'] ?? _asMap(entry.value)['value'])
            : _toDouble(entry.value);
        if (key.isNotEmpty && val != null && val > 0) {
          map[key] = (map[key] ?? 0.0) + val;
        }
      }
      return map;
    }
    if (source is List) {
      for (final item in source) {
        if (item is Map) {
          final m = _asMap(item);
          final mode = _str(m['method'] ?? m['mode'] ?? m['type'] ?? m['payment_method'])
              ?.toUpperCase();
          final amt = _toDouble(m['amount'] ?? m['value']);
          if (mode != null && amt != null && amt > 0) {
            map[mode] = (map[mode] ?? 0.0) + amt;
          }
        }
      }
    }
    return map;
  }

  static SaleRecordModel fromBackendJson(
    Map<String, dynamic> json, {
    billing.CustomerModel? fallbackCustomer,
  }) {
    final calc = _asMap(json['calculation_infos']);
    final itemInfos = _asMap(json['item_infos']);
    final additional = _asMap(json['additional_infos']);
    final paymentMap = extractPaymentMap(
      json['payment_infos'] ?? json['payments'],
    );

    final snapshotItems = (additional['items_snapshot'] as List?)
            ?.whereType<Map>()
            .map((m) => _asMap(m))
            .toList() ??
        const <Map<String, dynamic>>[];

    final rawItems = (json['items'] ??
            calc['items'] ??
            itemInfos['items'] ??
            const []) as List?;
    final calcItems = (calc['items'] as List?)
            ?.whereType<Map>()
            .map((m) => _asMap(m))
            .toList() ??
        const <Map<String, dynamic>>[];

    final items = (rawItems ?? const []).whereType<Map>().map((raw) {
      final m = _asMap(raw);
      final prodId = _str(m['product_id'] ?? m['inventory_id']) ?? '';
      final variantId = _str(m['variant_id'] ?? _asMap(m['variant_infos'])['id']);

      final matchedSnap = snapshotItems.cast<Map<String, dynamic>?>().firstWhere(
            (s) =>
                s != null &&
                (_str(s['inventoryId'] ?? s['product_id']) == prodId) &&
                (_str(s['variantId'] ?? s['variant_id']) == variantId),
            orElse: () => null,
          );
      final matchedCalc = calcItems.cast<Map<String, dynamic>?>().firstWhere(
            (c) =>
                c != null &&
                (_str(c['product_id'] ?? c['inventory_id']) == prodId) &&
                (_str(c['variant_id']) == variantId),
            orElse: () => null,
          );

      final qty = _toDouble(
            m['quantity'] ?? m['qty'] ?? matchedCalc?['qty'] ?? matchedSnap?['qty'],
          ) ??
          1.0;
      final unitPrice = _toDouble(
            m['unit_price'] ??
                m['sell_price'] ??
                m['price'] ??
                matchedCalc?['price'] ??
                matchedSnap?['sellingPrice'] ??
                matchedSnap?['price'],
          ) ??
          0.0;
      final finalIncl = _toDouble(
            m['final_inclusive'] ??
                matchedCalc?['final_inclusive'] ??
                m['total_amount'],
          ) ??
          (unitPrice * qty);
      final gstRate = _toDouble(
            m['gst_rate'] ?? m['gst'] ?? matchedCalc?['gst_rate'],
          ) ??
          18.0;
      final taxable = _toDouble(
            m['taxable_value'] ??
                m['taxable_amount'] ??
                matchedCalc?['taxable_value'],
          ) ??
          (gstRate > 0 ? finalIncl / (1 + gstRate / 100) : finalIncl);
      final gstAmt = _toDouble(
            m['gst_amount'] ?? matchedCalc?['gst_amount'],
          ) ??
          (finalIncl - taxable);
      final discountAmt = _toDouble(
            m['discount_amount'] ??
                ((_toDouble(matchedCalc?['product_discount_amount']) ?? 0.0) +
                    (_toDouble(matchedCalc?['line_discount_amount']) ?? 0.0) +
                    (_toDouble(matchedCalc?['bill_discount_share']) ?? 0.0)),
          ) ??
          0.0;

      final batchInfos = _asMap(m['batch_infos'] ?? m['batch_info']);
      final variantInfos = _asMap(m['variant_infos'] ?? m['variant_info']);

      final rawSerials = m['serialno_infos'] ??
          m['serialno_info'] ??
          m['serial_numbers'];
      final serials = <String>[];
      final serialIds = <String, String>{};
      if (rawSerials is List) {
        for (final s in rawSerials) {
          if (s is String && s.trim().isNotEmpty) {
            serials.add(s.trim());
          } else if (s is Map) {
            final sm = _asMap(s);
            final name = _str(sm['name'] ?? sm['serial_number'] ?? sm['serialno']);
            if (name != null) {
              serials.add(name);
              final sid = _str(sm['id'] ?? sm['_id'] ?? sm['serialno_id']);
              if (sid != null && sid.isNotEmpty && !sid.startsWith('ser-')) {
                serialIds[name] = sid;
              }
            }
          }
        }
      }

      final expRaw = m['expiry_date'] ??
          batchInfos['expiry_date'] ??
          batchInfos['exp_date'] ??
          matchedCalc?['expiry_date'] ??
          matchedSnap?['expiryDate'];

      return SaleItemModel(
        id: _str(m['id'] ?? m['order_item_id']) ?? '',
        productId: prodId,
        name: _str(m['name'] ?? matchedCalc?['name'] ?? matchedSnap?['name']) ??
            'Item',
        barcode: _str(m['barcode'] ?? m['sku']) ?? '',
        quantity: qty,
        returnedQuantity: _toDouble(m['returned_quantity'] ?? m['returned_qty']) ?? 0.0,
        unitPrice: unitPrice,
        mrp: _toDouble(m['mrp'] ?? matchedCalc?['mrp'] ?? matchedSnap?['mrp']),
        discountAmount: discountAmt,
        finalInclusive: finalIncl,
        taxableValue: taxable,
        gstRate: gstRate,
        gstAmount: gstAmt,
        variantId: variantId,
        variantName: _str(
          m['variant_name'] ??
              variantInfos['variant_name'] ??
              variantInfos['name'],
        ),
        batchId: _str(m['batch_id'] ?? batchInfos['id'] ?? matchedSnap?['batchId']),
        batchName: _str(
          m['batch_name'] ??
              m['batch_number'] ??
              batchInfos['name'] ??
              batchInfos['batch_name'] ??
              matchedCalc?['batch_name'] ??
              matchedSnap?['batchName'],
        ),
        expiryDate: expRaw != null ? _parseDate(expRaw) : null,
        serialNumbers: serials,
        serialIds: serialIds,
        unit: _str(m['entered_unit'] ?? m['unit'] ?? matchedCalc?['unit']) ??
            'pcs',
        hsnCode: _str(
              m['hsn_code'] ??
                  m['hsn'] ??
                  matchedCalc?['hsn_code'] ??
                  matchedSnap?['hsnCode'],
            ) ??
            '',
        status: _str(m['status']),
      );
    }).toList();

    final payable = _toDouble(
          json['total_sellprice'] ??
              calc['total'] ??
              calc['grand_total'] ??
              calc['payable'] ??
              itemInfos['total_order_amount'] ??
              json['total_amount'],
        ) ??
        items.fold<double>(0.0, (s, i) => s + i.finalInclusive);

    final rawTaxGroups = (calc['tax_groups'] as List?) ?? const [];
    final taxGroups = rawTaxGroups.whereType<Map>().map((raw) {
      final t = _asMap(raw);
      final rate = _toDouble(t['rate']) ?? 0.0;
      final taxable = _toDouble(t['taxable']) ?? 0.0;
      final gst = _toDouble(t['gst_amount'] ?? t['gstAmount']) ?? 0.0;
      return TaxGroupBreakdown(
        rate: rate,
        taxable: taxable,
        gstAmount: gst,
        cgst: _toDouble(t['cgst']) ?? gst / 2,
        sgst: _toDouble(t['sgst']) ?? gst / 2,
      );
    }).toList();

    final totals = BillTotals(
      baseSubtotal: _toDouble(calc['base_subtotal']) ?? payable,
      subtotal: _toDouble(calc['subtotal']) ?? payable,
      productDiscountTotal: _toDouble(calc['product_discount_total']) ?? 0.0,
      lineDiscountTotal: _toDouble(calc['line_discount_total']) ?? 0.0,
      billDiscountTotal: _toDouble(calc['bill_discount_total']) ?? 0.0,
      totalDiscountGiven: _toDouble(calc['total_discount_given']) ?? 0.0,
      totalTaxable: _toDouble(calc['taxable_amount']) ?? payable,
      totalGst: _toDouble(calc['gst_amount']) ?? 0.0,
      gross: _toDouble(calc['gross']) ?? payable,
      roundOff: _toDouble(calc['round_off']) ?? 0.0,
      payable: payable,
      totalMrp: _toDouble(calc['total_mrp']) ?? payable,
      totalSavings: _toDouble(calc['customer_savings']) ?? 0.0,
      totalQty: _toDouble(calc['total_quantity'] ?? json['total_quantity']) ??
          items.fold<double>(0.0, (s, i) => s + i.quantity),
      taxGroups: taxGroups,
    );

    final custInfos = _asMap(json['customer_infos'] ?? json['customer']);
    billing.CustomerModel? customer;
    if (custInfos.isNotEmpty) {
      customer = billing.CustomerModel.fromJson(custInfos);
    } else if (_str(additional['customer_name'] ?? json['customer_name']) != null) {
      final custName =
          _str(additional['customer_name'] ?? json['customer_name'])!;
      customer = billing.CustomerModel(
        id: _str(json['customer_id']) ?? 'walk-in',
        name: custName,
        phone: _str(additional['customer_phone'] ?? json['phone']) ?? '',
        isWalkIn: custName.toLowerCase().contains('walk-in') ||
            (_str(json['customer_id']) ?? '').isEmpty,
      );
    } else {
      customer = fallbackCustomer;
    }

    final returns = <SaleReturnRecordModel>[];
    final rawReturns = (json['returns'] as List?) ?? const [];
    for (final raw in rawReturns.whereType<Map>()) {
      final r = _asMap(raw);
      final rPay = extractPaymentMap(r['payment_infos']);
      final rItems = (r['items'] as List?) ?? const [];
      final itemNames = rItems
          .whereType<Map>()
          .map((im) => _str(_asMap(im)['name'] ?? _asMap(im)['product_name']))
          .whereType<String>()
          .toList();
      final totalRet = _toDouble(r['total_return_cost'] ?? r['total_cost']) ??
          rPay.values.fold<double>(0.0, (s, v) => s + v);
      final isExch = _str(r['type'])?.toUpperCase() == 'EXCHANGE';
      double creditPaid = 0.0;
      double nonCreditPaid = 0.0;
      for (final e in rPay.entries) {
        if (e.key.toUpperCase().contains('CREDIT')) {
          creditPaid += e.value;
        } else {
          nonCreditPaid += e.value;
        }
      }
      returns.add(
        SaleReturnRecordModel(
          id: _str(r['id']) ?? '',
          returnUiId: _str(r['ui_id']) ?? '',
          date: _parseDate(r['created_at'] ?? r['date']),
          mode: isExch ? 'exchange' : 'refund',
          amount: totalRet,
          replacementAmount: _toDouble(r['total_replacement_amount']) ?? 0.0,
          creditAddedAmount: isExch ? creditPaid : 0.0,
          nonCreditPaidAmount: isExch ? nonCreditPaid : 0.0,
          paymentMode: rPay.isNotEmpty ? rPay.keys.first : 'CASH',
          reason: _str(r['reason']) ?? '',
          returnedItemNames: itemNames,
        ),
      );
    }

    final rawExchanges = (json['exchanges'] as List?) ?? const [];
    for (final raw in rawExchanges.whereType<Map>()) {
      final ex = _asMap(raw);
      final exPay = extractPaymentMap(ex['payment_infos']);

      double repVal = _toDouble(ex['total_replacement_amount']) ?? 0.0;
      final repItems =
          (ex['replaced_items'] ?? ex['replacement_items']) as List? ?? const [];
      if (repVal == 0.0 && repItems.isNotEmpty) {
        for (final rm in repItems.whereType<Map>()) {
          final m = _asMap(rm);
          final q = _toDouble(m['entered_qty'] ?? m['quantity']) ?? 1.0;
          repVal += _toDouble(m['total_amount']) ??
              ((_toDouble(m['sell_price']) ?? 0.0) * q);
        }
      }

      double retVal = _toDouble(ex['total_exchanged_amount']) ?? 0.0;
      final hasExplicitRetVal = retVal > 0.0;
      final retItems =
          (ex['items'] ?? ex['exchange_items'] ?? ex['returned_items']) as List? ??
              const [];
      final itemNames = <String>[];
      for (final rm in retItems.whereType<Map>()) {
        final m = _asMap(rm);
        final nm = _str(m['name'] ?? m['product_name']);
        if (nm != null) itemNames.add(nm);
        if (!hasExplicitRetVal) {
          final q = _toDouble(m['quantity']) ?? 1.0;
          retVal += _toDouble(m['exchange_amount'] ?? m['total_amount']) ??
              ((_toDouble(m['sell_price']) ?? 0.0) * q);
        }
      }

      double creditPaid = 0.0;
      double nonCreditPaid = 0.0;
      for (final e in exPay.entries) {
        if (e.key.toUpperCase().contains('CREDIT')) {
          creditPaid += e.value;
        } else {
          nonCreditPaid += e.value;
        }
      }

      returns.add(
        SaleReturnRecordModel(
          id: _str(ex['id']) ?? '',
          returnUiId: _str(ex['ui_id']) ?? '',
          date: _parseDate(ex['created_at'] ?? ex['date']),
          mode: 'exchange',
          amount: retVal,
          replacementAmount: repVal,
          creditAddedAmount: creditPaid,
          nonCreditPaidAmount: nonCreditPaid,
          paymentMode: exPay.isNotEmpty ? exPay.keys.first : 'CASH',
          reason: _str(ex['reason']) ?? '',
          returnedItemNames: itemNames,
        ),
      );
    }

    return SaleRecordModel(
      id: _str(json['id'] ?? json['order_id']) ?? '',
      uiId: _str(json['ui_id'] ?? json['invoice_no']) ?? '',
      date: _parseDate(json['created_at'] ?? json['date']),
      status: _normalizeStatusLabel(_str(json['status'])),
      origin: (_str(json['origin'] ?? json['order_origin']) ?? 'OFFLINE')
          .toUpperCase(),
      billingType: (_str(
                json['billing_type'] ??
                    additional['billing_type'] ??
                    calc['billing_type'],
              ) ??
              'BILL')
          .toUpperCase(),
      customer: customer,
      items: items,
      calculationInfos: totals,
      paymentInfos: paymentMap,
      returns: returns,
      additionalInfos: additional,
    );
  }

  static Map<String, dynamic> toCartReservePayload({
    required String sessionId,
    required String shopId,
    required CartItemModel item,
  }) {
    final cleanSerials =
        item.serialNumbers.where((s) => s.trim().isNotEmpty).toList();
    if (item.isSerialTracked && cleanSerials.length != item.qty.round()) {
      throw ArgumentError(
        'Selected serial count (${cleanSerials.length}) must match requested quantity (${item.qty.round()}) for ${item.name}.',
      );
    }
    final serials = cleanSerials.map((s) {
      final sn = s.trim();
      final realId = item.serialIds[sn]?.trim() ?? '';
      if (item.isSerialTracked && (realId.isEmpty || realId.startsWith('ser-'))) {
        throw ArgumentError(
          'Missing valid backend serial ID for serial "$sn" on ${item.name}.',
        );
      }
      return <String, dynamic>{
        if (realId.isNotEmpty && !realId.startsWith('ser-')) 'id': realId,
        'name': sn,
      };
    }).toList();
    return <String, dynamic>{
      'session_id': sessionId,
      'shop_id': shopId,
      'product_id': item.inventoryId,
      if (item.variantId != null && item.variantId!.isNotEmpty)
        'variant_id': item.variantId,
      if (item.batchId != null && item.batchId!.isNotEmpty)
        'batch_id': item.batchId,
      if (serials.isNotEmpty) 'serialno_infos': serials,
      'qty': item.qty,
      if (item.unit.trim().isNotEmpty) 'unit': item.unit.trim(),
    };
  }

  static Map<String, dynamic> toCartRemovePayload({
    required String sessionId,
    required CartItemModel item,
  }) {
    return <String, dynamic>{
      'session_id': sessionId,
      'product_id': item.inventoryId,
      if (item.variantId != null && item.variantId!.isNotEmpty)
        'variant_id': item.variantId,
      if (item.batchId != null && item.batchId!.isNotEmpty)
        'batch_id': item.batchId,
    };
  }

  static Map<String, dynamic> toCreateOrderPayload({
    required String shopId,
    required String sessionId,
    required List<CartItemModel> items,
    required BillTotals billTotals,
    required List<PaymentSplitModel> payments,
    billing.CustomerModel? customer,
    String billingType = 'BILL',
    bool includeGst = true,
  }) {
    final paymentMap = <String, double>{};
    for (final p in payments) {
      if (p.amount <= 0) continue;
      final key = p.mode.apiKey;
      paymentMap[key] = (paymentMap[key] ?? 0.0) + p.amount;
    }

    final isInvoice = billingType.toUpperCase() == 'INVOICE';
    final calcLines = billTotals.lines.map((l) {
      final orig = items.cast<CartItemModel?>().firstWhere(
            (fi) =>
                fi != null &&
                (fi.inventoryId == l.inventoryId || fi.id == l.id),
            orElse: () => null,
          );
      return <String, dynamic>{
        'product_id': l.inventoryId,
        if (orig?.variantId != null && orig!.variantId!.isNotEmpty)
          'variant_id': orig.variantId,
        if (orig?.batchId != null && orig!.batchId!.isNotEmpty)
          'batch_id': orig.batchId,
        if (orig?.batchNumber != null && orig!.batchNumber!.isNotEmpty)
          'batch_number': orig.batchNumber,
        if (orig?.batchNumber != null && orig!.batchNumber!.isNotEmpty)
          'batch_name': orig.batchNumber,
        if (orig?.expiryDate != null)
          'expiry_date': orig!.expiryDate!.toIso8601String(),
        if (orig != null && orig.hsnCode.isNotEmpty) 'hsn_code': orig.hsnCode,
        'name': l.name,
        'qty': l.qty,
        'unit': orig?.unit ?? 'pcs',
        'entered_unit': orig?.unit ?? 'pcs',
        'entered_qty': orig?.qty ?? l.qty,
        'price': l.sellingPrice,
        if (l.mrp != null) 'mrp': l.mrp,
        'product_discount_amount': l.productDiscountAmount,
        'line_discount_mode': l.lineDiscountMode == DiscountMode.percentage
            ? '%'
            : '₹',
        'line_discount_value': l.lineDiscountValue,
        'line_discount_amount': l.lineDiscountAmount,
        'bill_discount_share': l.billDiscountShare,
        'final_inclusive': l.finalInclusive,
        'taxable_value': l.taxableValue,
        'gst_rate': l.gstRate,
        'gst_amount': l.gstAmount,
        'cgst': l.cgst,
        'sgst': l.sgst,
        'cost_at_sale': l.costPrice ?? 0.0,
      };
    }).toList();

    final custName =
        (customer != null && customer.name.trim().isNotEmpty)
            ? customer.name.trim()
            : 'Walk-in Customer';
    final custPhone = customer?.phone ?? '';

    return <String, dynamic>{
      'shop_id': shopId,
      'session_id': sessionId,
      'customer_id':
          (customer != null && !customer.isWalkIn) ? customer.id : '',
      'status': 'COMPLETED',
      'origin': 'OFFLINE',
      'type': 'IN-STORE',
      'billing_type': isInvoice ? 'INVOICE' : 'BILL',
      'calculation_infos': {
        'base_subtotal': billTotals.baseSubtotal,
        'subtotal': billTotals.subtotal,
        'product_discount_total': billTotals.productDiscountTotal,
        'line_discount_total': billTotals.lineDiscountTotal,
        'bill_discount_total': billTotals.billDiscountTotal,
        'total_discount_given': billTotals.totalDiscountGiven,
        'taxable_amount': billTotals.totalTaxable,
        'gst_amount': billTotals.totalGst,
        'gross': billTotals.gross,
        'round_off': billTotals.roundOff,
        'total': billTotals.payable,
        'grand_total': billTotals.payable,
        'total_sellprice': billTotals.payable,
        'total_mrp': billTotals.totalMrp,
        'customer_savings': billTotals.totalSavings,
        'tax_groups': billTotals.taxGroups.map((tg) => tg.toJson()).toList(),
        'include_gst': includeGst,
        'billing_type': isInvoice ? 'INVOICE' : 'BILL',
        'is_invoice': isInvoice,
        'total_quantity': billTotals.totalQty,
        'total_items': billTotals.lines.length,
        'items': calcLines,
      },
      'charges_infos': <String, dynamic>{},
      'payment_infos': paymentMap,
      'additional_infos': {
        'customer_name': custName,
        'customer_phone': custPhone,
        'billing_type': isInvoice ? 'INVOICE' : 'BILL',
        'is_invoice': isInvoice,
        'items_snapshot': items
            .map(
              (fi) => {
                'inventoryId': fi.inventoryId,
                'variantId': fi.variantId,
                'name': fi.name,
                'batchId': fi.batchId,
                'batchName': fi.batchNumber,
                'batchNumber': fi.batchNumber,
                'expiryDate': fi.expiryDate?.toIso8601String(),
                'hsnCode': fi.hsnCode,
                'mrp': fi.mrp,
                'qty': fi.qty,
                'sellingPrice': fi.price,
                'price': fi.price,
              },
            )
            .toList(),
      },
    };
  }
}
