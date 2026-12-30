-- Rollback test for migration 118 (the sellers' marketing plan). tests/seller-plans-rollback.js puts the whole migration inside the block, so one
-- statement applies it, runs the checks and then raises, which undoes it all: no column, no function, no row is kept. A line in CAPITALS means something
-- was wrong. Written to run on the local stand-in (tests/seal-build.sh, with 116 and 117) and, once Tim says "ready", as the practice run on live. It
-- writes invented homes and people only (every address is in a made-up Rbvale), prints true and false only, and sends no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; e jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; pid2 uuid; aid uuid; aid2 uuid; sid uuid; sid2 uuid; tid uuid; p1 uuid; p2 uuid; ag uuid; sent0 jsonb; pic text := 'about/example-drone-rbtest123.jpg';
  who text := (select u.id::text from auth.users u join public.agents a on lower(u.email) = lower(a.email) limit 1);
  agent text; owner1 text; owner2 text; shared text; secs jsonb; pkg jsonb; b_views text; b_snaps text; b_plans text; b_events text; b_tl text; b_site text; b_funcs text; b_pol text; b_trg text; b_acl text;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', coalesce(who, '00000000-0000-4000-8000-0000000000e4'), 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', coalesce(who, '00000000-0000-4000-8000-0000000000e4'), 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text; owner2 := replace(owner1, 'rb-owner', 'rb-other'); shared := replace(owner1, 'rb-owner', 'rb-stranger');
  secs := '[{"type":"prep","items":[{"what":"Repaint the lounge","why":"RB"},{"why":"RB, no name"}]},{"type":"plans","items":[{"key":"premium","name":"Premium","price":6000,"rec":true}]},{"type":"closer","button":"Let''s plan your campaign"}]';
  -- a copy sent before 118 (look 15)
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB sent', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', secs) returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select content into sent0 from public.appraisal_snapshots where id = sid;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_views from public.appraisal_views q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_snaps from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_plans from public.appraisal_vendor_plans q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_events from public.appraisal_events q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_tl from public.property_timelines q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|'), '')) into b_site from public.site_profile q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('vendor_appraisal_plan_save', 'appraisal_snapshot_build');
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into b_pol from pg_policies q;
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal;
  select proacl::text into b_acl from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;

set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '6dfe4b5bfdd0133152177947f3b9ef85'
     or md5((select prosrc from pg_proc where oid = 'public.vendor_appraisal_plan_save(uuid,jsonb)'::regprocedure)) <> '62298faf35cc2e6e8a1986162ddcda2c' then
    raise exception 'A function this migration replaces has changed since it was written. Bring its new lines in first';
  end if;
end $x$;

create function public.example_kind_ok(p text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(p, '') in ('photosign', 'sign', 'pointers', 'brochure', 'flyer', 'trademe', 'realestate', 'social', 'newspaper', 'webpage', 'floorplan', 'staging', 'tv', 'photos', 'twilight', 'drone', 'video') $$;
alter table public.site_profile add column example_pictures jsonb not null default '{}'::jsonb,
  add constraint site_profile_example_pictures_ok check (jsonb_typeof(example_pictures) = 'object' and length(example_pictures::text) <= 8000);
comment on column public.site_profile.example_pictures is '118: one example picture for each kind of marketing, shown beside it on an appraisal: { kind: { path, at } }, the file in site-public/about';

create function public.agent_example_picture(p_kind text, p_path text) returns jsonb language plpgsql security definer set search_path = public as $$
declare l jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not public.example_kind_ok(p_kind) then raise exception 'Not one of the example pictures'; end if;
  if p_path is not null then
    if p_path !~ ('^about/example-' || p_kind || '-[A-Za-z0-9]{6,40}\.(jpg|jpeg|png|webp)$') then raise exception 'That picture is not in its folder'; end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'site-public' and o.name = p_path) then raise exception 'The picture hasn''t arrived yet. Try again in a moment'; end if;
  end if;
  update public.site_profile set example_pictures = case when p_path is null then example_pictures - p_kind else example_pictures || jsonb_build_object(p_kind, jsonb_build_object('path', p_path, 'at', now())) end
    where id returning example_pictures into l;
  if not found then raise exception 'The site settings aren''t there yet'; end if;
  return l;
