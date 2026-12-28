// The one way shared screens reach the People list: names, and which account each is linked with. Nothing else of the
// private records goes through here, so the shared code still can't read them (FR-04).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/common/day.dart';
import '../core/database/private_database.dart';
import '../features/debts/debts_repository.dart';
import '../features/mutual/mutual.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';

/// Saved names that are linked to someone's account right now, with the account that links them.
Map<String, String> linkedPeople(Iterable<Contact> saved, SharedData? data) => {
  for (final c in saved)
    if (c.link != null && (data?.accounts.any((a) => a.loan && a.id == c.link && a.other != null && !a.closed) ?? false)) personKey(c.name): c.link!,
};

/// The names the person saved, by the account that links each.
Map<String, String> savedNamesByAccount(Iterable<Contact> saved) => {for (final c in saved) if (c.link != null) c.link!: c.name};

/// Everyone saved under People, by name.
List<String> savedPeople(WidgetRef ref) {
  final names = <String, String>{
    for (final d in ref.watch(debtListProvider).value ?? const <DebtSummary>[]) personKey(d.debt.person): d.debt.person,
    for (final c in ref.watch(contactsProvider).value ?? const <Contact>[]) personKey(c.name): c.name,
  };
  return names.values.toList()..sort((a, b) => personKey(a).compareTo(personKey(b)));
}

/// The saved people who are linked with their account.
Map<String, String> watchLinked(WidgetRef ref) => linkedPeople(ref.watch(contactsProvider).value ?? const [], ref.watch(sharedProvider).value);

/// Keeps a name typed for a group among the saved people.
Future<void> keepPerson(WidgetRef ref, String name) async {
  final saved = await ref.read(contactsProvider.future);
  if (saved.any((c) => personKey(c.name) == personKey(name))) return;
  await ref.read(debtsProvider).addContact(newId(), name);
}

/// Saved people to tap, instead of typing their names again.
class PeopleChips extends StatelessWidget {
  const PeopleChips({super.key, required this.names, required this.chosen, required this.linked, required this.onToggle});
  final List<String> names;

  /// Person keys.
  final Set<String> chosen, linked;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.s,
    runSpacing: Space.xs,
    children: [
      for (final n in names)
        FilterChip(
          label: Text(n),
          avatar: linked.contains(personKey(n)) ? const Icon(Icons.link) : null,
          tooltip: linked.contains(personKey(n)) ? context.t.linkedTag : null,
          selected: chosen.contains(personKey(n)),
          onSelected: (_) => onToggle(n),
        ),
    ],
  );
}
