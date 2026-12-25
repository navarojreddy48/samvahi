// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:samvahi/core/database/backup_file.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/security/device.dart';
import 'package:samvahi/core/security/key_store.dart';

/// Runs on a real phone, in a side app of its own. Uses invented data only:
/// Never with `flutter test`: it can't set the side app ID, and it uninstalls what it tested. Build it, check the ID,
/// install it, open it and read the log:
///   flutter build apk --debug --flavor dev -t integration_test/phone_test.dart --android-project-arg=sideApp=test
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the phone encrypts, protects the key, and refuses a wrong one', (t) async {
    final home = (await getApplicationSupportDirectory()).path;
    // It stores and deletes keys, and Flutter's test tool uninstalls the app afterwards: only ever as the side app.
    expect(home, contains('local.samvahi.dev.test'), reason: 'run with --android-project-arg=sideApp=test');
    final root = Directory('$home/phone_test');
    if (root.existsSync()) root.deleteSync(recursive: true);
    root.createSync(recursive: true);
    const store = AndroidKeyStore();
    final sets = DatabaseSets(Directory('${root.path}/databases'), store);
    final watch = Stopwatch()..start();
    final db = await sets.open();
    await db.writeSetting('check', 'SYNTHETIC-PHONE-1');
    print('PHONE first open ms: ${watch.elapsedMilliseconds}');
    await db.closeSafely();
    final set = sets.currentSet!, path = sets.databasePath(set), key = (await store.read(DatabaseSets.keyName(set)))!;
    expect(String.fromCharCodes(File(path).readAsBytesSync()).contains('SYNTHETIC-PHONE-1'), isFalse);
    expect(String.fromCharCodes(File(path).readAsBytesSync().take(15)), isNot('SQLite format 3'));
    expect(() => openRaw(path, newDatabaseKey()), throwsA(anything));

    watch.reset();
    final again = await sets.open();
    expect(await again.readSetting('check'), 'SYNTHETIC-PHONE-1');
    print('PHONE next open ms: ${watch.elapsedMilliseconds}');
    await again.closeSafely();

    watch.reset();
    final made = writeBackup(source: path, key: key, out: '${root.path}/b.lbk', passphrase: 'river lamp cousin orange', createdAt: 1, installation: 'phone');
    print('PHONE backup made and checked ms: ${watch.elapsedMilliseconds} entries: ${made.entries}');
    for (var i = 0; i < 3; i++) {
      watch.reset();
      readBackup(path: '${root.path}/b.lbk', passphrase: 'river lamp cousin orange', work: '${root.path}/w$i');
      print('PHONE backup read ms: ${watch.elapsedMilliseconds}');
    }
    expect(() => readBackup(path: '${root.path}/b.lbk', passphrase: 'river lamp cousin', work: '${root.path}/x'), throwsA(isA<BackupRefused>()));

    const device = AndroidDevice();
    print('PHONE sdk: ${await device.sdk()} key: ${await device.keyProtection()} can lock: ${await device.canLock()} free: ${(await device.freeBytes()) >> 30} GB');
    expect(await device.keyProtection(), isIn(['strongbox', 'hardware', 'software', 'unknown']));
    await store.delete(DatabaseSets.keyName(set));
    root.deleteSync(recursive: true);
  });
}
