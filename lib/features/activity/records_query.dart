import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/common/day.dart';
import '../../core/database/private_database.dart';
import '../debts/debts_repository.dart';
import '../groups/groups_repository.dart';

enum EventKind { debt, repayment, expense, payment, version }

enum EventStatus { current, corrected, removed }

/// One line of history. Names are null for the user in a group.
class RecordEvent {
  const RecordEvent({required this.kind, required this.id, required this.parent, this.person, this.other, this.text, this.group, required this.lent, required this.amount, required this.date, required this.at, required this.status, this.action, this.of});
  final EventKind kind;
  final String id, parent, date;

  /// The debt's person, or who paid in a group.
  final String? person;

  /// Who received a group payment.
  final String? other;
  final String? text, group, action;
  final bool lent;
  final int? amount;
  final DateTime at;
  final EventStatus status;

  /// For a version: which kind of record it was.
  final String? of;
  bool get isLocal => group != null;
}

class EventFilter {
  const EventFilter({this.local, this.person, this.group, this.status, this.from, this.to, this.text});

  /// What was typed in the search box. It stays in memory and is never saved (FR-53).
  final String? text;
  EventFilter withText(String? text) => EventFilter(local: local, person: person, group: group, status: status, from: from, to: to, text: text);

  /// True for local groups, false for private debts, null for both.
  final bool? local;

  /// Compared as names are everywhere else, ignoring case and spacing.
  final String? person;
  final String? group;
  final EventStatus? status;
  final String? from, to;
  bool get isEmpty => local == null && person == null && group == null && status == null && from == null && to == null;
}

class RecordsQuery {
  const RecordsQuery(this.db);
  final PrivateDatabase db;

  Set<ResultSetImplementation<dynamic, dynamic>> get _tables => {db.privateDebts, db.privateRepayments, db.recordVersions, db.localGroups, db.localPeople, db.localExpenses, db.localPayments};

  static const _all = '''
SELECT 'debt' kind, d.id, d.id parent, d.person, NULL other, d.note body, NULL grp, NULL grp_id, d.lent, d.amount, d.date, d.created_at at, d.deleted_at IS NOT NULL gone, NULL action, NULL content, NULL of
FROM private_debts d
UNION ALL SELECT 'repayment', r.id, d.id, d.person, NULL, NULL, NULL, NULL, d.lent, r.amount, r.date, r.created_at, r.voided_at IS NOT NULL OR d.deleted_at IS NOT NULL, NULL, NULL, NULL
FROM private_repayments r JOIN private_debts d ON d.id = r.debt_id
UNION ALL SELECT 'expense', e.id, g.id, p.name, NULL, e.description, g.name, g.id, 0, e.amount, e.date, e.created_at, e.voided_at IS NOT NULL OR g.deleted_at IS NOT NULL, NULL, NULL, NULL
FROM local_expenses e JOIN local_groups g ON g.id = e.group_id JOIN local_people p ON p.id = e.payer_id
UNION ALL SELECT 'payment', t.id, g.id, p.name, r.name, NULL, g.name, g.id, 0, t.amount, t.date, t.created_at, t.voided_at IS NOT NULL OR g.deleted_at IS NOT NULL, NULL, NULL, NULL
FROM local_payments t JOIN local_groups g ON g.id = t.group_id JOIN local_people p ON p.id = t.payer_id JOIN local_people r ON r.id = t.receiver_id
UNION ALL SELECT 'version', v.record_id, v.parent_id, d.person, NULL, e.description, g.name, g.id, coalesce(d.lent, 0), NULL, date(v.changed_at / 1000, 'unixepoch', 'localtime'), v.changed_at, 0, v.action, v.content, v.kind
FROM record_versions v LEFT JOIN private_debts d ON d.id = v.parent_id LEFT JOIN local_groups g ON g.id = v.parent_id LEFT JOIN local_expenses e ON e.id = v.record_id
WHERE NOT (v.action = 'removed' AND v.kind IN ('debt', 'group'))''';

