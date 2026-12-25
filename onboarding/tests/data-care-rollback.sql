-- Rollback test for migration 095 (data care, bundle A). Built by onboarding/tests/data-care-rollback.js, which puts the whole migration
-- inside the block (left out when 095 is already there), so one statement applies it, runs the checks and then raises, which undoes it
-- all: no function, row, index or trigger is kept. The output is one line: "all N checks passed" or "PROBLEMS: ...".
-- Local first (tests/data-care-build.sh makes the stand-in). It is also what the practice run on live reads, once Tim says so
-- (tests/data-care-practice.sql, this output kept in the repository).
-- Invented data only: streets "Rbdc ...", suburbs "Saint Rbton", "Rbvale" and "Mount Rbpeak", emails at example.com, numbers 021 000 0xxx.
-- Of the rows already there it only counts and compares; it prints none of them. Nothing is emailed or texted.
do $t$
declare n int := 0; bad text := ''; x text; j jsonb; j2 jsonb; f jsonb; r record; k int; b bigint; b2 bigint;
  td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000d1","email":"rb-care-agent@example.com","role":"authenticated"}';
  other text := '{"sub":"00000000-0000-4000-8000-0000000000d2","email":"rb-care-owner@example.com","role":"authenticated"}';
  s1 uuid; s2 uuid; s3 uuid; s4 uuid; s5 uuid; s6 uuid; g1 uuid; h1 uuid; pid uuid; a1 uuid; a2 uuid; c1 uuid; c2 uuid; c3 uuid; run uuid;
  was jsonb; med jsonb; key_before text; old_at timestamptz := now() - interval '200 days'; mid_at timestamptz := now() - interval '20 days'; guards text; others text;
  touched text[] := array['appraisal_joined_suburbs', 'appraisal_suburb_sales', 'agent_market_sales_review', 'sales_medians', 'agent_sales_medians', 'agent_sales_library', 'sales_correct_set', 'appraisal_comp_library',
    'for_sale_homes_rules', 'agent_for_sale_near', 'agent_for_sale_list', 'sales_file', 'agent_sales_import', 'agent_sales_run_start', 'agent_appraisal_send', 'sales_file_advert'];
  fresh text[] := array['sales_advert_named', 'suburb_one_spelling', 'agent_sales_suburb_names', 'agent_sales_gaps'];
