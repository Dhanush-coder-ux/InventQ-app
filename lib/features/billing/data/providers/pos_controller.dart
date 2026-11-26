import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../models/cart_item_model.dart';
import '../models/customer_model.dart';
import '../models/payment_split_model.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../repositories/billing_repository.dart';

class PosState {
  final String? sessionId;
  final List<CartItemModel> items;
  final CustomerModel customer;
  final BillDiscount billDiscount;
  final List<PaymentSplitModel> payments;
  final bool includeGst;
  final bool isLoading;
  final SaleRecordModel? lastConfirmedSale;
  final String? errorMessage;

  const PosState({
    this.sessionId,
    this.items = const [],
    required this.customer,
    this.billDiscount = const BillDiscount(mode: DiscountMode.fixedAmount, value: 0.0),
    this.payments = const [PaymentSplitModel(mode: PaymentMode.cash, amount: 0.0)],
    this.includeGst = true,
    this.isLoading = false,
    this.lastConfirmedSale,
    this.errorMessage,
  });

  /// Computed BillTotals using pricing engine
  BillTotals get billTotals {
    if (items.isEmpty) {
      return const BillTotals(
        baseSubtotal: 0.0,
        subtotal: 0.0,
        productDiscountTotal: 0.0,
        lineDiscountTotal: 0.0,
        billDiscountTotal: 0.0,
        totalDiscountGiven: 0.0,
        totalTaxable: 0.0,
        totalGst: 0.0,
        gross: 0.0,
        roundOff: 0.0,
        payable: 0.0,
        totalMrp: 0.0,
        totalSavings: 0.0,
        totalQty: 0.0,
      );
    }
    return PricingCalculator.calculateBillTotals(
      items.map((i) => i.toPricingInput()).toList(),
      billDiscount,
    );
  }

  /// Total units count
  double get totalUnits => items.fold(0.0, (sum, i) => sum + i.qty);

  /// Total amount tendered across all payment modes
  double get totalTendered {
    final raw = payments.fold(0.0, (sum, p) => sum + p.amount);
    return (raw * 100).roundToDouble() / 100.0;
  }

  /// Remaining balance due
  double get balanceDue {
    final bal = billTotals.payable - totalTendered;
    return (bal * 100).roundToDouble() / 100.0;
  }

  /// Check if bill is paid in full (within 1 paisa tolerance)
  bool get isPaidInFull => balanceDue.abs() <= 0.01;

  /// Check if customer credit allows the tendered credit amount
  bool get isCreditTenderValid {
    final creditPayment = payments.firstWhere(
      (p) => p.mode == PaymentMode.credit,
      orElse: () => const PaymentSplitModel(mode: PaymentMode.credit, amount: 0.0),
    );
    if (creditPayment.amount <= 0) return true;
    if (customer.isWalkIn) return false;
    return creditPayment.amount <= customer.availableCredit + 0.01;
  }

  PosState copyWith({
    String? sessionId,
    List<CartItemModel>? items,
    CustomerModel? customer,
    BillDiscount? billDiscount,
    List<PaymentSplitModel>? payments,
    bool? includeGst,
    bool? isLoading,
    SaleRecordModel? lastConfirmedSale,
    String? errorMessage,
    bool clearSale = false,
    bool clearError = false,
  }) {
    return PosState(
      sessionId: sessionId ?? this.sessionId,
      items: items ?? this.items,
      customer: customer ?? this.customer,
      billDiscount: billDiscount ?? this.billDiscount,
      payments: payments ?? this.payments,
      includeGst: includeGst ?? this.includeGst,
      isLoading: isLoading ?? this.isLoading,
      lastConfirmedSale: clearSale ? null : (lastConfirmedSale ?? this.lastConfirmedSale),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PosController extends StateNotifier<PosState> {
  final IBillingRepository _repo;
  String? _checkedOutSessionKey;
  bool _isCheckingOut = false;
  Future<void>? _initSessionFuture;

  PosController(this._repo) : super(PosState(customer: CustomerModel.walkIn())) {
    initSession();
  }

  Future<void> initSession() {
    _checkedOutSessionKey = null;
    final future = _runInitSession();
    _initSessionFuture = future;
    return future;
  }

  Future<void> _runInitSession() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final sid = await _repo.initCartSession();
      if (!mounted) return;
      state = state.copyWith(sessionId: sid, isLoading: false);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: 'Failed to init cart session: $e');
    } finally {
      _initSessionFuture = null;
    }
  }

