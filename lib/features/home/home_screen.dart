import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../activity/activity_screen.dart';
import '../activity/records_query.dart';
import '../debts/debt_screens.dart';
import '../debts/debts_repository.dart';
import '../groups/group_screens.dart';
import '../groups/groups_repository.dart';

/// The stage 1 categories of BR-18. They are never added together.
enum Category { lent, borrowed, groupsIn, groupsOut }

final categoryProvider = Provider.family<(int, int), Category>((ref, c) {
  final debts = ref.watch(debtListProvider).value ?? const <DebtSummary>[], groups = ref.watch(groupListProvider).value ?? const <GroupDetail>[];
  final values = switch (c) {
    Category.lent || Category.borrowed => [for (final d in debts) if (d.debt.lent == (c == Category.lent) && d.left > 0) d.left],
    Category.groupsIn => [for (final g in groups) if (g.ledger.positions[g.user.id]!.confirmed > 0) g.ledger.positions[g.user.id]!.confirmed],
    Category.groupsOut => [for (final g in groups) if (g.ledger.positions[g.user.id]!.confirmed < 0) -g.ledger.positions[g.user.id]!.confirmed],
  };
  return (values.fold(0, (a, b) => a + b), values.length);
});

String categoryName(BuildContext c, Category k) => switch (k) {
  Category.lent => c.t.youLent,
  Category.borrowed => c.t.youBorrowed,
  Category.groupsIn => c.t.groupsOweYou,
  Category.groupsOut => c.t.youOweGroups,
};

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.floating});
  final Widget floating;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, now = ref.watch(clockProvider)(), debts = ref.watch(debtListProvider), groups = ref.watch(groupListProvider);
    final page = [const HideButton(), IconButton(tooltip: t.settings, icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/settings'))];
    if (!debts.hasValue || !groups.hasValue) return AppPage(title: t.appName, back: false, actions: page, floating: floating, children: [Loaded(debts, (_) => Loaded(groups, (_) => const SizedBox()))]);
    if (debts.requireValue.isEmpty && groups.requireValue.isEmpty) {
      return AppPage(
        title: t.appName,
        back: false,
        actions: page,
        floating: floating,
        children: [
          EmptyState(Icons.menu_book_outlined, t.homeEmpty, t.homeEmptyBody),
          RowCard([
            InfoRow(icon: Icons.swap_horiz, tone: Tone.confirmed, title: t.addDebt, subtitle: t.addDebtBody, onTap: () => context.push('/people/debts/new')),
            InfoRow(icon: Icons.groups_outlined, tone: Tone.confirmed, title: t.splitBill, subtitle: t.splitBillBody, onTap: () => context.push('/groups/new')),
          ]),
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
        if (ref.watch(backupDueProvider)) Note(Tone.pending, Icons.backup_outlined, t.backupDue, t.backupDueBody, action: t.backUpNow, onAction: () => context.push('/settings/backup')),
        Heading(t.moneyWithOthers),
        const _Fold(),
        Soft(t.neverAdded),
        if (due.isNotEmpty) ...[Heading(t.comingUp), RowCard([for (final d in due.take(3)) DebtRow(d)])],
        if (recent.isNotEmpty) ...[
          Row(children: [Expanded(child: Heading(t.recent)), TextButton(onPressed: () => context.go('/activity'), child: Text(t.seeAll))]),
          RowCard([for (final e in recent) EventRow(e)]),
        ],
      ],
    );
  }
}

/// The open ledger: what comes to you on the left page, what goes from you on the right.
class _Fold extends ConsumerWidget {
  const _Fold();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors, big = MediaQuery.textScalerOf(context).scale(16) > 21;
    Widget head(IconData i, String s, Tone t) => Container(
      width: double.infinity,
      color: t.soft(c),
      padding: const EdgeInsets.all(Space.m),
      child: Row(spacing: 6, children: [ExcludeSemantics(child: Icon(i, size: 18, color: t.color(c))), Expanded(child: Text(s, style: context.text.labelLarge!.copyWith(color: t.color(c))))]),
    );
    Widget cell(Category k) {
      final local = k == Category.groupsIn || k == Category.groupsOut;
      return MergeSemantics(
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: () => context.push('/home/category/${k.name}'),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 96),
              padding: const EdgeInsets.all(Space.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(categoryName(context, k), style: context.text.bodySmall),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Amount(ref.watch(categoryProvider(k)).$1)),
                  Tags([if (local) Tag.local(context) else Tag.private(context)]),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget side(Widget h, List<Category> k) => Column(children: [h, cell(k[0]), const Divider(), cell(k[1])]);
    final left = side(head(Icons.south_west, context.t.comesToYou, Tone.toYou), const [Category.lent, Category.groupsIn]);
    final right = side(head(Icons.north_east, context.t.goesFromYou, Tone.fromYou), const [Category.borrowed, Category.groupsOut]);
    return Card(
      child: big
          ? Column(children: [left, right])
          : IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: left), const VerticalDivider(width: 1), Expanded(child: right)])),
    );
  }
}

class CategoryScreen extends ConsumerWidget {
  const CategoryScreen(this.kind, {super.key});
  final Category kind;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, private = kind == Category.lent || kind == Category.borrowed;
    final (total, count) = ref.watch(categoryProvider(kind));
    final rows = private
        ? [for (final d in ref.watch(debtListProvider).value ?? const <DebtSummary>[]) if (d.debt.lent == (kind == Category.lent) && d.left > 0) DebtRow(d)]
        : [for (final g in ref.watch(groupListProvider).value ?? const <GroupDetail>[]) if (g.ledger.positions[g.user.id]!.confirmed.sign == (kind == Category.groupsIn ? 1 : -1)) GroupRow(g)];
    return AppPage(
      title: categoryName(context, kind),
      subtitle: t.onlyOnThisPhone,
      actions: const [HideButton()],
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(kind == Category.lent || kind == Category.groupsIn ? t.stillComing : t.stillGoing, style: context.text.bodySmall),
              Amount(total, tone: kind == Category.lent || kind == Category.groupsIn ? Tone.toYou : Tone.fromYou, style: context.text.displaySmall),
            ],
          ),
        ),
        if (count == 0) Soft(t.nothingOpen) else RowCard(rows),
        Soft(private ? t.onlyUnpaid : t.onePerGroup),
      ],
    );
  }
}
