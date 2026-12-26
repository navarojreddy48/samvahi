# Implementation decisions, stage 1

Architecture decisions are in `D:\Development\Reports\TechnicalArchitecture\ARCHITECTURE_DECISION_RECORD.md`. This file records what was decided while building.

Status as decided by the owner on 2026-12-25: approved (A), approved with safeguards (C), or new and waiting (N).

| ID | Status | Decision | Why |
|---|---|---|---|
| S1-01 | A | The app ID is `local.samvahi.dev`. Building `prod` (`com.samvahi.app`) fails unless Gradle gets `-PdomainConfirmed` | Nobody has confirmed ownership of samvahi.com. An app ID can never change after publishing |
| S1-02 | A | `flutter_local_notifications` stays on version 22 | Version 23 needs Android API 37, which isn't installed |
| S1-03 | A | Saving and opening backups uses Android's own file screens, through a small Kotlin channel | No storage permission and no extra package (ADR-19) |
| S1-04 | A | No internet permission in stage 1 | The app can't send anything, even by mistake |
| S1-05 | C | App lock, its delay and the age answer stay with the phone through a restore. **Changed:** three dates are kept apart: last backup made on this phone, date of the restored backup, and date of the restore | A restore used to overwrite "Last backup" with the restored file's date, which claimed a backup this phone never made |
| S1-06 | C | **Replaced.** Databases now use Drift's own `close()`, after `closeSafely()` has ended every live query and waited for work already started | The earlier shortcut closed the file under Drift. See "Closing the database" |
| S1-07 | A | A payment is never compared with an expense in the duplicate check | Settling a bill for the same amount is normal, not a duplicate |
| S1-08 | C | A key counts as saved only after Android's `commit()` on the package's preference files has succeeded and the entry is there. **Changed:** no file is read or parsed any more; the package version is pinned exactly | `flutter_secure_storage` 11.2.0 saves with `apply()`, which returns first. See "Keys on disk" |
| S1-09 | C | **Changed:** a failure is named only as far as it is certain (busy, storage full, no access, read/write error, damaged, unreadable, unknown). "Not a database" is no longer called a wrong key | SQLCipher gives the same answer for a wrong key, a damaged beginning and a foreign file |
| S1-10 | A | `res/raw/keep.xml` keeps the notification icon | The release build removed it as unused, and every reminder failed |
| S1-11 | C | A set is marked as replaced after the new one is checked and **before** the pointer moves. A marked set is never shown as current, even after later pointer damage. If two sets could be meant, the app goes to Recovery | Before, the app silently showed the replaced, older records |
| S1-12 | C | A database file shorter than one page, or without a schema version, is damaged | Before, an emptied file opened as a new, empty record |
| S1-13 | C | Phone tests install as a separate app (`--android-project-arg=sideApp=test` or `perf`) | Flutter's test tools and the key test can uninstall or erase the app they use |

**S1-11 to S1-13 approved with conditions, 2026-12-25:** never silently present older records as current; keep damaged files; add the missing schema-version test (added); use separate app IDs for destructive tests; never uninstall Samvahi Dev or clear its data without the owner's explicit approval.

Consequence of the S1-11 condition: once the old set is marked, a restore is committed. If the app stops after that moment, the next start opens the restored records.

## Closing the database

`closeSafely()` cancels the live queries, waits until earlier work has finished, then calls Drift's `close()`. Anything that comes later is refused by Drift and can't touch the file.

The one workaround: Drift's `close()` waits until each listener has heard that its stream ended, and a paused screen never answers. So every live query is wrapped in `db.live(...)`. **Risk:** a new query without the wrapper could stall a restore. A test counts the queries in `lib` and fails when one isn't wrapped.

Backups, restores, switching and deleting safety backups run one at a time; a second request is refused.

## Keys on disk

`commit()` is Android's documented way to wait for a preferences write and to learn whether it worked. **What is still not guaranteed:** the three preference file names belong to the package, not to its public interface (version pinned; if they change, setup is refused, nothing is lost). Stopping the app is not the same as losing power: power-loss durability is untested.

## Differences from the approved design

D-01, D-03, D-04 and D-05 are approved. D-02 is approved with safeguards.

