import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/people.dart';
import '../../app/state.dart';
import '../../app/qr.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../../core/money/paise.dart';
import '../../l10n/app_localizations.dart';
import '../../core/database/account_database.dart';
import '../mutual/mutual.dart';
import '../sync/outbox.dart';
import '../mutual/mutual_screens.dart';
import 'shared_ledger.dart';
import '../reports/reports.dart';
import '../reports/share_table.dart';

String groupRefusalText(AppLocalizations t, String code) => switch (code) {
  'TRANSFER_FIRST' => t.groupTransferFirst,
  'FORMER_PROTECTED' => t.groupFormerProtected,
  'FORBIDDEN' => t.groupForbidden,
  'SCOPE_CLOSED' => t.groupClosedForThis,
  'LIMIT' => t.groupTooMuch,
  'UNSETTLED' => t.groupUnsettled,
  _ => refusalText(t, code),
};

Future<void> _say(BuildContext context, Future<String?> change) async {
  final messenger = ScaffoldMessenger.of(context), t = context.t, refusal = await change;
  if (refusal != null && messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(groupRefusalText(t, refusal))));
}

String memberName(AppLocalizations t, SharedGroup g, String id) {
  if (id == g.meId) return t.you;
  final m = g.member(id);
  return m?.state == 'deleted' ? t.deletedTag : g.savedNames[id] ?? m?.name ?? t.unnamed;
}

String payStateText(AppLocalizations t, String status) => switch (status) {
  'pending' => t.payPending,
  'confirmed' => t.payConfirmed,
  'on_behalf' => t.payOnBehalf,
  'acknowledged' => t.payAcknowledged,
  'disputed' => t.payDisputed,
  'cannot_confirm' => t.payCannotConfirm,
  'replaced' => t.payReplaced,
  'closed' => t.payClosed,
  'rejected' => t.payRejected,
  'cancelled' => t.payCancelled,
  _ => t.payReversed,
};

/// Which way a balance points. Words, so that it is never colour or sign alone.
String _way(AppLocalizations t, int v) => v > 0 ? t.isOwed : v < 0 ? t.owesGroup : t.settledUp;

/// Who is affected by a correction, before it is sent (BR-25).
List<Widget> _changes(BuildContext c, SharedGroup g, List<BalanceChange>? changes) {
  final t = c.t;
  Widget line(String when, String words, int paise) =>
      Row(spacing: Space.s, children: [Expanded(child: Text('$when: $words')), if (paise != 0) Amount(paise.abs())]);
  return [
    if (changes == null) Text(t.previewUnavailable),
    if (changes != null && changes.isEmpty) Text(t.previewNoChange),
    for (final x in changes ?? const <BalanceChange>[]) ...[
      Text(memberName(t, g, x.id), style: c.text.titleSmall),
      if (x.before != x.after) ...[line(t.previewBefore, _way(t, x.before), x.before), line(t.previewAfter, _way(t, x.after), x.after)],
      if (x.heldBefore != x.heldAfter) ...[
        line(t.previewBefore, t.underDispute, x.heldBefore),
        line(t.previewAfter, t.underDispute, x.heldAfter),
      ],
    ],
    if (g.former && changes != null) Text(t.previewOwnOnly),
    if (g.payments.any((p) => p.waiting)) Text(t.previewWaiting),
    Text(t.previewPaymentsStay),
  ];
}

/// What is still open, shown before a group is closed, then asked again (FR-47).
Future<bool> _confirmClose(BuildContext context, SharedGroup g) async {
  final t = context.t;
  final owing = [for (final m in g.members) if ((g.ledger?.positions[m.id]?.confirmed ?? 0) != 0) m];
  final waiting = g.payments.where((p) => p.open).toList();
  final disputed = g.bills.where((b) => !b.voided && b.disputes.isNotEmpty).toList();
  final seen = await askSheet(context, title: t.closeGroup, body: t.closeGroupBody, yes: t.carryOn, extra: [
    if (owing.isEmpty && waiting.isEmpty && disputed.isEmpty) Text(t.closeNothingOpen),
    if (owing.isNotEmpty) Text(t.closeOpenBalances, style: context.text.titleSmall),
    for (final m in owing)
      Row(spacing: Space.s, children: [
        Expanded(child: Text('${memberName(t, g, m.id)}: ${_way(t, g.ledger!.positions[m.id]!.confirmed)}')),
        Amount(g.ledger!.positions[m.id]!.confirmed.abs()),
      ]),
    if (waiting.isNotEmpty) Text(t.closeOpenPayments, style: context.text.titleSmall),
    for (final p in waiting)
      Row(spacing: Space.s, children: [
        Expanded(child: Text('${t.paidTo(memberName(t, g, p.payer), memberName(t, g, p.receiver))}: ${payStateText(t, p.status)}')),
        Amount(p.paise),
      ]),
    if (disputed.isNotEmpty) Text(t.closeOpenDisputes(disputed.length), style: context.text.titleSmall),
  ]);
  if (!seen || !context.mounted) return false;
  return askSheet(context, title: t.closeForGood, body: t.closeForGoodBody, yes: t.closeGroup, danger: true);
}

