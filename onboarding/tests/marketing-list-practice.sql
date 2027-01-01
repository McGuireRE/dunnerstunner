-- Migration 132's practice run (the open marketing list). marketing-list-rollback.js puts the migration and its undo in, and writes marketing-list-practice.sql.
-- One statement: it puts 132 on, checks it, takes it off, checks that, puts it on again and uses it, then raises, so nothing is kept. Invented homes, people
-- and ticks only, prints true and false only, and sends no email. Each build of a sealed copy reads the whole Sales library, so only the two newest real
-- appraisals are built (before, after and undone), beside the invented ones.
do $rb$
declare c jsonb := '[]'; r record; j jsonb; a jsonb; k jsonb; u uuid[]; agent text; owner1 text; pid uuid; aid uuid; aid2 uuid; sid uuid; sid0 uuid; aid3 uuid; sid3 uuid; sid4 uuid; aid4 uuid; tid uuid; td date := (now() at time zone 'Pacific/Auckland')::date;
  secs jsonb; funcs text; funcs2 text; whole text; acls text; rows_ text; trg text; pol text; said text; mine constant text[] := array['agent_appraisal_send', 'appraisal_section_clean', 'appraisal_plan_clean', 'agent_campaign_package', 'vendor_appraisal_plan_save', 'copy_book', 'price_book', 'plan_ticks'];
  seen constant text := 'select md5(coalesce((select string_agg(to_jsonb(q)::text, ''|'' order by q.id) from public.appraisal_snapshots q), '''') || coalesce((select string_agg(to_jsonb(q)::text, ''|'' order by q.id) from public.appraisal_views q), '''') || coalesce((select string_agg(to_jsonb(q)::text, ''|'' order by q.id) from public.appraisal_vendor_plans q), '''') || coalesce((select string_agg(to_jsonb(q)::text, ''|'' order by q.id) from public.property_timelines q), '''') || coalesce((select string_agg(to_jsonb(q)::text, ''|'' order by q.id) from public.agreements q), ''''))';
  others constant text := 'select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''''), '','' order by p.oid)) from pg_proc p where p.pronamespace = ''public''::regnamespace and p.prokind = ''f'' and p.proname <> all ($1)';
  ways constant text := 'select string_agg(p.proname || coalesce(p.proacl::text, '''') || p.prosecdef::text || p.provolatile::text || coalesce(array_to_string(p.proconfig, '',''), ''''), ''|'' order by p.proname) from pg_proc p where p.pronamespace = ''public''::regnamespace and p.proname = any ($1[1:4])';
