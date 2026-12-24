import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/widgets/app_text_field.dart';
import 'package:mobile_app/features/auth/data/models/auth_result_models.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/models/user_model.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/data/repositories/shop_location_search.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/auth/presentation/screens/create_shop_screen.dart';
import 'package:mobile_app/features/auth/presentation/screens/login_screen.dart';
import 'package:mobile_app/features/auth/presentation/screens/shop_select_screen.dart';

class _LoggedOutMockAuthRepository extends MockAuthRepository {
  @override
  Future<UserModel?> getCurrentUser() async => null;

  @override
  Future<String?> getSavedShopId() async => null;
}

class _SignupOtpAuthRepository extends _LoggedOutMockAuthRepository {
  OtpPurpose? requestedPurpose;

  @override
  Future<PlatformAuthConfig> getPlatformConfig({
    String platform = 'inventq',
  }) async => PlatformAuthConfig(platform: platform, requireSignupOtp: true);

  @override
  Future<AuthActionResult> sendOtp({
    required String email,
    required OtpPurpose purpose,
  }) {
    requestedPurpose = purpose;
    return super.sendOtp(email: email, purpose: purpose);
  }
}

void main() {
  Widget wrap(Widget child) {
    return ProviderScope(child: MaterialApp(home: child));
  }

  Widget wrapLoggedOut(Widget child) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWith(
          (_) => _LoggedOutMockAuthRepository(),
        ),
      ],
      child: MaterialApp(home: child),
    );
  }

  group('MockAuthRepository & AuthController', () {
    test('validates email, OTP and password on new auth flows', () async {
      final repo = MockAuthRepository();

      await expectLater(
        repo.signIn(email: 'not-an-email', password: '1234'),
        throwsArgumentError,
      );
      await expectLater(
        repo.signIn(email: 'a@b.com', password: '12'),
        throwsArgumentError,
      );
      await expectLater(
        repo.sendOtp(email: 'bad', purpose: OtpPurpose.signIn),
        throwsArgumentError,
      );

      final signUp = await repo.signUp(
        email: 'ANANYA@Store.in',
        fullName: 'Ananya Rao',
        phone: '+91 98450 99887',
      );
      expect(signUp.user?.name, 'Ananya Rao');
      expect(signUp.user?.email, 'ananya@store.in');
      expect(signUp.devGeneratedPassword, '123456');
      final user = await repo.getCurrentUser();
      expect(user!.name, 'Ananya Rao');
      expect(user.email, 'ananya@store.in');

      final otp = await repo.sendOtp(
        email: 'ananya@store.in',
        purpose: OtpPurpose.signIn,
      );
      expect(otp.devOtp, '123456');

      final forgot = await repo.forgotPassword(email: 'ananya@store.in');
      expect(forgot.devOtp, '123456');

      await expectLater(
        repo.resetPassword(
          email: 'ananya@store.in',
          otp: '12',
          newPassword: 'newpass',
        ),
        throwsArgumentError,
      );
      final reset = await repo.resetPassword(
        email: 'ananya@store.in',
        otp: '123456',
        newPassword: 'newpass',
      );
      expect(reset.message, contains('updated'));

      final signIn = await repo.signIn(
        email: 'ananya@store.in',
        password: 'newpass',
      );
      expect(signIn.user?.email, 'ananya@store.in');
    });

    test(
      'createShop adds new storefront to availableShops and sets currentShop',
      () async {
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
      },
    );
  });

  group('Auth & Onboarding Screens Widget Tests', () {
    testWidgets(
      'signup requests its own OTP and lets the user change the verified email',
      (tester) async {
        tester.view.physicalSize = const Size(412, 950);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final repository = _SignupOtpAuthRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [authRepositoryProvider.overrideWithValue(repository)],
            child: const MaterialApp(home: LoginScreen(initialSignUp: true)),
          ),
        );
        await tester.pumpAndSettle();
        Finder field(String label) => find.descendant(
          of: find.widgetWithText(AppTextField, label),
          matching: find.byType(EditableText),
        );
        await tester.enterText(field('Full Name *'), 'Disposable Merchant');
        await tester.enterText(field('Email *'), 'merchant@example.invalid');
        final submit = find.text('Create Account & Continue');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(repository.requestedPurpose, OtpPurpose.signUp);
        expect(find.text('Signup verification code *'), findsOneWidget);
        expect(tester.widget<EditableText>(field('Email *')).readOnly, isTrue);
        final changeEmail = find.text('Change email');
        await tester.ensureVisible(changeEmail);
        await tester.tap(changeEmail);
        await tester.pumpAndSettle();
        expect(find.text('Signup verification code *'), findsNothing);
        expect(tester.widget<EditableText>(field('Email *')).readOnly, isFalse);
      },
    );

    testWidgets(
      'LoginScreen toggles Sign In / Create Account, starts OTP cooldown, and opens Support sheet',
      (tester) async {
        tester.view.physicalSize = const Size(360, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrapLoggedOut(const LoginScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Sign In to Store'), findsOneWidget);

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

        await tester.ensureVisible(find.text('Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign In').first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign in with Email OTP'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign in with Email OTP'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField).first,
          'merchant@inventq.in',
        );
        await tester.ensureVisible(find.text('Send OTP'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Send OTP'));
        await tester.pump();
        expect(find.textContaining('Resend OTP in'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ShopSelectScreen searches branches and shows Open a New Store CTA cleanly on 360x820',
      (tester) async {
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
      },
    );

    testWidgets(
      'CreateShopScreen validates required store name and GSTIN format',
      (tester) async {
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
      },
    );

    testWidgets('shop category dropdown and location fill the form', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            shopLocationSearchProvider.overrideWithValue((query) async {
              expect(query, 'Koramangala');
              return [
                (
                  address: 'Koramangala, Bengaluru, Karnataka',
                  city: 'Bengaluru',
                  state: 'Karnataka',
                  postcode: '560095',
                  latitude: 12.935,
                  longitude: 77.624,
                ),
              ];
            }),
          ],
          child: const MaterialApp(home: CreateShopScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Business Entity Type *'), findsNothing);
      await tester.tap(find.text('Select categories'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Electronics & Mobiles'));
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('Electronics & Mobiles'), findsOneWidget);

      Finder field(String label) => find.byWidgetPredicate(
        (widget) => widget is AppTextField && widget.label == label,
      );
      await tester.ensureVisible(field('Search Location'));
      await tester.enterText(
        find.descendant(
          of: field('Search Location'),
          matching: find.byType(EditableText),
        ),
        'Koramangala',
      );
      await tester.tap(find.byTooltip('Search location'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Koramangala, Bengaluru, Karnataka'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<AppTextField>(field('Street / Full Address *'))
            .controller!
            .text,
        'Koramangala, Bengaluru, Karnataka',
      );
      expect(
        tester
            .widget<AppTextField>(field('City / Locality *'))
            .controller!
            .text,
        'Bengaluru',
      );
      expect(
        tester.widget<AppTextField>(field('State *')).controller!.text,
        'Karnataka',
      );
      expect(
        tester.widget<AppTextField>(field('PIN Code *')).controller!.text,
        '560095',
      );
    });
  });
}
