import '../../../customers/data/models/custom_field.dart';
import '../../../customers/data/models/customer_model.dart' show normalizeOptionalString;

enum SupplierType {
  vendor,
  manufacturer,
  distributor,
  serviceProvider;

  String get label {
    switch (this) {
      case SupplierType.vendor:
        return 'Vendor';
      case SupplierType.manufacturer:
        return 'Manufacturer';
      case SupplierType.distributor:
        return 'Distributor';
      case SupplierType.serviceProvider:
        return 'Service Provider';
    }
  }

  static SupplierType fromString(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'manufacturer':
        return SupplierType.manufacturer;
      case 'distributor':
        return SupplierType.distributor;
      case 'service provider':
      case 'service_provider':
      case 'serviceprovider':
        return SupplierType.serviceProvider;
      default:
        return SupplierType.vendor;
    }
  }
}

enum SupplierStatusFilter {
  all,
  outstanding,
  cleared;

  String get label {
    switch (this) {
      case SupplierStatusFilter.all:
        return 'All';
      case SupplierStatusFilter.outstanding:
        return 'Outstanding';
      case SupplierStatusFilter.cleared:
        return 'Cleared';
    }
  }
}

class SupplierAddress {
  final String fullAddress;
  final String city;
  final String state;
  final String country;
  final String zipcode;

  const SupplierAddress({
    this.fullAddress = '',
    this.city = '',
    this.state = '',
    this.country = 'India',
    this.zipcode = '',
  });

  bool get isEmpty =>
      fullAddress.trim().isEmpty &&
      city.trim().isEmpty &&
      state.trim().isEmpty &&
      zipcode.trim().isEmpty;

  String get formatted {
    final parts = [
      if (fullAddress.trim().isNotEmpty) fullAddress.trim(),
      if (city.trim().isNotEmpty) city.trim(),
      if (state.trim().isNotEmpty) state.trim(),
      if (zipcode.trim().isNotEmpty) zipcode.trim(),
      if (country.trim().isNotEmpty && !isEmpty) country.trim(),
    ];
    return parts.join(', ');
  }

  String get shortLocation {
    final parts = [
      if (city.trim().isNotEmpty) city.trim(),
      if (state.trim().isNotEmpty) state.trim(),
    ];
    return parts.join(', ');
  }

  SupplierAddress copyWith({
    String? fullAddress,
    String? city,
    String? state,
    String? country,
    String? zipcode,
  }) {
    return SupplierAddress(
      fullAddress: fullAddress ?? this.fullAddress,
      city: city ?? this.city,
      state: state ?? this.state,
      country: country ?? this.country,
      zipcode: zipcode ?? this.zipcode,
    );
  }

  factory SupplierAddress.fromJson(Map<String, dynamic> json) {
    return SupplierAddress(
      fullAddress: (json['full_address'] ?? json['fullAddress'] ?? '') as String,
      city: (json['city'] ?? '') as String,
      state: (json['state'] ?? '') as String,
      country: (json['country'] ?? 'India') as String,
      zipcode: (json['zipcode'] ?? json['zip_code'] ?? '') as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'full_address': fullAddress.trim(),
        'city': city.trim(),
        'state': state.trim(),
        'country': country.trim().isEmpty ? 'India' : country.trim(),
        'zipcode': zipcode.trim(),
      };
}

class SupplierContactPerson {
  final String name;
  final String? designation;
  final String? email;
  final String? mobileNumber;

  SupplierContactPerson({
    required String name,
    String? designation,
    String? email,
    String? mobileNumber,
  })  : name = name.trim(),
        designation = normalizeOptionalString(designation),
        email = normalizeOptionalString(email),
        mobileNumber = normalizeOptionalString(mobileNumber);

  bool get isEmpty => name.trim().isEmpty;

  SupplierContactPerson copyWith({
    String? name,
    String? designation,
    String? email,
    String? mobileNumber,
  }) {
    return SupplierContactPerson(
      name: name ?? this.name,
      designation: designation ?? this.designation,
      email: email ?? this.email,
      mobileNumber: mobileNumber ?? this.mobileNumber,
    );
  }

  factory SupplierContactPerson.fromJson(Map<String, dynamic> json) {
    return SupplierContactPerson(
      name: (json['name'] ?? json['contact_name'] ?? '') as String,
      designation: json['designation'] as String?,
      email: json['email'] as String?,
      mobileNumber: (json['mobile_number'] ?? json['contact_mobile']) as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        if (designation != null) 'designation': designation,
        if (email != null) 'email': email,
        if (mobileNumber != null) 'mobile_number': mobileNumber,
      };
}

/// Complete Supplier model matching React `SupplierRecord` & `SupplierForm`.
class SupplierModel {
  final String id;
  final String uiId;
  final String name;
  final String phone;
  final String? email;
  final String? gstNumber;
  final SupplierType type;
  final SupplierAddress address;
  final SupplierContactPerson? contactPerson;
  final String? internalNotes;
  final double outstanding;
  final int totalPurchasesCount;
  final double totalPurchasedAmount;
  final double totalPaidAmount;
  final bool isActive;
  final List<CustomFieldValue> customFields;
  final DateTime createdAt;
  final DateTime updatedAt;

