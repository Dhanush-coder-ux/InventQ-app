import '../data/models/order_model.dart';
import '../data/models/return_request_model.dart';

const Set<String> returnDisallowedStatuses = {
  'CANCELED',
  'CANCELLED',
  'REFUNDED',
  'REJECTED',
};

/// Returns true if a return request is disallowed for [status].
bool isReturnDisallowedStatus(String? status) =>
    returnDisallowedStatuses.contains((status ?? '').trim().toUpperCase());

/// Strips redundant "variant :", "varient :", "vairent :" labels from variant
/// text or product names, matching React `cleanVariantText`.
String cleanVariantText(String? text) {
  if (text == null) return '';
  var s = text.trim();
  if (s.isEmpty) return '';

  // 1. Strip redundant variant/varient/vairent prefix followed by :, -, or =
  s = s.replaceAll(
    RegExp(r'\b(?:variant|varient|vairent)\s*[:=-]\s*', caseSensitive: false),
    '',
  );

  // 2. Strip isolated variant/varient/vairent inside () or []
  s = s.replaceAll(
    RegExp(r'\s*[\(\[]\s*(?:variant|varient|vairent)\s*[\)\]]',
        caseSensitive: false),
    '',
  );

  // 3. Clean up leftover empty parentheses or brackets
  s = s.replaceAll(RegExp(r'\s*[\(\[]\s*[\)\]]'), '');

  // 4. If the entire remaining text is just variant/varient/vairent, clear it
  if (RegExp(r'^(?:variant|varient|vairent)$', caseSensitive: false)
      .hasMatch(s.trim())) {
    return '';
  }

  return s.trim();
}

class CancelledAttribution {
  final String? cancelledBy;
  final String? cancelledBySource;
  final String? cancelledByUser;

  const CancelledAttribution({
    this.cancelledBy,
    this.cancelledBySource,
    this.cancelledByUser,
  });
}

/// Resolves who cancelled/rejected an order from status_history and
/// additional_infos, matching React `resolveCancelledInfo`.
CancelledAttribution resolveCancelledInfo({
  required String status,
  Map<String, dynamic>? additionalInfos,
  List<OrderStatusHistoryEntry> statusHistory = const [],
  String? statusUpdatedBy,
}) {
  final normStatus = status.trim().toUpperCase();
  if (!const {'CANCELED', 'CANCELLED', 'REFUNDED', 'REJECTED'}
      .contains(normStatus)) {
    return const CancelledAttribution();
  }

  final add = additionalInfos ?? const <String, dynamic>{};
  OrderStatusHistoryEntry? cancelEntry;
  for (final h in statusHistory.reversed) {
    final to = h.toStatus.trim().toUpperCase();
    if (to == 'CANCELED' || to == 'CANCELLED' || to == 'REJECTED') {
      cancelEntry = h;
      break;
    }
  }

  final rawSource = (add['cancelled_by_source'] ??
          add['canceled_by_source'] ??
          cancelEntry?.cancelledBySource ??
          '')
      .toString()
      .trim()
      .toUpperCase();

  final rawActor = (add['cancelled_by'] ??
          add['cancelled_by_label'] ??
          cancelEntry?.cancelledByLabel ??
          '')
      .toString()
      .trim()
      .toUpperCase();

  final rawUser = (add['cancelled_by_user'] ??
          add['canceled_by'] ??
          cancelEntry?.updatedBy ??
          statusUpdatedBy ??
          add['status_updated_by'])
      ?.toString();

  if (rawSource.contains('DIGITAL') ||
      rawSource.contains('CUSTOMER') ||
      rawActor == 'CUSTOMER' ||
      rawActor == 'CANCELLED BY CUSTOMER') {
    return CancelledAttribution(
      cancelledBy: 'Customer',
      cancelledBySource: 'DIGITAL_STORE',
      cancelledByUser: rawUser,
    );
  }

  if (rawSource.contains('INVENTQ') || rawActor.contains('INVENTQ')) {
    return CancelledAttribution(
      cancelledBy: 'InventQ (Manual)',
      cancelledBySource: 'INVENTQ',
      cancelledByUser: rawUser,
    );
  }

  return CancelledAttribution(
    cancelledBy: rawUser != null && rawUser.isNotEmpty ? 'InventQ (Manual)' : null,
    cancelledBySource: rawUser != null && rawUser.isNotEmpty ? 'INVENTQ' : null,
    cancelledByUser: rawUser,
  );
}

class OrderBillingBreakdown {
  final double baseSubtotal;
  final double gstAmount;
  final double cgst;
  final double sgst;
  final double deliveryCharge;
  final double discount;
  final double grandTotal;
  final String gstPercentLabel;

  const OrderBillingBreakdown({
    required this.baseSubtotal,
    required this.gstAmount,
    required this.cgst,
    required this.sgst,
    required this.deliveryCharge,
    required this.discount,
    required this.grandTotal,
    required this.gstPercentLabel,
  });
}

