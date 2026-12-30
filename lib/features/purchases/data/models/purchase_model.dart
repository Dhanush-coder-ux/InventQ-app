import 'dart:math' as math;
import '../../../customers/data/models/custom_field.dart';

enum PurchaseRecordType {
  direct,
  poCreate,
  poUpdate,
  purchaseReturn,
  production;

  String get label {
    switch (this) {
      case PurchaseRecordType.direct:
        return 'Purchase';
      case PurchaseRecordType.poCreate:
      case PurchaseRecordType.poUpdate:
        return 'PO Purchase';
      case PurchaseRecordType.purchaseReturn:
        return 'Purchase Return';
      case PurchaseRecordType.production:
        return 'Production';
    }
  }
}

enum PurchaseStatus {
  draft,
  completed,
  edited,
  cancelled,
  pending,
  partial;

  String get label {
    switch (this) {
      case PurchaseStatus.draft:
        return 'Draft';
      case PurchaseStatus.completed:
        return 'Completed';
      case PurchaseStatus.edited:
        return 'Edited';
      case PurchaseStatus.cancelled:
        return 'Cancelled';
      case PurchaseStatus.pending:
        return 'Pending';
      case PurchaseStatus.partial:
        return 'Partial';
    }
  }
}

enum PurchasePaymentStatus {
  paid,
  partial,
  pending,
  cancelled,
  draft;

  String get label {
    switch (this) {
      case PurchasePaymentStatus.paid:
        return 'Paid';
      case PurchasePaymentStatus.partial:
        return 'Partially Paid';
      case PurchasePaymentStatus.pending:
        return 'Pending';
      case PurchasePaymentStatus.cancelled:
        return 'Cancelled';
      case PurchasePaymentStatus.draft:
        return 'Draft';
    }
  }
}

enum PurchasePaymentMethod {
  none,
  cash,
  upi,
  card,
  bank,
  cheque;

  String get label {
    switch (this) {
      case PurchasePaymentMethod.none:
        return 'None';
      case PurchasePaymentMethod.cash:
        return 'Cash';
      case PurchasePaymentMethod.upi:
        return 'UPI';
      case PurchasePaymentMethod.card:
        return 'Card';
      case PurchasePaymentMethod.bank:
        return 'Bank Transfer';
      case PurchasePaymentMethod.cheque:
        return 'Cheque';
    }
  }

  String get apiValue => name.toUpperCase();
}

enum GstPricingMode {
  inclusive,
  exclusive;

  String get label =>
      this == GstPricingMode.inclusive ? 'Inclusive GST' : 'Exclusive GST';
}

enum ChargeAllocationMethod {
  byValue,
  byUnit,
  equally,
  none;

  String get label {
    switch (this) {
      case ChargeAllocationMethod.byValue:
        return 'By Value';
      case ChargeAllocationMethod.byUnit:
        return 'By Unit';
      case ChargeAllocationMethod.equally:
        return 'Equally';
      case ChargeAllocationMethod.none:
        return 'None';
    }
  }
}

enum MarginInputMode {
  percent,
  amount,
  sellingPrice;

  String get shortLabel {
    switch (this) {
      case MarginInputMode.percent:
        return '%';
      case MarginInputMode.amount:
        return '₹';
      case MarginInputMode.sellingPrice:
        return 'SP';
    }
  }
}

enum PurchaseKpiTab {
  all,
  outstanding,
  returns,
  cancelled;

  String get label {
    switch (this) {
      case PurchaseKpiTab.all:
        return 'All Purchases';
      case PurchaseKpiTab.outstanding:
        return 'Outstanding';
      case PurchaseKpiTab.returns:
        return 'Returns';
      case PurchaseKpiTab.cancelled:
        return 'Purchase Canceled';
    }
  }
}

class PurchaseItemModel {
  final String id;
  final String productId;
  final String? variantId;
  final String name;
  final String? variantName;
  final String sku;
  final String barcode;
  final String? category;
  final String unit;
  final String selectedUnit;
  final double unitFactor;

  /// Ordered / Invoice quantity.
  final double quantity;

  /// For PO items: previously received quantity across GRN receipts.
  final double receivedQty;

  /// Quantity already returned across purchase returns.
  final double returnedQty;

  final double? stocksBefore;
  final double? stocksAfter;

