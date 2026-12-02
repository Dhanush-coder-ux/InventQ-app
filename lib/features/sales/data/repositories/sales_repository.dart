import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../models/return_request_model.dart';
import '../models/sale_record_model.dart';
import '../models/sales_filter_model.dart';
import 'api_sales_repository.dart';
import 'mock_sales_repository.dart';

abstract class ISalesRepository {
  Future<List<SaleRecordModel>> getSales({
    SalesFilterModel? filters,
    int limit = 200,
  });
  Future<SaleRecordModel?> getSaleById(String id);
  Future<Map<String, dynamic>> getSalesKpis();
  Future<SaleRecordModel> processReturn(ReturnRequestModel request);
}

final salesRepositoryProvider = Provider<ISalesRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockSalesRepositoryProvider);
  }
  return ApiSalesRepository(
    apiClient: ref.watch(apiClientProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});
