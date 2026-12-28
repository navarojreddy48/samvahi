import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/activity/activity_screen.dart';
import '../features/backup/backup_screens.dart';
import '../features/debts/debt_screens.dart';
import '../features/groups/group_screens.dart';
import '../features/groups/groups_repository.dart';
import '../features/home/home_screen.dart';
import '../features/onboarding/onboarding_screens.dart';
import '../features/reports/report_screens.dart';
import '../features/mutual/mutual_screens.dart';
import '../features/shared_ledger/shared_ledger.dart';
import '../features/shared_ledger/shared_ledger_screens.dart';
import '../features/settings/settings_screens.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final changed = ValueNotifier(0);
  ref
    ..onDispose(changed.dispose)
    ..listen(vaultProvider, (_, _) => changed.value++);
  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: changed,
    redirect: (_, s) => guard(ref.read(vaultProvider).value, ref.read(prefsProvider), s.matchedLocation),
    routes: [
      GoRoute(path: '/', builder: (_, _) => const StartingScreen()),
      GoRoute(path: '/stopped', builder: (_, _) => const StoppedScreen()),
      GoRoute(path: '/recovery', builder: (_, _) => const RecoveryScreen(), routes: [GoRoute(path: 'restore', builder: (_, _) => const RestoreScreen())]),
      GoRoute(
        path: '/welcome',
        builder: (_, _) => const WelcomeScreen(),
        routes: [
          GoRoute(path: 'age', builder: (_, _) => const AgeScreen()),
          GoRoute(path: 'records', builder: (_, _) => const RecordsIntroScreen()),
          GoRoute(path: 'lock', builder: (_, _) => const LockSetupScreen()),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => _Tabs(shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen(floating: AddButton()))]),
          StatefulShellBranch(routes: [GoRoute(path: '/people', builder: (_, _) => const PeopleScreen(floating: AddButton()))]),
          StatefulShellBranch(routes: [GoRoute(path: '/groups', builder: (_, _) => const GroupsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/activity', builder: (_, _) => const ActivityScreen())]),
        ],
      ),
      GoRoute(path: '/home/category/:kind', builder: (_, s) => CategoryScreen(Category.values.asNameMap()[s.pathParameters['kind']] ?? Category.lent)),
      GoRoute(path: '/people/deleted', builder: (_, _) => const DeletedScreen()),
      GoRoute(path: '/people/person', builder: (_, s) => PersonScreen(s.uri.queryParameters['key'] ?? '')),
      GoRoute(path: '/people/debts/new', builder: (_, s) => DebtFormScreen(editId: s.uri.queryParameters['edit'], person: s.uri.queryParameters['person'])),
      GoRoute(path: '/people/debts/:id', builder: (_, s) => DebtScreen(s.pathParameters['id']!)),
      GoRoute(path: '/groups/new', builder: (_, _) => const NewGroupScreen()),
      GoRoute(path: '/groups/local/:id', builder: (_, s) => GroupScreen(s.pathParameters['id']!)),
      GoRoute(path: '/groups/local/:id/settle', builder: (_, s) => SuggestionsScreen(s.pathParameters['id']!)),
      GoRoute(path: '/groups/local/:id/expenses/new', builder: (_, s) => ExpenseFormScreen(s.pathParameters['id']!, editId: s.uri.queryParameters['edit'])),
      GoRoute(path: '/groups/local/:id/expenses/:expense', builder: (_, s) => ExpenseScreen(s.pathParameters['id']!, s.pathParameters['expense']!)),
      GoRoute(path: '/groups/local/:id/payments/new', builder: (_, s) => PaymentFormScreen(s.pathParameters['id']!, from: s.uri.queryParameters['from'], to: s.uri.queryParameters['to'])),
      GoRoute(path: '/reports', builder: (_, _) => const ReportsScreen()),
      GoRoute(path: '/reports/:kind', builder: (_, s) => ReportScreen(ReportKind.values.asNameMap()[s.pathParameters['kind']] ?? ReportKind.debts)),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/settings/account', builder: (_, _) => const AccountScreen()),
      GoRoute(path: '/shared', builder: (_, _) => const SharedScreen()),
      GoRoute(path: '/shared-groups', redirect: (_, _) => '/groups'),
      GoRoute(path: '/shared-groups/:id', builder: (_, s) => SharedGroupScreen(s.pathParameters['id']!)),
      GoRoute(path: '/shared-groups/:id/members', builder: (_, s) => GroupMembersScreen(s.pathParameters['id']!)),
      GoRoute(path: '/shared-groups/:id/history', builder: (_, s) => GroupHistoryScreen(s.pathParameters['id']!)),
      GoRoute(path: '/shared/:id', builder: (_, s) => SharedAccountScreen(s.pathParameters['id']!)),
      GoRoute(path: '/settings/backup', builder: (_, _) => const BackupScreen()),
      GoRoute(path: '/settings/backup/new', builder: (_, _) => const NewBackupScreen()),
      GoRoute(path: '/settings/backup/restore', builder: (_, _) => const RestoreScreen()),
      GoRoute(path: '/settings/backup/safety', builder: (_, _) => const SafetyScreen()),
      GoRoute(path: '/settings/privacy', builder: (_, _) => const PrivacyScreen()),
      GoRoute(path: '/settings/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/settings/appearance', builder: (_, _) => const AppearanceScreen()),
      GoRoute(path: '/settings/help', builder: (_, _) => const HelpScreen()),
      GoRoute(path: '/settings/help/:topic', builder: (_, s) => HelpTopicScreen(s.pathParameters['topic']!)),
      GoRoute(path: '/settings/legal', builder: (_, _) => const LegalScreen()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Decides whether [at] may be shown. Returns another place, or null to allow it.
String? guard(Vault? vault, Prefs prefs, String at) {
  bool under(String p) => at == p || at.startsWith('$p/');
  switch (vault) {
    case null:
      return at == '/' ? null : '/';
    case VaultStopped():
      return at == '/stopped' ? null : '/stopped';
    case VaultRecovery():
      return under('/recovery') ? null : '/recovery';
    case VaultOpen():
      if (at == '/recovery/restore') return null; // Shows the result before moving on.
      if (!prefs.adult || !prefs.welcomed) return under('/welcome') && (prefs.adult || at == '/welcome' || at == '/welcome/age') ? null : '/welcome';
      return at == '/' || at == '/stopped' || under('/recovery') || under('/welcome') ? '/home' : null;
  }
}

class _Tabs extends ConsumerWidget {
  const _Tabs(this.shell);
  final StatefulNavigationShell shell;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final bar = NavigationBar(
      selectedIndex: shell.currentIndex,
      onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
      destinations: [
        NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded), label: t.home),
        NavigationDestination(icon: const Icon(Icons.person_outline_rounded), selectedIcon: const Icon(Icons.person_rounded), label: t.people),
        NavigationDestination(icon: const Icon(Icons.groups_outlined), selectedIcon: const Icon(Icons.groups_rounded), label: t.groups),
        NavigationDestination(icon: const Icon(Icons.history_rounded), label: t.activity),
      ],
    );
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) shell.goBranch(0);
      },
      child: Scaffold(
        extendBody: true,
        body: shell,
        // A floating glass bar. No amount is ever drawn on it.
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
            child: Glass(
              radius: BorderRadius.circular(34),
              shadow: true,
              child: MediaQuery.removePadding(context: context, removeTop: true, removeBottom: true, child: bar),
            ),
          ),
        ),
      ),
    );
  }
}

