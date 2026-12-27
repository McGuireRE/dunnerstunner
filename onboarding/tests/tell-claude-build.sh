#!/bin/bash
# Makes tc_tpl, the local copy migration 111's tests run on (a LOCAL PostgreSQL only, never the live project): tests/one-profile-build.sh's copy, then
# 105 and 106, and 100's is_agent() (100's other lines need The Quiet List's tables). 110 changes nothing 111 uses, so it is left out.
# Run:  bash onboarding/tests/tell-claude-build.sh        (about 35 seconds)
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; S="sudo -u postgres"
bash "$O/tests/one-profile-build.sh"; cd /tmp
$S dropdb --if-exists --force tc_tpl 2>/dev/null; $S createdb -T op_tpl tc_tpl
{ echo 'begin; create table if not exists auth.mfa_factors (id uuid default gen_random_uuid(), user_id uuid, status text);'
  cat "$O/migrations/105_one_profile.sql" "$O/migrations/106_profile_pictures.sql"; sed '/^revoke execute on function public.ql_/d' "$O/migrations/100_portal_security.sql"; echo 'commit;'; } \
  | $S env PGOPTIONS='-c check_function_bodies=off' psql -d tc_tpl -v ON_ERROR_STOP=1 -q -f - >/dev/null
echo "tc_tpl ready"
