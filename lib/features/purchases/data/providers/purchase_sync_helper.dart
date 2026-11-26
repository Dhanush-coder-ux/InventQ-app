import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../inventory/data/providers/inventory_controller.dart';
import '../../../products/presentation/controllers/product_controller.dart';
import '../../../suppliers/data/providers/supplier_providers.dart';
import '../../data/providers/purchase_providers.dart';

/// Invalidates all cross-module providers affected by purchase, GRN,
/// supplier payment, return, or stock mutations.
void invalidatePurchaseAndSupplierProviders(
  WidgetRef ref, {
  String? supplierId,
  String? purchaseId,
  String? productId,
}) {
  ref.invalidate(suppliersListProvider);
  ref.invalidate(supplierDirectoryStatsProvider);
  ref.invalidate(supplierCustomFieldDefinitionsProvider);
  if (supplierId != null && supplierId.isNotEmpty) {
    ref.invalidate(supplierDetailProvider(supplierId));
    ref.invalidate(supplierLedgerProvider(supplierId));
    ref.invalidate(purchasesBySupplierProvider(supplierId));
  }

  ref.invalidate(purchaseListProvider);
  ref.invalidate(purchaseHistoryStatsProvider);
  ref.invalidate(purchaseOrderListProvider);
  ref.invalidate(grnStatsProvider);
  ref.invalidate(purchaseCustomFieldsProvider);
  ref.invalidate(purchaseDraftsProvider);
  if (purchaseId != null && purchaseId.isNotEmpty) {
    ref.invalidate(purchaseDetailProvider(purchaseId));
  }

  // Inventory & Products cross-module sync
  ref.invalidate(stockListProvider);
  ref.invalidate(stockMovementsProvider);
  ref.invalidate(inventorySummaryProvider);
  ref.invalidate(productsListProvider);
  if (productId != null && productId.isNotEmpty) {
    ref.invalidate(productDetailProvider(productId));
  }
}
