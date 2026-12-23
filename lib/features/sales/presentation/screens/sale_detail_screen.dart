import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/providers/sales_list_controller.dart';
import '../widgets/sale_overview_tab.dart';
import '../widgets/sale_items_tab.dart';
import '../widgets/sale_returns_tab.dart';
import '../../../billing/presentation/screens/receipt_preview_screen.dart';
import '../../../billing/presentation/screens/invoice_preview_screen.dart';

class SaleDetailScreen extends ConsumerStatefulWidget {
  final String saleId;

  const SaleDetailScreen({super.key, required this.saleId});

  @override
  ConsumerState<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends ConsumerState<SaleDetailScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final saleAsync = ref.watch(saleDetailProvider(widget.saleId));

    return saleAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Sale Details')),
        body: Center(child: Text('Error: $err')),
      ),
      data: (sale) {
        if (sale == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Sale Details')),
            body: const Center(child: Text('Sale record not found')),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        sale.uiId,
                        style: AppTypography.h3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (sale.billingType == 'INVOICE' ||
                        (sale.invoiceNo != null && sale.invoiceNo!.isNotEmpty)) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3E8FF),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFFD8B4FE)),
                        ),
                        child: const Text(
                          'Invoice',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF7E22CE),
                          ),
                        ),
                      ),
                    ],
                    if (sale.hasReturnActivity) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Returned',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  '${sale.status} · ${sale.origin == 'ONLINE' ? 'Online Store' : sale.origin == 'OFFLINE_SALES_RETURN' ? 'Sales Return' : 'In-Store'}',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.white,
            elevation: 0,
            actions: [
              IconButton(
                icon: const Icon(Icons.receipt_long, color: AppColors.textSecondary),
                tooltip: 'Reprint Thermal Receipt',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ReceiptPreviewScreen(sale: sale)),
                  );
                },
              ),
              IconButton(
                icon: const Icon(Icons.description_outlined, color: AppColors.textSecondary),
                tooltip: 'View Tax Invoice',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => InvoicePreviewScreen(sale: sale)),
                  );
                },
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: Container(
                color: Colors.white,
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textSecondary,
                  indicatorColor: AppColors.primary,
                  labelStyle: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold),
                  tabs: [
                    const Tab(text: 'Overview'),
                    Tab(text: 'Items (${sale.items.length})'),
                    Tab(text: 'Return & Exchange (${sale.returns.length})'),
                  ],
                ),
              ),
            ),
          ),
          body: TabBarView(
            controller: _tabController,
            children: [
              SaleOverviewTab(sale: sale),
              SaleItemsTab(sale: sale),
              SaleReturnsTab(sale: sale),
            ],
          ),
          bottomNavigationBar: sale.isReturnable || sale.canRequestReturn
              ? Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: SafeArea(
                    child: AppButton(
                      text: sale.canRequestReturn
                          ? 'Open Order to Request Return'
                          : sale.canRefund && sale.canExchange
                          ? 'Process Return / Exchange'
                          : sale.canExchange
                          ? 'Process Exchange'
                          : 'Process Return',
                      icon: const Icon(
                        Icons.assignment_return_outlined,
                        size: 16,
                        color: Colors.white,
                      ),
                      variant: AppButtonVariant.primary,
                      isFullWidth: true,
                      onPressed: () => context.push(
                        sale.canRequestReturn
                            ? '/orders/${sale.id}'
                            : '/sales/${sale.id}/return',
                      ),
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }
}
