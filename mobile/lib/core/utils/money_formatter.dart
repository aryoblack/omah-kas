import 'package:intl/intl.dart';

/// Fixed-point monetary math utility operating in integer minor units (sen / cents)
/// so the mobile app NEVER uses floating-point arithmetic for financial calculations.
class MoneyFormatter {
  MoneyFormatter._();

  /// Parse a decimal string from the backend (e.g. "2500000.50") into integer minor units (sen: 250000050).
  static int parseToMinorUnits(String? rawDecimal) {
    if (rawDecimal == null || rawDecimal.trim().isEmpty) {
      return 0;
    }

    final cleaned = rawDecimal.trim();
    final isNegative = cleaned.startsWith('-');
    final unsigned = isNegative ? cleaned.substring(1) : cleaned;

    final parts = unsigned.split('.');
    final majorStr = parts[0].replaceAll(RegExp(r'[^0-9]'), '');
    final major = int.tryParse(majorStr.isEmpty ? '0' : majorStr) ?? 0;

    int minor = 0;
    if (parts.length > 1) {
      final rawMinor = parts[1].replaceAll(RegExp(r'[^0-9]'), '');
      final paddedMinor = '${rawMinor}00'.substring(0, 2);
      minor = int.tryParse(paddedMinor) ?? 0;
    }

    final totalMinor = (major * 100) + minor;
    return isNegative ? -totalMinor : totalMinor;
  }

  /// Convert integer minor units (sen) back to a normalized 2-decimal string (e.g. "2500000.50") for API requests.
  static String minorUnitsToDecimalString(int minorUnits) {
    final isNegative = minorUnits < 0;
    final absVal = minorUnits.abs();
    final major = absVal ~/ 100;
    final minor = (absVal % 100).toString().padLeft(2, '0');
    return '${isNegative ? '-' : ''}$major.$minor';
  }

  /// Add two decimal strings using integer minor-unit arithmetic.
  static String add(String leftDecimal, String rightDecimal) {
    final sumMinor =
        parseToMinorUnits(leftDecimal) + parseToMinorUnits(rightDecimal);
    return minorUnitsToDecimalString(sumMinor);
  }

  /// Subtract rightDecimal from leftDecimal using integer minor-unit arithmetic.
  static String subtract(String leftDecimal, String rightDecimal) {
    final diffMinor =
        parseToMinorUnits(leftDecimal) - parseToMinorUnits(rightDecimal);
    return minorUnitsToDecimalString(diffMinor);
  }

  /// Format a decimal string (e.g. "1500000.00") into Indonesian Rupiah display string ("Rp 1.500.000").
  static String formatIdr(
    String? rawDecimal, {
    String currencyCode = 'IDR',
    bool showSign = false,
  }) {
    final minorUnits = parseToMinorUnits(rawDecimal);
    final isNegative = minorUnits < 0;
    final absMinor = minorUnits.abs();
    final major = absMinor ~/ 100;
    final minor = absMinor % 100;

    final formatter = NumberFormat('#,##0', 'id_ID');
    final formattedMajor = formatter.format(major).replaceAll(',', '.');

    final prefix = currencyCode.toUpperCase() == 'IDR'
        ? 'Rp '
        : '${currencyCode.toUpperCase()} ';

    final sign = isNegative
        ? '-'
        : (showSign && minorUnits > 0 ? '+' : '');

    if (minor > 0) {
      final minorStr = minor.toString().padLeft(2, '0');
      return '$sign$prefix$formattedMajor,$minorStr';
    }

    return '$sign$prefix$formattedMajor';
  }
}
