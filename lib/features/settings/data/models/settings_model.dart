import 'package:flutter/material.dart';

/// GST & Business tax configuration aligned with `ProfileSettingPage.tsx` and `utils/gst.ts`.
class GstConfigSettings {
  static const Map<String, String> gstStateCodes = {
    '01': 'Jammu & Kashmir',
    '02': 'Himachal Pradesh',
    '03': 'Punjab',
    '04': 'Chandigarh',
    '05': 'Uttarakhand',
    '06': 'Haryana',
    '07': 'Delhi',
    '08': 'Rajasthan',
    '09': 'Uttar Pradesh',
    '10': 'Bihar',
    '11': 'Sikkim',
    '12': 'Arunachal Pradesh',
    '13': 'Nagaland',
    '14': 'Manipur',
    '15': 'Mizoram',
    '16': 'Tripura',
    '17': 'Meghalaya',
    '18': 'Assam',
    '19': 'West Bengal',
    '20': 'Jharkhand',
    '21': 'Odisha',
    '22': 'Chhattisgarh',
    '23': 'Madhya Pradesh',
    '24': 'Gujarat',
    '25': 'Daman & Diu',
    '26': 'Dadra & Nagar Haveli',
    '27': 'Maharashtra',
    '28': 'Andhra Pradesh',
    '29': 'Karnataka',
    '30': 'Goa',
    '31': 'Lakshadweep',
    '32': 'Kerala',
    '33': 'Tamil Nadu',
    '34': 'Puducherry',
    '35': 'Andaman & Nicobar Islands',
    '36': 'Telangana',
    '37': 'Andhra Pradesh (New)',
    '38': 'Ladakh',
    '97': 'Other Territory',
    '99': 'Centre Jurisdiction',
  };

  static final RegExp gstinRegex = RegExp(
    r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$',
  );

  static String? stateNameForGstin(String value) {
    final cleaned = value.trim().toUpperCase();
    if (cleaned.length < 2) return null;
    return gstStateCodes[cleaned.substring(0, 2)];
  }

  static bool isValidGstin(String value) {
    final cleaned = value.trim().toUpperCase();
    return gstinRegex.hasMatch(cleaned) &&
        gstStateCodes.containsKey(cleaned.substring(0, 2));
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
  a4('A4 Standard', 80),
  a5('A5 Standard', 60);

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
  final String networkProtocol; // 'raw' | 'http'
  final int baudRate;
  final PaperWidth paperWidth;
  final String templateId; // 'modern' | 'classic' | 'compact' | 'gst'
  final bool isDefault;
  final bool autoCut;
  final bool openCashDrawer;
  final bool playSoundAlert;
  final int buzzerBeeps;
  final int copies;
  final bool includeDigitalStoreQr;
  final String digitalStoreQrMessage;
  final DateTime? lastTestedAt;

  const PrinterDeviceConfig({
    required this.id,
    required this.name,
    this.role = PrinterRole.receipt,
    this.connectionType = PrinterConnectionType.bluetooth,
    this.addressOrIp = 'BT-00:1A:7D:DA:71:13',
    this.port = 9100,
    this.networkProtocol = 'raw',
    this.baudRate = 9600,
    this.paperWidth = PaperWidth.mm80,
    this.templateId = 'modern',
    this.isDefault = false,
    this.autoCut = true,
    this.openCashDrawer = false,
    this.playSoundAlert = true,
    this.buzzerBeeps = 1,
    this.copies = 1,
    this.includeDigitalStoreQr = false,
    this.digitalStoreQrMessage = 'Scan to Order Online',
    this.lastTestedAt,
  });

  PrinterDeviceConfig copyWith({
    String? id,
    String? name,
    PrinterRole? role,
    PrinterConnectionType? connectionType,
    String? addressOrIp,
    int? port,
    String? networkProtocol,
    int? baudRate,
    PaperWidth? paperWidth,
    String? templateId,
    bool? isDefault,
    bool? autoCut,
    bool? openCashDrawer,
    bool? playSoundAlert,
    int? buzzerBeeps,
    int? copies,
    bool? includeDigitalStoreQr,
    String? digitalStoreQrMessage,
    DateTime? lastTestedAt,
  }) {
    return PrinterDeviceConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      connectionType: connectionType ?? this.connectionType,
      addressOrIp: addressOrIp ?? this.addressOrIp,
      port: port ?? this.port,
      networkProtocol: networkProtocol ?? this.networkProtocol,
      baudRate: baudRate ?? this.baudRate,
      paperWidth: paperWidth ?? this.paperWidth,
      templateId: templateId ?? this.templateId,
      isDefault: isDefault ?? this.isDefault,
      autoCut: autoCut ?? this.autoCut,
      openCashDrawer: openCashDrawer ?? this.openCashDrawer,
      playSoundAlert: playSoundAlert ?? this.playSoundAlert,
      buzzerBeeps: buzzerBeeps ?? this.buzzerBeeps,
      copies: copies ?? this.copies,
      includeDigitalStoreQr:
          includeDigitalStoreQr ?? this.includeDigitalStoreQr,
      digitalStoreQrMessage:
          digitalStoreQrMessage ?? this.digitalStoreQrMessage,
      lastTestedAt: lastTestedAt ?? this.lastTestedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role.name,
        'connection_type': connectionType.name,
        'address_or_ip': addressOrIp,
        'port': port,
        'network_protocol': networkProtocol,
        'baud_rate': baudRate,
        'paper_width': paperWidth.name,
        'template_id': templateId,
        'is_default': isDefault,
        'auto_cut': autoCut,
        'open_cash_drawer': openCashDrawer,
        'play_sound_alert': playSoundAlert,
        'buzzer_beeps': buzzerBeeps,
        'copies': copies,
        'include_digital_store_qr': includeDigitalStoreQr,
        'digital_store_qr_message': digitalStoreQrMessage,
        if (lastTestedAt != null) 'last_tested_at': lastTestedAt!.toIso8601String(),
      };

  factory PrinterDeviceConfig.fromJson(Map<String, dynamic> json) {
    return PrinterDeviceConfig(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Printer',
      role: PrinterRole.values.firstWhere(
        (e) => e.name == json['role'],
        orElse: () => PrinterRole.receipt,
      ),
      connectionType: PrinterConnectionType.values.firstWhere(
        (e) => e.name == json['connection_type'],
        orElse: () => PrinterConnectionType.system,
      ),
      addressOrIp: json['address_or_ip']?.toString() ?? '',
      port: (json['port'] as num?)?.toInt() ?? 9100,
      networkProtocol: json['network_protocol']?.toString() ?? 'raw',
      baudRate: (json['baud_rate'] as num?)?.toInt() ?? 9600,
      paperWidth: PaperWidth.values.firstWhere(
        (e) => e.name == json['paper_width'],
        orElse: () => PaperWidth.mm80,
      ),
      templateId: json['template_id']?.toString() ?? 'modern',
      isDefault: json['is_default'] as bool? ?? false,
      autoCut: json['auto_cut'] as bool? ?? true,
      openCashDrawer: json['open_cash_drawer'] as bool? ?? false,
      playSoundAlert: json['play_sound_alert'] as bool? ?? true,
      buzzerBeeps: (json['buzzer_beeps'] as num?)?.toInt() ?? 1,
      copies: (json['copies'] as num?)?.toInt() ?? 1,
      includeDigitalStoreQr: json['include_digital_store_qr'] as bool? ?? false,
      digitalStoreQrMessage:
          json['digital_store_qr_message']?.toString() ?? 'Scan to Order Online',
      lastTestedAt: json['last_tested_at'] != null
          ? DateTime.tryParse(json['last_tested_at'].toString())
          : null,
    );
  }
}

class DocumentCustomField {
  final String id;
  final String label;
  final String type; // 'text' | 'number' | 'date' | 'phone'
  final String placement; // 'customer' | 'item' | 'below'
  final String mode; // 'fixed' | 'ask'
  final String value;
  final String itemSource; // 'product' | 'ask'
  final String attr; // 'batch' | 'expiry' | 'hsn' | 'mrp' | 'mfr' | 'pack' | 'size'
  final String itemShow; // 'column' | 'under'
  final bool show;
  final bool required;

