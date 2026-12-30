-- Undoes 122. Put the old page back first. Nothing kept is lost: the homes, agreements and appraisals made with it stay, as ordinary ones (a basic appraisal not
-- sent yet opens as one whose set-up isn't finished). It stops if a basic appraisal has been sent and could be sent again as an updated version, because the old
-- page would give that update the closing panel: take a copy and ask Tim before going further.
set local lock_timeout = '5s';
do $x$ begin
  if exists (select 1 from public.appraisal_views where status = 'sent' and setup->'basic' = 'true'::jsonb) then raise exception 'A basic appraisal has been sent, so 122 stays'; end if;
end $x$;
do $x$ declare d text; begin
  d := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), ' and r.setup->''basic'' is distinct from ''true''::jsonb and not exists', ' and not exists');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '32f447e76cb50fd0c7611b51993b128b' then
    raise exception 'appraisal_snapshot_build has been changed again since 122. Nothing was undone: take its condition out by hand'; end if;
end $x$;
drop trigger appraisal_views_basic on public.appraisal_views;
drop function public.appraisal_basic_ready(), public.agent_quick_list(uuid, uuid, text, boolean, jsonb);
