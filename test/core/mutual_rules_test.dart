import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/features/mutual/mutual.dart';

/// The same cases run against the database functions in supabase/tests/mutual_test.sql.
void main() {
  final cases = (jsonDecode(File('supabase/tests/mutual_cases.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();

  for (final c in cases) {
    test(c['name'] as String, () {
      final entries = <String, SharedEntry>{};
      SharedEntry changed(SharedEntry e, {String? state, int? paise, int? version, String? by}) => SharedEntry(
        id: e.id, owner: e.owner, kind: e.kind, state: state ?? e.state, paise: paise ?? e.paise, version: version ?? e.version, by: by ?? e.by, date: e.date, corrects: e.corrects);
      for (final s in (c['steps'] as List).cast<Map<String, dynamic>>()) {
        final id = '${s['entry']}', by = s['as'] as String, amount = int.tryParse(s['amount'] as String? ?? '');
        final expected = s['expect'] as String? ?? 'applied', all = entries.values;
        if (expected == 'LIMIT') {
          expect(amount, greaterThan(returnableOf(all, s['owner'] as String)), reason: '$s');
        } else if (expected == 'FIX_FIRST') {
          final original = entries['${s['of']}']!;
          expect(balanceOf(all, original.owner) - original.signed + changed(original, paise: amount).signed, isNegative, reason: '$s');
        } else if (expected == 'applied') {
          switch (s['do'] as String) {
            case 'propose':
              entries[id] = SharedEntry(id: id, owner: s['owner'] as String, kind: s['kind'] as String, state: 'pending', paise: amount!, by: by, date: '2026-12-25');
            case 'correct':
              final o = entries['${s['of']}']!;
              entries[id] = SharedEntry(id: id, owner: o.owner, kind: o.kind, state: 'pending', paise: amount!, by: by, date: o.date, corrects: o.id);
            case 'counter':
              final e = entries[id]!;
              entries[id] = changed(e, state: 'pending', paise: amount, version: e.version + 1, by: by);
            case 'approve':
              final e = entries[id]!;
              entries[id] = changed(e, state: 'confirmed');
              if (e.corrects case final o?) entries[o] = changed(entries[o]!, state: 'reversed');
            case final other:
              entries[id] = changed(entries[id]!, state: const {'reject': 'rejected', 'dispute': 'disputed', 'cancel': 'cancelled'}[other]);
          }
        }
        if (s.containsKey('a')) expect((balanceOf(entries.values, 'A'), balanceOf(entries.values, 'B')), (s['a'], s['b']), reason: '$s');
      }
    });
  }

  test('random sequences: allowed returns never make a balance negative', () {
    final random = Random(20261225);
    for (var run = 0; run < 200; run++) {
      final entries = <SharedEntry>[];
      for (var step = 0; step < 60; step++) {
        final waiting = [for (var i = 0; i < entries.length; i++) if (entries[i].state == 'pending') i];
        if (waiting.isNotEmpty && random.nextBool()) {
          final i = waiting[random.nextInt(waiting.length)], e = entries[i];
          entries[i] = SharedEntry(id: e.id, owner: e.owner, kind: e.kind, state: random.nextInt(4) == 0 ? 'rejected' : 'confirmed', paise: e.paise, by: e.by, date: e.date);
        } else {
          final returning = random.nextBool(), free = returnableOf(entries, 'A');
          if (returning && free == 0) continue;
          entries.add(SharedEntry(id: '$step', owner: 'A', kind: returning ? 'returned' : 'received', state: 'pending',
            paise: 1 + random.nextInt(returning ? free : 1000000), by: 'A', date: '2026-12-25'));
        }
        expect(returnableOf(entries, 'A'), greaterThanOrEqualTo(0));
        expect(balanceOf(entries, 'A'), greaterThanOrEqualTo(returnableOf(entries, 'A')));
      }
    }
  });
}
