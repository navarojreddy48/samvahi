import 'package:sqlite3/sqlite3.dart';

import '../common/day.dart';
import '../money/group_ledger.dart';
import '../money/paise.dart';

/// Records that break a rule. Names the rule only, never the record.
class RecordsBroken implements Exception {
  const RecordsBroken(this.rule);
  final String rule;
  @override
  String toString() => 'RecordsBroken($rule)';
}

/// Checks every record as strictly as typed input. Used after a restore and before trusting a database set.
void checkRecords(Database db) {
  void need(bool ok, String rule) => ok ? null : throw RecordsBroken(rule);
  Iterable<Row> rows(String table) sync* {
    final s = db.prepare('SELECT * FROM $table');
    try {
      final c = s.selectCursor();
      while (c.moveNext()) {
        yield c.current;
      }
    } finally {
      s.close();
    }
  }

  final id = RegExp(r'^[0-9a-f]{32}$');
  bool isId(Object? v) => v is String && id.hasMatch(v);
  bool text(Object? v, int max, {bool empty = false}) => v is String && v.length <= max && (empty || v.trim().isNotEmpty);
  bool time(Object? v) => v is int && v >= 0 && v < 1 << 53;
  bool flag(Object? v) => v == 0 || v == 1;
  bool amount(Object? v) => v is int && v >= 1 && v <= maxEntry;
  bool clock(Object? v) => v == null || (v is String && isClock(v));

  final debts = <String, int>{};
  for (final r in rows('private_debts')) {
    need(isId(r['id']) && flag(r['lent']) && text(r['person'], maxName) && amount(r['amount']), 'debt');
    need(isDay(r['date']) && (r['due_date'] == null || isDay(r['due_date'])) && text(r['note'], maxNote, empty: true), 'debt');
    need(r['due_date'] == null || (r['due_date'] as String).compareTo(r['date'] as String) >= 0, 'debt-due');
    need(clock(r['time']), 'debt');
    need(r['version'] is int && time(r['created_at']) && (r['deleted_at'] == null || time(r['deleted_at'])), 'debt');
    debts[r['id'] as String] = r['amount'] as int;
  }
  for (final r in rows('private_repayments')) {
    need(isId(r['id']) && amount(r['amount']) && isDay(r['date']) && time(r['created_at']) && (r['voided_at'] == null || time(r['voided_at'])), 'repayment');
    need(clock(r['time']), 'repayment');
    final left = debts[r['debt_id']];
    need(left != null, 'repayment-debt');
    if (r['voided_at'] == null) debts[r['debt_id'] as String] = left! - (r['amount'] as int);
  }
  need(debts.values.every((v) => v >= 0), 'debt-below-zero');
  for (final r in rows('record_versions')) {
    need(isId(r['record_id']) && isId(r['parent_id']) && text(r['content'], 20000) && time(r['changed_at']), 'version');
    need(const {'debt', 'repayment', 'expense', 'payment', 'group'}.contains(r['kind']) && const {'edited', 'deleted', 'broughtBack', 'removed'}.contains(r['action']), 'version');
  }

  final people = <String, List<String>>{}, users = <String, int>{};
  for (final r in rows('local_groups')) {
    need(isId(r['id']) && text(r['name'], maxName) && time(r['created_at']) && (r['deleted_at'] == null || time(r['deleted_at'])), 'group');
    people[r['id'] as String] = [];
  }
  final ordered = [...rows('local_people')]..sort((a, b) => (a['join_order'] as int).compareTo(b['join_order'] as int));
  for (final r in ordered) {
    need(isId(r['id']) && flag(r['is_user']) && text(r['name'], maxName, empty: r['is_user'] == 1) && people.containsKey(r['group_id']), 'person');
    people[r['group_id']]!.add(r['id'] as String);
    if (r['is_user'] == 1) users.update(r['group_id'] as String, (v) => v + 1, ifAbsent: () => 1);
  }
  need(people.keys.every((g) => users[g] == 1), 'group-user');

  final shares = <String, Map<String, int>>{};
  for (final r in rows('local_shares')) {
    need(amount(r['amount']), 'share');
    (shares[r['expense_id'] as String] ??= {})[r['person_id'] as String] = r['amount'] as int;
  }
  final expenses = <String, List<LedgerExpense>>{}, payments = <String, List<LedgerPayment>>{};
  for (final r in rows('local_expenses')) {
    need(clock(r['time']), 'expense');
    final s = shares.remove(r['id']), g = people[r['group_id']];
    need(isId(r['id']) && amount(r['amount']) && isDay(r['date']) && text(r['description'], maxName) && time(r['created_at']), 'expense');
    need(s != null && g != null && s.values.fold(0, (a, b) => a + b) == r['amount'], 'shares-total');
    need(g!.contains(r['payer_id']) && s!.keys.every(g.contains), 'expense-person');
    if (r['voided_at'] == null) (expenses[r['group_id'] as String] ??= []).add(LedgerExpense(payer: r['payer_id'] as String, shares: s!));
  }
  need(shares.isEmpty, 'share-expense');
  for (final r in rows('local_payments')) {
    need(clock(r['time']), 'payment');
    final g = people[r['group_id']];
    need(isId(r['id']) && amount(r['amount']) && isDay(r['date']) && time(r['created_at']), 'payment');
    need(g != null && g.contains(r['payer_id']) && g.contains(r['receiver_id']) && r['payer_id'] != r['receiver_id'], 'payment-person');
    if (r['voided_at'] == null) {
      (payments[r['group_id'] as String] ??= []).add(LedgerPayment(payer: r['payer_id'] as String, receiver: r['receiver_id'] as String, amount: r['amount'] as int));
    }
  }
  people.forEach((g, order) {
    final broken = GroupLedger(order: order, expenses: expenses[g] ?? const [], payments: payments[g] ?? const []).brokenRule();
    need(broken == null, 'ledger');
  });
  for (final r in rows('reminders')) {
    need(debts.containsKey(r['debt_id']) && time(r['at']) && r['number'] is int, 'reminder');
  }
  // Records from before people were saved have no such table until the app next opens them.
  if (db.select("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'contacts'").isNotEmpty) {
    for (final r in rows('contacts')) {
      need(isId(r['id']) && text(r['name'], maxName) && time(r['created_at']) && (r['link'] == null || text(r['link'], 40)), 'contact');
    }
  }
  for (final r in rows('settings')) {
    need(text(r['name'], 40) && text(r['value'], 200, empty: true), 'setting');
  }
}
