import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/duplicate_sheet.dart';
import '../../app/people.dart';
import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../../core/database/private_database.dart';
import '../../core/money/group_ledger.dart';
import '../../core/money/paise.dart';
import '../debts/debt_screens.dart' show HistoryStep, MissingScreen;
import '../debts/debts_repository.dart' show versionContent;
import '../account/account.dart';
import '../home/home_screen.dart' show homeSharedProvider;
import '../mutual/mutual.dart' show sharedProvider;
import '../shared_ledger/shared_ledger.dart';
import '../shared_ledger/shared_ledger_screens.dart';
import 'groups_repository.dart';
import 'share_group.dart';
import '../reports/share_table.dart';
import '../../l10n/app_localizations.dart';
import '../reports/reports.dart';

String personName(BuildContext context, LocalPerson p) => p.isUser ? context.t.you : p.name;

/// "You paid Mum", "Mum paid you" or "Mum paid Ravi". Never "You pays".
String paidText(BuildContext context, LocalPerson from, LocalPerson to) => from.isUser
    ? context.t.youPaidName(to.name)
    : to.isUser
    ? context.t.namePaidYou(from.name)
    : context.t.namePaidName(from.name, to.name);

(String, Tone) standing(BuildContext context, int v) => v == 0
    ? (context.t.settled, Tone.neutral)
    : v > 0
    ? (context.t.toYou, Tone.toYou)
    : (context.t.fromYou, Tone.fromYou);

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, signedIn = ref.watch(signInProvider) != null && ref.watch(accountProvider).value?.email != null;
    final shared = ref.watch(homeSharedProvider);
    return AppPage(
      title: t.groups,
      back: false,
      actions: [const HideButton(), if (signedIn) IconButton(tooltip: t.refresh, icon: const Icon(Icons.refresh), onPressed: () => ref.invalidate(sharedProvider))],
      floating: FloatingActionButton.extended(heroTag: null, onPressed: () => context.push('/groups/new'), icon: const Icon(Icons.add), label: Text(t.newGroup)),
      children: [
        if (shared?.offline ?? false) Note(Tone.pending, Icons.cloud_off_outlined, t.notConnected, t.sharedOffline),
        Loaded(ref.watch(groupListProvider), (all) {
          final rows = <Widget>[
            for (final g in shared?.groups ?? const <SharedGroup>[]) SharedGroupRow(g),
            for (final g in all) GroupRow(g),
          ];
          return rows.isEmpty ? EmptyState(Icons.groups_outlined, t.groupsEmpty, t.groupsEmptyBody) : RowCard(rows);
        }),
        if (signedIn) OutlinedButton(onPressed: () => joinGroup(context), child: Text(t.joinGroup)),
        Soft(signedIn ? t.sharedOnHome : t.sharedLater),
      ],
    );
  }
}

class SharedGroupRow extends StatelessWidget {
  const SharedGroupRow(this.g, {super.key});
  final SharedGroup g;
  @override
  Widget build(BuildContext context) {
    final t = context.t, v = g.myConfirmed;
    final (words, tone) = standing(context, v);
    return InfoRow(
      initials: g.name,
      title: g.name,
      subtitle: g.waitingForMe > 0 ? t.waitingForYou(g.waitingForMe) : t.people2(g.members.where((m) => m.active).length),
      tags: [Tag(Icons.people_outline, t.labelShared)],
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [if (v != 0) Amount(v.abs(), tone: tone), Text(words, style: context.text.labelMedium!.copyWith(color: context.colors.textSoft))],
      ),
      onTap: () => context.push('/shared-groups/${g.id}'),
    );
  }
}

/// Shares a group kept on this phone and opens the shared one, or says why it couldn't be.
Future<void> shareAndOpen(BuildContext context, WidgetRef ref, GroupDetail g, Map<String, String> linked) async {
  final t = context.t, messenger = ScaffoldMessenger.of(context), router = GoRouter.of(context);
  final made = await shareGroup(ref, g, linked);
  if (made.refusal == null) {
    router.pushReplacement('/shared-groups/${made.scope}').ignore();
    return;
  }
  messenger.showSnackBar(SnackBar(content: Text(made.refusal == 'CANT_MOVE' ? t.cantMove : '${t.shareFailed} ${groupRefusalText(t, made.refusal!)}')));
}

