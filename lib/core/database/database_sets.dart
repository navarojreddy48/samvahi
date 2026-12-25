import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../security/key_store.dart';
import 'cipher.dart';
import 'private_database.dart';
import 'record_check.dart';

enum RecoveryReason { storageError, keyMissing, wrongKey, fileMissing, setMissing, damaged, newerVersion }

/// The records can't be opened. Nothing was deleted and no key was replaced (FR-64).
class NeedsRecovery implements Exception {
  const NeedsRecovery(this.reason);
  final RecoveryReason reason;
  @override
  String toString() => 'NeedsRecovery(${reason.name})';
}

class SafetySet {
  const SafetySet(this.name, this.replacedAt, this.bytes, {required this.hasKey});
  final String name;
  final DateTime replacedAt;
  final int bytes;

  /// False for a locked file that was kept after its key was lost.
  final bool hasKey;
}

/// Called before each step that changes something. Tests throw here to imitate a stopped app.
typedef StepHook = void Function(String step);

/// Folders of databases, and the two small slot files that say which folder is current (TD-08).
///
/// Files are never replaced. A new set is built and checked beside the current one, then the older slot is rewritten.
class DatabaseSets {
  DatabaseSets(this.root, this.keys, {this.onStep, this.background = true});
  final Directory root;
  final KeyStore keys;
  final StepHook? onStep;
  final bool background;

  static const fileName = 'private.db';
  static final _setName = RegExp(r'^set-(\d{4,})$');

  File _file(String name) => File(p.join(root.path, name));
  String databasePath(String set) => p.join(root.path, set, fileName);
  File _building(String set) => File(p.join(root.path, set, 'building'));
  File _replaced(String set) => File(p.join(root.path, set, 'replaced'));
  static String keyName(String set) => 'private.$set';
  static String nextKeyName(String set) => 'private.$set.next';
  void _step(String s) => onStep?.call(s);

  // --- Slots

  static int _sum(String s) => s.codeUnits.fold(0x811c9dc5, (h, c) => ((h ^ c) * 0x01000193) & 0xffffffff);

  (int, String)? _slot(String name) {
    try {
      final v = _file(name).readAsStringSync().split('|');
      if (v.length == 3 && _setName.hasMatch(v[1]) && int.parse(v[2]) == _sum('${v[0]}|${v[1]}')) return (int.parse(v[0]), v[1]);
    } on FileSystemException {
      // A missing slot has no answer.
    } on FormatException {
      // A half-written slot has no answer; the other one is used.
    }
    return null;
  }

  (int, String)? _current() {
    final a = _slot('slotA'), b = _slot('slotB');
    if (a == null || b == null) return a ?? b;
    return a.$1 > b.$1 ? a : b;
  }

  String? get currentSet => _current()?.$2;

  void _point(String set) {
    final now = _current(), a = _slot('slotA');
    final target = now != null && a != null && a.$1 == now.$1 ? 'slotB' : 'slotA';
    final body = '${(now?.$1 ?? 0) + 1}|$set';
    _step('slot');
    _writeFlushed(_file(target), '$body|${_sum(body)}');
  }

  static void _writeFlushed(File f, String text) {
    final h = f.openSync(mode: FileMode.write);
    try {
      h
        ..writeStringSync(text)
        ..flushSync();
    } finally {
      h.closeSync();
    }
  }

  Set<String> _sets() => {
    for (final d in root.listSync().whereType<Directory>())
      if (_setName.hasMatch(p.basename(d.path))) p.basename(d.path),
  };

  // --- Opening

  /// Opens the current set, or creates the first one on a truly new installation.
  Future<PrivateDatabase> open() async {
    requireCipher();
    root.createSync(recursive: true);
    final Set<String> names;
    try {
      names = (await keys.names()).where((n) => n.startsWith('private.')).toSet();
    } on Exception {
      throw const NeedsRecovery(RecoveryReason.storageError);
    }
    final setup = _file('setup'), now = _current(), sets = _sets();
    if (setup.existsSync()) {
      // The marker is removed before any record is accepted, so this set has never held one.
      if ((now != null && now.$1 != 1) || sets.any((s) => s != 'set-0001')) throw const NeedsRecovery(RecoveryReason.damaged);
      await _firstSetup();
    } else if (now == null) {
      final untouched = sets.isEmpty && names.isEmpty && !_file('slotA').existsSync() && !_file('slotB').existsSync();
      if (!untouched) throw const NeedsRecovery(RecoveryReason.setMissing);
      await _firstSetup();
    }
    await _removeUnfinished();
    return _openSet(currentSet!);
  }

