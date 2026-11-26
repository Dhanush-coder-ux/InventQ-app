import 'package:flutter/material.dart';

/// GST & Business tax configuration aligned with `ProfileSettingPage.tsx`.
class GstConfigSettings {
  static final RegExp gstinRegex =
      RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}[A-Z0-9]{1}[0-9A-Z]{1}$');

  static bool isValidGstin(String value) {
    return gstinRegex.hasMatch(value.trim().toUpperCase());
  }

  final bool isGstRegistered;
  final String gstin;
  final String legalBusinessName;
  final String stateName;
  final double defaultGstRate;
  final bool includeGstOnInvoices;

  const GstConfigSettings({
    this.isGstRegistered = true,
    this.gstin = '29ABCDE1234F1Z5',
    this.legalBusinessName = 'Sharma Retail & Electronics',
    this.stateName = 'Karnataka',
    this.defaultGstRate = 18.0,
    this.includeGstOnInvoices = true,
  });

  GstConfigSettings copyWith({
    bool? isGstRegistered,
    String? gstin,
    String? legalBusinessName,
    String? stateName,
    double? defaultGstRate,
    bool? includeGstOnInvoices,
  }) {
    return GstConfigSettings(
      isGstRegistered: isGstRegistered ?? this.isGstRegistered,
      gstin: gstin ?? this.gstin,
      legalBusinessName: legalBusinessName ?? this.legalBusinessName,
      stateName: stateName ?? this.stateName,
      defaultGstRate: defaultGstRate ?? this.defaultGstRate,
      includeGstOnInvoices: includeGstOnInvoices ?? this.includeGstOnInvoices,
    );
  }
}

enum PrinterConnectionType {
  bluetooth('Bluetooth', Icons.bluetooth_rounded),
  network('Wi-Fi / LAN', Icons.wifi_rounded),
  usb('USB Serial', Icons.usb_rounded),
  system('System Print', Icons.print_outlined);

  final String label;
  final IconData icon;

  const PrinterConnectionType(this.label, this.icon);
}

enum PrinterRole {
  receipt('Receipt Billing'),
  kitchen('Kitchen / KOT'),
  barcodeLabel('Barcode / Label'),
  backup('Backup Printer');

  final String label;

  const PrinterRole(this.label);
}

enum PaperWidth {
  mm58('58mm Thermal', 32),
  mm80('80mm Thermal', 48),
  a4('A4 Standard', 80);

  final String label;
  final int charColumns;

  const PaperWidth(this.label, this.charColumns);
}

class PrinterDeviceConfig {
  final String id;
  final String name;
  final PrinterRole role;
  final PrinterConnectionType connectionType;
  final String addressOrIp;
  final int port;
  final PaperWidth paperWidth;
  final bool isDefault;
  final bool autoCut;
  final bool openCashDrawer;
  final bool playSoundAlert;
  final DateTime? lastTestedAt;

  const PrinterDeviceConfig({
    required this.id,
    required this.name,
    this.role = PrinterRole.receipt,
    this.connectionType = PrinterConnectionType.bluetooth,
    this.addressOrIp = 'BT-00:1A:7D:DA:71:13',
    this.port = 9100,
    this.paperWidth = PaperWidth.mm80,
    this.isDefault = false,
    this.autoCut = true,
    this.openCashDrawer = false,
    this.playSoundAlert = true,
    this.lastTestedAt,
  });

  PrinterDeviceConfig copyWith({
    String? id,
    String? name,
    PrinterRole? role,
    PrinterConnectionType? connectionType,
    String? addressOrIp,
    int? port,
    PaperWidth? paperWidth,
    bool? isDefault,
    bool? autoCut,
    bool? openCashDrawer,
    bool? playSoundAlert,
    DateTime? lastTestedAt,
  }) {
    return PrinterDeviceConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      connectionType: connectionType ?? this.connectionType,
      addressOrIp: addressOrIp ?? this.addressOrIp,
      port: port ?? this.port,
      paperWidth: paperWidth ?? this.paperWidth,
      isDefault: isDefault ?? this.isDefault,
      autoCut: autoCut ?? this.autoCut,
      openCashDrawer: openCashDrawer ?? this.openCashDrawer,
      playSoundAlert: playSoundAlert ?? this.playSoundAlert,
      lastTestedAt: lastTestedAt ?? this.lastTestedAt,
    );
  }
}

