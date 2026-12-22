import 'sale_record_model.dart';

class SalesFilterModel {
  final String searchQuery;
  final String?
  origin; // 'OFFLINE', 'ONLINE', 'OFFLINE_SALES_RETURN', or null (All)
  final String? paymentMethod; // 'CASH', 'UPI', 'CARD', 'ON_CREDIT', or null
  final String? status; // 'Completed', 'Pending', 'Cancelled', or null
  final DateTime? fromDate;
  final DateTime? toDate;
  final bool returnsOnly;

  const SalesFilterModel({
    this.searchQuery = '',
    this.origin,
    this.paymentMethod,
    this.status,
    this.fromDate,
    this.toDate,
    this.returnsOnly = false,
  });

  bool get isReturnFilter =>
      returnsOnly || origin?.toUpperCase() == 'OFFLINE_SALES_RETURN';

  bool matchesTransaction(SaleRecordModel sale) {
    if (isReturnFilter && !sale.hasReturnActivity) return false;
    return switch (origin?.toUpperCase()) {
      'OFFLINE_SALES_RETURN' => sale.origin != 'ONLINE',
      'OFFLINE' => sale.origin == 'OFFLINE',
      'ONLINE' => sale.origin == 'ONLINE',
      _ => true,
    };
  }

  bool get hasActiveFilters =>
      searchQuery.isNotEmpty ||
      origin != null ||
      paymentMethod != null ||
      status != null ||
      fromDate != null ||
      toDate != null ||
      returnsOnly;

  SalesFilterModel copyWith({
    String? searchQuery,
    String? origin,
    String? paymentMethod,
    String? status,
    DateTime? fromDate,
    DateTime? toDate,
    bool clearOrigin = false,
    bool clearPaymentMethod = false,
    bool clearStatus = false,
    bool clearDates = false,
    bool? returnsOnly,
  }) {
    return SalesFilterModel(
      searchQuery: searchQuery ?? this.searchQuery,
      origin: clearOrigin ? null : (origin ?? this.origin),
      paymentMethod: clearPaymentMethod
          ? null
          : (paymentMethod ?? this.paymentMethod),
      status: clearStatus ? null : (status ?? this.status),
      fromDate: clearDates ? null : (fromDate ?? this.fromDate),
      toDate: clearDates ? null : (toDate ?? this.toDate),
      returnsOnly: returnsOnly ?? this.returnsOnly,
    );
  }
}
