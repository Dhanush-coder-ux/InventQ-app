import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../../suppliers/presentation/widgets/supplier_record_payment_sheet.dart';
import '../../data/models/purchase_model.dart';
import '../../data/providers/purchase_providers.dart';
import '../../data/providers/purchase_sync_helper.dart';
import '../../data/repositories/purchase_repository.dart';

class PurchasesScreen extends ConsumerStatefulWidget {
  const PurchasesScreen({super.key});

  @override
  ConsumerState<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends ConsumerState<PurchasesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() => _selectedIds.clear());
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(purchaseSettingsProvider);
    final filter = ref.watch(purchaseFilterProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Purchases & POs'),
        actions: [
          if (_tabController.index == 0)
            Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.tune_rounded),
                  tooltip: 'Filter Purchases',
                  onPressed: () => _openPurchaseFilters(context),
                ),
                if (filter.activeFilterCount > 0)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${filter.activeFilterCount}',
                        style: AppTypography.caption.copyWith(color: Colors.white, fontSize: 9),
                      ),
                    ),
                  ),
              ],
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(text: 'Invoices'),
            Tab(text: 'PO & GRN'),
          ],
        ),
      ),
      floatingActionButton: _selectedIds.length > 1
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                if (_tabController.index == 1 && settings.poGrn) {
                  context.push('/purchases/po/add');
                } else {
                  context.push('/purchases/add');
                }
              },
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: Text(_tabController.index == 1 ? 'New PO' : 'Add Purchase'),
            ),
      bottomNavigationBar: _selectedIds.length > 1
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_selectedIds.length} purchases selected',
                        style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _selectedIds.clear()),
                      child: const Text('Clear'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                      onPressed: _bulkCancelSelected,
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      label: const Text('Cancel Selected'),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: TabBarView(
        controller: _tabController,
        children: [
          _InvoicesTab(
            selectedIds: _selectedIds,
            onToggleSelect: (id) {
              setState(() {
                if (_selectedIds.contains(id)) {
                  _selectedIds.remove(id);
                } else {
                  _selectedIds.add(id);
                }
              });
            },
          ),
          const _PoGrnTab(),
        ],
      ),
    );
  }

  Future<void> _bulkCancelSelected() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Selected Purchases'),
        content: Text(
          'Cancel ${_selectedIds.length} selected purchases? This reverses stock and supplier payables.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Purchases'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final repo = ref.read(purchaseRepositoryProvider);
    for (final id in _selectedIds) {
      await repo.cancelPurchase(id);
    }
    invalidatePurchaseAndSupplierProviders(ref);
    if (mounted) {
      setState(() => _selectedIds.clear());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selected purchases cancelled.')),
      );
    }
  }

  void _openPurchaseFilters(BuildContext context) {
    final current = ref.read(purchaseFilterProvider);
    PurchaseStatus? status = current.status;
    PurchasePaymentStatus? payStatus = current.paymentStatus;
    PurchasePaymentMethod? payMethod = current.paymentMethod;

    AppBottomSheet.show(
      context: context,
      title: 'Filter Purchases',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Purchase Status', style: AppTypography.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: status == null,
                      onSelected: (_) => setModalState(() => status = null),
                    ),
                    ...[
                      PurchaseStatus.completed,
                      PurchaseStatus.draft,
                      PurchaseStatus.cancelled,
                    ].map((s) {
                      return ChoiceChip(
                        label: Text(s.label),
                        selected: status == s,
                        selectedColor: AppColors.primaryLighter,
                        onSelected: (_) => setModalState(() => status = s),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Payment Status', style: AppTypography.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: payStatus == null,
                      onSelected: (_) => setModalState(() => payStatus = null),
                    ),
                    ...[
                      PurchasePaymentStatus.paid,
                      PurchasePaymentStatus.partial,
                      PurchasePaymentStatus.pending,
                    ].map((ps) {
                      return ChoiceChip(
                        label: Text(ps.label),
                        selected: payStatus == ps,
                        selectedColor: AppColors.primaryLighter,
                        onSelected: (_) => setModalState(() => payStatus = ps),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Payment Method', style: AppTypography.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: payMethod == null,
                      onSelected: (_) => setModalState(() => payMethod = null),
                    ),
                    ...[
                      PurchasePaymentMethod.cash,
                      PurchasePaymentMethod.upi,
                      PurchasePaymentMethod.card,
                      PurchasePaymentMethod.bank,
                    ].map((pm) {
                      return ChoiceChip(
                        label: Text(pm.label),
                        selected: payMethod == pm,
                        selectedColor: AppColors.primaryLighter,
                        onSelected: (_) => setModalState(() => payMethod = pm),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        text: 'Reset',
                        variant: AppButtonVariant.outline,
                        onPressed: () {
                          ref.read(purchaseFilterProvider.notifier).state =
                              PurchaseFilterModel(searchQuery: current.searchQuery);
                          Navigator.pop(ctx);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppButton(
                        text: 'Apply',
                        onPressed: () {
                          ref.read(purchaseFilterProvider.notifier).state = current.copyWith(
                            status: status,
                            clearStatus: status == null,
                            paymentStatus: payStatus,
                            clearPaymentStatus: payStatus == null,
                            paymentMethod: payMethod,
                            clearPaymentMethod: payMethod == null,
                          );
                          Navigator.pop(ctx);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _InvoicesTab extends ConsumerWidget {
  final Set<String> selectedIds;
  final ValueChanged<String> onToggleSelect;

  const _InvoicesTab({
    required this.selectedIds,
    required this.onToggleSelect,
  });

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(purchaseFilterProvider);
    final statsAsync = ref.watch(purchaseHistoryStatsProvider);
    final listAsync = ref.watch(purchaseListProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(purchaseListProvider);
        ref.invalidate(purchaseHistoryStatsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          statsAsync.when(
            data: (st) => LayoutBuilder(
              builder: (context, constraints) {
                final cards = [
                  StatCard(
                    title: 'All Purchases',
                    value: '${st.totalCount}',
                    icon: Icons.receipt_long_outlined,
                    onTap: () => ref.read(purchaseFilterProvider.notifier).state =
                        filter.copyWith(kpiTab: PurchaseKpiTab.all),
                  ),
                  StatCard(
                    title: 'Outstanding',
                    value: '${st.outstandingCount}',
                    icon: Icons.pending_actions_rounded,
                    iconColor: AppColors.warning,
                    iconBgColor: AppColors.warningBg,
                    subtitle: _inr.format(st.totalOutstandingAmount),
                    onTap: () => ref.read(purchaseFilterProvider.notifier).state =
                        filter.copyWith(
                      kpiTab: filter.kpiTab == PurchaseKpiTab.outstanding
                          ? PurchaseKpiTab.all
                          : PurchaseKpiTab.outstanding,
                    ),
                  ),
                  StatCard(
                    title: 'Returns',
                    value: '${st.returnsCount}',
                    icon: Icons.assignment_return_outlined,
                    iconColor: AppColors.error,
                    iconBgColor: AppColors.errorBg,
                    onTap: () => ref.read(purchaseFilterProvider.notifier).state =
                        filter.copyWith(
                      kpiTab: filter.kpiTab == PurchaseKpiTab.returns
                          ? PurchaseKpiTab.all
                          : PurchaseKpiTab.returns,
                    ),
                  ),
                ];

                if (constraints.maxWidth < 360) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        SizedBox(width: 136, child: cards[0]),
                        const SizedBox(width: 8),
                        SizedBox(width: 146, child: cards[1]),
                        const SizedBox(width: 8),
                        SizedBox(width: 128, child: cards[2]),
                      ],
                    ),
                  );
                }

                return Row(
                  children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 8),
                    Expanded(child: cards[1]),
                    const SizedBox(width: 8),
                    Expanded(child: cards[2]),
                  ],
                );
              },
            ),
            loading: () => const SizedBox(height: 92),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: AppSpacing.md),

          AppSearchBar(
            hint: 'Search invoice #, PO #, supplier or product...',
            onChanged: (q) => ref.read(purchaseFilterProvider.notifier).state =
                filter.copyWith(searchQuery: q),
            onClear: () => ref.read(purchaseFilterProvider.notifier).state =
                filter.copyWith(searchQuery: ''),
          ),
          const SizedBox(height: AppSpacing.sm),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: PurchaseKpiTab.values.map((tab) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(tab.label),
                    selected: filter.kpiTab == tab,
                    selectedColor: AppColors.primaryLighter,
                    onSelected: (_) => ref.read(purchaseFilterProvider.notifier).state =
                        filter.copyWith(kpiTab: tab),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          listAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (items) {
              if (items.isEmpty) {
                return AppEmptyState(
                  icon: Icons.shopping_bag_outlined,
                  title: 'No purchases found',
                  description: 'Record a direct purchase or clear active filters.',
                  actionText: 'Add Purchase',
                  onActionPressed: () => context.push('/purchases/add'),
                );
              }

              return Column(
                children: items.map((po) {
                  final selected = selectedIds.contains(po.id);
                  final due = po.effectiveOutstanding;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: GestureDetector(
                      onLongPress: () => onToggleSelect(po.id),
                      child: AppCard(
                        onTap: () {
                          if (selectedIds.isNotEmpty) {
                            onToggleSelect(po.id);
                          } else {
                            context.push('/purchases/${po.id}');
                          }
                        },
                        child: Container(
                        decoration: selected
                            ? BoxDecoration(
                                border: Border.all(color: AppColors.primary, width: 1.5),
                                borderRadius: BorderRadius.circular(8),
                              )
                            : null,
                        padding: selected ? const EdgeInsets.all(6) : EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    po.invoiceNo.isNotEmpty ? '${po.uiId} · ${po.invoiceNo}' : po.uiId,
                                    style: AppTypography.monoBold,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                _statusBadge(po),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(po.supplierName, style: AppTypography.h4),
                            const SizedBox(height: 2),
                            Text(
                              '${DateFormat('dd MMM yyyy').format(po.purchaseDate)} · ${po.items.length} item(s)',
                              style: AppTypography.caption,
                            ),
                            if (po.hasReturns) ...[
                              const SizedBox(height: 6),
                              AppBadge(
                                label: 'Returned ${_inr.format(po.totalReturnAmount)}',
                                type: AppBadgeType.purchaseReturn,
                              ),
                            ],
                            const Divider(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Net Total', style: AppTypography.caption),
                                      Text(_inr.format(po.effectiveNetTotal), style: AppTypography.monoBold),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Due', style: AppTypography.caption),
                                      Text(
                                        _inr.format(due),
                                        style: AppTypography.monoBold.copyWith(
                                          color: due > 0.009 ? AppColors.error : AppColors.success,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (due > 0.009)
                                  TextButton(
                                    onPressed: () => SupplierRecordPaymentSheet.show(
                                      context,
                                      supplierId: po.supplierId,
                                      supplierName: po.supplierName,
                                      initialPurchaseId: po.id,
                                    ),
                                    child: const Text('Pay'),
                                  ),
                                if (po.canEdit)
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    tooltip: 'Edit Purchase',
                                    onPressed: () => context.push('/purchases/${po.id}/edit'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(PurchaseModel po) {
    if (po.status == PurchaseStatus.cancelled) {
      return const AppBadge(label: 'Cancelled', type: AppBadgeType.error);
    }
    if (po.status == PurchaseStatus.draft) {
      return const AppBadge(label: 'Draft', type: AppBadgeType.neutral);
    }
    switch (po.paymentStatus) {
      case PurchasePaymentStatus.paid:
        return const AppBadge(label: 'Paid', type: AppBadgeType.success);
      case PurchasePaymentStatus.partial:
        return const AppBadge(label: 'Partial', type: AppBadgeType.warning);
      default:
        return const AppBadge(label: 'Pending Pay', type: AppBadgeType.error);
    }
  }
}

class _PoGrnTab extends ConsumerWidget {
  const _PoGrnTab();

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posAsync = ref.watch(purchaseOrderListProvider);
    final statsAsync = ref.watch(grnStatsProvider);
    final statusFilter = ref.watch(poStatusFilterProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(purchaseOrderListProvider);
        ref.invalidate(grnStatsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          statsAsync.when(
            data: (st) => LayoutBuilder(
              builder: (context, constraints) {
                final cards = [
                  StatCard(
                    title: 'Total POs',
                    value: '${st.totalOrders}',
                    icon: Icons.assignment_outlined,
                    subtitle: _inr.format(st.totalOrderValue),
                  ),
                  StatCard(
                    title: 'Pending',
                    value: '${st.pendingCount}',
                    icon: Icons.schedule_rounded,
                    iconColor: AppColors.warning,
                    iconBgColor: AppColors.warningBg,
                    onTap: () => ref.read(poStatusFilterProvider.notifier).state =
                        statusFilter == PurchaseStatus.pending ? null : PurchaseStatus.pending,
                  ),
                  StatCard(
                    title: 'Partial',
                    value: '${st.partialCount}',
                    icon: Icons.local_shipping_outlined,
                    iconColor: AppColors.info,
                    iconBgColor: AppColors.infoBg,
                    onTap: () => ref.read(poStatusFilterProvider.notifier).state =
                        statusFilter == PurchaseStatus.partial ? null : PurchaseStatus.partial,
                  ),
                ];

                if (constraints.maxWidth < 360) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        SizedBox(width: 140, child: cards[0]),
                        const SizedBox(width: 8),
                        SizedBox(width: 126, child: cards[1]),
                        const SizedBox(width: 8),
                        SizedBox(width: 126, child: cards[2]),
                      ],
                    ),
                  );
                }

                return Row(
                  children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 8),
                    Expanded(child: cards[1]),
                    const SizedBox(width: 8),
                    Expanded(child: cards[2]),
                  ],
                );
              },
            ),
            loading: () => const SizedBox(height: 92),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: AppSpacing.md),

          AppSearchBar(
            hint: 'Search PO reference, supplier or product...',
            onChanged: (q) => ref.read(poSearchQueryProvider.notifier).state = q,
            onClear: () => ref.read(poSearchQueryProvider.notifier).state = '',
          ),
          const SizedBox(height: AppSpacing.sm),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: statusFilter == null,
                  selectedColor: AppColors.primaryLighter,
                  onSelected: (_) => ref.read(poStatusFilterProvider.notifier).state = null,
                ),
                const SizedBox(width: 8),
                ...[
                  PurchaseStatus.pending,
                  PurchaseStatus.partial,
                  PurchaseStatus.completed,
                ].map((s) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s.label),
                      selected: statusFilter == s,
                      selectedColor: AppColors.primaryLighter,
                      onSelected: (_) => ref.read(poStatusFilterProvider.notifier).state = s,
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          posAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (pos) {
              if (pos.isEmpty) {
                return AppEmptyState(
                  icon: Icons.assignment_outlined,
                  title: 'No Purchase Orders found',
                  description: 'Create a Purchase Order to receive goods via GRN.',
                  actionText: 'New Purchase Order',
                  onActionPressed: () => context.push('/purchases/po/add'),
                );
              }

              return Column(
                children: pos.map((po) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: AppCard(
                      onTap: () => context.push('/purchases/${po.id}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(po.poReference ?? po.uiId, style: AppTypography.monoBold),
                              ),
                              AppBadge(
                                label: po.status.label,
                                type: po.status == PurchaseStatus.completed
                                    ? AppBadgeType.success
                                    : (po.status == PurchaseStatus.partial
                                        ? AppBadgeType.info
                                        : AppBadgeType.warning),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(po.supplierName, style: AppTypography.h4),
                          const SizedBox(height: 4),
                          Text(
                            'Ordered: ${po.totalOrderedQty.toStringAsFixed(0)} · Received: ${po.totalReceivedQty.toStringAsFixed(0)} · Left: ${po.totalRemainingQty.toStringAsFixed(0)}',
                            style: AppTypography.caption,
                          ),
                          const Divider(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Order Value', style: AppTypography.caption),
                                    Text(_inr.format(po.grandTotal), style: AppTypography.monoBold),
                                  ],
                                ),
                              ),
                              if (po.canReceiveGoods)
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(backgroundColor: AppColors.bluePrimary),
                                  onPressed: () => context.push('/purchases/grn/receive/${po.id}'),
                                  icon: const Icon(Icons.local_shipping_outlined, size: 16),
                                  label: Text(po.status == PurchaseStatus.partial ? 'Continue GRN' : 'Receive Goods'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
