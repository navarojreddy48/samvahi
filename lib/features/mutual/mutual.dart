import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../app/state.dart';
import '../../core/common/day.dart';
import '../../core/database/account_database.dart';
import '../../l10n/app_localizations.dart';
import '../account/account.dart';
import '../shared_ledger/shared_ledger.dart';
import '../sync/outbox.dart';

/// Money of one person held by the other, as the server last reported it (BR-15).
class SharedEntry {
  const SharedEntry({required this.id, required this.owner, required this.kind, required this.state, required this.paise, required this.by, required this.date, this.version = 1, this.note, this.corrects, this.at, this.time});
  final String id, owner, kind, state, by, date;
  final int paise, version;
  final String? note, corrects;

  /// When this version was recorded on the server.
  final DateTime? at;

  /// The time of day the person chose, "HH:mm", when one was kept.
  final String? time;

  int get signed => kind == 'returned' ? -paise : paise;
  bool get open => state == 'pending' || state == 'disputed';

  factory SharedEntry.fromServer(String id, Map<String, dynamic> c) {
    final now = (c['versions'] as List).last as Map<String, dynamic>;
    return SharedEntry(
      id: id,
      owner: c['owner'] as String,
      kind: c['kind'] as String,
      state: c['state'] as String,
      version: c['version'] as int,
      corrects: c['corrects'] as String?,
      paise: int.parse(now['amount'] as String),
      date: now['date'] as String,
      note: now['note'] as String?,
      time: c['time'] as String?,
      at: DateTime.tryParse(now['at'] as String? ?? '')?.toLocal(),
      by: now['by'] as String,
    );
  }
}

/// Confirmed amounts only. Pending, disputed and reversed entries change nothing.
int balanceOf(Iterable<SharedEntry> entries, String owner) =>
    entries.where((e) => e.owner == owner && e.state == 'confirmed').fold(0, (sum, e) => sum + e.signed);

/// What money sent to or received from a linked person is: paying back what is still owed the other way, when all of
/// it fits in that, and otherwise a new loan. [owed] is (they owe me, I owe them) after setting off both directions.
({String owner, String kind}) moneyMoved(SharedAccount a, (int, int) owed, {required bool sent, required int paise}) {
  final other = a.other!, lender = sent ? a.me : other, repaid = sent ? other : a.me;
  final open = sent ? owed.$2 : owed.$1;
  return paise <= open && paise <= returnableOf(a.entries, repaid) ? (owner: repaid, kind: 'returned') : (owner: lender, kind: 'received');
}

/// Whether the person signed in gave the money of [e], rather than got it.
bool sentByMe(SharedAccount a, SharedEntry e) => (e.owner == a.me) != (e.kind == 'returned');

/// What may still be given back: the balance less returns already waiting (BR-16). The server checks again.
int returnableOf(Iterable<SharedEntry> entries, String owner) => entries
    .where((e) => e.owner == owner && e.kind == 'returned' && e.state == 'pending' && e.corrects == null)
    .fold(balanceOf(entries, owner), (free, e) => free - e.paise);

typedef Invitation = ({String id, String state, String? name, String? checkCode});

class SharedAccount {
  SharedAccount(this.id);
  final String id;
  String me = '';
  String? other, otherName;

  /// The name on their profile. [otherName] is what this phone shows: the name the person saved them under, if any.
  String? theirName;

  /// Closed for both by a disconnection: history stays, nothing changes any more. [blocked] is the person's own block.
  bool closed = false, blocked = false;

  /// Money lent and borrowed rather than money held. The owner of an amount is then the lender.
  bool loan = false;
  final entries = <SharedEntry>[];
  final invitations = <Invitation>[];
}

/// [owner] is the signed-in address the data belongs to, so that nothing of one account is shown under another.
typedef SharedData = ({String? owner, List<SharedAccount> accounts, List<SharedGroup> groups, List<OutboxData> unsent, bool offline});

const _serverWait = Duration(seconds: 20);

