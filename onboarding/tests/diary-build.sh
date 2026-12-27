#!/bin/bash
# Makes the local copy the Diary's database tests run on (a LOCAL PostgreSQL only, never the live project): tests/leads-cards-build.sh's copy, then
# every migration that goes live before 109, in live's order: 099, 101, 103, 107 and 108. (Portal security's own, 100, changes only who counts as
# signed in and has its own stand-in, so it is not on this copy.) Makes dy_tpl, which tests/diary-race.js starts from and tests/diary-practice.sql
# runs on. Run:  bash onboarding/tests/diary-build.sh        (about 25 seconds)
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; S="sudo -u postgres"
LC_PREFIX=dy_ bash "$O/tests/leads-cards-build.sh"
cd /tmp
for n in 099_leads_cards 101_contact_chips 103_outreach 107_pipeline_map 108_pipeline_timelines; do
  { echo 'begin;'; cat "$O/migrations/$n.sql"; echo 'commit;'; } | $S env PGOPTIONS='-c check_function_bodies=off' psql -d dy_lc_tpl -v ON_ERROR_STOP=1 -q >/dev/null 2>/tmp/dy_build.log || { echo "FAIL $n"; grep ERROR -A3 /tmp/dy_build.log | head -5; exit 1; }
done
$S dropdb --if-exists dy_tpl 2>/dev/null; $S createdb -T dy_lc_tpl dy_tpl; for x in lc_pre lc_tpl; do $S dropdb --if-exists "dy_$x"; done
echo "dy_tpl ready"
