import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/sale_record_model.dart';
import '../models/return_request_model.dart';
import '../../../billing/data/models/cart_item_model.dart';
import '../../../billing/data/models/payment_split_model.dart';
import '../repositories/sales_repository.dart';

class ReturnWizardState {
  final SaleRecordModel sale;
  final int currentStep; // 1: Items, 2: Reason, 3: Mode, 4: Settlement
  final ReturnMode mode;
  final Map<String, ReturnItemSelection> selectedItems;
  final List<CartItemModel> replacementItems;
  final List<PaymentSplitModel> settlementPayments;
  final String notes;
  final bool isSubmitting;
  final String? errorMessage;
  final SaleRecordModel? completedReturnSale;

  const ReturnWizardState({
    required this.sale,
    this.currentStep = 1,
    this.mode = ReturnMode.refund,
    this.selectedItems = const {},
    this.replacementItems = const [],
    this.settlementPayments = const [PaymentSplitModel(mode: PaymentMode.cash, amount: 0.0)],
    this.notes = '',
    this.isSubmitting = false,
    this.errorMessage,
    this.completedReturnSale,
  });

  /// Total refund value of all selected return items
  double get totalReturnValue {
    double total = 0.0;
    for (final item in sale.items) {
      final sel = selectedItems[item.id];
      if (sel != null && sel.returnQty > 0) {
        final unitBilled = item.quantity > 0 ? (item.finalInclusive / item.quantity) : item.unitPrice;
        total += unitBilled * sel.returnQty;
      }
    }
    return (total * 100).roundToDouble() / 100.0;
  }

  /// Total value of replacement items (Exchange mode)
  double get totalExchangeValue {
    final raw = replacementItems.fold(0.0, (sum, i) => sum + (i.price * i.qty));
    return (raw * 100).roundToDouble() / 100.0;
  }

  /// Net Difference: if > 0, customer pays; if < 0, shop refunds; if == 0, settled
  double get netDifference {
    final diff = totalExchangeValue - totalReturnValue;
    return (diff * 100).roundToDouble() / 100.0;
  }

  ReturnWizardState copyWith({
    SaleRecordModel? sale,
    int? currentStep,
    ReturnMode? mode,
    Map<String, ReturnItemSelection>? selectedItems,
    List<CartItemModel>? replacementItems,
    List<PaymentSplitModel>? settlementPayments,
    String? notes,
    bool? isSubmitting,
    String? errorMessage,
    SaleRecordModel? completedReturnSale,
    bool clearError = false,
  }) {
    return ReturnWizardState(
      sale: sale ?? this.sale,
      currentStep: currentStep ?? this.currentStep,
      mode: mode ?? this.mode,
      selectedItems: selectedItems ?? this.selectedItems,
      replacementItems: replacementItems ?? this.replacementItems,
      settlementPayments: settlementPayments ?? this.settlementPayments,
      notes: notes ?? this.notes,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      completedReturnSale: completedReturnSale ?? this.completedReturnSale,
    );
  }
}

class ReturnWizardController extends StateNotifier<ReturnWizardState> {
  final ISalesRepository _repo;

  ReturnWizardController(this._repo, SaleRecordModel sale)
    : super(
        ReturnWizardState(
          sale: sale,
          mode: sale.canExchange && !sale.canRefund
              ? ReturnMode.exchange
              : ReturnMode.refund,
        ),
      );

  void toggleItem(SaleItemModel item) {
    final current = Map<String, ReturnItemSelection>.from(state.selectedItems);
    if (current.containsKey(item.id)) {
      current.remove(item.id);
    } else {
      final qty = item.availableForReturn >= 1 ? 1.0 : item.availableForReturn;
      final defaultSerials = item.serialNumbers.length == 1 && qty.round() == 1
          ? [item.serialNumbers.first]
          : const <String>[];
      current[item.id] = ReturnItemSelection(
        itemId: item.id,
        productId: item.productId,
        returnQty: qty,
        unit: item.unit,
        reason: ReturnReason.customerRequest,
        selectedSerials: defaultSerials,
        selectedSerialIds: item.serialIds,
      );
    }
    _updateStateAndSettlement(current);
  }

