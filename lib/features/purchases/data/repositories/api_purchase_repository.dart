import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../customers/data/models/custom_field.dart';
import '../../utils/purchase_calculator.dart';
import '../mappers/purchase_dto_mapper.dart';
import '../models/purchase_model.dart';
import 'purchase_repository.dart';

/// Live API implementation of [IPurchaseRepository] backed by
/// `Hyperlocal-Purchase-Service` and `Hyperlocal-Gateway`.
class ApiPurchaseRepository implements IPurchaseRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;
  final List<PurchaseLocalDraft> _localDrafts = [];

  ApiPurchaseRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
        _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for purchase operation.');
    }
    return shopId;
  }

  String _paymentStatusApi(PurchasePaymentStatus status) {
    switch (status) {
      case PurchasePaymentStatus.paid:
        return 'PAID';
      case PurchasePaymentStatus.partial:
        return 'PARTIAL';
      case PurchasePaymentStatus.pending:
        return 'PENDING';
      case PurchasePaymentStatus.cancelled:
        return 'CANCELED';
      case PurchasePaymentStatus.draft:
        return 'DRAFT';
    }
  }

  String _statusApi(PurchaseStatus status) {
    switch (status) {
      case PurchaseStatus.draft:
        return 'DRAFT';
      case PurchaseStatus.completed:
        return 'COMPLETED';
      case PurchaseStatus.cancelled:
        return 'CANCELED';
      case PurchaseStatus.pending:
        return 'PENDING';
      case PurchaseStatus.partial:
        return 'PARTIAL';
    }
  }

  double _round2(double v) => (v * 100).round() / 100.0;

  @override
  Future<List<PurchaseModel>> getPurchases({PurchaseFilterModel? filter}) async {
    final shopId = _requireShopId();
    final q = filter?.searchQuery.trim() ?? '';
    final params = <String, dynamic>{
      'limit': 200,
      'offset': 1,
      if (q.isNotEmpty) 'q': q,
      if (filter?.supplierId != null && filter!.supplierId!.trim().isNotEmpty)
        'supplier_id': filter.supplierId!.trim(),
      if (filter?.status != null) 'status': _statusApi(filter!.status!),
      if (filter?.paymentStatus != null)
        'payment_status': _paymentStatusApi(filter!.paymentStatus!),
      if (filter?.paymentMethod != null &&
          filter!.paymentMethod != PurchasePaymentMethod.none)
        'payment_method': filter.paymentMethod!.apiValue,
      if (filter?.kpiTab == PurchaseKpiTab.outstanding) 'outstanding': true,
      if (filter?.fromDate != null)
        'from_date': filter!.fromDate!.toIso8601String().split('T').first,
      if (filter?.toDate != null)
        'to_date': filter!.toDate!.toIso8601String().split('T').first,
    };

    final raw = await _apiClient.get(
      '${ApiEndpoints.purchases}/by/shop/$shopId',
      queryParameters: params,
    );

    Iterable<PurchaseModel> result = ApiResponseParser.extractList(raw)
        .map((e) => PurchaseDtoMapper.fromBackendJson(e));

    if (filter != null) {
      if (filter.kpiTab == PurchaseKpiTab.outstanding) {
        result = result.where((p) => p.effectiveOutstanding > 0.009);
      } else if (filter.kpiTab == PurchaseKpiTab.returns) {
        result = result.where(
          (p) => p.hasReturns || p.type == PurchaseRecordType.purchaseReturn,
        );
      }

      if (q.isNotEmpty) {
        final lower = q.toLowerCase();
        result = result.where(
          (p) =>
              p.uiId.toLowerCase().contains(lower) ||
              p.invoiceNo.toLowerCase().contains(lower) ||
              p.supplierName.toLowerCase().contains(lower) ||
              p.items.any((i) => i.name.toLowerCase().contains(lower)),
        );
      }
      if (filter.status != null) {
        result = result.where((p) => p.status == filter.status);
      }
      if (filter.paymentStatus != null) {
        result = result.where((p) => p.paymentStatus == filter.paymentStatus);
      }
      if (filter.supplierId != null && filter.supplierId!.isNotEmpty) {
        result = result.where((p) => p.supplierId == filter.supplierId);
      }
      if (filter.paymentMethod != null) {
        result = result.where((p) => p.paymentMethod == filter.paymentMethod);
      }
      if (filter.fromDate != null) {
        final start = DateTime(
          filter.fromDate!.year,
          filter.fromDate!.month,
          filter.fromDate!.day,
        );
        result = result.where((p) => !p.purchaseDate.isBefore(start));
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
        result = result.where((p) => !p.purchaseDate.isAfter(end));
      }
    }

    final list = result.toList()
      ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
    return list;
  }

  @override
  Future<List<PurchaseModel>> getPurchaseOrders({
    String? searchQuery,
    PurchaseStatus? status,
  }) async {
    final shopId = _requireShopId();
    final q = searchQuery?.trim() ?? '';
    final raw = await _apiClient.get(
      '${ApiEndpoints.purchases}/by/shop/$shopId',
      queryParameters: {
        'view': 'PO_VIEW',
        'limit': 200,
        'offset': 1,
        if (q.isNotEmpty) 'q': q,
        if (status != null) 'status': _statusApi(status),
      },
    );
    Iterable<PurchaseModel> result = ApiResponseParser.extractList(raw)
        .map((e) => PurchaseDtoMapper.fromBackendJson(e))
        .where(
          (p) =>
              p.type == PurchaseRecordType.poCreate ||
              p.type == PurchaseRecordType.poUpdate,
        );
    if (status != null) {
      result = result.where((p) => p.status == status);
    }
    final lowerQ = q.toLowerCase();
    if (lowerQ.isNotEmpty) {
      result = result.where(
        (p) =>
            p.uiId.toLowerCase().contains(lowerQ) ||
            p.invoiceNo.toLowerCase().contains(lowerQ) ||
            p.supplierName.toLowerCase().contains(lowerQ) ||
            p.items.any((i) => i.name.toLowerCase().contains(lowerQ)),
      );
    }
    return result.toList()
      ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
  }

  @override
  Future<List<PurchaseModel>> getPurchasesBySupplier(String supplierId) async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get(
      '${ApiEndpoints.purchases}/by/supplier/$shopId/$supplierId',
      queryParameters: const {
        'limit': 200,
        'offset': 1,
        'exclude_cancel': false,
      },
    );
    return ApiResponseParser.extractList(raw)
        .map((e) => PurchaseDtoMapper.fromBackendJson(e))
        .toList()
      ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
  }

  @override
  Future<PurchaseModel?> getPurchaseById(String id) async {
    final shopId = _requireShopId();
    dynamic raw;
    try {
      raw = await _apiClient.get('${ApiEndpoints.purchases}/by/id/$shopId/$id');
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map == null || map.isEmpty) return null;

    List<CustomFieldValue>? customValues;
    try {
      final cfRaw = await _apiClient.get(
        '${ApiEndpoints.purchaseCustomFields}/values/$shopId/$id',
      );
      customValues = ApiResponseParser.extractList(cfRaw)
          .map((e) => CustomFieldValue.fromJson(e))
          .toList();
    } catch (_) {
      // Custom fields are optional per purchase.
    }

    return PurchaseDtoMapper.fromBackendJson(map, customFields: customValues);
  }

  void _validateCommon(PurchaseModel purchase) {
    if (purchase.supplierId.trim().isEmpty) {
      throw ArgumentError('Please select a supplier.');
    }
    if (purchase.items.isEmpty) {
      throw ArgumentError('Please add at least one product item.');
    }
    for (final item in purchase.items) {
      if (item.mrp != null &&
          item.mrp! > 0 &&
          item.sellingPrice > item.mrp! + 0.001) {
        throw ArgumentError(
          'Selling price (₹${item.sellingPrice.toStringAsFixed(2)}) cannot exceed MRP (₹${item.mrp!.toStringAsFixed(2)}) for "${item.name}".',
        );
      }
    }
  }

  @override
  Future<PurchaseModel> createDirectPurchase(PurchaseModel purchase) async {
    _validateCommon(purchase);
    final shopId = _requireShopId();
    final defs = purchase.customFields.isEmpty
        ? const <CustomFieldDefinition>[]
        : await getPurchaseCustomFields();

    final payload = PurchaseDtoMapper.toCreatePayload(
      purchase,
      shopId: shopId,
      typeOverride: 'DIRECT',
      definitions: defs,
    );
    final raw = await _apiClient.post(ApiEndpoints.purchases, data: payload);
    final savedMap = ApiResponseParser.extractMap(raw);
    // COMPLETED purchases return 202 Accepted without `data` (async Saga);
    // DRAFT purchases return `data` with generated ID.
    if (savedMap != null && savedMap['id'] != null) {
      final mapped = PurchaseDtoMapper.fromBackendJson(savedMap);
      if (purchase.customFields.isNotEmpty) {
        await _upsertFieldValuesInternal(
          shopId: shopId,
          purchaseId: mapped.id,
          values: purchase.customFields,
        );
      }
      return mapped;
    }

    if (purchase.invoiceNo.trim().isNotEmpty) {
      try {
        final list = await getPurchases(
          filter: PurchaseFilterModel(
            searchQuery: purchase.invoiceNo.trim(),
            supplierId: purchase.supplierId,
          ),
        );
        final match = list.cast<PurchaseModel?>().firstWhere(
              (p) =>
                  p?.invoiceNo.toLowerCase() ==
                  purchase.invoiceNo.trim().toLowerCase(),
              orElse: () => null,
            );
        if (match != null) return match;
      } catch (_) {}
    }

    return purchase.copyWith(updatedAt: DateTime.now());
  }

  @override
  Future<PurchaseModel> updateDirectPurchase(PurchaseModel purchase) async {
    _validateCommon(purchase);
    final shopId = _requireShopId();
    final defs = purchase.customFields.isEmpty
        ? const <CustomFieldDefinition>[]
        : await getPurchaseCustomFields();

    final payload = PurchaseDtoMapper.toUpdatePayload(
      purchase,
      shopId: shopId,
      typeOverride: 'DIRECT',
      definitions: defs,
    );
    await _apiClient.put(ApiEndpoints.purchases, data: payload);

    if (purchase.customFields.isNotEmpty) {
      await _upsertFieldValuesInternal(
        shopId: shopId,
        purchaseId: purchase.id,
        values: purchase.customFields,
      );
    }

    final refreshed = await getPurchaseById(purchase.id);
    return refreshed ?? purchase.copyWith(updatedAt: DateTime.now());
  }

  @override
  Future<PurchaseModel> cancelPurchase(String purchaseId) async {
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.purchases}/cancel',
      data: {
        'id': purchaseId,
        'shop_id': shopId,
      },
    );
    final refreshed = await getPurchaseById(purchaseId);
    if (refreshed != null) return refreshed;
    throw StateError('Purchase not found after cancel: $purchaseId');
  }

  @override
  Future<void> deleteDraftPurchase(String purchaseId) async {
    final shopId = _requireShopId();
    await _apiClient.delete('${ApiEndpoints.purchases}/$shopId/$purchaseId');
  }

  @override
  Future<PurchaseModel> createPurchaseOrder(PurchaseModel po) async {
    _validateCommon(po);
    final shopId = _requireShopId();
    final defs = po.customFields.isEmpty
        ? const <CustomFieldDefinition>[]
        : await getPurchaseCustomFields();

    final payload = PurchaseDtoMapper.toCreatePayload(
      po,
      shopId: shopId,
      typeOverride: 'PO_CREATE',
      definitions: defs,
    );
    final raw = await _apiClient.post(ApiEndpoints.purchases, data: payload);
    final savedMap = ApiResponseParser.extractMap(raw);
    if (savedMap != null && savedMap['id'] != null) {
      return PurchaseDtoMapper.fromBackendJson(savedMap);
    }
    return po.copyWith(type: PurchaseRecordType.poCreate);
  }

  @override
  Future<PurchaseModel> updatePurchaseOrder(PurchaseModel po) async {
    _validateCommon(po);
    final shopId = _requireShopId();
    final payload = PurchaseDtoMapper.toUpdatePayload(
      po,
      shopId: shopId,
      typeOverride: 'PO_CREATE',
    );
    await _apiClient.put(ApiEndpoints.purchases, data: payload);
    final refreshed = await getPurchaseById(po.id);
    return refreshed ?? po.copyWith(updatedAt: DateTime.now());
  }

  @override
  Future<PurchaseModel> createProductionEntry(
    PurchaseModel production, {
    required String location,
    required String supervisor,
    required String referenceNo,
    required String batchNo,
    required String productionStatus,
    required Map<String, double> productionCosts,
  }) async {
    if (production.items.isEmpty) {
      throw ArgumentError('Add at least one finished product.');
    }
    if (batchNo.trim().isEmpty) {
      throw ArgumentError('Production batch number is required.');
    }
    final shopId = _requireShopId();
    final payload = PurchaseDtoMapper.toProductionPayload(
      production,
      shopId: shopId,
      location: location,
      supervisor: supervisor,
      referenceNo: referenceNo,
      batchNo: batchNo,
      productionStatus: productionStatus,
      productionCosts: productionCosts,
    );
    final raw = await _apiClient.post(ApiEndpoints.purchases, data: payload);
    final map = ApiResponseParser.extractMap(raw);
    if (map != null && map['id'] != null) {
      return PurchaseDtoMapper.fromBackendJson(map);
    }
    return production.copyWith(
      type: PurchaseRecordType.production,
      supplierId: 'INTERNAL_PRODUCTION',
      supplierName: 'Internal Workshop',
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<PurchaseModel> receiveGoodsReceipt({
    required String poId,
    required GrnReceiptLogModel receipt,
    PurchaseStatus? manualStatusOverride,
  }) async {
    final shopId = _requireShopId();
    final po = await getPurchaseById(poId);
    if (po == null) {
      throw StateError('Purchase Order not found: $poId');
    }

    final receivingNow = <String, double>{};
    for (final recItem in receipt.items) {
      if (recItem.quantity <= 0) continue;
      receivingNow[recItem.id] = recItem.quantity;
    }
    if (receivingNow.isEmpty) {
      throw ArgumentError('Enter received quantity for at least one item.');
    }

    final derivedStatus = manualStatusOverride ??
        PurchaseCalculator.derivePoStatus(
          po.items,
          receivingNowByItemId: receivingNow,
        );

    final grnPurchase = PurchaseModel(
      id: receipt.id,
      type: PurchaseRecordType.poUpdate,
      status: derivedStatus,
      supplierId: po.supplierId,
      supplierName: po.supplierName,
      invoiceNo: receipt.invoiceNo ?? po.invoiceNo,
      poReference: po.uiId,
      linkedPoId: po.id,
      purchaseDate: receipt.receiptDate,
      gstMode: po.gstMode,
      isGstRegistered: po.isGstRegistered,
      subtotal: receipt.subtotal,
      totalGst: receipt.gstAmount,
      grandTotal: receipt.grandTotal,
      paidAmount: receipt.paidAmount,
      paymentMethod: receipt.paymentMethod,
      warehouse: receipt.warehouse,
      notes: receipt.notes,
      items: receipt.items.where((i) => i.quantity > 0).toList(),
      createdAt: receipt.receiptDate,
      updatedAt: receipt.receiptDate,
    );

    final payload = PurchaseDtoMapper.toCreatePayload(
      grnPurchase,
      shopId: shopId,
      typeOverride: 'PO_UPDATE',
    )..addAll({
        'purchase_id': po.id,
        'po_id': po.id,
      });

    await _apiClient.post(ApiEndpoints.purchases, data: payload);
    final refreshed = await getPurchaseById(po.id);
    return refreshed ?? po.copyWith(status: derivedStatus);
  }

  @override
  Future<PurchaseModel> recordPayment({
    required String supplierId,
    required String purchaseId,
    required double amount,
    required PurchasePaymentMethod method,
    String? referenceNo,
    String? notes,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('Payment amount must be greater than 0.');
    }
    final shopId = _requireShopId();
    final purchase = await getPurchaseById(purchaseId);

    await _apiClient.put(
      '${ApiEndpoints.purchases}/payment',
      data: {
        'purchase_id': purchaseId,
        'id': purchaseId,
        'shop_id': shopId,
        'supplier_id': supplierId,
        'amount': _round2(amount),
        'payment_method': method.apiValue,
        if (purchase != null && purchase.invoiceNo.isNotEmpty)
          'invoice_no': purchase.invoiceNo,
        if (referenceNo != null && referenceNo.trim().isNotEmpty)
          'reference_no': referenceNo.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );

    final refreshed = await getPurchaseById(purchaseId);
    if (refreshed != null) return refreshed;
    if (purchase != null) {
      return purchase.copyWith(
        paidAmount: _round2(purchase.paidAmount + amount),
        paymentMethod: method,
        updatedAt: DateTime.now(),
      );
    }
    throw StateError('Purchase not found after recording payment: $purchaseId');
  }

  @override
  Future<PurchaseReturnModel> createPurchaseReturn({
    required String purchaseId,
    required List<PurchaseReturnItemModel> items,
    required String reason,
    String? notes,
    PurchasePaymentMethod? refundMethod,
  }) async {
    final shopId = _requireShopId();
    final nonZero = items.where((i) => i.returnedQty > 0).toList();
    if (nonZero.isEmpty) {
      throw ArgumentError('Select at least one item to return.');
    }

    final purchase = await getPurchaseById(purchaseId);
    if (purchase == null) {
      throw StateError('Purchase not found: $purchaseId');
    }
    if (!purchase.canReturn) {
      throw StateError(
        'Returns cannot be recorded for cancelled or draft purchases.',
      );
    }

    final totalBase = _round2(nonZero.fold(0.0, (s, i) => s + i.baseAmount));
    final totalGst = _round2(nonZero.fold(0.0, (s, i) => s + i.gstAmount));
    final returnValue = _round2(nonZero.fold(0.0, (s, i) => s + i.lineReturnTotal));
    final settlement = PurchaseCalculator.calculateReturnSettlement(
      returnValue: returnValue,
      purchaseOutstanding: purchase.effectiveOutstanding,
    );

    if (settlement.cashRefund > 0 &&
        (refundMethod == null || refundMethod == PurchasePaymentMethod.none)) {
      throw ArgumentError(
        'Please select a refund method for the ₹${settlement.cashRefund.toStringAsFixed(2)} refund.',
      );
    }

    final methodStr = (refundMethod ?? PurchasePaymentMethod.cash).apiValue;

    await _apiClient.post(
      ApiEndpoints.purchaseReturns,
      data: {
        'purchase_id': purchaseId,
        'shop_id': shopId,
        'payment_infos': {
          'mode': methodStr,
          'method': methodStr,
          'payment_method': methodStr,
          'type': methodStr,
          'reason': reason.trim(),
          'return_value': returnValue,
          'adjusted_against_outstanding': settlement.adjustedAgainstOutstanding,
          'cash_refund': settlement.cashRefund,
          'gst_amount': totalGst,
          'total_gst_amount': totalGst,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        },
        'items': nonZero
            .map(
              (r) => {
                'purchase_item_id': r.purchaseItemId,
                'quantity': r.returnedQty,
                'unit': r.unit,
                'reason': reason.trim(),
                'buy_price': r.unitBuyPrice,
                'gst': '${r.gstRate.toStringAsFixed(r.gstRate % 1 == 0 ? 0 : 2)}%',
                'gst_rate': r.gstRate,
                'gst_amount': _round2(r.gstAmount),
              },
            )
            .toList(),
      },
    );

    final refreshed = await getPurchaseById(purchaseId);
    if (refreshed != null && refreshed.returns.isNotEmpty) {
      return refreshed.returns.first;
    }

    return PurchaseReturnModel(
      id: 'pret-${DateTime.now().microsecondsSinceEpoch}',
      uiId: 'PRET-${purchase.uiId}',
      purchaseId: purchaseId,
      supplierId: purchase.supplierId,
      status: 'COMPLETED',
      reason: reason.trim(),
      notes: notes?.trim(),
      items: nonZero,
      baseAmount: totalBase,
      gstAmount: totalGst,
      returnValue: returnValue,
      adjustedAgainstOutstanding: settlement.adjustedAgainstOutstanding,
      cashRefund: settlement.cashRefund,
      refundMethod: settlement.cashRefund > 0 ? refundMethod : null,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<List<CustomFieldDefinition>> getPurchaseCustomFields() async {
    final shopId = _requireShopId();
    try {
      final raw = await _apiClient.get(
        '${ApiEndpoints.purchaseCustomFields}/$shopId',
      );
      return ApiResponseParser.extractList(raw)
          .map((e) => CustomFieldDefinition.fromJson(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<CustomFieldDefinition> upsertPurchaseCustomField(
    CustomFieldDefinition field,
  ) async {
    final shopId = _requireShopId();
    if (field.id.isNotEmpty) {
      final defs = await getPurchaseCustomFields();
      final existing = defs.cast<CustomFieldDefinition?>().firstWhere(
            (d) => d?.id == field.id,
            orElse: () => null,
          );
      if (existing != null &&
          existing.hasValues &&
          existing.type != field.type) {
        throw StateError(
          'Cannot change field type once purchases use this field.',
        );
      }
      await _apiClient.put(
        ApiEndpoints.purchaseCustomFields,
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
      final updated = await getPurchaseCustomFields();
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
      ApiEndpoints.purchaseCustomFields,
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
    final all = await getPurchaseCustomFields();
    return all.firstWhere(
      (d) => d.fieldName == fieldName,
      orElse: () => field.copyWith(fieldName: fieldName),
    );
  }

  @override
  Future<void> deletePurchaseCustomField(String fieldId) async {
    final shopId = _requireShopId();
    final defs = await getPurchaseCustomFields();
    final existing = defs.cast<CustomFieldDefinition?>().firstWhere(
          (d) => d?.id == fieldId,
          orElse: () => null,
        );
    if (existing != null && existing.hasValues) {
      throw StateError(
        'Cannot delete custom field with saved purchase values.',
      );
    }
    await _apiClient.delete(
      '${ApiEndpoints.purchaseCustomFields}/$shopId/$fieldId',
    );
  }

  Future<void> _upsertFieldValuesInternal({
    required String shopId,
    required String purchaseId,
    required List<CustomFieldValue> values,
  }) async {
    final nonEmpty = values
        .where((v) => v.value.trim().isNotEmpty)
        .map((v) => {'field_id': v.fieldId, 'value': v.value.trim()})
        .toList();
    if (nonEmpty.isEmpty) return;

    await _apiClient.post(
      '${ApiEndpoints.purchaseCustomFields}/values',
      data: {
        'shop_id': shopId,
        'purchase_id': purchaseId,
        'value_infos': nonEmpty,
      },
    );
  }

  @override
  Future<List<PurchaseLocalDraft>> getLocalDrafts() async =>
      List.unmodifiable(_localDrafts);

  @override
  Future<PurchaseLocalDraft> saveLocalDraft(PurchaseLocalDraft draft) async {
    final idx = _localDrafts.indexWhere((d) => d.id == draft.id);
    if (idx >= 0) {
      _localDrafts[idx] = draft;
    } else {
      _localDrafts.insert(0, draft);
    }
    return draft;
  }

  @override
  Future<void> deleteLocalDraft(String draftId) async {
    _localDrafts.removeWhere((d) => d.id == draftId);
  }
}
