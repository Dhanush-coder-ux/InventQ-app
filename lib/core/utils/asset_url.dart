import '../config/api_config.dart';

/// Normalizes uploaded asset URLs (product images, logos, banners) so internal
/// Docker/MinIO or localhost:9000 URLs resolve through the API Gateway asset
/// proxy (`/api/v1/utilities/upload/assets/{bucket}/{file}`), matching React's
/// `market-place/src/utils/assetUrl.ts`.
class AssetUrl {
  AssetUrl._();

  static bool _isPrivateOrLocalHost(String hostname) {
    final host = hostname.trim().toLowerCase();
    if (host.isEmpty) return true;
    if (host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '0.0.0.0' ||
        host == 'minio') {
      return true;
    }
    if (!host.contains('.')) return true;

    final parts = host.split('.');
    if (parts.length == 4 && parts.every((p) => int.tryParse(p) != null)) {
      final a = int.parse(parts[0]);
      final b = int.parse(parts[1]);
      if (a == 10 ||
          a == 127 ||
          (a == 172 && b >= 16 && b <= 31) ||
          (a == 192 && b == 168)) {
        return true;
      }
    }
    return false;
  }

  /// Resolves a raw asset URL against the active API Gateway base URL.
  static String resolve(String? rawUrl, {String? gatewayBaseUrl}) {
    if (rawUrl == null) return '';
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || trimmed == 'null' || trimmed == 'undefined') {
      return '';
    }
    if (trimmed.startsWith('data:') || trimmed.startsWith('blob:')) {
      return trimmed;
    }

    final gatewayBase = (gatewayBaseUrl ?? ApiConfig.fromEnvironment().gatewayBaseUrl)
        .replaceAll(RegExp(r'/+$'), '');

    if (trimmed.startsWith('/utilities/upload/assets/')) {
      return '$gatewayBase$trimmed';
    }
    if (trimmed.startsWith('/api/v1/utilities/upload/assets/')) {
      return '$gatewayBase${trimmed.substring(7)}';
    }
    if (trimmed.startsWith('/api/utilities/upload/assets/')) {
      return '$gatewayBase${trimmed.substring(4)}';
    }

    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || !parsed.hasScheme) {
      return trimmed;
    }

    final proxyIdx = parsed.path.indexOf('/utilities/upload/assets/');
    if (proxyIdx != -1) {
      return '$gatewayBase${parsed.path.substring(proxyIdx)}';
    }

    final isDirectMinioPort = parsed.port == 9000;
    final isLegacyAssetBucket = parsed.path.startsWith('/inventoryassets/');
    final shouldProxy =
        _isPrivateOrLocalHost(parsed.host) ||
        isDirectMinioPort ||
        (parsed.scheme == 'http' && isLegacyAssetBucket);

    if (shouldProxy) {
      final cleanPath = parsed.path.replaceFirst(RegExp(r'^/+'), '');
      if (cleanPath.isNotEmpty) {
        return '$gatewayBase/utilities/upload/assets/$cleanPath';
      }
    }

    return trimmed;
  }
}
