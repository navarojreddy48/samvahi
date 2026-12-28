import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../groups/groups_repository.dart';
import '../home/home_screen.dart';
import '../mutual/mutual.dart';
import '../shared_ledger/shared_ledger.dart';
import 'records_query.dart';
import '../mutual/mutual_screens.dart';
import '../sync/outbox.dart';

final recordsProvider = Provider((ref) => RecordsQuery(ref.watch(dbProvider)));
final eventsProvider = StreamProvider.autoDispose.family<List<RecordEvent>, (EventFilter, int)>((ref, a) => ref.watch(recordsProvider).watch(filter: a.$1, limit: a.$2));

class EventRow extends ConsumerWidget {
  const EventRow(this.e, {super.key, this.showDayText = true});
  final RecordEvent e;
  final bool showDayText;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, who = e.person ?? t.you, removed = e.status == EventStatus.removed;
    final title = switch (e.kind) {
      EventKind.debt => e.lent ? t.youLentTo(who) : t.youBorrowedFrom(who),
      EventKind.repayment => e.lent ? t.paidYouBack(who) : t.youPaidBack(who),
      EventKind.expense => e.text ?? t.expense,
      EventKind.payment => e.person == null
          ? t.youPaidName(e.other ?? '')
          : e.other == null
          ? t.namePaidYou(who)
          : t.namePaidName(who, e.other!),
      EventKind.version => _change(context, who),
    };
    final (icon, tone) = switch (e.kind) {
      EventKind.debt => e.lent ? (Icons.north_east, Tone.fromYou) : (Icons.south_west, Tone.toYou),
      EventKind.repayment => e.lent ? (Icons.south_west, Tone.toYou) : (Icons.north_east, Tone.fromYou),
      EventKind.expense => (Icons.receipt_long_outlined, Tone.confirmed),
      EventKind.payment => (Icons.payments_outlined, Tone.confirmed),
      EventKind.version => (removed ? Icons.remove_circle_outline : Icons.edit_note, Tone.neutral),
    };
    return InfoRow(
      icon: icon,
      tone: tone,
      title: title,
      subtitle: [if (showDayText) showDay(e.date, ref.watch(clockProvider)()), ?e.group].join(', '),
      trailing: e.amount == null ? null : Amount(e.amount!, struck: removed || e.kind == EventKind.version),
      tags: [if (e.isLocal) Tag.local(context) else Tag.private(context), if (removed && e.kind != EventKind.version) Tag(Icons.remove_circle_outline, t.removed)],
      onTap: () => context.push(
        !e.isLocal
            ? '/people/debts/${e.parent}'
            : e.kind == EventKind.expense || e.of == 'expense'
            ? '/groups/local/${e.parent}/expenses/${e.id}'
            : '/groups/local/${e.parent}',
      ),
    );
  }

  String _change(BuildContext context, String who) {
    final t = context.t, name = e.isLocal ? (e.of == 'expense' ? e.text ?? t.expense : (e.of == 'payment' ? t.aPayment : e.group!)) : who;
    return switch (e.action) {
      'edited' => t.eventCorrected(name),
      'deleted' => t.eventDeleted(name),
      'broughtBack' => t.eventBroughtBack(name),
      _ => t.eventRemoved(name),
    };
  }
}

/// One entry shared with another person, or one still waiting to be sent to them.
class SharedRow extends ConsumerWidget {
  const SharedRow(this.account, this.entry, {super.key, this.unsent = false});
  final SharedAccount account;
  final SharedEntry entry;
  final bool unsent;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, a = account, e = entry, sent = sentByMe(a, e), who = a.otherName ?? t.unnamed;
    return InfoRow(
      icon: sent ? Icons.north_east : Icons.south_west,
      tone: sent ? Tone.fromYou : Tone.toYou,
      title: sent ? t.sentTo(who) : t.receivedFrom(who),
      subtitle: e.note,
      trailing: Amount(e.paise, struck: const {'rejected', 'cancelled', 'reversed'}.contains(e.state)),
      tags: [Tag(Icons.group_outlined, unsent ? t.notSent : stateName(t, e.state, mine: e.by == a.me))],
      onTap: () => context.push('/shared/${a.id}'),
    );
  }
}

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});
  @override
  ConsumerState<ActivityScreen> createState() => _ActivityState();
}

class _ActivityState extends ConsumerState<ActivityScreen> {
  static const step = 200;
  EventFilter filter = const EventFilter();
  int limit = step;
  List<RecordEvent> last = const [];

