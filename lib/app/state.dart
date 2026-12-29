import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/common/day.dart';
import '../core/database/cipher.dart';
import '../core/database/database_sets.dart';
import '../core/database/private_database.dart';
import '../core/database/record_copy.dart';
import '../core/security/device.dart';
import '../core/security/key_store.dart';
import '../core/security/reminder_scheduler.dart';
import '../features/debts/debts_repository.dart';
import '../features/groups/groups_repository.dart';

// --- Replaceable in tests

final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);
final deviceProvider = Provider<Device>((_) => const AndroidDevice());
final keyStoreProvider = Provider<KeyStore>((_) => const AndroidKeyStore());
final schedulerProvider = Provider<ReminderScheduler>((_) => AndroidReminders());
final filesProvider = Provider<Future<Directory>>((_) => getApplicationSupportDirectory());
final databaseInBackgroundProvider = Provider<bool>((_) => true);
final sdkProvider = FutureProvider<int>((ref) => ref.watch(deviceProvider).sdk());

// --- Records: open, needing recovery, or refused

sealed class Vault {
  const Vault();
}

class VaultOpen extends Vault {
  const VaultOpen(this.db, this.saved);
  final PrivateDatabase db;

  /// Settings as they were when the database opened.
  final Map<String, String> saved;
}

class VaultRecovery extends Vault {
  const VaultRecovery(this.reason);
  final RecoveryReason reason;
}

/// Encryption is missing. There is no way around this (SE-01).
class VaultStopped extends Vault {
  const VaultStopped();
}

final vaultProvider = AsyncNotifierProvider<VaultNotifier, Vault>(VaultNotifier.new);

class VaultNotifier extends AsyncNotifier<Vault> {
  Future<Directory> _databases() async => Directory(p.join((await ref.read(filesProvider)).path, 'databases'));

  DatabaseSets _setsAt(Directory root, {String scope = ''}) => DatabaseSets(root, ref.read(keyStoreProvider), background: ref.read(databaseInBackgroundProvider), scope: scope);

  /// The guest's records. The accounts' shared files are kept beside them, whoever's records are showing.
  Future<DatabaseSets> rootSets() async => _setsAt(await _databases());

  Future<DatabaseSets> _setsFor(String? user) async {
    if (user == null) return rootSets();
    return _setsAt(Directory(p.join((await _databases()).path, 'profiles', user)), scope: 'profile.$user.');
  }

  Future<File> _profileFile() async => File(p.join((await _databases()).path, 'profile'));

  /// Whose records are showing: an account's ID, or null for the guest.
  Future<String?> profile() async {
    final f = await _profileFile();
    final v = f.existsSync() ? f.readAsStringSync() : '';
    return _accountId.hasMatch(v) ? v : null;
  }

  static final _accountId = RegExp(r'^[A-Za-z0-9-]{1,64}$');

  /// The records that are showing.
  Future<DatabaseSets> sets() async => _setsFor(await profile());

  /// Settings that describe one set of records rather than how the phone is set up.
  static const _ownSettings = {'installation', 'changedAt', 'lastBackup', 'restoredAt', 'restoredFrom', 'backupVersion', 'backupHash', 'askMove'};

  /// Shows [user]'s own records, or the guest's when nobody is signed in. The lock and other choices come along.
  Future<void> useProfile(String? user) => whenFree(() async {
    if (user != null && !_accountId.hasMatch(user)) throw ArgumentError('account');
    if (user == await profile()) return;
    final before = state.value;
    if (before is! VaultOpen) return;
    final keep = {for (final s in await before.db.select(before.db.settings).get()) if (!_ownSettings.contains(s.name)) s.name: s.value};
    // Asked once, when an account first gets a place of its own on a phone that already has records.
    final ask = user != null && !(await _setsFor(user)).root.existsSync() && !hasNoRecords(await readRecords(before.db));
    final file = await _profileFile();
    file.writeAsStringSync(user ?? '', flush: true);
    state = AsyncData(await _open(keep: {...keep, if (ask) 'askMove': '1'}));
    await before.db.closeSafely();
  });

  /// Moves the guest's records into the account that is showing.
  Future<void> takeGuestRecords() => whenFree(() async {
    final now = state.value;
    if (now is! VaultOpen || await profile() == null) return;
    final guest = await (await rootSets()).open();
    try {
      await writeRecords(now.db, await readRecords(guest));
      await writeRecords(guest, const {}, replace: true); // Only once they are safely in the account.
    } finally {
      await guest.close();
    }
  });

  /// Before an account is deleted: what it kept on this phone stays with whoever holds the phone.
  Future<void> leaveRecordsToGuest() => whenFree(() async {
    final now = state.value;
    if (now is! VaultOpen || await profile() == null) return;
    final guest = await (await rootSets()).open();
    try {
      await writeRecords(guest, await readRecords(now.db));
      await writeRecords(now.db, const {}, replace: true);
    } finally {
      await guest.close();
    }
  });

