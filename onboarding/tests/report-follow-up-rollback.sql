-- Rollback test for migration 069 (the sales report follow-up: Waiting to open, Relab once per person, Lives in, where people look
-- from, the follow-up trail). Run with onboarding/tests/report-follow-up-rollback.js, which puts the whole migration inside the block,
-- so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept: no column, check, function,
-- trigger or row. Lower case reads as expected; CAPITALS or "false" mean something was wrong; the first line counts them.
-- Needs 068 applied first (on live it is; on the local stand-in: tests/sales-report-standin.sql's chain, then 068).
-- Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on the local
-- stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block
-- (names Rbtest-something, emails at example.com, suburbs Rbvale, Rbhill, Rbdale, mobiles 029 9999 98xx, and three Sales library rows of
-- invented suburbs sold in 2000, so outside every window), all undone by the final raise. Applying 069 inside it takes the sign-ups
-- table's lock (new columns) and writes to leads and crm_tasks, so on live it is run at a quiet time.
-- Nothing is emailed: the emails are the edge function's, which this block never calls. It prints counts and true/false only.
-- The trail's next step is a deferred trigger (it runs when Tim's transaction ends); inside this block "set constraints all immediate"
-- makes it run at that point instead.
do $t$
declare out text := ''; v_x text; j jsonb; j2 jsonb; ok boolean; v_n int; good text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  others_before text; guard_before text; trg_before text; leads_before text; tasks_before text; signups_before text; pol_before text; links_before text;
  start_n int; start_leads text;
  tka text; tkb text; tkc text; tkd text; tke text; tkf text; tkg text; sf uuid; sg uuid; lf uuid; lg uuid; sa uuid; sb uuid; sc uuid; sd uuid; se uuid; la uuid; lb uuid; lc uuid; ld uuid; le uuid; v_pid uuid; v_t record; v_r record;
