-- The marketing list is open from the start, with the packages as buttons (Tim, 1:45pm 1 January 2027; "Build both", 2:59pm), at new prices: Elite $12,000 and
-- realestate.co.nz Bronze $85 ("make the premium 12k", "$85 for bronze", "Yes, Elite to $12,000"). The prices themselves are in catalogue.js, never here.
--   1. appraisals sent from here on are sealed at look 21 (they were 20), which the page draws as the open list. One already sent keeps its number, so it
--      keeps its swipe cards and the prices it was sent with
--   2. "book", a whole number saying which price list a choice was made from, is kept with a seller's list, the plan he settles, a home's marketing package
--      and a sealed copy's packages. With none, it was chosen before today, and the page keeps its old prices
--   3. "start", the ticks he recommends when he has changed a package, goes into the sealed copy
-- No stored row changes. Replaced, each checked first: appraisal_snapshot_build, appraisal_section_clean, appraisal_plan_clean, agent_campaign_package.
-- Undo: 132_marketing_list_undo.sql. The page goes live first: it draws 20 and 21 both, but the page before it reads a 21 as the oldest look there is.
set local lock_timeout = '5s';
-- one whole number from 1 to 99, or nothing
create function public.price_book(v jsonb) returns int language sql immutable set search_path = public as $$
  select case when jsonb_typeof(v) = 'number' and v #>> '{}' ~ '^[1-9][0-9]?$' then (v #>> '{}')::int end $$;
-- a list of ticks: { item: how many }, and nothing else in it. Nothing left: nothing at all
create function public.plan_ticks(v jsonb) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_object_agg(e.key, e.value) from jsonb_each(case when jsonb_typeof(v) = 'object' then v else '{}'::jsonb end) e
   where e.key ~ '^[A-Za-z0-9_]{1,40}$' and jsonb_typeof(e.value) = 'number' and e.value #>> '{}' ~ '^[1-9][0-9]?$' $$;
revoke all on function public.price_book(jsonb), public.plan_ticks(jsonb) from public, anon, authenticated;
do $x$
declare r record; d text;
begin
  for r in select * from (values
    ('public.appraisal_snapshot_build(uuid,jsonb)', '179d7044be6421b8273f0adb5f677eae', $s$'look', 20,$s$, $s$'look', 21,$s$),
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
