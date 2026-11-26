import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/repositories/api_purchase_repository.dart';
import 'package:mobile_app/features/purchases/data/repositories/purchase_repository.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  final _Handler handler;

  _FakeAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(dynamic body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ApiPurchaseRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiPurchaseRepository(
    apiClient: ApiClient(dio),
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiPurchaseRepository & PurchaseDtoMapper', () {
    test('getPurchases parses nested backend envelopes, charges, items, and returns', () async {
      final repo = _buildRepo((options) async {
        expect(options.path, '/purchases/by/shop/shop_1');
        return _json({
          'data': {
            'datas': [
              {
                'id': 'pur_1',
                'ui_id': 'PUR-001',
                'type': 'DIRECT',
                'status': 'COMPLETED',
                'payment_status': 'PARTIAL',
                'invoice_no': 'INV-SUP-10',
                'purchase_date': '2026-11-25',
                'supplier': {'supplier_id': 'sup_1', 'name': 'Metro Wholesale'},
                'gst_infos': {'type': 'EXCLUSIVE'},
                'calculation_infos': {'distribute_by': 'BY_VALUE'},
                'charges_infos': {'transport_charge': 200, 'other_charge': 50},
                'item_infos': {'total_pur_cost': 1000, 'total_gst_amount': 180},
                'total_cost': 1180,
                'payment_infos': [
                  {'method': 'UPI', 'amount': 500, 'reference_no': 'UTR123'},
                ],
                'items': [
                  {
                    'id': 'pi_1',
                    'product_id': 'p_1',
                    'name': 'Olive Oil 1L',
                    'gst': '18%',
                    'stocks_infos': {'stocks': 10},
                    'pricing_infos': [
                      {'buy_price': 100, 'sell_price': 150, 'mrp': 180},
                    ],
                    'batch_infos': {'id': 'b_1', 'name': 'B-01'},
                  },
                ],
                'returns': [
                  {
                    'id': 'ret_1',
                    'ui_id': 'PRET-1',
                    'purchase_id': 'pur_1',
                    'supplier_id': 'sup_1',
                    'payment_infos': {
                      'method': 'CASH',
                      'reason': 'Damaged',
                      'return_value': 118,
                      'adjusted_against_outstanding': 118,
                      'cash_refund': 0,
                    },
                  },
                ],
              },
            ],
          },
        });
      });

      final all = await repo.getPurchases();
      expect(all.length, 1);
      final p = all.single;
      expect(p.supplierName, 'Metro Wholesale');
      expect(p.gstMode, GstPricingMode.exclusive);
      expect(p.chargeAllocationMethod, ChargeAllocationMethod.byValue);
      expect(p.transportCharge, 200.0);
      expect(p.paidAmount, 500.0);
      expect(p.hasReturns, isTrue);
      expect(p.effectiveOutstanding, 562.0);
      expect(p.items.single.batchNumber, 'B-01');
      expect(p.items.single.mrp, 180.0);

      final returnsOnly = await repo.getPurchases(
        filter: const PurchaseFilterModel(kpiTab: PurchaseKpiTab.returns),
      );
      expect(returnsOnly.length, 1);
    });

    test('createDirectPurchase sends schema-compliant payload & handles 202 Accepted without data', () async {
      Map<String, dynamic>? sentPayload;

      final repo = _buildRepo((options) async {
        if (options.method == 'POST' && options.path == '/purchases') {
          sentPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({
            'detail': {
              'msg': 'Purchase Creation Request Accepted',
              'status_code': 202,
              'success': true,
            },
          }, status: 202);
        }
        if (options.path == '/purchases/by/shop/shop_1') {
          return _json({'data': []});
        }
        return _json({}, status: 404);
      });

      final draft = PurchaseModel(
        id: 'temp-1',
        supplierId: 'sup_1',
        supplierName: 'Metro Wholesale',
        invoiceNo: 'INV-999',
        purchaseDate: DateTime(2026, 11, 26),
        gstMode: GstPricingMode.exclusive,
        chargeAllocationMethod: ChargeAllocationMethod.byUnit,
        transportCharge: 100,
        subtotal: 500,
        totalGst: 90,
        grandTotal: 590,
        paidAmount: 590,
        paymentMethod: PurchasePaymentMethod.upi,
        items: const [
          PurchaseItemModel(
            id: 'pi-temp',
            productId: 'prod_1',
            name: 'Coffee',
            quantity: 5,
            buyPrice: 100,
            sellingPrice: 140,
            mrp: 160,
            gstRate: 18,
            serialTracking: true,
            serialNumbers: ['SN-1'],
          ),
        ],
        createdAt: DateTime(2026, 11, 26),
        updatedAt: DateTime(2026, 11, 26),
      );

      final res = await repo.createDirectPurchase(draft);
      expect(res.invoiceNo, 'INV-999');
      expect(sentPayload!['type'], 'DIRECT');
      expect(sentPayload!['purchase_date'], '2026-11-26');
      expect((sentPayload!['calculation_infos'] as Map)['distribute_by'], 'BY_UNIT');
      expect((sentPayload!['gst_infos'] as Map)['type'], 'EXCLUSIVE');
      final item0 = (sentPayload!['items'] as List).first as Map;
      expect(item0['gst'], '18%');
      expect(item0['serialno_numbers'], [
        {'name': 'SN-1'},
      ]);
    });

    test('createDirectPurchase rejects selling price above MRP before API call', () async {
      final repo = _buildRepo((_) async => _json({}, status: 500));

      final bad = PurchaseModel(
        id: 't1',
        supplierId: 'sup_1',
        supplierName: 'Metro',
        purchaseDate: DateTime(2026, 11, 26),
        subtotal: 100,
        totalGst: 18,
        grandTotal: 118,
        items: const [
          PurchaseItemModel(
            id: 'i1',
            productId: 'p1',
            name: 'Milk',
            quantity: 1,
            buyPrice: 100,
            sellingPrice: 150,
            mrp: 120,
          ),
        ],
        createdAt: DateTime(2026, 11, 26),
        updatedAt: DateTime(2026, 11, 26),
      );

      expect(() => repo.createDirectPurchase(bad), throwsArgumentError);
    });

    test('recordPayment calls PUT /purchases/payment and createPurchaseReturn posts to /purchases/returns', () async {
      Map<String, dynamic>? paymentPayload;
      Map<String, dynamic>? returnPayload;

      final repo = _buildRepo((options) async {
        if (options.method == 'GET' && options.path == '/purchases/by/id/shop_1/pur_1') {
          return _json({
            'data': {
              'id': 'pur_1',
              'ui_id': 'PUR-1',
              'status': 'COMPLETED',
              'invoice_no': 'INV-1',
              'supplier_id': 'sup_1',
              'total_cost': 1000,
              'paid_amount': 600,
              'items': [
                {
                  'id': 'pi_1',
                  'product_id': 'p_1',
                  'name': 'Tea',
                  'stocks_infos': {'stocks': 10},
                  'pricing_infos': {'buy_price': 100, 'sell_price': 140},
                  'gst': '0%',
                },
              ],
            },
          });
        }
        if (options.path == '/purchases/custom-fields/values/shop_1/pur_1') {
          return _json({'data': []});
        }
        if (options.method == 'PUT' && options.path == '/purchases/payment') {
          paymentPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        if (options.method == 'POST' && options.path == '/purchases/returns') {
          returnPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'data': true}, status: 201);
        }
        return _json({}, status: 404);
      });

      await repo.recordPayment(
        supplierId: 'sup_1',
        purchaseId: 'pur_1',
        amount: 200,
        method: PurchasePaymentMethod.bank,
        referenceNo: 'NEFT01',
      );
      expect(paymentPayload!['amount'], 200.0);
      expect(paymentPayload!['payment_method'], 'BANK');

      final ret = await repo.createPurchaseReturn(
        purchaseId: 'pur_1',
        reason: 'Damaged stock',
        refundMethod: PurchasePaymentMethod.cash,
        items: const [
          PurchaseReturnItemModel(
            purchaseItemId: 'pi_1',
            productId: 'p_1',
            productName: 'Tea',
            returnedQty: 5,
            unitBuyPrice: 100,
            gstRate: 0,
            baseAmount: 500,
            gstAmount: 0,
            lineReturnTotal: 500,
          ),
        ],
      );

      // Outstanding was 400 -> 400 adjusted, 100 cash refund!
      expect(ret.adjustedAgainstOutstanding, 400.0);
      expect(ret.cashRefund, 100.0);
      expect(returnPayload!['purchase_id'], 'pur_1');
      expect((returnPayload!['payment_infos'] as Map)['cash_refund'], 100.0);
    });

    test('purchaseRepositoryProvider switches cleanly between mock and live modes', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(mockContainer.read(purchaseRepositoryProvider), isA<MockPurchaseRepository>());

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(liveContainer.read(purchaseRepositoryProvider), isA<ApiPurchaseRepository>());
    });
  });
}
