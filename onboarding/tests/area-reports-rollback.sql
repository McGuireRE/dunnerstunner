-- Rollback test for migration 080 (area reports). Run with onboarding/tests/area-reports-rollback.js, which puts the whole migration inside
-- the block, so one statement applies it, runs the checks and then raises, which undoes it all: no table, column, function or row is kept.
-- Every check that failed is named after FAILED; none is the pass. Written to run as the practice run on LIVE (whoever runs it there once
-- Tim says so, not the builder) as well as on the local stand-in (the chain sales-report-standin.sql describes, up to 079). It reads what is
-- already there only to show nothing stored changes, and writes invented rows of its own (names Rb..., suburbs Rbvale, Rbhill, Rbdale and St
-- or Saint Rbclair, emails at example.com, mobiles 029 9999 99xx). Nothing is emailed: the emails are the edge function's, never called here.
-- It prints the names of checks and counts only: never a name, address, email or figure from a real row.
do $t$
declare j jsonb; j2 jsonb; b jsonb; x text; n int; r uuid; r2 uuid; r3 uuid; rp uuid; c1 uuid; c2 uuid; c3 uuid; l1 uuid; l2 uuid; l3 uuid; p1 uuid; p2 uuid; p3 uuid; v1 uuid; s1 uuid; s2 uuid; s3 uuid; code text; code2 text; sealed text; nt int; c4 uuid; c5 uuid; c6 uuid; c7 uuid; l4 uuid; p4 uuid; p5 uuid; r4 uuid; r5 uuid; r6 uuid; m1 uuid; ops text[]; op text; seen timestamptz; ta timestamptz; tb timestamptz; tt timestamptz; bad text := ''; td date := (now() at time zone 'Pacific/Auckland')::date;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-4333-8333-333333333333","role":"authenticated"}';
  fn0 text; trg0 text; pol0 text; gr0 text; leads0 text; sales0 text; sp0 text; t0 timestamptz; fnx text[]; q text; rl text;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  create temp table rb_ck (i serial, what text, ok boolean) on commit drop;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fn0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg0 from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(z)::text, '|' order by z.schemaname, z.tablename, z.policyname)) into pol0 from pg_policies z;
  select md5(string_agg(z.grantee || z.table_schema || z.table_name || z.privilege_type, ',' order by z.grantee, z.table_schema, z.table_name, z.privilege_type)) into gr0 from information_schema.role_table_grants z where z.table_schema in ('public', 'storage');
  select md5(coalesce(string_agg(to_jsonb(z)::text, '|' order by z.id), '')) into leads0 from public.leads z;
  select md5(coalesce(string_agg(to_jsonb(z)::text, '|' order by z.id), '')) into sales0 from public.market_sales z;
  select md5(to_jsonb(z)::text) into sp0 from public.site_profile z where z.id;

  $mig$__MIGRATION__$mig$;

  -- applying it changes nothing that was there
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?area_';
  insert into rb_ck (what, ok) values ('no other function changed', x = fn0);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into x from pg_trigger where not tgisinternal and tgrelid::regclass::text !~ '^(public\.)?area_report';
  insert into rb_ck (what, ok) values ('no other trigger changed', x = trg0);
  select md5(string_agg(to_jsonb(z)::text, '|' order by z.schemaname, z.tablename, z.policyname)) into x from pg_policies z where z.tablename !~ '^area_report';
  insert into rb_ck (what, ok) values ('no other policy changed', x = pol0);
  select md5(string_agg(z.grantee || z.table_schema || z.table_name || z.privilege_type, ',' order by z.grantee, z.table_schema, z.table_name, z.privilege_type)) into x from information_schema.role_table_grants z where z.table_schema in ('public', 'storage') and z.table_name !~ '^area_report';
  insert into rb_ck (what, ok) values ('no other grant changed', x = gr0);
  select md5(coalesce(string_agg((to_jsonb(z) - 'prospective_seller_at')::text, '|' order by z.id), '')) into x from public.leads z;
  insert into rb_ck (what, ok) select 'no lead changed, none marked', x = leads0 and not exists (select 1 from public.leads where prospective_seller_at is not null);
  select md5(coalesce(string_agg(to_jsonb(z)::text, '|' order by z.id), '')) into x from public.market_sales z;
  insert into rb_ck (what, ok) values ('no sale changed', x = sales0);
  insert into rb_ck (what, ok) select 'Tim''s profile as before, no booking link yet', md5((to_jsonb(z) - 'booking_url')::text) = sp0 and z.booking_url = '' from public.site_profile z where z.id;
  insert into rb_ck (what, ok) select 'row level security on all three', count(*) = 3 from pg_class where relname in ('area_reports', 'area_report_copies', 'area_report_visits') and relrowsecurity and relnamespace = 'public'::regnamespace;

  -- who may call what: a stranger and a signed-in stranger nothing; the door its three; Tim's sign-in his own
  fnx := array(select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_)?area_');
  insert into rb_ck (what, ok) select 'nobody signed out may call any of them', not exists (select 1 from unnest(fnx) f where has_function_privilege('anon', f, 'execute'));
  insert into rb_ck (what, ok) select 'a sign-in may call only Tim''s, which ask who it is', count(*) = 12 and bool_and(f ~ '^agent_area_') from unnest(fnx) f where has_function_privilege('authenticated', f, 'execute');
  insert into rb_ck (what, ok) select 'the door may call only its three', count(*) = 3 and bool_and(f ~ '^area_report_public_(open|photos|told)\(') from unnest(fnx) f where has_function_privilege('service_role', f, 'execute');
  insert into rb_ck (what, ok) select 'nobody may write the tables', not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) w, unnest(array['area_reports', 'area_report_copies', 'area_report_visits']) t, unnest(array['insert', 'update', 'delete', 'truncate']) d where has_table_privilege(w, 'public.' || t, d))
    and not exists (select 1 from unnest(array['area_reports', 'area_report_copies', 'area_report_visits']) t where has_table_privilege('anon', 'public.' || t, 'select') or has_table_privilege('service_role', 'public.' || t, 'select'));

  -- ── invented records ──
  insert into public.suburb_groups (name, suburbs, mode) values ('RB hill suburbs', array['Rbdale', 'Rbhill'], 'one_suburb');
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, days_to_sell, property_type, source, source_ref, photos) values
    ('1 Rbvale Road', 'Rbvale', td - 20, 640000, 3, 120, 600, 10, 'Residence', 'reinz', 'rb-ar-1', '[{"path":"sales/reinz/rb/1.jpg","position":2},{"path":"sales/reinz/rb/0.jpg","position":1},{"path":"../secret.jpg","position":3}]'),
    ('2 Rbvale Road', 'Rbvale', td - 30, 655000, 3, 131, 640, 30, 'Residence', 'reinz', 'rb-ar-2', '[]'), ('3 Rbvale Road', 'Rbvale', td - 40, 990000, 5, 240, 900, null, 'Residence', 'reinz', 'rb-ar-3', '[]'),
    ('Lot 4 Rbvale Road', 'Rbvale', td - 50, 610000, null, null, 700, 90, 'Residential Section', 'reinz', 'rb-ar-4', '[]'), ('5 Rbvale Road', 'Rbvale', td - 60, 1650000, 5, 260, 21000, 50, 'Residence', 'reinz', 'rb-ar-5', '[]'),
    ('6 Rbclair Street', 'St Rbclair', td - 25, 670000, 3, 100, 500, 12, 'Residence', 'reinz', 'rb-ar-6', '[]'), ('7 Rbclair Street', 'Saint Rbclair', td - 26, 450000, 2, 80, 450, 14, 'Residence', 'reinz', 'rb-ar-7', '[]'),
    ('8 Rbhill Way', 'Rbhill', td - 27, 500000, 3, 110, 500, 14, 'Residence', 'reinz', 'rb-ar-8', '[]'), ('9 Rbdale Way', 'Rbdale', td - 28, 510000, 3, 112, 500, 14, 'Residence', 'reinz', 'rb-ar-9', '[]'),
    ('10 Rbvale Road', 'Rbvale', td - 500, 645000, 3, 120, 600, 14, 'Residence', 'reinz', 'rb-ar-old', '[]');
  select id into s1 from public.market_sales where source_ref = 'rb-ar-1'; select id into s2 from public.market_sales where source_ref = 'rb-ar-2'; select id into s3 from public.market_sales where source_ref = 'rb-ar-6';
  insert into public.properties (address) values ('10 Rbsample Street, Rbvale') returning id into p1;
  insert into public.properties (address, stage) values ('20 Rbowner Road, Saint Rbclair', 'live') returning id into p2;
  insert into public.crm_contacts (kind, display_name, first_name, status, notes) values ('person', 'Robin Rbtest', 'Robin', 'active', 'RBPRIVATE contact note') returning id into c1;
  insert into public.crm_contacts (kind, display_name, first_name, status, marketing_consent) values ('person', 'Sam Rbtest', 'Sam', 'active', 'opted_out') returning id into c2;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Pat Rbtest', 'Pat', 'active') returning id into c3;
  insert into public.crm_contact_methods (contact_id, kind, value, value_norm, is_primary, got) values (c1, 'email', 'rb-found@example.com', 'rb-found@example.com', true, 'found'), (c1, 'mobile', '029 9999 9901', '02999999901', true, 'given'),
    (c2, 'email', 'rb-sam@example.com', 'rb-sam@example.com', true, 'given'), (c3, 'email', 'rb-pat@example.com', 'rb-pat@example.com', true, 'given');
  insert into public.leads (kind, status, place, property_id, contact_id, came_from, said, notes) values ('seller', 'open', 'RBPRIVATE place', p1, c1, 'Rb letter', 'RBPRIVATE said', 'RBPRIVATE notes') returning id into l1;
  insert into public.leads (kind, status, place, contact_id, came_from) values ('buyer', 'open', '', c3, 'Rb') returning id into l2;
  insert into public.properties (address) values ('') returning id into p3;
  insert into public.leads (kind, status, place, property_id, contact_id, came_from) values ('seller', 'open', 'Rb somewhere', p3, c3, 'Rb') returning id into l3;
  insert into public.tim_reviews (profile, ref, reviewer, rating, reviewed_on, body, url, ticked, gathered_at) values ('Tim McGuire', 'rb-ar-r1', 'Rb T.', 5, td - 9, 'Rb words, exactly  as written.', 'https://example.com/rb', true, now()) returning id into v1;

  -- ── a stranger ──
  perform set_config('request.jwt.claims', stranger, true); set local role authenticated;
  select (select count(*) from public.area_reports) + (select count(*) from public.area_report_copies) + (select count(*) from public.area_report_visits) into n; reset role;
  insert into rb_ck (what, ok) values ('a signed-in stranger reads no row', n = 0);
  n := 0; foreach q in array array['agent_area_report_new(''{}'')', 'agent_area_report_get(gen_random_uuid())', 'agent_area_report_save(gen_random_uuid(), ''{}'')', 'agent_area_reports()', 'agent_area_suburbs()', 'agent_area_report_preview(gen_random_uuid())', 'agent_area_report_copy(gen_random_uuid())',
      'agent_area_report_make(gen_random_uuid())', 'agent_area_report_sent(gen_random_uuid(), ''text'')', 'agent_area_report_link(gen_random_uuid(), true)', 'agent_area_report_discard(gen_random_uuid())', 'agent_area_booking_save('''')'] loop
    begin set local role authenticated; execute 'select public.' || q; reset role; exception when others then reset role; if sqlerrm = 'Agent only' then n := n + 1; end if; end; end loop;
  insert into rb_ck (what, ok) values ('and is refused by all twelve: ' || n, n = 12);

  -- ── Tim: from a lead ──
  perform set_config('request.jwt.claims', agent, true); set local role authenticated;
  j := public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l1)); r := (j->>'id')::uuid; j2 := public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l1)); reset role;
  insert into rb_ck (what, ok) values ('from a lead: who, where, a seller', j->>'kind' = 'seller' and j->>'for_name' = 'Robin Rbtest' and j->>'address' = '10 Rbsample Street, Rbvale' and j->'suburbs' = '["Rbvale"]'), ('the price range starts empty, nothing suggested', j->'price_low' = 'null' and j->'price_high' = 'null' and j->'lines' = '[]'),
    ('the same draft opens again', j2->>'id' = j->>'id' and (j2->>'again')::boolean), ('a found email is never offered, the mobile is', j->'person'->'email' = 'null' and j->'person'->>'mobile' = '029 9999 9901');
  begin perform public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l2)); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('a buyer''s lead starts from People', x like 'A buyer''s report starts%');
  j := public.agent_area_report_save(r, jsonb_build_object('suburbs', jsonb_build_array('Rbvale', 'st rbclair', 'Saint Rbclair', 'Rbhill'), 'price_low', '$600,000', 'price_high', '700000', 'floor_m2', '125', 'review_id', v1));
  insert into rb_ck (what, ok) values ('St and Saint are one, a group comes whole', jsonb_array_length(j->'suburbs') = 4 and jsonb_array_length(j->'units') = 3 and j->'units'->2->>'name' = 'RB hill suburbs'), ('the count: every sale, sections too', jsonb_array_length(j->'lines') = 4 and (j->>'total')::int = 9),
    ('all start ticked', not exists (select 1 from jsonb_array_elements(j->'lines') e where not (e->>'ticked')::boolean));
  insert into rb_ck (what, ok) select 'a save puts nothing on the property', not exists (select 1 from public.property_fact_values v where v.property_id = p1);
  foreach q in array array['{"price_low":"lots"}', '{"floor_tol":"15"}', '{"choose_by":"floor"}', '{"bedrooms":"2.5"}', '{"suburbs":["<b>"]}', '{"address":"99 Rbother Street"}', '{"left_out":["x"]}', '{"clip_id":"x"}'] loop
    begin perform public.agent_area_report_save(r, q::jsonb); insert into rb_ck (what, ok) values ('refused: ' || q, false); exception when others then insert into rb_ck (what, ok) values ('refused in plain words: ' || q, sqlerrm !~ 'violates|invalid input|syntax'); end; end loop;
  perform public.agent_area_report_save(r, jsonb_build_object('left_out', jsonb_build_array(s2)));
  begin perform public.agent_area_report_sent(r, 'text'); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('not sent before it is made', x = 'Make the report first');
  b := public.agent_area_report_preview(r)->'content';
  insert into rb_ck (what, ok) select 'a preview seals nothing and is no visit', not exists (select 1 from public.area_report_copies) and not exists (select 1 from public.area_report_visits);
  j := public.agent_area_report_make(r); code := right(j->>'link', 14);
  insert into rb_ck (what, ok) values ('made: a link, not sent', j->>'status' = 'ready' and j->>'link' = 'https://portal.dunnerstunner.co.nz/area/10-rbsample-street-' || code and code ~ '^[A-Za-z0-9]{14}$');
  insert into rb_ck (what, ok) select 'made: the fact the property lacked is on its profile too', count(*) = 1 and bool_and(v.key = 'pFloor' and public.ql_num(v.value) = 125) from public.property_fact_values v where v.property_id = p1;
  insert into rb_ck (what, ok) select 'only the code''s hash is kept', to_jsonb(z)::text !~ code and z.token_hash = encode(extensions.digest(code, 'sha256'), 'hex') from public.area_reports z where z.id = r;
  select content into b from public.area_report_copies where report_id = r;
  insert into rb_ck (what, ok) values ('every sale is in the rows, the left out one too', jsonb_array_length(b->'rows') = 9 and jsonb_array_length(b->'picked') = 4 and jsonb_array_length(b->'tiles') = 3 and exists (select 1 from jsonb_array_elements(b->'rows') e where e->>0 = '2 Rbvale Road')),
    ('the left out one has no tile', not exists (select 1 from jsonb_array_elements_text(b->'tiles') t where b->'rows'->t::int->>0 = '2 Rbvale Road')), ('sections and acreage are labelled', exists (select 1 from jsonb_array_elements(b->'rows') e where e->>8 = 'section') and exists (select 1 from jsonb_array_elements(b->'rows') e where e->>8 = 'acre')),
    ('St and Saint count together, shown Saint', b->'areas'->1->>'name' ~ '^Saint' and (b->'areas'->1->>'sold')::int = 2), ('medians: homes on residential sections, three or more', (b->'areas'->0->>'median')::int = 655000 and (b->'areas'->0->>'homes')::int = 3 and (b->'areas'->0->>'sections')::int = 1 and (b->'areas'->0->>'acreage')::int = 1 and b->'areas'->1->'median' = 'null'),
    ('the review word for word', b->'review'->>'body' = 'Rb words, exactly  as written.'), ('older than a year is not in it', b::text !~ '10 Rbvale Road'), ('no private word reaches it', b::text !~ 'RBPRIVATE' and b::text !~* 'rb-found|029 9999' and b::text !~ r::text and b::text !~ l1::text and b::text !~ c1::text and b::text !~ s1::text),
    ('no booking link until there is one', not b ? 'booking');
  select array_agg(k order by k)::text into x from jsonb_object_keys(b) k; insert into rb_ck (what, ok) values ('only the named fields: ' || x, x = '{areas,choose_by,contact,for,from,kind,made_on,own_listing,picked,range,review,rows,subject,tiles,to,v}');
  select photos::text into x from public.area_report_copies where report_id = r; insert into rb_ck (what, ok) values ('photos: the ticked ones, in order, only our own', x = '{"' || (select e.o - 1 from jsonb_array_elements(b->'rows') with ordinality e(v, o) where e.v->>0 = '1 Rbvale Road') || '": ["sales/reinz/rb/0.jpg", "sales/reinz/rb/1.jpg"]}');

  -- ── the door ──
  select md5(string_agg(to_jsonb(z)::text, '|')) into sealed from public.area_report_copies z where report_id = r;
  set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); j2 := public.area_report_public_open(code, 'rb-net-2'); reset role;
  insert into rb_ck (what, ok) values ('the link opens its report', (j->>'ok')::boolean and j->'content' = b), ('and Tim is told once', j->'tell'->>'visit' = '1' and j->'tell'->>'about' = '10 Rbsample Street'), ('a second open within the hour is the same visit', (j2->>'ok')::boolean and not j2 ? 'tell');
  insert into rb_ck (what, ok) select 'one row for it', count(*) = 1 from public.area_report_visits where report_id = r;
  set local role service_role; perform public.area_report_public_told((j->'tell'->>'visit_id')::uuid, 'Rb down'); reset role; update public.area_report_visits set at = now() - interval '5 minutes' where report_id = r;
  set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); perform public.area_report_public_told((j->'tell'->>'visit_id')::uuid, null); j2 := public.area_report_public_open(code, 'rb-net-1'); reset role;
  insert into rb_ck (what, ok) values ('an email that failed is tried again, then no more', j->'tell'->>'visit' = '1' and not j2 ? 'tell');
  update public.area_report_visits set at = now() - interval '61 minutes' where report_id = r;
  set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); reset role; insert into rb_ck (what, ok) values ('after an hour, a second visit', j->'tell'->>'visit' = '2');
  set local role service_role; j := public.area_report_public_photos(code, 'rb-net-1', 1, array[0, 1, 2, 3, 99]); j2 := public.area_report_public_photos(code, 'rb-net-1', 1, array(select generate_series(1, 25))); reset role;
  insert into rb_ck (what, ok) select 'photos of its own tiles only', count(*) = 1 from jsonb_object_keys(j->'photos'); insert into rb_ck (what, ok) values ('at most 24 a call', j2->>'reason' = 'too_many');
  n := 0; foreach q in array array['', 'x', code || 'x', overlay(code placing '0' from 3 for 1) || '', lower(code), r::text, '%%%%%%%%%%%%%%', 'abcdefghijklmn'] loop if q = code then continue; end if; set local role service_role; j := public.area_report_public_open(q, 'rb-net-3'); reset role; if j = '{"ok":false,"reason":"closed"}' then n := n + 1; end if; end loop;
  set local role service_role; j := public.area_report_public_open(null, 'rb-net-3'); reset role; insert into rb_ck (what, ok) values ('any other code opens nothing: ' || n, n >= 7 and j->>'reason' = 'closed');

  -- ── sent, and not sent after all ──
  update public.crm_contacts set last_contacted_at = now() - interval '40 days' where id = c1; select last_contacted_at into t0 from public.crm_contacts where id = c1;
  j := public.agent_area_report_sent(r, 'text');
  insert into rb_ck (what, ok) select 'sent: the lead is marked, still a lead, not connected', z.prospective_seller_at = (select w.sent_at from public.area_reports w where w.id = r) and z.status = 'open' and z.connected_at is null and z.lockedon_added_at is null from public.leads z where z.id = l1;
  insert into rb_ck (what, ok) select 'one touch, linked to lead, person and place', count(*) = 1 and bool_and(c.channel = 'sms' and c.summary = 'Sent an area report: Rbvale, for 10 Rbsample Street' and k.lead_id = l1 and k.contact_id = c1 and k.property_id = p1) from public.crm_communications c join public.crm_communication_links k on k.communication_id = c.id where c.source = 'area_report';
  perform public.agent_area_report_sent(r, 'text'); insert into rb_ck (what, ok) select 'a second tap adds nothing', count(*) = 1 from public.crm_communications where source = 'area_report';
  insert into rb_ck (what, ok) select 'nobody was made', count(*) = 3 from public.crm_contacts where display_name like '% Rbtest';
  j := public.agent_area_report_sent(r, null, false);
  insert into rb_ck (what, ok) select 'not sent after all: the mark, the touch and the date go back', z.prospective_seller_at is null and not exists (select 1 from public.crm_communications where source = 'area_report') and (select last_contacted_at from public.crm_contacts where id = c1) = t0 and j->>'status' = 'ready' from public.leads z where z.id = l1;
  perform public.agent_area_report_sent(r, 'link');

  -- ── off and on ──
  perform public.agent_area_report_link(r, false); set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); j2 := public.area_report_public_photos(code, 'rb-net-1', 1, array[0]); reset role;
  insert into rb_ck (what, ok) values ('a link turned off opens nothing, photos neither', j = '{"ok":false,"reason":"closed"}' and j2->>'reason' = 'closed'); j := public.agent_area_report_link(r, true); set local role service_role; j2 := public.area_report_public_open(code, 'rb-net-1'); reset role;
  insert into rb_ck (what, ok) values ('on again, the same link, still sent', (j2->>'ok')::boolean and j->>'status' = 'sent');

  -- ── a sealed copy ──
  foreach q in array array['update public.area_report_copies set made_by = ''rb'' where report_id = $1', 'update public.area_report_copies set content = content || ''{"for":"x"}'' where report_id = $1', 'delete from public.area_report_copies where report_id = $1', 'delete from public.area_reports where id = $1'] loop
    begin execute q using r; insert into rb_ck (what, ok) values ('sealed: ' || left(q, 40), false); exception when others then insert into rb_ck (what, ok) values ('sealed: ' || left(q, 40), true); end; end loop;
  begin perform public.agent_area_report_discard(r); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('a made one can''t be thrown away', x like 'This report has been made%');
  update public.market_sales set price = 641000, address = '1A Rbvale Road' where id = s1; update public.market_sales set left_out = true, left_out_by = 'rb', left_out_at = now() where id = s3;
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, property_type, source, source_ref) values ('11 Rbvale Road', 'Rbvale', td - 1, 625000, 3, 118, 600, 'Residence', 'reinz', 'rb-ar-11');
  set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); reset role; insert into rb_ck (what, ok) select 'a sale corrected, added or left out changes no sealed copy', j->'content' = b and md5(string_agg(to_jsonb(z)::text, '|')) = sealed from public.area_report_copies z where report_id = r;
  j := public.agent_area_report_get(r); insert into rb_ck (what, ok) values ('one sale since', (j->>'since')::int = 1);
  insert into rb_ck (what, ok) select 'the list says the same', (e->>'since')::int = 1 and (e->>'visits')::int = 2 from jsonb_array_elements(public.agent_area_reports(null, l1, null)) e where e->>'id' = r::text;
  perform public.agent_area_booking_save('https://book.example.com/rb'); begin perform public.agent_area_booking_save('javascript:alert(1)'); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('the booking link must be https', x like 'Paste the whole link%');
  j := public.agent_area_report_make(r); set local role service_role; j2 := public.area_report_public_open(code, 'rb-net-1'); reset role;
  insert into rb_ck (what, ok) values ('Update it: the same link, the new sales, still sent, the booking link', right(j->>'link', 14) = code and j->>'status' = 'sent' and (j->>'version')::int = 2 and (j->>'since')::int = 0 and j2->'content'->>'booking' = 'https://book.example.com/rb' and j2->'content'->'rows'->0->>0 = '11 Rbvale Road' and (j2->'content')::text !~ '6 Rbclair');
  set local role service_role; j := public.area_report_public_photos(code, 'rb-net-1', 1, array(select generate_series(0, 9))); reset role;
  select jsonb_build_object('ok', true, 'photos', z.photos) into b from public.area_report_copies z where z.report_id = r and z.version = 1; select jsonb_build_object('ok', true, 'photos', z.photos) into j from public.area_report_copies z where z.report_id = r and z.version = 2 and j = b;
  insert into rb_ck (what, ok) values ('a page left open: the photos of the copy it shows, not the newest one''s', j is not null and j <> b and j2->>'version' = '2');
  n := 0; foreach nt in array array[null, 0, -1, 3, 1000000] loop set local role service_role; if public.area_report_public_photos(code, 'rb-net-1', nt, array[0]) = '{"ok":false,"reason":"closed"}' then n := n + 1; end if; reset role; end loop; insert into rb_ck (what, ok) values ('a version it doesn''t have: closed', n = 5);
  insert into rb_ck (what, ok) select 'the first copy is untouched, both seals hold', count(*) = 2 and bool_and(sha256 = encode(extensions.digest(content::text, 'sha256'), 'hex')) and md5(max(to_jsonb(z)::text) filter (where version = 1)) = sealed from public.area_report_copies z where report_id = r;

  -- ── a buyer, from their person; then the home is one of his own listings ──
  j := public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c2, 'kind', 'buyer')); r2 := (j->>'id')::uuid;
  insert into rb_ck (what, ok) values ('a buyer, no home yet: nothing asked', j->'own_listing' = 'null' and not (j->>'ask_own')::boolean);
  insert into rb_ck (what, ok) values ('a buyer: floor tolerance starts at 20%', (j->>'floor_tol')::int = 20 and j->'lead_id' = 'null'), ('opted out: no email offered', j->'person'->'email' = 'null');
  j := public.agent_area_report_save(r2, '{"suburbs":["Rbvale"],"price_low":"600000","price_high":"660000","address":"88 Rbother Lane, Rbvale","floor_m2":"120"}');
  insert into rb_ck (what, ok) values ('an address: asked whether it is his listing, not decided', (j->>'ask_own')::boolean and j->'own_listing' = 'null' and j->'looks_like' = 'null');
  n := 0; begin perform public.agent_area_report_preview(r2); exception when others then if sqlerrm like 'Say first whether%' then n := n + 1; end if; end; begin perform public.agent_area_report_make(r2); exception when others then if sqlerrm like 'Say first whether%' then n := n + 1; end if; end;
  insert into rb_ck (what, ok) values ('not answered: no preview and no report', n = 2);
  j := public.agent_area_report_save(r2, '{"own_listing":false}'); insert into rb_ck (what, ok) values ('No is kept', j->'own_listing' = 'false' and not (j->>'ask_own')::boolean);
  j := public.agent_area_report_save(r2, '{"choose_by":"floor"}'); insert into rb_ck (what, ok) values ('by floor area, 20% either side', jsonb_array_length(j->'lines') = 3 and (j->>'total')::int = 6);
  j := public.agent_area_report_make(r2); code2 := right(j->>'link', 14); insert into rb_ck (what, ok) values ('two reports, two codes', code2 <> code);
  set local role service_role; j2 := public.area_report_public_open(code2, 'rb-net-4'); reset role; insert into rb_ck (what, ok) values ('a buyer''s copy has no booking link; every sale is there', not j2->'content' ? 'booking' and jsonb_array_length(j2->'content'->'rows') = 6 and j2->'content'->>'for' = 'Sam Rbtest');
  perform public.agent_area_report_save(r2, '{"choose_by":"price"}');
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Rd"}'); insert into rb_ck (what, ok) values ('no suburb: it looks like his listing, and he is asked again', j->>'looks_like' = '20 Rbowner Road, Saint Rbclair' and (j->>'ask_own')::boolean and j->>'choose_by' = 'price' and j->'property_id' = 'null');
  insert into rb_ck (what, ok) values ('another home: none of the last one''s facts', j->'subject' = '{"address":"20 Rbowner Rd"}');
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Road St Rbclair","floor_m2":"90"}'); insert into rb_ck (what, ok) values ('the suburb without its comma: the same', j->>'looks_like' = '20 Rbowner Road, Saint Rbclair' and (j->>'ask_own')::boolean);
  j := public.agent_area_report_save(r2, '{"address":""}'); insert into rb_ck (what, ok) values ('no address: nothing to ask, no facts left', not (j->>'ask_own')::boolean and j->'subject' = '{}');
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Road, Rbvale"}'); insert into rb_ck (what, ok) values ('another suburb: the same', j->>'looks_like' = '20 Rbowner Road, Saint Rbclair' and (j->>'ask_own')::boolean);
  j := public.agent_area_report_save(r2, '{"address":"2 Rbowner Road, Rbvale","bedrooms":"3","floor_m2":"110"}'); insert into rb_ck (what, ok) values ('another number is another home', j->'looks_like' = 'null' and (j->>'ask_own')::boolean);
  foreach q in array array['{"own_listing":"maybe"}', '{"own_listing":null}', '{"own_listing":""}'] loop begin perform public.agent_area_report_save(r2, q::jsonb); insert into rb_ck (what, ok) values ('only Yes or No: ' || q, false); exception when others then insert into rb_ck (what, ok) values ('only Yes or No: ' || q, sqlerrm = 'Say Yes or No'); end; end loop;
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Rd, St Rbclair"}'); insert into rb_ck (what, ok) values ('his own listing is found, however it is written', (j->>'own_listing')::boolean and (j->>'own_found')::boolean and not (j->>'ask_own')::boolean and j->'looks_like' = 'null' and not j->'subject' ? 'floor_m2' and j->>'property_id' = p2::text and j->>'choose_by' = 'floor' and j->'price_low' = 'null' and j->'price_high' = 'null');
  j := public.agent_area_report_save(r2, '{"price_low":"600000","price_high":"660000","choose_by":"price","own_listing":false,"floor_m2":"120"}');
  insert into rb_ck (what, ok) select 'a price range can''t be put on it, on the page or in the row', z.price_low is null and z.price_high is null and z.choose_by = 'floor' and z.own_listing from public.area_reports z where z.id = r2;
  begin update public.area_reports set price_low = 600000 where id = r2; x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('nor written past the functions', x ~ 'violates check');
  insert into rb_ck (what, ok) select 'how the copy on the link was chosen is known', (public.agent_area_report_get(r2)->>'copy_by') = 'floor';
  j := public.agent_area_report_make(r2); select content into b from public.area_report_copies where report_id = r2 order by version desc limit 1;
  insert into rb_ck (what, ok) values ('the copy for it: marked, no range, no booking', (b->>'own_listing')::boolean and not b ? 'range' and not b ? 'booking' and b->>'choose_by' = 'floor' and b::text !~ '660000');
  perform public.agent_area_report_sent(r2, 'link'); insert into rb_ck (what, ok) select 'a buyer''s send marks no lead', count(*) = 1 from public.leads where prospective_seller_at is not null;
  -- a listing that goes live after a price draft: found again as it is made
  j := public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c3, 'kind', 'buyer')); r3 := (j->>'id')::uuid; perform public.agent_area_report_save(r3, '{"address":"30 Rblater Road, Rbvale","suburbs":["Rbvale","Rbhill"],"own_listing":false,"price_low":"600000","price_high":"660000"}');
  j := public.agent_area_report_preview(r3); insert into rb_ck (what, ok) values ('not his listing: by price, and nothing said', j->'content' ? 'range' and not (j->>'now_own')::boolean);
  insert into public.properties (address, stage) values ('30 Rblater Road, Rbvale', 'signed');
  begin perform public.agent_area_report_preview(r3); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('now his listing, no floor area: the preview says what is needed', x like 'This is one of your own listings,%Add the home''s floor area first');
  update public.area_reports set subject = subject || '{"floor_m2":120}' where id = r3; j := public.agent_area_report_get(r3); insert into rb_ck (what, ok) values ('and the screens show it as it will be made', j->>'choose_by' = 'floor' and j->'price_low' = 'null' and (j->>'own_found')::boolean);
  j := public.agent_area_report_preview(r3); insert into rb_ck (what, ok) select 'the preview says the choice has changed, and writes nothing', (j->>'now_own')::boolean and z.price_low = 600000 from public.area_reports z where z.id = r3;
  perform public.agent_area_report_make(r3); select content, photos, media into b, j2, x from public.area_report_copies where report_id = r3; insert into rb_ck (what, ok) values ('the preview is exactly what was sealed', j->'content' = b and j->'photos' = j2 and j->>'media' = x); insert into rb_ck (what, ok) values ('signed since the draft: made by floor area', (b->>'own_listing')::boolean and not b ? 'range');

  -- ── a property, and a second send on a lead; a person joined to another ──
  j := public.agent_area_report_new(jsonb_build_object('from', 'property', 'id', p1)); rp := (j->>'id')::uuid; insert into rb_ck (what, ok) values ('from the property: its lead and person, the suburbs he chose last time', j->>'lead_id' = l1::text and j->>'contact_id' = c1::text and jsonb_array_length(j->'suburbs') = 3 and (j->'subject'->>'floor_m2')::numeric = 125);
  perform public.agent_area_report_save(rp, '{"price_low":"1","price_high":"2"}'); j := public.agent_area_report_make(rp); perform public.agent_area_report_sent(rp, 'email'); perform public.agent_area_report_sent(rp, null, false);
  insert into rb_ck (what, ok) select 'taking one back leaves the other''s mark', z.prospective_seller_at is not null from public.leads z where z.id = l1;
  begin perform public.agent_area_report_save(rp, '{"price_low":"9","price_high":"2"}'); perform public.agent_area_report_make(rp); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('the lower price goes first', x = 'Put the lower price first');
  j := public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l3)); insert into rb_ck (what, ok) values ('no address: he chooses the suburbs', j->'suburbs' = '[]' and j->>'address' = ''); perform public.agent_area_report_discard((j->>'id')::uuid); insert into rb_ck (what, ok) select 'a draft can be thrown away', not exists (select 1 from public.area_reports where id = (j->>'id')::uuid);
  update public.crm_contacts set archived_at = now(), custom = coalesce(custom, '{}') || jsonb_build_object('joined_to', c1) where id = c2; j := public.agent_area_report_get(r2); insert into rb_ck (what, ok) values ('someone joined to another: their report is on the one kept', j->>'contact_id' = c1::text and exists (select 1 from jsonb_array_elements(public.agent_area_reports(c1, null, null)) e where e->>'id' = r2::text));
  j := public.agent_area_suburbs(); insert into rb_ck (what, ok) select 'the suburb list: one Saint Rbclair', count(*) = 1 from jsonb_array_elements(j->'suburbs') e where e->>'name' ~* 'rbclair';

  -- ── the review of 25 December: a check for each rule that could be broken unseen ──
  insert into public.properties (address) values ('40 Rbkeys Road, Rbkeys') returning id into p4;
  insert into public.properties (address) values ('41 Rbkeys Road, Rbkeys') returning id into p5;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Kit Rbkeys', 'Kit', 'active') returning id into c4;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Lee Rbkeys', 'Lee', 'active') returning id into c5;
  insert into public.crm_contacts (kind, display_name, first_name, status, archived_at, custom) values ('person', 'Lee Rbkeys', 'Lee', 'archived', now(), jsonb_build_object('joined_to', c5)) returning id into c6;
  insert into public.crm_contacts (kind, display_name, first_name, status) values ('person', 'Max Rbkeys', 'Max', 'active') returning id into c7;
  insert into public.crm_contact_methods (contact_id, kind, value, value_norm, is_primary, got) values (c7, 'email', 'rb-max@example.com', 'rb-max@example.com', true, 'given') returning id into m1;
  insert into public.leads (kind, status, place, property_id, contact_id, came_from) values ('seller', 'open', '40 Rbkeys Road', p4, c4, 'Rb') returning id into l4;
  insert into public.market_sales (address, suburb, sold_on, price, bedrooms, floor_m2, land_m2, days_to_sell, property_type, source, source_ref) values
    ('1 Rbkeys Road', 'Rbkeys', td - 100, 500000, 3, 100, 600, 10, 'Residence', 'reinz', 'rb-k-1'), ('2 Rbkeys Road', 'Rbkeys', td - 101, 510000, 3, 115, 600, 21, 'Residence', 'reinz', 'rb-k-2'), ('3 Rbkeys Road', 'Rbkeys', td - 102, 520000, 3, 75, 600, 22, 'Residence', 'reinz', 'rb-k-3'),
    ('4 Rbkeys Road', 'Rbkeys', td - 103, 530000, 3, 62, 600, null, 'Residence', 'reinz', 'rb-k-4'), ('5 Rbkeys Road', 'Rbkeys', td - 104, 540000, 3, 141, 600, null, 'Residence', 'reinz', 'rb-k-5'),
    ('1 Rbtwo Road', 'Rbtwo', td - 5, 400000, 3, 100, 600, 5, 'Residence', 'reinz', 'rb-t-1'), ('2 Rbtwo Road', 'Rbtwo', td - 6, 410000, 3, 100, 600, 6, 'Residence', 'reinz', 'rb-t-2'), ('3 Rbtwo Road', 'Rbtwo', td - 7, 420000, 3, 100, 600, null, 'Residence', 'reinz', 'rb-t-3'),
    ('1 Rbpair Road', 'Rbpair', td - 5, 300000, 3, 100, 600, 5, 'Residence', 'reinz', 'rb-p-1'), ('2 Rbpair Road', 'Rbpair', td - 6, 310000, 3, 100, 600, 6, 'Residence', 'reinz', 'rb-p-2');
  insert into public.market_sales (address, suburb, sold_on, price, floor_m2, property_type, source, source_ref, from_comps, past_year_in) values ('9 Rbkeys Road', 'Rbkeys', td - 3, 515000, 100, 'Residence', 'reinz', 'rb-k-9', true, false);
  insert into public.market_sales (address, suburb, sold_on, price, floor_m2, property_type, source, source_ref) select i || ' Rbmany Road', 'Rbmany', td - 9, 700000 + i, 100, 'Residence', 'reinz', 'rb-m-' || i from generate_series(1, 101) i;

  -- typed key by key, each saved: nothing on the property until the report is made, then the finished number, once
  r4 := (public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l4))->>'id')::uuid;
  foreach q in array array['{"floor_m2":"1"}', '{"floor_m2":"12"}', '{"floor_m2":"125"}', '{"land_m2":"6"}', '{"land_m2":"60"}', '{"land_m2":"600"}', '{"bedrooms":"4"}', '{"bedrooms":""}', '{"price_low":"1","price_high":"900000","suburbs":["Rbkeys","Rbtwo","Rbpair"]}'] loop perform public.agent_area_report_save(r4, q::jsonb); end loop;
  insert into rb_ck (what, ok) select 'typed slowly: no part of a number reaches the property', not exists (select 1 from public.property_fact_values v where v.property_id = p4) and not exists (select 1 from public.property_profile v where v.property_id = p4);
  j := public.agent_area_report_make(r4); insert into rb_ck (what, ok) select 'made: each fact once, whole', string_agg(v.key || '=' || (v.value #>> '{}'), ',' order by v.key) = 'pFloor=125,pLand=600' and public.area_report_facts(p4) = '{"floor_m2":125,"land_m2":600}' from public.property_fact_values v where v.property_id = p4;
  perform public.agent_profile_set(p4, 'pFloor', null); perform public.agent_area_report_make(r4); insert into rb_ck (what, ok) values ('a fact he has since cleared on the property is not put back', public.area_report_facts(p4) = '{"land_m2":600}');
  perform public.agent_profile_set(p5, 'pFloor', '"100"'); r5 := (public.agent_area_report_new(jsonb_build_object('from', 'property', 'id', p5))->>'id')::uuid; perform public.agent_area_report_save(r5, '{"suburbs":["Rbkeys"],"price_low":"1","price_high":"900000","floor_m2":"100","bedrooms":"3","land_m2":"500"}');
  perform public.agent_profile_set(p5, 'pFloor', null); perform public.agent_profile_set(p5, 'pLand', '"550"'); perform public.agent_area_report_make(r5);
  insert into rb_ck (what, ok) values ('only what he typed here, only what the property still lacks', public.area_report_facts(p5) = '{"bedrooms":3,"land_m2":550}');

  -- the figures
  select content into b from public.area_report_copies where report_id = r4 order by version desc limit 1;
  insert into rb_ck (what, ok) values ('days and sold within 21 days', (b->'areas'->0->>'homes')::int = 5 and (b->'areas'->0->>'timed')::int = 3 and (b->'areas'->0->>'days')::int = 21 and (b->'areas'->0->>'quick')::int = 2 and (b->'areas'->0->>'low')::int = 500000 and (b->'areas'->0->>'high')::int = 540000),
    ('two homes with their days known: no days shown', (b->'areas'->1->>'homes')::int = 3 and (b->'areas'->1->>'median')::int = 410000 and (b->'areas'->1->>'low')::int = 400000 and b->'areas'->1->'days' = 'null' and b->'areas'->1->'quick' = 'null'),
    ('two homes: no median, low or high', (b->'areas'->2->>'homes')::int = 2 and b->'areas'->2->'median' = 'null' and b->'areas'->2->'low' = 'null' and b->'areas'->2->'high' = 'null'),
    ('a sale the library doesn''t count is not in it', b::text !~ '9 Rbkeys Road'),
    ('tiles: the main suburb first, though the others sold later', (select string_agg(b->'rows'->t.x::int->>1, ',' order by t.o) from jsonb_array_elements_text(b->'tiles') with ordinality t(x, o)) ~ '^(Rbkeys,){5}(Rbtwo|Rbpair)' and b->'rows'->0->>1 <> 'Rbkeys');
  r6 := (public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c7, 'kind', 'buyer'))->>'id')::uuid; perform public.agent_area_report_save(r6, '{"floor_m2":"100","choose_by":"floor","suburbs":["Rbkeys"]}');
  j := public.agent_area_report_save(r6, '{"address":"5 Rbfirst Road, Rbkeys"}'); insert into rb_ck (what, ok) values ('facts typed before the first address stay', (j->'subject'->>'floor_m2')::int = 100);
  j := public.agent_area_report_save(r6, '{"address":"40 Rbkeys Rd, Rbkeys"}'); insert into rb_ck (what, ok) values ('a buyer''s home on file brings its own facts only', j->'subject' = '{"address":"40 Rbkeys Rd, Rbkeys","land_m2":600}' and j->>'property_id' = p4::text);
  perform public.agent_area_report_save(r6, '{"address":"5 Rbfirst Road, Rbkeys","floor_m2":"100","own_listing":false}'); x := '';
  foreach q in array array['10', '20', '30', '40'] loop x := x || jsonb_array_length(public.agent_area_report_save(r6, jsonb_build_object('floor_tol', q))->'lines') || ' '; end loop;
  insert into rb_ck (what, ok) values ('10, 20, 30 and 40% either side: ' || x, x = '1 2 3 4 ');
  perform public.agent_area_report_save(r6, '{"suburbs":["Rbmany"]}'); begin perform public.agent_area_report_make(r6); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('101 photo tiles are too many', x like 'That picks out 101 sales.%');
  perform public.agent_area_report_save(r6, jsonb_build_object('left_out', jsonb_build_array((select z.id from public.market_sales z where z.source_ref = 'rb-m-1')))); j := public.agent_area_report_make(r6); insert into rb_ck (what, ok) select 'and 100 are not', jsonb_array_length(z.content->'tiles') = 100 from public.area_report_copies z where z.report_id = r6;

  -- his email to them: given, and still good
  x := public.agent_area_report_get(r6)->'person'->>'email'; update public.crm_contact_methods set bounced_at = now() where id = m1; insert into rb_ck (what, ok) values ('an email that bounced is not offered', x = 'rb-max@example.com' and public.agent_area_report_get(r6)->'person'->'email' = 'null');
  update public.crm_contact_methods set bounced_at = null, opted_out_at = now() where id = m1; insert into rb_ck (what, ok) values ('nor one they stopped', public.agent_area_report_get(r6)->'person'->'email' = 'null'); update public.crm_contact_methods set opted_out_at = null where id = m1;

  -- the lead's mark: the first send still standing, a seller's reports only
  r5 := (public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l4))->>'id')::uuid; perform public.agent_area_report_save(r5, '{"suburbs":["Rbkeys"],"price_low":"1","price_high":"900000"}'); perform public.agent_area_report_make(r5);
  update public.area_reports set lead_id = l4 where id = r6; perform public.agent_area_report_sent(r6, 'link'); insert into rb_ck (what, ok) select 'a buyer''s report never marks a lead', z.prospective_seller_at is null from public.leads z where z.id = l4;
  perform public.agent_area_report_sent(r4, 'text'); perform public.agent_area_report_sent(r5, 'text'); select z.sent_at into ta from public.area_reports z where z.id = r4; select z.sent_at into tb from public.area_reports z where z.id = r5;
  insert into rb_ck (what, ok) select 'marked from the first of two sends', ta < tb and z.prospective_seller_at = ta from public.leads z where z.id = l4;
  perform public.agent_area_report_sent(r4, null, false); insert into rb_ck (what, ok) select 'the first taken back: from the second', z.prospective_seller_at = tb from public.leads z where z.id = l4;
  perform public.agent_area_report_sent(r5, null, false); insert into rb_ck (what, ok) select 'both taken back: no mark, whatever a buyer''s report says', z.prospective_seller_at is null from public.leads z where z.id = l4;

  -- a report whose person has since been joined to another: the touch is on the one kept
  update public.area_reports set contact_id = c6 where id = r6; perform public.agent_area_report_sent(r6, null, false); update public.crm_contacts set last_contacted_at = null where id in (c5, c6); perform public.agent_area_report_sent(r6, 'link');
  insert into rb_ck (what, ok) select 'sent to someone joined to another: on the one kept', k.contact_id = c5 and (select z.last_contacted_at from public.crm_contacts z where z.id = c5) = w.sent_at and (select z.last_contacted_at from public.crm_contacts z where z.id = c6) is null
    from public.area_reports w join public.crm_communication_links k on k.communication_id = w.sent_touch where w.id = r6;
  insert into rb_ck (what, ok) values ('nobody, or nobody there any more: followed to themselves, never an error', public.person_kept(null) is null and public.person_kept('00000000-0000-4000-8000-000000000001') = '00000000-0000-4000-8000-000000000001');
  perform public.agent_area_report_sent(r6, null, false);

  -- two sends to one person (one of them under the record since joined), taken back in every order, with another touch at every place or none:
  -- after each step the last contact is the latest one still standing
  update public.area_reports set contact_id = c5, lead_id = null where id = r5; n := 0;
  foreach q in array array['a b A B', 'a b B A', 'a A b B', 'b a A B', 'b a B A', 'b B a A'] loop for i in 0 .. 5 loop
    ops := string_to_array(q, ' '); if i > 0 then ops := ops[1:i - 1] || 't'::text || ops[i:]; end if;
    t0 := now() - interval '9 days'; tt := null; ta := null; tb := null; update public.crm_contacts set last_contacted_at = t0 where id = c5;
    foreach op in array ops loop
      if op = 't' then tt := clock_timestamp(); update public.crm_contacts set last_contacted_at = tt where id = c5;
      else perform public.agent_area_report_sent(case when lower(op) = 'a' then r5 else r6 end, 'link', op = lower(op)); end if;
      select z.sent_at into ta from public.area_reports z where z.id = r5; select z.sent_at into tb from public.area_reports z where z.id = r6; select z.last_contacted_at into seen from public.crm_contacts z where z.id = c5;
      if seen is distinct from greatest(t0, tt, ta, tb) then bad := bad || array_to_string(ops, ' ') || ' at ' || op || '; '; end if;
    end loop; n := n + 1;
  end loop; end loop;
  insert into rb_ck (what, ok) values ('two sends and undos in all ' || n || ' orders: the last contact is always true' || coalesce(': ' || nullif(bad, ''), ''), n = 36 and bad = '');

  -- ── the second review ──
  -- sent under two records, joined afterwards: the later one taken back leaves the earlier one's time
  t0 := now() - interval '9 days'; update public.crm_contacts set last_contacted_at = null, archived_at = null, custom = custom - 'joined_to' where id = c6; update public.crm_contacts set last_contacted_at = null where id = c5;
  update public.area_reports set contact_id = c6 where id = r6; update public.area_reports set contact_id = c5, lead_id = null where id = r5; perform public.agent_area_report_sent(r6, 'link'); perform public.agent_area_report_sent(r5, 'link');
  update public.crm_contacts set archived_at = now(), custom = custom || jsonb_build_object('joined_to', c5) where id = c6; perform public.agent_area_report_sent(r5, null, false);
  insert into rb_ck (what, ok) select 'joined after two sends, the later taken back: the last contact is the earlier', z.last_contacted_at = w.sent_at from public.crm_contacts z, public.area_reports w where z.id = c5 and w.id = r6;
  perform public.agent_area_report_sent(r6, null, false); insert into rb_ck (what, ok) select 'and both taken back: none', z.last_contacted_at is null from public.crm_contacts z where z.id = c5;
  -- and the other ways round: a send to the one since joined still stands after the kept one's is taken back; the contact before both is never lost
  update public.crm_contacts set archived_at = null, custom = custom - 'joined_to' where id = c6; perform public.agent_area_report_sent(r5, 'link'); perform public.agent_area_report_sent(r6, 'link');
  update public.crm_contacts set archived_at = now(), custom = custom || jsonb_build_object('joined_to', c5) where id = c6; perform public.agent_area_report_sent(r5, null, false);
  insert into rb_ck (what, ok) select 'the later send, to the one joined, still stands: its time', z.last_contacted_at = w.sent_at from public.crm_contacts z, public.area_reports w where z.id = c5 and w.id = r6; perform public.agent_area_report_sent(r6, null, false);
  update public.crm_contacts set archived_at = null, custom = custom - 'joined_to' where id = c6; update public.crm_contacts set last_contacted_at = case when id = c5 then t0 end where id in (c5, c6); perform public.agent_area_report_sent(r6, 'link');
  update public.crm_contacts set archived_at = now(), custom = custom || jsonb_build_object('joined_to', c5) where id = c6; perform public.agent_area_report_sent(r5, 'link'); perform public.agent_area_report_sent(r5, null, false); perform public.agent_area_report_sent(r6, null, false);
  insert into rb_ck (what, ok) select 'both taken back: the real contact before them is kept', z.last_contacted_at = t0 from public.crm_contacts z where z.id = c5;
  -- a figure put right in the report is put right on the property, only where this report put it there and nobody has changed it since
  insert into public.properties (address) values ('42 Rbkeys Road, Rbkeys') returning id into p5; r5 := (public.agent_area_report_new(jsonb_build_object('from', 'property', 'id', p5))->>'id')::uuid;
  perform public.agent_area_report_save(r5, '{"suburbs":["Rbkeys"],"price_low":"1","price_high":"900000","floor_m2":"12","land_m2":"60"}'); perform public.agent_area_report_make(r5); perform public.agent_area_report_save(r5, '{"floor_m2":"125"}'); perform public.agent_area_report_make(r5);
  insert into rb_ck (what, ok) values ('a typing slip put right goes to the property too', public.area_report_facts(p5) = '{"floor_m2":125,"land_m2":60}');
  perform public.agent_profile_set(p5, 'pLand', '"700"'); perform public.agent_area_report_save(r5, '{"land_m2":"600"}'); perform public.agent_area_report_make(r5); insert into rb_ck (what, ok) values ('but never over a figure changed on the property since', public.area_report_facts(p5) = '{"floor_m2":125,"land_m2":700}');
  -- two screens: an answer or a fact about a home that has been changed since is refused, and nothing with it is saved
  perform public.agent_area_report_save(r6, '{"address":"5 Rbfirst Road, Rbkeys"}'); perform public.agent_area_report_save(r6, '{"address":"20 Rbowner Rd","suburbs":["Rbkeys"]}'); n := 0;
  foreach q in array array['{"at":"5 Rbfirst Road, Rbkeys","own_listing":false}', '{"at":"5 Rbfirst Road, Rbkeys","floor_m2":"77","for_name":"Rb Wrong"}', '{"at":null,"own_listing":false}'] loop begin perform public.agent_area_report_save(r6, q::jsonb); exception when others then if sqlerrm like 'The home was changed on another screen%' then n := n + 1; end if; end; end loop;
  insert into rb_ck (what, ok) select 'the home changed on another screen: refused, whole', n = 3 and z.own_listing is null and z.for_name <> 'Rb Wrong' and not z.subject ? 'floor_m2' from public.area_reports z where z.id = r6;
  j := public.agent_area_report_save(r6, '{"at":"20 Rbowner Rd","own_listing":false,"floor_m2":"77"}'); insert into rb_ck (what, ok) values ('about the home it shows: saved', j->'own_listing' = 'false' and (j->'subject'->>'floor_m2')::int = 77);
  -- a price copy still on its link when the home becomes his listing: the list says so, until it is updated or the link is off
  perform public.agent_area_report_save(r6, '{"address":"43 Rbkeys Road, Rbkeys","floor_m2":"100","choose_by":"price","price_low":"1","price_high":"900000"}'); perform public.agent_area_report_save(r6, '{"own_listing":false}'); perform public.agent_area_report_make(r6);
  select e into j from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text; insert into public.properties (address, stage) values ('43 Rbkeys Road, Rbkeys', 'live'); select e into j2 from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text;
  insert into rb_ck (what, ok) values ('a price copy of what is now his listing is marked on the list', j->'price_own' = 'false' and j2->'price_own' = 'true');
  perform public.agent_area_report_save(r6, '{"address":"44 Rbkeys Road, Rbkeys"}'); perform public.agent_area_report_save(r6, '{"own_listing":false,"floor_m2":"100"}');
  insert into rb_ck (what, ok) select 'and marked by the home in the copy, whatever he has chosen since', (e->>'price_own')::boolean from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text;
  perform public.agent_area_report_make(r6); perform public.agent_area_report_save(r6, '{"own_listing":true}'); insert into rb_ck (what, ok) select 'and when he says Yes himself', (e->>'price_own')::boolean from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text;
  perform public.agent_area_report_link(r6, false); select e into j from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text; perform public.agent_area_report_link(r6, true); perform public.agent_area_report_make(r6); select e into j2 from jsonb_array_elements(public.agent_area_reports()) e where e->>'id' = r6::text;
  insert into rb_ck (what, ok) values ('not once the link is off, nor once it is updated', j->'price_own' = 'false' and j2->'price_own' = 'false');

  -- ── limits ──
  insert into public.offer_hits (kind, net, at) select 'report_photos', public.offer_net('rb-net-pics'), now() from generate_series(1, 299); set local role service_role; j := public.area_report_public_photos(code, 'rb-net-pics', 1, array[0]); j2 := public.area_report_public_photos(code, 'rb-net-pics', 1, array[0]); reset role;
  insert into rb_ck (what, ok) values ('300 photo calls an hour from one network', (j->>'ok')::boolean and j2->>'reason' = 'busy_network');
  insert into public.offer_hits (kind, net, at) select 'report_view', public.offer_net('rb-net-busy'), now() from generate_series(1, 120); set local role service_role; j := public.area_report_public_open(code, 'rb-net-busy'); reset role; insert into rb_ck (what, ok) values ('120 opens an hour from one network', j->>'reason' = 'busy_network');
  insert into rb_ck (what, ok) values ('the signing guard still unchanged', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534');

  select count(*) filter (where ok is true) || ' of ' || count(*) || ' checks as expected' || coalesce('; FAILED: ' || string_agg(what, '; ' order by i) filter (where ok is not true), '; none failed') into x from rb_ck;
  raise exception 'ROLLBACK %', x;
end $t$;
