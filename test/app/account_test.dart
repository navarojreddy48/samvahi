import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/app/theme.dart';
import 'package:samvahi/core/security/sign_in_link.dart';
import 'package:samvahi/features/account/account.dart';
import 'package:samvahi/features/settings/settings_screens.dart';
import 'package:samvahi/l10n/app_localizations.dart';

class FakeSignIn implements SignIn {
  String? address;
  bool pending = false, broken = false;
  final codes = <String>[];

  @override
  Future<String?> email() async => address;
  @override
  Future<bool> waiting() async => pending;
  @override
  Future<void> start() async => pending = true;
  @override
  Future<void> finish(String code) async {
    pending = false;
    codes.add(code);
    if (broken) throw Exception('invented');
    address = 'invented@example.com';
  }

  @override
  Future<void> signOut() async => address = null;
}

void main() {
  late FakeSignIn server;
  late ProviderContainer container;
  setUp(() {
    server = FakeSignIn();
    container = ProviderContainer(overrides: [signInProvider.overrideWithValue(server)]);
  });
  tearDown(() => container.dispose());

  AccountNotifier account() => container.read(accountProvider.notifier);
  Account state() => container.read(accountProvider).value!;
  final answer = Uri.parse('$signInReturn?code=invented');

  test('a started sign-in is finished once, then signed out', () async {
    await account().start();
    await account().onLink(answer);
    await account().onLink(answer);
    expect(server.codes, ['invented']);
    expect(state(), (email: 'invented@example.com', failed: false));
    await account().signOut();
    expect(state(), (email: null, failed: false));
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
    expect(state(), (email: null, failed: true));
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
      server.address = 'invented.person.with.a.long.address@example.com';
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  }
}
