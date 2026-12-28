import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/features/mutual/mutual.dart';

void main() {
  // They lent me 500 and it is approved: I owe them 500.
  final a = SharedAccount('a')
    ..me = 'me'
    ..other = 'them'
    ..loan = true
    ..entries.add(const SharedEntry(id: 'e', owner: 'them', by: 'them', kind: 'received', paise: 50000, date: '2026-12-01', state: 'confirmed'));
  const owed = (0, 50000);

  test('money sent pays back what is owed, and is a new loan only when it is more than that', () {
    expect(moneyMoved(a, owed, sent: true, paise: 30000), (owner: 'them', kind: 'returned'));
    expect(moneyMoved(a, owed, sent: true, paise: 70000), (owner: 'me', kind: 'received'));
  });

  test('money received is their loan when they owe nothing', () {
    expect(moneyMoved(a, owed, sent: false, paise: 100), (owner: 'them', kind: 'received'));
  });
}
