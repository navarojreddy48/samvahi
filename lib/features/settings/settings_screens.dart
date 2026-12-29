import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account.dart';
import '../../app/state.dart';
import '../../app/theme.dart';
import '../../app/ui.dart';
import '../../core/database/database_sets.dart';
import '../activity/activity_screen.dart' show recordsProvider;
import '../backup/backup_screens.dart';
import '../backup/cloud_backup.dart';
import '../onboarding/onboarding_screens.dart' show turnOnLock;
import '../update/update_card.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, account = ref.watch(accountProvider), notifier = ref.read(accountProvider.notifier);
    final email = account.value?.email, failed = account.hasError || (account.value?.failed ?? false);
    return AppPage(
      title: t.account,
      children: [
        Soft(t.accountSends),
        if (email != null)
          RowCard([
            InfoRow(icon: Icons.account_circle_outlined, title: t.signedIn, subtitle: email),
            if (account.value?.profile == Profile.ready) InfoRow(icon: Icons.edit_outlined, title: t.yourName, subtitle: t.yourNameBody, onTap: () => showDialog<void>(context: context, builder: (_) => const _NameDialog())),
          ]),
        if (account.value?.unavailable ?? false) Text(t.accountUnavailable, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (failed) Text(email == null ? t.signInFailed : t.serverFailed, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (account.value?.ended ?? false) Text(t.sessionEnded, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (account.value?.othersSignedOut case final n?) Text(t.otherDevicesSignedOut(n)),
        if (account.isLoading)
          const Center(child: CircularProgressIndicator())
        else if (email == null)
          FilledButton(onPressed: account.hasError ? () => ref.invalidate(accountProvider) : notifier.start, child: Text(account.hasError ? t.tryAgain : t.signInGoogle))
        else ...[
          if (account.value?.profile == Profile.needed) const _ProfileForm(),
          if (account.value?.profile == Profile.ready) const _BackupState(),
          if (account.value?.profile == Profile.ready) OutlinedButton(onPressed: notifier.signOutOthers, child: Text(t.signOutOthers)),
          if (account.value?.profile == Profile.unknown && !(account.value?.unavailable ?? false))
            OutlinedButton(onPressed: () => ref.invalidate(accountProvider), child: Text(t.tryAgain)),
          OutlinedButton(onPressed: notifier.signOut, child: Text(t.signOut)),
          if (account.value?.profile == Profile.ready)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => _delete(context, notifier),
              child: Text(t.deleteAccount),
            ),
        ],
      ],
    );
  }
}

Future<void> _delete(BuildContext context, AccountNotifier notifier) async {
  final t = context.t, messenger = ScaffoldMessenger.of(context);
  if (!await askSheet(context, title: t.deleteAccount, body: t.deleteAccountBody, yes: t.deleteAccountYes, no: t.cancel, danger: true)) return;
  final problem = await notifier.deleteAccount();
  messenger.showSnackBar(SnackBar(
    content: Text(switch (problem) {
      null => t.accountDeleted,
      'REAUTH_REQUIRED' => t.signInAgainToDelete,
      'UNSENT' => t.sendUnsentFirst,
      _ => t.serverFailed,
    }),
  ));
}

