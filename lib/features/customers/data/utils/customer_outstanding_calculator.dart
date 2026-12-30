import 'dart:math';
import '../models/customer_ledger_model.dart';
import '../../../sales/data/models/sale_record_model.dart';

/// Direct port of the React outstanding and ledger balance calculation logic
/// from `Customerdetail.tsx` and `RecordPaymentModal.tsx`.
class CustomerOutstandingCalculator {
  static double round2(double value) => (value * 100).roundToDouble() / 100.0;

  /// Safe payment extractor mirroring `extractPayments` in `RecordPaymentModal.tsx`.
  static List<LedgerPaymentInfo> extractPayments(dynamic source) {
    final result = <LedgerPaymentInfo>[];
    if (source == null) return result;

    void addPayment(String? method, dynamic amount) {
      if (method == null || method.trim().isEmpty) return;
      final parsed = amount is num
          ? amount.toDouble()
          : double.tryParse(amount?.toString() ?? '');
      result.add(
        LedgerPaymentInfo(
          method: method.trim(),
          amount: (parsed == null || parsed.isNaN) ? 0.0 : parsed,
        ),
      );
    }

    if (source is List) {
      for (final p in source) {
        if (p is LedgerPaymentInfo) {
          result.add(p);
        } else if (p is String) {
          addPayment(p, 0);
        } else if (p is Map) {
          final direct =
              p['method'] ??
              p['mode'] ??
              p['type'] ??
              p['payment_method'] ??
              p['payment_mode'];
          if (direct != null) {
            addPayment(direct.toString(), p['amount'] ?? p['value']);
          } else {
            for (final entry in p.entries) {
              final k = entry.key.toString();
              final val = entry.value;
              if (val is num ||
                  (val is String && double.tryParse(val) != null)) {
                addPayment(k, val);
              } else if (val is Map &&
                  (val.containsKey('amount') || val.containsKey('value'))) {
                addPayment(k, val['amount'] ?? val['value']);
              } else {
                addPayment(k, 0);
              }
            }
          }
        }
      }
    } else if (source is Map) {
      if (source['payments'] is List) {
        for (final p in (source['payments'] as List)) {
          if (p is Map) {
            addPayment(
              (p['method'] ??
                      p['mode'] ??
                      p['type'] ??
                      p['payment_method'] ??
                      'Other')
                  .toString(),
              p['amount'] ?? p['value'],
            );
          }
        }
      } else if (source.containsKey('amount') ||
          source.containsKey('cleared_amount')) {
        addPayment(
          (source['payment_method'] ??
                  source['method'] ??
                  source['mode'] ??
                  'Other')
              .toString(),
          source['amount'] ?? source['cleared_amount'],
        );
      } else {
        for (final entry in source.entries) {
          final k = entry.key.toString();
          final v = entry.value;
          if (v is num || (v is String && double.tryParse(v) != null)) {
            addPayment(k, v);
          } else if (v is Map &&
              (v.containsKey('amount') || v.containsKey('value'))) {
            addPayment(k, v['amount'] ?? v['value']);
          }
        }
      }
    }

    return result;
  }

  /// Computes already cleared amounts per invoice/order (mirrors `clearedMap`).
  static Map<String, double> computeClearedMap(
    List<CustomerLedgerEntry> clearingHistory,
  ) {
    final map = <String, double>{};

    for (final h in clearingHistory) {
      if (h.isInitialBilled || h.isCreditAddition) continue;

      final inv = (h.invoiceNo ?? h.entityId ?? '').trim().toUpperCase();
      var amt = h.clearedAmount ?? 0.0;
      if (amt == 0 && h.paymentInfos.isNotEmpty) {
        amt = h.paymentInfos
            .where((p) => !p.method.toUpperCase().contains('CREDIT'))
            .fold(0.0, (sum, p) => sum + p.amount);
      }
      if (amt == 0 && h.outstandingBefore > h.outstandingAfter) {
        amt = h.outstandingBefore - h.outstandingAfter;
      }
      if (inv.isNotEmpty && amt > 0) {
        map[inv] = (map[inv] ?? 0.0) + amt;
      }
    }

    return map;
  }

