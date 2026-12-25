import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/money/group_ledger.dart';

/// The cases the server runs too (supabase/tests/group_test.sql), so the two calculations can't drift apart.
void main() {
  const order = ['A', 'B', 'C', 'D'];
  final cases = (jsonDecode(File('supabase/tests/group_cases.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();

  for (final c in cases) {
    test(c['name'] as String, () {
      final bills = <int, (String, Map<String, int>)>{};
      final disputes = <int, Set<String>>{};
      final payments = <int, LedgerPayment>{};
      Map<String, int> split(int amount, String payer, String among) =>
          splitEqually(amount, payer: payer, among: among.split('').toSet(), order: order);

      for (final s in (c['steps'] as List).cast<List<dynamic>>()) {
        final action = s[0] as String, who = s[1] as String, id = s[2] as int;
        switch (action) {
          case 'expense':
            bills[id] = (s[3] as String, split(s[4] as int, s[3] as String, s[5] as String));
          case 'correct':
            final payer = bills[id]!.$1;
            bills[id] = (payer, split(s[3] as int, payer, s[4] as String));
          case 'dispute':
            disputes.putIfAbsent(id, () => {}).add(who);
          case 'withdraw':
            disputes[id]!.remove(who);
          case 'pay':
            payments[id] = LedgerPayment(payer: who, receiver: s[3] as String, amount: s[4] as int, state: PaymentState.waiting);
          case 'confirm':
            final p = payments[id]!;
            payments[id] = LedgerPayment(payer: p.payer, receiver: p.receiver, amount: p.amount);
        }
      }
      final ledger = GroupLedger(
        order: order,
        expenses: [for (final e in bills.entries) LedgerExpense(payer: e.value.$1, shares: e.value.$2, disputedBy: disputes[e.key] ?? const {})],
        payments: payments.values.toList(),
      );
      expect([for (final p in order) ledger.positions[p]!.ledger], c['ledger']);
      expect([for (final p in order) ledger.positions[p]!.disputed], c['disputed']);
      expect(ledger.brokenRule(), null);
    });
  }
}
