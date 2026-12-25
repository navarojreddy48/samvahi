import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../../core/money/paise.dart';
import '../../l10n/app_localizations.dart';
import '../mutual/mutual.dart';
import '../mutual/mutual_screens.dart';
import 'shared_ledger.dart';

String groupRefusalText(AppLocalizations t, String code) => switch (code) {
  'TRANSFER_FIRST' => t.groupTransferFirst,
  'FORMER_PROTECTED' => t.groupFormerProtected,
  'FORBIDDEN' => t.groupForbidden,
  'SCOPE_CLOSED' => t.groupClosedForThis,
  'LIMIT' => t.groupTooMuch,
  _ => refusalText(t, code),
};

Future<void> _say(BuildContext context, Future<String?> change) async {
  final messenger = ScaffoldMessenger.of(context), t = context.t, refusal = await change;
  if (refusal != null && messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(groupRefusalText(t, refusal))));
}

String _name(AppLocalizations t, SharedGroup g, String id) {
  if (id == g.meId) return t.you;
  final m = g.member(id);
  return m?.state == 'deleted' ? t.deletedTag : m?.name ?? t.unnamed;
}

String _payState(AppLocalizations t, String status) => switch (status) {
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

/// The shared data, or what stands in for it while it loads or after it fails.
class _Page extends ConsumerWidget {
  const _Page({required this.title, required this.children});
  final String title;
  final List<Widget> Function(SharedData data, SharedNotifier notifier) children;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, shared = ref.watch(sharedProvider), data = shared.value;
    return AppPage(
      title: title,
      actions: [const HideButton(), IconButton(tooltip: t.refresh, icon: const Icon(Icons.refresh), onPressed: () => ref.invalidate(sharedProvider))],
      children: [
        if (data == null && shared.hasError) Text(t.sharedRefused),
        if (data == null && !shared.hasError) const Center(child: CircularProgressIndicator()),
        if (data != null) ...[if (data.offline) Note(Tone.pending, Icons.cloud_off_outlined, t.notConnected, t.sharedOffline), ...children(data, ref.read(sharedProvider.notifier))],
      ],
    );
  }
}

class SharedGroupsScreen extends ConsumerWidget {
  const SharedGroupsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    return _Page(
      title: t.sharedGroups,
      children: (data, notifier) => [
        if (data.groups.isEmpty) EmptyState(Icons.groups_outlined, t.noSharedGroups, t.noSharedGroupsBody),
        if (data.groups.isNotEmpty)
          RowCard([
            for (final g in data.groups)
              InfoRow(
                icon: Icons.groups_outlined,
                tone: g.waitingForMe > 0 ? Tone.pending : Tone.confirmed,
                title: g.name,
                subtitle: g.waitingForMe > 0 ? t.waitingForYou(g.waitingForMe) : (g.myConfirmed > 0 ? t.youAreOwed : g.myConfirmed < 0 ? t.youOwe : t.nothingBetween),
                trailing: g.myConfirmed == 0 ? null : Amount(g.myConfirmed.abs()),
                onTap: () => context.push('/shared-groups/${g.id}'),
              ),
          ]),
        FilledButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _NameForm(title: t.newSharedGroup, label: t.groupName, yes: t.createGroup, send: (name) => notifier.act('create_group', {'p_name': name}))), child: Text(t.newSharedGroup)),
        OutlinedButton(onPressed: () => showDialog<void>(context: context, builder: (_) => const _JoinGroup()), child: Text(t.joinGroup)),
      ],
    );
  }
}

