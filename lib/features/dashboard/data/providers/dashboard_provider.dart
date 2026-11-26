import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../models/dashboard_models.dart';
import '../repositories/api_dashboard_repository.dart';
import '../repositories/dashboard_repository.dart';
import '../repositories/mock_dashboard_repository.dart';

final mockDashboardRepositoryProvider = Provider<MockDashboardRepository>((ref) {
  return MockDashboardRepository();
});

final dashboardRepositoryProvider = Provider<IDashboardRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockDashboardRepositoryProvider);
  }
  return ApiDashboardRepository(
    apiClient: ref.watch(apiClientProvider),
    userIdGetter: () =>
        ref.read(authControllerProvider.select((s) => s.user?.id)),
  );
});

final dashboardPeriodProvider = StateProvider<DashboardPeriod>((ref) {
  return DashboardPeriod.today;
});

class DashboardController extends StateNotifier<AsyncValue<DashboardData>> {
  final IDashboardRepository _repository;
  final Ref _ref;

  DashboardController(this._repository, this._ref) : super(const AsyncValue.loading()) {
    loadData();
  }

  Future<void> loadData({bool isRefresh = false}) async {
    if (!isRefresh && state.hasValue) {
      // Keep previous data while reloading smoothly
    } else {
      state = const AsyncValue.loading();
    }

    try {
      final period = _ref.read(dashboardPeriodProvider);
      final shop = _ref.read(authControllerProvider).currentShop;
      final shopId = shop?.id ?? 'shop_demo_001';

      final data = await _repository.getDashboardData(
        shopId: shopId,
        period: period,
      );

      if (mounted) {
        state = AsyncValue.data(data);
      }
    } catch (e, st) {
      if (mounted) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  void setPeriod(DashboardPeriod period) {
    _ref.read(dashboardPeriodProvider.notifier).state = period;
    loadData();
  }

  Future<void> refresh() async {
    await loadData(isRefresh: true);
  }

  Future<void> sync() async {
    final shop = _ref.read(authControllerProvider).currentShop;
    final shopId = shop?.id ?? 'shop_demo_001';
    await _repository.syncDashboard(shopId: shopId);
    await refresh();
  }
}

final dashboardControllerProvider =
    StateNotifierProvider<DashboardController, AsyncValue<DashboardData>>((ref) {
  final repository = ref.watch(dashboardRepositoryProvider);
  ref.watch(activeShopIdProvider);
  return DashboardController(repository, ref);
});
