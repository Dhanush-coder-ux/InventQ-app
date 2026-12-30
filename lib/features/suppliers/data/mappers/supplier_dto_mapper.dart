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
    final contactName = _str(json['contact_person_name']);
    final contactPerson = contactName != null
        ? SupplierContactPerson(
            name: contactName,
            email: _str(json['contact_person_email']),
            mobileNumber: _str(json['contact_person_phone']),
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
      name: _str(json['name']) ?? 'Unknown Supplier',
      phone: _str(json['phone'] ?? json['mobile_number']) ?? '',
      email: _str(json['email']),
      gstNumber: _str(
        json['gst_number'] ?? json['gst_no'] ?? json['gstNumber'],
      ),
      type: SupplierType.fromString(_str(json['category'] ?? json['type'])),
      address: SupplierAddress(
        fullAddress: _str(json['address']) ?? '',
        city: _str(json['city']) ?? '',
        state: _str(json['state']) ?? '',
        country: _str(json['country']) ?? 'India',
        zipcode: _str(json['zipcode'] ?? json['zip_code']) ?? '',
      ),
      contactPerson: contactPerson,
      internalNotes: _str(json['internal_notes']),
      outstanding: extractOutstanding(json, statsJson: statsJson),
      totalPurchasesCount:
          _toInt(
            statsJson?['total_purchases_count'] ??
                statsJson?['total_purchases'] ??
                json['total_purchases_count'],
          ) ??
          0,
      totalPurchasedAmount:
          _toDouble(
            statsJson?['total_purchased_amount'] ??
                statsJson?['total_amount'] ??
                json['total_purchased_amount'],
          ) ??
          0.0,
      totalPaidAmount:
          _toDouble(
            statsJson?['total_paid_amount'] ??
                statsJson?['total_paid'] ??
                json['total_paid_amount'],
          ) ??
          0.0,
      isActive: json['is_active'] != false,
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
    final city = supplier.address.city.trim();
    if (!isUpdate && city.isEmpty) {
      throw ArgumentError('Supplier city is required.');
    }
    final phone = supplier.phone.trim();
    final email = supplier.email?.trim() ?? '';
    if (!isUpdate && phone.isEmpty && email.isEmpty) {
      throw ArgumentError(
        'Provide at least a supplier phone number or email address.',
      );
    }

    final cp = supplier.contactPerson;
    final hasContactPerson = cp != null && !cp.isEmpty;
    final cpPhone = hasContactPerson
        ? ((cp.mobileNumber ?? '').trim().isNotEmpty
              ? cp.mobileNumber!.trim()
              : phone)
        : '';
    final cpEmail = hasContactPerson
        ? ((cp.email ?? '').trim().isNotEmpty ? cp.email!.trim() : email)
        : '';
    if (hasContactPerson && cpPhone.isEmpty && cpEmail.isEmpty) {
      throw ArgumentError(
        'Provide a contact person phone or email when a contact person is set.',
      );
    }

    return <String, dynamic>{
      if (!isUpdate) 'shop_id': shopId,
      'name': supplier.name.trim(),
      if (city.isNotEmpty) 'city': city,
      'category': supplier.type.label,
      if (phone.isNotEmpty) 'phone': phone,
      if (email.isNotEmpty) 'email': email,
      if (hasContactPerson) ...{
        'contact_person_name': cp.name.trim(),
        'contact_person_phone': cpPhone.isEmpty ? null : cpPhone,
        'contact_person_email': cpEmail.isEmpty ? null : cpEmail,
      },
      if ((supplier.internalNotes ?? '').trim().isNotEmpty)
        'internal_notes': supplier.internalNotes!.trim(),
      if ((supplier.gstNumber ?? '').trim().isNotEmpty)
        'gst_number': supplier.gstNumber!.trim().toUpperCase(),
      if (supplier.address.fullAddress.trim().isNotEmpty)
        'address': supplier.address.fullAddress.trim(),
      'is_active': isUpdate ? supplier.isActive : true,
    };
  }

  static List<SupplierLedgerEntry> ledgerEntriesFromBackend(
    List<dynamic> rawEntries, {
    required String supplierId,
  }) {
    final mapped = rawEntries.whereType<Map>().map((raw) {
      final json = _asMap(raw);
      final rawType = (_str(json['type']) ?? '').toUpperCase();
      final notes = _str(json['note'] ?? json['notes']) ?? '';
      final lowerNotes = notes.toLowerCase();
      final rawMethod = (_str(json['payment_method'] ?? json['method']) ?? '')
          .toUpperCase();
      final entityName = (_str(json['entity_name']) ?? '').toLowerCase();

      var amount =
          _toDouble(
            json['cleared_amount'] ?? json['paid_amount'] ?? json['amount'],
          ) ??
          0.0;
      final outstandingAmt = _toDouble(
        json['outstanding_amount'] ?? json['remaining_amount'],
      );

      final isReturn =
          rawType == 'PURCHASE_RETURN' ||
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
        entryType =
            (rawMethod == 'ADJUSTED' || lowerNotes.contains('adjusted against'))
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

      final explicitEntryType = (_str(json['entry_type']) ?? '').toUpperCase();
      if (explicitEntryType == 'PAYMENT') {
        entryType = SupplierLedgerEntryType.payment;
      } else if (explicitEntryType == 'PURCHASE' ||
          explicitEntryType == 'PURCHASE_CREATED') {
        entryType = SupplierLedgerEntryType.purchase;
      } else if (explicitEntryType == 'PURCHASE_RETURN') {
        entryType = SupplierLedgerEntryType.purchaseReturnAdjusted;
      }

      final uuidRe = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        caseSensitive: false,
      );
      String? nonUuidStr(dynamic v) {
        final s = _str(v);
        return (s == null || uuidRe.hasMatch(s)) ? null : s;
      }

      final refNo =
          nonUuidStr(json['purchase_ui_id']) ??
          nonUuidStr(json['ui_id']) ??
          nonUuidStr(json['reference_no']) ??
          nonUuidStr(json['invoice_no']) ??
          nonUuidStr(json['ref_no']) ??
          nonUuidStr(json['entity_id']) ??
          nonUuidStr(json['purchase_id']) ??
          '';

      return SupplierLedgerEntry(
        id:
            _str(json['id'] ?? json['_id']) ??
            'sled-${DateTime.now().microsecondsSinceEpoch}',
        supplierId: _str(json['supplier_id']) ?? supplierId,
        purchaseId: _str(json['purchase_id'] ?? json['entity_id']),
        referenceNo: refNo,
        type: entryType,
        amount:
            entryType == SupplierLedgerEntryType.purchase ||
                entryType == SupplierLedgerEntryType.poReceipt
            ? (outstandingAmt ?? amount)
            : amount,
        adjustedAmount:
            entryType == SupplierLedgerEntryType.purchaseReturnAdjusted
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
