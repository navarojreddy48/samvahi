import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/state.dart';
import '../backup/cloud_backup.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../account/account.dart';
import '../activity/activity_screen.dart';
import '../activity/records_query.dart';
import '../debts/debt_screens.dart';
import '../debts/debts_repository.dart';
import '../groups/group_screens.dart';
import '../groups/groups_repository.dart';
import '../mutual/mutual.dart';
import '../mutual/mutual_screens.dart';
import '../shared_ledger/shared_ledger.dart';
import '../shared_ledger/shared_ledger_screens.dart';
import '../update/update_card.dart';

/// The categories of BR-18. They are never added together.
enum Category { lent, borrowed, groupsIn, groupsOut, heldByOthers, heldForOthers }

/// The shared accounts of whoever is signed in now, or null. Never those of the account signed in before.
final homeSharedProvider = Provider.autoDispose<SharedData?>((ref) {
  if (ref.watch(signInProvider) == null) return null;
  final account = ref.watch(accountProvider).value;
  if (account?.email == null || account?.profile != Profile.ready) return null;
  final data = ref.watch(sharedProvider).value;
  if (data == null || data.owner != account?.email) return null;
  final saved = ref.watch(contactsProvider).value ?? const [];
  return withSavedNames(data, {for (final c in saved) if (c.link != null) c.link!: c.name});
});

/// Every entry and loan account with money going both ways set off.
final setOffProvider = Provider.autoDispose((ref) => setOffBothWays(
  ref.watch(debtListProvider).value ?? const [],
  ref.watch(contactsProvider).value ?? const [],
  ref.watch(homeSharedProvider)?.accounts ?? const [],
));

final settledDebtsProvider = Provider.autoDispose<AsyncValue<List<DebtSummary>>>((ref) {
  final off = ref.watch(setOffProvider);
  return ref.watch(debtListProvider).whenData((_) => off.debts);
});

final categoryProvider = Provider.autoDispose.family<(int, int), Category>((ref, c) {
  final off = ref.watch(setOffProvider), debts = off.debts, groups = ref.watch(groupListProvider).value ?? const <GroupDetail>[];
  if (c == Category.heldByOthers || c == Category.heldForOthers) {
    return sharedTotal(ref.watch(homeSharedProvider)?.accounts ?? const [], mine: c == Category.heldByOthers);
  }
  final values = switch (c) {
    Category.lent || Category.borrowed => [for (final d in debts) if (d.debt.lent == (c == Category.lent) && d.left > 0) d.left],
    Category.groupsIn => [for (final g in groups) if (g.ledger.positions[g.user.id]!.confirmed > 0) g.ledger.positions[g.user.id]!.confirmed],
    Category.groupsOut => [for (final g in groups) if (g.ledger.positions[g.user.id]!.confirmed < 0) -g.ledger.positions[g.user.id]!.confirmed],
    Category.heldByOthers || Category.heldForOthers => const <int>[],
  };
  var total = (values.fold(0, (a, b) => a + b), values.length);
  // Money lent to or borrowed from a linked person counts with the rest of what was lent or borrowed.
  if (c == Category.lent || c == Category.borrowed) {
    final loans = [for (final l in off.loans.values) c == Category.lent ? l.$1 : l.$2].where((v) => v > 0);
    total = (loans.fold(total.$1, (a, b) => a + b), total.$2 + loans.length);
  }
  // Shared groups belong in the same two group categories as groups kept on the phone.
  if (c == Category.groupsIn || c == Category.groupsOut) {
    final shared = sharedGroupTotal(ref.watch(homeSharedProvider)?.groups ?? const [], owedToMe: c == Category.groupsIn);
    total = (total.$1 + shared.$1, total.$2 + shared.$2);
  }
  return total;
});

