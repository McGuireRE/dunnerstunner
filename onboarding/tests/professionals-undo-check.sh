#!/bin/bash
# Is tests/professionals-undo.sql a true undo of 115? (a LOCAL PostgreSQL only, never the live project.) On a throwaway copy of pro_tpl
# (professionals-build.sh) it takes a fingerprint of every function and who may call it, puts 115 on, runs the undo, and takes it again. double_known is
# left as 115 wrote it on purpose (the undo file says why), so it isn't counted. Run:  bash onboarding/tests/professionals-undo-check.sh   (about 5 seconds)
set -eu
O="$(cd "$(dirname "$0")/.." && pwd)"; D="pro_undo_$$"; cd /tmp; P() { sudo -u postgres psql -Atq -d "$D" -v ON_ERROR_STOP=1 "$@"; }
sudo -u postgres createdb -T pro_tpl "$D"; trap 'sudo -u postgres dropdb "$D"' EXIT
H="select md5(string_agg(md5(pg_get_functiondef(p.oid))||coalesce(p.proacl::text,''),',' order by p.oid::regprocedure::text)) from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f' and p.proname<>'double_known'"
A="$(P -c "$H")"; { echo 'begin;'; cat "$O/migrations/115_professionals.sql"; echo 'commit;'; } | P -f - >/dev/null
M="$(P -c "$H")"; P -f - < "$O/tests/professionals-undo.sql" >/dev/null; B="$(P -c "$H")"
[ "$A" != "$M" ] && [ "$A" = "$B" ] && echo "ok, every function is as it was before 115" || { echo "FAILED: before $A, after the undo $B"; exit 1; }
