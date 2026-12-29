Invented records written by the code of released versions (`v0.1.0`, `v0.2.0`, `v0.3.0`), for `test/core/upgrade_test.dart`.
Each has the database (`.db`), its rows (`.json`) and a backup file (`.lbk`). The database key is `ab` repeated 32 times and
the backup passphrase is `synthetic passphrase for tests`. They hold no real data. Never regenerate an existing version's files.

Before a release that changes the schema, add the files of the version being replaced.
