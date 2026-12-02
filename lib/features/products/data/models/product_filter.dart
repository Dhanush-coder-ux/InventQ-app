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

  const ProductFilter({
    this.query = '',
    this.categoryId,
    this.stockStatus = StockFilterStatus.all,
    this.trackingType = TrackingFilterType.all,
    this.brand,
    this.sortBy = ProductSortBy.newest,
    this.activeOnly = false,
    this.excludeNonTracking = false,
  });

  bool get hasActiveFilters =>
      query.isNotEmpty ||
      categoryId != null ||
      stockStatus != StockFilterStatus.all ||
      trackingType != TrackingFilterType.all ||
      brand != null;

  int get activeFilterCount {
    int count = 0;
    if (categoryId != null) count++;
    if (stockStatus != StockFilterStatus.all) count++;
    if (trackingType != TrackingFilterType.all) count++;
    if (brand != null) count++;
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
    );
  }
}
