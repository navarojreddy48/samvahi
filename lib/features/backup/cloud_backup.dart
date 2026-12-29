import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../app/state.dart';
import '../../core/database/private_database.dart';
import '../../core/database/record_copy.dart';
import '../account/account.dart';
import '../sync/outbox.dart' show Offline;

/// [at]: when the server last held what this phone holds. [near]: the copy is close to the server's size limit.
/// [problem]: 'offline', 'newer', 'large', 'conflict' (the two copies don't fit together) or 'failed'.
typedef CloudState = ({DateTime? at, String? problem, bool near});

/// The server takes 5,000,000 bytes. From here on the person is told.
const nearlyFull = 4000000;

final cloudProvider = NotifierProvider<CloudBackup, CloudState>(CloudBackup.new);

/// Keeps a signed-in account's own records on the server too. The phone is the first copy: everything works without
/// internet, and this catches up later. A guest's records never leave the phone.
class CloudBackup extends Notifier<CloudState> {
  Future<void>? _running;

  @override
  CloudState build() => (at: null, problem: null, near: false);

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
      if (problem == null) await db.writeSetting('backupAt', '${ref.read(clockProvider)().millisecondsSinceEpoch}');
      await _say(db, switch (problem) { null => null, 'TOO_LARGE' => 'large', 'conflict' => 'conflict', _ => 'failed' });
    } on NewerRecords {
      await _say(null, 'newer');
    } on Offline {
      // No internet, or the server is away. Tried again shortly.
      await _say(null, 'offline');
    } on Object {
      await _say(null, 'failed');
    }
  }

  /// Shows how it went, with when it last worked, also after the app has been restarted.
  Future<void> _say(PrivateDatabase? db, String? problem) async {
    if (!ref.mounted || ref.read(vaultProvider).value is! VaultOpen) return;
    try {
      final PrivateDatabase from = db ?? ref.read(dbProvider);
      final at = int.tryParse(await from.readSetting('backupAt') ?? '');
      final size = int.tryParse(await from.readSetting('backupSize') ?? '') ?? 0;
      if (ref.mounted) state = (at: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at), problem: problem, near: size >= nearlyFull);
    } on Object {
      // These records were closed meanwhile, as when the account changes. The next round reads the ones then open.
      if (ref.mounted) state = (at: state.at, problem: problem, near: state.near);
    }
  }

  /// A request that gets no answer from the server is the only thing called offline.
  Future<Map<String, Object?>> _ask(String function, Map<String, Object?> input) async {
    try {
      return await ref.read(signInProvider)!.call(function, input);
    } on PostgrestException {
      rethrow; // The server answered, with a refusal of its own.
    } on Object {
      throw const Offline();
    }
  }

  /// Null when both sides agree, otherwise why not.
  Future<String?> _once(PrivateDatabase db, Future<bool> Function() stillTheirs) async {
    final schema = db.schemaVersion;
    final known = int.tryParse(await db.readSetting('backupVersion') ?? '') ?? 0, saved = await db.readSetting('backupHash');
    final answer = await _ask('load_private_backup', {'p_known': known});
    if (answer['status'] != 'applied') return '${answer['code']}';
    final server = (answer['version'] as num).toInt(), content = answer['content'] as String?;

    var here = await readRecords(db), mark = markOf(encodeRecords(here, schema));
    final changed = saved == null ? !hasNoRecords(here) : mark != saved;
    var send = changed;
    var version = server;

    if (server != known && content != null) {
      // Another phone saved since this one last looked.
      final there = decodeRecords(content, schema);
      // A copy saved by an older app may still hold something that was removed; it is left out here too.
      final wanted = mergeRecords(there, changed ? here : const {});
      try {
        await checkSnapshot(db, wanted);
      } on Object {
        return 'conflict'; // Put together they would break a rule, so neither copy is touched.
      }
      if (!await stillTheirs()) return 'failed';
      final replaced = await db.transaction(() async {
        if (markOf(encodeRecords(await readRecords(db), schema)) != mark) return false; // Edited meanwhile: next round.
        await writeRecords(db, wanted, replace: true);
        return true;
      });
      if (!replaced) return 'CHANGED';
      here = await readRecords(db);
      mark = markOf(encodeRecords(here, schema));
      send = mark != markOf(encodeRecords(there, schema)) && (changed || markOf(encodeRecords(wanted, schema)) != markOf(encodeRecords(there, schema)));
    } else if (server == 0 && known != 0) {
      send = !hasNoRecords(here);
    }

    if (send) {
      if (!await stillTheirs()) return 'failed';
      final copy = encodeRecords(here, schema);
      await db.writeSetting('backupSize', '${utf8.encode(copy).length}');
      final result = await _ask('save_private_backup', {'p_base': server, 'p_content': copy});
      if (result['status'] != 'applied') return '${result['code']}';
      version = (result['version'] as num).toInt();
    }
    if (!await stillTheirs()) return 'failed';
    await db.writeSetting('backupVersion', '$version');
    await db.writeSetting('backupHash', mark);
    return null;
  }
}
