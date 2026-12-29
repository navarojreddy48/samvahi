import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/core/database/record_copy.dart';
import 'package:samvahi/features/account/account.dart';
import 'package:samvahi/features/backup/cloud_backup.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:samvahi/features/settings/settings_screens.dart' show deleteAccountPage, privacyPage;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:samvahi/core/security/sign_in_link.dart';

import '../support.dart';
import 'account_test.dart' show FakeSignIn;
import 'harness.dart';

/// Keeps one copy for each account, as the server does.
class BackupServer extends FakeSignIn {
  final copies = <String, (int, String)>{};
  bool down = false;

  /// The server answers, but refuses the request.
  bool refusing = false;

  @override
  Future<Map<String, Object?>> call(String function, Map<String, Object?> input) async {
    if (down) throw Exception('invented: no internet');
    if (refusing) throw const PostgrestException(message: 'invented');
    if (function == 'load_private_backup') {
      final held = copies[person!.id];
      return {'status': 'applied', 'version': held?.$1 ?? 0, 'content': held == null || held.$1 == input['p_known'] ? null : held.$2};
    }
    if (function == 'save_private_backup') {
      final held = copies[person!.id]?.$1 ?? 0;
      if (held != input['p_base']) return {'status': 'refused', 'code': 'CHANGED'};
      copies[person!.id] = (held + 1, input['p_content']! as String);
      return {'status': 'applied', 'version': held + 1};
    }
    return {'status': 'applied'};
  }
}

List<String> people(String copy) => [for (final d in (jsonDecode(copy) as Map)['tables']['private_debts'] as List) (d as Map)['person'] as String];