  const DocumentCustomField({
    required this.id,
    required this.label,
    this.type = 'text',
    this.placement = 'customer',
    this.mode = 'ask',
    this.value = '',
    this.itemSource = 'product',
    this.attr = 'batch',
    this.itemShow = 'under',
    this.show = true,
    this.required = false,
  });

  DocumentCustomField copyWith({
    String? id,
    String? label,
    String? type,
    String? placement,
    String? mode,
    String? value,
    String? itemSource,
    String? attr,
    String? itemShow,
    bool? show,
    bool? required,
  }) {
    return DocumentCustomField(
      id: id ?? this.id,
      label: label ?? this.label,
      type: type ?? this.type,
      placement: placement ?? this.placement,
      mode: mode ?? this.mode,
      value: value ?? this.value,
      itemSource: itemSource ?? this.itemSource,
      attr: attr ?? this.attr,
      itemShow: itemShow ?? this.itemShow,
      show: show ?? this.show,
      required: required ?? this.required,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'type': type,
        'placement': placement,
        'mode': mode,
        'value': value,
        'item_source': itemSource,
        'attr': attr,
        'item_show': itemShow,
        'show': show,
        'required': required,
      };

  factory DocumentCustomField.fromJson(Map<String, dynamic> json) {
    return DocumentCustomField(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      type: json['type']?.toString() ?? 'text',
      placement: json['placement']?.toString() ?? 'customer',
      mode: json['mode']?.toString() ?? 'ask',
      value: json['value']?.toString() ?? '',
      itemSource:
          (json['item_source'] ?? json['itemSource'])?.toString() ?? 'product',
      attr: json['attr']?.toString() ?? 'batch',
      itemShow: (json['item_show'] ?? json['itemShow'])?.toString() ?? 'under',
      show: json['show'] as bool? ?? true,
      required: json['required'] as bool? ?? false,
    );
  }
}

class ReceiptTemplateConfig {
  final PaperWidth paperWidth;
  final String orientation; // 'portrait' | 'landscape'
  final String templateId; // 'classic' | 'modern' | 'compact' | 'gst'
  final bool showStoreName;
  final bool showLogo;
  final String tagline;
  final bool showAddress;
  final bool showPhone;
  final bool showGstin;
  final String fssaiNo;
  final bool showCustomerDetails;
  final bool showRate;
  final bool showCode;
  final bool showUnit;
  final bool showCashier;
  final String cashierName;
  final bool showTokenNo;
  final String tokenPrefix;
  final bool showGstBreakup;
  final bool showWords;
  final bool showStoreQr;
  final String storeUrl;
  final String storeCaption;
  final bool showUpiQr;
  final String upiId;
  final String upiCaption;
  final bool showDiscountLine;
  final bool showTearLine;
  final bool showComputerGenerated;
  final int copies;
  final String headerNote;
  final String footerNote;
  final String terms;
  final List<DocumentCustomField> customFields;

