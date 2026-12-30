#!/bin/bash
# Makes pt_tpl, the local copy migration 121's test runs on (a LOCAL PostgreSQL only, never the live project): tests/seal-build.sh's copy (up to 115), then what
# went live after it: 116 to 120. Run:  bash onboarding/tests/people-time-build.sh        (about 20 seconds; SKIP_BASE=1 uses the op_tpl already there)
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; S="sudo -u postgres"
bash "$O/tests/seal-build.sh"; cd /tmp; $S dropdb --if-exists --force pt_tpl 2>/dev/null; $S createdb -T sl_tpl pt_tpl
for f in 116_seal_by_hand 117_tenure 118_seller_plans 119_sign_up_page 120_way_of_selling; do
  { echo 'begin;'; cat "$O/migrations/$f.sql"; echo 'commit;'; } | $S env PGOPTIONS='-c check_function_bodies=off' psql -d pt_tpl -v ON_ERROR_STOP=1 -q -f - >/dev/null || { echo "FAIL $f"; exit 1; }
done
echo "pt_tpl ready"
