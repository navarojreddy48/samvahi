import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/state.dart';
import '../../app/ui.dart';
import '../../core/database/backup_file.dart';
import '../../core/database/database_sets.dart';
import '../../core/security/device.dart';
import '../activity/activity_screen.dart' show recordsProvider;
import 'backup_service.dart';

String daysAgo(BuildContext c, DateTime? at, DateTime now) {
  if (at == null) return c.t.never;
  final d = DateTime(now.year, now.month, now.day).difference(DateTime(at.year, at.month, at.day)).inDays;
  return d <= 0 ? c.t.todayWord : c.t.daysAgo(d);
}

/// Plain words for anything that can go wrong with a backup. The records are unchanged in every case.
(String, String) backupError(BuildContext c, Object e) => switch (e) {
  BackupRefused(problem: BackupProblem.wrongPassphrase || BackupProblem.damaged) => (c.t.cantOpenBackup, c.t.wrongPassphrase),
  BackupRefused(problem: BackupProblem.newerFormat) => (c.t.cantOpenBackup, c.t.newerBackup),
  BackupRefused() => (c.t.cantOpenBackup, c.t.notABackup),
  NotEnoughSpace(:final megabytes) => (c.t.notEnoughSpace, c.t.freeUp(megabytes)),
  _ => (c.t.didntWork, c.t.didntWorkBody),
};

class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, now = ref.watch(clockProvider)(), prefs = ref.watch(prefsProvider), last = prefs.lastBackup, changed = ref.watch(changedAtProvider).value;
    final restored = prefs.restoredSinceBackup, covered = prefs.coveredUntil;
    final changedSince = changed != null && covered != null && changed > covered.millisecondsSinceEpoch;
    return AppPage(
      title: t.backup,
      secure: true,
      buttons: [FilledButton(onPressed: () => context.push('/settings/backup/new'), child: Text(t.backUpNow))],
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.lastBackup, style: context.text.bodySmall),
              Text(last == null && restored ? t.noneSinceRestore : daysAgo(context, last, now), style: context.text.headlineSmall),
              Text(
                switch (last) {
                  null when restored => changedSince ? t.restoredCopyChanged : t.restoredCopy,
                  null => t.neverBody,
                  final d when restored => t.madeOnRestored(showDate(d, now)),
                  final d => changedSince ? t.madeOnChanged(showDate(d, now)) : t.madeOnSame(showDate(d, now)),
                },
                style: context.text.bodySmall,
              ),
            ],
          ),
        ),
        RowCard([
          if (prefs.restoredAt != null && prefs.restoredFrom != null) InfoRow(icon: Icons.history, title: t.lastRestore, subtitle: t.lastRestoreBody(showDate(prefs.restoredAt!, now), showDate(prefs.restoredFrom!, now))),
          InfoRow(icon: Icons.restore, title: t.restoreBackup, onTap: () => context.push('/settings/backup/restore')),
          InfoRow(icon: Icons.inventory_2_outlined, title: t.safetyBackups, subtitle: t.onlyOnThisPhone, onTap: () => context.push('/settings/backup/safety')),
          SwitchRow(title: t.remindOld, subtitle: t.afterDays(backupDueDays), value: prefs.backupReminders, onChanged: (v) => ref.read(prefsProvider.notifier).set('backupReminders', v)),
        ]),
        Heading(t.whatsIncluded),
        Soft(t.whatsIncludedBody),
      ],
    );
  }
}

/// Never kept as a draft, and never offered to the keyboard for learning.
class PassField extends StatelessWidget {
  const PassField(this.controller, this.label, {super.key, required this.show, this.helper, this.error, this.onChanged});
  final TextEditingController controller;
  final String label;
  final bool show;
  final String? helper, error;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    obscureText: !show,
    enableSuggestions: false,
    autocorrect: false,
    onChanged: onChanged,
    decoration: InputDecoration(labelText: label, helperText: helper, errorText: error),
  );
}

class NewBackupScreen extends ConsumerStatefulWidget {
  const NewBackupScreen({super.key});
  @override
  ConsumerState<NewBackupScreen> createState() => _NewBackupState();
}

