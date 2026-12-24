import 'dart:math';
import 'package:dio/dio.dart';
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
/// `inventq-supplier-service` (`/suppliers/*`), `inventq-purchase-service`
/// (outstanding, payments), and `inventq-utility-service` (custom fields).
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

  String _newIdempotencyKey() {
    final rand = Random.secure();
    final suffix =
        List.generate(8, (_) => rand.nextInt(36).toRadixString(36)).join();
    return 'mob-${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  @override
  Future<List<SupplierModel>> getSuppliers({SupplierFilterModel? filter}) async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      ApiEndpoints.suppliersByShop(shopId),
      queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
    );

    final statsBySupplier = await _purchaseStatsBySupplier(shopId);
    Iterable<SupplierModel> result = ApiResponseParser.extractList(raw).map(
      (e) => SupplierDtoMapper.fromBackendJson(
        e,
        statsJson: statsBySupplier[(e['id'] ?? '').toString()],
      ),
    );

    if (filter != null) {
      final q = filter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        result = result.where(
          (s) =>
              s.name.toLowerCase().contains(q) ||
              s.phone.toLowerCase().contains(q) ||
              (s.email?.toLowerCase().contains(q) ?? false) ||
              (s.gstNumber?.toLowerCase().contains(q) ?? false) ||
              s.address.city.toLowerCase().contains(q) ||
              s.uiId.toLowerCase().contains(q),
        );
      }
      if (filter.status == SupplierStatusFilter.outstanding) {
        result = result.where((s) => s.hasOutstanding);
      } else if (filter.status == SupplierStatusFilter.cleared) {
        result = result.where((s) => !s.hasOutstanding);
      }
      if (filter.activeOnly != null) {
        result = result.where((s) => s.isActive == filter.activeOnly);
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

    return result.toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<Map<String, Map<String, dynamic>>> _purchaseStatsBySupplier(
    String shopId,
  ) async {
    final out = <String, Map<String, dynamic>>{};
    try {
      final raw = await _apiClient.get(
        ApiEndpoints.purchasesByShop(shopId),
        queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
      );
      for (final p in ApiResponseParser.extractList(raw)) {
        if ((p['status'] ?? '').toString().toUpperCase() == 'CANCELLED') {
          continue;
        }
        final sid = (p['supplier_id'] ?? '').toString();
        if (sid.isEmpty) continue;
        final s = out.putIfAbsent(
          sid,
          () => <String, dynamic>{
            'total_purchases': 0,
            'total_amount': 0.0,
            'total_paid': 0.0,
            'total_outstandings': 0.0,
          },
        );
        s['total_purchases'] = (s['total_purchases'] as int) + 1;
        s['total_amount'] = (s['total_amount'] as double) + _num(p['grand_total']);
        s['total_paid'] = (s['total_paid'] as double) + _num(p['paid_amount']);
        s['total_outstandings'] =
            (s['total_outstandings'] as double) + _num(p['remaining_amount']);
      }
    } catch (_) {
      // Stats are an enrichment; the supplier record itself is still returned.
    }
    return out;
  }

  Future<Map<String, dynamic>> _purchaseStats(
    String shopId,
    String supplierId,
  ) async {
    final all = await _purchaseStatsBySupplier(shopId);
    return all[supplierId] ??
        <String, dynamic>{
          'total_purchases': 0,
          'total_amount': 0.0,
          'total_paid': 0.0,
          'total_outstandings': 0.0,
        };
  }

  double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0.0;
  }

  Future<List<CustomFieldValue>> _supplierCustomValues(
    String shopId,
    String supplierId,
  ) async {
    try {
      final defs = await getCustomFieldDefinitions();
      final raw = await _apiClient.get(
        ApiEndpoints.customFieldValuesByEntity('supplier', supplierId),
        queryParameters: <String, dynamic>{'shop_id': shopId},
      );
      final map = ApiResponseParser.extractMap(raw) ?? <String, dynamic>{};
      final values = map['values'];
      if (values is! Map) return const [];
      final defByKey = <String, CustomFieldDefinition>{
        for (final d in defs)
          if (d.fieldName.isNotEmpty) d.fieldName: d,
      };
      return values.entries.map((e) {
        final def = defByKey[e.key.toString()];
        return CustomFieldValue(
          fieldId: def?.id ?? e.key.toString(),
          label: def?.labelName,
          value: e.value?.toString() ?? '',
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<SupplierModel?> getSupplierById(String id) async {
    final shopId = _requireShopId();
    dynamic raw;
    try {
      raw = await _apiClient.get(
        ApiEndpoints.supplierById(id),
        queryParameters: <String, dynamic>{'shop_id': shopId},
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map == null || map.isEmpty) return null;

    final stats = await _purchaseStats(shopId, id);
    final customValues = await _supplierCustomValues(shopId, id);
    return SupplierDtoMapper.fromBackendJson(
      map,
      statsJson: stats,
      customFields: customValues,
    );
  }

  @override
  Future<SupplierModel> createSupplier(SupplierModel supplier) async {
    final shopId = _requireShopId();
    final payload = SupplierDtoMapper.toCreatePayload(
      supplier,
      shopId: shopId,
    );
    final raw = await _apiClient.post(
      ApiEndpoints.suppliers,
      data: payload,
      options: Options(headers: {'X-Idempotency-Key': _newIdempotencyKey()}),
    );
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
    final payload = SupplierDtoMapper.toUpdatePayload(
      supplier,
      shopId: shopId,
    );
    await _apiClient.patch(
      ApiEndpoints.supplierById(supplier.id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: payload,
    );

    if (supplier.customFields.isNotEmpty) {
      await _upsertFieldValuesInternal(
        shopId: shopId,
        supplierId: supplier.id,
        values: supplier.customFields,
      );
    }

    final refreshed = await getSupplierById(supplier.id);
    if (refreshed == null) {
      throw StateError('Supplier not found after update: ${supplier.id}');
    }
    return refreshed;
  }

  @override
  Future<SupplierModel> setSupplierActive(String supplierId, bool isActive) async {
    final shopId = _requireShopId();
    await _apiClient.patch(
      ApiEndpoints.supplierById(supplierId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: <String, dynamic>{'is_active': isActive},
    );
    final refreshed = await getSupplierById(supplierId);
    if (refreshed == null) {
      throw StateError('Supplier not found after status update: $supplierId');
    }
    return refreshed;
  }

  @override
  Future<void> deleteSupplier(String id) async {
    final shopId = _requireShopId();
    await _apiClient.delete(
      ApiEndpoints.supplierById(id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
  }

  @override
  Future<void> bulkDeleteSuppliers(List<String> ids) async {
    for (final id in ids) {
      await deleteSupplier(id);
    }
  }

  @override
  Future<int> bulkImportSuppliers(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return 0;
    _requireShopId();
    var imported = 0;
    for (final row in rows) {
      final name = '${row['name'] ?? row['Name'] ?? row['supplier_name'] ?? ''}'
          .trim();
      final phone =
          '${row['mobile_number'] ?? row['phone'] ?? row['Mobile'] ?? row['Phone'] ?? ''}'
              .trim();
      final emailRaw = '${row['email'] ?? row['Email'] ?? ''}'.trim();
      if (name.isEmpty || (phone.isEmpty && emailRaw.isEmpty)) continue;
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
      await createSupplier(sup);
      imported++;
    }
    if (imported == 0) {
      throw ArgumentError('No valid supplier rows to import.');
    }
    return imported;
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
    final purchaseId = entityId?.trim() ?? '';
    if (purchaseId.isEmpty) {
      throw const ApiException(
        statusCode: 501,
        title: 'Not Supported',
        message:
            'Direct balance edits are not supported. Record a payment against a specific purchase invoice instead.',
      );
    }
    if (amount <= 0) {
      throw ArgumentError('Payment amount must be greater than 0.');
    }
    await _apiClient.post(
      ApiEndpoints.purchaseClearOutstanding(purchaseId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: <String, dynamic>{
        'amount': amount,
        'payment_method': (paymentMethod ?? 'UPI').toUpperCase(),
        if (notes.trim().isNotEmpty) 'note': notes.trim(),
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
    // The Purchase Service maintains supplier outstanding/has_outstanding
    // server-side on create/edit/cancel/return, so no client-side delta is sent.
  }

  @override
  Future<List<SupplierLedgerEntry>> getSupplierLedger(String supplierId) async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      ApiEndpoints.purchasePaymentsBySupplier(supplierId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    final map = ApiResponseParser.extractMap(raw) ?? <String, dynamic>{};
    final payments = map['payments'];
    final items = payments is List
        ? payments.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : ApiResponseParser.extractList(raw);
    return SupplierDtoMapper.ledgerEntriesFromBackend(
      items,
      supplierId: supplierId,
    );
  }

  @override
  Future<void> appendLedgerEntry(SupplierLedgerEntry entry) async {
    if (entry.type == SupplierLedgerEntryType.payment ||
        entry.type == SupplierLedgerEntryType.purchase ||
        entry.type == SupplierLedgerEntryType.poReceipt ||
        entry.type == SupplierLedgerEntryType.purchaseReturnAdjusted ||
        entry.type == SupplierLedgerEntryType.purchaseReturnRefund) {
      // Ledger rows are generated by the Purchase Service; the payment itself
      // is recorded through `recordPayment` / clear-outstanding.
      return;
    }
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Direct supplier balance edits are not supported by the backend.',
    );
  }

  @override
  Future<void> moveSupplierHistory({
    required String fromSupplierId,
    required String toSupplierId,
    required String purchaseId,
  }) async {
    // Purchase edits reconcile supplier history server-side.
  }

  CustomFieldDefinition _customFieldFromApi(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final opts = rawOpts is List
        ? rawOpts
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList()
        : const <String>[];
    final key = (json['field_key'] ?? '').toString().trim();
    final display =
        (json['field_name'] ?? json['label_name'] ?? '').toString().trim();
    return CustomFieldDefinition(
      id: (json['id'] ?? '').toString(),
      fieldName: key.isNotEmpty ? key : display,
      labelName: key.isNotEmpty
          ? display
          : (json['label_name'] ?? display).toString(),
      type: CustomFieldType.fromString(
        (json['data_type'] ?? json['type'] ?? 'TEXT').toString(),
      ),
      required: json['is_required'] == true || json['required'] == true,
      visibleOnline: json['visible_online'] == true,
      options: opts,
    );
  }

  static String _backendDataType(CustomFieldType type) {
    switch (type) {
      case CustomFieldType.number:
        return 'NUMBER';
      case CustomFieldType.date:
        return 'DATE';
      case CustomFieldType.boolean:
        return 'BOOLEAN';
      case CustomFieldType.select:
        return 'DROPDOWN';
      case CustomFieldType.text:
        return 'TEXT';
    }
  }

  @override
  Future<List<CustomFieldDefinition>> getCustomFieldDefinitions() async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      ApiEndpoints.customFieldDefinitionsByShop(shopId),
      queryParameters: <String, dynamic>{'entity_type': 'supplier'},
    );
    return ApiResponseParser.extractList(raw)
        .map(_customFieldFromApi)
        .toList();
  }

  @override
  Future<CustomFieldDefinition> upsertCustomFieldDefinition(
    CustomFieldDefinition field,
  ) async {
    final shopId = _requireShopId();
    if (field.id.isNotEmpty) {
      throw const ApiException(
        statusCode: 501,
        title: 'Not Supported',
        message:
            'Editing custom field definitions is not supported by the inventq-utility-service API.',
      );
    }
    if (field.labelName.trim().isEmpty) {
      throw ArgumentError('Field label is required.');
    }
    final raw = await _apiClient.post(
      ApiEndpoints.customFieldDefinitions,
      data: <String, dynamic>{
        'shop_id': shopId,
        'entity_type': 'supplier',
        'field_name': field.labelName.trim(),
        'data_type': _backendDataType(field.type),
        'is_required': field.required,
        'visible_online': false,
        'options': field.type == CustomFieldType.select ? field.options : <String>[],
      },
    );
    final map = ApiResponseParser.extractMap(raw);
    if (map == null) {
      throw StateError('Invalid response while creating supplier custom field.');
    }
    return _customFieldFromApi(map);
  }

  @override
  Future<void> deleteCustomFieldDefinition(String fieldId) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Deleting custom field definitions is not supported by the inventq-utility-service API.',
    );
  }

  Future<void> _upsertFieldValuesInternal({
    required String shopId,
    required String supplierId,
    required List<CustomFieldValue> values,
  }) async {
    final nonEmpty =
        values.where((v) => v.value.trim().isNotEmpty).toList();
    if (nonEmpty.isEmpty) return;

    final defs = await getCustomFieldDefinitions();
    final idToKey = <String, String>{
      for (final d in defs)
        if (d.id.isNotEmpty && d.fieldName.isNotEmpty) d.id: d.fieldName,
    };

    final raw = await _apiClient.get(
      ApiEndpoints.customFieldValuesByEntity('supplier', supplierId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    final existing = ApiResponseParser.extractMap(raw)?['values'];
    final merged = existing is Map
        ? Map<String, dynamic>.from(existing)
        : <String, dynamic>{};

    for (final v in nonEmpty) {
      merged[idToKey[v.fieldId] ?? v.fieldId] = v.value.trim();
    }

    await _apiClient.post(
      ApiEndpoints.customFieldValues,
      data: <String, dynamic>{
        'shop_id': shopId,
        'entity_type': 'supplier',
        'entity_id': supplierId,
        'values': merged,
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
