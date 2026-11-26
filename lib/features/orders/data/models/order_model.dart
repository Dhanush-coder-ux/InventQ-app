import 'return_request_model.dart';

/// Order lifecycle statuses matching React `Order.tsx` & `OrdersCard.tsx`.
enum OrderStatus {
  pending,
  accepted,
  outForDelivery,
  delivered,
  completed,
  canceled,
  refunded,
  rejected;

  String get apiValue {
    switch (this) {
      case OrderStatus.pending:
        return 'PENDING';
      case OrderStatus.accepted:
        return 'ACCEPTED';
      case OrderStatus.outForDelivery:
        return 'OUT_FOR_DELIVERY';
      case OrderStatus.delivered:
        return 'DELIVERED';
      case OrderStatus.completed:
        return 'COMPLETED';
      case OrderStatus.canceled:
        return 'CANCELED';
      case OrderStatus.refunded:
        return 'REFUNDED';
      case OrderStatus.rejected:
        return 'REJECTED';
    }
  }

  String get displayLabel => apiValue.replaceAll('_', ' ');

  bool get isCancelledOrTerminal =>
      this == OrderStatus.canceled ||
      this == OrderStatus.refunded ||
      this == OrderStatus.rejected;

  bool get isDeliveredOrCompleted =>
      this == OrderStatus.delivered || this == OrderStatus.completed;

  bool get canVerifyDelivery =>
      !isDeliveredOrCompleted && !isCancelledOrTerminal;

  bool get isReturnDisallowed => isCancelledOrTerminal;

  /// Allowed status transitions from React `OrdersCard.tsx`.
  List<OrderStatus> get allowedTransitions {
    switch (this) {
      case OrderStatus.pending:
        return const [OrderStatus.accepted, OrderStatus.canceled];
      case OrderStatus.accepted:
        return const [OrderStatus.outForDelivery, OrderStatus.canceled];
      case OrderStatus.outForDelivery:
        return const [OrderStatus.delivered];
      case OrderStatus.delivered:
      case OrderStatus.completed:
      case OrderStatus.canceled:
      case OrderStatus.refunded:
      case OrderStatus.rejected:
        return const [];
    }
  }

  bool canTransitionTo(OrderStatus next) => allowedTransitions.contains(next);

  static OrderStatus fromString(String? raw) {
    final normalized = (raw ?? 'PENDING').trim().toUpperCase();
    switch (normalized) {
      case 'PENDING':
        return OrderStatus.pending;
      case 'ACCEPTED':
      case 'PROCESSING':
        return OrderStatus.accepted;
      case 'OUT_FOR_DELIVERY':
        return OrderStatus.outForDelivery;
      case 'DELIVERED':
        return OrderStatus.delivered;
      case 'COMPLETED':
        return OrderStatus.completed;
      case 'CANCELED':
      case 'CANCELLED':
        return OrderStatus.canceled;
      case 'REFUNDED':
        return OrderStatus.refunded;
      case 'REJECTED':
        return OrderStatus.rejected;
      default:
        return OrderStatus.pending;
    }
  }
}

class OrderOnlineDetails {
  final String? customerName;
  final String? phone;
  final String? fullAddress;
  final String? city;
  final String? state;
  final String? pincode;
  final String? deliverySlot;
  final String? notes;

  const OrderOnlineDetails({
    this.customerName,
    this.phone,
    this.fullAddress,
    this.city,
    this.state,
    this.pincode,
    this.deliverySlot,
    this.notes,
  });

  String get formattedAddress {
    final parts = <String>[
      if (fullAddress != null && fullAddress!.trim().isNotEmpty) fullAddress!.trim(),
      if (city != null && city!.trim().isNotEmpty) city!.trim(),
      if (state != null && state!.trim().isNotEmpty) state!.trim(),
    ];
    final joined = parts.join(', ');
    if (pincode != null && pincode!.trim().isNotEmpty) {
      return joined.isEmpty ? pincode!.trim() : '$joined - ${pincode!.trim()}';
    }
    return joined;
  }

  Map<String, dynamic> toJson() => {
        'customer_name': customerName,
        'phone': phone,
        'full_address': fullAddress,
        'city': city,
        'state': state,
        'pincode': pincode,
        'delivery_slot': deliverySlot,
        'notes': notes,
      };

