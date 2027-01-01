#!/bin/bash
# Makes oh_tpl, the local copy migration 138's tests run on (a LOCAL PostgreSQL only, never the live project): tests/people-time-build.sh's copy (up to 120), the functions live has and
# it doesn't (quick-listing-standin.sql), then what went live after it: 121 to 137. 124 needs functions this copy never had, and 138 uses nothing of it.
# Run:  bash onboarding/tests/one-process-build.sh        (under a minute)
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; S="sudo -u postgres"
bash "$O/tests/people-time-build.sh"; cd /tmp; $S dropdb --if-exists --force oh_tpl 2>/dev/null; $S createdb -T pt_tpl oh_tpl
$S psql -d oh_tpl -q -v ON_ERROR_STOP=1 -f - < "$O/tests/quick-listing-standin.sql" >/dev/null
for f in "$O"/migrations/1{21,22,23,25,26,27,28,29,30,31,32,33,34,35,36,37}_*.sql; do case "$f" in *_undo.sql) continue;; esac
  { echo 'begin;'; cat "$f"; echo 'commit;'; } | $S env PGOPTIONS='-c check_function_bodies=off' psql -d oh_tpl -v ON_ERROR_STOP=1 -q -f - >/dev/null || { echo "FAIL $(basename "$f")"; exit 1; }
done
echo "oh_tpl ready"
