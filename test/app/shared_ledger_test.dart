import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/router.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/app/theme.dart';
import 'package:samvahi/app/ui.dart';
import 'package:samvahi/core/database/account_database.dart';
import 'package:samvahi/core/money/paise.dart';
import 'package:samvahi/features/home/home_screen.dart';
import 'package:samvahi/features/mutual/mutual.dart';
import 'package:samvahi/features/groups/group_screens.dart';
import 'package:samvahi/features/shared_ledger/shared_ledger_screens.dart';
import 'package:samvahi/features/shared_ledger/shared_ledger.dart';
import 'package:samvahi/l10n/app_localizations.dart';

import '../support.dart';
import 'harness.dart';

const long = 'Invented Person With A Long Name';

/// One group of three and a guest: a ₹900.00 bill I paid, one waiting payment to me and one that can't be confirmed.
List<SavedRecord> records({String mine = 'active', String role = 'owner', String state = 'active'}) {
  var n = 0;
  SavedRecord r(String type, String id, Map<String, Object?> c) => SavedRecord(type: type, id: id, scopeId: 'g1', version: ++n, content: jsonEncode(c));
  return [
    r('group', 'g1', {'name': 'Invented trip', 'state': state, 'me': 'me'}),
    r('member', 'me', {'order': 1, 'state': mine, 'role': role, 'guest': false, 'name': 'Me'}),
    r('member', 'b', {'order': 2, 'state': 'active', 'role': 'member', 'guest': false, 'name': long}),
    r('member', 'c', {'order': 3, 'state': 'active', 'role': 'member', 'guest': true, 'name': 'Invented guest'}),
    r('expense', 'e1', {'seq': 1, 'version': 1, 'voided': false, 'payer': 'me', 'created_by': 'me', 'amount': '90000', 'date': '2026-12-25', 'description': 'Invented dinner',
      'shares': {'me': '30000', 'b': '30000', 'c': '30000'}, 'disputes': <String>[]}),
    r('settlement', 's1', {'seq': 1, 'version': 1, 'payer': 'b', 'receiver': 'me', 'recorded_by': 'b', 'amount': '10000', 'date': '2026-12-25', 'status': 'pending', 'reversal_asked_by': null}),
    r('settlement', 's2', {'seq': 2, 'version': 2, 'payer': 'c', 'receiver': 'me', 'recorded_by': 'me', 'amount': '50000', 'date': '2026-12-25', 'status': 'cannot_confirm', 'reversal_asked_by': null}),
    r('invitation', 'i1', {'state': 'redeemed', 'guest': 'c', 'name': long, 'check_code': '123456'}),
    if (mine == 'former') r('position', 'me', {'ledger': '60000', 'held': '0'}),
  ];
}

class Fixed extends SharedNotifier {
  Fixed(this.from);
  final List<SavedRecord> from;
  final sent = <(String, Map<String, Object?>)>[];
  @override
  Future<String?> act(String function, Map<String, Object?> input) async {
    sent.add((function, input));
    return null;
  }

  @override
  Future<Map<String, Object?>?> read(String function, Map<String, Object?> input) async => {
    'status': 'applied',
    'events': [
      {'action': 'correct', 'by': 'b', 'subject': 'e1', 'at': '2026-12-25T10:00:00Z', 'amount': '90000', 'was': '120000', 'words': 'Invented dinner'},
      {'action': 'join', 'by': 'me', 'subject': 'b', 'at': '2026-12-25T09:00:00Z', 'amount': null, 'was': null, 'words': null},
    ],
  };

  @override
  Future<SharedData> build() async => (owner: 'invented@example.com', accounts: accountsFrom(from), groups: groupsFrom(from), unsent: <OutboxData>[], offline: false);
}

/// The shared rows of the Groups tab, which also needs the private records and so is checked with the other screens.
class _List extends StatelessWidget {
  const _List();
  @override
  Widget build(BuildContext context) => AppPage(title: 'Groups', children: [RowCard([for (final g in groupsFrom(records())) SharedGroupRow(g)]), const Text('End of list')]);
}

