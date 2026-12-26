import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/account_database.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/features/sync/outbox.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

import '../support.dart';

/// Keeps what it was given by operation ID, as the real server must.
class FakeServer implements SyncServer {
  String? signedIn = 'user-a';
  final applied = <String, String>{};
  final sent = <String>[];
  Object? Function(OutboxData item)? answer;
  List<Changes> changes = [];

  @override
  Future<String?> signedInAccount() async => signedIn;
  @override
  Future<SendResult> send(OutboxData item) async {
    sent.add(item.opId);
    final a = answer?.call(item);
    if (a is SendResult) return a;
    applied[item.opId] = item.content;
    if (a is Exception) throw a; // Applied, but the answer was lost.
    return const Applied();
  }

  @override
  Future<List<Changes>> pull(Map<String, int> since) async => changes;
}

void main() {
  late TestPhone phone;
  late AccountDatabase db;
  late FakeServer server;
  late OutboxRepository box;
  setUp(() async {
    phone = TestPhone();
    await (await phone.sets().open()).close();
    db = await AccountStore(phone.sets(), background: false).open('user-a');
    server = FakeServer();
    testNow = DateTime(2026, 12, 25, 10);
    box = OutboxRepository(db, 'user-a', testClock);
  });
  tearDown(() async {
    testNow = DateTime(2026, 12, 25, 10);
    await db.close();
    await phone.close();
  });

  Future<void> add(String id, [String scope = 'home']) => box.add(id, scope, OfflineAction.addExpense, {'paise': 100});
  Future<List<String>> states() async => [for (final i in await box.items()) '${i.opId}:${i.state}'];
  void later() => testNow = testNow.add(const Duration(hours: 2));

  test('SY-04: a lost answer is sent again with the same ID and applied once', () async {
    await add('op1');
    await add('op1');
    server.answer = (_) => const Offline();
    await box.send(server);
    expect(await states(), ['op1:waiting']);
    await box.send(server);
    expect(server.sent, ['op1'], reason: 'not before the retry time');
    later();
    server.answer = null;
    await box.send(server);
    expect(server.applied, hasLength(1));
    expect(await states(), ['op1:synced']);
  });

  test('an operation ID cannot be reused for something else', () async {
    await add('op1');
    await expectLater(box.add('op1', 'home', OfflineAction.addExpense, {'paise': 200}), throwsStateError);
    expect(await box.items(), hasLength(1));
  });

  test('a stop while sending sends the same operation again', () async {
    await add('op1');
    server.answer = (_) => Exception('the app stopped');
    await expectLater(box.send(server), throwsException);
    expect(await states(), ['op1:sending']);
    server.answer = null;
    await box.send(server);
    expect(server.sent, ['op1', 'op1']);
    expect(server.applied, hasLength(1));
  });

  test('two sends at once make one request', () async {
    await add('op1');
    await Future.wait([box.send(server), box.send(server)]);
    expect(server.sent, ['op1']);
  });

  test('order is kept within a scope: a busy server holds it, a refusal does not', () async {
    await add('a1');
    await add('a2');
    await add('b1', 'trip');
    server.answer = (i) => i.opId == 'a1' ? const Busy() : null;
    await box.send(server);
    expect(await states(), ['a1:waiting', 'a2:waiting', 'b1:synced']);
    later();
    server.answer = (i) => i.opId == 'a1' ? const Refused('OUTDATED') : null;
    await box.send(server);
    expect(await states(), ['a1:needsReview', 'a2:synced', 'b1:synced']);
    expect((await box.items()).first.errorCode, 'OUTDATED');
    expect(await box.unsent(), 1);
  });

  test('20 server errors give up, keep the entry and allow a manual retry', () async {
    await add('op1');
    server.answer = (_) => const Busy();
    for (var i = 0; i < 25; i++) {
      await box.send(server);
      later();
    }
    expect(server.sent, hasLength(20));
    expect(await states(), ['op1:failed']);
    await box.retry('op1');
    server.answer = null;
    await box.send(server);
    expect(await states(), ['op1:synced']);
  });

  test('SY-12: nothing is sent or queued for another account', () async {
    await add('op1');
    server.signedIn = 'user-b';
    await box.send(server);
    expect(server.sent, isEmpty);
    expect(await states(), ['op1:waiting']);
    final foreign = OutboxRepository(db, 'user-b', testClock);
    await expectLater(foreign.add('op2', 'home', OfflineAction.addExpense, {}), throwsA(anything));
    expect(await box.items(), hasLength(1));
  });

  test('pulled records, finished entries and the position are saved together and repeat safely', () async {
    await add('op1');
    await box.send(server);
    server.changes = [(scopeId: 'home', records: [(type: 'expense', id: 'e1', version: 2, content: 'two')], position: 7)];
    await box.pull(server);
    server.changes = [(scopeId: 'home', records: [(type: 'expense', id: 'e1', version: 1, content: 'one')], position: 3)];
    await box.pull(server);
    expect((await db.select(db.savedRecords).get()).map((r) => r.content), ['two']);
    expect(await box.position('home'), 7);
    expect(await box.items(), isEmpty);
  });

  test('what has no version of its own follows the latest answer', () async {
    Changes answer(String content) => (scopeId: 'g1', position: 5, records: [
      (type: 'block', id: 'g1', version: 0, content: content),
      (type: 'group_extra', id: 'g1', version: 0, content: content),
    ]);
    for (final content in ['first', 'second']) {
      server.changes = [answer(content)];
      await box.pull(server);
      expect([for (final r in await db.select(db.savedRecords).get()) r.content], [content, content]);
    }
  });

  test('FR-09: signing out with unsent entries keeps only those, and removes everything once they are sent', () async {
    await add('op1');
    server.changes = [(scopeId: 'home', records: [(type: 'expense', id: 'e1', version: 1, content: 'x')], position: 1)];
    await box.pull(server);
    final store = AccountStore(phone.sets(), background: false);
    await db.close();
    await store.leave('user-a');
    db = await store.open('user-a');
    box = OutboxRepository(db, 'user-a', testClock);
    expect(await states(), ['op1:waiting']);
    expect(await db.select(db.savedRecords).get(), isEmpty);
    expect(await box.position('home'), 0);
    await box.send(server);
    await db.close();
    await store.leave('user-a');
    expect(phone.keys.map.keys.where((k) => k.startsWith('account.')), isEmpty);
    db = await store.open('user-a');
  });

  for (final halfway in [false, true]) {
    test('a version 1 account file is upgraded and keeps its data${halfway ? ', even after an upgrade stopped halfway' : ''}', () async {
      final file = File('${phone.dir.path}/old.db'), key = newDatabaseKey();
      final old = raw.sqlite3.open(file.path)..execute("PRAGMA key = \"x'$key'\"");
      old
        ..execute('CREATE TABLE account_info (name TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (name))')
        ..execute("INSERT INTO account_info VALUES ('owner', 'user-a'), ('note', 'kept')");
      if (halfway) old.execute('CREATE TABLE sync_positions (scope_id TEXT NOT NULL, position INTEGER NOT NULL, PRIMARY KEY (scope_id))');
      old
        ..userVersion = 1
        ..close();
      final upgraded = AccountDatabase.open(file, key, background: false);
      try {
        expect(await upgraded.read('note'), 'kept');
        await OutboxRepository(upgraded, 'user-a', testClock).add('op1', 'home', OfflineAction.proposeEntry, {});
        await expectLater(OutboxRepository(upgraded, 'user-b', testClock).add('op2', 'home', OfflineAction.proposeEntry, {}), throwsA(anything));
      } finally {
        await upgraded.close();
      }
    });
  }

  test('the sync code cannot reach private records (FR-04)', () {
    for (final f in Directory('lib/features/sync').listSync(recursive: true).whereType<File>()) {
      for (final line in f.readAsLinesSync().where((l) => l.startsWith('import '))) {
        expect(line, isNot(matches('private_database|database_sets|debts|groups')), reason: f.path);
      }
    }
  });
}
