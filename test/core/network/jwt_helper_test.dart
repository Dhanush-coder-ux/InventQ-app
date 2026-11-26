import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/jwt_helper.dart';

String buildTestJwt(Map<String, dynamic> payload) {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'RS256', 'typ': 'JWT'})));
  final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  return '$header.$body.signature';
}

void main() {
  group('JwtHelper', () {
    test('extracts user, shop, role, and version claims accurately', () {
      final token = buildTestJwt({
        'sub': 'usr_123',
        'email': 'owner@inventq.in',
        'entity_name': 'Rajesh Store',
        'role': 'OWNER',
        'shop_id': 'shop_001',
        'version': '2',
        'exp': 2000000000,
      });

      expect(JwtHelper.extractUserId(token), 'usr_123');
      expect(JwtHelper.extractEmail(token), 'owner@inventq.in');
      expect(JwtHelper.extractName(token), 'Rajesh Store');
      expect(JwtHelper.extractRole(token), 'OWNER');
      expect(JwtHelper.extractShopId(token), 'shop_001');
      expect(JwtHelper.extractVersion(token), '2');
    });

    test('ignores placeholder shop_id == "string" and falls back name to email prefix', () {
      final token = buildTestJwt({
        'user_id': 'usr_456',
        'email': 'biller@inventq.in',
        'shop_id': 'string',
        'exp': 2000000000,
      });

      expect(JwtHelper.extractUserId(token), 'usr_456');
      expect(JwtHelper.extractShopId(token), isNull);
      expect(JwtHelper.extractName(token), 'biller');
    });

    test('enforces 30-second expiry safety margin', () {
      final now = DateTime.utc(2026, 11, 26, 10, 0, 0);
      final expWithin20s = (now.millisecondsSinceEpoch ~/ 1000) + 20;
      final expAfter120s = (now.millisecondsSinceEpoch ~/ 1000) + 120;

      final expiringToken = buildTestJwt({'sub': 'u1', 'exp': expWithin20s});
      final validToken = buildTestJwt({'sub': 'u1', 'exp': expAfter120s});

      expect(JwtHelper.isExpired(expiringToken, now: now), isTrue);
      expect(JwtHelper.isExpired(validToken, now: now), isFalse);
      expect(JwtHelper.isExpired('not.a.jwt', now: now), isTrue);
    });
  });
}
