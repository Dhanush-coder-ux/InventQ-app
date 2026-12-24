import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/employees/data/models/employee_model.dart';
import 'package:mobile_app/features/employees/data/models/role_permission_model.dart';
import 'package:mobile_app/features/employees/data/repositories/api_employee_repository.dart';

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

ApiEmployeeRepository _buildRepo(
  _Handler handler, {
  String? city = 'Chennai',
}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiEmployeeRepository(
    apiClient: ApiClient(dio),
    shopIdGetter: () => 'shop_1',
    shopNameGetter: () => 'Alpha Store',
    shopCityGetter: () => city,
  );
}

EmployeeModel _employee({
  String id = 'e1',
  String name = 'Karthik',
  EmployeeRole role = EmployeeRole.admin,
}) {
  final now = DateTime(2026, 1, 1);
  return EmployeeModel(
    id: id,
    uiId: 'EMP-1',
    shopId: 'shop_1',
    shopName: 'Alpha Store',
    name: name,
    email: 'karthik@example.in',
    mobileNumber: '9876543210',
    role: role,
    department: EmployeeDepartment.manager,
    joinedDate: now,
    salaryRange: 25000,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('ApiEmployeeRepository & EmployeeDtoMapper', () {
    test('getEmployees calls /employees/shop/{shopId} and applies local filters', () async {
      final repo = _buildRepo((req) async {
        if (req.path == '/employees/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 2,
            'items': [
              {
                'id': 'e1',
                'ui_id': 'EMP-1',
                'full_name': 'Karthik',
                'email': 'k@example.in',
                'phone': '9876543210',
                'role': 'ADMIN',
                'department': 'operations',
                'joined_date': '2026-01-01',
                'city': 'Chennai',
                'created_at': '2026-01-01T00:00:00Z',
              },
              {
                'id': 'e2',
                'ui_id': 'EMP-2',
                'full_name': 'Biller B',
                'email': 'b@example.in',
                'phone': '9999999999',
                'role': 'BILLER',
                'city': 'Chennai',
              },
            ],
          });
        }
        return _json({}, status: 404);
      });

      final all = await repo.getEmployees();
      expect(all, hasLength(2));
      expect(all.firstWhere((e) => e.id == 'e1').name, 'Karthik');
      expect(all.firstWhere((e) => e.id == 'e1').mobileNumber, '9876543210');

      final admins = await repo.getEmployees(
        filter: const EmployeeFilterModel(role: EmployeeRole.admin),
      );
      expect(admins.map((e) => e.id), ['e1']);
      final search = await repo.getEmployees(
        filter: const EmployeeFilterModel(searchQuery: 'biller'),
      );
      expect(search.map((e) => e.id), ['e2']);
    });

    test('getEmployeeById returns null on 404 and maps detail when found', () async {
      final missing = _buildRepo((_) async => _json({'detail': 'not found'}, status: 404));
      expect(await missing.getEmployeeById('missing'), isNull);

      final repo = _buildRepo((req) async {
        if (req.path == '/employees/e1') {
          expect(req.queryParameters['shop_id'], 'shop_1');
          return _json({
            'id': 'e1',
            'ui_id': 'EMP-1',
            'shop_id': 'shop_1',
            'full_name': 'Karthik',
            'email': 'k@example.in',
            'phone': '9876543210',
            'role': 'SUPER_ADMIN',
            'department': 'management',
            'joined_date': '2026-01-01',
            'city': 'Chennai',
            'salary': 35000,
          });
        }
        return _json({}, status: 404);
      });
      final found = await repo.getEmployeeById('e1');
      expect(found, isNotNull);
      expect(found!.name, 'Karthik');
      expect(found.role, EmployeeRole.superAdmin);
      expect(found.salaryRange, 35000.0);
    });

    test('createEmployee posts the flat EmployeeCreateRequest with shop city', () async {
      Map<String, dynamic>? sent;
      final repo = _buildRepo((req) async {
        if (req.method == 'GET' && req.path == '/employees/shop/shop_1') {
          return _json({'items': []});
        }
        if (req.method == 'POST' && req.path == '/employees') {
          sent = Map<String, dynamic>.from(req.data as Map);
          expect(
            req.headers.keys.map((k) => k.toLowerCase()),
            contains('x-idempotency-key'),
          );
          return _json({
            'id': 'e_new',
            'ui_id': 'EMP-9',
            'shop_id': 'shop_1',
            'full_name': 'Karthik',
            'email': 'k@example.in',
            'phone': '9876543210',
            'role': 'ADMIN',
            'department': 'manager',
            'city': 'Chennai',
          });
        }
        return _json({}, status: 404);
      });

      final created = await repo.createEmployee(_employee());
      expect(created.id, 'e_new');
      expect(sent!['shop_id'], 'shop_1');
      expect(sent!['full_name'], 'Karthik');
      expect(sent!['email'], 'karthik@example.in');
      expect(sent!['phone'], '9876543210');
      expect(sent!['city'], 'Chennai');
      expect(sent!['role'], 'ADMIN');
      expect(sent!['department'], 'manager');
      expect(sent!['salary'], 25000.0);
      expect(sent!.containsKey('name'), isFalse);
      expect(sent!.containsKey('mobile_number'), isFalse);
      expect(sent!.containsKey('additional_infos'), isFalse);
    });

    test('updateEmployee PATCHes /employees/{id} and protects the last admin', () async {
      Map<String, dynamic>? patchBody;
      var adminCount = 2;
      final repo = _buildRepo((req) async {
        if (req.method == 'GET' && req.path == '/employees/e1') {
          return _json({
            'id': 'e1',
            'full_name': 'Karthik',
            'email': 'k@example.in',
            'phone': '9876543210',
            'role': 'SUPER_ADMIN',
            'city': 'Chennai',
          });
        }
        if (req.method == 'GET' && req.path == '/employees/shop/shop_1') {
          return _json({
            'items': List.generate(
              adminCount,
              (i) => {
                'id': 'a$i',
                'full_name': 'Admin $i',
                'email': 'a$i@example.in',
                'phone': '9876543210',
                'role': 'SUPER_ADMIN',
                'city': 'Chennai',
              },
            ),
          });
        }
        if (req.method == 'PATCH' && req.path == '/employees/e1') {
          patchBody = Map<String, dynamic>.from(req.data as Map);
          return _json({
            'id': 'e1',
            'full_name': 'Karthik R',
            'email': 'k@example.in',
            'phone': '9876543210',
            'role': 'ADMIN',
            'city': 'Chennai',
          });
        }
        return _json({}, status: 404);
      });

      await repo.updateEmployee(
        _employee(role: EmployeeRole.admin).copyWith(name: 'Karthik R'),
      );
      expect(patchBody!['full_name'], 'Karthik R');
      expect(patchBody!['role'], 'ADMIN');

      adminCount = 1;
      await expectLater(
        repo.updateEmployee(
          _employee(role: EmployeeRole.admin).copyWith(name: 'Only Admin'),
        ),
        throwsStateError,
      );
    });

    test('delete & bulkDelete call DELETE /employees/{id}; direct verify is unsupported', () async {
      final calls = <String>[];
      final repo = _buildRepo((req) async {
        calls.add('${req.method} ${req.path}?shop_id=${req.queryParameters['shop_id']}');
        return _json({'deleted': true});
      });
      await repo.deleteEmployee('e1');
      final bulk = await repo.bulkDeleteEmployees(['e2']);
      expect(bulk.deletedCount, 1);
      expect(bulk.failedCount, 0);
      expect(calls, [
        'DELETE /employees/e1?shop_id=shop_1',
        'DELETE /employees/e2?shop_id=shop_1',
      ]);
      await expectLater(
        repo.verifyEmployeeInvite('token'),
        throwsA(isA<ApiException>()),
      );
    });

    test('resends a pending invitation in the active shop', () async {
      RequestOptions? request;
      final repo = _buildRepo((options) async {
        if (options.method == 'GET') {
          return _json({'id': 'e1', 'full_name': 'Staff', 'role': 'BILLER'});
        }
        request = options;
        return _json({'sent': true});
      });

      expect((await repo.resendVerificationInvite('e1')).id, 'e1');
      expect(request?.method, 'POST');
      expect(request?.path, '/employees/e1/resend-activation');
      expect(request?.queryParameters['shop_id'], isNotEmpty);
    });

    test('fetchAllowedModules derives the local RBAC matrix without HTTP', () async {
      final repo = _buildRepo((_) async => _json({}, status: 500));
      final modules = await repo.fetchAllowedModules(syncRole: EmployeeRole.admin);
      expect(modules, contains(AppModuleKey.dashboard));
      expect(repo.getAllowedModulesForRole(EmployeeRole.admin), modules);
    });
  });
}
