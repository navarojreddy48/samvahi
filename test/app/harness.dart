import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/app.dart';
import 'package:samvahi/app/router.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/core/security/device.dart';
import 'package:samvahi/core/security/reminder_scheduler.dart';

import '../support.dart';

class FakeDevice implements Device {
  final shared = <String>[], installed = <String>[];
  String installedVersion = '0.2.0', installAnswer = 'started';
  @override
  Future<String> appVersion() async => installedVersion;
  bool installAllowed = true;
  String? scanned;
  @override
  Future<String?> scanCode() async => scanned;
  final opened = <String>[];
  @override
  Future<bool> openPage(String url) async {
    opened.add(url);
    return true;
  }
  @override
  Future<bool> canInstall() async => installAllowed;
  @override
  Future<String> install(String path, String? sha256) async {
    installed.add('$sha256');
    return installAnswer;
  }

  @override
  Future<FileResult> share(String path) async {
    shared.add(path.split(RegExp(r'[/\\]')).last);
    return FileResult.done;
  }

  int version = 36, asked = 0;
  bool owner = true, hasLock = true, secure = true;
  String protection = 'hardware';
  @override
  Future<int> sdk() async => version;
  @override
  Future<void> setSecure(bool on) async => secure = on;
  @override
  Future<int> freeBytes() async => 1 << 40;
  @override
  Future<String> keyProtection() async => protection;
  @override
  Future<FileResult> saveFile(String path, String name) async => FileResult.done;
  @override
  Future<FileResult> openFile(String path) async => FileResult.cancelled;
  @override
  Future<void> openNotificationSettings() async {}
  String? copied;
  @override
  Future<void> copy(String text) async => copied = text;
  @override
  Future<bool> canLock() async => hasLock;
  @override
  Future<bool> confirmOwner(String reason) async {
    asked++;
    return owner;
  }
}

class FakeReminders implements ReminderScheduler {
  Map<int, DateTime> plan = {};
  final texts = <String>{};
  bool allow = true, broken = false;
  @override
  Future<bool> requestPermission() async => allow;
  @override
  Future<bool> allowed() async => allow;
  @override
  Future<void> replaceAll(Map<int, DateTime> reminders, {required String title, required String body, required String channel}) async {
    if (broken) throw PlatformException(code: 'invalid_icon');
    plan = reminders;
    texts.addAll([title, body, channel]);
  }

  final shown = <({int id, String text, String screen})>[];
  @override
  Future<void> show(int id, {required String title, required String body, required String channel, required String screen}) async =>
      shown.add((id: id, text: '$title $body $channel', screen: screen));
  final taps = StreamController<String>.broadcast();
  @override
  Stream<String> get tapped => taps.stream;
}

class FixedVault extends VaultNotifier {
  FixedVault(this.vault);
  final Vault vault;
  @override
  Future<Vault> build() async => vault;
  // One database in memory: there are no files to keep each account's records in.
  @override
  Future<void> useProfile(String? user) async {}
}

Future<void> loadFonts() async {
  EditableText.debugDeterministicCursor = true; // A half-faded cursor confuses the contrast check.
  Future<ByteData> read(String p) async => ByteData.sublistView(File(p).readAsBytesSync());
  final root = Platform.environment['FLUTTER_ROOT']!;
  await (FontLoader('Roboto')..addFont(read('assets/fonts/roboto-regular.ttf'))..addFont(read('assets/fonts/roboto-medium.ttf'))).load();
  await (FontLoader('MaterialIcons')..addFont(read('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'))).load();
}

class TestApp {
  TestApp(this.tester);
  final WidgetTester tester;
  final device = FakeDevice(), reminders = FakeReminders();
  late PrivateDatabase db;
  late ProviderContainer scope;

  /// Starts the whole app on an encrypted in-memory database.
  Future<void> start({bool filled = true, Map<String, String> settings = const {}, Vault? vault, Size size = const Size(412, 915), double text = 1, bool welcomed = true, List<Override> more = const [], bool device = true, Future<void> Function(PrivateDatabase)? seed}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = const FakeViewPadding(top: 24, bottom: 24)
      ..viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearAllTestValues();
    });
    db = PrivateDatabase(NativeDatabase.memory(setup: (d) => unlockDatabase(d, newDatabaseKey())));
    final saved = {if (welcomed) ...{'adult': '1', 'welcomed': '1'}, ...settings};
    await tester.runAsync(() async {
      if (filled) await fillSample(db);
      await seed?.call(db);
      for (final e in saved.entries) {
        await db.writeSetting(e.key, e.value);
      }
    });
    scope = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(testClock),
        if (device) deviceProvider.overrideWithValue(this.device),
        schedulerProvider.overrideWithValue(reminders),
        vaultProvider.overrideWith(() => FixedVault(vault ?? VaultOpen(db, saved))),
        ...more,
      ],
    );
    await tester.pumpWidget(UncontrolledProviderScope(container: scope, child: const SamvahiApp()));
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> open(String path) async {
    scope.read(routerProvider).go('/home');
    await settle();
    if (path != '/home') {
      const tabs = {'/people', '/groups', '/activity'};
      tabs.contains(path) ? scope.read(routerProvider).go(path) : scope.read(routerProvider).push(path);
    }
    await settle();
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle();
  }

  Future<void> tapText(String s) async {
    if (find.text(s).evaluate().isEmpty) await tester.scrollUntilVisible(find.text(s), 200, scrollable: find.byType(Scrollable).last); // Lists build only what is near.
    await tap(find.text(s).last);
  }

  Future<void> type(String label, String value) async {
    await tester.enterText(find.widgetWithText(TextField, label).last, value);
    await settle();
  }

  /// Names who an entry is with: typed while nobody is saved, otherwise picked, or added as a new member.
  Future<void> who(String name) async {
    if (find.widgetWithText(TextField, 'Who').evaluate().isNotEmpty) return type('Who', name);
    await tap(find.byType(DropdownButtonFormField<String>));
    if (find.text(name).evaluate().isNotEmpty) return tap(find.text(name).last);
    await tap(find.text('New member').last);
    await type("New member's name", name);
  }

  Future<void> stop() async {
    await tester.pumpWidget(const SizedBox());
    scope.dispose();
    await tester.pump(const Duration(seconds: 6));
    await close();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Closing needs both Android-like real time and the test's own clock, which runs Drift's timers.
  Future<void> close([PrivateDatabase? of]) async {
    var done = false;
    final closing = (of ?? db).closeSafely().then((_) => done = true);
    for (var i = 0; i < 100 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
    }
    expect(done, isTrue, reason: 'the database closed');
    await closing;
  }

  /// Everything a screen reader could say, plus everything drawn as text.
  String everything() {
    final out = StringBuffer();
    for (final w in tester.widgetList<RichText>(find.byType(RichText))) {
      out.writeln(w.text.toPlainText());
    }
    for (final w in tester.widgetList<EditableText>(find.byType(EditableText))) {
      out.writeln(w.controller.text);
    }
    void visit(SemanticsNode n) {
      final d = n.getSemanticsData();
      out.writeln('${d.label} ${d.value} ${d.hint} ${d.tooltip}');
      n.visitChildren((c) {
        visit(c);
        return true;
      });
    }

    visit(tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ?? tester.getSemantics(find.byType(SamvahiApp)));
    return out.toString();
  }
}
