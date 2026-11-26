import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/products/utils/pricing_calculator.dart';

void main() {
  group('PricingCalculator - Exact Port of React pricing.ts', () {
    test('Rule 1: calculateTaxSplit correctly extracts GST from inclusive price', () {
      // Test ₹118.00 at 18% GST -> Base: 100.00, GST: 18.00, CGST: 9.00, SGST: 9.00
      final split18 = PricingCalculator.calculateTaxSplit(118.0, 18.0);
      expect(split18.inclusivePrice, 118.0);
      expect(split18.taxableValue, 100.0);
      expect(split18.gstAmount, 18.0);
      expect(split18.cgst, 9.0);
      expect(split18.sgst, 9.0);
      expect(split18.cgst + split18.sgst, split18.gstAmount);

      // Test 0% GST (Exempt)
      final split0 = PricingCalculator.calculateTaxSplit(250.0, 0.0);
      expect(split0.taxableValue, 250.0);
      expect(split0.gstAmount, 0.0);
      expect(split0.cgst, 0.0);
      expect(split0.sgst, 0.0);

      // Test 5% GST on ₹105.00
      final split5 = PricingCalculator.calculateTaxSplit(105.0, 5.0);
      expect(split5.taxableValue, 100.0);
      expect(split5.gstAmount, 5.0);
      expect(split5.cgst, 2.5);
      expect(split5.sgst, 2.5);
    });

    test('Rule 2: validateSellingPriceVsMrp rejects selling price > MRP', () {
      // Selling price 1500 > MRP 1200 -> Error
      final err = PricingCalculator.validateSellingPriceVsMrp(1200.0, 1500.0);
      expect(err, isNotNull);
      expect(err, contains('cannot exceed MRP'));

      // Selling price 1000 <= MRP 1200 -> Valid (null)
      final valid = PricingCalculator.validateSellingPriceVsMrp(1200.0, 1000.0);
      expect(valid, isNull);

      // Null or zero MRP -> Valid
      expect(PricingCalculator.validateSellingPriceVsMrp(null, 500.0), isNull);
      expect(PricingCalculator.validateSellingPriceVsMrp(0.0, 500.0), isNull);
    });

    test('Rule 3: calculateProfitAndMargin computes profit & margin on base pre-tax values', () {
      // Selling Price: ₹118 (18% GST inclusive -> Base ₹100)
      // Buying Price: ₹80 (exclusive)
      // Profit = 100 - 80 = 20
      // Margin = (20 / 100) * 100 = 20.0%
      final res = PricingCalculator.calculateProfitAndMargin(
        sellingPrice: 118.0,
        buyingPrice: 80.0,
        gstRate: 18.0,
        sellingGstInclusive: true,
        buyingGstInclusive: false,
      );

      expect(res.baseSellingPrice, 100.0);
      expect(res.baseBuyingPrice, 80.0);
      expect(res.profit, 20.0);
      expect(res.marginPercent, 20.0);
    });

    test('calculateProductEffectivePrice respects discounts and MRP savings', () {
      // Selling price: ₹1000, 10% discount, 18% GST, MRP: ₹1200
      final pricing = PricingCalculator.calculateProductEffectivePrice(
        sellingPrice: 1000.0,
        mrp: 1200.0,
        gstRate: 18.0,
        discountPercent: 10.0,
        costPrice: 600.0,
      );

      expect(pricing.discountAmount, 100.0);
      expect(pricing.finalPrice, 900.0);
      expect(pricing.customerSaving, 300.0); // 1200 - 900
      expect(pricing.offMrpPercent, 25.0); // (300 / 1200) * 100 = 25.0%
      expect(pricing.isOfferExpired, false);
    });

    test('calculateProductEffectivePrice resets expired offers', () {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final pricing = PricingCalculator.calculateProductEffectivePrice(
        sellingPrice: 500.0,
        gstRate: 5.0,
        discountPercent: 20.0,
        offerValidUntil: yesterday,
      );

      expect(pricing.isOfferExpired, true);
      expect(pricing.discountPercent, 0.0);
      expect(pricing.discountAmount, 0.0);
      expect(pricing.finalPrice, 500.0);
    });
  });
}
