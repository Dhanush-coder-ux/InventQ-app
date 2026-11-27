// Phase 2 Receipt/Print regression tests:
// active shop rendering, shop-scoped persistence, honest print outcomes.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/billing/data/services/receipt_print_service.dart';
import 'package:mobile_app/features/billing/presentation/widgets/thermal_receipt_view.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/repositories/printer_settings_store.dart';

void main() {
  group('ShopPrintMetadata.resolve', () {
    test('uses ShopModel name and address when available', () {
      final meta = ShopPrintMetadata.resolve(
        shop: const ShopModel(
          id: 'shop1',
          name: 'Saravanas Stores',
          addressLine: '42 MG Road',
          city: 'Bangalore',
          state: 'Karnataka',
          zipCode: '560038',
          gstin: '29ABCDE1234F1Z5',
        ),
        gstConfig: GstConfigSettings(
          isGstRegistered: true,
          gstin: '29XYZZY9876G1H2',
          legalBusinessName: 'Fallback Business',
          stateName: 'Karnataka',
        ),
      );
      expect(meta.name, 'Saravanas Stores');
      expect(meta.address, contains('MG Road'));
      expect(meta.address, contains('Bangalore'));
      // Shop gstin overrides gstConfig gstin
      expect(meta.gstin, '29ABCDE1234F1Z5');
    });

    test('falls back to gstConfig name when shop name empty', () {
      final meta = ShopPrintMetadata.resolve(
        shop: const ShopModel(id: 'shop2', name: ''),
        gstConfig: GstConfigSettings(
          isGstRegistered: true,
          legalBusinessName: 'GST Business Name',
          gstin: '29FGHIJ5678K1L3',
          stateName: 'Tamil Nadu',
        ),
      );
      expect(meta.name, 'GST Business Name');
    });

    test('gstin is null when shop is not GST registered', () {
      final meta = ShopPrintMetadata.resolve(
        shop: const ShopModel(
          id: 'shop3',
          name: 'No GST Shop',
          gstin: '29ABCDE1234F1Z5',
        ),
        gstConfig: GstConfigSettings(
          isGstRegistered: false,
          gstin: '29ABCDE1234F1Z5',
          legalBusinessName: 'Exempt',
          stateName: 'Delhi',
        ),
      );
      expect(meta.gstin, isNull);
    });

    test('falls back to Store when both shop name and gstConfig name are empty', () {
      final meta = ShopPrintMetadata.resolve(
        shop: const ShopModel(id: 'shop4', name: '  '),
        gstConfig: GstConfigSettings(
          isGstRegistered: false,
          legalBusinessName: '',
          gstin: '',
          stateName: '',
        ),
      );
      expect(meta.name, 'Store');
    });
  });

  group('PrinterSettingsStore shop-scoped persistence', () {
    late PrinterSettingsStore store;

    setUp(() {
      store = PrinterSettingsStore();
    });

    test('keys include shop id', () {
      expect(PrinterSettingsStore.receiptTemplateKey('shop_A'),
          'inventq.receipt_template.v1_shop_A');
      expect(PrinterSettingsStore.printersListKey('shop_B'),
          'inventq.printers_list.v1_shop_B');
    });

    test('null/empty shopId uses default key', () {
      expect(PrinterSettingsStore.receiptTemplateKey(null),
          'inventq.receipt_template.v1_default');
      expect(PrinterSettingsStore.receiptTemplateKey(''),
          'inventq.receipt_template.v1_default');
    });

    test('save and load receipt template per shop', () async {
      const tplA = ReceiptTemplateConfig(
        showLogo: true,
        showGstin: false,
        headerNote: 'Shop A header',
      );
      const tplB = ReceiptTemplateConfig(
        showLogo: false,
        showGstin: true,
        footerNote: 'Shop B footer',
      );

      await store.saveReceiptTemplate('shop_A', tplA);
      await store.saveReceiptTemplate('shop_B', tplB);

      final loadedA = await store.loadReceiptTemplate('shop_A');
      final loadedB = await store.loadReceiptTemplate('shop_B');

      expect(loadedA, isNotNull);
      expect(loadedA!.showLogo, isTrue);
      expect(loadedA.showGstin, isFalse);
      expect(loadedA.headerNote, 'Shop A header');

      expect(loadedB, isNotNull);
      expect(loadedB!.showLogo, isFalse);
      expect(loadedB.showGstin, isTrue);
      expect(loadedB.footerNote, 'Shop B footer');
    });

    test('save and load printers per shop', () async {
      final printersA = [
        PrinterDeviceConfig(
          id: 'pr_1',
          name: 'Receipt Printer A',
          connectionType: PrinterConnectionType.network,
          addressOrIp: '192.168.1.100',
          port: 9100,
          role: PrinterRole.receipt,
          isDefault: true,
        ),
      ];
      final printersB = [
        PrinterDeviceConfig(
          id: 'pr_2',
          name: 'Invoice Printer B',
          connectionType: PrinterConnectionType.bluetooth,
          addressOrIp: 'BT:00:11:22',
          role: PrinterRole.receipt,
        ),
      ];

      await store.savePrinters('shop_A', printersA);
      await store.savePrinters('shop_B', printersB);

      final loadedA = await store.loadPrinters('shop_A');
      final loadedB = await store.loadPrinters('shop_B');

      expect(loadedA, hasLength(1));
      expect(loadedA!.first.name, 'Receipt Printer A');
      expect(loadedA.first.isDefault, isTrue);

      expect(loadedB, hasLength(1));
      expect(loadedB!.first.name, 'Invoice Printer B');
      expect(loadedB.first.connectionType, PrinterConnectionType.bluetooth);
    });
  });

  group('ReceiptPrintService', () {
    test('buildDiagnosticSampleSale creates valid SaleRecordModel', () {
      final sale = ReceiptPrintService.buildDiagnosticSampleSale();
      expect(sale.id, 'test-print');
      expect(sale.items, hasLength(1));
      expect(sale.items.first.name, 'Printer Connection Test');
      expect(sale.calculationInfos.payable, 100.0);
      expect(sale.paymentInfos, {'CASH': 100.0});
    });

    test('buildSalePdfBytes generates non-empty bytes', () async {
      final service = ReceiptPrintService();
      final sale = ReceiptPrintService.buildDiagnosticSampleSale();
      final shopInfo = const ShopPrintMetadata(
        name: 'Test Shop',
        address: 'Test Address',
        gstin: '29TESTGSTIN1Z5',
      );
      final bytes = await service.buildSalePdfBytes(
        sale: sale,
        shopInfo: shopInfo,
      );
      expect(bytes, isNotEmpty);
      // PDF starts with %PDF
      expect(bytes[0], 0x25); // %
      expect(bytes[1], 0x50); // P
      expect(bytes[2], 0x44); // D
      expect(bytes[3], 0x46); // F
    });

    test('buildEscPosBytes includes shop name and no hardcoded fake strings', () {
      final service = ReceiptPrintService();
      final sale = ReceiptPrintService.buildDiagnosticSampleSale();
      final shopInfo = const ShopPrintMetadata(
        name: 'My Real Shop',
        address: 'Real Address Here',
        gstin: '29REALGSTIN0Z5',
      );
      final bytes = service.buildEscPosBytes(
        sale: sale,
        shopInfo: shopInfo,
      );
      final text = String.fromCharCodes(bytes);
      expect(text, contains('My Real Shop'));
      expect(text, contains('Real Address Here'));
      expect(text, contains('29REALGSTIN0Z5'));
      // Must NOT contain any hardcoded fake strings
      expect(text, isNot(contains('inventQ RETAIL')));
      expect(text, isNot(contains('inventQ Store')));
      expect(text, isNot(contains('Koramangala')));
      expect(text, isNot(contains('Indiranagar')));
      expect(text, isNot(contains('29ABCDE1234F1Z5')));
      expect(text, isNot(contains('SHARMA RETAIL')));
    });
  });

  group('PrintOutcome honesty & transports', () {
    test('all outcome values are defined', () {
      expect(PrintOutcome.values, containsAll([
        PrintOutcome.successEscPos,
        PrintOutcome.successSystemPrint,
        PrintOutcome.sharedPdf,
        PrintOutcome.cancelled,
        PrintOutcome.unsupportedTransport,
        PrintOutcome.failed,
      ]));
    });

    test('Bluetooth and USB report unsupportedTransport instead of faking success', () async {
      final service = ReceiptPrintService();
      final sale = ReceiptPrintService.buildDiagnosticSampleSale();
      const shopInfo = ShopPrintMetadata(
        name: 'Saravanas Supermart',
        address: '78 Anna Salai, Chennai',
        gstin: '33SARAV1234A1Z9',
      );

      for (final type in [
        PrinterConnectionType.bluetooth,
        PrinterConnectionType.usb,
      ]) {
        final res = await service.printSale(
          sale: sale,
          shopInfo: shopInfo,
          printer: PrinterDeviceConfig(
            id: 'pr_${type.name}',
            name: 'Device ${type.name}',
            connectionType: type,
            addressOrIp: '00:11:22:33',
          ),
        );
        expect(res.success, isFalse);
        expect(res.outcome, PrintOutcome.unsupportedTransport);
      }
    });

    test('LAN ESC/POS streams receipt bytes over TCP socket', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final received = <int>[];
      final done = server.first.then((socket) async {
        await for (final chunk in socket) {
          received.addAll(chunk);
        }
      });

      final service = ReceiptPrintService();
      final sale = ReceiptPrintService.buildDiagnosticSampleSale();
      const shopInfo = ShopPrintMetadata(
        name: 'Saravanas Supermart',
        address: '78 Anna Salai, Chennai',
        gstin: '33SARAV1234A1Z9',
      );
      final res = await service.printSale(
        sale: sale,
        shopInfo: shopInfo,
        printer: PrinterDeviceConfig(
          id: 'lan_1',
          name: 'LAN Counter Printer',
          connectionType: PrinterConnectionType.network,
          addressOrIp: InternetAddress.loopbackIPv4.address,
          port: server.port,
        ),
      );
      await done;

      expect(res.success, isTrue);
      expect(res.outcome, PrintOutcome.successEscPos);
      final decoded = String.fromCharCodes(received);
      expect(decoded, contains('Saravanas Supermart'));
      expect(decoded, contains('Printer Connection Test'));
    });

    testWidgets('ThermalReceiptView renders active shop metadata with zero hardcoded fake strings', (tester) async {
      final sale = ReceiptPrintService.buildDiagnosticSampleSale();
      const activeShop = ShopModel(
        id: 'shop_chennai',
        name: 'Saravanas Supermart',
        addressLine: '78 Anna Salai',
        city: 'Chennai',
        gstin: '33SARAV1234A1Z9',
      );
      final gst = GstConfigSettings(
        isGstRegistered: true,
        gstin: '33SARAV1234A1Z9',
        legalBusinessName: 'Saravanas Supermart',
        stateName: 'Tamil Nadu',
      );
      const tpl = ReceiptTemplateConfig(
        showLogo: true,
        showGstin: true,
        footerNote: 'Custom Shop Footer!',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ThermalReceiptView(
                  sale: sale,
                  shop: activeShop,
                  gstConfig: gst,
                  template: tpl,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SARAVANAS SUPERMART'), findsOneWidget);
      expect(find.text('78 Anna Salai, Chennai'), findsOneWidget);
      expect(find.text('GSTIN: 33SARAV1234A1Z9'), findsOneWidget);
      expect(find.text('Custom Shop Footer!'), findsOneWidget);
      expect(find.textContaining('inventQ RETAIL'), findsNothing);
      expect(find.textContaining('Koramangala'), findsNothing);
      expect(find.textContaining('29ABCDE1234F1Z5'), findsNothing);
    });
  });
}
