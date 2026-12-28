#!/bin/bash
# Makes pro_tpl, the local copy the Professionals tests (115) run on (a LOCAL PostgreSQL only, never the live project): tests/search-build.sh's copy with
# 114 on it, then 112, which changes double_plan too. SKIP_BASE=1 uses the op_tpl already there. Run:  bash onboarding/tests/professionals-build.sh   (about 45 seconds)
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; export WITH114=1 DB=pro_tpl; bash "$O/tests/search-build.sh"; cd /tmp
{ echo 'begin;'; cat "$O"/migrations/112_*.sql; echo 'commit;'; } | sudo -u postgres env PGOPTIONS='-c check_function_bodies=off' psql -d pro_tpl -v ON_ERROR_STOP=1 -q -f - >/dev/null
echo "pro_tpl ready"