  /// A private folder for files in transit. Emptied at every start (FR-46).
  Future<Directory> workFolder() async => Directory(p.join((await ref.read(filesProvider)).path, 'work'))..createSync(recursive: true);

  @override
  Future<Vault> build() async {
    final work = await workFolder();
    if (work.listSync().isNotEmpty) work.deleteSync(recursive: true);
    return _open();
  }

  Future<Vault> _open({Map<String, String> keep = const {}}) async {
    PrivateDatabase? db;
    try {
      db = await (await sets()).open();
      for (final s in keep.entries) {
        await db.writeSetting(s.key, s.value);
      }
      if (await db.readSetting('installation') == null) await db.writeSetting('installation', newId());
      return VaultOpen(db, {for (final s in await db.select(db.settings).get()) s.name: s.value});
    } on EncryptionUnavailable {
      return const VaultStopped();
    } on Object catch (e) {
      await db?.closeSafely(); // Opened, but its first read failed.
      return VaultRecovery(reasonFor(e));
    }
  }

  Future<void> retry() => alone(() async {
    if (state.value is VaultOpen) return;
    state = const AsyncLoading();
    state = AsyncData(await _open());
  });

  bool _busy = false;

  /// One backup, restore, switch or deletion at a time. A second one is refused, not queued.
  Future<T> alone<T>(Future<T> Function() work) async {
    if (_busy) throw const AlreadyWorking();
    _busy = true;
    try {
      return await work();
    } finally {
      _busy = false;
    }
  }

  /// For short account work that can simply go after whatever is running now.
  Future<T> whenFree<T>(Future<T> Function() work) async {
    while (_busy) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return alone(work);
  }

  /// Closes the records, lets [work] change the database sets, then opens whatever is current, even after an error.
  Future<void> whileClosed(Future<void> Function(DatabaseSets) work) => alone(() async {
    final now = state.value;
    if (now is VaultOpen) await now.db.closeSafely();
    try {
      await work(await sets());
    } finally {
      state = AsyncData(await _open());
    }
  });
}

class AlreadyWorking implements Exception {
  const AlreadyWorking();
}

final dbProvider = Provider<PrivateDatabase>((ref) {
  final v = ref.watch(vaultProvider).value;
  return v is VaultOpen ? v.db : throw StateError('records are closed');
});

final debtsProvider = Provider((ref) => DebtsRepository(ref.watch(dbProvider), ref.watch(clockProvider)));
final groupsProvider = Provider((ref) => GroupsRepository(ref.watch(dbProvider), ref.watch(clockProvider)));

final debtListProvider = StreamProvider((ref) => ref.watch(debtsProvider).watchAll());
final repaymentsProvider = StreamProvider((ref) => ref.watch(debtsProvider).watchRepayments());
final contactsProvider = StreamProvider((ref) => ref.watch(debtsProvider).watchContacts());
final deletedDebtsProvider = StreamProvider((ref) => ref.watch(debtsProvider).watchAll(deleted: true));
final debtProvider = StreamProvider.autoDispose.family<DebtDetail?, String>((ref, id) => ref.watch(debtsProvider).watchOne(id));
final groupListProvider = StreamProvider((ref) => ref.watch(groupsProvider).watchAll());
final deletedGroupsProvider = StreamProvider((ref) => ref.watch(groupsProvider).watchAll(deleted: true));
final groupProvider = StreamProvider.autoDispose.family<GroupDetail?, String>((ref, id) => ref.watch(groupsProvider).watchOne(id));

// --- Preferences

/// The kinds the server knows.
const notificationKinds = ['changes', 'disputes', 'payments'];

class Prefs {
  const Prefs(this._v);
  final Map<String, String> _v;
  bool _on(String k, {bool otherwise = false}) => _v[k] == null ? otherwise : _v[k] == '1';
  bool get askMove => _v['askMove'] == '1';
  bool get adult => _on('adult');
  bool get welcomed => _on('welcomed');
  bool get lock => _on('lock');
  int get lockAfter => int.tryParse(_v['lockAfter'] ?? '') ?? 60;
  bool get hidden => _on('hidden');
  bool get solid => _on('solid');
  bool get still => _on('still');
  bool get debtReminders => _on('debtReminders', otherwise: true);
  bool get backupReminders => _on('backupReminders', otherwise: true);
  String get theme => _v['theme'] ?? 'system';

  /// How the People list is ordered: open, name or amount.
  String get peopleSort => _v['peopleSort'] ?? 'open';
  bool get hideSettled => _on('hideSettled');

  /// The kinds of notification this phone has turned off (FR-51). Everything is on until then.
  List<String> get muted => [for (final k in notificationKinds) if (!_on('notify.$k', otherwise: true)) k];
  bool notifies(String kind) => !muted.contains(kind);
  /// When this phone last made and saved a backup. A restore never changes it.
  DateTime? get lastBackup => _time('lastBackup');

