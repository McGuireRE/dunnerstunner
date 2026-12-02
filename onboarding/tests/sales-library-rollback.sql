-- Rollback test for migration 054 (SL1, the Sales library). Run with onboarding/tests/sales-library-rollback.js, which puts the whole
-- migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept.
-- Lower case reads as expected; CAPITALS mean something was wrong. Needs the stand-in chain to 053 (tests/appraisal-send-standin.sql
-- says how it is built, then 037 and 039 to 049, tests/priorities-standin.sql, 050, 051, tests/cron-standin.sql, 052 and 053; local
-- PostgreSQL only, never live). Invented data only (every name and address marked RB).
do $t$
declare out text := ''; x text; j jsonb; j2 jsonb; n int; n2 int; pid uuid; pid2 uuid; aid uuid; aid2 uuid; aid3 uuid; c3 uuid; sid uuid; sa uuid; sb_ uuid; sc uuid; sd uuid; se uuid;
  c1 uuid; c2 uuid; ct uuid; cs uuid; cx uuid; nid uuid; nid2 uuid; r record;
  td date := (now() at time zone 'Pacific/Auckland')::date;
  others_before text; build_before text; snaps_before text; comps_before text; sales_before text; trg_before text; pol_before text; past_before text; review_before jsonb;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-owner@example.com","role":"authenticated"}';
  body text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  batch jsonb;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  -- ── before 054, as on live: stored sales, property files, a sent appraisal and a draft whose comparables differ from REINZ ──
  insert into public.suburb_groups (name, suburbs, mode) values ('RB one area', array['Rbvale', 'Rbhill'], 'one_suburb');
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, floor_m2, land_m2, property_type, days_to_sell, source, source_ref, gathered_at) values
    ('Rbvale', td - 10, 600000, '12 Rbtest Street', 3, 1, 110, 600, 'House', 20, 'reinz', 'RB-S-1', now() - interval '10 days'),
    ('Rbhill', td - 20, 650000, '28 Rbfranklin Street, Rbhill', null, 2, 130, 700, 'house', 25, 'reinz', 'RB-S-2', now() - interval '10 days'),
    ('Rbvale', td - 30, 300000, '', 2, 1, null, null, 'section', null, 'reinz', null, now() - interval '10 days'),
    ('Rbvale', td - 35, 520000, '', 3, 1, null, null, '', null, 'reinz', null, now() - interval '10 days'),
    ('Rbvale', td - 500, 450000, '3 Rbold Lane', 2, 1, 90, 400, 'house', 40, 'reinz', 'RB-S-OLD', now() - interval '10 days');
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale, Dunedin 9010') returning id into pid;
  insert into public.properties (address) values ('12 Rbtest St, Rbvale') returning id into pid2;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB sent', '9 Rbhome Street, Rbvale, Dunedin 9010', 'Robin', 'draft', td, '{"v":1,"suburb":"Rbvale"}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  -- the sent appraisal's comparable: a Relab lookup that differs from REINZ ($610,000, 4 bedrooms)
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, bathrooms, floor_m2, land_m2, source, gathered_at)
    values (aid, 1, 'sold', '12 Rbtest Street, Rbvale', 'Rbvale', 610000, td - 10, 4, 1, 110, 600, 'relab', now() - interval '5 days') returning id into cs;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB draft', '9 Rbhome Street, Rbvale, Dunedin 9010', 'Robin', 'draft', td, '{"v":1,"suburb":"Rbhill"}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, bathrooms, floor_m2, land_m2, source, source_ref, gathered_at)
    values (aid2, 1, 'sold', '12 Rbtest Street, Rbvale', 'Rbvale', 600000, td - 10, 3, 1, 110, 600, 'reinz', 'RB-S-1', now() - interval '5 days') returning id into c1;
  -- Tim's hand-typed comparable (no source date): $665,000 and 3 bedrooms where REINZ says $650,000 and no bedrooms (the 28 Franklin case)
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, bathrooms, floor_m2, land_m2, source, method)
    values (aid2, 2, 'sold', '28 Rbfranklin Street, Rbhill', 'Rbhill', 665000, td - 20, 3, 2, 135, 700, 'tim', 'Private treaty') returning id into ct;
  -- a Relab lookup for a sale not in the store, and one Tim typed for a sale not in the store (no type: it would count as a home)
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, bathrooms, floor_m2, land_m2, source, gathered_at)
    values (aid2, 3, 'sold', '21 Rblookup Road, Rbvale', 'Rbvale', 700000, td - 40, 4, 2, 160, 800, 'relab', now() - interval '3 days') returning id into c2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, source)
    values (aid2, 4, 'sold', '5 Rbtyped Place, Rbhill', 'Rbhill', 90000, td - 15, 2, 'tim');
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', body);
  sid := (j->>'snapshot_id')::uuid;
  review_before := public.agent_market_sales_review();
  perform set_config('request.jwt.claims', '', true);

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_suburb_sales', 'agent_market_sales_review', 'agent_market_import');
  select md5(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) into build_before;
  select string_agg(to_jsonb(s)::text, '|' order by id) into snaps_before from public.appraisal_snapshots s;
  select string_agg(to_jsonb(c)::text, '|' order by id) into comps_before from public.appraisal_comps c;
  select string_agg(to_jsonb(s)::text, '|' order by id) into sales_before from public.market_sales s;
  select string_agg(v.id::text || '=' || coalesce(public.appraisal_suburb_sales(v.setup->>'suburb')::text, 'null'), '|' order by v.id) into past_before from public.appraisal_views v;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select string_agg(polrelid::regclass::text || '.' || polname || ':' || md5(coalesce(pg_get_expr(polqual, polrelid), '') || coalesce(pg_get_expr(polwithcheck, polrelid), '')), ',' order by polrelid::regclass::text, polname) into pol_before from pg_policy;

  $mig$__MIGRATION__$mig$;

  -- ── applying 054 changes nothing anyone sees ──
  select string_agg((to_jsonb(c) - 'sale_id')::text, '|' order by id) into x from public.appraisal_comps c;
  if x is distinct from comps_before or exists (select 1 from public.appraisal_comps where sale_id is not null) then out := out || 'A COMPARABLE CHANGED OR WAS LINKED; ';
  else out := out || 'every existing comparable, draft and sent, byte for byte the same and none linked (Tim''s typed $665,000 kept); '; end if;
  select string_agg((to_jsonb(s) - array['method', 'living_areas', 'listing_id', 'photos', 'photos_earlier', 'field_sources', 'from_comps', 'past_year_in', 'created_at', 'updated_at', 'addr_key'])::text, '|' order by id) into x
    from public.market_sales s where not s.from_comps;
  if x is distinct from sales_before then out := out || 'A STORED SALE CHANGED; '; else out := out || 'every stored sale unchanged (no comparable overwrote a REINZ figure or filled a blank); '; end if;
  select count(*) into n from public.market_sales where from_comps;
  if n = 2 and exists (select 1 from public.market_sales where from_comps and address = '21 Rblookup Road, Rbvale' and source = 'relab')
     and exists (select 1 from public.market_sales where from_comps and address = '5 Rbtyped Place, Rbhill' and source = 'tim') then
    out := out || 'the two lookups not in the store were filed, marked from a comparable; '; else out := out || 'FROM-COMPARABLE FILING WRONG: ' || n || '; '; end if;
  select string_agg(v.id::text || '=' || coalesce(public.appraisal_suburb_sales(v.setup->>'suburb')::text, 'null'), '|' order by v.id) into x from public.appraisal_views v;
  if x is distinct from past_before then out := out || 'THE PAST YEAR''S SALES CHANGED: ' || x || '; '; else out := out || 'every appraisal''s past-year sales the same, rows and all; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  if public.agent_market_sales_review() is distinct from review_before then out := out || 'THE MARKET FIGURES LIST CHANGED: ' || public.agent_market_sales_review()::text || '; ';
  else out := out || 'the Market figures list (rows, medians and the count stored) the same; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_suburb_sales', 'agent_market_sales_review', 'agent_market_import', 'sales_addr_fold', 'sales_suburb_norm', 'sales_key_of', 'sales_addr_key', 'sales_prop_key',
       'market_sales_keep', 'sales_library_read', 'sales_correct_set', 'sales_file', 'appraisal_comp_library', 'sales_sync_comps', 'agent_comp_from_sale', 'agent_sales_import',
       'agent_sales_library', 'agent_sale_get', 'agent_sale_correct', 'agent_sale_past_year', 'agent_property_note_add', 'agent_property_note_set', 'agent_property_note_remove',
       'storage_usage', 'storage_watch_check', 'agent_storage_watch', 'agent_storage_alert_seen', 'agent_storage_settings_save', 'sales_kind', 'sales_medians', 'agent_sales_medians', 'sales_export',
       'agent_sales_removed', 'agent_sale_restore');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged (the snapshot build and the guards included); '; end if;
  if md5(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> build_before then out := out || 'THE SNAPSHOT BUILD CHANGED; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal
     and tgname not in ('market_sales_touch', 'market_sales_keep', 'property_notes_touch', 'sale_corrections_touch', 'appraisal_comps_a_library');
  if x is distinct from trg_before then out := out || 'AN EXISTING TRIGGER CHANGED; '; else out := out || 'every existing trigger unchanged; '; end if;
  select string_agg(polrelid::regclass::text || '.' || polname || ':' || md5(coalesce(pg_get_expr(polqual, polrelid), '') || coalesce(pg_get_expr(polwithcheck, polrelid), '')), ',' order by polrelid::regclass::text, polname) into x
    from pg_policy where polname not in ('sale_corrections_agent_read', 'property_notes_agent_read', 'property_notes_private_tim_only', 'sales_library_agent_read', 'sales_library_agent_add',
      'storage_watch_settings_agent_read', 'storage_alerts_agent_read', 'sale_removals_agent_read');
  if x is distinct from pol_before then out := out || 'AN EXISTING POLICY CHANGED; '; else out := out || 'every existing policy unchanged; '; end if;
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED IN THE MIGRATION; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ' '), ''), ' ' order by p.proname) into x from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname in ('sales_library_read', 'sales_file', 'sales_sync_comps', 'sales_correct_set', 'storage_usage', 'agent_sales_import', 'agent_sale_correct', 'agent_market_import');
  if x = 'agent_market_import={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' agent_sale_correct={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' agent_sales_import={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' sales_correct_set={postgres=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' sales_file={postgres=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' sales_library_read={postgres=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' sales_sync_comps={postgres=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' storage_usage={postgres=X/postgres,service_role=X/postgres}/true/search_path=public, storage'
  then out := out || 'grants: Tim''s functions for authenticated, the internal ones for nobody, all security definer with a search path; '; else out := out || 'GRANTS WRONG: ' || coalesce(x, 'none') || '; '; end if;
  select string_agg(c.relname, ',' order by c.relname) into x from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
     and c.relname in ('sale_corrections', 'property_notes', 'storage_watch_settings', 'storage_alerts', 'sale_removals') and not c.relrowsecurity;
  if x is not null then out := out || 'RLS OFF ON ' || x || '; '; else out := out || 'Row Level Security on every new table; '; end if;

  -- ── the property key ──
  select string_agg(coalesce(public.sales_addr_key(a, s), 'null'), ' ; ' order by o) into x from (values
    (1, 'Unit B, 14 Rbex Street, Rbvale', 'Rbvale'), (2, 'Unit B, 14 Rbex Street, Rbhill', 'Rbhill'), (3, 'B/14 Rbex Street', 'Rbvale'),
    (4, '14 Rbex Street Rbvale', 'Rbvale'), (5, '14 Rbex Street, Rbvale', 'Rbvale'), (6, '14 Rbex St', 'Rbvale'),
    (7, '2/14 Rbex Street', 'Rbvale'), (8, 'Flat 2, 14 Rbex Road, Rbvale', 'Rbvale'), (9, '2/14 Rbex Rd', 'Rbvale'), (10, '14 Rbex Street', 'Saint Rbclair'), (11, '14 Rbex Street', 'St Rbclair'),
    (12, 'Flat 2/14 Rbex Street', 'Rbvale'), (13, 'Unit 2/14 Rbex Street, Rbvale', 'Rbvale'), (14, '123 Rbridge Road RD 2', 'Rbcoast'), (15, '123 Rbridge Road, RD 2', 'Rbcoast'),
    (16, '14A Rbex Street', 'Rbvale'), (17, '14 A Rbex Street', 'Rbvale'), (18, '14a Rbex Street', 'Rbvale'), (19, 'Lot 2 Rbex Street', 'Rbvale'), (20, 'Lot 3 Rbex Street', 'Rbvale')) t(o, a, s);
  if x = 'b/14 rbex st|rbvale ; b/14 rbex st|rbhill ; b/14 rbex st|rbvale ; 14 rbex st|rbvale ; 14 rbex st|rbvale ; 14 rbex st|rbvale ; 2/14 rbex st|rbvale ; 2/14 rbex rd|rbvale ; 2/14 rbex rd|rbvale ; 14 rbex st|st rbclair ; 14 rbex st|st rbclair'
      || ' ; 2/14 rbex st|rbvale ; 2/14 rbex st|rbvale ; 123 rbridge rd|rbcoast ; 123 rbridge rd|rbcoast ; 14a rbex st|rbvale ; 14a rbex st|rbvale ; 14a rbex st|rbvale ; lot2 rbex st|rbvale ; lot3 rbex st|rbvale'
     and public.sales_prop_key('123 Rbridge Road, RD 2, Rbcoast') = '123 rbridge rd|rbcoast' then
    out := out || 'keys: lettered units folded and kept apart by suburb, a suburb without a comma the same as with one, 2/14, Flat 2, 14 and Flat 2/14 the same, 14 apart from 2/14, RD 2 with or without a comma the same, 14A apart from 14 and written three ways the same, Lot 2 apart from Lot 3, Saint and St the same; ';
  else out := out || 'KEYS WRONG: ' || x || '; '; end if;
  select id into sa from public.market_sales where source_ref = 'RB-S-1';
  select id into sb_ from public.market_sales where source_ref = 'RB-S-2';
  select property_id into c2 from public.sales_library_read('tim', array[sa]);
  if c2 = pid2 then out := out || 'the sale links to the property file 12 Rbtest St, Rbvale; '; else out := out || 'PROPERTY LINK WRONG; '; end if;
  select id into c2 from public.appraisal_comps where appraisal_id = aid2 and position = 3;

  -- ── nobody but Tim ──
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  begin j := public.agent_sales_import('{"format":"mre.sales/1","sales":[]}'); out := out || 'A VENDOR IMPORTED; '; exception when others then out := out || 'vendor import: refused; '; end;
  begin j := public.agent_market_import('{"format":"mre.market/1"}'); out := out || 'A VENDOR IMPORTED MARKET FIGURES; '; exception when others then out := out || 'vendor market import: refused; '; end;
  begin j := public.agent_sale_get(sa); out := out || 'A VENDOR READ A SALE; '; exception when others then out := out || 'vendor sale read: refused; '; end;
  begin perform * from public.sales_library_read('tim'); out := out || 'A VENDOR CALLED THE READER; '; exception when others then out := out || 'the reader: not callable by a vendor; '; end;
  begin j := public.agent_storage_watch(); out := out || 'A VENDOR SAW STORAGE; '; exception when others then out := out || 'storage watch: refused; '; end;
  select count(*) into n from public.market_sales; if n > 0 then out := out || 'A VENDOR READS MARKET_SALES; '; end if;
  begin delete from public.market_sales; exception when others then null; end;
  execute 'reset role';
  if (select count(*) from public.market_sales) <> 7 then out := out || 'A VENDOR DELETED SALES; '; end if;
  begin delete from public.market_sales where id = sa; out := out || 'A SALE WAS DELETED WITHOUT TIM; '; exception when others then out := out || 'retention: nothing but Tim removes a sale; '; end;
  perform set_config('request.jwt.claims', agent, true);

  -- ── Tim writes a sale directly (the market_sales_agent policy, 034): the property key works for his role ──
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  begin
    insert into public.market_sales (suburb, sold_on, price, address, property_type, source) values ('Rbvale', td - 60, 410000, '61 Rbdirect Road', 'house', 'reinz');
    update public.market_sales set address = '62 Rbdirect Road' where address = '61 Rbdirect Road';
    out := out || 'Tim writes and changes a sale directly as himself (the key functions are his to call); ';
  exception when others then out := out || 'DIRECT WRITE REFUSED: ' || sqlerrm || '; '; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true);
  if (select addr_key from public.market_sales where address = '62 Rbdirect Road') = '62 rbdirect rd|rbvale' then out := out || 'its key follows the address; '; else out := out || 'DIRECT WRITE KEY WRONG; '; end if;

  -- ── from now on: a comparable's lookup only fills blanks; a figure Tim types is his correction ──
  update public.appraisal_comps set bedrooms = 5, living_areas = 2, gathered_at = now() where id = c1;   -- a REINZ pack says 5 bedrooms and 2 living areas
  select * into r from public.market_sales where id = sa;
  if r.bedrooms = 3 and r.living_areas = 2 and r.field_sources->'living_areas'->>'source' = 'reinz' and (select bedrooms from public.appraisal_comps where id = c1) = 5 then
    out := out || 'a lookup on a comparable fills the library''s blank (living areas) but never replaces its figure (still 3 bedrooms); the comparable keeps its own; ';
  else out := out || 'LOOKUP OVERWROTE: ' || to_jsonb(r)::text || '; '; end if;
  update public.appraisal_comps set days_to_sell = 30 where id = ct;   -- Tim changes only the days to sell on his comparable typed before 054
  j := public.agent_sale_get(sb_);
  if (j->>'days_to_sell')::int = 30 and not (j->'corrections' ? 'price') and not (j->'corrections' ? 'bedrooms') and (j->>'price')::int = 650000 then
    out := out || 'editing one figure on a typed comparable corrects only that figure (his $665,000 isn''t made a correction by it); ';
  else out := out || 'AN EDIT CORRECTED UNCHANGED FIGURES: ' || j::text || '; '; end if;
  update public.appraisal_comps set price = 668000, bedrooms = 4 where id = ct;   -- Tim types new figures on his comparable
  j := public.agent_sale_get(sb_);
  if (j->>'price')::int = 668000 and (j->>'bedrooms')::int = 4 and (j->'raw'->>'price')::int = 650000 and j->'corrections'->'price'->>'scope' = 'sale'
     and (select price from public.appraisal_comps where id = ct) = 668000 then
    out := out || 'figures Tim types on a comparable are his corrections (REINZ''s $650,000 kept beside them); ';
  else out := out || 'TYPED FIGURES NOT CORRECTIONS: ' || j::text || '; '; end if;

  -- ── the import: idempotent, with photos ──
  insert into storage.objects (bucket_id, name, metadata) values
    ('sales-library', 'sales/RB-L-10/1.jpg', '{"mimetype":"image/jpeg","size":200000}'), ('sales-library', 'sales/RB-L-10/2.jpg', '{"mimetype":"image/jpeg","size":210000}'),
    ('sales-library', 'sales/RB-L-10/3.webp', '{"mimetype":"image/webp","size":90000}'), ('sales-library', 'sales/RB-L-11/x.pdf', '{"mimetype":"application/pdf","size":9000}');
  batch := jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', (now() - interval '1 day')::text, 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-L-10', 'address', '12 Rbtest Street', 'suburb', 'Rbvale', 'sold_on', td - 10, 'price', 600000, 'method', 'Deadline sale', 'bedrooms', 3,
      'bathrooms', 1, 'floor_m2', 110, 'land_m2', 600, 'days_to_sell', 20, 'property_type', 'House',
      'photos', jsonb_build_array(jsonb_build_object('path', 'sales/RB-L-10/2.jpg', 'position', 2), jsonb_build_object('path', 'sales/RB-L-10/1.jpg', 'position', 1),
        jsonb_build_object('path', 'sales/RB-L-10/3.webp', 'position', 3), jsonb_build_object('path', 'sales/RB-L-10/missing.jpg', 'position', 4), jsonb_build_object('path', '../etc/x.jpg')),
      'photos_earlier', true),
    jsonb_build_object('listing_id', 'RB-L-11', 'address', '5 Rbnew Crescent', 'suburb', 'Rbhill', 'sold_on', td - 3, 'price', '$712,500', 'bedrooms', 4, 'property_type', 'House',
      'photos', jsonb_build_array(jsonb_build_object('path', 'sales/RB-L-11/x.pdf'))),
    jsonb_build_object('listing_id', 'RB-L-12', 'address', '1 Rbland Road', 'suburb', 'Rbvale', 'sold_on', td - 4, 'price', 250000, 'property_type', 'Residential section'),
    jsonb_build_object('address', 'no suburb or price'),
    jsonb_build_object('listing_id', 'RB-L-13', 'address', '2 Rbbad Road', 'suburb', 'Rbvale', 'sold_on', td - 4, 'price', 400000, 'living_areas', 1.5)));
  j := public.agent_sales_import(batch);
  if (j->>'added')::int = 2 and (j->>'updated')::int = 1 and jsonb_array_length(j->'skipped') = 2 and (j->'ids'->>0)::uuid = sa then
    out := out || 'import: 2 added, the stored sale matched by address and date and given its listing id, 2 skipped with reasons; ';
  else out := out || 'IMPORT WRONG: ' || j::text || '; '; end if;
  select * into r from public.market_sales where id = sa;
  if r.listing_id = 'RB-L-10' and r.method = 'Deadline sale' and r.photos = '[{"path":"sales/RB-L-10/1.jpg","position":1},{"path":"sales/RB-L-10/2.jpg","position":2},{"path":"sales/RB-L-10/3.webp","position":3}]'::jsonb
     and r.photos_earlier and r.field_sources->'method'->>'source' = 'reinz' and r.field_sources->'photos' is not null then
    out := out || 'photos in order, only those in storage under sales/, marked from an earlier listing; each field''s source and date kept; ';
  else out := out || 'IMPORTED SALE WRONG: ' || to_jsonb(r)::text || '; '; end if;
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.market_sales s;
  j := public.agent_sales_import(batch);
  if (j->>'added')::int = 0 and (j->>'updated')::int = 0 and (j->>'unchanged')::int = 3 and x = (select string_agg(to_jsonb(s)::text, '|' order by id) from public.market_sales s) then
    out := out || 'the same batch again: nothing added or changed (idempotent); '; else out := out || 'NOT IDEMPOTENT: ' || j::text || '; '; end if;

  -- ── Tim's correction wins over a re-import; a sale's own correction survives an import that would move its date ──
  j := public.agent_sale_correct(sa, 'bedrooms', '4', 'RB: a sleepout counted as a bedroom');
  if (j->>'bedrooms')::int = 4 and (j->'raw'->>'bedrooms')::int = 3 and j->'corrections'->'bedrooms'->>'scope' = 'property' then
    out := out || 'corrected: REINZ said 3, Tim said 4 (both kept, on the property); '; else out := out || 'CORRECTION WRONG: ' || j::text || '; '; end if;
  j := public.agent_sale_correct(sa, 'price', '615000');
  if (j->>'price')::int = 615000 and j->'corrections'->'price'->>'scope' = 'sale' and exists (select 1 from public.sale_corrections where field = 'price' and cleared_at is null and sale_id = sa) then
    out := out || 'a price correction is kept on the sale itself; '; else out := out || 'PRICE CORRECTION WRONG; '; end if;
  begin j := public.agent_sale_correct(sa, 'price', 'null'); out := out || 'A SALE LOST ITS PRICE; '; exception when others then out := out || 'a blank price: refused; '; end;
  begin j := public.agent_sale_correct(sa, 'bedrooms', '2.5'); out := out || 'HALF A BEDROOM; '; exception when others then out := out || 'half a bedroom: refused; '; end;
  begin j := public.agent_sale_correct(sa, 'id', '"x"'); out := out || 'A STRANGE FIELD WAS CORRECTED; '; exception when others then out := out || 'unknown field: refused; '; end;
  batch := jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now()::text, 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-L-10', 'address', 'RB a different address', 'suburb', 'Rbelsewhere', 'sold_on', td - 8, 'price', 605000, 'bedrooms', 3, 'land_m2', 612)));
  j := public.agent_sales_import(batch);
  j := public.agent_sale_get(sa);
  if (j->>'bedrooms')::int = 4 and (j->'raw'->>'bedrooms')::int = 3 and (j->>'price')::int = 615000 and (j->'raw'->>'price')::int = 605000 and (j->>'land_m2')::numeric = 612
     and j->>'address' = '12 Rbtest Street' and j->>'suburb' = 'Rbvale' and (j->>'sold_on')::date = td - 10 then
    out := out || 'a newer import updates REINZ''s values (price, land) but never Tim''s (4 bedrooms, $615,000), nor the address, suburb or date; ';
  else out := out || 'RE-IMPORT OVERWROTE: ' || j::text || '; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', (now() - interval '30 days')::text, 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-L-10', 'suburb', 'Rbvale', 'sold_on', td - 10, 'price', 590000))));
  if (select price from public.market_sales where id = sa) = 605000 then out := out || 'an older gathering never replaces a newer value; '; else out := out || 'OLDER GATHERING WON; '; end if;
  -- Tim can still correct the date himself, and his price stays with the sale
  j := public.agent_sale_correct(sa, 'sold_on', to_jsonb((td - 9)::text));
  if (j->>'sold_on')::date = td - 9 and (j->>'price')::int = 615000 then out := out || 'Tim corrects the date, and his price correction stays with the sale; '; else out := out || 'DATE CORRECTION LOST THE PRICE: ' || j::text || '; '; end if;
  j := public.agent_sale_correct(sa, 'sold_on', null);

  -- ── a fact about the home (Tim, 2 December 2026): the corrected sale and later sales, never an earlier one; a later correction takes over ──
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-H-A', 'address', '40 Rbreno Road', 'suburb', 'Rbhill', 'sold_on', td - 300, 'price', 400000, 'bedrooms', 2),
    jsonb_build_object('listing_id', 'RB-H-B', 'address', '40 Rbreno Rd, Rbhill', 'suburb', 'Rbhill', 'sold_on', td - 200, 'price', 500000, 'bedrooms', 2),
    jsonb_build_object('listing_id', 'RB-H-C', 'address', '40 Rbreno Road', 'suburb', 'Rbhill', 'sold_on', td - 100, 'price', 600000, 'bedrooms', 2))));
  perform public.agent_sale_correct((select id from public.market_sales where listing_id = 'RB-H-B'), 'bedrooms', '3');
  select string_agg(s.listing_id || '=' || coalesce(s.bedrooms::text, '-'), ' ' order by s.sold_on) into x from public.sales_library_read('tim') s where s.listing_id like 'RB-H-%';
  if x = 'RB-H-A=2 RB-H-B=3 RB-H-C=3' then out := out || 'a home fact corrected on one sale: that sale and the later one show it, the earlier one keeps its own; ';
  else out := out || 'HOME FACT SCOPE WRONG: ' || x || '; '; end if;
  perform public.agent_sale_correct((select id from public.market_sales where listing_id = 'RB-H-C'), 'bedrooms', '4');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-H-D', 'address', '40 Rbreno Road', 'suburb', 'Rbhill', 'sold_on', td - 5, 'price', 700000, 'bedrooms', 2))));
  select string_agg(s.listing_id || '=' || coalesce(s.bedrooms::text, '-'), ' ' order by s.sold_on) into x from public.sales_library_read('tim') s where s.listing_id like 'RB-H-%';
  if x = 'RB-H-A=2 RB-H-B=3 RB-H-C=4 RB-H-D=4' then out := out || 'a later correction takes over from its own sale onward (and a new later sale shows it); ';
  else out := out || 'LATER CORRECTION WRONG: ' || x || '; '; end if;
  perform public.agent_sale_correct((select id from public.market_sales where listing_id = 'RB-H-C'), 'bedrooms', null);
  select string_agg(s.listing_id || '=' || coalesce(s.bedrooms::text, '-'), ' ' order by s.sold_on) into x from public.sales_library_read('tim') s where s.listing_id like 'RB-H-%';
  if x = 'RB-H-A=2 RB-H-B=3 RB-H-C=3 RB-H-D=3' then out := out || 'clearing the later one: the earlier correction applies again from its sale on; ';
  else out := out || 'CLEARING THE LATER CORRECTION WRONG: ' || x || '; '; end if;

  -- ── every type collected (Tim, 2 December 2026); medians by kind for reports; appraisals still count homes only ──
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-M-1', 'address', '1 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 30, 'price', 500000, 'property_type', 'House'),
    jsonb_build_object('listing_id', 'RB-M-2', 'address', '2 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 31, 'price', 600000, 'property_type', 'Unit'),
    jsonb_build_object('listing_id', 'RB-M-3', 'address', '3 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 32, 'price', 700000, 'property_type', ''),
    jsonb_build_object('listing_id', 'RB-M-4', 'address', '4 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 33, 'price', 100000, 'property_type', 'House'),
    jsonb_build_object('listing_id', 'RB-M-5', 'address', '5 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 34, 'price', 200000, 'property_type', 'Residential section'),
    jsonb_build_object('listing_id', 'RB-M-6', 'address', '6 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 35, 'price', 250000, 'property_type', 'Bare land'),
    jsonb_build_object('listing_id', 'RB-M-7', 'address', '7 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 36, 'price', 900000, 'property_type', 'Lifestyle'),
    jsonb_build_object('listing_id', 'RB-M-8', 'address', '8 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 37, 'price', 1000000, 'property_type', 'Lifestyle block'),
    jsonb_build_object('listing_id', 'RB-M-9', 'address', '9 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 38, 'price', 1100000, 'property_type', 'lifestyle'),
    jsonb_build_object('listing_id', 'RB-M-10', 'address', '10 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 39, 'price', 800000, 'property_type', 'Commercial'),
    jsonb_build_object('listing_id', 'RB-M-11', 'address', '11 Rbmed Road', 'suburb', 'Rbmed', 'sold_on', td - 400, 'price', 50000, 'property_type', 'House'))));
  if (j->>'added')::int = 11 then out := out || 'every type is collected (houses, units, sections, bare land, lifestyle, commercial); '; else out := out || 'NOT EVERY TYPE COLLECTED: ' || j::text || '; '; end if;
  perform public.agent_market_sale_leave_out((select id from public.market_sales where listing_id = 'RB-M-4'), true);   -- a non-market transfer
  select string_agg(listing_id || '=' || kind, ' ' order by sold_on desc) into x from public.sales_library_read('tim') where listing_id like 'RB-M-%' and listing_id <> 'RB-M-11';
  if x = 'RB-M-1=home RB-M-2=home RB-M-3=home RB-M-4=home RB-M-5=section RB-M-6=section RB-M-7=lifestyle RB-M-8=lifestyle RB-M-9=lifestyle RB-M-10=other' then
    out := out || 'each sale carries its kind (a blank type a home, as 040); '; else out := out || 'KINDS WRONG: ' || x || '; '; end if;
  j := public.agent_sales_medians('{"suburb":"Rbmed"}');
  if (j->'kinds'->'home'->>'n')::int = 3 and (j->'kinds'->'home'->>'median')::int = 600000
     and (j->'kinds'->'section'->>'n')::int = 2 and j->'kinds'->'section'->'median' is null and jsonb_array_length(j->'kinds'->'section'->'sales') = 2
     and (j->'kinds'->'lifestyle'->>'n')::int = 3 and (j->'kinds'->'lifestyle'->>'median')::int = 1000000 and j->'kinds'->'lifestyle'->'sales' is null
     and (j->'kinds'->'other'->>'n')::int = 1 and j->'kinds'->'other'->'median' is null
     and jsonb_array_length(j->'non_market') = 1 and j->'non_market'->0->>'address' = '4 Rbmed Road' and (j->'non_market'->0->>'non_market')::boolean then
    out := out || 'medians by kind: homes $600,000 (the non-market transfer flagged and left out), two sections listed with no median, three lifestyle blocks $1,000,000, the commercial sale listed; ';
  else out := out || 'MEDIANS WRONG: ' || j::text || '; '; end if;
  if not exists (select 1 from jsonb_array_elements(public.appraisal_suburb_sales('Rbmed')->'rows') q where q->>'address' in ('5 Rbmed Road', '7 Rbmed Road', '10 Rbmed Road', '4 Rbmed Road'))
     and jsonb_array_length(public.appraisal_suburb_sales('Rbmed')->'rows') = 3 then out := out || 'appraisals still count homes only (30 November rule); '; else out := out || 'APPRAISALS COUNT OTHER KINDS; '; end if;
  j := public.agent_sales_library('{"type":"sections","q":"rbmed"}');
  if (j->>'total')::int = 2 and (select bool_and(q->>'kind' = 'section') from jsonb_array_elements(j->'rows') q) then out := out || 'the library filters by kind; '; else out := out || 'KIND FILTER WRONG: ' || j::text || '; '; end if;
  -- what the later DwellHub feed will send: corrected figures, no notes, found by when they changed
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, source_ref, gathered_at, created_at, updated_at)
    values ('Rbmed', td - 50, 450000, '50 Rbfeed Road', 2, 'house', 'reinz', 'RB-F-1', now() - interval '5 days', now() - interval '5 days', now() - interval '5 days') returning id into se;
  perform public.agent_property_note_add(se, 'RB private feed note.', 'private'); perform public.agent_property_note_add(se, 'RB visible feed note.', 'prospects');
  if not exists (select 1 from jsonb_array_elements(public.sales_export(now() - interval '1 day')) q where q->>'id' = se::text) then out := out || 'a sale unchanged since then is not in the feed; ';
  else out := out || 'UNCHANGED SALE IN THE FEED; '; end if;
  perform public.agent_sale_correct(se, 'bedrooms', '3');
  select q into j from jsonb_array_elements(public.sales_export(now() - interval '1 day')) q where q->>'id' = se::text;
  if (j->>'bedrooms')::int = 3 and not (j ? 'notes') and not (j ? 'raw') and not (j ? 'corrections') and position('feed note' in j::text) = 0 and j->>'kind' = 'home' and (j->>'changed_at')::timestamptz = now()
     and (select bool_and(updated_at is not null) from public.sale_corrections) then
    out := out || 'a correction puts the sale in the feed (corrections carry updated_at), with Tim''s figure and no notes; ';
  else out := out || 'FEED WRONG: ' || coalesce(j::text, 'missing') || '; '; end if;

  -- ── 034's market import, replaced: never the suburb, address or date of a stored sale; sources recorded; corrections kept ──
  j := public.agent_market_import(jsonb_build_object('format', 'mre.market/1', 'gathered_at', (now() + interval '1 minute')::text,
    'months', jsonb_build_array(jsonb_build_object('area', 'Rbvale', 'month', to_char(td, 'YYYY-MM'), 'median', 600000)),
    'sales', jsonb_build_array(jsonb_build_object('ref', 'RB-S-1', 'suburb', 'Rbhill', 'address', '99 Rbwrong Road', 'sold_on', td - 2, 'price', 606000, 'bedrooms', 3, 'days_to_sell', 22),
      jsonb_build_object('ref', 'RB-S-NEW', 'suburb', 'Rbvale', 'address', '8 Rbmarket Road', 'sold_on', td - 6, 'price', 555000, 'property_type', 'house'),
      jsonb_build_object('ref', 'RB-S-BAD', 'suburb', 'Rbvale'))));
  select * into r from public.market_sales where id = sa;
  if (select array_agg(k order by k) from jsonb_object_keys(j) k) = array['months_added', 'months_updated', 'sales_added', 'sales_updated', 'skipped'] and (j->>'months_added')::int = 1
     and (j->>'sales_added')::int = 1 and (j->>'sales_updated')::int = 1 and jsonb_array_length(j->'skipped') = 1
     and r.suburb = 'Rbvale' and r.address = '12 Rbtest Street' and r.sold_on = td - 10 and r.price = 606000 and r.days_to_sell = 22 and r.field_sources->'days_to_sell'->>'source' = 'reinz'
     and (public.agent_sale_get(sa)->>'price')::int = 615000 and jsonb_typeof(public.agent_sale_get(sa)->'corrections'->'bedrooms') = 'object' then
    out := out || 'the market import: same result shape; a stored sale''s suburb, address and date never change; sources recorded; Tim''s corrections kept; ';
  else out := out || 'MARKET IMPORT WRONG: ' || j::text || ' ' || to_jsonb(r)::text || '; '; end if;

  -- ── the reader applies corrections everywhere ──
  select * into r from public.appraisal_comps where id = c1;
  if r.bedrooms = 5 and r.price = 600000 and r.sale_id is null then out := out || 'an unlinked comparable keeps its own figures; '; else out := out || 'UNLINKED COMPARABLE CHANGED; '; end if;
  j := public.appraisal_suburb_sales('Rbvale');
  select r2 into j2 from jsonb_array_elements(j->'rows') r2 where r2->>'address' = '12 Rbtest Street';
  if (j2->>'bedrooms')::int = 4 and (j2->>'price')::int = 615000 and not exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' like '%Rbland%' or q->>'price' = '300000')
     and exists (select 1 from jsonb_array_elements(j->'rows') q where (q->>'price')::int = 668000) and not exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' like '%Rbold%')
     and not exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' like '%Rblookup%' or q->>'address' like '%Rbtyped%')
     and (select array_agg(k order by k) from jsonb_object_keys(j2) k) <@ array['address', 'bathrooms', 'bedrooms', 'days_to_sell', 'floor_m2', 'land_m2', 'price', 'sold_on', 'source', 'suburb'] then
    out := out || 'the past year''s sales: Tim''s figures (his typed $668,000 too), homes only, nothing older than a year, none filed from a comparable, the same keys; ';
  else out := out || 'PAST YEAR WRONG: ' || j::text || '; '; end if;
  -- Tim counts a sale filed from a comparable
  select id into se from public.market_sales where address = '21 Rblookup Road, Rbvale';
  j := public.agent_sale_past_year(se, true);
  if exists (select 1 from jsonb_array_elements(public.appraisal_suburb_sales('Rbvale')->'rows') q where q->>'address' = '21 Rblookup Road, Rbvale')
     and exists (select 1 from jsonb_array_elements(public.agent_market_sales_review()->'sales') q where q->>'id' = se::text) then
    out := out || 'a sale from a comparable counts once Tim includes it; '; else out := out || 'INCLUDE DIDN''T COUNT IT; '; end if;
  begin perform public.agent_sale_past_year(sa, true); out := out || 'A REINZ SALE TOOK THE SWITCH; '; exception when others then out := out || 'the switch is only for sales from comparables; '; end;
  j := public.agent_sale_correct(sb_, 'property_type', '"Lifestyle block"');
  if not exists (select 1 from jsonb_array_elements(public.appraisal_suburb_sales('Rbvale')->'rows') q where q->>'address' = '28 Rbfranklin Street, Rbhill') then
    out := out || 'type corrected to lifestyle: no longer counted as a home; '; else out := out || 'HOMES RULE IGNORES THE CORRECTION; '; end if;
  j := public.agent_sale_correct(sb_, 'property_type', null);
  if exists (select 1 from jsonb_array_elements(public.appraisal_suburb_sales('Rbvale')->'rows') q where q->>'address' = '28 Rbfranklin Street, Rbhill')
     and (select count(*) from public.sale_corrections where field = 'property_type' and cleared_at is null) = 0 and (select count(*) from public.sale_corrections where field = 'property_type') = 1 then
    out := out || 'clearing a correction: REINZ''s value shows again, the correction kept as cleared; '; else out := out || 'CLEARING WRONG; '; end if;
  perform public.agent_market_sale_leave_out(sb_, true);
  if not exists (select 1 from jsonb_array_elements(public.appraisal_suburb_sales('Rbvale')->'rows') q where q->>'address' = '28 Rbfranklin Street, Rbhill') then out := out || 'left out still leaves it out; ';
  else out := out || 'LEFT OUT IGNORED; '; end if;
  perform public.agent_market_sale_leave_out(sb_, false);
  -- picking from the library: the only way a comparable is linked
  select id into sc from public.market_sales where listing_id = 'RB-L-11';
  j := public.agent_comp_from_sale(aid2, sc); cx := (j->>'id')::uuid;
  select * into r from public.appraisal_comps where id = cx;
  if r.sale_id = sc and r.price = 712500 and r.bedrooms = 4 and r.address = '5 Rbnew Crescent' and r.suburb = 'Rbhill' and r.position = 5 then out := out || 'a comparable picked from the library takes its figures; ';
  else out := out || 'PICK WRONG: ' || to_jsonb(r)::text || '; '; end if;
  begin perform public.agent_comp_from_sale(aid2, sc); out := out || 'PICKED TWICE; '; exception when others then out := out || 'the same sale twice: refused; '; end;
  begin perform public.agent_comp_from_sale(aid, sc); out := out || 'PICKED ONTO A SENT APPRAISAL; '; exception when others then out := out || 'onto a sent appraisal: refused; '; end;
  j := public.agent_sale_correct(sc, 'bedrooms', '5');
  if (select bedrooms from public.appraisal_comps where id = cx) = 5 then out := out || 'a correction reaches the linked comparable; '; else out := out || 'LINKED COMPARABLE NOT CORRECTED; '; end if;
  -- the sealed copy never changes; a new Send draws what the live page draws
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'the sealed copy unchanged after corrections and imports; '; end if;
  select (to_jsonb(c) - 'sale_id')::text into x from public.appraisal_comps c where c.id = cs;
  if position(x in comps_before) = 0 then out := out || 'THE SENT COMPARABLE CHANGED; '; else out := out || 'the sent appraisal''s comparable unchanged ($610,000); '; end if;
  j := public.appraisal_snapshot_build(aid2, null);
  select q into j2 from jsonb_array_elements(j->'content'->'comps') q where (q->>'id')::uuid = cx;
  if (j2->>'bedrooms')::int = 5 and j->'content'->'suburbSales' = public.appraisal_suburb_sales('Rbhill') and j->'content'->'suburbSales'->'rows' = public.agent_appraisal_suburb_sales(aid2)->'rows' then
    out := out || 'a new Send seals what the live page draws; ';
  else out := out || 'SEND AND LIVE PAGE DIFFER; '; end if;

  -- ── notes by audience; a blank address filled by an import carries its notes and corrections ──
  j := public.agent_property_note_add(sa, 'RB private: the vendor was in a hurry.', 'private'); nid := (j->>'id')::uuid;
  j := public.agent_property_note_add(sa, 'RB visible: new roof in 2025.', 'prospects'); nid2 := (j->>'id')::uuid;
  begin perform public.agent_property_note_add(sa, 'x', 'everyone'); out := out || 'A STRANGE AUDIENCE; '; exception when others then out := out || 'audience must be private or prospects; '; end;
  select notes into j from public.sales_library_read('prospects') where id = sa;
  select notes into j2 from public.sales_library_read('tim') where id = sa;
  if jsonb_array_length(j) = 1 and j->0->>'body' = 'RB visible: new roof in 2025.' and jsonb_array_length(j2) = 2 then out := out || 'prospects get the visible note only; Tim both; '; else out := out || 'NOTES BY AUDIENCE WRONG; '; end if;
  if (select corrections from public.sales_library_read('prospects') where id = sa) = '{}'::jsonb and (select raw from public.sales_library_read('prospects') where id = sa) = '{}'::jsonb then
    out := out || 'prospects get no corrections or REINZ values; '; else out := out || 'PROSPECTS SEE CORRECTIONS; '; end if;
  select id into sd from public.market_sales where address = '' and price = 520000;
  perform public.agent_property_note_add(sd, 'RB note before the address was known.', 'prospects');
  perform public.agent_sale_correct(sd, 'bedrooms', '4'); perform public.agent_sale_correct(sd, 'price', '525000');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', now()::text, 'sales', jsonb_build_array(
    jsonb_build_object('address', '', 'suburb', 'Rbvale', 'sold_on', td - 35, 'price', 520000, 'listing_id', 'RB-L-30'))));
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', now()::text, 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-L-30', 'address', '30 Rbfilled Road', 'suburb', 'Rbvale', 'sold_on', td - 35, 'price', 520000))));
  j := public.agent_sale_get(sd);
  if j->>'address' = '30 Rbfilled Road' and j->>'prop_key' = '30 rbfilled rd|rbvale' and (j->>'bedrooms')::int = 4 and (j->>'price')::int = 525000 and jsonb_array_length(j->'notes') = 1
     and not exists (select 1 from public.property_notes where prop_key like 'sale:%') then
    out := out || 'an address filled by an import: the sale''s notes and corrections move with it to the property''s key; ';
  else out := out || 'NOTES OR CORRECTIONS LOST WITH THE ADDRESS: ' || j::text || '; '; end if;
  -- the property's next sale shows its notes and the home's corrections, not the first sale's price
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-L-20', 'address', '12 Rbtest St, Rbvale', 'suburb', 'Rbvale', 'sold_on', td - 1, 'price', 650000, 'bedrooms', 3))));
  sd := (j->'ids'->>0)::uuid;
  j := public.agent_sale_get(sd);
  if jsonb_array_length(j->'notes') = 2 and (j->>'bedrooms')::int = 4 and (j->>'price')::int = 650000 then
    out := out || 'the property''s next sale shows its notes and the home''s corrections, but not the first sale''s price; '; else out := out || 'NEXT SALE WRONG: ' || j::text || '; '; end if;
  -- removed by Tim, let back in and filed again: the property's corrections and notes, and the sale's own price correction, apply again
  perform public.agent_sale_correct(sd, 'price', '655000');
  delete from public.market_sales where id = sd;
  perform public.agent_sale_restore((select id from public.sale_removals where sale_id = sd));   -- Tim lets it back in
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-L-20', 'address', '12 Rbtest Street', 'suburb', 'Rbvale', 'sold_on', td - 1, 'price', 650000, 'bedrooms', 3))));
  j := public.agent_sale_get((j->'ids'->>0)::uuid);
  if (j->>'bedrooms')::int = 4 and jsonb_array_length(j->'notes') = 2 and (j->>'price')::int = 655000 then out := out || 'a sale removed and imported again: its corrections and notes still apply; '; else out := out || 'CORRECTIONS LOST WITH THE SALE: ' || j::text || '; '; end if;
  j := public.agent_property_note_set(nid2, null, 'private');
  if jsonb_array_length((select notes from public.sales_library_read('prospects') where id = sa)) = 0 then out := out || 'a note made private leaves the prospects'' view; '; else out := out || 'NOTE STILL VISIBLE; '; end if;
  j := public.agent_property_note_set(nid2, null, 'prospects');
  j := public.agent_property_note_remove(nid);
  if (select removed_at is not null from public.property_notes where id = nid) and jsonb_array_length((select notes from public.sales_library_read('tim') where id = sa)) = 1 then
    out := out || 'a removed note is kept, marked removed, and no longer shown; '; else out := out || 'NOTE REMOVAL WRONG; '; end if;
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  select count(*) into n from public.property_notes;
  if n = 0 then out := out || 'a vendor reads no notes; '; else out := out || 'A VENDOR READ NOTES; '; end if;
  begin perform public.agent_property_note_add(sa, 'RB', 'private'); out := out || 'A VENDOR ADDED A NOTE; '; exception when others then out := out || 'vendor notes: refused; '; end;
  begin insert into public.property_notes (prop_key, body, created_by) values ('x', 'RB', 'x'); out := out || 'A VENDOR WROTE THE TABLE; '; exception when others then out := out || 'the notes table: no direct write; '; end;
  execute 'reset role';
  create policy rb_everyone on public.property_notes for select to authenticated using (true);
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  select string_agg(distinct audience, ',') into x from public.property_notes where removed_at is null;
  execute 'reset role';
  drop policy rb_everyone on public.property_notes;
  if x = 'prospects' then out := out || 'with a policy letting everyone read notes, a vendor still sees only visible ones (the restrictive policy); ';
  else out := out || 'PRIVATE NOTE READ UNDER AN OPEN POLICY: ' || coalesce(x, 'none') || '; '; end if;
  perform set_config('request.jwt.claims', agent, true);

  -- ── Tim removes a sale that is a comparable on a draft: it stays removed, and the comparable keeps its figures ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB draft 3', '9 Rbhome Street, Rbvale, Dunedin 9010', 'Robin', 'draft', td, '{"v":1,"suburb":"Rbhill"}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid3;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, source, gathered_at)
    values (aid3, 1, 'sold', '5 Rbnew Crescent', 'Rbhill', 712500, td - 3, 4, 'relab', now()) returning id into c3;
  select count(*) into n from public.market_sales;
  select to_jsonb(c) - 'sale_id' - 'updated_at' into j from public.appraisal_comps c where c.id = cx;
  delete from public.market_sales where id = sc;
  select count(*) into n2 from public.market_sales;
  if n2 = n - 1 and not exists (select 1 from public.market_sales where listing_id = 'RB-L-11' or address = '5 Rbnew Crescent')
     and (select sale_id from public.appraisal_comps where id = cx) is null and (select to_jsonb(c) - 'sale_id' - 'updated_at' from public.appraisal_comps c where c.id = cx) = j then
    out := out || 'a removed sale stays removed (not filed back by its comparable), and the comparable keeps its own figures; ';
  else out := out || 'REMOVED SALE CAME BACK OR THE COMPARABLE CHANGED; '; end if;
  update public.appraisal_comps set days_to_sell = 12 where id = cx;    -- the comparable that was linked, edited after the removal
  update public.appraisal_comps set bedrooms = 5 where id = c3;         -- a Relab lookup for the same sale on another draft, edited
  update public.appraisal_comps set price = 712600, source = 'tim' where id = c3;   -- and typed over by Tim
  if not exists (select 1 from public.market_sales where listing_id = 'RB-L-11' or addr_key = '5 rbnew cres|rbhill') then
    out := out || 'edits on the unlinked comparable and on another draft''s lookup leave the removed sale gone; ';
  else out := out || 'A REMOVED SALE WAS FILED BACK BY A COMPARABLE; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-L-11', 'address', '5 Rbnew Crescent', 'suburb', 'Rbhill', 'sold_on', td - 3, 'price', 712500))));
  j2 := public.agent_market_import(jsonb_build_object('format', 'mre.market/1', 'sales', jsonb_build_array(jsonb_build_object('address', '5 Rbnew Crescent', 'suburb', 'Rbhill', 'sold_on', td - 3, 'price', 712500))));
  if (j->>'added')::int = 0 and j->'skipped'->0->>'why' like 'You removed this sale%' and (j2->>'sales_added')::int = 0 and jsonb_array_length(j2->'skipped') = 1
     and not exists (select 1 from public.market_sales where addr_key = '5 rbnew cres|rbhill') then
    out := out || 'an import (either kind) respects the removal and says why; '; else out := out || 'AN IMPORT BROUGHT A REMOVED SALE BACK: ' || j::text || j2::text || '; '; end if;
  j := public.agent_sales_removed();
  perform public.agent_sale_restore((select (q->>'id')::uuid from jsonb_array_elements(j) q where q->>'address' = '5 Rbnew Crescent'));
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-L-11', 'address', '5 Rbnew Crescent', 'suburb', 'Rbhill', 'sold_on', td - 3, 'price', 712500))));
  if (j->>'added')::int = 1 and jsonb_array_length(public.agent_sales_removed()) = (select count(*) from public.sale_removals where restored_at is null) then
    out := out || 'once Tim lets it back in, the next import files it again; '; else out := out || 'RESTORE DIDN''T WORK: ' || j::text || '; '; end if;
  -- a sale that is a comparable on a sent appraisal is kept
  j := public.agent_comp_from_sale(aid2, sa);
  j := public.agent_appraisal_send(aid2, array['rb-owner@example.com'], 'Your appraisal: RB', body);
  begin delete from public.market_sales where id = sa; out := out || 'A SENT APPRAISAL''S SALE WAS DELETED; '; exception when others then out := out || 'a sale on a sent appraisal: kept; '; end;

  -- ── storage watch ──
  j := public.agent_storage_watch();
  if j->>'plan' = 'Supabase Pro' and (j->'database'->>'limit')::bigint = 8589934592 and (j->'storage'->>'limit')::bigint = 107374182400 and (j->>'alert_pct')::int = 80 and jsonb_array_length(j->'alerts') = 0 then
    out := out || 'storage watch: Pro plan limits by default (8 GB database, 100 GB files), 80%, no alert; '; else out := out || 'STORAGE DEFAULTS WRONG: ' || j::text || '; '; end if;
  j := public.storage_watch_check();
  if jsonb_array_length(j->'raised') = 0 then out := out || 'well under: no alert; '; else out := out || 'ALERT TOO EARLY; '; end if;
  update public.storage_watch_settings set storage_limit_bytes = ceil((j->'storage'->>'used')::numeric / 0.85)::bigint, db_limit_bytes = 1099511627776;
  j := public.storage_watch_check();
  select * into r from public.storage_alerts where kind = 'storage' and seen_at is null;
  if j->'raised' = '["storage"]'::jsonb and r.pct between 84 and 86 then out := out || 'over 80%: a storage alert; '; else out := out || 'NO ALERT AT 85%: ' || j::text || '; '; end if;
  j := public.storage_watch_check();
  if jsonb_array_length(j->'raised') = 0 and (select count(*) from public.storage_alerts) = 1 then out := out || 'checked again: one alert, not two; '; else out := out || 'DUPLICATE ALERT; '; end if;
  update public.storage_watch_settings set storage_limit_bytes = ceil((j->'storage'->>'used')::numeric / 0.79)::bigint;
  delete from public.storage_alerts;
  j := public.storage_watch_check();
  if jsonb_array_length(j->'raised') = 0 then out := out || 'at 79%: no alert; '; else out := out || 'ALERT AT 79%; '; end if;
  update public.storage_watch_settings set db_limit_bytes = ceil(pg_database_size(current_database())::numeric / 0.80)::bigint;
  j := public.storage_watch_check();
  if j->'raised' = '["database"]'::jsonb then out := out || 'database at 80%: an alert; '; else out := out || 'NO DATABASE ALERT AT 80%: ' || j::text || '; '; end if;
  j := public.agent_storage_watch();
  j := public.agent_storage_alert_seen((j->'alerts'->0->>'id')::uuid);
  if jsonb_array_length(public.agent_storage_watch()->'alerts') = 0 then out := out || 'Tim ticks it Done; '; else out := out || 'DONE DIDN''T CLEAR; '; end if;
  j := public.storage_watch_check();
  if jsonb_array_length(j->'raised') = 0 then out := out || 'still over after Done: not raised again the same week; '; else out := out || 'RAISED AGAIN AT ONCE; '; end if;
  update public.storage_alerts set raised_at = raised_at - interval '8 days';
  j := public.storage_watch_check();
  if j->'raised' = '["database"]'::jsonb then out := out || 'a week on and still over: raised again; '; else out := out || 'NOT RAISED A WEEK ON: ' || j::text || '; '; end if;
  j := public.agent_storage_settings_save(null, 16, null, 75);
  if (j->'database'->>'limit')::bigint = 17179869184 and (j->>'alert_pct')::int = 75 then out := out || 'Tim can change the limits; '; else out := out || 'SETTINGS SAVE WRONG; '; end if;
  select count(*) into n from cron.job where jobname = 'storage-watch' and command = 'select public.storage_watch_check()' and schedule = '41 19 * * *';
  if n = 1 then out := out || 'the daily job is scheduled, database only; '; else out := out || 'NO DAILY JOB; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
