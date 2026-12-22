import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/billing/data/models/customer_model.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/billing/data/providers/pos_controller.dart';
import 'package:mobile_app/features/billing/data/repositories/billing_repository.dart';
import 'package:mobile_app/features/sales/data/models/sale_record_model.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/providers/settings_providers.dart';

void _expectEq(String label, double actual, double expected) {
  expect(actual, closeTo(expected, 0.001), reason: label);
}

class _SpyBillingRepository implements IBillingRepository {
  bool? lastIncludeGst;

  @override
  Future<String> initCartSession() async => 'spy-sess-1';

  @override
  Future<void> cancelCartSession(String sessionId) async {}

  @override
  Future<void> syncCartAdd({required String sessionId, required CartItemModel item}) async {}

  @override
  Future<void> syncCartRemove({required String sessionId, required CartItemModel item}) async {}

  @override
  Future<List<CartItemModel>> searchProducts(String query) async => const [];

  @override
  Future<CartItemModel?> getProductByBarcode(String barcode) async => null;

  @override
  Future<List<CustomerModel>> searchCustomers(String query) async => const [];

  @override
  Future<CustomerModel> createCustomer({
    required String name,
    required String phone,
    required String city,
    String? email,
    double creditLimit = 0.0,
  }) async {
    return CustomerModel(id: 'c-spy', name: name, phone: phone);
  }

  @override
  Future<SaleRecordModel> confirmOrder({
    required String sessionId,
    required List<CartItemModel> items,
    required BillTotals billTotals,
    required List<PaymentSplitModel> payments,
    CustomerModel? customer,
    String billingType = 'BILL',
    bool includeGst = true,
  }) async {
    lastIncludeGst = includeGst;
    return SaleRecordModel(
      id: 'ord-spy',
      uiId: 'ORD-SPY-1',
      date: DateTime(2026, 11, 27),
      customer: customer,
      items: const [],
      calculationInfos: billTotals,
      paymentInfos: const {'CASH': 100.0},
    );
  }
}

