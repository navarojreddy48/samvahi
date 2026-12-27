import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/app.dart';
import 'package:samvahi/app/router.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/app/ui.dart' show showDate;
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/security/device.dart';

import '../support.dart';
import 'harness.dart';

/// A phone whose file screens are folders.
class FileDevice extends FakeDevice {
  FileDevice(this.saved);
  final File saved;
  int free = 1 << 40;
  @override
  Future<int> freeBytes() async => free;
  @override
  Future<FileResult> saveFile(String path, String name) async {
    File(path).copySync(saved.path);
    return FileResult.done;
  }

  @override
  Future<FileResult> openFile(String path) async {
    saved.copySync(path);
    return FileResult.done;
  }
}

void main() {
  setUpAll(loadFonts);

  testWidgets('real files: first start, backup, restore, go back, and a lost key', (t) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(412, 1400);
    addTearDown(t.view.reset);
    final phone = TestPhone(), device = FileDevice(File('${phone.dir.path}/saved.lbk'));
    late ProviderContainer scope;
    ProviderContainer make() => ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(testClock),
        deviceProvider.overrideWithValue(device),
        schedulerProvider.overrideWithValue(FakeReminders()),
        keyStoreProvider.overrideWithValue(phone.keys),
        filesProvider.overrideWithValue(Future.value(Directory('${phone.dir.path}/files'))),
        databaseInBackgroundProvider.overrideWithValue(false),
      ],
    );
    Future<void> until(Finder f) async {
      for (var i = 0; i < 300 && f.evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(f, findsWidgets, reason: 'on screen: ${[for (final w in t.widgetList<Text>(find.byType(Text))) w.data].join(' | ')}');
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> tap(String s, Finder next) async {
      await until(find.text(s));
      await t.ensureVisible(find.text(s).last);
      await t.pump();
      await t.tap(find.text(s).last);
      await until(next);
    }

    Future<void> go(String path, Finder next) async {
      scope.read(routerProvider).go('/home');
      await t.pump(const Duration(milliseconds: 500));
      unawaited(scope.read(routerProvider).push(path));
      await until(next);
    }

    Future<void> debt(String name) async {
      await go('/people/debts/new', find.text('Who'));
      await t.enterText(find.widgetWithText(TextField, 'Amount'), '500');
      await t.pump();
      if (find.widgetWithText(TextField, 'Who').evaluate().isEmpty) {
        // Someone is saved already, so the new name is added from the list.
        await t.tap(find.byType(DropdownButtonFormField<String>));
        await until(find.text('New member'));
        await t.tap(find.text('New member').last);
        await until(find.widgetWithText(TextField, "New member's name"));
        await t.enterText(find.widgetWithText(TextField, "New member's name"), name);
      } else {
        await t.enterText(find.widgetWithText(TextField, 'Who'), name);
      }
      await tap('Save', find.text('$name still owes you'));
    }

    scope = make();
    await t.pumpWidget(UncontrolledProviderScope(container: scope, child: const SamvahiApp()));
    await tap('Get started', find.text('Before you start'));
    await tap("I'm 18 or over", find.text('Continue'));
    await tap('Continue', find.text('Lock the app?'));
    await tap('Turn on', find.text('Nothing here yet'));
    await debt('Asha');
    for (final tab in ['People', 'Groups', 'Activity', 'Home']) {
      scope.read(routerProvider).go('/${tab.toLowerCase()}'); // Every tab now listens in the background.
      await t.pump(const Duration(milliseconds: 300));
    }

    await go('/settings/backup/new', find.text('Choose where to save'));
    for (final label in ['Passphrase', 'Type it again']) {
      await t.enterText(find.widgetWithText(TextField, label), 'river lamp cousin orange');
      await t.pump();
    }
    await tap('Choose where to save', find.text('Backup made and checked'));
    expect(find.text('1 private entry and 0 local groups'), findsOneWidget);
    expect(Directory('${phone.dir.path}/files/work').listSync(), isEmpty, reason: 'no copy is left in the app');

    testNow = testNow.add(const Duration(minutes: 5));
    await debt('Bala');
    await go('/settings/backup/restore', find.text('Choose the backup file'));
    await tap('Choose the backup file', find.text('File chosen'));
    await t.enterText(find.widgetWithText(TextField, 'Passphrase'), 'river lamp cousin');
    await t.pump();
    await tap('Check the backup', find.textContaining('Wrong passphrase, or the file is damaged. Nothing was changed.'));
    await t.enterText(find.widgetWithText(TextField, 'Passphrase'), 'river lamp cousin orange');
    await t.pump();
    await tap('Check the backup', find.text('Before you restore'));
    expect(find.text('1 newer change will leave your current records'), findsOneWidget);
    // Stopping while the current records are checked changes nothing.
    await tap('Restore', find.text('Replace'));
    await t.tap(find.text('Replace').last);
    await t.pump();
    for (var i = 0; i < 100 && find.text('Stop').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
      await t.pump(const Duration(milliseconds: 1));
    }
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.textContaining('You can stop until the last step'), findsOneWidget);
    await t.tap(find.text('Stop'));
    await until(find.text('Restore stopped'));
    expect(phone.keys.map, hasLength(1));
    expect(scope.read(prefsProvider).restoredAt, isNull);
    await expectLater(scope.read(vaultProvider.notifier).alone(() async => scope.read(vaultProvider.notifier).alone(() async {})), throwsA(isA<AlreadyWorking>()));
    device.free = 1000;
    await tap('Restore', find.text('Replace'));
    await tap('Replace', find.text('Not enough space'));
    device.free = 1 << 40;
    await tap('Restore', find.text('Replace'));
    await tap('Replace', find.text('Records restored'));
    await tap('Done', find.text('You lent to Asha'));
    expect(find.textContaining('Bala'), findsNothing);
    // Three different dates: this phone's last backup, the restored file's date, and the restore itself.
    final restoredPrefs = scope.read(prefsProvider);
    expect([restoredPrefs.lastBackup, restoredPrefs.restoredFrom, restoredPrefs.restoredAt], [DateTime(2026, 12, 25, 10), DateTime(2026, 12, 25, 10), DateTime(2026, 12, 25, 10, 5)]);
    await go('/settings/backup', find.text('Last restore'));
    expect(find.textContaining("You've restored other records since then."), findsOneWidget);
    scope.read(routerProvider).go('/home');
    await until(find.text('You lent to Asha'));
    expect(scope.read(prefsProvider).lock, isTrue, reason: 'a restore never turns the lock off');
    expect(find.text('Unlock to continue'), findsNothing);
    expect(Directory('${phone.dir.path}/files/work').listSync(), isEmpty);

    // The safety copy is stamped with the real time, not the test clock.
    final replacedToday = 'Replaced on ${showDate(DateTime.now(), testNow)}';
    await go('/settings/backup/safety', find.text(replacedToday));
    await tap(replacedToday, find.text('Go back to it'));
    await tap('Go back to it', find.text('Replace'));
    await tap('Replace', find.text('Records restored'));
    scope.read(routerProvider).go('/home');
    await until(find.text('You lent to Bala'));
    expect(scope.read(prefsProvider).lock, isTrue);
    expect(scope.read(prefsProvider).lastBackup, DateTime(2026, 12, 25, 10), reason: 'going back never invents a backup');

    // Start again with the key gone.
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => scope.read(dbProvider).closeSafely());
    scope.dispose();
    final lost = currentSetOf(phone);
    phone.keys.map.remove(DatabaseSets.keyName(lost));
    scope = make();
    await t.pumpWidget(UncontrolledProviderScope(container: scope, child: const SamvahiApp()));
    await until(find.text('Nothing has been deleted'));
    await tap('Restore a backup', find.text('Choose the backup file'));
    await tap('Choose the backup file', find.text('File chosen'));
    await t.enterText(find.widgetWithText(TextField, 'Passphrase'), 'river lamp cousin orange');
    await t.pump();
    await tap('Check the backup', find.text('Before you restore'));
    await tap('Restore', find.text('Replace'));
    await tap('Replace', find.text('Records restored'));
    expect(File('${phone.dir.path}/files/databases/$lost/private.db').existsSync(), isTrue, reason: 'the locked file is kept');
    await tap('Done', find.text('Get started'));
    expect(leaks(phone.dir, ['Asha', 'Bala', 'river lamp', 'SQLite format 3']), isFalse);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => scope.read(dbProvider).closeSafely());
    scope.dispose();
    await t.pump(const Duration(seconds: 6));
    testNow = DateTime(2026, 12, 25, 10);
    await t.runAsync(phone.close);
  });
}

String currentSetOf(TestPhone p) => DatabaseSets(Directory('${p.dir.path}/files/databases'), p.keys).currentSet!;