/// Shows each linked person under the name saved on this phone ([names] by account). The saved name is never sent.
SharedData withSavedNames(SharedData data, Map<String, String> names) {
  for (final a in data.accounts) {
    a.otherName = names[a.id] ?? a.theirName;
  }
  for (final g in data.groups) {
    g.savedNames
      ..clear()
      ..addAll({for (final e in g.accounts.entries) if (names[e.value] case final String n) e.key: n});
  }
  return data;
}

/// Confirmed money in shared accounts: (total, number of accounts with some). [mine] is what the others hold for this person.
(int, int) sharedTotal(Iterable<SharedAccount> accounts, {required bool mine, bool loan = false}) {
  final amounts = [for (final a in accounts) if (a.other != null && a.loan == loan) balanceOf(a.entries, mine ? a.me : a.other!)].where((v) => v > 0);
  return (amounts.fold(0, (x, y) => x + y), amounts.length);
}

/// Entries and join requests that wait for this person's answer.
int waitingOn(Iterable<SharedAccount> accounts) => accounts.fold(0, (n, a) => n +
    (a.closed ? 0 : a.entries.where((e) => e.state == 'pending' && e.by != a.me).length + a.invitations.where((i) => i.state == 'redeemed').length));

List<SharedAccount> accountsFrom(Iterable<SavedRecord> records) {
  final accounts = <String, SharedAccount>{};
  final groups = {for (final r in records) if (r.type == 'group') r.scopeId};
  for (final r in records) {
    if (groups.contains(r.scopeId)) continue;
    final a = accounts.putIfAbsent(r.scopeId, () => SharedAccount(r.scopeId)), c = jsonDecode(r.content) as Map<String, dynamic>;
    switch (r.type) {
      case 'scope':
        a.closed = c['state'] != 'active';
      case 'block':
        a
          ..blocked = c['on'] == true
          ..loan = c['loan'] == true;
      case 'participant' when c['me'] == true:
        a.me = r.id;
      case 'participant':
        a
          ..other = r.id
          ..theirName = c['name'] as String?
          ..otherName = c['name'] as String?;
      case 'invitation':
        a.invitations.add((id: r.id, state: c['state'] as String, name: c['name'] as String?, checkCode: c['check_code'] as String?));
      case 'entry':
        a.entries.add(SharedEntry.fromServer(r.id, c));
    }
  }
  for (final a in accounts.values) {
    a.entries.sort((x, y) => '${y.date} ${y.time ?? ''}'.compareTo('${x.date} ${x.time ?? ''}'));
  }
  return accounts.values.toList();
}

/// Sends the outbox and downloads changes through the signed-in server.
class ServerSync implements SyncServer {
  ServerSync(this.server);
  final SignIn server;
  static const functions = {OfflineAction.proposeEntry: 'propose_mutual_entry', OfflineAction.addExpense: 'record_expense', OfflineAction.proposeSettlement: 'record_settlement'};

  @override
  Future<String?> signedInAccount() async => (await server.user())?.id;

  @override
  Future<SendResult> send(OutboxData item) async {
    final Map<String, Object?> answer;
    try {
      final input = jsonDecode(item.content) as Map<String, dynamic>;
      // An entry with a time of day goes through the function that keeps it.
      final action = OfflineAction.values.byName(item.action);
      final function = action == OfflineAction.proposeEntry && input.containsKey('p_time') ? 'propose_timed_entry' : functions[action]!;
      answer = await server.call(function, {...input, 'operation_id': item.opId}).timeout(_serverWait);
    } on PostgrestException {
      return const Busy(); // The server answered with an error.
    } on Exception {
      throw const Offline();
    }
    if (answer['status'] == 'applied') return const Applied();
    return switch (answer['code']) {
      'BUSY' || 'RATE_LIMITED' => const Busy(),
      'SIGNED_OUT' => throw const Offline(), // Kept until the account signs in again.
      final code => Refused('$code'),
    };
  }

