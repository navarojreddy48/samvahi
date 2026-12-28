import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/state.dart';
import '../backup/cloud_backup.dart';
import '../../core/common/day.dart';
import '../../core/database/account_database.dart';
import '../../core/security/session_store.dart';
import '../../core/security/sign_in_link.dart';

typedef SignedIn = ({String id, String email});

/// The screen a notification is about, or null. Only a well-formed ID is accepted. The screen itself shows nothing to
/// an account that doesn't have it (FR-50).
String? screenFor(Map<String, Object?> data) {
  final id = data['scope'];
  if (id is! String || !RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(id)) return null;
  return switch (data['kind']) {
    'mutual' => '/shared/$id',
    'group' => '/shared-groups/$id',
    _ => null,
  };
}

/// The server, replaced in tests. Nothing about any private record goes through it.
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

  /// Gets this phone an address for notifications, asking for permission, or null where there is none.
  Future<String?> pushToken();

  /// Forgets that address, so nothing more arrives.
  Future<void> dropPushToken();

  /// Asks the server to send what is waiting. Nothing is passed or returned.
  Future<void> sendNotices();

  /// The screen to open each time a notification is tapped, including the tap that started the app.
  Stream<String> get tapped;

  /// Runs one function in the server's `api` schema. Its answer says `applied`, or `refused` with a code.
  Future<Map<String, Object?>> call(String function, Map<String, Object?> input);
}

/// Each flavour's server. A flavour without one works only on the phone. The publishable key is meant to be in apps;
/// every secret stays on the server.
// Publishable keys are meant to be in the app; the database rules protect the data.
const _servers = {
  'dev': (url: 'https://qwmywndewtrzqujetxeh.supabase.co', key: 'sb_publishable_l307Vy56nGWQEGHpPVSe1g_h5TStG3i'),
  'prod': (url: 'https://lqytxuunifdqutwyyavx.supabase.co', key: 'sb_publishable_en_lWP3b2a6y3ZdJ7iM0lQ_x6lgNNSD'),
};

class SupabaseSignIn implements SignIn {
  static const _pending = WaitingMark();
  static Future<SupabaseClient>? _started;

  /// Started on first use, so the app contacts no server until someone opens sign-in.
  Future<SupabaseClient> _client() =>
      _started ??= Supabase.initialize(url: _servers[appFlavor]!.url, publishableKey: _servers[appFlavor]!.key, authOptions: signInOptions(), debug: false)
          .then((s) => s.client)
          .onError<Object>((error, stack) {
            _started = null;
            Error.throwWithStackTrace(error, stack);
          });

  Future<GoTrueClient> _auth() async => (await _client()).auth;

  @override
  Future<String?> pushToken() async {
    await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission();
    // The newer register() hands out another kind of address. This one is still supported and matches the sender.
    return messaging.getToken(); // ignore: deprecated_member_use
  }

  @override
  Future<void> dropPushToken() async {
    await Firebase.initializeApp();
    await FirebaseMessaging.instance.deleteToken(); // ignore: deprecated_member_use
  }

  @override
  Future<void> sendNotices() async => (await _client()).functions.invoke('notify');

  @override
  Stream<String> get tapped async* {
    await Firebase.initializeApp();
    final first = await FirebaseMessaging.instance.getInitialMessage();
    if (first != null) {
      if (screenFor(first.data) case final screen?) yield screen;
    }
    await for (final message in FirebaseMessaging.onMessageOpenedApp) {
      if (screenFor(message.data) case final screen?) yield screen;
    }
  }

  @override
  Future<Map<String, Object?>> call(String function, Map<String, Object?> input) async =>
      Map<String, Object?>.from(await (await _client()).schema('api').rpc<dynamic>(function, params: input) as Map);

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

/// Null where the flavour has no server.
final signInProvider = Provider<SignIn?>((_) => _servers.containsKey(appFlavor) ? SupabaseSignIn() : null);

/// Whether the server knows this account. [needed]: it has no profile yet. [unknown]: not asked, or no answer.
enum Profile { unknown, needed, ready }

/// [unavailable]: signed in, but this account's data on the phone can't be opened. [ended]: the server refused this phone.
/// [othersSignedOut]: the result of the last "sign out other devices".
typedef Account = ({String? email, bool failed, bool unavailable, Profile profile, bool ended, int? othersSignedOut});

/// The server no longer accepts this sign-in, for example because another phone signed it out.
class _SessionEnded implements Exception {}

class _ServerRefused implements Exception {}

final accountProvider = AsyncNotifierProvider<AccountNotifier, Account>(AccountNotifier.new, retry: (_, _) => null);

class AccountNotifier extends AsyncNotifier<Account> {
  SignIn get _signIn => ref.read(signInProvider)!;

