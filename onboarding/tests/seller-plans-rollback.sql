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

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no appraisal changed', b_views = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q));
  CHECK('no sent copy changed', b_snaps = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q));
  CHECK('no plan changed', b_plans = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_vendor_plans q));
  CHECK('no event changed', b_events = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q));
  CHECK('no timeline changed', b_tl = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.property_timelines q));
  CHECK('the site settings gained only an empty column', b_site = (select md5(coalesce(string_agg((to_jsonb(q) - 'example_pictures')::text, '|'), '')) from public.site_profile q) and not exists (select 1 from public.site_profile where example_pictures <> '{}'));
  CHECK('no other function changed', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('vendor_appraisal_plan_save', 'appraisal_snapshot_build', 'example_kind_ok', 'agent_example_picture', 'appraisal_plan_closed', 'appraisal_plan_clean', 'vendor_appraisal_plan', 'agent_appraisal_plan_settle', 'ap_closer_button_16')));
  CHECK('no policy changed', b_pol = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q));
  CHECK('no trigger changed', b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal));
  CHECK('who may build a copy is as it was', b_acl is not distinct from (select proacl::text from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure));
  CHECK('nobody signed out can call any of it', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('vendor_appraisal_plan_save', 'vendor_appraisal_plan', 'agent_appraisal_plan_settle', 'agent_example_picture', 'appraisal_plan_clean', 'appraisal_plan_closed', 'ap_closer_button_16') and has_function_privilege('anon', p.oid, 'execute')));
  CHECK('the inner ones are for the database only', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('appraisal_plan_clean', 'appraisal_plan_closed', 'ap_closer_button_16', 'appraisal_snapshot_build') and has_function_privilege('authenticated', p.oid, 'execute')));

  -- ── the copy sent before: a seller can still send a list; no example, no new words ──
  CHECK('the copy sent before is as it was', (select content::text = sent0::text and (content->>'look')::int = 15 from public.appraisal_snapshots where id = sid));
  perform set_config('request.jwt.claims', owner1, true);
  j := public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1,"x_twilight":1},"band":"tm_lo","base":"premium","total":3600.5,"on_request":1,"prep":["Repaint the lounge"],"quoted":{"lim":5},"extra":"no"}'); p1 := (j->>'plan_id')::uuid;
  select plan into e from public.appraisal_vendor_plans where id = p1;
  CHECK('kept: only the keys a plan may hold, and never a seller''s own quote', e = '{"sel":{"lim":1,"x_twilight":1},"band":"tm_lo","base":"premium","total":3600.5,"on_request":1,"prep":["Repaint the lounge"]}');
  CHECK('Tim is told, once', (j->>'event_id') is not null and (select count(*) = 1 from public.appraisal_events where chain_id = (select chain_id from public.appraisal_snapshots where id = sid) and kind = 'plan_built'));
  j := public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1},"total":425}'); CHECK('changed: the first is kept as superseded', (select superseded_at is not null from public.appraisal_vendor_plans where id = p1) and j->>'event_id' is null); p1 := (j->>'plan_id')::uuid;
  j := public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1},"total":425,"was":null}'); CHECK('the same list again, its answer lost: the one that is there, and its email', (j->>'plan_id')::uuid = p1 and j->>'event_id' is not null);
  CHECK('an older page''s list never replaces it', public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1,"tv":1},"total":1,"was":null}') = '{"stale":true}' and (select superseded_at is null from public.appraisal_vendor_plans where id = p1));
  REFUSED('work that isn''t in it', $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1,"prep":["Sell the car"]}')$q$, 'isn''t in this appraisal');
  REFUSED('nothing chosen', $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{},"total":1}')$q$, 'at least one');
  REFUSED('half an item', $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1.5},"total":1}')$q$, 'couldn''t be read');
  REFUSED('a word for a number', $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":"1"},"total":1}')$q$, 'couldn''t be read');
  REFUSED('no plan at all', $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', null)$q$, 'couldn''t be read');
  REFUSED('a total below nothing', $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1},"total":-1}')$q$, 'couldn''t be read');
  j := public.vendor_appraisal_plan(sid); CHECK('they see their own', j->'mine'->'sel' = '{"lim":1}' and j->'settled' = 'null' and j->>'closed' = 'false');
  REFUSED('a seller settling it', $q$select public.agent_appraisal_plan_settle('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}', '{}', '{}', null)$q$, 'Agent only');
  REFUSED('a seller adding an example picture', $q$select public.agent_example_picture('drone', null)$q$, 'Agent only');

  -- ── the other owner, and strangers ──
  perform set_config('request.jwt.claims', owner2, true); j := public.vendor_appraisal_plan(sid); CHECK('nothing of the first one''s list', j->'mine' = 'null' and position('lim' in j::text) = 0);
  p2 := (public.vendor_appraisal_plan_save(sid, '{"sel":{"lim":1,"photosign":1},"total":560}')->>'plan_id')::uuid; CHECK('two lists, both current', (select count(*) = 2 from public.appraisal_vendor_plans where snapshot_id = sid and superseded_at is null));
  perform set_config('request.jwt.claims', shared, true);
  REFUSED('someone it wasn''t sent to, looking', $q$select public.vendor_appraisal_plan('$q$ || sid || $q$')$q$, 'Not found'); REFUSED('and sending', $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}')$q$, 'Not found');
  perform set_config('request.jwt.claims', '', true); REFUSED('signed out', $q$select public.vendor_appraisal_plan('$q$ || sid || $q$')$q$, 'Not found');

  -- ── Tim settles it ──
  perform set_config('request.jwt.claims', agent, true); pkg := '{"pkg":null,"band":"tm_lo","items":{"photosign":1},"quoted":{},"extras":[{"name":"Repaint the lounge","price":"1250"}],"override":""}';
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1,"photosign":1},"total":1810,"prep":["Repaint the lounge"],"quoted":{"Repaint the lounge":1250,"gone":5}}', array[p1], pkg, null);
  CHECK('a list he hasn''t seen: nothing saved', j = '{"ok":false,"stale":"plans"}' and not exists (select 1 from public.appraisal_vendor_plans where snapshot_id = sid and email = 'from-tim'));
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1,"photosign":1},"total":1810,"prep":["Repaint the lounge"],"quoted":{"Repaint the lounge":1250,"gone":5}}', array[p1, p2], pkg, null); select id into tid from public.property_timelines where property_id = pid and closed_at is null;
  CHECK('settled, with his quote', (j->>'ok')::boolean and (select plan->'quoted' = '{"Repaint the lounge":1250}' and created_at = (j->>'at')::timestamptz and email = 'from-tim' from public.appraisal_vendor_plans where id = (j->>'plan_id')::uuid));
  CHECK('it is the home''s package in Your campaign', (select campaign_package = pkg from public.property_timelines where id = tid) and j->'package' = pkg);
  CHECK('agreed without his check of their lists: they stay on Home', (select count(*) = 2 from public.appraisal_events where snapshot_id = sid and kind = 'plan_built' and seen_at is null));
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1,"photosign":1},"total":1810,"prep":["Repaint the lounge"],"quoted":{"Repaint the lounge":1250}}', array[p1, p2], pkg, null, true); CHECK('the same again after a lost answer: not newer', (j->>'ok')::boolean);
  CHECK('and off his list on Home', not exists (select 1 from public.appraisal_events where snapshot_id = sid and kind = 'plan_built' and seen_at is null));
  CHECK('their own lists stay as they sent them', (select count(*) = 2 from public.appraisal_vendor_plans where id in (p1, p2) and superseded_at is null));
  REFUSED('a quote that isn''t money', $q$select public.agent_appraisal_plan_settle('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1,"quoted":{"lim":"lots"}}', '{}', '{}', null)$q$, 'amount in dollars');
  j := public.agent_appraisal_plan_settle(sid, '{"sel":{"lim":1},"total":425}', (select array_agg(id) from public.appraisal_vendor_plans where snapshot_id = sid and superseded_at is null), '{"pkg":null,"band":"tm_lo","items":{},"quoted":{},"extras":[],"override":""}', '{"pkg":"elite"}');
  CHECK('the package changed since he looked: nothing saved', j->>'stale' = 'package' and j->'package' = pkg and (select campaign_package = pkg from public.property_timelines where id = tid) and (select count(*) = 1 from public.appraisal_vendor_plans where snapshot_id = sid and email = 'from-tim' and superseded_at is null));
  perform set_config('request.jwt.claims', owner2, true); j := public.vendor_appraisal_plan(sid); CHECK('each seller sees what he settled, and only their own list', (j->'settled'->'quoted'->>'Repaint the lounge')::numeric = 1250 and j->>'settled_at' is not null and j->'mine'->'sel' = '{"lim":1,"photosign":1}' and position('rb-' in j::text) = 0);

  -- a seller asks again for what he took out, with a list just like their earlier one: a new list, never the old one's "sent"
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_appraisal_plan_save(sid, jsonb_build_object('sel', jsonb_build_object('lim', 1), 'total', 425, 'was', p1));
  CHECK('the same list again after he settled: a new one, for him to see', j->>'plan_id' is not null and (j->>'plan_id')::uuid <> p1 and (select superseded_at is not null from public.appraisal_vendor_plans where id = p1)); p1 := (j->>'plan_id')::uuid;

  -- ── closed once the agreement is out ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.agreements (ref, property_id, status) values ('RB-PRACTICE-118-1', pid, 'draft') returning id into ag; CHECK('a draft agreement closes nothing', not public.appraisal_plan_closed(pid));
  update public.agreements set status = 'sent' where id = ag; CHECK('sent: closed', public.appraisal_plan_closed(pid)); REFUSED('Tim, once it is out', $q$select public.agent_appraisal_plan_settle('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}', '{}', '{}', null)$q$, 'plan is closed');
  perform set_config('request.jwt.claims', owner1, true); REFUSED('a seller, once it is out', $q$select public.vendor_appraisal_plan_save('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}')$q$, 'can''t be changed here'); CHECK('and they are told', (public.vendor_appraisal_plan(sid)->>'closed')::boolean);

  delete from public.agreements where id = ag; perform set_config('request.jwt.claims', agent, true);
  update public.properties set cycle_at = clock_timestamp() + interval '1 second' where id = pid; REFUSED('settling it for the next owners', $q$select public.agent_appraisal_plan_settle('$q$ || sid || $q$', '{"sel":{"lim":1},"total":1}', '{}', '{}', null)$q$, 'earlier sale');

  -- ── the example pictures, and a copy sent now ──
  perform set_config('request.jwt.claims', agent, true);
  REFUSED('a kind that isn''t one', $q$select public.agent_example_picture('car', null)$q$, 'Not one of'); REFUSED('a picture from somewhere else', $q$select public.agent_example_picture('drone', 'profile/me.jpg')$q$, 'not in its folder'); REFUSED('one that never arrived', $q$select public.agent_example_picture('drone', '$q$ || pic || $q$')$q$, 'hasn''t arrived');
  insert into storage.objects (bucket_id, name) values ('site-public', pic); j := public.agent_example_picture('drone', pic); CHECK('added', j->'drone'->>'path' = pic);
  CHECK('and never in what anyone signed out may read', position('example_pictures' in public.site_profile_public()::text) = 0 and position(pic in public.site_profile_public()::text) = 0);
  insert into public.properties (address) values ('11 Rbten Street, Rbvale') returning id into pid2; insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid2, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid2, 'RB two', '11 Rbten Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', secs) returning id into aid2;
  e := public.appraisal_snapshot_build(aid2, '{}'); CHECK('no copy of the picture made: left out, and he is told', not (e->'content' ? 'examples') and e->'left_out' @> '[{"which":"an example picture"}]');
  CHECK('look 16, and the button''s new words', (e->'content'->>'look')::int = 16 and e->'content'->'sections' @> '[{"type":"closer","button":"Let''s talk about next steps"}]');
  insert into storage.objects (bucket_id, name) select 'appraisal-media', 'appraisals/' || aid2 || '/site/' || replace(pic, '/', '-');
  e := public.appraisal_snapshot_build(aid2, '{}')->'content'; CHECK('with its copy made: sealed', e->'examples' ? 'drone' and e->'examples'->>'drone' like 'appraisals/' || aid2 || '/site/%');
  update public.appraisal_views set sections = jsonb_set(sections, '{2,button}', '"RB my own words"') where id = aid2; CHECK('Tim''s own words on the button are his', public.appraisal_snapshot_build(aid2, '{}')->'content'->'sections' @> '[{"type":"closer","button":"RB my own words"}]');
  j := public.agent_example_picture('drone', null); CHECK('taken off again', not (j ? 'drone'));

  raise exception 'ROLLBACK % checks as expected. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
