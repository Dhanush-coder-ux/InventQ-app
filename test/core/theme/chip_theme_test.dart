import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/theme/app_theme.dart';

void main() {
  group('Global Green Glassmorphism ChipTheme', () {
    test('AppTheme.lightTheme defines forest-green glassmorphism chip tokens', () {
      final theme = AppTheme.lightTheme;
      final chipTheme = theme.chipTheme;

      expect(theme.colorScheme.secondaryContainer, AppColors.chipSelectedBg);
      expect(theme.colorScheme.onSecondaryContainer, AppColors.chipSelectedText);
      expect(chipTheme.checkmarkColor, AppColors.chipSelectedPrimary);
      expect(chipTheme.backgroundColor, AppColors.chipUnselectedBg);
      expect(
        chipTheme.selectedColor,
        AppColors.chipSelectedBg.withValues(alpha: 0.92),
      );

      // Selected & unselected border sides
      final selectedSide = WidgetStateProperty.resolveAs<BorderSide?>(
        chipTheme.side,
        {WidgetState.selected},
      );
      final unselectedSide = WidgetStateProperty.resolveAs<BorderSide?>(
        chipTheme.side,
        {},
      );
      expect(selectedSide?.color, AppColors.chipSelectedBorder);
      expect(unselectedSide?.color, AppColors.chipUnselectedBorder);

      // Selected & unselected label styles
      final selectedStyle = WidgetStateProperty.resolveAs<TextStyle?>(
        chipTheme.labelStyle,
        {WidgetState.selected},
      );
      final unselectedStyle = WidgetStateProperty.resolveAs<TextStyle?>(
        chipTheme.labelStyle,
        {},
      );
      expect(selectedStyle?.color, AppColors.chipSelectedText);
      expect(unselectedStyle?.color, AppColors.chipUnselectedText);
    });

    testWidgets('ChoiceChip renders cleanly across target widths without overflow', (tester) async {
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
                      label: const Text('All Sales'),
                      selected: true,
                      onSelected: (_) {},
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('In-Store POS'),
                      selected: false,
                      onSelected: (_) {},
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Online Store'),
                      selected: false,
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
        expect(find.text('All Sales'), findsOneWidget);
      }
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    });
  });
}
