import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:flutter/services.dart' show PlatformException;
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../security/key_store.dart';
import 'cipher.dart';
import 'private_database.dart';
import 'record_check.dart';

enum RecoveryReason {
  /// The phone's key storage didn't answer.
  keyStoreError,
  keyMissing,

  /// Something is stored as the key, but it can't be one.
  keyInvalid,

  /// The key doesn't open the file. SQLCipher answers the same for a wrong key, a damaged beginning and a foreign file.
  unreadable,
  fileMissing,
  setMissing,
  damaged,
  newerVersion,
  busy,
  storageFull,
  noAccess,
  ioError,
  unknown,
}

/// Names a failure only as far as its cause is certain.
RecoveryReason reasonFor(Object e) => switch (e) {
  NeedsRecovery(:final reason) => reason,
  DriftRemoteException(:final remoteCause) => reasonFor(remoteCause),
  SqliteException(:final resultCode) => switch (resultCode) {
    5 || 6 => RecoveryReason.busy, // BUSY, LOCKED
    13 => RecoveryReason.storageFull, // FULL
    3 || 8 || 14 || 23 => RecoveryReason.noAccess, // PERM, READONLY, CANTOPEN, AUTH
    10 => RecoveryReason.ioError, // IOERR
    11 => RecoveryReason.damaged, // CORRUPT
    26 => RecoveryReason.unreadable, // NOTADB
    _ => RecoveryReason.unknown,
  },
  FileSystemException(:final osError) => switch (osError?.errorCode) {
    28 || 112 => RecoveryReason.storageFull, // Android, Windows
    13 || 1 || 5 when !(Platform.isAndroid && osError?.errorCode == 5) => RecoveryReason.noAccess,
    null => RecoveryReason.unknown,
    _ => RecoveryReason.ioError,
  },
  PlatformException() => RecoveryReason.keyStoreError,
  _ => RecoveryReason.unknown,
};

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
  DatabaseSets(this.root, this.keys, {this.onStep, this.background = true, this.scope = ''});
  final Directory root;

  /// Put before each key's name, so that every account's records have keys of their own.
  final String scope;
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
  String keyOf(String set) => '$scope${keyName(set)}';
  String nextKeyOf(String set) => '$scope${nextKeyName(set)}';
  void _step(String s) => onStep?.call(s);

  // --- Slots

  static int _sum(String s) => s.codeUnits.fold(0x811c9dc5, (h, c) => ((h ^ c) * 0x01000193) & 0xffffffff);

  (int, String)? _slot(String name) {
    if (!_file(name).existsSync()) return null;
    final v = latin1.decode(_file(name).readAsBytesSync()).split('|'); // A read error must not look like a missing slot.
    try {
      if (v.length == 3 && _setName.hasMatch(v[1]) && int.parse(v[2]) == _sum('${v[0]}|${v[1]}')) return (int.parse(v[0]), v[1]);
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
      names = (await keys.names()).where((n) => n.startsWith('${scope}private.')).toSet();
    } on Exception {
      throw const NeedsRecovery(RecoveryReason.keyStoreError);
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
    _checkPointer();
    await _removeUnfinished();
    await _keepBeforeUpgrade(currentSet!);
    return _openSet(currentSet!);
  }

  /// A set is marked as replaced only once a checked set is ready to take its place, and before the pointer moves. So a
  /// marked set is never shown as current: not after a stop in the middle of a switch, nor after later damage to a slot.
  void _checkPointer() {
    final now = currentSet!, bothRead = _slot('slotA') != null && _slot('slotB') != null;
    final finished = {for (final s in _sets()) if (!_building(s).existsSync()) s};
    if (_replaced(now).existsSync()) {
      // The set that took over may still carry the mark of being built.
      final left = {for (final s in _sets()) if (!_replaced(s).existsSync()) s};
      if (left.length == 1) {
        _point(left.single);
      } else if (left.isEmpty && bothRead) {
        _replaced(now).deleteSync(); // Stopped between the two notes while going back: nothing moved.
      } else {
        throw const NeedsRecovery(RecoveryReason.setMissing);
      }
    }
    if (!bothRead) return;
    for (final s in finished) {
      if (s != currentSet && !_replaced(s).existsSync()) _markReplaced(s);
    }
  }

  /// Only a note for later. The switch is already complete, so a full disk here must not report a failed restore.
  void _markReplaced(String set) {
    try {
      _writeFlushed(_replaced(set), '${DateTime.now().millisecondsSinceEpoch}');
    } on FileSystemException {
      // Written at the next start.
    }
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

  /// Before records of an earlier version are upgraded, they are copied as they are into a safety backup. Without room
  /// for the copy nothing is upgraded, and the records stay untouched.
  Future<void> _keepBeforeUpgrade(String current) async {
    final key = await _workingKey(current), path = databasePath(current);
    final version = await Isolate.run(() => _versionOf(path, key));
    if (version >= PrivateDatabase.currentSchema) return;
    final used = _sets().map((s) => int.parse(_setName.firstMatch(s)![1]!)).fold(0, (a, b) => a > b ? a : b);
    final set = 'set-${(used + 1).toString().padLeft(4, '0')}', copy = databasePath(set);
    try {
      _step('keep-folder');
      Directory(p.join(root.path, set)).createSync();
      _writeFlushed(_building(set), '1');
      await keys.write(keyOf(set), key);
      if (await keys.read(keyOf(set)) != key) throw const NeedsRecovery(RecoveryReason.keyStoreError);
      _step('keep-copy');
      for (final s in ['', '-wal']) {
        if (File('$path$s').existsSync()) File('$path$s').copySync('$copy$s');
      }
      await Isolate.run(() => _checkCopy(copy, key, version));
      _writeFlushed(_replaced(set), '${DateTime.now().millisecondsSinceEpoch}');
      _building(set).deleteSync();
    } catch (_) {
      if (onStep == null) await _delete(set);
      rethrow;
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
      key = await keys.read(keyOf(set));
      next = await keys.read(nextKeyOf(set));
    } on Exception {
      throw const NeedsRecovery(RecoveryReason.keyStoreError);
    }
    if (key == null && next == null) throw const NeedsRecovery(RecoveryReason.keyMissing);
    final usable = [for (final k in [key, next].nonNulls) if (isDatabaseKey(k)) k];
    if (usable.isEmpty) throw const NeedsRecovery(RecoveryReason.keyInvalid);
    for (final k in usable) {
      final problem = await Isolate.run(() => _probe(path, k));
      if (problem == RecoveryReason.unreadable) continue;
      if (problem != null) throw NeedsRecovery(problem);
      if (k != key) await keys.write(keyOf(set), k);
      if (next != null) await keys.delete(nextKeyOf(set));
      return k;
    }
    throw const NeedsRecovery(RecoveryReason.unreadable);
  }

  // --- Building and switching

  /// Creates a complete new set, checks it, then makes it current. The set that was current becomes a safety backup.
  /// Until [beforeSwitch] returns, nothing has changed; it may throw to give up.
  Future<String> buildSet(Future<void> Function(String path, String key)? fill, {int? firstNumber, void Function()? beforeSwitch}) async {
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
      await keys.write(keyOf(set), key);
      if (await keys.read(keyOf(set)) != key) throw const NeedsRecovery(RecoveryReason.keyStoreError);
      _step('schema');
      final db = PrivateDatabase.open(File(path), key, background: false);
      try {
        await db.customSelect('SELECT 1').get();
      } finally {
        await db.close();
      }
      _step('fill');
      await fill?.call(path, key);
      _step('accounts');
      if (before != null) _carryAccounts(before, set);
      _step('verify');
      await Isolate.run(() => _verify(path, key));
      beforeSwitch?.call();
      // Before the switch, never after: once the pointer has moved, nothing may let the old records pass as current.
      if (before != null) _writeFlushed(_replaced(before), '${DateTime.now().millisecondsSinceEpoch}');
      _step('mark');
      _point(set);
    } catch (_) {
      // An error, not a stopped app: the old set is still current, so tidy up now.
      if (currentSet != set && onStep == null) {
        if (before != null && _replaced(before).existsSync()) _replaced(before).deleteSync();
        await _delete(set);
      }
      rethrow;
    }
    _step('switched');
    try {
      _building(set).deleteSync();
    } on FileSystemException {
      // Removed at the next start.
    }
    return set;
  }

  /// Proves that the current set, once closed, opens again and is complete (restore step 6).
  Future<void> verifyCurrent() async {
    final set = currentSet!, key = await _workingKey(set), path = databasePath(set);
    await Isolate.run(() => _verify(path, key));
  }

  /// Account files are not part of what a restore or going back replaces, so the current ones move on with the pointer.
  void _carryAccounts(String from, String to) {
    Iterable<File> accounts(String set) => [
      if (Directory(p.join(root.path, set)).existsSync())
        for (final f in Directory(p.join(root.path, set)).listSync().whereType<File>())
          if (p.basename(f.path).startsWith('account-')) f,
    ];
    for (final f in accounts(to)) {
      f.deleteSync();
    }
    for (final f in accounts(from)) {
      if (f.path.endsWith('-shm')) continue; // Rebuilt by SQLite.
      final copy = f.copySync(p.join(root.path, to, p.basename(f.path)));
      final h = copy.openSync(mode: FileMode.append);
      try {
        h.flushSync();
      } finally {
        h.closeSync();
      }
    }
  }

  // --- Safety backups

  Future<List<SafetySet>> safetySets() async {
    final now = currentSet, names = await keys.names();
    return [
      for (final s in _sets())
        if (s != now && !_building(s).existsSync())
          SafetySet(s, _replacedAt(s), Directory(p.join(root.path, s)).listSync().whereType<File>().fold(0, (a, f) => a + f.lengthSync()), hasKey: names.contains(keyOf(s))),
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
    _step('accounts');
    _carryAccounts(before, set);
    _writeFlushed(_replaced(before), '${DateTime.now().millisecondsSinceEpoch}');
    if (_replaced(set).existsSync()) _replaced(set).deleteSync();
    _step('back-mark');
    _point(set);
  }

  Future<void> deleteSafetySet(String set) async {
    if (set != currentSet && _setName.hasMatch(set)) await _delete(set);
  }

  /// The key goes first, so anything left of the files can't be read.
  Future<void> _delete(String set) async {
    await keys.delete(keyOf(set));
    await keys.delete(nextKeyOf(set));
    final d = Directory(p.join(root.path, set));
    if (d.existsSync()) d.deleteSync(recursive: true);
  }

  // --- Changing the key

  /// Re-encrypts the current database with a new key. Every connection must be closed first (SE-04).
  Future<void> changeKey() async {
    final set = currentSet!, path = databasePath(set), key = await _workingKey(set), next = newDatabaseKey();
    _step('next-key');
    await keys.write(nextKeyOf(set), next);
    if (await keys.read(nextKeyOf(set)) != next) throw const NeedsRecovery(RecoveryReason.keyStoreError);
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
    await keys.write(keyOf(set), next);
    _step('old-key');
    await keys.delete(nextKeyOf(set));
  }
}

/// What stops [key] from opening the file at [path], or null when it opens.
RecoveryReason? _probe(String path, String key) {
  try {
    if (File(path).lengthSync() < 4096) return RecoveryReason.damaged; // An emptied file would open as a new, empty database.
    final log = File('$path-wal'), unclean = log.existsSync() && log.lengthSync() > 0; // The app didn't close normally.
    final db = openRaw(path, key, wal: true);
    try {
      if (db.userVersion > PrivateDatabase.currentSchema) return RecoveryReason.newerVersion;
      return db.userVersion < 1 || (unclean && !isIntact(db)) ? RecoveryReason.damaged : null;
    } finally {
      db.close();
    }
  } on EncryptionUnavailable {
    rethrow; // A plain file, or no encryption at all.
  } on Exception catch (e) {
    return reasonFor(e);
  }
}

int _versionOf(String path, String key) {
  final db = openRaw(path, key, wal: true);
  try {
    return db.userVersion;
  } finally {
    db.close();
  }
}

/// The copy opens with the same key, is whole and is of the same version. Closing it folds its log into the file.
void _checkCopy(String path, String key, int version) {
  final db = openRaw(path, key, wal: true);
  try {
    if (db.userVersion != version || !isIntact(db)) throw const NeedsRecovery(RecoveryReason.damaged);
  } finally {
    db.close();
  }
  final h = File(path).openSync(mode: FileMode.append);
  try {
    h.flushSync();
  } finally {
    h.closeSync();
  }
}

void _verify(String path, String key) {
  final db = openRaw(path, key);
  try {
    if (db.userVersion < 1 || !isIntact(db)) throw const NeedsRecovery(RecoveryReason.damaged);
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