  factory OrderOnlineDetails.fromJson(Map<String, dynamic> json) {
    return OrderOnlineDetails(
      customerName: (json['customer_name'] ?? json['name']) as String?,
      phone: (json['phone'] ?? json['customer_phone']) as String?,
      fullAddress: json['full_address'] as String?,
      city: json['city'] as String?,
      state: json['state'] as String?,
      pincode: (json['pincode'] ?? json['zipcode']) as String?,
      deliverySlot: json['delivery_slot'] as String?,
      notes: json['notes'] as String?,
    );
  }
}

class OrderStatusHistoryEntry {
  final String? fromStatus;
  final String toStatus;
  final String? updatedBy;
  final String? cancelledBySource;
  final String? cancelledByLabel;
  final DateTime timestamp;
  final String? notes;

  const OrderStatusHistoryEntry({
    this.fromStatus,
    required this.toStatus,
    this.updatedBy,
    this.cancelledBySource,
    this.cancelledByLabel,
    required this.timestamp,
    this.notes,
  });

  Map<String, dynamic> toJson() => {
        'from_status': fromStatus,
        'to_status': toStatus,
        'updated_by': updatedBy,
        'cancelled_by_source': cancelledBySource,
        'cancelled_by_label': cancelledByLabel,
        'timestamp': timestamp.toIso8601String(),
        'notes': notes,
      };

  factory OrderStatusHistoryEntry.fromJson(Map<String, dynamic> json) {
    return OrderStatusHistoryEntry(
      fromStatus: json['from_status'] as String?,
      toStatus: json['to_status'] as String? ?? '',
      updatedBy: json['updated_by'] as String?,
      cancelledBySource: json['cancelled_by_source'] as String?,
      cancelledByLabel: json['cancelled_by_label'] as String?,
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
      notes: json['notes'] as String?,
    );
  }
}

class OrderItemModel {
  final String id;
  final String productId;
  final String name;
  final String? variantId;
  final String? variantName;
  final String? batchId;
  final String barcode;
  final double quantity;
  final double returnedQuantity;
  final double basePrice;
  final double inclusivePrice;
  final double total;
  final double gstRate;
  final double gstAmount;
  final String unit;
  final String hsnCode;
  final bool hasSerialNo;
  final List<String> serialNumbers;
  final String? status;

  const OrderItemModel({
    required this.id,
    required this.productId,
    required this.name,
    this.variantId,
    this.variantName,
    this.batchId,
    this.barcode = '',
    required this.quantity,
    this.returnedQuantity = 0.0,
    required this.basePrice,
    required this.inclusivePrice,
    required this.total,
    this.gstRate = 0.0,
    this.gstAmount = 0.0,
    this.unit = 'pcs',
    this.hsnCode = '',
    this.hasSerialNo = false,
    this.serialNumbers = const [],
    this.status,
  });

  bool get isReturned =>
      returnedQuantity > 0 ||
      status?.toUpperCase() == 'RETURNED' ||
      status?.toUpperCase() == 'REFUNDED';

  double get availableForReturn =>
      (quantity - returnedQuantity).clamp(0.0, double.infinity);

  OrderItemModel copyWith({
    String? id,
    String? productId,
    String? name,
    String? variantId,
    String? variantName,
    String? batchId,
    String? barcode,
    double? quantity,
    double? returnedQuantity,
    double? basePrice,
    double? inclusivePrice,
    double? total,
    double? gstRate,
    double? gstAmount,
    String? unit,
    String? hsnCode,
    bool? hasSerialNo,
    List<String>? serialNumbers,
    String? status,
  }) {
    return OrderItemModel(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      name: name ?? this.name,
      variantId: variantId ?? this.variantId,
      variantName: variantName ?? this.variantName,
      batchId: batchId ?? this.batchId,
      barcode: barcode ?? this.barcode,
      quantity: quantity ?? this.quantity,
      returnedQuantity: returnedQuantity ?? this.returnedQuantity,
      basePrice: basePrice ?? this.basePrice,
      inclusivePrice: inclusivePrice ?? this.inclusivePrice,
      total: total ?? this.total,
      gstRate: gstRate ?? this.gstRate,
      gstAmount: gstAmount ?? this.gstAmount,
      unit: unit ?? this.unit,
      hsnCode: hsnCode ?? this.hsnCode,
      hasSerialNo: hasSerialNo ?? this.hasSerialNo,
      serialNumbers: serialNumbers ?? this.serialNumbers,
      status: status ?? this.status,
    );
  }
}

