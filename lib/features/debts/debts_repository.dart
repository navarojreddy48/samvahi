import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/common/day.dart';
import '../../core/database/private_database.dart';
import '../../core/database/record_writer.dart';
import '../../core/money/paise.dart';
import '../mutual/mutual.dart' show SharedAccount, balanceOf;

class DebtSummary {
  const DebtSummary(this.debt, this.repaid, [this.setOff = 0]);
  final PrivateDebt debt;
  final int repaid;
  int get left => debt.amount - repaid - setOff;

  /// The part cancelled by money going the other way with the same person. Calculated, never recorded.
  final int setOff;
}

class DebtDetail {
  const DebtDetail(this.summary, this.repayments, this.versions, this.reminder);
  final DebtSummary summary;
  final List<PrivateRepayment> repayments;
  final List<RecordVersion> versions;
  final Reminder? reminder;
}

class DebtInput {
  const DebtInput({required this.lent, required this.person, required this.amount, required this.date, this.dueDate, this.note = '', this.time});
  final bool lent;
  final String person, date, note;
  final int amount;
  final String? dueDate, time;
}

/// Everything recorded with one name. Money going both ways is set off, so only the difference is owed.
class Person {
  Person(this.key, this.name, this.contactId, [this.link]);
  final String key, name;
  final String? contactId, link;

  /// The linked loan account, once it can be seen, and what is confirmed there.
  SharedAccount? account;
  final entries = <DebtSummary>[];
  int get grossLent => _open(true) + _shared(account?.me);
  int get grossBorrowed => _open(false) + _shared(account?.other);
  int get owesYou => grossLent > grossBorrowed ? grossLent - grossBorrowed : 0;
  int get youOwe => grossBorrowed > grossLent ? grossBorrowed - grossLent : 0;
  int _shared(String? lender) => account?.other == null || lender == null ? 0 : balanceOf(account!.entries, lender);
  int _open(bool lent) => entries.fold(0, (sum, d) => d.debt.lent == lent ? sum + d.debt.amount - d.repaid : sum);
}

/// What is left of each entry, and of each loan account as (comes to you, goes from you), once money going both ways with
/// one person has cancelled out. The oldest entries are used up first. Nothing is written, so editing or deleting an entry
/// simply gives a new result.
({List<DebtSummary> debts, Map<String, (int, int)> loans}) setOffBothWays(List<DebtSummary> debts, [List<Contact> saved = const [], List<SharedAccount> accounts = const []]) {
  final mine = <String, List<DebtSummary>>{}, shared = <String, List<SharedAccount>>{};
  for (final d in debts) {
    (mine[personKey(d.debt.person)] ??= []).add(d);
  }
  for (final a in accounts) {
    if (!a.loan || a.other == null) continue;
    final name = saved.where((c) => c.link == a.id).firstOrNull?.name;
    (shared[name == null ? '\u0000${a.id}' : personKey(name)] ??= []).add(a);
  }
  final used = <String, int>{}, loans = <String, (int, int)>{};
  for (final key in {...mine.keys, ...shared.keys}) {
    final entries = mine[key] ?? const <DebtSummary>[], theirs = shared[key] ?? const <SharedAccount>[];
    int private(bool lent) => entries.fold(0, (s, d) => d.debt.lent == lent ? s + d.debt.amount - d.repaid : s);
    int together(bool lent) => theirs.fold(private(lent), (s, a) => s + balanceOf(a.entries, lent ? a.me : a.other!));
    final off = together(true) < together(false) ? together(true) : together(false);
    final left = <bool, int>{};
    for (final lent in [true, false]) {
      var rest = off;
      final oldest = [for (final d in entries) if (d.debt.lent == lent) d]
        ..sort((a, b) => '${a.debt.date} ${a.debt.time ?? ''} ${a.debt.createdAt}'.compareTo('${b.debt.date} ${b.debt.time ?? ''} ${b.debt.createdAt}'));
      for (final d in oldest) {
        final open = d.debt.amount - d.repaid, take = rest < open ? rest : open;
        used[d.debt.id] = take;
        rest -= take;
      }
      left[lent] = rest; // Still to be taken from the shared side.
    }
    for (final a in theirs) {
      var (comes, goes) = (balanceOf(a.entries, a.me), balanceOf(a.entries, a.other!));
      final fromComes = left[true]! < comes ? left[true]! : comes, fromGoes = left[false]! < goes ? left[false]! : goes;
      left[true] = left[true]! - fromComes;
      left[false] = left[false]! - fromGoes;
      loans[a.id] = (comes - fromComes, goes - fromGoes);
    }
  }
  return (debts: [for (final d in debts) DebtSummary(d.debt, d.repaid, used[d.debt.id] ?? 0)], loans: loans);
}