class GroupRow extends StatelessWidget {
  const GroupRow(this.g, {super.key});
  final GroupDetail g;
  @override
  Widget build(BuildContext context) {
    final v = g.ledger.positions[g.user.id]!.confirmed;
    final (words, tone) = standing(context, v);
    return InfoRow(
      initials: g.group.name,
      title: g.group.name,
      subtitle: context.t.keptByYou(g.people.length),
      tags: [Tag.local(context)],
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [if (v != 0) Amount(v.abs(), tone: tone), Text(words, style: context.text.labelMedium!.copyWith(color: context.colors.textSoft))],
      ),
      onTap: () => context.push('/groups/local/${g.group.id}'),
    );
  }
}

class NewGroupScreen extends ConsumerStatefulWidget {
  const NewGroupScreen({super.key});
  @override
  ConsumerState<NewGroupScreen> createState() => _NewGroupState();
}

class _NewGroupState extends ConsumerState<NewGroupScreen> with SaveOnce {
  final id = newId(), name = TextEditingController(), person = TextEditingController(), people = <String>[];
  RuleRefused? personError;

  @override
  void dispose() {
    name.dispose();
    person.dispose();
    super.dispose();
  }

  bool _addPerson() {
    if (person.text.trim().isEmpty) return true;
    try {
      final n = checkText(person.text);
      if (people.any((p) => personKey(p) == personKey(n))) throw const RuleRefused(RuleCode.duplicateName);
      setState(() {
        people.add(n);
        person.clear();
        personError = null;
      });
      return true;
    } on RuleRefused catch (e) {
      setState(() => personError = e);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, linked = watchLinked(ref), saved = savedPeople(ref);
    final sharing = [for (final p in people) if (linked.containsKey(personKey(p))) p];
    return AppPage(
      title: t.newGroup,
      close: true,
      buttons: [
        FilledButton(
          onPressed: saving
              ? null
              : () async {
                  if (!_addPerson()) return;
                  if (people.isEmpty) return setState(() => personError = const RuleRefused(RuleCode.textRequired));
                  if (!await save(() => ref.read(groupsProvider).create(id, name.text, people)) || !context.mounted) return;
                  for (final p in people) {
                    await keepPerson(ref, p);
                  }
                  if (!context.mounted) return;
                  final linked = linkedPeople(ref.read(contactsProvider).value ?? const [], ref.read(homeSharedProvider));
                  final made = people.any((p) => linked.containsKey(personKey(p)));
                  final detail = made ? await ref.read(groupsProvider).watchOne(id).first : null;
                  if (!context.mounted) return;
                  final router = GoRouter.of(context);
                  router.pushReplacement('/groups/local/$id').ignore();
                  if (detail != null) await shareAndOpen(context, ref, detail, linked);
                },
          child: Text(t.create),
        ),
      ],
      children: [
        WordsField(name, t.groupName, error: errorFor(const {RuleCode.textRequired, RuleCode.textTooLong})),
        Heading(t.whoIsIn),
        RowCard([
          InfoRow(initials: t.you, title: t.you, subtitle: t.youKeepIt),
          for (final p in people)
            InfoRow(initials: p, title: p, trailing: IconButton(tooltip: t.removeName(p), icon: const Icon(Icons.close), onPressed: () => setState(() => people.remove(p)))),
        ]),
        if (saved.isNotEmpty) ...[
          Text(t.yourPeople, style: context.text.titleSmall),
          PeopleChips(
            names: saved,
            linked: linked.keys.toSet(),
            chosen: {for (final p in people) personKey(p)},
            onToggle: (n) => setState(() {
              final had = people.any((p) => personKey(p) == personKey(n));
              had ? people.removeWhere((p) => personKey(p) == personKey(n)) : people.add(n);
              personError = null;
            }),
          ),
        ],
        WordsField(person, t.personName, error: personError == null ? null : ruleText(context, ref, personError!)),
        OutlinedButton.icon(onPressed: _addPerson, icon: const Icon(Icons.person_add_alt), label: Text(t.addName)),
        if (sharing.isEmpty) ...[Note(Tone.neutral, Icons.phone_android, t.onlyMeLocal, t.onlyMeLocalBody), Soft(t.localStaysLocal)] else Note(Tone.neutral, Icons.link, t.linkedTag, t.willShare(sharing.join(', '))),
      ],
    );
  }
}

class GroupScreen extends ConsumerWidget {
  const GroupScreen(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(ref.watch(groupProvider(id)), (g) => g == null ? const MissingScreen() : _Group(g));
}

class _Group extends ConsumerWidget {
  const _Group(this.g);
  final GroupDetail g;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, now = ref.watch(clockProvider)(), id = g.group.id, mine = g.ledger.positions[g.user.id]!.confirmed;
    final (_, tone) = standing(context, mine);
    final everyone = g.ledger.positions.values.every((p) => p.confirmed == 0), deleted = g.group.deletedAt != null;
    final linked = watchLinked(ref), sharing = [for (final p in g.people) if (!p.isUser && linked.containsKey(personKey(p.name))) p.name];
    final rows = <(String, int, Widget)>[
      for (final e in g.expenses)
        (
          e.date,
          e.createdAt,
          InfoRow(
            icon: Icons.receipt_long_outlined,
            tone: Tone.confirmed,
            title: e.description,
            subtitle: [
              showWhen(e.date, e.time, now),
              t.paidSplit(personName(context, g.person(e.payerId)), g.shares[e.id]!.length),
              if (e.voidedAt != null) t.removed else if (e.version > 1) t.wasCorrected,
            ].join(', '),
            trailing: Amount(e.amount, struck: e.voidedAt != null),
            onTap: () => context.push('/groups/local/$id/expenses/${e.id}'),
          ),
        ),
      for (final p in g.payments)
        (
          p.date,
          p.createdAt,
          InfoRow(
            icon: Icons.payments_outlined,
            tone: Tone.confirmed,
            title: paidText(context, g.person(p.payerId), g.person(p.receiverId)),
            subtitle: [showWhen(p.date, p.time, now), if (p.voidedAt != null) t.removed].join(', '),
            trailing: Amount(p.amount, struck: p.voidedAt != null),
            onTap: p.voidedAt != null || deleted ? null : () => _payment(context, ref, p),
          ),
        ),
    ]..sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : b.$2.compareTo(a.$2));
    return AppPage(
      title: g.group.name,
      subtitle: deleted ? t.deletedOn(showDate(DateTime.fromMillisecondsSinceEpoch(g.group.deletedAt!), now)) : t.onlyOnThisPhone,
      actions: [
        const HideButton(),
        ShareButton(title: g.group.name, file: 'group', rows: () async => _groupRows(t, g)),
        if (!deleted) IconButton(tooltip: t.moreOptions, icon: const Icon(Icons.more_vert), onPressed: () => _menu(context, ref)),
      ],
      buttons: deleted
          ? [
              FilledButton(
                onPressed: () async {
                  await ref.read(groupsProvider).setDeleted(id, deleted: false);
                  if (context.mounted) context.say(t.broughtBack);
                },
                child: Text(t.bringBack),
              ),
              OutlinedButton(onPressed: () => _forever(context, ref), child: Text(t.deleteForever)),
            ]
          : [
              FilledButton(onPressed: () => context.push('/groups/local/$id/expenses/new'), child: Text(t.addExpense)),
              if (!everyone) OutlinedButton(onPressed: () => context.push('/groups/local/$id/settle'), child: Text(t.settleUp)),
            ],
      children: [
        if (!deleted && sharing.isNotEmpty)
          Note(Tone.pending, Icons.link, t.linkedNames(sharing.join(', ')), t.shareGroupBody, action: t.shareGroup, onAction: () async {
            if (!await askSheet(context, title: t.shareGroupAsk, body: t.shareGroupAskBody(sharing.join(', ')), yes: t.shareGroup) || !context.mounted) return;
            await shareAndOpen(context, ref, g, linked);
          }),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                deleted
                    ? t.notCounted
                    : everyone
                    ? t.everyoneSettled
                    : mine == 0
                    ? t.youAreSettled
                    : mine > 0
                    ? t.groupOwesYou
                    : t.youOweGroup,
                style: context.text.bodySmall,
              ),
              Amount(mine.abs(), tone: tone, style: context.text.displaySmall),
              Tags([Tag.local(context), Tag.mine(context), if (deleted) Tag(Icons.delete_outline, t.labelDeleted)]),
            ],
          ),
        ),
        if (!deleted && g.ledger.suggestions().isNotEmpty) ...[
          Heading(t.waysToSettle),
          Soft(t.suggestionNotPaid),
          RowCard([
            for (final s in g.ledger.suggestions())
              ListTile(
                title: Text(t.canPay(personName(context, g.person(s.from)), personName(context, g.person(s.to)))),
                trailing: Amount(s.amount),
                onTap: () => context.push('/groups/local/$id/settle'),
              ),
          ]),
        ],
        Heading(t.balances),
        RowCard([
          for (final p in g.people)
            () {
              final v = g.ledger.positions[p.id]!.confirmed;
              return InfoRow(
                initials: personName(context, p),
                title: personName(context, p),
                subtitle: v == 0
                    ? t.settled
                    : v > 0
                    ? t.getsBack
                    : t.owes,
                trailing: Amount(v.abs(), tone: v == 0 ? Tone.neutral : (v > 0 ? Tone.toYou : Tone.fromYou)),
              );
            }(),
        ]),
        Heading(t.history),
        if (rows.isEmpty) Soft(t.noExpenses) else RowCard([for (final r in rows) r.$3]),
        Soft(t.localNote),
      ],
    );
  }

  Future<void> _payment(BuildContext context, WidgetRef ref, LocalPayment p) async {
    final t = context.t;
    if (!await askSheet(context, title: t.removePaymentAsk, body: t.removePaymentBody, yes: t.remove, danger: true)) return;
    if (!context.mounted) return;
    final repo = ref.read(groupsProvider), group = g.group.id, say = context.undoSayer();
    await repo.removePayment(p.id, group);
    // A removed payment stays removed, so Undo records it again.
    say(t.justRemoved, () => repo.addPayment(newId(), group, payer: p.payerId, receiver: p.receiverId, amount: p.amount, date: p.date, time: p.time));
  }

  Future<void> _forever(BuildContext context, WidgetRef ref) async {
    final t = context.t;
    if (!await askSheet(context, title: t.foreverGroupAsk, body: t.foreverGroupBody, yes: t.deleteForever, no: t.keepIt, danger: true, extra: [Note(Tone.pending, Icons.info_outline, t.copiesRemain, t.copiesRemainBody)])) return;
    if (context.mounted) context.pop();
    await ref.read(groupsProvider).deleteForever(g.group.id);
  }

  Future<void> _menu(BuildContext context, WidgetRef ref) async {
    final t = context.t;
    final pick = await showSheet<String>(
      context,
      title: g.group.name,
      children: (c) => [
        RowCard([
          InfoRow(icon: Icons.person_add_alt, title: t.addPerson, subtitle: t.addPersonBody, onTap: () => Navigator.pop(c, 'person')),
          InfoRow(icon: Icons.delete_outline, title: t.delete, subtitle: t.deleteBody, onTap: () => Navigator.pop(c, 'delete')),
          InfoRow(icon: Icons.delete_forever_outlined, tone: Tone.error, title: t.deleteForever, subtitle: t.cantUndo, onTap: () => Navigator.pop(c, 'forever')),
        ]),
      ],
    );
    if (!context.mounted) return;
    switch (pick) {
      case 'person':
        await showSheet<void>(context, title: t.addPerson, children: (_) => [_AddPerson(g.group.id)]);
      case 'delete':
        if (!await askSheet(context, title: t.deleteGroupAsk, body: t.deleteGroupBody, yes: t.delete)) return;
        if (!context.mounted) return;
        final repo = ref.read(groupsProvider), group = g.group.id, say = context.undoSayer();
        await repo.setDeleted(group, deleted: true);
        say(t.justDeleted, () => repo.setDeleted(group, deleted: false));
        if (context.mounted) context.pop();
      case 'forever':
        await _forever(context, ref);
    }
  }
}

