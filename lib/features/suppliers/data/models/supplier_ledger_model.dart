import 'dart:math' as math;

enum SupplierLedgerEntryType {
  purchase,
  poReceipt,
  payment,
  purchaseReturnAdjusted,
  purchaseReturnRefund,
  balanceIncrement,
  balanceDecrement,
  balanceDirectSet;

  String get badgeLabel {
    switch (this) {
      case SupplierLedgerEntryType.purchase:
        return 'PURCHASE';
      case SupplierLedgerEntryType.poReceipt:
        return 'GRN RECEIPT';
      case SupplierLedgerEntryType.payment:
        return 'PAYMENT';
      case SupplierLedgerEntryType.purchaseReturnAdjusted:
        return 'ADJUSTED';
      case SupplierLedgerEntryType.purchaseReturnRefund:
        return 'RETURN REFUND';
      case SupplierLedgerEntryType.balanceIncrement:
        return 'ADDED (+)';
      case SupplierLedgerEntryType.balanceDecrement:
        return 'REDUCED (-)';
      case SupplierLedgerEntryType.balanceDirectSet:
        return 'BALANCE SET';
    }
  }

  bool get isCreditToPayable =>
      this == SupplierLedgerEntryType.purchase ||
      this == SupplierLedgerEntryType.poReceipt ||
      this == SupplierLedgerEntryType.balanceIncrement;

  bool get isReturn =>
      this == SupplierLedgerEntryType.purchaseReturnAdjusted ||
      this == SupplierLedgerEntryType.purchaseReturnRefund;
}

class SupplierLedgerEntry {
  final String id;
  final String supplierId;
  final String? purchaseId;
  final String referenceNo;
  final SupplierLedgerEntryType type;
  final double amount;
  final double adjustedAmount;
  final double cashRefundAmount;
  final String? paymentMethod;
  final String? transactionRef;
  final double? runningInvoiceBalance;
  final double runningSupplierBalance;
  final String? notes;
  final DateTime timestamp;

  const SupplierLedgerEntry({
    required this.id,
    required this.supplierId,
    this.purchaseId,
    required this.referenceNo,
    required this.type,
    required this.amount,
    this.adjustedAmount = 0.0,
    this.cashRefundAmount = 0.0,
    this.paymentMethod,
    this.transactionRef,
    this.runningInvoiceBalance,
    this.runningSupplierBalance = 0.0,
    this.notes,
    required this.timestamp,
  });

  SupplierLedgerEntry copyWith({
    String? id,
    String? supplierId,
    String? purchaseId,
    String? referenceNo,
    SupplierLedgerEntryType? type,
    double? amount,
    double? adjustedAmount,
    double? cashRefundAmount,
    String? paymentMethod,
    String? transactionRef,
    double? runningInvoiceBalance,
    double? runningSupplierBalance,
    String? notes,
    DateTime? timestamp,
  }) {
    return SupplierLedgerEntry(
      id: id ?? this.id,
      supplierId: supplierId ?? this.supplierId,
      purchaseId: purchaseId ?? this.purchaseId,
      referenceNo: referenceNo ?? this.referenceNo,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      adjustedAmount: adjustedAmount ?? this.adjustedAmount,
      cashRefundAmount: cashRefundAmount ?? this.cashRefundAmount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      transactionRef: transactionRef ?? this.transactionRef,
      runningInvoiceBalance: runningInvoiceBalance ?? this.runningInvoiceBalance,
      runningSupplierBalance: runningSupplierBalance ?? this.runningSupplierBalance,
      notes: notes ?? this.notes,
      timestamp: timestamp ?? this.timestamp,
    );
  }
}

/// Ports the chronological per-invoice (`entryBalanceMap`) and supplier
/// running-balance computation from React `SupplierDetail.tsx`.
class SupplierLedgerCalculator {
  SupplierLedgerCalculator._();

  static final RegExp _refundNoteRegex = RegExp(r'Refund amount:\s*([\d.]+)', caseSensitive: false);

  static double parseFallbackRefundFromNotes(String? notes) {
    if (notes == null || notes.isEmpty) return 0.0;
    final match = _refundNoteRegex.firstMatch(notes);
    if (match == null) return 0.0;
    return double.tryParse(match.group(1) ?? '') ?? 0.0;
  }

  /// Processes entries oldest-to-newest to compute per-invoice remaining
  /// balance (`runningInvoiceBalance`) and cumulative supplier payable
  /// (`runningSupplierBalance`), then returns entries sorted newest-first.
  static List<SupplierLedgerEntry> computeRunningBalances(
    List<SupplierLedgerEntry> rawEntries,
  ) {
    final ascending = List<SupplierLedgerEntry>.from(rawEntries)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final Map<String, double> invoiceBalances = {};
    double supplierRunning = 0.0;
    final List<SupplierLedgerEntry> computed = [];

    for (final entry in ascending) {
      double? invoiceBalanceAfter;
      final invId = entry.purchaseId;

      switch (entry.type) {
        case SupplierLedgerEntryType.purchase:
        case SupplierLedgerEntryType.poReceipt:
          supplierRunning = _round2(supplierRunning + entry.amount);
          if (invId != null && invId.isNotEmpty) {
            final next = _round2((invoiceBalances[invId] ?? 0.0) + entry.amount);
            invoiceBalances[invId] = next;
            invoiceBalanceAfter = next;
          }
          break;
        case SupplierLedgerEntryType.payment:
          supplierRunning = _round2(math.max(0.0, supplierRunning - entry.amount));
          if (invId != null && invId.isNotEmpty) {
            final current = invoiceBalances[invId] ?? 0.0;
            final next = _round2(math.max(0.0, current - entry.amount));
            invoiceBalances[invId] = next;
            invoiceBalanceAfter = next;
          }
          break;
        case SupplierLedgerEntryType.purchaseReturnAdjusted:
        case SupplierLedgerEntryType.purchaseReturnRefund:
          final adjusted = entry.adjustedAmount > 0
              ? entry.adjustedAmount
              : (entry.type == SupplierLedgerEntryType.purchaseReturnAdjusted ? entry.amount : 0.0);
          supplierRunning = _round2(math.max(0.0, supplierRunning - adjusted));
          if (invId != null && invId.isNotEmpty) {
            final current = invoiceBalances[invId] ?? 0.0;
            final next = _round2(math.max(0.0, current - adjusted));
            invoiceBalances[invId] = next;
            invoiceBalanceAfter = next;
          }
          break;
        case SupplierLedgerEntryType.balanceIncrement:
          supplierRunning = _round2(supplierRunning + entry.amount);
          break;
        case SupplierLedgerEntryType.balanceDecrement:
          supplierRunning = _round2(math.max(0.0, supplierRunning - entry.amount));
          break;
        case SupplierLedgerEntryType.balanceDirectSet:
          supplierRunning = _round2(math.max(0.0, entry.amount));
          break;
      }

      computed.add(
        entry.copyWith(
          runningInvoiceBalance: invoiceBalanceAfter,
          runningSupplierBalance: supplierRunning,
        ),
      );
    }

    return computed.reversed.toList();
  }

  static double _round2(double v) => (v * 100).round() / 100.0;
}
