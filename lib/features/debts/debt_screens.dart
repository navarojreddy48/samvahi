import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/duplicate_sheet.dart';
import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../../core/database/private_database.dart';
import '../../core/money/paise.dart';
import '../account/account.dart';
import '../groups/groups_repository.dart';
import '../home/home_screen.dart' show homeSharedProvider, setOffProvider, settledDebtsProvider;
import '../mutual/mutual.dart';
import '../mutual/mutual_screens.dart';
import 'debts_repository.dart';
import '../reports/share_table.dart';
import '../../l10n/app_localizations.dart';
import '../reports/reports.dart';

String debtSubtitle(BuildContext context, DebtSummary d, DateTime now) {
  final t = context.t, what = d.debt.lent ? t.youLent : t.youBorrowed;
  if (d.left == 0) return '$what. ${d.setOff > 0 ? t.setOffDone : t.paidBackFully}';
  final due = d.debt.dueDate;
  if (due == null) return what;
  return '$what. ${due.compareTo(dayOf(now)) < 0 ? t.wasDue(showDay(due, now)) : t.dueOn(showDay(due, now))}';
}

class DebtRow extends ConsumerWidget {
  const DebtRow(this.d, {super.key, this.byDate = false});
  final DebtSummary d;

  /// On a person's own page the name is already at the top, so the date leads.
  final bool byDate;
  @override
  Widget build(BuildContext context, WidgetRef ref) => InfoRow(
    initials: byDate ? null : d.debt.person,
    icon: byDate ? Icons.swap_horiz : null,
    title: byDate ? showWhen(d.debt.date, d.debt.time, ref.watch(clockProvider)()) : d.debt.person,
    subtitle: debtSubtitle(context, d, ref.watch(clockProvider)()),
    trailing: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Amount(d.left, tone: d.left == 0 ? Tone.neutral : (d.debt.lent ? Tone.toYou : Tone.fromYou)),
        if (d.left > 0) Text(d.debt.lent ? context.t.toYou : context.t.fromYou, style: context.text.labelMedium!.copyWith(color: context.colors.textSoft)),
      ],
    ),
    onTap: () => context.push('/people/debts/${d.debt.id}'),
  );
}

class _PersonRow extends StatelessWidget {
  const _PersonRow(this.p);
  final Person p;
  @override
  Widget build(BuildContext context) {
    final t = context.t, net = p.owesYou - p.youOwe;
    return InfoRow(
      initials: p.name,
      title: p.name,
      subtitle: t.entryCount(p.entries.length),
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Amount(net.abs(), tone: net == 0 ? Tone.neutral : (net > 0 ? Tone.toYou : Tone.fromYou)),
          if (net != 0) Text(net > 0 ? t.toYou : t.fromYou, style: context.text.labelMedium!.copyWith(color: context.colors.textSoft)),
        ],
      ),
      onTap: () => context.push(Uri(path: '/people/person', queryParameters: {'key': p.key}).toString()),
    );
  }
}

class PeopleScreen extends ConsumerWidget {
  const PeopleScreen({super.key, required this.floating});
  final Widget floating;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, gone = (ref.watch(deletedDebtsProvider).value?.length ?? 0) + (ref.watch(deletedGroupsProvider).value?.length ?? 0);
    final deleted = gone == 0 ? const <Widget>[] : [
      RowCard([InfoRow(icon: Icons.delete_outline, title: t.deletedEntries, subtitle: t.canBringBack(gone), onTap: () => context.push('/people/deleted'))]),
    ];
    return AppPage(
      title: t.people,
      back: false,
      actions: [const HideButton(), IconButton(tooltip: t.addPerson, icon: const Icon(Icons.person_add_alt_1_outlined), onPressed: () => addPersonSheet(context))],
      floating: floating,
      children: [
        Loaded(ref.watch(settledDebtsProvider), (debts) => Loaded(ref.watch(contactsProvider), (saved) {
          final accounts = ref.watch(homeSharedProvider)?.accounts ?? const <SharedAccount>[];
          final people = peopleFrom(saved, debts, accounts), taken = {for (final p in people) p.account?.id};
          final others = [for (final a in accounts) if (a.loan && a.other != null && !taken.contains(a.id)) a];
          if (people.isEmpty && others.isEmpty) return EmptyState(Icons.people_outline, t.peopleEmpty, t.peopleEmptyBody);
          return _PeopleList(people, others);
        })),
        ...deleted,
      ],
    );
  }
}

/// The people, with a search box, an order and a switch for those who are settled. The last two are remembered.
class _PeopleList extends ConsumerStatefulWidget {
  const _PeopleList(this.people, this.others);
  final List<Person> people;
  final List<SharedAccount> others;
  @override
  ConsumerState<_PeopleList> createState() => _PeopleListState();
}

