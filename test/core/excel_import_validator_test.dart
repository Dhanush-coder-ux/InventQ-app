import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/utils/excel_import_validator.dart';
import 'package:mobile_app/core/widgets/excel_import_sheet.dart';
import 'package:mobile_app/features/products/data/models/product_filter.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';

class _EmptyProductRepo extends MockProductRepository {
  final List<ProductModel> items;
  _EmptyProductRepo(this.items);

  @override
  Future<List<ProductModel>> getProducts({ProductFilter? filter}) async =>
      items;
}

void main() {
  group('ExcelImportValidator (React excelImportSchemas parity)', () {
    test(
      'normalizes React human-readable Excel headers and preserves _rowIndex',
      () {
        final normalized = ExcelImportValidator.normalizeRows([
          {
            'Product Name': 'Basmati Rice',
            'Number of stocks': '12',
            'Buy Price': '450',
            'Sell Price': '520',
            'MRP': '600',
            'GST (%)': '5%',
            'Have Tracking (true/false)': 'true',
            'Category': 'Grocery',
            'Unit': 'Bag',
          },
        ], ImportSchemaEntity.inventory);

        expect(normalized.single['_rowIndex'], '2');
        expect(normalized.single['name'], 'Basmati Rice');
        expect(normalized.single['stocks'], '12');
        expect(normalized.single['buy_price'], '450');
        expect(normalized.single['sell_price'], '520');
        expect(normalized.single['mrp'], '600');
        expect(normalized.single['gst'], '5%');
        expect(normalized.single['have_tracking'], 'true');
        expect(normalized.single['category'], 'Grocery');
        expect(normalized.single['unit'], 'Bag');
      },
    );

    test(
      'validates required fields, negative prices, sell > MRP, and tracking rules',
      () {
        final errs = ExcelImportValidator.validateAllRows([
          {
            '_rowIndex': '2',
            'name': 'Kettle',
            'stocks': '',
            'buy_price': '0',
            'sell_price': '600',
            'mrp': '500',
            'have_tracking': 'true',
          },
          {
            '_rowIndex': '3',
            'name': 'Service Fee',
            'stocks': '',
            'buy_price': '100',
            'sell_price': '150',
            'have_tracking': 'false',
          },
        ], ImportSchemaEntity.inventory);

        expect(errs.length, 1);
        expect(errs.single.rowIndex, 2);
        expect(
          errs.single.errors['stocks'],
          '"Number of stocks" is required when stock tracking is enabled',
        );
        expect(
          errs.single.errors['buy_price'],
          '"Buy Price" must be greater than 0',
        );
        expect(
          errs.single.errors['sell_price'],
          'Selling price (600.0) cannot exceed MRP (500.0)',
        );
      },
    );

    test(
      'detects existing shop products and in-file duplicates including similar names',
      () {
        final errs = ExcelImportValidator.validateAllRows(
          [
            {
              '_rowIndex': '2',
              'name': 'Sony Headphones',
              'stocks': '5',
              'buy_price': '1000',
              'sell_price': '1200',
            },
            {
              '_rowIndex': '3',
              'name': 'Green Tea 250g',
              'stocks': '10',
              'buy_price': '100',
              'sell_price': '150',
            },
            {
              '_rowIndex': '4',
              'name': '250g Green Tea',
              'stocks': '8',
              'buy_price': '100',
              'sell_price': '150',
            },
          ],
          ImportSchemaEntity.inventory,
          existingProductNames: const ['Sony Headphone'],
        );

        expect(errs.length, 2);
        expect(errs[0].rowIndex, 2);
        expect(errs[0].errors['name'], contains('already exists in this shop'));
        expect(errs[1].rowIndex, 4);
        expect(errs[1].errors['name'], contains('Duplicate product'));
      },
    );

    test('parses backend partial bulk import error details accurately', () {
      final parsed = ExcelImportValidator.parseBulkPartialErrors({
        'detail': {
          'msg':
              'Batch processed (1 created, 2 failed: "Tea": already exists; "Oil": invalid price)',
        },
      });

      expect(parsed.byName['tea'], 'already exists');
      expect(parsed.byName['oil'], 'invalid price');
      expect(parsed.errorList.length, 2);
    });

    test(
      'detects unavailable automation import and formats direct bulk errors',
      () {
        expect(
          ExcelImportValidator.isAutomationUnavailable(
            const ApiException(
              message: 'All connection attempts failed',
              statusCode: 500,
            ),
          ),
          isTrue,
        );
        expect(
          ExcelImportValidator.isAutomationUnavailable(
            const ApiException(message: 'Bad request', statusCode: 400),
          ),
          isFalse,
        );
        final formatted = ExcelImportValidator.formatDirectBulkErrors(
          succeededCount: 1,
          errors: const [
            {'index': 1, 'name': 'gave_45', 'error': 'Duplicate product name'},
          ],
          rowNumbers: const [2, 5],
        );
        expect(
          formatted,
          'Imported 1 item(s), but 1 row(s) failed:\n• Row #5 (gave_45): Duplicate product name',
        );
      },
    );

    testWidgets(
      'ExcelImportSheet displays exact per-row error reasons and filters Errors Only',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              productRepositoryProvider.overrideWithValue(
                _EmptyProductRepo(const []),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: ExcelImportSheet(entityType: ImportEntityType.inventory),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Or Paste CSV Data'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Or Paste CSV Data'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byType(TextField).last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).last,
          'name,qty,buy_price,sell_price,mrp\n'
          'Valid Item,5,100,150,200\n'
          'Bad Price Item,5,100,300,200',
        );
        await tester.pumpAndSettle();

        expect(find.text('1 valid'), findsOneWidget);
        expect(find.text('1 errors'), findsOneWidget);
        expect(
          find.textContaining(
            'Selling price (300.0) cannot exceed MRP (200.0)',
          ),
          findsOneWidget,
        );

        // Trying to import with errors shows blocking banner and switches to Errors Only
        await tester.ensureVisible(find.text('Import 2 Row(s)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Import 2 Row(s)'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Fix or remove 1 row(s) with errors before importing.',
          ),
          findsOneWidget,
        );
        expect(find.text('Valid Item'), findsNothing);
        expect(find.text('Bad Price Item'), findsOneWidget);
      },
    );
  });
}
