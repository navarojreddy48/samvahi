import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/activity/records_query.dart';
import 'state.dart';
import 'ui.dart';

/// Warns about a similar entry. Returns true to save (BR-19: never blocks).
Future<bool> confirmNotDuplicate(BuildContext context, WidgetRef ref, {required Set<String> people, required int amount, required String date, String? except, bool isPayment = false, bool isExpense = false}) async {
  final debts = await ref.read(debtsProvider).watchAll().first, groups = await ref.read(groupsProvider).watchAll().first;
  final s = findSimilar(debts: debts, groups: groups, people: people, amount: amount, date: date, except: except, isPayment: isPayment, isExpense: isExpense);
  if (s == null || !context.mounted) return true;
  final t = context.t, now = ref.read(clockProvider)();
  return askSheet(
    context,
    title: t.duplicateTitle,
    body: t.duplicateBody,
    yes: t.saveAnyway,
    no: t.goBack,
    extra: [
      RowCard([
        InfoRow(
          icon: Icons.receipt_long_outlined,
          title: [s.name ?? t.you, if ((s.text ?? '').isNotEmpty) s.text!].join(', '),
          subtitle: [showDay(s.date, now), if (s.group != null) s.group!].join(', '),
          trailing: Amount(s.amount),
          tags: [if (s.group == null) Tag.private(context) else Tag.local(context)],
        ),
      ]),
      Soft(t.duplicateWhy),
    ],
  );
}
