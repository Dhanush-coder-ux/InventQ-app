import 'dart:math';
import 'package:dio/dio.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../mappers/employee_dto_mapper.dart';
import '../models/employee_model.dart';
import '../models/role_permission_model.dart';
import 'employee_repository.dart';

/// Live API implementation of [IEmployeeRepository] backed by
/// `inventq-employee-service` (`/employees/*`), with local RBAC and seat
/// fallbacks because the inventq backend has no subscription endpoints.
class ApiEmployeeRepository implements IEmployeeRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;
  final String? Function()? _shopNameGetter;
  final String? Function()? _shopCityGetter;

  RolePermissionMatrix _permissionMatrix = RolePermissionMatrix.defaults();

  ApiEmployeeRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
    String? Function()? shopNameGetter,
    String? Function()? shopCityGetter,
  })  : _apiClient = apiClient,
        _shopIdGetter = shopIdGetter,
        _shopNameGetter = shopNameGetter,
        _shopCityGetter = shopCityGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for employee operation.');
    }
    return shopId;
  }

  String _shopName() => _shopNameGetter?.call()?.trim() ?? '';

  String _shopCity() => _shopCityGetter?.call()?.trim() ?? '';

  String _newIdempotencyKey() {
    final rand = Random.secure();
    final suffix =
        List.generate(8, (_) => rand.nextInt(36).toRadixString(36)).join();
    return 'mob-${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  void _validateCommonFields({
    required String name,
    required String email,
    required String mobileNumber,
    double? salaryRange,
  }) {
    if (name.trim().isEmpty) {
      throw ArgumentError('Employee name is required.');
    }
    final normalizedEmail = email.trim();
    if (!normalizedEmail.contains('@') || !normalizedEmail.contains('.')) {
      throw ArgumentError('Enter a valid email address.');
    }
    final digits = mobileNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) {
      throw ArgumentError('Mobile number must contain at least 10 digits.');
    }
    if (salaryRange != null && salaryRange < 0) {
      throw ArgumentError('Salary range cannot be negative.');
    }
  }

  List<EmployeeModel> _applyLocalFilter(
    List<EmployeeModel> items,
    EmployeeFilterModel? filter,
  ) {
    final query = (filter?.searchQuery ?? '').trim().toLowerCase();
    final filtered = items.where((emp) {
      if (filter?.activeOnly == true && !emp.isActive) return false;
      if (filter?.role != null && emp.role != filter!.role) {
        return false;
      }
      if (filter?.acceptedFilter != null &&
          emp.accepted != filter!.acceptedFilter) {
        return false;
      }
      if (filter?.fromDate != null) {
        final start = DateTime(
          filter!.fromDate!.year,
          filter.fromDate!.month,
          filter.fromDate!.day,
        );
        if (emp.joinedDate.isBefore(start)) return false;
      }
      if (filter?.toDate != null) {
        final end = DateTime(
          filter!.toDate!.year,
          filter.toDate!.month,
          filter.toDate!.day,
          23,
          59,
          59,
        );
        if (emp.joinedDate.isAfter(end)) return false;
      }
      if (query.isNotEmpty) {
        final haystack = [
          emp.name,
          emp.email,
          emp.mobileNumber,
          emp.role.label,
          emp.role.apiValue,
          emp.uiId,
          emp.id,
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered;
  }

  @override
  Future<List<EmployeeModel>> getEmployees({EmployeeFilterModel? filter}) async {
    final shopId = _requireShopId();
    final shopName = _shopName();

    final response = await _apiClient.get(
      ApiEndpoints.employeesByShop(shopId),
      queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
    );

    final mapped = ApiResponseParser.extractList(response)
        .map(
          (row) => EmployeeDtoMapper.fromApi(
            row,
            fallbackShopId: shopId,
            fallbackShopName: shopName,
          ),
        )
        .toList();

    return _applyLocalFilter(mapped, filter);
  }

  @override
  Future<EmployeeModel?> getEmployeeById(String id) async {
    final shopId = _requireShopId();
    final shopName = _shopName();
    try {
      final response = await _apiClient.get(
        ApiEndpoints.employeeById(id),
        queryParameters: <String, dynamic>{'shop_id': shopId},
      );
      final map = ApiResponseParser.extractMap(response);
      if (map == null || map.isEmpty) return null;
      return EmployeeDtoMapper.fromApi(
        map,
        fallbackShopId: shopId,
        fallbackShopName: shopName,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<EmployeeSeatQuota> getSeatQuota() async {
    final employees = await getEmployees();
    // The inventq backend has no subscription endpoints; keep the existing
    // local fallback quota rather than inventing a plan limit.
    return EmployeeSeatQuota(
      currentCount: employees.length,
      maxUsers: 50,
      planName: 'Standard Plan',
      isSubscriptionExpired: false,
    );
  }

  @override
  Future<EmployeeSeatQuota> updateSeatQuotaForTest({
    int? maxUsers,
    bool? isExpired,
  }) {
    // Live mode always reflects backend subscription limits.
    return getSeatQuota();
  }

  @override
  Future<EmployeeModel> createEmployee(EmployeeModel employee) async {
    final shopId = _requireShopId();
    final shopName = _shopName();

    final quota = await getSeatQuota();
    if (quota.isSubscriptionExpired) {
      throw StateError(
        'Subscription expired. Renew your plan to add new team members.',
      );
    }
    if (quota.currentCount >= quota.maxUsers) {
      throw StateError(
        'Staff / User Limit Reached (${quota.currentCount}/${quota.maxUsers} users). Upgrade your plan to add more members.',
      );
    }

    _validateCommonFields(
      name: employee.name,
      email: employee.email,
      mobileNumber: employee.mobileNumber,
      salaryRange: employee.salaryRange,
    );

    final response = await _apiClient.post(
      ApiEndpoints.employees,
      data: EmployeeDtoMapper.toCreatePayload(
        employee,
        shopId: shopId,
        shopCity: _shopCity(),
      ),
      options: Options(headers: {'X-Idempotency-Key': _newIdempotencyKey()}),
    );
    final map = ApiResponseParser.extractMap(response);
    if (map == null) {
      throw StateError('Invalid employee creation response from server.');
    }
    return EmployeeDtoMapper.fromApi(
      map,
      fallbackShopId: shopId,
      fallbackShopName: shopName,
    );
  }

  @override
  Future<EmployeeModel> updateEmployee(EmployeeModel employee) async {
    final shopId = _requireShopId();
    final shopName = _shopName();

    final existing = await getEmployeeById(employee.id);
    if (existing != null && existing.role == EmployeeRole.superAdmin && employee.role != EmployeeRole.superAdmin) {
      final all = await getEmployees();
      final adminCount = all.where((e) => e.isOwnerOrSuperAdmin).length;
      if (adminCount <= 1) {
        throw StateError('At least one Owner or Super Admin must remain active.');
      }
    }
    _validateCommonFields(
      name: employee.name,
      email: existing?.email ?? employee.email,
      mobileNumber: employee.mobileNumber,
      salaryRange: employee.salaryRange,
    );

    final response = await _apiClient.patch(
      ApiEndpoints.employeeById(employee.id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: EmployeeDtoMapper.toUpdatePayload(
        employee,
        shopId: shopId,
        existingRole: existing?.role,
        shopCity: _shopCity(),
      ),
    );
    final map = ApiResponseParser.extractMap(response);
    if (map == null) {
      throw StateError('Invalid employee update response from server.');
    }
    return EmployeeDtoMapper.fromApi(
      map,
      fallbackShopId: shopId,
      fallbackShopName: shopName,
    );
  }

  @override
  Future<EmployeeModel> setEmployeeActive(String employeeId, bool isActive) async {
    final shopId = _requireShopId();
    final shopName = _shopName();
    final existing = await getEmployeeById(employeeId);
    if (!isActive && existing != null && existing.role == EmployeeRole.owner) {
      throw StateError('The shop owner account cannot be deactivated.');
    }
    final response = await _apiClient.patch(
      ApiEndpoints.employeeById(employeeId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: <String, dynamic>{'is_active': isActive},
    );
    final map = ApiResponseParser.extractMap(response);
    if (map == null) {
      final refreshed = await getEmployeeById(employeeId);
      if (refreshed != null) return refreshed;
      throw StateError('Invalid employee status response from server.');
    }
    return EmployeeDtoMapper.fromApi(
      map,
      fallbackShopId: shopId,
      fallbackShopName: shopName,
    );
  }

  @override
  Future<void> deleteEmployee(String id) async {
    final shopId = _requireShopId();
    await _apiClient.delete(
      ApiEndpoints.employeeById(id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
  }

  @override
  Future<BulkDeleteResult> bulkDeleteEmployees(List<String> ids) async {
    var deleted = 0;
    final errors = <String>[];
    for (final id in ids) {
      try {
        await deleteEmployee(id);
        deleted++;
      } catch (e) {
        errors.add('$id: $e');
      }
    }
    return (
      deletedCount: deleted,
      failedCount: errors.length,
      errors: errors,
    );
  }

  @override
  Future<EmployeeModel> resendVerificationInvite(String id) async {
    final shopId = _requireShopId();
    final employee = await getEmployeeById(id);
    if (employee == null || _requireShopId() != shopId) {
      throw StateError('Select the employee in the active shop and try again.');
    }
    final response = await _apiClient.post(
      ApiEndpoints.employeeResendActivation(id),
      queryParameters: {'shop_id': shopId},
    );
    if (ApiResponseParser.extractMap(response)?['sent'] != true) {
      throw StateError('The invitation could not be resent.');
    }
    return employee;
  }

  @override
  Future<EmployeeModel> verifyEmployeeInvite(String idOrToken) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Employee invitation token verification is not supported by the backend.',
    );
  }

  /// Derives allowed modules from the local RBAC matrix. The Gateway still
  /// enforces the JWT role server-side; this is only the UI matrix.
  Future<Set<AppModuleKey>> fetchAllowedModules({EmployeeRole? syncRole}) async {
    final role = syncRole ?? EmployeeRole.biller;
    return _permissionMatrix.allowedModulesFor(role);
  }

  @override
  RolePermissionMatrix getPermissionMatrix() => _permissionMatrix;

  @override
  Set<AppModuleKey> getAllowedModulesForRole(EmployeeRole role) {
    return _permissionMatrix.allowedModulesFor(role);
  }

  @override
  RolePermissionMatrix updateRolePermissions(
    EmployeeRole role,
    Set<AppModuleKey> modules,
  ) {
    if (!_permissionMatrix.isRoleEditable(role)) {
      return _permissionMatrix;
    }
    _permissionMatrix = _permissionMatrix.withUpdatedRole(role, modules);
    return _permissionMatrix;
  }

  @override
  RolePermissionMatrix resetRolePermissions(EmployeeRole role) {
    if (!_permissionMatrix.isRoleEditable(role)) {
      return _permissionMatrix;
    }
    final defaults = RolePermissionMatrix.defaults().allowedModulesFor(role);
    _permissionMatrix = _permissionMatrix.withUpdatedRole(role, defaults);
    return _permissionMatrix;
  }
}
