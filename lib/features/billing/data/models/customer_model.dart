class CustomerModel {
  final String id;
  final String uiId;
  final String name;
  final String phone;
  final String? email;
  final String? address;
  final double outstanding;
  final double creditLimit;
  final double totalSpent;
  final bool isWalkIn;

  const CustomerModel({
    required this.id,
    required this.name,
    required this.phone,
    this.uiId = '',
    this.email,
    this.address,
    this.outstanding = 0.0,
    this.creditLimit = 0.0,
    this.totalSpent = 0.0,
    this.isWalkIn = false,
  });

  /// Factory for standard walk-in customer
  factory CustomerModel.walkIn() => const CustomerModel(
    id: 'walk-in',
    uiId: 'CUST-000',
    name: 'Walk-in Customer',
    phone: '',
    isWalkIn: true,
  );

  /// Available credit amount
  double get availableCredit => (creditLimit - outstanding).clamp(0.0, double.infinity);

  CustomerModel copyWith({
    String? id,
    String? uiId,
    String? name,
    String? phone,
    String? email,
    String? address,
    double? outstanding,
    double? creditLimit,
    double? totalSpent,
    bool? isWalkIn,
  }) {
    return CustomerModel(
      id: id ?? this.id,
      uiId: uiId ?? this.uiId,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      address: address ?? this.address,
      outstanding: outstanding ?? this.outstanding,
      creditLimit: creditLimit ?? this.creditLimit,
      totalSpent: totalSpent ?? this.totalSpent,
      isWalkIn: isWalkIn ?? this.isWalkIn,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'ui_id': uiId,
    'name': name,
    'phone': phone,
    'email': email,
    'address': address,
    'outstanding': outstanding,
    'credit_limit': creditLimit,
    'total_spent': totalSpent,
    'is_walk_in': isWalkIn,
  };

  factory CustomerModel.fromJson(Map<String, dynamic> json) => CustomerModel(
    id: json['id'] as String? ?? '',
    uiId: (json['ui_id'] ?? json['customer_ui_id'] ?? '') as String,
    name: (json['name'] ?? json['customer_name'] ?? 'Walk-in Customer') as String,
    phone: (json['phone'] ?? json['mobile_number'] ?? json['contact_infos']?['mobile_number'] ?? '') as String,
    email: json['email'] as String?,
    address: json['address'] as String?,
    outstanding: (json['outstanding'] ?? json['outstanding_infos']?['amount'] as num?)?.toDouble() ?? 0.0,
    creditLimit: (json['credit_limit'] ?? json['credit_infos']?['limit'] as num?)?.toDouble() ?? 0.0,
    totalSpent: (json['total_spent'] as num?)?.toDouble() ?? 0.0,
    isWalkIn: json['is_walk_in'] as bool? ?? false,
  );
}
