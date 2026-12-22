import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/sales/data/mappers/order_dto_mapper.dart';
import 'package:mobile_app/features/sales/data/models/return_request_model.dart';
import 'package:mobile_app/features/sales/data/models/sales_filter_model.dart';
import 'package:mobile_app/features/sales/data/providers/sales_list_controller.dart';
import 'package:mobile_app/features/sales/data/repositories/api_sales_repository.dart';
import 'package:mobile_app/features/sales/data/repositories/mock_sales_repository.dart';
import 'package:mobile_app/features/sales/data/repositories/sales_repository.dart';
import 'package:mobile_app/features/sales/presentation/screens/sales_screen.dart';
import 'package:mobile_app/features/sales/presentation/widgets/sale_card.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  final _Handler handler;

  _FakeAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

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
    testWidgets('Sales Returns chip filters the list and All Sales resets it', (tester) async {
      final repo = _buildRepo((request) async {
        if (request.path.endsWith('/returns-exchanges')) return _json([]);
        expect(request.path, '/orders/shop/shop_1');
        return _json([
          {'id': 'plain', 'ui_id': 'ORD-PLAIN', 'status': 'CONFIRMED'},
          {'id': 'refund', 'ui_id': 'ORD-RETURN', 'status': 'PARTIALLY_RETURNED'},
        ]);
      });
      await tester.pumpWidget(ProviderScope(
        overrides: [
          salesRepositoryProvider.overrideWithValue(repo),
          salesKpisProvider.overrideWith((ref) async => {}),
        ],
        child: const MaterialApp(home: SalesScreen()),
      ));
      await tester.pumpAndSettle();
      expect(find.text('ORD-PLAIN'), findsOneWidget);
      final returnsChip = find.widgetWithText(ChoiceChip, 'Sales Returns');
      await tester.ensureVisible(returnsChip);
      await tester.tap(returnsChip);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(returnsChip).selected, true);
      expect(find.text('ORD-PLAIN'), findsNothing);
      expect(find.text('ORD-RETURN'), findsOneWidget);
      expect(find.text('Returned'), findsOneWidget);

      final allChip = find.widgetWithText(ChoiceChip, 'All Sales');
      await tester.ensureVisible(allChip);
      await tester.tap(allChip);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(allChip).selected, true);
      expect(find.text('ORD-PLAIN'), findsOneWidget);
    });

    testWidgets(
      'Returns finds older sales and shows both history badges and a real discount',
      (tester) async {
        final offsets = <int>[];
        final repo = _buildRepo((request) async {
          if (request.path == '/orders/older/returns-exchanges') {
            return _json({
              'items': [
                {
                  'id': 'refund',
                  'record_type': 'RETURN',
                  'returned_total': 100,
                },
                {
                  'id': 'exchange',
                  'record_type': 'EXCHANGE',
                  'returned_total': 100,
                  'exchange_total': 100,
                },
              ],
            });
          }
          expect(request.path, '/orders/shop/shop_1');
          final offset = request.queryParameters['offset'] as int;
          offsets.add(offset);
          if (offset == 0) {
            return _json(
              List.generate(
                200,
                (i) => {'id': 'sale-$i', 'status': 'CONFIRMED'},
              ),
            );
          }
          return _json([
            {
              'id': 'older',
              'ui_id': 'ORD-OLD',
              'status': 'EXCHANGED',
              'subtotal_amount': 200,
              'grand_total': 80,
              'items': [
                {'id': 'line', 'qty': 2, 'returned_qty': 2},
              ],
            },
          ]);
        });
        final sales = await tester.runAsync(
          () => repo.getSales(
            filters: const SalesFilterModel(returnsOnly: true),
            limit: 1,
          ),
        );
        expect(offsets, [0, 200]);
        final sale = sales!.single;
        expect(sale.id, 'older');
        expect(sale.calculationInfos.totalDiscountGiven, 20);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SaleCard(sale: sale, onTap: () {}),
            ),
          ),
        );
        expect(find.text('Returned'), findsOneWidget);
        expect(find.text('Exchanged'), findsOneWidget);
        expect(find.text('Discounted'), findsOneWidget);
      },
    );

    test(
      'round-off and an unclassified refund do not add a discount badge',
      () {
        final rounded = OrderDtoMapper.fromBackendJson({
          'subtotal_amount': 100.40,
          'round_off_type': '-',
          'round_off_amount': 0.40,
          'grand_total': 100,
        });
        final returned = OrderDtoMapper.fromBackendJson({
          'subtotal_amount': 200,
          'grand_total': 100,
          'status': 'PARTIALLY_RETURNED',
        });
        expect(rounded.hasDiscount, false);
        expect(returned.hasDiscount, false);
        expect(returned.hasReturn, true);
      },
    );

    test(
      'resolves a linked customer in list, search and detail without relabeling walk-ins',
      () async {
        const linked = {
          'id': 'ord_1',
          'customer_id': 'cust_1',
          'status': 'CONFIRMED',
        };
        var customerLookups = 0;
        final repo = _buildRepo((request) async {
          return switch (request.path) {
            '/orders/shop/shop_1' => _json([
              linked,
              {...linked, 'id': 'ord_2'},
              {'id': 'walk', 'customer_id': null, 'status': 'CONFIRMED'},
              {...linked, 'id': 'missing', 'customer_id': 'missing_customer'},
            ]),
            '/orders/ord_1' => _json(linked),
            '/customers/cust_1' => () {
              customerLookups++;
              expect(request.queryParameters['shop_id'], 'shop_1');
              return _json({
                'id': 'cust_1',
                'full_name': 'Customer Test',
                'mobile_number': '9999999999',
              });
            }(),
            '/customers/missing_customer' => _json({
              'ui_msg': 'Not found',
            }, status: 404),
            _ => throw StateError('Unexpected endpoint ${request.path}'),
          };
        });
        final sales = await repo.getSales();
        expect(customerLookups, 1);
        expect(sales.first.customer?.name, 'Customer Test');
        expect(sales.first.customer?.isWalkIn, false);
        expect(sales.singleWhere((row) => row.id == 'walk').customer, isNull);
        final missing = sales
            .singleWhere((row) => row.id == 'missing')
            .customer;
        expect(missing?.name, 'Registered customer');
        expect(missing?.isWalkIn, false);
        expect(
          (await repo.getSaleById('ord_1'))?.customer?.name,
          'Customer Test',
        );
        expect(
          (await repo.getSales(
            filters: const SalesFilterModel(searchQuery: 'Customer Test'),
          )).length,
          2,
        );
      },
    );

    test(
      'uses order channel, status, and remaining quantity to control return actions',
      () {
        final items = [
          {'id': 'line', 'qty': 2, 'returned_qty': 1},
        ];
        final base = {'id': 'order', 'items': items};
        for (final status in ['CONFIRMED', 'PARTIALLY_RETURNED', 'EXCHANGED']) {
          final sale = OrderDtoMapper.fromBackendJson({
            ...base,
            'status': status,
          });
          expect(sale.canRefund && sale.canExchange, isTrue, reason: status);
        }
        expect(
          OrderDtoMapper.fromBackendJson({
            ...base,
            'status': 'RETURNED',
          }).isReturnable,
          false,
        );
        expect(
          OrderDtoMapper.fromBackendJson({
            ...base,
            'status': 'CONFIRMED',
            'record_type': 'RETURN',
          }).isReturnable,
          false,
        );
        final online = {...base, 'channel': 'ONLINE'};
        final delivered = OrderDtoMapper.fromBackendJson({
          ...online,
          'status': 'DELIVERED',
        });
        expect(delivered.canRequestReturn, true);
        expect(delivered.isReturnable, false);
        final exchange = OrderDtoMapper.fromBackendJson({
          ...online,
          'status': 'EXCHANGE_REQUESTED',
        });
        expect(exchange.canRefund, false);
        expect(exchange.canExchange, true);
      },
    );

    test(
      'getSales & getSalesKpis map backend order envelopes and compute KPI metrics',
      () async {
        final repo = _buildRepo((options) async {
          expect(options.path, '/orders/shop/shop_1');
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
                  'additional_infos': {
                    'customer_name': 'Rahul',
                    'customer_phone': '9876543210',
                  },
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
                  'calculation_infos': {
                    'total': 500,
                    'total_discount_given': 0,
                  },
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
      },
    );

    test(
      'processReturn sends POST /returns for refund and POST /exchanges for exchange',
      () async {
        Map<String, dynamic>? returnBody;
        Map<String, dynamic>? exchangeBody;

        final repo = _buildRepo((options) async {
          if (options.method == 'GET' && options.path == '/orders/ord_1') {
            return _json({
              'data': {
                'id': 'ord_1',
                'ui_id': 'ORD-101',
                'status': 'COMPLETED',
                'customer_id': 'cust_1',
                'additional_infos': {
                  'customer_name': 'Rahul',
                  'customer_phone': '9876543210',
                },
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
          if (options.method == 'POST' &&
              options.path == '/orders/ord_1/return') {
            returnBody = Map<String, dynamic>.from(options.data as Map);
            return _json({'success': true});
          }
          if (options.method == 'POST' &&
              options.path == '/orders/ord_1/exchange') {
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
        expect(returnBody!.containsKey('order_id'), isFalse);
        expect(returnBody!['payment_splits'], [
          {'payment_method': 'CASH', 'amount': 500.0},
        ]);
        final retItem = (returnBody!['items'] as List).first as Map;
        expect(retItem['order_item_id'], 'oi_1');
        expect(retItem['serial_numbers'], ['SN-01']);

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
        expect(exchangeBody!.containsKey('original_order_id'), isFalse);

        expect(
          (exchangeBody!['exchange_items'] as List).first['product_id'],
          'p2',
        );
        expect(exchangeBody!['payment_splits'], [
          {'payment_method': 'UPI', 'amount': 200.0},
        ]);
      },
    );

    test(
      'salesRepositoryProvider switches cleanly between mock and live modes',
      () {
        final mockContainer = ProviderContainer(
          overrides: [
            appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
          ],
        );
        addTearDown(mockContainer.dispose);
        expect(
          mockContainer.read(salesRepositoryProvider),
          isA<MockSalesRepository>(),
        );

        final liveContainer = ProviderContainer(
          overrides: [
            appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
          ],
        );
        addTearDown(liveContainer.dispose);
        expect(
          liveContainer.read(salesRepositoryProvider),
          isA<ApiSalesRepository>(),
        );
      },
    );
  });
}
