import 'dart:math';

import '../money/paise.dart';

/// Calendar dates are kept as yyyy-MM-dd text, so a change of time zone never moves them (BR-05, SY-16).
String dayOf(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

DateTime dateOf(String day) => DateTime(int.parse(day.substring(0, 4)), int.parse(day.substring(5, 7)), int.parse(day.substring(8, 10)));

bool isDay(Object? v) => v is String && RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(v) && dayOf(dateOf(v)) == v;

int daysBetween(String a, String b) {
  DateTime utc(String d) => DateTime.utc(int.parse(d.substring(0, 4)), int.parse(d.substring(5, 7)), int.parse(d.substring(8, 10)));
  return utc(b).difference(utc(a)).inDays;
}

/// A transaction date can't be in the future; a due date can't be before it (BR-05).
void checkDates(String date, {required DateTime now, String? due}) {
  if (!isDay(date) || date.compareTo(dayOf(now)) > 0) throw const RuleRefused(RuleCode.futureDate);
  if (due != null && (!isDay(due) || due.compareTo(date) < 0)) throw const RuleRefused(RuleCode.dueBeforeDate);
}

const maxName = 60, maxNote = 500;

/// Trims text and replaces line breaks and control characters in names.
String checkText(String? v, {int max = maxName, bool required = true}) {
  final t = (v ?? '').replaceAll(max == maxNote ? RegExp(r'[\x00-\x09\x0B-\x1F\x7F]') : RegExp(r'[\x00-\x1F\x7F]'), ' ').trim();
  if (required && t.isEmpty) throw const RuleRefused(RuleCode.textRequired);
  if (t.length > max) throw const RuleRefused(RuleCode.textTooLong);
  return t;
}

/// Two entries are about the same person when their names match, ignoring case and spacing (BR-19).
/// A time of day kept as "HH:mm".
String clockOf(DateTime t) => '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';
bool isClock(String v) => RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(v);

String personKey(String name) => name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

final _random = Random.secure();

/// 128 random bits. Also the operation ID, so a repeated save has one effect (BR-06).
String newId() => List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
