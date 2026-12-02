import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// Pure-Dart `.csv` and `.xlsx` (OOXML) encoder & decoder built on `archive`.
/// Keeps spreadsheet exports and bulk imports dependency-light and 100% unit-testable.
class SpreadsheetCodec {
  SpreadsheetCodec._();

  /// Encodes tabular data as UTF-8 CSV (with UTF-8 BOM for Excel compatibility).
  static Uint8List encodeCsv(
    List<String> headers,
    List<List<dynamic>> rows, {
    bool includeBom = true,
  }) {
    final buf = StringBuffer();
    buf.writeln(headers.map(_escapeCsvCell).join(','));
    for (final row in rows) {
      final padded = List<dynamic>.generate(
        headers.length,
        (i) => i < row.length ? row[i] : '',
      );
      buf.writeln(padded.map(_escapeCsvCell).join(','));
    }
    final utf8Bytes = utf8.encode(buf.toString());
    if (!includeBom) return Uint8List.fromList(utf8Bytes);
    return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8Bytes]);
  }

  /// Encodes tabular data into a valid `.xlsx` OOXML workbook zip archive.
  static Uint8List encodeXlsx(
    List<String> headers,
    List<List<dynamic>> rows, {
    String sheetName = 'Sheet1',
  }) {
    final cleanSheetName = _escapeXml(
      sheetName.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim().isEmpty
          ? 'Sheet1'
          : sheetName.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim(),
    );

    final allRows = <List<dynamic>>[headers, ...rows];
    final sheetXml = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      )
      ..write('<sheetData>');

    for (var r = 0; r < allRows.length; r++) {
      final rowIdx = r + 1;
      sheetXml.write('<row r="$rowIdx">');
      final cells = allRows[r];
      for (var c = 0; c < cells.length; c++) {
        final ref = '${_colLetters(c)}$rowIdx';
        final val = cells[c];
        if (val == null) continue;
        if (val is num && val.isFinite) {
          sheetXml.write('<c r="$ref"><v>$val</v></c>');
        } else {
          final text = _escapeXml(val.toString());
          sheetXml.write(
            '<c r="$ref" t="inlineStr"><is><t>$text</t></is></c>',
          );
        }
      }
      sheetXml.write('</row>');
    }
    sheetXml.write('</sheetData></worksheet>');

    const contentTypesXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';

    const relsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    final workbookXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="$cleanSheetName" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>';

    const workbookRelsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';

    const stylesXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="1"><fill><patternFill patternType="none"/></fill></fills>'
        '<borders count="1"><border/></borders>'
        '<cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellXfs>'
        '</styleSheet>';

    final archive = Archive();
    void addXml(String name, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addXml('[Content_Types].xml', contentTypesXml);
    addXml('_rels/.rels', relsXml);
    addXml('xl/workbook.xml', workbookXml);
    addXml('xl/_rels/workbook.xml.rels', workbookRelsXml);
    addXml('xl/styles.xml', stylesXml);
    addXml('xl/worksheets/sheet1.xml', sheetXml.toString());

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Parses `.xlsx` or `.csv` bytes into normalized `List<Map<String, String>>` rows.
  static List<Map<String, String>> parseSpreadsheet(
    String fileName,
    Uint8List bytes,
  ) {
    final lower = fileName.trim().toLowerCase();
    if (lower.endsWith('.xlsx')) {
      return decodeXlsx(bytes);
    }
    return decodeCsv(bytes);
  }

  /// Parses CSV bytes (with or without UTF-8 BOM) into keyed maps using header row 0.
  static List<Map<String, String>> decodeCsv(Uint8List bytes) {
    var text = utf8.decode(bytes, allowMalformed: true);
    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }
    final table = _parseCsvRows(text);
    return _rowsToMaps(table);
  }

  /// Decodes the first worksheet of an `.xlsx` file into keyed maps using row 0 headers.
  static List<Map<String, String>> decodeXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final filesByName = <String, ArchiveFile>{
      for (final f in archive.files) f.name: f,
    };

    final sharedStrings = <String>[];
    final ssFile = filesByName['xl/sharedStrings.xml'];
    if (ssFile != null) {
      final ssXml = utf8.decode(ssFile.content as List<int>, allowMalformed: true);
      final siMatches = RegExp(r'<si[^>]*>([\s\S]*?)</si>').allMatches(ssXml);
      for (final m in siMatches) {
        final inner = m.group(1) ?? '';
        final tMatches = RegExp(r'<t[^>]*>([\s\S]*?)</t>').allMatches(inner);
        final combined =
            tMatches.map((tm) => _unescapeXml(tm.group(1) ?? '')).join();
        sharedStrings.add(combined);
      }
    }

    ArchiveFile? sheetFile = filesByName['xl/worksheets/sheet1.xml'];
    sheetFile ??= archive.files.cast<ArchiveFile?>().firstWhere(
          (f) => f != null && f.name.startsWith('xl/worksheets/sheet') && f.name.endsWith('.xml'),
          orElse: () => null,
        );
    if (sheetFile == null) {
      throw const FormatException('No worksheet found in XLSX archive.');
    }

    final xml = utf8.decode(sheetFile.content as List<int>, allowMalformed: true);
    final parsedRows = <List<String>>[];

    final rowMatches = RegExp(r'<row[^>]*>([\s\S]*?)</row>').allMatches(xml);
    for (final rowMatch in rowMatches) {
      final rowBody = rowMatch.group(1) ?? '';
      final cellMap = <int, String>{};
      var fallbackCol = 0;
      var maxCol = -1;

      final cellMatches = RegExp(
        r'<c\b([^>]*?)(?:/>|>([\s\S]*?)</c>)',
      ).allMatches(rowBody);
      for (final cm in cellMatches) {
        final attrs = cm.group(1) ?? '';
        final body = cm.group(2) ?? '';
        final refMatch = RegExp(r'r="([A-Z]+)\d+"').firstMatch(attrs);
        final colIdx = refMatch != null
            ? _colLettersToIndex(refMatch.group(1)!)
            : fallbackCol;
        fallbackCol = colIdx + 1;
        if (colIdx > maxCol) maxCol = colIdx;

        final typeMatch = RegExp(r't="([^"]+)"').firstMatch(attrs);
        final cellType = typeMatch?.group(1);

        var value = '';
        if (cellType == 'inlineStr') {
          final tMatches = RegExp(r'<t[^>]*>([\s\S]*?)</t>').allMatches(body);
          value = tMatches.map((tm) => _unescapeXml(tm.group(1) ?? '')).join();
        } else {
          final vMatch = RegExp(r'<v[^>]*>([\s\S]*?)</v>').firstMatch(body);
          final rawV = _unescapeXml(vMatch?.group(1) ?? '');
          if (cellType == 's') {
            final idx = int.tryParse(rawV.trim());
            if (idx != null && idx >= 0 && idx < sharedStrings.length) {
              value = sharedStrings[idx];
            }
          } else {
            value = rawV;
          }
        }
        cellMap[colIdx] = value;
      }

      if (maxCol >= 0) {
        parsedRows.add(
          List<String>.generate(maxCol + 1, (i) => cellMap[i] ?? ''),
        );
      }
    }

    return _rowsToMaps(parsedRows);
  }

  static List<Map<String, String>> _rowsToMaps(List<List<String>> table) {
    final nonEmpty = table
        .where((r) => r.any((cell) => cell.trim().isNotEmpty))
        .toList();
    if (nonEmpty.length < 2) return const [];

    final headers = nonEmpty.first.map((h) => h.trim()).toList();
    final rows = <Map<String, String>>[];
    for (var i = 1; i < nonEmpty.length; i++) {
      final rawRow = nonEmpty[i];
      final map = <String, String>{};
      var hasValue = false;
      for (var c = 0; c < headers.length; c++) {
        final key = headers[c];
        if (key.isEmpty) continue;
        final val = c < rawRow.length ? rawRow[c].trim() : '';
        if (val.isNotEmpty) hasValue = true;
        map[key] = val;
      }
      if (hasValue) rows.add(map);
    }
    return rows;
  }

  static List<List<String>> _parseCsvRows(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          cell.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          row.add(cell.toString());
          cell.clear();
        } else if (ch == '\r') {
          if (i + 1 < input.length && input[i + 1] == '\n') i++;
          row.add(cell.toString());
          cell.clear();
          rows.add(row);
          row = <String>[];
        } else if (ch == '\n') {
          row.add(cell.toString());
          cell.clear();
          rows.add(row);
          row = <String>[];
        } else {
          cell.write(ch);
        }
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  static String _escapeCsvCell(dynamic value) {
    final str = value == null ? '' : value.toString();
    if (str.contains(',') ||
        str.contains('"') ||
        str.contains('\n') ||
        str.contains('\r')) {
      return '"${str.replaceAll('"', '""')}"';
    }
    return str;
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _unescapeXml(String input) {
    return input
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&');
  }

  static String _colLetters(int index) {
    var n = index + 1;
    final chars = <String>[];
    while (n > 0) {
      final rem = (n - 1) % 26;
      chars.add(String.fromCharCode(65 + rem));
      n = (n - 1) ~/ 26;
    }
    return chars.reversed.join();
  }

  static int _colLettersToIndex(String letters) {
    var result = 0;
    for (final code in letters.toUpperCase().codeUnits) {
      result = result * 26 + (code - 64);
    }
    return result - 1;
  }
}
