#!/bin/bash
# Makes sb_tpl, the local copy tests/small-bundle-rollback.js and small-bundle-race.js run on (a LOCAL PostgreSQL only, never the live project): the
# copy tests/one-profile-build.sh makes, then what went live after it: 105, 106, 110, 111. With KEEP_OP=1 an op_tpl already there is used as it is.
# Run from anywhere, as a user who may "sudo -u postgres":  bash onboarding/tests/small-bundle-build.sh        (about 40 seconds)
set -u
O="$(cd "$(dirname "$0")/.." && pwd)"; [ "${KEEP_OP:-}" ] || bash "$O/tests/one-profile-build.sh" || exit 1
export PGOPTIONS="-c check_function_bodies=off"; S="sudo --preserve-env=PGOPTIONS -u postgres"; cd /tmp; DB=sb_tpl; L="$(mktemp)"; trap 'rm -f "$L"' EXIT
$S dropdb --if-exists "$DB" 2>/dev/null; $S createdb -T op_tpl "$DB"
for f in 105_one_profile 106_profile_pictures 110_report_ways_in 111_tell_claude; do
  { echo 'begin;'; cat "$O/migrations/$f.sql"; echo 'commit;'; } | $S psql -d "$DB" -v ON_ERROR_STOP=1 -q -f - >"$L" 2>&1 || { echo "FAIL $f"; grep ERROR -A3 "$L" | head -5; exit 1; }; done
$S psql -d "$DB" -Atc "select 'sb_tpl ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"
