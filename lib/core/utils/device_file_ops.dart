import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class PickedFileResult {
  final String name;
  final Uint8List bytes;

  const PickedFileResult({required this.name, required this.bytes});
}

/// Platform bridge (`com.inventq.mobile_app/file_ops`) for sharing exported
/// spreadsheets/reports and picking `.xlsx`/`.csv` documents from storage.
class DeviceFileOps {
  DeviceFileOps._();

  static const _channel = MethodChannel('com.inventq.mobile_app/file_ops');

  /// Optional test overrides so widget tests can verify export & import without
  /// native platform channels.
  static Future<bool> Function(
    String fileName,
    Uint8List bytes,
    String mimeType,
    String? subject,
  )? testShareOverride;

  static Future<PickedFileResult?> Function()? testPickOverride;

  static Future<bool> shareBytes({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? subject,
  }) async {
    if (testShareOverride != null) {
      return testShareOverride!(fileName, bytes, mimeType, subject);
    }

    final dir = await getTemporaryDirectory();
    final safeName = fileName.replaceAll(RegExp(r'[^\w.\-]+'), '_');
    final file = File('${dir.path}/$safeName');
    await file.writeAsBytes(bytes, flush: true);

    final ok = await _channel.invokeMethod<bool>('shareFile', {
      'path': file.path,
      'mimeType': mimeType,
      'subject': subject ?? fileName,
    });
    return ok == true;
  }

  static Future<PickedFileResult?> pickSpreadsheet() async {
    if (testPickOverride != null) {
      return testPickOverride!();
    }
    final raw = await _channel.invokeMapMethod<String, dynamic>('pickDocument');
    if (raw == null) return null;
    final name = raw['name']?.toString() ?? 'import.xlsx';
    final rawBytes = raw['bytes'];
    if (rawBytes is Uint8List) {
      return PickedFileResult(name: name, bytes: rawBytes);
    }
    if (rawBytes is List) {
      return PickedFileResult(
        name: name,
        bytes: Uint8List.fromList(rawBytes.cast<int>()),
      );
    }
    return null;
  }
}