  @override
  Future<List<Changes>> pull(Map<String, int> since) async {
    final answer = await server.call('sync_pull', {'p_positions': since}).timeout(_serverWait);
    if (answer['status'] != 'applied') throw const Offline();
    // Groups are asked for too, and listed together: a scope missing from the list is removed from the phone.
    final groups = await server.call('group_pull', {'p_positions': since}).timeout(_serverWait);
    if (groups['status'] != 'applied') throw const Offline();
    return [
      for (final s in (answer['scopes'] as List).cast<Map<String, dynamic>>())
        (
          scopeId: s['scope_id'] as String,
          position: s['position'] as int,
          records: [
            (type: 'block', id: s['scope_id'] as String, version: 0, content: jsonEncode({'on': s['blocked'] == true, 'loan': s['loan'] == true})),
            ..._records(s),
          ],
        ),
      for (final s in ((groups['scopes'] as List?) ?? const []).cast<Map<String, dynamic>>())
        (
          scopeId: s['scope_id'] as String,
          position: s['position'] as int,
          records: [
            (type: 'group_extra', id: s['scope_id'] as String, version: 0, content: jsonEncode({'blocked': s['blocked'] ?? const <Object?>[], 'credits': s['credits'] ?? const <String, Object?>{}, 'accounts': s['accounts'] ?? const <String, Object?>{}, 'hidden': s['hidden'] == true})),
            ..._records(s),
          ],
        ),
    ];
  }

  static List<ServerRecord> _records(Map<String, dynamic> scope) => [
    for (final r in (scope['records'] as List).cast<Map<String, dynamic>>())
      if (r['content'] != null) (type: r['type'] as String, id: r['id'] as String, version: r['version'] as int, content: jsonEncode(r['content'])),
  ];
}

/// Operation IDs of changes that got no answer. Asking for the same change again reuses its ID, so the server applies it
/// once (FR-56). Any answer clears them: after one, an identical request is a new wish.
final unansweredProvider = Provider<Map<String, String>>((_) => {});

final sharedProvider = AsyncNotifierProvider.autoDispose<SharedNotifier, SharedData>(SharedNotifier.new, retry: (_, _) => null);

/// Every change is refused or applied by the server. Nothing here alters a balance on its own.
/// Each result is null on success, otherwise the server's refusal code, or OFFLINE when there was no answer.
class SharedNotifier extends AsyncNotifier<SharedData> {
  SignIn get _server => ref.read(signInProvider)!;

  @override
  Future<SharedData> build() async {
    // Signing out or switching starts over, so the previous account's figures can't linger.
    final email = ref.watch(accountProvider.select((a) => a.value?.email));
    await ref.watch(accountProvider.future);
    if (email == null) return (owner: null, accounts: <SharedAccount>[], groups: <SharedGroup>[], unsent: <OutboxData>[], offline: false);
    return _withBox(_syncAndRead);
  }

  /// The account's file is open only inside this, and backup and restore wait their turn meanwhile.
  Future<T> _withBox<T>(Future<T> Function(AccountDatabase, OutboxRepository) work) async {
    final user = await _server.user();
    if (user == null) throw StateError('signed out');
    await ref.read(vaultProvider.future);
    final vault = ref.read(vaultProvider.notifier);
    return vault.whenFree(() async {
      final db = await AccountStore(await vault.rootSets(), background: ref.read(databaseInBackgroundProvider)).open(user.id);
      try {
        return await work(db, OutboxRepository(db, user.id, ref.read(clockProvider)));
      } finally {
        await db.close();
      }
    });
  }

  Future<SharedData> _saved(AccountDatabase db, OutboxRepository box, {required bool offline}) async {
    final records = await db.select(db.savedRecords).get();
    return (owner: (await _server.user())?.email, accounts: accountsFrom(records), groups: groupsFrom(records), unsent: [for (final i in await box.items()) if (i.state != 'synced') i], offline: offline);
  }

