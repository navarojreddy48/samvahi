// ignore_for_file: avoid_print
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:samvahi/app/app.dart';
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/core/security/key_store.dart';
import 'package:samvahi/features/activity/activity_screen.dart';

/// The real app with 10,000 invented entries, for timing and memory in a release build (NF-02).
/// Build only as a side app, so that it can never write into real records:
///   flutter build apk --release --flavor dev -t tool/perf_app.dart --android-project-arg=sideApp=perf
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  if (!dir.path.contains('local.samvahi.dev.perf')) throw StateError('perf_app must be built with sideApp=perf');
  final db = await DatabaseSets(Directory('${dir.path}/databases'), const AndroidKeyStore()).open();
  if (await db.readSetting('adult') == null) await _seed(db);
  await db.closeSafely();
  _watch();
  runApp(const ProviderScope(child: SamvahiApp()));
}

String _id(int n) => n.toRadixString(16).padLeft(32, '0');
String _day(int n) => DateTime.now().subtract(Duration(days: n % 700)).toIso8601String().substring(0, 10);

/// 3,000 debts, 3,000 repayments and 4,000 bills in 20 groups.
Future<void> _seed(PrivateDatabase db) => db.batch((b) {
  b.insertAll(db.settings, [for (final n in ['adult', 'welcomed']) SettingsCompanion.insert(name: n, value: '1')]);
  b.insertAll(db.privateDebts, [for (var i = 0; i < 3000; i++) PrivateDebtsCompanion.insert(id: _id(i), lent: i.isEven, person: 'Person ${i % 300}', amount: 100000 + i, date: _day(i), createdAt: i)]);
  b.insertAll(db.privateRepayments, [for (var i = 0; i < 3000; i++) PrivateRepaymentsCompanion.insert(id: _id(10000 + i), debtId: _id(i), amount: 1000 + i, date: _day(i), createdAt: i)]);
  b.insertAll(db.localGroups, [for (var g = 0; g < 20; g++) LocalGroupsCompanion.insert(id: _id(20000 + g), name: 'Group $g', createdAt: g)]);
  b.insertAll(db.localPeople, [
    for (var g = 0; g < 20; g++)
      for (var k = 0; k < 4; k++) LocalPeopleCompanion.insert(id: _id(30000 + g * 4 + k), groupId: _id(20000 + g), name: k == 0 ? '' : 'Friend $k', joinOrder: k, isUser: Value(k == 0)),
  ]);
  b.insertAll(db.localExpenses, [
    for (var i = 0; i < 4000; i++)
      LocalExpensesCompanion.insert(id: _id(40000 + i), groupId: _id(20000 + i % 20), payerId: _id(30000 + (i % 20) * 4 + (i ~/ 20) % 4), amount: 40000, date: _day(i), description: 'Bill $i', createdAt: i),
  ]);
  b.insertAll(db.localShares, [
    for (var i = 0; i < 4000; i++)
      for (var k = 0; k < 4; k++) LocalSharesCompanion.insert(expenseId: _id(40000 + i), personId: _id(30000 + (i % 20) * 4 + k), amount: 10000),
  ]);
});

/// Prints how long the history takes from the finger touching its tab until its rows are on screen. It counts only rows
/// inside the history screen that is actually showing.
void _watch() {
  Stopwatch? since;
  GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
    if (e is PointerDownEvent && e.position.dy > 0.9 * _height() && e.position.dx > 0.75 * _width()) since = Stopwatch()..start();
  });
  SchedulerBinding.instance.addPersistentFrameCallback((_) {
    if (since == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final w = since;
      if (w == null) return;
      final rows = _shownRows();
      if (rows == 0) return;
      since = null;
      print('PERF history ms: ${w.elapsedMilliseconds} rows built: $rows');
    });
  });
}

double _height() => WidgetsBinding.instance.platformDispatcher.views.first.physicalSize.height / WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
double _width() => WidgetsBinding.instance.platformDispatcher.views.first.physicalSize.width / WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;

int _shownRows() {
  var rows = 0;
  void visit(Element e, bool inHistory) {
    if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
    if (inHistory && e.widget is EventRow) rows++;
    e.visitChildren((c) => visit(c, inHistory || e.widget is ActivityScreen));
  }

  WidgetsBinding.instance.rootElement?.visitChildren((c) => visit(c, false));
  return rows;
}
