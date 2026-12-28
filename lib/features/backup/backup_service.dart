import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/state.dart';
import '../../core/common/day.dart';
import '../../core/database/account_database.dart';
import '../../core/database/backup_file.dart';
import '../../core/database/cipher.dart';
import '../../core/database/database_sets.dart';

/// Settings that belong to this phone and stay with it through a restore. Without this, a restore would turn the lock off.
const phoneSettings = {'adult', 'welcomed', 'lock', 'lockAfter', 'installation', 'lastBackup', 'restoredAt', 'restoredFrom', 'notify.changes', 'notify.disputes', 'notify.payments'};

class NotEnoughSpace implements Exception {
  const NotEnoughSpace(this.megabytes);
  final int megabytes;
}

enum RestoreStage { safety, building, switching }

/// The person stopped the restore while nothing had changed yet.
class RestoreStopped implements Exception {
  const RestoreStopped();
}

final backupServiceProvider = Provider((ref) => BackupService(ref));

class BackupService {
  const BackupService(this._ref);
  final Ref _ref;
  VaultNotifier get _vault => _ref.read(vaultProvider.notifier);

  /// Makes a backup in the private work folder and reads it back. The caller lets the user save it, then deletes it.
  Future<(File, BackupSummary)> make(String passphrase) => _vault.alone(() async {
    final sets = await _vault.sets(), set = sets.currentSet!, source = sets.databasePath(set);
    await _needSpace(File(source).lengthSync() * 4);
    final key = await sets.keys.read(sets.keyOf(set)), now = _ref.read(clockProvider)();
    if (key == null) throw const NeedsRecovery(RecoveryReason.keyMissing);
    final out = p.join((await _vault.workFolder()).path, backupName(now)), installation = await _ref.read(dbProvider).readSetting('installation') ?? '';
    final unsent = await AccountStore(await _vault.rootSets(), background: false).unsent();
    final summary = await _writeInBackground(source, key, out, passphrase, now.millisecondsSinceEpoch, installation, unsent);
    return (File(out), summary);
  });

  static String backupName(DateTime now) => 'samvahi-backup-${dayOf(now)}.lbk';

  Future<BackupSummary> check(File file, String passphrase) => _readInBackground(file.path, passphrase);

  /// Replaces the records with a backup. The current ones become a safety backup, checked first (FR-61, steps 6 to 9).
  /// [stopped] is asked between steps, and for the last time just before the switch. From then on it can't be stopped.
  Future<void> restore(File file, String passphrase, BackupSummary summary, void Function(RestoreStage) onStage, {bool Function()? stopped}) async {
    void check() => stopped?.call() ?? false ? throw const RestoreStopped() : null;
    final hadRecords = _ref.read(vaultProvider).value is VaultOpen;
    final keep = await _phoneSettings()
      ..['restoredFrom'] = '${summary.createdAt.millisecondsSinceEpoch}'
      ..['restoredAt'] = '${_ref.read(clockProvider)().millisecondsSinceEpoch}';
    await _needSpace(file.lengthSync() * 4);
    final unsent = await _unsentInBackground(file.path, passphrase);
    await _vault.whileClosed((sets) async {
      onStage(RestoreStage.safety);
      if (hadRecords) await sets.verifyCurrent();
      check();
      onStage(RestoreStage.building);
      await sets.buildSet(
        (path, key) => _fillInBackground(file.path, passphrase, path, key, keep),
        beforeSwitch: () {
          check();
          onStage(RestoreStage.switching);
        },
      );
      // After the switch, so that they land beside the records now in use. Stopped here, restoring again adds them.
      await AccountStore(await _vault.rootSets(), background: false).addUnsent(unsent);
    });
  }

  Future<void> goBackTo(String set) async {
    // These records may be newer than the last backup, so they count as changed.
    final keep = await _phoneSettings()..['changedAt'] = '${_ref.read(clockProvider)().millisecondsSinceEpoch}';
    await _vault.whileClosed((sets) => sets.switchTo(set, prepare: (path, key) => writePhoneSettings(path, key, keep)));
  }

  Future<Map<String, String>> _phoneSettings() async {
    if (_ref.read(vaultProvider).value is! VaultOpen) return {};
    final db = _ref.read(dbProvider);
    return {for (final s in await db.select(db.settings).get()) if (phoneSettings.contains(s.name)) s.name: s.value};
  }

  Future<void> _needSpace(int bytes) async {
    final wanted = bytes + (4 << 20), free = await _ref.read(deviceProvider).freeBytes();
    if (free < wanted) throw NotEnoughSpace((wanted - free) ~/ (1 << 20) + 1);
  }
}

// Outside the class, so that each background isolate receives only plain values.

Future<BackupSummary> _writeInBackground(String source, String key, String out, String passphrase, int at, String installation, List<List<Object?>> unsent) =>
    Isolate.run(() => writeBackup(source: source, key: key, out: out, passphrase: passphrase, createdAt: at, installation: installation, unsent: unsent));

Future<List<List<Object?>>> _unsentInBackground(String path, String passphrase) => Isolate.run(() => readUnsent(path: path, passphrase: passphrase, work: '$path.check'));

Future<BackupSummary> _readInBackground(String path, String passphrase) => Isolate.run(() => readBackup(path: path, passphrase: passphrase, work: '$path.check'));

Future<void> _fillInBackground(String file, String passphrase, String target, String key, Map<String, String> keep) => Isolate.run(() {
  restoreRows(path: file, passphrase: passphrase, work: '$file.restore', target: target, key: key);
  writePhoneSettings(target, key, keep);
});

/// Replaces the phone's own settings in a database that isn't current yet.
void writePhoneSettings(String path, String key, Map<String, String> keep) {
  final db = openRaw(path, key);
  try {
    db.execute('BEGIN');
    for (final n in {...phoneSettings, ...keep.keys}) {
      db.execute('DELETE FROM settings WHERE name = ?', [n]);
      if (keep[n] != null) db.execute('INSERT INTO settings (name, value) VALUES (?, ?)', [n, keep[n]]);
    }
    db.execute('COMMIT');
  } finally {
    db.close();
  }
}

enum Strength { short, weak, fair, strong }

/// Rough guidance, not a guarantee. Repeated and running characters count for little.
Strength strengthOf(String s) {
  if (s.length < minPassphrase) return Strength.short;
  final lower = s.toLowerCase(), units = lower.codeUnits;
  var useful = 0;
  for (var i = 0; i < units.length; i++) {
    final step = i == 0 ? 9 : units[i] - units[i - 1];
    if (step.abs() > 1) useful++;
  }
  final words = lower.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.length > 2).toSet().length;
  if (units.toSet().length < 6 || useful < 8) return Strength.weak;
  return words >= 4 || useful >= 20 ? Strength.strong : Strength.fair;
}