  /// Computes outstanding balance for an individual order (mirrors `getOrderOutstanding`
  /// in `RecordPaymentModal.tsx`), accounting for initial credit, refunds, exchanges,
  /// and subsequent cleared payments.
  static double computeOrderOutstanding({
    required SaleRecordModel order,
    required List<CustomerLedgerEntry> clearingHistory,
    double customerMaxOutstanding = 0.0,
  }) {
    final orderUiId = order.uiId.trim().toUpperCase();
    final orderId = order.id.trim().toUpperCase();

    final initialPayments = extractPayments(order.paymentInfos);
    double initialNonCreditPaid = 0.0;
    double initialCreditAmount = 0.0;

    for (final p in initialPayments) {
      if (p.method.toUpperCase().contains('CREDIT')) {
        initialCreditAmount += p.amount;
      } else {
        initialNonCreditPaid += p.amount;
      }
    }

    final hasOnCreditLedger = clearingHistory.any((h) {
      final noteStr = h.notes.toLowerCase();
      final inv = (h.invoiceNo ?? h.entityId ?? '').trim().toUpperCase();
      final entityId = (h.entityId ?? '').trim().toUpperCase();
      final matches =
          (orderUiId.isNotEmpty &&
              (inv == orderUiId ||
                  entityId == orderUiId ||
                  noteStr.contains(orderUiId.toLowerCase()))) ||
          (orderId.isNotEmpty &&
              (inv == orderId ||
                  entityId == orderId ||
                  noteStr.contains(orderId.toLowerCase())));
      if (!matches) return false;
      final mode =
          (h.paymentInfos.isNotEmpty
                  ? h.paymentInfos.first.method
                  : h.paymentMethod)
              .toUpperCase();
      return mode.contains('CREDIT') ||
          noteStr.contains('billed (on credit)') ||
          noteStr.contains('on credit');
    });

    final isBilledCredit = initialCreditAmount > 0 || hasOnCreditLedger;
    final baseOrderTotal = order.calculationInfos.payable;

    if (isBilledCredit &&
        initialCreditAmount == 0 &&
        initialNonCreditPaid == 0) {
      initialCreditAmount = baseOrderTotal;
    }

    // Account for refunds and exchanges in SaleRecordModel
    double totalRefundsValue = 0.0;
    double totalReplacementsValue = 0.0;
    double totalExchangedReturnedValue = 0.0;
    double exchangeNonCreditPaid = 0.0;
    double exchangeCreditAdded = 0.0;

    for (final ret in order.returns) {
      if (ret.mode.toLowerCase() == 'exchange') {
        totalExchangedReturnedValue += ret.amount;
        totalReplacementsValue += ret.replacementAmount;
        if (ret.creditAddedAmount > 0 || ret.nonCreditPaidAmount > 0) {
          exchangeCreditAdded += ret.creditAddedAmount;
          exchangeNonCreditPaid += ret.nonCreditPaidAmount;
        } else if (ret.paymentMode.toUpperCase().contains('CREDIT')) {
          final fallbackCredit = ret.replacementAmount > 0
              ? max(0.0, ret.replacementAmount - ret.amount)
              : ret.amount;
          exchangeCreditAdded += fallbackCredit;
        } else {
          final fallbackNonCredit = ret.replacementAmount > 0
              ? max(0.0, ret.replacementAmount - ret.amount)
              : ret.amount;
          exchangeNonCreditPaid += fallbackNonCredit;
        }
      } else {
        totalRefundsValue += ret.amount;
      }
    }

    final netOrderTotal = max(
      0.0,
      (totalReplacementsValue > 0 || totalExchangedReturnedValue > 0)
          ? (baseOrderTotal -
                totalExchangedReturnedValue -
                totalRefundsValue +
                totalReplacementsValue)
          : (baseOrderTotal - totalRefundsValue),
    );

    final effectiveInitialCredit = initialCreditAmount > 0
        ? initialCreditAmount
        : (isBilledCredit
              ? max(0.0, baseOrderTotal - initialNonCreditPaid)
              : 0.0);

    final effectiveInitialNonCreditPaid = isBilledCredit
        ? max(0.0, baseOrderTotal - effectiveInitialCredit)
        : initialNonCreditPaid;

    final baseDue = isBilledCredit
        ? (effectiveInitialCredit > 0
              ? effectiveInitialCredit
              : max(0.0, netOrderTotal - effectiveInitialNonCreditPaid))
        : max(0.0, netOrderTotal - effectiveInitialNonCreditPaid);

    final totalDue = isBilledCredit
        ? (baseDue + exchangeCreditAdded)
        : max(
            0.0,
            netOrderTotal -
                effectiveInitialNonCreditPaid -
                exchangeNonCreditPaid,
          );

    // Cleared payments so far for this order
    final clearedSoFar = clearingHistory.fold<double>(0.0, (sum, h) {
      if (h.isInitialBilled || h.isCreditAddition) return sum;

      final noteStr = h.notes.toLowerCase();
      final inv = (h.invoiceNo ?? h.entityId ?? '').trim().toUpperCase();
      final entityId = (h.entityId ?? '').trim().toUpperCase();

      final matches =
          (orderUiId.isNotEmpty &&
              (inv == orderUiId ||
                  entityId == orderUiId ||
                  noteStr.contains(orderUiId.toLowerCase()))) ||
          (orderId.isNotEmpty &&
              (inv == orderId ||
                  entityId == orderId ||
                  noteStr.contains(orderId.toLowerCase())));
      if (!matches) return sum;

      var amt = h.clearedAmount ?? h.paidAmount ?? 0.0;
      if (amt == 0 && h.paymentInfos.isNotEmpty) {
        amt = h.paymentInfos
            .where((p) => !p.method.toUpperCase().contains('CREDIT'))
            .fold(0.0, (s, p) => s + p.amount);
      }
      if (amt == 0 && h.outstandingBefore > h.outstandingAfter) {
        amt = h.outstandingBefore - h.outstandingAfter;
      }
      return sum + amt;
    });

    final remaining = max(0.0, totalDue - clearedSoFar);
    final result = customerMaxOutstanding > 0
        ? min(remaining, customerMaxOutstanding)
        : remaining;
    return result.isNaN ? 0.0 : round2(result);
  }

