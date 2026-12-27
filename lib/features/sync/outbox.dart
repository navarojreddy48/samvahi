import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/database/account_database.dart';

/// The only changes that may wait without a connection (SY-02). Approvals, disputes, joining and roles need one.
enum OfflineAction { proposeEntry, addExpense, proposeSettlement }

sealed class SendResult {
  const SendResult();
}

class Applied extends SendResult {
  const Applied();
}

/// A lasting refusal. Sending again would not help.
class Refused extends SendResult {
  const Refused(this.code);
  final String code;
}

/// The server is busy or failed. Worth trying again later.
class Busy extends SendResult {
  const Busy();
}

/// No answer came. The server may or may not have the change, so the same operation is sent again (SY-04).
class Offline implements Exception {
  const Offline();
}

typedef ServerRecord = ({String type, String id, int version, String content});

/// What changed in one group or mutual account since the position asked for.
typedef Changes = ({String scopeId, List<ServerRecord> records, int position});

/// The connected server.
abstract interface class SyncServer {
  Future<String?> signedInAccount();
  Future<SendResult> send(OutboxData item);
  /// Every account the signed-in person still has, with what changed. A scope not named in [since] is sent from the start.
  Future<List<Changes>> pull(Map<String, int> since);
}

class OutboxRepository {
  OutboxRepository(this.db, this.account, this.clock, {Random? random}) : _random = random ?? Random();
  final AccountDatabase db;
  final String account;
  final DateTime Function() clock;
  final Random _random;

  static const maxServerErrors = 20;
  int get _now => clock().millisecondsSinceEpoch;

  /// Saving the same operation again changes nothing. The same ID with other content is refused.
  Future<void> add(String opId, String scopeId, OfflineAction action, Map<String, Object?> content, {int? entityVersion}) => db.transaction(() async {
    final text = jsonEncode(content), before = await _item(opId);
    if (before != null) {
      if (before.scopeId != scopeId || before.action != action.name || before.content != text) throw StateError('operation id reused');
      return;
    }
    await db.into(db.outbox).insert(OutboxCompanion.insert(opId: opId, accountId: account, scopeId: scopeId, action: action.name, content: text, entityVersion: Value(entityVersion), createdAt: _now, state: 'waiting'));
  });

  Future<OutboxData?> _item(String opId) => (db.select(db.outbox)..where((o) => o.opId.equals(opId))).getSingleOrNull();

  Future<List<OutboxData>> items() => (db.select(db.outbox)..orderBy([(o) => OrderingTerm(expression: o.createdAt), (o) => OrderingTerm(expression: o.rowId)])).get();

  Future<int> unsent() async => (await items()).where((i) => i.state != 'synced').length;

  Future<void> _set(String opId, OutboxCompanion change) => (db.update(db.outbox)..where((o) => o.opId.equals(opId))).write(change);

  /// The user's own retry of an entry that gave up.
  Future<void> retry(String opId) => (db.update(db.outbox)..where((o) => o.opId.equals(opId) & o.state.equals('failed'))).write(
    const OutboxCompanion(state: Value('waiting'), serverErrors: Value(0), tries: Value(0), retryAt: Value(null)),
  );

  /// Entries held back only because there was no answer are due at once. Server errors keep their waiting time.
  Future<void> hurry() => (db.update(db.outbox)..where((o) => o.state.equals('waiting') & o.serverErrors.equals(0))).write(const OutboxCompanion(retryAt: Value(null)));

  /// Removes an entry the server refused or that gave up, when the person has read why. A waiting one is never removed here.
  Future<void> discard(String opId) => (db.delete(db.outbox)..where((o) => o.opId.equals(opId) & o.state.isIn(const ['needsReview', 'failed']))).go();

  Future<void>? _sending;

  /// One request at a time. A second caller waits for the run already going.
  Future<void> send(SyncServer server) => _sending ??= _send(server).whenComplete(() => _sending = null);

