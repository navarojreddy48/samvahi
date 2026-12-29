import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/backup_file.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/core/database/record_check.dart';
import 'package:samvahi/features/debts/debts_repository.dart';

import '../support.dart';

const pass = "river lamp' cousin ₹ orange";
Matcher recovery(RecoveryReason r) => throwsA(isA<NeedsRecovery>().having((e) => e.reason, 'reason', r));
Matcher refused(BackupProblem p) => throwsA(isA<BackupRefused>().having((e) => e.problem, 'problem', p));

void main() {
  late TestPhone phone;
  setUp(() => phone = TestPhone());
  tearDown(() => phone.close());

  Future<void> withDb(Future<void> Function(PrivateDatabase) f, {DatabaseSets? sets}) async {
    final db = await (sets ?? phone.sets()).open();
    try {
      await f(db);
    } finally {
      await db.close();
    }
  }

  Future<int> lentTotal() async {
    var t = -1;
    await withDb((db) async => t = await DebtsRepository(db, testClock).outstanding(lent: true));
    return t;
  }

  String current() => phone.sets().databasePath(phone.sets().currentSet!);
  String key() => phone.keys.map[DatabaseSets.keyName(phone.sets().currentSet!)]!;
  String backup({int iterations = minIterations}) {
    final out = '${phone.dir.path}/b.lbk';
    writeBackup(source: current(), key: key(), out: out, passphrase: pass, createdAt: 1766600000000, installation: tid(9), iterations: iterations);
    return out;
  }

  group('Encryption and keys', () {
    test('SE-01, SE-08: no name, note or key is readable in any file, while open and after closing', () async {
      await withDb((db) async {
        await fillSample(db);
        expect(leaks(phone.dir, [secretName, secretNote, key(), 'private_debts', 'SQLite format']), isFalse);
      });
      expect(leaks(phone.dir, [secretName, secretNote, key(), 'private_debts', 'SQLite format']), isFalse);
      expect(await lentTotal(), 125000);
    });
    test('a plain SQLite file is refused, never opened or replaced', () async {
      await withDb(fillSample);
      final f = File(current())..writeAsStringSync('SQLite format 3\x00${'x' * 5000}'), before = f.readAsBytesSync();
      await expectLater(phone.sets().open(), throwsA(isA<EncryptionUnavailable>()));
      expect(f.readAsBytesSync(), before);
    });
    test('FR-64: a missing key, wrong key, missing file, missing set and storage error all go to Recovery and change nothing', () async {
      await withDb(fillSample);
      final path = current(), name = DatabaseSets.keyName('set-0001'), good = key(), bytes = File(path).readAsBytesSync();
      Future<void> check(RecoveryReason r) async {
        await expectLater(phone.sets().open(), recovery(r));
        expect(phone.keys.map.length, lessThanOrEqualTo(1), reason: 'no new key');
        if (File(path).existsSync()) expect(File(path).readAsBytesSync(), bytes);
      }

      phone.keys.map.clear();
      await check(RecoveryReason.keyMissing);
      phone.keys.map[name] = newDatabaseKey();
      await check(RecoveryReason.unreadable);
      phone.keys
        ..map[name] = good
        ..failing = true;
      await expectLater(phone.sets().open(), recovery(RecoveryReason.keyStoreError));
      phone.keys.failing = false;
      File(path).renameSync('$path.x');
      await check(RecoveryReason.fileMissing);
      File('$path.x').renameSync(path);
      final a = File('${phone.root.path}/slotA'), slot = a.readAsBytesSync();
      a.deleteSync();
      await check(RecoveryReason.setMissing);
      a.writeAsBytesSync(slot);
      expect(await lentTotal(), 125000);
    });
    test('a file that is busy is a passing problem, not a wrong key', () async {
      await withDb(fillSample);
      final other = openRaw(current(), key())..execute('BEGIN EXCLUSIVE');
      await expectLater(phone.sets().open(), recovery(RecoveryReason.busy));
      other
        ..execute('ROLLBACK')
        ..close();
      expect(await lentTotal(), 125000);
    });
    test('a damaged file is not opened', () async {
      await withDb(fillSample);
      final f = File(current()), b = f.readAsBytesSync();
      for (var i = 4096 + 50; i < b.length; i += 4096) {
        b[i] ^= 1;
      }
      f.writeAsBytesSync(b);
      await expectLater(phone.sets().open(), throwsA(isA<NeedsRecovery>()));
    });
    test('a database from a newer app is not opened', () async {
      await withDb(fillSample);
      openRaw(current(), key())
        ..userVersion = 4
        ..close();
      await expectLater(phone.sets().open(), recovery(RecoveryReason.newerVersion));
    });
    test('first setup survives a stop at every step', () async {
      for (final stop in ['folder', 'key', 'schema', 'fill', 'verify', 'mark', 'slot', 'switched', 'setup-done']) {
        final p = TestPhone();
        await expectLater(p.sets(onStep: (s) => s == stop ? throw 'stopped' : null).open(), throwsA('stopped'), reason: stop);
        final db = await p.sets().open();
        await fillSample(db);
        await db.close();
        expect(File('${p.root.path}/setup').existsSync(), isFalse);
        await p.close();
      }
    });
    test('a key store that loses writes never leaves an unreadable database in use', () async {
      phone.keys.losesWrites = true;
      await expectLater(phone.sets().open(), recovery(RecoveryReason.keyStoreError));
      phone.keys.losesWrites = false;
      await withDb(fillSample);
    });
    test('SE-04: a key change survives a stop at every step', () async {
      await withDb(fillSample);
      for (final stop in ['next-key', 'rekey', 'current-key', 'old-key', 'none']) {
        final old = key(), f = phone.sets(onStep: (s) => s == stop ? throw 'stopped' : null).changeKey();
        await (stop == 'none' ? f : expectLater(f, throwsA('stopped')));
        expect(await lentTotal(), 125000, reason: stop);
        expect(phone.keys.map.length, 1, reason: stop);
        if (stop == 'none') expect(key(), isNot(old));
      }
    });
    test('FR-14: a permanently deleted entry leaves no trace in the file, even in freed pages', () async {
      // The same code and connection settings, but without a key, so that the bytes can be searched.
      final file = File('${phone.dir.path}/plain.db');
      Set<String> traces() => {
        for (final w in [secretName, secretNote, tid(1), tid(2), 'Neha'])
          if (leaks(phone.dir, [w])) w,
      };
      final db = PrivateDatabase(NativeDatabase(file, setup: hardenConnection));
      await fillSample(db);
      await DebtsRepository(db, testClock).edit(tid(1), 1, const DebtInput(lent: true, person: '$secretName 2', amount: 210000, date: '2026-11-20'));
      expect(traces(), hasLength(5), reason: 'the search itself can find records');
      await DebtsRepository(db, testClock).deleteForever(tid(1));
      expect(File('${file.path}-wal').lengthSync(), 0);
      // Its random ID is all that stays, so another phone's copy can't bring the entry back (merge_test).
      expect(traces(), {'Neha', tid(1)});
      await db.close();
      expect(traces(), {'Neha', tid(1)});
    });
  });

  group('Backup', () {
    setUp(() => withDb(fillSample));
    test('holds the records, and nothing readable without the passphrase', () {
      final f = backup(iterations: backupIterations), s = readBackup(path: f, passphrase: pass, work: '$f.w');
      expect([s.entries, s.groups], [2, 1]);
      expect(leaks(phone.dir, [secretName, secretNote, key(), pass, 'SQLite format', 'private_debts']), isFalse);
      expect([for (final x in phone.dir.listSync().whereType<File>()) x.uri.pathSegments.last], ['b.lbk'], reason: 'no temporary file is left');
    });
    test('wrong passphrase, damage, other files and newer formats are refused', () {
      final f = backup(), good = File(f).readAsBytesSync();
      BackupSummary read([String p = pass]) => readBackup(path: f, passphrase: p, work: '$f.w');
      expect(() => read('river lamp cousin orange'), refused(BackupProblem.wrongPassphrase));
      void put(Uint8List b) => File(f).writeAsBytesSync(b);
      put(good.sublist(0, good.length - 4096));
      expect(read, throwsA(isA<BackupRefused>()));
      put(good.sublist(0, good.length - 100));
      expect(read, refused(BackupProblem.notABackup));
      put(Uint8List.fromList([...good, ...good.sublist(good.length - 4096)]));
      expect(read, throwsA(isA<BackupRefused>()));
      put(Uint8List.fromList(good)..[11] = 2);
      expect(read, refused(BackupProblem.newerFormat));
      put(Uint8List.fromList(good)..setAll(12, [0xee, 0x6b, 0x28, 0]));
      expect(read, refused(BackupProblem.notABackup));
      put(Uint8List.fromList(List.filled(8224, 7)));
      expect(read, refused(BackupProblem.notABackup));
      final r = Random(5);
      for (var i = 0; i < 25; i++) {
        put(Uint8List.fromList(good)..[32 + r.nextInt(good.length - 32)] ^= 1 << r.nextInt(8));
        expect(read, throwsA(isA<BackupRefused>()), reason: 'changed bit $i');
      }
      expect([for (final x in phone.dir.listSync().whereType<File>()) x.uri.pathSegments.last], ['b.lbk']);
    });
    test('a hostile backup is refused: triggers, extra tables, broken money rules', () async {
      Future<void> bad(String sql, Matcher m) async {
        final f = File(backup()), head = f.readAsBytesSync().sublist(0, 32), inner = File('${phone.dir.path}/inner')..writeAsBytesSync(f.readAsBytesSync().sublist(32));
        openPass(inner.path)
          ..execute(sql)
          ..close();
        f.writeAsBytesSync([...head, ...inner.readAsBytesSync()]);
        inner.deleteSync();
        await expectLater(phone.sets().buildSet((p, k) async => restoreRows(path: f.path, passphrase: pass, work: '${f.path}.w', target: p, key: k)), m, reason: sql);
        expect(phone.sets().currentSet, 'set-0001');
        expect(Directory('${phone.root.path}/set-0002').existsSync(), isFalse);
      }

      final damaged = refused(BackupProblem.damaged), broken = throwsA(isA<RecordsBroken>());
      await bad('CREATE TRIGGER t AFTER INSERT ON settings BEGIN DELETE FROM private_debts; END', damaged);
      await bad('CREATE TABLE auth_token (x)', damaged);
      await bad('CREATE VIEW v AS SELECT 1', damaged);
      await bad('ALTER TABLE settings ADD COLUMN extra', damaged);
      await bad('UPDATE private_debts SET amount = amount + 1', damaged);
      await bad("UPDATE private_debts SET person = ''", broken);
      await bad("UPDATE private_debts SET date = '2026-13-45'", broken);
      await bad('UPDATE local_shares SET amount = amount + 1', broken);
      await bad("UPDATE private_repayments SET debt_id = 'x'", damaged);
      await bad("UPDATE private_debts SET amount = 100, version = 1 WHERE amount = 200000; UPDATE backup_info SET total = total - 199900", broken);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  group('Restore, FR-61', () {
    test('stopping at every step leaves the original or the fully restored records', () async {
      await withDb(fillSample);
      final f = backup();
      await withDb((db) => DebtsRepository(db, testClock).add(tid(50), const DebtInput(lent: true, person: 'New', amount: 1000, date: '2026-12-25')));
      for (final stop in ['folder', 'key', 'schema', 'fill', 'verify', 'mark', 'slot', 'switched', 'none']) {
        final p = phone.sets(onStep: (s) => s == stop ? throw 'stopped' : null), before = p.currentSet!;
        await p.verifyCurrent();
        final run = p.buildSet((path, k) async => restoreRows(path: f, passphrase: pass, work: '$f.w', target: path, key: k));
        await (stop == 'none' ? run : expectLater(run, throwsA('stopped')));
        // Marking the old set is the point of no return: from there the checked, restored records open.
        final switched = const {'mark', 'slot', 'switched', 'none'}.contains(stop);
        expect(await lentTotal(), switched ? 125000 : 126000, reason: stop);
        expect(Directory(phone.root.path).listSync().whereType<Directory>().length, switched ? 2 : 1, reason: '$stop: unfinished sets are removed');
        if (switched) {
          final safety = await phone.sets().safetySets();
          expect([safety.single.name, safety.single.hasKey], [before, true]);
          await phone.sets().switchTo(before); // Going back also works.
          expect(await lentTotal(), 126000);
          await phone.sets().deleteSafetySet((await phone.sets().safetySets()).single.name);
          expect(phone.keys.map.length, 1);
        }
      }
    });
    test('a half-written slot is ignored', () async {
      await withDb(fillSample);
      await phone.sets().buildSet(null);
      expect(await lentTotal(), 0);
      final b = File('${phone.root.path}/slotB'), full = b.readAsStringSync();
      for (var i = 0; i < full.length; i++) {
        b.writeAsStringSync(full.substring(0, i));
        expect(phone.sets().currentSet, 'set-0001');
      }
      // The switch had finished (the earlier set is marked as replaced), so this is later damage: the new records open.
      expect(await lentTotal(), 0);
      // Without that mark, the app stopped while the slot was being written: the earlier set is still the current one.
      File('${phone.root.path}/set-0001/replaced').deleteSync();
      b.writeAsStringSync(full.substring(0, full.length ~/ 2));
      expect(await lentTotal(), 125000);
    });
  });
}
