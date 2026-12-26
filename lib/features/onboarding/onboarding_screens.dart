import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/database/database_sets.dart';
import '../account/account.dart';

/// The open-ledger symbol, drawn from the same shapes as the app icon.
class LedgerMark extends StatelessWidget {
  const LedgerMark({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: const Size(72, 56), painter: _Mark(context.colors.primary, context.colors.primarySoft)));
}

class _Mark extends CustomPainter {
  const _Mark(this.dark, this.soft);
  final Color dark, soft;
  @override
  void paint(Canvas canvas, Size s) {
    Path page(double sign) {
      final x = s.width / 2 + sign * 2, w = sign * (s.width / 2 - 2);
      return Path()
        ..moveTo(x, s.height * .2)
        ..lineTo(x + w, s.height * .04)
        ..lineTo(x + w, s.height * .8)
        ..lineTo(x, s.height * .96)
        ..close();
    }

    canvas
      ..drawPath(page(-1), Paint()..color = dark)
      ..drawPath(page(1), Paint()..color = soft)
      ..drawPath(page(1), Paint()..color = dark..style = PaintingStyle.stroke..strokeWidth = 2.5);
  }

  @override
  bool shouldRepaint(_Mark old) => old.dark != dark;
}

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  /// Straight to Google. The line above the buttons is the age confirmation (18 or over).
  Future<void> _signIn(BuildContext context, WidgetRef ref) async {
    final router = GoRouter.of(context), prefs = ref.read(prefsProvider.notifier), account = ref.read(accountProvider.notifier);
    await prefs.set('adult', true);
    await prefs.set('welcomed', true);
    router.go('/home');
    unawaited(router.push('/settings/account'));
    await account.start();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    buttons: ref.watch(signInProvider) == null
        ? [FilledButton(onPressed: () => context.push('/welcome/age'), child: Text(context.t.getStarted))]
        : [
            FilledButton(onPressed: () => _signIn(context, ref), child: Text(context.t.signInGoogle)),
            OutlinedButton(onPressed: () => context.push('/welcome/age'), child: Text(context.t.continueGuest)),
          ],
    children: [
      const SizedBox(height: 40),
      const Align(alignment: Alignment.centerLeft, child: LedgerMark()),
      const SizedBox(height: Space.s),
      Semantics(header: true, child: Text(context.t.welcomeTitle, style: context.text.displaySmall!.copyWith(fontSize: 32, height: 40 / 32))),
      Text(context.t.welcomeBody, style: context.text.bodyLarge!.copyWith(color: context.colors.textSoft)),
      RowCard([
        InfoRow(icon: Icons.lock_outline, tone: Tone.confirmed, title: context.t.privateByDefault, subtitle: context.t.privateByDefaultBody),
        InfoRow(icon: Icons.cloud_off_outlined, tone: Tone.confirmed, title: context.t.worksOffline, subtitle: context.t.worksOfflineBody),
      ]),
      if (ref.watch(signInProvider) != null) Soft(context.t.welcomeChoice),
    ],
  );
}

class AgeScreen extends ConsumerWidget {
  const AgeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: context.t.ageTitle,
    buttons: [
      FilledButton(
        onPressed: () async {
          await ref.read(prefsProvider.notifier).set('adult', true);
          if (context.mounted) await context.push('/welcome/records');
        },
        child: Text(context.t.over18),
      ),
      OutlinedButton(
        onPressed: () async {
          await showSheet<void>(
            context,
            title: context.t.under18Title,
            children: (c) => [Text(c.t.under18Body)],
            buttons: (c) => [FilledButton(onPressed: () => Navigator.pop(c), child: Text(c.t.closeApp))],
          );
          await SystemNavigator.pop();
        },
        child: Text(context.t.under18),
      ),
    ],
    children: [
      Text(context.t.ageBody, style: context.text.bodyLarge),
      Panel(child: Text(context.t.ageNote, style: context.text.bodySmall)),
    ],
  );
}

class RecordsIntroScreen extends StatelessWidget {
  const RecordsIntroScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t.whereTitle,
      buttons: [FilledButton(onPressed: () => context.push('/welcome/lock'), child: Text(t.continueLabel))],
      children: [
        RowCard([
          InfoRow(icon: Icons.lock_outline, title: t.wherePrivate, subtitle: t.wherePrivateBody, tags: [Tag.private(context)]),
          InfoRow(icon: Icons.phone_android, title: t.whereLocal, subtitle: t.whereLocalBody, tags: [Tag.local(context)]),
          Consumer(
            builder: (_, ref, _) => ref.watch(signInProvider) == null
                ? InfoRow(icon: Icons.group_outlined, title: t.whereShared, subtitle: t.whereSharedBody, tags: [Tag(Icons.schedule, t.notYet)])
                : InfoRow(icon: Icons.group_outlined, title: t.whereShared, subtitle: t.whereSharedNow),
          ),
        ]),
        Note(Tone.pending, Icons.backup_outlined, t.onlyCopy, t.onlyCopyBody),
        Soft(t.whoCanOpen),
      ],
    );
  }
}

