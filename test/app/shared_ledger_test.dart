import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/app/theme.dart';
import 'package:samvahi/core/database/account_database.dart';
import 'package:samvahi/core/money/paise.dart';
import 'package:samvahi/features/mutual/mutual.dart';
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
  @override
  Future<SharedData> build() async => (owner: 'invented@example.com', accounts: accountsFrom(from), groups: groupsFrom(from), unsent: <OutboxData>[], offline: false);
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

  test('someone who left is shown the figures the server sends', () {
    final g = groupsFrom(records(mine: 'former', role: 'member')).single;
    expect((g.former, g.ledger, g.myConfirmed, g.admin), (true, null, 60000, false));
  });

  for (final dark in [false, true]) {
    for (final (name, screen, last) in [
      ('group list', const SharedGroupsScreen(), 'Join with a code'),
      ('group', const SharedGroupScreen('g1'), 'Invented dinner'),
      ('members', const GroupMembersScreen('g1'), 'Cut contact with this group'),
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
