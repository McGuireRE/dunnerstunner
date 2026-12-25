-- Rollback test for migration 091 (how a comparable was advertised). Run with onboarding/tests/comparable-adverts-rollback.js, which puts
-- the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is
-- kept: no column, function or row. Lower case reads as expected; CAPITALS mean something was wrong.
-- Written to run as the practice run on LIVE (once Tim says "ready" and 089 is on; by the thread, never the builder) as well as on the
-- local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the
-- block (every street marked Rb, suburb Rbvale), all undone by the final raise. Its sends only write rows: no email leaves, and nothing
-- goes to DwellHub. It prints counts and true/false only, never anything from a real row.
do $t$
declare out text := ''; x text; j jsonb; j2 jsonb; n int; r record; td date := (now() at time zone 'Pacific/Auckland')::date; tN timestamptz := now();
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-agent@example.com","role":"authenticated"}';
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-owner@example.com","role":"authenticated"}';
  body text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
  setup jsonb := '{"v":1,"suburb":"Rbvale"}'; was jsonb := jsonb_build_object('agent_appraisal_new_version', '14086f6438e5e370a86ad44703e20ea4', 'agent_comp_from_sale', '1b6eb200f2b93d745d42f06a4e3487e2', 'agent_dwellhub_status', '4b18a67d04078367a35f13e3121cb69d', 'agent_sale_correct', '5d7034c3cfff5c01f3dc27728a430272', 'agent_sale_get', '95c3b5efca12bbfe0bc5e1f8e32b9c68', 'agent_sales_import', '18e8291cc05331dda4b1bcf10eaa5d75', 'appraisal_snapshot_build', '7061acaea87d279c74f2d037cabf7504', 'dwellhub_current', '4cde6bb05b40441d661a9e829a2bd6b2', 'sales_correct_set', 'c312ea5be93da6447ae29b6bddd4c31f', 'sales_file', '0faf824f17a2bfcbfd400bd773d67174');
  mine text[] := array['sales_file', 'agent_sales_import', 'sales_correct_set', 'agent_sale_correct', 'agent_sale_get', 'agent_comp_from_sale', 'dwellhub_current', 'agent_dwellhub_status', 'appraisal_snapshot_build', 'agent_appraisal_new_version'];
  fresh text[] := array['sale_advert', 'sales_advert_only', 'sales_file_advert', 'agent_dwellhub_adverts'];
  others_before text; trg_before text; pol_before text; grants_before text; acl_before text; guard_before text; views_before text; comps_before text; snaps_before text; sales_before text; cors_before text; dh_before text; link_before text;
  pid uuid; a0 uuid; a1 uuid; a2 uuid; s1 uuid; s2 uuid; s3 uuid; c1 uuid; c2 uuid; c3 uuid; sid uuid; libn int; sale_was jsonb; h1 text; hx text;
