import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/employees/data/repositories/employee_repository.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/settings/data/mappers/settings_dto_mapper.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/providers/settings_providers.dart';
import 'package:mobile_app/features/settings/data/repositories/settings_repository.dart';
import 'package:mobile_app/features/settings/presentation/screens/dropdown_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/subscription_plans_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestPlansSettingsRepo extends MockSettingsRepository {
  SubscriptionState customState;
  bool shouldThrowOnFetch = false;
  int createOrderCalls = 0;
  int verifyCalls = 0;
  RazorpayOrderInit? nextOrder;

  _TestPlansSettingsRepo(this.customState)
      : super(MockEmployeeRepository(), MockProductRepository());

  @override
  Future<SubscriptionState> getSubscriptionState() async {
    if (shouldThrowOnFetch) {
      throw StateError('Network timeout fetching subscription');
    }
    return customState;
  }

  @override
  Future<RazorpayOrderInit> createRazorpayOrder({
    required String planId,
    required SubscriptionCycle cycle,
    Map<String, int> addons = const {},
  }) async {
    createOrderCalls++;
    return nextOrder ??
        super.createRazorpayOrder(
          planId: planId,
          cycle: cycle,
          addons: addons,
        );
  }

  @override
  Future<SubscriptionState> verifyRazorpayPayment({
    required String planId,
    required SubscriptionCycle cycle,
    Map<String, int> addons = const {},
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    verifyCalls++;
    if (orderId.trim().isEmpty || paymentId.trim().isEmpty || signature.trim().isEmpty) {
      throw ArgumentError('Missing payment credentials');
    }
    customState = customState.copyWith(
      activePlanId: planId,
      status: SubscriptionStatus.active,
      cycle: cycle,
      activeAddons: addons,
    );
    return customState;
  }
}

SubscriptionState _buildSampleState({
  String activePlanId = 'basic',
  String planName = 'Basic',
  SubscriptionStatus status = SubscriptionStatus.active,
  SubscriptionCycle cycle = SubscriptionCycle.annual,
  int? maxSkus = 500,
  int currentSkus = 120,
  int? maxUsers = 2,
  int currentUsers = 1,
  int? maxLocations = 1,
  int currentLocations = 1,
  int? maxDigitalStores = 1,
  int currentDigitalStores = 1,
  bool trialAvailable = false,
  bool cancelAtPeriodEnd = false,
  List<SubscriptionTransaction> transactions = const [],
  Map<String, int> activeAddons = const {},
  PromotionalOffersConfig? promotionalOffers,
}) {
  return SubscriptionState(
    activePlanId: activePlanId,
    planName: planName,
    status: status,
    cycle: cycle,
    nextBillingDate: DateTime.now().add(const Duration(days: 120)),
    cancelAtPeriodEnd: cancelAtPeriodEnd,
    trialAvailable: trialAvailable,
    basePrice: activePlanId == 'basic'
        ? 3500
        : (activePlanId == 'pro' ? 7990 : 3990),
    gstRate: 18.0,
    marketplacePolicy: 'No commission on retailer sales.',
    promotionalOffers: promotionalOffers ?? SettingsDtoMapper.defaultFirst100Offers(),
    usage: PlanUsageMetrics(
      currentUsers: currentUsers,
      maxUsers: maxUsers,
      currentLocations: currentLocations,
      maxLocations: maxLocations,
      currentSkus: currentSkus,
      maxSkus: maxSkus,
      currentDigitalStores: currentDigitalStores,
      maxDigitalStores: maxDigitalStores,
    ),
    availablePlans: SettingsDtoMapper.reactFallbackPlans,
    availableAddons: SettingsDtoMapper.reactAddonsCatalog,
    activeAddons: activeAddons,
    transactions: transactions,
  );
}

