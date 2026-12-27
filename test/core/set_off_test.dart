import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/mutual/mutual.dart';

DebtSummary debt(String id, int rupees, {required bool lent, required String date, String person = 'Gowtham', int repaid = 0}) =>
    DebtSummary(PrivateDebt(id: id, lent: lent, person: person, amount: rupees * 100, date: date, note: '', createdAt: 1, version: 1), repaid * 100);

Map<String, int> left(List<DebtSummary> debts) => {for (final d in debts) d.debt.id: d.left ~/ 100};

void main() {
  test('500 borrowed and then 700 lent leaves only the 200 difference', () {
    final off = setOffBothWays([debt('b', 500, lent: false, date: '2026-12-01'), debt('l', 700, lent: true, date: '2026-12-05')]);
    expect(left(off.debts), {'b': 0, 'l': 200});
  });

  test('the oldest entries are used first, after repayments, and only for the same person', () {
    final off = setOffBothWays([
      debt('new', 300, lent: true, date: '2026-12-09'),
      debt('old', 300, lent: true, date: '2026-12-01', repaid: 100),
      debt('b', 250, lent: false, date: '2026-12-05', person: ' gowtham '),
      debt('other', 900, lent: false, date: '2026-12-05', person: 'Asha'),
    ]);
    expect(left(off.debts), {'new': 250, 'old': 0, 'b': 0, 'other': 900});
  });

  test('a linked person\'s shared money is set off against what is kept privately', () {
    final a = SharedAccount('s1')
      ..loan = true
      ..me = 'p1'
      ..other = 'p2';
    a.entries.add(const SharedEntry(id: 'e', owner: 'p1', kind: 'received', state: 'confirmed', paise: 70000, by: 'p1', date: '2026-12-05'));
    const saved = [Contact(id: 'c', name: 'Gowtham', link: 's1', createdAt: 1)];
    final off = setOffBothWays([debt('b', 500, lent: false, date: '2026-12-01')], saved, [a]);
    expect(left(off.debts), {'b': 0});
    expect(off.loans['s1'], (20000, 0));
  });
}