  const ReceiptTemplateConfig({
    this.paperWidth = PaperWidth.mm80,
    this.orientation = 'portrait',
    this.templateId = 'modern',
    this.showStoreName = true,
    this.showLogo = true,
    this.tagline = '',
    this.showAddress = true,
    this.showPhone = true,
    this.showGstin = true,
    this.fssaiNo = '',
    this.showCustomerDetails = true,
    this.showRate = true,
    this.showCode = true,
    this.showUnit = true,
    this.showCashier = false,
    this.cashierName = '',
    this.showTokenNo = false,
    this.tokenPrefix = '#',
    this.showGstBreakup = true,
    this.showWords = false,
    this.showStoreQr = true,
    this.storeUrl = '',
    this.storeCaption = 'Order online from our Digital Store',
    this.showUpiQr = false,
    this.upiId = '',
    this.upiCaption = 'Scan & Pay via UPI',
    this.showDiscountLine = true,
    this.showTearLine = true,
    this.showComputerGenerated = true,
    this.copies = 1,
    this.headerNote = 'Tax Invoice · Original for Recipient',
    this.footerNote = 'Thank you for shopping with us! Visit again.',
    this.terms = 'Goods once sold will not be taken back without original bill.',
    this.customFields = const [],
  });

  ReceiptTemplateConfig copyWith({
    PaperWidth? paperWidth,
    String? orientation,
    String? templateId,
    bool? showStoreName,
    bool? showLogo,
    String? tagline,
    bool? showAddress,
    bool? showPhone,
    bool? showGstin,
    String? fssaiNo,
    bool? showCustomerDetails,
    bool? showRate,
    bool? showCode,
    bool? showUnit,
    bool? showCashier,
    String? cashierName,
    bool? showTokenNo,
    String? tokenPrefix,
    bool? showGstBreakup,
    bool? showWords,
    bool? showStoreQr,
    String? storeUrl,
    String? storeCaption,
    bool? showUpiQr,
    String? upiId,
    String? upiCaption,
    bool? showDiscountLine,
    bool? showTearLine,
    bool? showComputerGenerated,
    int? copies,
    String? headerNote,
    String? footerNote,
    String? terms,
    List<DocumentCustomField>? customFields,
  }) {
    return ReceiptTemplateConfig(
      paperWidth: paperWidth ?? this.paperWidth,
      orientation: orientation ?? this.orientation,
      templateId: templateId ?? this.templateId,
      showStoreName: showStoreName ?? this.showStoreName,
      showLogo: showLogo ?? this.showLogo,
      tagline: tagline ?? this.tagline,
      showAddress: showAddress ?? this.showAddress,
      showPhone: showPhone ?? this.showPhone,
      showGstin: showGstin ?? this.showGstin,
      fssaiNo: fssaiNo ?? this.fssaiNo,
      showCustomerDetails: showCustomerDetails ?? this.showCustomerDetails,
      showRate: showRate ?? this.showRate,
      showCode: showCode ?? this.showCode,
      showUnit: showUnit ?? this.showUnit,
      showCashier: showCashier ?? this.showCashier,
      cashierName: cashierName ?? this.cashierName,
      showTokenNo: showTokenNo ?? this.showTokenNo,
      tokenPrefix: tokenPrefix ?? this.tokenPrefix,
      showGstBreakup: showGstBreakup ?? this.showGstBreakup,
      showWords: showWords ?? this.showWords,
      showStoreQr: showStoreQr ?? this.showStoreQr,
      storeUrl: storeUrl ?? this.storeUrl,
      storeCaption: storeCaption ?? this.storeCaption,
      showUpiQr: showUpiQr ?? this.showUpiQr,
      upiId: upiId ?? this.upiId,
      upiCaption: upiCaption ?? this.upiCaption,
      showDiscountLine: showDiscountLine ?? this.showDiscountLine,
      showTearLine: showTearLine ?? this.showTearLine,
      showComputerGenerated:
          showComputerGenerated ?? this.showComputerGenerated,
      copies: copies ?? this.copies,
      headerNote: headerNote ?? this.headerNote,
      footerNote: footerNote ?? this.footerNote,
      terms: terms ?? this.terms,
      customFields: customFields ?? this.customFields,
    );
  }

  Map<String, dynamic> toJson() => {
        'paper_width': paperWidth.name,
        'orientation': orientation,
        'template_id': templateId,
        'show_store_name': showStoreName,
        'show_logo': showLogo,
        'tagline': tagline,
        'show_address': showAddress,
        'show_phone': showPhone,
        'show_gstin': showGstin,
        'fssai_no': fssaiNo,
        'show_customer_details': showCustomerDetails,
        'show_rate': showRate,
        'show_code': showCode,
        'show_unit': showUnit,
        'show_cashier': showCashier,
        'cashier_name': cashierName,
        'show_token_no': showTokenNo,
        'token_prefix': tokenPrefix,
        'show_gst_breakup': showGstBreakup,
        'show_words': showWords,
        'show_store_qr': showStoreQr,
        'store_url': storeUrl,
        'store_caption': storeCaption,
        'show_upi_qr': showUpiQr,
        'upi_id': upiId,
        'upi_caption': upiCaption,
        'show_discount_line': showDiscountLine,
        'show_tear_line': showTearLine,
        'show_computer_generated': showComputerGenerated,
        'copies': copies,
        'header_note': headerNote,
        'footer_note': footerNote,
        'terms': terms,
        'custom_fields': customFields.map((e) => e.toJson()).toList(),
      };

