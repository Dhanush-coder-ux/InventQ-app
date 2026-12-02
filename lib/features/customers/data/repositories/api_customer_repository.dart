import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../mappers/customer_dto_mapper.dart';
import '../models/custom_field.dart';
import '../models/customer_ledger_model.dart';
import '../models/customer_model.dart';
import 'customer_repository.dart';

/// Live API implementation of [ICustomerRepository] backed by
/// `Hyperlocal-Customer-Service`, `Hyperlocal-Order-Service`, and
/// `Hyperlocal-Gateway`.
class ApiCustomerRepository implements ICustomerRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;

  const ApiCustomerRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
        _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for customer operation.');
    }
    return shopId;
  }

  @override
  Future<List<CustomerModel>> getCustomers({
    String? query,
    CustomerFilter filter = CustomerFilter.all,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final shopId = _requireShopId();
    final q = query?.trim() ?? '';
    final params = <String, dynamic>{
      'limit': 200,
      'offset': 1,
      if (q.isNotEmpty) 'q': q,
      if (filter == CustomerFilter.outstanding) 'exclude_non_outstanding': true,
      if (filter == CustomerFilter.cleared) 'exclude_outstanding': true,
      if (fromDate != null)
        'from_date': fromDate.toIso8601String().split('T').first,
      if (toDate != null)
        'to_date': toDate.toIso8601String().split('T').first,
    };

    final raw = await _apiClient.get(
      '${ApiEndpoints.customers}/by/shop/$shopId',
      queryParameters: params,
    );

    final items = ApiResponseParser.extractList(raw)
        .map((e) => CustomerDtoMapper.fromBackendJson(e))
        .where((c) => !c.isWalkIn)
        .toList();

    Iterable<CustomerModel> filtered = items;
    switch (filter) {
      case CustomerFilter.all:
        break;
      case CustomerFilter.outstanding:
        filtered = filtered.where((c) => c.hasOutstanding);
        break;
      case CustomerFilter.cleared:
        filtered = filtered.where((c) => !c.hasOutstanding);
        break;
      case CustomerFilter.creditEnabled:
        filtered = filtered.where((c) => c.creditInfo.enabled);
        break;
    }

    if (fromDate != null) {
      final start = DateTime(fromDate.year, fromDate.month, fromDate.day);
      filtered = filtered.where(
        (c) => c.createdAt == null || !c.createdAt!.isBefore(start),
      );
    }
    if (toDate != null) {
      final end = DateTime(toDate.year, toDate.month, toDate.day, 23, 59, 59);
      filtered = filtered.where(
        (c) => c.createdAt == null || !c.createdAt!.isAfter(end),
      );
    }

    if (q.isNotEmpty) {
      final lower = q.toLowerCase();
      filtered = filtered.where(
        (c) =>
            c.name.toLowerCase().contains(lower) ||
            (c.phone?.toLowerCase().contains(lower) ?? false) ||
            (c.email?.toLowerCase().contains(lower) ?? false) ||
            (c.company?.toLowerCase().contains(lower) ?? false) ||
            c.uiId.toLowerCase().contains(lower),
      );
    }

    return filtered.toList();
  }

  @override
  Future<CustomerModel?> getCustomerById(String id) async {
    final shopId = _requireShopId();
    dynamic raw;
    try {
      raw = await _apiClient.get(
        '${ApiEndpoints.customers}/by/id/$shopId/$id',
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map == null || map.isEmpty) return null;

    List<CustomFieldValue>? customValues;
    try {
      final cfRaw = await _apiClient.get(
        '${ApiEndpoints.customerCustomFields}/values/$shopId/$id',
      );
      final cfList = ApiResponseParser.extractList(cfRaw);
      customValues = cfList
          .map((e) => CustomerDtoMapper.customFieldValueFromJson(e))
          .toList();
    } catch (_) {
      // Custom fields are optional per customer.
    }

    return CustomerDtoMapper.fromBackendJson(map, customFields: customValues);
  }

  @override
  Future<CustomerModel> createCustomer(CustomerModel customer) async {
    final shopId = _requireShopId();
    final defs = customer.customFields.isEmpty
        ? const <CustomFieldDefinition>[]
        : await getCustomFieldDefinitions();

    final payload = CustomerDtoMapper.toCreatePayload(
      customer,
      shopId: shopId,
      definitions: defs,
    );
    final raw = await _apiClient.post(ApiEndpoints.customers, data: payload);
    final savedMap = ApiResponseParser.extractMap(raw);
    if (savedMap == null) {
      throw StateError('Invalid response returned while creating customer.');
    }
    final created = CustomerDtoMapper.fromBackendJson(savedMap);

    if (customer.customFields.isNotEmpty && created.id.isNotEmpty) {
      await _upsertFieldValuesInternal(
        shopId: shopId,
        customerId: created.id,
        values: customer.customFields,
      );
      final refreshed = await getCustomerById(created.id);
      if (refreshed != null) return refreshed;
    }
    return created;
  }

  @override
  Future<CustomerModel> updateCustomer(CustomerModel customer) async {
    final shopId = _requireShopId();
    final defs = customer.customFields.isEmpty
        ? const <CustomFieldDefinition>[]
        : await getCustomFieldDefinitions();

    final payload = CustomerDtoMapper.toUpdatePayload(
      customer,
      shopId: shopId,
      definitions: defs,
    );
    final raw = await _apiClient.put(ApiEndpoints.customers, data: payload);
    final savedMap = ApiResponseParser.extractMap(raw);
    if (savedMap == null) {
      throw StateError('Invalid response returned while updating customer.');
    }

    if (customer.customFields.isNotEmpty) {
      await _upsertFieldValuesInternal(
        shopId: shopId,
        customerId: customer.id,
        values: customer.customFields,
      );
    }

    final refreshed = await getCustomerById(customer.id);
    return refreshed ?? CustomerDtoMapper.fromBackendJson(savedMap);
  }

  @override
  Future<void> deleteCustomer(String id) async {
    final shopId = _requireShopId();
    await _apiClient.delete('${ApiEndpoints.customers}/$shopId/$id');
  }

  @override
  Future<void> bulkDeleteCustomers(List<String> ids) async {
    final clean = ids.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (clean.isEmpty) return;
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.customers}/$shopId/bulk-delete',
      data: {'ids': clean},
    );
  }

  @override
  Future<int> bulkImportCustomers(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return 0;
    final shopId = _requireShopId();
    final payloads = <Map<String, dynamic>>[];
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
      final model = CustomerModel(
        id: '',
        uiId: '',
        name: name,
        phone: phone,
        email: email,
        company: normalizeOptionalString(
          '${row['company'] ?? row['Company'] ?? ''}',
        ),
        customerType:
            normalizeOptionalString('${row['customer_type'] ?? row['Type'] ?? ''}') ??
                'Normal',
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
      );
      payloads.add(
        CustomerDtoMapper.toCreatePayload(model, shopId: shopId),
      );
    }
    if (payloads.isEmpty) {
      throw ArgumentError('No valid customer rows to import.');
    }
    await _apiClient.post(
      '${ApiEndpoints.customers}/bulk',
      data: {'shop_id': shopId, 'customers': payloads},
    );
    return payloads.length;
  }

  @override
  Future<List<SaleRecordModel>> getCustomerOrders(String customerId) async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      '${ApiEndpoints.orders}/by/customer/$shopId/$customerId',
    );
    final items = ApiResponseParser.extractList(raw);
    final orders = items
        .map((e) => CustomerDtoMapper.saleOrderFromBackendJson(e))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return orders;
  }

  @override
  Future<List<CustomerLedgerEntry>> getClearingHistory(String customerId) async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      '${ApiEndpoints.customers}/cleared-histories/by/id/$shopId/$customerId',
    );
    final items = ApiResponseParser.extractList(raw);
    final entries = items
        .map(
          (e) => CustomerDtoMapper.ledgerEntryFromBackendJson(
            e,
            fallbackCustomerId: customerId,
          ),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  @override
  Future<CustomerModel> recordPayment(PaymentCollectionRequest request) async {
    if (request.amount <= 0) {
      throw ArgumentError('Payment amount must be greater than zero.');
    }
    final shopId = _requireShopId();
    final method = request.paymentMethod.trim().toUpperCase();
    final autoNotes =
        'Collected ₹${request.amount.toStringAsFixed(2)} via $method for order ${request.invoiceNo}';
    final userNotes = request.notes?.trim() ?? '';
    final finalNotes =
        userNotes.isNotEmpty ? '$autoNotes - $userNotes' : autoNotes;

    await _apiClient.post(
      '${ApiEndpoints.customers}/outstanding/clear',
      data: {
        'shop_id': shopId,
        'customer_id': request.customerId,
        'id': request.customerId,
        'payment_infos': [
          {
            'method': method,
            'amount': request.amount,
          },
        ],
        'invoice_no': request.invoiceNo,
        'entity_id': request.orderId,
        'notes': finalNotes,
      },
    );

    // Best-effort sync to order status, matching React RecordPaymentModal.tsx.
    if (request.orderId.isNotEmpty &&
        !request.orderId.startsWith('general-')) {
      try {
        bool fullySettled;
        if (request.orderOutstanding != null) {
          fullySettled = request.amount >= (request.orderOutstanding! - 0.005);
        } else {
          final cust = await getCustomerById(request.customerId);
          fullySettled = cust != null && cust.outstanding <= 0.005;
        }
        await _apiClient.put(
          '${ApiEndpoints.orders}/status',
          data: {
            'id': request.orderId,
            'shop_id': shopId,
            'additional_infos': {
              'payment_cleared': fullySettled,
              'cleared_status': fullySettled ? 'PAID' : 'PARTIAL',
              'last_cleared_amount': request.amount,
              'last_cleared_method': method,
            },
          },
        );
      } catch (_) {
        // Order status sync failure must not fail payment collection.
      }
    }

    final refreshed = await getCustomerById(request.customerId);
    if (refreshed == null) {
      throw StateError('Customer not found after payment: ${request.customerId}');
    }
    return refreshed;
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
    if (customerId == 'walk-in' || creditAmount <= 0) return;
    final shopId = _requireShopId();

    await _apiClient.post(
      '${ApiEndpoints.customers}/outstanding/add',
      data: {
        'id': customerId,
        'customer_id': customerId,
        'shop_id': shopId,
        'outstanding_infos': {'amount': creditAmount},
        'type': 'INCREMENT',
        'payment_infos': [
          if (paidAmount > 0) {'method': 'CASH', 'amount': paidAmount},
          {'method': 'ON_CREDIT', 'amount': creditAmount},
        ],
        'cleared_amount': paidAmount,
        'total_amount': totalAmount,
        'entity_name': 'SALES',
        'entity_id': orderId,
        'invoice_no': invoiceNo,
        'notes': (notes != null && notes.trim().isNotEmpty)
            ? notes.trim()
            : 'Billed (On Credit) for order $invoiceNo',
        'is_initial': true,
      },
    );
  }

  @override
  Future<List<CustomFieldDefinition>> getCustomFieldDefinitions() async {
    final shopId = _requireShopId();
    try {
      final raw = await _apiClient.get(
        '${ApiEndpoints.customerCustomFields}/$shopId',
      );
      return ApiResponseParser.extractList(raw)
          .map((e) => CustomerDtoMapper.customFieldDefFromJson(e))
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
          'Cannot change field type for "${existing.labelName}" because it already has saved values.',
        );
      }
      await _apiClient.put(
        ApiEndpoints.customerCustomFields,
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
      final updatedList = await getCustomFieldDefinitions();
      return updatedList.firstWhere(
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
      ApiEndpoints.customerCustomFields,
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
    final createdList = ApiResponseParser.extractList(raw)
        .map((e) => CustomerDtoMapper.customFieldDefFromJson(e))
        .toList();
    if (createdList.isNotEmpty) return createdList.first;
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
        'Cannot delete "${existing.labelName}" because it already contains saved values.',
      );
    }
    await _apiClient.delete(
      '${ApiEndpoints.customerCustomFields}/$shopId/$fieldId',
    );
  }

  Future<void> _upsertFieldValuesInternal({
    required String shopId,
    required String customerId,
    required List<CustomFieldValue> values,
  }) async {
    final nonEmpty = values
        .where((v) => v.value.trim().isNotEmpty)
        .map((v) => {'field_id': v.fieldId, 'value': v.value.trim()})
        .toList();
    if (nonEmpty.isEmpty) return;

    await _apiClient.post(
      '${ApiEndpoints.customerCustomFields}/values',
      data: {
        'shop_id': shopId,
        'customer_id': customerId,
        'value_infos': nonEmpty,
      },
    );
  }

  @override
  Future<CustomerModel> upsertCustomFieldValues(
    String customerId,
    List<CustomFieldValue> values,
  ) async {
    final shopId = _requireShopId();
    await _upsertFieldValuesInternal(
      shopId: shopId,
      customerId: customerId,
      values: values,
    );
    final refreshed = await getCustomerById(customerId);
    if (refreshed == null) {
      throw StateError('Customer not found: $customerId');
    }
    return refreshed;
  }
}
