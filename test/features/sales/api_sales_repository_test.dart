import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/sales/data/models/return_request_model.dart';
import 'package:mobile_app/features/sales/data/models/sales_filter_model.dart';
import 'package:mobile_app/features/sales/data/repositories/api_sales_repository.dart';
import 'package:mobile_app/features/sales/data/repositories/mock_sales_repository.dart';
import 'package:mobile_app/features/sales/data/repositories/sales_repository.dart';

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

ApiSalesRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiSalesRepository(
    apiClient: ApiClient(dio),
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiSalesRepository & OrderDtoMapper', () {
    test('getSales & getSalesKpis map backend order envelopes and compute KPI metrics', () async {
      final repo = _buildRepo((options) async {
        expect(options.path, '/orders/shop_1');
        return _json({
          'data': {
            'datas': [
              {
                'id': 'ord_1',
                'ui_id': 'ORD-101',
                'created_at': '2026-11-26T08:00:00Z',
                'status': 'COMPLETED',
                'origin': 'OFFLINE',
                'billing_type': 'INVOICE',
                'calculation_infos': {
                  'total': 1000,
                  'total_discount_given': 50,
                  'taxable_amount': 847.46,
                  'gst_amount': 152.54,
                },
                'payment_infos': {'UPI': 1000},
                'additional_infos': {'customer_name': 'Rahul', 'customer_phone': '9876543210'},
                'items': [
                  {
                    'id': 'oi_1',
                    'product_id': 'p1',
                    'name': 'Router',
                    'quantity': 1,
                    'unit_price': 1000,
                    'final_inclusive': 1000,
                  },
                ],
              },
              {
                'id': 'ord_2',
                'ui_id': 'ORD-102',
                'created_at': '2026-11-25T08:00:00Z',
                'status': 'DELIVERED',
                'origin': 'ONLINE',
                'calculation_infos': {'total': 500, 'total_discount_given': 0},
                'payment_infos': [
                  {'mode': 'CASH', 'amount': 500},
                ],
                'items': [],
              },
            ],
          },
        });
      });

      final all = await repo.getSales();
      expect(all.length, 2);
      expect(all.first.billingType, 'INVOICE');
      expect(all.first.customer!.name, 'Rahul');

      final onlineOnly = await repo.getSales(
        filters: const SalesFilterModel(origin: 'ONLINE'),
      );
      expect(onlineOnly.single.id, 'ord_2');

      final kpis = await repo.getSalesKpis();
      expect(kpis['total_revenue'], 1500.0);
      expect(kpis['offline_orders'], 1);
      expect(kpis['online_orders'], 1);
      expect(kpis['average_order_value'], 750.0);
      expect(kpis['total_discount_given'], 50.0);
      expect(kpis['total_orders'], 2);
    });

    test('processReturn sends POST /returns for refund and POST /exchanges for exchange', () async {
      Map<String, dynamic>? returnBody;
      Map<String, dynamic>? exchangeBody;

      final repo = _buildRepo((options) async {
        if (options.method == 'GET' && options.path == '/orders/shop_1/ord_1') {
          return _json({
            'data': {
              'id': 'ord_1',
              'ui_id': 'ORD-101',
              'status': 'COMPLETED',
              'customer_id': 'cust_1',
              'additional_infos': {'customer_name': 'Rahul', 'customer_phone': '9876543210'},
              'payment_infos': {'UPI': 1000},
              'calculation_infos': {'total': 1000},
              'items': [
                {
                  'id': 'oi_1',
                  'product_id': 'p1',
                  'name': 'Router',
                  'quantity': 2,
                  'unit_price': 500,
                  'final_inclusive': 1000,
                  'unit': 'pcs',
                },
              ],
            },
          });
        }
        if (options.method == 'POST' && options.path == '/returns') {
          returnBody = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        if (options.method == 'POST' && options.path == '/exchanges') {
          exchangeBody = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        return _json({}, status: 404);
      });

      await repo.processReturn(
        const ReturnRequestModel(
          orderId: 'ord_1',
          mode: ReturnMode.refund,
          items: [
            ReturnItemSelection(
              itemId: 'oi_1',
              productId: 'p1',
              returnQty: 1,
              reason: ReturnReason.damaged,
              selectedSerials: ['SN-01'],
              selectedSerialIds: {'SN-01': 'backend-uuid-01'},
            ),
          ],
          settlementPayments: [
            PaymentSplitModel(mode: PaymentMode.cash, amount: 500),
          ],
        ),
      );
      expect(returnBody!['order_id'], 'ord_1');
      expect(returnBody!['payment_infos'], {'CASH': 500.0});
      final retItem = (returnBody!['items'] as List).first as Map;
      expect(retItem['order_item_id'], 'oi_1');
      expect(retItem['serialno_infos'], [
        {'id': 'backend-uuid-01', 'name': 'SN-01'},
      ]);

      await expectLater(
        () => repo.processReturn(
          const ReturnRequestModel(
            orderId: 'ord_1',
            mode: ReturnMode.refund,
            items: [
              ReturnItemSelection(
                itemId: 'oi_1',
                productId: 'p1',
                returnQty: 1,
                reason: ReturnReason.damaged,
                selectedSerials: ['SN-01'],
                // missing selectedSerialIds
              ),
            ],
            settlementPayments: [
              PaymentSplitModel(mode: PaymentMode.cash, amount: 500),
            ],
          ),
        ),
        throwsArgumentError,
      );

      await expectLater(
        () => repo.processReturn(
          const ReturnRequestModel(
            orderId: 'ord_1',
            mode: ReturnMode.exchange,
            items: [
              ReturnItemSelection(
                itemId: 'oi_1',
                productId: 'p1',
                returnQty: 1,
                reason: ReturnReason.wrongItem,
              ),
            ],
            replacementItems: [],
            settlementPayments: [],
          ),
        ),
        throwsArgumentError,
      );

      await repo.processReturn(
        const ReturnRequestModel(
          orderId: 'ord_1',
          mode: ReturnMode.exchange,
          items: [
            ReturnItemSelection(
              itemId: 'oi_1',
              productId: 'p1',
              returnQty: 1,
              reason: ReturnReason.wrongItem,
            ),
          ],
          replacementItems: [
            CartItemModel(
              id: 'rep_1',
              inventoryId: 'p2',
              name: 'Router Pro',
              code: 'RPRO',
              price: 700,
              qty: 1,
            ),
          ],
          settlementPayments: [
            PaymentSplitModel(mode: PaymentMode.upi, amount: 200),
          ],
        ),
      );
      expect(exchangeBody!['original_order_id'], 'ord_1');
      expect(exchangeBody!['customer_id'], 'cust_1');
      expect((exchangeBody!['replacement_items'] as List).first['product_id'], 'p2');
      expect(exchangeBody!['payments'], [
        {'method': 'UPI', 'amount': 200.0},
      ]);
    });

    test('salesRepositoryProvider switches cleanly between mock and live modes', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(mockContainer.read(salesRepositoryProvider), isA<MockSalesRepository>());

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(liveContainer.read(salesRepositoryProvider), isA<ApiSalesRepository>());
    });
  });
}