/// The shared data, or what stands in for it while it loads or after it fails.
class _Page extends ConsumerWidget {
  const _Page({required this.title, required this.children, this.actions});
  final String title;
  final List<Widget> Function(SharedData data)? actions;
  final List<Widget> Function(SharedData data, SharedNotifier notifier) children;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, shared = ref.watch(sharedProvider);
    final saved = ref.watch(contactsProvider).value ?? const [];
    final data = shared.value == null ? null : withSavedNames(shared.value!, savedNamesByAccount(saved));
    return AppPage(
      title: title,
      actions: [const HideButton(), if (data != null) ...?actions?.call(data), IconButton(tooltip: t.refresh, icon: const Icon(Icons.refresh), onPressed: () => ref.invalidate(sharedProvider))],
      children: [
        if (data == null && shared.hasError) Text(t.sharedRefused),
        if (data == null && !shared.hasError) const Center(child: CircularProgressIndicator()),
        if (data != null) ...[if (data.offline) Note(Tone.pending, Icons.cloud_off_outlined, t.notConnected, t.sharedOffline), ...children(data, ref.read(sharedProvider.notifier))],
      ],
    );
  }
}

Future<void> joinGroup(BuildContext context) => showDialog<void>(context: context, builder: (_) => const _JoinGroup());

/// The form for a new bill, which asks who paid.
Future<void> openGroupBill(BuildContext context, SharedGroup g) => showDialog<void>(context: context, builder: (_) => _BillForm(g));

/// Takes the group off this person's list, when nothing there depends on them.
Future<void> _deleteGroup(BuildContext context, SharedNotifier notifier, String id) async {
  final t = context.t, router = GoRouter.of(context), messenger = ScaffoldMessenger.of(context);
  if (!await askSheet(context, title: t.deleteSharedAsk, body: t.deleteSharedBody, yes: t.deleteShared, danger: true)) return;
  final refusal = await notifier.act('delete_group', {'p_scope': id});
  if (refusal == null) return router.go('/groups');
  messenger.showSnackBar(SnackBar(content: Text(groupRefusalText(t, refusal))));
}

/// One name, for a new group or a guest.
class _NameForm extends StatefulWidget {
  const _NameForm({required this.title, required this.label, required this.yes, required this.send, this.initial});
  final String title, label, yes;
  final String? initial;
  final Future<String?> Function(String) send;
  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  late final _name = TextEditingController(text: widget.initial);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = context.t;
    if (_name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final refusal = await widget.send(_name.text.trim());
    if (!mounted) return;
    if (refusal == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = groupRefusalText(t, refusal);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: WordsField(_name, widget.label, error: _error),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t.close)),
      FilledButton(onPressed: _busy ? null : _send, child: Text(widget.yes)),
    ],
  );
}

class _JoinGroup extends ConsumerStatefulWidget {
  const _JoinGroup();
  @override
  ConsumerState<_JoinGroup> createState() => _JoinGroupState();
}

class _JoinGroupState extends ConsumerState<_JoinGroup> {
  final _code = TextEditingController();
  String? _message, _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final t = context.t;
    final (answer, refusal) = await ref.read(sharedProvider.notifier).ask('redeem_group_invitation', {'p_code': _code.text});
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = refusal == null ? null : groupRefusalText(t, refusal);
      _message = refusal == null ? t.askedToJoinGroup('${answer!['group_name']}', '${answer['inviter_name']}', '${answer['check_code']}') : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      scrollable: true,
      title: Text(t.joinGroup),
      content: _message != null
          ? Text(_message!)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s,
              children: [
                ScanButton(
                  'g',
                  found: (code) {
                    _code.text = code;
                    _send();
                  },
                  problem: (message) => setState(() => _error = message),
                ),
                TextField(controller: _code, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(labelText: t.inviteCode, errorText: _error, errorMaxLines: 4)),
              ],
            ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        if (_message == null) FilledButton(onPressed: _busy ? null : _send, child: Text(t.send)),
      ],
    );
  }
}

/// Someone used an invitation. They see nothing until this is approved.
class _Join extends ConsumerWidget {
  const _Join(this.group, this.invitation);
  final SharedGroup group;
  final GroupInvitation invitation;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, i = invitation, name = i.name ?? t.unnamed;
    Future<void> decide(bool approve) =>
        _say(context, ref.read(sharedProvider.notifier).act('decide_group_join', {'p_invitation': i.id, 'p_approve': approve, 'p_codes_matched': approve}));
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s,
        children: [
          Text(i.guest == null ? t.wantsToJoinGroup(name) : t.wantsToBeGuest(name, memberName(t, group, i.guest!))),
          Text(t.checkCodeBody(i.checkCode ?? '')),
          FilledButton(onPressed: () => decide(true), child: Text(t.codesMatch)),
          OutlinedButton(onPressed: () => decide(false), child: Text(t.doNotAllow)),
        ],
      ),
    );
  }
}

