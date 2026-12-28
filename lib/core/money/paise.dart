/// Money as whole paise. There is deliberately no conversion from or to double (BR-01).
library;

/// Highest single entry: ₹1,00,00,000 (BR-02).
const int maxEntry = 1000000000;

/// Highest accumulated total, far below the 64-bit limit (BR-08).
const int maxTotal = 1000000000000000;

/// A money rule refused an operation. [limit] is the highest amount that would be accepted, where that helps.
class RuleRefused implements Exception {
  const RuleRefused(this.code, {this.limit});
  final RuleCode code;
  final int? limit;
  @override
  String toString() => 'RuleRefused(${code.name})'; // Never includes the amount, because this may reach a log.
}

enum RuleCode {
  amountInvalid,
  amountTooSmall,
  amountTooLarge,
  totalTooLarge,
  moreThanOwed,
  belowRepaid,
  splitTooSmall,
  futureDate,
  dueBeforeDate,
  textRequired,
  textTooLong,
  notAMember,
  samePerson,
  duplicateName,
  reusedId,
  outdated,
  notFound,
}

/// Reads typed rupees digit by digit. Rejects more than two decimals instead of rounding (BR-03), and commas that
/// don't form Indian or international groups, so that a decimal comma such as 1,25 is never read as 125.
/// A sum such as 250+120-20 is added up; only its result has to be an amount.
int parseRupees(String text) {
  final typed = text.trim().replaceFirst(RegExp('^₹ ?'), '');
  final parts = typed.split(RegExp(r'[+\-−]')), signs = [for (final m in RegExp(r'[+\-−]').allMatches(typed)) m[0] == '+' ? 1 : -1];
  if (parts.length > 50) throw const RuleRefused(RuleCode.amountInvalid);
  var total = 0;
  for (final (i, part) in parts.indexed) {
    total += (i == 0 ? 1 : signs[i - 1]) * _rupees(part.trim());
  }
  return checkEntry(total);
}

int _rupees(String text) {
  final m = RegExp(r'^(\d{1,2}(?:,\d{2})*,\d{3}|\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?$').firstMatch(text);
  if (m == null) throw const RuleRefused(RuleCode.amountInvalid);
  final rupees = m[1]!.replaceAll(',', '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (rupees.length > 9) throw const RuleRefused(RuleCode.amountTooLarge, limit: maxEntry);
  return int.parse(rupees) * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
}

/// Confirms that one entry is from ₹0.01 to ₹1,00,00,000.
int checkEntry(int paise) {
  if (paise < 1) throw const RuleRefused(RuleCode.amountTooSmall);
  if (paise > maxEntry) throw const RuleRefused(RuleCode.amountTooLarge, limit: maxEntry);
  return paise;
}

/// Confirms that a running total stays inside BR-08.
int checkTotal(int paise) => paise.abs() > maxTotal ? throw const RuleRefused(RuleCode.totalTooLarge) : paise;

/// Indian grouping, for example ₹12,34,567.00. Never signed: the words beside it say the direction.
String formatRupees(int paise) => '₹${plainRupees(paise)}';

String plainRupees(int paise) {
  final n = paise.abs(), whole = (n ~/ 100).toString(), last = whole.length > 3 ? whole.length - 3 : 0;
  final head = whole.substring(0, last).replaceAllMapped(RegExp(r'\B(?=(\d\d)+$)'), (_) => ',');
  return '${head.isEmpty ? '' : '$head,'}${whole.substring(last)}.${(n % 100).toString().padLeft(2, '0')}';
}
