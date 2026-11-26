import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/app.dart';
import 'package:mobile_app/features/navigation/presentation/screens/main_shell_screen.dart';

void main() {
  testWidgets('App initialization smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: InventQApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify app shell and root components are mounted
    expect(find.byType(InventQApp), findsOneWidget);
    expect(find.byType(MainShellScreen), findsOneWidget);
    expect(find.text('Sharma Retail & Electronics'), findsOneWidget);
    expect(find.text('Billing'), findsOneWidget);
    expect(find.text('Sales'), findsWidgets);
  });
}
