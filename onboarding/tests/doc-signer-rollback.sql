-- Rollback test for migration 123 (Doc signer). tests/doc-signer-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks and
-- then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email is sent.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; w jsonb; pid uuid; q uuid; o1 uuid; o2 uuid; o3 uuid; s1 uuid := gen_random_uuid(); s2 uuid := gen_random_uuid(); s3 uuid := gen_random_uuid(); k uuid; dr uuid := gen_random_uuid(); dr2 uuid := gen_random_uuid(); bl uuid := gen_random_uuid(); mp uuid := gen_random_uuid(); n int; lh uuid;
  agent text; owner1 text; b_off text; b_props text; b_sign text; b_ev text; b_funcs text; b_trg text; b_pol text; b_tab text; h text := repeat('a1', 32); pr text; det jsonb; t0 int; l0 int;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  det := '{"email":"rb-buyer@example.com","phone":"021 555 0100","seen_docs":"yes","sign":"digital","price":"500000","settlement":{"kind":"relative","days":20},"conditions":[],"purchasers":[{"first":"Ana","last":"Rbbuyer","email":"rb-buyer@example.com","phone":"021 555 0100"}],"kiwisaver":false,"related":false,"lawyer_approval":false,"nominee":false,"privacy":true}';
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_off from public.property_offers x; select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_props from public.properties x;
  select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_sign from public.offer_signings x; select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) into b_ev from public.offer_events x;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('guard_offer', 'is_property_party', 'timeline_signs');
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(x)::text, '|' order by x.tablename, x.policyname)) into b_pol from pg_policies x where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no offer changed, and none is marked', b_off = (select md5(coalesce(string_agg((to_jsonb(x) - 'doc')::text, '|' order by x.id), '')) from public.property_offers x) and not exists (select 1 from public.property_offers where doc is not null));
  CHECK('no home changed', b_props = (select md5(coalesce(string_agg((to_jsonb(x) - 'doc_draft')::text, '|' order by x.id), '')) from public.properties x) and not exists (select 1 from public.properties where doc_draft is not null));
  CHECK('no signing changed', b_sign = (select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from public.offer_signings x));
  CHECK('no offer record changed', b_ev = (select md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by x.id), '')) from public.offer_events x));
  CHECK('no other function changed', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('guard_offer', 'is_property_party', 'timeline_signs', 'doc_listed', 'doc_facts_now', 'doc_print', 'doc_row', 'guard_doc_facts', 'agent_doc_home', 'agent_doc_read', 'agent_doc_save', 'agent_doc_offer', 'agent_doc_drop')));
  CHECK('no other trigger changed, the ones on signed records among them', b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname <> 'guard_doc_facts'));
  CHECK('no policy changed', b_pol = (select md5(string_agg(to_jsonb(x)::text, '|' order by x.tablename, x.policyname)) from pg_policies x where schemaname = 'public'));
  CHECK('two columns added and nothing else', b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public' and c.column_name not in ('doc', 'doc_draft')));

  -- ── who may call it ──
  perform set_config('request.jwt.claims', owner1, true);
  REFUSED('someone else starting one', $q$select public.agent_doc_home(null, '1 Rbdoc Road, Rbvale')$q$, 'Only Tim');
  REFUSED('someone else reading one', $q$select public.agent_doc_read(gen_random_uuid(), null)$q$, 'Only Tim');
  REFUSED('someone else saving one', $q$select public.agent_doc_save(gen_random_uuid(), null, '{"title":"x"}', '{"title":""}')$q$, 'Only Tim');
  REFUSED('someone else adding its offer', $q$select public.agent_doc_offer(gen_random_uuid(), '{}', gen_random_uuid())$q$, 'Only Tim');
  REFUSED('someone else taking one off', $q$select public.agent_doc_drop(gen_random_uuid())$q$, 'Only Tim');
  CHECK('the inside ones can''t be called from the browser', not has_function_privilege('authenticated', 'public.doc_row(uuid,uuid)', 'execute') and not has_function_privilege('authenticated', 'public.doc_facts_now(uuid,uuid)', 'execute') and not has_function_privilege('authenticated', 'public.doc_print(uuid,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.doc_listed(uuid)', 'execute') and not has_function_privilege('authenticated', 'public.guard_doc_facts()', 'execute') and not has_function_privilege('anon', 'public.agent_doc_home(uuid,text)', 'execute'));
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
  j := public.agent_doc_read(pid, null);
  CHECK('the address put right', public.agent_doc_save(pid, null, '{"address":"1A Rbdoc Road, Rbvale"}', j->'now')->'now'->>'address' = '1A Rbdoc Road, Rbvale');
  REFUSED('to one that is another home', format('select public.agent_doc_save(%L, null, ''{"address":"9 rbdoc road, Rbvale"}'', %L)', pid, public.agent_doc_read(pid, null)->'now'), 'already on file');

  -- ── a home that is on file, with an old owner ──
  j := public.agent_doc_home(q, null); CHECK('its owner is brought in to check', j->'now'->'sellers'->0->>'name' = 'Old Rbowner' and not (j->>'readdress')::boolean);
  REFUSED('its address isn''t changed here', format('select public.agent_doc_save(%L, null, ''{"address":"10 Rbdoc Road, Rbvale"}'', %L)', q, j->'now'), 'on its own page');
  k := gen_random_uuid(); j := public.agent_doc_save(q, null, jsonb_build_object('sellers', jsonb_build_array(jsonb_build_object('id', k, 'name', 'New Rbowner', 'email', ''))), j->'now');
  CHECK('the old one is kept as a past owner', (select role = 'former' from public.property_people where id = s3) and (select role = 'owner' and position = 1 from public.property_people where id = k));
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

  raise exception 'ROLLBACK % checks as expected, nothing kept.%', n_ok, case when bad = '' then '' else ' WRONG:' || bad end;
end $t$;
