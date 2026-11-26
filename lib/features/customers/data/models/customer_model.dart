import 'custom_field.dart';

/// Consistently normalizes optional text fields (email, phone, GST, notes)
/// so empty or whitespace-only values are always stored as `null`.
String? normalizeOptionalString(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

class CustomerAddress {
  final String fullAddress;
  final String city;
  final String state;
  final String country;
  final String zipcode;

  const CustomerAddress({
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

  CustomerAddress copyWith({
    String? fullAddress,
    String? city,
    String? state,
    String? country,
    String? zipcode,
  }) {
    return CustomerAddress(
      fullAddress: fullAddress ?? this.fullAddress,
      city: city ?? this.city,
      state: state ?? this.state,
      country: country ?? this.country,
      zipcode: zipcode ?? this.zipcode,
    );
  }

  factory CustomerAddress.fromJson(Map<String, dynamic> json) {
    return CustomerAddress(
      fullAddress: (json['full_address'] ?? json['fullAddress'] ?? json['line1'] ?? '') as String,
      city: (json['city'] ?? '') as String,
      state: (json['state'] ?? '') as String,
      country: (json['country'] ?? 'India') as String,
      zipcode: (json['zipcode'] ?? json['zip_code'] ?? json['postalCode'] ?? '') as String,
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

class CreditInfo {
  final bool enabled;
  final double limit;
  final String terms;
  final String? notes;

  const CreditInfo({
    this.enabled = false,
    this.limit = 0.0,
    this.terms = '7_DAYS',
    this.notes,
  });

  CreditInfo copyWith({
    bool? enabled,
    double? limit,
    String? terms,
    String? notes,
  }) {
    return CreditInfo(
      enabled: enabled ?? this.enabled,
      limit: limit ?? this.limit,
      terms: terms ?? this.terms,
      notes: notes ?? this.notes,
    );
  }

  factory CreditInfo.fromJson(Map<String, dynamic> json) {
    final limit = (json['limit'] as num?)?.toDouble() ?? 0.0;
    return CreditInfo(
      enabled: json['enabled'] as bool? ?? limit > 0,
      limit: limit,
      terms: (json['terms'] as String?)?.isNotEmpty == true ? json['terms'] as String : '7_DAYS',
      notes: normalizeOptionalString(json['notes'] as String?),
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'limit': limit,
        'terms': terms,
        if (notes != null) 'notes': notes,
      };
}

/// Full Customer & Account model for Milestone 6, supporting GST, full address,
/// normalized contact fields, credit management, and dynamic custom fields.
class CustomerModel {
  final String id;
  final String uiId;
  final String name;
  final String? email;
  final String? phone;
  final String? company;
  final String customerType;
  final String? gstNumber;
  final CustomerAddress address;
  final CreditInfo creditInfo;
  final double outstanding;
  final double totalSpent;
  final bool isActive;
  final bool isWalkIn;
  final String? notes;
  final DateTime? createdAt;
  final List<CustomFieldValue> customFields;

  CustomerModel({
    required this.id,
    this.uiId = '',
    required this.name,
    String? email,
    String? phone,
    String? company,
    this.customerType = 'Normal',
    String? gstNumber,
    this.address = const CustomerAddress(),
    this.creditInfo = const CreditInfo(),
    this.outstanding = 0.0,
    this.totalSpent = 0.0,
    this.isActive = true,
    this.isWalkIn = false,
    String? notes,
    this.createdAt,
    this.customFields = const [],
  })  : email = normalizeOptionalString(email),
        phone = normalizeOptionalString(phone),
        company = normalizeOptionalString(company),
        gstNumber = normalizeOptionalString(gstNumber),
        notes = normalizeOptionalString(notes);

  factory CustomerModel.walkIn() => CustomerModel(
        id: 'walk-in',
        uiId: 'CUST-000',
        name: 'Walk-in Customer',
        isWalkIn: true,
      );

  bool get hasOutstanding => outstanding > 0.005;

  double get availableCredit {
    if (!creditInfo.enabled && creditInfo.limit <= 0) return 0.0;
    return (creditInfo.limit - outstanding).clamp(0.0, double.infinity);
  }

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'CU';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String get displayContact => phone ?? email ?? 'No contact';

  CustomerModel copyWith({
    String? id,
    String? uiId,
    String? name,
    String? email,
    bool clearEmail = false,
    String? phone,
    bool clearPhone = false,
    String? company,
    bool clearCompany = false,
    String? customerType,
    String? gstNumber,
    bool clearGstNumber = false,
    CustomerAddress? address,
    CreditInfo? creditInfo,
    double? outstanding,
    double? totalSpent,
    bool? isActive,
    bool? isWalkIn,
    String? notes,
    bool clearNotes = false,
    DateTime? createdAt,
    List<CustomFieldValue>? customFields,
  }) {
    return CustomerModel(
      id: id ?? this.id,
      uiId: uiId ?? this.uiId,
      name: name ?? this.name,
      email: clearEmail ? null : (email ?? this.email),
      phone: clearPhone ? null : (phone ?? this.phone),
      company: clearCompany ? null : (company ?? this.company),
      customerType: customerType ?? this.customerType,
      gstNumber: clearGstNumber ? null : (gstNumber ?? this.gstNumber),
      address: address ?? this.address,
      creditInfo: creditInfo ?? this.creditInfo,
      outstanding: outstanding ?? this.outstanding,
      totalSpent: totalSpent ?? this.totalSpent,
      isActive: isActive ?? this.isActive,
      isWalkIn: isWalkIn ?? this.isWalkIn,
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt ?? this.createdAt,
      customFields: customFields ?? this.customFields,
    );
  }

  factory CustomerModel.fromJson(Map<String, dynamic> json) {
    final contactInfos = json['contact_infos'] as Map<String, dynamic>?;
    final locationInfos = json['location_infos'] as Map<String, dynamic>?;
    final creditInfos = json['credit_infos'] as Map<String, dynamic>?;
    final outstandingInfos = json['outstanding_infos'] as Map<String, dynamic>?;
    final datas = json['datas'] as Map<String, dynamic>?;

    final rawAddress = json['address'] ?? locationInfos ?? datas?['address'];
    final parsedAddress = rawAddress is Map<String, dynamic>
        ? CustomerAddress.fromJson(rawAddress)
        : CustomerAddress(fullAddress: rawAddress is String ? rawAddress : '');

    final rawCredit = json['creditInfo'] ?? creditInfos;
    final parsedCredit = rawCredit is Map<String, dynamic>
        ? CreditInfo.fromJson(rawCredit)
        : CreditInfo(
            enabled: (json['can_have_credit'] as bool?) ??
                ((json['credit_limit'] as num?)?.toDouble() ?? 0.0) > 0,
            limit: (json['credit_limit'] as num?)?.toDouble() ?? 0.0,
          );

    return CustomerModel(
      id: json['id'] as String? ?? '',
      uiId: (json['ui_id'] ?? json['uiId'] ?? json['customer_ui_id'] ?? '') as String,
      name: (json['name'] ?? json['customer_name'] ?? 'Customer') as String,
      email: (contactInfos?['email'] ?? json['email']) as String?,
      phone: (contactInfos?['mobile_number'] ?? json['mobile_number'] ?? json['phone']) as String?,
      company: (datas?['company'] ?? json['company']) as String?,
      customerType: (datas?['customer_type'] ?? json['customer_type'] ?? json['customerType'] ?? 'Normal') as String,
      gstNumber: (datas?['gst_number'] ?? json['gst_number'] ?? json['gstNumber']) as String?,
      address: parsedAddress,
      creditInfo: parsedCredit,
      outstanding: ((outstandingInfos?['amount'] ?? json['outstanding'] ?? datas?['outstanding_balance']) as num?)?.toDouble() ?? 0.0,
      totalSpent: ((json['total_spent'] ?? json['totalSpent']) as num?)?.toDouble() ?? 0.0,
      isActive: (json['is_active'] ?? json['isActive']) as bool? ?? true,
      isWalkIn: (json['is_walk_in'] ?? json['isWalkIn']) as bool? ?? false,
      notes: (creditInfos?['notes'] ?? datas?['additional_notes'] ?? json['notes']) as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : (json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null),
      customFields: ((json['customFields'] ?? json['custom_fields']) as List<dynamic>?)
              ?.map((e) => CustomFieldValue.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'ui_id': uiId,
        'name': name,
        'email': email,
        'phone': phone,
        'company': company,
        'customer_type': customerType,
        'gst_number': gstNumber,
        'address': address.toJson(),
        'credit_infos': creditInfo.toJson(),
        'can_have_credit': creditInfo.enabled,
        'outstanding': outstanding,
        'total_spent': totalSpent,
        'is_active': isActive,
        'is_walk_in': isWalkIn,
        'notes': notes,
        'created_at': createdAt?.toIso8601String(),
        'custom_fields': customFields.map((e) => e.toJson()).toList(),
      };
}