class _NewBackupState extends ConsumerState<NewBackupScreen> {
  final one = TextEditingController(), two = TextEditingController();
  bool show = false, working = false, tried = false;
  (BackupSummary, String)? done;
  Object? failure;

  @override
  void dispose() {
    one.dispose();
    two.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    if (working) return;
    setState(() {
      tried = true;
      failure = null;
    });
    if (strengthOf(one.text) == Strength.short || one.text != two.text) return;
    setState(() => working = true);
    File? file;
    try {
      final at = ref.read(clockProvider)();
      final (f, summary) = await ref.read(backupServiceProvider).make(one.text);
      file = f;
      final name = p.basename(f.path), result = await ref.read(deviceProvider).saveFile(f.path, name);
      if (result == FileResult.failed) throw const FileSystemException('save');
      if (result == FileResult.done) {
        await ref.read(prefsProvider.notifier).set('lastBackup', at.millisecondsSinceEpoch);
        one.clear();
        two.clear();
        if (mounted) setState(() => done = (summary, name));
      }
    } on Object catch (e) {
      if (mounted) setState(() => failure = e);
    } finally {
      if (file != null && file.existsSync()) file.deleteSync();
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (done case (final s, final name)) {
      return AppPage(
        title: t.backup,
        close: true,
        secure: true,
        buttons: [FilledButton(onPressed: () => context.pop(), child: Text(t.done))],
        children: [
          EmptyState(Icons.task_alt, t.backupMade, t.recordCounts(s.entries, s.groups)),
          RowCard([InfoRow(icon: Icons.insert_drive_file_outlined, title: name, subtitle: t.savedWhere)]),
        ],
      );
    }
    final s = strengthOf(one.text);
    final (word, icon, tone) = switch (s) {
      Strength.short => (t.tooShort, Icons.error_outline, Tone.error),
      Strength.weak => (t.weak, Icons.warning_amber, Tone.pending),
      Strength.fair => (t.fair, Icons.check, Tone.neutral),
      Strength.strong => (t.strong, Icons.check_circle_outline, Tone.confirmed),
    };
    return PopScope(
      canPop: !working,
      child: AppPage(
        title: t.choosePass,
        secure: true,
        buttons: [FilledButton(onPressed: working ? null : _make, child: Text(working ? t.makingBackup : t.chooseWhere))],
        children: [
          // One child, so that the strength label never moves the next field to a new place and rebuilds it.
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PassField(one, t.passphrase, show: show, helper: t.passHelp, error: tried && s == Strength.short ? t.passShort(minPassphrase) : null, onChanged: (_) => setState(() {})),
          if (one.text.isNotEmpty) Align(alignment: Alignment.centerLeft, child: Semantics(liveRegion: true, child: Tag(icon, '$word, ${t.characters(one.text.length)}', tone: tone))),
          ]),
          PassField(two, t.typeAgain, show: show, error: tried && s != Strength.short && one.text != two.text ? t.passDiffer : null, onChanged: (_) => setState(() {})),
          RowCard([SwitchRow(title: t.showPass, subtitle: t.showPassBody, value: show, onChanged: (v) => setState(() => show = v))]),
          if (failure != null) Note(Tone.error, Icons.error_outline, backupError(context, failure!).$1, backupError(context, failure!).$2),
          Note(Tone.error, Icons.key_outlined, t.cantRecover, t.cantRecoverBody),
        ],
      ),
    );
  }
}

/// All restore steps in one screen, so the passphrase and the file never leave its memory and folder.
class RestoreScreen extends ConsumerStatefulWidget {
  const RestoreScreen({super.key});
  @override
  ConsumerState<RestoreScreen> createState() => _RestoreState();
}

class _RestoreState extends ConsumerState<RestoreScreen> {
  final pass = TextEditingController();
  File? file;
  bool show = false, busy = false, finished = false, stopping = false;
  BackupSummary? summary;
  (int, int, int)? now;
  RestoreStage? stage;
  Object? failure;

