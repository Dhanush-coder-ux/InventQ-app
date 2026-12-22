import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../dashboard/data/providers/list_analytics.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../models/employee_model.dart';
import '../models/role_permission_model.dart';
import '../repositories/api_employee_repository.dart';
import '../repositories/employee_repository.dart';

final mockEmployeeRepositoryProvider = Provider<MockEmployeeRepository>((ref) {
  return MockEmployeeRepository();
});

final employeeRepositoryProvider = Provider<IEmployeeRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockEmployeeRepositoryProvider);
  }
  return ApiEmployeeRepository(
    apiClient: ref.watch(apiClientProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
    shopNameGetter: () =>
        ref.read(authControllerProvider.select((s) => s.currentShop?.name)),
    shopCityGetter: () =>
        ref.read(authControllerProvider.select((s) => s.currentShop?.city)),
  );
});

/// Incremented whenever employee records or role permissions mutate.
final employeeDataVersionProvider = StateProvider<int>((ref) => 0);

final employeeFilterProvider = StateProvider<EmployeeFilterModel>((ref) {
  return const EmployeeFilterModel();
});

final employeesListProvider = FutureProvider<List<EmployeeModel>>((ref) async {
  ref.watch(employeeDataVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(employeeRepositoryProvider);
  final filter = ref.watch(employeeFilterProvider);
  return repo.getEmployees(filter: filter);
});

final employeeStatsProvider = FutureProvider<EmployeeStats>((ref) async {
  ref.watch(employeeDataVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(employeeRepositoryProvider);
  final analytics = await loadListAnalytics(ref, 'employee');
  if (analytics != null) {
    final total = analyticsMetric(analytics, 'total_employees').toInt();
    final active = analyticsMetric(analytics, 'active_employees').toInt();
    return EmployeeStats(totalCount: total, acceptedCount: active, pendingCount: 0);
  }
  final all = await repo.getEmployees();
  final accepted = all.where((e) => e.accepted).length;
  return EmployeeStats(
    totalCount: all.length,
    acceptedCount: accepted,
    pendingCount: all.length - accepted,
  );
});

final employeeSeatQuotaProvider = FutureProvider<EmployeeSeatQuota>((ref) async {
  ref.watch(employeeDataVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(employeeRepositoryProvider);
  return repo.getSeatQuota();
});

final employeeDetailProvider = FutureProvider.family<EmployeeModel?, String>((ref, id) async {
  ref.watch(employeeDataVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(employeeRepositoryProvider);
  return repo.getEmployeeById(id);
});

/// Optional role preview toggle so owners/managers can test role-gated UI on device.
final activePreviewRoleProvider = StateProvider<EmployeeRole?>((ref) => null);

/// Effective active role (preview role if active, otherwise authenticated user role).
final effectiveCurrentRoleProvider = Provider<EmployeeRole>((ref) {
  final preview = ref.watch(activePreviewRoleProvider);
  if (preview != null) return preview;
  final authUserRole = ref.watch(authControllerProvider.select((s) => s.user?.role));
  return EmployeeRole.fromApiValue(authUserRole ?? 'OWNER');
});

/// Live permission matrix state.
final rolePermissionMatrixProvider = Provider<RolePermissionMatrix>((ref) {
  ref.watch(employeeDataVersionProvider);
  final repo = ref.watch(employeeRepositoryProvider);
  return repo.getPermissionMatrix();
});

/// Fetches live `GET /employees/modules/allowed` when running in [DataSourceMode.live].
final liveAllowedModulesProvider = FutureProvider<Set<AppModuleKey>?>((ref) async {
  final mode = ref.watch(appDataModeProvider);
  final shopId = ref.watch(activeShopIdProvider);
  ref.watch(employeeDataVersionProvider);
  if (mode == DataSourceMode.mock || shopId == null || shopId.trim().isEmpty) {
    return null;
  }

  final repo = ref.watch(employeeRepositoryProvider);
  if (repo is! ApiEmployeeRepository) return null;
  try {
    final role = ref.watch(effectiveCurrentRoleProvider);
    final modules = await repo.fetchAllowedModules(syncRole: role);
    return modules.isEmpty ? null : modules;
  } catch (_) {
    return null;
  }
});

/// Effective set of modules allowed for the active/previewed role.
final allowedModulesProvider = Provider<Set<AppModuleKey>>((ref) {
  final preview = ref.watch(activePreviewRoleProvider);
  final matrix = ref.watch(rolePermissionMatrixProvider);
  if (preview != null) {
    return matrix.allowedModulesFor(preview);
  }

  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.live) {
    final liveModules = ref.watch(liveAllowedModulesProvider).valueOrNull;
    if (liveModules != null && liveModules.isNotEmpty) {
      return liveModules;
    }
  }

  final role = ref.watch(effectiveCurrentRoleProvider);
  return matrix.allowedModulesFor(role);
});

/// Whether the active/previewed role can perform write operations in [module].
final canWriteModuleProvider =
    Provider.family<bool, AppModuleKey>((ref, module) {
  final allowed = ref.watch(allowedModulesProvider);
  if (!allowed.contains(module)) return false;
  final role = ref.watch(effectiveCurrentRoleProvider);
  final matrix = ref.watch(rolePermissionMatrixProvider);
  return matrix.canWriteModule(role, module);
});

/// True when [emp] is a protected account (OWNER or last remaining SUPER_ADMIN).
bool isProtectedAdminAccount(
  EmployeeModel emp,
  List<EmployeeModel> allEmployees,
) {
  if (emp.role == EmployeeRole.owner) return true;
  if (emp.role == EmployeeRole.superAdmin) {
    final adminCount = allEmployees.where((e) => e.isOwnerOrSuperAdmin).length;
    return adminCount <= 1;
  }
  return false;
}
