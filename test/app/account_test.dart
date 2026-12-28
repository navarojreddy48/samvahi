import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/app/theme.dart';
import 'package:samvahi/core/security/sign_in_link.dart';
import 'package:samvahi/features/account/account.dart';
import 'package:samvahi/features/settings/settings_screens.dart';
import 'package:samvahi/l10n/app_localizations.dart';

import '../support.dart';
import 'harness.dart';

class FakeSignIn implements SignIn {
  SignedIn? person;
  SignedIn next = (id: 'user-a', email: 'invented@example.com');
  bool pending = false, broken = false;
  final codes = <String>[];

  @override
  Future<SignedIn?> user() async => person;
  @override
  Future<bool> waiting() async => pending;
  @override
  Future<void> start() async => pending = true;
  @override
  Future<void> finish(String code) async {
    pending = false;
    codes.add(code);
    if (broken) throw Exception('invented');
    person = next;
  }

  @override
  Future<String?> pushToken() async => address;
  @override
  Future<void> dropPushToken() async => dropped++;
  @override
  Stream<String> get tapped => taps.stream;
  final taps = StreamController<String>.broadcast();
  @override
  Future<void> sendNotices() async => sends++;

  String? address;
  int dropped = 0, sends = 0;

  @override
  Future<void> signOut() async => person = null;

  /// What the server does, by account and phone.
  final profiles = <String, String>{};
  final calls = <(String, Map<String, Object?>)>[];
  final refusals = <String, String>{};
  bool offline = false, answerLost = false;

  @override
  Future<Map<String, Object?>> call(String function, Map<String, Object?> input) async {
    if (offline) throw Exception('invented');
    calls.add((function, input));
    if (refusals[function] case final code?) return {'status': 'refused', 'code': code};
    if (function == 'register_profile') {
      profiles[person!.id] = input['display_name'] as String;
      if (answerLost) {
        answerLost = false;
        throw Exception('invented');
      }
    } else if (!profiles.containsKey(person!.id)) {
      return {'status': 'refused', 'code': 'INVALID'};
    }
    if (function == 'update_profile') profiles[person!.id] = input['p_name'] as String;
    return {'status': 'applied', if (function == 'revoke_other_sessions') 'revoked': 1, if (function == 'my_profile') 'display_name': profiles[person!.id]};
  }

  List<Map<String, Object?>> inputs(String function) => [for (final c in calls) if (c.$1 == function) c.$2];
}

class Stuck extends AccountNotifier {
  @override
  Future<Account> build() async =>
      (email: 'invented.person.with.a.long.address@example.com', failed: true, unavailable: true, profile: Profile.unknown, ended: false, othersSignedOut: null);
}

class NoProfile extends AccountNotifier {
  @override
  Future<Account> build() async => (email: 'invented@example.com', failed: false, unavailable: false, profile: Profile.needed, ended: false, othersSignedOut: null);
}

