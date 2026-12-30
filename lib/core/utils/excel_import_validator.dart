import 'dart:math' as math;
import '../network/api_exception.dart';

enum ImportFieldType { string, number, boolean }

enum ImportSchemaEntity { inventory, product, customer, supplier }

class ImportColumnDef {
  final String key;
  final String label;
  final bool required;
  final ImportFieldType type;
  final String example;
  final List<String> aliases;

  const ImportColumnDef({
    required this.key,
    required this.label,
    required this.required,
    required this.type,
    this.example = '',
    this.aliases = const [],
  });
}

class ImportRowError {
  final int rowIndex;
  final Map<String, String> errors;

  const ImportRowError({required this.rowIndex, required this.errors});
}

class ParsedBulkPartialErrors {
  final Map<String, String> byName;
  final List<String> errorList;
  final String fallbackMessage;

  const ParsedBulkPartialErrors({
    required this.byName,
    required this.errorList,
    required this.fallbackMessage,
  });
}

/// Pure-Dart port of React `excelImportSchemas.ts` and `ExcelImportModal.tsx`
/// validation, header normalization, fuzzy matching, and partial error parsing.
class ExcelImportValidator {
  ExcelImportValidator._();

  static const List<ImportColumnDef> customerColumns = [
    ImportColumnDef(
      key: 'name',
      label: 'Customer Name',
      required: true,
      type: ImportFieldType.string,
      example: 'John Doe',
      aliases: ['name', 'customer_name', 'full_name', 'customer name'],
    ),
    ImportColumnDef(
      key: 'mobile_number',
      label: 'Mobile Number',
      required: false,
      type: ImportFieldType.string,
      example: '9876543210',
      aliases: ['mobile_number', 'phone', 'mobile', 'mobile number'],
    ),
    ImportColumnDef(
      key: 'email',
      label: 'Email',
      required: false,
      type: ImportFieldType.string,
      example: 'john@example.com',
      aliases: ['email', 'email address'],
    ),
    ImportColumnDef(
      key: 'zipcode',
      label: 'Zipcode',
      required: true,
      type: ImportFieldType.string,
      example: '560001',
      aliases: ['zipcode', 'zip_code', 'pincode', 'pin code', 'postal code'],
    ),
    ImportColumnDef(
      key: 'country',
      label: 'Country',
      required: true,
      type: ImportFieldType.string,
      example: 'India',
      aliases: ['country'],
    ),
    ImportColumnDef(
      key: 'state',
      label: 'State',
      required: true,
      type: ImportFieldType.string,
      example: 'Karnataka',
      aliases: ['state'],
    ),
    ImportColumnDef(
      key: 'full_address',
      label: 'Full Address',
      required: true,
      type: ImportFieldType.string,
      example: '123 Main Street, Bengaluru',
      aliases: ['full_address', 'address', 'full address', 'street address'],
    ),
    ImportColumnDef(
      key: 'city',
      label: 'City',
      required: false,
      type: ImportFieldType.string,
      example: 'Bengaluru',
      aliases: ['city'],
    ),
    ImportColumnDef(
      key: 'can_have_credit',
      label: 'Can Have Credit (true/false)',
      required: false,
      type: ImportFieldType.boolean,
      example: 'false',
      aliases: [
        'can_have_credit',
        'credit_enabled',
        'can have credit',
        'can have credit (true/false)',
      ],
    ),
    ImportColumnDef(
      key: 'credit_limit',
      label: 'Credit Limit',
      required: false,
      type: ImportFieldType.number,
      example: '5000',
      aliases: ['credit_limit', 'credit limit'],
    ),
  ];

