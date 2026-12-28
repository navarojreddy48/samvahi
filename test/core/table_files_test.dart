import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/features/reports/table_files.dart';

void main() {
  final rows = [
    ['Date', 'Person', 'Amount (₹)'],
    ['2026-12-20', '=HYPERLINK("x") <Ravi & Co>', '1500.00'],
  ];

  test('an Excel file keeps text as text and amounts as numbers', () {
    final zip = ZipDecoder().decodeBytes(xlsxOf(rows));
    final sheet = utf8.decode(zip.findFile('xl/worksheets/sheet1.xml')!.content);
    expect(sheet, contains('<c r="C2" s="2"><v>1500.00</v></c>'));
    expect(sheet, contains('=HYPERLINK("x") &lt;Ravi &amp; Co&gt;'));
    expect(sheet, isNot(contains('<f>')));
    expect(zip.findFile('[Content_Types].xml'), isNotNull);
  });

  test('a PDF is made with the app\'s own font', () async {
    ByteData font(String name) => ByteData.sublistView(File('assets/fonts/$name').readAsBytesSync());
    final bytes = await pdfOf('Ravi', '2026-12-28', rows, regular: font('roboto-regular.ttf'), medium: font('roboto-medium.ttf'));
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('the way to settle is a part of its own, with its own heading', () async {
    final both = [...rows, <String>[], ['Who pays', 'Pays to', 'Amount'], ['Ravi', 'You', '60.00']];
    expect(partsOf(both).map((p) => p.length), [2, 2]);
    final sheet = utf8.decode(ZipDecoder().decodeBytes(xlsxOf(both)).findFile('xl/worksheets/sheet1.xml')!.content);
    expect(sheet, contains('<c r="A4" t="inlineStr" s="1">'));
    expect(sheet, contains('<c r="C5" s="2"><v>60.00</v></c>'));
    ByteData font(String name) => ByteData.sublistView(File('assets/fonts/$name').readAsBytesSync());
    expect(await pdfOf('Ravi', '2026-12-28', both, regular: font('roboto-regular.ttf'), medium: font('roboto-medium.ttf')), isNotEmpty);
  });
}