  @override
  Widget build(BuildContext context) {
    final t = context.t, now = ref.watch(clockProvider)(), value = ref.watch(eventsProvider((filter, limit)));
    // While more rows load, the ones already shown stay.
    final rows = last = value.value ?? last;
    final days = <String, List<Widget>>{};
    for (final e in rows) {
      (days[e.date] ??= []).add(EventRow(e, showDayText: false));
    }
    // What is shared with other people sits beside the private records. Filters about private things leave it out.
    var shown = 0;
    if (filter.local == null && filter.group == null && filter.status == null) {
      final data = ref.watch(homeSharedProvider), words = filter.text?.toLowerCase();
      // While older private rows aren't loaded yet, older shared ones wait with them.
      final oldest = rows.length == limit ? rows.last.date : null;
      void add(SharedAccount a, SharedEntry e, {bool unsent = false}) {
        if (oldest != null && e.date.compareTo(oldest) < 0) return;
        if (filter.from != null && e.date.compareTo(filter.from!) < 0) return;
        if (filter.to != null && e.date.compareTo(filter.to!) > 0) return;
        if (filter.person != null && personKey(a.otherName ?? '') != filter.person) return;
        if (words != null && ![a.otherName, e.note].any((s) => s != null && s.toLowerCase().contains(words))) return;
        (days[e.date] ??= []).add(SharedRow(a, e, unsent: unsent));
        shown++;
      }

      for (final a in data?.accounts ?? const <SharedAccount>[]) {
        if (a.other == null) continue;
        for (final i in data!.unsent.where((i) => i.scopeId == a.id && i.action == OfflineAction.proposeEntry.name)) {
          final input = jsonDecode(i.content) as Map<String, dynamic>;
          add(a, SharedEntry(id: i.opId, owner: input['p_owner'] as String, kind: input['p_kind'] as String, state: 'pending', paise: int.parse(input['p_amount'] as String), by: a.me, date: input['p_date'] as String, note: input['p_note'] as String?), unsent: true);
        }
        for (final e in a.entries) {
          add(a, e);
        }
      }
    }
    String head(String d) => switch (daysBetween(d, dayOf(now))) {
      0 => t.today,
      1 => t.yesterday,
      _ => showDay(d, now),
    };
    final all = days.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    final sought = filter.text?.toLowerCase();
    bool has(String? s) => s != null && s.toLowerCase().contains(sought!);
    // Shared records of the account signed in now, searched in what is saved on the phone.
    final found = <Widget>[
      if (sought != null)
        for (final a in ref.watch(homeSharedProvider)?.accounts ?? const <SharedAccount>[])
          if (has(a.otherName) || a.entries.any((e) => has(e.note)))
            InfoRow(icon: Icons.group_outlined, title: a.otherName ?? t.unnamed, subtitle: t.matchingEntries(a.entries.where((e) => has(e.note)).length), onTap: () => context.push('/shared/${a.id}')),
    ];
    final foundGroups = <Widget>[
      if (sought != null)
        for (final g in ref.watch(homeSharedProvider)?.groups ?? const <SharedGroup>[])
          if (has(g.name) || g.members.any((m) => has(m.name)) || g.bills.any((b) => has(g.noteOf(b))))
            InfoRow(icon: Icons.groups_outlined, title: g.name, subtitle: t.matchingEntries(g.bills.where((b) => has(g.noteOf(b))).length), onTap: () => context.push('/shared-groups/${g.id}')),
    ];
    return Backdrop(child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(automaticallyImplyLeading: false, actions: [
        IconButton(tooltip: t.reports, icon: const Icon(Icons.summarize_outlined), onPressed: () => context.push('/reports')),
        const HideButton(),
      ]),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Space.l + 4, 0, Space.l, Space.l),
            sliver: SliverToBoxAdapter(child: Semantics(header: true, container: true, child: Text(t.activity, style: context.text.displaySmall))),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Space.l),
            sliver: SliverToBoxAdapter(
              child: Wrap(
                spacing: Space.s,
                children: [
                  ActionChip(avatar: const Icon(Icons.filter_list, size: 18), label: Text(filter.isEmpty ? t.filter : t.filterOn), onPressed: _filter),
                  if (!filter.isEmpty) ActionChip(label: Text(t.clear), onPressed: () => setState(() => filter = EventFilter(text: filter.text))),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Space.l),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.s,
                children: [
                  TextField(
                    // Nothing typed here is learned by the keyboard or saved.
                    autocorrect: false,
                    enableSuggestions: false,
                    enableIMEPersonalizedLearning: false,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(labelText: t.search, prefixIcon: const Icon(Icons.search)),
                    onChanged: (v) => setState(() {
                      filter = filter.withText(v.trim().isEmpty ? null : v.trim());
                      limit = step;
                    }),
                  ),
                  if (found.isNotEmpty) ...[Heading(t.sharedAccounts), RowCard(found)],
                  if (foundGroups.isNotEmpty) ...[Heading(t.sharedGroups), RowCard(foundGroups)],
                ],
              ),
            ),
          ),
          if (value.hasError)
            SliverToBoxAdapter(child: Loaded(value, (_) => const SizedBox()))
          else if (rows.isEmpty && shown == 0 && found.isEmpty && foundGroups.isEmpty && !value.isLoading)
            SliverToBoxAdapter(child: EmptyState(Icons.history, filter.isEmpty && sought == null ? t.activityEmpty : t.nothingMatches, filter.isEmpty && sought == null ? t.activityEmptyBody : t.nothingMatchesBody)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.xl),
            sliver: SliverList.builder(
              itemCount: all.length,
              itemBuilder: (_, i) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [Heading(head(all[i].key)), const SizedBox(height: Space.s), RowCard(all[i].value), const SizedBox(height: Space.s)],
              ),
            ),
          ),
          if (rows.length == limit)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(Space.l, 0, Space.l, MediaQuery.paddingOf(context).bottom + Space.xl),
              sliver: SliverToBoxAdapter(child: OutlinedButton(onPressed: () => setState(() => limit += step), child: Text(t.showMore))),
            ),
        ],
      ),
    ));
  }

  Future<void> _filter() async {
    final names = await ref.read(recordsProvider).names();
    if (!mounted) return;
    final f = await showSheet<EventFilter>(context, title: context.t.filter, children: (_) => [_FilterForm(filter, names)]);
    if (f != null) {
      setState(() {
        filter = f.withText(filter.text);
        limit = step;
      });
    }
  }
}

