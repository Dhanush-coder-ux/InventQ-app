import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/customers/data/mappers/customer_dto_mapper.dart';
import 'package:mobile_app/features/customers/data/utils/customer_outstanding_calculator.dart';

void main() {
  group('CustomerDetail payment ledger parity', () {
    test(
      'ledgerEntryFromBackendJson preserves backend outstanding_amount / remaining_amount',
      () {
        final entry1 = CustomerDtoMapper.ledgerEntryFromBackendJson({
          'id': 'led-1',
          'customer_id': 'c-1',
          'order_id': 'ord-1',
          'invoice_no': 'ORD-2026-001',
          'entry_type': 'CLEAR_OUTSTANDING',
          'paid_amount': 500,
          'outstanding_amount': 350,
          'payment_method': 'UPI',
          'created_at': '2026-12-30T10:00:00Z',
        });

        final entry2 = CustomerDtoMapper.ledgerEntryFromBackendJson({
          'id': 'led-2',
          'customer_id': 'c-1',
          'order_id': 'ord-1',
          'invoice_no': 'ORD-2026-001',
          'entry_type': 'CLEAR_OUTSTANDING',
          'paid_amount': 200,
          'remaining_amount': 150,
          'payment_method': 'CASH',
          'created_at': '2026-12-30T11:00:00Z',
        });

        expect(entry1.invoiceOutstanding, 350.0);
        expect(entry2.invoiceOutstanding, 150.0);

        final rows = CustomerOutstandingCalculator.computeLedgerRows(
          customerOrders: const [],
          clearingHistory: [entry1, entry2],
        );

        expect(rows['led-1']?.invoiceOutstanding, 350.0);
        expect(rows['led-1']?.displayAmount, 500.0);
        expect(rows['led-2']?.invoiceOutstanding, 150.0);
        expect(rows['led-2']?.displayAmount, 200.0);
      },
    );

    test(
      'computeLedgerRows prefers explicit invoiceOutstanding over client subtraction',
      () {
        final entry = CustomerDtoMapper.ledgerEntryFromBackendJson({
          'id': 'led-3',
          'customer_id': 'c-1',
          'invoice_no': 'ORD-2026-999',
          'entry_type': 'CLEAR_OUTSTANDING',
          'paid_amount': 1000,
          'outstanding_amount': 420.50,
          'payment_method': 'BANK',
          'created_at': '2026-12-30T12:00:00Z',
        });

        final rows = CustomerOutstandingCalculator.computeLedgerRows(
          customerOrders: const [],
          clearingHistory: [entry],
        );

        expect(rows['led-3']?.invoiceOutstanding, 420.50);
        expect(rows['led-3']?.displayAmount, 1000.0);
      },
    );
  });
}
