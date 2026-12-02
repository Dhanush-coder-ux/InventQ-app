/// Normalizes the multiple envelope shapes returned by Hyperlocal microservices
/// (`{ data: ... }`, `{ datas: ... }`, `{ data: { datas: ... } }`, `{ data: { items: ... } }`,
/// or raw lists/maps).
class ApiResponseParser {
  ApiResponseParser._();

  static List<Map<String, dynamic>> extractList(dynamic response) {
    dynamic candidate = response;
    if (candidate is Map) {
      candidate = candidate['data'] ??
          candidate['datas'] ??
          candidate['purchases'] ??
          candidate['orders'] ??
          candidate['items'] ??
          candidate['results'] ??
          candidate;
      if (candidate is Map) {
        candidate = candidate['datas'] ??
            candidate['purchases'] ??
            candidate['orders'] ??
            candidate['items'] ??
            candidate['data'] ??
            candidate['results'];
      }
    }

    if (candidate is! List) return const [];
    return candidate
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  static Map<String, dynamic>? extractMap(dynamic response) {
    if (response == null) return null;
    dynamic candidate = response;
    if (candidate is Map) {
      if (candidate.containsKey('data') && candidate['data'] is Map) {
        candidate = candidate['data'];
      } else if (candidate.containsKey('datas') && candidate['datas'] is Map) {
        candidate = candidate['datas'];
      } else if (candidate.containsKey('data') &&
          candidate['data'] is List &&
          (candidate['data'] as List).isNotEmpty) {
        candidate = (candidate['data'] as List).first;
      }
    } else if (candidate is List && candidate.isNotEmpty) {
      candidate = candidate.first;
    }

    if (candidate is Map<String, dynamic>) return candidate;
    if (candidate is Map) return Map<String, dynamic>.from(candidate);
    return null;
  }

  static String? extractMessage(dynamic response) {
    if (response is! Map) return null;
    final detail = response['detail'];
    if (detail is Map) {
      final msg = detail['msg'] ?? detail['description'] ?? detail['message'];
      if (msg != null && msg.toString().trim().isNotEmpty) {
        return msg.toString().trim();
      }
    }
    final direct = response['message'] ?? response['msg'];
    return (direct != null && direct.toString().trim().isNotEmpty)
        ? direct.toString().trim()
        : null;
  }
}
