import 'dart:convert';
import '../../../customers/data/models/custom_field.dart';
import '../models/supplier_ledger_model.dart';
import '../models/supplier_model.dart';

/// Bidirectional DTO mapper translating between FastAPI `Hyperlocal-Supplier-Service`
/// payloads and Flutter [SupplierModel] / [SupplierLedgerEntry] models.
class SupplierDtoMapper {
  SupplierDtoMapper._();

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {}
    }
    return const {};
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim());
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  static String? _str(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }

  static DateTime _parseDate(dynamic value) {
    if (value is DateTime) return value;
    if (value == null) return DateTime.now();
    var s = value.toString().trim().replaceAll(' ', 'T');
    if (s.isEmpty) return DateTime.now();
    if (s.contains('T') &&
        !s.endsWith('Z') &&
        !s.contains('+') &&
        !RegExp(r'\d-\d{2}:\d{2}$').hasMatch(s)) {
      final utcParsed = DateTime.tryParse('${s}Z');
      if (utcParsed != null) return utcParsed.toLocal();
    }
    return DateTime.tryParse(s)?.toLocal() ?? DateTime.now();
  }

  static double extractOutstanding(
    Map<String, dynamic> sup, {
    Map<String, dynamic>? statsJson,
  }) {
    final rawOutInfos = sup['outstanding_infos'];
    if (rawOutInfos is num) return rawOutInfos.toDouble();
    final outInfosMap = _asMap(rawOutInfos);
    final datas = _asMap(sup['datas']);
    final candidates = [
      outInfosMap['amount'],
      sup['outstanding'],
      sup['outstanding_amount'],
      datas['outstanding_balance'],
      datas['outstanding'],
      statsJson?['total_outstandings'],
      statsJson?['total_outstanding'],
    ];
    for (final c in candidates) {
      final parsed = _toDouble(c);
      if (parsed != null) return parsed;
    }
    return 0.0;
  }

  static SupplierModel fromBackendJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? statsJson,
    List<CustomFieldValue>? customFields,
  }) {
    final datas = _asMap(json['datas']);
    final additionalInfos = _asMap(json['additional_infos']);
    final mergedAdditional = additionalInfos.isNotEmpty ? additionalInfos : datas;

    final contactLegacy = _asMap(json['contact_info']);
    final bizContact = _asMap(json['contact_infos']);
    final personContact = _asMap(json['contact_person_infos']);
    final loc = _asMap(
      json['location_infos'] ?? datas['address'] ?? json['address'],
    );

    final rawType = _str(
      mergedAdditional['type'] ??
          bizContact['type'] ??
          personContact['type'] ??
          contactLegacy['type'] ??
          json['type'],
    );

    final contactName = _str(
      personContact['name'] ?? contactLegacy['contact_person'],
    );
    final contactPerson = contactName != null
        ? SupplierContactPerson(
            name: contactName,
            designation: _str(
              personContact['designation'] ?? contactLegacy['designation'],
            ),
            email: _str(personContact['email'] ?? contactLegacy['email']),
            mobileNumber: _str(
              personContact['mobile_number'] ?? contactLegacy['mobile_number'],
            ),
          )
        : null;

    List<CustomFieldValue> resolvedCustomFields = customFields ?? const [];
    if (customFields == null) {
      final rawCf = json['custom_fields'] ?? json['customFields'];
      if (rawCf is List) {
        resolvedCustomFields = rawCf
            .whereType<Map>()
            .map((e) => CustomFieldValue.fromJson(_asMap(e)))
            .toList();
      } else if (rawCf is Map) {
        resolvedCustomFields = rawCf.entries
            .map(
              (e) => CustomFieldValue(
                fieldId: e.key.toString(),
                label: e.key.toString(),
                value: e.value?.toString() ?? '',
              ),
            )
            .toList();
      }
    }

    return SupplierModel(
      id: _str(json['id']) ?? '',
      uiId: _str(json['ui_id'] ?? json['uiId']) ?? '',
      name: _str(
            json['name'] ??
                mergedAdditional['supplier_name'] ??
                datas['supplier_name'],
          ) ??
          'Unknown Supplier',
      phone: _str(
            bizContact['mobile_number'] ??
                json['mobile_number'] ??
                contactLegacy['mobile_number'] ??
                json['phone'],
          ) ??
          '',
      email: _str(bizContact['email'] ?? json['email']),
      gstNumber: _str(json['gst_no'] ?? json['gst_number'] ?? json['gstNumber']),
      type: SupplierType.fromString(rawType),
      address: SupplierAddress(
        fullAddress: _str(
              loc['full_address'] ?? loc['fullAddress'] ?? loc['address'],
            ) ??
            '',
        city: _str(loc['city'] ?? mergedAdditional['city'] ?? datas['city']) ??
            '',
        state: _str(loc['state']) ?? '',
        country: _str(loc['country']) ?? 'India',
        zipcode: _str(loc['zipcode'] ?? loc['zip_code']) ?? '',
      ),
      contactPerson: contactPerson,
      internalNotes: _str(
        mergedAdditional['internal_notes'] ??
            datas['internal_notes'] ??
            json['notes'],
      ),
      outstanding: extractOutstanding(json, statsJson: statsJson),
      totalPurchasesCount: _toInt(
            statsJson?['total_purchases_count'] ??
                statsJson?['total_purchases'] ??
                json['total_purchases_count'],
          ) ??
          0,
      totalPurchasedAmount: _toDouble(
            statsJson?['total_purchased_amount'] ??
                statsJson?['total_amount'] ??
                json['total_purchased_amount'],
          ) ??
          0.0,
      totalPaidAmount: _toDouble(
            statsJson?['total_paid_amount'] ??
                statsJson?['total_paid'] ??
                json['total_paid_amount'],
          ) ??
          0.0,
      customFields: resolvedCustomFields,
      createdAt: _parseDate(json['created_at'] ?? json['createdAt']),
      updatedAt: _parseDate(json['updated_at'] ?? json['updatedAt']),
    );
  }

  static Map<String, dynamic> toCreatePayload(
    SupplierModel supplier, {
    required String shopId,
    List<CustomFieldDefinition> definitions = const [],
  }) {
    return _buildWritePayload(
      supplier,
      shopId: shopId,
      definitions: definitions,
      isUpdate: false,
    );
  }

  static Map<String, dynamic> toUpdatePayload(
    SupplierModel supplier, {
    required String shopId,
    List<CustomFieldDefinition> definitions = const [],
  }) {
    return _buildWritePayload(
      supplier,
      shopId: shopId,
      definitions: definitions,
      isUpdate: true,
    );
  }

  static Map<String, dynamic> _buildWritePayload(
    SupplierModel supplier, {
    required String shopId,
    required List<CustomFieldDefinition> definitions,
    required bool isUpdate,
  }) {
    final supplierEmail =
        (supplier.email != null && supplier.email!.trim().isNotEmpty)
            ? supplier.email!.trim()
            : null;
    final supplierPhone =
        supplier.phone.trim().isNotEmpty ? supplier.phone.trim() : null;

    final contactInfos = <String, dynamic>{
      'email': ?supplierEmail,
      'mobile_number': ?supplierPhone,
      'type': supplier.type.label,
    };

    // Backend supplier_handler.py requires email or mobile_number whenever
    // contact_person_infos is supplied, so fall back to supplier contact info.
    Map<String, dynamic>? contactPersonPayload;
    final cp = supplier.contactPerson;
    if (cp != null && !cp.isEmpty) {
      final cpEmail = (cp.email != null && cp.email!.trim().isNotEmpty)
          ? cp.email!.trim()
          : supplierEmail;
      final cpMobile =
          (cp.mobileNumber != null && cp.mobileNumber!.trim().isNotEmpty)
              ? cp.mobileNumber!.trim()
              : supplierPhone;
      contactPersonPayload = {
        'name': cp.name.trim(),
        'email': ?cpEmail,
        'mobile_number': ?cpMobile,
      };
    }

    final defNameById = <String, String>{
      for (final d in definitions) d.id: d.fieldName,
    };
    final customFieldsPayload = <String, dynamic>{};
    for (final cf in supplier.customFields) {
      if (cf.value.trim().isEmpty) continue;
      final key = defNameById[cf.fieldId] ?? cf.fieldId;
      customFieldsPayload[key] = cf.value.trim();
    }

    return <String, dynamic>{
      if (isUpdate) 'id': supplier.id,
      'shop_id': shopId,
      'name': supplier.name.trim(),
      if (supplier.gstNumber != null && supplier.gstNumber!.trim().isNotEmpty)
        'gst_no': supplier.gstNumber!.trim().toUpperCase(),
      'contact_infos': contactInfos,
      'location_infos': {
        'zipcode': supplier.address.zipcode.trim(),
        'country': supplier.address.country.trim().isEmpty
            ? 'India'
            : supplier.address.country.trim(),
        'state': supplier.address.state.trim(),
        'full_address': supplier.address.fullAddress.trim(),
        if (supplier.address.city.trim().isNotEmpty)
          'city': supplier.address.city.trim(),
      },
      'contact_person_infos': ?contactPersonPayload,
      'additional_infos': {
        'internal_notes': supplier.internalNotes ?? '',
        'type': supplier.type.label,
        'city': supplier.address.city.trim(),
      },
      'custom_fields': customFieldsPayload,
    };
  }

  static List<SupplierLedgerEntry> ledgerEntriesFromBackend(
    List<dynamic> rawEntries, {
    required String supplierId,
  }) {
    final mapped = rawEntries.whereType<Map>().map((raw) {
      final json = _asMap(raw);
      final rawType = (_str(json['type']) ?? '').toUpperCase();
      final notes = _str(json['notes']) ?? '';
      final lowerNotes = notes.toLowerCase();
      final rawMethod =
          (_str(json['payment_method'] ?? json['method']) ?? '').toUpperCase();
      final entityName = (_str(json['entity_name']) ?? '').toLowerCase();

      var amount = _toDouble(json['cleared_amount'] ?? json['amount']) ?? 0.0;
      final outstandingAmt = _toDouble(json['outstanding_amount']);

      final isReturn = rawType == 'PURCHASE_RETURN' ||
          rawType == 'REFUND' ||
          rawType == 'REFUNDED' ||
          entityName.contains('return') ||
          entityName.contains('refund') ||
          lowerNotes.contains('purchase return') ||
          lowerNotes.contains('refund') ||
          rawMethod.contains('RETURN') ||
          rawMethod.contains('REFUND') ||
          rawMethod == 'ADJUSTED';

      if (amount == 0.0 && isReturn && notes.isNotEmpty) {
        final fallback = SupplierLedgerCalculator.parseFallbackRefundFromNotes(
          notes,
        );
        if (fallback > 0) amount = fallback;
      }

      SupplierLedgerEntryType entryType;
      if (isReturn) {
        entryType = (rawMethod == 'ADJUSTED' ||
                lowerNotes.contains('adjusted against'))
            ? SupplierLedgerEntryType.purchaseReturnAdjusted
            : SupplierLedgerEntryType.purchaseReturnRefund;
      } else if (rawType == 'INCREMENT') {
        entryType = lowerNotes.contains('grn') || lowerNotes.contains('receipt')
            ? SupplierLedgerEntryType.poReceipt
            : (lowerNotes.contains('created') ||
                    entityName.contains('purchase'))
                ? SupplierLedgerEntryType.purchase
                : SupplierLedgerEntryType.balanceIncrement;
      } else if (rawType == 'DIRECT') {
        entryType = SupplierLedgerEntryType.balanceDirectSet;
      } else if (rawType == 'DECREMENT' &&
          !entityName.contains('purchase') &&
          _str(json['invoice_no']) == null &&
          _str(json['entity_id']) == null) {
        entryType = SupplierLedgerEntryType.balanceDecrement;
      } else {
        entryType = SupplierLedgerEntryType.payment;
      }

      final refNo = _str(
            json['reference_no'] ??
                json['invoice_no'] ??
                json['ref_no'] ??
                json['entity_id'],
          ) ??
          '—';

      return SupplierLedgerEntry(
        id: _str(json['id'] ?? json['_id']) ??
            'sled-${DateTime.now().microsecondsSinceEpoch}',
        supplierId: _str(json['supplier_id']) ?? supplierId,
        purchaseId: _str(json['purchase_id'] ?? json['entity_id']),
        referenceNo: refNo,
        type: entryType,
        amount: entryType == SupplierLedgerEntryType.purchase ||
                entryType == SupplierLedgerEntryType.poReceipt
            ? (outstandingAmt ?? amount)
            : amount,
        adjustedAmount: entryType ==
                SupplierLedgerEntryType.purchaseReturnAdjusted
            ? amount
            : 0.0,
        cashRefundAmount:
            entryType == SupplierLedgerEntryType.purchaseReturnRefund
                ? amount
                : 0.0,
        paymentMethod: rawMethod.isEmpty ? null : rawMethod,
        transactionRef: _str(json['transaction_ref']),
        runningInvoiceBalance: outstandingAmt,
        notes: notes.isEmpty ? null : notes,
        timestamp: _parseDate(json['created_at'] ?? json['date']),
      );
    }).toList();

    return SupplierLedgerCalculator.computeRunningBalances(mapped);
  }
}
