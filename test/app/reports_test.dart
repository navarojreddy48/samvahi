import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/core/security/device.dart';
import 'package:samvahi/features/activity/records_query.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/reports/reports.dart';

import '../support.dart';
import 'harness.dart';

class Saving extends FakeDevice {
  String? content, name, path;
  FileResult result = FileResult.done;
  @override
  Future<FileResult> saveFile(String path, String name) async {
    this.path = path;
    this.name = name;
    content = File(path).readAsStringSync();
    return result;
  }
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('samvahi'));
  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('search finds private text, and reports export only after a warning, leaving no copy', (tester) async {
    await loadFonts();
    final device = Saving(), app = TestApp(tester);
    await app.start(more: [deviceProvider.overrideWithValue(device), filesProvider.overrideWithValue(Future.value(dir))], device: false);

    await app.open('/activity');
    await app.type('Search', 'gas');
    expect(find.textContaining('Gas'), findsWidgets);
    expect(find.textContaining('Neha'), findsNothing);
    await app.type('Search', 'no such words');
    expect(find.text('Nothing matches'), findsOneWidget);
    await app.type('Search', '%');
    expect(find.textContaining('Neha'), findsNothing, reason: 'a wildcard is only a character');

    await app.open('/reports/debts');
    expect(find.text('Neha'), findsOneWidget);
    await app.tapText('Share or save');
    await app.tapText('Export as a spreadsheet file');
    expect(find.textContaining('not encrypted'), findsOneWidget);
    expect(device.content, isNull, reason: 'nothing is written before the person agrees');
    await app.tapText('Export');
    expect(device.name, 'samvahi-debts-2026-12-25.csv');
    expect(device.content, contains('"Neha","1500.00"'));
    expect(device.content, isNot(contains('Cousin')), reason: 'deleted records are left out');
    expect(device.content, contains('"Settle up: who pays","Pays to","Amount'), reason: 'the way to settle closes the file');
    expect(device.content, contains('"You","Neha","1500.00"'));
    expect(device.content, contains('"$secretName","You","1250.00"'));
    expect(File(device.path!).existsSync(), isFalse);

    await app.open('/reports/debts');
    await app.tapText('Share or save');
    await app.tapText('Share as Excel');
    await app.tapText('Export');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await app.settle();
    expect(device.shared, ['samvahi-debts-2026-12-25.xlsx']);
    await app.stop();
  });

  testWidgets('the person totals match the two directions', (tester) async {
    final app = TestApp(tester);
    await app.start();
    final debts = await tester.runAsync(() => DebtsRepository(app.db, testClock).watchAll().first);
    final totals = byPerson(debts!, (n) => n.toLowerCase());
    expect(totals.map((t) => (t.name, t.lent, t.borrowed)), containsAll([(secretName, 125000, 0), ('Neha', 0, 150000)]));
    expect(const EventFilter(text: 'x').isEmpty, isTrue, reason: 'search is not one of the filters');
    await app.stop();
  });
}
