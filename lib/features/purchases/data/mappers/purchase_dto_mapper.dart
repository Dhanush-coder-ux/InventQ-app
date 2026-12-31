import 'dart:convert';
import 'dart:math' as math;
import '../../../customers/data/models/custom_field.dart';
import '../models/purchase_model.dart';

/// Bidirectional DTO mapper translating between FastAPI `Hyperlocal-Purchase-Service`
/// payloads and Flutter [PurchaseModel] / [PurchaseReturnModel] / [GrnReceiptLogModel].
class PurchaseDtoMapper {
  PurchaseDtoMapper._();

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
    final cleaned = value.toString().replaceAll(RegExp(r'[^0-9.-]'), '').trim();
    return double.tryParse(cleaned);
  }

  static final RegExp _uuidRe = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static bool _isUuid(String? s) => s != null && _uuidRe.hasMatch(s.trim());

  static String? _nonUuidStr(dynamic value) {
    final s = _str(value);
    if (s == null || _isUuid(s)) return null;
    return s;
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
    if (s.isEmpty || s == 'undefined' || s == 'null') return DateTime.now();
    if (!s.contains('T')) {
      s = '${s}T00:00:00';
    } else if (!s.endsWith('Z') &&
        !s.contains('+') &&
        !RegExp(r'\d-\d{2}:\d{2}$').hasMatch(s)) {
      final utcParsed = DateTime.tryParse('${s}Z');
      if (utcParsed != null) return utcParsed.toLocal();
    }
    return DateTime.tryParse(s)?.toLocal() ?? DateTime.now();
  }

  static String _formatYmd(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static PurchaseRecordType _parseRecordType(String? raw) {
    switch (raw?.trim().toUpperCase()) {
      case 'PO_CREATE':
        return PurchaseRecordType.poCreate;
      case 'PO_UPDATE':
        return PurchaseRecordType.poUpdate;
      case 'PURCHASE_RETURN':
        return PurchaseRecordType.purchaseReturn;
      case 'PRODUCTION':
        return PurchaseRecordType.production;
      default:
        return PurchaseRecordType.direct;
    }
  }

  static PurchaseStatus _parseStatus(String? raw) {
    switch (raw?.trim().toUpperCase()) {
      case 'DRAFT':
        return PurchaseStatus.draft;
      case 'EDITED':
        return PurchaseStatus.edited;
      case 'CANCELED':
      case 'CANCELLED':
        return PurchaseStatus.cancelled;
      case 'PENDING':
        return PurchaseStatus.pending;
      case 'PARTIAL':
        return PurchaseStatus.partial;
      default:
        return PurchaseStatus.completed;
    }
  }

  static PurchasePaymentStatus _parsePaymentStatus(
    String? raw, {
    required PurchaseStatus purchaseStatus,
    required double paidAmount,
    required double effectiveNet,
  }) {
    if (purchaseStatus == PurchaseStatus.cancelled) {
      return PurchasePaymentStatus.cancelled;
    }
    if (purchaseStatus == PurchaseStatus.draft) {
      return PurchasePaymentStatus.draft;
    }
    switch (raw?.trim().toUpperCase()) {
      case 'PAID':
        return PurchasePaymentStatus.paid;
      case 'PARTIAL':
      case 'PARTIALLY_PAID':
        return PurchasePaymentStatus.partial;
      case 'PENDING':
      case 'UNPAID':
        return PurchasePaymentStatus.pending;
      case 'CANCELLED':
      case 'CANCELED':
        return PurchasePaymentStatus.cancelled;
      case 'DRAFT':
        return PurchasePaymentStatus.draft;
      default:
        if (effectiveNet <= 0.009 || paidAmount >= effectiveNet - 0.009) {
          return PurchasePaymentStatus.paid;
        }
        return paidAmount > 0.009
            ? PurchasePaymentStatus.partial
            : PurchasePaymentStatus.pending;
    }
  }

  static PurchasePaymentMethod _parsePaymentMethod(String? raw) {
    switch (raw?.trim().toUpperCase()) {
      case 'CASH':
        return PurchasePaymentMethod.cash;
      case 'UPI':
        return PurchasePaymentMethod.upi;
      case 'CARD':
        return PurchasePaymentMethod.card;
      case 'BANK':
        return PurchasePaymentMethod.bank;
      case 'CHEQUE':
        return PurchasePaymentMethod.cheque;
      default:
        return PurchasePaymentMethod.none;
    }
  }

  static ChargeAllocationMethod _parseChargeMethod(String? raw) {
    switch (raw?.trim().toUpperCase()) {
      case 'BY_VALUE':
      case 'VALUE':
        return ChargeAllocationMethod.byValue;
      case 'BY_UNIT':
      case 'BY_QUANTITY':
      case 'UNIT':
      case 'QTY':
        return ChargeAllocationMethod.byUnit;
      case 'EQUALLY':
      case 'BY_EQUAL':
      case 'EQUAL':
        return ChargeAllocationMethod.equally;
      default:
        return ChargeAllocationMethod.none;
    }
  }

  static String chargeMethodApiValue(ChargeAllocationMethod method) {
    switch (method) {
      case ChargeAllocationMethod.byValue:
        return 'BY_VALUE';
      case ChargeAllocationMethod.byUnit:
        return 'BY_UNIT';
      case ChargeAllocationMethod.equally:
        return 'EQUALLY';
      case ChargeAllocationMethod.none:
        return 'NONE';
    }
  }

  static double _round2(double v) => (v * 100).round() / 100.0;

  static PurchaseModel fromBackendJson(
    Map<String, dynamic> json, {
    List<CustomFieldValue>? customFields,
    String? supplierName,
    Map<String, ({String name, String sku})> productLookup = const {},
    Map<
          String,
          ({
            String name,
            String? sku,
            double? mrp,
            double? sellPrice,
            double? gstPercent,
          })
        >
        variantLookup =
        const {},
    Map<String, ({double? mrp, double? sellPrice, double? gstPercent})>
        productMetaLookup =
        const {},
    bool? defaultIsGstRegistered,
  }) {
    final d2 = _asMap(json['datas']);
    final purchaseObj = _asMap(json['purchase']);
    final financials = _asMap(json['financials']);
    final supplierObj = _asMap(json['supplier'] ?? d2['supplier']);
    final calcInfos = _asMap(
      json['calculation_infos'] ??
          json['calculations'] ??
          d2['calculation_infos'] ??
          d2['calculations'],
    );
    final gstInfos = _asMap(json['gst_infos'] ?? d2['gst_infos']);
    final chargesInfos = _asMap(
      json['charges_infos'] ?? json['additional_charges'] ?? d2['charges'],
    );
    final itemInfos = _asMap(json['item_infos']);

    final rawGstType =
        (_str(
                  gstInfos['type'] ??
                      purchaseObj['gst_type'] ??
                      json['gst_type'] ??
                      calcInfos['gst_type'] ??
                      d2['gst_type'],
                ) ??
                'EXCLUSIVE')
            .toUpperCase();
    final gstMode = rawGstType == 'INCLUSIVE'
        ? GstPricingMode.inclusive
        : GstPricingMode.exclusive;

    final transportCharge =
        _toDouble(
          chargesInfos['transport_charge'] ??
              chargesInfos['delivery_charge'] ??
              financials['transport_charge'] ??
              json['transport_charge'] ??
              json['transport_charges'] ??
              d2['transport_charge'],
        ) ??
        0.0;
    final otherCharge =
        _toDouble(
          chargesInfos['other_charge'] ??
              chargesInfos['other_charges'] ??
              financials['other_charge'] ??
              financials['other_charges'] ??
              json['other_charge'] ??
              json['other_charges'] ??
              d2['other_charge'] ??
              d2['other_charges'],
        ) ??
        0.0;

    final rawItems =
        (json['items'] ??
                json['products'] ??
                d2['products'] ??
                d2['purchase_products'] ??
                d2['grn_products'] ??
                const [])
            as List?;
    final items = (rawItems ?? const [])
        .whereType<Map>()
        .map(
          (m) => purchaseItemFromBackendJson(
            _asMap(m),
            productLookup: productLookup,
            variantLookup: variantLookup,
            productMetaLookup: productMetaLookup,
          ),
        )
        .toList();

    // Backend stores `buy_price` verbatim in the selected `gst_type`.
    // Never multiply an INCLUSIVE buy_price by (1 + rate/100) again.
    double computedSubtotal = 0.0;
    double computedGst = 0.0;
    for (final item in items) {
      final qty = item.quantity;
      final price = item.buyPrice;
      final rate = item.gstRate;
      final rawLine = qty * price;
      if (gstMode == GstPricingMode.inclusive) {
        final lineTaxable = rate > 0
            ? _round2(rawLine / (1 + rate / 100))
            : _round2(rawLine);
        computedSubtotal += lineTaxable;
        computedGst += _round2(rawLine - lineTaxable);
      } else {
        final lineTaxable = _round2(rawLine);
        final lineGst = rate > 0 ? _round2(lineTaxable * (rate / 100)) : 0.0;
        computedSubtotal += lineTaxable;
        computedGst += lineGst;
      }
    }

    final subtotal =
        _toDouble(
          financials['subtotal_amount'] ??
              json['subtotal_amount'] ??
              itemInfos['total_pur_cost'],
        ) ??
        _round2(computedSubtotal);
    final totalGst =
        _toDouble(
          financials['total_gst_amount'] ??
              json['total_gst_amount'] ??
              itemInfos['total_gst_amount'],
        ) ??
        _round2(computedGst);
    final grandTotal =
        _toDouble(
          financials['grand_total'] ??
              json['grand_total'] ??
              json['total_cost'],
        ) ??
        _round2(subtotal + totalGst);

    final rawPayments = json['payment_infos'] ?? json['payment_histories'];
    double paidFromPayments = 0.0;
    String? primaryMethodStr;
    String? refNo;
    if (rawPayments is List && rawPayments.isNotEmpty) {
      for (final p in rawPayments.whereType<Map>()) {
        final pm = _asMap(p);
        final entryType = (_str(pm['entry_type']) ?? '').toUpperCase();
        final amt = _toDouble(pm['paid_amount'] ?? pm['amount']) ?? 0.0;
        if (entryType != 'RETURN_ADJUSTMENT' && entryType != 'REVERSAL') {
          paidFromPayments += amt;
        }
        final m = _str(pm['method'] ?? pm['payment_method']);
        if (m != null &&
            m.toUpperCase() != 'NONE' &&
            m.toUpperCase() != 'UNPAID' &&
            (amt > 0 || primaryMethodStr == null)) {
          primaryMethodStr ??= m;
        }
        refNo ??= _str(pm['reference_no'] ?? pm['transaction_no']);
      }
    } else if (rawPayments is Map) {
      final pm = _asMap(rawPayments);
      paidFromPayments = _toDouble(pm['paid_amount'] ?? pm['amount']) ?? 0.0;
      primaryMethodStr = _str(pm['method'] ?? pm['payment_method']);
      refNo = _str(pm['reference_no'] ?? pm['transaction_no']);
    }

    // Match React `toDisplayData` / `mapPurchaseDtoToUi`: always prefer backend
    // `paid_amount` over summing `payment_histories`, which may contain 0-amount
    // or non-cash adjustment entries.
    final explicitPaid = _toDouble(
      financials['paid_amount'] ??
          json['paid_amount'] ??
          _asMap(d2['payment'])['amountPaid'] ??
          _asMap(d2['payment_info'])['amountPaid'] ??
          d2['paid_amount'],
    );
    final paidAmount = explicitPaid ?? paidFromPayments;

    final rawReturns =
        (json['returns'] ??
                json['purchase_returns'] ??
                d2['returns'] ??
                d2['purchase_returns'] ??
                const [])
            as List?;
    final parsedReturns = (rawReturns ?? const [])
        .whereType<Map>()
        .map((m) => purchaseReturnFromBackendJson(_asMap(m), gstMode: gstMode))
        .toList();

    // Backend `_serialize_purchase` tracks `returned_qty` per item and omits a
    // top-level `returns` array. Synthesize a return summary when items have
    // `returnedQty > 0` so the Purchase Detail "Returns" tab displays them.
    if (parsedReturns.isEmpty) {
      final returnedItems = items.where((it) => it.returnedQty > 0).toList();
      if (returnedItems.isNotEmpty) {
        final returnItemModels = returnedItems.map((it) {
          final qty = it.returnedQty;
          final rawLine = qty * it.buyPrice;
          final rate = math.max(0.0, it.gstRate);
          final double baseAmt;
          final double gstAmt;
          final double lineTotal;
          if (gstMode == GstPricingMode.inclusive) {
            lineTotal = _round2(rawLine);
            baseAmt = rate > 0
                ? _round2(rawLine / (1.0 + rate / 100.0))
                : lineTotal;
            gstAmt = _round2(lineTotal - baseAmt);
          } else {
            baseAmt = _round2(rawLine);
            gstAmt = rate > 0 ? _round2(rawLine * (rate / 100.0)) : 0.0;
            lineTotal = _round2(baseAmt + gstAmt);
          }
          return PurchaseReturnItemModel(
            purchaseItemId: it.id,
            productId: it.productId,
            variantId: it.variantId,
            productName: it.name,
            unit: it.unit,
            returnedQty: qty,
            unitBuyPrice: it.buyPrice,
            gstRate: rate,
            baseAmount: baseAmt,
            gstAmount: gstAmt,
            lineReturnTotal: lineTotal,
          );
        }).toList();

        final totalBase = _round2(
          returnItemModels.fold<double>(0.0, (s, i) => s + i.baseAmount),
        );
        final totalRetGst = _round2(
          returnItemModels.fold<double>(0.0, (s, i) => s + i.gstAmount),
        );
        final totalRetValue = _round2(
          returnItemModels.fold<double>(0.0, (s, i) => s + i.lineReturnTotal),
        );
        final pId = _str(json['id'] ?? json['purchase_id']) ?? '';
        final pUiId = _str(json['ui_id']) ?? pId;
        final supId = _str(json['supplier_id'] ?? d2['supplier_id']) ?? '';
        parsedReturns.add(
          PurchaseReturnModel(
            id: '${pId}_returned',
            uiId: 'RET-$pUiId',
            purchaseId: pId,
            supplierId: supId,
            status: 'COMPLETED',
            reason: 'Returned items',
            notes: null,
            items: returnItemModels,
            baseAmount: totalBase,
            gstAmount: totalRetGst,
            returnValue: totalRetValue,
            adjustedAgainstOutstanding: 0.0,
            cashRefund: totalRetValue,
            refundMethod: PurchasePaymentMethod.none,
            createdAt: _parseDate(json['updated_at'] ?? json['created_at']),
          ),
        );
      }
    }

    final totalReturnAmount =
        _toDouble(
          json['refund_amount'] ?? _asMap(json['return'])['refund_amount'],
        ) ??
        parsedReturns.fold<double>(0.0, (s, r) => s + r.returnValue);

    final status = _parseStatus(_str(d2['status'] ?? json['status']));
    // Backend `grand_total` is already net after purchase returns.
    final netTotal = grandTotal;
    final paymentStatus = _parsePaymentStatus(
      _str(json['payment_status']),
      purchaseStatus: status,
      paidAmount: paidAmount,
      effectiveNet: netTotal,
    );

    final supplierId =
        _str(
          json['supplier_id'] ??
              supplierObj['supplier_id'] ??
              supplierObj['id'] ??
              d2['supplier_id'],
        ) ??
        '';
    final resolvedSupplierName =
        _nonUuidStr(supplierName) ??
        _nonUuidStr(supplierObj['name']) ??
        _nonUuidStr(supplierObj['supplier_name']) ??
        _nonUuidStr(d2['supplier_name']) ??
        _nonUuidStr(json['supplier_name']) ??
        _nonUuidStr(d2['supplier']) ??
        'Unknown Supplier';

    List<CustomFieldValue> resolvedCustomFields = customFields ?? const [];
    if (customFields == null && json['custom_fields'] is Map) {
      resolvedCustomFields = _asMap(json['custom_fields']).entries
          .map(
            (e) => CustomFieldValue(
              fieldId: e.key,
              label: e.key,
              value: e.value?.toString() ?? '',
            ),
          )
          .toList();
    } else if (customFields == null && json['custom_fields'] is List) {
      resolvedCustomFields = (json['custom_fields'] as List)
          .whereType<Map>()
          .map((e) => CustomFieldValue.fromJson(_asMap(e)))
          .toList();
    }

    return PurchaseModel(
      id: _str(json['id'] ?? json['purchase_id']) ?? '',
      uiId: _str(json['ui_id']) ?? '',
      version: _str(json['version'] ?? d2['version']) ?? 'v1',
      type: _parseRecordType(_str(json['type'])),
      status: status,
      paymentStatus: paymentStatus,
      supplierId: supplierId,
      supplierName: resolvedSupplierName,
      invoiceNo:
          _str(
            _asMap(d2['purchaseDetails'])['invoiceNo'] ??
                purchaseObj['invoice_no'] ??
                json['invoice_no'] ??
                d2['invoice_no'],
          ) ??
          '',
      poReference: _str(d2['po_reference'] ?? json['po_reference']),
      linkedPoId: _str(json['po_id'] ?? d2['po_id']),
      purchaseDate: _parseDate(
        _asMap(d2['purchaseDetails'])['date'] ??
            purchaseObj['invoice_date'] ??
            d2['purchase_date'] ??
            json['invoice_date'] ??
            json['purchase_date'] ??
            json['created_at'],
      ),
      gstMode: gstMode,
      isGstRegistered:
          (json['is_gst_registered'] as bool?) ??
          (_asMap(calcInfos['gst'])['registered'] as bool?) ??
          defaultIsGstRegistered ??
          true,
      chargeAllocationMethod: _parseChargeMethod(
        _str(
          purchaseObj['split_type'] ??
              calcInfos['distribute_by'] ??
              calcInfos['divided_by'] ??
              json['split_type'],
        ),
      ),
      transportCharge: transportCharge,
      otherCharge: otherCharge,
      subtotal: subtotal,
      totalGst: totalGst,
      grandTotal: grandTotal,
      paidAmount: paidAmount,
      totalReturnAmount: totalReturnAmount,
      paymentMethod: _parsePaymentMethod(
        (() {
          final rawPm = _str(
            _asMap(d2['payment'])['method'] ?? json['payment_method'],
          );
          if (rawPm != null && rawPm.toUpperCase() != 'NONE') return rawPm;
          if (primaryMethodStr != null &&
              primaryMethodStr.toUpperCase() != 'NONE') {
            return primaryMethodStr;
          }
          return paidAmount > 0 ? 'CASH' : rawPm;
        })(),
      ),
      paymentReferenceNo: refNo,
      warehouse: _str(d2['warehouse'] ?? json['warehouse']),
      storageLocation: _str(d2['storage_location'] ?? json['storage_location']),
      notes: _str(json['notes'] ?? d2['notes']),
      items: items,
      returns: parsedReturns,
      customFields: resolvedCustomFields,
      isEdited:
          (json['is_edited'] as bool?) ?? (status == PurchaseStatus.edited),
      editCount: (json['edit_count'] as num?)?.toInt() ?? 0,
      sagaId: _str(json['saga_id']),
      sagaStatus: _str(json['saga_status']),
      createdAt: _parseDate(json['created_at'] ?? json['purchase_date']),
      updatedAt: _parseDate(json['updated_at'] ?? json['created_at']),
    );
  }

  static PurchaseItemModel purchaseItemFromBackendJson(
    Map<String, dynamic> pr, {
    Map<String, ({String name, String sku})> productLookup = const {},
    Map<
          String,
          ({
            String name,
            String? sku,
            double? mrp,
            double? sellPrice,
            double? gstPercent,
          })
        >
        variantLookup =
        const {},
    Map<String, ({double? mrp, double? sellPrice, double? gstPercent})>
        productMetaLookup =
        const {},
  }) {
    final stockInfos = _asMap(pr['stocks_infos'] ?? pr['stock_infos']);
    final prodObj = _asMap(pr['product']);
    final qtyObj = _asMap(pr['quantity']);
    final rawPricing = pr['pricing_infos'] ?? pr['pricing'];
    final pricing = rawPricing is List && rawPricing.isNotEmpty
        ? _asMap(rawPricing.first)
        : _asMap(rawPricing);
    final sellingPricesObj = _asMap(pr['selling_prices']);
    final batchList = pr['batches'] is List
        ? (pr['batches'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : (_asMap(pr['tracking'])['batches'] is List
              ? (_asMap(pr['tracking'])['batches'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
              : const <Map<String, dynamic>>[]);
    final batchInfos = _asMap(
      pr['batch_infos'] ??
          pr['batch'] ??
          (batchList.isNotEmpty ? batchList.first : null),
    );
    final pid =
        _str(pr['product_id'] ?? prodObj['id'] ?? pr['inventory_id']) ?? '';
    final variantInfos = _asMap(
      pr['variant_infos'] ?? pr['variant_info'] ?? pr['variant'],
    );
    final vid = _str(
      pr['variant_id'] ?? variantInfos['id'] ?? variantInfos['variant_id'],
    );
    final vMeta = vid != null ? variantLookup[vid] : null;
    final pMeta = productMetaLookup[pid];
    final storageInfos = _asMap(pr['storage_location_infos']);
    final datas = _asMap(pr['datas']);

    final rawSerials =
        pr['serialno_numbers'] ??
        pr['serial_numbers'] ??
        _asMap(pr['tracking'])['serial_numbers'] ??
        _asMap(pr['serial_info'])['serial_numbers'];
    final serials = <String>[];
    if (rawSerials is List) {
      for (final s in rawSerials) {
        if (s is String && s.trim().isNotEmpty) {
          serials.add(s.trim());
        } else if (s is Map) {
          final m = _asMap(s);
          final val = _str(m['name'] ?? m['serial_no'] ?? m['serialno']);
          if (val != null) serials.add(val);
        }
      }
    }

    final batchNum = _str(
      batchInfos['name'] ?? batchInfos['batch_name'] ?? pr['batch_number'],
    );
    final hasBatch =
        (pr['has_batch'] as bool?) ??
        (pr['batch_tracking'] as bool?) ??
        (batchInfos.isNotEmpty || batchNum != null);

    final resolvedVariantName =
        _nonUuidStr(pr['variant_name']) ??
        _nonUuidStr(pr['variantName']) ??
        _nonUuidStr(variantInfos['variant_name']) ??
        _nonUuidStr(variantInfos['variantName']) ??
        _nonUuidStr(variantInfos['combination_name']) ??
        _nonUuidStr(variantInfos['name']) ??
        _nonUuidStr(variantInfos['title']) ??
        _nonUuidStr(variantInfos['label']) ??
        (pr['variant'] is String ? _nonUuidStr(pr['variant']) : null) ??
        vMeta?.name;

    final resolvedProductName =
        _nonUuidStr(pr['name']) ??
        _nonUuidStr(pr['product_name']) ??
        _nonUuidStr(prodObj['name']) ??
        _nonUuidStr(productLookup[pid]?.name) ??
        'Item';

    final resolvedSellPrice =
        _toDouble(
          pricing['sell_price'] ??
              pricing['offline_sell_price'] ??
              sellingPricesObj['offline'] ??
              pr['sell_price'] ??
              pr['offline_sell_price'],
        ) ??
        vMeta?.sellPrice ??
        pMeta?.sellPrice ??
        0.0;

    final resolvedMrp =
        _toDouble(pricing['mrp'] ?? pr['mrp'] ?? variantInfos['mrp']) ??
        vMeta?.mrp ??
        pMeta?.mrp;

    final resolvedGstRate =
        _toDouble(
          pr['gst_percent'] ??
              pr['gst_rate'] ??
              pr['gst'] ??
              pricing['gst_percent'] ??
              pricing['gst_rate'] ??
              pricing['gst'] ??
              datas['gst'] ??
              pr['tax_gst'],
        ) ??
        vMeta?.gstPercent ??
        pMeta?.gstPercent ??
        0.0;

    return PurchaseItemModel(
      id: _str(pr['id'] ?? pr['purchase_item_id']) ?? '',
      productId: pid,
      variantId: vid,
      name: resolvedProductName,
      variantName: resolvedVariantName,
      sku:
          _str(
            pr['sku'] ?? variantInfos['sku'] ?? prodObj['sku'] ?? pr['barcode'],
          ) ??
          vMeta?.sku ??
          productLookup[pid]?.sku ??
          '',
      barcode:
          _str(
            pr['barcode'] ??
                variantInfos['barcode'] ??
                prodObj['barcode'] ??
                pr['sku'],
          ) ??
          '',
      category: _str(pr['category'] ?? prodObj['category']),
      unit: _str(pr['unit'] ?? _asMap(pr['unit_infos'])['name']) ?? 'pc',
      quantity:
          _toDouble(
            stockInfos['stocks'] ??
                qtyObj['ordered'] ??
                pr['stocks'] ??
                pr['quantity'] ??
                pr['qty'],
          ) ??
          0.0,
      receivedQty:
          _toDouble(
            pr['received_stocks'] ??
                pr['received_qty'] ??
                pr['received_quantity'],
          ) ??
          0.0,
      returnedQty:
          _toDouble(
            qtyObj['returned'] ?? pr['returned_quantity'] ?? pr['returned_qty'],
          ) ??
          0.0,
      stocksBefore: _toDouble(
        stockInfos['stocks_before'] ?? pr['stocks_before'],
      ),
      buyPrice: _toDouble(pricing['buy_price'] ?? pr['buy_price']) ?? 0.0,
      sellingPrice: resolvedSellPrice,
      mrp: resolvedMrp,
      gstRate: resolvedGstRate,
      allocatedCharge:
          _toDouble(
            pricing['allocated_additional_charge'] ??
                pr['allocated_additional_charge'] ??
                pr['allocated_charge'],
          ) ??
          0.0,
      landedCostPerUnit:
          _toDouble(
            pricing['landed_cost_per_unit'] ??
                pricing['effective_unit_cost'] ??
                pr['landed_cost_per_unit'] ??
                pr['effective_unit_cost'],
          ) ??
          0.0,
      batchTracking: hasBatch,
      batchId: _str(batchInfos['id'] ?? pr['batch_id']),
      batchNumber: batchNum,
      mfgDate:
          (batchInfos['mfg_date'] ?? batchInfos['manufacturing_date']) != null
          ? _parseDate(
              batchInfos['mfg_date'] ?? batchInfos['manufacturing_date'],
            )
          : null,
      expDate: (batchInfos['exp_date'] ?? batchInfos['expiry_date']) != null
          ? _parseDate(batchInfos['exp_date'] ?? batchInfos['expiry_date'])
          : null,
      serialTracking:
          (pr['has_serialno'] as bool?) ??
          (pr['serial_tracking'] as bool?) ??
          serials.isNotEmpty,
      serialNumbers: serials,
      storageLocation: _str(
        storageInfos['name'] ??
            _asMap(pr['inventory'])['storage_location'] ??
            pr['storage_location'] ??
            datas['storage_location'],
      ),
      reorderPoint: _toDouble(
        _asMap(pr['reorder_point_infos'])['reorder_point'] ??
            _asMap(pr['reorder_levels'])['offline'] ??
            pr['offline_rop'] ??
            pr['reorder_point'],
      ),
    );
  }

  static PurchaseReturnModel purchaseReturnFromBackendJson(
    Map<String, dynamic> ret, {
    GstPricingMode gstMode = GstPricingMode.inclusive,
  }) {
    final payInfo = _asMap(ret['payment_infos']);
    final rawItems = (ret['items'] ?? ret['return_items'] ?? const []) as List?;
    final items = (rawItems ?? const []).whereType<Map>().map((raw) {
      final it = _asMap(raw);
      final qty = _toDouble(it['entered_qty'] ?? it['quantity']) ?? 0.0;
      final buyPrice = _toDouble(it['buy_price']) ?? 0.0;
      final gstRate =
          _toDouble(it['gst_percent'] ?? it['gst_rate'] ?? it['gst']) ?? 0.0;
      final total = _toDouble(it['refund_amount']) ?? _round2(qty * buyPrice);
      var gstAmt = _toDouble(it['gst_amount']) ?? 0.0;
      if (gstAmt <= 0 && gstRate > 0) {
        final itemBase = qty * buyPrice;
        if (gstMode == GstPricingMode.inclusive) {
          final taxableItem = _round2(itemBase / (1.0 + gstRate / 100.0));
          gstAmt = math.max(0.0, _round2(itemBase - taxableItem));
        } else {
          var uGross = buyPrice * (1.0 + gstRate / 100.0);
          if ((uGross - uGross.round()).abs() < 0.01) {
            uGross = uGross.roundToDouble();
          }
          final lTot = _round2(qty * uGross);
          gstAmt = math.max(0.0, _round2(lTot - itemBase));
        }
      }
      return PurchaseReturnItemModel(
        purchaseItemId: _str(it['purchase_item_id']) ?? '',
        productId: _str(it['product_id']) ?? '',
        variantId: _str(it['variant_id']),
        productName: _str(it['product_name'] ?? it['name']) ?? 'Item',
        unit: _str(it['entered_unit'] ?? it['unit']) ?? 'pc',
        returnedQty: qty,
        unitBuyPrice: buyPrice,
        gstRate: gstRate,
        baseAmount: math.max(0.0, _round2(total - gstAmt)),
        gstAmount: gstAmt,
        lineReturnTotal: total,
      );
    }).toList();

    final returnValue =
        _toDouble(
          payInfo['return_value'] ??
              ret['total_refund_amount'] ??
              ret['refund_amount'],
        ) ??
        items.fold<double>(0.0, (s, i) => s + i.lineReturnTotal);
    final gstAmt =
        _toDouble(
          payInfo['total_gst_amount'] ??
              payInfo['gst_amount'] ??
              ret['total_gst_amount'],
        ) ??
        items.fold<double>(0.0, (s, i) => s + i.gstAmount);
    final adjusted = _toDouble(payInfo['adjusted_against_outstanding']) ?? 0.0;
    final cashRefund =
        _toDouble(payInfo['cash_refund']) ??
        math.max(0.0, returnValue - adjusted);

    return PurchaseReturnModel(
      id: _str(ret['id']) ?? '',
      uiId: _str(ret['ui_id']) ?? '',
      purchaseId: _str(ret['purchase_id']) ?? '',
      supplierId: _str(ret['supplier_id']) ?? '',
      status: _str(ret['status']) ?? 'COMPLETED',
      reason: _str(payInfo['reason'] ?? ret['reason']) ?? '',
      notes: _str(ret['notes']),
      items: items,
      baseAmount: math.max(0.0, returnValue - gstAmt),
      gstAmount: gstAmt,
      returnValue: returnValue,
      adjustedAgainstOutstanding: adjusted,
      cashRefund: cashRefund,
      refundMethod: _parsePaymentMethod(
        _str(payInfo['method'] ?? payInfo['mode'] ?? payInfo['payment_method']),
      ),
      createdAt: _parseDate(ret['created_at'] ?? ret['date']),
    );
  }

  static Map<String, dynamic> toCreatePayload(
    PurchaseModel purchase, {
    required String shopId,
    String typeOverride = 'DIRECT',
    List<CustomFieldDefinition> definitions = const [],
    bool asDraft = false,
  }) {
    final isDraft = asDraft || purchase.status == PurchaseStatus.draft;
    return <String, dynamic>{
      'shop_id': shopId,
      'supplier_id': purchase.supplierId,
      'invoice_no': purchase.invoiceNo.trim().toUpperCase(),
      'invoice_date': _formatYmd(purchase.purchaseDate),
      'gst_type': purchase.gstMode == GstPricingMode.inclusive
          ? 'INCLUSIVE'
          : 'EXCLUSIVE',
      'split_type': _splitTypeApi(purchase.chargeAllocationMethod),
      'transport_charge': _round2(purchase.transportCharge),
      'other_charge': _round2(purchase.otherCharge),
      'paid_amount': purchase.paymentMethod == PurchasePaymentMethod.none
          ? 0.0
          : _round2(purchase.paidAmount),
      'payment_method': paymentMethodApi(purchase.paymentMethod),
      if (isDraft) 'status': 'DRAFT',
      if (isDraft) 'is_draft': true,
      if ((purchase.notes ?? '').trim().isNotEmpty)
        'note': purchase.notes!.trim(),
      'items': purchase.items
          .map((item) => _itemPayload(purchase, item))
          .toList(),
    };
  }

  static Map<String, dynamic> toUpdatePayload(
    PurchaseModel purchase, {
    required String shopId,
    String? typeOverride,
    List<CustomFieldDefinition> definitions = const [],
    bool asDraft = false,
  }) {
    final isDraft = asDraft || purchase.status == PurchaseStatus.draft;
    return <String, dynamic>{
      'invoice_date': _formatYmd(purchase.purchaseDate),
      'gst_type': purchase.gstMode == GstPricingMode.inclusive
          ? 'INCLUSIVE'
          : 'EXCLUSIVE',
      'split_type': _splitTypeApi(purchase.chargeAllocationMethod),
      'transport_charge': _round2(purchase.transportCharge),
      'other_charge': _round2(purchase.otherCharge),
      'paid_amount': purchase.paymentMethod == PurchasePaymentMethod.none
          ? 0.0
          : _round2(purchase.paidAmount),
      'payment_method': paymentMethodApi(purchase.paymentMethod),
      if (isDraft) 'status': 'DRAFT',
      if (isDraft) 'is_draft': true,
      if ((purchase.notes ?? '').trim().isNotEmpty)
        'note': purchase.notes!.trim(),
      'items': purchase.items
          .map((item) => _itemPayload(purchase, item))
          .toList(),
    };
  }

  /// Builds a minimal safe PATCH payload matching React `planSafePurchaseEdit`.
  /// When `includesItems` is false, omits `items`, charges, and tax settings so
  /// the backend preserves existing item GST percentages and financial totals.
  static Map<String, dynamic> toSafeUpdatePayload({
    required PurchaseModel purchase,
    required PurchaseModel original,
    required bool includesItems,
  }) {
    final patch = <String, dynamic>{};
    final origDate = _formatYmd(original.purchaseDate);
    final nextDate = _formatYmd(purchase.purchaseDate);
    final nextPaid = purchase.paymentMethod == PurchasePaymentMethod.none
        ? 0.0
        : _round2(purchase.paidAmount);
    final origPaid = original.paymentMethod == PurchasePaymentMethod.none
        ? 0.0
        : _round2(original.paidAmount);
    final nextNote = (purchase.notes ?? '').trim();
    final origNote = (original.notes ?? '').trim();

    if (!includesItems) {
      if (nextDate != origDate) patch['invoice_date'] = nextDate;
      if ((nextPaid - origPaid).abs() > 0.005) patch['paid_amount'] = nextPaid;
      if (purchase.paymentMethod != original.paymentMethod) {
        patch['payment_method'] = paymentMethodApi(purchase.paymentMethod);
      }
      if (nextNote != origNote) {
        patch['note'] = nextNote.isEmpty ? null : nextNote;
      }
      return patch;
    }

    return <String, dynamic>{
      'invoice_date': nextDate,
      'gst_type': purchase.gstMode == GstPricingMode.inclusive
          ? 'INCLUSIVE'
          : 'EXCLUSIVE',
      'split_type': _splitTypeApi(purchase.chargeAllocationMethod),
      'transport_charge': _round2(purchase.transportCharge),
      'other_charge': _round2(purchase.otherCharge),
      'paid_amount': nextPaid,
      'payment_method': paymentMethodApi(purchase.paymentMethod),
      if (nextNote.isNotEmpty) 'note': nextNote,
      'items': purchase.items
          .map((item) => _itemPayload(purchase, item))
          .toList(),
    };
  }

  static String _splitTypeApi(ChargeAllocationMethod method) {
    switch (method) {
      case ChargeAllocationMethod.byUnit:
        return 'UNIT';
      case ChargeAllocationMethod.byValue:
        return 'VALUE';
      case ChargeAllocationMethod.equally:
      case ChargeAllocationMethod.none:
        return 'EQUAL';
    }
  }

  static String paymentMethodApi(PurchasePaymentMethod method) {
    switch (method) {
      case PurchasePaymentMethod.none:
        return 'NONE';
      case PurchasePaymentMethod.cash:
        return 'CASH';
      case PurchasePaymentMethod.upi:
        return 'UPI';
      case PurchasePaymentMethod.card:
        return 'CARD';
      case PurchasePaymentMethod.bank:
        return 'BANK';
      case PurchasePaymentMethod.cheque:
        return 'BANK';
    }
  }

  static Map<String, dynamic> _itemPayload(
    PurchaseModel purchase,
    PurchaseItemModel item,
  ) {
    // Backend stores and interprets buy_price / offline_sell_price verbatim in
    // the request's `gst_type` (matching React PurchaseForm.tsx:827-828).
    // Stripping GST here while sending `gst_type: 'INCLUSIVE'` caused double-stripping.
    final buyPrice = _round2(item.buyPrice);
    final sellPrice = _round2(item.sellingPrice);

    final qty = item.quantity.round();
    final batches = <Map<String, dynamic>>[];
    if (item.batchTracking &&
        (item.batchNumber ?? '').trim().isNotEmpty &&
        qty > 0) {
      batches.add(<String, dynamic>{
        'batch_name': item.batchNumber!.trim(),
        if (item.mfgDate != null) 'mfg_date': _formatYmd(item.mfgDate!),
        if (item.expDate != null) 'expiry_date': _formatYmd(item.expDate!),
        'qty': qty,
        if (item.serialNumbers.isNotEmpty) 'serial_numbers': item.serialNumbers,
      });
    }

    return <String, dynamic>{
      'product_id': item.productId,
      if ((item.variantId ?? '').trim().isNotEmpty)
        'variant_id': item.variantId,
      'qty': qty,
      'buy_price': buyPrice,
      'offline_sell_price': sellPrice,
      if (item.reorderPoint != null && item.reorderPoint! > 0)
        'offline_rop': item.reorderPoint!.round(),
      if ((item.storageLocation ?? '').trim().isNotEmpty)
        'storage_location': item.storageLocation!.trim(),
      if (batches.isNotEmpty) 'batches': batches,
      // Send serials inside the batch entry for batch+serial items so backend
      // does not double-count top-level + batch serial_numbers (causes 422).
      if (batches.isEmpty && item.serialNumbers.isNotEmpty)
        'serial_numbers': item.serialNumbers,
    };
  }

  static Map<String, dynamic> toProductionPayload(
    PurchaseModel production, {
    required String shopId,
    required String location,
    required String supervisor,
    required String referenceNo,
    required String batchNo,
    required String productionStatus,
    required Map<String, double> productionCosts,
  }) {
    final totalProdCosts = productionCosts.values.fold<double>(
      0.0,
      (a, b) => a + b,
    );
    final totalExtraCharges =
        totalProdCosts + production.transportCharge + production.otherCharge;
    final totalQty = production.items.fold<double>(
      0.0,
      (a, i) => a + i.quantity,
    );
    final totalBaseVal = production.items.fold<double>(
      0.0,
      (a, i) => a + (i.quantity * i.buyPrice),
    );

    final products = production.items.map((item) {
      double allocPerUnit = 0.0;
      if (totalExtraCharges > 0 && item.quantity > 0) {
        switch (production.chargeAllocationMethod) {
          case ChargeAllocationMethod.byValue:
            if (totalBaseVal > 0) {
              final share =
                  ((item.quantity * item.buyPrice) / totalBaseVal) *
                  totalExtraCharges;
              allocPerUnit = share / item.quantity;
            }
            break;
          case ChargeAllocationMethod.byUnit:
            if (totalQty > 0) {
              allocPerUnit = totalExtraCharges / totalQty;
            }
            break;
          case ChargeAllocationMethod.equally:
            if (production.items.isNotEmpty) {
              allocPerUnit =
                  (totalExtraCharges / production.items.length) / item.quantity;
            }
            break;
          case ChargeAllocationMethod.none:
            allocPerUnit = 0.0;
            break;
        }
      }
      final netCost = _round2(item.buyPrice + allocPerUnit);
      return <String, dynamic>{
        'inventory_id': item.productId,
        'product_id': item.productId,
        if (item.variantId != null && item.variantId!.isNotEmpty)
          'variant_id': item.variantId,
        'name': item.name,
        if (item.barcode.isNotEmpty) 'barcode': item.barcode,
        'quantity': item.quantity,
        'received_qty': item.quantity,
        'buy_price': _round2(item.buyPrice),
        'net_cost': netCost,
        'sell_price': _round2(item.sellingPrice),
        if (item.mrp != null) 'mrp': item.mrp,
        'unit': item.unit,
        'gst':
            '${item.gstRate.toStringAsFixed(item.gstRate % 1 == 0 ? 0 : 2)}%',
        'batch_tracking': item.batchTracking,
        'serial_tracking': item.serialTracking,
        if (item.batchNumber != null && item.batchNumber!.isNotEmpty)
          'batch_number': item.batchNumber,
        if (item.mfgDate != null)
          'manufacturing_date': _formatYmd(item.mfgDate!),
        if (item.expDate != null) 'expiry_date': _formatYmd(item.expDate!),
        if (item.serialNumbers.isNotEmpty)
          'serial_numbers': item.serialNumbers.map((s) => {'name': s}).toList(),
        if (item.storageLocation != null && item.storageLocation!.isNotEmpty)
          'storage_location': item.storageLocation,
        if (item.reorderPoint != null) 'reorder_point': item.reorderPoint,
      };
    }).toList();

    return <String, dynamic>{
      'shop_id': shopId,
      'type': 'PRODUCTION',
      'supplier_id': 'INTERNAL_PRODUCTION',
      'status': production.status == PurchaseStatus.draft
          ? 'DRAFT'
          : 'COMPLETED',
      'calculation_infos': {
        'distribute_by': chargeMethodApiValue(
          production.chargeAllocationMethod,
        ),
        'divided_by': _splitTypeApi(production.chargeAllocationMethod),
        'gst_type': production.gstMode == GstPricingMode.inclusive
            ? 'inclusive'
            : 'exclusive',
      },
      'charges_infos': {
        'transport_charge': production.transportCharge,
        'other_charge': production.otherCharge,
      },
      'paid_amount': _round2(production.paidAmount),
      'purchase_date': _formatYmd(production.purchaseDate),
      'datas': {
        'supplier_name': 'Internal Workshop',
        'productionDetails': {
          'location': location.trim(),
          'supervisor': supervisor.trim(),
          'date': _formatYmd(production.purchaseDate),
          'referenceNo': referenceNo.trim(),
          'batchNo': batchNo.trim(),
          'status': productionStatus,
          'notes': production.notes ?? '',
        },
        'productionCosts': productionCosts,
        'charges': {
          'transport': production.transportCharge,
          'other': production.otherCharge,
        },
        'payment': {
          'method': production.paymentMethod.label,
          'amountPaid': _round2(production.paidAmount),
        },
        if (location.trim().isNotEmpty) 'storage_location': location.trim(),
      },
      'products': products,
    };
  }
}
