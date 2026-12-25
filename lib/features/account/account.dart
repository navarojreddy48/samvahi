import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/state.dart';
import '../../core/database/account_database.dart';
import '../../core/security/session_store.dart';
import '../../core/security/sign_in_link.dart';

typedef SignedIn = ({String id, String email});

/// The sign-in server, replaced in tests. Nothing about any record goes through it.
abstract interface class SignIn {
  /// Who is signed in, or null.
  Future<SignedIn?> user();

  /// Whether a sign-in this app started is still unfinished.
  Future<bool> waiting();

  /// Opens the phone's browser.
  Future<void> start();

  /// Exchanges the one-time code. The waiting mark is removed first, so a link is used once.
  Future<void> finish(String code);
  Future<void> signOut();
}

/// The development project. The publishable key is meant to be in apps; every secret stays on the server.
class SupabaseSignIn implements SignIn {
  static const _url = 'https://qwmywndewtrzqujetxeh.supabase.co';
  static const _key = 'sb_publishable_l307Vy56nGWQEGHpPVSe1g_h5TStG3i';
  static const _pending = WaitingMark();
  static Future<GoTrueClient>? _started;

  /// Started on first use, so the app contacts no server until someone opens sign-in.
  Future<GoTrueClient> _auth() =>
      _started ??= Supabase.initialize(url: _url, publishableKey: _key, authOptions: signInOptions(), debug: false)
          .then((s) => s.client.auth)
          .onError<Object>((error, stack) {
            _started = null;
            Error.throwWithStackTrace(error, stack);
          });

  @override
  Future<SignedIn?> user() async => switch ((await _auth()).currentUser) {
    final u? => (id: u.id, email: u.email ?? ''),
    null => null,
  };

  @override
  Future<bool> waiting() => _pending.isSet();

  @override
  Future<void> start() async {
    final auth = await _auth();
    await _pending.set();
    final opened = await auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: signInReturn,
      authScreenLaunchMode: LaunchMode.externalApplication,
      queryParams: const {'prompt': 'select_account'}, // Always ask which account.
    );
    if (!opened) throw const AuthException('The browser did not open.');
  }

  @override
  Future<void> finish(String code) async {
    final auth = await _auth();
    await _pending.clear();
    await auth.exchangeCodeForSession(code);
  }

  @override
  Future<void> signOut() async => (await _auth()).signOut(scope: SignOutScope.local);
}

/// Null outside the development app, which is the only one with internet access.
final signInProvider = Provider<SignIn?>((_) => appFlavor == 'dev' ? SupabaseSignIn() : null);

/// [unavailable]: signed in, but this account's data on the phone can't be opened.
typedef Account = ({String? email, bool failed, bool unavailable});

final accountProvider = AsyncNotifierProvider<AccountNotifier, Account>(AccountNotifier.new, retry: (_, _) => null);

class AccountNotifier extends AsyncNotifier<Account> {
  SignIn get _signIn => ref.read(signInProvider)!;

  @override
  Future<Account> build() => _read(failed: false);

  Future<void> start() => _run(_signIn.start);

  /// Nothing can be waiting to be sent yet, so signing out removes the account's data from the phone (FR-09). Once there is
  /// an outbox, unsent entries must be checked first. Data that can't be opened is kept, as it can't be checked.
  Future<void> signOut() => _run(() async {
    final user = await _signIn.user();
    if (user == null) return;
    final unavailable = state.value?.unavailable ?? true;
    try {
      await _signIn.signOut();
    } finally {
      // The session can be gone even when the server couldn't be told.
      if (!unavailable && await _signIn.user() == null) await _withAccounts((a) => a.remove(user.id));
    }
  });

  /// Any app can send a link here, so everything but the code of a waiting sign-in is ignored.
  Future<void> onLink(Uri link) async {
    final code = signInCode(link, waiting: await _signIn.waiting());
    if (code != null) await _run(() => _signIn.finish(code));
  }

  /// One account step at a time, and never while the database sets are being restored or switched.
  Future<void> _withAccounts(Future<void> Function(AccountStore) work) async {
    await ref.read(vaultProvider.future);
    final vault = ref.read(vaultProvider.notifier);
    await vault.alone(() async => work(AccountStore(await vault.sets(), background: ref.read(databaseInBackgroundProvider))));
  }

  /// Creates or checks the account's own encrypted file. Nothing reads from it yet, so it isn't held open.
  Future<Account> _read({required bool failed}) async {
    final user = await _signIn.user();
    var unavailable = false;
    if (user != null) {
      try {
        await _withAccounts((a) async => (await a.open(user.id)).close());
      } on AccountUnavailable {
        unavailable = true;
      }
    }
    return (email: user?.email, failed: failed, unavailable: unavailable);
  }

  /// A failure is shown on the screen. Its text isn't kept: it could hold an address or a code (SE-05).
  Future<void> _run(Future<void> Function() action) async {
    var failed = false;
    try {
      await future;
      await action();
    } on Exception {
      failed = true;
    }
    try {
      state = AsyncData(await _read(failed: failed));
    } on Exception {
      state = AsyncData((email: state.value?.email, failed: true, unavailable: state.value?.unavailable ?? false));
    }
  }
}