  void updateItemQty(String itemId, double qty) {
    final current = Map<String, ReturnItemSelection>.from(state.selectedItems);
    final existing = current[itemId];
    if (existing == null) return;

    final origItem = state.sale.items.firstWhere((i) => i.id == itemId);
    final clamped = qty.clamp(0.0, origItem.availableForReturn);

    if (clamped <= 0) {
      current.remove(itemId);
    } else {
      final trimmedSerials = existing.selectedSerials.length > clamped.round()
          ? existing.selectedSerials.take(clamped.round()).toList()
          : existing.selectedSerials;
      current[itemId] = existing.copyWith(
        returnQty: clamped,
        selectedSerials: trimmedSerials,
      );
    }
    _updateStateAndSettlement(current);
  }

  void updateItemReason(String itemId, ReturnReason reason) {
    final current = Map<String, ReturnItemSelection>.from(state.selectedItems);
    final existing = current[itemId];
    if (existing != null) {
      current[itemId] = existing.copyWith(reason: reason);
      state = state.copyWith(selectedItems: current, clearError: true);
    }
  }

  void toggleSerial(String itemId, String serial) {
    final current = Map<String, ReturnItemSelection>.from(state.selectedItems);
    final existing = current[itemId];
    if (existing == null) return;
    final orig = state.sale.items.firstWhere((i) => i.id == itemId);

    final serials = List<String>.from(existing.selectedSerials);
    if (serials.contains(serial)) {
      serials.remove(serial);
    } else if (serials.length < existing.returnQty.round()) {
      serials.add(serial);
    }

    final serialIds = Map<String, String>.from(existing.selectedSerialIds);
    final backendId = orig.serialIds[serial];
    if (backendId != null && backendId.isNotEmpty) {
      serialIds[serial] = backendId;
    }

    current[itemId] = existing.copyWith(
      selectedSerials: serials,
      selectedSerialIds: serialIds,
    );
    state = state.copyWith(selectedItems: current, clearError: true);
  }

  void setReturnMode(ReturnMode mode) {
    if (mode == ReturnMode.refund
        ? !state.sale.canRefund
        : !state.sale.canExchange) {
      return;
    }
    state = state.copyWith(mode: mode, clearError: true);
    _recalculateSettlement();
  }

  void addReplacementItem(CartItemModel item) {
    if (item.isStockTracked && item.maxStock != null && item.maxStock! <= 0) {
      state = state.copyWith(
        errorMessage: 'Replacement item "${item.name}" is out of stock.',
      );
      return;
    }
    if (item.isSerialTracked && item.serialNumbers.length != item.qty.round()) {
      state = state.copyWith(
        errorMessage:
            'Select exactly ${item.qty.round()} serial(s) for replacement "${item.name}".',
      );
      return;
    }
    final current = [...state.replacementItems, item];
    state = state.copyWith(replacementItems: current, clearError: true);
    _recalculateSettlement();
  }

  void removeReplacementItem(String id) {
    final current = state.replacementItems.where((i) => i.id != id).toList();
    state = state.copyWith(replacementItems: current, clearError: true);
    _recalculateSettlement();
  }

  void setNotes(String notes) {
    state = state.copyWith(notes: notes, clearError: true);
  }

  void setStep(int step) {
    state = state.copyWith(currentStep: step, clearError: true);
  }

  void setSettlementPayment(PaymentMode mode) {
    final targetAmount = state.mode == ReturnMode.refund
        ? state.totalReturnValue
        : state.netDifference.abs();
    state = state.copyWith(
      settlementPayments: [PaymentSplitModel(mode: mode, amount: targetAmount)],
      clearError: true,
    );
  }