begin
  -- ── the functions 091 was written from are the ones here (comments and spacing aside; 089 or 066 for sealing) ──
  select string_agg(q.proname, ', ') into x from (select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine)
     and md5(regexp_replace(regexp_replace(replace(p.prosrc, '''look'', 12', '''look'', 13'), '--[^\n]*', '', 'g'), '\s+', ' ', 'g')) is distinct from was->>p.proname::text) q;
  out := out || coalesce('NOT THE FUNCTIONS 091 WAS WRITTEN FROM: ' || x || '; ', 'the ten functions replaced are the ones it was written from; ');
  -- ── before 091: a stored sale, and an appraisal already sent, holding an advert ──
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB sent', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"RB words."}]') returning id into a0;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, ad_text) values (a0, 1, 'sold', '12 Rbsample Street', 'Rbvale', 600000, td - 10, 'RB sunny advert, before.');
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_appraisal_send(a0, array['rb-owner@example.com'], 'Your appraisal: RB', body);
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN - interval '30 days', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-AD-1', 'address', '1 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 40, 'price', 500000, 'bedrooms', 3, 'property_type', 'House'),
    jsonb_build_object('address', '2 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 41, 'price', 510000, 'property_type', 'House'))));
  s1 := (j->'ids'->>0)::uuid; s2 := (j->'ids'->>1)::uuid;
  perform set_config('request.jwt.claims', '', true);
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into views_before from public.appraisal_views q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into comps_before from public.appraisal_comps q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into snaps_before from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sales_before from public.market_sales q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into cors_before from public.sale_corrections q;
  select md5(coalesce(string_agg(q.sale_id::text || q.hash, '|' order by q.sale_id), '')) into dh_before from public.dwellhub_current() q;
  select to_jsonb(l)::text into link_before from public.dwellhub_link l;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
  select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) into acl_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(q.grantee || ':' || q.table_schema || '.' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_schema, q.table_name, q.privilege_type), '')) into grants_before
    from information_schema.role_table_grants q where q.table_schema in ('public', 'storage');

  set constraints all immediate;   -- the rows above must have settled before the migration changes their tables' rules
  $mig$__MIGRATION__$mig$;

  -- ── applying 091 changes nothing stored, and no other function, trigger, policy or grant ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_views q; out := out || case when x = views_before then 'no appraisal changed; ' else 'AN APPRAISAL CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - 'ad_hidden')::text, '|' order by q.id), '')) into x from public.appraisal_comps q;
  out := out || case when x = comps_before and not exists (select 1 from public.appraisal_comps where ad_hidden) then 'no comparable changed, none hidden; ' else 'A COMPARABLE CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_snapshots q; out := out || case when x = snaps_before then 'no sealed copy changed; ' else 'A SEALED COPY CHANGED; ' end;
  select md5(coalesce(string_agg((to_jsonb(q) - 'ad_text')::text, '|' order by q.id), '')) into x from public.market_sales q;
  out := out || case when x = sales_before and not exists (select 1 from public.market_sales where ad_text <> '') then 'no sale changed, no advert yet; ' else 'A SALE CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.sale_corrections q; out := out || case when x = cors_before then 'no correction changed; ' else 'A CORRECTION CHANGED; ' end;
  select md5(coalesce(string_agg(q.sale_id::text || q.hash, '|' order by q.sale_id), '')) into x from public.dwellhub_current() q; out := out || case when x = dh_before then 'the DwellHub send unchanged; ' else 'THE DWELLHUB SEND CHANGED; ' end;
  select (to_jsonb(l) - 'send_adverts')::text into x from public.dwellhub_link l;
  out := out || case when x is not distinct from link_before and (select not send_adverts from public.dwellhub_link where one) then 'adverts to DwellHub start off; ' else 'THE DWELLHUB LINK CHANGED; ' end;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine) and p.proname <> all (fresh);
  out := out || case when x = others_before then 'every other function unchanged; ' else 'ANOTHER FUNCTION CHANGED; ' end;
  select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  out := out || case when x = acl_before then 'the ten keep their grants; ' else 'A GRANT CHANGED; ' end;
  out := out || case when md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before then 'the signing guard unchanged; ' else 'THE SIGNING GUARD CHANGED; ' end;
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  out := out || case when x = trg_before then 'triggers unchanged; ' else 'A TRIGGER CHANGED; ' end;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q; out := out || case when x = pol_before then 'policies unchanged; ' else 'A POLICY CHANGED; ' end;
  select md5(coalesce(string_agg(q.grantee || ':' || q.table_schema || '.' || q.table_name || ':' || q.privilege_type, ',' order by q.grantee, q.table_schema, q.table_name, q.privilege_type), '')) into x
    from information_schema.role_table_grants q where q.table_schema in ('public', 'storage'); out := out || case when x = grants_before then 'table grants unchanged; ' else 'A TABLE GRANT CHANGED; ' end;
  if not has_function_privilege('authenticated', 'public.sale_advert(uuid)', 'execute') and not has_function_privilege('anon', 'public.sale_advert(uuid)', 'execute')
     and not has_function_privilege('authenticated', 'public.sales_file_advert(jsonb,text,timestamptz)', 'execute') and not has_function_privilege('anon', 'public.sales_file_advert(jsonb,text,timestamptz)', 'execute')
     and not has_function_privilege('authenticated', 'public.sales_advert_only(jsonb)', 'execute') and not has_function_privilege('anon', 'public.sales_advert_only(jsonb)', 'execute')
     and has_function_privilege('authenticated', 'public.agent_dwellhub_adverts(boolean)', 'execute') and not has_function_privilege('anon', 'public.agent_dwellhub_adverts(boolean)', 'execute')
    then out := out || 'the new functions: three internal, one for Tim; '; else out := out || 'A NEW FUNCTION IS OPEN; '; end if;

  -- ── the import ──
  perform set_config('request.jwt.claims', agent, true);
  select count(*) into libn from public.market_sales;
  -- a new sale with its advert; a held sale without the key; a held sale with an empty one
  select to_jsonb(q) into sale_was from public.market_sales q where q.id = s2;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN - interval '20 days', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-AD-3', 'address', '3 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 42, 'price', 520000, 'property_type', 'House', 'ad_text', E'RB sunny.\r\nClose to the shops.'))));
  s3 := (j->'ids'->>0)::uuid; select * into r from public.market_sales where id = s3;
  out := out || case when (j->>'added')::int = 1 and r.ad_text = E'RB sunny.\nClose to the shops.' and r.field_sources->'ad_text'->>'source' = 'reinz' then 'a new sale brings its advert, with its source and date; ' else 'NEW SALE ADVERT WRONG; ' end;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN - interval '10 days', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-AD-3', 'address', '3 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 42, 'price', 520000, 'property_type', 'House'),
    jsonb_build_object('listing_id', 'RB-AD-3', 'address', '3 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 42, 'price', 520000, 'property_type', 'House', 'ad_text', '  '))));
  out := out || case when (j->>'unchanged')::int = 2 and (select ad_text = r.ad_text and field_sources->'ad_text' = r.field_sources->'ad_text' from public.market_sales where id = s3) then 'without the advert, or with an empty one, nothing changes; ' else 'A MISSING ADVERT CHANGED SOMETHING: ' || j::text || '; ' end;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN - interval '25 days', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-AD-3', 'address', '3 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 42, 'price', 520000, 'property_type', 'House', 'ad_text', 'RB older words.'),
    jsonb_build_object('listing_id', 'RB-AD-3', 'sold_on', td - 42, 'ad_text', 'RB older words alone.'))));
  out := out || case when (select ad_text = r.ad_text from public.market_sales where id = s3) then 'an older gathering never replaces it; ' else 'AN OLDER ADVERT WON; ' end;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN - interval '5 days', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-AD-3', 'address', '3 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 42, 'price', 520000, 'property_type', 'House', 'ad_text', 'RB newer words.'))));
  out := out || case when (j->>'updated')::int = 1 and (select ad_text = 'RB newer words.' from public.market_sales where id = s3) then 'a newer one does; ' else 'A NEWER ADVERT DID NOT; ' end;
  -- the six-month fill: only adverts. By listing number; by address (written another way), date and price; one matching nothing; a wrong price; a resale's number
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN, 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-AD-1', 'ad_text', 'RB advert one.'),
    jsonb_build_object('address', '2 Rbadvert St', 'suburb', 'Rbvale', 'sold_on', td - 41, 'price', 510000, 'ad_text', 'RB advert two.'),
    jsonb_build_object('address', '77 Rbnowhere Street', 'suburb', 'Rbvale', 'sold_on', td - 41, 'price', 510000, 'ad_text', 'RB lost.'),
    jsonb_build_object('address', '2 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 41, 'price', 511000, 'ad_text', 'RB wrong price.'),
    jsonb_build_object('listing_id', 'RB-AD-1', 'address', '1 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 4, 'price', 700000, 'ad_text', 'RB a later sale of it.'))));
  select to_jsonb(q) into j2 from public.market_sales q where q.id = s2;
  out := out || case when (j->>'added')::int = 0 and (j->>'updated')::int = 2 and (j->>'adverts')::int = 2 and j->'unmatched' = '[3, 4, 5]'::jsonb and jsonb_array_length(j->'skipped') = 3 and jsonb_array_length(j->'outcomes') = 5
      and (select count(*) from public.market_sales) = libn + 1 and (select ad_text from public.market_sales where id = s1) = 'RB advert one.' and j2->>'ad_text' = 'RB advert two.'
    then 'a pack of adverts alone: two put on their sales, three reported, no sale added; ' else 'THE FILL IS WRONG: ' || j::text || '; ' end;
  out := out || case when (j2 - 'ad_text' - 'updated_at' - 'field_sources') = (sale_was - 'ad_text' - 'updated_at' - 'field_sources') and (j2->'field_sources') - 'ad_text' = sale_was->'field_sources'
    then 'nothing else on the sale moved; ' else 'THE FILL TOUCHED ANOTHER FIELD; ' end;
  -- marked adverts_only: a full entry still only gives its advert
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'adverts_only', true, 'gathered_at', tN, 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-AD-1', 'address', '1 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 40, 'price', 999000, 'bedrooms', 9, 'ad_text', 'RB advert one again.'),
    jsonb_build_object('address', '88 Rbnew Street', 'suburb', 'Rbvale', 'sold_on', td - 3, 'price', 400000, 'property_type', 'House', 'ad_text', 'RB never added.'),
    jsonb_build_object('listing_id', 'RB-AD-1'))));
  out := out || case when (j->>'added')::int = 0 and (select ad_text = 'RB advert one again.' and price = 500000 and bedrooms = 3 from public.market_sales where id = s1) and jsonb_array_length(j->'skipped') = 2 and (select count(*) from public.market_sales) = libn + 1
    then 'marked adverts only, a full entry gives only its advert; ' else 'ADVERTS ONLY WRONG: ' || j::text || '; ' end;
  -- two stored sales at the same address, date and price: reported, neither touched
  insert into public.market_sales (suburb, sold_on, price, address, source, source_ref) values ('Rbvale', td - 60, 480000, '5 Rbtwin Street', 'reinz', 'RB-TW-1'), ('Rbvale', td - 60, 480000, '5 Rbtwin Street', 'reinz', 'RB-TW-2');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN, 'sales', jsonb_build_array(
    jsonb_build_object('address', '5 Rbtwin Street', 'suburb', 'Rbvale', 'sold_on', td - 60, 'price', 480000, 'ad_text', 'RB which one.'))));
  out := out || case when j->'unmatched' = '[1]'::jsonb and not exists (select 1 from public.market_sales where ad_text = 'RB which one.') then 'two that fit: reported, neither touched; ' else 'TWINS WRONG; ' end;
  -- the number on one sale, the address, date and price exactly another's: reported, neither touched (near the numbered one's date, and far
  -- from it); an earlier sale of the same home under the same number is no clash: its advert goes on that one
  insert into public.market_sales (suburb, sold_on, price, address, source, source_ref) values ('Rbvale', td - 300, 450000, '6 Rbfar Street', 'reinz', 'RB-FAR'), ('Rbvale', td - 400, 300000, '1 Rbadvert Street', 'reinz', 'RB-EARLIER');
  select count(*) into n from public.market_sales; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.market_sales q where q.source_ref is distinct from 'RB-EARLIER';
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN + interval '1 hour', 'sales', jsonb_build_array(
    jsonb_build_object('listing_id', 'RB-AD-1', 'address', '2 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 41, 'price', 510000, 'ad_text', 'RB whose is it.'),
    jsonb_build_object('listing_id', 'RB-AD-1', 'address', '6 Rbfar Street', 'suburb', 'Rbvale', 'sold_on', td - 300, 'price', 450000, 'ad_text', 'RB whose is it.'),
    jsonb_build_object('listing_id', 'RB-AD-1', 'address', '1 Rbadvert Street', 'suburb', 'Rbvale', 'sold_on', td - 400, 'price', 300000, 'ad_text', 'RB the earlier sale.'))));
  out := out || case when j->'unmatched' = '[1, 2]'::jsonb and j->'skipped' @> '[{"why": "its listing number is on one stored sale and its address, date and price are another''s, so its advert was not filed"}]' and (j->>'updated')::int = 1
      and x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.market_sales q where q.source_ref is distinct from 'RB-EARLIER') and (select ad_text = 'RB the earlier sale.' from public.market_sales where source_ref = 'RB-EARLIER')
    then 'a number and an address that name two sales: reported, neither touched; an earlier sale of the same home is told apart; ' else 'A CLASH WAS FILED: ' || j::text || '; ' end;
  -- keys that hold nothing don't make an advert a sale: it is reported, never added
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN, 'sales', jsonb_build_array(
    jsonb_build_object('address', '77 Rbempty Street', 'suburb', 'Rbvale', 'sold_on', td - 41, 'price', 520000, 'bedrooms', null, 'method', ' ', 'property_type', '', 'photos', '[]'::jsonb, 'ad_text', 'RB nothing else.'),
    jsonb_build_object('listing_id', 'RB-AD-3', 'floor_m2', null, 'photos', '[]'::jsonb, 'ad_text', 'RB only an advert.'))));
  out := out || case when (j->>'added')::int = 0 and j->'unmatched' = '[1]'::jsonb and (j->>'adverts')::int = 1 and (select count(*) from public.market_sales) = n and (select ad_text = 'RB only an advert.' from public.market_sales where id = s3)
      and not public.sales_advert_only('{"listing_id": "RB", "bedrooms": 0, "ad_text": "RB"}') then 'empty keys never add a sale; ' else 'EMPTY KEYS ADDED A SALE: ' || j::text || '; ' end;
  perform public.sales_file_advert(jsonb_build_object('listing_id', 'RB-AD-3', 'ad_text', repeat('a', 9000)), 'reinz', tN);
  select length(ad_text) into n from public.market_sales where id = s3;
  out := out || case when n = 8000 then 'at most 8,000 characters; ' else 'LENGTH WRONG; ' end;

  -- ── Tim's correction wins, on this sale only, and clears ──
  j := public.agent_sale_correct(s1, 'ad_text', to_jsonb('RB as Tim has it.'::text), '');
  out := out || case when j->>'ad_text' = 'RB as Tim has it.' and j->'raw'->>'ad_text' = 'RB advert one again.' and j->'corrections'->'ad_text'->>'scope' = 'sale' then 'Tim''s correction wins, what was read kept beside it; ' else 'CORRECTION WRONG; ' end;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'gathered_at', tN + interval '1 second', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RB-AD-1', 'ad_text', 'RB read again.'))));
  out := out || case when public.sale_advert(s1) = 'RB as Tim has it.' then 'a later reading doesn''t undo it; ' else 'A READING UNDID THE CORRECTION; ' end;

  -- ── picking a library sale copies its advert; hiding; sealing; the updated version ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values
    (pid, 'RB draft', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, setup, '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"RB words."}]') returning id into a1;
  c1 := (public.agent_comp_from_sale(a1, s1)->>'id')::uuid; c2 := (public.agent_comp_from_sale(a1, s2)->>'id')::uuid;
  out := out || case when (select ad_text = 'RB as Tim has it.' and not ad_hidden from public.appraisal_comps where id = c1) and (select ad_text = 'RB advert two.' from public.appraisal_comps where id = c2) then 'a picked sale brings its advert, shown; ' else 'PICKED ADVERT WRONG; ' end;
  update public.appraisal_comps set ad_text = 'RB edited on the comparable.' where id = c1;
  out := out || case when public.sale_advert(s1) = 'RB as Tim has it.' and (select ad_text = 'RB edited on the comparable.' from public.appraisal_comps where id = c1) then 'an edit there stays there; ' else 'AN EDIT WENT TO THE LIBRARY; ' end;
  update public.appraisal_comps set ad_hidden = true, ad_text = 'RB hidden, call 03 555 0100.' where id = c2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, ad_text) values (a1, 3, 'sold', '14 Rbsample Street', 'Rbvale', 610000, td - 12, 'RB call 03 555 0100 to view.') returning id into c3;
  j := public.agent_appraisal_send(a1, array['rb-owner@example.com'], 'Your appraisal: RB', body); sid := (j->>'snapshot_id')::uuid;
  select content into j2 from public.appraisal_snapshots where id = sid; select left_out into j from public.appraisal_snapshots where id = sid;
  out := out || case when (j2->>'look')::int = 13 and j2->'comps'->0->>'ad_text' = 'RB edited on the comparable.' and j2::text not like '%RB hidden%' and j2::text not like '%ad_hidden%' and not (j2->'comps'->1 ? 'ad_text' and j2->'comps'->1->>'ad_text' is not null)
    then 'sealed at look 13: the shown advert is in, the hidden one is nowhere; ' else 'SEALING WRONG; ' end;
  out := out || case when j2->'comps'->2->>'ad_text' is null and (select count(*) from jsonb_array_elements(j) e where e->>'what' = 'advertisement') = 1 and j::text like '%14 Rbsample%' then 'the contact guard still leaves one out and says so, and a hidden one isn''t listed; ' else 'THE GUARD CHANGED: ' || j::text || '; ' end;
  begin update public.appraisal_comps set ad_hidden = false where id = c2; out := out || 'A SENT COMPARABLE CHANGED; '; exception when others then out := out || 'a sent appraisal''s tick can''t change; '; end;
  a2 := (public.agent_appraisal_new_version(a1)->>'appraisal_id')::uuid;
  out := out || case when (select string_agg(ad_hidden::text, ',' order by position) from public.appraisal_comps where appraisal_id = a2) = 'false,true,false' then 'an updated version keeps which are hidden; ' else 'THE COPY LOST THE TICK; ' end;

  -- ── the DwellHub setting ──
  select hash into h1 from public.dwellhub_current() where sale_id = s1;
  j := public.agent_dwellhub_adverts(true);
  select hash, rec into hx, j2 from public.dwellhub_current() where sale_id = s1;
  out := out || case when (j->>'send_adverts')::boolean and hx <> h1 and j2->>'advert' = 'RB as Tim has it.' then 'on: the advert goes, and only then; ' else 'DWELLHUB ON WRONG; ' end;
  select count(*) into n from public.dwellhub_current() q where not (q.rec ? 'advert') and public.sale_advert(q.sale_id) <> ''; if n > 0 then out := out || 'AN ADVERT IS MISSING FROM THE SEND; '; end if;
  j := public.agent_dwellhub_adverts(false); select hash into hx from public.dwellhub_current() where sale_id = s1;
  out := out || case when not (j->>'send_adverts')::boolean and hx = h1 and not exists (select 1 from public.dwellhub_current() q where q.rec ? 'advert') then 'off again: as before; ' else 'DWELLHUB OFF WRONG; ' end;
  begin perform public.agent_dwellhub_adverts(null); out := out || 'NEITHER ON NOR OFF WAS TAKEN; '; exception when others then null; end;
  perform set_config('request.jwt.claims', vendor, true);
  begin perform public.agent_dwellhub_adverts(true); out := out || 'A VENDOR CHANGED THE SETTING; '; exception when others then out := out || 'a vendor can''t: ' || sqlerrm || '; '; end;
  begin perform public.agent_sales_import('{"format":"mre.sales/1","sales":[]}'); out := out || 'A VENDOR IMPORTED; '; exception when others then null; end;
  -- ── the copy sent before is still as it was ──
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.appraisal_snapshots q where q.id <> sid;
  out := out || case when x = snaps_before then 'every earlier sealed copy still the same; ' else 'AN EARLIER SEALED COPY CHANGED; ' end;
  raise exception 'ROLLBACK %', out;
end $t$;