class _PeopleListState extends ConsumerState<_PeopleList> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  /// Settled means there were entries and nothing is left either way. Someone just added has none, so stays in sight.
  static bool _settled(Person p) => p.owesYou == p.youOwe && (p.entries.isNotEmpty || (p.account?.entries.isNotEmpty ?? false));

  @override
  Widget build(BuildContext context) {
    final t = context.t, prefs = ref.watch(prefsProvider), sort = prefs.peopleSort, hide = prefs.hideSettled;
    final query = personKey(search.text);
    bool matches(String name) => query.isEmpty || personKey(name).contains(query);
    // Searching finds settled people too.
    final shown = [for (final p in widget.people) if (matches(p.name) && !(hide && query.isEmpty && _settled(p))) p];
    final hidden = hide && query.isEmpty ? widget.people.where(_settled).length : 0;
    if (sort == 'name') shown.sort((a, b) => a.key.compareTo(b.key));
    if (sort == 'amount') shown.sort((a, b) => (b.owesYou + b.youOwe).compareTo(a.owesYou + a.youOwe));
    final others = [for (final a in widget.others) if (matches(a.otherName ?? t.unnamed)) a];
    final controls = widget.people.length + widget.others.length > 1 || hide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        if (controls) ...[
          TextField(controller: search, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: t.searchPeople, prefixIcon: const Icon(Icons.search))),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final MapEntry(:key, :value) in {'open': t.sortOpen, 'name': t.sortName, 'amount': t.sortAmount}.entries)
                ChoiceChip(label: Text(value), selected: sort == key, onSelected: (_) => ref.read(prefsProvider.notifier).set('peopleSort', key)),
              FilterChip(label: Text(t.hideSettled), selected: hide, onSelected: (v) => ref.read(prefsProvider.notifier).set('hideSettled', v)),
            ],
          ),
        ],
        if (shown.isNotEmpty) ...[RowCard([for (final p in shown) _PersonRow(p)]), Soft(t.peopleNote)],
        if (hidden > 0) Soft(t.settledHidden(hidden)),
        if (others.isNotEmpty) ...[
          Heading(t.linkedInApp),
          RowCard([for (final a in others) InfoRow(icon: Icons.group_outlined, title: a.otherName ?? t.unnamed, subtitle: t.sharedLoans, onTap: () => context.push('/shared/${a.id}'))]),
        ],
        if (query.isNotEmpty && shown.isEmpty && others.isEmpty) Soft(t.noPersonMatch),
      ],
    );
  }
}

Future<void> _rename(BuildContext context, Person p) async {
  final renamed = await showSheet<String>(context, title: context.t.renamePerson, children: (_) => [_Rename(p)]);
  if (renamed != null && context.mounted) context.pushReplacement(Uri(path: '/people/person', queryParameters: {'key': personKey(renamed)}).toString());
}

class _Rename extends ConsumerStatefulWidget {
  const _Rename(this.person);
  final Person person;
  @override
  ConsumerState<_Rename> createState() => _RenameState();
}

class _RenameState extends ConsumerState<_Rename> with SaveOnce {
  late final name = TextEditingController(text: widget.person.name);

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (await save(() => ref.read(debtsProvider).renamePerson(widget.person.key, name.text)) && mounted) Navigator.pop(context, name.text.trim());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.m,
    children: [
      WordsField(name, context.t.personName, error: errorFor(const {RuleCode.textRequired, RuleCode.textTooLong, RuleCode.duplicateName})),
      FilledButton(onPressed: saving ? null : _save, child: Text(context.t.save)),
    ],
  );
}

Future<void> addPersonSheet(BuildContext context) => showSheet<void>(context, title: context.t.addPerson, children: (_) => [const _NewPerson()]);

class _NewPerson extends ConsumerStatefulWidget {
  const _NewPerson();
  @override
  ConsumerState<_NewPerson> createState() => _NewPersonState();
}

class _NewPersonState extends ConsumerState<_NewPerson> with SaveOnce {
  final id = newId(), name = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (await save(() => ref.read(debtsProvider).addContact(id, name.text)) && mounted) Navigator.pop(context);
  }

  /// Their code gives their name, so there is nothing to type.
  Future<void> _enterCode() async {
    var done = false;
    await showDialog<void>(
      context: context,
      builder: (_) => LinkCodeDialog(
        linked: (scope, theirs) async {
          final saved = await ref.read(contactsProvider.future);
          // Another linked person may already have this name.
          var called = theirs;
          for (var n = 2; saved.any((c) => c.link != null && personKey(c.name) == personKey(called)); n++) {
            called = '$theirs ($n)';
          }
          await ref.read(debtsProvider).setLink(newId(), called, scope);
          done = true;
        },
      ),
    );
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.m,
    children: [
      WordsField(name, context.t.personName, error: errorFor(const {RuleCode.textRequired, RuleCode.textTooLong, RuleCode.duplicateName})),
      FilledButton(onPressed: saving ? null : _save, child: Text(context.t.save)),
      if (ref.watch(homeSharedProvider) != null) ...[
        Text(context.t.addWithCode, style: context.text.titleSmall),
        OutlinedButton(onPressed: _enterCode, child: Text(context.t.linkEnterCode)),
        OutlinedButton(onPressed: () => inviteWithCode(context, ref.read(sharedProvider.notifier), loan: true), child: Text(context.t.linkGiveCode)),
      ],
    ],
  );
}

