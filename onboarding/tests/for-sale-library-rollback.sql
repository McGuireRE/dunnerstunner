-- Rollback test for migration 067 (the For-sale list). Run with onboarding/tests/for-sale-library-rollback.js, which puts the whole
-- migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept: no
-- table, column, trigger, function or row. Lower case reads as expected; CAPITALS mean something was wrong.
-- Written to run as the practice run on LIVE (whoever runs it there once Tim says so, not the builder) as well as on the local stand-in
-- chain to 066 (tests/for-sale-homes-rollback.sql says how the chain to 064 is built; then 065 and 066; local PostgreSQL only). It only
-- reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the block (every street and
-- name marked Rb, suburbs Rbvale, Rbjoin and Rbfar), all undone by the final raise. Its one send only writes rows: no email is sent.
-- It prints counts and true/false only: never an address, a name, a price or a figure from a real row.
do $t$
declare out text := ''; x text; j jsonb; e jsonb; n int; ok boolean; td date := (now() at time zone 'Pacific/Auckland')::date;
  pid uuid; d1 uuid; d2 uuid; d3 uuid; d4 uuid; nid uuid; k1 uuid; k1s uuid; k1c uuid; k1o uuid; k2 uuid; k4 uuid; c3 uuid; f1 uuid; f4 uuid; fo uuid; fold uuid; foff uuid; fw uuid; s1 uuid; s2 uuid;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
  body text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  setup jsonb := '{"v":1,"suburb":"Rbvale"}';
  others_before text; views_before text; comps_before text; snaps_before text; sales_before text; media_before text; trg_before text; pol_before text; grants_before text; guard_before text;
  nv_grants text; nv_before text; build_before text; sent_before jsonb; sid0 uuid; aid0 uuid;
  -- the review's fixes (17 December 2026)
  d5 uuid; d6 uuid; r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r6 uuid; r7 uuid; r8 uuid; r9 uuid; c5 uuid; c6 uuid; c7 uuid; c8 uuid; c9 uuid; ca uuid;
  sa uuid; sb uuid; sc uuid; sd uuid; se uuid; sf uuid; tracked boolean;
  -- the third review's fixes
  t1 uuid; t2 uuid; t3 uuid; t4 uuid; t5 uuid; t6 uuid; t7 uuid; t8 uuid; t9 uuid; sg uuid; sh uuid; si uuid; sj uuid; sk uuid; sl uuid;
  -- typed addresses loaded by Claude (agent_for_sale_request, agent_for_sale_waiting, agent_for_sale_fill)
  e1 uuid; e2 uuid; e3 uuid; u14 uuid; u16 uuid; u17 uuid; u18 uuid; u19 uuid; u20 uuid; sm uuid; w jsonb;
  -- the fifth review's fixes
  e4 uuid; e5 uuid; v1 uuid; v2 uuid; v3 uuid; v4 uuid; v5 uuid;
  -- the sixth review's fixes
  y1 uuid; y2 uuid; y3 uuid; y4 uuid;
