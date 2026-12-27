#!/bin/bash
# Makes as_tpl, the local copy migration 113's tests run on (a LOCAL PostgreSQL only, never the live project): tests/tell-claude-build.sh's copy with
# 111 on it, as live has. 112 (Small bundle) replaces nothing 113 calls, so it is left out.
# Run:  bash onboarding/tests/autosave-build.sh        (about 20 seconds)
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; S="sudo -u postgres"
bash "$O/tests/tell-claude-build.sh"; cd /tmp
$S dropdb --if-exists --force as_tpl 2>/dev/null; $S createdb -T tc_tpl as_tpl
{ echo 'begin;'; cat "$O/migrations/111_tell_claude.sql"; echo 'commit;'; } | $S psql -d as_tpl -v ON_ERROR_STOP=1 -q -f - >/dev/null
echo "as_tpl ready"
