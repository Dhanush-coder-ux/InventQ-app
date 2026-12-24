import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../customers/data/models/custom_field.dart';
import '../models/supplier_ledger_model.dart';
import '../models/supplier_model.dart';
import 'api_supplier_repository.dart';

abstract class ISupplierRepository {
  Future<List<SupplierModel>> getSuppliers({SupplierFilterModel? filter});
  Future<SupplierModel?> getSupplierById(String id);
  Future<SupplierModel> createSupplier(SupplierModel supplier);
  Future<SupplierModel> updateSupplier(SupplierModel supplier);
  Future<SupplierModel> setSupplierActive(String supplierId, bool isActive);
  Future<void> deleteSupplier(String id);
  Future<void> bulkDeleteSuppliers(List<String> ids);
  Future<int> bulkImportSuppliers(List<Map<String, dynamic>> rows);

  /// Updates outstanding balance directly (`INCREMENT`, `DECREMENT`, `DIRECT`).
  Future<SupplierModel> updateOutstanding({
    required String supplierId,
    required String mode,
    required double amount,
    required String notes,
    String? entityName,
    String? entityId,
    String? invoiceNo,
    String? paymentMethod,
    double? clearedAmount,
    double? outstandingAmount,
  });

  /// Internal helper used by PurchaseRepository when purchases/payments/returns occur.
  Future<void> applyPurchaseBalanceDelta({
    required String supplierId,
    required double outstandingDelta,
    int purchasesCountDelta = 0,
    double purchasedAmountDelta = 0.0,
    double paidAmountDelta = 0.0,
  });

  Future<List<SupplierLedgerEntry>> getSupplierLedger(String supplierId);
  Future<void> appendLedgerEntry(SupplierLedgerEntry entry);
  Future<void> moveSupplierHistory({
    required String fromSupplierId,
    required String toSupplierId,
    required String purchaseId,
  });

  Future<List<CustomFieldDefinition>> getCustomFieldDefinitions();
  Future<CustomFieldDefinition> upsertCustomFieldDefinition(CustomFieldDefinition field);
  Future<void> deleteCustomFieldDefinition(String fieldId);
  Future<SupplierModel> upsertCustomFieldValues(
    String supplierId,
    List<CustomFieldValue> values,
  );
}

class MockSupplierRepository implements ISupplierRepository {
  final List<SupplierModel> _suppliers = [];
  final List<SupplierLedgerEntry> _ledger = [];
  final List<CustomFieldDefinition> _fieldDefs = [];
  final _random = Random();

  MockSupplierRepository() {
    _seedCustomFields();
    _seedSuppliers();
    _seedLedger();
  }