class _FilterForm extends ConsumerStatefulWidget {
  const _FilterForm(this.start, this.names);
  final EventFilter start;
  final List<String> names;
  @override
  ConsumerState<_FilterForm> createState() => _FilterFormState();
}

class _FilterFormState extends ConsumerState<_FilterForm> {
  late bool? local = widget.start.local;
  late String? person = widget.start.person, group = widget.start.group, from = widget.start.from, to = widget.start.to;
  late EventStatus? status = widget.start.status;

  Widget _pick(String label, String any, String? value, Map<String, String> options, ValueChanged<String?> set) => DropdownButtonFormField<String?>(
    initialValue: options.containsKey(value) ? value : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [DropdownMenuItem(child: Text(any)), for (final o in options.entries) DropdownMenuItem(value: o.key, child: Text(o.value, overflow: TextOverflow.ellipsis))],
    onChanged: (v) => setState(() => set(v)),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t, groups = ref.watch(groupListProvider).value ?? const <GroupDetail>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        Heading(t.kind),
        Choice<bool?>(value: local, options: {null: t.all, false: t.labelPrivate, true: t.labelLocal}, onChanged: (v) => setState(() => local = v)),
        Heading(t.status),
        Choice<EventStatus?>(value: status, options: {null: t.any, EventStatus.current: t.current, EventStatus.corrected: t.corrected, EventStatus.removed: t.removed}, onChanged: (v) => setState(() => status = v)),
        _pick(t.person, t.everyone, person, {for (final n in widget.names) personKey(n): n}, (v) => person = v),
        _pick(t.group, t.any, group, {for (final g in groups) g.group.id: g.group.name}, (v) => group = v),
        DayField(label: t.from, day: from, onPicked: (d) => setState(() => from = d), onClear: () => setState(() => from = null)),
        DayField(label: t.to, day: to, onPicked: (d) => setState(() => to = d), onClear: () => setState(() => to = null)),
        FilledButton(onPressed: () => Navigator.pop(context, EventFilter(local: local, person: person, group: group, status: status, from: from, to: to)), child: Text(t.show)),
        OutlinedButton(onPressed: () => Navigator.pop(context, const EventFilter()), child: Text(t.clear)),
      ],
    );
  }
}
