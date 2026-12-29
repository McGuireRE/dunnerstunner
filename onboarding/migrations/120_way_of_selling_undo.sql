-- Undoes 120. Put the old page back first. It stops if a seller has picked a way of selling, or Tim has used one (kept history), or an appraisal has been
-- sent at look 18 (the old page would draw it at look 1). Take a copy and ask Tim before going further.
set local lock_timeout = '5s';
do $x$ begin
  if exists (select 1 from public.appraisal_events where kind in ('method_chosen', 'method_used')) then raise exception 'A way of selling has been picked, so 120 stays'; end if;
  if exists (select 1 from public.appraisal_snapshots where (content->>'look')::int >= 18) then raise exception 'An appraisal has been sent with the ways to sell (look 18), so 120 stays'; end if;
end $x$;
do $x$ declare d text; begin
  d := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), '''look'', 18,', '''look'', 17,');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '2595d33b193e104d7ca52486103f9c41' then
    raise exception 'appraisal_snapshot_build has been changed again since 120. Nothing was undone: take its line out by hand'; end if;
end $x$;
do $x$ declare d text; begin
  d := replace(pg_get_functiondef('public.vendor_appraisal_proceed(uuid)'::regprocedure), '''method'', case when coalesce((s.content->>''look'')::int, 1) < 18 then s.content->''fields''->''method''->>''name'' else coalesce(public.ap_way_words(coalesce(
            (select e.detail->>''method'' from public.appraisal_events e where e.snapshot_id = s.id and e.kind = ''method_used'' order by e.id desc limit 1), s.content->''fields''->''method''->>''key'')), (select x from unnest(array[''Auction'', ''Tender'', ''Deadline sale'', ''Price by negotiation'', ''Fixed price'', ''Expressions of interest'', ''Timed sale'', ''Ballot'']) x where x = s.content->''fields''->''method''->>''name'')) end,', '''method'', s.content->''fields''->''method''->>''name'',');
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.vendor_appraisal_proceed(uuid)'::regprocedure)) <> 'fc8db9d250c8778259f2ddf9b9b6d86d' then
    raise exception 'vendor_appraisal_proceed has been changed again since 120. Nothing was undone: take its line out by hand'; end if;
end $x$;
drop function public.agent_method_use(uuid, text), public.vendor_method_choose(uuid, text), public.vendor_method_state(uuid), public.ap_way_words(text);
alter table public.appraisal_events drop constraint appraisal_events_kind_check;
alter table public.appraisal_events add constraint appraisal_events_kind_check check (kind in ('sent', 'opened', 'proceeded', 'plan_built', 'update_asked', 'expiry_done', 'shared', 'share_stopped', 'change_asked', 'withdrawn', 'answer_changed',
  'fee_asked', 'fee_offered'));