void main() {
  testWidgets('the question about earlier records can be answered with keeping them', (t) async {
    final app = TestApp(t);
    await app.start(filled: false, settings: {'askMove': '1'});
    await app.tapText('Keep as guest records');
    expect(find.text('Records already on this phone'), findsNothing);
    await app.stop();
  });

  test('each account keeps its own records, backed up online; the guest keeps theirs on the phone', () async {
    final server = BackupServer(), phone = TestPhone();
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(testClock),
        signInProvider.overrideWithValue(server),
        keyStoreProvider.overrideWithValue(phone.keys),
        filesProvider.overrideWithValue(Future.value(phone.dir)),
        databaseInBackgroundProvider.overrideWithValue(false),
      ],
    );
    addTearDown(() async {
      final v = await container.read(vaultProvider.future);
      if (v is VaultOpen) await v.db.closeSafely();
      container.dispose();
      await phone.close();
    });
    await container.read(vaultProvider.future);
    PrivateDatabase db() => container.read(dbProvider);
    Future<void> add(int n, String person) => DebtsRepository(db(), testClock).add(tid(n), DebtInput(lent: true, person: person, amount: 10000, date: '2026-12-20'));
    Future<List<String>> shown() async => [for (final r in (await readRecords(db()))['private_debts']!) r['person']! as String];
    final account = container.read(accountProvider.notifier);
    final cloud = container.read(cloudProvider.notifier);
    Future<void> signIn(String id) async {
      server.next = (id: id, email: '$id@example.com');
      server.pending = true;
      await account.onLink(Uri.parse('$signInReturn?code=invented'));
      await cloud.sync();
    }

    await db().writeSetting('lock', '1');
    await add(1, 'Guest friend');
    await signIn('user-a');
    // A new place of its own, with nothing in it until the person decides. The lock comes along.
    expect(await shown(), isEmpty);
    expect((await db().readSetting('askMove'), await db().readSetting('lock')), ('1', '1'));
    expect(server.copies, isEmpty);
    await container.read(vaultProvider.notifier).takeGuestRecords();
    await cloud.sync();
    expect(await shown(), ['Guest friend']);
    expect(people(server.copies['user-a']!.$2), ['Guest friend']);

    // Offline, a new record is kept and goes up later.
    server.down = true;
    await add(2, 'Later');
    await cloud.sync();
    expect(container.read(cloudProvider).problem, 'offline');
    server.down = false;
    await cloud.sync();
    expect(people(server.copies['user-a']!.$2), unorderedEquals(['Guest friend', 'Later']));

    await account.signOut();
    expect(await shown(), isEmpty); // The guest's records moved away, and the account's are hidden.
    await add(3, 'Only guest');

    await signIn('user-b');
    expect(await shown(), isEmpty);
    await add(4, 'Friend of b');
    await cloud.sync();
    expect(people(server.copies['user-b']!.$2), ['Friend of b']);
    await account.signOut();
    expect(await shown(), ['Only guest']);

    await signIn('user-a');
    expect(await shown(), unorderedEquals(['Guest friend', 'Later']));

    // A new phone: nothing here, so the online copy comes down.
    await writeRecords(db(), const {}, replace: true);
    await db().writeSetting('backupVersion', null);
    await db().writeSetting('backupHash', null);
    await cloud.sync();
    expect(await shown(), unorderedEquals(['Guest friend', 'Later']));
  });

  test('a backup that cannot be saved says why, keeps the last time it worked, and changes nothing', () async {
    final server = BackupServer(), phone = TestPhone();
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(testClock),
        signInProvider.overrideWithValue(server),
        keyStoreProvider.overrideWithValue(phone.keys),
        filesProvider.overrideWithValue(Future.value(phone.dir)),
        databaseInBackgroundProvider.overrideWithValue(false),
      ],
    );
    addTearDown(() async {
      final v = await container.read(vaultProvider.future);
      if (v is VaultOpen) await v.db.closeSafely();
      container.dispose();
      await phone.close();
    });
    await container.read(vaultProvider.future);
    PrivateDatabase db() => container.read(dbProvider);
    DebtsRepository debts() => DebtsRepository(db(), testClock);
    final cloud = container.read(cloudProvider.notifier);
    CloudState state() => container.read(cloudProvider);

    server.next = (id: 'user-a', email: 'a@example.com');
    server.pending = true;
    await container.read(accountProvider.notifier).onLink(Uri.parse('$signInReturn?code=invented'));
    await debts().add(tid(1), const DebtInput(lent: true, person: 'Friend', amount: 10000, date: '2026-12-20'));
    await cloud.sync();
    expect((state().problem, state().at, state().near), (null, testNow, false));

    server.refusing = true;
    await cloud.sync();
    expect((state().problem, state().at), ('failed', testNow));
    server.refusing = false;

    // Two phones each record a repayment of 80 against a debt of 100: together they would be more than was owed.
    await debts().repay(tid(2), tid(1), 8000, '2026-12-21');
    await cloud.sync();
    final online = server.copies['user-a']!;
    await db().customStatement('DELETE FROM private_repayments');
    await db().writeSetting('backupVersion', '1');
    await debts().repay(tid(3), tid(1), 8000, '2026-12-21');
    final here = encodeRecords(await readRecords(db()), db().schemaVersion);
    await cloud.sync();
    expect((state().problem, state().at), ('conflict', testNow));
    expect(server.copies['user-a'], online);
    expect(encodeRecords(await readRecords(db()), db().schemaVersion), here);

    // A copy close to the server's limit is pointed out.
    await writeRecords(db(), decodeRecords(online.$2, db().schemaVersion), replace: true);
    await db().writeSetting('backupVersion', '${online.$1}');
    await db().writeSetting('backupSize', '$nearlyFull');
    await cloud.sync();
    expect((state().problem, state().near), (null, true));
  });

  testWidgets('the legal screen opens the published pages and shows the terms', (t) async {
    final app = TestApp(t);
    await app.start();
    await app.open('/settings/legal');
    await app.tapText('Privacy policy');
    await app.tapText('How to delete your account');
    expect(app.device.opened, [privacyPage, deleteAccountPage]);
    await app.tapText('Terms');
    expect(find.textContaining('It never moves, holds or lends money.'), findsOneWidget);
    await app.tapText('Close');
    expect(t.takeException(), isNull);
    await app.stop();
  });
}
