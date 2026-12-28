# Samvahi

A private, offline-first Android app for keeping track of money between you and people you know.
**We don't move your money. We help you manage it.**

[Download page](https://navarojreddy48.github.io/samvahi/) · [Releases](https://github.com/navarojreddy48/samvahi/releases/latest) · Android 8 or later

## What it does

It answers five questions that chat messages and memory handle badly: what is mine, what I'm holding for others, what others hold for me, what I owe and what I'm owed. It never moves, holds or lends money.

- **Private records** — debts, repayments, a balance for each person, groups kept by one person, reminders. No account needed.
- **Online backup** — a signed-in account's records are saved under that account only; a guest's stay on the phone.
- **Share and update** — PDF, Excel and CSV files; the app can download and install its newer versions.
- **Linked people** — link a saved person with a 6-digit code, and new loans between you are approved by both.
- **Shared accounts** — two people approve each entry, so both see the same balance.
- **Shared groups** — expense splitting, payments confirmed by the receiver, disputes and corrections.
- **Protection** — encrypted database, app lock, hidden amounts, passphrase-protected backups.
- **Offline** — private records work with no connection; shared entries, bills and payments queue and send later.

## Built with

| Area | Choice |
|---|---|
| App | Flutter, Dart, Riverpod, GoRouter |
| Local data | Drift over SQLCipher; keys held through Android Keystore |
| Server | Supabase (PostgreSQL, row-level security, database functions), Google sign-in |
| Notifications | Firebase Cloud Messaging through a Supabase Edge Function |
| Checks | Flutter tests and database tests in GitHub Actions |

## Design decisions worth a look

- **Money is stored as whole paise in integers**, never floating point, and balances are always calculated from the records.
- **The server is the authority for shared money.** The app can only read shared tables; every change goes through a database function that checks permissions and versions.
- **Retries don't record twice.** Each write carries an operation ID.
- **No silent fallback.** If the database can't be encrypted or its key is missing, the app stops and never creates a replacement over existing data.
- **The app and the database run the same test cases** for balances (`supabase/tests/*.json`).
- **Notifications carry no amounts or notes**, and name a person only to say their record is waiting for your confirmation.

Reasoning and known limits are recorded in [docs/DECISIONS.md](docs/DECISIONS.md).

## Run it

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --flavor dev
```

The `dev` flavour points at a development server that may be paused; private records work without it. A release build needs your own signing key and Firebase settings file.

- `flutter gen-l10n` after changing `lib/l10n/app_en.arb`.
- `dart run build_runner build` after changing database tables.

## Status

Version 0.3.4, a small free release. It has **not** had an independent security or legal review, and the server is on a free plan without backups.

© Navaroj Reddy. All rights reserved. The Roboto font is used under its own [licence](assets/fonts/roboto_license.txt).
