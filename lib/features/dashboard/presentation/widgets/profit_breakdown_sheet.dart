import 'package:flutter/material.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../data/models/dashboard_models.dart';
import 'kpi_breakdown_sheet.dart';

/// Matches React `AnalyticDashboard.tsx` Profit Calculation Breakdown /
/// Net Profit Breakdown popover verbatim.
class ProfitBreakdownSheet extends StatelessWidget {
  final DashboardKpis kpis;

  const ProfitBreakdownSheet({super.key, required this.kpis});

  static Future<void> show(BuildContext context, DashboardKpis kpis) {
    return AppBottomSheet.show(
      context: context,
      title: kpis.isGstRegistered
          ? 'Profit Calculation Breakdown'
          : 'Net Profit Breakdown',
      child: ProfitBreakdownSheet(kpis: kpis),
    );
  }

  @override
  Widget build(BuildContext context) {
    return KpiBreakdownSheet(
      badgeText: kpis.isGstRegistered ? 'GST Registered' : 'Non-GST Shop',
      badgeBg: kpis.isGstRegistered
          ? const Color(0xFFECFDF5)
          : const Color(0xFFFFFBEB),
      badgeBorder: kpis.isGstRegistered
          ? const Color(0xFFA7F3D0)
          : const Color(0xFFFDE68A),
      badgeColor: kpis.isGstRegistered
          ? const Color(0xFF047857)
          : const Color(0xFFB45309),
      body: [KpiBreakdownSheet.buildProfitBody(kpis)],
    );
  }
}