begin
  -- ── before 067: an appraisal sent with 066's sealing (look 12), holding a home for sale and a sale ──
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB sent', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup,
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid0;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid0, 1, 'sold', '12 Rbsample Street', 'Rbvale', 600000, td - 10);
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (aid0, 2, 'listed', '8 Rbplace Place', 'Rbvale', 695000, td - 26, 'Enquiries over');
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid0, array['rb-owner@example.com'], 'Your appraisal: RB', body); sid0 := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select content into sent_before from public.appraisal_snapshots where id = sid0;

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname <> 'agent_appraisal_new_version';
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into views_before from public.appraisal_views q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into comps_before from public.appraisal_comps q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into snaps_before from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sales_before from public.market_sales q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into media_before from public.appraisal_media q;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(q.grantee || ':' || q.table_schema || '.' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_schema, q.table_name, q.privilege_type), '')) into grants_before
    from information_schema.role_table_grants q where q.table_schema in ('public', 'storage');
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into nv_grants from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'agent_appraisal_new_version';
  select md5(regexp_replace(prosrc, '\n[ \t]*--[^\n]*', '', 'g')) into nv_before from pg_proc where oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure;
  select md5(prosrc) into build_before from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;

  $mig$__MIGRATION__$mig$;

  -- ── applying 067 changes nothing stored, and no other function, trigger, policy or grant ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_views q;
  out := out || case when x = views_before then 'no appraisal changed; ' else 'AN APPRAISAL CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - 'for_sale_id' - 'sold_seen_at')::text, '|' order by q.id), '')) into x from public.appraisal_comps q;
  out := out || case when x = comps_before and not exists (select 1 from public.appraisal_comps where for_sale_id is not null or sold_seen_at is not null)
    then 'no comparable changed (figures and all), both new columns empty; ' else 'A COMPARABLE CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_snapshots q;
  out := out || case when x = snaps_before then 'no sealed copy changed; ' else 'A SEALED COPY CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.market_sales q;
  out := out || case when x = sales_before then 'no sale changed; ' else 'A SALE CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_media q;
  out := out || case when x = media_before then 'no photo record changed; ' else 'A PHOTO RECORD CHANGED; ' end;
  out := out || 'the list starts empty: ' || (not exists (select 1 from public.for_sale_homes)) || '; ';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('agent_appraisal_new_version', 'for_sale_src', 'for_sale_photos', 'for_sale_sales', 'for_sale_sale_fits', 'for_sale_sold_match', 'for_sale_json', 'for_sale_rows_json',
       'for_sale_homes_rules', 'appraisal_comp_for_sale', 'appraisal_media_for_sale', 'for_sale_sales_recheck', 'market_sales_for_sale', 'sale_corrections_for_sale', 'for_sale_homes_released',
       'agent_for_sale_list', 'agent_for_sale_near', 'agent_comp_from_for_sale', 'agent_for_sale_save', 'agent_for_sale_offer', 'agent_for_sale_needs', 'agent_comp_for_sale_swap', 'agent_comp_sold_seen',
       'agent_for_sale_request', 'agent_for_sale_waiting', 'agent_for_sale_fill', 'agent_for_sale_remove');
  out := out || case when x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  select md5(prosrc) into x from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  out := out || 'sealing (appraisal_snapshot_build) byte for byte as before: ' || (x = build_before) || '; ';
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger
   where not tgisinternal and tgname not in ('appraisal_comps_b_forsale', 'appraisal_media_for_sale', 'market_sales_for_sale', 'for_sale_homes_touch', 'for_sale_homes_rules', 'sale_corrections_for_sale', 'for_sale_homes_released');
  out := out || case when x = trg_before then 'every existing trigger unchanged; ' else 'A TRIGGER CHANGED; ' end;
  select string_agg(tgname, ',' order by tgname) into x from pg_trigger where tgrelid = 'public.appraisal_comps'::regclass and not tgisinternal;
  out := out || 'the comparables'' triggers fire library, for-sale, guard, touch: ' || (x = 'appraisal_comps_a_library,appraisal_comps_b_forsale,appraisal_comps_guard,appraisal_comps_touch') || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename <> 'for_sale_homes';
  out := out || case when x = pol_before then 'policies on existing tables unchanged; ' else 'A POLICY CHANGED; ' end;
  select md5(coalesce(string_agg(q.grantee || ':' || q.table_schema || '.' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_schema, q.table_name, q.privilege_type), '')) into x
    from information_schema.role_table_grants q where q.table_schema in ('public', 'storage') and q.table_name <> 'for_sale_homes';
  out := out || case when x = grants_before then 'grants on existing tables unchanged; ' else 'A TABLE GRANT CHANGED; ' end;
  select string_agg(r.grantee || ':' || r.privilege_type, ',' order by r.grantee) into x from information_schema.routine_privileges r where r.routine_schema = 'public' and r.routine_name = 'agent_appraisal_new_version';
  out := out || case when x is not distinct from nv_grants then 'updated-version grants unchanged; ' else 'UPDATED-VERSION GRANTS CHANGED; ' end;
  select md5(regexp_replace(replace(replace(p.prosrc, 'compare_held, for_sale_id, sold_seen_at, private_note', 'compare_held, private_note'),
      'c.compare_held, c.for_sale_id, c.sold_seen_at, c.private_note', 'c.compare_held, c.private_note'), '\n[ \t]*--[^\n]*', '', 'g')) into x
    from pg_proc p where p.oid = 'public.agent_appraisal_new_version(uuid)'::regprocedure;
  out := out || 'updated version otherwise as before: ' || (x = nv_before) || '; ';

  -- ── the table: Tim reads, nobody writes directly, anon nothing; one open row per address ──
  out := out || 'RLS on: ' || (select relrowsecurity from pg_class where oid = 'public.for_sale_homes'::regclass) || '; ';
  out := out || 'signed-in users may only read: ' || (has_table_privilege('authenticated', 'public.for_sale_homes', 'select') and not has_table_privilege('authenticated', 'public.for_sale_homes', 'insert')
    and not has_table_privilege('authenticated', 'public.for_sale_homes', 'update') and not has_table_privilege('authenticated', 'public.for_sale_homes', 'delete')) || '; ';
  out := out || 'anon nothing: ' || (not has_table_privilege('anon', 'public.for_sale_homes', 'select') and not has_table_privilege('anon', 'public.for_sale_homes', 'insert')) || '; ';
  select string_agg(policyname || ':' || cmd || ':' || qual, ',') into x from pg_policies where tablename = 'for_sale_homes';
  out := out || 'one policy, read for Tim: ' || (x = 'for_sale_homes_agent_read:SELECT:is_agent()') || '; ';
  out := out || 'Tim''s functions: signed in yes, anon and public no: ' || (select bool_and(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')
      and not has_function_privilege('public', f, 'execute')) from unnest(array['public.agent_for_sale_list(jsonb)', 'public.agent_for_sale_near(uuid)', 'public.agent_comp_from_for_sale(uuid,uuid[])',
      'public.agent_for_sale_save(uuid,jsonb)', 'public.agent_for_sale_offer(uuid,jsonb)', 'public.agent_for_sale_needs()', 'public.agent_comp_for_sale_swap(uuid)', 'public.agent_comp_sold_seen(uuid)',
      'public.agent_for_sale_request(uuid,text[])', 'public.agent_for_sale_waiting()', 'public.agent_for_sale_fill(uuid,jsonb,text)', 'public.agent_for_sale_remove(uuid,uuid)']) f) || '; ';
  out := out || 'internals callable by nobody: ' || (select bool_and(not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'))
    from unnest(array['public.for_sale_src(text)', 'public.for_sale_photos(uuid)', 'public.for_sale_sales(uuid[])', 'public.for_sale_sale_fits(public.for_sale_homes,uuid,text,text,date)',
      'public.for_sale_sold_match(public.for_sale_homes,uuid)', 'public.for_sale_json(public.for_sale_homes,jsonb)', 'public.for_sale_rows_json(uuid[])', 'public.for_sale_homes_rules()',
      'public.appraisal_comp_for_sale()', 'public.appraisal_media_for_sale()', 'public.for_sale_sales_recheck(uuid[])', 'public.market_sales_for_sale()', 'public.sale_corrections_for_sale()', 'public.for_sale_homes_released()']) f) || '; ';
  out := out || 'the sold triggers never write market_sales or Tim''s corrections: ' || (select bool_and(prosrc !~* '(update|insert\s+into|delete\s+from)\s+public\.(market_sales|sale_corrections)') from pg_proc
    where proname in ('market_sales_for_sale', 'for_sale_sales_recheck', 'sale_corrections_for_sale', 'for_sale_sales', 'for_sale_sold_match', 'for_sale_homes_rules', 'for_sale_homes_released')) || '; ';
  ok := true; begin perform public.agent_for_sale_list('{}'); ok := false; exception when others then ok := sqlerrm = 'Agent only'; end;
  out := out || 'not Tim: refused: ' || ok || '; ';

  -- ── filing: a home for sale added to a draft joins the list; the same home on another draft is the same row ──
  insert into public.suburb_groups (name, suburbs, mode) values ('RB joined', array['Rbvale', 'Rbjoin'], 'one_suburb');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB d1', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{}', '[]') returning id into d1;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB d2', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{}', '[]') returning id into d2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB d3', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{}', '[]') returning id into d3;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB d4', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}',
     '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into d4;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, source, compare_text, compare_ticked)
    values (d1, 1, 'listed', '8 Rbtest Lane', 'Rbvale', 700000, td - 20, 'Asking price', 'tim', 'Buyers will weigh this home against yours. RB words.', true) returning id, for_sale_id into k1, f1;
  out := out || 'a home for sale added: filed and linked: ' || (f1 is not null and exists (select 1 from public.for_sale_homes where id = f1 and status = 'for_sale' and source = 'tim' and price = 700000
    and listed_on = td - 20 and method = 'Asking price' and addr_key is not null and offered_for is null)) || '; ';
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (d1, 2, 'sold', '2 Rbsold Street', 'Rbvale', 610000, td - 40) returning id into k1s;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (d1, 3, 'context', '3 Rbcontext Road', 'Rbvale', 500000, td - 90) returning id into k1c;
  out := out || 'sold and context comparables untouched: ' || (not exists (select 1 from public.for_sale_homes where address in ('2 Rbsold Street', '3 Rbcontext Road'))
    and (select bool_and(for_sale_id is null) from public.appraisal_comps where id in (k1s, k1c))) || '; ';
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, source)
    values (d2, 1, 'listed', '8  rbtest lane', 'Rbvale', 705000, td - 20, 'relab') returning id into k2;
  out := out || 'the same home on a second draft: the same row, its figures kept: ' || ((select for_sale_id from public.appraisal_comps where id = k2) = f1
    and (select count(*) from public.for_sale_homes where address ilike '%rbtest%') = 1 and (select price from public.for_sale_homes where id = f1) = 700000) || '; ';
  -- Tim changes a linked home's price on a draft: the list keeps his correction
  update public.appraisal_comps set price = 699000 where id = k2;
  out := out || 'his changed price kept on the list as his correction: ' || exists (select 1 from public.for_sale_homes where id = f1 and price = 699000 and field_sources->'price'->>'corrected' = 'true') || '; ';
  ok := true; begin insert into public.for_sale_homes (address, suburb, status) values ('8 Rbtest Lane', 'Rbvale', 'for_sale'); ok := false; exception when unique_violation then null; end;
  out := out || 'one open row per address: ' || ok || '; ';
  -- a second home for sale, listed over 12 months ago, with two photos
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d1, 4, 'listed', '9 Rbold Road', 'Rbvale', 560000, td - 400, 'Asking price') returning id, for_sale_id into k1o, fold;
  insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', 'appraisals/' || d1 || '/comps/' || k1 || '/rb-a.jpg', '{"mimetype":"image/jpeg","size":2048}'),
    ('appraisal-media', 'appraisals/' || d1 || '/comps/' || k1 || '/rb-b.jpg', '{"mimetype":"image/jpeg","size":2048}'),
    ('appraisal-media', 'appraisals/' || d1 || '/comps/' || k1o || '/rb-c.jpg', '{"mimetype":"image/jpeg","size":2048}'),
    ('appraisal-media', 'appraisals/' || d1 || '/comps/' || k1o || '/rb-d.jpg', '{"mimetype":"image/jpeg","size":2048}');
  insert into public.appraisal_media (appraisal_id, comp_id, path, position, cover) values (d1, k1, 'appraisals/' || d1 || '/comps/' || k1 || '/rb-a.jpg', 1, true),
    (d1, k1, 'appraisals/' || d1 || '/comps/' || k1 || '/rb-b.jpg', 2, false), (d1, k1o, 'appraisals/' || d1 || '/comps/' || k1o || '/rb-c.jpg', 1, true),
    (d1, k1o, 'appraisals/' || d1 || '/comps/' || k1o || '/rb-d.jpg', 2, false);
  out := out || 'photos recorded on the list by path (no copy): ' || ((select jsonb_array_length(photos) from public.for_sale_homes where id = f1) = 2
    and (select photos->>0 from public.for_sale_homes where id = f1) = 'appraisals/' || d1 || '/comps/' || k1 || '/rb-a.jpg') || '; ';
  -- an open row in a suburb far away, and one withdrawn
  insert into public.for_sale_homes (address, suburb, status, listed_on, price, method) values ('40 Rbfar Street', 'Rbfar', 'for_sale', td - 90, 800000, 'Asking price') returning id into fo;
  insert into public.for_sale_homes (address, suburb, status) values ('41 Rbgone Street', 'Rbvale', 'withdrawn') returning id into fw;

  -- ── a Relab pack offered for d3: listed homes only; a known home's own fields updated, never Tim's correction ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_for_sale_offer(d3, jsonb_build_object('format', 'mre.comps/1', 'source', 'relab', 'comps', jsonb_build_array(
    jsonb_build_object('address', '8 Rbtest Lane', 'suburb', 'Rbvale', 'status', 'listed', 'price', 720000, 'bedrooms', 4),
    jsonb_build_object('address', '30 Rboffer Road', 'suburb', 'Rbjoin', 'status', 'listed', 'price', 650000, 'listed_on', (td - 5)::text, 'listing_id', 'RBL-1', 'method', 'Asking price'),
    jsonb_build_object('address', '5 Rbsale Street', 'suburb', 'Rbvale', 'status', 'sold', 'price', 1000, 'sold_on', (td - 3)::text),
    jsonb_build_object('address', '41 Rbgone Street', 'suburb', 'Rbvale', 'status', 'listed', 'price', 500000))));
  out := out || 'pack: two added (a withdrawn home listed again is a new listing), one known, one not for sale: ' || ((j->>'added')::int = 2 and jsonb_array_length(j->'known') = 1
    and (j->>'not_listed')::int = 1 and jsonb_array_length(j->'skipped') = 0 and j->'known'->0->'changed' = '["bedrooms"]'::jsonb
    and exists (select 1 from public.for_sale_homes where id = fw and status = 'withdrawn')) || '; ';
  out := out || 'Tim''s corrected price kept, the new bedrooms taken: ' || exists (select 1 from public.for_sale_homes where id = f1 and price = 699000 and bedrooms = 4 and status = 'for_sale') || '; ';
  select id into foff from public.for_sale_homes where listing_id = 'RBL-1';
  out := out || 'the new home is offered for d3 only (not on it): ' || (exists (select 1 from public.for_sale_homes where id = foff and status = 'offered' and offered_for = d3 and source = 'relab')
    and not exists (select 1 from public.appraisal_comps where for_sale_id = foff)) || '; ';
  out := out || 'nothing on the list is a sale: ' || (not exists (select 1 from public.market_sales where address ilike any (array['%rbtest%', '%rboffer%', '%rbfar%', '%rbold%']))) || '; ';
  ok := true; begin perform public.agent_for_sale_offer(aid0, '{"format":"mre.comps/1","comps":[]}'); ok := false; exception when others then null; end;
  out := out || 'a pack for a sent appraisal: refused: ' || ok || '; ';

  -- ── the Add panel on d3: offered here first, then Rbvale and the joined Rbjoin, then the rest ──
  update public.for_sale_homes set created_at = now() - interval '100 days' where id in (fold, fo);   -- on the list for 100 days
  select id into x from public.for_sale_homes where address = '41 Rbgone Street' and status = 'offered';
  j := public.agent_for_sale_near(d3);
  select to_jsonb(string_agg(q->>'near' || ':' || (q->>'id'), ',' order by o)) into e from jsonb_array_elements(j->'rows') with ordinality as z(q, o);
  out := out || 'near: offered here, this suburb, then the rest: ' || (e::text = '"' || concat_ws(',', 'here:' || foff, 'here:' || x, 'suburb:' || f1, 'suburb:' || fold, 'other:' || fo) || '"') || '; ';
  out := out || 'the offered one is new, the other appraisals counted: ' || ((j->'rows'->0->>'new')::boolean and (j->'rows'->2->>'appraisals')::int = 2 and not (j->'rows'->2->>'new')::boolean) || '; ';
  out := out || 'still for sale? asked after 12 weeks: ' || ((j->'rows'->3->>'ask')::boolean and (j->'rows'->4->>'ask')::boolean and not (j->'rows'->2->>'ask')::boolean and not (j->'rows'->0->>'ask')::boolean) || '; ';
  out := out || 'the joined suburbs: ' || (j->'suburbs' = '["Rbvale", "Rbjoin"]'::jsonb) || '; ';
  out := out || 'a home offered for d3 is not offered on d2: ' || (not (public.agent_for_sale_near(d2)->'rows' @> jsonb_build_array(jsonb_build_object('id', foff)))
    and public.agent_for_sale_near(d2)->'rows' @> jsonb_build_array(jsonb_build_object('id', fo))) || '; ';

  -- ── Use these: three added to d3, linked, figures copied; the photos to copy (one only past 12 months) ──
  j := public.agent_comp_from_for_sale(d3, array[foff, f1, fold]);
  out := out || 'three added as homes for sale: ' || (jsonb_array_length(j->'comps') = 3 and (select count(*) from public.appraisal_comps where appraisal_id = d3 and status = 'listed' and for_sale_id in (foff, f1, fold)) = 3) || '; ';
  out := out || 'figures copied: ' || exists (select 1 from public.appraisal_comps where appraisal_id = d3 and for_sale_id = f1 and price = 699000 and bedrooms = 4 and listed_on = td - 20 and method = 'Asking price') || '; ';
  out := out || 'picked: offered becomes for sale: ' || exists (select 1 from public.for_sale_homes where id = foff and status = 'for_sale' and offered_for is null) || '; ';
  out := out || 'photos to copy: two, then one of the old listing: ' || (jsonb_array_length(j->'media') = 3
    and (select count(*) from jsonb_array_elements(j->'media') m where m->>'from' like '%rb-c.jpg') = 1 and (select count(*) from jsonb_array_elements(j->'media') m where m->>'from' like '%rb-d.jpg') = 0) || '; ';
  select id into c3 from public.appraisal_comps where appraisal_id = d3 and for_sale_id = f1;
  insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', 'appraisals/' || d3 || '/comps/' || c3 || '/rb-a.jpg', '{"mimetype":"image/jpeg","size":2048}');
  insert into public.appraisal_media (appraisal_id, comp_id, path, position, cover) values (d3, c3, 'appraisals/' || d3 || '/comps/' || c3 || '/rb-a.jpg', 1, true);
  out := out || 'a copied photo is not recorded twice: ' || ((select jsonb_array_length(photos) from public.for_sale_homes where id = f1) = 2) || '; ';
  j := public.agent_comp_from_for_sale(d3, array[f1]);
  out := out || 'one already on it: skipped: ' || (jsonb_array_length(j->'comps') = 0 and j->'skipped'->0->>'why' = 'It is already on this appraisal') || '; ';
  out := out || 'near leaves out those on it: ' || (jsonb_array_length(public.agent_for_sale_near(d3)->'rows') = 2) || '; ';

  -- ── a sent appraisal: its home for sale linked before sending; Leave it set; nothing changes once sent ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d4, 1, 'listed', '14 Rbsent Street', 'Rbvale', 650000, td - 10, 'Asking price') returning id, for_sale_id into k4, f4;
  perform public.agent_comp_sold_seen(k4);
  j := public.agent_appraisal_send(d4, array['rb-owner@example.com'], 'Your appraisal: RB', body);
  perform set_config('request.jwt.claims', '', true);
  select count(*) into n from public.for_sale_homes;
  ok := true;
  begin update public.appraisal_comps set price = 1 where id = k4; ok := false; exception when others then null; end;
  begin update public.appraisal_comps set for_sale_id = null where id = k4; ok := false; exception when others then null; end;
  begin insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (d4, 9, 'listed', '77 Rbnever Road', 'Rbvale', 1); ok := false; exception when others then null; end;
  out := out || 'a sent appraisal''s comparables stay locked, new columns too: ' || ok || '; ';
  out := out || 'and nothing was filed half way: ' || ((select count(*) from public.for_sale_homes) = n and not exists (select 1 from public.for_sale_homes where address = '77 Rbnever Road')) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  ok := true;
  begin perform public.agent_comp_from_for_sale(d4, array[fo]); ok := false; exception when others then null; end;
  begin perform public.agent_comp_sold_seen(k4); ok := false; exception when others then null; end;
  out := out || 'adding or Leave it on a sent appraisal: refused: ' || ok || '; ';
  select content into j from public.appraisal_snapshots where appraisal_id = d4;
  out := out || 'the sealed copy carries neither new column: ' || (position('for_sale_id' in j::text) = 0 and position('sold_seen_at' in j::text) = 0) || '; ';
  out := out || 'the copy sent before 067: as sealed: ' || ((select content from public.appraisal_snapshots where id = sid0)::text = sent_before::text) || '; ';

  -- ── the Saturday REINZ update files sales: sold by listing number, by address after the listing date, never by an earlier sale ──
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '8 Rbtest Lane', 'suburb', 'Rbvale', 'sold_on', (td - 400)::text, 'price', 500000))));
  out := out || 'an earlier sale of the same address: not sold: ' || exists (select 1 from public.for_sale_homes where id = f1 and status = 'for_sale' and sale_id is null) || '; ';
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '30 Rboffer Rd', 'suburb', 'Rbjoin', 'sold_on', (td - 1)::text, 'price', 640000, 'listing_id', 'RBL-1'),
    jsonb_build_object('address', '8 Rbtest Lane', 'suburb', 'Rbvale', 'sold_on', (td - 2)::text, 'price', 710000),
    jsonb_build_object('address', '14 Rbsent Street', 'suburb', 'Rbvale', 'sold_on', (td - 1)::text, 'price', 655000))));
  select id into s1 from public.market_sales where listing_id = 'RBL-1';
  select id into s2 from public.market_sales where address = '8 Rbtest Lane' and sold_on = td - 2;
  out := out || 'sold by listing number: ' || exists (select 1 from public.for_sale_homes where id = foff and status = 'sold' and sale_id = s1 and sold_marked_at is not null) || '; ';
  out := out || 'sold by address after the listing date: ' || exists (select 1 from public.for_sale_homes where id = f1 and status = 'sold' and sale_id = s2) || '; ';
  out := out || 'the sales themselves as filed: ' || ((select count(*) from public.market_sales where address in ('30 Rboffer Rd', '8 Rbtest Lane', '14 Rbsent Street')) = 4
    and exists (select 1 from public.market_sales where id = s2 and price = 710000 and source = 'reinz' and not from_comps)) || '; ';
  out := out || 'a home only on the list is in no sales reader: ' || (not exists (select 1 from public.sales_library_read('tim') r where r.address ilike any (array['%rbfar%', '%rbold%', '%rbgone%']))
    and position('Rbold' in coalesce(public.appraisal_suburb_sales('Rbvale')::text, '')) = 0) || '; ';

  -- ── Needs you: drafts only, with the sale's price and date; Show it as a recent sale; Leave it ──
  j := public.agent_for_sale_needs();
  select string_agg(q->>'comp_id', ',' order by q->>'comp_id') into x from jsonb_array_elements(j) q;
  out := out || 'needs: each draft''s sold home, never the sent one: ' || (x = (select string_agg(id::text, ',' order by id::text) from public.appraisal_comps where id in (k1, k2) or (appraisal_id = d3 and for_sale_id in (f1, foff)))) || '; ';
  select q into e from jsonb_array_elements(j) q where q->>'comp_id' = k1::text;
  out := out || 'with the sale''s price and date: ' || ((e->>'price')::int = 710000 and e->>'sold_on' = (td - 2)::text and e->>'home' = '9 Rbhome Street, Rbvale') || '; ';
  j := public.agent_comp_for_sale_swap(k1);
  out := out || 'swap: a recent sale now, linked, place and wording kept: ' || exists (select 1 from public.appraisal_comps where id = k1 and status = 'sold' and sale_id = s2 and position = 1 and price = 710000
    and sold_on = td - 2 and days_on_market is null and compare_text = 'Buyers will weigh this home against yours. RB words.' and compare_ticked) || '; ';
  perform public.agent_comp_sold_seen(k2);
  out := out || 'Leave it: kept as for sale, line gone: ' || (exists (select 1 from public.appraisal_comps where id = k2 and status = 'listed' and sold_seen_at is not null)
    and not exists (select 1 from jsonb_array_elements(public.agent_for_sale_needs()) q where q->>'comp_id' in (k1::text, k2::text))) || '; ';
  ok := true; begin perform public.agent_comp_for_sale_swap(k4); ok := false; exception when others then null; end;
  begin perform public.agent_comp_for_sale_swap(k1); ok := false; exception when others then null; end;
  out := out || 'swap refused on a sent appraisal or twice: ' || ok || '; ';

  -- ── the list page: counts, filters, Still for sale? and the three answers, Tim's correction kept from a later pack ──
  j := public.agent_for_sale_list('{"status":"all"}');
  out := out || 'counts: ' || (j->'counts' = '{"for_sale": 2, "sold": 3, "to_check": 2, "withdrawn": 1}'::jsonb) || '; ';
  j := public.agent_for_sale_list('{"status":"to_check"}');
  out := out || 'To check: the two over 12 weeks: ' || ((j->>'total')::int = 2) || '; ';
  j := public.agent_for_sale_list('{"status":"sold"}');
  select q into e from jsonb_array_elements(j->'rows') q where q->>'id' = f1::text;
  out := out || 'a sold row carries its sale: ' || ((e->'sale'->>'price')::int = 710000 and e->'sale'->>'id' = s2::text and (e->>'days')::int = 18) || '; ';
  j := public.agent_for_sale_save(fo, '{"answer":"still"}');
  out := out || 'still: checked today, not asked: ' || (j->>'checked_on' = td::text and not (j->>'ask')::boolean) || '; ';
  j := public.agent_for_sale_save(fo, '{"answer":"withdrawn"}');
  out := out || 'withdrawn: ' || (j->>'status' = 'withdrawn') || '; ';
  j := public.agent_for_sale_save(fo, '{"answer":"back"}');
  out := out || 'back on the market: ' || (j->>'status' = 'for_sale') || '; ';
  j := public.agent_for_sale_save(fold, '{"price":575000,"note":"RB private note"}');
  out := out || 'a correction and a note: ' || ((j->>'price')::int = 575000 and j->>'note' = 'RB private note' and j->'corrected' @> '["price"]'::jsonb) || '; ';
  j := public.agent_for_sale_offer(d2, jsonb_build_object('format', 'mre.comps/1', 'comps', jsonb_build_array(jsonb_build_object('address', '9 Rbold Road', 'suburb', 'Rbvale', 'status', 'listed', 'price', 590000, 'agency', 'RB Agency'))));
  out := out || 'a later pack never overwrites his correction: ' || (exists (select 1 from public.for_sale_homes where id = fold and price = 575000 and agency = 'RB Agency') and j->'known'->0->'changed' = '["agency"]'::jsonb) || '; ';
  ok := true; begin perform public.agent_for_sale_save(fold, '{"method":"Price includes a commission"}'); ok := false; exception when others then null; end;
  begin perform public.agent_for_sale_save(fold, '{"answer":"back"}'); ok := false; exception when others then null; end;
  begin perform public.agent_for_sale_save(fold, '{"address":"x"}'); ok := false; exception when others then null; end;
  out := out || 'refused: a method the wording guard refuses, back for a home not withdrawn, the address: ' || ok || '; ';

  -- ── sealing a draft with homes from the list: neither new column, the key list as before ──
  j := public.appraisal_snapshot_build(d3, null)->'content';
  out := out || 'a draft seals look 12 without the new columns: ' || ((j->>'look')::int = 12 and not exists (select 1 from jsonb_array_elements(j->'comps') q, jsonb_object_keys(q) k
    where k not in ('id', 'position', 'status', 'address', 'suburb', 'price', 'sold_on', 'listed_on', 'method', 'days_to_sell', 'days_on_market', 'days_at', 'bedrooms', 'bathrooms', 'living_areas',
      'floor_m2', 'land_m2', 'cv', 'agency', 'sold_by_tim', 'ad_text', 'compare_text', 'compare_ticked', 'ring', 'distance_m', 'shown', 'compare_step'))) || '; ';

  -- ── an updated version of d4 keeps the link and Leave it ──
  j := public.agent_appraisal_new_version(d4); nid := (j->>'appraisal_id')::uuid;
  out := out || 'an updated version keeps the link and Leave it: ' || exists (select 1 from public.appraisal_comps where appraisal_id = nid and for_sale_id = f4 and sold_seen_at is not null) || '; ';
  out := out || 'so it is not on Needs you: ' || (not exists (select 1 from jsonb_array_elements(public.agent_for_sale_needs()) q where q->>'appraisal_id' = nid::text)) || '; ';

  -- ══ the review's fixes (17 December 2026): each check below failed on the first 067 and passes now ══
  perform set_config('request.jwt.claims', agent, true);
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB d5', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{}', '[]') returning id into d5;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB d6', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{}', '[]') returning id into d6;

  -- (1) a home a pack only offered (Tim never ticked it) is never marked sold, and never on his list; ticked, its filed sale marks it sold (2)
  j := public.agent_for_sale_offer(d2, jsonb_build_object('format', 'mre.comps/1', 'comps', jsonb_build_array(
    jsonb_build_object('address', '60 Rbofr Road', 'suburb', 'Rbvale', 'status', 'listed', 'price', 610000, 'listing_id', 'RBL-60', 'listed_on', (td - 5)::text))));
  r1 := (j->'ids'->>0)::uuid;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '60 Rbofr Road', 'suburb', 'Rbvale', 'sold_on', (td - 1)::text, 'price', 615000, 'listing_id', 'RBL-60'))));
  select id into sa from public.market_sales where listing_id = 'RBL-60';
  out := out || '(1) an offered home is never marked sold by the import: ' || exists (select 1 from public.for_sale_homes where id = r1 and status = 'offered' and sale_id is null and offered_for = d2) || '; ';
  out := out || '(1) and never on his list: ' || (not (public.agent_for_sale_list('{"status":"all"}')->'rows' @> jsonb_build_array(jsonb_build_object('id', r1)))) || '; ';
  j := public.agent_comp_from_for_sale(d2, array[r1]);
  out := out || '(2) ticked, its sale already filed: sold at once: ' || exists (select 1 from public.for_sale_homes where id = r1 and status = 'sold' and sale_id = sa and offered_for is null) || '; ';

  -- (2) a sale already in the library when a home joins the list: sold at once; the newest fitting sale is the one
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '70 Rbpre Road', 'suburb', 'Rbvale', 'sold_on', (td - 40)::text, 'price', 600000),
    jsonb_build_object('address', '70 Rbpre Road', 'suburb', 'Rbvale', 'sold_on', (td - 3)::text, 'price', 640000))));
  select id into sb from public.market_sales where address = '70 Rbpre Road' and sold_on = td - 3;
  select id into sc from public.market_sales where address = '70 Rbpre Road' and sold_on = td - 40;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d5, 1, 'listed', '70 Rbpre Road', 'Rbvale', 650000, td - 60, 'Asking price') returning id, for_sale_id into c5, r2;
  out := out || '(2) a home whose sale is already filed: sold as it joins, by the newest fitting sale: ' || exists (select 1 from public.for_sale_homes where id = r2 and status = 'sold' and sale_id = sb and sold_marked_at is not null) || '; ';
  out := out || '(2) and on Needs you: ' || (public.agent_for_sale_needs() @> jsonb_build_array(jsonb_build_object('comp_id', c5, 'sale_id', sb))) || '; ';
  -- (2) Tim types a listing number that a filed sale has: sold when he saves it
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d5, 2, 'listed', '71 Rblid Road', 'Rbvale', 500000, td - 30, 'Asking price') returning id, for_sale_id into c6, r3;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '99 Rbother Street', 'suburb', 'Rbfar', 'sold_on', (td - 2)::text, 'price', 505000, 'listing_id', 'RBL-71'))));
  select id into sd from public.market_sales where listing_id = 'RBL-71';
  out := out || '(2) another address under its listing number: not sold until the number is his: ' || exists (select 1 from public.for_sale_homes where id = r3 and status = 'for_sale') || '; ';
  j := public.agent_for_sale_save(r3, '{"listing_id":"RBL-71"}');
  out := out || '(2) the listing number saved: sold, and the page is told: ' || (j->>'status' = 'sold' and j->'sale'->>'id' = sd::text
    and exists (select 1 from public.for_sale_homes where id = r3 and sale_id = sd)) || '; ';
  -- (8) a listing number's sale dated before the listing is not its sale
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d5, 3, 'listed', '73 Rbearly Road', 'Rbvale', 480000, td - 10, 'Asking price') returning id, for_sale_id into c7, r4;
  j := public.agent_for_sale_save(r4, '{"listing_id":"RBL-73"}');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '98 Rbearly Street', 'suburb', 'Rbfar', 'sold_on', (td - 90)::text, 'price', 400000, 'listing_id', 'RBL-73'))));
  out := out || '(8) a sale under its listing number dated before the listing: not its sale: ' || exists (select 1 from public.for_sale_homes where id = r4 and status = 'for_sale' and sale_id is null) || '; ';
  out := out || '(8) nor when the number is saved after the sale is filed: ' || ((public.agent_for_sale_save(r4, '{"listing_id":"RBL-73","note":"RB"}')->>'status') = 'for_sale') || '; ';

  -- (3) Back on the market from sold: that sale never marks it again; the next fitting sale may; a removed sale puts it back on the market
  j := public.agent_for_sale_save(r2, '{"answer":"back"}');
  out := out || '(3) back on the market from sold: the next fitting sale (older, still after the listing) takes its place: ' || (j->>'status' = 'sold' and j->'sale'->>'id' = sc::text) || '; ';
  j := public.agent_for_sale_save(r2, '{"answer":"back"}');
  out := out || '(3) back again: on the market, both sales kept off it, his unmarking recorded: ' || (j->>'status' = 'for_sale' and exists (select 1 from public.for_sale_homes where id = r2 and status = 'for_sale'
    and sale_id is null and sold_marked_at is null and not_sale_ids @> array[sb, sc] and field_sources->'sold'->>'unmarked' = sc::text and field_sources->'sold'->>'source' = 'tim')) || '; ';
  update public.market_sales set address = address where id = sb;   -- the trigger runs again for that sale
  out := out || '(3) an unmarked sale filed again never marks it: ' || exists (select 1 from public.for_sale_homes where id = r2 and status = 'for_sale') || '; ';
  out := out || '(3) so Needs you no longer offers the swap: ' || (not (public.agent_for_sale_needs() @> jsonb_build_array(jsonb_build_object('comp_id', c5)))) || '; ';
  -- r3 sold by RBL-71: Tim removes that sale from the library
  delete from public.market_sales where id = sd;
  out := out || '(3) its sale removed: back on the market, nothing left pointing at it: ' || exists (select 1 from public.for_sale_homes where id = r3 and status = 'for_sale' and sale_id is null and sold_marked_at is null) || '; ';
  -- the sale removed while the home is on the list again under a newer listing: the older row is kept as withdrawn, and the removal goes ahead
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d6, 1, 'listed', '60 Rbofr Road', 'Rbvale', 700000, td, 'Asking price') returning id, for_sale_id into c8, r5;
  out := out || '(3) the home listed again: a new row, not sold by the earlier sale: ' || (r5 <> r1 and exists (select 1 from public.for_sale_homes where id = r5 and status = 'for_sale')) || '; ';
  ok := true; begin delete from public.market_sales where id = sa; exception when others then ok := false; end;
  out := out || '(3) removing the earlier sale is never refused; the old row kept as withdrawn: ' || (ok and exists (select 1 from public.for_sale_homes where id = r1 and status = 'withdrawn' and sale_id is null)) || '; ';
  -- a sale corrected so it no longer fits: the home it marked goes back on the market
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '71 Rblid Road', 'suburb', 'Rbvale', 'sold_on', (td - 1)::text, 'price', 510000))));
  select id into se from public.market_sales where address = '71 Rblid Road';
  out := out || '(2) sold by its address: ' || exists (select 1 from public.for_sale_homes where id = r3 and status = 'sold' and sale_id = se) || '; ';
  update public.market_sales set address = '71 Rbelse Road' where id = se;
  out := out || '(2) the sale''s address corrected away: back on the market (the same rule both ways): ' || exists (select 1 from public.for_sale_homes where id = r3 and status = 'for_sale' and sale_id is null) || '; ';

  -- (4) an address typo fixed on a linked comparable reaches the list (not when another open row has that address); the list page too
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, source)
    values (d6, 2, 'listed', '74 Rbtypo Raod', 'Rbvale', 520000, td - 15, 'Asking price', 'relab') returning id, for_sale_id into c9, r6;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, source)
    values (d6, 3, 'listed', '75 Rbclash Road', 'Rbvale', 530000, td - 15, 'Asking price', 'relab') returning id, for_sale_id into ca, r7;
  update public.appraisal_comps set address = '74 Rbtypo Road' where id = c9;
  out := out || '(4) the typo fixed on the comparable: the list row follows, as his correction: ' || exists (select 1 from public.for_sale_homes where id = r6 and address = '74 Rbtypo Road'
    and field_sources->'address'->>'corrected' = 'true') || '; ';
  update public.appraisal_comps set address = '75 Rbclash Road' where id = c9;
  out := out || '(4) changed to another open home''s address: the comparable saves, the row is left: ' || (exists (select 1 from public.appraisal_comps where id = c9 and address = '75 Rbclash Road')
    and exists (select 1 from public.for_sale_homes where id = r6 and address = '74 Rbtypo Road')) || '; ';
  ok := false; begin perform public.agent_for_sale_save(r6, '{"address":"75 Rbclash Road"}'); exception when others then ok := sqlerrm = 'Another home on your list has that address'; end;
  out := out || '(4) the list page refuses another open home''s address, plainly: ' || ok || '; ';
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '76 Rbright Road', 'suburb', 'Rbjoin', 'sold_on', (td - 2)::text, 'price', 525000))));
  select id into sf from public.market_sales where address = '76 Rbright Road';
  j := public.agent_for_sale_save(r6, '{"address":"76 Rbright Road","suburb":"Rbjoin"}');
  out := out || '(4) the address and suburb corrected on the list page, then matched: sold by the sale at the right address: ' || (j->>'status' = 'sold' and j->>'address' = '76 Rbright Road'
    and j->>'suburb' = 'Rbjoin' and j->'corrected' @> '["address", "suburb"]'::jsonb and exists (select 1 from public.for_sale_homes where id = r6 and sale_id = sf)) || '; ';

  -- (5) figures from a comparable Tim typed (source tim) are his corrections: a later pack never overwrites them; a Relab comparable's are
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, source)
    values (d6, 4, 'listed', '78 Rbmine Road', 'Rbvale', 500000, td - 15, 'Asking price', 'tim') returning for_sale_id into r8;
  out := out || '(5) typed by Tim: marked his: ' || exists (select 1 from public.for_sale_homes where id = r8 and field_sources->'price'->>'corrected' = 'true' and field_sources->'price'->>'source' = 'tim') || '; ';
  j := public.agent_for_sale_offer(d5, jsonb_build_object('format', 'mre.comps/1', 'comps', jsonb_build_array(
    jsonb_build_object('address', '78 Rbmine Road', 'suburb', 'Rbvale', 'status', 'listed', 'price', 520000, 'bedrooms', 3),
    jsonb_build_object('address', '75 Rbclash Road', 'suburb', 'Rbvale', 'status', 'listed', 'price', 545000))));
  out := out || '(5) a later pack keeps his typed price, takes the blank bedrooms; a Relab comparable''s price is updated: ' || (exists (select 1 from public.for_sale_homes where id = r8 and price = 500000 and bedrooms = 3)
    and exists (select 1 from public.for_sale_homes where id = r7 and price = 545000) and j->'known'->0->'changed' = '["bedrooms"]'::jsonb) || '; ';

  -- (6) Needs you, the swap and Leave it: only on an appraisal still being prepared (draft or ready), never presented or archived
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d6, 5, 'listed', '70 Rbpre Road', 'Rbvale', 650000, td - 60, 'Asking price') returning id into c8;
  update public.for_sale_homes set status = 'withdrawn' where id = r2;
  update public.for_sale_homes set status = 'sold', sale_id = sb, sold_marked_at = now(), not_sale_ids = '{}' where id = r2;   -- stand-in: marked sold again
  update public.appraisal_views set status = 'ready' where id = d5;
  update public.appraisal_views set status = 'presented' where id = d6;
  j := public.agent_for_sale_needs();
  out := out || '(6) Needs you: a ready appraisal yes, a presented one no: ' || (j @> jsonb_build_array(jsonb_build_object('comp_id', c5)) and not (j @> jsonb_build_array(jsonb_build_object('comp_id', c8)))) || '; ';
  ok := false; begin perform public.agent_comp_for_sale_swap(c8); exception when others then ok := sqlerrm = 'This appraisal isn''t a draft any more, so its comparables are left as they are'; end;
  out := out || '(6) the swap on a presented appraisal: refused, plainly: ' || ok || '; ';
  ok := false; begin perform public.agent_comp_sold_seen(c8); exception when others then ok := sqlerrm = 'This appraisal isn''t a draft any more, so its comparables are left as they are'; end;
  out := out || '(6) Leave it there: refused, plainly: ' || ok || '; ';
  update public.appraisal_views set status = 'archived' where id = d6;
  out := out || '(6) an archived one: not on Needs you either: ' || (not (public.agent_for_sale_needs() @> jsonb_build_array(jsonb_build_object('comp_id', c8)))) || '; ';
  j := public.agent_comp_for_sale_swap(c5);
  out := out || '(6) the swap on a ready appraisal: done: ' || (j->>'status' = 'sold' and j->>'sale_id' = sb::text) || '; ';

  -- (9) past 12 months, the one photo kept is the cover (not simply the first)
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d1, 9, 'listed', '80 Rbcover Road', 'Rbvale', 450000, td - 500, 'Asking price') returning id, for_sale_id into c9, r9;
  insert into storage.objects (bucket_id, name, metadata) values ('appraisal-media', 'appraisals/' || d1 || '/comps/' || c9 || '/rb-e.jpg', '{"mimetype":"image/jpeg","size":2048}'),
    ('appraisal-media', 'appraisals/' || d1 || '/comps/' || c9 || '/rb-f.jpg', '{"mimetype":"image/jpeg","size":2048}');
  insert into public.appraisal_media (appraisal_id, comp_id, path, position, cover) values (d1, c9, 'appraisals/' || d1 || '/comps/' || c9 || '/rb-e.jpg', 1, false);
  insert into public.appraisal_media (appraisal_id, comp_id, path, position, cover) values (d1, c9, 'appraisals/' || d1 || '/comps/' || c9 || '/rb-f.jpg', 2, true);
  out := out || '(9) over 12 months: the cover kept, not the first: ' || (public.for_sale_photos(r9) = jsonb_build_array('appraisals/' || d1 || '/comps/' || c9 || '/rb-f.jpg')) || '; ';

  -- (10) a pack finding a home already offered for another appraisal: left offered for that one, offered for this one too
  j := public.agent_for_sale_offer(d2, jsonb_build_object('format', 'mre.comps/1', 'comps', jsonb_build_array(
    jsonb_build_object('address', '81 Rbshare Road', 'suburb', 'Rbvale', 'status', 'listed', 'price', 590000))));
  r1 := (j->'ids'->>0)::uuid;
  j := public.agent_for_sale_offer(d1, jsonb_build_object('format', 'mre.comps/1', 'comps', jsonb_build_array(
    jsonb_build_object('address', '81 Rbshare Road', 'suburb', 'Rbvale', 'status', 'listed', 'price', 595000))));
  out := out || '(10) known to this appraisal''s pack; still offered for the first, and for this one too: ' || (j->'known'->0->>'id' = r1::text and j->'known'->0->>'status' = 'offered'
    and exists (select 1 from public.for_sale_homes where id = r1 and status = 'offered' and offered_for = d2 and offered_for_more = array[d1])) || '; ';
  out := out || '(10) on both panels as new from Relab, on no other: ' || (public.agent_for_sale_near(d1)->'rows' @> jsonb_build_array(jsonb_build_object('id', r1, 'near', 'here'))
    and public.agent_for_sale_near(d2)->'rows' @> jsonb_build_array(jsonb_build_object('id', r1, 'near', 'here'))
    and not (public.agent_for_sale_near(d3)->'rows' @> jsonb_build_array(jsonb_build_object('id', r1)))) || '; ';
  j := public.agent_comp_from_for_sale(d1, array[r1]);
  out := out || '(10) ticked on the second: his, offered for neither: ' || exists (select 1 from public.for_sale_homes where id = r1 and status = 'for_sale' and offered_for is null and offered_for_more = '{}') || '; ';

  -- (7) the list page: counts from the table, 50 rows a page, and every sale on a page read in one call
  insert into public.for_sale_homes (address, suburb, status, listed_on) select g || ' Rbpage Street', 'Rbfar', 'for_sale', td - g from generate_series(1, 55) g;
  j := public.agent_for_sale_list('{"status":"for_sale"}');
  out := out || '(7) counts from the table: ' || ((j->'counts'->>'for_sale')::int = (select count(*) from public.for_sale_homes where status = 'for_sale')
    and (j->'counts'->>'sold')::int = (select count(*) from public.for_sale_homes where status = 'sold')) || '; ';
  out := out || '(7) 50 rows a page: ' || (jsonb_array_length(j->'rows') = 50 and (j->>'size')::int = 50 and (j->>'page')::int = 0
    and (j->>'total')::int = (select count(*) from public.for_sale_homes where status = 'for_sale')) || '; ';
  e := public.agent_for_sale_list('{"status":"for_sale","page":1}');
  out := out || '(7) the next page: the rest, none twice: ' || (jsonb_array_length(e->'rows') = (j->>'total')::int - 50
    and not exists (select 1 from jsonb_array_elements(j->'rows') a, jsonb_array_elements(e->'rows') b where a->>'id' = b->>'id')) || '; ';
  tracked := true; begin perform set_config('track_functions', 'all', true); exception when others then tracked := false; end;
  if tracked then
    select coalesce(sum(calls), 0) into n from pg_stat_xact_user_functions where funcname = 'sales_library_read';
    j := public.agent_for_sale_list('{"status":"sold"}');
    select coalesce(sum(calls), 0) - n into n from pg_stat_xact_user_functions where funcname = 'sales_library_read';
    out := out || '(7) a page of ' || jsonb_array_length(j->'rows') || ' sold homes reads the sales in one call: ' || (n = 1 and jsonb_array_length(j->'rows') >= 3) || '; ';
    select coalesce(sum(calls), 0) into n from pg_stat_xact_user_functions where funcname = 'sales_library_read';
    j := public.agent_for_sale_needs();
    select coalesce(sum(calls), 0) - n into n from pg_stat_xact_user_functions where funcname = 'sales_library_read';
    out := out || '(7) Needs you: one call for ' || jsonb_array_length(j) || ' lines: ' || (n = 1 and jsonb_array_length(j) >= 2) || '; ';
    select coalesce(sum(calls), 0) into n from pg_stat_xact_user_functions where funcname = 'sales_library_read';
    j := public.agent_for_sale_near(d1);
    select coalesce(sum(calls), 0) - n into n from pg_stat_xact_user_functions where funcname = 'sales_library_read';
    out := out || '(7) the Add panel: no sales read for homes for sale: ' || (n = 0 and jsonb_array_length(j->'rows') > 0) || '; ';
  else
    out := out || '(7) call counts not checked here (track_functions needs a superuser); ';
  end if;

  -- a double tap racing two inserts: each writer catches unique_violation and says it plainly (never the raw duplicate-key message)
  out := out || 'double taps said plainly: ' || (select bool_and(prosrc ~ 'when unique_violation') from pg_proc where proname in ('appraisal_comp_for_sale', 'agent_comp_from_for_sale', 'agent_for_sale_save', 'agent_for_sale_offer')) || '; ';

  -- ══ the second review's fixes (17 December 2026): each check below failed on the 067 of bbe30fb and passes now ══
  -- Tim's Sales library corrections are applied when he saves them (sales_correct_set); the list's trigger on sale_corrections is
  -- deferred to the end of the save (so a correction replaced in one save is read once, as it ends). Here, inside one block, each save
  -- is ended by setting that trigger immediate, which runs what it queued, then deferred again.
  perform set_config('request.jwt.claims', agent, true);
  -- (R1) a sale filed with a typo in its address: not this home's until Tim corrects the sale's address in the Sales library
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('90 Rbcorr Street', 'Rbvale', 'for_sale', td - 20) returning id into r1;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '90 Rbcorr Stret', 'suburb', 'Rbvale', 'sold_on', (td - 2)::text, 'price', 610000))));
  select id into sa from public.market_sales where address = '90 Rbcorr Stret';
  out := out || '(R1) a typo in the sale''s address: not matched yet: ' || exists (select 1 from public.for_sale_homes where id = r1 and status = 'for_sale') || '; ';
  out := out || '(R1) the list''s trigger on corrections is there and deferred: ' || exists (select 1 from pg_trigger where tgrelid = 'public.sale_corrections'::regclass
    and tgname = 'sale_corrections_for_sale' and tgdeferrable and tginitdeferred) || '; ';
  j := public.agent_sale_correct(sa, 'address', '"90 Rbcorr Street"', 'RB typo');
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  out := out || '(R1) Tim corrects the sale''s address: the home is sold by it: ' || exists (select 1 from public.for_sale_homes where id = r1 and status = 'sold' and sale_id = sa) || '; ';
  out := out || '(R1) the sale itself unchanged (the correction kept beside it): ' || exists (select 1 from public.market_sales where id = sa and address = '90 Rbcorr Stret') || '; ';
  j := public.agent_sale_correct(sa, 'address', null, 'RB undo');
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  out := out || '(R1) the correction taken off: back on the market: ' || exists (select 1 from public.for_sale_homes where id = r1 and status = 'for_sale' and sale_id is null) || '; ';
  j := public.agent_sale_correct(sa, 'address', '"90 Rbcorr Street"', 'RB again');
  j := public.agent_sale_correct(sa, 'address', '"90  Rbcorr Street"', 'RB again, replaced in the same save');
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  out := out || '(R1) a correction replaced: read once, as it ends: sold by it: ' || exists (select 1 from public.for_sale_homes where id = r1 and status = 'sold' and sale_id = sa) || '; ';
  -- (R1) a property's address corrected on an earlier sale: a later sale of it (the Saturday run) is read with the correction
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '91 Rbcorr Stret', 'suburb', 'Rbvale', 'sold_on', (td - 300)::text, 'price', 500000))));
  select id into sb from public.market_sales where address = '91 Rbcorr Stret';
  j := public.agent_sale_correct(sb, 'address', '"91 Rbcorr Street"', 'RB typo');
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('91 Rbcorr Street', 'Rbvale', 'for_sale', td - 20) returning id into r2;
  out := out || '(R1) the earlier, corrected sale (before the listing): not its sale: ' || exists (select 1 from public.for_sale_homes where id = r2 and status = 'for_sale') || '; ';
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '91 Rbcorr Stret', 'suburb', 'Rbvale', 'sold_on', (td - 1)::text, 'price', 560000))));
  select id into sc from public.market_sales where address = '91 Rbcorr Stret' and sold_on = td - 1;
  out := out || '(R1) the Saturday run files a later sale of it: sold, by the corrected address: ' || exists (select 1 from public.for_sale_homes where id = r2 and status = 'sold' and sale_id = sc) || '; ';
  -- (R1) a home joining the list when a corrected sale is already filed: sold at once
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '93 Rbcorr Stret', 'suburb', 'Rbvale', 'sold_on', (td - 3)::text, 'price', 530000))));
  select id into sd from public.market_sales where address = '93 Rbcorr Stret';
  j := public.agent_sale_correct(sd, 'address', '"93 Rbcorr Street"', 'RB typo');
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('93 Rbcorr Street', 'Rbvale', 'for_sale', td - 30) returning id into r3;
  out := out || '(R1) joining the list after the correction: sold at once: ' || exists (select 1 from public.for_sale_homes where id = r3 and status = 'sold' and sale_id = sd) || '; ';
  -- (R1) the sale's date corrected to before the listing: no longer this home's sale; its listing number corrected to a home's: that home's
  j := public.agent_sale_correct(sd, 'sold_on', to_jsonb((td - 60)::text), 'RB date');
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  out := out || '(R1) its date corrected to before the listing: back on the market: ' || exists (select 1 from public.for_sale_homes where id = r3 and status = 'for_sale' and sale_id is null) || '; ';
  insert into public.for_sale_homes (address, suburb, status, listed_on, listing_id) values ('95 Rbnum Road', 'Rbvale', 'for_sale', td - 20, 'RBL-95') returning id into r4;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '7 Rbwrong Road', 'suburb', 'Rbfar', 'sold_on', (td - 2)::text, 'price', 470000, 'listing_id', 'RBL-59'))));
  select id into se from public.market_sales where listing_id = 'RBL-59';
  out := out || '(R1) a listing number typed wrong in REINZ: not matched: ' || exists (select 1 from public.for_sale_homes where id = r4 and status = 'for_sale') || '; ';
  j := public.agent_sale_correct(se, 'listing_id', '"RBL-95"', 'RB number');
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  out := out || '(R1) its listing number corrected: the home is sold by it: ' || exists (select 1 from public.for_sale_homes where id = r4 and status = 'sold' and sale_id = se) || '; ';
  out := out || '(R1) the internal reader of corrected sales callable by nobody: ' || (not has_function_privilege('authenticated', 'public.for_sale_sales(uuid[])', 'execute')
    and not has_function_privilege('anon', 'public.for_sale_sales(uuid[])', 'execute')) || '; ';

  -- (R2) a sold home's own details change so its sale no longer fits: the sale is cleared and the home matched again
  j := public.agent_for_sale_save(r4, '{"listing_id":"RBL-96"}');
  out := out || '(R2) a sold home''s listing number corrected away from its sale: back on the market, and the page is told: ' || (j->>'status' = 'for_sale'
    and exists (select 1 from public.for_sale_homes where id = r4 and status = 'for_sale' and sale_id is null and sold_marked_at is null)) || '; ';
  j := public.agent_for_sale_save(r2, ('{"listed_on":"' || td::text || '"}')::jsonb);
  out := out || '(R2) a sold home''s listing date moved after its sale: back on the market: ' || (j->>'status' = 'for_sale') || '; ';
  j := public.agent_for_sale_save(r1, '{"address":"92 Rbcorr Street"}');
  out := out || '(R2) a sold home''s address corrected: its old sale cleared: ' || (j->>'status' = 'for_sale' and exists (select 1 from public.for_sale_homes where id = r1 and sale_id is null)) || '; ';
  j := public.agent_for_sale_save(r1, '{"note":"RB unrelated"}');
  -- a comparable's address change reaches a sold row the same way
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method)
    values (d1, 20, 'listed', '97 Rbcomp Road', 'Rbvale', 600000, td - 20, 'Asking price') returning id, for_sale_id into c5, r5;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '97 Rbcomp Road', 'suburb', 'Rbvale', 'sold_on', (td - 2)::text, 'price', 605000))));
  select id into sf from public.market_sales where address = '97 Rbcomp Road';
  out := out || '(R2) the comparable''s home sold: ' || exists (select 1 from public.for_sale_homes where id = r5 and status = 'sold' and sale_id = sf) || '; ';
  update public.appraisal_comps set address = '98 Rbcomp Road' where id = c5;
  out := out || '(R2) its address corrected on the comparable: the row follows and its sale is cleared: ' || exists (select 1 from public.for_sale_homes where id = r5 and address = '98 Rbcomp Road'
    and status = 'for_sale' and sale_id is null) || '; ';
  -- (R2)(R4) a sold home whose sale no longer fits while the home is on the list again under a newer listing: withdrawn, marked as the system's
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('99 Rbagain Road', 'Rbvale', 'for_sale', td - 40) returning id into r6;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '99 Rbagain Road', 'suburb', 'Rbvale', 'sold_on', (td - 30)::text, 'price', 590000))));
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('99 Rbagain Road', 'Rbvale', 'for_sale', td - 5) returning id into r7;
  out := out || '(R2) the home listed again: a new row on the market: ' || exists (select 1 from public.for_sale_homes where id = r7 and status = 'for_sale') || '; ';
  j := public.agent_for_sale_save(r6, ('{"listed_on":"' || (td - 10)::text || '"}')::jsonb);
  out := out || '(R2) the old row''s listing date moved after its sale: withdrawn (the newer listing stays): ' || (j->>'status' = 'withdrawn'
    and exists (select 1 from public.for_sale_homes where id = r7 and status = 'for_sale')) || '; ';
  out := out || '(R4) withdrawn by the system, recorded as such and told to the page: ' || (exists (select 1 from public.for_sale_homes where id = r6 and field_sources->'withdrawn'->>'source' = 'auto'
    and field_sources->'withdrawn'->>'at' is not null) and j->>'withdrawn_by' = 'auto') || '; ';
  out := out || '(T2) its own listing date made the sale stop fitting: recorded and told as no longer fitting, its newer listing open: ' || (exists (select 1 from public.for_sale_homes
    where id = r6 and field_sources->'withdrawn'->>'why' = 'no_longer_fits') and coalesce(j->>'withdrawn_why' = 'no_longer_fits' and (j->>'newer_open')::boolean, false)) || '; ';
  j := public.agent_for_sale_save(r7, '{"answer":"withdrawn"}');
  out := out || '(R4) withdrawn by Tim: recorded as his: ' || (j->>'withdrawn_by' = 'tim' and exists (select 1 from public.for_sale_homes where id = r7 and field_sources->'withdrawn'->>'source' = 'tim')) || '; ';
  j := public.agent_comp_from_for_sale(d1, array[r6]);
  out := out || '(R4) adding the system''s withdrawn home says why plainly: ' || (j->'skipped'->0->>'why' = 'It is on your list again under a newer listing') || '; ';

  -- (R3) a sale moving from one home to another: the release comes first, whatever the rows' ids
  insert into public.for_sale_homes (id, address, suburb, status, listed_on) values ('ffffffff-0000-4000-8000-0000000000a1', '1 Rbmove Road', 'Rbvale', 'for_sale', td - 20) returning id into r8;
  insert into public.for_sale_homes (id, address, suburb, status, listed_on) values ('00000000-0000-4000-8000-0000000000b1', '2 Rbmove Road', 'Rbvale', 'for_sale', td - 20) returning id into r9;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '1 Rbmove Road', 'suburb', 'Rbvale', 'sold_on', (td - 2)::text, 'price', 520000))));
  select id into sa from public.market_sales where address = '1 Rbmove Road';
  out := out || '(R3) the sale marks the first home: ' || exists (select 1 from public.for_sale_homes where id = r8 and status = 'sold' and sale_id = sa) || '; ';
  update public.market_sales set address = '2 Rbmove Road' where id = sa;
  out := out || '(R3) its address changed to the second home''s (whose id sorts first): it moves there: ' || (exists (select 1 from public.for_sale_homes where id = r9 and status = 'sold' and sale_id = sa)
    and exists (select 1 from public.for_sale_homes where id = r8 and status = 'for_sale' and sale_id is null)) || '; ';
  j := public.agent_sale_correct(sa, 'address', '"1 Rbmove Road"', 'RB back');
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  out := out || '(R3) and back by a correction (whose id sorts last): ' || (exists (select 1 from public.for_sale_homes where id = r8 and status = 'sold' and sale_id = sa)
    and exists (select 1 from public.for_sale_homes where id = r9 and status = 'for_sale' and sale_id is null)) || '; ';
  delete from public.sale_corrections where cleared_at is null and field = 'address' and value = '"1 Rbmove Road"';   -- (never done by the portal; the trigger covers it)
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  out := out || '(R3) a correction row deleted: the sale as filed again: ' || (exists (select 1 from public.for_sale_homes where id = r9 and status = 'sold' and sale_id = sa)
    and exists (select 1 from public.for_sale_homes where id = r8 and status = 'for_sale')) || '; ';

  -- (R5) a pack's home that can't be read: the reason in plain words, never the database's own message
  j := public.agent_for_sale_offer(d1, jsonb_build_object('format', 'mre.comps/1', 'comps', jsonb_build_array(
    jsonb_build_object('address', '1 Rbbad Road', 'suburb', 'Rbvale', 'status', 'listed', 'price', 'lots'),
    jsonb_build_object('address', '2 Rbbad Road', 'suburb', 'Rbvale', 'status', 'listed', 'listed_on', 'soon'),
    jsonb_build_object('address', '3 Rbbad Road', 'suburb', 'Rbvale', 'status', 'listed', 'gathered_at', 'whenever'),
    jsonb_build_object('suburb', 'Rbvale', 'status', 'listed'),
    '"RB not a home"'::jsonb)));
  select string_agg(q->>'why', '|' order by (q->>'n')::int) into x from jsonb_array_elements(j->'skipped') q;
  out := out || '(R5) pack reasons in plain words: ' || (x = 'The price must be a number|The date listed must be a date written YYYY-MM-DD|The date it was gathered must be a date and time|It has no address|It isn''t written as a home') || '; ';
  out := out || '(R5) the database''s own messages never passed on: ' || ((select prosrc from pg_proc where proname = 'agent_for_sale_offer') !~ '''why'', sqlerrm\)') || '; ';

  -- ══ the third review's fixes (17 December 2026): each check below failed on the 067 of 7570f51 and passes now ══
  -- (T1) a home that lets go of a sale through its own change frees it for the other homes at once. Sale Y at address A with listing
  -- number RBL-5F; home t1 at A listed first takes it; home t2 has RBL-5F but another address, and stays for sale (Y is taken)
  out := out || '(T1) the release trigger is there, after update, plain (not "of sale_id"), only when a sale is let go: ' || exists (select 1 from pg_trigger
    where tgrelid = 'public.for_sale_homes'::regclass and tgname = 'for_sale_homes_released' and pg_get_triggerdef(oid) ~ 'AFTER UPDATE ON public\.for_sale_homes FOR EACH ROW WHEN'
      and pg_get_triggerdef(oid) ~ 'old\.sale_id IS NOT NULL' and pg_get_triggerdef(oid) ~ 'new\.sale_id IS DISTINCT FROM old\.sale_id') || '; ';
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('5 Rbfree Road', 'Rbvale', 'for_sale', td - 30) returning id into t1;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '5 Rbfree Road', 'suburb', 'Rbvale', 'sold_on', (td - 2)::text, 'price', 540000, 'listing_id', 'RBL-5F'))));
  select id into sg from public.market_sales where listing_id = 'RBL-5F';
  insert into public.for_sale_homes (address, suburb, status, listed_on, listing_id) values ('6 Rbother Road', 'Rbvale', 'for_sale', td - 20, 'RBL-5F') returning id into t2;
  out := out || '(T1) the home at the sale''s address has it; the one with its listing number stays for sale: ' || (exists (select 1 from public.for_sale_homes where id = t1 and status = 'sold' and sale_id = sg)
    and exists (select 1 from public.for_sale_homes where id = t2 and status = 'for_sale' and sale_id is null)) || '; ';
  j := public.agent_for_sale_save(t1, '{"answer":"back"}');
  out := out || '(T1) Tim taps Back on the market on the first: the other home takes the sale at once: ' || (j->>'status' = 'for_sale'
    and exists (select 1 from public.for_sale_homes where id = t1 and status = 'for_sale' and sale_id is null and sg = any (not_sale_ids))
    and exists (select 1 from public.for_sale_homes where id = t2 and status = 'sold' and sale_id = sg)) || '; ';
  -- (T1) the same through Tim correcting the first home's listing date (on the list page), its address, and through a comparable
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('7 Rbfree Road', 'Rbvale', 'for_sale', td - 30) returning id into t3;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '7 Rbfree Road', 'suburb', 'Rbvale', 'sold_on', (td - 2)::text, 'price', 541000, 'listing_id', 'RBL-7F'))));
  select id into sh from public.market_sales where listing_id = 'RBL-7F';
  insert into public.for_sale_homes (address, suburb, status, listed_on, listing_id) values ('8 Rbother Road', 'Rbvale', 'for_sale', td - 20, 'RBL-7F') returning id into t4;
  j := public.agent_for_sale_save(t3, ('{"listed_on":"' || (td - 1)::text || '"}')::jsonb);
  out := out || '(T1) Tim moves the first home''s listing date after the sale: the other home takes it at once: ' || (j->>'status' = 'for_sale'
    and exists (select 1 from public.for_sale_homes where id = t4 and status = 'sold' and sale_id = sh)) || '; ';
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('9 Rbfree Road', 'Rbvale', 'for_sale', td - 30) returning id into t5;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '9 Rbfree Road', 'suburb', 'Rbvale', 'sold_on', (td - 2)::text, 'price', 542000, 'listing_id', 'RBL-9F'))));
  select id into si from public.market_sales where listing_id = 'RBL-9F';
  insert into public.for_sale_homes (address, suburb, status, listed_on, listing_id) values ('10 Rbother Road', 'Rbvale', 'for_sale', td - 20, 'RBL-9F') returning id into t6;
  j := public.agent_for_sale_save(t5, '{"address":"9A Rbfree Road"}');
  out := out || '(T1) Tim corrects the first home''s address: the other home takes the sale at once: ' || (j->>'status' = 'for_sale'
    and exists (select 1 from public.for_sale_homes where id = t6 and status = 'sold' and sale_id = si)) || '; ';
  -- (T1) a sale removed from the Sales library: nothing is matched to it (the release trigger reads no sale that is gone)
  delete from public.market_sales where id = si;
  out := out || '(T1) the sale removed: the home that had it back on the market, no home marked with it: ' || (exists (select 1 from public.for_sale_homes where id = t6 and status = 'for_sale' and sale_id is null)
    and not exists (select 1 from public.for_sale_homes where sale_id = si)) || '; ';
  -- (T1) what the market side reads (the browser tests' mock reads the same): only the sales filed under the home's address or listing
  -- number, and the sale being checked; a sale corrected to the home's address is read from the home's own write or the correction's
  -- recheck. Here the correction's recheck is held (deferred) while another sale at the address is filed
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '13 Rbtypo Rd', 'suburb', 'Rbvale', 'sold_on', (td - 2)::text, 'price', 544000))));
  select id into sk from public.market_sales where address = '13 Rbtypo Rd';
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('13 Rbreal Road', 'Rbvale', 'for_sale', td - 20) returning id into t9;
  j := public.agent_sale_correct(sk, 'address', '"13 Rbreal Road"', 'RB typo');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '13 Rbreal Road', 'suburb', 'Rbvale', 'sold_on', (td - 25)::text, 'price', 400000))));
  select id into sl from public.market_sales where address = '13 Rbreal Road';
  out := out || '(T1) the market side for a sale filed at the address (before the listing): reads only the sales filed there, so the home stays for sale: '
    || exists (select 1 from public.for_sale_homes where id = t9 and status = 'for_sale') || '; ';
  set constraints public.sale_corrections_for_sale immediate; set constraints public.sale_corrections_for_sale deferred;
  out := out || '(T1) the correction''s own recheck then marks it sold: ' || exists (select 1 from public.for_sale_homes where id = t9 and status = 'sold' and sale_id = sk) || '; ';
  -- (T2) the list keeps an older listing as withdrawn because Tim removed its sale: recorded and told as such, with its newer listing open
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('11 Rbgone Road', 'Rbvale', 'for_sale', td - 60) returning id into t7;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '11 Rbgone Road', 'suburb', 'Rbvale', 'sold_on', (td - 40)::text, 'price', 543000))));
  select id into sj from public.market_sales where address = '11 Rbgone Road';
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('11 Rbgone Road', 'Rbvale', 'for_sale', td - 5) returning id into t8;
  delete from public.market_sales where id = sj;
  j := public.for_sale_rows_json(array[t7])->0;
  out := out || '(T2) its sale removed while the home is on the list again: withdrawn, recorded and told as the sale removed, its newer listing open: ' || (j->>'status' = 'withdrawn'
    and j->>'withdrawn_by' = 'auto' and coalesce(j->>'withdrawn_why' = 'sale_removed' and (j->>'newer_open')::boolean, false)
    and exists (select 1 from public.for_sale_homes where id = t7 and field_sources->'withdrawn'->>'why' = 'sale_removed')) || '; ';
  j := public.agent_for_sale_save(t8, '{"answer":"withdrawn"}');
  j := public.for_sale_rows_json(array[t7])->0;
  out := out || '(T2) once the newer listing is closed, it no longer says so: ' || coalesce(not (j->>'newer_open')::boolean, false) || '; ';
  -- (T3) the market-side recheck skips a home that meets a race (unique_violation) rather than ending Tim's save with the raw message
  out := out || '(T3) the recheck catches a race for each home: ' || ((select prosrc from pg_proc where proname = 'for_sale_sales_recheck') ~ 'exception when unique_violation then null') || '; ';
  -- ── (L) Tim's ask (5:00pm, 17 December 2026): typed addresses, loaded by Claude from REINZ or Relab ──
  perform set_config('request.jwt.claims', '', true);
  ok := true;
  begin perform public.agent_for_sale_request(d1, array['14 Rbtype Street, Rbvale']); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_for_sale_waiting(); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  begin perform public.agent_for_sale_fill(gen_random_uuid(), '{}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  out := out || '(L) not Tim: the three new functions refused: ' || ok || '; ';
  out := out || '(L) the three new functions: signed in yes, anon and public no: ' || (select bool_and(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')
      and not has_function_privilege('public', f, 'execute')) from unnest(array['public.agent_for_sale_request(uuid,text[])', 'public.agent_for_sale_waiting()', 'public.agent_for_sale_fill(uuid,jsonb,text)']) f)
    || ' and security definer: ' || (select bool_and(prosecdef) from pg_proc where proname in ('agent_for_sale_request', 'agent_for_sale_waiting', 'agent_for_sale_fill')) || '; ';
  perform set_config('request.jwt.claims', agent, true);
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB e1', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{}', '[]') returning id into e1;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB e2', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{}', '[]') returning id into e2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB e3', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{}', '[]') returning id into e3;
  insert into public.for_sale_homes (address, suburb, status, listed_on) values ('16 Rbopen Road', 'Rbvale', 'for_sale', td - 9) returning id into u16;
  -- refused plainly: a sent appraisal, none typed, more than 20
  ok := true;
  begin perform public.agent_for_sale_request(aid0, array['14 Rbtype Street, Rbvale']); ok := false; exception when others then ok := ok and sqlerrm = 'This appraisal isn''t being prepared any more. Make an updated version to add homes'; end;
  begin perform public.agent_for_sale_request(e1, array['', '  ']); ok := false; exception when others then ok := ok and sqlerrm = 'Type at least one address'; end;
  begin perform public.agent_for_sale_request(e1, null); ok := false; exception when others then ok := ok and sqlerrm = 'Type at least one address'; end;
  begin perform public.agent_for_sale_request(e1, (select array_agg(g || ' Rbmany Road, Rbvale') from generate_series(1, 21) g)); ok := false; exception when others then ok := ok and sqlerrm = 'At most 20 addresses at once'; end;
  out := out || '(L) request refused plainly on a sent appraisal, with none typed, with 21: ' || (ok and not exists (select 1 from public.for_sale_homes where address ilike '%rbtype%' or address ilike '%rbmany%')) || '; ';
  -- e2 first asks for 17 Rbshared Road; then e1 types five lines (one blank, one twice, one without a suburb, one too short, one for sale)
  j := public.agent_for_sale_request(e2, array['17 Rbshared Road, Rbvale']);
  select (j->'asked'->0->>'id')::uuid into u17;
  j := public.agent_for_sale_request(e1, array['14  Rbtype Street, Rbvale', '', '15 Rbnosuburb Street', 'ab', '16 Rbopen Road, Rbvale', '17 Rbshared Road, Rbvale', '14 Rbtype Street, Rbvale, Dunedin 9012']);
  select (q2->>'id')::uuid into u14 from jsonb_array_elements(j->'asked') q2 where q2->>'address' = '14 Rbtype Street';
  out := out || '(L) request: two asked (one new, one known), one already on the list, two refused in plain words, the repeat once: ' || (jsonb_array_length(j->'asked') = 2
    and jsonb_array_length(j->'already') = 1 and j->'already'->0->>'id' = u16::text and not (j->'already'->0->>'on_this')::boolean
    and j->'refused' = '[{"typed": "15 Rbnosuburb Street", "why": "Add the suburb, e.g. 14 Sample Street, Saint Clair"}, {"typed": "ab", "why": "Type the address (3 to 300 characters)"}]'::jsonb
    and (select count(*) from public.for_sale_homes where address ilike '%rbtype%') = 1) || '; ';
  out := out || '(L) the new row: offered for e1, waiting, its suburb split off, Tim''s source: ' || exists (select 1 from public.for_sale_homes where id = u14 and status = 'offered' and offered_for = e1
    and address = '14 Rbtype Street' and suburb = 'Rbvale' and fill_asked_at is not null and source = 'tim' and price is null) || '; ';
  out := out || '(L) one already offered for e2: asked again and offered for e1 too: ' || exists (select 1 from public.for_sale_homes where id = u17 and status = 'offered' and offered_for = e2
    and offered_for_more = array[e1] and fill_asked_at is not null) || '; ';
  out := out || '(L) the one for sale: untouched, not added again: ' || exists (select 1 from public.for_sale_homes where id = u16 and status = 'for_sale' and fill_asked_at is null)
    || ', its address a property key or nothing at all: ' || (not exists (select 1 from public.for_sale_homes where address ilike '%rbnosuburb%')) || '; ';
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (e3, 1, 'listed', '16 Rbopen Road', 'Rbvale', 600000, td - 9, 'Asking price');
  j := public.agent_for_sale_request(e3, array['16 Rbopen Road, Rbvale']);
  out := out || '(L) already on this appraisal: said so: ' || ((j->'already'->0->>'on_this')::boolean and jsonb_array_length(j->'asked') = 0) || '; ';
  -- the panel: waiting, no figures; a waiting home can't be used yet
  j := public.agent_for_sale_near(e1);
  select q2 into e from jsonb_array_elements(j->'rows') q2 where q2->>'id' = u14::text;
  out := out || '(L) the panel: here, new, waiting: ' || (e->>'near' = 'here' and (e->>'new')::boolean and e->>'fill' = 'waiting' and e->'fill_why' = 'null'::jsonb) || '; ';
  j := public.agent_comp_from_for_sale(e1, array[u14]);
  out := out || '(L) a waiting home can''t be used yet: ' || (jsonb_array_length(j->'comps') = 0 and j->'skipped'->0->>'why' = 'Its details are still loading'
    and exists (select 1 from public.for_sale_homes where id = u14 and status = 'offered')) || '; ';
  -- Claude's list: waiting addresses on draft or ready appraisals, oldest first; never one for an appraisal no longer being prepared
  j := public.agent_for_sale_request(e3, array['19 Rbarchived Road, Rbvale']); u19 := (j->'asked'->0->>'id')::uuid;
  update public.for_sale_homes set fill_asked_at = now() - interval '3 minutes' where id = u17;
  update public.for_sale_homes set fill_asked_at = now() - interval '2 minutes' where id = u14;
  update public.appraisal_views set status = 'archived' where id = e3;
  w := public.agent_for_sale_waiting();
  out := out || '(L) waiting: oldest first, with each one''s appraisal, never a sent or archived one''s: ' || (w = jsonb_build_array(
      jsonb_build_object('id', u17, 'address', '17 Rbshared Road', 'suburb', 'Rbvale', 'appraisal_id', e2),
      jsonb_build_object('id', u14, 'address', '14 Rbtype Street', 'suburb', 'Rbvale', 'appraisal_id', e1))) || '; ';
  update public.for_sale_homes set offered_for = e3, offered_for_more = array[e2, e1] where id = u17;
  out := out || '(L) waiting: an address offered for an archived appraisal is read for the next one still being prepared: '
    || (public.agent_for_sale_waiting()->0->>'appraisal_id' = e2::text) || '; ';
  update public.for_sale_homes set offered_for = e2, offered_for_more = array[e1] where id = u17;
  -- fill: refused plainly, nothing changed
  select md5(to_jsonb(h)::text) into x from public.for_sale_homes h where id = u14;
  ok := true;
  begin perform public.agent_for_sale_fill(u14, '{"price": 1}', 'homes'); ok := false; exception when others then ok := ok and sqlerrm = 'Say where the details came from: reinz or relab'; end;
  begin perform public.agent_for_sale_fill(u14, '[1]', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'The details must be written as fields'; end;
  begin perform public.agent_for_sale_fill(gen_random_uuid(), '{}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'That home isn''t on the list'; end;
  begin perform public.agent_for_sale_fill(u16, '{"price": 1}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'That home isn''t waiting for its details'; end;
  begin perform public.agent_for_sale_fill(u19, '{"price": 1}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Its appraisal isn''t being prepared any more, so its details aren''t needed'; end;
  begin perform public.agent_for_sale_fill(u14, '{"owner": "x"}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'That can''t be filled here'; end;
  begin perform public.agent_for_sale_fill(u14, '{"price": "lots"}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'The price must be a number'; end;
  begin perform public.agent_for_sale_fill(u14, '{"bedrooms": 99}', 'reinz'); ok := false; exception when others then ok := ok and sqlerrm = 'Bedrooms is out of range'; end;
  begin perform public.agent_for_sale_fill(u14, '{"listed_on": "17/12/2026"}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'The date listed must be a date written YYYY-MM-DD'; end;
  out := out || '(L) fill refused in plain words (the source, the shape, the home, waiting, its appraisal, a field, each figure), nothing changed: ' || (ok
    and (select md5(to_jsonb(h)::text) from public.for_sale_homes h where id = u14) = x) || '; ';
  -- an already-filed sale with the listing number Claude will read (at another address): the offered home is never marked with it
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '99 Rbelse Road', 'suburb', 'Rbfar', 'sold_on', (td - 1)::text, 'price', 690000, 'listing_id', 'RBL-T1'))));
  select id into sm from public.market_sales where listing_id = 'RBL-T1';
  -- Tim's correction (made on the row) is kept; every other figure filled from Relab
  j := public.agent_for_sale_save(u14, '{"price": 655000}');
  j := public.agent_for_sale_fill(u14, jsonb_build_object('method', 'Enquiries over', 'price', '$699,000', 'listed_on', (td - 12)::text, 'bedrooms', 3, 'bathrooms', 1.5, 'living_areas', 2,
    'floor_m2', 160, 'land_m2', '650', 'cv', 610000, 'agency', 'RB Realty', 'ad_text', 'RB words.', 'listing_id', 'RBL-T1', 'source_url', 'https://relab.co.nz/rb'), 'relab');
  out := out || '(L) fill: Tim''s corrected price kept, the rest filled: ' || (j->'kept' = '["price"]'::jsonb and j->'filled' @> '["method", "listed_on", "bedrooms", "bathrooms", "living_areas", "floor_m2", "land_m2", "cv", "agency", "ad_text", "source_url", "listing_id"]'::jsonb
    and not (j->'filled' @> '["price"]'::jsonb) and exists (select 1 from public.for_sale_homes where id = u14 and price = 655000 and method = 'Enquiries over' and listed_on = td - 12 and bedrooms = 3
      and bathrooms = 1.5 and living_areas = 2 and floor_m2 = 160 and land_m2 = 650 and cv = 610000 and agency = 'RB Realty' and ad_text = 'RB words.' and listing_id = 'RBL-T1'
      and source_url = 'https://relab.co.nz/rb' and source = 'relab' and gathered_at is not null)) || '; ';
  out := out || '(L) fill: each field marked Relab, the price still his, no longer waiting, still offered (never matched while offered): ' || exists (select 1 from public.for_sale_homes where id = u14
    and field_sources->'bedrooms'->>'source' = 'relab' and field_sources->'listing_id'->>'source' = 'relab' and field_sources->'price'->>'corrected' = 'true' and field_sources->'price'->>'source' = 'tim'
    and fill_asked_at is null and status = 'offered' and sale_id is null and offered_for = e1) || '; ';
  e := public.agent_for_sale_near(e1)->'rows'->0;
  out := out || '(L) the panel: New with its figures, waiting no more: ' || (e->>'id' = u14::text and (e->>'new')::boolean and e->'fill' = 'null'::jsonb and (e->>'price')::int = 655000 and (e->>'bedrooms')::int = 3) || '; ';
  out := out || '(L) no longer in Claude''s list: ' || (not (public.agent_for_sale_waiting() @> jsonb_build_array(jsonb_build_object('id', u14)))) || '; ';
  -- a second waiting address whose listing number another row has: filled, the number left off; a figure the list can't keep said plainly
  j := public.agent_for_sale_request(e1, array['20 Rbdup Road, Rbvale']); u20 := (j->'asked'->0->>'id')::uuid;
  j := public.agent_for_sale_fill(u20, '{"listing_id": "RBL-T1", "price": 500000}', 'reinz');
  out := out || '(L) a listing number another home has: left off, said so: ' || ((j->>'listing_id_left_off')::boolean and exists (select 1 from public.for_sale_homes where id = u20 and listing_id is null
    and price = 500000 and source = 'reinz' and field_sources->'price'->>'source' = 'reinz')) || '; ';
  out := out || '(L) a figure outside the list''s checks: said plainly: ' || ((select prosrc from pg_proc where proname = 'agent_for_sale_fill') ~ 'One of its figures is outside what the list can keep') || '; ';
  -- not found: marked, and the panel says so (with Claude's reason); asked again when Tim types it again
  j := public.agent_for_sale_fill(u17, '{"not_found": true, "why": "No current listing on Relab"}', 'relab');
  e := (select q2 from jsonb_array_elements(public.agent_for_sale_near(e2)->'rows') q2 where q2->>'id' = u17::text);
  out := out || '(L) not found: marked, said on the panel with why, no longer waiting: ' || ((j->>'not_found')::boolean and e->>'fill' = 'not_found' and e->>'fill_why' = 'No current listing on Relab'
    and exists (select 1 from public.for_sale_homes where id = u17 and fill_asked_at is null and status = 'offered' and field_sources->'fill'->>'not_found' = 'true')
    and not (public.agent_for_sale_waiting() @> jsonb_build_array(jsonb_build_object('id', u17)))) || '; ';
  j := public.agent_for_sale_request(e2, array['17 Rbshared Road, Rbvale']);
  out := out || '(L) typed again: asked again, not found cleared: ' || exists (select 1 from public.for_sale_homes where id = u17 and fill_asked_at is not null and not (field_sources ? 'fill')) || '; ';
  -- Type it in: a home for sale typed by hand at a waiting address joins that row, which is Tim's and waits no more
  j := public.agent_for_sale_request(e1, array['18 Rbhand Road, Rbvale']); u18 := (j->'asked'->0->>'id')::uuid;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method, source) values (e1, 5, 'listed', '18 Rbhand Road', 'Rbvale', 610000, td - 4, 'Asking price', 'tim');
  out := out || '(L) typed in by hand: the same row, for sale, waiting no more: ' || (exists (select 1 from public.for_sale_homes where id = u18 and status = 'for_sale' and fill_asked_at is null and offered_for is null and price = 610000)
    and exists (select 1 from public.appraisal_comps where appraisal_id = e1 and for_sale_id = u18)) || '; ';
  -- ticked: the filled home goes on e1 with its figures, and is matched sold by the sale already filed with its listing number
  j := public.agent_comp_from_for_sale(e1, array[u14]);
  out := out || '(L) Use these: on e1 with its figures (Tim''s price), then sold by the filed sale with its listing number: ' || (jsonb_array_length(j->'comps') = 1
    and exists (select 1 from public.appraisal_comps where appraisal_id = e1 and for_sale_id = u14 and status = 'listed' and price = 655000 and bedrooms = 3 and source = 'relab')
    and exists (select 1 from public.for_sale_homes where id = u14 and status = 'sold' and sale_id = sm and fill_asked_at is null)) || '; ';
  out := out || '(L) and Needs you offers the swap on e1: ' || (public.agent_for_sale_needs() @> jsonb_build_array(jsonb_build_object('for_sale_id', u14, 'appraisal_id', e1, 'sale_id', sm))) || '; ';
  out := out || '(L) nothing typed or loaded is a sale: ' || (not exists (select 1 from public.market_sales where address ilike any (array['%rbtype%', '%rbshared%', '%rbhand%', '%rbdup%']))) || '; ';
  -- ── (V) the fifth review's fixes ──
  -- (V3) typing addresses: a draft or ready appraisal only (presented and archived refused as sent is, nothing filed); ready allowed
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB e4', '9 Rbhome Street, Rbvale', 'Robin', 'ready', td, setup, '{}', '[]') returning id into e4;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB e5', '9 Rbhome Street, Rbvale', 'Robin', 'presented', td, setup, '{}', '[]') returning id into e5;
  ok := true;
  begin perform public.agent_for_sale_request(e5, array['30 Rbpresented Road, Rbvale']); ok := false; exception when others then ok := ok and sqlerrm = 'This appraisal isn''t being prepared any more. Make an updated version to add homes'; end;
  begin perform public.agent_for_sale_request(e3, array['30 Rbpresented Road, Rbvale']); ok := false; exception when others then ok := ok and sqlerrm = 'This appraisal isn''t being prepared any more. Make an updated version to add homes'; end;
  j := public.agent_for_sale_request(e4, array['31 Rbready Road, Rbvale']); v1 := (j->'asked'->0->>'id')::uuid;
  out := out || '(V3) typing refused unless draft or ready (presented, archived), nothing filed; ready allowed: ' || (ok and not exists (select 1 from public.for_sale_homes where address ilike '%rbpresented%')
    and exists (select 1 from public.for_sale_homes where id = v1 and offered_for = e4 and fill_asked_at is not null)) || '; ';
  -- (V4) a fill with nothing in it (no figure, a link alone, a method the wording guard drops, not_found false) is refused, nothing changed
  select md5(to_jsonb(h)::text) into x from public.for_sale_homes h where id = v1;
  ok := true;
  begin perform public.agent_for_sale_fill(v1, '{}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing was read for it: mark it not found instead'; end;
  begin perform public.agent_for_sale_fill(v1, '{"source_url": "https://relab.co.nz/rb"}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing was read for it: mark it not found instead'; end;
  begin perform public.agent_for_sale_fill(v1, '{"not_found": false}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing was read for it: mark it not found instead'; end;
  begin perform public.agent_for_sale_fill(v1, '{"price": null, "bedrooms": null}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing was read for it: mark it not found instead'; end;
  -- (V5) a listing date in the future: refused as on Tim's own save
  begin perform public.agent_for_sale_fill(v1, jsonb_build_object('price', 500000, 'listed_on', (td + 1)::text), 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'The date listed can''t be in the future'; end;
  out := out || '(V4, V5) fill refused: nothing read (empty, a link alone, not_found false, nulls), a listing date in the future; nothing changed: ' || (ok
    and (select md5(to_jsonb(h)::text) from public.for_sale_homes h where id = v1) = x) || '; ';
  j := public.agent_for_sale_fill(v1, jsonb_build_object('price', 500000, 'listed_on', td::text), 'relab');
  out := out || '(V5) today''s date is fine: ' || exists (select 1 from public.for_sale_homes where id = v1 and listed_on = td and fill_asked_at is null) || '; ';
  -- (V6) the source used is recorded and drawn: Loaded from Relab; not found names Relab when no reason is given
  e := (select q2 from jsonb_array_elements(public.agent_for_sale_near(e4)->'rows') q2 where q2->>'id' = v1::text);
  out := out || '(V6) loaded: fill_source relab, fill null (ready to tick): ' || (e->>'fill_source' = 'relab' and e->'fill' = 'null'::jsonb
    and exists (select 1 from public.for_sale_homes where id = v1 and field_sources->'fill' @> '{"source": "relab", "not_found": false}')) || '; ';
  j := public.agent_for_sale_request(e4, array['32 Rbnowhere Road, Rbvale']); v2 := (j->'asked'->0->>'id')::uuid;
  e := (select q2 from jsonb_array_elements(public.agent_for_sale_near(e4)->'rows') q2 where q2->>'id' = v2::text);
  out := out || '(V6) waiting: no source yet: ' || (e->>'fill' = 'waiting' and e->'fill_source' = 'null'::jsonb) || '; ';
  j := public.agent_for_sale_fill(v2, '{"not_found": true}', 'relab');
  e := (select q2 from jsonb_array_elements(public.agent_for_sale_near(e4)->'rows') q2 where q2->>'id' = v2::text);
  out := out || '(V6) not found with no reason: "Not found on Relab", from relab: ' || (j->>'why' = 'Not found on Relab' and e->>'fill' = 'not_found' and e->>'fill_why' = 'Not found on Relab'
    and e->>'fill_source' = 'relab') || '; ';
  -- (V10) typed again: one offered with its figures is reported as already there (offered), never back to waiting; offered here too
  j := public.agent_for_sale_request(e1, array['31 Rbready Road, Rbvale']);
  out := out || '(V10) typed again with its figures: already there, ready to tick, not waiting, offered here too: ' || (jsonb_array_length(j->'asked') = 0
    and j->'already'->0->>'id' = v1::text and (j->'already'->0->>'offered')::boolean and not (j->'already'->0->>'on_this')::boolean
    and exists (select 1 from public.for_sale_homes where id = v1 and status = 'offered' and fill_asked_at is null and price = 500000 and offered_for = e4 and offered_for_more = array[e1]
      and field_sources->'fill'->>'source' = 'relab')) || '; ';
  j := public.agent_for_sale_request(e4, array['31 Rbready Road, Rbvale']);
  out := out || '(V10) and on its own appraisal: already there, offered for it once: ' || ((j->'already'->0->>'offered')::boolean
    and exists (select 1 from public.for_sale_homes where id = v1 and offered_for = e4 and offered_for_more = array[e1] and fill_asked_at is null)) || '; ';
  -- (V7) Remove: refused plainly on a row with figures, a ticked one, one not offered for this appraisal; nothing changed
  ok := true;
  begin perform public.agent_for_sale_remove(e4, v1); ok := false; exception when others then ok := ok and sqlerrm = 'Only an address still loading, or not found, can be removed here'; end;
  begin perform public.agent_for_sale_remove(e1, u16); ok := false; exception when others then ok := ok and sqlerrm = 'It is on your For-sale list now. Mark it withdrawn there instead'; end;
  begin perform public.agent_for_sale_remove(e2, v2); ok := false; exception when others then ok := ok and sqlerrm = 'That home isn''t offered for this appraisal'; end;
  begin perform public.agent_for_sale_remove(e4, gen_random_uuid()); ok := false; exception when others then ok := ok and sqlerrm = 'That home isn''t on the list'; end;
  begin perform public.agent_for_sale_remove(gen_random_uuid(), v2); ok := false; exception when others then ok := ok and sqlerrm = 'Appraisal not found'; end;
  out := out || '(V7) Remove refused plainly (figures, ticked, another appraisal''s, gone): ' || (ok and exists (select 1 from public.for_sale_homes where id = v1 and status = 'offered')
    and exists (select 1 from public.for_sale_homes where id = v2 and status = 'offered')) || '; ';
  -- a not-found row offered for two appraisals: removed from one panel only
  j := public.agent_for_sale_request(e1, array['32 Rbnowhere Road, Rbvale']);   -- asked again, offered for e1 too
  update public.for_sale_homes set fill_asked_at = null, field_sources = field_sources || '{"fill": {"source": "relab", "not_found": true, "why": "Not found on Relab"}}' where id = v2;
  j := public.agent_for_sale_remove(e4, v2);
  out := out || '(V7) offered for another appraisal too: off this panel only: ' || (j->>'removed' = 'here' and exists (select 1 from public.for_sale_homes where id = v2 and status = 'offered'
      and offered_for = e1 and offered_for_more = '{}')
    and not exists (select 1 from jsonb_array_elements(public.agent_for_sale_near(e4)->'rows') q2 where q2->>'id' = v2::text)
    and exists (select 1 from jsonb_array_elements(public.agent_for_sale_near(e1)->'rows') q2 where q2->>'id' = v2::text)) || '; ';
  -- a waiting row (a pack's listing number on it) offered only here: withdrawn as Tim's removal, its listing number let go, off the
  -- panel, off Claude's list, never on the list page, never matched to a sale
  j := public.agent_for_sale_request(e4, array['33 Rbmistyped Road, Rbvale']); v3 := (j->'asked'->0->>'id')::uuid;
  update public.for_sale_homes set listing_id = 'RBL-V3' where id = v3;
  j := public.agent_for_sale_list('{"status":"all"}'); n := (j->>'total')::int; e := j->'counts';
  w := public.agent_for_sale_remove(e4, v3);
  j := public.agent_for_sale_list('{"status":"all"}');
  out := out || '(V7) Remove on a waiting row: withdrawn as Tim''s removal, its listing number let go: ' || (w->>'removed' = 'list' and exists (select 1 from public.for_sale_homes where id = v3
      and status = 'withdrawn' and listing_id is null and offered_for is null and fill_asked_at is null and field_sources->'withdrawn'->>'source' = 'tim' and field_sources->'withdrawn'->>'why' = 'removed')) || '; ';
  out := out || '(V7) off the panel and Claude''s list, never on the list page (counts unchanged): ' || (not exists (select 1 from jsonb_array_elements(public.agent_for_sale_near(e4)->'rows') q2 where q2->>'id' = v3::text)
    and not (public.agent_for_sale_waiting() @> jsonb_build_array(jsonb_build_object('id', v3))) and (j->>'total')::int = n and j->'counts' = e
    and not exists (select 1 from jsonb_array_elements(j->'rows') q2 where q2->>'id' = v3::text)) || '; ';
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('address', '33 Rbmistyped Road', 'suburb', 'Rbvale', 'sold_on', td::text, 'price', 600000, 'listing_id', 'RBL-V3'))));
  out := out || '(V7) a removed row is never matched to a sale: ' || exists (select 1 from public.for_sale_homes where id = v3 and status = 'withdrawn' and sale_id is null) || '; ';
  j := public.agent_for_sale_request(e4, array['33 Rbmistyped Road, Rbvale']); v4 := (j->'asked'->0->>'id')::uuid;
  out := out || '(V7) typed again after removing: a new waiting row: ' || (v4 is not null and v4 <> v3 and exists (select 1 from public.for_sale_homes where id = v4 and status = 'offered' and fill_asked_at is not null)) || '; ';
  ok := true;
  begin perform public.agent_for_sale_remove(e4, v3); ok := false; exception when others then ok := ok and sqlerrm = 'That address has been removed already'; end;
  out := out || '(V7) Remove twice: refused plainly: ' || ok || '; ';
  perform set_config('request.jwt.claims', '', true);
  ok := true;
  begin perform public.agent_for_sale_remove(e4, v4); ok := false; exception when others then ok := ok and sqlerrm = 'Agent only'; end;
  out := out || '(V7) Remove: not Tim refused; signed in yes, anon and public no, security definer: ' || (ok and has_function_privilege('authenticated', 'public.agent_for_sale_remove(uuid,uuid)', 'execute')
    and not has_function_privilege('anon', 'public.agent_for_sale_remove(uuid,uuid)', 'execute') and not has_function_privilege('public', 'public.agent_for_sale_remove(uuid,uuid)', 'execute')
    and (select prosecdef from pg_proc where oid = 'public.agent_for_sale_remove(uuid,uuid)'::regprocedure)) || '; ';
  -- ── (W) the sixth review's fixes ──
  perform set_config('request.jwt.claims', agent, true);
  -- (W4) a listing date more than 12 months ago is refused in plain words (an old listing never filed as current), nothing changed;
  -- 12 months ago to the day is fine
  j := public.agent_for_sale_request(e4, array['40 Rbold Road, Rbvale']); y1 := (j->'asked'->0->>'id')::uuid;
  select md5(to_jsonb(h)::text) into x from public.for_sale_homes h where id = y1;
  ok := y1 is not null;
  begin perform public.agent_for_sale_fill(y1, jsonb_build_object('price', 500000, 'listed_on', ((td - interval '12 months')::date - 1)::text), 'relab'); ok := false;
    exception when others then ok := ok and sqlerrm = 'The date listed is over 12 months ago, so it isn''t a current listing: mark it not found instead'; end;
  begin perform public.agent_for_sale_fill(y1, jsonb_build_object('bedrooms', 3, 'listed_on', (td - 800)::text), 'relab'); ok := false;
    exception when others then ok := ok and sqlerrm = 'The date listed is over 12 months ago, so it isn''t a current listing: mark it not found instead'; end;
  out := out || '(W4) a listing date over 12 months ago refused plainly, nothing changed: ' || (ok and (select md5(to_jsonb(h)::text) from public.for_sale_homes h where id = y1) = x) || '; ';
  begin j := public.agent_for_sale_fill(y1, jsonb_build_object('price', 500000, 'listed_on', ((td - interval '12 months')::date)::text), 'relab'); exception when others then j := null; end;
  out := out || '(W4) 12 months ago to the day is fine: ' || exists (select 1 from public.for_sale_homes where id = y1 and listed_on = (td - interval '12 months')::date
    and fill_asked_at is null and price = 500000) || '; ';
  -- (W6) a fill with only words (agency, method, ad text), a link or a listing number, and no number or date, is not "read": refused
  j := public.agent_for_sale_request(e4, array['41 Rbbare Road, Rbvale']); y2 := (j->'asked'->0->>'id')::uuid;
  select md5(to_jsonb(h)::text) into x from public.for_sale_homes h where id = y2;
  ok := y2 is not null;
  begin perform public.agent_for_sale_fill(y2, '{"agency": "RB Realty Ltd"}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing was read for it: mark it not found instead'; end;
  begin perform public.agent_for_sale_fill(y2, '{"method": "Enquiries over"}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing was read for it: mark it not found instead'; end;
  begin perform public.agent_for_sale_fill(y2, '{"listing_id": "RBL-W6"}', 'relab'); ok := false; exception when others then ok := ok and sqlerrm = 'Nothing was read for it: mark it not found instead'; end;
  begin perform public.agent_for_sale_fill(y2, '{"method": "Auction", "agency": "RB Realty Ltd", "ad_text": "RB words.", "listing_id": "RBL-W6", "source_url": "https://relab.co.nz/rb"}', 'relab'); ok := false;
    exception when others then ok := ok and sqlerrm = 'Nothing was read for it: mark it not found instead'; end;
  out := out || '(W6) only agency, only method, only a listing number, or words and a link with no number or date: refused, nothing changed: '
    || (ok and (select md5(to_jsonb(h)::text) from public.for_sale_homes h where id = y2) = x) || '; ';
  begin j := public.agent_for_sale_fill(y2, '{"method": "Auction", "agency": "RB Realty Ltd", "living_areas": 2}', 'relab'); exception when others then j := null; end;
  out := out || '(W6) one number with them is enough: ' || exists (select 1 from public.for_sale_homes where id = y2 and living_areas = 2 and method = 'Auction' and fill_asked_at is null) || '; ';
  -- (W5) typed again: an offered row with no figures at all (only words, as loaded before this fix) is asked for again, never "already
  -- here with its details"
  j := public.agent_for_sale_request(e4, array['42 Rbempty Road, Rbvale']); y3 := (j->'asked'->0->>'id')::uuid;
  update public.for_sale_homes set fill_asked_at = null, method = 'Auction', agency = 'RB Realty Ltd', listing_id = 'RBL-W5',
      field_sources = field_sources || '{"fill": {"source": "relab", "not_found": false}}' where id = y3;
  j := public.agent_for_sale_request(e1, array['42 Rbempty Road, Rbvale']);
  out := out || '(W5) typed again with no figures: asked again (known), not already there, offered here too: ' || coalesce(jsonb_array_length(j->'already') = 0
    and j->'asked'->0->>'id' = y3::text and (j->'asked'->0->>'known')::boolean
    and exists (select 1 from public.for_sale_homes where id = y3 and status = 'offered' and fill_asked_at is not null and not (field_sources ? 'fill') and offered_for = e4 and offered_for_more = array[e1]), false) || '; ';
  j := public.agent_for_sale_request(e1, array['31 Rbready Road, Rbvale']);
  out := out || '(W5) one with a figure still already there: ' || coalesce((j->'already'->0->>'offered')::boolean and jsonb_array_length(j->'asked') = 0, false) || '; ';
  -- (W7) Remove: only while the appraisal is being prepared (draft or ready), as typing, in its own words (to change its homes); nothing changed
  j := public.agent_for_sale_request(e4, array['43 Rbleft Road, Rbvale']); y4 := (j->'asked'->0->>'id')::uuid;
  select md5(to_jsonb(h)::text) into x from public.for_sale_homes h where id = y4;
  ok := y4 is not null;
  update public.appraisal_views set status = 'presented' where id = e4;
  begin perform public.agent_for_sale_remove(e4, y4); ok := false; exception when others then ok := ok and sqlerrm = 'This appraisal isn''t being prepared any more. Make an updated version to change its homes'; end;
  update public.appraisal_views set status = 'archived' where id = e4;
  begin perform public.agent_for_sale_remove(e4, y4); ok := false; exception when others then ok := ok and sqlerrm = 'This appraisal isn''t being prepared any more. Make an updated version to change its homes'; end;
  out := out || '(W7) Remove refused on a presented or archived appraisal, nothing changed: ' || (ok and (select md5(to_jsonb(h)::text) from public.for_sale_homes h where id = y4) = x) || '; ';
  update public.appraisal_views set status = 'ready' where id = e4;
  begin j := public.agent_for_sale_remove(e4, y4); exception when others then j := '{}'; end;
  out := out || '(W7) ready again: removed: ' || coalesce(j->>'removed' = 'list' and exists (select 1 from public.for_sale_homes where id = y4 and status = 'withdrawn'), false) || '; ';
  raise exception 'ROLLBACK %', out;
end $t$;
