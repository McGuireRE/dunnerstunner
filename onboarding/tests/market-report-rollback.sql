-- Rollback test for migration 140 (the Dunedin market report). Build it with onboarding/tests/market-report-rollback.js: the whole migration goes inside the
-- block, the checks run, and it raises at the end, so nothing is kept. Written to be the practice run on LIVE too, once Tim says so (whoever runs it
-- there, not the builder). It reads what is there and writes invented rows only (names Rbtest, emails at example.com, suburbs Rbvale), all undone.
-- It prints counts and true/false only, never a name, a figure or an address from a real row. CAPITALS mean something was wrong.
do $t$
declare bad int := 0; n int := 0; out text := ''; j jsonb; k jsonb; w record; c text; c2 text; ok boolean; v_x text; others text; rows0 int; t0 timestamptz; ms int; stamp text; lid uuid; em text := 'rbtest-' || substr(md5(random()::text), 1, 10) || '@example.com';
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated', 'aal', 'aal2')::text;
begin
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), '' order by p.oid)) into others from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  execute $mig$__MIGRATION__$mig$;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), '' order by p.oid)) into v_x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?market_report(_|$)' or p.proname = 'market_report_months' or p.proname = 'agent_market_report_months';
  n := n + 1; if v_x is distinct from others then bad := bad + 1; out := out || ' A FUNCTION THAT WAS THERE CHANGED;'; end if;

  -- nobody reaches a table, and a stranger runs nothing
  n := n + 1; if exists (select 1 from unnest(array['market_report', 'market_report_notes', 'market_report_cache']) t, unnest(array['anon', 'authenticated', 'service_role']) r where has_table_privilege(r, 'public.' || t, 'select, insert, update, delete'))
    then bad := bad + 1; out := out || ' A TABLE IS OPEN;'; end if;
  n := n + 1; if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_)?market_report(_|$)' and p.proname !~ '_months$' and has_function_privilege('anon', p.oid, 'execute')) then bad := bad + 1; out := out || ' ANON CAN RUN ONE;'; end if;
  n := n + 1; if has_function_privilege('authenticated', 'public.market_report_public_open(text, text)', 'execute') or has_function_privilege('authenticated', 'public.market_report_fresh()', 'execute') then bad := bad + 1; out := out || ' A SIGNED IN STRANGER CAN RUN THE DOOR;'; end if;
  perform set_config('request.jwt.claims', '{"email":"rb-nobody@example.com","role":"authenticated"}', true);
  foreach v_x in array array['select public.agent_market_report()', 'select public.agent_market_report_note(''open'', ''x'', '''')', 'select public.agent_market_report_show(''open'', '''')', 'select public.agent_market_report_link(''on'')'] loop
    n := n + 1; ok := false; begin execute v_x; exception when others then ok := sqlerrm = 'Not allowed'; end; if not ok then bad := bad + 1; out := out || ' NOT TIM, BUT LET IN;'; end if;
  end loop;

  -- the link: off to begin with, then on, then a new one that stops the old
  select code into c from public.market_report;
  n := n + 1; if (public.market_report_public_open(c, '203.0.113.9'))->>'reason' is distinct from 'closed' then bad := bad + 1; out := out || ' ON BEFORE TIM TURNED IT ON;'; end if;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_market_report_link('on');
  n := n + 1; if j->>'code' <> c or j->>'on' <> 'true' then bad := bad + 1; out := out || ' TURNING ON;'; end if;
  j := public.agent_market_report_link('new'); c2 := j->>'code';
  n := n + 1; if c2 = c or (public.market_report_public_open(c, '203.0.113.9'))->>'reason' is distinct from 'closed' or public.market_report_public_ok(c) or not public.market_report_public_ok(c2) then bad := bad + 1; out := out || ' THE OLD LINK STILL WORKS;'; end if;
  n := n + 1; ok := false; begin perform public.agent_market_report_link(null); exception when others then ok := true; end; if not ok then bad := bad + 1; out := out || ' NO ACTION TAKEN;'; end if;

  -- his words: saved as he types, shown only when he says, never over another screen's
  j := public.agent_market_report_note('open', 'Rb one', '');
  n := n + 1; if j->>'ok' <> 'true' or (public.market_report_public_open(c2, '203.0.113.9'))->'notes' <> '{}'::jsonb then bad := bad + 1; out := out || ' A DRAFT REACHED READERS;'; end if;
  j := public.agent_market_report_note('open', 'Rb two', '');
  n := n + 1; if j->>'reason' is distinct from 'changed' or j->>'draft' <> 'Rb one' then bad := bad + 1; out := out || ' WROTE OVER ANOTHER SCREEN;'; end if;
  n := n + 1; if (public.agent_market_report_show('open', 'Rb other'))->>'reason' is distinct from 'changed' then bad := bad + 1; out := out || ' SHOWED WORDS NOT ON HIS SCREEN;'; end if;
  perform public.agent_market_report_show('open', 'Rb one'); perform public.agent_market_report_note('open', 'Rb half typ', 'Rb one');
  n := n + 1; if (public.market_report_public_open(c2, '203.0.113.9'))->'notes' <> jsonb_build_object('open', jsonb_build_object('text', 'Rb one', 'on', (now() at time zone 'Pacific/Auckland')::date)) then bad := bad + 1; out := out || ' READERS SEE THE WRONG WORDS;'; end if;
  foreach v_x in array array['select public.agent_market_report_note(''nowhere'', ''x'', '''')', 'select public.agent_market_report_note(''year'', repeat(''x'', 4001), '''')'] loop
    n := n + 1; ok := false; begin execute v_x; exception when others then ok := true; end; if not ok then bad := bad + 1; out := out || ' TOOK A BAD NOTE;'; end if;
  end loop;

  -- the figures
  select * into w from public.market_report_window();
  n := n + 1; if w.from_on <> date_trunc('month', w.from_on)::date or (w.to_on + 1) <> (w.from_on + interval '13 months')::date or w.to_on >= (now() at time zone 'Pacific/Auckland')::date then bad := bad + 1; out := out || ' THE 13 MONTHS;'; end if;
  delete from public.market_report_cache where id = 1;
  rows0 := jsonb_array_length((public.market_report_fresh())->'rows');
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, floor_m2, land_m2, property_type, days_to_sell, source, source_ref)
  select 'Rbvale', d, 500001, '1 Rb Test Road, Rbvale', 3, 1, 100, 500, ty, 20, 'other', 'rbtest-' || gen_random_uuid() from (values (w.from_on, 'Residence'), (w.to_on, 'Townhouse'), (w.to_on, 'Unit'), (w.to_on, 'Apartment'), (w.from_on - 1, 'Residence'), (w.to_on + 1, 'Residence'), (w.to_on, 'Residential Section'), (w.to_on, 'Lifestyle Blocks')) v(d, ty);
  n := n + 1; if jsonb_array_length((public.market_report_fresh())->'rows') <> rows0 then bad := bad + 1; out := out || ' NOT KEPT FOR FIVE MINUTES;'; end if;
  update public.market_report_cache set built_at = now() - interval '6 minutes' where id = 1; t0 := clock_timestamp();
  j := public.market_report_fresh(); ms := extract(epoch from clock_timestamp() - t0) * 1000;
  n := n + 1; if jsonb_array_length(j->'rows') <> rows0 + 4 then bad := bad + 1; out := out || ' THE WRONG SALES: ' || (jsonb_array_length(j->'rows') - rows0) || ';'; end if;
  select string_agg(e->>7, '' order by e->>7) into v_x from jsonb_array_elements(j->'rows') e where e->>2 = 'Rbvale' and e->>1 = '500001';
  n := n + 1; if v_x is distinct from 'AHTU' then bad := bad + 1; out := out || ' THE KINDS: ' || coalesce(v_x, 'none') || ';'; end if;
  n := n + 1; if j::text ~* 'Rb Test Road' or exists (select 1 from jsonb_array_elements(j->'rows') e where jsonb_array_length(e) <> 9 or (e->>0)::int not between 0 and 400) then bad := bad + 1; out := out || ' AN ADDRESS OR AN ODD ROW;'; end if;
  n := n + 1; if jsonb_array_length(j->'months') not between 1 and 15 then bad := bad + 1; out := out || ' THE MONTHS;'; end if;
  k := public.market_report_public_open(c2, '203.0.113.9');
  n := n + 1; if k->>'ok' <> 'true' or k->'figures' <> j or k ? 'code' or k->'contact' ? 'about' or k->>'stamp' is null then bad := bad + 1; out := out || ' WHAT A READER IS GIVEN;'; end if;

  -- "Ask Tim to call me", as the door does it: the sales report's own sign-up, then its call
  stamp := public.report_stamp((extract(epoch from clock_timestamp() - interval '1 minute') * 1000)::bigint);
  j := public.report_public_signup(jsonb_build_object('first_name', 'Rbtest', 'last_name', 'Rbmarket', 'email', em, 'mobile', '029 9999 9911', 'mainly', 'selling', 'via', 'online', 'tag', 'market-report', 'stamp', stamp), '203.0.113.77', false, null);
  n := n + 1; if j->>'ok' <> 'true' or j->>'phone' is null then bad := bad + 1; out := out || ' THE SIGN-UP: ' || coalesce(j->>'reason', '') || ';'; end if;
  k := public.report_public_more(j->>'phone', '203.0.113.77', '{"call": "true"}'::jsonb);
  select lead_id into lid from public.report_signups where id = (j->>'id')::uuid;
  n := n + 1; if k->>'call_new' is distinct from 'true' or lid is null or not exists (select 1 from public.leads l where l.id = lid and l.came_from like '%(market-report)') or (select count(*) from public.crm_tasks t where t.lead_id = lid and t.done_at is null and t.due_at <= now()) <> 1
    then bad := bad + 1; out := out || ' THE CALL;'; end if;
  k := public.report_public_more(j->>'phone', '203.0.113.77', '{"call": "true"}'::jsonb);
  n := n + 1; if k->>'call_new' is not distinct from 'true' then bad := bad + 1; out := out || ' TOLD TIM TWICE;'; end if;

  -- part two of the dunnerstunner report: its own switch, and only for the readers the report itself opens for
  n := n + 1; if (public.market_report_public_part(j->>'phone', null, '203.0.113.11'))->>'reason' is distinct from 'closed' or (public.market_report_public_part(null, 'newsletter', '203.0.113.11'))->>'reason' is distinct from 'closed' then bad := bad + 1; out := out || ' PART TWO BEFORE HE TURNED IT ON;'; end if;
  k := public.agent_market_report_link('join'); n := n + 1; if k->>'in_report' <> 'true' or k->>'on' <> 'true' or not public.market_report_public_on() then bad := bad + 1; out := out || ' TURNING PART TWO ON;'; end if;
  n := n + 1; if (public.market_report_public_part(j->>'phone', null, '203.0.113.11'))->'figures' is null or (public.market_report_public_part('', 'newsletter', '203.0.113.11'))->>'ok' <> 'true' then bad := bad + 1; out := out || ' PART TWO SHUT TO A READER;'; end if;
  n := n + 1; if (public.market_report_public_part(repeat('a', 43), 'print', '203.0.113.11'))->>'ok' <> 'false' or (public.market_report_public_part(null, null, '203.0.113.11'))->>'ok' <> 'false' or (public.market_report_public_part('', '', '203.0.113.11'))->>'ok' <> 'false' then bad := bad + 1; out := out || ' PART TWO OPEN TO ANYONE;'; end if;
  update public.report_signups set instant_at = null, email = null, email_proven_at = null, way_in = 'texts_page' where id = (j->>'id')::uuid;
  n := n + 1; if (public.market_report_public_part(j->>'phone', null, '203.0.113.11'))->>'ok' <> 'false' then bad := bad + 1; out := out || ' PART TWO PAST THE EMAIL STEP;'; end if;
  perform public.agent_market_report_link('off'); n := n + 1; if (public.market_report_public_open(c2, '203.0.113.9'))->>'ok' <> 'false' or (public.market_report_public_part('', 'newsletter', '203.0.113.11'))->>'ok' <> 'true' then bad := bad + 1; out := out || ' THE TWO SWITCHES ARE TIED;'; end if;

  -- a busy network is slowed down
  for i in 1 .. 130 loop k := public.market_report_public_open('AAAAAAAAAAAAAA', '203.0.113.10'); end loop;
  n := n + 1; if k->>'reason' is distinct from 'busy_network' then bad := bad + 1; out := out || ' NO LIMIT;'; end if;
  raise exception 'ROLLBACK % of % passed, % wrong.% (figures made in % ms, % sales)', n - bad, n, bad, out, ms, rows0;
end $t$;
