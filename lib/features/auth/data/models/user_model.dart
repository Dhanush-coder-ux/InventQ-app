class UserModel {
  final String id;
  final String email;
  final String name;
  final String? mobileNumber;
  final String role;

  const UserModel({
    required this.id,
    required this.email,
    required this.name,
    this.mobileNumber,
    this.role = 'SUPER_ADMIN',
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final email = json['email']?.toString() ?? '';
    final resolvedName = _firstNonEmpty([
          json['full_name'],
          json['name'],
          json['entity_name'],
          json['user_name'],
          email.contains('@') ? email.split('@').first : null,
        ]) ??
        'Merchant';

    return UserModel(
      id: _firstNonEmpty([json['id'], json['user_id'], json['sub']]) ?? '',
      email: email,
      name: resolvedName,
      mobileNumber: _firstNonEmpty([
        json['phone'],
        json['mobile_number'],
        json['mobilenumber'],
      ]),
      role: _firstNonEmpty([json['role']]) ?? 'SUPER_ADMIN',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'name': name,
    'mobile_number': mobileNumber,
    'role': role,
  };

  static String? _firstNonEmpty(List<dynamic> candidates) {
    for (final item in candidates) {
      if (item != null) {
        final s = item.toString().trim();
        if (s.isNotEmpty) return s;
      }
    }
    return null;
  }
}
