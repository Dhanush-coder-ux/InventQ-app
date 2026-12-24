import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/customers/data/models/custom_field.dart';
import 'package:mobile_app/features/customers/data/models/customer_ledger_model.dart';
import 'package:mobile_app/features/customers/data/models/customer_model.dart';
import 'package:mobile_app/features/customers/data/repositories/api_customer_repository.dart';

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

ApiCustomerRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiCustomerRepository(
    apiClient: ApiClient(dio),
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiCustomerRepository & CustomerDtoMapper', () {
    test(
      'search and order totals include customers and sales beyond page one',
      () async {
        final requestOffsets = <String, List<int>>{};
        final repo = _buildRepo((req) async {
          final offset = req.queryParameters['offset'] as int;
          requestOffsets.putIfAbsent(req.path, () => []).add(offset);
          if (req.path == '/customers/shop/shop_1') {
            return _json({
              'items': offset == 0
                  ? List.generate(
                      200,
                      (i) => {'id': 'customer-$i', 'full_name': 'Customer $i'},
                    )
                  : [
                      {'id': 'older-customer', 'full_name': 'Older Customer'},
                    ],
            });
          }
          expect(req.path, '/orders/shop/shop_1');
          return _json({
            'items': offset == 0
                ? List.generate(
                    200,
                    (i) => {
                      'id': 'sale-$i',
                      'customer_id': 'customer-$i',
                      'grand_total': 50,
                    },
                  )
                : [
                    {
                      'id': 'older-sale',
                      'customer_id': 'older-customer',
                      'grand_total': 75,
                      'remaining_amount': 20,
                    },
                  ],
          });
        });
        final customer = (await repo.getCustomers(query: 'older')).single;
        expect(customer.id, 'older-customer');
        expect(customer.totalSpent, 75);
        expect(customer.outstanding, 20);
        expect(
          (await repo.getCustomerOrders(customer.id)).single.id,
          'older-sale',
        );
        expect(requestOffsets['/customers/shop/shop_1'], [0, 200]);
        expect(requestOffsets['/orders/shop/shop_1'], [0, 200, 0, 200]);
      },
    );

    test(
      'getCustomers lists shop customers with order stats and filters',
      () async {
        final repo = _buildRepo((req) async {
          if (req.path == '/customers/shop/shop_1') {
            return _json({
              'shop_id': 'shop_1',
              'count': 3,
              'items': [
                {
                  'id': 'c1',
                  'full_name': 'Asha',
                  'phone': '9999999999',
                  'city': 'Chennai',
                  'credit_enabled': true,
                  'credit_limit': 5000,
                  'has_outstanding': true,
                  'created_at': '2026-01-01T00:00:00Z',
                },
                {
                  'id': 'walk-in',
                  'full_name': 'Walk-in Customer',
                  'city': 'Chennai',
                },
                {
                  'id': 'c3',
                  'full_name': 'Ravi',
                  'email': 'ravi@example.in',
                  'city': 'Mumbai',
                  'created_at': '2026-01-02T00:00:00Z',
                },
              ],
            });
          }
          if (req.path == '/orders/shop/shop_1') {
            return _json({
              'items': [
                {
                  'id': 'o1',
                  'customer_id': 'c1',
                  'remaining_amount': 1200,
                  'grand_total': 4200,
                },
                {
                  'id': 'o2',
                  'customer_id': 'c3',
                  'remaining_amount': 0,
                  'grand_total': 800,
                },
              ],
            });
          }
          return _json({}, status: 404);
        });

        final all = await repo.getCustomers();
        expect(all.map((c) => c.id), ['c1', 'c3']);
        expect(all.first.outstanding, 1200.0);
        expect(all.first.totalSpent, 4200.0);

        final outstanding = await repo.getCustomers(
          filter: CustomerFilter.outstanding,
        );
        expect(outstanding.map((c) => c.id), ['c1']);
        final credit = await repo.getCustomers(
          filter: CustomerFilter.creditEnabled,
        );
        expect(credit.map((c) => c.id), ['c1']);
        final cleared = await repo.getCustomers(filter: CustomerFilter.cleared);
        expect(cleared.map((c) => c.id), ['c3']);
        final search = await repo.getCustomers(query: 'ravi');
        expect(search.map((c) => c.id), ['c3']);
      },
    );

    test(
      'createCustomer & updateCustomer send flat payloads and utility custom values',
      () async {
        Map<String, dynamic>? createBody;
        Map<String, dynamic>? patchBody;
        Map<String, dynamic>? cfBody;
        final record = <String, dynamic>{
          'id': 'c_new',
          'ui_id': 'CUST-1',
          'full_name': 'Asha',
          'phone': '9999999999',
          'city': 'Chennai',
          'credit_enabled': true,
          'credit_limit': 5000,
          'created_at': '2026-01-01T00:00:00Z',
          'updated_at': '2026-01-01T00:00:00Z',
        };

        final repo = _buildRepo((req) async {
          if (req.method == 'POST' && req.path == '/customers') {
            createBody = Map<String, dynamic>.from(req.data as Map);
            expect(
              req.headers.keys.map((k) => k.toLowerCase()),
              contains('x-idempotency-key'),
            );
            return _json(record);
          }
          if (req.method == 'PATCH' && req.path == '/customers/c_new') {
            patchBody = Map<String, dynamic>.from(req.data as Map);
            return _json({...record, 'full_name': 'Asha R'});
          }
          if (req.path == '/customers/c_new') {
            return _json({...record, 'full_name': 'Asha R'});
          }
          if (req.path == '/orders/shop/shop_1') {
            return _json({'items': []});
          }
          if (req.path == '/custom-fields/definitions/shop/shop_1') {
            return _json({
              'items': [
                {
                  'id': 'cf1',
                  'field_name': 'Loyalty',
                  'field_key': 'loyalty',
                  'data_type': 'TEXT',
                  'options': [],
                },
              ],
            });
          }
          if (req.path == '/custom-fields/values/customer/c_new') {
            return _json({'values': <String, dynamic>{}});
          }
          if (req.method == 'POST' && req.path == '/custom-fields/values') {
            cfBody = Map<String, dynamic>.from(req.data as Map);
            return _json({'ok': true});
          }
          return _json({}, status: 404);
        });

        final created = await repo.createCustomer(
          CustomerModel(
            id: '',
            name: 'Asha',
            phone: '9999999999',
            address: const CustomerAddress(city: 'Chennai'),
            creditInfo: const CreditInfo(
              enabled: true,
              limit: 5000,
              terms: '30 days',
            ),
            customFields: const [
              CustomFieldValue(fieldId: 'cf1', value: 'Gold'),
            ],
          ),
        );
        expect(created.id, 'c_new');
        expect(createBody!['full_name'], 'Asha');
        expect(createBody!['city'], 'Chennai');
        expect(createBody!['credit_enabled'], isTrue);
        expect(createBody!['credit_limit'], 5000.0);
        expect(createBody!['payment_terms'], '30_DAYS');
        expect(createBody!.containsKey('contact_infos'), isFalse);
        expect(createBody!.containsKey('name'), isFalse);
        expect((cfBody!['values'] as Map)['loyalty'], 'Gold');
        expect(cfBody!['entity_type'], 'customer');

        await repo.updateCustomer(created.copyWith(name: 'Asha R'));
        expect(patchBody!['full_name'], 'Asha R');
        expect(patchBody!.containsKey('shop_id'), isFalse);
      },
    );

    test(
      'recordPayment clears a specific order and rejects legacy customer-level clearing',
      () async {
        final calls = <String>[];
        Map<String, dynamic>? clearBody;
        final repo = _buildRepo((req) async {
          calls.add('${req.method} ${req.path}');
          if (req.method == 'POST' &&
              req.path == '/orders/ord_1/clear-outstanding') {
            clearBody = Map<String, dynamic>.from(req.data as Map);
            return _json({'ok': true});
          }
          if (req.path == '/customers/c1') {
            return _json({'id': 'c1', 'full_name': 'Asha', 'city': 'Chennai'});
          }
          if (req.path == '/orders/shop/shop_1') {
            return _json({'items': []});
          }
          if (req.path == '/custom-fields/values/customer/c1') {
            return _json({'values': <String, dynamic>{}});
          }
          if (req.path == '/custom-fields/definitions/shop/shop_1') {
            return _json({'items': []});
          }
          return _json({}, status: 404);
        });

        await repo.recordPayment(
          const PaymentCollectionRequest(
            customerId: 'c1',
            orderId: 'ord_1',
            invoiceNo: 'INV-1',
            amount: 200,
            paymentMethod: 'upi',
            notes: 'paid',
          ),
        );
        expect(clearBody!['amount'], 200.0);
        expect(clearBody!['payment_method'], 'UPI');
        expect(clearBody!['note'], contains('paid'));
        expect(calls, contains('POST /orders/ord_1/clear-outstanding'));
        expect(calls, isNot(contains('POST /customers/outstanding/clear')));

        await expectLater(
          repo.recordPayment(
            const PaymentCollectionRequest(
              customerId: 'c1',
              orderId: 'general-1',
              invoiceNo: '',
              amount: 10,
              paymentMethod: 'cash',
            ),
          ),
          throwsA(isA<ApiException>()),
        );
      },
    );

    test(
      'getCustomerOrders & getClearingHistory use order service endpoints',
      () async {
        final repo = _buildRepo((req) async {
          if (req.path == '/orders/shop/shop_1') {
            return _json({
              'items': [
                {
                  'id': 'o1',
                  'ui_id': 'ORD-1',
                  'customer_id': 'c1',
                  'grand_total': 1000,
                  'remaining_amount': 300,
                  'order_date': '2026-02-01T10:00:00Z',
                  'items': [],
                },
              ],
            });
          }
          if (req.path == '/orders/payments/customer/c1') {
            return _json({
              'shop_id': 'shop_1',
              'customer_id': 'c1',
              'count': 1,
              'payments': [
                {
                  'id': 'ph1',
                  'order_id': 'o1',
                  'customer_id': 'c1',
                  'paid_amount': 500,
                  'remaining_amount': 300,
                  'payment_method': 'UPI',
                  'entry_type': 'PAYMENT',
                  'note': 'part payment',
                  'created_at': '2026-02-02T10:00:00Z',
                },
              ],
            });
          }
          return _json({}, status: 404);
        });

        final orders = await repo.getCustomerOrders('c1');
        expect(orders, hasLength(1));
        final history = await repo.getClearingHistory('c1');
        expect(history.single.clearedAmount, 500.0);
        expect(history.single.paymentMethod, 'UPI');
      },
    );

    test('deleteCustomer & bulkDeleteCustomers call DELETE /customers/{id}', () async {
      final calls = <String>[];
      final repo = _buildRepo((req) async {
        calls.add('${req.method} ${req.path}?shop_id=${req.queryParameters['shop_id']}');
        return _json({'deleted': true});
      });
      await repo.deleteCustomer('c1');
      await repo.bulkDeleteCustomers(['c2', 'c3']);
      expect(calls, [
        'DELETE /customers/c1?shop_id=shop_1',
        'DELETE /customers/c2?shop_id=shop_1',
        'DELETE /customers/c3?shop_id=shop_1',
      ]);
    });
  });
}