  static const List<ImportColumnDef> supplierColumns = [
    ImportColumnDef(
      key: 'name',
      label: 'Supplier Name',
      required: true,
      type: ImportFieldType.string,
      example: 'ABC Supplies Pvt Ltd',
      aliases: ['name', 'supplier_name', 'supplier name'],
    ),
    ImportColumnDef(
      key: 'email',
      label: 'Email',
      required: false,
      type: ImportFieldType.string,
      example: 'supplier@abc.com',
      aliases: ['email'],
    ),
    ImportColumnDef(
      key: 'mobile_number',
      label: 'Mobile Number',
      required: false,
      type: ImportFieldType.string,
      example: '9123456780',
      aliases: ['mobile_number', 'phone', 'mobile', 'mobile number'],
    ),
    ImportColumnDef(
      key: 'full_address',
      label: 'Full Address',
      required: false,
      type: ImportFieldType.string,
      example: '456 Industrial Area, Mumbai',
      aliases: ['full_address', 'address', 'full address'],
    ),
    ImportColumnDef(
      key: 'city',
      label: 'City',
      required: false,
      type: ImportFieldType.string,
      example: 'Mumbai',
      aliases: ['city'],
    ),
    ImportColumnDef(
      key: 'zipcode',
      label: 'Zipcode',
      required: false,
      type: ImportFieldType.string,
      example: '400001',
      aliases: ['zipcode', 'zip_code', 'pincode'],
    ),
    ImportColumnDef(
      key: 'country',
      label: 'Country',
      required: false,
      type: ImportFieldType.string,
      example: 'India',
      aliases: ['country'],
    ),
    ImportColumnDef(
      key: 'state',
      label: 'State',
      required: false,
      type: ImportFieldType.string,
      example: 'Maharashtra',
      aliases: ['state'],
    ),
    ImportColumnDef(
      key: 'gst_no',
      label: 'GST Number',
      required: false,
      type: ImportFieldType.string,
      example: '27AAPFU0939F1ZV',
      aliases: ['gst_no', 'gst_number', 'gst number', 'gstin'],
    ),
  ];

  static const List<ImportColumnDef> productColumns = [
    ImportColumnDef(
      key: 'name',
      label: 'Product Name',
      required: true,
      type: ImportFieldType.string,
      example: 'Premium Wireless Headphones',
      aliases: ['name', 'product_name', 'product name'],
    ),
    ImportColumnDef(
      key: 'description',
      label: 'Description',
      required: false,
      type: ImportFieldType.string,
      example: 'High quality wireless headphones',
      aliases: ['description', 'desc'],
    ),
    ImportColumnDef(
      key: 'brand',
      label: 'Brand',
      required: false,
      type: ImportFieldType.string,
      example: 'Sony',
      aliases: ['brand', 'brand name'],
    ),
    ImportColumnDef(
      key: 'barcode',
      label: 'Barcode',
      required: false,
      type: ImportFieldType.string,
      example: '8901234567890',
      aliases: ['barcode'],
    ),
    ImportColumnDef(
      key: 'sku',
      label: 'SKU',
      required: false,
      type: ImportFieldType.string,
      example: 'WH-1000XM5-BLK',
      aliases: ['sku'],
    ),
    ImportColumnDef(
      key: 'buy_price',
      label: 'Buy Price',
      required: false,
      type: ImportFieldType.number,
      example: '8000',
      aliases: ['buy_price', 'buy price', 'cost_price', 'cost price'],
    ),
    ImportColumnDef(
      key: 'sell_price',
      label: 'Sell Price',
      required: false,
      type: ImportFieldType.number,
      example: '12000',
      aliases: [
        'sell_price',
        'sell price',
        'selling_price',
        'selling price',
        'offline_sell_price',
      ],
    ),
    ImportColumnDef(
      key: 'mrp',
      label: 'MRP',
      required: false,
      type: ImportFieldType.number,
      example: '15000',
      aliases: ['mrp'],
    ),
    ImportColumnDef(
      key: 'gst',
      label: 'GST (%)',
      required: false,
      type: ImportFieldType.string,
      example: '18%',
      aliases: ['gst', 'gst (%)', 'gst_percent', 'gst_rate', 'tax_rate'],
    ),
    ImportColumnDef(
      key: 'reorder_point',
      label: 'Reorder Point',
      required: false,
      type: ImportFieldType.number,
      example: '5',
      aliases: ['reorder_point', 'reorder point', 'offline_rop', 'rop'],
    ),
    ImportColumnDef(
      key: 'storage_location',
      label: 'Storage Location',
      required: false,
      type: ImportFieldType.string,
      example: 'Rack A - Shelf 2',
      aliases: ['storage_location', 'storage location', 'location'],
    ),
    ImportColumnDef(
      key: 'have_tracking',
      label: 'Have Tracking (true/false)',
      required: false,
      type: ImportFieldType.boolean,
      example: 'true',
      aliases: [
        'have_tracking',
        'have tracking',
        'have tracking (true/false)',
        'track_stock',
        'stock tracking',
      ],
    ),
    ImportColumnDef(
      key: 'stocks',
      label: 'Opening Stock',
      required: false,
      type: ImportFieldType.number,
      example: '20',
      aliases: ['opening_stock', 'stocks', 'stock', 'stock_qty', 'qty'],
    ),
  ];

