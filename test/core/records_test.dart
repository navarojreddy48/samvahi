import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/core/money/paise.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/groups/groups_repository.dart';

import '../support.dart';

Matcher refuses(RuleCode c, [int? limit]) => throwsA(isA<RuleRefused>().having((e) => e.code, 'code', c).having((e) => e.limit, 'limit', limit));

void main() {
  late PrivateDatabase db;
  late DebtsRepository debts;
  late GroupsRepository groups;
  setUp(() {
    db = PrivateDatabase(NativeDatabase.memory(setup: (d) => unlockDatabase(d, newDatabaseKey())));
    debts = DebtsRepository(db, testClock);
    groups = GroupsRepository(db, testClock);
  });
  tearDown(() => db.close());
  DebtInput lent(int a, {String who = 'Dev', String date = '2026-12-01', String? due, String note = ''}) => DebtInput(lent: true, person: who, amount: a, date: date, dueDate: due, note: note);
  Future<DebtDetail> debt(int id) async => (await debts.watchOne(tid(id)).first)!;

  group('Private debts', () {
    test('FR-11: 2,000 lent, 750 repaid leaves 1,250; 1,250.01 is refused', () async {
      await debts.add(tid(1), lent(200000));
      await debts.repay(tid(2), tid(1), 75000, '2026-12-20');
      expect((await debt(1)).summary.left, 125000);
      await expectLater(debts.repay(tid(3), tid(1), 125001, '2026-12-20'), refuses(RuleCode.moreThanOwed, 125000));
      await debts.repay(tid(3), tid(1), 125000, '2026-12-20');
      expect((await debt(1)).summary.left, 0);
      await expectLater(debts.repay(tid(4), tid(1), 1, '2026-12-20'), refuses(RuleCode.moreThanOwed, 0));
    });
    test('BR-06, BR-09: saving twice has one effect; other content under the same ID is refused', () async {
      await Future.wait([debts.add(tid(1), lent(5000)), debts.add(tid(1), lent(5000))]);
      await Future.wait([for (var i = 0; i < 10; i++) debts.repay(tid(2), tid(1), 1000, '2026-12-20')]);
      expect((await debt(1)).summary.left, 4000);
      await expectLater(debts.add(tid(1), lent(6000)), refuses(RuleCode.reusedId));
      await expectLater(debts.repay(tid(2), tid(1), 1001, '2026-12-20'), refuses(RuleCode.reusedId));
    });
    test('repayments at the same moment never exceed the debt', () async {
      await debts.add(tid(1), lent(60000));
      final r = await Future.wait([for (var i = 0; i < 20; i++) debts.repay(tid(100 + i), tid(1), 40000, '2026-12-20').then((_) => 1, onError: (_) => 0)]);
      expect(r.reduce((a, b) => a + b), 1);
      expect((await debt(1)).summary.left, 20000);
    });
    test('FR-12, BR-17: editing keeps history; the amount cannot go below what was repaid', () async {
      await debts.add(tid(1), lent(500000));
      await debts.repay(tid(2), tid(1), 300000, '2026-12-20');
      await expectLater(debts.edit(tid(1), 1, lent(200000)), refuses(RuleCode.belowRepaid, 300000));
      expect((await debt(1)).versions, isEmpty, reason: 'a refusal changes nothing');
      await debts.editRepayment(tid(2), 1, 150000, '2026-12-20');
      await debts.edit(tid(1), 1, lent(200000));
      final d = await debt(1);
      expect(d.summary.left, 50000);
      expect([for (final v in d.versions) versionContent(v)['amount']], [500000, 300000]);
      await expectLater(debts.edit(tid(1), 1, lent(900000)), refuses(RuleCode.outdated));
    });
    test('deleting stops counting; bringing back restores it with its history', () async {
      await debts.add(tid(1), lent(5000));
      await debts.setDeleted(tid(1), deleted: true);
      expect(await debts.outstanding(lent: true), 0);
      expect((await debts.watchAll(deleted: true).first).single.debt.id, tid(1));
      await expectLater(debts.repay(tid(2), tid(1), 1, '2026-12-20'), refuses(RuleCode.notFound));
      await debts.setDeleted(tid(1), deleted: false);
      expect(await debts.outstanding(lent: true), 5000);
      expect([for (final v in (await debt(1)).versions) v.action], ['broughtBack', 'deleted']);
    });
    test('input is checked: dates, names, notes, amounts', () async {
      await expectLater(() => debts.add(tid(1), lent(1, date: '2026-12-26')), refuses(RuleCode.futureDate));
      await expectLater(() => debts.add(tid(1), lent(1, date: '2026-02-30')), refuses(RuleCode.futureDate));
      await expectLater(() => debts.add(tid(1), lent(1, due: '2026-11-30')), refuses(RuleCode.dueBeforeDate));
      await expectLater(() => debts.add(tid(1), lent(1, who: '  ')), refuses(RuleCode.textRequired));
      await expectLater(() => debts.add(tid(1), lent(1, who: 'x' * 61)), refuses(RuleCode.textTooLong));
      await expectLater(() => debts.add(tid(1), lent(0)), refuses(RuleCode.amountTooSmall));
      await expectLater(() => debts.add(tid(1), lent(maxEntry + 1)), refuses(RuleCode.amountTooLarge, maxEntry));
      await debts.add(tid(1), lent(1, who: ' A\nB ', note: "'; DROP TABLE private_debts; --"));
      expect((await debt(1)).summary.debt.person, 'A B');
    });
    test('the database itself refuses a wrong amount', () => expectLater(db.customStatement("INSERT INTO private_debts (id, lent, person, amount, date, created_at) VALUES ('x', 1, 'a', 0, '2026-01-01', 0)"), throwsException));
  });

  group('Local groups', () {
    Future<GroupDetail> open() async => (await groups.watchOne(tid(1)).first)!;
    Future<List<String>> make(List<String> others) async {
      await groups.create(tid(1), 'Trip', others);
      return [for (final p in (await open()).people) p.id];
    }

    ExpenseInput bill(String payer, int amount, Iterable<String> among) => ExpenseInput(payer: payer, amount: amount, among: among.toSet(), date: '2026-12-10', description: 'Dinner');
    Future<List<int>> balances() async => [for (final p in (await open()).ledger.positions.values) p.ledger];

    test('approved restaurant example: 2,400 for four, then 300 paid', () async {
      final p = await make(['B', 'C', 'D']);
      await groups.addExpense(tid(2), tid(1), bill(p[0], 240000, p));
      expect(await balances(), [180000, -60000, -60000, -60000]);
      await groups.addPayment(tid(3), tid(1), payer: p[1], receiver: p[0], amount: 30000, date: '2026-12-11');
      expect(await balances(), [150000, -30000, -60000, -60000]);
      await expectLater(groups.addPayment(tid(4), tid(1), payer: p[1], receiver: p[0], amount: 30001, date: '2026-12-11'), refuses(RuleCode.moreThanOwed, 30000));
      await expectLater(groups.addPayment(tid(4), tid(1), payer: p[0], receiver: p[1], amount: 1, date: '2026-12-11'), refuses(RuleCode.moreThanOwed, 0));
      await expectLater(() => groups.addPayment(tid(4), tid(1), payer: p[1], receiver: p[1], amount: 1, date: '2026-12-11'), refuses(RuleCode.samePerson));
    });
    test('BR-25: correcting a paid bill leaves the payment and creates a credit', () async {
      final p = await make(['B', 'C', 'D']);
      await groups.addExpense(tid(2), tid(1), bill(p[0], 240000, p));
      await groups.addPayment(tid(3), tid(1), payer: p[1], receiver: p[0], amount: 60000, date: '2026-12-11');
      await groups.correctExpense(tid(2), tid(1), 1, bill(p[0], 120000, p));
      expect(await balances(), [30000, 30000, -30000, -30000]);
      final g = await open();
      expect(g.payments.single.amount, 60000);
      expect(g.versions.single.action, 'edited');
      await expectLater(groups.correctExpense(tid(2), tid(1), 1, bill(p[0], 1000, p)), refuses(RuleCode.outdated));
      await groups.removeExpense(tid(2), tid(1));
      expect(await balances(), [-60000, 60000, 0, 0]);
    });
    test('repeats have one effect; strangers and duplicate names are refused', () async {
      final p = await make(['B']);
      for (var i = 0; i < 3; i++) {
        await groups.addExpense(tid(2), tid(1), bill(p[0], 1001, p));
      }
      expect(await balances(), [500, -500]);
      await expectLater(groups.addExpense(tid(2), tid(1), bill(p[0], 1002, p)), refuses(RuleCode.reusedId));
      await expectLater(groups.addExpense(tid(5), tid(1), bill(tid(99), 1002, p)), refuses(RuleCode.notAMember));
      await expectLater(groups.addPerson(tid(6), tid(1), ' b '), refuses(RuleCode.duplicateName));
      await expectLater(() => groups.create(tid(7), 'x', ['Ann', 'ann']), refuses(RuleCode.duplicateName));
    });
    test('400 random steps: shares and balances always add up, and suggestions clear everyone', () async {
      final r = Random(3), p = await make(['B', 'C', 'D', 'E']);
      for (var i = 0; i < 400; i++) {
        final g = await open(), who = ([...p]..shuffle(r)).take(1 + r.nextInt(5)), live = g.expenses.where((e) => e.voidedAt == null).toList();
        try {
          switch (r.nextInt(6)) {
            case 0 || 1:
              await groups.addExpense(tid(1000 + i), tid(1), bill(p[r.nextInt(5)], 1 + r.nextInt(99999), who));
            case 2 when live.isNotEmpty:
              final e = live[r.nextInt(live.length)];
              await groups.correctExpense(e.id, tid(1), e.version, bill(p[r.nextInt(5)], 1 + r.nextInt(99999), who));
            case 3 when live.isNotEmpty:
              await groups.removeExpense(live[r.nextInt(live.length)].id, tid(1));
            case 4:
              final s = g.ledger.suggestions();
              if (s.isNotEmpty) await groups.addPayment(tid(1000 + i), tid(1), payer: s.first.from, receiver: s.first.to, amount: 1 + r.nextInt(s.first.amount), date: '2026-12-11');
            default:
              final t = g.payments.where((t) => t.voidedAt == null).toList();
              if (t.isNotEmpty) await groups.removePayment(t[r.nextInt(t.length)].id, tid(1));
          }
        } on RuleRefused {
          // Too small to split. Nothing changed.
        }
        expect((await open()).ledger.brokenRule(), isNull, reason: 'step $i');
      }
      for (final (i, s) in (await open()).ledger.suggestions().indexed) {
        await groups.addPayment(tid(5000 + i), tid(1), payer: s.from, receiver: s.to, amount: s.amount, date: '2026-12-11');
      }
      expect(await balances(), [0, 0, 0, 0, 0]);
    });
  });
}