  String? validateBeforeStep(int nextStep) {
    if (nextStep > 1) {
      if (state.selectedItems.isEmpty) {
        return 'Please select at least one item to return.';
      }
      for (final sel in state.selectedItems.values) {
        final orig = state.sale.items.cast<SaleItemModel?>().firstWhere(
              (i) => i?.id == sel.itemId,
              orElse: () => null,
            );
        if (orig != null && orig.serialNumbers.isNotEmpty) {
          final needed = sel.returnQty.round();
          if (sel.selectedSerials.length != needed) {
            return 'Select exactly $needed serial number(s) to return for ${orig.name}.';
          }
        }
      }
    }
    if (nextStep > 3 && state.mode == ReturnMode.exchange) {
      if (state.replacementItems.isEmpty) {
        return 'Please add at least one replacement item for exchange.';
      }
    }
    return null;
  }

  Future<SaleRecordModel?> submitReturn() async {
    final validationErr = validateBeforeStep(4);
    if (validationErr != null) {
      state = state.copyWith(errorMessage: validationErr);
      return null;
    }

    for (final sel in state.selectedItems.values) {
      final orig = state.sale.items.cast<SaleItemModel?>().firstWhere(
            (i) => i?.id == sel.itemId,
            orElse: () => null,
          );
      for (final sn in sel.selectedSerials) {
        final sid = (sel.selectedSerialIds[sn] ?? orig?.serialIds[sn] ?? '').trim();
        if (orig != null && orig.serialIds.isNotEmpty && (sid.isEmpty || sid.startsWith('ser-'))) {
          state = state.copyWith(
            errorMessage: 'Missing valid backend serial identifier for returned serial "$sn".',
          );
          return null;
        }
      }
    }

    if (state.mode == ReturnMode.exchange) {
      for (final rep in state.replacementItems) {
        if (rep.isSerialTracked) {
          if (rep.serialNumbers.length != rep.qty.round()) {
            state = state.copyWith(
              errorMessage:
                  'Select ${rep.qty.round()} serial(s) for replacement item ${rep.name}.',
            );
            return null;
          }
          for (final sn in rep.serialNumbers) {
            final sid = (rep.serialIds[sn] ?? '').trim();
            if (sid.isEmpty || sid.startsWith('ser-')) {
              state = state.copyWith(
                errorMessage:
                    'Missing valid backend serial identifier for replacement serial "$sn".',
              );
              return null;
            }
          }
        }
      }
    }

    final usesCredit = state.settlementPayments.any(
      (p) => p.mode == PaymentMode.credit && p.amount > 0,
    );
    if (usesCredit && (state.sale.customer == null || state.sale.customer!.isWalkIn)) {
      state = state.copyWith(
        errorMessage: 'Store Credit settlement requires a registered customer.',
      );
      return null;
    }

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final req = ReturnRequestModel(
        orderId: state.sale.id,
        mode: state.mode,
        items: state.selectedItems.values.toList(),
        replacementItems: state.replacementItems,
        settlementPayments: state.settlementPayments,
        notes: state.notes,
      );

      final updatedSale = await _repo.processReturn(req);
      if (!mounted) return updatedSale;
      state = state.copyWith(
        isSubmitting: false,
        completedReturnSale: updatedSale,
      );
      return updatedSale;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(isSubmitting: false, errorMessage: 'Return failed: $e');
      return null;
    }
  }

  void _updateStateAndSettlement(Map<String, ReturnItemSelection> items) {
    state = state.copyWith(selectedItems: items);
    _recalculateSettlement();
  }

  void _recalculateSettlement() {
    final targetAmount = state.mode == ReturnMode.refund
        ? state.totalReturnValue
        : state.netDifference.abs();
    final currentMode = state.settlementPayments.isNotEmpty
        ? state.settlementPayments.first.mode
        : PaymentMode.cash;

    state = state.copyWith(
      settlementPayments: [PaymentSplitModel(mode: currentMode, amount: targetAmount)],
    );
  }
}

final returnWizardProvider =
    StateNotifierProvider.family<ReturnWizardController, ReturnWizardState, SaleRecordModel>((ref, sale) {
  final repo = ref.watch(salesRepositoryProvider);
  return ReturnWizardController(repo, sale);
});