| ID | Difference | Effect |
|---|---|---|
| D-01 | Making and restoring a backup are single screens with steps inside, not separate routes | The passphrase never leaves the screen's memory |
| D-02 | A restore can be stopped until the last step, where the app switches to the restored records. That step shows why it can't be stopped | Stop takes effect between steps, so it can take a moment. Closing the app is safe at any moment |
| D-03 | In the duplicate check, the same name counts as the same person. There is no screen to link two names | The warning can miss a nickname. It never blocks saving |
| D-04 | The database key change has no screen | The engine is tested; no approved screen offers it |
| D-05 | Shared features appear only as "Not in this version" | They belong to stage 2 |

## Stage 2, step 2.3: sign-in package (2026-12-25)

- **Added `supabase_flutter` 2.18.6** (exact), approved after a trial: the approved backend's client, needed for Google sign-in. It brings 30 other packages and changes no existing version.
- **Session and PKCE verifier** are in `flutter_secure_storage` under the namespace `samvahi_session`, with their own files and Keystore key. The package's defaults are unencrypted preferences.
- **Automatic link handling is off** (`signInOptions()`). With it on, a link carrying a ready-made token signs the app in as someone else, even with PKCE. Sign-in must take only a `code` from the exact callback and never call `getSessionFromUrl` on a link.
- Nothing calls this code yet. No internet permission, no link filter, no client is started.
- **Sign-in (development app only):** `android/app/src/dev` adds internet permission, the return link, `singleTask` (so the browser can't start a second app over the open database) and turns Flutter's deep linking off. `prod` has none of these.
- **`app_links` 7.2.2** is now a direct dependency (it already came with `supabase_flutter`): the app reads the return link itself.
- The server client starts only when sign-in is used. The system browser always asks which Google account. Sign-out ends this phone's session only. The publishable key is in the code; it is public by design.
- **Not built:** account databases, switching, and the server-side revoked-session check.
- **Account files:** `account-<random>.db` in the current database set, each with its own key in a protected `account.<random>` entry that also holds which account it is. Restore and going back copy the current account files into the new set.
- **Sign-out** removes the account's file, key and every copy (FR-09: nothing can be unsent yet). Data that can't be opened is reported and kept. An expired session removes nothing.
- The account file is checked and closed; nothing holds it open yet. Whatever first holds it open must close it before the database sets change.
- **Account schema 2 (step 2.4, phone side):** `outbox`, `saved_records`, `sync_positions`, with an upgrade test from version 1, including a half-done upgrade. The design's copy of the file before upgrading, and its `estimate` and `seen_notification` tables, are not built.
- **Outbox and sync** (`lib/features/sync`): same operation ID on every retry; order kept within a scope; one request at a time; a refusal needs review; 20 server errors stop retries. The server side exists only as a test fake, and nothing in the app calls this yet.
- **Sign-out with unsent entries** now keeps only the outbox (FR-09). Showing, exporting and discarding them is not built.
- **Server calls (step 2.4, phone side):** the app calls `register_profile`, `register_device` and `revoke_other_sessions` in the `api` schema. A missing profile is detected by `register_device` answering `INVALID`. `SIGNED_OUT` signs this phone out and keeps the account's data. Calls run outside the database lock. Tested against a fake; the `api` schema is not yet exposed on the server.
- **Mutual accounts (step 2.5):** `supabase/migrations/20261226000000_mutual_accounts.sql`, `lib/features/mutual`. Shared cases in `supabase/tests/mutual_cases.json` run in the app tests and against the database. Limits chosen here, not in the requirements: 5 wrong codes an hour, 20 new accounts a day; codes are 20 characters (100 bits). A sync holds the database-set lock while it runs, so backup and restore wait. `sync_pull` sends everything since the position in one answer (no paging yet). Proposals are the only change that waits offline. Not built: cancel-invitation button, shared amounts on the dashboard, notifications.
- **Closing while saving:** `PrivateDatabase.transaction` refuses a save that starts after closing began and `closeSafely` waits for those already asked for. Before, such a save could be cut off mid-transaction in the background thread: SQLite discarded it, and the thread then printed "database has already been closed".
- **Block and disconnect (step 2.6):** `supabase/migrations/20261227000000_block_and_disconnect.sql`. Disconnecting cancels every pending entry in the account (BR-22 says "between them"; the API document says only the leaver's own). Disputed entries stay disputed. A blocked person gets the general refusal, so the block is not named, though they can notice that sending fails. The four older functions were moved to `private` unchanged, behind new ones that check the block. `sync_pull` now lists whether the caller blocks the other person, and the phone removes accounts that are no longer listed, keeping unsent entries. Account deletion is not built (L1).
- **Shared accounts on the first screen (2026-12-26, asked by the owner).** The way in moved from Settings, Account to Home, and Home adds two categories, your money held by others and others' money you hold, from approved entries only and never added to the others (BR-18). Figures show only for the account signed in now. An open invitation can be cancelled and a refused entry removed.
- **Search, reports and CSV (stage 4, FR-44, FR-45, FR-53).** Search runs on the phone and is never saved. Three reports; an export warns first, neutralises spreadsheet formulas and deletes its unencrypted working copy.
- **Account deletion (step 2.6, FR-66).** Owner approved the provisional L1 position, still awaiting legal review: approved shared history stays, the leaver's name, notes and sign-in are removed, and their accounts close. It needs a sign-in under 10 minutes old and no unsent entries. `request_deletion` is owned by the migrating role because it alone removes rows. A deletion web page (stage 4) is not built.
- **Shared groups (2026-12-26).** Server tables are separate from two-person accounts, with the same pattern: every change goes through a function, and the phone only reads. A group is downloaded whole when anything in it changes. The app and the server calculate balances separately and both run `supabase/tests/group_cases.json`. Bills and payments in a shared group need a connection for now; the offline queue is not used for them. Shared groups are not yet in search or reports.
- **Correction preview and group history (2026-12-26).** The preview is worked out on the phone with the same balance rules; the server still decides. History is read from the server when opened, newest 200 changes, so it needs a connection and nothing new is stored on the phone.
- **Group rename, blocking in groups and the correction label (2026-12-26).** Owner and admins rename a group while it is active or closing. A block applies to the person everywhere: their invitations are refused, and their notes on bills wait behind "Show note"; bills and payments carry on (WF-05). "From a correction" shows what someone is owed only because a bill was changed after they paid: their balance less what it would be above zero had no bill been changed, never more than they paid (BR-25). It links to the group history. The server works it out at each download.
- **Notifications (2026-12-26, approved by the owner).** `firebase_core` and `firebase_messaging` are added for FR-50; Analytics is off. A notice says only "Something new in a shared account or group." and carries a random ID. The database queues it from the history tables; one Edge Function, `notify`, sends it when the app asks after a change. The Firebase settings file is not committed; Gradle reads it for the dev flavour, so no Google build plugin is used. The prod flavour has the library's internet permissions removed. The app uses the older token registration (`getToken`), which matches the sender; moving to Firebase installation IDs is a later step. The packages were added to Samvahi directly, not tried in the compatibility project first: analysis, all tests and a release build were run instead.
- **Redesign (2026-12-26, asked by the owner).** An iPhone-like look on Android, replacing the teal ledger design (UD-03, UD-05): neutral greys with one blue accent, an iOS type scale in Roboto (Apple's font isn't licensed for Android), large titles on the four tabs, a floating frosted tab bar, soft-shadow cards, glossy filled buttons, small press motion, swipe-back pages. Frosted surfaces turn solid with Reduce transparency or high contrast; motion stops with reduced motion. `cupertino_ui` is now a direct dependency, for the page transition only. 140 of 140 colour pairs pass the contrast check.
- **Closing the gaps (2026-12-26).** Group bills and payments now go through the outbox; other changes reuse their operation ID after a lost answer (FR-56; the ID is held in memory, so it isn't reused after the app restarts, where the server's version check still stops a second decision). A backup carries unsent entries in an extra table, returned only to the file of the account that made them (FR-60, FR-62). Notification kinds can be turned off per phone, and a tap opens the account or group (FR-50 to FR-52, migration 9). Copies are marked sensitive by a few lines in `MainActivity` (FR-46). Someone who left sees what their own change does to their own amount only.
- **Not done.** FR-66: `docs/web/delete-account.html` explains deletion in the app; it isn't published, and there is no way to request deletion without the app, which needs a contact address chosen by the owner.
- **Applied and installed (2026-12-26).** Migration 9 and the new `notify` function are on samvahi-dev. The app is updated on the test phone with records kept. Status icons are now set from the page brightness; checked on the phone in dark only. Not tried on the phone: offline sending, restore of unsent entries, notification choices, opening from a notification, sensitive copy.
- **Refused entries (2026-12-26, FR-50).** When an entry that was waiting is refused, or gives up, the phone raises its own notification with fixed words, once; a tap opens the account or group. No server change. A refusal shown on the open form raises none. It follows the Payments or New entries switch. It is raised only when the app syncs, as there is no background sync.
