-- Undoes 138. Put the old page back first: the old page doesn't know a short appraisal's extras, and would leave them off. Nothing kept is lost: the homes, appraisals and draft
-- agreements made with it stay. It stops while a short appraisal that has grown is still unsent, or has been sent and could be sent again, because the old page would draw it as one page:
-- take a copy and ask Tim before going further. The same for questions he wrote on one and then took off, which the old page would ask again. One with nothing added yet opens on the old page as the basic appraisal it is.
set local lock_timeout = '5s';
do $x$ begin
  if exists (select 1 from public.appraisal_views where setup->'basic' = 'true'::jsonb and case when jsonb_typeof(setup->'extras') = 'array' then jsonb_array_length(setup->'extras') > 0 or (asks is not null and asks->>'mode' is distinct from 'none') else false end) then
    raise exception 'A short appraisal has extras or questions on it, so 138 stays'; end if;
end $x$;
create or replace function public.ask_for(v public.appraisal_views) returns jsonb language sql stable security definer set search_path = public as $f$
  select case when v.asks is not null then public.ask_set(v.asks) when v.setup->'basic' is not distinct from 'true'::jsonb then public.ask_defaults() || '{"mode":"none"}'::jsonb else public.ask_defaults() end
$f$;
do $x$ declare d text; a text := 'new.status = ''sent'' and (new.asks is null or (new.setup->''basic'' = ''true''::jsonb and jsonb_typeof(new.setup->''extras'') = ''array'' and not (new.setup->''extras'' ? ''ask''))) then'; begin
  d := pg_get_functiondef('public.appraisal_asks_kept()'::regprocedure);
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'appraisal_asks_kept has been changed again since 138. Nothing was undone: take its words out by hand'; end if;
  execute replace(d, a, 'new.status = ''sent'' and new.asks is null then');
  if md5((select prosrc from pg_proc where oid = 'public.ask_for(public.appraisal_views)'::regprocedure)) <> '73eade93d1f8dee30812e37d5d94b466'
    or md5((select prosrc from pg_proc where oid = 'public.appraisal_asks_kept()'::regprocedure)) <> 'b87623818b15a6e087e5b11a2ef0dce0' then raise exception 'They did not come back as they were. Nothing was undone'; end if;
end $x$;
drop trigger agreements_offers_then_fee on public.agreements;
drop function public.agreement_fee_first();
drop function public.agent_home_start(uuid, uuid, text, boolean, jsonb, uuid, boolean);
drop function public.agent_home_agree(uuid);
-- last: the home's file goes back to taking everything from an agreement when its package comes across
do $x$ declare d text := pg_get_functiondef('public.agreement_after()'::regprocedure); a text := $a$  if tg_op = 'UPDATE' and new.config->'quick'->>'mk' = 'camp' and old.config->'quick'->>'mk' is null and row(coalesce(new.config->>'title', ''), coalesce(new.config->>'owners', '')) is not distinct from row(coalesce(old.config->>'title', ''), coalesce(old.config->>'owners', ''))
     and row(new.property_id, new.status, new.address, new.answers) is not distinct from row(old.property_id, old.status, old.address, old.answers) then return new; end if;   -- the package in Your campaign coming across by itself (138), as above
$a$; begin
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'agreement_after has been changed again since 138. Nothing was undone: take its words out by hand'; end if;
  execute replace(d, a, '');
  if md5((select prosrc from pg_proc where oid = 'public.agreement_after()'::regprocedure)) <> '9fc919656afb9193d2b1cd5b4430e9e0' then raise exception 'It did not come back as it was. Nothing was undone'; end if;
end $x$;