class LockSetupScreen extends ConsumerWidget {
  const LockSetupScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    Future<void> finish() async {
      await ref.read(prefsProvider.notifier).set('welcomed', true);
      if (context.mounted) context.go('/home');
    }

    return AppPage(
      title: t.lockSetupTitle,
      buttons: [
        FilledButton(
          onPressed: () async {
            if (await turnOnLock(context, ref)) await finish();
          },
          child: Text(t.turnOn),
        ),
        OutlinedButton(onPressed: finish, child: Text(t.notNow)),
      ],
      children: [
        EmptyState(Icons.fingerprint, t.lockSetupHead, t.lockSetupBody),
        Panel(child: Text(t.lockLimit, style: context.text.bodySmall)),
      ],
    );
  }
}

/// Turns the lock on only after it has worked once, so nobody is shut out.
Future<bool> turnOnLock(BuildContext context, WidgetRef ref) async {
  final t = context.t;
  if (!await ref.read(deviceProvider).canLock()) {
    if (context.mounted) context.say(t.noScreenLock);
    return false;
  }
  if (!await ref.read(lockProvider.notifier).confirmOwner(t.unlockReason)) return false;
  await ref.read(prefsProvider.notifier).set('lock', true);
  return true;
}

/// Covers everything while locked. Says nothing about the records behind it.
class LockedScreen extends ConsumerStatefulWidget {
  const LockedScreen({super.key});
  @override
  ConsumerState<LockedScreen> createState() => _LockedScreenState();
}

class _LockedScreenState extends ConsumerState<LockedScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  void _unlock() {
    if (mounted && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) ref.read(lockProvider.notifier).unlock(context.t.unlockReason);
  }

  @override
  Widget build(BuildContext context) => AppPage(
    buttons: [FilledButton(onPressed: () => ref.read(lockProvider.notifier).unlock(context.t.unlockReason), child: Text(context.t.unlock))],
    children: [const SizedBox(height: 120), EmptyState(Icons.lock_outline, context.t.lockedTitle, context.t.lockedBody)],
  );
}

class StartingScreen extends StatelessWidget {
  const StartingScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: CircularProgressIndicator(semanticsLabel: context.t.loading)));
}

class StoppedScreen extends ConsumerWidget {
  const StoppedScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: context.t.stoppedTitle,
    back: false,
    buttons: [FilledButton(onPressed: ref.read(vaultProvider.notifier).retry, child: Text(context.t.tryAgain))],
    children: [Note(Tone.error, Icons.gpp_bad_outlined, context.t.noEncryption, context.t.noEncryptionBody), Text(context.t.stoppedHelp)],
  );
}

class RecoveryScreen extends ConsumerWidget {
  const RecoveryScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, v = ref.watch(vaultProvider).value, reason = v is VaultRecovery ? v.reason : null;
    if (reason == RecoveryReason.newerVersion) {
      return AppPage(
        title: t.recoveryTitle,
        back: false,
        buttons: [FilledButton(onPressed: ref.read(vaultProvider.notifier).retry, child: Text(t.tryAgain))],
        children: [Note(Tone.error, Icons.update, t.nothingDeleted, t.recoveryNewer)],
      );
    }
    return AppPage(
      title: t.recoveryTitle,
      back: false,
      children: [
        Note(
          Tone.error,
          Icons.key_off_outlined,
          t.nothingDeleted,
          switch (reason) {
            RecoveryReason.keyMissing => t.recoveryKey,
            RecoveryReason.keyInvalid => t.recoveryKeyInvalid,
            RecoveryReason.unreadable => t.recoveryUnreadable,
            RecoveryReason.keyStoreError => t.recoveryStorage,
            RecoveryReason.busy => t.recoveryBusy,
            RecoveryReason.storageFull => t.recoveryFull,
            RecoveryReason.noAccess => t.recoveryAccess,
            RecoveryReason.ioError => t.recoveryIo,
            RecoveryReason.fileMissing || RecoveryReason.setMissing => t.recoveryMissing,
            RecoveryReason.damaged => t.recoveryDamaged,
            RecoveryReason.newerVersion || RecoveryReason.unknown || null => t.recoveryUnknown,
          },
        ),
        Heading(t.whatYouCanDo),
        RowCard([
          InfoRow(icon: Icons.refresh, tone: Tone.confirmed, title: t.tryAgain, subtitle: t.tryAgainBody, onTap: ref.read(vaultProvider.notifier).retry),
          InfoRow(icon: Icons.restore, tone: Tone.confirmed, title: t.restoreBackup, subtitle: t.restoreNeeds, onTap: () => context.go('/recovery/restore')),
          // Not offered for a problem that passes on its own.
          if (reason != RecoveryReason.busy && reason != RecoveryReason.storageFull) InfoRow(
            icon: Icons.add_circle_outline,
            title: t.startEmpty,
            subtitle: t.startEmptyBody,
            onTap: () async {
              if (!await askSheet(context, title: t.startEmptyTitle, body: t.startEmptyAsk, yes: t.startEmptyYes, no: t.goBack, danger: true)) return;
              await ref.read(vaultProvider.notifier).whileClosed((s) => s.buildSet(null));
            },
          ),
        ]),
        Soft(t.recoveryNote),
      ],
    );
  }
}
