import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/app/theme.dart';
import 'package:samvahi/core/database/account_database.dart';
import 'package:samvahi/features/account/account.dart';
import 'package:samvahi/features/backup/backup_service.dart';
import 'package:samvahi/features/mutual/mutual.dart';
import 'package:samvahi/features/shared_ledger/shared_ledger.dart';
import 'package:samvahi/features/sync/outbox.dart';
import 'package:samvahi/features/mutual/mutual_screens.dart';
import 'package:samvahi/l10n/app_localizations.dart';

import '../support.dart';
import 'harness.dart';

/// A server with one shared account between "me" and another invented person.
class FakeServer implements SignIn {
  bool offline = false, loseReply = false;
  String? refuse;
  final calls = <(String, Map<String, Object?>)>[];
  int position = 0;
  final entries = <String, Map<String, Object?>>{};
  String scopeState = 'active';
  bool blocked = false, gone = false, loan = false;

  @override
  Future<SignedIn?> user() async => (id: 'user-a', email: 'invented@example.com');
  @override
  Future<bool> waiting() async => false;
  @override
  Future<void> start() async {}
  @override
  Future<void> finish(String code) async {}
  @override
  Future<String?> pushToken() async => address;
  @override
  Future<void> dropPushToken() async => dropped++;
  @override
  Stream<String> get tapped => taps.stream;
  final taps = StreamController<String>.broadcast();
  @override
  Future<void> sendNotices() async => sends++;

  String? address;
  int dropped = 0, sends = 0;

  @override
  Future<void> signOut() async {}

  @override
  Future<Map<String, Object?>> call(String function, Map<String, Object?> input) async {
    if (offline) throw const SocketException('invented');
    if (function == 'sync_pull') {
      final since = (input['p_positions'] as Map)['s1'] as int? ?? 0;
      return {
        'status': 'applied',
        'scopes': [
          if (!gone) {
            'scope_id': 's1',
            'position': position + 1,
            'blocked': blocked,
            'loan': loan,
            'records': [
              if (since == 0 || scopeState != 'active') {'type': 'scope', 'id': 's1', 'version': position + 1, 'content': {'state': scopeState}},
              if (since == 0) ...[
                {'type': 'participant', 'id': 'p1', 'version': 1, 'content': {'join_order': 1, 'me': true, 'name': 'Me'}},
                {'type': 'participant', 'id': 'p2', 'version': 1, 'content': {'join_order': 2, 'me': false, 'name': 'Invented Person With A Long Name'}},
              ],
              for (final e in entries.entries) {'type': 'entry', 'id': e.key, 'version': position + 1, 'content': e.value},
            ],
          },
        ],
      };
    }
    if (function == 'group_pull') return {'status': 'applied', 'scopes': <Object?>[]};
    calls.add((function, input));
    if (loseReply) throw const SocketException('invented'); // It arrived, and the answer didn't.
    if (refuse != null) return {'status': 'refused', 'code': refuse};
    if (function == 'propose_mutual_entry') {
      add(input['p_entry'] as String, owner: input['p_owner'] as String, kind: input['p_kind'] as String, state: 'pending', paise: input['p_amount'] as String, by: 'p1');
    }
    if (function == 'peek_code') return {'status': 'applied', 'inviter_name': 'Invented Person With A Long Name'};
    if (function == 'link_by_code') return {'status': 'applied', 'scope_id': 's1'};
    if (function == 'set_block') blocked = input['p_on'] as bool;
    if (function == 'disconnect') gone = true;
    return {'status': 'applied'};
  }

  void add(String id, {String owner = 'p1', String kind = 'received', String state = 'confirmed', String paise = '500000', String by = 'p2'}) {
    position++;
    entries[id] = {'owner': owner, 'kind': kind, 'state': state, 'version': 1, 'corrects': null, 'versions': [{'amount': paise, 'date': '2026-12-25', 'note': null, 'by': by}]};
  }
}

