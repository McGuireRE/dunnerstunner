#!/bin/bash
# Makes the local copies the database tests of 099 run on (a LOCAL PostgreSQL only, never the live project): the people and leads side with the
# appraisal and sales side beside it, and every job that goes live before 099 put on in the order it goes live:
#   085 buyer development, 086 area reports, 089 pale dots, 091 adverts, 092 appraisal sharing, 083 "Same person", 095 data care, 096 removing a
#   file, 097 the check for doubles, 082 photos, 098 Your campaign, 081 the directory. (090, the sale wording, is live already.) Then 099, which the
#   tests put on themselves.
# Two databases, dropped and made again each time (LC_PREFIX goes in front of their names):
#   lc_pre   to 092, without 083: what tests/leads-cards-same-person.js starts from
#   lc_tpl   all of them but 099: what tests/leads-cards-rollback.js and leads-cards-race.js run on
# The two sides are joined by copying the tables, columns and functions the people side lacks from the appraisal chain (schema only; no row).
# Run from anywhere, as a user who may "sudo -u postgres":  bash onboarding/tests/leads-cards-build.sh        (about 15 seconds)
set -u
O="$(cd "$(dirname "$0")/.." && pwd)"; W="$(mktemp -d)"; chmod a+rx "$W"; P="${LC_PREFIX:-}"; PRE="${P}lc_pre" TPL="${P}lc_tpl" AP="${P}lc_ap"
S="sudo -u postgres"; trap '$S dropdb --if-exists "$AP" 2>/dev/null; rm -rf "$W"' EXIT; cd /tmp
sql(){ $S psql -d "$DB" -v ON_ERROR_STOP=1 -q -f - >"$W/log" 2>&1 || { echo "FAIL $DB $1"; grep ERROR -A3 "$W/log" | head -5; exit 1; }; }
t(){ sed "s#^\\\\ir cron-standin.sql#\\\\i $W/cron.sql#" "$O/tests/$1" | sql "$1"; }
m(){ local n; for n in "$@"; do sql "$n" < "$(ls "$O"/migrations/"${n}"*.sql)" || exit 1; done; }

cp "$O/tests/cron-standin.sql" "$W/cron.sql"; chmod a+r "$W/cron.sql"

# the people and leads side, as tests/data-care-build.sh makes it, but without 083 and with 074
DB="$PRE"; $S dropdb --if-exists "$DB" 2>/dev/null; $S createdb "$DB"
t pg-standin.sql; m 010; head -435 "$O"/migrations/016_*.sql | sql '016 (its first part)'; m 018 019 021 022 023 024 025 026
t pg-standin-signatures.sql; m 029; t pg-standin-agency.sql; m 030; t lw0-standin-030.sql; m 028 031; t leads-standin.sql; m 058 059 060; t several-leads-standin.sql; m 061
sql foldername <<'Q'
create or replace function storage.foldername(name text) returns text[] language sql immutable as $$ select (string_to_array(name, '/'))[1:greatest(array_length(string_to_array(name, '/'), 1) - 1, 0)] $$;
grant execute on function storage.foldername(text) to public;
Q
m 063; t sales-report-standin.sql; m 068 069; t sales-texts-standin.sql; m 071; t contact-profiles-standin.sql; m 072 076 077 078
t timeline-standin.sql; m 073; t timeline2-standin.sql; m 074 075; t data-care-2-standin.sql; m 079
# from here some functions name things a stand-in leaves out, so bodies aren't checked as they go on
export PGOPTIONS="-c check_function_bodies=off"; S="sudo --preserve-env=PGOPTIONS -u postgres"
t buyer-development-standin.sql

