-- Undoes 127: appraisals sent from here on are sealed at look 18 again. Run it BEFORE the old page goes back. It stops if an appraisal has been sent at look 19, because
-- the page before 127 would draw that one at look 1: leave the new page in place instead (it draws both), or take a copy and ask Tim before going further.
-- With the new page staying, and only the number to go back:  set local app.endings_undo = 'the page still draws look 19';
set local lock_timeout = '5s';
do $x$ declare d text; begin
  if coalesce(current_setting('app.endings_undo', true), '') <> 'the page still draws look 19' and exists (select 1 from public.appraisal_snapshots where (content->>'look')::int >= 19) then
    raise exception 'An appraisal has been sent at look 19, so 127 stays'; end if;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '13d5391d2fd0b2cb15f069a27888a4d2' then
    raise exception 'appraisal_snapshot_build has been changed again since 127. Nothing was undone: take its line out by hand'; end if;
  d := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), '''look'', 19,', '''look'', 18,'); execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '58c55aa80dcd34c74e1542ff3143f363' then
    raise exception '127 undo: appraisal_snapshot_build did not come back as 122 left it'; end if;
end $x$;