end $$;

create function public.appraisal_plan_closed(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.agreements a where a.property_id = p_property and a.status in ('sent', 'parked', 'signed', 'countersigned') and public.timeline_in_cycle(p_property, a.created_at)) $$;

create function public.appraisal_plan_clean(p_plan jsonb, p_content jsonb, p_tim boolean) returns jsonb language plpgsql immutable set search_path = public as $$
declare k text; v jsonb; clean jsonb := '{}'::jsonb; prep jsonb := '[]'::jsonb; quoted jsonb := '{}'::jsonb; works text[]; n int := 0; bad constant text := 'That plan couldn''t be read. Build it again';
begin
  if p_plan is null or jsonb_typeof(p_plan) <> 'object' or jsonb_typeof(p_plan->'sel') is distinct from 'object' then raise exception '%', bad; end if;
  for k, v in select * from jsonb_each(p_plan->'sel') loop
    n := n + 1;
    if n > 80 or k !~ '^[a-z0-9_]{1,40}$' or jsonb_typeof(v) <> 'number' then raise exception '%', bad; end if;
    if (v #>> '{}')::numeric <> round((v #>> '{}')::numeric) or (v #>> '{}')::numeric not between 1 and 99 then raise exception '%', bad; end if;
    clean := clean || jsonb_build_object(k, (v #>> '{}')::int);
  end loop;
  if n = 0 then raise exception 'Choose at least one item for your plan'; end if;
  if jsonb_typeof(p_plan->'total') is distinct from 'number' then raise exception '%', bad; end if;
  if (p_plan->>'total')::numeric not between 0 and 1000000 then raise exception '%', bad; end if;
  select coalesce(array_agg(btrim(i->>'what')), '{}') into works from jsonb_array_elements(case when jsonb_typeof(p_content->'sections') = 'array' then p_content->'sections' else '[]'::jsonb end) s,
    jsonb_array_elements(case when s->>'type' = 'prep' and jsonb_typeof(s->'items') = 'array' then s->'items' else '[]'::jsonb end) i;
  if jsonb_typeof(coalesce(p_plan->'prep', '[]'::jsonb)) <> 'array' then raise exception '%', bad; end if;
  for v in select value from jsonb_array_elements(coalesce(p_plan->'prep', '[]'::jsonb)) loop
    if jsonb_typeof(v) <> 'string' or not coalesce((v #>> '{}') = any (works), false) then raise exception 'Some of that work isn''t in this appraisal. Open it again, then choose'; end if;
    if not prep @> jsonb_build_array(v) then prep := prep || jsonb_build_array(v); end if;
  end loop;
  if p_tim and jsonb_typeof(p_plan->'quoted') = 'object' then
    for k, v in select * from jsonb_each(p_plan->'quoted') loop
      if not (clean ? k or prep @> jsonb_build_array(k)) then continue; end if;   -- a quote for something no longer in it
      if jsonb_typeof(v) <> 'number' then raise exception 'A quote is an amount in dollars'; end if;
      if (v #>> '{}')::numeric not between 0.01 and 1000000 then raise exception 'A quote is an amount in dollars'; end if;
      quoted := quoted || jsonb_build_object(k, round((v #>> '{}')::numeric, 2));
    end loop;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('sel', clean, 'band', case when coalesce(p_plan->>'band', '') ~ '^[a-z0-9_]{1,40}$' then p_plan->>'band' end,
    'base', case when coalesce(p_plan->>'base', '') ~ '^[a-z0-9_]{1,40}$' then p_plan->>'base' end, 'total', round((p_plan->>'total')::numeric, 2),
    'on_request', case when jsonb_typeof(p_plan->'on_request') = 'number' and (p_plan->>'on_request') ~ '^[0-9]{1,2}$' then (p_plan->>'on_request')::int end,
    'prep', case when prep <> '[]'::jsonb then prep end, 'quoted', case when quoted <> '{}'::jsonb then quoted end));
end $$;

create or replace function public.vendor_appraisal_plan_save(p_snapshot uuid, p_plan jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); pid uuid; ev bigint; clean jsonb; cur record; made timestamptz;
begin
  if auth.uid() is null or em = '' then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if not found or s.id is distinct from public.appraisal_vendor_newest(s.chain_id) then raise exception 'Not found'; end if;
  clean := public.appraisal_plan_clean(p_plan, s.content, false);
  perform pg_advisory_xact_lock(hashtext('appraisal plan ' || s.chain_id::text));
  if public.appraisal_plan_closed(s.property_id) then raise exception 'Your agreement has been sent to be signed, so this list can''t be changed here. %', coalesce(nullif(public.appraisal_tim_reach(public.site_profile_public()), ''), 'Get in touch with Tim') || ' to change it'; end if;
  select id, plan, created_at into cur from public.appraisal_vendor_plans where chain_id = s.chain_id and email = em and superseded_at is null;
  if cur.plan = clean and exists (select 1 from public.appraisal_vendor_plans where id = cur.id and snapshot_id = s.id)
     and not exists (select 1 from public.appraisal_vendor_plans t where t.chain_id = s.chain_id and t.email = 'from-tim' and t.superseded_at is null and t.created_at >= cur.created_at) then
    select e.id into ev from public.appraisal_events e where e.snapshot_id = s.id and e.kind = 'plan_built' and e.actor = em and e.notified_at is null;
    return jsonb_build_object('plan_id', cur.id, 'event_id', ev, 'at', cur.created_at);
  end if;
  if p_plan ? 'was' and (p_plan->>'was') is distinct from cur.id::text then return jsonb_build_object('stale', true); end if;
  if (select count(*) from public.appraisal_vendor_plans where snapshot_id = s.id and email = em) >= 10 then
    raise exception '%', 'Your plan has been saved 10 times, which is as many as can be kept. '
      || coalesce(nullif(public.appraisal_tim_reach(public.site_profile_public()), ''), 'Get in touch with Tim') || ' to change it';
  end if;
  update public.appraisal_vendor_plans set superseded_at = now() where chain_id = s.chain_id and email = em and superseded_at is null;
  insert into public.appraisal_vendor_plans (snapshot_id, chain_id, property_id, email, user_id, plan) values (s.id, s.chain_id, s.property_id, em, auth.uid(), clean) returning id, created_at into pid, made;
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'plan_built', em, jsonb_build_object('plan_id', pid, 'total', clean->'total'))
    on conflict (snapshot_id, actor) where kind = 'plan_built' do nothing returning id into ev;
  return jsonb_build_object('plan_id', pid, 'event_id', ev, 'at', made);
end $$;

create function public.vendor_appraisal_plan(p_snapshot uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); t record; m record;
begin
  if auth.uid() is null or em = '' or not coalesce(public.appraisal_vendor_ok(p_snapshot), false) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  select id, plan, created_at into m from public.appraisal_vendor_plans where chain_id = s.chain_id and email = em and superseded_at is null;
  select id, plan, created_at into t from public.appraisal_vendor_plans where chain_id = s.chain_id and email = 'from-tim' and superseded_at is null;
  return jsonb_build_object('mine', m.plan, 'mine_id', m.id, 'mine_at', m.created_at, 'settled', t.plan, 'settled_id', t.id, 'settled_at', t.created_at, 'closed', public.appraisal_plan_closed(s.property_id));
end $$;

create function public.agent_appraisal_plan_settle(p_snapshot uuid, p_plan jsonb, p_seen uuid[], p_package jsonb, p_package_was jsonb, p_checked boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; tid uuid; r jsonb; pid uuid; clean jsonb; made timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if not found or exists (select 1 from public.appraisal_snapshots x where x.chain_id = s.chain_id and x.version > s.version) then raise exception 'A newer version of this appraisal has been sent. Open it again, then settle the plan'; end if;
  if public.appraisal_withdrawn(s.id) then raise exception 'You have withdrawn this appraisal, so they can''t see a plan on it'; end if;
  if not public.timeline_in_cycle(s.property_id, s.sent_at) then raise exception 'This appraisal was for an earlier sale of this home, so its plan isn''t used for this one'; end if;
  clean := public.appraisal_plan_clean(p_plan, s.content, true);
  perform pg_advisory_xact_lock(hashtext('appraisal plan ' || s.chain_id::text));
  if public.appraisal_plan_closed(s.property_id) then raise exception 'The agreement has gone to be signed, so the plan is closed. Change the marketing on the agreement'; end if;
  if exists (select 1 from public.appraisal_vendor_plans p where p.chain_id = s.chain_id and p.superseded_at is null and not p.id = any (coalesce(p_seen, '{}'))
      and not (p.email = 'from-tim' and p.plan = clean)) then return jsonb_build_object('ok', false, 'stale', 'plans'); end if;
  tid := public.timeline_start(s.property_id, coalesce(auth.jwt()->>'email', 'agent'));
  if tid is null then raise exception 'That home isn''t here any more'; end if;
  r := public.agent_campaign_package(tid, p_package, p_package_was);
  if not coalesce((r->>'ok')::boolean, false) then return jsonb_build_object('ok', false, 'stale', 'package', 'package', r->'package'); end if;
  update public.appraisal_vendor_plans set superseded_at = now() where chain_id = s.chain_id and email = 'from-tim' and superseded_at is null;
  insert into public.appraisal_vendor_plans (snapshot_id, chain_id, property_id, email, user_id, plan) values (s.id, s.chain_id, s.property_id, 'from-tim', auth.uid(), clean) returning id, created_at into pid, made;
  if p_checked then perform public.agent_appraisal_events_seen(array(select e.id from public.appraisal_events e where e.chain_id = s.chain_id and e.kind = 'plan_built' and e.seen_at is null)); end if;   -- from his check of what they chose: done, and off Home
  return jsonb_build_object('ok', true, 'plan_id', pid, 'at', made, 'package', r->'package');
end $$;

create function public.ap_closer_button_16() returns text language sql immutable set search_path = public as $$ select 'Let''s talk about next steps'::text $$;
do $x$ declare d text; begin
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  d := replace(d, $q$ '\s+', ' ', 'g')) = public.ap_closer_button_old()
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_new()))$q$, $q$ '\s+', ' ', 'g')) in (public.ap_closer_button_old(), public.ap_closer_button_new())
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_16()))$q$);
  d := replace(d, $q$  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 15,$q$, $q$  if exists (select 1 from jsonb_array_elements(secs) s where s->>'type' = 'plans') then   -- 118
    for k, v in select e.key, to_jsonb(public.ap_site_copy(r.id, e.value->>'path')) from public.site_profile sx, jsonb_each(sx.example_pictures) e where sx.id and public.example_kind_ok(e.key) order by e.key loop
      if v is null or jsonb_typeof(v) <> 'string' then left_out := left_out || jsonb_build_object('what', 'picture', 'which', 'an example picture', 'why', 'It couldn''t be copied into the appraisal.'); continue; end if;
      extras := jsonb_set(extras, '{examples}', coalesce(extras->'examples', '{}'::jsonb) || jsonb_build_object(k, v)); paths := paths || jsonb_build_object('bucket', 'appraisal-media', 'path', v #>> '{}');
    end loop;
  end if;

  return jsonb_build_object('content', jsonb_build_object('v', 1, 'look', 16,$q$);
  execute d;
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> 'f2aacb7e39f4f21212bc91007cc75ef0' then raise exception '118: appraisal_snapshot_build did not come out as written'; end if;
end $x$;

revoke all on function public.example_kind_ok(text), public.appraisal_plan_closed(uuid), public.appraisal_plan_clean(jsonb, jsonb, boolean), public.ap_closer_button_16() from public, anon, authenticated;
revoke all on function public.agent_example_picture(text, text), public.vendor_appraisal_plan(uuid), public.agent_appraisal_plan_settle(uuid, jsonb, uuid[], jsonb, jsonb, boolean), public.vendor_appraisal_plan_save(uuid, jsonb) from public, anon;
grant execute on function public.agent_example_picture(text, text), public.vendor_appraisal_plan(uuid), public.agent_appraisal_plan_settle(uuid, jsonb, uuid[], jsonb, jsonb, boolean), public.vendor_appraisal_plan_save(uuid, jsonb) to authenticated;

  -- ── what it leaves alone ──
  if coalesce(( b_views = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no appraisal changed'); end if;
  if coalesce(( b_snaps = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no sent copy changed'); end if;
  if coalesce(( b_plans = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_vendor_plans q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no plan changed'); end if;
  if coalesce(( b_events = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no event changed'); end if;
  if coalesce(( b_tl = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.property_timelines q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no timeline changed'); end if;
  if coalesce(( b_site = (select md5(coalesce(string_agg((to_jsonb(q) - 'example_pictures')::text, '|'), '')) from public.site_profile q) and not exists (select 1 from public.site_profile where example_pictures <> '{}')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the site settings gained only an empty column'); end if;
  if coalesce(( b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('vendor_appraisal_plan_save', 'appraisal_snapshot_build', 'example_kind_ok', 'agent_example_picture', 'appraisal_plan_closed', 'appraisal_plan_clean', 'vendor_appraisal_plan', 'agent_appraisal_plan_settle', 'ap_closer_button_16'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no other function changed'); end if;
  if coalesce(( b_pol = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed'); end if;
  if coalesce(( b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no trigger changed'); end if;
  if coalesce(( b_acl is not distinct from (select proacl::text from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('who may build a copy is as it was'); end if;
  if coalesce(( not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('vendor_appraisal_plan_save', 'vendor_appraisal_plan', 'agent_appraisal_plan_settle', 'agent_example_picture', 'appraisal_plan_clean', 'appraisal_plan_closed', 'ap_closer_button_16') and has_function_privilege('anon', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed out can call any of it'); end if;
  if coalesce(( not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('appraisal_plan_clean', 'appraisal_plan_closed', 'ap_closer_button_16', 'appraisal_snapshot_build') and has_function_privilege('authenticated', p.oid, 'execute'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the inner ones are for the database only'); end if;

  -- ── the copy sent before: a seller can still send a list; no example, no new words ──
  if coalesce(( (select content::text = sent0::text and (content->>'look')::int = 15 from public.appraisal_snapshots where id = sid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the copy sent before is as it was'); end if;
  perform set_config('request.jwt.claims', owner1, true);
  j := public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1,"x_twilight":1},"band":"tm_lo","base":"premium","total":3600.5,"on_request":1,"prep":["Repaint the lounge"],"quoted":{"lim":5},"extra":"no"}'); p1 := (j->>'plan_id')::uuid;
  select plan into e from public.appraisal_vendor_plans where id = p1;
  if coalesce(( e = '{"sel":{"lim":1,"x_twilight":1},"band":"tm_lo","base":"premium","total":3600.5,"on_request":1,"prep":["Repaint the lounge"]}'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('kept: only the keys a plan may hold, and never a seller''s own quote'); end if;
  if coalesce(( (j->>'event_id') is not null and (select count(*) = 1 from public.appraisal_events where chain_id = (select chain_id from public.appraisal_snapshots where id = sid) and kind = 'plan_built')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim is told, once'); end if;
  j := public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1},"total":425}'); if coalesce(( (select superseded_at is not null from public.appraisal_vendor_plans where id = p1) and j->>'event_id' is null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('changed: the first is kept as superseded'); end if; p1 := (j->>'plan_id')::uuid;
  j := public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1},"total":425,"was":null}'); if coalesce(( (j->>'plan_id')::uuid = p1 and j->>'event_id' is not null), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same list again, its answer lost: the one that is there, and its email'); end if;
  if coalesce(( public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1,"tv":1},"total":1,"was":null}') = '{"stale":true}' and (select superseded_at is null from public.appraisal_vendor_plans where id = p1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an older page''s list never replaces it'); end if;
  begin execute  $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1,"prep":["Sell the car"]}')$q$; bad := bad || E'\n' || upper('work that isn''t in it') || ' WAS ALLOWED'; exception when others then if position('isn''t in this appraisal' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('work that isn''t in it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{},"total":1}')$q$; bad := bad || E'\n' || upper('nothing chosen') || ' WAS ALLOWED'; exception when others then if position('at least one' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing chosen') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1.5},"total":1}')$q$; bad := bad || E'\n' || upper('half an item') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('half an item') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":"1"},"total":1}')$q$; bad := bad || E'\n' || upper('a word for a number') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a word for a number') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', null)$q$; bad := bad || E'\n' || upper('no plan at all') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no plan at all') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1},"total":-1}')$q$; bad := bad || E'\n' || upper('a total below nothing') || ' WAS ALLOWED'; exception when others then if position('couldn''t be read' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a total below nothing') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.vendor_appraisal_plan(sid); if coalesce(( j->'mine'->'sel' = '{"lim":1}' and j->'settled' = 'null' and j->>'closed' = 'false'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('they see their own'); end if;
  begin execute  $q$select public.agent_appraisal_plan_settle('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}', '{}', '{}', null)$q$; bad := bad || E'\n' || upper('a seller settling it') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller settling it') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  begin execute  $q$select public.agent_example_picture('drone', null)$q$; bad := bad || E'\n' || upper('a seller adding an example picture') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller adding an example picture') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── the other owner, and strangers ──
  perform set_config('request.jwt.claims', owner2, true); j := public.vendor_appraisal_plan(sid); if coalesce(( j->'mine' = 'null' and position('lim' in j::text) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing of the first one''s list'); end if;
  p2 := (public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1,"photosign":1},"total":560}')->>'plan_id')::uuid; if coalesce(( (select count(*) = 2 from public.appraisal_vendor_plans where snapshot_id = sid and superseded_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('two lists, both current'); end if;
  perform set_config('request.jwt.claims', shared, true);
  begin execute  $q$select public.vendor_appraisal_plan('$q$ || sid || $q$')$q$; bad := bad || E'\n' || upper('someone it wasn''t sent to, looking') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone it wasn''t sent to, looking') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}')$q$; bad := bad || E'\n' || upper('and sending') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and sending') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', '', true); begin execute  $q$select public.vendor_appraisal_plan('$q$ || sid || $q$')$q$; bad := bad || E'\n' || upper('signed out') || ' WAS ALLOWED'; exception when others then if position('Not found' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('signed out') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── Tim settles it ──
  perform set_config('request.jwt.claims', agent, true); pkg := '{"pkg":null,"band":"tm_lo","items":{"photosign":1},"quoted":{},"extras":[{"name":"Repaint the lounge","price":"1250"}],"override":""}';
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1,"photosign":1},"total":1810,"prep":["Repaint the lounge"],"quoted":{"Repaint the lounge":1250,"gone":5}}', array[p1], pkg, null);
  if coalesce(( j = '{"ok":false,"stale":"plans"}' and not exists (select 1 from public.appraisal_vendor_plans where snapshot_id = sid and email = 'from-tim')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a list he hasn''t seen: nothing saved'); end if;
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1,"photosign":1},"total":1810,"prep":["Repaint the lounge"],"quoted":{"Repaint the lounge":1250,"gone":5}}', array[p1, p2], pkg, null); select id into tid from public.property_timelines where property_id = pid and closed_at is null;
  if coalesce(( (j->>'ok')::boolean and (select plan->'quoted' = '{"Repaint the lounge":1250}' and created_at = (j->>'at')::timestamptz and email = 'from-tim' from public.appraisal_vendor_plans where id = (j->>'plan_id')::uuid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('settled, with his quote'); end if;
  if coalesce(( (select campaign_package = pkg from public.property_timelines where id = tid) and j->'package' = pkg), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('it is the home''s package in Your campaign'); end if;
  if coalesce(( (select count(*) = 2 from public.appraisal_events where snapshot_id = sid and kind = 'plan_built' and seen_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('agreed without his check of their lists: they stay on Home'); end if;
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1,"photosign":1},"total":1810,"prep":["Repaint the lounge"],"quoted":{"Repaint the lounge":1250}}', array[p1, p2], pkg, null, true); if coalesce(( (j->>'ok')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same again after a lost answer: not newer'); end if;
  if coalesce(( not exists (select 1 from public.appraisal_events where snapshot_id = sid and kind = 'plan_built' and seen_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and off his list on Home'); end if;
  if coalesce(( (select count(*) = 2 from public.appraisal_vendor_plans where id in (p1, p2) and superseded_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('their own lists stay as they sent them'); end if;
  begin execute  $q$select public.agent_appraisal_plan_settle('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1,"quoted":{"lim":"lots"}}', '{}', '{}', null)$q$; bad := bad || E'\n' || upper('a quote that isn''t money') || ' WAS ALLOWED'; exception when others then if position('amount in dollars' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a quote that isn''t money') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1},"total":425}', (select array_agg(id) from public.appraisal_vendor_plans where snapshot_id = sid and superseded_at is null), '{"pkg":null,"band":"tm_lo","items":{},"quoted":{},"extras":[],"override":""}', '{"pkg":"elite"}');
  if coalesce(( j->>'stale' = 'package' and j->'package' = pkg and (select campaign_package = pkg from public.property_timelines where id = tid) and (select count(*) = 1 from public.appraisal_vendor_plans where snapshot_id = sid and email = 'from-tim' and superseded_at is null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the package changed since he looked: nothing saved'); end if;
  perform set_config('request.jwt.claims', owner2, true); j := public.vendor_appraisal_plan(sid); if coalesce(( (j->'settled'->'quoted'->>'Repaint the lounge')::numeric = 1250 and j->>'settled_at' is not null and j->'mine'->'sel' = '{"lim":1,"photosign":1}' and position('rb-' in j::text) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('each seller sees what he settled, and only their own list'); end if;

  -- a seller asks again for what he took out, with a list just like their earlier one: a new list, never the old one's "sent"
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_appraisal_plan_save(sid, jsonb_build_object('sel', jsonb_build_object('lim', 1), 'total', 425, 'was', p1));
  if coalesce(( j->>'plan_id' is not null and (j->>'plan_id')::uuid <> p1 and (select superseded_at is not null from public.appraisal_vendor_plans where id = p1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same list again after he settled: a new one, for him to see'); end if; p1 := (j->>'plan_id')::uuid;

  -- ── closed once the agreement is out ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.agreements (ref, property_id, status) values ('RB-PRACTICE-118-1', pid, 'draft') returning id into ag; if coalesce(( not public.appraisal_plan_closed(pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft agreement closes nothing'); end if;
  update public.agreements set status = 'sent' where id = ag; if coalesce(( public.appraisal_plan_closed(pid)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent: closed'); end if; begin execute  $q$select public.agent_appraisal_plan_settle('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}', '{}', '{}', null)$q$; bad := bad || E'\n' || upper('Tim, once it is out') || ' WAS ALLOWED'; exception when others then if position('plan is closed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim, once it is out') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); begin execute  $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}')$q$; bad := bad || E'\n' || upper('a seller, once it is out') || ' WAS ALLOWED'; exception when others then if position('can''t be changed here' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a seller, once it is out') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; if coalesce(( (public.vendor_appraisal_plan(sid)->>'closed')::boolean), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and they are told'); end if;

  delete from public.agreements where id = ag; perform set_config('request.jwt.claims', agent, true);
  update public.properties set cycle_at = clock_timestamp() + interval '1 second' where id = pid; begin execute  $q$select public.agent_appraisal_plan_settle('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}', '{}', '{}', null)$q$; bad := bad || E'\n' || upper('settling it for the next owners') || ' WAS ALLOWED'; exception when others then if position('earlier sale' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('settling it for the next owners') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- ── the example pictures, and a copy sent now ──
  perform set_config('request.jwt.claims', agent, true);
  begin execute  $q$select public.agent_example_picture('car', null)$q$; bad := bad || E'\n' || upper('a kind that isn''t one') || ' WAS ALLOWED'; exception when others then if position('Not one of' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a kind that isn''t one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  $q$select public.agent_example_picture('drone', 'profile/me.jpg')$q$; bad := bad || E'\n' || upper('a picture from somewhere else') || ' WAS ALLOWED'; exception when others then if position('not in its folder' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a picture from somewhere else') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; begin execute  $q$select public.agent_example_picture('drone', '$q$ || pic || $q$')$q$; bad := bad || E'\n' || upper('one that never arrived') || ' WAS ALLOWED'; exception when others then if position('hasn''t arrived' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('one that never arrived') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  insert into storage.objects (bucket_id, name) values ('site-public', pic); j := public.agent_example_picture('drone', pic); if coalesce(( j->'drone'->>'path' = pic), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('added'); end if;
  if coalesce(( position('example_pictures' in public.site_profile_public()::text) = 0 and position(pic in public.site_profile_public()::text) = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and never in what anyone signed out may read'); end if;
  insert into public.properties (address) values ('11 Rbten Street, Rbvale') returning id into pid2; insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid2, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid2, 'RB two', '11 Rbten Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', secs) returning id into aid2;
  e := public.appraisal_snapshot_build(aid2, '{}'); if coalesce(( not (e->'content' ? 'examples') and e->'left_out' @> '[{"which":"an example picture"}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no copy of the picture made: left out, and he is told'); end if;
  if coalesce(( (e->'content'->>'look')::int = 16 and e->'content'->'sections' @> '[{"type":"closer","button":"Let''s talk about next steps"}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('look 16, and the button''s new words'); end if;
  insert into storage.objects (bucket_id, name) select 'appraisal-media', 'appraisals/' || aid2 || '/site/' || replace(pic, '/', '-');
  e := public.appraisal_snapshot_build(aid2, '{}')->'content'; if coalesce(( e->'examples' ? 'drone' and e->'examples'->>'drone' like 'appraisals/' || aid2 || '/site/%'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('with its copy made: sealed'); end if;
  update public.appraisal_views set sections = jsonb_set(sections, '{2,button}', '"RB my own words"') where id = aid2; if coalesce(( public.appraisal_snapshot_build(aid2, '{}')->'content'->'sections' @> '[{"type":"closer","button":"RB my own words"}]'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Tim''s own words on the button are his'); end if;
  j := public.agent_example_picture('drone', null); if coalesce(( not (j ? 'drone')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('taken off again'); end if;

  raise exception 'ROLLBACK % checks as expected. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
