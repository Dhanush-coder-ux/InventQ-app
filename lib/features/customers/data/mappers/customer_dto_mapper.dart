import 'dart:convert';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../billing/data/models/customer_model.dart' as billing;
import '../../../sales/data/models/sale_record_model.dart';
import '../models/custom_field.dart';
import '../models/customer_ledger_model.dart';
import '../models/customer_model.dart';

/// Bidirectional DTO mapper translating between FastAPI `Hyperlocal-Customer-Service`
/// / `Hyperlocal-Order-Service` JSON payloads and Flutter customer/ledger/order models.
class CustomerDtoMapper {
  CustomerDtoMapper._();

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

  static String? _str(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    var s = value.toString().trim().replaceAll(' ', 'T');
    if (s.isEmpty) return null;
    if (s.contains('T') &&
        !s.endsWith('Z') &&
        !s.contains('+') &&
        !RegExp(r'\d-\d{2}:\d{2}$').hasMatch(s)) {
      final utcParsed = DateTime.tryParse('${s}Z');
      if (utcParsed != null) return utcParsed.toLocal();
    }
    return DateTime.tryParse(s)?.toLocal();
  }

  static CustomerModel fromBackendJson(
    Map<String, dynamic> json, {
    List<CustomFieldValue>? customFields,
  }) {
    final contactInfos = _asMap(json['contact_infos']);
    final locationInfos = _asMap(json['location_infos']);
    final creditInfos = _asMap(json['credit_infos'] ?? json['creditInfo']);
    final outstandingInfos = _asMap(json['outstanding_infos']);
    final datas = _asMap(json['datas']);
    final datasAddress = _asMap(datas['address']);

    final rawAddress = json['address'];
    final addressMap = rawAddress is Map
        ? _asMap(rawAddress)
        : (locationInfos.isNotEmpty ? locationInfos : datasAddress);

    final parsedAddress = addressMap.isNotEmpty
        ? CustomerAddress(
            fullAddress: _str(
                  addressMap['full_address'] ??
                      addressMap['fullAddress'] ??
                      addressMap['line1'],
                ) ??
                '',
            city: _str(addressMap['city'] ?? datas['city']) ?? '',
            state: _str(addressMap['state']) ?? '',
            country: _str(addressMap['country']) ?? 'India',
            zipcode: _str(
                  addressMap['zipcode'] ??
                      addressMap['zip_code'] ??
                      addressMap['postalCode'],
                ) ??
                '',
          )
        : CustomerAddress(fullAddress: rawAddress is String ? rawAddress : '');

    final creditLimit = _toDouble(
          creditInfos['limit'] ?? json['credit_limit'] ?? json['creditLimit'],
        ) ??
        0.0;
    final canHaveCredit = (json['can_have_credit'] as bool?) ??
        (creditInfos['enabled'] as bool?) ??
        creditLimit > 0;
    final creditTerms = _str(
          creditInfos['terms'] ?? datas['payment_cycle'] ?? json['credit_terms'],
        ) ??
        '7_DAYS';
    final creditNotes = _str(creditInfos['notes']);

    final outstanding = _toDouble(
          outstandingInfos['amount'] ??
              json['outstanding'] ??
              creditInfos['outstanding'] ??
              datas['outstanding_balance'] ??
              datas['outstanding'],
        ) ??
        0.0;

    final id = _str(json['id']) ?? '';
    final name = _str(
          json['name'] ??
              json['customer_name'] ??
              datas['name'] ??
              datas['full_name'] ??
              datas['customer_name'],
        ) ??
        'Customer';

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

    final isWalkIn = (json['is_walk_in'] ?? json['isWalkIn']) as bool? ??
        (id == 'walk-in' || name.toLowerCase() == 'walk-in customer');

    return CustomerModel(
      id: id,
      uiId: _str(json['ui_id'] ?? json['uiId'] ?? json['customer_ui_id']) ?? '',
      name: name,
      email: _str(contactInfos['email'] ?? json['email']),
      phone: _str(
        contactInfos['mobile_number'] ?? json['mobile_number'] ?? json['phone'],
      ),
      company: _str(datas['company'] ?? json['company']),
      customerType: _str(
            datas['customer_type'] ?? json['customer_type'] ?? json['customerType'],
          ) ??
          'Normal',
      gstNumber: _str(
        datas['gst_number'] ?? json['gst_number'] ?? json['gstNumber'],
      ),
      address: parsedAddress,
      creditInfo: CreditInfo(
        enabled: canHaveCredit,
        limit: creditLimit,
        terms: creditTerms,
        notes: creditNotes,
      ),
      outstanding: outstanding,
      totalSpent: _toDouble(
            json['total_spent'] ?? json['totalSpent'] ?? datas['total_spent'],
          ) ??
          0.0,
      isActive: (json['is_active'] ?? json['isActive']) as bool? ?? true,
      isWalkIn: isWalkIn,
      notes: _str(
        creditNotes ?? datas['additional_notes'] ?? json['notes'],
      ),
      createdAt: _parseDate(json['created_at'] ?? json['createdAt']),
      customFields: resolvedCustomFields,
    );
  }