class _NameDialog extends ConsumerStatefulWidget {
  const _NameDialog();
  @override
  ConsumerState<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends ConsumerState<_NameDialog> {
  final _name = TextEditingController();
  bool _busy = false, _failed = false;

  @override
  void initState() {
    super.initState();
    // The present name is filled in when the server can be reached, unless the person has started typing.
    ref.read(accountProvider.notifier).myName().then((name) {
      if (mounted && name != null && _name.text.isEmpty) setState(() => _name.text = name);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final t = context.t, messenger = ScaffoldMessenger.of(context), saved = await ref.read(accountProvider.notifier).rename(_name.text);
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _busy = false;
        _failed = true;
      });
      return;
    }
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(t.nameSaved)));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      scrollable: true,
      title: Text(t.yourName),
      content: TextField(controller: _name, maxLength: 60, decoration: InputDecoration(labelText: t.displayName, errorText: _failed ? t.serverFailed : null, errorMaxLines: 3), onChanged: (_) => setState(() => _failed = false)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
        FilledButton(onPressed: _busy || _name.text.trim().isEmpty ? null : _save, child: Text(t.save)),
      ],
    );
  }
}

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm();
  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  final _name = TextEditingController();
  bool _adult = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, ready = _adult && _name.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        Soft(t.profileIntro),
        TextField(controller: _name, maxLength: 60, decoration: InputDecoration(labelText: t.displayName), onChanged: (_) => setState(() {})),
        CheckboxListTile(value: _adult, title: Text(t.adultConfirm), controlAffinity: ListTileControlAffinity.leading, contentPadding: EdgeInsets.zero, onChanged: (v) => setState(() => _adult = v ?? false)),
        FilledButton(onPressed: ready ? () => ref.read(accountProvider.notifier).register(_name.text, adult: _adult) : null, child: Text(t.saveProfile)),
      ],
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, prefs = ref.watch(prefsProvider);
    return AppPage(
      title: t.settings,
      children: [
        Heading(t.onThisPhone),
        RowCard([
          InfoRow(icon: Icons.backup_outlined, title: t.backup, subtitle: '${t.lastBackup}: ${daysAgo(context, prefs.lastBackup, ref.watch(clockProvider)())}', onTap: () => context.push('/settings/backup')),
          InfoRow(icon: Icons.lock_outline, title: t.privacyTitle, onTap: () => context.push('/settings/privacy')),
          InfoRow(icon: Icons.notifications_outlined, title: t.notifications, onTap: () => context.push('/settings/notifications')),
          InfoRow(icon: Icons.palette_outlined, title: t.appearance, subtitle: _themes(context)[prefs.theme], onTap: () => context.push('/settings/appearance')),
        ]),
        if (ref.watch(signInProvider) != null)
          RowCard([InfoRow(icon: Icons.account_circle_outlined, title: t.account, subtitle: t.developmentOnly, onTap: () => context.push('/settings/account'))]),
        Heading(t.about),
        const CheckForUpdates(),
        RowCard([
          InfoRow(icon: Icons.help_outline, title: t.help, onTap: () => context.push('/settings/help')),
          InfoRow(icon: Icons.gavel_outlined, title: t.legal, onTap: () => context.push('/settings/legal')),
        ]),
        Soft(t.tagline),
      ],
    );
  }
}

Map<String, String> _themes(BuildContext c) => {'system': c.t.samePhone, 'light': c.t.light, 'dark': c.t.dark};

final keyProtectionProvider = FutureProvider.autoDispose<String>((ref) => ref.watch(deviceProvider).keyProtection());

class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, prefs = ref.watch(prefsProvider), set = ref.read(prefsProvider.notifier).set, old = (ref.watch(sdkProvider).value ?? 33) < 33;
    final after = {0: t.atOnce, 60: t.oneMinute, 300: t.fiveMinutes};
    return AppPage(
      title: t.privacyTitle,
      children: [
        RowCard([
          SwitchRow(title: t.hideAmounts, subtitle: t.hideAmountsBody, value: prefs.hidden, onChanged: (v) => set('hidden', v)),
          SwitchRow(
            title: t.appLock,
            subtitle: t.appLockBody,
            value: prefs.lock,
            onChanged: (v) async {
              if (v) {
                await turnOnLock(context, ref);
              } else if (await ref.read(lockProvider.notifier).confirmOwner(t.unlockReason)) {
                await set('lock', false);
              }
            },
          ),
          if (prefs.lock)
            Padding(
              padding: const EdgeInsets.all(Space.l),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t.lockAfter, style: context.text.titleSmall), Choice<int>(value: prefs.lockAfter, options: after, onChanged: (v) => set('lockAfter', v))]),
            ),
        ]),
        RowCard([
          InfoRow(icon: Icons.view_carousel_outlined, title: t.recentApps, subtitle: old ? t.recentOld : t.recentNew),
          InfoRow(icon: Icons.no_photography_outlined, title: t.screenshots, subtitle: old ? t.screenshotsOld : t.screenshotsNew),
          InfoRow(
            icon: Icons.memory,
            title: t.keyProtection,
            subtitle: switch (ref.watch(keyProtectionProvider).value) {
              'strongbox' => t.keyStrongBox,
              'hardware' => t.keyHardware,
              'software' => t.keySoftware,
              _ => t.keyUnknown,
            },
          ),
        ]),
        Heading(t.cantDo),
        Soft(t.cantDoBody),
        RowCard([InfoRow(icon: Icons.delete_forever_outlined, tone: Tone.error, title: t.eraseTitle, subtitle: t.eraseSub, onTap: () => showSheet<void>(context, title: t.eraseAsk, children: (_) => const [_Erase()]))]),
      ],
    );
  }
}

