import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/account_database.dart';
import 'package:samvahi/core/database/database_sets.dart';

import '../support.dart';

const marker = 'SYNTHETIC-ACCOUNT-MARKER';
Matcher unavailable(RecoveryReason r) => throwsA(isA<AccountUnavailable>().having((e) => e.reason, 'reason', r));

void main() {
  late TestPhone phone;
  setUp(() async {
    phone = TestPhone();
    final db = await phone.sets().open();
    await fillSample(db);
    await db.close();
  });
  tearDown(() => phone.close());

  AccountStore store() => AccountStore(phone.sets(), background: false);
  Iterable<String> entries() => phone.keys.map.keys.where((k) => k.startsWith('account.'));
  List<File> files([String? set]) => [
    for (final f in Directory('${phone.root.path}/${set ?? phone.sets().currentSet}').listSync().whereType<File>())
      if (f.uri.pathSegments.last.startsWith('account-')) f,
  ];
  Future<void> put(String user, String value) async {
    final db = await store().open(user);
    await db.write('note', value);
    await db.close();
  }

  Future<String?> get(String user) async {
    final db = await store().open(user);
    try {
      return await db.read('note');
    } finally {
      await db.close();
    }
  }

  test('each account has its own encrypted file and key, and sees only its own data', () async {
    await put('user-a', marker);
    expect(await get('user-b'), isNull);
    expect(await get('user-a'), marker);
    expect(entries(), hasLength(2));
    expect(files(), hasLength(2));
    final keys = [for (final e in entries()) phone.keys.map[e]!];
    expect(keys.toSet(), hasLength(2));
    expect(leaks(phone.dir, [marker, 'user-a', 'account_info', 'SQLite format']), isFalse);
    expect(files().any((f) => f.path.contains('user-')), isFalse);
  });

  test('a restore and going back keep the latest account data', () async {
    await put('user-a', 'before');
    final first = phone.sets().currentSet!;
    final second = await phone.sets().buildSet(null);
    expect(await get('user-a'), 'before');
    await put('user-a', 'after');
    await phone.sets().switchTo(first);
    expect(phone.sets().currentSet, first);
    expect(await get('user-a'), 'after');
    expect(second, isNot(first));
  });

  for (final step in ['accounts', 'verify', 'mark']) {
    test('a restore stopped at "$step" leaves the account as it was, and can be repeated', () async {
      await put('user-a', marker);
      final first = phone.sets().currentSet;
      await expectLater(phone.sets(onStep: (s) => s == step ? throw Exception('stopped') : null).buildSet(null), throwsException);
      await (await phone.sets().open()).close();
      // From "mark" on, the old set is noted as replaced, so the next start completes the switch instead.
      expect(phone.sets().currentSet == first, step != 'mark');
      expect(await get('user-a'), marker);
      await phone.sets().buildSet(null);
      expect(await get('user-a'), marker);
    });
  }

  test('going back, stopped while account files move, keeps the current data', () async {
    final first = phone.sets().currentSet!;
    final second = await phone.sets().buildSet(null);
    await put('user-a', marker);
    await expectLater(phone.sets(onStep: (s) => s == 'back-mark' ? throw Exception('stopped') : null).switchTo(first), throwsException);
    expect(phone.sets().currentSet, second);
    expect(await get('user-a'), marker);
    await phone.sets().switchTo(first);
    expect(await get('user-a'), marker);
  });

  test('a first creation that stopped halfway is finished later', () async {
    await put('user-a', marker);
    final name = entries().single;
    phone.keys.map[name] = phone.keys.map[name]!.replaceFirst('}', ',"unfinished":true}');
    files().single.writeAsBytesSync([1, 2, 3]);
    expect(await get('user-a'), isNull);
    expect(phone.keys.map[name], isNot(contains('unfinished')));
  });

  test('a missing file, wrong key, emptied file or unreadable entry is refused, and nothing is replaced', () async {
    await put('user-a', marker);
    final name = entries().single, value = phone.keys.map[name]!, file = files().single, bytes = file.readAsBytesSync();
    Future<void> refused(RecoveryReason r) async {
      await expectLater(store().open('user-a'), unavailable(r));
      expect(entries(), [name]);
    }

    phone.keys.map[name] = value.replaceFirst(RegExp('[0-9a-f]{64}'), '0' * 64);
    await refused(RecoveryReason.unreadable);
    expect(file.readAsBytesSync(), bytes);
    phone.keys.map[name] = 'broken';
    await refused(RecoveryReason.keyInvalid);
    phone.keys.map[name] = value;
    file.writeAsBytesSync([]);
    await refused(RecoveryReason.damaged);
    file.deleteSync();
    await refused(RecoveryReason.fileMissing);
    expect(file.existsSync(), isFalse);
  });

  test('removing an account destroys its key and every copy, and touches nothing else', () async {
    await put('user-a', marker);
    await put('user-b', marker);
    final first = phone.sets().currentSet!;
    await phone.sets().buildSet(null);
    await store().remove('user-a');
    expect(entries(), hasLength(1));
    expect(files(first), hasLength(1));
    expect(files(), hasLength(1));
    expect(await get('user-b'), marker);
    expect(phone.keys.map.keys.where((k) => k.startsWith('private.')), hasLength(2));
  });
}
