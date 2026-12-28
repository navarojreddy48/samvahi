import 'dart:convert';

import '../../core/database/account_database.dart';
import '../../core/money/group_ledger.dart';

/// A shared group as the server last reported it. Balances are worked out from its records by the same rules the
/// server uses (supabase/tests/group_cases.json checks that they agree).
class GroupMember {
  const GroupMember({required this.id, required this.order, required this.state, required this.role, required this.guest, this.name});
  final String id, state, role;
  final int order;
  final bool guest;
  final String? name;

  bool get active => state == 'active';

  /// Guests and people who cut contact can't answer for themselves.
  bool get absent => guest || state == 'disconnected' || state == 'deleted';
}

class GroupBill {
  const GroupBill({required this.id, required this.seq, required this.version, required this.voided, required this.payer, required this.createdBy,
    required this.paise, required this.date, required this.shares, required this.disputes, this.description, this.time});
  final String id, payer, createdBy, date;
  final String? time;
  final int seq, version, paise;
  final bool voided;
  final String? description;
  final Map<String, int> shares;
  final Set<String> disputes;
}

class GroupPayment {
  const GroupPayment({required this.id, required this.seq, required this.version, required this.payer, required this.receiver, required this.recordedBy,
    required this.paise, required this.date, required this.status, this.reversalAskedBy, this.time});
  final String id, payer, receiver, recordedBy, date, status;
  final String? time;
  final int seq, version, paise;
  final String? reversalAskedBy;

  bool get waiting => status == 'pending' || status == 'on_behalf';

  /// Something a person may still have to do about it.
  bool get open => waiting || status == 'disputed' || status == 'cannot_confirm';
}

typedef GroupInvitation = ({String id, String state, String? guest, String? name, String? checkCode});

typedef BalanceChange = ({String id, int before, int after, int heldBefore, int heldAfter});

/// What a member may do with a payment (BR-20, BR-26, BR-27, BR-28). The server decides again.
enum PaymentStep { confirm, reject, cancel, acknowledge, withdrawAcknowledgement, dispute, reverse, notPaid, trackedElsewhere, recordRest }

class SharedGroup {
  SharedGroup(this.id);
  final String id;
  String name = '', state = 'active', meId = '';
  final members = <GroupMember>[];
  final bills = <GroupBill>[];
  final payments = <GroupPayment>[];
  final invitations = <GroupInvitation>[];

  /// Members this person has blocked, and what people are owed only because a bill was corrected or removed (BR-25).
  final blocked = <String>{};
  final credits = <String, int>{};

  /// Members this person is linked with (member to account), and the names they saved for them, which stay on the phone.
  final accounts = <String, String>{}, savedNames = <String, String>{};

  /// Removed from this person's own list; the others still have it.
  bool hidden = false;

  /// A blocked person's words stay hidden until asked for (WF-05).
  bool noteHidden(GroupBill b) => b.description != null && (blocked.contains(b.createdBy) || blocked.contains(b.payer));
  String? noteOf(GroupBill b) => noteHidden(b) ? null : b.description;

  /// Sent by the server only to someone who left, who doesn't receive enough to work it out.
  int? serverLedger, serverHeld;

  GroupMember? member(String id) => members.where((m) => m.id == id).firstOrNull;
  GroupMember? get me => member(meId);
  bool get former => me?.state == 'former';
  bool get admin => me != null && me!.active && me!.role != 'member';
  bool get owner => me != null && me!.active && me!.role == 'owner';

  /// Null for someone who left: they are shown their own figures only.
  late final GroupLedger? ledger = former ? null : _ledger({for (final b in bills) if (!b.voided) b.id: _entry(b.payer, b.shares, b.disputes)});

  LedgerExpense _entry(String payer, Map<String, int> shares, Set<String> disputes) =>
      LedgerExpense(payer: payer, disputedBy: disputes, shares: {for (final m in members) if (shares[m.id] != null) m.id: shares[m.id]!});