class _AddPerson extends ConsumerStatefulWidget {
  const _AddPerson(this.group);
  final String group;
  @override
  ConsumerState<_AddPerson> createState() => _AddPersonState();
}

class _AddPersonState extends ConsumerState<_AddPerson> with SaveOnce {
  final id = newId(), name = TextEditingController();
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (!await save(() => ref.read(groupsProvider).addPerson(id, widget.group, name.text))) return;
    await keepPerson(ref, name.text.trim());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.m,
    children: [
      PeopleChips(
        names: [
          for (final n in savedPeople(ref))
            if (!(ref.watch(groupProvider(widget.group)).value?.people.any((p) => personKey(p.name) == personKey(n)) ?? false)) n,
        ],
        linked: watchLinked(ref).keys.toSet(),
        chosen: const {},
        onToggle: (n) {
          name.text = n;
          _add();
        },
      ),
      WordsField(name, context.t.personName, error: refused == null ? null : ruleText(context, ref, refused!)),
      FilledButton(
        onPressed: _add,
        child: Text(context.t.addPerson),
      ),
    ],
  );
}

/// Chooses one person of the group.
class PersonField extends StatelessWidget {
  const PersonField({super.key, required this.label, required this.people, required this.value, required this.onPicked});
  final String label;
  final List<LocalPerson> people;
  final String value;
  final ValueChanged<String> onPicked;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [for (final p in people) DropdownMenuItem(value: p.id, child: Text(personName(context, p), overflow: TextOverflow.ellipsis))],
    onChanged: (v) => onPicked(v!),
  );
}

