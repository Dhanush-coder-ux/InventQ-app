import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/inventory/data/models/stock_item_model.dart';
import 'package:mobile_app/features/orders/data/models/order_model.dart';
import 'package:mobile_app/features/orders/data/models/return_request_model.dart';
import 'package:mobile_app/features/orders/utils/order_detail_parser.dart';
import 'package:mobile_app/features/orders/utils/order_serial_helper.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';

void main() {
  group('order_detail_parser', () {
    test('cleanVariantText strips variant/varient/vairent typos and empty brackets', () {
      expect(cleanVariantText('varient : size 9'), 'size 9');
      expect(cleanVariantText('Shoe (varient : size 9)'), 'Shoe (size 9)');
      expect(cleanVariantText('Shirt (variant)'), 'Shirt');
      expect(cleanVariantText('vairent = Red / L'), 'Red / L');
      expect(cleanVariantText('variant'), '');
      expect(cleanVariantText(null), '');
    });

    test('isReturnDisallowedStatus blocks terminal cancelled/refunded/rejected statuses', () {
      expect(isReturnDisallowedStatus('CANCELED'), isTrue);
      expect(isReturnDisallowedStatus('CANCELLED'), isTrue);
      expect(isReturnDisallowedStatus('REFUNDED'), isTrue);
      expect(isReturnDisallowedStatus('REJECTED'), isTrue);
      expect(isReturnDisallowedStatus('DELIVERED'), isFalse);
      expect(isReturnDisallowedStatus('COMPLETED'), isFalse);
    });

    test('resolveCancelledInfo distinguishes DIGITAL_STORE vs INVENTQ', () {
      final cust = resolveCancelledInfo(
        status: 'CANCELED',
        additionalInfos: {'cancelled_by_source': 'DIGITAL_STORE'},
        statusUpdatedBy: 'Karan',
      );
      expect(cust.cancelledBy, 'Customer');
      expect(cust.cancelledBySource, 'DIGITAL_STORE');

      final merchant = resolveCancelledInfo(
        status: 'CANCELED',
        additionalInfos: {'cancelled_by_source': 'INVENTQ'},
        statusUpdatedBy: 'Rajesh',
      );
      expect(merchant.cancelledBy, 'InventQ (Manual)');
      expect(merchant.cancelledBySource, 'INVENTQ');
      expect(merchant.cancelledByUser, 'Rajesh');
    });

    test('computeOrderBillingBreakdown splits CGST/SGST and normalizes inclusive subtotal', () {
      const items = [
        OrderItemModel(
          id: 'i1',
          productId: 'p1',
          name: 'Phone',
          quantity: 1,
          basePrice: 1000,
          inclusivePrice: 1180,
          total: 1180,
          gstRate: 18,
          gstAmount: 180,
        ),
      ];

      final normalized = computeOrderBillingBreakdown(
        items: items,
        explicitSubtotal: 1180, // passed as inclusive of GST
        explicitGstAmount: 180,
        explicitGrandTotal: 1180,
      );

      expect(normalized.baseSubtotal, 1000.0);
      expect(normalized.gstAmount, 180.0);
      expect(normalized.cgst, 90.0);
      expect(normalized.sgst, 90.0);
      expect(normalized.gstPercentLabel, '18%');
      expect(normalized.grandTotal, 1180.0);

      final withFees = computeOrderBillingBreakdown(
        items: items,
        explicitSubtotal: 1000,
        explicitGstAmount: 180,
        deliveryCharge: 40,
        discount: 20,
      );
      expect(withFees.grandTotal, 1200.0);
    });

    test('evaluateOrderReturnFlags detects partial vs full returns', () {
      const items = [
        OrderItemModel(
          id: 'i1',
          productId: 'p1',
          name: 'T-Shirt',
          quantity: 2,
          returnedQuantity: 1,
          basePrice: 500,
          inclusivePrice: 500,
          total: 1000,
        ),
      ];

      final partial = evaluateOrderReturnFlags(
        status: OrderStatus.delivered,
        items: items,
        returnRequests: const [],
      );
      expect(partial.hasReturn, isTrue);
      expect(partial.isPartiallyReturned, isTrue);

      final full = evaluateOrderReturnFlags(
        status: OrderStatus.delivered,
        items: items,
        returnRequests: [
          CustomerReturnRequest(
            id: 'rr1',
            orderId: 'o1',
            orderUiId: 'ORD-1',
            customerName: 'A',
            customerPhone: '999',
            description: 'Return all',
            status: ReturnRequestStatus.accepted,
            items: const [
              CustomerReturnRequestItem(
                orderItemId: 'i1',
                productId: 'p1',
                productName: 'T-Shirt',
                quantity: 2,
                price: 500,
                totalAmount: 1000,
              ),
            ],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        ],
      );
      expect(full.hasReturn, isTrue);
      expect(full.isPartiallyReturned, isFalse);
    });
  });

  group('OrderSerialHelper', () {
    test('extractAvailableSerials filters non-available and respects variantId', () {
      final stockItem = StockItemModel(
        id: 'prod-005',
        name: 'Phone',
        sku: 'SKU',
        barcode: 'BAR',
        category: 'Electronics',
        unit: 'pcs',
        gstRate: '18%',
        sellPrice: 10000,
        costPrice: 8000,
        totalStock: 3,
        hasSerials: true,
        updatedAt: DateTime.now(),
        serials: const [
          ProductSerialModel(
            id: 's1',
            serialNumber: 'SN-1',
            status: SerialStatus.available,
            variantId: 'v1',
          ),
          ProductSerialModel(
            id: 's2',
            serialNumber: 'SN-2',
            status: SerialStatus.sold,
            variantId: 'v1',
          ),
          ProductSerialModel(
            id: 's3',
            serialNumber: 'SN-3',
            status: SerialStatus.available,
            variantId: 'v2',
          ),
        ],
      );

      final v1Serials =
          OrderSerialHelper.extractAvailableSerials(stockItem, variantId: 'v1');
      expect(v1Serials.length, 1);
      expect(v1Serials.first.name, 'SN-1');
    });

    test('buildSerialAssignmentItems skips already-assigned and non-serial items', () {
      final stockMap = {
        'prod-005': StockItemModel(
          id: 'prod-005',
          name: 'Phone',
          sku: 'SKU',
          barcode: 'BAR',
          category: 'Electronics',
          unit: 'box',
          gstRate: '18%',
          sellPrice: 24999,
          costPrice: 21500,
          totalStock: 2,
          hasSerials: true,
          updatedAt: DateTime.now(),
          serials: const [
            ProductSerialModel(id: 's1', serialNumber: 'SN-101'),
            ProductSerialModel(id: 's2', serialNumber: 'SN-102'),
          ],
        ),
      };

      const orderItems = [
        OrderItemModel(
          id: 'item-1',
          productId: 'prod-005',
          name: 'Phone',
          quantity: 1,
          basePrice: 21185,
          inclusivePrice: 24999,
          total: 24999,
          hasSerialNo: true,
        ),
        OrderItemModel(
          id: 'item-2',
          productId: 'prod-005',
          name: 'Phone Already Assigned',
          quantity: 1,
          basePrice: 21185,
          inclusivePrice: 24999,
          total: 24999,
          hasSerialNo: true,
          serialNumbers: ['SN-999'],
        ),
        OrderItemModel(
          id: 'item-3',
          productId: 'prod-001',
          name: 'Salt',
          quantity: 2,
          basePrice: 28,
          inclusivePrice: 28,
          total: 56,
        ),
      ];

      final required =
          OrderSerialHelper.buildSerialAssignmentItems(orderItems, stockMap);
      expect(required.length, 1);
      expect(required.first.orderItemId, 'item-1');
      expect(required.first.availableSerials.length, 2);
    });
  });
}
