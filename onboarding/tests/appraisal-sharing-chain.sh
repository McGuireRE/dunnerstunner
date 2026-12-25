#!/bin/bash
# Builds the local stand-in database migration 092's rollback and race tests run on: the appraisal chain to 074 with the DwellHub
# connection (056, on tests/vault-standin.sql), the agreements, signatures and people, the sales report and texts to 079, then 089 and 091.
# Everything 092 follows on live but 092 itself. Usage: PGHOST=... PGPORT=... PGUSER=... tests/appraisal-sharing-chain.sh <database>
# The database is dropped and made again: a local stand-in only, NEVER the live project. If any step fails it is dropped, so a half-built
# one can never be tested on. EXTRA="file1.sql file2.sql" adds files at the end.
# BEFORE=091 stops before 091: the database 091's own rollback test runs on (tests/comparable-adverts-rollback.js).
set -euo pipefail
DB="${1:-}"; [ -n "$DB" ] && [ "$DB" != postgres ] || { echo "name a stand-in database"; exit 1; }
cd "$(dirname "$0")/.."
T=$(mktemp -d); BUILT=
finish(){ local c=$?; trap - EXIT; rm -rf "$T"; if [ -z "$BUILT" ]; then psql -X -d postgres -qc "drop database if exists \"$DB\"" || true; echo "NOT BUILT: $DB was dropped (it stopped at ${STEP:-the start})"; [ $c -ne 0 ] || c=1; fi; exit $c; }
trap finish EXIT
psql -X -d postgres -q -v ON_ERROR_STOP=1 -c "set client_min_messages to warning" -c "drop database if exists \"$DB\"" -c "create database \"$DB\""
run(){ STEP="$1"; PGOPTIONS="-c client_min_messages=warning ${2:-}" psql -X -d "$DB" -q -v ON_ERROR_STOP=1 -1 -f "$1" >/dev/null; }
for f in tests/appraisal-setup-standin migrations/033_appraisal_setup tests/appraisal-comps-standin migrations/034_appraisal_comps tests/appraisal-reports-standin \
  migrations/035_appraisal_reports_photos tests/appraisal-home-standin migrations/036_appraisal_home migrations/038_site_profile_contact tests/appraisal-send-standin \
  migrations/037_appraisal_send migrations/039_appraisal_suburb_year migrations/040_appraisal_suburb_homes migrations/041_header_library migrations/042_living_areas \
  migrations/043_sealed_headings migrations/044_header_clip_play migrations/045_scatter_look migrations/046_wording_look migrations/047_before_you_sell \
  migrations/048_appraisal_templates migrations/049_key_documents tests/priorities-standin migrations/050_your_priorities migrations/051_standard_documents \
  tests/cron-standin migrations/052_doc_sweep_cron migrations/053_softer_blurb_in_person migrations/054_sales_library migrations/055_address_letter_fold \
  tests/vault-standin migrations/056_dwellhub_connection \
  migrations/062_sales_runs migrations/064_market_spread migrations/065_for_sale_homes migrations/066_compare_scale migrations/067_for_sale_library \
  migrations/070_appraisal_visits migrations/074_appraisal_validity \
  tests/appraisal-sharing-standin tests/pg-standin-agency tests/pg-standin-signatures migrations/006_vendor_sign_requires_reading migrations/007_in_person_sign_requires_reading; do run $f.sql; done
# from the people chain, word for word: the ways-to-reach fold and its trigger, 028's person functions, 025's own-emails function
STEP="the person functions"
awk '/^CREATE OR REPLACE FUNCTION public.crm_norm_value/{p=1} p{print} /^;$/{if(p) exit}' tests/lw0-standin-030.sql > "$T/a.sql"
awk '/^CREATE OR REPLACE FUNCTION public.crm_methods_before/{p=1} p{print} /^;$/{if(p) exit}' tests/lw0-standin-030.sql >> "$T/a.sql"
echo 'create trigger crm_methods_norm before insert or update on public.crm_contact_methods for each row execute function public.crm_methods_before();' >> "$T/a.sql"
awk '/^create or replace function public.person_first/{p=1} p{print} /^revoke execute on function public.person_link\(/{exit}' migrations/028_shared_records.sql >> "$T/a.sql"
echo "create or replace function public.offer_nsn(t text) returns text language sql immutable as \$\$ select regexp_replace(coalesce(t, ''), '\D', '', 'g') \$\$;" >> "$T/a.sql"
awk '/^create or replace function public.offer_agent_own/{p=1} p{print} /\$\$;$/{if(p) exit}' migrations/025_offer_mail_agent_own.sql >> "$T/a.sql"
run "$T/a.sql"
run tests/appraisal-sharing-signing-standin.sql
# 029's guard on an agreement's signature (the ID checked in person; each person their own email), word for word
awk '/^create or replace function public.offer_photo_id_ok/{p=1} /^create or replace function public.guard_signature_identity/{p=1} p{print} p&&/\$\$;$/{p=0}' migrations/029_signing_places_marks.sql > "$T/id.sql"
grep '^create trigger signatures_identity ' migrations/029_signing_places_marks.sql >> "$T/id.sql"
run "$T/id.sql"
# the leads tables the report's own tables and triggers hang off, word for word
awk '/^create table public.leads \(/{p=1} p{print} /^\);$/{if(p) exit}' migrations/059_leads.sql > "$T/b.sql"
awk '/^create table public.crm_communications \(/{p=1} p{print} /^\);$/{if(p) exit}' tests/leads-standin.sql >> "$T/b.sql"
awk '/^create table public.crm_tasks \(/{p=1} p{print} /^\);$/{if(p) exit}' tests/leads-standin.sql >> "$T/b.sql"
echo "alter table public.crm_tasks add column lead_id uuid references public.leads(id) on delete cascade;" >> "$T/b.sql"
run "$T/b.sql"
# the report, texts and contact migrations 092 follows on live. Their functions name leads tables this chain leaves out, so bodies aren't checked
for f in 068_sales_report 069_report_follow_up 071_sales_texts 072_contact_profiles 076_settings_where 077_texts_suburbs 078_text_signup 079_address_questions 090_sale_wording; do run migrations/$f.sql "-c check_function_bodies=off"; done
AD=migrations/091_comparable_adverts.sql; ADN="'agent_dwellhub_adverts', 'sale_advert', "; [ "${BEFORE:-}" != 091 ] || { AD=; ADN=; }
for f in migrations/089_pale_dots.sql $AD ${EXTRA:-}; do run "$f"; done
# the pieces really are there (awk copies some of them out of other files, and would copy nothing without a word)
STEP="the last look"
psql -X -d "$DB" -q -v ON_ERROR_STOP=1 -c "do \$c\$ declare m text; begin
  select string_agg(n, ', ') into m from unnest(array['person_link', 'person_find', 'person_joint', 'crm_norm_value', 'offer_agent_own', 'vendor_sign', 'agent_sign_in_person', 'require_open', 'claim_my_agreements', 'guard_signature_identity', 'offer_photo_id_ok',
    'dwellhub_current', 'report_texts_page', ${ADN}'appraisal_snapshot_build']) n where not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = n);
  if m is not null then raise exception 'missing: %', m; end if;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'report_signups' and column_name = 'own_away') then raise exception '079 is not on'; end if;
end \$c\$"
BUILT=1; echo "built $DB: ready for ${BEFORE:-092}"
