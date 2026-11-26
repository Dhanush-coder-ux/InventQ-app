import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/auth/presentation/screens/create_shop_screen.dart';
import 'package:mobile_app/features/auth/presentation/screens/login_screen.dart';
import 'package:mobile_app/features/auth/presentation/screens/shop_select_screen.dart';

void main() {
  Widget wrap(Widget child) {
    return ProviderScope(
      child: MaterialApp(home: child),
    );
  }

  group('MockAuthRepository & AuthController', () {
    test('validates phone + 6-digit OTP on signInWithPhone and signUpWithOtp', () async {
      final repo = MockAuthRepository();

      await expectLater(repo.signInWithPhone('12345', '123456'), throwsArgumentError);
      await expectLater(repo.signInWithPhone('9876543210', '123'), throwsArgumentError);

      await repo.signUpWithOtp(
        name: 'Ananya Rao',
        phone: '+91 98450 99887',
        email: 'ANANYA@Store.in',
        otp: '123456',
      );
      final user = await repo.getCurrentUser();
      expect(user!.name, 'Ananya Rao');
      expect(user.email, 'ananya@store.in');
    });

    test('createShop adds new storefront to availableShops and sets currentShop', () async {
      final repo = MockAuthRepository();
      final controller = AuthController(repo);
      await controller.initialize();

      final beforeCount = controller.state.availableShops.length;
      final created = await controller.createShop(
        const ShopModel(
          id: '',
          name: 'Sharma Fresh Hub',
          category: 'Groceries & Food',
          city: 'HSR Layout, Bengaluru',
          gstin: '29ABCDE1234F1Z5',
          visibleOnline: true,
        ),
      );

      expect(created, isNotNull);
      expect(created!.id, 'shop_003');
      expect(controller.state.availableShops.length, beforeCount + 1);
      expect(controller.state.currentShop?.name, 'Sharma Fresh Hub');
    });
  });

  group('Auth & Onboarding Screens Widget Tests', () {
    testWidgets('LoginScreen toggles Sign In / Create Account, starts OTP cooldown, and opens Support sheet', (tester) async {
      tester.view.physicalSize = const Size(360, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(const LoginScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Merchant Sign In'), findsOneWidget);

      await tester.ensureVisible(find.text('Need help? Support Contacts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Need help? Support Contacts'));
      await tester.pumpAndSettle();
      expect(find.text('Merchant Support Helpline'), findsOneWidget);
      expect(find.text('+91 8248692839'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded).first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Create Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();
      expect(find.text('Create Merchant Account'), findsOneWidget);
      expect(find.text('Full Name *'), findsOneWidget);

      await tester.ensureVisible(find.text('Send OTP'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send OTP'));
      await tester.pump();
      expect(find.textContaining('Resend OTP in'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ShopSelectScreen searches branches and shows Open a New Store CTA cleanly on 360x820', (tester) async {
      tester.view.physicalSize = const Size(360, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(const ShopSelectScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Sharma Retail & Electronics'), findsOneWidget);
      expect(find.text('Sharma Mart (Branch 2)'), findsOneWidget);
      expect(find.text('Open a New Store'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Koramangala');
      await tester.pumpAndSettle();

      expect(find.text('Sharma Mart (Branch 2)'), findsOneWidget);
      expect(find.text('Sharma Retail & Electronics'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CreateShopScreen validates required store name and GSTIN format', (tester) async {
      await tester.pumpWidget(wrap(const CreateShopScreen()));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Launch Store'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Launch Store'));
      await tester.pumpAndSettle();
      expect(find.text('Store name is required'), findsOneWidget);

      await tester.tap(find.text('GST Registered Entity'));
      await tester.pumpAndSettle();
      expect(find.text('15-Digit GSTIN *'), findsOneWidget);
    });
  });
}
