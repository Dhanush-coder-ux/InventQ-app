class PosSessionModel {
  final String sessionId;
  final DateTime createdAt;
  final bool isActive;

  const PosSessionModel({
    required this.sessionId,
    required this.createdAt,
    this.isActive = true,
  });

  Map<String, dynamic> toJson() => {
    'session_id': sessionId,
    'created_at': createdAt.toIso8601String(),
    'is_active': isActive,
  };

  factory PosSessionModel.fromJson(Map<String, dynamic> json) => PosSessionModel(
    sessionId: json['session_id'] as String? ?? '',
    createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : DateTime.now(),
    isActive: json['is_active'] as bool? ?? true,
  );
}