  Future<SharedData> _syncAndRead(AccountDatabase db, OutboxRepository box, {String? watched}) async {
    var offline = false;
    // What the phone already holds is shown while the server is being asked.
    if (!state.hasValue) {
      final saved = await _saved(db, box, offline: false);
      if (saved.accounts.isNotEmpty || saved.groups.isNotEmpty || saved.unsent.isNotEmpty) state = AsyncData(saved);
    }
    final given = {for (final i in await box.items()) if (_givenUp(i)) i.opId};
    try {
      final server = ServerSync(_server);
      final waiting = (await box.items()).any((i) => i.state != 'synced');
      await box.send(server);
      if (waiting) _sendNotices();
      await box.pull(server);
    } on Offline {
      offline = true;
    } on Exception {
      offline = true; // The saved copy is still shown.
    }
    for (final i in await box.items()) {
      // [watched] is on the form the person has open, which says what happened itself.
      if (_givenUp(i) && !given.contains(i.opId) && i.opId != watched) await _tellRefused(i);
    }
    return _saved(db, box, offline: offline);
  }

  static bool _givenUp(OutboxData i) => i.state == 'needsReview' || i.state == 'failed';

  /// FR-50: an entry that was waiting and will not be sent. No name or amount.
  Future<void> _tellRefused(OutboxData item) async {
    final payment = item.action == OfflineAction.proposeSettlement.name;
    if (!ref.read(prefsProvider).notifies(payment ? 'payments' : 'changes')) return;
    final t = lookupAppLocalizations(const Locale('en'));
    final kind = item.action == OfflineAction.proposeEntry.name ? 'mutual' : 'group';
    try {
      await ref.read(schedulerProvider).show(
        // Far above the reminder numbers. The same entry always gives the same one (FR-52).
        item.opId.codeUnits.fold(0, (h, c) => (h * 31 + c) & 0x3fffffff) | 0x40000000,
        title: t.appName,
        body: t.refusedNotice,
        channel: t.sharedActivity,
        screen: screenFor({'kind': kind, 'scope': item.scopeId}) ?? '/shared',
      );
    } on Exception {
      // The entry is still listed in the app.
    }
  }

  Future<void> refresh() async => state = AsyncData(await _withBox(_syncAndRead));

  /// Runs while the app is open, so that entries waiting for a connection go out and new ones arrive on their own.
  Future<void> catchUp() async {
    if (state.isLoading || state.value?.owner == null) return;
    try {
      final data = await _withBox((db, box) async {
        await box.hurry();
        return _syncAndRead(db, box);
      });
      if (ref.mounted) state = AsyncData(data);
    } on Object {
      // Signed out meanwhile, or the file is in use. The next turn tries again.
    }
  }

  Future<(Map<String, Object?>?, String?)> _ask(String function, Map<String, Object?> input) async {
    final unanswered = ref.read(unansweredProvider), key = jsonEncode([function, input]);
    final operation = unanswered[key] ??= newId();
    try {
      final answer = await _server.call(function, {'operation_id': operation, ...input}).timeout(_serverWait);
      unanswered.clear();
      if (answer['status'] == 'applied') _sendNotices();
      return answer['status'] == 'applied' ? (answer, null) : (null, '${answer['code']}');
    } on Exception {
      return (null, 'OFFLINE');
    }
  }

  /// The change is made either way, so this is neither waited for nor reported.
  void _sendNotices() => unawaited(_server.sendNotices().catchError((Object _) {}));

  Future<String?> _change(String function, Map<String, Object?> input) async {
    final (_, refusal) = await _ask(function, input);
    await refresh(); // Also after a refusal: it usually means something here is out of date.
    return refusal;
  }

  /// Reads something that isn't kept on the phone, such as a group's history. Null when it can't be had.
  Future<Map<String, Object?>?> read(String function, Map<String, Object?> input) async {
    try {
      final answer = await _server.call(function, input).timeout(_serverWait);
      return answer['status'] == 'applied' ? answer : null;
    } on Exception {
      return null;
    }
  }

  /// A change to a shared group. These need a connection.
  Future<String?> act(String function, Map<String, Object?> input) => _change(function, input);

  /// One step of a longer job; [refresh] once at the end.
  Future<(Map<String, Object?>?, String?)> step(String function, Map<String, Object?> input) => _ask(function, input);

  /// As [act], for a change whose answer is needed, such as an invitation code.
  Future<(Map<String, Object?>?, String?)> ask(String function, Map<String, Object?> input) async {
    final answer = await _ask(function, input);
    await refresh();
    return answer;
  }

