-- Rollback test for migration 065 (homes for sale now, look 11). Run with onboarding/tests/for-sale-homes-rollback.js, which puts the whole
-- migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept: no
-- column, no function, no row. Lower case reads as expected; CAPITALS mean something was wrong.
-- Written to run as the practice run on LIVE (whoever runs it there once Tim says so, not the builder) as well as on the local stand-in
-- chain to 064 (tests/appraisal-send-standin.sql says how the chain to 037 is built; then 039 to 049, tests/priorities-standin.sql, 050,
-- 051, tests/cron-standin.sql, 052 to 055, 062 and 064; local PostgreSQL only). It only reads what is already there (to show nothing
-- stored changes) and writes invented rows of its own inside the block (every address and name marked RB), all undone by the final raise.
-- It prints counts and true/false only: never an address, a name, a price or a figure from a real row.
do $t$
declare out text := ''; x text; j jsonb; e jsonb; n int; ok boolean; td date := (now() at time zone 'Pacific/Auckland')::date;
  pid uuid; aid uuid; aid3 uuid; aid4 uuid; sid uuid; sid2 uuid; nid uuid; nid2 uuid; cl uuid; cs uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; cx uuid; ch uuid; s1 uuid; s2 uuid; c9 uuid;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
  body text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  others_before text; views_before text; comps_before text; snaps_before text; sales_before text; trg_before text; pol_before text; guard_before text;
  build_grants text; nv_grants text; sent_before jsonb; nv_before text;
