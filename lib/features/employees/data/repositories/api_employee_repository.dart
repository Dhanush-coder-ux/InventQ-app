import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../mappers/employee_dto_mapper.dart';
import '../models/employee_model.dart';
import '../models/role_permission_model.dart';
import 'employee_repository.dart';

/// Live API implementation of [IEmployeeRepository] backed by
/// `Hyperlocal-ShopEmp-Service` (`/employees/*` and `/shops/subscriptions/*`).
class ApiEmployeeRepository implements IEmployeeRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;
  final String? Function()? _shopNameGetter;

  RolePermissionMatrix _permissionMatrix = RolePermissionMatrix.defaults();

  ApiEmployeeRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
    String? Function()? shopNameGetter,
  })  : _apiClient = apiClient,
        _shopIdGetter = shopIdGetter,
        _shopNameGetter = shopNameGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for employee operation.');
    }
    return shopId;
  }

  String _shopName() => _shopNameGetter?.call()?.trim() ?? '';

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

    final query = filter?.searchQuery.trim();
    final role = filter?.role?.apiValue;
    final fromDate =
        filter?.fromDate != null ? EmployeeDtoMapper.formatYmd(filter!.fromDate!) : null;
    final toDate =
        filter?.toDate != null ? EmployeeDtoMapper.formatYmd(filter!.toDate!) : null;

    final response = await _apiClient.get(
      '${ApiEndpoints.employees}/by/shop/$shopId',
      queryParameters: <String, dynamic>{
        'limit': 100,
        'offset': 1,
        'timezone': 'Asia/Kolkata',
        if (query != null && query.isNotEmpty) 'q': query,
        'role': ?role,
        'from_date': ?fromDate,
        'to_date': ?toDate,
      },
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
        '${ApiEndpoints.employees}/by/$shopId/$id',
        queryParameters: const <String, dynamic>{'timezone': 'Asia/Kolkata'},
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
    final shopId = _requireShopId();
    final employees = await getEmployees();

    try {
      final response = await _apiClient.get(
        '${ApiEndpoints.subscriptions}/current/$shopId',
      );
      final map = ApiResponseParser.extractMap(response);
      if (map == null) {
        return EmployeeSeatQuota(
          currentCount: employees.length,
          maxUsers: 50,
          planName: 'Standard Plan',
          isSubscriptionExpired: false,
        );
      }
      return EmployeeDtoMapper.seatQuotaFromSubscription(
        map,
        currentEmployeeCount: employees.length,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        return EmployeeSeatQuota(
          currentCount: employees.length,
          maxUsers: 50,
          planName: 'Standard Plan',
          isSubscriptionExpired: false,
        );
      }
      rethrow;
    }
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
      data: EmployeeDtoMapper.toCreatePayload(employee, shopId: shopId),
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

    final response = await _apiClient.put(
      ApiEndpoints.employees,
      data: EmployeeDtoMapper.toUpdatePayload(
        employee,
        shopId: shopId,
        existingRole: existing?.role,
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
  Future<void> deleteEmployee(String id) async {
    final shopId = _requireShopId();
    final target = await getEmployeeById(id);
    if (target != null) {
      if (target.role == EmployeeRole.owner) {
        throw StateError('Shop Owner account (${target.name}) cannot be removed.');
      }
      if (target.role == EmployeeRole.superAdmin) {
        final all = await getEmployees();
        final adminCount = all.where((e) => e.isOwnerOrSuperAdmin).length;
        if (adminCount <= 1) {
          throw StateError('At least one Owner or Super Admin must remain active.');
        }
      }
    }
    await _apiClient.delete('${ApiEndpoints.employees}/$shopId/$id');
  }

  @override
  Future<BulkDeleteResult> bulkDeleteEmployees(List<String> ids) async {
    if (ids.isEmpty) {
      return (deletedCount: 0, failedCount: 0, errors: const <String>[]);
    }
    final shopId = _requireShopId();
    final all = await getEmployees();
    final byId = {for (final e in all) e.id: e};
    var remainingAdmins = all.where((e) => e.isOwnerOrSuperAdmin).length;

    final allowedIds = <String>[];
    final preErrors = <String>[];
    for (final id in ids) {
      final emp = byId[id];
      if (emp != null && emp.role == EmployeeRole.owner) {
        preErrors.add('Shop Owner account (${emp.name}) cannot be removed.');
        continue;
      }
      if (emp != null && emp.role == EmployeeRole.superAdmin) {
        if (remainingAdmins <= 1) {
          preErrors.add('At least one Owner or Super Admin must remain active.');
          continue;
        }
        remainingAdmins--;
      }
      allowedIds.add(id);
    }

    if (allowedIds.isEmpty) {
      return (
        deletedCount: 0,
        failedCount: preErrors.length,
        errors: preErrors,
      );
    }

    final response = await _apiClient.post(
      '${ApiEndpoints.employees}/$shopId/bulk-delete',
      data: <String, dynamic>{'ids': allowedIds},
    );
    final apiRes = EmployeeDtoMapper.bulkDeleteResultFromApi(
      response,
      requestedCount: allowedIds.length,
    );
    return (
      deletedCount: apiRes.deletedCount,
      failedCount: apiRes.failedCount + preErrors.length,
      errors: [...preErrors, ...apiRes.errors],
    );
  }

  @override
  Future<EmployeeModel> resendVerificationInvite(String id) async {
    final shopId = _requireShopId();
    final response = await _apiClient.post(
      '${ApiEndpoints.employees}/verify/resend',
      data: <String, dynamic>{'id': id, 'shop_id': shopId},
    );
    final fetched = await getEmployeeById(id);
    if (fetched != null) {
      return fetched.copyWith(lastInviteSentAt: DateTime.now());
    }
    final map = ApiResponseParser.extractMap(response);
    if (map != null && map.containsKey('email')) {
      return EmployeeDtoMapper.fromApi(
        map,
        fallbackShopId: shopId,
        fallbackShopName: _shopName(),
      ).copyWith(lastInviteSentAt: DateTime.now());
    }
    throw StateError('Verification email sent, but employee record could not be reloaded.');
  }

  @override
  Future<EmployeeModel> verifyEmployeeInvite(String idOrToken) async {
    final trimmed = idOrToken.trim();
    if (!trimmed.contains('.')) {
      throw StateError(
        'Invitation acceptance requires a verification token link. Use Resend Invite so the staff member can accept via email.',
      );
    }

    final response = await _apiClient.post(
      '${ApiEndpoints.employees}/verify/token',
      data: <String, dynamic>{'token': trimmed},
    );
    final map = ApiResponseParser.extractMap(response) ?? const <String, dynamic>{};
    final employeeId = (map['employee_id'] ?? map['id'] ?? '').toString();
    if (employeeId.isNotEmpty && (_shopIdGetter()?.trim().isNotEmpty ?? false)) {
      final fetched = await getEmployeeById(employeeId);
      if (fetched != null) {
        return fetched.copyWith(accepted: true);
      }
    }

    final now = DateTime.now();
    return EmployeeModel(
      id: employeeId,
      uiId: '',
      shopId: (map['shop_id'] ?? _shopIdGetter() ?? '').toString(),
      shopName: _shopName(),
      name: '',
      email: (map['email'] ?? '').toString(),
      mobileNumber: '',
      role: EmployeeRole.biller,
      joinedDate: now,
      accepted: true,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Queries `GET /employees/modules/allowed` for the signed-in user + active shop.
  Future<Set<AppModuleKey>> fetchAllowedModules({EmployeeRole? syncRole}) async {
    final response = await _apiClient.get(ApiEndpoints.allowedModules);
    final modules = EmployeeDtoMapper.parseAllowedModules(response);
    if (syncRole != null && modules.isNotEmpty) {
      _permissionMatrix = _permissionMatrix.withUpdatedRole(syncRole, modules);
    }
    return modules;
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