class SharedGroupScreen extends ConsumerWidget {
  const SharedGroupScreen(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    return _Page(
      actions: (data) => [for (final g in data.groups.where((g) => g.id == id)) ShareButton(title: g.name, file: 'group', rows: () async => sharedGroupRows(t, [g]))],
      title: ref.watch(sharedProvider).value?.groups.where((g) => g.id == id).firstOrNull?.name ?? t.groups,
      children: (data, notifier) {
        final g = data.groups.where((g) => g.id == id).firstOrNull;
        if (g == null) return [Note(Tone.neutral, Icons.lock_outline, t.noLongerAvailable, t.accountGone)];
        final suggestions = g.ledger?.suggestions() ?? const [], mine = g.myConfirmed, disputed = g.myDisputed;
        final active = !g.former && g.me?.active == true;
        return [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.s,
              children: [
                Text(mine > 0 ? t.youAreOwed : mine < 0 ? t.youOwe : t.nothingBetween),
                if (mine != 0) Amount(mine.abs()),
                if (disputed != 0) ...[Text(t.underDispute), Amount(disputed.abs())],
              ],
            ),
          ),
          // Saved on this phone and not yet on the server, so it counts in no balance.
          for (final i in data.unsent.where((i) => i.scopeId == id))
            _Unsent(i),
          if (g.state == 'closing') Note(Tone.pending, Icons.hourglass_bottom, t.stateClosing, t.confirmedOnly),
          if (g.state == 'finalized') Note(Tone.neutral, Icons.lock_outline, t.stateFinalized, t.accountClosed),
          if (g.state == 'frozen') Note(Tone.neutral, Icons.ac_unit, t.stateFrozen, t.confirmedOnly),
          if (g.former) Note(Tone.neutral, Icons.logout, t.leftTag, t.youLeft),
          if (suggestions.isNotEmpty && g.state != 'finalized') ...[
            Heading(t.waysToSettle),
            RowCard([for (final s in suggestions) ListTile(title: Text(t.canPay(memberName(t, g, s.from), memberName(t, g, s.to))), trailing: Amount(s.amount))]),
            Soft(t.suggestionNotPaid),
            OutlinedButton(onPressed: ref.watch(prefsProvider.select((p) => p.hidden)) ? null : () => _copySummary(context, g), child: Text(t.copySummary)),
            if (ref.watch(prefsProvider.select((p) => p.hidden))) Soft(t.showAmountsToCopy),
          ],
          if (g.admin) for (final i in g.invitations) if (i.state == 'redeemed') _Join(g, i),
          RowCard([InfoRow(icon: Icons.people_outline, title: t.members, subtitle: [for (final m in g.members) if (m.active) memberName(t, g, m.id)].join(', '), onTap: () => context.push('/shared-groups/$id/members'))]),
          RowCard([InfoRow(icon: Icons.history, title: t.groupHistory, onTap: () => context.push('/shared-groups/$id/history'))]),
          if (g.ledger != null) ...[
            Heading(t.groupBalances),
            RowCard([
              for (final m in g.members)
                if (g.ledger!.positions[m.id]!.confirmed != 0 || m.active)
                  ListTile(
                    title: Text(memberName(t, g, m.id)),
                    subtitle: Text(switch (g.ledger!.positions[m.id]!.confirmed) { > 0 => t.isOwed, < 0 => t.owesGroup, _ => t.settledUp }),
                    trailing: g.ledger!.positions[m.id]!.confirmed == 0 ? null : Amount(g.ledger!.positions[m.id]!.confirmed.abs()),
                  ),
            ]),
          ],
          if (g.credits.isNotEmpty) ...[
            Heading(t.fromCorrection),
            RowCard([
              for (final c in g.credits.entries)
                InfoRow(icon: Icons.u_turn_left, title: memberName(t, g, c.key), trailing: Amount(c.value), onTap: () => context.push('/shared-groups/$id/history')),
            ]),
          ],
          if (active && g.state == 'active')
            FilledButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _BillForm(g)), child: Text(t.addGroupBill)),
          if (g.me != null && g.state != 'finalized' && g.state != 'frozen')
            OutlinedButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _PayForm(g)), child: Text(t.recordPayment)),
          if (g.payments.isNotEmpty) ...[Heading(t.groupPayments), for (final p in g.payments.reversed) _PaymentCard(g, p)],
          if (g.bills.isNotEmpty) ...[Heading(t.groupBills), for (final b in g.bills.reversed) _BillCard(g, b)],
          if (g.state != 'frozen') TextButton(onPressed: () => _deleteGroup(context, notifier, id), child: Text(t.deleteShared)),
        ];
      },
    );
  }

  /// Names and amounts only, and only when the person asks (FR-38).
  Future<void> _copySummary(BuildContext context, SharedGroup g) async {
    final device = ProviderScope.containerOf(context).read(deviceProvider);
    final t = context.t, messenger = ScaffoldMessenger.of(context);
    String name(String id) => g.member(id)?.name ?? t.unnamed;
    final ways = g.ledger!.suggestions();
    final text = ways.isEmpty
        ? t.summaryNone(g.name)
        : [t.summaryTitle(g.name), for (final s in ways) t.summaryLine(name(s.from), name(s.to), formatRupees(s.amount))].join('\n');
    await device.copy(text);
    messenger.showSnackBar(SnackBar(content: Text(t.summaryCopied)));
  }
}