  final double buyPrice;
  final bool buyPriceIsDefault;
  final double sellingPrice;
  final double? mrp;
  final double gstRate;
  final MarginInputMode marginType;
  final double? marginValue;
  final double allocatedCharge;
  final double landedCostPerUnit;

  final bool batchTracking;
  final String? batchId;
  final String? batchNumber;
  final bool batchReadOnly;
  final DateTime? mfgDate;
  final DateTime? expDate;

  final bool serialTracking;
  final List<String> serialNumbers;
  final String? storageLocation;
  final double? reorderPoint;

  const PurchaseItemModel({
    required this.id,
    required this.productId,
    this.variantId,
    required this.name,
    this.variantName,
    this.sku = '',
    this.barcode = '',
    this.category,
    this.unit = 'pc',
    String? selectedUnit,
    this.unitFactor = 1.0,
    this.quantity = 0.0,
    this.receivedQty = 0.0,
    this.returnedQty = 0.0,
    this.stocksBefore,
    this.stocksAfter,
    this.buyPrice = 0.0,
    this.buyPriceIsDefault = false,
    this.sellingPrice = 0.0,
    this.mrp,
    this.gstRate = 0.0,
    this.marginType = MarginInputMode.sellingPrice,
    this.marginValue,
    this.allocatedCharge = 0.0,
    this.landedCostPerUnit = 0.0,
    this.batchTracking = false,
    this.batchId,
    this.batchNumber,
    this.batchReadOnly = false,
    this.mfgDate,
    this.expDate,
    this.serialTracking = false,
    this.serialNumbers = const [],
    this.storageLocation,
    this.reorderPoint,
  }) : selectedUnit = selectedUnit ?? unit;

  double get remainingToReceive => math.max(0.0, quantity - receivedQty);
  double get returnableFromLine => math.max(0.0, quantity - returnedQty);

  PurchaseItemModel copyWith({
    String? id,
    String? productId,
    String? variantId,
    bool clearVariantId = false,
    String? name,
    String? variantName,
    bool clearVariantName = false,
    String? sku,
    String? barcode,
    String? category,
    String? unit,
    String? selectedUnit,
    double? unitFactor,
    double? quantity,
    double? receivedQty,
    double? returnedQty,
    double? stocksBefore,
    double? stocksAfter,
    double? buyPrice,
    double? sellingPrice,
    double? mrp,
    bool clearMrp = false,
    double? gstRate,
    MarginInputMode? marginType,
    double? marginValue,
    bool clearMarginValue = false,
    double? allocatedCharge,
    double? landedCostPerUnit,
    bool? batchTracking,
    String? batchId,
    bool clearBatchId = false,
    String? batchNumber,
    bool clearBatchNumber = false,
    bool? batchReadOnly,
    DateTime? mfgDate,
    bool clearMfgDate = false,
    DateTime? expDate,
    bool clearExpDate = false,
    bool? serialTracking,
    List<String>? serialNumbers,
    String? storageLocation,
    double? reorderPoint,
  }) {
    return PurchaseItemModel(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      variantId: clearVariantId ? null : (variantId ?? this.variantId),
      name: name ?? this.name,
      variantName: clearVariantName ? null : (variantName ?? this.variantName),
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      category: category ?? this.category,
      unit: unit ?? this.unit,
      selectedUnit: selectedUnit ?? this.selectedUnit,
      unitFactor: unitFactor ?? this.unitFactor,
      quantity: quantity ?? this.quantity,
      receivedQty: receivedQty ?? this.receivedQty,
      returnedQty: returnedQty ?? this.returnedQty,
      stocksBefore: stocksBefore ?? this.stocksBefore,
      stocksAfter: stocksAfter ?? this.stocksAfter,
      buyPrice: buyPrice ?? this.buyPrice,
      buyPriceIsDefault: buyPrice == null && buyPriceIsDefault,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      mrp: clearMrp ? null : (mrp ?? this.mrp),
      gstRate: gstRate ?? this.gstRate,
      marginType: marginType ?? this.marginType,
      marginValue: clearMarginValue ? null : (marginValue ?? this.marginValue),
      allocatedCharge: allocatedCharge ?? this.allocatedCharge,
      landedCostPerUnit: landedCostPerUnit ?? this.landedCostPerUnit,
      batchTracking: batchTracking ?? this.batchTracking,
      batchId: clearBatchId ? null : (batchId ?? this.batchId),
      batchNumber: clearBatchNumber ? null : (batchNumber ?? this.batchNumber),
      batchReadOnly: batchReadOnly ?? this.batchReadOnly,
      mfgDate: clearMfgDate ? null : (mfgDate ?? this.mfgDate),
      expDate: clearExpDate ? null : (expDate ?? this.expDate),
      serialTracking: serialTracking ?? this.serialTracking,
      serialNumbers: serialNumbers ?? this.serialNumbers,
      storageLocation: storageLocation ?? this.storageLocation,
      reorderPoint: reorderPoint ?? this.reorderPoint,
    );
  }
}

