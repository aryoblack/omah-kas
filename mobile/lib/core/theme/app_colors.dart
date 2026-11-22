import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Official Brand & Financial Palette
  static const Color primary = Color(0xFF16A34A); // Emerald Green
  static const Color primaryDark = Color(0xFF15803D);
  static const Color primaryBright = Color(0xFF22C55E); // Dark Mode Primary
  static const Color primaryLight = Color(0xFFDCFCE7);

  static const Color secondary = Color(0xFF0D9488); // Teal
  static const Color secondaryLight = Color(0xFFCCFBF1);

  static const Color income = Color(0xFF16A34A);
  static const Color incomeSoft = Color(0xFFDCFCE7);

  static const Color expense = Color(0xFFDC2626);
  static const Color expenseSoft = Color(0xFFFEE2E2);

  static const Color transfer = Color(0xFF0284C7);
  static const Color transferSoft = Color(0xFFE0F2FE);

  static const Color warning = Color(0xFFF59E0B);
  static const Color warningSoft = Color(0xFFFEF3C7);

  // Light Mode Surfaces & Typography
  static const Color backgroundLight = Color(0xFFF8FAFC);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFE2E8F0);
  static const Color textPrimaryLight = Color(0xFF0F172A);
  static const Color textSecondaryLight = Color(0xFF64748B);

  // Dark Mode Surfaces & Typography
  static const Color backgroundDark = Color(0xFF0F172A);
  static const Color surfaceDark = Color(0xFF1E293B);
  static const Color borderDark = Color(0xFF334155);
  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textSecondaryDark = Color(0xFF94A3B8);

  static Color softTint(BuildContext context, Color accent) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return accent.withValues(alpha: isDark ? 0.18 : 0.12);
  }

  static Color borderOf(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? borderDark
        : borderLight;
  }

  static Color surfaceOf(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? surfaceDark
        : surfaceLight;
  }

  static Color primaryOf(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? primaryBright
        : primary;
  }

  static Color parseHex(String? hex, {Color fallback = primary}) {
    if (hex == null || hex.trim().isEmpty) {
      return fallback;
    }
    final cleaned = hex.trim().replaceAll('#', '');
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) {
        return Color(value);
      }
    }
    return fallback;
  }
}
