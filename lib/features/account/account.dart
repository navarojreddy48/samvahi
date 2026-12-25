import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/security/session_store.dart';
import '../../core/security/sign_in_link.dart';

/// The sign-in server, replaced in tests. Nothing about any record goes through it.
abstract interface class SignIn {
  /// The signed-in address, or null.
  Future<String?> email();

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
  Future<String?> email() async => (await _auth()).currentUser?.email;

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

typedef Account = ({String? email, bool failed});

final accountProvider = AsyncNotifierProvider<AccountNotifier, Account>(AccountNotifier.new, retry: (_, _) => null);

class AccountNotifier extends AsyncNotifier<Account> {
  SignIn get _signIn => ref.read(signInProvider)!;

  @override
  Future<Account> build() async => (email: await _signIn.email(), failed: false);

  Future<void> start() => _run(_signIn.start);

  Future<void> signOut() => _run(_signIn.signOut);

  /// Any app can send a link here, so everything but the code of a waiting sign-in is ignored.
  Future<void> onLink(Uri link) async {
    final code = signInCode(link, waiting: await _signIn.waiting());
    if (code != null) await _run(() => _signIn.finish(code));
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
    String? email;
    try {
      email = await _signIn.email();
    } on Exception {
      failed = true;
    }
    state = AsyncData((email: email, failed: failed));
  }
}
