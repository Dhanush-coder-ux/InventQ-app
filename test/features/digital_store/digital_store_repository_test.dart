import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/digital_store/data/models/digital_store_model.dart';
import 'package:mobile_app/features/digital_store/data/repositories/digital_store_repository.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';

void main() {
  late MockProductRepository productRepo;
  late MockDigitalStoreRepository storeRepo;

  setUp(() {
    productRepo = MockProductRepository();
    storeRepo = MockDigitalStoreRepository(productRepo);
  });

  group('StoreDeliveryConfig.calculateFee', () {
    const config = StoreDeliveryConfig(
      deliveryEnabled: true,
      pricingModel: DeliveryPricingModel.distanceTiered,
      baseCharge: 30,
      baseDistanceKm: 3,
      extraDistanceStepKm: 1,
      extraChargePerStep: 10,
      freeDeliveryThreshold: 500,
      maxRadiusKm: 10,
      minOrderAmount: 100,
    );

    test('calculates distance-tiered charges, free shipping threshold, and boundary blocks', () {
      // Below min order
      final tooSmall = config.calculateFee(orderTotal: 80, distanceKm: 2);
      expect(tooSmall.deliverable, isFalse);

      // Exceeds max radius
      final tooFar = config.calculateFee(orderTotal: 300, distanceKm: 12);
      expect(tooFar.deliverable, isFalse);

      // Within base 3 km -> base ₹30
      final withinBase = config.calculateFee(orderTotal: 250, distanceKm: 2.5);
      expect(withinBase.deliverable, isTrue);
      expect(withinBase.fee, 30);

      // 5.2 km -> 2.2 km extra -> ceil(2.2 / 1) = 3 steps -> ₹30 + 3*₹10 = ₹60
      final tiered = config.calculateFee(orderTotal: 250, distanceKm: 5.2);
      expect(tiered.deliverable, isTrue);
      expect(tiered.fee, 60);

      // Order >= ₹500 gets free delivery
      final free = config.calculateFee(orderTotal: 500, distanceKm: 8);
      expect(free.deliverable, isTrue);
      expect(free.fee, 0);
    });

    test('flat rate charges flat baseCharge regardless of distance within radius', () {
      final flat = config.copyWith(pricingModel: DeliveryPricingModel.flat, baseCharge: 45);
      final res = flat.calculateFee(orderTotal: 250, distanceKm: 9);
      expect(res.deliverable, isTrue);
      expect(res.fee, 45);
    });
  });

  group('MockDigitalStoreRepository Workflows', () {
    test('enforces 200-char announcement limit, pin priority, and status filtering', () async {
      await expectLater(
        storeRepo.createAnnouncement(
          message: 'a' * 201,
          type: StoreAnnouncementType.offer,
        ),
        throwsArgumentError,
      );

      final created = await storeRepo.createAnnouncement(
        title: 'Fresh Stock',
        message: 'New groceries just arrived today.',
        type: StoreAnnouncementType.general,
        isPinned: false,
      );
      expect(created.title, 'Fresh Stock');

      final published = await storeRepo.getAnnouncements(
        status: StoreAnnouncementStatus.published,
      );
      // Pinned ann_1 must remain first
      expect(published.first.isPinned, isTrue);
    });

    test('syncs product visibility directly with IProductRepository & saves overrides', () async {
      final initialProducts = await productRepo.getProducts();
      final target = initialProducts.first;
      final beforeVis = target.visibleOnline;

      await storeRepo.toggleProductOnlineVisibility(target.id);
      final updatedProduct = await productRepo.getProductById(target.id);
      expect(updatedProduct!.visibleOnline, !beforeVis);

      storeRepo.updateProductOverride(
        target.id,
        const ProductOnlineOverride(
          onlineSellingPrice: 999,
          returnPolicyOverride: ReturnPolicyPreset.noReturns,
        ),
      );
      final ov = storeRepo.getProductOverride(target.id);
      expect(ov.onlineSellingPrice, 999);
      expect(ov.returnPolicyOverride, ReturnPolicyPreset.noReturns);
    });

    test('applies weekday hours preset and enforces DELETE confirmation in Danger Zone', () async {
      final weekdays = await storeRepo.applyHoursPreset(weekdaysOnly: true);
      expect(weekdays.openDaysCount, 5);

      await expectLater(storeRepo.requestStoreDeletion('delete'), throwsArgumentError);
      final afterDelete = await storeRepo.requestStoreDeletion('DELETE');
      expect(afterDelete.deletionRequested, isTrue);
      expect(afterDelete.visibleOnline, isFalse);
    });
  });
}