  /// When a backup was last restored here, and when that backup had been made.
  DateTime? get restoredAt => _time('restoredAt');
  DateTime? get restoredFrom => _time('restoredFrom');
  bool get restoredSinceBackup => restoredAt != null && (lastBackup == null || restoredAt!.isAfter(lastBackup!));

  /// Records up to this moment are in a backup file: the last one made, or the one restored after it.
  DateTime? get coveredUntil => restoredSinceBackup ? restoredFrom : lastBackup;
  DateTime? _time(String k) => switch (int.tryParse(_v[k] ?? '')) {
    final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
    null => null,
  };
}

final prefsProvider = NotifierProvider<PrefsNotifier, Prefs>(PrefsNotifier.new);

class PrefsNotifier extends Notifier<Prefs> {
  @override
  Prefs build() {
    final v = ref.watch(vaultProvider).value;
    return Prefs(v is VaultOpen ? {...v.saved} : const {});
  }

  Future<void> set(String name, Object value) async {
    final text = value is bool ? (value ? '1' : '0') : '$value';
    await ref.read(dbProvider).writeSetting(name, text);
    state = Prefs({...state._v, name: text});
  }
}

/// When private records last changed. Used with the last backup to remind (FR-63).
final changedAtProvider = StreamProvider<int?>((ref) {
  final db = ref.watch(dbProvider);
  return db.live((db.select(db.settings)..where((s) => s.name.equals('changedAt'))).watchSingleOrNull()).map((s) => int.tryParse(s?.value ?? ''));
});

const backupDueDays = 14;

/// True when records changed since the last backup and that backup, or the first change without one, is over 14 days old.
final backupDueProvider = Provider<bool>((ref) {
  final prefs = ref.watch(prefsProvider), changed = ref.watch(changedAtProvider).value;
  if (!prefs.backupReminders || changed == null) return false;
  final now = ref.watch(clockProvider)(), last = prefs.coveredUntil;
  if (last != null) return changed > last.millisecondsSinceEpoch && now.difference(last).inDays > backupDueDays;
  final oldest = [
    for (final d in ref.watch(debtListProvider).value ?? const <DebtSummary>[]) d.debt.createdAt,
    for (final g in ref.watch(groupListProvider).value ?? const <GroupDetail>[]) g.group.createdAt,
  ].fold<int?>(null, (a, b) => a == null || b < a ? b : a);
  return oldest != null && now.difference(DateTime.fromMillisecondsSinceEpoch(oldest)).inDays > backupDueDays;
});

// --- App lock

final lockProvider = NotifierProvider<LockNotifier, bool>(LockNotifier.new);

/// True while the app is locked. Records stay out of sight, but half-typed forms aren't lost.
class LockNotifier extends Notifier<bool> {
  DateTime? _left;
  bool _asking = false;

  @override
  bool build() {
    // Decided when the records open: a phone that restarts the app always finds it locked.
    // A restore that replaces the records while the app is unlocked doesn't lock it.
    ref.watch(vaultProvider.select((v) => v.value is VaultOpen));
    final v = ref.read(vaultProvider).value;
    return v is VaultOpen && Prefs(v.saved).lock;
  }

  void onLifecycle(AppLifecycleState s) {
    if (_asking) return; // Android's own unlock screen also covers the app.
    final now = ref.read(clockProvider)();
    if (s == AppLifecycleState.paused) {
      _left = now;
    } else if (s == AppLifecycleState.resumed && _left != null) {
      final prefs = ref.read(prefsProvider), away = now.difference(_left!);
      // A clock set backwards also locks.
      if (prefs.lock && (away.isNegative || away.inSeconds >= prefs.lockAfter)) state = true;
      _left = null;
    }
  }

  Future<bool> confirmOwner(String reason) async {
    if (_asking) return false;
    _asking = true;
    try {
      return await ref.read(deviceProvider).confirmOwner(reason);
    } finally {
      _asking = false;
    }
  }

  Future<void> unlock(String reason) async {
    if (state && await confirmOwner(reason)) state = false;
  }
}

// --- Screenshots (FR-55)

final securePagesProvider = NotifierProvider<SecurePages, int>(SecurePages.new);

/// How many open screens forbid screenshots.
class SecurePages extends Notifier<int> {
  @override
  int build() => 0;
  void enter() => state++;
  void leave() => state--;
}

final secureProvider = Provider<bool>((ref) {
  final vault = ref.watch(vaultProvider).value, prefs = ref.watch(prefsProvider), sdk = ref.watch(sdkProvider).value ?? 0;
  if (vault is! VaultOpen || ref.watch(lockProvider) || ref.watch(securePagesProvider) > 0) return true;
  // Android 12 and older can't hide only the recent-apps preview, so everything is blocked while privacy is on.
  return sdk < 33 && (prefs.lock || prefs.hidden);
});
