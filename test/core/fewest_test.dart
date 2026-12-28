import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/money/paise.dart';
import 'package:samvahi/core/money/group_ledger.dart';

Matcher refuses(RuleCode c) => throwsA(isA<RuleRefused>().having((e) => e.code, 'code', c));

void main() {
  test('typed sums and differences are added up, and only the result must be an amount', () {
    expect(parseRupees('250+120'), 37000);
    expect(parseRupees('1,000 - 250.50'), 74950);
    expect(parseRupees('100+20−5'), 11500);
    for (final t in ['250+', '+250', '-5', '5++5', '2x3']) {
      expect(() => parseRupees(t), refuses(RuleCode.amountInvalid), reason: t);
    }
    expect(() => parseRupees('5-5'), refuses(RuleCode.amountTooSmall));
    expect(() => parseRupees('10000000+1'), refuses(RuleCode.amountTooLarge));
  });

  test('people whose amounts cancel out settle apart, in fewer payments', () {
    // A is owed 600, D 400; B owes 500, C 400, E 100. D and C cancel out, so three payments do what took four.
    final ledger = GroupLedger(
      order: ['A', 'B', 'C', 'D', 'E'],
      expenses: [
        LedgerExpense(payer: 'A', disputedBy: {}, shares: {'B': 50000, 'E': 10000}),
        LedgerExpense(payer: 'D', disputedBy: {}, shares: {'C': 40000}),
      ],
      payments: [],
    );
    final ways = ledger.suggestions();
    expect(ways.length, 3);
    final left = {for (final p in ledger.order) p: ledger.positions[p]!.confirmed};
    for (final s in ways) {
      left[s.from] = left[s.from]! + s.amount;
      left[s.to] = left[s.to]! - s.amount;
    }
    expect(left.values, everyElement(0));
  });
}