/// Saved people and the names on entries, by name. Those with money still open come first.
List<Person> peopleFrom(List<Contact> saved, List<DebtSummary> debts, [List<SharedAccount> accounts = const []]) {
  final people = {for (final c in saved) personKey(c.name): Person(personKey(c.name), c.name, c.id, c.link)};
  for (final p in people.values) {
    p.account = accounts.where((a) => a.loan && a.id == p.link).firstOrNull;
  }
  for (final d in debts) {
    final key = personKey(d.debt.person);
    (people[key] ??= Person(key, d.debt.person, null)).entries.add(d);
  }
  bool open(Person p) => p.owesYou + p.youOwe > 0;
  return people.values.toList()..sort((a, b) => open(a) == open(b) ? a.key.compareTo(b.key) : (open(a) ? -1 : 1));
}

/// Money lent and borrowed (FR-10 to FR-14). Nothing here is sent anywhere, and nobody is told.
class DebtsRepository extends RecordWriter {
  DebtsRepository(super.db, super.clock);

  static const _sum = 'SELECT d.*, coalesce((SELECT sum(r.amount) FROM private_repayments r WHERE r.debt_id = d.id AND r.voided_at IS NULL), 0) AS repaid FROM private_debts d';

  Stream<List<DebtSummary>> watchAll({bool deleted = false}) => db.live(db
      .customSelect('$_sum WHERE d.deleted_at IS ${deleted ? 'NOT NULL' : 'NULL'} ORDER BY d.date DESC, d.created_at DESC', readsFrom: {db.privateDebts, db.privateRepayments})
      .watch()
      .map((rows) => [for (final r in rows) DebtSummary(db.privateDebts.map(r.data), r.read<int>('repaid'))]));

  Stream<DebtDetail?> watchOne(String id) => db.live(db
      .customSelect('$_sum WHERE d.id = ?', variables: [Variable(id)], readsFrom: {db.privateDebts, db.privateRepayments, db.recordVersions, db.reminders})
      .watch()
      .asyncMap((rows) async {
        if (rows.isEmpty) return null;
        final repayments = await (db.select(db.privateRepayments)
              ..where((r) => r.debtId.equals(id))
              ..orderBy([(r) => OrderingTerm.desc(r.date), (r) => OrderingTerm.desc(r.createdAt)]))
            .get();
        final versions = await (db.select(db.recordVersions)
              ..where((v) => v.parentId.equals(id))
              ..orderBy([(v) => OrderingTerm.desc(v.seq)]))
            .get();
        final reminder = await (db.select(db.reminders)..where((r) => r.debtId.equals(id))).getSingleOrNull();
        return DebtDetail(DebtSummary(db.privateDebts.map(rows.first.data), rows.first.read<int>('repaid')), repayments, versions, reminder);
      }));

  /// Every repayment that counts, for a person's history.
  Stream<List<PrivateRepayment>> watchRepayments() => db.live((db.select(db.privateRepayments)..where((r) => r.voidedAt.isNull())).watch());

