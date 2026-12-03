import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_app/features/inventory/data/providers/inventory_controller.dart';
import 'package:mobile_app/features/inventory/data/models/inventory_filter_model.dart';
import 'package:mobile_app/features/inventory/utils/stock_calculator.dart';
import 'package:mobile_app/features/inventory/presentation/widgets/stock_card.dart';
import 'package:mobile_app/features/inventory/presentation/widgets/stock_movement_card.dart';
import 'package:mobile_app/features/inventory/presentation/widgets/inventory_filter_sheet.dart';
import 'package:mobile_app/features/inventory/presentation/widgets/movement_filter_sheet.dart';
import 'package:mobile_app/features/products/presentation/controllers/product_controller.dart';
import 'package:mobile_app/features/products/presentation/widgets/barcode_scanner_sheet.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/widgets/app_empty_state.dart';
import 'package:mobile_app/core/widgets/app_loading_indicator.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  List<String> _computeCategories(BuildContext context) {
    final apiCats =
        ref.watch(productCategoriesProvider).valueOrNull ?? const <String>[];
    final items = ref.watch(stockListProvider).valueOrNull ?? const [];
    final itemCats = items
        .map((e) => e.category.trim())
        .where((c) => c.isNotEmpty);
    return <String>{'All', ...apiCats, ...itemCats}.toList();
  }

  List<String> _computeStockLocations() {
    final items = ref.watch(stockListProvider).valueOrNull ?? const [];
    return <String>{
      'All Locations',
      ...items.map((e) => e.storageLocation.trim()).where((l) => l.isNotEmpty),
    }.toList();
  }

  List<String> _computeMovementLocations() {
    final movs = ref.watch(stockMovementsProvider).valueOrNull ?? const [];
    return <String>{
      'All Locations',
      ...movs.expand((m) => [m.sourceLocation.trim(), m.destinationLocation.trim()])
          .where((l) => l.isNotEmpty),
    }.toList();
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _openBarcodeScanner() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BarcodeScannerSheet(
        onBarcodeDetected: (barcode) {
          _searchController.text = barcode;
          ref.read(stockFilterProvider.notifier).update(
                (state) => state.copyWith(searchQuery: barcode),
              );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Scanned Barcode: $barcode'),
              duration: const Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  void _openFilterSheet() {
    if (_tabController.index == 0) {
      final categories = _computeCategories(context);
      final locations = _computeStockLocations();
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => InventoryFilterSheet(
          currentFilter: ref.read(stockFilterProvider),
          availableCategories: categories,
          availableLocations: locations,
          onApply: (updated) {
            ref.read(stockFilterProvider.notifier).state = updated;
          },
        ),
      );
    } else {
      final locations = _computeMovementLocations();
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => MovementFilterSheet(
          currentFilter: ref.read(movementFilterProvider),
          availableLocations: locations,
          onApply: (updated) {
            ref.read(movementFilterProvider.notifier).state = updated;
          },
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(inventorySummaryProvider);
    final stockListAsync = ref.watch(stockListProvider);
    final movementsAsync = ref.watch(stockMovementsProvider);
    final currentStockFilter = ref.watch(stockFilterProvider);
    final currentMovFilter = ref.watch(movementFilterProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Live Stock & Inventory'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner_rounded),
            tooltip: 'Barcode Scanner',
            onPressed: _openBarcodeScanner,
          ),
          IconButton(
            icon: Stack(
              children: [
                const Icon(Icons.filter_list_rounded),
                if ((_tabController.index == 0 && currentStockFilter.isFiltered) ||
                    (_tabController.index == 1 && currentMovFilter.isFiltered))
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.accentGold,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            tooltip: 'Filter',
            onPressed: _openFilterSheet,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(stockListProvider);
              ref.invalidate(stockMovementsProvider);
              ref.invalidate(inventorySummaryProvider);
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: Colors.white,
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppColors.primary,
              indicatorWeight: 3,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textSecondary,
              labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
              tabs: const [
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 16),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text('Live Stock', maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.history_rounded, size: 16),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text('Stock Movements', maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // KPI Metric Cards
          summaryAsync.when(
            data: (metrics) {
              return Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: _kpiCard(
                        'Total SKUs',
                        '${metrics['totalSkus'] ?? metrics['available'] ?? 0}',
                        AppColors.primary,
                        AppColors.primaryLight,
                        isSelected: currentStockFilter.stockStatus == null,
                        onTap: () {
                          ref.read(stockFilterProvider.notifier).update(
                                (s) => s.copyWith(clearStatus: true),
                              );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _kpiCard(
                        'Low Stock',
                        '${metrics['lowStock'] ?? 0}',
                        StockStatusColors.lowStock.effectiveTableText,
                        StockStatusColors.lowStock.background,
                        isSelected: currentStockFilter.stockStatus == StockStatusType.lowStock,
                        onTap: () {
                          ref.read(stockFilterProvider.notifier).update(
                                (s) => s.copyWith(stockStatus: StockStatusType.lowStock),
                              );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _kpiCard(
                        'Out of Stock',
                        '${metrics['outOfStock'] ?? 0}',
                        StockStatusColors.outOfStock.effectiveTableText,
                        StockStatusColors.outOfStock.background,
                        isSelected: currentStockFilter.stockStatus == StockStatusType.outOfStock,
                        onTap: () {
                          ref.read(stockFilterProvider.notifier).update(
                                (s) => s.copyWith(stockStatus: StockStatusType.outOfStock),
                              );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
            loading: () => const SizedBox(height: 70, child: Center(child: AppLoadingIndicator())),
            error: (_, _) => const SizedBox.shrink(),
          ),

          // Search Field
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search SKU, name, barcode or location...',
                hintStyle: const TextStyle(fontSize: 12, color: AppColors.textLight),
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.textSecondary),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(stockFilterProvider.notifier).update((s) => s.copyWith(searchQuery: ''));
                          ref.read(movementFilterProvider.notifier).update((m) => m.copyWith(searchQuery: ''));
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
              onChanged: (val) {
                ref.read(stockFilterProvider.notifier).update((s) => s.copyWith(searchQuery: val));
                ref.read(movementFilterProvider.notifier).update((m) => m.copyWith(searchQuery: val));
              },
            ),
          ),

          // Tab views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // TAB 1: LIVE STOCK
                Column(
                  children: [
                    // Horizontal Category Chips
                    Builder(
                      builder: (context) {
                        final categories = _computeCategories(context);
                        return Container(
                          height: 42,
                          color: Colors.white,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            itemCount: categories.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, idx) {
                              final cat = categories[idx];
                              final isSelected =
                                  currentStockFilter.category == cat;
                              return InkWell(
                                onTap: () {
                                  ref.read(stockFilterProvider.notifier).update(
                                        (s) => s.copyWith(category: cat),
                                      );
                                },
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.primary
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    cat,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? Colors.white
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                    const Divider(height: 1, thickness: 1, color: AppColors.border),

                    // Stock Item List
                    Expanded(
                      child: stockListAsync.when(
                        data: (items) {
                          if (items.isEmpty) {
                            return AppEmptyState(
                              icon: Icons.inventory_2_outlined,
                              title: 'No inventory items found',
                              description: 'Try adjusting your search query or reset the active filters.',
                              actionText: 'Reset Filters',
                              onActionPressed: () {
                                _searchController.clear();
                                ref.read(stockFilterProvider.notifier).state = const StockFilterModel();
                              },
                            );
                          }
                          return RefreshIndicator(
                            onRefresh: () async {
                              ref.invalidate(stockListProvider);
                              ref.invalidate(inventorySummaryProvider);
                            },
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(0, 8, 0, 88),
                              itemCount: items.length,
                              itemBuilder: (context, index) {
                                final item = items[index];
                                return StockCard(
                                  item: item,
                                  onAdjustStock: () {
                                    context.push('/stock-adjustment', extra: item);
                                  },
                                );
                              },
                            ),
                          );
                        },
                        loading: () => const Center(child: AppLoadingIndicator()),
                        error: (err, _) => AppEmptyState(
                          icon: Icons.error_outline_rounded,
                          title: 'Failed to Load Stock',
                          description: err.toString(),
                          actionText: 'Retry',
                          onActionPressed: () {
                            ref.invalidate(stockListProvider);
                            ref.invalidate(inventorySummaryProvider);
                          },
                        ),
                      ),
                    ),
                  ],
                ),

                // TAB 2: STOCK MOVEMENTS
                Column(
                  children: [
                    // Direction filter row
                    Container(
                      width: double.infinity,
                      color: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _flowChip('All Flows', currentMovFilter.direction == MovementDirection.all, () {
                              ref.read(movementFilterProvider.notifier).update((m) => m.copyWith(direction: MovementDirection.all));
                            }),
                            const SizedBox(width: 8),
                            _flowChip('Inbound (+)', currentMovFilter.direction == MovementDirection.inbound, () {
                              ref.read(movementFilterProvider.notifier).update((m) => m.copyWith(direction: MovementDirection.inbound));
                            }),
                            const SizedBox(width: 8),
                            _flowChip('Outbound (−)', currentMovFilter.direction == MovementDirection.outbound, () {
                              ref.read(movementFilterProvider.notifier).update((m) => m.copyWith(direction: MovementDirection.outbound));
                            }),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, thickness: 1, color: AppColors.border),

                    Expanded(
                      child: movementsAsync.when(
                        data: (movements) {
                          if (movements.isEmpty) {
                            return AppEmptyState(
                              icon: Icons.history_rounded,
                              title: 'No stock movements found',
                              description: 'There are no stock movements recorded matching your criteria.',
                              actionText: 'Reset Filters',
                              onActionPressed: () {
                                ref.read(movementFilterProvider.notifier).state = const MovementFilterModel();
                              },
                            );
                          }
                          return RefreshIndicator(
                            onRefresh: () async {
                              ref.invalidate(stockMovementsProvider);
                            },
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(0, 8, 0, 88),
                              itemCount: movements.length,
                              itemBuilder: (context, index) {
                                return StockMovementCard(record: movements[index]);
                              },
                            ),
                          );
                        },
                        loading: () => const Center(child: AppLoadingIndicator()),
                        error: (err, _) => AppEmptyState(
                          icon: Icons.error_outline_rounded,
                          title: 'Failed to Load Movements',
                          description: err.toString(),
                          actionText: 'Retry',
                          onActionPressed: () => ref.invalidate(stockMovementsProvider),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 3,
        icon: const Icon(Icons.tune_rounded, size: 18),
        label: const Text(
          'Adjust Stock',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        onPressed: () {
          context.push('/stock-adjustment');
        },
      ),
    );
  }

  Widget _kpiCard(String title, String count, Color color, Color bg, {required bool isSelected, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? color : color.withValues(alpha: 0.3),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _flowChip(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.chipSelectedBg : AppColors.chipUnselectedBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected ? AppColors.chipSelectedBorder : AppColors.chipUnselectedBorder,
            width: isSelected ? 1.2 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: isSelected ? AppColors.chipSelectedText : AppColors.chipUnselectedText,
          ),
        ),
      ),
    );
  }
}
