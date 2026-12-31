-- Rollback test for migration 129 (the Sales library update looks back three months). tests/sales-look-back-rollback.js puts the migration and its undo inside
-- the block, so one statement applies them, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. It only counts
-- what is already there and prints nothing from a real row. Every row it adds is invented (an agent, update runs, sales in Rbvale and Rbhill and two readers
-- on 029 9999 numbers) and undone with the rest. No email, and nothing is texted: the database only hands texts to the door, which never sees these.
-- Written for a run in January or February 2027: from March, 129 no longer opens November again, and two checks in piece 2 would say so in capitals.
-- On live, keep away from 9:45 to 10:30am (the day's texts) and from each quarter hour (the replies are read then): five minutes past one is a good time.
-- The two functions' "today" is read from a setting inside the test, so every day of the month can be tried on any day.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n_ok int := 0; msg text; j jsonb; agent text; f0 text; g0 text; r0 text; k0 text; s0 text; x text; id1 uuid; d text; seeded boolean := false; n_shut int; td date := (now() at time zone 'Pacific/Auckland')::date; id2 uuid; t0 timestamptz;
  z constant text := $q$(now() at time zone 'Pacific/Auckland')$q$; zt constant text := $q$(current_setting('t129.now')::timestamp)$q$; sig regprocedure;
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from public.sales_runs where status = 'running') then raise exception 'STOPPED: an update is running just now. Try again once it has finished'; end if;
  insert into public.agents (email, name) values ('rb-look-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000f1', 'email', 'rb-look-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  -- an empty copy gets the runs live holds in kind: November closed off on 10 December by the first run, a second run after it, and one on 1 January
  if not exists (select 1 from public.sales_runs) then
    seeded := true;
    insert into public.sales_runs (trigger, status, started_at, finished_at, created_at, from_month, to_month, added, months, closed_month, closed_at) values
      ('hand', 'finished', '2026-12-10 17:38+13', '2026-12-10 17:47+13', '2026-12-10 17:38+13', '2026-11-01', '2026-12-01', 5, '[{"month":"2026-11","agrees":true,"library_count":5,"reinz_total":5,"left_out":0,"removed":0,"left_out_why":""}]', '2026-11-01', '2026-12-10 17:47+13'),
      ('saturday', 'finished', '2026-12-13 16:29+13', '2026-12-13 16:35+13', '2026-12-13 16:29+13', '2026-11-01', '2026-12-01', 0, '[{"month":"2026-11","agrees":true,"library_count":5,"reinz_total":5,"left_out":0,"removed":0,"left_out_why":""}]', null, null),
      ('saturday', 'finished', '2027-01-01 08:26+13', '2027-01-01 08:32+13', '2027-01-01 08:26+13', '2026-12-01', '2027-01-01', 0, '[{"month":"2026-12","agrees":true,"library_count":5,"reinz_total":5,"left_out":0,"removed":0,"left_out_why":""}]', null, null);
  end if;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into g0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('agent_sales_run_start', 'agent_sales_run_finish', 'report_texts_run');
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into r0 from public.sales_runs q;
  select md5(string_agg((to_jsonb(q) - 'closed_month' - 'closed_at')::text, '|' order by q.id)) into k0 from public.sales_runs q;
  select md5(concat_ws('#', (select count(*) || ':' || md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.market_sales q), (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.sale_corrections q),
    (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.sale_removals q), (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.property_notes q))) into s0;

  -- ═══ piece 1: on, then off again: everything as it was ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    if exists (select 1 from public.sales_runs where closed_month >= (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '3 months')::date) then bad := bad || 'A MONTH STILL RE-READ IS CALLED CLOSED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg((to_jsonb(q) - 'closed_month' - 'closed_at')::text, '|' order by q.id)) into x from public.sales_runs q;
    if x is distinct from k0 then bad := bad || 'A RUN CHANGED IN MORE THAN ITS CLOSED MONTH; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('agent_sales_run_start', 'agent_sales_run_finish', 'report_texts_run');
    if x is distinct from g0 then bad := bad || 'ANOTHER FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    if has_function_privilege('anon', 'public.agent_sales_run_start(text)', 'execute') or has_function_privilege('anon', 'public.agent_sales_run_finish(uuid,jsonb)', 'execute')
       or not has_function_privilege('authenticated', 'public.agent_sales_run_start(text)', 'execute') or not has_function_privilege('authenticated', 'public.agent_sales_run_finish(uuid,jsonb)', 'execute')
       or has_function_privilege('anon', 'public.report_texts_run()', 'execute') or has_function_privilege('authenticated', 'public.report_texts_run()', 'execute') or not has_function_privilege('service_role', 'public.report_texts_run()', 'execute') then bad := bad || 'WHO MAY RUN THEM CHANGED; '; else n_ok := n_ok + 1; end if;
    begin execute $mig$__MIGRATION__$mig$; bad := bad || 'IT WENT ON TWICE; '; exception when others then if sqlerrm like '%Nothing was changed%' then n_ok := n_ok + 1; else bad := bad || 'TWICE: ' || sqlerrm || '; '; end if; end;
    execute $und$__UNDO__$und$;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
    if x is distinct from f0 then bad := bad || 'THE UNDO LEFT A FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.sales_runs q;
    if x is distinct from r0 then bad := bad || 'THE UNDO LEFT THE RUN LOG CHANGED; '; else n_ok := n_ok + 1; end if;
    begin execute $und$__UNDO__$und$; bad := bad || 'IT CAME OFF TWICE; '; exception when others then if sqlerrm like '%Nothing was undone%' then n_ok := n_ok + 1; else bad := bad || 'OFF TWICE: ' || sqlerrm || '; '; end if; end;
    raise exception 'PIECE1';
  exception when others then if sqlerrm <> 'PIECE1' then bad := bad || 'PIECE 1 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 2: the months it re-reads and closes, day by day ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    foreach sig in array array['public.agent_sales_run_start(text)'::regprocedure, 'public.agent_sales_run_finish(uuid,jsonb)'::regprocedure] loop
      d := pg_get_functiondef(sig); if position(z in d) = 0 then raise exception 'no clock in %', sig; end if; execute replace(d, z, zt);
    end loop;
    perform set_config('request.jwt.claims', agent, true);
    create temp table t129 (n int, today text, first text, last text, shuts text) on commit drop;
    insert into t129 values
      (1, '2027-01-05 19:00', '2026-10-01', '2027-01-01', null),          -- before the 7th nothing closes
      (2, '2027-01-07 19:00', '2026-10-01', '2027-01-01', null),
      (3, '2027-01-08 00:30', '2026-10-01', '2027-01-01', '2026-10-01'),  -- the first after it closes October, not December
      (4, '2027-01-16 19:00', '2026-10-01', '2027-01-01', null),          -- once only
      (5, '2027-01-31 23:59', '2026-10-01', '2027-01-01', null),
      (6, '2027-02-01 00:01', '2026-11-01', '2027-02-01', null),          -- November is opened again by 129, and still open here
      (7, '2027-02-13 19:00', '2026-11-01', '2027-02-01', '2026-11-01'),  -- and closes in its turn
      (8, '2027-03-13 19:00', '2026-12-01', '2027-03-01', '2026-12-01'),
      (9, '2027-04-10 19:00', '2027-01-01', '2027-04-01', '2027-01-01'),
      (10, '2027-09-11 19:00', '2027-04-01', '2027-09-01', '2027-06-01'), -- nothing finished since April: it starts from April (095), so no month is missed
      (11, '2028-02-29 19:00', '2027-09-01', '2028-02-01', '2027-11-01');
    for j in select to_jsonb(q) from t129 q order by q.n loop
      perform set_config('t129.now', j->>'today', true);
      msg := (j->>'today') || ': ';
      select to_jsonb(q) into strict j from (select j->>'first' as first, j->>'last' as last, j->>'shuts' as shuts, public.agent_sales_run_start('hand') as run) q;
      id1 := (j->'run'->>'id')::uuid;
      if j->'run'->>'from_month' is distinct from j->>'first' or j->'run'->>'to_month' is distinct from j->>'last' then bad := bad || msg || 'RE-READS ' || (j->'run'->>'from_month') || ' TO ' || (j->'run'->>'to_month') || '; '; else n_ok := n_ok + 1; end if;
      begin perform public.agent_sales_run_finish(id1, jsonb_build_object('months', jsonb_build_array(jsonb_build_object('month', to_char((j->>'first')::date - 1, 'YYYY-MM'), 'reinz_total', 1)))); bad := bad || msg || 'A MONTH BEFORE IT WAS TAKEN; ';
      exception when others then if sqlerrm like '%isn''t one this update re-read' then n_ok := n_ok + 1; else bad := bad || msg || sqlerrm || '; '; end if; end;
      j := j || jsonb_build_object('fin', public.agent_sales_run_finish(id1, jsonb_build_object('added', 0, 'months', (select jsonb_agg(jsonb_build_object('month', to_char(m, 'YYYY-MM'), 'reinz_total', 0)) from generate_series((j->>'first')::date, (j->>'last')::date, interval '1 month') m))));
      if j->'fin'->>'closed_month' is distinct from j->>'shuts' then bad := bad || msg || 'CLOSED ' || coalesce(j->'fin'->>'closed_month', 'none') || ', not ' || coalesce(j->>'shuts', 'none') || '; '; else n_ok := n_ok + 1; end if;
      if jsonb_array_length(j->'fin'->'months') < 4 then bad := bad || msg || 'NOT ALL ITS MONTHS COUNTED; '; else n_ok := n_ok + 1; end if;
      -- one transaction, one now(): moved a day back each time, so the next is the newer
      update public.sales_runs set started_at = started_at - interval '1 day', finished_at = finished_at - interval '1 day', created_at = created_at - interval '1 day' where id = id1;
    end loop;
    -- a run that didn't read the month due leaves it open for the next one
    perform set_config('t129.now', '2028-03-11 19:00', true);
    j := public.agent_sales_run_start('hand'); j := public.agent_sales_run_finish((j->>'id')::uuid, '{"months":[{"month":"2028-03","reinz_total":0}]}');
    if j->>'closed_month' is not null then bad := bad || 'CLOSED A MONTH IT DIDN''T READ; '; else n_ok := n_ok + 1; end if;
    j := public.agent_sales_run_start('hand'); j := public.agent_sales_run_finish((j->>'id')::uuid, '{"months":[{"month":"2027-12","reinz_total":0}]}');
    if j->>'closed_month' is distinct from '2027-12-01' then bad := bad || 'THE NEXT RUN DIDN''T CLOSE IT; '; else n_ok := n_ok + 1; end if;
    -- the page's list: the closed months, newest first, November once and by its new closing
    j := public.agent_sales_runs()->'closed'; select count(*) into n_shut from jsonb_array_elements(j) e where e->>'month' = '2026-11';
    if n_shut <> 1 or (select e->>'reinz_total' from jsonb_array_elements(j) e where e->>'month' = '2026-11') <> '0' or j->0->>'month' <> '2027-12' then bad := bad || 'THE PAGE''S LIST OF CLOSED MONTHS IS WRONG; '; else n_ok := n_ok + 1; end if;
    perform set_config('request.jwt.claims', '{"email":"rb-look-stranger@example.com","sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","aal":"aal1"}', true);
    begin perform public.agent_sales_run_start('hand'); bad := bad || 'A STRANGER STARTED ONE; '; exception when others then if sqlerrm = 'Agent only' then n_ok := n_ok + 1; else bad := bad || 'STRANGER: ' || sqlerrm || '; '; end if; end;
    raise exception 'PIECE2';
  exception when others then if sqlerrm <> 'PIECE2' then bad := bad || 'PIECE 2 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 3: the morning's texts leave out a sale more than five weeks old when it was filed ═══
  begin
    execute $mig$__MIGRATION__$mig$;
    update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
    update public.report_texts set last_text_at = now() where kind = 'sold' and status = 'checked';   -- nobody real is looked at: as if today's text had gone
    -- times filed: an hour ago unless said; one is at half past midnight here yesterday, when the world clock still says the day before
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in) values
      ('Rbvale', '1 Rblate Street', td - 3, now() - interval '1 second', 500001, 'House', 'reinz', false, false),
      ('Rbvale', '2 Rblate Street', (((now() - interval '1 second') at time zone 'Pacific/Auckland')::date) - 35, now() - interval '1 second', 500002, 'House', 'reinz', false, false),   -- five weeks to the day
      ('Rbvale', '3 Rblate Street', (((now() - interval '1 second') at time zone 'Pacific/Auckland')::date) - 36, now() - interval '1 second', 500003, 'House', 'reinz', false, false),   -- a day over
      ('Rbvale', '4 Rblate Street', td - 100, now() - interval '1 second', 500004, 'House', 'reinz', false, false),
      ('Rbvale', '5 Rblate Street', td - 38, ((td - 3) + time '12:00') at time zone 'Pacific/Auckland', 500005, 'House', 'reinz', false, false),   -- 35 days old when filed, 38 today: held up, not lost
      ('Rbvale', '6 Rblate Street', td - 37, ((td - 1) + time '00:30') at time zone 'Pacific/Auckland', 500006, 'House', 'reinz', false, false),   -- 36 days here, 35 by the world clock
      ('Rbvale', '7 Rblate Street', td - 90, now() - interval '1 second', 500007, 'House', 'tim', true, true),   -- added by hand and ticked for the year's sales
      ('Rbvale', '8 Rblate Street', td - 5, now() - interval '1 second', 500008, 'House', 'reinz', false, false),   -- corrected below to 60 days: the date the text would give
      ('Rbhill', '9 Rblate Street', td - 80, now() - interval '1 second', 500009, 'House', 'reinz', false, false);
    insert into public.sale_corrections (prop_key, sale_id, sold_on, field, value, set_by) select m.addr_key, m.id, m.sold_on, 'sold_on', to_jsonb((td - 60)::text), 'rb-look-agent@example.com' from public.market_sales m where m.address = '8 Rblate Street' and m.suburb = 'Rbvale';
    insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash) values ('Rbtest', 'Rblate', 'rb-look-one@example.com', encode(sha256('rb-look-1'), 'hex'), 'online', repeat('b', 64)) returning id into id1;
    insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash) values ('Rbtest', 'Rbolder', 'rb-look-two@example.com', encode(sha256('rb-look-2'), 'hex'), 'online', repeat('b', 64)) returning id into id2;
    insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to, checked_at, proven_at) values
      (id1, 'sold', 'checked', '029 9999 9291', '+642999999291', 'Rbvale', array['Rbvale'], 'RB', now(), now() - interval '10 days', now() - interval '20 days', now()),
      (id2, 'sold', 'checked', '029 9999 9292', '+642999999292', 'Rbhill', array['Rbhill'], 'RB', now(), now() - interval '10 days', now() - interval '20 days', now());
    delete from public.report_cache where id = 1;
    t0 := clock_timestamp(); j := public.report_texts_run();
    select string_agg(split_part(m.address, ' ', 1), ',' order by m.address) into x from public.text_log g join public.market_sales m on m.id = any (g.sale_ids) where g.to_norm = '+642999999291' and g.purpose = 'report_sold';
    if x is distinct from '1,2,5' then bad := bad || 'TEXTED ABOUT ' || coalesce(x, 'none') || ', not 1,2,5; '; else n_ok := n_ok + 1; end if;
    select e->>'body' into x from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999291';
    if x is null or x not like '3 sales published in Rbvale: 1 Rblate Street, sold %' then bad := bad || 'THE TEXT READS ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.text_log g where g.to_norm = '+642999999292') or (select seen_to from public.report_texts where signup_id = id2) < t0 - interval '1 minute' then bad := bad || 'ONLY OLD SALES, AND A TEXT WENT OR THEY WAIT FOR THE NEXT DAY; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.text_log g where g.purpose = 'report_sold' and g.created_at >= now() and g.to_norm <> '+642999999291') then bad := bad || 'SOMEONE ELSE WAS TEXTED A SALE; '; else n_ok := n_ok + 1; end if;
    -- left out of the texts only: the report still has every one of them
    if (select count(*) from public.report_cache c, jsonb_array_elements(c.rows) e where e->>1 like '_ Rblate Street') <> 9 then bad := bad || 'THE REPORT LOST A SALE; '; else n_ok := n_ok + 1; end if;
    -- the next day, with that text gone and nothing new: the old ones don't come back
    update public.text_log set status = 'sent', sent_at = now() - interval '21 hours', created_at = now() - interval '21 hours' where to_norm = '+642999999291';
    update public.report_texts set seen_to = pending_to, pending_to = null, last_text_at = now() - interval '21 hours' where signup_id = id1;
    j := public.report_texts_run();
    if exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' in ('+642999999291', '+642999999292')) then bad := bad || 'AN OLD SALE CAME BACK THE NEXT DAY; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE3';
  exception when others then if sqlerrm <> 'PIECE3' then bad := bad || 'PIECE 3 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  select md5(concat_ws('#', (select count(*) || ':' || md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.market_sales q), (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.sale_corrections q),
    (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.sale_removals q), (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.property_notes q))) into x;
  if x is distinct from s0 then bad := bad || 'A SALE, CORRECTION, REMOVAL OR NOTE CHANGED; '; else n_ok := n_ok + 1; end if;
  raise exception 'ROLLBACK 129: % checks passed%. %', n_ok, case when seeded then ' (on invented runs)' else '' end, case when bad = '' then 'NONE failed' else 'FAILED: ' || bad end;
end $t$;
