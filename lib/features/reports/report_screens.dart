import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../activity/activity_screen.dart' show recordsProvider;
import '../activity/records_query.dart';
import '../groups/groups_repository.dart';
import '../home/home_screen.dart';
import '../mutual/mutual.dart';
import '../mutual/mutual_screens.dart';
import '../shared_ledger/shared_ledger.dart';
import '../shared_ledger/shared_ledger_screens.dart';
import 'reports.dart';
import 'share_table.dart';

enum ReportKind { debts, groups, shared, sharedGroups }

String _name(BuildContext c, ReportKind k) => switch (k) {
  ReportKind.debts => c.t.reportDebts,
  ReportKind.groups => c.t.reportGroups,
  ReportKind.shared => c.t.sharedAccounts,
  ReportKind.sharedGroups => c.t.sharedGroups,
};

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shared = ref.watch(homeSharedProvider) != null;
    return AppPage(
      title: context.t.reports,
      children: [
        RowCard([
          for (final k in ReportKind.values)
            if ((k != ReportKind.shared && k != ReportKind.sharedGroups) || shared)
              InfoRow(icon: Icons.summarize_outlined, title: _name(context, k), onTap: () => context.push('/reports/${k.name}')),
        ]),
      ],
    );
  }
}

class ReportScreen extends ConsumerWidget {
  const ReportScreen(this.kind, {super.key});
  final ReportKind kind;

  Widget _line(BuildContext context, String label, int paise) => Row(
    children: [Expanded(child: Text(label, style: context.text.bodySmall)), Amount(paise)],
  );

  Widget _block(BuildContext context, String title, List<(String, int)> lines, VoidCallback? onTap) => Panel(
    child: InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s,
        children: [Text(title, style: context.text.titleSmall), for (final (label, paise) in lines) _line(context, label, paise)],
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final List<Widget> rows;
    switch (kind) {
      case ReportKind.debts:
        rows = [
          for (final x in byPerson(ref.watch(setOffProvider).debts, personKey))
            _block(context, x.name, [if (x.lent > 0) (t.youLent, x.lent), if (x.borrowed > 0) (t.youBorrowed, x.borrowed)], null),
        ];
      case ReportKind.groups:
        rows = [
          for (final g in ref.watch(groupListProvider).value ?? const <GroupDetail>[])
            _block(context, g.group.name, [
              switch (g.ledger.positions[g.user.id]!.confirmed) {
                < 0 && final v => (t.youOweGroups, -v),
                final v => (t.groupsOweYou, v),
              },
            ], () => context.push('/groups/local/${g.group.id}')),
        ];
      case ReportKind.shared:
        rows = [
          for (final a in ref.watch(homeSharedProvider)?.accounts ?? const <SharedAccount>[])
            if (a.other != null)
              _block(context, a.otherName ?? t.unnamed, [
                (t.heldByOthers, balanceOf(a.entries, a.me)),
                (t.heldForOthers, balanceOf(a.entries, a.other!)),
              ], () => context.push('/shared/${a.id}')),
        ];
      case ReportKind.sharedGroups:
        rows = [
          for (final g in ref.watch(homeSharedProvider)?.groups ?? const <SharedGroup>[])
            _block(context, g.name, [
              if (g.myConfirmed < 0) (t.youOwe, -g.myConfirmed) else (t.youAreOwed, g.myConfirmed),
              if (g.myDisputed != 0) (t.underDispute, g.myDisputed.abs()),
            ], () => context.push('/shared-groups/${g.id}')),
        ];
    }
    return AppPage(
      title: _name(context, kind),
      actions: const [HideButton()],
      buttons: [if (rows.isNotEmpty) OutlinedButton(onPressed: () => shareTable(context, ref, title: _name(context, kind), file: kind.name, rows: () => _rows(context, ref)), child: Text(t.shareReport))],
      children: [
        if (rows.isEmpty) Soft(t.nothingToReport) else ...rows,
        Soft(switch (kind) { ReportKind.shared => t.confirmedOnly, ReportKind.sharedGroups => t.groupReportNote, _ => t.onlyOnThisPhone }),
      ],
    );
  }

  Future<List<List<String>>> _rows(BuildContext context, WidgetRef ref) async {
    final t = context.t;
    if (kind == ReportKind.shared) {
      final accounts = ref.read(homeSharedProvider)?.accounts ?? const <SharedAccount>[];
      return [
        [t.csvDate, t.csvWith, t.csvWhose, t.kind, t.csvAmount, t.status, t.csvNote],
        for (final a in accounts)
          for (final e in a.entries)
            [e.date, a.otherName ?? t.unnamed, a.loan ? '' : ownerName(t, a, e), a.loan ? entryName(t, a, e) : kindName(t, e.kind), csvAmount(e.paise), stateName(t, e.state, mine: e.by == a.me), e.note ?? ''],
      ];
    }
    if (kind == ReportKind.sharedGroups) return sharedGroupRows(t, ref.read(homeSharedProvider)?.groups ?? const <SharedGroup>[]);
    final List<RecordEvent> events = await ref.read(recordsProvider).watch(filter: EventFilter(local: kind == ReportKind.groups, status: EventStatus.current), limit: 1000000).first;
    String kindOf(RecordEvent e) => switch (e.kind) {
      EventKind.debt => e.lent ? t.youLent : t.youBorrowed,
      EventKind.repayment => t.csvRepayment,
      EventKind.expense => t.expense,
      _ => t.aPayment,
    };
    return [
      if (kind == ReportKind.debts) ...[
        [t.csvDate, t.kind, t.person, t.csvAmount, t.csvNote],
        for (final e in events) [e.date, kindOf(e), e.person ?? '', csvAmount(e.amount ?? 0), e.text ?? ''],
        ...settleRows(t, [
          for (final x in byPerson(ref.read(setOffProvider).debts, personKey))
            if (x.lent != x.borrowed)
              (group: null, from: x.lent > x.borrowed ? x.name : t.you, to: x.lent > x.borrowed ? t.you : x.name, paise: (x.lent - x.borrowed).abs()),
        ]),
      ] else ...[
        [t.csvDate, t.kind, t.group, t.csvPaidBy, t.csvPaidTo, t.csvAmount, t.csvNote],
        for (final e in events) [e.date, kindOf(e), e.group ?? '', e.person ?? t.you, e.kind == EventKind.payment ? e.other ?? t.you : '', csvAmount(e.amount ?? 0), e.text ?? ''],
        ...settleRows(t, [
          for (final g in ref.read(groupListProvider).value ?? const <GroupDetail>[])
            for (final s in g.ledger.suggestions())
              (group: g.group.name, from: g.person(s.from).isUser ? t.you : g.person(s.from).name, to: g.person(s.to).isUser ? t.you : g.person(s.to).name, paise: s.amount),
        ]),
      ],
    ];
  }
}
