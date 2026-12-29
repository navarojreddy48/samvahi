import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/state.dart';
import '../../app/qr.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../../core/money/paise.dart';
import '../../l10n/app_localizations.dart';
import '../home/home_screen.dart' show setOffProvider;
import '../../core/database/account_database.dart';
import '../sync/outbox.dart';
import 'mutual.dart';

String refusalText(AppLocalizations t, String code) => switch (code) {
  'OFFLINE' => t.noAnswer,
  'LIMIT' => t.sharedLimit,
  'FIX_FIRST' => t.sharedFixFirst,
  'OUTDATED' => t.sharedOutdated,
  'CODE_NOT_ACCEPTED' => t.codeNotAccepted,
  'TOO_SOON' => t.reminderSoon,
  'NOTHING_WAITING' => t.reminderNothing,
  'RATE_LIMITED' => t.sharedTooMany,
  _ => t.sharedRefused,
};

/// Says why a change was refused. The messenger is taken first: the card that asked may be gone by the time the answer comes.
Future<void> _say(BuildContext context, Future<String?> change) async {
  final messenger = ScaffoldMessenger.of(context), t = context.t, refusal = await change;
  if (refusal != null && messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(refusalText(t, refusal))));
}

/// Reminds whoever hasn't approved yet, and says what became of it.
Future<void> remind(BuildContext context, SharedNotifier notifier, String scope) async {
  final messenger = ScaffoldMessenger.of(context), t = context.t, refusal = await notifier.act('nudge', {'p_scope': scope});
  if (messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(refusal == null ? t.reminderSent : refusalText(t, refusal))));
}

/// Shown while something this person recorded waits for the other's answer.
class _Remind extends ConsumerWidget {
  const _Remind(this.account);
  final SharedAccount account;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = account;
    if (a.closed || !a.entries.any((e) => e.state == 'pending' && e.by == a.me)) return const SizedBox.shrink();
    return OutlinedButton.icon(
      onPressed: () => remind(context, ref.read(sharedProvider.notifier), a.id),
      icon: const Icon(Icons.notifications_active_outlined),
      label: Text(context.t.remindName(a.otherName ?? context.t.unnamed)),
    );
  }
}

/// The shared data, or what stands in for it while it loads or after it fails.
class _Shared extends ConsumerWidget {
  const _Shared({required this.title, required this.children});
  final String title;
  final List<Widget> Function(SharedData data, SharedNotifier notifier) children;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, shared = ref.watch(sharedProvider), notifier = ref.read(sharedProvider.notifier);
    final saved = ref.watch(contactsProvider).value ?? const [];
    final data = shared.value == null ? null : withSavedNames(shared.value!, {for (final c in saved) if (c.link != null) c.link!: c.name});
    return AppPage(
      title: title,
      actions: [const HideButton(), IconButton(tooltip: t.refresh, icon: const Icon(Icons.refresh), onPressed: () => ref.invalidate(sharedProvider))],
      children: [
        if (data == null && shared.hasError) Text(t.sharedRefused),
        if (data == null && !shared.hasError) const Center(child: CircularProgressIndicator()),
        if (data != null) ...[if (data.offline) Note(Tone.pending, Icons.cloud_off_outlined, t.notConnected, t.sharedOffline), ...children(data, notifier)],
      ],
    );
  }
}

