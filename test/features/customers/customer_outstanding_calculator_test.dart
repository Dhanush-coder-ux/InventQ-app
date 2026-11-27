import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/models/customer_model.dart' as billing;
import 'package:mobile_app/features/customers/data/adapters/customer_adapter.dart';
import 'package:mobile_app/features/customers/data/models/customer_ledger_model.dart';
import 'package:mobile_app/features/customers/data/models/customer_model.dart';
import 'package:mobile_app/features/customers/data/repositories/customer_repository.dart';
import 'package:mobile_app/features/customers/data/utils/customer_outstanding_calculator.dart';
import 'package:mobile_app/features/sales/data/models/sale_record_model.dart';

void main() {
  group('CustomerModel & Normalization', () {
    test('normalizes empty and whitespace-only email/phone/gst to null', () {
      final c = CustomerModel(
        id: 'c-1',
        name: 'Test User',
        email: '   ',
        phone: '',
        gstNumber: ' ',
      );
      expect(c.email, isNull);
      expect(c.phone, isNull);
      expect(c.gstNumber, isNull);
    });

    test('parses React-shaped JSON with nested address, credit, gst, and custom fields', () {
      final c = CustomerModel.fromJson({
        'id': 'c-json-1',
        'ui_id': 'CUST-501',
        'name': 'Acme Corp',
        'contact_infos': {'email': '  ', 'mobile_number': '9876543210'},
        'location_infos': {
          'full_address': '100 Anna Salai',
          'city': 'Chennai',
          'state': 'Tamil Nadu',
          'country': 'India',
          'zipcode': '600002',
        },
        'datas': {
          'gst_number': '33AABCA1234D1Z5',
          'customer_type': 'Wholesale',
        },
        'credit_infos': {'enabled': true, 'limit': 50000, 'terms': '7_DAYS'},
        'outstanding_infos': {'amount': 12500},
        'custom_fields': [
          {'field_id': 'cf-1', 'value': 'Gold'}
        ],
      });

      expect(c.uiId, 'CUST-501');
      expect(c.email, isNull);
      expect(c.phone, '9876543210');
      expect(c.gstNumber, '33AABCA1234D1Z5');
      expect(c.customerType, 'Wholesale');
      expect(c.address.city, 'Chennai');
      expect(c.address.zipcode, '600002');
      expect(c.creditInfo.enabled, isTrue);
      expect(c.creditInfo.limit, 50000.0);
      expect(c.outstanding, 12500.0);
      expect(c.availableCredit, 37500.0);
      expect(c.customFields.length, 1);
      expect(c.customFields.first.value, 'Gold');
    });

    test('CustomerAdapter safely converts between full and billing CustomerModel', () {
      final full = CustomerModel(
        id: 'cust-101',
        uiId: 'CUST-101',
        name: 'Rahul Sharma',
        phone: '9876543210',
        email: 'rahul@example.com',
        address: const CustomerAddress(fullAddress: '42 MG Road', city: 'Bengaluru'),
        creditInfo: const CreditInfo(enabled: true, limit: 25000.0),
        outstanding: 4500.0,
        totalSpent: 48900.0,
      );

      final legacy = CustomerAdapter.toBillingModel(full);
      expect(legacy, isA<billing.CustomerModel>());
      expect(legacy.id, 'cust-101');
      expect(legacy.creditLimit, 25000.0);
      expect(legacy.availableCredit, 20500.0);

      final roundTrip = CustomerAdapter.fromBillingModel(legacy);
      expect(roundTrip.id, 'cust-101');
      expect(roundTrip.creditInfo.enabled, isTrue);
      expect(roundTrip.creditInfo.limit, 25000.0);
    });
  });

  group('CustomerOutstandingCalculator (React Port)', () {
    test('computes order outstanding accounting for initial credit, cleared payments, and refunds', () {
      final order = SaleRecordModel(
        id: 'ord-1',
        uiId: 'ORD-2026-2001',
        date: DateTime(2026, 11, 1),
        status: 'Completed',
        origin: 'OFFLINE',
        billingType: 'INVOICE',
        customer: billing.CustomerModel.walkIn(),
        items: const [],
        calculationInfos: const BillTotals(
          baseSubtotal: 10000,
          subtotal: 10000,
          productDiscountTotal: 0,
          lineDiscountTotal: 0,
          billDiscountTotal: 0,
          totalDiscountGiven: 0,
          totalTaxable: 10000,
          totalGst: 0,
          gross: 10000,
          roundOff: 0,
          payable: 10000,
          totalMrp: 10000,
          totalSavings: 0,
          totalQty: 1,
        ),
        paymentInfos: const {'CASH': 2000, 'ON_CREDIT': 8000},
      );

      final history = [
        CustomerLedgerEntry(
          id: 'l-1',
          customerId: 'c-1',
          type: 'INCREMENT',
          invoiceNo: 'ORD-2026-2001',
          entityId: 'ord-1',
          totalAmount: 10000,
          paidAmount: 2000,
          outstandingBefore: 0,
          outstandingAfter: 8000,
          paymentMethod: 'ON_CREDIT',
          notes: 'Billed (On Credit) for order ORD-2026-2001',
          isInitial: true,
          createdAt: DateTime(2026, 11, 1),
        ),
        CustomerLedgerEntry(
          id: 'l-2',
          customerId: 'c-1',
          type: 'PAYMENT',
          invoiceNo: 'ORD-2026-2001',
          entityId: 'ord-1',
          clearedAmount: 3000,
          outstandingBefore: 8000,
          outstandingAfter: 5000,
          paymentMethod: 'UPI',
          notes: 'Collected ₹3000.00 via UPI for order ORD-2026-2001',
          createdAt: DateTime(2026, 11, 5),
        ),
      ];

      final due = CustomerOutstandingCalculator.computeOrderOutstanding(
        order: order,
        clearingHistory: history,
        customerMaxOutstanding: 5000,
      );
      expect(due, 5000.0);

      final rows = CustomerOutstandingCalculator.computeLedgerRows(
        customerOrders: [order],
        clearingHistory: history,
      );
      expect(rows['l-1']?.displayAmount, 2000.0);
      expect(rows['l-1']?.invoiceOutstanding, 8000.0);
      expect(rows['l-2']?.displayAmount, 3000.0);
      expect(rows['l-2']?.invoiceOutstanding, 5000.0);
    });

    test('computes order outstanding accurately for exchange replacement values on credit and cash orders', () {
      // Credit order ₹1000 ON_CREDIT, returned ₹400 item for ₹600 replacement; ₹200 diff paid in CASH
      final creditOrderWithCashDiffExchange = SaleRecordModel(
        id: 'ord-ex-1',
        uiId: 'ORD-EX-1',
        date: DateTime(2026, 11, 10),
        status: 'Completed',
        origin: 'OFFLINE',
        billingType: 'INVOICE',
        customer: billing.CustomerModel.walkIn(),
        items: const [],
        calculationInfos: const BillTotals(
          baseSubtotal: 1000,
          subtotal: 1000,
          productDiscountTotal: 0,
          lineDiscountTotal: 0,
          billDiscountTotal: 0,
          totalDiscountGiven: 0,
          totalTaxable: 1000,
          totalGst: 0,
          gross: 1000,
          roundOff: 0,
          payable: 1000,
          totalMrp: 1000,
          totalSavings: 0,
          totalQty: 1,
        ),
        paymentInfos: const {'ON_CREDIT': 1000},
        returns: [
          SaleReturnRecordModel(
            id: 'ex-1',
            returnUiId: 'EX-1',
            date: DateTime(2026, 11, 11),
            mode: 'exchange',
            amount: 400,
            replacementAmount: 600,
            creditAddedAmount: 0,
            nonCreditPaidAmount: 200,
            paymentMode: 'CASH',
            reason: 'Upgrade',
            returnedItemNames: const ['Old Item'],
          ),
        ],
      );

      // Original ₹1000 credit stays due (extra ₹200 diff settled in cash)
      expect(
        CustomerOutstandingCalculator.computeOrderOutstanding(
          order: creditOrderWithCashDiffExchange,
          clearingHistory: const [],
        ),
        1000.0,
      );

      // Cash order ₹1000 CASH, returned ₹400 for ₹600 replacement paid in CASH => 0 due
      final cashOrderWithCashDiffExchange = SaleRecordModel(
        id: 'ord-ex-2',
        uiId: 'ORD-EX-2',
        date: DateTime(2026, 11, 10),
        status: 'Completed',
        origin: 'OFFLINE',
        billingType: 'BILL',
        customer: billing.CustomerModel.walkIn(),
        items: const [],
        calculationInfos: creditOrderWithCashDiffExchange.calculationInfos,
        paymentInfos: const {'CASH': 1000},
        returns: creditOrderWithCashDiffExchange.returns,
      );

      expect(
        CustomerOutstandingCalculator.computeOrderOutstanding(
          order: cashOrderWithCashDiffExchange,
          clearingHistory: const [],
        ),
        0.0,
      );

      // Cash order with ₹200 upgrade diff added ON_CREDIT => ₹200 due
      final cashOrderWithCreditUpgrade = SaleRecordModel(
        id: 'ord-ex-3',
        uiId: 'ORD-EX-3',
        date: DateTime(2026, 11, 10),
        status: 'Completed',
        origin: 'OFFLINE',
        billingType: 'BILL',
        customer: billing.CustomerModel.walkIn(),
        items: const [],
        calculationInfos: creditOrderWithCashDiffExchange.calculationInfos,
        paymentInfos: const {'CASH': 1000},
        returns: [
          SaleReturnRecordModel(
            id: 'ex-2',
            returnUiId: 'EX-2',
            date: DateTime(2026, 11, 11),
            mode: 'exchange',
            amount: 400,
            replacementAmount: 600,
            creditAddedAmount: 200,
            nonCreditPaidAmount: 0,
            paymentMode: 'ON_CREDIT',
            reason: 'Upgrade on credit',
            returnedItemNames: const ['Old Item'],
          ),
        ],
      );

      expect(
        CustomerOutstandingCalculator.computeOrderOutstanding(
          order: cashOrderWithCreditUpgrade,
          clearingHistory: const [],
        ),
        200.0,
      );
    });
  });

  group('MockCustomerRepository Validation & Ledger', () {
    late ProviderContainer container;
    late ICustomerRepository repo;

    setUp(() {
      container = ProviderContainer();
      repo = container.read(customerRepositoryProvider);
    });

    tearDown(() => container.dispose());

    test('validates contact and credit rules on create', () async {
      expect(
        () => repo.createCustomer(CustomerModel(id: '', name: 'No Contact')),
        throwsArgumentError,
      );

      expect(
        () => repo.createCustomer(CustomerModel(
          id: '',
          name: 'Bad Credit',
          phone: '9876543210',
          creditInfo: const CreditInfo(enabled: true, limit: 0),
        )),
        throwsArgumentError,
      );
    });

    test('prevents overpayment and updates outstanding + ledger atomically', () async {
      final before = await repo.getCustomerById('cust-101');
      expect(before, isNotNull);
      final initialOutstanding = before!.outstanding; // 4500.0

      // Overpayment should throw ArgumentError
      expect(
        () => repo.recordPayment(PaymentCollectionRequest(
          customerId: 'cust-101',
          orderId: 'ord-uuid-0988',
          invoiceNo: 'ORD-2026-0988',
          amount: initialOutstanding + 100,
          paymentMethod: 'CASH',
        )),
        throwsArgumentError,
      );

      // Valid partial payment
      final updated = await repo.recordPayment(const PaymentCollectionRequest(
        customerId: 'cust-101',
        orderId: 'ord-uuid-0988',
        invoiceNo: 'ORD-2026-0988',
        amount: 1500.0,
        paymentMethod: 'UPI',
        notes: 'Part settlement',
      ));

      expect(updated.outstanding, initialOutstanding - 1500.0);

      final ledger = await repo.getClearingHistory('cust-101');
      expect(ledger.first.clearedAmount, 1500.0);
      expect(ledger.first.outstandingAfter, initialOutstanding - 1500.0);
      expect(ledger.first.paymentMethod, 'UPI');
    });

    test('blocks deleting custom field definition that already has values', () async {
      expect(
        () => repo.deleteCustomFieldDefinition('cf-1'),
        throwsStateError,
      );
      // cf-3 has no values, so deletion succeeds
      await repo.deleteCustomFieldDefinition('cf-3');
      final defs = await repo.getCustomFieldDefinitions();
      expect(defs.any((d) => d.id == 'cf-3'), isFalse);
    });
  });
}
