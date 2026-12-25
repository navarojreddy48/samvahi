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
  Future<void> signOut() async => person = null;
}

class Stuck extends AccountNotifier {
  @override
  Future<Account> build() async => (email: 'invented.person.with.a.long.address@example.com', failed: true, unavailable: true);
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
    expect(state(), (email: 'invented@example.com', failed: false, unavailable: false));
    await account().signOut();
    expect(state(), (email: null, failed: false, unavailable: false));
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
    expect(state(), (email: null, failed: true, unavailable: false));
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

  for (final brightness in Brightness.values) {
    testWidgets('the account screen fits at 200% text, ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [signInProvider.overrideWithValue(server)],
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
}