  GroupLedger _ledger(Map<String, LedgerExpense> expenses) => GroupLedger(
          order: [for (final m in members) m.id],
          expenses: [for (final b in bills) ?expenses[b.id]],
          payments: [
            for (final p in payments)
              if (switch (p.status) {
                'confirmed' || 'acknowledged' => PaymentState.counted,
                'pending' || 'on_behalf' => PaymentState.waiting,
                'disputed' => PaymentState.disputed,
                _ => null,
              }
                  case final PaymentState s)
                LedgerPayment(payer: p.payer, receiver: p.receiver, amount: p.paise, state: s),
          ],
        );

  /// Whose balance changes if [bill] is corrected to [amount] shared by [among], or removed when [amount] is null (BR-25).
  /// Null for someone who left, who can't work it out. Throws if the amount can't be split that way.
  List<BalanceChange>? preview(GroupBill bill, {int? amount, Set<String> among = const {}}) {
    final now = ledger;
    if (now == null) return _ownPreview(bill, amount, among);
    final after = _ledger({
      for (final b in bills)
        if (!b.voided && b.id != bill.id) b.id: _entry(b.payer, b.shares, b.disputes),
      if (amount != null)
        bill.id: _entry(bill.payer, splitEqually(amount, payer: bill.payer, among: among, order: [for (final m in members) m.id]),
            {for (final d in bill.disputes) if (d == bill.payer || among.contains(d)) d}),
    });
    return [
      for (final m in members)
        if (now.positions[m.id]!.confirmed != after.positions[m.id]!.confirmed || now.positions[m.id]!.disputed != after.positions[m.id]!.disputed)
          (id: m.id, before: now.positions[m.id]!.confirmed, after: after.positions[m.id]!.confirmed,
              heldBefore: now.positions[m.id]!.disputed, heldAfter: after.positions[m.id]!.disputed),
    ];
  }

  /// Someone who left is sent too little to work out the group, but a bill they paid moves their own amount by what they
  /// paid less their share. A dispute on it can spread differently, so then nothing is guessed.
  List<BalanceChange>? _ownPreview(GroupBill bill, int? amount, Set<String> among) {
    if (bill.disputes.isNotEmpty || member(meId) == null) return null;
    int mine(int paid, Map<String, int> shares) => (bill.payer == meId ? paid : 0) - (shares[meId] ?? 0);
    final after = amount == null ? 0 : mine(amount, splitEqually(amount, payer: bill.payer, among: among, order: [for (final m in members) m.id]));
    final change = after - mine(bill.paise, bill.shares);
    return change == 0 ? const [] : [(id: meId, before: myConfirmed, after: myConfirmed + change, heldBefore: myDisputed, heldAfter: myDisputed)];
  }

  /// This person's confirmed and disputed amounts. Positive means the group owes them.
  int get myConfirmed => ledger?.positions[meId]?.confirmed ?? (serverLedger ?? 0) - (serverHeld ?? 0);
  int get myDisputed => ledger?.positions[meId]?.disputed ?? serverHeld ?? 0;

  List<PaymentStep> stepsFor(GroupPayment p) {
    final mine = me;
    if (mine == null || state == 'finalized') return const [];
    final receiver = p.receiver == meId, party = receiver || p.payer == meId;
    final independent = admin && !party && p.recordedBy != meId;
    return [
      if (receiver && (p.waiting || p.status == 'acknowledged' || p.status == 'disputed')) PaymentStep.confirm,
      if (p.waiting && (receiver || (p.status == 'on_behalf' && independent))) PaymentStep.reject,
      if (p.waiting && p.recordedBy == meId) PaymentStep.cancel,
      if (p.status == 'on_behalf' && independent) PaymentStep.acknowledge,
      if (p.status == 'acknowledged' && independent && member(p.payer)?.active == true) PaymentStep.withdrawAcknowledgement,
      if (p.status == 'acknowledged' && receiver) PaymentStep.dispute,
      if ((p.status == 'confirmed' || p.status == 'disputed') && party && p.reversalAskedBy != meId) PaymentStep.reverse,
      if (p.status == 'cannot_confirm' && (party || p.recordedBy == meId)) ...[PaymentStep.notPaid, PaymentStep.trackedElsewhere, PaymentStep.recordRest],
    ];
  }

