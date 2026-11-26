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
import '../../../products/presentation/widgets/barcode_scanner_sheet.dart';
import 'pos_cart_item_card.dart';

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

  Future<void> _handleBarcodeScan() async {
    final barcode = await BarcodeScannerSheet.show(context);
    if (barcode != null && barcode.isNotEmpty && mounted) {
      final repo = ref.read(billingRepositoryProvider);
      final item = await repo.getProductByBarcode(barcode);
      if (!mounted) return;
      if (item != null) {
        ref.read(posControllerProvider.notifier).addItem(item);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added ${item.name} to cart')),
        );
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
                return ListTile(
                  dense: true,
                  title: Text(prod.name, style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold)),
                  subtitle: Text('SKU: ${prod.code} · In Stock: ${prod.maxStock?.toStringAsFixed(0) ?? "∞"}', style: AppTypography.caption),
                  trailing: Text('₹${prod.price.toStringAsFixed(2)}', style: AppTypography.monoBold),
                  onTap: () {
                    posNotifier.addItem(prod);
                    setState(() {
                      _searchResults = [];
                      _searchController.clear();
                    });
                  },
                );
              },
            ),
          ),

        // Cart Items List
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Column(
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
                      Text('Cart is Empty', style: AppTypography.h3),
                      const SizedBox(height: 6),
                      Text(
                        'Scan a barcode or search products to begin billing',
                        style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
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
                  Column(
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
                        style: AppTypography.monoBold.copyWith(fontSize: 20, color: AppColors.primary),
                      ),
                      Text(
                        '${items.length} items · ${posState.totalUnits.toStringAsFixed(0)} units',
                        style: AppTypography.caption.copyWith(fontSize: 10),
                      ),
                    ],
                  ),
                  const Spacer(),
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
