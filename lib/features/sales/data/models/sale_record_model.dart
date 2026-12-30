import '../../../../core/utils/pricing_calculator.dart';
import '../../../billing/data/models/customer_model.dart';

class SaleItemModel {
  final String id;
  final String productId;
  final String name;
  final String barcode;
  final double quantity;
  final double returnedQuantity;
  final double unitPrice; // Inclusive selling price
  final double? mrp;
  final double discountAmount;
  final double finalInclusive;
  final double taxableValue;
  final double gstRate;
  final double gstAmount;
  final String? variantId;
  final String? variantName;
  final String? batchId;
  final String? batchName;
  final DateTime? mfgDate;
  final DateTime? expiryDate;
  final List<String> serialNumbers;
  final Map<String, String> serialIds;
  final String unit;
  final String hsnCode;
  final String? categoryName;
  final double productDiscountAmount;
  final double lineDiscountAmount;
  final double billDiscountShare;
  final String? reason;
  final String? imageUrl;
  final String? status; // 'REFUNDED', 'EXCHANGED', null

  const SaleItemModel({
    required this.id,
    required this.productId,
    required this.name,
    required this.barcode,
    required this.quantity,
    this.returnedQuantity = 0.0,
    required this.unitPrice,
    this.mrp,
    this.discountAmount = 0.0,
    required this.finalInclusive,
    required this.taxableValue,
    this.gstRate = 0.0,
    this.gstAmount = 0.0,
    this.variantId,
    this.variantName,
    this.batchId,
    this.batchName,
    this.mfgDate,
    this.expiryDate,
    this.serialNumbers = const [],
    this.serialIds = const {},
    this.unit = 'pcs',
    this.hsnCode = '',
    this.categoryName,
    this.productDiscountAmount = 0.0,
    this.lineDiscountAmount = 0.0,
    this.billDiscountShare = 0.0,
    this.reason,
    this.imageUrl,
    this.status,
  });

  /// Quantity available for return / exchange
  double get availableForReturn =>
      (quantity - returnedQuantity).clamp(0.0, double.infinity);

  /// Check if fully returned
  bool get isFullyReturned => returnedQuantity >= quantity;

  Map<String, dynamic> toJson() => {
    'id': id,
    'product_id': productId,
    'name': name,
    'barcode': barcode,
    'quantity': quantity,
    'returned_quantity': returnedQuantity,
    'unit_price': unitPrice,
    'mrp': mrp,
    'discount_amount': discountAmount,
    'final_inclusive': finalInclusive,
    'taxable_value': taxableValue,
    'gst_rate': gstRate,
    'gst_amount': gstAmount,
    'variant_id': variantId,
    'variant_name': variantName,
    'batch_id': batchId,
    'batch_name': batchName,
    'expiry_date': expiryDate?.toIso8601String(),
    'serial_numbers': serialNumbers,
    if (serialIds.isNotEmpty) 'serial_ids': serialIds,
    'unit': unit,
    'hsn_code': hsnCode,
    'status': status,
  };