  static Map<String, dynamic> toCreatePayload(
    CustomerModel customer, {
    required String shopId,
    List<CustomFieldDefinition> definitions = const [],
  }) {
    return _buildWritePayload(
      customer,
      shopId: shopId,
      definitions: definitions,
      isUpdate: false,
    );
  }

  static Map<String, dynamic> toUpdatePayload(
    CustomerModel customer, {
    required String shopId,
    List<CustomFieldDefinition> definitions = const [],
  }) {
    return _buildWritePayload(
      customer,
      shopId: shopId,
      definitions: definitions,
      isUpdate: true,
    );
  }

  static Map<String, dynamic> _buildWritePayload(
    CustomerModel customer, {
    required String shopId,
    required List<CustomFieldDefinition> definitions,
    required bool isUpdate,
  }) {
    final canHaveCredit =
        customer.creditInfo.enabled || customer.creditInfo.limit > 0;
    final contactInfos = <String, dynamic>{
      if (customer.email != null && customer.email!.trim().isNotEmpty)
        'email': customer.email!.trim(),
      if (customer.phone != null && customer.phone!.trim().isNotEmpty)
        'mobile_number': customer.phone!.trim(),
    };

    final defNameById = <String, String>{
      for (final d in definitions) d.id: d.fieldName,
    };
    final customFieldsPayload = <String, dynamic>{};
    for (final cf in customer.customFields) {
      if (cf.value.trim().isEmpty) continue;
      final key = defNameById[cf.fieldId] ?? cf.fieldId;
      customFieldsPayload[key] = cf.value.trim();
    }

    // Backend CustomerPaymentTermsEnums only accepts "7_DAYS" currently.
    const validTerms = '7_DAYS';
    final effectiveNotes = normalizeOptionalString(
      customer.creditInfo.notes ?? customer.notes,
    );
    final company = normalizeOptionalString(customer.company);
    final gstNumber = normalizeOptionalString(customer.gstNumber)?.toUpperCase();
    final customerType = customer.customerType.trim().isNotEmpty
        ? customer.customerType.trim()
        : 'Normal';

    return <String, dynamic>{
      if (isUpdate) 'id': customer.id,
      'shop_id': shopId,
      'name': customer.name.trim(),
      'contact_infos': contactInfos,
      'location_infos': {
        'full_address': customer.address.fullAddress.trim(),
        'zipcode': customer.address.zipcode.trim(),
        'country': customer.address.country.trim().isEmpty
            ? 'India'
            : customer.address.country.trim(),
        'state': customer.address.state.trim(),
      },
      'datas': <String, dynamic>{
        'customer_type': customerType,
        'company': ?company,
        'gst_number': ?gstNumber,
      },
      'can_have_credit': canHaveCredit,
      if (canHaveCredit)
        'credit_infos': {
          'limit': customer.creditInfo.limit,
          if (isUpdate) 'type': 'DIRECT',
          'terms': customer.creditInfo.terms.trim().toUpperCase() == validTerms
              ? validTerms
              : validTerms,
          'notes': ?effectiveNotes,
        },
      'custom_fields': customFieldsPayload,
    };
  }

