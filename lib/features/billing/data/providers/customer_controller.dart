import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_exception.dart';
import '../models/customer_model.dart';
import '../repositories/billing_repository.dart';

final customerSearchQueryProvider = StateProvider<String>((ref) => '');

final customerSearchResultsProvider = FutureProvider<List<CustomerModel>>((
  ref,
) async {
  final query = ref.watch(customerSearchQueryProvider);
  final repo = ref.watch(billingRepositoryProvider);
  return repo.searchCustomers(query);
});

class CustomerCreateState {
  final bool isLoading;
  final String? errorMessage;
  final CustomerModel? createdCustomer;

  const CustomerCreateState({
    this.isLoading = false,
    this.errorMessage,
    this.createdCustomer,
  });
}

class CustomerCreateController extends StateNotifier<CustomerCreateState> {
  final IBillingRepository _repo;

  CustomerCreateController(this._repo) : super(const CustomerCreateState());

  Future<CustomerModel?> createCustomer({
    required String name,
    required String phone,
    required String city,
    String? email,
    double creditLimit = 0.0,
  }) async {
    if (state.isLoading) return null;
    state = const CustomerCreateState(isLoading: true);
    try {
      final customer = await _repo.createCustomer(
        name: name,
        phone: phone,
        city: city,
        email: email,
        creditLimit: creditLimit,
      );
      if (!mounted) return customer;
      state = CustomerCreateState(isLoading: false, createdCustomer: customer);
      return customer;
    } catch (e) {
      if (!mounted) return null;
      state = CustomerCreateState(
        errorMessage: e is ApiException
            ? e.userMessage
            : 'Could not create the customer. Please try again.',
      );
      return null;
    }
  }
}

final customerCreateControllerProvider =
    StateNotifierProvider<CustomerCreateController, CustomerCreateState>((ref) {
      final repo = ref.watch(billingRepositoryProvider);
      return CustomerCreateController(repo);
    });
