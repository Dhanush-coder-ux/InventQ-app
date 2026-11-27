import 'package:intl/intl.dart';
import '../constants/app_constants.dart';

class CurrencyFormatter {
  CurrencyFormatter._();

  static final NumberFormat _inrFormatter = NumberFormat.currency(
    locale: 'en_IN',
    symbol: AppConstants.currencySymbol,
    decimalDigits: 2,
  );

  static final NumberFormat _inrCompact = NumberFormat.currency(
    locale: 'en_IN',
    symbol: AppConstants.currencySymbol,
    decimalDigits: 0,
  );

  static String format(num? amount) {
    if (amount == null) return '${AppConstants.currencySymbol}0.00';
    return _inrFormatter.format(amount);
  }

  static String formatShort(num? amount) {
    if (amount == null) return '${AppConstants.currencySymbol}0';
    final isNegative = amount < 0;
    final absVal = amount.abs();
    final prefix = isNegative ? '-${AppConstants.currencySymbol}' : AppConstants.currencySymbol;
    if (absVal >= 10000000) {
      return '$prefix${(absVal / 10000000).toStringAsFixed(2)} Cr';
    }
    if (absVal >= 100000) {
      return '$prefix${(absVal / 100000).toStringAsFixed(2)} L';
    }
    if (absVal >= 1000) {
      return '$prefix${(absVal / 1000).toStringAsFixed(1)} K';
    }
    return isNegative ? '-${_inrCompact.format(absVal)}' : _inrCompact.format(absVal);
  }
}
