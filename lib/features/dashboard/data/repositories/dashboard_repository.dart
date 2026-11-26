import '../models/dashboard_models.dart';

abstract class IDashboardRepository {
  Future<DashboardData> getDashboardData({
    required String shopId,
    required DashboardPeriod period,
  });

  Future<void> syncDashboard({
    required String shopId,
  });
}
