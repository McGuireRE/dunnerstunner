-- Undo of 132_marketing_list.sql. Put the old page back first, then run this. It is only possible before anything has been sent or saved at the new prices:
-- the old page reads a look 21 copy as the oldest look there is, and knows no price list.
-- It stops once an appraisal has been sent at look 21, or a choice has been saved with its price list: without "book" those would be read as old prices.
set local lock_timeout = '5s';
do $c$ begin
  if exists (select 1 from appraisal_snapshots where content->>'look' ~ '^[0-9]+$' and (content->>'look')::int >= 21) then raise exception 'An appraisal has been sent with the open list. Undoing 132 would change how it is read, so stop and talk to Tim.'; end if;
  if exists (select 1 from appraisal_vendor_plans where plan ? 'book') or exists (select 1 from property_timelines where campaign_package ? 'book')
    or exists (select 1 from agreements where config->'campaign' ? 'book') then raise exception 'A marketing choice has been saved at today''s prices. Undoing 132 would lose which prices it was made at, so stop and talk to Tim.'; end if;
end $c$;
do $x$
declare r record; d text;
begin
  for r in select * from (values
    ('public.agent_appraisal_send(uuid,text[],text,text,jsonb)', '7412ace6921e2685ae036c400074042e', $s$  -- 132: the new page names the price list its packages are at, and its copy is drawn as the open list (look 21). The draft takes that number here, whenever it was written,
  -- so it and its copy agree. The page before it names none, and is sealed at 20 as it always was
  if public.price_book(p_extras->'book') is not null then
    update public.appraisal_views v set sections = (select jsonb_agg(case when s->>'type' = 'plans' then s || jsonb_build_object('book', public.price_book(p_extras->'book')) else s end order by i)
      from jsonb_array_elements(v.sections) with ordinality as e(s, i)) where v.id = r.id and exists (select 1 from jsonb_array_elements(v.sections) s where s->>'type' = 'plans' and public.price_book(s->'book') is distinct from public.price_book(p_extras->'book'));
  end if;
  built := public.appraisal_snapshot_build(r.id, p_extras);
  if public.price_book(p_extras->'book') is not null then built := jsonb_set(built, '{content,look}', '21'); end if;
$s$, $s$  built := public.appraisal_snapshot_build(r.id, p_extras);
$s$),
    ('public.vendor_appraisal_plan_save(uuid,jsonb)', '996377e869007f8bb282fade6bd15f1d', $s$  clean := public.appraisal_plan_clean(p_plan, s.content, false);
  -- 132: never at older prices than the copy it is for, unless they have been shown them: an earlier version of this appraisal was sent at them, or a plan Tim settled on it is
  if coalesce(public.price_book(clean->'book'), 1) < public.copy_book(s.content)
     and not exists (select 1 from public.appraisal_snapshots e where e.chain_id = s.chain_id and e.version < s.version and public.copy_book(e.content) <= coalesce(public.price_book(clean->'book'), 1))
     and not exists (select 1 from public.appraisal_vendor_plans t where t.chain_id = s.chain_id and t.email = 'from-tim' and coalesce(public.price_book(t.plan->'book'), 1) <= coalesce(public.price_book(clean->'book'), 1)) then
    raise exception 'The prices have changed since this list was started. Open your appraisal again, then send it';
  end if;
$s$, $s$  clean := public.appraisal_plan_clean(p_plan, s.content, false);
$s$),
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
drop function public.copy_book(jsonb);
drop function public.price_book(jsonb);
drop function public.plan_ticks(jsonb);
