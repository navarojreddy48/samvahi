import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/money/group_ledger.dart';
import 'package:samvahi/core/money/paise.dart';

Matcher refuses(RuleCode c) => throwsA(isA<RuleRefused>().having((e) => e.code, 'code', c));

const abcd = ['A', 'B', 'C', 'D'];
Map<String, int> split(int t, String payer, String who, [String order = 'ABCD']) =>
    splitEqually(t, payer: payer, among: who.split('').toSet(), order: order.split(''));

/// Rupee positions as [ledger, held, confirmed], in the order A, B, C, D.
List<List<int>> show(GroupLedger g) => [
  for (final f in <int Function(Position)>[(p) => p.ledger, (p) => p.disputed, (p) => p.confirmed])
    [for (final p in g.positions.values) f(p) ~/ 100],
];

void main() {
  group('Amounts, BR-01 to BR-03, BR-08', () {
    test('reads exact paise', () {
      const cases = {'125.75': 12575, '0.01': 1, '1': 100, '1.5': 150, '₹2,000.00': 200000, '1,00,00,000': maxEntry, '10000000.00': maxEntry, '007': 700, '1,234': 123400, '100,000': 10000000, '12,34,567.5': 123456750, ' 12 ': 1200};
      cases.forEach((t, p) => expect(parseRupees(t), p, reason: t));
    });
    test('refuses anything else instead of rounding', () {
      for (final t in ['', '.', '1.', '.5', '125.755', '-5', '+5', '1e3', '1 000', '1,2', '1,25', '12,34', '1,25,00', '1,234,5', ',100', '१२', 'NaN', '0x10', '1.2.3']) {
        expect(() => parseRupees(t), refuses(RuleCode.amountInvalid), reason: t);
      }
      expect(() => parseRupees('0'), refuses(RuleCode.amountTooSmall));
      expect(() => parseRupees('0.00'), refuses(RuleCode.amountTooSmall));
      expect(() => parseRupees('10000000.01'), refuses(RuleCode.amountTooLarge));
      expect(() => parseRupees('9' * 40), refuses(RuleCode.amountTooLarge));
    });
    test('writes Indian grouping', () {
      const cases = {1: '₹0.01', 100: '₹1.00', 99999: '₹999.99', 100000: '₹1,000.00', 1234567800: '₹1,23,45,678.00', maxEntry: '₹1,00,00,000.00', 12345600: '₹1,23,456.00'};
      cases.forEach((p, t) => expect(formatRupees(p), t));
    });
    test('writing and reading give the same amount, 20,000 random values', () {
      final r = Random(7);
      for (var i = 0; i < 20000; i++) {
        final p = 1 + r.nextInt(maxEntry);
        expect(parseRupees(formatRupees(p)), p);
      }
    });
    test('total limit is refused before it can overflow', () {
      expect(checkTotal(maxTotal), maxTotal);
      expect(() => checkTotal(maxTotal + 1), refuses(RuleCode.totalTooLarge));
      expect(() => checkTotal(-maxTotal - 1), refuses(RuleCode.totalTooLarge));
      LedgerExpense e() => const LedgerExpense(payer: 'A', shares: {'B': maxEntry});
      expect(GroupLedger(order: ['A', 'B'], expenses: [for (var i = 0; i < 1000000; i++) e()], payments: []).positions['A']!.ledger, maxTotal);
      expect(() => GroupLedger(order: ['A', 'B'], expenses: [for (var i = 0; i < 1000001; i++) e()], payments: []), refuses(RuleCode.totalTooLarge));
    });
  });

  group('Splitting, BR-10', () {
    test('approved examples', () {
      expect(split(10000, 'B', 'ABC', 'ABC'), {'B': 3334, 'A': 3333, 'C': 3333});
      expect(split(10001, 'C', 'ABC', 'ABC'), {'C': 3334, 'A': 3334, 'B': 3333});
      expect(split(10000, 'D', 'ABC'), {'A': 3334, 'B': 3333, 'C': 3333});
      expect(() => split(2, 'A', 'ABC'), refuses(RuleCode.splitTooSmall));
      expect(() => split(100, 'A', 'AZ'), refuses(RuleCode.notAMember));
    });
    test('20,000 random splits add up', () {
      final r = Random(11);
      for (var i = 0; i < 20000; i++) {
        final n = 1 + r.nextInt(20), order = [for (var j = 0; j <= n; j++) 'p$j'], t = n + r.nextInt(maxEntry - n);
        final s = splitEqually(t, payer: order[r.nextInt(n + 1)], among: ([...order]..shuffle(r)).take(n).toSet(), order: order);
        expect(s.values.reduce((a, b) => a + b), t);
        expect(s.values.reduce(max) - s.values.reduce(min), lessThanOrEqualTo(1));
      }
    });
  });

  group('Disputes, BR-12: the ten approved examples', () {
    GroupLedger g({int total = 240000, Set<String> by = const {}, List<LedgerPayment> pay = const [], List<LedgerExpense> more = const []}) => GroupLedger(
      order: abcd,
      expenses: [LedgerExpense(payer: 'A', shares: split(total, 'A', 'ABCD'), disputedBy: by), ...more],
      payments: pay,
    );
    LedgerPayment b(int a, [PaymentState s = PaymentState.counted]) => LedgerPayment(payer: 'B', receiver: 'A', amount: a, state: s);
    void want(String name, GroupLedger x, List<int> l, List<int> h, List<int> c) => test(name, () {
      expect(show(x), [l, h, c]);
      expect(x.brokenRule(), isNull);
    });
    want('1 C disputes before paying', g(by: {'C'}), [1800, -600, -600, -600], [600, 0, -600, 0], [1200, -600, 0, -600]);
    want('2 B pays 300, then disputes', g(by: {'B'}, pay: [b(30000)]), [1500, -300, -600, -600], [300, -300, 0, 0], [1200, 0, -600, -600]);
    want('3 B pays 600, then disputes', g(by: {'B'}, pay: [b(60000)]), [1200, 0, -600, -600], [0, 0, 0, 0], [1200, 0, -600, -600]);
    want('4 B and C dispute', g(by: {'B', 'C'}), [1800, -600, -600, -600], [1200, -600, -600, 0], [600, 0, 0, -600]);
    want('5 B withdraws', g(by: {'C'}), [1800, -600, -600, -600], [600, 0, -600, 0], [1200, -600, 0, -600]);
    want('7 payer disputes after B paid', g(by: {'A'}, pay: [b(60000)]), [1200, 0, -600, -600], [1200, 0, -600, -600], [0, 0, 0, 0]);
    want('8 corrected during a dispute', g(total: 200000, by: {'C'}), [1500, -500, -500, -500], [500, 0, -500, 0], [1000, -500, 0, -500]);
    want('9 held from another creditor', g(by: {'C'}, more: [const LedgerExpense(payer: 'D', shares: {'A': 180000})]), [0, -600, -600, 1200], [0, 0, -600, 600], [0, -600, 0, 600]);
    want('10 credit from a correction', g(total: 120000, pay: [b(60000)]), [300, 300, -300, -300], [0, 0, 0, 0], [300, 300, -300, -300]);
    test('6 a waiting payment reserves, and a dispute never asks for it again', () {
      final x = g(by: {'B'}, pay: [b(60000, PaymentState.waiting)]);
      expect(x.positions['B']!.ledger, -60000);
      expect(x.available('B', 'A'), 0);
      expect(x.suggestions().where((s) => s.from == 'B'), isEmpty);
    });
    test('payer dispute leaves no suggestion', () => expect(g(by: {'A'}, pay: [b(60000)]).suggestions(), isEmpty));
    test('BR-14 reservation: 600 owed, 400 waiting, 200 left', () => expect(g(pay: [b(40000, PaymentState.waiting)]).available('B', 'A'), 20000));
    test('a payment a guest denies is held, not demanded again', () {
      final x = g(pay: [b(60000, PaymentState.disputed)]);
      expect([x.positions['B']!.ledger, x.positions['B']!.confirmed], [-60000, 0]);
    });
  });

  test('BR-13: A owes B, B owes C: A pays C', () {
    final s = GroupLedger(order: abcd.sublist(0, 3), expenses: const [
      LedgerExpense(payer: 'B', shares: {'A': 50000}),
      LedgerExpense(payer: 'C', shares: {'B': 50000}),
    ], payments: const []).suggestions();
    expect([for (final x in s) (x.from, x.to, x.amount)], [('A', 'C', 50000)]);
  });

  test('BR-24 holds for 6,000 random groups, and suggestions clear them', () {
    for (var seed = 0; seed < 6000; seed++) {
      final r = Random(seed), order = [for (var i = 0; i < 2 + r.nextInt(6); i++) 'p$i'];
      String any() => order[r.nextInt(order.length)];
      final expenses = <LedgerExpense>[], payments = <LedgerPayment>[];
      GroupLedger now() => GroupLedger(order: order, expenses: [...expenses], payments: [...payments]);
      for (var i = 0; i < 12; i++) {
        final amount = [1, 2, 99, 33333, maxEntry, 1 + r.nextInt(1000000)][r.nextInt(6)];
        if (r.nextInt(3) < 2) {
          final who = ([...order]..shuffle(r)).take(1 + r.nextInt(order.length)).toSet();
          if (who.length > amount) continue;
          expenses.add(LedgerExpense(payer: any(), shares: splitEqually(amount, payer: any(), among: who, order: order), disputedBy: {if (r.nextInt(3) == 0) any()}));
        } else {
          final g = now(), p = any(), q = any(), most = p == q ? 0 : g.available(p, q);
          if (most > 0) payments.add(LedgerPayment(payer: p, receiver: q, amount: 1 + r.nextInt(most), state: PaymentState.values[r.nextInt(3)]));
        }
        final g = now(), sug = g.suggestions();
        expect(g.brokenRule(), isNull, reason: 'seed $seed');
        expect(sug.length, lessThan(order.length), reason: 'seed $seed');
        for (final s in sug) {
          expect(s.amount, lessThanOrEqualTo(-g.positions[s.from]!.confirmed), reason: 'seed $seed');
          expect(s.amount, lessThanOrEqualTo(g.positions[s.to]!.confirmed), reason: 'seed $seed');
        }
        if (expenses.every((e) => e.disputedBy.isEmpty) && payments.every((t) => t.state == PaymentState.counted)) {
          final after = GroupLedger(order: order, expenses: expenses, payments: [...payments, for (final s in sug) LedgerPayment(payer: s.from, receiver: s.to, amount: s.amount)]);
          expect(after.positions.values.every((p) => p.ledger == 0), isTrue, reason: 'seed $seed');
        }
      }
    }
  });
}