class ReceiptTemplateConfig {
  final PaperWidth paperWidth;
  final bool showLogo;
  final bool showGstin;
  final bool showCustomerDetails;
  final bool showGstBreakup;
  final bool showStoreQr;
  final bool showDiscountLine;
  final int copies;
  final String headerNote;
  final String footerNote;

  const ReceiptTemplateConfig({
    this.paperWidth = PaperWidth.mm80,
    this.showLogo = true,
    this.showGstin = true,
    this.showCustomerDetails = true,
    this.showGstBreakup = true,
    this.showStoreQr = true,
    this.showDiscountLine = true,
    this.copies = 1,
    this.headerNote = 'Tax Invoice · Original for Recipient',
    this.footerNote = 'Thank you for shopping with us! Visit again.',
  });

  ReceiptTemplateConfig copyWith({
    PaperWidth? paperWidth,
    bool? showLogo,
    bool? showGstin,
    bool? showCustomerDetails,
    bool? showGstBreakup,
    bool? showStoreQr,
    bool? showDiscountLine,
    int? copies,
    String? headerNote,
    String? footerNote,
  }) {
    return ReceiptTemplateConfig(
      paperWidth: paperWidth ?? this.paperWidth,
      showLogo: showLogo ?? this.showLogo,
      showGstin: showGstin ?? this.showGstin,
      showCustomerDetails: showCustomerDetails ?? this.showCustomerDetails,
      showGstBreakup: showGstBreakup ?? this.showGstBreakup,
      showStoreQr: showStoreQr ?? this.showStoreQr,
      showDiscountLine: showDiscountLine ?? this.showDiscountLine,
      copies: copies ?? this.copies,
      headerNote: headerNote ?? this.headerNote,
      footerNote: footerNote ?? this.footerNote,
    );
  }
}

/// Sequence ID Prefix configuration matching `IdPrefixSettings.tsx`.
class IdPrefixConfig {
  final String moduleId;
  final String label;
  final String prefix;
  final int startFrom;

  const IdPrefixConfig({
    required this.moduleId,
    required this.label,
    required this.prefix,
    this.startFrom = 1,
  });

  String get formattedPreview {
    final cleaned = prefix.trim().toUpperCase();
    final p = cleaned.isEmpty ? '' : '$cleaned-';
    final seq = (startFrom < 1 ? 1 : startFrom).toString().padLeft(4, '0');
    return '$p$seq';
  }

  IdPrefixConfig copyWith({
    String? prefix,
    int? startFrom,
  }) {
    return IdPrefixConfig(
      moduleId: moduleId,
      label: label,
      prefix: prefix ?? this.prefix,
      startFrom: startFrom ?? this.startFrom,
    );
  }
}

enum SubscriptionCycle {
  monthly('Monthly', 'mo', 1.0),
  annual('Annual (Save 17%)', 'yr', 10.0),
  biennial('2-Year (Save 25%)', '2yr', 18.0);

  final String label;
  final String shortUnit;
  final double multiplier;

  const SubscriptionCycle(this.label, this.shortUnit, this.multiplier);
}

enum SubscriptionStatus {
  active('ACTIVE'),
  trialing('14-DAY TRIAL'),
  expired('EXPIRED'),
  cancelled('CANCELLED');

  final String label;

  const SubscriptionStatus(this.label);
}

class SubscriptionPlanItem {
  final String id;
  final String name;
  final String tagline;
  final double monthlyPrice;
  final double annualPrice;
  final double biennialPrice;
  final int maxUsers;
  final int maxLocations;
  final int maxSkus;
  final int maxDigitalStores;
  final String? badge;
  final List<String> features;

