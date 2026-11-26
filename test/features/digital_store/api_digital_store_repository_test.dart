import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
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
  ) =>
      handler(options);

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
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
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

void main() {
  group('ApiDigitalStoreRepository & DigitalStoreDtoMapper', () {
    test('getStoreProfile aggregates shop, hours, delivery, and followers', () async {
      final repo = _buildRepo((req) async {
        if (req.path == '/shops/by/shop_1') {
          return _json({
            'data': {
              'id': 'shop_1',
              'name': 'Sharma Digital Mart',
              'tagline': 'Fresh daily needs',
              'description': 'Same day local delivery',
              'categories': ['Grocery', 'Dairy'],
              'visible_online': true,
              'address': {'full_address': '42 MG Road, Bengaluru'},
              'business_infos': {
                'gst_infos': {'registered': true, 'number': '29ABCDE1234F1Z5'},
              },
              'additional_infos': {
                'emails': ['store@sharma.in'],
                'mobile_numbers': ['9845011220'],
                'return_policy': {
                  'type': '7_days_return',
                  'details': '7 days return allowed',
                  'allow_returns': true,
                  'is_exchange_only': false,
                },
                'vacation_infos': {
                  'enabled': true,
                  'message': 'Back tomorrow',
                  'resume_date': '2026-03-01',
                },
              },
            },
          });
        }
        if (req.path == '/shops/shop_1/operating-hours') {
          return _json({
            'data': [
              {
                'id': 11,
                'day': 'MONDAY',
                'open_at': '09:30:00',
                'close_at': '21:00:00',
              },
            ],
          });
        }
        if (req.path == '/shops/shop_1/delivery') {
          return _json({
            'data': [
              {
                'id': 21,
                'type': 'PICKUP_ONLY',
                'enabled': true,
                'speed': '30 mins',
                'min_order_amount': 0,
              },
              {
                'id': 22,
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
          });
        }
        if (req.path == '/shops/followers/shop/shop_1') {
          return _json({
            'data': [{'id': 'f1'}, {'id': 'f2'}],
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
      final monday = profile.operatingHours.firstWhere((h) => h.day == WeekDay.monday);
      expect(monday.isOpen, isTrue);
      expect(monday.openTime, const TimeOfDay(hour: 9, minute: 30));
      expect(profile.deliveryConfig.maxRadiusKm, 12);
      expect(profile.deliveryConfig.baseCharge, 35);
    });

    test('updates shop details, return policy, vacation, operating hours, delivery & deletion', () async {
      final calls = <String>[];
      final repo = _buildRepo((req) async {
        calls.add('${req.method} ${req.path}');
        if (req.path == '/shops/by/shop_1') {
          return _json({
            'data': {
              'id': 'shop_1',
              'name': 'Sharma Mart',
              'address': {'city': 'Bengaluru'},
              'business_infos': {'type': 'RETAIL'},
              'additional_infos': {'website': 'https://sharma.in'},
            },
          });
        }
        if (req.path == '/shops/shop_1/operating-hours') {
          return _json({
            'data': [
              {
                'id': 11,
                'day': 'MONDAY',
                'open_at': '09:00:00',
                'close_at': '21:00:00',
              },
            ],
          });
        }
        if (req.path == '/shops/shop_1/delivery') {
          return _json({'data': []});
        }
        if (req.path == '/shops/followers/shop/shop_1') {
          return _json({'data': []});
        }
        return _json({'data': {'success': true}});
      });

      await repo.getStoreProfile();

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
      await repo.setStoreVisibility(false);
      await repo.updateReturnPolicy(
        StoreReturnPolicy.fromPreset(ReturnPolicyPreset.exchangeOnly),
      );
      await repo.updateVacationSettings(
        const VacationSettings(enabled: true, message: 'Holiday'),
      );
      await repo.applyHoursPreset(weekdaysOnly: true);
      await repo.updateDeliveryConfig(const StoreDeliveryConfig(maxRadiusKm: 8));
      await expectLater(
        repo.requestStoreDeletion('delete'),
        throwsA(isA<ArgumentError>()),
      );
      final delProfile = await repo.requestStoreDeletion('DELETE');

      expect(delProfile.deletionRequested, isTrue);
      expect(calls, contains('PUT /shops'));
      expect(calls, contains('PUT /shops/operating-hours/11'));
      expect(calls, contains('POST /shops/shop_1/operating-hours'));
      expect(calls, contains('POST /shops/shop_1/delivery'));
      expect(calls, contains('POST /shops/shop_1/request-deletion'));
    });

    test('announcements CRUD and customer reviews work against live routes', () async {
      final repo = _buildRepo((req) async {
        if (req.method == 'GET' && req.path == '/shops/shop_1/announcements') {
          return _json({
            'data': [
              {
                'id': 5,
                'type': 'OFFER',
                'message': 'Flat 10% off today',
                'call_to_action': 'Weekend Sale',
                'status': 'PUBLISHED',
                'created_at': '2026-02-18T10:00:00Z',
              },
            ],
          });
        }
        if (req.method == 'POST' && req.path == '/shops/shop_1/announcements') {
          return _json({
            'data': {
              'id': 6,
              'type': 'ANNOUNCEMENT',
              'message': 'Open till 10 PM',
              'call_to_action': 'Extended Hours',
              'status': 'PUBLISHED',
              'created_at': '2026-02-18T11:00:00Z',
            },
          });
        }
        if (req.method == 'PUT' && req.path == '/shops/shop_1/announcements') {
          return _json({
            'data': {
              'id': 6,
              'type': 'ANNOUNCEMENT',
              'message': 'Updated message',
              'status': 'PUBLISHED',
              'created_at': '2026-02-18T11:00:00Z',
            },
          });
        }
        if (req.method == 'GET' && req.path == '/digitalstore/shops/shop_1/reviews') {
          return _json({
            'data': [
              {
                'id': 'rev_1',
                'user_name': 'Neha',
                'rating': 5,
                'review_text': 'Quick delivery!',
                'created_at': '2026-02-18T09:00:00Z',
              },
            ],
          });
        }
        if (req.method == 'GET' &&
            req.path == '/digitalstore/shops/shop_1/reviews/summary') {
          return _json({
            'data': {
              'average_rating': 4.8,
              'review_count': 25,
              'star_counts': {'5': 20, '4': 5},
            },
          });
        }
        return _json({});
      });

      final created = await repo.createAnnouncement(
        title: 'Extended Hours',
        message: 'Open till 10 PM',
        type: StoreAnnouncementType.general,
        isPinned: true,
      );
      expect(created.id, '6');
      expect(created.isPinned, isTrue);

      final updated = await repo.updateAnnouncement(
        created.copyWith(message: 'Updated message'),
      );
      expect(updated.message, 'Updated message');

      final list = await repo.getAnnouncements();
      expect(list.first.type, StoreAnnouncementType.offer);

      final reviews = await repo.getReviews(exactStars: 5);
      expect(reviews.single.userName, 'Neha');

      final summary = await repo.getReviewSummary();
      expect(summary.averageRating, 4.8);
      expect(summary.reviewCount, 25);
    });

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