  static List<LedgerPaymentInfo> extractPaymentInfos(dynamic source) {
    final result = <LedgerPaymentInfo>[];
    if (source == null) return result;

    if (source is List) {
      for (final item in source) {
        if (item is String && item.trim().isNotEmpty) {
          result.add(LedgerPaymentInfo(method: item.trim(), amount: 0.0));
        } else if (item is Map) {
          final map = _asMap(item);
          final method = _str(
            map['method'] ??
                map['mode'] ??
                map['type'] ??
                map['payment_method'] ??
                map['payment_mode'],
          );
          if (method != null) {
            result.add(
              LedgerPaymentInfo(
                method: method,
                amount: _toDouble(map['amount'] ?? map['value']) ?? 0.0,
              ),
            );
          } else {
            for (final entry in map.entries) {
              if (entry.value is Map) {
                final inner = _asMap(entry.value);
                result.add(
                  LedgerPaymentInfo(
                    method: entry.key,
                    amount: _toDouble(inner['amount'] ?? inner['value']) ?? 0.0,
                  ),
                );
              } else {
                result.add(
                  LedgerPaymentInfo(
                    method: entry.key,
                    amount: _toDouble(entry.value) ?? 0.0,
                  ),
                );
              }
            }
          }
        }
      }
      return result;
    }

    if (source is Map) {
      final map = _asMap(source);
      if (map['payments'] is List) {
        return extractPaymentInfos(map['payments']);
      }
      if (map.containsKey('amount') || map.containsKey('cleared_amount')) {
        result.add(
          LedgerPaymentInfo(
            method: _str(map['payment_method'] ?? map['method'] ?? map['mode']) ??
                'Other',
            amount: _toDouble(map['amount'] ?? map['cleared_amount']) ?? 0.0,
          ),
        );
      } else {
        for (final entry in map.entries) {
          if (entry.value is Map) {
            final inner = _asMap(entry.value);
            result.add(
              LedgerPaymentInfo(
                method: entry.key,
                amount: _toDouble(inner['amount'] ?? inner['value']) ?? 0.0,
              ),
            );
          } else {
            result.add(
              LedgerPaymentInfo(
                method: entry.key,
                amount: _toDouble(entry.value) ?? 0.0,
              ),
            );
          }
        }
      }
    }
    return result;
  }

  static CustomerLedgerEntry ledgerEntryFromBackendJson(
    Map<String, dynamic> json, {
    String? fallbackCustomerId,
  }) {
    final addInfos = _asMap(json['additional_infos']);
    final clearedInfos = _asMap(json['cleared_infos']);
    final paymentInfos = extractPaymentInfos(json['payment_infos']);

    final rawNotes = _str(addInfos['notes'] ?? json['notes']) ?? '';
    final lowerNotes = rawNotes.toLowerCase();
    final isInitial = (addInfos['is_initial'] as bool?) ??
        (json['is_initial'] as bool?) ??
        (lowerNotes.contains('billed (on credit)') ||
            lowerNotes.contains('billed on credit') ||
            lowerNotes.contains('initial payment') ||
            _str(addInfos['type'])?.toUpperCase() == 'INCREMENT');

    final outBefore = _toDouble(
          addInfos['outstanding_before'] ?? clearedInfos['outstanding_before'],
        ) ??
        0.0;
    final outAfter = _toDouble(
          addInfos['outstanding_after'] ??
              clearedInfos['outstanding_after'] ??
              json['outstanding_amount'],
        ) ??
        0.0;
    final delta = outBefore > outAfter ? (outBefore - outAfter) : 0.0;

    final clearedAmt = _toDouble(
          addInfos['cleared_amount'] ??
              addInfos['paid_amount'] ??
              json['cleared_amount'] ??
              json['amount'],
        ) ??
        (paymentInfos.isNotEmpty
            ? paymentInfos
                .where((p) => !p.method.toUpperCase().contains('CREDIT'))
                .fold<double>(0.0, (s, p) => s + p.amount)
            : delta);

    final primaryMethod = _str(
          json['payment_method'] ??
              json['method'] ??
              addInfos['payment_method'] ??
              (paymentInfos.isNotEmpty ? paymentInfos.first.method : null),
        ) ??
        'CASH';

    return CustomerLedgerEntry(
      id: _str(json['id'] ?? json['_id']) ??
          'led-${DateTime.now().microsecondsSinceEpoch}',
      customerId: _str(json['customer_id'] ?? fallbackCustomerId) ?? '',
      type: (_str(json['type'] ?? addInfos['type']) ?? 'PAYMENT').toUpperCase(),
      invoiceNo: _str(
        addInfos['invoice_no'] ??
            json['invoice_no'] ??
            json['reference_no'] ??
            json['ref_no'] ??
            addInfos['entity_id'] ??
            json['entity_id'],
      ),
      entityId: _str(json['entity_id'] ?? addInfos['entity_id']),
      entityName: _str(json['entity_name'] ?? addInfos['entity_name']),
      clearedAmount: clearedAmt,
      paidAmount: _toDouble(addInfos['paid_amount'] ?? json['paid_amount']) ??
          clearedAmt,
      totalAmount: _toDouble(addInfos['total_amount'] ?? json['total_amount']),
      invoiceOutstanding: _toDouble(
        addInfos['invoice_outstanding'] ?? json['invoice_outstanding'],
      ),
      outstandingBefore: outBefore,
      outstandingAfter: outAfter,
      paymentMethod: primaryMethod.toUpperCase(),
      paymentInfos: paymentInfos,
      notes: rawNotes,
      isInitial: isInitial,
      createdAt: _parseDate(
            json['created_at'] ?? json['date'] ?? addInfos['timestamp'],
          ) ??
          DateTime.now(),
    );
  }