  factory SaleItemModel.fromJson(Map<String, dynamic> json) => SaleItemModel(
    id: json['id'] as String? ?? '',
    productId: (json['product_id'] ?? json['inventory_id'] ?? '') as String,
    name: json['name'] as String? ?? 'Item',
    barcode: (json['barcode'] ?? json['sku'] ?? '') as String,
    quantity: (json['quantity'] ?? json['qty'] as num?)?.toDouble() ?? 1.0,
    returnedQuantity: (json['returned_quantity'] as num?)?.toDouble() ?? 0.0,
    unitPrice: (json['unit_price'] ?? json['price'] as num?)?.toDouble() ?? 0.0,
    mrp: (json['mrp'] as num?)?.toDouble(),
    discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0.0,
    finalInclusive:
        (json['final_inclusive'] ?? json['total_amount'] as num?)?.toDouble() ??
        0.0,
    taxableValue:
        (json['taxable_value'] ?? json['taxable_amount'] as num?)?.toDouble() ??
        0.0,
    gstRate: ((json['gst_percent'] ?? json['gst_rate']) as num?)?.toDouble() ?? 0.0,
    gstAmount: (json['gst_amount'] as num?)?.toDouble() ?? 0.0,
    variantId: json['variant_id'] as String?,
    variantName: json['variant_name'] as String?,
    batchId: json['batch_id'] as String?,
    batchName: (json['batch_name'] ?? json['batch_number']) as String?,
    expiryDate: json['expiry_date'] != null
        ? DateTime.tryParse(json['expiry_date'])
        : null,
    serialNumbers:
        (json['serial_numbers'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [],
    serialIds:
        (json['serial_ids'] as Map?)?.map(
          (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
        ) ??
        const {},
    unit: json['unit'] as String? ?? 'pcs',
    hsnCode: (json['hsn_code'] ?? json['hsn']) as String? ?? '',
    status: json['status'] as String?,
  );
}

class SaleReturnItemModel {
  final String id;
  final String name;
  final String uiId;
  final double quantity;
  final String unit;
  final double amount;
  final double gstAmount;
  final double unitPrice;
  final String? variantName;
  final String? batchName;
  final List<String> serialNumbers;
  final String reason;
  final DateTime? date;

  const SaleReturnItemModel({
    this.id = '',
    required this.name,
    this.uiId = '',
    this.quantity = 1.0,
    this.unit = '',
    this.amount = 0.0,
    this.gstAmount = 0.0,
    this.unitPrice = 0.0,
    this.variantName,
    this.batchName,
    this.serialNumbers = const [],
    this.reason = '',
    this.date,
  });
}

class SaleReturnRecordModel {
  final String id;
  final String returnUiId;
  final DateTime date;
  final String mode; // 'refund' or 'exchange'
  final String status;
  final double amount;
  final double replacementAmount;
  final double creditAddedAmount;
  final double nonCreditPaidAmount;
  final String paymentMode;
  final Map<String, double> paymentSplits;
  final String reason;
  final List<String> returnedItemNames;
  final List<SaleReturnItemModel> returnedItems;
  final List<SaleReturnItemModel> replacementItems;

  const SaleReturnRecordModel({
    required this.id,
    required this.returnUiId,
    required this.date,
    required this.mode,
    this.status = 'COMPLETED',
    required this.amount,
    this.replacementAmount = 0.0,
    this.creditAddedAmount = 0.0,
    this.nonCreditPaidAmount = 0.0,
    required this.paymentMode,
    this.paymentSplits = const {},
    required this.reason,
    required this.returnedItemNames,
    this.returnedItems = const [],
    this.replacementItems = const [],
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'return_ui_id': returnUiId,
    'date': date.toIso8601String(),
    'mode': mode,
    'amount': amount,
    'replacement_amount': replacementAmount,
    'credit_added_amount': creditAddedAmount,
    'non_credit_paid_amount': nonCreditPaidAmount,
    'payment_mode': paymentMode,
    'reason': reason,
    'returned_item_names': returnedItemNames,
  };

  factory SaleReturnRecordModel.fromJson(
    Map<String, dynamic> json,
  ) => SaleReturnRecordModel(
    id: json['id'] as String? ?? '',
    returnUiId: (json['return_ui_id'] ?? json['ui_id']) as String? ?? '',
    date: json['date'] != null ? DateTime.parse(json['date']) : DateTime.now(),
    mode: json['mode'] as String? ?? 'refund',
    amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
    replacementAmount:
        ((json['replacement_amount'] ?? json['total_replacement_amount'])
                as num?)
            ?.toDouble() ??
        0.0,
    creditAddedAmount: (json['credit_added_amount'] as num?)?.toDouble() ?? 0.0,
    nonCreditPaidAmount:
        (json['non_credit_paid_amount'] as num?)?.toDouble() ?? 0.0,
    paymentMode: json['payment_mode'] as String? ?? 'Cash',
    reason: json['reason'] as String? ?? '',
    returnedItemNames:
        (json['returned_item_names'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [],
  );
}

class SaleRecordModel {
  final String id;
  final String uiId;
  final DateTime date;
  final String status; // 'Completed', 'Pending', 'Cancelled'
  final String origin; // 'OFFLINE', 'ONLINE', 'OFFLINE_SALES_RETURN'
  final String billingType; // 'BILL' or 'INVOICE'
  final CustomerModel? customer;
  final List<SaleItemModel> items;
  final BillTotals calculationInfos;
  final Map<String, double> paymentInfos;
  final List<SaleReturnRecordModel> returns;
  final double deliveryFee;
  final double? paidAmount;
  final double? remainingAmount;
  final String? paymentStatus;
  final String? invoiceNo;
  final Map<String, dynamic> additionalInfos;

  const SaleRecordModel({
    required this.id,
    required this.uiId,
    required this.date,
    this.status = 'Completed',
    this.origin = 'OFFLINE',
    this.billingType = 'BILL',
    this.customer,
    required this.items,
    required this.calculationInfos,
    required this.paymentInfos,
    this.returns = const [],
    this.deliveryFee = 0.0,
    this.paidAmount,
    this.remainingAmount,
    this.paymentStatus,
    this.invoiceNo,
    this.additionalInfos = const {},
  });

  /// Total units count
  double get totalUnits => items.fold(0.0, (sum, i) => sum + i.quantity);

  String get statusKey => status.trim().toUpperCase().replaceAll(' ', '_');

  bool get hasExchange =>
      statusKey == 'EXCHANGED' ||
      returns.any((record) => record.mode.toLowerCase() == 'exchange') ||
      items.any((item) => item.status?.toUpperCase() == 'EXCHANGED');

  bool get hasReturn =>
      const {
        'RETURNED',
        'REFUNDED',
        'PARTIALLY_RETURNED',
      }.contains(statusKey) ||
      returns.any((record) => record.mode.toLowerCase() == 'refund') ||
      items.any((item) => item.status?.toUpperCase() == 'REFUNDED') ||
      (!hasExchange &&
          (origin == 'OFFLINE_SALES_RETURN' ||
              items.any((item) => item.returnedQuantity > 0)));

  bool get hasReturnActivity =>
      hasReturn ||
      hasExchange ||
      const {'RETURN_REQUESTED', 'EXCHANGE_REQUESTED'}.contains(statusKey);

  bool get hasDiscount =>
      calculationInfos.totalDiscountGiven > 0 ||
      items.any((item) => item.discountAmount > 0);

  bool get _hasReturnableItems =>
      origin != 'OFFLINE_SALES_RETURN' &&
      items.any((item) => item.id.isNotEmpty && item.availableForReturn > 0);

  bool get _canProcessOffline =>
      origin != 'ONLINE' &&
      const {
        'CONFIRMED',
        'COMPLETED',
        'DELIVERED',
        'PARTIALLY_RETURNED',
        'EXCHANGED',
      }.contains(statusKey);

  bool get canRefund =>
      _hasReturnableItems &&
      (_canProcessOffline ||
          (origin == 'ONLINE' && statusKey == 'RETURN_REQUESTED'));

  bool get canExchange =>
      _hasReturnableItems &&
      (_canProcessOffline ||
          (origin == 'ONLINE' && statusKey == 'EXCHANGE_REQUESTED'));

  bool get canRequestReturn =>
      _hasReturnableItems && origin == 'ONLINE' && statusKey == 'DELIVERED';

  bool get isReturnable => canRefund || canExchange;

  /// Primary payment mode label
  String get primaryPaymentMode {
    if (paymentInfos.isEmpty) return 'Cash';
    return paymentInfos.keys.first;
  }

  SaleRecordModel copyWith({
    String? id,
    String? uiId,
    DateTime? date,
    String? status,
    String? origin,
    String? billingType,
    CustomerModel? customer,
    List<SaleItemModel>? items,
    BillTotals? calculationInfos,
    Map<String, double>? paymentInfos,
    List<SaleReturnRecordModel>? returns,
    double? deliveryFee,
    double? paidAmount,
    double? remainingAmount,
    String? paymentStatus,
    String? invoiceNo,
    Map<String, dynamic>? additionalInfos,
  }) {
    return SaleRecordModel(
      id: id ?? this.id,
      uiId: uiId ?? this.uiId,
      date: date ?? this.date,
      status: status ?? this.status,
      origin: origin ?? this.origin,
      billingType: billingType ?? this.billingType,
      customer: customer ?? this.customer,
      items: items ?? this.items,
      calculationInfos: calculationInfos ?? this.calculationInfos,
      paymentInfos: paymentInfos ?? this.paymentInfos,
      returns: returns ?? this.returns,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      paidAmount: paidAmount ?? this.paidAmount,
      remainingAmount: remainingAmount ?? this.remainingAmount,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      invoiceNo: invoiceNo ?? this.invoiceNo,
      additionalInfos: additionalInfos ?? this.additionalInfos,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'ui_id': uiId,
    'date': date.toIso8601String(),
    'status': status,
    'origin': origin,
    'billing_type': billingType,
    'customer': customer?.toJson(),
    'items': items.map((i) => i.toJson()).toList(),
    'payment_infos': paymentInfos,
    'returns': returns.map((r) => r.toJson()).toList(),
    'additional_infos': additionalInfos,
  };
}
