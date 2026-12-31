# Samvahi: rules for working on this project

Android app that records money between people. It never moves, holds or lends money. The owner approves scope, money rules, cloud work and release.

## Scope and permission

- Only **stage 1** is approved: private debts, local groups, dashboard, reminders, app lock, backup and restore. Don't start accounts, sync, sharing or
  disputes between people.
- Ask first: pushing or creating a GitHub repository, any cloud project or migration, paid services, new money rules, a changed stack, new packages,
  destructive actions, changes to security settings, anything that leads to a public release.
- **Never add Claude as author, co-author or contributor** in commits or pull requests.
- Invented data only. Never real names, amounts or credentials. No Docker, emulator or local PostgreSQL. Android only.

## Stack

Flutter, Dart, `material_ui`, Riverpod, GoRouter, Drift, `sqlite3` with SQLCipher 4, `flutter_secure_storage`, `local_auth`,
`flutter_local_notifications` 22. Add a package only for a clear need, and record it in `docs/DECISIONS.md`. Commit `pubspec.lock`.

## Structure

- `lib/core`: money, database and security. No widgets.
- `lib/app`: start-up, providers (`state.dart`), routes, theme, shared widgets (`ui.dart`).
- `lib/features/<area>`: screens, with a repository where the area stores data. Screens never use tables directly.
- `lib/l10n/app_en.arb`: every word the user sees. English only for now.
- `*.g.dart`, `app_localizations*.dart` and `colors.dart` are generated. Change their source.
- No empty folders, and no interface with one implementation unless a test replaces it.

## Money

- Whole paise in `int`. Never `double`. One entry is at most ₹1 crore; sums are checked for overflow.
- Balances are calculated from records, never typed in or stored as the truth.
- An equal split gives leftover paise to the payer first, then in joining order. Shares always add up exactly.
- A repayment can't exceed what is owed, and is checked again inside the database transaction.
- Every write has an operation ID and a version, happens in one transaction, and keeps the earlier version in history.
- Categories on the dashboard are never added together. Suggestions are never recorded as payments.
- Never say that another person confirmed a private record. When stage 2 comes, a pending offline entry is never shown as confirmed.

## Database, keys and backup

- Every database opens through `cipher.dart`, which checks that SQLCipher is active. No plain fallback.
- Never create a replacement key or database when one exists but won't open. Show recovery and keep the file.
- Write keys only through `AndroidKeyStore`, which waits until the key is on disk.
- `resetOnError` stays `false`. The key never depends on fingerprints.
- Structure changes need a new schema version, a migration, and a test with old data.
- Restore builds a new set, checks it, then switches. Never write into the current set.
- No own cryptography. A guest's records never leave the phone. A signed-in account's own records are backed up to the server under that account only (`lib/features/backup/cloud_backup.dart`), and are sent to other people only when the owner of the records links a person or shares a group.

## Privacy and security

- No names, amounts, notes, keys or passphrases in logs, notifications, drafts or error messages. One exception, chosen by the owner: a notification about a record waiting for confirmation names who added it, one about an accepted or rejected record names who answered, and neither says anything about the money.
- With amounts hidden, nothing may give them away: text, screen-reader labels, bar widths, prefilled fields.
- Screens with a passphrase, a backup or the lock use `SecurePage`.
- Signing keys, `.env` files and service-role keys never enter this folder. The permission rules in `.claude/settings.json` help but aren't isolation.

## Interface

- Use `context.colors`, `Space` and the widgets in `ui.dart`. Meaning is never colour alone.
- Touch targets at least 48 dp, contrast at least 4.5, usable at 200% text, and in light and dark.
- Respect reduced motion and reduced transparency. Plain words; say what happened and what to do next.

## Errors

- Expected refusals are typed (`RuleBroken`, `NeedsRecovery`, `BackupRefused`) and get their own message. Never swallow one.
- If saving fails, say that nothing changed, and keep what the person typed.

## Tests and done

- A change is done when `flutter analyze` is clean, `flutter test` passes, new rules have tests, both themes and 200% text work, and documents match.
- Money rules need an exact example, limits, and the random sequence test. Storage changes need a test that stops halfway.
- Report only tests that actually ran. Separate phone results from computer results. Never claim certification or legal compliance.
- Targets on the test phone, release build: dashboard within 3 seconds of opening, and within 1 second with 10,000 entries (NF-01, NF-02).
- Run one Flutter command at a time; this PC has little free memory.

## Documents and commits

- Requirements and architecture: `D:\Development\Reports`. Record implementation choices in `docs/DECISIONS.md`.
- Commits: one topic, imperative subject up to 72 characters, for example `Add reminder for private debts`.
