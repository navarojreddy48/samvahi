import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/state.dart';
import '../../core/money/group_ledger.dart';
import '../../core/common/day.dart';
import 'groups_repository.dart';
import '../mutual/mutual.dart';

/// The server takes payments one at a time, and none above what is owed at that moment. A group that was corrected
/// after a payment can't always be replayed that way; it is then left as it is rather than half moved.
bool canShare(GroupDetail g) {
  final counted = <LedgerPayment>[];
  for (final p in g.payments.reversed) {
    if (p.voidedAt != null) continue;
    final soFar = GroupLedger(
      order: [for (final m in g.people) m.id],
      expenses: [for (final e in g.expenses.reversed) if (e.voidedAt == null) LedgerExpense(payer: e.payerId, shares: g.shares[e.id]!)],
      payments: counted,
    );
    if (p.amount > soFar.available(p.payerId, p.receiverId)) return false;
    counted.add(LedgerPayment(payer: p.payerId, receiver: p.receiverId, amount: p.amount, state: p.receiverId == g.user.id ? PaymentState.counted : PaymentState.waiting));
  }
  return true;
}

/// Moves a group kept on this phone to the account, with its bills and payments, so that linked people see it. Everyone
/// starts as a guest, which lets their bills be recorded, and the linked ones are then added as themselves. Payments
/// someone else received wait for them to say so. The phone's copy is kept among the deleted groups.
///
/// The local IDs are the operation IDs, so trying again after a lost connection carries on instead of repeating.
Future<({String? scope, String? refusal})> shareGroup(WidgetRef ref, GroupDetail g, Map<String, String> linked) async {
  if (!canShare(g)) return (scope: null, refusal: 'CANT_MOVE');
  final keep = ref.listenManual(sharedProvider, (_, _) {});
  final repo = ref.read(groupsProvider);
  try {
    await ref.read(sharedProvider.future);
    final shared = ref.read(sharedProvider.notifier);
    final (made, no) = await shared.step('create_group', {'operation_id': g.group.id, 'p_name': g.group.name});
    if (made == null) return (scope: null, refusal: no);
    final scope = made['scope_id'] as String, ids = {g.user.id: made['member_id'] as String};

    for (final p in g.people.where((p) => !p.isUser)) {
      final (added, no) = await shared.step('add_guest', {'operation_id': p.id, 'p_scope': scope, 'p_name': p.name});
      if (added == null) return (scope: scope, refusal: no);
      ids[p.id] = added['member_id'] as String;
    }
    for (final e in g.expenses.reversed.where((e) => e.voidedAt == null)) {
      final (added, no) = await shared.step('record_expense', {
        'operation_id': e.id, 'p_scope': scope, 'p_expense': e.id, 'p_payer': ids[e.payerId], 'p_amount': '${e.amount}', 'p_date': e.date,
        'p_description': e.description, 'p_among': [for (final p in g.shares[e.id]!.keys) ids[p]], 'p_time': ?e.time,
      });
      if (added == null) return (scope: scope, refusal: no);
    }
    for (final p in g.payments.reversed.where((p) => p.voidedAt == null)) {
      final (added, no) = await shared.step('record_settlement', {
        'operation_id': p.id, 'p_scope': scope, 'p_settlement': p.id, 'p_payer': ids[p.payerId], 'p_receiver': ids[p.receiverId],
        'p_amount': '${p.amount}', 'p_date': p.date, 'p_time': ?p.time,
      });
      if (added == null) return (scope: scope, refusal: no);
    }
    for (final p in g.people.where((p) => !p.isUser)) {
      final account = linked[personKey(p.name)];
      if (account == null) continue;
      final (_, no) = await shared.step('add_linked_member', {'p_scope': scope, 'p_account': account, 'p_guest': ids[p.id]});
      // Someone no longer linked stays a guest.
      if (no != null && no != 'NOT_FOUND') return (scope: scope, refusal: no);
    }
    await repo.setDeleted(g.group.id, deleted: true);
    await shared.refresh();
    return (scope: scope, refusal: null);
  } finally {
    keep.close();
  }
}
