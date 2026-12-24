#!/bin/bash
# Builds the local stand-in database migration 092's rollback test runs on. Usage: PGHOST=... PGPORT=... PGUSER=... tests/appraisal-sharing-chain.sh <database>
# The database is dropped and made again: a local stand-in only, NEVER the live project. EXTRA="file1.sql file2.sql" adds files before 092
# (for example migrations 090 and 091, once they exist).
set -e
DB="$1"; [ -n "$DB" ] && [ "$DB" != postgres ] || { echo "name a stand-in database"; exit 1; }
cd "$(dirname "$0")/.."
psql -d postgres -qc "drop database if exists $DB" -c "create database $DB"
run(){ psql -d "$DB" -q -v ON_ERROR_STOP=1 -1 -f "$1" >/dev/null; }
for f in tests/appraisal-setup-standin migrations/033_appraisal_setup tests/appraisal-comps-standin migrations/034_appraisal_comps tests/appraisal-reports-standin \
  migrations/035_appraisal_reports_photos tests/appraisal-home-standin migrations/036_appraisal_home migrations/038_site_profile_contact tests/appraisal-send-standin \
  migrations/037_appraisal_send migrations/039_appraisal_suburb_year migrations/040_appraisal_suburb_homes migrations/041_header_library migrations/042_living_areas \
  migrations/043_sealed_headings migrations/044_header_clip_play migrations/045_scatter_look migrations/046_wording_look migrations/047_before_you_sell \
  migrations/048_appraisal_templates migrations/049_key_documents tests/priorities-standin migrations/050_your_priorities migrations/051_standard_documents \
  tests/cron-standin migrations/052_doc_sweep_cron migrations/053_softer_blurb_in_person migrations/054_sales_library migrations/055_address_letter_fold \
  migrations/062_sales_runs migrations/064_market_spread migrations/065_for_sale_homes migrations/066_compare_scale migrations/067_for_sale_library \
  migrations/070_appraisal_visits migrations/074_appraisal_validity; do run $f.sql; done
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
run tests/appraisal-sharing-standin.sql
run tests/pg-standin-agency.sql
# from the people chain, word for word: the ways-to-reach fold and its trigger, 028's person functions, 025's own-emails function
awk '/^CREATE OR REPLACE FUNCTION public.crm_norm_value/{p=1} p{print} /^;$/{if(p) exit}' tests/lw0-standin-030.sql > "$T/a.sql"
awk '/^CREATE OR REPLACE FUNCTION public.crm_methods_before/{p=1} p{print} /^;$/{if(p) exit}' tests/lw0-standin-030.sql >> "$T/a.sql"
echo 'create trigger crm_methods_norm before insert or update on public.crm_contact_methods for each row execute function public.crm_methods_before();' >> "$T/a.sql"
awk '/^create or replace function public.person_first/{p=1} p{print} /^revoke execute on function public.person_link\(/{exit}' migrations/028_shared_records.sql >> "$T/a.sql"
echo "create or replace function public.offer_nsn(t text) returns text language sql immutable as \$\$ select regexp_replace(coalesce(t, ''), '\D', '', 'g') \$\$;" >> "$T/a.sql"
awk '/^create or replace function public.offer_agent_own/{p=1} p{print} /\$\$;$/{if(p) exit}' migrations/025_offer_mail_agent_own.sql >> "$T/a.sql"
run "$T/a.sql"
for f in $EXTRA; do run "$f"; done
