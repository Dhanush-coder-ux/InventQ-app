import 'package:flutter/material.dart';
import '../../../../core/widgets/stat_card.dart';

class SalesKpiCarousel extends StatelessWidget {
  final Map<String, dynamic> kpis;
  final void Function(String? origin, bool returns) onFilter;
  final String? selectedOrigin;
  final bool returnsSelected;

  const SalesKpiCarousel({super.key, required this.kpis, required this.onFilter, this.selectedOrigin, this.returnsSelected = false});

  @override
  Widget build(BuildContext context) {
    final offline = (kpis['offline_orders'] as num?)?.toInt() ?? 0;
    final online = (kpis['online_orders'] as num?)?.toInt() ?? 0;
    final total = (kpis['total_orders'] as num?)?.toInt() ?? offline + online;
    final revenue = (kpis['total_revenue'] as num?) ?? 0;
    final returns = (kpis['order_returns'] as num?)?.toInt() ?? 0;
    final exchanges = (kpis['order_exchanges'] as num?)?.toInt() ?? 0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final (title, value, subtitle, icon, origin, isReturns) in [
            ('Total Orders', total, '₹${revenue.toStringAsFixed(0)} revenue', Icons.trending_up, null, false),
            ('Online Sales', online, 'Online channel orders', Icons.language, 'ONLINE', false),
            ('Offline Sales', offline, 'Walk-in / POS orders', Icons.storefront_outlined, 'OFFLINE', false),
            ('Returns & Exchanges', returns + exchanges, 'Returns: $returns · Exchanges: $exchanges', Icons.assignment_return_outlined, null, true),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: 170,
                child: StatCard(
                  title: title,
                  titleMaxLines: 2,
                  value: '$value',
                  subtitle: subtitle,
                  icon: icon,
                  isSelected: isReturns ? returnsSelected : !returnsSelected && origin == selectedOrigin,
                  onTap: () => onFilter(origin, isReturns),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
