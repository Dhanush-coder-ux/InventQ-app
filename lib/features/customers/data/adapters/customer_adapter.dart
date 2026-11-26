import '../../../billing/data/models/customer_model.dart' as billing;
import '../models/customer_model.dart';

/// Safe adapter bridging the full Milestone 6 [CustomerModel] with the legacy
/// [billing.CustomerModel] used by POS and Sales modules without breaking
/// existing POS/Sales contracts.
class CustomerAdapter {
  static billing.CustomerModel toBillingModel(CustomerModel customer) {
    return billing.CustomerModel(
      id: customer.id,
      uiId: customer.uiId,
      name: customer.name,
      phone: customer.phone ?? '',
      email: customer.email,
      address: customer.address.formatted.isEmpty ? null : customer.address.formatted,
      outstanding: customer.outstanding,
      creditLimit: customer.creditInfo.enabled ? customer.creditInfo.limit : 0.0,
      totalSpent: customer.totalSpent,
      isWalkIn: customer.isWalkIn,
    );
  }

  static CustomerModel fromBillingModel(billing.CustomerModel billingCustomer) {
    return CustomerModel(
      id: billingCustomer.id,
      uiId: billingCustomer.uiId,
      name: billingCustomer.name,
      phone: billingCustomer.phone,
      email: billingCustomer.email,
      address: CustomerAddress(fullAddress: billingCustomer.address ?? ''),
      creditInfo: CreditInfo(
        enabled: billingCustomer.creditLimit > 0,
        limit: billingCustomer.creditLimit,
      ),
      outstanding: billingCustomer.outstanding,
      totalSpent: billingCustomer.totalSpent,
      isWalkIn: billingCustomer.isWalkIn,
    );
  }
}
