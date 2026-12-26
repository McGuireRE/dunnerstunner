#!/bin/bash
# Makes the local copies tests/data-care-rollback.js and tests/data-care-race.js run on (a LOCAL PostgreSQL only, never the live project).
# Three databases, dropped and made again each time:
#   dcb     the reports and texts side, up to 078, and 083
#   dc_tpl  the appraisal and sales side up to 092 (tests/appraisal-sharing-chain.sh): the one the tests of 095 use, without it
#   dj_tpl  dcb with the timeline (073, 075), data-care-2-standin.sql (what a removal or a join looks at and dcb lacks, with every live
#           guard trigger on the tables a join writes to), 079, 085, 086, 090 and 092: the one the tests of 096 and 097 use, without them
# Run from anywhere, as a user who may "sudo -u postgres":  bash onboarding/tests/data-care-build.sh
# then: node onboarding/tests/data-care-rollback.js > /tmp/r.sql, and run /tmp/r.sql inside begin; ... rollback; on dc_tpl.
# Only the schema and the invented rows of the stand-ins are in it.
set -u
O="$(cd "$(dirname "$0")/.." && pwd)"; W="$(mktemp -d)"; chmod a+rx "$W"; S="sudo -u postgres"; trap 'rm -rf "$W"' EXIT; cd /tmp
fresh(){ $S dropdb --if-exists "$1" 2>/dev/null; $S createdb ${2:+-T "$2"} "$1"; }
sql(){ $S psql -d "$DB" -v ON_ERROR_STOP=1 -q -f - >"$W/log" 2>&1 || { echo "FAIL $DB $1"; grep ERROR -A3 "$W/log" | head -5; exit 1; }; }
t(){ sed "s#^\\\\ir cron-standin.sql#\\\\i $W/cron.sql#" "$O/tests/$1" | sql "$1"; }
m(){ local n; for n in "$@"; do sql "$n" < "$(ls "$O"/migrations/"${n}"_*.sql)"; done; }
cp "$O/tests/cron-standin.sql" "$W/cron.sql"; chmod a+r "$W/cron.sql"

DB=dcb; fresh dcb
t pg-standin.sql; m 010; head -435 "$O"/migrations/016_*.sql | sql '016 (its first part)'; m 018 019 021 022 023 024 025 026
t pg-standin-signatures.sql; m 029; t pg-standin-agency.sql; m 030; t lw0-standin-030.sql; m 028 031; t leads-standin.sql; m 058 059 060
t several-leads-standin.sql; m 061
sql foldername <<'Q'
create or replace function storage.foldername(name text) returns text[] language plpgsql as $$ declare p text[]; begin select string_to_array(name, '/') into p; return p[1:array_length(p,1)-1]; end $$;
grant execute on function storage.foldername(text) to public;
Q
m 063; t sales-report-standin.sql; m 068 069; t sales-texts-standin.sql; m 071; t contact-profiles-standin.sql; m 072 076 077 078 083

# the appraisal and sales side, as the jobs ahead of 095 leave it (089, 091, 092)
chmod -R a+rX "$O/tests" "$O/migrations"
$S env PATH="$PATH" EXTRA="migrations/092_appraisal_sharing.sql" bash "$O/tests/appraisal-sharing-chain.sh" dc_tpl >"$W/chain.log" 2>&1 || { echo "FAIL dc_tpl"; tail -5 "$W/chain.log"; exit 1; }
# the settings row, with the id the chain's own small stand-in leaves out
DB=dc_tpl; sql settings <<'Q'
alter table public.offer_settings add column id boolean primary key default true check (id);
insert into public.offer_settings (id) values (true);
Q
$S psql -d dc_tpl -Atc "select 'dc_tpl ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"

DB=dj_tpl; fresh dj_tpl dcb
t timeline-standin.sql; m 073; t timeline2-standin.sql; m 075; t data-care-2-standin.sql; m 079
# the jobs ahead of 096 and 097: buyer development, area reports and sharing. Their functions name tables this side leaves out, so bodies aren't checked
export PGOPTIONS="-c check_function_bodies=off"; S="sudo --preserve-env=PGOPTIONS -u postgres"
t buyer-development-standin.sql; m 085 086 090 092
$S psql -d dj_tpl -Atc "select 'dj_tpl ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"
