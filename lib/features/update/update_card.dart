import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui.dart';
import 'update.dart';

/// Shown when a newer version is out. Nothing while there isn't one.
class UpdateCard extends ConsumerWidget {
  const UpdateCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, state = ref.watch(updateProvider), release = state.available, updater = ref.read(updateProvider.notifier);
    if (release == null) return const SizedBox.shrink();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s,
        children: [
          Text(t.updateTitle(release.version), style: context.text.titleMedium),
          Soft(switch (state.problem) { 'permission' => t.updatePermission, 'offline' => t.updateOffline, 'failed' => t.updateFailed, _ => t.updateBody }),
          if (state.progress != null) ...[LinearProgressIndicator(value: state.progress), Soft(t.updateDownloading)] else ...[
            FilledButton(onPressed: updater.install, child: Text(state.ready ? t.updateInstall : t.updateNow)),
            OutlinedButton(onPressed: updater.notNow, child: Text(t.notNow)),
          ],
        ],
      ),
    );
  }
}

/// The row in Settings. Pressing it looks for a newer version, and installs one straight away.
class CheckForUpdates extends ConsumerWidget {
  const CheckForUpdates({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t, state = ref.watch(updateProvider), updates = ref.watch(updateSourceProvider) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s,
      children: [
        RowCard([
          InfoRow(
            icon: Icons.system_update_outlined,
            title: t.checkUpdates,
            subtitle: !updates
                ? t.updatesReleaseOnly
                : state.checking
                ? t.updateChecking
                : state.current
                ? t.updateNone
                : state.problem == 'offline' && state.available == null
                ? t.updateOffline
                : null,
            onTap: !updates
                ? null
                : () async {
                    final updater = ref.read(updateProvider.notifier);
                    await updater.check(asked: true);
                    await updater.install();
                  },
          ),
        ]),
        const UpdateCard(),
      ],
    );
  }
}
