import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/settings_model.dart';

/// Persists receipt templates and printer configurations scoped by shop ID.
class PrinterSettingsStore {
  final Future<SharedPreferences> Function()? _prefsFactory;
  final Map<String, String> _memoryFallback = <String, String>{};

  PrinterSettingsStore({
    Future<SharedPreferences> Function()? prefsFactory,
  }) : _prefsFactory = prefsFactory;

  static String receiptTemplateKey(String? shopId) {
    final sid = (shopId ?? '').trim();
    return 'inventq.receipt_template.v1_${sid.isEmpty ? 'default' : sid}';
  }

  static String printersListKey(String? shopId) {
    final sid = (shopId ?? '').trim();
    return 'inventq.printers_list.v1_${sid.isEmpty ? 'default' : sid}';
  }

  Future<SharedPreferences?> _getPrefsSafe() async {
    try {
      return await (_prefsFactory?.call() ?? SharedPreferences.getInstance());
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readRaw(String key) async {
    try {
      final prefs = await _getPrefsSafe();
      return prefs?.getString(key) ?? _memoryFallback[key];
    } on MissingPluginException {
      return _memoryFallback[key];
    } on PlatformException {
      return _memoryFallback[key];
    } catch (_) {
      return _memoryFallback[key];
    }
  }

  Future<void> _writeRaw(String key, String value) async {
    _memoryFallback[key] = value;
    try {
      final prefs = await _getPrefsSafe();
      await prefs?.setString(key, value);
    } on MissingPluginException {
      // Fallback kept in _memoryFallback when running in unmocked unit tests.
    } on PlatformException {
      // No-op fallback.
    } catch (_) {
      // No-op fallback.
    }
  }

  Future<ReceiptTemplateConfig?> loadReceiptTemplate(String? shopId) async {
    final raw = await _readRaw(receiptTemplateKey(shopId));
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return ReceiptTemplateConfig.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveReceiptTemplate(
    String? shopId,
    ReceiptTemplateConfig template,
  ) async {
    await _writeRaw(
      receiptTemplateKey(shopId),
      jsonEncode(template.toJson()),
    );
  }

  static String invoiceTemplateKey(String? shopId) {
    final sid = (shopId ?? '').trim();
    return 'inventq.invoiceSettings.v2_${sid.isEmpty ? 'default' : sid}';
  }

  static const String shortcutsEnabledKey = 'inventq.shortcuts_enabled.v1';
  static const String shortcutsOverridesKey = 'inventq.custom_shortcuts.v1';

  Future<InvoiceTemplateSettingsData?> loadInvoiceTemplate(String? shopId) async {
    final raw = await _readRaw(invoiceTemplateKey(shopId));
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return InvoiceTemplateSettingsData.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveInvoiceTemplate(
    String? shopId,
    InvoiceTemplateSettingsData config,
  ) async {
    await _writeRaw(invoiceTemplateKey(shopId), jsonEncode(config.toJson()));
  }

  Future<bool?> loadShortcutsEnabled() async {
    final raw = await _readRaw(shortcutsEnabledKey);
    if (raw == null) return null;
    if (raw == 'true') return true;
    if (raw == 'false') return false;
    return null;
  }

  Future<void> saveShortcutsEnabled(bool enabled) async {
    await _writeRaw(shortcutsEnabledKey, enabled ? 'true' : 'false');
  }

  Future<Map<String, String>> loadShortcutOverrides() async {
    final raw = await _readRaw(shortcutsOverridesKey);
    if (raw == null || raw.trim().isEmpty) return const <String, String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
        );
      }
    } catch (_) {}
    return const <String, String>{};
  }

  Future<void> saveShortcutOverrides(Map<String, String> overrides) async {
    await _writeRaw(shortcutsOverridesKey, jsonEncode(overrides));
  }

  Future<List<PrinterDeviceConfig>?> loadPrinters(String? shopId) async {
    final raw = await _readRaw(printersListKey(shopId));
    if (raw == null) return null;
    if (raw.trim().isEmpty) return const <PrinterDeviceConfig>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => PrinterDeviceConfig.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}
    return null;
  }

  Future<void> savePrinters(
    String? shopId,
    List<PrinterDeviceConfig> printers,
  ) async {
    await _writeRaw(
      printersListKey(shopId),
      jsonEncode(printers.map((p) => p.toJson()).toList()),
    );
  }
}