  Future<void> _send(SyncServer server) async {
    // Left over from a stopped app: it is not known whether these arrived, so they are sent again.
    await (db.update(db.outbox)..where((o) => o.state.equals('sending'))).write(const OutboxCompanion(state: Value('waiting')));
    final held = <String>{}; // Later entries of a scope may depend on an earlier one, so they wait behind it.
    for (final item in await items()) {
      if (item.state == 'failed') held.add(item.scopeId);
      if (item.state != 'waiting' || held.contains(item.scopeId)) continue;
      if ((item.retryAt ?? 0) > _now) {
        held.add(item.scopeId);
        continue;
      }
      if (item.accountId != account || await db.read('owner') != account || await server.signedInAccount() != account) return;
      await _set(item.opId, const OutboxCompanion(state: Value('sending')));
      final SendResult result;
      try {
        result = await server.send(item);
      } on Offline {
        await _later(item, serverError: false);
        return;
      }
      // An answer for an account that has since been signed out is dropped. Sending again gives the same result.
      if (await server.signedInAccount() != account) return;
      switch (result) {
        case Applied():
          await _set(item.opId, const OutboxCompanion(state: Value('synced'), errorCode: Value(null)));
        case Refused(:final code):
          await _set(item.opId, OutboxCompanion(state: const Value('needsReview'), errorCode: Value(code)));
        case Busy():
          await _later(item, serverError: true);
          held.add(item.scopeId);
      }
    }
  }

  /// 5 seconds, doubling to an hour, varied so that phones don't all return together (SY-17).
  Future<void> _later(OutboxData item, {required bool serverError}) {
    final errors = item.serverErrors + (serverError ? 1 : 0), seconds = min(3600, 5 << min(item.tries, 10));
    final wait = (seconds * (800 + _random.nextInt(401))).round(); // 80% to 120%, in milliseconds.
    return _set(
      item.opId,
      OutboxCompanion(state: Value(errors >= maxServerErrors ? 'failed' : 'waiting'), tries: Value(item.tries + 1), serverErrors: Value(errors), retryAt: Value(_now + wait)),
    );
  }

  Future<int> position(String scopeId) async =>
      (await (db.select(db.syncPositions)..where((s) => s.scopeId.equals(scopeId))).getSingleOrNull())?.position ?? 0;

  Future<Map<String, int>> _positions() async => {for (final s in await db.select(db.syncPositions).get()) s.scopeId: s.position};

  /// Records, the finished outbox entries and the positions are saved together, or not at all. An older version never
  /// replaces a newer one, so applying the same page twice changes nothing.
  Future<void> pull(SyncServer server) async {
    if (await server.signedInAccount() != account) return;
    // Only what was already sent when the request left can be assumed to be in the answer.
    final sent = [for (final i in await items()) if (i.state == 'synced') i.opId];
    final changes = await server.pull(await _positions());
    if (await server.signedInAccount() != account) return;
    await db.transaction(() async {
      // Every account the person still has is listed. Anything else may no longer be shown here (SY-09). Unsent entries stay.
      final listed = [for (final s in changes) s.scopeId];
      await (db.delete(db.savedRecords)..where((s) => s.scopeId.isNotIn(listed))).go();
      await (db.delete(db.syncPositions)..where((s) => s.scopeId.isNotIn(listed))).go();
      for (final scope in changes) {
        // A shared group arrives whole, so what it no longer lists is removed.
        if (scope.records.any((r) => r.type == 'group')) {
          await (db.delete(db.savedRecords)..where((s) => s.scopeId.equals(scope.scopeId))).go();
        }
        for (final r in scope.records) {
          final had = await (db.select(db.savedRecords)..where((s) => s.type.equals(r.type) & s.id.equals(r.id))).getSingleOrNull();
          // A block, and what a group adds for this person, have no version of their own: the latest answer is the truth.
          if (had != null && had.version >= r.version && r.type != 'block' && r.type != 'group_extra') continue;
          await db.into(db.savedRecords).insertOnConflictUpdate(SavedRecordsCompanion.insert(type: r.type, id: r.id, scopeId: scope.scopeId, version: r.version, content: r.content));
        }
        final to = max(await position(scope.scopeId), scope.position);
        await db.into(db.syncPositions).insertOnConflictUpdate(SyncPositionsCompanion.insert(scopeId: scope.scopeId, position: to));
      }
      await (db.delete(db.outbox)..where((o) => o.opId.isIn(sent))).go();
    });
  }
}
