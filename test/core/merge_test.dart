// What one phone removed must not come back when its records are put together with another phone's.
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/core/database/record_copy.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/groups/groups_repository.dart';

import '../support.dart';

void main() {
  late TestPhone a, b;
  late PrivateDatabase one, two;
  var now = testNow;
  DateTime clock() => now = now.add(const Duration(seconds: 1));

  setUp(() async {
    a = TestPhone();
    b = TestPhone();
    one = await a.sets().open();
    two = await b.sets().open();
    await fillSample(one);
    await writeRecords(two, await readRecords(one));
  });
  tearDown(() async {
    await one.close();
    await two.close();
    await a.close();
    await b.close();
  });

  /// Phone [one]'s copy is on the server, phone [two] has changes of its own. The result must be sound either way round.
  Future<List<Records>> merged() async {
    final x = await readRecords(one), y = await readRecords(two);
    final out = [mergeRecords(x, y), mergeRecords(y, x)];
    for (final r in out) {
      await checkSnapshot(one, r);
    }
    return out;
  }

  Map<String, Object?> row(Records r, String table, String id) => r[table]!.singleWhere((x) => x['id'] == id);
  bool has(Records r, String table, String id) => r[table]!.any((x) => x['id'] == id);

  test('a deleted debt stays deleted, and one brought back later stays back', () async {
    await DebtsRepository(one, clock).setDeleted(tid(1), deleted: true);
    for (final r in await merged()) {
      expect(row(r, 'private_debts', tid(1))['deleted_at'], isNotNull);
      expect(r['reminders']!.where((x) => x['debt_id'] == tid(1)), isEmpty);
    }
    await writeRecords(two, (await merged()).first, replace: true);
    await DebtsRepository(two, clock).setDeleted(tid(1), deleted: false);
    for (final r in await merged()) {
      expect(row(r, 'private_debts', tid(1))['deleted_at'], isNull);
    }
  });

  test('a removed repayment, bill and payment stay removed, even against a later change', () async {
    final debts = DebtsRepository(one, clock), groups = GroupsRepository(one, clock);
    await debts.removeRepayment(tid(2));
    await groups.removeExpense(tid(11), tid(10));
    await groups.removePayment(tid(13), tid(10));
    await DebtsRepository(two, clock).editRepayment(tid(2), 1, 70000, '2026-12-20');
    for (final r in await merged()) {
      expect(row(r, 'private_repayments', tid(2))['voided_at'], isNotNull);
      expect(row(r, 'local_expenses', tid(11))['voided_at'], isNotNull);
      expect(row(r, 'local_payments', tid(13))['voided_at'], isNotNull);
    }
  });

  test('what was deleted for good does not come back from the other phone', () async {
    await DebtsRepository(one, clock).deleteForever(tid(1));
    await GroupsRepository(one, clock).deleteForever(tid(10));
    for (final r in await merged()) {
      expect((has(r, 'private_debts', tid(1)), has(r, 'local_groups', tid(10)), has(r, 'private_debts', tid(3))), (false, false, true));
      expect(r['private_repayments']!.where((x) => x['debt_id'] == tid(1)), isEmpty);
      for (final t in ['local_people', 'local_expenses', 'local_shares', 'local_payments']) {
        expect(r[t], isEmpty, reason: t);
      }
      // All that is left of them is their IDs.
      final left = r['record_versions']!.where((v) => v['parent_id'] == tid(1) || v['parent_id'] == tid(10));
      expect([for (final v in left) v['content']], ['{"forever":true}', '{"forever":true}']);
    }
  });

  test('putting a copy together with nothing changes nothing', () async {
    final x = await readRecords(one);
    expect(encodeRecords(mergeRecords(x, const {}), 3), encodeRecords(x, 3));
  });
}
