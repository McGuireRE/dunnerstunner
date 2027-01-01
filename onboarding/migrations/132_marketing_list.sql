-- The marketing list is open from the start, with the packages as buttons (Tim, 1:45pm 1 January 2027; "Build both", 2:59pm), at new prices: Elite $12,000 and
-- realestate.co.nz Bronze $85 ("make the premium 12k", "$85 for bronze", "Yes, Elite to $12,000"). The prices themselves are in catalogue.js, never here.
--   1. an appraisal sent from the new page is sealed at look 21 (they were 20), which is drawn as the open list. The new page says so by naming its price list as it
--      sends; the page before it names none, and seals 20 as it always has. One already sent keeps its number, so it keeps its swipe cards and its prices
--   2. "book", a whole number saying which price list a choice was made from, is kept with a seller's list, the plan he settles, a home's marketing package
--      and a sealed copy's packages. With none, it was chosen before today, and the page keeps its old prices
--   3. "start", the ticks he recommends when he has changed a package, goes into the sealed copy
--   4. a seller's list is never taken at older prices than the copy they have, unless an earlier version of that appraisal was sent at them,
--      or a plan Tim settled on it is
-- No stored row changes now. At Send, the draft has its price list's number put on its packages, so it and its copy agree.
-- Replaced, each checked first: agent_appraisal_send, vendor_appraisal_plan_save, appraisal_section_clean, appraisal_plan_clean, agent_campaign_package.
-- Undo: 132_marketing_list_undo.sql. This goes live first, then the page, never the other way round: the new page on the old database would lose which price list a copy was sent at.
set local lock_timeout = '5s';
-- one whole number from 1 to 99, or nothing
create function public.price_book(v jsonb) returns int language sql immutable set search_path = public as $$
  select case when jsonb_typeof(v) = 'number' and v #>> '{}' ~ '^[1-9][0-9]?$' then (v #>> '{}')::int end $$;
-- a list of ticks: { item: how many }, and nothing else in it. Nothing left: nothing at all
create function public.plan_ticks(v jsonb) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_object_agg(e.key, e.value) from jsonb_each(case when jsonb_typeof(v) = 'object' then v else '{}'::jsonb end) e
   where e.key ~ '^[A-Za-z0-9_]{1,40}$' and jsonb_typeof(e.value) = 'number' and e.value #>> '{}' ~ '^[1-9][0-9]?$' $$;
-- the price list a sealed copy's packages are at: 1 for one sent before today, which has no number
create function public.copy_book(c jsonb) returns int language sql immutable set search_path = public as $$
  select coalesce((select max(public.price_book(s->'book')) from jsonb_array_elements(case when jsonb_typeof(c->'sections') = 'array' then c->'sections' else '[]'::jsonb end) s where s->>'type' = 'plans'), 1) $$;
revoke all on function public.price_book(jsonb), public.plan_ticks(jsonb), public.copy_book(jsonb) from public, anon, authenticated;
do $x$
declare r record; d text;
begin
  for r in select * from (values
    ('public.agent_appraisal_send(uuid,text[],text,text,jsonb)', '323c52396760fd7b1d46c027f248c0b7', $s$  built := public.appraisal_snapshot_build(r.id, p_extras);
$s$, $s$  -- 132: the new page names the price list its packages are at, and its copy is drawn as the open list (look 21). The draft takes that number here, whenever it was written,
  -- so it and its copy agree. The page before it names none, and is sealed at 20 as it always was
  if public.price_book(p_extras->'book') is not null then
    update public.appraisal_views v set sections = (select jsonb_agg(case when s->>'type' = 'plans' then s || jsonb_build_object('book', public.price_book(p_extras->'book')) else s end order by i)
      from jsonb_array_elements(v.sections) with ordinality as e(s, i)) where v.id = r.id and exists (select 1 from jsonb_array_elements(v.sections) s where s->>'type' = 'plans' and public.price_book(s->'book') is distinct from public.price_book(p_extras->'book'));
  end if;
  built := public.appraisal_snapshot_build(r.id, p_extras);
  if public.price_book(p_extras->'book') is not null then built := jsonb_set(built, '{content,look}', '21'); end if;
$s$),
    ('public.vendor_appraisal_plan_save(uuid,jsonb)', '9619e8aa4c70b9e04b88d793a2013a11', $s$  clean := public.appraisal_plan_clean(p_plan, s.content, false);
$s$, $s$  clean := public.appraisal_plan_clean(p_plan, s.content, false);
  -- 132: never at older prices than the copy it is for, unless they have been shown them: an earlier version of this appraisal was sent at them, or a plan Tim settled on it is
  if coalesce(public.price_book(clean->'book'), 1) < public.copy_book(s.content)
     and not exists (select 1 from public.appraisal_snapshots e where e.chain_id = s.chain_id and e.version < s.version and public.copy_book(e.content) <= coalesce(public.price_book(clean->'book'), 1))
     and not exists (select 1 from public.appraisal_vendor_plans t where t.chain_id = s.chain_id and t.email = 'from-tim' and coalesce(public.price_book(t.plan->'book'), 1) <= coalesce(public.price_book(clean->'book'), 1)) then
    raise exception 'The prices have changed since this list was started. Open your appraisal again, then send it';
  end if;
$s$),
    ('public.appraisal_section_clean(jsonb)', 'ea94fe798163e49c3fe35d8da6b097ab', $s$when t = 'plans' then jsonb_build_object('included', public.ap_s(s->'included'),$s$, $s$when t = 'plans' then jsonb_build_object('included', public.ap_s(s->'included'), 'book', public.price_book(s->'book'), 'start', public.plan_ticks(s->'start'),$s$),
    ('public.appraisal_plan_clean(jsonb,jsonb,boolean)', 'd4bd0ef8a1b66a3cdd550302cf3681fa', $s$return jsonb_strip_nulls(jsonb_build_object('sel', clean,$s$, $s$return jsonb_strip_nulls(jsonb_build_object('book', public.price_book(p_plan->'book'), 'sel', clean,$s$),
    ('public.agent_campaign_package(uuid,jsonb,jsonb)', 'b7b2528b3e5ec4d8e85590ac9a2ce596', $s$'override', left(btrim(coalesce(p_package->>'override', '')), 20));
$s$, $s$'override', left(btrim(coalesce(p_package->>'override', '')), 20))
      || case when public.price_book(p_package->'book') is null then '{}'::jsonb else jsonb_build_object('book', public.price_book(p_package->'book')) end;
$s$)
  ) as z(fn, was, b, a) loop
    if md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '% has changed since 132 was written. Bring its new lines in first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if (length(d) - length(replace(d, r.b, ''))) <> length(r.b) then raise exception '132: % isn''t as expected', r.fn; end if;
    execute replace(d, r.b, r.a);
  end loop;
end $x$;
