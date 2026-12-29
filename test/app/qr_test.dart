import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/qr.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'harness.dart';

void main() {
  test('a QR code is read only as the kind of code asked for', () {
    expect(codeInQr(qrData('p', '123456'), 'p'), '123456');
    expect(codeInQr(qrData('g', 'ABC'), 'p'), isNull);
    expect(codeInQr('https://example.com', 'g'), isNull);
  });

  testWidgets('scanning gives the code, says what was wrong, and does nothing when closed', (tester) async {
    final device = FakeDevice(), found = <String>[], problems = <String>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [deviceProvider.overrideWithValue(device)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: Column(children: [QrView(qrData('g', 'CODE')), ScanButton('g', found: found.add, problem: problems.add)])),
      ),
    ));
    Future<void> scan(String? answer) async {
      device.scanned = answer;
      await tester.tap(find.text('Scan QR code'));
      await tester.pump();
    }

    await scan(null);
    expect(found, isEmpty);
    expect(problems, isEmpty);
    await scan(qrData('g', 'CODE'));
    await scan(qrData('p', '123456'));
    await scan('');
    expect(found, ['CODE']);
    expect(problems, ["That isn't the right Samvahi QR code.", "Couldn't open the scanner. Type the code instead."]);
    expect(tester.takeException(), isNull);
  });
}
