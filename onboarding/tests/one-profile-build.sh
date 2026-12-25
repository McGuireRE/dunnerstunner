#!/bin/bash
# Makes op_tpl, the local copy tests/one-profile-rollback.js and one-profile-race.js run on (a LOCAL PostgreSQL only, never the live project): the
# reports and texts side up to 079, then 081 and a stand-in for 082. While 081 is not on this branch it is read from Pipeline views' branch.
# Run from anywhere, as a user who may "sudo -u postgres":  bash onboarding/tests/one-profile-build.sh
set -u
O="$(cd "$(dirname "$0")/.." && pwd)"; W="$(mktemp -d)"; chmod a+rx "$W"; S="sudo -u postgres"; trap 'rm -rf "$W"' EXIT
P81="$(ls "$O"/migrations/081_leads_cards.sql 2>/dev/null)"; [ -n "$P81" ] || { P81="$W/081.sql"; git -C "$O" show origin/claude/project-thread-odo6ut:onboarding/migrations/081_leads_cards.sql > "$P81" || exit 1; }
cd /tmp; DB=op_tpl
sql(){ $S psql -d "$DB" -v ON_ERROR_STOP=1 -q -f - >"$W/log" 2>&1 || { echo "FAIL $DB $1"; grep ERROR -A3 "$W/log" | head -5; exit 1; }; }
t(){ sed "s#^\\\\ir cron-standin.sql#\\\\i $W/cron.sql#" "$O/tests/$1" | sql "$1"; }
m(){ local n; for n in "$@"; do sql "$n" < "$(ls "$O"/migrations/"${n}"_*.sql)"; done; }
cp "$O/tests/cron-standin.sql" "$W/cron.sql"; chmod a+r "$W/cron.sql"
$S dropdb --if-exists "$DB" 2>/dev/null; $S createdb "$DB"
t pg-standin.sql; m 010; head -435 "$O"/migrations/016_*.sql | sql '016 (its first part)'; m 018 019 021 022 023 024 025 026
t pg-standin-signatures.sql; m 029; t pg-standin-agency.sql; m 030; t lw0-standin-030.sql; m 028 031; t leads-standin.sql; m 058 059 060
t several-leads-standin.sql; m 061
sql foldername <<'Q'
create or replace function storage.foldername(name text) returns text[] language plpgsql as $$ declare p text[]; begin select string_to_array(name, '/') into p; return p[1:array_length(p,1)-1]; end $$;
grant execute on function storage.foldername(text) to public;
Q
m 063; t sales-report-standin.sql; m 068 069; t sales-texts-standin.sql; m 071; t contact-profiles-standin.sql; m 072 076 077 078
t timeline-standin.sql; m 073; t timeline2-standin.sql; m 075 079
sql 067-marker <<'Q'
create table if not exists public.for_sale_homes (id uuid primary key default gen_random_uuid());
Q
sql 081 < "$P81"
# 082 (the photos bundle) needs the appraisal tables; 106 only needs its place number and its order, so a stand-in here is enough
sql 082-marker <<'Q'
alter table public.property_documents add column if not exists position integer;
create table if not exists storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
Q
# 097's list of what points at a home, which 106 adds a line to: that function alone, from Data care's branch while it isn't here
P97="$(ls "$O"/migrations/097_doubles.sql 2>/dev/null)"; { [ -n "$P97" ] && cat "$P97" || git -C "$O" show origin/claude/project-thread-icdqfn:onboarding/migrations/097_doubles.sql; } > "$W/097.sql"
sed -n '/^create function public.double_known(/,/^\$\$;/p' "$W/097.sql" | sql 'double_known, from 097'
sql 'the joined goals of 097' <<'Q'
alter table public.leads add column if not exists joined jsonb;
alter table public.leads drop constraint if exists leads_closed_reason_check;
Q
$S psql -d "$DB" -Atc "select 'op_tpl ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"