class _BillCard extends ConsumerStatefulWidget {
  const _BillCard(this.group, this.bill);
  final SharedGroup group;
  final GroupBill bill;
  @override
  ConsumerState<_BillCard> createState() => _BillCardState();
}

class _BillCardState extends ConsumerState<_BillCard> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t, g = widget.group, b = widget.bill, notifier = ref.read(sharedProvider.notifier);
    final onIt = b.payer == g.meId || b.shares.containsKey(g.meId), disputing = b.disputes.contains(g.meId);
    final changeable = !b.voided && (g.state == 'active' || g.state == 'closing') && (b.payer == g.meId || (b.createdBy == g.meId && g.me?.active == true));
    Widget button(String label, VoidCallback act) => OutlinedButton(onPressed: act, child: Text(label));
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s,
        children: [
          if (g.noteHidden(b) && !_shown)
            TextButton(onPressed: () => setState(() => _shown = true), child: Text(t.showNote))
          else if (b.description != null)
            Text(b.description!),
          Text(t.paidByName(memberName(t, g, b.payer))),
          Amount(b.paise, struck: b.voided),
          Text(showWhen(b.date, b.time, DateTime(0))),
          for (final s in b.shares.entries) Row(spacing: Space.s, children: [Expanded(child: Text(memberName(t, g, s.key))), Amount(s.value, struck: b.voided)]),
          if (b.voided) Tag(Icons.block, t.billCancelled),
          if (b.disputes.isNotEmpty && !b.voided) Tag(Icons.error_outline, t.disputedByNames([for (final d in b.disputes) memberName(t, g, d)].join(', ')), tone: Tone.error),
          if (!b.voided && g.state != 'finalized')
            Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              children: [
                if (onIt) button(disputing ? t.withdrawDispute : t.disputeBill, () => _say(context, notifier.act('set_expense_dispute', {'p_expense': b.id, 'p_on': !disputing}))),
                if (changeable) button(t.editBill, () => showDialog<void>(context: context, builder: (_) => _BillForm(g, bill: b))),
                if (changeable)
                  button(t.removeBill, () async {
                    if (await askSheet(context, title: t.removeBill, body: t.removeBillBody, yes: t.removeBill, danger: true, extra: _changes(context, g, g.preview(b))) && context.mounted) {
                      await _say(context, notifier.act('change_expense', {'p_expense': b.id, 'p_expected': b.version, 'p_void': true}));
                    }
                  }),
              ],
            ),
        ],
      ),
    );
  }
}