  String _genId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(9999)}';

  void _seedCustomFields() {
    _fieldDefs.addAll([
      const CustomFieldDefinition(
        id: 'sup-cf-1',
        fieldName: 'credit_period_days',
        labelName: 'Credit Period (Days)',
        type: CustomFieldType.number,
        required: false,
        visibleOnline: false,
        hasValues: true,
      ),
      const CustomFieldDefinition(
        id: 'sup-cf-2',
        fieldName: 'msme_registered',
        labelName: 'MSME Registered',
        type: CustomFieldType.boolean,
        required: false,
        visibleOnline: false,
        hasValues: true,
      ),
      const CustomFieldDefinition(
        id: 'sup-cf-3',
        fieldName: 'fssai_license',
        labelName: 'FSSAI / Trade License',
        type: CustomFieldType.text,
        required: false,
        visibleOnline: false,
        hasValues: false,
      ),
    ]);
  }

  void _seedSuppliers() {
    final now = DateTime.now();
    _suppliers.addAll([
      SupplierModel(
        id: 'sup-001',
        uiId: 'SUP-001',
        name: 'Metro Cash & Carry Wholesale',
        phone: '9900011223',
        email: 'billing@metrocc-blr.in',
        gstNumber: '29AABCM1234F1Z5',
        type: SupplierType.distributor,
        address: const SupplierAddress(
          fullAddress: 'Plot 14, Industrial Suburb, Yeshwanthpur',
          city: 'Bengaluru',
          state: 'Karnataka',
          country: 'India',
          zipcode: '560022',
        ),
        contactPerson: SupplierContactPerson(
          name: 'Naveen Rao',
          designation: 'Key Accounts Manager',
          email: 'naveen.rao@metrocc-blr.in',
          mobileNumber: '9900011224',
        ),
        internalNotes: 'Primary FMCG and grocery wholesaler. 15-day credit terms.',
        outstanding: 28400.0,
        totalPurchasesCount: 2,
        totalPurchasedAmount: 76600.0,
        totalPaidAmount: 48200.0,
        customFields: const [
          CustomFieldValue(fieldId: 'sup-cf-1', label: 'Credit Period (Days)', value: '15'),
          CustomFieldValue(fieldId: 'sup-cf-2', label: 'MSME Registered', value: 'true'),
        ],
        createdAt: now.subtract(const Duration(days: 90)),
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      SupplierModel(
        id: 'sup-002',
        uiId: 'SUP-002',
        name: 'Siddhi Vinayak Electronics',
        phone: '9845122334',
        email: 'accounts@siddhivinayak-elec.com',
        gstNumber: '27AADCS8891K1Z2',
        type: SupplierType.distributor,
        address: const SupplierAddress(
          fullAddress: '204, Lamington Road Chambers, Grant Road',
          city: 'Mumbai',
          state: 'Maharashtra',
          country: 'India',
          zipcode: '400007',
        ),
        contactPerson: SupplierContactPerson(
          name: 'Harish Deshmukh',
          designation: 'Regional Dispatch Head',
          mobileNumber: '9845122399',
        ),
        internalNotes: 'IMEI & Serial-tracked consumer electronics supplier.',
        outstanding: 64000.0,
        totalPurchasesCount: 2,
        totalPurchasedAmount: 148000.0,
        totalPaidAmount: 65000.0,
        customFields: const [
          CustomFieldValue(fieldId: 'sup-cf-1', label: 'Credit Period (Days)', value: '30'),
        ],
        createdAt: now.subtract(const Duration(days: 75)),
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
      SupplierModel(
        id: 'sup-003',
        uiId: 'SUP-003',
        name: 'Sri Krishna Agro Traders',
        phone: '9845077112',
        email: null,
        gstNumber: '29AAFKS4512N1Z9',
        type: SupplierType.vendor,
        address: const SupplierAddress(
          fullAddress: 'Shop 42, APMC Market Yard, Yeshwanthpur',
          city: 'Bengaluru',
          state: 'Karnataka',
          country: 'India',
          zipcode: '560022',
        ),
        internalNotes: 'Cash-on-delivery staples & spice supplier.',
        outstanding: 0.0,
        totalPurchasesCount: 1,
        totalPurchasedAmount: 18500.0,
        totalPaidAmount: 18500.0,
        createdAt: now.subtract(const Duration(days: 60)),
        updatedAt: now.subtract(const Duration(days: 8)),
      ),
      SupplierModel(
        id: 'sup-004',
        uiId: 'SUP-004',
        name: 'Kaveri Dairy & Cold Supply',
        phone: '9741099887',
        email: 'orders@kaveridairy.in',
        gstNumber: '29AABCK7743L1Z8',
        type: SupplierType.manufacturer,
        address: const SupplierAddress(
          fullAddress: 'Survey 88, Maddur Highway, Mandya',
          city: 'Mandya',
          state: 'Karnataka',
          country: 'India',
          zipcode: '571401',
        ),
        contactPerson: SupplierContactPerson(
          name: 'Lakshmi Narayanan',
          designation: 'Cold Chain Coordinator',
          mobileNumber: '9741099888',
        ),
        internalNotes: 'Requires batch & expiry verification on every cold-chain receipt.',
        outstanding: 11250.0,
        totalPurchasesCount: 1,
        totalPurchasedAmount: 26250.0,
        totalPaidAmount: 15000.0,
        customFields: const [
          CustomFieldValue(fieldId: 'sup-cf-2', label: 'MSME Registered', value: 'true'),
        ],
        createdAt: now.subtract(const Duration(days: 45)),
        updatedAt: now.subtract(const Duration(days: 3)),
      ),
      SupplierModel(
        id: 'sup-005',
        uiId: 'SUP-005',
        name: 'Southern Textile Mills Pvt Ltd',
        phone: '9842211005',
        email: 'sales@southerntextiles.co.in',
        gstNumber: '33AAACS6021E1Z4',
        type: SupplierType.manufacturer,
        address: const SupplierAddress(
          fullAddress: 'Avinashi Road, Industrial Estate',
          city: 'Coimbatore',
          state: 'Tamil Nadu',
          country: 'India',
          zipcode: '641018',
        ),
        outstanding: 0.0,
        totalPurchasesCount: 1,
        totalPurchasedAmount: 42000.0,
        totalPaidAmount: 42000.0,
        createdAt: now.subtract(const Duration(days: 30)),
        updatedAt: now.subtract(const Duration(days: 10)),
      ),
      SupplierModel(
        id: 'sup-006',
        uiId: 'SUP-006',
        name: 'Rapid Logistics & Freight Partners',
        phone: '9611245678',
        type: SupplierType.serviceProvider,
        address: const SupplierAddress(
          fullAddress: 'Peenya 2nd Stage, Transport Nagar',
          city: 'Bengaluru',
          state: 'Karnataka',
          country: 'India',
          zipcode: '560058',
        ),
        internalNotes: 'Packaging & freight support vendor.',
        outstanding: 4500.0,
        totalPurchasesCount: 0,
        totalPurchasedAmount: 0.0,
        totalPaidAmount: 0.0,
        createdAt: now.subtract(const Duration(days: 14)),
        updatedAt: now.subtract(const Duration(days: 5)),
      ),
    ]);
  }

  void _seedLedger() {
    final now = DateTime.now();
    _ledger.addAll([
      // Metro Cash & Carry (sup-001)
      SupplierLedgerEntry(
        id: 'sled-001',
        supplierId: 'sup-001',
        purchaseId: 'pur-001',
        referenceNo: 'INV-MCC-881',
        type: SupplierLedgerEntryType.purchase,
        amount: 48200.0,
        notes: 'Direct Purchase INV-MCC-881',
        timestamp: now.subtract(const Duration(days: 10)),
      ),
      SupplierLedgerEntry(
        id: 'sled-002',
        supplierId: 'sup-001',
        purchaseId: 'pur-001',
        referenceNo: 'PAY-001',
        type: SupplierLedgerEntryType.payment,
        amount: 48200.0,
        paymentMethod: 'BANK',
        transactionRef: 'NEFT882104',
        notes: 'Full invoice settlement via NEFT',
        timestamp: now.subtract(const Duration(days: 9)),
      ),
      SupplierLedgerEntry(
        id: 'sled-003',
        supplierId: 'sup-001',
        purchaseId: 'pur-002',
        referenceNo: 'INV-MCC-904',
        type: SupplierLedgerEntryType.purchase,
        amount: 28400.0,
        notes: 'Credit purchase on 15-day terms',
        timestamp: now.subtract(const Duration(days: 2)),
      ),

      // Siddhi Vinayak Electronics (sup-002)
      SupplierLedgerEntry(
        id: 'sled-004',
        supplierId: 'sup-002',
        purchaseId: 'pur-003',
        referenceNo: 'INV-SVE-312',
        type: SupplierLedgerEntryType.purchase,
        amount: 148000.0,
        notes: 'OnePlus & Sony Electronics lot',
        timestamp: now.subtract(const Duration(days: 7)),
      ),
      SupplierLedgerEntry(
        id: 'sled-005',
        supplierId: 'sup-002',
        purchaseId: 'pur-003',
        referenceNo: 'PAY-002',
        type: SupplierLedgerEntryType.payment,
        amount: 65000.0,
        paymentMethod: 'UPI',
        transactionRef: 'UPI442198',
        notes: 'Advance UPI payment',
        timestamp: now.subtract(const Duration(days: 6)),
      ),
      SupplierLedgerEntry(
        id: 'sled-006',
        supplierId: 'sup-002',
        purchaseId: 'pur-003',
        referenceNo: 'PRET-001',
        type: SupplierLedgerEntryType.purchaseReturnAdjusted,
        amount: 19000.0,
        adjustedAmount: 19000.0,
        notes: 'Returned 1 defective unit - adjusted against payable',
        timestamp: now.subtract(const Duration(days: 4)),
      ),

      // Kaveri Dairy (sup-004)
      SupplierLedgerEntry(
        id: 'sled-007',
        supplierId: 'sup-004',
        purchaseId: 'pur-004',
        referenceNo: 'INV-KD-119',
        type: SupplierLedgerEntryType.purchase,
        amount: 26250.0,
        notes: 'Batch cold-chain butter stock',
        timestamp: now.subtract(const Duration(days: 5)),
      ),
      SupplierLedgerEntry(
        id: 'sled-008',
        supplierId: 'sup-004',
        purchaseId: 'pur-004',
        referenceNo: 'PAY-003',
        type: SupplierLedgerEntryType.payment,
        amount: 15000.0,
        paymentMethod: 'CASH',
        notes: 'Part payment on delivery',
        timestamp: now.subtract(const Duration(days: 5)).add(const Duration(hours: 2)),
      ),

      // Rapid Logistics (sup-006) — manual opening payable
      SupplierLedgerEntry(
        id: 'sled-009',
        supplierId: 'sup-006',
        referenceNo: 'ADJ-OPEN-01',
        type: SupplierLedgerEntryType.balanceIncrement,
        amount: 4500.0,
        notes: 'Opening freight invoice carry-forward',
        timestamp: now.subtract(const Duration(days: 5)),
      ),
    ]);
  }

  @override
  Future<List<SupplierModel>> getSuppliers({SupplierFilterModel? filter}) async {
    await Future.delayed(const Duration(milliseconds: 120));
    Iterable<SupplierModel> result = _suppliers;

    if (filter != null) {
      final q = filter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        result = result.where((s) =>
            s.name.toLowerCase().contains(q) ||
            s.phone.toLowerCase().contains(q) ||
            (s.email?.toLowerCase().contains(q) ?? false) ||
            (s.gstNumber?.toLowerCase().contains(q) ?? false) ||
            s.address.city.toLowerCase().contains(q) ||
            s.uiId.toLowerCase().contains(q));
      }

      if (filter.status == SupplierStatusFilter.outstanding) {
        result = result.where((s) => s.hasOutstanding);
      } else if (filter.status == SupplierStatusFilter.cleared) {
        result = result.where((s) => !s.hasOutstanding);
      }

      if (filter.type != null) {
        result = result.where((s) => s.type == filter.type);
      }

      if (filter.city != null && filter.city!.trim().isNotEmpty) {
        final c = filter.city!.trim().toLowerCase();
        result = result.where((s) => s.address.city.toLowerCase().contains(c));
      }

      if (filter.state != null && filter.state!.trim().isNotEmpty) {
        final st = filter.state!.trim().toLowerCase();
        result = result.where((s) => s.address.state.toLowerCase().contains(st));
      }

      if (filter.fromDate != null) {
        final start = DateTime(filter.fromDate!.year, filter.fromDate!.month, filter.fromDate!.day);
        result = result.where((s) => !s.createdAt.isBefore(start));
      }

      if (filter.toDate != null) {
        final end = DateTime(filter.toDate!.year, filter.toDate!.month, filter.toDate!.day, 23, 59, 59);
        result = result.where((s) => !s.createdAt.isAfter(end));
      }
      if (filter.activeOnly != null) {
        result = result.where((s) => s.isActive == filter.activeOnly);
      }
    }

    final list = result.toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<SupplierModel?> getSupplierById(String id) async {
    await Future.delayed(const Duration(milliseconds: 60));
    try {
      return _suppliers.firstWhere((s) => s.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<SupplierModel> createSupplier(SupplierModel supplier) async {
    await Future.delayed(const Duration(milliseconds: 180));
    if (supplier.name.trim().isEmpty) {
      throw ArgumentError('Supplier name is required.');
    }
    if (supplier.phone.trim().isEmpty) {
      throw ArgumentError('Mobile number is required.');
    }
    final nextNum = _suppliers.length + 1;
    final created = supplier.copyWith(
      id: supplier.id.isNotEmpty ? supplier.id : _genId('sup'),
      uiId: supplier.uiId.isNotEmpty ? supplier.uiId : 'SUP-${nextNum.toString().padLeft(3, '0')}',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _suppliers.insert(0, created);
    _syncCustomFieldHasValues();
    return created;
  }

  @override
  Future<SupplierModel> updateSupplier(SupplierModel supplier) async {
    await Future.delayed(const Duration(milliseconds: 180));
    if (supplier.name.trim().isEmpty) {
      throw ArgumentError('Supplier name is required.');
    }
    if (supplier.phone.trim().isEmpty) {
      throw ArgumentError('Mobile number is required.');
    }
    final idx = _suppliers.indexWhere((s) => s.id == supplier.id);
    if (idx == -1) throw StateError('Supplier not found');
    final updated = supplier.copyWith(updatedAt: DateTime.now());
    _suppliers[idx] = updated;
    _syncCustomFieldHasValues();
    return updated;
  }

  @override
  Future<SupplierModel> setSupplierActive(String supplierId, bool isActive) async {
    await Future.delayed(const Duration(milliseconds: 120));
    final idx = _suppliers.indexWhere((s) => s.id == supplierId);
    if (idx == -1) throw StateError('Supplier not found');
    final updated = _suppliers[idx].copyWith(
      isActive: isActive,
      updatedAt: DateTime.now(),
    );
    _suppliers[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteSupplier(String id) async {
    await Future.delayed(const Duration(milliseconds: 150));
    final idx = _suppliers.indexWhere((s) => s.id == id);
    if (idx == -1) throw StateError('Supplier not found');
    final sup = _suppliers[idx];
    if (sup.hasOutstanding) {
      throw StateError(
        'Cannot delete supplier with outstanding balance of ₹${sup.outstanding.toStringAsFixed(2)}.',
      );
    }
    _suppliers.removeAt(idx);
    _ledger.removeWhere((l) => l.supplierId == id);
    _syncCustomFieldHasValues();
  }

  @override
  Future<void> bulkDeleteSuppliers(List<String> ids) async {
    await Future.delayed(const Duration(milliseconds: 150));
    final idSet = ids.toSet();
    final blocked =
        _suppliers.where((s) => idSet.contains(s.id) && s.hasOutstanding).toList();
    if (blocked.isNotEmpty) {
      throw StateError(
        'Cannot delete ${blocked.length} supplier(s) with outstanding payables.',
      );
    }
    _suppliers.removeWhere((s) => idSet.contains(s.id));
    _ledger.removeWhere((l) => idSet.contains(l.supplierId));
    _syncCustomFieldHasValues();
  }

  @override
  Future<int> bulkImportSuppliers(List<Map<String, dynamic>> rows) async {
    await Future.delayed(const Duration(milliseconds: 150));
    int count = 0;
    for (final row in rows) {
      final name = '${row['name'] ?? row['Name'] ?? row['supplier_name'] ?? ''}'
          .trim();
      final phone =
          '${row['mobile_number'] ?? row['phone'] ?? row['Mobile'] ?? row['Phone'] ?? ''}'
              .trim();
      if (name.isEmpty || phone.isEmpty) continue;
      final typeStr = '${row['type'] ?? row['Type'] ?? 'Distributor'}'.trim();
      await createSupplier(
        SupplierModel(
          id: '',
          uiId: '',
          name: name,
          phone: phone,
          email: '${row['email'] ?? row['Email'] ?? ''}'.trim().isEmpty
              ? null
              : '${row['email'] ?? row['Email']}'.trim(),
          gstNumber:
              '${row['gst_no'] ?? row['gst_number'] ?? row['GST Number'] ?? ''}'
                      .trim()
                      .isEmpty
                  ? null
                  : '${row['gst_no'] ?? row['gst_number'] ?? row['GST Number']}'
                      .trim()
                      .toUpperCase(),
          type: SupplierType.fromString(typeStr),
          address: SupplierAddress(
            fullAddress: '${row['address'] ?? row['Address'] ?? ''}'.trim(),
            city: '${row['city'] ?? row['City'] ?? ''}'.trim(),
            state: '${row['state'] ?? row['State'] ?? ''}'.trim(),
            zipcode: '${row['zipcode'] ?? row['Pincode'] ?? ''}'.trim(),
          ),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      count++;
    }
    return count;
  }

  @override
  Future<SupplierModel> updateOutstanding({
    required String supplierId,
    required String mode,
    required double amount,
    required String notes,
    String? entityName,
    String? entityId,
    String? invoiceNo,
    String? paymentMethod,
    double? clearedAmount,
    double? outstandingAmount,
  }) async {
    await Future.delayed(const Duration(milliseconds: 150));
    if (amount < 0) throw ArgumentError('Amount cannot be negative.');
    if (notes.trim().isEmpty) throw ArgumentError('Reason / notes is required.');
    final idx = _suppliers.indexWhere((s) => s.id == supplierId);
    if (idx == -1) throw StateError('Supplier not found');

    final existing = _suppliers[idx];
    final normalizedMode = mode.trim().toUpperCase();
    double nextOutstanding;
    SupplierLedgerEntryType ledgerType;

    if (normalizedMode == 'INCREMENT') {
      if (amount <= 0) throw ArgumentError('Increment amount must be greater than 0.');
      nextOutstanding = _round2(existing.outstanding + amount);
      ledgerType = SupplierLedgerEntryType.balanceIncrement;
    } else if (normalizedMode == 'DECREMENT') {
      if (amount <= 0) throw ArgumentError('Decrement amount must be greater than 0.');
      nextOutstanding = _round2(max(0.0, existing.outstanding - amount));
      ledgerType = SupplierLedgerEntryType.balanceDecrement;
    } else if (normalizedMode == 'DIRECT') {
      nextOutstanding = _round2(max(0.0, amount));
      ledgerType = SupplierLedgerEntryType.balanceDirectSet;
    } else {
      throw ArgumentError('Unsupported outstanding adjustment mode: $mode');
    }

    final updated = existing.copyWith(
      outstanding: nextOutstanding,
      updatedAt: DateTime.now(),
    );
    _suppliers[idx] = updated;

    _ledger.add(
      SupplierLedgerEntry(
        id: _genId('sled'),
        supplierId: supplierId,
        referenceNo: 'ADJ-${DateTime.now().millisecondsSinceEpoch % 100000}',
        type: ledgerType,
        amount: _round2(amount),
        notes: notes.trim(),
        timestamp: DateTime.now(),
      ),
    );

    return updated;
  }

  @override
  Future<void> applyPurchaseBalanceDelta({
    required String supplierId,
    required double outstandingDelta,
    int purchasesCountDelta = 0,
    double purchasedAmountDelta = 0.0,
    double paidAmountDelta = 0.0,
  }) async {
    final idx = _suppliers.indexWhere((s) => s.id == supplierId);
    if (idx == -1) return;
    final cur = _suppliers[idx];
    _suppliers[idx] = cur.copyWith(
      outstanding: _round2(max(0.0, cur.outstanding + outstandingDelta)),
      totalPurchasesCount: max(0, cur.totalPurchasesCount + purchasesCountDelta),
      totalPurchasedAmount: _round2(max(0.0, cur.totalPurchasedAmount + purchasedAmountDelta)),
      totalPaidAmount: _round2(max(0.0, cur.totalPaidAmount + paidAmountDelta)),
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<List<SupplierLedgerEntry>> getSupplierLedger(String supplierId) async {
    await Future.delayed(const Duration(milliseconds: 80));
    final entries = _ledger.where((e) => e.supplierId == supplierId).toList();
    return SupplierLedgerCalculator.computeRunningBalances(entries);
  }

  @override
  Future<void> appendLedgerEntry(SupplierLedgerEntry entry) async {
    _ledger.add(entry);
  }

  @override
  Future<void> moveSupplierHistory({
    required String fromSupplierId,
    required String toSupplierId,
    required String purchaseId,
  }) async {
    for (int i = 0; i < _ledger.length; i++) {
      if (_ledger[i].supplierId == fromSupplierId && _ledger[i].purchaseId == purchaseId) {
        _ledger[i] = _ledger[i].copyWith(supplierId: toSupplierId);
      }
    }
  }

  @override
  Future<List<CustomFieldDefinition>> getCustomFieldDefinitions() async {
    await Future.delayed(const Duration(milliseconds: 50));
    _syncCustomFieldHasValues();
    return List.unmodifiable(_fieldDefs);
  }

  @override
  Future<CustomFieldDefinition> upsertCustomFieldDefinition(CustomFieldDefinition field) async {
    await Future.delayed(const Duration(milliseconds: 100));
    final idx = _fieldDefs.indexWhere((f) => f.id == field.id);
    if (idx >= 0) {
      final existing = _fieldDefs[idx];
      if (existing.hasValues && existing.type != field.type) {
        throw StateError('Cannot change field type because suppliers already have values for it.');
      }
      _fieldDefs[idx] = field.copyWith(hasValues: existing.hasValues);
      return _fieldDefs[idx];
    }
    final created = field.copyWith(
      id: field.id.isNotEmpty ? field.id : _genId('sup-cf'),
      hasValues: false,
    );
    _fieldDefs.add(created);
    return created;
  }

  @override
  Future<void> deleteCustomFieldDefinition(String fieldId) async {
    await Future.delayed(const Duration(milliseconds: 100));
    _syncCustomFieldHasValues();
    final idx = _fieldDefs.indexWhere((f) => f.id == fieldId);
    if (idx == -1) return;
    if (_fieldDefs[idx].hasValues) {
      throw StateError('Cannot delete custom field that already has saved supplier values.');
    }
    _fieldDefs.removeAt(idx);
  }

  @override
  Future<SupplierModel> upsertCustomFieldValues(
    String supplierId,
    List<CustomFieldValue> values,
  ) async {
    final idx = _suppliers.indexWhere((s) => s.id == supplierId);
    if (idx == -1) throw StateError('Supplier not found');
    final updated = _suppliers[idx].copyWith(
      customFields: values,
      updatedAt: DateTime.now(),
    );
    _suppliers[idx] = updated;
    _syncCustomFieldHasValues();
    return updated;
  }

  void _syncCustomFieldHasValues() {
    for (int i = 0; i < _fieldDefs.length; i++) {
      final def = _fieldDefs[i];
      final used = _suppliers.any(
        (s) => s.customFields.any((v) => v.fieldId == def.id && v.value.trim().isNotEmpty),
      );
      _fieldDefs[i] = def.copyWith(hasValues: used);
    }
  }

  double _round2(double v) => (v * 100).round() / 100.0;
}

final mockSupplierRepositoryProvider = Provider<MockSupplierRepository>((ref) {
  return MockSupplierRepository();
});

final supplierRepositoryProvider = Provider<ISupplierRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockSupplierRepositoryProvider);
  }
  return ApiSupplierRepository(
    apiClient: ref.watch(apiClientProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});
