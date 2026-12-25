import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where database keys live. An interface, so that lost keys and storage errors can be tested.
abstract interface class KeyStore {
  Future<String?> read(String name);
  Future<void> write(String name, String value);
  Future<void> delete(String name);
  Future<Set<String>> names();
}

/// Keys protected by Android Keystore. [AndroidOptions.resetOnError] must stay false: its default erases keys after an
/// error, which would make records unreadable for good (SE-02).
class AndroidKeyStore implements KeyStore {
  const AndroidKeyStore();
  static const _storage = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));
  @override
  Future<String?> read(String name) => _storage.read(key: name);
  @override
  Future<void> write(String name, String value) async {
    await _storage.write(key: name, value: value);
    await _onDisk(name, present: true);
  }

  @override
  Future<void> delete(String name) async {
    await _storage.delete(key: name);
    await _onDisk(name, present: false);
  }

  /// The package returns before the key is on disk. Android's own `commit()` waits for that. Nothing may depend on a key until this has succeeded.
  Future<void> _onDisk(String name, {required bool present}) async {
    final done = await const MethodChannel('samvahi/device').invokeMethod<bool>('keysOnDisk', {'name': name, 'present': present});
    if (done != true) throw PlatformException(code: 'keysOnDisk', message: 'The key could not be stored safely.');
  }

  @override
  Future<Set<String>> names() async => (await _storage.readAll()).keys.toSet();
}