double _round2(double value) => (value * 100).roundToDouble() / 100.0;

/// Computes base subtotal, GST split (CGST/SGST), and grand total matching
/// React `parseOrderForDetail` + `OrderDetailView`.
OrderBillingBreakdown computeOrderBillingBreakdown({
  required List<OrderItemModel> items,
  double? explicitSubtotal,
  double? explicitGstAmount,
  double? explicitCgst,
  double? explicitSgst,
  double deliveryCharge = 0.0,
  double discount = 0.0,
  double? explicitGrandTotal,
}) {
  final itemsGstSum = items.fold<double>(0.0, (sum, it) => sum + it.gstAmount);
  final effectiveGst = _round2(
    (explicitGstAmount != null && explicitGstAmount > 0)
        ? explicitGstAmount
        : itemsGstSum,
  );

  final itemsTotalSum = items.fold<double>(0.0, (sum, it) => sum + it.total);
  var baseSubtotal = explicitSubtotal ??
      (itemsTotalSum - effectiveGst).clamp(0.0, double.infinity);

  // Guard against subtotal passed as inclusive of GST (matching React OrderDetailView)
  if (effectiveGst > 0 &&
      explicitGrandTotal != null &&
      explicitGrandTotal > 0 &&
      (baseSubtotal - explicitGrandTotal).abs() < 1.0) {
    baseSubtotal = (baseSubtotal - effectiveGst).clamp(0.0, double.infinity);
  }
  baseSubtotal = _round2(baseSubtotal);

  final cgst = _round2(explicitCgst ?? (effectiveGst / 2.0));
  final sgst = _round2(explicitSgst ?? (effectiveGst / 2.0));

  final computedGrand =
      _round2(baseSubtotal + effectiveGst + deliveryCharge - discount);
  final grandTotal = (explicitGrandTotal != null && explicitGrandTotal > 0)
      ? _round2(explicitGrandTotal)
      : computedGrand;

  final positiveRates = items
      .map((it) => it.gstRate)
      .where((r) => r > 0)
      .toSet()
      .toList()
    ..sort();
  final gstLabel = positiveRates.map((r) {
    final formatted = r == r.truncateToDouble() ? '${r.toInt()}%' : '$r%';
    return formatted;
  }).join(', ');

  return OrderBillingBreakdown(
    baseSubtotal: baseSubtotal,
    gstAmount: effectiveGst,
    cgst: cgst,
    sgst: sgst,
    deliveryCharge: _round2(deliveryCharge),
    discount: _round2(discount),
    grandTotal: grandTotal,
    gstPercentLabel: gstLabel,
  );
}

/// Evaluates whether an order has returns or partial returns based on item
/// returned quantities and accepted return requests.
({bool hasReturn, bool isPartiallyReturned}) evaluateOrderReturnFlags({
  required OrderStatus status,
  required List<OrderItemModel> items,
  required List<CustomerReturnRequest> returnRequests,
  bool hasDirectReturns = false,
}) {
  final hasAcceptedReq = returnRequests.any(
    (rr) => rr.status == ReturnRequestStatus.accepted,
  );
  final hasItemReturn = items.any((it) => it.isReturned);
  final hasReturn = status == OrderStatus.refunded ||
      hasDirectReturns ||
      hasAcceptedReq ||
      hasItemReturn;

  if (!hasReturn ||
      status == OrderStatus.refunded ||
      items.isEmpty) {
    return (hasReturn: hasReturn, isPartiallyReturned: false);
  }

  final reqQtyByKey = <String, double>{};
  for (final rr in returnRequests) {
    if (rr.status != ReturnRequestStatus.accepted) continue;
    for (final rItem in rr.items) {
      if (rItem.orderItemId.isNotEmpty) {
        final k = 'id:${rItem.orderItemId.toLowerCase()}';
        reqQtyByKey[k] = (reqQtyByKey[k] ?? 0) + rItem.quantity;
      }
      if (rItem.productId.isNotEmpty) {
        final k = 'prod:${rItem.productId.toLowerCase()}';
        reqQtyByKey[k] = (reqQtyByKey[k] ?? 0) + rItem.quantity;
      }
    }
  }

  final allItemsFullyReturned = items.every((it) {
    final s = (it.status ?? '').toUpperCase();
    if (s == 'RETURNED' || s == 'REFUNDED') return true;
    final reqRet = reqQtyByKey['id:${it.id.toLowerCase()}'] ??
        reqQtyByKey['prod:${it.productId.toLowerCase()}'] ??
        0.0;
    final maxRet =
        it.returnedQuantity > reqRet ? it.returnedQuantity : reqRet;
    return maxRet >= it.quantity;
  });

  return (hasReturn: hasReturn, isPartiallyReturned: !allItemsFullyReturned);
}