class OrderModel {
  final String id;
  final String uiId;
  final String shopId;
  final String? customerId;
  final String customerName;
  final String customerPhone;
  final OrderStatus status;
  final String origin; // 'ONLINE' or 'OFFLINE'
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<OrderItemModel> items;
  final double subtotal;
  final double gstAmount;
  final String gstPercentLabel;
  final double cgst;
  final double sgst;
  final double deliveryCharge;
  final double discount;
  final double grandTotal;
  final String paymentMethod;
  final Map<String, double> paymentInfos;
  final String? deliveryCode;
  final OrderOnlineDetails? onlineDetails;
  final String? statusUpdatedBy;
  final String? cancelledBy;
  final String? cancelledBySource;
  final String? cancelledByUser;
  final List<OrderStatusHistoryEntry> statusHistory;
  final List<CustomerReturnRequest> returnRequests;
  final bool hasReturn;
  final bool isPartiallyReturned;
  final bool stockDeducted;

  const OrderModel({
    required this.id,
    required this.uiId,
    this.shopId = 'shop-001',
    this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.status,
    this.origin = 'ONLINE',
    required this.createdAt,
    required this.updatedAt,
    this.items = const [],
    required this.subtotal,
    this.gstAmount = 0.0,
    this.gstPercentLabel = '',
    this.cgst = 0.0,
    this.sgst = 0.0,
    this.deliveryCharge = 0.0,
    this.discount = 0.0,
    required this.grandTotal,
    this.paymentMethod = 'UPI',
    this.paymentInfos = const {},
    this.deliveryCode,
    this.onlineDetails,
    this.statusUpdatedBy,
    this.cancelledBy,
    this.cancelledBySource,
    this.cancelledByUser,
    this.statusHistory = const [],
    this.returnRequests = const [],
    this.hasReturn = false,
    this.isPartiallyReturned = false,
    this.stockDeducted = false,
  });

  bool get isOnline {
    final norm = origin.trim().toUpperCase();
    return norm == 'ONLINE' || onlineDetails != null || deliveryCode != null;
  }

  bool get showDeliveryVerify => isOnline && status.canVerifyDelivery;

  double get totalUnits => items.fold(0.0, (sum, it) => sum + it.quantity);

  OrderModel copyWith({
    String? id,
    String? uiId,
    String? shopId,
    String? customerId,
    String? customerName,
    String? customerPhone,
    OrderStatus? status,
    String? origin,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<OrderItemModel>? items,
    double? subtotal,
    double? gstAmount,
    String? gstPercentLabel,
    double? cgst,
    double? sgst,
    double? deliveryCharge,
    double? discount,
    double? grandTotal,
    String? paymentMethod,
    Map<String, double>? paymentInfos,
    String? deliveryCode,
    OrderOnlineDetails? onlineDetails,
    String? statusUpdatedBy,
    String? cancelledBy,
    String? cancelledBySource,
    String? cancelledByUser,
    List<OrderStatusHistoryEntry>? statusHistory,
    List<CustomerReturnRequest>? returnRequests,
    bool? hasReturn,
    bool? isPartiallyReturned,
    bool? stockDeducted,
  }) {
    return OrderModel(
      id: id ?? this.id,
      uiId: uiId ?? this.uiId,
      shopId: shopId ?? this.shopId,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      status: status ?? this.status,
      origin: origin ?? this.origin,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      items: items ?? this.items,
      subtotal: subtotal ?? this.subtotal,
      gstAmount: gstAmount ?? this.gstAmount,
      gstPercentLabel: gstPercentLabel ?? this.gstPercentLabel,
      cgst: cgst ?? this.cgst,
      sgst: sgst ?? this.sgst,
      deliveryCharge: deliveryCharge ?? this.deliveryCharge,
      discount: discount ?? this.discount,
      grandTotal: grandTotal ?? this.grandTotal,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentInfos: paymentInfos ?? this.paymentInfos,
      deliveryCode: deliveryCode ?? this.deliveryCode,
      onlineDetails: onlineDetails ?? this.onlineDetails,
      statusUpdatedBy: statusUpdatedBy ?? this.statusUpdatedBy,
      cancelledBy: cancelledBy ?? this.cancelledBy,
      cancelledBySource: cancelledBySource ?? this.cancelledBySource,
      cancelledByUser: cancelledByUser ?? this.cancelledByUser,
      statusHistory: statusHistory ?? this.statusHistory,
      returnRequests: returnRequests ?? this.returnRequests,
      hasReturn: hasReturn ?? this.hasReturn,
      isPartiallyReturned: isPartiallyReturned ?? this.isPartiallyReturned,
      stockDeducted: stockDeducted ?? this.stockDeducted,
    );
  }
}