class PurchaseReturnItemModel {
  final String purchaseItemId;
  final String productId;
  final String? variantId;
  final String productName;
  final String? variantName;
  final String? batchName;
  final String unit;
  final double returnedQty;
  final double unitBuyPrice;
  final double gstRate;
  final double baseAmount;
  final double gstAmount;
  final double lineReturnTotal;

  const PurchaseReturnItemModel({
    required this.purchaseItemId,
    required this.productId,
    this.variantId,
    required this.productName,
    this.variantName,
    this.batchName,
    this.unit = 'pc',
    required this.returnedQty,
    required this.unitBuyPrice,
    required this.gstRate,
    required this.baseAmount,
    required this.gstAmount,
    required this.lineReturnTotal,
  });
}

class PurchaseReturnModel {
  final String id;
  final String uiId;
  final String purchaseId;
  final String supplierId;
  final String status;
  final String reason;
  final String? notes;
  final List<PurchaseReturnItemModel> items;
  final double baseAmount;
  final double gstAmount;
  final double returnValue;
  final double adjustedAgainstOutstanding;
  final double cashRefund;
  final PurchasePaymentMethod? refundMethod;
  final DateTime createdAt;

  const PurchaseReturnModel({
    required this.id,
    required this.uiId,
    required this.purchaseId,
    required this.supplierId,
    this.status = 'COMPLETED',
    required this.reason,
    this.notes,
    required this.items,
    required this.baseAmount,
    required this.gstAmount,
    required this.returnValue,
    required this.adjustedAgainstOutstanding,
    required this.cashRefund,
    this.refundMethod,
    required this.createdAt,
  });
}

class GrnReceiptLogModel {
  final String id;
  final String grnNumber;
  final String poId;
  final DateTime receiptDate;
  final String warehouse;
  final String receivedBy;
  final String? invoiceNo;
  final String? notes;
  final List<PurchaseItemModel> items;
  final double subtotal;
  final double gstAmount;
  final double grandTotal;
  final PurchasePaymentMethod paymentMethod;
  final double paidAmount;

  const GrnReceiptLogModel({
    required this.id,
    required this.grnNumber,
    required this.poId,
    required this.receiptDate,
    required this.warehouse,
    this.receivedBy = 'Store Admin',
    this.invoiceNo,
    this.notes,
    required this.items,
    required this.subtotal,
    required this.gstAmount,
    required this.grandTotal,
    this.paymentMethod = PurchasePaymentMethod.cash,
    this.paidAmount = 0.0,
  });
}

