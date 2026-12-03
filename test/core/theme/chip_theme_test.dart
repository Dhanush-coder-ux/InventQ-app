import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/theme/app_theme.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchases_screen.dart';

void main() {
  group('Global High-Contrast Filter & Choice ChipTheme', () {
    test('AppTheme.lightTheme defines exact high-contrast Antaris chip tokens', () {
      final theme = AppTheme.lightTheme;
      final chipTheme = theme.chipTheme;

      expect(chipTheme.selectedColor, const Color(0xFFDBFBE8));
      expect(chipTheme.backgroundColor, const Color(0xFFFFFFFF));
      expect(chipTheme.disabledColor, const Color(0xFFEEF1F5));
      expect(chipTheme.checkmarkColor, const Color(0xFF197A45));
      expect(chipTheme.iconTheme?.color, const Color(0xFF5A6472));

      // Borders across selected, unselected, and disabled
      final selectedSide = WidgetStateProperty.resolveAs<BorderSide?>(
        chipTheme.side,
        {WidgetState.selected},
      );
      final unselectedSide = WidgetStateProperty.resolveAs<BorderSide?>(
        chipTheme.side,
        {},
      );
      final disabledSide = WidgetStateProperty.resolveAs<BorderSide?>(
        chipTheme.side,
        {WidgetState.disabled},
      );
      expect(selectedSide?.color, const Color(0xFF7EE2A8));
      expect(unselectedSide?.color, const Color(0xFFCBD3DE));
      expect(disabledSide?.color, const Color(0xFFCBD3DE));

      // Crucial regression guard: chipTheme.labelStyle.color & secondaryLabelStyle.color
      // must NOT be null (WidgetStateTextStyle bug caused white text in Material 3 RawChip);
      // they must use WidgetStateColor that resolves concrete high-contrast colors.
      final selectedTextColor = WidgetStateProperty.resolveAs<Color?>(
        chipTheme.labelStyle?.color,
        {WidgetState.selected},
      );
      final unselectedTextColor = WidgetStateProperty.resolveAs<Color?>(
        chipTheme.labelStyle?.color,
        {},
      );
      final disabledTextColor = WidgetStateProperty.resolveAs<Color?>(
        chipTheme.labelStyle?.color,
        {WidgetState.disabled},
      );
      final secondarySelectedTextColor = WidgetStateProperty.resolveAs<Color?>(
        chipTheme.secondaryLabelStyle?.color,
        {WidgetState.selected},
      );

      expect(selectedTextColor, const Color(0xFF0F5132));
      expect(secondarySelectedTextColor, const Color(0xFF0F5132));
      expect(unselectedTextColor, const Color(0xFF38414F));
      expect(disabledTextColor, const Color(0xFF5A6472));
    });

    testWidgets(
      'ChoiceChip, FilterChip, ActionChip render concrete non-white high-contrast text in all states',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('All Purchases'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  ChoiceChip(
                    label: const Text('Outstanding'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                  const ChoiceChip(
                    label: Text('Disabled Choice'),
                    selected: false,
                    onSelected: null,
                  ),
                  FilterChip(
                    label: const Text('Active Filter'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.date_range_outlined, size: 16),
                    label: const Text('From Date'),
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Color? effectiveColorOf(String label) {
          final textFinder = find.text(label);
          final ctx = tester.element(textFinder);
          return DefaultTextStyle.of(ctx).style.color;
        }

        expect(effectiveColorOf('All Purchases'), const Color(0xFF0F5132));
        expect(effectiveColorOf('Outstanding'), const Color(0xFF38414F));
        expect(effectiveColorOf('Disabled Choice'), const Color(0xFF5A6472));
        expect(effectiveColorOf('Active Filter'), const Color(0xFF0F5132));
        expect(effectiveColorOf('From Date'), const Color(0xFF38414F));
      },
    );

    testWidgets(
      'PurchasesScreen KPI chips render crisp readable text across selected and unselected tabs',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const PurchasesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (final label in ['All Purchases', 'Outstanding', 'Returns']) {
          final finder = find.text(label);
          expect(finder, findsWidgets);
          final chipLabelFinder = find.descendant(
            of: find.byType(ChoiceChip),
            matching: finder,
          );
          final ctx = tester.element(chipLabelFinder.first);
          final color = DefaultTextStyle.of(ctx).style.color;
          expect(color, isNotNull);
          expect(color, isNot(Colors.white));
          expect(
            color == AppColors.chipSelectedText || color == AppColors.chipUnselectedText,
            isTrue,
          );
        }
      },
    );

    testWidgets('ChoiceChip & FilterChip render cleanly across target widths without overflow', (tester) async {
      for (final width in [320.0, 360.0, 393.0, 412.0]) {
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All Purchases'),
                      selected: true,
                      onSelected: (_) {},
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Outstanding'),
                      selected: false,
                      onSelected: (_) {},
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Returns'),
                      selected: false,
                      onSelected: (_) {},
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('In-Store POS'),
                      selected: true,
                      onSelected: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('All Purchases'), findsOneWidget);
      }
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    });
  });
}
