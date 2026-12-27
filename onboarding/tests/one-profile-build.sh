#!/bin/bash
# Makes op_tpl, the local copy tests/one-profile-rollback.js and one-profile-race.js run on (a LOCAL PostgreSQL only, never the live project): the
# copy tests/leads-cards-build.sh makes (everything live before 099), then what goes live before 105, in its order: 099, 101, 103, 107, 108, 109. (100, Portal security, needs The Quiet List's
# tables and touches nothing here but is_agent, so it is left out.)
# Run from anywhere, as a user who may "sudo -u postgres":  bash onboarding/tests/one-profile-build.sh        (about 30 seconds)
set -u
O="$(cd "$(dirname "$0")/.." && pwd)"; LC_PREFIX=op_ bash "$O/tests/leads-cards-build.sh" || exit 1
export PGOPTIONS="-c check_function_bodies=off"; S="sudo --preserve-env=PGOPTIONS -u postgres"; cd /tmp; DB=op_tpl; L="$(mktemp)"; trap 'rm -f "$L"' EXIT
$S dropdb --if-exists "$DB" 2>/dev/null; $S createdb -T op_lc_tpl "$DB"; $S dropdb --if-exists op_lc_pre 2>/dev/null; $S dropdb op_lc_tpl
for f in 099_leads_cards 101_contact_chips 103_outreach 107_pipeline_map 108_pipeline_timelines 109_diary; do
  { echo 'begin;'; cat "$O/migrations/$f.sql"; echo 'commit;'; } | $S psql -d "$DB" -v ON_ERROR_STOP=1 -q -f - >"$L" 2>&1 || { echo "FAIL $f"; grep ERROR -A3 "$L" | head -5; exit 1; }; done
echo 'create table if not exists storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);' | $S psql -d "$DB" -q -f -
$S psql -d "$DB" -Atc "select 'op_tpl ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"