begin
  select array_agg(id) into u from (select id from auth.users order by id limit 1) q;
  if coalesce(cardinality(u), 0) < 1 then u := array['00000000-0000-4000-8000-0000000000e4']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  secs := '[{"type":"prep","items":[{"what":"Repaint the lounge","why":"RB"}]},{"type":"plans","items":[{"key":"premium","name":"Premium","price":6000,"rec":true}]},{"type":"closer","button":"Let''s plan your campaign"}]';
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB sent', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', secs) returning id into aid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB new', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}',
    jsonb_set(secs, '{1}', '{"type":"plans","book":2,"start":{"photosign":1,"star2":2,"bad one":1,"x":"1","y":1.5,"z":0,"q":{"a":1}},"more":"no","items":[{"key":"custom","name":"Your list","rec":true}]}')) returning id into aid2;
  perform set_config('request.jwt.claims', agent, true);
  sid0 := (public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim')->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_appraisal_plan_save(sid0, '{"sel":{"lim":1,"star2":1},"band":"tm_mid","base":"premium","total":5000,"book":2}');
  c := c || jsonb_build_array(jsonb_build_array('before: a price list is not kept', not exists (select 1 from public.appraisal_vendor_plans where snapshot_id = sid0 and plan ? 'book')));
  perform set_config('request.jwt.claims', '', true);

  create temp table rb_was on commit drop as select v.id, null::jsonb b, null::text e from (select id from public.appraisal_views where id not in (aid, aid2) order by created_at desc limit 2) v union all values (aid, null::jsonb, null::text), (aid2, null, null);
  for r in select id from rb_was loop begin j := public.appraisal_snapshot_build(r.id, null); update rb_was set b = j where id = r.id; exception when others then said := sqlerrm; update rb_was set e = said where id = r.id; end; end loop;
  c := c || jsonb_build_array(jsonb_build_array('before: every one is sealed at 20', not exists (select 1 from rb_was where b is not null and b->'content'->>'look' is distinct from '20')), jsonb_build_array('the invented ones can be sealed', (select count(*) = 2 from rb_was where id in (aid, aid2) and b is not null)));
  execute seen into rows_; execute others into funcs using mine; execute ways into acls using mine; execute others into whole using array[]::text[];
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into trg from pg_trigger where not tgisinternal; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol from pg_policies q;

  execute $m$-- The marketing list is open from the start, with the packages as buttons (Tim, 1:45pm 1 January 2027; "Build both", 2:59pm), at new prices: Elite $12,000 and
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
$m$;

  execute others into funcs2 using mine; c := c || jsonb_build_array(jsonb_build_array('no other function changed', funcs2 = funcs)); execute ways into funcs2 using mine; c := c || jsonb_build_array(jsonb_build_array('who may use the five is as it was', funcs2 = acls)); execute seen into said;
  c := c || jsonb_build_array(jsonb_build_array('no stored row changed', said = rows_), jsonb_build_array('no trigger changed', trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal)),
    jsonb_build_array('no access rule changed', pol = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q)),
    jsonb_build_array('the two helpers are nobody''s to call', not exists (select 1 from pg_proc p, unnest(array['anon', 'authenticated']) w where p.pronamespace = 'public'::regnamespace and p.proname in ('price_book', 'plan_ticks', 'copy_book') and has_function_privilege(w, p.oid, 'execute'))),
    jsonb_build_array('a price list is a whole number', public.price_book('2') = 2 and public.price_book('99') = 99 and public.price_book('0') is null and public.price_book('100') is null and public.price_book('"2"') is null and public.price_book('1.5') is null and public.price_book('null') is null and public.price_book(null) is null and public.price_book('{}') is null),
    jsonb_build_array('ticks are ticks', public.plan_ticks('{"a":1,"b c":1,"d":"1","e":0,"f":1.5,"g":{},"h":12}') = '{"a":1,"h":12}' and public.plan_ticks('{}') is null and public.plan_ticks('[1]') is null and public.plan_ticks(null) is null));
  for r in select * from rb_was loop
    begin j := public.appraisal_snapshot_build(r.id, null); said := null; exception when others then j := null; said := sqlerrm; end;
    if r.id = aid2 then a := (select s from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'plans');
      c := c || jsonb_build_array(jsonb_build_array('his own list goes into the sealed copy, and only real ticks', a->'book' = '2' and a->'start' = '{"photosign":1,"star2":2}' and not a ? 'more'), jsonb_build_array('before, neither did', not (select s from jsonb_array_elements(r.b->'content'->'sections') s where s->>'type' = 'plans') ?| array['book', 'start']));
      k := (select jsonb_agg(case when s->>'type' = 'plans' then s - 'book' - 'start' else s end order by n) from jsonb_array_elements(j->'content'->'sections') with ordinality z(s, n)); j := jsonb_set(j, '{content,sections}', k); end if;
    c := c || jsonb_build_array(jsonb_build_array('from the page before this one it is sealed just as it was, at 20', said is not distinct from r.e and (r.b is null or j = r.b)));
  end loop;
  begin execute $m$-- The marketing list is open from the start, with the packages as buttons (Tim, 1:45pm 1 January 2027; "Build both", 2:59pm), at new prices: Elite $12,000 and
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
$m$; c := c || '[["a second time is refused", false]]'; exception when others then c := c || jsonb_build_array(jsonb_build_array('a second time is refused', sqlerrm like '%already exists%' or sqlerrm like '%has changed since 132%')); end;

  execute $u$-- Undo of 132_marketing_list.sql. Put the old page back first, then run this. It is only possible before anything has been sent or saved at the new prices:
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
$u$;
  execute others into funcs2 using array[]::text[]; c := c || jsonb_build_array(jsonb_build_array('undone: every function is as it was', funcs2 = whole), jsonb_build_array('undone: the helpers are gone', not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname in ('price_book', 'plan_ticks'))));
  for r in select * from rb_was where b is not null loop c := c || jsonb_build_array(jsonb_build_array('undone: sealed just as before', public.appraisal_snapshot_build(r.id, null) = r.b)); end loop;

  execute $m$-- The marketing list is open from the start, with the packages as buttons (Tim, 1:45pm 1 January 2027; "Build both", 2:59pm), at new prices: Elite $12,000 and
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
$m$;
  begin insert into public.agreements (property_id, address, status, config) values (pid, '9 Rbhome Street, Rbvale', 'draft', '{"campaign":{"pkg":"elite","book":2}}'); execute $u$-- Undo of 132_marketing_list.sql. Put the old page back first, then run this. It is only possible before anything has been sent or saved at the new prices:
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
$u$; said := 'it ran';
  exception when others then said := sqlerrm; end; c := c || jsonb_build_array(jsonb_build_array('the undo stops once an agreement holds today''s prices', said like 'A marketing choice has been saved%'));
  -- used: an earlier sent copy, a new one, a seller's list, his plan, and the home's package
  perform set_config('request.jwt.claims', owner1, true);
  j := public.vendor_appraisal_plan_save(sid0, '{"sel":{"lim":1,"star2":1,"flyers":1},"band":"tm_mid","base":"premium","total":5500,"book":1}'); c := c || jsonb_build_array(jsonb_build_array('a seller''s list keeps its price list', (select plan->'book' = '1' and (plan->>'total')::numeric = 5500 from public.appraisal_vendor_plans where id = (j->>'plan_id')::uuid)));
  j := public.vendor_appraisal_plan_save(sid0, '{"sel":{"lim":1,"star2":2,"flyers":1},"band":"tm_mid","base":"premium","total":5600,"book":"2; drop"}'); c := c || jsonb_build_array(jsonb_build_array('words for a price list are left out', (select not plan ? 'book' from public.appraisal_vendor_plans where id = (j->>'plan_id')::uuid)));
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_plan_settle(sid0, '{"sel":{"lim":1,"star2":2},"band":"tm_mid","base":"elite","total":12000,"book":2}', array(select id from public.appraisal_vendor_plans where snapshot_id = sid0 and superseded_at is null), '{"pkg":"elite","band":"tm_mid","items":{"star2":2},"extras":[],"quoted":{},"override":"","book":2}', null, true);
  select id, campaign_package into tid, k from public.property_timelines where property_id = pid and campaign_package is not null;
  c := c || jsonb_build_array(jsonb_build_array('the plan he settles and the home''s package keep it', j->>'ok' = 'true' and k->'book' = '2' and k->>'pkg' = 'elite' and (select plan->'book' = '2' from public.appraisal_vendor_plans where id = (j->>'plan_id')::uuid)));
  j := public.agent_campaign_package(tid, '{"pkg":"premium","band":"tm_mid","items":{"star2":1},"extras":[],"quoted":{},"override":""}', k); c := c || jsonb_build_array(jsonb_build_array('a package with none has none', j->>'ok' = 'true' and not (select campaign_package ? 'book' from public.property_timelines where id = tid)));
  j := public.agent_campaign_package(tid, k, k); c := c || jsonb_build_array(jsonb_build_array('and one started from an older answer is still refused', j->>'ok' is distinct from 'true'));
  sid := (public.agent_appraisal_send(aid2, array['rb-owner@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim', '{"book":2}')->>'snapshot_id')::uuid;
  c := c || jsonb_build_array(jsonb_build_array('sent at 21', (select content->>'look' = '21' and public.copy_book(content) = 2 from public.appraisal_snapshots where id = sid)), jsonb_build_array('the one sent before is still at 20', (select content->>'look' = '20' and public.copy_book(content) = 1 from public.appraisal_snapshots where id = sid0)));
  -- a draft written before today, sent from the new page: it and its copy agree, and nothing else on it moved
  aid3 := (public.agent_appraisal_new_version(aid)->>'appraisal_id')::uuid; select sections into k from public.appraisal_views where id = aid3;
  sid3 := (public.agent_appraisal_send(aid3, array['rb-owner@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim', '{"book":2}')->>'snapshot_id')::uuid;
  c := c || jsonb_build_array(jsonb_build_array('an old draft takes its price list as it is sent', (select content->>'look' = '21' and public.copy_book(content) = 2 from public.appraisal_snapshots where id = sid3)
    and (select status = 'sent' and public.copy_book(jsonb_build_object('sections', sections)) = 2 and (select jsonb_agg(case when x->>'type' = 'plans' then x - 'book' else x end order by n) from jsonb_array_elements(sections) with ordinality z(x, n)) = k from public.appraisal_views where id = aid3)));
  perform set_config('request.jwt.claims', owner1, true);
  foreach said in array array['"book":1', '"book":0'] loop
    begin perform public.vendor_appraisal_plan_save(sid, ('{"sel":{"lim":1,"star2":1},"band":"tm_mid","base":"elite","total":11000,' || said || '}')::jsonb); said := 'it was taken'; exception when others then said := sqlerrm; end;
    c := c || jsonb_build_array(jsonb_build_array('older prices than the copy has are refused', said like 'The prices have changed since%')); end loop;
  j := public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1,"star2":1},"band":"tm_mid","base":"elite","total":12000,"book":2}'); c := c || jsonb_build_array(jsonb_build_array('and today''s are taken', j ? 'plan_id'));
  -- he settles a package chosen before today on a copy at today's: the list they then change is at the prices he showed them, so it is taken
  perform set_config('request.jwt.claims', agent, true); select campaign_package into k from public.property_timelines where id = tid;
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1,"star2":1},"band":"tm_mid","base":"digital","total":3000}', array(select v.id from public.appraisal_vendor_plans v join public.appraisal_snapshots z on z.id = v.snapshot_id where z.chain_id = (select chain_id from public.appraisal_snapshots where id = sid) and v.superseded_at is null), '{"pkg":"digital","band":"tm_mid","items":{"star2":1},"extras":[],"quoted":{},"override":""}', k, true);
  perform set_config('request.jwt.claims', owner1, true);
  begin k := public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1,"star2":2},"band":"tm_mid","base":"digital","total":3100}'); said := ''; exception when others then k := '{}'; said := sqlerrm; end;
  c := c || jsonb_build_array(jsonb_build_array('a change to what he settled is taken, at its prices: ' || said, j->>'ok' = 'true' and k ? 'plan_id'));
  -- a draft whose packages already had a number: it goes at the one the page names
  perform set_config('request.jwt.claims', agent, true); aid4 := (public.agent_appraisal_new_version(aid2)->>'appraisal_id')::uuid;
  sid4 := (public.agent_appraisal_send(aid4, array['rb-owner@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim', '{"book":3}')->>'snapshot_id')::uuid;
  c := c || jsonb_build_array(jsonb_build_array('a draft goes at the price list the page names', (select public.copy_book(content) = 3 from public.appraisal_snapshots where id = sid4) and (select public.copy_book(jsonb_build_object('sections', sections)) = 3 from public.appraisal_views where id = aid4)));
  perform set_config('request.jwt.claims', owner1, true);
  j := public.vendor_appraisal_plan_save(sid3, '{"sel":{"lim":1,"star2":1},"band":"tm_mid","base":"elite","total":11000,"book":1}'); c := c || jsonb_build_array(jsonb_build_array('a list begun on an earlier version keeps its prices on the next', j ? 'plan_id'));
  begin execute $u$-- Undo of 132_marketing_list.sql. Put the old page back first, then run this. It is only possible before anything has been sent or saved at the new prices:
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
$u$; c := c || '[["the undo stops once one is sent", false]]'; exception when others then c := c || jsonb_build_array(jsonb_build_array('the undo stops once one is sent', sqlerrm like 'An appraisal has been sent with the open list%')); end;
  raise exception 'ROLLBACK % checks right of %. WRONG: %', (select count(*) from jsonb_array_elements(c) x where x->1 = 'true'), jsonb_array_length(c), coalesce((select string_agg(upper(x->>0), '; ') from jsonb_array_elements(c) x where x->1 is distinct from 'true'), 'none');
end $rb$;
