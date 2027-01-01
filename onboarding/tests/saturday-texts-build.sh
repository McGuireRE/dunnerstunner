#!/bin/bash
# The local copies tests/saturday-texts-rollback.js runs on (a LOCAL PostgreSQL only, never the live project): st0 as live is before 129, st1 with 129 on.
# First: bash onboarding/tests/data-care-build.sh (it makes dc_tpl). Then this. Then run saturday-texts-practice.sql inside begin; ... rollback; on each.
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; S="sudo -u postgres"; cd /tmp
$S dropdb --if-exists st0; $S dropdb --if-exists st1; $S createdb -T dc_tpl st0
q(){ $S psql -d "$1" -v ON_ERROR_STOP=1 -1 -q -f - >/dev/null; }
for n in 090_sale_wording 095_data_care; do q st0 < "$O/migrations/$n.sql"; done
# 018's count of the day's hits, which that copy leaves out
(echo 'alter table public.offer_hits add column if not exists net text, add column if not exists property_id uuid;'; sed -n '/^create or replace function public.offer_hit_count/,/\$\$;/p' "$O/migrations/018_offer_form.sql") | q st0
$S createdb -T st0 st1; q st1 < "$O/migrations/129_sales_look_back.sql"; echo "st0 and st1 ready"
