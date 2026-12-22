import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../customers/data/repositories/customer_repository.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../models/cart_item_model.dart';
import '../models/customer_model.dart';
import '../models/payment_split_model.dart';
import 'api_billing_repository.dart';
import 'mock_billing_repository.dart';

abstract class IBillingRepository {
  Future<String> initCartSession();
  Future<void> syncCartAdd({
    required String sessionId,
    required CartItemModel item,
  });
  Future<void> syncCartRemove({
    required String sessionId,
    required CartItemModel item,
  });
  Future<void> cancelCartSession(String sessionId);
  Future<List<CartItemModel>> searchProducts(String query);
  Future<CartItemModel?> getProductByBarcode(String barcode);
  Future<List<CustomerModel>> searchCustomers(String query);
  Future<CustomerModel> createCustomer({
    required String name,
    required String phone,
    required String city,
    String? email,
    double creditLimit = 0.0,
  });
  Future<SaleRecordModel> confirmOrder({
    required String sessionId,
    required List<CartItemModel> items,
    required BillTotals billTotals,
    required List<PaymentSplitModel> payments,
    CustomerModel? customer,
    String billingType = 'BILL',
    bool includeGst = true,
  });
}

final billingRepositoryProvider = Provider<IBillingRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockBillingRepositoryProvider);
  }
  return ApiBillingRepository(
    apiClient: ref.watch(apiClientProvider),
    productRepository: ref.watch(productRepositoryProvider),
    customerRepository: ref.watch(customerRepositoryProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});
