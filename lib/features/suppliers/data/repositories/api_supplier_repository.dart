import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../customers/data/models/custom_field.dart';
import '../mappers/supplier_dto_mapper.dart';
import '../models/supplier_ledger_model.dart';
import '../models/supplier_model.dart';
import 'supplier_repository.dart';

/// Live API implementation of [ISupplierRepository] backed by
/// `Hyperlocal-Supplier-Service` and `Hyperlocal-Gateway`.
class ApiSupplierRepository implements ISupplierRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;

  const ApiSupplierRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
        _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for supplier operation.');
    }
    return shopId;
  }

  @override
  Future<List<SupplierModel>> getSuppliers({SupplierFilterModel? filter}) async {
    final shopId = _requireShopId();
    final q = filter?.searchQuery.trim() ?? '';
    final params = <String, dynamic>{
      'limit': 200,
      'offset': 1,
      if (q.isNotEmpty) 'q': q,
      if (filter?.type != null) 'type': filter!.type!.label,
      if (filter?.city != null && filter!.city!.trim().isNotEmpty)
        'city': filter.city!.trim(),
      if (filter?.state != null && filter!.state!.trim().isNotEmpty)
        'state': filter.state!.trim(),
      if (filter?.status == SupplierStatusFilter.outstanding)
        'exclude_non_outstanding': true,
      if (filter?.status == SupplierStatusFilter.cleared)
        'exclude_outstanding': true,
      if (filter?.fromDate != null)
        'from_date': filter!.fromDate!.toIso8601String().split('T').first,
      if (filter?.toDate != null)
        'to_date': filter!.toDate!.toIso8601String().split('T').first,
    };

    final raw = await _apiClient.get(
      '${ApiEndpoints.suppliers}/by/shop/$shopId',
      queryParameters: params,
    );

    Iterable<SupplierModel> result = ApiResponseParser.extractList(raw)
        .map((e) => SupplierDtoMapper.fromBackendJson(e));

    if (filter != null) {
      if (q.isNotEmpty) {
        final lower = q.toLowerCase();
        result = result.where(
          (s) =>
              s.name.toLowerCase().contains(lower) ||
              s.phone.toLowerCase().contains(lower) ||
              (s.email?.toLowerCase().contains(lower) ?? false) ||
              (s.gstNumber?.toLowerCase().contains(lower) ?? false) ||
              s.address.city.toLowerCase().contains(lower) ||
              s.uiId.toLowerCase().contains(lower),
        );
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
        final start = DateTime(
          filter.fromDate!.year,
          filter.fromDate!.month,
          filter.fromDate!.day,
        );
        result = result.where((s) => !s.createdAt.isBefore(start));
      }
      if (filter.toDate != null) {
        final end = DateTime(
          filter.toDate!.year,
          filter.toDate!.month,
          filter.toDate!.day,
          23,
          59,
          59,
        );
        result = result.where((s) => !s.createdAt.isAfter(end));
      }
    }

    final list = result.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Future<SupplierModel?> getSupplierById(String id) async {
    final shopId = _requireShopId();
    dynamic raw;
    try {
      raw = await _apiClient.get('${ApiEndpoints.suppliers}/by/$shopId/$id');
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map == null || map.isEmpty) return null;

    Map<String, dynamic>? statsJson;
    try {
      final statsRaw = await _apiClient.get(
        '${ApiEndpoints.purchases}/stats/supplier/$shopId/$id',
      );
      statsJson = ApiResponseParser.extractMap(statsRaw);
    } catch (_) {
      // Purchase stats endpoint is optional/best-effort.
    }

    List<CustomFieldValue>? customValues;
    try {
      final cfRaw = await _apiClient.get(
        '${ApiEndpoints.supplierCustomFields}/values/$shopId/$id',
      );
      customValues = ApiResponseParser.extractList(cfRaw)
          .map((e) => CustomFieldValue.fromJson(e))
          .toList();
    } catch (_) {
      // Custom fields are optional per supplier.
    }

    return SupplierDtoMapper.fromBackendJson(
      map,
      statsJson: statsJson,
      customFields: customValues,
    );
  }

  @override
  Future<SupplierModel> createSupplier(SupplierModel supplier) async {
    final shopId = _requireShopId();
    final defs = supplier.customFields.isEmpty
        ? const <CustomFieldDefinition>[]
        : await getCustomFieldDefinitions();

    final payload = SupplierDtoMapper.toCreatePayload(
      supplier,
      shopId: shopId,
      definitions: defs,
    );
    final raw = await _apiClient.post(ApiEndpoints.suppliers, data: payload);
    final savedMap = ApiResponseParser.extractMap(raw);
    if (savedMap == null) {
      throw StateError('Invalid response returned while creating supplier.');
    }
    final created = SupplierDtoMapper.fromBackendJson(savedMap);

    if (supplier.customFields.isNotEmpty && created.id.isNotEmpty) {
      await _upsertFieldValuesInternal(
        shopId: shopId,
        supplierId: created.id,
        values: supplier.customFields,
      );
      final refreshed = await getSupplierById(created.id);
      if (refreshed != null) return refreshed;
    }
    return created;
  }

  @override
  Future<SupplierModel> updateSupplier(SupplierModel supplier) async {
    final shopId = _requireShopId();
    final defs = supplier.customFields.isEmpty
        ? const <CustomFieldDefinition>[]
        : await getCustomFieldDefinitions();

    final payload = SupplierDtoMapper.toUpdatePayload(
      supplier,
      shopId: shopId,
      definitions: defs,
    );
    final raw = await _apiClient.put(ApiEndpoints.suppliers, data: payload);
    final savedMap = ApiResponseParser.extractMap(raw);
    if (savedMap == null) {
      throw StateError('Invalid response returned while updating supplier.');
    }

    if (supplier.customFields.isNotEmpty) {
      await _upsertFieldValuesInternal(
        shopId: shopId,
        supplierId: supplier.id,
        values: supplier.customFields,
      );
    }

    final refreshed = await getSupplierById(supplier.id);
    return refreshed ?? SupplierDtoMapper.fromBackendJson(savedMap);
  }

  @override
  Future<void> deleteSupplier(String id) async {
    final shopId = _requireShopId();
    await _apiClient.delete('${ApiEndpoints.suppliers}/$shopId/$id');
  }

  @override
  Future<void> bulkDeleteSuppliers(List<String> ids) async {
    final clean = ids.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (clean.isEmpty) return;
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.suppliers}/$shopId/bulk-delete',
      data: {'ids': clean},
    );
  }

  @override
  Future<int> bulkImportSuppliers(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return 0;
    final shopId = _requireShopId();
    final payloads = <Map<String, dynamic>>[];
    for (final row in rows) {
      final name = '${row['name'] ?? row['Name'] ?? row['supplier_name'] ?? ''}'
          .trim();
      final phone =
          '${row['mobile_number'] ?? row['phone'] ?? row['Mobile'] ?? row['Phone'] ?? ''}'
              .trim();
      if (name.isEmpty || phone.isEmpty) continue;
      final emailRaw = '${row['email'] ?? row['Email'] ?? ''}'.trim();
      final gstRaw =
          '${row['gst_no'] ?? row['gst_number'] ?? row['GST Number'] ?? ''}'
              .trim();
      final typeStr = '${row['type'] ?? row['Type'] ?? 'Distributor'}'.trim();
      final sup = SupplierModel(
        id: '',
        uiId: '',
        name: name,
        phone: phone,
        email: emailRaw.isEmpty ? null : emailRaw,
        gstNumber: gstRaw.isEmpty ? null : gstRaw.toUpperCase(),
        type: SupplierType.fromString(typeStr),
        address: SupplierAddress(
          fullAddress: '${row['address'] ?? row['Address'] ?? ''}'.trim(),
          city: '${row['city'] ?? row['City'] ?? ''}'.trim(),
          state: '${row['state'] ?? row['State'] ?? ''}'.trim(),
          zipcode: '${row['zipcode'] ?? row['Pincode'] ?? ''}'.trim(),
        ),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      payloads.add(SupplierDtoMapper.toCreatePayload(sup, shopId: shopId));
    }
    if (payloads.isEmpty) {
      throw ArgumentError('No valid supplier rows to import.');
    }
    await _apiClient.post(
      '${ApiEndpoints.suppliers}/bulk',
      data: {'shop_id': shopId, 'suppliers': payloads},
    );
    return payloads.length;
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
    final shopId = _requireShopId();
    await _apiClient.put(
      '${ApiEndpoints.suppliers}/outstanding',
      data: {
        'id': supplierId,
        'shop_id': shopId,
        'outstanding_infos': {'amount': amount},
        'type': mode.trim().toUpperCase(),
        if (entityName != null && entityName.trim().isNotEmpty)
          'entity_name': entityName.trim(),
        if (entityId != null && entityId.trim().isNotEmpty)
          'entity_id': entityId.trim(),
        if (invoiceNo != null && invoiceNo.trim().isNotEmpty)
          'invoice_no': invoiceNo.trim(),
        if (paymentMethod != null && paymentMethod.trim().isNotEmpty)
          'payment_method': paymentMethod.trim(),
        'cleared_amount': ?clearedAmount,
        'outstanding_amount': ?outstandingAmount,
        if (notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    final refreshed = await getSupplierById(supplierId);
    if (refreshed == null) {
      throw StateError('Supplier not found: $supplierId');
    }
    return refreshed;
  }

  @override
  Future<void> applyPurchaseBalanceDelta({
    required String supplierId,
    required double outstandingDelta,
    int purchasesCountDelta = 0,
    double purchasedAmountDelta = 0.0,
    double paidAmountDelta = 0.0,
  }) async {
    if (outstandingDelta.abs() < 0.005) return;
    final shopId = _requireShopId();
    final mode = outstandingDelta >= 0 ? 'INCREMENT' : 'DECREMENT';
    await _apiClient.put(
      '${ApiEndpoints.suppliers}/outstanding',
      data: {
        'id': supplierId,
        'shop_id': shopId,
        'outstanding_infos': {'amount': outstandingDelta.abs()},
        'type': mode,
        'from_purchase_service': true,
      },
    );
  }

  @override
  Future<List<SupplierLedgerEntry>> getSupplierLedger(String supplierId) async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      '${ApiEndpoints.suppliers}/cleared-history/$shopId/$supplierId',
      queryParameters: const {'exclude_cancel': true},
    );
    final items = ApiResponseParser.extractList(raw);
    return SupplierDtoMapper.ledgerEntriesFromBackend(
      items,
      supplierId: supplierId,
    );
  }

  @override
  Future<void> appendLedgerEntry(SupplierLedgerEntry entry) async {
    // Ledger history is generated server-side by `/suppliers/outstanding`
    // and Purchase-Service events; invoke outstanding update for manual adjustments.
    if (entry.type == SupplierLedgerEntryType.balanceIncrement ||
        entry.type == SupplierLedgerEntryType.balanceDecrement ||
        entry.type == SupplierLedgerEntryType.balanceDirectSet) {
      final mode = entry.type == SupplierLedgerEntryType.balanceIncrement
          ? 'INCREMENT'
          : entry.type == SupplierLedgerEntryType.balanceDecrement
              ? 'DECREMENT'
              : 'DIRECT';
      await updateOutstanding(
        supplierId: entry.supplierId,
        mode: mode,
        amount: entry.amount,
        notes: entry.notes ?? '',
      );
    }
  }

  @override
  Future<void> moveSupplierHistory({
    required String fromSupplierId,
    required String toSupplierId,
    required String purchaseId,
  }) async {
    // Server-side purchase update reconciles supplier history via Saga/events.
  }

  @override
  Future<List<CustomFieldDefinition>> getCustomFieldDefinitions() async {
    final shopId = _requireShopId();
    try {
      final raw = await _apiClient.get(
        '${ApiEndpoints.supplierCustomFields}/$shopId',
      );
      return ApiResponseParser.extractList(raw)
          .map((e) => CustomFieldDefinition.fromJson(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<CustomFieldDefinition> upsertCustomFieldDefinition(
    CustomFieldDefinition field,
  ) async {
    final shopId = _requireShopId();
    if (field.id.isNotEmpty) {
      final defs = await getCustomFieldDefinitions();
      final existing = defs.cast<CustomFieldDefinition?>().firstWhere(
            (d) => d?.id == field.id,
            orElse: () => null,
          );
      if (existing != null &&
          existing.hasValues &&
          existing.type != field.type) {
        throw StateError(
          'Cannot change field type because suppliers already have values for it.',
        );
      }
      await _apiClient.put(
        ApiEndpoints.supplierCustomFields,
        data: {
          'shop_id': shopId,
          'field_id': field.id,
          'label_name': field.labelName.trim(),
          if (!(existing?.hasValues ?? field.hasValues))
            'type': field.type.apiValue,
          'required': field.required,
          'visible_online': field.visibleOnline,
        },
      );
      final updated = await getCustomFieldDefinitions();
      return updated.firstWhere(
        (d) => d.id == field.id,
        orElse: () => field,
      );
    }

    final fieldName = field.fieldName.trim().isNotEmpty
        ? field.fieldName.trim()
        : field.labelName
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
            .trim()
            .replaceAll(RegExp(r'\s+'), '_');

    final raw = await _apiClient.post(
      ApiEndpoints.supplierCustomFields,
      data: {
        'shop_id': shopId,
        'field_infos': [
          {
            'field_name': fieldName,
            'label_name': field.labelName.trim(),
            'type': field.type.apiValue,
            'required': field.required,
            'visible_online': field.visibleOnline,
          },
        ],
      },
    );
    final created = ApiResponseParser.extractList(raw)
        .map((e) => CustomFieldDefinition.fromJson(e))
        .toList();
    if (created.isNotEmpty) return created.first;
    final all = await getCustomFieldDefinitions();
    return all.firstWhere(
      (d) => d.fieldName == fieldName,
      orElse: () => field.copyWith(fieldName: fieldName),
    );
  }

  @override
  Future<void> deleteCustomFieldDefinition(String fieldId) async {
    final shopId = _requireShopId();
    final defs = await getCustomFieldDefinitions();
    final existing = defs.cast<CustomFieldDefinition?>().firstWhere(
          (d) => d?.id == fieldId,
          orElse: () => null,
        );
    if (existing != null && existing.hasValues) {
      throw StateError(
        'Cannot delete custom field that already has saved supplier values.',
      );
    }
    await _apiClient.delete(
      '${ApiEndpoints.supplierCustomFields}/$shopId/$fieldId',
    );
  }

  Future<void> _upsertFieldValuesInternal({
    required String shopId,
    required String supplierId,
    required List<CustomFieldValue> values,
  }) async {
    final nonEmpty = values
        .where((v) => v.value.trim().isNotEmpty)
        .map((v) => {'field_id': v.fieldId, 'value': v.value.trim()})
        .toList();
    if (nonEmpty.isEmpty) return;

    await _apiClient.post(
      '${ApiEndpoints.supplierCustomFields}/values',
      data: {
        'shop_id': shopId,
        'supplier_id': supplierId,
        'value_infos': nonEmpty,
      },
    );
  }

  @override
  Future<SupplierModel> upsertCustomFieldValues(
    String supplierId,
    List<CustomFieldValue> values,
  ) async {
    final shopId = _requireShopId();
    await _upsertFieldValuesInternal(
      shopId: shopId,
      supplierId: supplierId,
      values: values,
    );
    final refreshed = await getSupplierById(supplierId);
    if (refreshed == null) {
      throw StateError('Supplier not found');
    }
    return refreshed;
  }
}
