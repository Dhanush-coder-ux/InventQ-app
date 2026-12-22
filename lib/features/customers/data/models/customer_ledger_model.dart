enum CustomerFilter {
  all('All'),
  active('Active'),
  outstanding('Has Outstanding'),
  cleared('Cleared'),
  creditEnabled('Credit Enabled');

  final String label;
  const CustomerFilter(this.label);
}

class LedgerPaymentInfo {
  final String method;
  final double amount;

  const LedgerPaymentInfo({required this.method, required this.amount});

  factory LedgerPaymentInfo.fromJson(Map<String, dynamic> json) {
    return LedgerPaymentInfo(
      method: (json['method'] ?? json['mode'] ?? 'CASH').toString(),
      amount: (json['amount'] ?? json['value'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
        'method': method,
        'amount': amount,
      };
}

/// Represents a single entry in the customer's payment & credit ledger
/// (mirrors React's clearingHistory records).
class CustomerLedgerEntry {
  final String id;
  final String customerId;
  final String type; // PAYMENT, INCREMENT, SALES_RETURN, REFUND
  final String? invoiceNo;
  final String? entityId;
  final String? entityName;
  final double? clearedAmount;
  final double? paidAmount;
  final double? totalAmount;
  final double? invoiceOutstanding;
  final double outstandingBefore;
  final double outstandingAfter;
  final String paymentMethod;
  final List<LedgerPaymentInfo> paymentInfos;
  final String notes;
  final bool isInitial;
  final DateTime createdAt;

  const CustomerLedgerEntry({
    required this.id,
    required this.customerId,
    required this.type,
    this.invoiceNo,
    this.entityId,
    this.entityName,
    this.clearedAmount,
    this.paidAmount,
    this.totalAmount,
    this.invoiceOutstanding,
    this.outstandingBefore = 0.0,
    this.outstandingAfter = 0.0,
    this.paymentMethod = 'CASH',
    this.paymentInfos = const [],
    this.notes = '',
    this.isInitial = false,
    required this.createdAt,
  });

  bool get isRefund {
    final lowerType = type.toUpperCase();
    final lowerName = (entityName ?? '').toLowerCase();
    final lowerNotes = notes.toLowerCase();
    return lowerType == 'SALES_RETURN' ||
        lowerType == 'REFUND' ||
        lowerName.contains('return') ||
        lowerNotes.contains('refund') ||
        lowerNotes.contains('return');
  }

  bool get isInitialBilled {
    final lowerNotes = notes.toLowerCase();
    return lowerNotes.contains('billed (on credit)') ||
        lowerNotes.contains('billed on credit') ||
        lowerNotes.contains('initial payment') ||
        isInitial ||
        type.toUpperCase() == 'INCREMENT';
  }

  bool get isCreditAddition {
    final lowerNotes = notes.toLowerCase();
    return isInitialBilled ||
        lowerNotes.contains('added to credit') ||
        type.toUpperCase() == 'INCREMENT';
  }
}

class PaymentCollectionRequest {
  final String customerId;
  final String orderId;
  final String invoiceNo;
  final double amount;
  final String paymentMethod; // CASH, UPI, CARD, BANK
  final String? notes;
  final double? orderOutstanding;

  const PaymentCollectionRequest({
    required this.customerId,
    required this.orderId,
    required this.invoiceNo,
    required this.amount,
    required this.paymentMethod,
    this.notes,
    this.orderOutstanding,
  });
}
