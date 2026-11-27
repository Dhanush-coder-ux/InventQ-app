import '../../../billing/data/models/cart_item_model.dart';
import '../../../billing/data/models/payment_split_model.dart';

enum ReturnMode { refund, exchange }

enum ReturnReason {
  damaged,
  wrongItem,
  customerRequest,
  sizeIssue,
  other;

  String get displayName {
    switch (this) {
      case ReturnReason.damaged:
        return 'Damaged Product';
      case ReturnReason.wrongItem:
        return 'Wrong Item Sent';
      case ReturnReason.customerRequest:
        return 'Customer Request';
      case ReturnReason.sizeIssue:
        return 'Size / Fit Issue';
      case ReturnReason.other:
        return 'Other Reason';
    }
  }

  static ReturnReason fromString(String val) {
    final lower = val.toLowerCase().trim();
    if (lower.contains('damage')) return ReturnReason.damaged;
    if (lower.contains('wrong')) return ReturnReason.wrongItem;
    if (lower.contains('size') || lower.contains('fit')) return ReturnReason.sizeIssue;
    if (lower.contains('request')) return ReturnReason.customerRequest;
    return ReturnReason.other;
  }
}

class ReturnItemSelection {
  final String itemId;
  final String productId;
  final double returnQty;
  final String unit;
  final ReturnReason reason;
  final List<String> selectedSerials;
  final Map<String, String> selectedSerialIds;

  const ReturnItemSelection({
    required this.itemId,
    required this.productId,
    required this.returnQty,
    this.unit = 'pcs',
    this.reason = ReturnReason.customerRequest,
    this.selectedSerials = const [],
    this.selectedSerialIds = const {},
  });

  ReturnItemSelection copyWith({
    String? itemId,
    String? productId,
    double? returnQty,
    String? unit,
    ReturnReason? reason,
    List<String>? selectedSerials,
    Map<String, String>? selectedSerialIds,
  }) {
    return ReturnItemSelection(
      itemId: itemId ?? this.itemId,
      productId: productId ?? this.productId,
      returnQty: returnQty ?? this.returnQty,
      unit: unit ?? this.unit,
      reason: reason ?? this.reason,
      selectedSerials: selectedSerials ?? this.selectedSerials,
      selectedSerialIds: selectedSerialIds ?? this.selectedSerialIds,
    );
  }

  Map<String, dynamic> toJson() => {
    'item_id': itemId,
    'product_id': productId,
    'return_qty': returnQty,
    'unit': unit,
    'reason': reason.displayName,
    'selected_serials': selectedSerials,
    if (selectedSerialIds.isNotEmpty) 'selected_serial_ids': selectedSerialIds,
  };
}

class ReturnRequestModel {
  final String orderId;
  final ReturnMode mode;
  final List<ReturnItemSelection> items;
  final List<CartItemModel> replacementItems;
  final List<PaymentSplitModel> settlementPayments;
  final String notes;

  const ReturnRequestModel({
    required this.orderId,
    this.mode = ReturnMode.refund,
    required this.items,
    this.replacementItems = const [],
    this.settlementPayments = const [],
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
    'order_id': orderId,
    'mode': mode == ReturnMode.refund ? 'refund' : 'exchange',
    'items': items.map((i) => i.toJson()).toList(),
    'replacement_items': replacementItems.map((r) => r.toJson()).toList(),
    'settlement_payments': settlementPayments.map((p) => p.toJson()).toList(),
    'notes': notes,
  };
}