/// One person: what each side owes, and every entry with them.
class PersonScreen extends ConsumerWidget {
  const PersonScreen(this.personId, {super.key});
  final String personId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(ref.watch(settledDebtsProvider), (debts) => Loaded(ref.watch(contactsProvider), (saved) {
    final accounts = ref.watch(homeSharedProvider)?.accounts ?? const <SharedAccount>[];
    final t = context.t, p = peopleFrom(saved, debts, accounts).where((p) => p.key == personId).firstOrNull;
    if (p == null) return const MissingScreen();
    final history = _historyOf(p, ref.watch(repaymentsProvider).value ?? const []);
    final net = p.owesYou - p.youOwe;
    return AppPage(
      title: p.name,
      actions: [
        const HideButton(),
        IconButton(tooltip: t.renamePerson, icon: const Icon(Icons.edit_outlined), onPressed: () => _rename(context, p)),
        ShareButton(title: p.name, file: 'person', rows: () async => _statement(t, p, history)),
        if (p.account != null) IconButton(tooltip: t.unlinkPerson, icon: const Icon(Icons.link_off), onPressed: () => _unlink(context, ref, p)),
      ],
      buttons: [FilledButton(onPressed: () => context.push(Uri(path: '/people/debts/new', queryParameters: {'person': p.name}).toString()), child: Text(t.addForPerson))],
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(net == 0 ? t.nothingEitherWay : (net > 0 ? t.overallOwesYou(p.name) : t.overallYouOwe(p.name)), style: context.text.bodySmall),
              Amount(net.abs(), tone: net == 0 ? Tone.neutral : (net > 0 ? Tone.toYou : Tone.fromYou), style: context.text.displaySmall),
              KeyLine(Tone.toYou, t.stillToCome, p.owesYou),
              KeyLine(Tone.fromYou, t.stillToPay, p.youOwe),
              Tags([Tag.private(context), if (p.account?.other != null) Tag(Icons.group_outlined, t.labelShared)]),
            ],
          ),
        ),
        if (p.grossLent > 0 && p.grossBorrowed > 0) Soft(t.setOffNote),
        _Link(p, accounts),
        if (p.account case final SharedAccount a when a.other != null) LinkedEntries(a),
        if (history.isNotEmpty) ...[Heading(t.history), RowCard([for (final m in history) _MoneyRow(m)])],
        if (p.entries.isEmpty && p.contactId != null && p.account == null)
          OutlinedButton(
            onPressed: () async {
              final repo = ref.read(debtsProvider);
              context.pop();
              await repo.removeContact(p.contactId!);
            },
            child: Text(t.removePerson),
          ),
      ],
    );
  }));
}

/// Money that moved one way or the other with a person, as it was recorded.
typedef _Money = ({bool sent, int paise, String date, String? time, int at, String note, String debtId, String? due});

/// Entries and repayments together, newest first.
List<_Money> _historyOf(Person p, List<PrivateRepayment> repayments) {
  final entries = {for (final d in p.entries) d.debt.id: d};
  String order(_Money m) => '${m.date} ${m.time ?? ''} ${m.at}';
  return [
    for (final d in p.entries)
      (sent: d.debt.lent, paise: d.debt.amount, date: d.debt.date, time: d.debt.time, at: d.debt.createdAt, note: d.debt.note, debtId: d.debt.id, due: d.left > 0 ? d.debt.dueDate : null),
    for (final r in repayments)
      if (entries[r.debtId] case final DebtSummary d) (sent: !d.debt.lent, paise: r.amount, date: r.date, time: r.time, at: r.createdAt, note: '', debtId: r.debtId, due: null),
  ]..sort((a, b) => order(b).compareTo(order(a)));
}

class _MoneyRow extends ConsumerWidget {
  const _MoneyRow(this.m);
  final _Money m;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, now = ref.watch(clockProvider)(), what = m.sent ? t.iSent : t.iReceived;
    return InfoRow(
      icon: m.sent ? Icons.north_east : Icons.south_west,
      title: showWhen(m.date, m.time, now),
      subtitle: m.due == null ? what : '$what. ${m.due!.compareTo(dayOf(now)) < 0 ? t.wasDue(showDay(m.due!, now)) : t.dueOn(showDay(m.due!, now))}',
      trailing: Amount(m.paise, tone: m.sent ? Tone.toYou : Tone.fromYou),
      onTap: () => context.push('/people/debts/${m.debtId}'),
    );
  }
}

Future<void> _unlink(BuildContext context, WidgetRef ref, Person p) async {
  final t = context.t, a = p.account!;
  final pick = await showSheet<String>(
    context,
    title: t.unlinkAsk(p.name),
    children: (c) => [
      Soft(t.unlinkBody),
      RowCard([
        InfoRow(icon: Icons.link_off, title: t.unlinkPerson, onTap: () => Navigator.pop(c, 'unlink')),
        if (a.other != null) InfoRow(icon: Icons.block, title: t.blockOrDisconnect, onTap: () => Navigator.pop(c, 'more')),
      ]),
    ],
  );
  if (!context.mounted) return;
  if (pick == 'unlink') await ref.read(debtsProvider).setLink(newId(), p.name, null);
  if (pick == 'more' && context.mounted) await context.push('/shared/${a.id}');
}

/// Connecting a person to their own use of the app. Only development and release builds with a server can.
class _Link extends ConsumerWidget {
  const _Link(this.p, this.accounts);
  final Person p;
  final List<SharedAccount> accounts;