/// One name, for a new group or a guest.
class _NameForm extends StatefulWidget {
  const _NameForm({required this.title, required this.label, required this.yes, required this.send});
  final String title, label, yes;
  final Future<String?> Function(String) send;
  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  final _name = TextEditingController();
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
      content: _message != null ? Text(_message!) : TextField(controller: _code, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(labelText: t.inviteCode, errorText: _error, errorMaxLines: 4)),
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
          Text(i.guest == null ? t.wantsToJoinGroup(name) : t.wantsToBeGuest(name, _name(t, group, i.guest!))),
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
      title: ref.watch(sharedProvider).value?.groups.where((g) => g.id == id).firstOrNull?.name ?? t.sharedGroups,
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
          if (g.state == 'closing') Note(Tone.pending, Icons.hourglass_bottom, t.stateClosing, t.confirmedOnly),
          if (g.state == 'finalized') Note(Tone.neutral, Icons.lock_outline, t.stateFinalized, t.accountClosed),
          if (g.state == 'frozen') Note(Tone.neutral, Icons.ac_unit, t.stateFrozen, t.confirmedOnly),
          if (g.former) Note(Tone.neutral, Icons.logout, t.leftTag, t.youLeft),
          if (g.admin) for (final i in g.invitations) if (i.state == 'redeemed') _Join(g, i),
          RowCard([InfoRow(icon: Icons.people_outline, title: t.members, subtitle: [for (final m in g.members) if (m.active) _name(t, g, m.id)].join(', '), onTap: () => context.push('/shared-groups/$id/members'))]),
          if (g.ledger != null) ...[
            Heading(t.groupBalances),
            RowCard([
              for (final m in g.members)
                if (g.ledger!.positions[m.id]!.confirmed != 0 || m.active)
                  ListTile(
                    title: Text(_name(t, g, m.id)),
                    subtitle: Text(switch (g.ledger!.positions[m.id]!.confirmed) { > 0 => t.isOwed, < 0 => t.owesGroup, _ => t.settledUp }),
                    trailing: g.ledger!.positions[m.id]!.confirmed == 0 ? null : Amount(g.ledger!.positions[m.id]!.confirmed.abs()),
                  ),
            ]),
          ],
          if (suggestions.isNotEmpty && g.state != 'finalized') ...[
            Heading(t.waysToSettle),
            RowCard([for (final s in suggestions) ListTile(title: Text(t.canPay(_name(t, g, s.from), _name(t, g, s.to))), trailing: Amount(s.amount))]),
            Soft(t.suggestionNotPaid),
            OutlinedButton(onPressed: ref.watch(prefsProvider.select((p) => p.hidden)) ? null : () => _copySummary(context, g), child: Text(t.copySummary)),
            if (ref.watch(prefsProvider.select((p) => p.hidden))) Soft(t.showAmountsToCopy),
          ],
          if (active && g.state == 'active')
            FilledButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _BillForm(g)), child: Text(t.addGroupBill)),
          if (g.me != null && g.state != 'finalized' && g.state != 'frozen')
            OutlinedButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _PayForm(g)), child: Text(t.recordPayment)),
          if (g.payments.isNotEmpty) ...[Heading(t.groupPayments), for (final p in g.payments.reversed) _PaymentCard(g, p)],
          if (g.bills.isNotEmpty) ...[Heading(t.groupBills), for (final b in g.bills.reversed) _BillCard(g, b)],
        ];
      },
    );
  }

  /// Names and amounts only, and only when the person asks (FR-38).
  Future<void> _copySummary(BuildContext context, SharedGroup g) async {
    final t = context.t, messenger = ScaffoldMessenger.of(context);
    String name(String id) => g.member(id)?.name ?? t.unnamed;
    final ways = g.ledger!.suggestions();
    final text = ways.isEmpty
        ? t.summaryNone(g.name)
        : [t.summaryTitle(g.name), for (final s in ways) t.summaryLine(name(s.from), name(s.to), formatRupees(s.amount))].join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: Text(t.summaryCopied)));
  }
}

