// ignore_for_file: avoid_print
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:samvahi/app/app.dart';
import 'package:samvahi/app/router.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/core/database/private_database.dart';

class _Fixed extends VaultNotifier {
  _Fixed(this.vault);
  final Vault vault;
  @override
  Future<Vault> build() async => vault;
}

String _id(int n) => n.toRadixString(16).padLeft(32, '0');
String _day(int n) => DateTime(2026, 12, 1).subtract(Duration(days: n % 700)).toIso8601String().substring(0, 10);

/// NF-02 with 10,000 invented entries: 3,000 debts, 3,000 repayments, 4,000 expenses in 20 groups.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('NF-02: 10,000 entries', (t) async {
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/speed_test');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final db = PrivateDatabase.open(File('${dir.path}/s.db'), newDatabaseKey());
    await db.batch((b) {
      b.insertAll(db.privateDebts, [for (var i = 0; i < 3000; i++) PrivateDebtsCompanion.insert(id: _id(i), lent: i.isEven, person: 'Person ${i % 300}', amount: 100000 + i, date: _day(i), createdAt: i)]);
      b.insertAll(db.privateRepayments, [for (var i = 0; i < 3000; i++) PrivateRepaymentsCompanion.insert(id: _id(10000 + i), debtId: _id(i), amount: 1000 + i, date: _day(i), createdAt: i)]);
      b.insertAll(db.localGroups, [for (var g = 0; g < 20; g++) LocalGroupsCompanion.insert(id: _id(20000 + g), name: 'Group $g', createdAt: g)]);
      b.insertAll(db.localPeople, [
        for (var g = 0; g < 20; g++)
          for (var k = 0; k < 4; k++) LocalPeopleCompanion.insert(id: _id(30000 + g * 4 + k), groupId: _id(20000 + g), name: k == 0 ? '' : 'Friend $k', joinOrder: k, isUser: Value(k == 0)),
      ]);
      b.insertAll(db.localExpenses, [
        for (var i = 0; i < 4000; i++)
          LocalExpensesCompanion.insert(id: _id(40000 + i), groupId: _id(20000 + i % 20), payerId: _id(30000 + (i % 20) * 4 + (i ~/ 20) % 4), amount: 40000, date: _day(i), description: 'Expense $i', createdAt: i),
      ]);
      b.insertAll(db.localShares, [
        for (var i = 0; i < 4000; i++)
          for (var k = 0; k < 4; k++) LocalSharesCompanion.insert(expenseId: _id(40000 + i), personId: _id(30000 + (i % 20) * 4 + k), amount: 10000),
      ]);
    });
    final scope = ProviderContainer(overrides: [vaultProvider.overrideWith(() => _Fixed(VaultOpen(db, const {'adult': '1', 'welcomed': '1'})))]);
    Future<int> until(Finder f) async {
      final w = Stopwatch()..start();
      while (f.evaluate().isEmpty && w.elapsedMilliseconds < 20000) {
        await t.pump(const Duration(milliseconds: 4));
      }
      expect(f, findsWidgets);
      return w.elapsedMilliseconds;
    }

    await t.pumpWidget(UncontrolledProviderScope(container: scope, child: const SamvahiApp()));
    print('SPEED dashboard ms: ${await until(find.textContaining('Expense').hitTestable())} (heading) ');
    final frames = <FrameTiming>[];
    void add(List<FrameTiming> f) => frames.addAll(f);
    scope.read(routerProvider).go('/activity');
    print('SPEED history ms: ${await until(find.textContaining('paid you back'))}');
    await t.pump(const Duration(seconds: 1));
    SchedulerBinding.instance.addTimingsCallback(add);
    for (var i = 0; i < 6; i++) {
      await t.fling(find.byType(Scrollable).last, const Offset(0, -900), 4000);
      await t.pumpAndSettle();
    }
    await Future<void>.delayed(const Duration(seconds: 1));
    SchedulerBinding.instance.removeTimingsCallback(add);
    final ms = [for (final f in frames) (f.buildDuration + f.rasterDuration).inMicroseconds / 1000]..sort();
    print('SPEED scroll: ${ms.length} frames, middle ${ms[ms.length ~/ 2].toStringAsFixed(1)} ms, 95% ${ms[ms.length * 95 ~/ 100].toStringAsFixed(1)} ms, worst ${ms.last.toStringAsFixed(1)} ms, over 16.7 ms: ${ms.where((x) => x > 16.7).length}');
    print('SPEED memory MB: ${ProcessInfo.currentRss >> 20}');
    await t.pumpWidget(const SizedBox());
    scope.dispose();
    await db.closeFile();
    dir.deleteSync(recursive: true);
  });
}
