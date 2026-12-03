import 'package:flutter/material.dart';

export 'semantic_colors.dart';

class AppColors {
  AppColors._();

  // ─── Brand Forest Green Theme (Primary) ──────────────────────────
  static const Color primary = Color(0xFF286038);
  static const Color primaryDark = Color(0xFF103020);
  static const Color primaryDarker = Color(0xFF083020);
  static const Color primaryLight = Color(0xFFD5E8D0);
  static const Color primaryLighter = Color(0xFFEAF4E6);

  // ─── Accent & Highlight (Gold & Sage) ─────────────────────────────
  static const Color accentGold = Color(0xFFC49850);
  static const Color accentGoldLight = Color(0xFFD4A85C);
  static const Color accentTeal = Color(0xFF0D9488);
  static const Color ringGreen = Color(0xFFA8C898);

  // ─── Classic Blue (Secondary Brand) ──────────────────────────────
  static const Color bluePrimary = Color(0xFF2563EB);
  static const Color blueDark = Color(0xFF1D4ED8);
  static const Color blueLight = Color(0xFFDBEAFE);
  static const Color blueLighter = Color(0xFFEFF6FF);

  // ─── Neutrals & Canvas ───────────────────────────────────────────
  static const Color background = Color(0xFFF8FAFC); // slate-50
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F5F9); // slate-100
  static const Color surfaceSubtle = Color(0xFFF8FAFC);
  static const Color surfaceDark = Color(0xFF0F172A); // slate-900

  // ─── Aliases & Convenience ───────────────────────────────────────
  static const Color accent = accentGold;
  static const Color successLight = successBg;
  static const Color errorLight = errorBg;
  static const Color warningLight = warningBg;
  static const Color primarySubtle = primaryLighter;
  static const Color textTertiary = textMuted;
  static const Color textLight = textMuted;

  // ─── Borders & Dividers ──────────────────────────────────────────
  static const Color border = Color(0xFFE2E8F0); // slate-200
  static const Color borderLight = Color(0xFFF1F5F9); // slate-100
  static const Color borderDark = Color(0xFF334155); // slate-700

  // ─── Typography & Content ────────────────────────────────────────
  static const Color textPrimary = Color(0xFF0F172A); // slate-900
  static const Color textSecondary = Color(0xFF475569); // slate-600
  static const Color textMuted = Color(0xFF94A3B8); // slate-400
  static const Color textInverse = Color(0xFFFFFFFF);

  // ─── Feedback & Status Colors ────────────────────────────────────
  static const Color success = Color(0xFF16A34A);
  static const Color successBg = Color(0xFFDCFCE7);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningBg = Color(0xFFFEF3C7);
  static const Color error = Color(0xFFEF4444);
  static const Color errorBg = Color(0xFFFEE2E2);
  static const Color info = Color(0xFF3B82F6);
  static const Color infoBg = Color(0xFFDBEAFE);

  // ─── Antaris Color System (Transaction Badges) ────────────────────
  // Purchase
  static const Color txPurchaseBg = Color(0xFFDBFBE8);
  static const Color txPurchaseBorder = Color(0xFF7EE2A8);
  static const Color txPurchaseText = Color(0xFF0F5132);
  static const Color txPurchaseDot = Color(0xFF12A150);

  // Sales
  static const Color txSalesBg = Color(0xFFDCEEFE);
  static const Color txSalesBorder = Color(0xFF8FC5F8);
  static const Color txSalesText = Color(0xFF0A4585);
  static const Color txSalesDot = Color(0xFF1877E5);

  // Sales Return
  static const Color txSalesReturnBg = Color(0xFFEAE6FE);
  static const Color txSalesReturnBorder = Color(0xFFC4B8FA);
  static const Color txSalesReturnText = Color(0xFF3A2A85);
  static const Color txSalesReturnDot = Color(0xFF7C5CE6);

  // Purchase Return
  static const Color txPurchaseReturnBg = Color(0xFFFDE4EE);
  static const Color txPurchaseReturnBorder = Color(0xFFF9AECB);
  static const Color txPurchaseReturnText = Color(0xFF7A1F42);
  static const Color txPurchaseReturnDot = Color(0xFFDB3F76);

  // Stock Opening
  static const Color txOpeningBg = Color(0xFFD2F4F0);
  static const Color txOpeningBorder = Color(0xFF79DDD4);
  static const Color txOpeningText = Color(0xFF0A5450);
  static const Color txOpeningDot = Color(0xFF0FA79B);

  // Stock Adjustment
  static const Color txAdjustmentBg = Color(0xFFFEF1D0);
  static const Color txAdjustmentBorder = Color(0xFFFACC5F);
  static const Color txAdjustmentText = Color(0xFF78430A);
  static const Color txAdjustmentDot = Color(0xFFF0A414);

  // ─── Global High-Contrast Filter & Choice Chips ───────────────────
  static const Color chipSelectedPrimary = Color(0xFF197A45);
  static const Color chipSelectedBg = Color(0xFFDBFBE8);
  static const Color chipSelectedBorder = Color(0xFF7EE2A8);
  static const Color chipSelectedText = Color(0xFF0F5132);
  static const Color chipUnselectedBg = Color(0xFFFFFFFF);
  static const Color chipUnselectedBorder = Color(0xFFCBD3DE);
  static const Color chipUnselectedText = Color(0xFF38414F);
  static const Color chipUnselectedIcon = Color(0xFF5A6472);
  static const Color chipDisabledBg = Color(0xFFEEF1F5);
  static const Color chipDisabledBorder = Color(0xFFCBD3DE);
  static const Color chipDisabledText = Color(0xFF5A6472);
}
