import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

import '../common/day.dart';
import 'cipher.dart';
import 'private_database.dart';

/// Backup file: a 32-byte header that isn't secret, then a SQLCipher 4 database locked with the passphrase (TD-07).
const backupMagic = 'PSFLBK01', backupFormat = 1;

/// Provisional until timed on slow phones. Files outside the allowed range are refused before any key work.
const backupIterations = 600000, minIterations = 256000, maxIterations = 1200000;
const minPassphrase = 12, maxBackupBytes = 256 * 1024 * 1024;

enum BackupProblem { notABackup, newerFormat, wrongPassphrase, damaged }

class BackupRefused implements Exception {
  const BackupRefused(this.problem);
  final BackupProblem problem;
  @override
  String toString() => 'BackupRefused(${problem.name})';
}

class BackupSummary {
  const BackupSummary({required this.createdAt, required this.entries, required this.groups});
  final DateTime createdAt;
  final int entries, groups;
}

/// Shared entries still waiting to be sent: the account's opaque server ID, then the entry as it was saved (FR-60).
/// The table is there only when something is waiting.
const unsentColumns = ['account', 'op_id', 'scope_id', 'action', 'content', 'entity_version', 'created_at'];
const unsentActions = {'proposeEntry', 'addExpense', 'proposeSettlement'};

/// Preferences that travel with a backup. The app lock and age answer stay with the phone.
const backupSettings = {'theme', 'solid', 'still', 'hidden', 'debtReminders', 'backupReminders'};

/// The only tables that a backup may contain, with their columns, in an order that satisfies references.
Map<String, List<String>> backupTables() {
  final db = PrivateDatabase(NativeDatabase.memory()); // Never opened; only its description is read.
  return {for (final t in db.allTables) t.actualTableName: [for (final c in t.$columns) c.name]};
}

String _q(String s) => "'${s.replaceAll("'", "''")}'";

int _count(raw.Database db, String sql) => db.select(sql).first.values.first! as int;

(int, int, int) _totals(raw.Database db) => (
  _count(db, 'SELECT count(*) FROM private_debts WHERE deleted_at IS NULL'),
  _count(db, 'SELECT count(*) FROM local_groups WHERE deleted_at IS NULL'),
  _count(db, 'SELECT (SELECT coalesce(sum(amount), 0) FROM private_debts) + (SELECT coalesce(sum(amount), 0) FROM private_repayments) + '
      '(SELECT coalesce(sum(amount), 0) FROM local_expenses) + (SELECT coalesce(sum(amount), 0) FROM local_payments)'),
);

/// Writes a backup of [source] to [out] and checks it. Runs in its own isolate.
BackupSummary writeBackup({
  required String source,
  required String key,
  required String out,
  required String passphrase,
  required int createdAt,
  required String installation,
  int iterations = backupIterations,
  List<List<Object?>> unsent = const [],
}) {
  if (passphrase.length < minPassphrase) throw ArgumentError('passphrase');
  final temp = File('$out.part');
  for (final f in [temp, File(out)]) {
    if (f.existsSync()) f.deleteSync();
  }
  final from = openRaw(source, key, wal: true), to = raw.sqlite3.open(temp.path);
  final tables = backupTables();
  try {
    if (to.select('PRAGMA cipher_version').isEmpty) throw const EncryptionUnavailable('no-cipher');
    to
      ..execute('PRAGMA key = ${_q(passphrase)}')
      ..execute('PRAGMA kdf_iter = $iterations')
      ..execute('PRAGMA temp_store = MEMORY')
      ..execute('PRAGMA journal_mode = MEMORY')
      ..execute('BEGIN');
    from.execute('BEGIN'); // One moment in time, even while the app is in use.
    tables.forEach((t, columns) {
      to.execute('CREATE TABLE $t (${columns.join(', ')})');
      _copy(from, to, t, columns);
    });
    if (unsent.isNotEmpty) {
      to.execute('CREATE TABLE unsent (${unsentColumns.join(', ')})');
      for (final row in unsent) {
        to.execute('INSERT INTO unsent VALUES (${List.filled(unsentColumns.length, '?').join(', ')})', row);
      }
    }
    final (entries, groups, total) = _totals(from);
    to
      ..execute('CREATE TABLE backup_info (format, iterations, created_at, schema_version, entries, groups, total, installation)')
      ..execute('INSERT INTO backup_info VALUES (?, ?, ?, ?, ?, ?, ?, ?)', [backupFormat, iterations, createdAt, PrivateDatabase.currentSchema, entries, groups, total, installation])
      ..execute('COMMIT');
    from.execute('COMMIT');
  } finally {
    from.close();
    to.close();
  }
  final header = ByteData(32);
  for (final (i, b) in ascii.encode(backupMagic).indexed) {
    header.setUint8(i, b);
  }
  header
    ..setUint32(8, backupFormat)
    ..setUint32(12, iterations);
  _join(header.buffer.asUint8List(), temp, File(out));
  temp.deleteSync();
  return readBackup(path: out, passphrase: passphrase, work: '$out.check');
}

