import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../data/models/dashboard_models.dart';

enum BiTab {
  topProducts('Top Products'),
  lowStock('Low Stock'),
  recentSales('Recent Sales'),
  topCustomers('Customers'),
  recentPurchases('Purchases'),
  topSuppliers('Suppliers');

  final String label;
  const BiTab(this.label);
}

class BusinessIntelligenceSection extends StatefulWidget {
  final List<TopProductItem> topProducts;
  final List<LowStockItem> lowStockItems;
  final List<RecentSaleItem> recentSales;
  final List<TopCustomerItem> topCustomers;
  final List<RecentPurchaseItem> recentPurchases;
  final List<TopSupplierItem> topSuppliers;

  const BusinessIntelligenceSection({
    super.key,
    required this.topProducts,
    required this.lowStockItems,
    required this.recentSales,
    required this.topCustomers,
    required this.recentPurchases,
    required this.topSuppliers,
  });

  @override
  State<BusinessIntelligenceSection> createState() => _BusinessIntelligenceSectionState();
}

class _BusinessIntelligenceSectionState extends State<BusinessIntelligenceSection> {
  BiTab activeTab = BiTab.topProducts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Business Intelligence',
                style: AppTypography.h3,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            _buildViewAllButton(context),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // Horizontal Segmented Tab Selector
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: BiTab.values.map((tab) {
              final isSelected = tab == activeTab;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(tab.label),
                  selected: isSelected,
                  onSelected: (selected) {
                    if (selected) setState(() => activeTab = tab);
                  },
                  labelStyle: isSelected
                      ? AppTypography.captionBold.copyWith(color: Colors.white)
                      : AppTypography.captionBold.copyWith(color: AppColors.textSecondary),
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.surface,
                  side: BorderSide(
                    color: isSelected ? AppColors.primary : AppColors.borderLight,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                  ),
                  showCheckmark: false,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Active Tab Content
        _buildActiveContent(context),
      ],
    );
  }

  Widget _buildViewAllButton(BuildContext context) {
    String route = '/products';
    String label = 'View All';
    switch (activeTab) {
      case BiTab.topProducts:
        route = '/products';
        label = 'Products';
        break;
      case BiTab.lowStock:
        route = '/inventory';
        label = 'Inventory';
        break;
      case BiTab.recentSales:
        route = '/sales';
        label = 'Sales';
        break;
      case BiTab.topCustomers:
        route = '/customers';
        label = 'Customers';
        break;
      case BiTab.recentPurchases:
        route = '/purchases';
        label = 'Purchases';
        break;
      case BiTab.topSuppliers:
        route = '/suppliers';
        label = 'Suppliers';
        break;
    }

    return InkWell(
      onTap: () => context.push(route),
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Text(
              'Go to $label',
              style: AppTypography.captionBold.copyWith(color: AppColors.primary),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: AppColors.primary),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveContent(BuildContext context) {
    switch (activeTab) {
      case BiTab.topProducts:
        return _buildTopProductsList();
      case BiTab.lowStock:
        return _buildLowStockList(context);
      case BiTab.recentSales:
        return _buildRecentSalesList();
      case BiTab.topCustomers:
        return _buildTopCustomersList();
      case BiTab.recentPurchases:
        return _buildRecentPurchasesList();
      case BiTab.topSuppliers:
        return _buildTopSuppliersList();
    }
  }

  Widget _buildTopProductsList() {
    if (widget.topProducts.isEmpty) {
      return _buildEmptyTab('No product sales recorded for this period');
    }

    return Column(
      children: widget.topProducts.asMap().entries.map((entry) {
        final rank = entry.key + 1;
        final product = entry.value;

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.all(12),
            onTap: product.id.isNotEmpty
                ? () => context.push('/products/${product.id}')
                : null,
            child: Row(
              children: [
                // Rank Circle
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: rank == 1
                        ? const Color(0xFFFEF9C3)
                        : (rank == 2 ? const Color(0xFFF1F5F9) : AppColors.surfaceSubtle),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: rank == 1 ? AppColors.accentGold : AppColors.borderLight,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '#$rank',
                    style: AppTypography.captionBold.copyWith(
                      color: rank == 1 ? AppColors.accentGold : AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: AppTypography.captionBold.copyWith(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 4,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            product.category,
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textTertiary,
                              fontSize: 11,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text('·', style: AppTypography.caption.copyWith(color: AppColors.textTertiary)),
                          Text(
                            '${product.unitsSold} sold',
                            style: AppTypography.captionBold.copyWith(
                              color: AppColors.primary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Revenue & Margin
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CurrencyFormatter.format(product.revenue),
                      style: AppTypography.monoBold.copyWith(fontSize: 13),
                    ),
                    Text(
                      '${product.profitMargin.toStringAsFixed(1)}% margin',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.accentTeal,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLowStockList(BuildContext context) {
    if (widget.lowStockItems.isEmpty) {
      return _buildEmptyTab('All inventory levels are healthy');
    }

    return Column(
      children: widget.lowStockItems.map((item) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.all(12),
            onTap: () => context.push('/inventory'),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.warningBg,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: const Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: AppColors.warning,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: AppTypography.captionBold.copyWith(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Supplier: ${item.supplierName}',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textTertiary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.errorBg,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        border: Border.all(color: AppColors.error.withAlpha(50)),
                      ),
                      child: Text(
                        '${item.currentStock} / ${item.reorderLevel} ${item.unit}',
                        style: AppTypography.monoBold.copyWith(
                          fontSize: 11,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    InkWell(
                      onTap: () => context.push('/purchases'),
                      child: Text(
                        'Reorder >',
                        style: AppTypography.captionBold.copyWith(
                          color: AppColors.primary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRecentSalesList() {
    if (widget.recentSales.isEmpty) {
      return _buildEmptyTab('No recent sales found');
    }

    return Column(
      children: widget.recentSales.map((sale) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.all(12),
            onTap: () => context.push('/sales'),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            sale.invoiceNo,
                            style: AppTypography.monoBold.copyWith(fontSize: 12),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primarySubtle,
                              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: Text(
                              sale.paymentMethod,
                              style: AppTypography.captionBold.copyWith(
                                color: AppColors.primary,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${sale.customerName} · ${sale.itemsCount} items · ${sale.timeAgo}',
                        style: AppTypography.caption.copyWith(color: AppColors.textTertiary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '+${CurrencyFormatter.format(sale.amount)}',
                  style: AppTypography.monoBold.copyWith(
                    color: AppColors.primary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTopCustomersList() {
    if (widget.topCustomers.isEmpty) {
      return _buildEmptyTab('No customers recorded');
    }

    return Column(
      children: widget.topCustomers.map((cust) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.all(12),
            onTap: cust.id.isNotEmpty
                ? () => context.push('/customers/${cust.id}')
                : null,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.primarySubtle,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    cust.name.trim().isNotEmpty
                        ? cust.name.trim().substring(0, 1).toUpperCase()
                        : '?',
                    style: AppTypography.buttonSmall.copyWith(color: AppColors.primary),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cust.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.captionBold.copyWith(fontSize: 13),
                      ),
                      Text(
                        '${cust.phone} · ${cust.ordersCount} orders',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(color: AppColors.textTertiary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CurrencyFormatter.format(cust.totalSpent),
                      style: AppTypography.monoBold.copyWith(fontSize: 13),
                    ),
                    if (cust.outstanding > 0)
                      Text(
                        'Due: ${CurrencyFormatter.format(cust.outstanding)}',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.warning,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    else
                      Text(
                        'Cleared',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.success,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRecentPurchasesList() {
    if (widget.recentPurchases.isEmpty) {
      return _buildEmptyTab('No recent purchase orders');
    }

    return Column(
      children: widget.recentPurchases.map((po) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.all(12),
            onTap: () => context.push('/purchases'),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            po.poNumber,
                            style: AppTypography.monoBold.copyWith(fontSize: 12),
                          ),
                          AppBadge(
                            label: po.status,
                            type: po.status == 'Received'
                                ? AppBadgeType.success
                                : AppBadgeType.warning,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${po.supplierName} · ${po.itemsCount} items · ${po.date}',
                        style: AppTypography.caption.copyWith(color: AppColors.textTertiary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Text(
                  '-${CurrencyFormatter.format(po.amount)}',
                  style: AppTypography.monoBold.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTopSuppliersList() {
    if (widget.topSuppliers.isEmpty) {
      return _buildEmptyTab('No supplier performance data for this period');
    }

    return Column(
      children: widget.topSuppliers.asMap().entries.map((entry) {
        final rank = entry.key + 1;
        final supp = entry.value;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            padding: const EdgeInsets.all(12),
            onTap: supp.id.isNotEmpty
                ? () => context.push('/suppliers/${supp.id}')
                : null,
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: rank == 1
                        ? const Color(0xFFFEF9C3)
                        : AppColors.surfaceSubtle,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: rank == 1
                          ? AppColors.accentGold
                          : AppColors.borderLight,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '#$rank',
                    style: AppTypography.captionBold.copyWith(
                      color: rank == 1
                          ? AppColors.accentGold
                          : AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        supp.name,
                        style: AppTypography.captionBold.copyWith(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${supp.purchasesCount} purchases${supp.contactPerson.isNotEmpty ? ' · ${supp.contactPerson}' : ''}',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textTertiary,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CurrencyFormatter.format(supp.totalVolume),
                      style: AppTypography.monoBold.copyWith(fontSize: 13),
                    ),
                    Text(
                      supp.pendingDues > 0
                          ? 'Due: ${CurrencyFormatter.format(supp.pendingDues)}'
                          : 'Settled',
                      style: AppTypography.caption.copyWith(
                        color: supp.pendingDues > 0
                            ? AppColors.warning
                            : AppColors.success,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildEmptyTab(String message) {
    return Container(
      padding: const EdgeInsets.all(24),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Text(
        message,
        style: AppTypography.caption.copyWith(color: AppColors.textTertiary),
      ),
    );
  }
}