class _BillCard extends ConsumerWidget {
  const _BillCard(this.group, this.bill);
  final SharedGroup group;
  final GroupBill bill;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, g = group, b = bill, notifier = ref.read(sharedProvider.notifier);
    final onIt = b.payer == g.meId || b.shares.containsKey(g.meId), disputing = b.disputes.contains(g.meId);
    final changeable = !b.voided && (g.state == 'active' || g.state == 'closing') && (b.payer == g.meId || (b.createdBy == g.meId && g.me?.active == true));
    Widget button(String label, VoidCallback act) => OutlinedButton(onPressed: act, child: Text(label));
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s,
        children: [
          if (b.description != null) Text(b.description!),
          Text(t.paidByName(_name(t, g, b.payer))),
          Amount(b.paise, struck: b.voided),
          Text(showDay(b.date, DateTime(0))),
          for (final s in b.shares.entries) Row(spacing: Space.s, children: [Expanded(child: Text(_name(t, g, s.key))), Amount(s.value, struck: b.voided)]),
          if (b.voided) Tag(Icons.block, t.billCancelled),
          if (b.disputes.isNotEmpty && !b.voided) Tag(Icons.error_outline, t.disputedByNames([for (final d in b.disputes) _name(t, g, d)].join(', ')), tone: Tone.error),
          if (!b.voided && g.state != 'finalized')
            Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              children: [
                if (onIt) button(disputing ? t.withdrawDispute : t.disputeBill, () => _say(context, notifier.act('set_expense_dispute', {'p_expense': b.id, 'p_on': !disputing}))),
                if (changeable) button(t.editBill, () => showDialog<void>(context: context, builder: (_) => _BillForm(g, bill: b))),
                if (changeable)
                  button(t.removeBill, () async {
                    if (await askSheet(context, title: t.removeBill, body: t.removeBillBody, yes: t.removeBill, danger: true) && context.mounted) {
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
          Text(t.paidTo(_name(t, g, p.payer), _name(t, g, p.receiver))),
          Amount(p.paise, struck: const {'reversed', 'rejected', 'cancelled', 'replaced'}.contains(p.status)),
          Text(showDay(p.date, DateTime(0))),
          Tag(icon, _payState(t, p.status), tone: tone),
          if (p.status == 'cannot_confirm') Text(t.cannotConfirmBody),
          if (p.reversalAskedBy != null) Text(t.reversalAsked(_name(t, g, p.reversalAskedBy!))),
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
    setState(() => _busy = true);
    final what = _what.text.trim().isEmpty ? null : _what.text.trim();
    final refusal = b == null
        ? await notifier.act('record_expense', {'p_scope': g.id, 'p_expense': _id, 'p_payer': _payer, 'p_amount': '$paise', 'p_date': _date, 'p_description': what, 'p_among': _among.toList()})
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
          if (b == null)
            DropdownButtonFormField<String>(
              initialValue: _payer,
              isExpanded: true,
              decoration: InputDecoration(labelText: t.whoPaid),
              items: [for (final m in g.members) if (m.active) DropdownMenuItem(value: m.id, child: Text(_name(t, g, m.id)))],
              onChanged: (v) => _payer = v ?? g.meId,
            ),
          Text(t.sharedBy),
          for (final m in g.members)
            if (m.active || (b?.shares.containsKey(m.id) ?? false))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_name(t, g, m.id)),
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
    final refusal = await ref.read(sharedProvider.notifier).act('record_settlement',
        {'p_scope': g.id, 'p_settlement': _id, 'p_payer': _payer, 'p_receiver': receiver, 'p_amount': '$paise', 'p_date': _date, 'p_replaces': widget.replaces?.id});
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
      items: [for (final m in g.members) DropdownMenuItem(value: m.id, child: Text(_name(t, g, m.id)))],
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
                  Text(_name(t, g, m.id)),
                  Tags([
                    if (m.state == 'former') Tag(Icons.logout, t.leftTag),
                    if (m.state == 'disconnected') Tag(Icons.link_off, t.disconnectedTag),
                    if (m.state == 'deleted') Tag(Icons.person_off_outlined, t.deletedTag),
                    if (m.guest) Tag(Icons.person_outline, t.guestTag),
                    if (m.active && !m.guest)
                      Tag(Icons.badge_outlined, m.role == 'owner' ? t.roleOwner : m.role == 'admin' ? t.roleAdmin : t.roleMember),
                  ]),
                  if (m.id != g.meId && live)
                    Wrap(
                      spacing: Space.s,
                      runSpacing: Space.s,
                      children: [
                        if (g.admin && m.guest && m.active) button(t.linkGuest, () => _invite(context, notifier, guest: m.id)),
                        if (g.owner && m.active && !m.guest) ...[
                          button(m.role == 'admin' ? t.makeMember : t.makeAdmin, () => manage(m.role == 'admin' ? 'make_member' : 'make_admin', m.id)),
                          button(t.makeOwner, () => manage('make_owner', m.id)),
                        ],
                        if (g.admin && m.active && m.role != 'owner') button(t.removeMember, () => ask('remove', t.removeMember, t.removeMemberBody, m.id)),
                      ],
                    ),
                ],
              ),
            ),
          if (g.admin && open) ...[
            FilledButton(onPressed: () => _invite(context, notifier), child: Text(t.inviteToGroup)),
            OutlinedButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _NameForm(title: t.addGuest, label: t.guestName, yes: t.send, send: (name) => notifier.act('add_guest', {'p_scope': id, 'p_name': name}))), child: Text(t.addGuest)),
          ],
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
          if (g.owner && open) button(t.closeGroup, () => ask('close', t.closeGroup, t.closeGroupBody)),
          if (g.me?.active == true && !g.owner) button(t.leaveGroup, () => ask('leave', t.leaveGroup, t.leaveGroupBody)),
          TextButton(onPressed: () => ask('disconnect', t.cutContact, t.cutContactBody), child: Text(t.cutContact)),
        ];
      },
    );
  }

  Future<void> _invite(BuildContext context, SharedNotifier notifier, {String? guest}) async {
    final messenger = ScaffoldMessenger.of(context), t = context.t;
    final (answer, refusal) = await notifier.ask('create_group_invitation', {'p_scope': id, 'p_guest': guest});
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
        content: Column(mainAxisSize: MainAxisSize.min, spacing: Space.m, children: [SelectableText(code, style: c.text.headlineSmall), Text(c.t.inviteCodeBody)]),
        actions: [
          TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: code)), child: Text(c.t.copy)),
          TextButton(onPressed: () => Navigator.pop(c), child: Text(c.t.close)),
        ],
      ),
    );
  }
}
