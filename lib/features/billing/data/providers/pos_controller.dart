import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../auth/data/models/shop_model.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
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
  final String roundOffType; // 'NONE', '+', '-'
  final double roundOffAmount;
  final List<PaymentSplitModel> payments;
  final bool includeGst;
  final bool isLoading;
  final SaleRecordModel? lastConfirmedSale;
  final String? errorMessage;

  const PosState({
    this.sessionId,
    this.items = const [],
    required this.customer,
    this.billDiscount = const BillDiscount(
      mode: DiscountMode.fixedAmount,
      value: 0.0,
    ),
    this.roundOffType = 'NONE',
    this.roundOffAmount = 0.0,
    this.payments = const [
      PaymentSplitModel(mode: PaymentMode.cash, amount: 0.0),
    ],
    this.includeGst = true,
    this.isLoading = false,
    this.lastConfirmedSale,
    this.errorMessage,
  });

  /// Computed BillTotals using pricing engine (with optional manual round-off)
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
    final base = PricingCalculator.calculateBillTotals(
      items.map((i) => i.toPricingInput()).toList(),
      billDiscount,
      isGstRegistered: includeGst,
    );
    return _applyManualRoundOff(base, roundOffType, roundOffAmount);
  }

  /// Maximum amount allowed for negative round-off
  double get maxNegativeRoundOff {
    if (items.isEmpty) return 0.0;
    final base = PricingCalculator.calculateBillTotals(
      items.map((i) => i.toPricingInput()).toList(),
      billDiscount,
      isGstRegistered: includeGst,
    );
    return base.payable;
  }

  static BillTotals _applyManualRoundOff(
    BillTotals base,
    String type,
    double amount,
  ) {
    final clean = (amount.isFinite && amount > 0)
        ? (amount * 100).roundToDouble() / 100.0
        : 0.0;
    if (type == 'NONE' || clean == 0.0) return base;
    final double signed = type == '-'
        ? -clean.clamp(0.0, base.payable)
        : clean;
    final nextPayable =
        ((base.payable + signed).clamp(0.0, double.infinity) * 100)
            .roundToDouble() /
        100.0;
    return BillTotals(
      baseSubtotal: base.baseSubtotal,
      subtotal: base.subtotal,
      productDiscountTotal: base.productDiscountTotal,
      lineDiscountTotal: base.lineDiscountTotal,
      billDiscountTotal: base.billDiscountTotal,
      totalDiscountGiven: base.totalDiscountGiven,
      totalTaxable: base.totalTaxable,
      totalGst: base.totalGst,
      gross: base.gross,
      roundOff: (signed * 100).roundToDouble() / 100.0,
      payable: nextPayable,
      totalMrp: base.totalMrp,
      totalSavings: base.totalSavings,
      totalQty: base.totalQty,
      lines: base.lines,
      taxGroups: base.taxGroups,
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

  /// Check if bill is overpaid beyond 1 paisa tolerance
  bool get isOverpaid =>
      payments.any((p) => p.amount >= 0) && balanceDue < -0.01;

  /// Check if bill is paid in full (within 1 paisa tolerance)
  bool get isPaidInFull =>
      payments.every((p) => p.amount >= 0) && balanceDue.abs() <= 0.01;

  /// Check if customer credit allows the tendered credit amount
  bool get isCreditTenderValid {
    final creditPayment = payments.firstWhere(
      (p) => p.mode == PaymentMode.credit,
      orElse: () =>
          const PaymentSplitModel(mode: PaymentMode.credit, amount: 0.0),
    );
    if (creditPayment.amount <= 0) return true;
    if (customer.isWalkIn) return false;
    return creditPayment.amount <= customer.availableCredit + 0.01;
  }

  /// First payment mode available for a new split row
  PaymentMode? get nextAvailableSplitMode {
    final used = payments.map((p) => p.mode).toSet();
    final candidates = [
      PaymentMode.cash,
      PaymentMode.upi,
      PaymentMode.card,
      PaymentMode.bank,
      if (!customer.isWalkIn) PaymentMode.credit,
    ];
    for (final m in candidates) {
      if (!used.contains(m)) return m;
    }
    return null;
  }

  PosState copyWith({
    String? sessionId,
    List<CartItemModel>? items,
    CustomerModel? customer,
    BillDiscount? billDiscount,
    String? roundOffType,
    double? roundOffAmount,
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
      roundOffType: roundOffType ?? this.roundOffType,
      roundOffAmount: roundOffAmount ?? this.roundOffAmount,
      payments: payments ?? this.payments,
      includeGst: includeGst ?? this.includeGst,
      isLoading: isLoading ?? this.isLoading,
      lastConfirmedSale: clearSale
          ? null
          : (lastConfirmedSale ?? this.lastConfirmedSale),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PosController extends StateNotifier<PosState> {
  final IBillingRepository _repo;
  String? _checkedOutSessionKey;
  bool _isCheckingOut = false;
  Future<void>? _initSessionFuture;
  bool _defaultIncludeGst;

  PosController(this._repo, {bool initialIncludeGst = true})
    : _defaultIncludeGst = initialIncludeGst,
      super(
        PosState(
          customer: CustomerModel.walkIn(),
          includeGst: initialIncludeGst,
        ),
      ) {
    initSession();
  }

  void setIncludeGst(bool includeGst) {
    if (state.includeGst == includeGst && _defaultIncludeGst == includeGst) {
      return;
    }
    _defaultIncludeGst = includeGst;
    final totals = PricingCalculator.calculateBillTotals(
      state.items.map((i) => i.toPricingInput()).toList(),
      state.billDiscount,
      isGstRegistered: includeGst,
    );
    final nextPayments = state.payments.length == 1
        ? [
            PaymentSplitModel(
              mode: state.payments[0].mode,
              amount: totals.payable,
            ),
          ]
        : state.payments;
    state = state.copyWith(includeGst: includeGst, payments: nextPayments);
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
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to init cart session: $e',
      );
    } finally {
      _initSessionFuture = null;
    }
  }

  void addItem(CartItemModel newItem) {
    if (newItem.isStockTracked &&
        newItem.maxStock != null &&
        newItem.maxStock! <= 0) {
      state = state.copyWith(
        errorMessage: '${newItem.name} is out of stock (0 available).',
      );
      return;
    }
    if (newItem.qty <= 0) {
      state = state.copyWith(errorMessage: 'Quantity must be greater than 0.');
      return;
    }
    if (newItem.isSerialTracked &&
        newItem.serialNumbers.length != newItem.qty.round()) {
      state = state.copyWith(
        errorMessage:
            'Select exactly ${newItem.qty.round()} serial number(s) for ${newItem.name}.',
      );
      return;
    }

    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) {
      return i.inventoryId == newItem.inventoryId &&
          i.variantId == newItem.variantId &&
          i.batchId == newItem.batchId &&
          i.unit == newItem.unit;
    });

    CartItemModel syncedItem;
    if (idx != -1) {
      final existing = current[idx];
      if (existing.isSerialTracked || newItem.isSerialTracked) {
        final mergedSerials = <String>[
          ...existing.serialNumbers,
          ...newItem.serialNumbers.where(
            (s) => !existing.serialNumbers.contains(s),
          ),
        ];
        final mergedIds = <String, String>{
          ...existing.serialIds,
          ...newItem.serialIds,
        };
        var nextQty = mergedSerials.length.toDouble();
        if (existing.maxStock != null && nextQty > existing.maxStock!) {
          state = state.copyWith(
            errorMessage:
                'Cannot add more than ${existing.maxStock!.toStringAsFixed(0)} in stock for ${existing.name}.',
          );
          return;
        }
        syncedItem = existing.copyWith(
          qty: nextQty,
          serialNumbers: mergedSerials,
          serialIds: mergedIds,
          isSerialTracked: true,
        );
      } else {
        var nextQty = existing.qty + newItem.qty;
        if (existing.maxStock != null && nextQty > existing.maxStock!) {
          nextQty = existing.maxStock!;
        }
        syncedItem = existing.copyWith(qty: nextQty);
      }
      current[idx] = syncedItem;
    } else {
      syncedItem = newItem;
      current.add(syncedItem);
    }

    _updateStateWithAutoPayment(current, clearError: true);
    unawaited(_syncCartAdd(syncedItem));
  }

  void updateItemQty(String id, double qty) {
    if (qty <= 0) {
      removeItem(id);
      return;
    }
    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final existing = current[idx];

    var finalQty = qty;
    if (existing.maxStock != null && finalQty > existing.maxStock!) {
      finalQty = existing.maxStock!;
    }

    CartItemModel updated;
    if (existing.isSerialTracked) {
      final targetCount = finalQty.round();
      if (targetCount > existing.serialNumbers.length) {
        state = state.copyWith(
          errorMessage:
              'Edit serial selection to increase quantity for ${existing.name}.',
        );
        return;
      }
      updated = existing.copyWith(
        qty: targetCount.toDouble(),
        serialNumbers: existing.serialNumbers.take(targetCount).toList(),
      );
    } else {
      updated = existing.copyWith(qty: finalQty);
    }

    current[idx] = updated;
    _updateStateWithAutoPayment(current, clearError: true);
    unawaited(_syncCartAdd(updated));
  }

  void updateItemSelection(String id, CartItemModel replacement) {
    if (replacement.isStockTracked &&
        (replacement.maxStock == null || replacement.maxStock! <= 0)) {
      state = state.copyWith(
        errorMessage: '${replacement.name} is out of stock (0 available).',
      );
      return;
    }
    if (replacement.isSerialTracked &&
        replacement.serialNumbers.length != replacement.qty.round()) {
      state = state.copyWith(
        errorMessage:
            'Select exactly ${replacement.qty.round()} serial number(s) for ${replacement.name}.',
      );
      return;
    }
    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final previous = current[idx];
    final updated = replacement.copyWith(id: previous.id);
    current[idx] = updated;
    _updateStateWithAutoPayment(current, clearError: true);
    if (previous.inventoryId != updated.inventoryId ||
        previous.variantId != updated.variantId ||
        previous.batchId != updated.batchId) {
      unawaited(_syncCartRemove(previous));
    }
    unawaited(_syncCartAdd(updated));
  }

  void updateItemUnit(String id, String unitName, double factor) {
    if (factor <= 0) return;
    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final existing = current[idx];
    if (existing.isSerialTracked) {
      state = state.copyWith(
        errorMessage: 'Unit switching is disabled for serial-tracked items.',
      );
      return;
    }

    final baseP = existing.basePrice ?? existing.price;
    final baseS = existing.baseMaxStock ?? existing.maxStock;
    final newPrice = ((baseP * factor) * 1000000).roundToDouble() / 1000000.0;
    final newMax = (baseS != null && existing.isStockTracked)
        ? (baseS / factor).floorToDouble()
        : existing.maxStock;
    if (existing.isStockTracked && (newMax == null || newMax <= 0)) {
      state = state.copyWith(
        errorMessage:
            'Insufficient stock to sell ${existing.name} in $unitName.',
      );
      return;
    }
    final newQty = (newMax != null && existing.qty > newMax)
        ? newMax
        : existing.qty;

    final updated = existing.copyWith(
      unit: unitName,
      baseUnit: existing.baseUnit ?? existing.unit,
      unitFactor: factor,
      basePrice: baseP,
      baseMaxStock: baseS,
      price: newPrice,
      maxStock: newMax,
      qty: newQty,
    );
    current[idx] = updated;
    _updateStateWithAutoPayment(current, clearError: true);
    unawaited(_syncCartAdd(updated));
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

  /// Toggles a cart line between its default Sell Price and MRP in 1 click.
  /// Switching to MRP automatically disables the product offer discount;
  /// switching back to Sell Price re-enables the product offer discount.
  void toggleItemSellAtMrp(String id) {
    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final item = current[idx];
    final mrp = item.mrp;
    if (mrp == null || mrp <= 0) return;

    final nextSellAtMrp = !item.sellAtMrp;
    final baseUnitPrice = item.basePrice ?? item.price;
    final factor = item.unitFactor > 0 ? item.unitFactor : 1.0;
    final nextPrice = nextSellAtMrp ? mrp * factor : baseUnitPrice * factor;

    final updated = item.copyWith(
      basePrice: baseUnitPrice,
      price: ((nextPrice * 1000000).roundToDouble()) / 1000000.0,
      sellAtMrp: nextSellAtMrp,
      productDiscountEnabled: !nextSellAtMrp,
    );
    current[idx] = updated;
    _updateStateWithAutoPayment(current, clearError: true);
    unawaited(_syncCartAdd(updated));
  }

  /// Turns the product-level offer discount (from Add Product) ON or OFF.
  void toggleItemProductDiscount(String id) {
    final current = List<CartItemModel>.from(state.items);
    final idx = current.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    final item = current[idx];
    if (!item.hasProductDiscount) return;

    final nextEnabled = item.sellAtMrp ? true : !item.productDiscountEnabled;
    final baseUnitPrice = item.basePrice ?? item.price;
    final factor = item.unitFactor > 0 ? item.unitFactor : 1.0;
    final updated = item.copyWith(
      basePrice: baseUnitPrice,
      price: item.sellAtMrp ? baseUnitPrice * factor : item.price,
      sellAtMrp: false,
      productDiscountEnabled: nextEnabled,
    );
    current[idx] = updated;
    _updateStateWithAutoPayment(current, clearError: true);
    unawaited(_syncCartAdd(updated));
  }

  void removeItem(String id) {
    final removed = state.items.cast<CartItemModel?>().firstWhere(
      (i) => i?.id == id,
      orElse: () => null,
    );
    final current = state.items.where((i) => i.id != id).toList();
    _updateStateWithAutoPayment(current, clearError: true);
    if (removed != null) {
      unawaited(_syncCartRemove(removed));
    }
  }

  void clearCart() {
    final previous = List<CartItemModel>.from(state.items);
    _updateStateWithAutoPayment([], clearError: true);
    for (final item in previous) {
      unawaited(_syncCartRemove(item));
    }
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
    final baseTotals = PricingCalculator.calculateBillTotals(
      state.items.map((i) => i.toPricingInput()).toList(),
      discount,
      isGstRegistered: state.includeGst,
    );
    final currentTotals = PosState._applyManualRoundOff(
      baseTotals,
      state.roundOffType,
      state.roundOffAmount,
    );

    // Update single-payment tender to match new payable
    final newPayments = state.payments.length == 1
        ? [
            PaymentSplitModel(
              mode: state.payments[0].mode,
              amount: currentTotals.payable,
            ),
          ]
        : state.payments;

    state = state.copyWith(billDiscount: discount, payments: newPayments);
  }

  void setRoundOff(String type, double amount) {
    final cleanAmt = (amount.isFinite && amount > 0)
        ? (amount * 100).roundToDouble() / 100.0
        : 0.0;
    final clampedAmt = type == '-'
        ? cleanAmt.clamp(0.0, state.maxNegativeRoundOff)
        : cleanAmt;
    final nextType = (type == 'NONE' || clampedAmt == 0.0) ? 'NONE' : type;
    final baseTotals = PricingCalculator.calculateBillTotals(
      state.items.map((i) => i.toPricingInput()).toList(),
      state.billDiscount,
      isGstRegistered: state.includeGst,
    );
    final adjusted = PosState._applyManualRoundOff(
      baseTotals,
      nextType,
      clampedAmt,
    );
    final newPayments = state.payments.length == 1
        ? [
            PaymentSplitModel(
              mode: state.payments[0].mode,
              amount: adjusted.payable,
            ),
          ]
        : state.payments;
    state = state.copyWith(
      roundOffType: nextType,
      roundOffAmount: clampedAmt,
      payments: newPayments,
      clearError: true,
    );
  }

  void setSinglePaymentMode(PaymentMode mode) {
    if (mode == PaymentMode.credit && state.customer.isWalkIn) {
      state = state.copyWith(
        errorMessage: 'Attach a registered customer to pay on credit.',
      );
      return;
    }
    state = state.copyWith(
      payments: [
        PaymentSplitModel(mode: mode, amount: state.billTotals.payable),
      ],
      clearError: true,
    );
  }

  void addSplitPayment([PaymentMode? mode]) {
    final targetMode = mode ?? state.nextAvailableSplitMode;
    if (targetMode == null) return;
    if (state.payments.any((p) => p.mode == targetMode)) return;
    if (targetMode == PaymentMode.credit && state.customer.isWalkIn) {
      state = state.copyWith(
        errorMessage: 'Attach a registered customer to split onto On Credit.',
      );
      return;
    }
    final currentPaid = state.totalTendered;
    final remaining =
        ((state.billTotals.payable - currentPaid).clamp(0.0, double.infinity) *
                100)
            .roundToDouble() /
        100.0;
    final next = [
      ...state.payments,
      PaymentSplitModel(mode: targetMode, amount: remaining),
    ];
    state = state.copyWith(payments: next, clearError: true);
  }

  void updatePaymentMode(int index, PaymentMode mode) {
    if (index < 0 || index >= state.payments.length) return;
    if (mode == PaymentMode.credit && state.customer.isWalkIn) {
      state = state.copyWith(
        errorMessage: 'Attach a registered customer to pay on credit.',
      );
      return;
    }
    if (state.payments.asMap().entries.any(
      (e) => e.key != index && e.value.mode == mode,
    )) {
      state = state.copyWith(
        errorMessage:
            '${mode.displayName} is already added in another payment split.',
      );
      return;
    }
    final next = List<PaymentSplitModel>.from(state.payments);
    next[index] = next[index].copyWith(mode: mode);
    state = state.copyWith(payments: next, clearError: true);
  }

  void updatePaymentAmount(int index, double amount) {
    if (index < 0 || index >= state.payments.length) return;
    final sanitized = amount < 0 ? 0.0 : amount;
    final next = List<PaymentSplitModel>.from(state.payments);
    next[index] = next[index].copyWith(
      amount: (sanitized * 100).roundToDouble() / 100.0,
    );
    state = state.copyWith(payments: next, clearError: true);
  }

  void removePaymentSplit(int index) {
    if (state.payments.length <= 1) return;
    final next = List<PaymentSplitModel>.from(state.payments)..removeAt(index);
    if (next.length == 1) {
      next[0] = next[0].copyWith(amount: state.billTotals.payable);
    }
    state = state.copyWith(payments: next, clearError: true);
  }

  Future<SaleRecordModel?> checkoutBill({
    Map<String, String> documentCustomFields = const {},
  }) async {
    return _performCheckout(
      billingType: 'BILL',
      documentCustomFields: documentCustomFields,
    );
  }

  Future<SaleRecordModel?> checkoutInvoice({
    Map<String, String> documentCustomFields = const {},
  }) async {
    if (state.customer.isWalkIn) {
      state = state.copyWith(
        errorMessage: 'Tax Invoices require an attached registered customer.',
      );
      return null;
    }
    return _performCheckout(
      billingType: 'INVOICE',
      documentCustomFields: documentCustomFields,
    );
  }

  Future<SaleRecordModel?> _performCheckout({
    required String billingType,
    Map<String, String> documentCustomFields = const {},
  }) async {
    if (_isCheckingOut) return null;
    if (_checkedOutSessionKey != null && state.lastConfirmedSale != null) {
      state = state.copyWith(
        errorMessage:
            'Order already confirmed. Start a new bill before checking out again.',
      );
      return null;
    }
    if (state.items.isEmpty) {
      state = state.copyWith(errorMessage: 'Cannot checkout an empty cart.');
      return null;
    }
    if (!state.isPaidInFull) {
      state = state.copyWith(
        errorMessage:
            'Please settle the balance due of ₹${state.balanceDue.toStringAsFixed(2)}.',
      );
      return null;
    }
    if (!state.isCreditTenderValid) {
      state = state.copyWith(
        errorMessage:
            'Credit tender exceeds available customer limit (₹${state.customer.availableCredit.toStringAsFixed(2)}).',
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
      var sale = await _repo.confirmOrder(
        sessionId: activeSessionKey,
        items: state.items,
        billTotals: state.billTotals,
        payments: state.payments,
        customer: state.customer,
        billingType: billingType,
        includeGst: state.includeGst,
      );

      final mergedInfos = Map<String, dynamic>.from(sale.additionalInfos);
      if (documentCustomFields.isNotEmpty) {
        mergedInfos['custom_field_values'] = documentCustomFields;
      }
      final existingItemAttrs = mergedInfos['item_attrs'] is Map
          ? Map<String, dynamic>.from(mergedInfos['item_attrs'] as Map)
          : <String, dynamic>{};
      for (final ci in state.items) {
        final key = ci.inventoryId.isNotEmpty ? ci.inventoryId : ci.id;
        final prevAttrs = existingItemAttrs[key] is Map
            ? Map<String, dynamic>.from(existingItemAttrs[key] as Map)
            : <String, dynamic>{};
        if ((ci.variantName ?? '').trim().isNotEmpty &&
            (prevAttrs['size'] ?? '').toString().trim().isEmpty) {
          prevAttrs['size'] = ci.variantName!.trim();
        }
        if (ci.unit.trim().isNotEmpty &&
            (prevAttrs['pack'] ?? '').toString().trim().isEmpty) {
          prevAttrs['pack'] = ci.unit.trim();
        }
        if ((ci.batchNumber ?? '').trim().isNotEmpty &&
            (prevAttrs['batch'] ?? '').toString().trim().isEmpty) {
          prevAttrs['batch'] = ci.batchNumber!.trim();
        }
        if (ci.hsnCode.trim().isNotEmpty &&
            (prevAttrs['hsn'] ?? '').toString().trim().isEmpty) {
          prevAttrs['hsn'] = ci.hsnCode.trim();
        }
        if (ci.mrp != null &&
            ci.mrp! > 0 &&
            (prevAttrs['mrp'] ?? '').toString().trim().isEmpty) {
          prevAttrs['mrp'] = ci.mrp!.toStringAsFixed(2);
        }
        if (prevAttrs.isNotEmpty) {
          existingItemAttrs[key] = prevAttrs;
        }
      }
      if (existingItemAttrs.isNotEmpty) {
        mergedInfos['item_attrs'] = existingItemAttrs;
      }
      if (mergedInfos.isNotEmpty || sale.billingType != billingType) {
        sale = sale.copyWith(
          billingType: billingType,
          additionalInfos: mergedInfos.isNotEmpty ? mergedInfos : null,
        );
      }

      _checkedOutSessionKey = activeSessionKey;
      if (!mounted) return sale;
      state = state.copyWith(isLoading: false, lastConfirmedSale: sale);
      return sale;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Checkout failed: $e',
      );
      return null;
    } finally {
      _isCheckingOut = false;
    }
  }

  Future<void> _syncCartAdd(CartItemModel item) async {
    try {
      if (state.sessionId == null) {
        if (_initSessionFuture != null) {
          await _initSessionFuture;
        } else {
          await initSession();
        }
      }
      if (!mounted) return;
      final sid = state.sessionId;
      if (sid != null && sid.isNotEmpty) {
        await _repo.syncCartAdd(sessionId: sid, item: item);
      }
    } catch (_) {}
  }

  Future<void> _syncCartRemove(CartItemModel item) async {
    try {
      final sid = state.sessionId;
      if (sid != null && sid.isNotEmpty) {
        await _repo.syncCartRemove(sessionId: sid, item: item);
      }
    } catch (_) {}
  }

  void _releaseActiveSessionIfUnconfirmed() {
    final sid = state.sessionId;
    if (_checkedOutSessionKey == null &&
        sid != null &&
        sid.isNotEmpty &&
        state.items.isNotEmpty) {
      unawaited(_repo.cancelCartSession(sid));
    }
  }

  Future<void> cancelCurrentSessionAndReset() async {
    final sid = state.sessionId;
    if (_checkedOutSessionKey == null && sid != null && sid.isNotEmpty) {
      await _repo.cancelCartSession(sid);
    }
    _checkedOutSessionKey = null;
    if (!mounted) return;
    state = PosState(
      customer: CustomerModel.walkIn(),
      includeGst: _defaultIncludeGst,
    );
    await initSession();
  }

  void startNextBill() {
    _releaseActiveSessionIfUnconfirmed();
    _checkedOutSessionKey = null;
    state = PosState(
      customer: CustomerModel.walkIn(),
      includeGst: _defaultIncludeGst,
    );
    initSession();
  }

  @override
  void dispose() {
    _releaseActiveSessionIfUnconfirmed();
    super.dispose();
  }

  void _updateStateWithAutoPayment(
    List<CartItemModel> currentItems, {
    bool clearError = false,
  }) {
    final baseTotals = PricingCalculator.calculateBillTotals(
      currentItems.map((i) => i.toPricingInput()).toList(),
      state.billDiscount,
      isGstRegistered: state.includeGst,
    );
    final totals = PosState._applyManualRoundOff(
      baseTotals,
      state.roundOffType,
      state.roundOffAmount,
    );

    // If single payment mode, automatically sync to the payable amount
    final nextPayments = state.payments.length == 1
        ? [
            PaymentSplitModel(
              mode: state.payments[0].mode,
              amount: totals.payable,
            ),
          ]
        : state.payments;

    state = state.copyWith(
      items: currentItems,
      payments: nextPayments,
      clearError: clearError,
    );
  }
}

bool _resolveIncludeGst(GstConfigSettings? gstCfg, ShopModel? shop) {
  if (gstCfg != null) {
    return gstCfg.isGstRegistered && gstCfg.includeGstOnInvoices;
  }
  if (shop != null) {
    return (shop.gstin ?? '').trim().isNotEmpty;
  }
  return true;
}

final posControllerProvider = StateNotifierProvider<PosController, PosState>((
  ref,
) {
  final repo = ref.watch(billingRepositoryProvider);
  final initialCfg = ref.read(gstConfigProvider).valueOrNull;
  final initialShop = ref.read(
    authControllerProvider.select((s) => s.currentShop),
  );
  final controller = PosController(
    repo,
    initialIncludeGst: _resolveIncludeGst(initialCfg, initialShop),
  );

  ref.listen<AsyncValue<GstConfigSettings>>(gstConfigProvider, (_, next) {
    next.whenData((cfg) {
      controller.setIncludeGst(cfg.isGstRegistered && cfg.includeGstOnInvoices);
    });
  });

  ref.listen<ShopModel?>(authControllerProvider.select((s) => s.currentShop), (
    _,
    nextShop,
  ) {
    final latestCfg = ref.read(gstConfigProvider).valueOrNull;
    if (latestCfg == null && nextShop != null) {
      controller.setIncludeGst((nextShop.gstin ?? '').trim().isNotEmpty);
    }
  });

  return controller;
});