# the appraisal and sales side to 089 (tests/appraisal-sharing-chain.sh), and what of it the people side lacks
chmod -R a+rX "$O/tests" "$O/migrations"
sudo -u postgres env PATH="$PATH" BEFORE=091 bash "$O/tests/appraisal-sharing-chain.sh" "$AP" >"$W/chain.log" 2>&1 || { echo "FAIL $AP"; tail -5 "$W/chain.log"; exit 1; }
q(){ $S psql -d "$1" -v ON_ERROR_STOP=1 -Atq -c "$2"; }
TB="select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r'"
CL="select c.relname || ' ' || quote_ident(a.attname) || ' ' || format_type(a.atttypid, a.atttypmod) || coalesce(' default ' || pg_get_expr(d.adbin, d.adrelid), '') || case when a.attnotnull and d.adbin is not null then ' not null' else '' end from pg_attribute a join pg_class c on c.oid = a.attrelid left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attnum > 0 and not a.attisdropped"
FN="select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'"
new(){ comm -13 <(q "$PRE" "$1" | sort) <(q "$AP" "$1" | sort); }
new "$TB" > "$W/tables"; new "$FN" > "$W/fns"
new "$CL" | while read -r tb col rest; do grep -qx "$tb" "$W/tables" || q "$PRE" "select 1 from information_schema.columns where table_schema = 'public' and table_name = '$tb' and column_name = '$col'" | grep -q 1 || echo "alter table public.$tb add column $col $rest;"; done > "$W/cols.sql"
args=(); while read -r x; do args+=(-t "public.$x"); done < "$W/tables"
$S pg_dump -d "$AP" -s --section=pre-data "${args[@]}" > "$W/a.sql" && $S pg_dump -d "$AP" -s --section=post-data "${args[@]}" > "$W/b.sql" || { echo "FAIL the tables of $AP"; exit 1; }
while read -r x; do q "$AP" "select pg_get_functiondef('$x'::regprocedure) || ';'"; done < "$W/fns" > "$W/f.sql"
sql 'the appraisal tables' < "$W/a.sql"; sql 'the appraisal columns' < "$W/cols.sql"; sql 'the appraisal functions' < "$W/f.sql"; sql 'the appraisal keys, triggers and policies' < "$W/b.sql"

# and, on the tables both sides have, the triggers and policies (storage's too) only the appraisal side has
$S pg_dump -d "$AP" -s --section=post-data | python3 -I -c '
import re, sys
have = set(open(sys.argv[1]).read().split("\n"))
for x in re.split(r";\n", sys.stdin.read()):
    m = re.search(r"^CREATE (POLICY|TRIGGER) (\S+)[\s\S]*? ON (\S+)", x, re.M)
    if m and m[2] + " " + m[3].split(".")[1] not in have and (m[1] == "POLICY" or m[3].startswith("public.")): print(x[m.start():] + ";")
' <(q "$PRE" "select policyname || ' ' || tablename from pg_policies union select t.tgname || ' ' || c.relname from pg_trigger t join pg_class c on c.oid = t.tgrelid") > "$W/p.sql"
sql 'the appraisal triggers and policies on shared tables' < "$W/p.sql"
# a table the people side has only roughly (no row level security): the appraisal side's, with who may do what
RL="select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relrowsecurity"
new "$RL" | while read -r tb; do echo "alter table public.$tb enable row level security; revoke all on public.$tb from public, anon, authenticated, service_role;"
  q "$AP" "select 'grant ' || privilege_type || ' on public.$tb to ' || grantee || ';' from information_schema.role_table_grants where table_schema = 'public' and table_name = '$tb' and grantee in ('anon', 'authenticated', 'service_role')"; done > "$W/r.sql"
sql 'who may use the shared tables' < "$W/r.sql"
sql 'the storage rights' <<'Q'
grant usage on schema storage to anon, authenticated; grant select, insert, update, delete on storage.objects to authenticated;
alter table storage.objects enable row level security;
Q

m 090_sale 085 086 089 091 092
echo "$PRE ready: $(q "$PRE" "select count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace")"
$S dropdb --if-exists "$TPL" 2>/dev/null; $S createdb -T "$PRE" "$TPL"; DB="$TPL"
m 083 095 096 097 082_photos 098 081_directory
echo "$TPL ready: $(q "$TPL" "select count(*) || ' functions' from pg_proc where pronamespace = 'public'::regnamespace")"