void _copy(raw.Database from, raw.Database to, String table, List<String> columns) {
  final filter = table == 'settings' ? ' WHERE name IN (${backupSettings.map(_q).join(', ')})' : '';
  // A backup from an earlier schema lacks the newer columns; they stay empty.
  final have = {for (final r in from.select('PRAGMA table_info($table)')) r['name']};
  columns = [for (final c in columns) if (have.contains(c)) c];
  final read = from.prepare('SELECT ${columns.join(', ')} FROM $table$filter');
  final write = to.prepare('INSERT INTO $table (${columns.join(', ')}) VALUES (${List.filled(columns.length, '?').join(', ')})');
  try {
    final c = read.selectCursor();
    while (c.moveNext()) {
      write.execute(c.current.values);
    }
  } finally {
    read.close();
    write.close();
  }
}

void _join(Uint8List head, File body, File out) {
  final r = body.openSync(), w = out.openSync(mode: FileMode.write);
  try {
    w.writeFromSync(head);
    for (var b = r.readSync(1 << 20); b.isNotEmpty; b = r.readSync(1 << 20)) {
      w.writeFromSync(b);
    }
    w.flushSync();
  } finally {
    r.closeSync();
    w.closeSync();
  }
}

/// Checks a backup as if it came from a stranger. [work] is a temporary file and is removed.
BackupSummary readBackup({required String path, required String passphrase, required String work}) =>
    _withBackup(path, passphrase, work, (_, s) => s);

/// The waiting entries in a backup, checked. They are sent only by the account that made them (FR-62).
List<List<Object?>> readUnsent({required String path, required String passphrase, required String work}) =>
    _withBackup(path, passphrase, work, (from, _) => _unsentRows(from));

bool _has(raw.Database db, String table) => db.select("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", [table]).isNotEmpty;

List<List<Object?>> _unsentRows(raw.Database db) {
  if (db.select("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'unsent'").isEmpty) return const [];
  final rows = [for (final r in db.select('SELECT ${unsentColumns.join(', ')} FROM unsent')) [for (final c in unsentColumns) r[c]]];
  for (final r in rows) {
    final texts = r.take(5).every((v) => v is String && v.isNotEmpty && v.length <= 20000);
    if (!texts || !unsentActions.contains(r[3]) || r[5] is! int? || r[6] is! int) throw const BackupRefused(BackupProblem.damaged);
  }
  return rows;
}

/// Copies checked rows into a new database that already has the app's own structure.
void restoreRows({required String path, required String passphrase, required String work, required String target, required String key}) =>
    _withBackup(path, passphrase, work, (from, _) {
      final to = openRaw(target, key)..execute('PRAGMA foreign_keys = ON');
      try {
        to.execute('BEGIN');
        backupTables().forEach((t, columns) {
          if (_has(from, t)) _copy(from, to, t, columns);
        });
        if (_totals(to) != _totals(from)) throw const BackupRefused(BackupProblem.damaged);
        to.execute('COMMIT');
      } on raw.SqliteException {
        throw const BackupRefused(BackupProblem.damaged);
      } finally {
        to.close();
      }
    });

