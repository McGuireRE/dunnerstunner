-- Rollback test for migration 080 (area reports). Run with onboarding/tests/area-reports-rollback.js, which puts the whole migration inside
-- the block, so one statement applies it, runs the checks and then raises, which undoes it all: no table, column, function or row is kept.
-- Every check that failed is named after FAILED; none is the pass. Written to run as the practice run on LIVE (whoever runs it there once
-- Tim says so, not the builder) as well as on the local stand-in (the chain sales-report-standin.sql describes, up to 078). It reads what is
-- already there only to show nothing stored changes, and writes invented rows of its own (names Rb..., suburbs Rbvale, Rbhill, Rbdale and St
-- or Saint Rbclair, emails at example.com, mobiles 029 9999 99xx). Nothing is emailed: the emails are the edge function's, never called here.
-- It prints the names of checks and counts only: never a name, address, email or figure from a real row.
do $t$
declare j jsonb; j2 jsonb; b jsonb; x text; n int; r uuid; r2 uuid; r3 uuid; rp uuid; c1 uuid; c2 uuid; c3 uuid; l1 uuid; l2 uuid; l3 uuid; p1 uuid; p2 uuid; p3 uuid; v1 uuid; s1 uuid; s2 uuid; s3 uuid; code text; code2 text; sealed text; td date := (now() at time zone 'Pacific/Auckland')::date;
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
  insert into rb_ck (what, ok) select 'a fact the property lacked is on its profile too', exists (select 1 from public.property_fact_values v where v.property_id = p1 and v.key = 'pFloor' and public.ql_num(v.value) = 125);
  foreach q in array array['{"price_low":"lots"}', '{"floor_tol":"15"}', '{"choose_by":"floor"}', '{"bedrooms":"2.5"}', '{"suburbs":["<b>"]}', '{"address":"99 Rbother Street"}', '{"left_out":["x"]}', '{"clip_id":"x"}'] loop
    begin perform public.agent_area_report_save(r, q::jsonb); insert into rb_ck (what, ok) values ('refused: ' || q, false); exception when others then insert into rb_ck (what, ok) values ('refused in plain words: ' || q, sqlerrm !~ 'violates|invalid input|syntax'); end; end loop;
  perform public.agent_area_report_save(r, jsonb_build_object('left_out', jsonb_build_array(s2)));
  begin perform public.agent_area_report_sent(r, 'text'); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('not sent before it is made', x = 'Make the report first');
  b := public.agent_area_report_preview(r)->'content';
  insert into rb_ck (what, ok) select 'a preview seals nothing and is no visit', not exists (select 1 from public.area_report_copies) and not exists (select 1 from public.area_report_visits);
  j := public.agent_area_report_make(r); code := right(j->>'link', 14);
  insert into rb_ck (what, ok) values ('made: a link, not sent', j->>'status' = 'ready' and j->>'link' = 'https://portal.dunnerstunner.co.nz/area/10-rbsample-street-' || code and code ~ '^[A-Za-z0-9]{14}$');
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
  set local role service_role; j := public.area_report_public_photos(code, 'rb-net-1', array[0, 1, 2, 3, 99]); j2 := public.area_report_public_photos(code, 'rb-net-1', array(select generate_series(1, 25))); reset role;
  insert into rb_ck (what, ok) select 'photos of its own tiles only', count(*) = 1 from jsonb_object_keys(j->'photos'); insert into rb_ck (what, ok) values ('at most 24 a call', j2->>'reason' = 'too_many');
  n := 0; foreach q in array array['', 'x', code || 'x', overlay(code placing '0' from 3 for 1) || '', lower(code), r::text, '%%%%%%%%%%%%%%', 'abcdefghijklmn'] loop if q = code then continue; end if; set local role service_role; j := public.area_report_public_open(q, 'rb-net-3'); reset role; if j = '{"ok":false,"reason":"closed"}' then n := n + 1; end if; end loop;
  set local role service_role; j := public.area_report_public_open(null, 'rb-net-3'); reset role; insert into rb_ck (what, ok) values ('any other code opens nothing: ' || n, n >= 7 and j->>'reason' = 'closed');

  -- ── sent, and not sent after all ──
  update public.crm_contacts set last_contacted_at = now() - interval '40 days' where id = c1; select last_contacted_at into t0 from public.crm_contacts where id = c1;
  j := public.agent_area_report_sent(r, 'text');
  insert into rb_ck (what, ok) select 'sent: the lead is marked, still a lead, not connected', z.prospective_seller_at = now() and z.status = 'open' and z.connected_at is null and z.lockedon_added_at is null from public.leads z where z.id = l1;
  insert into rb_ck (what, ok) select 'one touch, linked to lead, person and place', count(*) = 1 and bool_and(c.channel = 'sms' and c.summary = 'Sent an area report: Rbvale, for 10 Rbsample Street' and k.lead_id = l1 and k.contact_id = c1 and k.property_id = p1) from public.crm_communications c join public.crm_communication_links k on k.communication_id = c.id where c.source = 'area_report';
  perform public.agent_area_report_sent(r, 'text'); insert into rb_ck (what, ok) select 'a second tap adds nothing', count(*) = 1 from public.crm_communications where source = 'area_report';
  insert into rb_ck (what, ok) select 'nobody was made', count(*) = 3 from public.crm_contacts where display_name like '% Rbtest';
  j := public.agent_area_report_sent(r, null, false);
  insert into rb_ck (what, ok) select 'not sent after all: the mark, the touch and the date go back', z.prospective_seller_at is null and not exists (select 1 from public.crm_communications where source = 'area_report') and (select last_contacted_at from public.crm_contacts where id = c1) = t0 and j->>'status' = 'ready' from public.leads z where z.id = l1;
  perform public.agent_area_report_sent(r, 'link');

  -- ── off and on ──
  perform public.agent_area_report_link(r, false); set local role service_role; j := public.area_report_public_open(code, 'rb-net-1'); j2 := public.area_report_public_photos(code, 'rb-net-1', array[0]); reset role;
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
  insert into rb_ck (what, ok) select 'the first copy is untouched, both seals hold', count(*) = 2 and bool_and(sha256 = encode(extensions.digest(content::text, 'sha256'), 'hex')) and md5(max(to_jsonb(z)::text) filter (where version = 1)) = sealed from public.area_report_copies z where report_id = r;

  -- ── a buyer, from their person; then the home is one of his own listings ──
  j := public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c2, 'kind', 'buyer')); r2 := (j->>'id')::uuid;
  insert into rb_ck (what, ok) values ('a buyer: floor tolerance starts at 20%', (j->>'floor_tol')::int = 20 and j->'lead_id' = 'null'), ('opted out: no email offered', j->'person'->'email' = 'null');
  j := public.agent_area_report_save(r2, '{"suburbs":["Rbvale"],"price_low":"600000","price_high":"660000","address":"88 Rbother Lane, Rbvale","floor_m2":"120"}');
  j := public.agent_area_report_save(r2, '{"choose_by":"floor"}'); insert into rb_ck (what, ok) values ('by floor area, 20% either side', jsonb_array_length(j->'lines') = 3 and (j->>'total')::int = 6);
  j := public.agent_area_report_make(r2); code2 := right(j->>'link', 14); insert into rb_ck (what, ok) values ('two reports, two codes', code2 <> code);
  set local role service_role; j2 := public.area_report_public_open(code2, 'rb-net-4'); reset role; insert into rb_ck (what, ok) values ('a buyer''s copy has no booking link; every sale is there', not j2->'content' ? 'booking' and jsonb_array_length(j2->'content'->'rows') = 6 and j2->'content'->>'for' = 'Sam Rbtest');
  perform public.agent_area_report_save(r2, '{"choose_by":"price"}');
  j := public.agent_area_report_save(r2, '{"address":"20 Rbowner Rd, St Rbclair"}'); insert into rb_ck (what, ok) values ('his own listing is found, however it is written', (j->>'own_listing')::boolean and j->>'property_id' = p2::text and j->>'choose_by' = 'floor' and j->'price_low' = 'null' and j->'price_high' = 'null');
  j := public.agent_area_report_save(r2, '{"price_low":"600000","price_high":"660000","choose_by":"price","own_listing":false,"floor_m2":"120"}');
  insert into rb_ck (what, ok) select 'a price range can''t be put on it, on the page or in the row', z.price_low is null and z.price_high is null and z.choose_by = 'floor' and z.own_listing from public.area_reports z where z.id = r2;
  begin update public.area_reports set price_low = 600000 where id = r2; x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('nor written past the functions', x ~ 'violates check');
  j := public.agent_area_report_make(r2); select content into b from public.area_report_copies where report_id = r2 order by version desc limit 1;
  insert into rb_ck (what, ok) values ('the copy for it: marked, no range, no booking', (b->>'own_listing')::boolean and not b ? 'range' and not b ? 'booking' and b->>'choose_by' = 'floor' and b::text !~ '660000');
  perform public.agent_area_report_sent(r2, 'link'); insert into rb_ck (what, ok) select 'a buyer''s send marks no lead', count(*) = 1 from public.leads where prospective_seller_at is not null;
  -- a listing that goes live after a price draft: found again as it is made
  j := public.agent_area_report_new(jsonb_build_object('from', 'person', 'id', c3, 'kind', 'buyer')); r3 := (j->>'id')::uuid; perform public.agent_area_report_save(r3, '{"address":"30 Rblater Road, Rbvale","suburbs":["Rbvale","Rbhill"],"floor_m2":"120","price_low":"600000","price_high":"660000"}');
  insert into public.properties (address, stage) values ('30 Rblater Road, Rbvale', 'signed'); perform public.agent_area_report_make(r3); select content into b from public.area_report_copies where report_id = r3; insert into rb_ck (what, ok) values ('signed since the draft: made by floor area', (b->>'own_listing')::boolean and not b ? 'range');

  -- ── a property, and a second send on a lead; a person joined to another ──
  j := public.agent_area_report_new(jsonb_build_object('from', 'property', 'id', p1)); rp := (j->>'id')::uuid; insert into rb_ck (what, ok) values ('from the property: its lead and person, the suburbs he chose last time', j->>'lead_id' = l1::text and j->>'contact_id' = c1::text and jsonb_array_length(j->'suburbs') = 3 and (j->'subject'->>'floor_m2')::numeric = 125);
  perform public.agent_area_report_save(rp, '{"price_low":"1","price_high":"2"}'); j := public.agent_area_report_make(rp); perform public.agent_area_report_sent(rp, 'email'); perform public.agent_area_report_sent(rp, null, false);
  insert into rb_ck (what, ok) select 'taking one back leaves the other''s mark', z.prospective_seller_at is not null from public.leads z where z.id = l1;
  begin perform public.agent_area_report_save(rp, '{"price_low":"9","price_high":"2"}'); perform public.agent_area_report_make(rp); x := 'let in'; exception when others then x := sqlerrm; end; insert into rb_ck (what, ok) values ('the lower price goes first', x = 'Put the lower price first');
  j := public.agent_area_report_new(jsonb_build_object('from', 'lead', 'id', l3)); insert into rb_ck (what, ok) values ('no address: he chooses the suburbs', j->'suburbs' = '[]' and j->>'address' = ''); perform public.agent_area_report_discard((j->>'id')::uuid); insert into rb_ck (what, ok) select 'a draft can be thrown away', not exists (select 1 from public.area_reports where id = (j->>'id')::uuid);
  update public.crm_contacts set archived_at = now(), custom = coalesce(custom, '{}') || jsonb_build_object('joined_to', c1) where id = c2; j := public.agent_area_report_get(r2); insert into rb_ck (what, ok) values ('someone joined to another: their report is on the one kept', j->>'contact_id' = c1::text and exists (select 1 from jsonb_array_elements(public.agent_area_reports(c1, null, null)) e where e->>'id' = r2::text));
  j := public.agent_area_suburbs(); insert into rb_ck (what, ok) select 'the suburb list: one Saint Rbclair', count(*) = 1 from jsonb_array_elements(j->'suburbs') e where e->>'name' ~* 'rbclair';

  -- ── limits ──
  insert into public.offer_hits (kind, net, at) select 'report_view', public.offer_net('rb-net-busy'), now() from generate_series(1, 120); set local role service_role; j := public.area_report_public_open(code, 'rb-net-busy'); reset role; insert into rb_ck (what, ok) values ('120 opens an hour from one network', j->>'reason' = 'busy_network');
  insert into rb_ck (what, ok) values ('the signing guard still unchanged', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534');

  select count(*) filter (where ok is true) || ' of ' || count(*) || ' checks as expected' || coalesce('; FAILED: ' || string_agg(what, '; ' order by i) filter (where ok is not true), '; none failed') into x from rb_ck;
  raise exception 'ROLLBACK %', x;
end $t$;
