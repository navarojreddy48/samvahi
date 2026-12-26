import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

import 'cipher.dart';
import 'database_sets.dart';

part 'account_database.g.dart';

/// What belongs to one signed-in account. Saved shared records and its outbox are added with them, in a new schema version.
class AccountInfo extends Table {
  TextColumn get name => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {name};
}

/// Changes waiting for the server, saved in the same file as the account's records so both succeed or fail together.
class Outbox extends Table {
  TextColumn get opId => text()();
  TextColumn get accountId => text()();
  TextColumn get scopeId => text()();
  TextColumn get action => text()();
  TextColumn get content => text()();
  IntColumn get entityVersion => integer().nullable()();
  IntColumn get createdAt => integer()();
  TextColumn get state => text().customConstraint("NOT NULL CHECK (state IN ('waiting','sending','failed','needsReview','synced'))")();
  IntColumn get tries => integer().withDefault(const Constant(0))();
  IntColumn get serverErrors => integer().withDefault(const Constant(0))();
  IntColumn get retryAt => integer().nullable()();
  TextColumn get errorCode => text().nullable()();
  @override
  Set<Column> get primaryKey => {opId};
}

/// What the server last said about a record.
class SavedRecords extends Table {
  TextColumn get type => text()();
  TextColumn get id => text()();
  TextColumn get scopeId => text()();
  IntColumn get version => integer()();
  TextColumn get content => text()();
  @override
  Set<Column> get primaryKey => {type, id};
}

class SyncPositions extends Table {
  TextColumn get scopeId => text()();
  IntColumn get position => integer()();
  @override
  Set<Column> get primaryKey => {scopeId};
}

@DriftDatabase(tables: [AccountInfo, Outbox, SavedRecords, SyncPositions])
class AccountDatabase extends _$AccountDatabase {
  AccountDatabase(super.e);

  factory AccountDatabase.open(File file, String key, {bool background = true}) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final setup = _setup(file.path, key);
    return AccountDatabase(background ? NativeDatabase.createInBackground(file, setup: setup) : NativeDatabase(file, setup: setup));
  }

  static const currentSchema = 2;

  @override
  int get schemaVersion => currentSchema;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(_ownOutboxOnly);
    },
    // Each statement does nothing if already done, so an upgrade stopped halfway can run again.
    onUpgrade: (m, from, to) => transaction(() async {
      if (from != 1 || to != 2) throw StateError(from > to ? 'newer-schema' : 'no-migration');
      await m.createTable(outbox);
      await m.createTable(savedRecords);
      await m.createTable(syncPositions);
      await customStatement(_ownOutboxOnly);
    }),
  );

  /// An operation can only be queued in its own account's file (SY-12).
  static const _ownOutboxOnly = """
    CREATE TRIGGER IF NOT EXISTS outbox_owner BEFORE INSERT ON outbox
    WHEN NEW.account_id IS NOT (SELECT value FROM account_info WHERE name = 'owner')
    BEGIN SELECT RAISE(ABORT, 'foreign account'); END""";

  Future<String?> read(String name) async => (await (select(accountInfo)..where((i) => i.name.equals(name))).getSingleOrNull())?.value;

  Future<void> write(String name, String value) => into(accountInfo).insertOnConflictUpdate(AccountInfoCompanion.insert(name: name, value: value));
}

/// Kept outside the class, so that the function sent to the database isolate holds only the path and key.
DatabaseSetup _setup(String path, String key) => (db) {
  refusePlaintext(File(path));
  unlockDatabase(db, key);
};

/// An account's file or key can't be used. Nothing was deleted and no key was replaced.
class AccountUnavailable implements Exception {
  const AccountUnavailable(this.reason);
  final RecoveryReason reason;
  @override
  String toString() => 'AccountUnavailable(${reason.name})';
}

typedef _Entry = ({String id, String user, String key, bool unfinished});

/// One encrypted file and one key for each account, inside the current database set.
///
/// The file is named at random. Which account it belongs to is kept only in the protected key entry. Callers run these one
/// at a time and never while the database sets are being changed.
class AccountStore {
  AccountStore(this.sets, {this.background = true});
  final DatabaseSets sets;
  final bool background;

  static const _prefix = 'account.';
  static String fileName(String id) => 'account-$id.db';

  Future<void> _save(_Entry e) async {
    final name = '$_prefix${e.id}', value = jsonEncode({'user': e.user, 'key': e.key, if (e.unfinished) 'unfinished': true});
    await sets.keys.write(name, value);
    if (await sets.keys.read(name) != value) throw const AccountUnavailable(RecoveryReason.keyStoreError);
  }

  Future<_Entry?> _find(String user) async {
    for (final name in await sets.keys.names()) {
      if (!name.startsWith(_prefix)) continue;
      // An entry that can't be read could be this account's, so no second one is made beside it.
      try {
        final v = jsonDecode((await sets.keys.read(name))!) as Map<String, dynamic>;
        final key = v['key'] as String;
        if (!isDatabaseKey(key)) throw const FormatException();
        if (v['user'] == user) return (id: name.substring(_prefix.length), user: user, key: key, unfinished: v['unfinished'] == true);
      } on Object catch (e) {
        if (e is FormatException || e is TypeError) throw const AccountUnavailable(RecoveryReason.keyInvalid);
        rethrow;
      }
    }
    return null;
  }

