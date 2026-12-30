-- Rollback test for migration 123 (Doc signer). tests/doc-signer-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks and
-- then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email is sent.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; w jsonb; pid uuid; q uuid; o1 uuid; o2 uuid; o3 uuid; s1 uuid := gen_random_uuid(); s2 uuid := gen_random_uuid(); s3 uuid := gen_random_uuid(); k uuid; dr uuid := gen_random_uuid(); dr2 uuid := gen_random_uuid(); bl uuid := gen_random_uuid(); mp uuid := gen_random_uuid(); n int; lh uuid;
  agent text; owner1 text; b_off text; b_props text; b_sign text; b_ev text; b_funcs text; b_who text; b_trg text; b_pol text; b_tab text; h text := repeat('a1', 32); pr text; det jsonb; t0 int; l0 int;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  det := '{"email":"rb-buyer@example.com","phone":"021 555 0100","seen_docs":"yes","sign":"digital","price":"500000","settlement":{"kind":"relative","days":20},"conditions":[],"purchasers":[{"first":"Ana","last":"Rbbuyer","email":"rb-buyer@example.com","phone":"021 555 0100"}],"kiwisaver":false,"related":false,"lawyer_approval":false,"nominee":false,"privacy":true}';
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_off from public.property_offers x; select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_props from public.properties x;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_sign from public.offer_signings x; select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_ev from public.offer_events x;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('guard_offer', 'is_property_party', 'timeline_signs', 'guard_offer_signing_chattels', 'offer_sign_do_tap', 'offer_sign_do_marks', 'offer_sign_do_change', 'offer_private_hit', 'offer_sign_required', 'offer_sign_open', 'offer_sign_state', 'offer_round_material', 'offer_doc_layers', 'offer_mail_allowed', 'person_link_after', 'timeline_json', 'timeline_seller_view', 'timeline_fell_clean', 'search_rows', 'diary_tags_json', 'property_remove_block');
  select md5(string_agg(p.oid::text || p.proname || pg_get_function_result(p.oid) || p.prosecdef::text || p.provolatile::text || coalesce(p.proconfig::text, '') || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_who from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(x)::text, '|' order by x.tablename, x.policyname)) into b_pol from pg_policies x where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no offer changed, and none is marked', b_off = (select md5(coalesce(string_agg((to_jsonb(x) - 'doc')::text, '|' order by x.id), '')) from public.property_offers x) and not exists (select 1 from public.property_offers where doc is not null));
  CHECK('no home changed', b_props = (select md5(coalesce(string_agg((to_jsonb(x) - 'doc_draft')::text, '|' order by x.id), '')) from public.properties x) and not exists (select 1 from public.properties where doc_draft is not null));
  CHECK('no signing changed', b_sign = (select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from public.offer_signings x));
  CHECK('no offer record changed', b_ev = (select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from public.offer_events x));
  CHECK('no other function changed', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('guard_offer', 'is_property_party', 'timeline_signs', 'guard_offer_signing_chattels', 'offer_sign_do_tap', 'offer_sign_do_marks', 'offer_sign_do_change', 'offer_private_hit', 'offer_sign_required', 'offer_sign_open', 'offer_sign_state', 'offer_round_material', 'offer_doc_layers', 'offer_mail_allowed', 'person_link_after', 'timeline_json', 'timeline_seller_view', 'timeline_fell_clean', 'search_rows', 'diary_tags_json', 'property_remove_block',
      'doc_listed', 'doc_facts_now', 'doc_print', 'doc_row', 'guard_doc_facts', 'agent_doc_home', 'agent_doc_read', 'agent_doc_save', 'agent_doc_offer', 'agent_doc_drop', 'doc_owner_kept', 'doc_out', 'doc_as_changed', 'doc_settled', 'doc_signed_as', 'doc_keep', 'agent_doc_leave', 'doc_any', 'offer_sign_doc', 'doc_any_json', 'doc_init_needed', 'doc_place_initials', 'doc_dated', 'doc_date_taps', 'doc_places', 'doc_due', 'doc_sides_clean', 'doc_boxes_clean', 'doc_signing_put', 'doc_any_final', 'agent_doc_start', 'agent_doc_places', 'doc_ready', 'agent_doc_release', 'agent_doc_present')));
  CHECK('the changed ones answer the same people, the same way, as before', b_who = (select md5(string_agg(p.oid::text || p.proname || pg_get_function_result(p.oid) || p.prosecdef::text || p.provolatile::text || coalesce(p.proconfig::text, '') || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('doc_listed', 'doc_facts_now', 'doc_print', 'doc_row', 'guard_doc_facts', 'agent_doc_home', 'agent_doc_read', 'agent_doc_save', 'agent_doc_offer', 'agent_doc_drop', 'doc_owner_kept', 'doc_out', 'doc_as_changed', 'doc_settled', 'doc_signed_as', 'doc_keep', 'agent_doc_leave', 'doc_any', 'offer_sign_doc', 'doc_any_json', 'doc_init_needed', 'doc_place_initials', 'doc_dated', 'doc_date_taps', 'doc_places', 'doc_due', 'doc_sides_clean', 'doc_boxes_clean', 'doc_signing_put', 'doc_any_final', 'agent_doc_start', 'agent_doc_places', 'doc_ready', 'agent_doc_release', 'agent_doc_present')));
  CHECK('no other trigger changed, the ones on signed records among them', b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname not in ('guard_doc_facts', 'doc_any_final')));
  CHECK('no policy changed', b_pol = (select md5(string_agg(to_jsonb(x)::text, '|' order by x.tablename, x.policyname)) from pg_policies x where schemaname = 'public' and x.tablename <> 'doc_forms'));
  CHECK('the one new table is read by Tim alone and written by nobody', (select relrowsecurity from pg_class where oid = 'public.doc_forms'::regclass) and (select count(*) = 1 and bool_and(cmd = 'SELECT' and qual = 'is_agent()') from pg_policies where tablename = 'doc_forms') and not has_table_privilege('anon', 'public.doc_forms', 'select') and not has_table_privilege('authenticated', 'public.doc_forms', 'insert') and not has_table_privilege('authenticated', 'public.doc_forms', 'update') and not has_table_privilege('authenticated', 'public.doc_forms', 'delete'));
  CHECK('two columns and one table added and nothing else', b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public' and c.column_name not in ('doc', 'doc_draft') and c.table_name <> 'doc_forms'));

  -- ── who may call it ──
  perform set_config('request.jwt.claims', owner1, true);
  REFUSED('someone else starting one', $q$select public.agent_doc_home(null, '1 Rbdoc Road, Rbvale')$q$, 'Only Tim');
  REFUSED('someone else reading one', $q$select public.agent_doc_read(gen_random_uuid(), null)$q$, 'Only Tim');
  REFUSED('someone else saving one', $q$select public.agent_doc_save(gen_random_uuid(), null, '{"title":"x"}', '{"title":""}')$q$, 'Only Tim');
  REFUSED('someone else adding its offer', $q$select public.agent_doc_offer(gen_random_uuid(), '{}', gen_random_uuid())$q$, 'Only Tim');
  REFUSED('someone else taking one off', $q$select public.agent_doc_drop(gen_random_uuid())$q$, 'Only Tim');
  CHECK('the inside ones can''t be called from the browser', not has_function_privilege('authenticated', 'public.doc_row(uuid,uuid)', 'execute') and not has_function_privilege('authenticated', 'public.doc_facts_now(uuid,uuid)', 'execute') and not has_function_privilege('authenticated', 'public.doc_print(uuid,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.doc_listed(uuid)', 'execute') and not has_function_privilege('authenticated', 'public.guard_doc_facts()', 'execute') and not has_function_privilege('anon', 'public.agent_doc_home(uuid,text,boolean)', 'execute'));
  perform set_config('request.jwt.claims', agent, true);

  -- ── an address that isn't on file ──
  select count(*) into l0 from public.leads; select count(*) into t0 from public.property_timelines;
  REFUSED('no address', $q$select public.agent_doc_home(null, '  ')$q$, 'Type the address');
  j := public.agent_doc_home(null, '1 Rbdoc  Road, Rbvale'); pid := (j->>'property_id')::uuid;
  CHECK('a home on record only', (j->>'made')::boolean and (j->>'profile_only')::boolean and not (j->>'listed')::boolean and (j->>'readdress')::boolean and (select profile_only and address = '1 Rbdoc Road, Rbvale' from public.properties where id = pid));
  CHECK('nothing chosen to begin with', j->'now' = '{"address":"1 Rbdoc Road, Rbvale","legal":"","title":"","lawyer":{},"holder":"","sellers":[]}'::jsonb);
  CHECK('again: the same one', (public.agent_doc_home(null, '1 rbdoc road, rbvale')->>'property_id')::uuid = pid and (public.agent_doc_home(pid, null)->>'made')::boolean = false);
  CHECK('no lead and no timeline', l0 = (select count(*) from public.leads) and t0 = (select count(*) from public.property_timelines));
  CHECK('not a listing, nor an open home on the map', not exists (select 1 from public.area_report_listings() x where x.id = pid) and not exists (select 1 from public.property_homes_open() x where x.property_id = pid));

  -- ── home and sellers ──
  w := j->'now';
  j := public.agent_doc_save(pid, null, jsonb_build_object('legal', 'Lot 1 RB 123', 'title', 'RB1/23', 'holder', 'vendor_lawyer', 'lawyer', '{"firm":"Rb Law","person":"Pat Rblaw","email":"Pat@rblaw.example","junk":"x"}'::jsonb), w);
  CHECK('saved, tidy', (j->>'ok')::boolean and j->'now'->>'legal' = 'Lot 1 RB 123' and j->'now'->>'holder' = 'vendor_lawyer' and j->'now'->'lawyer' = '{"firm":"Rb Law","person":"Pat Rblaw","email":"pat@rblaw.example"}'::jsonb);
  CHECK('the home has its own facts, as his entries', (select title_ref = 'RB1/23' and legal_description = 'Lot 1 RB 123' from public.properties where id = pid) and exists (select 1 from public.property_fact_values where property_id = pid and key = 'title_ref' and source = 'tim'));
  w := j->'now'; j2 := jsonb_build_array(jsonb_build_object('id', s1, 'name', 'Robin  Rbowner', 'email', 'rb-owner@example.com'), jsonb_build_object('id', s2, 'name', 'Sam Rbowner', 'email', ''), jsonb_build_object('id', s3, 'name', '', 'email', ''));
  j := public.agent_doc_save(pid, null, jsonb_build_object('sellers', j2), w);
  CHECK('two sellers, and the empty row is nobody', (select string_agg(legal_name || '|' || position || '|' || role, ',' order by position) from public.property_people where property_id = pid) = 'Robin Rbowner|1|owner,Sam Rbowner|2|owner' and jsonb_array_length(j->'now'->'sellers') = 2);
  CHECK('sent twice, the same two', public.agent_doc_save(pid, null, jsonb_build_object('sellers', j->'now'->'sellers'), j->'now')->'now' = j->'now' and (select count(*) = 2 from public.property_people where property_id = pid));
  j2 := public.agent_doc_save(pid, null, '{"title":"RB9/99"}', w || '{"title":"something else"}');
  CHECK('changed somewhere else: nothing saved, and it says what is there', not (j2->>'ok')::boolean and j2->'stale' = '{"title":"RB1/23"}'::jsonb and (select title_ref = 'RB1/23' from public.properties where id = pid));
  REFUSED('a box that isn''t one', format('select public.agent_doc_save(%L, null, ''{"stage":"sold"}'', ''{"stage":""}'')', pid), 'Nothing to save');
  REFUSED('a holder that isn''t one', format('select public.agent_doc_save(%L, null, ''{"holder":"me"}'', %L)', pid, j->'now'), 'who holds the deposit');
  REFUSED('an email that isn''t one', format('select public.agent_doc_save(%L, null, %L, %L)', pid, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s1, 'name', 'Robin Rbowner', 'email', 'nope'))), j->'now'), 'Robin Rbowner''s email');
  REFUSED('a seller with their name emptied', format('select public.agent_doc_save(%L, null, %L, %L)', pid, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s1, 'name', '', 'email', ''))), j->'now'), 'or take them off');
  insert into public.properties (address) values ('9 Rbdoc Road, Rbvale') returning id into q; insert into public.property_people (id, property_id, position, legal_name, email, role) values (s3, q, 1, 'Old Rbowner', 'rb-old@example.com', 'owner') ;
  REFUSED('a seller from another home', format('select public.agent_doc_save(%L, null, %L, %L)', pid, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s3, 'name', 'Old Rbowner', 'email', ''))), j->'now'), 'check the sellers');
  j := public.agent_doc_save(pid, null, jsonb_build_object('sellers', jsonb_build_array(j->'now'->'sellers'->0)), j->'now');
  CHECK('one typed here by mistake goes', jsonb_array_length(j->'now'->'sellers') = 1 and not exists (select 1 from public.property_people where id = s2));
  k := gen_random_uuid(); insert into public.property_people (id, property_id, position, legal_name, email, role, source) values (k, pid, 2, 'Past Rbowner', '', 'owner', 'lead'); w := public.agent_doc_read(pid, null)->'now';
  CHECK('on a home only on record nobody is held', public.agent_doc_read(pid, null)->'kept' = '{}'::jsonb); REFUSED('nor can it have nobody selling', format('select public.agent_doc_save(%L, null, ''{"sellers":[]}'', %L)', pid, w), 'full legal name');
  j := public.agent_doc_save(pid, null, jsonb_build_object('sellers', jsonb_build_array(w#>'{sellers,0}')), w); CHECK('one who was already there is kept as a past owner', (select role = 'former' from public.property_people where id = k)); delete from public.property_people where id = k;
  j := public.agent_doc_read(pid, null);
  CHECK('the address put right', public.agent_doc_save(pid, null, '{"address":"1A Rbdoc Road, Rbvale"}', j->'now')->'now'->>'address' = '1A Rbdoc Road, Rbvale');
  REFUSED('to one that is another home', format('select public.agent_doc_save(%L, null, ''{"address":"9 rbdoc road, Rbvale"}'', %L)', pid, public.agent_doc_read(pid, null)->'now'), 'already on file');

  -- ── a home that is on file, with an old owner ──
  j := public.agent_doc_home(q, null); CHECK('its owner is brought in to check', j->'now'->'sellers'->0->>'name' = 'Old Rbowner' and not (j->>'readdress')::boolean);
  REFUSED('its address isn''t changed here', format('select public.agent_doc_save(%L, null, ''{"address":"10 Rbdoc Road, Rbvale"}'', %L)', q, j->'now'), 'on its own page');
  -- it is a property file, so nobody on it goes from here
  CHECK('the page is told they are on file', j->'kept' = jsonb_build_object(s3, 'on'));
  REFUSED('nobody selling', format('select public.agent_doc_save(%L, null, ''{"sellers":[]}'', %L)', q, j->'now'), 'full legal name');
  REFUSED('an empty row for everyone', format('select public.agent_doc_save(%L, null, %L, %L)', q, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'name', '', 'email', ''))), j->'now'), 'full legal name');
  k := gen_random_uuid(); REFUSED('an owner on file changed for another', format('select public.agent_doc_save(%L, null, %L, %L)', q, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', k, 'name', 'New Rbowner', 'email', ''))), j->'now'), 'taken off on the property file');
  j := public.agent_doc_save(q, null, jsonb_build_object('sellers', jsonb_build_array(j#>'{now,sellers,0}', jsonb_build_object('id', k, 'name', 'New Rbowner', 'email', ''))), j->'now'); CHECK('one typed here beside them', jsonb_array_length(j#>'{now,sellers}') = 2 and j->'kept' = jsonb_build_object(s3, 'on'));
  j := public.agent_doc_save(q, null, jsonb_build_object('sellers', jsonb_build_array(j#>'{now,sellers,0}')), j->'now'); CHECK('and taken off again', not exists (select 1 from public.property_people where id = k) and (select role = 'owner' from public.property_people where id = s3));
  j := public.agent_doc_save(q, null, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s3, 'name', 'Olde Rbowner', 'email', 'rb-olde@example.com'))), j->'now'); CHECK('nothing signed or live: their name and email are put right here', (select legal_name = 'Olde Rbowner' and email = 'rb-olde@example.com' from public.property_people where id = s3));
  -- listed: what is on file stays as it is, and an empty email can still go in
  begin
    insert into public.agreements (property_id, status, created_at) values (q, 'countersigned', now() - interval '1 day'); j := public.agent_doc_read(q, null); CHECK('listed: they are held', j->'kept' = jsonb_build_object(s3, 'held'));
    REFUSED('listed: nobody selling', format('select public.agent_doc_save(%L, null, ''{"sellers":[]}'', %L)', q, j->'now'), 'full legal name');
    REFUSED('listed: another email', format('select public.agent_doc_save(%L, null, %L, %L)', q, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s3, 'name', 'Olde Rbowner', 'email', 'rb-else@example.com'))), j->'now'), 'changed on the property file');
    REFUSED('listed: another name', format('select public.agent_doc_save(%L, null, %L, %L)', q, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s3, 'name', 'Else Rbowner', 'email', 'rb-olde@example.com'))), j->'now'), 'changed on the property file');
    k := gen_random_uuid(); j := public.agent_doc_save(q, null, jsonb_build_object('sellers', jsonb_build_array(j#>'{now,sellers,0}', jsonb_build_object('id', k, 'name', 'Later Rbowner', 'email', ''))), j->'now'); CHECK('listed: one typed here since isn''t held', not (j->'kept') ? k::text);
    update public.property_people set email = '' where id = s3; j := public.agent_doc_read(q, null); j := public.agent_doc_save(q, null, jsonb_build_object('sellers', jsonb_build_array(j#>'{now,sellers,0}' || '{"email":"rb-new@example.com"}')), j->'now');
    CHECK('listed: an empty email filled in, and the one typed here gone', (select email = 'rb-new@example.com' and role = 'owner' from public.property_people where id = s3) and not exists (select 1 from public.property_people where id = k)); raise exception 'back';
  exception when others then if sqlerrm <> 'back' then bad := bad || E'\nLISTED SELLERS: ' || sqlerrm; end if; end;
  -- one who signs in, on a file that isn't listed
  begin update public.property_people set user_id = gen_random_uuid() where id = s3; CHECK('someone with a sign-in is held', public.agent_doc_read(q, null)->'kept' = jsonb_build_object(s3, 'held')); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nSIGN-IN: ' || sqlerrm; end if; end;
  perform public.agent_doc_drop(q); CHECK('taken off the list, the home as it was', public.agent_doc_read(q, null) is null and (select doc_draft is null and not profile_only from public.properties where id = q));

  -- ── sellers' sign-in ──
  perform set_config('request.jwt.claims', owner1, true);
  CHECK('someone put down as its owner can''t open the home', not public.is_property_party(pid) and not public.timeline_party(pid));
  update public.properties set profile_only = false where id = pid; CHECK('they could if it were a property file', public.is_property_party(pid)); 
  perform set_config('request.jwt.claims', agent, true);
  insert into public.property_people (property_id, position, legal_name, email, role) values (q, 2, 'Robin Rbowner', 'rb-owner@example.com', 'owner'); perform set_config('request.jwt.claims', owner1, true);
  CHECK('an ordinary home''s owner reads it as before', public.is_property_party(q)); perform set_config('request.jwt.claims', agent, true);

  -- ── the offer ──
  j := public.agent_doc_home(null, '2 Rbdoc Road, Rbvale'); pid := (j->>'property_id')::uuid; k := gen_random_uuid();
  j := public.agent_doc_save(pid, null, jsonb_build_object('title', 'RB2/2', 'holder', 'nzret', 'sellers', jsonb_build_array(jsonb_build_object('id', s2, 'name', 'Robin Rbowner', 'email', 'rb-owner@example.com'))), j->'now');
  o1 := public.agent_doc_offer(pid, det, k);
  CHECK('an offer like any other, marked', (select source = 'agent' and status = 'received' and amount = 500000 and doc->>'kind' = 'sale' and doc->>'title' = 'RB2/2' and doc->>'holder' = 'nzret' and doc->>'key' = k::text from public.property_offers where id = o1) and (select doc_draft is null from public.properties where id = pid));
  CHECK('tapped twice: one', public.agent_doc_offer(pid, det, k) = o1 and (select count(*) = 1 from public.property_offers where property_id = pid));
  REFUSED('another with none started', format('select public.agent_doc_offer(%L, %L, gen_random_uuid())', pid, det), 'Start this one');
  o2 := public.agent_offer_add(q, det); CHECK('an ordinary offer isn''t marked', (select doc is null from public.property_offers where id = o2));
  CHECK('no timeline sign for a home not listed', not exists (select 1 from public.timeline_signs(pid) x where x.sign like 'offer:%') and exists (select 1 from public.timeline_signs(q) x where x.sign = 'offer:' || o2));
  begin insert into public.agreements (property_id, status) values (pid, 'countersigned'); CHECK('and there is one once it is', exists (select 1 from public.timeline_signs(pid) x where x.sign = 'offer:' || o1)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then bad := bad || E'\nLISTED SIGN: ' || sqlerrm; end if; end;
  CHECK('the mark is off after', coalesce(current_setting('offers.fn', true), '') = '' and coalesce(current_setting('offers.doc_new', true), '') = '');
  -- the mark and its kind
  REFUSED('the mark changed by hand', format('update public.property_offers set doc = doc || ''{"holder":"vendor_lawyer"}'' where id = %L', o1), 'cannot be changed');
  REFUSED('an ordinary offer marked by hand', format('update public.property_offers set doc = ''{"v":1,"kind":"any"}'' where id = %L', o2), 'cannot be changed');
  REFUSED('one put in marked', format('insert into public.property_offers (property_id, source, doc) values (%L, ''manual'', ''{"v":1,"kind":"any"}'')', q), 'Doc signer');
  perform set_config('offers.fn', 'on', true);
  REFUSED('the kind changed, even inside', format('update public.property_offers set doc = doc || ''{"kind":"any"}'' where id = %L', o1), 'cannot be changed');
  REFUSED('the mark taken off, even inside', format('update public.property_offers set doc = null where id = %L', o1), 'cannot be changed');
  REFUSED('an ordinary offer marked, even inside', format('update public.property_offers set doc = ''{"v":1,"kind":"any"}'' where id = %L', o2), 'cannot be changed');
  perform set_config('offers.fn', '', true);
  -- changed after: the record says so
  j := public.agent_doc_read(pid, o1); pr := j->>'print';
  j2 := public.agent_doc_save(pid, o1, '{"title":"RB2/3"}', j->'now');
  CHECK('the title changed on the agreement, with a record', j2->'now'->>'title' = 'RB2/3' and j2->>'print' <> pr and (select detail->'before'->>'title' = 'RB2/2' and detail->'after'->>'title' = 'RB2/3' from public.offer_events where offer_id = o1 and kind = 'doc_changed'));
  j := public.agent_doc_save(pid, o1, '{"title":"RB2/2"}', j2->'now'); CHECK('put back, the same print', j->>'print' = pr);
  CHECK('an email isn''t on the paper', public.agent_doc_save(pid, o1, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', s2, 'name', 'Robin Rbowner', 'email', 'rb-owner2@example.com'))), j->'now')->>'print' = pr);
  REFUSED('an ordinary offer isn''t opened as one', format('select public.agent_doc_save(%L, %L, ''{"title":"x"}'', ''{"title":""}'')', q, o2), 'No such agreement'); CHECK('nor read as one', public.agent_doc_read(q, o2) is null);

  -- ── a draft made with one set of sellers isn't sent with another ──
  set local session_replication_role = replica;
  insert into public.offer_blanks (id, property_id, document_id, sha256, size_bytes, file_name, pages, sizes, edition, edition_checked, created_by) values (bl, pid, gen_random_uuid(), h, 1, 'rb.pdf', 1, '[[595,842]]', 'RB', true, 'rb');
  insert into public.offer_blank_maps (id, blank_id, version, places, approved, created_by) values (mp, bl, 1, '[]', true, 'rb');
  insert into public.offer_drafts (id, offer_id, property_id, number, blank_id, blank_sha256, map_id, details, edits, placed, needs, path, sha256, size_bytes, created_by)
    select dr, o1, pid, 1, bl, h, mp, details, jsonb_build_object('items', jsonb_build_object('doc_print', pr), 'term_last', 20), '[]', '[]', 'rb-1', h, 1, 'rb' from public.property_offers where id = o1;
  insert into public.offer_drafts (id, offer_id, property_id, number, blank_id, blank_sha256, map_id, details, edits, placed, needs, path, sha256, size_bytes, created_by)
    select dr2, o2, q, 1, bl, h, mp, details, '{"term_last":20}', '[]', '[]', 'rb-2', h, 1, 'rb' from public.property_offers where id = o2;
  set local session_replication_role = origin;
  update public.property_people set legal_name = 'Robin Rbother' where id = s2;   -- on the home's own page
  REFUSED('approved with the sellers changed', format('select public.agent_draft_approve(%L, %L, ''{}'')', dr, h), 'have changed since this draft');
  update public.property_people set legal_name = 'Robin Rbowner' where id = s2;
  CHECK('approved as made', (public.agent_draft_approve(dr, h, '{}')->>'ok')::boolean);
  CHECK('an ordinary draft is approved as before', (public.agent_draft_approve(dr2, h, '{}')->>'ok')::boolean);
  perform set_config('offers.fn', 'on', true); update public.properties set legal_description = 'Lot 9 RB' where id = pid;
  n := 0; begin insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (o1, pid, dr, h, 'in_person', '[[595,842]]', '[]', h, 'rb'); exception when others then n := case when sqlerrm like '%have changed since this draft%' then 1 else 2 end; end;
  CHECK('the agreement keeps the words it was made with, so the home''s own changing doesn''t stop it', n <> 1);
  perform set_config('offers.fn', 'on', true); update public.property_people set legal_name = 'Robin Rbother' where id = s2;
  REFUSED('sent to sign with the sellers changed', format('insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (%L, %L, %L, %L, ''in_person'', ''[[595,842]]'', ''[]'', %L, ''rb'')', o1, pid, dr, h, h), 'have changed since this draft');
  update public.property_people set legal_name = 'Robin Rbowner' where id = s2;
  set local session_replication_role = replica; insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (o1, pid, dr, h, 'in_person', '[[595,842]]', '[]', h, 'rb'); set local session_replication_role = origin;
  perform set_config('offers.fn', '', true);
  REFUSED('home and sellers once it is with them', format('select public.agent_doc_save(%L, %L, ''{"title":"x"}'', %L)', pid, o1, public.agent_doc_read(pid, o1)->'now'), 'gone to be signed'); CHECK('and the page is told', (public.agent_doc_read(pid, o1)->>'sent')::boolean);
  -- a seller's email is where their own link goes and isn't on the paper: that alone still goes in
  j := public.agent_doc_read(pid, o1)->'now'->'sellers';
  REFUSED('a seller''s name once it is with them', format('select public.agent_doc_save(%L, %L, %L, %L)', pid, o1, jsonb_build_object('sellers', jsonb_set(j, '{0,name}', '"Someone Else"')), jsonb_build_object('sellers', j)), 'gone to be signed');
  REFUSED('one seller fewer once it is with them', format('select public.agent_doc_save(%L, %L, %L, %L)', pid, o1, jsonb_build_object('sellers', j - 0), jsonb_build_object('sellers', j)), 'gone to be signed');
  CHECK('a seller''s email once it is with them', (public.agent_doc_save(pid, o1, jsonb_build_object('sellers', jsonb_set(j, '{0,email}', '"new.rb@example.com"')), jsonb_build_object('sellers', j))->>'ok')::boolean);
  CHECK('and nothing on the paper moves', exists (select 1 from public.property_people where property_id = pid and email = 'new.rb@example.com') and public.agent_doc_read(pid, o1)->>'print' = pr);
  -- a second one for the same home starts afresh, and the first keeps its own
  j := public.agent_doc_home(pid, null); CHECK('another for the same home', j->'now'->>'holder' = '' and (select doc->>'holder' = 'nzret' from public.property_offers where id = o1));

  -- ── any other document (B2). Whole signings are in tests/doc-signer-run.sql; here, that it starts, is sent, and is no offer ──
  j := public.agent_doc_home(null, '6 Rbdoc Road, Rbvale', true); pid := (j->>'property_id')::uuid; CHECK('no agreement is got ready for it', (select doc_draft is null from public.properties where id = pid));
  set local session_replication_role = replica;
  insert into public.property_documents (id, property_id, kind, name, title, path, bucket, source, created_by, mime_type, size_bytes, sha256) values (s3, pid, 'Other', 'rb.pdf', 'Rb form', 'properties/' || pid || '/docs/rb.pdf', 'property-files', 'uploaded', 'rb', 'application/pdf', 1, h);
  set local session_replication_role = origin;
  j2 := jsonb_build_object('name', 'Rb form', 'document_id', s3, 'sizes', '[[595,842]]'::jsonb, 'print', h, 'sides', jsonb_build_array(jsonb_build_array(jsonb_build_object('id', s1, 'name', 'Sam Rbsigner', 'email', ''))));
  k := gen_random_uuid(); REFUSED('a file whose fingerprint isn''t confirmed', format('select public.agent_doc_start(%L, %L, %L)', pid, k, j2), 'confirmed by the server');
  insert into public.offer_file_hashes (path, sha256, size_bytes, confirmed_by) values ('properties/' || pid || '/docs/rb.pdf', h, 1, 'rb');
  o3 := (public.agent_doc_start(pid, k, j2)->>'offer_id')::uuid; CHECK('started once', (public.agent_doc_start(pid, k, j2)->>'offer_id')::uuid = o3);
  REFUSED('sent with nowhere to sign', format('select public.agent_doc_release(%L, ''in_person'', %L)', o3, (select jsonb_build_object('name', doc->'name', 'sides', doc->'sides', 'boxes', doc->'boxes') from public.property_offers where id = o3)), 'signature box for Sam Rbsigner');
  j := public.agent_doc_places(o3, jsonb_build_object('boxes', jsonb_build_array(jsonb_build_object('id', 'sigsam1', 'who', s1, 'kind', 'signature', 'page', 1, 'x', 60, 'y', 300, 'w', 120, 'h', 22))), '{"boxes":[]}');
  REFUSED('sent as it was, not as it is', format('select public.agent_doc_release(%L, ''in_person'', ''{"boxes":[]}'')', o3), 'since you opened it');
  j := public.agent_doc_release(o3, 'in_person', (j->'doc') - array['v', 'kind', 'key', 'blank_id', 'print', 'remember', 'known', 'by', 'at']); CHECK('sent', (j->>'ok')::boolean and (select count(*) = 1 from public.doc_forms where print = h));
  CHECK('nobody who signs it is an owner or a buyer', not exists (select 1 from public.property_people where property_id = pid) and not exists (select 1 from public.person_links where property_id = pid));
  CHECK('no sign of an offer', not exists (select 1 from public.timeline_signs(pid)) and (select go = 'doc-signer/{pid}/' || o3 and t[1] = 'Rb form' from public.search_rows() x where x.rid = o3) and public.property_remove_block(pid) like 'A document for signing%');
  REFUSED('a draft put on one as if it were an offer', format('insert into public.offer_drafts (offer_id, property_id, number, blank_id, blank_sha256, map_id, details, placed, needs, path, sha256, size_bytes, created_by) select offer_id, property_id, 2, blank_id, blank_sha256, map_id, details, placed, needs, ''rb-x'', sha256, 1, ''rb'' from public.offer_drafts where offer_id = %L', o3), 'its own page');
  REFUSED('its details changed', format('update public.property_offers set details = ''{}'' where id = %L', o3), 'cannot be changed');
  REFUSED('an agreement''s boxes read as one', format('select public.agent_doc_places(%L, ''{"boxes":[]}'', ''{}'')', o1), 'No such document');
  CHECK('the marks are off after', coalesce(current_setting('offers.fn', true), '') = '' and coalesce(current_setting('offers.doc_new', true), '') = '' and coalesce(current_setting('offers.doc_any', true), '') = '');
  CHECK('the inside ones of B2 can''t be called from the browser', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'doc\_%' and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))));

  raise exception 'ROLLBACK % checks as expected, nothing kept.%', n_ok, case when bad = '' then '' else ' WRONG:' || bad end;
end $t$;