  Future<void> _firstSetup() async {
    _writeFlushed(_file('setup'), '1');
    for (final n in ['slotA', 'slotB']) {
      if (_file(n).existsSync()) _file(n).deleteSync();
    }
    await _delete('set-0001');
    await buildSet(null, firstNumber: 1);
    _step('setup-done');
    _file('setup').deleteSync();
  }

  /// Removes sets whose building never finished. A finished set is never removed here.
  Future<void> _removeUnfinished() async {
    final now = currentSet;
    for (final s in _sets()) {
      if (!_building(s).existsSync()) continue;
      if (s == now) {
        _building(s).deleteSync();
      } else {
        await _delete(s);
      }
    }
  }

  Future<PrivateDatabase> _openSet(String set) async {
    final key = await _workingKey(set);
    return PrivateDatabase.open(File(databasePath(set)), key, background: background);
  }

  /// Finds the key that opens [set], including after an interrupted key change, and checks the file.
  Future<String> _workingKey(String set) async {
    final path = databasePath(set);
    if (!File(path).existsSync()) throw const NeedsRecovery(RecoveryReason.fileMissing);
    final String? key, next;
    try {
      key = await keys.read(keyName(set));
      next = await keys.read(nextKeyName(set));
    } on Exception {
      throw const NeedsRecovery(RecoveryReason.storageError);
    }
    if (key == null && next == null) throw const NeedsRecovery(RecoveryReason.keyMissing);
    for (final k in [key, next].nonNulls) {
      final r = await Isolate.run(() => _probe(path, k));
      switch (r) {
        case _Probe.wrongKey:
          continue;
        case _Probe.unavailable:
          throw const NeedsRecovery(RecoveryReason.storageError);
        case _Probe.damaged:
          throw const NeedsRecovery(RecoveryReason.damaged);
        case _Probe.newer:
          throw const NeedsRecovery(RecoveryReason.newerVersion);
        case _Probe.good:
          if (k != key) await keys.write(keyName(set), k);
          if (next != null) await keys.delete(nextKeyName(set));
          return k;
      }
    }
    throw const NeedsRecovery(RecoveryReason.wrongKey);
  }

  // --- Building and switching

  /// Creates a complete new set, checks it, then makes it current. The set that was current becomes a safety backup.
  Future<String> buildSet(Future<void> Function(String path, String key)? fill, {int? firstNumber}) async {
    final before = currentSet;
    final used = [..._sets(), ?before].map((s) => int.parse(_setName.firstMatch(s)![1]!));
    final number = firstNumber ?? used.fold(0, (a, b) => a > b ? a : b) + 1;
    final set = 'set-${number.toString().padLeft(4, '0')}', path = databasePath(set);
    try {
      _step('folder');
      Directory(p.join(root.path, set)).createSync();
      _writeFlushed(_building(set), '1');
      final key = newDatabaseKey();
      _step('key');
      await keys.write(keyName(set), key);
      if (await keys.read(keyName(set)) != key) throw const NeedsRecovery(RecoveryReason.storageError);
      _step('schema');
      final db = PrivateDatabase.open(File(path), key, background: false);
      try {
        await db.customSelect('SELECT 1').get();
      } finally {
        await db.close();
      }
      _step('fill');
      await fill?.call(path, key);
      _step('verify');
      await Isolate.run(() => _verify(path, key));
      _point(set);
    } catch (_) {
      // An error, not a stopped app: the old set is still current, so tidy up now.
      if (currentSet != set && onStep == null) await _delete(set);
      rethrow;
    }
    _step('mark');
    if (before != null) _writeFlushed(_replaced(before), '${DateTime.now().millisecondsSinceEpoch}');
    _building(set).deleteSync();
    return set;
  }