  /// Opens this account's file, creating it the first time.
  Future<AccountDatabase> open(String user) async {
    requireCipher();
    final set = sets.currentSet;
    if (set == null) throw const AccountUnavailable(RecoveryReason.setMissing);
    var entry = await _find(user);
    if (entry == null) {
      final r = Random.secure();
      entry = (id: List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join(), user: user, key: newDatabaseKey(), unfinished: true);
      await _save(entry);
    }
    final file = File(p.join(sets.root.path, set, fileName(entry.id)));
    if (entry.unfinished) {
      // It was never handed out, so it has never held anything.
      _deleteFiles(Directory(p.join(sets.root.path, set)), entry.id);
      final db = AccountDatabase.open(file, entry.key, background: false);
      try {
        await db.write('owner', entry.user);
      } finally {
        await db.close();
      }
      await _save((id: entry.id, user: user, key: entry.key, unfinished: false));
    }
    _check(file, entry);
    return AccountDatabase.open(file, entry.key, background: background);
  }

  void _check(File file, _Entry entry) {
    if (!file.existsSync()) throw const AccountUnavailable(RecoveryReason.fileMissing);
    if (file.lengthSync() < 4096) throw const AccountUnavailable(RecoveryReason.damaged);
    try {
      final db = openRaw(file.path, entry.key, wal: true);
      try {
        if (db.userVersion > AccountDatabase.currentSchema) throw const AccountUnavailable(RecoveryReason.newerVersion);
        final owner = db.userVersion < 1 ? const <Object?>[] : db.select("SELECT value FROM account_info WHERE name = 'owner'").map((r) => r.values.first).toList();
        if (owner.length != 1 || owner.single != entry.user) throw const AccountUnavailable(RecoveryReason.damaged);
      } finally {
        db.close();
      }
    } on AccountUnavailable {
      rethrow;
    } on EncryptionUnavailable {
      rethrow;
    } on Exception catch (e) {
      throw AccountUnavailable(reasonFor(e));
    }
  }

  /// What every account on this phone has still to send, for a backup: the account's server ID first (FR-60).
  Future<List<List<Object?>>> unsent() async {
    final users = <String>[];
    for (final name in await sets.keys.names()) {
      if (!name.startsWith(_prefix)) continue;
      final value = jsonDecode((await sets.keys.read(name))!) as Map<String, dynamic>;
      if (value['unfinished'] != true) users.add(value['user'] as String);
    }
    final rows = <List<Object?>>[];
    for (final user in users..sort()) {
      final db = await open(user);
      try {
        for (final o in await (db.select(db.outbox)..where((o) => o.state.equals('synced').not())).get()) {
          rows.add([user, o.opId, o.scopeId, o.action, o.content, o.entityVersion, o.createdAt]);
        }
      } finally {
        await db.close();
      }
    }
    return rows;
  }

  /// Puts entries from a backup back to wait, in the file of the account that made them and no other (FR-62). One that is
  /// already there is left as it is. The server applies each operation ID once, so one it had already received does nothing.
  Future<void> addUnsent(List<List<Object?>> rows) async {
    for (final user in {for (final r in rows) r[0]! as String}) {
      final db = await open(user);
      try {
        await db.transaction(() async {
          for (final r in rows.where((r) => r[0] == user)) {
            await db.into(db.outbox).insert(
              OutboxCompanion.insert(opId: r[1]! as String, accountId: user, scopeId: r[2]! as String, action: r[3]! as String, content: r[4]! as String, entityVersion: Value(r[5] as int?), createdAt: r[6]! as int, state: 'waiting'),
              mode: InsertMode.insertOrIgnore,
            );
          }
        });
      } finally {
        await db.close();
      }
    }
  }

  /// Signing out (FR-09). With nothing unsent, the account leaves the phone. Otherwise only the unsent entries stay, locked
  /// until the same account returns.
  Future<void> leave(String user) async {
    if (await _find(user) == null) return;
    final db = await open(user);
    var unsent = true;
    try {
      unsent = (await (db.select(db.outbox)..where((o) => o.state.equals('synced').not())).get()).isNotEmpty;
      if (unsent) {
        await db.transaction(() async {
          await db.delete(db.savedRecords).go();
          await db.delete(db.syncPositions).go();
        });
      }
    } finally {
      await db.close();
    }
    if (!unsent) await remove(user);
  }

  /// Removes this account from the phone, safety backups included. The key goes first, so anything left can't be read.
  Future<void> remove(String user) async {
    final entry = await _find(user);
    if (entry == null) return;
    await sets.keys.delete('$_prefix${entry.id}');
    for (final d in sets.root.listSync().whereType<Directory>()) {
      _deleteFiles(d, entry.id);
    }
  }

  static void _deleteFiles(Directory d, String id) {
    for (final f in d.listSync().whereType<File>()) {
      if (p.basename(f.path).startsWith(fileName(id))) f.deleteSync();
    }
  }
}
