import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../models/dashboard_models.dart';
import '../repositories/api_dashboard_repository.dart';
import '../repositories/dashboard_repository.dart';
import '../repositories/mock_dashboard_repository.dart';

final mockDashboardRepositoryProvider = Provider<MockDashboardRepository>((
  ref,
) {
  return MockDashboardRepository();
});

final dashboardRepositoryProvider = Provider<IDashboardRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockDashboardRepositoryProvider);
  }
  return ApiDashboardRepository(
    apiClient: ref.watch(apiClientProvider),
    gstRegisteredGetter: () {
      final cfg = ref.read(gstConfigProvider).valueOrNull;
      if (cfg != null) return cfg.isGstRegistered;
      final gstin = ref.read(
        authControllerProvider.select((s) => s.currentShop?.gstin),
      );
      return (gstin ?? '').trim().isNotEmpty;
    },
  );
});

final dashboardPeriodProvider = StateProvider<DashboardPeriod>((ref) {
  return DashboardPeriod.month;
});

final dashboardCustomRangeProvider = StateProvider<DateTimeRange?>(
  (ref) => null,
);
final dashboardSupplierIdProvider = StateProvider<String?>((ref) {
  ref.watch(activeShopIdProvider);
  return null;
});

class DashboardController extends StateNotifier<AsyncValue<DashboardData>> {
  final IDashboardRepository _repository;
  final Ref _ref;
  int _loadId = 0;

  DashboardController(this._repository, this._ref)
    : super(const AsyncValue.loading()) {
    loadData();
  }

  bool _resolveGstRegistered() {
    final cfg = _ref.read(gstConfigProvider).valueOrNull;
    if (cfg != null) return cfg.isGstRegistered;
    final gstin = _ref.read(
      authControllerProvider.select((s) => s.currentShop?.gstin),
    );
    if (gstin != null && gstin.trim().isNotEmpty) return true;
    return false;
  }

  Future<void> loadData({bool isRefresh = false}) async {
    final shopId = _dashboardShopId;
    if (shopId == null) return;
    final loadId = ++_loadId;

    if (!isRefresh && state.hasValue) {
      // Keep previous data while reloading smoothly
    } else {
      state = const AsyncValue.loading();
    }

    try {
      final period = _ref.read(dashboardPeriodProvider);
      final customRange = _ref.read(dashboardCustomRangeProvider);
      final supplierId = _ref.read(dashboardSupplierIdProvider);
      final data = await _repository.getDashboardData(
        shopId: shopId,
        period: period,
        customStart: customRange?.start,
        customEnd: customRange?.end,
        supplierId: supplierId,
        isGstRegistered: _resolveGstRegistered(),
      );

      if (mounted && loadId == _loadId) {
        state = AsyncValue.data(data);
      }
    } catch (e, st) {
      if (mounted && loadId == _loadId) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  void setPeriod(DashboardPeriod period) {
    _ref.read(dashboardPeriodProvider.notifier).state = period;
    loadData();
  }

  void setCustomRange(DateTimeRange range) {
    _ref.read(dashboardCustomRangeProvider.notifier).state = range;
    _ref.read(dashboardPeriodProvider.notifier).state = DashboardPeriod.custom;
    loadData();
  }

  void setSupplierId(String? supplierId) {
    final clean = (supplierId ?? '').trim();
    _ref.read(dashboardSupplierIdProvider.notifier).state = clean.isEmpty
        ? null
        : clean;
    loadData();
  }

  Future<void> refresh() async {
    await loadData(isRefresh: true);
  }

  Future<void> sync() async {
    final shopId = _dashboardShopId;
    if (shopId == null) return;
    await _repository.syncDashboard(shopId: shopId);
    await refresh();
  }

  String? get _dashboardShopId {
    final shopId = _ref.read(activeShopIdProvider);
    if (shopId != null) return shopId;
    return _ref.read(appDataModeProvider) == DataSourceMode.mock
        ? AppConstants.defaultShopId
        : null;
  }
}

final dashboardControllerProvider =
    StateNotifierProvider<DashboardController, AsyncValue<DashboardData>>((
      ref,
    ) {
      final repository = ref.watch(dashboardRepositoryProvider);
      ref.watch(activeShopIdProvider);
      if (ref.watch(appDataModeProvider) == DataSourceMode.live) {
        ref.watch(
          gstConfigProvider.select(
            (config) => config.valueOrNull?.isGstRegistered,
          ),
        );
      }
      return DashboardController(repository, ref);
    });