  void addItem(CartItemModel newItem) {
    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) {
      return i.inventoryId == newItem.inventoryId &&
          i.variantId == newItem.variantId &&
          i.batchId == newItem.batchId;
    });

    if (idx != -1) {
      var nextQty = current[idx].qty + newItem.qty;
      if (current[idx].maxStock != null && nextQty > current[idx].maxStock!) {
        nextQty = current[idx].maxStock!;
      }
      final mergedSerials = {...current[idx].serialNumbers, ...newItem.serialNumbers}.toList();
      current[idx] = current[idx].copyWith(
        qty: nextQty,
        serialNumbers: mergedSerials,
      );
    } else {
      current.add(newItem);
    }

    _updateStateWithAutoPayment(current);
  }

  void updateItemQty(String id, double qty) {
    if (qty <= 0) {
      removeItem(id);
      return;
    }
    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) => i.id == id);
    if (idx != -1) {
      var finalQty = qty;
      if (current[idx].maxStock != null && finalQty > current[idx].maxStock!) {
        finalQty = current[idx].maxStock!;
      }
      current[idx] = current[idx].copyWith(qty: finalQty);
      _updateStateWithAutoPayment(current);
    }
  }

  void updateLineDiscount(String id, DiscountMode mode, double value) {
    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) => i.id == id);
    if (idx != -1) {
      current[idx] = current[idx].copyWith(
        lineDiscountMode: mode,
        lineDiscountValue: value,
      );
      _updateStateWithAutoPayment(current);
    }
  }

  void removeItem(String id) {
    final current = state.items.where((i) => i.id != id).toList();
    _updateStateWithAutoPayment(current);
  }

  void clearCart() {
    _updateStateWithAutoPayment([]);
  }

  void attachCustomer(CustomerModel customer) {
    state = state.copyWith(customer: customer);
  }

  void detachCustomer() {
    // Reset to walk in and remove credit payments if any
    final sanitizedPayments = state.payments.map((p) {
      if (p.mode == PaymentMode.credit) {
        return const PaymentSplitModel(mode: PaymentMode.cash, amount: 0.0);
      }
      return p;
    }).toList();

    state = state.copyWith(
      customer: CustomerModel.walkIn(),
      payments: sanitizedPayments,
    );
  }

  void setBillDiscount(DiscountMode mode, double value) {
    final discount = BillDiscount(mode: mode, value: value);
    final currentTotals = PricingCalculator.calculateBillTotals(
      state.items.map((i) => i.toPricingInput()).toList(),
      discount,
    );

    // Update single-payment tender to match new payable
    final newPayments = state.payments.length == 1
        ? [PaymentSplitModel(mode: state.payments[0].mode, amount: currentTotals.payable)]
        : state.payments;

    state = state.copyWith(
      billDiscount: discount,
      payments: newPayments,
    );
  }

  void setSinglePaymentMode(PaymentMode mode) {
    state = state.copyWith(
      payments: [PaymentSplitModel(mode: mode, amount: state.billTotals.payable)],
    );
  }

  void addSplitPayment(PaymentMode mode) {
    if (state.payments.any((p) => p.mode == mode)) return;
    final currentPaid = state.totalTendered;
    final remaining = (state.billTotals.payable - currentPaid).clamp(0.0, double.infinity);
    final next = [...state.payments, PaymentSplitModel(mode: mode, amount: remaining)];
    state = state.copyWith(payments: next);
  }

  void updatePaymentAmount(int index, double amount) {
    if (index < 0 || index >= state.payments.length) return;
    final next = List<PaymentSplitModel>.from(state.payments);
    next[index] = next[index].copyWith(amount: (amount * 100).roundToDouble() / 100.0);
    state = state.copyWith(payments: next);
  }

  void removePaymentSplit(int index) {
    if (state.payments.length <= 1) return;
    final next = List<PaymentSplitModel>.from(state.payments)..removeAt(index);
    state = state.copyWith(payments: next);
  }

  Future<SaleRecordModel?> checkoutBill() async {
    return _performCheckout(billingType: 'BILL');
  }

  Future<SaleRecordModel?> checkoutInvoice() async {
    if (state.customer.isWalkIn) {
      state = state.copyWith(errorMessage: 'Tax Invoices require an attached registered customer.');
      return null;
    }
    return _performCheckout(billingType: 'INVOICE');
  }

  Future<SaleRecordModel?> _performCheckout({required String billingType}) async {
    if (_isCheckingOut) return null;
    if (_checkedOutSessionKey != null && state.lastConfirmedSale != null) {
      state = state.copyWith(
        errorMessage: 'Order already confirmed. Start a new bill before checking out again.',
      );
      return null;
    }
    if (state.items.isEmpty) {
      state = state.copyWith(errorMessage: 'Cannot checkout an empty cart.');
      return null;
    }
    if (!state.isPaidInFull) {
      state = state.copyWith(errorMessage: 'Please settle the balance due of ₹${state.balanceDue.toStringAsFixed(2)}.');
      return null;
    }
    if (!state.isCreditTenderValid) {
      state = state.copyWith(
        errorMessage: 'Credit tender exceeds available customer limit (₹${state.customer.availableCredit.toStringAsFixed(2)}).',
      );
      return null;
    }

    _isCheckingOut = true;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      if (state.sessionId == null && _initSessionFuture != null) {
        await _initSessionFuture;
        if (!mounted) return null;
      }

      final activeSessionKey = state.sessionId ?? 'session-fallback';
      final sale = await _repo.confirmOrder(
        sessionId: activeSessionKey,
        items: state.items,
        billTotals: state.billTotals,
        payments: state.payments,
        customer: state.customer,
        billingType: billingType,
      );

      _checkedOutSessionKey = activeSessionKey;
      if (!mounted) return sale;
      state = state.copyWith(
        isLoading: false,
        lastConfirmedSale: sale,
      );
      return sale;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(isLoading: false, errorMessage: 'Checkout failed: $e');
      return null;
    } finally {
      _isCheckingOut = false;
    }
  }

  void startNextBill() {
    _checkedOutSessionKey = null;
    state = PosState(customer: CustomerModel.walkIn());
    initSession();
  }

  void _updateStateWithAutoPayment(List<CartItemModel> currentItems) {
    final totals = PricingCalculator.calculateBillTotals(
      currentItems.map((i) => i.toPricingInput()).toList(),
      state.billDiscount,
    );

    // If single payment mode, automatically sync to the payable amount
    final nextPayments = state.payments.length == 1
        ? [PaymentSplitModel(mode: state.payments[0].mode, amount: totals.payable)]
        : state.payments;

    state = state.copyWith(
      items: currentItems,
      payments: nextPayments,
    );
  }
}

final posControllerProvider = StateNotifierProvider<PosController, PosState>((ref) {
  final repo = ref.watch(billingRepositoryProvider);
  return PosController(repo);
});
