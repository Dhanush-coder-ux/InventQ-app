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
    test('getSuppliers maps nested payloads and filters by type & outstanding status', () async {
      final repo = _buildRepo((options) async {
        expect(options.path, '/suppliers/by/shop/shop_1');
        return _json({
          'data': {
            'datas': [
              {
                'id': 's1',
                'ui_id': 'SUP-001',
                'name': 'Metro Wholesale',
                'gst_no': '29AABCM1234F1Z5',
                'contact_infos': {'mobile_number': '9900011223', 'email': 'bill@metro.in', 'type': 'Distributor'},
                'location_infos': {'full_address': 'Yeshwanthpur', 'city': 'Bengaluru', 'state': 'Karnataka', 'zipcode': '560022'},
                'outstanding_infos': {'amount': 12500},
                'updated_at': '2026-11-26T05:00:00Z',
              },
              {
                'id': 's2',
                'ui_id': 'SUP-002',
                'name': 'Apex Packaging',
                'mobile_number': '9880011223',
                'additional_infos': {'type': 'Vendor'},
                'outstanding': 0,
                'updated_at': '2026-11-25T05:00:00Z',
              },
            ],
          },
        });
      });

      final all = await repo.getSuppliers();
      expect(all.length, 2);
      expect(all.first.type, SupplierType.distributor);
      expect(all.first.outstanding, 12500.0);

      final cleared = await repo.getSuppliers(
        filter: const SupplierFilterModel(status: SupplierStatusFilter.cleared),
      );
      expect(cleared.map((e) => e.id).toList(), ['s2']);
    });

    test('createSupplier ensures contact_person_infos inherits supplier contact when missing', () async {
      Map<String, dynamic>? sentPayload;

      final repo = _buildRepo((options) async {
        if (options.method == 'POST' && options.path == '/suppliers') {
          sentPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({
            'data': {
              'id': 's_new',
              'ui_id': 'SUP-099',
              'name': 'Kaveri Foods',
              'mobile_number': '9845000111',
            },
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
          contactPerson: SupplierContactPerson(name: 'Ramesh'),
        ),
      );

      expect(created.id, 's_new');
      final cp = sentPayload!['contact_person_infos'] as Map<String, dynamic>;
      expect(cp['name'], 'Ramesh');
      expect(cp['mobile_number'], '9845000111');
      expect(cp['email'], 'orders@kaveri.in');
    });

    test('getSupplierById enriches stats and custom field values when available', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/suppliers/by/shop_1/s1') {
          return _json({
            'data': {
              'id': 's1',
              'name': 'Metro Wholesale',
              'mobile_number': '9900011223',
              'outstanding': 5000,
            },
          });
        }
        if (options.path == '/purchases/stats/supplier/shop_1/s1') {
          return _json({
            'data': {
              'total_purchases_count': 4,
              'total_purchased_amount': 40000,
              'total_paid_amount': 35000,
            },
          });
        }
        if (options.path == '/suppliers/custom-fields/values/shop_1/s1') {
          return _json({
            'data': [
              {'field_id': 'sup-cf-1', 'value': '15 Days'},
            ],
          });
        }
        return _json({}, status: 404);
      });

      final supplier = await repo.getSupplierById('s1');
      expect(supplier, isNotNull);
      expect(supplier!.totalPurchasesCount, 4);
      expect(supplier.totalPurchasedAmount, 40000.0);
      expect(supplier.totalPaidAmount, 35000.0);
      expect(supplier.customFields.single.value, '15 Days');
    });

    test('getSupplierLedger maps entries and computes chronological running payable balances', () async {
      final repo = _buildRepo((options) async {
        expect(options.path, '/suppliers/cleared-history/shop_1/s1');
        return _json({
          'data': [
            {
              'id': 'l1',
              'entity_id': 'pur_1',
              'invoice_no': 'INV-881',
              'type': 'INCREMENT',
              'outstanding_amount': 10000,
              'cleared_amount': 0,
              'notes': 'Purchase created INV-881',
              'created_at': '2026-11-20T10:00:00Z',
            },
            {
              'id': 'l2',
              'entity_id': 'pur_1',
              'reference_no': 'PAY-1',
              'type': 'DECREMENT',
              'cleared_amount': 4000,
              'payment_method': 'UPI',
              'notes': 'Part payment',
              'created_at': '2026-11-21T10:00:00Z',
            },
            {
              'id': 'l3',
              'entity_id': 'pur_1',
              'reference_no': 'RET-1',
              'type': 'PURCHASE_RETURN',
              'cleared_amount': 0,
              'payment_method': 'ADJUSTED',
              'notes': 'Purchase return adjustment. Refund amount: 1500.00',
              'created_at': '2026-11-22T10:00:00Z',
            },
          ],
        });
      });

      final ledger = await repo.getSupplierLedger('s1');
      expect(ledger.length, 3);
      // Sorted newest first after SupplierLedgerCalculator computes running balances.
      expect(ledger.first.id, 'l3');
      expect(ledger.first.type, SupplierLedgerEntryType.purchaseReturnAdjusted);
      expect(ledger.first.adjustedAmount, 1500.0);
      expect(ledger.first.runningSupplierBalance, 4500.0);
      expect(ledger.last.id, 'l1');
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