class SharedScreen extends ConsumerWidget {
  const SharedScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    return _Shared(
      title: t.sharedAccounts,
      children: (data, notifier) => [
        if (data.accounts.every((a) => a.other == null)) EmptyState(Icons.group_outlined, t.noSharedAccounts, t.noSharedAccountsBody),
        for (final a in data.accounts)
          if (a.other != null)
            RowCard([InfoRow(icon: a.loan ? Icons.swap_horiz : Icons.person_outline, title: a.otherName ?? t.unnamed, subtitle: _waiting(t, a) ?? (a.loan ? t.sharedLoans : null), onTap: () => context.push('/shared/${a.id}'))])
          else
            for (final i in a.invitations)
              if (i.state == 'redeemed')
                JoinApproval(i)
              else if (i.state == 'open' && !a.closed)
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: Space.s,
                    children: [Text(t.invitationOpen), OutlinedButton(onPressed: () => _say(context, notifier.cancelInvitation(i.id)), child: Text(t.cancelInvitation))],
                  ),
                ),
        FilledButton(onPressed: () => _invite(context, notifier), child: Text(t.inviteSomeone)),
        OutlinedButton(onPressed: () => showDialog<void>(context: context, builder: (_) => const EnterCodeDialog()), child: Text(t.enterCode)),
      ],
    );
  }

  static String? _waiting(AppLocalizations t, SharedAccount a) {
    final n = a.entries.where((e) => e.state == 'pending' && e.by != a.me).length;
    return n == 0 ? null : t.waitingForYou(n);
  }

  Future<void> _invite(BuildContext context, SharedNotifier notifier) => inviteWithCode(context, notifier);
}

/// Makes an invitation and shows its code once. [made] is told which account it is for.
Future<void> inviteWithCode(BuildContext context, SharedNotifier notifier, {bool loan = false, Future<void> Function(String scope)? made}) async {
  final device = ProviderScope.containerOf(context).read(deviceProvider);
  final messenger = ScaffoldMessenger.of(context), t = context.t, result = await notifier.invite(loan: loan);
  final code = result.code;
  if (result.scope != null && code != null) await made?.call(result.scope!);
  if (code == null || !context.mounted) {
    if (code == null && messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(refusalText(t, result.refusal ?? 'INVALID'))));
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: Text(c.t.inviteCode),
      content: Column(mainAxisSize: MainAxisSize.min, spacing: Space.m, children: [QrView(qrData(loan ? 'p' : 'a', code)), Text(code, style: c.text.headlineSmall), Text(loan ? c.t.linkCodeBody : c.t.inviteCodeBody)]),
      actions: [
        TextButton(onPressed: () => device.copy(code), child: Text(c.t.copy)),
        TextButton(onPressed: () => Navigator.pop(c), child: Text(c.t.close)),
      ],
    ),
  );
}

/// Takes a person's six-digit code, shows who they are, and links on a yes.
class LinkCodeDialog extends ConsumerStatefulWidget {
  const LinkCodeDialog({super.key, required this.linked});
  /// Given the new account and the other person's own name.
  final Future<void> Function(String scope, String name) linked;
  @override
  ConsumerState<LinkCodeDialog> createState() => _LinkCodeState();
}

class _LinkCodeState extends ConsumerState<LinkCodeDialog> {
  final _code = TextEditingController();
  String? _name, _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    final t = context.t, result = await ref.read(sharedProvider.notifier).peek(_code.text.trim());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.refusal == null ? null : refusalText(t, result.refusal!);
      _name = result.refusal == null ? result.name ?? t.unnamed : null;
    });
  }

  Future<void> _link() async {
    setState(() => _busy = true);
    final t = context.t, result = await ref.read(sharedProvider.notifier).link(_code.text.trim());
    if (result.scope != null) await widget.linked(result.scope!, _name!);
    if (!mounted) return;
    if (result.scope != null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _name = null;
        _error = refusalText(t, result.refusal ?? 'INVALID');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, name = _name;
    return AlertDialog(
      scrollable: true,
      title: Text(name == null ? t.linkEnterCode : t.linkWith(name)),
      content: name != null
          ? Text(t.linkConfirmBody)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.s,
              children: [
                ScanButton(
                  'p',
                  found: (code) {
                    _code.text = code;
                    _check();
                  },
                  problem: (message) => setState(() => _error = message),
                ),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: t.sixDigitCode, errorText: _error, errorMaxLines: 4),
                ),
              ],
            ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        FilledButton(onPressed: _busy ? null : (name == null ? _check : _link), child: Text(name == null ? t.checkCode : t.yesLink)),
      ],
    );
  }
}

