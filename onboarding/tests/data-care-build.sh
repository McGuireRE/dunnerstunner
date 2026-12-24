#!/bin/bash
# Makes the local copies tests/data-care-rollback.js and tests/data-care-race.js run on (a LOCAL PostgreSQL only, never the live project).
# Four databases, dropped and made again each time:
#   dca     the appraisal and sales side: its stand-ins and migrations, in order, up to 074
#   dcb     the reports and texts side, up to 078
#   dc_tpl  dca with dcb's report and text tables and functions added: the one the tests use, without 095
#   dj_tpl  dcb with the timeline (073, 075), 079, and data-care-2-standin.sql (what a removal or a join looks at and dcb lacks, with every
#           live guard trigger on the tables a join writes to): the one the tests of 096 and 097 use, without them
# Run from anywhere, as a user who may "sudo -u postgres":  bash onboarding/tests/data-care-build.sh
# then: node onboarding/tests/data-care-rollback.js > /tmp/r.sql, and run /tmp/r.sql inside begin; ... rollback; on dc_tpl.
# Only the schema and the invented rows of the stand-ins are in it.
set -u
O="$(cd "$(dirname "$0")/.." && pwd)"; W="$(mktemp -d)"; chmod a+rx "$W"; S="sudo -u postgres"; trap 'rm -rf "$W"' EXIT; cd /tmp
DB=dca
fresh(){ $S dropdb --if-exists "$1" 2>/dev/null; $S createdb ${2:+-T "$2"} "$1"; }
sql(){ $S psql -d "$DB" -v ON_ERROR_STOP=1 -q -f - >"$W/log" 2>&1 || { echo "FAIL $DB $1"; grep ERROR -A3 "$W/log" | head -5; exit 1; }; }
t(){ sed "s#^\\\\ir cron-standin.sql#\\\\i $W/cron.sql#" "$O/tests/$1" | sql "$1"; }
m(){ local n; for n in "$@"; do sql "$n" < "$(ls "$O"/migrations/"${n}"_*.sql)"; done; }
cp "$O/tests/cron-standin.sql" "$W/cron.sql"; chmod a+r "$W/cron.sql"

fresh dca
t appraisal-setup-standin.sql; m 033; t appraisal-comps-standin.sql; m 034; t appraisal-reports-standin.sql; m 035
t appraisal-home-standin.sql; m 036 038; t appraisal-send-standin.sql; m 037 039 040 041 042 043 044 045 046 047 048 049
t priorities-standin.sql; m 050 051; t cron-standin.sql; m 052 053 054 055 062 064 065 066 067 070 074

DB=dcb; fresh dcb
t pg-standin.sql; m 010; head -435 "$O"/migrations/016_*.sql | sql '016 (its first part)'; m 018 019 021 022 023 024 025 026
t pg-standin-signatures.sql; m 029; t pg-standin-agency.sql; m 030; t lw0-standin-030.sql; m 028 031; t leads-standin.sql; m 058 059 060
t several-leads-standin.sql; m 061
sql foldername <<'Q'
create or replace function storage.foldername(name text) returns text[] language plpgsql as $$ declare p text[]; begin select string_to_array(name, '/') into p; return p[1:array_length(p,1)-1]; end $$;
grant execute on function storage.foldername(text) to public;
Q
m 063; t sales-report-standin.sql; m 068 069; t sales-texts-standin.sql; m 071; t contact-profiles-standin.sql; m 072 076 077 078

DB=dc_tpl; fresh dc_tpl dca
$S pg_dump -s dcb -t public.report_signups -t public.report_texts -t public.report_cache -t public.text_log -t public.offer_settings -t public.offer_hits -t public.leads > "$W/tabs.sql"
$S pg_dump --data-only --inserts dcb -t public.offer_settings > "$W/set.sql"
$S psql -d dcb -At -c "select 'set check_function_bodies = off;' union all select pg_get_functiondef(p.oid) || ';' from pg_proc p where pronamespace = 'public'::regnamespace and prokind = 'f' and proname ~ '^(report_|text_)'" > "$W/fns.sql"
# the tables lean on some of the functions and the functions on the tables, so each goes in twice; what is there already is passed over
for f in fns tabs fns tabs set; do $S psql -d dc_tpl -q -f - < "$W/$f.sql" >"$W/$f.log" 2>&1; done
grep ERROR "$W/fns.log" "$W/tabs.log" "$W/set.log" | grep -v 'already exists\|multiple primary keys' | sed "s#$W/##"
$S psql -d dc_tpl -Atc "select 'dc_tpl ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"

DB=dj_tpl; fresh dj_tpl dcb
t timeline-standin.sql; m 073; t timeline2-standin.sql; m 075; t data-care-2-standin.sql; m 079
$S psql -d dj_tpl -Atc "select 'dj_tpl ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"
