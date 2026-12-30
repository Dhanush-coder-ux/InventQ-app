import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/constants/api_endpoints.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/dashboard/data/mappers/dashboard_dto_mapper.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/orders/data/models/return_request_model.dart';
import 'package:mobile_app/features/products/data/mappers/product_dto_mapper.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/purchases/data/mappers/purchase_dto_mapper.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';

void main() {
  group('React 8811386 Parity — API Endpoints & Shop GST', () {
    test('orderReturnRequestReject endpoint matches React contract', () {
      expect(
        ApiEndpoints.orderReturnRequestReject('ord-123'),
        '/orders/ord-123/return-request/reject',
      );
    });

    test('ShopModel extracts GST from business_settings and digital_store', () {
      final fromBiz = ShopModel.fromJson({
        'id': 'shop-1',
        'name': 'Biz GST Shop',
        'business_settings': {
          'gst': {
            'is_registered': true,
            'gst_number': '29ABCDE1234F1Z5',
          },
        },
      });
      expect(fromBiz.gstin, '29ABCDE1234F1Z5');

      final fromDs = ShopModel.fromJson({
        'id': 'shop-2',
        'name': 'DS GST Shop',
        'digital_store': {
          'is_gst_registered': true,
          'gst_number': '33XYZAB5678G2Z1',
        },
      });
      expect(fromDs.gstin, '33XYZAB5678G2Z1');
    });
  });

  group('React 8811386 Parity — Return Request GST fields', () {
    test('CustomerReturnRequestItem preserves GST breakdown fields', () {
      final item = CustomerReturnRequestItem.fromJson({
        'order_item_id': 'oi-1',
        'product_id': 'p-1',
        'product_name': 'Olive Oil',
        'quantity': 2,
        'price': 118.0,
        'total_amount': 236.0,
        'gst_percent': 18.0,
        'gst_amount': 36.0,
        'taxable_amount': 200.0,
        'unit': 'btl',
      });
      expect(item.gstPercent, 18.0);
      expect(item.gstAmount, 36.0);
      expect(item.taxableAmount, 200.0);
      expect(item.effectiveTaxableAmount, 200.0);
      final json = item.toJson();
      expect(json['gst_percent'], 18.0);
      expect(json['gst_amount'], 36.0);
      expect(json['taxable_amount'], 200.0);
    });
  });

  group('React 8811386 Parity — Product & Variant Online Visibility', () {
    test('parent visibleOnline is true when any variant is online', () {
      final product = ProductDtoMapper.fromBackendJson({
        'id': 'prod-1',
        'name': 'Cotton Shirt',
        'product_type': 'VARIANT',
        'is_online': false,
        'variants': [
          {
            'id': 'v-1',
            'name': 'Size: M',
            'sell_price': 599,
            'is_active': true,
            'is_online': false,
          },
          {
            'id': 'v-2',
            'name': 'Size: L',
            'sell_price': 649,
            'is_active': true,
            'is_online': true,
            'online_batches': ['B1', 'B2'],
          },
        ],
      });
      expect(product.visibleOnline, isTrue);
      expect(product.variants[1].onlineBatches, ['B1', 'B2']);
    });

    test('ProductDtoMapper.toUpdatePayload sends variant is_active when stock > 0 or untracked', () {
      final now = DateTime(2026, 12, 30);
      final trackedProduct = ProductModel(
        id: 'p-1',
        name: 'Tracked Shirt',
        brand: 'ACME',
        categoryId: 'apparel',
        categoryName: 'Apparel',
        unitId: 'pcs',
        unitName: 'pcs',
        barcode: '',
        sku: 'SHIRT',
        sellingPrice: 500,
        costPrice: 300,
        trackStock: true,
        hasVariants: true,
        variants: const [
          ProductVariantModel(
            id: 'v-stocked',
            sku: 'SHIRT-M',
            attributes: {'Size': 'M'},
            sellingPrice: 500,
            costPrice: 300,
            stock: 5,
            isActive: true,
          ),
          ProductVariantModel(
            id: 'v-zero',
            sku: 'SHIRT-S',
            attributes: {'Size': 'S'},
            sellingPrice: 500,
            costPrice: 300,
            stock: 0,
            isActive: false,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      final payload = ProductDtoMapper.toUpdatePayload(
        trackedProduct,
        shopId: 'shop-1',
        categoryId: 'apparel',
        unitId: 'pcs',
      );
      final vars = payload['variants'] as List<dynamic>;
      expect((vars[0] as Map)['is_active'], isTrue);
      expect((vars[1] as Map).containsKey('is_active'), isFalse);
    });
  });

  group('React 8811386 Parity — Purchase Net/Original Totals & Payment Method', () {
    test('originalGrandTotal adds returns back because backend grand_total is already net', () {
      final po = PurchaseDtoMapper.fromBackendJson({
        'id': 'po-1',
        'ui_id': 'PUR-001',
        'supplier_id': 'sup-1',
        'supplier_name': 'ACME Foods',
        'status': 'COMPLETED',
        'gst_type': 'EXCLUSIVE',
        'grand_total': 800.0,
        'paid_amount': 500.0,
        'payment_method': 'NONE',
        'payment_histories': [
          {'amount': 500.0, 'payment_method': 'UPI'},
        ],
        'returns': [
          {
            'id': 'ret-1',
            'ui_id': 'RET-1',
            'purchase_id': 'po-1',
            'supplier_id': 'sup-1',
            'total_refund_amount': 200.0,
          },
        ],
      });
      expect(po.grandTotal, 800.0);
      expect(po.effectiveNetTotal, 800.0);
      expect(po.originalGrandTotal, 1000.0);
      expect(po.effectiveOutstanding, 300.0);
      expect(po.paymentMethod, PurchasePaymentMethod.upi);
    });

    test('purchaseReturnFromBackendJson computes inclusive/exclusive GST fallback matching React', () {
      final incRet = PurchaseDtoMapper.purchaseReturnFromBackendJson(
        {
          'id': 'r1',
          'purchase_id': 'po-1',
          'supplier_id': 'sup-1',
          'items': [
            {'entered_qty': 2, 'buy_price': 118.0, 'gst_percent': 18.0, 'refund_amount': 236.0},
          ],
        },
        gstMode: GstPricingMode.inclusive,
      );
      expect(incRet.gstAmount, 36.0);
      expect(incRet.baseAmount, 200.0);

      final excRet = PurchaseDtoMapper.purchaseReturnFromBackendJson(
        {
          'id': 'r2',
          'purchase_id': 'po-2',
          'supplier_id': 'sup-1',
          'items': [
            {'entered_qty': 2, 'buy_price': 100.0, 'gst_percent': 18.0, 'refund_amount': 236.0},
          ],
        },
        gstMode: GstPricingMode.exclusive,
      );
      expect(excRet.gstAmount, 36.0);
      expect(excRet.baseAmount, 200.0);
    });
  });

  group('React 8811386 Parity — Dashboard Analytics Mapping', () {
    test('extracts exchanges from returns_exchanges and prefers backend summary metrics', () {
      final data = DashboardDtoMapper.fromUnifiedPayload(
        {
          'summary': {
            'total_orders': 10,
            'total_revenue': 5000,
            'total_profit': 1200,
            'total_landed_cost': 3800,
            'total_sales_returns_amount': 450,
            'returned_profit': 90,
            'fully_returned_orders': 1,
            'partially_returned_orders': 2,
            'payment_breakdown': [
              {'name': 'UPI', 'amount': 3500, 'count': 7},
              {'name': 'CASH', 'amount': 1500, 'count': 3},
            ],
          },
        },
        period: DashboardPeriod.month,
        orders: [
          {
            'id': 'ord-ex-1',
            'status': 'EXCHANGED',
            'total_amount': 500,
            'returns_exchanges': [
              {'record_type': 'EXCHANGE', 'returned_total': 200, 'exchange_total': 250},
            ],
          },
        ],
      );
      expect(data.kpis.totalReturnsRefunds, 450);
      expect(data.kpis.salesReturnedProfit, 90);
      expect(data.kpis.fullyReturnedOrdersCount, 1);
      expect(data.kpis.partiallyReturnedOrdersCount, 2);
      expect(data.kpis.exchangedOrdersCount, 1);
      expect(data.paymentBreakdown.first.method, 'UPI');
      expect(data.paymentBreakdown.first.amount, 3500);
    });

    test('EXCHANGED order with refund >= total is not classified as fully returned', () {
      final data = DashboardDtoMapper.fromUnifiedPayload(
        {'overview': {'sales': {}}},
        period: DashboardPeriod.month,
        orders: [
          {
            'id': 'ord-ex-2',
            'status': 'EXCHANGED',
            'total_amount': 500,
            'refund_amount': 500,
            'created_at': DateTime.now().toIso8601String(),
          },
        ],
      );
      expect(data.kpis.fullyReturnedOrdersCount, 0);
      expect(data.kpis.exchangedOrdersCount, 1);
    });

    test('computes canceled purchases, top product profit, margin, and AOV matching React screenshot', () {
      final data = DashboardDtoMapper.fromUnifiedPayload(
        {
          'summary': {
            'total_orders': 8,
            'total_revenue': 759.80,
            'total_profit': -99.13,
            'total_landed_cost': 858.93,
            'total_received_amount': 849.50,
            'total_sales_returns_amount': 100.00,
            'total_purchase_amount': 10426.05,
            'total_purchase_returns': 381.35,
            'total_purchases': 4,
            'total_procurement_itc': 0,
            'output_gst': 72.09,
            'sold_items_itc': 0.0,
            'net_gst_payable': 72.09,
          },
          'top_revenue_products': [
            {
              'product_id': 'p-1',
              'name': 'test-1',
              'qty_sold': 3,
              'unit': 'box',
              'revenue': 254.25,
              'profit': -99.75,
            },
            {
              'product_id': 'p-5',
              'name': 'test-5',
              'qty_sold': 1,
              'unit': 'bottle',
              'revenue': 76.19,
              'profit': 9.52,
            },
          ],
        },
        period: DashboardPeriod.month,
        purchases: [
          {
            'id': 'po-cancel',
            'status': 'CANCELLED',
            'grand_total': 1250.50,
            'created_at': DateTime.now().toIso8601String(),
          },
        ],
      );
      expect(data.kpis.displayedPurchase, 10426.05);
      expect(data.kpis.totalPurchaseReturns, 381.35);
      expect(data.kpis.canceledPurchaseAmount, 1250.50);
      expect(data.kpis.canceledPurchaseCount, 1);
      expect(data.kpis.displayedRevenue, 759.80);
      expect(data.kpis.totalProfit, -99.13);
      expect(data.kpis.averageOrderValue, 94.98);
      expect(data.kpis.profitMarginPct.toStringAsFixed(2), '-13.05');
      expect(data.kpis.netGstPayable, 72.09);
      expect(data.topProducts.first.profit, -99.75);
      expect(data.topProducts.first.unit, 'box');
      expect(data.topProducts.last.profit, 9.52);
      expect(data.topProducts.last.unit, 'bottle');
    });
  });
}
