import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

import 'private_database.dart';
import 'record_check.dart';

/// The tables that hold records, each after the tables it refers to. Settings are about the phone, not the records.
const recordTables = [
  'private_debts',
  'private_repayments',
  'record_versions',
  'local_groups',
  'local_people',
  'local_expenses',
  'local_shares',
  'local_payments',
  'contacts',
  'reminders',
];

/// Each table's rows, as plain values.
typedef Records = Map<String, List<Map<String, Object?>>>;

/// The snapshot was written by a newer version of the app.
class NewerRecords implements Exception {
  const NewerRecords();
}

TableInfo<Table, dynamic> _table(PrivateDatabase db, String name) => db.allTables.firstWhere((t) => t.actualTableName == name);

/// The history's own counter differs from phone to phone, so it isn't part of a record.
List<String> _columns(PrivateDatabase db, String table) => [for (final c in _table(db, table).$columns) if (!(table == 'record_versions' && c.name == 'seq')) c.name];

Future<Records> readRecords(PrivateDatabase db) async {
  final out = <String, List<Map<String, Object?>>>{};
  for (final t in recordTables) {
    final cols = _columns(db, t);
    final rows = await db.customSelect('SELECT ${cols.join(', ')} FROM $t ORDER BY ${[for (var i = 1; i <= cols.length; i++) i].join(', ')}').get();
    out[t] = [for (final r in rows) {for (final c in cols) c: r.data[c]}];
  }
  return out;
}

bool hasNoRecords(Records r) => r.values.every((rows) => rows.isEmpty);

/// Adds [records] in one step. With [replace] they take the place of what is there, otherwise what is there stays.
Future<void> writeRecords(PrivateDatabase db, Records records, {bool replace = false}) => db.transaction(() async {
  if (replace) {
    for (final t in recordTables.reversed) {
      await db.customUpdate('DELETE FROM $t', updates: {_table(db, t)});
    }
  }
  for (final t in recordTables) {
    final known = _columns(db, t);
    for (final row in records[t] ?? const <Map<String, Object?>>[]) {
      final cols = [for (final c in known) if (row.containsKey(c)) c];
      await db.customInsert(
        'INSERT OR IGNORE INTO $t (${cols.join(', ')}) VALUES (${List.filled(cols.length, '?').join(', ')})',
        variables: [for (final c in cols) Variable<Object>(row[c])],
        updates: {_table(db, t)},
      );
    }
  }
});

/// Throws unless [records] would be a sound set, by the same rules a backup file is held to.
Future<void> checkSnapshot(PrivateDatabase db, Records records) async {
  final schema = await db.customSelect("SELECT sql FROM sqlite_master WHERE type = 'table' AND sql IS NOT NULL").get();
  final trial = sqlite3.openInMemory();
  try {
    for (final s in schema) {
      final sql = s.data['sql'] as String;
      if (!sql.contains('sqlite_sequence')) trial.execute(sql);
    }
    for (final t in recordTables) {
      final known = _columns(db, t);
      for (final row in records[t] ?? const <Map<String, Object?>>[]) {
        final cols = [for (final c in known) if (row.containsKey(c)) c];
        trial.execute('INSERT INTO $t (${cols.join(', ')}) VALUES (${List.filled(cols.length, '?').join(', ')})', [for (final c in cols) row[c]]);
      }
    }
    checkRecords(trial);
  } finally {
    trial.close();
  }
}

String encodeRecords(Records records, int schema) => jsonEncode({'format': 1, 'schema': schema, 'tables': records});

Records decodeRecords(String text, int schema) {
  final all = jsonDecode(text) as Map<String, dynamic>;
  if (all['format'] != 1 || (all['schema'] as int) > schema) throw const NewerRecords();
  final tables = all['tables'] as Map<String, dynamic>;
  return {for (final t in recordTables) t: [for (final r in (tables[t] ?? const <Object?>[]) as List<Object?>) Map<String, Object?>.from(r as Map)]};
}

/// Tells whether anything changed. Not a security check.
String markOf(String text) {
  var h = 0xcbf29ce484222325;
  for (final b in utf8.encode(text)) {
    h = (h ^ b) * 0x100000001b3;
  }
  return '${text.length}.${h.toRadixString(16)}';
}

/// Puts together what two phones hold. Where both have a record, the later version wins, and this phone's when neither is.
/// A bill's shares and a debt's reminder follow whichever copy of it won.
Records mergeRecords(Records server, Records here) {
  const keys = {
    'private_debts': ['id'],
    'private_repayments': ['id'],
    'local_groups': ['id'],
    'local_people': ['id'],
    'local_expenses': ['id'],
    'local_payments': ['id'],
    'contacts': ['id'],
  };
  String keyOf(Map<String, Object?> row, List<String>? by) => jsonEncode([for (final c in by ?? (row.keys.toList()..sort())) row[c]]);
  final out = <String, List<Map<String, Object?>>>{};
  final fromServer = <String>{}; // Debts and bills whose server copy won.
  for (final t in recordTables) {
    if (t == 'local_shares' || t == 'reminders') continue;
    final all = {for (final r in server[t] ?? const <Map<String, Object?>>[]) keyOf(r, keys[t]): r};
    if (t == 'private_debts' || t == 'local_expenses') fromServer.addAll([for (final r in all.values) r['id'] as String]);
    for (final r in here[t] ?? const <Map<String, Object?>>[]) {
      final k = keyOf(r, keys[t]), there = all[k];
      if (there != null && ((there['version'] as int?) ?? 0) > ((r['version'] as int?) ?? 0)) continue;
      all[k] = r;
      fromServer.remove(r['id']);
    }
    out[t] = all.values.toList();
  }
  List<Map<String, Object?>> follow(String t, String parent) => [
    for (final r in server[t] ?? const <Map<String, Object?>>[]) if (fromServer.contains(r[parent])) r,
    for (final r in here[t] ?? const <Map<String, Object?>>[]) if (!fromServer.contains(r[parent])) r,
  ];
  out['local_shares'] = follow('local_shares', 'expense_id');
  out['reminders'] = follow('reminders', 'debt_id');
  return out;
}
