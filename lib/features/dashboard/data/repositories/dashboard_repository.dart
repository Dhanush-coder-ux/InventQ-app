import '../models/dashboard_models.dart';

abstract class IDashboardRepository {
  Future<DashboardData> getDashboardData({
    required String shopId,
    required DashboardPeriod period,
    DateTime? customStart,
    DateTime? customEnd,
    String? supplierId,
    bool isGstRegistered = true,
  });

  Future<void> syncDashboard({
    required String shopId,
  });
}
