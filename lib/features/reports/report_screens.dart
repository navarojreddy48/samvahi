import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../../core/security/device.dart';
import '../activity/activity_screen.dart' show recordsProvider;
import '../activity/records_query.dart';
import '../debts/debts_repository.dart';
import '../groups/groups_repository.dart';
import '../home/home_screen.dart';
import '../mutual/mutual.dart';
import '../mutual/mutual_screens.dart';
import '../shared_ledger/shared_ledger.dart';
import '../shared_ledger/shared_ledger_screens.dart';
import 'reports.dart';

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
          for (final x in byPerson(ref.watch(debtListProvider).value ?? const <DebtSummary>[], personKey))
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
      buttons: [if (rows.isNotEmpty) OutlinedButton(onPressed: () => _export(context, ref), child: Text(t.exportCsv))],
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
            [e.date, a.otherName ?? t.unnamed, e.owner == a.me ? t.yourMoney : t.theirMoney, kindName(t, e.kind), csvAmount(e.paise), stateName(t, e.state, mine: e.by == a.me), e.note ?? ''],
      ];
    }
    if (kind == ReportKind.sharedGroups) {
      final groups = ref.read(homeSharedProvider)?.groups ?? const <SharedGroup>[];
      return [
        [t.csvDate, t.kind, t.group, t.csvPaidBy, t.csvPaidTo, t.csvAmount, t.csvYourShare, t.status, t.csvNote],
        for (final g in groups) ...[
          for (final b in g.bills)
            [b.date, t.expense, g.name, memberName(t, g, b.payer), '', csvAmount(b.paise), csvAmount(b.shares[g.meId] ?? 0),
              b.voided ? t.removed : b.disputes.isNotEmpty ? t.underDispute : t.current, b.description ?? ''],
          for (final p in g.payments)
            [p.date, t.aPayment, g.name, memberName(t, g, p.payer), memberName(t, g, p.receiver), csvAmount(p.paise), '', payStateText(t, p.status), ''],
        ],
      ];
    }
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
      ] else ...[
        [t.csvDate, t.kind, t.group, t.csvPaidBy, t.csvPaidTo, t.csvAmount, t.csvNote],
        for (final e in events) [e.date, kindOf(e), e.group ?? '', e.person ?? t.you, e.kind == EventKind.payment ? e.other ?? t.you : '', csvAmount(e.amount ?? 0), e.text ?? ''],
      ],
    ];
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final t = context.t, messenger = ScaffoldMessenger.of(context);
    if (!await askSheet(context, title: t.exportCsv, body: t.exportWarning, yes: t.exportAnyway, no: t.cancel) || !context.mounted) return;
    File? file;
    var result = FileResult.failed;
    try {
      final content = csvOf(await _rows(context, ref));
      final folder = await ref.read(vaultProvider.notifier).workFolder();
      file = File(p.join(folder.path, 'samvahi-${kind.name}-${dayOf(ref.read(clockProvider)())}.csv'));
      file.writeAsStringSync(content, flush: true);
      result = await ref.read(deviceProvider).saveFile(file.path, p.basename(file.path));
    } on Exception {
      result = FileResult.failed;
    } finally {
      // The unencrypted copy inside the app is never left behind.
      if (file != null && file.existsSync()) file.deleteSync();
    }
    if (result != FileResult.cancelled) messenger.showSnackBar(SnackBar(content: Text(result == FileResult.done ? t.exported : t.exportFailed)));
  }
}
