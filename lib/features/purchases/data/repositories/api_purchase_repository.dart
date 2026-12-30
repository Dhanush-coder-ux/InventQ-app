import 'dart:math';
import 'package:dio/dio.dart';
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
/// `inventq-purchase-service` (`/purchases/*`). The Purchase Service is the
/// single owner of inventory stock-in, supplier outstanding and payment
/// history, so the client never repeats those side effects.
class ApiPurchaseRepository implements IPurchaseRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;
  final List<PurchaseLocalDraft> _localDrafts = [];

  Map<String, String>? _supplierNames;
  Map<String, ({String name, String sku})>? _productLookup;
  Map<String, ({String name, String? sku, double? mrp, double? sellPrice, double? gstPercent})>?
      _variantLookup;
  Map<String, ({double? mrp, double? sellPrice, double? gstPercent})>?
      _productMetaLookup;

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

  String _newIdempotencyKey() {
    final rand = Random.secure();
    final suffix =
        List.generate(8, (_) => rand.nextInt(36).toRadixString(36)).join();
    return 'mob-${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  double _round2(double v) => (v * 100).round() / 100.0;

  Future<void> _fetchSuppliers(String shopId) async {
    try {
      final raw = await _apiClient.get(
        ApiEndpoints.suppliersByShop(shopId),
        queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
      );
      _supplierNames = <String, String>{
        for (final s in ApiResponseParser.extractList(raw))
          if ((s['id'] ?? '').toString().isNotEmpty &&
              (s['name'] ?? '').toString().trim().isNotEmpty)
            s['id'].toString(): s['name'].toString().trim(),
      };
    } catch (_) {
      _supplierNames ??= <String, String>{};
    }
  }

  Future<void> _fetchProducts(String shopId) async {
    try {
      final raw = await _apiClient.get(
        ApiEndpoints.productsByShop(shopId),
        queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
      );
      final pLookup = <String, ({String name, String sku})>{};
      final pMeta =
          <String, ({double? mrp, double? sellPrice, double? gstPercent})>{};
      final vLookup = <
        String,
        ({
          String name,
          String? sku,
          double? mrp,
          double? sellPrice,
          double? gstPercent,
        })
      >{};

      double? toD(dynamic v) {
        if (v == null) return null;
        if (v is num) return v.toDouble();
        final cleaned = v.toString().replaceAll(RegExp(r'[^0-9.-]'), '').trim();
        return double.tryParse(cleaned);
      }

      for (final p in ApiResponseParser.extractList(raw)) {
        final pid = (p['id'] ?? '').toString().trim();
        if (pid.isEmpty) continue;
        pLookup[pid] = (
          name: (p['name'] ?? '').toString().trim(),
          sku: (p['sku'] ?? '').toString().trim(),
        );
        final rawVariants = p['variants'] ?? p['variant_infos'];
        double? firstVariantGst;
        if (rawVariants is List) {
          for (final rv in rawVariants.whereType<Map>()) {
            final vid = (rv['id'] ?? rv['variant_id'] ?? '').toString().trim();
            final attrs = rv['attributes'];
            final attrLabel = attrs is Map && attrs.isNotEmpty
                ? attrs.values
                      .map((e) => e?.toString().trim() ?? '')
                      .where((s) => s.isNotEmpty)
                      .join(' / ')
                : null;
            final vName =
                (rv['variant_name'] ?? rv['name'] ?? attrLabel ?? '')
                    .toString()
                    .trim();
            final vGst = toD(rv['gst_percent'] ?? rv['gst_rate'] ?? rv['gst']);
            firstVariantGst ??= vGst;
            if (vid.isNotEmpty) {
              vLookup[vid] = (
                name: vName.isNotEmpty ? vName : vid,
                sku: (rv['variant_sku'] ?? rv['sku'])?.toString().trim(),
                mrp: toD(rv['mrp']) ?? toD(p['mrp']),
                sellPrice: toD(rv['sell_price'] ?? rv['offline_sell_price']),
                gstPercent: vGst ?? toD(p['gst_percent'] ?? p['gst']),
              );
            }
          }
        }
        pMeta[pid] = (
          mrp: toD(p['mrp']),
          sellPrice: toD(p['sell_price'] ?? p['selling_price']),
          gstPercent: toD(p['gst_percent'] ?? p['gst_rate'] ?? p['gst']) ??
              firstVariantGst,
        );
      }

      _productLookup = pLookup;
      _productMetaLookup = pMeta;
      _variantLookup = vLookup;
    } catch (_) {
      _productLookup ??= <String, ({String name, String sku})>{};
      _productMetaLookup ??=
          <String, ({double? mrp, double? sellPrice, double? gstPercent})>{};
      _variantLookup ??= <
        String,
        ({
          String name,
          String? sku,
          double? mrp,
          double? sellPrice,
          double? gstPercent,
        })
      >{};
    }
  }

  Future<void> _ensureLookups(String shopId) async {
    if (_supplierNames == null) {
      await _fetchSuppliers(shopId);
    }
    if (_productLookup == null) {
      await _fetchProducts(shopId);
    }
  }

  Future<void> _refreshLookupsIfMissing(
    String shopId,
    List<Map<String, dynamic>> purchases,
  ) async {
    final missingSupplier = purchases.any((p) {
      final sid = (p['supplier_id'] ?? '').toString().trim();
      return sid.isNotEmpty && !(_supplierNames?.containsKey(sid) ?? false);
    });
    final missingProductOrVariant = purchases.any((p) {
      final items = p['items'] ?? p['products'];
      if (items is! List) return false;
      for (final raw in items.whereType<Map>()) {
        final pid = (raw['product_id'] ?? raw['inventory_id'] ?? '')
            .toString()
            .trim();
        final vid = (raw['variant_id'] ?? '').toString().trim();
        if (pid.isNotEmpty && !(_productLookup?.containsKey(pid) ?? false)) {
          return true;
        }
        if (vid.isNotEmpty && !(_variantLookup?.containsKey(vid) ?? false)) {
          return true;
        }
      }
      return false;
    });
    if (missingSupplier) await _fetchSuppliers(shopId);
    if (missingProductOrVariant) await _fetchProducts(shopId);
  }

  PurchaseModel _map(
    Map<String, dynamic> json,
    List<CustomFieldValue>? customFields,
  ) {
    final sid = (json['supplier_id'] ?? '').toString().trim();
    return PurchaseDtoMapper.fromBackendJson(
      json,
      customFields: customFields,
      supplierName: _supplierNames?[sid],
      productLookup: _productLookup ?? const {},
      variantLookup: _variantLookup ?? const {},
      productMetaLookup: _productMetaLookup ?? const {},
    );
  }

  @override
  Future<List<PurchaseModel>> getPurchases({PurchaseFilterModel? filter}) async {
    final shopId = _requireShopId();
    await _ensureLookups(shopId);

    final raw = await _apiClient.get(
      ApiEndpoints.purchasesByShop(shopId),
      queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
    );

    final rawList = ApiResponseParser.extractList(raw);
    await _refreshLookupsIfMissing(shopId, rawList);

    Iterable<PurchaseModel> result = rawList.map((e) => _map(e, null));

    if (filter != null) {
      if (filter.kpiTab == PurchaseKpiTab.outstanding) {
        result = result.where((p) => p.effectiveOutstanding > 0.009);
      } else if (filter.kpiTab == PurchaseKpiTab.returns) {
        result = result.where(
          (p) => p.hasReturns || p.type == PurchaseRecordType.purchaseReturn,
        );
      } else if (filter.kpiTab == PurchaseKpiTab.cancelled) {
        result = result.where((p) => p.status == PurchaseStatus.cancelled);
      }

      final q = filter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        result = result.where(
          (p) =>
              p.uiId.toLowerCase().contains(q) ||
              p.invoiceNo.toLowerCase().contains(q) ||
              p.supplierName.toLowerCase().contains(q) ||
              p.items.any((i) => i.name.toLowerCase().contains(q)),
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

    return result.toList()
      ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
  }

  @override
  Future<List<PurchaseModel>> getPurchaseOrders({
    String? searchQuery,
    PurchaseStatus? status,
  }) async {
    // The inventq backend models every purchase as a single invoice; there is
    // no separate Purchase Order entity/endpoint.
    return const [];
  }

  @override
  Future<List<PurchaseModel>> getPurchasesBySupplier(String supplierId) async {
    final all = await getPurchases();
    return all
        .where((p) => p.supplierId == supplierId)
        .toList()
      ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
  }

  @override
  Future<PurchaseModel?> getPurchaseById(String id) async {
    final shopId = _requireShopId();
    await _ensureLookups(shopId);
    dynamic raw;
    try {
      raw = await _apiClient.get(
        ApiEndpoints.purchaseById(id),
        queryParameters: <String, dynamic>{'shop_id': shopId},
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map == null || map.isEmpty) return null;
    await _refreshLookupsIfMissing(shopId, [map]);
    return _map(map, null);
  }

  void _validateCommon(PurchaseModel purchase) {
    if (purchase.supplierId.trim().isEmpty) {
      throw ArgumentError('Please select a supplier.');
    }
    if (purchase.invoiceNo.trim().isEmpty) {
      throw ArgumentError('Supplier invoice number is required.');
    }
    if (purchase.items.isEmpty) {
      throw ArgumentError('Please add at least one product item.');
    }
    for (final item in purchase.items) {
      if (item.quantity <= 0) {
        throw ArgumentError(
          'Quantity must be greater than 0 for "${item.name}".',
        );
      }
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
    final isDraft = purchase.status == PurchaseStatus.draft;
    final payload = PurchaseDtoMapper.toCreatePayload(
      purchase,
      shopId: shopId,
      asDraft: isDraft,
    );
    final raw = await _apiClient.post(
      isDraft ? ApiEndpoints.purchasesDraft : ApiEndpoints.purchases,
      data: payload,
      options: Options(headers: {'X-Idempotency-Key': _newIdempotencyKey()}),
    );
    final savedMap = ApiResponseParser.extractMap(raw);
    if (savedMap == null) {
      throw StateError('Invalid response returned while creating purchase.');
    }

    await _ensureLookups(shopId);
    final mapped = _map(savedMap, null);
    if (mapped.id.isNotEmpty) {
      final refreshed = await getPurchaseById(mapped.id);
      if (refreshed != null) return refreshed;
    }
    return mapped;
  }

  @override
  Future<PurchaseModel> updateDirectPurchase(PurchaseModel purchase) async {
    _validateCommon(purchase);
    final shopId = _requireShopId();
    final isDraft = purchase.status == PurchaseStatus.draft;
    final payload = PurchaseDtoMapper.toUpdatePayload(
      purchase,
      shopId: shopId,
      asDraft: isDraft,
    );
    await _apiClient.patch(
      ApiEndpoints.purchaseById(purchase.id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: payload,
    );
    final refreshed = await getPurchaseById(purchase.id);
    return refreshed ?? purchase.copyWith(updatedAt: DateTime.now());
  }

  @override
  Future<PurchaseModel> cancelPurchase(String purchaseId) async {
    final shopId = _requireShopId();
    await _apiClient.post(
      ApiEndpoints.purchaseCancel(purchaseId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    final refreshed = await getPurchaseById(purchaseId);
    if (refreshed == null) {
      throw StateError('Purchase not found after cancel: $purchaseId');
    }
    return refreshed;
  }

  @override
  Future<void> deleteDraftPurchase(String purchaseId) async {
    final idx = _localDrafts.indexWhere((d) => d.id == purchaseId);
    if (idx >= 0) {
      _localDrafts.removeAt(idx);
      return;
    }
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Deleting saved purchases is not supported by the backend. Cancel the purchase instead.',
    );
  }

  @override
  Future<PurchaseModel> createPurchaseOrder(PurchaseModel po) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Purchase Orders are not supported by the inventq-purchase-service API; create a purchase invoice instead.',
    );
  }

  @override
  Future<PurchaseModel> updatePurchaseOrder(PurchaseModel po) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Purchase Orders are not supported by the inventq-purchase-service API; create a purchase invoice instead.',
    );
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
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Production entries are not supported by the inventq-purchase-service API.',
    );
  }

  @override
  Future<PurchaseModel> receiveGoodsReceipt({
    required String poId,
    required GrnReceiptLogModel receipt,
    PurchaseStatus? manualStatusOverride,
  }) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Goods receipt against a Purchase Order is not supported by the inventq-purchase-service API.',
    );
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
    if (purchase != null && purchase.supplierId != supplierId) {
      throw ArgumentError('Purchase does not belong to the selected supplier.');
    }
    if (purchase != null && amount > purchase.effectiveOutstanding + 0.01) {
      throw ArgumentError(
        'Payment of ₹${amount.toStringAsFixed(2)} exceeds remaining due ₹${purchase.effectiveOutstanding.toStringAsFixed(2)}.',
      );
    }

    await _apiClient.post(
      ApiEndpoints.purchaseClearOutstanding(purchaseId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: <String, dynamic>{
        'amount': _round2(amount),
        'payment_method': PurchaseDtoMapper.paymentMethodApi(method),
        if ((referenceNo ?? '').trim().isNotEmpty)
          'note': 'Ref $referenceNo${(notes ?? '').trim().isNotEmpty ? ' - ${notes!.trim()}' : ''}',
        if ((referenceNo ?? '').trim().isEmpty && (notes ?? '').trim().isNotEmpty)
          'note': notes!.trim(),
      },
    );

    final refreshed = await getPurchaseById(purchaseId);
    if (refreshed != null) return refreshed;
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
    final returnValue =
        _round2(nonZero.fold(0.0, (s, i) => s + i.lineReturnTotal));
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

    await _apiClient.post(
      ApiEndpoints.purchaseReturn(purchaseId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: <String, dynamic>{
        'items': nonZero
            .map(
              (r) => <String, dynamic>{
                'product_id': r.productId,
                if ((r.variantId ?? '').trim().isNotEmpty)
                  'variant_id': r.variantId,
                'return_qty': r.returnedQty.round(),
                if ((r.batchName ?? '').trim().isNotEmpty)
                  'batch_name': r.batchName!.trim(),
              },
            )
            .toList(),
        'refund_amount': settlement.cashRefund,
        'payment_method':
            PurchaseDtoMapper.paymentMethodApi(refundMethod ?? PurchasePaymentMethod.cash),
        if ((reason.trim().isNotEmpty || (notes ?? '').trim().isNotEmpty))
          'note': [
            if (reason.trim().isNotEmpty) reason.trim(),
            if ((notes ?? '').trim().isNotEmpty) notes!.trim(),
          ].join(' - '),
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
    // inventq-utility-service supports custom fields only for
    // customer|employee|product|supplier; `purchase` has no entity type.
    return const [];
  }

  @override
  Future<CustomFieldDefinition> upsertPurchaseCustomField(
    CustomFieldDefinition field,
  ) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Purchase custom fields are not supported by the inventq-utility-service API.',
    );
  }

  @override
  Future<void> deletePurchaseCustomField(String fieldId) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Purchase custom fields are not supported by the inventq-utility-service API.',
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
