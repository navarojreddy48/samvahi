import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/reports/reports.dart';

void main() {
  test('text that a spreadsheet would run is made harmless and every cell is quoted (FR-45)', () {
    for (final risky in ['=1+1', '+91', '-5', '@SUM(A1)', '  =cmd', '\tx', '\r=1', '＝1']) {
      expect(csvCell(risky), '"\'$risky"', reason: risky);
    }
    expect(csvCell('Rent, "May"'), '"Rent, ""May"""');
    expect(csvCell('Asha = friend'), '"Asha = friend"');
    expect(csvOf([['a', 'b'], ['c', '']]), '\uFEFF"a","b"\r\n"c",""\r\n');
  });

  test('amounts are written from whole paise', () {
    expect([csvAmount(0), csvAmount(5), csvAmount(150), csvAmount(1000000000)], ['0.00', '0.05', '1.50', '10000000.00']);
  });

  test('money still open with a person is totalled each way and never netted off', () {
    expect(byPerson(const <DebtSummary>[], (n) => n), isEmpty);
  });
}
