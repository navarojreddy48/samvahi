import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/record_copy.dart';

Map<String, Object?> debt(String id, int amount, int version) => {'id': id, 'amount': amount, 'version': version};

void main() {
  test('records from two phones are put together, the later change winning', () {
    final server = {
      'private_debts': [debt('a', 100, 2), debt('b', 100, 1)],
      'private_repayments': [
        {'id': 'r1', 'debt_id': 'a', 'amount': 10, 'version': 1},
      ],
      'local_expenses': [debt('e', 300, 3)],
      'local_shares': [
        {'expense_id': 'e', 'person_id': 'p1', 'amount': 300},
      ],
    };
    final here = {
      'private_debts': [debt('a', 500, 1), debt('b', 200, 1), debt('c', 700, 1)],
      'local_expenses': [debt('e', 400, 2)],
      'local_shares': [
        {'expense_id': 'e', 'person_id': 'p1', 'amount': 200},
        {'expense_id': 'e', 'person_id': 'p2', 'amount': 200},
      ],
    };
    final merged = mergeRecords(server, here);
    expect({for (final d in merged['private_debts']!) d['id']: d['amount']}, {'a': 100, 'b': 200, 'c': 700});
    expect(merged['private_repayments'], hasLength(1));
    // The server's bill won, so its shares come with it and none of this phone's.
    expect(merged['local_expenses']!.single['amount'], 300);
    expect(merged['local_shares']!.single['amount'], 300);
  });

  test('a copy written by a newer version is not read', () {
    expect(() => decodeRecords('{"format":1,"schema":99,"tables":{}}', 3), throwsA(isA<NewerRecords>()));
    expect(decodeRecords(encodeRecords({}, 3), 3).values.every((r) => r.isEmpty), true);
  });
}
