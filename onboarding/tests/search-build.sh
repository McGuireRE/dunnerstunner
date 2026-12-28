#!/bin/bash
# Makes se_tpl, the local copy the search tests (114) run on (a LOCAL PostgreSQL only, never the live project): op_tpl, which
# tests/one-profile-build.sh makes, then what went live after it: 105, 106, and is_agent() as 100 left it (his code needed), word for word from
# 100's own file. 111 (Tell Claude) goes on too. 110 (the report's ways in) reads the sales report's side, which 114 never touches; it is put on too when it will go on.
# With WITH114=1, 114 goes on top as well (the rollback test puts it on itself). SKIP_BASE=1 uses the op_tpl already there. Run:  bash onboarding/tests/search-build.sh   (about 40 seconds)
set -u
O="$(cd "$(dirname "$0")/.." && pwd)"; [ -n "${SKIP_BASE:-}" ] || bash "$O/tests/one-profile-build.sh" || exit 1
export PGOPTIONS="-c check_function_bodies=off"; S="sudo --preserve-env=PGOPTIONS -u postgres"; cd /tmp; DB="${DB:-se_tpl}"; L="$(mktemp)"; trap 'rm -f "$L"' EXIT
$S dropdb --if-exists "$DB" 2>/dev/null; $S createdb -T op_tpl "$DB"
put(){ { echo 'begin;'; cat; echo 'commit;'; } | $S psql -d "$DB" -v ON_ERROR_STOP=1 -q -f - >"$L" 2>&1; }
for f in 105_one_profile 106_profile_pictures; do put < "$O/migrations/$f.sql" || { echo "FAIL $f"; grep ERROR -A3 "$L" | head -5; exit 1; }; done
{ echo 'create schema if not exists auth; create table if not exists auth.mfa_factors (user_id uuid, status text);'; awk '/^create or replace function public.is_agent\(\)/{p=1} p{print} p&&/^\$function\$;/{exit}' "$O/migrations/100_portal_security.sql"; } | put || { echo 'FAIL is_agent from 100'; head -5 "$L"; exit 1; }
put < "$O/migrations/110_report_ways_in.sql" || echo "110 not put on: $(grep -m1 ERROR "$L" | cut -c1-160)"
put < "$O/migrations/111_tell_claude.sql" || { echo 'FAIL 111'; grep ERROR -A3 "$L" | head -5; exit 1; }
[ -z "${WITH114:-}" ] || put < "$O/migrations/114_search.sql" || { echo 'FAIL 114'; grep ERROR -A4 "$L" | head -8; exit 1; }
$S psql -d "$DB" -Atc "select '$DB ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"