  Future<void> _set(WidgetRef ref, String? link) => ref.read(debtsProvider).setLink(newId(), p.name, link);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(signInProvider) == null) return const SizedBox.shrink();
    final t = context.t, a = p.account, ready = ref.watch(homeSharedProvider) != null;
    if (a == null) {
      return RowCard([
        InfoRow(
          icon: Icons.link,
          title: t.linkPerson(p.name),
          subtitle: t.linkBody,
          onTap: () => ready ? _choose(context, ref) : context.push('/settings/account'),
        ),
      ]);
    }
    if (a.other == null) {
      final notifier = ref.read(sharedProvider.notifier);
      final asking = [for (final i in a.invitations) if (i.state == 'redeemed') i], open = a.invitations.where((i) => i.state == 'open').firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s,
        children: [
          for (final i in asking) JoinApproval(i),
          if (asking.isEmpty && open != null) Note(Tone.pending, Icons.schedule, t.linkWaiting, t.linkCodeBody),
          if (asking.isEmpty) OutlinedButton(onPressed: () => inviteWithCode(context, notifier, loan: true, made: (scope) => _set(ref, scope)), child: Text(t.linkNewCode)),
        ],
      );
    }
    return const SizedBox.shrink(); // Linked: the entries are on the page itself.
  }

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final t = context.t, linked = {for (final c in ref.read(contactsProvider).value ?? const []) c.link};
    final free = [for (final a in accounts) if (a.loan && a.other != null && !a.closed && !linked.contains(a.id)) a];
    final pick = await showSheet<String>(
      context,
      title: t.linkPerson(p.name),
      children: (c) => [
        RowCard([
          for (final a in free) InfoRow(icon: Icons.group_outlined, title: t.linkThisIs(a.otherName ?? t.unnamed), onTap: () => Navigator.pop(c, a.id)),
          InfoRow(icon: Icons.qr_code_2_outlined, title: t.linkGiveCode, onTap: () => Navigator.pop(c, 'give')),
          InfoRow(icon: Icons.keyboard_outlined, title: t.linkEnterCode, onTap: () => Navigator.pop(c, 'enter')),
        ]),
      ],
    );
    if (pick == null || !context.mounted) return;
    if (pick == 'give') return inviteWithCode(context, ref.read(sharedProvider.notifier), loan: true, made: (scope) => _set(ref, scope));
    if (pick == 'enter') return showDialog<void>(context: context, builder: (_) => LinkCodeDialog(linked: (scope, _) => _set(ref, scope)));
    await _set(ref, pick);
  }
}

class DebtFormScreen extends ConsumerWidget {
  const DebtFormScreen({super.key, this.editId, this.person});
  final String? editId, person;
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      editId == null ? _DebtForm(null, person: person) : Loaded(ref.watch(debtProvider(editId!)), (d) => d == null ? const MissingScreen() : _DebtForm(d));
}

/// Shown when a link points to something that was deleted for good.
class MissingScreen extends StatelessWidget {
  const MissingScreen({super.key});
  @override
  Widget build(BuildContext context) => AppPage(title: context.t.notHere, children: [EmptyState(Icons.search_off, context.t.notHere, context.t.notHereBody)]);
}