class ExpenseFormScreen extends ConsumerWidget {
  const ExpenseFormScreen(this.group, {super.key, this.editId});
  final String group;
  final String? editId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(ref.watch(groupProvider(group)), (g) {
    final old = g?.expenses.where((e) => e.id == editId && e.voidedAt == null).firstOrNull;
    return g == null || g.group.deletedAt != null || (editId != null && old == null) ? const MissingScreen() : _ExpenseForm(g, old);
  });
}

class _ExpenseForm extends ConsumerStatefulWidget {
  const _ExpenseForm(this.g, this.old);
  final GroupDetail g;
  final LocalExpense? old;
  @override
  ConsumerState<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<_ExpenseForm> with SaveOnce {
  late final old = widget.old;
  late final String id = old?.id ?? newId();
  late final bool keepHidden = old != null && ref.read(prefsProvider).hidden;
  late final amount = TextEditingController(text: old == null || keepHidden ? '' : plainRupees(old!.amount)), about = TextEditingController(text: old?.description);
  late String payer = old?.payerId ?? widget.g.user.id, date = old?.date ?? dayOf(ref.read(clockProvider)());
  late String? time = old == null ? clockOf(ref.read(clockProvider)()) : old!.time;
  late final Set<String> among = {...?(old == null ? null : widget.g.shares[old!.id]!.keys), if (old == null) for (final p in widget.g.people) p.id};

  @override
  void dispose() {
    amount.dispose();
    about.dispose();
    super.dispose();
  }

  int? get _typed {
    if (keepHidden && amount.text.trim().isEmpty) return old!.amount;
    try {
      return checkEntry(parseRupees(amount.text));
    } on RuleRefused {
      return null;
    }
  }

  Map<String, int>? _shares(int? total) {
    if (total == null) return null;
    try {
      return splitEqually(total, payer: payer, among: among, order: [for (final p in widget.g.people) p.id]);
    } on RuleRefused {
      return null;
    }
  }

  Future<void> _save() async {
    final g = widget.g, repo = ref.read(groupsProvider), group = g.group.id;
    final done = await save(() async {
      final paise = keepHidden && amount.text.trim().isEmpty ? old!.amount : checkEntry(parseRupees(amount.text));
      checkText(about.text);
      final input = ExpenseInput(payer: payer, amount: paise, among: among, date: date, description: about.text, time: time), s = splitEqually(paise, payer: payer, among: among, order: [for (final p in g.people) p.id]);
      if (old == null) {
        final names = {for (final p in g.people) if (p.id == payer || among.contains(p.id)) personKey(p.name)};
        if (!await confirmNotDuplicate(context, ref, people: names, amount: paise, date: date, except: id, isExpense: true)) throw const StayOnForm();
        await repo.addExpense(id, g.group.id, input);
      } else {
        if (!await _confirmChange(g.ledgerWith(without: id, plus: LedgerExpense(payer: payer, shares: s)))) throw const StayOnForm();
        await repo.correctExpense(id, g.group.id, old!.version, input);
      }
    });
    final entry = id;
    if (done && mounted && old == null) context.sayUndo(context.t.justSaved, () => repo.removeExpense(entry, group));
    if (done && mounted) context.pop();
  }

  Future<bool> _confirmChange(GroupLedger after) => askSheet(context, title: context.t.correctAsk, body: context.t.correctBody, yes: context.t.saveChange, no: context.t.goBack, extra: [BalanceChange(widget.g, after)]);

  @override
  Widget build(BuildContext context) {
    final t = context.t, g = widget.g, shares = _shares(_typed);
    return AppPage(
      title: old == null ? t.addExpense : t.correctExpense,
      subtitle: g.group.name,
      close: true,
      buttons: [FilledButton(onPressed: saving ? null : _save, child: Text(old == null ? t.addExpense : t.reviewChange))],
      children: [
        AmountField(amount, autofocus: old == null, error: amountError, helper: keepHidden ? t.amountKeep : t.upTo(formatRupees(maxEntry)), onChanged: (_) => setState(() {})),
        WordsField(about, t.whatFor, error: errorFor(const {RuleCode.textRequired, RuleCode.textTooLong})),
        PersonField(label: t.whoPaid, people: g.people, value: payer, onPicked: (v) => setState(() => payer = v)),
        DayTimeRow(
          DayField(label: t.date, day: date, compact: true, onPicked: (d) => setState(() => date = d), error: errorFor(const {RuleCode.futureDate})),
          TimeField(time: time, compact: true, onPicked: (v) => setState(() => time = v)),
        ),
        Heading(t.splitBetween),
        RowCard([
          for (final p in g.people)
            CheckboxListTile(
              value: among.contains(p.id),
              onChanged: (v) => setState(() => v! ? among.add(p.id) : among.remove(p.id)),
              title: Text(personName(context, p), style: context.text.titleSmall),
              subtitle: !among.contains(p.id)
                  ? Text(t.notIncluded)
                  : shares == null
                  ? null
                  // Follows what is being typed, so it stays visible unless the amount itself is hidden.
                  : (keepHidden && amount.text.trim().isEmpty ? Amount(shares[p.id]!, style: context.text.bodyMedium) : Text(formatRupees(shares[p.id]!))),
              controlAffinity: ListTileControlAffinity.leading,
            ),
        ]),
        if (errorFor(const {RuleCode.notAMember, RuleCode.outdated, RuleCode.notFound, RuleCode.reusedId}) case final String e) Note(Tone.error, Icons.error_outline, t.notSaved, e),
        Soft(t.leftoverNote),
      ],
    );
  }
}

/// Everyone's balance before and after a change (BR-25).
class BalanceChange extends StatelessWidget {
  const BalanceChange(this.g, this.after, {super.key});
  final GroupDetail g;
  final GroupLedger after;
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String word(int v) => v == 0
        ? t.settled
        : v > 0
        ? t.getsBack
        : t.owes;
    return RowCard([
      for (final p in g.people)
        () {
          final a = g.ledger.positions[p.id]!.confirmed, b = after.positions[p.id]!.confirmed;
          return MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.all(Space.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(personName(context, p), style: context.text.titleSmall),
                  Wrap(spacing: 6, children: [Text('${t.now}: ${word(a)}'), if (a != 0) Amount(a.abs(), style: context.text.bodyMedium)]),
                  Wrap(spacing: 6, children: [Text('${t.after}: ${word(b)}'), if (b != 0) Amount(b.abs(), style: context.text.bodyMedium)]),
                ],
              ),
            ),
          );
        }(),
    ]);
  }
}