  @override
  Future<Account> build() => _read();

  Future<void> start() => _run(_signIn.start);

  /// Signing out removes the account's data from the phone, keeping only unsent entries (FR-09). Data that can't be opened is
  /// kept, as it can't be checked.
  Future<void> signOut() => _run(() async {
    final user = await _signIn.user();
    if (user == null) return;
    final unavailable = state.value?.unavailable ?? true;
    await _stopNotices();
    try {
      await _signIn.signOut();
    } finally {
      // The session can be gone even when the server couldn't be told.
      if (!unavailable && await _signIn.user() == null) await _withAccounts((a) => a.leave(user.id));
    }
  });

  bool _notified = false;

  /// Tells the server where to reach this phone, once each time the app runs. Without it everything else still works.
  Future<void> _startNotices() async {
    if (_notified) return;
    final signIn = _signIn; // Read once: this can outlast the screen that started it.
    try {
      final token = await signIn.pushToken();
      if (token == null) return;
      _notified = (await signIn.call('set_push_token', {'p_token': token}))['status'] == 'applied';
      if (_notified) await sendMuted();
    } on Exception {
      // No Google services, no network or no permission: tried again the next time.
    }
  }

  /// Tells the server what this phone has turned off. When it can't be reached now, it is told at the next start.
  Future<void> sendMuted() async {
    if (!_notified) return;
    try {
      await _signIn.call('set_muted', {'p_muted': ref.read(prefsProvider).muted});
    } on Exception {
      // See above.
    }
  }

  Future<void> _stopNotices() async {
    _notified = false;
    try {
      await _signIn.call('set_push_token', {'p_token': null});
      await _signIn.dropPushToken();
    } on Exception {
      // Signing out never waits for this; a signed-out phone's address is dropped when a send fails.
    }
  }

  /// The name others see. Null when it can't be had now.
  Future<String?> myName() async {
    try {
      final answer = await _signIn.call('my_profile', {});
      return answer['status'] == 'applied' ? answer['display_name'] as String? : null;
    } on Exception {
      return null;
    }
  }

  /// False when the new name wasn't saved.
  Future<bool> rename(String name) async {
    try {
      return (await _signIn.call('update_profile', {'operation_id': newId(), 'p_name': name.trim()}))['status'] == 'applied';
    } on Exception {
      return false;
    }
  }

  /// Account deletion (FR-66). Null when done, otherwise why not. Private records on the phone are not touched.
  Future<String?> deleteAccount() async {
    var problem = 'OFFLINE';
    var done = false;
    await _run(() async {
      final user = await _signIn.user();
      if (user == null) return;
      // Unsent entries are sent or removed by the person first, never dropped by a deletion (SY-18).
      if (await _inAccount(user.id, (db) async => (await db.select(db.outbox).get()).any((i) => i.state != 'synced'))) {
        problem = 'UNSENT';
        return;
      }
      final answer = await _signIn.call('request_deletion', {'operation_id': newId(), 'p_confirm': true});
      if (answer['code'] == 'SIGNED_OUT') _refused(answer);
      if (answer['status'] != 'applied') {
        problem = '${answer['code']}';
        return;
      }
      done = true;
      await ref.read(vaultProvider.notifier).leaveRecordsToGuest();
      try {
        await _signIn.signOut();
      } on Exception {
        // The account is already gone on the server; only the copy on the phone matters.
      }
      await _withAccounts((a) => a.remove(user.id));
    });
    return done ? null : problem;
  }

  /// Any app can send a link here, so everything but the code of a waiting sign-in is ignored.
  Future<void> onLink(Uri link) async {
    final code = signInCode(link, waiting: await _signIn.waiting());
    if (code != null) await _run(() => _signIn.finish(code));
  }

  /// The name and the age confirmation go to the server only when the person presses save (FR-05).
  Future<void> register(String displayName, {required bool adult}) => _run(() async {
    final user = await _signIn.user(), name = displayName.trim();
    if (user == null || !adult || name.isEmpty || name.length > 60) return;
    // A lost answer is retried with the same operation ID, so it can't create a second profile (SY-04).
    var saved = await _inAccount(user.id, (db) => db.read('profileOperation'));
    final before = saved == null ? null : jsonDecode(saved) as Map<String, dynamic>;
    final id = before?['name'] == name ? before!['id'] as String : newId();
    await _inAccount(user.id, (db) => db.write('profileOperation', jsonEncode({'id': id, 'name': name})));
    final answer = await _signIn.call('register_profile', {'operation_id': id, 'display_name': name, 'age_confirmed': adult});
    // INVALID also means "already registered": registering the phone then succeeds.
    if (answer['status'] != 'applied' && answer['code'] != 'INVALID') _refused(answer);
    if (!await _registerPhone(user.id)) throw _ServerRefused();
  });

