import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../data/models/cart_item_model.dart';
import '../../data/providers/pos_controller.dart';
import '../../data/repositories/billing_repository.dart';
import '../../../inventory/data/models/stock_item_model.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/presentation/widgets/barcode_scanner_sheet.dart';
import 'pos_cart_item_card.dart';
import 'product_selection_wizard.dart';

class PosCartTab extends ConsumerStatefulWidget {
  final VoidCallback onProceedToPay;

  const PosCartTab({super.key, required this.onProceedToPay});

  @override
  ConsumerState<PosCartTab> createState() => _PosCartTabState();
}

class _PosCartTabState extends ConsumerState<PosCartTab> {
  final _searchController = TextEditingController();
  List<CartItemModel> _searchResults = [];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleSearch(String q) async {
    if (q.trim().isEmpty) {
      setState(() {
        _searchResults = [];
      });
      return;
    }
    final repo = ref.read(billingRepositoryProvider);
    final results = await repo.searchProducts(q);
    if (mounted) {
      setState(() {
        _searchResults = results;
      });
    }
  }

  StockItemModel _toStockItem(CartItemModel prod) {
    final factor = prod.unitFactor > 0 ? prod.unitFactor : 1.0;
    final baseSell = prod.basePrice ?? (prod.price / factor);
    final baseStock = prod.baseMaxStock ??
        (prod.maxStock != null ? prod.maxStock! * factor : 0.0);
    return StockItemModel(
      id: prod.inventoryId,
      name: prod.name,
      sku: prod.code,
      barcode: prod.code,
      category: '',
      unit: prod.baseUnit ?? prod.unit,
      gstRate: '${prod.gstRate}%',
      sellPrice: baseSell,
      costPrice: prod.costPrice ?? 0.0,
      mrp: prod.mrp,
      totalStock: baseStock,
      haveTracking: prod.isStockTracked,
      hasVariants: prod.availableVariants.isNotEmpty,
      hasBatches: prod.availableBatches.isNotEmpty,
      hasSerials: prod.isSerialTracked || prod.availableSerials.isNotEmpty,
      updatedAt: DateTime.now(),
      subUnits: prod.subUnits,
      variants: prod.availableVariants,
      batches: prod.availableBatches,
      serials: prod.availableSerials.isNotEmpty
          ? prod.availableSerials
          : prod.serialNumbers
              .where((s) => (prod.serialIds[s] ?? '').isNotEmpty)
              .map(
                (s) => ProductSerialModel(
                  id: prod.serialIds[s]!,
                  variantId: prod.variantId,
                  batchId: prod.batchId,
                  serialNumber: s,
                  status: SerialStatus.available,
                ),
              )
              .toList(),
    );
  }

  bool _requiresSelectionWizard(CartItemModel item) {
    return item.availableVariants.length > 1 ||
        item.availableBatches.isNotEmpty ||
        item.isSerialTracked ||
        item.availableSerials.isNotEmpty ||
        item.subUnits.isNotEmpty;
  }

