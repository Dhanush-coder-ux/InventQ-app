import 'dart:convert';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../billing/data/models/customer_model.dart' as billing;
import '../models/sale_record_model.dart';

/// DTO mapper translating Order Service responses to Flutter sales models.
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

  static final DateTime _unknownDate = DateTime.fromMillisecondsSinceEpoch(0);

  static DateTime _parseDate(dynamic value) {
    if (value is DateTime) return value;
    if (value == null) return _unknownDate;
    var s = value.toString().trim().replaceAll(' ', 'T');
    if (s.isEmpty) return _unknownDate;
    if (s.contains('T') &&
        !s.endsWith('Z') &&
        !s.contains('+') &&
        !RegExp(r'\d-\d{2}:\d{2}$').hasMatch(s)) {
      final utcParsed = DateTime.tryParse('${s}Z');
      if (utcParsed != null) return utcParsed.toLocal();
    }
    return DateTime.tryParse(s)?.toLocal() ?? _unknownDate;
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
      case 'PARTIALLY_RETURNED':
        return 'Partially Returned';
      case 'RETURN_REQUESTED':
        return 'Return Requested';
      case 'EXCHANGE_REQUESTED':
        return 'Exchange Requested';
      case 'REFUNDED':
        return 'Refunded';
      case 'EXCHANGED':
        return 'Exchanged';
      case 'RETURNED':
        return 'Returned';
      case 'COMPLETED':
      case null:
        return 'Completed';
      default:
        return raw!;
    }
  }

  static ({Map<String, dynamic> info, String? id, String? name})
  _customerFields(Map<String, dynamic> order) {
    final info = {
      ..._asMap(order['customer']),
      ..._asMap(order['customer_infos']),
    };
    final additional = _asMap(order['additional_infos']);
    final rawId = _str(
      order['customer_id'] ?? info['id'] ?? info['customer_id'],
    );
    final id = switch (rawId?.toLowerCase()) {
      'walk-in' || 'walk_in' || 'cust-000' => null,
      _ => rawId,
    };
    final name =
        _str(info['name']) ??
        _str(info['full_name']) ??
        _str(info['customer_name']) ??
        _str(additional['customer_name']) ??
        _str(order['customer_name']);
    final isWalkInLabel = const {
      'walk-in customer',
      'walk-in',
      'walk in customer',
    }.contains(name?.toLowerCase());
    return (
      info: info,
      id: id,
      name: isWalkInLabel && id != null ? null : name,
    );
  }

  static String? customerIdNeedingLookup(Map<String, dynamic> order) {
    final customer = _customerFields(order);
    return customer.name == null ? customer.id : null;
  }

  static Map<String, double> extractPaymentMap(dynamic source) {
    final map = <String, double>{};
    if (source == null) return map;
    if (source is Map) {
      for (final entry in source.entries) {
        final key = entry.key.toString().trim().toUpperCase();
        final val = entry.value is Map
            ? _toDouble(
                _asMap(entry.value)['amount'] ?? _asMap(entry.value)['value'],
              )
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
          final mode = _str(
            m['method'] ?? m['mode'] ?? m['type'] ?? m['payment_method'],
          )?.toUpperCase();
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
    String? Function(String productId, String? variantId, String? batchName)?
    fallbackItemUnit,
    String? Function(String productId)? fallbackItemName,
    List<SaleReturnRecordModel>? returnHistory,
  }) {
    final calc = _asMap(
      json['calculation_infos'] ?? json['calculations'] ?? json['calc_infos'],
    );
    final itemInfos = _asMap(json['item_infos']);
    final additional = _asMap(json['additional_infos']);
    final paymentMap = extractPaymentMap(
      json['payment_splits'] ?? json['payment_infos'] ?? json['payments'],
    );

    final snapshotItems =
        (additional['items_snapshot'] as List?)
            ?.whereType<Map>()
            .map((m) => _asMap(m))
            .toList() ??
        const <Map<String, dynamic>>[];

    final rawItems =
        (json['items'] ?? calc['items'] ?? itemInfos['items'] ?? const [])
            as List?;
    final calcItems =
        (calc['items'] as List?)
            ?.whereType<Map>()
            .map((m) => _asMap(m))
            .toList() ??
        const <Map<String, dynamic>>[];

    final items = (rawItems ?? const []).whereType<Map>().map((raw) {
      final m = _asMap(raw);
      final prodId = _str(m['product_id'] ?? m['inventory_id']) ?? '';
      final variantId = _str(
        m['variant_id'] ?? _asMap(m['variant_infos'])['id'],
      );

      final matchedSnap = snapshotItems
          .cast<Map<String, dynamic>?>()
          .firstWhere(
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

      final qty =
          _toDouble(
            m['quantity'] ??
                m['qty'] ??
                matchedCalc?['qty'] ??
                matchedSnap?['qty'],
          ) ??
          1.0;
      final unitPrice =
          _toDouble(
            m['unit_price'] ??
                m['sell_price'] ??
                m['price'] ??
                matchedCalc?['price'] ??
                matchedSnap?['sellingPrice'] ??
                matchedSnap?['price'],
          ) ??
          0.0;
      final finalIncl =
          _toDouble(
            m['final_inclusive'] ??
                matchedCalc?['final_inclusive'] ??
                m['line_total'] ??
                m['total_amount'],
          ) ??
          (unitPrice * qty);
      final gstRate =
          _toDouble(
            m['gst_percent'] ??
                m['gst_rate'] ??
                m['gst'] ??
                matchedCalc?['gst_percent'] ??
                matchedCalc?['gst_rate'] ??
                matchedSnap?['gstRate'] ??
                matchedSnap?['gst_rate'] ??
                matchedSnap?['gst_percent'],
          ) ??
          0.0;
      final rawTaxable =
          _toDouble(
            m['taxable_value'] ??
                m['taxable_amount'] ??
                matchedCalc?['taxable_value'],
          ) ??
          (gstRate > 0 ? finalIncl / (1 + gstRate / 100) : finalIncl);
      final taxable = (rawTaxable * 100).roundToDouble() / 100;
      final rawGstAmt =
          _toDouble(m['gst_amount'] ?? matchedCalc?['gst_amount']) ??
          (finalIncl - taxable);
      final gstAmt = (rawGstAmt * 100).roundToDouble() / 100;
      final resolvedGstRate = (gstRate == 0 && gstAmt > 0 && finalIncl > 0)
          ? ((gstAmt * 100) / finalIncl).roundToDouble()
          : gstRate;
      final itemDiscount =
          (_toDouble(
                m['product_discount_amount'] ??
                    matchedCalc?['product_discount_amount'],
              ) ??
              0) +
          (_toDouble(
                m['line_discount_amount'] ??
                    matchedCalc?['line_discount_amount'],
              ) ??
              0) +
          (_toDouble(
                m['bill_discount_share'] ?? matchedCalc?['bill_discount_share'],
              ) ??
              0);
      final discountAmt = itemDiscount > 0
          ? itemDiscount
          : (_toDouble(m['discount_amount']) ?? 0.0);

      final batchInfos = _asMap(m['batch_infos'] ?? m['batch_info']);
      final variantInfos = _asMap(m['variant_infos'] ?? m['variant_info']);

      final rawSerials =
          m['serialno_infos'] ?? m['serialno_info'] ?? m['serial_numbers'];
      final serials = <String>[];
      final serialIds = <String, String>{};
      if (rawSerials is List) {
        for (final s in rawSerials) {
          if (s is String && s.trim().isNotEmpty) {
            serials.add(s.trim());
          } else if (s is Map) {
            final sm = _asMap(s);
            final name = _str(
              sm['name'] ?? sm['serial_number'] ?? sm['serialno'],
            );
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

      final expRaw =
          m['expiry_date'] ??
          batchInfos['expiry_date'] ??
          batchInfos['exp_date'] ??
          matchedCalc?['expiry_date'] ??
          matchedSnap?['expiryDate'];
      final mfgRaw =
          m['mfg_date'] ??
          batchInfos['mfg_date'] ??
          batchInfos['manufacturing_date'] ??
          matchedCalc?['mfg_date'];
      final prodDiscount =
          _toDouble(
            m['product_discount_amount'] ??
                matchedCalc?['product_discount_amount'],
          ) ??
          0.0;
      final lineDiscount =
          _toDouble(
            m['line_discount_amount'] ?? matchedCalc?['line_discount_amount'],
          ) ??
          0.0;
      final billShare =
          _toDouble(
            m['bill_discount_share'] ?? matchedCalc?['bill_discount_share'],
          ) ??
          0.0;
      final categoryInfos = _asMap(m['category_infos'] ?? m['category_info']);
      final categoryName = _str(
        categoryInfos['name'] ??
            m['category'] ??
            m['category_name'] ??
            matchedCalc?['category_name'],
      );
      final imageUrl = _str(
        m['image_url'] ?? m['image'] ?? matchedSnap?['imageUrl'],
      );

      final hasCalcPrice = matchedCalc?['price'] != null;
      final displayUnitPrice =
          (!hasCalcPrice &&
              billShare > 0 &&
              qty > 0 &&
              ((unitPrice * qty) - finalIncl).abs() < 0.05)
          ? unitPrice + (billShare / qty)
          : unitPrice;

      return SaleItemModel(
        id: _str(m['id'] ?? m['order_item_id']) ?? '',
        productId: prodId,
        name:
            _str(m['name']) ??
            _str(m['product_name']) ??
            _str(matchedCalc?['name']) ??
            _str(matchedSnap?['name']) ??
            fallbackItemName?.call(prodId) ??
            'Item',
        barcode: _str(m['barcode'] ?? m['sku']) ?? '',
        quantity: qty,
        returnedQuantity:
            _toDouble(m['returned_quantity'] ?? m['returned_qty']) ?? 0.0,
        unitPrice: displayUnitPrice,
        mrp: _toDouble(m['mrp'] ?? matchedCalc?['mrp'] ?? matchedSnap?['mrp']),
        discountAmount: discountAmt,
        finalInclusive: finalIncl,
        taxableValue: taxable,
        gstRate: resolvedGstRate,
        gstAmount: gstAmt,
        variantId: variantId,
        variantName: _str(
          m['variant_name'] ??
              variantInfos['variant_name'] ??
              variantInfos['name'],
        ),
        batchId: _str(
          m['batch_id'] ?? batchInfos['id'] ?? matchedSnap?['batchId'],
        ),
        batchName: _str(
          m['batch_name'] ??
              m['batch_number'] ??
              batchInfos['name'] ??
              batchInfos['batch_name'] ??
              matchedCalc?['batch_name'] ??
              matchedSnap?['batchName'],
        ),
        mfgDate: mfgRaw != null ? _parseDate(mfgRaw) : null,
        expiryDate: expRaw != null ? _parseDate(expRaw) : null,
        serialNumbers: serials,
        serialIds: serialIds,
        unit:
            _str(m['entered_unit']) ??
            _str(m['unit']) ??
            _str(matchedCalc?['unit']) ??
            _str(matchedSnap?['unit']) ??
            fallbackItemUnit?.call(
              prodId,
              variantId,
              _str(
                m['batch_name'] ??
                    m['batch_number'] ??
                    matchedCalc?['batch_name'],
              ),
            ) ??
            'pcs',
        hsnCode:
            _str(
              m['hsn_code'] ??
                  m['hsn'] ??
                  matchedCalc?['hsn_code'] ??
                  matchedSnap?['hsnCode'],
            ) ??
            '',
        categoryName: categoryName,
        productDiscountAmount: prodDiscount,
        lineDiscountAmount: lineDiscount,
        billDiscountShare: billShare,
        reason: _str(m['reason']),
        imageUrl: imageUrl,
        status: _str(m['status']),
      );
    }).toList();

    final payable =
        _toDouble(
          json['grand_total'] ??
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

    final productDiscount = _toDouble(calc['product_discount_total']) ?? 0.0;
    final lineDiscount = _toDouble(calc['line_discount_total']) ?? 0.0;
    final recordedBillDiscount =
        _toDouble(
          calc['bill_discount_total'] ?? json['bill_discount_amount'],
        ) ??
        0.0;
    final explicitDiscount =
        _toDouble(
          calc['total_discount_given'] ??
              calc['discount_total'] ??
              calc['total_discount'] ??
              json['discount_amount'] ??
              json['total_discount'] ??
              json['discount'] ??
              _asMap(json['charges_infos'])['discount'],
        ) ??
        0.0;
    final subtotal = _toDouble(json['subtotal_amount'] ?? calc['subtotal']);
    final recordType = _str(json['record_type'])?.toUpperCase();
    final rawStatus = recordType == 'EXCHANGE'
        ? 'EXCHANGED'
        : _str(json['status'])?.toUpperCase();
    final changedByReturn =
        const {
          'REFUNDED',
          'RETURNED',
          'PARTIALLY_RETURNED',
          'EXCHANGED',
        }.contains(rawStatus) ||
        items.any((item) => item.returnedQuantity > 0);
    final signedRoundOff =
        _toDouble(calc['round_off'] ?? json['round_off']) ??
        (_str(json['round_off_type']) == '-' ? -1 : 1) *
            (_toDouble(json['round_off_amount']) ?? 0.0);
    // Flat Gateway orders expose the subtotal before bill discount and payable
    // after discount and round-off. Reverse recorded adjustments first.
    final canInferDiscount =
        subtotal != null &&
        json['grand_total'] != null &&
        json['record_type'] == null &&
        (!changedByReturn || (returnHistory?.isNotEmpty ?? false));
    final originalPayable =
        payable +
        (returnHistory ?? const <SaleReturnRecordModel>[]).fold<double>(
          0,
          (sum, record) => sum + record.amount - record.replacementAmount,
        );
    final inferredBillDiscount = canInferDiscount
        ? (subtotal - originalPayable + signedRoundOff).clamp(0.0, subtotal)
        : 0.0;
    final billDiscount = recordedBillDiscount > 0
        ? recordedBillDiscount
        : inferredBillDiscount;
    final components = productDiscount + lineDiscount + billDiscount;
    final itemDiscounts = items.fold<double>(
      0,
      (sum, item) => sum + item.discountAmount,
    );
    final totalDiscount = explicitDiscount > 0
        ? explicitDiscount
        : (components > 0 ? components : itemDiscounts);
    final isGstRegisteredOrder = json['is_gst_registered'] as bool? ?? true;
    double round2(double v) => (v * 100).roundToDouble() / 100;
    final itemsTaxable = items.fold<double>(0.0, (s, i) => s + i.taxableValue);
    final itemsGst = items.fold<double>(0.0, (s, i) => s + i.gstAmount);
    final hasItemGst = items.any((i) => i.gstRate > 0 && i.gstAmount > 0);
    final resolvedTotalTaxable =
        _toDouble(
          calc['taxable_amount'] ??
              json['taxable_amount'] ??
              json['total_taxable'],
        ) ??
        (isGstRegisteredOrder && hasItemGst ? round2(itemsTaxable) : payable);
    final resolvedTotalGst =
        _toDouble(
          calc['gst_amount'] ?? json['gst_amount'] ?? json['total_gst'],
        ) ??
        (isGstRegisteredOrder && hasItemGst ? round2(itemsGst) : 0.0);
    final resolvedTaxGroups = taxGroups.isNotEmpty
        ? taxGroups
        : (isGstRegisteredOrder && hasItemGst
              ? () {
                  final grouped = <double, ({double taxable, double gst})>{};
                  for (final it in items) {
                    if (it.gstRate <= 0) continue;
                    final prev =
                        grouped[it.gstRate] ?? (taxable: 0.0, gst: 0.0);
                    grouped[it.gstRate] = (
                      taxable: prev.taxable + it.taxableValue,
                      gst: prev.gst + it.gstAmount,
                    );
                  }
                  return grouped.entries.map((e) {
                    final taxable = round2(e.value.taxable);
                    final gst = round2(e.value.gst);
                    final cgst = round2(gst / 2);
                    final sgst = round2(gst - cgst);
                    return TaxGroupBreakdown(
                      rate: e.key,
                      taxable: taxable,
                      gstAmount: gst,
                      cgst: cgst,
                      sgst: sgst,
                    );
                  }).toList();
                }()
              : const <TaxGroupBreakdown>[]);
    final itemsBaseGross = round2(
      items.fold<double>(0.0, (s, i) => s + (i.unitPrice * i.quantity)),
    );
    final itemsMrpTotal = round2(
      items.fold<double>(
        0.0,
        (s, i) => s + ((i.mrp ?? i.unitPrice) * i.quantity),
      ),
    );
    final totals = BillTotals(
      baseSubtotal: _toDouble(calc['base_subtotal']) ?? itemsBaseGross,
      subtotal: subtotal ?? payable,
      productDiscountTotal: productDiscount,
      lineDiscountTotal: lineDiscount,
      billDiscountTotal: billDiscount,
      totalDiscountGiven: round2(totalDiscount),
      totalTaxable: resolvedTotalTaxable,
      totalGst: resolvedTotalGst,
      gross: _toDouble(calc['gross']) ?? itemsBaseGross,
      roundOff: signedRoundOff,
      payable: payable,
      totalMrp: _toDouble(calc['total_mrp']) ?? itemsMrpTotal,
      totalSavings: _toDouble(calc['customer_savings']) ?? 0.0,
      totalQty:
          _toDouble(calc['total_quantity'] ?? json['total_quantity']) ??
          items.fold<double>(0.0, (s, i) => s + i.quantity),
      taxGroups: resolvedTaxGroups,
    );

    final customerFields = _customerFields(json);
    final addrInfo = _asMap(
      customerFields.info['address_infos'] ??
          json['shipping_address'] ??
          json['delivery_address'] ??
          _asMap(json['online_details'])['delivery_address'] ??
          additional['delivery_address'],
    );
    final addrParts = <String>[
      if (_str(customerFields.info['address']) != null)
        _str(customerFields.info['address'])!,
      if (_str(
            addrInfo['address'] ?? addrInfo['line1'] ?? addrInfo['street'],
          ) !=
          null)
        _str(addrInfo['address'] ?? addrInfo['line1'] ?? addrInfo['street'])!,
      if (_str(addrInfo['city'] ?? customerFields.info['city']) != null)
        _str(addrInfo['city'] ?? customerFields.info['city'])!,
      if (_str(addrInfo['state'] ?? customerFields.info['state']) != null)
        _str(addrInfo['state'] ?? customerFields.info['state'])!,
      if (_str(
            addrInfo['pincode'] ??
                addrInfo['postcode'] ??
                customerFields.info['pincode'],
          ) !=
          null)
        _str(
          addrInfo['pincode'] ??
              addrInfo['postcode'] ??
              customerFields.info['pincode'],
        )!,
    ];
    final combinedAddress = addrParts.toSet().join(', ');

    billing.CustomerModel? customer;
    if (fallbackCustomer != null &&
        (fallbackCustomer.id == customerFields.id ||
            (!json.containsKey('customer_id') && customerFields.id == null)) &&
        customerFields.name == null) {
      customer =
          combinedAddress.isNotEmpty &&
              (fallbackCustomer.address == null ||
                  fallbackCustomer.address!.isEmpty)
          ? fallbackCustomer.copyWith(address: combinedAddress)
          : fallbackCustomer;
    } else if (customerFields.name != null || customerFields.id != null) {
      customer = billing.CustomerModel.fromJson({
        ...customerFields.info,
        'id': customerFields.id ?? 'walk-in',
        'ui_id':
            customerFields.info['ui_id'] ??
            customerFields.info['customer_ui_id'] ??
            additional['customer_ui_id'] ??
            '',
        'name': customerFields.name ?? 'Registered customer',
        'phone':
            customerFields.info['phone'] ??
            customerFields.info['mobile_number'] ??
            _asMap(customerFields.info['contact_infos'])['mobile_number'] ??
            additional['customer_phone'] ??
            json['phone'] ??
            '',
        'email':
            customerFields.info['email'] ??
            _asMap(customerFields.info['contact_infos'])['email'] ??
            additional['customer_email'],
        if (combinedAddress.isNotEmpty) 'address': combinedAddress,
        'is_walk_in': customerFields.id == null,
      });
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
      final totalRet =
          _toDouble(r['total_return_cost'] ?? r['total_cost']) ??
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
          (ex['replaced_items'] ?? ex['replacement_items']) as List? ??
          const [];
      if (repVal == 0.0 && repItems.isNotEmpty) {
        for (final rm in repItems.whereType<Map>()) {
          final m = _asMap(rm);
          final q = _toDouble(m['entered_qty'] ?? m['quantity']) ?? 1.0;
          repVal +=
              _toDouble(m['total_amount']) ??
              ((_toDouble(m['sell_price']) ?? 0.0) * q);
        }
      }

      double retVal = _toDouble(ex['total_exchanged_amount']) ?? 0.0;
      final hasExplicitRetVal = retVal > 0.0;
      final retItems =
          (ex['items'] ?? ex['exchange_items'] ?? ex['returned_items'])
              as List? ??
          const [];
      final itemNames = <String>[];
      for (final rm in retItems.whereType<Map>()) {
        final m = _asMap(rm);
        final nm = _str(m['name'] ?? m['product_name']);
        if (nm != null) itemNames.add(nm);
        if (!hasExplicitRetVal) {
          final q = _toDouble(m['quantity']) ?? 1.0;
          retVal +=
              _toDouble(m['exchange_amount'] ?? m['total_amount']) ??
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

    final chargesInfos = _asMap(json['charges_infos']);
    final deliveryOpt = _asMap(additional['delivery_option']);
    final onlineDetails = _asMap(json['online_details']);
    final deliveryFee =
        _toDouble(
          calc['delivery_fee'] ??
              calc['delivery_charge'] ??
              chargesInfos['delivery_charge'] ??
              chargesInfos['delivery_fee'] ??
              additional['delivery_charge'] ??
              additional['delivery_fee'] ??
              deliveryOpt['delivery_charge'] ??
              onlineDetails['delivery_fee'] ??
              onlineDetails['delivery_charge'] ??
              json['delivery_fee'] ??
              json['delivery_charge'],
        ) ??
        0.0;

    return SaleRecordModel(
      id: _str(json['id'] ?? json['order_id']) ?? '',
      uiId: _str(json['ui_id'] ?? json['invoice_no']) ?? '',
      date: _parseDate(json['created_at'] ?? json['date']),
      status: _normalizeStatusLabel(rawStatus),
      origin: const {'RETURN', 'EXCHANGE'}.contains(recordType)
          ? 'OFFLINE_SALES_RETURN'
          : (_str(json['channel'] ?? json['origin'] ?? json['order_origin']) ??
                    'OFFLINE')
                .toUpperCase(),
      billingType:
          (_str(
                    json['billing_type'] ??
                        additional['billing_type'] ??
                        calc['billing_type'],
                  ) ??
                  ((_str(json['notes'] ?? json['note']) ?? '')
                          .toLowerCase()
                          .contains('tax invoice')
                      ? 'INVOICE'
                      : 'BILL'))
              .toUpperCase(),
      customer: customer,
      items: items,
      calculationInfos: totals,
      paymentInfos: paymentMap,
      returns: returnHistory ?? returns,
      deliveryFee: deliveryFee,
      paidAmount: _toDouble(json['paid_amount']),
      remainingAmount: _toDouble(
        json['remaining_amount'] ?? json['pending_amount'],
      ),
      paymentStatus: _str(json['payment_status']),
      invoiceNo: _str(json['invoice_no']),
      additionalInfos: additional,
    );
  }

  static SaleReturnItemModel _mapReturnItem(Map<String, dynamic> m) {
    final variantInfos = _asMap(m['variant_infos'] ?? m['variant_info']);
    final batchInfos = _asMap(m['batch_infos'] ?? m['batch_info']);
    final rawSerials = m['serialno_infos'] ?? m['serial_numbers'];
    final serials = <String>[];
    if (rawSerials is List) {
      for (final s in rawSerials) {
        if (s is String && s.trim().isNotEmpty) {
          serials.add(s.trim());
        } else if (s is Map) {
          final nm = _str(_asMap(s)['name'] ?? _asMap(s)['serial_number']);
          if (nm != null) serials.add(nm);
        }
      }
    }
    final qty =
        _toDouble(
          m['entered_qty'] ?? m['return_qty'] ?? m['quantity'] ?? m['qty'],
        ) ??
        1.0;
    final amount =
        _toDouble(
          m['refund_amount'] ??
              m['exchange_amount'] ??
              m['total_amount'] ??
              m['amount'],
        ) ??
        0.0;
    final unitPrice =
        _toDouble(m['unit_price'] ?? m['sell_price'] ?? m['price']) ??
        (qty > 0 ? amount / qty : 0.0);
    final dtRaw = m['created_at'] ?? m['date'];
    return SaleReturnItemModel(
      id: _str(m['id'] ?? m['order_item_id']) ?? '',
      name: _str(m['product_name'] ?? m['name'] ?? m['product_id']) ?? 'Item',
      uiId: _str(m['ui_id']) ?? '',
      quantity: qty,
      unit: _str(m['entered_unit'] ?? m['unit']) ?? '',
      amount: amount,
      gstAmount: _toDouble(m['gst_amount'] ?? m['total_gst_amount']) ?? 0.0,
      unitPrice: unitPrice,
      variantName: _str(
        m['variant_name'] ??
            variantInfos['variant_name'] ??
            variantInfos['name'],
      ),
      batchName: _str(
        m['batch_name'] ?? batchInfos['batch_name'] ?? batchInfos['name'],
      ),
      serialNumbers: serials,
      reason: _str(m['reason'] ?? m['note']) ?? '',
      date: dtRaw != null ? _parseDate(dtRaw) : null,
    );
  }

  static SaleReturnRecordModel returnFromBackendJson(
    Map<String, dynamic> json,
  ) {
    final isExchange = json['record_type'] == 'EXCHANGE';
    final rawRetItems = json['returned_items'];
    final rawExchItems = json['exchange_items'] ?? json['replaced_items'];
    final retItems = rawRetItems is List
        ? rawRetItems
              .whereType<Map>()
              .map((item) => _mapReturnItem(_asMap(item)))
              .toList()
        : const <SaleReturnItemModel>[];
    final exchItems = rawExchItems is List
        ? rawExchItems
              .whereType<Map>()
              .map((item) => _mapReturnItem(_asMap(item)))
              .toList()
        : const <SaleReturnItemModel>[];
    final splits = extractPaymentMap(
      json['payment_splits'] ?? json['payment_infos'],
    );
    return SaleReturnRecordModel(
      id: _str(json['id']) ?? '',
      returnUiId: _str(json['ui_id']) ?? '',
      date: _parseDate(json['created_at']),
      mode: isExchange ? 'exchange' : 'refund',
      status: _str(json['status']) ?? 'COMPLETED',
      amount: _toDouble(json['returned_total']) ?? 0,
      replacementAmount: _toDouble(json['exchange_total']) ?? 0,
      creditAddedAmount: _toDouble(json['credit_amount']) ?? 0,
      nonCreditPaidAmount: _toDouble(json['non_credit_amount']) ?? 0,
      paymentMode:
          _str(json['payment_method']) ??
          (splits.isNotEmpty ? splits.keys.first : ''),
      paymentSplits: splits,
      reason: _str(json['note'] ?? json['reason']) ?? '',
      returnedItemNames: retItems.map((i) => i.name).toList(),
      returnedItems: retItems,
      replacementItems: exchItems,
    );
  }
}