class ExpenseScreen extends ConsumerWidget {
  const ExpenseScreen(this.group, this.id, {super.key});
  final String group, id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(ref.watch(groupProvider(group)), (g) {
    final e = g?.expenses.where((e) => e.id == id).firstOrNull;
    if (g == null || e == null) return const MissingScreen();
    final t = context.t, now = ref.watch(clockProvider)(), live = e.voidedAt == null && g.group.deletedAt == null, payer = g.person(e.payerId);
    return AppPage(
      title: e.description,
      subtitle: g.group.name,
      actions: const [HideButton()],
      buttons: !live
          ? const []
          : [
              FilledButton(onPressed: () => context.push('/groups/local/$group/expenses/new?edit=$id'), child: Text(t.correct)),
              OutlinedButton(
                onPressed: () async {
                  if (!await askSheet(context, title: t.removeExpenseAsk, body: t.removeExpenseBody, yes: t.remove, danger: true, extra: [BalanceChange(g, g.ledgerWith(without: id))])) return;
                  if (!context.mounted) return;
                  final repo = ref.read(groupsProvider), gone = g.expenses.firstWhere((e) => e.id == id), among = g.shares[id]!.keys.toSet(), say = context.undoSayer();
                  await repo.removeExpense(id, group);
                  // A removed bill stays removed, so Undo records it again.
                  say(t.justRemoved, () => repo.addExpense(newId(), group, ExpenseInput(payer: gone.payerId, amount: gone.amount, among: among, date: gone.date, description: gone.description, time: gone.time)));
                },
                child: Text(t.remove),
              ),
            ],
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(payer.isUser ? t.youPaidThis : t.namePaidThis(payer.name), style: context.text.bodySmall),
              Amount(e.amount, style: context.text.displaySmall, struck: !live),
              Text(showWhen(e.date, e.time, now)),
              Tags([Tag.local(context), Tag.mine(context), if (e.voidedAt != null) Tag(Icons.remove_circle_outline, t.removed), if (e.version > 1) Tag(Icons.edit_note, t.corrected)]),
            ],
          ),
        ),
        Heading(t.shares),
        RowCard([for (final p in g.people) if (g.shares[id]![p.id] case final int s) InfoRow(initials: personName(context, p), title: personName(context, p), trailing: Amount(s))]),
        Heading(t.history),
        RowCard([
          for (final v in g.versions.where((v) => v.recordId == id))
            HistoryStep(
              title: v.action == 'removed' ? t.stepRemoved : t.stepEdited,
              detail: '${showDate(DateTime.fromMillisecondsSinceEpoch(v.changedAt), now)}. ${t.before([versionContent(v)['description'], personName(context, g.person(versionContent(v)['payer']! as String)), t.people2((versionContent(v)['among']! as List).length)].join(', '))}',
              amount: versionContent(v)['amount'] as int?,
              struck: true,
            ),
          HistoryStep(title: t.stepAdded, detail: showDate(DateTime.fromMillisecondsSinceEpoch(e.createdAt), now)),
        ]),
        Soft(t.localNote),
      ],
    );
  });
}