  static const List<ImportColumnDef> inventoryColumns = [
    ImportColumnDef(
      key: 'name',
      label: 'Product Name',
      required: true,
      type: ImportFieldType.string,
      example: 'Premium Wireless Headphones',
      aliases: ['name', 'product_name', 'product name'],
    ),
    ImportColumnDef(
      key: 'description',
      label: 'Description',
      required: false,
      type: ImportFieldType.string,
      example: 'High quality wireless headphones',
      aliases: ['description', 'desc'],
    ),
    ImportColumnDef(
      key: 'stocks',
      label: 'Number of stocks',
      required: true,
      type: ImportFieldType.number,
      example: '50',
      aliases: [
        'stocks',
        'qty',
        'quantity',
        'number of stocks',
        'opening_stock',
        'stock_qty',
        'stock',
      ],
    ),
    ImportColumnDef(
      key: 'brand',
      label: 'Brand',
      required: false,
      type: ImportFieldType.string,
      example: 'Sony',
      aliases: ['brand', 'brand name'],
    ),
    ImportColumnDef(
      key: 'barcode',
      label: 'Barcode',
      required: false,
      type: ImportFieldType.string,
      example: '8901234567890',
      aliases: ['barcode'],
    ),
    ImportColumnDef(
      key: 'sku',
      label: 'SKU',
      required: false,
      type: ImportFieldType.string,
      example: 'WH-1000XM5-BLK',
      aliases: ['sku'],
    ),
    ImportColumnDef(
      key: 'buy_price',
      label: 'Buy Price',
      required: true,
      type: ImportFieldType.number,
      example: '8000',
      aliases: ['buy_price', 'buy price', 'cost_price', 'cost price'],
    ),
    ImportColumnDef(
      key: 'sell_price',
      label: 'Sell Price',
      required: true,
      type: ImportFieldType.number,
      example: '12000',
      aliases: [
        'sell_price',
        'sell price',
        'selling_price',
        'selling price',
        'offline_sell_price',
      ],
    ),
    ImportColumnDef(
      key: 'mrp',
      label: 'MRP',
      required: false,
      type: ImportFieldType.number,
      example: '15000',
      aliases: ['mrp'],
    ),
    ImportColumnDef(
      key: 'gst',
      label: 'GST (%)',
      required: false,
      type: ImportFieldType.string,
      example: '18%',
      aliases: ['gst', 'gst (%)', 'gst_percent', 'gst_rate', 'tax_rate'],
    ),
    ImportColumnDef(
      key: 'reorder_point',
      label: 'Reorder Point',
      required: false,
      type: ImportFieldType.number,
      example: '5',
      aliases: ['reorder_point', 'reorder point', 'offline_rop', 'rop'],
    ),
    ImportColumnDef(
      key: 'storage_location',
      label: 'Storage Location',
      required: false,
      type: ImportFieldType.string,
      example: 'Rack A - Shelf 2',
      aliases: ['storage_location', 'storage location', 'location'],
    ),
    ImportColumnDef(
      key: 'have_tracking',
      label: 'Have Tracking (true/false)',
      required: false,
      type: ImportFieldType.boolean,
      example: 'true',
      aliases: [
        'have_tracking',
        'have tracking',
        'have tracking (true/false)',
        'track_stock',
        'stock tracking',
      ],
    ),
  ];

