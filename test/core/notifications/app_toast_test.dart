import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/notifications/app_toast.dart';
import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:mobile_app/core/theme/app_colors.dart';

Widget _app({bool dark = false, Listenable? navigation, Widget? child}) {
  return MaterialApp(
    theme: dark ? ThemeData.dark() : ThemeData.light(),
    builder: (context, page) =>
        AppToastHost(navigation: navigation, child: page!),
    navigatorObservers: [ToastNavigationObserver()],
    home: child ?? const Scaffold(body: Center(child: Text('Page content'))),
  );
}

Future<void> _show(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Finder _body(String text) => find
    .ancestor(
      of: find.text(text),
      matching: find.byWidgetPredicate(
        (widget) => widget is Material && widget.elevation == 4,
      ),
    )
    .first;

void main() {
  testWidgets(
    'mobile toasts stack below the safe area and do not move the page',
    (tester) async {
      tester.view.physicalSize = const Size(390, 840);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 52);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app());
      final page = tester.getRect(find.text('Page content'));
      ToastService.success('Product created');
      ToastService.error('Unable to reach server');
      ToastService.warning('Select a quantity');
      ToastService.info('Ready for the next sale');
      await _show(tester);

      final first = tester.getRect(_body('Product created'));
      final second = tester.getRect(_body('Unable to reach server'));
      expect(first.top, greaterThan(52));
      expect(first.left, greaterThanOrEqualTo(16));
      expect(first.right, lessThanOrEqualTo(374));
      expect(first.bottom, lessThan(second.top));
      expect(find.text('Select a quantity'), findsOneWidget);
      expect(find.text('Ready for the next sale'), findsNothing);
      expect(tester.getRect(find.text('Page content')), page);
      expect(
        tester.widget<Material>(_body('Product created')).color,
        AppColors.successBg,
      );

      await tester.tap(find.byTooltip('Dismiss notification').first);
      await tester.pumpAndSettle();
      expect(find.text('Product created'), findsNothing);
      expect(find.text('Ready for the next sale'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop dark toast wraps, aligns right and dismisses after its duration',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(dark: true));
      const message =
          'Could not save the customer. Check your network connection and try the same operation again.';
      ToastService.error(
        message,
        duration: const Duration(seconds: 1),
        dismissible: false,
      );
      await _show(tester);
      final rect = tester.getRect(_body(message));
      expect(rect.right, 1256);
      expect(rect.width, 400);
      expect(find.byTooltip('Dismiss notification'), findsNothing);
      expect(
        tester.widget<Material>(_body(message)).color,
        isNot(AppColors.errorBg),
      );
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pumpAndSettle();
      expect(find.text(message), findsNothing);
    },
  );

  testWidgets(
    'navigation removes old feedback and keeps the current action result',
    (tester) async {
      final navigation = ChangeNotifier();
      addTearDown(navigation.dispose);
      await tester.pumpWidget(_app(navigation: navigation));
      ToastService.error('Previous screen error');
      await _show(tester);
      ToastService.success('Customer saved');
      navigation.notifyListeners();
      await _show(tester);
      expect(find.text('Previous screen error'), findsNothing);
      expect(find.text('Customer saved'), findsOneWidget);

      var invoked = false;
      ToastService.warning(
        'Printer is unavailable',
        action: ToastAction(
          label: 'System PDF',
          onPressed: () => invoked = true,
        ),
      );
      await _show(tester);
      await tester.tap(find.text('System PDF'));
      await tester.pumpAndSettle();
      expect(invoked, isTrue);
      expect(find.text('Printer is unavailable'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      ToastService.error('After disposal');
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    },
  );

  test('notification types expose the default durations', () {
    expect(ToastType.error.defaultDuration, const Duration(seconds: 4));
    for (final type in [ToastType.success, ToastType.warning, ToastType.info]) {
      expect(type.defaultDuration, const Duration(seconds: 3));
    }
  });
}
