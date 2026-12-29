import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/features/debts/debts_repository.dart';

import '../support.dart';
import 'harness.dart';

Future<void> _people(TestApp app) => app.start(filled: false, seed: (db) async {
  final d = DebtsRepository(db, testClock);
  await d.add(tid(1), const DebtInput(lent: true, person: 'Zoya', amount: 90000, date: '2026-12-20'));
  await d.add(tid(2), const DebtInput(lent: false, person: 'Asha', amount: 10000, date: '2026-12-20'));
  await d.add(tid(3), const DebtInput(lent: true, person: 'Kiran', amount: 5000, date: '2026-12-20'));
  await d.repay(tid(4), tid(3), 5000, '2026-12-21');
});

void main() {
  testWidgets('people can be searched, sorted and the settled ones hidden, and the choice is kept', (t) async {
    final app = TestApp(t);
    await _people(app);
    await app.open('/people');
    double y(String name) => t.getTopLeft(find.text(name)).dy;
    expect(y('Asha') < y('Zoya') && y('Zoya') < y('Kiran'), isTrue); // Open first.

    await app.tapText('Amount');
    expect(y('Zoya') < y('Asha') && y('Asha') < y('Kiran'), isTrue);

    await app.tapText('Hide settled');
    expect(find.text('Kiran'), findsNothing);
    expect(find.text('1 settled person hidden'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'kir');
    await app.settle();
    expect((find.text('Kiran').evaluate().length, find.text('Zoya').evaluate().length), (1, 0));
    await t.enterText(find.byType(TextField), 'nobody');
    await app.settle();
    expect(find.text('No one matches'), findsOneWidget);

    await app.open('/home');
    await app.open('/people');
    final prefs = app.scope.read(prefsProvider);
    expect((prefs.peopleSort, prefs.hideSettled), ('amount', true));
    expect(t.takeException(), isNull);
    await app.stop();
  });

  testWidgets('deleting and saving offer Undo, which takes it back', (t) async {
    final app = TestApp(t);
    await _people(app);
    await app.open('/people/debts/${tid(1)}');
    await app.tap(find.byIcon(Icons.more_vert));
    await app.tapText('Delete');
    await app.tapText('Delete');
    expect(find.text('Deleted'), findsOneWidget);
    await app.tapText('Undo');
    await app.open('/people');
    expect(find.text('Zoya'), findsOneWidget);
    expect(t.takeException(), isNull);
    await app.stop();
  });

  testWidgets('Undo after a payment back, and after removing it, leaves what was there before', (t) async {
    final app = TestApp(t);
    await _people(app);
    await app.open('/people/debts/${tid(1)}');
    await app.tapText('Record repayment');
    await app.tapText('Everything was paid back');
    await app.tapText('Undo');
    await app.open('/people/person?key=zoya');
    expect(find.text('₹900.00'), findsWidgets);
    expect(t.takeException(), isNull);
    await app.stop();
  });
}