  static SaleRecordModel saleOrderFromBackendJson(
    Map<String, dynamic> json, {
    CustomerModel? fallbackCustomer,
  }) {
    final calc = _asMap(json['calculation_infos']);
    final itemInfos = _asMap(json['item_infos']);
    final additional = _asMap(json['additional_infos']);
    final rawPayments = extractPaymentInfos(json['payment_infos']);

    final paymentMap = <String, double>{};
    for (final p in rawPayments) {
      paymentMap[p.method] = (paymentMap[p.method] ?? 0.0) + p.amount;
    }

    final rawItems = (json['items'] ?? itemInfos['items'] ?? const []) as List?;
    final items = (rawItems ?? const [])
        .whereType<Map>()
        .map((m) => SaleItemModel.fromJson(_asMap(m)))
        .toList();

    final returns = <SaleReturnRecordModel>[];
    final rawReturns = (json['returns'] ?? const []) as List?;
    for (final raw in (rawReturns ?? const []).whereType<Map>()) {
      final r = _asMap(raw);
      final rPayList = extractPaymentInfos(r['payment_infos']);
      final rItems = (r['items'] as List?) ?? const [];
      final itemNames = rItems
          .whereType<Map>()
          .map((im) => _str(_asMap(im)['name'] ?? _asMap(im)['product_name']))
          .whereType<String>()
          .toList();
      final totalRet = _toDouble(r['total_return_cost'] ?? r['total_cost']) ??
          rPayList.fold<double>(0.0, (s, p) => s + p.amount);
      final isExch = (_str(r['type'] ?? r['mode'])?.toUpperCase() == 'EXCHANGE');
      double creditPaid = 0.0;
      double nonCreditPaid = 0.0;
      for (final p in rPayList) {
        if (p.method.toUpperCase().contains('CREDIT')) {
          creditPaid += p.amount;
        } else {
          nonCreditPaid += p.amount;
        }
      }
      returns.add(
        SaleReturnRecordModel(
          id: _str(r['id']) ?? '',
          returnUiId: _str(r['ui_id'] ?? r['return_ui_id']) ?? '',
          date: _parseDate(r['created_at'] ?? r['date']) ?? DateTime.now(),
          mode: isExch ? 'exchange' : 'refund',
          amount: _toDouble(r['amount']) ?? totalRet,
          replacementAmount:
              _toDouble(r['replacement_amount'] ?? r['total_replacement_amount']) ??
                  0.0,
          creditAddedAmount: _toDouble(r['credit_added_amount']) ??
              (isExch ? creditPaid : 0.0),
          nonCreditPaidAmount: _toDouble(r['non_credit_paid_amount']) ??
              (isExch ? nonCreditPaid : 0.0),
          paymentMode: _str(r['payment_mode']) ??
              (rPayList.isNotEmpty ? rPayList.first.method : 'CASH'),
          reason: _str(r['reason']) ?? '',
          returnedItemNames: itemNames,
        ),
      );
    }

    final rawExchanges = (json['exchanges'] ?? const []) as List?;
    for (final raw in (rawExchanges ?? const []).whereType<Map>()) {
      final ex = _asMap(raw);
      final exPayList = extractPaymentInfos(ex['payment_infos']);

      double repVal = _toDouble(ex['total_replacement_amount']) ?? 0.0;
      final repItems =
          (ex['replaced_items'] ?? ex['replacement_items']) as List? ?? const [];
      if (repVal == 0.0 && repItems.isNotEmpty) {
        for (final rm in repItems.whereType<Map>()) {
          final m = _asMap(rm);
          final q = _toDouble(m['entered_qty'] ?? m['quantity']) ?? 1.0;
          repVal += _toDouble(m['total_amount']) ??
              ((_toDouble(m['sell_price']) ?? 0.0) * q);
        }
      }

      double retVal = _toDouble(ex['total_exchanged_amount']) ?? 0.0;
      final hasExplicitRetVal = retVal > 0.0;
      final retItems =
          (ex['items'] ?? ex['exchange_items'] ?? ex['returned_items']) as List? ??
              const [];
      final itemNames = <String>[];
      for (final rm in retItems.whereType<Map>()) {
        final m = _asMap(rm);
        final nm = _str(m['name'] ?? m['product_name']);
        if (nm != null) itemNames.add(nm);
        if (!hasExplicitRetVal) {
          final q = _toDouble(m['quantity']) ?? 1.0;
          retVal += _toDouble(m['exchange_amount'] ?? m['total_amount']) ??
              ((_toDouble(m['sell_price']) ?? 0.0) * q);
        }
      }

      double creditPaid = 0.0;
      double nonCreditPaid = 0.0;
      for (final p in exPayList) {
        if (p.method.toUpperCase().contains('CREDIT')) {
          creditPaid += p.amount;
        } else {
          nonCreditPaid += p.amount;
        }
      }

      returns.add(
        SaleReturnRecordModel(
          id: _str(ex['id']) ?? '',
          returnUiId: _str(ex['ui_id']) ?? '',
          date: _parseDate(ex['created_at'] ?? ex['date']) ?? DateTime.now(),
          mode: 'exchange',
          amount: retVal,
          replacementAmount: repVal,
          creditAddedAmount: creditPaid,
          nonCreditPaidAmount: nonCreditPaid,
          paymentMode: exPayList.isNotEmpty ? exPayList.first.method : 'CASH',
          reason: _str(ex['reason']) ?? '',
          returnedItemNames: itemNames,
        ),
      );
    }

    final totalPayable = _toDouble(
          json['total_sellprice'] ??
              calc['total'] ??
              calc['payable'] ??
              itemInfos['total_order_amount'] ??
              json['total_amount'] ??
              json['grand_total'],
        ) ??
        0.0;
    final totalTaxable = _toDouble(calc['taxable_amount'] ?? calc['subtotal']) ??
        totalPayable;
    final totalGst = _toDouble(calc['gst_amount']) ?? 0.0;
    final totalQty = _toDouble(calc['total_quantity']) ??
        items.fold<double>(0.0, (sum, i) => sum + i.quantity);

    final totals = BillTotals(
      baseSubtotal: _toDouble(calc['base_subtotal']) ?? totalPayable,
      subtotal: _toDouble(calc['subtotal']) ?? totalPayable,
      productDiscountTotal: _toDouble(calc['product_discount_total']) ?? 0.0,
      lineDiscountTotal: _toDouble(calc['line_discount_total']) ?? 0.0,
      billDiscountTotal: _toDouble(calc['bill_discount_total']) ?? 0.0,
      totalDiscountGiven: _toDouble(calc['total_discount_given']) ?? 0.0,
      totalTaxable: totalTaxable,
      totalGst: totalGst,
      gross: _toDouble(calc['gross']) ?? totalPayable,
      roundOff: _toDouble(calc['round_off']) ?? 0.0,
      payable: totalPayable,
      totalMrp: _toDouble(calc['total_mrp']) ?? totalPayable,
      totalSavings: _toDouble(calc['customer_savings']) ?? 0.0,
      totalQty: totalQty,
    );

    final custMap = _asMap(json['customer_infos'] ?? json['customer']);
    billing.CustomerModel? billingCustomer;
    if (custMap.isNotEmpty) {
      billingCustomer = billing.CustomerModel.fromJson(custMap);
    } else if (fallbackCustomer != null) {
      billingCustomer = billing.CustomerModel(
        id: fallbackCustomer.id,
        uiId: fallbackCustomer.uiId,
        name: fallbackCustomer.name,
        phone: fallbackCustomer.phone ?? '',
        email: fallbackCustomer.email,
        address: fallbackCustomer.address.formatted,
        outstanding: fallbackCustomer.outstanding,
        creditLimit:
            fallbackCustomer.creditInfo.enabled ? fallbackCustomer.creditInfo.limit : 0.0,
        totalSpent: fallbackCustomer.totalSpent,
        isWalkIn: fallbackCustomer.isWalkIn,
      );
    }

    return SaleRecordModel(
      id: _str(json['id']) ?? '',
      uiId: _str(json['ui_id'] ?? json['invoice_no']) ?? '',
      date: _parseDate(json['created_at'] ?? json['date']) ?? DateTime.now(),
      status: _str(json['status']) ?? 'Completed',
      origin: _str(json['origin'] ?? json['order_origin']) ?? 'OFFLINE',
      billingType: _str(json['billing_type']) ?? 'BILL',
      customer: billingCustomer,
      items: items,
      calculationInfos: totals,
      paymentInfos: paymentMap,
      returns: returns,
      additionalInfos: additional,
    );
  }

  static CustomFieldDefinition customFieldDefFromJson(Map<String, dynamic> json) {
    return CustomFieldDefinition.fromJson(json);
  }

  static CustomFieldValue customFieldValueFromJson(Map<String, dynamic> json) {
    return CustomFieldValue.fromJson(json);
  }
}
