import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/employees/data/repositories/employee_repository.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/repositories/settings_repository.dart';

void main() {
  late MockEmployeeRepository employeeRepo;
  late MockProductRepository productRepo;
  late MockSettingsRepository settingsRepo;

  setUp(() {
    employeeRepo = MockEmployeeRepository();
    productRepo = MockProductRepository();
    settingsRepo = MockSettingsRepository(employeeRepo, productRepo);
  });

  group('GST Validation & IdPrefixFormatting', () {
    test('validates 15-char Indian GSTIN format and records audit diff on save', () async {
      expect(GstConfigSettings.isValidGstin('29ABCDE1234F1Z5'), isTrue);
      expect(GstConfigSettings.isValidGstin('29ABCDE1234F1Z'), isFalse);
      expect(GstConfigSettings.isValidGstin('INVALID-GSTIN'), isFalse);

      await expectLater(
        settingsRepo.saveGstConfig(
          const GstConfigSettings(isGstRegistered: true, gstin: 'BADGSTIN'),
        ),
        throwsArgumentError,
      );

      final saved = await settingsRepo.saveGstConfig(
        const GstConfigSettings(
          isGstRegistered: false,
          gstin: '',
          legalBusinessName: 'Sharma Unregistered Store',
        ),
      );
      expect(saved.isGstRegistered, isFalse);

      final logs = await settingsRepo.getAuditLogs(module: AuditModule.settings);
      expect(logs.first.actionTitle, 'Updated Business & GST Settings');
      expect(logs.first.diffs.first.afterValue, 'Non-GST');
    });

    test('formats ID prefixes as PREFIX-0001 and persists normalized uppercase', () async {
      final list = await settingsRepo.getIdPrefixes();
      final updatedList = list
          .map((p) => p.moduleId == 'billing' ? p.copyWith(prefix: 'pos', startFrom: 42) : p)
          .toList();

      final saved = await settingsRepo.saveIdPrefixes(updatedList);
      final billing = saved.firstWhere((p) => p.moduleId == 'billing');
      expect(billing.prefix, 'POS');
      expect(billing.formattedPreview, 'POS-0042');
    });
  });

  group('Printers, Subscription & Catalog Lists', () {
    test('manages printers, default assignment, and test print execution', () async {
      final added = await settingsRepo.savePrinter(
        const PrinterDeviceConfig(
          id: '',
          name: 'Backoffice LAN',
          connectionType: PrinterConnectionType.network,
          addressOrIp: '192.168.1.99',
          isDefault: true,
        ),
      );

      final all = await settingsRepo.getPrinters();
      expect(all.where((p) => p.isDefault).single.id, added.id);

      final tested = await settingsRepo.runTestPrint(added.id);
      expect(tested.lastTestedAt, isNotNull);
    });

    test('switching subscription plan updates employee seat quota and adds transaction', () async {
      final before = await settingsRepo.getSubscriptionState();
      expect(before.usage.currentUsers, 4);
      expect(before.usage.maxUsers, 5);

      final after = await settingsRepo.switchPlan('basic', SubscriptionCycle.monthly);
      expect(after.activePlanId, 'basic');
      expect(after.usage.maxUsers, 2);
      expect(after.transactions.first.planName, 'Basic POS');
      expect((await employeeRepo.getSeatQuota()).maxUsers, 2);

      final cancelled = await settingsRepo.toggleCancelRenewal();
      expect(cancelled.cancelAtPeriodEnd, isTrue);
    });

    test('adds and removes custom categories and units', () async {
      await settingsRepo.addCategory('Organic Staples');
      expect(await settingsRepo.getCustomCategories(), contains('Organic Staples'));

      await settingsRepo.removeCategory('Organic Staples');
      expect(await settingsRepo.getCustomCategories(), isNot(contains('Organic Staples')));
    });
  });
}