  Stream<List<Contact>> watchContacts() => db.live(db.select(db.contacts).watch());

  /// Saves a person with no entry yet. Names are unique, ignoring capitals and spaces around them.
  Future<void> addContact(String id, String name) {
    final n = checkText(name);
    return change(() async {
      final all = await db.select(db.contacts).get();
      final old = all.where((c) => c.id == id).firstOrNull;
      if (isRepeat(old?.name, n)) return;
      final used = [...all.map((c) => c.name), for (final d in await db.select(db.privateDebts).get()) if (d.deletedAt == null) d.person];
      if (used.any((u) => personKey(u) == personKey(n))) throw const RuleRefused(RuleCode.duplicateName);
      await db.into(db.contacts).insert(ContactsCompanion.insert(id: id, name: n, createdAt: nowMs));
    });
  }

  /// Links the person with this name to a shared loan account, or unlinks them. Saves the person if need be.
  Future<void> setLink(String id, String name, String? link) {
    final n = checkText(name);
    return change(() async {
      final old = (await db.select(db.contacts).get()).where((c) => personKey(c.name) == personKey(n)).firstOrNull;
      // One account belongs to one person.
      if (link != null) await (db.update(db.contacts)..where((c) => c.link.equals(link))).write(const ContactsCompanion(link: Value(null)));
      old == null
          ? await db.into(db.contacts).insert(ContactsCompanion.insert(id: id, name: n, link: Value(link), createdAt: nowMs))
          : await (db.update(db.contacts)..where((c) => c.id.equals(old.id))).write(ContactsCompanion(link: Value(link)));
    });
  }

  /// Renames a person everywhere on this phone: the saved person and every entry under the old name.
  Future<void> renamePerson(String key, String name) {
    final n = checkText(name);
    return change(() async {
      final contacts = await db.select(db.contacts).get(), debts = await db.select(db.privateDebts).get();
      final used = [...contacts.map((c) => c.name), for (final d in debts) if (d.deletedAt == null) d.person];
      // Two people never share a name; changing only capitals or spaces is fine.
      if (personKey(n) != key && used.any((u) => personKey(u) == personKey(n))) throw const RuleRefused(RuleCode.duplicateName);
      for (final c in contacts.where((c) => personKey(c.name) == key)) {
        await (db.update(db.contacts)..where((x) => x.id.equals(c.id))).write(ContactsCompanion(name: Value(n)));
      }
      for (final d in debts.where((d) => personKey(d.person) == key && d.person != n)) {
        await keepVersion(id: d.id, parent: d.id, kind: 'debt', action: 'edited', version: d.version, content: _content(d));
        await (db.update(db.privateDebts)..where((x) => x.id.equals(d.id))).write(PrivateDebtsCompanion(person: Value(n), version: Value(d.version + 1)));
      }
    });
  }

  Future<void> removeContact(String id) => change(() => (db.delete(db.contacts)..where((c) => c.id.equals(id))).go());

  Future<PrivateDebt?> _debt(String id) => (db.select(db.privateDebts)..where((d) => d.id.equals(id))).getSingleOrNull();

  Future<int> _repaid(String debt, {String except = ''}) async {
    final total = db.privateRepayments.amount.sum();
    final q = db.selectOnly(db.privateRepayments)
      ..addColumns([total])
      ..where(db.privateRepayments.debtId.equals(debt) & db.privateRepayments.voidedAt.isNull() & db.privateRepayments.id.equals(except).not());
    return (await q.getSingle()).read(total) ?? 0;
  }

  static Object _same(PrivateDebt d) => (d.lent, d.person, d.amount, d.date, d.dueDate, d.note, d.time);

  static Map<String, Object?> _content(PrivateDebt d) => {'lent': d.lent, 'person': d.person, 'amount': d.amount, 'date': d.date, 'dueDate': d.dueDate, 'note': d.note, 'time': d.time};

