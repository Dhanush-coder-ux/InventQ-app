// Phase 2 Sales Returns & Exchanges regression tests:
// serial chips, replacement validation, real serial IDs, exchange non-empty guard.
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/sales/data/models/return_request_model.dart';
import 'package:mobile_app/features/sales/data/models/sale_record_model.dart';
import 'package:mobile_app/features/sales/data/providers/return_controller.dart';
import 'package:mobile_app/features/sales/data/repositories/sales_repository.dart';
import 'package:mobile_app/features/billing/data/models/customer_model.dart';

class _StubSalesRepo implements ISalesRepository {
  ReturnRequestModel? lastRequest;

  @override
  Future<SaleRecordModel> processReturn(ReturnRequestModel request) async {
    lastRequest = request;
    return _baseSale;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _baseSale = SaleRecordModel(
  id: 'ord_1',
  uiId: 'ORD-001',
  date: DateTime(2026, 11, 27),
  items: const [
    SaleItemModel(
      id: 'oi_1',
      productId: 'p1',
      name: 'Bluetooth Speaker',
      barcode: 'BTS001',
      quantity: 2,
      unitPrice: 1500,
      finalInclusive: 3000,
      taxableValue: 2542.37,
      gstRate: 18,
      gstAmount: 457.63,
      serialNumbers: ['SN-001', 'SN-002'],
      serialIds: {'SN-001': 'backend-id-001', 'SN-002': 'backend-id-002'},
    ),
    SaleItemModel(
      id: 'oi_2',
      productId: 'p2',
      name: 'USB Cable',
      barcode: 'USB01',
      quantity: 3,
      unitPrice: 100,
      finalInclusive: 300,
      taxableValue: 254.24,
      gstRate: 18,
    ),
  ],
  calculationInfos: const BillTotals(
    baseSubtotal: 3300,
    subtotal: 3300,
    productDiscountTotal: 0,
    lineDiscountTotal: 0,
    billDiscountTotal: 0,
    totalDiscountGiven: 0,
    totalTaxable: 2796.61,
    totalGst: 503.39,
    gross: 3300,
    roundOff: 0,
    payable: 3300,
    totalMrp: 3300,
    totalSavings: 0,
    totalQty: 5,
  ),
  paymentInfos: const {'CASH': 3300},
  customer: const CustomerModel(
    id: 'c1',
    name: 'Test Customer',
    phone: '9876543210',
  ),
);

void main() {
  group('ReturnWizardController Phase 2', () {
    late _StubSalesRepo repo;
    late ReturnWizardController controller;

    setUp(() {
      repo = _StubSalesRepo();
      controller = ReturnWizardController(repo, _baseSale);
    });

    tearDown(() {
      controller.dispose();
    });

    test('toggleItem auto-syncs serial IDs from original sale item', () {
      controller.toggleItem(_baseSale.items[0]);
      final sel = controller.state.selectedItems['oi_1']!;
      // Single serial auto-selected? No — qty=2, so only the first is selected
      // since availableForReturn=2 and serialNumbers.length != 1.
      expect(sel.returnQty, 1.0);
      // No auto-serial when multiple exist
      expect(sel.selectedSerials, isEmpty);
    });

    test('toggleSerial adds and removes serial with backend IDs', () {
      controller.toggleItem(_baseSale.items[0]);
      controller.toggleSerial('oi_1', 'SN-001');

      var sel = controller.state.selectedItems['oi_1']!;
      expect(sel.selectedSerials, ['SN-001']);
      expect(sel.selectedSerialIds['SN-001'], 'backend-id-001');

      controller.toggleSerial('oi_1', 'SN-001');
      sel = controller.state.selectedItems['oi_1']!;
      expect(sel.selectedSerials, isEmpty);
    });

    test('validateBeforeStep rejects when serial count != returnQty', () {
      controller.toggleItem(_baseSale.items[0]);
      // No serials selected but item has serial tracking
      final err = controller.validateBeforeStep(2);
      expect(err, isNotNull);
      expect(err, contains('serial'));
    });

    test('validateBeforeStep passes with correct serial count', () {
      controller.toggleItem(_baseSale.items[0]);
      controller.toggleSerial('oi_1', 'SN-001');
      final err = controller.validateBeforeStep(2);
      expect(err, isNull);
    });

    test('exchange mode rejects empty replacementItems', () {
      controller.setReturnMode(ReturnMode.exchange);
      controller.toggleItem(_baseSale.items[1]); // USB Cable, no serials
      final err = controller.validateBeforeStep(4);
      expect(err, isNotNull);
      expect(err, contains('replacement'));
    });

    test('exchange mode accepts non-empty replacementItems', () {
      controller.setReturnMode(ReturnMode.exchange);
      controller.toggleItem(_baseSale.items[1]);
      controller.addReplacementItem(const CartItemModel(
        id: 'rep_1',
        inventoryId: 'p3',
        name: 'HDMI Cable',
        code: 'HDMI01',
        price: 150,
        qty: 1,
        maxStock: 10,
        isStockTracked: true,
      ));
      final err = controller.validateBeforeStep(4);
      expect(err, isNull);
    });

    test('addReplacementItem rejects zero-stock replacement', () {
      controller.addReplacementItem(const CartItemModel(
        id: 'rep_oos',
        inventoryId: 'p_oos',
        name: 'OOS Replacement',
        code: 'OOS01',
        price: 100,
        maxStock: 0,
        isStockTracked: true,
      ));
      expect(controller.state.replacementItems, isEmpty);
      expect(controller.state.errorMessage, contains('out of stock'));
    });

    test('addReplacementItem rejects mismatched serial count', () {
      controller.addReplacementItem(const CartItemModel(
        id: 'rep_sn',
        inventoryId: 'p_sn',
        name: 'Serial Replacement',
        code: 'SR01',
        price: 500,
        qty: 2,
        maxStock: 5,
        isStockTracked: true,
        isSerialTracked: true,
        serialNumbers: ['SN-X'],
        serialIds: {'SN-X': 'real-id-x'},
      ));
      expect(controller.state.replacementItems, isEmpty);
      expect(controller.state.errorMessage, contains('serial'));
    });

    test('setNotes persists notes in state', () {
      controller.setNotes('Customer complaint - device overheating');
      expect(controller.state.notes, 'Customer complaint - device overheating');
    });

    test('submitReturn rejects synthetic serial ID starting with ser-', () async {
      controller.toggleItem(_baseSale.items[0]);
      controller.toggleSerial('oi_1', 'SN-001');
      // Manually override selectedSerialIds with a synthetic ID
      final sel = controller.state.selectedItems['oi_1']!;
      final tampered = sel.copyWith(
        selectedSerialIds: {'SN-001': 'ser-fake-id'},
      );
      controller.state = controller.state.copyWith(
        selectedItems: {'oi_1': tampered},
      );

      final result = await controller.submitReturn();
      expect(result, isNull);
      expect(controller.state.errorMessage, contains('backend serial'));
    });

    test('walk-in Store Credit settlement is blocked', () async {
      final walkInSale = SaleRecordModel(
        id: 'ord_walkin',
        uiId: 'ORD-WI',
        date: DateTime(2026, 11, 27),
        items: _baseSale.items,
        calculationInfos: _baseSale.calculationInfos,
        paymentInfos: _baseSale.paymentInfos,
        customer: null,
      );
      final walkInCtrl = ReturnWizardController(repo, walkInSale);
      addTearDown(walkInCtrl.dispose);

      walkInCtrl.toggleItem(walkInSale.items[1]);
      walkInCtrl.setSettlementPayment(PaymentMode.credit);

      final result = await walkInCtrl.submitReturn();
      expect(result, isNull);
      expect(walkInCtrl.state.errorMessage, contains('registered customer'));
    });
  });
}
