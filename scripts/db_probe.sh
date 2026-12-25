#!/usr/bin/env bash
# Runs the step 2.2 probe against a TEMPORARY database. Called inside the database container by .github/workflows/db.yml.
set -euo pipefail
cd "$(dirname "$0")"
admin() { psql -X -v ON_ERROR_STOP=1 -U postgres -d probe "$@"; }
migrator() { psql -X -v ON_ERROR_STOP=1 -U migrator -d probe "$@"; }
# A result table passes only when no check is false.
judge() { cat "$1"; if grep -qE '\|f(\||$)' "$1"; then echo "FAILED"; exit 1; fi; grep -qE '\|t(\||$)' "$1"; }

admin -q -f imitate_supabase.sql
migrator -q -At -1 -f probe.sql > probe.out
judge probe.out

admin -q -f load_setup.sql
pgbench -n -U postgres -d probe -c 50 -j 4 -t 20 -f load_write.sql > write.out 2>&1 & w=$!
pgbench -n -U postgres -d probe -c 8 -j 2 -t 2000 -f load_fault.sql > fault.out 2>&1 & f=$!
pgbench -n -U postgres -d probe -c 2 -T 8 -f load_read.sql > read.out 2>&1 & r=$!
for p in $w $f $r; do wait "$p" || { cat write.out fault.out read.out; exit 1; }; done
admin -q -At -f verify_load.sql > load.out
judge load.out
admin -q -c 'drop schema probe_ci cascade'

migrator -q -At -1 -f remove.sql > remove.out
judge remove.out
echo "ALL PROBES PASSED (imitated Supabase)"

# The real migrations, in order, each as one transaction; then their checks.
admin -q -f ../tests/imitate_auth_users.sql
for m in ../migrations/*.sql; do migrator -q -1 -f "$m"; done
migrator -q -At -1 -f ../tests/accounts_test.sql > accounts.out
judge accounts.out
migrator -q -At -1 -f ../tests/mutual_test.sql > mutual.out
judge mutual.out
migrator -q -At -1 -f ../tests/group_test.sql > group.out
judge group.out
echo "ALL MIGRATION CHECKS PASSED (imitated Supabase)"