class _PaymentCard extends ConsumerWidget {
  const _PaymentCard(this.group, this.payment);
  final SharedGroup group;
  final GroupPayment payment;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, g = group, p = payment, notifier = ref.read(sharedProvider.notifier);
    Future<void> decide(String d) => _say(context, notifier.act('decide_settlement', {'p_settlement': p.id, 'p_expected': p.version, 'p_decision': d}));
    final (icon, tone) = switch (p.status) {
      'confirmed' || 'acknowledged' => (Icons.check_circle_outline, Tone.confirmed),
      'pending' || 'on_behalf' => (Icons.schedule, Tone.pending),
      'disputed' || 'cannot_confirm' => (Icons.error_outline, Tone.error),
      _ => (Icons.history, Tone.neutral),
    };
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s,
        children: [
          Text(t.paidTo(memberName(t, g, p.payer), memberName(t, g, p.receiver))),
          Amount(p.paise, struck: const {'reversed', 'rejected', 'cancelled', 'replaced'}.contains(p.status)),
          Text(showWhen(p.date, p.time, DateTime(0))),
          Tag(icon, payStateText(t, p.status), tone: tone),
          if (p.status == 'cannot_confirm') Text(t.cannotConfirmBody),
          if (p.reversalAskedBy != null) Text(t.reversalAsked(memberName(t, g, p.reversalAskedBy!))),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final step in g.stepsFor(p))
                OutlinedButton(
                  onPressed: switch (step) {
                    PaymentStep.confirm => () => decide('confirm'),
                    PaymentStep.reject => () => decide('reject'),
                    PaymentStep.cancel => () => decide('cancel'),
                    PaymentStep.acknowledge => () => decide('acknowledge'),
                    PaymentStep.withdrawAcknowledgement => () => decide('withdraw_acknowledgement'),
                    PaymentStep.dispute => () => decide('dispute'),
                    PaymentStep.reverse => () => decide('reverse'),
                    PaymentStep.notPaid => () => decide('not_paid'),
                    PaymentStep.trackedElsewhere => () => decide('tracked_elsewhere'),
                    PaymentStep.recordRest => () => showDialog<void>(context: context, builder: (_) => _PayForm(g, replaces: p)),
                  },
                  child: Text(switch (step) {
                    PaymentStep.confirm => t.stepConfirm,
                    PaymentStep.reject => t.stepReject,
                    PaymentStep.cancel => t.stepCancel,
                    PaymentStep.acknowledge => t.stepAcknowledge,
                    PaymentStep.withdrawAcknowledgement => t.stepWithdrawAck,
                    PaymentStep.dispute => t.stepDispute,
                    PaymentStep.reverse => p.reversalAskedBy == null ? t.stepReverse : t.stepAgreeReverse,
                    PaymentStep.notPaid => t.stepNotPaid,
                    PaymentStep.trackedElsewhere => t.stepElsewhere,
                    PaymentStep.recordRest => t.stepRecordRest,
                  }),
                ),
              // Only someone who can answer on their own phone can be reminded.
              if (p.status == 'pending' && g.state != 'finalized' && p.receiver != g.meId && (p.payer == g.meId || p.recordedBy == g.meId) && g.member(p.receiver)?.absent == false)
                OutlinedButton.icon(
                  onPressed: () => remind(context, notifier, g.id),
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: Text(t.remindName(memberName(t, g, p.receiver))),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A new bill, or a correction of [bill]. Shares are equal (BR-10).
class _BillForm extends ConsumerStatefulWidget {
  const _BillForm(this.group, {this.bill});
  final SharedGroup group;
  final GroupBill? bill;
  @override
  ConsumerState<_BillForm> createState() => _BillFormState();
}

class _BillFormState extends ConsumerState<_BillForm> {
  late final _amount = TextEditingController(), _what = TextEditingController(text: widget.bill?.description);
  late String _date = widget.bill?.date ?? dayOf(ref.read(clockProvider)());
  late String _time = clockOf(ref.read(clockProvider)());
  late String _payer = widget.bill?.payer ?? widget.group.meId;
  late final Set<String> _among = {...?widget.bill?.shares.keys, if (widget.bill == null) for (final m in widget.group.members) if (m.active) m.id};
  String? _error;
  bool _busy = false;
  final _id = newId(); // Kept, so that sending again can't add the bill twice.

  @override
  void dispose() {
    _amount.dispose();
    _what.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = context.t, g = widget.group, b = widget.bill, notifier = ref.read(sharedProvider.notifier);
    final int paise;
    try {
      paise = parseRupees(_amount.text);
    } on RuleRefused {
      setState(() => _error = t.enterAmountAsNumber);
      return;
    }
    if (_among.isEmpty) {
      setState(() => _error = t.chooseSomeone);
      return;
    }
    if (b != null) {
      final List<BalanceChange>? changes;
      try {
        changes = g.preview(b, amount: paise, among: _among);
      } on RuleRefused {
        setState(() => _error = t.enterAmountAsNumber);
        return;
      }
      if (!await askSheet(context, title: t.previewTitle, body: t.previewBody, yes: t.sendCorrection, extra: _changes(context, g, changes)) || !mounted) return;
    }
    setState(() => _busy = true);
    final what = _what.text.trim().isEmpty ? null : _what.text.trim();
    final refusal = b == null
        ? await notifier.record(g.id, OfflineAction.addExpense, {'p_scope': g.id, 'p_expense': _id, 'p_payer': _payer, 'p_amount': '$paise', 'p_date': _date, 'p_description': what, 'p_among': _among.toList(), 'p_time': _time})
        : await notifier.act('change_expense', {'p_expense': b.id, 'p_expected': b.version, 'p_void': false, 'p_amount': '$paise', 'p_date': _date, 'p_description': what, 'p_among': _among.toList()});
    if (!mounted) return;
    if (refusal == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = groupRefusalText(t, refusal);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, g = widget.group, b = widget.bill;
    return AlertDialog(
      scrollable: true,
      title: Text(b == null ? t.addGroupBill : t.editBill),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.m,
        children: [
          AmountField(_amount, error: _error),
          WordsField(_what, t.whatFor, max: 200),
          DayField(label: t.date, day: _date, onPicked: (d) => setState(() => _date = d)),
          if (b == null) TimeField(time: _time, onPicked: (v) => setState(() => _time = v)),
          if (b == null)
            DropdownButtonFormField<String>(
              initialValue: _payer,
              isExpanded: true,
              decoration: InputDecoration(labelText: t.whoPaid),
              items: [for (final m in g.members) if (m.active) DropdownMenuItem(value: m.id, child: Text(memberName(t, g, m.id)))],
              onChanged: (v) => _payer = v ?? g.meId,
            ),
          Text(t.sharedBy),
          for (final m in g.members)
            if (m.active || (b?.shares.containsKey(m.id) ?? false))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(memberName(t, g, m.id)),
                value: _among.contains(m.id),
                onChanged: (v) => setState(() => v == true ? _among.add(m.id) : _among.remove(m.id)),
              ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        FilledButton(onPressed: _busy ? null : _send, child: Text(t.send)),
      ],
    );
  }
}

/// A record of money paid outside the app. Nothing is moved, and the amount is never filled in.
class _PayForm extends ConsumerStatefulWidget {
  const _PayForm(this.group, {this.replaces});
  final SharedGroup group;
  final GroupPayment? replaces;
  @override
  ConsumerState<_PayForm> createState() => _PayFormState();
}

class _PayFormState extends ConsumerState<_PayForm> {
  final _amount = TextEditingController();
  final _id = newId();
  late String _date = dayOf(ref.read(clockProvider)());
  late String _time = clockOf(ref.read(clockProvider)());
  late String _payer = widget.replaces?.payer ?? widget.group.meId;
  late String? _receiver = widget.replaces?.receiver;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = context.t, g = widget.group, receiver = _receiver;
    final int paise;
    try {
      paise = parseRupees(_amount.text);
    } on RuleRefused {
      setState(() => _error = t.enterAmountAsNumber);
      return;
    }
    if (receiver == null || receiver == _payer) {
      setState(() => _error = t.whoReceived);
      return;
    }
    setState(() => _busy = true);
    final refusal = await ref.read(sharedProvider.notifier).record(g.id, OfflineAction.proposeSettlement,
        {'p_scope': g.id, 'p_settlement': _id, 'p_payer': _payer, 'p_receiver': receiver, 'p_amount': '$paise', 'p_date': _date, 'p_replaces': widget.replaces?.id, 'p_time': _time});
    if (!mounted) return;
    if (refusal == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = groupRefusalText(t, refusal);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, g = widget.group;
    DropdownButtonFormField<String> person(String label, String? value, ValueChanged<String?> set) => DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [for (final m in g.members) DropdownMenuItem(value: m.id, child: Text(memberName(t, g, m.id)))],
      onChanged: widget.replaces == null ? set : null,
    );
    return AlertDialog(
      scrollable: true,
      title: Text(t.recordPayment),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.m,
        children: [
          person(t.whoPaid, _payer, (v) => _payer = v ?? g.meId),
          person(t.whoReceived, _receiver, (v) => _receiver = v),
          AmountField(_amount, error: _error),
          DayField(label: t.date, day: _date, onPicked: (d) => setState(() => _date = d)),
          TimeField(time: _time, onPicked: (v) => setState(() => _time = v)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        FilledButton(onPressed: _busy ? null : _send, child: Text(t.send)),
      ],
    );
  }
}

class GroupMembersScreen extends ConsumerWidget {
  const GroupMembersScreen(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final linked = watchLinked(ref);
    return _Page(
      title: t.members,
      children: (data, notifier) {
        final g = data.groups.where((g) => g.id == id).firstOrNull;
        if (g == null) return [Note(Tone.neutral, Icons.lock_outline, t.noLongerAvailable, t.accountGone)];
        final open = g.state == 'active', live = g.state == 'active' || g.state == 'closing';
        Future<void> manage(String action, [String? member]) => _say(context, notifier.act('manage_group', {'p_scope': id, 'p_action': action, 'p_member': member}));
        Future<void> ask(String action, String title, String body, [String? member]) async {
          if (await askSheet(context, title: title, body: body, yes: title, danger: true) && context.mounted) await manage(action, member);
        }

        Widget button(String label, VoidCallback act) => OutlinedButton(onPressed: act, child: Text(label));
        return [
          for (final m in g.members)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.s,
                children: [
                  Text(memberName(t, g, m.id)),
                  Tags([
                    if (m.state == 'former') Tag(Icons.logout, t.leftTag),
                    if (m.state == 'disconnected') Tag(Icons.link_off, t.disconnectedTag),
                    if (m.state == 'deleted') Tag(Icons.person_off_outlined, t.deletedTag),
                    if (m.guest) Tag(Icons.person_outline, t.guestTag),
                    if (g.blocked.contains(m.id)) Tag(Icons.block, t.blockedTag),
                    if (m.active && !m.guest)
                      Tag(Icons.badge_outlined, m.role == 'owner' ? t.roleOwner : m.role == 'admin' ? t.roleAdmin : t.roleMember),
                  ]),
                  if (m.id != g.meId)
                    Wrap(
                      spacing: Space.s,
                      runSpacing: Space.s,
                      children: [
                        if (g.me != null && !m.guest && m.state != 'deleted')
                          button(g.blocked.contains(m.id) ? t.unblock : t.block, () async {
                            final on = !g.blocked.contains(m.id);
                            if (on && !await askSheet(context, title: t.block, body: t.blockMemberBody, yes: t.block, danger: true)) return;
                            if (context.mounted) await _say(context, notifier.act('set_group_block', {'p_member': m.id, 'p_on': on}));
                          }),
                        if (open && g.admin && m.guest && m.active) ...[
                          if (linked[personKey(memberName(t, g, m.id))] case final String account when !g.accounts.containsValue(account))
                            button(t.shareWithName(memberName(t, g, m.id)), () => _say(context, notifier.act('add_linked_member', {'p_scope': id, 'p_account': account, 'p_guest': m.id}))),
                        ],
                        if (live && g.admin && m.guest && m.active) button(t.linkGuest, () => _invite(context, notifier, guest: m.id)),
                        if (live && g.owner && m.active && !m.guest) ...[
                          button(m.role == 'admin' ? t.makeMember : t.makeAdmin, () => manage(m.role == 'admin' ? 'make_member' : 'make_admin', m.id)),
                          button(t.makeOwner, () => manage('make_owner', m.id)),
                        ],
                        if (live && g.admin && m.active && m.role != 'owner') button(t.removeMember, () => ask('remove', t.removeMember, t.removeMemberBody, m.id)),
                      ],
                    ),
                ],
              ),
            ),
          if (g.admin && open) FilledButton.icon(onPressed: () => _invite(context, notifier), icon: const Icon(Icons.qr_code), label: Text(t.inviteToGroup)),
          // Any member may add someone; only a code that lets strangers in is for admins.
          if (g.me?.active == true && g.state == 'active') OutlinedButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _AddMember(g)), child: Text(t.addGuest)),
          if (g.admin)
            for (final i in g.invitations)
              if (i.state == 'open')
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: Space.s,
                    children: [Text(t.invitationOpen), OutlinedButton(onPressed: () => _say(context, notifier.act('revoke_group_invitation', {'p_invitation': i.id})), child: Text(t.cancelInvitation))],
                  ),
                ),
          if (g.admin && live)
            button(t.renameGroup, () => showDialog<void>(context: context, builder: (_) => _NameForm(title: t.renameGroup, label: t.groupName, yes: t.send, initial: g.name, send: (name) => notifier.act('rename_group', {'p_scope': id, 'p_name': name})))),
          if (g.owner && open)
            button(t.closeGroup, () async {
              if (await _confirmClose(context, g) && context.mounted) await manage('close');
            }),
          if (g.me?.active == true && !g.owner) button(t.leaveGroup, () => ask('leave', t.leaveGroup, t.leaveGroupBody)),
          TextButton(onPressed: () => ask('disconnect', t.cutContact, t.cutContactBody), child: Text(t.cutContact)),
          TextButton(onPressed: () => _deleteGroup(context, notifier, id), child: Text(t.deleteShared)),
        ];
      },
    );
  }

  Future<void> _invite(BuildContext context, SharedNotifier notifier, {String? guest}) async {
    final device = ProviderScope.containerOf(context).read(deviceProvider);
    final messenger = ScaffoldMessenger.of(context), t = context.t;
    // A code for a named person works once; the group's own code lets several people ask to join.
    final (answer, refusal) = guest == null
        ? await notifier.ask('create_group_code', {'p_scope': id})
        : await notifier.ask('create_group_invitation', {'p_scope': id, 'p_guest': guest});
    final code = answer?['code'] as String?;
    if (code == null || !context.mounted) {
      if (code == null && messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(groupRefusalText(t, refusal ?? 'INVALID'))));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(c.t.inviteCode),
        content: Column(mainAxisSize: MainAxisSize.min, spacing: Space.m, children: [QrView(qrData('g', code)), Text(code, style: c.text.headlineSmall), Text(guest == null ? c.t.groupCodeBody : c.t.inviteCodeBody)]),
        actions: [
          TextButton(onPressed: () => device.copy(code), child: Text(c.t.copy)),
          TextButton(onPressed: () => Navigator.pop(c), child: Text(c.t.close)),
        ],
      ),
    );
  }
}

