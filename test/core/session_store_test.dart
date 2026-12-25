import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/security/key_store.dart';
import 'package:samvahi/core/security/session_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Stands in for Android: one map per namespace, and a record of every request.
  final spaces = <String, Map<String, String>>{};
  final calls = <(String method, Map<String, String> options)>[];
  setUp(() {
    spaces.clear();
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = (call.arguments as Map).cast<String, Object?>();
        final options = (args['options']! as Map).cast<String, String>();
        calls.add((call.method, options));
        final space = spaces.putIfAbsent(options['storageNamespace']!, () => {});
        final key = args['key'] as String?;
        switch (call.method) {
          case 'read':
            return space[key];
          case 'containsKey':
            return space.containsKey(key);
          case 'write':
            space[key!] = args['value']! as String;
          case 'delete':
            space.remove(key);
          case 'readAll':
            return space;
        }
        return null;
      },
    );
  });

  test('the session is saved, read back and removed', () async {
    const session = SessionStorage();
    expect(await session.hasAccessToken(), isFalse);
    await session.persistSession('invented session');
    expect(await session.hasAccessToken(), isTrue);
    expect(await session.accessToken(), 'invented session');
    await session.removePersistedSession();
    expect(await session.accessToken(), isNull);
  });

  test('the verifier is kept apart from the session and removed alone', () async {
    const verifier = VerifierStorage();
    await const SessionStorage().persistSession('invented session');
    await verifier.setItem(key: 'session', value: 'invented verifier');
    expect(await verifier.getItem(key: 'session'), 'invented verifier');
    await verifier.removeItem(key: 'session');
    expect(await verifier.getItem(key: 'session'), isNull);
    expect(await const SessionStorage().accessToken(), 'invented session');
  });

  test('sign-in values never share a space with database keys, and nothing is wiped', () async {
    spaces[''] = {'private.1': 'invented database key'};
    await const SessionStorage().persistSession('invented session');
    await const VerifierStorage().setItem(key: 'v', value: 'invented verifier');
    await const SessionStorage().removePersistedSession();
    await const VerifierStorage().removeItem(key: 'v');
    for (final (method, options) in calls) {
      expect(options['storageNamespace'], 'samvahi_session', reason: method);
      expect(options['resetOnError'], 'false', reason: method);
      expect(method, isNot(anyOf('deleteAll', 'readAll')));
    }
    expect(spaces[''], {'private.1': 'invented database key'});
    expect(await const AndroidKeyStore().names(), {'private.1'});
  });

  test('sign-in uses PKCE, encrypted storage and no automatic links', () {
    final options = signInOptions();
    expect(options.authFlowType, AuthFlowType.pkce);
    expect(options.detectSessionInUri, isFalse);
    expect(options.localStorage, isA<SessionStorage>());
    expect(options.pkceAsyncStorage, isA<VerifierStorage>());
  });
}