  static List<ImportColumnDef> columnsFor(ImportSchemaEntity entity) {
    switch (entity) {
      case ImportSchemaEntity.customer:
        return customerColumns;
      case ImportSchemaEntity.supplier:
        return supplierColumns;
      case ImportSchemaEntity.product:
        return productColumns;
      case ImportSchemaEntity.inventory:
        return inventoryColumns;
    }
  }

  /// Normalizes raw parsed spreadsheet rows (supporting both React human-readable
  /// labels and Flutter snake_case headers) and attaches 1-based Excel `_rowIndex`.
  static List<Map<String, String>> normalizeRows(
    List<Map<String, String>> rawRows,
    ImportSchemaEntity entity,
  ) {
    final columns = columnsFor(entity);
    final headerToKey = <String, String>{};
    for (final col in columns) {
      headerToKey[col.key.toLowerCase().trim()] = col.key;
      headerToKey[col.label.toLowerCase().trim()] = col.key;
      for (final a in col.aliases) {
        headerToKey[a.toLowerCase().trim()] = col.key;
      }
    }
    if (entity == ImportSchemaEntity.product ||
        entity == ImportSchemaEntity.inventory) {
      for (final k in [
        'category',
        'category name',
        'categories',
        'product category',
        'item category',
      ]) {
        headerToKey[k] = 'category';
      }
      for (final k in [
        'unit',
        'unit name',
        'units',
        'uom',
        'unit of measure',
      ]) {
        headerToKey[k] = 'unit';
      }
    }

    return List<Map<String, String>>.generate(rawRows.length, (i) {
      final raw = rawRows[i];
      final out = <String, String>{'_rowIndex': '${i + 2}'};
      for (final entry in raw.entries) {
        final normKey = entry.key.toLowerCase().trim();
        final canonical = headerToKey[normKey] ?? normKey;
        out[canonical] = entry.value.trim();
      }
      return out;
    });
  }

  static bool isStockTrackingEnabled(Map<String, dynamic> row) {
    final raw = row['have_tracking'];
    if (raw == null) return true;
    final s = '$raw'.trim().toLowerCase();
    if (s.isEmpty) return true;
    return const {'true', '1', 'yes'}.contains(s);
  }

