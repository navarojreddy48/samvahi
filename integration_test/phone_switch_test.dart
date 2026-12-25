// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:samvahi/core/database/database_sets.dart';
import 'package:samvahi/core/database/private_database.dart';
import 'package:samvahi/core/security/key_store.dart';
import 'package:samvahi/features/debts/debts_repository.dart';

/// The switching fix (S1-11) on a real phone, with its file system and key storage. Invented debts only, in the side app.
/// Interruptions are SIMULATED by throwing at a step: the process is not killed and power is not cut, so this says
/// nothing about sudden power loss.
///
/// Never with `flutter test` or without the side app ID: the test tool can replace or uninstall the development app,
/// which erases its records. Build with --android-project-arg=sideApp=test, check the ID, then install, as
/// phone_test.dart says.
class _Keys implements KeyStore {
  static const _real = AndroidKeyStore();
  static const _prefix = 'switchtest.'; // Never the names a database of this app uses.
  @override
  Future<String?> read(String name) => _real.read('$_prefix$name');
  @override
  Future<void> write(String name, String value) => _real.write('$_prefix$name', value);
  @override
  Future<void> delete(String name) => _real.delete('$_prefix$name');
  @override
  Future<Set<String>> names() async => {
    for (final n in await _real.names())
      if (n.startsWith(_prefix)) n.substring(_prefix.length),
  };
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a damaged pointer never brings older records back', (t) async {
    final home = (await getApplicationSupportDirectory()).path;
    expect(home, contains('local.samvahi.dev.test'), reason: 'run with --android-project-arg=sideApp=test');
    final root = Directory('$home/switch_test');
    final keys = _Keys();
    for (final n in await keys.names()) {
      await keys.delete(n);
    }
    if (root.existsSync()) root.deleteSync(recursive: true);

    DatabaseSets sets([String? stop]) => DatabaseSets(root, keys, onStep: stop == null ? null : (s) => s == stop ? throw 'stopped' : null);
    DateTime clock() => DateTime(2026, 12, 25, 10);
    // One invented debt per version of the records: its person says which version opened.
    Future<void> lend(PrivateDatabase db, String person, int n) => DebtsRepository(db, clock).add(
      n.toRadixString(16).padLeft(32, '0'),
      DebtInput(lent: true, person: person, amount: 1000 + n, date: '2026-12-25'),
    );
    Future<String> value() async {
      final db = await sets().open();
      final rows = await db.select(db.privateDebts).get();
      await db.closeSafely();
      return rows.map((r) => '${r.person} ${r.amount}').join(', ');
    }

    var n = 0;

    Future<void> replaceWith(String v, [String? stop]) => sets(stop).buildSet((path, key) async {
      final db = PrivateDatabase.open(File(path), key, background: false);
      await lend(db, v, ++n);
      await db.closeSafely();
    });

    final first = await sets().open();
    await lend(first, 'SYNTHETIC-0', 0);
    await first.closeSafely();
    // Two switches first, so that both slot files exist, as on a phone that has restored before.
    await replaceWith('SYNTHETIC-1');
    await sets().switchTo('set-0001');
    var now = await value();
    expect(now, 'SYNTHETIC-0 1000');

    for (final stop in ['folder', 'key', 'schema', 'fill', 'verify']) {
      await expectLater(replaceWith('SYNTHETIC-lost', stop), throwsA('stopped'));
      expect(await value(), now, reason: stop);
      print('SWITCH stop at $stop: previous records open');
    }

    for (final stop in ['mark', 'slot', 'switched']) {
      await expectLater(replaceWith('SYNTHETIC-$stop', stop), throwsA('stopped'));
      now = 'SYNTHETIC-$stop ${1000 + n}';
      expect(await value(), now, reason: stop);
      for (final slot in ['slotA', 'slotB']) {
        final f = File('${root.path}/$slot'), good = f.readAsStringSync();
        f.writeAsStringSync('junk', flush: true);
        expect(await value(), now, reason: '$stop, $slot');
        f.writeAsStringSync(good, flush: true);
      }
      print('SWITCH stop at $stop, then either slot damaged: newer records open');
    }

    final current = sets().currentSet!;
    final older = (await sets().safetySets()).first.name;
    await expectLater(sets('back-mark').switchTo(older), throwsA('stopped'));
    final after = await value();
    // One clear set: the chosen one or the one that was current, never a mix or a third one.
    expect(sets().currentSet, anyOf(older, current));
    print('SWITCH stop while going back: ${sets().currentSet == older ? 'chosen' : 'current'} set opens ($after)');

    for (final n in await keys.names()) {
      await keys.delete(n);
    }
    root.deleteSync(recursive: true);
    print('SWITCH ALL PASSED');
  });
}