void main() {
  late FakeSignIn server;
  late ProviderContainer container;
  late TestPhone phone;
  setUp(() {
    server = FakeSignIn();
    phone = TestPhone();
    container = ProviderContainer(
      overrides: [
        signInProvider.overrideWithValue(server),
        keyStoreProvider.overrideWithValue(phone.keys),
        filesProvider.overrideWithValue(Future.value(phone.dir)),
        databaseInBackgroundProvider.overrideWithValue(false),
      ],
    );
  });
  tearDown(() async {
    if (phone.root.existsSync()) {
      final v = await container.read(vaultProvider.future);
      if (v is VaultOpen) await v.db.closeSafely();
    }
    container.dispose();
    await phone.close();
  });

  Iterable<String> accountKeys() => phone.keys.map.keys.where((k) => k.startsWith('account.'));

  AccountNotifier account() => container.read(accountProvider.notifier);
  Account state() => container.read(accountProvider).value!;
  final answer = Uri.parse('$signInReturn?code=invented');

  test('a started sign-in is finished once, then signed out', () async {
    await account().start();
    await account().onLink(answer);
    await account().onLink(answer);
    expect(server.codes, ['invented']);
    expect((state().email, state().failed, state().profile), ('invented@example.com', false, Profile.needed));
    await account().signOut();
    expect((state().email, state().failed), (null, false));
  });

  test('deleting the account removes it from the phone; a refusal keeps everything (FR-66)', () async {
    await account().start();
    await account().onLink(answer);
    await account().register('Invented', adult: true);
    expect(accountKeys(), hasLength(1));
    server.refusals['request_deletion'] = 'REAUTH_REQUIRED';
    expect(await account().deleteAccount(), 'REAUTH_REQUIRED');
    expect((state().email, accountKeys().length), ('invented@example.com', 1));
    server.refusals.clear();
    expect(await account().deleteAccount(), isNull);
    expect(state().email, isNull);
    expect(accountKeys(), isEmpty);
    expect(server.calls.last.$2['p_confirm'], isTrue);
  });

  test('a link nobody asked for, or carrying tokens, does nothing', () async {
    await account().onLink(answer);
    await account().start();
    await account().onLink(Uri.parse('$signInReturn#access_token=invented&refresh_token=invented'));
    expect(server.codes, isEmpty);
    expect(state().email, isNull);
  });

  test('a refused code is shown as a failure and nobody is signed in', () async {
    server.broken = true;
    await account().start();
    await account().onLink(answer);
    expect((state().email, state().failed), (null, true));
  });

  test('signing in makes the account its own file and key, and signing out removes them', () async {
    await account().start();
    await account().onLink(answer);
    expect(accountKeys(), hasLength(1));
    await account().signOut();
    expect(accountKeys(), isEmpty);
    server.next = (id: 'user-b', email: 'other@example.com');
    await account().start();
    await account().onLink(answer);
    expect(accountKeys(), hasLength(1));
    expect(state().unavailable, isFalse);
  });

  test('account data that cannot be opened is reported, and signing out keeps it', () async {
    await account().start();
    await account().onLink(answer);
    final name = accountKeys().single;
    phone.keys.map[name] = 'broken';
    container.invalidate(accountProvider);
    expect((await container.read(accountProvider.future)).unavailable, isTrue);
    await account().signOut();
    expect(phone.keys.map[name], 'broken');
  });

  Future<void> signIn() async {
    await account().start();
    await account().onLink(answer);
  }

  test('a new account gives a name and confirms its age, then the phone is registered', () async {
    await signIn();
    expect(state().profile, Profile.needed);
    await account().register('Invented', adult: false);
    await account().register('  ', adult: true);
    await account().register('a' * 61, adult: true);
    expect(server.inputs('register_profile'), isEmpty);
    await account().register(' Invented ', adult: true);
    expect(server.inputs('register_profile').single['display_name'], 'Invented');
    expect((state().profile, state().failed), (Profile.ready, false));
    int asked0() => server.calls.where((c) => c.$1 != 'load_private_backup').length; // The online backup is looked at each time.
    final asked = asked0();
    container.invalidate(accountProvider);
    expect((await container.read(accountProvider.future)).profile, Profile.ready);
    expect(asked0(), asked, reason: 'a registered phone does not ask again');
  });

  test('SY-04: a lost answer is retried with the same operation ID', () async {
    await signIn();
    server.answerLost = true;
    await account().register('Invented', adult: true);
    expect(state().failed, isTrue);
    server.profiles.clear(); // As if the first request had never arrived.
    await account().register('Invented', adult: true);
    final ids = [for (final i in server.inputs('register_profile')) i['operation_id']];
    expect(ids, hasLength(2));
    expect(ids.toSet(), hasLength(1));
  });

  test('without a connection the profile is unknown, not missing', () async {
    server.offline = true;
    await signIn();
    expect((state().email, state().profile, state().failed), ('invented@example.com', Profile.unknown, true));
  });

  test('other devices are signed out and counted', () async {
    server.profiles['user-a'] = 'Invented';
    await signIn();
    await account().signOutOthers();
    expect(state().othersSignedOut, 1);
  });

  test('a phone signed out elsewhere is signed out here, keeping the account data', () async {
    server.profiles['user-a'] = 'Invented';
    await signIn();
    server.refusals['revoke_other_sessions'] = 'SIGNED_OUT';
    await account().signOutOthers();
    expect((state().email, state().ended), (null, true));
    expect(accountKeys(), hasLength(1));
  });

  test('FR-50: a ready account gives the phone\'s address once, and signing out withdraws it first', () async {
    server
      ..address = 'phone-address'
      ..person = (id: 'u1', email: 'invented@example.com')
      ..profiles['u1'] = 'Invented';
    await account().start();
    await account().signOutOthers();
    await pumpEventQueue();
    expect(server.inputs('set_push_token'), hasLength(1));
    await account().signOut();
    expect(server.inputs('set_push_token'), hasLength(2));
    expect(server.dropped, 1);
  });

  test('the name others see can be read and changed, and a lost connection says so', () async {
    await account().start();
    await account().onLink(answer);
    await account().register('Invented Name', adult: true);
    expect(await account().myName(), 'Invented Name');
    expect(await account().rename('  New Name '), isTrue);
    expect(await account().myName(), 'New Name');
    server.offline = true;
    expect((await account().rename('Other'), await account().myName()), (false, null));
  });

  testWidgets('the profile form sends nothing until both fields are given', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [signInProvider.overrideWithValue(server), accountProvider.overrideWith(NoProfile.new)],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark, still: true),
          localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate],
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
          home: const AccountScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    bool enabled() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed != null;
    await tester.scrollUntilVisible(find.text('Save'), 100, scrollable: find.byType(Scrollable).first);
    expect(enabled(), isFalse);
    await tester.enterText(find.byType(TextField), 'Invented');
    await Scrollable.ensureVisible(tester.element(find.byType(CheckboxListTile)), alignment: 0.5); // Clear of the app bar.
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('the account screen fits at 200% text, ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [signInProvider.overrideWithValue(server), vaultProvider.overrideWith(() => FixedVault(const VaultStopped()))],
          child: MaterialApp(
            theme: buildTheme(brightness, still: true),
            localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate],
            builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
            home: const AccountScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Sign in with Google'), 100);
      await tester.ensureVisible(find.text('Sign in with Google'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign in with Google'));
      await tester.pumpAndSettle();
      expect(server.pending, isTrue);
      server.person = (id: 'user-a', email: 'invented.person.with.a.long.address@example.com');
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('a signed-in account with unreadable data fits at 200% text, ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [signInProvider.overrideWithValue(server), accountProvider.overrideWith(Stuck.new)],
          child: MaterialApp(
            theme: buildTheme(brightness, still: true),
            localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate],
            builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
            home: const AccountScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Sign out'), 100);
      expect(find.textContaining('Nothing was deleted'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('first start offers Google or guest, and a guest contacts no server', (tester) async {
    final app = TestApp(tester);
    await app.start(filled: false, welcomed: false, more: [signInProvider.overrideWithValue(server)]);
    expect(find.text('Sign in with Google'), findsOneWidget);
    await app.tapText('Continue as guest');
    await app.tapText("I'm 18 or over");
    await app.tapText('Continue');
    await app.tapText('Not now');
    expect(find.text('Home'), findsWidgets, reason: 'the guest lands on the home screen');
    expect(server.pending, isFalse);
  });

  testWidgets('choosing Google at first start opens sign-in straight away', (tester) async {
    final app = TestApp(tester);
    await app.start(filled: false, welcomed: false, more: [signInProvider.overrideWithValue(server)]);
    expect(server.pending, isFalse, reason: 'nothing is sent until the button is pressed');
    expect(find.textContaining('18 or over'), findsOneWidget);
    await app.tapText('Sign in with Google');
    expect(server.pending, isTrue);
    expect(find.text('Before you start'), findsNothing);
    expect(find.text('Account'), findsWidgets);
  });

  testWidgets('the first screen with both choices fits a small phone at 200% text', (tester) async {
    final app = TestApp(tester);
    await app.start(filled: false, welcomed: false, size: const Size(360, 640), text: 2, more: [signInProvider.overrideWithValue(server)]);
    expect(tester.takeException(), isNull);
    // At this size the buttons scroll with the page.
    await app.tapText('Continue as guest');
    expect(find.text('Before you start'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
