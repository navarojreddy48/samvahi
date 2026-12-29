import 'dart:async';
// Drift's documented CHECK syntax refers to the column inside its own getter.
// ignore_for_file: recursive_getters
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../money/paise.dart';
import 'cipher.dart';

part 'private_database.g.dart';

/// Money the user lent or borrowed. Only the user recorded it.
class PrivateDebts extends Table {
  TextColumn get id => text()();
  BoolColumn get lent => boolean()();
  TextColumn get person => text()();
  IntColumn get amount => integer().check(amount.isBetweenValues(1, maxEntry))();
  TextColumn get date => text()();
  TextColumn get dueDate => text().nullable()();

  /// "HH:mm" on the phone's clock. Empty on records made before times were kept.
  TextColumn get time => text().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'repayment_debt', columns: {#debtId})
class PrivateRepayments extends Table {
  TextColumn get id => text()();
  TextColumn get debtId => text().references(PrivateDebts, #id)();
  IntColumn get amount => integer().check(amount.isBetweenValues(1, maxEntry))();
  TextColumn get date => text()();
  TextColumn get time => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAt => integer()();
  IntColumn get voidedAt => integer().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

/// What a record said before each change. Never edited.
@TableIndex(name: 'version_record', columns: {#recordId})
class RecordVersions extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get recordId => text()();

  /// The debt or group that this change belongs to.
  TextColumn get parentId => text()();
  TextColumn get kind => text()();

  /// edited, deleted, broughtBack or removed.
  TextColumn get action => text()();
  IntColumn get version => integer()();

  /// The earlier content, as JSON.
  TextColumn get content => text()();
  IntColumn get changedAt => integer()();
}

class LocalGroups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get createdAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('LocalPerson')
class LocalPeople extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text().references(LocalGroups, #id)();

  /// Empty for the user, whose label comes from the app's text.
  TextColumn get name => text()();
  IntColumn get joinOrder => integer()();
  BoolColumn get isUser => boolean().withDefault(const Constant(false))();
  @override
  Set<Column> get primaryKey => {id};
  @override
  List<Set<Column>> get uniqueKeys => [
    {groupId, joinOrder},
  ];
}

@TableIndex(name: 'expense_group', columns: {#groupId})
class LocalExpenses extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text().references(LocalGroups, #id)();
  TextColumn get payerId => text().references(LocalPeople, #id)();
  IntColumn get amount => integer().check(amount.isBetweenValues(1, maxEntry))();
  TextColumn get date => text()();
  TextColumn get time => text().nullable()();
  TextColumn get description => text()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get createdAt => integer()();
  IntColumn get voidedAt => integer().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class LocalShares extends Table {
  TextColumn get expenseId => text().references(LocalExpenses, #id)();
  TextColumn get personId => text().references(LocalPeople, #id)();
  IntColumn get amount => integer().check(amount.isBetweenValues(1, maxEntry))();
  @override
  Set<Column> get primaryKey => {expenseId, personId};
}

@TableIndex(name: 'payment_group', columns: {#groupId})
class LocalPayments extends Table {
  TextColumn get id => text()();
  TextColumn get groupId => text().references(LocalGroups, #id)();
  TextColumn get payerId => text().references(LocalPeople, #id)();
  TextColumn get receiverId => text().references(LocalPeople, #id)();
  IntColumn get amount => integer().check(amount.isBetweenValues(1, maxEntry))();
  TextColumn get date => text()();
  TextColumn get time => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get voidedAt => integer().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

/// People saved by name, so they can be picked. An entry belongs to a person when its name matches.
class Contacts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// The shared loan account this person is linked to, if any.
  TextColumn get link => text().nullable()();
  IntColumn get createdAt => integer()();
  @override
  Set<Column> get primaryKey => {id};
}

class Reminders extends Table {
  TextColumn get debtId => text().references(PrivateDebts, #id)();
  IntColumn get at => integer()();

  /// Android's notification number. Random, so it says nothing about the record.
  IntColumn get number => integer().unique()();
  @override
  Set<Column> get primaryKey => {debtId};
}

class Settings extends Table {
  TextColumn get name => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {name};
}

/// Installation-owned records. It has no outbox, so nothing here has a route to a server (FR-04).
@DriftDatabase(tables: [PrivateDebts, PrivateRepayments, RecordVersions, LocalGroups, LocalPeople, LocalExpenses, LocalShares, LocalPayments, Reminders, Settings, Contacts])
class PrivateDatabase extends _$PrivateDatabase {
  PrivateDatabase(super.e);

  /// Opens an encrypted file. [background] keeps queries off the drawing thread.
  factory PrivateDatabase.open(File file, String key, {bool background = true}) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true; // Building a new set opens a second file, never the same one.
    final setup = _setup(file.path, key);
    return PrivateDatabase(background ? NativeDatabase.createInBackground(file, setup: setup) : NativeDatabase(file, setup: setup));
  }

  static const currentSchema = 3;

  @override
  int get schemaVersion => currentSchema;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 1 || from > 2 || to != 3) throw StateError(from > to ? 'newer-schema' : 'no-migration');
      // All or nothing, with the version number inside the same step: Drift writes it only afterwards, and an app stopped
      // in between would upgrade again. Columns already there are left alone, for a phone stopped that way before.
      Future<void> add(TableInfo<Table, dynamic> table, GeneratedColumn<Object> column) async {
        final found = await customSelect('SELECT 1 FROM pragma_table_info(?) WHERE name = ?', variables: [Variable(table.actualTableName), Variable(column.name)]).get();
        if (found.isEmpty) await m.addColumn(table, column);
      }

      await transaction(() async {
        if (from < 2) {
          await m.createTable(contacts); // Does nothing if it is there.
          await add(privateDebts, privateDebts.time);
          await add(privateRepayments, privateRepayments.time);
        }
        await add(localExpenses, localExpenses.time);
        await add(localPayments, localPayments.time);
        await customStatement('PRAGMA user_version = $to');
      });
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );

  Future<String?> readSetting(String name) async =>
      (await (select(settings)..where((s) => s.name.equals(name))).getSingleOrNull())?.value;

  Future<void> writeSetting(String name, String? value) => value == null
      ? (delete(settings)..where((s) => s.name.equals(name))).go()
      : into(settings).insertOnConflictUpdate(SettingsCompanion.insert(name: name, value: value));

  final _live = <StreamSubscription<Object?>>{};
  bool _closing = false;

  /// Every live query in the app goes through here, so that [closeSafely] can end it even while its screen is paused.
  Stream<T> live<T>(Stream<T> source) => Stream.multi((c) {
    if (_closing) {
      c.closeSync();
      return;
    }
    late final StreamSubscription<T> sub;
    sub = source.listen(c.add, onError: c.addError, onDone: () {
      _live.remove(sub);
      c.close();
    });
    _live.add(sub);
    c
      ..onPause = sub.pause
      ..onResume = sub.resume
      ..onCancel = () {
        _live.remove(sub);
        unawaited(sub.cancel()); // Nothing returned: `first` on a returned future never finishes in widget tests.
      };
  });

  final _saving = <Future<void>>{};

  /// A save that starts once closing has begun would be cut off halfway, so it is refused before it starts. Those already
  /// asked for are waited for. A transaction inside another is part of it.
  @override
  Future<T> transaction<T>(Future<T> Function() action, {bool requireNew = false}) {
    if (Zone.current[this] != null) return super.transaction(action, requireNew: requireNew);
    if (_closing) return Future.error(StateError('The records are closing. Nothing was changed.'));
    final result = runZoned(() => super.transaction(action, requireNew: requireNew), zoneValues: {this: true});
    final done = result.then<void>((_) {}, onError: (Object _) {});
    _saving.add(done);
    unawaited(done.whenComplete(() => _saving.remove(done)));
    return result;
  }

  /// Drift's own close, made safe to wait for: it waits until every listener has heard about it, and a paused screen never
  /// answers. So live queries end first, and work that has already started finishes. Anything later is refused by Drift.
  Future<void> closeSafely() async {
    if (_closing) return;
    _closing = true;
    for (final s in [..._live]) {
      unawaited(s.cancel()); // Stops delivery at once, paused or not.
    }
    _live.clear();
    try {
      await Future.wait([..._saving]);
      await exclusively(() async {});
    } finally {
      await close();
    }
  }

  /// Shortens the write-ahead file after a permanent deletion.
  Future<void> flushDeleted() => customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();
}

// Outside the class, so the background isolate receives only these two strings.
DatabaseSetup _setup(String path, String key) => (db) {
  refusePlaintext(File(path));
  unlockDatabase(db, key);
};