  /// Computes per-entry running invoice outstanding balances (mirrors `Customerdetail.tsx`
  /// lines 705-833) and display amounts.
  static Map<String, LedgerComputedRow> computeLedgerRows({
    required List<SaleRecordModel> customerOrders,
    required List<CustomerLedgerEntry> clearingHistory,
  }) {
    final orderInitMap = <String, double>{};
    final canonicalKeyByRef = <String, String>{};

    for (final o in customerOrders) {
      final uId = o.uiId.trim().toUpperCase();
      final rawId = o.id.trim().toUpperCase();
      final canonical = uId.isNotEmpty ? uId : rawId;

      double onCredit = 0.0;
      double nonCreditPaid = 0.0;
      for (final p in extractPayments(o.paymentInfos)) {
        if (p.method.toUpperCase().contains('CREDIT')) {
          onCredit += p.amount;
        } else {
          nonCreditPaid += p.amount;
        }
      }

      final orderTotal = o.calculationInfos.payable;
      final initialDue = onCredit > 0
          ? onCredit
          : (orderTotal > 0 ? max(0.0, orderTotal - nonCreditPaid) : 0.0);

      if (uId.isNotEmpty) {
        orderInitMap[uId] = initialDue;
        canonicalKeyByRef[uId] = canonical;
      }
      if (rawId.isNotEmpty) {
        orderInitMap[rawId] = initialDue;
        canonicalKeyByRef[rawId] = canonical;
      }
    }

    // Sort chronologically (oldest first) to track running per-invoice balances
    final sorted = List<CustomerLedgerEntry>.from(clearingHistory)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    // When `inventq-order-service` omits `payment_splits` on a credit order
    // (returning post-cleared `paid_amount`), prefer the initial ORDER_PAYMENT
    // entry's backend-recorded `remaining_amount` so cleared payments are not
    // subtracted twice.
    for (final h in sorted) {
      final rawInv = (h.invoiceNo ?? '').trim().toUpperCase();
      final rawEnt = (h.entityId ?? '').trim().toUpperCase();
      final invKey =
          canonicalKeyByRef[rawInv] ??
          canonicalKeyByRef[rawEnt] ??
          (rawInv.isNotEmpty ? rawInv : rawEnt);
      final isOrderCreditRow =
          h.type.toUpperCase() == 'ORDER_PAYMENT' &&
          h.paymentMethod.toUpperCase().contains('CREDIT');
      if (invKey.isNotEmpty && isOrderCreditRow && h.outstandingAfter > 0) {
        orderInitMap[invKey] = h.outstandingAfter;
        if (rawEnt.isNotEmpty) orderInitMap[rawEnt] = h.outstandingAfter;
        if (rawInv.isNotEmpty) orderInitMap[rawInv] = h.outstandingAfter;
      }
    }

    final runningInvBalance = <String, double>{};
    final result = <String, LedgerComputedRow>{};

    for (final h in sorted) {
      final rawInv = (h.invoiceNo ?? '').trim().toUpperCase();
      final rawEnt = (h.entityId ?? '').trim().toUpperCase();
      final invKey =
          canonicalKeyByRef[rawInv] ??
          canonicalKeyByRef[rawEnt] ??
          (rawInv.isNotEmpty ? rawInv : rawEnt);
      final defaultCleared = h.outstandingBefore > h.outstandingAfter
          ? (h.outstandingBefore - h.outstandingAfter)
          : 0.0;

      double displayAmount = 0.0;
      if (h.isInitialBilled) {
        displayAmount = h.paidAmount ?? h.clearedAmount ?? 0.0;
        if (displayAmount == 0 && h.paymentInfos.isNotEmpty) {
          displayAmount = h.paymentInfos
              .where((p) => !p.method.toUpperCase().contains('CREDIT'))
              .fold(0.0, (s, p) => s + p.amount);
        }
      } else if (h.isCreditAddition) {
        displayAmount = 0.0;
      } else {
        displayAmount = h.clearedAmount ?? h.paidAmount ?? defaultCleared;
      }

      if (displayAmount == 0 && h.isRefund && h.notes.isNotEmpty) {
        final match = RegExp(
          r'Refund amount:\s*([0-9.]+)',
          caseSensitive: false,
        ).firstMatch(h.notes);
        if (match != null && match.group(1) != null) {
          displayAmount = double.tryParse(match.group(1)!) ?? 0.0;
        }
      }

      double rowInvOutstanding = 0.0;
      // Match React Customerdetail.tsx: always prefer the backend row's
      // explicit outstanding/remaining amount over client-side recomputation.
      if (h.invoiceOutstanding != null && !h.invoiceOutstanding!.isNaN) {
        rowInvOutstanding = max(0.0, h.invoiceOutstanding!);
        if (invKey.isNotEmpty) {
          runningInvBalance[invKey] = rowInvOutstanding;
        }
      } else if (invKey.isNotEmpty) {
        double? initialCreditForOrder = orderInitMap[invKey];
        final orderTotal = h.totalAmount ?? 0.0;
        final paidUpfront = h.paidAmount ?? h.clearedAmount ?? displayAmount;
        final isFullyPaidUpfront =
            (orderTotal > 0 && paidUpfront >= orderTotal) ||
            (orderInitMap.containsKey(invKey) && orderInitMap[invKey] == 0.0);

        if (isFullyPaidUpfront) {
          rowInvOutstanding = 0.0;
          runningInvBalance[invKey] = 0.0;
        } else {
          if (initialCreditForOrder == null || initialCreditForOrder.isNaN) {
            if (h.invoiceOutstanding != null) {
              initialCreditForOrder = h.invoiceOutstanding!;
            } else if (orderTotal > 0) {
              initialCreditForOrder = max(0.0, orderTotal - paidUpfront);
            } else {
              initialCreditForOrder = h.isCreditAddition
                  ? h.outstandingAfter
                  : displayAmount;
            }
          }

          if (h.isCreditAddition) {
            final effectiveCredit = (orderTotal > 0 && paidUpfront > 0)
                ? max(0.0, orderTotal - paidUpfront)
                : initialCreditForOrder;
            runningInvBalance[invKey] = effectiveCredit;
            rowInvOutstanding = effectiveCredit;
          } else {
            final currentBal = runningInvBalance.containsKey(invKey)
                ? runningInvBalance[invKey]!
                : initialCreditForOrder;
            final newBal = max(0.0, currentBal - displayAmount);
            runningInvBalance[invKey] = newBal;
            rowInvOutstanding = newBal;
          }
        }
      } else {
        rowInvOutstanding = h.outstandingAfter;
      }

      result[h.id] = LedgerComputedRow(
        displayAmount: round2(displayAmount),
        invoiceOutstanding: round2(rowInvOutstanding),
      );
    }

    return result;
  }
}

class LedgerComputedRow {
  final double displayAmount;
  final double invoiceOutstanding;

  const LedgerComputedRow({
    required this.displayAmount,
    required this.invoiceOutstanding,
  });
}
