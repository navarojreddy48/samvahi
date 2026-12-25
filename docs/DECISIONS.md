# Implementation decisions, stage 1

Architecture decisions are in `D:\Development\Reports\TechnicalArchitecture\ARCHITECTURE_DECISION_RECORD.md`. This file records what was decided while building.

| ID | Decision | Why |
|---|---|---|
| S1-01 | The app ID is `local.samvahi.dev`. Building `prod` (`com.samvahi.app`) fails unless Gradle gets `-PdomainConfirmed` | Nobody has confirmed ownership of samvahi.com. An app ID can never change after publishing |
| S1-02 | `flutter_local_notifications` stays on version 22 | Version 23 needs Android API 37, which isn't installed |
| S1-03 | Saving and opening backups uses Android's own file screens, through a small Kotlin channel | No storage permission and no extra package (ADR-19) |
| S1-04 | No internet permission in stage 1 | The app can't send anything, even by mistake |
| S1-05 | App lock, its delay, the age answer and the last backup date stay with the phone through a restore | Otherwise restoring a backup would switch the lock off |
| S1-06 | Databases close directly instead of through Drift's normal close | The normal close waits for every listener. A paused screen never answers, so a restore would hang |
| S1-07 | A payment is never compared with an expense in the duplicate check | Settling a bill for the same amount is normal, not a duplicate |
| S1-08 | A key counts as saved only after the app has found it in the file on disk | `flutter_secure_storage` returns first and writes later. On the test phone, stopping the app in that moment left a database without its key. `scripts/key_on_disk_test.sh` repeats the check |
| S1-09 | Only SQLite's "not a database" result is called a wrong key | Other errors can pass, so the person is told to try again |
| S1-10 | `res/raw/keep.xml` keeps the notification icon | The release build removed it as unused, and every reminder failed. Debug builds and tests didn't show it |

## Differences from the approved design

| ID | Difference | Effect |
|---|---|---|
| D-01 | Making and restoring a backup are single screens with steps inside, not separate routes | The passphrase never leaves the screen's memory |
| D-02 | A restore has no Stop button | Closing the app is safe at any moment; tests stop it at every step |
| D-03 | In the duplicate check, the same name counts as the same person. There is no screen to link two names | The warning can miss a nickname. It never blocks saving |
| D-04 | The database key change has no screen | The engine is tested; no approved screen offers it |
| D-05 | Shared features appear only as "Not in this version" | They belong to stage 2 |
