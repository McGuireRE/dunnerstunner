-- Rollback test for migration 117 (tenure in the comparison). tests/tenure-rollback.js puts the whole migration inside the block, so one statement
-- applies it, runs the checks and then raises, which undoes it all: no column, no function, no row is kept. A line in CAPITALS means something was wrong.
-- Written to run on the local stand-in (tests/seal-build.sh) and, once Tim says "ready", as the practice run on live. It writes invented homes only
-- (every address is in a made-up Rbvale), prints true and false only, and sends no email (its test send only writes rows).
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; e jsonb; td date := (now() at time zone 'Pacific/Auckland')::date;
  pid uuid; aid uuid; aid2 uuid; nid uuid; sid uuid; s1 uuid; s2 uuid; h1 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; c0 uuid; cl uuid; sent0 jsonb;
who text := (select u.id::text from auth.users u join public.agents a on lower(u.email) = lower(a.email) limit 1);
  agent text; b_views text; b_comps text; b_snaps text; b_sales text; b_homes text; b_funcs text; b_pol text; b_trg text; b_acl text;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', coalesce(who, '00000000-0000-4000-8000-0000000000e4'), 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  -- a copy sent before 117 (look 14)
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB sent', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid, 1, 'sold', '12 Sample Street', 'Rbvale', 600000, td - 10) returning id into c0;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  select content into sent0 from public.appraisal_snapshots where id = sid;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_views from public.appraisal_views q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_comps from public.appraisal_comps q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_snaps from public.appraisal_snapshots q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sales from public.market_sales q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_homes from public.for_sale_homes q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build');
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into b_pol from pg_policies q;
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal;
  select string_agg(proname || coalesce(proacl::text, ''), ',' order by proname) into b_acl from pg_proc where pronamespace = 'public'::regnamespace and proname in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build');

  __MIGRATION__

  -- ── nothing already there is changed ──
  CHECK('no appraisal, sealed copy, comparable, sale or home for sale changed',
    (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q) = b_views and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q) = b_snaps
    and (select md5(coalesce(string_agg((to_jsonb(q) - 'tenure' - 'tenure_source')::text, '|' order by q.id), '')) from public.appraisal_comps q) = b_comps
    and (select md5(coalesce(string_agg((to_jsonb(q) - 'tenure' - 'tenure_source')::text, '|' order by q.id), '')) from public.market_sales q) = b_sales
    and (select md5(coalesce(string_agg((to_jsonb(q) - 'tenure' - 'tenure_source')::text, '|' order by q.id), '')) from public.for_sale_homes q) = b_homes);
  CHECK('no other function, policy or trigger changed',
    (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
       and p.proname not in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build', 'agent_comp_tenure', 'appraisal_comp_tenure', 'tenure_address_moved', 'tenure_same_home', 'tenure_known', 'tenure_give', 'tenure_key')) = b_funcs
    and (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = b_pol
    and (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname not in ('appraisal_comps_c_tenure', 'market_sales_tenure', 'for_sale_homes_s_tenure')) = b_trg);
  CHECK('who may call what', has_function_privilege('authenticated', 'public.agent_comp_tenure(uuid,text,text,text,text)', 'execute') and not has_function_privilege('anon', 'public.agent_comp_tenure(uuid,text,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'public.appraisal_comp_tenure()', 'execute') and not has_function_privilege('authenticated', 'public.tenure_same_home(text,text,text,text)', 'execute') and not has_function_privilege('authenticated', 'public.tenure_address_moved()', 'execute')
    and not has_function_privilege('authenticated', 'public.tenure_known(text,text,uuid,uuid)', 'execute') and not has_function_privilege('authenticated', 'public.tenure_give(text,text,uuid,uuid,text,text,boolean)', 'execute') and not has_function_privilege('anon', 'public.tenure_give(text,text,uuid,uuid,text,text,boolean)', 'execute'));
  CHECK('the three changed functions can be called by exactly who could before', (select string_agg(proname || coalesce(proacl::text, ''), ',' order by proname) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('ap_subject', 'agent_appraisal_new_version', 'appraisal_snapshot_build')) = b_acl);

  -- ── the columns take one of the five words, with where it came from, or neither ──
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('1 Rbone Street', 'Rbvale', td - 30, 610000, 'reinz') returning id into s1;
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('2 Rbtwo Street', 'Rbvale', td - 40, 620000, 'reinz') returning id into s2;
  REFUSED('a word that isn''t ours', $q$update public.market_sales set tenure = 'Fee simple', tenure_source = 'tim' where id = $q$ || quote_literal(s1), 'market_sales_tenure_ok');
  REFUSED('a tenure with no source', $q$update public.market_sales set tenure = 'Freehold' where id = $q$ || quote_literal(s1), 'market_sales_tenure_ok');
  REFUSED('another source', $q$update public.market_sales set tenure = 'Freehold', tenure_source = 'relab' where id = $q$ || quote_literal(s1), 'market_sales_tenure_ok');

  -- ── only Tim ──
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB draft', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}',
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB other', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, '{"v":1}', '{}', '[]') returning id into nid;
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000e5","email":"rb-owner@example.com","role":"authenticated","aal":"aal2"}', true);
  REFUSED('a seller', 'select public.agent_comp_tenure(' || quote_literal(c0) || $q$, 'Freehold')$q$, 'Agent only');
  perform set_config('request.jwt.claims', '', true);
  REFUSED('nobody signed in', 'select public.agent_comp_tenure(' || quote_literal(c0) || $q$, 'Freehold')$q$, 'Agent only');
  perform set_config('request.jwt.claims', agent, true);

  -- ── what the land records say is kept with the sale, for the next appraisal ──
  c1 := (public.agent_comp_from_sale(aid2, s1)->>'id')::uuid; c2 := (public.agent_comp_from_sale(nid, s1)->>'id')::uuid;
  CHECK('a comparable from a sale with none starts empty', (select tenure is null and tenure_source is null from public.appraisal_comps where id = c1));
  j := public.agent_comp_tenure(c1, 'Cross-lease', 'linz', '1 Rbone Street', 'Rbvale');
  CHECK('found: kept on the comparable and the sale', j->>'tenure' = 'Cross-lease' and j->>'tenure_source' = 'linz' and (j->>'kept')::boolean and (select tenure = 'Cross-lease' and tenure_source = 'linz' from public.market_sales where id = s1) and (select tenure is null from public.appraisal_comps where id = c2));
  j := public.agent_comp_tenure(c2, 'Unit title', 'linz', '99 Rbelse Street', 'Rbvale');
  CHECK('an answer for another address is left out', not (j->>'kept')::boolean and j->>'tenure' is null and (select tenure = 'Cross-lease' from public.market_sales where id = s1));
  delete from public.appraisal_comps where id = c2; c2 := (public.agent_comp_from_sale(nid, s1)->>'id')::uuid;
  CHECK('the next appraisal has it already', (select tenure = 'Cross-lease' and tenure_source = 'linz' from public.appraisal_comps where id = c2));
  -- his tap: over the land records, on the sale, and on his other draft; never the other way round
  j := public.agent_comp_tenure(c1, 'Unit title');
  CHECK('his tap goes to the sale and his other draft', j->>'tenure_source' = 'tim' and (select tenure = 'Unit title' and tenure_source = 'tim' from public.market_sales where id = s1) and (select tenure = 'Unit title' and tenure_source = 'tim' from public.appraisal_comps where id = c2));
  j := public.agent_comp_tenure(c1, 'Freehold', 'linz', '1 Rbone Street', 'Rbvale');
  CHECK('the land records never replace his tap', not (j->>'kept')::boolean and j->>'tenure' = 'Unit title' and (select tenure = 'Unit title' and tenure_source = 'tim' from public.market_sales where id = s1));
  update public.appraisal_comps set tenure = null, tenure_source = null where id = c2; j := public.agent_comp_tenure(c2, 'Freehold', 'linz', '1 Rbone Street', 'Rbvale');
  CHECK('nor on the sale', (select tenure = 'Unit title' from public.market_sales where id = s1));
  j := public.agent_comp_tenure(c2, 'Leasehold'); CHECK('his tap on one draft leaves his own tap on another', (select tenure = 'Unit title' from public.appraisal_comps where id = c1) and (select tenure = 'Leasehold' from public.market_sales where id = s1));
  REFUSED('a word that isn''t ours', 'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, 'Unknown')$q$, 'Pick a tenure');
  REFUSED('no word', 'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, null)$q$, 'Pick a tenure');
  REFUSED('another source', 'select public.agent_comp_tenure(' || quote_literal(c1) || $q$, 'Freehold', 'ai')$q$, 'Unknown source');
  REFUSED('no such comparable', $q$select public.agent_comp_tenure('00000000-0000-4000-8000-00000000dead', 'Freehold')$q$, 'isn''t there');

  -- ── one not linked, and its address ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, compare_text, compare_ticked, private_note) values (aid2, 2, 'context', '3 Rbthree Street', 'Rbvale', 630000, 'This home is much like yours. RB words.', true, 'RB private') returning id into c3;
  j := public.agent_comp_tenure(c3, 'Cross-lease', 'linz', '3 Rbthree Street', 'Rbvale');
  update public.appraisal_comps set price = 631000, address = '3  Rbthree St' where id = c3;
  CHECK('the same address written another way keeps it', (select tenure = 'Cross-lease' and price = 631000 from public.appraisal_comps where id = c3));
  update public.appraisal_comps set address = '33 Rbthree Street' where id = c3;
  CHECK('another address lets go of what was read for the old one', (select tenure is null and tenure_source is null from public.appraisal_comps where id = c3));
  j := public.agent_comp_tenure(c3, 'Leasehold'); update public.appraisal_comps set address = '3 Rbthree Street' where id = c3;
  CHECK('his own tap stays', (select tenure = 'Leasehold' and tenure_source = 'tim' from public.appraisal_comps where id = c3));
  update public.market_sales set tenure = 'Freehold', tenure_source = 'linz' where id = s2; update public.market_sales set price = 621000 where id = s2;
  CHECK('a sale keeps it when something else changes', (select tenure = 'Freehold' from public.market_sales where id = s2));
  update public.market_sales set address = '22 Rbtwo Street' where id = s2; CHECK('a sale whose address changed lets it go', (select tenure is null and tenure_source is null from public.market_sales where id = s2));

  -- ── a home for sale: kept with it, and followed when it sells ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (aid2, 3, 'listed', '4 Rbfour Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id, for_sale_id into c4, h1;
  j := public.agent_comp_tenure(c4, 'Freehold', 'linz', '4 Rbfour Street', 'Rbvale');
  CHECK('kept with the home for sale', h1 is not null and (select tenure = 'Freehold' and tenure_source = 'linz' from public.for_sale_homes where id = h1));
  delete from public.appraisal_comps where appraisal_id = nid; j := public.agent_comp_from_for_sale(nid, array[h1]);
  CHECK('the next appraisal has it already (for sale)', (select tenure = 'Freehold' and tenure_source = 'linz' from public.appraisal_comps where appraisal_id = nid and for_sale_id = h1));
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('4 Rbfour Street', 'Rbvale', td, 705000, 'reinz');
  j := public.agent_comp_for_sale_swap(c4);
  CHECK('shown as a recent sale: it stays, and the sale has it too', (select c.status = 'sold' and c.tenure = 'Freehold' and s.tenure = 'Freehold' and s.tenure_source = 'linz' from public.appraisal_comps c join public.market_sales s on s.id = c.sale_id where c.id = c4));

  -- ── his word stays with the home: when it sells, on an updated version, on one never picked from the library, and at another sale of it ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (nid, 20, 'listed', '6 Rbsix Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id, for_sale_id into c4, h1;
  j := public.agent_comp_tenure(c4, 'Unit title');
  insert into public.market_sales (address, suburb, sold_on, price, source) values ('6 Rbsix Street', 'Rbvale', td, 705000, 'reinz') returning id into s2;
  CHECK('sold: the home is marked with its sale', (select status = 'sold' and sale_id = s2 and tenure = 'Unit title' and tenure_source = 'tim' from public.for_sale_homes where id = h1));
  c5 := (public.agent_comp_from_sale(aid2, s2)->>'id')::uuid;
  CHECK('and that sale, added to another appraisal, has his word', (select tenure = 'Unit title' and tenure_source = 'tim' from public.appraisal_comps where id = c5) and (select tenure = 'Unit title' and tenure_source = 'tim' from public.market_sales where id = s2));
  j := public.agent_comp_tenure(c5, 'Freehold', 'linz', '6 Rbsix Street', 'Rbvale'); CHECK('which the land records don''t replace', not (j->>'kept')::boolean and j->>'tenure' = 'Unit title');
  delete from public.appraisal_comps where id in (c4, c5);
  -- both sides have one: his wins, whichever side it is on
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (nid, 21, 'listed', '7 Rbseven Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id into c4;
  j := public.agent_comp_tenure(c4, 'Freehold', 'linz', '7 Rbseven Street', 'Rbvale');
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('7 Rbseven Street', 'Rbvale', td, 705000, 'reinz', 'Cross-lease', 'tim') returning id into s2; j := public.agent_comp_for_sale_swap(c4);
  CHECK('his on the sale: the comparable takes it', (select sale_id = s2 and tenure = 'Cross-lease' and tenure_source = 'tim' from public.appraisal_comps where id = c4));
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, listed_on, method) values (nid, 22, 'listed', '8 Rbeight Street', 'Rbvale', 700000, td - 20, 'Asking price') returning id into c5;
  j := public.agent_comp_tenure(c5, 'Unit title');
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('8 Rbeight Street', 'Rbvale', td, 705000, 'reinz', 'Freehold', 'linz') returning id into s2; j := public.agent_comp_for_sale_swap(c5);
  CHECK('his on the comparable: the sale takes it', (select c.sale_id = s2 and c.tenure = 'Unit title' and s.tenure = 'Unit title' and s.tenure_source = 'tim' from public.appraisal_comps c, public.market_sales s where c.id = c5 and s.id = s2));
  delete from public.appraisal_comps where id in (c4, c5);
  -- typed by hand, never linked: it is filed in the library, and his tap reaches it there; typed again, it has it already
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, source) values (nid, 23, 'sold', '10 Rbten Street', 'Rbvale', 640000, td - 6, 'tim') returning id into c4;
  j := public.agent_comp_tenure(c4, 'Leasehold'); CHECK('typed by hand: the library''s sale has his tap', (select count(*) = 1 and bool_and(tenure = 'Leasehold' and tenure_source = 'tim') from public.market_sales where address = '10 Rbten Street') and (select sale_id is null from public.appraisal_comps where id = c4));
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, source) values (aid2, 24, 'context', '10 Rbten Street', 'Rbvale', 640000, td - 6, 'tim') returning id into c5; CHECK('typed again: it is there already', (select tenure = 'Leasehold' and tenure_source = 'tim' from public.appraisal_comps where id = c5));
  delete from public.appraisal_comps where id in (c4, c5);
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (nid, 26, 'context', '16 Rbsixteen Street', 'Rbvale', 640000) returning id into c4;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (aid2, 26, 'context', '16 Rbsixteen St', 'Rbvale', 640000) returning id into c5;
  j := public.agent_comp_tenure(c4, 'Cross-lease'); CHECK('neither in a list: his tap still reaches his other draft', (select tenure = 'Cross-lease' and tenure_source = 'tim' from public.appraisal_comps where id = c5));
  delete from public.appraisal_comps where id in (c4, c5);
  -- tapped wrong, then put right: his other draft follows, both times; one he tapped differently there stays
  c4 := (public.agent_comp_from_sale(aid2, s2)->>'id')::uuid; c5 := (public.agent_comp_from_sale(nid, s2)->>'id')::uuid;
  j := public.agent_comp_tenure(c4, 'Leasehold'); j := public.agent_comp_tenure(c4, 'Freehold');
  CHECK('put right: the other draft follows', (select tenure = 'Freehold' and tenure_source = 'tim' from public.appraisal_comps where id = c5) and (select tenure = 'Freehold' from public.market_sales where id = s2));
  j := public.agent_comp_tenure(c5, 'Cross-lease'); j := public.agent_comp_tenure(c5, 'Unit title'); update public.appraisal_comps set tenure = 'Leasehold' where id = c4; j := public.agent_comp_tenure(c5, 'Freehold');
  CHECK('a different answer tapped there stays', (select tenure = 'Leasehold' from public.appraisal_comps where id = c4)); delete from public.appraisal_comps where id in (c4, c5);
  -- the same home on an appraisal already sent: the tap saves, and the sent one is left alone
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (nid, 27, 'context', '12 Sample Street', 'Rbvale', 600000) returning id into c4;
  j := public.agent_comp_tenure(c4, 'Unit title'); CHECK('the same home on a sent appraisal is left alone', (j->>'kept')::boolean and (select tenure is null and tenure_source is null from public.appraisal_comps where id = c0)); delete from public.appraisal_comps where id = c4;
  -- his word comes before the land records', wherever each is; and one sold under a slightly different address (matched by its listing) is still one home
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('18 Rbeighteen Street', 'Rbvale', td - 400, 500000, 'reinz', 'Unit title', 'tim');
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('18 Rbeighteen Street', 'Rbvale', td - 3, 640000, 'reinz', 'Freehold', 'linz') returning id into s2;
  c4 := (public.agent_comp_from_sale(nid, s2)->>'id')::uuid; CHECK('his word first, wherever it is', (select tenure = 'Unit title' and tenure_source = 'tim' from public.appraisal_comps where id = c4)); delete from public.appraisal_comps where id = c4;
  insert into public.for_sale_homes (address, suburb, status, method, price, listed_on, source, listing_id) values ('19 Rbnineteen Street', 'Rbvale', 'for_sale', 'Asking price', 700000, td - 20, 'tim', 'RBL-19') returning id into h1;
  insert into public.market_sales (address, suburb, sold_on, price, source, listing_id) values ('19A Rbnineteen Street', 'Rbvale', td, 705000, 'reinz', 'RBL-19') returning id into s2;
  CHECK('set up: sold as another address', (select sale_id = s2 from public.for_sale_homes where id = h1));
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, for_sale_id) values (nid, 28, 'context', '19 Rbnineteen Street', 'Rbvale', 700000, h1) returning id into c4;
  j := public.agent_comp_tenure(c4, 'Cross-lease'); CHECK('a tap reaches the sale it was sold as', (select tenure = 'Cross-lease' and tenure_source = 'tim' from public.market_sales where id = s2));
  delete from public.appraisal_comps where id = c4; update public.for_sale_homes set tenure = null, tenure_source = null where id = h1;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, for_sale_id) values (nid, 28, 'context', '19 Rbnineteen Street', 'Rbvale', 700000, h1) returning id into c4;
  CHECK('and is read back from it', (select tenure = 'Cross-lease' and tenure_source = 'tim' from public.appraisal_comps where id = c4)); delete from public.appraisal_comps where id = c4;
  -- an address put right keeps his tap on this comparable, and doesn't write it on the other address's sale
  insert into public.market_sales (address, suburb, sold_on, price, source, tenure, tenure_source) values ('41 Rbex Street', 'Rbvale', td - 3, 640000, 'reinz', 'Freehold', 'linz') returning id into s2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price) values (nid, 29, 'context', '14 Rbex Street', 'Rbvale', 640000) returning id into c4; j := public.agent_comp_tenure(c4, 'Cross-lease');
  update public.appraisal_comps set address = '41 Rbex Street' where id = c4; CHECK('an address put right writes nothing on that home', (select tenure = 'Cross-lease' from public.appraisal_comps where id = c4) and (select tenure = 'Freehold' and tenure_source = 'linz' from public.market_sales where id = s2));
  delete from public.appraisal_comps where id = c4;
  CHECK('a flat, level or number the key leaves out: never the same home', not exists (select 1 from (values ('Apartment 5, Level 2, 14 Rbex Street', 'Apartment 5, Level 2, 20 Rbother Road'), ('Unit 3, Rbcourt, 14 Rbex Street', 'Unit 3, Rbcourt, 20 Rbother Road'), ('Flat 2, Rear, 14 Rbex Street', 'Flat 2, Rear, 20 Rbother Road'),
      ('1st Floor, 14 Rbex Street', '1st Floor, 20 Rbother Road'), ('14 Rbex Street, Flat 2', '14 Rbex Street, Flat 3'), ('14 Rbex Street, Flat 2', '14 Rbex Street'), ('14 Rbex Street, 2', '14 Rbex Street'), ('14 Rbex Street', '16 Rbex Street'), ('14 Rbex Street Flat 2', '14 Rbex Street'), ('14 Rbex Street, Townhouse B', '14 Rbex St'), ('14 Rbex Street, Suite B', '14 Rbex St'), ('14 Rbex Street #2', '14 Rbex St'), ('Flat B, 14 Rbex Street', '14 Rbex Street'), ('14 Rbex Street, Upper', '14 Rbex Street, Lower'), ('14 Rbex Street, Upper', '14 Rbex St'), ('14 Rbex Street, B', '14 Rbex St'),
      ('14 Highgate Flat 2', '14 Highgate'), ('14 Highgate, Flat 2', '14 Highgate'), ('14 Highgate, Flat 2', '14 Highgate, Flat 3'), ('14 Rbex Rd 2', '14 Rbex Rd'), ('14 Rbex Rd 2', '14 Rbex Rd 3'),
      ('14 Highgate, Flat 2, Rb Hill', '14 Highgate, Flat 3, Rb Hill'), ('14 Highgate, Flat 2, Rb Hill', '14 Highgate, Rb Hill'), ('14 Highgate, Flat 2, Rb Hill', '14 Highgate'), ('14 Highgate Flat 2, Rb Hill', '14 Highgate, Rb Hill'), ('14 Highgate, Upper, Rb Hill', '14 Highgate, Rb Hill'), ('14 The Cove, Unit B, St Rbclair', '14 The Cove, St Rbclair'),
      ('14 Rbex Street, Penthouse', '14 Rbex Street'), ('14 Rbex Street, Basement', '14 Rbex Street'), ('14 Rbex Street, Duplex A', '14 Rbex Street, Duplex B'), ('14 Rbex Street, Tower B', '14 Rbex Street'), ('14 Rbex Street, 1002', '14 Rbex Street'), ('14 Rbex Street, Upper.', '14 Rbex Street'), ('14 Rbex Street, Flat.B', '14 Rbex Street'), ('14 Rbex Street, FlatB', '14 Rbex Street'), ('14 Rbex Street, Left', '14 Rbex Street, Right Hand Side'), ('14 Rbex Street, GF, Rbvale', '14 Rbex Street'), ('14 Rbex Street (Boatshed)', '14 Rbex Street'), ('14 Rbex Street, Flat.B', '14 Rbex Street, Flat.C'), ('14 Rbex Street, Rear.Upper', '14 Rbex Street'), ('14 Rbex Street, Ground', '14 Rbex Street'), ('14 Rbex Street, Second Dwelling', '14 Rbex Street'), ('14 Rbex Street, 1st Fl', '14 Rbex Street'), ('14 Rbex Street, B Rbvale', '14 Rbex Street'), ('14 Rbex Street,' || chr(160) || 'B', '14 Rbex Street')) q(a, b) where public.tenure_same_home(a, 'Rbvale', b, 'Rbvale'))
    and public.tenure_same_home('14 Rbex Street, Rbvale 9012', 'Rbvale', '14 Rbex St', 'Rbvale') and public.tenure_same_home('Lot 3, 14 Rbex Street', 'Rbvale', 'Lot 3 14 Rbex St', 'Rbvale') and public.tenure_same_home('Lot 3 Rbex Street', 'Rbvale', 'Lot 3 Rbex St', 'Rbvale')
    and public.tenure_same_home('14 Upper Rbex Street', 'Rbvale', '14 Upper Rbex St', 'Rbvale') and public.tenure_same_home('14 Rbex Road, RD 2, Rbvale 9076, New Zealand', 'Rbvale', '14 Rbex Rd', 'Rbvale') and public.tenure_same_home('B/14 Rbex Street', 'Rbvale', 'B/14 Rbex St', 'Rbvale')
    and public.tenure_same_home('14 Highgate, Rb Hill', 'Rb Hill', '14 Highgate', 'Rb Hill') and public.tenure_same_home('14 The Cove, St Rbclair, Dunedin 9012', 'Saint Rbclair', '14 The Cove', 'St Rbclair') and public.tenure_same_home('14 Rbex Rd., R.D. 2, Rbvale', 'Rbvale', '14 Rbex Road', 'Rbvale')
    and public.tenure_same_home('14 Highgate', 'Rbvale', '14 Highgate, Rbvale 9010, NZ', 'Rbvale') and public.tenure_same_home('2/14 Highgate', 'Rbvale', 'Flat 2, 14 Highgate', 'Rbvale') and public.tenure_same_home('14 State Highway 1', 'Rbvale', '14  State Highway 1, Rbvale', 'Rbvale') and public.tenure_same_home('2/14 Rbex Street', 'Rbvale', 'Unit 2, 14 Rbex Street, Rbvale', 'Rbvale') and not public.tenure_same_home('14 Rbex Street', 'Rbvale', '14 Rbex Street', 'Rbother'));
  -- an address read without its number is only ever the same home word for word
  CHECK('two villas with one number in two places are two homes', not public.tenure_same_home('Villa 5, 14 Rbex Street', 'Rbvale', 'Villa 5, 20 Rbother Road', 'Rbvale') and public.tenure_same_home('Villa 5, 14 Rbex Street', 'Rbvale', 'villa 5,  14 Rbex Street', 'Rbvale')
    and public.tenure_same_home('Flat 2, 14 Rbex Street', 'Rbvale', '2/14 Rbex St', 'Rbvale') and not public.tenure_same_home('14 Rbex Street', 'Rbvale', '2/14 Rbex Street', 'Rbvale') and not public.tenure_same_home(null, null, null, null));
  -- ticked wording that mentions how a home is owned is unticked when this home's changes; other wording, or the same tenure again, keeps its tick
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on, tenure, tenure_source, compare_text, compare_ticked) values (nid, 25, 'context', '11 Rbten Street', 'Rbvale', 640000, td - 6, 'Cross-lease', 'linz', 'Much alike. Yours is also freehold, which buyers often prefer.', true) returning id into c4;
  CHECK('kept ticked to start with', (select compare_ticked from public.appraisal_comps where id = c4)); j := public.agent_comp_tenure(c4, 'Cross-lease'); CHECK('the same again: still ticked', (j->>'compare_ticked')::boolean);
  j := public.agent_comp_tenure(c4, 'Freehold'); CHECK('changed: unticked, and the page is told', not (j->>'compare_ticked')::boolean and (select not compare_ticked and compare_text like 'Much alike.%' from public.appraisal_comps where id = c4));
  -- on his other draft: unticked there, and he is told which; the first answer for a home, and words ticked in the same save, never take a tick off
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, tenure, tenure_source, compare_text, compare_ticked) values (aid2, 25, 'context', '11 Rbten Street', 'Rbvale', 640000, 'Freehold', 'linz', 'Yours is also freehold, which buyers often prefer.', true) returning id into c5;
  CHECK('his other draft starts ticked', (select tenure = 'Freehold' and compare_ticked from public.appraisal_comps where id = c5)); j := public.agent_comp_tenure(c4, 'Unit title');
  CHECK('unticked there, and he is told where', (select not compare_ticked and tenure = 'Unit title' from public.appraisal_comps where id = c5) and j->'unticked_on' = '["9 Rbhome Street, Rbvale"]');
  update public.appraisal_comps set tenure = 'Freehold', compare_text = 'Yours is on a cross-lease. RB words.', compare_ticked = true where id = c5; CHECK('ticked in the same save: his tick stands', (select compare_ticked from public.appraisal_comps where id = c5)); delete from public.appraisal_comps where id = c5;
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, compare_text, compare_ticked) values (aid2, 25, 'context', '21 Rbtwentyone Street', 'Rbvale', 640000, 'This home is a cross-lease and yours is freehold.', true) returning id into c5;
  j := public.agent_comp_tenure(c5, 'Cross-lease', 'linz', '21 Rbtwentyone Street', 'Rbvale'); CHECK('the first answer never unticks', (j->>'compare_ticked')::boolean and j->>'tenure' = 'Cross-lease'); delete from public.appraisal_comps where id = c5;
  -- its address put right lets the land records' tenure go: words that mention it come off with it, and stay off when the new answer comes
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, tenure, tenure_source, compare_text, compare_ticked) values (aid2, 25, 'context', '22 Rbtwentytwo Street', 'Rbvale', 640000, 'Freehold', 'linz', 'Both homes are freehold.', true) returning id into c5;
  update public.appraisal_comps set address = '24 Rbtwentytwo Street' where id = c5; CHECK('let go: unticked', (select tenure is null and not compare_ticked from public.appraisal_comps where id = c5));
  j := public.agent_comp_tenure(c5, 'Cross-lease', 'linz', '24 Rbtwentytwo Street', 'Rbvale'); CHECK('and still off after the new answer', j->>'tenure' = 'Cross-lease' and not (j->>'compare_ticked')::boolean); delete from public.appraisal_comps where id = c5;
  update public.appraisal_comps set compare_text = 'This home is much like yours. RB words.', compare_ticked = true where id = c4; j := public.agent_comp_tenure(c4, 'Cross-lease'); CHECK('other wording keeps its tick', (j->>'compare_ticked')::boolean);
  delete from public.appraisal_comps where id = c4;

  -- ── sealed: the word, never where it came from; look 15; the sellers' own from the page, one of the five words only ──
  insert into public.appraisal_comps (appraisal_id, position, status, address, suburb, price, sold_on) values (aid2, 9, 'context', '5 Rbfive Street', 'Rbvale', 640000, td - 5) returning id into c5;
  j := public.appraisal_snapshot_build(aid2, '{"subject":{"bedrooms":3,"tenure":"Freehold"}}')->'content';
  CHECK('look 15', (j->>'look')::int = 15);
  select q into e from jsonb_array_elements(j->'comps') q where q->>'id' = c1::text;
  CHECK('the comparable''s tenure is sealed', e->>'tenure' = 'Unit title');
  CHECK('one not known has no key', (select not (q ? 'tenure') from jsonb_array_elements(j->'comps') q where q->>'id' = c5::text));
  CHECK('where it came from is never sealed', position('tenure_source' in j::text) = 0 and position('linz' in j::text) = 0);
  CHECK('the sealed keys are as before plus tenure', not exists (select 1 from jsonb_array_elements(j->'comps') q, jsonb_object_keys(q) k where k not in ('id', 'position', 'status', 'address', 'suburb', 'price', 'sold_on', 'listed_on', 'method', 'days_to_sell', 'days_on_market', 'days_at',
    'bedrooms', 'bathrooms', 'living_areas', 'floor_m2', 'land_m2', 'cv', 'tenure', 'agency', 'sold_by_tim', 'ad_text', 'compare_text', 'compare_ticked', 'compare_step', 'ring', 'distance_m', 'shown')));
  CHECK('the sellers'' own: one of the five, nothing else', public.ap_subject('{"tenure":"Freehold","bedrooms":3}', false) = '{"tenure":"Freehold","bedrooms":3}' and public.ap_subject('{"tenure":"Life Estate","bedrooms":3,"tenure_source":"tim"}', false) = '{"bedrooms":3}'
    and public.ap_subject('{"tenure":1}', false) = '{}' and public.ap_subject('{"tenure":null,"cv":5,"parking":"Two"}', false) = '{"parking":"Two"}' and public.ap_subject('{"cv":5}', true) = '{"cv":5}');

  -- ── a sent copy ──
  CHECK('the copy sent before is as it was sealed', (select content::text = sent0::text and (content->>'look')::int = 14 from public.appraisal_snapshots where id = sid));
  REFUSED('a tap on a sent one', 'select public.agent_comp_tenure(' || quote_literal(c0) || $q$, 'Freehold')$q$, 'has been sent');
  REFUSED('a change under it', $q$update public.appraisal_comps set tenure = 'Freehold', tenure_source = 'tim' where id = $q$ || quote_literal(c0), 'has been sent');
  j := public.agent_appraisal_send(aid2, array['rb-owner@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim', p_extras => '{"subject":{"bedrooms":3,"tenure":"Cross-lease"}}');
  CHECK('sent now: both sides are in the copy', (select content->>'look' = '15' and content->'comps' @> '[{"tenure":"Unit title"}]' and content::text like '%"tenure": "Cross-lease"%' from public.appraisal_snapshots where id = (j->>'snapshot_id')::uuid));
  j := public.agent_appraisal_new_version(aid2); nid := (j->>'appraisal_id')::uuid;
  CHECK('an updated version keeps each one and where it came from', (select count(*) = 4 and count(*) filter (where o.tenure is not distinct from n.tenure and o.tenure_source is not distinct from n.tenure_source) = 4 from public.appraisal_comps n join public.appraisal_comps o on o.appraisal_id = aid2 and o.position = n.position where n.appraisal_id = nid));
  select id into cl from public.appraisal_comps where appraisal_id = nid and position = 2; j := public.agent_comp_tenure(cl, 'Freehold');
  CHECK('and can be changed, the sent one can''t', (select tenure = 'Freehold' from public.appraisal_comps where id = cl) and (select tenure = 'Leasehold' from public.appraisal_comps where id = c3));
  select n.id into cl from public.appraisal_comps n join public.appraisal_comps o on o.id = c1 and o.position = n.position where n.appraisal_id = nid; j := public.agent_comp_tenure(cl, 'Company share');
  CHECK('a tap on an updated version reaches the sale, though it isn''t linked', (select sale_id is null from public.appraisal_comps where id = cl) and (select tenure = 'Company share' and tenure_source = 'tim' from public.market_sales where id = s1));
  raise exception 'ROLLBACK % checks as expected. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
