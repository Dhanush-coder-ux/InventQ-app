import '../models/employee_model.dart';
import '../models/role_permission_model.dart';

typedef BulkDeleteResult = ({
  int deletedCount,
  int failedCount,
  List<String> errors,
});

abstract class IEmployeeRepository {
  Future<List<EmployeeModel>> getEmployees({EmployeeFilterModel? filter});
  Future<EmployeeModel?> getEmployeeById(String id);
  Future<EmployeeSeatQuota> getSeatQuota();
  Future<EmployeeSeatQuota> updateSeatQuotaForTest({int? maxUsers, bool? isExpired});
  Future<EmployeeModel> createEmployee(EmployeeModel employee);
  Future<EmployeeModel> updateEmployee(EmployeeModel employee);
  Future<EmployeeModel> setEmployeeActive(String employeeId, bool isActive);
  Future<void> deleteEmployee(String id);
  Future<BulkDeleteResult> bulkDeleteEmployees(List<String> ids);
  Future<EmployeeModel> resendVerificationInvite(String id);
  Future<EmployeeModel> verifyEmployeeInvite(String id);
  RolePermissionMatrix getPermissionMatrix();
  Set<AppModuleKey> getAllowedModulesForRole(EmployeeRole role);
  RolePermissionMatrix updateRolePermissions(EmployeeRole role, Set<AppModuleKey> modules);
  RolePermissionMatrix resetRolePermissions(EmployeeRole role);
}

class MockEmployeeRepository implements IEmployeeRepository {
  final List<EmployeeModel> _employees = [];
  RolePermissionMatrix _permissionMatrix = RolePermissionMatrix.defaults();
  int _maxUsers = 5;
  bool _isSubscriptionExpired = false;
  final String _planName = 'Pro Retail Plan';
  int _nextUiSeq = 5;

  MockEmployeeRepository() {
    _seedInitialEmployees();
  }