begin
  -- ── before 065: an appraisal sent with 064's sealing (look 10), holding a home on the market first and a sale second ──
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  insert into public.properties (address) values ('RB 9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB sent', 'RB 9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (aid, 1, 'listed', 'RB 8 Placeholder Place', 'Rbvale', 695000, td - 26, 'Enquiries over') returning id into cl;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on)
    values (aid, 2, 'sold', 'RB 12 Sample Street', 'Rbvale', 600000, td - 10) returning id into cs;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', body);
  sid := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select content into sent_before from public.appraisal_snapshots where id = sid;

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_snapshot_build', 'agent_appraisal_new_version');
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into views_before from public.appraisal_views q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into comps_before from public.appraisal_comps q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into snaps_before from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sales_before from public.market_sales q;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into build_grants from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'appraisal_snapshot_build';
  select md5(regexp_replace(prosrc, '\n[ \t]*--[^\n]*', '', 'g')) into nv_before from pg_proc where oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure;
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into nv_grants from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'agent_appraisal_new_version';

  $mig$__MIGRATION__$mig$;

  -- ── applying 065 changes nothing stored, no other function, trigger, policy or grant ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_views q;
  out := out || case when x = views_before then 'no appraisal changed; ' else 'AN APPRAISAL CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - 'days_on_market')::text, '|' order by q.id), '')) into x from public.appraisal_comps q;
  out := out || case when x = comps_before and not exists (select 1 from public.appraisal_comps where days_on_market is not null) then 'no comparable changed, every new column empty; ' else 'A COMPARABLE CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_snapshots q;
  out := out || case when x = snaps_before then 'no sealed copy changed; ' else 'A SEALED COPY CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.market_sales q;
  out := out || case when x = sales_before then 'no library sale changed; ' else 'A LIBRARY SALE CHANGED; ' end;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_snapshot_build', 'agent_appraisal_new_version');
  out := out || case when x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  out := out || case when x = trg_before then 'triggers unchanged; ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q;
  out := out || case when x = pol_before then 'policies unchanged; ' else 'A POLICY CHANGED; ' end;
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into x from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'appraisal_snapshot_build';
  out := out || case when x is not distinct from build_grants then 'sealing grants unchanged; ' else 'SEALING GRANTS CHANGED; ' end;
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into x from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'agent_appraisal_new_version';
  out := out || case when x is not distinct from nv_grants then 'updated-version grants unchanged; ' else 'UPDATED-VERSION GRANTS CHANGED; ' end;
  out := out || 'sealing still not callable by a signed-in user: ' || (not has_function_privilege('authenticated', 'public.appraisal_snapshot_build(uuid,jsonb)', 'execute')) || '; ';
  -- the only change to the updated version: days_on_market copied with the other columns (otherwise word for word as before: the text
  -- with the two additions taken out is the text that was there before the block; whole-line comments are set aside on both sides,
  -- as the .js leaves them out of the block)
  select md5(regexp_replace(replace(replace(p.prosrc, 'days_to_sell, days_on_market, bedrooms', 'days_to_sell, bedrooms'), 'c.days_to_sell, c.days_on_market, c.bedrooms', 'c.days_to_sell, c.bedrooms'), '\n[ \t]*--[^\n]*', '', 'g')) into x
    from pg_proc p where p.oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure;
  out := out || 'updated version otherwise as before: ' || (x = nv_before) || '; ';

  -- ── the column: integer, may be empty, 0 to 3650 ──
  select count(*) into n from information_schema.columns where table_schema = 'public' and table_name = 'appraisal_comps' and column_name = 'days_on_market' and data_type = 'integer' and is_nullable = 'YES';
  out := out || 'column added: ' || (n = 1) || '; ';

  -- ── the copy sent before 065: look 10, its order and figures as sealed, and it stays locked ──
  select content into j from public.appraisal_snapshots where id = sid;
  out := out || 'old copy as sealed: ' || (j = sent_before and (j->>'look')::int = 10 and j->'comps'->0->>'status' = 'listed' and not (j->'comps'->0 ? 'days_on_market')) || '; ';
  begin update public.appraisal_comps set days_on_market = 5 where id = cl; out := out || 'A SENT COMPARABLE CHANGED; ';
  exception when others then out := out || 'a sent comparable stays locked; '; end;

  -- ── an updated version: Tim types the days, sends it, and makes another; the days go with it ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_new_version(aid); nid := (j->>'appraisal_id')::uuid;
  update public.appraisal_comps set days_on_market = 40 where appraisal_id = nid and status = 'listed';
  update public.appraisal_views set prepared_on = td - 1 where id = nid;
  j := public.agent_appraisal_send(nid, array['rb-owner@example.com'], 'Your appraisal: RB', body); sid2 := (j->>'snapshot_id')::uuid;
  select content into j from public.appraisal_snapshots where id = sid2;
  out := out || 'sent from now: look 11: ' || ((j->>'look')::int = 11) || ', sold first: ' || (j->'comps'->0->>'status' = 'sold' and j->'comps'->1->>'status' = 'listed')
    || ', typed days sealed: ' || ((j->'comps'->1->>'days_on_market')::int = 40 and j->'comps'->1->>'days_at' = (td - 1)::text) || ', a sale has none: ' || (not (j->'comps'->0 ? 'days_on_market' or j->'comps'->0 ? 'days_at')) || '; ';
  j := public.agent_appraisal_new_version(nid); nid2 := (j->>'appraisal_id')::uuid;
  out := out || 'an updated version keeps the typed days: ' || exists (select 1 from public.appraisal_comps where appraisal_id = nid2 and status = 'listed' and days_on_market = 40) || '; ';
  perform set_config('request.jwt.claims', '', true);
  select id into c9 from public.appraisal_comps where appraisal_id = nid2 and status = 'listed';
  ok := true;
  begin update public.appraisal_comps set days_on_market = -1 where id = c9; ok := false; exception when check_violation then null; end;
  begin update public.appraisal_comps set days_on_market = 3651 where id = c9; ok := false; exception when check_violation then null; end;
  begin update public.appraisal_comps set days_on_market = 0 where id = c9; update public.appraisal_comps set days_on_market = 3650 where id = c9; update public.appraisal_comps set days_on_market = null where id = c9;
  exception when others then ok := false; end;
  out := out || 'days from 0 to 3650 or empty, nothing else: ' || ok || '; ';

  -- ── the sealing order and days, on a draft of the test's own (Tim's order mixes them; the appraisal is dated two days ago) ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB order', 'RB 9 Rbhome Street, Rbvale', 'Robin', 'draft', td - 2, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid3;
  select count(*) into n from public.market_sales;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, sold_on) values (aid3, 1, 'listed', 'RB 1 Auction Avenue', 'Rbvale', 700000, td - 30, 'Auction', td - 1) returning id into c1;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid3, 2, 'sold', 'RB 2 Sold Street', 'Rbvale', 610000, td - 40) returning id into s1;
  insert into public.appraisal_comps (appraisal_id, position, shown, status, address, suburb, price, listed_on) values (aid3, 3, false, 'listed', 'RB 3 Hidden Lane', 'Rbvale', 600000, td - 5) returning id into ch;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid3, 4, 'context', 'RB 4 Context Crescent', 'Rbvale', 500000, td - 90) returning id into cx;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, days_on_market) values (aid3, 5, 'listed', 'RB 5 Typed Terrace', 'Rbvale', 650000, td - 30, 'Asking price', 7) returning id into c2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid3, 6, 'sold', 'RB 6 Model Road', 'Rbvale', 620000, td - 20) returning id into s2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, method) values (aid3, 7, 'listed', 'RB 7 Unknown Way', 'Rbvale', 'Tender') returning id into c3;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (aid3, 8, 'listed', 'RB 8 Future Place', 'Rbvale', 640000, td + 5, 'Offers over') returning id into c4;
  -- a home for sale is never filed to the Sales library, even with a price, a suburb and a sale date (054's rule, unchanged)
  out := out || 'no home for sale filed to the library: ' || (not exists (select 1 from public.market_sales where address in ('RB 1 Auction Avenue', 'RB 5 Typed Terrace', 'RB 8 Future Place'))) || '; ';
  j := public.appraisal_snapshot_build(aid3, null)->'content';
  select string_agg(q->>'id', ',' order by i) into x from jsonb_array_elements(j->'comps') with ordinality as e(q, i);
  out := out || 'sealed in groups, each in Tim''s order, the hidden one left out: ' || (x = concat_ws(',', s1, cx, s2, c1, c2, c3, c4)) || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = c1::text;
  out := out || 'worked out from the date to the appraisal''s date: ' || ((e->>'days_on_market')::int = 28 and e->>'days_at' = (td - 2)::text) || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = c2::text;
  out := out || 'typed days win: ' || ((e->>'days_on_market')::int = 7 and e->>'days_at' = (td - 2)::text) || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = c3::text;
  out := out || 'neither known, neither sealed: ' || (not (e ? 'days_on_market' or e ? 'days_at')) || '; ';
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = c4::text;
  out := out || 'never negative: ' || ((e->>'days_on_market')::int = 0) || '; ';
  out := out || 'sales and context carry no days: ' || (not exists (select 1 from jsonb_array_elements(j->'comps') q where q->>'status' <> 'listed' and (q ? 'days_on_market' or q ? 'days_at'))) || '; ';
  out := out || 'the sealed key set is as before plus the two: ' || (not exists (select 1 from jsonb_array_elements(j->'comps') q, jsonb_object_keys(q) k where k not in ('id', 'position', 'status', 'address', 'suburb', 'price', 'sold_on', 'listed_on', 'method', 'days_to_sell',
    'days_on_market', 'days_at', 'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv', 'agency', 'sold_by_tim', 'ad_text', 'compare_text', 'compare_ticked', 'ring', 'distance_m', 'shown'))) || '; ';
  -- an appraisal with no date of its own counts to today in New Zealand
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB undated', 'RB 9 Rbhome Street, Rbvale', 'Robin', 'draft', '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid4;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, listed_on, method) values (aid4, 1, 'listed', 'RB 9 Undated Drive', 'Rbvale', td - 3, 'Auction');
  j := public.appraisal_snapshot_build(aid4, null)->'content';
  out := out || 'no appraisal date: counted to today in New Zealand: ' || (j->'prepared_on' = 'null'::jsonb and (j->'comps'->0->>'days_on_market')::int = 3 and j->'comps'->0->>'days_at' = td::text) || '; ';
  raise exception 'ROLLBACK %', out;
end $t$;