  /// Payments waiting for this person, and people waiting to be let in.
  int get waitingForMe => state == 'finalized'
      ? 0
      : payments.where((p) => p.waiting && p.receiver == meId).length + (admin ? invitations.where((i) => i.state == 'redeemed').length : 0);
}

/// The groups among the downloaded records.
List<SharedGroup> groupsFrom(Iterable<SavedRecord> records) {
  final ids = {for (final r in records) if (r.type == 'group') r.scopeId};
  final groups = {for (final id in ids) id: SharedGroup(id)};
  for (final r in records) {
    final g = groups[r.scopeId];
    if (g == null) continue;
    final c = jsonDecode(r.content) as Map<String, dynamic>;
    switch (r.type) {
      case 'group':
        g
          ..name = c['name'] as String
          ..state = c['state'] as String
          ..meId = c['me'] as String;
      case 'member':
        g.members.add(GroupMember(id: r.id, order: c['order'] as int, state: c['state'] as String, role: c['role'] as String, guest: c['guest'] as bool, name: c['name'] as String?));
      case 'expense':
        g.bills.add(GroupBill(
          id: r.id,
          seq: c['seq'] as int,
          version: c['version'] as int,
          voided: c['voided'] as bool,
          payer: c['payer'] as String,
          createdBy: c['created_by'] as String,
          paise: int.parse(c['amount'] as String),
          date: c['date'] as String,
          description: c['description'] as String?,
          time: c['time'] as String?,
          shares: {for (final s in ((c['shares'] as Map?) ?? const {}).entries) s.key as String: int.parse(s.value as String)},
          disputes: {...(c['disputes'] as List).cast<String>()},
        ));
      case 'settlement':
        g.payments.add(GroupPayment(
          id: r.id,
          seq: c['seq'] as int,
          version: c['version'] as int,
          payer: c['payer'] as String,
          receiver: c['receiver'] as String,
          recordedBy: c['recorded_by'] as String,
          paise: int.parse(c['amount'] as String),
          date: c['date'] as String,
          status: c['status'] as String,
          reversalAskedBy: c['reversal_asked_by'] as String?,
          time: c['time'] as String?,
        ));
      case 'group_extra':
        g.blocked.addAll((c['blocked'] as List).cast<String>());
        g.hidden = c['hidden'] == true;
        g.accounts.addAll((c['accounts'] as Map? ?? const {}).cast<String, String>());
        g.credits.addAll({for (final e in (c['credits'] as Map).entries) e.key as String: int.parse(e.value as String)});
      case 'position':
        g
          ..serverLedger = int.parse(c['ledger'] as String)
          ..serverHeld = int.parse(c['held'] as String);
      case 'invitation':
        g.invitations.add((id: r.id, state: c['state'] as String, guest: c['guest'] as String?, name: c['name'] as String?, checkCode: c['check_code'] as String?));
    }
  }
  for (final g in groups.values) {
    g.members.sort((a, b) => a.order.compareTo(b.order));
    g.bills.sort((a, b) => a.seq.compareTo(b.seq));
    g.payments.sort((a, b) => a.seq.compareTo(b.seq));
  }
  return groups.values.where((g) => !g.hidden).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Confirmed money across shared groups: (total, number of groups with some). Never added to another category (BR-18).
(int, int) sharedGroupTotal(Iterable<SharedGroup> groups, {required bool owedToMe}) {
  final amounts = [for (final g in groups) owedToMe ? g.myConfirmed : -g.myConfirmed].where((v) => v > 0);
  return (amounts.fold(0, (a, b) => a + b), amounts.length);
}
