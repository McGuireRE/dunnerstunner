-- Rollback test for migration 039 (everything that sold in the past year, and suburbs joined as one suburb). Run with
-- onboarding/tests/appraisal-suburb-year-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs
-- the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: lower case reads as expected; a
-- line in CAPITALS means something was wrong. Needs 033 to 038 and their stand-ins (tests/appraisal-send-standin.sql says how the
-- stand-in is built; then 037). Self-contained: it makes every row it needs (invented data only, every name and address marked RB).
-- The agent is the first row of public.agents, as in 032's to 038's tests.
do $t$
declare out text := ''; x text; x2 text; n int; j jsonb; ss jsonb; r record; pid uuid; aid uuid; aid2 uuid; aid3 uuid; gid uuid; sid uuid;
  def_before text; def_after text; send_before text; acl_before text; groups_before text; views_before text; sales_before text; others_before text;
  td date := (now() at time zone 'Pacific/Auckland')::date; fd date;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  body text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  -- the function's text with its "everything that sold" block and the new declarations taken out: what must be unchanged
  rest text;
begin
  fd := (td - interval '12 months')::date;
  insert into public.suburb_groups (name, suburbs) values ('RB existing never mix', array['Rbnever', 'Rbvale']) returning id into gid;
  select pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure) into def_before;
  select md5(pg_get_functiondef('public.agent_appraisal_send(uuid,text[],text,text,jsonb)'::regprocedure)) into send_before;
  select coalesce(proacl::text, '') || '|' || prosecdef::text || '|' || coalesce(array_to_string(proconfig, ','), '') || '|' || provolatile::text into acl_before from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname <> 'appraisal_snapshot_build' and p.prokind = 'f';
  select string_agg(to_jsonb(g)::text, '|' order by id) into groups_before from public.suburb_groups g;
  select string_agg(to_jsonb(v)::text, '|' order by id) into views_before from public.appraisal_views v;
  select string_agg(to_jsonb(s)::text, '|' order by id) into sales_before from public.market_sales s;

  $mig$__MIGRATION__$mig$;

  -- ── nothing already there changed ──
  select string_agg(to_jsonb(g)::text, '|' order by id) into x from public.suburb_groups g;
  if x is distinct from groups_before then out := out || 'AN EXISTING GROUP CHANGED; '; else out := out || 'groups unchanged (an existing one keeps its mode); '; end if;
  select string_agg(to_jsonb(v)::text, '|' order by id) into x from public.appraisal_views v;
  if x is distinct from views_before then out := out || 'AN EXISTING APPRAISAL CHANGED; '; else out := out || 'appraisals unchanged; '; end if;
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.market_sales s;
  if x is distinct from sales_before then out := out || 'MARKET SALES CHANGED; '; else out := out || 'market sales unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname <> 'appraisal_snapshot_build' and p.prokind = 'f'
     and p.proname not in ('ap_suburb_name', 'appraisal_suburb_sales', 'agent_appraisal_suburb_sales');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged (agent_appraisal_send included); '; end if;
  select md5(pg_get_functiondef('public.agent_appraisal_send(uuid,text[],text,text,jsonb)'::regprocedure)) into x;
  if x is distinct from send_before then out := out || 'AGENT_APPRAISAL_SEND CHANGED; '; end if;
  select coalesce(proacl::text, '') || '|' || prosecdef::text || '|' || coalesce(array_to_string(proconfig, ','), '') || '|' || provolatile::text into x from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  if x is distinct from acl_before then out := out || 'SNAPSHOT BUILD GRANTS OR SETTINGS CHANGED: ' || x || '; '; else out := out || 'snapshot build: same grants, security definer, search_path and volatility (' || x || '); '; end if;
  -- the function word for word as before, outside the "everything that sold" block and the one new declaration line
  select pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure) into def_after;
  x := def_before; x2 := def_after;
  x := left(x, position('  -- everything that sold in their suburb' in x) - 1) || substr(x, position('  -- Tim''s About and contact as the public saw it' in x));
  x2 := left(x2, position('  -- everything that sold in their suburb' in x2) - 1) || substr(x2, position('  -- Tim''s About and contact as the public saw it' in x2));
  if x = x2 and def_before <> def_after then out := out || 'snapshot build: only the "everything that sold" block changed (declarations included); '; else out := out || 'SNAPSHOT BUILD CHANGED OUTSIDE ITS BLOCK; '; end if;

  -- ── the new functions: who may call them, and how a name is matched ──
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), ''), ' ' order by p.proname) into x from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname in ('ap_suburb_name', 'appraisal_suburb_sales', 'agent_appraisal_suburb_sales');
  if x = 'agent_appraisal_suburb_sales={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true/search_path=public'
       || ' ap_suburb_name={postgres=X/postgres,service_role=X/postgres}/false/search_path=public'
       || ' appraisal_suburb_sales={postgres=X/postgres,service_role=X/postgres}/false/search_path=public'
  then out := out || 'new functions: Tim''s wrapper for authenticated (security definer), the other two for nobody; ';
  else out := out || 'NEW FUNCTION GRANTS WRONG: ' || coalesce(x, 'none') || '; '; end if;
  x := public.ap_suburb_name(E'\t Rb' || chr(160) || chr(160) || E'vale\n ' || chr(160));
  if x = 'Rb vale' and public.ap_suburb_name(null) = '' and public.ap_suburb_name(chr(160) || E'\t') = '' then out := out || 'names: tabs, line breaks and non-breaking spaces run together and trimmed; ';
  else out := out || 'NAME RULE WRONG: [' || coalesce(x, 'null') || ']; '; end if;

  -- ── the third mode ──
  select pg_get_constraintdef(oid) into x from pg_constraint where conrelid = 'public.suburb_groups'::regclass and conname = 'suburb_groups_mode_check';
  if x like '%never_mix%' and x like '%case_by_case%' and x like '%one_suburb%' then out := out || 'mode: never_mix, case_by_case or one_suburb; '; else out := out || 'MODE CHECK WRONG: ' || coalesce(x, 'none') || '; '; end if;
  begin insert into public.suburb_groups (name, suburbs, mode) values ('RB bad mode', array['Rbx'], 'rb_mode'); out := out || 'AN UNKNOWN MODE WAS ACCEPTED; ';
  exception when check_violation then out := out || 'an unknown mode: refused; '; end;
  select mode into x from public.suburb_groups where id = gid;
  if x = 'never_mix' then out := out || 'a new group without a mode is still never mix; '; else out := out || 'DEFAULT MODE WRONG: ' || coalesce(x, 'none') || '; '; end if;
  insert into public.suburb_groups (name, suburbs, mode) values ('RB one area', array['Rbhill', ' rbvale', E'Rbridge\t ' || chr(160)], 'one_suburb'), ('RB one area 2', array['RBHILL', 'Rbvale', 'Rbacre'], 'one_suburb'),
    ('RB other area', array['Rbother', 'Rbelse'], 'one_suburb');

  -- ── the sealed copy: the past year, the joined suburbs, newest first, the drawn fields only ──
  insert into public.properties (address) values ('RB 9 Year Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB year', 'RB 9 Year Street, Rbvale', 'Robin', 'draft', '{"v":1,"suburb":" Rbvale "}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB alone', 'RB 9 Year Street, Rbvale', 'Robin', 'draft', '{"v":1,"suburb":"Rbloner"}', '{}', '[]') returning id into aid2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB none', 'RB 9 Year Street, Rbvale', 'Robin', 'draft', '{"v":1}', '{}', '[]') returning id into aid3;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, property_type, source, source_ref) values
    ('Rbvale', td, 600000, 'RB-TODAY, Rbvale', 3, 1, 'RB-TYPE', 'reinz', 'RB-Y-1'),
    ('Rbhill', td - 3, 610000, 'RB-B, Rbhill', 3, 1, '', 'reinz', 'RB-Y-2'),
    (chr(160) || E'Rbhill\t', td - 3, 605000, 'RB-A, Rbhill', 3, 1, '', 'reinz', 'RB-Y-3'),
    (' rbridge ', td - 100, 620000, 'RB-RIDGE, Rbridge', 4, 2, '', 'other', 'RB-Y-4'),
    ('Rbacre', td - 200, 630000, 'RB-ACRE, Rbacre', 4, 2, '', 'reinz', 'RB-Y-5'),
    ('Rbvale', fd, 640000, 'RB-EDGE-IN, Rbvale', 3, 1, '', 'reinz', 'RB-Y-6'),
    ('Rbvale', fd - 1, 650000, 'RB-EDGE-OUT, Rbvale', 3, 1, '', 'reinz', 'RB-Y-7'),
    ('Rbhill', td + 1, 660000, 'RB-FUTURE, Rbhill', 3, 1, '', 'reinz', 'RB-Y-8'),
    ('Rbnever', td - 5, 670000, 'RB-NEVER-MIX, Rbnever', 3, 1, '', 'reinz', 'RB-Y-9'),
    ('Rbother', td - 5, 680000, 'RB-OTHER-GROUP, Rbother', 3, 1, '', 'reinz', 'RB-Y-10'),
    ('Rbloner', td - 30, 690000, 'RB-LONER, Rbloner', 3, 1, '', 'reinz', 'RB-Y-11');
  ss := public.appraisal_snapshot_build(aid, null)->'content'->'suburbSales';
  -- Tim's live page reads exactly the same value
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_suburb_sales(aid);
  execute 'reset role';
  if j = ss then out := out || 'Tim''s live read equals the sealed value; '; else out := out || 'LIVE READ DIFFERS FROM THE SEALED VALUE; '; end if;
  if ss->>'suburb' = 'Rbvale' and ss->'suburbs' = '["Rbvale","Rbacre","Rbhill","Rbridge"]'::jsonb and ss->>'area' = 'Rbvale, Rbacre, Rbhill and Rbridge'
     and ss->>'from' = to_char(fd, 'YYYY-MM-DD') and ss->>'to' = to_char(td, 'YYYY-MM-DD') and not ss ? 'month'
  then out := out || 'joined: its own suburb first, the rest alphabetical, once each, from ' || (ss->>'from') || ' to ' || (ss->>'to') || '; ';
  else out := out || 'JOINED OR WINDOW WRONG: ' || left(coalesce((ss - 'rows')::text, 'none'), 300) || '; '; end if;
  select string_agg(e->>'address', '|' order by i) into x from jsonb_array_elements(ss->'rows') with ordinality as q(e, i);
  if x = 'RB-TODAY, Rbvale|RB-A, Rbhill|RB-B, Rbhill|RB-RIDGE, Rbridge|RB-ACRE, Rbacre|RB-EDGE-IN, Rbvale'
  then out := out || 'the past year newest first (same day by address): today and 12 months ago in, a day older out, a future date out, never-mix and other groups out; ';
  else out := out || 'ROWS WRONG: ' || coalesce(x, 'none') || '; '; end if;
  if ss->'rows'->0 = jsonb_build_object('suburb', 'Rbvale', 'sold_on', td, 'price', 600000, 'address', 'RB-TODAY, Rbvale', 'bedrooms', 3, 'bathrooms', 1, 'source', 'reinz')
     and position('RB-TYPE' in ss::text) = 0 and position('source_ref' in ss::text) = 0 and position('property_type' in ss::text) = 0 and position('"id"' in ss::text) = 0
  then out := out || 'each sale''s drawn fields only; '; else out := out || 'A SALE HOLDS MORE THAN IT DRAWS: ' || left((ss->'rows'->0)::text, 200) || '; '; end if;
  ss := public.appraisal_snapshot_build(aid2, null)->'content'->'suburbSales';
  if ss->'suburbs' = '["Rbloner"]'::jsonb and ss->>'area' = 'Rbloner' and jsonb_array_length(ss->'rows') = 1 then out := out || 'a suburb in no group: itself alone; ';
  else out := out || 'LONE SUBURB WRONG: ' || left(coalesce(ss::text, 'none'), 200) || '; '; end if;
  j := public.appraisal_snapshot_build(aid3, null)->'content';
  if not j ? 'suburbSales' then out := out || 'no suburb set: no section; '; else out := out || 'A SECTION WITH NO SUBURB; '; end if;
  update public.appraisal_views set setup = jsonb_build_object('v', 1, 'suburb', chr(160) || E'\t ') where id = aid3;
  j := public.appraisal_snapshot_build(aid3, null)->'content';
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  ss := public.agent_appraisal_suburb_sales(aid3);
  execute 'reset role';
  if not j ? 'suburbSales' and ss is null then out := out || 'a suburb of only spaces: no section, and nothing for the live page; '; else out := out || 'A BLANK SUBURB DREW A SECTION; '; end if;
  -- the empty case: no sales in the window, rows []
  update public.appraisal_views set setup = '{"v":1,"suburb":"Rbempty"}' where id = aid2;
  ss := public.appraisal_snapshot_build(aid2, null)->'content'->'suburbSales';
  if ss->'rows' = '[]'::jsonb and ss->>'area' = 'Rbempty' then out := out || 'nothing held: rows empty; '; else out := out || 'EMPTY WRONG: ' || left(coalesce(ss::text, 'none'), 200) || '; '; end if;

  -- ── through Send, as Tim: the sealed copy holds the same ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'RB year', body);
  sid := (j->>'snapshot_id')::uuid;
  execute 'reset role';
  select content->'suburbSales' into ss from public.appraisal_snapshots where id = sid;
  if ss->>'area' = 'Rbvale, Rbacre, Rbhill and Rbridge' and jsonb_array_length(ss->'rows') = 6 then out := out || 'Send seals the past year and the joined suburbs; ';
  else out := out || 'SEND SEALED SOMETHING ELSE: ' || left(coalesce((ss - 'rows')::text, 'none'), 200) || '; '; end if;
  -- a vendor or anon still can't build a copy
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', '{"email":"rb-owner@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
  begin perform public.appraisal_snapshot_build(aid, null); out := out || 'A VENDOR CALLED THE SNAPSHOT BUILD; '; exception when insufficient_privilege then out := out || 'vendor: no snapshot build; '; end;
  begin perform public.agent_appraisal_suburb_sales(aid); out := out || 'A VENDOR READ THE SALES; '; exception when others then out := out || 'vendor: no sales read (' || sqlerrm || '); '; end;
  begin perform public.appraisal_suburb_sales('Rbvale'); out := out || 'A VENDOR CALLED THE SALES FUNCTION; '; exception when insufficient_privilege then out := out || 'vendor: no sales function; '; end;
  execute 'reset role';
  execute 'set local role anon';
  begin perform public.appraisal_snapshot_build(aid, null); out := out || 'ANON CALLED THE SNAPSHOT BUILD; '; exception when insufficient_privilege then out := out || 'anon: no snapshot build; '; end;
  begin perform public.agent_appraisal_suburb_sales(aid); out := out || 'ANON READ THE SALES; '; exception when insufficient_privilege then out := out || 'anon: no sales read; '; end;
  execute 'reset role';

  raise exception 'ROLLBACK %', out;
end $t$;