void main() {
  group('PricingCalculator React Parity (pricing.test.ts vectors)', () {
    test('User Case & T1-T5: inclusive tax split vectors', () {
      // User Case: ₹95 at 18% GST
      final tUser = PricingCalculator.calculateTaxSplit(95, 18);
      _expectEq('User Taxable', tUser.taxableValue, 80.51);
      _expectEq('User GST', tUser.gstAmount, 14.49);
      _expectEq('User CGST', tUser.cgst, 7.25);
      _expectEq('User SGST', tUser.sgst, 7.24);
      _expectEq('User Total', tUser.taxableValue + tUser.cgst + tUser.sgst, 95.00);

      // T1: ₹105 at 5% GST
      final t1 = PricingCalculator.calculateTaxSplit(105, 5);
      _expectEq('T1 Taxable', t1.taxableValue, 100.00);
      _expectEq('T1 GST', t1.gstAmount, 5.00);
      _expectEq('T1 CGST', t1.cgst, 2.50);
      _expectEq('T1 SGST', t1.sgst, 2.50);

      // T2: ₹100 at 5% GST
      final t2 = PricingCalculator.calculateTaxSplit(100, 5);
      _expectEq('T2 Taxable', t2.taxableValue, 95.24);
      _expectEq('T2 GST', t2.gstAmount, 4.76);
      _expectEq('T2 CGST', t2.cgst, 2.38);
      _expectEq('T2 SGST', t2.sgst, 2.38);

      // T3: ₹118 at 18% GST
      final t3 = PricingCalculator.calculateTaxSplit(118, 18);
      _expectEq('T3 Taxable', t3.taxableValue, 100.00);
      _expectEq('T3 GST', t3.gstAmount, 18.00);

      // T4: ₹100 at 18% GST
      final t4 = PricingCalculator.calculateTaxSplit(100, 18);
      _expectEq('T4 Taxable', t4.taxableValue, 84.75);
      _expectEq('T4 GST', t4.gstAmount, 15.25);

      // T5: ₹100 at 0% GST
      final t5 = PricingCalculator.calculateTaxSplit(100, 0);
      _expectEq('T5 Taxable', t5.taxableValue, 100.00);
      _expectEq('T5 GST', t5.gstAmount, 0.00);
    });

    test('T8-T10 & T14: multi-tier discounts, pro-rata bill discount & 2-decimal payable', () {
      // T8: Line discount ₹20 on ₹100 SP
      final t8 = PricingCalculator.calculateBillTotals(
        const [
          ItemPricingInput(
            id: '1',
            inventoryId: 'p1',
            name: 'Item A',
            code: 'A',
            qty: 1,
            sellingPrice: 100,
            gstRate: 5,
            lineDiscountMode: DiscountMode.fixedAmount,
            lineDiscountValue: 20,
          ),
        ],
        const BillDiscount(),
      );
      _expectEq('T8 Line Inclusive', t8.lines[0].finalInclusive, 80.00);
      _expectEq('T8 Payable', t8.payable, 80.00);

      // T9: Line discount 10% on top of 10% product discount on ₹100 SP
      final t9 = PricingCalculator.calculateBillTotals(
        const [
          ItemPricingInput(
            id: '1',
            inventoryId: 'p1',
            name: 'Item A',
            code: 'A',
            qty: 1,
            sellingPrice: 100,
            gstRate: 5,
            productDiscountPercent: 10,
            lineDiscountMode: DiscountMode.percentage,
            lineDiscountValue: 10,
          ),
        ],
        const BillDiscount(),
      );
      _expectEq('T9 Product Disc', t9.lines[0].productDiscountAmount, 10.00);
      _expectEq('T9 Line Disc', t9.lines[0].lineDiscountAmount, 9.00);
      _expectEq('T9 Final Line', t9.lines[0].finalInclusive, 81.00);
      _expectEq('T9 Total Discount', t9.totalDiscountGiven, 19.00);

      // T10: Proportional Bill discount ₹300 on Kurta (₹1,000 @ 5%) + Headphones (₹2,000 @ 18%)
      final t10 = PricingCalculator.calculateBillTotals(
        const [
          ItemPricingInput(
            id: '1',
            inventoryId: 'p1',
            name: 'Kurta',
            code: 'K1',
            qty: 1,
            sellingPrice: 1000,
            gstRate: 5,
          ),
          ItemPricingInput(
            id: '2',
            inventoryId: 'p2',
            name: 'Headphones',
            code: 'H1',
            qty: 1,
            sellingPrice: 2000,
            gstRate: 18,
          ),
        ],
        const BillDiscount(mode: DiscountMode.fixedAmount, value: 300),
      );
      _expectEq('T10 Kurta Bill Share', t10.lines[0].billDiscountShare, 100.00);
      _expectEq('T10 Kurta Final', t10.lines[0].finalInclusive, 900.00);
      _expectEq('T10 Kurta Taxable', t10.lines[0].taxableValue, 857.14);
      _expectEq('T10 Kurta GST', t10.lines[0].gstAmount, 42.86);

      _expectEq('T10 Headphone Bill Share', t10.lines[1].billDiscountShare, 200.00);
      _expectEq('T10 Headphone Final', t10.lines[1].finalInclusive, 1800.00);
      _expectEq('T10 Headphone Taxable', t10.lines[1].taxableValue, 1525.42);
      _expectEq('T10 Headphone GST', t10.lines[1].gstAmount, 274.58);

      _expectEq('T10 Gross Subtotal', t10.baseSubtotal, 3000.00);
      _expectEq('T10 Total Taxable', t10.totalTaxable, 2382.56);
      _expectEq('T10 Total GST', t10.totalGst, 317.44);
      _expectEq('T10 Payable', t10.payable, 2700.00);

      // T14: 3-Level discount stack -> ₹72.90 exact 2-decimal payable, 0 roundOff
      final t14 = PricingCalculator.calculateBillTotals(
        const [
          ItemPricingInput(
            id: '1',
            inventoryId: 'p1',
            name: 'Item A',
            code: 'A',
            qty: 1,
            sellingPrice: 100,
            gstRate: 5,
            productDiscountPercent: 10,
            lineDiscountMode: DiscountMode.percentage,
            lineDiscountValue: 10,
          ),
        ],
        const BillDiscount(mode: DiscountMode.percentage, value: 10),
      );
      _expectEq('T14 Product Disc', t14.lines[0].productDiscountAmount, 10.00);
      _expectEq('T14 Line Disc', t14.lines[0].lineDiscountAmount, 9.00);
      _expectEq('T14 Bill Disc Share', t14.lines[0].billDiscountShare, 8.10);
      _expectEq('T14 Final Inclusive', t14.lines[0].finalInclusive, 72.90);
      _expectEq('T14 Total Discount', t14.totalDiscountGiven, 27.10);
      _expectEq('T14 Payable (No Roundoff)', t14.payable, 72.90);
      _expectEq('T14 Roundoff Zero', t14.roundOff, 0.00);
      // Opt-in integer rupee round-off still supported when explicitly enabled
      final t14Rounded = PricingCalculator.calculateBillTotals(
        const [
          ItemPricingInput(
            id: '1',
            inventoryId: 'p1',
            name: 'Item A',
            code: 'A',
            qty: 1,
            sellingPrice: 100,
            gstRate: 5,
            productDiscountPercent: 10,
            lineDiscountMode: DiscountMode.percentage,
            lineDiscountValue: 10,
          ),
        ],
        const BillDiscount(mode: DiscountMode.percentage, value: 10),
        applyIntegerRoundOff: true,
      );
      _expectEq('T14 Opt-in Roundoff Payable', t14Rounded.payable, 73.00);
      _expectEq('T14 Opt-in Roundoff', t14Rounded.roundOff, 0.10);
    });

    test('Unregistered shop zeroes GST, skips taxGroups, and preserves payable', () {
      final res = PricingCalculator.calculateBillTotals(
        const [
          ItemPricingInput(
            id: '1',
            inventoryId: 'p1',
            name: 'Mixer',
            code: 'M1',
            qty: 1,
            sellingPrice: 1180,
            mrp: 1500,
            gstRate: 18,
          ),
        ],
        const BillDiscount(),
        isGstRegistered: false,
      );

      _expectEq('Payable', res.payable, 1180.00);
      _expectEq('Total GST', res.totalGst, 0.00);
      _expectEq('Total Taxable', res.totalTaxable, 1180.00);
      _expectEq('Line GST Rate', res.lines.single.gstRate, 0.00);
      _expectEq('Line GST Amount', res.lines.single.gstAmount, 0.00);
      expect(res.taxGroups, isEmpty);
      _expectEq('MRP Savings', res.totalSavings, 320.00);
    });

    test('Clamps discounts (product 0-99.99%, line/bill <=100%), pro-rata remainder, and zero savings without MRP', () {
      // Product discount 120% clamped to 99.99%; line/bill % clamped to 100%; no MRP => totalSavings == 0
      final clampedProd = PricingCalculator.calculateBillTotals(
        const [
          ItemPricingInput(
            id: '1',
            inventoryId: 'p1',
            name: 'No MRP Item',
            code: 'NM1',
            qty: 1,
            sellingPrice: 100,
            gstRate: 18,
            productDiscountPercent: 150.0,
          ),
        ],
        const BillDiscount(),
      );
      _expectEq('Clamped 99.99% prod disc', clampedProd.productDiscountTotal, 99.99);
      _expectEq('Remaining payable', clampedProd.payable, 0.01);
      _expectEq('No MRP savings must be 0', clampedProd.totalSavings, 0.0);

      // Line % > 100% and Bill % > 100% clamp cleanly to 100%
      final clampedBill = PricingCalculator.calculateBillTotals(
        const [
          ItemPricingInput(
            id: '1',
            inventoryId: 'p1',
            name: 'Line 1',
            code: 'L1',
            qty: 1,
            sellingPrice: 100,
            gstRate: 0,
            lineDiscountMode: DiscountMode.percentage,
            lineDiscountValue: 120,
          ),
          ItemPricingInput(
            id: '2',
            inventoryId: 'p2',
            name: 'Line 2',
            code: 'L2',
            qty: 1,
            sellingPrice: 200,
            gstRate: 0,
          ),
        ],
        const BillDiscount(mode: DiscountMode.percentage, value: 150),
      );
      _expectEq('Line 1 capped at 100', clampedBill.lines[0].lineDiscountAmount, 100.0);
      _expectEq('Bill capped at remaining 200', clampedBill.billDiscountTotal, 200.0);
      _expectEq('Last line clamped billShare', clampedBill.lines[1].billDiscountShare, 200.0);
      _expectEq('Payable 0', clampedBill.payable, 0.0);
    });
  });

  group('PosController GST Config Sync', () {
    test('zeroes GST automatically when gstConfigProvider reports unregistered shop', () async {
      final spyRepo = _SpyBillingRepository();
      final container = ProviderContainer(
        overrides: [
          billingRepositoryProvider.overrideWithValue(spyRepo),
          gstConfigProvider.overrideWith(
            (ref) async => const GstConfigSettings(
              isGstRegistered: false,
              includeGstOnInvoices: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Read gstConfigProvider first and let PosController listener process AsyncData
      await container.read(gstConfigProvider.future);
      final notifier = container.read(posControllerProvider.notifier);
      await Future<void>.delayed(Duration.zero);

      notifier.addItem(
        const CartItemModel(
          id: 'ci-1',
          inventoryId: 'p-1',
          name: 'Taxed Product',
          code: 'TP-1',
          price: 118.0,
          qty: 1.0,
          gstRate: 18.0,
        ),
      );

      final state = container.read(posControllerProvider);
      expect(state.includeGst, isFalse);
      expect(state.billTotals.totalGst, 0.0);
      expect(state.billTotals.totalTaxable, 118.0);
      expect(state.billTotals.taxGroups, isEmpty);

      await notifier.checkoutBill();
      expect(spyRepo.lastIncludeGst, isFalse);
    });
  });
}