  void _seedInitialEmployees() {
    final now = DateTime.now();
    _employees.addAll([
      EmployeeModel(
        id: 'emp_1',
        uiId: 'EMP-001',
        shopId: 'shop_1',
        shopName: 'Sharma Retail & Mart',
        name: 'Rajesh Sharma',
        email: 'admin@inventq.io',
        mobileNumber: '+91 98450 11220',
        role: EmployeeRole.owner,
        department: EmployeeDepartment.manager,
        joinedDate: now.subtract(const Duration(days: 365)),
        salaryRange: 85000,
        address: const EmployeeAddress(
          fullAddress: '42 MG Road, Indiranagar, Bengaluru',
          zipCode: '560038',
        ),
        accepted: true,
        lastInviteSentAt: now.subtract(const Duration(days: 365)),
        createdAt: now.subtract(const Duration(days: 365)),
        updatedAt: now.subtract(const Duration(days: 10)),
      ),
      EmployeeModel(
        id: 'emp_2',
        uiId: 'EMP-002',
        shopId: 'shop_1',
        shopName: 'Sharma Retail & Mart',
        name: 'Karthik N',
        email: 'karthik@sharmamart.com',
        mobileNumber: '+91 98801 44556',
        role: EmployeeRole.admin,
        department: EmployeeDepartment.manager,
        joinedDate: now.subtract(const Duration(days: 180)),
        salaryRange: 38000,
        address: const EmployeeAddress(
          fullAddress: '18 12th Main, Jayanagar 4th Block, Bengaluru',
          zipCode: '560011',
        ),
        accepted: true,
        lastInviteSentAt: now.subtract(const Duration(days: 180)),
        createdAt: now.subtract(const Duration(days: 180)),
        updatedAt: now.subtract(const Duration(days: 4)),
      ),
      EmployeeModel(
        id: 'emp_3',
        uiId: 'EMP-003',
        shopId: 'shop_1',
        shopName: 'Sharma Retail & Mart',
        name: 'Manjunath R',
        email: 'manju@sharmamart.com',
        mobileNumber: '+91 99162 77889',
        role: EmployeeRole.biller,
        department: EmployeeDepartment.biller,
        joinedDate: now.subtract(const Duration(days: 90)),
        salaryRange: 22000,
        address: const EmployeeAddress(
          fullAddress: '7th Cross, Malleswaram, Bengaluru',
          zipCode: '560003',
        ),
        accepted: true,
        lastInviteSentAt: now.subtract(const Duration(days: 90)),
        createdAt: now.subtract(const Duration(days: 90)),
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      EmployeeModel(
        id: 'emp_4',
        uiId: 'EMP-004',
        shopId: 'shop_1',
        shopName: 'Sharma Retail & Mart',
        name: 'Sneha Kulkarni',
        email: 'sneha.k@sharmamart.com',
        mobileNumber: '+91 97400 33221',
        role: EmployeeRole.biller,
        department: EmployeeDepartment.sales,
        joinedDate: now.subtract(const Duration(days: 1)),
        salaryRange: 20000,
        address: const EmployeeAddress(
          fullAddress: '24 2nd Stage, BTM Layout, Bengaluru',
          zipCode: '560076',
        ),
        accepted: false,
        lastInviteSentAt: now.subtract(const Duration(days: 1)),
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
    ]);
  }

  @override
  Future<List<EmployeeModel>> getEmployees({EmployeeFilterModel? filter}) async {
    final query = (filter?.searchQuery ?? '').trim().toLowerCase();
    final filtered = _employees.where((emp) {
      if (filter?.role != null && emp.role != filter!.role) {
        return false;
      }
      if (filter?.acceptedFilter != null && emp.accepted != filter!.acceptedFilter) {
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
  Future<EmployeeModel?> getEmployeeById(String id) async {
    for (final emp in _employees) {
      if (emp.id == id) return emp;
    }
    return null;
  }

  @override
  Future<EmployeeSeatQuota> getSeatQuota() async {
    return EmployeeSeatQuota(
      currentCount: _employees.length,
      maxUsers: _maxUsers,
      planName: _planName,
      isSubscriptionExpired: _isSubscriptionExpired,
    );
  }

  @override
  Future<EmployeeSeatQuota> updateSeatQuotaForTest({int? maxUsers, bool? isExpired}) async {
    if (maxUsers != null && maxUsers > 0) {
      _maxUsers = maxUsers;
    }
    if (isExpired != null) {
      _isSubscriptionExpired = isExpired;
    }
    return getSeatQuota();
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

  @override
  Future<EmployeeModel> createEmployee(EmployeeModel employee) async {
    final quota = await getSeatQuota();
    if (quota.isSubscriptionExpired) {
      throw StateError('Subscription expired. Renew your plan to add new team members.');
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

    final normalizedEmail = employee.email.trim().toLowerCase();
    final duplicate = _employees.any((e) => e.email.trim().toLowerCase() == normalizedEmail);
    if (duplicate) {
      throw StateError('A staff member with email $normalizedEmail already exists.');
    }

    final now = DateTime.now();
    final uiId = 'EMP-${_nextUiSeq.toString().padLeft(3, '0')}';
    final id = 'emp_${now.microsecondsSinceEpoch}_$_nextUiSeq';
    _nextUiSeq++;

    final created = employee.copyWith(
      id: id,
      uiId: uiId,
      name: employee.name.trim(),
      email: normalizedEmail,
      mobileNumber: employee.mobileNumber.trim(),
      address: EmployeeAddress(
        fullAddress: employee.address.fullAddress?.trim(),
        zipCode: employee.address.zipCode?.trim(),
      ),
      accepted: false,
      lastInviteSentAt: now,
      createdAt: now,
      updatedAt: now,
    );

    _employees.insert(0, created);
    return created;
  }

  @override
  Future<EmployeeModel> updateEmployee(EmployeeModel employee) async {
    final index = _employees.indexWhere((e) => e.id == employee.id);
    if (index == -1) {
      throw StateError('Employee record not found.');
    }

    final existing = _employees[index];
    _validateCommonFields(
      name: employee.name,
      email: existing.email, // Email stays locked on edit per EmployeeForm.tsx.
      mobileNumber: employee.mobileNumber,
      salaryRange: employee.salaryRange,
    );

    final updated = existing.copyWith(
      name: employee.name.trim(),
      mobileNumber: employee.mobileNumber.trim(),
      role: existing.role == EmployeeRole.owner ? EmployeeRole.owner : employee.role,
      department: employee.department,
      clearDepartment: employee.department == null,
      joinedDate: employee.joinedDate,
      salaryRange: employee.salaryRange,
      clearSalary: employee.salaryRange == null,
      address: EmployeeAddress(
        fullAddress: employee.address.fullAddress?.trim(),
        zipCode: employee.address.zipCode?.trim(),
      ),
      customAllowedModules: employee.customAllowedModules,
      clearCustomModules: employee.customAllowedModules == null,
      updatedAt: DateTime.now(),
    );

    _employees[index] = updated;
    return updated;
  }

  @override
  Future<EmployeeModel> setEmployeeActive(String employeeId, bool isActive) async {
    final index = _employees.indexWhere((e) => e.id == employeeId);
    if (index == -1) {
      throw StateError('Employee record not found.');
    }
    final existing = _employees[index];
    if (!isActive && existing.role == EmployeeRole.owner) {
      throw StateError('The shop owner account cannot be deactivated.');
    }
    final updated = existing.copyWith(
      isActive: isActive,
      updatedAt: DateTime.now(),
    );
    _employees[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteEmployee(String id) async {
    final index = _employees.indexWhere((e) => e.id == id);
    if (index == -1) {
      throw StateError('Employee not found.');
    }

    final target = _employees[index];
    if (target.role == EmployeeRole.owner) {
      throw StateError('Shop Owner account (${target.name}) cannot be removed.');
    }
    if (target.role == EmployeeRole.superAdmin) {
      final adminCount = _employees.where((e) => e.isOwnerOrSuperAdmin).length;
      if (adminCount <= 1) {
        throw StateError('At least one Owner or Super Admin must remain active.');
      }
    }

    _employees.removeAt(index);
  }

  @override
  Future<BulkDeleteResult> bulkDeleteEmployees(List<String> ids) async {
    var deletedCount = 0;
    var failedCount = 0;
    final errors = <String>[];

    for (final id in ids) {
      try {
        await deleteEmployee(id);
        deletedCount++;
      } catch (e) {
        failedCount++;
        errors.add(e.toString().replaceFirst('Bad state: ', ''));
      }
    }

    return (deletedCount: deletedCount, failedCount: failedCount, errors: errors);
  }

  @override
  Future<EmployeeModel> resendVerificationInvite(String id) async {
    final index = _employees.indexWhere((e) => e.id == id);
    if (index == -1) {
      throw StateError('Employee not found.');
    }
    final existing = _employees[index];
    if (existing.accepted) {
      throw StateError('Employee has already accepted the invitation.');
    }
    final now = DateTime.now();
    final updated = existing.copyWith(
      lastInviteSentAt: now,
      updatedAt: now,
    );
    _employees[index] = updated;
    return updated;
  }

  @override
  Future<EmployeeModel> verifyEmployeeInvite(String id) async {
    final index = _employees.indexWhere((e) => e.id == id);
    if (index == -1) {
      throw StateError('Employee not found.');
    }
    final existing = _employees[index];
    final updated = existing.copyWith(
      accepted: true,
      updatedAt: DateTime.now(),
    );
    _employees[index] = updated;
    return updated;
  }

  @override
  RolePermissionMatrix getPermissionMatrix() => _permissionMatrix;

  @override
  Set<AppModuleKey> getAllowedModulesForRole(EmployeeRole role) {
    return _permissionMatrix.allowedModulesFor(role);
  }

  @override
  RolePermissionMatrix updateRolePermissions(EmployeeRole role, Set<AppModuleKey> modules) {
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
