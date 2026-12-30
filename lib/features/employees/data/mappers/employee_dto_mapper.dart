import '../../../../core/network/api_response_parser.dart';
import '../models/employee_model.dart';
import '../models/role_permission_model.dart';
import '../repositories/employee_repository.dart';

/// Translates between `Hyperlocal-ShopEmp-Service` employee/subscription/RBAC
/// JSON payloads and Flutter [EmployeeModel] / [EmployeeSeatQuota] models.
class EmployeeDtoMapper {
  EmployeeDtoMapper._();

  static DateTime _parseDateTime(dynamic raw, {DateTime? fallback}) {
    if (raw is DateTime) return raw;
    if (raw is String && raw.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(raw.trim());
      if (parsed != null) return parsed;
    }
    return fallback ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static String formatYmd(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static Map<String, dynamic> _asStringMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const <String, dynamic>{};
  }

  static EmployeeModel fromApi(
    Map<String, dynamic> json, {
    String fallbackShopId = '',
    String fallbackShopName = '',
  }) {
    final datas = _asStringMap(
      json['datas'] ?? json['additional_infos'] ?? json['additionalInfos'],
    );
    final rawAddress = _asStringMap(json['address'] ?? datas['address']);

    final fullAddress =
        (rawAddress['full_address'] ??
                rawAddress['fullAddress'] ??
                rawAddress['street'] ??
                json['address'])
            ?.toString()
            .trim();
    final city = (json['city'] ?? rawAddress['city'] ?? datas['city'])
        ?.toString()
        .trim();
    final zipCode =
        (rawAddress['zip_code'] ??
                rawAddress['zipCode'] ??
                rawAddress['pincode'] ??
                json['zip_code'])
            ?.toString()
            .trim();

    final createdAt = _parseDateTime(
      json['created_at'] ?? json['createdAt'],
      fallback: DateTime.now(),
    );
    final updatedAt = _parseDateTime(
      json['updated_at'] ?? json['updatedAt'],
      fallback: createdAt,
    );
    final joinedDate = _parseDateTime(
      json['joined_date'] ?? json['joinedDate'],
      fallback: createdAt,
    );

    final rawCustomModules =
        datas['allowed_modules'] ?? json['allowed_modules'];
    final Set<AppModuleKey>? customModules = rawCustomModules is List
        ? parseAllowedModules(rawCustomModules)
        : null;

    return EmployeeModel(
      id: (json['id'] ?? json['employee_id'] ?? '').toString(),
      uiId: (json['ui_id'] ?? json['uiId'] ?? '').toString(),
      shopId: (json['shop_id'] ?? json['shopId'] ?? fallbackShopId).toString(),
      shopName: (json['shop_name'] ?? json['shopName'] ?? fallbackShopName)
          .toString(),
      name: (json['full_name'] ?? json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      mobileNumber:
          (json['phone'] ?? json['mobile_number'] ?? json['mobileNumber'] ?? '')
              .toString(),
      role: EmployeeRole.fromApiValue(json['role']?.toString()),
      department: EmployeeDepartment.fromApiValue(
        json['department']?.toString(),
      ),
      joinedDate: joinedDate,
      salaryRange: _toDouble(
        json['salary'] ?? datas['salary_range'] ?? json['salary_range'],
      ),
      address: EmployeeAddress(
        fullAddress: (fullAddress != null && fullAddress.isNotEmpty)
            ? fullAddress
            : null,
        city: (city != null && city.isNotEmpty) ? city : null,
        zipCode: (zipCode != null && zipCode.isNotEmpty) ? zipCode : null,
      ),
      // The backend has no invitation/acceptance state.
      accepted: true,
      isActive: json['is_active'] != false,
      customAllowedModules: (customModules != null && customModules.isNotEmpty)
          ? customModules
          : null,
      lastInviteSentAt: null,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  static String _backendRole(EmployeeRole role) =>
      role == EmployeeRole.owner ? 'SUPER_ADMIN' : role.apiValue;

  static String _departmentApi(EmployeeDepartment? department) =>
      department == null ? 'operations' : department.apiValue.toLowerCase();

  /// Payload matching `EmployeeCreateRequest` in `inventq-employee-service`.
  static Map<String, dynamic> toCreatePayload(
    EmployeeModel employee, {
    required String shopId,
    String? shopCity,
  }) {
    final city = (shopCity ?? '').trim();
    if (city.isEmpty) {
      throw ArgumentError('Shop city is required to add employees.');
    }
    final address = employee.address.fullAddress?.trim();
    return <String, dynamic>{
      'shop_id': shopId,
      'full_name': employee.name.trim(),
      'email': employee.email.trim(),
      'phone': employee.mobileNumber.trim(),
      if (employee.salaryRange != null) 'salary': employee.salaryRange,
      'joined_date': formatYmd(employee.joinedDate),
      if (address != null && address.isNotEmpty) 'address': address,
      'department': _departmentApi(employee.department),
      'role': _backendRole(employee.role),
      'city': city,
      'is_active': true,
    };
  }

  /// Payload matching `EmployeeUpdateRequest` in `inventq-employee-service`.
  static Map<String, dynamic> toUpdatePayload(
    EmployeeModel employee, {
    required String shopId,
    EmployeeRole? existingRole,
    String? shopCity,
  }) {
    final effectiveRole = existingRole == EmployeeRole.owner
        ? EmployeeRole.owner
        : employee.role;
    final city = (shopCity ?? '').trim();

    return <String, dynamic>{
      'full_name': employee.name.trim(),
      'email': employee.email.trim(),
      'phone': employee.mobileNumber.trim(),
      if (employee.department != null)
        'department': _departmentApi(employee.department),
      'role': _backendRole(effectiveRole),
      if (city.isNotEmpty) 'city': city,
    };
  }

  static EmployeeSeatQuota seatQuotaFromSubscription(
    Map<String, dynamic> json, {
    required int currentEmployeeCount,
  }) {
    final limits = _asStringMap(json['limits']);
    final usage = _asStringMap(json['usage']);
    final status = (json['status'] ?? '').toString().trim().toLowerCase();
    final hasSub = json['has_subscription'] == true;

    final maxUsers =
        _toInt(limits['max_users'] ?? json['max_users']) ?? (hasSub ? 5 : 50);
    final currentUsers = _toInt(usage['current_users']) ?? currentEmployeeCount;
    final effectiveCount = currentUsers > currentEmployeeCount
        ? currentUsers
        : currentEmployeeCount;

    final rawPlan = (json['plan_name'] ?? '').toString().trim();
    return EmployeeSeatQuota(
      currentCount: effectiveCount,
      maxUsers: maxUsers > 0 ? maxUsers : 1,
      planName: rawPlan.isNotEmpty ? rawPlan : 'Standard Plan',
      isSubscriptionExpired: status == 'expired',
    );
  }

  static BulkDeleteResult bulkDeleteResultFromApi(
    dynamic raw, {
    int requestedCount = 0,
  }) {
    final map = ApiResponseParser.extractMap(raw) ?? const <String, dynamic>{};
    final deletedCount = _toInt(map['deleted_count']) ?? requestedCount;
    final failedCount = _toInt(map['failed_count']) ?? 0;
    final rawErrors = map['errors'];
    final errors = rawErrors is List
        ? rawErrors.map((e) => e.toString()).toList()
        : const <String>[];

    return (
      deletedCount: deletedCount,
      failedCount: failedCount,
      errors: errors,
    );
  }

  static Set<AppModuleKey> parseAllowedModules(dynamic raw) {
    dynamic candidate = raw;
    if (candidate is Map) {
      candidate =
          candidate['data'] ??
          candidate['datas'] ??
          candidate['modules'] ??
          candidate['allowed_modules'];
    }
    if (candidate is! List) return const <AppModuleKey>{};

    final resolved = <AppModuleKey>{};
    for (final entry in candidate) {
      final key = entry
          .toString()
          .trim()
          .toUpperCase()
          .replaceAll('-', '_')
          .replaceAll(' ', '_');
      for (final mod in AppModuleKey.values) {
        if (mod.apiKey == key) {
          resolved.add(mod);
          break;
        }
      }
      if (key == 'ORDERS') resolved.add(AppModuleKey.onlineOrders);
      if (key == 'LIVE_STOCK') resolved.add(AppModuleKey.inventory);
    }

    if (resolved.isNotEmpty) {
      resolved.add(AppModuleKey.dashboard);
    }
    return Set<AppModuleKey>.unmodifiable(resolved);
  }
}
