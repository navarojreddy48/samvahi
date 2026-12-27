/// Report figures and the spreadsheet file. No widgets.
library;

import '../debts/debts_repository.dart';

/// Text a spreadsheet would run as a formula gets a leading apostrophe (FR-45), and every cell is quoted.
String csvCell(String value) {
  final safe = RegExp(r'^(\s*[=+\-@＝＋－＠]|[\t\r\n])').hasMatch(value) ? "'$value" : value;
  return '"${safe.replaceAll('"', '""')}"';
}

/// With a byte order mark, so that spreadsheet programs read names in any script.
String csvOf(Iterable<List<String>> rows) => '\uFEFF${[for (final r in rows) r.map(csvCell).join(',')].join('\r\n')}\r\n';

/// A plain number of rupees, from whole paise.
String csvAmount(int paise) => '${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}';

typedef PersonTotal = ({String name, int lent, int borrowed});

/// What is still open with each person, after [setOffBothWays] has cancelled money going both ways.
List<PersonTotal> byPerson(Iterable<DebtSummary> debts, String Function(String name) key) {
  final totals = <String, PersonTotal>{};
  for (final d in debts.where((d) => d.left > 0)) {
    final k = key(d.debt.person), t = totals[k] ?? (name: d.debt.person, lent: 0, borrowed: 0);
    totals[k] = (name: t.name, lent: t.lent + (d.debt.lent ? d.left : 0), borrowed: t.borrowed + (d.debt.lent ? 0 : d.left));
  }
  return totals.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}
