import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Splits [rows] at empty rows. Each part begins with its own heading.
List<List<List<String>>> partsOf(List<List<String>> rows) {
  final parts = <List<List<String>>>[[]];
  for (final row in rows) {
    row.isEmpty ? parts.add([]) : parts.last.add(row);
  }
  return [for (final p in parts) if (p.isNotEmpty) p];
}

/// A table as an Excel file. The first row of each part is its heading. Text is always kept as text, so nothing is read as a formula.
Uint8List xlsxOf(List<List<String>> rows) {
  String clean(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), ''));
  String column(int i) => i < 26 ? String.fromCharCode(65 + i) : '${column(i ~/ 26 - 1)}${column(i % 26)}';
  // Amounts are numbers, so they can be added up.
  final amount = RegExp(r'^-?\d{1,13}\.\d\d$');
  final sheet = StringBuffer();
  for (final (r, row) in rows.indexed) {
    final heading = r == 0 || rows[r - 1].isEmpty;
    sheet.write('<row r="${r + 1}">');
    for (final (c, value) in row.indexed) {
      final at = '${column(c)}${r + 1}';
      sheet.write(!heading && amount.hasMatch(value)
          ? '<c r="$at" s="2"><v>$value</v></c>'
          : '<c r="$at" t="inlineStr"${heading ? ' s="1"' : ''}><is><t xml:space="preserve">${clean(value)}</t></is></c>');
    }
    sheet.write('</row>');
  }
  const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final zip = Archive();
  void add(String name, String text) => zip.addFile(ArchiveFile.bytes(name, utf8.encode('$head$text')));
  add('[Content_Types].xml',
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="$type.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="$type.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="$type.styles+xml"/></Types>');
  add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/></Relationships>');
  add('xl/workbook.xml', '<workbook xmlns="$main" xmlns:r="$rel"><sheets><sheet name="Samvahi" sheetId="1" r:id="rId1"/></sheets></workbook>');
  add('xl/_rels/workbook.xml.rels',
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="$rel/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="$rel/styles" Target="styles.xml"/></Relationships>');
  add('xl/styles.xml',
      '<styleSheet xmlns="$main"><fonts count="2"><font/><font><b/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border/></borders>'
      '<cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="3"><xf/><xf fontId="1" applyFont="1"/><xf numFmtId="2" applyNumberFormat="1"/></cellXfs></styleSheet>');
  final width = rows.fold(0, (a, r) => r.length > a ? r.length : a);
  add('xl/worksheets/sheet1.xml', '<worksheet xmlns="$main"><cols><col min="1" max="${width < 1 ? 1 : width}" width="18" customWidth="1"/></cols><sheetData>$sheet</sheetData></worksheet>');
  return ZipEncoder().encodeBytes(zip);
}

/// A table as a PDF. The fonts are passed in, as the built-in ones have no rupee sign.
Future<Uint8List> pdfOf(String title, String subtitle, List<List<String>> rows, {required ByteData regular, required ByteData medium}) {
  final doc = pw.Document(title: title);
  int widthOf(List<List<String>> part) => part.fold(0, (a, r) => r.length > a ? r.length : a);
  final width = widthOf(rows);
  doc.addPage(
    pw.MultiPage(
      maxPages: 2000,
      pageFormat: width > 5 ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: pw.Font.ttf(regular), bold: pw.Font.ttf(medium)),
      footer: (c) => pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 9))),
      build: (c) => [
        pw.Text(title, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.Text(subtitle, style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 12),
        for (final part in partsOf(rows)) ...[
          pw.TableHelper.fromTextArray(data: [for (final r in part) [for (var i = 0; i < widthOf(part); i++) i < r.length ? r[i] : '']], cellStyle: const pw.TextStyle(fontSize: 9), headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
        ],
      ],
    ),
  );
  return doc.save();
}
