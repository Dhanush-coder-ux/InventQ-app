import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/customers/data/models/custom_field.dart';
import 'package:mobile_app/features/customers/data/models/customer_ledger_model.dart';
import 'package:mobile_app/features/customers/data/models/customer_model.dart';
import 'package:mobile_app/features/customers/data/repositories/api_customer_repository.dart';
import 'package:mobile_app/features/customers/data/repositories/customer_repository.dart';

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

ApiCustomerRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiCustomerRepository(
    apiClient: ApiClient(dio),
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiCustomerRepository & CustomerDtoMapper', () {
    test('getCustomers unwraps shop list, omits walk-in, and applies credit/outstanding filters', () async {
      final repo = _buildRepo((options) async {
        expect(options.path, '/customers/by/shop/shop_1');
        return _json({
          'data': {
            'datas': [
              {
                'id': 'walk-in',
                'ui_id': 'CUST-000',
                'name': 'Walk-in Customer',
                'is_walk_in': true,
              },
              {
                'id': 'c1',
                'ui_id': 'CUST-101',
                'name': 'Rahul Sharma',
                'contact_infos': {'email': 'rahul@test.com', 'mobile_number': '9876543210'},
                'location_infos': {'full_address': 'MG Road', 'state': 'KA', 'country': 'India', 'zipcode': '560001'},
                'credit_infos': {'limit': 25000, 'terms': '7_DAYS', 'notes': 'VIP'},
                'outstanding_infos': {'amount': 4500},
                'can_have_credit': true,
              },
              {
                'id': 'c2',
                'ui_id': 'CUST-102',
                'name': 'Anita Patel',
                'contact_infos': {'mobile_number': '9988776655'},
                'can_have_credit': false,
                'outstanding': 0,
              },
            ],
          },
        });
      });

      final all = await repo.getCustomers();
      expect(all.length, 2);
      expect(all.first.id, 'c1');
      expect(all.first.outstanding, 4500.0);
      expect(all.first.creditInfo.limit, 25000.0);

      final creditOnly = await repo.getCustomers(filter: CustomerFilter.creditEnabled);
      expect(creditOnly.map((e) => e.id).toList(), ['c1']);

      final clearedOnly = await repo.getCustomers(filter: CustomerFilter.cleared);
      expect(clearedOnly.map((e) => e.id).toList(), ['c2']);
    });

    test('createCustomer & updateCustomer build FastAPI payloads and save custom field values', () async {
      Map<String, dynamic>? createdBody;
      Map<String, dynamic>? updatedBody;
      Map<String, dynamic>? valuesBody;

      final repo = _buildRepo((options) async {
        if (options.method == 'GET' && options.path == '/customers/custom-fields/shop_1') {
          return _json({
            'data': [
              {
                'id': 'cf_1',
                'field_name': 'loyalty_tier',
                'label_name': 'Loyalty Tier',
                'type': 'text',
              },
            ],
          });
        }
        if (options.method == 'POST' && options.path == '/customers') {
          createdBody = Map<String, dynamic>.from(options.data as Map);
          return _json({
            'data': {
              'id': 'c_new',
              'name': 'Meera',
              'mobile_number': '9000011111',
              'can_have_credit': true,
              'credit_infos': {'limit': 15000, 'terms': '7_DAYS'},
            },
          });
        }
        if (options.method == 'PUT' && options.path == '/customers') {
          updatedBody = Map<String, dynamic>.from(options.data as Map);
          return _json({
            'data': {
              'id': 'c_new',
              'name': 'Meera Updated',
              'mobile_number': '9000011111',
              'can_have_credit': true,
              'credit_infos': {'limit': 15000, 'terms': '7_DAYS'},
            },
          });
        }
        if (options.method == 'POST' && options.path == '/customers/custom-fields/values') {
          valuesBody = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        if (options.method == 'GET' && options.path == '/customers/by/id/shop_1/c_new') {
          return _json({
            'data': {
              'id': 'c_new',
              'name': 'Meera Updated',
              'mobile_number': '9000011111',
              'can_have_credit': true,
              'credit_infos': {'limit': 15000, 'terms': '7_DAYS'},
            },
          });
        }
        if (options.method == 'GET' && options.path == '/customers/custom-fields/values/shop_1/c_new') {
          return _json({
            'data': [
              {'field_id': 'cf_1', 'value': 'Gold'},
            ],
          });
        }
        return _json({}, status: 404);
      });

      final created = await repo.createCustomer(
        CustomerModel(
          id: '',
          name: 'Meera',
          phone: '9000011111',
          email: '',
          company: 'Meera Traders',
          customerType: 'Wholesale',
          gstNumber: '29AABCM1234D1Z5',
          creditInfo: const CreditInfo(enabled: true, limit: 15000, terms: '7_DAYS'),
          customFields: const [CustomFieldValue(fieldId: 'cf_1', value: 'Gold')],
        ),
      );
      expect(created.id, 'c_new');
      expect((createdBody!['contact_infos'] as Map).containsKey('email'), isFalse);
      expect(createdBody!['datas'], {
        'customer_type': 'Wholesale',
        'company': 'Meera Traders',
        'gst_number': '29AABCM1234D1Z5',
      });
      expect(createdBody!['custom_fields'], {'loyalty_tier': 'Gold'});
      expect(valuesBody!['customer_id'], 'c_new');

      await repo.updateCustomer(created.copyWith(name: 'Meera Updated'));
      expect(updatedBody!['id'], 'c_new');
      expect((updatedBody!['credit_infos'] as Map)['type'], 'DIRECT');
    });

    test('recordPayment settles individual invoice PAID when customer has other outstanding invoices', () async {
      Map<String, dynamic>? statusPayload;

      final repo = _buildRepo((options) async {
        if (options.path == '/customers/outstanding/clear') {
          return _json({'success': true});
        }
        if (options.path == '/customers/by/id/shop_1/c1') {
          return _json({
            // Customer still owes ₹2000 on another invoice!
            'data': {'id': 'c1', 'name': 'Rahul', 'outstanding': 2000.0},
          });
        }
        if (options.path == '/customers/custom-fields/values/shop_1/c1') {
          return _json({'data': []});
        }
        if (options.path == '/orders/status') {
          statusPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        return _json({}, status: 404);
      });

      await repo.recordPayment(
        const PaymentCollectionRequest(
          customerId: 'c1',
          orderId: 'ord_1',
          invoiceNo: 'INV-100',
          amount: 500.0,
          paymentMethod: 'UPI',
          orderOutstanding: 500.0,
        ),
      );

      final addInfos = statusPayload!['additional_infos'] as Map;
      expect(addInfos['payment_cleared'], isTrue);
      expect(addInfos['cleared_status'], 'PAID');

      // Partial settlement of that order sends PARTIAL
      await repo.recordPayment(
        const PaymentCollectionRequest(
          customerId: 'c1',
          orderId: 'ord_2',
          invoiceNo: 'INV-200',
          amount: 500.0,
          paymentMethod: 'CASH',
          orderOutstanding: 1500.0,
        ),
      );
      final partialInfos = statusPayload!['additional_infos'] as Map;
      expect(partialInfos['payment_cleared'], isFalse);
      expect(partialInfos['cleared_status'], 'PARTIAL');
    });

    test('getCustomerOrders parses exchanges into SaleReturnRecordModel for outstanding computation', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/orders/by/customer/shop_1/c1') {
          return _json({
            'data': {
              'datas': [
                {
                  'id': 'o_ex',
                  'ui_id': 'INV-EX-1',
                  'created_at': '2026-11-24T09:00:00Z',
                  'status': 'Completed',
                  'calculation_infos': {'total': 1000},
                  'payment_infos': [
                    {'method': 'ON_CREDIT', 'amount': 1000},
                  ],
                  'exchanges': [
                    {
                      'id': 'ex1',
                      'ui_id': 'EX-101',
                      'total_exchanged_amount': 300,
                      'total_replacement_amount': 500,
                      'payment_infos': [
                        {'method': 'ON_CREDIT', 'amount': 200},
                      ],
                    },
                  ],
                },
              ],
            },
          });
        }
        return _json({}, status: 404);
      });

      final orders = await repo.getCustomerOrders('c1');
      expect(orders.single.returns.length, 1);
      final ex = orders.single.returns.single;
      expect(ex.mode, 'exchange');
      expect(ex.amount, 300.0);
      expect(ex.replacementAmount, 500.0);
      expect(ex.creditAddedAmount, 200.0);
    });

    test('recordPayment calls /customers/outstanding/clear, syncs order status, and reloads customer', () async {
      final calls = <String>[];
      Map<String, dynamic>? clearPayload;

      final repo = _buildRepo((options) async {
        calls.add('${options.method} ${options.path}');
        if (options.path == '/customers/outstanding/clear') {
          clearPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        if (options.path == '/customers/by/id/shop_1/c1') {
          return _json({
            'data': {'id': 'c1', 'name': 'Rahul', 'outstanding': 0.0},
          });
        }
        if (options.path == '/customers/custom-fields/values/shop_1/c1') {
          return _json({'data': []});
        }
        if (options.path == '/orders/status') {
          return _json({'success': true});
        }
        return _json({}, status: 404);
      });

      final updated = await repo.recordPayment(
        const PaymentCollectionRequest(
          customerId: 'c1',
          orderId: 'ord_1',
          invoiceNo: 'INV-100',
          amount: 1200.0,
          paymentMethod: 'upi',
          notes: 'Settled',
        ),
      );

      expect(updated.outstanding, 0.0);
      expect(clearPayload!['customer_id'], 'c1');
      expect(clearPayload!['payment_infos'], [
        {'method': 'UPI', 'amount': 1200.0},
      ]);
      expect(
        calls,
        containsAllInOrder([
          'POST /customers/outstanding/clear',
          'PUT /orders/status',
          'GET /customers/by/id/shop_1/c1',
        ]),
      );
    });

    test('getClearingHistory and getCustomerOrders parse backend ledger & order structures', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/customers/cleared-histories/by/id/shop_1/c1') {
          return _json({
            'data': [
              {
                'id': 'h1',
                'type': 'PAYMENT',
                'payment_infos': [
                  {'method': 'UPI', 'amount': 500},
                ],
                'cleared_infos': {'outstanding_before': 1500, 'outstanding_after': 1000},
                'additional_infos': jsonEncode({'invoice_no': 'INV-10', 'cleared_amount': 500}),
                'created_at': '2026-11-25T10:00:00Z',
              },
            ],
          });
        }
        if (options.path == '/orders/by/customer/shop_1/c1') {
          return _json({
            'data': {
              'datas': [
                {
                  'id': 'o1',
                  'ui_id': 'INV-10',
                  'created_at': '2026-11-24T09:00:00Z',
                  'status': 'Completed',
                  'calculation_infos': {'total': 1500, 'taxable_amount': 1271.19, 'gst_amount': 228.81},
                  'payment_infos': [
                    {'method': 'ON_CREDIT', 'amount': 1500},
                  ],
                  'items': [
                    {'id': 'oi1', 'inventory_id': 'p1', 'name': 'Tea', 'qty': 2, 'price': 750, 'total_amount': 1500},
                  ],
                },
              ],
            },
          });
        }
        return _json({}, status: 404);
      });

      final ledger = await repo.getClearingHistory('c1');
      expect(ledger.single.invoiceNo, 'INV-10');
      expect(ledger.single.clearedAmount, 500.0);
      expect(ledger.single.outstandingAfter, 1000.0);

      final orders = await repo.getCustomerOrders('c1');
      expect(orders.single.uiId, 'INV-10');
      expect(orders.single.calculationInfos.payable, 1500.0);
      expect(orders.single.items.single.name, 'Tea');
    });

    test('deleteCustomFieldDefinition throws StateError when field already has values', () async {
      final repo = _buildRepo((options) async {
        return _json({
          'data': [
            {
              'id': 'cf_used',
              'field_name': 'tier',
              'label_name': 'Tier',
              'type': 'text',
              'has_values': true,
            },
          ],
        });
      });

      expect(
        () => repo.deleteCustomFieldDefinition('cf_used'),
        throwsA(isA<StateError>()),
      );
    });

    test('customerRepositoryProvider switches cleanly between mock and live modes', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(mockContainer.read(customerRepositoryProvider), isA<MockCustomerRepository>());

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(liveContainer.read(customerRepositoryProvider), isA<ApiCustomerRepository>());
    });
  });
}
