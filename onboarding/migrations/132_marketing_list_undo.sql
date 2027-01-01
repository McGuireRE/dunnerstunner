-- Undo of 132_marketing_list.sql. Put the old page back after this, never before: the old page reads a look 21 copy as the oldest look there is.
-- It stops once an appraisal has been sent at look 21, or a choice has been saved with its price list: without "book" those would be read as old prices.
set local lock_timeout = '5s';
do $c$ begin
  if exists (select 1 from appraisal_snapshots where content->>'look' ~ '^[0-9]+$' and (content->>'look')::int >= 21) then raise exception 'An appraisal has been sent with the open list. Undoing 132 would change how it is read, so stop and talk to Tim.'; end if;
  if exists (select 1 from appraisal_vendor_plans where plan ? 'book') or exists (select 1 from property_timelines where campaign_package ? 'book') then raise exception 'A marketing choice has been saved at today''s prices. Undoing 132 would lose which prices it was made at, so stop and talk to Tim.'; end if;
end $c$;
do $x$
declare r record; d text;
begin
  for r in select * from (values
    ('public.appraisal_snapshot_build(uuid,jsonb)', '412ddbce0088f0a8c0e85db5d0a63908', $s$'look', 21,$s$, $s$'look', 20,$s$),
    ('public.appraisal_section_clean(jsonb)', 'a26a76956d49cb4fc2e3bcbf14bf071d', $s$when t = 'plans' then jsonb_build_object('included', public.ap_s(s->'included'), 'book', public.price_book(s->'book'), 'start', public.plan_ticks(s->'start'),$s$, $s$when t = 'plans' then jsonb_build_object('included', public.ap_s(s->'included'),$s$),
    ('public.appraisal_plan_clean(jsonb,jsonb,boolean)', '8fccc3c39968d745adca6860ed0b58d3', $s$return jsonb_strip_nulls(jsonb_build_object('book', public.price_book(p_plan->'book'), 'sel', clean,$s$, $s$return jsonb_strip_nulls(jsonb_build_object('sel', clean,$s$),
    ('public.agent_campaign_package(uuid,jsonb,jsonb)', '2e09e353a89bb4f7f40bc21ba2c4262d', $s$'override', left(btrim(coalesce(p_package->>'override', '')), 20))
      || case when public.price_book(p_package->'book') is null then '{}'::jsonb else jsonb_build_object('book', public.price_book(p_package->'book')) end;
$s$, $s$'override', left(btrim(coalesce(p_package->>'override', '')), 20));
$s$)
  ) as z(fn, was, b, a) loop
    if md5((select prosrc from pg_proc where oid = r.fn::regprocedure)) <> r.was then raise exception '% has changed since 132. Bring its new lines in first', r.fn; end if;
    d := pg_get_functiondef(r.fn::regprocedure); if (length(d) - length(replace(d, r.b, ''))) <> length(r.b) then raise exception '132 undo: % isn''t as expected', r.fn; end if;
    execute replace(d, r.b, r.a);
  end loop;
end $x$;
drop function public.price_book(jsonb);
drop function public.plan_ticks(jsonb);