Widget _wrapWithRepo(_TestPlansSettingsRepo repo, Widget child) {
  return ProviderScope(
    overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(home: child),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Settings Cleanup Parity', () {
    testWidgets('SettingsScreen exposes exact 9 sections without removed pages', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: SettingsScreen())),
      );
      await tester.pumpAndSettle();

      const expectedSections = [
        'Shop Profile',
        'Dropdown Settings',
        'Custom Fields',
        'GST Configuration',
        'Invoice Settings',
        'Bill Settings',
        'Printers Config',
        'Activity Log',
        'Plans & Billing',
      ];
      for (final section in expectedSections) {
        await tester.scrollUntilVisible(
          find.text(section),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(section), findsOneWidget);
      }

      expect(find.textContaining('ID Prefix'), findsNothing);
      expect(find.textContaining('Custom Lists'), findsNothing);
      expect(find.textContaining('Keyboard Shortcuts'), findsNothing);
    });

    testWidgets('DropdownSettingsScreen has Categories & Units without ID Prefixes or Custom Lists', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: DropdownSettingsScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dropdown Settings'), findsOneWidget);
      expect(find.text('Business Categories'), findsOneWidget);
      expect(find.text('Product Categories'), findsOneWidget);
      expect(find.textContaining('ID Prefix'), findsNothing);
      expect(find.textContaining('Custom Lists'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Measurement Units & Sub-Units'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Measurement Units & Sub-Units'), findsOneWidget);
      expect(find.textContaining('ID Prefix'), findsNothing);
    });
  });

  group('Plans & Billing DTO Mapper Parity', () {
    test('parses all statuses, unlimited limits, missing limits, addons, offers, and transactions accurately', () {
      expect(
        SettingsDtoMapper.subscriptionStatusFromApi('pending_payment'),
        SubscriptionStatus.pending,
      );
      expect(
        SettingsDtoMapper.subscriptionStatusFromApi('trialing'),
        SubscriptionStatus.trialing,
      );
      expect(
        SettingsDtoMapper.subscriptionStatusFromApi('past_due'),
        SubscriptionStatus.pastDue,
      );
      expect(
        SettingsDtoMapper.subscriptionStatusFromApi('cancelled'),
        SubscriptionStatus.cancelled,
      );
      expect(
        SettingsDtoMapper.subscriptionStatusFromApi('expired'),
        SubscriptionStatus.expired,
      );

      final parsed = SettingsDtoMapper.subscriptionStateFromApi(
        current: {
          'plan_id': 'pro',
          'plan_name': 'Pro',
          'status': 'pending',
          'billing_cycle': 'biennial',
          'gst_rate': 18,
          'limits': {
            'max_skus': -1,
            'max_users': 'unlimited',
            'max_locations': 3,
            'is_verified_badge': true,
          },
          'usage': {
            'current_skus': 840,
            'current_users': 6,
            'current_locations': 2,
          },
          'addons': [
            {'addon_id': 'extra_user', 'quantity': 2, 'price': 199},
          ],
        },
        plans: const [],
        transactions: const [],
        plansCatalogMeta: {
          'gst_rate': 18,
          'promotional_offers': {
            'available': true,
            'basic_annual_price': 3500,
            'basic_biennial_price': 5999,
            'verified_badge_free': true,
          },
          'addons': [
            {
              'id': 'extra_user',
              'name': 'Extra User',
              'price': 199,
              'billing_cycle': 'monthly',
              'min_quantity': 0,
              'max_quantity': 20,
              'eligible': true,
            },
          ],
        },
      );

      expect(parsed.status, SubscriptionStatus.pending);
      expect(parsed.cycle, SubscriptionCycle.biennial);
      expect(parsed.usage.maxSkus, -1);
      expect(parsed.usage.maxUsers, -1);
      expect(parsed.usage.maxLocations, 3);
      expect(parsed.isVerifiedBadgeActive, isTrue);
      expect(parsed.transactions, isEmpty);
      expect(parsed.promotionalOffers?.hasOffers, isTrue);
    });
  });

  group('Plans & Billing Widget Parity', () {
    for (final entry in {
      SubscriptionStatus.active: 'ACTIVE',
      SubscriptionStatus.trialing: '14-DAY TRIAL',
      SubscriptionStatus.pending: 'PENDING',
      SubscriptionStatus.pastDue: 'PAST DUE',
      SubscriptionStatus.cancelled: 'CANCELLED',
      SubscriptionStatus.expired: 'EXPIRED',
    }.entries) {
      testWidgets('renders Overview Card properly for ${entry.key.name} status', (
        tester,
      ) async {
        final repo = _TestPlansSettingsRepo(
          _buildSampleState(status: entry.key, trialAvailable: entry.key == SubscriptionStatus.expired),
        );
        await tester.pumpWidget(_wrapWithRepo(repo, const SubscriptionPlansScreen()));
        await tester.pumpAndSettle();

        expect(find.text(entry.value), findsOneWidget);
        expect(find.text('Basic'), findsAtLeastNWidgets(1));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('handles numeric, unlimited, missing, and exhausted usage limits with add-on shortcut', (
      tester,
    ) async {
      final repo = _TestPlansSettingsRepo(
        _buildSampleState(
          currentSkus: 500,
          maxSkus: 500,
          currentUsers: 4,
          maxUsers: -1,
          currentLocations: 1,
          maxLocations: null,
        ),
      );
      await tester.pumpWidget(_wrapWithRepo(repo, const SubscriptionPlansScreen()));
      await tester.pumpAndSettle();

      expect(find.text('500 / 500'), findsOneWidget);
      expect(find.text('4 / Unlimited'), findsOneWidget);
      expect(find.text('1 · Not configured'), findsOneWidget);
      expect(find.text('+ Add SKU expansion'), findsOneWidget);

      await tester.tap(find.text('+ Add SKU expansion'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm & Pay'), findsOneWidget);
    });

    testWidgets('Monthly / Yearly / 2-Year toggles, downgrade block, First 100 offers, and GST summary work', (
      tester,
    ) async {
      final repo = _TestPlansSettingsRepo(
        _buildSampleState(
          activePlanId: 'basic',
          planName: 'Basic',
          status: SubscriptionStatus.active,
        ),
      );
      await tester.pumpWidget(_wrapWithRepo(repo, const SubscriptionPlansScreen()));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Monthly'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Yearly'), findsOneWidget);
      expect(find.text('2-Year'), findsOneWidget);

      // Active Basic cannot downgrade to Digital Store
      await tester.scrollUntilVisible(
        find.text('Downgrade not available'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Downgrade not available'), findsOneWidget);

      // Scroll back up to tap Monthly cycle & scroll to First 100 offer
      await tester.scrollUntilVisible(
        find.text('Monthly'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Monthly'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Basic 2-Year Plan'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('First 100 Retailers: Basic Plan Offers'), findsOneWidget);
      expect(
        find.textContaining('Issued after successful business verification'),
        findsAtLeastNWidgets(1),
      );

      // Tap Basic 2-Year Plan offer -> selects Basic + 2-Year and opens sticky bar with GST
      await tester.ensureVisible(find.text('Basic 2-Year Plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Basic 2-Year Plan'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm & Pay'), findsOneWidget);
      expect(find.textContaining('+ 18% GST'), findsAtLeastNWidgets(1));

      // Scroll to Optional add-ons -> Verified Business Badge shows complimentary
      await tester.scrollUntilVisible(
        find.text('Free (First 100)'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Free (First 100)'), findsOneWidget);

      // Stepper increments Extra User bounded & updates summary
      final incUser = find.byTooltip('Increase Extra User');
      await tester.scrollUntilVisible(
        incUser,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(incUser);
      await tester.pumpAndSettle();
      await tester.tap(incUser);
      await tester.pumpAndSettle();
      expect(find.text('1'), findsAtLeastNWidgets(1));
    });

    testWidgets('Billing History shows empty state, error retry, and real invoice transactions', (
      tester,
    ) async {
      final repo = _TestPlansSettingsRepo(_buildSampleState(transactions: const []));
      repo.shouldThrowOnFetch = true;
      await tester.pumpWidget(_wrapWithRepo(repo, const SubscriptionPlansScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Unable to load subscription details'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      repo.shouldThrowOnFetch = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Billing History').first);
      await tester.pumpAndSettle();
      expect(find.text('No Billing History Yet'), findsOneWidget);

      final txRepo = _TestPlansSettingsRepo(
        _buildSampleState(
          transactions: [
            SubscriptionTransaction(
              id: 'tx_real_1',
              receiptNo: 'INV-SUB-1042',
              planName: 'Basic',
              cycle: SubscriptionCycle.annual,
              amount: 4130,
              gstAmount: 630,
              taxNote: 'Incl. 18% GST',
              status: 'PAID',
              createdAt: DateTime(2026, 11, 20),
              paymentReference: 'pay_RzpReal123',
            ),
          ],
        ),
      );
      await tester.pumpWidget(_wrapWithRepo(txRepo, const SubscriptionPlansScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Billing History').first);
      await tester.pumpAndSettle();

      expect(find.text('INV-SUB-1042'), findsOneWidget);
      expect(find.text('Ref: pay_RzpReal123'), findsOneWidget);
      expect(find.textContaining('630.00 GST'), findsOneWidget);
    });

    testWidgets('Checkout prevents client payment simulation when mock_payment is false', (
      tester,
    ) async {
      final repo = _TestPlansSettingsRepo(_buildSampleState())
        ..nextOrder = const RazorpayOrderInit(
          orderId: 'order_live_991',
          keyId: 'rzp_live_key',
          amountInPaise: 942820,
          mockPayment: false,
        );
      await tester.pumpWidget(_wrapWithRepo(repo, const SubscriptionPlansScreen()));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Upgrade to Pro'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Upgrade to Pro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upgrade to Pro'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Pay'));
      await tester.pumpAndSettle();

      expect(find.text('Proceed to Checkout'), findsOneWidget);
      await tester.tap(find.text('Proceed to Checkout'));
      await tester.pumpAndSettle();

      expect(repo.createOrderCalls, 1);
      expect(repo.verifyCalls, 0);
      expect(find.textContaining('order_live_991'), findsOneWidget);
      expect(find.text('Verify Payment on Server'), findsOneWidget);

      // Tapping Verify without credentials stays pending and does not create a duplicate order
      await tester.ensureVisible(find.text('Verify Payment on Server'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verify Payment on Server'));
      await tester.pumpAndSettle();
      expect(repo.createOrderCalls, 1);
      expect(repo.verifyCalls, 0);
    });

    for (final width in [320.0, 360.0, 393.0, 412.0]) {
      testWidgets('Plans & Billing renders cleanly with zero overflow at ${width.toInt()}px', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repo = _TestPlansSettingsRepo(_buildSampleState());
        await tester.pumpWidget(_wrapWithRepo(repo, const SubscriptionPlansScreen()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
