enum PaymentMode { cash, upi, bank, card, credit }

extension PaymentModeExt on PaymentMode {
  String get displayName {
    switch (this) {
      case PaymentMode.cash:
        return 'Cash';
      case PaymentMode.upi:
        return 'UPI';
      case PaymentMode.bank:
        return 'Bank Transfer';
      case PaymentMode.card:
        return 'Card';
      case PaymentMode.credit:
        return 'On Credit';
    }
  }

  String get apiKey {
    switch (this) {
      case PaymentMode.cash:
        return 'CASH';
      case PaymentMode.upi:
        return 'UPI';
      case PaymentMode.bank:
        return 'BANK';
      case PaymentMode.card:
        return 'CARD';
      case PaymentMode.credit:
        return 'ON_CREDIT';
    }
  }

  static PaymentMode fromString(String val) {
    final lower = val.toLowerCase().trim();
    if (lower == 'cash') return PaymentMode.cash;
    if (lower == 'bank' || lower == 'bank transfer') return PaymentMode.bank;
    if (lower == 'card') return PaymentMode.card;
    if (lower == 'credit' || lower == 'on_credit' || lower == 'on credit') {
      return PaymentMode.credit;
    }
    return PaymentMode.upi;
  }
}

class PaymentSplitModel {
  final PaymentMode mode;
  final double amount;

  const PaymentSplitModel({required this.mode, required this.amount});

  PaymentSplitModel copyWith({PaymentMode? mode, double? amount}) {
    return PaymentSplitModel(
      mode: mode ?? this.mode,
      amount: amount ?? this.amount,
    );
  }

  Map<String, dynamic> toJson() => {'mode': mode.apiKey, 'amount': amount};

  factory PaymentSplitModel.fromJson(Map<String, dynamic> json) =>
      PaymentSplitModel(
        mode: PaymentModeExt.fromString(json['mode'] as String? ?? 'cash'),
        amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      );
}