/// Whether shared groups are part of a group category's total, which then isn't only what is on this phone.
bool _withShared(WidgetRef ref, Category k) =>
    ((k == Category.lent || k == Category.borrowed) && sharedTotal(ref.watch(homeSharedProvider)?.accounts ?? const [], mine: k == Category.lent, loan: true).$2 > 0) ||
    (k == Category.groupsIn || k == Category.groupsOut) &&
    sharedGroupTotal(ref.watch(homeSharedProvider)?.groups ?? const [], owedToMe: k == Category.groupsIn).$2 > 0;

String categoryName(BuildContext c, Category k) => switch (k) {
  Category.lent => c.t.youLent,
  Category.borrowed => c.t.youBorrowed,
  Category.groupsIn => c.t.groupsOweYou,
  Category.groupsOut => c.t.youOweGroups,
  Category.heldByOthers => c.t.heldByOthers,
  Category.heldForOthers => c.t.heldForOthers,
};

/// Asked once, when an account first gets records of its own on a phone that already had some.
class _MoveRecords extends ConsumerStatefulWidget {
  const _MoveRecords();
  @override
  ConsumerState<_MoveRecords> createState() => _MoveRecordsState();
}

class _MoveRecordsState extends ConsumerState<_MoveRecords> {
  bool _busy = false;

  Future<void> _answer({required bool move}) async {
    setState(() => _busy = true);
    // Read first: once answered, this card is gone.
    final vault = ref.read(vaultProvider.notifier), prefs = ref.read(prefsProvider.notifier), cloud = ref.read(cloudProvider.notifier);
    if (move) await vault.takeGuestRecords();
    await prefs.set('askMove', false);
    await cloud.sync();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s,
        children: [
          Text(t.moveTitle, style: context.text.titleMedium),
          Soft(t.moveBody),
          FilledButton(onPressed: _busy ? null : () => _answer(move: true), child: Text(t.moveRecords)),
          OutlinedButton(onPressed: _busy ? null : () => _answer(move: false), child: Text(t.keepRecords)),
        ],
      ),
    );
  }
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.floating});
  final Widget floating;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, now = ref.watch(clockProvider)(), debts = ref.watch(settledDebtsProvider), groups = ref.watch(groupListProvider);
    final page = [const HideButton(), IconButton(tooltip: t.settings, icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/settings'))];
    if (!debts.hasValue || !groups.hasValue) return AppPage(title: t.appName, back: false, actions: page, floating: floating, children: [Loaded(debts, (_) => Loaded(groups, (_) => const SizedBox()))]);
    // Only the development app can sign in, so only it shows shared accounts.
    final canShare = ref.watch(signInProvider) != null, shared = ref.watch(homeSharedProvider);
    final sharedRows = !canShare ? const <Widget>[] : <Widget>[
      Heading(t.sharedAccounts),
      const _SharedRow(),
    ];
    if (debts.requireValue.isEmpty && groups.requireValue.isEmpty && (shared?.accounts.every((a) => a.other == null) ?? true) && (shared?.groups.isEmpty ?? true)) {
      return AppPage(
        title: t.appName,
        back: false,
        actions: page,
        floating: floating,
        children: [
          const UpdateCard(),
          if (ref.watch(prefsProvider).askMove) const _MoveRecords(),
          EmptyState(Icons.menu_book_outlined, t.homeEmpty, t.homeEmptyBody),
          RowCard([
            InfoRow(icon: Icons.swap_horiz, tone: Tone.confirmed, title: t.addDebt, subtitle: t.addDebtBody, onTap: () => context.push('/people/debts/new')),
            InfoRow(icon: Icons.groups_outlined, tone: Tone.confirmed, title: t.splitBill, subtitle: t.splitBillBody, onTap: () => context.push('/groups/new')),
          ]),
          ...sharedRows,
        ],
      );
    }
    final due = [for (final d in debts.requireValue) if (d.left > 0 && d.debt.dueDate != null && daysBetween(dayOf(now), d.debt.dueDate!) <= 14) d]..sort((a, b) => a.debt.dueDate!.compareTo(b.debt.dueDate!));
    final recent = ref.watch(eventsProvider((const EventFilter(), 5))).value ?? const <RecordEvent>[];
    return AppPage(
      title: t.appName,
      back: false,
      actions: page,
      floating: floating,
      children: [
        const UpdateCard(),
        if (ref.watch(prefsProvider).askMove) const _MoveRecords(),
        if (ref.watch(backupDueProvider)) Note(Tone.pending, Icons.backup_outlined, t.backupDue, t.backupDueBody, action: t.backUpNow, onAction: () => context.push('/settings/backup')),
        const _Total(),
        const _Waiting(),
        Heading(t.moneyWithOthers),
        const _Fold(),
        ...sharedRows,
        if (due.isNotEmpty) ...[Heading(t.comingUp), RowCard([for (final d in due.take(3)) DebtRow(d)])],
        if (recent.isNotEmpty) ...[
          Row(children: [Expanded(child: Heading(t.recent)), TextButton(onPressed: () => context.go('/activity'), child: Text(t.seeAll))]),
          RowCard([for (final e in recent) EventRow(e)]),
        ],
      ],
    );
  }
}

