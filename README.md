# Samvahi

A private, offline record of money between you and people you know. **We don't move your money. We help you manage it.**

Stage 1: private debts, groups kept by one person, reminders, app lock and encrypted backups. Android only. In development, not released.
The name is conditionally approved, and the app ID `local.samvahi.dev` is temporary.

## Commands

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --flavor dev --target-platform android-arm64
# Phone test: build it as a separate app, check the ID, install it, open it and read the log.
# Never `flutter test integration_test` or `flutter drive`: they uninstall the app, records included.
flutter build apk --debug --flavor dev -t integration_test/phone_test.dart --android-project-arg=sideApp=test
```

- `flutter gen-l10n` after changing `lib/l10n/app_en.arb`.
- `dart run build_runner build` after changing database tables.
- Run one `flutter test` or build at a time. Two at once compete for the same SQLCipher library file.
- The `prod` flavor is blocked on purpose. See `docs/DECISIONS.md`, S1-01.

Rules for changing the code are in `CLAUDE.md`. Requirements, architecture and test results are in `D:\Development\Reports`.
