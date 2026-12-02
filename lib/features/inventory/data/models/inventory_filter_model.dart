import '../../utils/stock_calculator.dart';
import 'stock_movement_model.dart';

enum StockSortOption {
  stockHighToLow,
  stockLowToHigh,
  nameAZ,
  nameZA,
  priceHighToLow,
  priceLowToHigh,
  dateNewest,
}

enum MovementDirection {
  all,
  inbound,
  outbound,
}

class StockFilterModel {
  final String searchQuery;
  final String category;
  final StockStatusType? stockStatus;
  final String location;
  final bool hasVariantsOnly;
  final bool hasBatchesOnly;
  final bool hasSerialsOnly;
  final StockSortOption sortOption;

  const StockFilterModel({
    this.searchQuery = '',
    this.category = 'All',
    this.stockStatus,
    this.location = 'All Locations',
    this.hasVariantsOnly = false,
    this.hasBatchesOnly = false,
    this.hasSerialsOnly = false,
    this.sortOption = StockSortOption.stockLowToHigh,
  });

  bool get isFiltered =>
      searchQuery.isNotEmpty ||
      category != 'All' ||
      stockStatus != null ||
      location != 'All Locations' ||
      hasVariantsOnly ||
      hasBatchesOnly ||
      hasSerialsOnly;

  StockFilterModel copyWith({
    String? searchQuery,
    String? category,
    StockStatusType? stockStatus,
    bool clearStatus = false,
    String? location,
    bool? hasVariantsOnly,
    bool? hasBatchesOnly,
    bool? hasSerialsOnly,
    StockSortOption? sortOption,
  }) {
    return StockFilterModel(
      searchQuery: searchQuery ?? this.searchQuery,
      category: category ?? this.category,
      stockStatus: clearStatus ? null : (stockStatus ?? this.stockStatus),
      location: location ?? this.location,
      hasVariantsOnly: hasVariantsOnly ?? this.hasVariantsOnly,
      hasBatchesOnly: hasBatchesOnly ?? this.hasBatchesOnly,
      hasSerialsOnly: hasSerialsOnly ?? this.hasSerialsOnly,
      sortOption: sortOption ?? this.sortOption,
    );
  }
}

class MovementFilterModel {
  final String searchQuery;
  final MovementDirection direction;
  final MovementType? movementType;
  final String location;
  final DateTime? fromDate;
  final DateTime? toDate;

  const MovementFilterModel({
    this.searchQuery = '',
    this.direction = MovementDirection.all,
    this.movementType,
    this.location = 'All Locations',
    this.fromDate,
    this.toDate,
  });

  bool get isFiltered =>
      searchQuery.isNotEmpty ||
      direction != MovementDirection.all ||
      movementType != null ||
      location != 'All Locations' ||
      fromDate != null ||
      toDate != null;

  MovementFilterModel copyWith({
    String? searchQuery,
    MovementDirection? direction,
    MovementType? movementType,
    bool clearType = false,
    String? location,
    DateTime? fromDate,
    bool clearFromDate = false,
    DateTime? toDate,
    bool clearToDate = false,
  }) {
    return MovementFilterModel(
      searchQuery: searchQuery ?? this.searchQuery,
      direction: direction ?? this.direction,
      movementType: clearType ? null : (movementType ?? this.movementType),
      location: location ?? this.location,
      fromDate: clearFromDate ? null : (fromDate ?? this.fromDate),
      toDate: clearToDate ? null : (toDate ?? this.toDate),
    );
  }
}
