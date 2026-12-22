import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../billing/data/models/customer_model.dart' as billing;
import '../../../inventory/data/models/stock_adjustment_model.dart';
import '../../../inventory/data/models/stock_item_model.dart';
import '../../../inventory/data/repositories/inventory_repository.dart';
import '../../../notifications/data/providers/notification_providers.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../sales/data/repositories/mock_sales_repository.dart';
import '../../utils/order_detail_parser.dart';
import '../../utils/order_serial_helper.dart';
import '../models/order_filter_model.dart';
import '../models/order_model.dart';
import '../models/order_serial_assignment.dart';
import '../models/return_request_model.dart';
import 'order_repository.dart';

class MockOrderRepository implements IOrderRepository {
  final Ref _ref;
  final List<OrderModel> _orders = [];
  final List<CustomerReturnRequest> _returnRequests = [];
  final _random = Random();

  String _genId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(9999)}';

  MockOrderRepository(this._ref) {
    _seedData();
  }

  void _seedData() {
    final now = DateTime.now();

    // Return Requests seeded first so orders can reference them cleanly
    final ret1 = CustomerReturnRequest(
      id: 'ret-req-001',
      orderId: 'ord-uuid-1004',
      orderUiId: 'ORD-9818',
      customerId: 'cust-102',
      customerName: 'Priya Patel',
      customerPhone: '9845012345',
      customerEmail: 'priya.patel@example.com',
      items: const [
        CustomerReturnRequestItem(
          orderItemId: 'item-1004-1',
          productId: 'prod-007',
          productName: 'Aashirvaad Shudh Chakki Atta 10kg',
          quantity: 1,
          price: 460.0,
          totalAmount: 460.0,
          unit: 'bag',
          reason: 'Outer bag torn during transit',
        ),
      ],
      description:
          'One 10kg bag arrived with a small tear near the corner seal.',
      status: ReturnRequestStatus.pending,
      statusHistory: [
        ReturnStatusHistoryEntry(
          status: 'PENDING',
          updatedBy: 'Priya Patel (Customer)',
          timestamp: now.subtract(const Duration(hours: 2)),
          notes: 'Submitted via Digital Store',
        ),
      ],
      createdAt: now.subtract(const Duration(hours: 2)),
      updatedAt: now.subtract(const Duration(hours: 2)),
    );

    final ret2 = CustomerReturnRequest(
      id: 'ret-req-002',
      orderId: 'ord-online-9817',
      orderUiId: 'ORD-9817',
      customerId: 'cust-104',
      customerName: 'Ananya Nair',
      customerPhone: '9900112233',
      items: const [
        CustomerReturnRequestItem(
          orderItemId: 'item-9817-1',
          productId: 'prod-004',
          productName: 'Nike Dri-FIT Running T-Shirt',
          variantName: 'Color: Red / Size: M',
          quantity: 1,
          price: 1299.0,
          totalAmount: 1299.0,
          unit: 'piece',
          reason: 'Size fits small',
        ),
      ],
      description: 'Requested return for 1 piece out of 2 — need larger size.',
      status: ReturnRequestStatus.accepted,
      adminNotes: 'Approved by store manager. Proceed to Sales Return.',
      statusHistory: [
        ReturnStatusHistoryEntry(
          status: 'PENDING',
          updatedBy: 'Ananya Nair (Customer)',
          timestamp: now.subtract(const Duration(days: 3, hours: 5)),
        ),
        ReturnStatusHistoryEntry(
          status: 'ACCEPTED',
          updatedBy: 'Rajesh (Owner)',
          timestamp: now.subtract(const Duration(days: 3, hours: 2)),
          notes: 'Approved by store manager. Proceed to Sales Return.',
        ),
      ],
      createdAt: now.subtract(const Duration(days: 3, hours: 5)),
      updatedAt: now.subtract(const Duration(days: 3, hours: 2)),
    );

    final ret3 = CustomerReturnRequest(
      id: 'ret-req-003',
      orderId: 'ord-online-9817',
      orderUiId: 'ORD-9817',
      customerId: 'cust-104',
      customerName: 'Ananya Nair',
      customerPhone: '9900112233',
      items: const [
        CustomerReturnRequestItem(
          orderItemId: 'item-9817-2',
          productId: 'prod-001',
          productName: 'Tata Salt 1kg (Vacuum Evaporated)',
          quantity: 2,
          price: 28.0,
          totalAmount: 56.0,
          unit: 'packet',
          reason: 'Changed mind',
        ),
      ],
      description: 'No longer need extra salt packets.',
      status: ReturnRequestStatus.rejected,
      adminNotes: 'Perishable grocery staple seal was opened.',
      statusHistory: [
        ReturnStatusHistoryEntry(
          status: 'PENDING',
          updatedBy: 'Ananya Nair (Customer)',
          timestamp: now.subtract(const Duration(days: 4)),
        ),
        ReturnStatusHistoryEntry(
          status: 'REJECTED',
          updatedBy: 'Rajesh (Owner)',
          timestamp: now.subtract(const Duration(days: 3, hours: 20)),
          notes: 'Perishable grocery staple seal was opened.',
        ),
      ],
      createdAt: now.subtract(const Duration(days: 4)),
      updatedAt: now.subtract(const Duration(days: 3, hours: 20)),
    );

    _returnRequests.addAll([ret1, ret2, ret3]);

    // 1. PENDING: Standard Grocery Order (ORD-9821)
    _orders.add(
      OrderModel(
        id: 'ord-online-9821',
        uiId: 'ORD-9821',
        customerId: 'cust-105',
        customerName: 'Pooja Hegde',
        customerPhone: '9880112244',
        status: OrderStatus.pending,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(minutes: 15)),
        updatedAt: now.subtract(const Duration(minutes: 15)),
        items: const [
          OrderItemModel(
            id: 'item-9821-1',
            productId: 'prod-001',
            name: 'Tata Salt 1kg (Vacuum Evaporated)',
            barcode: '8901030381001',
            quantity: 5,
            basePrice: 28.0,
            inclusivePrice: 28.0,
            total: 140.0,
            gstRate: 0.0,
            gstAmount: 0.0,
            unit: 'packet',
          ),
          OrderItemModel(
            id: 'item-9821-2',
            productId: 'prod-003',
            name: 'Amul Pasteurised Butter 500g',
            barcode: '8901262010033',
            batchId: 'batch-002',
            quantity: 4,
            basePrice: 245.54,
            inclusivePrice: 275.0,
            total: 1100.0,
            gstRate: 12.0,
            gstAmount: 117.86,
            unit: 'pack',
          ),
        ],
        subtotal: 1122.14,
        gstAmount: 117.86,
        gstPercentLabel: '12%',
        cgst: 58.93,
        sgst: 58.93,
        deliveryCharge: 40.0,
        discount: 40.0,
        grandTotal: 1240.0,
        paymentMethod: 'UPI',
        paymentInfos: const {'UPI': 1240.0},
        deliveryCode: '482910',
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Pooja Hegde',
          phone: '9880112244',
          fullAddress: '24th Main, HSR Layout Sector 2',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560102',
          deliverySlot: 'Today, 6:00 PM - 8:00 PM',
        ),
        statusHistory: [
          OrderStatusHistoryEntry(
            toStatus: 'PENDING',
            updatedBy: 'Digital Storefront',
            timestamp: now.subtract(const Duration(minutes: 15)),
          ),
        ],
      ),
    );

    // 2. PENDING: Serial-Tracked Smartphone Order (ORD-9822)
    _orders.add(
      OrderModel(
        id: 'ord-online-9822',
        uiId: 'ORD-9822',
        customerId: 'cust-101',
        customerName: 'Rahul Sharma',
        customerPhone: '9876543210',
        status: OrderStatus.pending,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(minutes: 42)),
        updatedAt: now.subtract(const Duration(minutes: 42)),
        items: const [
          OrderItemModel(
            id: 'item-9822-1',
            productId: 'prod-005',
            name: 'OnePlus Nord CE 4 5G (8GB RAM, 128GB)',
            barcode: '6921815620055',
            quantity: 1,
            basePrice: 21185.59,
            inclusivePrice: 24999.0,
            total: 24999.0,
            gstRate: 18.0,
            gstAmount: 3813.41,
            unit: 'box',
            hasSerialNo: true,
          ),
        ],
        subtotal: 21185.59,
        gstAmount: 3813.41,
        gstPercentLabel: '18%',
        cgst: 1906.71,
        sgst: 1906.70,
        deliveryCharge: 0.0,
        discount: 0.0,
        grandTotal: 24999.0,
        paymentMethod: 'CARD',
        paymentInfos: const {'CARD': 24999.0},
        deliveryCode: '193847',
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Rahul Sharma',
          phone: '9876543210',
          fullAddress: '42 MG Road, Indiranagar',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560038',
          notes: 'Call before delivery',
        ),
        statusHistory: [
          OrderStatusHistoryEntry(
            toStatus: 'PENDING',
            updatedBy: 'Digital Storefront',
            timestamp: now.subtract(const Duration(minutes: 42)),
          ),
        ],
      ),
    );

    // 3. PENDING: Multi-quantity Serial + Variant Order (ORD-9823)
    _orders.add(
      OrderModel(
        id: 'ord-online-9823',
        uiId: 'ORD-9823',
        customerId: 'cust-103',
        customerName: 'Vikram Singh',
        customerPhone: '9711223344',
        status: OrderStatus.pending,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(hours: 1, minutes: 20)),
        updatedAt: now.subtract(const Duration(hours: 1, minutes: 20)),
        items: const [
          OrderItemModel(
            id: 'item-9823-1',
            productId: 'prod-005',
            name: 'OnePlus Nord CE 4 5G (8GB RAM, 128GB)',
            barcode: '6921815620055',
            quantity: 2,
            basePrice: 21185.59,
            inclusivePrice: 24999.0,
            total: 49998.0,
            gstRate: 18.0,
            gstAmount: 7626.82,
            unit: 'box',
            hasSerialNo: true,
          ),
          OrderItemModel(
            id: 'item-9823-2',
            productId: 'prod-004',
            name:
                'Nike Dri-FIT Running T-Shirt (varient : Color: Red / Size: M)',
            variantId: 'var-001',
            variantName: 'varient : Color: Red / Size: M',
            barcode: '890700010042',
            quantity: 1,
            basePrice: 1159.82,
            inclusivePrice: 1299.0,
            total: 1299.0,
            gstRate: 12.0,
            gstAmount: 139.18,
            unit: 'piece',
          ),
        ],
        subtotal: 43531.0,
        gstAmount: 7766.0,
        gstPercentLabel: '18%, 12%',
        cgst: 3883.0,
        sgst: 3883.0,
        deliveryCharge: 0.0,
        discount: 0.0,
        grandTotal: 51297.0,
        paymentMethod: 'UPI',
        paymentInfos: const {'UPI': 51297.0},
        deliveryCode: '550123',
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Vikram Singh',
          phone: '9711223344',
          fullAddress: '12th Main, HAL 2nd Stage',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560008',
        ),
        statusHistory: [
          OrderStatusHistoryEntry(
            toStatus: 'PENDING',
            updatedBy: 'Digital Storefront',
            timestamp: now.subtract(const Duration(hours: 1, minutes: 20)),
          ),
        ],
      ),
    );

    // 4. ACCEPTED: Ready for dispatch (ORD-9820)
    _orders.add(
      OrderModel(
        id: 'ord-online-9820',
        uiId: 'ORD-9820',
        customerId: 'cust-102',
        customerName: 'Priya Patel',
        customerPhone: '9845012345',
        status: OrderStatus.accepted,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(hours: 3)),
        updatedAt: now.subtract(const Duration(hours: 2, minutes: 10)),
        items: const [
          OrderItemModel(
            id: 'item-9820-1',
            productId: 'prod-002',
            name: 'Fortune Sunlite Refined Sunflower Oil 1L',
            barcode: '8906007281002',
            quantity: 3,
            basePrice: 157.14,
            inclusivePrice: 165.0,
            total: 495.0,
            gstRate: 5.0,
            gstAmount: 23.57,
            unit: 'pouch',
          ),
          OrderItemModel(
            id: 'item-9820-2',
            productId: 'prod-003',
            name: 'Amul Pasteurised Butter 500g',
            barcode: '8901262010033',
            quantity: 1,
            basePrice: 245.54,
            inclusivePrice: 275.0,
            total: 275.0,
            gstRate: 12.0,
            gstAmount: 29.46,
            unit: 'pack',
          ),
        ],
        subtotal: 716.97,
        gstAmount: 53.03,
        gstPercentLabel: '5%, 12%',
        cgst: 26.52,
        sgst: 26.51,
        deliveryCharge: 80.0,
        discount: 0.0,
        grandTotal: 850.0,
        paymentMethod: 'COD',
        paymentInfos: const {'CASH': 850.0},
        deliveryCode: '654321',
        statusUpdatedBy: 'Rajesh (Owner)',
        stockDeducted: true,
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Priya Patel',
          phone: '9845012345',
          fullAddress: '18 Residency Road, Ashok Nagar',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560025',
        ),
        statusHistory: [
          OrderStatusHistoryEntry(
            toStatus: 'PENDING',
            updatedBy: 'Digital Storefront',
            timestamp: now.subtract(const Duration(hours: 3)),
          ),
          OrderStatusHistoryEntry(
            fromStatus: 'PENDING',
            toStatus: 'ACCEPTED',
            updatedBy: 'Rajesh (Owner)',
            timestamp: now.subtract(const Duration(hours: 2, minutes: 10)),
          ),
        ],
      ),
    );

    // 5. OUT_FOR_DELIVERY: OTP Verify ready (ORD-9819) - OTP: 774411
    _orders.add(
      OrderModel(
        id: 'ord-online-9819',
        uiId: 'ORD-9819',
        customerId: 'cust-106',
        customerName: 'Vikram Seth',
        customerPhone: '9820098200',
        status: OrderStatus.outForDelivery,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(hours: 6)),
        updatedAt: now.subtract(const Duration(hours: 1)),
        items: const [
          OrderItemModel(
            id: 'item-9819-1',
            productId: 'prod-005',
            name: 'OnePlus Nord CE 4 5G (8GB RAM, 128GB)',
            barcode: '6921815620055',
            quantity: 1,
            basePrice: 21185.59,
            inclusivePrice: 24999.0,
            total: 24999.0,
            gstRate: 18.0,
            gstAmount: 3813.41,
            unit: 'box',
            hasSerialNo: true,
            serialNumbers: ['862910061234561'],
          ),
        ],
        subtotal: 21185.59,
        gstAmount: 3813.41,
        gstPercentLabel: '18%',
        cgst: 1906.71,
        sgst: 1906.70,
        deliveryCharge: 0.0,
        discount: 0.0,
        grandTotal: 24999.0,
        paymentMethod: 'UPI',
        paymentInfos: const {'UPI': 24999.0},
        deliveryCode: '774411',
        statusUpdatedBy: 'Sneha R. (Staff)',
        stockDeducted: true,
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Vikram Seth',
          phone: '9820098200',
          fullAddress: '80 Feet Road, Koramangala 4th Block',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560034',
        ),
        statusHistory: [
          OrderStatusHistoryEntry(
            toStatus: 'PENDING',
            updatedBy: 'Digital Storefront',
            timestamp: now.subtract(const Duration(hours: 6)),
          ),
          OrderStatusHistoryEntry(
            fromStatus: 'PENDING',
            toStatus: 'ACCEPTED',
            updatedBy: 'Rajesh (Owner)',
            timestamp: now.subtract(const Duration(hours: 4)),
          ),
          OrderStatusHistoryEntry(
            fromStatus: 'ACCEPTED',
            toStatus: 'OUT_FOR_DELIVERY',
            updatedBy: 'Sneha R. (Staff)',
            timestamp: now.subtract(const Duration(hours: 1)),
          ),
        ],
      ),
    );

    // 6. DELIVERED: Linked with Sales ORD-2026-1004 (`ord-uuid-1004`)
    _orders.add(
      OrderModel(
        id: 'ord-uuid-1004',
        uiId: 'ORD-9818',
        customerId: 'cust-102',
        customerName: 'Priya Patel',
        customerPhone: '9845012345',
        status: OrderStatus.delivered,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(days: 1, hours: 18)),
        items: const [
          OrderItemModel(
            id: 'item-1004-1',
            productId: 'prod-007',
            name: 'Aashirvaad Shudh Chakki Atta 10kg',
            barcode: '8901030011007',
            quantity: 2,
            basePrice: 460.0,
            inclusivePrice: 460.0,
            total: 920.0,
            gstRate: 0.0,
            gstAmount: 0.0,
            unit: 'bag',
          ),
        ],
        subtotal: 920.0,
        gstAmount: 0.0,
        deliveryCharge: 0.0,
        discount: 0.0,
        grandTotal: 920.0,
        paymentMethod: 'UPI',
        paymentInfos: const {'UPI': 920.0},
        statusUpdatedBy: 'Delivery OTP Verified',
        stockDeducted: true,
        returnRequests: [ret1],
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Priya Patel',
          phone: '9845012345',
          fullAddress: '18 Residency Road, Ashok Nagar',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560025',
        ),
      ),
    );

    // 7. DELIVERED: Partially Returned order (ORD-9817)
    _orders.add(
      OrderModel(
        id: 'ord-online-9817',
        uiId: 'ORD-9817',
        customerId: 'cust-104',
        customerName: 'Ananya Nair',
        customerPhone: '9900112233',
        status: OrderStatus.delivered,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(days: 4)),
        updatedAt: now.subtract(const Duration(days: 3, hours: 2)),
        items: const [
          OrderItemModel(
            id: 'item-9817-1',
            productId: 'prod-004',
            name: 'Nike Dri-FIT Running T-Shirt',
            variantId: 'var-001',
            variantName: 'Color: Red / Size: M',
            quantity: 2,
            returnedQuantity: 1,
            basePrice: 1159.82,
            inclusivePrice: 1299.0,
            total: 2598.0,
            gstRate: 12.0,
            gstAmount: 278.36,
            unit: 'piece',
          ),
          OrderItemModel(
            id: 'item-9817-2',
            productId: 'prod-001',
            name: 'Tata Salt 1kg (Vacuum Evaporated)',
            quantity: 3,
            basePrice: 28.0,
            inclusivePrice: 28.0,
            total: 84.0,
            gstRate: 0.0,
            gstAmount: 0.0,
            unit: 'packet',
          ),
        ],
        subtotal: 2403.64,
        gstAmount: 278.36,
        gstPercentLabel: '12%',
        cgst: 139.18,
        sgst: 139.18,
        deliveryCharge: 0.0,
        discount: 0.0,
        grandTotal: 2682.0,
        paymentMethod: 'UPI',
        paymentInfos: const {'UPI': 2682.0},
        statusUpdatedBy: 'Rajesh (Owner)',
        stockDeducted: true,
        returnRequests: [ret2, ret3],
        hasReturn: true,
        isPartiallyReturned: true,
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Ananya Nair',
          phone: '9900112233',
          fullAddress: '100ft Road, Indiranagar',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560038',
        ),
      ),
    );

    // 8. CANCELED by Customer (ORD-9816)
    _orders.add(
      OrderModel(
        id: 'ord-online-9816',
        uiId: 'ORD-9816',
        customerId: 'cust-107',
        customerName: 'Karan Johar',
        customerPhone: '9811122233',
        status: OrderStatus.canceled,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now.subtract(const Duration(days: 5)),
        items: const [
          OrderItemModel(
            id: 'item-9816-1',
            productId: 'prod-002',
            name: 'Fortune Sunlite Refined Sunflower Oil 1L',
            quantity: 2,
            basePrice: 157.14,
            inclusivePrice: 165.0,
            total: 330.0,
            gstRate: 5.0,
            gstAmount: 15.71,
            unit: 'pouch',
          ),
        ],
        subtotal: 314.29,
        gstAmount: 15.71,
        gstPercentLabel: '5%',
        cgst: 7.86,
        sgst: 7.85,
        deliveryCharge: 30.0,
        grandTotal: 360.0,
        paymentMethod: 'UPI',
        cancelledBy: 'Customer',
        cancelledBySource: 'DIGITAL_STORE',
        cancelledByUser: 'Karan Johar',
        statusUpdatedBy: 'Karan Johar',
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Karan Johar',
          phone: '9811122233',
          fullAddress: '5th Block, Jayanagar',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560041',
        ),
        statusHistory: [
          OrderStatusHistoryEntry(
            toStatus: 'PENDING',
            updatedBy: 'Digital Storefront',
            timestamp: now.subtract(const Duration(days: 5, hours: 1)),
          ),
          OrderStatusHistoryEntry(
            fromStatus: 'PENDING',
            toStatus: 'CANCELED',
            updatedBy: 'Karan Johar',
            cancelledBySource: 'DIGITAL_STORE',
            cancelledByLabel: 'Cancelled by Customer',
            timestamp: now.subtract(const Duration(days: 5)),
          ),
        ],
      ),
    );

    // 9. CANCELED manually by InventQ (ORD-9815)
    _orders.add(
      OrderModel(
        id: 'ord-online-9815',
        uiId: 'ORD-9815',
        customerId: 'cust-108',
        customerName: 'Meera Iyer',
        customerPhone: '9844055667',
        status: OrderStatus.canceled,
        origin: 'ONLINE',
        createdAt: now.subtract(const Duration(days: 8)),
        updatedAt: now.subtract(const Duration(days: 8)),
        items: const [
          OrderItemModel(
            id: 'item-9815-1',
            productId: 'prod-006',
            name: 'Aashirvaad Superior MP Atta 5kg',
            quantity: 2,
            basePrice: 245.0,
            inclusivePrice: 245.0,
            total: 490.0,
            gstRate: 0.0,
            gstAmount: 0.0,
            unit: 'bag',
          ),
        ],
        subtotal: 490.0,
        gstAmount: 0.0,
        deliveryCharge: 0.0,
        grandTotal: 490.0,
        paymentMethod: 'COD',
        cancelledBy: 'InventQ (Manual)',
        cancelledBySource: 'INVENTQ',
        cancelledByUser: 'Rajesh (Owner)',
        statusUpdatedBy: 'Rajesh (Owner)',
        onlineDetails: const OrderOnlineDetails(
          customerName: 'Meera Iyer',
          phone: '9844055667',
          fullAddress: 'Malleshwaram 8th Cross',
          city: 'Bengaluru',
          state: 'Karnataka',
          pincode: '560003',
        ),
        statusHistory: [
          OrderStatusHistoryEntry(
            fromStatus: 'PENDING',
            toStatus: 'CANCELED',
            updatedBy: 'Rajesh (Owner)',
            cancelledBySource: 'INVENTQ',
            cancelledByLabel: 'Cancelled manually by InventQ',
            timestamp: now.subtract(const Duration(days: 8)),
          ),
        ],
      ),
    );
  }

  bool _matchesDateRange(DateTime dt, DateTime? fromDate, DateTime? toDate) {
    if (fromDate != null) {
      final start = DateTime(fromDate.year, fromDate.month, fromDate.day);
      if (dt.isBefore(start)) return false;
    }
    if (toDate != null) {
      final end = DateTime(
        toDate.year,
        toDate.month,
        toDate.day,
        23,
        59,
        59,
        999,
      );
      if (dt.isAfter(end)) return false;
    }
    return true;
  }

  @override
  Future<List<OrderModel>> getOrders({OrderFilterModel? filter}) async {
    await Future.delayed(const Duration(milliseconds: 30));
    var list = _orders.where((o) => o.isOnline).toList();

    if (filter != null) {
      if (filter.fromDate != null || filter.toDate != null) {
        list = list
            .where(
              (o) => _matchesDateRange(
                o.createdAt,
                filter.fromDate,
                filter.toDate,
              ),
            )
            .toList();
      }

      if (filter.tab != OrderPipelineTab.all &&
          filter.tab != OrderPipelineTab.returnRequests) {
        list = list.where((o) {
          switch (filter.tab) {
            case OrderPipelineTab.pending:
              return o.status == OrderStatus.pending;
            case OrderPipelineTab.accepted:
              return o.status == OrderStatus.accepted;
            case OrderPipelineTab.outForDelivery:
              return o.status == OrderStatus.outForDelivery;
            case OrderPipelineTab.delivered:
              return o.status.isDeliveredOrCompleted;
            case OrderPipelineTab.canceled:
              return o.status == OrderStatus.canceled;
            case OrderPipelineTab.all:
            case OrderPipelineTab.returnRequests:
              return true;
          }
        }).toList();
      }

      final q = filter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        list = list.where((o) {
          return o.uiId.toLowerCase().contains(q) ||
              o.id.toLowerCase().contains(q) ||
              o.customerName.toLowerCase().contains(q) ||
              o.customerPhone.toLowerCase().contains(q) ||
              o.items.any((it) => it.name.toLowerCase().contains(q));
        }).toList();
      }
    }

    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<Map<String, int>> getOrderStatusCounts({
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final online = _orders.where((o) {
      if (!o.isOnline) return false;
      return _matchesDateRange(o.createdAt, fromDate, toDate);
    }).toList();

    final pendingReturns = _returnRequests
        .where((r) => r.status == ReturnRequestStatus.pending)
        .length;

    return {
      'ALL': online.length,
      'PENDING': online.where((o) => o.status == OrderStatus.pending).length,
      'ACCEPTED': online.where((o) => o.status == OrderStatus.accepted).length,
      'OUT_FOR_DELIVERY': online
          .where((o) => o.status == OrderStatus.outForDelivery)
          .length,
      'DELIVERED': online.where((o) => o.status.isDeliveredOrCompleted).length,
      'CANCELED': online.where((o) => o.status == OrderStatus.canceled).length,
      'RETURN_REQUESTS': pendingReturns,
    };
  }

  @override
  Future<OrderModel?> getOrderById(String id) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final idx = _orders.indexWhere((o) => o.id == id || o.uiId == id);
    if (idx == -1) return null;
    final order = _orders[idx];
    final linkedReturns = _returnRequests
        .where((r) => r.orderId == order.id)
        .toList();
    final flags = evaluateOrderReturnFlags(
      status: order.status,
      items: order.items,
      returnRequests: linkedReturns,
      hasDirectReturns: order.hasReturn,
    );
    return order.copyWith(
      returnRequests: linkedReturns,
      hasReturn: flags.hasReturn,
      isPartiallyReturned: flags.isPartiallyReturned,
    );
  }

  @override
  Future<List<SerialAssignmentItemInput>> getRequiredSerialAssignments(
    String orderId,
  ) async {
    final order = await getOrderById(orderId);
    if (order == null || order.status != OrderStatus.pending) {
      return const [];
    }

    final invRepo = _ref.read(inventoryRepositoryProvider);
    final allStock = await invRepo.getStockItems();
    final stockMap = <String, StockItemModel>{
      for (final s in allStock) s.id: s,
    };

    return OrderSerialHelper.buildSerialAssignmentItems(order.items, stockMap);
  }

  @override
  Future<OrderModel> updateOrderStatus({
    required String orderId,
    required OrderStatus newStatus,
    List<SerialAssignmentPayload>? serialAssignments,
    String? updatedBy,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final idx = _orders.indexWhere((o) => o.id == orderId || o.uiId == orderId);
    if (idx == -1) {
      throw Exception('Order not found: $orderId');
    }

    final current = _orders[idx];
    if (!current.status.canTransitionTo(newStatus)) {
      throw Exception(
        'Invalid status transition from ${current.status.apiValue} to ${newStatus.apiValue}.',
      );
    }

    final actor = (updatedBy?.trim().isNotEmpty ?? false)
        ? updatedBy!.trim()
        : 'Rajesh (Owner)';

    var updatedItems = List<OrderItemModel>.from(current.items);
    var stockDeducted = current.stockDeducted;

    // Validate & apply serial assignments when accepting a PENDING order
    if (current.status == OrderStatus.pending &&
        newStatus == OrderStatus.accepted) {
      final requiredSerialItems = await getRequiredSerialAssignments(
        current.id,
      );
      if (requiredSerialItems.isNotEmpty) {
        if (serialAssignments == null || serialAssignments.isEmpty) {
          throw Exception(
            'Serial number assignment is required before accepting this order.',
          );
        }

        final usedSerialIds = <String>{};
        for (final req in requiredSerialItems) {
          final match = serialAssignments.where((a) {
            if (req.orderItemId != null && a.orderItemId != null) {
              return a.orderItemId == req.orderItemId;
            }
            return a.productId == req.productId && a.variantId == req.variantId;
          }).toList();

          if (match.isEmpty || match.first.serials.length != req.quantity) {
            throw Exception(
              'Please assign exactly ${req.quantity} serial number(s) for ${req.name}.',
            );
          }

          for (final sn in match.first.serials) {
            if (!usedSerialIds.add(sn.id)) {
              throw Exception(
                'Duplicate serial number "${sn.name}" cannot be assigned twice.',
              );
            }
          }

          final itemIdx = updatedItems.indexWhere(
            (it) =>
                (req.orderItemId != null && it.id == req.orderItemId) ||
                (it.productId == req.productId &&
                    it.variantId == req.variantId),
          );
          if (itemIdx != -1) {
            updatedItems[itemIdx] = updatedItems[itemIdx].copyWith(
              serialNumbers: match.first.serials.map((s) => s.name).toList(),
            );
          }
        }
      }

      // Deduct stock on acceptance
      await _adjustInventoryForOrder(
        order: current.copyWith(items: updatedItems),
        type: StockAdjustmentType.decrement,
        notes: 'Online Order Accepted: ${current.uiId}',
      );
      stockDeducted = true;
    }

    // Restore stock if cancelling an ACCEPTED order whose stock was deducted
    if (newStatus == OrderStatus.canceled && stockDeducted) {
      await _adjustInventoryForOrder(
        order: current.copyWith(items: updatedItems),
        type: StockAdjustmentType.increment,
        notes: 'Online Order Cancelled Restock: ${current.uiId}',
      );
      stockDeducted = false;
    }

    final isCanceling = newStatus.isCancelledOrTerminal;
    final historyEntry = OrderStatusHistoryEntry(
      fromStatus: current.status.apiValue,
      toStatus: newStatus.apiValue,
      updatedBy: actor,
      cancelledBySource: isCanceling ? 'INVENTQ' : null,
      cancelledByLabel: isCanceling ? 'Cancelled manually by InventQ' : null,
      timestamp: DateTime.now(),
    );

    final updated = current.copyWith(
      status: newStatus,
      items: updatedItems,
      updatedAt: DateTime.now(),
      statusUpdatedBy: actor,
      cancelledBy: isCanceling ? 'InventQ (Manual)' : current.cancelledBy,
      cancelledBySource: isCanceling ? 'INVENTQ' : current.cancelledBySource,
      cancelledByUser: isCanceling ? actor : current.cancelledByUser,
      statusHistory: [...current.statusHistory, historyEntry],
      stockDeducted: stockDeducted,
    );

    _orders[idx] = updated;

    if (newStatus.isDeliveredOrCompleted) {
      await _syncDeliveredOrderToSales(updated);
    }

    _pushStatusNotification(updated);
    return (await getOrderById(updated.id))!;
  }

  @override
  Future<OrderModel> verifyDeliveryOtp({
    required String orderId,
    required String code,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final cleanCode = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(cleanCode)) {
      throw Exception('Please enter a valid 6-digit numeric delivery code.');
    }

    final idx = _orders.indexWhere((o) => o.id == orderId || o.uiId == orderId);
    if (idx == -1) {
      throw Exception('Order not found.');
    }

    final current = _orders[idx];
    if (!current.status.canVerifyDelivery) {
      throw Exception(
        'Delivery verification is not available for ${current.status.displayLabel} orders.',
      );
    }

    final expectedCode = current.deliveryCode;
    if (expectedCode == null || expectedCode != cleanCode) {
      throw Exception('Invalid or expired delivery verification code.');
    }

    final now = DateTime.now();
    final updated = current.copyWith(
      status: OrderStatus.delivered,
      updatedAt: now,
      statusUpdatedBy: 'Delivery OTP Verified',
      statusHistory: [
        ...current.statusHistory,
        OrderStatusHistoryEntry(
          fromStatus: current.status.apiValue,
          toStatus: 'DELIVERED',
          updatedBy: 'Delivery OTP Verified',
          timestamp: now,
          notes: '6-digit OTP confirmed',
        ),
      ],
    );

    _orders[idx] = updated;
    await _syncDeliveredOrderToSales(updated);
    _pushStatusNotification(updated);
    return (await getOrderById(updated.id))!;
  }

  @override
  Future<OrderModel> verifyDeliveryFromLink({
    required String shopId,
    required String orderId,
    required String code,
  }) {
    if (shopId.trim().isEmpty) {
      throw Exception('Invalid shop reference.');
    }
    return verifyDeliveryOtp(orderId: orderId, code: code);
  }

  Future<void> _adjustInventoryForOrder({
    required OrderModel order,
    required StockAdjustmentType type,
    required String notes,
  }) async {
    final invRepo = _ref.read(inventoryRepositoryProvider);
    final adjItems = order.items
        .map(
          (it) => StockAdjustmentItem(
            productId: it.productId,
            productName: it.name,
            variantId: it.variantId,
            variantName: it.variantName,
            batchId: it.batchId,
            type: type,
            quantity: it.quantity,
            reason: StockAdjustmentReason.stockCorrection,
            notes: notes,
            serialNumbers: it.serialNumbers,
            currentStock: 0.0,
          ),
        )
        .toList();

    if (adjItems.isEmpty) return;

    try {
      await invRepo.submitStockAdjustment(
        StockAdjustmentSubmission(
          id: _genId('ord-adj'),
          date: DateTime.now(),
          notes: notes,
          items: adjItems,
        ),
      );
    } catch (_) {
      // Mock safety: avoid failing order flow if product ID is external/untracked
    }
  }

  Future<void> _syncDeliveredOrderToSales(OrderModel order) async {
    try {
      final salesRepo = _ref.read(mockSalesRepositoryProvider);
      final existing = await salesRepo.getSaleById(order.id);
      if (existing != null) return;

      final saleItems = order.items
          .map(
            (it) => SaleItemModel(
              id: it.id,
              productId: it.productId,
              name: cleanVariantText(it.name),
              barcode: it.barcode,
              quantity: it.quantity,
              returnedQuantity: it.returnedQuantity,
              unitPrice: it.inclusivePrice,
              finalInclusive: it.total,
              taxableValue: (it.total - it.gstAmount).clamp(
                0.0,
                double.infinity,
              ),
              gstRate: it.gstRate,
              gstAmount: it.gstAmount,
              variantId: it.variantId,
              variantName: cleanVariantText(it.variantName),
              batchId: it.batchId,
              serialNumbers: it.serialNumbers,
              unit: it.unit,
              hsnCode: it.hsnCode,
            ),
          )
          .toList();

      final sale = SaleRecordModel(
        id: order.id,
        uiId: order.uiId,
        date: order.createdAt,
        status: 'Completed',
        origin: 'ONLINE',
        billingType: 'INVOICE',
        customer: billing.CustomerModel(
          id: order.customerId ?? 'cust-online',
          uiId: order.customerId ?? 'ONLINE',
          name: order.customerName,
          phone: order.customerPhone,
        ),
        items: saleItems,
        calculationInfos: BillTotals(
          baseSubtotal: order.subtotal,
          subtotal: order.subtotal,
          productDiscountTotal: 0.0,
          lineDiscountTotal: 0.0,
          billDiscountTotal: order.discount,
          totalDiscountGiven: order.discount,
          totalTaxable: order.subtotal,
          totalGst: order.gstAmount,
          gross: order.grandTotal,
          roundOff: 0.0,
          payable: order.grandTotal,
          totalMrp: order.grandTotal,
          totalSavings: order.discount,
          totalQty: order.totalUnits,
        ),
        paymentInfos: order.paymentInfos.isNotEmpty
            ? order.paymentInfos
            : {order.paymentMethod: order.grandTotal},
      );

      salesRepo.addSaleRecord(sale);
    } catch (_) {
      // Safe fallback in isolated unit tests
    }
  }

  void _pushStatusNotification(OrderModel order) {
    try {
      final notif = _ref.read(notificationsProvider.notifier);
      notif.pushOrderNotification(
        title: 'Order #${order.uiId} ${order.status.displayLabel}',
        message:
            '${order.customerName} • ₹${order.grandTotal.toStringAsFixed(2)} (${order.statusUpdatedBy ?? "Store"})',
        type: order.status == OrderStatus.canceled
            ? AppNotificationType.warning
            : order.status == OrderStatus.delivered
            ? AppNotificationType.success
            : AppNotificationType.info,
        orderId: order.id,
      );
    } catch (_) {}
  }

  @override
  Future<List<CustomerReturnRequest>> getReturnRequests({
    ReturnRequestFilterModel? filter,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
    var list = List<CustomerReturnRequest>.from(_returnRequests);

    if (filter != null) {
      if (filter.statusFilter != 'ALL') {
        list = list
            .where(
              (r) => r.status.apiValue == filter.statusFilter.toUpperCase(),
            )
            .toList();
      }

      if (filter.fromDate != null || filter.toDate != null) {
        list = list
            .where(
              (r) => _matchesDateRange(
                r.createdAt,
                filter.fromDate,
                filter.toDate,
              ),
            )
            .toList();
      }

      final q = filter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        list = list.where((r) {
          return r.orderUiId.toLowerCase().contains(q) ||
              r.orderId.toLowerCase().contains(q) ||
              r.id.toLowerCase().contains(q) ||
              r.customerName.toLowerCase().contains(q) ||
              r.customerPhone.toLowerCase().contains(q) ||
              r.items.any((it) => it.productName.toLowerCase().contains(q));
        }).toList();
      }
    }

    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<CustomerReturnRequest?> getReturnRequestById(String requestId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    try {
      return _returnRequests.firstWhere((r) => r.id == requestId);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<CustomerReturnRequest> createReturnRequest({
    required String orderId,
    required List<CustomerReturnRequestItem> items,
    required String description,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    final order = await getOrderById(orderId);
    if (order == null) {
      throw Exception('Order not found.');
    }

    if (isReturnDisallowedStatus(order.status.apiValue)) {
      throw Exception(
        'Return requests cannot be submitted for cancelled or rejected orders.',
      );
    }

    if (items.isEmpty) {
      throw Exception(
        'Please select at least one item from this order to return.',
      );
    }

    final cleanDesc = description.trim();
    if (cleanDesc.isEmpty) {
      throw Exception(
        'Please provide a detailed description explaining the return reason.',
      );
    }

    // Clamp & validate item quantities against ordered quantities
    final validatedItems = <CustomerReturnRequestItem>[];
    for (final reqItem in items) {
      final orderItem = order.items.firstWhere(
        (it) =>
            it.id == reqItem.orderItemId || it.productId == reqItem.productId,
        orElse: () => throw Exception(
          'Item ${reqItem.productName} does not belong to order ${order.uiId}.',
        ),
      );
      final clampedQty = reqItem.quantity.clamp(0.1, orderItem.quantity);
      validatedItems.add(
        CustomerReturnRequestItem(
          orderItemId: orderItem.id,
          productId: orderItem.productId,
          productName: cleanVariantText(orderItem.name),
          variantName: cleanVariantText(orderItem.variantName).isNotEmpty
              ? cleanVariantText(orderItem.variantName)
              : null,
          quantity: clampedQty,
          price: orderItem.inclusivePrice,
          totalAmount:
              ((orderItem.inclusivePrice * clampedQty) * 100).roundToDouble() /
              100.0,
          unit: orderItem.unit,
          reason: reqItem.reason?.trim().isNotEmpty == true
              ? reqItem.reason!.trim()
              : cleanDesc,
        ),
      );
    }

    final now = DateTime.now();
    final created = CustomerReturnRequest(
      id: _genId('ret-req'),
      orderId: order.id,
      orderUiId: order.uiId,
      shopId: order.shopId,
      customerId: order.customerId,
      customerName: order.customerName,
      customerPhone: order.customerPhone,
      items: validatedItems,
      description: cleanDesc,
      status: ReturnRequestStatus.pending,
      statusHistory: [
        ReturnStatusHistoryEntry(
          status: 'PENDING',
          updatedBy: order.customerName,
          timestamp: now,
          notes: 'Return request submitted',
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );

    _returnRequests.insert(0, created);

    try {
      _ref
          .read(notificationsProvider.notifier)
          .pushOrderNotification(
            title: 'Return Request Submitted (#${order.uiId})',
            message: '${order.customerName} requested a return.',
            type: AppNotificationType.warning,
            orderId: order.id,
            returnRequestId: created.id,
          );
    } catch (_) {}

    return created;
  }

  @override
  Future<CustomerReturnRequest> updateReturnRequestStatus({
    required String requestId,
    required ReturnRequestStatus status,
    String? adminNotes,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    final idx = _returnRequests.indexWhere((r) => r.id == requestId);
    if (idx == -1) {
      throw Exception('Return request not found.');
    }

    final trimmedNotes = (adminNotes ?? '').trim();
    if (status == ReturnRequestStatus.rejected && trimmedNotes.isEmpty) {
      throw Exception(
        'Please provide an explanation for rejecting this return request.',
      );
    }

    final effectiveNotes =
        status == ReturnRequestStatus.accepted && trimmedNotes.isEmpty
        ? 'Return request accepted.'
        : trimmedNotes;

    final current = _returnRequests[idx];
    final now = DateTime.now();
    final updated = current.copyWith(
      status: status,
      adminNotes: effectiveNotes,
      updatedAt: now,
      statusHistory: [
        ...current.statusHistory,
        ReturnStatusHistoryEntry(
          status: status.apiValue,
          updatedBy: 'Rajesh (Owner)',
          timestamp: now,
          notes: effectiveNotes,
        ),
      ],
    );

    _returnRequests[idx] = updated;
    // Note: Per React rule, accepting a return request NEVER auto-executes
    // stock restoration or cash/credit refund; merchant executes in Sales > Return.
    return updated;
  }
}

final mockOrderRepositoryProvider = Provider<MockOrderRepository>((ref) {
  return MockOrderRepository(ref);
});
