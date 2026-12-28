import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/features/update/update.dart';

import '../support.dart';
import 'harness.dart';

class FakeUpdates implements UpdateSource {
  Release? release = (version: '0.3.0', apk: Uri.parse('https://github.com/navarojreddy48/samvahi/releases/download/v0.3.0/samvahi-0.3.0.apk'), sha256: 'abc');
  int downloads = 0;

  /// Holds a download open until the test lets it finish.
  Completer<void>? hold;
  @override
  Future<Release?> latest() async => release;
  @override
  Future<void> download(Uri from, File to, void Function(double) progress) async {
    downloads++;
    await hold?.future;
    to.writeAsStringSync('invented');
  }
}

void main() {
  test('only a file from the app\'s own releases is offered, and only a higher version is newer', () {
    Map<String, Object?> answer(String url) => {'tag_name': 'v0.3.0', 'assets': [<String, Object?>{'browser_download_url': url, 'digest': 'sha256:abc'}]};
    final ours = releaseFrom(answer('https://github.com/navarojreddy48/samvahi/releases/download/v0.3.0/samvahi-0.3.0.apk'))!;
    expect((ours.version, ours.sha256), ('0.3.0', 'abc'));
    expect(releaseFrom(answer('https://example.com/samvahi-0.3.0.apk')), isNull);
    expect(releaseFrom({'tag_name': 'nightly'}), isNull);
    expect((isNewer('0.3.0', '0.2.0'), isNewer('0.10.0', '0.9.0'), isNewer('0.2.0', '0.2.0'), isNewer('0.2', '0.2.1')), (true, true, false, false));
  });

  testWidgets('a newer version is offered, can be put off, and is installed from Settings', (t) async {
    final source = FakeUpdates(), phone = TestPhone(), app = TestApp(t);
    addTearDown(phone.close);
    await app.start(more: [updateSourceProvider.overrideWithValue(source), filesProvider.overrideWithValue(Future.value(phone.dir))]);
    expect(find.text('Update available: 0.3.0'), findsOneWidget);
    await app.tapText('Not now');
    expect(find.text('Update available: 0.3.0'), findsNothing);
    expect(source.downloads, 0);

    await app.open('/settings');
    await app.tapText('Check for updates');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await app.settle();
    expect(source.downloads, 1);
    expect(app.device.installed, ['abc']);

    app.device.installedVersion = '0.3.0';
    await app.tapText('Check for updates');
    expect(find.text('You have the latest version'), findsOneWidget);
    expect(source.downloads, 1);
    await app.stop();
  });

  testWidgets('after installs are allowed, the install carries on without downloading again', (t) async {
    final source = FakeUpdates(), phone = TestPhone(), app = TestApp(t);
    addTearDown(phone.close);
    await app.start(more: [updateSourceProvider.overrideWithValue(source), filesProvider.overrideWithValue(Future.value(phone.dir))]);
    app.device
      ..installAnswer = 'permission'
      ..installAllowed = false;
    Future<void> wait() async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await app.settle();
    }

    Future<void> comeBack() async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await wait();
    }

    await app.tapText('Download and update');
    await wait();
    expect(app.device.installed, ['abc']);
    expect(find.text('Install'), findsOneWidget);

    // Back without allowing: nothing happens, and Android's screen is not opened again.
    await comeBack();
    expect(app.device.installed.length, 1);

    app.device
      ..installAnswer = 'started'
      ..installAllowed = true;
    await comeBack();
    expect(app.device.installed.length, 2);
    expect(source.downloads, 1);

    await comeBack();
    expect(app.device.installed.length, 2);
    await app.stop();
  });

  testWidgets('a download that finishes while the app is away installs on return', (t) async {
    final source = FakeUpdates()..hold = Completer<void>(), phone = TestPhone(), app = TestApp(t);
    addTearDown(phone.close);
    await app.start(more: [updateSourceProvider.overrideWithValue(source), filesProvider.overrideWithValue(Future.value(phone.dir))]);
    Future<void> wait() async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await t.pump();
    }

    await t.tap(find.text('Download and update'));
    await wait();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    source.hold!.complete();
    await wait();
    expect(app.device.installed, isEmpty);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await wait();
    await app.settle();
    expect(app.device.installed, ['abc']);
    expect(source.downloads, 1);
    await app.stop();
  });
}