class _DebtForm extends ConsumerStatefulWidget {
  const _DebtForm(this.old, {this.person});
  final DebtDetail? old;
  final String? person;
  @override
  ConsumerState<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends ConsumerState<_DebtForm> with SaveOnce {
  late final PrivateDebt? old = widget.old?.summary.debt;
  late final String id = old?.id ?? newId();
  late final int version = old?.version ?? 0;
  late final bool keepHidden = old != null && ref.read(prefsProvider).hidden;
  late bool lent = old?.lent ?? true;
  late final amount = TextEditingController(text: old == null || keepHidden ? '' : plainRupees(old!.amount));
  late final who = TextEditingController(text: old?.person ?? widget.person), note = TextEditingController(text: old?.note);
  late String date = old?.date ?? dayOf(ref.read(clockProvider)());
  late String? due = old?.dueDate;
  late String? time = old == null ? clockOf(ref.read(clockProvider)()) : old!.time;

  /// The linked account a new entry for this name goes to, if there is one that can take it.
  SharedAccount? _linked(Iterable<Contact> saved, Iterable<SharedAccount> accounts, String name) {
    if (old != null) return null;
    final link = saved.where((c) => personKey(c.name) == personKey(name)).firstOrNull?.link;
    return accounts.where((a) => a.loan && a.id == link && a.other != null && !a.closed).firstOrNull;
  }

  @override
  void dispose() {
    for (final c in [amount, who, note]) {
      c.dispose();
    }
    super.dispose();
  }

  String? sent;
  Future<void> Function()? undo;

  Future<void> _save() async {
    final done = await save(() async {
      final paise = keepHidden && amount.text.trim().isEmpty ? old!.amount : checkEntry(parseRupees(amount.text));
      final account = _linked(ref.read(contactsProvider).value ?? const [], ref.read(homeSharedProvider)?.accounts ?? const [], who.text);
      if (account != null) {
        // Sent to them to approve. It is not also kept as a private entry, so it can't be counted twice.
        checkDates(date, now: ref.read(clockProvider)());
        final words = checkText(note.text, max: 200, required: false);
        final move = moneyMoved(account, ref.read(setOffProvider).loans[account.id] ?? (0, 0), sent: lent, paise: paise);
        final refusal = await ref.read(sharedProvider.notifier).propose(account.id, owner: move.owner, kind: move.kind, paise: paise, date: date, note: words.isEmpty ? null : words, time: time);
        if (refusal != null) {
          if (mounted) context.say(refusalText(context.t, refusal));
          throw const StayOnForm();
        }
        sent = account.id;
        return;
      }
      final input = DebtInput(lent: lent, person: who.text, amount: paise, date: date, dueDate: due, note: note.text, time: time);
      final repo = ref.read(debtsProvider);
      checkText(input.person);
      checkDates(date, now: ref.read(clockProvider)(), due: due);
      final same = old != null && old!.amount == paise && old!.date == date && personKey(old!.person) == personKey(who.text);
      if (!same && !await confirmNotDuplicate(context, ref, people: {personKey(who.text)}, amount: paise, date: date, except: id)) throw const StayOnForm();
      await (old == null ? repo.add(id, input) : repo.edit(id, version, input));
      if (old == null) {
        final entry = id; // The repository, not this form, does the undoing: the form is gone by then.
        undo = () => repo.setDeleted(entry, deleted: true);
      }
      // A new name joins the saved people, so it can be picked the next time.
      final name = who.text.trim();
      if (!(ref.read(contactsProvider).value ?? const []).any((c) => personKey(c.name) == personKey(name))) await repo.setLink(newId(), name, null); // Saves the person only.
    });
    if (done && mounted && undo != null) context.sayUndo(context.t.justSaved, undo!);
    if (done && mounted) old == null ? context.pushReplacement(sent == null ? '/people/debts/$id' : Uri(path: '/people/person', queryParameters: {'key': personKey(who.text)}).toString()) : context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    // Kept alive while the form is open, so that saving can send.
    final shared = old == null ? ref.watch(homeSharedProvider) : null;
    final saved = ref.watch(contactsProvider).value ?? const <Contact>[];
    return ValueListenableBuilder(valueListenable: who, builder: (context, typed, _) {
    final account = _linked(saved, shared?.accounts ?? const [], typed.text), them = account?.otherName ?? t.unnamed;
    return AppPage(
      title: old == null ? t.lentOrBorrowed : t.editEntry,
      subtitle: account == null ? t.nobodyTold : t.willAsk(them),
      close: true,
      buttons: [FilledButton(onPressed: saving ? null : _save, child: Text(t.save))],
      children: [
        Choice<bool>(value: lent, options: {true: t.iSent, false: t.iReceived}, onChanged: (v) => setState(() => lent = v)),
        AmountField(amount, autofocus: old == null, error: amountError, helper: keepHidden ? t.amountKeep : t.upTo(formatRupees(maxEntry))),
        _Who(who, error: errorFor(const {RuleCode.textRequired})),
        DayTimeRow(
          DayField(label: t.date, day: date, compact: true, onPicked: (d) => setState(() => date = d), error: errorFor(const {RuleCode.futureDate})),
          TimeField(time: time, compact: true, onPicked: (v) => setState(() => time = v)),
        ),
        if (account == null) ...[
          DayField(label: t.dueOptional, day: due, first: date, future: true, onPicked: (d) => setState(() => due = d), onClear: () => setState(() => due = null), error: errorFor(const {RuleCode.dueBeforeDate})),
        ] else
          Note(Tone.pending, Icons.group_outlined, t.willAsk(them), t.willAskBody),
        WordsField(note, t.noteOptional, max: maxNote, lines: 3, error: errorFor(const {RuleCode.textTooLong})),
        if (errorFor(const {RuleCode.outdated, RuleCode.notFound, RuleCode.reusedId}) case final String e) Note(Tone.error, Icons.error_outline, t.notSaved, e),
      ],
    );
    });
  }
}

/// Picks one of the saved people, or takes the name of a new one.
class _Who extends ConsumerStatefulWidget {
  const _Who(this.who, {this.error});
  final TextEditingController who;
  final String? error;
  @override
  ConsumerState<_Who> createState() => _WhoState();
}

class _WhoState extends ConsumerState<_Who> {
  static const _new = '';
  bool _typing = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t, who = widget.who;
    final people = peopleFrom(ref.watch(contactsProvider).value ?? const [], ref.watch(debtListProvider).value ?? const []);
    if (people.isEmpty) return WordsField(who, t.who, helper: t.whoHelp, error: widget.error);
    final names = [for (final p in people) p.name]..sort((a, b) => personKey(a).compareTo(personKey(b)));
    final chosen = names.where((n) => personKey(n) == personKey(who.text)).firstOrNull;
    final adding = _typing || (chosen == null && who.text.trim().isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey((adding, chosen, names.length)),
          initialValue: adding ? _new : chosen,
          isExpanded: true,
          decoration: InputDecoration(labelText: t.who, errorText: adding ? null : widget.error),
          items: [
            for (final n in names) DropdownMenuItem(value: n, child: Text(n, overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: _new, child: Text(t.newMember)),
          ],
          onChanged: (v) => setState(() {
            _typing = v == _new;
            who.text = v == _new ? '' : v!;
          }),
        ),
        if (adding) WordsField(who, t.newMemberName, helper: t.whoHelp, error: widget.error),
      ],
    );
  }
}

class DebtScreen extends ConsumerWidget {
  const DebtScreen(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final off = ref.watch(setOffProvider).debts.where((x) => x.debt.id == id).firstOrNull?.setOff ?? 0;
    return Loaded(ref.watch(debtProvider(id)), (d) => d == null ? const MissingScreen() : _Debt(DebtDetail(DebtSummary(d.summary.debt, d.summary.repaid, off), d.repayments, d.versions, d.reminder)));
  }
}

