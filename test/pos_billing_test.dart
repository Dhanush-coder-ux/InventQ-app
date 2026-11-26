import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/billing/data/models/customer_model.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/billing/data/providers/pos_controller.dart';

void main() {
  group('POS Controller & Billing Engine Tests', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('Initial POS state has empty cart and walk-in customer', () {
      final state = container.read(posControllerProvider);
      expect(state.items, isEmpty);
      expect(state.customer.isWalkIn, isTrue);
      expect(state.customer.name, 'Walk-in Customer');
      expect(state.billTotals.payable, 0.0);
    });

    test('Adding item correctly computes line totals and bill totals', () {
      final notifier = container.read(posControllerProvider.notifier);

      const item = CartItemModel(
        id: 'test-item-1',
        inventoryId: 'prod-001',
        name: 'Tata Salt 1kg',
        code: '8901030381001',
        price: 28.0,
        qty: 2.0,
        gstRate: 0.0,
      );

      notifier.addItem(item);

      final state = container.read(posControllerProvider);
      expect(state.items.length, 1);
      expect(state.items.first.qty, 2.0);
      expect(state.billTotals.baseSubtotal, 56.0);
      expect(state.billTotals.payable, 56.0);
      expect(state.payments.first.amount, 56.0);
      expect(state.isPaidInFull, isTrue);
    });

    test('Adding existing item increments quantity without exceeding maxStock', () {
      final notifier = container.read(posControllerProvider.notifier);

      const item = CartItemModel(
        id: 'test-item-1',
        inventoryId: 'prod-001',
        name: 'Tata Salt 1kg',
        code: '8901030381001',
        price: 28.0,
        qty: 3.0,
        maxStock: 5.0,
        gstRate: 0.0,
      );

      notifier.addItem(item);
      notifier.addItem(item.copyWith(qty: 4.0)); // Total 7, capped at 5

      final state = container.read(posControllerProvider);
      expect(state.items.length, 1);
      expect(state.items.first.qty, 5.0);
      expect(state.billTotals.payable, 140.0);
    });

    test('3-Tier Discounts (Product + Line + Bill) calculate exact totals', () {
      final notifier = container.read(posControllerProvider.notifier);

      // Selling price 100 with 10% product discount = 90
      const item = CartItemModel(
        id: 'disc-item-1',
        inventoryId: 'prod-disc',
        name: 'Discounted Shirt',
        code: 'SHIRT-01',
        price: 100.0,
        qty: 1.0,
        productDiscountPercent: 10.0,
        gstRate: 5.0,
      );

      notifier.addItem(item);

      // Add ₹10 Line Discount -> Net = 80
      notifier.updateLineDiscount(item.id, DiscountMode.fixedAmount, 10.0);

      // Add ₹10 Bill Discount -> Net = 70
      notifier.setBillDiscount(DiscountMode.fixedAmount, 10.0);

      final state = container.read(posControllerProvider);
      expect(state.billTotals.baseSubtotal, 100.0);
      expect(state.billTotals.productDiscountTotal, 10.0);
      expect(state.billTotals.lineDiscountTotal, 10.0);
      expect(state.billTotals.billDiscountTotal, 10.0);
      expect(state.billTotals.totalDiscountGiven, 30.0);
      expect(state.billTotals.payable, 70.0);
    });

    test('Customer attachment & credit tender validation', () {
      final notifier = container.read(posControllerProvider.notifier);

      const customer = CustomerModel(
        id: 'cust-test',
        name: 'Rahul Sharma',
        phone: '9876543210',
        creditLimit: 5000.0,
        outstanding: 4000.0, // Available = 1000.0
      );

      notifier.attachCustomer(customer);
      var state = container.read(posControllerProvider);
      expect(state.customer.isWalkIn, isFalse);
      expect(state.customer.availableCredit, 1000.0);

      // Add expensive item (₹1500)
      notifier.addItem(const CartItemModel(
        id: 'item-exp',
        inventoryId: 'prod-exp',
        name: 'Expensive Item',
        code: 'EXP-01',
        price: 1500.0,
        qty: 1.0,
      ));

      notifier.setSinglePaymentMode(PaymentMode.credit);
      state = container.read(posControllerProvider);

      // Credit payment is 1500, but available is only 1000 -> invalid!
      expect(state.isCreditTenderValid, isFalse);

      // Split tender: 1000 Credit + 500 Cash
      notifier.updatePaymentAmount(0, 1000.0);
      notifier.addSplitPayment(PaymentMode.cash);
      state = container.read(posControllerProvider);

      expect(state.isCreditTenderValid, isTrue);
      expect(state.isPaidInFull, isTrue);
    });

    test('Checkout Bill creates order and resets session', () async {
      final notifier = container.read(posControllerProvider.notifier);

      notifier.addItem(const CartItemModel(
        id: 'item-salt',
        inventoryId: 'prod-001',
        name: 'Tata Salt 1kg',
        code: '8901030381001',
        price: 28.0,
        qty: 1.0,
        gstRate: 0.0,
      ));

      final sale = await notifier.checkoutBill();
      expect(sale, isNotNull);
      expect(sale!.billingType, 'BILL');
      expect(sale.calculationInfos.payable, 28.0);
      expect(sale.status, 'Completed');

      // Now reset for next bill
      notifier.startNextBill();
      final freshState = container.read(posControllerProvider);
      expect(freshState.items, isEmpty);
      expect(freshState.customer.isWalkIn, isTrue);
    });

    // ── Regression: Bug 4 — Duplicate checkout prevention ──────────────────
    test('Duplicate checkout is blocked until startNextBill() resets the lock', () async {
      final notifier = container.read(posControllerProvider.notifier);

      notifier.addItem(const CartItemModel(
        id: 'dup-item',
        inventoryId: 'prod-dup',
        name: 'Rice 5kg',
        code: 'RICE-5KG',
        price: 250.0,
        qty: 1.0,
        gstRate: 0.0,
      ));

      // First checkout succeeds
      final firstSale = await notifier.checkoutBill();
      expect(firstSale, isNotNull, reason: 'First checkout must succeed');

      // Second checkout on the same session must be blocked
      final secondAttempt = await notifier.checkoutBill();
      expect(secondAttempt, isNull, reason: 'Duplicate checkout must return null');
      final blockedState = container.read(posControllerProvider);
      expect(blockedState.errorMessage, isNotNull);
      expect(blockedState.errorMessage, contains('already confirmed'));

      // After startNextBill() the lock is released
      notifier.startNextBill();
      notifier.addItem(const CartItemModel(
        id: 'new-item',
        inventoryId: 'prod-new',
        name: 'Sugar 1kg',
        code: 'SUGAR-1KG',
        price: 50.0,
        qty: 1.0,
        gstRate: 0.0,
      ));

      final thirdCheckout = await notifier.checkoutBill();
      expect(thirdCheckout, isNotNull, reason: 'Third checkout on a new session must succeed');
    });

    // ── Regression: Bug 4 — Empty cart cannot be checked out ───────────────
    test('Checkout with empty cart returns null and sets error', () async {
      final notifier = container.read(posControllerProvider.notifier);
      // Cart is empty by default
      final result = await notifier.checkoutBill();
      expect(result, isNull);
      final state = container.read(posControllerProvider);
      expect(state.errorMessage, contains('empty cart'));
    });

    // ── Regression: Bug 4 — Unpaid bill cannot be checked out ──────────────
    test('Checkout with balance due returns null and sets error', () async {
      final notifier = container.read(posControllerProvider.notifier);
      notifier.addItem(const CartItemModel(
        id: 'balance-item',
        inventoryId: 'prod-b',
        name: 'Soap',
        code: 'SOAP-01',
        price: 100.0,
        qty: 1.0,
        gstRate: 0.0,
      ));
      // Manually set payment to only 50 — balance due = 50
      notifier.updatePaymentAmount(0, 50.0);

      final result = await notifier.checkoutBill();
      expect(result, isNull);
      final state = container.read(posControllerProvider);
      expect(state.errorMessage, contains('balance due'));
    });

    // ── Regression: Bug 4 — Concurrent double-tap only places one order ──────
    test('Concurrent checkout calls only submit one order', () async {
      final notifier = container.read(posControllerProvider.notifier);
      notifier.addItem(const CartItemModel(
        id: 'double-tap-item',
        inventoryId: 'prod-dt',
        name: 'Coffee 200g',
        code: 'COF-200',
        price: 180.0,
        qty: 1.0,
        gstRate: 0.0,
      ));

      final results = await Future.wait([
        notifier.checkoutBill(),
        notifier.checkoutBill(),
      ]);

      final nonNullSales = results.where((s) => s != null).toList();
      expect(nonNullSales.length, 1, reason: 'Only the first concurrent tap should complete');
    });
  });
}
