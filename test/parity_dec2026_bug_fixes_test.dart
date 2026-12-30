import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/customers/data/mappers/customer_dto_mapper.dart';
import 'package:mobile_app/features/customers/data/models/customer_ledger_model.dart';
import 'package:mobile_app/features/customers/data/utils/customer_outstanding_calculator.dart';
import 'package:mobile_app/features/dashboard/data/mappers/dashboard_dto_mapper.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/orders/data/mappers/online_order_dto_mapper.dart';
import 'package:mobile_app/features/products/data/mappers/product_dto_mapper.dart';
import 'package:mobile_app/features/products/presentation/widgets/product_card.dart';
import 'package:mobile_app/features/purchases/data/mappers/purchase_dto_mapper.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/sales/data/mappers/order_dto_mapper.dart';
import 'package:mobile_app/features/sales/data/models/sale_record_model.dart';
import 'package:mobile_app/features/settings/data/mappers/settings_dto_mapper.dart';

void main() {
  group('GST propagation fixes', () {
    test('ProductDtoMapper falls back to variant and inventory gst_percent', () {
      final variantProduct = ProductDtoMapper.fromBackendJson({
        'id': 'prod-v1',
        'name': 'Shirt',
        'product_type': 'VARIANT',
        'gst_percent': null,
        'variants': [
          {
            'id': 'var-1',
            'name': 'Red / M',
            'gst_percent': 12.0,
            'sell_price': 500,
          },
        ],
      });
      expect(variantProduct.gstRate, 12.0);

      final invProduct = ProductDtoMapper.fromBackendJson({
        'id': 'prod-i1',
        'name': 'Soap',
        'gst_percent': null,
        '_inventory_items': [
          {'gst_percent': 5.0, 'offline_sell_price': 40},
        ],
      });
      expect(invProduct.gstRate, 5.0);
    });

    test('ProductDtoMapper includes barcode, variant_sku, and variant_barcode on payloads', () {
      final product = ProductDtoMapper.fromBackendJson({
        'id': 'prod-b1',
        'name': 'Cable',
        'barcode': '8901234567890',
        'gst_percent': 18.0,
        'product_type': 'VARIANT',
        'sell_price': 200,
        'variants': [
          {
            'id': 'var-b1',
            'name': '1m',
            'variant_sku': 'CAB-1M',
            'variant_barcode': '8901234567891',
            'sell_price': 200,
            'gst_percent': 18.0,
          },
        ],
      });
      final create = ProductDtoMapper.toCreatePayload(
        product,
        shopId: 'shop-1',
        categoryId: 'cat-1',
        unitId: 'unit-1',
      );
      expect(create['barcode'], '8901234567890');
      final variants = create['variants'] as List;
      expect(variants.first['variant_sku'], 'CAB-1M');
      expect(variants.first['variant_barcode'], '8901234567891');
    });

    test('OrderDtoMapper reads gst_percent instead of falling back to 18%', () {
      final sale = OrderDtoMapper.fromBackendJson({
        'id': 'ord-1',
        'ui_id': 'ORD-1',
        'status': 'COMPLETED',
        'items': [
          {
            'id': 'oi-1',
            'product_id': 'p-1',
            'name': 'Milk',
            'qty': 2,
            'unit_price': 50,
            'gst_percent': 5,
            'final_inclusive': 100,
          },
          {
            'id': 'oi-2',
            'product_id': 'p-2',
            'name': 'Salt',
            'qty': 1,
            'unit_price': 20,
            'final_inclusive': 20,
          },
        ],
      });
      expect(sale.items[0].gstRate, 5.0);
      expect(sale.items[1].gstRate, 0.0);
    });

    test('OnlineOrderDtoMapper reads gst_percent', () {
      final order = OnlineOrderDtoMapper.orderFromBackendJson({
        'id': 'oo-1',
        'ui_id': 'ON-1',
        'status': 'PENDING',
        'items': [
          {
            'id': 'oi-1',
            'product_id': 'p-1',
            'name': 'Tea',
            'qty': 1,
            'inclusive_price': 105,
            'gst_percent': 5,
          },
        ],
      });
      expect(order.items.first.gstRate, 5.0);
    });

    test('CartItemModel and SaleItemModel default gstRate to 0.0', () {
      final cartItem = CartItemModel(
        id: 'c-1',
        inventoryId: 'inv-1',
        name: 'Item',
        code: 'SKU-1',
        price: 100,
      );
      expect(cartItem.gstRate, 0.0);

      final saleItem = SaleItemModel(
        id: 's-1',
        productId: 'p-1',
        name: 'Item',
        barcode: 'SKU-1',
        quantity: 1,
        unitPrice: 100,
        finalInclusive: 100,
        taxableValue: 100,
      );
      expect(saleItem.gstRate, 0.0);
    });
  });

  group('Purchase mapping & calculation parity fixes', () {
    const supplierUuid = '11111111-2222-3333-4444-555555555555';
    const variantUuid = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

    test('INCLUSIVE buy_price is not double-multiplied and singular other_charge parses', () {
      final po = PurchaseDtoMapper.fromBackendJson(
        {
          'id': 'pur-1',
          'ui_id': 'PUR-1',
          'supplier_id': supplierUuid,
          'supplier_name': supplierUuid, // UUID must be ignored
          'invoice_no': 'INV-100',
          'gst_type': 'INCLUSIVE',
          'is_gst_registered': true,
          'transport_charge': 50.0,
          'other_charge': 25.0,
          'items': [
            {
              'id': 'pi-1',
              'product_id': 'prod-1',
              'variant_id': variantUuid,
              'qty': 2,
              'buy_price': 118.0,
              'gst_percent': 18.0,
              'offline_sell_price': 150.0,
            },
          ],
        },
        supplierName: 'Metro Traders',
        productLookup: const {'prod-1': (name: 'Widget', sku: 'WDG-1')},
        variantLookup: const {
          variantUuid: (
            name: 'Blue / L',
            sku: 'WDG-1-BL',
            mrp: 199.0,
            sellPrice: 150.0,
            gstPercent: 18.0,
          ),
        },
      );

      expect(po.supplierName, 'Metro Traders');
      expect(po.transportCharge, 50.0);
      expect(po.otherCharge, 25.0);
      expect(po.totalAdditionalCharges, 75.0);
      expect(po.subtotal, 200.0);
      expect(po.totalGst, 36.0);
      expect(po.grandTotal, 236.0); // Not double-multiplied & excludes extra charges
      expect(po.items.first.variantName, 'Blue / L');
      expect(po.items.first.mrp, 199.0);
      expect(po.items.first.sellingPrice, 150.0);
    });

    test('Missing supplier name never leaks raw UUID', () {
      final po = PurchaseDtoMapper.fromBackendJson({
        'id': 'pur-2',
        'supplier_id': supplierUuid,
        'supplier_name': supplierUuid,
        'items': [],
      });
      expect(po.supplierName, 'Unknown Supplier');
    });

    test('PurchaseItemModel defaults gstRate to 0.0 and hydrates from productMetaLookup', () {
      const defaultItem = PurchaseItemModel(
        id: 'x',
        productId: 'p',
        name: 'Item',
      );
      expect(defaultItem.gstRate, 0.0);

      final mapped = PurchaseDtoMapper.purchaseItemFromBackendJson(
        {'id': 'i-1', 'product_id': 'p-1', 'qty': 1, 'buy_price': 100},
        productMetaLookup: const {
          'p-1': (mrp: 150.0, sellPrice: 130.0, gstPercent: 12.0),
        },
      );
      expect(mapped.mrp, 150.0);
      expect(mapped.sellingPrice, 130.0);
      expect(mapped.gstRate, 12.0);
    });
  });

  group('Dashboard GST and ITC visibility fixes', () {
    test('ITC surplus is hidden before sales and reads top-level purchase total_gst_amount', () {
      final dataNoSales = DashboardDtoMapper.fromUnifiedPayload(
        {
          'summary': {
            'total_orders': 0,
            'total_revenue': 0,
            'total_profit': 0,
            'total_landed_cost': 0,
            'total_purchases': 1,
            'total_purchase_stocks': 10,
            'total_purchase_amount': 1000,
            'total_procurement_itc': 180,
            'itc_input_gst': 180,
            'sold_items_itc': 0,
            'output_gst': 0,
            'net_gst_payable': 0,
          },
        },
        period: DashboardPeriod.month,
        isGstRegistered: true,
        purchases: [
          {
            'id': 'p-1',
            'status': 'COMPLETED',
            'purchase_date': DateTime.now().toIso8601String(),
            'total_gst_amount': 180.0,
            'grand_total': 1180.0,
            'items': [
              {'product_id': 'prod-1', 'qty': 10, 'buy_price': 100},
            ],
          },
        ],
      );

      expect(dataNoSales.kpis.inputTaxCredit, 0.0);
      expect(dataNoSales.kpis.itcSurplus, 0.0);
      expect(dataNoSales.kpis.netGstPayable, 0.0);
      expect(dataNoSales.kpis.totalPurchaseStocks, 10);
    });
  });

  group('Customer payment ledger parity fixes', () {
    test('UUID entity_id is not masqueraded as invoiceNo and running balance links uiId and UUID', () {
      const orderUuid = '22222222-3333-4444-5555-666666666666';
      final entry = CustomerDtoMapper.ledgerEntryFromBackendJson({
        'id': 'led-1',
        'customer_id': 'cust-1',
        'entity_id': orderUuid,
        'amount': 200,
        'payment_method': 'CASH',
        'created_at': '2026-12-10T10:00:00Z',
      });
      expect(entry.invoiceNo, isNull);
      expect(entry.entityId, orderUuid);

      final sale = SaleRecordModel(
        id: orderUuid,
        uiId: 'ORD-42',
        date: DateTime(2026, 12, 9),
        status: 'COMPLETED',
        origin: 'OFFLINE',
        items: const [],
        paymentInfos: const {'CREDIT': 500.0},
        calculationInfos: const BillTotals(
          baseSubtotal: 500,
          subtotal: 500,
          productDiscountTotal: 0,
          lineDiscountTotal: 0,
          billDiscountTotal: 0,
          totalDiscountGiven: 0,
          totalTaxable: 500,
          totalGst: 0,
          gross: 500,
          roundOff: 0,
          payable: 500,
          totalMrp: 500,
          totalSavings: 0,
          totalQty: 1,
        ),
        additionalInfos: const {},
      );

      final rows = CustomerOutstandingCalculator.computeLedgerRows(
        customerOrders: [sale],
        clearingHistory: [
          CustomerLedgerEntry(
            id: 'led-init',
            customerId: 'cust-1',
            type: 'SALE',
            invoiceNo: 'ORD-42',
            entityId: orderUuid,
            clearedAmount: 0,
            totalAmount: 500,
            paymentMethod: 'CREDIT',
            isInitial: true,
            createdAt: DateTime(2026, 12, 9, 10),
          ),
          CustomerLedgerEntry(
            id: 'led-pay',
            customerId: 'cust-1',
            type: 'PAYMENT',
            invoiceNo: null,
            entityId: orderUuid,
            clearedAmount: 200,
            paymentMethod: 'CASH',
            createdAt: DateTime(2026, 12, 10, 10),
          ),
        ],
      );

      expect(rows['led-init']?.invoiceOutstanding, 500.0);
      expect(rows['led-pay']?.invoiceOutstanding, 300.0);
    });
  });

  group('Activity log UUID resolution fixes', () {
    test('Resolves actor, entity, and summary UUIDs using idLookup', () {
      const userUuid = '11111111-aaaa-bbbb-cccc-000000000001';
      const prodUuid = '22222222-aaaa-bbbb-cccc-000000000002';
      final log = SettingsDtoMapper.auditLogFromApi(
        {
          'id': 'log-1',
          'service_name': 'product',
          'action': 'UPDATED',
          'actor_id': userUuid,
          'actor_name': userUuid,
          'entity_type': 'PRODUCT',
          'entity_id': prodUuid,
          'entity_ui_id': prodUuid,
          'summary': 'Updated $prodUuid by $userUuid',
          'created_at': '2026-12-20T12:00:00Z',
        },
        idLookup: const {
          userUuid: 'Dhanush',
          prodUuid: 'Tata Salt 1kg',
        },
      );

      expect(log.actorName, 'Dhanush');
      expect(log.entityName, 'Tata Salt 1kg');
      expect(log.recordUiId, 'Tata Salt 1kg');
      expect(log.summary, 'Updated Tata Salt 1kg by Dhanush');
    });
  });

  group('Post-live-regression fixes (S3, S4, ProductCard)', () {
    test('S3: OrderDtoMapper aggregates header totalTaxable, totalGst, and CGST/SGST when omitted', () {
      final sale = OrderDtoMapper.fromBackendJson({
        'id': 'ord-live-s3',
        'ui_id': 'ORD-1',
        'status': 'CONFIRMED',
        'is_gst_registered': true,
        'grand_total': 200.0,
        'subtotal_amount': 200.0,
        'items': [
          {
            'id': 'oi-1',
            'product_id': 'p-1',
            'name': 'Coffee',
            'qty': 1.0,
            'unit_price': 200.0,
            'line_total': 200.0,
            'gst_percent': 18.0,
          },
        ],
      });

      expect(sale.items.first.gstRate, 18.0);
      expect(sale.calculationInfos.totalTaxable, 169.49);
      expect(sale.calculationInfos.totalGst, 30.51);
      expect(sale.calculationInfos.payable, 200.0);
      expect(sale.calculationInfos.taxGroups, hasLength(1));
      expect(sale.calculationInfos.taxGroups.first.cgst, 15.26);
      expect(sale.calculationInfos.taxGroups.first.sgst, 15.25);

      // Non-GST shop stays exempt (taxable == payable, gst == 0)
      final nonGst = OrderDtoMapper.fromBackendJson({
        'id': 'ord-live-nongst',
        'ui_id': 'ORD-NG',
        'status': 'CONFIRMED',
        'is_gst_registered': false,
        'grand_total': 200.0,
        'items': [
          {
            'id': 'oi-1',
            'product_id': 'p-1',
            'qty': 1.0,
            'unit_price': 200.0,
            'line_total': 200.0,
            'gst_percent': 18.0,
          },
        ],
      });
      expect(nonGst.calculationInfos.totalTaxable, 200.0);
      expect(nonGst.calculationInfos.totalGst, 0.0);
    });

    test('S4: Running balance does not double-subtract cleared payment when payment_splits is empty', () {
      const orderUuid = '2fb3cc9e-5feb-42e4-b5fb-355e6d23eda7';
      final sale = OrderDtoMapper.fromBackendJson({
        'id': orderUuid,
        'ui_id': 'ORD-2',
        'status': 'CONFIRMED',
        'payment_status': 'PARTIAL',
        'payment_method': 'CREDIT',
        'payment_splits': [],
        'paid_amount': 100.0,
        'remaining_amount': 100.0,
        'grand_total': 200.0,
        'subtotal_amount': 200.0,
        'items': const [],
      });

      final initEntry = CustomerDtoMapper.ledgerEntryFromBackendJson({
        'id': '113c0d25-d57e-465a-a841-2dae5691c8de',
        'order_id': orderUuid,
        'paid_amount': 0.0,
        'remaining_amount': 200.0,
        'payment_method': 'CREDIT',
        'entry_type': 'ORDER_PAYMENT',
        'note': 'POS Bill',
        'created_at': '2026-12-28T16:24:40.023877Z',
      });
      final clearEntry = CustomerDtoMapper.ledgerEntryFromBackendJson({
        'id': '5fa9b8e1-b02b-4750-b74e-62d2deeb8329',
        'order_id': orderUuid,
        'paid_amount': 100.0,
        'remaining_amount': 100.0,
        'payment_method': 'CASH',
        'entry_type': 'OUTSTANDING_CLEAR',
        'note': 'Collected ₹100.00 via CASH for order ORD-2',
        'created_at': '2026-12-28T16:24:40.910063Z',
      });

      final rows = CustomerOutstandingCalculator.computeLedgerRows(
        customerOrders: [sale],
        clearingHistory: [clearEntry, initEntry],
      );

      expect(rows[initEntry.id]?.invoiceOutstanding, 200.0);
      expect(rows[clearEntry.id]?.invoiceOutstanding, 100.0);
    });

    testWidgets('ProductCard aligns overflow menu icon cleanly with SKU row', (tester) async {
      final product = ProductDtoMapper.fromBackendJson({
        'id': 'prod-ui-1',
        'name': 'Coffee',
        'brand': 'InventQ',
        'sku': 'COF-1',
        'sell_price': 200,
        'buy_price': 100,
        'gst_percent': 18,
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProductCard(
              product: product,
              onTap: () {},
              onEdit: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final menuRect = tester.getRect(find.byIcon(Icons.more_vert));
      final skuRect = tester.getRect(find.textContaining('SKU:'));
      expect((menuRect.center.dy - skuRect.center.dy).abs(), lessThanOrEqualTo(6.0));
    });
  });
}