class PurchaseModel {
  final String id;
  final String uiId;
  final String version;
  final PurchaseRecordType type;
  final PurchaseStatus status;
  final PurchasePaymentStatus paymentStatus;
  final String supplierId;
  final String supplierName;
  final String invoiceNo;
  final String? poReference;
  final String? linkedPoId;
  final DateTime purchaseDate;
  final GstPricingMode gstMode;
  final bool isGstRegistered;
  final ChargeAllocationMethod chargeAllocationMethod;
  final double transportCharge;
  final double otherCharge;
  final double subtotal;
  final double totalGst;
  final double grandTotal;
  final double paidAmount;
  final double totalReturnAmount;
  final PurchasePaymentMethod paymentMethod;
  final String? paymentReferenceNo;
  final String? warehouse;
  final String? storageLocation;
  final String? notes;
  final List<PurchaseItemModel> items;
  final List<PurchaseReturnModel> returns;
  final List<GrnReceiptLogModel> receiptLogs;
  final List<CustomFieldValue> customFields;
  final bool isEdited;
  final int editCount;
  final String? sagaId;
  final String? sagaStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PurchaseModel({
    required this.id,
    this.uiId = '',
    this.version = 'v1',
    this.type = PurchaseRecordType.direct,
    this.status = PurchaseStatus.completed,
    this.paymentStatus = PurchasePaymentStatus.pending,
    required this.supplierId,
    required this.supplierName,
    this.invoiceNo = '',
    this.poReference,
    this.linkedPoId,
    required this.purchaseDate,
    this.gstMode = GstPricingMode.inclusive,
    this.isGstRegistered = true,
    this.chargeAllocationMethod = ChargeAllocationMethod.byValue,
    this.transportCharge = 0.0,
    this.otherCharge = 0.0,
    required this.subtotal,
    required this.totalGst,
    required this.grandTotal,
    this.paidAmount = 0.0,
    this.totalReturnAmount = 0.0,
    this.paymentMethod = PurchasePaymentMethod.none,
    this.paymentReferenceNo,
    this.warehouse,
    this.storageLocation,
    this.notes,
    this.items = const [],
    this.returns = const [],
    this.receiptLogs = const [],
    this.customFields = const [],
    this.isEdited = false,
    this.editCount = 0,
    this.sagaId,
    this.sagaStatus,
    required this.createdAt,
    required this.updatedAt,
  });

  double get totalAdditionalCharges => transportCharge + otherCharge;

  double get totalLandedCost => isGstRegistered
      ? (subtotal + totalAdditionalCharges)
      : (subtotal + totalGst + totalAdditionalCharges);

  /// Backend `grand_total` is already net after purchase returns
  /// (`p_rec.grand_total = max(0, grand_total - return_value)`).
  double get originalGrandTotal => grandTotal + totalReturnAmount;

  double get effectiveNetTotal => grandTotal;

  double get effectiveOutstanding {
    if (status == PurchaseStatus.cancelled || status == PurchaseStatus.draft) {
      return 0.0;
    }
    return math.max(0.0, effectiveNetTotal - paidAmount);
  }

  bool get hasReturns => returns.isNotEmpty || totalReturnAmount > 0;

  bool get isEditBlockedOnce =>
      status == PurchaseStatus.edited || isEdited || editCount >= 1;

  bool get isTerminalForEdit =>
      status == PurchaseStatus.cancelled || hasReturns;

  bool get canEdit =>
      type == PurchaseRecordType.direct &&
      status != PurchaseStatus.cancelled &&
      !isEditBlockedOnce &&
      !hasReturns;

  bool get canReturn =>
      type != PurchaseRecordType.purchaseReturn &&
      status != PurchaseStatus.draft &&
      status != PurchaseStatus.cancelled;

  bool get canReceiveGoods =>
      type == PurchaseRecordType.poCreate &&
      (status == PurchaseStatus.pending || status == PurchaseStatus.partial);

  double get totalOrderedQty => items.fold(0.0, (s, i) => s + i.quantity);
  double get totalReceivedQty => items.fold(0.0, (s, i) => s + i.receivedQty);
  double get totalRemainingQty =>
      items.fold(0.0, (s, i) => s + i.remainingToReceive);