/// Someone used a code. They see nothing until this is approved (FR-21).
class JoinApproval extends ConsumerWidget {
  const JoinApproval(this.invitation, {super.key});
  final Invitation invitation;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, notifier = ref.read(sharedProvider.notifier);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s,
        children: [
          Text(t.wantsToJoin(invitation.name ?? t.unnamed)),
          Text(t.checkCodeBody(invitation.checkCode ?? '')),
          FilledButton(onPressed: () => _say(context, notifier.decideJoin(invitation.id, approve: true)), child: Text(t.codesMatch)),
          OutlinedButton(onPressed: () => _say(context, notifier.decideJoin(invitation.id, approve: false)), child: Text(t.doNotAllow)),
        ],
      ),
    );
  }
}

class EnterCodeDialog extends ConsumerStatefulWidget {
  const EnterCodeDialog({super.key});
  @override
  ConsumerState<EnterCodeDialog> createState() => _EnterCodeState();
}

class _EnterCodeState extends ConsumerState<EnterCodeDialog> {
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
    final t = context.t, result = await ref.read(sharedProvider.notifier).redeem(_code.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.refusal == null ? null : refusalText(t, result.refusal!);
      _message = result.refusal == null ? t.askedToJoin(result.name ?? t.unnamed, result.checkCode ?? '') : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      scrollable: true,
      title: Text(t.enterCode),
      content: _message != null ? Text(_message!) : TextField(controller: _code, autocorrect: false, enableSuggestions: false, decoration: InputDecoration(labelText: t.inviteCode, errorText: _error, errorMaxLines: 4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        if (_message == null) FilledButton(onPressed: _busy ? null : _send, child: Text(t.send)),
      ],
    );
  }
}

class SharedAccountScreen extends ConsumerWidget {
  const SharedAccountScreen(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, loan = ref.watch(sharedProvider).value?.accounts.any((a) => a.id == id && a.loan) ?? false;
    return _Shared(
      title: loan ? t.sharedLoans : t.sharedAccount,
      children: (data, notifier) {
        final a = data.accounts.where((a) => a.id == id).firstOrNull;
        // Also what is seen right after disconnecting.
        if (a == null || a.other == null) return [Note(Tone.neutral, Icons.lock_outline, t.noLongerAvailable, t.accountGone)];
        final name = a.otherName ?? t.unnamed, unsent = data.unsent.where((i) => i.scopeId == id);
        // Money lent both ways cancels out; money held is kept apart.
        int shown(String owner) {
          final held = balanceOf(a.entries, owner);
          if (!a.loan) return held;
          final net = held - balanceOf(a.entries, owner == a.me ? a.other! : a.me);
          return net > 0 ? net : 0;
        }
        return [
          RowCard([
            for (final (title, owner) in [(a.loan ? t.owesYouName(name) : t.yoursTheyHold(name), a.me), (a.loan ? t.youOweName(name) : t.theirsYouHold(name), a.other!)])
              ListTile(title: Text(title), subtitle: Align(alignment: AlignmentDirectional.centerStart, child: Amount(shown(owner)))),
          ]),
          Soft(t.confirmedOnly),
          if (a.closed) Note(Tone.neutral, Icons.lock_outline, t.noLongerAvailable, t.accountClosed),
          if (a.blocked) Note(Tone.neutral, Icons.block, t.youBlocked(name), t.youBlockedBody),
          if (unsent.isNotEmpty || a.entries.isNotEmpty) RowCard([for (final i in unsent) _Unsent(a, i), for (final e in a.entries) _EntryRow(a, e)]),
          _Remind(a),
          if (!a.closed) ...[
            FilledButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _EntryForm(a)), child: Text(t.addSharedEntry)),
          ],
          OutlinedButton(onPressed: () => _say(context, notifier.block(a, !a.blocked)), child: Text(a.blocked ? t.unblock : t.block)),
          if (!a.closed)
            TextButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _Disconnect(a, unsent.length)), child: Text(t.disconnect)),
        ];
      },
    );
  }
}

