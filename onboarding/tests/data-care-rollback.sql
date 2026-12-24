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
    'for_sale_homes_rules', 'agent_for_sale_near', 'agent_for_sale_list', 'sales_file'];
  fresh text[] := array['suburb_one_spelling', 'agent_sales_suburb_names'];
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
  n := n + 1; if has_function_privilege('anon', 'public.agent_sales_suburb_names(timestamptz)', 'execute')
    or has_function_privilege('authenticated', 'public.suburb_one_spelling()', 'execute') then bad := bad || 'GRANTS OF THE NEW FUNCTIONS; '; end if;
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
  foreach x in array array['St Rbton', 'saint rbton', 'ST. RBTON', ' St   Rbton '] loop
    j := public.appraisal_suburb_sales(x);
    n := n + 1; if jsonb_array_length(j->'rows') <> 4 or lower(j->>'area') <> 'saint rbton and rbvale' then bad := bad || 'SUBURB YEAR FOR ' || x || ': ' || jsonb_array_length(j->'rows') || ' ' || (j->>'area') || '; '; end if;
    n := n + 1; if (public.agent_sales_medians(jsonb_build_object('suburb', x))->'kinds'->'home'->>'n')::int is distinct from 4 then bad := bad || 'MEDIANS FOR ' || x || '; '; end if;
    n := n + 1; if (public.sales_medians(array[lower(x)], td - 100, td)->'kinds'->'home'->>'n')::int is distinct from 3 then bad := bad || 'SALES MEDIANS FOR ' || x || '; '; end if;
  end loop;
  n := n + 1; if (public.agent_sales_medians(jsonb_build_object('group', g1))->'kinds'->'home'->>'n')::int is distinct from 4 then bad := bad || 'GROUP MEDIANS; '; end if;
  n := n + 1; if (public.agent_sales_library(jsonb_build_object('group', g1))->>'total')::int is distinct from 4 then bad := bad || 'LIBRARY GROUP; '; end if;
  for r in select * from (values ('st rbton', 3), ('St. Rbton', 3), ('saint rbton', 3), ('rbdc street st rb', 3), ('1 rbdc street saint rbton', 1), ('rbdc st', 4)) v(q, want) loop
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
  -- ═══ who may ask ═══
  perform set_config('request.jwt.claims', other, true);
  foreach x in array array['agent_sales_suburb_names()'] loop
    n := n + 1; begin execute 'select public.' || x; bad := bad || 'ANSWERED A STRANGER: ' || x || '; '; exception when others then if sqlerrm <> 'Agent only' then bad := bad || 'STRANGER ' || sqlerrm || '; '; end if; end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
  set constraints all immediate;
  raise exception 'ROLLBACK 095: % (nothing kept)', case when bad = '' then 'all ' || n || ' checks passed' else 'PROBLEMS of ' || n || ': ' || bad end;
end $t$;