/// What someone else recorded and only this person can answer, with the answer buttons right there.
class _Waiting extends ConsumerWidget {
  const _Waiting();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, data = ref.watch(homeSharedProvider);
    if (data == null) return const SizedBox.shrink();
    final notifier = ref.read(sharedProvider.notifier);
    Future<void> send(Future<String?> change, String Function(String) says) async {
      final messenger = ScaffoldMessenger.of(context), refusal = await change;
      if (refusal != null && messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(says(refusal))));
    }
    Widget card(String who, String what, int paise, String when, String open, List<(String, VoidCallback)> answers) => Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s,
        children: [
          Text(who, style: context.text.titleMedium),
          Text(what),
          Amount(paise),
          Soft(when),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final (label, act) in answers) FilledButton.tonal(onPressed: act, child: Text(label)),
              TextButton(onPressed: () => context.push(open), child: Text(t.openIt)),
            ],
          ),
        ],
      ),
    );
    Widget join(String who, String says, String open) => RowCard([
      InfoRow(icon: Icons.person_add_alt, tone: Tone.pending, title: who, subtitle: says, onTap: () => context.push(open)),
    ]);
    final waiting = <Widget>[
      for (final a in data.accounts)
        if (!a.closed) ...[
          for (final e in a.entries)
            if (e.state == 'pending' && e.by != a.me)
              card(a.otherName ?? t.unnamed, entryName(t, a, e), e.paise, showWhen(e.date, e.time, DateTime(0)), '/shared/${a.id}', [
                (t.approve, () => send(notifier.decide(e, 'approve'), (c) => refusalText(t, c))),
                (t.reject, () => send(notifier.decide(e, 'reject'), (c) => refusalText(t, c))),
              ]),
          for (final i in a.invitations)
            if (i.state == 'redeemed') join(i.name ?? t.unnamed, t.wantsToJoin(i.name ?? t.unnamed), '/shared/${a.id}'),
        ],
      for (final g in data.groups)
        if (g.state != 'finalized') ...[
          for (final p in g.payments)
            if (p.waiting && p.receiver == g.meId)
              card(g.name, t.paidTo(memberName(t, g, p.payer), memberName(t, g, p.receiver)), p.paise, showWhen(p.date, p.time, DateTime(0)), '/shared-groups/${g.id}', [
                for (final (label, decision) in [(t.stepConfirm, 'confirm'), (t.stepReject, 'reject')])
                  (label, () => send(notifier.act('decide_settlement', {'p_settlement': p.id, 'p_expected': p.version, 'p_decision': decision}), (c) => groupRefusalText(t, c))),
              ]),
          if (g.admin)
            for (final i in g.invitations)
              if (i.state == 'redeemed') join(g.name, t.waitingForYou(1), '/shared-groups/${g.id}'),
        ],
    ];
    if (waiting.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: Space.m, children: [Heading(t.waitingHeading), ...waiting]);
  }
}