  SupplierModel({
    required this.id,
    this.uiId = '',
    required String name,
    required String phone,
    String? email,
    String? gstNumber,
    this.type = SupplierType.vendor,
    this.address = const SupplierAddress(),
    SupplierContactPerson? contactPerson,
    String? internalNotes,
    this.outstanding = 0.0,
    this.totalPurchasesCount = 0,
    this.totalPurchasedAmount = 0.0,
    this.totalPaidAmount = 0.0,
    this.isActive = true,
    this.customFields = const [],
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : name = name.trim(),
        phone = phone.trim(),
        email = normalizeOptionalString(email),
        gstNumber = _normalizeGst(gstNumber),
        contactPerson = (contactPerson == null || contactPerson.isEmpty) ? null : contactPerson,
        internalNotes = normalizeOptionalString(internalNotes),
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  static String? _normalizeGst(String? raw) {
    final clean = normalizeOptionalString(raw);
    return clean?.toUpperCase();
  }

  bool get hasOutstanding => outstanding > 0.009;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'SU';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  SupplierModel copyWith({
    String? id,
    String? uiId,
    String? name,
    String? phone,
    String? email,
    bool clearEmail = false,
    String? gstNumber,
    bool clearGstNumber = false,
    SupplierType? type,
    SupplierAddress? address,
    SupplierContactPerson? contactPerson,
    bool clearContactPerson = false,
    String? internalNotes,
    bool clearInternalNotes = false,
    double? outstanding,
    int? totalPurchasesCount,
    double? totalPurchasedAmount,
    double? totalPaidAmount,
    bool? isActive,
    List<CustomFieldValue>? customFields,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SupplierModel(
      id: id ?? this.id,
      uiId: uiId ?? this.uiId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: clearEmail ? null : (email ?? this.email),
      gstNumber: clearGstNumber ? null : (gstNumber ?? this.gstNumber),
      type: type ?? this.type,
      address: address ?? this.address,
      contactPerson: clearContactPerson ? null : (contactPerson ?? this.contactPerson),
      internalNotes: clearInternalNotes ? null : (internalNotes ?? this.internalNotes),
      outstanding: outstanding ?? this.outstanding,
      totalPurchasesCount: totalPurchasesCount ?? this.totalPurchasesCount,
      totalPurchasedAmount: totalPurchasedAmount ?? this.totalPurchasedAmount,
      totalPaidAmount: totalPaidAmount ?? this.totalPaidAmount,
      isActive: isActive ?? this.isActive,
      customFields: customFields ?? this.customFields,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class SupplierFilterModel {
  final String searchQuery;
  final SupplierStatusFilter status;
  final SupplierType? type;
  final String? city;
  final String? state;
  final DateTime? fromDate;
  final DateTime? toDate;
  final bool? activeOnly;

  const SupplierFilterModel({
    this.searchQuery = '',
    this.status = SupplierStatusFilter.all,
    this.type,
    this.city,
    this.state,
    this.fromDate,
    this.toDate,
    this.activeOnly,
  });

  int get activeFilterCount {
    int count = 0;
    if (status != SupplierStatusFilter.all) count++;
    if (type != null) count++;
    if (city != null && city!.trim().isNotEmpty) count++;
    if (state != null && state!.trim().isNotEmpty) count++;
    if (fromDate != null) count++;
    if (toDate != null) count++;
    if (activeOnly != null) count++;
    return count;
  }

  SupplierFilterModel copyWith({
    String? searchQuery,
    SupplierStatusFilter? status,
    SupplierType? type,
    bool clearType = false,
    String? city,
    bool clearCity = false,
    String? state,
    bool clearState = false,
    DateTime? fromDate,
    bool clearFromDate = false,
    DateTime? toDate,
    bool clearToDate = false,
    bool? activeOnly,
    bool clearActiveOnly = false,
  }) {
    return SupplierFilterModel(
      searchQuery: searchQuery ?? this.searchQuery,
      status: status ?? this.status,
      type: clearType ? null : (type ?? this.type),
      city: clearCity ? null : (city ?? this.city),
      state: clearState ? null : (state ?? this.state),
      fromDate: clearFromDate ? null : (fromDate ?? this.fromDate),
      toDate: clearToDate ? null : (toDate ?? this.toDate),
      activeOnly: clearActiveOnly ? null : (activeOnly ?? this.activeOnly),
    );
  }
}
