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

  group('Custom Fields Utility API Integration', () {
    test('lists definitions from /custom-fields/definitions/shop/{id} and maps backend fields', () async {
      Map<String, dynamic>? query;
      final repo = _buildApiRepo((req) async {
        if (req.method == 'GET' &&
            req.path == '/custom-fields/definitions/shop/shop_cf_1') {
          query = Map<String, dynamic>.from(req.queryParameters);
          return _jsonBody({
            'shop_id': 'shop_cf_1',
            'count': 1,
            'items': [
              {
                'id': 'cf1',
                'shop_id': 'shop_cf_1',
                'entity_type': 'product',
                'category': 'cat_elec',
                'field_name': 'Warranty Months',
                'field_key': 'warranty_months',
                'data_type': 'NUMBER',
                'is_required': true,
                'visible_online': true,
                'options': [],
                'is_active': true,
              },
            ],
          });
        }
        return _jsonBody({});
      });

      final fields = await repo.getCustomFields(CustomFieldScope.product);
      expect(query?['entity_type'], 'product');
      expect(query?.containsKey('category'), isFalse);
      expect(fields.single.id, 'cf1');
      expect(fields.single.fieldName, 'warranty_months');
      expect(fields.single.labelName, 'Warranty Months');
      expect(fields.single.type, 'number');
      expect(fields.single.categoryId, 'cat_elec');
      expect(fields.single.required, isTrue);
      expect(fields.single.visibleOnline, isTrue);
    });

    test('forwards category, filters type/search client-side, and rejects purchase scope', () async {
      final recordedQueries = <String, Map<String, dynamic>>{};
      var httpCalls = 0;
      final repo = _buildApiRepo((req) async {
        httpCalls++;
        recordedQueries['${req.method} ${req.path}'] =
            Map<String, dynamic>.from(req.queryParameters);
        if (req.path == '/custom-fields/definitions/shop/shop_cf_1') {
          return _jsonBody({
            'shop_id': 'shop_cf_1',
            'count': 2,
            'items': [
              {
                'id': 'p1',
                'field_name': 'Warranty Months',
                'field_key': 'warranty_months',
                'data_type': 'NUMBER',
                'category': 'cat_elec',
              },
              {
                'id': 'p2',
                'field_name': 'Brand',
                'field_key': 'brand',
                'data_type': 'TEXT',
                'category': 'cat_elec',
              },
            ],
          });
        }
        return _jsonBody({});
      });

      final prod = await repo.getCustomFields(
        CustomFieldScope.product,
        categoryId: 'cat_elec',
        search: 'warranty',
        fieldType: 'number',
      );
      expect(prod.single.id, 'p1');
      final prodQ =
          recordedQueries['GET /custom-fields/definitions/shop/shop_cf_1']!;
      expect(prodQ['entity_type'], 'product');
      expect(prodQ['category'], 'cat_elec');

      expect(
        await repo.getCustomFields(CustomFieldScope.supplier, categoryId: 'ALL'),
        hasLength(2),
      );
      expect(
        recordedQueries['GET /custom-fields/definitions/shop/shop_cf_1']![
            'entity_type'],
        'supplier',
      );

      final before = httpCalls;
      await expectLater(
        repo.getCustomFields(CustomFieldScope.purchase),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 501)),
      );
      expect(httpCalls, before);
    });

    test('creates definitions with the backend payload and maps the response', () async {
      dynamic posted;
      final repo = _buildApiRepo((req) async {
        if (req.method == 'POST' && req.path == '/custom-fields/definitions') {
          posted = req.data;
          return _jsonBody({
            'id': 'cf9',
            'shop_id': 'shop_cf_1',
            'entity_type': 'product',
            'category': 'cat_elec',
            'field_name': 'Batch Grade',
            'field_key': 'batch_grade',
            'data_type': 'DROPDOWN',
            'is_required': true,
            'visible_online': true,
            'options': ['A', 'B'],
            'is_active': true,
          });
        }
        return _jsonBody({});
      });

      final created = await repo.createCustomField(
        CustomFieldScope.product,
        const CustomFieldDefinition(
          id: '',
          fieldName: '',
          labelName: 'Batch Grade',
          type: 'select',
          options: ['A', 'B'],
          required: true,
          visibleOnline: true,
          categoryId: 'cat_elec',
        ),
      );
      expect(posted['shop_id'], 'shop_cf_1');
      expect(posted['entity_type'], 'product');
      expect(posted['field_name'], 'Batch Grade');
      expect(posted['data_type'], 'DROPDOWN');
      expect(posted['is_required'], isTrue);
      expect(posted['visible_online'], isTrue);
      expect(posted['options'], ['A', 'B']);
      expect(posted['category'], 'cat_elec');
      expect(created.id, 'cf9');
      expect(created.fieldName, 'batch_grade');
      expect(created.labelName, 'Batch Grade');
      expect(created.type, 'select');

      await expectLater(
        repo.createCustomField(
          CustomFieldScope.purchase,
          const CustomFieldDefinition(
            id: '',
            fieldName: '',
            labelName: 'Vehicle Number',
          ),
        ),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 501)),
      );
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
