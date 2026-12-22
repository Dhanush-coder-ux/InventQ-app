import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/digital_store/data/models/digital_store_model.dart';
import 'package:mobile_app/features/digital_store/data/providers/digital_store_providers.dart';
import 'package:mobile_app/features/digital_store/data/repositories/api_digital_store_repository.dart';
import 'package:mobile_app/features/digital_store/data/repositories/digital_store_repository.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  final _Handler handler;

  _FakeAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(dynamic body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ApiDigitalStoreRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  final client = ApiClient(dio);
  return ApiDigitalStoreRepository(
    apiClient: client,
    productRepository: ApiProductRepository(
      apiClient: client,
      shopIdGetter: () => 'shop_1',
    ),
    shopIdGetter: () => 'shop_1',
  );
}

Map<String, dynamic> _shopWithDigital({
  Map<String, dynamic> digitalStore = const {},
  Map<String, dynamic> extra = const {},
}) {
  return <String, dynamic>{
    'id': 'shop_1',
    'name': 'Sharma Digital Mart',
    'address': '42 MG Road, Bengaluru',
    'phone': '9845011220',
    'categories': ['Grocery', 'Dairy'],
    'has_digital_store': true,
    'is_gst_registered': true,
    'gst_number': '29ABCDE1234F1Z5',
    'profile_image_url': 'https://cdn.example/logo.png',
    'banner_image_url': 'https://cdn.example/banner.png',
    'digital_store': <String, dynamic>{
      'store_slug': 'sharma-digital-mart',
      'store_name': 'Sharma Digital Mart',
      ...digitalStore,
    },
    ...extra,
  };
}