class _Debt extends ConsumerWidget {
  const _Debt(this.d);
  final DebtDetail d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, x = d.summary.debt, now = ref.watch(clockProvider)(), left = d.summary.left, tone = x.lent ? Tone.toYou : Tone.fromYou;
    if (x.deletedAt != null) {
      return AppPage(
        title: x.person,
        subtitle: t.deletedOn(showDate(DateTime.fromMillisecondsSinceEpoch(x.deletedAt!), now)),
        actions: const [HideButton()],
        buttons: [
          FilledButton(
            onPressed: () async {
              await ref.read(debtsProvider).setDeleted(x.id, deleted: false);
              if (context.mounted) context.say(t.broughtBack);
            },
            child: Text(t.bringBack),
          ),
          OutlinedButton(onPressed: () => deleteDebtForever(context, ref, x.id), child: Text(t.deleteForever)),
        ],
        children: [
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t.notCounted, style: context.text.bodySmall), Amount(x.amount, style: context.text.headlineSmall), Tags([Tag.private(context), Tag(Icons.delete_outline, t.labelDeleted)])])),
          Text(t.deletedBody),
          Heading(t.history),
          _History(d),
        ],
      );
    }
    final reminder = d.reminder == null ? null : DateTime.fromMillisecondsSinceEpoch(d.reminder!.at);
    return AppPage(
      title: x.person,
      subtitle: (x.lent ? t.lentOn : t.borrowedOn)(showWhen(x.date, x.time, now)),
      actions: [const HideButton(), IconButton(tooltip: t.moreOptions, icon: const Icon(Icons.more_vert), onPressed: () => _menu(context, ref))],
      buttons: [if (left > 0) FilledButton(onPressed: () => repaySheet(context, d), child: Text(t.recordRepayment))],
      children: [
        if (left == 0 && d.summary.setOff > 0)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(x.lent ? t.iSent : t.iReceived, style: context.text.bodySmall),
                Amount(x.amount, tone: tone, style: context.text.displaySmall),
                Text(x.lent ? t.takenOffYours(x.person) : t.takenOffTheirs(x.person), style: context.text.bodySmall),
                Tags([Tag.private(context), Tag.mine(context)]),
              ],
            ),
          )
        else
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(left == 0 ? (d.summary.setOff > 0 ? t.allSetOff : t.allPaidBack) : (x.lent ? t.stillOwesYou(x.person) : t.youStillOwe(x.person)), style: context.text.bodySmall),
              Amount(left, tone: tone, style: context.text.displaySmall),
              BalanceStrip([(d.summary.repaid + d.summary.setOff, Tone.neutral), (left, tone)]),
              KeyLine(Tone.neutral, t.paidBack, d.summary.repaid),
              if (d.summary.setOff > 0) KeyLine(Tone.neutral, t.setOffLabel, d.summary.setOff),
              KeyLine(tone, x.lent ? t.stillToCome : t.stillToPay, left),
              Tags([Tag.private(context), Tag.mine(context)]),
            ],
          ),
        ),
        Soft(t.onlyYouRecorded(x.person)),
        if (x.note.isNotEmpty) Panel(child: Text(x.note)),
        RowCard([
          InfoRow(
            icon: Icons.event_outlined,
            title: x.dueDate == null ? t.noDueDate : t.dueOn(showDay(x.dueDate!, now)),
            subtitle: reminder == null || !reminder.isAfter(now) ? t.noReminder : t.reminderOn(showDate(reminder, now), showTime(reminder)),
            onTap: () => reminderSheet(context, d),
          ),
        ]),
        Heading(t.history),
        _History(d),
      ],
    );
  }

  Future<void> _menu(BuildContext context, WidgetRef ref) async {
    final t = context.t, x = d.summary.debt;
    final pick = await showSheet<String>(
      context,
      title: x.person,
      children: (c) => [
        RowCard([
          InfoRow(icon: Icons.edit_outlined, title: t.edit, subtitle: t.editBody, onTap: () => Navigator.pop(c, 'edit')),
          InfoRow(icon: Icons.event_outlined, title: t.changeReminder, onTap: () => Navigator.pop(c, 'reminder')),
          InfoRow(icon: Icons.delete_outline, title: t.delete, subtitle: t.deleteBody, onTap: () => Navigator.pop(c, 'delete')),
          InfoRow(icon: Icons.delete_forever_outlined, tone: Tone.error, title: t.deleteForever, subtitle: t.cantUndo, onTap: () => Navigator.pop(c, 'forever')),
        ]),
      ],
    );
    if (!context.mounted) return;
    switch (pick) {
      case 'edit':
        await context.push('/people/debts/new?edit=${x.id}');
      case 'reminder':
        await reminderSheet(context, d);
      case 'delete':
        if (!await askSheet(context, title: t.deleteAsk, body: t.deleteAskBody, yes: t.delete, extra: [Soft(t.deleteAskNote)])) return;
        if (!context.mounted) return;
        final repo = ref.read(debtsProvider), reminder = d.reminder, clock = ref.read(clockProvider), say = context.undoSayer();
        await repo.setDeleted(x.id, deleted: true);
        say(t.justDeleted, () async {
          await repo.setDeleted(x.id, deleted: false);
          if (reminder != null && reminder.at > clock().millisecondsSinceEpoch) await repo.setReminder(x.id, DateTime.fromMillisecondsSinceEpoch(reminder.at));
        });
        if (context.mounted) context.pop();
      case 'forever':
        await deleteDebtForever(context, ref, x.id);
    }
  }
}

Future<void> deleteDebtForever(BuildContext context, WidgetRef ref, String id) async {
  final t = context.t, yes = await askSheet(context, title: t.foreverAsk, body: t.foreverBody, yes: t.deleteForever, no: t.keepIt, danger: true, extra: [Note(Tone.pending, Icons.info_outline, t.copiesRemain, t.copiesRemainBody)]);
  if (!yes) return;
  if (context.mounted) context.pop();
  await ref.read(debtsProvider).deleteForever(id);
}

/// A label with a small color bar and an amount.
class KeyLine extends StatelessWidget {
  const KeyLine(this.tone, this.label, this.paise, {super.key});
  final Tone tone;
  final String label;
  final int paise;
  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        spacing: Space.s,
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: tone.color(context.colors), borderRadius: BorderRadius.circular(3))),
          Expanded(child: Text(label)),
          Amount(paise, style: context.text.titleSmall),
        ],
      ),
    ),
  );
}

class HistoryStep extends StatelessWidget {
  const HistoryStep({super.key, required this.title, required this.detail, this.amount, this.struck = false, this.onTap});
  final String title, detail;
  final int? amount;
  final bool struck;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InfoRow(title: title, subtitle: detail, trailing: amount == null ? null : Amount(amount!, struck: struck), onTap: onTap);
}