  static String? _clock(String? v) => v == null || isClock(v) ? v : throw ArgumentError('time');

  DebtInput _checked(DebtInput i) {
    checkEntry(i.amount);
    checkDates(i.date, now: clock(), due: i.dueDate);
    return DebtInput(lent: i.lent, person: checkText(i.person), amount: i.amount, date: i.date, dueDate: i.dueDate, note: checkText(i.note, max: maxNote, required: false), time: _clock(i.time));
  }

  /// [id] is made when the form opens, so pressing Save twice records one entry.
  Future<void> add(String id, DebtInput input) {
    final i = _checked(input);
    return change(() async {
      final old = await _debt(id);
      if (isRepeat(old == null ? null : _same(old), (i.lent, i.person, i.amount, i.date, i.dueDate, i.note, i.time))) return;
      checkTotal((await outstanding(lent: i.lent)) + i.amount);
      await db.into(db.privateDebts).insert(PrivateDebtsCompanion.insert(
        id: id,
        lent: i.lent,
        person: i.person,
        amount: i.amount,
        date: i.date,
        dueDate: Value(i.dueDate),
        note: Value(i.note),
        time: Value(i.time),
        createdAt: nowMs,
      ));
    });
  }

  /// Changes an entry and keeps the earlier version. The amount can't go below what was repaid (BR-17).
  Future<void> edit(String id, int seenVersion, DebtInput input) {
    final i = _checked(input);
    return change(() async {
      final old = found(await _debt(id));
      if (old.version != seenVersion) throw const RuleRefused(RuleCode.outdated);
      if (_same(old) == (i.lent, i.person, i.amount, i.date, i.dueDate, i.note, i.time)) return;
      final repaid = await _repaid(id);
      if (i.amount < repaid) throw RuleRefused(RuleCode.belowRepaid, limit: repaid);
      await keepVersion(id: id, parent: id, kind: 'debt', action: 'edited', version: old.version, content: _content(old));
      await (db.update(db.privateDebts)..where((d) => d.id.equals(id))).write(PrivateDebtsCompanion(
        lent: Value(i.lent),
        person: Value(i.person),
        amount: Value(i.amount),
        date: Value(i.date),
        dueDate: Value(i.dueDate),
        note: Value(i.note),
        time: Value(i.time),
        version: Value(old.version + 1),
      ));
      checkTotal(await outstanding(lent: i.lent));
    });
  }

  Future<void> repay(String id, String debt, int amount, String date, {String? time}) {
    checkEntry(amount);
    checkDates(date, now: clock());
    return change(() async {
      final old = await (db.select(db.privateRepayments)..where((r) => r.id.equals(id))).getSingleOrNull();
      if (isRepeat(old == null ? null : (old.debtId, old.amount, old.date, old.time), (debt, amount, date, time))) return;
      final d = found(await _debt(debt));
      if (d.deletedAt != null) throw const RuleRefused(RuleCode.notFound);
      final left = d.amount - await _repaid(debt);
      if (amount > left) throw RuleRefused(RuleCode.moreThanOwed, limit: left);
      await db.into(db.privateRepayments).insert(PrivateRepaymentsCompanion.insert(id: id, debtId: debt, amount: amount, date: date, time: Value(_clock(time)), createdAt: nowMs));
    });
  }

  /// Corrects a repayment. The earlier version stays in history.
  Future<void> editRepayment(String id, int seenVersion, int amount, String date, {String? time}) {
    checkEntry(amount);
    checkDates(date, now: clock());
    return change(() async {
      final old = found(await (db.select(db.privateRepayments)..where((r) => r.id.equals(id) & r.voidedAt.isNull())).getSingleOrNull());
      if (old.version != seenVersion) throw const RuleRefused(RuleCode.outdated);
      if (old.amount == amount && old.date == date && old.time == time) return;
      final most = found(await _debt(old.debtId)).amount - await _repaid(old.debtId, except: id);
      if (amount > most) throw RuleRefused(RuleCode.moreThanOwed, limit: most);
      await _keepRepayment(old, 'edited');
      await (db.update(db.privateRepayments)..where((r) => r.id.equals(id))).write(PrivateRepaymentsCompanion(amount: Value(amount), date: Value(date), time: Value(_clock(time)), version: Value(old.version + 1)));
    });
  }

