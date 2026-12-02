-- Rollback test for migration 054 (SL1, the Sales library). Run with onboarding/tests/sales-library-rollback.js, which puts the whole
-- migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept.
-- Lower case reads as expected; CAPITALS mean something was wrong. Needs the stand-in chain to 053 (tests/appraisal-send-standin.sql
-- says how it is built, then 037 and 039 to 049, tests/priorities-standin.sql, 050, 051, tests/cron-standin.sql, 052 and 053; local
-- PostgreSQL only, never live). Invented data only (every name and address marked RB).
do $t$
declare out text := ''; x text; j jsonb; j2 jsonb; n int; pid uuid; pid2 uuid; aid uuid; aid2 uuid; sid uuid; sa uuid; sb_ uuid; sc uuid; sd uuid; c1 uuid; c2 uuid; cs uuid; nid uuid; nid2 uuid;
  td date := (now() at time zone 'Pacific/Auckland')::date; r record;
  others_before text; build_before text; snaps_before text; sent_comp_before text; sales_before text; trg_before text; pol_before text; sig_before text;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-owner@example.com","role":"authenticated"}';
  body text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  batch jsonb;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  -- ── before 054, as on live: stored sales, a property on file, a sent appraisal with a comparable, and a draft with two ──
  insert into public.suburb_groups (name, suburbs, mode) values ('RB one area', array['Rbvale', 'Rbhill'], 'one_suburb');
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, bathrooms, floor_m2, land_m2, property_type, days_to_sell, source, source_ref, gathered_at) values
    ('Rbvale', td - 10, 600000, '12 Rbtest Street', 3, 1, 110, 600, 'House', 20, 'reinz', 'RB-S-1', now() - interval '10 days'),
    ('Rbhill', td - 20, 640000, '7 Rbhill Road, Rbhill', 3, 2, 130, 700, 'house', 25, 'reinz', 'RB-S-2', now() - interval '10 days'),
    ('Rbvale', td - 30, 300000, '', 2, 1, null, null, 'section', null, 'reinz', null, now() - interval '10 days'),
    ('Rbvale', td - 500, 450000, '3 Rbold Lane', 2, 1, 90, 400, 'house', 40, 'reinz', 'RB-S-OLD', now() - interval '10 days');
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale, Dunedin 9010') returning id into pid;
  insert into public.properties (address) values ('12 Rbtest St, Rbvale') returning id into pid2;   -- a property file for a sale's address
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB sent', '9 Rbhome Street, Rbvale, Dunedin 9010', 'Robin', 'draft', td, '{"v":1,"suburb":"Rbvale"}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, bathrooms, floor_m2, land_m2, source, source_ref, gathered_at)
    values (aid, 1, 'sold', '12 Rbtest Street, Rbvale', 'Rbvale', 600000, td - 10, 3, 1, 110, 600, 'reinz', 'RB-S-1', now() - interval '5 days') returning id into cs;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB draft', '9 Rbhome Street, Rbvale, Dunedin 9010', 'Robin', 'draft', td, '{"v":1,"suburb":"Rbvale"}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, bathrooms, floor_m2, land_m2, source, source_ref, gathered_at)
    values (aid2, 1, 'sold', '12 Rbtest Street, Rbvale', 'Rbvale', 600000, td - 10, 3, 1, 110, 600, 'reinz', 'RB-S-1', now() - interval '5 days') returning id into c1;
  -- a Relab lookup for a sale not in the store yet (an older lookup kept on one appraisal)
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms, bathrooms, floor_m2, land_m2, source, gathered_at)
    values (aid2, 2, 'sold', '21 Rblookup Road, Rbvale', 'Rbvale', 700000, td - 40, 4, 2, 160, 800, 'relab', now() - interval '3 days') returning id into c2;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', body);
  sid := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);

  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_suburb_sales', 'agent_market_sales_review');
  select md5(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) into build_before;
  select string_agg(to_jsonb(s)::text, '|' order by id) into snaps_before from public.appraisal_snapshots s;
  select to_jsonb(c)::text into sent_comp_before from public.appraisal_comps c where c.id = cs;
  select string_agg(to_jsonb(s)::text, '|' order by id) into sales_before from public.market_sales s;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select string_agg(polrelid::regclass::text || '.' || polname || ':' || md5(coalesce(pg_get_expr(polqual, polrelid), '') || coalesce(pg_get_expr(polwithcheck, polrelid), '')), ',' order by polrelid::regclass::text, polname) into pol_before from pg_policy;
  select md5(string_agg(to_jsonb(s)::text, '|' order by id)) into sig_before from public.appraisal_snapshots s;

  $mig$__MIGRATION__$mig$;

  -- ── nothing already there changed ──
  if (select count(*) from public.market_sales) = 5 then out := out || 'the older lookup on the draft (21 Rblookup Road) went into the library, nothing else added; ';
  else out := out || 'LIBRARY COUNT WRONG: ' || (select count(*) from public.market_sales) || '; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_suburb_sales', 'agent_market_sales_review', 'sales_key_of', 'sales_addr_key', 'sales_prop_key', 'market_sales_keep', 'sales_library_read', 'sales_file',
       'appraisal_comp_library', 'sales_sync_comps', 'agent_comp_from_sale', 'agent_sales_import', 'agent_sales_library', 'agent_sale_get', 'agent_sale_correct',
       'agent_property_note_add', 'agent_property_note_set', 'agent_property_note_remove', 'storage_usage', 'storage_watch_check', 'agent_storage_watch', 'agent_storage_alert_seen', 'agent_storage_settings_save');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged (the snapshot build and the guards included); '; end if;
  if md5(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure)) <> build_before then out := out || 'THE SNAPSHOT BUILD CHANGED; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal
     and tgname not in ('market_sales_touch', 'market_sales_keep', 'property_notes_touch', 'appraisal_comps_a_library');
  if x is distinct from trg_before then out := out || 'AN EXISTING TRIGGER CHANGED; '; else out := out || 'every existing trigger unchanged; '; end if;
  select string_agg(polrelid::regclass::text || '.' || polname || ':' || md5(coalesce(pg_get_expr(polqual, polrelid), '') || coalesce(pg_get_expr(polwithcheck, polrelid), '')), ',' order by polrelid::regclass::text, polname) into x
    from pg_policy where polname not in ('sale_corrections_agent_read', 'property_notes_agent_read', 'property_notes_private_tim_only', 'sales_library_agent_read', 'sales_library_agent_add',
      'storage_watch_settings_agent_read', 'storage_alerts_agent_read');
  if x is distinct from pol_before then out := out || 'AN EXISTING POLICY CHANGED; '; else out := out || 'every existing policy unchanged; '; end if;
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED IN THE MIGRATION; '; else out := out || 'sealed copies unchanged by the migration; '; end if;
  select to_jsonb(c)::text into x from public.appraisal_comps c where c.id = cs;
  if (x::jsonb - 'sale_id') is distinct from sent_comp_before::jsonb or (x::jsonb->>'sale_id') is not null then out := out || 'THE SENT COMPARABLE CHANGED; '; else out := out || 'the sent comparable unchanged and unlinked; '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ' '), ''), ' ' order by p.proname) into x from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname in ('sales_library_read', 'sales_file', 'sales_sync_comps', 'storage_usage', 'storage_watch_check', 'agent_sales_import', 'agent_sale_correct', 'agent_storage_watch');
  if x = 'agent_sale_correct={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' agent_sales_import={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' agent_storage_watch={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' sales_file={postgres=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' sales_library_read={postgres=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' sales_sync_comps={postgres=X/postgres,service_role=X/postgres}/true/search_path=public'
      || ' storage_usage={postgres=X/postgres,service_role=X/postgres}/true/search_path=public, storage'
      || ' storage_watch_check={postgres=X/postgres,service_role=X/postgres}/true/search_path=public'
  then out := out || 'grants: Tim''s functions for authenticated, the internal ones for nobody, all security definer with a search path; '; else out := out || 'GRANTS WRONG: ' || coalesce(x, 'none') || '; '; end if;
  select string_agg(c.relname, ',' order by c.relname) into x from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
     and c.relname in ('sale_corrections', 'property_notes', 'storage_watch_settings', 'storage_alerts') and not c.relrowsecurity;
  if x is not null then out := out || 'RLS OFF ON ' || x || '; '; else out := out || 'Row Level Security on every new table; '; end if;

  -- ── the property key and the Property record ──
  select addr_key into x from public.market_sales where source_ref = 'RB-S-1';
  if x = '12 rbtest st|rbvale' then out := out || 'property key from the address and suburb (Street as st); '; else out := out || 'KEY WRONG: ' || coalesce(x, 'null') || '; '; end if;
  select property_id into c2 from public.sales_library_read('tim') where source_ref = 'RB-S-1';
  if c2 = pid2 then out := out || 'the sale links to the property file 12 Rbtest St, Rbvale; '; else out := out || 'PROPERTY LINK WRONG; '; end if;
  select id into c2 from public.appraisal_comps where appraisal_id = aid2 and position = 2;

  -- ── the draft's comparables were filed and linked ──
  select count(*) into n from public.appraisal_comps where appraisal_id = aid2 and sale_id is not null;
  select ms.source into x from public.market_sales ms join public.appraisal_comps c on c.sale_id = ms.id where c.id = c2;
  if n = 2 and x = 'relab' and (select sale_id from public.appraisal_comps where id = c1) = (select id from public.market_sales where source_ref = 'RB-S-1') then
    out := out || 'the draft''s comparables are linked: the REINZ one to its stored sale, the Relab lookup to a new library sale (source relab); ';
  else out := out || 'COMPARABLES NOT LINKED: ' || n || ' ' || coalesce(x, '') || '; '; end if;
  select id into sa from public.market_sales where source_ref = 'RB-S-1';

  -- ── nobody but Tim ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  begin j := public.agent_sales_import('{"format":"mre.sales/1","sales":[]}'); out := out || 'A VENDOR IMPORTED; '; exception when others then out := out || 'vendor import: refused; '; end;
  begin j := public.agent_sale_get(sa); out := out || 'A VENDOR READ A SALE; '; exception when others then out := out || 'vendor sale read: refused; '; end;
  begin perform * from public.sales_library_read('tim'); out := out || 'A VENDOR CALLED THE READER; '; exception when others then out := out || 'the reader: not callable by a vendor; '; end;
  begin j := public.agent_storage_watch(); out := out || 'A VENDOR SAW STORAGE; '; exception when others then out := out || 'storage watch: refused; '; end;
  select count(*) into n from public.market_sales; if n > 0 then out := out || 'A VENDOR READS MARKET_SALES; '; end if;
  begin delete from public.market_sales; exception when others then null; end;
  execute 'reset role';
  if (select count(*) from public.market_sales) <> 5 then out := out || 'A VENDOR DELETED SALES; '; end if;
  execute 'set local role anon'; perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  begin perform public.agent_sale_get(sa); out := out || 'ANON READ A SALE; '; exception when others then out := out || 'anon: refused; '; end;
  execute 'reset role';
  -- no job, import or other function removes a sale
  begin delete from public.market_sales where id = sa; out := out || 'A SALE WAS DELETED WITHOUT TIM; '; exception when others then out := out || 'retention: nothing but Tim removes a sale; '; end;

  -- ── the import: idempotent, with photos ──
  insert into storage.objects (bucket_id, name, metadata) values
    ('sales-library', 'sales/RB-L-10/1.jpg', '{"mimetype":"image/jpeg","size":200000}'), ('sales-library', 'sales/RB-L-10/2.jpg', '{"mimetype":"image/jpeg","size":210000}'),
    ('sales-library', 'sales/RB-L-10/3.webp', '{"mimetype":"image/webp","size":90000}'), ('sales-library', 'sales/RB-L-11/x.pdf', '{"mimetype":"application/pdf","size":9000}');
  batch := jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', (now() - interval '1 day')::text, 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-L-10', 'address', '12 Rbtest Street', 'suburb', 'Rbvale', 'sold_on', td - 10, 'price', 600000, 'method', 'Deadline sale', 'bedrooms', 3,
      'bathrooms', 1, 'living_areas', 2, 'floor_m2', 110, 'land_m2', 600, 'days_to_sell', 20, 'property_type', 'House',
      'photos', jsonb_build_array(jsonb_build_object('path', 'sales/RB-L-10/2.jpg', 'position', 2), jsonb_build_object('path', 'sales/RB-L-10/1.jpg', 'position', 1),
        jsonb_build_object('path', 'sales/RB-L-10/3.webp', 'position', 3), jsonb_build_object('path', 'sales/RB-L-10/missing.jpg', 'position', 4), jsonb_build_object('path', '../etc/x.jpg')),
      'photos_earlier', true),
    jsonb_build_object('listing_id', 'RB-L-11', 'address', '5 Rbnew Crescent', 'suburb', 'Rbhill', 'sold_on', td - 3, 'price', '$712,500', 'bedrooms', 4, 'property_type', 'House',
      'photos', jsonb_build_array(jsonb_build_object('path', 'sales/RB-L-11/x.pdf'))),
    jsonb_build_object('listing_id', 'RB-L-12', 'address', '1 Rbland Road', 'suburb', 'Rbvale', 'sold_on', td - 4, 'price', 250000, 'property_type', 'Residential section'),
    jsonb_build_object('address', 'no suburb or price'),
    jsonb_build_object('listing_id', 'RB-L-13', 'address', '2 Rbbad Road', 'suburb', 'Rbvale', 'sold_on', td - 4, 'price', 400000, 'living_areas', 1.5)));
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_sales_import(batch);
  if (j->>'added')::int = 2 and (j->>'updated')::int = 1 and jsonb_array_length(j->'skipped') = 2 and (j->'ids'->>0)::uuid = sa then
    out := out || 'import: 2 added, the stored sale matched by address and date and given its listing id, 2 skipped with reasons; ';
  else out := out || 'IMPORT WRONG: ' || j::text || '; '; end if;
  select * into r from public.market_sales where id = sa;
  if r.listing_id = 'RB-L-10' and r.method = 'Deadline sale' and r.living_areas = 2 and r.photos = '[{"path":"sales/RB-L-10/1.jpg","position":1},{"path":"sales/RB-L-10/2.jpg","position":2},{"path":"sales/RB-L-10/3.webp","position":3}]'::jsonb
     and r.photos_earlier and r.field_sources->'living_areas'->>'source' = 'reinz' and r.field_sources->'photos' is not null then
    out := out || 'photos in order, only those in storage under sales/, marked from an earlier listing; each field''s source and date kept; ';
  else out := out || 'IMPORTED SALE WRONG: ' || to_jsonb(r)::text || '; '; end if;
  if (select photos from public.market_sales where listing_id = 'RB-L-11') = '[]'::jsonb and (select price from public.market_sales where listing_id = 'RB-L-11') = 712500 then
    out := out || 'a PDF is never a photo; a price written $712,500 read; '; else out := out || 'RB-L-11 WRONG; '; end if;
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.market_sales s;
  j := public.agent_sales_import(batch);
  if (j->>'added')::int = 0 and (j->>'updated')::int = 0 and (j->>'unchanged')::int = 3 and x = (select string_agg(to_jsonb(s)::text, '|' order by id) from public.market_sales s) then
    out := out || 'the same batch again: nothing added or changed (idempotent); '; else out := out || 'NOT IDEMPOTENT: ' || j::text || '; '; end if;

  -- ── Tim's correction wins over a re-import, and lives on the property ──
  j := public.agent_sale_correct(sa, 'bedrooms', '4', 'RB: a sleepout counted as a bedroom');
  if (j->>'bedrooms')::int = 4 and (j->'raw'->>'bedrooms')::int = 3 and j->'corrections'->'bedrooms'->>'scope' = 'property' then
    out := out || 'corrected: REINZ said 3, Tim said 4 (both kept, on the property); '; else out := out || 'CORRECTION WRONG: ' || j::text || '; '; end if;
  j := public.agent_sale_correct(sa, 'price', '615000');
  if (j->>'price')::int = 615000 and j->'corrections'->'price'->>'scope' = 'sale' then out := out || 'a price correction is for this sale; '; else out := out || 'PRICE CORRECTION WRONG; '; end if;
  begin j := public.agent_sale_correct(sa, 'price', 'null'); out := out || 'A SALE LOST ITS PRICE; '; exception when others then out := out || 'a blank price: refused; '; end;
  begin j := public.agent_sale_correct(sa, 'bedrooms', '2.5'); out := out || 'HALF A BEDROOM; '; exception when others then out := out || 'half a bedroom: refused; '; end;
  begin j := public.agent_sale_correct(sa, 'id', '"x"'); out := out || 'A STRANGE FIELD WAS CORRECTED; '; exception when others then out := out || 'unknown field: refused; '; end;
  batch := jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', now()::text, 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-L-10', 'address', '12 Rbtest Street', 'suburb', 'Rbvale', 'sold_on', td - 10, 'price', 605000, 'bedrooms', 3, 'land_m2', 612, 'address', 'RB a different address')));
  j := public.agent_sales_import(batch);
  j := public.agent_sale_get(sa);
  if (j->>'bedrooms')::int = 4 and (j->'raw'->>'bedrooms')::int = 3 and (j->>'price')::int = 615000 and (j->'raw'->>'price')::int = 605000 and (j->>'land_m2')::numeric = 612
     and j->>'address' = '12 Rbtest Street' then
    out := out || 'a newer import updates REINZ''s values (price 605,000, land 612) but never Tim''s (still 4 bedrooms, $615,000), nor the address; ';
  else out := out || 'RE-IMPORT OVERWROTE: ' || j::text || '; '; end if;
  -- an older gathering never replaces a newer one
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', (now() - interval '30 days')::text, 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-L-10', 'suburb', 'Rbvale', 'sold_on', td - 10, 'price', 590000))));
  if (select price from public.market_sales where id = sa) = 605000 then out := out || 'an older gathering never replaces a newer value; '; else out := out || 'OLDER GATHERING WON; '; end if;

  -- ── the reader applies corrections everywhere ──
  select * into r from public.appraisal_comps where id = c1;
  if r.bedrooms = 4 and r.price = 615000 and r.land_m2 = 612 and r.living_areas = 2 and r.method = 'Deadline sale' then out := out || 'the linked comparable on the draft follows (4 bedrooms, $615,000, land 612, 2 living areas); ';
  else out := out || 'COMPARABLE NOT CORRECTED: ' || to_jsonb(r)::text || '; '; end if;
  j := public.appraisal_suburb_sales('Rbvale');
  select r2 into j2 from jsonb_array_elements(j->'rows') r2 where r2->>'address' = '12 Rbtest Street';
  if (j2->>'bedrooms')::int = 4 and (j2->>'price')::int = 615000 and not exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' like '%Rbland%' or q->>'price' = '300000')
     and exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' = '7 Rbhill Road, Rbhill') and not exists (select 1 from jsonb_array_elements(j->'rows') q where q->>'address' like '%Rbold%')
     and (select array_agg(k order by k) from jsonb_object_keys(j2) k) <@ array['address', 'bathrooms', 'bedrooms', 'days_to_sell', 'floor_m2', 'land_m2', 'price', 'sold_on', 'source', 'suburb'] then
    out := out || 'the past year''s sales: Tim''s figures, homes only (no section), the joined suburb, nothing older than a year, the same keys as before; ';
  else out := out || 'PAST YEAR WRONG: ' || j::text || '; '; end if;
  j := public.agent_market_sales_review();
  if exists (select 1 from jsonb_array_elements(j->'sales') q where q->>'id' = sa::text and (q->>'price')::int = 615000 and (q->>'corrected')::boolean) then
    out := out || 'the Market figures list reads corrected figures and says so; '; else out := out || 'REVIEW NOT CORRECTED; '; end if;
  -- a sale's type corrected to a section leaves the past year's homes
  select id into sb_ from public.market_sales where source_ref = 'RB-S-2';
  j := public.agent_sale_correct(sb_, 'property_type', '"Lifestyle block"');
  if not exists (select 1 from jsonb_array_elements(public.appraisal_suburb_sales('Rbvale')->'rows') q where q->>'address' = '7 Rbhill Road, Rbhill') then
    out := out || 'type corrected to lifestyle: no longer counted as a home; '; else out := out || 'HOMES RULE IGNORES THE CORRECTION; '; end if;
  j := public.agent_sale_correct(sb_, 'property_type', null);
  if exists (select 1 from jsonb_array_elements(public.appraisal_suburb_sales('Rbvale')->'rows') q where q->>'address' = '7 Rbhill Road, Rbhill')
     and (select count(*) from public.sale_corrections where field = 'property_type' and cleared_at is null) = 0 and (select count(*) from public.sale_corrections where field = 'property_type') = 1 then
    out := out || 'clearing a correction: REINZ''s value shows again, the correction kept as cleared; '; else out := out || 'CLEARING WRONG; '; end if;
  -- left out still works through the reader
  perform public.agent_market_sale_leave_out(sb_, true);
  if not exists (select 1 from jsonb_array_elements(public.appraisal_suburb_sales('Rbvale')->'rows') q where q->>'address' = '7 Rbhill Road, Rbhill') then out := out || 'left out still leaves it out; ';
  else out := out || 'LEFT OUT IGNORED; '; end if;
  perform public.agent_market_sale_leave_out(sb_, false);
  -- picking from the library
  select id into sc from public.market_sales where listing_id = 'RB-L-11';
  j := public.agent_comp_from_sale(aid2, sc);
  select * into r from public.appraisal_comps where id = (j->>'id')::uuid;
  if r.sale_id = sc and r.price = 712500 and r.bedrooms = 4 and r.address = '5 Rbnew Crescent' and r.suburb = 'Rbhill' and r.position = 3 then out := out || 'a comparable picked from the library takes its figures; ';
  else out := out || 'PICK WRONG: ' || to_jsonb(r)::text || '; '; end if;
  begin perform public.agent_comp_from_sale(aid2, sc); out := out || 'PICKED TWICE; '; exception when others then out := out || 'the same sale twice: refused; '; end;
  begin perform public.agent_comp_from_sale(aid, sc); out := out || 'PICKED ONTO A SENT APPRAISAL; '; exception when others then out := out || 'onto a sent appraisal: refused; '; end;
  -- a newer comparables pack for a linked comparable files its newer figures into the library first
  j := public.agent_comps_import(aid2, jsonb_build_object('format', 'mre.comps/1', 'source', 'reinz', 'gathered_at', (now() + interval '1 minute')::text,
    'comps', jsonb_build_array(jsonb_build_object('address', '5 Rbnew Crescent', 'suburb', 'Rbhill', 'sold_on', td - 3, 'price', 712500, 'bathrooms', 2, 'ref', 'RB-C-11'))));
  if (select bathrooms from public.market_sales where id = sc) = 2 and (select bathrooms from public.appraisal_comps where sale_id = sc and appraisal_id = aid2) = 2 then
    out := out || 'a newer pack''s figures reach the library and the comparable; '; else out := out || 'PACK FIGURES LOST: ' || j::text || '; '; end if;
  -- the sealed copy never changes; a new Send draws what the live page draws
  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'the sealed copy unchanged after corrections and imports; '; end if;
  select to_jsonb(c)::text into x from public.appraisal_comps c where c.id = cs;
  if (x::jsonb - 'sale_id') is distinct from sent_comp_before::jsonb then out := out || 'THE SENT COMPARABLE CHANGED; '; else out := out || 'the sent appraisal''s comparable unchanged ($600,000, 3 bedrooms); '; end if;
  j := public.appraisal_snapshot_build(aid2, null);
  select q into j2 from jsonb_array_elements(j->'content'->'comps') q where (q->>'id')::uuid = c1;
  if (j2->>'bedrooms')::int = 4 and (j2->>'price')::int = 615000 and j->'content'->'suburbSales' = public.appraisal_suburb_sales('Rbvale')
     and j->'content'->'suburbSales'->'rows' = public.agent_appraisal_suburb_sales(aid2)->'rows' then
    out := out || 'a new Send seals what the live page draws (the corrected comparable and the same past-year sales); ';
  else out := out || 'SEND AND LIVE PAGE DIFFER; '; end if;

  -- ── notes by audience ──
  j := public.agent_property_note_add(sa, 'RB private: the vendor was in a hurry.', 'private'); nid := (j->>'id')::uuid;
  j := public.agent_property_note_add(sa, 'RB visible: new roof in 2025.', 'prospects'); nid2 := (j->>'id')::uuid;
  begin perform public.agent_property_note_add(sa, 'x', 'everyone'); out := out || 'A STRANGE AUDIENCE; '; exception when others then out := out || 'audience must be private or prospects; '; end;
  select notes into j from public.sales_library_read('prospects') where id = sa;
  select notes into j2 from public.sales_library_read('tim') where id = sa;
  if jsonb_array_length(j) = 1 and j->0->>'body' = 'RB visible: new roof in 2025.' and jsonb_array_length(j2) = 2 then out := out || 'prospects get the visible note only; Tim both; '; else out := out || 'NOTES BY AUDIENCE WRONG; '; end if;
  if (select corrections from public.sales_library_read('prospects') where id = sa) = '{}'::jsonb and (select raw from public.sales_library_read('prospects') where id = sa) = '{}'::jsonb then
    out := out || 'prospects get no corrections or REINZ values, only the figures; '; else out := out || 'PROSPECTS SEE CORRECTIONS; '; end if;
  -- the same property in another sale shows the notes (a later sale of 12 Rbtest Street)
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-L-20', 'address', '12 Rbtest St, Rbvale', 'suburb', 'Rbvale', 'sold_on', td - 1, 'price', 650000, 'bedrooms', 3))));
  sd := (j->'ids'->>0)::uuid;
  j := public.agent_sale_get(sd);
  if jsonb_array_length(j->'notes') = 2 and (j->>'bedrooms')::int = 4 and (j->>'price')::int = 650000 then
    out := out || 'the property''s next sale shows its notes and the home''s corrections (4 bedrooms), but not the first sale''s price; '; else out := out || 'NEXT SALE WRONG: ' || j::text || '; '; end if;
  -- removing the sale keeps the property's corrections and notes; filed again, they apply again
  delete from public.market_sales where id = sd;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-L-20', 'address', '12 Rbtest Street', 'suburb', 'Rbvale', 'sold_on', td - 1, 'price', 650000, 'bedrooms', 3))));
  j := public.agent_sale_get((j->'ids'->>0)::uuid);
  if (j->>'bedrooms')::int = 4 and jsonb_array_length(j->'notes') = 2 then out := out || 'a sale removed and imported again: the property''s corrections and notes still apply; '; else out := out || 'CORRECTIONS LOST WITH THE SALE; '; end if;
  j := public.agent_property_note_set(nid2, null, 'private');
  if jsonb_array_length((select notes from public.sales_library_read('prospects') where id = sa)) = 0 then out := out || 'a note made private leaves the prospects'' view; '; else out := out || 'NOTE STILL VISIBLE; '; end if;
  j := public.agent_property_note_set(nid2, null, 'prospects');
  j := public.agent_property_note_remove(nid);
  if (select removed_at is not null from public.property_notes where id = nid) and jsonb_array_length((select notes from public.sales_library_read('tim') where id = sa)) = 1 then
    out := out || 'a removed note is kept, marked removed, and no longer shown; '; else out := out || 'NOTE REMOVAL WRONG; '; end if;
  execute 'reset role';
  -- a vendor can never read a private note, even of their own property
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  select count(*) into n from public.property_notes;
  if n = 0 then out := out || 'a vendor reads no notes; '; else out := out || 'A VENDOR READ NOTES; '; end if;
  begin perform public.agent_property_note_add(sa, 'RB', 'private'); out := out || 'A VENDOR ADDED A NOTE; '; exception when others then out := out || 'vendor notes: refused; '; end;
  begin insert into public.property_notes (prop_key, body, created_by) values ('x', 'RB', 'x'); out := out || 'A VENDOR WROTE THE TABLE; '; exception when others then out := out || 'the notes table: no direct write; '; end;
  execute 'reset role';
  -- the restrictive policy: even with a permissive policy for everyone, a private note stays Tim's
  create policy rb_everyone on public.property_notes for select to authenticated using (true);
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  select string_agg(audience, ',' order by audience) into x from public.property_notes where removed_at is null;
  execute 'reset role';
  drop policy rb_everyone on public.property_notes;
  if x = 'prospects' then out := out || 'with a policy letting everyone read notes, a vendor still sees only the visible one (the restrictive policy); ';
  else out := out || 'PRIVATE NOTE READ UNDER AN OPEN POLICY: ' || coalesce(x, 'none') || '; '; end if;

  -- ── storage watch ──
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_storage_watch();
  if j->>'plan' = 'Supabase Pro' and (j->'database'->>'limit')::bigint = 8589934592 and (j->'storage'->>'limit')::bigint = 107374182400 and (j->>'alert_pct')::int = 80 and jsonb_array_length(j->'alerts') = 0 then
    out := out || 'storage watch: Pro plan limits by default (8 GB database, 100 GB files), 80%, no alert; '; else out := out || 'STORAGE DEFAULTS WRONG: ' || j::text || '; '; end if;
  execute 'reset role';
  j := public.storage_watch_check();
  if jsonb_array_length(j->'raised') = 0 then out := out || 'well under: no alert; '; else out := out || 'ALERT TOO EARLY; '; end if;
  -- the files limit set so the stored files are 85% of it (and the database limit far above)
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
  perform set_config('request.jwt.claims', agent, true);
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
  execute 'reset role';
  select count(*) into n from cron.job where jobname = 'storage-watch' and command = 'select public.storage_watch_check()' and schedule = '41 19 * * *';
  if n = 1 then out := out || 'the daily job is scheduled, database only; '; else out := out || 'NO DAILY JOB; '; end if;

  -- ── nothing signed touched ──
  select md5(string_agg(to_jsonb(s)::text, '|' order by id)) into x from public.appraisal_snapshots s;
  if x is distinct from sig_before then out := out || 'A SEALED COPY CHANGED AT THE END; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
