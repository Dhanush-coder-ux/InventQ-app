import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef ShopLocation = ({
  String address,
  String city,
  String state,
  String postcode,
  double latitude,
  double longitude,
});

final shopLocationSearchProvider =
    Provider<Future<List<ShopLocation>> Function(String)>((ref) {
      // Keep this client separate from the Gateway's authenticated HTTP client.
      final client = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
          headers: {
            'Accept': 'application/json',
            // Photon rejects the default Dart user agent. Browsers send their own.
            if (!kIsWeb) 'User-Agent': 'inventQ/1.0 (shop location search)',
          },
        ),
      );
      ref.onDispose(() => client.close(force: true));
      const endpoint = String.fromEnvironment(
        'SHOP_GEOCODER_URL',
        defaultValue: 'https://photon.komoot.io/api/',
      );
      return (query) async {
        final response = await client.get<Map<String, dynamic>>(
          endpoint,
          queryParameters: {'q': query, 'limit': 5, 'lang': 'en'},
        );
        final features = response.data?['features'];
        if (features is! List) {
          throw const FormatException('Invalid location results');
        }
        return [
          for (final feature in features.whereType<Map>())
            ?_readLocation(feature),
        ];
      };
    });

ShopLocation? _readLocation(Map feature) {
  final geometry = feature['geometry'];
  final properties = feature['properties'];
  if (geometry is! Map || properties is! Map) return null;
  final coordinates = geometry['coordinates'];
  if (coordinates is! List || coordinates.length < 2) return null;
  final longitude = coordinates.first;
  final latitude = coordinates[1];
  if (longitude is! num ||
      latitude is! num ||
      !longitude.isFinite ||
      !latitude.isFinite ||
      longitude.abs() > 180 ||
      latitude.abs() > 90) {
    return null;
  }

  String field(String key) => properties[key]?.toString().trim() ?? '';
  final city = [
    field('city'),
    field('town'),
    field('village'),
    field('county'),
  ].firstWhere((value) => value.isNotEmpty, orElse: () => '');
  final state = field('state');
  final postcode = field('postcode');
  final street = [
    field('housenumber'),
    field('street'),
  ].where((part) => part.isNotEmpty).join(' ');
  final address = {
    field('name'),
    street,
    field('district'),
    city,
    state,
    postcode,
    field('country'),
  }.where((part) => part.isNotEmpty).join(', ');
  if (address.isEmpty) return null;
  return (
    address: address,
    city: city,
    state: state,
    postcode: postcode,
    latitude: latitude.toDouble(),
    longitude: longitude.toDouble(),
  );
}
