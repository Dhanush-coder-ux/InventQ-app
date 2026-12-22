import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/suppliers/data/models/supplier_ledger_model.dart';
import 'package:mobile_app/features/suppliers/data/models/supplier_model.dart';
import 'package:mobile_app/features/suppliers/data/repositories/api_supplier_repository.dart';
import 'package:mobile_app/features/suppliers/data/repositories/supplier_repository.dart';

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

ApiSupplierRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiSupplierRepository(
    apiClient: ApiClient(dio),
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiSupplierRepository & SupplierDtoMapper', () {
    test('getSuppliers maps flat payloads, purchase stats, and filters by type & outstanding', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/suppliers/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 2,
            'items': [
              {
                'id': 's1',
                'ui_id': 'SUP-001',
                'name': 'Metro Wholesale',
                'city': 'Bengaluru',
                'category': 'Distributor',
                'phone': '9900011223',
                'email': 'bill@metro.in',
                'gst_number': '29AABCM1234F1Z5',
                'has_outstanding': true,
                'updated_at': '2026-11-26T05:00:00Z',
              },
              {
                'id': 's2',
                'ui_id': 'SUP-002',
                'name': 'Apex Packaging',
                'city': 'Chennai',
                'category': 'Vendor',
                'phone': '9880011223',
                'has_outstanding': false,
                'updated_at': '2026-11-25T05:00:00Z',
              },
            ],
          });
        }
        if (options.path == '/purchases/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'pur_1',
                'supplier_id': 's1',
                'status': 'COMPLETED',
                'grand_total': 20000,
                'paid_amount': 7500,
                'remaining_amount': 12500,
              },
            ],
          });
        }
        return _json({}, status: 404);
      });

      final all = await repo.getSuppliers();
      expect(all.length, 2);
      final metro = all.firstWhere((s) => s.id == 's1');
      expect(metro.type, SupplierType.distributor);
      expect(metro.outstanding, 12500.0);
      expect(metro.totalPurchasesCount, 1);
      expect(metro.address.city, 'Bengaluru');

      final outstanding = await repo.getSuppliers(
        filter: const SupplierFilterModel(status: SupplierStatusFilter.outstanding),
      );
      expect(outstanding.map((e) => e.id).toList(), ['s1']);
      final cleared = await repo.getSuppliers(
        filter: const SupplierFilterModel(status: SupplierStatusFilter.cleared),
      );
      expect(cleared.map((e) => e.id).toList(), ['s2']);
    });

    test('createSupplier sends flat payload with inherited contact person details', () async {
      Map<String, dynamic>? sentPayload;

      final repo = _buildRepo((options) async {
        if (options.method == 'POST' && options.path == '/suppliers') {
          sentPayload = Map<String, dynamic>.from(options.data as Map);
          expect(
            options.headers.keys.map((k) => k.toLowerCase()),
            contains('x-idempotency-key'),
          );
          return _json({
            'id': 's_new',
            'ui_id': 'SUP-099',
            'name': 'Kaveri Foods',
            'city': 'Mysuru',
            'phone': '9845000111',
          });
        }
        return _json({}, status: 404);
      });

      final created = await repo.createSupplier(
        SupplierModel(
          id: '',
          name: 'Kaveri Foods',
          phone: '9845000111',
          email: 'orders@kaveri.in',
          address: const SupplierAddress(city: 'Mysuru'),
          contactPerson: SupplierContactPerson(name: 'Ramesh'),
        ),
      );

      expect(created.id, 's_new');
      expect(sentPayload!['shop_id'], 'shop_1');
      expect(sentPayload!['name'], 'Kaveri Foods');
      expect(sentPayload!['city'], 'Mysuru');
      expect(sentPayload!['phone'], '9845000111');
      expect(sentPayload!['email'], 'orders@kaveri.in');
      expect(sentPayload!['contact_person_name'], 'Ramesh');
      expect(sentPayload!['contact_person_phone'], '9845000111');
      expect(sentPayload!['contact_person_email'], 'orders@kaveri.in');
      expect(sentPayload!.containsKey('contact_infos'), isFalse);
    });

    test('getSupplierById enriches purchase stats and custom field values', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/suppliers/s1') {
          return _json({
            'id': 's1',
            'name': 'Metro Wholesale',
            'city': 'Bengaluru',
            'phone': '9900011223',
            'has_outstanding': true,
          });
        }
        if (options.path == '/purchases/shop/shop_1') {
          return _json({
            'items': [
              {
                'id': 'p1',
                'supplier_id': 's1',
                'status': 'COMPLETED',
                'grand_total': 40000,
                'paid_amount': 35000,
                'remaining_amount': 5000,
              },
            ],
          });
        }
        if (options.path == '/custom-fields/definitions/shop/shop_1') {
          return _json({
            'items': [
              {
                'id': 'sup-cf-1',
                'field_name': 'Credit Days',
                'field_key': 'credit_days',
                'data_type': 'NUMBER',
                'options': [],
              },
            ],
          });
        }
        if (options.path == '/custom-fields/values/supplier/s1') {
          return _json({
            'values': {'credit_days': '15'},
          });
        }
        return _json({}, status: 404);
      });

      final supplier = await repo.getSupplierById('s1');
      expect(supplier, isNotNull);
      expect(supplier!.totalPurchasesCount, 1);
      expect(supplier.totalPurchasedAmount, 40000.0);
      expect(supplier.totalPaidAmount, 35000.0);
      expect(supplier.outstanding, 5000.0);
      expect(supplier.customFields.single.fieldId, 'sup-cf-1');
      expect(supplier.customFields.single.value, '15');
    });

    test('getSupplierLedger maps purchase payments and computes running balances', () async {
      final repo = _buildRepo((options) async {
        expect(options.path, '/purchases/payments/supplier/s1');
        return _json({
          'shop_id': 'shop_1',
          'supplier_id': 's1',
          'count': 2,
          'payments': [
            {
              'id': 'l1',
              'purchase_id': 'pur_1',
              'supplier_id': 's1',
              'entry_type': 'PURCHASE',
              'remaining_amount': 10000,
              'paid_amount': 0,
              'note': 'Purchase created',
              'created_at': '2026-11-20T10:00:00Z',
            },
            {
              'id': 'l2',
              'purchase_id': 'pur_1',
              'supplier_id': 's1',
              'entry_type': 'PAYMENT',
              'remaining_amount': 6000,
              'paid_amount': 4000,
              'payment_method': 'UPI',
              'note': 'Part payment',
              'created_at': '2026-11-21T10:00:00Z',
            },
          ],
        });
      });

      final ledger = await repo.getSupplierLedger('s1');
      expect(ledger.length, 2);
      expect(ledger.first.id, 'l2');
      expect(ledger.first.type, SupplierLedgerEntryType.payment);
      expect(ledger.first.amount, 4000.0);
      expect(ledger.first.runningSupplierBalance, 6000.0);
      expect(ledger.last.id, 'l1');
      expect(ledger.last.type, SupplierLedgerEntryType.purchase);
      expect(ledger.last.runningSupplierBalance, 10000.0);
    });

    test('supplierRepositoryProvider switches cleanly between mock and live modes', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(mockContainer.read(supplierRepositoryProvider), isA<MockSupplierRepository>());

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(liveContainer.read(supplierRepositoryProvider), isA<ApiSupplierRepository>());
    });
  });
}
