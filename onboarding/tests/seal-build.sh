#!/bin/bash
# Makes sl_tpl, the local copy migration 116's tests run on (a LOCAL PostgreSQL only, never the live project): tests/search-build.sh's copy (live as it
# stands after Tell Claude, 111), then the batch that goes before it: 112, 113, 114 and, when it is here, 115.
# Run:  bash onboarding/tests/seal-build.sh        (about 45 seconds; SKIP_BASE=1 uses the op_tpl already there)
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; S="sudo -u postgres"
DB=sl_tpl bash "$O/tests/search-build.sh"; cd /tmp
for f in "$O"/migrations/112_small_bundle.sql "$O"/migrations/113_autosave.sql "$O"/migrations/114_search.sql "$O"/migrations/115_professionals.sql; do
  [ -f "$f" ] || { echo "not here: $(basename "$f")"; continue; }
  { echo 'begin;'; cat "$f"; echo 'commit;'; } | $S env PGOPTIONS='-c check_function_bodies=off' psql -d sl_tpl -v ON_ERROR_STOP=1 -q -f - >/dev/null
done
echo "sl_tpl ready"
