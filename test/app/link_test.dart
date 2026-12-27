import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/features/account/account.dart';
import 'package:samvahi/features/mutual/mutual.dart';

import 'harness.dart';
import 'shared_test.dart';

/// Keeps what would be sent.
class Sending extends Loaded {
  Sending(super.server);
  final sent = <(String, String, String, int)>[];
  @override
  Future<String?> propose(String account, {required String owner, required String kind, required int paise, required String date, String? note}) async {
    sent.add((account, owner, kind, paise));
    return null;
  }
}

void main() {
  testWidgets('a linked person is asked to approve new money, which counts once they do', (t) async {
    final server = FakeServer()..loan = true;
    server.add('e1', owner: 'p1', paise: '30000'); // Already approved: they owe 300.
    final sending = Sending(server);
    final app = TestApp(t);
    await app.start(filled: false, more: [
      signInProvider.overrideWithValue(server),
      accountProvider.overrideWith(() => Signed((email: 'invented@example.com', failed: false, unavailable: false, profile: Profile.ready, ended: false, othersSignedOut: null))),
      sharedProvider.overrideWith(() => sending),
    ]);
    await app.open('/people');
    expect(find.text('Linked in the app'), findsOneWidget);

    await app.tap(find.byTooltip('Add a person'));
    await app.type('Name', 'Ravi');
    await app.tapText('Save');
    await app.tapText('Ravi');
    await app.tapText('Link Ravi in the app');
    await app.tapText('This is Invented Person With A Long Name');
    expect(find.text('Open shared entries'), findsOneWidget);
    expect(find.text('Overall, Ravi owes you'), findsOneWidget);
    expect(find.text('₹300.00'), findsWidgets);

    await app.tapText('Add entry');
    expect(find.text('Invented Person With A Long Name will be asked to approve this'), findsWidgets);
    await app.type('Amount', '200');
    await app.tapText('Save');
    expect(sending.sent, [('s1', 'p1', 'received', 20000)]);
    expect(await app.db.select(app.db.privateDebts).get(), isEmpty, reason: 'it is not also counted as a private entry');
    await app.stop();
  });
}
