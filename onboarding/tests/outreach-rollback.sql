-- Rollback test for the outreach migration (Prospecting; tests/outreach-rollback.js puts the migration inside the block). One statement
-- applies it, runs the checks and then raises, which undoes it all: nothing is kept. Each check ends "true"; "false" means something was
-- wrong; the first line counts them. Everything in it is invented (people and streets named Rb..., emails at example.com, phones
-- 021 000 9xxx). It reads the agents table (who may sign in) for one email. It prints true or false only. On live it waits at most 3
-- seconds for any lock, then stops with everything as it was. The directory (lawyers and agents) must be there already.
do $t$
declare out text := ''; j jsonb; j2 jsonb; b jsonb; ok boolean; n integer; m integer; e text; t0 timestamptz; ms integer; fast text;
  td date := (now() at time zone 'Pacific/Auckland')::date; ba uuid; bb uuid; bc uuid; bd uuid; r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r6 uuid; r7 uuid; r8 uuid; x uuid; y uuid; c1 uuid; c2 uuid; l1 uuid; s1 uuid; p1 uuid; ag uuid; ag2 uuid;
  tabs text[] := array['outreach_batches', 'outreach_rows', 'outreach_events', 'outreach_stops'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  others_before text; others_after text; rels_before text; rels_after text; made_before text; made_after text;
begin
  perform set_config('lock_timeout', '3s', true);
  if to_regclass('public.licensees') is null or to_regclass('public.lawyers') is null then raise exception 'STOPPED: the lawyers and agents tables are not here yet, so nothing was run'; end if;
  if to_regclass('public.outreach_rows') is not null then raise exception 'STOPPED: outreach is here already, so nothing was run'; end if;
  t0 := clock_timestamp();
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S')), '')
    || coalesce((select string_agg(to_jsonb(y1)::text, ',' order by y1.schemaname, y1.tablename, y1.policyname) from pg_policies y1), '')
    || coalesce((select string_agg(pg_get_constraintdef(k.oid), ',' order by k.oid) from pg_constraint k where k.connamespace = 'public'::regnamespace), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal), '')) into rels_before;

  $mig$__MIGRATION__$mig$;

  -- ── additive, and who may do what ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?outreach(_|$)';
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S') and c.relname !~ '^outreach_'), '')
    || coalesce((select string_agg(to_jsonb(y1)::text, ',' order by y1.schemaname, y1.tablename, y1.policyname) from pg_policies y1 where not (y1.schemaname = 'public' and y1.tablename = any (tabs))), '')
    || coalesce((select string_agg(pg_get_constraintdef(k.oid), ',' order by k.oid) from pg_constraint k where k.connamespace = 'public'::regnamespace and k.conrelid::regclass::text !~ 'outreach_'), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal and t.tgrelid::regclass::text !~ 'outreach_'), '')) into rels_after;
  out := out || 'no other function, table, constraint, policy, trigger or grant changed: ' || (others_before = others_after and rels_before = rels_after) || '; ';
  select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert, update, delete, truncate, references, trigger')
      and not has_table_privilege('anon', c.oid, 'select, insert, update, delete, truncate, references, trigger') and not has_table_privilege('service_role', c.oid, 'select, insert, update, delete, truncate')
      and (select count(*) = 1 and bool_and(y1.cmd = 'SELECT' and y1.qual ~ 'is_agent') from pg_policies y1 where y1.schemaname = 'public' and y1.tablename = c.relname)) and count(*) = 4
    into ok from pg_class c where c.relnamespace = 'public'::regnamespace and c.relname = any (tabs);
  out := out || 'the four tables have row security, one read policy for Tim, and nobody writes to them directly: ' || ok || '; ';
  select count(*) = 10 and bool_and(p.prosecdef and p.proconfig = array['search_path=public'] and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')
      and p.prosrc ~ '^[^;]*(;[^;]*)*?begin\s+if not public\.is_agent\(\) then raise') into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^agent_outreach';
  out := out || 'Tim''s ten functions: security definer, is_agent checked first, closed to anon: ' || ok || '; ';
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
    out := out || case when e = '' then 'nobody signed in' else 'someone who isn''t Tim' end || ' is refused by all ten: ' || (n = 10) || '; ';
  end loop;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_outreach();
  out := out || 'empty at first: ' || (j->'batches' = '[]' and j->'next' = '[]' and public.agent_outreach_results()->'batches' = '[]') || '; ';

  -- ── names on a title ──
  out := out || 'names: two sharing a surname, a list, and trustees each apart: ' || (public.outreach_people('"Rba and Rbb Rbexample"') = array['Rba Rbexample', 'Rbb Rbexample'] and public.outreach_people('"Mr Rba & Mrs Rbb Rbexample"') = array['Rba Rbexample', 'Rbb Rbexample']
    and public.outreach_people('"Rba Rbone, Rbb Rbtwo and Rbc Rbthree as trustees of the Rb Trust"') = array['Rba Rbone', 'Rbb Rbtwo', 'Rbc Rbthree'] and public.outreach_people('["Rba Rbone", "Rbb Rbtwo"]') = array['Rba Rbone', 'Rbb Rbtwo']) || '; ';
  out := out || 'a company stays whole: ' || (public.outreach_people('"Rbsmith and Sons Limited"') = array['Rbsmith and Sons Limited'] and public.outreach_people('"Rba Rbone and Rbsample Trustees Limited"') = array['Rba Rbone', 'Rbsample Trustees Limited'] and public.outreach_people('null') = '{}') || '; ';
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
  out := out || 'a flyer with no name is left out at the address that asked: ' || ((j->>'left_out')::int = 1) || '; ';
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
