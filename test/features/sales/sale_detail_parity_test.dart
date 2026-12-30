import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/sales/data/mappers/order_dto_mapper.dart';

void main() {
  group('SaleDetailPage OrderDtoMapper calculation parity', () {
    test(
      'derives gstRate from gst_amount and final_inclusive when explicit rate is 0',
      () {
        final sale = OrderDtoMapper.fromBackendJson({
          'id': 'ord-1',
          'ui_id': 'ORD-001',
          'grand_total': 118,
          'items': [
            {
              'id': 'oi-1',
              'product_id': 'p-1',
              'name': 'Kettle',
              'qty': 1,
              'unit_price': 118,
              'final_inclusive': 118,
              'gst_percent': 0,
              'gst_amount': 18,
              'taxable_value': 100,
            },
          ],
        });

        expect(sale.items.single.taxableValue, 100.0);
        expect(sale.items.single.gstAmount, 18.0);
        expect(sale.items.single.gstRate, 15.0);
      },
    );

    test(
      'computes totalMrp and baseSubtotal from items instead of payable',
      () {
        final sale = OrderDtoMapper.fromBackendJson({
          'id': 'ord-2',
          'ui_id': 'ORD-002',
          'grand_total': 180,
          'subtotal_amount': 200,
          'items': [
            {
              'id': 'oi-2',
              'product_id': 'p-2',
              'name': 'Flask',
              'qty': 2,
              'unit_price': 100,
              'mrp': 125,
              'final_inclusive': 180,
              'gst_percent': 0,
            },
          ],
        });

        expect(sale.calculationInfos.baseSubtotal, 200.0);
        expect(sale.calculationInfos.totalMrp, 250.0);
      },
    );

    test('rounds line item taxableValue and gstAmount to 2 decimals', () {
      final sale = OrderDtoMapper.fromBackendJson({
        'id': 'ord-3',
        'ui_id': 'ORD-003',
        'grand_total': 100,
        'items': [
          {
            'id': 'oi-3',
            'product_id': 'p-3',
            'name': 'Bottle',
            'qty': 1,
            'unit_price': 100,
            'final_inclusive': 100,
            'gst_percent': 18,
          },
        ],
      });

      expect(sale.items.single.taxableValue, 84.75);
      expect(sale.items.single.gstAmount, 15.25);
    });
  });
}
