#!/bin/bash
# The local copies tests/saturday-texts-rollback.js runs on (a LOCAL PostgreSQL only, never the live project): st0 as live is before 129, st1 with 129 on.
# First: bash onboarding/tests/data-care-build.sh (it makes dc_tpl). Then this. Then run saturday-texts-practice.sql inside begin; ... rollback; on each.
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; S="sudo -u postgres"; cd /tmp
$S dropdb --if-exists st0; $S dropdb --if-exists st1; $S createdb -T dc_tpl st0
q(){ $S psql -d "$1" -v ON_ERROR_STOP=1 -1 -q -f - >/dev/null; }
for n in 090_sale_wording 095_data_care; do q st0 < "$O/migrations/$n.sql"; done
# 018's count of the day's hits, which that copy leaves out
(echo 'alter table public.offer_hits add column if not exists net text, add column if not exists property_id uuid; alter table public.offer_settings add column if not exists net_salt text not null default gen_random_uuid()::text;'; sed -n '/^create or replace function public.offer_hit_count/,/\$\$;/p;/^create.* function public.offer_net/,/\$\$;/p' "$O/migrations/018_offer_form.sql") | q st0
# 110 as live has it (it reads a column of the person that copy leaves out), so every function 130 and 131 check is live's own text
echo "alter table public.crm_contacts add column if not exists custom jsonb not null default '{}';" | q st0; q st0 < "$O/migrations/110_report_ways_in.sql"
$S createdb -T st0 st1; q st1 < "$O/migrations/129_sales_look_back.sql"; echo "st0 and st1 ready"