begin
  perform set_config('lock_timeout', '5s', true);   -- a row somebody holds stops the test, never the portal
  tm := date_trunc('month', td)::date; lm := (tm - interval '1 month')::date;
  insert into public.agents (email, name) values ('rb-care-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);

  -- ═══ before 095, as it stands today: the same suburb filed three ways ═══
  -- (written straight in, so this part is the same whether or not 095 is there already)
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, listing_id, gathered_at, created_at) values
    ('St Rbton', td - 40, 500000, '1 Rbdc Street', 3, 'House', 'reinz', 'RBDC-1', old_at, old_at) returning id into s1;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, gathered_at, created_at) values
    ('St. Rbton', td - 50, 600000, '2 Rbdc Street', 3, 'House', 'reinz', old_at, old_at) returning id into s2;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, gathered_at, created_at) values
    ('Saint Rbton', td - 60, 700000, '3 Rbdc Street', 3, 'House', 'reinz', old_at, old_at) returning id into s3;
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, gathered_at, created_at) values
    ('Rbvale', td - 70, 400000, '4 Rbdc Street', 3, 'House', 'reinz', old_at, old_at) returning id into s4;
  insert into public.sale_removals (sale_id, suburb, sold_on, price, address, removed_by, removed_at) values (gen_random_uuid(), 'St Rbton', td - 90, 333000, '', 'rb', old_at);
  insert into public.suburb_groups (name, suburbs, mode) values ('RB joined', array['st rbton', 'Rbvale', 'Saint Rbton'], 'one_suburb') returning id into g1;
  insert into public.for_sale_homes (address, suburb, price, status, listed_on) values ('9 Rbdc Street', 'St Rbton', 650000, 'for_sale', td - 10) returning id into h1;
  insert into public.properties (address) values ('RB 5 Rbdc Street, St Rbton') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbcare', 'Robin', 'rb-care-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB draft', 'RB 5 Rbdc Street, St Rbton', 'draft', '{"v":1,"suburb":"St Rbton"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"para","text":"RB words."}]') returning id into a1;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB sent', 'RB 5 Rbdc Street, St Rbton', 'draft', '{"v":1,"suburb":"St Rbton"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"para","text":"RB words."}]') returning id into a2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (a1, 1, 'sold', '1 Rbdc Street', 'St Rbton', 500000, td - 40) returning id into c1;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, bedrooms) values (a2, 1, 'sold', '1 Rbdc Street', 'St Rbton', 500000, td - 40, 3) returning id into c2;
  if to_regprocedure('public.suburb_one_spelling()') is not null then   -- only where 095 is already in: its rules have just folded them, so they are put back as typed
    alter table public.market_sales disable trigger user; alter table public.suburb_groups disable trigger user; alter table public.for_sale_homes disable trigger user; alter table public.appraisal_comps disable trigger user;
    update public.market_sales set suburb = 'St Rbton' where id = s1; update public.market_sales set suburb = 'St. Rbton' where id = s2;
    update public.suburb_groups set suburbs = array['st rbton', 'Rbvale', 'Saint Rbton'] where id = g1;
    update public.for_sale_homes set suburb = 'St Rbton' where id = h1;
    update public.appraisal_comps set suburb = 'St Rbton' where id in (c1, c2);
    alter table public.market_sales enable trigger user; alter table public.suburb_groups enable trigger user; alter table public.for_sale_homes enable trigger user; alter table public.appraisal_comps enable trigger user;
  end if;
  j := public.agent_appraisal_send(a2, array['rb-care-owner@example.com'], 'RB subject', E'Hello Robin,\n\n[the appraisal link]\n\nTim');
  n := n + 1; if exists (select 1 from public.market_sales where id = s1 and suburb <> 'St Rbton') then bad := bad || 'THE TEST ROWS ARE NOT AS TYPED; '; end if;
  select md5(string_agg(concat_ws('~', m.id, m.addr_key, m.gathered_at, m.created_at), '|' order by m.id)) into key_before from public.market_sales m;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.appraisal_snapshots q;
  was := jsonb_build_object('sealed', x, 'sent_comps', (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where v.status = 'sent'),
    'homes', (select md5(string_agg(concat_ws('~', h.id, h.status, h.sale_id, h.addr_key), '|' order by h.id)) from public.for_sale_homes h), 'texts', (select count(*) from public.text_log), 'sales', (select count(*) from public.market_sales));
  select string_agg(p.proname || ':' || coalesce(p.proacl::text, '') || ':' || p.proowner || ':' || p.prosecdef || ':' || p.provolatile::text || ':' || coalesce(p.proconfig::text, '') || ':' || pg_get_function_arguments(p.oid) || ':' || pg_get_function_result(p.oid), ',' order by p.proname)
    into guards from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (touched);
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into others from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (touched) and p.proname <> all (fresh);
  perform set_config('request.jwt.claims', '', true);

  $mig$__MIGRATION__$mig$;

  perform set_config('request.jwt.claims', agent, true);
  -- ═══ what applying it changed ═══
  select string_agg(p.proname || ':' || coalesce(p.proacl::text, '') || ':' || p.proowner || ':' || p.prosecdef || ':' || p.provolatile::text || ':' || coalesce(p.proconfig::text, '') || ':' || pg_get_function_arguments(p.oid) || ':' || pg_get_function_result(p.oid), ',' order by p.proname)
    into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (touched);
  n := n + 1; if x is distinct from guards then bad := bad || 'A REPLACED FUNCTION LOST ITS GRANTS OR SHAPE; '; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (touched) and p.proname <> all (fresh);
  n := n + 1; if x is distinct from others then bad := bad || 'ANOTHER FUNCTION CHANGED; '; end if;
  n := n + 1; if has_function_privilege('anon', 'public.agent_sales_gaps(integer)', 'execute') or has_function_privilege('anon', 'public.agent_sales_suburb_names(timestamptz)', 'execute')
    or has_function_privilege('authenticated', 'public.suburb_one_spelling()', 'execute') or not has_function_privilege('authenticated', 'public.agent_sales_gaps(integer)', 'execute') then bad := bad || 'GRANTS OF THE NEW FUNCTIONS; '; end if;
  -- ═══ 1a: the rows held ═══
  select md5(string_agg(concat_ws('~', m.id, m.addr_key, m.gathered_at, m.created_at), '|' order by m.id)) into x from public.market_sales m;
  n := n + 1; if x is distinct from key_before then bad := bad || 'A HOME KEY, GATHERED OR FILED TIME CHANGED; '; end if;
  n := n + 1; if exists (select 1 from public.market_sales where suburb is distinct from public.report_suburb(suburb)) or exists (select 1 from public.sale_removals where suburb is distinct from public.report_suburb(suburb))
    or exists (select 1 from public.for_sale_homes where suburb is distinct from public.report_suburb(suburb)) or exists (select 1 from public.suburb_groups g, unnest(g.suburbs) u where u is distinct from public.report_suburb(u))
    or exists (select 1 from public.sale_corrections where field = 'suburb' and jsonb_typeof(value) = 'string' and value #>> '{}' is distinct from public.report_suburb(value #>> '{}')) then bad := bad || 'A ROW HELD KEEPS THE OLD SPELLING; '; end if;
  n := n + 1; if (select suburbs from public.suburb_groups where id = g1) is distinct from array['Saint rbton', 'Rbvale'] then bad := bad || 'GROUP ' || (select suburbs::text from public.suburb_groups where id = g1) || '; '; end if;
  n := n + 1; if (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q) is distinct from was->>'sealed' then bad := bad || 'A SEALED COPY CHANGED; '; end if;
  n := n + 1; if (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where v.status = 'sent') is distinct from was->>'sent_comps' then bad := bad || 'A SENT COMPARABLE CHANGED; '; end if;
  n := n + 1; if (select md5(string_agg(concat_ws('~', h.id, h.status, h.sale_id, h.addr_key), '|' order by h.id)) from public.for_sale_homes h) is distinct from was->>'homes' then bad := bad || 'A HOME FOR SALE CHANGED; '; end if;
  n := n + 1; if (select count(*) from public.text_log) <> (was->>'texts')::bigint or (select count(*) from public.market_sales) <> (was->>'sales')::bigint then bad := bad || 'A TEXT OR A SALE APPEARED; '; end if;
  n := n + 1; if (select suburb from public.appraisal_comps where id = c1) <> 'Saint Rbton' then bad := bad || 'THE DRAFT KEEPS THE OLD SPELLING; '; end if;
  -- the one rule, on the same names as the page's own copy of it (tests/data-care.test.js, APPR.oneSuburb)
  select string_agg(public.report_suburb(v), '|' order by o) into x from unnest(array['St Rbton', 'St. Rbton', 'saint  rbton', ' ST Rbton ', 'Rbvale', 'Stadium Rb', 'East St Rbton', '', null]) with ordinality u(v, o);
  n := n + 1; if x is distinct from 'Saint Rbton|Saint Rbton|Saint rbton|Saint Rbton|Rbvale|Stadium Rb|East St Rbton||' then bad := bad || 'THE RULE ' || x || '; '; end if;
  -- ═══ 1a: found, however it is written ═══
  -- each of these reads the whole library. On live that is most of a second a time, so the practice run there says
  -- set_config('rb.short', 'on', true) first: one spelling and two searches instead of four and six. Local runs do them all.
  foreach x in array case when current_setting('rb.short', true) = 'on' then array[' ST.   RBTON '] else array['St Rbton', 'saint rbton', 'ST. RBTON', ' St   Rbton '] end loop
    j := public.appraisal_suburb_sales(x);
    n := n + 1; if jsonb_array_length(j->'rows') <> 4 or lower(j->>'area') <> 'saint rbton and rbvale' then bad := bad || 'SUBURB YEAR FOR ' || x || ': ' || jsonb_array_length(j->'rows') || ' ' || (j->>'area') || '; '; end if;
    n := n + 1; if (public.agent_sales_medians(jsonb_build_object('suburb', x))->'kinds'->'home'->>'n')::int is distinct from 4 then bad := bad || 'MEDIANS FOR ' || x || '; '; end if;
    n := n + 1; if (public.sales_medians(array[lower(x)], td - 100, td)->'kinds'->'home'->>'n')::int is distinct from 3 then bad := bad || 'SALES MEDIANS FOR ' || x || '; '; end if;
  end loop;
  n := n + 1; if (public.agent_sales_medians(jsonb_build_object('group', g1))->'kinds'->'home'->>'n')::int is distinct from 4 then bad := bad || 'GROUP MEDIANS; '; end if;
  n := n + 1; if (public.agent_sales_library(jsonb_build_object('group', g1))->>'total')::int is distinct from 4 then bad := bad || 'LIBRARY GROUP; '; end if;
  for r in select * from (values ('st rbton', 3), ('St. Rbton', 3), ('saint rbton', 3), ('rbdc street st rb', 3), ('1 rbdc street saint rbton', 1), ('rbdc st', 4)) v(q, want) where current_setting('rb.short', true) is distinct from 'on' or v.q in ('St. Rbton', 'rbdc st') loop
    n := n + 1; if (public.agent_sales_library(jsonb_build_object('q', r.q))->>'total')::int is distinct from r.want then bad := bad || 'SEARCH "' || r.q || '" ' || (public.agent_sales_library(jsonb_build_object('q', r.q))->>'total') || '; '; end if;
  end loop;
  j := public.agent_market_sales_review();
  n := n + 1; if (select count(distinct e->>'area') filter (where e->>'suburb' = 'Saint Rbton') from jsonb_array_elements(j->'sales') e) is distinct from 1 then bad := bad || 'MARKET FIGURES AREAS; '; end if;
  n := n + 1; if (public.agent_for_sale_list('{"q":"9 rbdc street st rbton"}')->>'total')::int is distinct from 1 then bad := bad || 'FOR SALE SEARCH; '; end if;
  j := public.agent_for_sale_near(a1);
  n := n + 1; if (select e->>'near' from jsonb_array_elements(j->'rows') e where e->>'id' = h1::text) is distinct from 'suburb' then bad := bad || 'FOR SALE NEAR; '; end if;
  -- ═══ 1a: filed in the one spelling ═══
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('address', '6 Rbdc Street', 'suburb', 'st. Rbton', 'sold_on', td - 5, 'price', 810000, 'property_type', 'House'),
    jsonb_build_object('suburb', 'Saint Rbton', 'sold_on', td - 90, 'price', 333000, 'property_type', 'House'),
    jsonb_build_object('suburb', 'St Rbton', 'sold_on', td - 91, 'price', 334000, 'property_type', 'House'),
    jsonb_build_object('suburb', 'Saint Rbton', 'sold_on', td - 91, 'price', 334000, 'bedrooms', 2, 'property_type', 'House'))));
  s5 := (j->'ids'->>0)::uuid;
  n := n + 1; if (select suburb from public.market_sales where id = s5) is distinct from 'Saint Rbton' then bad := bad || 'FILED SPELLING; '; end if;
  n := n + 1; if j->'skipped'->0->>'n' is distinct from '2' or j->'skipped'->0->>'why' not like 'You removed%' then bad := bad || 'REMOVED SALE FILED AGAIN: ' || (j->'skipped')::text || '; '; end if;
  n := n + 1; if (j->>'added')::int <> 2 or (j->>'updated')::int <> 1 then bad := bad || 'NO ADDRESS MATCH: ' || (j->>'added') || ' ' || (j->>'updated') || '; '; end if;
  update public.market_sales set suburb = 'St Rbton' where id = s5;
  n := n + 1; if (select suburb from public.market_sales where id = s5) <> 'Saint Rbton' then bad := bad || 'WRITTEN STRAIGHT IN; '; end if;
  perform public.agent_sale_correct(s4, 'suburb', '"St  Rbton"', 'RB');
  n := n + 1; if (select value from public.sale_corrections where cleared_at is null and field = 'suburb' and prop_key = (select addr_key from public.market_sales where id = s4)) is distinct from '"Saint Rbton"' then bad := bad || 'HIS CORRECTION; '; end if;
  perform public.agent_sale_correct(s4, 'suburb', null);
  update public.for_sale_homes set suburb = 'st rbton' where id = h1;
  n := n + 1; if (select suburb || status from public.for_sale_homes where id = h1) <> 'Saint rbtonfor_sale' then bad := bad || 'FOR SALE ROW; '; end if;
  update public.for_sale_homes set suburb = 'St Rbton' where id = h1;
  -- ═══ 1a: the names to say ═══
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('address', '7 Rbdc Street', 'suburb', 'Mount Rbpeak', 'sold_on', td - 5, 'price', 820000), jsonb_build_object('address', '8 Rbdc Street', 'suburb', 'Mt Rbpeak', 'sold_on', td - 5, 'price', 830000),
    jsonb_build_object('address', '10 Rbdc Street', 'suburb', 'Rb-Vale', 'sold_on', td - 5, 'price', 840000))));
  j := public.agent_sales_suburb_names(now() - interval '1 hour');
  n := n + 1; if not exists (select 1 from jsonb_array_elements(j->'lookalikes') l where l @> '[{"name":"Mount Rbpeak"},{"name":"Mt Rbpeak"}]') or not exists (select 1 from jsonb_array_elements(j->'lookalikes') l where l @> '[{"name":"Rbvale"},{"name":"Rb-Vale"}]')
    or exists (select 1 from jsonb_array_elements(j->'lookalikes') l where l @> '[{"name":"Saint Rbton"}]') then bad := bad || 'LOOKALIKES; '; end if;
  n := n + 1; if not (j->'new_names' @> '[{"name":"Mount Rbpeak"},{"name":"Mt Rbpeak"},{"name":"Rb-Vale"}]') or j->'new_names' @> '[{"name":"Rbvale"}]' or j->'new_names' @> '[{"name":"Saint Rbton"}]' then bad := bad || 'NEW NAMES ' || (j->'new_names')::text || '; '; end if;
  n := n + 1; if jsonb_array_length(public.agent_sales_suburb_names(now() + interval '1 hour')->'new_names') <> 0 then bad := bad || 'NEW NAMES AFTER NOW; '; end if;
  -- ═══ 1b: a sale named by its id ═══
  -- a figure Tim corrected, a note, a photo in storage, and an older reading that must not win
  insert into storage.objects (bucket_id, name, metadata) values ('sales-library', 'sales/reinz/990001/ab01.jpg', '{"mimetype":"image/jpeg","size":"1000"}'), ('sales-library', 'sales/reinz/990001/ab02.jpg', '{"mimetype":"image/jpeg","size":"1000"}');
  update public.market_sales set land_m2 = 12345, days_to_sell = 30, method = 'Auction', gathered_at = mid_at where id = s1;
  perform public.agent_sale_correct(s1, 'bedrooms', '4', 'RB four');
  perform public.agent_sale_correct(s1, 'price', '505000', 'RB price');
  perform public.agent_property_note_add(s1, 'RB note.', 'private');
  j := public.agent_comp_from_sale(a1, s1); c3 := (select id from public.appraisal_comps where appraisal_id = a1 and sale_id = s1);
  -- the dry run: everything said, nothing left
  select md5(string_agg(to_jsonb(m)::text, '|' order by m.id)) || (select md5(coalesce(string_agg(to_jsonb(c)::text, '|' order by c.id), '')) from public.sale_corrections c) || (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c)
     || (select md5(string_agg(to_jsonb(h)::text, '|' order by h.id)) from public.for_sale_homes h) || (select count(*)::text from public.text_log) || (select md5(coalesce(string_agg(built_at::text, ''), '')) from public.report_cache) into x from public.market_sales m;
  f := jsonb_build_object('format', 'mre.sales/1', 'source', 'reinz', 'sales', jsonb_build_array(
    jsonb_build_object('sale_id', s1, 'address', '1 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 38, 'price', 510000, 'bedrooms', 2, 'land_m2', 12300, 'days_to_sell', null, 'method', ''),
    jsonb_build_object('sale_id', gen_random_uuid(), 'address', '11 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 3, 'price', 610000),
    jsonb_build_object('sale_id', null, 'address', '12 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 3, 'price', 620000),
    jsonb_build_object('sale_id', 'not an id', 'address', '13 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 3, 'price', 630000),
    jsonb_build_object('sale_id', s1, 'price', 1),
    jsonb_build_object('address', '14 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 3, 'price', 640000)));
  j := public.agent_sales_import(f || '{"dry_run":true}');
  n := n + 1; if (select md5(string_agg(to_jsonb(m)::text, '|' order by m.id)) || (select md5(coalesce(string_agg(to_jsonb(c)::text, '|' order by c.id), '')) from public.sale_corrections c) || (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c)
     || (select md5(string_agg(to_jsonb(h)::text, '|' order by h.id)) from public.for_sale_homes h) || (select count(*)::text from public.text_log) || (select md5(coalesce(string_agg(built_at::text, ''), '')) from public.report_cache) from public.market_sales m) is distinct from x then bad := bad || 'THE DRY RUN LEFT SOMETHING; '; end if;
  n := n + 1; if not (j @> '{"dry_run":true,"added":1,"updated":1,"unchanged":0}') or jsonb_array_length(j->'skipped') <> 4 or jsonb_array_length(j->'ids') <> 1 or j->'outcomes'->5->'id' <> 'null'::jsonb then bad := bad || 'DRY RUN ANSWER ' || j::text || '; '; end if;
  n := n + 1; if (select string_agg(e->>'why', '|' order by (e->>'n')::int) from jsonb_array_elements(j->'skipped') e) is distinct from 'That sale isn''t stored|The sale_id isn''t a stored sale''s id|The sale_id isn''t a stored sale''s id|That sale is in this batch twice' then bad := bad || 'REASONS ' || (j->'skipped')::text || '; '; end if;
  n := n + 1; if j->'outcomes'->0->'fields' is distinct from jsonb_build_array(jsonb_build_object('field', 'sold_on', 'from', td - 40, 'to', td - 38, 'corrected', false),
    jsonb_build_object('field', 'price', 'from', 500000, 'to', 510000, 'corrected', true), jsonb_build_object('field', 'bedrooms', 'from', 3, 'to', 2, 'corrected', true)) then bad := bad || 'DRY RUN FIELDS ' || (j->'outcomes'->0)::text || '; '; end if;
  -- the real one says the same, and does it
  b := (select count(*) from public.market_sales); b2 := (select count(*) from public.text_log);
  j2 := public.agent_sales_import(f || '{"dry_run":false}');
  n := n + 1; if j2 - 'ids' - 'outcomes' - 'dry_run' is distinct from j - 'ids' - 'outcomes' - 'dry_run' or j2->'outcomes'->0 is distinct from j->'outcomes'->0 or (j2->>'dry_run')::boolean then bad := bad || 'REAL AND DRY DIFFER; '; end if;
  n := n + 1; if (select count(*) from public.market_sales) <> b + 1 or (select count(*) from public.text_log) <> b2 then bad := bad || 'FILED AS NEW; '; end if;
  select * into r from public.market_sales where id = s1;
  n := n + 1; if (r.sold_on, r.price, r.bedrooms, r.land_m2, r.days_to_sell, r.method, r.suburb, r.address) is distinct from (td - 38, 510000, 2, 12345::numeric, 30, 'Auction'::text, 'Saint Rbton'::text, '1 Rbdc Street'::text) then bad := bad || 'THE HELD SALE ' || to_jsonb(r)::text || '; '; end if;
  n := n + 1; if r.created_at <> old_at or r.addr_key <> '1 rbdc st|st rbton' or r.gathered_at < now() - interval '1 minute' then bad := bad || 'ID OR FILED TIME MOVED; '; end if;
  select * into r from public.sales_library_read('tim', array[s1]);
  n := n + 1; if (r.price, r.bedrooms, jsonb_array_length(r.notes)) is distinct from (505000, 4, 1) then bad := bad || 'HIS CORRECTIONS OR NOTE DID NOT COME ACROSS; '; end if;
  n := n + 1; if exists (select 1 from public.sale_corrections where cleared_at is null and prop_key = '1 rbdc st|st rbton' and sold_on <> td - 38) then bad := bad || 'A CORRECTION STAYED ON THE OLD DATE; '; end if;
  n := n + 1; if (select (price, bedrooms, sold_on) from public.appraisal_comps where id = c3) is distinct from (505000, 4, td - 38) then bad := bad || 'THE DRAFT DID NOT FOLLOW; '; end if;
  n := n + 1; if (select md5(string_agg(to_jsonb(c)::text, '|' order by c.id)) from public.appraisal_comps c join public.appraisal_views v on v.id = c.appraisal_id where v.status = 'sent') is distinct from was->>'sent_comps' then bad := bad || 'THE SENT ONE FOLLOWED; '; end if;
  -- the same again: nothing to change
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(f->'sales'->0)));
  n := n + 1; if (j->>'unchanged')::int <> 1 or j->'outcomes'->0->'fields' <> '[]'::jsonb then bad := bad || 'THE SAME AGAIN ' || j::text || '; '; end if;
  -- an older reading changes nothing, its date included
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', now() - interval '3 days', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'sold_on', td - 20, 'price', 1000))));
  n := n + 1; if (j->>'unchanged')::int <> 1 then bad := bad || 'AN OLDER READING WON; '; end if;
  -- without the id the date never moves (the same price within 90 days, by its listing number, as before)
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('listing_id', 'RBDC-1', 'address', '1 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 30, 'price', 510000))));
  n := n + 1; if (j->>'added')::int <> 0 or (select sold_on from public.market_sales where id = s1) <> td - 38 then bad := bad || 'THE DATE MOVED WITH NO ID; '; end if;
  -- land: a figure that no longer agrees is taken, and one under a hectare is exact
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'land_m2', 12400))));
  n := n + 1; if (select land_m2 from public.market_sales where id = s1) <> 12400 then bad := bad || 'A NEW LAND FIGURE WAS NOT TAKEN; '; end if;
  update public.market_sales set land_m2 = 712 where id = s1;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'land_m2', 700))));
  n := n + 1; if (select land_m2 from public.market_sales where id = s1) <> 700 then bad := bad || 'A SMALL SECTION WAS HELD BACK; '; end if;
  -- another stored sale already has that home and date: refused, and nothing on this one changes
  insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, gathered_at, created_at) values ('Saint Rbton', td - 300, 300000, '1 Rbdc Street', 3, 'House', 'reinz', old_at, old_at) returning id into s6;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s6, 'sold_on', td - 38, 'price', 301000))));
  n := n + 1; if j->'skipped'->0->>'why' not like 'Another sale of that home%' or (select price from public.market_sales where id = s6) <> 300000 then bad := bad || 'A DOUBLE WAS MADE ' || j::text || '; '; end if;
  -- nor the date Tim gave the other one
  perform public.agent_sale_correct(s1, 'sold_on', to_jsonb(td - 35), 'RB date');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s6, 'sold_on', td - 35))));
  n := n + 1; if j->'skipped'->0->>'why' not like 'Another sale of that home%' then bad := bad || 'HIS DATE WAS DOUBLED; '; end if;
  perform public.agent_sale_correct(s1, 'sold_on', null);
  -- a correction left on the new date by a sale since removed gives way to this sale's own, and is kept as cleared
  insert into public.sale_corrections (prop_key, sold_on, field, value, set_by) values ('1 rbdc st|st rbton', td - 31, 'bedrooms', '9', 'rb'), ('1 rbdc st|st rbton', td - 31, 'floor_m2', '99', 'rb');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'sold_on', td - 31))));
  select * into r from public.sales_library_read('tim', array[s1]);
  n := n + 1; if (r.bedrooms, r.floor_m2, r.sold_on) is distinct from (4, 99::numeric, td - 31) or not exists (select 1 from public.sale_corrections where value = '9' and cleared_by = 'REINZ moved the date') then bad := bad || 'THE LEFT CORRECTION; '; end if;
  -- the earlier sale of the same home (s6) still shows its own figures
  select * into r from public.sales_library_read('tim', array[s6]);
  n := n + 1; if r.bedrooms <> 3 then bad := bad || 'AN EARLIER SALE TOOK THE CORRECTION; '; end if;
  -- REINZ writes the address another way: kept as held, and said
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'address', '1A Rbdc Street', 'suburb', 'Rbvale'))));
  n := n + 1; if j->'notes'->0->'notes'->>0 not like 'REINZ now writes%' or (select address || suburb from public.market_sales where id = s1) <> '1 Rbdc StreetSaint Rbton' then bad := bad || 'ADDRESS ' || j::text || '; '; end if;
  -- another home's address and another price as well: a wrong match, so nothing changes; the same address with a new price still goes in
  x := (select to_jsonb(m)::text from public.market_sales m where m.id = s1);
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s1, 'address', '1 Rbdc Street', 'suburb', 'Rbvale', 'price', 777000, 'bedrooms', 9))));
  n := n + 1; if j->'skipped'->0->>'why' is distinct from 'The address and the price both differ from the sale named, so nothing was changed' or (j->>'updated')::int <> 0 or (select to_jsonb(m)::text from public.market_sales m where m.id = s1) is distinct from x then bad := bad || 'A WRONG MATCH WENT IN ' || j::text || '; '; end if;
  -- a batch meant as a dry run is never filed for the way it was written
  foreach x in array array['"true"', '1', 'null'] loop
    n := n + 1; begin perform public.agent_sales_import(('{"format":"mre.sales/1","sales":[],"dry_run":' || x || '}')::jsonb); bad := bad || 'DRY_RUN ' || x || ' TAKEN; '; exception when others then if sqlerrm <> 'dry_run must be true or false' then bad := bad || sqlerrm || '; '; end if; end;
  end loop;
  -- a home for sale: the moved date marks it sold when it now fits, as any date change does
  update public.for_sale_homes set address = '3 Rbdc Street', listed_on = td - 59 where id = h1;
  n := n + 1; if (select status from public.for_sale_homes where id = h1) <> 'for_sale' then bad := bad || 'SOLD TOO SOON; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'dry_run', true, 'sales', jsonb_build_array(jsonb_build_object('sale_id', s3, 'sold_on', td - 20))));
  n := n + 1; if (select status from public.for_sale_homes where id = h1) <> 'for_sale' then bad := bad || 'A DRY RUN MARKED A HOME SOLD; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s3, 'sold_on', td - 20))));
  n := n + 1; if (select status || (sale_id = s3)::text from public.for_sale_homes where id = h1) is distinct from 'soldtrue' then bad := bad || 'THE HOME DID NOT SELL; '; end if;
  -- the sale texts (only where nobody real is waiting for one, so never on live's own numbers): a sale whose date moved is never texted
  if not exists (select 1 from public.report_texts) then
    update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
    insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash) values ('Robin', 'Reader', 'rb-care-reader@example.com', repeat('a', 64), 'online', repeat('b', 64)) returning id into run;
    insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to, checked_at, proven_at)
      values (run, 'sold', 'checked', '021 000 0099', '+64210000099', 'Saint Rbton', array['Saint Rbton'], 'RB', now(), now() - interval '1 day', now() - interval '2 days', now());
    delete from public.report_cache where true;
    update public.market_sales set created_at = old_at where suburb = 'Saint Rbton';
    insert into public.market_sales (suburb, sold_on, price, address, bedrooms, property_type, source, created_at) values ('Saint Rbton', td - 2, 910000, '15 Rbdc Street', 3, 'House', 'reinz', now() - interval '1 hour') returning id into s6;
    k := (select count(*) from public.text_log);
    j := public.report_texts_run();
    n := n + 1; if jsonb_array_length(j->'texts') <> 1 or (select sale_ids from public.text_log order by created_at desc limit 1) is distinct from array[s6] then bad := bad || 'THE FIRST TEXT ' || j::text || '; '; end if;
    -- the text went; REINZ then moves that sale's date, and another's, and the next day's run comes round
    update public.text_log set status = 'sent', sent_at = now() - interval '21 hours', created_at = created_at - interval '21 hours' where ref_kind = 'report_texts';
    update public.report_texts set seen_to = pending_to, pending_to = null, last_text_at = now() - interval '21 hours' where id = (select id from public.report_texts limit 1);
    j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s6, 'sold_on', td - 1), jsonb_build_object('sale_id', s1, 'sold_on', td - 1, 'price', 520000))));
    n := n + 1; if (j->>'updated')::int <> 2 then bad := bad || 'TWO DATES ' || j::text || '; '; end if;
    delete from public.report_cache where true;
    j := public.report_texts_run();
    n := n + 1; if jsonb_array_length(j->'texts') <> 0 or (select count(*) from public.text_log) <> k + 1 then bad := bad || 'TEXTED AGAIN, OR ABOUT AN OLD SALE ' || j::text || '; '; end if;
    n := n + 1; if (select string_agg(e->>3, ',') from public.report_cache c, jsonb_array_elements(c.rows) e where e->>0 in (s1::text, s6::text)) is distinct from (td - 1) || ',' || (td - 1) then bad := bad || 'THE REPORT DOES NOT SHOW THE NEW DATES; '; end if;
  end if;
  -- ═══ 1f: after updates that failed ═══
  -- (a plain update first: last month and this one; then the last to finish reached four months back, with failures since)
  update public.sales_runs set status = 'failed', finished_at = now() where status in ('running', 'requested');
  k := (select count(*) from public.sales_runs where status = 'finished');
  if k = 0 then insert into public.sales_runs (trigger, status, started_at, finished_at, from_month, to_month) values ('saturday', 'finished', now() - interval '7 days', now() - interval '7 days', lm, tm); end if;
  update public.sales_runs set from_month = lm, to_month = tm where id = (select id from public.sales_runs where status = 'finished' order by finished_at desc limit 1);
  j := public.agent_sales_run_start('hand');
  n := n + 1; if (j->>'from_month')::date <> lm or (j->>'to_month')::date <> tm then bad := bad || 'A PLAIN UPDATE STARTS FROM ' || (j->>'from_month') || '; '; end if;
  perform public.agent_sales_run_fail((j->>'id')::uuid, 'RB failed');
  update public.sales_runs set from_month = (tm - interval '5 months')::date, to_month = (tm - interval '4 months')::date where status = 'finished';
  j := public.agent_sales_run_start('hand');
  n := n + 1; if (j->>'from_month')::date <> (tm - interval '4 months')::date or (j->>'to_month')::date <> tm then bad := bad || 'AFTER FAILURES IT STARTS FROM ' || (j->>'from_month') || '; '; end if;
  j2 := public.agent_sales_run_finish((j->>'id')::uuid, jsonb_build_object('months', jsonb_build_array(jsonb_build_object('month', to_char(tm - interval '4 months', 'YYYY-MM'), 'reinz_total', 5))));
  n := n + 1; if j2->>'status' <> 'finished' then bad := bad || 'IT COULD NOT FINISH; '; end if;
  -- ═══ 1c, 1d: what held sales are missing ═══
  insert into public.market_sales (suburb, sold_on, price, address, property_type, source, bathrooms, photos, from_comps, gathered_at, created_at) values
    ('Rbvale', td + 400, 700001, '21 Rbdc Street', 'House', 'reinz', null, '[]', false, old_at, old_at), ('Rbvale', td + 399, 700002, '22 Rbdc Street', 'House', 'reinz', 2, '[]', false, old_at, old_at),
    ('Rbvale', td + 398, 700003, '23 Rbdc Street', 'Section', 'reinz', null, '[]', false, old_at, old_at), ('Rbvale', td + 397, 700004, '24 Rbdc Street', 'House', 'reinz', null, '[{"path":"sales/reinz/1/a.jpg","position":1}]', false, old_at, old_at),
    ('Rbvale', td + 396, 700005, '25 Rbdc Street', 'House', 'reinz', null, '[]', true, old_at, old_at), ('Rbvale', td + 395, 700006, '26 Rbdc Street', 'House', 'reinz', null, '[{"path":"sales/reinz/1/a.jpg","position":1}]', false, old_at, old_at);
  s1 := (select id from public.market_sales where price = 700001 and address = '21 Rbdc Street'); s2 := (select id from public.market_sales where price = 700004 and address = '24 Rbdc Street');
  s6 := (select id from public.market_sales where price = 700006 and address = '26 Rbdc Street'); perform public.agent_sale_correct(s6, 'bathrooms', '1', 'RB');
  j := public.agent_sales_gaps(4);
  n := n + 1; if (select string_agg((e->>'address') || ':' || (e->>'needs'), '|') from jsonb_array_elements(j->'sales') with ordinality q(e, o) where e->>'address' like '2_ Rbdc%') is distinct from '21 Rbdc Street:["bathrooms", "photos"]|22 Rbdc Street:["photos"]|23 Rbdc Street:["photos"]|24 Rbdc Street:["bathrooms"]' then bad := bad || 'GAPS ' || (j->'sales')::text || '; '; end if;
  n := n + 1; if jsonb_array_length(j->'sales') <> 4 or (j->'left'->>'sales')::int < 4 or j->'months'->>0 <> to_char(td + 400, 'YYYY-MM') then bad := bad || 'GAPS COUNTS; '; end if;
  -- blanks only: a blank filled, a figure held left alone, its date and reading time too
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(
    jsonb_build_object('sale_id', s1, 'blanks_only', true, 'sold_on', td, 'price', 5, 'bathrooms', 2, 'looked', jsonb_build_array('bathrooms', 'photos')),
    jsonb_build_object('sale_id', s2, 'blanks_only', true, 'photos', jsonb_build_array(jsonb_build_object('path', 'sales/reinz/990001/ab01.jpg')), 'looked', jsonb_build_array('bathrooms', 'other')))));
  select * into r from public.market_sales where id = s1;
  n := n + 1; if (r.price, r.bathrooms, r.sold_on, r.gathered_at) is distinct from (700001, 2::numeric, td + 400, old_at) or r.field_sources->'looked' ? 'bathrooms' or not (r.field_sources->'looked' ? 'photos') then bad := bad || 'BLANKS ONLY ' || to_jsonb(r)::text || '; '; end if;
  n := n + 1; if j->'outcomes'->0->'fields' is distinct from '[{"to":2,"from":null,"field":"bathrooms","corrected":false}]' or (j->'outcomes'->1->>'changed')::boolean then bad := bad || 'BLANKS ONLY SAID ' || j::text || '; '; end if;
  select * into r from public.market_sales where id = s2;
  n := n + 1; if r.photos->0->>'path' <> 'sales/reinz/1/a.jpg' or not (r.field_sources->'looked' ? 'bathrooms') or r.field_sources->'looked' ? 'other' or r.gathered_at <> old_at then bad := bad || 'LOOKED ' || to_jsonb(r)::text || '; '; end if;
  j := public.agent_sales_gaps(4);
  n := n + 1; if exists (select 1 from jsonb_array_elements(j->'sales') e where e->>'id' in (s1::text, s2::text)) then bad := bad || 'ASKED FOR AGAIN; '; end if;
  -- a photo for one that has none
  s2 := (select id from public.market_sales where price = 700002 and address = '22 Rbdc Street');
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s2, 'blanks_only', true, 'looked', jsonb_build_array('photos'), 'photos_earlier', true,
    'photos', jsonb_build_array(jsonb_build_object('path', 'sales/reinz/990001/ab01.jpg'), jsonb_build_object('path', 'sales/reinz/990001/ab02.jpg'))))));
  select * into r from public.market_sales where id = s2;
  n := n + 1; if jsonb_array_length(r.photos) <> 2 or not r.photos_earlier or r.field_sources ? 'looked' then bad := bad || 'PHOTOS FOR ONE WITH NONE; '; end if;
  -- the two flags need the id, or the row could be filed as a new sale
  b := (select count(*) from public.market_sales);
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('address', '27 Rbdc Street', 'suburb', 'Rbvale', 'sold_on', td, 'price', 5, 'blanks_only', true),
    jsonb_build_object('address', '27 Rbdc Street', 'suburb', 'Rbvale', 'sold_on', td, 'price', 5, 'looked', jsonb_build_array('photos')), jsonb_build_object('sale_id', s2, 'blanks_only', 'true', 'price', 5))));
  n := n + 1; if jsonb_array_length(j->'skipped') <> 3 or (select count(*) from public.market_sales) <> b then bad := bad || 'FLAGS WITH NO ID ' || j::text || '; '; end if;
  foreach x in array array['null', '0', '501'] loop
    n := n + 1; begin execute 'select public.agent_sales_gaps(' || x || ')'; bad := bad || 'GAPS TOOK ' || x || '; '; exception when others then if sqlerrm not like 'Ask for%' then bad := bad || sqlerrm || '; '; end if; end;
  end loop;
  -- ═══ 12b: 091's adverts, on top of the one spelling, the named sale and the dry run ═══
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', mid_at, 'sales', jsonb_build_array(
    jsonb_build_object('address', '61 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 25, 'price', 610000), jsonb_build_object('address', 'Rbdc Farm', 'suburb', 'St Rbton', 'sold_on', td - 26, 'price', 620000))));
  s4 := (select id from public.market_sales where address = '61 Rbdc Street'); s5 := (select id from public.market_sales where address = 'Rbdc Farm'); b := (select count(*) from public.market_sales);
  f := jsonb_build_object('format', 'mre.sales/1', 'adverts_only', true, 'gathered_at', mid_at, 'sales', jsonb_build_array(
    jsonb_build_object('address', '61 Rbdc Street', 'suburb', 'St. Rbton', 'sold_on', td - 25, 'price', 610000, 'bedrooms', 9, 'ad_text', 'RB sixty one.'),
    jsonb_build_object('address', 'Rbdc Farm', 'suburb', 'St Rbton', 'sold_on', td - 26, 'price', 620000, 'ad_text', 'RB the farm.'),
    jsonb_build_object('address', '62 Rbdc Street', 'suburb', 'St Rbton', 'sold_on', td - 25, 'price', 610000, 'ad_text', 'RB nobody''s.')));
  j := public.agent_sales_import(f || '{"dry_run":true}');
  n := n + 1; if (j->>'adverts')::int <> 2 or (j->>'updated')::int <> 2 or j->'unmatched' <> '[3]'::jsonb or exists (select 1 from public.market_sales where id in (s4, s5) and ad_text <> '') then bad := bad || 'ADVERTS DRY ' || j::text || '; '; end if;
  j2 := public.agent_sales_import(f);
  n := n + 1; if j2 - 'dry_run' <> j - 'dry_run' then bad := bad || 'ADVERTS DRY AND REAL DIFFER ' || j2::text || '; '; end if;
  n := n + 1; if (select string_agg(m.ad_text || coalesce(m.bedrooms::text, '-') || m.suburb, ',' order by m.price) from public.market_sales m where m.id in (s4, s5)) <> 'RB sixty one.-Saint Rbton,RB the farm.-Saint Rbton' or (select count(*) from public.market_sales) <> b then bad := bad || 'ADVERTS ONLY; '; end if;
  -- the sale named: marked adverts only it takes its advert and nothing else; an older reading never replaces a newer one
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'adverts_only', true, 'sales', jsonb_build_array(jsonb_build_object('sale_id', s4, 'price', 1, 'bedrooms', 9, 'ad_text', 'RB named.'), jsonb_build_object('sale_id', s5, 'price', 1))));
  select * into r from public.market_sales where id = s4;
  n := n + 1; if r.ad_text <> 'RB named.' or r.price <> 610000 or r.bedrooms is not null or (j->>'adverts')::int <> 1 or jsonb_array_length(j->'skipped') <> 1 then bad := bad || 'ADVERT BY SALE_ID ' || j::text || '; '; end if;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'gathered_at', mid_at, 'sales', jsonb_build_array(jsonb_build_object('sale_id', s4, 'ad_text', 'RB older.'))));
  n := n + 1; if (select ad_text from public.market_sales where id = s4) <> 'RB named.' then bad := bad || 'AN OLDER ADVERT WON; '; end if;
  -- empty figures beside an advert are nothing: it is still an advert alone, and the sale keeps its own figures and dates
  select * into r from public.market_sales where id = s4;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s4, 'price', null, 'suburb', null, 'ad_text', 'RB named again.'))));
  n := n + 1; if (j->>'adverts')::int is distinct from 1 or (select m.ad_text <> 'RB named again.' or m.price <> r.price or m.gathered_at is distinct from r.gathered_at from public.market_sales m where m.id = s4) then bad := bad || 'ADVERT WITH EMPTY FIGURES ' || j::text || '; '; end if;
  update public.market_sales set ad_text = r.ad_text, field_sources = r.field_sources where id = s4;
  -- nothing else about the sale moves (one from a comparable stays out of the figures), another home's advert is refused, and one filed before any advert was read still takes an older one
  update public.market_sales set from_comps = true, ad_text = '', field_sources = field_sources - 'ad_text' where id = s5 returning gathered_at into old_at;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'adverts_only', true, 'gathered_at', mid_at - interval '9 days', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s5, 'ad_text', 'RB read earlier.'),
    jsonb_build_object('sale_id', s4, 'address', '99 Rbdc Street', 'suburb', 'St Rbton', 'price', 5, 'ad_text', 'RB another home.'))));
  select * into r from public.market_sales where id = s5;
  n := n + 1; if r.ad_text <> 'RB read earlier.' or not r.from_comps or r.gathered_at <> old_at or j->'skipped'->0->>'why' not like 'The address and the price both differ%' then bad := bad || 'A NAMED ADVERT DID MORE: ' || j::text || '; '; end if;
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s5, 'ad_text', 'RB by itself.'))));
  select * into r from public.market_sales where id = s5; n := n + 1; if r.ad_text <> 'RB by itself.' or not r.from_comps or r.gathered_at <> old_at then bad := bad || 'AN ADVERT BY ITSELF DID MORE; '; end if;
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'adverts_only', true, 'sales', jsonb_build_array(jsonb_build_object('sale_id', s5, 'blanks_only', true, 'ad_text', 'RB over it.'))));
  n := n + 1; if (select ad_text from public.market_sales where id = s5) <> 'RB by itself.' then bad := bad || 'BLANKS ONLY REPLACED AN ADVERT; '; end if;
  perform public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s5, 'price', 625000, 'ad_text', 'RB with its price.'))));
  n := n + 1; if (select price || ad_text from public.market_sales where id = s5) <> '625000RB with its price.' then bad := bad || 'A FIGURE SENT WITH AN ADVERT WAS DROPPED; '; end if;
  -- blanks only: an advert goes on where there is none, and never over one
  update public.market_sales set ad_text = '', field_sources = field_sources - 'ad_text' where id = s5;
  j := public.agent_sales_import(jsonb_build_object('format', 'mre.sales/1', 'sales', jsonb_build_array(jsonb_build_object('sale_id', s4, 'blanks_only', true, 'ad_text', 'RB over it.', 'bedrooms', 4), jsonb_build_object('sale_id', s5, 'blanks_only', true, 'ad_text', 'RB a blank.'))));
  n := n + 1; if (select ad_text || bedrooms from public.market_sales where id = s4) <> 'RB named.4' or (select ad_text from public.market_sales where id = s5) <> 'RB a blank.' then bad := bad || 'BLANKS ONLY AND ADVERTS ' || j::text || '; '; end if;
  perform public.agent_sale_correct(s4, 'ad_text', '"RB as Tim has it."');
  n := n + 1; if public.sale_advert(s4) <> 'RB as Tim has it.' then bad := bad || 'A CORRECTED ADVERT; '; end if;
  -- ═══ 13: the advertisement never says how to reach Tim ═══
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB ad', 'RB 5 Rbdc Street, St Rbton', 'draft', '{"v":1}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into a2;
  b := (select count(*) from public.appraisal_snapshots); b2 := (select count(*) from public.appraisal_mail);
  for r in select * from (values ('{"title":"RB home","paras":["Sunny.","Questions, {{reach}}."]}', true), ('{"title":"RB {{reach}}","paras":["Sunny."]}', true), ('{"ticked":false,"title":"RB","paras":["{{reach}}"]}', false), ('{"title":"RB home","paras":["Contact RB, today."]}', false)) v(ad, stops) loop
    update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'home', 'stage', 3, 'label', 'RB', 'photos', '[]'::jsonb, 'details', '[]'::jsonb, 'ad', r.ad::jsonb)) where id = a2;
    n := n + 1;
    begin
      perform public.agent_appraisal_send(a2, array['rb-care-owner@example.com'], 'RB subject', E'Hello Robin,\n\n[the appraisal link]\n\nTim');
      if r.stops then bad := bad || 'SENT WITH THE CONTACT LINE IN THE ADVERTISEMENT; '; end if;
      raise exception 'rb undo';
    exception when others then
      if r.stops and sqlerrm !~ '^The mockup advertisement holds your contact line \(\{\{reach\}\}\)\. The advertisement doesn''t say how to reach you\. Open Sections, end it with a call to action such as "Contact [^ ,]+, today\.", save, then send\.$' then bad := bad || 'THE WORDS: ' || sqlerrm || '; ';
      elsif not r.stops and sqlerrm <> 'rb undo' then bad := bad || 'A GOOD ONE WAS REFUSED: ' || sqlerrm || '; '; end if;
    end;
  end loop;
  n := n + 1; if (select count(*) from public.appraisal_snapshots) <> b or (select count(*) from public.appraisal_mail) <> b2 then bad := bad || 'SOMETHING WAS SENT; '; end if;
  -- ═══ 14: a library photo once on a comparable ═══
  c1 := (select id from public.appraisal_comps where appraisal_id = a1 order by position, id limit 1);
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (a1, 7, 'sold', '31 Rbdc Street', 'Rbvale', 500000, td - 40) returning id into c3;
  insert into storage.objects (bucket_id, name, metadata) select 'appraisal-media', 'appraisals/' || a1 || '/comps/' || c || '/rb' || i || '.jpg', '{"mimetype":"image/jpeg","size":"1000"}' from unnest(array[c1, c3]) c, generate_series(1, 8) i;
  insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb1.jpg', 'reinz_990001_ab01.jpg');
  n := n + 1; begin insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb2.jpg', 'reinz_990001_ab01.jpg'); bad := bad || 'THE SAME LIBRARY PHOTO TWICE; ';
    exception when unique_violation then if sqlerrm <> 'duplicate key value violates unique constraint "appraisal_media_library_once"' then bad := bad || 'THE REFUSAL: ' || sqlerrm || '; '; end if; end;
  n := n + 1; begin
    insert into public.appraisal_media (appraisal_id, comp_id, path, file_name) values (a1, c3, 'appraisals/' || a1 || '/comps/' || c3 || '/rb3.jpg', 'reinz_990001_ab01.jpg'), (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb4.jpg', 'reinz_990001_ab02.jpg'),
      (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb5.jpg', 'IMG_1.jpg'), (a1, c1, 'appraisals/' || a1 || '/comps/' || c1 || '/rb6.jpg', 'IMG_1.jpg'), (a1, null, 'appraisals/' || a1 || '/comps/' || c1 || '/rb7.jpg', 'reinz_990001_ab01.jpg'), (a1, null, 'appraisals/' || a1 || '/comps/' || c1 || '/rb8.jpg', 'reinz_990001_ab01.jpg');
    exception when others then bad := bad || 'A PHOTO THAT IS FINE WAS REFUSED: ' || sqlerrm || '; '; end;
  -- ═══ who may ask ═══
  perform set_config('request.jwt.claims', other, true);
  foreach x in array array['agent_sales_suburb_names()', 'agent_sales_gaps()', 'agent_sales_import(''{"format":"mre.sales/1","sales":[],"dry_run":true}'')'] loop
    n := n + 1; begin execute 'select public.' || x; bad := bad || 'ANSWERED A STRANGER: ' || x || '; '; exception when others then if sqlerrm <> 'Agent only' then bad := bad || 'STRANGER ' || sqlerrm || '; '; end if; end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
  set constraints all immediate;
  raise exception 'ROLLBACK 095: % (nothing kept)', case when bad = '' then 'all ' || n || ' checks passed' else 'PROBLEMS of ' || n || ': ' || bad end;
end $t$;
