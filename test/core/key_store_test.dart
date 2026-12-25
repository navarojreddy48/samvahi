import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/security/key_store.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  test('SE-02: a key write counts only once the phone confirms it is on disk', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final asked = <Object?>[];
    bool? answer = true;
    messenger.setMockMethodCallHandler(const MethodChannel('samvahi/device'), (c) async {
      asked.add((c.method, (c.arguments as Map)['name'], (c.arguments as Map)['present']));
      return answer;
    });
    const store = AndroidKeyStore();
    await store.write('a', '1');
    await store.delete('a');
    expect(asked, [('keysOnDisk', 'a', true), ('keysOnDisk', 'a', false)]);
    for (final bad in [false, null]) {
      answer = bad;
      await expectLater(store.write('a', '2'), throwsA(isA<PlatformException>()));
    }
  });
}
