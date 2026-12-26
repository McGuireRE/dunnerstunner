-- Rollback test for the outreach migration (Prospecting; tests/outreach-rollback.js puts the migration inside the block). One statement
-- applies it, runs the checks and then raises, which undoes it all: nothing is kept. Each check ends "true"; "false" means something was
-- wrong; the first line counts them. Everything in it is invented (people and streets named Rb..., emails at example.com, phones
-- 021 000 9xxx). It reads the agents table (who may sign in) for one email. It prints true or false only. On live it waits at most 3
-- seconds for any lock, then stops with everything as it was.
-- LIVE BEFORE IT, or it stops in words with nothing run: 072, 083 ("Same person" never loses a no), 097 (the check for doubles), 082 (photos), 098
-- (Your campaign), 081_directory (lawyers and agents), 099 (Leads and People as picture tiles) and 101 (Contact chips), each as it is in the repository: the migration
-- itself stops when one of the eight functions it replaces isn't the text it was written from.
do $t$
declare out text := ''; j jsonb; j2 jsonb; b jsonb; ok boolean; n integer; m integer; e text; t0 timestamptz; ms integer; fast text;
  td date := (now() at time zone 'Pacific/Auckland')::date; ba uuid; bb uuid; bc uuid; bd uuid; r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r6 uuid; r7 uuid; r8 uuid; x uuid; y uuid; c1 uuid; c2 uuid; l1 uuid; s1 uuid; p1 uuid; ag uuid; ag2 uuid;
  tabs text[] := array['outreach_batches', 'outreach_rows', 'outreach_events', 'outreach_stops'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  others_before text; others_after text; rels_before text; rels_after text; made_before text; made_after text; bad text; st text; wh text; ac text; a1 text; k text; fns0 jsonb; many boolean := __MANY__; joins text[] := array['double_known', 'double_take', 'double_side', 'double_plan', 'agent_person_double_join', 'agent_goal_double_join', 'person_join_take', 'agent_person_link_resolve'];
begin
  perform set_config('lock_timeout', '3s', true);
  if to_regclass('public.licensees') is null or to_regclass('public.lawyers') is null then raise exception 'STOPPED: the lawyers and agents tables are not here yet, so nothing was run'; end if;
  if to_regprocedure('public.person_join_take(uuid)') is null then raise exception 'STOPPED: 099 (Leads and People as picture tiles) goes live before this, so nothing was run'; end if;
  if to_regprocedure('public.met_person_join(uuid,uuid,uuid)') is null then raise exception 'STOPPED: 101 (Contact chips) goes live before this, so nothing was run'; end if;
  if to_regclass('public.outreach_rows') is not null then raise exception 'STOPPED: outreach is here already, so nothing was run'; end if;
  t0 := clock_timestamp();
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (joins);
  select jsonb_object_agg(p.proname, jsonb_build_object('t', pg_get_functiondef(p.oid), 'a', p.proacl::text)) into fns0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins);
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S')), '')
    || coalesce((select string_agg(to_jsonb(y1)::text, ',' order by y1.schemaname, y1.tablename, y1.policyname) from pg_policies y1), '')
    || coalesce((select string_agg(pg_get_constraintdef(k.oid), ',' order by k.oid) from pg_constraint k where k.connamespace = 'public'::regnamespace), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal), '')) into rels_before;

  $mig$__MIGRATION__$mig$;

  -- ── additive, and who may do what ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?outreach(_|$)' and p.proname <> all (joins);
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S') and c.relname !~ '^outreach_'), '')
    || coalesce((select string_agg(to_jsonb(y1)::text, ',' order by y1.schemaname, y1.tablename, y1.policyname) from pg_policies y1 where not (y1.schemaname = 'public' and y1.tablename = any (tabs))), '')
    || coalesce((select string_agg(pg_get_constraintdef(k.oid), ',' order by k.oid) from pg_constraint k where k.connamespace = 'public'::regnamespace and k.conrelid::regclass::text !~ 'outreach_'), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal and t.tgrelid::regclass::text !~ 'outreach_'), '')) into rels_after;
  out := out || 'no other function, table, constraint, policy, trigger or grant changed: ' || (others_before = others_after and rels_before = rels_after) || '; ';
  select count(*) = 8 and bool_and(p.proacl::text is not distinct from fns0->p.proname->>'a' and (select string_agg(ln, E'\n' order by no1) from regexp_split_to_table(pg_get_functiondef(p.oid), E'\n') with ordinality q1(ln, no1) where ln !~ '-- 103' and ln !~ '^\s*--')
      = (select string_agg(ln, E'\n' order by no1) from regexp_split_to_table(fns0->p.proname->>'t', E'\n') with ordinality q1(ln, no1) where ln !~ '^\s*--')) into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins);
  out := out || 'the eight joining functions are as they were but for lines marked 103, who may call them too: ' || ok || '; ';
  select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert, update, delete, truncate, references, trigger')
      and not has_table_privilege('anon', c.oid, 'select, insert, update, delete, truncate, references, trigger') and not has_table_privilege('service_role', c.oid, 'select, insert, update, delete, truncate')
      and (select count(*) = 1 and bool_and(y1.cmd = 'SELECT' and y1.qual ~ 'is_agent') from pg_policies y1 where y1.schemaname = 'public' and y1.tablename = c.relname)) and count(*) = 4
    into ok from pg_class c where c.relnamespace = 'public'::regnamespace and c.relname = any (tabs);
  out := out || 'the four tables have row security, one read policy for Tim, and nobody writes to them directly: ' || ok || '; ';
  select count(*) = 11 and bool_and(p.prosecdef and p.proconfig = array['search_path=public'] and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')
      and p.prosrc ~ '^[^;]*(;[^;]*)*?begin\s+if not public\.is_agent\(\) then raise') into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^agent_outreach';
  out := out || 'Tim''s eleven functions: security definer, is_agent checked first, closed to anon: ' || ok || '; ';
  select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('service_role', p.oid, 'execute') and p.proconfig = array['search_path=public']) into ok
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^outreach_';
  out := out || 'the helpers are nobody''s to call: ' || ok || '; ';
  foreach e in array array['', stranger] loop
    perform set_config('request.jwt.claims', e, true); n := 0;
    begin perform public.agent_outreach(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_file('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_batch(gen_random_uuid()); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_row(gen_random_uuid()); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_mark('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_reply('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_decide(gen_random_uuid(), '{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_next(gen_random_uuid(), '{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_stop('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_results(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_sweep(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    out := out || case when e = '' then 'nobody signed in' else 'someone who isn''t Tim' end || ' is refused by all eleven: ' || (n = 11) || '; ';
  end loop;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_outreach();
  out := out || 'empty at first: ' || (j->'batches' = '[]' and j->'next' = '[]' and public.agent_outreach_results()->'batches' = '[]') || '; ';

  -- @@1
  -- ── names on a title ──
  out := out || 'names: two sharing a surname, a list, and trustees each apart: ' || (public.outreach_people('"Rba and Rbb Rbexample"') = array['Rba Rbexample', 'Rbb Rbexample'] and public.outreach_people('"Mr Rba & Mrs Rbb Rbexample"') = array['Rba Rbexample', 'Rbb Rbexample']
    and public.outreach_people('"Rba Rbone, Rbb Rbtwo and Rbc Rbthree as trustees of the Rb Trust"') = array['Rba Rbone', 'Rbb Rbtwo', 'Rbc Rbthree'] and public.outreach_people('["Rba Rbone", "Rbb Rbtwo"]') = array['Rba Rbone', 'Rbb Rbtwo']) || '; ';
  out := out || 'a company stays whole: ' || (public.outreach_people('"Rbsmith and Sons Limited"') = array['Rbsmith and Sons Limited'] and public.outreach_people('"Rba Rbone and Rbsample Trustees Limited"') = array['Rba Rbone', 'Rbsample Trustees Limited'] and public.outreach_people('null') = '{}') || '; ';
  out := out || 'Parish is a surname, and a parish council isn''t one: ' || (public.outreach_people('"Ann Parish and Ben Sample"') = array['Ann Parish', 'Ben Sample'] and public.outreach_body('Rbvale Parish Council') and public.outreach_body('The Parish of Rbvale') and not public.outreach_body('Ann Parish')) || '; ';
  out := out || 'the surname first is one person, titles are nobody, and a list lends its surname: ' || (public.outreach_people('"Rbplacer, Rbjon"') = array['Rbjon Rbplacer'] and public.outreach_people('"Rbplacer, Rbjon Rbpeter"') = array['Rbjon Rbpeter Rbplacer']
    and public.outreach_people('"Rbplacer, Rbjon and Rbmary"') = array['Rbjon Rbplacer', 'Rbmary Rbplacer'] and public.outreach_people('"Rbplacer, Rbjon, Rbother, Rbann"') = array['Rbjon Rbplacer', 'Rbann Rbother'] and public.outreach_people('"RBPLACER, Rbjon; RBOTHER, Rbann"') = array['Rbjon RBPLACER', 'Rbann RBOTHER']
    and public.outreach_people('"Rba, Rbb and Rbc Rbexample"') = array['Rba Rbexample', 'Rbb Rbexample', 'Rbc Rbexample'] and public.outreach_people('"Mr & Mrs J Rbplacer"') = array['J Rbplacer'] and public.outreach_people('"Mr and Mrs Rbplacer"') = array['Rbplacer']
    and public.outreach_people('["Rbplacer, Rbjon", "Rbother, Rbann"]') = array['Rbjon Rbplacer', 'Rbann Rbother']) || '; ';
  -- ── addresses ──
  out := out || 'a unit in a range: its street, its number, one key however it is spaced: ' || ((select count(distinct public.outreach_key(v.a, 'Rbvale')) = 1 and bool_and(public.outreach_street(v.a) = 'Rbname Street') and bool_and(public.outreach_house(public.outreach_key(v.a, 'Rbvale')) = 9)
      from (values ('9/9 - 9 Rbname Street'), ('9/9-9 Rbname Street'), ('9 / 9 -9 Rbname St'), ('Flat 9, 9-9 Rbname Street'), ('Unit 9/9' || U&'\2013' || '9 Rbname Street')) v(a) where public.outreach_street(v.a) <> 'Rbname St')
    and public.outreach_street('9/11-13 Rbname Street, Rbvale') = 'Rbname Street' and public.outreach_key('9/11-13 Rbname Street', 'Rbvale') = '9/11-13 rbname st|rbvale' and public.outreach_street('Flat Rbush Road') = 'Flat Rbush Road') || '; ';
  out := out || 'a suburb spaced another way is the same address, on the street''s end too: ' || (public.outreach_key('4 Rbname Street', 'Rb Vale') = public.outreach_key('4 Rbname St', 'Rbvale') and public.outreach_key('4 Rbname Street Rb Vale', 'Rbvale') = public.outreach_key('4 Rbname St, Rb Vale', 'Rbvale')) || '; ';
  out := out || 'a surname alone, or an initial, never fits: ' || (not public.outreach_fits('rbagent', 'rbagent') and not public.outreach_fits('j rbagent', 'jane rbagent') and public.outreach_fits('jane rbagent', 'jane mary rbagent')) || '; ';

  -- ── the lists to screen against ──
  insert into public.agencies (agency, office, company, source, first_seen, last_seen) values ('Rb Realty', 'Rbhill', 'Rbgroup Realty Limited', 'rea', td, td) returning id into ag;
  insert into public.agencies (agency, office, company, source, first_seen, last_seen) values ('McGuire Real Estate', 'Rbtown', 'McGuire Real Estate Limited', 'rea', td, td) returning id into ag2;
  insert into public.licensees (name, agency_id, source, first_seen, last_seen) values ('Jane Mary Rbagent', ag, 'rea', td, td), ('Rbown Rbteam', ag2, 'rea', td, td), ('Rbsolo', ag, 'rea', td, td);
  insert into public.licensees (name, agency_id, source, first_seen, last_seen, gone_at) values ('Rbgone Rbformer', ag, 'rea', td, td, now());
  insert into public.lawyers (name, source, first_seen, last_seen) values ('Kim Rblawyer', 'nzls', td, td);
  made_before := (select count(*) from public.leads) || '|' || (select count(*) from public.properties) || '|' || (select count(*) from public.crm_contacts) || '|' || (select count(*) from public.person_links) || '|' || (select count(*) from public.crm_tasks);

  -- ── filing ──
  b := jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-hilltop-1', 'name', 'Rbhilltop 1', 'kind', 'letter', 'suburb', 'Rbhilltop', 'printed_on', td - 20, 'rows', jsonb_build_array(
    jsonb_build_object('walk', 2, 'address', '4 Rbsample Street', 'side', 'uphill', 'names', 'Cee Rbplaceholder', 'note', 'Corner section'),
    jsonb_build_object('walk', 1, 'address', '2 Rbsample Street', 'side', 'uphill', 'names', 'Rba and Rbb Rbexample'),
    jsonb_build_object('walk', 3, 'address', '6 Rbsample Street', 'names', jsonb_build_array('Dee Rbinvented', 'Eee Rbinvented')),
    jsonb_build_object('walk', 4, 'address', '8 Rbsample Street', 'names', 'Jane Rbagent'),
    jsonb_build_object('walk', 5, 'address', '10 Rbsample Street', 'names', 'Rbx Rbone, Rby Rbtwo and Kim Rblawyer'),
    jsonb_build_object('walk', 6, 'address', '12 Rbsample Street', 'names', 'Kim Rblawyer'),
    jsonb_build_object('walk', 7, 'address', '14 Rbsample Street', 'names', 'Kim Rblawyer and Rbz Rbpartner'),
    jsonb_build_object('walk', 8, 'address', '16 Rbsample Street', 'names', 'Rbown Rbteam'),
    jsonb_build_object('walk', 9, 'address', '18 Rbsample Street', 'names', 'Rbgone Rbformer'),
    jsonb_build_object('walk', 10, 'address', '20 Rbsample Street', 'names', 'Someone Rbagent'),
    jsonb_build_object('walk', 11, 'address', '19 B Rbsample St', 'names', 'Eff Rbstandin'),
    jsonb_build_object('walk', 12, 'address', '19b Rbsample Street, Rbhilltop', 'names', 'Eff Rbstandin'),
    jsonb_build_object('walk', 13, 'address', '', 'names', 'No Rbaddress'),
    jsonb_build_object('walk', 14, 'address', 'x', 'names', 'Short')));
  j := public.agent_outreach_file(b); ba := (j->>'batch_id')::uuid;
  out := out || 'a batch files, naming what it couldn''t and why: ' || ((j->>'added')::int = 11 and jsonb_array_length(j->'skipped') = 3 and j->'skipped'->0->>'why' = 'The same address as row 11' and j->'skipped'->1->>'why' = 'No address' and not (j->>'already')::boolean) || '; ';
  j2 := public.agent_outreach_batch(ba);
  out := out || 'in walking order, with its street, number and side: ' || (j2->'rows'->0->>'address' = '2 Rbsample Street' and j2->'rows'->1->>'street' = 'Rbsample Street' and (j2->'rows'->1->>'house_no')::int = 4 and j2->'rows'->1->>'side' = 'uphill') || '; ';
  select id into r1 from public.outreach_rows where batch_id = ba and walk = 1; select id into r2 from public.outreach_rows where batch_id = ba and walk = 2; select id into r3 from public.outreach_rows where batch_id = ba and walk = 3;
  select id into r4 from public.outreach_rows where batch_id = ba and walk = 4; select id into r5 from public.outreach_rows where batch_id = ba and walk = 5; select id into r6 from public.outreach_rows where batch_id = ba and walk = 11;
  out := out || 'an agent (a middle name given or not) is to check, never decided for him: ' || (select send = 'check' and why = 'agent' and flags->0->'who' = '["Jane Rbagent"]' from public.outreach_rows where id = r4) || '; ';
  out := out || 'a surname the same as an agent''s says nothing: ' || (select send = 'send' and flags = '[]' from public.outreach_rows where batch_id = ba and walk = 10) || '; ';
  out := out || 'McGuire''s own people, and someone off the register, are not flagged: ' || (select bool_and(send = 'send' and flags = '[]') from public.outreach_rows where batch_id = ba and walk in (8, 9)) || '; ';
  out := out || 'a lawyer with two others on the title is to check: ' || (select send = 'check' and why = 'trustee' and flags->0->'who' = '["Kim Rblawyer"]' and (flags->0->>'others')::int = 2 from public.outreach_rows where id = r5) || '; ';
  out := out || 'a lawyer alone, or with one other, is an owner like anyone else: ' || (select bool_and(send = 'send' and flags = '[]') from public.outreach_rows where batch_id = ba and walk in (6, 7)) || '; ';
  made_after := (select count(*) from public.leads) || '|' || (select count(*) from public.properties) || '|' || (select count(*) from public.crm_contacts) || '|' || (select count(*) from public.person_links) || '|' || (select count(*) from public.crm_tasks);
  out := out || 'filing makes no property, person, lead or step: ' || (made_before = made_after) || '; ';
  -- refused whole
  n := 0; m := (select count(*) from public.outreach_rows);
  begin perform public.agent_outreach_file(b || '{"format":"x"}'); exception when others then n := n + 1; end;
  begin perform public.agent_outreach_file(b || '{"batch":"x"}'); exception when others then n := n + 1; end;
  begin perform public.agent_outreach_file(b || '{"kind":"flyer"}'); exception when others then n := n + (sqlerrm ~ 'here already as letters')::int; end;
  begin perform public.agent_outreach_file(b || '{"batch":"rb-none","rows":[]}'); exception when others then n := n + 1; end;
  begin perform public.agent_outreach_file(b || '{"batch":"rb-none","rows":[{"address":""}]}'); exception when others then n := n + 1; end;
  out := out || 'a wrong batch is refused and leaves nothing: ' || (n = 5 and m = (select count(*) from public.outreach_rows) and not exists (select 1 from public.outreach_batches where batch_key = 'rb-none')) || '; ';

  -- ── deciding ──
  j := public.agent_outreach_decide(r4, '{"do":"leave_out"}');
  out := out || 'the agent''s home left out: ' || (j->>'send' = 'left_out' and j->>'why' = 'agent') || '; ';
  j := public.agent_outreach_decide(r5, '{"do":"lawyer_off"}');
  out := out || 'the lawyer left off the letter, the title as it was: ' || (j->>'send' = 'send' and j->>'names_on_letter' = 'Rbx Rbone and Rby Rbtwo' and j->>'names' = 'Rbx Rbone, Rby Rbtwo and Kim Rblawyer') || '; ';
  j := public.agent_outreach_decide(r5, '{"do":"all_names"}'); out := out || 'or all the names kept: ' || (j->>'names_on_letter' = j->>'names') || '; '; perform public.agent_outreach_decide(r5, '{"do":"lawyer_off"}');
  j := public.agent_outreach_decide(r4, '{"do":"send"}'); ok := j->>'send' = 'send'; j := public.agent_outreach_decide(r4, '{"do":"leave_out"}'); n := (select count(*) from public.outreach_events where row_id = r4); perform public.agent_outreach_decide(r4, '{"do":"leave_out"}');
  out := out || 'a choice can be changed, and the same one twice is once: ' || (ok and j->>'send' = 'left_out' and n = (select count(*) from public.outreach_events where row_id = r4)) || '; ';
  n := 0; begin perform public.agent_outreach_decide(r1, '{"do":"lawyer_off"}'); exception when others then n := n + 1; end; begin perform public.agent_outreach_decide(r1, '{"do":"different"}'); exception when others then n := n + 1; end; begin perform public.agent_outreach_decide(r1, '{"do":"x"}'); exception when others then n := n + 1; end;
  out := out || 'a choice that doesn''t belong is refused: ' || (n = 3) || '; ';

  -- ── ticking, late, twice and out of order ──
  j := public.agent_outreach_mark(jsonb_build_object('ticks', jsonb_build_array(jsonb_build_object('row', r1, 'what', 'delivered', 'on', td, 'at', now() - interval '3 minutes', 'client_key', 'rbtick-0001'))));
  out := out || 'a tick: ' || (j->'done'->0->>'ok' = 'true' and (select delivered_on = td from public.outreach_rows where id = r1)) || '; ';
  n := (select count(*) from public.outreach_events where row_id = r1);
  j := public.agent_outreach_mark(jsonb_build_object('ticks', jsonb_build_array(jsonb_build_object('row', r1, 'what', 'delivered', 'on', td, 'at', now() - interval '3 minutes', 'client_key', 'rbtick-0001'))));
  out := out || 'sent twice, it is one: ' || (j->'done'->0->>'already' = 'true' and n = (select count(*) from public.outreach_events where row_id = r1)) || '; ';
  -- off at 1 minute ago, arriving before an older tick of 2 minutes ago
  perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'undo', 'at', now() - interval '1 minute', 'client_key', 'rbtick-0003'));
  perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'delivered', 'at', now() - interval '2 minutes', 'client_key', 'rbtick-0002'));
  out := out || 'the newest tap wins by when it was tapped, not when it arrived: ' || (select delivered_on is null from public.outreach_rows where id = r1) || '; ';
  perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'delivered', 'at', now() + interval '3 days', 'client_key', 'rbtick-0004'));
  perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'undo', 'at', now() + interval '1 day', 'client_key', 'rbtick-0005'));
  out := out || 'a phone with a fast clock doesn''t win for ever: ' || (select delivered_on is null from public.outreach_rows where id = r1) || '; ';
  perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'delivered', 'client_key', 'rbtick-0006'));
  j := public.agent_outreach_mark(jsonb_build_object('ticks', jsonb_build_array(jsonb_build_object('row', r4, 'what', 'delivered', 'client_key', 'rbtick-0010'), jsonb_build_object('row', gen_random_uuid(), 'what', 'delivered', 'client_key', 'rbtick-0011'),
    jsonb_build_object('row', r2, 'what', 'delivered', 'client_key', 'rbtick-0001'), jsonb_build_object('row', r2, 'what', 'delivered', 'on', td + 1, 'client_key', 'rbtick-0012'), jsonb_build_object('row', r2, 'what', 'delivered', 'on', td, 'client_key', 'rbtick-0013'))));
  out := out || 'one that is refused says why and never holds up the rest: ' || (j->'done'->0->>'why' = 'This one is left out' and j->'done'->1->>'ok' = 'false' and j->'done'->2->>'ok' = 'false' and j->'done'->3->>'why' = 'Check the day' and j->'done'->4->>'ok' = 'true' and (select delivered_on = td from public.outreach_rows where id = r2)) || '; ';
  j := public.agent_outreach_mark(jsonb_build_object('row', r4, 'what', 'delivered', 'at', now() - interval '2 days', 'client_key', 'rbtick-0014'));
  out := out || 'one delivered before it was left out still counts: ' || (j->'done'->0->>'ok' = 'true' and (select delivered_on = td - 2 from public.outreach_rows where id = r4)) || '; '; perform public.agent_outreach_mark(jsonb_build_object('row', r4, 'what', 'undo', 'client_key', 'rbtick-0015'));
  perform public.agent_outreach_mark(jsonb_build_object('row', r6, 'what', 'not_delivered', 'why', 'Dog at the gate', 'client_key', 'rbtick-0020'));
  out := out || 'couldn''t deliver, with why: ' || (select undelivered = 'Dog at the gate' and delivered_on is null from public.outreach_rows where id = r6) || '; ';
  j := public.agent_outreach_batch(ba); n := (j->>'to_walk')::int;
  j2 := public.agent_outreach_mark(jsonb_build_object('what', 'rest', 'batch', ba, 'client_key', 'rbrest-0001'));
  out := out || 'mark the rest: every one still to walk, and only those: ' || (n = 7 and (j2->'done'->0->>'marked')::int = 7 and (select bool_and(delivered_on is null) from public.outreach_rows where id in (r4, r6))) || '; ';
  j := public.agent_outreach_batch(ba); out := out || 'and the batch is finished: ' || (j->>'finished_at' is not null and (j->>'to_walk')::int = 0 and (j->>'delivered')::int = 9) || '; ';
  perform public.agent_outreach_mark(jsonb_build_object('row', r3, 'what', 'undo', 'client_key', 'rbtick-0030'));
  ok := public.agent_outreach_batch(ba)->>'finished_at' is null; j2 := public.agent_outreach_mark(jsonb_build_object('what', 'rest', 'batch', ba, 'at', now() - interval '1 second', 'client_key', 'rbrest-0001'));
  out := out || 'a tick taken off opens it again, and the rest sent twice leaves that alone: ' || (ok and (j2->'done'->0->>'marked')::int = 0 and (select delivered_on is null from public.outreach_rows where id = r3)) || '; ';
  -- filed again: nothing changes, ticks stay; a new address is added
  select md5(string_agg(to_jsonb(q)::text, ',' order by q.id)) || (select count(*) from public.outreach_events) into e from public.outreach_rows q;
  j := public.agent_outreach_file(b);
  out := out || 'the same batch again changes nothing and undoes no tick: ' || ((j->>'already')::boolean and (j->>'added')::int = 0 and (j->>'same')::int = 11 and e = (select md5(string_agg(to_jsonb(q)::text, ',' order by q.id)) || (select count(*) from public.outreach_events) from public.outreach_rows q)) || '; ';

  -- ── replies ──
  j := public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'offer', 'note', 'In autumn', 'phone', '021 000 9001', 'email', 'Cee@Example.com', 'appointment', td + 5, 'client_key', 'rbreply-0001'));
  out := out || 'a reply, with a phone, an email and an appointment: ' || (j->>'said' = 'offer' and j->>'phone' = '021 000 9001' and j->>'email' = 'cee@example.com' and (j->>'needs_next')::boolean and (j->>'appointment_on')::date = td + 5) || '; ';
  n := (select count(*) from public.outreach_events where row_id = r2); j := public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'offer', 'client_key', 'rbreply-0001'));
  out := out || 'sent twice, it is one: ' || ((j->>'already_saved')::boolean and n = (select count(*) from public.outreach_events where row_id = r2)) || '; ';
  out := out || 'what a reply needs next is at the top: ' || (public.agent_outreach()->'next'->0->>'id' = r2::text) || '; ';
  n := 0; begin perform public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'x', 'client_key', 'rbreply-0002')); exception when others then n := n + 1; end; begin perform public.agent_outreach_reply(jsonb_build_object('row', r2, 'said', 'offer', 'client_key', 'rbreply-0002')); exception when others then n := n + 1; end;
  begin perform public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'offer', 'email', 'nope', 'client_key', 'rbreply-0002')); exception when others then n := n + 1; end; begin perform public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'offer')); exception when others then n := n + 1; end;
  out := out || 'a reply with something missing or wrong is refused: ' || (n = 4) || '; ';
  perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'said', 'came_back', 'client_key', 'rbreply-0003'));
  out := out || 'a letter that came back is not a reply: ' || (select came_back_on = td and replied_at is null and not public.outreach_needs_next(q) from public.outreach_rows q where q.id = r1) || '; ';

  -- ── the search ──
  j := public.agent_outreach('4 rbsamp'); out := out || 'the search: a bit of the address, number 4 before 14: ' || (j->'rows'->0->>'id' = r2::text and (j->>'total')::int = 1) || '; ';
  out := out || 'words in any order, macrons ignored, by name or suburb: ' || (public.agent_outreach('rbplaceh' || U&'\014D' || 'lder cee')->'rows'->0->>'id' = r2::text and (public.agent_outreach('rbhilltop rbsample')->>'total')::int = 11) || '; ';
  out := out || 'by the phone number: ' || (public.agent_outreach('021 0009001')->'rows'->0->>'id' = r2::text) || '; ';
  out := out || 'Rd and Road alike: ' || ((public.agent_outreach('19b rbsample street')->>'total')::int = 1) || '; ';

  -- ── the same address later: its history and the warning ──
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-hilltop-2', 'name', 'Rbhilltop 2', 'kind', 'letter', 'suburb', 'Rbhilltop', 'printed_on', td, 'rows', jsonb_build_array(
    jsonb_build_object('address', '4 Rbsample St, Rbhilltop, Dunedin', 'names', 'Cee Rbplaceholder'), jsonb_build_object('address', '2 Rbsample Street', 'names', 'Rba and Rbb Rbexample'), jsonb_build_object('address', '30 Rbsample Street', 'names', 'Gee Rbmadeup'),
    jsonb_build_object('address', '32 Rbsample Street', 'names', 'Rba Rbexample'), jsonb_build_object('address', '34 Rbsample Street', 'names', 'Haych Rbmadeup')))); bb := (j->>'batch_id')::uuid;
  select id into r7 from public.outreach_rows where batch_id = bb and walk = 1;
  out := out || 'written to in the last six months is to check: ' || (select send = 'check' and why = 'lately' and flags->0->>'batch' = 'Rbhilltop 1' from public.outreach_rows where id = r7) || '; ';
  out := out || 'a letter that came back doesn''t count as written to: ' || (select send = 'send' from public.outreach_rows where batch_id = bb and walk = 2) || '; ';
  out := out || 'one address, its whole letter history: ' || (jsonb_array_length(public.agent_outreach_row(r7)->'letters') = 1 and public.agent_outreach_row(r7)->'letters'->0->>'id' = r2::text and jsonb_array_length(public.agent_outreach_row(r7)->'letters'->0->'events') >= 3) || '; ';
  j := public.agent_outreach_decide(r7, '{"do":"send"}'); out := out || 'send anyway: ' || (j->>'send' = 'send') || '; ';
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-flyer-1', 'name', 'Rbflyer', 'kind', 'flyer', 'suburb', 'Rbhilltop', 'rows', jsonb_build_array(jsonb_build_object('address', '4 Rbsample Street'), jsonb_build_object('address', '99 Rbsample Street')))); bc := (j->>'batch_id')::uuid;
  out := out || 'a flyer drop needs no names, and a letter lately doesn''t stop it: ' || ((j->>'to_check')::int = 0 and (j->>'added')::int = 2) || '; ';

  -- ── do not contact ──
  select id into r8 from public.outreach_rows where batch_id = ba and walk = 1;
  perform public.agent_outreach_mark(jsonb_build_object('row', r8, 'what', 'delivered', 'client_key', 'rbtick-0040'));
  j := public.agent_outreach_reply(jsonb_build_object('row', r8, 'how', 'texted', 'said', 'stop', 'who', jsonb_build_array('Rba Rbexample'), 'client_key', 'rbreply-0010')); s1 := (j->'stops'->0->>'id')::uuid;
  out := out || 'do not contact is kept, for the one who asked, and closes the row: ' || (j->>'outcome' = 'closed' and (select names = 'Rba Rbexample' and folds = array['rba rbexample'] and asked_on = td from public.outreach_stops where id = s1)) || '; ';
  out := out || 'the letters still to go are left out, there and at any address: ' || (select count(*) = 2 and bool_and(send = 'left_out' and why = 'stop') from public.outreach_rows where batch_id = bb and walk in (2, 4)) || '; ';
  out := out || 'and nobody else''s: ' || (select bool_and(send = 'send') from public.outreach_rows where batch_id = bb and walk in (1, 3, 5)) || '; ';
  select id into x from public.outreach_rows where batch_id = bb and walk = 2; select id into y from public.outreach_rows where batch_id = bb and walk = 4;
  n := 0; begin perform public.agent_outreach_decide(x, '{"do":"different"}'); exception when others then n := (sqlerrm ~ 'at this very address')::int; end; begin perform public.agent_outreach_decide(y, '{"do":"send"}'); exception when others then n := n + (sqlerrm ~ 'Lift that first')::int; end;
  j := public.agent_outreach_decide(y, '{"do":"different"}');
  out := out || '"Different person" puts back one elsewhere, never the one who asked: ' || (n = 2 and j->>'send' = 'send') || '; '; 
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-later-3', 'name', 'Rblater 3', 'kind', 'letter', 'suburb', 'Rbseaside', 'rows', jsonb_build_array(jsonb_build_object('address', '7 Rbother Road', 'names', 'Rba Rbexample and Zed Rbnew'), jsonb_build_object('address', '9 Rbother Road', 'names', 'Rbb Rbexample'))));
  out := out || 'and in every later batch, at another address: ' || ((j->>'left_out')::int = 1 and (select send = 'left_out' and why = 'stop' from public.outreach_rows where batch_id = (j->>'batch_id')::uuid and walk = 1)) || '; '; bd := (j->>'batch_id')::uuid;
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-flyer-2', 'name', 'Rbflyer 2', 'kind', 'flyer', 'suburb', 'Rbhilltop', 'rows', jsonb_build_array(jsonb_build_object('address', '2 Rbsample Street'))));
  out := out || 'a flyer with no name is to check at the address that asked: ' || ((j->>'left_out')::int = 0 and (j->>'to_check')::int = 1 and (select send = 'check' and why = 'maybe' from public.outreach_rows where batch_id = (j->>'batch_id')::uuid)) || '; ';
  n := 0; begin perform public.agent_outreach_next(r8, '{"do":"lead"}'); exception when others then n := (sqlerrm ~ 'not to be contacted')::int; end; begin perform public.agent_outreach_next(r8, '{"do":"reopen"}'); exception when others then n := n + (sqlerrm ~ 'not to be contacted')::int; end;
  out := out || 'they can''t be made a lead or reopened while it stands: ' || (n = 2) || '; ';
  begin delete from public.outreach_stops where id = s1; ok := false; exception when others then ok := true; end; out := out || 'a stop is never deleted: ' || ok || '; ';
  j := public.agent_outreach_stop(jsonb_build_object('stop', s1, 'lift', true)); perform public.agent_outreach_stop(jsonb_build_object('stop', s1, 'lift', true));
  out := out || 'lifted, it is kept, and its letters go back: ' || (j->>'lifted_at' is not null and (select send = 'send' from public.outreach_rows where id = x) and (select send = 'send' from public.outreach_rows where batch_id = bd and walk = 1)) || '; ';
  begin update public.outreach_events set kind = 'sold' where row_id = r8; ok := false; exception when others then ok := true; end; begin delete from public.outreach_events where row_id = r8; ok := false; exception when others then null; end; out := out || 'the history never changes: ' || ok || '; ';

  -- ── what happens next ──
  made_after := (select count(*) from public.leads) || '|' || (select count(*) from public.properties) || '|' || (select count(*) from public.crm_contacts) || '|' || (select count(*) from public.person_links) || '|' || (select count(*) from public.crm_tasks);
  out := out || 'ticks, replies and stops made no property, person, lead or step: ' || (made_before = made_after) || '; ';
  insert into public.crm_contacts (kind, display_name) values ('person', 'Cee Rbplaceholder') returning id into c1;
  j := public.agent_outreach_row(r2); out := out || 'someone in People with that name is offered: ' || (j->'matches'->'people'->0->>'id' = c1::text and j->>'contact_id' is null) || '; ';
  begin perform public.agent_outreach_next(r2, '{"do":"lead"}'); ok := false; exception when others then ok := sqlerrm ~ '^Cee Rbplaceholder is already in People'; end; out := out || 'and never joined or passed over by itself: ' || (ok and (select outcome is null and lead_id is null from public.outreach_rows where id = r2)) || '; ';
  j := public.agent_outreach_next(r2, jsonb_build_object('do', 'lead', 'contact_id', c1, 'step', 'Rb call back', 'step_on', td + 9)); l1 := (j->>'lead_id')::uuid;
  out := out || 'a lead: the address, where it came from, what they said, a next step, and the record he chose: ' || (select l.kind = 'seller' and l.came_from = 'Golden Letter, Rbhilltop 1' and l.said ~ 'called\. Open to an offer\. In autumn' and l.contact_id = c1 and l.notes ~ 'Names on the title: Cee Rbplaceholder'
      and (select p.address = '4 Rbsample Street, Rbhilltop' and p.profile_only from public.properties p where p.id = l.property_id) and (select t.title = 'Rb call back' from public.crm_tasks t where t.lead_id = l.id) from public.leads l where l.id = l1) || '; ';
  n := (select count(*) from public.leads); j2 := public.agent_outreach_next(r2, '{"do":"lead"}'); out := out || 'twice makes one: ' || (n = (select count(*) from public.leads) and j2->>'lead_id' = l1::text and (j2->>'already')::boolean) || '; ';
  out := out || 'and the row keeps both records: ' || (j->>'outcome' = 'lead' and j->>'contact_id' = c1::text and not (j->>'needs_next')::boolean) || '; ';
  -- two owners: both on the lead; a home already there is refused until he chooses
  insert into public.properties (address) values ('34 Rbsample St, Rbhilltop') returning id into p1;
  select id into x from public.outreach_rows where batch_id = bb and walk = 5;
  perform public.agent_outreach_reply(jsonb_build_object('row', x, 'how', 'emailed', 'said', 'appraisal', 'client_key', 'rbreply-0020'));
  j := public.agent_outreach_row(x); begin perform public.agent_outreach_next(x, '{"do":"lead"}'); ok := false; exception when others then ok := sqlerrm ~ 'looks like one on record'; end;
  out := out || 'a home already in the portal is offered, and a lead waits for his choice: ' || (ok and j->'matches'->'homes'->0->>'id' = p1::text) || '; ';
  j := public.agent_outreach_next(x, jsonb_build_object('do', 'lead', 'property_id', p1)); out := out || 'and uses it when he says so: ' || (select property_id = p1 from public.leads where id = (j->>'lead_id')::uuid) || '; ';
  perform public.agent_outreach_reply(jsonb_build_object('row', r3, 'how', 'in_person', 'said', 'later', 'client_key', 'rbreply-0021')); j := public.agent_outreach_next(r3, '{"do":"lead","someone_else":true}');
  out := out || 'both owners go across, the first to connect with: ' || (select count(*) = 2 and count(*) filter (where lp.connect_first and c.display_name = 'Dee Rbinvented') = 1 from public.lead_people lp join public.crm_contacts c on c.id = lp.contact_id where lp.lead_id = (j->>'lead_id')::uuid) || '; ';
  -- a second letter to an address whose lead is there already
  perform public.agent_outreach_reply(jsonb_build_object('row', r7, 'how', 'called', 'said', 'offer', 'client_key', 'rbreply-0022')); n := (select count(*) from public.leads); j := public.agent_outreach_row(r7); j2 := public.agent_outreach_next(r7, jsonb_build_object('do', 'lead', 'lead_id', l1));
  out := out || 'a lead already there is offered, and pointed at without a second: ' || (j->'matches'->'leads'->0->>'id' = l1::text and j2->>'lead_id' = l1::text and n = (select count(*) from public.leads)) || '; ';
  begin perform public.agent_outreach_next((select id from public.outreach_rows where batch_id = bb and walk = 3), jsonb_build_object('do', 'lead', 'lead_id', l1)); ok := false; exception when others then ok := sqlerrm ~ 'isn''t for this address'; end; out := out || 'never one for another address: ' || ok || '; ';
  -- a contact
  select id into x from public.outreach_rows where batch_id = bb and walk = 3; perform public.agent_outreach_reply(jsonb_build_object('row', x, 'how', 'called', 'said', 'later', 'phone', '021 000 9002', 'email', 'gee@example.com', 'client_key', 'rbreply-0023'));
  n := (select count(*) from public.properties); m := (select count(*) from public.leads); j := public.agent_outreach_next(x, '{"do":"contact"}'); c2 := (j->>'contact_id')::uuid;
  out := out || 'a contact: a person with how they met, their number and email, and no property or lead: ' || ((select c.display_name = 'Gee Rbmadeup' and c.how_met = 'letter' and c.relationship = 'contact' and (select count(*) = 2 and bool_and(got = 'given') from public.crm_contact_methods where contact_id = c2) from public.crm_contacts c where c.id = c2)
     and n = (select count(*) from public.properties) and m = (select count(*) from public.leads)) || '; ';
  n := (select count(*) from public.crm_contacts); perform public.agent_outreach_next(x, '{"do":"contact"}'); out := out || 'twice makes one: ' || (n = (select count(*) from public.crm_contacts)) || '; ';
  -- the same person by their number, at another address
  select id into y from public.outreach_rows where batch_id = bd and walk = 2; perform public.agent_outreach_reply(jsonb_build_object('row', y, 'how', 'called', 'said', 'later', 'phone', '0210009002', 'client_key', 'rbreply-0024'));
  begin perform public.agent_outreach_next(y, '{"do":"contact"}'); ok := false; exception when others then ok := sqlerrm ~ 'Gee Rbmadeup is already in People'; end; out := out || 'the same number finds them under any name: ' || ok || '; ';
  -- close and open again
  j := public.agent_outreach_next(y, '{"do":"close"}'); ok := j->>'outcome' = 'closed'; j := public.agent_outreach_next(y, '{"do":"reopen"}'); ok := ok and j->>'outcome' is null; perform public.agent_outreach_next(y, '{"do":"close"}');
  j := public.agent_outreach_reply(jsonb_build_object('row', y, 'how', 'called', 'said', 'offer', 'client_key', 'rbreply-0025')); out := out || 'closed, opened again, and opened by a new reply: ' || (ok and j->>'outcome' is null and (j->>'needs_next')::boolean) || '; ';
  -- whose record a stop is
  j := public.agent_outreach_stop(jsonb_build_object('names', 'Gee Rbmadeup', 'contact_id', c2)); out := out || 'a stop can say whose record in People it is: ' || (select contact_id = c2 from public.outreach_stops where id = (j->>'id')::uuid) || '; ';
  begin perform public.agent_outreach_stop('{"names":"Rbmadeup"}'); ok := false; exception when others then ok := true; end; out := out || 'a stop on a surname alone is refused: ' || ok || '; ';

  -- ── the tracker, once ──
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-tracker-1', 'name', 'Rbtracker 1', 'kind', 'letter', 'suburb', 'Rbold', 'printed_on', td - 90, 'rows', jsonb_build_array(
    jsonb_build_object('address', '1 Rbold Road', 'names', 'Jane Rbagent', 'history', jsonb_build_object('delivered_on', td - 80, 'called_on', td - 70, 'replied_on', td - 69, 'how', 'called', 'said', 'offer', 'note', 'Rbnote', 'phone', '021 000 9003', 'appointment_set_on', td - 60, 'appointment_run_on', td - 59, 'listed_on', td - 40, 'sold_on', td - 10, 'closed_on', td - 9)),
    jsonb_build_object('address', '3 Rbold Road', 'names', 'Quu Rbstopped', 'history', jsonb_build_object('delivered_on', td - 80, 'replied_on', td - 75, 'said', 'stop')),
    jsonb_build_object('address', '5 Rbold Road', 'names', 'Quu Rbstopped'), jsonb_build_object('address', '7 Rbold Road', 'names', 'Jane Rbagent'),
    jsonb_build_object('address', '9 Rbold Road', 'names', 'Bad Rbdate', 'history', '{"delivered_on":"31/2/2026"}'::jsonb), jsonb_build_object('address', '11 Rbold Road', 'names', 'Bad Rbsaid', 'history', '{"said":"maybe?"}'::jsonb))));
  x := (j->>'batch_id')::uuid; select id into y from public.outreach_rows where batch_id = x and walk = 1;
  out := out || 'the tracker''s history comes across, one already delivered never flagged: ' || (select send = 'send' and flags = '[]' and delivered_on = td - 80 and said = 'offer' and phone = '021 000 9003' and appointment_on = td - 60 and appointment_run_on = td - 59 and listed_on = td - 40 and sold_on = td - 10 and outcome = 'closed' from public.outreach_rows where id = y) || '; ';
  out := out || 'each thing on its own day, newest first: ' || (select string_agg(v->>'kind', ',') = 'closed,sold,listed,appointment_run,appointment_set,reply,called,delivered,added' from jsonb_array_elements(public.agent_outreach_row(y)->'events') v) || '; ';
  out := out || 'someone in it who asked not to be contacted holds in the same load: ' || ((select send = 'left_out' and why = 'stop' from public.outreach_rows where batch_id = x and walk = 3) and (select asked_on = td - 75 from public.outreach_stops where names = 'Quu Rbstopped')) || '; ';
  out := out || 'one not delivered yet is screened: ' || (select send = 'check' from public.outreach_rows where batch_id = x and walk = 4) || '; ';
  out := out || 'a wrong date or answer is skipped by name: ' || (jsonb_array_length(j->'skipped') = 2 and j->'skipped'->0->>'why' = 'Check the date in delivered_on') || '; ';
  -- his own later ticks on a home, and off again
  perform public.agent_outreach_mark(jsonb_build_object('row', r2, 'what', 'listed', 'client_key', 'rbtick-0050')); ok := (select listed_on = td from public.outreach_rows where id = r2); perform public.agent_outreach_mark(jsonb_build_object('row', r2, 'what', 'listed', 'off', true, 'client_key', 'rbtick-0051'));
  out := out || 'listed ticked, and taken off: ' || (ok and (select listed_on is null and delivered_on = td from public.outreach_rows where id = r2)) || '; ';

  -- ── what's working ──
  j := public.agent_outreach_results('letter');
  out := out || 'results: each batch and all: ' || ((select (v->>'delivered')::int = 1 + 1 and (v->>'replies')::int = 2 and (v->>'appointments')::int = 1 and (v->>'run')::int = 1 and (v->>'listed')::int = 1 and (v->>'sold')::int = 1 and (v->>'per100')::int = 100 from jsonb_array_elements(j->'batches') v where v->>'name' = 'Rbtracker 1')
     and (j->'all'->>'delivered')::int = (select sum((v->>'delivered')::int) from jsonb_array_elements(j->'batches') v) and (j->'all'->>'leads')::int = 4) || '; ';
  out := out || 'flyer drops apart: ' || (jsonb_array_length(public.agent_outreach_results('flyer')->'batches') = 2) || '; ';
  ms := extract(epoch from clock_timestamp() - t0) * 1000; out := out || 'all of it well inside 20 seconds: ' || (ms < 10000) || '; ';

  -- a lawyer he hasn't decided about yet stays an owner like the others when it becomes a lead (never dropped without his word)
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-undecided', 'name', 'Rb undecided', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', '77 Rbundecided Street', 'names', 'Kim Rblawyer, Rbr Rbother and Rbs Rbthird'))));
  select id into x from public.outreach_rows where batch_id = (j->>'batch_id')::uuid; j := public.agent_outreach_next(x, '{"do": "lead", "someone_else": true}');
  out := out || 'a lawyer not decided about yet is kept on the lead: ' || ((select send = 'check' and name_choice is null from public.outreach_rows where id = x) and (select count(*) = 3 from public.lead_people where lead_id = (j->>'lead_id')::uuid) and j->'contact'->>'name' = 'Kim Rblawyer') || '; ';

  -- ── the phone: an answer that was lost, a clock that is wrong, things taken off ──
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-phone', 'name', 'Rb phone', 'kind', 'letter', 'suburb', 'Rbphone', 'rows', (select jsonb_agg(jsonb_build_object('address', i || ' Rbphone Street', 'names', 'Rbph' || i || ' Rbphone' || i)) from generate_series(1, 6) i))); x := (j->>'batch_id')::uuid;
  select id into r1 from public.outreach_rows where batch_id = x and walk = 1; select id into r2 from public.outreach_rows where batch_id = x and walk = 2; select id into r3 from public.outreach_rows where batch_id = x and walk = 3;
  b := jsonb_build_object('row', r1, 'what', 'delivered', 'client_key', 'rbphone-0001'); perform public.agent_outreach_mark(b); j := public.agent_outreach_mark(b);
  out := out || 'a tick sent again gives the letter back as it is: ' || (j->'done'->0->>'already' = 'true' and j->'rows'->0->>'id' = r1::text and j->'rows'->0->>'delivered_on' = td::text) || '; ';
  b := jsonb_build_object('what', 'rest', 'batch', x, 'client_key', 'rbphone-0002'); j := public.agent_outreach_mark(b); j2 := public.agent_outreach_mark(b);
  out := out || '"the rest" sent again gives them all back, and marks none twice: ' || ((j->'done'->0->>'marked')::int = 5 and (j2->'done'->0->>'marked')::int = 0 and jsonb_array_length(j2->'rows') = 5 and (select bool_and(v->>'delivered_on' = td::text) from jsonb_array_elements(j2->'rows') v)) || '; ';
  -- (the phone's clock goes back ten minutes between a tick and the tap that takes it off)
  perform public.agent_outreach_mark(jsonb_build_object('row', r2, 'what', 'undo', 'at', now() - interval '20 minutes', 'device', 'rbphone', 'n', 1, 'client_key', 'rbphone-0003', 'seen', (select ticked_at from public.outreach_rows where id = r2)));
  out := out || 'a slow clock: taking off a tick he could see always takes it off: ' || (select delivered_on is null from public.outreach_rows where id = r2) || '; ';
  perform public.agent_outreach_mark(jsonb_build_object('row', r2, 'what', 'delivered', 'at', now() - interval '1 minute', 'device', 'rbphone', 'n', 2, 'client_key', 'rbphone-0004')); perform public.agent_outreach_mark(jsonb_build_object('row', r2, 'what', 'undo', 'at', now() - interval '11 minutes', 'device', 'rbphone', 'n', 3, 'client_key', 'rbphone-0005'));
  ok := (select delivered_on is null from public.outreach_rows where id = r2);
  perform public.agent_outreach_mark(jsonb_build_object('row', r2, 'what', 'delivered', 'at', now() - interval '15 minutes', 'device', 'rbphone', 'n', 5, 'client_key', 'rbphone-0006')); perform public.agent_outreach_mark(jsonb_build_object('row', r2, 'what', 'undo', 'at', now(), 'device', 'rbphone', 'n', 4, 'client_key', 'rbphone-0007'));
  out := out || 'one phone''s taps count in the order it made them, arriving either way round: ' || (ok and (select delivered_on = td from public.outreach_rows where id = r2)) || '; ';
  perform public.agent_outreach_mark(jsonb_build_object('row', r3, 'what', 'came_back', 'client_key', 'rbphone-0008')); ok := (select came_back_on = td and delivered_on = td from public.outreach_rows where id = r3); perform public.agent_outreach_mark(jsonb_build_object('row', r3, 'what', 'came_back', 'off', true, 'client_key', 'rbphone-0009'));
  out := out || '"letter came back" taken off leaves it delivered: ' || (ok and (select came_back_on is null and delivered_on = td from public.outreach_rows where id = r3)) || '; ';
  perform public.agent_outreach_mark(jsonb_build_object('row', r3, 'what', 'not_delivered', 'client_key', 'rbphone-0010')); perform public.agent_outreach_mark(jsonb_build_object('row', r3, 'what', 'undo', 'client_key', 'rbphone-0011')); ok := (select undelivered = '' and delivered_on is null from public.outreach_rows where id = r3);
  perform public.agent_outreach_reply(jsonb_build_object('row', r3, 'how', 'called', 'said', 'later', 'client_key', 'rbphone-0012')); perform public.agent_outreach_mark(jsonb_build_object('row', r3, 'what', 'delivered', 'client_key', 'rbphone-0013'));
  out := out || '"couldn''t deliver" taken off, and one with a reply but no delivery can be ticked: ' || (ok and (select delivered_on = td and said = 'later' from public.outreach_rows where id = r3)) || '; ';

  -- ── two letters to one letterbox ──
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-twice-1', 'name', 'Rb twice 1', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', '[{"address":"1 Rbtwice Street","names":"Rba Rbtwice"},{"address":"2 Rbtwice Street","names":"Rbb Rbtwicer"}]'::jsonb));
  perform public.agent_outreach_mark(jsonb_build_object('row', (select id from public.outreach_rows where batch_id = (j->>'batch_id')::uuid and walk = 2), 'what', 'not_delivered', 'client_key', 'rbtwice-0001'));
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-twice-2', 'name', 'Rb twice 2', 'kind', 'letter', 'suburb', 'Rb Vale', 'rows', '[{"address":"1 Rbtwice St","names":"Rba Rbtwice"},{"address":"2 Rbtwice St","names":"Rbb Rbtwicer"}]'::jsonb));
  out := out || 'an address still to go in another batch is to check, one that couldn''t be delivered isn''t: ' || (select string_agg(send || why || coalesce(flags->0->>'batch', ''), ',' order by walk) = 'checktwiceRb twice 1,send' from public.outreach_rows where batch_id = (j->>'batch_id')::uuid) || '; ';

  -- ── a lead with a record already in People ──
  insert into public.crm_contacts (kind, display_name) values ('person', 'Rbcee Rbowner') returning id into c1;
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-owners', 'name', 'Rb owners', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', '[{"address":"1 Rbowner Street","names":"Rbcee Rbowner and Rbdee Rbowner"},{"address":"2 Rbowner Street","names":"Rbkept Rbaway"}]'::jsonb)); x := (j->>'batch_id')::uuid;
  select id into r1 from public.outreach_rows where batch_id = x and walk = 1; select id into r2 from public.outreach_rows where batch_id = x and walk = 2;
  j := public.agent_outreach_next(r1, jsonb_build_object('do', 'lead', 'name', 'Rbdee Rbowner', 'contact_id', c1));
  out := out || 'the owner he tapped goes on the lead too when the record used is somebody else''s: ' || (select count(*) = 2 and count(*) filter (where c.display_name = 'Rbdee Rbowner') = 1 and count(*) filter (where c.id = c1 and lp.connect_first) = 1 from public.lead_people lp join public.crm_contacts c on c.id = lp.contact_id where lp.lead_id = (j->>'lead_id')::uuid) || '; ';
  perform public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'later', 'client_key', 'rbowner-0001')); j := public.agent_outreach_next(r2, '{"do":"contact"}'); c2 := (j->>'contact_id')::uuid; update public.crm_contacts set archived_at = now() where id = c2;
  j := public.agent_outreach_next(r2, jsonb_build_object('do', 'lead', 'contact_id', c2)); out := out || 'a person put away since is no dead end: ' || (j->>'outcome' = 'lead' and j->>'contact_id' <> c2::text) || '; ';

  -- ═══════════════ do not contact, tortured ═══════════════
  -- 1. spellings and addresses. Rbjon Rbplacer asked at 4 Rbtort Street, Rbvale. Each line is filed twice: once before he asked, once after.
  b := '[["4 Rbtort Street","Rbvale","Rbjon Rbplacer","left_out"],["4 Rbtort St, Rbvale, Dunedin","","Rbjon Rbplacer","left_out"],["40 Rbelse Road","Rbhill","Rbjon Rbplacer","left_out"],["41 Rbelse Road","Rbhill","RBPLACER, Rbjon","left_out"],["42 Rbelse Road","Rbhill","Rbplacer, Mr Rbjon","left_out"],
    ["43 Rbelse Road","Rbhill","Rbjon Rbpeter Rbplacer","left_out"],["44 Rbelse Road","Rbhill","Mr Rbjon Rbplacer & Mrs Rbann Rbplacer","left_out"],["45 Rbelse Road","Rbhill","Rbann and Rbjon Rbplacer","left_out"],["46 Rbelse Road","Rbhill","Rbplacer, Rbann and Rbjon","left_out"],["47 Rbelse Road","Rbhill","Rbplacer, Rbjon Rbpeter","left_out"],
    ["48 Rbelse Road","Rbhill","Rbann, Rbjon and Rbbob Rbplacer","left_out"],["49 Rbelse Road","Rbhill","Rbplacer Rbjon","left_out"],["50 Rbelse Road","Rbhill","Rbj\u014dn Rbplacer","left_out"],["51 Rbelse Road","Rbhill","Rbjon Rbplacer as trustee of the Rbfamily Trust","left_out"],["52 Rbelse Road","Rbhill","Rbann Rbone, Rbjon Rbplacer","left_out"],
    ["53 Rbelse Road","Rbhill","Rbplacer, Rbjon, Rbone, Rbann","left_out"],["54 Rbelse Road","Rbhill","Rbjon Rbplacer-Rbone","left_out"],["55 Rbelse Road","Rbhill",["Rbann Rbone","Rbplacer, Rbjon"],"left_out"],
    ["60 Rbelse Road","Rbhill","R Rbplacer","check"],["61 Rbelse Road","Rbhill","Mr & Mrs R Rbplacer","check"],["62 Rbelse Road","Rbhill","Rbplacer, R","check"],["63 Rbelse Road","Rbhill","R P Rbplacer","check"],["64 Rbelse Road","Rbhill","Rbplacer","check"],["65 Rbelse Road","Rbhill","Mr and Mrs Rbplacer","check"],
    ["66 Rbelse Road","Rbhill","Rbjonathan Rbplacer","check"],["67 Rbelse Road","Rbhill","Rbplacer, Rbjon and Rbmary Rbann","check"],["68 Rbelse Road","Rbhill","Rbann Rbone and Rbjon","check"],
    ["4 Rbtort Street","Rb Vale","Zed Rbplacer","check"],["4 Rbtort Street Rb Vale","Rbvale","The Rbplacer Family Trust","check"],["4 Rbtort St","rbvale","R Rbplacer","check"],["4 Rbtort Street","Rbhill","Zed Rbother","check"],["4 Rbtort Rd","Rbvale","Zed Rbother","send"],["4 Rbtort Street","Rb Vale","","check"],["4 Rbtort Street","Rbvale","Zed Rbother","check"],["4 Rbtort Street","Rb Vale","Rbjon Rbplacer","left_out"],
    ["70 Rbelse Road","Rbhill","Zed Rbplacer","send"],["71 Rbelse Road","Rbhill","Rbjon Rbother","send"],["72 Rbelse Road","Rbhill","Rbann Rbone","send"],["73 Rbelse Road","Rbhill","","send"],["4A Rbtort Street","Rbvale","Zed Rbother","send"],["2/4 Rbtort Street","Rbvale","Zed Rbother","send"]]'::jsonb;
  perform public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-tort-b' || i, 'name', 'Rb before', 'kind', 'flyer', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', v->>0, 'suburb', v->>1, 'names', v->2)))) from jsonb_array_elements(b) with ordinality q(v, i);
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-tort-ask', 'name', 'Rb ask', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', '[{"address":"4 Rbtort Street","names":"Rbjon Rbplacer"}]'::jsonb)); select id into r1 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid;
  perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'called', 'said', 'stop', 'client_key', 'rbtort-0000'));
  perform public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-tort-a' || i, 'name', 'Rb after', 'kind', 'flyer', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', v->>0, 'suburb', v->>1, 'names', v->2)))) from jsonb_array_elements(b) with ordinality q(v, i);
  select string_agg(w || ' ' || (v->>0) || ', ' || (v->>1) || ' "' || (v->>2) || '": ' || coalesce(r.send, 'NOT FILED') || ' not ' || (v->>3), ' / ') into e from jsonb_array_elements(b) with ordinality q(v, i) cross join unnest(array['a', 'b']) w
    left join public.outreach_batches ob on ob.batch_key = 'rb-tort-' || w || i left join public.outreach_rows r on r.batch_id = ob.id where r.send is distinct from v->>3;
  out := out || 'every spelling and address, filed before he asked and after: ' || (e is null) || case when e is not null then ' [' || replace(e, ';', ',') || ']' else '' end || '; ';
  out := out || 'the row he asked on is held back itself: ' || (select send = 'left_out' and why = 'stop' and not public.outreach_to_walk(q) from public.outreach_rows q where q.id = r1) || '; ';
  out := out || 'a name of one word is named in the answer: ' || (select q.jj->'one_word' = '[{"n": 2, "address": "81 Rbalone Road", "name": "Rbsolo"}]' from (select public.agent_outreach_file('{"format":"mre.outreach/1","batch":"rb-alone","name":"Rb alone","kind":"letter","suburb":"Rbhill","rows":[{"address":"80 Rbalone Road","names":"Rbq Rbtwowords"},{"address":"81 Rbalone Road","names":"Rbsolo"}]}') jj) q) || '; ';

  -- 2. what had happened to the letter, who asked where, and everything that could open it again, in every combination: it never ends as send
  n := 0; m := 0; bad := '';
  foreach st in array array['new', 'delivered', 'not_delivered', 'came_back', 'replied', 'closed', 'lead', 'left_out', 'sent_anyway', 'undone', 'tracker'] loop
    foreach wh in array array['own', 'other', 'hand'] loop
      foreach ac in array array['none', 'undo', 'reopen', 'reply', 'send', 'different', 'all', 'backwards'] loop
        m := m + 1; k := lpad(m::text, 4, '0'); if not many and m % 11 <> 0 then continue; end if;   -- (one in eleven on live, to stay well inside its 20 seconds; every one locally)
        j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-t2-' || k, 'name', 'Rb t2', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', m || ' Rbtable Street', 'names', 'Rbt' || k || ' Rbs' || k) || case when st = 'tracker' then jsonb_build_object('history', jsonb_build_object('delivered_on', td - 40)) else '{}'::jsonb end)));
        select id into r1 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid; r2 := r1;
        if wh = 'other' then j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-t3-' || k, 'name', 'Rb t3', 'kind', 'letter', 'suburb', 'Rbhill', 'rows', jsonb_build_array(jsonb_build_object('address', m || ' Rbaway Street', 'names', 'Rbs' || k || ', Rbt' || k)))); select id into r2 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid; end if;
        if st in ('delivered', 'came_back', 'undone', 'closed') then perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'delivered', 'client_key', 'rbt2-d-' || k)); end if;
        if st = 'undone' then perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'undo', 'client_key', 'rbt2-u-' || k)); end if;
        if st in ('not_delivered', 'came_back') then perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', st, 'client_key', 'rbt2-n-' || k)); end if;
        if st in ('replied', 'closed', 'lead') then perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'called', 'said', 'offer', 'client_key', 'rbt2-r-' || k)); end if;
        if st = 'closed' then perform public.agent_outreach_next(r1, '{"do":"close"}'); elsif st = 'lead' then perform public.agent_outreach_next(r1, '{"do":"lead","someone_else":true}'); elsif st = 'left_out' then perform public.agent_outreach_decide(r1, '{"do":"leave_out"}'); elsif st = 'sent_anyway' then perform public.agent_outreach_decide(r1, '{"do":"send"}'); end if;
        if wh = 'hand' then perform public.agent_outreach_stop(jsonb_build_object('names', 'Rbt' || k || ' Rbs' || k)); else perform public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'stop', 'client_key', 'rbt2-s-' || k)); end if;
        foreach a1 in array case ac when 'all' then array['undo', 'came_back_off', 'reopen', 'reply', 'send', 'different', 'undo_twice', 'delivered', 'undo', 'reopen', 'file'] when 'backwards' then array['came_back_off', 'file', 'ask_again', 'delivered', 'undo', 'different', 'send', 'reopen', 'reply', 'reopen', 'undo_twice'] else array[ac] end loop
          begin
            case a1 when 'undo', 'delivered' then perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', a1, 'client_key', 'rbt2-x-' || a1 || k || (select count(*) from public.outreach_events)));
              when 'undo_twice' then for i in 1..2 loop perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'undo', 'client_key', 'rbt2-y-' || i || k || (select count(*) from public.outreach_events))); end loop;
              when 'came_back_off' then perform public.agent_outreach_mark(jsonb_build_object('row', r1, 'what', 'came_back', 'off', true, 'client_key', 'rbt2-c-' || k)); when 'reopen' then perform public.agent_outreach_next(r1, '{"do":"reopen"}');
              when 'reply' then perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'texted', 'said', 'offer', 'client_key', 'rbt2-z-' || k)); when 'ask_again' then perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'texted', 'said', 'stop', 'client_key', 'rbt2-w-' || k));
              when 'send' then perform public.agent_outreach_decide(r1, '{"do":"send"}'); when 'different' then perform public.agent_outreach_decide(r1, '{"do":"different"}');
              when 'file' then perform public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-t2-' || k, 'name', 'Rb t2', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', m || ' Rbtable Street', 'names', 'Rbt' || k || ' Rbs' || k)))); else null; end case;
          exception when raise_exception then if sqlerrm !~ 'not to be contacted|holding this one back|already delivered|is closed|very address' then bad := bad || st || '/' || wh || '/' || ac || ': ' || sqlerrm || ' '; end if; end;
        end loop;
        -- (his own "different person", said of a stop put on at another address, is the one thing that puts it back)
        if (select (send = 'send' or public.outreach_to_walk(q)) and not (wh in ('other', 'hand') and ac in ('different', 'all', 'backwards')) or (outcome = 'closed') <> (closed_at is not null) or (wh = 'own' and outcome is null) from public.outreach_rows q where q.id = r1)
          then n := n + 1; if n < 12 then bad := bad || st || '/' || wh || '/' || ac || ': ' || (select concat_ws(' ', send, why, outcome) from public.outreach_rows where id = r1) || ' '; end if; end if;
      end loop;
    end loop;
  end loop;
  out := out || m || ' orders of events, none ending as send: ' || (n = 0 and bad = '') || case when bad <> '' then ' [' || replace(bad, ';', ',') || ']' else '' end || '; ';
  -- 3. a letter already delivered still counts
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-t4', 'name', 'Rb t4', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', '[{"address":"1 Rbcount Street","names":"Rbcount Rbgone"},{"address":"2 Rbcount Street","names":"Rbcount Rbstays"}]'::jsonb)); x := (j->>'batch_id')::uuid; perform public.agent_outreach_mark(jsonb_build_object('what', 'rest', 'batch', x, 'client_key', 'rbt4-0001'));
  select id into r1 from public.outreach_rows where batch_id = x and walk = 1; select id into r2 from public.outreach_rows where batch_id = x and walk = 2; perform public.agent_outreach_stop(jsonb_build_object('names', 'Rbgone, Rbcount')); perform public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'stop', 'client_key', 'rbt4-0002')); j := public.agent_outreach_batch(x);
  out := out || 'delivered before they asked still counts as delivered, and the batch stays finished: ' || ((j->>'total')::int = 2 and (j->>'delivered')::int = 2 and (j->>'left_out')::int = 0 and (j->>'to_check')::int = 0 and j->>'finished_at' is not null and (select bool_and(send = 'left_out') from public.outreach_rows where batch_id = x)
     and (select (v->>'delivered')::int = 2 and (v->>'sent')::int = 2 from jsonb_array_elements(public.agent_outreach_results()->'batches') v where v->>'id' = x::text)) || '; ';
  -- 4. "Different person" and lifting clear only the stop they are about
  perform public.agent_outreach_stop('{"names":"Rbdiff Rbsame","address":"1 Rbdiff Street","suburb":"Rbvale"}'); perform public.agent_outreach_stop('{"names":"Rbdiff Rbsame","address":"2 Rbdiff Street","suburb":"Rbvale"}'); s1 := (select id from public.outreach_stops where address like '1 Rbdiff%'); y := (select id from public.outreach_stops where address like '2 Rbdiff%');
  j := public.agent_outreach_file('{"format":"mre.outreach/1","batch":"rb-t5","name":"Rb t5","kind":"letter","suburb":"Rbvale","rows":[{"address":"9 Rbdiff Street","names":"Rbdiff Rbsame"}]}'); select id into r1 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid;
  begin perform public.agent_outreach_decide(r1, '{"do":"different"}'); ok := false; exception when others then ok := sqlerrm ~ 'which one'; end;
  j := public.agent_outreach_decide(r1, jsonb_build_object('do', 'different', 'stop', s1)); ok := ok and j->>'send' = 'left_out'; j := public.agent_outreach_decide(r1, jsonb_build_object('do', 'different', 'stop', y)); ok := ok and j->>'send' = 'send';
  out := out || '"different person" clears only the one it is said of: ' || ok || '; ';
  -- 5. lifted: a lift is the only way back, and then all of it comes back
  j := public.agent_outreach_file('{"format":"mre.outreach/1","batch":"rb-t6","name":"Rb t6","kind":"letter","suburb":"Rbvale","rows":[{"address":"1 Rblift Street","names":"Rblift Rbback"}]}'); select id into r1 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid;
  j := public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'called', 'said', 'stop', 'client_key', 'rbt6-0001')); s1 := (j->'stops'->0->>'id')::uuid; j := public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'called', 'said', 'offer', 'client_key', 'rbt6-0002'));
  ok := j->>'outcome' = 'closed' and j->>'said' = 'offer' and not (j->>'needs_next')::boolean and not exists (select 1 from jsonb_array_elements(public.agent_outreach()->'next') v where v->>'id' = r1::text);
  begin perform public.agent_outreach_next(r1, '{"do":"reopen"}'); ok := false; exception when others then ok := ok and sqlerrm ~ 'Lift that first'; end;
  perform public.agent_outreach_stop(jsonb_build_object('stop', s1, 'lift', true)); j := public.agent_outreach_next(r1, '{"do":"reopen"}');
  out := out || 'a reply on the row they asked on never opens it while the stop stands, and lifted, it opens: ' || (ok and j->>'outcome' is null and j->>'send' = 'send' and not (j->>'to_walk')::boolean) || '; ';

  -- ── what the second review found ──
  -- 1. "the rest" on a phone that hadn't heard: the letters held since are named, the others marked; one ticked before they asked is counted
  j := public.agent_outreach_file('{"format":"mre.outreach/1","batch":"rb-held","name":"Rb held","kind":"letter","suburb":"Rbvale","rows":[{"address":"1 Rbheld Street","names":"Rbheld Rbstop"},{"address":"2 Rbheld Street","names":"Rbh Rbtwo"},{"address":"3 Rbheld Street","names":"Rbh Rbthree"},{"address":"4 Rbheld Street","names":"Rbh Rbfour"},{"address":"5 Rbheld Street","names":"Rbh Rbfive"}]}'); x := (j->>'batch_id')::uuid;
  b := (select jsonb_agg(id order by walk) from public.outreach_rows where batch_id = x); select id into r2 from public.outreach_rows where batch_id = x and walk = 2;
  perform public.agent_outreach_stop('{"names":"Rbheld Rbstop"}'); perform public.agent_outreach_reply(jsonb_build_object('row', r2, 'how', 'called', 'said', 'offer', 'client_key', 'rbheld-0001')); perform public.agent_outreach_mark(jsonb_build_object('row', b->>2, 'what', 'not_delivered', 'client_key', 'rbheld-0002', 'at', now() - interval '1 hour')); perform public.agent_outreach_decide((b->>3)::uuid, '{"do":"leave_out"}');
  out := out || 'one with a reply and no tick is not still to walk, and doesn''t hold the batch: ' || ((public.agent_outreach_row(r2)->>'to_walk')::boolean = false and (public.agent_outreach_batch(x)->>'to_walk')::int = 1) || '; ';
  j := public.agent_outreach_mark(jsonb_build_object('what', 'rest', 'batch', x, 'rows', b, 'client_key', 'rbheld-0003'));
  out := out || 'the rest names each one it didn''t mark and why, and marks the others: ' || ((select string_agg((v->>'address') || '=' || (v->>'why'), '|') = '1 Rbheld Street=They have asked not to be contacted, so this one is left out|3 Rbheld Street=It is marked "couldn''t deliver"|4 Rbheld Street=This one is left out' from jsonb_array_elements(j->'done'->0->'skipped') v)
     and (j->'done'->0->>'marked')::int = 2 and (select string_agg(walk::text, ',' order by walk) = '2,5' from public.outreach_rows where batch_id = x and delivered_on = td) and jsonb_array_length(j->'rows') = 5) || '; ';
  j2 := public.agent_outreach_mark(jsonb_build_object('what', 'rest', 'batch', x, 'rows', b, 'client_key', 'rbheld-0003')); out := out || 'and names them again when its answer was lost: ' || (j2->'done'->0->'skipped' = j->'done'->0->'skipped' and (j2->'done'->0->>'marked')::int = 0) || '; ';
  j := public.agent_outreach_mark(jsonb_build_object('ticks', jsonb_build_array(jsonb_build_object('row', b->>0, 'what', 'delivered', 'client_key', 'rbheld-0004'), jsonb_build_object('what', 'rest', 'batch', x, 'rows', jsonb_build_array(b->>0), 'at', now() - interval '1 hour', 'client_key', 'rbheld-0005'))));
  out := out || 'one tick is refused in words, and the rest tapped before they asked is counted, as one tick is: ' || (j->'done'->0->>'why' = 'They have asked not to be contacted, so this one is left out' and (j->'done'->1->>'marked')::int = 1 and (select v->>'why' = 'stop' and v->>'delivered_on' is not null from jsonb_array_elements(j->'rows') v where v->>'id' = b->>0)) || '; ';

  -- 2. a trustee company, a lawyer named with two others and an agent are not who asked, unless he says so or nobody else is named
  b := '[["1 Rbtrust Street","Rbann Rbfirst, Kim Rblawyer and Rbtown Trustees Limited"],["2 Rbtrust Street","Rbcy Rbsecond and Rbtown Trustees Limited"],["3 Rbtrust Street","Rbdi Rbthird, Rbed Rbthird and Kim Rblawyer"],["4 Rbtrust Street","Rbtown Trustees Limited"],["5 Rbtrust Street","Rbann Rbfirst"],["6 Rbtrust Street","The Rbother Family Trust"],["7 Rbtrust Street","Rbsole Holdings Limited"],["8 Rbtrust Street","Rbsole Holdings Ltd"],["9 Rbtrust Street","Rbelse Holdings Limited"],["10 Rbtrust Street","Rbfay Church and Rbgil Rbtenth"],["11 Rbtrust Street","Jane Rbagent and Rbhal Rbeleventh"],["12 Rbtrust Street","R Church"]]'::jsonb;
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-trust', 'name', 'Rb trust', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', (select jsonb_agg(jsonb_build_object('address', v->>0, 'names', v->>1) order by o) from jsonb_array_elements(b) with ordinality q(v, o)))); x := (j->>'batch_id')::uuid;
  out := out || 'who a stop is for: the ordinary people, and a company only when it is alone: ' || (select string_agg(array_to_string(public.outreach_askers(people, aside, name_choice), '+'), '|' order by walk) = 'Rbann Rbfirst|Rbcy Rbsecond|Rbdi Rbthird+Rbed Rbthird|Rbtown Trustees Limited|Rbann Rbfirst|The Rbother Family Trust|Rbsole Holdings Limited|Rbsole Holdings Ltd|Rbelse Holdings Limited|Rbfay Church+Rbgil Rbtenth|Rbhal Rbeleventh|R Church' from public.outreach_rows where batch_id = x) || '; ';
  select id into r1 from public.outreach_rows where batch_id = x and walk = 1; j := public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'called', 'said', 'stop', 'client_key', 'rbtrust-0001'));
  -- (the third review) each one set aside says why, and "Keep all names" makes the lawyer an owner like the others
  select id into r3 from public.outreach_rows where batch_id = x and walk = 3; ok := (select string_agg(aside::text, '' order by walk) = '{"Kim Rblawyer": "lawyer", "Rbtown Trustees Limited": "company"}{"Kim Rblawyer": "lawyer"}{"Jane Rbagent": "agent"}' from public.outreach_rows where batch_id = x and walk in (1, 3, 11));
  perform public.agent_outreach_decide(r3, '{"do":"all_names"}'); j2 := public.agent_outreach_row(r3)->'askers'; perform public.agent_outreach_decide(r3, '{"do":"lawyer_off"}');
  out := out || 'each one not ticked says why, and with all the names kept the lawyer is asked for too: ' || (ok and j2 = '["Rbdi Rbthird", "Rbed Rbthird", "Kim Rblawyer"]' and jsonb_array_length(public.agent_outreach_row(r3)->'askers') = 2) || '; ';
  out := out || 'one family asks: only that person''s letters are held, not the others their trustees are on: ' || (j->'stops'->0->>'names' = 'Rbann Rbfirst' and (select string_agg(walk::text, ',' order by walk) = '1,5' from public.outreach_rows where batch_id = x and flags::text ~ '"stop"')) || '; ';
  perform public.agent_outreach_stop(jsonb_build_object('row', (select id from public.outreach_rows where batch_id = x and walk = 6))); perform public.agent_outreach_stop(jsonb_build_object('row', (select id from public.outreach_rows where batch_id = x and walk = 7)));
  out := out || 'a trust or company alone holds for that one, however its Limited is written: never for others that share a word: ' || (select string_agg(walk || send, ',' order by walk) = '1left_out,5left_out,6left_out,7left_out,8left_out' from public.outreach_rows where batch_id = x and flags::text ~ '"stop"') || '; ';
  perform public.agent_outreach_reply(jsonb_build_object('row', (select id from public.outreach_rows where batch_id = x and walk = 2), 'how', 'called', 'said', 'stop', 'who', '["Rbtown Trustees Limited"]'::jsonb, 'client_key', 'rbtrust-0002'));
  out := out || 'the company, when he says it was the one: ' || (select string_agg(walk::text, ',' order by walk) = '1,2,4' from public.outreach_rows where batch_id = x and flags @> '[{"code": "stop", "who": ["Rbtown Trustees Limited"]}]') || '; ';
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-trust-old', 'name', 'Rb trust old', 'kind', 'letter', 'suburb', 'Rbold', 'rows', jsonb_build_array(jsonb_build_object('address', '1 Rboldtrust Road', 'names', 'Rbivy Rbold, Rbjo Rbold and Kim Rblawyer', 'history', jsonb_build_object('delivered_on', td - 50, 'said', 'stop')))));
  out := out || 'the tracker''s own "do not contact" leaves the lawyer out of it too, though a letter gone is never flagged for one: ' || (select folds = array['rbivy rbold', 'rbjo rbold'] from public.outreach_stops where names = 'Rbivy Rbold and Rbjo Rbold') || '; ';

  -- 3. names spaced another way are found, whichever comes first, and nobody else is
  b := '[["Rbmaryann Vandyke","Rbmary Ann Van Dyke","left_out"],["Rbann Te Rbwhata","Rbann Rbmary Terbwhata","left_out"],["Rbcee O''Rbhara","Rbcee Jo O Rbhara","left_out"],["Rbdee De La Rbcruz","R Delarbcruz","check"],["Rbeve Van Der Rbberg","Rbeve Rbv Vanderrbberg","left_out"],["Rbflo Van Rbdyk","Rbgus Van Rbelst","send"],["Rbhana Te Rbrangi","Rbhana Te Rbaroha","send"],["Rbdi Rbsmithers","Rbjan Rbdismithers","send"],["Rbmaria Van Rbdyke","Rbpeter Van Rbdyke","send"],["Rbmaria De La Rbcroix","Rbpeter De La Rbcroix","send"],["Van Rbnguyen","V Rbnguyen","check"],["Rbmia Van Rbdijk","R Rbdijk","check"],["Rbnoa Van Rbdoorn","Mr Rbdoorn","check"],["Ann Parish","A Parish","check"],["Ann Parish","Ann Parish and Ben Sample","left_out"]]'::jsonb;
  foreach st in array array['a', 'b'] loop
    if st = 'b' then perform public.agent_outreach_stop(jsonb_build_object('names', v->>0)) from jsonb_array_elements(b) v; end if;
    perform public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-space-' || st, 'name', 'Rb space', 'kind', 'flyer', 'suburb', 'Rbspace', 'rows', (select jsonb_agg(jsonb_build_object('address', o || st || ' Rbspace Street', 'names', v->>1) order by o) from jsonb_array_elements(b) with ordinality q(v, o))));
  end loop;
  select string_agg(ob.batch_key || ' ' || r.names || ': ' || r.send, ' / ') into e from public.outreach_rows r join public.outreach_batches ob on ob.id = r.batch_id where ob.batch_key like 'rb-space-_' and r.send <> b->(r.walk - 1)->>2;
  out := out || 'names spaced another way, filed before they asked and after: ' || (e is null) || case when e is not null then ' [' || e || ']' else '' end || '; ';

  -- 4. the tracker's letters that never went: closed, in no count, and no reason to hold a later one
  j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-unsent', 'name', 'Rb unsent', 'kind', 'letter', 'suburb', 'Rbunsent', 'printed_on', td - 90, 'rows', jsonb_build_array(jsonb_build_object('address', '1 Rbunsent Road', 'names', 'Rbu Rbone', 'history', '{"not_sent":true}'::jsonb), jsonb_build_object('address', '2 Rbunsent Road', 'names', 'Jane Rbagent', 'history', '{"not_sent":true}'::jsonb),
    jsonb_build_object('address', '3 Rbunsent Road', 'names', 'Rbu Rbthree', 'history', jsonb_build_object('delivered_on', td - 80)), jsonb_build_object('address', '4 Rbunsent Road', 'names', 'X', 'history', jsonb_build_object('delivered_on', td - 80, 'not_sent', true)), jsonb_build_object('address', '5 Rbunsent Road', 'names', 'X', 'history', '{"not_sent":"yes"}'::jsonb),
    jsonb_build_object('address', '6 Rbunsent Road', 'names', 'X', 'history', '{"not_sent":true,"how":"called","said":"later"}'::jsonb), jsonb_build_object('address', '7 Rbunsent Road', 'names', 'X', 'history', jsonb_build_object('not_sent', true, 'replied_on', td - 9))))); x := (j->>'batch_id')::uuid; j2 := public.agent_outreach_batch(x);
  out := out || 'a letter that never went is closed, not to walk, to check or counted, and the batch is finished: ' || ((j->>'added')::int = 3 and jsonb_array_length(j->'skipped') = 4 and j->'skipped'->3->>'why' = 'It can''t be not sent when it was delivered or answered' and (j2->>'total')::int = 1 and (j2->>'delivered')::int = 1 and (j2->>'to_walk')::int = 0 and (j2->>'to_check')::int = 0 and j2->>'finished_at' is not null
     and (j2->'rows'->0->>'not_sent')::boolean and (select (v->>'sent')::int = 1 and (v->>'delivered')::int = 1 from jsonb_array_elements(public.agent_outreach_results()->'batches') v where v->>'id' = x::text)) || '; ';
  j := public.agent_outreach_file('{"format":"mre.outreach/1","batch":"rb-unsent-2","name":"Rb unsent 2","kind":"letter","suburb":"Rbunsent","rows":[{"address":"1 Rbunsent Road","names":"Rbu Rbone"}]}');
  out := out || 'and a later letter there goes: ' || ((j->>'to_check')::int = 0 and (select send = 'send' and flags = '[]' from public.outreach_rows where batch_id = (j->>'batch_id')::uuid)) || '; ';
  r1 := (j2->'rows'->0->>'id')::uuid; j := public.agent_outreach_next(r1, '{"do":"reopen"}'); out := out || 'opened again, it is still to walk: ' || ((j->>'to_walk')::boolean and not (j->>'not_sent')::boolean) || '; '; perform public.agent_outreach_next(r1, '{"do":"close"}');

  -- 5. a number and email from the reply go on the record a lead uses, once, with nothing there changed
  insert into public.crm_contacts (kind, display_name) values ('person', 'Rbreach Rbone') returning id into c1; perform public.agent_contact_method(c1, '{"kind":"phone","value":"021 000 9100","got":"given","label":"Rbwork"}');
  j := public.agent_outreach_file('{"format":"mre.outreach/1","batch":"rb-reach","name":"Rb reach","kind":"letter","suburb":"Rbvale","rows":[{"address":"1 Rbreach Street","names":"Rbreach Rbone"}]}'); select id into r1 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid;
  perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'emailed', 'said', 'offer', 'phone', '0210009100', 'email', 'rbreach@example.com', 'client_key', 'rbreach-0001')); j := public.agent_outreach_next(r1, jsonb_build_object('do', 'lead', 'contact_id', c1)); l1 := (j->>'lead_id')::uuid;
  out := out || 'a lead with someone in People gets the email they gave, and not the number again: ' || (select string_agg(value || coalesce(label, ''), ',' order by kind) = 'rbreach@example.com,021 000 9100Rbwork' from public.crm_contact_methods where contact_id = c1) || '; ';
  j := public.agent_outreach_file('{"format":"mre.outreach/1","batch":"rb-reach-2","name":"Rb reach 2","kind":"flyer","suburb":"Rbvale","rows":[{"address":"1 Rbreach Street","names":"Rbreach Rbone"}]}'); select id into r1 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid;
  perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'called', 'said', 'offer', 'phone', '021 000 9101', 'client_key', 'rbreach-0002')); perform public.agent_outreach_next(r1, jsonb_build_object('do', 'lead', 'lead_id', l1));
  out := out || 'and so does a lead that was there already: ' || (select count(*) = 3 and count(*) filter (where value_norm = '0210009101') = 1 from public.crm_contact_methods where contact_id = c1) || '; ';
  -- (the third review) never on somebody else's record. Two on the title: Rbcee and Rbdee. Each line: the home, what is sent, who has the number after
  insert into public.crm_contacts (kind, display_name) values ('person', 'Rbcee Rbpair') returning id into c1; bad := '';
  for k, b, wh, n in select * from (values ('contact', '{"name":"Rbdee Rbpair"}'::jsonb, '', 1), ('contact', '{"name":"Rbcee Rbpair"}', 'Rbcee Rbpair', 2), ('contact', '{}', '', 3), ('lead', '{"name":"Rbdee Rbpair"}', 'Rbdee Rbpair', 4), ('use', '{"name":"Rbdee Rbpair"}', 'Rbdee Rbpair', 4), ('use', '{"name":"Rbcee Rbpair"}', 'Rbcee Rbpair', 4), ('use', '{"name":"Rbzed Rbpair"}', '', 4),
      ('lead', '{"name":"Rbdee Rbpair"}', 'Rbcee Rbpair', 5)) v(a, b, c, d) loop
    m := (select count(*) from public.outreach_batches); if n = 5 then perform public.agent_contact_method(c1, jsonb_build_object('kind', 'phone', 'value', '021 999 ' || (1000 + m), 'got', 'given')); end if;
    j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-pair-' || m, 'name', 'Rb pair', 'kind', 'flyer', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', n || ' Rbpair Street', 'names', 'Rbcee and Rbdee Rbpair')))); select id into r1 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid;
    perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'called', 'said', 'offer', 'phone', '021 999 ' || (1000 + m), 'client_key', 'rbpair-000' || m));
    j := public.agent_outreach_next(r1, b || jsonb_build_object('do', case k when 'contact' then k else 'lead' end) || case k when 'use' then jsonb_build_object('lead_id', l1) else jsonb_build_object('contact_id', c1) end || case when n = 5 then '{"different_home":true}'::jsonb else '{}'::jsonb end);
    if k = 'lead' and n = 4 then l1 := (j->>'lead_id')::uuid; end if;
    e := coalesce((select string_agg(c.display_name, '+') from public.crm_contact_methods x2 join public.crm_contacts c on c.id = x2.contact_id where x2.value_norm = '021999' || (1000 + m)), '');
    if e <> wh or j->>'phone' <> '021 999 ' || (1000 + m) then bad := bad || k || n || ' ' || b::text || ': ' || e || ' '; end if;
  end loop;
  out := out || 'a number goes to the one who got in touch, theirs or made for them, and otherwise stays on the letter: ' || (bad = '') || case when bad <> '' then ' [' || replace(bad, ';', ',') || ']' else '' end || '; ';
  -- (the fourth review) one on the title, a lead there already: its contact gets the number only when it could be that owner, unless Tim picked
  -- the record himself. Two owners, and nobody said who rang: the number stays on the letter, whatever is made. Each line: the home, the names on
  -- the title, who the lead is with ('' = none there), what is sent, who has the number after
  bad := '';
  for n, st, k, b, wh in select * from (values (11, 'Rbeve Rbsole', 'Rbtim Rbtenant', '{}'::jsonb, ''), (12, 'Rbeve Rbsole', 'Rbeve Rbsole', '{}', 'Rbeve Rbsole'), (13, 'Rbeve Rbsole', 'Rbe Rbsole', '{}', 'Rbe Rbsole'), (14, 'Rbeve Rbsole', 'picked', '{}', 'Rbtim Rbtenant'),
      (15, 'Rbeve Rbtwin and Rbflo Rbtwin', '', '{"someone_else":true}', ''), (16, 'Rbeve Rbtwin and Rbflo Rbtwin', '', '{"someone_else":true,"name":"Rbflo Rbtwin"}', 'Rbflo Rbtwin'), (17, 'Rbgus Rbtwin and Rbhal Rbtwin', 'contact', '{"someone_else":true}', '')) v(a, b, c, d, e) loop if not many and n in (12, 13, 16) then continue; end if;   -- (every one of them on the stand-in)
    if n = 14 then select id into c1 from public.crm_contacts where display_name = 'Rbtim Rbtenant'; b := jsonb_build_object('contact_id', c1);
    elsif n < 14 then l1 := (public.agent_lead_create(jsonb_build_object('kind', 'seller', 'address', n || ' Rbsole Street, Rbvale', 'name', k, 'different', true, 'client_key', 'rbsole-lead-' || n))->>'id')::uuid; b := jsonb_build_object('lead_id', l1); end if;
    j := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rb-sole-' || n, 'name', 'Rb sole', 'kind', 'flyer', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', n || ' Rbsole Street', 'names', st)))); select id into r1 from public.outreach_rows where batch_id = (j->>'batch_id')::uuid;
    perform public.agent_outreach_reply(jsonb_build_object('row', r1, 'how', 'called', 'said', 'offer', 'phone', '021 999 20' || n, 'client_key', 'rbsole-00' || n));
    j := public.agent_outreach_next(r1, b || jsonb_build_object('do', case k when 'contact' then k else 'lead' end) || case when n >= 14 and k <> 'contact' then '{"different_home":true}'::jsonb else '{}'::jsonb end);
    e := coalesce((select string_agg(c.display_name, '+') from public.crm_contact_methods x2 join public.crm_contacts c on c.id = x2.contact_id where x2.value_norm = '02199920' || n), '');
    if e <> wh or j->>'phone' <> '021 999 20' || n then bad := bad || n || ': ' || e || ' '; end if;
  end loop;
  out := out || 'not on a tenant''s record because a lead is with them, nor on the first owner''s when nobody said who rang: ' || (bad = '') || case when bad <> '' then ' [' || replace(bad, ';', ',') || ']' else '' end || '; ';
  -- @@2
  -- ── two records that are one person (the check for doubles, "Same person"), and two goals: the letters and every "do not contact" go along ──
  declare
    a uuid; b uuid; keep uuid; go uuid; sa uuid; sb uuid; la uuid; lb uuid; lk uuid; lk2 uuid; g1 uuid; g2 uuid; ra uuid; i int := 0; s text; src text; side text; ev text; evs uuid[]; pl jsonb; bads text := ''; both text := ''; sames text := ''; stays text := ''; goals text := ''; lifts text := ''; pairs text := ''; offs text := ''; joints text := ''; marks text := ''; mets text := '';
  begin
    -- a batch with one letter to each name: what became of each, in order
    create function pg_temp.rbj_send(p_key text, p_names text[]) returns text language plpgsql as $f$
    declare v jsonb; begin
      v := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rbj-' || p_key, 'name', 'Rb join', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', (select jsonb_agg(jsonb_build_object('address', x.o || ' Rbj' || p_key || ' Street', 'names', x.t) order by x.o) from unnest(p_names) with ordinality x(t, o))));
      return (select string_agg(r.send || case when r.why <> '' then ' ' || r.why else '' end, ', ' order by r.walk) from public.outreach_rows r where r.batch_id = (v->>'batch_id')::uuid); end $f$;
    -- someone in People with a number and, when p_letter, a letter they answered; p_stop: they then asked not to be contacted, on that letter or by itself
    create function pg_temp.rbj_person(p_name text, p_phone text, p_key text, p_letter boolean, p_stop boolean) returns uuid language plpgsql as $f$
    declare c uuid; r uuid; begin
      insert into public.crm_contacts (kind, display_name, first_name, lead_source, relationship) values ('person', p_name, split_part(p_name, ' ', 1), 'other', 'contact') returning id into c;
      insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (c, 'mobile', p_phone, true, 'tim');
      if p_letter then
        perform pg_temp.rbj_send(p_key, array[p_name]); select x.id into r from public.outreach_rows x join public.outreach_batches y on y.id = x.batch_id where y.batch_key = 'rbj-' || p_key;
        perform public.agent_outreach_reply(jsonb_build_object('row', r, 'how', 'called', 'said', 'offer', 'client_key', 'rbjreply-' || p_key)); perform public.agent_outreach_next(r, jsonb_build_object('do', 'contact', 'contact_id', c));
        if p_stop then perform public.agent_outreach_reply(jsonb_build_object('row', r, 'how', 'called', 'said', 'stop', 'client_key', 'rbjstopit-' || p_key)); end if;
      elsif p_stop then perform public.agent_outreach_stop(jsonb_build_object('names', p_name, 'contact_id', c));
      end if;
      return c; end $f$;

    -- @@a
    -- the check for doubles, each way round. One was "Rbjo... Rbstop..." when they asked; the other record is under a married name, with a letter of its own
    foreach side in array array['keep the one who asked', 'keep the other', 'both asked'] loop
      i := i + 1; s := translate(i::text, '123456789', 'abcdefghi');
      a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 95' || (10 + i), 'askd' || s, true, true); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 95' || (10 + i), 'wedd' || s, true, side = 'both asked');
      perform pg_temp.rbj_send('early' || s, array['Rbjo' || s || ' Rbwed' || s]);
      select id into sa from public.outreach_stops where contact_id = a and lifted_at is null; select id into sb from public.outreach_stops where contact_id = b and lifted_at is null;
      select md5(string_agg(e1::text, '|' order by e1.id)) into ev from public.outreach_events e1; select array_agg(id) into evs from public.outreach_events;
      if side = 'keep the other' then keep := b; go := a; else keep := a; go := b; end if;
      j := public.agent_double_get('person', keep, go); pl := case when (j->'a'->>'id')::uuid = keep then j->'a' else j->'b' end;
      if not (pl->'keep'->>'ok' = 'true' and pl->'keep'->'moves' @> '["1 letter or flyer"]' and (pl->'keep'->'moves' @> '["1 request not to be contacted"]') = (side <> 'keep the one who asked')
          and pl->'keep'->'stays' @> '["They asked not to be contacted, so letters and flyers stay held back, under either name."]' and pl->'lines' @> '["1 letter or flyer"]' and (pl->'lines')::text ~ 'Asked not to be contacted, [0-9]' = (side <> 'keep the other')) then bads := bads || side || ', what he is shown: ' || pl::text || ' '; end if;
      if public.double_strangers('person', go) <> '' then bads := bads || side || ', a stranger: ' || public.double_strangers('person', go) || ' '; end if;
      j2 := public.agent_person_double_join(keep, go, j->>'seen');
      if j2->>'state' is distinct from 'joined' or exists (select 1 from public.outreach_rows where contact_id = go) or exists (select 1 from public.outreach_stops where contact_id = go) or (select count(*) from public.outreach_rows where contact_id = keep) <> 2
        or not exists (select 1 from public.outreach_stops x1 where x1.id = sa and x1.contact_id = keep and x1.lifted_at is null and x1.row_id is not null and x1.names = 'Rbjo' || s || ' Rbstop' || s)
        or (side = 'both asked' and (not exists (select 1 from public.outreach_stops x1 where x1.id = sb and x1.contact_id = keep and x1.lifted_at is null) or (select count(*) from public.outreach_stops where contact_id = keep) <> 2)) or (side <> 'both asked' and (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 2)
        or (select custom->'joined'->'moved' ? 'outreach_rows.contact_id' and (custom->'joined'->'moved' ? 'outreach_stops.contact_id') = (side <> 'keep the one who asked') from public.crm_contacts where id = go) is not true
        or (select md5(string_agg(e1::text, '|' order by e1.id)) from public.outreach_events e1 where e1.id = any (evs)) <> ev then bads := bads || side || ', where they went: ' || j2::text || ' '; end if;
      st := pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s, 'Rbzed Rbwed' || s, 'Ann Rbfree' || s || ' and Rbjo' || s || ' Rbwed' || s]);
      if st <> 'left_out stop, left_out stop, send, left_out stop' or (select r.send || ' ' || r.why from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s) <> 'left_out stop' then bads := bads || side || ', letters after: ' || st || ' '; end if;
      if side = 'both asked' then   -- one lifted: the other still holds the name it is for
        perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'lift', true)); lifts := pg_temp.rbj_send('lift' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]);
        if (select lifted_at from public.outreach_stops where id = sb) is not null then lifts := lifts || ' (the other was lifted too)'; end if; end if;
    end loop;
    out := out || 'doubles joined, each way round and with both asking: the letters and every "do not contact" go to the one kept, no history changes, and both names are held back, filed before or after: ' || (bads = '') || case when bads <> '' then ' [' || replace(bads, ';', ',') || ']' else '' end || '; ';
    out := out || 'both asked and one is lifted: the other stands: ' || (lifts = 'send, left_out stop') || case when lifts <> 'send, left_out stop' then ' [' || lifts || ']' else '' end || '; ';

    -- "Same person", every kind of question, the newer one asking and the one kept asking
    foreach src in array array['property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person', 'named_share'] loop
      foreach side in array array['newer', 'kept'] loop
        i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); if not many and src in ('agreement_people', 'prelisting', 'ql_seller_lead', 'lead_person', 'offer_signer', 'lawyer_link', 'named_share') then continue; end if; if not many and (i / 2) % 2 = 0 and side = 'newer' or not many and (i / 2) % 2 = 1 and side = 'kept' then continue; end if;
        a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 96' || (10 + i), 'askd' || s, true, true); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 97' || (10 + i), 'wedd' || s, true, false);
        if side = 'newer' then keep := b; go := a; else keep := a; go := b; end if;
        insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (go, src, gen_random_uuid(), 'new', 'Same number as Rb', keep) returning id into lk;
        perform public.agent_person_link_resolve(lk, true);
        st := pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]);
        if st <> 'left_out stop, left_out stop' or (select archived_at from public.crm_contacts where id = go) is null or exists (select 1 from public.outreach_rows where contact_id = go) or exists (select 1 from public.outreach_stops where contact_id = go) or (select count(*) from public.outreach_rows where contact_id = keep) <> 2
          or (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 2 or public.outreach_person_now(go) <> keep then sames := sames || src || ', ' || side || ': ' || st || ' '; end if;
      end loop;
    end loop;
    out := out || '"Same person", ' || case when many then 'all ten' else 'three of the ten' end || ' kinds of question, whichever of them asked: the same: ' || (sames = '') || case when sames <> '' then ' [' || replace(sames, ';', ',') || ']' else '' end || '; ';
    -- a stop saved for the record that has gone (his page was open) goes on the one kept
    j := public.agent_outreach_stop(jsonb_build_object('names', 'Rblate Rbwed' || s, 'contact_id', go)); out := out || 'one put on for a record already joined goes on the one kept: ' || ((j->>'contact_id')::uuid = keep) || '; ';
    -- someone met (101): "Same person" on the meeting's own question, on the lead of one who might sell, and on a file's. Whichever of them asked, or is
    -- marked in People and not swept yet, joined by met_person_join: the meeting goes across, the letters and every "do not contact" with it, once each
    create function pg_temp.rbj_asks(p_c uuid, p_name text, p_key text) returns void language plpgsql as $f$ declare r uuid; begin
      perform pg_temp.rbj_send(p_key, array[p_name]); select x.id into r from public.outreach_rows x join public.outreach_batches y on y.id = x.batch_id where y.batch_key = 'rbj-' || p_key;
      perform public.agent_outreach_reply(jsonb_build_object('row', r, 'how', 'called', 'said', 'offer', 'client_key', 'rbjreply-' || p_key)); perform public.agent_outreach_next(r, jsonb_build_object('do', 'contact', 'contact_id', p_c)); end $f$;
    foreach src in array array['Just met', 'Might sell', 'a file'] loop
      foreach side in array array['newer', 'kept', 'newer marked', 'kept marked'] loop
        i := i + 1; s := 'q' || translate(i::text, '0123456789', 'jabcdefghi'); if not many and (src, side) not in (('Just met', 'newer marked'), ('Might sell', 'kept')) then continue; end if;   -- (every one of them on the stand-in)
        keep := pg_temp.rbj_person('Rbjo' || s || ' Rbhad' || s, '021 001 95' || (10 + i), 'had' || s, true, false);
        j := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', case src when 'a file' then 'Just met' else src end, 'name', 'Rbjo' || s || ' Rbmet' || s, 'phone', case when src <> 'a file' then '021 001 95' || (10 + i) end, 'place', 'Rbvale')); go := (j->>'contact_id')::uuid;
        perform pg_temp.rbj_asks(go, 'Rbjo' || s || ' Rbmet' || s, 'met' || s);
        if src = 'a file' then insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (go, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rb', keep) returning id into lk;
        else select id into lk from public.person_links where contact_id = go and doubt_contact_id = keep and source = case src when 'Might sell' then 'lead' else 'met' end; end if;
        if lk is null then mets := mets || src || ', ' || side || ', not asked: ' || j::text || ' '; continue; end if;
        a := case when side like 'newer%' then go else keep end; select display_name into k from public.crm_contacts where id = a;
        if side like '%marked' then update public.crm_contacts set status = 'do_not_contact' where id = a; else perform public.agent_outreach_stop(jsonb_build_object('names', k, 'contact_id', a)); end if;
        perform public.agent_person_link_resolve(lk, true);
        st := pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbhad' || s, 'Rbjo' || s || ' Rbmet' || s, 'Rbzed Rbmet' || s]);
        if st <> 'left_out stop, left_out stop, send' or (select archived_at from public.crm_contacts where id = go) is null or exists (select 1 from public.outreach_rows where contact_id = go) or exists (select 1 from public.outreach_stops where contact_id = go) or (select count(*) from public.outreach_rows where contact_id = keep) <> 2
          or (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 2 or (select count(*) from public.outreach_stops where contact_id = keep) <> 2 or public.outreach_person_now(go) <> keep or (select custom->>'joined_to' from public.crm_contacts where id = go) is distinct from keep::text
          or not exists (select 1 from public.crm_communication_links where communication_id = (j->>'id')::uuid and contact_id = keep) or public.agent_outreach_sweep()->>'added' <> '0' then mets := mets || src || ', ' || side || ': ' || st || ' '; end if;
      end loop;
    end loop;
    -- one with no name (on the stand-in); and a join that is refused, which keeps nothing: not even the mark in People it started by putting on
    if many then i := i + 1; s := 'q' || translate(i::text, '0123456789', 'jabcdefghi'); keep := pg_temp.rbj_person('Rbjo' || s || ' Rbhad' || s, '021 001 95' || (10 + i), 'had' || s, true, true); j := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Just met', 'phone', '021 001 95' || (10 + i))); go := (j->>'contact_id')::uuid;
    perform public.agent_person_link_resolve((select id from public.person_links where contact_id = go and doubt_contact_id = keep), true);
    if (select archived_at from public.crm_contacts where id = go) is null or (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 1 then mets := mets || 'with no name '; end if; end if;
    i := i + 1; s := 'q' || translate(i::text, '0123456789', 'jabcdefghi'); keep := pg_temp.rbj_person('Rbjo' || s || ' Rbhad' || s, '021 001 95' || (10 + i), 'had' || s, true, false); j := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Just met', 'name', 'Rbjo' || s || ' Rbmet' || s, 'phone', '021 001 95' || (10 + i))); go := (j->>'contact_id')::uuid;
    insert into public.person_links (contact_id, source, source_id, matched_by) values (go, 'offer_signer', gen_random_uuid(), 'new'); update public.crm_contacts set status = 'do_not_contact' where id = go; ok := false;
    begin perform public.agent_person_link_resolve((select id from public.person_links where contact_id = go and doubt_contact_id = keep), true); exception when others then ok := sqlerrm like 'The newer record is on an offer, so the two can''t be joined%'; end;
    if not ok or exists (select 1 from public.outreach_stops where contact_id in (go, keep)) or (select count(*) from public.outreach_rows where contact_id = keep) <> 1 then mets := mets || 'refused '; end if;
    out := out || 'someone met, joined by ' || case when many then 'the meeting''s question, a lead''s or a file''s' else 'the meeting''s question or a lead''s' end || ', whichever of them asked: the letters and every "do not contact" go along, for both names, once each: ' || (mets = '') || case when mets <> '' then ' [' || replace(mets, ';', ',') || ']' else '' end || '; ';

    -- the newer record stays, as something else still names it: each page has its own, both names are held, nothing is put on twice; then the last question archives it
    foreach side in array array['newer', 'kept'] loop
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi');
      a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 96' || (10 + i), 'askd' || s, true, true); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 97' || (10 + i), 'wedd' || s, true, false);
      if side = 'newer' then keep := b; go := a; else keep := a; go := b; end if;
      insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (go, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rb', keep) returning id into lk; insert into public.person_links (contact_id, source, source_id, matched_by) values (go, 'lawyer_link', gen_random_uuid(), 'new') returning id into lk2;
      perform public.agent_person_link_resolve(lk, true);
      if (select archived_at from public.crm_contacts where id = go) is not null or (select count(*) from public.outreach_rows where contact_id = go) <> 1 or (select string_agg(q1.c, '|') from (select count(*)::text c from public.outreach_stops where contact_id in (keep, go) and lifted_at is null group by contact_id) q1) <> '1|1'
        or pg_temp.rbj_send('stay' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]) <> 'left_out stop, left_out stop' then stays := stays || side || ', while it stays '; end if;
      update public.person_links set doubt = 'Same name', doubt_contact_id = keep where id = lk2; perform public.agent_person_link_resolve(lk2, true);
      if (select archived_at from public.crm_contacts where id = go) is null or (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 2 or exists (select 1 from public.outreach_stops where contact_id = go) or exists (select 1 from public.outreach_rows where contact_id = go) then stays := stays || side || ', once it goes '; end if;
    end loop;
    out := out || 'when the newer record stays, "do not contact" is on both, and goes with it later: ' || (stays = '') || case when stays <> '' then ' [' || stays || ']' else '' end || '; ';
    -- nobody asked: the letters go along, and no "do not contact" comes from nowhere
    i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 9601', 'askd' || s, true, false); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 9601', 'wedd' || s, true, false);
    j := public.agent_double_get('person', a, b); perform public.agent_person_double_join(a, b, j->>'seen');
    out := out || 'nobody asked: the letters go, and nobody is held back: ' || ((select count(*) = 2 from public.outreach_rows where contact_id = a) and not exists (select 1 from public.outreach_stops where contact_id in (a, b)) and pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]) = 'send, send') || '; ';

    -- whose "do not contact" it is. A couple's letter with the first owner's record on it; only the second one asked: it isn't the first one's, and a join
    -- puts nothing on for the first. An older one that names somebody else moves with the record and makes no more either.
    foreach side in array array['reply', 'button'] loop if not many and side = 'button' then continue; end if;   -- (every one of them on the stand-in)
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbann' || s || ' Rbpair' || s, '021 000 98' || i, 'solo' || s, false, false); b := pg_temp.rbj_person('Rbann' || s || ' Rbwed' || s, '021 000 98' || i, 'solo' || s, false, false);
      perform pg_temp.rbj_send('pair' || s, array['Rbann' || s || ' Rbpair' || s || ' and Rbbob' || s || ' Rbpair' || s]); select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-pair' || s;
      update public.outreach_rows set contact_id = a where id = ra;
      if side = 'reply' then perform public.agent_outreach_reply(jsonb_build_object('row', ra, 'how', 'called', 'said', 'stop', 'who', jsonb_build_array('Rbbob' || s || ' Rbpair' || s), 'client_key', 'rbjpair-2' || s)); select id into sa from public.outreach_stops where row_id = ra;
        if (select contact_id from public.outreach_stops where id = sa) is not null then pairs := pairs || 'the second one''s is on the first one''s record '; end if;
        update public.outreach_stops set contact_id = a where id = sa;   -- as an older one was saved
      else update public.outreach_rows set aside = jsonb_build_object('Rbann' || s || ' Rbpair' || s, 'agent') where id = ra; j := public.agent_outreach_stop(jsonb_build_object('row', ra)); sa := (j->>'id')::uuid;
        if j->>'names' <> 'Rbbob' || s || ' Rbpair' || s or j->>'contact_id' is not null then pairs := pairs || 'the button: ' || j::text || ' '; end if;
      end if;
      j := public.agent_double_get('person', b, a);
      if j::text ~ 'They asked not to be contacted|Asked not to be contacted' then pairs := pairs || side || ', shown: ' || j::text || ' '; end if;
      perform public.agent_person_double_join(b, a, j->>'seen');
      if exists (select 1 from public.outreach_stops where id <> sa and contact_id in (a, b)) or (side = 'reply' and not exists (select 1 from public.outreach_stops where id = sa and contact_id = b and lifted_at is null))
        or pg_temp.rbj_send('paired' || s, array['Rbann' || s || ' Rbpair' || s, 'Rbann' || s || ' Rbwed' || s, 'Rbbob' || s || ' Rbpair' || s]) <> 'send, send, left_out stop' then pairs := pairs || side || ', after the join '; end if;
    end loop;
    out := out || 'only one of a couple asked: the other''s record says nothing, and a join holds nobody back who never asked: ' || (pairs = '') || case when pairs <> '' then ' [' || replace(pairs, ';', ',') || ']' else '' end || '; ';

    -- a name whose own "do not contact" Tim lifted stays lifted through a join, unless a newer one names it
    foreach side in array array['lifted', 'lifted, then asked again', 'lifted, both pages stay'] loop if not many and side = 'lifted, then asked again' then continue; end if;   -- (every one of them on the stand-in)
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 98' || i, 'askd' || s, false, true); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 98' || i, 'wedd' || s, false, true);
      select id into sb from public.outreach_stops where contact_id = b and lifted_at is null; perform public.agent_outreach_stop(jsonb_build_object('stop', sb, 'lift', true)); update public.outreach_stops set created_at = created_at - interval '1 minute' where id = sb;
      if side = 'lifted, then asked again' then perform public.agent_outreach_stop(jsonb_build_object('names', 'Rbjo' || s || ' Rbwed' || s, 'contact_id', b)); end if;
      if side = 'lifted, both pages stay' then
        insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rb', a) returning id into lk; insert into public.person_links (contact_id, source, source_id, matched_by) values (b, 'lawyer_link', gen_random_uuid(), 'new');
        perform public.agent_person_link_resolve(lk, true); if (select archived_at from public.crm_contacts where id = b) is not null then offs := offs || side || ': it went '; end if;
      else j := public.agent_double_get('person', a, b);
        if (j::text ~ ('but not for Rbjo' || s || ' Rbwed' || s || ', as you lifted that one')) <> (side = 'lifted') then offs := offs || side || ', shown: ' || j::text || ' '; end if;
        perform public.agent_person_double_join(a, b, j->>'seen'); end if;
      st := pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]);
      if st <> (case side when 'lifted, then asked again' then 'left_out stop, left_out stop' else 'left_out stop, send' end) then offs := offs || side || ': ' || st || ' '; end if;
    end loop;
    out := out || 'what Tim lifted isn''t brought back by a join, unless they asked again: ' || (offs = '') || case when offs <> '' then ' [' || replace(offs, ';', ',') || ']' else '' end || '; ';

    -- a "do not contact" put on somebody's record later holds for the names of records joined into theirs; taken off again, those go too
    i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 98' || i, 'askd' || s, false, false); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 98' || i, 'wedd' || s, false, false);
    j := public.agent_double_get('person', a, b); perform public.agent_person_double_join(a, b, j->>'seen'); perform pg_temp.rbj_send('early' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s, 'Rbother' || s || ' Rbwed' || s]);
    sa := (public.agent_outreach_stop(jsonb_build_object('names', 'Rbjo' || s || ' Rbstop' || s))->>'id')::uuid; st := (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', a)); st := st || ' | ' || (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', a)); n := (select count(*) from public.outreach_stops where contact_id = a);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', '')); st := st || ' | ' || (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', a)); st := st || ' | ' || (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s);
    out := out || 'one put on a joined person''s record afterwards holds for both names, once, and off again with the link: ' || (n = 2 and st = 'left_out, send, send | left_out, left_out, send | left_out, send, send | left_out, left_out, send') || case when n = 2 and st = 'left_out, send, send | left_out, left_out, send | left_out, send, send | left_out, left_out, send' then '' else ' [' || n || ': ' || st || ']' end || '; ';

    -- a record under two people's names joined to one of them: the other isn't held back; and linked to it, only the one who asked is
    foreach side in array array['the joint one goes', 'the joint one stays', 'the other of the two asked'] loop if not many and side <> 'the other of the two asked' then continue; end if;   -- (every one of them on the stand-in)
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbann' || s || ' Rbstop' || s, '021 000 98' || i, 'askd' || s, false, side <> 'the other of the two asked'); b := pg_temp.rbj_person('Rbann' || s || ' and Rbbob' || s || ' Rbwed' || s, '021 000 98' || i, 'none' || s, false, false);
      if side = 'the other of the two asked' then sa := (public.agent_outreach_stop(jsonb_build_object('names', 'Rbbob' || s || ' Rbwed' || s))->>'id')::uuid; perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', b));
        if (select count(*) from public.outreach_stops where contact_id = b) <> 1 then joints := joints || 'linked to the joint one, it made more '; end if; end if;
      if side = 'the joint one goes' then keep := a; go := b; else keep := b; go := a; end if;
      j := public.agent_double_get('person', keep, go); perform public.agent_person_double_join(keep, go, j->>'seen'); st := pg_temp.rbj_send('late' || s, array['Rbann' || s || ' Rbstop' || s, 'Rbann' || s || ' Rbwed' || s, 'Rbbob' || s || ' Rbwed' || s]);
      if st <> (case side when 'the other of the two asked' then 'send, send, left_out stop' else 'left_out stop, left_out stop, send' end) then joints := joints || side || ': ' || st || ' '; end if;
    end loop;
    out := out || 'a record under two names joined to one of them never holds back the other: ' || (joints = '') || case when joints <> '' then ' [' || replace(joints, ';', ',') || ']' else '' end || '; ';

    -- marked in People: "do not contact" holds letters back, having died only asks him; once each, and a lift stands
    i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbmark' || s || ' Rbdnc' || s, '021 000 9890', 'mark' || s, false, false); b := pg_temp.rbj_person('Rblate' || s || ' Rbgone' || s, '021 000 9891', 'gone' || s, false, false);
    st := pg_temp.rbj_send('before' || s, array['Rbmark' || s || ' Rbdnc' || s, 'R Rbdnc' || s, 'Rblate' || s || ' Rbgone' || s, 'Rbfree' || s || ' Rbgone' || s]); marks := '';
    update public.crm_contacts set status = 'do_not_contact' where id = a; update public.crm_contacts set status = 'deceased', archived_at = now() where id = b;
    j := public.agent_outreach_sweep(); st := st || ' | ' || (select string_agg(r.send || case when r.why <> '' then ' ' || r.why else '' end, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-before' || s);
    st := st || ' | ' || pg_temp.rbj_send('after' || s, array['Rbmark' || s || ' Rbdnc' || s, 'R Rbdnc' || s, 'Rblate' || s || ' Rbgone' || s, 'Rbfree' || s || ' Rbgone' || s]);
    if j->>'added' <> '2' or st <> 'send, send, send, send | left_out stop, check maybe, check died, send | left_out stop, check maybe, check died, send' then marks := marks || j::text || ': ' || st || ' '; end if;
    select id into sa from public.outreach_stops where contact_id = a and kind = 'status' and address = '' and addr_key is null and why = 'Marked do not contact in People'; select id into sb from public.outreach_stops where contact_id = b and kind = 'died';
    if sa is null or sb is null or public.agent_outreach_sweep()->>'added' <> '0' then marks := marks || 'not once each '; end if;
    select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-after' || s and r.walk = 3; j := public.agent_outreach_row(ra);
    if j->'stops' <> '[]' or not j->'flags' @> jsonb_build_array(jsonb_build_object('code', 'died', 'who', jsonb_build_array('Rblate' || s || ' Rbgone' || s))) or public.double_side('person', b)::text ~* 'asked not' or public.double_side('person', a)::text ~* 'asked not' then marks := marks || 'one who has died reads as a request: ' || j::text || ' '; end if;
    if public.agent_outreach_decide(ra, '{"do":"send"}')->>'send' <> 'send' or public.agent_outreach_decide(ra, '{"do":"leave_out"}')->>'send' <> 'left_out' or public.agent_outreach_decide(ra, '{"do":"different"}')->>'send' <> 'send' then marks := marks || 'he can''t say what to do with it '; end if;
    if (select x1->>'to_check' from jsonb_array_elements(public.agent_outreach()->'batches') x1 where x1->>'id' = (select batch_id::text from public.outreach_rows where id = ra)) is distinct from '1' then marks := marks || 'the count to check '; end if;
    -- lifted, and swept again: still lifted. A filing finds one marked since by itself, and holds back the letters filed before too
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'lift', true)); perform public.outreach_status_sweep();
    x := pg_temp.rbj_person('Rbnew' || s || ' Rbdnc' || s || 'x', '021 000 9892', 'new' || s, false, false); perform pg_temp.rbj_send('filed' || s, array['Rbnew' || s || ' Rbdnc' || s || 'x']); update public.crm_contacts set status = 'do_not_contact' where id = x;
    st := pg_temp.rbj_send('lifted' || s, array['Rbmark' || s || ' Rbdnc' || s, 'Rbnew' || s || ' Rbdnc' || s || 'x']); st := st || ' | ' || (select r.send from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-filed' || s);
    if st <> 'send, left_out stop | left_out' or (select lifted_at from public.outreach_stops where id = sa) is null then marks := marks || 'after a lift: ' || st || ' '; end if;
    out := out || 'marked in People: "do not contact" holds letters back, one who has died is only to check and never a request, once each, and what he lifts stays lifted: ' || (marks = '') || case when marks <> '' then ' [' || replace(marks, ';', ',') || ']' else '' end || '; ';

    -- @@b
    -- ── what the sixth review found ──
    -- a letter kept as a person, who then asked: p_who are the ones ticked, one after the other. Whose it is, whether he is asked, and a new letter to each name
    create function pg_temp.rbj_ask(p_key text, p_title text, p_person text, p_who text[], p_ways text[]) returns text language plpgsql as $f$
    declare c uuid; r uuid; w text; v jsonb; begin
      insert into public.crm_contacts (kind, display_name, first_name, lead_source, relationship) values ('person', p_person, split_part(p_person, ' ', 1), 'other', 'contact') returning id into c;
      perform pg_temp.rbj_send('k' || p_key, array[p_title]); select x.id into r from public.outreach_rows x join public.outreach_batches y on y.id = x.batch_id where y.batch_key = 'rbj-k' || p_key;
      update public.outreach_rows set contact_id = c, outcome = 'contact' where id = r;
      foreach w in array p_who loop if w = '*' then perform public.agent_outreach_stop(jsonb_build_object('row', r)); continue; end if;   -- (*: the button on the letter, not a reply)
        perform public.agent_outreach_reply(jsonb_build_object('row', r, 'how', 'called', 'said', 'stop', 'client_key', 'rbjask-' || p_key || md5(w)) || case when w = '' then '{}'::jsonb else jsonb_build_object('who', jsonb_build_array(w)) end); end loop;
      v := public.agent_outreach_row(r);
      return (select count(*) filter (where contact_id = c) > 0 from public.outreach_stops) || ', ' || (v->'stops' @> '[{"ask":true}]') || ', ' || pg_temp.rbj_send('n' || p_key, p_ways); end $f$;
    -- "yes, it's them", as the page sends it, for the request under these names on that letter: whose is on the person's record then, and a new letter to each name
    create function pg_temp.rbj_yes(p_key text, p_names text, p_ways text[]) returns text language plpgsql as $f$
    declare v jsonb; q jsonb; begin
      select public.agent_outreach_row(x.id) into v from public.outreach_rows x join public.outreach_batches y on y.id = x.batch_id where y.batch_key = 'rbj-k' || p_key;
      select z into q from jsonb_array_elements(v->'stops') z where z->>'names' = p_names and z->'ask' = 'true'; if q is null then return 'not asked'; end if;
      perform public.agent_outreach_stop(jsonb_build_object('stop', q->>'id', 'contact_id', v->'contact'->>'id'));
      return (select string_agg(names, ' + ' order by names collate "C") from public.outreach_stops where contact_id = (v->'contact'->>'id')::uuid and lifted_at is null) || ', ' || pg_temp.rbj_send('y' || p_key, p_ways); end $f$;
    create function pg_temp.rbj_marked(p_name text, p_status text) returns uuid language sql as $f$ insert into public.crm_contacts (kind, display_name, lead_source, relationship, status) values ('person', p_name, 'other', 'contact', p_status) returning id $f$;
    create function pg_temp.rbj_same(p_go uuid, p_keep uuid) returns void language plpgsql as $f$ declare l uuid; begin
      insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (p_go, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rb', p_keep) returning id into l; perform public.agent_person_link_resolve(l, true); end $f$;
    -- @@c
    -- 1. the title has the name another way: only he can say it is them (outreach_whose), and when he does it holds for the record's own name too
    st := concat_ws(' | ', pg_temp.rbj_ask('a', 'J Rbsixa', 'Rbjane Rbsixa', '{""}', '{J Rbsixa,Rbjane Rbsixa}'), pg_temp.rbj_ask('b', 'Rbjane Rbsixbmaiden', 'Rbjane Rbsixbwed', '{""}', '{Rbjane Rbsixbmaiden,Rbjane Rbsixbwed}'), pg_temp.rbj_ask('c', 'Rbsixc Holdings Limited', 'Rbann Rbsixd', '{""}', '{Rbsixc Holdings Limited,Rbann Rbsixd}'),
      pg_temp.rbj_ask('d', 'R Rbsixe and M Rbsixe', 'Rbmia Rbsixe', '{""}', '{R Rbsixe and M Rbsixe,Rbmia Rbsixe}'), pg_temp.rbj_ask('e', 'R Rbsixf and M Rbsixf', 'Rbmia Rbsixf', '{R Rbsixf,M Rbsixf}', '{M Rbsixf,Rbmia Rbsixf}'));
    st := st || ' | ' || pg_temp.rbj_yes('b', 'Rbjane Rbsixbmaiden', '{Rbjane Rbsixbwed}'); e := 'false, true, left_out stop, send | false, true, left_out stop, send | false, true, left_out stop, send | false, true, left_out stop, check maybe | false, true, left_out stop, check maybe | Rbjane Rbsixbmaiden + Rbjane Rbsixbwed, left_out stop';
    out := out || 'the title has their name another way, or a company, or both of a couple asked: not on their record till he says so, and then for its name too: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_ask('f', 'R Rbsixg and M Rbsixg', 'Rbmia Rbsixgwed', '{M Rbsixg}', '{M Rbsixg,Rbmia Rbsixgwed}'), pg_temp.rbj_ask('g', 'Rbpam Rbsixh and Rbquin Rbsixh', 'Rbpam Rbsixh', '{Rbquin Rbsixh}', '{Rbpam Rbsixh,Rbquin Rbsixh}'), pg_temp.rbj_ask('h', 'Rbpam Rbsixi and Rbquin Rbsixi', 'Rbpam and Rbquin Rbsixi', '{""}', '{Rbpam Rbsixi,Rbquin Rbsixi}'));
    out := out || 'only one of a couple asked and no name says which: he is asked, not when they are plainly the other one, and both, on a record of the two, hold both: ' || (st = 'false, true, left_out stop, send | false, false, send, left_out stop | true, false, left_out stop, left_out stop') || case when st = 'false, true, left_out stop, send | false, false, send, left_out stop | true, false, left_out stop, left_out stop' then '' else ' [' || st || ']' end || '; ';
    -- (the seventh review) never on the record of somebody who didn't ask, and never silent: everyone on a title of two asked, and the record's name isn't plainly one of theirs
    -- (a short form, a married name, a tenant); and one of two whose names both fit the record asked
    st := pg_temp.rbj_ask('m', 'Rbann Rbsixm and Rbben Rbsixm', 'Rbtom Rbtenantm', '{""}', '{Rbtom Rbtenantm}');
    if many then st := concat_ws(' | ', st, pg_temp.rbj_ask('j', 'Rbben and Rbannie Rbsixj', 'Rbann Rbsixj', '{""}', '{Rbann Rbsixj}'), pg_temp.rbj_ask('k', 'Rbelizabeth Rbsixk and Rbron Rbsixk', 'Rbliz Rbsixk', '{""}', '{Rbron Rbsixk,Rbliz Rbsixk}'), pg_temp.rbj_ask('l', 'R Rbsixl and M Rbsixl', 'Rbmia Rbsixlwed', '{""}', '{M Rbsixl,Rbmia Rbsixlwed}'),
      pg_temp.rbj_ask('q', 'Rbann Rbsixq and Rbben Rbsixq', 'Rbtom Rbtenantq', '{Rbann Rbsixq,Rbben Rbsixq}', '{Rbtom Rbtenantq}')); end if;   -- (every one of them on the stand-in)
    e := 'false, true, send' || case when many then ' | false, true, check maybe | false, true, left_out stop, send | false, true, left_out stop, send | false, true, send' else '' end;
    out := out || 'both of a couple asked, and the record''s name is not plainly one of theirs, a tenant''s too: he is asked: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := pg_temp.rbj_ask('n', 'Rbsam John Rbsixn and Rbsam Mary Rbsixn', 'Rbsam Rbsixn', '{Rbsam Mary Rbsixn}', '{Rbsam Mary Rbsixn}');
    if many then st := concat_ws(' | ', st, pg_temp.rbj_ask('o', 'Rbsam Rbsixo and Rbsam Rbfoxo', 'Rbsam', '{Rbsam Rbfoxo}', '{Rbsam Rbfoxo,Rbsam Rbsixo}'), pg_temp.rbj_ask('p', 'Rbsam Rbsixp and Rbsam Rbfoxp', 'Rbsam Rbsixp', '{Rbsam Rbfoxp}', '{Rbsam Rbfoxp,Rbsam Rbsixp}')); end if;
    e := 'false, true, left_out stop' || case when many then ' | false, true, left_out stop, send | false, false, left_out stop, send' else '' end;
    out := out || 'one of two with the same first name asked: when the record could be either he is asked, and not when it is plainly the other one: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    -- (the eighth review) one owner, by a reply and by the button, an owner and a company, or a title with no names, and their tenant's record; a relative whose name starts the same;
    -- and one who could be the record asks, then the other owner. Nothing on the record, a letter to its name elsewhere never left out, and he is asked. Then he says yes, for one request each
    st := concat_ws(' | ', pg_temp.rbj_ask('ra', 'Rbann Rbevena', 'Rbtom Rbtenanta', '{""}', '{Rbtom Rbtenanta}'), pg_temp.rbj_ask('rb', 'Rbann Rbevenb', 'Rbtom Rbtenantb', '{*}', '{Rbtom Rbtenantb}'), pg_temp.rbj_ask('rc', 'Rbann Rbevenc and Rbevenc Holdings Limited', 'Rbtom Rbtenantc', '{""}', '{Rbtom Rbtenantc}'),
      pg_temp.rbj_ask('rd', '', 'Rbtom Rbtenantd', '{""}', '{Rbtom Rbtenantd}'), pg_temp.rbj_ask('re', 'Rbjohn Rbevene and Rbmary Rbevene', 'Rbjo Rbevene', '{""}', '{Rbjo Rbevene}'), pg_temp.rbj_ask('rf', 'Rbquin Rbevenf and Rbivy Rbevenf', 'Rbquinton Rbevenf', '{Rbquin Rbevenf,Rbivy Rbevenf}', '{Rbquinton Rbevenf}'));
    e := 'false, true, send | false, true, send | false, true, send | false, true, send | false, true, check maybe | false, true, check maybe';
    out := out || 'a tenant''s record, a relative''s, or one that could be the first who asked when the other asks next: nothing is on it, and he is asked: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_yes('ra', 'Rbann Rbevena', '{Rbtom Rbtenanta}'), pg_temp.rbj_yes('re', 'Rbjohn Rbevene and Rbmary Rbevene', '{Rbjo Rbevene}'), pg_temp.rbj_yes('rf', 'Rbquin Rbevenf', '{Rbquinton Rbevenf}'));
    e := 'Rbann Rbevena + Rbtom Rbtenanta, left_out stop | Rbjo Rbevene + Rbjohn Rbevene and Rbmary Rbevene, left_out stop | Rbquin Rbevenf + Rbquinton Rbevenf, left_out stop';
    out := out || 'and when he says it is them, that request and no other is on their record, and holds for their name: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_ask('rg', 'Rbann Rbeveng', 'Rbann Rbeveng', '{""}', '{Rbann Rbeveng}'), pg_temp.rbj_ask('rh', 'Rbann Rbevenh and Rbben Rbevenh', 'Rbann Rbevenh', '{Rbann Rbevenh}', '{Rbann Rbevenh,Rbben Rbevenh}'), pg_temp.rbj_ask('ri', 'Rbann Rbeveni and Rbben Rbeveni', 'Rbben Rbeveni', '{""}', '{Rbben Rbeveni}'));
    e := 'true, false, left_out stop | true, false, left_out stop, send | true, false, left_out stop';
    out := out || 'a name that is plainly theirs still goes on their record by itself: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    -- @@d
    -- (the ninth review) letters to one address under one title, each kept as one of p_people (letter 1 as the first), and what happens to them in turn: "1 ask" (a reply, saved twice as a phone
    -- with no signal does), "1 ask Name", "1 button", "1 yes" (to every question on that page), "1 lift Name" (off that person's record), "1 own" (one on the record's own name, put on and lifted),
    -- "1 unlink". Then the questions left on each page, the stops that hold for the title's names, and a new letter to each person's own name
    create function pg_temp.rbj_play(p_key text, p_title text, p_people text[], p_do text[]) returns text language plpgsql as $f$
    declare ls uuid[] := '{}'; cs uuid[] := '{}'; r uuid; c uuid; w text; d text; nm text; l int; n int := 0; k jsonb; v text := ''; was text; q record; begin
      for l in 1..cardinality(p_people) loop
        insert into public.crm_contacts (kind, display_name, first_name, lead_source, relationship) values ('person', p_people[l], split_part(p_people[l], ' ', 1), 'other', 'contact') returning id into c;
        k := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rbp-' || p_key || l, 'name', 'Rb play', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', jsonb_build_array(jsonb_build_object('address', '4 Rbp' || p_key || ' Street', 'names', p_title)))); select x.id into r from public.outreach_rows x where x.batch_id = (k->>'batch_id')::uuid;
        ls := ls || r; cs := cs || c; end loop;
      for l in 1..cardinality(ls) loop update public.outreach_rows set contact_id = cs[l], outcome = 'contact' where id = ls[l]; end loop;
      foreach w in array p_do loop n := n + 1; l := split_part(w, ' ', 1)::int; d := split_part(w, ' ', 2); nm := nullif(regexp_replace(w, '^\S+ \S+ ?', ''), '');
        if d = 'ask' then k := jsonb_build_object('row', ls[l], 'how', 'called', 'said', 'stop', 'client_key', 'rbplay-' || p_key || '-' || n) || case when nm is null then '{}'::jsonb else jsonb_build_object('who', jsonb_build_array(nm)) end;
          perform public.agent_outreach_reply(k); was := (select count(*) || concat(sum(extract(epoch from x1.asked_again_at))) from public.outreach_stops x1); perform public.agent_outreach_reply(k);
          if was is distinct from (select count(*) || concat(sum(extract(epoch from x1.asked_again_at))) from public.outreach_stops x1) then v := v || 'sent again, it was saved again. '; end if;
        elsif d = 'button' then perform public.agent_outreach_stop(jsonb_build_object('row', ls[l]));
        elsif d = 'yes' then for q in select z->>'id' i from jsonb_array_elements(public.agent_outreach_row(ls[l])->'stops') z where z->'ask' = 'true' loop perform public.agent_outreach_stop(jsonb_build_object('stop', q.i, 'contact_id', cs[l])); end loop;
        elsif d = 'own' then k := public.agent_outreach_stop(jsonb_build_object('names', p_people[l], 'contact_id', cs[l])); perform public.agent_outreach_stop(jsonb_build_object('stop', k->>'id', 'lift', true));
        else for q in select x1.id i from public.outreach_stops x1 where x1.contact_id = cs[l] and x1.lifted_at is null and (x1.names = nm or d = 'unlink' and x1.from_stop is null) loop perform public.agent_outreach_stop(jsonb_build_object('stop', q.i) || case d when 'lift' then '{"lift":true}'::jsonb else '{"contact_id":""}' end); end loop; end if;
      end loop;
      for l in 1..cardinality(ls) loop v := v || (select count(*) filter (where z->'ask' = 'true') from jsonb_array_elements(public.agent_outreach_row(ls[l])->'stops') z) || ' '; end loop;
      return v || (select count(*) from public.outreach_stops x1 where x1.row_id = any (ls) and x1.lifted_at is null) || ' ' || pg_temp.rbj_send('p' || p_key, p_people); end $f$;
    st := concat_ws(' | ', pg_temp.rbj_play('a', 'Rbann Rbmaidena', '{Rbanna Rbmarrieda}', '{1 ask,1 yes,1 lift Rbanna Rbmarrieda,1 ask}'), pg_temp.rbj_play('b', 'Rbann Rbmaidenb', '{Rbanna Rbmarriedb}', '{1 ask,1 yes,1 lift Rbanna Rbmarriedb,1 button}'), pg_temp.rbj_play('c', 'Rbann Rbmaidenc', '{Rbanna Rbmarriedc}', '{1 ask,1 yes,1 lift Rbanna Rbmarriedc}'));
    e := '0 1 left_out stop | 0 1 left_out stop | 0 1 send';
    out := out || 'he said yes, then lifted her own name: asked again on that letter, by a reply or the button, it is held again, and not before: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_play('d', 'Rbann Rbmaidend', '{Rbanna Rbmarriedd}', '{1 ask,1 yes,1 lift Rbanna Rbmarriedd,1 lift Rbann Rbmaidend,1 ask}'), pg_temp.rbj_play('e', 'Rbann Rbmaidene', '{Rbanna Rbmarriede}', '{1 ask,1 yes,1 unlink,1 ask}'),
      pg_temp.rbj_play('f', 'Rbquin Rbtwof and Rbivy Rbtwof', '{Rbquinton Rbtwof}', '{1 ask Rbquin Rbtwof,1 yes,1 lift Rbquinton Rbtwof,1 ask Rbivy Rbtwof}'), pg_temp.rbj_play('g', 'Rbquin Rbtwog and Rbivy Rbtwog', '{Rbtom Rbtenantg}', '{1 ask,1 yes,1 lift Rbtom Rbtenantg,1 ask Rbivy Rbtwog}'));
    e := '1 1 send | 1 1 send | 1 2 check maybe | 1 2 send';
    out := out || 'his yes lifted, or taken off her, is no yes, and one for some names is never one for others: he is asked again: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_play('h', 'Rbbea Rbboldh', '{Rbbea Rbbwedh}', '{1 ask,1 own,1 ask,1 yes}'), pg_temp.rbj_play('i', 'Rbbea Rbboldi', '{Rbbea Rbbwedi}', '{1 ask,1 own,1 button,1 yes}'), pg_temp.rbj_play('j', 'Rbbea Rbboldj', '{Rbbea Rbbwedj}', '{1 ask,1 own,1 yes}'));
    e := '0 1 left_out stop | 0 1 left_out stop | 0 1 send';
    out := out || 'her own name lifted before he says yes: held when she asked again after the lift, and lifted still when she didn''t: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_play('k', 'Rbkay Rbkoldk', '{Rbkay Rbkwedk,Rbkay Rbkthirdk}', '{1 ask,1 yes,2 ask,2 button}'), pg_temp.rbj_play('l', 'Rbkay Rbkoldl', '{Rbkay Rbkwedl,Rbkay Rbkthirdl}', '{1 ask,1 yes,2 ask,2 yes,2 ask}'), pg_temp.rbj_play('m', 'Rbkay Rbkoldm', '{Rbkay Rbkwedm,Rbkay Rbkthirdm}', '{1 ask,2 ask}'),
      pg_temp.rbj_play('n', 'Rbkay Rbkoldn', '{Rbkay Rbkwedn,Rbkay Rbkthirdn}', '{1 ask,2 ask,2 yes}'), pg_temp.rbj_play('o', 'J Rbcpairo and M Rbcpairo', '{Rbjane Rbcpairo,Rbmia Rbcwedo}', '{1 ask,1 yes,2 ask}'), pg_temp.rbj_play('p', 'Rbkay Rbkoldp', '{Rbkay Rbkwedp,Rbkay Rbkoldp}', '{1 ask,2 ask}'));
    e := '0 1 2 left_out stop, send | 0 0 2 left_out stop, left_out stop | 1 1 2 send, send | 1 0 2 send, left_out stop | 0 1 2 left_out stop, send | 1 0 2 send, left_out stop';
    out := out || 'two letters to one address, kept as two people: each is asked about on its own letter, once, however often they ask: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    -- 2. asked again after he had lifted it, for a person with two names. 9. two requests on them, and one unlinked
    a := pg_temp.rbj_marked('Rbjo Rbsixold', 'active'); b := pg_temp.rbj_marked('Rbjo Rbsixnew', 'active'); perform pg_temp.rbj_same(b, a);
    perform public.agent_outreach_stop(jsonb_build_object('names', 'Rbjo Rbsixold', 'contact_id', a)); perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = a; update public.outreach_stops set created_at = created_at - interval '2 minutes', lifted_at = lifted_at - interval '1 minute' where contact_id = a;
    st := pg_temp.rbj_send('six2a', '{Rbjo Rbsixold,Rbjo Rbsixnew}'); sa := (public.agent_outreach_stop(jsonb_build_object('names', 'Rbjo Rbsixold', 'contact_id', a))->>'id')::uuid; st := st || ' | ' || pg_temp.rbj_send('six2b', '{Rbjo Rbsixold,Rbjo Rbsixnew}');
    -- (only the other name lifted: a third name joined on brings nothing back)
    perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = a and x1.lifted_at is null and x1.names = 'Rbjo Rbsixnew'; update public.outreach_stops set created_at = created_at - interval '1 minute' where contact_id = a and lifted_at is null; update public.outreach_stops set created_at = created_at - interval '1 minute', lifted_at = lifted_at - interval '30 seconds' where contact_id = a and lifted_at = now();
    perform pg_temp.rbj_same(pg_temp.rbj_marked('Rbjo Rbsixthree', 'active'), a); perform pg_temp.rbj_same(pg_temp.rbj_marked('Rbjo Rbsixfour', 'active'), a); st := st || ' | ' || pg_temp.rbj_send('six2c', '{Rbjo Rbsixold,Rbjo Rbsixnew,Rbjo Rbsixthree,Rbjo Rbsixfour}');
    out := out || 'asked again after a lift: both names are held, and a lift since stands through two more joins: ' || (st = 'send, send | left_out stop, left_out stop | left_out stop, send, left_out stop, left_out stop') || case when st = 'send, send | left_out stop, left_out stop | left_out stop, send, left_out stop, left_out stop' then '' else ' [' || st || ']' end || '; ';
    a := pg_temp.rbj_marked('Rbjo Rbsixuold', 'active'); b := pg_temp.rbj_marked('Rbjo Rbsixunew', 'active'); perform pg_temp.rbj_same(b, a);
    sa := (public.agent_outreach_stop('{"names":"Rbjo Rbsixuold"}')->>'id')::uuid; sb := (public.agent_outreach_stop('{"names":"Rbjo Rbsixuold","address":"9 Rbsix Street","suburb":"Rbvale"}')->>'id')::uuid; perform public.agent_outreach_stop(jsonb_build_object('stop', x1.t, 'contact_id', a)) from unnest(array[sa, sb]) x1(t);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', '')); st := pg_temp.rbj_send('six9a', '{Rbjo Rbsixuold,Rbjo Rbsixunew}'); perform public.agent_outreach_stop(jsonb_build_object('stop', sb, 'contact_id', '')); st := st || ' | ' || pg_temp.rbj_send('six9b', '{Rbjo Rbsixuold,Rbjo Rbsixunew}');
    out := out || 'one of two unlinked: the other still holds for both names, and off with it: ' || (st = 'left_out stop, left_out stop | left_out stop, send') || case when st = 'left_out stop, left_out stop | left_out stop, send' then '' else ' [' || st || ']' end || '; ';
    -- 3. marked, lifted, not marked any more, marked again. 7. a name changed since. 11. a name that can't be matched
    a := pg_temp.rbj_marked('Rbdes Rbsixm', 'do_not_contact'); st := public.outreach_status_sweep()::text; perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = a; st := st || public.outreach_status_sweep();
    update public.crm_contacts set status = 'active' where id = a; st := st || public.outreach_status_sweep(); st := st || case when exists (select 1 from public.outreach_status_gone()) then ' not noted' else '' end; update public.crm_contacts set status = 'do_not_contact' where id = a; st := st || ' ' || pg_temp.rbj_send('six3a', '{Rbdes Rbsixm}');
    update public.crm_contacts set status = 'active' where id = a; perform public.outreach_status_sweep(); st := st || ' ' || pg_temp.rbj_send('six3b', '{Rbdes Rbsixm}'); update public.crm_contacts set status = 'do_not_contact' where id = a; st := st || ' ' || public.outreach_status_sweep(); st := st || public.outreach_status_sweep() || (select count(*) from public.outreach_stops where contact_id = a);
    out := out || 'marked again in People after a lift and being unmarked: held again, once, and unmarked alone, it still holds: ' || (st = '100 left_out stop left_out stop 102') || case when st = '100 left_out stop left_out stop 102' then '' else ' [' || st || ']' end || '; ';
    a := pg_temp.rbj_marked('Rbfay Rbsixn', 'do_not_contact'); b := pg_temp.rbj_marked('Rbgus Rbsixo', 'deceased'); x := pg_temp.rbj_marked('Rbsixp (neighbour)', 'do_not_contact'); c1 := pg_temp.rbj_marked('Rbhal Rbsixq', 'do_not_contact'); st := public.outreach_status_sweep() || ' '; perform pg_temp.rbj_send('six7a', '{Rbfay Rbsixnwed,Rbgus Rbsixowed}');
    perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = c1; update public.crm_contacts set display_name = display_name || 'wed' where id in (a, b, c1); st := st || (select count(*) from public.outreach_status_left()) || public.outreach_status_sweep(); st := st || public.outreach_status_sweep() || ' ' || (select string_agg(r.send || ' ' || r.why, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six7a')
      || ' | ' || pg_temp.rbj_send('six7b', '{Rbfay Rbsixn,Rbfay Rbsixnwed,Rbgus Rbsixowed,Rbhal Rbsixqwed}');
    out := out || 'a name changed since they were swept is held too, once, not one whose mark he lifted, and a record with no name to match never asks for the lock: ' || (st = '3 220 left_out stop, check died | left_out stop, left_out stop, check died, send') || case when st = '3 220 left_out stop, check died | left_out stop, left_out stop, check died, send' then '' else ' [' || st || ']' end || '; ';
    -- marked and joined before any sweep, the kept one with a lift of its own. 12. what he is shown first
    st := ''; foreach side in array array['doubles', 'same, it goes', 'same, it stays'] loop if not many and side = 'same, it goes' then continue; end if; i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi');
      a := pg_temp.rbj_person('Rbeve Rbsixr' || s, '021 000 99' || i, 'sr' || s, false, false); b := pg_temp.rbj_person('Rbeve Rbsixs' || s, '021 000 99' || i, 'ss' || s, false, false); perform pg_temp.rbj_send('six3w' || s, array['Rbeve Rbsixr' || s, 'Rbeve Rbsixs' || s]);
      update public.crm_contacts set status = 'do_not_contact' where id = a; perform public.outreach_status_sweep(); perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = a; update public.outreach_stops set lifted_at = lifted_at - interval '1 minute' where contact_id = a;
      update public.crm_contacts set status = case when id = b then 'do_not_contact' else 'active' end where id in (a, b); if side = 'same, it stays' then insert into public.person_links (contact_id, source, source_id, matched_by) values (b, 'lawyer_link', gen_random_uuid(), 'new'); end if;
      if side = 'doubles' then j := public.agent_double_get('person', a, b); if j::text !~ 'Marked do not contact in People, so letters and flyers stay held back, under either name' or j::text ~ 'asked not to be' then st := st || 'shown: ' || j::text || ' '; end if;
        if public.agent_person_double_join(a, b, j->>'seen')->>'state' <> 'joined' then st := st || 'not joined '; end if; else perform pg_temp.rbj_same(b, a); end if;
      e := (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six3w' || s) || ' ' || (select count(*) from public.outreach_stops where contact_id = b and lifted_at is null); if e <> ('left_out, left_out ' || case when side = 'same, it stays' then 1 else 0 end) then st := st || side || ': ' || e || ' '; end if;
    end loop; out := out || 'marked and not swept yet, joined to one he had lifted: held under both names from the join itself, and said before it: ' || (st = '') || case when st = '' then '' else ' [' || replace(st, ';', ',') || ']' end || '; ';
    -- 6. a death taken off in People. Not when they are only put away, nor when the one who died was joined into another by "Same person". 13. a loose match. 4. a lawyer too
    insert into public.lawyers (name, source, first_seen, last_seen) values ('Rblex Rbsixlaw', 'nzls', td, td); a := pg_temp.rbj_marked('Rbida Rbsixt', 'deceased'); b := pg_temp.rbj_marked('Rbida Rbsixu', 'deceased'); c1 := pg_temp.rbj_marked('Rbida Rbsixv', 'deceased'); c2 := pg_temp.rbj_marked('Rbida Rbsixvwed', 'active');
    st := pg_temp.rbj_send('six6', '{Rbida Rbsixt,Rbida Rbsixu,Rbida Rbsixv,R Rbsixt,"Rbida Rbsixu, Rbuna Rbsixu and Rblex Rbsixlaw"}'); update public.crm_contacts set status = case when id = a then 'active' else 'archived' end where id in (a, b); perform pg_temp.rbj_same(c1, c2);
    select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six6' and r.walk = 4; ok := public.agent_outreach_row(ra)->'flags' @> '[{"code":"died","maybe":true}]'; select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six6' and r.walk = 1; ok := ok and not public.agent_outreach_row(ra)->'flags' @> '[{"maybe":true}]';
    st := st || ' | ' || (public.agent_outreach_sweep()->>'added'); st := st || (public.agent_outreach_sweep()->>'added') || ' ' || (select string_agg(concat_ws(' ', r.send, nullif(r.why, '')), ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six6'); ok := ok and public.agent_outreach_row(ra)->'events' @> '[{"kind":"decided","data":{"do":"lifted","died":true}}]';
    out := out || 'a death taken off in People: its letters go again, and it never reads as a request, one put away, or joined by "Same person", is still to check, and a loose match says so: ' || (ok and st = 'check died, check died, check died, check died, check died | 10 send, check died, check died, send, check died') || case when ok and st = 'check died, check died, check died, check died, check died | 10 send, check died, check died, send, check died' then '' else ' [' || ok || ' ' || st || ']' end || '; ';
    select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six6' and r.walk = 5; j := public.agent_outreach_decide(ra, '{"do":"send"}'); st := (j->>'send') || ' ' || (j->>'why'); j := public.agent_outreach_decide(ra, '{"do":"lawyer_off"}'); st := st || ', ' || (j->>'send') || ' ' || (j->>'names_on_letter');
    out := out || 'one of them has died and a lawyer is a trustee: both can be answered: ' || (st = 'check trustee, send Rbida Rbsixu and Rbuna Rbsixu') || case when st = 'check trustee, send Rbida Rbsixu and Rbuna Rbsixu' then '' else ' [' || st || ']' end || '; ';
    -- 5. never "asked" for somebody only marked
    a := pg_temp.rbj_marked('Rbned Rbsixw', 'do_not_contact'); perform pg_temp.rbj_send('six5', '{Rbned Rbsixw,Rbold Rbsixx}'); select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six5' and r.walk = 1; st := public.agent_outreach_mark(jsonb_build_object('row', ra, 'what', 'delivered', 'client_key', 'rbjsix-tick'))->'done'->0->>'why';
    begin perform public.agent_outreach_decide(ra, '{"do":"send"}'); exception when raise_exception then st := st || '|' || sqlerrm; end; begin perform public.agent_outreach_next(ra, '{"do":"contact"}'); exception when raise_exception then st := st || '|' || sqlerrm; end; select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six5' and r.walk = 2; begin perform public.agent_outreach_decide(ra, '{"do":"different"}'); exception when raise_exception then st := st || '|' || sqlerrm; end;
    out := out || 'somebody only marked in People is never said to have asked: ' || (st = 'They are marked do not contact in People, so this one is left out|They are marked do not contact in People. Lift that first|They are marked do not contact in People. Lift that first|Nobody named here is holding this one back') || case when st !~ 'asked' then '' else ' [' || st || ']' end || '; ';

    -- two goals, one made from a letter, each way round
    foreach side in array array['keep the letter''s', 'keep the other'] loop if not many and side = 'keep the letter''s' then continue; end if;   -- (both on the stand-in)
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); perform pg_temp.rbj_send('goal' || s, array['Rbjo' || s || ' Rbgoal' || s]); select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-goal' || s;
      perform public.agent_outreach_reply(jsonb_build_object('row', ra, 'how', 'called', 'said', 'offer', 'client_key', 'rbjgoal-' || s)); j := public.agent_outreach_next(ra, '{"do":"lead"}'); g1 := (j->>'lead_id')::uuid; a := (j->>'contact_id')::uuid;
      insert into public.leads (kind, place, property_id, contact_id, came_from) select 'seller', l.place, l.property_id, l.contact_id, 'Rb rang' from public.leads l where l.id = g1 returning id into g2;
      if side = 'keep the other' then keep := g2; go := g1; else keep := g1; go := g2; end if;
      j := public.agent_double_get('goal', keep, go); pl := case when (j->'a'->>'id')::uuid = keep then j->'a' else j->'b' end;
      if j->>'state' is distinct from 'ready' or (pl->'keep'->'moves' @> '["1 letter or flyer"]') is distinct from (side = 'keep the other') or (pl->'lines' @> '["1 letter or flyer"]') is distinct from (side <> 'keep the other') or public.double_strangers('goal', go) <> '' then goals := goals || side || ', shown: ' || j::text || ' '; end if;
      j2 := public.agent_goal_double_join(keep, go, j->>'seen'); j := public.agent_outreach_row(ra);
      if j2->>'state' is distinct from 'joined' or (j->>'lead_id')::uuid is distinct from keep or (j->'lead'->>'id')::uuid is distinct from keep or (j->>'contact_id')::uuid <> a or j->>'outcome' <> 'lead' or public.outreach_lead_now(go) <> keep then goals := goals || side || ', after: ' || j2::text || ' '; end if;
    end loop;
    out := out || 'two goals joined, one made from a letter, each way round: the letter is on the goal kept: ' || (goals = '') || case when goals <> '' then ' [' || replace(goals, ';', ',') || ']' else '' end || '; ';
    -- the catalogue: every key and every bare id column of the outreach tables that could name a person, a home or a goal is on the list
    out := out || 'no column of these tables names a person, a home or a goal without the joins knowing: ' || (not exists (select 1 from (values ('person'), ('home'), ('goal')) v(kd) join pg_attribute at1 on at1.attnum > 0 and not at1.attisdropped join pg_class c1 on c1.oid = at1.attrelid
      where c1.relnamespace = 'public'::regnamespace and c1.relname like 'outreach\_%' and c1.relkind = 'r' and at1.attname <> 'id' and at1.atttypid in ('uuid'::regtype, 'uuid[]'::regtype) and not exists (select 1 from public.double_known(v.kd) n1 where n1.col = c1.relname || '.' || at1.attname)
        and not exists (select 1 from pg_constraint k1 where k1.contype = 'f' and k1.conrelid = c1.oid and at1.attnum = any (k1.conkey) and k1.confrelid is distinct from public.double_table(v.kd)))) || '; ';
  end;
  -- @@end
  ms := extract(epoch from clock_timestamp() - t0) * 1000; out := out || 'with all of that, still inside 20 seconds: ' || (many or ms < 15000) || '; ';

  -- ── as each role ──
  set local role authenticated;
  select count(*) into n from public.outreach_rows; out := out || 'Tim, signed in, can read the rows: ' || (n > 20) || '; '; ok := true;
  foreach e in array tabs loop
    begin execute format('update public.%I set id = id where false', e); ok := false; exception when insufficient_privilege then null; end;
    begin execute format('delete from public.%I where false', e); ok := false; exception when insufficient_privilege then null; end;
    begin execute format('insert into public.%I default values', e); ok := false; exception when insufficient_privilege then null; end;
  end loop;
  out := out || 'and even he can''t write to a table directly: ' || ok || '; ';
  begin perform public.outreach_settle('{}'); ok := false; exception when insufficient_privilege then ok := true; end; out := out || 'nor call a helper: ' || ok || '; ';
  perform set_config('request.jwt.claims', stranger, true); n := 0; foreach e in array tabs loop execute format('select count(*) from public.%I', e) into m; n := n + m; end loop; out := out || 'a vendor signed in reads nothing: ' || (n = 0) || '; ';
  reset role; set local role anon; n := 0;
  foreach e in array tabs loop begin execute format('select 1 from public.%I', e); exception when insufficient_privilege then n := n + 1; end; end loop;
  begin perform public.agent_outreach(); exception when insufficient_privilege then n := n + 1; end; out := out || 'nobody signed in reaches nothing: ' || (n = 5) || '; ';
  reset role;

  n := (length(out) - length(replace(out, ': false', ''))) / length(': false');
  if out is null then out := 'A CHECK CAME BACK EMPTY'; n := 1; end if;
  raise exception 'ROLLBACK % %', case when n = 0 then 'all checks passed. ' else n || ' CHECKS FAILED. ' end, out;
end $t$;