/// An entry saved on the phone that the server doesn't have yet, or has refused.
class _Unsent extends ConsumerWidget {
  const _Unsent(this.account, this.item);
  final SharedAccount account;
  final OutboxData item;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, input = jsonDecode(item.content) as Map<String, dynamic>;
    final refused = item.state == 'needsReview' || item.state == 'failed';
    final entry = SharedEntry(id: item.opId, owner: input['p_owner'] as String, kind: input['p_kind'] as String, state: 'pending', paise: int.parse(input['p_amount'] as String), by: account.me, date: input['p_date'] as String, time: input['p_time'] as String?);
    final status = refused ? refusalText(t, item.errorCode ?? '') : (item.tries == 0 ? t.waitingToSend : t.checkingSent);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoRow(
          icon: refused ? Icons.error_outline : Icons.schedule,
          tone: refused ? Tone.error : Tone.pending,
          title: showWhen(entry.date, entry.time, ref.watch(clockProvider)()),
          subtitle: '${entryName(t, account, entry)}. ${t.notSent}. $status',
          trailing: Amount(entry.paise),
        ),
        if (refused)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.m),
            child: OutlinedButton(onPressed: () => ref.read(sharedProvider.notifier).discard(item.opId), child: Text(t.removeUnsent)),
          ),
      ],
    );
  }
}

/// A linked person's shared entries, shown on their own page.
class LinkedEntries extends ConsumerWidget {
  const LinkedEntries(this.account, {super.key});
  final SharedAccount account;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, a = account, data = ref.watch(sharedProvider).value;
    // What is still owed here, after money both ways has cancelled out.
    final (comes, goes) = ref.watch(setOffProvider).loans[a.id] ?? (0, 0);
    final unsent = [for (final i in data?.unsent ?? const <OutboxData>[]) if (i.scopeId == a.id && i.action == OfflineAction.proposeEntry.name) i];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        Heading(t.sharedLoans),
        if (data?.offline ?? false) Note(Tone.pending, Icons.cloud_off_outlined, t.notConnected, t.sharedOffline),
        if (a.closed) Note(Tone.neutral, Icons.lock_outline, t.noLongerAvailable, t.accountClosed),
        if (a.entries.isEmpty && unsent.isEmpty) Soft(t.noSharedYet),
        if (unsent.isNotEmpty || a.entries.isNotEmpty) RowCard([for (final i in unsent) _Unsent(a, i), for (final e in a.entries) _EntryRow(a, e)]),
        _Remind(a),
        if (!a.closed && comes + goes > 0) OutlinedButton(onPressed: () => showDialog<void>(context: context, builder: (_) => _EntryForm(a, start: 'returned')), child: Text(t.recordPaidBack)),
      ],
    );
  }
}

/// One entry, as compact as a private one. What needs an answer keeps its buttons in sight; the rest is a tap away.
class _EntryRow extends ConsumerWidget {
  const _EntryRow(this.account, this.entry);
  final SharedAccount account;
  final SharedEntry entry;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, e = entry, notifier = ref.read(sharedProvider.notifier), mine = e.by == account.me;
    final word = stateName(t, e.state, mine: mine), now = ref.watch(clockProvider)();
    final sent = account.loan ? sentByMe(account, e) : null;
    void form({required bool correction}) => showDialog<void>(context: context, builder: (_) => _EntryForm(account, entry: e, correction: correction));
    Future<void> decide(String d) => _say(context, notifier.decide(e, d));
    final actions = <(String, VoidCallback)>[
      if (!account.closed) ...[
        if (e.state == 'pending' && !mine) ...[(t.approve, () => decide('approve')), (t.reject, () => decide('reject')), (t.disputeEntry, () => decide('dispute'))],
        if (e.state == 'disputed' || (e.state == 'pending' && !mine)) (t.proposeChange, () => form(correction: false)),
        if (e.open && mine) (t.withdraw, () => _say(context, notifier.cancel(e))),
        if (e.state == 'confirmed') (t.correctEntry, () => form(correction: true)),
      ],
    ];
    final asks = !account.closed && (e.state == 'disputed' || (e.state == 'pending' && !mine));
    final about = [
      if (e.note != null) e.note!,
      if (e.corrects != null) t.isCorrection,
    ];
    final when = showWhen(e.date, e.time, now);
    final row = InfoRow(
      icon: sent == null ? Icons.swap_horiz : (sent ? Icons.north_east : Icons.south_west),
      title: when,
      subtitle: '${entryName(t, account, e)}. $word',
      trailing: Amount(e.paise, tone: sent == null ? Tone.neutral : (sent ? Tone.toYou : Tone.fromYou), struck: e.state == 'reversed'),
      onTap: () => showSheet<void>(
        context,
        title: entryName(t, account, e),
        children: (c) => [
          Amount(e.paise, struck: e.state == 'reversed'),
          Text(when),
          if (e.time == null && e.at != null) Text(t.recordedAt('${showDate(e.at!, now)}, ${showTime(e.at!)}')),
          for (final line in about) Text(line),
          Text(word),
          if (!asks)
            for (final (label, act) in actions)
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(c);
                  act();
                },
                child: Text(label),
              ),
        ],
      ),
    );
    if (!asks) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.s,
            children: [
              for (final line in about) Text(line, style: context.text.bodySmall),
              Wrap(spacing: Space.s, runSpacing: Space.s, children: [for (final (label, act) in actions) OutlinedButton(onPressed: act, child: Text(label))]),
            ],
          ),
        ),
      ],
    );
  }
}

