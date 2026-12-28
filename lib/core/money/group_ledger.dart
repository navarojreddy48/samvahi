/// Splitting and group balances (BR-10 to BR-14). Pure calculations, shared by local and, later, shared groups.
library;

import 'dart:math';

import 'paise.dart';

/// Splits [total] equally. Leftover paise go to the payer first, if included, then in joining order (BR-10).
Map<String, int> splitEqually(int total, {required String payer, required Set<String> among, required List<String> order}) {
  checkEntry(total);
  if (among.isEmpty || !order.contains(payer) || !order.toSet().containsAll(among)) {
    throw const RuleRefused(RuleCode.notAMember);
  }
  final people = order.where(among.contains).toList();
  if (people.remove(payer)) people.insert(0, payer);
  if (people.length > total) throw const RuleRefused(RuleCode.splitTooSmall);
  final each = total ~/ people.length, left = total % people.length;
  return {for (final (i, p) in people.indexed) p: each + (i < left ? 1 : 0)};
}

class LedgerExpense {
  const LedgerExpense({required this.payer, required this.shares, this.disputedBy = const {}});
  final String payer;
  final Map<String, int> shares;
  final Set<String> disputedBy;
}

enum PaymentState {
  /// Agreed, acknowledged, or recorded in a local group. Changes the ledger.
  counted,

  /// Waiting for someone. Reserves the amount but changes nothing.
  waiting,

  /// Denied by a guest who later joined. Held, so the payer isn't asked to pay again.
  disputed,
}

class LedgerPayment {
  const LedgerPayment({required this.payer, required this.receiver, required this.amount, this.state = PaymentState.counted});
  final String payer, receiver;
  final int amount;
  final PaymentState state;
}

/// Positive means the group owes the person; negative means the person owes the group.
class Position {
  const Position(this.ledger, this.disputed);
  final int ledger, disputed;
  int get confirmed => ledger - disputed;
}

class Suggestion {
  const Suggestion(this.from, this.to, this.amount);
  final String from, to;
  final int amount;
}

class GroupLedger {
  GroupLedger({required this.order, required this.expenses, required this.payments}) {
    _calculate();
  }

  /// Everyone in the group, in the order they joined.
  final List<String> order;
  final List<LedgerExpense> expenses;
  final List<LedgerPayment> payments;
  late final Map<String, Position> positions;

  void _calculate() {
    final ledger = {for (final p in order) p: 0};
    void add(String p, int v) => ledger[p] = checkTotal((ledger[p] ?? (throw const RuleRefused(RuleCode.notAMember))) + v);
    for (final e in expenses) {
      e.shares.forEach((p, a) {
        if (p == e.payer) return;
        add(e.payer, a);
        add(p, -a);
      });
    }
    for (final t in payments.where((t) => t.state == PaymentState.counted)) {
      add(t.payer, t.amount);
      add(t.receiver, -t.amount);
    }
    // BR-12: hold only what is still owed, first against the payer of the disputed expense, then the largest amount due.
    final held = {for (final p in order) p: 0};
    final debt = {for (final p in order) p: max(0, -ledger[p]!)}, due = {for (final p in order) p: max(0, ledger[p]!)};
    void hold(String person, String creditor, int amount) {
      var h = min(amount, debt[person]!);
      debt[person] = debt[person]! - h;
      held[person] = held[person]! - h;
      final others = order.where((p) => p != creditor).toList()
        ..sort((a, b) => due[b] != due[a] ? due[b]!.compareTo(due[a]!) : order.indexOf(a).compareTo(order.indexOf(b)));
      for (final p in [creditor, ...others]) {
        final g = min(h, due[p]!);
        due[p] = due[p]! - g;
        held[p] = held[p]! + g;
        h -= g;
      }
    }

    for (final e in expenses) {
      final all = e.disputedBy.contains(e.payer);
      e.shares.forEach((p, a) {
        if (p != e.payer && (all || e.disputedBy.contains(p))) hold(p, e.payer, a);
      });
    }
    for (final t in payments.where((t) => t.state == PaymentState.disputed)) {
      hold(t.payer, t.receiver, t.amount);
    }
    positions = {for (final p in order) p: Position(ledger[p]!, held[p]!)};
  }