  void _handleProductPicked(CartItemModel prod, {CartItemModel? editingItem}) {
    if (prod.isStockTracked && (prod.maxStock == null || prod.maxStock! <= 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${prod.name} is out of stock (0 available).'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final notifier = ref.read(posControllerProvider.notifier);
    if (_requiresSelectionWizard(prod) || editingItem != null) {
      final usedSerials = ref
          .read(posControllerProvider)
          .items
          .where((i) => i.id != editingItem?.id)
          .expand((i) => i.serialNumbers)
          .toSet();
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => ProductSelectionWizard(
          product: _toStockItem(prod),
          initialSelection: editingItem,
          excludedSerialNumbers: usedSerials,
          onAddToCart: (selected) {
            if (editingItem != null) {
              notifier.updateItemSelection(editingItem.id, selected);
            } else {
              notifier.addItem(selected);
            }
          },
        ),
      );
    } else {
      notifier.addItem(prod);
    }
  }

  Future<void> _handleBarcodeScan() async {
    final barcode = await BarcodeScannerSheet.show(context);
    if (barcode != null && barcode.isNotEmpty && mounted) {
      final repo = ref.read(billingRepositoryProvider);
      final item = await repo.getProductByBarcode(barcode);
      if (!mounted) return;
      if (item != null) {
        _handleProductPicked(item);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No product found for barcode: $barcode')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final posState = ref.watch(posControllerProvider);
    final posNotifier = ref.read(posControllerProvider.notifier);
    final items = posState.items;

    return Column(
      children: [
        // Search & Scanner Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: AppSearchBar(
            hint: 'Scan barcode or search products...',
            controller: _searchController,
            onChanged: _handleSearch,
            onScanBarcode: _handleBarcodeScan,
          ),
        ),

        // Live Search Results Dropdown Overlay
        if (_searchResults.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 4)),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _searchResults.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, idx) {
                final prod = _searchResults[idx];
                final outOfStock =
                    prod.isStockTracked && (prod.maxStock == null || prod.maxStock! <= 0);
                return ListTile(
                  dense: true,
                  enabled: !outOfStock,
                  title: Text(
                    prod.name,
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.bold,
                      color: outOfStock ? AppColors.textMuted : AppColors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    outOfStock
                        ? 'SKU: ${prod.code} · Out of Stock'
                        : 'SKU: ${prod.code} · In Stock: ${prod.isStockTracked ? (prod.maxStock?.toStringAsFixed(0) ?? "0") : "∞"} ${prod.unit}',
                    style: AppTypography.caption.copyWith(
                      color: outOfStock ? AppColors.error : AppColors.textSecondary,
                    ),
                  ),
                  trailing: Text(
                    outOfStock ? 'OUT' : '₹${prod.price.toStringAsFixed(2)}',
                    style: AppTypography.monoBold.copyWith(
                      color: outOfStock ? AppColors.error : AppColors.textPrimary,
                    ),
                  ),
                  onTap: outOfStock
                      ? null
                      : () {
                          _handleProductPicked(prod);
                          setState(() {
                            _searchResults = [];
                            _searchController.clear();
                          });
                        },
                );
              },
            ),
          ),

        if (posState.errorMessage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Text(
                posState.errorMessage!,
                style: AppTypography.caption.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),

        // Cart Items List
        Expanded(
          child: items.isEmpty
              ? LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: (constraints.maxHeight - 48).clamp(0.0, double.infinity)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.shopping_cart_outlined, size: 48, color: AppColors.primary),
                          ),
                          const SizedBox(height: 16),
                          Text('Cart is Empty', style: AppTypography.h3, textAlign: TextAlign.center),
                          const SizedBox(height: 6),
                          Text(
                            'Scan a barcode or search products to begin billing',
                            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, idx) {
                    final item = items[idx];
                    return PosCartItemCard(
                      item: item,
                      onQtyChanged: (q) => posNotifier.updateItemQty(item.id, q),
                      onDiscountChanged: (m, v) => posNotifier.updateLineDiscount(item.id, m, v),
                      onUnitChanged: (unit, factor) => posNotifier.updateItemUnit(item.id, unit, factor),
                      onEditSelection: _requiresSelectionWizard(item)
                          ? () => _handleProductPicked(item, editingItem: item)
                          : null,
                      onRemove: () => posNotifier.removeItem(item.id),
                    );
                  },
                ),
        ),

        // Bottom Sticky Checkout Bar
        if (items.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.border)),
              boxShadow: [
                BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.05), blurRadius: 10, offset: Offset(0, -3)),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'TOTAL AMOUNT',
                          style: AppTypography.caption.copyWith(
                            fontSize: 9,
                            letterSpacing: 1,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '₹${posState.billTotals.payable.toStringAsFixed(2)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.monoBold.copyWith(fontSize: 20, color: AppColors.primary),
                        ),
                        Text(
                          '${items.length} items · ${posState.totalUnits.toStringAsFixed(0)} units',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AppButton(
                    text: 'Proceed to Pay',
                    icon: const Icon(Icons.arrow_forward, size: 16, color: Colors.white),
                    variant: AppButtonVariant.primary,
                    onPressed: widget.onProceedToPay,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
