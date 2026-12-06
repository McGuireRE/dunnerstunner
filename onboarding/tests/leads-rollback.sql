-- Rollback test for migration 059 (Leads pass 1). Run with onboarding/tests/leads-rollback.js, which puts the whole migration inside the
-- block, runs the checks and then raises, which undoes it all. Nothing is kept. The output is the exception message: values in lower
-- case; a line in CAPITALS means a value was wrong or something that should have been refused was allowed. The agent is simulated with
-- request.jwt.claims. Made-up names and addresses only ("Owner One", "12 Sample Place"); nothing sends email.
do $t$
declare out text := ''; r jsonb; r2 jsonb; x text; n int; m int; b boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := json_build_object('email', 'owner.one@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text;
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; g0 text; g1 text; props0 bigint; c0 bigint; rel0 bigint;
  k bigint; qm0 text; rs0 text; qm1 text; rs1 text; vp uuid; vc uuid; vpl uuid; vq uuid; ca uuid; cb uuid; lnk uuid;
  vendor_claims text := json_build_object('email', 'given.one@example.com', 'sub', '44444444-4444-4444-4444-444444444444', 'role', 'authenticated')::text;
  found_claims text := json_build_object('email', 'found.one@example.com', 'sub', '55555555-5555-5555-5555-555555555555', 'role', 'authenticated')::text;
  found2_claims text := json_build_object('email', 'found.two@example.com', 'sub', '66666666-6666-6666-6666-666666666666', 'role', 'authenticated')::text;
  given2_claims text := json_build_object('email', 'given.two@example.com', 'sub', '77777777-7777-7777-7777-777777777777', 'role', 'authenticated')::text;
  plv_claims text := json_build_object('email', 'pl.vendor@example.com', 'sub', '88888888-8888-8888-8888-888888888888', 'role', 'authenticated')::text;
  l1 uuid; l2 uuid; l3 uuid; l4 uuid; l5 uuid; p1 uuid; p3 uuid; p4 uuid; p5 uuid; c1 uuid; c2 uuid; c3 uuid; fv uuid; lk uuid; t1 uuid; ow uuid; fid uuid;
begin
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g0;
  select count(*) into props0 from public.properties; select count(*) into c0 from public.crm_contacts;
  -- the two existing functions 059 tightens, as they stand before (comment lines left out)
  select regexp_replace(prosrc, E'\\n[ ]*--[^\\n]*', '', 'g') into qm0 from pg_proc where oid = 'public.qa_mine(text,uuid,uuid)'::regprocedure;
  select regexp_replace(prosrc, E'\\n[ ]*--[^\\n]*', '', 'g') into rs0 from pg_proc where oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure;

  execute $mig$__MIGRATION__$mig$;

  -- each is now what the file says, and differs from before only by the one marked change
  select regexp_replace(prosrc, E'\\n[ ]*--[^\\n]*', '', 'g') into qm1 from pg_proc where oid = 'public.qa_mine(text,uuid,uuid)'::regprocedure;
  select regexp_replace(prosrc, E'\\n[ ]*--[^\\n]*', '', 'g') into rs1 from pg_proc where oid = 'public.agent_person_link_resolve(uuid,boolean)'::regprocedure;
  if md5(qm1) <> md5($b$__QA_MINE__$b$) then out := out || 'QA_MINE IS NOT THE FILE''S; '; end if;
  if md5(rs1) <> md5($b$__RESOLVE__$b$) then out := out || 'AGENT_PERSON_LINK_RESOLVE IS NOT THE FILE''S; '; end if;
  if md5(replace(qm1, ' and m.got is distinct from ''found''', '')) <> md5(qm0) then out := out || 'QA_MINE CHANGED MORE THAN THE FOUND RULE; '; end if;
  if md5(replace(replace(rs1, ', source, got, found_where, found_on)', ', source)'), ', m.source, m.got, m.found_where, m.found_on from', ', m.source from')) <> md5(rs0) then out := out || 'AGENT_PERSON_LINK_RESOLVE CHANGED MORE THAN THE THREE COLUMNS; '; end if;
  out := out || 'qa_mine ' || left(md5(qm1), 8) || ', resolve ' || left(md5(rs1), 8) || '; ';

  perform set_config('request.jwt.claims', agent, true);
  -- applying it changes nothing anyone sees
  select count(*) into n from public.properties where profile_only;
  select count(*) into m from public.crm_contacts where relationship <> 'contact' or temperature <> 'dormant';
  out := out || 'after apply: ' || n || ' profile-only, ' || m || ' relabelled, ' || (select count(*) from public.leads) || ' leads; ';
  if n <> 0 or m <> 0 or (select count(*) from public.leads) <> 0 or (select count(*) from public.properties) <> props0 then out := out || 'APPLYING IT CHANGED A RECORD; '; end if;
  if (select count(*) from public.crm_contact_methods where got is not null) <> 0 then out := out || 'EXISTING METHODS MARKED; '; end if;
  if not exists (select 1 from public.repo_kinds where kind = 'Post or listing screenshot' and not shareable and not exportable) then out := out || 'SCREENSHOT KIND MISSING OR SHAREABLE; '; end if;

  -- ── quick capture: a seller with an address and a found email; nothing written that opens a vendor page ──
  r := public.agent_lead_create('{"kind":"seller","address":"12 Sample Place, Kenmure, Dunedin","notes":"Facebook post, wants to sell before winter","link":"https://example.com/post/1","name":"Owner One","email":"Owner.One@example.com","email_got":"found","email_where":"Facebook profile"}');
  l1 := (r->>'id')::uuid; p1 := (r->>'property_id')::uuid; c1 := (r->'person'->>'contact_id')::uuid;
  out := out || 'capture made=' || (r->>'made') || ' matched=' || (r->>'matched') || '; ';
  if not (select profile_only from public.properties where id = p1) or (r->>'made') <> 'true' then out := out || 'THE LEAD''S PROPERTY IS NOT PROFILE ONLY; '; end if;
  if (select relationship from public.crm_contacts where id = c1) <> 'lead' then out := out || 'A NEW PERSON ON A LEAD IS NOT A LEAD; '; end if;
  if (select got from public.crm_contact_methods where contact_id = c1 and kind = 'email') is distinct from 'found'
     or (select found_where from public.crm_contact_methods where contact_id = c1 and kind = 'email') is distinct from 'Facebook profile' then out := out || 'THE FOUND EMAIL IS NOT MARKED FOUND; '; end if;
  if exists (select 1 from public.property_people where property_id = p1) or exists (select 1 from public.prelistings where property_id = p1)
     or exists (select 1 from public.agreements where property_id = p1) then out := out || 'A LEAD WROTE AN ACCESS ROW; '; end if;
  if not exists (select 1 from public.person_links where source = 'lead' and source_id = l1 and contact_id = c1) then out := out || 'NO LEAD PERSON LINK; '; end if;
  if not exists (select 1 from public.crm_property_links where contact_id = c1 and property_id = p1 and role = 'owner' and is_current and source = 'lead') then out := out || 'NO OWNER LINK; '; end if;

  -- the person whose email it is signs in: they reach nothing
  perform set_config('request.jwt.claims', stranger, true);
  if public.is_property_party(p1) then out := out || 'THE FOUND EMAIL OPENS THE PROPERTY; '; end if;
  execute 'set local role authenticated';
  select count(*) into n from public.leads; select count(*) into m from public.properties where id = p1;
  execute 'reset role';
  out := out || 'stranger reads ' || n || ' leads, ' || m || ' of the property; ';
  if n <> 0 or m <> 0 then out := out || 'A VENDOR READ A LEAD; '; end if;
  begin perform public.agent_lead_create('{"kind":"seller","place":"Somewhere"}'); out := out || 'A STRANGER MADE A LEAD; '; exception when others then null; end;
  begin perform public.agent_leads(); out := out || 'A STRANGER LISTED LEADS; '; exception when others then null; end;
  begin perform public.agent_lead_get(l1); out := out || 'A STRANGER READ A LEAD; '; exception when others then null; end;
  begin perform public.my_property_profile(p1); r := public.my_property_profile(p1); if jsonb_array_length(coalesce(r->'facts', '[]')) > 0 then out := out || 'A STRANGER READ THE PROFILE; '; end if; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);
  execute 'set local role authenticated';
  begin insert into public.leads (kind, place) values ('buyer', 'x'); out := out || 'TIM WROTE A LEAD DIRECTLY; '; exception when others then null; end;
  begin update public.properties set profile_only = true where id = (select id from public.properties where not profile_only order by created_at limit 1); if found then out := out || 'A FILE WAS MADE PROFILE ONLY; '; end if; exception when others then null; end;
  begin insert into public.properties (address, profile_only) values ('99 Hidden Way, Testville', true); out := out || 'A DIRECT INSERT MADE A PROFILE-ONLY PROPERTY; '; exception when others then null; end;
  execute 'reset role';

  -- privileges: closed to PUBLIC and anon
  for x in select p.oid::regprocedure::text from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and (p.proname like 'agent_lead%' or p.proname in ('agent_contact_save', 'agent_contact_method', 'agent_contact_owns', 'agent_person_get', 'agent_people', 'agent_leads')) loop
    if has_function_privilege('anon', x, 'execute') then out := out || 'ANON CAN RUN ' || upper(x) || '; '; end if;
    if not has_function_privilege('authenticated', x, 'execute') then out := out || 'TIM CAN''T RUN ' || upper(x) || '; '; end if;
  end loop;
  for x in select p.oid::regprocedure::text from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname in ('lead_property_for', 'lead_method', 'lead_person_json', 'lead_becomes_file', 'guard_profile_only', 'guard_shelf_profile_only') loop
    if has_function_privilege('authenticated', x, 'execute') then out := out || 'A HELPER IS OPEN: ' || upper(x) || '; '; end if;
  end loop;

  -- ── a second lead at the same address shares the record; a place-only lead has an empty address no matcher finds ──
  r := public.agent_lead_create('{"kind":"seller","address":"12  sample place, kenmure, dunedin","notes":"Neighbour mentioned it"}'); l2 := (r->>'id')::uuid;
  if (r->>'property_id')::uuid is distinct from p1 or (r->>'matched') <> 'true' then out := out || 'THE SAME ADDRESS MADE A SECOND RECORD; '; end if;
  r := public.agent_lead_create('{"kind":"seller","place":"Kenmure","notes":"Big hedge, for sale sign coming"}'); l3 := (r->>'id')::uuid; p3 := (r->>'property_id')::uuid;
  if (select address from public.properties where id = p3) <> '' or not (select profile_only from public.properties where id = p3) then out := out || 'A PLACE-ONLY LEAD HAS AN ADDRESS; '; end if;
  if public.appraisal_addr_same('', 'Kenmure') or public.appraisal_addr_same('', '1 Kenmure Road, Kenmure') then out := out || 'AN EMPTY ADDRESS MATCHES; '; end if;
  if public.sales_prop_key('') is not null then out := out || 'AN EMPTY ADDRESS HAS A KEY; '; end if;
  r := public.agent_inspection_start(null, 'Kenmure');
  if (r->>'property_id')::uuid = p3 then out := out || 'THE DISCLOSURES CHECK MATCHED AN EMPTY ADDRESS; '; end if;
  if (select became_file_at from public.leads where id = l3) is not null then out := out || 'A PLACE-ONLY LEAD BECAME A FILE BY ITSELF; '; end if;
  begin perform public.agent_lead_create('{"kind":"seller"}'); out := out || 'AN EMPTY CAPTURE SAVED; '; exception when others then out := out || 'empty capture refused (' || sqlerrm || '); '; end;
  begin perform public.agent_lead_create('{"kind":"landlord","place":"x"}'); out := out || 'A WRONG KIND SAVED; '; exception when others then null; end;
  begin perform public.agent_lead_create('{"kind":"seller","place":"x","link":"javascript:alert(1)"}'); out := out || 'A BAD LINK SAVED; '; exception when others then null; end;
  -- the address goes on when known, refused while another record holds it
  r := public.agent_lead_save(l3, '{"address":"7 Trial Terrace, Kenmure, Dunedin","said":"Selling privately"}');
  if (select address from public.properties where id = p3) <> '7 Trial Terrace, Kenmure, Dunedin' then out := out || 'THE ADDRESS DIDN''T GO ON; '; end if;
  begin perform public.agent_lead_save(l3, '{"address":"12 Sample Pl, Kenmure"}'); out := out || 'AN ADDRESS ON RECORD WAS TAKEN TWICE; '; exception when others then out := out || 'taken address refused; '; end;
  -- a profile-only property is never put in Removed
  begin perform public.agent_property_shelve(p3, 'remove'); out := out || 'A LEAD''S PROPERTY WENT TO REMOVED; '; exception when others then out := out || 'remove refused (' || sqlerrm || '); '; end;
  begin insert into public.record_shelf (kind, record_id, state, by, label) values ('property', p3, 'removed', 'test', 'x'); out := out || 'THE SHELF TOOK A LEAD''S PROPERTY; '; exception when others then
    if sqlerrm not like '%lead''s property%' then out := out || 'THE SHELF REFUSED FOR ANOTHER REASON: ' || upper(sqlerrm) || '; '; end if; end;
  if exists (select 1 from public.record_shelf where record_id = p3) or (select address from public.properties where id = p3) = '' then out := out || 'THE REFUSED REMOVE LEFT SOMETHING; '; end if;

  -- ── people around them, everything they own, what they want, contact avenues ──
  r := public.agent_lead_person(l1, '{"as":"partner","name":"Partner One","phone":"021 555 0101","phone_got":"given"}'); c2 := (r->>'contact_id')::uuid;
  if not exists (select 1 from public.crm_relationships where from_contact_id = c1 and to_contact_id = c2 and relationship = 'partner') then out := out || 'NO PARTNER; '; end if;
  if (select kind from public.crm_contact_methods where contact_id = c2) <> 'mobile' then out := out || 'A MOBILE IS NOT A MOBILE; '; end if;
  r := public.agent_lead_person(l1, '{"as":"owner","name":"Owner Two","email":"owner.two@example.com","email_got":"given"}'); c3 := (r->>'contact_id')::uuid;
  r := public.agent_contact_method(c1, '{"kind":"social","label":"Messenger","value":"owner.one.sample","got":"found","where":"Facebook group"}');
  if r->>'label' <> 'Messenger' or r->>'got' <> 'found' then out := out || 'A SOCIAL AVENUE WRONG; '; end if;
  r := public.agent_contact_method(c1, '{"kind":"email","value":"owner.one@example.com","got":"given"}');
  if r->>'got' <> 'found' or not (r->>'kept_found')::boolean then out := out || 'A FOUND EMAIL ADDED AGAIN AS GIVEN TURNED GIVEN; '; end if;   -- (third review)
  update public.crm_contact_methods set got = 'found' where contact_id = c1 and kind = 'email';   -- back to found for the First visit check below
  r := public.agent_contact_owns(c1, '{"address":"3 Former Street, Liberton, Dunedin","current":false,"started_on":"2015-02-01","ended_on":"2020-06-30","notes":"Sold 2020"}'); ow := (r->>'property_id')::uuid;
  if not (select profile_only from public.properties where id = ow) or r->>'source' <> 'relab_tim' or (r->>'is_current')::boolean then out := out || 'AN OWNED PROPERTY WRONG ' || r::text || '; '; end if;
  r := public.agent_contact_save(c1, '{"notes":"Met at the school fair","want":{"type":"seller","motivation":"Moving north","timeframe":"Before winter","price_expectation":"850000"}}');
  if (select property_id from public.crm_profiles where contact_id = c1 and profile_type = 'seller') is not null then out := out || 'A LEAD''S WANT IS ON A PROPERTY; '; end if;
  select count(*) into n from public.qa_answers where contact_id = c1 and source = 'seller_profile';
  select count(*) into m from public.qa_answers where source = 'seller_profile' and property_id in (p1, p3);
  out := out || 'seller notes in the bank: ' || n || ', on the property: ' || m || '; ';
  if m <> 0 or exists (select 1 from public.qa_answers where source = 'seller_profile' and contact_id = c1 and by_vendor) then out := out || 'SECOND-HAND WORDS REACHED THE PROPERTY''S ANSWERS; '; end if;
  r := public.agent_contact_save(c2, '{"want":{"type":"buyer","price_min":"500000","price_max":"650000","suburbs":["Kenmure","Mornington"],"bedrooms_min":"3","note":"Needs a garage"}}');
  if (select suburbs from public.crm_profiles where contact_id = c2 and profile_type = 'buyer') <> array['Kenmure', 'Mornington'] then out := out || 'A BUYER''S WANT WRONG; '; end if;

  -- ── touches, the next step, notes ──
  r := public.agent_lead_touch(l1, '{"channel":"door_knock","summary":"Nobody home, left a card"}');
  if r->>'channel' <> 'door_knock' or not exists (select 1 from public.crm_communication_links where lead_id = l1 and contact_id = c1 and property_id = p1) then out := out || 'A TOUCH WRONG; '; end if;
  r := public.agent_lead_touch(l1, '{"channel":"sighting"}'); if r->>'direction' <> 'internal' then out := out || 'A SIGHTING IS NOT INTERNAL; '; end if;
  begin perform public.agent_lead_touch(l1, '{"channel":"pigeon"}'); out := out || 'A WRONG CHANNEL SAVED; '; exception when others then null; end;
  r := public.agent_lead_step(l1, '{"title":"Call after the open home","due_on":"2026-12-08"}');
  r := public.agent_lead_step(l1, '{"title":"Call after the open home, Tuesday","due_on":"2026-12-09"}');
  select count(*) into n from public.crm_tasks where lead_id = l1 and done_at is null;
  if n <> 1 or (select title from public.crm_tasks where lead_id = l1 and done_at is null) <> 'Call after the open home, Tuesday' then out := out || 'MORE THAN ONE OPEN STEP; '; end if;
  r := public.agent_lead_step(l1, '{"done":true,"title":"Send a letter","due_on":"2026-12-12"}');
  out := out || 'steps ' || (select count(*) from public.crm_tasks where lead_id = l1) || ', open ' || (select count(*) from public.crm_tasks where lead_id = l1 and done_at is null) || '; ';
  begin insert into public.crm_tasks (title, lead_id) values ('Second open step', l1); out := out || 'TWO OPEN STEPS ALLOWED; '; exception when others then null; end;
  r := public.agent_lead_note(l1, 'Hedge needs a trim before photos');
  if not exists (select 1 from public.property_notes where prop_key = public.sales_prop_key('12 Sample Place, Kenmure, Dunedin') and audience = 'private') then out := out || 'NO PLACE NOTE; '; end if;
  r := public.agent_lead_create('{"kind":"buyer","place":"Mornington, Kenmure","notes":"Looking for 3 bedrooms","said":"Posted in a buyers group"}'); l4 := (r->>'id')::uuid;
  if (r->>'property_id') is not null then out := out || 'A BUYER LEAD HAS A PROPERTY; '; end if;
  begin perform public.agent_lead_note(l4, 'x'); out := out || 'A NOTE WITH NO ADDRESS SAVED; '; exception when others then null; end;
  begin perform public.agent_lead_touch(l4, '{"channel":"call"}'); out := out || 'A TOUCH WITH NOBODY SAVED; '; exception when others then null; end;

  -- ── close and reopen; lead to contact; the LockedOn tick ──
  r := public.agent_lead_close(l2, 'no_reply', 'Three letters'); if r->>'status' <> 'closed' then out := out || 'CLOSE WRONG; '; end if;
  r := public.agent_lead_reopen(l2); if r->>'status' <> 'open' or r->>'closed_reason' is not null then out := out || 'REOPEN WRONG; '; end if;
  r := public.agent_lead_close(l2, 'sold_other', '');
  select count(*) into n from public.crm_contacts where relationship = 'lead';
  r := public.agent_people(); if r::text like '%' || c1::text || '%' then out := out || 'A LEAD IS ON PEOPLE; '; end if;
  r := public.agent_lead_connect(l1);
  if (select relationship from public.crm_contacts where id = c1) <> 'contact' or (select relationship from public.crm_contacts where id = c3) <> 'contact' or (select temperature from public.crm_contacts where id = c1) <> 'dormant' then out := out || 'CONNECT DIDN''T MAKE THEM CONTACTS; '; end if;
  if (select relationship from public.crm_contacts where id = c2) <> 'lead' then out := out || 'CONNECT CHANGED SOMEONE AROUND THEM; '; end if;
  r := public.agent_people(); if r::text not like '%' || c1::text || '%' then out := out || 'A CONTACT IS NOT ON PEOPLE; '; end if;
  r := public.agent_lead_lockedon(l1, true); if r->>'lockedon_added_at' is null then out := out || 'NO LOCKEDON DATE; '; end if;
  if (select connected_at from public.leads where id = l1) is null or (select became_file_at from public.leads where id = l1) is not null then out := out || 'CONNECTED WRONG; '; end if;

  -- ── council facts fill themselves: council values, chosen automatically, never ticked ──
  insert into public.council_lookups (asked, matched_address, council, status, result, created_by) values ('12 Sample Place, Kenmure, Dunedin', '12 Sample Place, Kenmure, Dunedin', 'Dunedin City Council', 'ok',
    '{"values":[{"key":"title_ref","label":"Title reference","value":"OT1A/100","display":"OT1A/100","source_name":"LINZ","as_of_label":"1 Dec 2026","fetched_at":"2026-12-06T00:00:00Z"},{"key":"land_area","label":"Land area","value":"612.4","display":"612 m²","source_name":"Dunedin City Council","fetched_at":"2026-12-06T00:00:00Z"},{"key":"capital_value","label":"Capital value","value":"780000","display":"$780,000","source_name":"Dunedin City Council","as_of_label":"1 Sep 2025","fetched_at":"2026-12-06T00:00:00Z"}]}', 'test')
    returning id into lk;
  r := public.agent_lead_council(l1, lk);
  out := out || 'council recorded ' || (r->>'recorded') || '; ';
  if (r->>'recorded')::int <> 3 then out := out || 'COUNCIL VALUES NOT RECORDED; '; end if;
  if exists (select 1 from public.property_profile pr join public.property_fact_values f on f.id = pr.value_id where pr.property_id = p1 and f.source = 'council') then out := out || 'A COUNCIL VALUE WAS CHOSEN FOR TIM; '; end if;
  if not exists (select 1 from public.property_fact_values where property_id = p1 and key = 'pLand' and source = 'council' and value = '612'::jsonb) then out := out || 'NO COUNCIL LAND AREA BESIDE; '; end if;
  if (select title_ref from public.properties where id = p1) is not null or (select legal_description from public.properties where id = p1) is not null
     or (select description->>'pLand' from public.properties where id = p1) is not null then out := out || 'A COUNCIL VALUE WAS WRITTEN ONTO THE PROPERTY ROW; '; end if;
  begin perform public.agent_lead_council(l3, lk); out := out || 'A LOOKUP FOR ANOTHER ADDRESS WAS USED; '; exception when others then null; end;

  -- ── the First visit offers the lead's owners (given email only); the property becomes the file; then property_people is written ──
  r := public.agent_lead_people_for(p1);
  out := out || 'offered ' || jsonb_array_length(r) || '; ';
  if r::text like '%owner.one@example.com%' then out := out || 'A FOUND EMAIL WAS OFFERED TO THE FILE; '; end if;
  if r::text not like '%owner.two@example.com%' then out := out || 'A GIVEN EMAIL WAS NOT OFFERED; '; end if;
  fv := gen_random_uuid();
  r := public.agent_fv_start(fv, null, '12 Sample Place, Kenmure, Dunedin', 'address', null, now());
  if (r->>'property_id')::uuid is distinct from p1 and (select property_id from public.first_visits where id = fv) is distinct from p1 then out := out || 'THE FIRST VISIT DIDN''T MATCH THE LEAD''S PROPERTY; '; end if;
  if (select profile_only from public.properties where id = p1) then out := out || 'THE FLAG DIDN''T CLEAR; '; end if;
  if (select became_file_at from public.leads where id = l1) is null then out := out || 'THE LEAD WAS NOT STAMPED; '; end if;
  if (select became_file_at from public.leads where id = l2) is not null then out := out || 'A CLOSED LEAD WAS STAMPED; '; end if;
  if exists (select 1 from public.property_people where property_id = p1) then out := out || 'PROPERTY PEOPLE BEFORE TIM ADDED ANYONE; '; end if;
  r := public.agent_fv_person(fv, gen_random_uuid(), 'Owner Two', 'owner.two@example.com', '', true, null, true);
  if not exists (select 1 from public.property_people where property_id = p1 and lower(email) = 'owner.two@example.com') then out := out || 'TIM''S ADD DIDN''T REACH THE FILE; '; end if;
  begin update public.properties set profile_only = true where id = p1; out := out || 'A FILE WAS MADE PROFILE ONLY AGAIN; '; exception when others then null; end;
  if public.agent_lead_council(l1, lk)->>'file' <> 'true' then out := out || 'COUNCIL FILL RAN ON A FILE; '; end if;

  -- each other start makes the file in the same one place
  r := public.agent_lead_create('{"kind":"seller","address":"4 Example Road, Kenmure, Dunedin"}'); l5 := (r->>'id')::uuid; p4 := (r->>'property_id')::uuid;
  r := public.agent_inspection_start(p4, null);
  if (select profile_only from public.properties where id = p4) or (select became_file_at from public.leads where id = l5) is null then out := out || 'THE DISCLOSURES CHECK DIDN''T MAKE THE FILE; '; end if;
  r := public.agent_lead_create('{"kind":"seller","address":"5 Example Road, Kenmure, Dunedin"}'); p5 := (r->>'property_id')::uuid;
  insert into public.appraisal_views (property_id, address, title) values (p5, '5 Example Road, Kenmure, Dunedin', 'Market appraisal');
  if (select profile_only from public.properties where id = p5) then out := out || 'AN APPRAISAL DIDN''T MAKE THE FILE; '; end if;
  r := public.agent_lead_create('{"kind":"seller","address":"6 Example Road, Kenmure, Dunedin"}'); p5 := (r->>'property_id')::uuid;
  insert into public.prelistings (address, contact_name, contact_email, property_id) values ('6 Example Road, Kenmure, Dunedin', 'Owner Six', 'owner.six@example.com', p5);
  if (select profile_only from public.properties where id = p5) then out := out || 'QUESTIONS BEFORE WE MEET DIDN''T MAKE THE FILE; '; end if;
  r := public.agent_lead_create('{"kind":"seller","address":"8 Example Road, Kenmure, Dunedin"}'); p5 := (r->>'property_id')::uuid;
  insert into public.agreements (address, property_id) values ('8 Example Road, Kenmure, Dunedin', p5);
  if (select profile_only from public.properties where id = p5) then out := out || 'AN AGREEMENT DIDN''T MAKE THE FILE; '; end if;
  out := out || 'files made by work: ' || (select count(*) from public.leads where became_file_at is not null) || '; ';

  -- reading
  r := public.agent_lead_get(l1);
  if jsonb_array_length(r->'touches') <> 2 or jsonb_array_length(r->'steps') <> 2 or jsonb_array_length(r->'owners') <> 1 or jsonb_array_length(r->'around') <> 1 or jsonb_array_length(r->'place_notes') <> 1 then out := out || 'THE LEAD READS WRONG ' || left(r::text, 300) || '; '; end if;
  r := public.agent_person_get(c1);
  if jsonb_array_length(r->'owns') <> 2 or jsonb_array_length(r->'wants') <> 1 or jsonb_array_length(r->'methods') <> 2 then out := out || 'THE PERSON READS WRONG ' || left(r::text, 300) || '; '; end if;
  r := public.agent_leads(); out := out || 'leads ' || jsonb_array_length(r) || '; ';
  r := public.agent_contact_owns(c1, jsonb_build_object('remove', true, 'id', (select id from public.crm_property_links where contact_id = c1 and property_id = ow)));
  begin perform public.agent_contact_owns(c1, jsonb_build_object('remove', true, 'id', (select id from public.crm_property_links where contact_id = c1 and property_id = p1))); out := out || 'A LEAD''S OWNER LINK WAS REMOVED AS TYPED; '; exception when others then null; end;

  -- ── a found email reads nothing; a given email and an email with no mark read what they read before ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('20 Vendor Way, Kenmure, Dunedin') returning id into vp;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (vp, 1, 'Vendor One', 'given.one@example.com', 'owner', 'agent');
  select contact_id into vc from public.property_people where property_id = vp;
  if vc is null then select contact_id into vc from public.person_links where source = 'property_people' and property_id = vp; end if;
  insert into public.qa_answers (question_key, property_id, contact_id, value, source, source_ref, by_vendor) values ('motivation', vp, vc, '"Ready to move"', 'quiet_list_seller_form', gen_random_uuid(), true);
  insert into public.prelistings (address, contact_name, contact_email, property_id) values ('20 Vendor Way, Kenmure, Dunedin', 'Vendor Pl', 'pl.vendor@example.com', vp) returning id into vpl;
  insert into public.qa_answers (question_key, property_id, contact_id, value, source, source_ref, by_vendor) values ('other_agents_spoken', vp, (select contact_id from public.person_links where source = 'prelisting' and source_id = vpl), '"No"', 'questionnaire', vpl, true)
    on conflict (question_key, source, source_ref) do nothing;
  insert into public.property_documents (property_id, kind, name, path, source, bucket) values (vp, 'LIM report', 'lim.pdf', 'properties/' || vp || '/docs/x-lim.pdf', 'uploaded', 'property-files') returning id into vq;
  perform public.agent_repo_share(vq, true);   -- shared with the vendors, so a vendor's list has it
  perform public.agent_contact_method(vc, '{"kind":"email","value":"found.one@example.com","got":"found","where":"Relab"}');
  perform public.agent_contact_method(vc, '{"kind":"email","value":"given.two@example.com","got":"given"}');
  perform public.agent_contact_method((select contact_id from public.person_links where source = 'prelisting' and source_id = vpl), '{"kind":"email","value":"found.two@example.com","got":"found"}');
  -- as each email signs in: the answers they read, whether the property is theirs, its profile, its documents
  foreach x in array array[vendor_claims, given2_claims, found_claims, found2_claims, plv_claims] loop
    perform set_config('request.jwt.claims', x, true);
    execute 'set local role authenticated';
    select count(*) into n from public.qa_answers where property_id = vp; select count(*) into m from public.properties where id = vp;
    execute 'reset role';
    b := public.is_property_party(vp);
    begin select count(*) into k from public.vendor_repo_list(vp); exception when others then k := 0; end;
    if (x::jsonb->>'email') like 'found%' and k <> 0 then out := out || 'A FOUND EMAIL LISTED THE DOCUMENTS; '; end if;
    out := out || (x::jsonb->>'email') || ' answers ' || n || ' property ' || m || ' party ' || b || ' docs ' || k || '; ';
    if (x::jsonb->>'email') like 'found%' and (n <> 0 or m <> 0 or b) then out := out || 'A FOUND EMAIL READ ' || upper(x::jsonb->>'email') || '''S ANSWERS OR PROPERTY; '; end if;
    if (x::jsonb->>'email') like 'found%' then begin if jsonb_array_length(coalesce(public.my_property_profile(vp)->'facts', '[]')) > 0 then out := out || 'A FOUND EMAIL READ THE PROFILE; '; end if; exception when others then null; end; end if;
    if (x::jsonb->>'email') in ('given.one@example.com', 'given.two@example.com') and n <> 1 then out := out || 'A GIVEN OR UNMARKED EMAIL LOST ITS ANSWERS (' || upper(x::jsonb->>'email') || ' ' || n || '); '; end if;
    if (x::jsonb->>'email') = 'pl.vendor@example.com' and n < 1 then out := out || 'THE QUESTIONNAIRE CONTACT LOST THEIR ANSWERS; '; end if;
  end loop;
  -- (second review) a found mark never lands on a vendor's own email: by capture, by "Add a way to reach them", or by a join
  perform set_config('request.jwt.claims', agent, true);
  r := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'property_id', vp, 'name', 'Vendor One', 'email', 'given.one@example.com', 'email_got', 'found', 'email_where', 'Facebook'));
  if (r->'person'->>'contact_id')::uuid is distinct from vc then out := out || 'THE CAPTURE DID NOT FIND THE VENDOR''S RECORD; '; end if;
  perform public.agent_contact_method(vc, '{"kind":"email","value":"given.one@example.com","got":"found","where":"Relab"}');
  insert into public.crm_contacts (display_name) values ('Vendor One') returning id into ca;
  perform public.agent_contact_method(ca, '{"kind":"email","value":"given.one@example.com","got":"found","where":"Facebook"}');
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (ca, 'lead', gen_random_uuid(), 'new', 'Check', vc) returning id into lnk;
  perform public.agent_person_link_resolve(lnk, true);
  x := (select coalesce(got, 'no mark') from public.crm_contact_methods where contact_id = vc and value_norm = 'given.one@example.com');
  out := out || 'vendor email after capture, add and join: ' || x || '; ';
  if x <> 'no mark' then out := out || 'A FOUND MARK LANDED ON A VENDOR''S EMAIL; '; end if;
  perform set_config('request.jwt.claims', vendor_claims, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where property_id = vp; execute 'reset role';
  if n <> 1 then out := out || 'THE VENDOR LOST THEIR ANSWERS (' || n || '); '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- (third review) found never turns given by a capture or an add, whatever is sent: only Tim's own act on that avenue
  r2 := public.agent_lead_person((r->>'id')::uuid, jsonb_build_object('as', 'owner', 'contact_id', vc, 'email', 'found.one@example.com'));   -- default: given
  if not coalesce((r2->>'kept_found')::boolean, false) then out := out || 'ADD SOMEONE DID NOT SAY IT WAS ALREADY FOUND; '; end if;
  r2 := public.agent_contact_method(vc, '{"kind":"email","value":"found.one@example.com","got":"given"}');
  if not coalesce((r2->>'kept_found')::boolean, false) then out := out || 'ADD A WAY DID NOT SAY IT WAS ALREADY FOUND; '; end if;
  x := (select got from public.crm_contact_methods where contact_id = vc and value_norm = 'found.one@example.com');
  out := out || 'found after capture and add as given: ' || x || '; ';
  if x <> 'found' then out := out || 'A FOUND EMAIL TURNED GIVEN WITHOUT TIM CHOOSING IT; '; end if;
  perform set_config('request.jwt.claims', found_claims, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where property_id = vp; execute 'reset role';
  if n <> 0 then out := out || 'THE FOUND EMAIL READ ANSWERS (' || n || '); '; end if;
  perform set_config('request.jwt.claims', agent, true);
  begin perform public.agent_contact_method(vc, jsonb_build_object('given_now', true, 'id', (select id from public.crm_contact_methods where contact_id = vc and value_norm = 'given.one@example.com')));
    out := out || 'AN UNMARKED AVENUE WAS MARKED GIVEN BY THE FOUND-ONLY ACT; '; exception when others then null; end;
  perform public.agent_contact_method(vc, jsonb_build_object('given_now', true, 'id', (select id from public.crm_contact_methods where contact_id = vc and value_norm = 'found.one@example.com')));
  if (select got from public.crm_contact_methods where contact_id = vc and value_norm = 'found.one@example.com') <> 'given' then out := out || 'FOUND DID NOT BECOME GIVEN; '; end if;
  perform set_config('request.jwt.claims', found_claims, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where property_id = vp; execute 'reset role';
  out := out || 'found.one after "given now" reads ' || n || '; ';
  if n < 1 then out := out || 'GIVEN NOW, THE EMAIL STILL READS NOTHING; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- a former owner named on a lead: the link the file ended stays ended
  insert into public.crm_contacts (display_name) values ('Former Owner') returning id into cb;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, source) values (cb, vp, 'owner', false, '2010-01-01', '2020-01-01', 'property_people');
  perform public.agent_lead_person((r->>'id')::uuid, jsonb_build_object('as', 'owner', 'contact_id', cb));
  if (select is_current from public.crm_property_links where contact_id = cb and property_id = vp and role = 'owner') then out := out || 'A FORMER OWNER WAS MADE CURRENT AGAIN; '; end if;
  -- a place that is a file takes no place note from its lead
  begin perform public.agent_lead_note((r->>'id')::uuid, 'x'); out := out || 'A FILE TOOK A NOTE FROM ITS LEAD; '; exception when others then null; end;

  perform set_config('request.jwt.claims', agent, true);
  -- joining two records keeps a found email marked found
  insert into public.crm_contacts (display_name) values ('Doubt One') returning id into ca;
  insert into public.crm_contacts (display_name) values ('Doubt Two') returning id into cb;
  perform public.agent_contact_method(ca, '{"kind":"email","value":"doubt.one@example.com","got":"found","where":"Facebook"}');
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (ca, 'lead', gen_random_uuid(), 'new', 'Check', cb) returning id into lnk;
  perform public.agent_person_link_resolve(lnk, true);
  if (select got from public.crm_contact_methods where contact_id = cb and value_norm = 'doubt.one@example.com') is distinct from 'found'
     or (select found_where from public.crm_contact_methods where contact_id = cb and value_norm = 'doubt.one@example.com') is distinct from 'Facebook' then out := out || 'JOINING LOST THE FOUND MARK; '; end if;

  -- signed records untouched
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig1, sigsha1 from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g1;
  out := out || 'guard ' || left(g1, 8) || '; ';
  if sig1 <> sig0 or sigsha1 <> sigsha or g1 <> g0 then out := out || 'A SIGNED RECORD OR GUARD CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
