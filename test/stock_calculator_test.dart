import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/inventory/utils/stock_calculator.dart';

void main() {
  group('StockCalculator Tests', () {
    test('calculateDaysToExpiry calculates exact whole days based on midnight', () {
      final baseDate = DateTime(2026, 11, 25, 14, 30); // 25th Nov 2026

      // Same day expiry
      final todayExp = DateTime(2026, 11, 25, 23, 59);
      expect(StockCalculator.calculateDaysToExpiry(todayExp, baseDate), 0);

      // Future expiry (10 days ahead)
      final futureExp = DateTime(2026, 12, 5, 10, 0);
      expect(StockCalculator.calculateDaysToExpiry(futureExp, baseDate), 10);

      // Expired (5 days in past)
      final pastExp = DateTime(2026, 11, 20, 8, 0);
      expect(StockCalculator.calculateDaysToExpiry(pastExp, baseDate), -5);
    });

    test('getExpiryStatus correctly classifies batch urgency', () {
      final baseDate = DateTime(2026, 11, 25);

      // Depleted when quantity is 0
      final futureDate = DateTime(2026, 12, 1);
      expect(
        StockCalculator.getExpiryStatus(futureDate, 0, baseDate),
        ExpiryStatus.depleted,
      );

      // Expired when date has passed
      final pastDate = DateTime(2026, 11, 20);
      expect(
        StockCalculator.getExpiryStatus(pastDate, 15, baseDate),
        ExpiryStatus.expired,
      );

      // Expires today
      expect(
        StockCalculator.getExpiryStatus(baseDate, 15, baseDate),
        ExpiryStatus.expiresToday,
      );

      // Urgent when within 90 days
      final in30Days = DateTime(2026, 12, 25);
      expect(
        StockCalculator.getExpiryStatus(in30Days, 15, baseDate),
        ExpiryStatus.urgent,
      );

      // Normal when > 90 days
      final in180Days = DateTime(2027, 5, 25);
      expect(
        StockCalculator.getExpiryStatus(in180Days, 15, baseDate),
        ExpiryStatus.normal,
      );
    });

    test('formatLocation joins components cleanly', () {
      expect(
        StockCalculator.formatLocation(
          warehouse: 'Warehouse A',
          shelf: 'Shelf 3',
          bin: 'Bin 12',
        ),
        'Warehouse A / Shelf 3 / Bin 12',
      );

      expect(
        StockCalculator.formatLocation(
          warehouse: 'Cold Storage',
        ),
        'Cold Storage',
      );

      expect(
        StockCalculator.formatLocation(),
        'Store Front',
      );
    });
  });
}
