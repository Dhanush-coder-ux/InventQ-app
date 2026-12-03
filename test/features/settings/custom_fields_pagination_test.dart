import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/employees/data/repositories/api_employee_repository.dart';
import 'package:mobile_app/features/employees/data/repositories/employee_repository.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/providers/settings_providers.dart';
import 'package:mobile_app/features/settings/data/repositories/api_settings_repository.dart';
import 'package:mobile_app/features/settings/data/repositories/printer_settings_store.dart';
import 'package:mobile_app/features/settings/data/repositories/settings_repository.dart';
import 'package:mobile_app/features/settings/presentation/screens/custom_fields_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _ReqHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttp implements HttpClientAdapter {
  final _ReqHandler handler;

  _FakeHttp(this.handler);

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

ResponseBody _jsonBody(dynamic payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: const {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ApiSettingsRepository _buildApiRepo(
  _ReqHandler handler, {
  String shopId = 'shop_cf_1',
}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeHttp(handler)
    ..interceptors.add(ErrorInterceptor());
  final client = ApiClient(dio);

  final store = PrinterSettingsStore();
  return ApiSettingsRepository(
    apiClient: client,
    employeeRepository: ApiEmployeeRepository(
      apiClient: client,
      shopIdGetter: () => shopId,
    ),
    productRepository: ApiProductRepository(
      apiClient: client,
      shopIdGetter: () => shopId,
    ),
    shopIdGetter: () => shopId,
    userIdGetter: () => 'user_1',
    printerStore: store,
  );
}

class _FakeUiSettingsRepo extends MockSettingsRepository {
  int getCalls = 0;
  Object? errorToThrow;
  Completer<void>? gate;
  final List<CustomFieldDefinition> extraFields = [];

  _FakeUiSettingsRepo(super.employeeRepo, super.productRepo);

  @override
  Future<List<CatalogCategoryItem>> getCategoryItems() async => const [
        CatalogCategoryItem(id: 'cat_elec', name: 'Electronics', usageCount: 2),
      ];

  @override
  Future<List<CustomFieldDefinition>> getCustomFields(
    CustomFieldScope scope, {
    String? categoryId,
    String search = '',
    String? fieldType,
  }) async {
    getCalls++;
    if (gate != null && !gate!.isCompleted) {
      await gate!.future;
    }
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    final list = extraFields.isNotEmpty
        ? extraFields
        : await super.getCustomFields(
            scope,
            categoryId: categoryId,
            search: search,
            fieldType: fieldType,
          );
    final q = search.trim().toLowerCase();
    return list.where((f) {
      if (categoryId == 'global' && f.categoryId != null) return false;
      if (categoryId != null &&
          categoryId != 'ALL' &&
          categoryId != 'global' &&
          f.categoryId != categoryId) {
        return false;
      }
      if (fieldType != null && fieldType != 'ALL' && f.type != fieldType) {
        return false;
      }
      if (q.isNotEmpty &&
          !f.labelName.toLowerCase().contains(q) &&
          !f.fieldName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Custom Fields HTTP 422 Fix & Multi-Page Pagination', () {
    test('never sends limit > 100 and fetches + deduplicates >100 items across pages', () async {
      final requestedPages = <int>[];
      final requestedLimits = <int>[];

      // Build 125 unique product custom fields (IDs cf_001 .. cf_125)
      final all125 = List.generate(
        125,
        (i) => {
          'id': 'cf_${i + 1}',
          'field_name': 'attr_${i + 1}',
          'label_name': 'Attribute ${i + 1}',
          'type': i % 2 == 0 ? 'text' : 'number',
          'required': false,
          'visible_online': true,
        },
      );

      final repo = _buildApiRepo((req) async {
        if (req.method == 'GET' &&
            req.path == '/inventories/custom-fields/shop_cf_1') {
          final rawLimit = req.queryParameters['limit'];
          final parsedLimit = rawLimit is int
              ? rawLimit
              : int.tryParse(rawLimit?.toString() ?? '') ?? 10;

          // Enforce FastAPI constraint: Query(10, ge=1, le=100)
          if (parsedLimit > 100 || parsedLimit < 1) {
            return _jsonBody(
              {
                'detail': [
                  {
                    'type': 'less_than_equal',
                    'loc': ['query', 'limit'],
                    'msg': 'Input should be less than or equal to 100',
                    'input': '$parsedLimit',
                    'ctx': {'le': 100},
                  },
                ],
              },
              statusCode: 422,
            );
          }

          final page = req.queryParameters['page'] is int
              ? req.queryParameters['page'] as int
              : int.tryParse(req.queryParameters['page']?.toString() ?? '1') ?? 1;
          requestedPages.add(page);
          requestedLimits.add(parsedLimit);

          final start = (page - 1) * parsedLimit;
          final slice = start >= all125.length
              ? <Map<String, dynamic>>[]
              : all125.sublist(
                  start,
                  (start + parsedLimit).clamp(0, all125.length),
                );
          // Inject an overlapping boundary duplicate on page 2 to verify dedup
          final items = page == 2 && start > 0
              ? [all125[start - 1], ...slice]
              : slice;
          final totalPages = (all125.length / parsedLimit).ceil();

          return _jsonBody({
            'detail': {'status_code': 200, 'msg': 'Fields Fetched', 'success': true},
            'data': {
              'items': items,
              'total': all125.length,
              'page': page,
              'limit': parsedLimit,
              'total_pages': totalPages,
            },
          });
        }
        return _jsonBody({'data': []});
      });

      final fields = await repo.getCustomFields(CustomFieldScope.product);

      expect(fields.length, 125);
      expect(fields.map((e) => e.id).toSet().length, 125);
      expect(fields.first.id, 'cf_1');
      expect(fields.last.id, 'cf_125');
      expect(requestedLimits, everyElement(lessThanOrEqualTo(100)));
      expect(requestedPages, [1, 2, 3]);
    });

    test('forwards search, category_id, and field_type with page=1 reset and handles all 4 scopes', () async {
      final recordedQueries = <String, Map<String, dynamic>>{};

      final repo = _buildApiRepo((req) async {
        recordedQueries['${req.method} ${req.path}'] =
            Map<String, dynamic>.from(req.queryParameters);
        if (req.path == '/inventories/custom-fields/shop_cf_1') {
          return _jsonBody({
            'data': {
              'items': [
                {
                  'id': 'p1',
                  'field_name': 'warranty_months',
                  'label_name': 'Warranty Months',
                  'type': 'number',
                  'category_id': 'cat_elec',
                },
              ],
              'total': 1,
              'page': 1,
              'limit': 50,
              'total_pages': 1,
            },
          });
        }
        if (req.path == '/purchase-fields/shop_cf_1') {
          return _jsonBody({
            'data': [
              {
                'id': 'pur1',
                'field_name': 'eway_bill',
                'label_name': 'E-Way Bill',
                'type': 'text',
              },
            ],
          });
        }
        if (req.path == '/suppliers/custom-fields/shop_cf_1') {
          return _jsonBody({
            'data': [
              {
                'id': 'sup1',
                'field_name': 'credit_days',
                'label_name': 'Credit Days',
                'type': 'number',
              },
            ],
          });
        }
        if (req.path == '/customers/custom-fields/shop_cf_1') {
          return _jsonBody({
            'data': [
              {
                'id': 'cus1',
                'field_name': 'loyalty_tier',
                'label_name': 'Loyalty Tier',
                'type': 'select',
                'options': ['Silver', 'Gold'],
              },
            ],
          });
        }
        return _jsonBody({'data': []});
      });

      final prod = await repo.getCustomFields(
        CustomFieldScope.product,
        categoryId: 'cat_elec',
        search: 'warranty',
        fieldType: 'number',
      );
      expect(prod.single.id, 'p1');
      final prodQ = recordedQueries['GET /inventories/custom-fields/shop_cf_1']!;
      expect(prodQ['page'], 1);
      expect(prodQ['limit'], 50);
      expect(prodQ['category_id'], 'cat_elec');
      expect(prodQ['search'], 'warranty');
      expect(prodQ['field_type'], 'number');

      expect((await repo.getCustomFields(CustomFieldScope.purchase)).single.id, 'pur1');
      expect((await repo.getCustomFields(CustomFieldScope.supplier)).single.id, 'sup1');
      expect((await repo.getCustomFields(CustomFieldScope.customer)).single.id, 'cus1');
    });
  });

  group('CustomFieldsSettingsScreen Error, Loading & Filter Resilience', () {
    testWidgets('shows friendly error message on 422 without leaking raw API trace and retries cleanly', (
      tester,
    ) async {
      final repo = _FakeUiSettingsRepo(
        MockEmployeeRepository(),
        MockProductRepository(),
      );
      repo.errorToThrow = const ValidationException(
        message:
            "[{'type': 'less_than_equal', 'loc': ('query', 'limit'), 'msg': 'Input should be less than or equal to 100', 'input': '200'}]",
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(home: CustomFieldsSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load custom fields'), findsOneWidget);
      expect(find.textContaining('less_than_equal'), findsNothing);
      expect(find.textContaining('422'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      // Clear error and tap Retry -> recovers cleanly
      repo.errorToThrow = null;
      repo.extraFields.add(
        const CustomFieldDefinition(
          id: 'cf_ok',
          fieldName: 'manufacturer_code',
          labelName: 'Manufacturer Code',
          type: 'text',
        ),
      );

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Manufacturer Code'), findsOneWidget);
      expect(find.text('Could not load custom fields'), findsNothing);
    });

    testWidgets('shows loading indicator while fetching, prevents duplicate identical requests, and resets filters on empty search', (
      tester,
    ) async {
      final completer = Completer<void>();
      final repo = _FakeUiSettingsRepo(
        MockEmployeeRepository(),
        MockProductRepository(),
      )..gate = completer;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(home: CustomFieldsSettingsScreen()),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(repo.getCalls, 1);

      // Tapping already-selected scope while loading does NOT fire duplicate request
      await tester.tap(find.text('Products & Inventory'));
      await tester.pump();
      expect(repo.getCalls, 1);

      completer.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);

      // Search with no match shows filtered empty state & Reset Filters button
      await tester.enterText(find.byType(TextField).first, 'non_existent_xyz');
      await tester.pumpAndSettle();
      expect(find.text('No custom fields yet'), findsOneWidget);
      expect(find.text('Reset Filters'), findsOneWidget);

      await tester.tap(find.text('Reset Filters'));
      await tester.pumpAndSettle();
      expect(find.text('Reset Filters'), findsNothing);
    });
  });
}
