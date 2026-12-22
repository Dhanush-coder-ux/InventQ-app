import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_response_parser.dart';
import 'package:mobile_app/core/storage/token_storage.dart';
import 'package:mobile_app/features/auth/data/models/auth_result_models.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/billing/data/repositories/billing_repository.dart';
import 'package:mobile_app/features/customers/data/repositories/customer_repository.dart';
import 'package:mobile_app/features/dashboard/data/providers/dashboard_provider.dart';
import 'package:mobile_app/features/digital_store/data/models/digital_store_model.dart';
import 'package:mobile_app/features/digital_store/data/providers/digital_store_providers.dart';
import 'package:mobile_app/features/digital_store/data/repositories/api_digital_store_repository.dart';
import 'package:mobile_app/features/employees/data/providers/employee_providers.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
import 'package:mobile_app/features/notifications/data/providers/notification_providers.dart';
import 'package:mobile_app/features/orders/data/repositories/order_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/purchases/data/repositories/purchase_repository.dart';
import 'package:mobile_app/features/sales/data/repositories/sales_repository.dart';
import 'package:mobile_app/features/settings/data/providers/settings_providers.dart';
import 'package:mobile_app/features/suppliers/data/repositories/supplier_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _expectLiveRepositories(ProviderContainer container) {
  final repositories = {
    'ApiAuthRepository': container.read(authRepositoryProvider),
    'ApiBillingRepository': container.read(billingRepositoryProvider),
    'ApiCustomerRepository': container.read(customerRepositoryProvider),
    'ApiDashboardRepository': container.read(dashboardRepositoryProvider),
    'ApiDigitalStoreRepository': container.read(digitalStoreRepositoryProvider),
    'ApiEmployeeRepository': container.read(employeeRepositoryProvider),
    'ApiInventoryRepository': container.read(inventoryRepositoryProvider),
    'ApiNotificationRepository': container.read(notificationRepositoryProvider),
    'ApiOrderRepository': container.read(orderRepositoryProvider),
    'ApiProductRepository': container.read(productRepositoryProvider),
    'ApiPurchaseRepository': container.read(purchaseRepositoryProvider),
    'ApiSalesRepository': container.read(salesRepositoryProvider),
    'ApiSettingsRepository': container.read(settingsRepositoryProvider),
    'ApiSupplierRepository': container.read(supplierRepositoryProvider),
  };
  for (final entry in repositories.entries) {
    expect(entry.value.runtimeType.toString(), entry.key);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('live configuration selects every HTTP repository', () {
    final container = ProviderContainer(
      overrides: [
        apiConfigProvider.overrideWithValue(
          const ApiConfig(
            environment: AppEnvironment.production,
            gatewayBaseUrl: 'https://gateway.inventq.in/api/v1',
            defaultDataMode: DataSourceMode.live,
          ),
        ),
        tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        activeShopIdProvider.overrideWithValue('provider-audit-shop'),
      ],
    );
    addTearDown(container.dispose);
    _expectLiveRepositories(container);
  });

  test(
    'M8 live auth, shop, master data, procurement and utilities',
    () async {
      final storage = MemoryTokenStorage();
      String? shopId;
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          activeShopIdProvider.overrideWith((ref) => shopId),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(appDataModeProvider), DataSourceMode.live);
      _expectLiveRepositories(container);
      final client = container.read(apiClientProvider);
      final auth = container.read(authRepositoryProvider);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final label = 'M8 Smoke $stamp';
      final email = 'm8-$stamp@example.invalid';
      final password = 'M8-Smoke-$stamp';
      Map<String, dynamic> dto(dynamic raw) =>
          ApiResponseParser.extractMap(raw)!;
      Future<Map<String, dynamic>> post(
        String path,
        Map<String, dynamic> body, {
        Map<String, dynamic>? query,
      }) async =>
          dto(await client.post(path, data: body, queryParameters: query));
      expect(dto(await client.get('/health'))['status'], 'ok');
      final authRules = await auth.getPlatformConfig();
      final signupOtp = authRules.requireSignupOtp
          ? (await auth.sendOtp(
              email: email,
              purpose: OtpPurpose.signUp,
            )).devOtp
          : null;
      if (authRules.requireSignupOtp) expect(signupOtp, isNotNull);
      final signup = await auth.signUp(
        email: email,
        password: password,
        otp: signupOtp,
        fullName: label,
      );
      final userId = signup.user!.id;
      await auth.signOut();
      expect(
        (await auth.signIn(email: email, password: password)).user!.id,
        userId,
      );
      expect((await auth.fetchMe()).user!.id, userId);
      final original = await storage.readSession();
      await storage.saveTokens(
        accessToken: 'm8-expired-fixture',
        refreshToken: original.refreshToken,
      );
      expect((await auth.fetchMe()).user!.id, userId);
      expect(
        (await storage.readSession()).accessToken,
        isNot('m8-expired-fixture'),
      );
      final shop = await auth.createShop(
        ShopModel(
          id: '',
          name: label,
          city: 'Bengaluru',
          categories: const ['grocery'],
          visibleOnline: false,
        ),
      );
      shopId = shop.id;
      container.invalidate(activeShopIdProvider);
      expect(
        (await auth.getUserShops()).any((row) => row.id == shop.id),
        isTrue,
      );
      final scope = {'shop_id': shop.id};
      await post('/sequences/init-shop', scope);
      await client.patch('/shops/${shop.id}', data: {'name': '$label updated'});
      expect(
        dto(await client.get('/shops/${shop.id}'))['name'],
        '$label updated',
      );
      final settings = container.read(settingsRepositoryProvider);
      expect(await settings.getIdPrefixes(), isNotEmpty);
      expect(await settings.getCategoryItems(), isNotEmpty);
      await client.put(
        '/shops/${shop.id}/digital-store',
        data: {'store_slug': 'm8-$stamp', 'store_name': label},
      );
      final storefront = await container
          .read(digitalStoreRepositoryProvider)
          .getStoreProfile();
      expect(storefront.shopId, shop.id);
      expect(storefront.name, '$label updated');
      final store =
          container.read(digitalStoreRepositoryProvider)
              as ApiDigitalStoreRepository;
      final announcement = await store.createAnnouncement(
        message: 'Disposable storefront integration audit',
        type: StoreAnnouncementType.offer,
      );
      expect(announcement.type, StoreAnnouncementType.offer);
      final media = await Directory.systemTemp.createTemp(
        'inventq-audit-media-',
      );
      addTearDown(() => media.delete(recursive: true));
      final image = File('${media.path}${Platform.pathSeparator}banner.png');
      await image.writeAsBytes(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR4nGPQqHCjKWIYtWDUglELRi0YtWDUglELRi0YtWDUglELhooFAFr2mC684vPVAAAAAElFTkSuQmCC',
        ),
      );
      await store.uploadAnnouncementImage(
        shopId: shop.id,
        announcementId: announcement.id,
        filePath: image.path,
      );
      final uploaded = (await store.getAnnouncements()).singleWhere(
        (row) => row.id == announcement.id,
      );
      expect(uploaded.imageUrl, isNotEmpty);
      final updated = await store.updateAnnouncement(
        uploaded.copyWith(
          type: StoreAnnouncementType.urgent,
          clearImageUrl: true,
        ),
      );
      expect(updated.type, StoreAnnouncementType.urgent);
      expect(updated.imageUrl, isNull);

      final supplier = await post('/suppliers', {
        ...scope,
        'name': label,
        'city': 'Bengaluru',
        'phone': '9000000008',
      });
      final customer = await post('/customers', {
        ...scope,
        'full_name': label,
        'city': 'Bengaluru',
        'email': 'buyer-$stamp@example.invalid',
      });
      final employee = await post('/employees', {
        ...scope,
        'full_name': label,
        'city': 'Bengaluru',
        'email': 'staff-$stamp@example.invalid',
        'phone': '9000000009',
      });
      expect(
        (await container.read(supplierRepositoryProvider).getSuppliers())
            .single
            .id,
        supplier['id'],
      );
      expect(
        (await container.read(customerRepositoryProvider).getCustomers())
            .single
            .id,
        customer['id'],
      );
      expect(
        (await container.read(employeeRepositoryProvider).getEmployees())
            .single
            .id,
        employee['id'],
      );

      final product = await post('/products', {
        ...scope,
        'name': label,
        'unit': 'pcs',
        'category': 'general',
        'sell_price': 100,
        'gst_percent': 0,
        'mrp': 100,
        'product_type': 'SIMPLE',
        'have_tracking': true,
      });
      final productId = product['id'] as String;
      await client.patch(
        '/products/$productId',
        queryParameters: scope,
        data: {'name': '$label product'},
      );
      final purchase = await post('/purchases', {
        ...scope,
        'supplier_id': supplier['id'],
        'invoice_no': 'M8-$stamp',
        'invoice_date': DateTime.now().toIso8601String().split('T').first,
        'items': [
          {
            'product_id': productId,
            'qty': 5,
            'buy_price': 40,
            'offline_sell_price': 100,
          },
        ],
      });
      await client.patch(
        '/purchases/${purchase['id']}',
        queryParameters: scope,
        data: {'note': 'M8 edited invoice'},
      );
      expect(
        (await container.read(purchaseRepositoryProvider).getPurchases())
            .single
            .id,
        purchase['id'],
      );
      expect(
        (await container
                .read(productRepositoryProvider)
                .getProductById(productId))
            ?.name,
        '$label product',
      );
      final inventory = container.read(inventoryRepositoryProvider);
      expect(await inventory.getStockItems(), isNotEmpty);
      Future<Object?> stockCount() async => dto(
        await client.get(
          '/inventory/product/$productId',
          queryParameters: scope,
        ),
      )['total_available_qty'];
      expect(await stockCount(), 5);
      await post('/stock-movements/adjust', {
        ...scope,
        'product_id': productId,
        'delta_qty': 1,
        'reason': 'M8 disposable stock check',
      });
      expect(await inventory.getStockMovements(), isNotEmpty);
      expect(await stockCount(), 6);

      final definition = await post('/custom-fields/definitions', {
        ...scope,
        'entity_type': 'product',
        'field_name': 'M8 Check',
        'data_type': 'TEXT',
      });
      final fieldKey = definition['field_key'] as String;
      await container
          .read(productRepositoryProvider)
          .upsertProductCustomFieldValues(productId, {fieldKey: 'verified'});
      final fields = dto(
        await client.get(
          '/custom-fields/values/product/$productId',
          queryParameters: scope,
        ),
      );
      expect((fields['values'] as Map)[fieldKey], 'verified');
      final audit = dto(await client.get('/activity-logs/shop/${shop.id}'));
      expect(audit['shop_id'], shop.id);
      await auth.signOut();
      expect((await storage.readSession()).hasTokens, isFalse);
      // ignore: avoid_print
      print(
        'M8 disposable shop ${shop.id}, purchase ${purchase['id']}, product $productId.',
      );
    },
    skip: !const bool.fromEnvironment('M8_LIVE_TEST'),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
