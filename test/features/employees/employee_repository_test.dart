import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/employees/data/models/employee_model.dart';
import 'package:mobile_app/features/employees/data/models/role_permission_model.dart';
import 'package:mobile_app/features/employees/data/repositories/employee_repository.dart';

void main() {
  late MockEmployeeRepository repo;

  setUp(() {
    repo = MockEmployeeRepository();
  });

  group('MockEmployeeRepository — CRUD & Quota Rules', () {
    test('seeds 4 realistic staff members on a 5-seat Pro Retail Plan', () async {
      final list = await repo.getEmployees();
      final quota = await repo.getSeatQuota();

      expect(list.length, 4);
      expect(quota.currentCount, 4);
      expect(quota.maxUsers, 5);
      expect(quota.remainingSeats, 1);
      expect(quota.isLimitReached, isFalse);
      expect(quota.isSubscriptionExpired, isFalse);
    });

    test('creates employee within quota, prevents duplicate email, and blocks 6th seat', () async {
      final now = DateTime.now();
      final created = await repo.createEmployee(
        EmployeeModel(
          id: '',
          uiId: '',
          shopId: 'shop_1',
          shopName: 'Sharma Retail & Mart',
          name: 'Ananya Deshmukh',
          email: 'ANANYA@sharmamart.com',
          mobileNumber: '+91 98450 55667',
          role: EmployeeRole.biller,
          joinedDate: now,
          salaryRange: 24000,
          address: const EmployeeAddress(fullAddress: 'HSR Layout', zipCode: '560102'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      expect(created.uiId, 'EMP-005');
      expect(created.email, 'ananya@sharmamart.com');
      expect(created.accepted, isFalse);

      // Duplicate normalized email rejected even before quota block if within quota
      await repo.updateSeatQuotaForTest(maxUsers: 6);
      await expectLater(
        repo.createEmployee(
          created.copyWith(name: 'Duplicate Name'),
        ),
        throwsStateError,
      );

      // Quota reached at 5/5 blocks creation
      await repo.updateSeatQuotaForTest(maxUsers: 5);
      final quota = await repo.getSeatQuota();
      expect(quota.isLimitReached, isTrue);

      await expectLater(
        repo.createEmployee(
          created.copyWith(email: 'sixth@sharmamart.com'),
        ),
        throwsStateError,
      );
    });

    test('blocks createEmployee when subscription is expired while permitting edit & delete', () async {
      await repo.updateSeatQuotaForTest(maxUsers: 10, isExpired: true);
      final list = await repo.getEmployees();
      final biller = list.firstWhere((e) => e.uiId == 'EMP-003');

      await expectLater(
        repo.createEmployee(biller.copyWith(email: 'newperson@sharmamart.com')),
        throwsStateError,
      );

      // Existing employee update must still work even when subscription is expired
      final updated = await repo.updateEmployee(
        biller.copyWith(
          email: 'hacked@other.com', // Attempted email change must be ignored
          mobileNumber: '+91 99162 00001',
          salaryRange: 26000,
        ),
      );
      expect(updated.email, 'manju@sharmamart.com');
      expect(updated.mobileNumber, '+91 99162 00001');
      expect(updated.salaryRange, 26000);

      // Existing employee deletion must still work
      await repo.deleteEmployee(biller.id);
      expect((await repo.getEmployees()).length, 3);
    });

    test('resendVerificationInvite & verifyEmployeeInvite manage pending lifecycle', () async {
      final sneha = (await repo.getEmployees()).firstWhere((e) => e.uiId == 'EMP-004');
      expect(sneha.accepted, isFalse);
      final prevSent = sneha.lastInviteSentAt!;

      await Future<void>.delayed(const Duration(milliseconds: 5));
      final resent = await repo.resendVerificationInvite(sneha.id);
      expect(resent.lastInviteSentAt!.isAfter(prevSent), isTrue);

      final verified = await repo.verifyEmployeeInvite(sneha.id);
      expect(verified.accepted, isTrue);

      // Resending to already-accepted member throws StateError
      await expectLater(repo.resendVerificationInvite(sneha.id), throwsStateError);
    });

    test('bulkDeleteEmployees protects Owner account and reports deletedCount & failedCount', () async {
      final list = await repo.getEmployees();
      final owner = list.firstWhere((e) => e.role == EmployeeRole.owner);
      final pending = list.firstWhere((e) => e.uiId == 'EMP-004');
      final biller = list.firstWhere((e) => e.uiId == 'EMP-003');

      final res = await repo.bulkDeleteEmployees([owner.id, pending.id, biller.id]);
      expect(res.deletedCount, 2);
      expect(res.failedCount, 1);
      expect(res.errors.first, contains('Owner'));
      expect((await repo.getEmployees()).map((e) => e.id), contains(owner.id));
    });
  });

  group('RolePermissionMatrix & Search Filtering', () {
    test('Owner, Super Admin, and Admin include all 11 modules; Biller restricts backoffice modules', () {
      final matrix = repo.getPermissionMatrix();

      expect(matrix.allowedModulesFor(EmployeeRole.owner).length, 11);
      expect(matrix.allowedModulesFor(EmployeeRole.superAdmin).length, 11);
      expect(matrix.allowedModulesFor(EmployeeRole.admin).length, 11);

      final billerModules = matrix.allowedModulesFor(EmployeeRole.biller);
      expect(billerModules.contains(AppModuleKey.billing), isTrue);
      expect(billerModules.contains(AppModuleKey.sales), isTrue);
      expect(billerModules.contains(AppModuleKey.customers), isTrue);
      expect(billerModules.contains(AppModuleKey.employees), isFalse);
      expect(billerModules.contains(AppModuleKey.suppliers), isFalse);
      expect(billerModules.contains(AppModuleKey.purchases), isFalse);
      expect(billerModules.contains(AppModuleKey.digitalStore), isFalse);
    });

    test('updateRolePermissions keeps dashboard locked and updates Biller permissions dynamically', () {
      repo.updateRolePermissions(EmployeeRole.biller, {AppModuleKey.billing});
      final updated = repo.getAllowedModulesForRole(EmployeeRole.biller);

      expect(updated.contains(AppModuleKey.dashboard), isTrue);
      expect(updated.contains(AppModuleKey.billing), isTrue);
      expect(updated.contains(AppModuleKey.sales), isFalse);
    });

    test('getEmployees filters by searchQuery, role, and acceptedFilter', () async {
      final bySearch = await repo.getEmployees(
        filter: const EmployeeFilterModel(searchQuery: 'Sneha'),
      );
      expect(bySearch.length, 1);
      expect(bySearch.first.uiId, 'EMP-004');

      final byPending = await repo.getEmployees(
        filter: const EmployeeFilterModel(acceptedFilter: false),
      );
      expect(byPending.length, 1);

      final billers = await repo.getEmployees(
        filter: const EmployeeFilterModel(role: EmployeeRole.biller),
      );
      expect(billers.length, 2);
    });
  });
}
