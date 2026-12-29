// Every released version's records and backup files must open in this version with nothing lost or changed.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/backup_file.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/database/private_database.dart';

import '../support.dart';

final fixtureKey = 'ab' * 32;
const fixturePass = 'synthetic passphrase for tests';
const released = {'v0.1.0': 1, 'v0.2.0': 2, 'v0.3.0': 3};

Map<String, Object?> expected(String tag) => jsonDecode(File('test/fixtures/$tag.json').readAsStringSync()) as Map<String, Object?>;

/// Every old row is still there with the same values. Columns added since are empty.
void expectKept(String tag, String path, String key, {Set<String>? settings}) {
  final db = openRaw(path, key);
  try {
    expect(db.userVersion, PrivateDatabase.currentSchema);
    (expected(tag)['tables']! as Map<String, Object?>).forEach((table, value) {
      var old = (value! as List<Object?>).cast<Map<String, Object?>>();
      if (table == 'settings') old = [...old]..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
      if (table == 'settings' && settings != null) old = [for (final r in old) if (settings.contains(r['name'])) r];
      var now = [for (final r in db.select('SELECT * FROM $table ORDER BY ${table == 'settings' ? 'name' : 'rowid'}')) Map<String, Object?>.from(r)];
      // A restore also notes when it happened and keeps the phone's own settings.
      if (table == 'settings' && settings != null) now = [for (final r in now) if (settings.contains(r['name'])) r];
      expect(now.length, old.length, reason: '$tag $table');
      for (var i = 0; i < old.length; i++) {
        for (final column in now[i].keys) {
          expect(now[i][column], old[i][column], reason: '$tag $table row $i $column');
        }
        expect(now[i].keys, containsAll(old[i].keys), reason: '$tag $table');
      }
    });
    expect(isIntact(db), isTrue);
  } finally {
    db.close();
  }
}

/// Stops after the schema has changed and before Drift notes the new version, as a killed app would.
class StoppedAfterUpgrade extends PrivateDatabase {
  StoppedAfterUpgrade(super.e);
  @override
  MigrationStrategy get migration => MigrationStrategy(onUpgrade: super.migration.onUpgrade, beforeOpen: (_) async => throw StateError('stopped'));
}

void main() {
  late TestPhone phone;
  setUp(() => phone = TestPhone());
  tearDown(() => phone.close());

  /// A phone holding what [tag] left behind. Returns the database's path.
  Future<String> install(String tag) async {
    final sets = phone.sets();
    await (await sets.open()).close();
    final set = sets.currentSet!, path = sets.databasePath(set);
    for (final s in ['-wal', '-shm']) {
      if (File('$path$s').existsSync()) File('$path$s').deleteSync();
    }
    File('test/fixtures/$tag.db').copySync(path);
    phone.keys.map[DatabaseSets.keyName(set)] = fixtureKey;
    return path;
  }

  /// Opens the records as the app does. Drift upgrades them at the first question, not before.
  Future<void> openRecords() async {
    final db = await phone.sets().open();
    await db.customSelect('SELECT 1').get();
    await db.close();
  }

  for (final MapEntry(key: tag, value: schema) in released.entries) {
    group('from $tag', () {
      test('records open and nothing is lost or changed', () async {
        final path = await install(tag);
        expect(expected(tag)['schema'], schema);
        await openRecords();
        expectKept(tag, path, fixtureKey);
        await phone.sets().verifyCurrent();
      });

      test('the records as they were are kept as a safety backup first, once', () async {
        final path = await install(tag), before = File(path).readAsBytesSync();
        await openRecords();
        await openRecords();
        final kept = await phone.sets().safetySets();
        expect(kept, hasLength(schema < PrivateDatabase.currentSchema ? 1 : 0));
        if (kept.isEmpty) return;
        expect(kept.single.hasKey, isTrue);
        final copy = phone.sets().databasePath(kept.single.name);
        expect(File(copy).readAsBytesSync(), before);
        // Going back to it brings the same records, upgraded again.
        await phone.sets().switchTo(kept.single.name);
        await openRecords();
        expectKept(tag, copy, fixtureKey);
      });

      test('a stop while that copy is made leaves the records as they were', () async {
        if (schema >= PrivateDatabase.currentSchema) return;
        final path = await install(tag), before = File(path).readAsBytesSync();
        for (final stop in ['keep-folder', 'keep-copy']) {
          await expectLater(phone.sets(onStep: (s) => s == stop ? throw 'stopped' : null).open(), throwsA('stopped'), reason: stop);
          expect(File(path).readAsBytesSync(), before, reason: stop);
        }
        await openRecords();
        expectKept(tag, path, fixtureKey);
        expect(await phone.sets().safetySets(), hasLength(1));
      });

      test('an upgrade stopped before the version was noted leaves records that open', () async {
        final path = await install(tag);
        final db = StoppedAfterUpgrade(NativeDatabase(File(path), setup: (raw) => unlockDatabase(raw, fixtureKey)));
        if (schema < PrivateDatabase.currentSchema) {
          await expectLater(db.customSelect('SELECT 1').get(), throwsA(anything));
        }
        await db.close();
        // The version was noted together with the change, not left for afterwards.
        final after = openRaw(path, fixtureKey);
        expect(after.userVersion, PrivateDatabase.currentSchema);
        after.close();
        await openRecords();
        expectKept(tag, path, fixtureKey);
      });

      test('a phone already left half upgraded opens', () async {
        final path = await install(tag);
        await openRecords();
        openRaw(path, fixtureKey)
          ..userVersion = schema
          ..close();
        await openRecords();
        expectKept(tag, path, fixtureKey);
      });

      test('its backup file restores everything', () async {
        final file = 'test/fixtures/$tag.lbk', sets = phone.sets();
        await (await sets.open()).close();
        final work = '${phone.dir.path}/work';
        expect(readBackup(path: file, passphrase: fixturePass, work: work).groups, 1);
        await sets.buildSet((p, k) async => restoreRows(path: file, passphrase: fixturePass, work: work, target: p, key: k));
        final set = sets.currentSet!;
        expectKept(tag, sets.databasePath(set), phone.keys.map[DatabaseSets.keyName(set)]!, settings: backupSettings);
      });
    });
  }
}