/// Adds someone from People, or a new name. A linked person joins as themselves and sees the group.
class _AddMember extends ConsumerStatefulWidget {
  const _AddMember(this.group);
  final SharedGroup group;
  @override
  ConsumerState<_AddMember> createState() => _AddMemberState();
}

class _AddMemberState extends ConsumerState<_AddMember> {
  final _name = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add(String name, String? account) async {
    final t = context.t, id = widget.group.id;
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    final notifier = ref.read(sharedProvider.notifier);
    final refusal = account == null
        ? await notifier.act('add_guest', {'p_scope': id, 'p_name': name})
        : await notifier.act('add_linked_member', {'p_scope': id, 'p_account': account});
    if (refusal == null) await keepPerson(ref, name);
    if (!mounted) return;
    if (refusal == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = groupRefusalText(t, refusal);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, g = widget.group, linked = watchLinked(ref);
    final there = {for (final m in g.members) if (m.active) personKey(memberName(t, g, m.id))};
    return AlertDialog(
      scrollable: true,
      title: Text(t.addGuest),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.m,
        children: [
          PeopleChips(
            names: [for (final n in savedPeople(ref)) if (!there.contains(personKey(n)) && !g.accounts.containsValue(linked[personKey(n)])) n],
            linked: linked.keys.toSet(),
            chosen: const {},
            onToggle: (n) => _add(n, linked[personKey(n)]),
          ),
          WordsField(_name, t.guestName, error: _error),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        FilledButton(onPressed: _busy ? null : () => _add(_name.text.trim(), linked[personKey(_name.text)]), child: Text(t.send)),
      ],
    );
  }
}

/// What has happened, newest first. Read from the server each time, so it needs a connection.
class GroupHistoryScreen extends ConsumerStatefulWidget {
  const GroupHistoryScreen(this.id, {super.key});
  final String id;
  @override
  ConsumerState<GroupHistoryScreen> createState() => _GroupHistoryState();
}

class _GroupHistoryState extends ConsumerState<GroupHistoryScreen> {
  Future<Map<String, Object?>?>? _events;

