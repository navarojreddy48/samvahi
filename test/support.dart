import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:samvahi/core/database/backup_file.dart';
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/core/security/key_store.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/groups/groups_repository.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

/// Keys in memory, with switchable faults.
class FakeKeys implements KeyStore {
  final map = <String, String>{};
  bool failing = false, losesWrites = false, refusesWrites = false;
  void _check() => failing ? throw Exception('keystore') : null;
  @override
  Future<String?> read(String name) async {
    _check();
    return map[name];
  }

  @override
  Future<void> write(String name, String value) async {
    _check();
    if (refusesWrites) throw PlatformException(code: 'keysOnDisk');
    if (!losesWrites) map[name] = value;
  }

  @override
  Future<void> delete(String name) async {
    _check();
    map.remove(name);
  }

  @override
  Future<Set<String>> names() async {
    _check();
    return map.keys.toSet();
  }
}

DateTime testNow = DateTime(2026, 12, 25, 10);
DateTime testClock() => testNow;

/// 32-digit test ID.
String tid(int n) => n.toRadixString(16).padLeft(32, '0');

const secretName = 'SYNTHETIC-NAME-7Q9X', secretNote = 'SYNTHETIC-NOTE-8R2K';

/// Three debts, one repayment, one group with two bills and one payment. All invented.
Future<void> fillSample(PrivateDatabase db) async {
  final d = DebtsRepository(db, testClock), g = GroupsRepository(db, testClock);
  await d.add(tid(1), const DebtInput(lent: true, person: secretName, amount: 200000, date: '2026-11-20', dueDate: '2026-12-28', note: secretNote));
  await d.repay(tid(2), tid(1), 75000, '2026-12-20');
  await d.add(tid(3), const DebtInput(lent: false, person: 'Neha', amount: 150000, date: '2026-12-01'));
  await d.add(tid(4), const DebtInput(lent: true, person: 'Cousin', amount: 90000, date: '2026-12-02'));
  await d.setDeleted(tid(4), deleted: true);
  await g.create(tid(10), 'Home', ['Asha', 'Bala']);
  final people = (await g.watchOne(tid(10)).first)!.people;
  await g.addExpense(tid(11), tid(10), ExpenseInput(payer: people[0].id, amount: 10000, among: {for (final p in people) p.id}, date: '2026-12-10', description: 'Gas'));
  await g.addExpense(tid(12), tid(10), ExpenseInput(payer: people[1].id, amount: 90000, among: {for (final p in people) p.id}, date: '2026-12-11', description: 'Food'));
  await g.addPayment(tid(13), tid(10), payer: people[2].id, receiver: people[1].id, amount: 30000, date: '2026-12-12');
}

class TestPhone {
  TestPhone() : dir = Directory.systemTemp.createTempSync('samvahi');
  final Directory dir;
  final keys = FakeKeys();
  Directory get root => Directory('${dir.path}/databases');
  DatabaseSets sets({StepHook? onStep}) => DatabaseSets(root, keys, onStep: onStep, background: false);

  Future<void> close() async {
    for (var i = 0; i < 20 && dir.existsSync(); i++) {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50)); // Windows releases files a little later.
      }
    }
  }
}

/// True when any file under [d] holds one of [words] as text.
bool leaks(Directory d, List<String> words) => d.listSync(recursive: true).whereType<File>().any((f) {
  if (Platform.isWindows && f.path.endsWith('-shm')) return false; // Locked by Windows while in use.
  final t = latin1.decode(f.readAsBytesSync());
  return words.any(t.contains);
});

raw.Database openPass(String path) => raw.sqlite3.open(path)
  ..execute("PRAGMA key = 'river lamp'' cousin ₹ orange'")
  ..execute('PRAGMA kdf_iter = $minIterations');