class SuggestionsScreen extends ConsumerWidget {
  const SuggestionsScreen(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(ref.watch(groupProvider(id)), (g) {
    if (g == null || g.group.deletedAt != null) return const MissingScreen();
    final t = context.t, all = g.ledger.suggestions();
    return AppPage(
      title: t.settleUp,
      subtitle: g.group.name,
      actions: const [HideButton()],
      buttons: [if (all.isNotEmpty) OutlinedButton(onPressed: () => context.push('/groups/local/$id/payments/new'), child: Text(t.recordOther))],
      children: all.isEmpty
          ? [EmptyState(Icons.task_alt, t.everyoneSettled, t.nothingToSettle)]
          : [
              Text(t.settleIntro),
              Text(t.nothingPaid, style: context.text.titleSmall),
              RowCard([
                for (final s in all)
                  InfoRow(
                    icon: Icons.payments_outlined,
                    title: _pays(context, g.person(s.from), g.person(s.to)),
                    trailing: Amount(s.amount),
                    onTap: () => context.push('/groups/local/$id/payments/new?from=${s.from}&to=${s.to}'),
                  ),
              ]),
              Soft(t.settleNote),
            ],
    );
  });

  static String _pays(BuildContext c, LocalPerson a, LocalPerson b) => a.isUser
      ? c.t.youPay(b.name)
      : b.isUser
      ? c.t.paysYou(a.name)
      : c.t.paysName(a.name, b.name);
}

class PaymentFormScreen extends ConsumerWidget {
  const PaymentFormScreen(this.group, {super.key, this.from, this.to});
  final String group;
  final String? from, to;
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Loaded(ref.watch(groupProvider(group)), (g) => g == null || g.group.deletedAt != null ? const MissingScreen() : _PaymentForm(g, from, to));
}

class _PaymentForm extends ConsumerStatefulWidget {
  const _PaymentForm(this.g, this.from, this.to);
  final GroupDetail g;
  final String? from, to;
  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> with SaveOnce {
  final id = newId();
  late final first = widget.g.ledger.suggestions().firstOrNull;
  late String payer = _known(widget.from) ?? first?.from ?? widget.g.people.last.id, receiver = _known(widget.to) ?? first?.to ?? widget.g.user.id;

  /// Hidden amounts are never filled in (FR-06).
  late final amount = TextEditingController(text: ref.read(prefsProvider).hidden || _most == 0 ? '' : plainRupees(_most));
  late String date = dayOf(ref.read(clockProvider)());
  late String time = clockOf(ref.read(clockProvider)());
  int get _most => widget.g.ledger.available(payer, receiver);
  String? _known(String? id) => widget.g.people.any((p) => p.id == id) ? id : null;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, g = widget.g;
    return AppPage(
      title: t.recordPayment,
      subtitle: g.group.name,
      close: true,
      buttons: [
        FilledButton(
          onPressed: saving
              ? null
              : () async {
                  final done = await save(() async {
                    final paise = checkEntry(parseRupees(amount.text));
                    if (paise > _most) throw RuleRefused(RuleCode.moreThanOwed, limit: _most);
                    final names = {personKey(g.person(payer).name), personKey(g.person(receiver).name)};
                    if (!await confirmNotDuplicate(context, ref, people: names, amount: paise, date: date, except: id, isPayment: true)) throw const StayOnForm();
                    await ref.read(groupsProvider).addPayment(id, g.group.id, payer: payer, receiver: receiver, amount: paise, date: date, time: time);
                  });
                  if (done && context.mounted) {
                    final repo = ref.read(groupsProvider), entry = id, group = g.group.id;
                    context.sayUndo(t.justSaved, () => repo.removePayment(entry, group));
                    context.pop();
                  }
                },
          child: Text(t.savePayment),
        ),
      ],
      children: [
        Note(Tone.neutral, Icons.info_outline, t.doesntSend, t.doesntSendBody),
        PersonField(label: t.whoPaid, people: g.people, value: payer, onPicked: (v) => setState(() => payer = v)),
        PersonField(label: t.whoReceived, people: g.people, value: receiver, onPicked: (v) => setState(() => receiver = v)),
        AmountField(
          amount,
          error: amountError ?? errorFor(const {RuleCode.samePerson}),
          helper: payer == receiver
              ? t.errSamePerson
              : _most == 0
              ? t.errNothingOwed
              : t.mostFits(moneyText(ref, _most)),
        ),
        DayTimeRow(
          DayField(label: t.date, day: date, compact: true, onPicked: (d) => setState(() => date = d), error: errorFor(const {RuleCode.futureDate})),
          TimeField(time: time, compact: true, onPicked: (v) => setState(() => time = v)),
        ),
        Soft(t.countsAtOnce),
      ],
    );
  }
}

/// A phone group's bills and payments as a table.
List<List<String>> _groupRows(AppLocalizations t, GroupDetail g) {
  String name(String id) {
    final p = g.people.firstWhere((p) => p.id == id);
    return p.isUser ? t.you : p.name;
  }

  return [
    [t.csvDate, t.kind, t.csvPaidBy, t.csvPaidTo, t.csvAmount, t.csvYourShare, t.csvNote],
    for (final e in g.expenses)
      if (e.voidedAt == null) [e.date, t.expense, name(e.payerId), '', csvAmount(e.amount), csvAmount(g.shares[e.id]?[g.user.id] ?? 0), e.description],
    for (final p in g.payments)
      if (p.voidedAt == null) [p.date, t.aPayment, name(p.payerId), name(p.receiverId), csvAmount(p.amount), '', ''],
    ...settleRows(t, [for (final s in g.ledger.suggestions()) (group: null, from: name(s.from), to: name(s.to), paise: s.amount)]),
  ];
}
