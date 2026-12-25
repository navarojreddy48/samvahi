# Database probe, step 2.2

Throwaway objects (all named `probe_*`) that test what the real design relies on. **Not migrations.** No app code uses them.

On `samvahi-dev`, in the SQL Editor, only with the owner's approval:
1. Run `probe.sql` and keep the result table.
2. Run `remove.sql`. Every row must say `true`.

`imitate_supabase.sql`, `load_*` and `verify_load.sql` are for the temporary database in GitHub Actions only. Never run them on Supabase.
