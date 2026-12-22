enum StockFilterStatus { all, inStock, lowStock, outOfStock }

enum TrackingFilterType { all, simple, variants, batch, serial }

enum ProductSortBy {
  nameAsc,
  nameDesc,
  stockLowHigh,
  stockHighLow,
  priceLowHigh,
  priceHighLow,
  newest
}

class ProductFilter {
  final String query;
  final String? categoryId;
  final StockFilterStatus stockStatus;
  final TrackingFilterType trackingType;
  final String? brand;
  final ProductSortBy sortBy;
  final bool activeOnly;
  final bool excludeNonTracking;
  final bool inactiveOnly;
  final bool untrackedOnly;

  const ProductFilter({
    this.query = '',
    this.categoryId,
    this.stockStatus = StockFilterStatus.all,
    this.trackingType = TrackingFilterType.all,
    this.brand,
    this.sortBy = ProductSortBy.newest,
    this.activeOnly = false,
    this.excludeNonTracking = false,
    this.inactiveOnly = false,
    this.untrackedOnly = false,
  });

  bool get hasActiveFilters =>
      query.isNotEmpty ||
      categoryId != null ||
      stockStatus != StockFilterStatus.all ||
      trackingType != TrackingFilterType.all ||
      brand != null ||
      activeOnly ||
      excludeNonTracking || inactiveOnly || untrackedOnly;

  int get activeFilterCount {
    int count = 0;
    if (categoryId != null) count++;
    if (stockStatus != StockFilterStatus.all) count++;
    if (trackingType != TrackingFilterType.all) count++;
    if (brand != null) count++;
    if (activeOnly) count++;
    if (excludeNonTracking) count++;
    if (inactiveOnly) count++;
    if (untrackedOnly) count++;
    return count;
  }

  ProductFilter copyWith({
    String? query,
    String? categoryId,
    bool clearCategory = false,
    StockFilterStatus? stockStatus,
    TrackingFilterType? trackingType,
    String? brand,
    bool clearBrand = false,
    ProductSortBy? sortBy,
    bool? activeOnly,
    bool? excludeNonTracking,
    bool? inactiveOnly,
    bool? untrackedOnly,
  }) {
    return ProductFilter(
      query: query ?? this.query,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      stockStatus: stockStatus ?? this.stockStatus,
      trackingType: trackingType ?? this.trackingType,
      brand: clearBrand ? null : (brand ?? this.brand),
      sortBy: sortBy ?? this.sortBy,
      activeOnly: activeOnly ?? this.activeOnly,
      excludeNonTracking: excludeNonTracking ?? this.excludeNonTracking,
      inactiveOnly: inactiveOnly ?? this.inactiveOnly,
      untrackedOnly: untrackedOnly ?? this.untrackedOnly,
    );
  }
}