T _withBackup<T>(String path, String passphrase, String work, T Function(raw.Database, BackupSummary) use) {
  requireCipher();
  final file = File(path), size = file.lengthSync();
  if (size < 32 + 4096 || size > maxBackupBytes || (size - 32) % 4096 != 0) throw const BackupRefused(BackupProblem.notABackup);
  final r = file.openSync(), copy = File(work);
  final int iterations;
  try {
    final h = r.readSync(32), v = ByteData.sublistView(h);
    if (latin1.decode(h.sublist(0, 8)) != backupMagic) throw const BackupRefused(BackupProblem.notABackup);
    if (v.getUint32(8) > backupFormat) throw const BackupRefused(BackupProblem.newerFormat);
    iterations = v.getUint32(12);
    if (v.getUint32(8) != backupFormat || iterations < minIterations || iterations > maxIterations) throw const BackupRefused(BackupProblem.notABackup);
    final w = copy.openSync(mode: FileMode.write);
    try {
      for (var b = r.readSync(1 << 20); b.isNotEmpty; b = r.readSync(1 << 20)) {
        w.writeFromSync(b);
      }
    } finally {
      w.closeSync();
    }
  } finally {
    r.closeSync();
  }
  final db = raw.sqlite3.open(work, mode: raw.OpenMode.readWrite);
  try {
    db
      ..execute('PRAGMA key = ${_q(passphrase)}')
      ..execute('PRAGMA kdf_iter = $iterations')
      ..execute('PRAGMA temp_store = MEMORY')
      ..execute('PRAGMA trusted_schema = OFF');
    try {
      db.select('SELECT count(*) FROM sqlite_master');
    } on raw.SqliteException {
      throw const BackupRefused(BackupProblem.wrongPassphrase); // Or a damaged beginning. They can't be told apart.
    }
    try {
      return use(db, _inspect(db, iterations));
    } on raw.SqliteException {
      throw const BackupRefused(BackupProblem.damaged);
    } on TypeError {
      throw const BackupRefused(BackupProblem.damaged); // A value of the wrong kind.
    }
  } finally {
    db.close();
    for (final s in ['', '-journal', '-wal', '-shm']) {
      if (File('$work$s').existsSync()) File('$work$s').deleteSync();
    }
  }
}

BackupSummary _inspect(raw.Database db, int iterations) {
  void need(bool ok) => ok ? null : throw const BackupRefused(BackupProblem.damaged);
  need(db.select('PRAGMA cipher_integrity_check').isEmpty);
  need(db.select('PRAGMA integrity_check').first.values.first == 'ok');
  final tables = {...backupTables(), 'backup_info': ['format', 'iterations', 'created_at', 'schema_version', 'entries', 'groups', 'total', 'installation']};
  final found = {for (final r in db.select('SELECT type, name FROM sqlite_master')) '${r['type']}:${r['name']}'};
  if (found.contains('table:unsent')) tables['unsent'] = unsentColumns;
  final people = found.contains('table:contacts');
  if (!people) tables.remove('contacts'); // Allowed only in a backup from schema 1, checked below.
  need(found.length == tables.length && tables.keys.every((t) => found.contains('table:$t')));
  // Schema 2 added a time to debts and repayments, schema 3 to group bills and payments.
  final groupTimes = db.select("SELECT 1 FROM pragma_table_xinfo('local_expenses') WHERE name = 'time'").isNotEmpty;
  for (final t in [if (!people) ...['private_debts', 'private_repayments'], if (!groupTimes) ...['local_expenses', 'local_payments']]) {
    tables[t] = [for (final c in tables[t]!) if (c != 'time') c];
  }
  tables.forEach((t, columns) {
    final have = [for (final r in db.select('PRAGMA table_xinfo($t)')) r['name']];
    need(have.length == columns.length && columns.every(have.contains));
  });
  final info = db.select('SELECT * FROM backup_info');
  need(info.length == 1);
  final i = info.first, at = i['created_at'];
  _unsentRows(db);
  final (entries, groups, total) = _totals(db);
  if ((i['schema_version'] as int) > PrivateDatabase.currentSchema) throw const BackupRefused(BackupProblem.newerFormat);
  need(people == (i['schema_version'] as int) >= 2 && groupTimes == (i['schema_version'] as int) >= 3);
  need(i['format'] == backupFormat && i['iterations'] == iterations && i['entries'] == entries && i['groups'] == groups && i['total'] == total);
  need(at is int && at > 0 && isDay(dayOf(DateTime.fromMillisecondsSinceEpoch(at))));
  return BackupSummary(createdAt: DateTime.fromMillisecondsSinceEpoch(at as int), entries: entries, groups: groups);
}
