import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/app/ui.dart';
import 'package:samvahi/core/database/private_database.dart';

import '../support.dart';
import 'harness.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('record a debt, get a warning for a similar one, and repay it', (t) async {
    final app = TestApp(t);
    await app.start(filled: false);
    await app.tapText('Add money lent or borrowed');
    await app.type('Amount', '2,000');
    await app.who('Dev');
    await app.tapText('Save');
    expect(find.text('Dev still owes you'), findsOneWidget);
    expect(find.textContaining("Only you recorded this. Dev hasn't seen or confirmed it."), findsOneWidget);
    await app.tapText('Record repayment');
    await app.type('Amount', '2000.01');
    await app.tapText('Save');
    expect(find.textContaining('The most you can record is ₹2,000.00'), findsOneWidget);
    await app.type('Amount', '1,25');
    await app.tapText('Save');
    expect(find.textContaining('Enter an amount in rupees'), findsOneWidget);
    await app.type('Amount', '750');
    await app.tapText('Save');
    expect(find.text('₹1,250.00'), findsWidgets);

    await app.open('/people/debts/new');
    await app.type('Amount', '2000');
    await app.who(' dev ');
    await app.tapText('Save');
    expect(find.text('Is this the same money?'), findsOneWidget);
    await app.tapText('Go back');
    expect((await app.db.select(app.db.privateDebts).get()).length, 1);
    await app.tapText('Save');
    await app.tapText('Save anyway');
    expect((await app.db.select(app.db.privateDebts).get()).length, 2);
    await app.stop();
  });

  testWidgets('add a person, pick them on a new entry and see their total', (t) async {
    final app = TestApp(t);
    await app.start(filled: false);
    await app.open('/people');
    await app.tap(find.byTooltip('Add a person'));
    await app.type('Name', 'Ravi Kumar');
    await app.tapText('Save');
    expect(find.text('No entries yet'), findsOneWidget);
    await app.tapText('Ravi Kumar');
    await app.tapText('Add entry');
    await app.type('Amount', '500');
    await app.tapText('Save');
    await app.open('/people/debts/new');
    await app.who('Meena');
    await app.type('Amount', '50');
    await app.tapText('Save');
    expect((await app.db.select(app.db.contacts).get()).map((c) => c.name), containsAll(['Ravi Kumar', 'Meena']), reason: 'a new member is saved');
    await app.open('/people');
    expect(find.text('1 entry'), findsNWidgets(2));
    expect(find.text('₹500.00'), findsWidgets);

    await app.open('/people/debts/new');
    await app.who('Ravi Kumar');
    await app.tapText('I borrowed');
    await app.type('Amount', '200');
    await app.tapText('Save');
    await app.open('/people');
    expect(find.text('Owes you ₹500.00 · you owe ₹200.00'), findsOneWidget);
    expect(find.text('₹300.00'), findsOneWidget);
    await app.tapText('Ravi Kumar');
    expect(find.text('Overall, Ravi Kumar owes you'), findsOneWidget);
    await app.stop();
  });

  testWidgets('split a bill and record a suggested payment', (t) async {
    final app = TestApp(t);
    await app.start(filled: false);
    await app.open('/groups/new');
    await app.type('Group name', 'Trip');
    for (final n in ['Bala', 'Chitra']) {
      await app.type('Name', n);
      await app.tapText('Add this name');
    }
    await app.tapText('Create');
    await app.tapText('Add expense');
    await app.type('Amount', '100');
    expect(find.text('₹33.34'), findsOneWidget, reason: 'the payer gets the leftover paisa');
    expect(find.text('₹33.33'), findsNWidgets(2));
    await app.type('What was it for?', 'Tea');
    await app.tapText('Add expense');
    expect(find.text('The group owes you'), findsOneWidget);
    await app.tapText('Settle up');
    expect(find.text('Nothing here has been paid.'), findsOneWidget);
    await app.tapText('Bala pays you');
    expect(find.text("This doesn't send money"), findsOneWidget);
    await app.tapText('Save payment');
    expect(find.text('Bala pays you'), findsNothing);
    expect((await app.db.select(app.db.localPayments).get()).single.amount, 3333);
    await app.stop();
  });

  testWidgets('FR-06: hiding amounts makes every strip the same and fills in nothing', (t) async {
    final app = TestApp(t);
    await app.start(settings: {'hidden': '1'});
    List<int> strips() => [for (final e in t.widgetList<Expanded>(find.descendant(of: find.byType(BalanceStrip), matching: find.byType(Expanded)))) e.flex];
    await app.open('/people/debts/${tid(1)}');
    final a = strips();
    await app.open('/people/debts/${tid(3)}');
    expect(strips(), a);
    await app.open('/groups/local/${tid(10)}/payments/new');
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
    await app.open('/people/debts/new?edit=${tid(1)}');
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
    await app.type('Note (optional)', 'changed');
    await app.tapText('Save');
    final d = await (app.db.select(app.db.privateDebts)..where((d) => d.id.equals(tid(1)))).getSingle();
    expect((d.amount, d.note), (200000, 'changed'));
    await app.stop();
  });

  testWidgets('FR-05: the lock covers everything, keeps the form, and never opens without the owner', (t) async {
    final app = TestApp(t), h = t.ensureSemantics();
    app.device.owner = false;
    await app.start(settings: {'lock': '1'});
    expect(find.text('Unlock to continue'), findsOneWidget);
    expect(find.text('Your money with others'), findsNothing);
    expect(app.device.secure, isTrue);
    await app.tapText('Unlock');
    expect(find.text('Unlock to continue'), findsOneWidget);
    app.device.owner = true;
    await app.tapText('Unlock');
    expect(find.text('Your money with others'), findsOneWidget);
    expect(app.device.secure, isFalse);

    await app.open('/people/debts/new');
    await app.who('Half typed');
    Future<void> away(Duration d) async {
      app.device.owner = false;
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      testNow = testNow.add(d);
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await app.settle();
    }

    await away(const Duration(seconds: 59));
    expect(find.text('Unlock to continue'), findsNothing);
    await away(const Duration(seconds: 60));
    expect(find.text('Unlock to continue'), findsOneWidget);
    expect(find.text('Half typed'), findsNothing);
    expect(app.everything().contains('Unlock to continue'), isTrue);
    app.device.owner = true;
    await app.tapText('Unlock');
    expect(find.text('Half typed'), findsOneWidget);
    await away(const Duration(hours: -2)); // A clock set backwards also locks.
    expect(find.text('Unlock to continue'), findsOneWidget);
    testNow = DateTime(2026, 12, 25, 10);
    await app.stop();
    h.dispose();
  });

  testWidgets('FR-55: screenshots are blocked where required, and everywhere on old Android while hidden', (t) async {
    final app = TestApp(t);
    await app.start();
    for (final (path, secure) in [('/home', false), ('/settings/backup/new', true), ('/settings/backup/restore', true), ('/settings/backup', true), ('/people', false)]) {
      await app.open(path);
      expect(app.device.secure, secure, reason: path);
    }
    await app.stop();
    final old = TestApp(t)..device.version = 32;
    await old.start(settings: {'hidden': '1'});
    expect(old.device.secure, isTrue);
    await old.stop();
  });

  testWidgets('FR-13: a reminder reaches Android without a name or amount, and stops when switched off', (t) async {
    final app = TestApp(t);
    await app.start();
    await app.open('/people/debts/${tid(1)}');
    await app.tapText('Due 28 Dec');
    expect(find.textContaining('"You have a reminder."'), findsOneWidget);
    await app.tapText('Save');
    expect(app.reminders.plan.values.single, DateTime(2026, 12, 28, 9));
    expect(app.reminders.texts, {'Samvahi', 'You have a reminder.', 'Reminders'});
    await app.scope.read(prefsProvider.notifier).set('debtReminders', false);
    await app.settle();
    expect(app.reminders.plan, isEmpty);
    await app.stop();
  });

  testWidgets('a phone that cannot schedule reminders never blocks the records', (t) async {
    final app = TestApp(t)..reminders.broken = true;
    await app.start();
    await app.open('/people/debts/${tid(1)}');
    expect(find.text('$secretName still owes you'), findsOneWidget);
    expect(t.takeException(), isNull);
    app.reminders.broken = false;
    await t.runAsync(() => app.db.into(app.db.reminders).insertOnConflictUpdate(RemindersCompanion.insert(debtId: tid(3), at: testNow.add(const Duration(days: 2)).millisecondsSinceEpoch, number: 500)));
    await app.settle();
    expect(app.reminders.plan.keys, contains(500), reason: 'tried again at the next change');
    await app.stop();
  });

  testWidgets('FR-63: the backup note appears only when records changed and the backup is over 14 days old', (t) async {
    for (final (days, changedAfter, shown) in [(16, true, true), (13, true, false), (16, false, false)]) {
      final app = TestApp(t), last = testNow.subtract(Duration(days: days)).millisecondsSinceEpoch;
      await app.start(settings: {'lastBackup': '$last', 'changedAt': '${last + (changedAfter ? 1000 : -1000)}'});
      expect(find.text('Your backup is getting old'), shown ? findsOneWidget : findsNothing, reason: '$days $changedAfter');
      await app.stop();
    }
  });

  testWidgets('activity filters by kind, person and status', (t) async {
    final app = TestApp(t);
    await app.start();
    await app.open('/activity');
    expect(find.text('Gas'), findsOneWidget);
    await app.tapText('Filter');
    await app.tapText('Private');
    await app.tapText('Show');
    expect(find.text('Gas'), findsNothing);
    expect(find.text('You borrowed from Neha'), findsOneWidget);
    await app.tapText('Filter is on');
    await app.tapText('Removed');
    await app.tapText('Show');
    expect(find.text('You borrowed from Neha'), findsNothing);
    expect(find.text('Cousin was deleted'), findsOneWidget);
    await app.stop();
  });

  testWidgets('erasing needs the word and leaves no record', (t) async {
    final app = TestApp(t);
    await app.start();
    await app.open('/settings/privacy');
    await app.tapText('Erase private records');
    final button = find.widgetWithText(FilledButton, 'Erase');
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    await app.type('Type ERASE to continue', 'ERASE');
    await app.tap(button);
    expect(await app.db.select(app.db.privateDebts).get(), isEmpty);
    expect(await app.db.select(app.db.recordVersions).get(), isEmpty);
    await app.stop();
  });
}