  static List<String> _normalizeTokens(String name) => name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]'), ' ')
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();

  static int _levenshtein(String a, String b) {
    final m = a.length;
    final n = b.length;
    if (m == 0) return n;
    if (n == 0) return m;

    var prev = List<int>.generate(n + 1, (i) => i);
    var curr = List<int>.filled(n + 1, 0);
    for (var i = 1; i <= m; i++) {
      curr[0] = i;
      for (var j = 1; j <= n; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        curr[j] = math.min(
          math.min(prev[j] + 1, curr[j - 1] + 1),
          prev[j - 1] + cost,
        );
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[n];
  }

  static double _levenshteinRatio(String a, String b) {
    final maxLen = math.max(a.length, b.length);
    if (maxLen == 0) return 1.0;
    return 1.0 - (_levenshtein(a, b) / maxLen);
  }

  /// Exact port of React `isSimilarName` from `excelImportSchemas.ts`.
  static bool isSimilarName(String name1, String name2) {
    final n1 = name1.toLowerCase().trim();
    final n2 = name2.toLowerCase().trim();
    if (n1.isEmpty || n2.isEmpty) return false;
    if (n1 == n2) return true;

    final t1 = _normalizeTokens(name1);
    final t2 = _normalizeTokens(name2);
    if (t1.isEmpty || t2.isEmpty) return false;

    final s1 = [...t1]..sort();
    final s2 = [...t2]..sort();
    if (s1.length == s2.length) {
      var allEqual = true;
      for (var i = 0; i < s1.length; i++) {
        if (s1[i] != s2[i]) {
          allEqual = false;
          break;
        }
      }
      if (allEqual) return true;
    }

    if (s1.length != s2.length) return false;

    var diffs = 0;
    final hasDigit = RegExp(r'\d');
    for (var i = 0; i < s1.length; i++) {
      final w1 = s1[i];
      final w2 = s2[i];
      if (w1 == w2) continue;
      if (hasDigit.hasMatch(w1) ||
          hasDigit.hasMatch(w2) ||
          w1.length <= 3 ||
          w2.length <= 3) {
        return false;
      }
      if (_levenshteinRatio(w1, w2) < 0.85) return false;
      diffs += 1;
      if (diffs > 1) return false;
    }
    return diffs <= 1;
  }

  static String _effectiveProductName(Map<String, dynamic> row) {
    final rawName = '${row['name'] ?? ''}'.trim();
    if (rawName.isEmpty) return '';
    final rawBrand = '${row['brand'] ?? ''}'.trim();
    if (rawBrand.isNotEmpty &&
        !rawName.toLowerCase().contains(rawBrand.toLowerCase())) {
      return '$rawBrand $rawName';
    }
    return rawName;
  }

  static double? _parseNumber(String raw) {
    final cleaned = raw.replaceAll(',', '').replaceAll('%', '').trim();
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  /// Validates a single normalized row and returns `{columnKey: errorReason}`.
  static Map<String, String> validateRow(
    Map<String, dynamic> row,
    ImportSchemaEntity entity, {
    List<String> existingProductNames = const [],
    List<String> seenBatchNames = const [],
  }) {
    final columns = columnsFor(entity);
    final errors = <String, String>{};
    final trackingEnabled = isStockTrackingEnabled(row);

    for (final col in columns) {
      final raw = row[col.key];
      final valStr = raw == null ? '' : '$raw'.trim();
      final isEmpty = valStr.isEmpty;

      // Conditional stock rule for inventory import
      if (col.key == 'stocks' && entity == ImportSchemaEntity.inventory) {
        if (trackingEnabled) {
          if (isEmpty) {
            errors[col.key] =
                '"${col.label}" is required when stock tracking is enabled';
            continue;
          }
        } else {
          continue;
        }
      }

      // Conditional pricing rule for untracked product master import
      final isUntrackedProductPrice =
          entity == ImportSchemaEntity.product &&
          !trackingEnabled &&
          (col.key == 'buy_price' ||
              col.key == 'sell_price' ||
              col.key == 'mrp');

      if (isUntrackedProductPrice && isEmpty) {
        errors[col.key] =
            '"${col.label}" is required when stock tracking is disabled';
        continue;
      }

      if (col.required && isEmpty) {
        errors[col.key] = '"${col.label}" is required';
        continue;
      }

      if (isEmpty) continue;

      if (col.type == ImportFieldType.number) {
        final numVal = _parseNumber(valStr);
        if (numVal == null) {
          errors[col.key] = '"${col.label}" must be a number';
        } else if (isUntrackedProductPrice && numVal <= 0) {
          errors[col.key] = '"${col.label}" must be greater than 0';
        } else if ((col.key == 'stocks' ||
                col.key == 'buy_price' ||
                col.key == 'sell_price' ||
                col.key == 'mrp' ||
                col.key == 'reorder_point') &&
            numVal < 0) {
          errors[col.key] = '"${col.label}" cannot be negative';
        } else if (col.required &&
            (col.key == 'buy_price' || col.key == 'sell_price') &&
            numVal <= 0) {
          errors[col.key] = '"${col.label}" must be greater than 0';
        }
      }

      if (col.type == ImportFieldType.boolean &&
          !const {
            'true',
            'false',
            '1',
            '0',
            'yes',
            'no',
          }.contains(valStr.toLowerCase())) {
        errors[col.key] = '"${col.label}" must be true or false';
      }

      if (col.key == 'name' &&
          (entity == ImportSchemaEntity.inventory ||
              entity == ImportSchemaEntity.product)) {
        final cleanVal = valStr.toLowerCase();
        final candidateName = _effectiveProductName(row);
        final cleanCandidate = candidateName.toLowerCase();

        if (existingProductNames.isNotEmpty) {
          final existingMatch = existingProductNames.cast<String?>().firstWhere(
            (en) {
              if (en == null || en.trim().isEmpty) return false;
              final enLower = en.trim().toLowerCase();
              return enLower == cleanVal ||
                  enLower == cleanCandidate ||
                  isSimilarName(candidateName, en);
            },
            orElse: () => null,
          );
          if (existingMatch != null) {
            final suffix = existingMatch.trim().toLowerCase() != cleanVal
                ? ' (similar to "$existingMatch")'
                : '';
            errors[col.key] =
                'Product "$valStr" already exists in this shop$suffix';
          }
        }

        if (!errors.containsKey(col.key) && seenBatchNames.isNotEmpty) {
          final dupMatch = seenBatchNames.cast<String?>().firstWhere((seen) {
            if (seen == null || seen.trim().isEmpty) return false;
            final seenLower = seen.trim().toLowerCase();
            return seenLower == cleanVal ||
                seenLower == cleanCandidate ||
                isSimilarName(candidateName, seen);
          }, orElse: () => null);
          if (dupMatch != null) {
            final suffix = dupMatch.trim().toLowerCase() != cleanVal
                ? ' (similar to "$dupMatch")'
                : '';
            errors[col.key] = 'Duplicate product "$valStr" in file$suffix';
          }
        }
      }
    }

    // Cross-field validation: Sell Price vs MRP
    final sellStr = '${row['sell_price'] ?? ''}'.trim();
    final mrpStr = '${row['mrp'] ?? ''}'.trim();
    if (sellStr.isNotEmpty && mrpStr.isNotEmpty) {
      final sellPrice = _parseNumber(sellStr);
      final mrp = _parseNumber(mrpStr);
      if (sellPrice != null && mrp != null && mrp > 0 && sellPrice > mrp) {
        errors['sell_price'] =
            'Selling price ($sellPrice) cannot exceed MRP ($mrp)';
      }
    }

    return errors;
  }

  static List<ImportRowError> validateAllRows(
    List<Map<String, String>> rows,
    ImportSchemaEntity entity, {
    List<String> existingProductNames = const [],
  }) {
    final out = <ImportRowError>[];
    final seenBatchNames = <String>[];

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final rowIndex = int.tryParse(row['_rowIndex'] ?? '') ?? (i + 2);
      final errs = validateRow(
        row,
        entity,
        existingProductNames: existingProductNames,
        seenBatchNames: seenBatchNames,
      );
      if (errs.isNotEmpty) {
        out.add(ImportRowError(rowIndex: rowIndex, errors: errs));
      }
      if (entity == ImportSchemaEntity.inventory ||
          entity == ImportSchemaEntity.product) {
        final eff = _effectiveProductName(row);
        if (eff.isNotEmpty) {
          seenBatchNames.add(eff);
        }
      }
    }
    return out;
  }

  /// Fuzzy match category/unit text against backend catalog names.
  static String? fuzzyMatchName(String text, List<String> candidates) {
    final needle = text.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final c in candidates) {
      if (c.toLowerCase() == needle) return c;
    }
    for (final c in candidates) {
      if (c.toLowerCase().startsWith(needle)) return c;
    }
    for (final c in candidates) {
      if (c.toLowerCase().contains(needle)) return c;
    }
    return null;
  }

  /// Exact port of React `parseBulkPartialErrors` (`ExcelImportModal.tsx`).
  static ParsedBulkPartialErrors parseBulkPartialErrors(dynamic res) {
    final byName = <String, String>{};
    final errorList = <String>[];

    void addEntry(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      errorList.add(trimmed);
      final m = RegExp(
        r'''^['"]?([^'":]+?)['"]?\s*:\s*(.+)$''',
      ).firstMatch(trimmed);
      if (m != null) {
        final k = m.group(1)!.trim().toLowerCase();
        final reason = m.group(2)!.trim();
        if (k.isNotEmpty && reason.isNotEmpty && !byName.containsKey(k)) {
          byName[k] = reason;
        }
      }
    }

    final map = res is Map ? res : const {};
    final detail = map['detail'] is Map ? map['detail'] as Map : const {};
    final rawErrors = detail['errors'] ?? map['errors'];
    if (rawErrors is List) {
      for (final item in rawErrors) {
        if (item is String) {
          addEntry(item);
        } else if (item is Map) {
          final name =
              '${item['name'] ?? item['product_name'] ?? item['title'] ?? ''}'
                  .trim();
          final reason =
              '${item['error'] ?? item['reason'] ?? item['message'] ?? item['detail'] ?? ''}'
                  .trim();
          if (name.isNotEmpty && reason.isNotEmpty) {
            byName[name.toLowerCase()] = reason;
            errorList.add('$name: $reason');
          } else if (reason.isNotEmpty) {
            addEntry(reason);
          }
        }
      }
    }

    final detailMsg = '${detail['msg'] ?? map['msg'] ?? map['message'] ?? ''}'
        .trim();
    if (detailMsg.isNotEmpty) {
      final failedMatch = RegExp(
        r'\bfailed\s*:',
        caseSensitive: false,
      ).firstMatch(detailMsg);
      if (failedMatch != null) {
        var afterFailed = detailMsg
            .substring(failedMatch.start)
            .replaceFirst(RegExp(r'^failed\s*:\s*', caseSensitive: false), '')
            .trim();
        if (detailMsg.substring(0, failedMatch.start).contains('(') &&
            afterFailed.endsWith(')')) {
          afterFailed = afterFailed.substring(0, afterFailed.length - 1).trim();
        }
        final parts = afterFailed
            .split(RegExp(r''';\s*|\s*,\s*(?=['"])'''))
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty);
        for (final p in parts) {
          addEntry(p);
        }
      }
    }

    return ParsedBulkPartialErrors(
      byName: byName,
      errorList: errorList,
      fallbackMessage: errorList.isNotEmpty
          ? errorList.first
          : (detailMsg.isNotEmpty
                ? detailMsg
                : 'Failed to import item on server.'),
    );
  }

  /// True when the automation-service background import endpoint is unreachable
  /// (503/502/404 or gateway httpx connection error).
  static bool isAutomationUnavailable(Object error) {
    if (error is ApiException) {
      final code = error.statusCode;
      final msg = error.message.toLowerCase();
      return error is NetworkUnavailableException ||
          code == 503 ||
          code == 502 ||
          code == 404 ||
          msg.contains('all connection attempts failed') ||
          msg.contains('connection refused') ||
          msg.contains('service is temporarily unavailable');
    }
    final raw = error.toString().toLowerCase();
    return raw.contains('all connection attempts failed') ||
        raw.contains('connection refused');
  }

  /// Formats per-row backend errors from `/inventory/bulk-import` or
  /// `/products/bulk-import` responses (`{ imported_count|created_count, errors }`).
  static String formatDirectBulkErrors({
    required int succeededCount,
    required List<dynamic> errors,
    required List<int> rowNumbers,
  }) {
    final lines = <String>[
      if (succeededCount > 0)
        'Imported $succeededCount item(s), but ${errors.length} row(s) failed:'
      else
        'Failed to import ${errors.length} row(s):',
    ];
    for (final entry in errors) {
      if (entry is Map) {
        final idx = int.tryParse('${entry['index'] ?? ''}');
        final rowNum = (idx != null && idx >= 0 && idx < rowNumbers.length)
            ? rowNumbers[idx]
            : (idx != null ? idx + 2 : null);
        final name = '${entry['name'] ?? ''}'.trim();
        final reason =
            '${entry['error'] ?? entry['reason'] ?? entry['message'] ?? entry['detail'] ?? 'Unknown error'}'
                .trim();
        final prefix = rowNum != null
            ? (name.isNotEmpty ? 'Row #$rowNum ($name)' : 'Row #$rowNum')
            : (name.isNotEmpty ? name : 'Row');
        lines.add('• $prefix: $reason');
      } else {
        lines.add('• $entry');
      }
    }
    return lines.join('\n');
  }

  /// Extracts a human-readable error message from API/validation exceptions.
  static String extractErrorMessage(Object error) {
    if (error is ApiException) {
      if (error.message.trim().isNotEmpty) return error.message.trim();
    }
    return error
        .toString()
        .replaceFirst('Bad state: ', '')
        .replaceFirst('Invalid argument(s): ', '')
        .replaceFirst('Exception: ', '')
        .trim();
  }
}