class _History extends ConsumerWidget {
  const _History(this.d);
  final DebtDetail d;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, x = d.summary.debt, now = ref.watch(clockProvider)(), who = x.person;
    final rows = <(String, int, Widget)>[
      for (final r in d.repayments)
        (
          r.date,
          r.createdAt,
          HistoryStep(
            title: r.voidedAt != null ? t.repaymentRemoved : (x.lent ? t.paidYouBack(who) : t.youPaidBack(who)),
            detail: r.version > 1 && r.voidedAt == null ? '${showWhen(r.date, r.time, now)}. ${t.wasCorrected}' : showWhen(r.date, r.time, now),
            amount: r.amount,
            struck: r.voidedAt != null,
            onTap: r.voidedAt != null || x.deletedAt != null ? null : () => repaySheet(context, d, old: r),
          ),
        ),
      for (final v in d.versions)
        if (v.kind == 'debt' || v.action == 'edited')
          (
            dayOf(DateTime.fromMillisecondsSinceEpoch(v.changedAt)),
            v.changedAt,
            HistoryStep(
              title: switch (v.action) {
                'deleted' => t.stepDeleted,
                'broughtBack' => t.stepBroughtBack,
                _ => v.kind == 'debt' ? t.stepEdited : t.stepRepaymentEdited,
              },
              detail: '${showDate(DateTime.fromMillisecondsSinceEpoch(v.changedAt), now)}${v.action == 'edited' ? '. ${_before(context, versionContent(v), now)}' : ''}',
              amount: v.action == 'edited' ? versionContent(v)['amount'] as int? : null,
              struck: true,
            ),
          ),
      (x.date, x.createdAt, HistoryStep(title: x.lent ? t.youLentTo(who) : t.youBorrowedFrom(who), detail: showWhen(x.date, x.time, now), amount: x.amount)),
    ]..sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : b.$2.compareTo(a.$2));
    return RowCard([for (final r in rows) r.$3]);
  }

  String _before(BuildContext context, Map<String, Object?> old, DateTime now) {
    final person = old['person'] as String?, note = old['note'] as String?;
    return context.t.before([?person, showDay(old['date']! as String, now), if (note != null && note.isNotEmpty) note].join(', '));
  }
}

Future<void> repaySheet(BuildContext context, DebtDetail d, {PrivateRepayment? old}) =>
    showSheet<void>(context, title: old == null ? (d.summary.debt.lent ? context.t.paidYouBack(d.summary.debt.person) : context.t.youPaidBack(d.summary.debt.person)) : context.t.editRepayment, children: (_) => [_Repay(d, old)]);

class _Repay extends ConsumerStatefulWidget {
  const _Repay(this.d, this.old);
  final DebtDetail d;
  final PrivateRepayment? old;
  @override
  ConsumerState<_Repay> createState() => _RepayState();
}

class _RepayState extends ConsumerState<_Repay> with SaveOnce {
  late final String id = widget.old?.id ?? newId();
  late final bool keepHidden = widget.old != null && ref.read(prefsProvider).hidden;
  late final amount = TextEditingController(text: widget.old == null || keepHidden ? '' : plainRupees(widget.old!.amount));
  late String date = widget.old?.date ?? dayOf(ref.read(clockProvider)());
  late String? time = widget.old == null ? clockOf(ref.read(clockProvider)()) : widget.old!.time;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _go(Future<void> Function(DebtsRepository) work, {String? say, Future<void> Function(DebtsRepository)? undo}) async {
    final repo = ref.read(debtsProvider), note = say ?? context.t.justSaved, offer = context.undoSayer();
    if (!await save(() => work(repo))) return;
    if (undo != null) offer(note, () => undo(repo));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, x = widget.d.summary, old = widget.old;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        AmountField(amount, autofocus: true, error: amountError, helper: keepHidden ? t.amountKeep : null),
        DayTimeRow(
          DayField(label: t.date, day: date, first: x.debt.date, compact: true, onPicked: (d) => setState(() => date = d), error: errorFor(const {RuleCode.futureDate})),
          TimeField(time: time, compact: true, onPicked: (v) => setState(() => time = v)),
        ),
        FilledButton(
          onPressed: saving
              ? null
              : () => _go((r) async {
                  final paise = keepHidden && amount.text.trim().isEmpty ? old!.amount : parseRupees(amount.text);
                  await (old == null ? r.repay(id, x.debt.id, paise, date, time: time) : r.editRepayment(id, old.version, paise, date, time: time));
                }, undo: old == null ? (r) => r.removeRepayment(id) : null),
          child: Text(t.save),
        ),
        if (old == null)
          OutlinedButton(onPressed: saving ? null : () => _go((r) => r.repay(id, x.debt.id, x.left, date, time: time), undo: (r) => r.removeRepayment(id)), child: Text(t.fullAmount))
        else
          OutlinedButton(
            onPressed: saving
                ? null
                : () async {
                    if (await askSheet(context, title: t.removeRepaymentAsk, body: t.removeRepaymentBody, yes: t.remove, danger: true)) {
                      // A removed repayment stays removed, so Undo records it again.
                      await _go((r) => r.removeRepayment(id), say: t.justRemoved, undo: (r) => r.repay(newId(), x.debt.id, old.amount, old.date, time: old.time));
                    }
                  },
            child: Text(t.removeRepayment),
          ),
      ],
    );
  }
}

Future<void> reminderSheet(BuildContext context, DebtDetail d) => showSheet<void>(context, title: context.t.remindMe, children: (_) => [_ReminderForm(d)]);