  @override
  void dispose() {
    pass.dispose();
    if (file != null && file!.existsSync()) file!.deleteSync();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      await work();
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          failure = e;
          stage = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _choose() => _run(() async {
    final to = File(p.join((await ref.read(vaultProvider.notifier).workFolder()).path, 'opened.lbk'));
    final r = await ref.read(deviceProvider).openFile(to.path);
    if (r == FileResult.failed) throw const BackupRefused(BackupProblem.notABackup);
    if (r == FileResult.done && mounted) setState(() => file = to);
  });

  Future<void> _check() => _run(() async {
    final s = await ref.read(backupServiceProvider).check(file!, pass.text);
    final n = ref.read(vaultProvider).value is VaultOpen ? await ref.read(recordsProvider).counts(s.createdAt) : null;
    if (mounted) {
      setState(() {
        summary = s;
        now = n;
      });
    }
  });

  Future<void> _restore() async {
    final t = context.t;
    stopping = false;
    if (!await askSheet(context, title: t.replaceAsk, body: now == null ? t.replaceLocked : t.replaceBody, yes: t.replace, danger: true)) return;
    await _run(() async {
      await ref.read(backupServiceProvider).restore(file!, pass.text, summary!, (s) {
        if (mounted) setState(() => stage = s);
      }, stopped: () => stopping);
      pass.clear();
      if (mounted) setState(() => finished = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, s = summary, today = ref.watch(clockProvider)();
    if (finished) {
      return AppPage(
        title: t.restore,
        back: false,
        secure: true,
        buttons: [FilledButton(onPressed: () => context.go('/home'), child: Text(t.done))],
        children: [
          EmptyState(Icons.task_alt, t.restored, '${t.recordCounts(s!.entries, s.groups)}. ${t.madeOn(showDate(s.createdAt, today))}'),
          Note(Tone.neutral, Icons.inventory_2_outlined, t.safetyKept, t.safetyKeptBody),
        ],
      );
    }
    if (stage != null) {
      const all = RestoreStage.values;
      final labels = [t.stageSafety, t.stageBuilding, t.stageSwitching], canStop = stage != RestoreStage.switching;
      return PopScope(
        canPop: false,
        child: AppPage(
          title: t.restoring,
          back: false,
          secure: true,
          buttons: [if (canStop) OutlinedButton(onPressed: stopping ? null : () => setState(() => stopping = true), child: Text(stopping ? t.stoppingRestore : t.stopRestore))],
          children: [
            Semantics(liveRegion: true, child: Text(t.stepOf(stage!.index + 1, labels.length))),
            LinearProgressIndicator(semanticsLabel: t.restoring),
            RowCard([
              for (final (i, l) in labels.indexed)
                InfoRow(icon: all.indexOf(stage!) > i ? Icons.check_circle_outline : (stage!.index == i ? Icons.sync : Icons.circle_outlined), tone: all.indexOf(stage!) > i ? Tone.confirmed : Tone.neutral, title: l),
            ]),
            Semantics(liveRegion: true, child: Text(canStop ? t.canStop : t.cantStop)),
            Soft(t.powerNote),
          ],
        ),
      );
    }
    final stopped = failure is RestoreStopped, error = failure == null || stopped ? null : backupError(context, failure!);
    if (s != null) {
      return AppPage(
        title: t.beforeRestore,
        secure: true,
        buttons: [
          FilledButton(onPressed: busy ? null : _restore, child: Text(t.restore)),
          OutlinedButton(onPressed: () => context.pop(), child: Text(t.cancel)),
        ],
        children: [
          if (error != null) Note(Tone.error, Icons.error_outline, error.$1, error.$2),
          if (stopped) Note(Tone.neutral, Icons.do_not_disturb_on_outlined, t.restoreStopped, t.restoreStoppedBody),
          RowCard([
            InfoRow(icon: Icons.insert_drive_file_outlined, tone: Tone.confirmed, title: t.inBackup, subtitle: '${t.madeOn(showDate(s.createdAt, today))}. ${t.recordCounts(s.entries, s.groups)}'),
            InfoRow(icon: Icons.smartphone, title: t.onPhoneNow, subtitle: now == null ? t.phoneLocked : t.recordCounts(now!.$1, now!.$2)),
          ]),
          if (now != null && now!.$3 > 0) Note(Tone.error, Icons.history, t.newerLeave(now!.$3), t.newerLeaveBody),
          Soft(t.neverMixes),
        ],
      );
    }
    return AppPage(
      title: t.restoreBackup,
      secure: true,
      buttons: [FilledButton(onPressed: busy || file == null || pass.text.isEmpty ? null : _check, child: Text(busy ? t.checking : t.checkBackup))],
      children: [
        RowCard([InfoRow(icon: Icons.insert_drive_file_outlined, title: file == null ? t.chooseFile : t.fileChosen, subtitle: t.chooseFileBody, onTap: busy ? null : _choose)]),
        PassField(pass, t.passphrase, show: show, onChanged: (_) => setState(() {})),
        RowCard([SwitchRow(title: t.showPass, subtitle: t.showPassBody, value: show, onChanged: (v) => setState(() => show = v))]),
        if (error != null) Semantics(liveRegion: true, child: Note(Tone.error, Icons.error_outline, error.$1, '${error.$2} ${t.nothingChanged}')),
      ],
    );
  }
}

final safetySetsProvider = FutureProvider.autoDispose<List<SafetySet>>((ref) async {
  ref.watch(vaultProvider);
  return (await ref.read(vaultProvider.notifier).sets()).safetySets();
});

class SafetyScreen extends ConsumerWidget {
  const SafetyScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, now = ref.watch(clockProvider)();
    return AppPage(
      title: t.safetyBackups,
      secure: true,
      children: [
        Loaded(
          ref.watch(safetySetsProvider),
          (all) => all.isEmpty
              ? EmptyState(Icons.inventory_2_outlined, t.noSafety, t.noSafetyBody)
              : RowCard([
                  for (final s in all)
                    InfoRow(
                      icon: s.hasKey ? Icons.inventory_2_outlined : Icons.key_off_outlined,
                      title: s.hasKey ? t.keptOn(showDate(s.replacedAt, now)) : t.lockedFile,
                      subtitle: '${showTime(s.replacedAt)}, ${(s.bytes / (1 << 20)).toStringAsFixed(1)} MB',
                      onTap: () => _options(context, ref, s),
                    ),
                ]),
        ),
        Note(Tone.pending, Icons.smartphone, t.onlyOnThisPhone, t.safetyNote),
        Soft(t.safetyUntil),
      ],
    );
  }

  Future<void> _options(BuildContext context, WidgetRef ref, SafetySet s) async {
    final t = context.t;
    final pick = await showSheet<String>(
      context,
      title: s.hasKey ? t.keptOn(showDate(s.replacedAt, ref.read(clockProvider)())) : t.lockedFile,
      children: (c) => [
        RowCard([
          if (s.hasKey) InfoRow(icon: Icons.restore, title: t.goBackToIt, subtitle: t.goBackToItBody, onTap: () => Navigator.pop(c, 'back')),
          InfoRow(icon: Icons.delete_forever_outlined, tone: Tone.error, title: t.deleteForever, subtitle: t.cantUndo, onTap: () => Navigator.pop(c, 'delete')),
        ]),
      ],
    );
    if (!context.mounted || pick == null) return;
    try {
      if (pick == 'back') {
        if (!await askSheet(context, title: t.replaceAsk, body: t.replaceBody, yes: t.replace, danger: true)) return;
        await ref.read(backupServiceProvider).goBackTo(s.name);
        if (context.mounted) context.say(t.restored);
      } else {
        if (!await askSheet(context, title: t.deleteSafetyAsk, body: s.hasKey ? t.deleteSafetyBody : t.deleteLockedBody, yes: t.deleteForever, no: t.keepIt, danger: true)) return;
        final vault = ref.read(vaultProvider.notifier), sets = await vault.sets();
        await vault.alone(() => sets.deleteSafetySet(s.name));
        ref.invalidate(safetySetsProvider);
      }
    } on Object catch (e) {
      if (context.mounted) context.say(backupError(context, e).$2);
    }
  }
}
