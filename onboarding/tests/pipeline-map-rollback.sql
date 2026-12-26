-- Rollback test for migration 107 (the pipeline on a map, suburbs, What's nearby, LockedOn). Run with
-- onboarding/tests/pipeline-map-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. Nothing is kept: no table, index, function, trigger, secret or row.
-- It is cut into nine pieces (the marks @@1 to @@9: see pipeline-map-rollback.js), each with the same head and end, to stay well inside live's 20 seconds.
-- Each check ends "true" when it is right; "false", or words in CAPITALS, mean something was wrong; the first line counts them.
-- Needs 099, 101 and 103 applied first. On live it waits at most 3 seconds for any lock, then stops with everything as it was. Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as
-- on the local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the
-- block (names Rbsomething, emails at example.com, addresses "9nnn Rbmap Street, Rbvale", numbers 021 000 00xx), all undone by the final
-- raise. Nothing is emailed or texted, and nothing calls LockedOn or LINZ. It prints true or false only: never a name, number, address, email
-- or secret from a real row.
do $t$
declare out text := ''; j jsonb; j2 jsonb; j3 jsonb; x text; y text; n int; fnn text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-pm-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  tims text[] := array['agent_pipeline', 'agent_map_point', 'agent_lockedon', 'agent_lockedon_check', 'agent_lockedon_import', 'agent_lockedon_undo', 'agent_lockedon_settle', 'agent_lockedon_mark', 'agent_lockedon_lift', 'agent_contact_dnc'];
  inner_ text[] := array['map_keys', 'map_key', 'map_key_street', 'map_point_put', 'map_point_json', 'map_point_from_lookup', 'lockedon_never', 'lockedon_text', 'lockedon_word_stage', 'lockedon_name', 'lockedon_just_made', 'lockedon_homes', 'lockedon_person_is', 'lockedon_no_contact',
    'lockedon_person_fill', 'lockedon_person_make', 'lockedon_lead_person', 'lockedon_property_put', 'lockedon_take', 'lockedon_letters_take', 'lockedon_letters_put', 'lockedon_run', 'lockedon_touched',
    'map_same_house', 'lockedon_marked', 'lockedon_flagged', 'lockedon_not_for', 'lockedon_off_them', 'lockedon_details', 'lockedon_held', 'lockedon_client_put', 'lockedon_mark_key', 'lockedon_mark', 'lockedon_mark_done', 'lockedon_fit_all', 'lockedon_gave', 'lockedon_gave_rest', 'lockedon_number_moved', 'lockedon_mark_put', 'lockedon_mark_move', 'lockedon_mark_hold', 'lockedon_code', 'lockedon_reach', 'lockedon_holders', 'lockedon_names', 'lockedon_who', 'lockedon_as_left', 'lockedon_method_left', 'lockedon_hold', 'lockedon_his',
    'lockedon_not_theirs', 'lockedon_all', 'lockedon_more', 'lockedon_with', 'lockedon_each', 'lockedon_holding', 'lockedon_number', 'lockedon_own_number', 'lockedon_mark_others', 'lockedon_named', 'lockedon_back', 'lockedon_added', 'lockedon_whose', 'lockedon_renamed', 'lockedon_look', 'lockedon_look_now', 'lockedon_looks', 'lockedon_message',
    'lockedon_away', 'lockedon_nameless', 'lockedon_by', 'lockedon_mark_ways', 'lockedon_mark_own', 'lockedon_alone', 'lockedon_marked_by', 'lockedon_join',
    'lockedon_fit', 'lockedon_fits', 'lockedon_fit_of', 'lockedon_nm', 'lockedon_flag', 'lockedon_alike', 'lockedon_couple', 'lockedon_would', 'lockedon_shut', 'lockedon_settle', 'lockedon_waiting', 'lockedon_keys', 'lockedon_marks_of', 'lockedon_asked', 'lockedon_others', 'lockedon_wins', 'lockedon_said', 'lockedon_name_way', 'lockedon_flag_row', 'lockedon_on', 'lockedon_why', 'lockedon_ours', 'lockedon_close', 'lockedon_ask', 'lockedon_open', 'lockedon_not_them', 'lockedon_left', 'lockedon_carry', 'lockedon_repoint'];
  joins_ text[] := array['person_join_carry', 'person_join_take', 'person_carry_no', 'double_known', 'double_take', 'agent_home_double_join', 'agent_goal_double_join', 'agent_lead_people_for'];   -- 099's, 083's, 097's and 061's, with lines marked 107 added (compared without their whole-line comments, which the practice run leaves out)
  fns_before text; join_before text; trg_before text; pol_before text; sig_before text; before_ jsonb := '{}'; t text; sec text;
  p1 uuid; p2 uuid; p3 uuid; p4 uuid; p5 uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; ag uuid; run_ uuid; rid uuid; rid2 uuid; req jsonb; words jsonb := '{"prospect":"lead","appraised":"appr","signed up":"list","old":"out","sold":"lead"}';
  counts_before jsonb; said timestamptz := now() - interval '1 day';
begin
  perform set_config('lock_timeout', '3s', true);
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)); end if;
  if to_regprocedure('public.agent_people_cards()') is null then raise exception 'STOPPED: 099 is not here, so 107 was not run'; end if;
  if to_regprocedure('public.met_person_join(uuid,uuid,uuid)') is null then raise exception 'STOPPED: 101 (Contact chips) goes live before this, so nothing was run'; end if;
  if to_regclass('public.outreach_rows') is null then raise exception 'STOPPED: 103 (Prospecting) goes live before this, so nothing was run'; end if;
  if to_regclass('public.map_points') is not null then raise exception 'STOPPED: 107 is already applied here'; end if;

  -- ── before 107 ──
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (joins_);
  select string_agg(p.proname || ':' || regexp_replace(regexp_replace(pg_get_functiondef(p.oid), '\n(\s*--|\s*''email'', \(select m.value from)[^\n]*', '', 'g'), '\s+', ' ', 'g') || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into join_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins_);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  foreach t in array array['properties', 'leads', 'crm_contacts', 'crm_contact_methods', 'crm_property_links', 'council_lookups', 'property_timelines', 'agreements', 'signatures', 'person_links'] loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x; before_ := before_ || jsonb_build_object(t, x);
  end loop;

  execute $mig$__MIGRATION__$mig$;
  perform set_config('lock_timeout', '3s', true);   -- (the migration has its own, 5 seconds)

  -- ── applying 107 changes nothing already here ──
  foreach t in array array['properties', 'leads', 'crm_contacts', 'crm_contact_methods', 'crm_property_links', 'council_lookups', 'property_timelines', 'agreements', 'signatures', 'person_links'] loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x;
    out := out || 'no row of ' || t || ' changed: ' || (x = before_->>t) || '; ';
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (tims || inner_ || joins_ || 'lockedon_feed'::text);
  out := out || 'no other function, or its grants, changed: ' || (x = fns_before) || '; ';
  select string_agg(p.proname || ':' || regexp_replace(regexp_replace(pg_get_functiondef(p.oid), '\n(\s*--|[^\n]*-- 107)[^\n]*', '', 'g'), '\s+', ' ', 'g') || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins_);
  out := out || 'the eight it replaces are as they were, but for lines marked 107: ' || (x = join_before) || '; ';
  out := out || 'the functions 107 makes are the ones named: ' || ((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text)) = cardinality(tims || inner_) + 1) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname not in ('map_point_from_lookup', 'touch_map_points', 'touch_lockedon_records', 'lockedon_wins', 'lockedon_back', 'lockedon_added', 'lockedon_renamed');
  out := out || 'no other trigger changed: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename not in ('map_points', 'lockedon_records', 'lockedon_runs');
  out := out || 'no other policy changed: ' || (x = pol_before) || '; ';
  out := out || 'Tim''s functions: definer, search path public, signed-in only: ' || (select bool_and(p.prosecdef and 'search_path=public' = any (p.proconfig) and has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims)) || '; ';
  out := out || 'the inner ones: nobody, search path public: ' || (select bool_and('search_path=public' = any (p.proconfig) and not has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (inner_)) || '; ';
  out := out || 'the feed: the service role only: ' || (has_function_privilege('service_role', 'public.lockedon_feed(text,jsonb)', 'EXECUTE') and not has_function_privilege('authenticated', 'public.lockedon_feed(text,jsonb)', 'EXECUTE') and not has_function_privilege('anon', 'public.lockedon_feed(text,jsonb)', 'EXECUTE')) || '; ';
  out := out || 'nothing 107 makes is open to everyone: ' || (not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text) and a.grantee = 0)
      and (select bool_and(p.proacl is not null) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text))) || '; ';
  out := out || 'the three tables: row security on, read only: ' || (select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'SELECT') and not has_table_privilege('authenticated', c.oid, 'INSERT') and not has_table_privilege('authenticated', c.oid, 'UPDATE') and not has_table_privilege('authenticated', c.oid, 'DELETE') and not has_table_privilege('anon', c.oid, 'SELECT'))
      from pg_class c where c.oid in ('public.map_points'::regclass, 'public.lockedon_records'::regclass, 'public.lockedon_runs'::regclass)) || '; ';
  out := out || 'the feed''s secret is made, and no map setting is: ' || ((select length(value) from public.app_secrets where name = 'lockedon_feed') = 64 and not exists (select 1 from public.app_secrets where name = 'map_tiles')) || '; ';
  out := out || 'every point comes from a good lookup, one a home: ' || (not exists (select 1 from public.map_points m where m.came_from <> 'lookup' or m.state = 'none' or not exists (select 1 from public.council_lookups c where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and public.map_key(c.asked) = m.addr_key))) || '; ';
  out := out || 'and none was missed: ' || (not exists (select 1 from public.council_lookups c where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and public.map_key(c.asked) is not null and not exists (select 1 from public.map_points m where m.addr_key = public.map_key(c.asked)))) || '; ';

  out := out || 'a dot only where the lookup matched the same house number, else one to check: ' || (not exists (select 1 from public.map_points m where (m.state = 'found') <> public.map_same_house(m.address, m.matched))) || '; ';
  out := out || 'the same house: a flat is at its number, next door and 14A for 14 are not: ' || (public.map_same_house('Flat 2, 14 Rbmap Street, Rbvale', '14 Rbmap Street, Rbvale') and public.map_same_house('14a Rbmap St', '14A RBMAP STREET') and not public.map_same_house('14 Rbmap Street', '16 Rbmap Street')
    and not public.map_same_house('14 Rbmap Street', '14A Rbmap Street') and not public.map_same_house('14 Rbmap Street', '') and not public.map_same_house('Rbmap Street', 'Rbmap Street')) || '; ';

  -- what the pieces share (in pg_temp, so it goes with everything else). Rows brought in as the page does it: the check list, then its mark
  execute $f$create function pg_temp.rb_in(p_rows jsonb, p_words jsonb default '{"rb prospect":"lead","rb gone":"out"}') returns jsonb language plpgsql as $g$
    declare q jsonb := jsonb_build_object('said_at', now(), 'words', p_words, 'rows', p_rows); j jsonb;
    begin j := public.agent_lockedon_check(q); return public.agent_lockedon_import(q || jsonb_build_object('mark', j->>'mark')); end $g$$f$;
  -- who a row makes now: their name and whether they are marked
  execute $f$create function pg_temp.rb_who(p_row jsonb) returns text language plpgsql as $g$
    declare s text;
    begin perform pg_temp.rb_in(jsonb_build_array(p_row || '{"n":1,"status":"Rb prospect"}'::jsonb)); select c.status || ' ' || c.marketing_consent into s from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.place = p_row->>'address'; return coalesce(s, 'nobody'); end $g$$f$;
  -- (one person's state in a line: status, answer, how many ways are open, and what their mark is)
  execute $f$create function pg_temp.rb_ok(b boolean) returns boolean language sql as $g$ select coalesce(b, false) $g$$f$;
  execute $f$create function pg_temp.rb_p(p uuid) returns text language sql as $g$
    select c.status || ' ' || c.marketing_consent || ' ' || (select count(*) from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is null) || coalesce(' ' || (select x.state from public.lockedon_records x where x.kind = 'mark' and x.lockedon_id = c.id::text), '') from public.crm_contacts c where c.id = p $g$$f$;
  execute $f$create function pg_temp.rb_at(p text) returns uuid language sql as $g$ select l.contact_id from public.leads l where l.place = p order by l.created_at desc limit 1 $g$$f$;
  execute $f$create function pg_temp.rb_lead(p_at text, p_who text, p_email text, p_phone text) returns uuid language plpgsql as $g$ begin
    perform public.agent_lead_create(jsonb_strip_nulls(jsonb_build_object('kind', 'seller', 'address', p_at, 'name', p_who, 'email', p_email, 'phone', p_phone))); return pg_temp.rb_at(p_at); end $g$$f$;
  execute $f$create function pg_temp.rb_feed(p jsonb) returns void language plpgsql as $g$ begin perform public.lockedon_feed((select value from public.app_secrets where name = 'lockedon_feed'), '{"type":"client"}'::jsonb || jsonb_build_object('said_at', clock_timestamp()) || p); end $g$$f$;
  perform set_config('request.jwt.claims', agent, true);
  -- @@1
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
  out := out || 'answered, it is carried, and no name or email is left: ' || ((select status from public.crm_contacts where display_name = 'Mark5 Rbmapmark5') = 'do_not_contact' and (select fields - 'gave' = '{"dnc":true}'::jsonb from public.lockedon_records where id = rid)) || '; ';
  -- (f) not in the portal: only the flag, against their LockedOn id, never lifted, and read the day they come in
  j := public.lockedon_feed(sec, '{"type":"client","id":"RBDC1","name":"Zed Rbmaplater","email":"rb-pm-zed@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '3 minutes'));
  j2 := public.lockedon_feed(sec, '{"type":"client","id":"RBDC1","name":"Zed Rbmaplater","email":"rb-pm-zed@example.com","dnc":false}'::jsonb || jsonb_build_object('said_at', now() - interval '2 minutes'));
  out := out || '(f) a client not in the portal leaves only the flag, and a later message does not lift it: ' || (j->>'is' = 'out' and (select state = 'out' and fields - 'gave' = '{"dnc":true}'::jsonb from public.lockedon_records where kind = 'client' and lockedon_id = 'RBDC1') and (select fields - 'gave' = '{"dnc":true}'::jsonb from public.lockedon_records where kind = 'client' and lockedon_id = 'RBDC6')) || '; ';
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

  -- @@2
  sec := (select value from public.app_secrets where name = 'lockedon_feed');
  -- ── the second review: a mark outlives every Undo, held by whatever it came with ──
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
    out := out || '1. both undone, nobody is left, and the mark is held by the LockedOn number: ' || (not exists (select 1 from public.crm_contacts where display_name = 'Cal Rbsthree') and pg_temp.rb_who('{"id":"RBS3c","address":"9108 Rbmap Street, Rbvale","name":"Cal","client_id":"RBSC3"}') = 'do_not_contact opted_out') || '; ';
    out := out || '1. by the email: ' || (pg_temp.rb_who('{"id":"RBS3d","address":"9109 Rbmap Street, Rbvale","name":"Cal Rbsthree","email":"rb-pm-cal@example.com"}') = 'do_not_contact opted_out')
      || '; 1. and by the number the second one filled: ' || (public.lockedon_flag('{"name":"Callum Rbsthree","phone":"021 000 0103"}') = 'yes' and public.lockedon_flag('{"name":"Cass Rbsthree","phone":"021 000 0103"}') = 'ask') || '; ';
  exception when others then out := out || 'TWO UNDONE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- a name and nothing else
    j := pg_temp.rb_in('[{"n":1,"id":"RBS4","status":"Rb prospect","address":"9111 Rbmap Street, Rbvale","name":"Dot Rbsfour","dnc":"Yes"}]'::jsonb);
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'A MARK WITH ONLY A NAME WAS LOST; ';
    exception when others then out := out || '1. a mark that came with a name alone holds the import, and it says so: ' || (sqlerrm = 'Dot Rbsfour is marked do not contact, with only their name to go by. Taking this import out would lose the mark, so it stays' and exists (select 1 from public.leads where place = '9111 Rbmap Street, Rbvale')) || '; '; end;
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
    out := out || '5. both are marked in one go, and nobody else: ' || ((select count(*) from public.crm_contacts where id in (c1, c2) and status = 'do_not_contact' and marketing_consent = 'opted_out') = 2 and (select status from public.crm_contacts where id = c3) = 'active' and (select fields - 'gave' = '{"dnc":true}'::jsonb and state = 'matched' from public.lockedon_records where lockedon_id = 'RBSC7')) || '; ';
  exception when others then out := out || 'A MARKED COUPLE WENT WRONG (' || sqlerrm || '); '; end;
  begin
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Jan Rbseight', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-jan@example.com', 'rb');
    update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = 'rb' where id = c1;
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC8b","name":"Jan Rbseight","email":"rb-pm-jan@example.com"}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || 'someone he archived is not asked about without a mark: ' || (j->>'is' = 'out') || '; ';
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC8","name":"Jan Rbseight","email":"rb-pm-jan@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q join public.lockedon_records r on r.id::text = q->>'id' where r.lockedon_id = 'RBSC8';
    out := out || '5. marked, they are offered, said to be archived: ' || coalesce(j2->'asks'->0->'options' = jsonb_build_array(jsonb_build_object('id', c1, 'label', 'Jan Rbseight (archived)', 'likely', true, 'dnc', true, 'on', false)), false) || '; ';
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
    -- 10: lifted by Tim, it comes back when LockedOn says it again, and the notes say so
    perform public.agent_lockedon_lift(c1);
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC10","name":"M Rbsmarried","email":"rb-pm-mia@example.com","phone":"021 000 0110","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '10. one he lifted himself is put back when LockedOn says it again: ' || ((select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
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

  -- @@3
  sec := (select value from public.app_secrets where name = 'lockedon_feed');
  -- ── the third review: no waiting mark is lost, and the same person elsewhere is not an ordinary lead ──
  begin   -- 1. two imports: someone at a home, then a marked person at it, and the second undone
    j := pg_temp.rb_in('[{"n":1,"id":"RBT1","status":"Rb prospect","address":"9301 Rbmap Street, Rbvale","name":"Ann Rbtone","email":"rb-pm-ann@example.com"}]'::jsonb);
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBT1","status":"Rb prospect","address":"9301 Rbmap Street, Rbvale","name":"Bob Rbttwo","email":"rb-pm-bob@example.com","phone":"021 000 0301","client_id":"RBTC1","dnc":"Yes"}]'::jsonb);
    out := out || '1. a marked person waits in the row of someone else''s home: ' || (j2->'marks'->>'waits' = '1') || '; ';
    perform public.agent_lockedon_undo((j2->>'run')::uuid);
    out := out || '1. undone, the row is as it was, and the mark is held by the LockedOn number: ' || ((select state = 'added' and fields = '{}'::jsonb from public.lockedon_records where lockedon_id = 'RBT1') and pg_temp.rb_who('{"id":"RBT1b","address":"9302 Rbmap Street, Rbvale","name":"Bob","client_id":"RBTC1"}') = 'do_not_contact opted_out') || '; ';
    out := out || '1. and by the email and the number: ' || (pg_temp.rb_who('{"id":"RBT1c","address":"9303 Rbmap Street, Rbvale","name":"Bobby Rbttwo","email":"rb-pm-bob@example.com"}') = 'do_not_contact opted_out' and public.lockedon_flag('{"name":"Bob Rbttwo","phone":"021 000 0301"}') = 'yes' and public.lockedon_flag('{"name":"Bert Rbttwo","phone":"021 000 0301"}') = 'ask') || '; ';
    -- one file, two rows for one home, the second marked
    j := pg_temp.rb_in('[{"n":1,"id":"RBT2","status":"Rb prospect","address":"9305 Rbmap Street, Rbvale","name":"Cat Rbtthree","email":"rb-pm-cat@example.com"},{"n":2,"id":"RBT2","status":"Rb prospect","address":"9305 Rbmap Street, Rbvale","name":"Dan Rbtfour","email":"rb-pm-dan@example.com","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. two rows for one home in one file, the second marked: undone, all gone but the mark: ' || (not exists (select 1 from public.lockedon_records where lockedon_id = 'RBT2') and not exists (select 1 from public.leads where place = '9305 Rbmap Street, Rbvale') and pg_temp.rb_who('{"id":"RBT2b","address":"9306 Rbmap Street, Rbvale","name":"Dan Rbtfour","email":"rb-pm-dan@example.com"}') = 'do_not_contact opted_out') || '; ';
  exception when others then out := out || 'UNDO WITH A MARK WAITING WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 2. while a marked row waits, the same person on another row
    j := pg_temp.rb_in('[{"n":1,"id":"RBT3","status":"Rb prospect","address":"9307 Rbmap Street","name":"Eve Rbtfive","email":"rb-pm-eve@example.com","phone":"021 000 0302","client_id":"RBTC3","dnc":"Yes"}]'::jsonb);
    out := out || '2. a marked row waits for its address: ' || (j->'marks'->>'waits' = '1') || '; ';
    out := out || '2. the same person elsewhere is marked, by the LockedOn number, the email and the number: ' || (pg_temp.rb_who('{"id":"RBT3b","address":"9308 Rbmap Street, Rbvale","name":"Eve","client_id":"RBTC3"}') = 'do_not_contact opted_out' and pg_temp.rb_who('{"id":"RBT3c","address":"9309 Rbmap Street, Rbvale","name":"Eve Rbtfive","email":"rb-pm-eve@example.com"}') = 'do_not_contact opted_out'
      and public.lockedon_flag('{"name":"Eve Rbtfive","phone":"021 000 0302"}') = 'yes' and public.lockedon_flag('{"name":"Evie Rbtodd","phone":"021 000 0302"}') = 'ask') || '; ';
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

  begin   -- N8. and a mark in two people's names, or another's, that landed on one of them (found by the random sequences)
    -- it goes on the one with the number: the other, here with the phone it gives, is marked too
    perform pg_temp.rb_in('[{"n":1,"id":"RBN80","status":"Rb prospect","address":"9880 Rbmap Street, Rbvale","name":"Yan Rbyfiftytwo","client_id":"RBYC52","dnc":"Yes"}]'::jsonb); c1 := pg_temp.rb_lead('9881 Rbmap Street, Rbvale', 'Xia Rbyfiftytwo', null, '021 000 1852');
    ok := pg_temp.rb_p(c1) = 'active unknown 1'; perform pg_temp.rb_in('[{"n":1,"id":"RBN82","status":"Rb prospect","address":"9882 Rbmap Street, Rbvale","name":"Xia and Yan Rbyfiftytwo","phone":"021 000 1852","client_id":"RBYC52","dnc":"Yes"}]'::jsonb);
    out := out || 'N8. a mark for two people that went on one by the LockedOn number: the other, with the phone it gave, is marked: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(pg_temp.rb_at('9880 Rbmap Street, Rbvale')) = 'do_not_contact opted_out 0 matched') || '; ';
    -- the same, waiting first, then answered by a row of the one alone, and the other is nobody here yet
    perform pg_temp.rb_in('[{"n":1,"id":"RBN83","status":"Rb prospect","address":"9883 Rbmap Street, Rbvale","name":"Wes Rbyfiftyone","client_id":"RBYC51"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBN84","status":"Rb gone","address":"9884 Rbmap Street, Rbvale","name":"Vic and Wes Rbyfiftyone","phone":"021 000 1851","client_id":"RBYC51","dnc":"Yes"},{"n":2,"id":"RBN83","status":"Rb prospect","address":"9883 Rbmap Street, Rbvale","name":"Wes Rbyfiftyone","client_id":"RBYC51","dnc":"Yes"}]'::jsonb);
    ok := pg_temp.rb_p(pg_temp.rb_at('9883 Rbmap Street, Rbvale')) = 'do_not_contact opted_out 0 matched'; perform public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Vic Rbyfiftyone","phone":"021 000 1851"}');
    out := out || 'N8. the same with the other not here: met later with that phone, they are marked: ' || pg_temp.rb_ok(ok and pg_temp.rb_p((select id from public.crm_contacts where display_name = 'Vic Rbyfiftyone')) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a mark in another name that came with their number, when the mark comes off them: that one's mark is still that one's
    perform pg_temp.rb_in('[{"n":1,"id":"RBN85","status":"Rb prospect","address":"9885 Rbmap Street, Rbvale","name":"Bly Rbyfiftyfour","client_id":"RBYC54","dnc":"Yes"}]'::jsonb); c2 := pg_temp.rb_at('9885 Rbmap Street, Rbvale');
    perform pg_temp.rb_in('[{"n":1,"id":"RBN86","status":"Rb prospect","address":"9885 Rbmap Street, Rbvale","name":"Cas Rbyfiftyfive","phone":"021 000 1854","client_id":"RBYC54","dnc":"Yes"}]'::jsonb);
    ok := pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched'; perform public.agent_lockedon_lift(c2, jsonb_array_length(public.agent_lockedon_mark(c2)->'waits')); perform public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Cas Rbyfiftyfive","phone":"021 000 1854"}');
    out := out || 'N8. a mark taken off somebody whose number brought another name''s mark as well: that other one is still marked when they come: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c2) like 'active unknown %' and pg_temp.rb_p((select id from public.crm_contacts where display_name = 'Cas Rbyfiftyfive')) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a number that is somebody's here, and holds a mark for another name: that name's next mark never goes on them
    perform pg_temp.rb_in('[{"n":1,"id":"RBN87","status":"Rb prospect","address":"9887 Rbmap Street, Rbvale","name":"Deb Rbyfiftysix","client_id":"RBYC56","dnc":"Yes"}]'::jsonb); c3 := pg_temp.rb_at('9887 Rbmap Street, Rbvale');
    perform pg_temp.rb_in('[{"n":1,"id":"RBN91","status":"Rb gone","address":"9891 Rbmap Street, Rbvale","name":"Eck Rbyfiftyseven","email":"rby-eck@example.com","client_id":"RBYC56","dnc":"Yes"}]'::jsonb); perform public.agent_lockedon_lift(c3, jsonb_array_length(public.agent_lockedon_mark(c3)->'waits'));
    perform pg_temp.rb_feed('{"id":"RBYC56","name":"Deb Rbyfiftysix","email":"rby-deb@example.com"}'); ok := pg_temp.rb_p(c3) like 'active unknown %'; perform pg_temp.rb_in('[{"n":1,"id":"RBN92","status":"Rb gone","address":"9892 Rbmap Street, Rbvale","name":"Eck Rbyfiftyseven","phone":"021 000 1857","client_id":"RBYC56","dnc":"Yes"}]'::jsonb);
    out := out || 'N8. a number somebody here has, whose mark is for another name: that mark does not go on them: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c3) like 'active unknown %') || '; ';
    -- a question that waits because two people have the phone; one of them no longer has it, and a row with only the number comes
    c1 := pg_temp.rb_lead('9888 Rbmap Street, Rbvale', 'Una Rbyfifty', null, '021 000 1850'); c2 := pg_temp.rb_lead('9889 Rbmap Street, Rbvale', 'Fox Rbyfiftyeight', null, '021 000 1850');
    perform pg_temp.rb_feed('{"id":"RBYC50","name":"Una Rbyfifty","phone":"021 000 1850","dnc":"Yes"}'); ok := (select state = 'check' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBYC50');
    select id into rid from public.crm_contact_methods where contact_id = c2; perform public.agent_contact_method(c2, jsonb_build_object('remove', true, 'id', rid));
    perform pg_temp.rb_in('[{"n":1,"id":"RBN89","status":"Rb gone","address":"9890 Rbmap Street, Rbvale","client_id":"RBYC50"}]'::jsonb);
    out := out || 'N8. a marked question that can only be one person now, and a row with its number alone: they are marked, not let go: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- the marked one was renamed here, and then marks in another name came on their number; the mark is taken off them
    perform pg_temp.rb_in('[{"n":1,"id":"RBN93","status":"Rb prospect","address":"9893 Rbmap Street, Rbvale","name":"Gil Rbyfiftynine","client_id":"RBYC59","dnc":"Yes"}]'::jsonb); c4 := pg_temp.rb_at('9893 Rbmap Street, Rbvale'); perform public.agent_contact_save(c4, '{"name":"Hal Rbysixtyone"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBN94","status":"Rb prospect","address":"9893 Rbmap Street, Rbvale","name":"Isa and Jed Rbysixty","phone":"021 000 1860","client_id":"RBYC59","dnc":"Yes"}]'::jsonb); ok := pg_temp.rb_p(c4) = 'do_not_contact opted_out 0 matched';
    perform public.agent_lockedon_lift(c4, jsonb_array_length(public.agent_lockedon_mark(c4)->'waits')); perform public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Isa Rbysixty","phone":"021 000 1860"}');
    out := out || 'N8. the same when he had renamed the marked one before the other name came: the other one is still marked: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c4) like 'active unknown %' and pg_temp.rb_p((select id from public.crm_contacts where display_name = 'Isa Rbysixty')) = 'do_not_contact opted_out 0 matched') || '; ';
    -- taken off one of the two, and LockedOn says it of both again, on the other's number
    c2 := pg_temp.rb_at('9880 Rbmap Street, Rbvale'); c1 := (select contact_id from public.leads where place = '9881 Rbmap Street, Rbvale'); perform public.agent_lockedon_lift(c1, jsonb_array_length(public.agent_lockedon_mark(c1)->'waits'));
    ok := pg_temp.rb_p(c1) = 'active unknown 1' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched'; perform pg_temp.rb_in('[{"n":1,"id":"RBN95","status":"Rb gone","address":"9895 Rbmap Street, Rbvale","name":"Xia and Yan Rbyfiftytwo","phone":"021 000 1852","client_id":"RBYC52","dnc":"Yes"}]'::jsonb);
    out := out || 'N8. taken off one of the two, and LockedOn says it of both again: back on them: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
  exception when others then out := out || 'A MARK FOR TWO PEOPLE WENT WRONG (' || sqlerrm || '); '; end;
  -- @@4
  -- ── the fourth review: nobody is marked without Tim being told, a mark can be taken off, and both roads of a join carry it ──
  begin   -- 3. somebody else with a marked person's phone or email
    j := pg_temp.rb_in('[{"n":1,"id":"RBU1","status":"Rb gone","address":"9401 Rbmap Street, Rbvale","name":"Una Rbuone","email":"rb-pmu-share@example.com","phone":"021 000 0601","dnc":"Yes"}]'::jsonb);
    j := pg_temp.rb_in('[{"n":1,"id":"RBU2","status":"Rb prospect","address":"9402 Rbmap Street, Rbvale","name":"Vic Rbuone","phone":"021 000 0601"},{"n":2,"id":"RBU3","status":"Rb prospect","address":"9403 Rbmap Street, Rbvale","name":"Wes Rbutwo","email":"rb-pmu-share@example.com"}]'::jsonb);
    c1 := pg_temp.rb_at('9402 Rbmap Street, Rbvale'); c2 := pg_temp.rb_at('9403 Rbmap Street, Rbvale');
    out := out || '3. another name with a marked person''s number comes in, not marked, with nothing open until he answers: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_out 0 check' and pg_temp.rb_p(c2) = 'active opted_out 0 check') || '; ';
    out := out || '3. and the check list says so: ' || pg_temp.rb_ok(j->'rows'->0->>'why' like '%do not contact for someone else with this email or number%' and j->'marks'->>'found' = '0') || '; ';
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text;
    out := out || '3. To check asks if it is them, by name: ' || pg_temp.rb_ok(j2->'asks'->0->>'ask' = 'marked' and j2->'person'->>'label' = 'Vic Rbuone') || '; ';
    begin perform public.agent_lockedon_settle((j2->>'id')::uuid, '{"out":true}'); out := out || 'THAT QUESTION WAS LEFT OUT; '; exception when others then out := out || '3. it takes a yes or a no and nothing else: ' || pg_temp.rb_ok(sqlerrm = 'Choose one') || '; '; end;
    begin perform public.agent_lockedon_lift(c1); out := out || 'A QUESTION WAS LIFTED; '; exception when others then out := out || '3. a question is answered in To check, not lifted: ' || pg_temp.rb_ok(sqlerrm like 'Say in To check%') || '; '; end;
    perform public.agent_lockedon_settle((j2->>'id')::uuid, '{"same":false}');
    out := out || '3. not them: everything opens again, and nothing of the question is left: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1') || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBU2b","status":"Rb prospect","address":"9404 Rbmap Street, Rbvale","name":"Victor Rbuone","phone":"021 000 0601"}]'::jsonb);
    out := out || '3. and he is not asked again: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1' and pg_temp.rb_at('9404 Rbmap Street, Rbvale') = c1) || '; ';
    out := out || '3. while the marked one is still marked when she comes, under a shorter name too: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBU1b","address":"9405 Rbmap Street, Rbvale","name":"Una Jane Rbuone","email":"rb-pmu-una9@example.com","phone":"021 000 0601"}') is distinct from 'active unknown') || '; ';
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c2::text;
    perform public.agent_lockedon_settle(rid, '{"same":true}');
    out := out || '3. it is them: marked, everything closed: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    -- two people, one after the other, who both are not the marked one: both are remembered
    perform pg_temp.rb_in('[{"n":1,"id":"RBU20","status":"Rb gone","address":"9490 Rbmap Street, Rbvale","name":"Una Rbutwice","phone":"021 000 0620","dnc":"Yes"}]'::jsonb);
    foreach x in array array['Ida Rbuone', 'Jo Rbutwo'] loop
      perform pg_temp.rb_in(jsonb_build_array(jsonb_build_object('n', 1, 'id', 'RBU21' || x, 'status', 'Rb prospect', 'address', case when x like 'Ida%' then '9491' else '9492' end || ' Rbmap Street, Rbvale', 'name', x, 'phone', '021 000 0620')));
      c1 := pg_temp.rb_at(case when x like 'Ida%' then '9491' else '9492' end || ' Rbmap Street, Rbvale');
      select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text;
      if rid is not null then perform public.agent_lockedon_settle(rid, '{"same":false}'); end if;
      delete from public.crm_contact_methods where contact_id = c1;
    end loop;
    out := out || '3. two said not to be them, one after the other, are both remembered, and nothing breaks: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Ida Rbuone","phone":"021 000 0620"}') is null and public.lockedon_flag('{"name":"Jo Rbutwo","phone":"021 000 0620"}') is null
      and public.lockedon_flag('{"name":"Kim Rbuthree","phone":"021 000 0620"}') = 'ask' and public.lockedon_flag('{"name":"Una Rbutwice","phone":"021 000 0620"}') = 'yes') || '; ';
    -- a marked name under a home's number that he says is another home now: somebody of that name at the first home is asked about, never marked
    perform pg_temp.rb_in('[{"n":1,"id":"RBU29","status":"Rb prospect","address":"9493 Rbmap Street, Rbvale","name":"Vic Rbumoved","email":"rb-pmu-vic@example.com"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU29","status":"Rb prospect","address":"9494 Rbmap Street, Rbvale","name":"Vic Rbumoved","dnc":"Yes"}]'::jsonb);
    c1 := pg_temp.rb_at('9493 Rbmap Street, Rbvale');
    select id into rid from public.lockedon_records where kind = 'property' and lockedon_id = 'RBU29';
    j := public.agent_lockedon_settle(rid, '{"property":"different"}');
    out := out || '3. another home under the same number: somebody of just that name is asked about, not marked: ' || pg_temp.rb_ok(j->>'is' = 'check' and j->>'dnc' = 'waits' and pg_temp.rb_p(c1) not like 'do_not_contact%') || '; ';
    j := public.agent_lockedon_settle(rid, '{"person":"new"}');
    out := out || '3. and once he says it is somebody new, only they are marked: ' || pg_temp.rb_ok(j->>'dnc' = 'carried' and pg_temp.rb_p(c1) not like 'do_not_contact%' and pg_temp.rb_p(pg_temp.rb_at('9494 Rbmap Street, Rbvale')) like 'do_not_contact%') || '; ';
  exception when others then out := out || 'SOMEBODY ELSE WITH THEIR NUMBER WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. somebody here already, and a mark that waits
    c1 := pg_temp.rb_lead('9410 Rbmap Street, Rbvale', 'Xan Rbuthree', 'rb-pmu-xan@example.com', null);
    perform public.agent_contact_save(c1, '{"consent":{"state":"opted_in","how":"At the door","on":"2026-11-02"}}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBU5","status":"Rb gone","address":"9411 Rbmap Street, Rbvale","name":"Yan Rbufour","phone":"021 000 0602","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU6","status":"Rb prospect","address":"9410 Rbmap Street, Rbvale","name":"Xan Rbuthree","email":"rb-pmu-xan@example.com","phone":"021 000 0602"}]'::jsonb);
    out := out || '3. someone here already is asked about too, and closed meanwhile: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_out 0 check') || '; ';
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text;
    perform public.agent_lockedon_settle(rid, '{"same":false}');
    out := out || '3. not them: their yes is a yes again, with how they said it: ' || pg_temp.rb_ok((select marketing_consent = 'opted_in' and consent_source = 'At the door' from public.crm_contacts where id = c1)) || '; ';
    -- an ordinary person is never touched by a mark for somebody with other details
    c2 := pg_temp.rb_lead('9412 Rbmap Street, Rbvale', 'Yan Rbufour', 'rb-pmu-yan@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7","status":"Rb prospect","address":"9412 Rbmap Street, Rbvale","name":"Yan Rbufour","email":"rb-pmu-yan@example.com"}]'::jsonb);
    out := out || '3. the same name with nothing else the same is nobody''s mark: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'active unknown 1') || '; ';
  exception when others then out := out || 'SOMEONE HERE ALREADY WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. nobody is marked by a name, or by half of a couple, without him being asked (found by the random test)
    c1 := pg_temp.rb_lead('9413 Rbmap Street, Rbvale', 'Ola Rbuname', null, null); c2 := pg_temp.rb_lead('9414 Rbmap Street, Rbvale', 'Pam Rbucouple', 'rb-pmu-pam@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7a","status":"Rb prospect","address":"9415 Rbmap Street, Rbvale","name":"Ola Rbuname","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7b","status":"Rb prospect","address":"9416 Rbmap Street, Rbvale","name":"Ola Rbuname"}]'::jsonb);
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'property' and q->'fields'->>'address' = '9416 Rbmap Street, Rbvale';
    perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c1));
    out := out || '3. saying who one row is does not answer another row''s mark, when a name is all either has: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 0' and exists (select 1 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'dnc' = 'true' and q->'fields'->>'name' = 'Ola Rbuname')) || '; ';
    perform pg_temp.rb_in('[{"n":2,"id":"RBU7d","status":"Rb prospect","address":"9418 Rbmap Street, Rbvale","name":"Quin and Pam Rbucouple","email":"rb-pmu-quin@example.com"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7c","status":"Rb gone","address":"9417 Rbmap Street, Rbvale","name":"Quin Rbucouple","email":"rb-pmu-quin@example.com","dnc":"Yes"}]'::jsonb);
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'property' and q->'fields'->>'address' = '9418 Rbmap Street, Rbvale';
    perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c2));
    out := out || '3. half of a couple is asked about, not marked, when the mark is the other half''s: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'active opted_out 0 check') || '; ';
    -- LockedOn's number of this lead's home on another address, with only the name of who is on the lead here
    c1 := pg_temp.rb_lead('9419 Rbmap Street, Rbvale', 'Ray Rbunumber', null, null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7e","status":"Rb prospect","address":"9419 Rbmap Street, Rbvale"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7e","status":"Rb prospect","address":"9430 Rbmap Street, Rbvale","name":"Ray Rbunumber","client_id":"RBUC9","dnc":"Yes"}]'::jsonb);
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'property' and q->'fields'->>'address' = '9430 Rbmap Street, Rbvale';
    perform public.agent_lockedon_settle(rid, '{"out":true}');
    out := out || '3. a name on another home''s lead is not taken for them, and the mark is kept: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 0' and (public.lockedon_flag('{"client_id":"RBUC9"}') = 'yes' or exists (select 1 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'client_id' = 'RBUC9' and q->'fields'->>'dnc' = 'true'))) || '; ';
  exception when others then out := out || 'NAMES AND COUPLES WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. taking a mark off, and only what it closed opens
    c1 := pg_temp.rb_lead('9420 Rbmap Street, Rbvale', 'Zed Rbufive', 'rb-pmu-zedd@example.com', '021 000 0603');
    select id into rid from public.crm_contact_methods where contact_id = c1 and kind <> 'email'; perform public.agent_contact_method(c1, jsonb_build_object('opt_out', jsonb_build_object('id', rid, 'on', true)));
    perform pg_temp.rb_feed('{"id":"RBUC1","name":"Zed Rbufive","email":"rb-pmu-zedd@example.com","dnc":true}');
    out := out || '3. marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and public.agent_lockedon_mark(c1) = '{"on":true,"ask":false,"own":false,"ways":1,"waits":[]}'::jsonb) || '; ';
    j := public.agent_lockedon_lift(c1);
    out := out || '3. taken off: the email it closed is open, the number they had said no to is not: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1' and (select opted_out_at is not null from public.crm_contact_methods where id = rid) and j->>'ways' = '1' and public.agent_lockedon_mark(c1) is null) || '; ';
    out := out || '3. it is on their page, with how it was: ' || pg_temp.rb_ok(exists (select 1 from public.crm_contact_changes h where h.contact_id = c1 and h.what = 'consent' and h.label like 'You took LockedOn%')) || '; ';
    perform pg_temp.rb_feed('{"id":"RBUC1","name":"Zed Rbufive","email":"rb-pmu-zedd@example.com"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBU8","status":"Rb prospect","address":"9421 Rbmap Street, Rbvale","name":"Zed Rbufive","email":"rb-pmu-zedd@example.com","client_id":"RBUC1"}]'::jsonb);
    out := out || '3. what LockedOn says of them next does not put it back by itself: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1') || '; ';
    perform pg_temp.rb_feed('{"id":"RBUC1","name":"Zed Rbufive","email":"rb-pmu-zedd@example.com","dnc":true}');
    out := out || '3. LockedOn saying do not contact again does: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    begin perform public.agent_lockedon_lift(c1); perform public.agent_lockedon_lift(c1); out := out || 'A MARK WAS LIFTED TWICE; '; exception when others then out := out || '3. twice is refused: ' || pg_temp.rb_ok(sqlerrm like 'There is no do-not-contact mark%') || '; '; end;
    -- said no themselves
    c2 := pg_temp.rb_lead('9422 Rbmap Street, Rbvale', 'Abi Rbusix', 'rb-pmu-abi@example.com', '021 000 0604');
    perform public.agent_contact_save(c2, '{"consent":{"state":"opted_out","how":"On the phone","on":"2026-11-02"}}');
    perform pg_temp.rb_feed('{"id":"RBUC2","name":"Abi Rbusix","email":"rb-pmu-abi@example.com","dnc":true}');
    x := pg_temp.rb_p(c2); j := public.agent_lockedon_lift(c2);
    out := out || '3. someone who said no to emails themselves: the mark comes off, what it closed opens, and their own no stays: ' || pg_temp.rb_ok(x = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'active opted_out 2' and j->>'own' = 'true' and (select consent_source from public.crm_contacts where id = c2) = 'On the phone') || '; ';
    -- a no said after the mark counts as their own
    c3 := pg_temp.rb_lead('9423 Rbmap Street, Rbvale', 'Bea Rbuseven', 'rb-pmu-bea@example.com', null);
    perform pg_temp.rb_feed('{"id":"RBUC3","name":"Bea Rbuseven","email":"rb-pmu-bea@example.com","dnc":true}');
    perform public.agent_contact_save(c3, '{"consent":{"state":"opted_out","how":"Told me herself","on":"2026-12-02"}}'); perform public.agent_lockedon_lift(c3);
    out := out || '3. and one who said it after the mark: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) = 'active opted_out 1') || '; ';
    -- a mark kept for somebody of another name with the same number stays when hers comes off
    perform pg_temp.rb_in('[{"n":1,"id":"RBU9","status":"Rb gone","address":"9424 Rbmap Street, Rbvale","name":"Cam Rbueight","phone":"021 000 0605","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9425 Rbmap Street, Rbvale', 'Deb Rbunine', 'rb-pmu-deb@example.com', '021 000 0605'); perform pg_temp.rb_feed('{"id":"RBUC4","name":"Deb Rbunine","email":"rb-pmu-deb@example.com","dnc":true}');
    perform public.agent_lockedon_lift(c4);
    out := out || '3. taking one person''s mark off leaves another''s with the same number: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cam Rbueight","phone":"021 000 0605"}') = 'yes' and public.lockedon_flag('{"name":"Deb Rbunine","email":"rb-pmu-deb@example.com"}') is null) || '; ';
  exception when others then out := out || 'TAKING A MARK OFF WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 4. a mark with only a name
    j := pg_temp.rb_in('[{"n":1,"id":"RBU20","status":"Rb gone","address":"9430 Rbmap Street, Rbvale","name":"Eli Rbuten","dnc":"Yes"},{"n":2,"id":"RBU21","status":"Rb gone","address":"9431 Rbmap Street, Rbvale","name":"Fay Rbunobody","dnc":"Yes"},{"n":3,"id":"RBU22","status":"Rb prospect","address":"9432 Rbmap Street, Rbvale","name":"Eli Rbuten","email":"rb-pmu-eli@example.com"}]'::jsonb);
    out := out || '4. a mark with only a name, whose person comes in later in the file, is a question: ' || pg_temp.rb_ok(j->'rows'->0->>'dnc' = 'asks' and j->'rows'->1->>'dnc' = 'none' and j->'marks' = '{"found":2,"carried":0,"waits":0,"asks":1,"kept":0,"none":1}'::jsonb) || '; ';
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'name' = 'Eli Rbuten';
    out := out || '4. and it offers them: ' || pg_temp.rb_ok(j2->'asks'->0->'options'->0->>'label' = 'Eli Rbuten' and (j2->'asks'->0->'options'->0->>'likely')::boolean) || '; ';
    -- the next part, which the page sends the names of the last one with
    req := jsonb_build_object('said_at', now(), 'words', '{"rb prospect":"lead"}'::jsonb, 'marks', '["Fay Rbunobody","Nobody Rbuatall"]'::jsonb, 'rows', '[{"n":4,"id":"RBU23","status":"Rb prospect","address":"9433 Rbmap Street, Rbvale","name":"Fay Rbunobody","phone":"021 000 0606"}]'::jsonb);
    j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark'));
    out := out || '4. and in a later part of it: ' || pg_temp.rb_ok(j->'earlier' = '[{"dnc":"asks","name":"Fay Rbunobody"},{"dnc":"none","name":"Nobody Rbuatall"}]'::jsonb and j2->'earlier' = j->'earlier' and exists (select 1 from public.lockedon_records where state = 'check' and fields->>'name' = 'Fay Rbunobody')) || '; ';
    -- somebody of that name he has archived is somebody here
    c1 := pg_temp.rb_lead('9434 Rbmap Street, Rbvale', 'Gil Rbueleven', null, '021 000 0607'); perform public.agent_lead_close((select id from public.leads where place = '9434 Rbmap Street, Rbvale'), 'other', ''); perform public.agent_person_archive(c1);
    j := pg_temp.rb_in('[{"n":1,"id":"RBU24","status":"Rb gone","address":"9435 Rbmap Street, Rbvale","name":"Gil Rbueleven","dnc":"Yes"}]'::jsonb);
    out := out || '4. one of the name of someone he archived is a question too: ' || pg_temp.rb_ok(j->'rows'->0->>'dnc' = 'asks') || '; ';
  exception when others then out := out || 'A MARK WITH ONLY A NAME WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 5. one he leaves out, and the same person under a shorter name
    perform pg_temp.rb_lead('9440 Rbmap Street, Rbvale', 'Hew Rbutwelve', 'rb-pmu-hew@example.com', null);
    perform pg_temp.rb_feed('{"id":"RBUC10","name":"Isabel Rbuthirteen","email":"rb-pmu-hew@example.com","dnc":true}');
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'name' = 'Isabel Rbuthirteen'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    out := out || '5. a mark left out is known by the email with a name that fits, a short form too, and is not anybody else''s: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Isa Rbuthirteen","email":"rb-pmu-hew@example.com"}') = 'yes' and public.lockedon_flag('{"name":"Isabel Anne Rbuthirteen","email":"rb-pmu-hew@example.com"}') = 'yes'
      and public.lockedon_flag('{"name":"Ivan Rbuthirteen","email":"rb-pmu-hew@example.com"}') = 'ask' and public.lockedon_flag('{"name":"Hew Rbutwelve","email":"rb-pmu-hew@example.com"}') is null) || '; ';
    out := out || '5. and no name is kept to do it with: ' || pg_temp.rb_ok(not exists (select 1 from public.lockedon_records r where r.state <> 'check' and (r.fields - 'm' - case when r.kind = 'mark' then 'by' else '' end)::text || r.reason ~* 'rbu|@')) || '; ';
  exception when others then out := out || 'ONE LEFT OUT WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 2. "Same person" where the newer record is still used elsewhere and stays
    c1 := pg_temp.rb_lead('9450 Rbmap Street, Rbvale', 'Jan Rbujoin', 'rb-pmu-jan@example.com', '021 000 0610'); update public.crm_contact_methods set got = 'given' where contact_id = c1;
    c2 := pg_temp.rb_lead('9451 Rbmap Street, Rbvale', 'Jan Rbujoin', 'rb-pmu-jan2@example.com', null); insert into public.person_links (contact_id, source, source_id, matched_by) values (c2, 'ql_seller_lead', gen_random_uuid(), 'new');
    perform pg_temp.rb_feed('{"id":"RBUC20","name":"Jan Rbujoin","email":"rb-pmu-jan2@example.com","dnc":true}');
    j := public.agent_lead_people_for((select property_id from public.leads where place = '9450 Rbmap Street, Rbvale'));
    update public.person_links set doubt = 'Rb', doubt_contact_id = c1 where contact_id = c2 and source = 'lead' returning id into rid;
    perform public.agent_person_link_resolve(rid, true);
    out := out || '2. the newer one stays, and the one kept is closed at every address of their own: ' || pg_temp.rb_ok((select archived_at is null from public.crm_contacts where id = c2) and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    j2 := public.agent_lead_people_for((select property_id from public.leads where place = '9450 Rbmap Street, Rbvale'));
    out := out || '2. First visit still gives their email, and says do not contact beside it: ' || pg_temp.rb_ok(j->0->>'email' = 'rb-pmu-jan@example.com' and j->0->>'no' is null and j2->0->>'email' = 'rb-pmu-jan@example.com' and j2->0->>'no' = 'contact') || '; ';
    perform public.agent_lockedon_lift(c1);
    out := out || '2. taken off the one kept, their own ways open again: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'active unknown %' and (select count(*) from public.crm_contact_methods where contact_id = c1 and value_norm in ('rb-pmu-jan@example.com', public.crm_norm_value('mobile', '021 000 0610')) and opted_out_at is null) = 2) || '; ';
    c3 := pg_temp.rb_lead('9452 Rbmap Street, Rbvale', 'Kay Rbuno', 'rb-pmu-kay@example.com', null); update public.crm_contact_methods set got = 'given' where contact_id = c3;
    perform public.agent_contact_save(c3, '{"consent":{"state":"opted_out","how":"On the phone","on":"2026-11-02"}}');
    out := out || '2. and for someone who has said no to marketing emails, says that: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) = 'active opted_out 1' and (select q->>'email' = 'rb-pmu-kay@example.com' and q->>'no' = 'emails' from jsonb_array_elements(public.agent_lead_people_for((select property_id from public.leads where place = '9452 Rbmap Street, Rbvale'))) q)) || '; ';
    -- (hidden before 107: one only found, and one they said no to by itself. The mark on top of either changes nothing)
    update public.crm_contact_methods set opted_out_at = '2026-11-03' where contact_id = c3; perform pg_temp.rb_feed('{"id":"RBUC21","name":"Kay Rbuno","email":"rb-pmu-kay@example.com","dnc":true}');
    out := out || '2. an address that was hidden before stays hidden, marked or not: ' || pg_temp.rb_ok((select q->>'email' is null and q->>'no' = 'contact' from jsonb_array_elements(public.agent_lead_people_for((select property_id from public.leads where place = '9452 Rbmap Street, Rbvale'))) q)) || '; ';
  exception when others then out := out || 'SAME PERSON WHERE THE NEWER ONE STAYS WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- the doubles page: people
    c1 := pg_temp.rb_lead('9460 Rbmap Street, Rbvale', 'Lou Rbudouble', 'rb-pmu-lou@example.com', null); c2 := pg_temp.rb_lead('9461 Rbmap Street, Rbvale', 'Lou Rbudouble', 'rb-pmu-lou2@example.com', null);
    insert into public.crm_property_links (contact_id, property_id, role, is_current) select c2, property_id, 'occupier', true from public.leads where place = '9460 Rbmap Street, Rbvale';
    j := pg_temp.rb_in('[{"n":1,"id":"RBU30","status":"Rb prospect","address":"9461 Rbmap Street, Rbvale","name":"Lou Rbudouble","email":"rb-pmu-lou2@example.com"}]'::jsonb);
    out := out || 'doubles: two records of one person: ' || pg_temp.rb_ok(c1 <> c2 and exists (select 1 from public.lockedon_records where lockedon_id = 'RBU30' and contact_id = c2)) || '; ';
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBU30","status":"Rb prospect","address":"9461 Rbmap Street, Rbvale","name":"Lou Rbudouble","email":"rb-pmu-lou2@example.com","phone":"021 000 0611","client_id":"RBUC30","dnc":"Yes"}]'::jsonb);
    j3 := public.agent_double_get('person', c1, c2); out := out || 'doubles: LockedOn''s rows are among what it knows to move: ' || pg_temp.rb_ok(coalesce(j3->>'stop', '') = '') || '; ';
    j3 := public.agent_person_double_join(c1, c2, j3->>'seen');
    out := out || 'doubles: joined, the mark is on the one kept, at every address of both: ' || pg_temp.rb_ok(j3->>'state' = 'joined' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and (select count(*) from public.crm_contact_methods where contact_id = c1) = 3) || '; ';
    out := out || 'doubles: and so is its LockedOn number, and only there: ' || pg_temp.rb_ok((select lockedon_client_id = 'RBUC30' from public.crm_contacts where id = c1) and (select lockedon_client_id is null from public.crm_contacts where id = c2)) || '; ';
    out := out || 'doubles: and LockedOn''s rows: ' || pg_temp.rb_ok(not exists (select 1 from public.lockedon_records where contact_id = c2) and exists (select 1 from public.lockedon_records where kind = 'property' and lockedon_id = 'RBU30' and contact_id = c1)) || '; ';
    perform public.agent_lockedon_undo((j2->>'run')::uuid);
    out := out || 'doubles: the import that brought the mark is undone after it, and the mark stays on them: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and (select lockedon_client_id is null from public.crm_contacts where id = c1)) || '; ';
    out := out || 'doubles: and is still known by the number and the phone it took back: ' || pg_temp.rb_ok(public.lockedon_flag('{"client_id":"RBUC30"}') = 'yes' and public.lockedon_flag('{"name":"Lou Rbudouble","phone":"021 000 0611"}') = 'yes') || '; ';
    perform public.agent_lockedon_lift(c1);
    out := out || 'doubles: taken off, what it closed on either opens: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 2') || '; ';
    -- a no of the newer one's own is theirs, not LockedOn's, on the one kept
    c3 := pg_temp.rb_lead('9462 Rbmap Street, Rbvale', 'Max Rbudouble', 'rb-pmu-max@example.com', null); c4 := pg_temp.rb_lead('9463 Rbmap Street, Rbvale', 'Max Rbudouble', 'rb-pmu-max2@example.com', null);
    insert into public.crm_property_links (contact_id, property_id, role, is_current) select c4, property_id, 'occupier', true from public.leads where place = '9462 Rbmap Street, Rbvale';
    perform public.agent_contact_save(c4, '{"consent":{"state":"opted_out","how":"On the phone","on":"2026-11-02"}}'); perform pg_temp.rb_feed('{"id":"RBUC31","name":"Max Rbudouble","email":"rb-pmu-max@example.com","dnc":true}');
    j3 := public.agent_double_get('person', c3, c4); perform public.agent_person_double_join(c3, c4, j3->>'seen'); perform public.agent_lockedon_lift(c3);
    out := out || 'doubles: the no the newer one gave stays when the mark is taken off: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) = 'active opted_out 2' and (select consent_source from public.crm_contacts where id = c3) = 'On the phone') || '; ';
  exception when others then out := out || 'DOUBLES OF A PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- the doubles page: somebody he is being asked about, joined with somebody nobody has marked
    perform pg_temp.rb_in('[{"n":1,"id":"RBU50","status":"Rb gone","address":"9480 Rbmap Street, Rbvale","name":"Una Rbumarked","phone":"021 000 0650","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU51","status":"Rb prospect","address":"9481 Rbmap Street, Rbvale","name":"Val Rbuasked","phone":"021 000 0650"}]'::jsonb);
    c1 := pg_temp.rb_at('9481 Rbmap Street, Rbvale'); c2 := pg_temp.rb_lead('9482 Rbmap Street, Rbvale', 'Val Rbuasked', 'rb-pmu-val@example.com', '021 000 0650');
    if c2 = c1 then   -- (one record already: a second one, beside it)
      insert into public.crm_contacts (kind, display_name, relationship) values ('person', 'Val Rbuasked', 'lead') returning id into c2; perform public.lead_method(c2, 'email', 'rb-pmu-val2@example.com', null, 'given', null, null);
      insert into public.crm_property_links (contact_id, property_id, role, is_current) select c2, property_id, 'occupier', true from public.leads where place = '9481 Rbmap Street, Rbvale'; end if;
    j3 := public.agent_double_get('person', c1, c2); j3 := public.agent_person_double_join(c1, c2, j3->>'seen');
    out := out || 'doubles: what comes across to somebody he is being asked about is closed too: ' || pg_temp.rb_ok(j3->>'state' = 'joined' and pg_temp.rb_p(c1) = 'active opted_out 0 check') || '; ';
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text; perform public.agent_lockedon_settle(rid, '{"same":false}');
    out := out || 'doubles: and opens again when he says it is not them: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'active unknown _' and pg_temp.rb_p(c1) <> 'active unknown 0' and not exists (select 1 from public.crm_contact_methods where contact_id = c1 and opted_out_at is not null)) || '; ';
  exception when others then out := out || 'DOUBLES OF SOMEBODY HE IS ASKED ABOUT WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- the doubles page: homes and goals
    j := pg_temp.rb_in('[{"n":1,"id":"RBU40","status":"Rb prospect","address":"9470 Rbmap Street, Rbvale","name":"Nat Rbuhome","email":"rb-pmu-natt@example.com"}]'::jsonb);
    l1 := (select id from public.leads where place = '9470 Rbmap Street, Rbvale'); p1 := (select property_id from public.leads where id = l1);
    select x.property_id into p2 from public.lead_property_for('9470 Rbmap Street') x; insert into public.leads (kind, place, property_id, contact_id) values ('seller', '9470 Rbmap Street', p2, (select contact_id from public.leads where id = l1)) returning id into l2;
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBU41","status":"Rb not a word","address":"9470 Rbmap Street, Rbother","name":"Oz Rbuwaits","email":"rb-pmu-oz@example.com","dnc":"Yes"}]'::jsonb);
    j3 := public.agent_double_get('home', p2, p1); j3 := public.agent_home_double_join(p2, p1, j3->>'seen');
    out := out || 'doubles: a home joined takes LockedOn''s row with it, and the question that named it: ' || pg_temp.rb_ok(j3->>'state' = 'joined' and (select property_id = p2 from public.lockedon_records where lockedon_id = 'RBU40') and not exists (select 1 from public.lockedon_records where asks::text like '%' || p1 || '%') and exists (select 1 from public.lockedon_records where lockedon_id = 'RBU41' and state = 'check' and fields->>'dnc' = 'true')) || '; ';
    j3 := pg_temp.rb_in('[{"n":1,"id":"RBU40","status":"Rb prospect","address":"9470 Rbmap St, Rbvale","name":"Nat Rbuhome","email":"rb-pmu-natt@example.com"}]'::jsonb);
    out := out || 'doubles: LockedOn going on writing the old address asks nothing, and makes nothing: ' || pg_temp.rb_ok(j3->'counts' = '{"here":1,"new":0,"check":0,"out":0}'::jsonb and (select count(*) from public.leads where place like '9470 Rbmap%') = 2) || case when j3->'counts' = '{"here":1,"new":0,"check":0,"out":0}'::jsonb then '' else ' ' || (j3->'rows')::text end || '; ';
    perform public.agent_lockedon_undo((j3->>'run')::uuid);
    j3 := public.agent_double_get('goal', l2, l1); 
    if j3->>'state' <> 'gone' and coalesce(j3->>'stop', '') = '' then j3 := public.agent_goal_double_join(l2, l1, j3->>'seen');
      out := out || 'doubles: a goal joined takes LockedOn''s row with it: ' || pg_temp.rb_ok(j3->>'state' = 'joined' and (select lead_id = l2 from public.lockedon_records where lockedon_id = 'RBU40')) || '; ';
    else out := out || 'THE TWO GOALS WERE NOT OFFERED; '; end if;
  exception when others then out := out || 'DOUBLES OF A HOME WENT WRONG (' || sqlerrm || '); '; end;

  -- @@5
  begin   -- N5. found by the random sequences
    -- what he says is not them stays said when he corrects their name
    perform pg_temp.rb_feed('{"id":"RBYC25","name":"Tam Rbytwentysix","email":"rby-sue@example.com","dnc":"Yes"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBY40","status":"Rb prospect","address":"9840 Rbmap Street, Rbvale","name":"Sue Rbytwentyfive","email":"rby-sue@example.com"}]'::jsonb); c1 := pg_temp.rb_at('9840 Rbmap Street, Rbvale');
    select id into rid from public.lockedon_records where kind = 'mark' and lockedon_id = c1::text and state = 'check'; perform public.agent_lockedon_settle(rid, '{"same":false}'); ok := rid is not null and pg_temp.rb_p(c1) = 'active unknown 1';
    perform public.agent_contact_save(c1, '{"name":"Una Rbytwentyseven"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBY40","status":"Rb prospect","address":"9840 Rbmap Street, Rbvale","name":"Una Rbytwentyseven","email":"rby-sue@example.com"}]'::jsonb);
    out := out || 'N5. somebody he said it is not, renamed: he is not asked again: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'active unknown 1') || '; ';
    perform public.agent_contact_save(c1, '{"name":"Tam Rbytwentysix"}');
    out := out || 'N5. renamed to the marked name, they are marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a marked row with somebody else's LockedOn number
    perform pg_temp.rb_in('[{"n":1,"id":"RBY41","status":"Rb prospect","address":"9841 Rbmap Street, Rbvale","name":"Vic Rbytwentyeight","email":"rby-vic@example.com","client_id":"RBYC28","dnc":"Yes"}]'::jsonb); c2 := pg_temp.rb_at('9841 Rbmap Street, Rbvale');
    c3 := pg_temp.rb_lead('9842 Rbmap Street, Rbvale', 'Wyn Rbytwentynine', null, '021 000 1829'); perform pg_temp.rb_in('[{"n":1,"id":"RBY42","status":"Rb gone","address":"9848 Rbmap Street, Rbvale","name":"Wyn Rbytwentynine","phone":"021 000 1829","client_id":"RBYC28","dnc":"Yes"}]'::jsonb);
    out := out || 'N5. a marked row under a number that is somebody else''s marks the one it names too: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched') || '; ';
    perform public.agent_lockedon_lift(c3, jsonb_array_length(public.agent_lockedon_mark(c3)->'waits')); ok := pg_temp.rb_p(c3) = 'active unknown 1'; perform pg_temp.rb_in('[{"n":1,"id":"RBY42","status":"Rb gone","address":"9848 Rbmap Street, Rbvale","name":"Wyn Rbytwentynine","phone":"021 000 1829","client_id":"RBYC28","dnc":"Yes"}]'::jsonb);
    out := out || 'N5. taken off that one, and given again for them: marked again: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a question about one email, and LockedOn gives another in its place
    c4 := pg_temp.rb_lead('9843 Rbmap Street, Rbvale', 'Xan Rbythirty', 'rby-xan@example.com', null); perform pg_temp.rb_feed('{"id":"RBYC31","name":"Yve Rbythirtyone","email":"rby-xan@example.com","dnc":"Yes"}'); perform pg_temp.rb_feed('{"id":"RBYC31","name":"Yve Rbythirtyone","email":"rby-yve@example.com"}');
    out := out || 'N5. a question about an email goes on when LockedOn gives another in its place: ' || pg_temp.rb_ok((select state = 'check' and fields->>'email' = 'rby-yve@example.com' and fields->'more'->'email' = '["rby-xan@example.com"]' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBYC31')) || '; ';
    out := out || 'N5. so the marked one is marked by the first of them still: ' || pg_temp.rb_ok(pg_temp.rb_p(pg_temp.rb_lead('9844 Rbmap Street, Rbvale', 'Yve Rbythirtyone', 'rby-xan@example.com', null)) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a number that is somebody's here, its mark for another name, and a row with the number and no name
    perform pg_temp.rb_in('[{"n":1,"id":"RBY45","status":"Rb prospect","address":"9845 Rbmap Street, Rbvale","name":"Abe Rbythirtytwo","client_id":"RBYC32"}]'::jsonb); c1 := pg_temp.rb_at('9845 Rbmap Street, Rbvale');
    perform pg_temp.rb_feed('{"id":"RBYC32","name":"Zed Rbythirtythree","phone":"021 000 1833","dnc":"Yes"}');
    ok := pg_temp.rb_p(c1) not like '%matched'; perform pg_temp.rb_in('[{"n":1,"id":"RBY46","status":"Rb gone","address":"9846 Rbmap Street, Rbvale","email":"rby-abe@example.com","client_id":"RBYC32"}]'::jsonb);
    out := out || 'N5. a row with the number and no name never marks the one who has it for another name''s mark: they are asked about: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'active opted_out 0 check') || '; ';
    out := out || 'N5. and the other name''s mark is still held by the phone it came with: ' || pg_temp.rb_ok(pg_temp.rb_p(pg_temp.rb_lead('9847 Rbmap Street, Rbvale', 'Zed Rbythirtythree', null, '021 000 1833')) = 'do_not_contact opted_out 0 matched') || '; ';
  exception when others then out := out || 'WHAT THE RANDOM SEQUENCES FOUND WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- N6. and more of them
    -- the same, and the row says do not contact itself, while a question about the other name waits on the number
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ50","status":"Rb prospect","address":"9850 Rbmap Street, Rbvale","name":"Bea Rbythirtyfour","client_id":"RBYC34"}]'::jsonb); c1 := pg_temp.rb_at('9850 Rbmap Street, Rbvale');
    perform pg_temp.rb_feed('{"id":"RBYC34","name":"Cy Rbythirtyfive","email":"rby-cy@example.com","dnc":"Yes"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBZ51","status":"Rb gone","email":"rby-cy@example.com","client_id":"RBYC34","dnc":"Yes"}]'::jsonb);
    out := out || 'N6. a marked row with the number and no name, when the number''s mark was another name''s: they are asked about, not marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_out 0 check' and (select state = 'check' and fields->>'dnc' = 'true' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBYC34')) || '; ';
    out := out || 'N6. and the other name''s mark is not lost: ' || pg_temp.rb_ok(pg_temp.rb_p(pg_temp.rb_lead('9852 Rbmap Street, Rbvale', 'Cy Rbythirtyfive', 'rby-cy@example.com', null)) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a mark for two people in one name waits in a home's row, and he takes it off one of them
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ53","status":"Rb prospect","address":"9853 Rbmap Street, Rbvale","name":"Dov Rbythirtysix","email":"rby-dov@example.com","phone":"021 000 1836"}]'::jsonb); c2 := pg_temp.rb_at('9853 Rbmap Street, Rbvale');
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ53","status":"Rb prospect","address":"9853 Rbmap Street, Rbvale","name":"Ada and Dov Rbythirtysix","email":"rby-ada@example.com","phone":"021 000 1836","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9855 Rbmap Street, Rbvale', 'Ada and Dov Rbythirtysix', null, '021 000 1836'); c3 := pg_temp.rb_lead('9854 Rbmap Street, Rbvale', 'Ada Rbythirtysix', 'rby-ada@example.com', null);
    ok := pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) not like '%matched'; perform public.agent_lockedon_lift(c3, jsonb_array_length(public.agent_lockedon_mark(c3)->'waits'));
    out := out || 'N6. a mark for two people taken off one, and off the row that waits: the other is marked: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c3) = 'active unknown 1' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    -- an email LockedOn gave, that he took off them; the mark comes for it; he puts it back
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ56","status":"Rb prospect","address":"9856 Rbmap Street, Rbvale","name":"Eli Rbythirtyseven","email":"rby-eli@example.com"}]'::jsonb); c1 := pg_temp.rb_at('9856 Rbmap Street, Rbvale');
    select id into rid from public.crm_contact_methods where contact_id = c1; perform public.agent_contact_method(c1, jsonb_build_object('remove', true, 'id', rid));
    perform pg_temp.rb_feed('{"id":"RBYC37","name":"Eli Rbythirtyseven","email":"rby-eli@example.com","dnc":"Yes"}'); ok := pg_temp.rb_p(c1) not like '%matched';
    select id into rid from public.crm_contact_changes where contact_id = c1 and what = 'method_remove' order by at desc limit 1; perform public.agent_person_change_undo(rid, true);
    out := out || 'N6. an email LockedOn gave, put back by his Undo after the mark came for it: marked: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- somebody marked joined to a record with no name: the name goes with them, and the mark comes off as it went on
    c2 := pg_temp.rb_lead('9857 Rbmap Street, Rbvale', 'Fay Rbythirtyeight', 'rby-fay@example.com', '021 000 1838'); perform pg_temp.rb_feed('{"id":"RBYC38","name":"Fay Rbythirtyeight","email":"rby-fay@example.com","phone":"021 000 1838","dnc":"Yes"}');
    c3 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","phone":"021 000 1838"}')->>'contact_id')::uuid; j := public.agent_double_get('person', c3, c2);
    ok := j->>'state' = 'ready' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched'; perform public.agent_person_double_join(c3, c2, j->>'seen'); ok := ok and pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched';
    perform public.agent_lockedon_lift(c3, jsonb_array_length(public.agent_lockedon_mark(c3)->'waits'));
    out := out || 'N6. somebody marked joined to a record with no name, and the mark taken off: open again: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c3) like 'active unknown %' and pg_temp.rb_p(c3) not like '% 0') || '; ';
  exception when others then out := out || 'MORE OF WHAT THE RANDOM SEQUENCES FOUND WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- N7. and the last of them
    -- a number whose mark is for one name, and a row that gives it to another, with an email of theirs, and says nothing of a mark
    perform pg_temp.rb_feed('{"id":"RBYC39","name":"Gus Rbythirtynine","email":"rby-gus@example.com","dnc":"Yes"}'); perform pg_temp.rb_feed('{"id":"RBYC39","name":"Hoa Rbyforty","email":"rby-hoa@example.com"}');
    out := out || 'N7. a marked number given to another name: that one''s email is no mark of theirs: ' || pg_temp.rb_ok(pg_temp.rb_p(pg_temp.rb_lead('9860 Rbmap Street, Rbvale', 'Hoa Rbyforty', 'rby-hoa@example.com', null)) = 'active unknown 1') || '; ';
    -- the mark waits in one name, and a row with no name brings its email with a LockedOn number: the number's mark is for that name
    perform pg_temp.rb_lead('9861 Rbmap Street, Rbvale', 'Ivo Rbyfortyone', null, '021 000 1841'); perform pg_temp.rb_in('[{"n":1,"id":"RBZ61","status":"Rb prospect","address":"9862 Rbmap Street, Rbvale","name":"Jo Rbyfortytwo","phone":"021 000 1841","more":{"email":["rby-jo@example.com"]},"dnc":"Yes"},{"n":2,"id":"RBZ62","status":"Rb prospect","address":"9863 Rbmap Street, Rbvale","email":"rby-jo@example.com","client_id":"RBYC42"}]'::jsonb);
    c4 := pg_temp.rb_at('9863 Rbmap Street, Rbvale'); perform public.agent_lead_close((select id from public.leads where contact_id = c4 and status = 'open'), 'other', ''); perform public.agent_person_archive(c4);
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ63","status":"Rb prospect","address":"9864 Rbmap Street, Rbvale","name":"Kit Rbyfortythree","client_id":"RBYC42"}]'::jsonb);
    out := out || 'N7. a number that got its mark by an email, with no name in the row, used under another name: asked about, not marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c4) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(pg_temp.rb_at('9864 Rbmap Street, Rbvale')) = 'active opted_out 0 check') || '; ';
    -- a mark for two people waits on a number; taken off one, the other is still marked by the email it came with
    c1 := pg_temp.rb_lead('9865 Rbmap Street, Rbvale', 'Lia Rbyfortyfour', 'rby-lia@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBZ65","status":"Rb prospect","address":"9866 Rbmap Street, Rbvale","name":"Lia and Max Rbyfortyfour","email":"rby-lia@example.com","phone":"021 000 1844","client_id":"RBYC44","dnc":"Yes"}]'::jsonb);
    c2 := pg_temp.rb_lead('9867 Rbmap Street, Rbvale', 'Max Rbyfortyfour', null, '021 000 1844'); ok := pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c1) not like '%matched';
    perform public.agent_lockedon_lift(c2, jsonb_array_length(public.agent_lockedon_mark(c2)->'waits'));
    out := out || 'N7. a mark for two people waits on a number, and is taken off one: the other is marked: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c2) = 'active unknown 1' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- the same when nobody is here for the other: the mark is held in their name, by the phone the first one has too
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ71","status":"Rb prospect","address":"9871 Rbmap Street, Rbvale","name":"Pia and Rex Rbyfortysix","phone":"021 000 1846","dnc":"Yes"}]'::jsonb); c4 := pg_temp.rb_lead('9872 Rbmap Street, Rbvale', 'Rex Rbyfortysix', null, '021 000 1846');
    perform public.agent_lockedon_lift(c4, jsonb_array_length(public.agent_lockedon_mark(c4)->'waits')); ok := pg_temp.rb_p(c4) = 'active unknown 1'; perform public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Pia Rbyfortysix","phone":"021 000 1846"}');
    out := out || 'N7. the same with nobody here for the other: met later with the phone they share, they are marked: ' || pg_temp.rb_ok(ok and pg_temp.rb_p((select id from public.crm_contacts where display_name = 'Pia Rbyfortysix')) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c4) = 'active unknown 1') || '; ';
    -- the same file again after the mark was taken off: LockedOn has said it again, and the question is not lost
    j := '[{"n":1,"id":"RBZ68","status":"Rb gone","address":"9868 Rbmap Street, Rbvale","name":"Nia and Oz Rbyfortyfive","email":"rby-nia@example.com","phone":"021 000 1845","client_id":"RBYC45","dnc":"Yes"},{"n":2,"id":"RBZ69","status":"Rb prospect","address":"9869 Rbmap Street, Rbvale","name":"Oz Rbyfortyfive","email":"rby-oz@example.com","phone":"021 000 1845","client_id":"RBYC45"}]'::jsonb;
    perform pg_temp.rb_in(j); c3 := pg_temp.rb_at('9869 Rbmap Street, Rbvale'); ok := pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched'; perform public.agent_lockedon_lift(c3, jsonb_array_length(public.agent_lockedon_mark(c3)->'waits')); ok := ok and pg_temp.rb_p(c3) = 'active unknown 2'; perform pg_temp.rb_in(j);
    out := out || 'N7. the same marked file again: the mark is back on them, and the question is not lost without a word: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched') || '; ';
  exception when others then out := out || 'THE LAST OF WHAT THE RANDOM SEQUENCES FOUND WENT WRONG (' || sqlerrm || '); '; end;
  -- @@6
  -- ── the fifth review: one rule for every mark (the table in 000_schema_reference.md), and each case that broke it ──
  begin   -- 1. a marked record with no name of its own fits nobody's name
    insert into public.crm_contacts (kind, display_name, relationship) values ('person', '', 'lead') returning id into c1; perform public.lead_method(c1, 'phone', '021 000 0700', null, 'given', null, null);
    perform public.lockedon_no_contact(c1, null, '{"name":"Ana Rbwone","phone":"021 000 0700"}');
    out := out || 'F1. somebody else in the family with the marked one''s phone is not marked by it: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Bob Rbwother","phone":"021 000 0700"}') is null) || '; ';
    out := out || 'F1. the marked one still is: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Ana Rbwone","phone":"021 000 0700"}') = 'yes') || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBW1","status":"Rb prospect","address":"9500 Rbmap Street, Rbvale","name":"Bob Rbwother","phone":"021 000 0700"}]'::jsonb);
    select id into rid from public.lockedon_records where lockedon_id = 'RBW1'; j2 := public.agent_lockedon_settle(rid, '{"person":"new"}');
    out := out || 'F1. nor when he says it is someone new: ' || pg_temp.rb_ok((select status = 'active' and marketing_consent <> 'opted_out' from public.crm_contacts where id = pg_temp.rb_at('9500 Rbmap Street, Rbvale')) and j2->'marked' = '[]'::jsonb) || '; ';
    -- a mark that came with no name, on somebody here: whoever else gives that number is asked about, never marked
    insert into public.crm_contacts (kind, display_name, relationship) values ('person', '', 'lead') returning id into c2; perform public.lead_method(c2, 'phone', '021 000 0701', null, 'given', null, null);
    perform public.lockedon_no_contact(c2, null, '{"phone":"021 000 0701"}');
    out := out || 'F1. a mark with no name at all, on somebody here, is asked about for anyone else: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cy Rbwthird","phone":"021 000 0701"}') = 'ask') || '; ';
  exception when others then out := out || 'A MARKED RECORD WITH NO NAME WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 2 and 4. the same marked row again, after he took the mark off; and another row that waits and says the same
    c1 := pg_temp.rb_lead('9501 Rbmap Street, Rbvale', 'Dee Rbwfour', 'rb-pmw-dee@example.com', '021 000 0702');
    req := '[{"n":1,"id":"RBW2","status":"Rb not a word","address":"9502 Rbmap Street, Rbvale","name":"Dee Rbwfour","email":"rb-pmw-dee@example.com","dnc":"Yes"}]'::jsonb;
    perform pg_temp.rb_in(req); select id into rid from public.lockedon_records where lockedon_id = 'RBW2';
    -- (she is certain, so she is marked at once, and the row waits for its word. A second one gives her email with no name)
    perform pg_temp.rb_in('[{"n":1,"id":"RBW3","status":"Rb not a word","address":"9503 Rbmap Street, Rbvale","email":"rb-pmw-dee@example.com","dnc":"Yes"}]'::jsonb); select id into rid2 from public.lockedon_records where lockedon_id = 'RBW3';
    j := public.agent_lockedon_mark(c1);
    out := out || 'F4. before he takes it off, her page names the row in To check that says the same: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and j->'waits' = '[{"address":"9503 Rbmap Street, Rbvale"}]'::jsonb) || '; ';
    begin perform public.agent_lockedon_lift(c1); out := out || 'TAKEN OFF WITHOUT A WORD; '; exception when others then out := out || 'F4. it is not taken off until he has been told of it: ' || pg_temp.rb_ok(sqlerrm like 'What waits in To check about them has changed%' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; '; end;
    j := public.agent_lockedon_lift(c1, 1);
    out := out || 'F4. taken off for both: hers opens, and the row waits on for its word, with no mark: ' || pg_temp.rb_ok(j->>'waiting' = '1' and pg_temp.rb_p(c1) = 'active unknown 2' and (select state = 'check' and not fields ? 'dnc' from public.lockedon_records where id = rid2)) || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBW4","status":"Rb prospect","address":"9501 Rbmap Street, Rbvale","name":"Dee Rbwfour","email":"rb-pmw-dee@example.com"}]'::jsonb); perform pg_temp.rb_feed('{"id":"RBWC4","name":"Dee Rbwfour","email":"rb-pmw-dee@example.com"}');
    out := out || 'F4. and a file and a message with no marks leave it off: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 2') || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBW3","status":"Rb not a word","address":"9503 Rbmap Street, Rbvale","email":"rb-pmw-dee@example.com","dnc":"Yes"}]'::jsonb);
    out := out || 'F2. the same marked row again: the mark is on the row that waits, not nowhere: ' || pg_temp.rb_ok(j->'rows'->0->>'dnc' = 'waits' and (select fields->>'dnc' = 'true' from public.lockedon_records where id = rid2)) || '; ';
    j := pg_temp.rb_in(req);
    out := out || 'F2. and one that names her is on her again: ' || pg_temp.rb_ok(j->'rows'->0->>'dnc' = 'carried' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a LockedOn number that waits, marked: it waits on for whose it is, and the same message again marks it again
    c2 := pg_temp.rb_lead('9504 Rbmap Street, Rbvale', 'Eli Rbwfive', 'rb-pmw-eli@example.com', '021 000 0703'); perform pg_temp.rb_feed('{"id":"RBWC5","name":"Eli Rbwfive","email":"rb-pmw-eli@example.com","dnc":true}');
    perform pg_temp.rb_feed('{"id":"RBWC6","phone":"021 000 0703","dnc":true}'); n := jsonb_array_length(public.agent_lockedon_mark(c2)->'waits'); perform public.agent_lockedon_lift(c2, 1);
    out := out || 'F4. a LockedOn number that waited with a mark waits on without it: ' || pg_temp.rb_ok(n = 1 and pg_temp.rb_p(c2) = 'active unknown 2' and (select state = 'check' and not fields ? 'dnc' and reason not like '%do not contact%' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC6')) || '; ';
    perform pg_temp.rb_feed('{"id":"RBWC6","phone":"021 000 0703","dnc":true}');
    out := out || 'F4. and is marked again when LockedOn says so again: ' || pg_temp.rb_ok((select state = 'check' and fields->>'dnc' = 'true' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC6')) || '; ';
  exception when others then out := out || 'A MARK SAID AGAIN AFTER IT WAS TAKEN OFF WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. a couple saved here under one name
    c1 := pg_temp.rb_lead('9510 Rbmap Street, Rbvale', 'Ana and Ben Rbwsix', 'rb-pmw-ab@example.com', null);
    j := pg_temp.rb_in('[{"n":1,"id":"RBW10","status":"Rb gone","address":"9511 Rbmap Street, Rbvale","name":"Ben & Ana Rbwsix","dnc":"Yes"},{"n":2,"id":"RBW11","status":"Rb gone","address":"9512 Rbmap Street, Rbvale","name":"Ana Rbwsix","dnc":"Yes"},{"n":3,"id":"RBW12","status":"Rb gone","address":"9515 Rbmap Street, Rbvale","name":"Ben Rbwsix","dnc":"Yes"}]'::jsonb);
    out := out || 'F3. a mark with only the couple''s name, or either of them, is asked about, not lost: ' || pg_temp.rb_ok(j->'marks' = '{"found":3,"carried":0,"waits":0,"asks":3,"kept":0,"none":0}'::jsonb) || '; ';
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'name' = 'Ben & Ana Rbwsix';
    out := out || 'F3. with the couple there to pick, ticked: ' || pg_temp.rb_ok(jsonb_array_length(j2->'asks'->0->'options') = 1 and j2->'asks'->0->'options'->0->>'id' = c1::text and (j2->'asks'->0->'options'->0->>'likely')::boolean) || '; ';
    j := public.agent_lockedon_settle((j2->>'id')::uuid, jsonb_build_object('mark', jsonb_build_array(c1)));
    out := out || 'F3. and marked when he says so, and it says who: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and j->'marked' = '["Ana and Ben Rbwsix"]'::jsonb) || '; ';
    -- with a LockedOn number that is theirs here
    c2 := pg_temp.rb_lead('9513 Rbmap Street, Rbvale', 'Cat and Dan Rbwseven', 'rb-pmw-cd@example.com', null); update public.crm_contacts set lockedon_client_id = 'RBWC7' where id = c2;
    perform pg_temp.rb_feed('{"id":"RBWC7","name":"Dan and Cat Rbwseven","dnc":true}');
    out := out || 'F3. a couple known by their LockedOn number, whichever is named first, is certain: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    -- and with one nobody here has
    c3 := pg_temp.rb_lead('9514 Rbmap Street, Rbvale', 'Eve and Fay Rbweight', null, null); perform pg_temp.rb_feed('{"id":"RBWC8","name":"Eve and Fay Rbweight","dnc":true}');
    out := out || 'F3. by a number nobody here has, it is asked about: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) like 'active unknown%' and (select state = 'check' and fields->>'dnc' = 'true' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC8')) || '; ';
  exception when others then out := out || 'A COUPLE UNDER ONE NAME WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 5. nobody is marked without a word: before he taps, and in the answer
    perform pg_temp.rb_in('[{"n":1,"id":"RBW20","status":"Rb gone","address":"9520 Rbmap Street, Rbvale","name":"Gus Rbwnine","email":"rb-pmw-gus@example.com","dnc":"Yes"}]'::jsonb);
    c1 := pg_temp.rb_lead('9521 Rbmap Street, Rbvale', 'Gus Rbwnine', null, '021 000 0705'); c2 := pg_temp.rb_lead('9522 Rbmap Street, Rbvale', 'Hal Rbwnine', null, '021 000 0705');
    perform pg_temp.rb_feed('{"id":"RBWC9","name":"Gus and Hal Rbwnine","email":"rb-pmw-gus@example.com","phone":"021 000 0705"}');
    select q into j from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'client' and q->'fields'->>'name' = 'Gus and Hal Rbwnine';
    out := out || 'F5. a waiting row with no mark says which of those to pick the mark would go on: ' || pg_temp.rb_ok(not (j->'fields') ? 'dnc' and pg_temp.rb_p(c1) = 'active unknown 1' and (select bool_and((o->>'dnc')::boolean = (o->>'id' = c1::text)) and count(*) >= 2 from jsonb_array_elements(j->'asks'->0->'options') o)) || '; ';
    j2 := public.agent_lockedon_settle((j->>'id')::uuid, jsonb_build_object('person', c1));
    out := out || 'F5. and his answer says it did: ' || pg_temp.rb_ok(j2->'marked' = '["Gus Rbwnine"]'::jsonb and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- Keep just yours, on a row whose person is somebody else here
    c3 := pg_temp.rb_lead('9523 Rbmap Street, Rbvale', 'Ida Rbwten', 'rb-pmw-ida@example.com', null); c4 := pg_temp.rb_lead('9524 Rbmap Street, Rbvale', 'Jim Rbweleven', 'rb-pmw-jim@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW21","status":"Rb prospect","address":"9523 Rbmap Street, Rbvale","name":"Jim Rbweleven","email":"rb-pmw-jim@example.com","client_id":"RBWC10"}]'::jsonb); select id into rid from public.lockedon_records where lockedon_id = 'RBW21';
    select (q->>'says')::boolean into ok from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'id' = rid::text; out := out || 'F5. a row nobody has marked says nothing of it: ' || pg_temp.rb_ok(not ok) || '; ';
    -- (a mark for his number, that nobody could be told was his: it is his only by this row)
    perform public.lockedon_mark_hold('RBWC10', null, null, null, null);
    select (q->>'says')::boolean into ok from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'id' = rid::text;
    j2 := public.agent_lockedon_settle(rid, '{"other":"skip"}');
    out := out || 'F5. Keep just yours: the row said do not contact before, and the answer names whoever it marked: ' || pg_temp.rb_ok(ok and j2->'marked' = '["Jim Rbweleven"]'::jsonb and pg_temp.rb_p(c4) like 'do_not_contact%' and pg_temp.rb_p(c3) like 'active%') || '; ';
  exception when others then out := out || 'MARKED WITHOUT A WORD WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 8. their own no to emails, and the phone the mark closed
    c1 := pg_temp.rb_lead('9530 Rbmap Street, Rbvale', 'Kit Rbwtwelve', 'rb-pmw-kit@example.com', '021 000 0706'); perform public.agent_contact_save(c1, '{"consent":{"state":"opted_out","how":"By letter","on":"2026-11-02"}}');
    perform pg_temp.rb_feed('{"id":"RBWC11","name":"Kit Rbwtwelve","email":"rb-pmw-kit@example.com","dnc":true}'); x := pg_temp.rb_p(c1); j := public.agent_lockedon_mark(c1); j2 := public.agent_lockedon_lift(c1);
    out := out || 'F8. their own no to emails: the phone the mark closed opens, and their no stays theirs: ' || pg_temp.rb_ok(x = 'do_not_contact opted_out 0 matched' and j->>'own' = 'true' and j->>'ways' = '2' and j2->>'ways' = '2' and pg_temp.rb_p(c1) = 'active opted_out 2' and (select consent_source from public.crm_contacts where id = c1) = 'By letter') || '; ';
  exception when others then out := out || 'THEIR OWN NO WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- 9. a yes he records while the mark is on: the mark wins, and he is told so, by whichever road
    c1 := pg_temp.rb_lead('9540 Rbmap Street, Rbvale', 'Lea Rbwthirteen', 'rb-pmw-lea@example.com', '021 000 0707'); perform pg_temp.rb_feed('{"id":"RBWC12","name":"Lea Rbwthirteen","email":"rb-pmw-lea@example.com","dnc":true}'); select id into rid from public.crm_contact_methods where contact_id = c1 and kind = 'email';
    begin perform public.agent_contact_save(c1, '{"consent":{"state":"opted_in","how":"On the phone","on":"2026-12-02"}}'); out := out || 'A YES WAS SAVED UNDER A MARK; '; exception when others then out := out || 'F9. a yes while the mark is on is refused, and says how to take it off: ' || pg_temp.rb_ok(sqlerrm like 'LockedOn says do not contact them, and that wins. Take it off first%') || '; '; end;
    begin perform public.agent_contact_method(c1, jsonb_build_object('opt_out', jsonb_build_object('id', rid, 'on', false))); out := out || 'ONE ADDRESS WAS OPENED UNDER A MARK; '; exception when others then out := out || 'F9. so is opening one address: ' || pg_temp.rb_ok(sqlerrm like 'LockedOn says do not contact them%') || '; '; end;
    select id into rid2 from public.crm_contact_changes where contact_id = c1 and what = 'consent' order by at desc, id limit 1;
    begin perform public.agent_person_change_undo(rid2, false); out := out || 'A MARK WAS UNDONE FROM THE HISTORY; '; exception when others then out := out || 'F9. and Undo beside it in their history: ' || pg_temp.rb_ok(sqlerrm like 'LockedOn says do not contact them%') || '; '; end;
    perform public.agent_lockedon_lift(c1); perform public.agent_contact_save(c1, '{"consent":{"state":"opted_in","how":"On the phone","on":"2026-12-02"}}'); perform pg_temp.rb_feed('{"id":"RBWC12","name":"Lea Rbwthirteen","email":"rb-pmw-lea@example.com"}');
    out := out || 'F9. taken off first, the yes is saved, and a message that says nothing of a mark leaves it: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_in 2') || '; ';
  exception when others then out := out || 'A YES UNDER A MARK WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- what checking every function against the table found besides
    insert into public.crm_contacts (kind, display_name, relationship, lockedon_client_id) values ('person', '', 'lead', 'RBWC20') returning id into c1; perform public.lead_method(c1, 'email', 'rb-pmw-noname@example.com', null, 'given', null, null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW30","status":"Rb prospect","address":"9550 Rbmap Street, Rbvale","name":"Mel Rbwtwenty","email":"rb-pmw-noname@example.com","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_feed('{"id":"RBWC20","email":"rb-pmw-noname@example.com"}');
    out := out || 'T1. somebody here with no name, whom he is being asked about, is not marked by a message about them that says nothing: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1' and (select state = 'check' and fields->>'dnc' = 'true' from public.lockedon_records where lockedon_id = 'RBW30')) || '; ';
    -- a mark that is only a name is anybody's of that name: taken off one of them, it is still kept for another
    c2 := pg_temp.rb_lead('9551 Rbmap Street, Rbvale', 'Ned Rbwtwentyone', 'rb-pmw-ned@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC21","name":"Ned Rbwtwentyone","email":"rb-pmw-ned@example.com","dnc":true}');
    perform public.lockedon_mark_own('{"name":"Ned Rbwtwentyone"}', now(), 'feed', 'held'); perform public.agent_lockedon_lift(c2);
    out := out || 'T2. taken off one person, a mark with only that name still asks about another, and never about them again: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Ned Rbwtwentyone"}') = 'ask' and public.lockedon_would('{"name":"Ned Rbwtwentyone"}', c2) is null) || '; ';
    -- two people in one name, and he says it is only the one
    c3 := pg_temp.rb_lead('9552 Rbmap Street, Rbvale', 'Oli Rbwtwentytwo', 'rb-pmw-oli@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC22","name":"Oli and Pam Rbwtwentytwo","email":"rb-pmw-oli@example.com","dnc":true}');
    select id into rid from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC22'; perform public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c3)));
    out := out || 'T3. a mark for two that he says is one of them is not the other''s: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) like 'do_not_contact%' and public.lockedon_flag('{"name":"Pam Rbwtwentytwo","email":"rb-pmw-oli@example.com"}') is distinct from 'yes') || '; ';
    -- a row with an email and no name, waiting for its word, when a mark comes for that email
    perform pg_temp.rb_in('[{"n":1,"id":"RBW31","status":"Rb not a word","address":"9553 Rbmap Street, Rbvale","email":"rb-pmw-quin@example.com"}]'::jsonb); perform pg_temp.rb_in('[{"n":1,"id":"RBW32","status":"Rb gone","address":"9554 Rbmap Street, Rbvale","name":"Quin Rbwtwentythree","email":"rb-pmw-quin@example.com","dnc":"Yes"}]'::jsonb);
    select id into rid2 from public.lockedon_records where lockedon_id = 'RBW31'; select q into j from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'id' = rid2::text;
    j2 := public.agent_lockedon_settle(rid2, '{"stage":"lead"}');
    out := out || 'T4. a row with no name says do not contact too, before he answers: ' || pg_temp.rb_ok((j->>'says')::boolean and not (j->'fields') ? 'dnc' and jsonb_array_length(j2->'marked') = 1) || '; ';
  exception when others then out := out || 'THE CASES BESIDES WENT WRONG (' || sqlerrm || '); '; end;

  -- @@7
  begin   -- a mark taken off goes from all that it was held by, an email or number they do not have here too, and nobody else's goes with it
    perform pg_temp.rb_in('[{"n":1,"id":"RBW40","status":"Rb gone","address":"9560 Rbmap Street, Rbvale","name":"Rae Rbwthirty","email":"rb-pmw-rae@example.com","phone":"021 000 0710","client_id":"RBWC40","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW41","status":"Rb prospect","address":"9561 Rbmap Street, Rbvale","name":"Rae Rbwthirty","email":"rb-pmw-rae@example.com"}]'::jsonb); c1 := pg_temp.rb_at('9561 Rbmap Street, Rbvale'); x := pg_temp.rb_p(c1); perform public.agent_lockedon_lift(c1);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW41","status":"Rb prospect","address":"9561 Rbmap Street, Rbvale","name":"Rae Rbwthirty","email":"rb-pmw-rae@example.com","phone":"021 000 0710","client_id":"RBWC40"}]'::jsonb);
    out := out || 'L1. the LockedOn number and the phone their mark came with do not put it back: ' || pg_temp.rb_ok(x like 'do_not_contact%' and pg_temp.rb_p(c1) like 'active unknown%' and not exists (select 1 from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC40' and fields ? 'dnc')) || '; ';
    -- two people with one phone, each with a mark
    perform pg_temp.rb_in('[{"n":1,"id":"RBW42","status":"Rb gone","address":"9562 Rbmap Street, Rbvale","name":"Sam Rbwthirtyone","email":"rb-pmw-sam@example.com","phone":"021 000 0711","client_id":"RBWC41","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW43","status":"Rb prospect","address":"9563 Rbmap Street, Rbvale","name":"Tui Rbwthirtytwo","email":"rb-pmw-tui@example.com","dnc":"Yes"},{"n":2,"id":"RBW44","status":"Rb gone","address":"9564 Rbmap Street, Rbvale","name":"Tui Rbwthirtytwo","email":"rb-pmw-tui@example.com","phone":"021 000 0711","dnc":"Yes"}]'::jsonb);
    c2 := pg_temp.rb_at('9563 Rbmap Street, Rbvale'); x := pg_temp.rb_p(c2); perform public.agent_lockedon_lift(c2);
    out := out || 'L2. taken off one of two with the same phone, hers goes from it: ' || pg_temp.rb_ok(x like 'do_not_contact%' and public.lockedon_flag('{"name":"Tui Rbwthirtytwo","email":"rb-pmw-tui@example.com","phone":"021 000 0711"}') is distinct from 'yes') || '; ';
    out := out || 'L2. and his stays, by each thing it came with: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Sam Rbwthirtyone","phone":"021 000 0711"}') = 'yes' and public.lockedon_flag('{"name":"Sam Rbwthirtyone","email":"rb-pmw-sam@example.com"}') = 'yes' and public.lockedon_flag('{"client_id":"RBWC41"}') = 'yes') || '; ';
    -- LockedOn's number for him once came with her email and no name
    perform pg_temp.rb_in('[{"n":1,"id":"RBW45","status":"Rb gone","address":"9565 Rbmap Street, Rbvale","email":"rb-pmw-una@example.com","client_id":"RBWC41"}]'::jsonb); c3 := pg_temp.rb_lead('9566 Rbmap Street, Rbvale', 'Una Rbwthirtythree', 'rb-pmw-una@example.com', null);
    perform pg_temp.rb_feed('{"id":"RBWC42","name":"Una Rbwthirtythree","email":"rb-pmw-una@example.com","dnc":true}'); perform public.agent_lockedon_lift(c3);
    out := out || 'L3. a mark that has somebody else''s name anywhere is not taken off with hers: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) like 'active%' and public.lockedon_flag('{"client_id":"RBWC41"}') = 'yes' and public.lockedon_flag('{"name":"Sam Rbwthirtyone","email":"rb-pmw-sam@example.com"}') = 'yes') || '; ';
    -- the row that waits has an email that their mark came with, and they do not have here
    c4 := pg_temp.rb_lead('9567 Rbmap Street, Rbvale', 'Val Rbwthirtyfour', null, null);
    perform pg_temp.rb_feed('{"id":"RBWC43","name":"Val Rbwthirtyfour","email":"rb-pmw-val@example.com","dnc":true}'); select id into rid from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC43'; perform public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c4)));
    delete from public.crm_contact_methods where contact_id = c4;
    perform pg_temp.rb_in('[{"n":1,"id":"RBW46","status":"Rb not a word","address":"9568 Rbmap Street, Rbvale","name":"Val Rbwthirtyfour","email":"rb-pmw-val@example.com","dnc":"Yes"}]'::jsonb);
    out := out || 'L4. he is told of a waiting row with an email their mark came with: ' || pg_temp.rb_ok(jsonb_array_length(public.agent_lockedon_mark(c4)->'waits') = 1) || '; '; perform public.agent_lockedon_lift(c4, 1);
    -- (a mark with only their name, kept for another of that name, and a row that has their LockedOn number too)
    perform public.lockedon_mark_own('{"name":"Val Rbwthirtyfour"}', now(), 'feed', 'held');
    out := out || 'L5. not asked about for the name alone after that, with their LockedOn number beside it: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Val Rbwthirtyfour"}') = 'ask' and public.lockedon_would('{"name":"Val Rbwthirtyfour","client_id":"RBWC43"}', c4) is null) || '; ';
    -- LockedOn has somebody else on that number now, and a mark for them
    perform pg_temp.rb_feed('{"id":"RBWC43","name":"Val Rbwthirtyfour"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW47","status":"Rb gone","address":"9569 Rbmap Street, Rbvale","name":"Wes Rbwthirtyfive","email":"rb-pmw-wes@example.com","dnc":"Yes"}]'::jsonb); update public.crm_contacts set lockedon_client_id = null where id = c4; update public.lockedon_records set state = 'matched', contact_id = c4, fields = '{}' where kind = 'client' and lockedon_id = 'RBWC43';
    perform pg_temp.rb_feed('{"id":"RBWC43","name":"Wes Rbwthirtyfive","email":"rb-pmw-wes@example.com"}');
    out := out || 'L6. somebody else''s mark does not go on who had that LockedOn number before: ' || pg_temp.rb_ok(pg_temp.rb_p(c4) like 'active%' and public.lockedon_flag('{"client_id":"RBWC43"}') = 'yes') || '; ';
    -- somebody here with no name, and a row about them, by their LockedOn number, that has no name and the email of a mark that has one
    insert into public.crm_contacts (kind, display_name, relationship, lockedon_client_id) values ('person', '', 'lead', 'RBWC44') returning id into c1;
    perform pg_temp.rb_in('[{"n":1,"id":"RBW48","status":"Rb gone","address":"9570 Rbmap Street, Rbvale","name":"Xan Rbwthirtysix","email":"rb-pmw-xan@example.com","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_feed('{"id":"RBWC44","email":"rb-pmw-xan@example.com"}'); select r.id into rid from public.lockedon_records r where r.kind = 'mark' and r.lockedon_id = c1::text and r.state = 'check';
    out := out || 'L7. with no name on either, he is asked if it is them, and they are not marked: ' || pg_temp.rb_ok(rid is not null and pg_temp.rb_p(c1) like 'active opted_out 0 check%') || '; ';
    perform public.agent_lockedon_settle(rid, '{"same":false}'); perform pg_temp.rb_feed('{"id":"RBWC44","email":"rb-pmw-xan@example.com","phone":""}');
    out := out || 'L7. and not again once he has said it is not: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'active unknown%' and not exists (select 1 from public.lockedon_records r where r.kind = 'mark' and r.lockedon_id = c1::text)) || '; ';
    -- two marks with one phone, both in their name, and he has taken the phone off them since
    perform pg_temp.rb_in('[{"n":1,"id":"RBW49","status":"Rb gone","address":"9571 Rbmap Street, Rbvale","name":"Yan Rbwthirtyseven","phone":"021 000 0712","dnc":"Yes"}]'::jsonb); c2 := pg_temp.rb_lead('9572 Rbmap Street, Rbvale', 'Yan Rbwthirtyseven', null, '021 000 0712');
    perform pg_temp.rb_feed('{"id":"RBWC45","name":"Yan Rbwthirtyseven","phone":"021 000 0712","dnc":true}'); delete from public.crm_contact_methods where contact_id = c2; perform public.agent_lockedon_lift(c2);
    out := out || 'L8. taken off, neither puts it back by the phone he has taken off them: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Yan Rbwthirtyseven","phone":"021 000 0712"}') is distinct from 'yes') || '; ';
    -- a row with no mark, in another name, that he says is somebody marked: the other name is not a marked one
    c3 := pg_temp.rb_lead('9573 Rbmap Street, Rbvale', 'Zed Rbwthirtyeight', 'rb-pmw-zed@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC46","name":"Zed Rbwthirtyeight","email":"rb-pmw-zed@example.com","dnc":true}');
    perform pg_temp.rb_feed('{"id":"RBWC47","name":"Abe Rbwthirtynine","email":"rb-pmw-zed@example.com","phone":"021 000 0713"}'); select r.id into rid from public.lockedon_records r where r.kind = 'client' and r.lockedon_id = 'RBWC47'; perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c3)); x := pg_temp.rb_p(c3); perform public.agent_lockedon_lift(c3);
    out := out || 'L9. taken off, the other name is not left marked: ' || pg_temp.rb_ok(x like 'do_not_contact%' and public.lockedon_flag('{"name":"Abe Rbwthirtynine","email":"rb-pmw-zed@example.com","phone":"021 000 0713"}') is null) || '; ';
    -- a phone held for somebody else's mark first, that he then says is him too, and changes since
    perform pg_temp.rb_in('[{"n":1,"id":"RBW50","status":"Rb gone","address":"9574 Rbmap Street, Rbvale","name":"Bea Rbwforty","phone":"021 000 0714","dnc":"Yes"}]'::jsonb); c4 := pg_temp.rb_lead('9575 Rbmap Street, Rbvale', 'Cam Rbwfortyone', null, '021 000 0714');
    perform pg_temp.rb_feed('{"id":"RBWC48","name":"Cam Rbwfortyone","phone":"021 000 0714"}'); select r.id into rid from public.lockedon_records r where r.kind = 'mark' and r.lockedon_id = c4::text and r.state = 'check'; perform public.agent_lockedon_settle(rid, '{"same":true}'); delete from public.crm_contact_methods where contact_id = c4; perform public.agent_lockedon_lift(c4);
    out := out || 'L10. a phone he has changed since, kept for somebody else first, does not put it back, and the other''s stays: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cam Rbwfortyone","phone":"021 000 0714"}') is distinct from 'yes' and public.lockedon_flag('{"name":"Bea Rbwforty","phone":"021 000 0714"}') = 'yes') || '; ';
    -- one mark that is also somebody else's stays theirs, and is not put back on the one it was taken off, until LockedOn marks that one again
    c5 := pg_temp.rb_lead('9576 Rbmap Street, Rbvale', 'Benjamin Rbwfortytwo', 'rbw-ben42@example.com', null); c4 := pg_temp.rb_lead('9577 Rbmap Street, Rbvale', 'Ben Rbwfortytwo', null, null);
    perform pg_temp.rb_feed('{"id":"RBWC51","name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com","dnc":"Yes"}'); perform public.lockedon_person_fill(c4, '{"name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com"}'); x := (select k.status from public.crm_contacts k where k.id = c4); perform public.agent_lockedon_lift(c4);
    out := out || 'L11. one mark on two records, taken off one: the other keeps it, and the same row does not put it back: ' || pg_temp.rb_ok(x = 'do_not_contact' and public.lockedon_marked_by(c5) and public.lockedon_would('{"name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com"}', c4) is null and public.lockedon_would('{"name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com","dnc":"Yes"}', c4) = 'yes' and public.lockedon_flag('{"name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com"}') = 'yes') || '; ';
    c4 := pg_temp.rb_lead('9578 Rbmap Street, Rbvale', 'Dee Rbwfortythree', null, '021 000 0743'); perform pg_temp.rb_feed('{"id":"RBWC52","name":"Dee Rbwfortythree","phone":"021 000 0743"}');
    perform pg_temp.rb_feed('{"id":"RBWC52","name":"Moana Rbwfortyfour","email":"rbw-moana44@example.com","dnc":"Yes"}'); select r.id into rid from public.lockedon_records r where r.kind = 'client' and r.lockedon_id = 'RBWC52' and r.state = 'check'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW53","status":"Rb gone","address":"9579 Rbmap Street, Rbvale","name":"Dee Rbwfortythree","phone":"021 000 0743","client_id":"RBWC52","dnc":"Yes"}]'::jsonb); x := (select k.status from public.crm_contacts k where k.id = c4); perform public.agent_lockedon_lift(c4);
    out := out || 'L12. a LockedOn number that also has a mark for somebody else he left out does not put it back: ' || pg_temp.rb_ok(x = 'do_not_contact' and rid is not null and public.lockedon_would('{"email":"rbw-dee43@example.com","client_id":"RBWC52"}', c4) is null and public.lockedon_flag('{"name":"Moana Rbwfortyfour","email":"rbw-moana44@example.com"}') = 'yes') || '; ';
    perform pg_temp.rb_feed('{"id":"RBWC52","name":"Dee Rbwfortythree","phone":"021 000 0743"}');
    out := out || 'L12. nor does a later message on that number that says nothing of a mark: ' || pg_temp.rb_ok((select k.status from public.crm_contacts k where k.id = c4) = 'active' and public.lockedon_flag('{"name":"Moana Rbwfortyfour","email":"rbw-moana44@example.com"}') = 'yes') || '; ';
    perform pg_temp.rb_feed('{"id":"RBWC54","name":"Zac Rbwfortyfive","phone":"021 000 0745","dnc":"Yes"}'); perform pg_temp.rb_feed('{"id":"RBWC54","name":"Ana Rbwfortysix","email":"rbw-ana46@example.com","phone":"021 000 0746","dnc":"Yes"}');
    c4 := pg_temp.rb_lead('9580 Rbmap Street, Rbvale', 'Ana Rbwfortysix', 'rbw-ana46@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC55","name":"Ana Rbwfortysix","email":"rbw-ana46@example.com"}'); x := (select k.status from public.crm_contacts k where k.id = c4); perform public.agent_lockedon_lift(c4);
    out := out || 'L13. a phone her mark came with goes with it, though LockedOn had used the number on that mark for another: ' || pg_temp.rb_ok(x = 'do_not_contact' and public.lockedon_flag('{"name":"Ana Rbwfortysix","phone":"021 000 0746"}') is null and public.lockedon_flag('{"name":"Zac Rbwfortyfive","phone":"021 000 0745"}') = 'yes') || '; ';
    -- a LockedOn number that waited with a marked person, and is another's now
    c4 := pg_temp.rb_lead('9581 Rbmap Street, Rbvale', 'Ana Rbwfortyseven', 'rbw-ana47@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC57","name":"Ana Rbwfortyseven","email":"rbw-ana47@example.com","dnc":"Yes"}'); update public.crm_contacts set archived_at = now(), archived_by = 'rb' where id = c4;
    perform pg_temp.rb_feed('{"id":"RBWC56","name":"Ana Rbwfortyseven","email":"rbw-ana47@example.com"}'); ok := exists (select 1 from public.lockedon_records r where r.kind = 'client' and r.lockedon_id = 'RBWC56' and r.fields->>'dnc' = 'true');
    c5 := pg_temp.rb_lead('9582 Rbmap Street, Rbvale', 'Cal Rbwfortyeight', 'rbw-cal48@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC56","name":"Cal Rbwfortyeight","email":"rbw-cal48@example.com"}'); x := (select k.status from public.crm_contacts k where k.id = c5);
    out := out || 'L14. a number a marked person had, that is somebody of another name here now: not marked, and the mark is still theirs: ' || pg_temp.rb_ok(ok and x = 'active' and public.lockedon_marked_by(c4) and public.lockedon_flag('{"name":"Ana Rbwfortyseven","email":"rbw-ana47@example.com"}') = 'yes') || '; ';
    -- a LockedOn number one person here has, that a marked row under another name gives now
    c4 := pg_temp.rb_lead('9583 Rbmap Street, Rbvale', 'Ben Rbwfortynine', 'rbw-ben49@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC58","name":"Ben Rbwfortynine","email":"rbw-ben49@example.com"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW59","status":"Rb gone","address":"9584 Rbmap Street, Rbvale","name":"Eve Rbwfifty","email":"rbw-eve50@example.com","client_id":"RBWC58","dnc":"Yes"}]'::jsonb);
    out := out || 'L15. a marked row under another name, with the LockedOn number of somebody here: not put on them, and the mark is kept: ' || pg_temp.rb_ok((select k.status from public.crm_contacts k where k.id = c4) = 'active' and public.lockedon_flag('{"name":"Eve Rbwfifty","email":"rbw-eve50@example.com"}') = 'yes') || '; ';
    -- a mark that came with nobody's name, on a home somebody is named on later
    perform pg_temp.rb_in('[{"n":1,"id":"RBW60","status":"Rb odd word","address":"9585 Rbmap Street, Rbvale","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9586 Rbmap Street, Rbvale', 'Hana Rbwfiftyone', 'rbw-hana51@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW60","status":"Rb odd word","address":"9585 Rbmap Street, Rbvale","email":"rbw-hana51@example.com"}]'::jsonb);
    select r.id into rid from public.lockedon_records r where r.kind = 'property' and r.lockedon_id = 'RBW60' and r.fields->>'dnc' is distinct from 'true';
    out := out || 'L16. a mark with nobody''s name is not passed on to whoever that home gives an email for later: ' || pg_temp.rb_ok(rid is not null and (select k.status from public.crm_contacts k where k.id = c4) = 'active' and public.lockedon_flag('{"name":"Hana Rbwfiftyone","email":"rbw-hana51@example.com"}') is null) || '; ';
    -- a LockedOn number held for one person, that two more names come with after
    perform pg_temp.rb_in('[{"n":1,"id":"RBW61","status":"Rb gone","address":"9587 Rbmap Street, Rbvale","name":"Eve Rbwfiftytwo","client_id":"RBWC61","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9588 Rbmap Street, Rbvale', 'Ana Rbwfiftythree', 'rbw-ana53@example.com', null);
    perform pg_temp.rb_feed('{"id":"RBWC61","name":"Ana and Ben Rbwfiftythree","email":"rbw-ana53@example.com"}'); ok := exists (select 1 from public.lockedon_records r where r.lockedon_id = 'RBWC61' and r.state = 'check' and r.fields->>'dnc' = 'true');
    perform pg_temp.rb_feed('{"id":"RBWC61","name":"Cal Rbwfiftyfour"}');
    out := out || 'L17. a mark held by the LockedOn number alone stays there when two other names have come with the number: ' || pg_temp.rb_ok(ok and public.lockedon_flag('{"name":"Eve Rbwfiftytwo","client_id":"RBWC61"}') = 'yes') || '; ';
    -- (and when one of those names is left out, and their own mark is taken off)
    c4 := pg_temp.rb_lead('9589 Rbmap Street, Rbvale', 'Eve Rbwfiftyfive', 'rbw-eve55@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC63","name":"Eve Rbwfiftyfive","email":"rbw-eve55@example.com","dnc":"Yes"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW62","status":"Rb gone","address":"9590 Rbmap Street, Rbvale","name":"Cal Rbwfiftysix","client_id":"RBWC62","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_feed('{"id":"RBWC62","name":"Eve Rbwfiftyfive","email":"rbw-eve55@example.com"}'); select r.id into rid from public.lockedon_records r where r.lockedon_id = 'RBWC62' and r.state = 'check'; ok := rid is not null;
    begin perform public.agent_lockedon_settle(rid, '{"out":true}'); perform public.agent_lockedon_lift(c4); x := (public.lockedon_flag('{"name":"Cal Rbwfiftysix","client_id":"RBWC62"}') = 'yes' and public.lockedon_would('{"name":"Eve Rbwfiftyfive","email":"rbw-eve55@example.com"}', c4) is null)::text; raise exception 'RBUNDO'; exception when others then if sqlerrm <> 'RBUNDO' then x := sqlerrm; end if; end;
    n := (select count(*) from public.lockedon_waiting(c4)); perform public.agent_lockedon_lift(c4, n);
    out := out || 'L18. a mark held by the LockedOn number alone stays when a marked person came with that number after, and theirs is taken off: ' || pg_temp.rb_ok(ok and x = 'true') || '; ';
    out := out || 'L18. and the same while that row waits: ' || pg_temp.rb_ok(n = 1 and public.lockedon_flag('{"name":"Cal Rbwfiftysix","client_id":"RBWC62"}') = 'yes' and public.lockedon_would('{"name":"Eve Rbwfiftyfive","email":"rbw-eve55@example.com"}', c4) is null and not exists (select 1 from public.lockedon_waiting(c4))) || '; ';
    -- a row with nothing but a name, that he has said is somebody and that still waits for another answer
    c5 := pg_temp.rb_lead('9591 Rbmap Street, Rbvale', 'Kim Rbwfiftyseven', null, null); c4 := pg_temp.rb_lead('9592 Rbmap Street, Rbvale', 'Lou Rbwfiftyeight', null, null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW63","status":"Rb prospect","address":"9591 Rbmap Street, Rbvale","name":"Lou Rbwfiftyeight","dnc":"Yes"}]'::jsonb); select r.id into rid from public.lockedon_records r where r.lockedon_id = 'RBW63' and r.state = 'check';
    perform public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c4))); perform pg_temp.rb_in('[{"n":1,"id":"RBW63","status":"Rb prospect","address":"9591 Rbmap Street, Rbvale","name":"Lou Rbwfiftyeight","dnc":"Yes"}]'::jsonb);
    x := public.agent_lockedon_mark(c4)->>'waits'; begin perform public.agent_lockedon_lift(c4); ok := false; exception when others then ok := sqlerrm like 'What waits%'; end; perform public.agent_lockedon_lift(c4, 1);
    out := out || 'L19. a row that waits, and that he has said is them, is told of before he takes the mark off: ' || pg_temp.rb_ok(ok and x like '%Lou Rbwfiftyeight%' and not exists (select 1 from public.lockedon_records r where r.id = rid and r.fields->>'dnc' = 'true')) || '; ';
    -- a number held for one person, that LockedOn gives later with a marked person's email and no name
    perform pg_temp.rb_in('[{"n":1,"id":"RBW70","status":"Rb gone","address":"9593 Rbmap Street, Rbvale","name":"Cal Rbwfiftynine","client_id":"RBWC70","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9594 Rbmap Street, Rbvale', 'Ana Rbwsixty', 'rbw-ana60@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC71","name":"Ana Rbwsixty","email":"rbw-ana60@example.com","dnc":"Yes"}');
    perform pg_temp.rb_feed('{"id":"RBWC71","name":"Ana Rbwsixty","email":"rbw-ana60b@example.com"}'); perform pg_temp.rb_feed('{"id":"RBWC70","email":"rbw-ana60b@example.com"}'); perform public.agent_lockedon_lift(c4, (select count(*)::int from public.lockedon_waiting(c4)));
    out := out || 'L20. a number held for somebody else, that came with a marked person''s email once, stays held when theirs is taken off: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cal Rbwfiftynine","client_id":"RBWC70"}') = 'yes' and public.lockedon_would('{"name":"Ana Rbwsixty","email":"rbw-ana60@example.com"}', c4) is null) || '; ';
    -- somebody here with no name, marked by a phone that another mark came with too
    perform pg_temp.rb_in('[{"n":1,"id":"RBW72","status":"Rb gone","address":"9595 Rbmap Street, Rbvale","name":"Ben Rbwsixtyone","phone":"021 000 0761","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW73","status":"Rb prospect","address":"9596 Rbmap Street, Rbvale","email":"rbw-ana61@example.com","client_id":"RBWC73"}]'::jsonb); c4 := pg_temp.rb_at('9596 Rbmap Street, Rbvale');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW74","status":"Rb gone","address":"9597 Rbmap Street, Rbvale","name":"Ana Rbwsixtyone","phone":"021 000 0761","client_id":"RBWC73","dnc":"Yes"}]'::jsonb); x := (select k.status from public.crm_contacts k where k.id = c4);
    perform public.agent_lockedon_lift(c4, (select count(*)::int from public.lockedon_waiting(c4)));
    out := out || 'L21. a mark taken off somebody with no name leaves another name''s mark on that phone: ' || pg_temp.rb_ok(x = 'do_not_contact' and public.lockedon_flag('{"name":"Ben Rbwsixtyone","phone":"021 000 0761"}') = 'yes') || '; ';
    -- a marked couple waits on a number LockedOn then gives for somebody else it marks too
    c4 := pg_temp.rb_lead('9598 Rbmap Street, Rbvale', 'Ana Rbwsixtytwo', 'rbw-ana62@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC75","name":"Ana and Ben Rbwsixtytwo","email":"rbw-ana62@example.com","phone":"021 000 0762","dnc":"Yes"}');
    ok := exists (select 1 from public.lockedon_records r where r.lockedon_id = 'RBWC75' and r.state = 'check'); perform pg_temp.rb_feed('{"id":"RBWC75","name":"Cal Rbwsixtythree","email":"rbw-cal63@example.com","dnc":"Yes"}');
    out := out || 'L22. a couple''s mark that waited on a number is not written over by another marked name on it: ' || pg_temp.rb_ok(ok and exists (select 1 from public.lockedon_records r where r.state = 'check' and r.fields->>'dnc' = 'true' and r.fields->>'name' = 'Ana and Ben Rbwsixtytwo') and public.lockedon_flag('{"name":"Cal Rbwsixtythree","email":"rbw-cal63@example.com"}') = 'yes') || '; ';
    -- a number marked for one person, that comes with another's name and a mark, and that one is marked and lifted
    perform pg_temp.rb_in('[{"n":1,"id":"RBW76","status":"Rb gone","address":"9599 Rbmap Street, Rbvale","name":"Cal Rbwsixtyfour","client_id":"RBWC76","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9600 Rbmap Street, Rbvale', 'Dee Rbwsixtyfive', 'rbw-dee65@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBW77","status":"Rb gone","address":"9601 Rbmap Street, Rbvale","name":"Dee Rbwsixtyfive","email":"rbw-dee65@example.com","client_id":"RBWC76","dnc":"Yes"}]'::jsonb);
    x := (select k.status from public.crm_contacts k where k.id = c4); if x = 'do_not_contact' then perform public.agent_lockedon_lift(c4, (select count(*)::int from public.lockedon_waiting(c4))); end if;
    out := out || 'L23. a mark taken off somebody whom a LockedOn number came to later stays on that number for the one it was given for: ' || pg_temp.rb_ok(x = 'do_not_contact' and public.lockedon_flag('{"name":"Cal Rbwsixtyfour","client_id":"RBWC76"}') = 'yes' and public.lockedon_would('{"name":"Dee Rbwsixtyfive","email":"rbw-dee65@example.com","client_id":"RBWC76"}', c4) is null) || '; ';
    -- a marked row that waits, and an older one of the same person with a LockedOn number as well
    perform pg_temp.rb_in('[{"n":1,"id":"RBW80","status":"Rb odd word","address":"9602 Rbmap Street, Rbvale","name":"Cal Rbwsixtysix","dnc":"Yes"}]'::jsonb);
    j := public.agent_lockedon_check('{"said_at":"2020-01-01T00:00:00Z","words":{},"rows":[{"n":1,"id":"RBW80","status":"Rb odd word","address":"9602 Rbmap Street, Rbvale","name":"Cal Rbwsixtysix","client_id":"RBWC80","dnc":"Yes"}]}'::jsonb);
    perform public.agent_lockedon_import(jsonb_build_object('mark', j->>'mark') || '{"said_at":"2020-01-01T00:00:00Z","words":{},"rows":[{"n":1,"id":"RBW80","status":"Rb odd word","address":"9602 Rbmap Street, Rbvale","name":"Cal Rbwsixtysix","client_id":"RBWC80","dnc":"Yes"}]}'::jsonb);
    out := out || 'L24. the same marked name again, older, with a LockedOn number: the number is held too: ' || pg_temp.rb_ok(public.lockedon_flag('{"client_id":"RBWC80"}') = 'yes') || '; ';
    -- a marked question that waits, and the same number again with less, or with another phone
    c4 := pg_temp.rb_lead('9603 Rbmap Street, Rbvale', 'Cal Rbwsixtyseven', null, null); perform pg_temp.rb_feed('{"id":"RBWC81","name":"Cal Rbwsixtyseven","phone":"021 000 0767","dnc":"Yes"}'); ok := exists (select 1 from public.lockedon_records r where r.lockedon_id = 'RBWC81' and r.state = 'check');
    perform pg_temp.rb_feed('{"id":"RBWC81","name":"Cal Rbwsixtyseven"}'); x := public.lockedon_flag('{"name":"Cal Rbwsixtyseven","phone":"021 000 0767"}'); perform pg_temp.rb_feed('{"id":"RBWC81","name":"Cal Rbwsixtyseven","phone":"021 000 0768"}');
    out := out || 'L25. a marked question keeps the phone it had, when LockedOn says less or another: ' || pg_temp.rb_ok(ok and x = 'yes' and public.lockedon_flag('{"name":"Cal Rbwsixtyseven","phone":"021 000 0767"}') = 'yes' and public.lockedon_flag('{"name":"Cal Rbwsixtyseven","phone":"021 000 0768"}') = 'yes') || '; ';
    -- a marked person joined to one of another name, and the mark taken off the one kept
    c5 := pg_temp.rb_lead('9605 Rbmap Street, Rbvale', 'Dee Rbwsixtynine', 'rbw-dee69@example.com', '021 000 0769'); c4 := pg_temp.rb_lead('9604 Rbmap Street, Rbvale', 'Eve Rbwsixtyeight', 'rbw-dee69@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW82","status":"Rb gone","address":"9606 Rbmap Street, Rbvale","name":"Dee Rbwsixtynine","phone":"021 000 0769","dnc":"Yes"}]'::jsonb); x := (select k.status from public.crm_contacts k where k.id = c5);
    j := public.agent_double_get('person', c4, c5); j := public.agent_person_double_join(c4, c5, j->>'seen'); ok := j->>'state' = 'joined' and public.lockedon_marked_by(c4); perform public.agent_lockedon_lift(c4, (select count(*)::int from public.lockedon_waiting(c4)));
    out := out || 'L26. a mark that came to them with a joined record goes, in that record''s name too, when he takes it off: ' || pg_temp.rb_ok(ok and x = 'do_not_contact' and public.lockedon_flag('{"name":"Dee Rbwsixtynine","phone":"021 000 0769"}') is null) || '; ';
    -- somebody with no name here, a waiting row with their LockedOn number that says the same and gives a phone kept for a couple, and the mark taken off both
    perform pg_temp.rb_feed('{"id":"RBWC83","name":"Fay and Gus Rbwseventy","phone":"021 000 0770","dnc":"Yes"}');
    c5 := pg_temp.rb_lead('9608 Rbmap Street, Rbvale', 'Hal Rbwseventyone', null, null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW84","status":"Rb prospect","address":"9608 Rbmap Street, Rbvale","name":"Fay Rbwseventy","phone":"021 000 0770","client_id":"RBWC84","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW83","status":"Rb prospect","address":"9607 Rbmap Street, Rbvale","email":"rbw-fay70@example.com","client_id":"RBWC84"}]'::jsonb);
    c4 := (select k.id from public.crm_contacts k where k.lockedon_client_id = 'RBWC84'); n := (select count(*) from public.lockedon_waiting(c4)); ok := public.lockedon_marked_by(c4) and n = 1; perform public.agent_lockedon_lift(c4, n);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW84","status":"Rb prospect","address":"9608 Rbmap Street, Rbvale","name":"Fay Rbwseventy","phone":"021 000 0770","client_id":"RBWC84"}]'::jsonb);
    out := out || 'L27. taken off them and a row that waited, it stays off by the phone that row gave, kept for a couple: ' || pg_temp.rb_ok(ok and not public.lockedon_marked_by(c4) and public.lockedon_flag('{"name":"Gus Rbwseventy","phone":"021 000 0770"}') = 'yes') || '; ';
  exception when others then out := out || 'ALL A MARK IS HELD BY WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- N8, more of it
    -- a marked question in two people's names about somebody met with no name, and its number comes again with no name: known by the phone once they are named
    c1 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","phone":"021 000 1872"}')->>'contact_id')::uuid; perform pg_temp.rb_feed('{"id":"RBYC72","name":"Wyn and Xan Rbyseventytwo","phone":"021 000 1872","dnc":"Yes"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBN109","status":"Rb prospect","address":"9909 Rbmap Street, Rbvale","email":"rby-wyn@example.com","client_id":"RBYC72","dnc":"Yes"}]'::jsonb); perform public.agent_contact_save(c1, '{"name":"Wyn Rbyseventytwo"}');
    out := out || 'N8. a marked question about somebody with no name, answered for somebody else: the phone it gave still knows them once they are named: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a question that said nothing of a mark, in two people's names, and a marked row for one of them with its number: the other is not marked by it
    c2 := pg_temp.rb_lead('9910 Rbmap Street, Rbvale', 'Yve Rbyseventythree', 'rby-yve@example.com', null); perform pg_temp.rb_feed('{"id":"RBYC73","name":"Yve and Zed Rbyseventythree","email":"rby-yve@example.com","phone":"021 000 1873"}');
    ok := (select state from public.lockedon_records where kind = 'client' and lockedon_id = 'RBYC73') = 'check'; perform pg_temp.rb_in('[{"n":1,"id":"RBN111","status":"Rb prospect","address":"9911 Rbmap Street, Rbvale","name":"Zed Rbyseventythree","client_id":"RBYC73","dnc":"Yes"}]'::jsonb);
    out := out || 'N8. a marked row for one of two people a question with no mark named: the other is not marked by it: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c2) = 'active unknown 1' and pg_temp.rb_p(pg_temp.rb_at('9911 Rbmap Street, Rbvale')) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a marked LockedOn number, and a row of its with an email and no name: the email is held in the marked one's name, so somebody of another name is not marked by it
    perform pg_temp.rb_feed('{"id":"RBYC74","name":"Abe Rbyseventyfour","phone":"021 000 1874","dnc":"Yes"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBN112","status":"Rb gone","address":"9912 Rbmap Street, Rbvale","email":"rby-abe@example.com","client_id":"RBYC74"}]'::jsonb);
    c1 := pg_temp.rb_lead('9913 Rbmap Street, Rbvale', 'Bea Rbyseventyfive', 'rby-abe@example.com', null); perform public.agent_contact_save(c1, '{"name":"Bea Rbyseventyfive"}'); ok := pg_temp.rb_p(c1) = 'active unknown 1'; perform public.agent_contact_save(c1, '{"name":"Abe Rbyseventyfour"}');
    x := 'email:' || public.lockedon_code('rby-abe@example.com');
    out := out || 'N8. a marked number gives an email with no name: it is held in the marked one''s name, not in nobody''s: ' || pg_temp.rb_ok((select fields->'nm' is not null and not fields ? 'any' from public.lockedon_records where lockedon_id = x) and ok and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a marked number, and a row of its for two other people that says nothing of a mark: undone, the mark does not go on those two
    perform pg_temp.rb_in('[{"n":1,"id":"RBN114","status":"Rb prospect","address":"9914 Rbmap Street, Rbvale","name":"Cid Rbyseventysix","phone":"021 000 1876","client_id":"RBYC76","dnc":"Yes"}]'::jsonb); c1 := pg_temp.rb_lead('9915 Rbmap Street, Rbvale', 'Dot and Eli Rbyseventyseven', 'rby-dot@example.com', '021 000 1877');
    j := pg_temp.rb_in('[{"n":1,"id":"RBN116","status":"Rb prospect","address":"9916 Rbmap Street, Rbvale","name":"Dot and Eli Rbyseventyseven","email":"rby-dot@example.com","phone":"021 000 1877","client_id":"RBYC76"}]'::jsonb); ok := j#>>'{rows,0,dnc}' = 'waits'; perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || 'N8. a row that only had a marked number, in two other people''s names, undone: they are not marked, and the marked one is: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'active unknown 2' and pg_temp.rb_p(pg_temp.rb_at('9914 Rbmap Street, Rbvale')) = 'do_not_contact opted_out 0 matched') || '; ';
  exception when others then out := out || 'MARKS A NUMBER LENT WENT WRONG (' || sqlerrm || '); '; end;
  -- @@8
  -- ── one marked row, more than one person or more than one way (the fifth review) ──
  begin
    -- M1. the row's email is on one record and its phone on another, and both have the name
    c1 := pg_temp.rb_lead('9701 Rbmap Street, Rbvale', 'Ana Rbxone', 'rbx-ana1@example.com', null); c2 := pg_temp.rb_lead('9702 Rbmap Street, Rbvale', 'Ana Rbxone', null, '021 000 1701');
    j := pg_temp.rb_in('[{"n":1,"id":"RBX1","status":"Rb gone","address":"9703 Rbmap Street, Rbvale","name":"Ana Rbxone","email":"rbx-ana1@example.com","phone":"021 000 1701","dnc":"Yes"}]'::jsonb);
    out := out || 'M1. two records of one name, one with the email and one with the phone, are both marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    out := out || 'M1. and the answer says both: ' || pg_temp.rb_ok(j->'rows'->0->'marked' = '["Ana Rbxone","Ana Rbxone"]'::jsonb and j->'marks'->>'carried' = '1') || '; ';
    -- only one of the names fits: the other is asked about
    c1 := pg_temp.rb_lead('9704 Rbmap Street, Rbvale', 'Ana Rbxtwo', 'rbx-ana2@example.com', null); c2 := pg_temp.rb_lead('9705 Rbmap Street, Rbvale', 'Ben Rbxthree', null, '021 000 1702');
    j2 := public.agent_lockedon_check(jsonb_build_object('said_at', now()) || '{"words":{"rb gone":"out"},"rows":[{"n":1,"id":"RBX2","status":"Rb gone","address":"9706 Rbmap Street, Rbvale","name":"Ana Rbxtwo","email":"rbx-ana2@example.com","phone":"021 000 1702","dnc":"Yes"}]}'::jsonb);
    j := pg_temp.rb_in('[{"n":1,"id":"RBX2","status":"Rb gone","address":"9706 Rbmap Street, Rbvale","name":"Ana Rbxtwo","email":"rbx-ana2@example.com","phone":"021 000 1702","dnc":"Yes"}]'::jsonb);
    out := out || 'M1. when only one of the names fits, that one is marked and the other is asked about: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'active opted_out 0 check') || '; ';
    out := out || 'M1. and the check list and the answer both name them: ' || pg_temp.rb_ok(j->'rows'->0->'asking' = '["Ben Rbxthree"]'::jsonb and j2->'rows'->0->'asking' = '["Ben Rbxthree"]'::jsonb) || '; ';
    -- and not them, said once, is not asked again
    select q.id into rid from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = c2::text; perform public.agent_lockedon_settle(rid, '{"same":false}');
    j := pg_temp.rb_in('[{"n":1,"id":"RBX2","status":"Rb gone","address":"9706 Rbmap Street, Rbvale","name":"Ana Rbxtwo","email":"rbx-ana2@example.com","phone":"021 000 1702","dnc":"Yes"}]'::jsonb);
    out := out || 'M1. and once he has said it is not them, the same row does not ask again: ' || pg_temp.rb_ok((select k.status = 'active' and k.marketing_consent is distinct from 'opted_out' from public.crm_contacts k where k.id = c2) and not exists (select 1 from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = c2::text and q.state <> 'out') and pg_temp.rb_p(c1) like 'do_not_contact%') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M2. a marked row with more than one number, or more than one email
    c1 := pg_temp.rb_lead('9707 Rbmap Street, Rbvale', 'Cal Rbxfour', null, '03 000 1703');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX3","status":"Rb gone","address":"9708 Rbmap Street, Rbvale","name":"Cal Rbxfour","phone":"021 000 1703","more":{"phone":["03 000 1703","021 000 1704"],"email":["rbx-cal4@example.com"]},"dnc":"Yes"}]'::jsonb);
    out := out || 'M2. a marked row finds the person here by its second number: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    out := out || 'M2. and every number and email in it is held: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cal Rbxfour","phone":"021 000 1703"}') = 'yes' and public.lockedon_flag('{"name":"Cal Rbxfour","phone":"+64 21 000 1704"}') = 'yes' and public.lockedon_flag('{"name":"Cal Rbxfour","email":"RBX-cal4@example.com"}') = 'yes') || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBX4","status":"Rb gone","address":"9709 Rbmap Street, Rbvale","name":"Dee Rbxfive","phone":"021 000 1705","more":{"phone":["03 000 1705"]},"dnc":"Yes"},{"n":2,"id":"RBX4b","status":"Rb gone","address":"9732 Rbmap Street, Rbvale","name":"Dee Rbxfivea","phone":"03 000 1715","dnc":"Yes"}]'::jsonb);
    out := out || 'M2. nobody here yet: they come in marked by the second number alone: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBX5","address":"9710 Rbmap Street, Rbvale","name":"Dee Rbxfive","phone":"03 000 1705"}') = 'do_not_contact opted_out') || '; ';
    out := out || 'M2. and a row with no mark whose second number is held comes in marked too: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBX6","address":"9711 Rbmap Street, Rbvale","name":"Dee Rbxfivea","phone":"021 000 1799","more":{"phone":["03 000 1715"]}}') = 'do_not_contact opted_out') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- an email of the message that an older one has more of than the row that waits
    c1 := pg_temp.rb_lead('9712 Rbmap Street, Rbvale', 'Eve Rbxsix', null, null); perform pg_temp.rb_feed('{"id":"RBXC6","name":"Eve Rbxsix","phone":"021 000 1706"}'); 
    perform pg_temp.rb_feed('{"id":"RBXC6","name":"Eve Rbxsix","email":"rbx-eve6@example.com","dnc":"Yes","said_at":"2020-01-01T00:00:00Z"}');
    out := out || 'M2. an older message with a mark, for a row that waits, is held by the email only it gave: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Eve Rbxsix","email":"rbx-eve6@example.com"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M4. LockedOn gives a number to somebody else
    perform pg_temp.rb_in('[{"n":1,"id":"RBX10","status":"Rb gone","address":"9713 Rbmap Street, Rbvale","name":"Fay Rbxseven","email":"rbx-fay7@example.com","client_id":"RBXC10","dnc":"Yes"}]'::jsonb);
    out := out || 'M4. a marked LockedOn number under another name asks, and under a name that fits is a mark: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Gus Rbxeight","client_id":"RBXC10"}') = 'ask' and public.lockedon_flag('{"name":"Fay Rbxseven","client_id":"RBXC10"}') = 'yes') || '; ';
    out := out || 'M4. somebody else brought in with it is asked about, not marked: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBX11","address":"9714 Rbmap Street, Rbvale","name":"Gus Rbxeight","email":"rbx-gus8@example.com","client_id":"RBXC10"}') = 'active opted_out' and pg_temp.rb_p(pg_temp.rb_at('9714 Rbmap Street, Rbvale')) = 'active opted_out 0 check') || '; ';
    out := out || 'M4. To check says it is the LockedOn number: ' || pg_temp.rb_ok((select q.reason from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = pg_temp.rb_at('9714 Rbmap Street, Rbvale')::text) like '%same LockedOn number, under another name') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- the property road: a couple's mark waits on a LockedOn number, and a home's row gives that number for somebody else it marks
    c1 := pg_temp.rb_lead('9715 Rbmap Street, Rbvale', 'Hal Rbxnine', 'rbx-hal9@example.com', null); perform pg_temp.rb_feed('{"id":"RBXC12","name":"Hal and Gil Rbxnine","email":"rbx-hal9@example.com","phone":"021 000 1709","dnc":"Yes"}'); ok := exists (select 1 from public.lockedon_records q where q.lockedon_id = 'RBXC12' and q.state = 'check');
    c2 := pg_temp.rb_lead('9716 Rbmap Street, Rbvale', 'Ivy Rbxten', 'rbx-ivy10@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBX12","status":"Rb prospect","address":"9716 Rbmap Street, Rbvale","name":"Ivy Rbxten","email":"rbx-ivy10@example.com","client_id":"RBXC12","dnc":"Yes"}]'::jsonb);
    out := out || 'M4. a couple''s mark that waited on a number is not written over by a home''s row for somebody else on it: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c2) like 'do_not_contact%' and exists (select 1 from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true' and q.fields->>'name' = 'Hal and Gil Rbxnine') and public.lockedon_flag('{"name":"Gil Rbxnine","phone":"021 000 1709"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- a marked question that waits on a number, and an older file that marks somebody else on it
    c1 := pg_temp.rb_lead('9717 Rbmap Street, Rbvale', 'Jo Rbxeleven', 'rbx-jo11@example.com', null); perform pg_temp.rb_feed('{"id":"RBXC13","name":"Jo and Lee Rbxeleven","email":"rbx-jo11@example.com","phone":"021 000 1711","dnc":"Yes"}'); select q.id into rid from public.lockedon_records q where q.lockedon_id = 'RBXC13' and q.state = 'check';
    c2 := pg_temp.rb_lead('9718 Rbmap Street, Rbvale', 'Kim Rbxtwelve', 'rbx-kim12@example.com', null);
    j2 := '{"said_at":"2020-01-01T00:00:00Z","words":{"rb gone":"out"},"rows":[{"n":1,"id":"RBX13","status":"Rb gone","address":"9718 Rbmap Street, Rbvale","name":"Kim Rbxtwelve","email":"rbx-kim12@example.com","client_id":"RBXC13","dnc":"Yes"}]}'::jsonb; j := public.agent_lockedon_check(j2); perform public.agent_lockedon_import(j2 || jsonb_build_object('mark', j->>'mark'));
    out := out || 'M4. a mark on somebody else with the number does not answer for the ones whose question waits on it: ' || pg_temp.rb_ok(rid is not null and pg_temp.rb_p(c2) like 'do_not_contact%' and exists (select 1 from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true' and q.fields->>'name' = 'Jo and Lee Rbxeleven') and public.lockedon_flag('{"name":"Lee Rbxeleven","phone":"021 000 1711"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a number marked for two people, taken off the one here, and then a row with the number, no name and no mark
    c1 := pg_temp.rb_lead('9732 Rbmap Street, Rbvale', 'Rae Rbxnineteen', null, '021 000 1719');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX60","status":"Rb gone","address":"9733 Rbmap Street, Rbvale","name":"Sid Rbxtwenty","client_id":"RBXC60","dnc":"Yes"}]'::jsonb); perform pg_temp.rb_in('[{"n":1,"id":"RBX61","status":"Rb prospect","address":"9732 Rbmap Street, Rbvale","name":"Rae Rbxnineteen","phone":"021 000 1719","client_id":"RBXC60","dnc":"Yes"}]'::jsonb); x := pg_temp.rb_p(c1);
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    perform pg_temp.rb_feed('{"id":"RBXC60","email":"rbx-rae19@example.com"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBX62","status":"Rb prospect","address":"9734 Rbmap Street, Rbvale","email":"rbx-rae19@example.com","client_id":"RBXC60"}]'::jsonb);
    out := out || 'M4. a mark on that number for somebody else does not come back on the one he took it off: ' || pg_temp.rb_ok(x like 'do_not_contact%' and (select k.status = 'active' and k.lockedon_client_id = 'RBXC60' from public.crm_contacts k where k.id = c1)) || '; ';
    out := out || 'M4. and it still holds for them: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Sid Rbxtwenty","client_id":"RBXC60"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) he left one name's question on a number out, and the same number then comes marked for somebody else, by an email somebody here has
    c1 := pg_temp.rb_lead('9735 Rbmap Street, Rbvale', 'Una Rbxtwentyone', 'rbx-una21@example.com', null); perform pg_temp.rb_feed('{"id":"RBXC61","name":"Vic Rbxtwentytwo","email":"rbx-una21@example.com","dnc":"Yes"}');
    select q.id into rid from public.lockedon_records q where q.lockedon_id = 'RBXC61' and q.state = 'check'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    c2 := pg_temp.rb_lead('9736 Rbmap Street, Rbvale', 'Wes Rbxtwentythree', 'rbx-wes23@example.com', null); perform pg_temp.rb_feed('{"id":"RBXC61","name":"Xan Rbxtwentyfour","email":"rbx-wes23@example.com","dnc":"Yes"}');
    out := out || 'M4. a number left out for one name still asks about a mark for another name on it: ' || pg_temp.rb_ok(rid is not null and exists (select 1 from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true' and q.fields->>'name' = 'Xan Rbxtwentyfour') and public.lockedon_flag('{"name":"Xan Rbxtwentyfour","client_id":"RBXC61"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a marked row with a second number somebody else here has, and he says it is not them: the second number is held as well
    perform pg_temp.rb_in('[{"n":1,"id":"RBX63","status":"Rb a word not chosen","address":"9738 Rbmap Street, Rbvale","name":"Zed Rbxtwentysix","email":"rbx-zed26@example.com","phone":"021 000 1726","client_id":"RBXC63","dnc":"Yes","more":{"phone":["021 000 1725"]}}]'::jsonb);
    c1 := pg_temp.rb_lead('9737 Rbmap Street, Rbvale', 'Yve Rbxtwentyfive', null, '021 000 1725'); select q.id into rid from public.lockedon_records q where q.state = 'check' and q.fields->>'name' = 'Zed Rbxtwentysix'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    perform pg_temp.rb_feed('{"id":"RBXC63","name":"Zed Rbxtwentysix","dnc":"Yes"}');
    out := out || 'M2. a second number of a marked row is held once he says it is not whoever has it here: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Zed Rbxtwentysix","phone":"021 000 1725"}') = 'yes' and pg_temp.rb_p(c1) not like 'do_not_contact%') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a marked row waits because its second number is somebody's here, and the next row with its LockedOn number leaves that number out
    c1 := pg_temp.rb_lead('9739 Rbmap Street, Rbvale', 'Abe Rbxtwentyseven', null, '021 000 1727');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX64","status":"Rb gone","address":"9740 Rbmap Street, Rbvale","name":"Bea Rbxtwentyeight","email":"rbx-bea28@example.com","client_id":"RBXC64","dnc":"Yes","more":{"phone":["021 000 1727"]}}]'::jsonb); ok := exists (select 1 from public.lockedon_records q where q.lockedon_id = 'RBXC64' and q.state = 'check');
    perform pg_temp.rb_feed('{"id":"RBXC64","email":"rbx-bea28@example.com"}');
    out := out || 'M2. a question about a second number is not lost to a later row that leaves the number out: ' || pg_temp.rb_ok(ok and exists (select 1 from public.lockedon_records q where q.lockedon_id = 'RBXC64' and q.state = 'check' and q.asks->0->'options' ? c1::text and q.fields->>'name' = 'Bea Rbxtwentyeight')) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) two marked rows share a second email, one of them with no name: taking the mark off one leaves the other's whole
    perform pg_temp.rb_in('[{"n":1,"id":"RBX65","status":"Rb prospect","address":"9741 Rbmap Street, Rbvale","name":"Cy Rbxtwentynine","email":"rbx-cy29@example.com","client_id":"RBXC65","dnc":"Yes","more":{"email":["rbx-both@example.com"]}}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX66","status":"Rb prospect","address":"9742 Rbmap Street, Rbvale","email":"rbx-noname30@example.com","dnc":"Yes","more":{"email":["rbx-both@example.com"]}}]'::jsonb);
    c1 := pg_temp.rb_at('9741 Rbmap Street, Rbvale'); c2 := pg_temp.rb_at('9742 Rbmap Street, Rbvale'); ok := public.lockedon_marks_of(c1) = array['RBXC65']; x := pg_temp.rb_p(c2);
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    out := out || 'M2. a mark with no name on somebody else is not taken off with this one''s, though they share a second email: ' || pg_temp.rb_ok(ok and x like 'do_not_contact%' and pg_temp.rb_p(c2) = x and pg_temp.rb_p(c1) like 'active%' and public.lockedon_flag('{"email":"rbx-both@example.com"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a LockedOn number that was somebody else's too: an email of theirs that also came marked with no name is not this one's
    perform pg_temp.rb_feed('{"id":"RBXC67","name":"Di Rbxthirtyone","email":"rbx-di31@example.com","dnc":"Yes"}'); c1 := pg_temp.rb_lead('9743 Rbmap Street, Rbvale', 'Flo Rbxthirtytwo', 'rbx-flo32@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX67","status":"Rb gone","address":"9744 Rbmap Street, Rbvale","name":"Flo Rbxthirtytwo","email":"rbx-flo32@example.com","client_id":"RBXC67","dnc":"Yes"}]'::jsonb); perform pg_temp.rb_feed('{"id":"RBXC68","email":"rbx-di31@example.com","dnc":"Yes"}'); x := pg_temp.rb_p(c1);
    ok := not public.lockedon_marks_of(c1) @> array['RBXC68']; perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    out := out || 'M4. a mark with no name, on an email of somebody else who had the same LockedOn number, stays when this one''s is taken off: ' || pg_temp.rb_ok(ok and x like 'do_not_contact%' and pg_temp.rb_p(c1) like 'active%' and public.lockedon_flag('{"client_id":"RBXC68"}') = 'yes' and public.lockedon_flag('{"email":"rbx-di31@example.com"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) taken off somebody by one email, and a row with no mark then gives that email and another that is marked under another name
    c1 := pg_temp.rb_lead('9745 Rbmap Street, Rbvale', 'Gil Rbxthirtythree', 'rbx-gil33@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBX69","status":"Rb gone","address":"9746 Rbmap Street, Rbvale","name":"Gil Rbxthirtythree","email":"rbx-gil33@example.com","client_id":"RBXC69","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1))); insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came) values ('client', 'email:' || public.lockedon_code('rbx-gil33@example.com'), '{"dnc":true,"any":true}', 'epoch', 'out', 'file');
    insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came) values ('mark', 'not:email:' || public.lockedon_code('rbx-gil33@example.com'), jsonb_build_object('who', jsonb_build_array(c1)), now(), 'out', 'file') on conflict (kind, lockedon_id) do nothing;
    perform pg_temp.rb_feed('{"id":"RBXC70","name":"Hana Rbxthirtyfour","email":"rbx-hana34@example.com","dnc":"Yes"}');
    j := '{"name":"Gil Rbxthirtythree","email":"rbx-gil33@example.com","client_id":"RBXC69","more":{"email":["rbx-hana34@example.com"]}}'::jsonb;
    out := out || 'M4. only a question is left for somebody it was taken off: it is asked, never marked: ' || pg_temp.rb_ok(public.lockedon_flag(j) = 'yes' and public.lockedon_would(j, c1) = 'ask' and public.lockedon_mark(j, null) ? 'off' and pg_temp.rb_p(c1) like 'active%') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a mark for one name on a LockedOn number goes on somebody of another name who has that number, and an Undo then takes them out
    perform pg_temp.rb_in('[{"n":1,"id":"RBX71","status":"Rb prospect","address":"9747 Rbmap Street, Rbvale","name":"Ike Rbxthirtyfive","email":"rbx-ike35@example.com","client_id":"RBXC71","dnc":"Yes"},{"n":2,"id":"RBX72","status":"Rb gone","address":"9748 Rbmap Street, Rbvale","name":"Joy Rbxthirtysix","client_id":"RBXC71","dnc":"Yes"}]'::jsonb);
    c1 := pg_temp.rb_at('9747 Rbmap Street, Rbvale'); ok := pg_temp.rb_p(c1) like 'do_not_contact%'; perform public.agent_lockedon_undo((select r.id from public.lockedon_runs r where r.undone_at is null order by r.n desc limit 1));
    out := out || 'M4. a LockedOn number keeps every name it was marked for, when the person it was on is taken out again: ' || pg_temp.rb_ok(ok and not exists (select 1 from public.crm_contacts c where c.id = c1) and public.lockedon_flag('{"name":"Joy Rbxthirtysix","client_id":"RBXC71"}') = 'yes' and public.lockedon_flag('{"name":"Ike Rbxthirtyfive","client_id":"RBXC71"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a couple's mark goes on somebody of neither name, by a LockedOn number that is marked and theirs: the couple's names stay on their numbers
    perform pg_temp.rb_in('[{"n":1,"id":"RBX73","status":"Rb prospect","address":"9749 Rbmap Street, Rbvale","name":"Kay Rbxthirtyseven","email":"rbx-kay37@example.com","client_id":"RBXC73","dnc":"Yes"}]'::jsonb); c1 := pg_temp.rb_at('9749 Rbmap Street, Rbvale');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX74","status":"Rb gone","address":"9750 Rbmap Street, Rbvale","name":"Lyn and Max Rbxthirtyeight","phone":"021 000 1738","client_id":"RBXC73","dnc":"Yes","more":{"phone":["021 000 1739"]}}]'::jsonb);
    out := out || 'M4. a couple''s mark that went on somebody of neither name still knows the couple by each number: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'do_not_contact%' and public.lockedon_flag('{"name":"Lyn Rbxthirtyeight","phone":"021 000 1738"}') = 'yes' and public.lockedon_flag('{"name":"Max Rbxthirtyeight","phone":"021 000 1739"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) taken off one record of somebody, and the email then goes on their other record, by a join; the email is held for somebody with no name
    perform pg_temp.rb_feed('{"id":"RBXC75","email":"rbx-nan42@example.com","dnc":"Yes"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX75","status":"Rb prospect","address":"9751 Rbmap Street, Rbvale","email":"rbx-noname41@example.com","dnc":"Yes","more":{"email":["rbx-nan42@example.com"]}}]'::jsonb);
    c1 := pg_temp.rb_lead('9752 Rbmap Street, Rbvale', 'Nan Rbxfortytwo', 'rbx-nan42@example.com', null); x := pg_temp.rb_p(c1); perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    c2 := pg_temp.rb_lead('9753 Rbmap Street, Rbvale', 'Nan Rbxfortytwo', null, null); insert into public.crm_contact_methods (contact_id, kind, value, source) select c2, m.kind, m.value, m.source from public.crm_contact_methods m where m.contact_id = c1;   -- (as a join brings it)
    out := out || 'M7. an email he took the mark off, on one record of somebody, does not mark their other record: ' || pg_temp.rb_ok(x like 'do_not_contact%' and c1 <> c2 and exists (select 1 from public.crm_contact_methods m where m.contact_id = c2) and pg_temp.rb_p(c2) like 'active%') || '; ';
    perform public.lockedon_carry(c1, c2);
    out := out || 'M7. and joined, it stays off the one kept: ' || pg_temp.rb_ok(public.lockedon_would('{"name":"Nan Rbxfortytwo","email":"rbx-nan42@example.com"}', c2) is null) || '; ';
    -- (a mark with only their name, taken off, and a row for two people that he says is them)
    c3 := pg_temp.rb_lead('9754 Rbmap Street, Rbvale', 'Oli Rbxfortythree', 'rbx-oli43@example.com', null); perform public.agent_lockedon_mark(c3);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX76","status":"Rb gone","address":"9755 Rbmap Street, Rbvale","name":"Oli Rbxfortythree","email":"rbx-oli43@example.com","dnc":"Yes"}]'::jsonb); perform public.agent_lockedon_lift(c3, (select count(*)::int from public.lockedon_waiting(c3)));
    perform public.lockedon_mark_own('{"name":"Oli Rbxfortythree"}', now(), 'file', 'held');
    out := out || 'M4. a couple''s row he says is them does not ask again by a name he has taken the mark off: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Oli Rbxfortythree"}') = 'ask' and public.lockedon_would('{"name":"Oli and Pat Rbxfortythree","client_id":"RBXC76"}', c3) is null) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) somebody here with no name, and a number held in a marked person's name: only he can say
    perform pg_temp.rb_feed('{"id":"RBXC77","name":"Quin Rbxfortyfour","phone":"021 000 1744","dnc":"Yes"}'); c1 := pg_temp.rb_lead('9756 Rbmap Street, Rbvale', 'Quin Rbxfortyfour', null, '021 000 1744'); x := pg_temp.rb_p(c1);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX78","status":"Rb prospect","address":"9757 Rbmap Street, Rbvale","email":"rbx-noname45@example.com","client_id":"RBXC78"}]'::jsonb); c2 := pg_temp.rb_at('9757 Rbmap Street, Rbvale');
    out := out || 'M7. a blank name is not a name that fits: ' || pg_temp.rb_ok(x like 'do_not_contact%' and pg_temp.rb_p(c2) like 'active%' and public.lockedon_would('{"phone":"021 000 1744"}', c2) is distinct from 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M5. a marked person archived and brought back
    c1 := pg_temp.rb_lead('9719 Rbmap Street, Rbvale', 'Lou Rbxthirteen', 'rbx-lou13@example.com', '021 000 1713'); perform public.agent_lockedon_mark(c1);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX20","status":"Rb gone","address":"9720 Rbmap Street, Rbvale","name":"Lou Rbxthirteen","email":"rbx-lou13@example.com","dnc":"Yes"}]'::jsonb); x := pg_temp.rb_p(c1);
    perform public.agent_lead_close((select l.id from public.leads l where l.place = '9719 Rbmap Street, Rbvale'), 'other', ''); perform public.agent_person_archive(c1); perform public.agent_person_restore(c1);
    out := out || 'M5. a marked person brought back from the archive is still do not contact: ' || pg_temp.rb_ok(x = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c1) = x and (select k.archived_at is null from public.crm_contacts k where k.id = c1)) || '; ';
    c2 := pg_temp.rb_lead('9721 Rbmap Street, Rbvale', 'Mia Rbxfourteen', 'rbx-mia14@example.com', null); perform public.agent_lead_close((select l.id from public.leads l where l.place = '9721 Rbmap Street, Rbvale'), 'other', ''); perform public.agent_person_archive(c2); perform public.agent_person_restore(c2);
    out := out || 'M5. and anyone else comes back active, as before: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) like 'active %1') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M6. his Undo of a removed number on a marked person
    c1 := pg_temp.rb_lead('9722 Rbmap Street, Rbvale', 'Ned Rbxfifteen', 'rbx-ned15@example.com', '021 000 1715'); select m.id into rid from public.crm_contact_methods m where m.contact_id = c1 and m.kind <> 'email';
    perform public.agent_contact_method(c1, jsonb_build_object('remove', true, 'id', rid)); select h.id into rid2 from public.crm_contact_changes h where h.contact_id = c1 and h.what = 'method_remove';
    perform pg_temp.rb_in('[{"n":1,"id":"RBX21","status":"Rb gone","address":"9723 Rbmap Street, Rbvale","name":"Ned Rbxfifteen","email":"rbx-ned15@example.com","dnc":"Yes"}]'::jsonb); perform public.agent_person_change_undo(rid2, false);
    out := out || 'M6. a number put back by Undo on a marked person comes back closed: ' || pg_temp.rb_ok((select count(*) = 2 and bool_and(m.opted_out_at is not null) from public.crm_contact_methods m where m.contact_id = c1 and m.kind in ('email', 'mobile', 'phone'))) || '; ';
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    out := out || 'M6. and opens with the rest when he takes the mark off: ' || pg_temp.rb_ok((select bool_and(m.opted_out_at is null) from public.crm_contact_methods m where m.contact_id = c1)) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M7. somebody added by hand, or an email added to them, that a held mark covers
    perform pg_temp.rb_in('[{"n":1,"id":"RBX30","status":"Rb gone","address":"9724 Rbmap Street, Rbvale","name":"Ola Rbxsixteen","email":"rbx-ola16@example.com","phone":"021 000 1716","dnc":"Yes"}]'::jsonb);
    c1 := pg_temp.rb_lead('9725 Rbmap Street, Rbvale', 'Ola Rbxsixteen', 'rbx-ola16@example.com', null); j := public.agent_lockedon_mark(c1);
    out := out || 'M7. somebody he adds with a marked email is added with emails off, and the page can say so: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and j->>'on' = 'true') || '; ';
    c2 := pg_temp.rb_lead('9726 Rbmap Street, Rbvale', 'Ola Rbxsixteen', null, null); x := (select k.status from public.crm_contacts k where k.id = c2); perform public.agent_contact_method(c2, '{"kind":"mobile","value":"021 000 1716","got":"given"}'::jsonb);
    out := out || 'M7. and so is a marked phone number he adds to somebody: ' || pg_temp.rb_ok(x = 'active' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    c3 := pg_temp.rb_lead('9727 Rbmap Street, Rbvale', 'Pip Rbxseventeen', 'rbx-ola16@example.com', null);
    out := out || 'M7. the same email under another name is left as he typed it: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) not like 'do_not_contact%') || '; ';
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    out := out || 'M7. and the mark comes off the same way as any: ' || pg_temp.rb_ok((select k.status = 'active' from public.crm_contacts k where k.id = c1) and (select m.opted_out_at is null from public.crm_contact_methods m where m.contact_id = c1)) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M10. someone he can pick who is marked already
    c1 := pg_temp.rb_lead('9728 Rbmap Street, Rbvale', 'Quin Rbxeighteen', 'rbx-quin18@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBX40","status":"Rb gone","address":"9729 Rbmap Street, Rbvale","name":"Quin Rbxeighteen","email":"rbx-quin18@example.com","dnc":"Yes"}]'::jsonb);
    c2 := pg_temp.rb_lead('9730 Rbmap Street, Rbvale', 'Quin Rbxeighteen', null, null); perform pg_temp.rb_in('[{"n":1,"id":"RBX41","status":"Rb prospect","address":"9731 Rbmap Street, Rbvale","name":"Quin Rbxeighteen"}]'::jsonb);
    select q into j from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'lockedon_id' = 'RBX41' or q->'fields'->>'address' = '9731 Rbmap Street, Rbvale';
    out := out || 'M10. a choice in To check says when it is marked already: ' || pg_temp.rb_ok((select bool_or(o->>'id' = c1::text and o->>'on' = 'true') and bool_or(o->>'id' = c2::text and o->>'on' = 'false') from jsonb_array_elements(j->'asks') a, jsonb_array_elements(a->'options') o where a->>'ask' = 'person')) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;

  -- @@9
  -- ── the sixth review: somebody named, archived or saved after the mark was held, a LockedOn number under another name, and the letters ──
  -- (a letter batch of one, as Prospecting files it, and what its row says; and whoever a met save made)
  execute $f$create function pg_temp.rb_letter(p_key text, p_at text, p_who text) returns text language plpgsql as $g$ begin
    perform public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', p_key, 'name', 'Rb ' || p_key, 'kind', 'letter', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', p_at, 'names', p_who))));
    return (select x.send || ' ' || x.why from public.outreach_rows x join public.outreach_batches b on b.id = x.batch_id where b.batch_key = p_key); end $g$$f$;
  execute $f$create function pg_temp.rb_met(p jsonb) returns uuid language sql as $g$ select (public.agent_met_save('{"how":"Door knock","who":"Just met"}'::jsonb || p)->>'id')::uuid $g$$f$;
  execute $f$create function pg_temp.rb_of(p uuid) returns uuid language sql as $g$ select l.contact_id from public.crm_communication_links l where l.communication_id = p and l.contact_id is not null $g$$f$;
  begin   -- N1. the name comes after the phone or email
    perform pg_temp.rb_feed('{"id":"RBYC1","name":"Ana Rbyone","email":"rby-ana1@example.com","phone":"021 000 1801","dnc":"Yes"}');
    rid := pg_temp.rb_met('{"phone":"021 000 1801","sit":["Happy to get updates"]}'); c1 := pg_temp.rb_of(rid);
    ok := pg_temp.rb_p(c1) = 'active opted_in 1'; perform public.agent_met_add(rid, '{"name":"Ana Rbyone"}');
    out := out || 'N1. somebody met with a phone only, then named: marked, and the yes does not stand: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    rid := pg_temp.rb_met('{"phone":"021 000 1801"}'); c2 := pg_temp.rb_of(rid); perform public.agent_met_add(rid, '{"name":"Bob Rbyother"}');
    out := out || 'N1. another name put on it is never marked, as when he types the number for them: ' || pg_temp.rb_ok(c2 is distinct from c1 and pg_temp.rb_p(c2) = 'active unknown 1') || '; ';
    c3 := pg_temp.rb_lead('9801 Rbmap Street, Rbvale', 'Annie Rbytypo', 'rby-ana1@example.com', null); ok := pg_temp.rb_p(c3) = 'active unknown 1';
    perform public.agent_contact_save(c3, '{"name":"Ana Rbyone"}');
    out := out || 'N1. a name put right on their page: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched') || '; ';
    foreach x in array array['display_name', 'legal_name', 'preferred_name'] loop
      c4 := pg_temp.rb_lead('980' || (2 + length(x) % 5) || ' Rbmap Street, Rbvale', 'Col Rbyx' || x, null, '021 000 1801'); ok := pg_temp.rb_p(c4) = 'active unknown 1'; execute format('update public.crm_contacts set %I = ''Ana Rbyone'' where id = $1', x) using c4;
      out := out || 'N1. by ' || x || ' alone: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c4) = 'do_not_contact opted_out 0 matched') || '; ';
    end loop;
    -- one he has taken the mark off is not marked again by a name, nor is one he is only asked about
    perform public.agent_lockedon_lift(c3, 0); perform public.agent_contact_save(c3, '{"name":"Ana Jane Rbyone"}');
    out := out || 'N1. taken off, a change of name does not put it back: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) = 'active unknown 1') || '; ';
    -- the import's own names look for themselves: somebody with no name, given one by LockedOn
    perform pg_temp.rb_feed('{"id":"RBYC2","name":"Dee Rbytwo","phone":"021 000 1802","dnc":"Yes"}');
    rid := pg_temp.rb_met('{"phone":"021 000 1802","address":"9810 Rbmap Street, Rbvale"}'); c5 := pg_temp.rb_of(rid); ok := pg_temp.rb_p(c5) = 'active unknown 1';
    j := pg_temp.rb_in('[{"n":1,"id":"RBY10","status":"Rb prospect","address":"9811 Rbmap Street, Rbvale","name":"Dee Rbytwo","phone":"021 000 1802"}]'::jsonb);
    select id into rid from public.lockedon_records where lockedon_id = 'RBY10'; perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c5));
    out := out || 'N1. somebody with no name whom he says is the marked one takes the name and the mark: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c5) = 'do_not_contact opted_out 0 matched') || '; ';
  exception when others then out := out || 'A NAME ADDED LATER WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- N2. saved while an import or message had the lock (one session can't show that: tests/pipeline-map-race.js does. Here, the row it leaves is worked through)
    perform pg_temp.rb_feed('{"id":"RBYC3","name":"Eve Rbythree","phone":"021 000 1803","dnc":"Yes"}');
    perform set_config('app.lockedon_fill', 'on', true); c1 := pg_temp.rb_of(pg_temp.rb_met('{"phone":"021 000 1803"}')); update public.crm_contacts set display_name = 'Eve Rbythree' where id = c1; perform set_config('app.lockedon_fill', '', true);
    insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came) values ('mark', 'look:' || c1 || ':rb', jsonb_build_object('look', c1), now(), 'new', 'file'); ok := pg_temp.rb_p(c1) = 'active unknown 1';
    out := out || 'N2. somebody waiting to be looked at is in none of what he sees: ' || pg_temp.rb_ok(not exists (select 1 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text)) || '; ';
    perform pg_temp.rb_feed('{"id":"RBYC4","name":"Nobody Rbyhere","phone":"021 000 1804"}');
    out := out || 'N2. the next message marks them, whoever it is about: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and not exists (select 1 from public.lockedon_records where lockedon_id like 'look:%')) || '; ';
    perform pg_temp.rb_feed('{"id":"RBYC5","name":"Flo Rbyfive","phone":"021 000 1805"}');   -- (not marked yet)
    c2 := pg_temp.rb_lead('9812 Rbmap Street, Rbvale', 'Flo Rbyfive', null, '021 000 1806'); perform public.lead_method(c2, 'phone', '021 000 1805', null, 'given', null, null);
    insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came) values ('mark', 'look:' || c2 || ':rb', jsonb_build_object('look', c2), now(), 'new', 'file'), ('mark', 'look:' || gen_random_uuid() || ':rb', jsonb_build_object('look', gen_random_uuid()), now(), 'new', 'file');
    perform pg_temp.rb_in('[{"n":1,"id":"RBY11","status":"Rb prospect","address":"9813 Rbmap Street, Rbvale","name":"Gus Rbysix","phone":"021 000 1807"}]'::jsonb);
    out := out || 'N2. an import looks too, leaves alone who is not marked, and minds nobody who has gone: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'active unknown 2' and not exists (select 1 from public.lockedon_records where lockedon_id like 'look:%')) || '; ';
  exception when others then out := out || 'SAVED WHILE THE LOCK WAS HELD WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- N3. a LockedOn number that got its mark through an email or phone says whose it was
    perform pg_temp.rb_feed('{"id":"RBYC10","name":"Hal Rbyten","email":"rby-hal@example.com","dnc":"Yes"}'); perform pg_temp.rb_feed('{"id":"RBYC11","name":"Hal Rbyten","email":"rby-hal@example.com"}');
    out := out || 'N3. a second number of theirs, marked by the email alone, keeps their name with it: ' || pg_temp.rb_ok((select fields->>'dnc' = 'true' and fields->'gave' = public.lockedon_fit(array['Hal Rbyten']) from public.lockedon_records where kind = 'client' and lockedon_id = 'RBYC11')) || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBY20","status":"Rb prospect","address":"9820 Rbmap Street, Rbvale","name":"Cal Rbyeleven","client_id":"RBYC11"}]'::jsonb); c1 := pg_temp.rb_at('9820 Rbmap Street, Rbvale');
    out := out || 'N3. somebody of another name under it is asked about, never marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_out 0 check') || '; ';
    out := out || 'N3. and the check list says emails and calls, and which letters stop: ' || pg_temp.rb_ok(j->'rows'->0->>'why' like '%do not contact for someone else with this LockedOn number, so emails and calls to them are off until you say in To check if it is them (letters stop only in the marked name)%') || '; ';
    out := out || 'N3. while their own name under it is marked: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Hal Rbyten","client_id":"RBYC11"}') = 'yes') || '; ';
    -- by a file, where the number comes first and the mark after it
    perform pg_temp.rb_in('[{"n":1,"id":"RBY22","status":"Rb gone","address":"9822 Rbmap Street, Rbvale","name":"Ida Rbytwelve","email":"rby-ida@example.com","client_id":"RBYC12"},{"n":2,"id":"RBY23","status":"Rb gone","address":"9823 Rbmap Street, Rbvale","name":"Ida Rbytwelve","email":"rby-ida@example.com","client_id":"RBYC13","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBY22","status":"Rb gone","address":"9822 Rbmap Street, Rbvale","name":"Ida Rbytwelve","email":"rby-ida@example.com","client_id":"RBYC12"}]'::jsonb);
    out := out || 'N3. by a file: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBY24","address":"9824 Rbmap Street, Rbvale","name":"Jo Rbythirteen","phone":"021 000 1813","client_id":"RBYC12"}') = 'active opted_out' and pg_temp.rb_p(pg_temp.rb_at('9824 Rbmap Street, Rbvale')) = 'active opted_out 0 check') || '; ';
    -- somebody here marked by their phone, and LockedOn's number comes to them after; then LockedOn uses it for another
    c2 := pg_temp.rb_lead('9825 Rbmap Street, Rbvale', 'Kit Rbyfourteen', null, '021 000 1814'); perform pg_temp.rb_feed('{"id":"RBYC14","name":"Kit Rbyfourteen","phone":"021 000 1814","dnc":"Yes"}');
    perform pg_temp.rb_feed('{"id":"RBYC15","name":"Kit Rbyfourteen","phone":"021 000 1814"}');
    out := out || 'N3. no number is marked with nobody''s name beside it: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched' and not exists (select 1 from public.lockedon_records where kind = 'client' and lockedon_id ~ '^RBYC' and fields->>'dnc' = 'true' and jsonb_array_length(coalesce(fields->'gave', '[]')) = 0)) || '; ';
    out := out || 'N3. each of theirs asks about another name: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Lou Rbyfifteen","client_id":"RBYC14"}') = 'ask' and public.lockedon_flag('{"name":"Lou Rbyfifteen","client_id":"RBYC15"}') = 'ask' and public.lockedon_flag('{"name":"Kit Rbyfourteen","client_id":"RBYC15"}') = 'yes') || '; ';
    -- one number for two marked people, one after the other, and the mark taken off the second
    perform pg_temp.rb_feed('{"id":"RBYC16","name":"May Rbysixteen","email":"rby-may@example.com","dnc":"Yes"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBY26","status":"Rb prospect","address":"9826 Rbmap Street, Rbvale","name":"Nic Rbyseventeen","email":"rby-nic@example.com","client_id":"RBYC16","dnc":"Yes"}]'::jsonb); c3 := pg_temp.rb_at('9826 Rbmap Street, Rbvale');
    ok := pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched'; perform public.agent_lockedon_lift(c3, 0);
    out := out || 'N3. taken off one of two that had a number, the other''s stays held by the email it came with: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c3) = 'active unknown 1' and pg_temp.rb_p(pg_temp.rb_lead('9827 Rbmap Street, Rbvale', 'May Rbysixteen', 'rby-may@example.com', null)) = 'do_not_contact opted_out 0 matched') || '; ';
    -- taken off somebody, and their number then given, marked, to another name
    perform pg_temp.rb_in('[{"n":1,"id":"RBY27","status":"Rb prospect","address":"9828 Rbmap Street, Rbvale","name":"Pat Rbyeighteen","phone":"021 000 1818","client_id":"RBYC18","dnc":"Yes"}]'::jsonb); c4 := pg_temp.rb_at('9828 Rbmap Street, Rbvale'); perform public.agent_lockedon_lift(c4, 0);
    perform pg_temp.rb_met('{"phone":"021 000 1819"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBY28","status":"Rb gone","name":"Rex Rbynineteen","phone":"021 000 1819","client_id":"RBYC18","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBY29","status":"Rb prospect","address":"9828 Rbmap Street, Rbvale","name":"Pat Rbyeighteen","client_id":"RBYC19"}]'::jsonb);
    out := out || 'N3. a number marked for another name since does not mark the one it was taken off: ' || pg_temp.rb_ok(not public.lockedon_marked_by(c4) and (select status = 'active' from public.crm_contacts where id = c4)) || '; ';
  exception when others then out := out || 'A NUMBER UNDER ANOTHER NAME WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- N4. archived and the letters
    c1 := pg_temp.rb_lead('9830 Rbmap Street, Rbvale', 'Meg Rbytwenty', null, '021 000 1820'); perform pg_temp.rb_feed('{"id":"RBYC20","name":"Meg Rbytwenty","phone":"021 000 1820","dnc":"Yes"}');
    perform public.agent_lead_close(l.id, 'other', '') from public.leads l where l.contact_id = c1; perform public.agent_person_archive(c1);
    out := out || 'N4. archived, a marked person is still do not contact, and still archived: ' || pg_temp.rb_ok((select status = 'do_not_contact' and archived_at is not null and archived_by is not null from public.crm_contacts where id = c1)) || '; ';
    out := out || 'N4. so a letter batch filed after that leaves them out: ' || pg_temp.rb_ok(pg_temp.rb_letter('rby-1', '9830 Rbmap Street, Rbvale', 'Meg Rbytwenty') = 'left_out stop') || '; ';
    out := out || 'N4. they are in the archive, not the list: ' || pg_temp.rb_ok(position(c1::text in public.agent_people_cards()::text) = 0) || '; ';
    perform public.agent_person_restore(c1);
    out := out || 'N4. brought back, still marked, closed and out of the letters: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_letter('rby-2', '9831 Rbmap Street, Rbvale', 'Meg Rbytwenty') = 'left_out stop') || '; ';
    perform public.agent_lockedon_lift(c1, 0);
    out := out || 'N4. taken off: they open, and the letters stay stopped until he lifts that in Prospecting: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'active % 1' and pg_temp.rb_letter('rby-3', '9832 Rbmap Street, Rbvale', 'Meg Rbytwenty') = 'left_out stop') || '; ';
    perform public.agent_person_archive(c1);
    out := out || 'N4. and archived after that, they are archived like anybody: ' || pg_temp.rb_ok((select status = 'archived' from public.crm_contacts where id = c1)) || '; ';
    c2 := pg_temp.rb_lead('9833 Rbmap Street, Rbvale', 'Ned Rbytwentyone', null, '021 000 1821'); perform public.agent_lead_close(l.id, 'other', '') from public.leads l where l.contact_id = c2; perform public.agent_person_archive(c2);
    ok := (select status = 'archived' from public.crm_contacts where id = c2); perform public.agent_person_restore(c2);
    out := out || 'N4. nobody else''s archive changes: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c2) = 'active unknown 1') || '; ';
    -- the letters' own stop is not something he added
    j := pg_temp.rb_in('[{"n":1,"id":"RBY30","status":"Rb prospect","address":"9834 Rbmap Street, Rbvale","name":"Oli Rbytwentytwo","phone":"021 000 1822","dnc":"Yes"}]'::jsonb); c3 := pg_temp.rb_at('9834 Rbmap Street, Rbvale'); perform public.agent_outreach_sweep();
    update public.outreach_stops set created_at = clock_timestamp() + interval '1 minute' where contact_id = c3; ok := exists (select 1 from public.outreach_stops where contact_id = c3 and kind = 'status');
    out := out || 'N4. the letters'' own stop does not count as something added since: ' || pg_temp.rb_ok(ok and not public.lockedon_touched('public.crm_contacts'::regclass, c3, array[now()])) || '; ';
    update public.outreach_stops set lifted_at = clock_timestamp() where contact_id = c3;
    out := out || 'N4. one he has lifted does: ' || pg_temp.rb_ok(public.lockedon_touched('public.crm_contacts'::regclass, c3, array[now()])) || '; ';
    update public.outreach_stops set lifted_at = null where contact_id = c3; j := public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || 'N4. undone, they go, and the letters stay stopped in their name: ' || pg_temp.rb_ok(j->>'leads' = '1' and not exists (select 1 from public.crm_contacts where id = c3) and pg_temp.rb_letter('rby-4', '9834 Rbmap Street, Rbvale', 'Oli Rbytwentytwo') = 'left_out stop') || '; ';
  exception when others then out := out || 'THE ARCHIVE AND THE LETTERS WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- N8, the rest of it
    -- one row marked somebody with no name by the number, and somebody else by the phone; taken off the first, the phone is still the other one's
    perform pg_temp.rb_in('[{"n":1,"id":"RBN96","status":"Rb prospect","address":"9896 Rbmap Street, Rbvale","email":"rby-sam@example.com","client_id":"RBYC61"}]'::jsonb); c1 := pg_temp.rb_at('9896 Rbmap Street, Rbvale'); c2 := pg_temp.rb_lead('9897 Rbmap Street, Rbvale', 'Kai Rbysixtytwo', 'rby-kai@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBN98","status":"Rb gone","address":"9898 Rbmap Street, Rbvale","name":"Kai Rbysixtytwo","email":"rby-kai@example.com","phone":"021 000 1862","client_id":"RBYC61","dnc":"Yes"}]'::jsonb);
    ok := pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched'; perform public.agent_lockedon_lift(c1, jsonb_array_length(public.agent_lockedon_mark(c1)->'waits')); c3 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Kai Rbysixtytwo","phone":"021 000 1862"}')->>'contact_id')::uuid;
    out := out || 'N8. a mark on two people by one row, taken off the one with no name: the other one is still known by the phone it gave: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'active unknown 1' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched') || '; ';
    -- two records of one name and phone are marked, and it comes off one of them: one more record like them is marked, as the other one is
    perform pg_temp.rb_in('[{"n":1,"id":"RBN99","status":"Rb prospect","address":"9899 Rbmap Street, Rbvale","name":"Liv Rbysixtythree","phone":"021 000 1863","client_id":"RBYC63","dnc":"Yes"}]'::jsonb);
    c1 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Liv Rbysixtythree","phone":"021 000 1863"}')->>'contact_id')::uuid; ok := pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched';
    perform public.agent_lockedon_lift(c1, jsonb_array_length(public.agent_lockedon_mark(c1)->'waits')); c2 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Liv Rbysixtythree","phone":"021 000 1863"}')->>'contact_id')::uuid;
    out := out || 'N8. taken off one of two marked records, and one more made with their name and phone: marked, as the other is: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'active unknown 1' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a question that waits in a name on a LockedOn number, and a row with the number and no name makes somebody new: the named one, here by the phone, is marked
    c3 := pg_temp.rb_lead('9901 Rbmap Street, Rbvale', 'Mia and Ned Rbysixtyfour', null, '021 000 1864'); perform pg_temp.rb_feed('{"id":"RBYC64","name":"Mia and Ned Rbysixtyfour","phone":"021 000 1864","dnc":"Yes"}'); ok := pg_temp.rb_p(c3) not like '%matched';
    perform pg_temp.rb_in('[{"n":1,"id":"RBN102","status":"Rb prospect","address":"9902 Rbmap Street, Rbvale","email":"rby-mia@example.com","client_id":"RBYC64"}]'::jsonb);
    out := out || 'N8. a question in a name, answered by a row with its number and no name: the one it names is marked as well: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(pg_temp.rb_at('9902 Rbmap Street, Rbvale')) = 'do_not_contact opted_out 0 matched') || '; ';
    -- taken off somebody, and then a home's row that says nothing of a mark waits with the one its number holds: undone, it does not go back on them
    perform pg_temp.rb_in('[{"n":1,"id":"RBN103","status":"Rb prospect","address":"9903 Rbmap Street, Rbvale","name":"Oli Rbysixtyfive","phone":"021 000 1866","client_id":"RBYC65","dnc":"Yes"}]'::jsonb); c1 := pg_temp.rb_at('9903 Rbmap Street, Rbvale');
    c2 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Pru Rbysixtysix","phone":"021 000 1865"}')->>'contact_id')::uuid; perform pg_temp.rb_feed('{"id":"RBYC65","name":"Pru Rbysixtysix","phone":"021 000 1865","more":{"phone":["021 000 1866"]},"dnc":"Yes"}');
    perform public.agent_lockedon_lift(c2, jsonb_array_length(public.agent_lockedon_mark(c2)->'waits')); ok := pg_temp.rb_p(c2) = 'active unknown 1' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched';
    perform pg_temp.rb_feed('{"id":"RBYC65","name":"Oli Rbysixtyfive","phone":"021 000 1866"}'); j := pg_temp.rb_in('[{"n":1,"id":"RBN104","status":"Rb prospect","address":"9904 Rbmap Street, Rbvale","name":"Pru Rbysixtysix","phone":"021 000 1865","more":{"phone":["021 000 1866"]},"client_id":"RBYC65"}]'::jsonb); ok := ok and j#>>'{rows,0,dnc}' = 'waits'; perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || 'N8. taken off somebody, and an import that said nothing of a mark undone: it does not go back on them: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c2) = 'active unknown 1' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a question in two people's names, and a row with its number and one of the two, when nobody here has what it gave any more: held for both
    c3 := pg_temp.rb_lead('9905 Rbmap Street, Rbvale', 'Quin Rbysixtyseven', null, '021 000 1867'); perform pg_temp.rb_feed('{"id":"RBYC67","name":"Ria and Sol Rbysixtyeight","phone":"021 000 1867","dnc":"Yes"}');
    ok := (select state from public.lockedon_records where kind = 'client' and lockedon_id = 'RBYC67') = 'check'; delete from public.crm_contact_methods where contact_id = c3;
    perform pg_temp.rb_feed('{"id":"RBYC67","name":"Ria Rbysixtyeight"}'); c4 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Sol Rbysixtyeight","phone":"021 000 1867"}')->>'contact_id')::uuid;
    out := out || 'N8. a question in two people''s names, and its number comes again with one of them: the other one is still known when they come: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c4) = 'do_not_contact opted_out 0 matched') || '; ';
    -- the mark taken off somebody whose number a waiting row has in another name, with the phone of a third: known by that phone when the third turns out to be them
    c3 := pg_temp.rb_lead('9906 Rbmap Street, Rbvale', 'Tia Rbysixtynine', null, '021 000 1869');
    perform pg_temp.rb_in('[{"n":1,"id":"RBN108","status":"Rb prospect","address":"9908 Rbmap Street, Rbvale","name":"Von Rbyseventyone","email":"rby-von@example.com","phone":"021 000 1869","client_id":"RBYC70","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBN107","status":"Rb prospect","address":"9907 Rbmap Street, Rbvale","name":"Una Rbyseventy","client_id":"RBYC70","dnc":"Yes"}]'::jsonb); c1 := pg_temp.rb_at('9907 Rbmap Street, Rbvale');
    ok := jsonb_array_length(public.agent_lockedon_mark(c1)->'waits') = 1; perform public.agent_lockedon_lift(c1, jsonb_array_length(public.agent_lockedon_mark(c1)->'waits')); ok := ok and pg_temp.rb_p(c3) = 'active unknown 1'; perform public.agent_contact_save(c3, '{"name":"Von Rbyseventyone"}');
    out := out || 'N8. taken off somebody, and a row that waited gave the phone of a third: that phone still knows the one the row names: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'active unknown 0' and pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched') || '; ';
  exception when others then out := out || 'MARKS IN TWO NAMES WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- N9. letters stop too, for whoever LockedOn marks, in the portal or not
    execute $f$create function pg_temp.rb_stops(p_who text) returns text language sql as $g$ select coalesce(string_agg(concat_ws(' ', s.kind, case when s.lifted_at is null then 'on' else 'off' end, case when s.addr_key is null then '-' else 'at' end, case when s.contact_id is null then 'nobody' else 'them' end), ', ' order by s.created_at, s.addr_key), 'none')
      from public.outreach_stops s where public.directory_fold(p_who) = any (s.folds) $g$$f$;
    ok := pg_temp.rb_letter('rby-10', '9950 Rbzed Street, Rbvale', 'Una Rbzseventy') = 'send ';
    perform pg_temp.rb_feed('{"id":"RBZC70","name":"Rbzseventy, Una","phone":"021 000 1970","dnc":"Yes"}');
    out := out || 'N9. somebody not here, marked by a message: a stop in their name, tied to nobody: ' || pg_temp.rb_ok(ok and pg_temp.rb_stops('Una Rbzseventy') = 'asked on - nobody') || '; ';
    out := out || 'N9. a letter still to go is left out, and so is one filed after: ' || pg_temp.rb_ok((select x.send || ' ' || x.why from public.outreach_rows x join public.outreach_batches b on b.id = x.batch_id where b.batch_key = 'rby-10') = 'left_out stop' and pg_temp.rb_letter('rby-11', '9951 Rbzed Street, Rbvale', 'Una Rbzseventy') = 'left_out stop') || '; ';
    perform pg_temp.rb_feed('{"id":"RBZC70","name":"Una Rbzseventy","phone":"021 000 1970","email":"rbz-una@example.com","dnc":"Yes"}');
    out := out || 'N9. said again, no second one: ' || pg_temp.rb_ok(pg_temp.rb_stops('Una Rbzseventy') = 'asked on - nobody') || '; ';
    perform public.agent_outreach_stop(jsonb_build_object('stop', (select s.id from public.outreach_stops s where 'una rbzseventy' = any (s.folds)), 'lift', true)); perform pg_temp.rb_feed('{"id":"RBZC70","name":"Una Rbzseventy","phone":"021 000 1971","dnc":"Yes"}');
    out := out || 'N9. one he has lifted stays lifted, and letters go again: ' || pg_temp.rb_ok(pg_temp.rb_stops('Una Rbzseventy') = 'asked off - nobody' and pg_temp.rb_letter('rby-12', '9952 Rbzed Street, Rbvale', 'Una Rbzseventy') = 'send ') || '; ';
    perform pg_temp.rb_feed('{"id":"RBZC71","name":"Vic Rbzseventyone","phone":"021 000 1972"}'); perform pg_temp.rb_feed('{"id":"RBZC72","name":"Wyn","phone":"021 000 1973","dnc":"Yes"}');
    out := out || 'N9. none for somebody not marked, nor for a first name alone: ' || pg_temp.rb_ok(pg_temp.rb_stops('Vic Rbzseventyone') = 'none' and pg_temp.rb_stops('Wyn') = 'none') || '; ';
    perform public.lockedon_feed('not the secret', '{"type":"client","id":"RBZC73","name":"Xan Rbzseventythree","phone":"021 000 1974","dnc":"Yes"}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || 'N9. a message refused puts none on: ' || pg_temp.rb_ok(pg_temp.rb_stops('Xan Rbzseventythree') = 'none') || '; ';
    -- lifted, and said again with the home or without it, or with the suburb left off: still lifted
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ60","status":"Rb gone","address":"9970 Rbzed Street, Rbvale","name":"Lev Rbzsixty","phone":"021 000 1960","dnc":"Yes"}]'::jsonb); perform public.agent_outreach_stop(jsonb_build_object('stop', (select s.id from public.outreach_stops s where 'lev rbzsixty' = any (s.folds)), 'lift', true));
    perform pg_temp.rb_feed('{"id":"RBZC60","name":"Lev Rbzsixty","phone":"021 000 1960","dnc":"Yes"}'); out := out || 'N9. lifted, and said again with no address: ' || pg_temp.rb_ok(pg_temp.rb_stops('Lev Rbzsixty') = 'asked off at nobody') || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ61","status":"Rb gone","address":"9971 Rbzed Street, Rbvale","name":"Lev Rbzsixty","phone":"021 000 1960","dnc":"Yes"}]'::jsonb); out := out || 'N9. at another home it is a new one: ' || pg_temp.rb_ok(pg_temp.rb_stops('Lev Rbzsixty') = 'asked off at nobody, asked on at nobody') || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ62","status":"Rb gone","address":"9972 Rbzed Street, Rbvale","name":"The Owner","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ63","status":"Rb gone","address":"9975 Rbzed Street, Rbvale","name":"The Owner/Occupier","dnc":"Yes"}]'::jsonb); perform public.agent_outreach_stop(jsonb_build_object('stop', (select s.id from public.outreach_stops s where s.address like '9975 Rbzed%'), 'lift', true));
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ63","status":"Rb gone","address":"9975 Rbzed St, Rbvale","name":"The Owner/Occupier","dnc":"Yes"}]'::jsonb); out := out || 'N9. a home alone, lifted, and said again with the street written another way: ' || pg_temp.rb_ok((select count(*) = 1 from public.outreach_stops s where s.address like '9975 Rbzed%')) || '; ';
    out := out || 'N9. "The Owner" is nobody, and only that home is held: ' || pg_temp.rb_ok(pg_temp.rb_letter('rby-21', '9973 Rbzed Street, Rbvale', 'The Owner') = 'send ' and pg_temp.rb_letter('rby-22', '9972 Rbzed Street, Rbvale', 'Mo Rbzsomebody') = 'check maybe') || '; ';
    -- a couple in one name with another record of one of them joined into it: 103 holds letters for that one alone, so the other, marked by name, gets a stop
    c1 := pg_temp.rb_lead('9974 Rbzed Street, Rbvale', 'Noa and Ora Rbzseventy', null, '021 000 1961'); insert into public.crm_contacts (kind, display_name, status, archived_at, custom) values ('person', 'Noa Rbzseventy', 'archived', now(), jsonb_build_object('joined_to', c1));
    update public.crm_contacts set status = 'do_not_contact' where id = c1; perform public.agent_outreach_sweep(); ok := pg_temp.rb_stops('Ora Rbzseventy') = 'none' and pg_temp.rb_stops('Noa Rbzseventy') = 'status on - them';
    perform pg_temp.rb_feed('{"id":"RBZC62","name":"Ora Rbzseventy","email":"rbz-ora@example.com","dnc":"Yes"}'); out := out || 'N9. the other one of a couple whose first is joined in: stopped by name: ' || pg_temp.rb_ok(ok and pg_temp.rb_stops('Ora Rbzseventy') = 'asked on - nobody') || '; ';
    -- a visit: the name is held, the home they went to isn't
    perform pg_temp.rb_feed('{"type":"inspection","id":"RBZI70","on":"2026-01-05","address":"9953 Rbzed Street, Rbvale","name":"Yan Rbzseventyfour","phone":"021 000 1975","dnc":"Yes"}');
    out := out || 'N9. somebody marked who came to an open home: held by name, and that home''s letters still go: ' || pg_temp.rb_ok(pg_temp.rb_stops('Yan Rbzseventyfour') = 'asked on - nobody' and pg_temp.rb_letter('rby-13', '9953 Rbzed Street, Rbvale', 'Zed Rbyowner') = 'send ') || '; ';
    -- a file: the check list keeps nothing; a home left out, two people in one name, a name alone, no name, and somebody made here and marked
    j := '[{"n":1,"id":"RBZ70","status":"Rb gone","address":"9954 Rbzed Street, Rbvale","name":"Abe and Bly Rbzseventyfive","phone":"021 000 1976","dnc":"Yes"},{"n":2,"id":"RBZ71","status":"Rb gone","address":"9955 Rbzed Street, Rbvale","name":"Cat Rbzseventysix","dnc":"Yes"},{"n":3,"id":"RBZ72","status":"Rb gone","address":"9956 Rbzed Street, Rbvale","name":"Dov","dnc":"Yes"},
      {"n":4,"id":"RBZ73","status":"Rb prospect","address":"9957 Rbzed Street, Rbvale","name":"Eli Rbzseventyseven","phone":"021 000 1977","dnc":"Yes"},{"n":5,"id":"RBZ74","status":"Rb prospect","address":"9958 Rbzed Street, Rbvale","name":"Fay Rbzseventyeight","phone":"021 000 1978"}]'::jsonb;
    perform public.agent_lockedon_check(jsonb_build_object('rows', j, 'words', '{"rb prospect":"lead","rb gone":"out"}'::jsonb, 'said_at', clock_timestamp()));
    out := out || 'N9. the check list puts none on: ' || pg_temp.rb_ok(not exists (select 1 from public.outreach_stops s where s.address like '995% Rbzed%')) || '; ';
    j := pg_temp.rb_in(j);
    out := out || 'N9. a home left out, its two people marked: both names, and the address: ' || pg_temp.rb_ok(pg_temp.rb_stops('Abe Rbzseventyfive') = 'asked on at nobody' and pg_temp.rb_stops('Bly Rbzseventyfive') = 'asked on at nobody' and pg_temp.rb_letter('rby-14', '9959 Rbzed Street, Rbvale', 'Bly Rbzseventyfive') = 'left_out stop') || '; ';
    out := out || 'N9. another name at that address is for him to check: ' || pg_temp.rb_ok(pg_temp.rb_letter('rby-15', '9954 Rbzed Street, Rbvale', 'Gil Rbynewowner') = 'check maybe') || '; ';
    out := out || 'N9. a name alone, that nothing else here can keep the mark by: ' || pg_temp.rb_ok(j#>>'{rows,1,dnc}' = 'none' and pg_temp.rb_stops('Cat Rbzseventysix') = 'asked on at nobody') || '; ';
    out := out || 'N9. a first name alone at an address: only that address is held: ' || pg_temp.rb_ok(pg_temp.rb_stops('Dov') = 'none' and pg_temp.rb_letter('rby-16', '9956 Rbzed Street, Rbvale', 'Hal Rbyelse') = 'check maybe' and pg_temp.rb_letter('rby-17', '9960 Rbzed Street, Rbvale', 'Dov Rbyelse') = 'send ') || '; ';
    perform public.agent_outreach_sweep();
    out := out || 'N9. somebody brought in and marked has the one from People and no second, and nobody else has any: ' || pg_temp.rb_ok(pg_temp.rb_stops('Eli Rbzseventyseven') = 'status on - them' and pg_temp.rb_stops('Fay Rbzseventyeight') = 'none') || '; ';
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || 'N9. undone, every one of them stays: ' || pg_temp.rb_ok(pg_temp.rb_stops('Eli Rbzseventyseven') = 'status on - nobody' and pg_temp.rb_stops('Abe Rbzseventyfive') = 'asked on at nobody' and pg_temp.rb_stops('Cat Rbzseventysix') = 'asked on at nobody') || '; ';
    -- undone before Prospecting has looked at People: it is put on then, in the name of whoever goes
    j := pg_temp.rb_in('[{"n":1,"id":"RBZ75","status":"Rb prospect","address":"9961 Rbzed Street, Rbvale","name":"Ivo Rbzseventynine","phone":"021 000 1979","dnc":"Yes"}]'::jsonb); ok := pg_temp.rb_stops('Ivo Rbzseventynine') = 'none'; perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || 'N9. somebody brought in, marked, and taken out again before Prospecting had looked: letters stay stopped: ' || pg_temp.rb_ok(ok and pg_temp.rb_stops('Ivo Rbzseventynine') = 'asked on - nobody' and pg_temp.rb_letter('rby-18', '9962 Rbzed Street, Rbvale', 'Ivo Rbzseventynine') = 'left_out stop') || '; ';
    -- asked about, not marked: only the marked name is held
    perform pg_temp.rb_feed('{"id":"RBZC80","name":"Ken Rbzeightyone","phone":"021 000 1980","dnc":"Yes"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBZ80","status":"Rb prospect","address":"9963 Rbzed Street, Rbvale","name":"Jan Rbzeighty","phone":"021 000 1980"}]'::jsonb); c1 := pg_temp.rb_at('9963 Rbzed Street, Rbvale');
    out := out || 'N9. somebody asked about under another name can be sent a letter, and the marked one cannot: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_out 0 check' and pg_temp.rb_letter('rby-19', '9963 Rbzed Street, Rbvale', 'Jan Rbzeighty') = 'send ' and pg_temp.rb_letter('rby-20', '9964 Rbzed Street, Rbvale', 'Ken Rbzeightyone') = 'left_out stop') || '; ';
    out := out || 'N9. where it came from is said in Prospecting: ' || pg_temp.rb_ok(exists (select 1 from public.outreach_stops where names = 'Ken Rbzeightyone (marked in LockedOn)' and why = 'LockedOn: do not contact')) || '; ';
  exception when others then out := out || 'THE LETTERS WENT WRONG (' || sqlerrm || '); '; end;

  -- ── DNC, switched by Tim himself (agent_contact_dnc): the same mark, in his name ──
  begin
    c1 := pg_temp.rb_lead('9980 Rbzed Street, Rbvale', 'Lil Rbzninety', 'rbz-lil90@example.com', '021 000 1990'); x := pg_temp.rb_p(c1); j := public.agent_contact_dnc(c1, true);
    out := out || 'D1. marked: every way closed, in his name: ' || pg_temp.rb_ok(x = 'active unknown 2' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and j = '{"on":true,"ask":false,"own":false,"ways":2,"waits":[],"hand":true}'::jsonb and (select consent_source from public.crm_contacts where id = c1) = 'Do not contact, marked by you') || '; ';
    out := out || 'D1. their page keeps it as his: ' || pg_temp.rb_ok((select count(*) from public.crm_contact_changes h where h.contact_id = c1 and h.label = 'You marked them do not contact') = 1 and not exists (select 1 from public.crm_contact_changes h where h.contact_id = c1 and h.label like '%LockedOn%')) || '; ';
    ok := public.agent_contact_dnc(c1, true) = j; out := out || 'D1. twice changes nothing: ' || pg_temp.rb_ok(ok and (select count(*) from public.crm_contact_changes h where h.contact_id = c1 and h.label = 'You marked them do not contact') = 1) || '; ';
    begin perform public.agent_contact_save(c1, '{"consent":{"state":"opted_in","how":"On the phone","on":"2026-12-02"}}'); out := out || 'A YES WAS SAVED OVER IT; '; exception when others then out := out || 'D1. a yes is refused, and says why: ' || pg_temp.rb_ok(sqlerrm like 'You marked them do not contact%') || '; '; end;
    perform public.agent_contact_method(c1, '{"kind":"email","value":"rbz-lil90b@example.com","got":"given"}'); out := out || 'D1. an email added after is closed too: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    perform public.agent_outreach_sweep(); out := out || 'D1. their letter is held: ' || pg_temp.rb_ok(pg_temp.rb_stops('Lil Rbzninety') = 'status on - them' and pg_temp.rb_letter('rbz-90', '9981 Rbzed Street, Rbvale', 'Lil Rbzninety') = 'left_out stop') || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ90","status":"Rb prospect","address":"9980 Rbzed Street, Rbvale","name":"Lil Rbzninety","email":"rbz-lil90@example.com","client_id":"RBZC90"}]'::jsonb);
    out := out || 'D1. a row of LockedOn''s that says nothing of it changes nothing, and it is still his: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and public.agent_lockedon_mark(c1)->'hand' = 'true' and not public.agent_lockedon_mark(c1) ? 'too') || '; ';
    perform pg_temp.rb_feed('{"id":"RBZC90","name":"Lil Rbzninety","email":"rbz-lil90@example.com","dnc":true}'); perform public.agent_contact_method(c1, '{"kind":"email","value":"rbz-lil90c@example.com","got":"given"}');
    out := out || 'D1. LockedOn says it as well: his, and he is told LockedOn does too: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and public.agent_lockedon_mark(c1) @> '{"hand":true,"too":true}') || '; ';
    delete from public.crm_contact_methods where contact_id = c1 and value = 'rbz-lil90c@example.com';
    j := public.agent_contact_dnc(c1, false, jsonb_array_length(public.agent_lockedon_mark(c1)->'waits'));
    out := out || 'D2. taken off: all three open, no answer to emails again, and no mark: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 3' and j->'on' = 'false' and (j->>'ways')::int = 3 and public.agent_lockedon_mark(c1) is null and (select consent_source from public.crm_contacts where id = c1) is null) || '; ';
    perform public.agent_outreach_sweep(); out := out || 'D2. letters stay stopped until he lifts that in Prospecting: ' || pg_temp.rb_ok(pg_temp.rb_stops('Lil Rbzninety') = 'status on - them') || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBZ90","status":"Rb prospect","address":"9980 Rbzed Street, Rbvale","name":"Lil Rbzninety","email":"rbz-lil90@example.com","client_id":"RBZC90"}]'::jsonb);
    out := out || 'D2. the same row again does not put it back: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 3') || '; ';
    perform pg_temp.rb_feed('{"id":"RBZC90","name":"Lil Rbzninety","email":"rbz-lil90@example.com","dnc":true}'); ok := pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and not public.agent_lockedon_mark(c1) ? 'hand';
    j := public.agent_contact_dnc(c1, false, 0); out := out || 'D2. LockedOn saying it does, as LockedOn''s, and he can take that off here too: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c1) = 'active unknown 3') || '; ';
    out := out || 'D2. off when it is off is no error: ' || pg_temp.rb_ok(public.agent_contact_dnc(c1, false) = '{"on":false,"ways":0,"own":false,"waiting":0}'::jsonb) || '; ';
    -- their own no stays; and a do not contact with no mark behind it comes off
    c2 := pg_temp.rb_lead('9982 Rbzed Street, Rbvale', 'Mac Rbzninetyone', 'rbz-mac91@example.com', null); perform public.agent_contact_save(c2, '{"consent":{"state":"opted_out","how":"On the phone","on":"2026-12-02"}}');
    j := public.agent_contact_dnc(c2, true); j2 := public.agent_contact_dnc(c2, false);
    out := out || 'D3. their own no to emails stays: ' || pg_temp.rb_ok(j->'own' = 'true' and j2->'own' = 'true' and (select status || ' ' || marketing_consent || ' ' || consent_source from public.crm_contacts where id = c2) = 'active opted_out On the phone') || '; ';
    update public.crm_contacts set status = 'do_not_contact' where id = c2; perform public.agent_contact_dnc(c2, false); out := out || 'D3. one with no mark behind it comes off: ' || pg_temp.rb_ok((select status from public.crm_contacts where id = c2) = 'active') || '; ';
    update public.crm_contacts set status = 'do_not_contact' where id = c2; perform public.agent_contact_dnc(c2, true); perform public.agent_contact_dnc(c2, false); out := out || 'D3. and so does one that was there before he tapped: ' || pg_temp.rb_ok((select status from public.crm_contacts where id = c2) = 'active') || '; ';
    -- archived and back, and joined
    c3 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Nan Rbzninetytwo","phone":"021 000 1992"}'::jsonb)->>'contact_id')::uuid; perform public.agent_contact_dnc(c3, true); perform public.agent_person_archive(c3);
    begin perform public.agent_contact_dnc(c3, false); out := out || 'AN ARCHIVED ONE WAS CHANGED; '; exception when others then out := out || 'D4. not while they are archived: ' || pg_temp.rb_ok(sqlerrm = 'Person not found') || '; '; end;
    perform public.agent_person_restore(c3); out := out || 'D4. brought back, still marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched' and public.agent_lockedon_mark(c3)->'hand' = 'true') || '; ';
    c4 := pg_temp.rb_lead('9983 Rbzed Street, Rbvale', 'Nan Rbzninetytwo', 'rbz-nan92@example.com', null); insert into public.crm_property_links (contact_id, property_id, role, is_current) select c3, property_id, 'occupier', true from public.leads where place = '9983 Rbzed Street, Rbvale'; j := public.agent_double_get('person', c4, c3); j := public.agent_person_double_join(c4, c3, j->>'seen');
    out := out || 'D4. joined to another record, that one is marked, in his name: ' || pg_temp.rb_ok(j->>'state' = 'joined' and pg_temp.rb_p(c4) = 'do_not_contact opted_out 0 matched' and public.agent_lockedon_mark(c4)->'hand' = 'true' and (select consent_source from public.crm_contacts where id = c4) = 'Do not contact, marked by you') || '; ';
    perform public.agent_contact_dnc(c4, false); out := out || 'D4. and it comes off that one: ' || pg_temp.rb_ok(pg_temp.rb_p(c4) = 'active unknown 2') || '; ';
    -- one he marked, and one LockedOn did, joined: his, and he is told LockedOn says it too
    c3 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Rae Rbzninetyfive","phone":"021 000 1995"}'::jsonb)->>'contact_id')::uuid; perform pg_temp.rb_feed('{"id":"RBZC95","name":"Rae Rbzninetyfive","phone":"021 000 1995","dnc":true}');
    c4 := pg_temp.rb_lead('9985 Rbzed Street, Rbvale', 'Rae Rbzninetyfive', 'rbz-rae95@example.com', null); perform public.agent_contact_dnc(c4, true); insert into public.crm_property_links (contact_id, property_id, role, is_current) select c3, property_id, 'occupier', true from public.leads where place = '9985 Rbzed Street, Rbvale';
    ok := pg_temp.rb_p(c3) = 'do_not_contact opted_out 0 matched' and not public.agent_lockedon_mark(c3) ? 'hand' and not public.agent_lockedon_mark(c4) ? 'too'; j := public.agent_double_get('person', c4, c3); j := public.agent_person_double_join(c4, c3, j->>'seen');
    out := out || 'D4. his joined with one of LockedOn''s says both: ' || pg_temp.rb_ok(ok and j->>'state' = 'joined' and pg_temp.rb_p(c4) = 'do_not_contact opted_out 0 matched' and public.agent_lockedon_mark(c4) @> '{"hand":true,"too":true}') || '; ';
    -- and the other way round: LockedOn's is the one kept
    c3 := (public.agent_met_save('{"how":"Rb door","who":"Rb met","name":"Sid Rbzninetysix","phone":"021 000 1996"}'::jsonb)->>'contact_id')::uuid; perform public.agent_contact_dnc(c3, true);
    c4 := pg_temp.rb_lead('9986 Rbzed Street, Rbvale', 'Sid Rbzninetysix', 'rbz-sid96@example.com', null); perform pg_temp.rb_feed('{"id":"RBZC96","name":"Sid Rbzninetysix","email":"rbz-sid96@example.com","dnc":true}'); insert into public.crm_property_links (contact_id, property_id, role, is_current) select c3, property_id, 'occupier', true from public.leads where place = '9986 Rbzed Street, Rbvale';
    ok := public.agent_lockedon_mark(c3)->'hand' = 'true' and not public.agent_lockedon_mark(c4) ? 'hand'; j := public.agent_double_get('person', c4, c3); j := public.agent_person_double_join(c4, c3, j->>'seen');
    out := out || 'D4. and so does LockedOn''s joined with one of his: ' || pg_temp.rb_ok(ok and j->>'state' = 'joined' and pg_temp.rb_p(c4) = 'do_not_contact opted_out 0 matched' and public.agent_lockedon_mark(c4) @> '{"hand":true,"too":true}') || '; ';
    -- being asked about LockedOn's: answered there first. And only Tim
    perform pg_temp.rb_feed('{"id":"RBZC93","name":"Ola Rbzninetythree","phone":"021 000 1993","dnc":"Yes"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBZ93","status":"Rb prospect","address":"9984 Rbzed Street, Rbvale","name":"Pip Rbzninetyfour","phone":"021 000 1993"}]'::jsonb); c5 := pg_temp.rb_at('9984 Rbzed Street, Rbvale'); ok := pg_temp.rb_p(c5) = 'active opted_out 0 check';
    begin perform public.agent_contact_dnc(c5, true); out := out || 'A QUESTION WAS PASSED OVER; '; exception when others then out := out || 'D5. one he is being asked about is answered in To check: ' || pg_temp.rb_ok(ok and sqlerrm like 'Say in To check%') || '; '; end;
    perform set_config('request.jwt.claims', stranger, true);
    begin perform public.agent_contact_dnc(c1, true); out := out || 'A STRANGER MARKED SOMEBODY; '; exception when others then out := out || 'D5. nobody but Tim: ' || pg_temp.rb_ok(sqlerrm = 'Agent only') || '; '; end;
    perform set_config('request.jwt.claims', agent, true);
  exception when others then out := out || 'DNC WENT WRONG (' || sqlerrm || '); '; end;

  -- @@end
  -- ── signed records ──
  out := out || 'the signing guard is the same: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534') || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.signatures q;
  out := out || 'no signature changed: ' || (x = before_->>'signatures') || '; ';

  n := (select count(*) from regexp_matches(out, ': true;', 'g')); 
  raise exception 'ROLLBACK % right, % wrong. %', n, (select count(*) from regexp_matches(out, ': false;', 'g')) + (select count(*) from regexp_matches(out, '(^|; )[A-Z][A-Z ]{8,}', 'g')), out;
end $t$;