  Future<void> discard(String opId) async => state = AsyncData(await _withBox((db, box) async {
    await box.discard(opId);
    return _syncAndRead(db, box);
  }));

  Future<String?> cancelInvitation(String invitation) => _change('revoke_invitation', {'p_invitation': invitation});

  /// Reuses an account nobody has joined yet, so failed invitations don't pile up empty accounts.
  Future<({String? code, String? refusal, String? scope})> invite({bool loan = false}) async {
    var scope = state.value?.accounts.where((a) => a.other == null && a.me.isNotEmpty && !a.closed && a.loan == loan).firstOrNull?.id;
    if (scope == null) {
      final (created, refusal) = await _ask(loan ? 'create_loan_account' : 'create_mutual_account', {});
      if (refusal != null) return (code: null, refusal: refusal, scope: null);
      scope = created!['scope_id'] as String;
    }
    final (invitation, refusal) = await _ask('create_invitation', {'p_scope': scope});
    await refresh();
    return (code: invitation?['code'] as String?, refusal: refusal, scope: scope);
  }

  Future<({String? name, String? checkCode, String? refusal})> redeem(String code) async {
    final (answer, refusal) = await _ask('redeem_invitation', {'p_code': code});
    return (name: answer?['inviter_name'] as String?, checkCode: answer?['check_code'] as String?, refusal: refusal);
  }

  /// Whose six-digit code this is. Nothing is joined.
  Future<({String? name, String? refusal})> peek(String code) async {
    final (answer, refusal) = await _ask('peek_code', {'p_code': code});
    return (name: answer?['inviter_name'] as String?, refusal: refusal);
  }

  /// Joins their loan account and uses the code up.
  Future<({String? scope, String? refusal})> link(String code) async {
    final (answer, refusal) = await _ask('link_by_code', {'p_code': code});
    await refresh();
    return (scope: answer?['scope_id'] as String?, refusal: refusal);
  }

  Future<String?> decideJoin(String invitation, {required bool approve}) =>
      _change('decide_join', {'p_invitation': invitation, 'p_approve': approve, 'p_codes_matched': approve});

  /// Stops the other person sending proposals or invitations. They are not told (FR-28).
  Future<String?> block(SharedAccount a, bool on) => _change('set_block', {'p_participant': a.other, 'p_on': on});

  /// Closes the account for both, without their agreement. It can't be undone (FR-29).
  Future<String?> disconnect(SharedAccount a) => _change('disconnect', {'p_scope': a.id});

  /// New entries, bills and payments are saved on the phone first and may wait without a connection (SY-02).
  Future<String?> record(String scope, OfflineAction action, Map<String, Object?> input) async {
    final op = newId();
    final data = await _withBox((db, box) async {
      await box.add(op, scope, action, input);
      return _syncAndRead(db, box, watched: op);
    });
    state = AsyncData(data);
    return data.unsent.where((i) => i.opId == op && i.state == 'needsReview').firstOrNull?.errorCode;
  }

  Future<String?> propose(String account, {required String owner, required String kind, required int paise, required String date, String? note, String? time}) =>
      record(account, OfflineAction.proposeEntry, {'p_scope': account, 'p_entry': newId(), 'p_owner': owner, 'p_kind': kind, 'p_amount': '$paise', 'p_date': date, 'p_note': note, 'p_time': ?time});

  Future<String?> decide(SharedEntry e, String decision) => _change('decide_mutual_entry', {'p_entry': e.id, 'p_expected': e.version, 'p_decision': decision});
  Future<String?> cancel(SharedEntry e) => _change('cancel_mutual_entry', {'p_entry': e.id, 'p_expected': e.version});
  Future<String?> counter(SharedEntry e, {required int paise, required String date, String? note}) =>
      _change('counter_mutual_entry', {'p_entry': e.id, 'p_expected': e.version, 'p_amount': '$paise', 'p_date': date, 'p_note': note});
  Future<String?> correct(SharedEntry e, {required int paise, required String date, String? note}) =>
      _change('propose_mutual_correction', {'p_original': e.id, 'p_entry': newId(), 'p_expected': e.version, 'p_amount': '$paise', 'p_date': date, 'p_note': note});
}
