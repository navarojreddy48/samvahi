import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/database/backup_file.dart';
import 'package:samvahi/core/database/cipher.dart';
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/money/paise.dart';
import 'package:samvahi/features/debts/debts_repository.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

import '../support.dart';

const pass = 'invented passphrase 42';

void main() {
  late TestPhone phone;
  setUp(() => phone = TestPhone());
  tearDown(() => phone.close());

  test('each person has both sides added up, and names match whatever the capitals', () async {
    final db = await phone.sets().open(), repo = DebtsRepository(db, testClock);
    await repo.addContact(tid(30), 'Ravi');
    await repo.addContact(tid(31), 'Meena');
    await repo.add(tid(1), const DebtInput(lent: true, person: ' ravi ', amount: 50000, date: '2026-12-01'));
    await repo.add(tid(2), const DebtInput(lent: false, person: 'Ravi', amount: 20000, date: '2026-12-02'));
    await repo.repay(tid(3), tid(1), 10000, '2026-12-03');
    await expectLater(repo.addContact(tid(32), 'RAVI'), throwsA(isA<RuleRefused>()));
    final people = peopleFrom(await repo.watchContacts().first, await repo.watchAll().first);
    expect([for (final p in people) (p.name, p.owesYou, p.youOwe)], [('Ravi', 20000, 0), ('Meena', 0, 0)]);
    await db.close();
  });

  test('records from before people were saved are kept by the upgrade', () async {
    var db = await phone.sets().open();
    await fillSample(db);
    await db.close();
    final sets = phone.sets();
    await (await sets.open()).close();
    final path = sets.databasePath(sets.currentSet!), key = phone.keys.map[DatabaseSets.keyName(sets.currentSet!)]!;
    openRaw(path, key)
      ..execute('DROP TABLE contacts')
      ..execute('ALTER TABLE private_debts DROP COLUMN time')
      ..execute('ALTER TABLE private_repayments DROP COLUMN time')
      ..execute('ALTER TABLE local_expenses DROP COLUMN time')
      ..execute('ALTER TABLE local_payments DROP COLUMN time')
      ..userVersion = 1
      ..close();
    await phone.sets().verifyCurrent(); // The checks must accept the earlier structure.
    db = await phone.sets().open();
    final repo = DebtsRepository(db, testClock);
    expect((await repo.watchAll().first).length, 2);
    expect(await repo.outstanding(lent: true), 125000);
    await repo.addContact(tid(30), 'Ravi');
    expect((await repo.watchContacts().first).single.name, 'Ravi');
    await repo.add(tid(31), const DebtInput(lent: true, person: 'Ravi', amount: 100, date: '2026-12-20', time: '18:45'));
    expect((await repo.watchAll().first).firstWhere((d) => d.debt.id == tid(31)).debt.time, '18:45');
    await db.close();
  });

  test('group bills and payments from before times were kept are upgraded', () async {
    var db = await phone.sets().open();
    await fillSample(db);
    await db.close();
    final sets = phone.sets();
    await (await sets.open()).close();
    openRaw(sets.databasePath(sets.currentSet!), phone.keys.map[DatabaseSets.keyName(sets.currentSet!)]!)
      ..execute('ALTER TABLE local_expenses DROP COLUMN time')
      ..execute('ALTER TABLE local_payments DROP COLUMN time')
      ..userVersion = 2
      ..close();
    await phone.sets().verifyCurrent();
    db = await phone.sets().open();
    expect([for (final e in await db.select(db.localExpenses).get()) e.time], everyElement(isNull));
    await db.close();
  });

  test('a backup made before people were saved still restores', () async {
    final sets = phone.sets();
    final db = await sets.open();
    await fillSample(db);
    await db.close();
    final set = sets.currentSet!, out = '${phone.dir.path}/old.backup';
    writeBackup(source: sets.databasePath(set), key: phone.keys.map[DatabaseSets.keyName(set)]!, out: out, passphrase: pass, createdAt: 1766600000000, installation: tid(9), iterations: minIterations);
    // Turn it into what the earlier app wrote: no people table, schema 1.
    final bytes = File(out).readAsBytesSync(), body = File('$out.body')..writeAsBytesSync(bytes.sublist(32));
    raw.sqlite3.open(body.path)
      ..execute("PRAGMA key = '$pass'")
      ..execute('PRAGMA kdf_iter = $minIterations')
      ..execute('DROP TABLE contacts')
      ..execute('ALTER TABLE private_debts DROP COLUMN time')
      ..execute('ALTER TABLE private_repayments DROP COLUMN time')
      ..execute('ALTER TABLE local_expenses DROP COLUMN time')
      ..execute('ALTER TABLE local_payments DROP COLUMN time')
      ..execute('UPDATE backup_info SET schema_version = 1')
      ..close();
    File(out).writeAsBytesSync([...bytes.sublist(0, 32), ...body.readAsBytesSync()]);
    expect(readBackup(path: out, passphrase: pass, work: '$out.w').entries, 2);
    await sets.buildSet((p, k) async => restoreRows(path: out, passphrase: pass, work: '$out.w', target: p, key: k));
    final restored = await phone.sets().open();
    expect((await DebtsRepository(restored, testClock).watchAll().first).length, 2);
    await restored.close();
  });
}
