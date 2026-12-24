import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../sales/data/repositories/mock_sales_repository.dart';
import '../models/custom_field.dart';
import '../models/customer_ledger_model.dart';
import '../models/customer_model.dart';
import '../utils/customer_outstanding_calculator.dart';
import 'api_customer_repository.dart';

abstract class ICustomerRepository {
  Future<List<CustomerModel>> getCustomers({
    String? query,
    CustomerFilter filter = CustomerFilter.all,
    DateTime? fromDate,
    DateTime? toDate,
  });

  Future<CustomerModel?> getCustomerById(String id);

  Future<CustomerModel> createCustomer(CustomerModel customer);

  Future<CustomerModel> updateCustomer(CustomerModel customer);

  Future<CustomerModel> setCustomerActive(String customerId, bool isActive);

  Future<void> deleteCustomer(String id);

  Future<void> bulkDeleteCustomers(List<String> ids);

  Future<int> bulkImportCustomers(List<Map<String, dynamic>> rows);

  Future<List<SaleRecordModel>> getCustomerOrders(String customerId);

  Future<List<CustomerLedgerEntry>> getClearingHistory(String customerId);

  Future<CustomerModel> recordPayment(PaymentCollectionRequest request);

  Future<void> recordCreditSale({
    required String customerId,
    required String orderId,
    required String invoiceNo,
    required double creditAmount,
    required double totalAmount,
    required double paidAmount,
    String? notes,
  });

  Future<List<CustomFieldDefinition>> getCustomFieldDefinitions();

  Future<CustomFieldDefinition> upsertCustomFieldDefinition(CustomFieldDefinition field);

  Future<void> deleteCustomFieldDefinition(String fieldId);

  Future<CustomerModel> upsertCustomFieldValues(
    String customerId,
    List<CustomFieldValue> values,
  );
}

class MockCustomerRepository implements ICustomerRepository {
  final Ref _ref;
  final List<CustomerModel> _customers = [];
  final List<CustomerLedgerEntry> _ledger = [];
  final List<CustomFieldDefinition> _fieldDefs = [];
  final _random = Random();

