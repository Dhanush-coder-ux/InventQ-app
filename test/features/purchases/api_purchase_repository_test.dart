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
    test('getPurchases parses flat purchase records, items, supplier and product enrichment', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/purchases/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'pur_1',
                'ui_id': 'PUR-001',
                'shop_id': 'shop_1',
                'supplier_id': 'sup_1',
                'invoice_no': 'INV-SUP-10',
                'invoice_date': '2026-11-25',
                'gst_type': 'EXCLUSIVE',
                'split_type': 'VALUE',
                'transport_charge': 200,
                'other_charge': 50,
                'subtotal_amount': 1000,
                'total_gst_amount': 180,
                'grand_total': 1180,
                'paid_amount': 500,
                'remaining_amount': 680,
                'payment_status': 'PARTIAL',
                'status': 'COMPLETED',
                'notes': 'Paid partly',
                'created_at': '2026-11-25T10:00:00Z',
                'updated_at': '2026-11-25T11:00:00Z',
                'items': [
                  {
                    'id': 'pi_1',
                    'product_id': 'p_1',
                    'qty': 10,
                    'buy_price': 100,
                    'offline_sell_price': 150,
                    'gst_percent': 18,
                    'storage_location': 'A1',
                    'offline_rop': 2,
                  },
                ],
              },
            ],
          });
        }
        if (options.path == '/suppliers/shop/shop_1') {
          return _json({
            'items': [
              {'id': 'sup_1', 'name': 'Metro Wholesale'},
            ],
          });
        }
        if (options.path == '/products/shop/shop_1') {
          return _json({
            'items': [
              {'id': 'p_1', 'name': 'Olive Oil 1L', 'sku': 'OIL-1L'},
            ],
          });
        }
        return _json({}, status: 404);
      });

      final all = await repo.getPurchases();
      expect(all.length, 1);
      final p = all.single;
      expect(p.supplierName, 'Metro Wholesale');
      expect(p.gstMode, GstPricingMode.exclusive);
      expect(p.chargeAllocationMethod, ChargeAllocationMethod.byValue);
      expect(p.transportCharge, 200.0);
      expect(p.paidAmount, 500.0);
      expect(p.effectiveOutstanding, 680.0);
      expect(p.items.single.name, 'Olive Oil 1L');
      expect(p.items.single.sku, 'OIL-1L');
      expect(p.items.single.sellingPrice, 150.0);

      final outstandingOnly = await repo.getPurchases(
        filter: const PurchaseFilterModel(kpiTab: PurchaseKpiTab.outstanding),
      );
      expect(outstandingOnly.length, 1);
    });

    test('createDirectPurchase sends the flat invoice payload and refreshes the saved record', () async {
      Map<String, dynamic>? sentPayload;
      final record = <String, dynamic>{
        'id': 'pur_new',
        'ui_id': 'PUR-999',
        'shop_id': 'shop_1',
        'supplier_id': 'sup_1',
        'invoice_no': 'INV-999',
        'invoice_date': '2026-11-26',
        'gst_type': 'EXCLUSIVE',
        'split_type': 'UNIT',
        'transport_charge': 100,
        'other_charge': 0,
        'subtotal_amount': 500,
        'total_gst_amount': 90,
        'grand_total': 590,
        'paid_amount': 590,
        'remaining_amount': 0,
        'payment_status': 'PAID',
        'status': 'COMPLETED',
        'items': [
          {
            'id': 'pi_new',
            'product_id': 'prod_1',
            'qty': 5,
            'buy_price': 100,
            'offline_sell_price': 140,
            'gst_percent': 18,
          },
        ],
      };

      final repo = _buildRepo((options) async {
        if (options.method == 'POST' && options.path == '/purchases') {
          sentPayload = Map<String, dynamic>.from(options.data as Map);
          expect(
            options.headers.keys.map((k) => k.toLowerCase()),
            contains('x-idempotency-key'),
          );
          return _json(record);
        }
        if (options.path == '/purchases/pur_new') {
          return _json(record);
        }
        if (options.path == '/suppliers/shop/shop_1' ||
            options.path == '/products/shop/shop_1') {
          return _json({'items': []});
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
      expect(res.id, 'pur_new');
      expect(res.invoiceNo, 'INV-999');
      expect(sentPayload!['shop_id'], 'shop_1');
      expect(sentPayload!['supplier_id'], 'sup_1');
      expect(sentPayload!['invoice_no'], 'INV-999');
      expect(sentPayload!['invoice_date'], '2026-11-26');
      expect(sentPayload!['gst_type'], 'EXCLUSIVE');
      expect(sentPayload!['split_type'], 'UNIT');
      expect(sentPayload!['paid_amount'], 590.0);
      expect(sentPayload!['payment_method'], 'UPI');
      expect(sentPayload!.containsKey('type'), isFalse);
      expect(sentPayload!.containsKey('calculation_infos'), isFalse);
      final item0 = (sentPayload!['items'] as List).first as Map;
      expect(item0['qty'], 5);
      expect(item0['buy_price'], 100.0);
      expect(item0['offline_sell_price'], 140.0);
      expect(item0['serial_numbers'], ['SN-1']);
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

    test('recordPayment clears the invoice outstanding and createPurchaseReturn posts to /purchases/{id}/return', () async {
      Map<String, dynamic>? paymentPayload;
      Map<String, dynamic>? returnPayload;

      final record = <String, dynamic>{
        'id': 'pur_1',
        'ui_id': 'PUR-1',
        'shop_id': 'shop_1',
        'status': 'COMPLETED',
        'invoice_no': 'INV-1',
        'invoice_date': '2026-11-25',
        'supplier_id': 'sup_1',
        'gst_type': 'EXCLUSIVE',
        'split_type': 'EQUAL',
        'grand_total': 1000,
        'paid_amount': 600,
        'remaining_amount': 400,
        'payment_status': 'PARTIAL',
        'items': [
          {
            'id': 'pi_1',
            'product_id': 'p_1',
            'qty': 10,
            'buy_price': 100,
            'offline_sell_price': 140,
            'gst_percent': 0,
          },
        ],
      };

      final repo = _buildRepo((options) async {
        if (options.method == 'GET' && options.path == '/purchases/pur_1') {
          return _json(record);
        }
        if (options.path == '/suppliers/shop/shop_1' ||
            options.path == '/products/shop/shop_1') {
          return _json({'items': []});
        }
        if (options.method == 'POST' &&
            options.path == '/purchases/pur_1/clear-outstanding') {
          paymentPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'id': 'ph_1'});
        }
        if (options.method == 'POST' &&
            options.path == '/purchases/pur_1/return') {
          returnPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'id': 'pret_1'}, status: 201);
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
      expect(paymentPayload!['note'], contains('NEFT01'));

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
      final item0 = (returnPayload!['items'] as List).first as Map;
      expect(item0['product_id'], 'p_1');
      expect(item0['return_qty'], 5);
      expect(returnPayload!['refund_amount'], 100.0);
      expect(returnPayload!['payment_method'], 'CASH');
      expect(returnPayload!['note'], contains('Damaged stock'));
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
