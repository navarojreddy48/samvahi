import 'package:flutter/services.dart';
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
  Future<void> refresh() async {} // The data here is already downloaded.
  @override
  Future<String?> propose(String account, {required String owner, required String kind, required int paise, required String date, String? note, String? time}) async {
    expect(time, isNotNull, reason: 'the time chosen on the form goes with it');
    sent.add((account, owner, kind, paise));
    return null;
  }
}

void main() {
  testWidgets('a linked person is asked to approve new money, which counts once they do', (t) async {
    // No return links arrive in a test.
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('com.llfbandit.app_links/events'), (_) async => null);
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
    await app.tapText('Enter their code');
    await app.type('6-digit code', '123456');
    await app.tapText('Check');
    expect(find.text('Link with Invented Person With A Long Name?'), findsOneWidget);
    expect((await app.db.select(app.db.contacts).get()).single.link, isNull, reason: 'nothing is linked before the yes');
    await app.tapText('Yes, link');
    expect(server.calls.map((c) => c.$1), containsAllInOrder(['peek_code', 'link_by_code']));
    expect(find.text('Overall, Ravi owes you'), findsOneWidget);
    expect(find.text('Record money paid back'), findsOneWidget, reason: 'the shared entries are on the page itself');
    expect(find.textContaining('Invented Person'), findsNothing, reason: 'the name saved here is the one shown');
    expect(find.text('₹300.00'), findsWidgets);

    await app.tapText('Record money paid back');
    expect(find.text('Ravi paid you back'), findsOneWidget);
    expect(find.text('Still owed: ₹300.00'), findsOneWidget);
    expect(find.text('Who lent it?'), findsNothing);
    expect(find.text('What happened?'), findsNothing);
    await app.tapText('Close');

    await app.tapText('Add entry');
    expect(find.text('Ravi will be asked to approve this'), findsWidgets);
    await app.type('Amount', '200');
    await app.tapText('Save');
    expect(sending.sent, [('s1', 'p1', 'received', 20000)]);
    expect(await app.db.select(app.db.privateDebts).get(), isEmpty, reason: 'it is not also counted as a private entry');
    await app.tap(find.byTooltip('Unlink'));
    await app.tapText('Unlink');
    expect((await app.db.select(app.db.contacts).get()).single.link, isNull);
    expect(find.text('Link Ravi in the app'), findsOneWidget);
    await app.stop();
  });

  testWidgets('a person can be added with their code, under their own name', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('com.llfbandit.app_links/events'), (_) async => null);
    final server = FakeServer()..loan = true;
    final app = TestApp(t);
    await app.start(filled: false, more: [
      signInProvider.overrideWithValue(server),
      accountProvider.overrideWith(() => Signed((email: 'invented@example.com', failed: false, unavailable: false, profile: Profile.ready, ended: false, othersSignedOut: null))),
      sharedProvider.overrideWith(() => Sending(server)),
    ]);
    await app.open('/people');
    await app.tap(find.byTooltip('Add a person'));
    await app.tapText('Enter their code');
    await app.type('6-digit code', '123456');
    await app.tapText('Check');
    await app.tapText('Yes, link');
    final saved = (await app.db.select(app.db.contacts).get()).single;
    expect((saved.name, saved.link), ('Invented Person With A Long Name', 's1'));
    await app.stop();
  });
}
