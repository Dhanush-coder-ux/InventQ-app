import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/employees/data/mappers/employee_dto_mapper.dart';
import 'package:mobile_app/features/employees/data/models/employee_model.dart';
import 'package:mobile_app/features/employees/data/models/role_permission_model.dart';
import 'package:mobile_app/features/employees/data/providers/employee_providers.dart';
import 'package:mobile_app/features/employees/data/repositories/api_employee_repository.dart';
import 'package:mobile_app/features/employees/data/repositories/employee_repository.dart';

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

ApiEmployeeRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  final client = ApiClient(dio);
  return ApiEmployeeRepository(
    apiClient: client,
    shopIdGetter: () => 'shop_1',
    shopNameGetter: () => 'Sharma Retail & Mart',
  );
}

Map<String, dynamic> _employeeJson({
  String id = 'emp_1',
  String uiId = 'EMP-001',
  String name = 'Ananya Rao',
  String email = 'ananya@shop.in',
  String mobile = '+91 98450 22334',
  String role = 'ADMIN',
  String? department = 'MANAGER',
  bool accepted = true,
  String joinedDate = '2026-01-15',
  String createdAt = '2026-01-15T10:00:00Z',
  double salaryRange = 45000,
}) {
  return {
    'id': id,
    'ui_id': uiId,
    'user_id': 'usr_1',
    'shop_id': 'shop_1',
    'name': name,
    'email': email,
    'mobile_number': mobile,
    'role': role,
    'department': department,
    'accepted': accepted,
    'joined_date': joinedDate,
    'created_at': createdAt,
    'updated_at': createdAt,
    'datas': {
      'salary_range': salaryRange,
      'address': {
        'full_address': '42 MG Road, Bengaluru',
        'zip_code': '560038',
      },
    },
  };
}

