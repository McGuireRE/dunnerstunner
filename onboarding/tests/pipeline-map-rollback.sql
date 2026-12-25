-- Rollback test for migration 101 (the pipeline on a map, suburbs, What's nearby, LockedOn). Run with
-- onboarding/tests/pipeline-map-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. Nothing is kept: no table, index, function, trigger, secret or row.
-- Each check ends "true" when it is right; "false", or words in CAPITALS, mean something was wrong; the first line counts them.
-- Needs 081 applied first. Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as
-- on the local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the
-- block (names Rbsomething, emails at example.com, addresses "9nnn Rbmap Street, Rbvale", numbers 021 000 00xx), all undone by the final
-- raise. Nothing is emailed or texted, and nothing calls LockedOn or LINZ. It prints true or false only: never a name, number, address, email
-- or secret from a real row.
do $t$
declare out text := ''; j jsonb; j2 jsonb; j3 jsonb; x text; y text; n int; fnn text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-pm-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  tims text[] := array['agent_pipeline', 'agent_map_point', 'agent_lockedon', 'agent_lockedon_check', 'agent_lockedon_import', 'agent_lockedon_undo', 'agent_lockedon_settle'];
  inner_ text[] := array['map_key', 'map_key_street', 'map_point_put', 'map_point_json', 'map_point_from_lookup', 'lockedon_never', 'lockedon_text', 'lockedon_word_stage', 'lockedon_name', 'lockedon_just_made', 'lockedon_homes', 'lockedon_person_is', 'lockedon_no_contact',
    'lockedon_person_fill', 'lockedon_person_make', 'lockedon_lead_person', 'lockedon_property_put', 'lockedon_take', 'lockedon_run', 'lockedon_touched',
    'map_same_house', 'lockedon_marked', 'lockedon_flagged', 'lockedon_details', 'lockedon_held', 'lockedon_client_put', 'lockedon_mark_key', 'lockedon_mark', 'lockedon_mark_done', 'lockedon_mark_put', 'lockedon_mark_move', 'lockedon_mark_hold', 'lockedon_code', 'lockedon_reach', 'lockedon_holders', 'lockedon_names', 'lockedon_who', 'lockedon_as_left', 'lockedon_method_left', 'lockedon_hold',
    'lockedon_away', 'lockedon_nameless', 'lockedon_by', 'lockedon_mark_ways', 'lockedon_mark_own', 'lockedon_alone', 'lockedon_marked_by', 'lockedon_join'];
  joins_ text[] := array['person_join_carry', 'person_join_take'];   -- 081's, with lines marked 101 added (compared without their whole-line comments, which the practice run leaves out)
  fns_before text; join_before text; trg_before text; pol_before text; sig_before text; before_ jsonb := '{}'; t text; sec text;
  p1 uuid; p2 uuid; p3 uuid; p4 uuid; p5 uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; ag uuid; run_ uuid; rid uuid; rid2 uuid; req jsonb; words jsonb := '{"prospect":"lead","appraised":"appr","signed up":"list","old":"out","sold":"lead"}';
  counts_before jsonb; said timestamptz := now() - interval '1 day';
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)); end if;
  if to_regprocedure('public.agent_people_cards()') is null then raise exception 'STOPPED: 081 is not here, so 101 was not run'; end if;
  if to_regclass('public.map_points') is not null then raise exception 'STOPPED: 101 is already applied here'; end if;

  -- ── before 101 ──
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (joins_);
  select string_agg(p.proname || ':' || regexp_replace(pg_get_functiondef(p.oid), '\n\s*--[^\n]*', '', 'g') || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into join_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins_);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  foreach t in array array['properties', 'leads', 'crm_contacts', 'crm_contact_methods', 'crm_property_links', 'council_lookups', 'property_timelines', 'agreements', 'signatures', 'person_links'] loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x; before_ := before_ || jsonb_build_object(t, x);
  end loop;

  execute $mig$__MIGRATION__$mig$;

  -- ── applying 101 changes nothing already here ──
  foreach t in array array['properties', 'leads', 'crm_contacts', 'crm_contact_methods', 'crm_property_links', 'council_lookups', 'property_timelines', 'agreements', 'signatures', 'person_links'] loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x;
    out := out || 'no row of ' || t || ' changed: ' || (x = before_->>t) || '; ';
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (tims || inner_ || joins_ || 'lockedon_feed'::text);
  out := out || 'no other function, or its grants, changed: ' || (x = fns_before) || '; ';
  select string_agg(p.proname || ':' || regexp_replace(pg_get_functiondef(p.oid), '\n(\s*--|[^\n]*-- 101)[^\n]*', '', 'g') || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins_);
  out := out || 'the two steps of Same person are 081''s, but for lines marked 101: ' || (x = join_before) || '; ';
  out := out || 'the functions 101 makes are the ones named: ' || ((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text)) = cardinality(tims || inner_) + 1) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname not in ('map_point_from_lookup', 'touch_map_points', 'touch_lockedon_records');
  out := out || 'no other trigger changed: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename not in ('map_points', 'lockedon_records', 'lockedon_runs');
  out := out || 'no other policy changed: ' || (x = pol_before) || '; ';
  out := out || 'Tim''s functions: definer, search path public, signed-in only: ' || (select bool_and(p.prosecdef and 'search_path=public' = any (p.proconfig) and has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims)) || '; ';
  out := out || 'the inner ones: nobody, search path public: ' || (select bool_and('search_path=public' = any (p.proconfig) and not has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (inner_)) || '; ';
  out := out || 'the feed: the service role only: ' || (has_function_privilege('service_role', 'public.lockedon_feed(text,jsonb)', 'EXECUTE') and not has_function_privilege('authenticated', 'public.lockedon_feed(text,jsonb)', 'EXECUTE') and not has_function_privilege('anon', 'public.lockedon_feed(text,jsonb)', 'EXECUTE')) || '; ';
  out := out || 'nothing 101 makes is open to everyone: ' || (not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text) and a.grantee = 0)
      and (select bool_and(p.proacl is not null) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text))) || '; ';
  out := out || 'the three tables: row security on, read only: ' || (select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'SELECT') and not has_table_privilege('authenticated', c.oid, 'INSERT') and not has_table_privilege('authenticated', c.oid, 'UPDATE') and not has_table_privilege('authenticated', c.oid, 'DELETE') and not has_table_privilege('anon', c.oid, 'SELECT'))
      from pg_class c where c.oid in ('public.map_points'::regclass, 'public.lockedon_records'::regclass, 'public.lockedon_runs'::regclass)) || '; ';
  out := out || 'the feed''s secret is made, and no map setting is: ' || ((select length(value) from public.app_secrets where name = 'lockedon_feed') = 64 and not exists (select 1 from public.app_secrets where name = 'map_tiles')) || '; ';
  out := out || 'every point comes from a good lookup, one a home: ' || (not exists (select 1 from public.map_points m where m.came_from <> 'lookup' or m.state = 'none' or not exists (select 1 from public.council_lookups c where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and public.map_key(c.asked) = m.addr_key))) || '; ';
  out := out || 'and none was missed: ' || (not exists (select 1 from public.council_lookups c where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and public.map_key(c.asked) is not null and not exists (select 1 from public.map_points m where m.addr_key = public.map_key(c.asked)))) || '; ';

  out := out || 'a dot only where the lookup matched the same house number, else one to check: ' || (not exists (select 1 from public.map_points m where (m.state = 'found') <> public.map_same_house(m.address, m.matched))) || '; ';
  out := out || 'the same house: a flat is at its number, next door and 14A for 14 are not: ' || (public.map_same_house('Flat 2, 14 Rbmap Street, Rbvale', '14 Rbmap Street, Rbvale') and public.map_same_house('14a Rbmap St', '14A RBMAP STREET') and not public.map_same_house('14 Rbmap Street', '16 Rbmap Street')
    and not public.map_same_house('14 Rbmap Street', '14A Rbmap Street') and not public.map_same_house('14 Rbmap Street', '') and not public.map_same_house('Rbmap Street', 'Rbmap Street')) || '; ';

  -- ── the key ──
  out := out || 'the key is the portal''s own: ' || (public.map_key('9001 Rbmap Street, Rbvale') = replace(public.sales_prop_key('9001 Rbmap Street, Rbvale'), '|', ' ') and public.map_key('9001 rbmap st, Rbvale, Dunedin 9012') = public.map_key('9001 Rbmap Street, Rbvale')
    and public.map_key('9001 Rbmap Street Rbvale') = public.map_key('9001 Rbmap Street, Rbvale') and public.map_key('Unit 2, 9001 Rbmap Street, Rbvale') <> public.map_key('9001 Rbmap Street, Rbvale') and public.map_key('Rbmap Street, Rbvale') is null and public.map_key('') is null) || '; ';

  -- ── who may ask ──
  perform set_config('request.jwt.claims', stranger, true);
  n := 0;
  begin perform public.agent_pipeline(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale"}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon_check('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon_import('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon_undo(gen_random_uuid()); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon_settle(gen_random_uuid(), '{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  out := out || 'anyone else is refused by all seven: ' || (n = 7) || '; ';
  perform set_config('request.jwt.claims', agent, true);

  -- ── points ──
  j := public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","state":"check","from":"finder","options":[{"index":0,"label":"9001 Rbmap Street","finder":"orc"},{"index":"x","label":"no"}]}');
  out := out || 'an unsure answer is kept as one to pick from: ' || (j->>'state' = 'check' and jsonb_array_length(j->'options') = 1 and j->>'lon' is null) || '; ';
  j := public.agent_map_point('{"address":"9001 rbmap st, Rbvale","state":"found","lon":170.5,"lat":-45.9,"matched":"9001 Rbmap Street"}');
  out := out || 'the one picked is its point, still one row: ' || (j->>'state' = 'found' and (j->>'lon')::float = 170.5 and (select count(*) from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale')) = 1) || '; ';
  perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","state":"none"}');
  out := out || 'a later empty answer does not take it away: ' || ((select state from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale')) = 'found') || '; ';
  perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","from":"hand","lon":170.51,"lat":-45.91}');
  perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","state":"found","lon":170.6,"lat":-45.8}');
  insert into public.council_lookups (asked, matched_address, status, result, created_by) values ('9001 Rbmap Street, Rbvale', '9001 Rbmap Street', 'ok', '{"point":{"x":170.7,"y":-45.7,"wkid":4326}}', 'rb'), ('9002 Rbmap Street, Rbvale', '9002 Rbmap Street', 'ok', '{"point":{"x":170.52,"y":-45.92,"wkid":4326}}', 'rb'),
    ('9003 Rbmap Street, Rbvale', null, 'ok', '{"point":{"x":1406000,"y":4917000,"wkid":2193}}', 'rb'), ('9004 Rbmap Street, Rbvale', null, 'weak', '{"point":{"x":170.52,"y":-45.92,"wkid":4326}}', 'rb'), ('9005 Rbmap Street, Rbvale', null, 'ok', '{"point":{"x":"no","y":{},"wkid":4326}}', 'rb'),
    ('9007 Rbmap Street, Rbvale', '9009 Rbmap Street, Rbvale', 'ok', '{"point":{"x":170.53,"y":-45.92,"wkid":4326}}', 'rb');
  out := out || 'a lookup that matched next door is one to check, never a dot: ' || ((select state = 'check' and lon is null and matched = '9009 Rbmap Street, Rbvale' from public.map_points where addr_key = public.map_key('9007 Rbmap Street, Rbvale'))) || '; ';
  out := out || 'a pin by hand is never written over: ' || ((select lon from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale')) = 170.51) || '; ';
  out := out || 'a new lookup gives its point, and one not in 4326, unsure or broken gives none, and is still kept: ' || (exists (select 1 from public.map_points where addr_key = public.map_key('9002 Rbmap Street, Rbvale') and came_from = 'lookup' and lat = -45.92)
    and not exists (select 1 from public.map_points where addr_key in (public.map_key('9003 Rbmap Street, Rbvale'), public.map_key('9004 Rbmap Street, Rbvale'), public.map_key('9005 Rbmap Street, Rbvale'))) and (select count(*) from public.council_lookups where created_by = 'rb') = 6) || '; ';
  n := 0;
  begin perform public.agent_map_point('{"address":"Rbmap Street, Rbvale","lon":170.5,"lat":-45.9}'); exception when others then n := n + 1; end;
  begin perform public.agent_map_point('{"address":"9006 Rbmap Street, Rbvale","lon":10,"lat":50}'); exception when others then n := n + 1; end;
  begin perform public.agent_map_point('{"address":"9006 Rbmap Street, Rbvale","from":"hand","state":"none"}'); exception when others then n := n + 1; end;
  begin perform public.agent_map_point('{"address":"9006 Rbmap Street, Rbvale","from":"lookup","lon":170.5,"lat":-45.9}'); exception when others then n := n + 1; end;
  out := out || 'no number, not in New Zealand, an empty pin and a made-up source are refused: ' || (n = 4) || '; ';
  perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","forget":true}');
  out := out || 'look again takes the row off: ' || (not exists (select 1 from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale'))) || '; ';

  -- ── the pipeline ──
  insert into public.properties (address, stage) values ('9010 Rbmap Street, Rbvale', 'questionnaire') returning id into p1;
  insert into public.properties (address, stage) values ('9011 Rbmap Street, Rbvale', 'agreement') returning id into p2;
  insert into public.properties (address, stage) values ('9012 Rbmap Street, Rbvale', 'live') returning id into p3;
  insert into public.properties (address, stage) values ('9013 Rbmap Street, Rbvale', 'appraisal') returning id into p4;
  insert into public.record_shelf (kind, record_id, state, label) values ('property', p4, 'removed', 'rb');
  insert into public.agreements (property_id, address, status, countersigned_at) values (p2, '9011 Rbmap Street, Rbvale', 'countersigned', now()) returning id into ag;
  update public.properties set stage = 'signed' where id = p2 and stage <> 'signed';
  insert into public.property_people (property_id, legal_name, email) values (p1, 'Ana Rbmapowner', 'rb-pm-ana@example.com');
  l1 := (public.agent_lead_create('{"kind":"seller","address":"9014 Rbmap Street, Rbvale","notes":"Rb note"}')->>'id')::uuid;
  l2 := (public.agent_lead_create('{"kind":"buyer","place":"Rb buyer","name":"Bo Rbmapbuyer","email":"rb-pm-bo@example.com"}')->>'id')::uuid;
  select contact_id into c1 from public.leads where id = l2;
  insert into public.crm_tasks (title, due_at, property_id) values ('Rb later', now() + interval '9 days', p1), ('Rb first', now() - interval '3 days', p1);
  with m as (insert into public.crm_communications (channel, occurred_at, summary) values ('call', now() - interval '2 days', 'rb') returning id) insert into public.crm_communication_links (communication_id, property_id) select id, p1 from m;
  insert into public.crm_profiles (contact_id, profile_type, lead_id, suburbs) values (c1, 'buyer', l2, array['Rbvale', 'Rbhill']);
  j := public.agent_pipeline();
  select h into j2 from jsonb_array_elements(j->'homes') h where h->>'property_id' = p1::text;
  out := out || 'a file with no countersigned agreement is an Appraisal, with its owner: ' || (j2->>'pk' = 'appr' and j2->'people'->0->>'name' = 'Ana Rbmapowner' and position('rb-pm-ana@example.com' in j2->>'find') > 0) || '; ';
  out := out || 'its first thing due, its tasks and the last time in touch come with it: ' || (j2->'step'->>'title' = 'Rb first' and (j2->>'tasks_open')::int = 2 and (j2->>'tasks_overdue')::int = 1 and (j2->>'last_touch')::timestamptz = now() - interval '2 days') || '; ';
  out := out || 'a countersigned agreement not live is Coming to market: ' || (exists (select 1 from jsonb_array_elements(j->'homes') h where h->>'property_id' = p2::text and h->>'pk' = 'list')) || '; ';
  out := out || 'live and removed files are not in it: ' || (not exists (select 1 from jsonb_array_elements(j->'homes') h where h->>'property_id' in (p3::text, p4::text))) || '; ';
  out := out || 'an open seller lead has its key and note: ' || (j->'leads'->l1::text->>'key' = public.map_key('9014 Rbmap Street, Rbvale') and j->'leads'->l1::text->>'note' = 'Rb note') || '; ';
  out := out || 'a buyer has only the suburbs recorded: ' || (j->'leads'->l2::text->'suburbs' = '["Rbvale","Rbhill"]'::jsonb) || '; ';
  insert into public.market_sales (suburb, sold_on, price, address, source_ref) values ('Rbvale', current_date - 30, 500000, '7 Rbmap Street', 'rb-pm-1');
  insert into public.suburb_groups (name, suburbs) values ('Rb group', array['Rblisted']);
  j2 := public.agent_pipeline();
  out := out || 'the suburbs and streets Buyer-safe may say are the Sales library''s and his lists'', and never a word typed in an address: ' || (j2->'suburbs' @> '["Rbvale","Rblisted"]'::jsonb and not j2->'suburbs' ? 'Rbhill' and j2->'streets' ? public.map_key('9014 Rbmap Street, Rbvale') and jsonb_array_length(j->'streets') < jsonb_array_length(j2->'streets')) || '; ';
  out := out || 'the background map is not set: ' || (j->'tiles' = 'null'::jsonb) || '; ';
  out := out || 'looking around from a live file works, from a removed one does not: ' || (public.agent_pipeline(p3)->'near'->>'key' = public.map_key('9012 Rbmap Street, Rbvale')) || '; ';
  begin perform public.agent_pipeline(p4); out := out || 'A REMOVED FILE WAS LOOKED AROUND FROM; '; exception when others then null; end;

  -- ── the import: the check list keeps nothing ──
  c2 := (public.agent_lead_person(l1, '{"as":"main","name":"Cy Rbmapone","phone":"021 000 0071"}')->>'contact_id')::uuid;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Di Rbmapmail', 'rb', 'opted_in', 'contact') returning id into c3;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c3, 'email', 'rb-pm-di@example.com', 'rb');
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Ed Rbmapshare', 'rb', 'unknown', 'lead') returning id into c4;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Flo Rbmapshare', 'rb', 'unknown', 'lead') returning id into c5;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c4, 'mobile', '021 000 0072', 'rb'), (c5, 'mobile', '021 000 0072', 'rb');
  req := jsonb_build_object('said_at', said, 'words', words, 'rows', '[
    {"n":1,"id":"RB1","status":"Prospect","address":"9020 Rbmap Street, Rbvale","name":"Gus Rbmapnew","email":"rb-pm-gus@example.com","phone":"021 000 0073","client_id":"RBC1"},
    {"n":2,"id":"RB2","status":"Appraised","address":"9021 Rbmap Street, Rbvale","name":"Di Rbmapmail","email":"rb-pm-di@example.com","phone":"021 000 0074","dnc":"Yes","client_id":"RBC2"},
    {"n":3,"id":"RB3","status":"Prospect","address":"9022 Rbmap Street, Rbvale","name":"Ed Rbmapshare","phone":"021 000 0072"},
    {"n":4,"id":"RB4","status":"Prospect","address":"9023 Rbmap Street, Rbvale","name":"Di Rbmapmail"},
    {"n":5,"id":"RB5","status":"Sold","address":"9024 Rbmap Street, Rbvale","name":"Hal Rbmapsold","email":"rb-pm-hal@example.com"},
    {"n":6,"id":"RB6","status":"Old","address":"9025 Rbmap Street, Rbvale"},
    {"n":7,"id":"RB7","status":"Prospect","address":"9014 Rbmap Street, Rbvale","name":"Cy Rbmapone","phone":"+64 21 000 0071","email":"rb-pm-cy@example.com"},
    {"n":8,"id":"RB8","status":"Prospect","address":"9010 Rbmap Street, Rbvale","name":"Someone Rbmapelse"},
    {"n":9,"id":"RB9","status":"Prospect","address":"Rbmap Street"},
    {"n":10,"id":"RB10","status":"Unheard of","address":"9026 Rbmap Street, Rbvale"},
    {"n":11,"id":"RB11","status":"Signed up","address":"9027 Rbmap Street, Rbvale","name":"Gus Rbmapnew","email":"rb-pm-gus@example.com"},
    {"n":12,"id":"RB12","status":"Prospect","address":"9028 Rbmap Street, Rbvale","name":"Ivy and Jo Rbmaptwo","email":"rb-pm-two@example.com"},
    {"n":13,"id":"RB13","status":"Prospect","address":"9013 Rbmap Street, Rbvale"},
    {"n":14,"id":"RB14","status":"Prospect","address":"9010 Rbmap Street, Rbother"},
    {"n":15,"id":"RB15","status":"Prospect","address":"9029 Rbmap Street, Rbvale","name":"Di Rbmapother","email":"rb-pm-di@example.com"}]'::jsonb);
  counts_before := jsonb_build_object('l', (select count(*) from public.leads), 'p', (select count(*) from public.properties), 'c', (select count(*) from public.crm_contacts), 'm', (select count(*) from public.crm_contact_methods), 'h', (select count(*) from public.crm_contact_changes), 'r', (select count(*) from public.lockedon_records));
  j := public.agent_lockedon_check(req);
  out := out || 'the check list keeps nothing: ' || (counts_before = jsonb_build_object('l', (select count(*) from public.leads), 'p', (select count(*) from public.properties), 'c', (select count(*) from public.crm_contacts), 'm', (select count(*) from public.crm_contact_methods), 'h', (select count(*) from public.crm_contact_changes), 'r', (select count(*) from public.lockedon_records))) || '; ';
  select string_agg((q->>'n') || (q->>'is'), ' ' order by (q->>'n')::int) into x from jsonb_array_elements(j->'rows') q;
  if x <> '1new 2new 3check 4check 5out 6out 7here 8here 9check 10check 11new 12check 13check 14check 15check' then out := out || 'THE CHECK LIST SAID ' || x || '; '; end if;
  out := out || 'new, here, to check and left out, with counts: ' || (j->'counts' = '{"here":2,"new":3,"check":8,"out":2}'::jsonb) || '; ';
  begin perform public.agent_lockedon_import(req); out := out || 'BROUGHT IN WITHOUT A CHECK LIST; '; exception when others then null; end;
  begin perform public.agent_lockedon_import(req || '{"mark":"0"}'); out := out || 'BROUGHT IN AGAINST ANOTHER CHECK LIST; '; exception when others then out := out || 'a list that has changed since is refused: ' || (sqlerrm like 'Something changed%') || '; '; end;

  -- ── Bring them in ──
  j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark')); run_ := (j2->>'run')::uuid;
  out := out || 'it does what the check list said: ' || (j2->'rows' = j->'rows') || '; ';
  select l.id into l3 from public.leads l where l.place = '9020 Rbmap Street, Rbvale';
  out := out || 'a new prospect is a seller lead with LockedOn in its note and the date set, at a place and not a property file: ' || (exists (select 1 from public.leads l join public.properties p on p.id = l.property_id where l.id = l3 and l.kind = 'seller' and l.status = 'open' and l.notes like 'LockedOn: Prospect.%' and l.lockedon_added_at is not null and p.profile_only and l.became_file_at is null)) || '; ';
  select contact_id into c1 from public.leads where id = l3;
  out := out || 'its person is new, their details marked found in LockedOn: ' || (exists (select 1 from public.crm_contacts c where c.id = c1 and c.relationship = 'lead' and c.lockedon_client_id = 'RBC1') and (select count(*) from public.crm_contact_methods m where m.contact_id = c1 and m.got = 'found' and m.found_where = 'LockedOn') = 2) || '; ';
  out := out || 'the same new person on two homes is one record: ' || ((select contact_id from public.leads where place = '9027 Rbmap Street, Rbvale') = c1 and (select count(*) from public.crm_contacts where display_name = 'Gus Rbmapnew') = 1) || '; ';
  out := out || 'someone here is matched, their blank number filled, their email kept: ' || ((select contact_id from public.leads where place = '9021 Rbmap Street, Rbvale') = c3 and (select count(*) from public.crm_contact_methods where contact_id = c3) = 2 and (select lockedon_client_id from public.crm_contacts where id = c3) = 'RBC2') || '; ';
  out := out || 'do not contact is carried across, on every way to reach them: ' || ((select status || marketing_consent from public.crm_contacts where id = c3) = 'do_not_contactopted_out' and not exists (select 1 from public.crm_contact_methods where contact_id = c3 and opted_out_at is null) and exists (select 1 from public.crm_contact_changes where contact_id = c3 and what = 'consent')) || '; ';
  out := out || 'a lead already here keeps its person and gains only the blank email: ' || ((select contact_id from public.leads where id = l1) = c2 and (select count(*) from public.crm_contact_methods where contact_id = c2) = 2 and (select notes from public.leads where id = l1) = 'Rb note' and (select count(*) from public.leads where property_id = (select property_id from public.leads where id = l1)) = 1) || '; ';
  out := out || 'a property file is never changed, and gets no lead or person: ' || (not exists (select 1 from public.leads where property_id = p1) and not exists (select 1 from public.crm_contacts where display_name = 'Someone Rbmapelse') and (select stage from public.properties where id = p1) = 'questionnaire') || '; ';
  out := out || 'a sold home makes no lead, though its word was given Lead, and keeps no name: ' || (not exists (select 1 from public.leads where place = '9024 Rbmap Street, Rbvale') and (select state = 'out' and fields = '{}'::jsonb from public.lockedon_records where lockedon_id = 'RB5')) || '; ';
  out := out || 'nothing to check was made or joined: ' || (not exists (select 1 from public.properties where address in ('9022 Rbmap Street, Rbvale', '9023 Rbmap Street, Rbvale', '9026 Rbmap Street, Rbvale', '9028 Rbmap Street, Rbvale', '9010 Rbmap Street, Rbother', '9029 Rbmap Street, Rbvale'))) || '; ';
  out := out || 'a settled row keeps no name, email or number: ' || (not exists (select 1 from public.lockedon_records where state <> 'check' and (fields ? 'name' or fields ? 'email' or fields ? 'phone' or fields ? 'address'))) || '; ';
  out := out || 'LockedOn''s stage is read with the lead: ' || (public.agent_pipeline()->'leads'->((select id from public.leads where place = '9021 Rbmap Street, Rbvale')::text)->>'lo' = 'appr') || '; ';
  j := public.agent_lockedon_check(req);
  out := out || 'the same file again brings in nothing: ' || (j->'counts'->>'new' = '0' and (j->'counts'->>'here')::int = 5) || '; ';
  j := public.agent_lockedon();
  out := out || 'eight wait, with the people and homes to choose from, and one run to undo: ' || (j->>'waiting' = '8' and jsonb_array_length(j->'checks') = 8 and j->'runs'->0->>'run' = run_::text
    and exists (select 1 from jsonb_array_elements(j->'checks') q, jsonb_array_elements(q->'asks') a where a->>'ask' = 'person' and a->'options' @> jsonb_build_array(jsonb_build_object('id', c4, 'label', 'Ed Rbmapshare')))
    and exists (select 1 from jsonb_array_elements(j->'checks') q, jsonb_array_elements(q->'asks') a where a->>'ask' = 'property' and a->'options' @> jsonb_build_array(jsonb_build_object('id', p1, 'label', '9010 Rbmap Street, Rbvale')))) || '; ';
  out := out || 'the words chosen are remembered, never one for sold: ' || (j->'words'->>'prospect' = 'lead' and j->'words'->>'signed up' = 'list' and not j->'words' ? 'sold') || '; ';

  -- ── settling ──
  select id into rid from public.lockedon_records where lockedon_id = 'RB3';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('person', c4));
  out := out || 'the person chosen: the lead is made with them: ' || (j->>'is' = 'new' and (select contact_id from public.leads where place = '9022 Rbmap Street, Rbvale') = c4 and (select run_id is null and not fields ? 'phone' from public.lockedon_records where id = rid)) || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RB9';
  j := public.agent_lockedon_settle(rid, '{"address":"9030 Rbmap Street, Rbvale"}');
  out := out || 'the address put right: ' || (j->>'is' = 'new' and exists (select 1 from public.leads where place = '9030 Rbmap Street, Rbvale')) || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RB14';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('property', p1));
  out := out || 'the same home, said by Tim: ' || (j->>'is' = 'here' and (select property_id from public.lockedon_records where id = rid) = p1) || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RB10';
  j := public.agent_lockedon_settle(rid, '{"stage":"appr"}');
  out := out || 'a word chosen, and remembered: ' || (j->>'is' = 'new' and public.lockedon_word_stage('unheard OF') = 'appr') || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RB4';
  j := public.agent_lockedon_settle(rid, '{"out":true}');
  out := out || 'left out, with nothing of them kept: ' || (j->>'is' = 'out' and (select state = 'out' and fields = '{}'::jsonb from public.lockedon_records where id = rid)) || '; ';
  begin perform public.agent_lockedon_settle(rid, '{"out":true}'); out := out || 'SETTLED TWICE; '; exception when others then null; end;
  select id into rid from public.lockedon_records where lockedon_id = 'RB15';
  j := public.agent_lockedon_settle(rid, '{"person":"new"}');
  out := out || 'someone else with the same email, said by Tim: ' || (j->>'is' = 'new' and (select count(*) from public.crm_contacts where display_name = 'Di Rbmapother') = 1) || '; ';

  -- ── Undo ──
  insert into public.crm_tasks (title, lead_id, created_at, updated_at) values ('Rb call', l3, now() + interval '1 minute', now() + interval '1 minute') returning id into rid2;
  begin perform public.agent_lockedon_undo(run_); out := out || 'UNDONE THOUGH A TASK HAD BEEN ADDED; '; exception when others then out := out || 'a step added since holds the import, and it says where: ' || (sqlerrm like 'Something has been added at 9020%') || '; '; end;
  delete from public.crm_tasks where id = rid2;
  j := public.agent_lockedon_undo(run_);
  out := out || 'undone: its leads, places and new person gone: ' || (not exists (select 1 from public.leads where place in ('9020 Rbmap Street, Rbvale', '9021 Rbmap Street, Rbvale', '9027 Rbmap Street, Rbvale')) and not exists (select 1 from public.properties where address in ('9020 Rbmap Street, Rbvale', '9021 Rbmap Street, Rbvale', '9027 Rbmap Street, Rbvale'))
    and not exists (select 1 from public.crm_contacts where id = c1) and not exists (select 1 from public.lockedon_records where run_id = run_)) || '; ';
  out := out || 'the blanks it filled are blank again: ' || ((select count(*) from public.crm_contact_methods where contact_id = c3) = 1 and (select lockedon_client_id is null from public.crm_contacts where id = c3) and (select count(*) from public.crm_contact_methods where contact_id = c2) = 1 and (select lockedon_added_at is null and contact_id = c2 from public.leads where id = l1)) || '; ';
  out := out || 'do not contact stays: ' || ((select status || marketing_consent from public.crm_contacts where id = c3) = 'do_not_contactopted_out') || '; ';
  out := out || 'what Tim settled himself stays: ' || (exists (select 1 from public.leads where place = '9022 Rbmap Street, Rbvale') and exists (select 1 from public.leads where place = '9030 Rbmap Street, Rbvale')) || '; ';

  -- ── the feed ──
  select value into sec from public.app_secrets where name = 'lockedon_feed';
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  out := out || 'the wrong secret, or none, is refused: ' || (public.lockedon_feed('no', '{"type":"property","id":"RBF1"}')->>'refused' = 'secret' and public.lockedon_feed('', '{}')->>'refused' = 'secret' and public.lockedon_feed(null, '{}')->>'refused' = 'secret') || '; ';
  out := out || 'a message with no id, kind or time is refused: ' || (public.lockedon_feed(sec, '{"type":"property"}')->>'refused' = 'fields' and public.lockedon_feed(sec, '{"type":"offer","id":"1"}')->>'refused' = 'fields' and public.lockedon_feed(sec, '{"type":"property","id":"RBF1"}')->>'refused' = 'said_at') || '; ';
  -- (the words come from what Tim has chosen before: here, on a row of his own)
  insert into public.lockedon_records (kind, lockedon_id, status, stage, said_at, state, came, updated_at) values ('property', 'RBW1', 'Rb prospect', 'lead', said, 'out', 'file', now());
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now() - interval '2 hours', 'status', 'Rb prospect', 'address', '9040 Rbmap Street, Rbvale', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com'));
  select l.id, l.contact_id into l4, c1 from public.leads l where l.place = '9040 Rbmap Street, Rbvale';
  out := out || 'a new prospect with a word he has chosen is a lead: ' || (j->>'is' = 'new' and l4 is not null and c1 is not null) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now() - interval '2 hours', 'status', 'Rb prospect', 'address', '9040 Rbmap Street, Rbvale', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com'));
  out := out || 'the same message again does nothing: ' || (j->>'is' = 'here' and (select count(*) from public.leads where place = '9040 Rbmap Street, Rbvale') = 1) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now() - interval '3 hours', 'status', 'Sold', 'address', '9040 Rbmap Street, Rbvale'));
  out := out || 'an older message never overwrites a newer one: ' || ((select status || state from public.lockedon_records where lockedon_id = 'RBF1') = 'Rb prospectadded') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now() - interval '1 hour', 'status', 'Sold', 'address', '9040 Rbmap Street, Rbvale', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com'));
  out := out || 'sold, with the lead still open: one to check, and the lead is not touched: ' || (j->>'is' = 'check' and (select status from public.leads where id = l4) = 'open') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF2', 'said_at', now(), 'status', 'Rb brand new word', 'address', '9041 Rbmap Street, Rbvale'));
  out := out || 'a word nobody has chosen for waits: ' || (j->>'is' = 'check' and not exists (select 1 from public.properties where address = '9041 Rbmap Street, Rbvale')) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'client', 'id', 'RBC9', 'said_at', now(), 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com', 'phone', '021 000 0079', 'dnc', true));
  out := out || 'a client here: number filled, LockedOn id kept, do not contact carried: ' || (j->>'is' = 'here' and (select lockedon_client_id || status from public.crm_contacts where id = c1) = 'RBC9do_not_contact' and exists (select 1 from public.crm_contact_methods where contact_id = c1 and value_norm = '0210000079')) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'client', 'id', 'RBC9', 'said_at', now() + interval '1 second', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com', 'phone', '021 000 0079', 'dnc', false));
  out := out || 'and is never lifted by a later one: ' || ((select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
  n := (select count(*) from public.crm_contacts);
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'client', 'id', 'RBC10', 'said_at', now(), 'name', 'Lee Rbmapnobody', 'email', 'rb-pm-lee@example.com'));
  out := out || 'a client the portal does not have is not brought in, and nothing of them is kept: ' || (j->>'is' = 'out' and (select count(*) from public.crm_contacts) = n and (select fields = '{}'::jsonb from public.lockedon_records where lockedon_id = 'RBC10')) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'client', 'id', 'RBC11', 'said_at', now(), 'name', 'Moe Rbmapwrong', 'email', 'rb-pm-kit@example.com', 'dnc', true));
  out := out || 'a client whose name does not match the email waits: ' || (j->>'is' = 'check') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'inspection', 'id', 'RBI1', 'said_at', now(), 'on', to_char((now() at time zone 'Pacific/Auckland')::date - 1, 'YYYY-MM-DD'), 'address', '9010 Rbmap Street, Rbvale', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com'));
  out := out || 'an open home visit by someone certain is Interested in, Open home, with its date, and never an owner: ' || (j->>'is' = 'here' and exists (select 1 from public.crm_property_links where contact_id = c1 and property_id = p1 and role = 'open_home_attendee' and started_on = (now() at time zone 'Pacific/Auckland')::date - 1) and not exists (select 1 from public.crm_property_links where contact_id = c1 and property_id = p1 and role = 'owner')) || '; ';
  n := (select count(*) from public.lockedon_records);
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'inspection', 'id', 'RBI2', 'said_at', now(), 'on', '2026-12-01', 'address', '9010 Rbmap Street, Rbvale', 'name', 'Nat Rbmapvisitor', 'email', 'rb-pm-nat@example.com', 'phone', '021 000 0088'));
  j2 := public.lockedon_feed(sec, jsonb_build_object('type', 'inspection', 'id', 'RBI3', 'said_at', now(), 'on', '2026-12-01', 'address', '9010 Rbmap Street, Rbvale', 'name', 'Ed Rbmapshare', 'phone', '021 000 0072'));
  out := out || 'anyone else''s visit is dropped, and nothing of it is kept: ' || (j->>'is' = 'dropped' and j2->>'is' = 'dropped' and (select count(*) from public.lockedon_records) = n and not exists (select 1 from public.crm_contacts where display_name = 'Nat Rbmapvisitor')) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now(), 'deleted', true));
  out := out || 'deleted in LockedOn, with a lead here: one to check, nothing deleted: ' || (j->>'is' = 'check' and exists (select 1 from public.leads where id = l4)) || '; ';

  -- ── settling what the feed left ──
  perform set_config('request.jwt.claims', agent, true);
  select id into rid from public.lockedon_records where lockedon_id = 'RBF1';
  j := public.agent_lockedon_settle(rid, '{"seen":true}');
  out := out || 'seen, and nothing changed: ' || (j->>'is' = 'here' and (select status from public.leads where id = l4) = 'open') || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RBC11';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('person', c4));
  out := out || 'a client put with the person chosen, do not contact with it: ' || (j->>'is' = 'here' and (select status from public.crm_contacts where id = c4) = 'do_not_contact') || '; ';

  -- ── one LockedOn id, two addresses ──
  perform set_config('request.jwt.claims', agent, true);
  words := '{"rb prospect":"lead","rb gone":"out"}';
  req := jsonb_build_object('said_at', now() - interval '20 minutes', 'words', words, 'rows', '[{"n":1,"id":"RBX1","status":"Rb prospect","address":"9050 Rbmap Street, Rbvale","name":"Una Rbmapfirst","email":"rb-pm-una@example.com"},
    {"n":2,"id":"RBX1","status":"Rb prospect","address":"9051 Rbmap Street, Rbvale","name":"Vic Rbmapsecond","email":"rb-pm-vic@example.com"}]'::jsonb);
  j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark'));
  select l.id, l.property_id into l4, p5 from public.leads l where l.place = '9050 Rbmap Street, Rbvale';
  out := out || 'one id on two addresses in a file: the second is asked about, and nobody is put on the first: ' || (j2->'counts' = '{"here":0,"new":1,"check":1,"out":0}'::jsonb and l4 is not null and (select count(*) from public.lead_people where lead_id = l4) = 1
    and not exists (select 1 from public.crm_contacts where display_name = 'Vic Rbmapsecond') and (select asks->0->>'ask' = 'property' and asks->0->'options' ? p5::text from public.lockedon_records where kind = 'property' and lockedon_id = 'RBX1')) || '; ';
  out := out || 'and the first home''s lead keeps LockedOn''s stage while he is asked: ' || (public.agent_pipeline()->'leads'->(l4::text)->>'lo' = 'lead') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'inspection', 'id', 'RBXI', 'said_at', now(), 'on', '2026-12-01', 'property_id', 'RBX1', 'name', 'Una Rbmapfirst', 'email', 'rb-pm-una@example.com'));
  out := out || 'a visit under that id is not put on either home: ' || (j->>'is' = 'check' and not exists (select 1 from public.crm_property_links where role = 'open_home_attendee' and property_id = p5)) || '; ';
  select id into rid from public.lockedon_records where kind = 'property' and lockedon_id = 'RBX1';
  j := public.agent_lockedon_settle(rid, '{"property":"different"}');
  out := out || 'another home, said by Tim: its own lead and person, and the first is as it was: ' || (j->>'is' = 'new' and exists (select 1 from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.place = '9051 Rbmap Street, Rbvale' and c.display_name = 'Vic Rbmapsecond') and (select count(*) from public.lead_people where lead_id = l4) = 1
    and (select r.lead_id <> l4 and r.property_id <> p5 from public.lockedon_records r where r.id = rid)) || '; ';
  -- the same through the feed; and an address written another way that Tim says is the same home is not asked about again
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBX2', 'said_at', now() - interval '9 minutes', 'status', 'Rb prospect', 'address', '9052 Rbmap Street, Rbvale', 'name', 'Una Rbmapfirst', 'email', 'rb-pm-una@example.com'));
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBX2', 'said_at', now() - interval '8 minutes', 'status', 'Rb prospect', 'address', '9053 Rbmap Street, Rbvale', 'name', 'Wyn Rbmapthird', 'email', 'rb-pm-wyn@example.com'));
  out := out || 'the feed asks too: ' || (j->>'is' = 'check' and not exists (select 1 from public.crm_contacts where display_name = 'Wyn Rbmapthird') and (select count(*) from public.crm_property_links l join public.properties p on p.id = l.property_id where p.address = '9052 Rbmap Street, Rbvale') = 1) || '; ';
  select id, property_id into rid, p5 from public.lockedon_records where kind = 'property' and lockedon_id = 'RBX2';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('property', p5));
  out := out || 'the same home, said by Tim: the next question is the person: ' || (j->>'is' = 'check' and j->'asks'->0->>'ask' = 'other') || '; ';
  j := public.agent_lockedon_settle(rid, '{"other":"skip"}');
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBX2', 'said_at', now() - interval '7 minutes', 'status', 'Rb prospect', 'address', '9053 Rbmap Street, Rbvale', 'name', 'Wyn Rbmapthird', 'email', 'rb-pm-wyn@example.com', 'phone', '021 000 0090'));
  out := out || 'and is not asked again: ' || (j->>'is' = 'here') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBX2', 'said_at', now() - interval '6 minutes', 'status', 'Rb prospect', 'name', 'Una Rbmapfirst', 'email', 'rb-pm-una@example.com', 'phone', '021 000 0091'));
  out := out || 'a message with no address is still that home''s: ' || (j->>'is' = 'here' and (select property_id from public.lockedon_records where id = rid) = p5) || '; ';

  -- ── do not contact ──
  out := out || 'anything written there is a mark but a plain no: ' || ((select bool_and(public.lockedon_marked(jsonb_build_object('d', v), 'd')) from unnest(array['Yes - do not contact', 'Do not call', 'Unsubscribed', 'opt-out', '12/03/2026', 'Y', '1', 'TRUE', '✓']) v)
    and not (select bool_or(public.lockedon_marked(jsonb_build_object('d', v), 'd')) from unnest(array['', ' ', '-', 'No', 'n', 'FALSE', '0', 'no.']) v) and public.lockedon_marked('{"d":true}', 'd') and not public.lockedon_marked('{"d":false}', 'd') and not public.lockedon_marked('{"d":null}', 'd') and not public.lockedon_marked('{}', 'd')) || '; ';
  -- people of his own, each to be marked another way; and a lead with someone on it
  for n in 1..7 loop
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Mark' || n || ' Rbmapmark' || n, 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-mark' || n || '@example.com', 'rb');
  end loop;
  l1 := (public.agent_lead_create('{"kind":"seller","address":"9060 Rbmap Street, Rbvale","name":"Own Rbmapown","email":"rb-pm-own@example.com"}')->>'id')::uuid;
  j := public.lockedon_feed(sec, '{"type":"property","id":"RBD1","status":"Rb prospect","address":"9060 Rbmap Street, Rbvale","name":"Mark1 Rbmapmark1","email":"rb-pm-mark1@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '5 minutes'));
  out := out || '(e) someone certain is marked at once, though the row waits: ' || (j->>'is' = 'check' and (select status from public.crm_contacts where display_name = 'Mark1 Rbmapmark1') = 'do_not_contact') || '; ';
  select id into rid from public.lockedon_records where kind = 'property' and lockedon_id = 'RBD1';
  j := public.agent_lockedon_settle(rid, '{"other":"skip"}');
  j := public.lockedon_feed(sec, '{"type":"property","id":"RBD1","status":"Rb prospect","address":"9060 Rbmap Street, Rbvale","name":"Mark2 Rbmapmark2","email":"rb-pm-mark2@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '4 minutes'));
  out := out || '(a) after Keep just yours, a later mark is still carried, and nobody joins the lead: ' || (j->>'is' = 'here' and (select status from public.crm_contacts where display_name = 'Mark2 Rbmapmark2') = 'do_not_contact' and (select count(*) from public.lead_people where lead_id = l1) = 1) || '; ';
  j := public.lockedon_feed(sec, '{"type":"inspection","id":"RBD2","on":"2026-12-01","address":"Somewhere Rbmap","name":"Mark3 Rbmapmark3","email":"rb-pm-mark3@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
  out := out || '(b) a visit whose home is not placed carries it: ' || (j->>'is' = 'check' and (select status from public.crm_contacts where display_name = 'Mark3 Rbmapmark3') = 'do_not_contact') || '; ';
  j := public.lockedon_feed(sec, '{"type":"inspection","id":"RBD3","on":"2026-12-01","address":"9010 Rbmap Street, Rbvale","name":"Mark4 Rbmapmark4","email":"rb-pm-mark4@example.com"}'::jsonb || jsonb_build_object('said_at', now()));
  j := public.lockedon_feed(sec, '{"type":"inspection","id":"RBD3","on":"2026-12-01","address":"9010 Rbmap Street, Rbvale","name":"Mark4 Rbmapmark4","email":"rb-pm-mark4@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
  out := out || '(c) the same visit sent again, marked now, carries it: ' || ((select status from public.crm_contacts where display_name = 'Mark4 Rbmapmark4') = 'do_not_contact') || '; ';
  req := jsonb_build_object('said_at', now() - interval '3 minutes', 'words', words, 'rows', '[{"n":1,"id":"RBD4","status":"Rb gone","address":"9061 Rbmap Street, Rbvale","name":"Other Rbmapnotfive","email":"rb-pm-mark5@example.com","dnc":"Unsubscribed"},
    {"n":2,"id":"RBD5","status":"Sold","address":"9062 Rbmap Street, Rbvale","name":"Mark6 Rbmapmark6","email":"rb-pm-mark6@example.com","dnc":"3/02/2026"},
    {"n":3,"id":"RBD6","status":"Sold","address":"9063 Rbmap Street, Rbvale","name":"Nobody Rbmaphere","email":"rb-pm-nobody@example.com","dnc":"Do not call","client_id":"RBDC6"},
    {"n":4,"id":"RBD7","status":"Sold","address":"9064 Rbmap Street, Rbvale","name":"Mark7 Rbmapmark7","email":"rb-pm-mark7@example.com","dnc":"No"}]'::jsonb);
  j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark'));
  out := out || 'the check list counts the marks, and what became of them: ' || (j->'marks' = '{"found":3,"carried":1,"waits":0,"asks":1,"kept":1,"none":0}'::jsonb and j->'counts'->>'out' = '4' and j2->'marks' = j->'marks') || '; ';
  out := out || 'a mark on a home left out is carried, and a plain No is none: ' || ((select status from public.crm_contacts where display_name = 'Mark6 Rbmapmark6') = 'do_not_contact' and (select status from public.crm_contacts where display_name = 'Mark7 Rbmapmark7') = 'active') || '; ';
  select id into rid from public.lockedon_records where state = 'check' and kind = 'client' and fields->>'email' = 'rb-pm-mark5@example.com';
  out := out || '(d) a marked person he must be asked about waits in To check, though the home is left out: ' || (rid is not null and (select reason like 'LockedOn says do not contact.%' and fields->>'dnc' = 'true' from public.lockedon_records where id = rid) and (select status from public.crm_contacts where display_name = 'Mark5 Rbmapmark5') = 'active') || '; ';
  j := public.agent_lockedon_check(req); out := out || 'the same file asks nothing twice: ' || (j->'marks'->>'found' = '3' and (select count(*) from public.lockedon_records where fields->>'email' = 'rb-pm-mark5@example.com') = 1) || '; ';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('person', (select id from public.crm_contacts where display_name = 'Mark5 Rbmapmark5')));
  out := out || 'answered, it is carried, and no name or email is left: ' || ((select status from public.crm_contacts where display_name = 'Mark5 Rbmapmark5') = 'do_not_contact' and (select fields = '{"dnc":true}'::jsonb from public.lockedon_records where id = rid)) || '; ';
  -- (f) not in the portal: only the flag, against their LockedOn id, never lifted, and read the day they come in
  j := public.lockedon_feed(sec, '{"type":"client","id":"RBDC1","name":"Zed Rbmaplater","email":"rb-pm-zed@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '3 minutes'));
  j2 := public.lockedon_feed(sec, '{"type":"client","id":"RBDC1","name":"Zed Rbmaplater","email":"rb-pm-zed@example.com","dnc":false}'::jsonb || jsonb_build_object('said_at', now() - interval '2 minutes'));
  out := out || '(f) a client not in the portal leaves only the flag, and a later message does not lift it: ' || (j->>'is' = 'out' and (select state = 'out' and fields = '{"dnc":true}'::jsonb from public.lockedon_records where kind = 'client' and lockedon_id = 'RBDC1') and (select fields = '{"dnc":true}'::jsonb from public.lockedon_records where kind = 'client' and lockedon_id = 'RBDC6')) || '; ';
  j := public.lockedon_feed(sec, '{"type":"property","id":"RBD8","status":"Rb prospect","address":"9065 Rbmap Street, Rbvale","name":"Zed Rbmaplater","email":"rb-pm-zed@example.com","client_id":"RBDC1"}'::jsonb || jsonb_build_object('said_at', now()));
  out := out || 'made later from an unmarked row, they are do not contact: ' || (j->>'is' = 'new' and (select status || marketing_consent from public.crm_contacts where display_name = 'Zed Rbmaplater') = 'do_not_contactopted_out' and not exists (select 1 from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where c.display_name = 'Zed Rbmaplater' and m.opted_out_at is null)) || '; ';
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Nobody Rbmaphere', 'rb', 'unknown', 'contact') returning id into c1;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-nobody@example.com', 'rb');
  j := public.lockedon_feed(sec, '{"type":"client","id":"RBDC6","name":"Nobody Rbmaphere","email":"rb-pm-nobody@example.com","phone":"021 000 0092"}'::jsonb || jsonb_build_object('said_at', now()));
  out := out || 'put in by hand and then matched, they are too, with the number it filled opted out: ' || (j->>'is' = 'here' and (select status from public.crm_contacts where id = c1) = 'do_not_contact' and (select count(*) = 2 and bool_and(opted_out_at is not null) from public.crm_contact_methods where contact_id = c1)) || '; ';

  -- ── Someone new, with an email someone else has ──
  j := public.lockedon_feed(sec, '{"type":"property","id":"RBN1","status":"Rb prospect","address":"9066 Rbmap Street, Rbvale","name":"Fresh Rbmapfresh","email":"rb-pm-mark7@example.com","phone":"021 000 0093"}'::jsonb || jsonb_build_object('said_at', now()));
  select id into rid from public.lockedon_records where kind = 'property' and lockedon_id = 'RBN1';
  j := public.agent_lockedon_settle(rid, '{"person":"new"}');
  out := out || 'someone new never takes another''s email, and it says whose: ' || (j->>'is' = 'new' and j->>'why' = 'The email is Mark7 Rbmapmark7''s here, so it was left off' and (select count(*) from public.crm_contact_methods where value_norm = 'rb-pm-mark7@example.com') = 1
    and (select count(*) from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where c.display_name = 'Fresh Rbmapfresh') = 1) || '; ';

  -- ── two imports, each undone by itself ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Twice Rbmaptwice', 'rb', 'unknown', 'contact') returning id into c2;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c2, 'email', 'rb-pm-twice@example.com', 'rb');
  req := jsonb_build_object('said_at', now() - interval '2 minutes', 'words', words, 'rows', '[{"n":1,"id":"RBU1","status":"Rb prospect","address":"9070 Rbmap Street, Rbvale","name":"Twice Rbmaptwice","email":"rb-pm-twice@example.com","phone":"021 000 0094"}]'::jsonb);
  j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark')); run_ := (j2->>'run')::uuid;
  j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark'));
  out := out || 'the same file again leaves nothing to undo: ' || (not exists (select 1 from public.lockedon_runs where id = (j2->>'run')::uuid)) || '; ';
  select id into rid from public.crm_contact_methods where contact_id = c2 and value_norm = '0210000094';
  foreach t in array array['{"edit":{"id":"%s","value":"021 000 0095"}}', '{"edit":{"id":"%s","value":"021 000 0094","label":"Work"}}', '{"opt_out":{"id":"%s","on":true}}', '{"id":"%s","given_now":true}'] loop
    begin
      perform public.agent_contact_method(c2, format(t, rid)::jsonb);
      begin perform public.agent_lockedon_undo(run_); out := out || 'AN IMPORT WAS UNDONE OVER HIS OWN CHANGE; '; exception when others then
        out := out || 'a number he has changed since holds the import: ' || (sqlerrm = 'What this import filled on Twice Rbmaptwice has been changed since, so this import stays' and exists (select 1 from public.crm_contact_methods where id = rid)) || '; '; end;
      raise exception using errcode = 'LO002', message = 'put back';
    exception when sqlstate 'LO002' then null; end;
  end loop;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c2, 'mobile', '021 000 0096', 'rb') returning id into rid2;
  begin perform public.contact_method_main(c2, rid2); perform public.agent_lockedon_undo(run_); out := out || 'AN IMPORT WAS UNDONE THOUGH HE HAD MADE ANOTHER NUMBER THE MAIN ONE; '; exception when others then out := out || 'one that is no longer the main one holds it too: ' || (sqlerrm like 'What this import filled%') || '; '; end;
  delete from public.crm_contact_methods where id = rid2;
  j := public.agent_lockedon_undo(run_);
  out := out || 'as the import left it, it comes off: ' || (j->>'leads' = '1' and (select count(*) from public.crm_contact_methods where contact_id = c2) = 1) || '; ';
  begin perform public.agent_lockedon_undo(run_); out := out || 'UNDONE TWICE; '; exception when others then null; end;

  -- ── the second review: a mark outlives every Undo, held by whatever it came with ──
  -- (rows brought in as the page does it: the check list, then its mark. In pg_temp, so it goes with everything else)
  execute $f$create function pg_temp.rb_in(p_rows jsonb, p_words jsonb default '{"rb prospect":"lead","rb gone":"out"}') returns jsonb language plpgsql as $g$
    declare q jsonb := jsonb_build_object('said_at', now(), 'words', p_words, 'rows', p_rows); j jsonb;
    begin j := public.agent_lockedon_check(q); return public.agent_lockedon_import(q || jsonb_build_object('mark', j->>'mark')); end $g$$f$;
  -- who a row makes now: their name and whether they are marked
  execute $f$create function pg_temp.rb_who(p_row jsonb) returns text language plpgsql as $g$
    declare s text;
    begin perform pg_temp.rb_in(jsonb_build_array(p_row || '{"n":1,"status":"Rb prospect"}'::jsonb)); select c.status || ' ' || c.marketing_consent into s from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.place = p_row->>'address'; return coalesce(s, 'nobody'); end $g$$f$;
  begin   -- a marked row still waiting when its import is undone, with an email and a number and no LockedOn number
    j := pg_temp.rb_in('[{"n":1,"id":"RBS1","status":"Rb not a word yet","address":"9101 Rbmap Street, Rbvale","name":"Ada Rbsone","email":"rb-pm-ada@example.com","phone":"021 000 0101","dnc":"Yes"},{"n":2,"id":"RBS1b","status":"Rb gone","address":"9102 Rbmap Street, Rbvale","name":"Abe Rbsone","phone":"021 000 0102","dnc":"Yes"}]'::jsonb);
    out := out || 'a marked row waits, and a marked person left out is held: ' || (j->'marks' = '{"found":2,"carried":0,"waits":1,"asks":0,"kept":1,"none":0}'::jsonb) || '; ';
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. a marked row still waiting is taken out, and the mark is held by its email: ' || (not exists (select 1 from public.lockedon_records where lockedon_id = 'RBS1') and pg_temp.rb_who('{"id":"RBS1c","address":"9103 Rbmap Street, Rbvale","name":"Ada Rbsone","email":"RB-PM-Ada@example.com"}') = 'do_not_contact opted_out') || '; ';
    out := out || '1. and one with a number alone, by the number: ' || (pg_temp.rb_who('{"id":"RBS1d","address":"9104 Rbmap Street, Rbvale","name":"Abe Rbsone","phone":"+64 21 000 0102"}') = 'do_not_contact opted_out') || '; ';
  exception when others then out := out || 'A MARKED ROW TAKEN OUT WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- one from the feed, waiting, that an import then touches
    perform public.lockedon_feed(sec, '{"type":"property","id":"RBS2","status":"Rb not a word yet","address":"9105 Rbmap Street, Rbvale","name":"Bea Rbstwo","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '1 hour'));
    j := pg_temp.rb_in('[{"n":1,"id":"RBS2","status":"Rb another word","address":"9105 Rbmap Street, Rbvale","name":"Bea Rbstwo","email":"rb-pm-bea@example.com","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. a row that was waiting still waits after the Undo, with its question, name and mark: ' || (select state = 'check' and fields->>'dnc' = 'true' and fields->>'name' = 'Bea Rbstwo' and jsonb_array_length(asks) > 0 from public.lockedon_records where lockedon_id = 'RBS2') || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBS2","status":"Rb prospect","address":"9105 Rbmap Street, Rbvale","name":"Bea Rbstwo","email":"rb-pm-bea@example.com","dnc":"Yes"}]'::jsonb);
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'AN IMPORT THAT ANSWERED A QUESTION WAS UNDONE; ';
    exception when others then out := out || '1. an import that answered it is not undone, and says why: ' || (sqlerrm = 'This import answered a question that was waiting for you at 9105 Rbmap Street, Rbvale, so it stays') || '; '; end;
  exception when others then out := out || 'A WAITING ROW WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- one import makes them, the next gives them their LockedOn number and the mark
    j := pg_temp.rb_in('[{"n":1,"id":"RBS3","status":"Rb prospect","address":"9106 Rbmap Street, Rbvale","name":"Cal Rbsthree","email":"rb-pm-cal@example.com"}]'::jsonb);
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBS3b","status":"Rb prospect","address":"9107 Rbmap Street, Rbvale","name":"Cal Rbsthree","email":"rb-pm-cal@example.com","phone":"021 000 0103","client_id":"RBSC3","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_undo((j2->>'run')::uuid); perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. both undone, nobody is left, and the mark is held by the LockedOn number: ' || (not exists (select 1 from public.crm_contacts where display_name = 'Cal Rbsthree') and pg_temp.rb_who('{"id":"RBS3c","address":"9108 Rbmap Street, Rbvale","name":"Cal Rbsagain","client_id":"RBSC3"}') = 'do_not_contact opted_out') || '; ';
    out := out || '1. by the email: ' || (pg_temp.rb_who('{"id":"RBS3d","address":"9109 Rbmap Street, Rbvale","name":"Cal Rbsthree","email":"rb-pm-cal@example.com"}') = 'do_not_contact opted_out')
      || '; 1. and by the number the second one filled: ' || (pg_temp.rb_who('{"id":"RBS3e","address":"9110 Rbmap Street, Rbvale","name":"Cass Rbsthree","phone":"021 000 0103"}') = 'do_not_contact opted_out') || '; ';
  exception when others then out := out || 'TWO UNDONE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- a name and nothing else
    j := pg_temp.rb_in('[{"n":1,"id":"RBS4","status":"Rb prospect","address":"9111 Rbmap Street, Rbvale","name":"Dot Rbsfour","dnc":"Yes"}]'::jsonb);
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'A MARK WITH ONLY A NAME WAS LOST; ';
    exception when others then out := out || '1. a mark that came with a name alone holds the import, and it says so: ' || (sqlerrm = 'Dot Rbsfour is marked do not contact, and LockedOn gave only their name. Taking this import out would lose the mark, so it stays' and exists (select 1 from public.leads where place = '9111 Rbmap Street, Rbvale')) || '; '; end;
  exception when others then out := out || 'A NAME ALONE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- the runs themselves
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-dee@example.com', 'rb');
    update public.crm_contacts set lockedon_client_id = 'RBSC5' where id = c1;
    j := pg_temp.rb_in('[{"n":1,"id":"RBS5","status":"Rb prospect","address":"9112 Rbmap Street, Rbvale","name":"Dee Rbsfive","email":"rb-pm-dee@example.com","phone":"021 000 0105","client_id":"RBSC5"},{"n":2,"id":"RBS5b","status":"Rb prospect","address":"9113 Rbmap Street, Rbvale","name":"Eli Rbsfive","email":"rb-pm-dee@example.com"}]'::jsonb);
    out := out || 'their name and number are filled: ' || ((select display_name from public.crm_contacts where id = c1) = 'Dee Rbsfive') || '; ';
    out := out || '1. no import holds a name, an email, a number or an address: ' || (not exists (select 1 from public.lockedon_runs r where r.made::text ~* 'rbs[a-z]|rbmap|rb-pm|@|000 ?01|00001')) || '; ';
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || 'and they come off again: ' || ((select display_name = '' from public.crm_contacts where id = c1) and (select count(*) from public.crm_contact_methods where contact_id = c1) = 1) || '; ';
  exception when others then out := out || 'WHAT A RUN HOLDS WENT WRONG (' || sqlerrm || '); '; end;

  -- ── undone out of order ──
  begin
    req := '[{"n":1,"id":"RBS6","status":"Rb prospect","address":"9114 Rbmap Street, Rbvale","name":"Fay Rbssix","email":"rb-pm-fay@example.com"}]'::jsonb;
    j := pg_temp.rb_in(req); j2 := pg_temp.rb_in(jsonb_set(req, '{0,phone}', '"021 000 0106"'));
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'THE OLDER ONE WAS UNDONE FIRST; ';
    exception when others then out := out || '3. the older import is refused while a later one names the same row: ' || (sqlerrm = 'A later import has 9114 Rbmap Street, Rbvale in it too. Undo that one first') || '; '; end;
    j3 := public.agent_lockedon_check(jsonb_build_object('said_at', now(), 'words', '{"rb prospect":"lead"}'::jsonb, 'rows', jsonb_set(req, '{0,phone}', '"021 000 0106"')));
    out := out || '3. and the file is never answered "Nothing new" for a home that is not there: ' || (exists (select 1 from public.leads where place = '9114 Rbmap Street, Rbvale') or j3->'rows'->0->>'is' = 'new') || '; ';
    perform public.agent_lockedon_undo((j2->>'run')::uuid); perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '3. newest first, both come out, and LockedOn''s row with them: ' || (not exists (select 1 from public.leads where place = '9114 Rbmap Street, Rbvale') and not exists (select 1 from public.lockedon_records where lockedon_id = 'RBS6')) || '; ';
    j := pg_temp.rb_in(req);
    out := out || '3. and the file brings it in again: ' || (j->'counts'->>'new' = '1') || '; ';
    -- the same home under another of LockedOn's numbers, in a later import
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBS6b","status":"Rb prospect","address":"9114 Rbmap Street, Rbvale","name":"Fay Rbssix","email":"rb-pm-fay@example.com"}]'::jsonb);
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'UNDONE UNDER A LATER IMPORT; '; exception when others then out := out || '3. the same home under another number holds it too: ' || (sqlerrm like 'A later import has%Undo that one first') || '; '; end;
    -- a row left pointing at nothing, however it came about
    update public.lockedon_records set property_id = null, lead_id = null where lockedon_id = 'RBS6b';
    j3 := public.agent_lockedon_check('{"words":{"rb prospect":"lead"},"rows":[{"n":1,"id":"RBS6b","status":"Rb prospect","address":"9114 Rbmap Street, Rbvale","name":"Fay Rbssix","email":"rb-pm-fay@example.com"}]}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '3. one whose home and lead are gone is read afresh, not "Nothing new": ' || (j3->'rows'->0->>'is' = 'here' and not coalesce((j3->'rows'->0->>'same')::boolean, false)) || '; ';
  exception when others then out := out || 'OUT OF ORDER WENT WRONG (' || sqlerrm || '); '; end;

  -- ── a marked couple, and someone he archived ──
  begin
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Gil Rbsseven', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Hui Rbsseven', 'rb', 'unknown', 'contact') returning id into c2;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Ira Rbsother', 'rb', 'unknown', 'contact') returning id into c3;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-gil@example.com', 'rb'), (c3, 'mobile', '021 000 0107', 'rb');
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC7","name":"Gil and Hui Rbsseven","email":"rb-pm-gil@example.com","phone":"021 000 0107","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q join public.lockedon_records r on r.id::text = q->>'id' where r.lockedon_id = 'RBSC7';
    out := out || '5. a marked couple is asked about with both of them to pick, and whoever has the number: ' || (coalesce(jsonb_array_length(j2->'asks'->0->'options'), 0) = 3 and (select array_agg((o->>'id')::uuid order by o->>'label') = array[c1, c2] from jsonb_array_elements(j2->'asks'->0->'options') o where (o->>'likely')::boolean)) || '; ';
    j := public.agent_lockedon_settle((j2->>'id')::uuid, jsonb_build_object('mark', jsonb_build_array(c1, c2)));
    out := out || '5. both are marked in one go, and nobody else: ' || ((select count(*) from public.crm_contacts where id in (c1, c2) and status = 'do_not_contact' and marketing_consent = 'opted_out') = 2 and (select status from public.crm_contacts where id = c3) = 'active' and (select fields = '{"dnc":true}'::jsonb and state = 'matched' from public.lockedon_records where lockedon_id = 'RBSC7')) || '; ';
  exception when others then out := out || 'A MARKED COUPLE WENT WRONG (' || sqlerrm || '); '; end;
  begin
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Jan Rbseight', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-jan@example.com', 'rb');
    update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = 'rb' where id = c1;
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC8b","name":"Jan Rbseight","email":"rb-pm-jan@example.com"}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || 'someone he archived is not asked about without a mark: ' || (j->>'is' = 'out') || '; ';
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC8","name":"Jan Rbseight","email":"rb-pm-jan@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q join public.lockedon_records r on r.id::text = q->>'id' where r.lockedon_id = 'RBSC8';
    out := out || '5. marked, they are offered, said to be archived: ' || coalesce(j2->'asks'->0->'options' = jsonb_build_array(jsonb_build_object('id', c1, 'label', 'Jan Rbseight (archived)', 'likely', true)), false) || '; ';
    j := public.agent_lockedon_settle((j2->>'id')::uuid, jsonb_build_object('mark', jsonb_build_array(c1)));
    out := out || '5. and stay archived, and marked: ' || ((select status || marketing_consent from public.crm_contacts where id = c1 and archived_at is not null) = 'do_not_contactopted_out') || '; ';
    perform public.agent_person_restore(c1);
    out := out || '5. brought back, they are still marked: ' || ((select status from public.crm_contacts where id = c1 and archived_at is null) = 'do_not_contact') || '; ';
    -- the same on a home's row: the mark goes on both, one is the lead's person, and nothing is asked again
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Kay Rbsnine', 'rb', 'unknown', 'contact') returning id into c2;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Len Rbsnine', 'rb', 'unknown', 'contact') returning id into c3;
    j := pg_temp.rb_in('[{"n":1,"id":"RBS9","status":"Rb prospect","address":"9115 Rbmap Street, Rbvale","name":"Kay & Len Rbsnine","email":"rb-pm-kay@example.com","dnc":"Yes"}]'::jsonb);
    select id into rid from public.lockedon_records where lockedon_id = 'RBS9';
    j := public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c2, c3)));
    out := out || '5. on a home''s row the lead is made with one of them, and both are marked: ' || (j->>'is' = 'new' and (select contact_id in (c2, c3) from public.leads where place = '9115 Rbmap Street, Rbvale') and (select count(*) from public.crm_contacts where id in (c2, c3) and status = 'do_not_contact') = 2) || '; ';
    begin perform public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c2))); out := out || 'MARKED FROM A SETTLED ROW; '; exception when others then null; end;
  exception when others then out := out || 'SOMEONE ARCHIVED WENT WRONG (' || sqlerrm || '); '; end;

  -- ── an older message, marked, about someone matched since ──
  begin
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Mia Rbsten', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-mia@example.com', 'rb');
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC10","name":"M Rbsmarried","email":"rb-pm-mia@example.com"}'::jsonb || jsonb_build_object('said_at', now() - interval '1 minute'));
    select id into rid from public.lockedon_records where lockedon_id = 'RBSC10';
    perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c1));
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC10","name":"M Rbsmarried","email":"rb-pm-mia@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '1 day'));
    out := out || '6. an older marked message is carried to the one matched since: ' || (j->>'old' = 'true' and (select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
    -- 10: lifted by Tim, it comes back with LockedOn's next message, and the notes say so
    update public.crm_contacts set status = 'active', marketing_consent = 'opted_in' where id = c1;
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC10","name":"M Rbsmarried","email":"rb-pm-mia@example.com","phone":"021 000 0110"}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '10. one he lifted himself is put back by the next message: ' || ((select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
  exception when others then out := out || 'AN OLDER MESSAGE WENT WRONG (' || sqlerrm || '); '; end;

  -- ── what is kept of people who are not here ──
  begin
    j := pg_temp.rb_in('[{"n":1,"status":"Rb gone","address":"9116 Rbmap Street, Rbvale","name":"Ned Rbsnothere","email":"rb-pm-ned@example.com","phone":"021 000 0111"},{"n":2,"status":"Rb gone","address":"","name":"Oli Rbsnothere","email":"rb-pm-oli@example.com"}]'::jsonb);
    j2 := public.lockedon_feed(sec, '{"type":"client","id":"RBSC11","name":"Pat Rbsnothere","email":"rb-pm-pat@example.com"}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '7. no address is in any row''s number: ' || (not exists (select 1 from public.lockedon_records where lockedon_id ~* 'rbmap|rbvale|street')) || '; ';
    out := out || '7. someone not here leaves no digest, and a left-out home none of them: ' || ((select digest = '' from public.lockedon_records where lockedon_id = 'RBSC11') and (select r.digest !~ ':' and r.fields = '{}'::jsonb from public.lockedon_records r where r.lockedon_id like 'key:%' and r.state = 'out' order by r.created_at desc, r.updated_at desc limit 1)
      and (select count(*) from public.lockedon_records where lockedon_id like 'key:%') = 1) || '; ';
    j := pg_temp.rb_in('[{"n":1,"status":"Rb gone","address":"9116 Rbmap St, Rbvale","name":"Ned Rbsnothere","email":"rb-pm-ned@example.com","phone":"021 000 0111"}]'::jsonb);
    out := out || '7. and the same home is still known again: ' || ((select count(*) from public.lockedon_records where lockedon_id like 'key:%') = 1) || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBS12","status":"Rb gone","address":"9116 Rbmap Street, Rbvale"}]'::jsonb);
    out := out || '7. a row LockedOn''s number was given to later is still found by it: ' || (j->'counts'->>'out' = '1' and exists (select 1 from public.lockedon_records where lockedon_id = 'RBS12') and not exists (select 1 from public.lockedon_records where lockedon_id like 'key:%')) || '; ';
    out := out || '9. every import that can be undone is listed, however many: ' || (jsonb_array_length(public.agent_lockedon()->'runs') = (select count(*) from public.lockedon_runs where undone_at is null) and (select count(*) from public.lockedon_runs where undone_at is null) > 6) || '; ';
  exception when others then out := out || 'PEOPLE NOT HERE WENT WRONG (' || sqlerrm || '); '; end;

  -- ── the third review: no waiting mark is lost, and the same person elsewhere is not an ordinary lead ──
  begin   -- 1. two imports: someone at a home, then a marked person at it, and the second undone
    j := pg_temp.rb_in('[{"n":1,"id":"RBT1","status":"Rb prospect","address":"9301 Rbmap Street, Rbvale","name":"Ann Rbtone","email":"rb-pm-ann@example.com"}]'::jsonb);
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBT1","status":"Rb prospect","address":"9301 Rbmap Street, Rbvale","name":"Bob Rbttwo","email":"rb-pm-bob@example.com","phone":"021 000 0301","client_id":"RBTC1","dnc":"Yes"}]'::jsonb);
    out := out || '1. a marked person waits in the row of someone else''s home: ' || (j2->'marks'->>'waits' = '1') || '; ';
    perform public.agent_lockedon_undo((j2->>'run')::uuid);
    out := out || '1. undone, the row is as it was, and the mark is held by the LockedOn number: ' || ((select state = 'added' and fields = '{}'::jsonb from public.lockedon_records where lockedon_id = 'RBT1') and pg_temp.rb_who('{"id":"RBT1b","address":"9302 Rbmap Street, Rbvale","name":"Rob Rbttwo","client_id":"RBTC1"}') = 'do_not_contact opted_out') || '; ';
    out := out || '1. and by the email and the number: ' || (pg_temp.rb_who('{"id":"RBT1c","address":"9303 Rbmap Street, Rbvale","name":"Bobby Rbttwo","email":"rb-pm-bob@example.com"}') = 'do_not_contact opted_out' and pg_temp.rb_who('{"id":"RBT1d","address":"9304 Rbmap Street, Rbvale","name":"Bert Rbttwo","phone":"021 000 0301"}') = 'do_not_contact opted_out') || '; ';
    -- one file, two rows for one home, the second marked
    j := pg_temp.rb_in('[{"n":1,"id":"RBT2","status":"Rb prospect","address":"9305 Rbmap Street, Rbvale","name":"Cat Rbtthree","email":"rb-pm-cat@example.com"},{"n":2,"id":"RBT2","status":"Rb prospect","address":"9305 Rbmap Street, Rbvale","name":"Dan Rbtfour","email":"rb-pm-dan@example.com","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. two rows for one home in one file, the second marked: undone, all gone but the mark: ' || (not exists (select 1 from public.lockedon_records where lockedon_id = 'RBT2') and not exists (select 1 from public.leads where place = '9305 Rbmap Street, Rbvale') and pg_temp.rb_who('{"id":"RBT2b","address":"9306 Rbmap Street, Rbvale","name":"Dan Rbtfour","email":"rb-pm-dan@example.com"}') = 'do_not_contact opted_out') || '; ';
  exception when others then out := out || 'UNDO WITH A MARK WAITING WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 2. while a marked row waits, the same person on another row
    j := pg_temp.rb_in('[{"n":1,"id":"RBT3","status":"Rb prospect","address":"9307 Rbmap Street","name":"Eve Rbtfive","email":"rb-pm-eve@example.com","phone":"021 000 0302","client_id":"RBTC3","dnc":"Yes"}]'::jsonb);
    out := out || '2. a marked row waits for its address: ' || (j->'marks'->>'waits' = '1') || '; ';
    out := out || '2. the same person elsewhere is marked, by the LockedOn number, the email and the number: ' || (pg_temp.rb_who('{"id":"RBT3b","address":"9308 Rbmap Street, Rbvale","name":"Eva Rbtother","client_id":"RBTC3"}') = 'do_not_contact opted_out' and pg_temp.rb_who('{"id":"RBT3c","address":"9309 Rbmap Street, Rbvale","name":"Eve Rbtfive","email":"rb-pm-eve@example.com"}') = 'do_not_contact opted_out'
      and pg_temp.rb_who('{"id":"RBT3d","address":"9310 Rbmap Street, Rbvale","name":"Evie Rbtodd","phone":"021 000 0302"}') = 'do_not_contact opted_out') || '; ';
    -- someone here who has the email, under another name, is who he is being asked about: only he can say
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Fred Rbtsix', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-shared@example.com', 'rb');
    j := pg_temp.rb_in('[{"n":1,"id":"RBT4","status":"Rb prospect","address":"9311 Rbmap Street, Rbvale","name":"Gwen Rbtseven","email":"rb-pm-shared@example.com","dnc":"Yes"},{"n":2,"id":"RBT4b","status":"Rb prospect","address":"9312 Rbmap Street, Rbvale","name":"Fred Rbtsix","email":"rb-pm-shared@example.com"}]'::jsonb);
    out := out || '2. but nobody here is marked while he is still being asked whether it is them: ' || ((select status from public.crm_contacts where id = c1) = 'active' and (select state from public.lockedon_records where lockedon_id = 'RBT4') = 'check') || '; ';
    -- 8. he leaves her out; she comes again with less than before
    select id into rid from public.lockedon_records where lockedon_id = 'RBT4'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    select id into rid from public.lockedon_records where state = 'check' and fields->>'name' = 'Gwen Rbtseven'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    out := out || '8. a mark he left out keeps no name or email: ' || (not exists (select 1 from public.lockedon_records where fields::text ~* 'gwen|rb-pm-shared')) || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBT5","status":"Rb prospect","address":"9313 Rbmap Street, Rbvale","name":"Gwen Rbtseven","email":"rb-pm-shared@example.com","phone":"021 000 0303"}]'::jsonb);
    select id into rid from public.lockedon_records where lockedon_id = 'RBT5'; j := public.agent_lockedon_settle(rid, '{"person":"new"}');
    out := out || '8. and is still read: sent again with no mark, she is marked: ' || (j->>'is' = 'new' and (select c.status from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.place = '9313 Rbmap Street, Rbvale') = 'do_not_contact' and (select status from public.crm_contacts where id = c1) = 'active') || '; ';
  exception when others then out := out || 'A WAITING MARK ELSEWHERE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. a waiting mark with nothing but a name
    j := pg_temp.rb_in('[{"n":1,"id":"RBT6","status":"Rb odd word","address":"9314 Rbmap Street, Rbvale","name":"Hal Rbteight","dnc":"Yes"},{"n":2,"id":"RBT7","status":"Rb odd word","address":"9315 Rbmap Street, Rbvale","name":"Ivy Rbtnine","dnc":"Yes"},{"n":3,"id":"RBT8","status":"Rb odd word","address":"9316 Rbmap Street, Rbvale","name":"Jim Rbtten","dnc":"Yes"},{"n":4,"id":"RBT9","status":"Rb odd word","address":"9317 Rbmap Street, Rbvale","name":"Kim Rbteleven","dnc":"Yes"},{"n":5,"id":"RBT10","status":"Rb odd word","address":"9318 Rbmap Street, Rbvale","name":"Lyn Rbttwelve","dnc":"Yes"}]'::jsonb);
    out := out || '3. he is told before he taps that such a mark goes with his answer: ' || ((select count(*) from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'name' ~ 'Rbt(eight|nine|ten|eleven|twelve)$' and (q->>'alone')::boolean) = 5) || '; ';
    perform public.lockedon_feed(sec, '{"type":"property","id":"RBT6","status":"Rb odd word","address":"9314 Rbmap Street, Rbvale","name":"Moe Rbtother"}'::jsonb || jsonb_build_object('said_at', now()));
    perform public.lockedon_feed(sec, '{"type":"property","id":"RBT7","deleted":true}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '3. LockedOn names someone else there, or deletes it: the mark is its own question: ' || ((select count(*) from public.lockedon_records where kind = 'client' and state = 'check' and fields in ('{"dnc": true, "name": "Hal Rbteight"}'::jsonb, '{"dnc": true, "name": "Ivy Rbtnine"}'::jsonb)) = 2 and not coalesce((select fields->>'dnc' = 'true' from public.lockedon_records where lockedon_id = 'RBT6'), false)) || '; ';
    select id into rid from public.lockedon_records where lockedon_id = 'RBT8'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    out := out || '3. his own answer without having been told: kept as its own question too: ' || (exists (select 1 from public.lockedon_records where kind = 'client' and state = 'check' and fields->>'name' = 'Jim Rbtten')) || '; ';
    select id into rid from public.lockedon_records where lockedon_id = 'RBT9'; perform public.agent_lockedon_settle(rid, '{"out":true,"gone":true}');
    select id into rid from public.lockedon_records where lockedon_id = 'RBT10'; perform public.agent_lockedon_settle(rid, '{"stage":"lead","person":"none","gone":true}');
    out := out || '3. told, it goes with his answer, and no name is kept: ' || (not exists (select 1 from public.lockedon_records where fields::text ~ 'Kim Rbteleven|Lyn Rbttwelve')) || '; ';
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Hal Rbteight', 'rb', 'unknown', 'contact') returning id into c1;
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'client' and q->'fields'->>'name' = 'Hal Rbteight';
    out := out || '3. someone of that name put in since is there to pick: ' || coalesce(j2->'asks'->0->'options'->0->>'id' = c1::text, false) || '; ';
    perform public.agent_lockedon_settle((j2->>'id')::uuid, jsonb_build_object('mark', jsonb_build_array(c1)));
    out := out || '3. and takes the mark: ' || ((select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
  exception when others then out := out || 'A WAITING NAME ALONE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 4. "Same person" with LockedOn's mark on the newer record
    j := public.agent_lead_create('{"kind":"seller","address":"9320 Rbmap Street, Rbvale","name":"Ned Rbtjoin","phone":"021 000 0304"}'::jsonb); c1 := (select contact_id from public.leads where id = (j->>'id')::uuid);
    j := public.agent_lead_create('{"kind":"seller","address":"9321 Rbmap Street, Rbvale","name":"Ned Rbtjoin","email":"rb-pm-ned2@example.com"}'::jsonb); c2 := (select contact_id from public.leads where id = (j->>'id')::uuid);
    perform public.lockedon_feed(sec, '{"type":"client","id":"RBTC20","name":"Ned Rbtjoin","email":"rb-pm-ned2@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '4. the newer record is marked and has the LockedOn number: ' || ((select status = 'do_not_contact' and lockedon_client_id = 'RBTC20' from public.crm_contacts where id = c2) and (select status from public.crm_contacts where id = c1) = 'active') || '; ';
    select id into rid from public.person_links where doubt is not null and contact_id = c2 and doubt_contact_id = c1; perform public.agent_person_link_resolve(rid, true);
    out := out || '4. joined, the one kept is do not contact, on every way to reach them: ' || ((select status = 'do_not_contact' and marketing_consent = 'opted_out' from public.crm_contacts where id = c1) and (select count(*) = 2 and bool_and(opted_out_at is not null) from public.crm_contact_methods where contact_id = c1)) || '; ';
    out := out || '4. LockedOn''s row and number are theirs: ' || ((select contact_id = c1 and state = 'matched' and fields->>'dnc' = 'true' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBTC20') and (select lockedon_client_id = 'RBTC20' from public.crm_contacts where id = c1) and (select lockedon_client_id is null and archived_at is not null from public.crm_contacts where id = c2) and not exists (select 1 from public.lockedon_records where contact_id = c2)) || '; ';
  exception when others then out := out || 'SAME PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 7. an email that is one person's and a number that is another's
    n := 0; for i in 1 .. 8 loop
      j := pg_temp.rb_in(jsonb_build_array(jsonb_build_object('n', 1, 'id', 'RBT30' || i, 'status', 'Rb prospect', 'address', '933' || i || ' Rbmap Street, Rbvale', 'name', 'Oda Rbtmail' || i, 'email', 'rb-pm-oda' || i || '@example.com'), jsonb_build_object('n', 2, 'id', 'RBT31' || i, 'status', 'Rb prospect', 'address', '934' || i || ' Rbmap Street, Rbvale', 'name', 'Pam Rbtcall' || i, 'phone', '021 000 031' || i),
        jsonb_build_object('n', 3, 'id', 'RBT32' || i, 'status', 'Rb prospect', 'address', '935' || i || ' Rbmap Street, Rbvale', 'name', 'Quin Rbtboth' || i, 'email', 'rb-pm-oda' || i || '@example.com', 'phone', '021 000 031' || i)));
      if j->'rows'->2->>'why' = 'Same email as Oda Rbtmail' || i || ', and the names do not match' then n := n + 1; end if;
    end loop;
    out := out || '7. the email''s holder is always named, and what the check list said always holds: ' || (n = 8) || '; ';
  exception when others then out := out || 'THE ORDER OF TWO HOLDERS WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 9. a home it was like, gone with an Undo
    j := pg_temp.rb_in('[{"n":1,"id":"RBT40","status":"Rb prospect","address":"9360 Rbmap Street, Rbvale"}]'::jsonb);
    perform public.lockedon_feed(sec, '{"type":"property","id":"RBT41","status":"Rb prospect","address":"9360 Rbmap Street, Rbtelsewhere"}'::jsonb || jsonb_build_object('said_at', now()));
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'address' = '9360 Rbmap Street, Rbtelsewhere';
    out := out || '9. a home close to another is asked about: ' || coalesce(jsonb_array_length(jsonb_path_query_first(j2, '$.asks[*] ? (@.ask == "property")')->'options') = 1, false) || '; ';
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'address' = '9360 Rbmap Street, Rbtelsewhere';
    out := out || '9. that one gone, the question says so: ' || coalesce(jsonb_array_length(jsonb_path_query_first(j2, '$.asks[*] ? (@.ask == "property")')->'options') = 0 and j2->>'reason' = 'The home this was like is not here any more', false) || '; ';
    j := public.agent_lockedon_settle((j2->>'id')::uuid, '{"property":"different","stage":"lead"}');
    out := out || '9. and it can come in as its own: ' || (j->>'is' = 'new') || '; ';
  exception when others then out := out || 'A HOME GONE WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- a home's row with no LockedOn number is given one, the same home comes again with none, and the one that gave it is undone
    j := pg_temp.rb_in('[{"n":1,"status":"Rb prospect","address":"9370 Rbmap Street, Rbvale"}]'::jsonb);
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBT50","status":"Rb odd word","address":"9370 Rbmap Street, Rbvale"}]'::jsonb);
    j := pg_temp.rb_in('[{"n":1,"status":"Rb another odd word","address":"9370 Rbmap Street, Rbvale"}]'::jsonb);
    n := (select count(*) from public.lockedon_records r join public.properties p on p.id = r.property_id where p.address = '9370 Rbmap Street, Rbvale');
    perform public.agent_lockedon_undo((j2->>'run')::uuid);
    out := out || 'an import that gave a home''s row its number is undone, though the home came again with none: ' || (n = 2 and exists (select 1 from public.lockedon_records r where r.lockedon_id = 'RBT50' and r.state = 'added') and (select count(*) from public.leads where place = '9370 Rbmap Street, Rbvale') = 1) || '; ';
  exception when others then out := out || 'A NUMBER GIVEN AND TAKEN BACK WENT WRONG (' || sqlerrm || '); '; end;

  -- ── signed records ──
  out := out || 'the signing guard is the same: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534') || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.signatures q;
  out := out || 'no signature changed: ' || (x = before_->>'signatures') || '; ';

  n := (select count(*) from regexp_matches(out, ': true;', 'g')); 
  raise exception 'ROLLBACK % right, % wrong. %', n, (select count(*) from regexp_matches(out, ': false;', 'g')) + (select count(*) from regexp_matches(out, '(^|; )[A-Z][A-Z ]{8,}', 'g')), out;
end $t$;
