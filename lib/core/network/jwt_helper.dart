import 'dart:convert';

/// Decodes RS256/HS256 JWT payloads without external dependencies so the client
/// can check `exp` proactively and hydrate `user_id`, `role`, and `shop_id`.
class JwtHelper {
  JwtHelper._();

  /// Decodes the JWT payload JSON map, returning `null` for malformed tokens.
  static Map<String, dynamic>? decodePayload(String token) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split('.');
    if (parts.length != 3) return null;

    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final dynamic jsonValue = jsonDecode(decoded);
      if (jsonValue is Map<String, dynamic>) {
        return jsonValue;
      }
      if (jsonValue is Map) {
        return Map<String, dynamic>.from(jsonValue);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Checks whether [token] is expired or will expire within [safetyMargin].
  /// Matches React `tokenManager.ts` (default 30s safety buffer).
  static bool isExpired(
    String token, {
    Duration safetyMargin = const Duration(seconds: 30),
    DateTime? now,
  }) {
    final payload = decodePayload(token);
    if (payload == null) return true;
    final exp = payload['exp'];
    if (exp == null) return true;

    final int? expSeconds = exp is int
        ? exp
        : (exp is num ? exp.toInt() : int.tryParse(exp.toString()));
    if (expSeconds == null) return true;

    final currentMs = (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final expiryWithMarginMs = (expSeconds * 1000) - safetyMargin.inMilliseconds;
    return currentMs >= expiryWithMarginMs;
  }

  static String? extractUserId(String token) {
    final payload = decodePayload(token);
    if (payload == null) return null;
    return _nonEmptyString(payload['user_id']) ?? _nonEmptyString(payload['sub']);
  }

  static String? extractShopId(String token) {
    final shopId = _nonEmptyString(decodePayload(token)?['shop_id']);
    return shopId == 'string' ? null : shopId;
  }

  static String? extractEmail(String token) =>
      _nonEmptyString(decodePayload(token)?['email']);

  static String? extractName(String token) {
    final payload = decodePayload(token);
    if (payload == null) return null;
    final direct = _nonEmptyString(payload['entity_name']) ??
        _nonEmptyString(payload['name']) ??
        _nonEmptyString(payload['user_name']);
    if (direct != null) return direct;
    final email = _nonEmptyString(payload['email']);
    if (email != null && email.contains('@')) {
      return email.split('@').first;
    }
    return null;
  }

  static String? extractRole(String token) =>
      _nonEmptyString(decodePayload(token)?['role']);

  static String? extractVersion(String token) =>
      _nonEmptyString(decodePayload(token)?['version']);

  static String? _nonEmptyString(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }
}