class _ReminderForm extends ConsumerStatefulWidget {
  const _ReminderForm(this.d);
  final DebtDetail d;
  @override
  ConsumerState<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends ConsumerState<_ReminderForm> with SaveOnce {
  late DateTime at = _first();
  bool past = false;

  DateTime _first() {
    final now = ref.read(clockProvider)(), saved = widget.d.reminder;
    final due = widget.d.summary.debt.dueDate, tomorrow = DateTime(now.year, now.month, now.day + 1, 9);
    if (saved != null && saved.at > now.millisecondsSinceEpoch) return DateTime.fromMillisecondsSinceEpoch(saved.at);
    if (due == null) return tomorrow;
    final d = dateOf(due), morning = DateTime(d.year, d.month, d.day, 9);
    return morning.isAfter(now) ? morning : tomorrow;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, now = ref.watch(clockProvider)(), id = widget.d.summary.debt.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        RowCard([
          InfoRow(
            icon: Icons.calendar_today_outlined,
            title: showDate(at, now),
            subtitle: t.reminderDay,
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: at, firstDate: DateTime(now.year, now.month, now.day), lastDate: DateTime(now.year + 30));
              if (d != null) setState(() => at = DateTime(d.year, d.month, d.day, at.hour, at.minute));
            },
          ),
          InfoRow(
            icon: Icons.schedule,
            title: showTime(at),
            subtitle: t.reminderTime,
            onTap: () async {
              final c = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(at));
              if (c != null) setState(() => at = DateTime(at.year, at.month, at.day, c.hour, c.minute));
            },
          ),
        ]),
        if (past) Note(Tone.error, Icons.error_outline, t.notSaved, t.reminderPast),
        Note(Tone.neutral, Icons.notifications_outlined, t.onLockScreen, t.onLockScreenBody(t.reminderText)),
        Soft(t.notNotified(widget.d.summary.debt.person)),
        FilledButton(
          onPressed: saving
              ? null
              : () async {
                  if (!at.isAfter(ref.read(clockProvider)())) return setState(() => past = true);
                  final allowed = await ref.read(schedulerProvider).requestPermission();
                  if (!await save(() => ref.read(debtsProvider).setReminder(id, at)) || !context.mounted) return;
                  if (!allowed) context.say(t.notificationsBlocked);
                  Navigator.pop(context);
                },
          child: Text(t.save),
        ),
        if (widget.d.reminder != null)
          OutlinedButton(
            onPressed: () async {
              if (await save(() => ref.read(debtsProvider).setReminder(id, null)) && context.mounted) Navigator.pop(context);
            },
            child: Text(t.remove),
          ),
      ],
    );
  }
}

class DeletedScreen extends ConsumerWidget {
  const DeletedScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, now = ref.watch(clockProvider)(), debts = ref.watch(deletedDebtsProvider).value ?? const <DebtSummary>[], groups = ref.watch(deletedGroupsProvider).value ?? const <GroupDetail>[];
    String on(int? ms) => t.deletedOn(showDate(DateTime.fromMillisecondsSinceEpoch(ms!), now));
    return AppPage(
      title: t.deletedEntries,
      actions: const [HideButton()],
      children: [
        if (debts.isEmpty && groups.isEmpty)
          EmptyState(Icons.delete_outline, t.nothingDeletedHere, t.deletedNote)
        else ...[
          RowCard([
            for (final d in debts)
              InfoRow(initials: d.debt.person, title: d.debt.person, subtitle: '${d.debt.lent ? t.youLent : t.youBorrowed}. ${on(d.debt.deletedAt)}', trailing: Amount(d.debt.amount), tags: [Tag.private(context)], onTap: () => context.push('/people/debts/${d.debt.id}')),
            for (final g in groups) InfoRow(icon: Icons.groups_outlined, title: g.group.name, subtitle: on(g.group.deletedAt), tags: [Tag.local(context)], onTap: () => context.push('/groups/local/${g.group.id}')),
          ]),
          Soft(t.deletedNote),
        ],
      ],
    );
  }
}

/// Everything recorded with one person, and where it stands.
List<List<String>> _statement(AppLocalizations t, Person p, List<_Money> history) {
  final net = p.owesYou - p.youOwe;
  return [
    [t.csvDate, t.kind, t.csvAmount, t.stillToCome, t.stillToPay, t.csvNote],
    for (final d in p.entries)
      [d.debt.date, d.debt.lent ? t.iSent : t.iReceived, csvAmount(d.debt.amount), d.debt.lent ? csvAmount(d.left) : '', d.debt.lent ? '' : csvAmount(d.left), d.debt.note],
    // Repayments are already counted in what is left above.
    for (final m in history)
      if (p.entries.every((d) => d.debt.id != m.debtId || d.debt.lent != m.sent)) [m.date, m.sent ? t.iSent : t.iReceived, csvAmount(m.paise), '', '', ''],
    for (final e in p.account?.entries ?? const <SharedEntry>[])
      [e.date, entryName(t, p.account!, e), csvAmount(e.paise), '', '', '${stateName(t, e.state, mine: e.by == p.account!.me)}${e.note == null ? '' : ': ${e.note}'}'],
    ['', net == 0 ? t.nothingEitherWay : (net > 0 ? t.overallOwesYou(p.name) : t.overallYouOwe(p.name)), csvAmount(net.abs()), csvAmount(p.owesYou), csvAmount(p.youOwe), ''],
    ...settleRows(t, [if (net != 0) (group: null, from: net > 0 ? p.name : t.you, to: net > 0 ? t.you : p.name, paise: net.abs())]),
  ];
}