/// Everything coming to you less everything going from you.
class _Total extends ConsumerWidget {
  const _Total();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    int sum(List<Category> k) => k.fold(0, (s, c) => s + ref.watch(categoryProvider(c)).$1);
    final comes = sum(const [Category.lent, Category.groupsIn, Category.heldByOthers]);
    final goes = sum(const [Category.borrowed, Category.groupsOut, Category.heldForOthers]);
    final net = comes - goes, tone = net == 0 ? Tone.neutral : (net > 0 ? Tone.toYou : Tone.fromYou);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(net == 0 ? t.totalEven : (net > 0 ? t.totalToYou : t.totalFromYou), style: context.text.bodySmall),
          Amount(net.abs(), tone: tone, style: context.text.displaySmall),
          KeyLine(Tone.toYou, t.comesToYou, comes),
          KeyLine(Tone.fromYou, t.goesFromYou, goes),
        ],
      ),
    );
  }
}

/// The open ledger: what comes to you on the left page, what goes from you on the right.
class _Fold extends ConsumerWidget {
  const _Fold();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors, big = MediaQuery.textScalerOf(context).scale(16) > 21;
    Widget head(IconData i, String s, Tone t) => Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, Space.s),
      child: Row(spacing: 6, children: [ExcludeSemantics(child: Icon(i, size: 18, color: t.color(c))), Expanded(child: Text(s, style: context.text.labelLarge!.copyWith(color: t.color(c))))]),
    );
    // Money held for each other is shown only while there is some.
    bool any(Category k) => ref.watch(categoryProvider(k)).$1 > 0;
    // Each kind of money is its own tile, so that no two look like parts of one total.
    Widget cell(Category k, Tone tone) {
      final shared = k == Category.heldByOthers || k == Category.heldForOthers;
      final local = k == Category.groupsIn || k == Category.groupsOut;
      return Pressable(
        child: Card(
          child: MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: () => context.push('/home/category/${k.name}'),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 128),
                  padding: const EdgeInsets.all(Space.l),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Space.xs,
                    children: [
                      ExcludeSemantics(
                        child: IconTile(
                          icon: shared ? Icons.savings_outlined : local ? Icons.groups_rounded : Icons.person_rounded,
                          tone: tone,
                          size: 34,
                        ),
                      ),
                      Text(categoryName(context, k), style: context.text.bodySmall),
                      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Amount(ref.watch(categoryProvider(k)).$1, style: context.text.headlineSmall)),
                      Tags([
                        if (shared) Tag(Icons.group_outlined, context.t.labelShared) else if (local) Tag.local(context) else Tag.private(context),
                        if (_withShared(ref, k)) Tag(Icons.group_outlined, context.t.labelShared),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget side(Widget h, List<Category> k, Tone tone) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: Space.m, children: [h, for (final category in k) cell(category, tone)]);
    final left = side(head(Icons.south_west_rounded, context.t.comesToYou, Tone.toYou), [Category.lent, Category.groupsIn, if (any(Category.heldByOthers)) Category.heldByOthers], Tone.toYou);
    final right = side(head(Icons.north_east_rounded, context.t.goesFromYou, Tone.fromYou), [Category.borrowed, Category.groupsOut, if (any(Category.heldForOthers)) Category.heldForOthers], Tone.fromYou);
    return big
        ? Column(spacing: Space.l, children: [left, right])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: Space.m, children: [Expanded(child: left), Expanded(child: right)]);
  }
}