class _Erase extends ConsumerStatefulWidget {
  const _Erase();
  @override
  ConsumerState<_Erase> createState() => _EraseState();
}

class _EraseState extends ConsumerState<_Erase> with SaveOnce {
  final word = TextEditingController();
  bool safety = false;
  late final counts = ref.read(recordsProvider).counts();

  @override
  void dispose() {
    word.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t, kept = ref.watch(safetySetsProvider).value ?? const <SafetySet>[], ready = word.text.trim() == t.eraseWord;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        FutureBuilder(future: counts, builder: (_, s) => Text(s.hasData ? t.eraseBody(t.recordCounts(s.data!.$1, s.data!.$2)) : t.loading)),
        Note(
          Tone.pending,
          Icons.backup_outlined,
          '${t.lastBackup}: ${daysAgo(context, ref.watch(prefsProvider).lastBackup, ref.watch(clockProvider)())}',
          t.copiesRemainBody,
          action: t.backUpFirst,
          onAction: () {
            Navigator.pop(context);
            context.push('/settings/backup/new');
          },
        ),
        if (kept.isNotEmpty) RowCard([SwitchRow(title: t.eraseSafety, subtitle: t.eraseSafetyBody(kept.length), value: safety, onChanged: (v) => setState(() => safety = v))]),
        WordsField(word, t.typeErase(t.eraseWord), onChanged: (_) => setState(() {})),
        FilledButton(
          style: dangerStyle(context),
          onPressed: !ready || saving
              ? null
              : () async {
                  final done = await save(() async {
                    await ref.read(recordsProvider).eraseAll();
                    if (!safety) return;
                    final vault = ref.read(vaultProvider.notifier), sets = await vault.sets();
                    await vault.alone(() async {
                      for (final s in kept) {
                        await sets.deleteSafetySet(s.name);
                      }
                    });
                  });
                  if (!done || !context.mounted) return;
                  context.say(t.erased);
                  Navigator.pop(context);
                },
          child: Text(t.erase),
        ),
        OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
      ],
    );
  }
}

final notificationsAllowedProvider = FutureProvider.autoDispose<bool>((ref) => ref.watch(schedulerProvider).allowed());

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, prefs = ref.watch(prefsProvider), set = ref.read(prefsProvider.notifier).set;
    return AppPage(
      title: t.notifications,
      children: [
        if (ref.watch(notificationsAllowedProvider).value == false)
          Note(
            Tone.neutral,
            Icons.notifications_off_outlined,
            t.androidBlocks,
            t.androidBlocksBody,
            action: t.allow,
            onAction: () async {
              if (!await ref.read(schedulerProvider).requestPermission()) await ref.read(deviceProvider).openNotificationSettings();
              ref.invalidate(notificationsAllowedProvider);
            },
          ),
        RowCard([
          SwitchRow(title: t.debtReminders, value: prefs.debtReminders, onChanged: (v) => set('debtReminders', v)),
          SwitchRow(title: t.backupReminders, value: prefs.backupReminders, onChanged: (v) => set('backupReminders', v)),
        ]),
        if (ref.watch(signInProvider) != null && ref.watch(accountProvider).value?.email != null) ...[
          Heading(t.sharedActivity),
          RowCard([
            for (final (kind, title) in [('changes', t.notifyChanges), ('disputes', t.notifyDisputes), ('payments', t.notifyPayments)])
              SwitchRow(
                title: title,
                value: prefs.notifies(kind),
                onChanged: (v) async {
                  await set('notify.$kind', v);
                  await ref.read(accountProvider.notifier).sendMuted();
                },
              ),
          ]),
        ],
        Soft(t.noNames),
      ],
    );
  }
}

