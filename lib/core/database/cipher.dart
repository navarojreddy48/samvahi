import 'dart:io';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart' as raw;

/// Encryption is missing, or a file isn't encrypted. The app must not continue (SE-01).
class EncryptionUnavailable implements Exception {
  const EncryptionUnavailable(this.reason);
  final String reason;
  @override
  String toString() => 'EncryptionUnavailable: $reason';
}

/// Checked on an empty in-memory database, because a locked file can't answer before its key is set.
void requireCipher() {
  final db = raw.sqlite3.openInMemory();
  try {
    if (db.select('PRAGMA cipher_version').isEmpty) throw const EncryptionUnavailable('no-cipher');
  } finally {
    db.close();
  }
}

String newDatabaseKey() {
  final r = Random.secure();
  return List.generate(32, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

final _hexKey = RegExp(r'^[0-9a-f]{64}$');
bool isDatabaseKey(String s) => _hexKey.hasMatch(s);

void refusePlaintext(File file) {
  if (!file.existsSync() || file.lengthSync() < 16) return;
  final f = file.openSync();
  final head = String.fromCharCodes(f.readSync(15));
  f.closeSync();
  if (head == 'SQLite format 3') throw const EncryptionUnavailable('plain-file');
}

/// Applies the key and proves that it fits, or throws. Runs on every connection to an app database.
void unlockDatabase(raw.Database db, String key, {bool wal = true}) {
  if (db.select('PRAGMA cipher_version').isEmpty) throw const EncryptionUnavailable('no-cipher');
  if (!isDatabaseKey(key)) throw const EncryptionUnavailable('bad-key');
  db
    ..execute("PRAGMA key = \"x'$key'\"")
    ..execute('PRAGMA temp_store = MEMORY')
    ..select('SELECT count(*) FROM sqlite_master');
  hardenConnection(db, wal: wal);
}

/// Settings that every app connection uses. Separate so that a test can check deletion without encryption hiding the result.
void hardenConnection(raw.Database db, {bool wal = true}) => db
  ..execute('PRAGMA trusted_schema = OFF')
  ..execute('PRAGMA secure_delete = ON')
  ..execute('PRAGMA synchronous = FULL')
  ..execute('PRAGMA journal_mode = ${wal ? 'WAL' : 'DELETE'}');

raw.Database openRaw(String path, String key, {bool wal = false, bool mustExist = true}) {
  if (mustExist && !File(path).existsSync()) throw const FileSystemException('missing');
  refusePlaintext(File(path));
  final db = raw.sqlite3.open(path, mode: mustExist ? raw.OpenMode.readWrite : raw.OpenMode.readWriteCreate);
  try {
    unlockDatabase(db, key, wal: wal);
    return db;
  } catch (_) {
    db.close();
    rethrow;
  }
}

/// True when every page and structure is intact.
bool isIntact(raw.Database db) =>
    db.select('PRAGMA cipher_integrity_check').isEmpty &&
    db.select('PRAGMA integrity_check').first.values.first == 'ok' &&
    db.select('PRAGMA foreign_key_check').isEmpty;
