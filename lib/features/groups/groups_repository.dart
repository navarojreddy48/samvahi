import 'package:drift/drift.dart';

import '../../core/common/day.dart';
import '../../core/database/private_database.dart';
import '../../core/database/record_writer.dart';
import '../../core/money/group_ledger.dart';
import '../../core/money/paise.dart';

/// A local group with everything needed to calculate it.
class GroupDetail {
  GroupDetail({required this.group, required this.people, required this.expenses, required this.shares, required this.payments, required this.versions});
  final LocalGroup group;

  /// In joining order.
  final List<LocalPerson> people;

  /// Newest first, including voided ones.
  final List<LocalExpense> expenses;
  final List<LocalPayment> payments;
  final Map<String, Map<String, int>> shares;
  final List<RecordVersion> versions;

  late final GroupLedger ledger = ledgerWith();
  LocalPerson get user => people.firstWhere((p) => p.isUser);
  LocalPerson person(String id) => people.firstWhere((p) => p.id == id);

  /// The ledger as it is, or as it would be with one expense replaced or removed. Used for previews (BR-25).
  GroupLedger ledgerWith({String? without, LedgerExpense? plus}) => GroupLedger(
    order: [for (final p in people) p.id],
    expenses: [
      for (final e in expenses.reversed)
        if (e.voidedAt == null && e.id != without) LedgerExpense(payer: e.payerId, shares: shares[e.id]!),
      ?plus,
    ],
    payments: [
      for (final t in payments.reversed)
        if (t.voidedAt == null) LedgerPayment(payer: t.payerId, receiver: t.receiverId, amount: t.amount),
    ],
  );
}

class ExpenseInput {
  const ExpenseInput({required this.payer, required this.amount, required this.among, required this.date, required this.description, this.time});
  final String payer, date, description;
  final String? time;
  final int amount;
  final Set<String> among;
}

/// Groups that one person keeps on this phone (FR-30). Entries count at once, and nobody else has seen or confirmed them.
class GroupsRepository extends RecordWriter {
  GroupsRepository(super.db, super.clock);

  Set<ResultSetImplementation<dynamic, dynamic>> get _tables => {db.localGroups, db.localPeople, db.localExpenses, db.localShares, db.localPayments, db.recordVersions};

  Stream<List<GroupDetail>> watchAll({bool deleted = false}) => db.live(db
      .customSelect('SELECT id FROM local_groups WHERE deleted_at IS ${deleted ? 'NOT NULL' : 'NULL'} ORDER BY created_at DESC', readsFrom: _tables)
      .watch()
      .asyncMap((rows) => _load({for (final r in rows) r.read<String>('id')})));

  Stream<GroupDetail?> watchOne(String id) =>
      db.live(db.customSelect('SELECT 1', readsFrom: _tables).watch().asyncMap((_) async => (await _load({id})).firstOrNull));