  factory ReceiptTemplateConfig.fromJson(Map<String, dynamic> json) {
    final fieldsRaw = json['custom_fields'];
    final fields = fieldsRaw is List
        ? fieldsRaw
            .whereType<Map>()
            .map((e) => DocumentCustomField.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <DocumentCustomField>[];
    return ReceiptTemplateConfig(
      paperWidth: PaperWidth.values.firstWhere(
        (e) => e.name == json['paper_width'],
        orElse: () => PaperWidth.mm80,
      ),
      orientation: json['orientation']?.toString() ?? 'portrait',
      templateId: json['template_id']?.toString() ?? 'modern',
      showStoreName: json['show_store_name'] as bool? ?? true,
      showLogo: json['show_logo'] as bool? ?? true,
      tagline: json['tagline']?.toString() ?? '',
      showAddress: json['show_address'] as bool? ?? true,
      showPhone: json['show_phone'] as bool? ?? true,
      showGstin: json['show_gstin'] as bool? ?? true,
      fssaiNo: json['fssai_no']?.toString() ?? '',
      showCustomerDetails: json['show_customer_details'] as bool? ?? true,
      showRate: json['show_rate'] as bool? ?? true,
      showCode: json['show_code'] as bool? ?? true,
      showUnit: json['show_unit'] as bool? ?? true,
      showCashier: json['show_cashier'] as bool? ?? false,
      cashierName: json['cashier_name']?.toString() ?? '',
      showTokenNo: json['show_token_no'] as bool? ?? false,
      tokenPrefix: json['token_prefix']?.toString() ?? '#',
      showGstBreakup: json['show_gst_breakup'] as bool? ?? true,
      showWords: json['show_words'] as bool? ?? false,
      showStoreQr: json['show_store_qr'] as bool? ?? true,
      storeUrl: json['store_url']?.toString() ?? '',
      storeCaption: json['store_caption']?.toString() ??
          'Order online from our Digital Store',
      showUpiQr: json['show_upi_qr'] as bool? ?? false,
      upiId: json['upi_id']?.toString() ?? '',
      upiCaption: json['upi_caption']?.toString() ?? 'Scan & Pay via UPI',
      showDiscountLine: json['show_discount_line'] as bool? ?? true,
      showTearLine: json['show_tear_line'] as bool? ?? true,
      showComputerGenerated: json['show_computer_generated'] as bool? ?? true,
      copies: (json['copies'] as num?)?.toInt() ?? 1,
      headerNote: json['header_note']?.toString() ??
          'Tax Invoice · Original for Recipient',
      footerNote: json['footer_note']?.toString() ??
          'Thank you for shopping with us! Visit again.',
      terms: json['terms']?.toString() ??
          'Goods once sold will not be taken back without original bill.',
      customFields: fields,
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
  annual('Annual', 'yr', 10.0),
  biennial('2-Year', '2yr', 18.0);

  final String label;
  final String shortUnit;
  final double multiplier;

  const SubscriptionCycle(this.label, this.shortUnit, this.multiplier);
}

enum SubscriptionStatus {
  active('ACTIVE'),
  trialing('14-DAY TRIAL'),
  pending('PENDING'),
  pastDue('PAST DUE'),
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
  final String? buttonText;
  final String currency;
  final double gstPercent;
  final String? annualSavingsText;
  final String? biennialSavingsText;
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
    this.buttonText,
    this.currency = 'INR',
    this.gstPercent = 18.0,
    this.annualSavingsText,
    this.biennialSavingsText,
    required this.features,
  });

  bool get isUsersUnlimited => maxUsers < 0;
  bool get isLocationsUnlimited => maxLocations < 0;
  bool get isSkusUnlimited => maxSkus < 0;
  bool get isDigitalStoresUnlimited => maxDigitalStores < 0;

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
  final int? maxUsers;
  final int currentLocations;
  final int? maxLocations;
  final int currentSkus;
  final int? maxSkus;
  final int currentDigitalStores;
  final int? maxDigitalStores;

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

class SubscriptionAddonTransactionItem {
  final String addonId;
  final String name;
  final int quantity;
  final double price;
  final String billingCycle;

  const SubscriptionAddonTransactionItem({
    required this.addonId,
    required this.name,
    required this.quantity,
    required this.price,
    this.billingCycle = 'monthly',
  });
}

class SubscriptionTransaction {
  final String id;
  final String receiptNo;
  final String planName;
  final SubscriptionCycle cycle;
  final double amount;
  final double gstAmount;
  final String? taxNote;
  final String status;
  final DateTime createdAt;
  final String? planId;
  final String? paymentMethod;
  final String? paymentReference;
  final String? invoiceUrl;
  final List<SubscriptionAddonTransactionItem> addons;

  const SubscriptionTransaction({
    required this.id,
    required this.receiptNo,
    required this.planName,
    required this.cycle,
    required this.amount,
    this.gstAmount = 0,
    this.taxNote,
    required this.status,
    required this.createdAt,
    this.planId,
    this.paymentMethod,
    this.paymentReference,
    this.invoiceUrl,
    this.addons = const [],
  });
}

class SubscriptionAddonItem {
  final String id;
  final String name;
  final String description;
  final double price;
  final String billingCycle; // 'monthly' | 'year'
  final String type; // 'location' | 'user' | 'sku' | 'badge'
  final int minQuantity;
  final int maxQuantity;
  final double gstPercent;
  final bool isEligible;
  final String? eligibilityNote;

  const SubscriptionAddonItem({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.billingCycle,
    this.type = 'addon',
    this.minQuantity = 0,
    this.maxQuantity = 10,
    this.gstPercent = 18.0,
    this.isEligible = true,
    this.eligibilityNote,
  });
}

class PromotionalOfferItem {
  final String id;
  final String badge;
  final String title;
  final String targetPlanId;
  final SubscriptionCycle? targetCycle;
  final double? price;
  final double? worthPrice;
  final String? periodLabel;
  final String? subtext;
  final String? savingsText;
  final String? note;
  final bool isComplimentary;
  final bool available;

  const PromotionalOfferItem({
    required this.id,
    required this.badge,
    required this.title,
    required this.targetPlanId,
    this.targetCycle,
    this.price,
    this.worthPrice,
    this.periodLabel,
    this.subtext,
    this.savingsText,
    this.note,
    this.isComplimentary = false,
    this.available = true,
  });
}

class PromotionalOffersConfig {
  final String? badgeLimit;
  final String? heading;
  final String? subtitle;
  final String? termsNote;
  final List<PromotionalOfferItem> items;

  const PromotionalOffersConfig({
    this.badgeLimit,
    this.heading,
    this.subtitle,
    this.termsNote,
    this.items = const [],
  });

  bool get hasOffers => items.any((i) => i.available);
}

class SubscriptionActiveAddon {
  final String addonId;
  final String name;
  final int quantity;
  final double price;
  final String status;

  const SubscriptionActiveAddon({
    required this.addonId,
    required this.name,
    required this.quantity,
    this.price = 0,
    this.status = 'active',
  });
}

class RazorpayOrderInit {
  final String orderId;
  final String keyId;
  final int amountInPaise;
  final String currency;
  final bool mockPayment;

  const RazorpayOrderInit({
    required this.orderId,
    required this.keyId,
    required this.amountInPaise,
    this.currency = 'INR',
    this.mockPayment = false,
  });
}

class SubscriptionState {
  final String activePlanId;
  final String planName;
  final SubscriptionStatus status;
  final SubscriptionCycle cycle;
  final DateTime nextBillingDate;
  final bool cancelAtPeriodEnd;
  final bool trialAvailable;
  final double basePrice;
  final double totalPrice;
  final double gstRate;
  final bool isVerifiedBadgeActive;
  final String? marketplacePolicy;
  final PromotionalOffersConfig? promotionalOffers;
  final PlanUsageMetrics usage;
  final List<SubscriptionPlanItem> availablePlans;
  final List<SubscriptionAddonItem> availableAddons;
  final Map<String, int> activeAddons;
  final List<SubscriptionActiveAddon> activeAddonItems;
  final List<SubscriptionTransaction> transactions;

  const SubscriptionState({
    required this.activePlanId,
    required this.planName,
    required this.status,
    required this.cycle,
    required this.nextBillingDate,
    this.cancelAtPeriodEnd = false,
    this.trialAvailable = false,
    this.basePrice = 0,
    this.totalPrice = 0,
    this.gstRate = 18.0,
    this.isVerifiedBadgeActive = false,
    this.marketplacePolicy,
    this.promotionalOffers,
    required this.usage,
    required this.availablePlans,
    this.availableAddons = const [],
    this.activeAddons = const {},
    this.activeAddonItems = const [],
    required this.transactions,
  });

  SubscriptionState copyWith({
    String? activePlanId,
    String? planName,
    SubscriptionStatus? status,
    SubscriptionCycle? cycle,
    DateTime? nextBillingDate,
    bool? cancelAtPeriodEnd,
    bool? trialAvailable,
    double? basePrice,
    double? totalPrice,
    double? gstRate,
    bool? isVerifiedBadgeActive,
    String? marketplacePolicy,
    PromotionalOffersConfig? promotionalOffers,
    PlanUsageMetrics? usage,
    List<SubscriptionPlanItem>? availablePlans,
    List<SubscriptionAddonItem>? availableAddons,
    Map<String, int>? activeAddons,
    List<SubscriptionActiveAddon>? activeAddonItems,
    List<SubscriptionTransaction>? transactions,
  }) {
    return SubscriptionState(
      activePlanId: activePlanId ?? this.activePlanId,
      planName: planName ?? this.planName,
      status: status ?? this.status,
      cycle: cycle ?? this.cycle,
      nextBillingDate: nextBillingDate ?? this.nextBillingDate,
      cancelAtPeriodEnd: cancelAtPeriodEnd ?? this.cancelAtPeriodEnd,
      trialAvailable: trialAvailable ?? this.trialAvailable,
      basePrice: basePrice ?? this.basePrice,
      totalPrice: totalPrice ?? this.totalPrice,
      gstRate: gstRate ?? this.gstRate,
      isVerifiedBadgeActive:
          isVerifiedBadgeActive ?? this.isVerifiedBadgeActive,
      marketplacePolicy: marketplacePolicy ?? this.marketplacePolicy,
      promotionalOffers: promotionalOffers ?? this.promotionalOffers,
      usage: usage ?? this.usage,
      availablePlans: availablePlans ?? this.availablePlans,
      availableAddons: availableAddons ?? this.availableAddons,
      activeAddons: activeAddons ?? this.activeAddons,
      activeAddonItems: activeAddonItems ?? this.activeAddonItems,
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

enum AuditActionFilter {
  all('All Actions'),
  create('Create'),
  update('Update'),
  sales('Sales'),
  returnAction('Return'),
  delete('Delete');

  final String label;

  const AuditActionFilter(this.label);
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
  final String action; // 'create' | 'update' | 'delete' | 'return'
  final String entityType;
  final String entityName;
  final String? recordUiId;
  final String? customerName;
  final String? paymentSummary;
  final bool isSalesEvent;
  final String actionTitle;
  final String summary;
  final DateTime timestamp;
  final List<AuditFieldDiff> diffs;
  final List<String> detailLines;

  const AuditLogEntry({
    required this.id,
    required this.actorName,
    required this.actorRole,
    required this.module,
    this.action = 'update',
    this.entityType = '',
    this.entityName = '',
    this.recordUiId,
    this.customerName,
    this.paymentSummary,
    this.isSalesEvent = false,
    required this.actionTitle,
    required this.summary,
    required this.timestamp,
    this.diffs = const [],
    this.detailLines = const [],
  });
}

// ── Shop Profile, Followers, Dropdowns & Custom Fields ───────────────────────

class ShopProfileDetails {
  final String id;
  final String name;
  final String tagline;
  final String description;
  final String? bannerUrl;
  final String? logoUrl;
  final List<String> categories;
  final String fullAddress;
  final String zipCode;
  final String landmark;
  final double? latitude;
  final double? longitude;
  final List<String> mobileNumbers;
  final List<String> emails;
  final String website;
  final bool isGstRegistered;
  final String gstin;
  final double defaultGstRate;
  final bool includeGstOnInvoices;
  final String businessType;
  final bool visibleOnline;
  final Map<String, dynamic> rawBusinessInfos;
  final Map<String, dynamic> rawAddress;
  final Map<String, dynamic> rawAdditionalInfos;

  const ShopProfileDetails({
    required this.id,
    required this.name,
    this.tagline = '',
    this.description = '',
    this.bannerUrl,
    this.logoUrl,
    this.categories = const [],
    this.fullAddress = '',
    this.zipCode = '',
    this.landmark = '',
    this.latitude,
    this.longitude,
    this.mobileNumbers = const [],
    this.emails = const [],
    this.website = '',
    this.isGstRegistered = false,
    this.gstin = '',
    this.defaultGstRate = 18.0,
    this.includeGstOnInvoices = true,
    this.businessType = 'SOLO_PROPRIETOR',
    this.visibleOnline = true,
    this.rawBusinessInfos = const {},
    this.rawAddress = const {},
    this.rawAdditionalInfos = const {},
  });

  ShopProfileDetails copyWith({
    String? name,
    String? tagline,
    String? description,
    String? bannerUrl,
    bool clearBanner = false,
    String? logoUrl,
    bool clearLogo = false,
    List<String>? categories,
    String? fullAddress,
    String? zipCode,
    String? landmark,
    double? latitude,
    bool clearLatitude = false,
    double? longitude,
    bool clearLongitude = false,
    List<String>? mobileNumbers,
    List<String>? emails,
    String? website,
    bool? isGstRegistered,
    String? gstin,
    double? defaultGstRate,
    bool? includeGstOnInvoices,
    String? businessType,
    bool? visibleOnline,
  }) {
    return ShopProfileDetails(
      id: id,
      name: name ?? this.name,
      tagline: tagline ?? this.tagline,
      description: description ?? this.description,
      bannerUrl: clearBanner ? null : (bannerUrl ?? this.bannerUrl),
      logoUrl: clearLogo ? null : (logoUrl ?? this.logoUrl),
      categories: categories ?? this.categories,
      fullAddress: fullAddress ?? this.fullAddress,
      zipCode: zipCode ?? this.zipCode,
      landmark: landmark ?? this.landmark,
      latitude: clearLatitude ? null : (latitude ?? this.latitude),
      longitude: clearLongitude ? null : (longitude ?? this.longitude),
      mobileNumbers: mobileNumbers ?? this.mobileNumbers,
      emails: emails ?? this.emails,
      website: website ?? this.website,
      isGstRegistered: isGstRegistered ?? this.isGstRegistered,
      gstin: gstin ?? this.gstin,
      defaultGstRate: defaultGstRate ?? this.defaultGstRate,
      includeGstOnInvoices: includeGstOnInvoices ?? this.includeGstOnInvoices,
      businessType: businessType ?? this.businessType,
      visibleOnline: visibleOnline ?? this.visibleOnline,
      rawBusinessInfos: rawBusinessInfos,
      rawAddress: rawAddress,
      rawAdditionalInfos: rawAdditionalInfos,
    );
  }
}

class ShopFollower {
  final String id;
  final String name;
  final String phone;
  final String email;
  final DateTime? followedAt;

  const ShopFollower({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.followedAt,
  });
}

class CatalogCategoryItem {
  final String id;
  final String name;
  final String description;
  final bool isDefault;
  final int usageCount;

  const CatalogCategoryItem({
    required this.id,
    required this.name,
    this.description = '',
    this.isDefault = false,
    this.usageCount = 0,
  });

  CatalogCategoryItem copyWith({
    String? name,
    String? description,
    bool? isDefault,
    int? usageCount,
  }) {
    return CatalogCategoryItem(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      isDefault: isDefault ?? this.isDefault,
      usageCount: usageCount ?? this.usageCount,
    );
  }
}

class CatalogUnitSubUnit {
  final String name;
  final double factor;

  const CatalogUnitSubUnit({
    required this.name,
    required this.factor,
  });

  Map<String, dynamic> toJson() => {'name': name, 'factor': factor};

  factory CatalogUnitSubUnit.fromJson(Map<String, dynamic> json) =>
      CatalogUnitSubUnit(
        name: json['name']?.toString() ?? '',
        factor: (json['factor'] as num?)?.toDouble() ?? 1.0,
      );
}

class CatalogUnitItem {
  final String id;
  final String name;
  final String shortName;
  final String description;
  final List<CatalogUnitSubUnit> subUnits;
  final bool isDefault;
  final int usageCount;

  const CatalogUnitItem({
    required this.id,
    required this.name,
    required this.shortName,
    this.description = '',
    this.subUnits = const [],
    this.isDefault = false,
    this.usageCount = 0,
  });

  CatalogUnitItem copyWith({
    String? name,
    String? shortName,
    String? description,
    List<CatalogUnitSubUnit>? subUnits,
    bool? isDefault,
    int? usageCount,
  }) {
    return CatalogUnitItem(
      id: id,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      description: description ?? this.description,
      subUnits: subUnits ?? this.subUnits,
      isDefault: isDefault ?? this.isDefault,
      usageCount: usageCount ?? this.usageCount,
    );
  }
}

enum CustomFieldScope {
  product('Products & Inventory', 'Product attribute fields'),
  purchase('Purchases', 'Purchase entry fields'),
  supplier('Suppliers', 'Supplier profile fields'),
  customer('Customers', 'Customer profile fields');

  final String label;
  final String subtitle;

  const CustomFieldScope(this.label, this.subtitle);
}

class CustomFieldDefinition {
  final String id;
  final String fieldName;
  final String labelName;
  final String type; // 'text' | 'number' | 'boolean' | 'select' | 'date'
  final String? categoryId; // null => global
  final bool required;
  final bool visibleOnline;
  final bool hasValues;
  final int usageCount;
  final List<String> options;
  final String defaultValue;

  const CustomFieldDefinition({
    required this.id,
    required this.fieldName,
    required this.labelName,
    this.type = 'text',
    this.categoryId,
    this.required = false,
    this.visibleOnline = true,
    this.hasValues = false,
    this.usageCount = 0,
    this.options = const [],
    this.defaultValue = '',
  });

  bool get isInUse => usageCount > 0 || hasValues;

  static String toSnakeCase(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  CustomFieldDefinition copyWith({
    String? id,
    String? fieldName,
    String? labelName,
    String? type,
    String? categoryId,
    bool clearCategory = false,
    bool? required,
    bool? visibleOnline,
    bool? hasValues,
    int? usageCount,
    List<String>? options,
    String? defaultValue,
  }) {
    return CustomFieldDefinition(
      id: id ?? this.id,
      fieldName: fieldName ?? this.fieldName,
      labelName: labelName ?? this.labelName,
      type: type ?? this.type,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      required: required ?? this.required,
      visibleOnline: visibleOnline ?? this.visibleOnline,
      hasValues: hasValues ?? this.hasValues,
      usageCount: usageCount ?? this.usageCount,
      options: options ?? this.options,
      defaultValue: defaultValue ?? this.defaultValue,
    );
  }
}

// ── A4/A5 Invoice Template Settings (matches InvoiceTemplateSettings.tsx) ───

enum InvoiceTemplateStyle {
  minimal('Minimal Clean', 'Clean black & white monochrome layout'),
  modern('Modern Studio', 'Balanced contemporary header with accent bars'),
  forestGreen('Forest Green', 'Signature inventQ forest-green header theme'),
  inventq('inventQ Brand', 'Structured GST invoice with highlight summary'),
  classic('Classic Ledger', 'Traditional bordered Indian Tax Invoice');

  final String label;
  final String description;

  const InvoiceTemplateStyle(this.label, this.description);
}

enum InvoiceSignatureMode {
  type('Typed'),
  upload('Image / URL'),
  draw('Signature Label');

  final String label;

  const InvoiceSignatureMode(this.label);
}

enum InvoicePaperSize {
  a4('A4 Standard'),
  a5('A5 Compact');

  final String label;

  const InvoicePaperSize(this.label);
}

enum InvoiceOrientation {
  portrait('Portrait'),
  landscape('Landscape');

  final String label;

  const InvoiceOrientation(this.label);
}

class InvoiceTemplateSettingsData {
  static final RegExp upiRegex = RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$');
  static const int maxFields = 10;
  static const int maxItemColumns = 3;

  final InvoiceTemplateStyle template;
  final InvoicePaperSize paperSize;
  final InvoiceOrientation orientation;
  final List<DocumentCustomField> fields;
  final bool signatureShow;
  final InvoiceSignatureMode signatureMode;
  final String signatureImage;
  final String signatureName;
  final String signatureDesignation;
  final String signatureLabel;
  final bool showStoreQr;
  final String storeQrUrl;
  final String storeQrCaption;
  final bool showUpiQr;
  final String upiId;
  final String upiCaption;
  final String footerThanks;
  final bool footerTermsShow;
  final String footerTerms;
  final bool amountInWords;
  final bool showComputerGenerated;

  const InvoiceTemplateSettingsData({
    this.template = InvoiceTemplateStyle.forestGreen,
    this.paperSize = InvoicePaperSize.a4,
    this.orientation = InvoiceOrientation.portrait,
    this.fields = const [],
    this.signatureShow = true,
    this.signatureMode = InvoiceSignatureMode.type,
    this.signatureImage = '',
    this.signatureName = '',
    this.signatureDesignation = 'Authorized Signatory',
    this.signatureLabel = 'For Shop',
    this.showStoreQr = true,
    this.storeQrUrl = '',
    this.storeQrCaption = 'Scan to order online',
    this.showUpiQr = false,
    this.upiId = '',
    this.upiCaption = 'Scan to pay via UPI',
    this.footerThanks = 'Thank you for your business!',
    this.footerTermsShow = true,
    this.footerTerms = '1. Goods once sold will not be taken back.\n2. Warranty claims require serial verification.',
    this.amountInWords = true,
    this.showComputerGenerated = true,
  });

  static bool isValidUpi(String value) => upiRegex.hasMatch(value.trim());

  InvoiceTemplateSettingsData copyWith({
    InvoiceTemplateStyle? template,
    InvoicePaperSize? paperSize,
    InvoiceOrientation? orientation,
    List<DocumentCustomField>? fields,
    bool? signatureShow,
    InvoiceSignatureMode? signatureMode,
    String? signatureImage,
    String? signatureName,
    String? signatureDesignation,
    String? signatureLabel,
    bool? showStoreQr,
    String? storeQrUrl,
    String? storeQrCaption,
    bool? showUpiQr,
    String? upiId,
    String? upiCaption,
    String? footerThanks,
    bool? footerTermsShow,
    String? footerTerms,
    bool? amountInWords,
    bool? showComputerGenerated,
  }) {
    return InvoiceTemplateSettingsData(
      template: template ?? this.template,
      paperSize: paperSize ?? this.paperSize,
      orientation: orientation ?? this.orientation,
      fields: fields ?? this.fields,
      signatureShow: signatureShow ?? this.signatureShow,
      signatureMode: signatureMode ?? this.signatureMode,
      signatureImage: signatureImage ?? this.signatureImage,
      signatureName: signatureName ?? this.signatureName,
      signatureDesignation: signatureDesignation ?? this.signatureDesignation,
      signatureLabel: signatureLabel ?? this.signatureLabel,
      showStoreQr: showStoreQr ?? this.showStoreQr,
      storeQrUrl: storeQrUrl ?? this.storeQrUrl,
      storeQrCaption: storeQrCaption ?? this.storeQrCaption,
      showUpiQr: showUpiQr ?? this.showUpiQr,
      upiId: upiId ?? this.upiId,
      upiCaption: upiCaption ?? this.upiCaption,
      footerThanks: footerThanks ?? this.footerThanks,
      footerTermsShow: footerTermsShow ?? this.footerTermsShow,
      footerTerms: footerTerms ?? this.footerTerms,
      amountInWords: amountInWords ?? this.amountInWords,
      showComputerGenerated:
          showComputerGenerated ?? this.showComputerGenerated,
    );
  }

  Map<String, dynamic> toJson() => {
        'template': template.name,
        'paper_size': paperSize.name,
        'orientation': orientation.name,
        'fields': fields.map((f) => f.toJson()).toList(),
        'signature_show': signatureShow,
        'signature_mode': signatureMode.name,
        'signature_image': signatureImage,
        'signature_name': signatureName,
        'signature_designation': signatureDesignation,
        'signature_label': signatureLabel,
        'show_store_qr': showStoreQr,
        'store_qr_url': storeQrUrl,
        'store_qr_caption': storeQrCaption,
        'show_upi_qr': showUpiQr,
        'upi_id': upiId,
        'upi_caption': upiCaption,
        'footer_thanks': footerThanks,
        'footer_terms_show': footerTermsShow,
        'footer_terms': footerTerms,
        'amount_in_words': amountInWords,
        'show_computer_generated': showComputerGenerated,
      };

  factory InvoiceTemplateSettingsData.fromJson(Map<String, dynamic> json) {
    final fieldsRaw = json['fields'];
    final fields = fieldsRaw is List
        ? fieldsRaw
            .whereType<Map>()
            .map((e) => DocumentCustomField.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <DocumentCustomField>[];
    return InvoiceTemplateSettingsData(
      template: InvoiceTemplateStyle.values.firstWhere(
        (e) => e.name == json['template'],
        orElse: () => InvoiceTemplateStyle.forestGreen,
      ),
      paperSize: InvoicePaperSize.values.firstWhere(
        (e) => e.name == json['paper_size'],
        orElse: () => InvoicePaperSize.a4,
      ),
      orientation: InvoiceOrientation.values.firstWhere(
        (e) => e.name == json['orientation'],
        orElse: () => InvoiceOrientation.portrait,
      ),
      fields: fields,
      signatureShow: json['signature_show'] as bool? ?? true,
      signatureMode: InvoiceSignatureMode.values.firstWhere(
        (e) => e.name == json['signature_mode'],
        orElse: () => InvoiceSignatureMode.type,
      ),
      signatureImage: json['signature_image']?.toString() ?? '',
      signatureName: json['signature_name']?.toString() ?? '',
      signatureDesignation:
          json['signature_designation']?.toString() ?? 'Authorized Signatory',
      signatureLabel: json['signature_label']?.toString() ?? 'For Shop',
      showStoreQr: json['show_store_qr'] as bool? ?? true,
      storeQrUrl: json['store_qr_url']?.toString() ?? '',
      storeQrCaption:
          json['store_qr_caption']?.toString() ?? 'Scan to order online',
      showUpiQr: json['show_upi_qr'] as bool? ?? false,
      upiId: json['upi_id']?.toString() ?? '',
      upiCaption: json['upi_caption']?.toString() ?? 'Scan to pay via UPI',
      footerThanks:
          json['footer_thanks']?.toString() ?? 'Thank you for your business!',
      footerTermsShow: json['footer_terms_show'] as bool? ?? true,
      footerTerms: json['footer_terms']?.toString() ??
          '1. Goods once sold will not be taken back.\n2. Warranty claims require serial verification.',
      amountInWords: json['amount_in_words'] as bool? ?? true,
      showComputerGenerated: json['show_computer_generated'] as bool? ?? true,
    );
  }
}

// ── Keyboard Shortcuts (23 React shortcuts with Mobile Hardware Keyboard parity)

enum ShortcutCategory {
  general('General'),
  navigation('Navigation'),
  billing('Billing & POS'),
  inventory('Inventory & Orders');

  final String label;

  const ShortcutCategory(this.label);
}

class KeyboardShortcutItem {
  final String id;
  final String label;
  final String description;
  final String defaultKey;
  final String currentKey;
  final ShortcutCategory category;
  final String? route;
  final bool allowInInputs;
  final bool isCustomizable;

  const KeyboardShortcutItem({
    required this.id,
    required this.label,
    required this.description,
    required this.defaultKey,
    required this.currentKey,
    required this.category,
    this.route,
    this.allowInInputs = false,
    this.isCustomizable = true,
  });

  KeyboardShortcutItem copyWith({String? currentKey}) => KeyboardShortcutItem(
        id: id,
        label: label,
        description: description,
        defaultKey: defaultKey,
        currentKey: currentKey ?? this.currentKey,
        category: category,
        route: route,
        allowInInputs: allowInInputs,
        isCustomizable: isCustomizable,
      );
}
