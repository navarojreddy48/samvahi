import 'dart:convert';

import '../money/paise.dart';
import 'private_database.dart';

/// Shared by the debt and group repositories: every change is one transaction that also keeps the earlier version.
abstract class RecordWriter {
  RecordWriter(this.db, this.clock);
  final PrivateDatabase db;
  final DateTime Function() clock;
  int get nowMs => clock().millisecondsSinceEpoch;

  /// Runs [body] completely or not at all, and notes that private records changed (FR-63).
  Future<T> change<T>(Future<T> Function() body) => db.transaction(() async {
    final r = await body();
    await db.writeSetting('changedAt', '$nowMs');
    return r;
  });

  Future<void> keepVersion({required String id, required String parent, required String kind, required String action, required int version, required Map<String, Object?> content}) =>
      db.into(db.recordVersions).insert(RecordVersionsCompanion.insert(
        recordId: id,
        parentId: parent,
        kind: kind,
        action: action,
        version: version,
        content: jsonEncode(content),
        changedAt: nowMs,
      ));

  /// A repeated save with the same ID is harmless; the same ID with other content is refused (BR-06, BR-09).
  bool isRepeat(Object? existing, Object? wanted) {
    if (existing == null) return false;
    if (existing != wanted) throw const RuleRefused(RuleCode.reusedId);
    return true;
  }

  T found<T>(T? row) => row ?? (throw const RuleRefused(RuleCode.notFound));
}
