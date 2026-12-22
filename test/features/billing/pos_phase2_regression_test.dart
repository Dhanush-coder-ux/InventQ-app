// Phase 2 POS regression tests: cart sync, zero-stock, serial integrity,
// sub-unit conversion, split payments.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/billing/data/models/customer_model.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/billing/data/providers/pos_controller.dart';
import 'package:mobile_app/features/billing/data/repositories/billing_repository.dart';
import 'package:mobile_app/features/billing/presentation/widgets/pos_cart_item_card.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';

class _StubBillingRepo implements IBillingRepository {
  final List<String> cancelledSessions = [];

  @override
  Future<String> initCartSession() async => 'stub-sess-1';

  @override
  Future<void> syncCartAdd({required String sessionId, required CartItemModel item}) async {}

  @override
  Future<void> syncCartRemove({required String sessionId, required CartItemModel item}) async {}

  @override
  Future<void> cancelCartSession(String sessionId) async {
    cancelledSessions.add(sessionId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('billing product row lets the cashier switch its configured unit', (
    tester,
  ) async {
    final item = CartItemModel(
      id: 'rice',
      inventoryId: 'rice',
      code: 'RICE',
      name: 'Rice',
      price: 100,
      qty: 1,
      unit: 'kg',
      baseUnit: 'kg',
      subUnits: const [ProductSubUnitModel(name: '500g', factor: 0.5)],
    );
    (String, double)? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosCartItemCard(
            item: item,
            onQtyChanged: (_) {},
            onDiscountChanged: (_, _) {},
            onRemove: () {},
            onUnitChanged: (unit, factor) => selected = (unit, factor),
          ),
        ),
      ),
    );
    expect(find.text('Unit'), findsOneWidget);
    expect(find.text('kg').hitTestable(), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('500g').hitTestable().last);
    await tester.pumpAndSettle();
    expect(selected, ('500g', 0.5));
  });

  group('POS Phase 2 Regression', () {
    late _StubBillingRepo repo;
    late PosController controller;

    setUp(() {
      repo = _StubBillingRepo();
      controller = PosController(repo, initialIncludeGst: true);
    });

    tearDown(() {
      controller.dispose();
    });

    group('Zero-stock guard', () {
      test('addItem rejects stock-tracked item with 0 stock', () {
        final item = CartItemModel(
          id: 'p1',
          inventoryId: 'p1',
          name: 'Empty Widget',
          code: 'EW001',
          price: 100.0,
          maxStock: 0,
          isStockTracked: true,
        );
        controller.addItem(item);
        expect(controller.state.items, isEmpty);
        expect(controller.state.errorMessage, contains('out of stock'));
      });

      test('addItem allows unbounded item when maxStock is null', () {
        final item = CartItemModel(
          id: 'p2',
          inventoryId: 'p2',
          name: 'Unbounded Stock Widget',
          code: 'USW01',
          price: 50.0,
          maxStock: null,
          isStockTracked: true,
        );
        controller.addItem(item);
        expect(controller.state.items, hasLength(1));
        expect(controller.state.errorMessage, isNull);
      });

      test('addItem accepts non-stock-tracked item with null maxStock', () {
        final item = CartItemModel(
          id: 'p3',
          inventoryId: 'p3',
          name: 'Service Item',
          code: 'SVC01',
          price: 200.0,
          maxStock: null,
          isStockTracked: false,
        );
        controller.addItem(item);
        expect(controller.state.items, hasLength(1));
        expect(controller.state.errorMessage, isNull);
      });
    });

    group('Serial count exact match', () {
      test('addItem rejects serial-tracked item when serial count != qty', () {
        final item = CartItemModel(
          id: 's1',
          inventoryId: 's1',
          name: 'Serial Phone',
          code: 'PH001',
          price: 10000.0,
          qty: 2,
          maxStock: 5,
          isStockTracked: true,
          isSerialTracked: true,
          serialNumbers: ['SN-A'],
          serialIds: {'SN-A': 'real-id-a'},
        );
        controller.addItem(item);
        expect(controller.state.items, isEmpty);
        expect(controller.state.errorMessage, contains('serial'));
      });

      test('addItem accepts when serial count == qty', () {
        final item = CartItemModel(
          id: 's2',
          inventoryId: 's2',
          name: 'Serial Phone OK',
          code: 'PH002',
          price: 10000.0,
          qty: 1,
          maxStock: 5,
          isStockTracked: true,
          isSerialTracked: true,
          serialNumbers: ['SN-B'],
          serialIds: {'SN-B': 'real-id-b'},
        );
        controller.addItem(item);
        expect(controller.state.items, hasLength(1));
        expect(controller.state.items.first.serialNumbers, ['SN-B']);
        expect(controller.state.items.first.serialIds['SN-B'], 'real-id-b');
      });
    });

    group('Split payments', () {
      test('nextAvailableSplitMode skips already-used modes', () {
        final posState = PosState(
          customer: CustomerModel.walkIn(),
          payments: const [
            PaymentSplitModel(mode: PaymentMode.cash, amount: 100),
            PaymentSplitModel(mode: PaymentMode.upi, amount: 200),
          ],
        );
        expect(posState.nextAvailableSplitMode, PaymentMode.card);
      });

      test('walk-in customer cannot use credit', () {
        final posState = PosState(
          customer: CustomerModel.walkIn(),
          payments: const [
            PaymentSplitModel(mode: PaymentMode.credit, amount: 100),
          ],
        );
        expect(posState.isCreditTenderValid, isFalse);
      });

      test('registered customer with sufficient credit is valid', () {
        final posState = PosState(
          customer: CustomerModel(
            id: 'c1',
            name: 'Test Customer',
            phone: '1234567890',
            creditLimit: 500,
            outstanding: 0,
          ),
          payments: const [
            PaymentSplitModel(mode: PaymentMode.credit, amount: 400),
          ],
        );
        expect(posState.isCreditTenderValid, isTrue);
      });

      test('registered customer exceeding credit limit is invalid', () {
        final posState = PosState(
          customer: CustomerModel(
            id: 'c2',
            name: 'Low Credit',
            phone: '0987654321',
            creditLimit: 200,
            outstanding: 150,
          ),
          payments: const [
            PaymentSplitModel(mode: PaymentMode.credit, amount: 100),
          ],
        );
        // Available credit = 200 - 150 = 50, tendered 100
        expect(posState.isCreditTenderValid, isFalse);
      });
    });

    group('Sub-unit conversion', () {
      test('updateItemUnit changes price and stock proportionally', () {
        final item = CartItemModel(
          id: 'su1',
          inventoryId: 'su1',
          name: 'Wire Roll',
          code: 'WR01',
          price: 1000.0,
          qty: 1,
          maxStock: 10,
          isStockTracked: true,
          unit: 'roll',
          baseUnit: 'roll',
          unitFactor: 1.0,
          basePrice: 1000.0,
          baseMaxStock: 10,
          subUnits: const [
            ProductSubUnitModel(name: 'meter', factor: 0.01),
          ],
        );
        controller.addItem(item);
        expect(controller.state.items, hasLength(1));

        controller.updateItemUnit('su1', 'meter', 0.01);
        final updated = controller.state.items[0];
        expect(updated.unit, 'meter');
        expect(updated.unitFactor, 0.01);
        // Price per meter = base 1000 * 0.01 = 10
        expect(updated.price, closeTo(10.0, 0.01));
        // Max stock in meters = floor(10 / 0.01) = 1000
        expect(updated.maxStock, closeTo(1000.0, 0.01));
      });
    });

    group('Session lifecycle', () {
      test('cancelCurrentSessionAndReset resets state', () async {
        final item = CartItemModel(
          id: 'ses1',
          inventoryId: 'ses1',
          name: 'Demo Product',
          code: 'DP01',
          price: 500.0,
          maxStock: 10,
          isStockTracked: true,
        );
        controller.addItem(item);
        expect(controller.state.items, hasLength(1));

        await controller.cancelCurrentSessionAndReset();
        expect(controller.state.items, isEmpty);
        expect(controller.state.customer.isWalkIn, isTrue);
      });
    });
  });
}
