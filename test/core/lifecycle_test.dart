import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/backup_file.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/features/activity/records_query.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/groups/groups_repository.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../support.dart';

Matcher recovery(RecoveryReason r) => throwsA(isA<NeedsRecovery>().having((e) => e.reason, 'reason', r));
DebtInput lent(int i, [int amount = 1000]) => DebtInput(lent: true, person: 'P$i', amount: amount, date: '2026-12-25');

/// Section 2 to 4 of the stage 1 hardening: closing, keys and errors, on real encrypted files.
void main() {
  late TestPhone phone;
  setUp(() => phone = TestPhone());
  tearDown(() => phone.close());

  DatabaseSets sets({required bool background, StepHook? onStep}) => DatabaseSets(phone.root, phone.keys, background: background, onStep: onStep);
  Future<Set<String>> names() async {
    final db = await phone.sets().open();
    final n = {for (final d in await db.select(db.privateDebts).get()) d.person};
    await db.closeSafely();
    return n;
  }

  for (final background in [false, true]) {
    group(background ? 'Closing, as in the app (background isolate)' : 'Closing, same isolate', () {
      test('ends every live query, also paused ones, and refuses later use without touching the file', () async {
        final db = await sets(background: background).open();
        await fillSample(db);
        final d = DebtsRepository(db, testClock), g = GroupsRepository(db, testClock);
        final all = <Stream<Object?>>[d.watchAll(), d.watchAll(deleted: true), d.watchOne(tid(1)), g.watchAll(), g.watchAll(deleted: true), g.watchOne(tid(10)), RecordsQuery(db).watch(), RecordsQuery(db).watch(filter: const EventFilter(person: 'neha'))];
        final subs = [for (final s in all) s.listen((_) {})];
        await Future<void>.delayed(const Duration(milliseconds: 100));
        for (final s in subs) {
          s.pause();
        }
        await db.closeSafely().timeout(const Duration(seconds: 5));
        await db.closeSafely(); // Closing twice is harmless.
        await expectLater(d.add(tid(90), lent(90)), throwsA(anything));
        await expectLater(db.readSetting('x'), throwsA(anything));
        expect(await d.watchAll().toList(), isEmpty, reason: 'a new live query on a closed database ends at once');
        for (final s in subs) {
          s.resume();
          await s.cancel();
        }
        expect(await names(), {secretName, 'Neha', 'Cousin'});
      });
      test('work in progress is either saved completely or refused, never half done', () async {
        var saved = 0, refused = 0;
        for (var round = 0; round < 6; round++) {
          final db = await sets(background: background).open(), d = DebtsRepository(db, testClock);
          final base = round * 100 + 1000, results = <int, bool>{};
          Future<void> one(int i) async {
            try {
              await d.add(tid(base + i), lent(base + i));
              await d.repay(tid(base + i + 50), tid(base + i), 400, '2026-12-25');
              results[i] = true;
            } on Object {
              results[i] = false;
            }
          }

          final work = [for (var i = 0; i < 20; i++) one(i)];
          await Future<void>.delayed(Duration(milliseconds: round * 2));
          await db.closeSafely().timeout(const Duration(seconds: 10));
          await Future.wait(work).timeout(const Duration(seconds: 10));
          final again = await phone.sets().open();
          for (final MapEntry(key: i, value: ok) in results.entries) {
            final debt = await (again.select(again.privateDebts)..where((x) => x.id.equals(tid(base + i)))).getSingleOrNull();
            final paid = await (again.select(again.privateRepayments)..where((x) => x.id.equals(tid(base + i + 50)))).getSingleOrNull();
            ok ? saved++ : refused++;
            if (ok) expect([debt, paid], everyElement(isNotNull), reason: 'reported as saved');
            if (paid != null) expect(debt, isNotNull);
          }
          await again.closeSafely();
          await phone.sets().verifyCurrent();
        }
        expect(saved + refused, 120);
        // In the same isolate Drift finishes all waiting work first. In the background isolate, work that comes later is refused.
        if (background) expect(refused, greaterThan(0), reason: 'the test did close in the middle of work');
      });
      test('a save asked for after closing began never starts; one already running is finished', () async {
        final db = await sets(background: background).open();
        var lateRan = false;
        final running = db.transaction(() async {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          await db.transaction(() => db.writeSetting('running', '1')); // A save inside it is part of the same work.
        });
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final closed = db.closeSafely();
        final late = db.transaction(() async {
          lateRan = true;
          await db.writeSetting('late', '1');
        });
        await expectLater(late, throwsA(anything));
        await running;
        await closed.timeout(const Duration(seconds: 5));
        expect(lateRan, isFalse);
        final again = await phone.sets().open();
        expect((await again.readSetting('running'), await again.readSetting('late')), ('1', null));
        await again.closeSafely();
      });
      test('a transaction that fails while closing leaves nothing behind', () async {
        final db = await sets(background: background).open();
        final half = db.transaction(() async {
          await db.writeSetting('half', '1');
          await Future<void>.delayed(const Duration(milliseconds: 80));
          throw 'stopped';
        });
        unawaited(expectLater(half, throwsA(anything)));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await db.closeSafely().timeout(const Duration(seconds: 5));
        final again = await phone.sets().open();
        expect(await again.readSetting('half'), isNull);
        await again.closeSafely();
      });
      test('25 restores in a row leave no open file', () async {
        var db = await sets(background: background).open();
        await fillSample(db);
        final f = '${phone.dir.path}/b.lbk', s = phone.sets();
        writeBackup(source: s.databasePath('set-0001'), key: phone.keys.map.values.single, out: f, passphrase: 'river lamp cousin orange', createdAt: 1766600000000, installation: 'x', iterations: minIterations);
        for (var i = 0; i < 25; i++) {
          final sub = DebtsRepository(db, testClock).watchAll().listen((_) {})..pause();
          await db.closeSafely();
          final old = phone.sets().currentSet!;
          await sets(background: background).buildSet(i % 5 == 0 ? (p, k) async => restoreRows(path: f, passphrase: 'river lamp cousin orange', work: '$f.w', target: p, key: k) : null);
          // Windows refuses to delete a file that is still open anywhere.
          await phone.sets().deleteSafetySet(old);
          expect(Directory('${phone.root.path}/$old').existsSync(), isFalse, reason: 'round $i');
          db = await sets(background: background).open();
          await sub.cancel();
        }
        await db.closeSafely();
        expect(phone.keys.map, hasLength(1));
      }, timeout: const Timeout(Duration(minutes: 1)));
    });
  }

  group('Keys', () {
    Future<void> start() async {
      final db = await phone.sets().open();
      await fillSample(db);
      await db.closeSafely();
    }

    Map<String, List<int>> files() => {for (final f in phone.root.listSync(recursive: true).whereType<File>()) f.path: f.readAsBytesSync()};

    test('something unusable stored as the key goes to Recovery, and neither key nor file is replaced', () async {
      await start();
      final before = files(), name = phone.keys.map.keys.single;
      for (final bad in ['', 'nonsense', newDatabaseKey().toUpperCase(), newDatabaseKey().substring(1)]) {
        phone.keys.map[name] = bad;
        await expectLater(phone.sets().open(), recovery(RecoveryReason.keyInvalid));
        expect(phone.keys.map, {name: bad});
        expect(files(), before);
      }
    });
    test('a key without its database, and a key without any files, are not treated as a new phone', () async {
      await start();
      final key = {...phone.keys.map};
      File(phone.sets().databasePath('set-0001')).deleteSync();
      await expectLater(phone.sets().open(), recovery(RecoveryReason.fileMissing));
      phone.root.deleteSync(recursive: true);
      await expectLater(phone.sets().open(), recovery(RecoveryReason.setMissing));
      expect(phone.keys.map, key);
      expect(phone.root.listSync(), isEmpty, reason: 'nothing new was made');
    });
    test('when the key cannot be stored, setup, restore and key change stop and the records stay usable', () async {
      phone.keys.refusesWrites = true;
      await expectLater(phone.sets().open(), throwsA(isA<PlatformException>()));
      phone.keys.refusesWrites = false;
      await start();
      final before = files(), keys = {...phone.keys.map};
      phone.keys.refusesWrites = true;
      await expectLater(phone.sets().buildSet(null), throwsA(isA<PlatformException>()));
      await expectLater(phone.sets().changeKey(), throwsA(isA<PlatformException>()));
      phone.keys.refusesWrites = false;
      expect(phone.keys.map, keys);
      expect(files(), before);
      expect(await names(), hasLength(3));
    });
    test('full storage at any step of setup or restore leaves the records as they were', () async {
      const full = FileSystemException('write', 'x', OSError('No space left on device', 28));
      const steps = ['folder', 'key', 'schema', 'fill', 'verify'];
      for (final s in steps) {
        await expectLater(sets(background: false, onStep: (x) => x == s ? throw full : null).open(), throwsA(anything), reason: s);
      }
      await start();
      for (final s in steps) {
        await expectLater(sets(background: false, onStep: (x) => x == s ? throw full : null).buildSet(null), throwsA(full), reason: s);
        expect(await names(), hasLength(3), reason: s);
      }
      expect(reasonFor(full), RecoveryReason.storageFull);
    });
    test('when the pointer itself cannot be written, the old records stay current and unmarked', () async {
      await start();
      final blocked = Directory('${phone.root.path}/slotB')..createSync();
      await expectLater(phone.sets().buildSet(null), throwsA(isA<FileSystemException>()));
      expect(File('${phone.root.path}/set-0001/replaced').existsSync(), isFalse);
      expect(Directory('${phone.root.path}/set-0002').existsSync(), isFalse);
      blocked.deleteSync();
      expect(await names(), hasLength(3));
    });
  });

  group('Files', () {
    late String path;
    setUp(() async {
      final db = await phone.sets().open();
      await fillSample(db);
      await db.closeSafely();
      path = phone.sets().databasePath('set-0001');
    });
    test('an emptied or shortened file is damaged. It never opens as a new, empty record', () async {
      final good = File(path).readAsBytesSync();
      for (final n in [0, 1, 100, 4095]) {
        File(path).writeAsBytesSync(good.sublist(0, n));
        await expectLater(phone.sets().open(), recovery(RecoveryReason.damaged), reason: '$n bytes');
        expect(File(path).lengthSync(), n);
      }
      File(path).writeAsBytesSync(good);
      expect(await names(), hasLength(3));
    });
    test('a damaged beginning and a foreign file are called unreadable, not a wrong key', () async {
      final good = File(path).readAsBytesSync();
      for (final bad in [[...good]..[3] ^= 1, List.filled(8192, 7)]) {
        File(path).writeAsBytesSync(bad);
        await expectLater(phone.sets().open(), recovery(RecoveryReason.unreadable));
        expect(File(path).readAsBytesSync(), bad);
      }
    });
    test('if the newest pointer is damaged, the newest records open, never older ones without a word', () async {
      await phone.sets().buildSet(null);
      final db = await phone.sets().open();
      await DebtsRepository(db, testClock).add(tid(70), lent(70));
      await db.closeSafely();
      final b = File('${phone.root.path}/slotB');
      for (final junk in ['junk', '', '9|set-0001|1']) {
        b.writeAsStringSync(junk);
        expect(await names(), {'P70'}, reason: junk);
        expect(phone.sets().currentSet, 'set-0002');
      }
      // With two sets that could both be meant, the app asks instead of guessing.
      final note = File('${phone.root.path}/set-0002/replaced')..writeAsStringSync('1');
      b.writeAsStringSync('junk');
      File('${phone.root.path}/slotA').writeAsStringSync('junk');
      await expectLater(phone.sets().open(), recovery(RecoveryReason.setMissing));
      expect(note.existsSync(), isTrue);
    });
    test('a stop while going back to a safety backup leaves one clear set', () async {
      await phone.sets().buildSet(null);
      await expectLater(sets(background: false, onStep: (s) => s == 'back-mark' ? throw 'stopped' : null).switchTo('set-0001'), throwsA('stopped'));
      expect(await names(), hasLength(3));
      expect([for (final s in await phone.sets().safetySets()) s.name], ['set-0002']);
      expect(File('${phone.root.path}/set-0001/replaced').existsSync(), isFalse);
    });
    test('a damaged pointer never brings older records back, whenever the app stopped during the switch', () async {
      // Two switches first, so that both slot files exist, as on a phone that has restored before.
      await phone.sets().buildSet(null);
      await phone.sets().switchTo('set-0001');
      var number = 70;
      for (final stop in ['mark', 'slot', 'switched']) {
        final before = await names();
        final run = sets(background: false, onStep: (s) => s == stop ? throw 'stopped' : null).buildSet((path, k) async {
          final db = PrivateDatabase.open(File(path), k, background: false);
          await DebtsRepository(db, testClock).add(tid(number), lent(number));
          await db.closeSafely();
        });
        await expectLater(run, throwsA('stopped'), reason: stop);
        expect(await names(), {'P$number'}, reason: stop);
        expect(before, isNot({'P$number'}));
        // Then either slot is damaged: the newer records still open.
        for (final slot in ['slotA', 'slotB']) {
          final f = File('${phone.root.path}/$slot'), good = f.readAsStringSync();
          f.writeAsStringSync('junk');
          expect(await names(), {'P$number'}, reason: '$stop, $slot');
          f.writeAsStringSync(good);
        }
        number++;
      }
    });
    test('a database without a schema version is damaged: it is kept, not opened, not restored', () async {
      await phone.sets().buildSet(null);
      final old = phone.sets().databasePath('set-0001'), key = phone.keys.map[DatabaseSets.keyName('set-0001')]!;
      openRaw(old, key, wal: true)
        ..userVersion = 0
        ..close();
      final bytes = File(old).readAsBytesSync();
      expect(bytes.length, greaterThan(4096), reason: 'caught by the version, not by the length');
      await expectLater(phone.sets().switchTo('set-0001'), recovery(RecoveryReason.damaged));
      expect(phone.sets().currentSet, 'set-0002');
      final now = phone.sets().databasePath('set-0002');
      openRaw(now, phone.keys.map[DatabaseSets.keyName('set-0002')]!, wal: true)
        ..userVersion = 0
        ..close();
      final kept = File(now).readAsBytesSync();
      await expectLater(phone.sets().open(), recovery(RecoveryReason.damaged));
      expect(File(now).readAsBytesSync(), kept);
      expect(File(old).readAsBytesSync(), bytes);
    });
    test('stopping a restore before the switch changes nothing', () async {
      final keys = {...phone.keys.map};
      await expectLater(phone.sets().buildSet(null, beforeSwitch: () => throw 'person'), throwsA('person'));
      expect(await names(), hasLength(3));
      expect(phone.keys.map, keys);
      expect(Directory('${phone.root.path}/set-0002').existsSync(), isFalse);
    });
  });

  test('every live database query goes through the closer, so none can stall a restore', () {
    var queries = 0, wrapped = 0;
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart') && !f.path.contains('l10n'))) {
      final s = f.readAsStringSync();
      queries += RegExp(r'(?<!ref)\.(watch|watchSingle|watchSingleOrNull)\(\)').allMatches(s).length;
      wrapped += RegExp(r'db\.live\(').allMatches(s).length;
    }
    expect([queries, wrapped], [9, 9], reason: 'wrap a new query in db.live and count it here');
  });

  test('an error is named only as far as it is certain', () {
    SqliteException sql(int c) => SqliteException(extendedResultCode: c, message: '');
    FileSystemException file(int c) => FileSystemException('', '', OSError('', c));
    expect({for (final c in [5, 6, 261, 13, 3, 8, 14, 10, 778, 11, 26, 1, 7, 21]) c: reasonFor(sql(c))}, {
      for (final c in [5, 6, 261]) c: RecoveryReason.busy,
      13: RecoveryReason.storageFull,
      for (final c in [3, 8, 14]) c: RecoveryReason.noAccess,
      for (final c in [10, 778]) c: RecoveryReason.ioError,
      11: RecoveryReason.damaged,
      26: RecoveryReason.unreadable,
      for (final c in [1, 7, 21]) c: RecoveryReason.unknown,
    });
    expect([for (final c in [28, 13, 30]) reasonFor(file(c))], [RecoveryReason.storageFull, RecoveryReason.noAccess, RecoveryReason.ioError]);
    expect(reasonFor(PlatformException(code: 'x')), RecoveryReason.keyStoreError);
    expect(reasonFor(StateError('x')), RecoveryReason.unknown);
  });
}