  PurchaseModel copyWith({
    String? id,
    String? uiId,
    String? version,
    PurchaseRecordType? type,
    PurchaseStatus? status,
    PurchasePaymentStatus? paymentStatus,
    String? supplierId,
    String? supplierName,
    String? invoiceNo,
    String? poReference,
    String? linkedPoId,
    DateTime? purchaseDate,
    GstPricingMode? gstMode,
    bool? isGstRegistered,
    ChargeAllocationMethod? chargeAllocationMethod,
    double? transportCharge,
    double? otherCharge,
    double? subtotal,
    double? totalGst,
    double? grandTotal,
    double? paidAmount,
    double? totalReturnAmount,
    PurchasePaymentMethod? paymentMethod,
    String? paymentReferenceNo,
    String? warehouse,
    String? storageLocation,
    String? notes,
    List<PurchaseItemModel>? items,
    List<PurchaseReturnModel>? returns,
    List<GrnReceiptLogModel>? receiptLogs,
    List<CustomFieldValue>? customFields,
    bool? isEdited,
    int? editCount,
    String? sagaId,
    String? sagaStatus,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PurchaseModel(
      id: id ?? this.id,
      uiId: uiId ?? this.uiId,
      version: version ?? this.version,
      type: type ?? this.type,
      status: status ?? this.status,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      supplierId: supplierId ?? this.supplierId,
      supplierName: supplierName ?? this.supplierName,
      invoiceNo: invoiceNo ?? this.invoiceNo,
      poReference: poReference ?? this.poReference,
      linkedPoId: linkedPoId ?? this.linkedPoId,
      purchaseDate: purchaseDate ?? this.purchaseDate,
      gstMode: gstMode ?? this.gstMode,
      isGstRegistered: isGstRegistered ?? this.isGstRegistered,
      chargeAllocationMethod:
          chargeAllocationMethod ?? this.chargeAllocationMethod,
      transportCharge: transportCharge ?? this.transportCharge,
      otherCharge: otherCharge ?? this.otherCharge,
      subtotal: subtotal ?? this.subtotal,
      totalGst: totalGst ?? this.totalGst,
      grandTotal: grandTotal ?? this.grandTotal,
      paidAmount: paidAmount ?? this.paidAmount,
      totalReturnAmount: totalReturnAmount ?? this.totalReturnAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentReferenceNo: paymentReferenceNo ?? this.paymentReferenceNo,
      warehouse: warehouse ?? this.warehouse,
      storageLocation: storageLocation ?? this.storageLocation,
      notes: notes ?? this.notes,
      items: items ?? this.items,
      returns: returns ?? this.returns,
      receiptLogs: receiptLogs ?? this.receiptLogs,
      customFields: customFields ?? this.customFields,
      isEdited: isEdited ?? this.isEdited,
      editCount: editCount ?? this.editCount,
      sagaId: sagaId ?? this.sagaId,
      sagaStatus: sagaStatus ?? this.sagaStatus,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class PurchaseFilterModel {
  final String searchQuery;
  final PurchaseKpiTab kpiTab;
  final PurchaseStatus? status;
  final PurchasePaymentStatus? paymentStatus;
  final String? supplierId;
  final PurchasePaymentMethod? paymentMethod;
  final DateTime? fromDate;
  final DateTime? toDate;

  const PurchaseFilterModel({
    this.searchQuery = '',
    this.kpiTab = PurchaseKpiTab.all,
    this.status,
    this.paymentStatus,
    this.supplierId,
    this.paymentMethod,
    this.fromDate,
    this.toDate,
  });

  int get activeFilterCount {
    int count = 0;
    if (status != null) count++;
    if (paymentStatus != null) count++;
    if (supplierId != null && supplierId!.isNotEmpty) count++;
    if (paymentMethod != null) count++;
    if (fromDate != null) count++;
    if (toDate != null) count++;
    return count;
  }

  PurchaseFilterModel copyWith({
    String? searchQuery,
    PurchaseKpiTab? kpiTab,
    PurchaseStatus? status,
    bool clearStatus = false,
    PurchasePaymentStatus? paymentStatus,
    bool clearPaymentStatus = false,
    String? supplierId,
    bool clearSupplierId = false,
    PurchasePaymentMethod? paymentMethod,
    bool clearPaymentMethod = false,
    DateTime? fromDate,
    bool clearFromDate = false,
    DateTime? toDate,
    bool clearToDate = false,
  }) {
    return PurchaseFilterModel(
      searchQuery: searchQuery ?? this.searchQuery,
      kpiTab: kpiTab ?? this.kpiTab,
      status: clearStatus ? null : (status ?? this.status),
      paymentStatus: clearPaymentStatus
          ? null
          : (paymentStatus ?? this.paymentStatus),
      supplierId: clearSupplierId ? null : (supplierId ?? this.supplierId),
      paymentMethod: clearPaymentMethod
          ? null
          : (paymentMethod ?? this.paymentMethod),
      fromDate: clearFromDate ? null : (fromDate ?? this.fromDate),
      toDate: clearToDate ? null : (toDate ?? this.toDate),
    );
  }
}

class PurchaseLocalDraft {
  final String id;
  final String displayName;
  final DateTime savedAt;
  final PurchaseModel purchase;

  const PurchaseLocalDraft({
    required this.id,
    required this.displayName,
    required this.savedAt,
    required this.purchase,
  });
}
