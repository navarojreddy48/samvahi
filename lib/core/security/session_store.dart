import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Where the sign-in session and the PKCE verifier live: encrypted, and apart from the database keys. A namespace of
/// its own gives separate files and a separate Android Keystore key, so nothing done here can reach those keys.
const _storage = FlutterSecureStorage(
  aOptions: AndroidOptions(storageNamespace: 'samvahi_session', resetOnError: false),
);

/// The only sign-in settings the app may use. The package's defaults keep both values in unencrypted preferences and
/// accept a ready-made token from any link, so links are never handed to it.
FlutterAuthClientOptions signInOptions() => FlutterAuthClientOptions(
  authFlowType: AuthFlowType.pkce,
  localStorage: const SessionStorage(),
  pkceAsyncStorage: const VerifierStorage(),
  detectSessionInUri: false,
);

/// A lost session only means signing in again, so writes don't wait for the disk as database keys do.
class SessionStorage extends LocalStorage {
  const SessionStorage();
  static const _name = 'session';
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: _name);
  @override
  Future<String?> accessToken() => _storage.read(key: _name);
  @override
  Future<void> persistSession(String persistSessionString) => _storage.write(key: _name, value: persistSessionString);
  @override
  Future<void> removePersistedSession() => _storage.delete(key: _name);
}

/// Set from the moment the browser opens until its answer is used. Kept on disk, as Android may stop the app meanwhile.
class WaitingMark {
  const WaitingMark();
  static const _name = 'waiting';
  Future<bool> isSet() => _storage.containsKey(key: _name);
  Future<void> set() => _storage.write(key: _name, value: '1');
  Future<void> clear() => _storage.delete(key: _name);
}

class VerifierStorage extends GotrueAsyncStorage {
  const VerifierStorage();
  static String _name(String key) => 'pkce.$key';
  @override
  Future<String?> getItem({required String key}) => _storage.read(key: _name(key));
  @override
  Future<void> setItem({required String key, required String value}) => _storage.write(key: _name(key), value: value);
  @override
  Future<void> removeItem({required String key}) => _storage.delete(key: _name(key));
}
