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

/// Runs on a real phone, in the app's own storage, inside a separate folder. Uses invented data only.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the phone encrypts, protects the key, and refuses a wrong one', (t) async {
    final root = Directory('${(await getApplicationSupportDirectory()).path}/phone_test');
    if (root.existsSync()) root.deleteSync(recursive: true);
    root.createSync(recursive: true);
    const store = AndroidKeyStore();
    final sets = DatabaseSets(Directory('${root.path}/databases'), store);
    final watch = Stopwatch()..start();
    final db = await sets.open();
    await db.writeSetting('check', 'SYNTHETIC-PHONE-1');
    print('PHONE first open ms: ${watch.elapsedMilliseconds}');
    await db.closeFile();
    final set = sets.currentSet!, path = sets.databasePath(set), key = (await store.read(DatabaseSets.keyName(set)))!;
    expect(String.fromCharCodes(File(path).readAsBytesSync()).contains('SYNTHETIC-PHONE-1'), isFalse);
    expect(String.fromCharCodes(File(path).readAsBytesSync().take(15)), isNot('SQLite format 3'));
    expect(() => openRaw(path, newDatabaseKey()), throwsA(anything));

    watch.reset();
    final again = await sets.open();
    expect(await again.readSetting('check'), 'SYNTHETIC-PHONE-1');
    print('PHONE next open ms: ${watch.elapsedMilliseconds}');
    await again.closeFile();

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