  /// Proves that the current set, once closed, opens again and is complete (restore step 6).
  Future<void> verifyCurrent() async {
    final set = currentSet!, key = await _workingKey(set), path = databasePath(set);
    await Isolate.run(() => _verify(path, key));
  }

  // --- Safety backups

  Future<List<SafetySet>> safetySets() async {
    final now = currentSet, names = await keys.names();
    return [
      for (final s in _sets())
        if (s != now && !_building(s).existsSync())
          SafetySet(s, _replacedAt(s), Directory(p.join(root.path, s)).listSync().whereType<File>().fold(0, (a, f) => a + f.lengthSync()), hasKey: names.contains(keyName(s))),
    ]..sort((a, b) => b.replacedAt.compareTo(a.replacedAt));
  }

  DateTime _replacedAt(String set) {
    final f = _replaced(set), ms = f.existsSync() ? int.tryParse(f.readAsStringSync()) : null;
    return ms == null ? Directory(p.join(root.path, set)).statSync().modified : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Goes back to a safety backup. The records that were current are kept as a safety backup in turn.
  /// [prepare] may write phone settings, such as the app lock, into that set before it becomes current.
  Future<void> switchTo(String set, {void Function(String path, String key)? prepare}) async {
    final before = currentSet!;
    if (set == before || !_sets().contains(set)) return;
    final key = await _workingKey(set), path = databasePath(set);
    prepare?.call(path, key);
    await Isolate.run(() => _verify(path, key));
    _point(set);
    _writeFlushed(_replaced(before), '${DateTime.now().millisecondsSinceEpoch}');
    if (_replaced(set).existsSync()) _replaced(set).deleteSync();
  }

  Future<void> deleteSafetySet(String set) async {
    if (set != currentSet && _setName.hasMatch(set)) await _delete(set);
  }

  /// The key goes first, so anything left of the files can't be read.
  Future<void> _delete(String set) async {
    await keys.delete(keyName(set));
    await keys.delete(nextKeyName(set));
    final d = Directory(p.join(root.path, set));
    if (d.existsSync()) d.deleteSync(recursive: true);
  }

  // --- Changing the key

  /// Re-encrypts the current database with a new key. Every connection must be closed first (SE-04).
  Future<void> changeKey() async {
    final set = currentSet!, path = databasePath(set), key = await _workingKey(set), next = newDatabaseKey();
    _step('next-key');
    await keys.write(nextKeyName(set), next);
    if (await keys.read(nextKeyName(set)) != next) throw const NeedsRecovery(RecoveryReason.storageError);
    _step('rekey');
    await Isolate.run(() {
      final db = openRaw(path, key);
      try {
        db.execute("PRAGMA rekey = \"x'$next'\"");
      } finally {
        db.close();
      }
      _verify(path, next);
    });
    _step('current-key');
    await keys.write(keyName(set), next);
    _step('old-key');
    await keys.delete(nextKeyName(set));
  }
}

enum _Probe { good, wrongKey, damaged, newer, unavailable }

_Probe _probe(String path, String key) {
  final unfinished = File('$path-wal');
  final check = unfinished.existsSync() && unfinished.lengthSync() > 0; // The app didn't close normally.
  try {
    final db = openRaw(path, key, wal: true);
    try {
      if (db.userVersion > PrivateDatabase.currentSchema) return _Probe.newer;
      return check && !isIntact(db) ? _Probe.damaged : _Probe.good;
    } finally {
      db.close();
    }
  } on SqliteException catch (e) {
    // Only "not a database" can mean a wrong key. Anything else, such as a busy file or full storage, may pass.
    return switch (e.resultCode) {
      26 => _Probe.wrongKey, // SQLITE_NOTADB
      11 => _Probe.damaged, // SQLITE_CORRUPT
      _ => _Probe.unavailable,
    };
  }
}

void _verify(String path, String key) {
  final db = openRaw(path, key);
  try {
    if (!isIntact(db)) throw const NeedsRecovery(RecoveryReason.damaged);
    checkRecords(db);
  } finally {
    db.close();
  }
  final h = File(path).openSync(mode: FileMode.append); // Android writes the file to storage before the switch.
  try {
    h.flushSync();
  } finally {
    h.closeSync();
  }
}