  String _action(AppLocalizations t, String action) => switch (action) {
    'create' => t.hCreate,
    'add_guest' => t.hAddGuest,
    'invite' => t.hInvite,
    'redeem' => t.hRedeem,
    'refuse_join' => t.hRefuseJoin,
    'revoke_invite' => t.hRevokeInvite,
    'join' => t.hJoin,
    'expense' => t.hBill,
    'correct' => t.hCorrect,
    'void' => t.hVoid,
    'dispute' => t.hDispute,
    'withdraw_dispute' => t.hWithdrawDispute,
    'pay' => t.hPay,
    'confirm' => t.hConfirm,
    'reject' => t.hReject,
    'cancel' => t.hCancel,
    'acknowledge' => t.hAcknowledge,
    'withdraw_acknowledgement' => t.hWithdrawAck,
    'reverse' => t.hReverse,
    'cannot_confirm' => t.payCannotConfirm,
    'not_paid' => t.hNotPaid,
    'tracked_elsewhere' => t.hElsewhere,
    'leave' => t.hLeave,
    'disconnect' => t.hDisconnect,
    'remove' => t.hRemove,
    'make_admin' => t.hMakeAdmin,
    'make_member' => t.hMakeMember,
    'make_owner' => t.hMakeOwner,
    'close' => t.hClose,
    'rename' => t.hRename,
    'deleted' => t.hDeleted,
    _ => t.hOther,
  };