/// Says what will stay outstanding and unsent, then asks. It never stands in the way (WF-05).
class _Disconnect extends ConsumerWidget {
  const _Disconnect(this.account, this.unsent);
  final SharedAccount account;
  final int unsent;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, a = account, name = a.otherName ?? t.unnamed;
    return AlertDialog(
      scrollable: true,
      title: Text(t.disconnectFrom(name)),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s,
        children: [
          Text(t.disconnectBody),
          Text(a.loan ? t.owesYouName(name) : t.yoursTheyHold(name)),
          Amount(balanceOf(a.entries, a.me)),
          Text(a.loan ? t.youOweName(name) : t.theirsYouHold(name)),
          Amount(balanceOf(a.entries, a.other!)),
          if (unsent > 0) Text(t.disconnectUnsent(unsent)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        FilledButton(
          onPressed: () {
            final change = ref.read(sharedProvider.notifier).disconnect(a);
            _say(context, change);
            // Back to the list: this account is no longer the person's to see.
            Navigator.pop(context);
          },
          child: Text(t.disconnect),
        ),
      ],
    );
  }
}

String stateName(AppLocalizations t, String state, {required bool mine}) => switch (state) {
  'confirmed' => t.stateConfirmed,
  'pending' => mine ? t.stateWaitingThem : t.stateWaitingYou,
  'disputed' => t.stateDisputed,
  'rejected' => t.stateRejected,
  'cancelled' => t.stateCancelled,
  _ => t.stateReversed,
};

/// Whose money an entry is about, in the words of its kind of account.
String ownerName(AppLocalizations t, SharedAccount a, SharedEntry e) =>
    a.loan ? (e.owner == a.me ? t.loanByYou : t.loanByThem) : (e.owner == a.me ? t.yourMoney : t.theirMoney);

/// What an entry is called to the person signed in. A linked person's money is simply sent or received.
String entryName(AppLocalizations t, SharedAccount a, SharedEntry e) =>
    a.loan ? (sentByMe(a, e) ? t.youSent : t.youReceived) : '${ownerName(t, a, e)} · ${kindName(t, e.kind)}';

String kindName(AppLocalizations t, String kind, {bool loan = false}) => switch (kind) {
  'received' => loan ? t.kindLent : t.kindHandedOver,
  'returned' => loan ? t.kindPaidBack : t.kindReturned,
  _ => t.kindOpening,
};

