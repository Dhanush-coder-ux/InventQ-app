enum OrderPipelineTab {
  all,
  pending,
  accepted,
  outForDelivery,
  delivered,
  canceled,
  returnRequests;

  String get key {
    switch (this) {
      case OrderPipelineTab.all:
        return 'ALL';
      case OrderPipelineTab.pending:
        return 'PENDING';
      case OrderPipelineTab.accepted:
        return 'ACCEPTED';
      case OrderPipelineTab.outForDelivery:
        return 'OUT_FOR_DELIVERY';
      case OrderPipelineTab.delivered:
        return 'DELIVERED';
      case OrderPipelineTab.canceled:
        return 'CANCELED';
      case OrderPipelineTab.returnRequests:
        return 'RETURN_REQUESTS';
    }
  }

  String get label {
    switch (this) {
      case OrderPipelineTab.all:
        return 'All Orders';
      case OrderPipelineTab.pending:
        return 'Pending';
      case OrderPipelineTab.accepted:
        return 'Accepted';
      case OrderPipelineTab.outForDelivery:
        return 'Out For Delivery';
      case OrderPipelineTab.delivered:
        return 'Delivered';
      case OrderPipelineTab.canceled:
        return 'Canceled';
      case OrderPipelineTab.returnRequests:
        return 'Return Requests';
    }
  }
}

class OrderFilterModel {
  final OrderPipelineTab tab;
  final String searchQuery;
  final DateTime? fromDate;
  final DateTime? toDate;
  final String? datePresetLabel;

  const OrderFilterModel({
    this.tab = OrderPipelineTab.all,
    this.searchQuery = '',
    this.fromDate,
    this.toDate,
    this.datePresetLabel,
  });

  bool get hasDateFilter => fromDate != null || toDate != null;

  bool get hasActiveFilters =>
      tab != OrderPipelineTab.all ||
      searchQuery.trim().isNotEmpty ||
      hasDateFilter;

  OrderFilterModel copyWith({
    OrderPipelineTab? tab,
    String? searchQuery,
    DateTime? fromDate,
    DateTime? toDate,
    String? datePresetLabel,
    bool clearDates = false,
  }) {
    return OrderFilterModel(
      tab: tab ?? this.tab,
      searchQuery: searchQuery ?? this.searchQuery,
      fromDate: clearDates ? null : (fromDate ?? this.fromDate),
      toDate: clearDates ? null : (toDate ?? this.toDate),
      datePresetLabel:
          clearDates ? null : (datePresetLabel ?? this.datePresetLabel),
    );
  }
}

class ReturnRequestFilterModel {
  final String statusFilter; // 'ALL', 'PENDING', 'ACCEPTED', 'REJECTED'
  final String searchQuery;
  final DateTime? fromDate;
  final DateTime? toDate;
  final String? datePresetLabel;

  const ReturnRequestFilterModel({
    this.statusFilter = 'ALL',
    this.searchQuery = '',
    this.fromDate,
    this.toDate,
    this.datePresetLabel,
  });

  bool get hasDateFilter => fromDate != null || toDate != null;

  bool get hasActiveFilters =>
      statusFilter != 'ALL' || searchQuery.trim().isNotEmpty || hasDateFilter;

  ReturnRequestFilterModel copyWith({
    String? statusFilter,
    String? searchQuery,
    DateTime? fromDate,
    DateTime? toDate,
    String? datePresetLabel,
    bool clearDates = false,
  }) {
    return ReturnRequestFilterModel(
      statusFilter: statusFilter ?? this.statusFilter,
      searchQuery: searchQuery ?? this.searchQuery,
      fromDate: clearDates ? null : (fromDate ?? this.fromDate),
      toDate: clearDates ? null : (toDate ?? this.toDate),
      datePresetLabel:
          clearDates ? null : (datePresetLabel ?? this.datePresetLabel),
    );
  }
}
