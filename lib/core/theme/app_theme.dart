import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_typography.dart';
import 'app_spacing.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: AppTypography.bodyMedium.fontFamily,

      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: AppColors.primary,
        onPrimary: Colors.white,
        secondary: AppColors.accentGold,
        onSecondary: Colors.white,
        secondaryContainer: AppColors.chipSelectedBg,
        onSecondaryContainer: AppColors.chipSelectedText,
        error: AppColors.error,
        onError: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
      ),

      // ─── App Bar ──────────────────────────────────────────────────
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        iconTheme: const IconThemeData(color: AppColors.textPrimary, size: 22),
        titleTextStyle: AppTypography.h3,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
        ),
      ),

      // ─── Cards ────────────────────────────────────────────────────
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.roundedCard,
          side: BorderSide(color: AppColors.border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      // ─── Inputs & TextFields ──────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: AppTypography.bodyMedium.copyWith(color: AppColors.textMuted),
        labelStyle: AppTypography.label,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: const BorderSide(color: AppColors.border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: const BorderSide(color: AppColors.border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: const BorderSide(color: AppColors.error, width: 1),
        ),
      ),

      // ─── Bottom Navigation Bar ───────────────────────────────────
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        elevation: 8,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textMuted,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        unselectedLabelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
      ),

      // ─── Bottom Sheet ─────────────────────────────────────────────
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        modalBackgroundColor: Colors.white,
        elevation: 16,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.roundedSheet),
      ),

      // ─── Chips (Unified Forest-Green Glassmorphism) ────────────────
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.chipUnselectedBg,
        selectedColor: AppColors.chipSelectedBg.withValues(alpha: 0.92),
        secondarySelectedColor: AppColors.chipSelectedBg.withValues(alpha: 0.92),
        disabledColor: AppColors.surfaceMuted,
        deleteIconColor: AppColors.chipUnselectedText,
        checkmarkColor: AppColors.chipSelectedPrimary,
        iconTheme: const IconThemeData(
          color: AppColors.chipSelectedPrimary,
          size: 16,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        labelStyle: WidgetStateTextStyle.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          final isDisabled = states.contains(WidgetState.disabled);
          return TextStyle(
            fontFamily: AppTypography.caption.fontFamily,
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isDisabled
                ? AppColors.textMuted
                : (isSelected
                    ? AppColors.chipSelectedText
                    : AppColors.chipUnselectedText),
          );
        }),
        secondaryLabelStyle: WidgetStateTextStyle.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: AppTypography.caption.fontFamily,
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected
                ? AppColors.chipSelectedText
                : AppColors.chipUnselectedText,
          );
        }),
        side: WidgetStateBorderSide.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          final isDisabled = states.contains(WidgetState.disabled);
          if (isDisabled) {
            return const BorderSide(color: AppColors.borderLight, width: 1);
          }
          return BorderSide(
            color: isSelected
                ? AppColors.chipSelectedBorder
                : AppColors.chipUnselectedBorder,
            width: isSelected ? 1.2 : 1.0,
          );
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.full),
        ),
        elevation: 0,
        pressElevation: 1,
        shadowColor: AppColors.chipSelectedPrimary.withValues(alpha: 0.12),
        surfaceTintColor: Colors.transparent,
        showCheckmark: true,
      ),

      // ─── Divider ──────────────────────────────────────────────────
      dividerTheme: const DividerThemeData(
        color: AppColors.borderLight,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