  const SubscriptionPlanItem({
    required this.id,
    required this.name,
    required this.tagline,
    required this.monthlyPrice,
    required this.annualPrice,
    required this.biennialPrice,
    required this.maxUsers,
    required this.maxLocations,
    required this.maxSkus,
    required this.maxDigitalStores,
    this.badge,
    required this.features,
  });

  double priceForCycle(SubscriptionCycle cycle) {
    switch (cycle) {
      case SubscriptionCycle.monthly:
        return monthlyPrice;
      case SubscriptionCycle.annual:
        return annualPrice;
      case SubscriptionCycle.biennial:
        return biennialPrice;
    }
  }
}

class PlanUsageMetrics {
  final int currentUsers;
  final int maxUsers;
  final int currentLocations;
  final int maxLocations;
  final int currentSkus;
  final int maxSkus;
  final int currentDigitalStores;
  final int maxDigitalStores;

  const PlanUsageMetrics({
    required this.currentUsers,
    required this.maxUsers,
    required this.currentLocations,
    required this.maxLocations,
    required this.currentSkus,
    required this.maxSkus,
    required this.currentDigitalStores,
    required this.maxDigitalStores,
  });
}

class SubscriptionTransaction {
  final String id;
  final String receiptNo;
  final String planName;
  final SubscriptionCycle cycle;
  final double amount;
  final String status;
  final DateTime createdAt;

  const SubscriptionTransaction({
    required this.id,
    required this.receiptNo,
    required this.planName,
    required this.cycle,
    required this.amount,
    required this.status,
    required this.createdAt,
  });
}

class SubscriptionState {
  final String activePlanId;
  final String planName;
  final SubscriptionStatus status;
  final SubscriptionCycle cycle;
  final DateTime nextBillingDate;
  final bool cancelAtPeriodEnd;
  final PlanUsageMetrics usage;
  final List<SubscriptionPlanItem> availablePlans;
  final List<SubscriptionTransaction> transactions;

  const SubscriptionState({
    required this.activePlanId,
    required this.planName,
    required this.status,
    required this.cycle,
    required this.nextBillingDate,
    this.cancelAtPeriodEnd = false,
    required this.usage,
    required this.availablePlans,
    required this.transactions,
  });

  SubscriptionState copyWith({
    String? activePlanId,
    String? planName,
    SubscriptionStatus? status,
    SubscriptionCycle? cycle,
    DateTime? nextBillingDate,
    bool? cancelAtPeriodEnd,
    PlanUsageMetrics? usage,
    List<SubscriptionTransaction>? transactions,
  }) {
    return SubscriptionState(
      activePlanId: activePlanId ?? this.activePlanId,
      planName: planName ?? this.planName,
      status: status ?? this.status,
      cycle: cycle ?? this.cycle,
      nextBillingDate: nextBillingDate ?? this.nextBillingDate,
      cancelAtPeriodEnd: cancelAtPeriodEnd ?? this.cancelAtPeriodEnd,
      usage: usage ?? this.usage,
      availablePlans: availablePlans,
      transactions: transactions ?? this.transactions,
    );
  }
}

enum AuditModule {
  billing('Billing', Icons.point_of_sale_rounded),
  inventory('Inventory', Icons.warehouse_outlined),
  purchase('Purchases', Icons.shopping_bag_outlined),
  employee('Staff', Icons.badge_outlined),
  customer('Customers', Icons.people_outline_rounded),
  settings('Settings', Icons.settings_outlined);

  final String label;
  final IconData icon;

  const AuditModule(this.label, this.icon);
}

class AuditFieldDiff {
  final String field;
  final String beforeValue;
  final String afterValue;

  const AuditFieldDiff({
    required this.field,
    required this.beforeValue,
    required this.afterValue,
  });
}

class AuditLogEntry {
  final String id;
  final String actorName;
  final String actorRole;
  final AuditModule module;
  final String actionTitle;
  final String summary;
  final DateTime timestamp;
  final List<AuditFieldDiff> diffs;

  const AuditLogEntry({
    required this.id,
    required this.actorName,
    required this.actorRole,
    required this.module,
    required this.actionTitle,
    required this.summary,
    required this.timestamp,
    this.diffs = const [],
  });
}