void main() {
  late FakeServer server;
  late TestPhone phone;
  late ProviderContainer container;
  late FakeReminders reminders;
  setUp(() {
    reminders = FakeReminders();
    server = FakeServer();
    phone = TestPhone();
    container = ProviderContainer(
      overrides: [
        signInProvider.overrideWithValue(server),
        deviceProvider.overrideWithValue(FakeDevice()),
        schedulerProvider.overrideWithValue(reminders),
        accountProvider.overrideWith(() => Signed((email: 'invented@example.com', failed: false, unavailable: false, profile: Profile.ready, ended: false, othersSignedOut: null))),
        keyStoreProvider.overrideWithValue(phone.keys),
        filesProvider.overrideWithValue(Future.value(phone.dir)),
        databaseInBackgroundProvider.overrideWithValue(false),
        clockProvider.overrideWithValue(testClock),
      ],
    );
    container.listen(sharedProvider, (_, _) {});
  });
  tearDown(() async {
    final v = await container.read(vaultProvider.future);
    if (v is VaultOpen) await v.db.closeSafely();
    container.dispose();
    await phone.close();
  });

  Future<SharedData> load() => container.read(sharedProvider.future);
  SharedData data() => container.read(sharedProvider).value!;
  SharedNotifier shared() => container.read(sharedProvider.notifier);
  Future<String?> give(int paise) => shared().propose('s1', owner: 'p1', kind: 'received', paise: paise, date: '2026-12-25');

  test('confirmed amounts are counted and a proposal stays pending', () async {
    server.add('e1');
    await load();
    expect(await give(100), isNull);
    final account = data().accounts.single;
    expect(account.otherName, 'Invented Person With A Long Name');
    expect(balanceOf(account.entries, account.me), 500000);
    expect(account.entries.map((e) => e.state), containsAll(['confirmed', 'pending']));
    expect(data().unsent, isEmpty);
  });

  test('a proposal made without a connection waits and is sent once', () async {
    await load();
    server.offline = true;
    expect(await give(100), isNull);
    expect((data().offline, data().unsent.length), (true, 1));
    server.offline = false;
    testNow = testNow.add(const Duration(hours: 2));
    addTearDown(() => testNow = testNow.subtract(const Duration(hours: 2)));
    await shared().refresh();
    expect((data().offline, data().unsent.length), (false, 0));
    expect(server.calls, hasLength(1));
  });

  test('a bill and a payment saved without a connection wait and are sent once (SY-02)', () async {
    await container.read(sharedProvider.future);
    final shared = container.read(sharedProvider.notifier);
    server.offline = true;
    expect(await shared.record('g1', OfflineAction.addExpense, {'p_scope': 'g1', 'p_amount': '900'}), isNull);
    expect(await shared.record('g1', OfflineAction.proposeSettlement, {'p_scope': 'g1', 'p_amount': '300'}), isNull);
    expect(container.read(sharedProvider).value!.unsent.map((i) => i.state), ['waiting', 'waiting']);
    expect(server.calls, isEmpty);
    server.offline = false;
    DateTime later() => testClock().add(const Duration(hours: 2));
    final again = ProviderContainer(
      parent: null,
      overrides: [
        signInProvider.overrideWithValue(server),
        accountProvider.overrideWith(() => Signed((email: 'invented@example.com', failed: false, unavailable: false, profile: Profile.ready, ended: false, othersSignedOut: null))),
        keyStoreProvider.overrideWithValue(phone.keys),
        filesProvider.overrideWithValue(Future.value(phone.dir)),
        databaseInBackgroundProvider.overrideWithValue(false),
        clockProvider.overrideWithValue(later),
      ],
    );
    addTearDown(again.dispose);
    again.listen(sharedProvider, (_, _) {});
    await again.read(sharedProvider.future);
    await again.read(sharedProvider.notifier).refresh();
    expect(server.calls.map((c) => c.$1), ['record_expense', 'record_settlement']);
    expect(again.read(sharedProvider).value!.unsent, isEmpty);
  });

  test('a backup carries unsent entries back to their own account only (FR-60, FR-62)', () async {
    await container.read(sharedProvider.future);
    final shared = container.read(sharedProvider.notifier);
    server.offline = true;
    await shared.record('g1', OfflineAction.addExpense, {'p_scope': 'g1', 'p_amount': '900'});
    final vault = container.read(vaultProvider.notifier), passphrase = 'invented words for a test';
    final backups = container.read(backupServiceProvider);
    final (made, summary) = await backups.make(passphrase);
    final kept = made.copySync('${phone.dir.path}/kept.lbk');
    final before = await vault.alone(() async => AccountStore(await vault.sets(), background: false).unsent());
    expect(before.single.take(4), ['user-a', isNotEmpty, 'g1', 'addExpense']);
    await vault.alone(() async => AccountStore(await vault.sets(), background: false).remove('user-a'));
    await backups.restore(kept, passphrase, summary, (_) {});
    final after = await vault.alone(() async => AccountStore(await vault.sets(), background: false).unsent());
    expect(after, before, reason: 'same operation, same account');
    await backups.restore(kept, passphrase, summary, (_) {});
    expect(await vault.alone(() async => AccountStore(await vault.sets(), background: false).unsent()), before, reason: 'restoring twice adds nothing');
  });

  test('someone who left sees what their own change does to their own amount', () {
    final g = SharedGroup('g')
      ..meId = 'a'
      ..serverLedger = 600
      ..serverHeld = 0
      ..members.addAll(const [GroupMember(id: 'a', order: 1, state: 'former', role: 'member', guest: false), GroupMember(id: 'b', order: 2, state: 'active', role: 'owner', guest: false)]);
    const bill = GroupBill(id: 'x', seq: 1, version: 1, voided: false, payer: 'a', createdBy: 'a', paise: 900, date: '2026-12-01', shares: {'a': 450, 'b': 450}, disputes: {});
    expect(g.preview(bill), [(id: 'a', before: 600, after: 150, heldBefore: 0, heldAfter: 0)]);
    expect(g.preview(bill, amount: 700, among: {'a', 'b'}), [(id: 'a', before: 600, after: 500, heldBefore: 0, heldAfter: 0)]);
    expect(g.preview(bill, amount: 900, among: {'a', 'b'}), isEmpty);
    const disputed = GroupBill(id: 'y', seq: 2, version: 1, voided: false, payer: 'a', createdBy: 'a', paise: 900, date: '2026-12-01', shares: {'a': 450, 'b': 450}, disputes: {'b'});
    expect(g.preview(disputed), isNull);
  });

  test('a tapped notification names a screen only for well-formed IDs', () {
    const id = '0f8fad5b-d9cb-469f-a165-70867728950e';
    expect(screenFor({'scope': id, 'kind': 'mutual'}), '/shared/$id');
    expect(screenFor({'scope': id, 'kind': 'group'}), '/shared-groups/$id');
    expect(screenFor({'scope': '../settings', 'kind': 'group'}), isNull);
    expect(screenFor({'scope': id, 'kind': 'other'}), isNull);
    expect(screenFor({}), isNull);
  });

  test('a change asked again after a lost answer keeps its operation ID (FR-56)', () async {
    await container.read(sharedProvider.future);
    final shared = container.read(sharedProvider.notifier);
    server.loseReply = true;
    expect(await shared.act('set_expense_dispute', {'p_expense': 'b1', 'p_on': true}), 'OFFLINE');
    server.loseReply = false;
    expect(await shared.act('set_expense_dispute', {'p_expense': 'b1', 'p_on': true}), isNull);
    expect(await shared.act('set_expense_dispute', {'p_expense': 'b1', 'p_on': true}), isNull);
    final ids = [for (final c in server.calls) c.$2['operation_id']];
    expect(ids[1], ids[0], reason: 'the retry is the same operation');
    expect(ids[2], isNot(ids[1]), reason: 'after an answer, asking again is a new one');
  });

  test('a refused proposal is kept for review, and other changes need a connection', () async {
    await load();
    server.refuse = 'LIMIT';
    expect(await give(100), 'LIMIT');
    expect(data().unsent.single.state, 'needsReview');
    server.offline = true;
    expect(await shared().decideJoin('invitation', approve: true), 'OFFLINE');
  });

  test('an entry refused after waiting is told once, without names or amounts (FR-50, FR-52)', () async {
    await load();
    server.offline = true;
    expect(await give(12345), isNull);
    expect(reminders.shown, isEmpty);
    server
      ..offline = false
      ..refuse = 'LIMIT';
    testNow = testNow.add(const Duration(hours: 2));
    addTearDown(() => testNow = testNow.subtract(const Duration(hours: 2)));
    await shared().refresh();
    await shared().refresh();
    expect(data().unsent.single.state, 'needsReview');
    final told = reminders.shown.single;
    expect(told.text, "Samvahi Something you added wasn't accepted. Open Samvahi to see why. Shared activity");
    expect(told.screen, '/shared', reason: 'this made-up account ID is not a real one, so the list opens');
  });

  test('a refusal shown on the open form raises no notification', () async {
    await load();
    server.refuse = 'LIMIT';
    expect(await give(100), 'LIMIT');
    await shared().refresh();
    expect(reminders.shown, isEmpty);
  });

  test('blocking is shown to the blocker and can be undone', () async {
    await load();
    expect(await shared().block(data().accounts.single, true), isNull);
    expect(data().accounts.single.blocked, isTrue);
    expect(await shared().block(data().accounts.single, false), isNull);
    expect(data().accounts.single.blocked, isFalse);
    expect(server.calls.first.$2['p_participant'], 'p2');
  });

  test('after disconnecting, the account is removed from the phone', () async {
    server.add('e1');
    await load();
    expect(await shared().disconnect(data().accounts.single), isNull);
    expect(data().accounts, isEmpty);
  });

  test('an account the other person closed keeps its history and says so', () async {
    server.add('e1');
    await load();
    server
      ..scopeState = 'frozen'
      ..position += 1;
    await shared().refresh();
    final account = data().accounts.single;
    expect((account.closed, balanceOf(account.entries, account.me)), (true, 500000));
  });

  test('the dashboard counts only approved money, each way, and what waits for an answer', () {
    server
      ..add('e1', paise: '700000')
      ..add('e2', owner: 'p2', paise: '120000', by: 'p2')
      ..add('e3', state: 'pending', paise: '500', by: 'p2')
      ..add('e4', state: 'pending', paise: '900', by: 'p1');
    return load().then((d) {
      expect(sharedTotal(d.accounts, mine: true), (700000, 1));
      expect(sharedTotal(d.accounts, mine: false), (120000, 1));
      expect(waitingOn(d.accounts), 1);
    });
  });

  test('shared code cannot reach private records (FR-04)', () {
    for (final f in [for (final d in ['lib/features/mutual', 'lib/features/shared_ledger']) ...Directory(d).listSync().whereType<File>()]) {
      for (final line in f.readAsLinesSync().where((l) => l.startsWith('import '))) {
        expect(line, isNot(matches('private_database|database_sets|debts|groups')), reason: f.path);
      }
    }
  });

  Signed signedIn(String? email) => Signed((email: email, failed: false, unavailable: false, profile: email == null ? Profile.unknown : Profile.ready, ended: false, othersSignedOut: null));

  /// The app listens for the sign-in return link at start, and a computer has no plugin for that.
  void noLinks(WidgetTester tester) =>
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('com.llfbandit.app_links/events'), (_) async => null);

  for (final filled in [true, false]) {
    testWidgets('the first screen shows shared money and leads to the accounts, private records: $filled', (tester) async {
      noLinks(tester);
      await loadFonts();
      server
        ..add('e1', paise: '700000')
        ..add('e2', owner: 'p2', paise: '120000', by: 'p2')
        ..add('e3', state: 'pending', paise: '500', by: 'p2');
      final app = TestApp(tester);
      await app.start(filled: filled, text: filled ? 1 : 2, settings: filled ? const {} : const {'theme': 'dark'}, more: [signInProvider.overrideWithValue(server), accountProvider.overrideWith(() => signedIn('invented@example.com')), sharedProvider.overrideWith(() => Loaded(server))]);
      await app.open('/home');
      // The entry waiting for an answer is offered right there, above the tiles.
      await tester.scrollUntilVisible(find.text('Waiting for you'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Approve'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Your money held by others'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('7,000'), findsWidgets); // Its tile, and the total above the tiles.
      expect(find.textContaining('1,200'), findsWidgets);
      expect(tester.takeException(), isNull, reason: 'nothing overflows');
      await app.tapText('People you share with');
      await app.tapText('Invented Person With A Long Name');
      expect(find.text('Only entries you have both approved are counted.'), findsOneWidget);
      await app.stop();
    });
  }

  testWidgets('a shared entry is one row, and tapping it offers what can be done', (tester) async {
    noLinks(tester);
    await loadFonts();
    server.add('e1', paise: '700000');
    final app = TestApp(tester);
    await app.start(more: [signInProvider.overrideWithValue(server), accountProvider.overrideWith(() => signedIn('invented@example.com')), sharedProvider.overrideWith(() => Loaded(server))]);
    await app.open('/home');
    await app.tapText('People you share with');
    await app.tapText('Invented Person With A Long Name');
    await tester.scrollUntilVisible(find.textContaining('. Approved by both'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Edit'), findsNothing);
    await app.tap(find.textContaining('. Approved by both'));
    expect(find.text('Edit'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.stop();
  });

  testWidgets('signed out, the first screen offers sign-in and shows no shared money', (tester) async {
    noLinks(tester);
    await loadFonts();
    server.add('e1', paise: '700000');
    final app = TestApp(tester);
    await app.start(more: [signInProvider.overrideWithValue(server), accountProvider.overrideWith(() => signedIn(null)), sharedProvider.overrideWith(() => Loaded(server))]);
    await app.open('/home');
    expect(find.text('Your money held by others'), findsNothing);
    expect(find.textContaining('7,000'), findsNothing);
    await tester.scrollUntilVisible(find.text('Sign in with Google'), 200, scrollable: find.byType(Scrollable).last);
    await app.stop();
  });

  for (final brightness in Brightness.values) {
    for (final screen in const [SharedScreen(), SharedAccountScreen('s1')]) {
      testWidgets('${screen.runtimeType} fits at 200% text, ${brightness.name}', (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        server
          ..add('e1')
          ..add('e2', state: 'pending', paise: '100000000', by: 'p2');
        await tester.pumpWidget(
          ProviderScope(
            overrides: [signInProvider.overrideWithValue(server), sharedProvider.overrideWith(() => Loaded(server))],
            child: MaterialApp(
              theme: buildTheme(brightness, still: true),
              localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate],
              builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
              home: screen,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final last = screen is SharedScreen ? 'Enter a code' : 'Disconnect';
        await tester.scrollUntilVisible(find.text(last), 100, scrollable: find.byType(Scrollable).first, maxScrolls: 100);
        await Scrollable.ensureVisible(tester.element(find.text(last)), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(find.text(last));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class Signed extends AccountNotifier {
  Signed(this.account);
  final Account account;
  @override
  Future<Account> build() async => account;
}

/// The screens with data already downloaded, without files.
class Loaded extends SharedNotifier {
  Loaded(this.server);
  final FakeServer server;
  @override
  Future<SharedData> build() async {
    final changes = await ServerSync(server).pull({});
    final records = [for (final r in changes.single.records) SavedRecord(type: r.type, id: r.id, scopeId: 's1', version: r.version, content: r.content)];
    return (owner: 'invented@example.com', accounts: accountsFrom(records), groups: groupsFrom(records), unsent: <OutboxData>[], offline: true);
  }
}
