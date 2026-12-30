import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/core/utils/sub_unit_converter.dart';
import 'package:mobile_app/core/widgets/gst_price_split.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/dashboard/data/mappers/dashboard_dto_mapper.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/digital_store/data/models/digital_store_model.dart';
import 'package:mobile_app/features/inventory/data/mappers/inventory_dto_mapper.dart';
import 'package:mobile_app/features/inventory/data/models/stock_movement_model.dart';
import 'package:mobile_app/features/orders/data/models/return_request_model.dart';
import 'package:mobile_app/features/orders/data/providers/order_providers.dart';
import 'package:mobile_app/features/products/data/mappers/product_dto_mapper.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/sales/data/models/return_request_model.dart'
    as sales_ret;
import 'package:mobile_app/features/sales/data/models/sale_record_model.dart';
import 'package:mobile_app/features/sales/data/repositories/sales_repository.dart';

class _RecordingSalesRepo implements ISalesRepository {
  final List<sales_ret.ReturnRequestModel> processed = [];

  @override
  Future<SaleRecordModel> processReturn(
    sales_ret.ReturnRequestModel request,
  ) async {
    processed.add(request);
    return SaleRecordModel(
      id: request.orderId,
      uiId: 'ORD-TEST',
      date: DateTime(2026, 12, 26),
      status: 'Returned',
      origin: 'ONLINE',
      billingType: 'INVOICE',
      items: const [],
      calculationInfos: const BillTotals(
        baseSubtotal: 0,
        subtotal: 0,
        productDiscountTotal: 0,
        lineDiscountTotal: 0,
        billDiscountTotal: 0,
        totalDiscountGiven: 0,
        totalTaxable: 0,
        totalGst: 0,
        gross: 0,
        roundOff: 0,
        payable: 0,
        totalMrp: 0,
        totalSavings: 0,
        totalQty: 0,
      ),
      paymentInfos: const {},
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('GstPriceSplit.computeBuySellSplit', () {
    test('sell is always inclusive and hidden for non-GST shops', () {
      final reg = computeBuySellSplit(
        price: 118,
        gstRate: 18,
        kind: GstPriceKind.sell,
        isGstRegistered: true,
      );
      expect(reg.showSplit, isTrue);
      expect(reg.baseAmount, 100.0);
      expect(reg.gstAmount, 18.0);
      expect(reg.totalAmount, 118.0);
      expect(reg.modeLabel, 'Incl.');

      final nonReg = computeBuySellSplit(
        price: 118,
        gstRate: 18,
        kind: GstPriceKind.sell,
        isGstRegistered: false,
      );
      expect(nonReg.showSplit, isFalse);
    });

    test('buy shows split for non-GST shops (inclusive and exclusive)', () {
      final incl = computeBuySellSplit(
        price: 118,
        gstRate: 18,
        kind: GstPriceKind.buy,
        gstType: 'INCLUSIVE',
        isGstRegistered: false,
      );
      expect(incl.showSplit, isTrue);
      expect(incl.baseAmount, 100.0);
      expect(incl.gstAmount, 18.0);
      expect(incl.modeLabel, 'Incl.');

      final excl = computeBuySellSplit(
        price: 100,
        gstRate: 18,
        kind: GstPriceKind.buy,
        gstType: 'EXCLUSIVE',
        isGstRegistered: false,
      );
      expect(excl.showSplit, isTrue);
      expect(excl.baseAmount, 100.0);
      expect(excl.gstAmount, 18.0);
      expect(excl.totalAmount, 118.0);
      expect(excl.modeLabel, 'Excl.');
    });

    test('zero gst hides split for both buy and sell', () {
      final r = computeBuySellSplit(
        price: 100,
        gstRate: 0,
        kind: GstPriceKind.buy,
        gstType: 'EXCLUSIVE',
        isGstRegistered: true,
      );
      expect(r.showSplit, isFalse);
      expect(r.gstAmount, 0.0);
    });
  });

  group('SubUnitConverter & Decimal Return Math', () {
    test('convertMrpToSubUnit divides by factor rounded to 4dp', () {
      expect(SubUnitConverter.convertMrpToSubUnit(100, 1), 100.0);
      expect(SubUnitConverter.convertMrpToSubUnit(120, 0.5), 240.0);
      expect(SubUnitConverter.convertMrpToSubUnit(100, 0), 100.0);
      expect(SubUnitConverter.convertMrpToSubUnit(null, 0.5), isNull);
    });

    test('getUnitConversionFactor covers DEFAULT_SUB_UNITS and custom', () {
      expect(
        SubUnitConverter.getUnitConversionFactor(baseUnit: 'kg', enteredUnit: 'g'),
        0.001,
      );
      expect(
        SubUnitConverter.getUnitConversionFactor(baseUnit: 'ltr', enteredUnit: 'ml'),
        0.001,
      );
      expect(
        SubUnitConverter.getUnitConversionFactor(baseUnit: 'm', enteredUnit: 'cm'),
        0.01,
      );
      expect(
        SubUnitConverter.getUnitConversionFactor(
          baseUnit: 'dozen',
          enteredUnit: 'pcs',
        ),
        closeTo(1 / 12, 0.0001),
      );
      expect(
        SubUnitConverter.getUnitConversionFactor(
          baseUnit: 'box',
          enteredUnit: 'pack',
          customSubUnits: {'pack': 0.25},
        ),
        0.25,
      );
    });

    test('roundQty4 preserves decimals and floors to 0.0001', () {
      expect(SubUnitConverter.roundQty4(0.25), 0.25);
      expect(SubUnitConverter.roundQty4(0.123456), 0.1235);
      expect(SubUnitConverter.roundQty4(0.0), 0.0001);
    });

    test('proRateReturnGst calculates proportional GST', () {
      expect(
        SubUnitConverter.proRateReturnGst(
          matchingItemTotal: 236,
          matchingItemGst: 36,
          returnItemTotal: 118,
        ),
        18.0,
      );
      expect(
        SubUnitConverter.proRateReturnGst(
          matchingItemTotal: 0,
          matchingItemGst: 0,
          returnItemTotal: 50,
          fallbackGst: 7.5,
        ),
        7.5,
      );
    });
  });

  group('ProductOnlineOverride.effectivePrice', () {
    test('PERCENT and AMOUNT online discounts compute accurately', () {
      const pct = ProductOnlineOverride(
        onlineSellingPrice: 200,
        onlineDiscountType: 'PERCENT',
        onlineDiscountValue: 10,
      );
      expect(pct.effectivePrice(250), 180.0);

      const amt = ProductOnlineOverride(
        onlineSellingPrice: 200,
        onlineDiscountType: 'AMOUNT',
        onlineDiscountValue: 35,
      );
      expect(amt.effectivePrice(250), 165.0);

      const clamped = ProductOnlineOverride(
        onlineDiscountType: 'AMOUNT',
        onlineDiscountValue: 500,
      );
      expect(clamped.effectivePrice(100), 0.0);
    });
  });

  group('StockMovement & InventoryDtoMapper parity', () {
    test('stockCreated label is Stock Added', () {
      expect(MovementType.stockCreated.label, 'Stock Added');
    });

    test('maps SALES_EXCHANGE_IN/OUT and appends reference to notes', () {
      final inRec = InventoryDtoMapper.stockMovementsFromBackendJson({
        'id': 'm1',
        'ui_id': 'MOV-101',
        'product_id': 'p1',
        'source_type': 'SALES_EXCHANGE_IN',
        'change_qty': 2,
        'before_qty': 5,
        'after_qty': 7,
        'reason': 'Customer exchange',
      }).single;
      expect(inRec.type, MovementType.saleReturn);
      expect(inRec.notes, 'Customer exchange (MOV-101)');

      final outRec = InventoryDtoMapper.stockMovementsFromBackendJson({
        'id': 'm2',
        'ui_id': 'MOV-102',
        'product_id': 'p1',
        'source_type': 'SALES_EXCHANGE_OUT',
        'change_qty': -1,
        'before_qty': 7,
        'after_qty': 6,
        'reason': 'Replacement issued (MOV-102)',
      }).single;
      expect(outRec.type, MovementType.sales);
      expect(outRec.notes, 'Replacement issued (MOV-102)');
    });
  });

  group('ProductVariantModel.visibleOnline & DashboardDtoMapper', () {
    test('ProductVariantModel round-trips visibleOnline and ProductDtoMapper parses it', () {
      final v = ProductVariantModel(
        id: 'v1',
        sku: 'SKU-1',
        attributes: const {'Size': 'M'},
        sellingPrice: 100,
        costPrice: 60,
        visibleOnline: true,
      );
      final roundTripped = ProductVariantModel.fromJson(v.toJson());
      expect(roundTripped.visibleOnline, isTrue);

      final product = ProductDtoMapper.fromBackendJson({
        'id': 'p1',
        'name': 'Tee',
        'is_online': false,
        'product_type': 'VARIANT',
        'variants': [
          {
            'id': 'v1',
            'name': 'Size: M',
            'is_online': true,
            'sell_price': 100,
          },
          {
            'id': 'v2',
            'name': 'Size: L',
            'sell_price': 110,
          },
        ],
      });
      expect(product.variants[0].visibleOnline, isTrue);
      expect(product.variants[1].visibleOnline, isFalse);
    });

    test('DashboardDtoMapper handles quantity.ordered, return_histories, and unit', () {
      final data = DashboardDtoMapper.fromUnifiedPayload(
        {
          'summary': {'total_revenue': 500},
          'top_selling_products': [
            {
              'product_id': 'p1',
              'product_name': 'Rice',
              'qty_sold': 10,
              'unit': 'kg',
              'revenue': 500,
            },
          ],
        },
        period: DashboardPeriod.all,
        purchases: [
          {
            'id': 'pur-1',
            'status': 'RECEIVED',
            'items': [
              {
                'product_id': 'p1',
                'quantity': {'ordered': 5},
                'buy_price': 40,
              },
            ],
            'return_histories': [
              {'return_value': 40, 'items': []},
            ],
          },
        ],
      );
      expect(data.topProducts.first.unit, 'kg');
    });
  });

  group('CartItemModel sub-unit MRP & BillTotals parity', () {
    test('effectiveMrp scales base MRP by unitFactor with no double conversion', () {
      const baseItem = CartItemModel(
        id: 'line-1',
        inventoryId: 'prod-1',
        name: 'Rice',
        code: 'RICE-1',
        price: 80,
        mrp: 100,
        qty: 2,
        gstRate: 5,
        unit: 'kg',
        baseUnit: 'kg',
        unitFactor: 1.0,
      );
      expect(baseItem.effectiveMrp, 100.0);

      final subUnitItem = baseItem.copyWith(
        unit: 'g',
        unitFactor: 0.001,
        price: 0.08, // 80 * 0.001
        qty: 500,
      );
      expect(subUnitItem.effectiveMrp, 0.1);

      final totals = PricingCalculator.calculateBillTotals(
        [subUnitItem.toPricingInput()],
        const BillDiscount(),
        isGstRegistered: true,
      );
      expect(totals.totalMrp, 50.0); // 500 * 0.1
      expect(totals.payable, 40.0); // 500 * 0.08
      expect(totals.totalSavings, 10.0); // 50 - 40
    });
  });

  group('OrderActionsController.acceptReturnRequest', () {
    CustomerReturnRequest makeReq({
      String requestType = 'RETURN',
      ReturnRequestStatus status = ReturnRequestStatus.pending,
      double qty = 0.5,
      bool emptyItems = false,
    }) {
      final now = DateTime(2026, 12, 26);
      return CustomerReturnRequest(
        id: 'req-1',
        orderId: 'ord-1',
        orderUiId: 'ORD-1',
        customerName: 'Alice',
        customerPhone: '9999999999',
        requestType: requestType,
        status: status,
        description: 'Damaged',
        items: emptyItems
            ? const []
            : [
                CustomerReturnRequestItem(
                  orderItemId: 'oi-1',
                  productId: 'p-1',
                  productName: 'Rice',
                  quantity: qty,
                  price: 80,
                  totalAmount: 40,
                  unit: 'kg',
                ),
              ],
        createdAt: now,
        updatedAt: now,
      );
    }

    test('RETURN executes processReturn with 4dp decimal qty', () async {
      final fakeSales = _RecordingSalesRepo();
      final container = ProviderContainer(
        overrides: [salesRepositoryProvider.overrideWithValue(fakeSales)],
      );
      addTearDown(container.dispose);

      final executed = await container
          .read(orderActionsControllerProvider.notifier)
          .acceptReturnRequest(
            request: makeReq(qty: 0.25678),
            adminNotes: 'Verified damage',
          );
      expect(executed, isTrue);
      expect(fakeSales.processed, hasLength(1));
      expect(fakeSales.processed.single.orderId, 'ord-1');
      expect(fakeSales.processed.single.items.single.returnQty, 0.2568);
      expect(fakeSales.processed.single.notes, 'Verified damage');
    });

    test('EXCHANGE returns false without calling processReturn', () async {
      final fakeSales = _RecordingSalesRepo();
      final container = ProviderContainer(
        overrides: [salesRepositoryProvider.overrideWithValue(fakeSales)],
      );
      addTearDown(container.dispose);

      final executed = await container
          .read(orderActionsControllerProvider.notifier)
          .acceptReturnRequest(request: makeReq(requestType: 'EXCHANGE'));
      expect(executed, isFalse);
      expect(fakeSales.processed, isEmpty);
    });

    test('rejects non-pending and empty-item return requests', () async {
      final fakeSales = _RecordingSalesRepo();
      final container = ProviderContainer(
        overrides: [salesRepositoryProvider.overrideWithValue(fakeSales)],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(orderActionsControllerProvider.notifier).acceptReturnRequest(
              request: makeReq(status: ReturnRequestStatus.accepted),
            ),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        container.read(orderActionsControllerProvider.notifier).acceptReturnRequest(
              request: makeReq(emptyItems: true),
            ),
        throwsA(isA<ArgumentError>()),
      );
      expect(fakeSales.processed, isEmpty);
    });
  });
}
