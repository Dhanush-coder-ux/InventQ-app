import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../employees/data/providers/employee_providers.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../models/settings_model.dart';
import '../repositories/api_settings_repository.dart';
import '../repositories/settings_repository.dart';

final mockSettingsRepositoryProvider = Provider<MockSettingsRepository>((ref) {
  final employeeRepo = ref.watch(employeeRepositoryProvider);
  final productRepo = ref.watch(productRepositoryProvider);
  return MockSettingsRepository(employeeRepo, productRepo);
});

final settingsRepositoryProvider = Provider<ISettingsRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockSettingsRepositoryProvider);
  }
  return ApiSettingsRepository(
    apiClient: ref.watch(apiClientProvider),
    employeeRepository: ref.watch(employeeRepositoryProvider),
    productRepository: ref.watch(productRepositoryProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
    userIdGetter: () =>
        ref.read(authControllerProvider.select((s) => s.user?.id)),
  );
});

final settingsDataVersionProvider = StateProvider<int>((ref) => 0);

final gstConfigProvider = FutureProvider<GstConfigSettings>((ref) async {
  ref.watch(settingsDataVersionProvider);
  ref.watch(activeShopIdProvider);
  return ref.watch(settingsRepositoryProvider).getGstConfig();
});

final receiptTemplateProvider = FutureProvider<ReceiptTemplateConfig>((ref) async {
  ref.watch(settingsDataVersionProvider);
  ref.watch(activeShopIdProvider);
  return ref.watch(settingsRepositoryProvider).getReceiptTemplate();
});

final printersListProvider = FutureProvider<List<PrinterDeviceConfig>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  ref.watch(activeShopIdProvider);
  return ref.watch(settingsRepositoryProvider).getPrinters();
});

final idPrefixesProvider = FutureProvider<List<IdPrefixConfig>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  ref.watch(activeShopIdProvider);
  return ref.watch(settingsRepositoryProvider).getIdPrefixes();
});

final customCategoriesProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  ref.watch(activeShopIdProvider);
  return ref.watch(settingsRepositoryProvider).getCustomCategories();
});

final customUnitsProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  ref.watch(activeShopIdProvider);
  return ref.watch(settingsRepositoryProvider).getCustomUnits();
});

final subscriptionStateProvider = FutureProvider<SubscriptionState>((ref) async {
  ref.watch(settingsDataVersionProvider);
  ref.watch(activeShopIdProvider);
  return ref.watch(settingsRepositoryProvider).getSubscriptionState();
});

final auditModuleFilterProvider = StateProvider<AuditModule?>((ref) => null);
final auditSearchQueryProvider = StateProvider<String>((ref) => '');

final auditLogsProvider = FutureProvider<List<AuditLogEntry>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(settingsRepositoryProvider);
  final module = ref.watch(auditModuleFilterProvider);
  final query = ref.watch(auditSearchQueryProvider);
  return repo.getAuditLogs(module: module, query: query);
});