void main() {
  group('ApiEmployeeRepository & EmployeeDtoMapper', () {
    test('getEmployees calls /employees/by/shop/{shopId} and applies filter', () async {
      RequestOptions? captured;
      final repo = _buildRepo((req) async {
        captured = req;
        return _json({
          'detail': {'msg': 'Employees fetched successfully', 'success': true},
          'data': [
            _employeeJson(id: 'emp_1', name: 'Ananya Rao', accepted: true, role: 'ADMIN'),
            _employeeJson(
              id: 'emp_2',
              uiId: 'EMP-002',
              name: 'Karthik Nair',
              email: 'karthik@shop.in',
              role: 'BILLER',
              department: 'BILLER',
              accepted: false,
            ),
          ],
        });
      });

      final pendingBillers = await repo.getEmployees(
        filter: const EmployeeFilterModel(
          searchQuery: 'karthik',
          role: EmployeeRole.biller,
          acceptedFilter: false,
        ),
      );

      expect(captured?.path, '/employees/by/shop/shop_1');
      expect(captured?.queryParameters['limit'], 100);
      expect(captured?.queryParameters['offset'], 1);
      expect(captured?.queryParameters['role'], 'BILLER');
      expect(captured?.queryParameters['q'], 'karthik');
      expect(pendingBillers, hasLength(1));
      expect(pendingBillers.first.id, 'emp_2');
      expect(pendingBillers.first.salaryRange, 45000);
      expect(pendingBillers.first.address.zipCode, '560038');
      expect(pendingBillers.first.department, EmployeeDepartment.biller);
    });

    test('getEmployeeById returns null on 404 and maps detail when found', () async {
      final repo = _buildRepo((req) async {
        if (req.path == '/employees/by/shop_1/missing') {
          return _json({'detail': {'msg': 'Not found'}}, status: 404);
        }
        return _json({'data': _employeeJson(id: 'emp_9', name: 'Meera')});
      });

      expect(await repo.getEmployeeById('missing'), isNull);
      final found = await repo.getEmployeeById('emp_9');
      expect(found, isNotNull);
      expect(found!.name, 'Meera');
    });

    test('createEmployee enforces subscription seat quota and expired status', () async {
      final now = DateTime(2026, 2, 10);
      final candidate = EmployeeModel(
        id: '',
        uiId: '',
        shopId: 'shop_1',
        shopName: 'Sharma Retail & Mart',
        name: 'Vikram Singh',
        email: 'vikram@shop.in',
        mobileNumber: '9876543210',
        role: EmployeeRole.biller,
        department: EmployeeDepartment.sales,
        joinedDate: now,
        salaryRange: 25000,
        address: const EmployeeAddress(fullAddress: 'BTM Layout', zipCode: '560076'),
        createdAt: now,
        updatedAt: now,
      );

      final expiredRepo = _buildRepo((req) async {
        if (req.path == '/employees/by/shop/shop_1') {
          return _json({'data': [_employeeJson()]});
        }
        if (req.path == '/shops/subscriptions/current/shop_1') {
          return _json({
            'has_subscription': true,
            'plan_name': 'Basic Plan',
            'status': 'expired',
            'limits': {'max_users': 5},
            'usage': {'current_users': 1},
          });
        }
        return _json({});
      });

      await expectLater(
        expiredRepo.createEmployee(candidate),
        throwsA(isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('Subscription expired'),
        )),
      );

      final fullRepo = _buildRepo((req) async {
        if (req.path == '/employees/by/shop/shop_1') {
          return _json({'data': [_employeeJson(), _employeeJson(id: 'emp_2')]});
        }
        if (req.path == '/shops/subscriptions/current/shop_1') {
          return _json({
            'has_subscription': true,
            'plan_name': 'Basic Plan',
            'status': 'active',
            'limits': {'max_users': 2},
            'usage': {'current_users': 2},
          });
        }
        return _json({});
      });

      await expectLater(
        fullRepo.createEmployee(candidate),
        throwsA(isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('Limit Reached'),
        )),
      );
    });

    test('createEmployee posts CreateEmployeeSchema and maps create response without updated_at', () async {
      dynamic capturedBody;
      final now = DateTime(2026, 2, 10);
      final repo = _buildRepo((req) async {
        if (req.path == '/employees/by/shop/shop_1') {
          return _json({'data': [_employeeJson()]});
        }
        if (req.path == '/shops/subscriptions/current/shop_1') {
          return _json({
            'has_subscription': true,
            'plan_name': 'Pro Plan',
            'status': 'active',
            'limits': {'max_users': 10},
            'usage': {'current_users': 1},
          });
        }
        if (req.method == 'POST' && req.path == '/employees') {
          capturedBody = req.data;
          return _json({
            'detail': {'msg': 'Employee invited successfully', 'success': true},
            'data': {
              'id': 'emp_new',
              'ui_id': 'EMP-009',
              'user_id': 'usr_new',
              'shop_id': 'shop_1',
              'name': 'Vikram Singh',
              'email': 'vikram@shop.in',
              'mobile_number': '9876543210',
              'role': 'BILLER',
              'department': 'SALES',
              'accepted': false,
              'created_at': '2026-02-10T09:30:00Z',
              'joined_date': '2026-02-10',
              'datas': {
                'salary_range': 25000,
                'address': {'full_address': 'BTM Layout', 'zip_code': '560076'},
              },
            },
          }, status: 201);
        }
        return _json({});
      });

      final created = await repo.createEmployee(
        EmployeeModel(
          id: '',
          uiId: '',
          shopId: 'shop_1',
          shopName: 'Sharma Retail & Mart',
          name: 'Vikram Singh',
          email: 'vikram@shop.in',
          mobileNumber: '9876543210',
          role: EmployeeRole.biller,
          department: EmployeeDepartment.sales,
          joinedDate: now,
          salaryRange: 25000,
          address: const EmployeeAddress(fullAddress: 'BTM Layout', zipCode: '560076'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      expect(capturedBody['shop_id'], 'shop_1');
      expect(capturedBody['joined_date'], '2026-02-10');
      expect(capturedBody['additional_infos']['salary_range'], 25000);
      expect(created.id, 'emp_new');
      expect(created.uiId, 'EMP-009');
      expect(created.accepted, isFalse);
      expect(created.updatedAt, created.createdAt);
    });

    test('updateEmployee locks OWNER role and posts UpdateEmployeeSchema', () async {
      dynamic capturedPut;
      final now = DateTime(2026, 2, 10);
      final repo = _buildRepo((req) async {
        if (req.method == 'GET' && req.path == '/employees/by/shop_1/emp_owner') {
          return _json({'data': _employeeJson(id: 'emp_owner', role: 'OWNER')});
        }
        if (req.method == 'PUT' && req.path == '/employees') {
          capturedPut = req.data;
          return _json({
            'data': _employeeJson(
              id: 'emp_owner',
              name: 'Rajesh Updated',
              role: 'OWNER',
            ),
          });
        }
        return _json({});
      });

      final updated = await repo.updateEmployee(
        EmployeeModel(
          id: 'emp_owner',
          uiId: 'EMP-001',
          shopId: 'shop_1',
          shopName: 'Sharma Retail & Mart',
          name: 'Rajesh Updated',
          email: 'owner@shop.in',
          mobileNumber: '9845011220',
          role: EmployeeRole.biller,
          joinedDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      expect(capturedPut['role'], 'OWNER');
      expect(capturedPut.containsKey('email'), isFalse);
      expect(updated.name, 'Rajesh Updated');
      expect(updated.role, EmployeeRole.owner);
    });

    test('delete, bulkDelete, resendVerificationInvite, verifyEmployeeInvite', () async {
      final calls = <String>[];
      final repo = _buildRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.method == 'DELETE' && req.path == '/employees/shop_1/emp_2') {
          return _json({'data': _employeeJson(id: 'emp_2')});
        }
        if (req.method == 'POST' && req.path == '/employees/shop_1/bulk-delete') {
          return _json({
            'data': {
              'deleted_count': 2,
              'failed_count': 1,
              'errors': ['Cannot delete owner'],
            },
          });
        }
        if (req.method == 'POST' && req.path == '/employees/verify/resend') {
          return _json({
            'data': {'id': 'emp_2', 'shop_id': 'shop_1'},
          });
        }
        if (req.method == 'GET' && req.path == '/employees/by/shop_1/emp_2') {
          return _json({'data': _employeeJson(id: 'emp_2', accepted: false)});
        }
        if (req.method == 'POST' && req.path == '/employees/verify/token') {
          return _json({
            'data': {'success': true, 'employee_id': 'emp_2', 'shop_id': 'shop_1'},
          });
        }
        return _json({});
      });

      await repo.deleteEmployee('emp_2');
      final bulk = await repo.bulkDeleteEmployees(['emp_2', 'emp_3', 'emp_owner']);
      expect(bulk.deletedCount, 2);
      expect(bulk.failedCount, 1);
      expect(bulk.errors, ['Cannot delete owner']);

      final resent = await repo.resendVerificationInvite('emp_2');
      expect(resent.lastInviteSentAt, isNotNull);

      await expectLater(
        repo.verifyEmployeeInvite('emp_2'),
        throwsA(isA<StateError>()),
      );

      final accepted = await repo.verifyEmployeeInvite('header.payload.signature');
      expect(accepted.accepted, isTrue);
      expect(calls, contains('DELETE /employees/shop_1/emp_2'));
      expect(calls, contains('POST /employees/shop_1/bulk-delete'));
      expect(calls, contains('POST /employees/verify/resend'));
      expect(calls, contains('POST /employees/verify/token'));
    });

    test('fetchAllowedModules and employeeRepositoryProvider switch mock/live cleanly', () async {
      final modules = EmployeeDtoMapper.parseAllowedModules({
        'detail': {'msg': 'Allowed modules fetched successfully', 'success': true},
        'data': ['DASHBOARD', 'BILLING', 'SALES', 'ONLINE_ORDERS'],
      });
      expect(
        modules,
        equals({
          AppModuleKey.dashboard,
          AppModuleKey.billing,
          AppModuleKey.sales,
          AppModuleKey.onlineOrders,
        }),
      );

      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(
        mockContainer.read(employeeRepositoryProvider),
        isA<MockEmployeeRepository>(),
      );

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(
        liveContainer.read(employeeRepositoryProvider),
        isA<ApiEmployeeRepository>(),
      );
    });
  });
}