  Future<void> removeRepayment(String id) => change(() async {
    final old = found(await (db.select(db.privateRepayments)..where((r) => r.id.equals(id))).getSingleOrNull());
    if (old.voidedAt != null) return;
    await _keepRepayment(old, 'removed');
    await (db.update(db.privateRepayments)..where((r) => r.id.equals(id))).write(PrivateRepaymentsCompanion(voidedAt: Value(nowMs)));
  });

  Future<void> _keepRepayment(PrivateRepayment r, String action) =>
      keepVersion(id: r.id, parent: r.debtId, kind: 'repayment', action: action, version: r.version, content: {'amount': r.amount, 'date': r.date, 'time': r.time});

  /// Stops counting an entry. It can be brought back with its history (FR-12).
  Future<void> setDeleted(String id, {required bool deleted}) => change(() async {
    final d = found(await _debt(id));
    if ((d.deletedAt != null) == deleted) return;
    await keepVersion(id: id, parent: id, kind: 'debt', action: deleted ? 'deleted' : 'broughtBack', version: d.version, content: _content(d));
    await (db.update(db.privateDebts)..where((x) => x.id.equals(id))).write(PrivateDebtsCompanion(deletedAt: Value(deleted ? nowMs : null)));
    if (deleted) await (db.delete(db.reminders)..where((r) => r.debtId.equals(id))).go();
    checkTotal(await outstanding(lent: d.lent));
  });

  /// Sets or removes the reminder. Its number is random, so Android learns nothing about the record.
  Future<void> setReminder(String debt, DateTime? at) => db.transaction(() async {
    if (found(await _debt(debt)).deletedAt != null) throw const RuleRefused(RuleCode.notFound);
    await (db.delete(db.reminders)..where((r) => r.debtId.equals(debt))).go();
    if (at == null) return;
    final used = {for (final r in await db.select(db.reminders).get()) r.number};
    var number = 0;
    while (number < 100 || used.contains(number)) {
      number = _random.nextInt(0x7fffffff); // Below 100 is kept for the app's own reminders.
    }
    await db.into(db.reminders).insert(RemindersCompanion.insert(debtId: debt, at: at.millisecondsSinceEpoch, number: number));
  });

  static final _random = Random.secure();

  /// Removes the entry, its earlier versions and its reminder from this database (FR-14).
  Future<void> deleteForever(String id) async {
    await change(() async {
      await (db.delete(db.reminders)..where((r) => r.debtId.equals(id))).go();
      await (db.delete(db.recordVersions)..where((v) => v.parentId.equals(id))).go();
      await (db.delete(db.privateRepayments)..where((r) => r.debtId.equals(id))).go();
      // Only the ID stays, so another phone's copy doesn't bring the entry back.
      if (await (db.delete(db.privateDebts)..where((d) => d.id.equals(id))).go() > 0) {
        await keepVersion(id: id, parent: id, kind: 'debt', action: 'removed', version: 1, content: const {'forever': true});
      }
    });
    await db.flushDeleted();
  }

  Future<int> outstanding({required bool lent}) async {
    final r = await db.customSelect('SELECT coalesce(sum(amount - repaid), 0) AS total FROM ($_sum WHERE d.deleted_at IS NULL AND d.lent = ?)', variables: [Variable(lent)]).getSingle();
    return r.read<int>('total');
  }
}

/// Reads the earlier content kept with a version.
Map<String, Object?> versionContent(RecordVersion v) => (jsonDecode(v.content) as Map).cast<String, Object?>();
