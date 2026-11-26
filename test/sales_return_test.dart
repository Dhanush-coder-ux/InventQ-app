import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/features/sales/data/models/return_request_model.dart';
import 'package:mobile_app/features/sales/data/models/sales_filter_model.dart';
import 'package:mobile_app/features/sales/data/repositories/mock_sales_repository.dart';
import 'package:mobile_app/features/sales/data/providers/return_controller.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';

void main() {
  group('Sales Management & Return Processing Tests', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('Retrieves pre-seeded sales list and KPI metrics', () async {
      final repo = container.read(mockSalesRepositoryProvider);
      final sales = await repo.getSales();
      expect(sales.length, greaterThanOrEqualTo(4));

      final kpis = await repo.getSalesKpis();
      expect(kpis['total_revenue'], greaterThan(0.0));
      expect(kpis['offline_orders'], greaterThan(0));
      expect(kpis['online_orders'], greaterThan(0));
    });

    test('Filters sales list by origin and status', () async {
      final repo = container.read(mockSalesRepositoryProvider);

      final onlineSales = await repo.getSales(
        filters: const SalesFilterModel(origin: 'ONLINE'),
      );
      expect(onlineSales.every((s) => s.origin == 'ONLINE'), isTrue);

      final offlineSales = await repo.getSales(
        filters: const SalesFilterModel(origin: 'OFFLINE'),
      );
      expect(offlineSales.every((s) => s.origin == 'OFFLINE'), isTrue);
    });

    test('Process return generates refund record and updates item status', () async {
      final repo = container.read(mockSalesRepositoryProvider);
      final sales = await repo.getSales();
      final sale = sales.firstWhere((s) => s.uiId == 'ORD-2026-1001');

      final returnItem = sale.items.first; // Tata Salt 2 pkts

      final req = ReturnRequestModel(
        orderId: sale.id,
        mode: ReturnMode.refund,
        items: [
          ReturnItemSelection(
            itemId: returnItem.id,
            productId: returnItem.productId,
            returnQty: 1.0,
            unit: returnItem.unit,
            reason: ReturnReason.damaged,
          ),
        ],
        settlementPayments: const [
          PaymentSplitModel(mode: PaymentMode.cash, amount: 28.0),
        ],
      );

      final updated = await repo.processReturn(req);
      expect(updated.returns.length, 1);
      expect(updated.returns.first.amount, 28.0);
      expect(updated.returns.first.mode, 'refund');

      final updatedItem = updated.items.firstWhere((i) => i.id == returnItem.id);
      expect(updatedItem.returnedQuantity, 1.0);
      expect(updatedItem.availableForReturn, 1.0); // 1 left
    });

    test('ReturnWizardController correctly computes total refund value', () async {
      final repo = container.read(mockSalesRepositoryProvider);
      final sales = await repo.getSales();
      final sale = sales.firstWhere((s) => s.uiId == 'ORD-2026-1001');

      final wizardNotifier = container.read(returnWizardProvider(sale).notifier);
      final item = sale.items.first;

      wizardNotifier.toggleItem(item);
      final state = container.read(returnWizardProvider(sale));

      expect(state.selectedItems.containsKey(item.id), isTrue);
      expect(state.totalReturnValue, 28.0);
      expect(state.netDifference, -28.0); // Shop refunds 28
    });
  });
}