  /// Newest first. Corrected and removed entries stay in the list (FR-43).
  Stream<List<RecordEvent>> watch({EventFilter filter = const EventFilter(), int limit = 200}) {
    final where = <String>[], v = <Variable>[];
    void add(String sql, List<Variable> values) {
      where.add(sql);
      v.addAll(values);
    }

    if (filter.text case final s? when s.trim().isNotEmpty) {
      final like = Variable<String>('%${s.trim().replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}')}%');
      add('(${['person', 'other', 'body', 'grp'].map((c) => "$c LIKE ? ESCAPE '\\'").join(' OR ')})', [like, like, like, like]);
    }
    if (filter.local != null) add('grp_id IS ${filter.local! ? 'NOT NULL' : 'NULL'}', const []);
    if (filter.group != null) add('grp_id = ?', [Variable(filter.group)]);
    if (filter.from != null) add('date >= ?', [Variable(filter.from)]);
    if (filter.to != null) add('date <= ?', [Variable(filter.to)]);
    switch (filter.status) {
      case EventStatus.current:
        add("kind <> 'version' AND gone = 0", const []);
      case EventStatus.corrected:
        add("kind = 'version' AND action = 'edited'", const []);
      case EventStatus.removed:
        add("(gone = 1 OR action IN ('removed', 'deleted'))", const []);
      case null:
    }
    Stream<List<RecordEvent>> run() => db.live(db
        .customSelect('SELECT * FROM ($_all)${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'} ORDER BY date DESC, at DESC LIMIT ?', variables: [...v, Variable(limit)], readsFrom: _tables)
        .watch()
        .map((rows) => [for (final r in rows) _event(r)]));
    if (filter.person == null) return run();
    return Stream.fromFuture(names()).asyncExpand((all) {
      final same = [for (final n in all) if (personKey(n) == filter.person) n], marks = List.filled(same.length, '?').join(', ');
      add('(person IN ($marks) OR other IN ($marks))', [for (final n in [...same, ...same]) Variable(n)]);
      return run();
    });
  }

  /// Every name in use, for the person filter.
  Future<List<String>> names() async => [
    for (final r in await db.customSelect("SELECT person AS n FROM private_debts UNION SELECT name FROM local_people WHERE name <> '' ORDER BY n COLLATE NOCASE").get()) r.read<String>('n'),
  ];

  static RecordEvent _event(QueryRow r) {
    final content = r.readNullable<String>('content'), old = content == null ? null : jsonDecode(content) as Map<String, Object?>, action = r.readNullable<String>('action');
    String? named(String? n) => n == null || n.isEmpty ? null : n;
    return RecordEvent(
      kind: EventKind.values.byName(r.read<String>('kind')),
      id: r.read<String>('id'),
      parent: r.read<String>('parent'),
      person: named(r.readNullable<String>('person')),
      other: named(r.readNullable<String>('other')),
      text: named(r.readNullable<String>('body')),
      group: r.readNullable<String>('grp'),
      lent: r.read<bool>('lent'),
      amount: r.readNullable<int>('amount') ?? old?['amount'] as int?,
      date: r.read<String>('date'),
      at: DateTime.fromMillisecondsSinceEpoch(r.read<int>('at')),
      status: r.read<bool>('gone') || action == 'removed' || action == 'deleted'
          ? EventStatus.removed
          : action == 'edited'
          ? EventStatus.corrected
          : EventStatus.current,
      action: action,
      of: r.readNullable<String>('of'),
    );
  }

  /// Entries, groups, and how many were added or changed after [since].
  Future<(int, int, int)> counts([DateTime? since]) async {
    final ms = since?.millisecondsSinceEpoch ?? 0;
    final r = await db.customSelect(
      'SELECT (SELECT count(*) FROM private_debts WHERE deleted_at IS NULL) a, (SELECT count(*) FROM local_groups WHERE deleted_at IS NULL) b, '
      '(SELECT count(*) FROM private_debts WHERE created_at > ?1) + (SELECT count(*) FROM private_repayments WHERE created_at > ?1) + (SELECT count(*) FROM local_groups WHERE created_at > ?1) + '
      '(SELECT count(*) FROM local_expenses WHERE created_at > ?1) + (SELECT count(*) FROM local_payments WHERE created_at > ?1) + (SELECT count(*) FROM record_versions WHERE changed_at > ?1) c',
      variables: [Variable(ms)],
    ).getSingle();
    return (r.read<int>('a'), r.read<int>('b'), r.read<int>('c'));
  }

  /// Removes every private record, its history and its reminder. Settings stay (FR-14).
  Future<void> eraseAll() async {
    await db.transaction(() async {
      for (final t in ['reminders', 'record_versions', 'private_repayments', 'private_debts', 'local_shares', 'local_expenses', 'local_payments', 'local_people', 'local_groups']) {
        await db.customUpdate('DELETE FROM $t', updates: {db.allTables.firstWhere((x) => x.actualTableName == t)});
      }
      await db.writeSetting('changedAt', null);
    });
    await db.customStatement('VACUUM');
    await db.flushDeleted();
  }
}

class SimilarEntry {
  const SimilarEntry({required this.name, required this.amount, required this.date, this.group, this.text});
  final String? name, group, text;
  final int amount;
  final String date;
}

/// BR-19: equal amount, at most three days apart, same person. A group bill also matches by one person's share.
/// Settling a bill isn't the bill again, so a payment is never compared with expenses. Runs on the phone and never blocks. [people] holds name keys; an empty key is the user.
SimilarEntry? findSimilar({required List<DebtSummary> debts, required List<GroupDetail> groups, required Set<String> people, required int amount, required String date, String? except, bool isPayment = false, bool isExpense = false}) {
  bool near(String d) => daysBetween(d, date).abs() <= 3;
  final others = {for (final p in people) if (p.isNotEmpty) p};
  for (final d in debts) {
    if (d.debt.id != except && d.debt.amount == amount && near(d.debt.date) && others.contains(personKey(d.debt.person))) {
      return SimilarEntry(name: d.debt.person, amount: amount, date: d.debt.date, text: d.debt.note);
    }
  }
  for (final g in groups) {
    final names = {for (final p in g.people) p.id: p.name};
    for (final e in g.expenses.where((e) => !isPayment && e.voidedAt == null && e.id != except && near(e.date))) {
      final shares = g.shares[e.id]!, involved = {e.payerId, ...shares.keys};
      final match = involved.where((p) => others.contains(personKey(names[p]!)) && (e.amount == amount || shares[p] == amount)).firstOrNull;
      if (match != null) return SimilarEntry(name: names[match], amount: amount, date: e.date, group: g.group.name, text: e.description);
    }
    for (final t in g.payments.where((t) => !isExpense && t.voidedAt == null && t.id != except && t.amount == amount && near(t.date))) {
      final match = [t.payerId, t.receiverId].where((p) => others.contains(personKey(names[p]!))).firstOrNull;
      if (match != null) return SimilarEntry(name: names[match], amount: amount, date: t.date, group: g.group.name);
    }
  }
  return null;
}