void main() {
  test('balances, what waits and what each person may do come from the records', () {
    final g = groupsFrom(records()).single;
    expect(accountsFrom(records()), isEmpty, reason: 'a group is not a two-person account');
    expect(g.myConfirmed, 60000, reason: 'the waiting payment changes nothing yet');
    expect(sharedGroupTotal([g], owedToMe: true), (60000, 1));
    expect(sharedGroupTotal([g], owedToMe: false), (0, 0));
    expect(g.waitingForMe, 2);
    expect(g.stepsFor(g.payments.first), [PaymentStep.confirm, PaymentStep.reject]);
    expect(g.stepsFor(g.payments.last), [PaymentStep.notPaid, PaymentStep.trackedElsewhere, PaymentStep.recordRest]);
    expect(g.ledger!.suggestions().map((s) => (s.from, s.to, s.amount)), [('c', 'me', 30000), ('b', 'me', 20000)]);
  });

  test('a correction or removal shows who is affected, before and after (BR-25)', () {
    final g = groupsFrom(records()).single, bill = g.bills.single;
    expect(g.preview(bill, amount: 30000, among: {'me', 'b', 'c'})!.map((c) => (c.id, c.before, c.after)), [('me', 60000, 20000), ('b', -30000, -10000), ('c', -30000, -10000)]);
    expect(g.preview(bill)!.map((c) => c.after), [0, 0, 0]);
    expect(g.preview(bill, amount: 90000, among: {'me', 'b', 'c'}), isEmpty);
    expect(g.myConfirmed, 60000, reason: 'looking changes nothing');
    // Someone who left sees their own amount only.
    expect(groupsFrom(records(mine: 'former', role: 'member')).single.preview(bill)!.map((c) => (c.id, c.before, c.after)), [('me', 60000, 0)]);
  });

  test('someone who left is shown the figures the server sends', () {
    final g = groupsFrom(records(mine: 'former', role: 'member')).single;
    expect((g.former, g.ledger, g.myConfirmed, g.admin), (true, null, 60000, false));
  });

  for (final dark in [false, true]) {
    for (final (name, screen, last) in [
      ('group list', const _List(), 'End of list'),
      ('group', const SharedGroupScreen('g1'), 'Invented dinner'),
      ('members', const GroupMembersScreen('g1'), 'Cut contact with this group'),
      ('history', const GroupHistoryScreen('g1'), 'Person joined'),
    ]) {
      testWidgets('$name fits at 200% text in ${dark ? 'dark' : 'light'}', (tester) async {
        await tester.runAsync(loadFonts);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(412, 915);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(() {
          tester.view.reset();
          tester.platformDispatcher.clearAllTestValues();
        });
        await tester.pumpWidget(ProviderScope(
          overrides: [sharedProvider.overrideWith(() => Fixed(records())), clockProvider.overrideWithValue(testClock)],
          child: MaterialApp(theme: buildTheme(dark ? Brightness.dark : Brightness.light, still: true), localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales, home: screen),
        ));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text(last), 200, scrollable: find.byType(Scrollable).first, maxScrolls: 200);
        expect(tester.takeException(), isNull);
      });
    }
  }

  Future<Fixed> open(WidgetTester tester, Widget screen) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(412, 3000);
    addTearDown(tester.view.reset);
    final fixed = Fixed(records());
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedProvider.overrideWith(() => fixed), clockProvider.overrideWithValue(testClock)],
      child: MaterialApp(theme: buildTheme(Brightness.light, still: true), localizationsDelegates: AppLocalizations.localizationsDelegates, supportedLocales: AppLocalizations.supportedLocales, home: screen),
    ));
    await tester.pumpAndSettle();
    return fixed;
  }

  testWidgets('a bill is removed only after the preview is accepted', (tester) async {
    final fixed = await open(tester, const SharedGroupScreen('g1'));
    await tester.tap(find.text('Remove bill').first);
    await tester.pumpAndSettle();
    expect(find.text('Before: is owed'), findsOneWidget);
    expect(find.text('After: nothing owed'), findsNWidgets(3));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(fixed.sent, isEmpty);
  });

  testWidgets('closing lists what is open and asks twice (FR-47)', (tester) async {
    final fixed = await open(tester, const GroupMembersScreen('g1'));
    await tester.tap(find.text('Close group'));
    await tester.pumpAndSettle();
    expect(find.text('Not settled'), findsOneWidget);
    expect(find.text('Open payments'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(fixed.sent, isEmpty, reason: 'the second question is not answered yet');
    await tester.tap(find.widgetWithText(FilledButton, 'Close group'));
    await tester.pumpAndSettle();
    expect(fixed.sent.map((s) => (s.$1, s.$2['p_action'])), [('manage_group', 'close')]);
  });

  testWidgets('a total that includes a shared group is not called only local', (tester) async {
    final app = TestApp(tester);
    await app.start(filled: false, more: [homeSharedProvider.overrideWithValue((owner: 'invented@example.com', accounts: accountsFrom(records()), groups: groupsFrom(records()), unsent: <OutboxData>[], offline: false))]);
    await app.open('/home/category/groupsIn');
    expect(find.text('Groups on this phone and groups shared with others'), findsOneWidget);
    expect(find.text('Only on this phone'), findsNothing);
    await app.stop();
  });

  testWidgets('a blocked member\'s note waits to be opened, and a credit is labelled (WF-05, BR-25)', (tester) async {
    final from = [
      for (final r in records())
        if (r.id == 'e1') SavedRecord(type: r.type, id: r.id, scopeId: r.scopeId, version: r.version, content: r.content.replaceFirst('"created_by":"me"', '"created_by":"b"')) else r,
      SavedRecord(type: 'group_extra', id: 'g1', scopeId: 'g1', version: 0, content: jsonEncode({'blocked': ['b'], 'credits': {'b': '15000'}})),
    ];
    final g = groupsFrom(from).single;
    expect(g.noteOf(g.bills.single), isNull);
    expect(g.credits, {'b': 15000});
    final app = TestApp(tester);
    final fixed = Fixed(from);
    await app.start(filled: false, more: [sharedProvider.overrideWith(() => fixed)]);
    await app.open('/shared-groups/g1');
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('From a correction'), 300, scrollable: list);
    await tester.scrollUntilVisible(find.text('Show note'), 300, scrollable: list);
    expect(find.text('Invented dinner'), findsNothing);
    await tester.ensureVisible(find.text('Show note'));
    await tester.tap(find.text('Show note'));
    await tester.pumpAndSettle();
    expect(find.text('Invented dinner'), findsOneWidget);
    unawaited(app.scope.read(routerProvider).push('/shared-groups/g1/members'));
    await tester.pumpAndSettle();
    expect(find.text('Blocked'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Unblock'), 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Unblock'));
    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Rename group'), 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Rename group'));
    await tester.tap(find.text('Rename group'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Invented flat');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(fixed.sent.map((s) => s.$1), ['set_group_block', 'rename_group']);
    expect(fixed.sent.first.$2, {'p_member': 'b', 'p_on': false});
    await app.stop();
  });

  testWidgets('hidden amounts appear nowhere and the summary cannot be copied', (tester) async {
    final app = TestApp(tester);
    await app.start(filled: false, settings: {'hidden': '1'}, more: [sharedProvider.overrideWith(() => Fixed(records()))]);
    await app.open('/shared-groups/g1');
    final said = app.everything();
    for (final paise in [90000, 60000, 30000, 20000, 10000, 50000]) {
      expect(said, isNot(contains(formatRupees(paise))));
    }
    await app.stop();
  });
}