  Widget _event(SharedGroup g, Map<String, dynamic> e) {
    final t = context.t, action = e['action'] as String, subject = e['subject'] as String, by = e['by'] as String?;
    final payment = g.payments.where((p) => p.id == subject).firstOrNull;
    final amount = int.tryParse('${e['amount']}') ?? payment?.paise, was = int.tryParse('${e['was']}');
    final bill = g.bills.where((b) => b.id == subject).firstOrNull;
    final detail = (bill != null && g.noteHidden(bill) ? null : e['words'] as String?) ??
        (bill == null ? null : g.noteOf(bill)) ??
        (payment != null
            ? t.paidTo(memberName(t, g, payment.payer), memberName(t, g, payment.receiver))
            : g.member(subject) != null
            ? memberName(t, g, subject)
            : null);
    final day = showDay(dayOf(DateTime.parse(e['at'] as String).toLocal()), ref.watch(clockProvider)());
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s,
        children: [
          Text(_action(t, action), style: context.text.titleSmall),
          ?detail == null ? null : Text(detail),
          if (action == 'correct' && was != null && amount != null) ...[
            Row(spacing: Space.s, children: [Expanded(child: Text(t.previewBefore)), Amount(was)]),
            Row(spacing: Space.s, children: [Expanded(child: Text(t.previewAfter)), Amount(amount)]),
          ] else
            ?amount == null ? null : Amount(amount),
          Text([if (by != null) t.byName(memberName(t, g, by)), day].join(', '), style: context.text.bodySmall),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return _Page(
      title: t.groupHistory,
      children: (data, notifier) {
        final g = data.groups.where((g) => g.id == widget.id).firstOrNull;
        if (g == null) return [Note(Tone.neutral, Icons.lock_outline, t.noLongerAvailable, t.accountGone)];
        _events ??= notifier.read('group_history', {'p_scope': widget.id});
        return [
          FutureBuilder(
            future: _events,
            builder: (context, answer) {
              if (answer.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              final events = (answer.data?['events'] as List?)?.cast<Map<String, dynamic>>();
              if (events == null) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Space.s,
                  children: [
                    Text(t.historyNeedsConnection),
                    OutlinedButton(onPressed: () => setState(() => _events = null), child: Text(t.refresh)),
                  ],
                );
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: Space.s, children: [for (final e in events) _event(g, e)]);
            },
          ),
        ];
      },
    );
  }
}

class _Unsent extends ConsumerWidget {
  const _Unsent(this.item);
  final OutboxData item;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, paise = int.tryParse('${(jsonDecode(item.content) as Map)['p_amount']}') ?? 0;
    final what = item.action == OfflineAction.addExpense.name ? t.unsentBill(moneyText(ref, paise)) : t.unsentPayment(moneyText(ref, paise));
    final stuck = item.state == 'needsReview' || item.state == 'failed';
    return stuck
        ? Note(Tone.pending, Icons.error_outline, what, groupRefusalText(t, item.errorCode ?? ''), action: t.removeUnsent, onAction: () => ref.read(sharedProvider.notifier).discard(item.opId))
        : Note(Tone.pending, Icons.schedule, what, item.tries == 0 ? t.waitingToSend : t.checkingSent);
  }
}

/// Every bill and payment of [groups] as a table.
List<List<String>> sharedGroupRows(AppLocalizations t, Iterable<SharedGroup> groups) => [
  [t.csvDate, t.kind, t.group, t.csvPaidBy, t.csvPaidTo, t.csvAmount, t.csvYourShare, t.status, t.csvNote],
  for (final g in groups) ...[
    for (final b in g.bills)
      [b.date, t.expense, g.name, memberName(t, g, b.payer), '', csvAmount(b.paise), csvAmount(b.shares[g.meId] ?? 0), b.voided ? t.removed : b.disputes.isNotEmpty ? t.underDispute : t.current, g.noteOf(b) ?? ''],
    for (final p in g.payments) [p.date, t.aPayment, g.name, memberName(t, g, p.payer), memberName(t, g, p.receiver), csvAmount(p.paise), '', payStateText(t, p.status), ''],
  ],
  ...settleRows(t, [
    for (final g in groups)
      if (g.state != 'finalized' && g.ledger != null)
        for (final s in g.ledger!.suggestions()) (group: groups.length > 1 ? g.name : null, from: memberName(t, g, s.from), to: memberName(t, g, s.to), paise: s.amount),
  ]),
];
