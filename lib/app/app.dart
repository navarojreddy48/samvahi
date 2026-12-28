import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/account/account.dart';
import '../features/onboarding/onboarding_screens.dart';
import '../features/mutual/mutual.dart';
import '../features/backup/cloud_backup.dart';
import '../l10n/app_localizations.dart';
import 'router.dart';
import 'state.dart';
import 'theme.dart';
import '../features/update/update.dart';

/// When each reminder should appear: Android's number and the time. Nothing about the record itself.
final reminderPlanProvider = Provider<Map<int, DateTime>?>((ref) {
  if (ref.watch(vaultProvider).value is! VaultOpen) return null;
  final prefs = ref.watch(prefsProvider), now = ref.watch(clockProvider)(), saved = ref.watch(_savedRemindersProvider).value;
  if (saved == null) return null;
  final last = prefs.coveredUntil, changed = ref.watch(changedAtProvider).value;
  // Without a backup yet, the home screen shows the note; there is no date to count from.
  final backup = prefs.backupReminders && last != null && changed != null && changed > last.millisecondsSinceEpoch ? last.add(const Duration(days: backupDueDays + 1)) : null;
  return {
    if (prefs.debtReminders)
      for (final r in saved)
        if (r.at > now.millisecondsSinceEpoch) r.number: DateTime.fromMillisecondsSinceEpoch(r.at),
    if (backup != null && backup.isAfter(now)) 1: backup,
  };
});

final _savedRemindersProvider = StreamProvider((ref) {
  final db = ref.watch(dbProvider);
  return db.live(db.select(db.reminders).watch());
});

class SamvahiApp extends ConsumerStatefulWidget {
  const SamvahiApp({super.key});
  @override
  ConsumerState<SamvahiApp> createState() => _SamvahiAppState();
}

class _SamvahiAppState extends ConsumerState<SamvahiApp> with WidgetsBindingObserver {
  Map<int, DateTime>? _planned;
  StreamSubscription<Uri>? _links;
  StreamSubscription<String>? _taps, _ownTaps;
  Timer? _everySoOften, _updates;

  void _lookForUpdate() {
    if (mounted) unawaited(ref.read(updateProvider.notifier).check());
  }

  /// A tapped notification's screen, held until the records are open and first start is done.
  String? _wanted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref
      ..listenManual(secureProvider, (_, on) => ref.read(deviceProvider).setSecure(on), fireImmediately: true)
      ..listenManual(reminderPlanProvider, (_, plan) => _schedule(plan), fireImmediately: true);
    if (ref.read(updateSourceProvider) != null) {
      unawaited(Future(() => _lookForUpdate()));
      _updates = Timer.periodic(const Duration(minutes: 30), (_) => _lookForUpdate());
    }
    // Includes the link that started the app, if Android stopped it while the browser was open.
    final signIn = ref.read(signInProvider);
    if (signIn != null) {
      _links = AppLinks().uriLinkStream.listen((link) => ref.read(accountProvider.notifier).onLink(link));
      _taps = signIn.tapped.listen(_tapped, onError: (Object _) {}); // A phone without Google services has no notifications to tap.
      _ownTaps = ref.read(schedulerProvider).tapped.listen(_tapped, onError: (Object _) {});
      _everySoOften = Timer.periodic(const Duration(seconds: 30), (_) => _catchUp());
      ref.listenManual(vaultProvider, (_, _) => _openWanted());
      // Shows the right account's records from the start, also when the sign-in ended while the app was closed.
      ref.listenManual(accountProvider, (_, _) {}, fireImmediately: true);
    }
  }

  void _tapped(String screen) {
    _wanted = screen;
    _openWanted();
  }

  void _openWanted() => WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      final screen = _wanted;
      if (screen == null || !mounted || ref.read(vaultProvider).value is! VaultOpen || !ref.read(prefsProvider).welcomed) return;
      _wanted = null;
      ref.read(routerProvider).push(screen);
    })
    ..scheduleFrame();

  Future<void> _schedule(Map<int, DateTime>? plan) async {
    if (plan == null || plan.toString() == _planned?.toString()) return;
    _planned = plan;
    final t = lookupAppLocalizations(const Locale('en'));
    try {
      await ref.read(schedulerProvider).replaceAll(plan, title: t.appName, body: t.reminderText, channel: t.reminderChannel);
    } on Exception {
      _planned = null; // Tried again at the next change or start. Reminders never block the records.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref.read(lockProvider.notifier).onLifecycle(state);
    if (state == AppLifecycleState.resumed) {
      _catchUp();
      _lookForUpdate();
      unawaited(ref.read(updateProvider.notifier).resumed());
    }
    // Leaving the app is a good moment to save what was just written.
    if (state == AppLifecycleState.paused && ref.read(signInProvider) != null) unawaited(ref.read(cloudProvider.notifier).sync());
  }

  /// Sends and downloads shared entries, only while some screen holds them.
  void _catchUp() {
    final here = WidgetsBinding.instance.lifecycleState;
    if (!mounted || (here != null && here != AppLifecycleState.resumed)) return;
    if (ref.read(signInProvider) == null) return;
    // The replacement the warning names does not exist for this provider.
    // ignore: deprecated_member_use
    if (ref.exists(sharedProvider)) unawaited(ref.read(sharedProvider.notifier).catchUp());
    unawaited(ref.read(cloudProvider.notifier).sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _links?.cancel();
    _taps?.cancel();
    _ownTaps?.cancel();
    _everySoOften?.cancel();
    _updates?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsProvider), locked = ref.watch(lockProvider);
    return MaterialApp.router(
      onGenerateTitle: (c) => AppLocalizations.of(c).appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, still: prefs.still),
      darkTheme: buildTheme(Brightness.dark, still: prefs.still),
      themeMode: ThemeMode.values.asNameMap()[prefs.theme] ?? ThemeMode.system,
      localizationsDelegates: const [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: prefs.still || MediaQuery.disableAnimationsOf(context)),
        child: Stack(
          children: [
            // While locked, the screens keep their state but aren't drawn, read aloud or focused.
            Offstage(offstage: locked, child: TickerMode(enabled: !locked, child: ExcludeFocus(excluding: locked, child: ExcludeSemantics(excluding: locked, child: child!)))),
            if (locked) const Positioned.fill(child: LockedScreen()),
          ],
        ),
      ),
    );
  }
}
