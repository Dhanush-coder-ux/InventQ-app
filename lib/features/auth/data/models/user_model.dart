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
    this.role = 'owner',
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final email = json['email']?.toString() ?? '';
    final resolvedName = _firstNonEmpty([
          json['name'],
          json['entity_name'],
          json['user_name'],
          email.contains('@') ? email.split('@').first : null,
        ]) ??
        'Merchant';

    return UserModel(
      id: _firstNonEmpty([json['user_id'], json['id'], json['sub']]) ?? '',
      email: email,
      name: resolvedName,
      mobileNumber: _firstNonEmpty([
        json['mobile_number'],
        json['mobilenumber'],
        json['phone'],
      ]),
      role: _firstNonEmpty([json['role']]) ?? 'owner',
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