  Future<void> signOutOthers() async {
    int? count;
    await _run(() async {
      final answer = await _signIn.call('revoke_other_sessions', {'operation_id': newId()});
      if (answer['status'] != 'applied') _refused(answer);
      count = (answer['revoked'] as num).toInt();
    });
    if (count != null && state.value != null) {
      final s = state.value!;
      state = AsyncData((email: s.email, failed: s.failed, unavailable: s.unavailable, profile: s.profile, ended: s.ended, othersSignedOut: count));
    }
  }

  Never _refused(Map<String, Object?> answer) => throw answer['code'] == 'SIGNED_OUT' ? _SessionEnded() : _ServerRefused();

  /// False when the account has no profile yet.
  Future<bool> _registerPhone(String user) async {
    final answer = await _signIn.call('register_device', {'operation_id': newId()});
    if (answer['code'] == 'INVALID') return false;
    if (answer['status'] != 'applied') _refused(answer);
    await _inAccount(user, (db) => db.write('phoneRegistered', 'yes'));
    return true;
  }

  /// One account step at a time, and never while the database sets are being restored or switched.
  Future<void> _withAccounts(Future<void> Function(AccountStore) work) async {
    await ref.read(vaultProvider.future);
    final vault = ref.read(vaultProvider.notifier);
    await vault.whenFree(() async => work(AccountStore(await vault.rootSets(), background: ref.read(databaseInBackgroundProvider))));
  }

  /// Opens the account's own file for one step and closes it again. Server calls are made outside, so they never hold up a restore.
  Future<T> _inAccount<T>(String user, Future<T> Function(AccountDatabase) work) async {
    late T result;
    await _withAccounts((a) async {
      final db = await a.open(user);
      try {
        result = await work(db);
      } finally {
        await db.close();
      }
    });
    return result;
  }

  /// Creates or checks the account's own encrypted file, then makes sure the server knows this phone.
  Future<Account> _read({bool failed = false, bool ended = false}) async {
    var user = await _signIn.user();
    var unavailable = false;
    var profile = Profile.unknown;
    await _showRecordsOf(user?.id);
    if (user != null) {
      try {
        if (await _inAccount(user.id, (db) => db.read('phoneRegistered')) != null) {
          profile = Profile.ready;
        } else {
          profile = await _registerPhone(user.id) ? Profile.ready : Profile.needed;
        }
      } on AccountUnavailable {
        unavailable = true;
      } on _SessionEnded {
        await _endSession();
        user = await _signIn.user();
        await _showRecordsOf(user?.id);
        ended = true;
      } on Exception {
        failed = true;
      }
    }
    if (user != null && profile == Profile.ready) {
      unawaited(_startNotices());
      unawaited(ref.read(cloudProvider.notifier).sync());
    }
    return (email: user?.email, failed: failed, unavailable: unavailable, profile: profile, ended: ended, othersSignedOut: null);
  }

  /// Each account has its own records on the phone, and the guest has another set.
  Future<void> _showRecordsOf(String? user) async {
    await ref.read(vaultProvider.future);
    await ref.read(vaultProvider.notifier).useProfile(user);
  }

  /// The account's data stays on the phone, so unsent entries survive until the same account signs in again.
  Future<void> _endSession() async {
    try {
      await _signIn.signOut();
    } on Exception {
      // The server has already refused this session; only the copy on the phone matters.
    }
  }

  /// A failure is shown on the screen. Its text isn't kept: it could hold an address or a code (SE-05).
  Future<void> _run(Future<void> Function() action) async {
    var failed = false, ended = false;
    try {
      await future;
      await action();
    } on _SessionEnded {
      await _endSession();
      ended = true;
    } on Exception {
      failed = true;
    }
    try {
      state = AsyncData(await _read(failed: failed, ended: ended));
    } on Exception {
      final s = state.value;
      state = AsyncData((email: s?.email, failed: true, unavailable: s?.unavailable ?? false, profile: s?.profile ?? Profile.unknown, ended: ended, othersSignedOut: null));
    }
  }
}
