import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/features/account/account.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/groups/groups_repository.dart';
import 'package:samvahi/features/groups/share_group.dart';
import 'package:samvahi/features/mutual/mutual.dart';

import '../support.dart';
import 'harness.dart';
import 'shared_test.dart';

/// The downloaded data, without the file it is normally kept in.
class Downloaded extends Loaded {
  Downloaded(super.server);
  @override
  Future<void> refresh() async {}
}

class GroupServer extends FakeServer {
  @override
  Future<Map<String, Object?>> call(String function, Map<String, Object?> input) async {
    final answer = await super.call(function, input);
    if (function == 'create_group') return {...answer, 'scope_id': 'g1', 'member_id': 'me'};
    if (function == 'add_guest') return {...answer, 'member_id': 'member-${input['p_name']}'};
    return answer;
  }
}

void main() {
  testWidgets('a phone group with a linked person moves to the account with its bills and payments', (t) async {
    // No return links arrive in a test.
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('com.llfbandit.app_links/events'), (_) async => null);
    final server = GroupServer()..loan = true;
    final app = TestApp(t);
    await app.start(filled: false, more: [
      signInProvider.overrideWithValue(server),
      sharedProvider.overrideWith(() => Downloaded(server)),
      accountProvider.overrideWith(() => Signed((email: 'invented@example.com', failed: false, unavailable: false, profile: Profile.ready, ended: false, othersSignedOut: null))),
    ]);
    await DebtsRepository(app.db, testClock).setLink(tid(1), 'Ravi', 's1');
    final groups = GroupsRepository(app.db, testClock);
    await groups.create(tid(2), 'Trip', ['Ravi', 'Meena']);
    final people = await (app.db.select(app.db.localPeople)..orderBy([(p) => OrderingTerm.asc(p.joinOrder)])).get();
    await groups.addExpense(tid(3), tid(2), ExpenseInput(payer: people[0].id, amount: 30000, among: {for (final p in people) p.id}, date: '2026-12-20', time: '18:45', description: 'Dinner'));
    await groups.addPayment(tid(4), tid(2), payer: people[1].id, receiver: people[0].id, amount: 10000, date: '2026-12-21', time: '09:05');

    await app.open('/groups/local/${tid(2)}');
    expect(find.text('Linked with you: Ravi'), findsOneWidget);
    await app.tapText('Share group');
    await app.tapText('Share group'); // The question, answered.
    await app.settle();

    final sent = [for (final c in server.calls) if (c.$1 != 'register_device') c];
    expect([for (final c in sent) c.$1], containsAllInOrder(['create_group', 'add_guest', 'add_guest', 'record_expense', 'record_settlement', 'add_linked_member']));
    final bill = sent.firstWhere((c) => c.$1 == 'record_expense').$2;
    expect((bill['p_payer'], bill['p_amount'], bill['p_time'], bill['operation_id']), ('me', '30000', '18:45', tid(3)));
    final payment = sent.firstWhere((c) => c.$1 == 'record_settlement').$2;
    expect((payment['p_payer'], payment['p_receiver'], payment['p_time']), ('member-Ravi', 'me', '09:05'));
    final linked = sent.firstWhere((c) => c.$1 == 'add_linked_member').$2;
    expect((linked['p_account'], linked['p_guest']), ('s1', 'member-Ravi'));
    final kept = (await app.db.select(app.db.localGroups).get()).single;
    expect(kept.deletedAt, isNotNull, reason: 'the phone copy is kept, and no longer counted');
    await app.stop();
  });

  test('a payment above what is now owed keeps the group on the phone', () async {
    final phone = TestPhone();
    addTearDown(phone.close);
    final db = await phone.sets().open(), groups = GroupsRepository(db, testClock);
    await groups.create(tid(2), 'Trip', ['Ravi']);
    final people = (await groups.watchOne(tid(2)).first)!.people, me = people[0].id, ravi = people[1].id;
    await groups.addExpense(tid(3), tid(2), ExpenseInput(payer: me, amount: 20000, among: {me, ravi}, date: '2026-12-20', description: 'Dinner'));
    await groups.addPayment(tid(4), tid(2), payer: ravi, receiver: me, amount: 10000, date: '2026-12-21');
    expect(canShare((await groups.watchOne(tid(2)).first)!), isTrue);
    await groups.removeExpense(tid(3), tid(2));
    expect(canShare((await groups.watchOne(tid(2)).first)!), isFalse);
    await db.close();
  });
}
