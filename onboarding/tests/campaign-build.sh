#!/bin/bash
# Makes the local copy cp_tpl that tests/campaign-rollback.js runs on: every job that goes live ahead of 098 is in it (a LOCAL PostgreSQL
# only, never the live project). It starts from dcb, which tests/data-care-build.sh makes: run that first. Dropped and made again each time.
# Run from anywhere, as a user who may "sudo -u postgres":  bash onboarding/tests/campaign-build.sh
# then: node onboarding/tests/campaign-rollback.js > /tmp/c.sql, and run /tmp/c.sql on cp_tpl. It raises at the end, so nothing is kept.
# Some functions of 091, 092 and 095 name tables this side leaves out, so bodies aren't checked. Only the schema and invented rows are in it.
set -u
O="$(cd "$(dirname "$0")/.." && pwd)"; W="$(mktemp -d)"; chmod a+rx "$W"; trap 'rm -rf "$W"' EXIT; cd /tmp
export PGOPTIONS="-c check_function_bodies=off"; S="sudo --preserve-env=PGOPTIONS -u postgres"; DB=cp_tpl
$S dropdb --if-exists "$DB" 2>/dev/null; $S createdb -T dcb "$DB" || exit 1
sql(){ $S psql -d "$DB" -v ON_ERROR_STOP=1 -q -f - >"$W/log" 2>&1 || { echo "FAIL $1"; grep ERROR -A3 "$W/log" | head -5; exit 1; }; }
t(){ sql "$1" < "$O/tests/$1"; }
m(){ local n; for n in "$@"; do sql "$n" < "$(ls "$O"/migrations/"$n"_*.sql)"; done; }
t timeline-standin.sql; m 073; t timeline2-standin.sql; m 075; t data-care-2-standin.sql; m 079; t buyer-development-standin.sql; m 085
t campaign-standin.sql; m 086 089 090; t vault-standin.sql; m 056 091 092 095 096 097 082
$S psql -d "$DB" -Atc "select 'cp_tpl ready: ' || count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace"
