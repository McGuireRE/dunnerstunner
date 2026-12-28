-- 118 (taken after 117): the marketing plan sellers build on page two of their appraisal, Tim's check of it, and the example pictures (part 2 of the
-- appraisal set-up). Tim, 28 December 2026, 8:43pm NZDT: "completed right there at the appraisal."; 8:44pm, example pictures; 8:45pm: "they can do it on
-- their own link and I can review it and uh, make corrections after the fact as well"; 8:47pm, by card: "Build all three, in order"; 9:23pm, his answers.
-- NOT applied. Tests: tests/seller-plans-rollback.js. Undo: 118_seller_plans_undo.sql.
--
-- No new table, and no stored row is changed by this file.
--   appraisal_vendor_plans   as it is, one more kind of row: the plan Tim settled on for that appraisal, email 'from-tim' (never a real address, so a
--                            seller's own reads never find it). His rows are kept and replaced like a seller's (037's guard and its one current plan each).
--                            A seller's plan also keeps which plan they started from (base) and the work from "Before you sell" they ticked (prep).
--   site_profile             one new column, example_pictures: { kind: { path, at } }, 17 kinds at most. The files are in site-public's about folder, beside
--                            his About images, under a name that is never used twice; a sent copy carries its own copies (ap_site_copy, as his picture does).
-- New: agent_example_picture, appraisal_plan_closed, appraisal_plan_clean (internal), vendor_appraisal_plan, agent_appraisal_plan_settle.
-- Replaced, checked first: appraisal_snapshot_build (look 16, the example pictures, the closing button's words), vendor_appraisal_plan_save (base, prep, and
--   closed once an agreement has gone to be signed). Copies already sent keep their look, their button and their plans.

set local lock_timeout = '5s';
do $x$ begin
  if md5((select prosrc from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> '6dfe4b5bfdd0133152177947f3b9ef85'
     or md5((select prosrc from pg_proc where oid = 'public.vendor_appraisal_plan_save(uuid,jsonb)'::regprocedure)) <> '62298faf35cc2e6e8a1986162ddcda2c' then
    raise exception 'A function this migration replaces has changed since it was written. Bring its new lines in first';
  end if;
end $x$;

-- ═══════════════ 1. the example pictures ═══════════════
create function public.example_kind_ok(p text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(p, '') in ('photosign', 'sign', 'pointers', 'brochure', 'flyer', 'trademe', 'realestate', 'social', 'newspaper', 'webpage', 'floorplan', 'staging', 'tv', 'photos', 'twilight', 'drone', 'video') $$;
alter table public.site_profile add column example_pictures jsonb not null default '{}'::jsonb,
  add constraint site_profile_example_pictures_ok check (jsonb_typeof(example_pictures) = 'object' and length(example_pictures::text) <= 8000);
comment on column public.site_profile.example_pictures is '118: one example picture for each kind of marketing, shown beside it on an appraisal: { kind: { path, at } }, the file in site-public/about';

-- Tim adds, replaces (a new file each time) or takes away the example of one kind. p_path null: take it away. Gives the list back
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

-- ═══════════════ 2. a seller's plan, and the one Tim settles ═══════════════
-- closed: an agreement for this round of owners has gone out to be signed (092's list of what counts as sent)
create function public.appraisal_plan_closed(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.agreements a where a.property_id = p_property and a.status in ('sent', 'parked', 'signed', 'countersigned') and public.timeline_in_cycle(p_property, a.created_at)) $$;

-- one plan, rebuilt from the keys it may hold. p_content: the sealed copy, whose "Before you sell" work is all that may be ticked. p_tim: his may carry quotes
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

-- 037's, with the plan read by appraisal_plan_clean (base and prep kept) and closed once an agreement has gone to be signed. The lock is one for the whole
-- appraisal, so a seller's save and Tim's settling never cross
create or replace function public.vendor_appraisal_plan_save(p_snapshot uuid, p_plan jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); pid uuid; ev bigint; clean jsonb; cur record; made timestamptz;
begin
  if auth.uid() is null or em = '' then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  if not found or s.id is distinct from public.appraisal_vendor_newest(s.chain_id) then raise exception 'Not found'; end if;
  clean := public.appraisal_plan_clean(p_plan, s.content, false);
  -- one current plan per person per appraisal, the earlier ones kept as superseded; at most 10 saves per person per version
  perform pg_advisory_xact_lock(hashtext('appraisal plan ' || s.chain_id::text));
  if public.appraisal_plan_closed(s.property_id) then raise exception 'Your agreement has been sent to be signed, so this list can''t be changed here. %', coalesce(nullif(public.appraisal_tim_reach(public.site_profile_public()), ''), 'Get in touch with Tim') || ' to change it'; end if;
  select id, plan, created_at into cur from public.appraisal_vendor_plans where chain_id = s.chain_id and email = em and superseded_at is null;
  -- the same list again, because the answer to the first one was lost on its way back: the one that is there, and its email if that never went.
  -- Not once Tim has settled a plan since: sending the same list then asks for it back, and he has to hear of it
  if cur.plan = clean and exists (select 1 from public.appraisal_vendor_plans where id = cur.id and snapshot_id = s.id)
     and not exists (select 1 from public.appraisal_vendor_plans t where t.chain_id = s.chain_id and t.email = 'from-tim' and t.superseded_at is null and t.created_at >= cur.created_at) then
    select e.id into ev from public.appraisal_events e where e.snapshot_id = s.id and e.kind = 'plan_built' and e.actor = em and e.notified_at is null;
    return jsonb_build_object('plan_id', cur.id, 'event_id', ev, 'at', cur.created_at);
  end if;
  -- was: the list of theirs the page had in front of them, when it says. A newer one from another of their devices is never quietly replaced
  if p_plan ? 'was' and (p_plan->>'was') is distinct from cur.id::text then return jsonb_build_object('stale', true); end if;
  if (select count(*) from public.appraisal_vendor_plans where snapshot_id = s.id and email = em) >= 10 then
    -- how to reach Tim, as his switches are now (site_profile_public: off stays off); with every way off, a neutral line
    raise exception '%', 'Your plan has been saved 10 times, which is as many as can be kept. '
      || coalesce(nullif(public.appraisal_tim_reach(public.site_profile_public()), ''), 'Get in touch with Tim') || ' to change it';
  end if;
  update public.appraisal_vendor_plans set superseded_at = now() where chain_id = s.chain_id and email = em and superseded_at is null;
  insert into public.appraisal_vendor_plans (snapshot_id, chain_id, property_id, email, user_id, plan) values (s.id, s.chain_id, s.property_id, em, auth.uid(), clean) returning id, created_at into pid, made;
  -- Tim is told once per person per copy; later saves show on his Needs you item and the appraisal page (they read the current plan)
  insert into public.appraisal_events (snapshot_id, chain_id, property_id, kind, actor, detail) values (s.id, s.chain_id, s.property_id, 'plan_built', em, jsonb_build_object('plan_id', pid, 'total', clean->'total'))
    on conflict (snapshot_id, actor) where kind = 'plan_built' do nothing returning id into ev;
  return jsonb_build_object('plan_id', pid, 'event_id', ev, 'at', made);
end $$;

-- what a seller sees of it beyond their own list: the plan Tim settled on, when, and whether it is closed. Sellers only: never a person it is shared
-- with, and never another owner's list
create function public.vendor_appraisal_plan(p_snapshot uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s public.appraisal_snapshots; em text := lower(coalesce(auth.jwt()->>'email', '')); t record; m record;
begin
  if auth.uid() is null or em = '' or not coalesce(public.appraisal_vendor_ok(p_snapshot), false) then raise exception 'Not found'; end if;
  select * into s from public.appraisal_snapshots where id = p_snapshot;
  select id, plan, created_at into m from public.appraisal_vendor_plans where chain_id = s.chain_id and email = em and superseded_at is null;
  select id, plan, created_at into t from public.appraisal_vendor_plans where chain_id = s.chain_id and email = 'from-tim' and superseded_at is null;
  return jsonb_build_object('mine', m.plan, 'mine_id', m.id, 'mine_at', m.created_at, 'settled', t.plan, 'settled_id', t.id, 'settled_at', t.created_at, 'closed', public.appraisal_plan_closed(s.property_id));
end $$;

-- Tim settles the plan: kept on the appraisal for its sellers to see, and put in Your campaign as the home's marketing package, which a new agreement
-- starts from. p_seen: the ids of the lists he had in front of him (the sellers' and his own last one); p_package: the same plan as Your campaign keeps
-- it (plan-core.js toPackage); p_package_was: the package as he last saw it. Anything newer than he saw: nothing is saved, and he is
-- told which (the very same plan again, after a lost answer, is not newer). p_checked: he had the lists themselves in front of him, on his check page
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

-- ═══════════════ 3. the sealed copy: look 16 ═══════════════
-- the closing panel's standard button: "Let's plan your campaign" now moves from page one to page two (Tim, 8:19pm), so the panel has its own words. One
-- still holding either earlier standard, word for word, takes them; Tim's own words are kept
create function public.ap_closer_button_16() returns text language sql immutable set search_path = public as $$ select 'Let''s talk about next steps'::text $$;
do $x$ declare d text; begin
  d := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  d := replace(d, $q$ '\s+', ' ', 'g')) = public.ap_closer_button_old()
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_new()))$q$, $q$ '\s+', ' ', 'g')) in (public.ap_closer_button_old(), public.ap_closer_button_new())
      then jsonb_set(s, '{button}', to_jsonb(public.ap_closer_button_16()))$q$);
  -- 118: the example pictures, as they were: the copies made at Send. One not copied is just not there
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
