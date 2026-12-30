import 'role_permission_model.dart';

/// Structured address nested inside `EmployeeRecord.datas.address`.
class EmployeeAddress {
  final String? fullAddress;
  final String? city;
  final String? zipCode;

  const EmployeeAddress({this.fullAddress, this.city, this.zipCode});

  bool get isEmpty =>
      (fullAddress == null || fullAddress!.trim().isEmpty) &&
      (city == null || city!.trim().isEmpty) &&
      (zipCode == null || zipCode!.trim().isEmpty);

  String get formatted {
    final addr = fullAddress?.trim() ?? '';
    final c = city?.trim() ?? '';
    final zip = zipCode?.trim() ?? '';
    final base = [addr, c].where((s) => s.isNotEmpty).join(', ');
    if (base.isNotEmpty && zip.isNotEmpty) return '$base - $zip';
    if (base.isNotEmpty) return base;
    if (zip.isNotEmpty) return 'PIN: $zip';
    return '—';
  }

  EmployeeAddress copyWith({
    String? fullAddress,
    String? city,
    String? zipCode,
  }) {
    return EmployeeAddress(
      fullAddress: fullAddress ?? this.fullAddress,
      city: city ?? this.city,
      zipCode: zipCode ?? this.zipCode,
    );
  }
}

/// Core employee model matching `EmployeeRecord` and `EmployeeFormData`.
class EmployeeModel {
  final String id;
  final String uiId;
  final String shopId;
  final String shopName;
  final String name;
  final String email;
  final String mobileNumber;
  final EmployeeRole role;
  final EmployeeDepartment? department;
  final DateTime joinedDate;
  final double? salaryRange;
  final EmployeeAddress address;
  final bool accepted;
  final bool isActive;
  final Set<AppModuleKey>? customAllowedModules;
  final DateTime? lastInviteSentAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const EmployeeModel({
    required this.id,
    required this.uiId,
    required this.shopId,
    required this.shopName,
    required this.name,
    required this.email,
    required this.mobileNumber,
    required this.role,
    this.department,
    required this.joinedDate,
    this.salaryRange,
    this.address = const EmployeeAddress(),
    this.accepted = false,
    this.isActive = true,
    this.customAllowedModules,
    this.lastInviteSentAt,
    required this.createdAt,
    required this.updatedAt,
  });

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'EM';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  bool get isOwnerOrSuperAdmin => role.isProtectedAdmin;

  Set<AppModuleKey> effectiveAllowedModules(RolePermissionMatrix matrix) {
    if (customAllowedModules != null) {
      return Set<AppModuleKey>.unmodifiable({
        ...customAllowedModules!,
        AppModuleKey.dashboard,
      });
    }
    return matrix.allowedModulesFor(role);
  }

  EmployeeModel copyWith({
    String? id,
    String? uiId,
    String? shopId,
    String? shopName,
    String? name,
    String? email,
    String? mobileNumber,
    EmployeeRole? role,
    EmployeeDepartment? department,
    bool clearDepartment = false,
    DateTime? joinedDate,
    double? salaryRange,
    bool clearSalary = false,
    EmployeeAddress? address,
    bool? accepted,
    bool? isActive,
    Set<AppModuleKey>? customAllowedModules,
    bool clearCustomModules = false,
    DateTime? lastInviteSentAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return EmployeeModel(
      id: id ?? this.id,
      uiId: uiId ?? this.uiId,
      shopId: shopId ?? this.shopId,
      shopName: shopName ?? this.shopName,
      name: name ?? this.name,
      email: email ?? this.email,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      role: role ?? this.role,
      department: clearDepartment ? null : (department ?? this.department),
      joinedDate: joinedDate ?? this.joinedDate,
      salaryRange: clearSalary ? null : (salaryRange ?? this.salaryRange),
      address: address ?? this.address,
      accepted: accepted ?? this.accepted,
      isActive: isActive ?? this.isActive,
      customAllowedModules: clearCustomModules
          ? null
          : (customAllowedModules ?? this.customAllowedModules),
      lastInviteSentAt: lastInviteSentAt ?? this.lastInviteSentAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Subscription seat quota matching `EmployeeForm.tsx` limit check (`max_users` / `status == 'expired'`).
class EmployeeSeatQuota {
  final int currentCount;
  final int maxUsers;
  final String planName;
  final bool isSubscriptionExpired;

  const EmployeeSeatQuota({
    required this.currentCount,
    required this.maxUsers,
    required this.planName,
    this.isSubscriptionExpired = false,
  });

  bool get isLimitReached => isSubscriptionExpired || currentCount >= maxUsers;
  int get remainingSeats =>
      (maxUsers - currentCount) < 0 ? 0 : (maxUsers - currentCount);
}

/// Directory summary metrics for KPI cards.
class EmployeeStats {
  final int totalCount;
  final int acceptedCount;
  final int pendingCount;

  const EmployeeStats({
    required this.totalCount,
    required this.acceptedCount,
    required this.pendingCount,
  });

  int get onboardingPercent =>
      totalCount == 0 ? 0 : ((acceptedCount / totalCount) * 100).round();
}

/// Filter criteria matching `Employee.tsx` search, role, status, and joining date filters.
class EmployeeFilterModel {
  final String searchQuery;
  final EmployeeRole? role;
  final bool? acceptedFilter;
  final bool activeOnly;
  final DateTime? fromDate;
  final DateTime? toDate;

  const EmployeeFilterModel({
    this.searchQuery = '',
    this.role,
    this.acceptedFilter,
    this.activeOnly = false,
    this.fromDate,
    this.toDate,
  });

  int get activeFilterCount {
    var count = 0;
    if (role != null) count++;
    if (acceptedFilter != null) count++;
    if (activeOnly) count++;
    if (fromDate != null || toDate != null) count++;
    return count;
  }

  EmployeeFilterModel copyWith({
    String? searchQuery,
    EmployeeRole? role,
    bool clearRole = false,
    bool? acceptedFilter,
    bool clearAccepted = false,
    bool? activeOnly,
    DateTime? fromDate,
    bool clearFromDate = false,
    DateTime? toDate,
    bool clearToDate = false,
  }) {
    return EmployeeFilterModel(
      searchQuery: searchQuery ?? this.searchQuery,
      role: clearRole ? null : (role ?? this.role),
      acceptedFilter: clearAccepted
          ? null
          : (acceptedFilter ?? this.acceptedFilter),
      activeOnly: activeOnly ?? this.activeOnly,
      fromDate: clearFromDate ? null : (fromDate ?? this.fromDate),
      toDate: clearToDate ? null : (toDate ?? this.toDate),
    );
  }
}
