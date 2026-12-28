import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/state.dart';
import '../../core/database/private_database.dart';
import '../../core/database/record_copy.dart';
import '../account/account.dart';

/// [at]: when the server last held what this phone holds. [problem]: 'offline', 'newer', 'large' or 'failed'.
typedef CloudState = ({DateTime? at, String? problem});

final cloudProvider = NotifierProvider<CloudBackup, CloudState>(CloudBackup.new);

/// Keeps a signed-in account's own records on the server too. The phone is the first copy: everything works without
/// internet, and this catches up later. A guest's records never leave the phone.
class CloudBackup extends Notifier<CloudState> {
  Future<void>? _running;

  @override
  CloudState build() => (at: null, problem: null);

  /// Asked while one is running, it runs again afterwards, so what was just written is not missed.
  Future<void> sync() async {
    while (_running != null) {
      await _running;
    }
    final run = _sync();
    _running = run;
    try {
      await run;
    } finally {
      _running = null;
    }
  }

  Future<void> _sync() async {
    if (!ref.mounted) return;
    final signIn = ref.read(signInProvider);
    if (signIn == null) return;
    try {
      final user = await signIn.user();
      final vault = ref.read(vaultProvider.notifier);
      if (user == null || ref.read(vaultProvider).value is! VaultOpen || await vault.profile() != user.id) return;
      final db = ref.read(dbProvider);
      // Nothing is sent or changed once someone else is signed in, or other records are showing.
      Future<bool> stillTheirs() async => (await signIn.user())?.id == user.id && identical(ref.read(dbProvider), db);
      var problem = await _once(db, stillTheirs);
      if (problem == 'CHANGED') problem = await _once(db, stillTheirs); // Another phone saved in between.
      if (!ref.mounted) return;
      state = problem == null
          ? (at: ref.read(clockProvider)(), problem: null)
          : (at: state.at, problem: problem == 'TOO_LARGE' ? 'large' : problem == 'newer' ? 'newer' : 'failed');
    } on NewerRecords {
      if (ref.mounted) state = (at: state.at, problem: 'newer');
    } on Object {
      // No internet, or the server is away. Tried again shortly.
      if (ref.mounted) state = (at: state.at, problem: 'offline');
    }
  }

  /// Null when both sides agree, otherwise why not.
  Future<String?> _once(PrivateDatabase db, Future<bool> Function() stillTheirs) async {
    final signIn = ref.read(signInProvider)!, schema = db.schemaVersion;
    final known = int.tryParse(await db.readSetting('backupVersion') ?? '') ?? 0, saved = await db.readSetting('backupHash');
    final answer = await signIn.call('load_private_backup', {'p_known': known});
    if (answer['status'] != 'applied') return '${answer['code']}';
    final server = (answer['version'] as num).toInt(), content = answer['content'] as String?;

    var here = await readRecords(db), mark = markOf(encodeRecords(here, schema));
    final changed = saved == null ? !hasNoRecords(here) : mark != saved;
    var send = changed;
    var version = server;

    if (server != known && content != null) {
      // Another phone saved since this one last looked.
      final there = decodeRecords(content, schema);
      final wanted = changed ? mergeRecords(there, here) : there;
      await checkSnapshot(db, wanted);
      if (!await stillTheirs()) return 'failed';
      final replaced = await db.transaction(() async {
        if (markOf(encodeRecords(await readRecords(db), schema)) != mark) return false; // Edited meanwhile: next round.
        await writeRecords(db, wanted, replace: true);
        return true;
      });
      if (!replaced) return 'CHANGED';
      here = await readRecords(db);
      mark = markOf(encodeRecords(here, schema));
      send = changed && mark != markOf(encodeRecords(there, schema));
    } else if (server == 0 && known != 0) {
      send = !hasNoRecords(here);
    }

    if (send) {
      if (!await stillTheirs()) return 'failed';
      final result = await signIn.call('save_private_backup', {'p_base': server, 'p_content': encodeRecords(here, schema)});
      if (result['status'] != 'applied') return '${result['code']}';
      version = (result['version'] as num).toInt();
    }
    if (!await stillTheirs()) return 'failed';
    await db.writeSetting('backupVersion', '$version');
    await db.writeSetting('backupHash', mark);
    return null;
  }
}