void main() {
  group('ApiDigitalStoreRepository & DigitalStoreDtoMapper', () {
    test(
      'reads nested Gateway fields and preserves the storefront slug',
      () async {
        Map<String, dynamic>? storefrontPatch;
        final repo = _buildRepo((req) async {
          if (req.method == 'PUT' &&
              req.path == '/shops/shop_1/digital-store') {
            storefrontPatch = Map<String, dynamic>.from(req.data as Map);
            return _json({});
          }
          if (req.path == '/shops/shop_1/with-digital') {
            return _json({
              'id': 'shop_1',
              'basic_details': {'name': 'Physical Shop'},
              'location': {
                'coordinates': {'latitude': 12.97, 'longitude': 77.59},
              },
              'media': {
                'profile': {'url': 'https://cdn.example/logo.png'},
              },
              'business_settings': {
                'has_digital_store': true,
                'gst': {'is_registered': true, 'gst_number': '29ABCDE1234F1Z5'},
              },
              'digital_store': {
                'store_details': {
                  'name': 'Online Shop',
                  'slug': 'custom-public-slug',
                  'is_active': true,
                },
                'branding': {'tagline': 'Local delivery'},
                'vacation': {'is_enabled': true, 'resume_date': '2026-03-01'},
              },
            });
          }
          return _json({});
        });

        final profile = await repo.setStoreVisibility(false);
        expect(profile.name, 'Physical Shop');
        expect(profile.storeUrl, 'https://inventq.store/custom-public-slug');
        expect(profile.tagline, 'Local delivery');
        expect(profile.logoUrl, 'https://cdn.example/logo.png');
        expect(profile.gstNumber, '29ABCDE1234F1Z5');
        expect(profile.latitude, 12.97);
        expect(profile.vacation.resumeDate, '2026-03-01');
        expect(storefrontPatch, {
          'store_name': 'Online Shop',
          'store_slug': 'custom-public-slug',
          'is_active': false,
        });
      },
    );

    test(
      'getStoreProfile aggregates flat shop + digital store + followers',
      () async {
        final repo = _buildRepo((req) async {
          if (req.path == '/shops/shop_1/with-digital') {
            return _json(
              _shopWithDigital(
                digitalStore: <String, dynamic>{
                  'tagline': 'Fresh daily needs',
                  'description': 'Same day local delivery',
                  'is_active': true,
                  'working_hours': <String, dynamic>{
                    'mon': <String, dynamic>{
                      'open_time': '09:30',
                      'close_time': '21:00',
                      'is_closed': false,
                    },
                  },
                  'delivery_options': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'type': 'DELIVERY',
                      'enabled': true,
                      'pricing_model': 'DISTANCE_TIERED',
                      'delivery_charge': 35,
                      'base_distance': 3,
                      'extra_distance_step': 1,
                      'charge_per_km': 10,
                      'free_shipping_amount': 500,
                      'radius': 12,
                      'min_order_amount': 100,
                      'speed': 'Within 2 hours',
                      'delivery_by': 'INHOUSE',
                    },
                  ],
                  'return_policy': <String, dynamic>{
                    'type': '7_days_return',
                    'details': '7 days return allowed',
                    'allow_returns': true,
                    'is_exchange_only': false,
                  },
                  'vacation_mode': true,
                  'vacation_message': 'Back tomorrow',
                  'vacation_resume_date': '2026-03-01',
                },
              ),
            );
          }
          if (req.path == '/shops/shop_1/followers') {
            return _json(<String, dynamic>{
              'shop_id': 'shop_1',
              'follower_count': 2,
              'followers': <Map<String, dynamic>>[
                {'customer_id': 'c1', 'followed_at': '2026-01-01T00:00:00Z'},
                {'customer_id': 'c2'},
              ],
            });
          }
          return _json({});
        });

        final profile = await repo.getStoreProfile();
        expect(profile.name, 'Sharma Digital Mart');
        expect(profile.gstRegistered, isTrue);
        expect(profile.gstNumber, '29ABCDE1234F1Z5');
        expect(profile.followersCount, 2);
        expect(profile.returnPolicy.preset, ReturnPolicyPreset.sevenDaysReturn);
        expect(profile.vacation.enabled, isTrue);
        expect(profile.vacation.resumeDate, '2026-03-01');
        final monday = profile.operatingHours.firstWhere(
          (h) => h.day == WeekDay.monday,
        );
        expect(monday.isOpen, isTrue);
        expect(monday.openTime, const TimeOfDay(hour: 9, minute: 30));
        expect(profile.deliveryConfig.maxRadiusKm, 12);
        expect(profile.deliveryConfig.baseCharge, 35);
        expect(profile.logoUrl, 'https://cdn.example/logo.png');
      },
    );

    test(
      'writes flat shop PATCH + digital-store PUT and rejects deletion',
      () async {
        final calls = <String>[];
        Map<String, dynamic>? shopPatch;
        final digitalPuts = <Map<String, dynamic>>[];

        final repo = _buildRepo((req) async {
          calls.add('${req.method} ${req.path}');
          if (req.path == '/shops/shop_1/with-digital') {
            return _json(_shopWithDigital());
          }
          if (req.method == 'PATCH' && req.path == '/shops/shop_1') {
            shopPatch = Map<String, dynamic>.from(req.data as Map);
            return _json(_shopWithDigital());
          }
          if (req.method == 'PUT' &&
              req.path == '/shops/shop_1/digital-store') {
            digitalPuts.add(Map<String, dynamic>.from(req.data as Map));
            return _json(<String, dynamic>{
              'shop_id': 'shop_1',
              'store_slug': 'sharma-digital-mart',
              'store_name': 'Sharma Mart Plus',
            });
          }
          return _json({});
        });

        await repo.updateStoreDetails(
          name: 'Sharma Mart Plus',
          tagline: 'Trusted',
          description: 'Desc',
          address: 'Indiranagar',
          contactPhone: '9876543210',
          contactEmail: 'owner@sharma.in',
          gstRegistered: true,
          gstNumber: '29ABCDE1234F1Z5',
        );
        expect(shopPatch?['name'], 'Sharma Mart Plus');
        expect(shopPatch?['address'], 'Indiranagar');
        expect(shopPatch?['phone'], '9876543210');
        expect(shopPatch?['is_gst_registered'], isTrue);
        expect(shopPatch?['gst_number'], '29ABCDE1234F1Z5');

        await repo.setStoreVisibility(false);
        expect(digitalPuts.last['is_active'], isFalse);

        await repo.updateReturnPolicy(
          StoreReturnPolicy.fromPreset(ReturnPolicyPreset.exchangeOnly),
        );
        expect(
          (digitalPuts.last['return_policy'] as Map)['type'],
          'exchange_only',
        );

        await repo.updateVacationSettings(
          const VacationSettings(enabled: true, message: 'Holiday'),
        );
        expect(digitalPuts.last['vacation_mode'], isTrue);

        await repo.applyHoursPreset(weekdaysOnly: true);
        final hours = digitalPuts.last['working_hours'] as Map;
        expect(hours.keys, containsAll(['mon', 'sun']));
        expect((hours['sat'] as Map)['is_closed'], isTrue);
        expect((hours['mon'] as Map)['is_closed'], isFalse);

        await repo.updateDeliveryConfig(
          const StoreDeliveryConfig(maxRadiusKm: 8),
        );
        expect(digitalPuts.last['delivery_radius_km'], 8);
        expect(digitalPuts.last['delivery_options'], isA<List>());

        await expectLater(
          repo.requestStoreDeletion('delete'),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          repo.requestStoreDeletion('DELETE'),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'status', 501),
          ),
        );

        expect(calls, contains('PATCH /shops/shop_1'));
        expect(calls, contains('PUT /shops/shop_1/digital-store'));
        expect(calls, isNot(contains('PUT /shops')));
        expect(calls, isNot(contains('POST /shops/shop_1/request-deletion')));
      },
    );

    test(
      'announcements round-trip categories and image state, and read shop reviews',
      () async {
        final calls = <String>[];
        final repo = _buildRepo((req) async {
          calls.add('${req.method} ${req.path}');
          if (req.method == 'GET' &&
              req.path == '/shops/shop_1/announcements') {
            return _json(<String, dynamic>{
              'shop_id': 'shop_1',
              'count': 1,
              'announcements': <Map<String, dynamic>>[
                {
                  'id': '5',
                  'title': 'Weekend Sale',
                  'message': 'Flat 10% off today',
                  'category': 'OFFER',
                  'is_pinned': false,
                  'is_active': true,
                  'created_at': '2026-02-18T10:00:00Z',
                },
              ],
            });
          }
          if (req.method == 'POST' &&
              req.path == '/shops/shop_1/announcements') {
            expect(req.data['category'], 'MAINTENANCE');
            expect(req.data['image_url'], 'https://example.invalid/banner.png');
            return _json(<String, dynamic>{
              'id': '6',
              'title': 'Extended Hours',
              'message': 'Open till 10 PM',
              'category': 'MAINTENANCE',
              'image_url': 'https://example.invalid/banner.png',
              'is_pinned': true,
              'is_active': true,
              'created_at': '2026-02-18T11:00:00Z',
            });
          }
          if (req.method == 'PATCH' &&
              req.path == '/shops/shop_1/announcements/6') {
            expect(req.data['category'], 'URGENT');
            expect(req.data.containsKey('image_url'), true);
            expect(req.data['image_url'], isNull);
            return _json(<String, dynamic>{
              'id': '6',
              'title': 'Extended Hours',
              'message': 'Updated message',
              'category': 'URGENT',
              'is_pinned': true,
              'is_active': true,
              'created_at': '2026-02-18T11:00:00Z',
            });
          }
          if (req.method == 'GET' && req.path == '/shops/shop_1/reviews') {
            return _json(<String, dynamic>{
              'shop_id': 'shop_1',
              'reviews': <Map<String, dynamic>>[
                {
                  'id': 'rev_1',
                  'customer_name': 'Neha',
                  'rating': 5,
                  'comment': 'Quick delivery!',
                  'created_at': '2026-02-18T09:00:00Z',
                },
              ],
              'average_rating': 4.8,
              'review_count': 25,
              'star_counts': {'5': 20, '4': 5},
            });
          }
          return _json({});
        });

        final created = await repo.createAnnouncement(
          title: 'Extended Hours',
          message: 'Open till 10 PM',
          type: StoreAnnouncementType.maintenance,
          imageUrl: 'https://example.invalid/banner.png',
          isPinned: true,
        );
        expect(created.id, '6');
        expect(created.isPinned, isTrue);
        expect(created.type, StoreAnnouncementType.maintenance);

        final updated = await repo.updateAnnouncement(
          created.copyWith(
            message: 'Updated message',
            type: StoreAnnouncementType.urgent,
            clearImageUrl: true,
          ),
        );
        expect(updated.message, 'Updated message');
        expect(updated.type, StoreAnnouncementType.urgent);

        final list = await repo.getAnnouncements();
        expect(list.single.title, 'Weekend Sale');
        expect(list.single.type, StoreAnnouncementType.offer);

        final reviews = await repo.getReviews(exactStars: 5);
        expect(reviews.single.userName, 'Neha');

        final summary = await repo.getReviewSummary();
        expect(summary.averageRating, 4.8);
        expect(summary.reviewCount, 25);

        expect(calls, contains('POST /shops/shop_1/announcements'));
        expect(calls, contains('PATCH /shops/shop_1/announcements/6'));
        expect(
          calls,
          isNot(contains('GET /digitalstore/shops/shop_1/reviews')),
        );
      },
    );

    test('digitalStoreRepositoryProvider switches mock vs live', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(
        mockContainer.read(digitalStoreRepositoryProvider),
        isA<MockDigitalStoreRepository>(),
      );

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(
        liveContainer.read(digitalStoreRepositoryProvider),
        isA<ApiDigitalStoreRepository>(),
      );
    });
  });
}