/// A new entry, or with [entry] a different version of it or a correction. The amount is never filled in for the person.
class _EntryForm extends ConsumerStatefulWidget {
  const _EntryForm(this.account, {this.entry, this.correction = false, this.start = 'received'});
  final String start;
  final SharedAccount account;
  final SharedEntry? entry;
  final bool correction;
  @override
  ConsumerState<_EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends ConsumerState<_EntryForm> {
  final _amount = TextEditingController(), _note = TextEditingController();
  late String _date = widget.entry?.date ?? dayOf(ref.read(clockProvider)());
  /// Opened to record money paid back: what happened, and who lent it, are already known.
  late final _back = widget.entry == null && widget.start == 'returned';
  late final _owed = ref.read(setOffProvider).loans[widget.account.id] ?? (0, 0);
  late bool _mine = !_back || _owed.$1 > 0;
  bool _busy = false;
  late String _kindChosen = widget.start;
  late String _time = clockOf(ref.read(clockProvider)());
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = context.t, e = widget.entry, a = widget.account, notifier = ref.read(sharedProvider.notifier);
    final int paise;
    try {
      paise = parseRupees(_amount.text);
    } on RuleRefused {
      setState(() => _error = t.enterAmountAsNumber);
      return;
    }
    var owner = _mine ? a.me : a.other!, kind = _kindChosen;
    // A linked person: one choice, sent or received, and the app works out what it is.
    if (e == null && a.loan && !_back) (owner: owner, kind: kind) = moneyMoved(a, _owed, sent: _mine, paise: paise);
    // Said here before sending; the server checks again.
    if (e == null && kind == 'returned' && (paise > returnableOf(a.entries, owner) || (_back && paise > (_mine ? _owed.$1 : _owed.$2)))) {
      setState(() => _error = t.sharedLimit);
      return;
    }
    setState(() => _busy = true);
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    final refusal = e == null
        ? await notifier.propose(a.id, owner: owner, kind: kind, paise: paise, date: _date, note: note, time: _time)
        : widget.correction
        ? await notifier.correct(e, paise: paise, date: _date, note: note)
        : await notifier.counter(e, paise: paise, date: _date, note: note);
    if (!mounted) return;
    if (refusal == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = refusalText(t, refusal);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, e = widget.entry;
    return AlertDialog(
      scrollable: true,
      title: Text(_back ? t.recordPaidBack : e == null ? t.addSharedEntry : (widget.correction ? t.correctEntry : t.proposeChange)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.m,
        children: [
          if (_back) ...[
            Text(_mine ? t.paysYouBack(widget.account.otherName ?? t.unnamed) : t.youPayBack(widget.account.otherName ?? t.unnamed)),
            Soft(t.stillOwed(formatRupees(_mine ? _owed.$1 : _owed.$2))),
          ] else if (e == null && widget.account.loan)
            Choice<bool>(value: _mine, options: {true: t.iSent, false: t.iReceived}, onChanged: (v) => setState(() => _mine = v))
          else if (e == null) ...[
            DropdownButtonFormField<bool>(
              initialValue: _mine,
              isExpanded: true,
              decoration: InputDecoration(labelText: t.whoseMoney),
              items: [DropdownMenuItem(value: true, child: Text(t.yourMoney)), DropdownMenuItem(value: false, child: Text(t.theirMoney))],
              onChanged: (v) => _mine = v ?? true,
            ),
            DropdownButtonFormField<String>(
              initialValue: _kindChosen,
              isExpanded: true,
              decoration: InputDecoration(labelText: t.whatHappened),
              items: [for (final k in const ['received', 'returned', 'opening']) DropdownMenuItem(value: k, child: Text(kindName(t, k)))],
              onChanged: (v) => _kindChosen = v ?? 'received',
            ),
          ],
          AmountField(_amount, error: _error),
          if (e == null)
            DayTimeRow(
              DayField(label: t.date, day: _date, compact: true, onPicked: (d) => setState(() => _date = d)),
              TimeField(time: _time, compact: true, onPicked: (v) => setState(() => _time = v)),
            )
          else
            DayField(label: t.date, day: _date, onPicked: (d) => setState(() => _date = d)),
          WordsField(_note, t.noteOptional, max: 200),
          Soft(t.otherMustApprove),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        FilledButton(onPressed: _busy ? null : _send, child: Text(t.send)),
      ],
    );
  }
}
