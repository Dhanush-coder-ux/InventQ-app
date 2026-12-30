enum ReturnRequestStatus {
  pending,
  accepted,
  rejected;

  String get apiValue {
    switch (this) {
      case ReturnRequestStatus.pending:
        return 'PENDING';
      case ReturnRequestStatus.accepted:
        return 'ACCEPTED';
      case ReturnRequestStatus.rejected:
        return 'REJECTED';
    }
  }

  String get displayLabel {
    switch (this) {
      case ReturnRequestStatus.pending:
        return 'Pending Review';
      case ReturnRequestStatus.accepted:
        return 'Accepted';
      case ReturnRequestStatus.rejected:
        return 'Rejected';
    }
  }

  static ReturnRequestStatus fromString(String? raw) {
    final s = (raw ?? 'PENDING').trim().toUpperCase();
    if (s == 'ACCEPTED' || s == 'APPROVED') return ReturnRequestStatus.accepted;
    if (s == 'REJECTED') return ReturnRequestStatus.rejected;
    return ReturnRequestStatus.pending;
  }
}

class CustomerReturnRequestItem {
  final String orderItemId;
  final String productId;
  final String productName;
  final String? variantName;
  final double quantity;
  final double price;
  final double totalAmount;
  final double gstPercent;
  final double gstAmount;
  final double taxableAmount;
  final String unit;
  final String? reason;

  const CustomerReturnRequestItem({
    required this.orderItemId,
    required this.productId,
    required this.productName,
    this.variantName,
    required this.quantity,
    required this.price,
    required this.totalAmount,
    this.gstPercent = 0.0,
    this.gstAmount = 0.0,
    this.taxableAmount = 0.0,
    this.unit = 'pcs',
    this.reason,
  });

  double get effectiveTotal =>
      totalAmount > 0 ? totalAmount : (price * quantity);

  double get effectiveTaxableAmount =>
      taxableAmount > 0 ? taxableAmount : effectiveTotal;

  Map<String, dynamic> toJson() => {
        'order_item_id': orderItemId,
        'product_id': productId,
        'product_name': productName,
        'variant_name': variantName,
        'quantity': quantity,
        'price': price,
        'total_amount': effectiveTotal,
        'gst_percent': gstPercent,
        'gst_amount': gstAmount,
        'taxable_amount': effectiveTaxableAmount,
        'unit': unit,
        'reason': reason,
      };

  factory CustomerReturnRequestItem.fromJson(Map<String, dynamic> json) {
    final qty = (json['quantity'] as num?)?.toDouble() ?? 1.0;
    final price = (json['price'] as num?)?.toDouble() ?? 0.0;
    final total = (json['total_amount'] as num?)?.toDouble() ?? (qty * price);
    final gstPercent = (json['gst_percent'] as num?)?.toDouble() ?? 0.0;
    final gstAmount = (json['gst_amount'] as num?)?.toDouble() ?? 0.0;
    final taxableAmount =
        (json['taxable_amount'] as num?)?.toDouble() ?? total;
    return CustomerReturnRequestItem(
      orderItemId: json['order_item_id'] as String? ?? '',
      productId: json['product_id'] as String? ?? '',
      productName: json['product_name'] as String? ?? 'Product Item',
      variantName: json['variant_name'] as String?,
      quantity: qty,
      price: price,
      totalAmount: total,
      gstPercent: gstPercent,
      gstAmount: gstAmount,
      taxableAmount: taxableAmount,
      unit: json['unit'] as String? ?? 'pcs',
      reason: json['reason'] as String?,
    );
  }
}

class ReturnStatusHistoryEntry {
  final String status;
  final String updatedBy;
  final DateTime timestamp;
  final String? notes;

  const ReturnStatusHistoryEntry({
    required this.status,
    required this.updatedBy,
    required this.timestamp,
    this.notes,
  });

  Map<String, dynamic> toJson() => {
        'status': status,
        'updated_by': updatedBy,
        'timestamp': timestamp.toIso8601String(),
        'notes': notes,
      };

  factory ReturnStatusHistoryEntry.fromJson(Map<String, dynamic> json) {
    return ReturnStatusHistoryEntry(
      status: json['status'] as String? ?? '',
      updatedBy: json['updated_by'] as String? ?? 'Merchant',
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
      notes: json['notes'] as String?,
    );
  }
}

class CustomerReturnRequest {
  final String id;
  final String orderId;
  final String orderUiId;
  final String shopId;
  final String? customerId;
  final String customerName;
  final String customerPhone;
  final String? customerEmail;
  final List<CustomerReturnRequestItem> items;
  final String requestType; // 'RETURN' or 'EXCHANGE'
  final String description;
  final ReturnRequestStatus status;
  final String? adminNotes;
  final List<ReturnStatusHistoryEntry> statusHistory;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CustomerReturnRequest({
    required this.id,
    required this.orderId,
    required this.orderUiId,
    this.shopId = 'shop-001',
    this.customerId,
    required this.customerName,
    required this.customerPhone,
    this.customerEmail,
    this.items = const [],
    this.requestType = 'RETURN',
    required this.description,
    this.status = ReturnRequestStatus.pending,
    this.adminNotes,
    this.statusHistory = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isExchangeRequest => requestType.trim().toUpperCase() == 'EXCHANGE';

  double get totalRefundAmount =>
      items.fold(0.0, (sum, item) => sum + item.effectiveTotal);

  double get totalItemsCount =>
      items.fold(0.0, (sum, item) => sum + item.quantity);

  CustomerReturnRequest copyWith({
    String? id,
    String? orderId,
    String? orderUiId,
    String? shopId,
    String? customerId,
    String? customerName,
    String? customerPhone,
    String? customerEmail,
    List<CustomerReturnRequestItem>? items,
    String? requestType,
    String? description,
    ReturnRequestStatus? status,
    String? adminNotes,
    List<ReturnStatusHistoryEntry>? statusHistory,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CustomerReturnRequest(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      orderUiId: orderUiId ?? this.orderUiId,
      shopId: shopId ?? this.shopId,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      customerEmail: customerEmail ?? this.customerEmail,
      items: items ?? this.items,
      requestType: requestType ?? this.requestType,
      description: description ?? this.description,
      status: status ?? this.status,
      adminNotes: adminNotes ?? this.adminNotes,
      statusHistory: statusHistory ?? this.statusHistory,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class ReturnRequestsKpiSummary {
  final int total;
  final int pending;
  final int accepted;
  final int rejected;
  final double totalRefundSum;

  const ReturnRequestsKpiSummary({
    required this.total,
    required this.pending,
    required this.accepted,
    required this.rejected,
    required this.totalRefundSum,
  });
}
