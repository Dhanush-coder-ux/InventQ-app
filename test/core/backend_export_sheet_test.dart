import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/widgets/backend_export_sheet.dart';

void main() {
  group('BackendExportSheet.cellValueForExport (stock_movement parity)', () {
    test(
      'maps flat stockmovement-service _serialize JSON to all 12 export fields',
      () {
        final row = <String, dynamic>{
          'id': 'mov-uuid-1',
          'ui_id': 'STK-17',
          'product_id': 'prod-1',
          'product_name': 'Simple Kg Item',
          'source_type': 'PURCHASE',
          'source_id': 'pur-2',
          'before_qty': 10.0,
          'change_qty': 5.0,
          'after_qty': 15.0,
          'reason': 'Received against PUR-2',
          'created_at': '2026-12-30T10:15:00Z',
        };

        expect(BackendExportSheet.cellValueForExport(row, 'ui_id'), 'STK-17');
        expect(
          BackendExportSheet.cellValueForExport(row, 'product_name'),
          'Simple Kg Item',
        );
        expect(
          BackendExportSheet.cellValueForExport(row, 'product_id'),
          'prod-1',
        );
        expect(
          BackendExportSheet.cellValueForExport(row, 'movement_type'),
          'PURCHASE',
        );
        expect(
          BackendExportSheet.cellValueForExport(row, 'reason'),
          'Received against PUR-2',
        );
        expect(
          BackendExportSheet.cellValueForExport(row, 'quantity_change'),
          '5.0',
        );
        expect(
          BackendExportSheet.cellValueForExport(row, 'before_qty'),
          '10.0',
        );
        expect(BackendExportSheet.cellValueForExport(row, 'after_qty'), '15.0');
        expect(
          BackendExportSheet.cellValueForExport(row, 'reference_type'),
          'PURCHASE',
        );
        expect(
          BackendExportSheet.cellValueForExport(row, 'reference_id'),
          'pur-2',
        );
        expect(
          BackendExportSheet.cellValueForExport(row, 'notes'),
          'Received against PUR-2',
        );
        expect(
          BackendExportSheet.cellValueForExport(row, 'created_at'),
          '2026-12-30T10:15:00Z',
        );
      },
    );

    test('maps nested projection JSON to all 12 export fields', () {
      final row = <String, dynamic>{
        'ui_id': 'STK-18',
        'product': {'id': 'prod-2', 'name': 'Batch Item'},
        'source': {'type': 'SALE', 'reference': 'ORD-1'},
        'movement': {
          'before_quantity': 20.0,
          'change_quantity': -2.0,
          'after_quantity': 18.0,
          'reason': 'Order ORD-1 checkout',
          'created_at': '2026-12-30T11:00:00Z',
        },
      };

      expect(BackendExportSheet.cellValueForExport(row, 'ui_id'), 'STK-18');
      expect(
        BackendExportSheet.cellValueForExport(row, 'product_name'),
        'Batch Item',
      );
      expect(
        BackendExportSheet.cellValueForExport(row, 'product_id'),
        'prod-2',
      );
      expect(
        BackendExportSheet.cellValueForExport(row, 'movement_type'),
        'SALE',
      );
      expect(
        BackendExportSheet.cellValueForExport(row, 'reason'),
        'Order ORD-1 checkout',
      );
      expect(
        BackendExportSheet.cellValueForExport(row, 'quantity_change'),
        '-2.0',
      );
      expect(BackendExportSheet.cellValueForExport(row, 'before_qty'), '20.0');
      expect(BackendExportSheet.cellValueForExport(row, 'after_qty'), '18.0');
      expect(
        BackendExportSheet.cellValueForExport(row, 'reference_type'),
        'SALE',
      );
      expect(
        BackendExportSheet.cellValueForExport(row, 'reference_id'),
        'ORD-1',
      );
      expect(
        BackendExportSheet.cellValueForExport(row, 'notes'),
        'Order ORD-1 checkout',
      );
      expect(
        BackendExportSheet.cellValueForExport(row, 'created_at'),
        '2026-12-30T11:00:00Z',
      );
    });
  });
}