  /// Reads each table once, however many groups there are.
  Future<List<GroupDetail>> _load(Set<String> ids) async {
    final groups = await (db.select(db.localGroups)
          ..where((g) => g.id.isIn(ids))
          ..orderBy([(g) => OrderingTerm.desc(g.createdAt)]))
        .get();
    if (groups.isEmpty) return const [];
    final people = await (db.select(db.localPeople)
          ..where((p) => p.groupId.isIn(ids))
          ..orderBy([(p) => OrderingTerm.asc(p.joinOrder)]))
        .get();
    final expenses = await (db.select(db.localExpenses)
          ..where((e) => e.groupId.isIn(ids))
          ..orderBy([(e) => OrderingTerm.desc(e.date), (e) => OrderingTerm.desc(e.createdAt)]))
        .get();
    final payments = await (db.select(db.localPayments)
          ..where((t) => t.groupId.isIn(ids))
          ..orderBy([(t) => OrderingTerm.desc(t.date), (t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    final shareRows = await (db.select(db.localShares).join([innerJoin(db.localExpenses, db.localExpenses.id.equalsExp(db.localShares.expenseId), useColumns: false)])
          ..where(db.localExpenses.groupId.isIn(ids)))
        .map((r) => r.readTable(db.localShares))
        .get();
    final versions = await (db.select(db.recordVersions)
          ..where((v) => v.parentId.isIn(ids))
          ..orderBy([(v) => OrderingTerm.desc(v.seq)]))
        .get();
    final shares = <String, Map<String, int>>{};
    for (final s in shareRows) {
      (shares[s.expenseId] ??= {})[s.personId] = s.amount;
    }
    Map<String, List<T>> by<T>(List<T> l, String Function(T) key) {
      final m = <String, List<T>>{};
      for (final x in l) {
        (m[key(x)] ??= []).add(x);
      }
      return m;
    }

    final p = by(people, (x) => x.groupId), e = by(expenses, (x) => x.groupId), t = by(payments, (x) => x.groupId), v = by(versions, (x) => x.parentId);
    return [
      for (final g in groups)
        GroupDetail(group: g, people: p[g.id] ?? const [], expenses: e[g.id] ?? const [], shares: shares, payments: t[g.id] ?? const [], versions: v[g.id] ?? const []),
    ];
  }

  Future<GroupDetail> _open(String id) async {
    final g = found((await _load({id})).firstOrNull);
    if (g.group.deletedAt != null) throw const RuleRefused(RuleCode.notFound);
    return g;
  }

  /// Every change ends with this check, inside the same transaction (BR-24).
  Future<void> _check(String group) async {
    final g = found((await _load({group})).firstOrNull);
    for (final e in g.expenses) {
      if (g.shares[e.id]!.values.fold(0, (a, b) => a + b) != e.amount) throw StateError('shares-total');
    }
    final broken = g.ledger.brokenRule();
    if (broken != null) throw StateError(broken);
  }

  Future<void> create(String id, String name, List<String> others) {
    final n = checkText(name), names = [for (final o in others) checkText(o)];
    if (names.map(personKey).toSet().length != names.length) throw const RuleRefused(RuleCode.duplicateName);
    return change(() async {
      final old = await (db.select(db.localGroups)..where((g) => g.id.equals(id))).getSingleOrNull();
      if (isRepeat(old?.name, n)) return;
      await db.into(db.localGroups).insert(LocalGroupsCompanion.insert(id: id, name: n, createdAt: nowMs));
      for (final (i, p) in ['', ...names].indexed) {
        await db.into(db.localPeople).insert(LocalPeopleCompanion.insert(id: newId(), groupId: id, name: p, joinOrder: i, isUser: Value(i == 0)));
      }
    });
  }

  Future<void> addPerson(String id, String group, String name) {
    final n = checkText(name);
    return change(() async {
      final g = await _open(group);
      if (isRepeat(g.people.where((p) => p.id == id).firstOrNull?.name, n)) return;
      if (g.people.any((p) => personKey(p.name) == personKey(n))) throw const RuleRefused(RuleCode.duplicateName);
      await db.into(db.localPeople).insert(LocalPeopleCompanion.insert(id: id, groupId: group, name: n, joinOrder: g.people.last.joinOrder + 1));
    });
  }

  ExpenseInput _checked(ExpenseInput i) {
    checkEntry(i.amount);
    checkDates(i.date, now: clock());
    return ExpenseInput(payer: i.payer, amount: i.amount, among: i.among, date: i.date, description: checkText(i.description), time: i.time == null || isClock(i.time!) ? i.time : throw ArgumentError('time'));
  }

  static bool _sameExpense(LocalExpense e, Set<String> among, ExpenseInput i) =>
      (e.payerId, e.amount, e.date, e.time, e.description) == (i.payer, i.amount, i.date, i.time, i.description) && among.length == i.among.length && among.containsAll(i.among);

  Future<void> addExpense(String id, String group, ExpenseInput input) {
    final i = _checked(input);
    return change(() async {
      final g = await _open(group), old = await (db.select(db.localExpenses)..where((e) => e.id.equals(id))).getSingleOrNull();
      if (old != null) {
        if (old.groupId == group && _sameExpense(old, g.shares[id]!.keys.toSet(), i)) return;
        throw const RuleRefused(RuleCode.reusedId);
      }
      final s = splitEqually(i.amount, payer: i.payer, among: i.among, order: [for (final p in g.people) p.id]);
      await db.into(db.localExpenses).insert(LocalExpensesCompanion.insert(id: id, groupId: group, payerId: i.payer, amount: i.amount, date: i.date, time: Value(i.time), description: i.description, createdAt: nowMs));
      await _writeShares(id, s);
      await _check(group);
    });
  }

  Future<void> _writeShares(String expense, Map<String, int> s) async {
    await (db.delete(db.localShares)..where((x) => x.expenseId.equals(expense))).go();
    for (final MapEntry(:key, :value) in s.entries) {
      await db.into(db.localShares).insert(LocalSharesCompanion.insert(expenseId: expense, personId: key, amount: value));
    }
  }

  Future<void> _keepExpense(LocalExpense e, Set<String> among, String action) => keepVersion(
    id: e.id,
    parent: e.groupId,
    kind: 'expense',
    action: action,
    version: e.version,
    content: {'payer': e.payerId, 'amount': e.amount, 'date': e.date, 'time': e.time, 'description': e.description, 'among': among.toList()},
  );

  /// Corrects a bill. Payments already recorded stay as they are, so someone may be owed money back (BR-25).
  Future<void> correctExpense(String id, String group, int seenVersion, ExpenseInput input) {
    final i = _checked(input);
    return change(() async {
      final g = await _open(group), old = found(g.expenses.where((e) => e.id == id && e.voidedAt == null).firstOrNull), among = g.shares[id]!.keys.toSet();
      if (old.version != seenVersion) throw const RuleRefused(RuleCode.outdated);
      if (_sameExpense(old, among, i)) return;
      final s = splitEqually(i.amount, payer: i.payer, among: i.among, order: [for (final p in g.people) p.id]);
      await _keepExpense(old, among, 'edited');
      await (db.update(db.localExpenses)..where((e) => e.id.equals(id))).write(
        LocalExpensesCompanion(payerId: Value(i.payer), amount: Value(i.amount), date: Value(i.date), time: Value(i.time), description: Value(i.description), version: Value(old.version + 1)),
      );
      await _writeShares(id, s);
      await _check(group);
    });
  }

  Future<void> removeExpense(String id, String group) => change(() async {
    final g = await _open(group), old = found(g.expenses.where((e) => e.id == id).firstOrNull);
    if (old.voidedAt != null) return;
    await _keepExpense(old, g.shares[id]!.keys.toSet(), 'removed');
    await (db.update(db.localExpenses)..where((e) => e.id.equals(id))).write(LocalExpensesCompanion(voidedAt: Value(nowMs)));
    await _check(group);
  });

  /// Records a payment that already happened. It can't be more than is owed (BR-14).
  Future<void> addPayment(String id, String group, {required String payer, required String receiver, required int amount, required String date, String? time}) {
    checkEntry(amount);
    checkDates(date, now: clock());
    if (payer == receiver) throw const RuleRefused(RuleCode.samePerson);
    return change(() async {
      final old = await (db.select(db.localPayments)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (isRepeat(old == null ? null : (old.groupId, old.payerId, old.receiverId, old.amount, old.date), (group, payer, receiver, amount, date))) return;
      final g = await _open(group);
      if (![payer, receiver].every((x) => g.people.any((p) => p.id == x))) throw const RuleRefused(RuleCode.notAMember);
      final most = g.ledger.available(payer, receiver);
      if (amount > most) throw RuleRefused(RuleCode.moreThanOwed, limit: most);
      await db.into(db.localPayments).insert(LocalPaymentsCompanion.insert(id: id, groupId: group, payerId: payer, receiverId: receiver, amount: amount, date: date, time: Value(time), createdAt: nowMs));
      await _check(group);
    });
  }

  Future<void> removePayment(String id, String group) => change(() async {
    final g = await _open(group), old = found(g.payments.where((t) => t.id == id).firstOrNull);
    if (old.voidedAt != null) return;
    await keepVersion(id: id, parent: group, kind: 'payment', action: 'removed', version: 1, content: {'payer': old.payerId, 'receiver': old.receiverId, 'amount': old.amount, 'date': old.date});
    await (db.update(db.localPayments)..where((t) => t.id.equals(id))).write(LocalPaymentsCompanion(voidedAt: Value(nowMs)));
    await _check(group);
  });

  Future<void> setDeleted(String id, {required bool deleted}) => change(() async {
    final g = found((await _load({id})).firstOrNull);
    if ((g.group.deletedAt != null) == deleted) return;
    await keepVersion(id: id, parent: id, kind: 'group', action: deleted ? 'deleted' : 'broughtBack', version: 1, content: {'name': g.group.name});
    await (db.update(db.localGroups)..where((x) => x.id.equals(id))).write(LocalGroupsCompanion(deletedAt: Value(deleted ? nowMs : null)));
  });

  Future<void> deleteForever(String id) async {
    await change(() async {
      await (db.delete(db.recordVersions)..where((v) => v.parentId.equals(id))).go();
      await db.customUpdate('DELETE FROM local_shares WHERE expense_id IN (SELECT id FROM local_expenses WHERE group_id = ?)', variables: [Variable(id)], updates: {db.localShares});
      await (db.delete(db.localExpenses)..where((e) => e.groupId.equals(id))).go();
      await (db.delete(db.localPayments)..where((t) => t.groupId.equals(id))).go();
      await (db.delete(db.localPeople)..where((p) => p.groupId.equals(id))).go();
      // Only the ID stays, so another phone's copy doesn't bring the group back.
      if (await (db.delete(db.localGroups)..where((g) => g.id.equals(id))).go() > 0) {
        await keepVersion(id: id, parent: id, kind: 'group', action: 'removed', version: 1, content: const {'forever': true});
      }
    });
    await db.flushDeleted();
  }
}
