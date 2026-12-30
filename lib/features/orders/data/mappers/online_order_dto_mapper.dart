import 'dart:convert';
import '../../utils/order_detail_parser.dart';
import '../models/order_model.dart';
import '../models/return_request_model.dart';

/// Bidirectional DTO mapper translating `Hyperlocal-Order-Service` online orders
/// and return-request payloads to Flutter [OrderModel] & [CustomerReturnRequest].
class OnlineOrderDtoMapper {
  OnlineOrderDtoMapper._();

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

  static Map<String, double> _extractPaymentInfos(dynamic raw) {
    final map = <String, double>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final k = entry.key.toString().trim().toUpperCase();
        final v = entry.value is Map
            ? _toDouble(_asMap(entry.value)['amount'] ?? _asMap(entry.value)['value'])
            : _toDouble(entry.value);
        if (k.isNotEmpty && v != null && v > 0) {
          map[k] = (map[k] ?? 0.0) + v;
        }
      }
    } else if (raw is List) {
      for (final item in raw.whereType<Map>()) {
        final m = _asMap(item);
        final mode = _str(m['mode'] ?? m['method'] ?? m['type'])?.toUpperCase();
        final amt = _toDouble(m['amount'] ?? m['value']);
        if (mode != null && amt != null && amt > 0) {
          map[mode] = (map[mode] ?? 0.0) + amt;
        }
      }
    }
    return map;
  }

  static OrderModel orderFromBackendJson(
    Map<String, dynamic> json, {
    List<CustomerReturnRequest>? linkedReturns,
  }) {
    final calc = _asMap(json['calculation_infos']);
    final charges = _asMap(json['charges_infos']);
    final additional = _asMap(json['additional_infos']);
    final onlineRaw = _asMap(json['online_details'] ?? json['delivery_infos']);
    final custInfos = _asMap(json['customer_infos'] ?? json['customer']);

    final rawItems = (json['items'] ?? calc['items'] ?? const []) as List?;
    final items = (rawItems ?? const []).whereType<Map>().map((raw) {
      final m = _asMap(raw);
      final variantInfos = _asMap(m['variant_infos'] ?? m['variant_info']);
      final rawSerials = m['serialno_infos'] ??
          m['serialno_info'] ??
          m['serial_numbers'];
      final serials = <String>[];
      if (rawSerials is List) {
        for (final s in rawSerials) {
          if (s is String && s.trim().isNotEmpty) {
            serials.add(s.trim());
          } else if (s is Map) {
            final sm = _asMap(s);
            final val = _str(sm['name'] ?? sm['serial_number'] ?? sm['serialno']);
            if (val != null) serials.add(val);
          }
        }
      }

      final qty = _toDouble(m['quantity'] ?? m['qty']) ?? 1.0;
      final inclusive = _toDouble(
            m['inclusive_price'] ??
                m['unit_price'] ??
                m['sell_price'] ??
                m['price'],
          ) ??
          0.0;
      final total = _toDouble(
            m['total'] ?? m['final_inclusive'] ?? m['total_amount'],
          ) ??
          (inclusive * qty);
      final gstRate =
          _toDouble(m['gst_percent'] ?? m['gst_rate'] ?? m['gst']) ?? 0.0;
      final gstAmt = _toDouble(m['gst_amount']) ??
          (gstRate > 0 ? total - (total / (1 + gstRate / 100)) : 0.0);
      final base = _toDouble(m['base_price'] ?? m['taxable_value']) ??
          (qty > 0 ? (total - gstAmt) / qty : inclusive);

      return OrderItemModel(
        id: _str(m['id'] ?? m['order_item_id']) ?? '',
        productId: _str(m['product_id'] ?? m['inventory_id']) ?? '',
        name: cleanVariantText(
          _str(m['name'] ?? m['product_name']) ?? 'Product Item',
        ),
        variantId: _str(m['variant_id'] ?? variantInfos['id']),
        variantName: cleanVariantText(
          _str(
            m['variant_name'] ??
                variantInfos['variant_name'] ??
                variantInfos['name'],
          ),
        ),
        batchId: _str(m['batch_id'] ?? _asMap(m['batch_infos'])['id']),
        barcode: _str(m['barcode'] ?? m['sku']) ?? '',
        quantity: qty,
        returnedQuantity: _toDouble(m['returned_quantity'] ?? m['returned_qty']) ?? 0.0,
        basePrice: base,
        inclusivePrice: inclusive,
        total: total,
        gstRate: gstRate,
        gstAmount: gstAmt,
        unit: _str(m['unit'] ?? m['entered_unit']) ?? 'pcs',
        hsnCode: _str(m['hsn_code'] ?? m['hsn']) ?? '',
        hasSerialNo: (m['has_serialno'] as bool?) ??
            (m['serial_tracking'] as bool?) ??
            serials.isNotEmpty,
        serialNumbers: serials,
        status: _str(m['status']),
      );
    }).toList();

    final status = OrderStatus.fromString(_str(json['status']));
    final historyRaw = (json['status_history'] as List?) ?? const [];
    final statusHistory = historyRaw
        .whereType<Map>()
        .map((e) => OrderStatusHistoryEntry.fromJson(_asMap(e)))
        .toList();

    final cancelled = resolveCancelledInfo(
      status: status.apiValue,
      additionalInfos: additional,
      statusHistory: statusHistory,
      statusUpdatedBy: _str(json['status_updated_by']),
    );

    final paymentInfos = _extractPaymentInfos(
      json['payment_infos'] ?? json['payments'],
    );

    final customerName = _str(
          onlineRaw['customer_name'] ??
              onlineRaw['name'] ??
              json['customer_name'] ??
              custInfos['name'] ??
              additional['customer_name'] ??
              json['name'],
        ) ??
        'Online Customer';
    final customerPhone = _str(
          onlineRaw['phone'] ??
              json['phone'] ??
              custInfos['mobile_number'] ??
              custInfos['phone'] ??
              additional['customer_phone'],
        ) ??
        '';

    OrderOnlineDetails? onlineDetails;
    if (onlineRaw.isNotEmpty ||
        _str(json['full_address']) != null ||
        _str(json['city']) != null) {
      onlineDetails = OrderOnlineDetails(
        customerName: customerName,
        phone: customerPhone,
        fullAddress: _str(onlineRaw['full_address'] ?? json['full_address']),
        city: _str(onlineRaw['city'] ?? json['city']),
        state: _str(onlineRaw['state'] ?? json['state']),
        pincode: _str(
          onlineRaw['pincode'] ?? onlineRaw['zipcode'] ?? json['pincode'],
        ),
        deliverySlot: _str(onlineRaw['delivery_slot'] ?? json['delivery_slot']),
        notes: _str(onlineRaw['notes'] ?? additional['notes']),
      );
    }

    final grandTotal = _toDouble(
          json['total_sellprice'] ??
              calc['total'] ??
              calc['grand_total'] ??
              json['grand_total'] ??
              json['total_amount'],
        ) ??
        items.fold<double>(0.0, (s, i) => s + i.total);
    final gstAmount = _toDouble(calc['gst_amount'] ?? json['gst_amount']) ?? 0.0;
    final deliveryCharge = _toDouble(
          charges['delivery_charge'] ?? json['delivery_charge'],
        ) ??
        0.0;
    final discount = _toDouble(
          calc['total_discount_given'] ?? json['discount'],
        ) ??
        0.0;
    final subtotal = _toDouble(calc['taxable_amount'] ?? calc['subtotal']) ??
        (grandTotal - gstAmount);

    final reqs = linkedReturns ?? const <CustomerReturnRequest>[];
    final flags = evaluateOrderReturnFlags(
      status: status,
      items: items,
      returnRequests: reqs,
      hasDirectReturns: (json['has_return'] as bool?) ??
          ((json['returns'] as List?)?.isNotEmpty ?? false),
    );

    return OrderModel(
      id: _str(json['id'] ?? json['order_id']) ?? '',
      uiId: _str(json['ui_id'] ?? json['invoice_no']) ?? '',
      shopId: _str(json['shop_id']) ?? '',
      customerId: _str(json['customer_id']),
      customerName: customerName,
      customerPhone: customerPhone,
      status: status,
      origin: (_str(json['origin'] ?? json['order_origin']) ?? 'ONLINE')
          .toUpperCase(),
      createdAt: _parseDate(json['created_at'] ?? json['date']),
      updatedAt: _parseDate(json['updated_at'] ?? json['created_at']),
      items: items,
      subtotal: subtotal,
      gstAmount: gstAmount,
      gstPercentLabel: _str(calc['gst_percent_label']) ?? '',
      cgst: gstAmount / 2,
      sgst: gstAmount / 2,
      deliveryCharge: deliveryCharge,
      discount: discount,
      grandTotal: grandTotal,
      paymentMethod: paymentInfos.isNotEmpty
          ? paymentInfos.keys.first
          : (_str(json['payment_method']) ?? 'UPI'),
      paymentInfos: paymentInfos,
      deliveryCode: _str(json['delivery_code'] ?? json['delivery_otp']),
      onlineDetails: onlineDetails,
      statusUpdatedBy: _str(json['status_updated_by']),
      cancelledBy: cancelled.cancelledBy,
      cancelledBySource: cancelled.cancelledBySource,
      cancelledByUser: cancelled.cancelledByUser,
      statusHistory: statusHistory,
      returnRequests: reqs,
      hasReturn: flags.hasReturn,
      isPartiallyReturned: flags.isPartiallyReturned,
      stockDeducted: (json['stock_deducted'] as bool?) ??
          status != OrderStatus.pending,
    );
  }

  static CustomerReturnRequest returnRequestFromBackendJson(
    Map<String, dynamic> json,
  ) {
    final rawItems = (json['items'] as List?) ?? const [];
    final items = rawItems
        .whereType<Map>()
        .map((e) => CustomerReturnRequestItem.fromJson(_asMap(e)))
        .toList();

    final historyRaw = (json['status_history'] as List?) ?? const [];
    final history = historyRaw
        .whereType<Map>()
        .map((e) => ReturnStatusHistoryEntry.fromJson(_asMap(e)))
        .toList();

    return CustomerReturnRequest(
      id: _str(json['id']) ?? '',
      orderId: _str(json['order_id']) ?? '',
      orderUiId: _str(json['order_ui_id'] ?? json['ui_id']) ?? '',
      shopId: _str(json['shop_id']) ?? '',
      customerId: _str(json['customer_id']),
      customerName: _str(json['customer_name']) ?? 'Customer',
      customerPhone: _str(json['customer_phone']) ?? '',
      customerEmail: _str(json['customer_email']),
      items: items,
      description: _str(json['description']) ?? '',
      status: ReturnRequestStatus.fromString(_str(json['status'])),
      adminNotes: _str(json['admin_notes']),
      statusHistory: history,
      createdAt: _parseDate(json['created_at'] ?? json['date']),
      updatedAt: _parseDate(json['updated_at'] ?? json['created_at']),
    );
  }
}
