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
     and p.proname not in ('agent_appraisal_new_version', 'for_sale_src', 'for_sale_photos', 'for_sale_json', 'appraisal_comp_for_sale', 'appraisal_media_for_sale', 'market_sales_for_sale',
       'agent_for_sale_list', 'agent_for_sale_near', 'agent_comp_from_for_sale', 'agent_for_sale_save', 'agent_for_sale_offer', 'agent_for_sale_needs', 'agent_comp_for_sale_swap', 'agent_comp_sold_seen');
  out := out || case when x = others_before then 'no other function changed; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  select md5(prosrc) into x from pg_proc where oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  out := out || 'sealing (appraisal_snapshot_build) byte for byte as before: ' || (x = build_before) || '; ';
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger
   where not tgisinternal and tgname not in ('appraisal_comps_b_forsale', 'appraisal_media_for_sale', 'market_sales_for_sale', 'for_sale_homes_touch');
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
      'public.agent_for_sale_save(uuid,jsonb)', 'public.agent_for_sale_offer(uuid,jsonb)', 'public.agent_for_sale_needs()', 'public.agent_comp_for_sale_swap(uuid)', 'public.agent_comp_sold_seen(uuid)']) f) || '; ';
  out := out || 'internals callable by nobody: ' || (select bool_and(not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'))
    from unnest(array['public.for_sale_src(text)', 'public.for_sale_photos(uuid)', 'public.for_sale_json(public.for_sale_homes)', 'public.appraisal_comp_for_sale()',
      'public.appraisal_media_for_sale()', 'public.market_sales_for_sale()']) f) || '; ';
  out := out || 'the sold trigger never writes market_sales: ' || ((select prosrc from pg_proc where proname = 'market_sales_for_sale') !~* 'update\s+public\.market_sales|insert\s+into\s+public\.market_sales|delete\s+from\s+public\.market_sales') || '; ';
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
  out := out || 'a correction and a note: ' || ((j->>'price')::int = 575000 and j->>'note' = 'RB private note' and j->'corrected' = '["price"]'::jsonb) || '; ';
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
  perform set_config('request.jwt.claims', '', true);
  raise exception 'ROLLBACK %', out;
end $t$;
