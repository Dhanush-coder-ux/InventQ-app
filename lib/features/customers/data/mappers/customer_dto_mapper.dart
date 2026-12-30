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
    Map<String, dynamic>? statsJson,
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

    final parsedAddress = CustomerAddress(
      fullAddress: addressMap.isNotEmpty
          ? (_str(
                  addressMap['full_address'] ??
                      addressMap['fullAddress'] ??
                      addressMap['line1'],
                ) ??
                '')
          : (rawAddress is String ? rawAddress : ''),
      city: _str(addressMap['city'] ?? datas['city'] ?? json['city']) ?? '',
      state: _str(addressMap['state'] ?? json['state']) ?? '',
      country: _str(addressMap['country'] ?? json['country']) ?? 'India',
      zipcode:
          _str(
            addressMap['zipcode'] ??
                addressMap['zip_code'] ??
                addressMap['postalCode'] ??
                json['pincode'],
          ) ??
          '',
    );

    final creditLimit =
        _toDouble(
          creditInfos['limit'] ?? json['credit_limit'] ?? json['creditLimit'],
        ) ??
        0.0;
    final canHaveCredit =
        (json['credit_enabled'] as bool?) ??
        (json['can_have_credit'] as bool?) ??
        (creditInfos['enabled'] as bool?) ??
        creditLimit > 0;
    final creditTerms =
        _str(
          creditInfos['terms'] ??
              json['payment_terms'] ??
              datas['payment_cycle'] ??
              json['credit_terms'],
        ) ??
        '7_DAYS';
    final creditNotes = _str(creditInfos['notes']);

    final outstanding =
        _toDouble(
          outstandingInfos['amount'] ??
              json['outstanding'] ??
              creditInfos['outstanding'] ??
              statsJson?['total_outstanding'] ??
              datas['outstanding_balance'] ??
              datas['outstanding'],
        ) ??
        0.0;

    final id = _str(json['id']) ?? '';
    final name =
        _str(
          json['full_name'] ??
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

    final isWalkIn =
        (json['is_walk_in'] ?? json['isWalkIn']) as bool? ??
        (id == 'walk-in' || name.toLowerCase() == 'walk-in customer');

    return CustomerModel(
      id: id,
      uiId: _str(json['ui_id'] ?? json['uiId'] ?? json['customer_ui_id']) ?? '',
      name: name,
      email: _str(json['email'] ?? contactInfos['email']),
      phone: _str(
        json['phone'] ?? contactInfos['mobile_number'] ?? json['mobile_number'],
      ),
      company: _str(json['company'] ?? datas['company']),
      customerType:
          _str(json['customer_type'] ?? datas['customer_type']) ?? 'Normal',
      gstNumber: _str(json['gst_number'] ?? datas['gst_number']),
      address: parsedAddress,
      creditInfo: CreditInfo(
        enabled: canHaveCredit,
        limit: creditLimit,
        terms: creditTerms,
        notes: creditNotes,
      ),
      outstanding: outstanding,
      totalSpent:
          _toDouble(
            json['total_spent'] ??
                statsJson?['total_spent'] ??
                datas['total_spent'],
          ) ??
          0.0,
      isActive: (json['is_active'] ?? json['isActive']) as bool? ?? true,
      isWalkIn: isWalkIn,
      notes: _str(creditNotes ?? json['notes']),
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
    final city = customer.address.city.trim();

    if (!isUpdate && city.isEmpty) {
      throw ArgumentError('Customer city is required.');
    }
    if (customer.name.trim().isEmpty) {
      throw ArgumentError('Customer name is required.');
    }
    final email = customer.email?.trim() ?? '';
    final phone = customer.phone?.trim() ?? '';
    if (!isUpdate && email.isEmpty && phone.isEmpty) {
      throw ArgumentError('Provide at least a customer email or phone number.');
    }
    if (canHaveCredit && customer.creditInfo.limit <= 0) {
      throw ArgumentError(
        'Credit limit must be greater than 0 when credit is enabled.',
      );
    }

    const validTerms = {'7_DAYS', '15_DAYS', '30_DAYS', '45_DAYS', '90_DAYS'};
    var terms = customer.creditInfo.terms.trim().toUpperCase().replaceAll(
      ' ',
      '_',
    );
    if (!validTerms.contains(terms)) terms = '7_DAYS';

    final notes = normalizeOptionalString(
      customer.creditInfo.notes ?? customer.notes,
    );
    final address = customer.address.fullAddress.trim();
    final pincode = customer.address.zipcode.trim();

    return <String, dynamic>{
      if (!isUpdate) 'shop_id': shopId,
      'full_name': customer.name.trim(),
      if (email.isNotEmpty) 'email': email,
      if (phone.isNotEmpty) 'phone': phone,
      if (city.isNotEmpty) 'city': city,
      if (address.isNotEmpty) 'address': address,
      if (pincode.isNotEmpty) 'pincode': pincode,
      'credit_enabled': canHaveCredit,
      if (canHaveCredit) 'credit_limit': customer.creditInfo.limit,
      if (canHaveCredit) 'payment_terms': terms,
      'internal_notes': ?notes,
      'is_active': customer.isActive,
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
            method:
                _str(map['payment_method'] ?? map['method'] ?? map['mode']) ??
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

    final rawNotes =
        _str(addInfos['notes'] ?? json['note'] ?? json['notes']) ?? '';
    final lowerNotes = rawNotes.toLowerCase();
    final entryType = (_str(json['entry_type']) ?? '').toUpperCase();
    final isInitial =
        entryType == 'PURCHASE' ||
        entryType == 'SALE' ||
        entryType == 'ORDER' ||
        ((addInfos['is_initial'] as bool?) ??
            (json['is_initial'] as bool?) ??
            (lowerNotes.contains('billed (on credit)') ||
                lowerNotes.contains('billed on credit') ||
                lowerNotes.contains('initial payment') ||
                _str(addInfos['type'])?.toUpperCase() == 'INCREMENT'));

    final outBefore =
        _toDouble(
          addInfos['outstanding_before'] ?? clearedInfos['outstanding_before'],
        ) ??
        0.0;
    final outAfter =
        _toDouble(
          addInfos['outstanding_after'] ??
              clearedInfos['outstanding_after'] ??
              json['outstanding_amount'] ??
              json['remaining_amount'],
        ) ??
        0.0;
    final delta = outBefore > outAfter ? (outBefore - outAfter) : 0.0;

    final clearedAmt =
        _toDouble(
          addInfos['cleared_amount'] ??
              addInfos['paid_amount'] ??
              json['cleared_amount'] ??
              json['paid_amount'] ??
              json['amount'],
        ) ??
        (paymentInfos.isNotEmpty
            ? paymentInfos
                  .where((p) => !p.method.toUpperCase().contains('CREDIT'))
                  .fold<double>(0.0, (s, p) => s + p.amount)
            : delta);

    final primaryMethod =
        _str(
          json['payment_method'] ??
              json['method'] ??
              addInfos['payment_method'] ??
              (paymentInfos.isNotEmpty ? paymentInfos.first.method : null),
        ) ??
        'CASH';

    final uuidRe = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    );
    String? nonUuidStr(dynamic v) {
      final s = _str(v);
      return (s == null || uuidRe.hasMatch(s)) ? null : s;
    }

    return CustomerLedgerEntry(
      id:
          _str(json['id'] ?? json['_id']) ??
          'led-${DateTime.now().microsecondsSinceEpoch}',
      customerId: _str(json['customer_id'] ?? fallbackCustomerId) ?? '',
      type:
          ((_str(json['type'] ?? addInfos['type']) ??
                  (entryType.isNotEmpty ? entryType : 'PAYMENT')))
              .toUpperCase(),
      invoiceNo: nonUuidStr(
        addInfos['invoice_no'] ??
            json['invoice_no'] ??
            json['order_ui_id'] ??
            json['ui_id'] ??
            json['reference_no'] ??
            json['ref_no'],
      ),
      entityId: _str(
        json['order_id'] ?? json['entity_id'] ?? addInfos['entity_id'],
      ),
      entityName: _str(json['entity_name'] ?? addInfos['entity_name']),
      clearedAmount: clearedAmt,
      paidAmount:
          _toDouble(addInfos['paid_amount'] ?? json['paid_amount']) ??
          clearedAmt,
      totalAmount: _toDouble(addInfos['total_amount'] ?? json['total_amount']),
      invoiceOutstanding: _toDouble(
        addInfos['invoice_outstanding'] ??
            json['invoice_outstanding'] ??
            json['outstanding_amount'] ??
            json['remaining_amount'],
      ),
      outstandingBefore: outBefore,
      outstandingAfter: outAfter,
      paymentMethod: primaryMethod.toUpperCase(),
      paymentInfos: paymentInfos,
      notes: rawNotes,
      isInitial: isInitial,
      createdAt:
          _parseDate(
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
    final rawPayments = extractPaymentInfos(
      json['payment_infos'] ?? json['payment_splits'],
    );

    final paymentMap = <String, double>{};
    for (final p in rawPayments) {
      paymentMap[p.method] = (paymentMap[p.method] ?? 0.0) + p.amount;
    }
    if (paymentMap.isEmpty) {
      final singleMethod = _str(json['payment_method']);
      final paidAmt = _toDouble(json['paid_amount']) ?? 0.0;
      if (singleMethod != null && paidAmt > 0) {
        paymentMap[singleMethod] = paidAmt;
      }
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
      final totalRet =
          _toDouble(r['total_return_cost'] ?? r['total_cost']) ??
          rPayList.fold<double>(0.0, (s, p) => s + p.amount);
      final isExch =
          (_str(r['type'] ?? r['mode'])?.toUpperCase() == 'EXCHANGE');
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
              _toDouble(
                r['replacement_amount'] ?? r['total_replacement_amount'],
              ) ??
              0.0,
          creditAddedAmount:
              _toDouble(r['credit_added_amount']) ??
              (isExch ? creditPaid : 0.0),
          nonCreditPaidAmount:
              _toDouble(r['non_credit_paid_amount']) ??
              (isExch ? nonCreditPaid : 0.0),
          paymentMode:
              _str(r['payment_mode']) ??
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
          (ex['replaced_items'] ?? ex['replacement_items']) as List? ??
          const [];
      if (repVal == 0.0 && repItems.isNotEmpty) {
        for (final rm in repItems.whereType<Map>()) {
          final m = _asMap(rm);
          final q = _toDouble(m['entered_qty'] ?? m['quantity']) ?? 1.0;
          repVal +=
              _toDouble(m['total_amount']) ??
              ((_toDouble(m['sell_price']) ?? 0.0) * q);
        }
      }

      double retVal = _toDouble(ex['total_exchanged_amount']) ?? 0.0;
      final hasExplicitRetVal = retVal > 0.0;
      final retItems =
          (ex['items'] ?? ex['exchange_items'] ?? ex['returned_items'])
              as List? ??
          const [];
      final itemNames = <String>[];
      for (final rm in retItems.whereType<Map>()) {
        final m = _asMap(rm);
        final nm = _str(m['name'] ?? m['product_name']);
        if (nm != null) itemNames.add(nm);
        if (!hasExplicitRetVal) {
          final q = _toDouble(m['quantity']) ?? 1.0;
          retVal +=
              _toDouble(m['exchange_amount'] ?? m['total_amount']) ??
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

    final totalPayable =
        _toDouble(
          json['total_sellprice'] ??
              calc['total'] ??
              calc['payable'] ??
              itemInfos['total_order_amount'] ??
              json['total_amount'] ??
              json['grand_total'],
        ) ??
        0.0;
    final totalTaxable =
        _toDouble(calc['taxable_amount'] ?? calc['subtotal']) ?? totalPayable;
    final totalGst = _toDouble(calc['gst_amount']) ?? 0.0;
    final totalQty =
        _toDouble(calc['total_quantity']) ??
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
        creditLimit: fallbackCustomer.creditInfo.enabled
            ? fallbackCustomer.creditInfo.limit
            : 0.0,
        totalSpent: fallbackCustomer.totalSpent,
        isWalkIn: fallbackCustomer.isWalkIn,
      );
    }

    return SaleRecordModel(
      id: _str(json['id']) ?? '',
      uiId: _str(json['ui_id'] ?? json['invoice_no']) ?? '',
      date: _parseDate(json['created_at'] ?? json['date']) ?? DateTime.now(),
      status: _str(json['status']) ?? 'Completed',
      origin:
          _str(json['origin'] ?? json['order_origin'] ?? json['channel']) ??
          'OFFLINE',
      billingType: _str(json['billing_type']) ?? 'BILL',
      customer: billingCustomer,
      items: items,
      calculationInfos: totals,
      paymentInfos: paymentMap,
      returns: returns,
      additionalInfos: additional,
    );
  }

  static CustomFieldDefinition customFieldDefFromJson(
    Map<String, dynamic> json,
  ) {
    final base = CustomFieldDefinition.fromJson(json);
    final key = (json['field_key'] ?? '').toString().trim();
    final dataType = (json['data_type'] ?? '').toString().trim();
    if (key.isEmpty && dataType.isEmpty) return base;
    return CustomFieldDefinition(
      id: base.id,
      fieldName: key.isNotEmpty ? key : base.fieldName,
      labelName: key.isNotEmpty
          ? (json['field_name'] ?? base.labelName).toString()
          : base.labelName,
      type: CustomFieldType.fromString(
        dataType.isNotEmpty ? dataType : base.type.apiValue,
      ),
      required: base.required,
      visibleOnline: base.visibleOnline,
      hasValues: base.hasValues,
      options: base.options,
      defaultValue: base.defaultValue,
    );
  }

  static CustomFieldValue customFieldValueFromJson(Map<String, dynamic> json) {
    return CustomFieldValue.fromJson(json);
  }
}