class AddButton extends ConsumerWidget {
  const AddButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(homeSharedProvider); // Kept loaded, so that shared groups can be picked.
    return FloatingActionButton.extended(heroTag: null, onPressed: () => _add(context, ref), icon: const Icon(Icons.add), label: Text(context.t.add));
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final t = context.t;
    final pick = await showSheet<String>(
      context,
      title: t.whatHappened,
      children: (c) => [
        RowCard([
          InfoRow(icon: Icons.swap_horiz, tone: Tone.confirmed, title: t.addLent, subtitle: t.onlyISee, tags: [Tag.private(c)], onTap: () => Navigator.pop(c, 'debt')),
          InfoRow(icon: Icons.groups_outlined, tone: Tone.confirmed, title: t.addBill, subtitle: t.addBillBody, onTap: () => Navigator.pop(c, 'expenses')),
        ]),
      ],
    );
    if (pick == null || !context.mounted) return;
    if (pick == 'debt') return unawaited(context.push('/people/debts/new'));
    final groups = ref.read(groupListProvider).value ?? const <GroupDetail>[];
    final shared = [for (final g in ref.read(homeSharedProvider)?.groups ?? const <SharedGroup>[]) if (g.state == 'active' && g.me?.active == true) g];
    if (groups.isEmpty && shared.isEmpty) return unawaited(context.push('/groups/new'));
    // The group first; its bill form then asks who paid.
    final id = await showSheet<String>(
      context,
      title: t.whichGroup,
      children: (c) => [
        RowCard([
          for (final g in shared) InfoRow(initials: g.name, title: g.name, onTap: () => Navigator.pop(c, g.id)),
          for (final g in groups) InfoRow(initials: g.group.name, title: g.group.name, onTap: () => Navigator.pop(c, g.group.id)),
          InfoRow(icon: Icons.group_add_outlined, title: t.newGroupChoice, onTap: () => Navigator.pop(c, '')),
        ]),
      ],
    );
    if (id == null || !context.mounted) return;
    final chosen = shared.where((g) => g.id == id).firstOrNull;
    if (chosen != null) {
      await openGroupBill(context, chosen);
      if (context.mounted) await context.push('/shared-groups/$id');
      return;
    }
    await context.push(id.isEmpty ? '/groups/new' : '/groups/local/$id/$pick/new');
  }
}