  int _waiting(bool Function(LedgerPayment) test) =>
      payments.where((t) => t.state == PaymentState.waiting && test(t)).fold(0, (a, t) => a + t.amount);

  /// The most that can be recorded from [payer] to [receiver] now (BR-14).
  int available(String payer, String receiver) {
    if (payer == receiver) return 0;
    final owes = -positions[payer]!.confirmed - _waiting((t) => t.payer == payer);
    final due = positions[receiver]!.confirmed - _waiting((t) => t.receiver == receiver);
    return max(0, min(owes, due));
  }

  /// Ways to clear what is confirmed. Never a claim that anything was paid (BR-13).
  List<Suggestion> suggestions() {
    final left = {for (final p in order) p: positions[p]!.confirmed};
    for (final t in payments.where((t) => t.state == PaymentState.waiting)) {
      if (left[t.payer]! < 0) left[t.payer] = min(0, left[t.payer]! + t.amount);
      if (left[t.receiver]! > 0) left[t.receiver] = max(0, left[t.receiver]! - t.amount);
    }
    final open = [for (final p in order) if (left[p] != 0) p];
    final simple = _clear(open, {...left});
    // People whose amounts cancel out among themselves can settle apart, which can take fewer payments.
    final apart = [for (final group in _cancelling(open, left)) ..._clear(group, {...left})];
    return apart.length < simple.length && apart.isNotEmpty ? apart : simple;
  }

  /// Pays the largest debt to the largest credit until one side is used up.
  static List<Suggestion> _clear(List<String> people, Map<String, int> left) {
    final out = <Suggestion>[];
    if (people.isEmpty) return out;
    while (true) {
      final from = people.reduce((a, b) => left[b]! < left[a]! ? b : a), to = people.reduce((a, b) => left[b]! > left[a]! ? b : a);
      final amount = min(-left[from]!, left[to]!);
      if (amount <= 0) return out;
      out.add(Suggestion(from, to, amount));
      left[from] = left[from]! + amount;
      left[to] = left[to]! - amount;
    }
  }

  /// Splits [people] into as many groups as possible that each add up to nothing, plus whoever is left over. Every such
  /// group saves one payment. Exact up to 16 people; with more, they stay together.
  static List<List<String>> _cancelling(List<String> people, Map<String, int> left) {
    final n = people.length;
    if (n < 4 || n > 16) return [people];
    final sum = List<int>.filled(1 << n, 0), most = List<int>.filled(1 << n, 0);
    for (var set = 1; set < 1 << n; set++) {
      final low = set & -set;
      sum[set] = sum[set ^ low] + left[people[low.bitLength - 1]]!;
      for (var bits = set; bits > 0; bits &= bits - 1) {
        most[set] = max(most[set], most[set ^ (bits & -bits)]);
      }
      if (sum[set] == 0) most[set]++;
    }
    final groups = <List<String>>[[]];
    for (var set = (1 << n) - 1; set > 0;) {
      if (sum[set] == 0 && groups.last.isNotEmpty) groups.add([]);
      final want = most[set] - (sum[set] == 0 ? 1 : 0);
      var bits = set;
      while (most[set ^ (bits & -bits)] != want) {
        bits &= bits - 1;
      }
      final one = bits & -bits;
      groups.last.add(people[one.bitLength - 1]);
      set ^= one;
    }
    // Keep the group's own order, so the same balances always give the same suggestions.
    return [for (final g in groups) [for (final p in people) if (g.contains(p)) p]];
  }

  /// BR-24, checks 2 to 4 and 6. Returns the name of the first broken rule, or null.
  String? brokenRule() {
    int sum(int Function(Position) f) => positions.values.fold(0, (a, p) => a + f(p));
    if (sum((p) => p.ledger) != 0 || sum((p) => p.disputed) != 0) return 'zero-sum';
    for (final p in positions.values) {
      if (p.ledger.sign * p.confirmed.sign < 0 || p.confirmed.abs() > p.ledger.abs()) return 'dispute-direction';
      if (p.ledger.abs() > maxTotal) return 'limit';
    }
    return null;
  }
}
