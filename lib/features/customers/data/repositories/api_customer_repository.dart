import 'dart:math';
import 'package:dio/dio.dart';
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
/// `inventq-customer-service` (`/customers/*`), `inventq-order-service`
/// (orders, payments, clear-outstanding), and `inventq-utility-service`
/// (custom fields).
class ApiCustomerRepository implements ICustomerRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;

  const ApiCustomerRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
  }) : _apiClient = apiClient,
       _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for customer operation.');
    }
    return shopId;
  }

  String _newIdempotencyKey() {
    final rand = Random.secure();
    final suffix = List.generate(
      8,
      (_) => rand.nextInt(36).toRadixString(36),
    ).join();
    return 'mob-${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0.0;
  }

  Future<List<Map<String, dynamic>>> _readShopPages(
    String path,
    String shopId,
  ) async {
    const limit = 200;
    final rows = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (var offset = 0; ; offset += limit) {
      if (_shopIdGetter()?.trim() != shopId) {
        throw StateError(
          'The active shop changed while loading customer data.',
        );
      }
      final page = ApiResponseParser.extractList(
        await _apiClient.get(
          path,
          queryParameters: {'limit': limit, 'offset': offset},
        ),
      );
      if (_shopIdGetter()?.trim() != shopId) {
        throw StateError(
          'The active shop changed while loading customer data.',
        );
      }
      final previousCount = rows.length;
      for (final row in page) {
        final id = (row['id'] ?? row['order_id'])?.toString();
        if (id == null || id.isEmpty || seen.add(id)) rows.add(row);
      }
      if (page.length < limit || rows.length == previousCount) return rows;
    }
  }

  Future<Map<String, Map<String, dynamic>>> _orderStatsByCustomer(
    String shopId,
  ) async {
    final out = <String, Map<String, dynamic>>{};
    try {
      final orders = await _readShopPages(
        ApiEndpoints.ordersByShop(shopId),
        shopId,
      );
      for (final o in orders) {
        final cid = (o['customer_id'] ?? '').toString();
        if (cid.isEmpty) continue;
        final s = out.putIfAbsent(
          cid,
          () => <String, dynamic>{
            'total_outstanding': 0.0,
            'total_spent': 0.0,
            'orders_count': 0,
          },
        );
        s['total_outstanding'] =
            (s['total_outstanding'] as double) + _num(o['remaining_amount']);
        s['total_spent'] =
            (s['total_spent'] as double) + _num(o['grand_total']);
        s['orders_count'] = (s['orders_count'] as int) + 1;
      }
    } catch (_) {
      // Stats are an enrichment; the customer record itself is still returned.
    }
    return out;
  }

  @override
  Future<List<CustomerModel>> getCustomers({
    String? query,
    CustomerFilter filter = CustomerFilter.all,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final shopId = _requireShopId();
    final rows = await _readShopPages(
      ApiEndpoints.customersByShop(shopId),
      shopId,
    );
    final statsByCustomer = await _orderStatsByCustomer(shopId);
    if (_shopIdGetter()?.trim() != shopId) {
      throw StateError('The active shop changed while loading customer data.');
    }

    final items = rows
        .map(
          (e) => CustomerDtoMapper.fromBackendJson(
            e,
            statsJson: statsByCustomer[(e['id'] ?? '').toString()],
          ),
        )
        .where((c) => !c.isWalkIn)
        .toList();

    Iterable<CustomerModel> filtered = items;
    switch (filter) {
      case CustomerFilter.all:
        break;
      case CustomerFilter.active:
        filtered = filtered.where((c) => c.isActive);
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

    final q = query?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      filtered = filtered.where(
        (c) =>
            c.name.toLowerCase().contains(q) ||
            (c.phone?.toLowerCase().contains(q) ?? false) ||
            (c.email?.toLowerCase().contains(q) ?? false) ||
            (c.company?.toLowerCase().contains(q) ?? false) ||
            c.uiId.toLowerCase().contains(q),
      );
    }

    return filtered.toList();
  }

  Future<List<CustomFieldValue>> _customerCustomValues(
    String shopId,
    String customerId,
  ) async {
    try {
      final defs = await getCustomFieldDefinitions();
      final raw = await _apiClient.get(
        ApiEndpoints.customFieldValuesByEntity('customer', customerId),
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
  Future<CustomerModel?> getCustomerById(String id) async {
    final shopId = _requireShopId();
    dynamic raw;
    try {
      raw = await _apiClient.get(
        ApiEndpoints.customerById(id),
        queryParameters: <String, dynamic>{'shop_id': shopId},
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map == null || map.isEmpty) return null;

    final stats = (await _orderStatsByCustomer(shopId))[id];
    final customValues = await _customerCustomValues(shopId, id);
    return CustomerDtoMapper.fromBackendJson(
      map,
      customFields: customValues,
      statsJson: stats,
    );
  }

  @override
  Future<CustomerModel> createCustomer(CustomerModel customer) async {
    final shopId = _requireShopId();
    final payload = CustomerDtoMapper.toCreatePayload(customer, shopId: shopId);
    final raw = await _apiClient.post(
      ApiEndpoints.customers,
      data: payload,
      options: Options(headers: {'X-Idempotency-Key': _newIdempotencyKey()}),
    );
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
    final payload = CustomerDtoMapper.toUpdatePayload(customer, shopId: shopId);
    await _apiClient.patch(
      ApiEndpoints.customerById(customer.id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: payload,
    );

    if (customer.customFields.isNotEmpty) {
      await _upsertFieldValuesInternal(
        shopId: shopId,
        customerId: customer.id,
        values: customer.customFields,
      );
    }

    final refreshed = await getCustomerById(customer.id);
    if (refreshed == null) {
      throw StateError('Customer not found after update: ${customer.id}');
    }
    return refreshed;
  }

  @override
  Future<CustomerModel> setCustomerActive(String customerId, bool isActive) async {
    final shopId = _requireShopId();
    await _apiClient.patch(
      ApiEndpoints.customerById(customerId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: <String, dynamic>{'is_active': isActive},
    );
    final refreshed = await getCustomerById(customerId);
    if (refreshed == null) {
      throw StateError('Customer not found after status update: $customerId');
    }
    return refreshed;
  }

  @override
  Future<void> deleteCustomer(String id) async {
    final shopId = _requireShopId();
    await _apiClient.delete(
      ApiEndpoints.customerById(id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
  }

  @override
  Future<void> bulkDeleteCustomers(List<String> ids) async {
    for (final id in ids) {
      await deleteCustomer(id);
    }
  }

  @override
  Future<int> bulkImportCustomers(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return 0;
    _requireShopId();
    var imported = 0;
    for (final row in rows) {
      final name = '${row['name'] ?? row['Name'] ?? row['full_name'] ?? ''}'
          .trim();
      final phone = normalizeOptionalString(
        '${row['mobile_number'] ?? row['phone'] ?? row['Mobile'] ?? row['Phone'] ?? ''}',
      );
      final email = normalizeOptionalString(
        '${row['email'] ?? row['Email'] ?? ''}',
      );
      if (name.isEmpty || (phone == null && email == null)) continue;
      final limit =
          double.tryParse(
            '${row['credit_limit'] ?? row['Credit Limit'] ?? 0}',
          ) ??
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
            normalizeOptionalString(
              '${row['customer_type'] ?? row['Type'] ?? ''}',
            ) ??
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
        creditInfo: CreditInfo(enabled: limit > 0, limit: limit),
      );
      await createCustomer(model);
      imported++;
    }
    if (imported == 0) {
      throw ArgumentError('No valid customer rows to import.');
    }
    return imported;
  }

  @override
  Future<List<SaleRecordModel>> getCustomerOrders(String customerId) async {
    final shopId = _requireShopId();
    final rows = await _readShopPages(
      ApiEndpoints.ordersByShop(shopId),
      shopId,
    );
    final cleanCustomerId = customerId.trim();
    final orders =
        rows
            .where((e) => (e['customer_id'] ?? '').toString().trim() == cleanCustomerId)
            .map((e) => CustomerDtoMapper.saleOrderFromBackendJson(e))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return orders;
  }

  @override
  Future<List<CustomerLedgerEntry>> getClearingHistory(
    String customerId,
  ) async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      ApiEndpoints.orderPaymentsByCustomer(customerId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    final map = ApiResponseParser.extractMap(raw) ?? <String, dynamic>{};
    final payments = map['payments'];
    final items = payments is List
        ? payments
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : ApiResponseParser.extractList(raw);
    final entries =
        items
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
    final orderId = request.orderId.trim();
    if (orderId.isEmpty || orderId.startsWith('general-')) {
      throw const ApiException(
        statusCode: 501,
        title: 'Not Supported',
        message:
            'Legacy customer-level clearing is not supported. Clear outstanding against a specific order.',
      );
    }

    final method = request.paymentMethod.trim().toUpperCase();
    const allowed = {'CASH', 'UPI', 'BANK', 'CARD'};
    final paymentMethod = allowed.contains(method) ? method : 'CASH';
    final autoNotes =
        'Collected ₹${request.amount.toStringAsFixed(2)} via $paymentMethod for order ${request.invoiceNo}';
    final userNotes = request.notes?.trim() ?? '';
    final finalNotes = userNotes.isNotEmpty
        ? '$autoNotes - $userNotes'
        : autoNotes;

    await _apiClient.post(
      ApiEndpoints.orderClearOutstanding(orderId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: <String, dynamic>{
        'amount': request.amount,
        'payment_method': paymentMethod,
        'note': finalNotes,
      },
    );

    final refreshed = await getCustomerById(request.customerId);
    if (refreshed == null) {
      throw StateError(
        'Customer not found after payment: ${request.customerId}',
      );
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
    // Order checkout already updates the customer's outstanding server-side;
    // direct customer balance edits are not supported by the backend.
  }

  @override
  Future<List<CustomFieldDefinition>> getCustomFieldDefinitions() async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      ApiEndpoints.customFieldDefinitionsByShop(shopId),
      queryParameters: <String, dynamic>{'entity_type': 'customer'},
    );
    return ApiResponseParser.extractList(
      raw,
    ).map(CustomerDtoMapper.customFieldDefFromJson).toList();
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
        'entity_type': 'customer',
        'field_name': field.labelName.trim(),
        'data_type': _backendDataType(field.type),
        'is_required': field.required,
        'visible_online': false,
        'options': field.type == CustomFieldType.select
            ? field.options
            : <String>[],
      },
    );
    final map = ApiResponseParser.extractMap(raw);
    if (map == null) {
      throw StateError(
        'Invalid response while creating customer custom field.',
      );
    }
    return CustomerDtoMapper.customFieldDefFromJson(map);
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
    required String customerId,
    required List<CustomFieldValue> values,
  }) async {
    final nonEmpty = values.where((v) => v.value.trim().isNotEmpty).toList();
    if (nonEmpty.isEmpty) return;

    final defs = await getCustomFieldDefinitions();
    final idToKey = <String, String>{
      for (final d in defs)
        if (d.id.isNotEmpty && d.fieldName.isNotEmpty) d.id: d.fieldName,
    };

    final raw = await _apiClient.get(
      ApiEndpoints.customFieldValuesByEntity('customer', customerId),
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
        'entity_type': 'customer',
        'entity_id': customerId,
        'values': merged,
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
