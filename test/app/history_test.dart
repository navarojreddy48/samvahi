import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/features/debts/debts_repository.dart';

import 'package:samvahi/app/ui.dart';

import '../support.dart';
import 'harness.dart';

void main() {
  testWidgets('money coming back shows as received with its amount, not as a borrowed entry set off to nothing', (t) async {
    final app = TestApp(t);
    await app.start(filled: false, seed: (db) async {
      final d = DebtsRepository(db, testClock);
      await d.add(tid(1), const DebtInput(lent: true, person: 'Gowtham', amount: 50000, date: '2026-12-20'));
      await d.add(tid(2), const DebtInput(lent: false, person: 'Gowtham', amount: 20000, date: '2026-12-21'));
      await d.repay(tid(3), tid(1), 5000, '2026-12-22');
    });
    await app.open('/people/person?key=gowtham');
    await t.scrollUntilVisible(find.text('₹500.00'), 200);
    expect(find.text('I sent'), findsOneWidget);
    expect(find.text('I received'), findsNWidgets(2)); // The entry and the repayment.
    expect(find.text('₹200.00'), findsOneWidget);
    expect(find.text('₹50.00'), findsOneWidget);
    expect(find.descendant(of: find.byType(InfoRow), matching: find.text('₹0.00')), findsNothing); // The totals above may be zero one way.
    expect(find.textContaining('borrowed'), findsNothing);

    await app.tapText('₹200.00');
    expect(find.text('Taken off what Gowtham owes you.'), findsOneWidget);
    expect(find.text('₹200.00'), findsWidgets);
    expect(t.takeException(), isNull);
    await app.stop();
  });
}