class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, prefs = ref.watch(prefsProvider), set = ref.read(prefsProvider.notifier).set;
    return AppPage(
      title: t.appearance,
      children: [
        Choice<String>(value: prefs.theme, options: _themes(context), onChanged: (v) => set('theme', v)),
        RowCard([
          SwitchRow(title: t.reduceTransparency, subtitle: t.reduceTransparencyBody, value: prefs.solid, onChanged: (v) => set('solid', v)),
          SwitchRow(title: t.reduceMotion, subtitle: t.reduceMotionBody, value: prefs.still, onChanged: (v) => set('still', v)),
        ]),
      ],
    );
  }
}

Map<String, (String, String)> _topics(BuildContext c) => {
  'words': (c.t.helpWords, c.t.helpWordsBody),
  'recorded': (c.t.helpProof, c.t.helpProofBody),
  'lost-phone': (c.t.helpLost, c.t.helpLostBody),
  'new-phone': (c.t.helpNew, c.t.helpNewBody),
  'passphrase': (c.t.helpPass, c.t.helpPassBody),
  'google': (c.t.helpGoogle, c.t.helpGoogleBody),
};

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  @override
  Widget build(BuildContext context) => AppPage(
    title: context.t.help,
    children: [RowCard([for (final e in _topics(context).entries) InfoRow(title: e.value.$1, onTap: () => context.push('/settings/help/${e.key}'))])],
  );
}

class HelpTopicScreen extends StatelessWidget {
  const HelpTopicScreen(this.topic, {super.key});
  final String topic;
  @override
  Widget build(BuildContext context) {
    final (title, body) = _topics(context)[topic] ?? (context.t.help, '');
    return AppPage(title: title, children: [for (final p in body.split('\n')) Text(p, style: context.text.bodyLarge)]);
  }
}

/// The published pages, from this project's own repository.
const privacyPage = 'https://navarojreddy48.github.io/samvahi/privacy.html';
const deleteAccountPage = 'https://navarojreddy48.github.io/samvahi/delete-account.html';

class LegalScreen extends ConsumerWidget {
  const LegalScreen({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref, String page) async {
    final say = ScaffoldMessenger.of(context), sorry = context.t.pageNotOpened(page);
    if (!await ref.read(deviceProvider).openPage(page)) say.showSnackBar(SnackBar(content: Text(sorry)));
  }

  void _terms(BuildContext context) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: Text(c.t.terms),
      content: Text(c.t.termsBody),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(MaterialLocalizations.of(c).closeButtonLabel))],
    ),
  );
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    return AppPage(
      title: t.legal,
      children: [
        RowCard([
          InfoRow(icon: Icons.privacy_tip_outlined, title: t.privacyPolicy, subtitle: t.opensInBrowser, onTap: () => _open(context, ref, privacyPage)),
          InfoRow(icon: Icons.description_outlined, title: t.terms, onTap: () => _terms(context)),
          InfoRow(icon: Icons.person_remove_outlined, title: t.deleteAccountPage, subtitle: t.opensInBrowser, onTap: () => _open(context, ref, deleteAccountPage)),
          InfoRow(title: t.licences, onTap: () => showLicensePage(context: context, applicationName: t.appName)),
        ]),
        Soft(t.legalNote),
      ],
    );
  }
}

/// Whether this account's own records are saved on the server too.
class _BackupState extends ConsumerWidget {
  const _BackupState();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, state = ref.watch(cloudProvider), problem = state.problem;
    final said = switch (problem) {
      'offline' => t.cloudOffline,
      'newer' => t.cloudNewer,
      'large' => t.cloudLarge,
      'conflict' => t.cloudConflict,
      'failed' => t.cloudFailed,
      _ => state.at == null ? t.cloudBody : t.cloudDone,
    };
    final at = state.at, now = ref.watch(clockProvider)();
    return Note(
      problem == null && !state.near ? Tone.confirmed : Tone.pending,
      problem == null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
      t.cloudTitle,
      [said, if (at != null) t.cloudSavedAt('${showDate(at, now)}, ${showTime(at)}'), if (state.near) t.cloudNearFull].join(' '),
    );
  }
}