begin
  -- the signing guard must be exactly the one expected before anything else runs: stop at once if not
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.report_signups') is null then raise exception 'STOPPED: 068 is not applied here, so 069 was not run'; end if;
  -- ── before 069 ──
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname <> 'agent_report_signups';
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into leads_before from public.leads q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into tasks_before from public.crm_tasks q where coalesce(q.source, '') not like 'report\_trail:%';
  -- the sign-ups already opened whose leads 069 starts the trail on, once (counted from the data here, never assumed)
  select count(*), coalesce(string_agg(l.id::text, ',' order by l.id), '') into start_n, start_leads from public.leads l
   where l.status = 'open' and l.became_file_at is null and l.connected_at is null and coalesce(l.came_from, '') like 'Dunedin sales report%'
     and exists (select 1 from public.report_signups x where x.lead_id = l.id)
     and not exists (select 1 from public.crm_tasks t where t.lead_id = l.id and (t.done_at is null or t.source like 'report\_trail:%'));
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into links_before from public.crm_property_links q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into signups_before from public.report_signups q;

  $mig$__MIGRATION__$mig$;

  -- ── applying 069 changes nothing stored, and no other function, trigger or policy ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.leads q;
  out := out || case when v_x = leads_before then 'no lead changed; ' else 'A LEAD CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.crm_tasks q where coalesce(q.source, '') not like 'report\_trail:%';
  out := out || case when v_x = tasks_before then 'no other step made or changed; ' else 'A STEP CHANGED; ' end;
  out := out || 'the sign-ups already opened (' || start_n || ' leads here) each get the first step once, "Call <first name>" due in a day, and nothing else: ' || (
    (select count(*) from public.crm_tasks where source like 'report\_trail:%') = start_n
    and (select coalesce(string_agg(lead_id::text, ',' order by lead_id), '') from public.crm_tasks where source like 'report\_trail:%') = start_leads
    and not exists (select 1 from public.crm_tasks t join public.leads l on l.id = t.lead_id where t.source like 'report\_trail:%' and (t.source <> 'report_trail:1' or t.done_at is not null
      or t.due_at <> now() + interval '1 day' or t.contact_id is distinct from l.contact_id or t.property_id is distinct from l.property_id
      or t.title <> left('Call ' || (select x.first_name from public.report_signups x where x.lead_id = l.id order by x.opened_at nulls last, x.created_at, x.id limit 1), 200)))) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into v_x from public.crm_property_links q;
  out := out || case when v_x = links_before then 'no owner link changed; ' else 'AN OWNER LINK CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - array['relab_state', 'relab_finds', 'relab_looked_at', 'relab_pick', 'relab_ticked_at'])::text, '|' order by q.id), '')) into v_x from public.report_signups q;
  out := out || case when v_x = signups_before then 'no sign-up changed' else 'A SIGN-UP CHANGED' end
    || ', and each is waiting for Relab (opened) or off: ' || (not exists (select 1 from public.report_signups where relab_state is not null or relab_finds <> '[]'::jsonb or relab_pick is not null)) || '; ';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into v_x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname <> 'agent_report_signups' and p.proname not in ('report_addr_suburb', 'report_addr_key', 'report_lives_in', 'report_trail_start', 'report_trail_next', 'report_trail_stop', 'report_trail_tidy',
       'report_sub_key', 'report_suburb_lib', 'report_lib_name', 'report_trail_sweep', 'report_trail_mine',
       'agent_report_waiting', 'agent_report_relab_waiting', 'agent_report_relab_fill', 'agent_report_relab_tick', 'agent_report_follow', 'agent_report_moves');
  out := out || case when v_x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into v_x from pg_trigger
   where not tgisinternal and tgname not in ('report_trail_start', 'report_trail_next', 'report_trail_stop', 'report_trail_tidy', 'report_trail_mine');
  out := out || case when v_x = trg_before then 'every existing trigger unchanged; ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into v_x from pg_policies q;
  out := out || case when v_x = pol_before then 'no policy changed; ' else 'A POLICY CHANGED; ' end;
  out := out || 'Row Level Security still on the sign-ups: ' || (select relrowsecurity from pg_class where oid = 'public.report_signups'::regclass) || '; ';
  out := out || 'the agent functions: signed in yes, anon no; helpers and triggers nobody: ' || (
    has_function_privilege('authenticated', 'public.agent_report_waiting()', 'execute') and not has_function_privilege('anon', 'public.agent_report_waiting()', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_relab_waiting()', 'execute') and not has_function_privilege('anon', 'public.agent_report_relab_waiting()', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_relab_fill(uuid, jsonb)', 'execute') and not has_function_privilege('anon', 'public.agent_report_relab_fill(uuid, jsonb)', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_relab_tick(uuid, int)', 'execute') and not has_function_privilege('anon', 'public.agent_report_relab_tick(uuid, int)', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_follow()', 'execute') and not has_function_privilege('anon', 'public.agent_report_follow()', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_moves()', 'execute') and not has_function_privilege('anon', 'public.agent_report_moves()', 'execute')
    and has_function_privilege('authenticated', 'public.agent_report_signups(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_report_signups(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_lives_in(public.report_signups, jsonb)', 'execute') and not has_function_privilege('anon', 'public.report_lives_in(public.report_signups, jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'public.report_addr_suburb(text, jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.report_trail_next()', 'execute')
    and not has_function_privilege('authenticated', 'public.report_sub_key(text)', 'execute') and not has_function_privilege('authenticated', 'public.report_suburb_lib()', 'execute')
    and not has_function_privilege('authenticated', 'public.report_lib_name(text, jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.report_trail_sweep()', 'execute')
    and not has_function_privilege('anon', 'public.report_trail_sweep()', 'execute') and not has_function_privilege('authenticated', 'public.report_trail_mine()', 'execute')
    and not has_function_privilege('anon', 'public.report_trail_start()', 'execute') and not has_function_privilege('anon', 'public.report_trail_stop()', 'execute')
    and not has_function_privilege('authenticated', 'public.report_addr_key(text)', 'execute') and not has_function_privilege('authenticated', 'public.report_trail_tidy()', 'execute')) || '; ';
  out := out || 'the stop and the tidy wait for the end of the transaction: ' || ((select count(*) from pg_trigger where tgname in ('report_trail_stop', 'report_trail_tidy', 'report_trail_next')
    and tgdeferrable and tginitdeferred) = 3) || '; ';
  out := out || 'Tim''s words on a trail step: a plain trigger before the write, on the title only: ' || ((select count(*) from pg_trigger where tgname = 'report_trail_mine'
    and tgrelid = 'public.crm_tasks'::regclass and not tgdeferrable and pg_get_triggerdef(oid) like '%BEFORE UPDATE OF title ON public.crm_tasks%') = 1) || '; ';
  out := out || 'the door unchanged (no report_public_ function changed, as checked above); ';
  out := out || 'the suburb of a typed address: ' || (public.report_addr_suburb('12 Rbsample Street, St Rbclair') = 'Saint Rbclair' and public.report_addr_suburb('12 Rbsample Street') = ''
    and public.report_addr_suburb('Flat 2, 12 Rbsample Street, Rbvale, Dunedin 9012') = 'Rbvale') || '; ';
  -- (second review) the city, region, country and postcode are never the suburb; with no comma, the end of the address against the
  -- Sales library's suburbs (invented ones here, undone with the rest)
  insert into public.market_sales (suburb, sold_on, price, source, address) values ('Rbmosgiel', '2000-01-01', 1, 'other', '1 Rbtest Sale Lane'),
    ('South Rbmosgiel', '2000-01-01', 1, 'other', '2 Rbtest Sale Lane'), ('St Rbkilda', '2000-01-01', 1, 'other', '3 Rbtest Sale Lane');
  out := out || 'never the city, region, country or postcode: ' || (public.report_addr_suburb('12 Rbsample Street, Rbmosgiel, Dunedin') = 'Rbmosgiel'
    and public.report_addr_suburb('12 Rbsample Street, Rbwaverley, Dunedin, New Zealand') = 'Rbwaverley' and public.report_addr_suburb('12 Rbsample St, Rbmosgiel 9024') = 'Rbmosgiel'
    and public.report_addr_suburb('12 Rbsample Street, Dunedin City, Otago, NZ') = '' and public.report_addr_suburb('12 Rbsample Street, Dunedin') = '') || '; ';
  out := out || 'no comma: the end of the address against the Sales library''s suburbs, longest first, in the report''s spelling: ' || (
    public.report_addr_suburb('12 rbsample street rbmosgiel') = 'Rbmosgiel' and public.report_addr_suburb('12 rbsample street south rbmosgiel') = 'South Rbmosgiel'
    and public.report_addr_suburb('12 rbsample street st rbkilda dunedin 9012') = 'Saint Rbkilda' and public.report_addr_suburb('12 rbsample street saint rbkilda') = 'Saint Rbkilda'
    and public.report_addr_suburb('12 rbsample street rbnowhere') = '') || '; ';
  -- (third review) a region or country word at the end of a part; Mount and Mt as the library writes it; South Island never a suburb;
  -- Dunedin North and North Dunedin as typed (places); the library's capitals
  insert into public.market_sales (suburb, sold_on, price, source, address) values ('Mt Rbcargill', '2000-01-01', 1, 'other', '4 Rbtest Sale Lane');
  out := out || 'odd suburbs: "Rbmosgiel NZ", "Mount Rbcargill" (the library''s "Mt Rbcargill"), "South Island", "Dunedin North", "North Dunedin", lower case: ' || (
    public.report_addr_suburb('12 Rbsample Street, Rbmosgiel NZ') = 'Rbmosgiel' and public.report_addr_suburb('12 Rbsample Street, Saint Rbclair Dunedin 9012') = 'Saint Rbclair'
    and public.report_addr_suburb('12 Rbsample Street, Mount Rbcargill') = 'Mt Rbcargill' and public.report_addr_suburb('12 Rbsample Street, Mt. Rbcargill') = 'Mt Rbcargill'
    and public.report_addr_suburb('12 rbsample street mount rbcargill') = 'Mt Rbcargill' and public.report_addr_suburb('12 Rbsample Street, South Island') = ''
    and public.report_addr_suburb('12 Rbsample Street, Rbvale, South Island, NZ') = 'Rbvale' and public.report_addr_suburb('12 Rbsample Street, Rbvale South Island') = 'Rbvale'
    and public.report_addr_suburb('12 Rbsample Street, Dunedin North') = 'Dunedin North' and public.report_addr_suburb('12 Rbsample Street, North Dunedin') = 'North Dunedin'
    and public.report_addr_suburb('12 Rbsample Street, rbmosgiel') = 'Rbmosgiel' and public.report_addr_suburb('12 Rbsample Street, Rbmosgiel', public.report_suburb_lib()) = 'Rbmosgiel') || '; ';
  out := out || 'one home however it is written: ' || (public.report_addr_key('12 Rbsample Street, Rbmosgiel') = public.report_addr_key('12 Rbsample St, Rbmosgiel')
    and public.report_addr_key('Flat 2, 12 Rbsample Road, Rbmosgiel, Dunedin 9024') = public.report_addr_key('2/12 rbsample rd rbmosgiel')
    and public.report_addr_key('4 Rbsample Ave, St Rbkilda') = public.report_addr_key('4 RBSAMPLE AVENUE, Saint Rbkilda, New Zealand')
    and public.report_addr_key('12 Rbsample Street, Rbmosgiel') <> public.report_addr_key('12 Rbsample Road, Rbmosgiel')
    and public.report_addr_key('12 Rbsample Street, Rbmosgiel') <> public.report_addr_key('14 Rbsample Street, Rbmosgiel')) || '; ';
  -- (third review) a flat and its street number stay two numbers
  out := out || 'different homes stay different: 1/2 and 12, Flat 21, 2 and 2/12, 3A/12 and 3/12: ' || (public.report_addr_key('1/2 Rbsample St') <> public.report_addr_key('12 Rbsample St')
    and public.report_addr_key('Flat 21, 2 Rbsample St') <> public.report_addr_key('2/12 Rbsample St') and public.report_addr_key('Flat 21, 2 Rbsample St') = public.report_addr_key('21/2 Rbsample Street')
    and public.report_addr_key('Unit 3, 12 Rbsample Street, Rbmosgiel') = public.report_addr_key('3/12 Rbsample St, Rbmosgiel') and public.report_addr_key('3A/12 Rbsample St') <> public.report_addr_key('3/12 Rbsample St')
    and public.report_addr_key('3A/12 Rbsample St') = public.report_addr_key('Flat 3A, 12 Rbsample Street') and public.report_addr_key('12 Rbsample St, Rbmosgiel 9024') = public.report_addr_key('12 Rbsample Street, Rbmosgiel')) || E';\n';

  -- ── 1. Waiting to open ──
  good := public.report_stamp(((extract(epoch from clock_timestamp()) - 10) * 1000)::bigint);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Follow', 'email', 'rb-follow@example.com', 'mobile', '029 9999 9801', 'stamp', good, 'via', 'print', 'tag', 'rb-flyer'), 'rb-fu-net-a');
  tka := j->>'token'; sa := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Typed', 'email', 'rb-typed@example.com', 'mobile', '029 9999 9802', 'stamp', good), 'rb-fu-net-b');
  tkb := j->>'token'; sb := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Nobody', 'email', 'rb-nobody@example.com', 'mobile', '029 9999 9803', 'stamp', good), 'rb-fu-net-c');
  tkc := j->>'token'; sc := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Known', 'email', 'rb-known@example.com', 'mobile', '029 9999 9804', 'stamp', good), 'rb-fu-net-d');
  tkd := j->>'token'; sd := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Pending', 'email', 'rb-pending@example.com', 'mobile', '029 9999 9805', 'stamp', good), 'rb-fu-net-e');
  tke := j->>'token'; se := (j->>'id')::uuid;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_waiting();
  out := out || 'waiting to open: the five, name as typed, when, where they came in, when it goes, and no email or mobile: ' || (
    (select count(*) from jsonb_array_elements(j) e where e->>'last_name' in ('Follow', 'Typed', 'Nobody', 'Known', 'Pending')) = 5
    and exists (select 1 from jsonb_array_elements(j) e where e->>'id' = sa::text and e->>'via' = 'print' and e->>'tag' = 'rb-flyer' and e ? 'created_at' and e ? 'goes_at')
    and not exists (select 1 from jsonb_array_elements(j) e where e ? 'email' or e ? 'mobile')) || '; ';
  out := out || 'nothing made from them: ' || (not exists (select 1 from public.report_signups where id in (sa, sb, sc, sd, se) and (lead_id is not null or contact_id is not null))) || '; ';
  perform set_config('request.jwt.claims', '', true);
  -- opened: the person and the lead (068), and the trail's first step
  perform public.report_public_report(tka, 'rb-fu-net-a'); perform public.report_public_report(tkb, 'rb-fu-net-b');
  perform public.report_public_report(tkc, 'rb-fu-net-c'); perform public.report_public_report(tkd, 'rb-fu-net-d');
  select lead_id into la from public.report_signups where id = sa; select lead_id into lb from public.report_signups where id = sb;
  select lead_id into lc from public.report_signups where id = sc; select lead_id into ld from public.report_signups where id = sd;
  perform public.report_public_photos(tka, 'rb-fu-net-a', '{}', 'saint-rbclair'); perform public.report_public_photos(tka, 'rb-fu-net-a', '{}', 'rbhill');
  perform public.report_public_photos(tkc, 'rb-fu-net-c', '{}', 'saint-rbclair');
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_waiting();
  out := out || 'opened ones leave Waiting to open, the unopened one stays: ' || (not exists (select 1 from jsonb_array_elements(j) e where e->>'id' in (sa::text, sb::text, sc::text, sd::text))
    and exists (select 1 from jsonb_array_elements(j) e where e->>'id' = se::text)) || '; ';
  perform set_config('request.jwt.claims', '', true);
  select * into v_t from public.crm_tasks where lead_id = la and done_at is null;
  out := out || 'the trail starts at the first open: "Call Rbtest" due in a day, the lead''s one open step: ' || (v_t.title = 'Call Rbtest' and v_t.source = 'report_trail:1'
    and v_t.due_at between now() + interval '23 hours' and now() + interval '25 hours' and v_t.contact_id = (select contact_id from public.leads where id = la)
    and (select count(*) from public.crm_tasks where lead_id = la) = 1) || '; ';
  out := out || 'every new sales report lead gets one: ' || ((select count(*) from public.crm_tasks where lead_id in (la, lb, lc, ld) and done_at is null and source = 'report_trail:1') = 4) || '; ';
  out := out || 'an unopened sign-up makes no lead and no step: ' || ((select lead_id is null from public.report_signups where id = se)
    and not exists (select 1 from public.leads l where l.created_at = now() and coalesce(l.came_from, '') like 'Dunedin sales report%' and l.id not in (la, lb, lc, ld))) || E';\n';

  -- ── 2. Relab, once per person ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_relab_waiting();
  out := out || 'waiting for Relab: the four opened, with the suburbs they looked at, never the unopened one: ' || (
    (select count(*) from jsonb_array_elements(j) e where e->>'id' in (sa::text, sb::text, sc::text, sd::text)) = 4 and not exists (select 1 from jsonb_array_elements(j) e where e->>'id' = se::text)
    and exists (select 1 from jsonb_array_elements(j) e where e->>'id' = sa::text and e->>'first_name' = 'Rbtest' and e->>'last_name' = 'Follow' and e->'looked_at' = '["saint-rbclair", "rbhill"]'::jsonb)) || '; ';
  ok := true;
  begin perform public.agent_report_relab_fill(sa, (select jsonb_agg(jsonb_build_object('address', g || ' Rbsample Street', 'suburb', 'Rbvale')) from generate_series(1, 6) g)); ok := false; exception when others then ok := ok and sqlerrm like 'At most 5 homes%'; end;
  begin perform public.agent_report_relab_fill(sa, '[{"address": "12 Rbsample Street", "owner": "Someone"}]'); ok := false; exception when others then ok := ok and sqlerrm = 'Each home is {address, suburb, since}'; end;
  begin perform public.agent_report_relab_fill(sa, '[{"address": "12 Rbsample Street", "since": 1066}]'); ok := false; exception when others then ok := ok and sqlerrm = 'The year owned since can''t be read'; end;
  begin perform public.agent_report_relab_fill(sa, '[{"address": "<b>12</b> Rbsample Street"}]'); ok := false; exception when others then ok := ok and sqlerrm like 'A home''s address can''t be read%'; end;
  begin perform public.agent_report_relab_fill(sa, '{"none": true}'); ok := false; exception when others then ok := ok and sqlerrm like 'The finds must be a list%'; end;
  begin perform public.agent_report_relab_fill(se, '[]'); ok := false; exception when others then ok := ok and sqlerrm like 'That sign-up hasn''t been opened%'; end;
  out := out || 'fill refuses more than 5, other fields (an owner''s name), a bad year, markup, a non-list, an unopened sign-up: ' || (ok and (select relab_state is null from public.report_signups where id = sa)) || '; ';
  j := public.agent_report_relab_fill(sa, '[{"address": "12 Rbsample Street", "suburb": "St Rbclair", "since": 2016}, {"address": "4 Rbexample Road", "suburb": "Rbdale", "since": null}]');
  j2 := public.agent_report_relab_fill(sa, '[]');
  select * into v_r from public.report_signups where id = sa;
  out := out || 'filled once: 2 homes kept, suburb in the report''s spelling, and a second fill changes nothing: ' || (j->>'state' = 'found' and (j->>'n')::int = 2 and j2->>'already' = 'true'
    and v_r.relab_state = 'found' and jsonb_array_length(v_r.relab_finds) = 2 and v_r.relab_finds->0->>'suburb' = 'Saint Rbclair' and (v_r.relab_finds->0->>'since')::int = 2016
    and v_r.relab_looked_at is not null and v_r.relab_pick is null) || '; ';
  j := public.agent_report_relab_waiting();
  out := out || 'and it leaves the waiting list: ' || (not exists (select 1 from jsonb_array_elements(j) e where e->>'id' = sa::text)) || '; ';
  out := out || 'Lives in waits for Tim''s tick: ' || ((select public.report_lives_in(s)->>'source' from public.report_signups s where id = sa) = 'tick') || '; ';
  -- Tim's tick: a new place, the sign-up's own person its owner, the lead a seller lead there (068's path)
  ok := true;
  begin perform public.agent_report_relab_tick(sa, 2); ok := false; exception when others then ok := ok and sqlerrm = 'That home isn''t one of Relab''s finds for them'; end;
  begin perform public.agent_report_relab_tick(sa, 7); ok := false; exception when others then ok := ok and sqlerrm = 'Choose one of the homes, or None of these'; end;
  begin perform public.agent_report_relab_tick(se, 0); ok := false; exception when others then ok := ok and sqlerrm = 'Relab hasn''t been looked at for them yet'; end;
  j := public.agent_report_relab_tick(sa, 0);
  select * into v_r from public.leads where id = la; v_pid := v_r.property_id;
  out := out || 'a tick past the finds, out of range or before Relab refused: ' || ok || '; ';
  out := out || 'ticked: the lead is a seller lead at a new profile-only place, its place words filled: ' || (j->>'ok' = 'true' and j->>'linked' = 'true' and v_r.kind = 'seller'
    and (select profile_only from public.properties where id = v_pid) and v_r.place = '12 Rbsample Street, Saint Rbclair') || '; ';
  out := out || 'the sign-up''s person its owner (owner link source lead, the lead''s link, their part, the open step''s place): ' || (
    exists (select 1 from public.crm_property_links x join public.report_signups s on s.contact_id = x.contact_id where s.id = sa and x.property_id = v_pid and x.role = 'owner' and x.is_current and x.source = 'lead')
    and exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = la and x.property_id = v_pid and x.role = 'owner')
    and exists (select 1 from public.lead_people x where x.lead_id = la and x.part = 'owner')
    and (select property_id from public.crm_tasks where lead_id = la and done_at is null) = v_pid) || '; ';
  out := out || 'Lives in Saint Rbclair, from Relab: ' || (j->'lives'->>'source' = 'relab' and j->'lives'->>'suburb' = 'Saint Rbclair') || '; ';
  out := out || 'a line in the lead''s notes for Tim: ' || ((select notes from public.leads where id = la) like '%you ticked 12 Rbsample Street, Saint Rbclair as their home, so they are its owner on this lead.%') || '; ';
  j := public.agent_report_relab_tick(sa, 0);
  ok := false; begin perform public.agent_report_relab_tick(sa, -1); exception when others then ok := sqlerrm = 'You have already ticked for them'; end;
  out := out || 'the same tick again is harmless; another refused: ' || (j->>'again' = 'true' and ok and (select count(*) from public.properties where id = v_pid) = 1) || '; ';
  -- typed address wins
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tkb, 'rb-fu-net-b', '{"address": "7 Rbsample Road, Rbhill"}');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_report_relab_fill(sb, '[{"address": "9 Rbother Road", "suburb": "Rbdale", "since": 2001}]');
  select property_id into v_pid from public.leads where id = lb;
  j := public.agent_report_relab_tick(sb, 0);
  out := out || 'with an address they typed, a ticked home is not linked: Lives in is theirs, with Relab''s home as the note: ' || (j->>'linked' = 'false' and j->'lives'->>'source' = 'typed'
    and j->'lives'->>'suburb' = 'Rbhill' and j->'lives'->>'other' = '9 Rbother Road, Rbdale' and (select property_id from public.leads where id = lb) = v_pid
    and not exists (select 1 from public.crm_property_links x join public.properties p on p.id = x.property_id where p.address ilike '9 Rbother Road%')) || '; ';
  -- (second review) the same home written two ways is no "different home"
  out := out || 'the typed address and Relab''s, the same home written two ways: no note: ' || ((select public.report_lives_in(jsonb_populate_record(null::public.report_signups, to_jsonb(s)
      || jsonb_build_object('address', '12 Rbsample Street, Rbmosgiel', 'relab_finds', '[{"address": "12 Rbsample St", "suburb": "Rbmosgiel", "since": null}]'::jsonb, 'relab_pick', 0)))->>'other'
    from public.report_signups s where s.id = sb) is null
    and (select public.report_lives_in(jsonb_populate_record(null::public.report_signups, to_jsonb(s)
      || jsonb_build_object('address', '12 Rbsample Street, Rbmosgiel, Dunedin 9024', 'relab_finds', '[{"address": "12 Rbsample St", "suburb": "Rbmosgiel", "since": null}]'::jsonb, 'relab_pick', 0)))->>'other'
    from public.report_signups s where s.id = sb) is null
    and (select public.report_lives_in(jsonb_populate_record(null::public.report_signups, to_jsonb(s)
      || jsonb_build_object('address', '12 Rbsample Street', 'relab_finds', '[{"address": "12 Rbsample St", "suburb": "Rbmosgiel", "since": null}]'::jsonb, 'relab_pick', 0)))->>'other'
    from public.report_signups s where s.id = sb) is null) || '; ';
  -- (third review) Relab's suburb in the library's own spelling too (Mount as the library's Mt)
  out := out || 'Relab''s "Mount Rbcargill" is the library''s "Mt Rbcargill": ' || ((select public.report_lives_in(jsonb_populate_record(null::public.report_signups, to_jsonb(s)
      || jsonb_build_object('address', '', 'relab_finds', '[{"address": "8 Rbsample Road", "suburb": "Mount Rbcargill", "since": null}]'::jsonb, 'relab_pick', 0)))->>'suburb'
    from public.report_signups s where s.id = sb) = 'Mt Rbcargill') || '; ';
  -- none found
  j := public.agent_report_relab_fill(sc, '[]');
  out := out || 'none found: Not an owner on Relab: ' || (j->>'state' = 'none' and (select public.report_lives_in(s)->>'source' from public.report_signups s where id = sc) = 'none') || '; ';
  ok := false; begin perform public.agent_report_relab_tick(sc, 0); exception when others then ok := sqlerrm = 'That home isn''t one of Relab''s finds for them'; end;
  out := out || 'and nothing to tick but None of these: ' || (ok and public.agent_report_relab_tick(sc, -1)->'lives'->>'source' = 'none') || '; ';
  -- a home already on Tim's records is never joined (068's rule)
  perform set_config('request.jwt.claims', '', true);
  select x.property_id into v_pid from public.lead_property_for('3 Rbknown Lane, Rbvale') x;
  insert into public.leads (kind, place, property_id, came_from, created_by) values ('seller', '3 Rbknown Lane, Rbvale', v_pid, 'rb-fu other', 'rb-fu');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_report_relab_fill(sd, '[{"address": "3 Rbknown Lane", "suburb": "Rbvale"}]');
  j := public.agent_report_relab_tick(sd, 0);
  select * into v_r from public.leads where id = ld;
  out := out || 'a home already on your leads: not joined, nobody its owner, a line for Tim: ' || (j->>'linked' = 'false' and v_r.kind = 'buyer' and v_r.property_id is null
    and not exists (select 1 from public.crm_property_links where property_id = v_pid) and v_r.notes like '%already on your leads, so this lead was not joined to it.%'
    and j->'lives'->>'source' = 'relab') || '; ';
  perform set_config('request.jwt.claims', '', true);
  ok := false; begin perform public.agent_report_relab_tick(sa, 0); exception when others then ok := sqlerrm = 'Agent only'; end;
  v_n := 0;
  begin perform public.agent_report_relab_fill(sb, '[]'); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  begin perform public.agent_report_relab_waiting(); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  begin perform public.agent_report_waiting(); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  begin perform public.agent_report_follow(); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  begin perform public.agent_report_moves(); exception when others then if sqlerrm = 'Agent only' then v_n := v_n + 1; end if; end;
  out := out || 'not signed in as Tim: every one refused: ' || (ok and v_n = 5) || E';\n';

  -- ── 3 and 4. Lives in, looking at; where people look from ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_report_follow();
  out := out || 'the Leads cards: Lives in and looking at, per lead: ' || (
    exists (select 1 from jsonb_array_elements(j) e where e->>'lead_id' = la::text and e->'lives'->>'suburb' = 'Saint Rbclair' and e->'looked_at' = '["saint-rbclair", "rbhill"]'::jsonb)
    and exists (select 1 from jsonb_array_elements(j) e where e->>'lead_id' = lc::text and e->'lives'->>'source' = 'none')
    and not exists (select 1 from jsonb_array_elements(j) e where e->>'id' = se::text)) || '; ';
  j := public.agent_report_moves();
  out := out || 'where people look from: Saint Rbclair to saint-rbclair and to rbhill, Unknown to saint-rbclair, with who: ' || (
    exists (select 1 from jsonb_array_elements(j) e where e->>'from' = 'Saint Rbclair' and e->>'to' = 'saint-rbclair' and (e->>'n')::int = 1 and e->'who'->0->>'lead_id' = la::text)
    and exists (select 1 from jsonb_array_elements(j) e where e->>'from' = 'Saint Rbclair' and e->>'to' = 'rbhill')
    and exists (select 1 from jsonb_array_elements(j) e where e->>'from' = 'Unknown' and e->>'to' = 'saint-rbclair' and e->'who'->0->>'lead_id' = lc::text)) || '; ';
  j := public.agent_report_signups(la);
  out := out || 'agent_report_signups also gives the finds, the tick and Lives in: ' || (j->0->>'relab_state' = 'found' and (j->0->>'relab_pick')::int = 0
    and jsonb_array_length(j->0->'relab_finds') = 2 and j->0->'lives'->>'source' = 'relab' and j->0 ?& array['via', 'consent_words', 'suburbs_viewed', 'call_asked_at']) || E';\n';

  -- ── 5. the trail ──
  -- "Ask Tim to call me" (068) finds the trail's open step and brings it forward: still one open step
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_more(tkc, 'rb-fu-net-c', '{"call": true}');
  out := out || '"Ask Tim to call me" brings the trail''s step forward, no second step: ' || ((select count(*) from public.crm_tasks where lead_id = lc and done_at is null) = 1
    and (select title = 'Call Rbtest' and due_at <= now() from public.crm_tasks where lead_id = lc and done_at is null) and j->'person'->>'step' = 'true') || '; ';
  -- ticked done: a week after the sign-up, then a month, then nothing
  perform set_config('request.jwt.claims', agent, true);
  -- the call was made late (the sign-up was 6 days ago): the week check is never due sooner than 3 days after the tick
  update public.report_signups set created_at = created_at - interval '6 days' where id = sa;
  perform public.agent_lead_step(la, '{"done": true}');
  out := out || 'nothing more until Tim''s tap ends: ' || (not exists (select 1 from public.crm_tasks where lead_id = la and done_at is null)) || '; ';
  set constraints all immediate; set constraints all deferred;
  select * into v_t from public.crm_tasks where lead_id = la and done_at is null;
  out := out || 'ticked done late: "Week check: call Rbtest", 3 days after the tick, not the day after: ' || (v_t.title = 'Week check: call Rbtest' and v_t.source = 'report_trail:7'
    and v_t.due_at = now() + interval '3 days' and v_t.due_at > (select created_at + interval '7 days' from public.report_signups where id = sa) and v_t.property_id = (select property_id from public.leads where id = la)) || '; ';
  -- moved with the existing step editing: stays the trail's
  perform public.agent_lead_step(la, jsonb_build_object('title', 'Week check: call Rbtest', 'due_on', to_char((now() at time zone 'Pacific/Auckland')::date + 2, 'YYYY-MM-DD')));
  out := out || 'only the day moved with the step editing (same words): still the trail''s, and it carries on below: ' || ((select source = 'report_trail:7' and due_at > now() + interval '1 day' from public.crm_tasks where lead_id = la and done_at is null)) || '; ';
  perform public.agent_lead_step(la, '{"done": true}'); set constraints all immediate; set constraints all deferred;
  select * into v_t from public.crm_tasks where lead_id = la and done_at is null;
  out := out || 'then "Month check", 30 days after: ' || (v_t.title = 'Month check: call Rbtest' and v_t.source = 'report_trail:30'
    and v_t.due_at = (select created_at + interval '30 days' from public.report_signups where id = sa)) || '; ';
  perform public.agent_lead_step(la, '{"done": true}'); set constraints all immediate; set constraints all deferred;
  out := out || 'then the trail ends: ' || (not exists (select 1 from public.crm_tasks where lead_id = la and done_at is null) and (select count(*) from public.crm_tasks where lead_id = la) = 3) || '; ';
  -- Tim's own step in the same tap wins
  perform public.agent_lead_step(lb, jsonb_build_object('done', true, 'title', 'Rbtest own step', 'due_on', to_char((now() at time zone 'Pacific/Auckland')::date + 3, 'YYYY-MM-DD')));
  set constraints all immediate; set constraints all deferred;
  out := out || 'ticked with his own new step in the same tap: his step, no trail step beside it: ' || ((select count(*) from public.crm_tasks where lead_id = lb and done_at is null) = 1
    and (select title from public.crm_tasks where lead_id = lb and done_at is null) = 'Rbtest own step') || '; ';
  perform public.agent_lead_step(lb, '{"done": true}'); set constraints all immediate; set constraints all deferred;
  out := out || 'and ticking his own step never restarts the trail: ' || (not exists (select 1 from public.crm_tasks where lead_id = lb and done_at is null)) || '; ';
  -- I've connected: the trail stops
  perform public.agent_lead_connect(lc); set constraints all immediate; set constraints all deferred;
  out := out || '"I''ve connected": the open trail step is closed and nothing follows: ' || (not exists (select 1 from public.crm_tasks where lead_id = lc and done_at is null)) || '; ';
  -- closed: the trail stops
  perform public.agent_lead_close(ld, 'not_selling', ''); set constraints all immediate; set constraints all deferred;
  out := out || 'closed: the open trail step is closed and nothing follows: ' || (not exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '; ';
  perform public.agent_lead_reopen(ld); set constraints all immediate; set constraints all deferred;
  out := out || 'reopened: the trail does not start again: ' || (not exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '; ';
  -- (second review) a trail step still open on a closed lead (as when the stop found it held by a "Same person" join): the transaction
  -- that changes it closes it when it ends
  perform public.agent_lead_close(ld, 'not_selling', ''); set constraints all immediate; set constraints all deferred;
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values ('Call Rbtest', now(), (select contact_id from public.leads where id = ld), null, 'report_trail:1', ld);
  update public.crm_tasks set contact_id = contact_id where lead_id = ld and done_at is null;
  out := out || 'a trail step left open on a closed lead: open until the change ends, then closed: ' || (exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '/';
  set constraints all immediate; set constraints all deferred;
  out := out || (not exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '; ';
  perform public.agent_lead_reopen(ld); set constraints all immediate; set constraints all deferred;
  -- (second review) closed and reopened in the same transaction: the step stays (the stop reads the lead when the transaction ends)
  perform public.agent_lead_step(lb, jsonb_build_object('title', 'Rbtest keep step', 'due_on', to_char((now() at time zone 'Pacific/Auckland')::date + 3, 'YYYY-MM-DD')));
  update public.crm_tasks set source = 'report_trail:30' where lead_id = lb and done_at is null;
  perform public.agent_lead_close(lb, 'not_selling', ''); perform public.agent_lead_reopen(lb); set constraints all immediate; set constraints all deferred;
  out := out || 'closed and reopened before the tap ends: the trail step stays: ' || (exists (select 1 from public.crm_tasks where lead_id = lb and done_at is null and title = 'Rbtest keep step')) || '; ';
  update public.crm_tasks set done_at = now() where lead_id = lb and done_at is null; set constraints all immediate; set constraints all deferred;
  -- (third review) Tim's own words on a trail step make it his own step; only the day moved keeps it the trail's (above)
  perform set_config('request.jwt.claims', '', true);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Mine', 'email', 'rb-mine@example.com', 'mobile', '029 9999 9806', 'stamp', good), 'rb-fu-net-f');
  tkf := j->>'token'; sf := (j->>'id')::uuid;
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Sweep', 'email', 'rb-sweep@example.com', 'mobile', '029 9999 9807', 'stamp', good), 'rb-fu-net-g');
  tkg := j->>'token'; sg := (j->>'id')::uuid;
  perform public.report_public_report(tke, 'rb-fu-net-e'); perform public.report_public_report(tkf, 'rb-fu-net-f'); perform public.report_public_report(tkg, 'rb-fu-net-g');
  select lead_id into le from public.report_signups where id = se; select lead_id into lf from public.report_signups where id = sf; select lead_id into lg from public.report_signups where id = sg;
  out := out || 'three more opened, each with the trail''s first step: ' || ((select count(*) from public.crm_tasks where lead_id in (le, lf, lg) and done_at is null and source = 'report_trail:1') = 3) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_step(le, jsonb_build_object('title', 'Rbtest my own reminder', 'due_on', to_char((now() at time zone 'Pacific/Auckland')::date + 4, 'YYYY-MM-DD')));
  out := out || 'new words on the trail step: his own step now (source lead, as agent_lead_step gives one), his words and day: ' || (
    (select source = 'lead' and title = 'Rbtest my own reminder' and due_at > now() + interval '3 days' from public.crm_tasks where lead_id = le and done_at is null)) || '; ';
  perform public.agent_lead_connect(le); set constraints all immediate; set constraints all deferred;
  out := out || 'then "I''ve connected": his step stays open: ' || (exists (select 1 from public.crm_tasks where lead_id = le and done_at is null and title = 'Rbtest my own reminder')) || '; ';
  perform public.agent_lead_step(lf, jsonb_build_object('title', 'Rbtest phone after the open home', 'due_on', to_char((now() at time zone 'Pacific/Auckland')::date + 1, 'YYYY-MM-DD')));
  perform public.agent_lead_step(lf, '{"done": true}'); set constraints all immediate; set constraints all deferred;
  out := out || 'new words, then ticked: no "Week check", nothing open: ' || (not exists (select 1 from public.crm_tasks where lead_id = lf and done_at is null)
    and (select count(*) from public.crm_tasks where lead_id = lf) = 1) || '; ';
  -- (third review) the safety net: a trail step left open on a closed lead (the stop's tries ran out) is closed by the next trail tick
  -- anywhere, and by the next stop
  perform public.agent_lead_close(ld, 'not_selling', ''); set constraints all immediate; set constraints all deferred;
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values ('Call Rbtest', now(), null, null, 'report_trail:1', ld);
  set constraints all immediate; set constraints all deferred;
  out := out || 'a trail step left open on a closed lead: ' || (exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)) || '; ';
  perform public.agent_lead_step(lg, '{"done": true}'); set constraints all immediate; set constraints all deferred;
  out := out || 'closed by the next trail tick (on another lead), which still makes its own "Week check": ' || (not exists (select 1 from public.crm_tasks where lead_id = ld and done_at is null)
    and exists (select 1 from public.crm_tasks where lead_id = lg and done_at is null and source = 'report_trail:7')) || '; ';
  insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values ('Call Rbtest', now(), null, null, 'report_trail:1', ld);
  set constraints all immediate; set constraints all deferred;
  perform public.agent_lead_close(lg, 'not_selling', ''); set constraints all immediate; set constraints all deferred;
  out := out || 'and by the next stop (on another lead), which closes its own: ' || (not exists (select 1 from public.crm_tasks where lead_id in (ld, lg) and done_at is null)) || '; ';
  out := out || 'the safety net never touches a step of Tim''s own: ' || (exists (select 1 from public.crm_tasks where lead_id = le and done_at is null and source = 'lead')) || '; ';
  perform set_config('request.jwt.claims', '', true);
  -- a second sign-up of the same person on their open sales report lead never restarts it (the lead is reused, it already had a trail)
  update public.report_signups set lead_id = null where id = sb;
  update public.report_signups set lead_id = lb where id = sb;
  out := out || 'a lead that had a trail never starts it again: ' || (not exists (select 1 from public.crm_tasks where lead_id = lb and done_at is null)) || '; ';
  -- (third review) nor when Tim's words replaced its trail step (no trail step left on it): another sign-up joining it starts nothing
  update public.report_signups set lead_id = null where id = sg;
  update public.report_signups set lead_id = lf where id = sg;
  out := out || 'a reused lead whose trail step Tim reworded never starts again: ' || (not exists (select 1 from public.crm_tasks where lead_id = lf and done_at is null)
    and not exists (select 1 from public.crm_tasks where lead_id = lf and source like 'report\_trail:%')) || '; ';
  out := out || 'nothing sent to LockedOn: ' || (not exists (select 1 from public.leads where id in (la, lb, lc, ld, le, lf, lg) and lockedon_added_at is not null)) || '; ';
  out := out || 'the signing guard still unchanged: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before) || ';';

  out := case when out ~ '[A-Z]{4,}' or out ~ 'false' then 'PROBLEMS: ' || (select count(*) from regexp_matches(out, '(false|[A-Z]{4,})', 'g')) else 'all checks passed' end || E'\n' || out;
  raise exception 'ROLLBACK %', out;
end $t$;