  String _genId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(9999)}';

  MockCustomerRepository(this._ref) {
    _seedCustomFields();
    _seedCustomers();
    _seedLedger();
  }

  void _seedCustomFields() {
    _fieldDefs.addAll([
      const CustomFieldDefinition(
        id: 'cf-1',
        fieldName: 'loyalty_tier',
        labelName: 'Loyalty Tier',
        type: CustomFieldType.text,
        required: false,
        visibleOnline: true,
        hasValues: true,
      ),
      const CustomFieldDefinition(
        id: 'cf-2',
        fieldName: 'gst_verified',
        labelName: 'GST Verified',
        type: CustomFieldType.boolean,
        required: false,
        visibleOnline: false,
        hasValues: true,
      ),
      const CustomFieldDefinition(
        id: 'cf-3',
        fieldName: 'preferred_delivery_slot',
        labelName: 'Preferred Delivery Slot',
        type: CustomFieldType.text,
        required: false,
        visibleOnline: true,
        hasValues: false,
      ),
    ]);
  }

  void _seedCustomers() {
    final now = DateTime.now();
    _customers.addAll([
      CustomerModel(
        id: 'cust-101',
        uiId: 'CUST-101',
        name: 'Rahul Sharma',
        phone: '9876543210',
        email: 'rahul.sharma@example.com',
        company: 'Sharma Enterprises',
        customerType: 'Wholesale',
        gstNumber: '27AABCS1429B1Z1',
        address: const CustomerAddress(
          fullAddress: '42 MG Road, Indiranagar',
          city: 'Bengaluru',
          state: 'Karnataka',
          country: 'India',
          zipcode: '560038',
        ),
        creditInfo: const CreditInfo(
          enabled: true,
          limit: 25000.0,
          terms: '7_DAYS',
          notes: 'Regular wholesale buyer, settles weekly via UPI.',
        ),
        outstanding: 4500.0,
        totalSpent: 48900.0,
        createdAt: now.subtract(const Duration(days: 120)),
        customFields: const [
          CustomFieldValue(fieldId: 'cf-1', label: 'Loyalty Tier', value: 'Gold'),
          CustomFieldValue(fieldId: 'cf-2', label: 'GST Verified', value: 'true'),
        ],
      ),
      CustomerModel(
        id: 'cust-102',
        uiId: 'CUST-102',
        name: 'Priya Patel',
        phone: '9845012345',
        email: 'priya.patel@example.com',
        customerType: 'Normal',
        address: const CustomerAddress(
          fullAddress: '18 Residency Road, Ashok Nagar',
          city: 'Bengaluru',
          state: 'Karnataka',
          country: 'India',
          zipcode: '560025',
        ),
        creditInfo: const CreditInfo(
          enabled: true,
          limit: 10000.0,
          terms: '7_DAYS',
          notes: 'Near credit limit — remind before next credit sale.',
        ),
        outstanding: 9800.0,
        totalSpent: 31200.0,
        createdAt: now.subtract(const Duration(days: 90)),
        customFields: const [
          CustomFieldValue(fieldId: 'cf-1', label: 'Loyalty Tier', value: 'Silver'),
        ],
      ),
      CustomerModel(
        id: 'cust-103',
        uiId: 'CUST-103',
        name: 'Vikram Singh',
        phone: '9711223344',
        email: 'vikram.singh@example.com',
        company: 'Singh & Sons Logistics',
        customerType: 'VIP',
        gstNumber: '07AAACS5521K1Z8',
        address: const CustomerAddress(
          fullAddress: 'Plot 7, Sector 18',
          city: 'Gurugram',
          state: 'Haryana',
          country: 'India',
          zipcode: '122015',
        ),
        creditInfo: const CreditInfo(
          enabled: true,
          limit: 50000.0,
          terms: '7_DAYS',
        ),
        outstanding: 0.0,
        totalSpent: 86400.0,
        createdAt: now.subtract(const Duration(days: 180)),
        customFields: const [
          CustomFieldValue(fieldId: 'cf-1', label: 'Loyalty Tier', value: 'Platinum'),
          CustomFieldValue(fieldId: 'cf-2', label: 'GST Verified', value: 'true'),
        ],
      ),
      CustomerModel(
        id: 'cust-104',
        uiId: 'CUST-104',
        name: 'Ananya Roy',
        phone: '9123456789',
        email: 'ananya.roy@example.com',
        customerType: 'Normal',
        address: const CustomerAddress(
          fullAddress: '204 Park Street',
          city: 'Kolkata',
          state: 'West Bengal',
          country: 'India',
          zipcode: '700017',
        ),
        creditInfo: const CreditInfo(
          enabled: true,
          limit: 5000.0,
          terms: '7_DAYS',
        ),
        outstanding: 1500.0,
        totalSpent: 14200.0,
        createdAt: now.subtract(const Duration(days: 45)),
      ),
      CustomerModel(
        id: 'cust-105',
        uiId: 'CUST-105',
        name: 'Acme Traders Pvt Ltd',
        phone: '9820112233',
        email: 'accounts@acmetraders.in',
        company: 'Acme Traders Pvt Ltd',
        customerType: 'Wholesale',
        gstNumber: '27AADCA9912M1Z4',
        address: const CustomerAddress(
          fullAddress: 'Suite 301, Nariman Point',
          city: 'Mumbai',
          state: 'Maharashtra',
          country: 'India',
          zipcode: '400021',
        ),
        creditInfo: const CreditInfo(
          enabled: true,
          limit: 100000.0,
          terms: '7_DAYS',
          notes: 'GST B2B billing required on all invoices.',
        ),
        outstanding: 15000.0,
        totalSpent: 142500.0,
        createdAt: now.subtract(const Duration(days: 200)),
        customFields: const [
          CustomFieldValue(fieldId: 'cf-2', label: 'GST Verified', value: 'true'),
        ],
      ),
      CustomerModel(
        id: 'cust-106',
        uiId: 'CUST-106',
        name: 'Sunil Verma',
        phone: '9448123456',
        email: null,
        customerType: 'Normal',
        address: const CustomerAddress(
          fullAddress: '12 Jayanagar 4th Block',
          city: 'Bengaluru',
          state: 'Karnataka',
          country: 'India',
          zipcode: '560011',
        ),
        creditInfo: const CreditInfo(enabled: true, limit: 15000.0, terms: '7_DAYS'),
        outstanding: 3200.0,
        totalSpent: 22400.0,
        createdAt: now.subtract(const Duration(days: 60)),
      ),
      CustomerModel(
        id: 'cust-107',
        uiId: 'CUST-107',
        name: 'Meera Nair',
        phone: null,
        email: 'meera.nair@example.com',
        customerType: 'Normal',
        address: const CustomerAddress(
          fullAddress: '88 Marine Drive',
          city: 'Kochi',
          state: 'Kerala',
          country: 'India',
          zipcode: '682031',
        ),
        creditInfo: const CreditInfo(enabled: false, limit: 0.0, terms: '7_DAYS'),
        outstanding: 0.0,
        totalSpent: 8750.0,
        createdAt: now.subtract(const Duration(days: 30)),
      ),
      CustomerModel(
        id: 'cust-108',
        uiId: 'CUST-108',
        name: 'Arjun Reddy',
        phone: '9988776655',
        email: 'arjun.reddy@example.com',
        customerType: 'Normal',
        address: const CustomerAddress(
          fullAddress: 'Banjara Hills Road No. 12',
          city: 'Hyderabad',
          state: 'Telangana',
          country: 'India',
          zipcode: '500034',
        ),
        creditInfo: const CreditInfo(enabled: true, limit: 20000.0, terms: '7_DAYS'),
        outstanding: 0.0,
        totalSpent: 19600.0,
        createdAt: now.subtract(const Duration(days: 75)),
      ),
      CustomerModel(
        id: 'cust-109',
        uiId: 'CUST-109',
        name: 'Kavita Joshi',
        phone: '9765432109',
        email: 'kavita.joshi@example.com',
        customerType: 'Normal',
        creditInfo: const CreditInfo(enabled: false, limit: 0.0, terms: '7_DAYS'),
        outstanding: 0.0,
        totalSpent: 4120.0,
        createdAt: now.subtract(const Duration(days: 15)),
      ),
      CustomerModel(
        id: 'cust-110',
        uiId: 'CUST-110',
        name: 'Metro Mart B2B',
        phone: '9811998877',
        email: 'procurement@metromart.co.in',
        company: 'Metro Mart Retail LLP',
        customerType: 'Wholesale',
        gstNumber: '29AABFM4410R1Z2',
        address: const CustomerAddress(
          fullAddress: 'Electronic City Phase 1',
          city: 'Bengaluru',
          state: 'Karnataka',
          country: 'India',
          zipcode: '560100',
        ),
        creditInfo: const CreditInfo(enabled: true, limit: 75000.0, terms: '7_DAYS'),
        outstanding: 6400.0,
        totalSpent: 95000.0,
        createdAt: now.subtract(const Duration(days: 140)),
      ),
    ]);
  }

  void _seedLedger() {
    final now = DateTime.now();
    _ledger.addAll([
      CustomerLedgerEntry(
        id: 'led-101-1',
        customerId: 'cust-101',
        type: 'INCREMENT',
        invoiceNo: 'ORD-2026-0988',
        entityId: 'ord-uuid-0988',
        totalAmount: 6500.0,
        paidAmount: 0.0,
        invoiceOutstanding: 6500.0,
        outstandingBefore: 0.0,
        outstandingAfter: 6500.0,
        paymentMethod: 'ON_CREDIT',
        paymentInfos: const [LedgerPaymentInfo(method: 'ON_CREDIT', amount: 6500.0)],
        notes: 'Billed (On Credit) for order ORD-2026-0988',
        isInitial: true,
        createdAt: now.subtract(const Duration(days: 10)),
      ),
      CustomerLedgerEntry(
        id: 'led-101-2',
        customerId: 'cust-101',
        type: 'PAYMENT',
        invoiceNo: 'ORD-2026-0988',
        entityId: 'ord-uuid-0988',
        clearedAmount: 2000.0,
        paidAmount: 2000.0,
        outstandingBefore: 6500.0,
        outstandingAfter: 4500.0,
        paymentMethod: 'UPI',
        paymentInfos: const [LedgerPaymentInfo(method: 'UPI', amount: 2000.0)],
        notes: 'Collected ₹2000.00 via UPI for order ORD-2026-0988',
        createdAt: now.subtract(const Duration(days: 4)),
      ),
      CustomerLedgerEntry(
        id: 'led-102-1',
        customerId: 'cust-102',
        type: 'INCREMENT',
        invoiceNo: 'ORD-2026-0992',
        entityId: 'ord-uuid-0992',
        totalAmount: 9800.0,
        paidAmount: 0.0,
        invoiceOutstanding: 9800.0,
        outstandingBefore: 0.0,
        outstandingAfter: 9800.0,
        paymentMethod: 'ON_CREDIT',
        paymentInfos: const [LedgerPaymentInfo(method: 'ON_CREDIT', amount: 9800.0)],
        notes: 'Billed (On Credit) for order ORD-2026-0992',
        isInitial: true,
        createdAt: now.subtract(const Duration(days: 6)),
      ),
      CustomerLedgerEntry(
        id: 'led-104-1',
        customerId: 'cust-104',
        type: 'INCREMENT',
        invoiceNo: 'ORD-2026-0995',
        entityId: 'ord-uuid-0995',
        totalAmount: 2500.0,
        paidAmount: 1000.0,
        invoiceOutstanding: 1500.0,
        outstandingBefore: 0.0,
        outstandingAfter: 1500.0,
        paymentMethod: 'ON_CREDIT',
        paymentInfos: const [
          LedgerPaymentInfo(method: 'CASH', amount: 1000.0),
          LedgerPaymentInfo(method: 'ON_CREDIT', amount: 1500.0),
        ],
        notes: 'Billed (On Credit) for order ORD-2026-0995',
        isInitial: true,
        createdAt: now.subtract(const Duration(days: 3)),
      ),
    ]);
  }

  @override
  Future<List<CustomerModel>> getCustomers({
    String? query,
    CustomerFilter filter = CustomerFilter.all,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    await Future.delayed(const Duration(milliseconds: 25));
    Iterable<CustomerModel> list = _customers.where((c) => !c.isWalkIn);

    switch (filter) {
      case CustomerFilter.all:
        break;
      case CustomerFilter.active:
        list = list.where((c) => c.isActive);
        break;
      case CustomerFilter.outstanding:
        list = list.where((c) => c.hasOutstanding);
        break;
      case CustomerFilter.cleared:
        list = list.where((c) => !c.hasOutstanding);
        break;
      case CustomerFilter.creditEnabled:
        list = list.where((c) => c.creditInfo.enabled);
        break;
    }

    if (fromDate != null) {
      final start = DateTime(fromDate.year, fromDate.month, fromDate.day);
      list = list.where(
        (c) => c.createdAt != null && !c.createdAt!.isBefore(start),
      );
    }
    if (toDate != null) {
      final end = DateTime(toDate.year, toDate.month, toDate.day, 23, 59, 59);
      list = list.where(
        (c) => c.createdAt != null && !c.createdAt!.isAfter(end),
      );
    }

    if (query != null && query.trim().isNotEmpty) {
      final q = query.trim().toLowerCase();
      list = list.where((c) =>
          c.name.toLowerCase().contains(q) ||
          (c.phone?.toLowerCase().contains(q) ?? false) ||
          (c.email?.toLowerCase().contains(q) ?? false) ||
          c.uiId.toLowerCase().contains(q) ||
          (c.gstNumber?.toLowerCase().contains(q) ?? false));
    }

    return list.toList();
  }

  @override
  Future<CustomerModel?> getCustomerById(String id) async {
    await Future.delayed(const Duration(milliseconds: 15));
    try {
      return _customers.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  void _validateCustomer(CustomerModel customer) {
    if (customer.name.trim().isEmpty) {
      throw ArgumentError('Customer name is required');
    }
    final hasPhone = customer.phone != null && customer.phone!.isNotEmpty;
    final hasEmail = customer.email != null && customer.email!.isNotEmpty;
    if (!hasPhone && !hasEmail) {
      throw ArgumentError('At least one of mobile number or email is required');
    }
    if (hasPhone && !RegExp(r'^\+?[0-9\s\-]{10,15}$').hasMatch(customer.phone!)) {
      throw ArgumentError('Enter a valid mobile number (at least 10 digits)');
    }
    if (hasEmail && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(customer.email!)) {
      throw ArgumentError('Enter a valid email address');
    }
    if (customer.creditInfo.enabled && customer.creditInfo.limit <= 0) {
      throw ArgumentError('Credit limit must be greater than 0 when credit is enabled');
    }
  }

  @override
  Future<CustomerModel> createCustomer(CustomerModel customer) async {
    await Future.delayed(const Duration(milliseconds: 30));
    _validateCustomer(customer);

    final nextNum = 100 + _customers.length + 1;
    final created = customer.copyWith(
      id: customer.id.isEmpty ? _genId('cust') : customer.id,
      uiId: customer.uiId.isEmpty ? 'CUST-$nextNum' : customer.uiId,
      createdAt: customer.createdAt ?? DateTime.now(),
    );
    _customers.insert(0, created);
    return created;
  }

  @override
  Future<CustomerModel> updateCustomer(CustomerModel customer) async {
    await Future.delayed(const Duration(milliseconds: 30));
    _validateCustomer(customer);

    final idx = _customers.indexWhere((c) => c.id == customer.id);
    if (idx == -1) {
      throw StateError('Customer not found: ${customer.id}');
    }
    _customers[idx] = customer;
    return customer;
  }

  @override
  Future<CustomerModel> setCustomerActive(String customerId, bool isActive) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final idx = _customers.indexWhere((c) => c.id == customerId);
    if (idx == -1) throw StateError('Customer not found');
    final updated = _customers[idx].copyWith(isActive: isActive);
    _customers[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteCustomer(String id) async {
    await Future.delayed(const Duration(milliseconds: 25));
    final idx = _customers.indexWhere((c) => c.id == id);
    if (idx == -1) {
      throw StateError('Customer not found: $id');
    }
    _customers.removeAt(idx);
  }

  @override
  Future<void> bulkDeleteCustomers(List<String> ids) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final idSet = ids.toSet();
    final blocked = _customers
        .where((c) => idSet.contains(c.id) && c.hasOutstanding)
        .toList();
    if (blocked.isNotEmpty) {
      throw StateError(
        'Cannot delete ${blocked.length} customer(s) with outstanding balances.',
      );
    }
    _customers.removeWhere((c) => idSet.contains(c.id));
  }

  @override
  Future<int> bulkImportCustomers(List<Map<String, dynamic>> rows) async {
    await Future.delayed(const Duration(milliseconds: 40));
    int count = 0;
    for (final row in rows) {
      final name = '${row['name'] ?? row['Name'] ?? ''}'.trim();
      final phone = normalizeOptionalString(
        '${row['mobile_number'] ?? row['phone'] ?? row['Mobile'] ?? row['Phone'] ?? ''}',
      );
      final email = normalizeOptionalString(
        '${row['email'] ?? row['Email'] ?? ''}',
      );
      if (name.isEmpty || (phone == null && email == null)) continue;
      final limit =
          double.tryParse('${row['credit_limit'] ?? row['Credit Limit'] ?? 0}') ??
              0.0;
      await createCustomer(
        CustomerModel(
          id: '',
          uiId: '',
          name: name,
          phone: phone,
          email: email,
          company: normalizeOptionalString(
            '${row['company'] ?? row['Company'] ?? ''}',
          ),
          gstNumber: normalizeOptionalString(
            '${row['gst_number'] ?? row['GST Number'] ?? ''}',
          ),
          address: CustomerAddress(
            fullAddress: '${row['address'] ?? row['Address'] ?? ''}'.trim(),
            city: '${row['city'] ?? row['City'] ?? ''}'.trim(),
            state: '${row['state'] ?? row['State'] ?? ''}'.trim(),
            zipcode: '${row['zipcode'] ?? row['Pincode'] ?? ''}'.trim(),
          ),
          creditInfo: CreditInfo(
            enabled: limit > 0,
            limit: limit,
          ),
        ),
      );
      count++;
    }
    return count;
  }

  @override
  Future<List<SaleRecordModel>> getCustomerOrders(String customerId) async {
    final salesRepo = _ref.read(mockSalesRepositoryProvider);
    final allSales = await salesRepo.getSales();
    return allSales.where((s) => s.customer?.id == customerId).toList();
  }

  @override
  Future<List<CustomerLedgerEntry>> getClearingHistory(String customerId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final entries = _ledger.where((e) => e.customerId == customerId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  @override
  Future<CustomerModel> recordPayment(PaymentCollectionRequest request) async {
    await Future.delayed(const Duration(milliseconds: 35));
    final idx = _customers.indexWhere((c) => c.id == request.customerId);
    if (idx == -1) {
      throw StateError('Customer not found');
    }
    final customer = _customers[idx];

    if (request.amount.isNaN || request.amount <= 0) {
      throw ArgumentError('Please enter a valid payment amount');
    }

    final maxOutstanding = CustomerOutstandingCalculator.round2(customer.outstanding);
    if (maxOutstanding <= 0) {
      throw ArgumentError('Customer has no outstanding balance to clear');
    }

    // Check order-level outstanding cap when an order is specified
    double maxAllowed = maxOutstanding;
    if (request.orderId.isNotEmpty) {
      final orders = await getCustomerOrders(customer.id);
      final matching = orders.where(
        (o) => o.id == request.orderId || o.uiId == request.invoiceNo,
      );
      if (matching.isNotEmpty) {
        final history = _ledger.where((e) => e.customerId == customer.id).toList();
        final orderDue = CustomerOutstandingCalculator.computeOrderOutstanding(
          order: matching.first,
          clearingHistory: history,
          customerMaxOutstanding: maxOutstanding,
        );
        if (orderDue > 0) {
          maxAllowed = CustomerOutstandingCalculator.round2(min(orderDue, maxOutstanding));
        }
      }
    }

    final amount = CustomerOutstandingCalculator.round2(request.amount);
    if (amount > maxAllowed) {
      throw ArgumentError(
        'Payment amount cannot exceed outstanding balance of ₹${maxAllowed.toStringAsFixed(2)}',
      );
    }

    final newOutstanding = CustomerOutstandingCalculator.round2(
      max(0.0, customer.outstanding - amount),
    );

    final updatedCustomer = customer.copyWith(outstanding: newOutstanding);
    _customers[idx] = updatedCustomer;

    final autoNotes =
        'Collected ₹${amount.toStringAsFixed(2)} via ${request.paymentMethod} for order ${request.invoiceNo}';
    final finalNotes = (request.notes != null && request.notes!.trim().isNotEmpty)
        ? '$autoNotes - ${request.notes!.trim()}'
        : autoNotes;

    _ledger.add(
      CustomerLedgerEntry(
        id: _genId('led'),
        customerId: customer.id,
        type: 'PAYMENT',
        invoiceNo: request.invoiceNo,
        entityId: request.orderId,
        clearedAmount: amount,
        paidAmount: amount,
        outstandingBefore: customer.outstanding,
        outstandingAfter: newOutstanding,
        paymentMethod: request.paymentMethod,
        paymentInfos: [
          LedgerPaymentInfo(method: request.paymentMethod, amount: amount),
        ],
        notes: finalNotes,
        createdAt: DateTime.now(),
      ),
    );

    return updatedCustomer;
  }

  @override
  Future<void> recordCreditSale({
    required String customerId,
    required String orderId,
    required String invoiceNo,
    required double creditAmount,
    required double totalAmount,
    required double paidAmount,
    String? notes,
  }) async {
    final idx = _customers.indexWhere((c) => c.id == customerId);
    if (idx == -1) return;

    final customer = _customers[idx];
    final before = customer.outstanding;
    final after = CustomerOutstandingCalculator.round2(before + creditAmount);

    _customers[idx] = customer.copyWith(
      outstanding: after,
      totalSpent: CustomerOutstandingCalculator.round2(customer.totalSpent + totalAmount),
    );

    _ledger.add(
      CustomerLedgerEntry(
        id: _genId('led'),
        customerId: customerId,
        type: 'INCREMENT',
        invoiceNo: invoiceNo,
        entityId: orderId,
        totalAmount: totalAmount,
        paidAmount: paidAmount,
        invoiceOutstanding: creditAmount,
        outstandingBefore: before,
        outstandingAfter: after,
        paymentMethod: 'ON_CREDIT',
        paymentInfos: [
          if (paidAmount > 0) LedgerPaymentInfo(method: 'PAID', amount: paidAmount),
          LedgerPaymentInfo(method: 'ON_CREDIT', amount: creditAmount),
        ],
        notes: notes ?? 'Billed (On Credit) for order $invoiceNo',
        isInitial: true,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<List<CustomFieldDefinition>> getCustomFieldDefinitions() async {
    await Future.delayed(const Duration(milliseconds: 10));
    return List.unmodifiable(_fieldDefs);
  }

  @override
  Future<CustomFieldDefinition> upsertCustomFieldDefinition(CustomFieldDefinition field) async {
    await Future.delayed(const Duration(milliseconds: 20));
    if (field.labelName.trim().isEmpty) {
      throw ArgumentError('Label Name is required');
    }
    final idx = _fieldDefs.indexWhere((f) => f.id == field.id);
    if (idx != -1) {
      _fieldDefs[idx] = field;
      return field;
    }
    final created = field.copyWith(
      id: field.id.isEmpty ? _genId('cf') : field.id,
      fieldName: field.fieldName.isEmpty
          ? field.labelName.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_')
          : field.fieldName,
    );
    _fieldDefs.add(created);
    return created;
  }

  @override
  Future<void> deleteCustomFieldDefinition(String fieldId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final idx = _fieldDefs.indexWhere((f) => f.id == fieldId);
    if (idx == -1) return;
    if (_fieldDefs[idx].hasValues) {
      throw StateError(
        'Cannot delete "${_fieldDefs[idx].labelName}" because it already contains saved values.',
      );
    }
    _fieldDefs.removeAt(idx);
  }

  @override
  Future<CustomerModel> upsertCustomFieldValues(
    String customerId,
    List<CustomFieldValue> values,
  ) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final idx = _customers.indexWhere((c) => c.id == customerId);
    if (idx == -1) {
      throw StateError('Customer not found: $customerId');
    }
    final existing = List<CustomFieldValue>.from(_customers[idx].customFields);
    for (final v in values) {
      final existingIdx = existing.indexWhere((e) => e.fieldId == v.fieldId);
      if (existingIdx != -1) {
        existing[existingIdx] = v;
      } else {
        existing.add(v);
      }
      // Mark field definition as having values
      final defIdx = _fieldDefs.indexWhere((d) => d.id == v.fieldId);
      if (defIdx != -1 && v.value.trim().isNotEmpty) {
        _fieldDefs[defIdx] = _fieldDefs[defIdx].copyWith(hasValues: true);
      }
    }
    final updated = _customers[idx].copyWith(customFields: existing);
    _customers[idx] = updated;
    return updated;
  }
}

final mockCustomerRepositoryProvider = Provider<MockCustomerRepository>((ref) {
  return MockCustomerRepository(ref);
});

final customerRepositoryProvider = Provider<ICustomerRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockCustomerRepositoryProvider);
  }
  return ApiCustomerRepository(
    apiClient: ref.watch(apiClientProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});