/// The way into shared accounts from the first screen, saying what is needed or waiting.
class _SharedRow extends ConsumerWidget {
  const _SharedRow();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, account = ref.watch(accountProvider).value, data = ref.watch(homeSharedProvider);
    final ready = account?.email != null && account?.profile == Profile.ready;
    final waiting = data == null ? 0 : waitingOn(data.accounts), people = data?.accounts.where((a) => a.other != null).length ?? 0;
    final says = !ready
        ? t.signInToShare
        : data == null
        ? t.loadingShared
        : data.offline
        ? t.sharedSaved
        : waiting > 0
        ? t.waitingForYou(waiting)
        : people == 0
        ? t.inviteOrEnter
        : t.sharedWith(people);
    return RowCard([
      InfoRow(
        icon: Icons.group_outlined,
        tone: waiting > 0 ? Tone.pending : Tone.confirmed,
        title: ready ? t.openShared : t.signInGoogle,
        subtitle: says,
        onTap: () => context.push(ready ? '/shared' : '/settings/account'),
      ),
    ]);
  }
}

class CategoryScreen extends ConsumerWidget {
  const CategoryScreen(this.kind, {super.key});
  final Category kind;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, private = kind == Category.lent || kind == Category.borrowed;
    final (total, count) = ref.watch(categoryProvider(kind));
    final shared = kind == Category.heldByOthers || kind == Category.heldForOthers;
    final coming = kind == Category.lent || kind == Category.groupsIn || kind == Category.heldByOthers;
    final rows = shared
        ? [
            for (final a in ref.watch(homeSharedProvider)?.accounts ?? const <SharedAccount>[])
              if (a.other != null && !a.loan && balanceOf(a.entries, kind == Category.heldByOthers ? a.me : a.other!) > 0)
                InfoRow(
                  icon: Icons.person_outline,
                  title: a.otherName ?? t.unnamed,
                  trailing: Amount(balanceOf(a.entries, kind == Category.heldByOthers ? a.me : a.other!)),
                  onTap: () => context.push('/shared/${a.id}'),
                ),
          ]
        : private
        ? [
            for (final d in ref.watch(setOffProvider).debts) if (d.debt.lent == (kind == Category.lent) && d.left > 0) DebtRow(d),
            for (final a in ref.watch(homeSharedProvider)?.accounts ?? const <SharedAccount>[])
              if (ref.watch(setOffProvider).loans[a.id] case final l? when (kind == Category.lent ? l.$1 : l.$2) > 0)
                InfoRow(
                  icon: Icons.group_outlined,
                  title: a.otherName ?? t.unnamed,
                  subtitle: t.labelShared,
                  trailing: Amount(kind == Category.lent ? l.$1 : l.$2),
                  onTap: () => context.push('/shared/${a.id}'),
                ),
          ]
        : [
            for (final g in ref.watch(groupListProvider).value ?? const <GroupDetail>[]) if (g.ledger.positions[g.user.id]!.confirmed.sign == (kind == Category.groupsIn ? 1 : -1)) GroupRow(g),
            for (final g in ref.watch(homeSharedProvider)?.groups ?? const <SharedGroup>[])
              if (g.myConfirmed.sign == (kind == Category.groupsIn ? 1 : -1))
                InfoRow(icon: Icons.groups_outlined, title: g.name, subtitle: t.labelShared, trailing: Amount(g.myConfirmed.abs()), onTap: () => context.push('/shared-groups/${g.id}')),
          ];
    return AppPage(
      title: categoryName(context, kind),
      subtitle: shared ? t.confirmedOnly : _withShared(ref, kind) ? t.localAndShared : t.onlyOnThisPhone,
      actions: const [HideButton()],
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(coming ? t.stillComing : t.stillGoing, style: context.text.bodySmall),
              Amount(total, tone: coming ? Tone.toYou : Tone.fromYou, style: context.text.displaySmall),
            ],
          ),
        ),
        if (count == 0) Soft(t.nothingOpen) else RowCard(rows),
        if (!shared) Soft(private ? t.onlyUnpaid : t.onePerGroup),
      ],
    );
  }
}
