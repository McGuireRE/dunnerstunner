-- Rollback test for migration 101 (Contact chips, and "Edit these chips"). Run with onboarding/tests/contact-chips-rollback.js, which puts
-- the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept.
-- Lower case reads as expected; CAPITALS mean something was wrong; the first line counts them. Needs Pipeline views' migration first (on
-- the local stand-in: tests/leads-cards-build.sh, then 099). Written to run as the practice run on LIVE (once Tim says "ready", by the thread)
-- as well as locally: it only reads what is already there and writes invented rows of its own (names Rbsomething, addresses "n Rbchip
-- Street, Rbvale", numbers 021 000 07xx), all undone by the final raise. Nothing is sent. It prints labels only, never a real row.
do $t$
declare out text := ''; good int := 0; bad int := 0; j jsonb; j2 jsonb; r jsonb; r2 jsonb; n int; n2 int; x text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-chip-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  mine text[] := array['agent_tap_extra', 'agent_person_link_resolve', 'agent_people_cards', 'agent_people', 'agent_person_archive', 'lead_doubts_json', 'agent_tap_hide', 'agent_tap_rename', 'agent_met_save', 'agent_met_add',
    'agent_met_tidy', 'agent_met_tidied', 'agent_met_doubts', 'agent_met_about', 'met_no', 'met_name_here', 'person_join_take', 'met_person_join', 'met_carry', 'met_consent', 'met_answer', 'met_lives_end', 'met_file_ended', 'met_owned_at', 'met_ended_at', 'met_known', 'lead_tile_json', 'lead_possible_same'];
  fns_before text; trg_before text; pol_before text; acl_before text; comm_before text; tap_before text; con_before text; link_before text;
  pat uuid; pat2 uuid; jo uuid; own uuid; ll uuid; nb uuid; sam uuid; a1 uuid; a2 uuid; a3 uuid; c1 uuid; c2 uuid; c3 uuid; t1 uuid; t2 uuid; lk uuid; pid uuid; fpid uuid; lid uuid; tl int; pr_n int; ld_n int; today date := (now() at time zone 'Pacific/Auckland')::date;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then raise exception 'STOPPED: the signing guard is not the one expected, so nothing was run'; end if;
  if to_regprocedure('public.agent_met_save(jsonb)') is not null then raise exception 'STOPPED: 101 is already applied here'; end if;
  select md5(string_agg(p.proname || md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
  select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) into acl_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine);
  select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into comm_before from public.crm_communications q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into tap_before from public.tap_list_extras q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into con_before from public.crm_contacts q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into link_before from public.person_links q;

  execute $mig$__MIGRATION__$mig$;

  -- ── applying it changes nothing stored, and no other function, trigger or policy ──
  CHECK((select md5(coalesce(string_agg((to_jsonb(q) - 'client_key' - 'met' - 'met_said' - 'met_tidied_at')::text, '|' order by q.id), '')) from public.crm_communications q) = comm_before, 'no touch changed');
  CHECK((select md5(coalesce(string_agg((to_jsonb(q) - 'hidden')::text, '|' order by q.id), '')) from public.tap_list_extras q) = tap_before and not exists (select 1 from public.tap_list_extras where hidden), 'no chip changed, none hidden');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.crm_contacts q) = con_before, 'no person changed');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.person_links q) = link_before, 'no person link changed');
  CHECK((select md5(string_agg(p.proname || md5(pg_get_functiondef(p.oid)), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine)) = fns_before, 'no other function changed');
  CHECK((select md5(string_agg(tgrelid::regclass::text || tgname || pg_get_triggerdef(oid), ',' order by tgrelid::regclass::text, tgname)) from pg_trigger where not tgisinternal) = trg_before, 'no trigger changed');
  CHECK((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q) = pol_before, 'no policy changed');
  CHECK((select string_agg(p.proname || coalesce(p.proacl::text, ''), ',' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_tap_extra', 'agent_person_link_resolve', 'agent_people_cards', 'person_join_take', 'agent_people', 'agent_person_archive', 'lead_doubts_json', 'lead_tile_json', 'lead_possible_same')) = acl_before, 'those replaced keep their grants');
  CHECK((select bool_and((p.prosecdef or p.proname in ('person_join_take', 'lead_tile_json')) and p.proconfig @> array['search_path=public'] and not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute') = (p.proname like 'agent%')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (mine)), 'every function definer, search path set, closed to anon, helpers closed to all');

  -- ── only Tim ──
  perform set_config('request.jwt.claims', stranger, true);
  REFUSED(perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Rbno"}'), 'Agent only', 'a stranger saving a meeting');
  REFUSED(perform public.agent_met_tidy(), 'Agent only', 'a stranger reading to tidy');
  REFUSED(perform public.agent_met_tidied(gen_random_uuid(), true), 'Agent only', 'a stranger ticking one off');
  REFUSED(perform public.agent_met_add(gen_random_uuid(), '{}'), 'Agent only', 'a stranger adding a name');
  REFUSED(perform public.agent_met_doubts(), 'Agent only', 'a stranger reading the questions');
  REFUSED(perform public.agent_met_about(gen_random_uuid()), 'Agent only', 'a stranger reading about a person');
  REFUSED(perform public.agent_tap_hide('met_how', 'Event', true), 'Agent only', 'a stranger hiding a chip');
  REFUSED(perform public.agent_tap_rename('met_how', 'a', 'b'), 'Agent only', 'a stranger renaming a chip');
  perform set_config('request.jwt.claims', agent, true);

  -- ── 1. editing the chips ──
  r := public.agent_tap_hide('rb_list', 'Rb standard', true);
  CHECK((r->>'hidden')::boolean and r->>'archived_at' is null, 'a standard chip hidden');
  REFUSED(perform public.agent_tap_rename('rb_list', 'Rb standard', 'Rb other'), 'Only a chip of your own', 'renaming a hidden standard chip');
  r := public.agent_tap_hide('rb_list', ' rb  STANDARD ', false);
  CHECK(not (r->>'hidden')::boolean and r->>'archived_at' is not null, 'shown again, and not left as one of his');
  REFUSED(perform public.agent_tap_rename('rb_list', 'Rb standard', 'Rb other'), 'Only a chip of your own', 'renaming a standard chip shown again');
  perform public.agent_tap_hide('rb_list', 'Rb standard', true); r := public.agent_tap_extra('rb_list', 'Rb standard', true);
  CHECK(not (r->>'hidden')::boolean, 'adding a hidden chip shows it');
  perform public.agent_tap_extra('rb_list', 'Rb club', true);
  r := public.agent_tap_rename('rb_list', 'rb club', 'Rb rowing club');
  CHECK(r->>'item' = 'Rb rowing club' and (select archived_at is not null from public.tap_list_extras where list = 'rb_list' and item = 'Rb club') and (select count(*) = 1 from public.tap_list_extras where list = 'rb_list' and item = 'Rb rowing club' and archived_at is null), 'renamed: the old set aside, the new added');
  r := public.agent_tap_rename('rb_list', 'Rb rowing club', 'Rb club');
  CHECK((select archived_at is null from public.tap_list_extras where list = 'rb_list' and item = 'Rb club') and (select count(*) = 3 from public.tap_list_extras where list = 'rb_list'), 'renamed back: brought back, never a second row');
  r := public.agent_tap_rename('rb_list', 'Rb club', 'RB Club');
  CHECK(r->>'item' = 'RB Club' and r->>'archived_at' is null, 'only its capitals changed: the same chip');
  perform public.agent_tap_extra('rb_list', 'Rb second', true); perform public.agent_tap_hide('rb_list', 'Rb standard', true);
  REFUSED(perform public.agent_tap_rename('rb_list', 'RB Club', 'rb second'), 'You already have that chip', 'renaming onto another of his');
  REFUSED(perform public.agent_tap_rename('rb_list', 'RB Club', 'Rb standard'), 'Show again', 'renaming onto a hidden standard chip');
  REFUSED(perform public.agent_tap_rename('rb_list', 'Rb never', 'Rb x'), 'Only a chip of your own', 'renaming a chip that is not there');
  REFUSED(perform public.agent_tap_rename('rb_list', 'RB Club', '  '), 'Add up to 80 characters', 'an empty new name');
  perform public.agent_tap_extra('rb_list', 'Rb second', false);
  CHECK((select archived_at is not null and not hidden from public.tap_list_extras where list = 'rb_list' and item = 'Rb second'), 'removed: set aside, not deleted');
  REFUSED(perform public.agent_tap_hide('met_who', 'Might  sell', true), 'so it stays', 'hiding Might sell');
  REFUSED(perform public.agent_tap_hide('met_who', 'buyer', true), 'so it stays', 'hiding Buyer');
  REFUSED(perform public.agent_tap_hide('Bad List', 'x', true), 'Not a list', 'a list that is not one');

  -- ── 2. what a meeting needs ──
  REFUSED(perform public.agent_met_save('{"who":"Just met","name":"Rbno"}'), 'Tap how you met', 'no how');
  REFUSED(perform public.agent_met_save('{"how":"Door knock","name":"Rbno"}'), 'Tap who they are', 'no who');
  REFUSED(perform public.agent_met_save('{"how":"Door knock","who":"Just met","sit":["Call back"]}'), 'Add a name, a number', 'chips and nothing else');
  REFUSED(perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Rbno","client_key":"no"}'), 'That capture key', 'a bad key');
  REFUSED(perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Rbno","phone":"12"}'), 'Check the phone', 'a phone that is not one');
  REFUSED(perform public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Just met', 'name', 'Rbno', 'at', now() + interval '3 days')), 'in the future', 'a meeting to come');
  REFUSED(perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Rbno","property_id":"00000000-0000-0000-0000-000000000009"}'), 'Property not found', 'a place not there');
  REFUSED(perform public.agent_met_save('[]'), 'Nothing to save', 'not a meeting');

  -- ── 3. a neighbour at a door: a person, never a lead ──
  select count(*) into ld_n from public.leads; select count(*) into tl from public.property_timelines; select count(*) into pr_n from public.properties;
  r := public.agent_met_save(jsonb_build_object('client_key', 'rb-chip-key-1', 'how', 'Door knock', 'who', 'Neighbour', 'sit', jsonb_build_array('Not selling now', 'Happy to get updates', 'not SELLING now'), 'run', jsonb_build_object('kind', 'door', 'name', 'Rbchip Street, Rbvale'),
    'street', 'Rbchip Street, Rbvale', 'address', '14 Rbchip Street, Rbvale', 'owns', true, 'name', 'Rbpat', 'phone', '021 000 0701', 'note', 'Friendly dog', 'at', now() - interval '1 hour'));
  pat := (r->>'contact_id')::uuid; t1 := (r->>'id')::uuid; pid := (r->>'property_id')::uuid;
  CHECK((select count(*) from public.leads) = ld_n and r->>'lead_id' is null, 'no lead made');
  CHECK((select count(*) from public.property_timelines) = tl, 'no timeline started');
  CHECK((select count(*) from public.properties) = pr_n + 1 and (select profile_only from public.properties where id = pid) and not (r->>'file')::boolean, 'one place, a profile only, never a file');
  CHECK((select relationship = 'contact' and temperature = 'dormant' and lead_source = 'met' and display_name = 'Rbpat' and legal_name is null from public.crm_contacts where id = pat), 'a contact, dormant, by the name he typed');
  CHECK((select kind = 'mobile' and got = 'given' and is_primary from public.crm_contact_methods where contact_id = pat), 'the number given');
  CHECK((select role = 'owner' and is_current and source = 'relab_tim' from public.crm_property_links where contact_id = pat) and (r->>'potential_seller')::boolean, 'they own it: an owner link and a potential seller');
  CHECK((select string_agg(k.name, ', ' order by lower(k.name)) from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = pat) = 'Happy to get updates, Neighbour, Not selling now, Potential seller', 'every chip a tag, once');
  CHECK((select how_met = 'door_knocking' and met_on = ((now() - interval '1 hour') at time zone 'Pacific/Auckland')::date and how_met_note = 'Rbchip Street, Rbvale' from public.crm_contacts where id = pat), 'how they met, the day and the run');
  CHECK((select marketing_consent = 'opted_in' and consent_source = 'Said yes in person' and consent_at is not null from public.crm_contacts where id = pat) and r->>'consent' = 'yes', 'their yes to updates, dated');
  CHECK((select count(*) from public.crm_contact_changes where contact_id = pat and what in ('how_met', 'consent', 'owns_add')) = 3, 'each kept as a change');
  CHECK((select channel = 'door_knock' and direction = 'out' and client_key = 'rb-chip-key-1' and source = 'met' and summary = 'Rbchip Street, Rbvale · Friendly dog' and met = jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'sit', jsonb_build_array('Not selling now', 'Happy to get updates'), 'run', 'Rbchip Street, Rbvale', 'run_kind', 'door', 'street', 'Rbchip Street, Rbvale', 'owns', true) from public.crm_communications where id = t1), 'one touch with the chips as tapped');
  CHECK((select count(*) = 1 and bool_and(contact_id = pat and property_id = pid and lead_id is null) from public.crm_communication_links where communication_id = t1), 'the touch on the person and the place');
  CHECK((select last_contacted_at is not null from public.crm_contacts where id = pat), 'last in touch moved');
  CHECK(exists (select 1 from jsonb_array_elements(public.agent_people()) q where q->>'id' = pat::text), 'on people');
  CHECK((select count(*) = 1 from jsonb_array_elements(public.agent_person_get(pat)->'touches')), 'on their own page');
  -- the same meeting sent again
  j := public.agent_met_save(jsonb_build_object('client_key', 'rb-chip-key-1', 'how', 'Event', 'who', 'Buyer', 'name', 'Rbsomeone else'));
  CHECK((j->>'already_saved')::boolean and j->>'id' = t1::text and j->>'contact_id' = pat::text and (select count(*) from public.crm_communications where client_key = 'rb-chip-key-1') = 1 and not exists (select 1 from public.crm_contacts where display_name = 'Rbsomeone else'), 'sent twice, saved once');

  -- ── 4. the address matching is quick capture's ──
  REFUSED(perform public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rbno","address":"14 Rbchip St, Rbvale"}'), 'That address looks like one on record as "14 Rbchip Street, Rbvale". Choose it, or say it is a different property', 'an address written another way');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rbjo', 'property_id', pid)); jo := (r->>'contact_id')::uuid;
  CHECK(r->>'property_id' = pid::text and (select role = 'occupier' and is_current and source = 'met' from public.crm_property_links where contact_id = jo), 'same place chosen: they live there, not owners');
  CHECK(not exists (select 1 from jsonb_array_elements(public.agent_person_get(jo)->'owns')) and public.agent_met_about(jo)->'lives'->0->>'address' = '14 Rbchip Street, Rbvale', 'living there never reads as owning');
  CHECK((select count(*) from public.properties) = pr_n + 1, 'one record of the place');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rbdiff","address":"14 Rbchip St, Rbvale","different":true}');
  CHECK((select count(*) from public.properties) = pr_n + 2, 'a different property when he says so');
  -- the same name at the same address is the same person, and nothing about them is changed but what is new
  r := public.agent_met_save(jsonb_build_object('how', 'Phone call', 'who', 'Just met', 'name', 'rbpat', 'phone', '+64 21 000 0701', 'address', '14 Rbchip Street, Rbvale'));
  CHECK(r->>'contact_id' = pat::text and not (r->>'new_person')::boolean and r->>'onto' = 'Rbpat' and (select count(*) = 1 from public.crm_contact_methods where contact_id = pat), 'met again at the same address with their own number: the same person');
  CHECK((select how_met = 'door_knocking' from public.crm_contacts where id = pat) and (select channel = 'call' from public.crm_communications where id = (r->>'id')::uuid), 'how they met stays the first');
  CHECK((select is_current from public.crm_property_links where contact_id = pat and role = 'owner') and not exists (select 1 from public.crm_property_links where contact_id = pat and role = 'occupier'), 'still the owner, not turned into someone living there');

  -- ── 5. a suburb only, a buyer, an event ──
  select count(*) into pr_n from public.properties;
  r := public.agent_met_save('{"how":"Event","who":"Buyer","sit":["Watching the market"],"run":{"kind":"event","name":"Rb School Fair"},"address":"Rbvale, a do-up","name":"Rbsam","phone":"021 000 0703"}');
  c1 := (r->>'contact_id')::uuid; sam := c1;
  CHECK((select count(*) from public.properties) = pr_n and r->>'property_id' is null and r->'met'->>'place' = 'Rbvale, a do-up', 'a suburb is kept as a place, never a property');
  CHECK((select count(*) from public.leads) = ld_n and (select relationship = 'contact' from public.crm_contacts where id = c1), 'a buyer is a person, never a lead');
  CHECK((select channel = 'event' and summary = 'Rb School Fair' from public.crm_communications where id = (r->>'id')::uuid) and (select how_met = 'event' and how_met_note = 'Rb School Fair' from public.crm_contacts where id = c1), 'an event touch, with its name');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rbtam","place":"Rbvale","owns":true}');
  CHECK((r->>'potential_seller')::boolean and r->>'property_id' is null and (select count(*) from public.properties) = pr_n, 'owns a home known only by suburb: a potential seller, no property made');
  -- his own chips
  r := public.agent_met_save(jsonb_build_object('how', 'Rb rowing club', 'who', 'Rb crew', 'sit', jsonb_build_array(repeat('long ', 10) || 'chip'), 'name', 'Rbrow'));
  CHECK((select how_met = 'other' and how_met_note = 'Rb rowing club' and relationship = 'contact' from public.crm_contacts where id = (r->>'contact_id')::uuid) and (select channel = 'other' and summary = 'Rb rowing club' from public.crm_communications where id = (r->>'id')::uuid), 'his own chips: other, with his words, and just met');
  r := public.agent_met_save('{"how":"Someone told me","who":"Just met","note":"Rb owner at the corner shop"}');
  CHECK((select last_contacted_at is null and how_met = 'referral' and how_met_note = 'Someone told me' from public.crm_contacts where id = (r->>'contact_id')::uuid) and (select direction = 'internal' from public.crm_communications where id = (r->>'id')::uuid), 'someone told me is not a talk with them');

  -- ── 6. might sell: a lead, by quick capture's function ──
  r := public.agent_met_save('{"client_key":"rb-chip-key-2","how":"Door knock","who":"Might sell","sit":["In a year or two","Downsizing"],"run":{"kind":"door","name":"Rbchip Street, Rbvale"},"address":"22 Rbchip Street, Rbvale","owns":true}');
  lid := (r->>'lead_id')::uuid; c2 := (r->>'contact_id')::uuid; t2 := (r->>'id')::uuid;
  CHECK((select kind = 'seller' and status = 'open' and contact_id = c2 and came_from = 'Door knock, Rbchip Street, Rbvale' and client_key = 'rb-chip-key-2' from public.leads where id = lid) and (select count(*) from public.leads) = ld_n + 1, 'a seller lead, saying where it came from');
  CHECK((select relationship = 'lead' and display_name = '' and how_met = 'door_knocking' and how_met_note = 'Rbchip Street, Rbvale' from public.crm_contacts where id = c2) and exists (select 1 from public.lead_people where lead_id = lid and contact_id = c2 and connect_first), 'a person on it even with no name');
  CHECK((select count(*) from public.crm_contact_tags where contact_id = c2) = 3 and (select lead_id = lid and contact_id = c2 and property_id is not null from public.crm_communication_links where communication_id = t2), 'its chips as tags, its touch on the lead');
  CHECK(exists (select 1 from jsonb_array_elements(public.agent_lead_get(lid)->'touches') q where q->>'id' = t2::text), 'the touch shows on the lead');
  j := public.agent_met_save('{"client_key":"rb-chip-key-2","how":"Door knock","who":"Might sell","address":"22 Rbchip Street, Rbvale"}');
  CHECK((j->>'already_saved')::boolean and j->>'lead_id' = lid::text and (select count(*) from public.leads) = ld_n + 1, 'the lead sent twice, saved once');
  REFUSED(perform public.agent_met_save('{"how":"Door knock","who":"Might sell","address":"22 Rbchip St, Rbvale"}'), 'That address looks like one on record as', 'might sell at an address written another way');
  CHECK((select temperature = 'dormant' from public.crm_contacts where id = c2), 'temperature left to him');

  -- ── 7. a possible match waits; both answers work ──
  r := public.agent_met_save('{"client_key":"rb-chip-key-3","how":"Event","who":"Just met","sit":["Call back"],"name":"Rbpat","phone":"0210000701","address":"3 Rbchip Lane, Rbvale","note":"Rb met twice"}');
  pat2 := (r->>'contact_id')::uuid;
  CHECK(pat2 <> pat and r->>'doubt' like 'Same name and the same number%' and r->>'doubt_contact' = pat::text, 'the same name and number elsewhere: a new person, and a question');
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  CHECK((select q->>'link_id' = lk::text and q->>'other_id' = pat::text and q->>'place' = '3 Rbchip Lane, Rbvale' from jsonb_array_elements(public.agent_met_doubts()) q where q->>'link_id' = lk::text), 'the question shows on home');
  CHECK(jsonb_array_length(public.agent_met_about(pat)->'doubts') = 1 and jsonb_array_length(public.agent_met_about(pat2)->'doubts') = 1, 'and on both people');
  update public.crm_contacts set how_met = null, met_on = null, how_met_note = null, marketing_consent = 'unknown', consent_source = null, consent_at = null where id = pat;
  update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'Said yes in person', consent_at = now() where id = pat2;
  perform public.agent_person_link_resolve(lk, true);
  CHECK((select archived_at is not null and custom->>'joined_to' = pat::text from public.crm_contacts where id = pat2) and (select doubt is null and contact_id = pat from public.person_links where id = lk), 'same person: joined, the new record archived');
  CHECK((select contact_id = pat from public.crm_communication_links where communication_id = (r->>'id')::uuid) and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = pat and k.name = 'Call back'), 'its touch and tags came across');
  CHECK(exists (select 1 from public.crm_property_links z join public.properties p on p.id = z.property_id where z.contact_id = pat and z.role = 'occupier' and z.is_current and p.address = '3 Rbchip Lane, Rbvale') and not exists (select 1 from public.crm_property_links where contact_id = pat2 and is_current), 'where they live came across');
  CHECK((select how_met = 'event' and marketing_consent = 'opted_in' from public.crm_contacts where id = pat), 'how they met and their yes came across, where there was none');
  CHECK(public.agent_met_save('{"client_key":"rb-chip-key-3","how":"Event","who":"Just met"}')->>'contact_id' = pat::text, 'sent again after joining: the kept person');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rbpat","phone":"0210000701"}'); c3 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve(lk, false);
  CHECK((select archived_at is null from public.crm_contacts where id = c3) and (select doubt is null and matched_by = 'tim' from public.person_links where id = lk) and not exists (select 1 from jsonb_array_elements(public.agent_met_doubts()) q where q->>'link_id' = lk::text), 'someone else: both kept, the question gone');

  -- met again before he answers: every meeting on the new record goes with it, and no second record of them is left behind
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rbtwo","phone":"021 000 0705"}'); c1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rbtwo","phone":"021 000 0705","address":"5 Rbchip Lane, Rbvale"}'); pat2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_met_save('{"how":"Phone call","who":"Neighbour","name":"Rbtwo","address":"5 Rbchip Lane, Rbvale"}');
  perform public.agent_person_link_resolve(lk, true);
  CHECK((select count(*) = 3 from public.crm_communication_links where contact_id = c1) and (select archived_at is not null from public.crm_contacts where id = pat2) and not exists (select 1 from public.person_links where contact_id = pat2), 'met again before answering: all of it joined');

  -- a lead's own "Same person" works as before, and takes how they met and the chips with it
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","sit":["Downsizing"],"name":"Rbtwo","phone":"021 000 0705","address":"6 Rbchip Lane, Rbvale"}'); pat2 := (r->>'contact_id')::uuid;
  CHECK(r->>'doubt_contact' = c1::text and not exists (select 1 from public.person_links where source = 'met' and source_id = (r->>'id')::uuid), 'might sell: the question waits on the lead, as today');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; perform public.agent_person_link_resolve(lk, true);
  CHECK((select archived_at is not null from public.crm_contacts where id = pat2) and (select contact_id = c1 from public.leads where id = (r->>'lead_id')::uuid) and (select contact_id = c1 from public.crm_communication_links where communication_id = (r->>'id')::uuid) and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = c1 and k.name = 'Downsizing'), 'its lead, touch and chips joined');

  -- ── 8. an earlier no is never overwritten ──
  perform public.lead_method(jo, 'phone', '021 000 0704', null, 'given', null, null); perform public.agent_contact_save(jo, '{"consent":{"state":"opted_out","how":"Rb asked to stop"}}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'sit', jsonb_build_array('Happy to get updates'), 'name', 'Rbjo', 'property_id', pid, 'phone', '021 000 0704'));
  CHECK(r->>'contact_id' = jo::text and r->>'consent' = 'kept_out' and (select marketing_consent = 'opted_out' from public.crm_contacts where id = jo), 'their own no stands, and the answer says so');
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rbother","phone":"021 000 0704"}');
  CHECK(r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = (r->>'contact_id')::uuid), 'and on the same number under another name');
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; perform public.agent_person_link_resolve(lk, true);
  CHECK((select marketing_consent = 'opted_out' from public.crm_contacts where id = jo), 'joining keeps the no');

  -- ── 9. to tidy ──
  j := public.agent_met_tidy();
  CHECK((select (q->>'needs_name')::boolean and not (q->>'needs_sit')::boolean and q->>'lead_id' = lid::text and q->>'who' = 'Might sell' and q->>'place' = '22 Rbchip Street, Rbvale' from jsonb_array_elements(j) q where q->>'contact_id' = c2::text), 'no name: to tidy, on leads');
  CHECK((select not (q->>'needs_name')::boolean and (q->>'needs_sit')::boolean from jsonb_array_elements(j) q where q->>'contact_id' = c3::text), 'nothing on where things stand: to tidy');
  CHECK(not exists (select 1 from jsonb_array_elements(j) q where q->>'contact_id' in (sam::text, pat2::text)), 'no gap, or joined: not to tidy');
  r := public.agent_met_add(t2, '{"name":"  Rbviv  ","sit":["Happy to get updates"]}');
  CHECK((select display_name = 'Rbviv' and marketing_consent = 'opted_in' from public.crm_contacts where id = c2) and r->>'consent' = 'yes' and not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = c2::text), 'a name and a chip added: tidied');
  CHECK((select met->'sit' = '["In a year or two", "Downsizing"]'::jsonb from public.crm_communications where id = t2), 'what was tapped at the door stays as it was');
  select m.id into t1 from public.crm_communications m join public.crm_communication_links y on y.communication_id = m.id where y.contact_id = c3;
  perform public.agent_met_tidied(t1, true);
  CHECK(not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = c3::text), 'done: off the list');
  perform public.agent_met_tidied(t1, false);
  CHECK(exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = c3::text), 'and back');
  update public.crm_communications set occurred_at = now() - interval '31 days' where id = t1;
  CHECK(not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = c3::text), 'after 30 days it rests');
  REFUSED(perform public.agent_met_tidied(gen_random_uuid(), true), 'Not found', 'ticking one that is not there');
  REFUSED(perform public.agent_met_add(t2, '{"name":" "}'), 'Nothing to save', 'adding nothing');
  -- a name added at the desk may be someone he already had
  r := public.agent_met_save('{"how":"Door knock","who":"Just met","phone":"021 000 0709"}'); r := public.agent_met_add((r->>'id')::uuid, '{"name":"Rbsam"}');
  CHECK(r->>'doubt' like 'Same name as Rbsam%' and r->>'doubt_contact' = sam::text, 'a name added later is asked about too');

  -- ── 10. making them a lead, archiving, and a file ──
  j := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'contact_id', sam, 'place', 'Rbvale'));
  CHECK((select relationship = 'contact' from public.crm_contacts where id = sam) and (select contact_id = sam from public.leads where id = (j->>'id')::uuid), 'one tap makes them a lead later, and they stay a contact');
  perform public.agent_person_archive(c3);
  CHECK((select archived_at is not null from public.crm_contacts where id = c3), 'someone met can be archived');
  insert into public.properties (address) values ('9 Rbchip Street, Rbvale') returning id into fpid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rbten', 'property_id', fpid)); c3 := (r->>'contact_id')::uuid;
  CHECK((r->>'file')::boolean and (select not profile_only from public.properties where id = fpid) and not exists (select 1 from public.property_people where property_id = fpid), 'met at a property file: the file is left as it is');
  perform public.agent_person_archive(c3);
  CHECK((select archived_at is not null from public.crm_contacts where id = c3), 'living at a file''s address doesn''t stop archiving');

  -- ══ review 1 (25 December 2026): first names only, as he types them at a door ══
  -- ── R1. saved with no name: People knows them by their address, their number or how they met ──
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","sit":["Call back"],"address":"30 Rbchip Street, Rbvale","phone":"021 000 0730"}'); a1 := (r->>'contact_id')::uuid;
  select q into j from jsonb_array_elements(public.agent_people()) q where q->>'id' = a1::text;
  CHECK(j->>'name' = '' and j->>'place' = '30 Rbchip Street, Rbvale' and j->>'number' = '021 000 0730' and j->>'how' = 'door_knocking' and j->>'met_on' = today::text, 'r1 no name: on people with the address, the number and how they met');
  r := public.agent_met_save('{"how":"Event","who":"Just met","note":"Rb red hat"}');
  select q into j from jsonb_array_elements(public.agent_people()) q where q->>'id' = r->>'contact_id';
  CHECK(j ? 'place' and j->>'place' is null and j->>'number' is null and j->>'how' = 'event', 'r1 no name, address or number: how they met');
  r := public.agent_met_save('{"how":"Event","who":"Just met","place":"Rbvale"}');
  CHECK((select q->>'place' = 'Rbvale' from jsonb_array_elements(public.agent_people()) q where q->>'id' = r->>'contact_id'), 'r1 only a suburb: the suburb');
  CHECK((select not (q ? 'place') and not (q ? 'number') from jsonb_array_elements(public.agent_people()) q where q->>'id' = pat::text), 'r1 anyone with a name is listed as before');

  -- ── R2. a first name already at that address, with a number that is not theirs ──
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvsam","phone":"021 000 0731","address":"31 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  CHECK((r->>'new_person')::boolean and r->>'onto' is null, 'r2 the first rvsam is new');
  r := public.agent_met_save('{"client_key":"rb-r2-key-0001","how":"Door knock","who":"Buyer","name":"Rvsam","phone":"027 000 0732","address":"31 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  CHECK(a2 <> a1 and (r->>'new_person')::boolean and r->>'doubt_contact' = a1::text and r->>'doubt' like 'Same name at the same address as Rvsam%this number is not one of theirs%', 'r2 another number: a new person, and a question');
  CHECK((select count(*) = 1 and min(value) = '021 000 0731' from public.crm_contact_methods where contact_id = a1) and exists (select 1 from jsonb_array_elements(public.agent_met_doubts()) q where q->>'contact_id' = a2::text and q->>'other_id' = a1::text), 'r2 the record he had is untouched, and home asks');
  r := public.agent_met_save('{"client_key":"rb-r2-key-0002","how":"Phone call","who":"Neighbour","name":"rvsam","phone":"+64 27 000 0732","address":"31 Rbchip Street, Rbvale"}');
  CHECK(r->>'contact_id' = a2::text and not (r->>'new_person')::boolean and r->>'onto' = 'Rvsam', 'r2 the number says which of the two, and the answer names the record');
  r := public.agent_met_save('{"client_key":"rb-r2-key-0002"}');
  CHECK((r->>'already_saved')::boolean and r->>'onto' = 'Rvsam' and not (r->>'new_person')::boolean, 'r2 sent again: the same things said');
  -- one who had no number at all: his typed number is not one of theirs either
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvlou","address":"32 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvlou","address":"32 Rbchip Street, Rbvale"}');
  CHECK(r->>'contact_id' = a1::text and r->>'onto' = 'Rvlou', 'r2 no number typed: the same person, by name');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvlou","phone":"021 000 0733","address":"32 Rbchip Street, Rbvale"}');
  CHECK(r->>'contact_id' <> a1::text and r->>'doubt_contact' = a1::text, 'r2 they had no number: asked, not joined');
  -- the same for Might sell, by agent_met_save's own rule; quick capture itself stays as it is
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rvsam","phone":"022 000 0734","address":"31 Rbchip Street, Rbvale"}'); a3 := (r->>'contact_id')::uuid;
  CHECK(a3 not in (a1, a2) and (r->>'new_person')::boolean and r->>'doubt' like 'Same name at the same address as Rvsam%' and (select contact_id = a3 and doubt is not null and role = 'owner' from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid)
    and (select display_name = 'Rvsam' and relationship = 'lead' from public.crm_contacts where id = a3) and (select count(*) = 1 and min(value) = '022 000 0734' from public.crm_contact_methods where contact_id = a3), 'r2 might sell: a new person on the lead, with the question on the lead');
  r := public.agent_met_save('{"how":"Phone call","who":"Might sell","name":"Rvsam","phone":"027 000 0732","address":"31 Rbchip Street, Rbvale"}');
  CHECK(r->>'contact_id' = a2::text and r->>'onto' = 'Rvsam' and (select contact_id = a2 from public.leads where id = (r->>'lead_id')::uuid), 'r2 might sell with their own number: on their record');
  j := public.agent_lead_create('{"kind":"seller","address":"32 Rbchip Street, Rbvale","name":"Rvlou","phone":"021 000 0735"}');
  CHECK(j->'person'->>'matched_by' = 'name', 'r2 quick capture joins by name as it always has');

  -- ── R3. same person: all of them, or nothing ──
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvlead","phone":"021 000 0736"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvlead","phone":"021 000 0736"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  j := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'contact_id', a2, 'place', 'Rbvale one')); j2 := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'contact_id', a2, 'place', 'Rbvale two'));
  perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}'); perform public.agent_contact_save(a2, '{"consent":{"state":"opted_out","how":"Rb asked to stop"},"notes":"Rb said once"}');
  perform public.agent_person_link_resolve(lk, true);
  CHECK((select archived_at is not null and custom->>'joined_to' = a1::text from public.crm_contacts where id = a2) and not exists (select 1 from public.person_links where contact_id = a2) and not exists (select 1 from public.lead_people where contact_id = a2), 'r3 joined after two leads were started: one person');
  CHECK((select count(*) = 2 from public.leads where id in ((j->>'id')::uuid, (j2->>'id')::uuid) and contact_id = a1) and (select count(*) = 2 from public.lead_people where contact_id = a1), 'r3 both leads went across');
  CHECK((select marketing_consent = 'opted_out' and (length(notes) - length(replace(notes, 'Rb said once', ''))) = length('Rb said once') from public.crm_contacts where id = a1), 'r3 their no went across, over a yes, and their notes once');
  -- another meeting's question about somebody else, and a way to reach them ticked opted out, and do not contact
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvkit","phone":"021 000 0737"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvnel","phone":"021 000 0738"}'); a3 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvkit","phone":"021 000 0737","address":"33 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvkit","address":"33 Rbchip Street, Rbvale"}');
  update public.person_links set doubt = 'Rb same number', doubt_contact_id = a3 where source = 'met' and source_id = (r->>'id')::uuid;
  update public.crm_contact_methods set opted_out_at = now() where contact_id = a2; update public.crm_contacts set status = 'do_not_contact' where id = a2;
  perform public.agent_person_link_resolve(lk, true);
  CHECK((select archived_at is not null from public.crm_contacts where id = a2) and (select contact_id = a1 and doubt_contact_id = a3 and doubt is not null from public.person_links where source = 'met' and source_id = (r->>'id')::uuid), 'r3 a question about somebody else goes with them, and still waits');
  CHECK((select status = 'do_not_contact' from public.crm_contacts where id = a1) and (select count(*) = 1 and bool_and(opted_out_at is not null) from public.crm_contact_methods where contact_id = a1), 'r3 a number opted out and do not contact go across');
  -- something that has to stay on the newer record: nothing changes, and it says why
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvfil","phone":"021 000 0739"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvfil","phone":"021 000 0739"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  j := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'contact_id', a2, 'place', 'Rbvale three'));
  insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by) values (a2, 'property_people', gen_random_uuid(), fpid, 'owner', 'new');
  REFUSED(perform public.agent_person_link_resolve(lk, true), 'on a property file, so the two can''t be joined', 'r3 the newer record on a property file');
  CHECK((select doubt is not null and contact_id = a2 and doubt_contact_id = a1 from public.person_links where id = lk) and (select contact_id = a2 from public.leads where id = (j->>'id')::uuid) and (select archived_at is null from public.crm_contacts where id = a2)
    and (select count(*) = 1 from public.crm_contact_methods where contact_id = a1), 'r3 nothing moved, and the question stays');
  -- a Might sell's own question, with a second meeting on the new record: finished too
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvmia","phone":"021 000 0740"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rvmia","phone":"021 000 0740","address":"34 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  perform public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvmia","address":"34 Rbchip Street, Rbvale"}');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; perform public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select archived_at is not null from public.crm_contacts where id = a2) and (select contact_id = a1 from public.leads where id = (r->>'lead_id')::uuid) and (select count(*) = 3 from public.crm_communication_links where contact_id = a1), 'r3 a might sell question with another meeting: one person');
  -- quick capture's own question, with no meeting anywhere: exactly as today (their other lead stays, and so does its yes or no)
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvold","phone":"021 000 0741"}'); a1 := (j->'person'->>'contact_id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvold","phone":"021 000 0741"}'); a2 := (j->'person'->>'contact_id')::uuid;
  perform public.agent_contact_save(a2, '{"how_met":{"how":"letter"},"consent":{"state":"opted_in","how":"Rb"}}');
  j2 := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'contact_id', a2, 'place', 'Rbvale'));
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = (j->>'id')::uuid), true);
  CHECK((select archived_at is null from public.crm_contacts where id = a2) and (select contact_id = a2 from public.leads where id = (j2->>'id')::uuid), 'r3 quick capture''s own question: as today');
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvone","phone":"021 000 0742"}'); a1 := (j->'person'->>'contact_id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvone","phone":"021 000 0742"}'); a2 := (j->'person'->>'contact_id')::uuid;
  perform public.agent_contact_save(a2, '{"how_met":{"how":"letter"},"consent":{"state":"opted_in","how":"Rb"}}');
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = (j->>'id')::uuid), true);
  CHECK((select archived_at is not null from public.crm_contacts where id = a2) and (select how_met is null and marketing_consent = 'unknown' from public.crm_contacts where id = a1), 'r3 and nothing more is carried across there than today');

  insert into public.crm_contacts (kind, display_name, lead_source, notes) values ('person', 'Rvnul', 'lead', 'Rb nul') returning id into a1; insert into public.crm_contacts (kind, display_name, lead_source) values ('person', 'Rvnul', 'lead') returning id into a2;
  perform public.lead_person_join(null, a1, a2);
  CHECK((select notes is null from public.crm_contacts where id = a2) and (select not (custom ? 'joined_to') from public.crm_contacts where id = a1), 'r3 a join with no lead does nothing for anyone but a meeting, as today');

  -- ── R4. someone archived is not asked about, and nothing is joined onto them ──
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvarc","phone":"021 000 0743"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"client_key":"rb-r4-key-0001","how":"Event","who":"Just met","name":"Rvarc","phone":"021 000 0743"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; perform public.agent_person_archive(a1);
  CHECK(jsonb_array_length(public.agent_met_doubts(a2)) = 0 and jsonb_array_length(public.agent_met_about(a2)->'doubts') = 0 and not exists (select 1 from jsonb_array_elements(public.agent_met_doubts()) q where q->>'link_id' = lk::text)
    and public.agent_met_save('{"client_key":"rb-r4-key-0001"}')->>'doubt' is null, 'r4 the other one archived: not asked');
  REFUSED(perform public.agent_person_link_resolve(lk, true), 'is archived, so the two can''t be joined', 'r4 joining onto an archived record');
  CHECK((select archived_at is null from public.crm_contacts where id = a2) and (select doubt is not null and contact_id = a2 from public.person_links where id = lk), 'r4 and nothing changed');
  perform public.agent_person_restore(a1);
  CHECK(jsonb_array_length(public.agent_met_doubts(a2)) = 1, 'r4 brought back: asked again');
  perform public.agent_person_archive(a2);
  CHECK(jsonb_array_length(public.agent_met_doubts(a1)) = 0, 'r4 the newer one archived: not asked');
  REFUSED(perform public.agent_person_link_resolve(lk, true), 'is archived, so the two can''t be joined', 'r4 joining an archived newer record');
  perform public.agent_person_restore(a2); perform public.agent_person_link_resolve(lk, true);
  CHECK((select archived_at is not null from public.crm_contacts where id = a2) and (select archived_at is null from public.crm_contacts where id = a1), 'r4 both back: joined');
  -- a might sell question lives on its lead: not asked there either; quick capture's own is listed as always
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvarl","phone":"021 000 0754"}'); a1 := (r->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Might sell","name":"Rvarl","phone":"021 000 0754"}'); a2 := (r->>'contact_id')::uuid; lid := (r->>'lead_id')::uuid;
  CHECK(r->>'doubt' is not null and jsonb_array_length(public.agent_lead_get(lid)->'doubts') = 1, 'r4 a might sell question is asked on its lead');
  perform public.agent_person_archive(a1);
  CHECK(jsonb_array_length(public.agent_lead_get(lid)->'doubts') = 0, 'r4 the other one archived: its lead doesn''t ask');
  select id into lk from public.person_links where source = 'lead' and source_id = lid;
  REFUSED(perform public.agent_person_link_resolve(lk, true), 'is archived, so the two can''t be joined', 'r4 a might sell join onto an archived record');
  perform public.agent_person_restore(a1);
  CHECK(jsonb_array_length(public.agent_lead_get(lid)->'doubts') = 1, 'r4 brought back: its lead asks again');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvarq","phone":"021 000 0755"}'); a1 := (r->>'contact_id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvarq","phone":"021 000 0755"}'); perform public.agent_person_archive(a1);
  CHECK(jsonb_array_length(public.agent_lead_get((j->>'id')::uuid)->'doubts') = 1, 'r4 quick capture''s own question is listed as today');
  -- the one asked about is itself joined to a third (quick capture's own question): the meeting asks about the one kept
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvtri","phone":"021 000 0744"}'); a1 := (j->'person'->>'contact_id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rvtri","phone":"021 000 0744"}'); a2 := (j->'person'->>'contact_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvtri","phone":"021 000 0744"}'); a3 := (r->>'contact_id')::uuid; update public.person_links set doubt_contact_id = a2 where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve((select id from public.person_links where source = 'lead' and source_id = (j->>'id')::uuid), true);
  CHECK((select q->>'other_id' = a1::text from jsonb_array_elements(public.agent_met_doubts(a3)) q), 'r4 the one asked about was joined: it asks about the one kept');

  -- ── R5. a yes is never recorded over a no ──
  -- marked do not contact, the same number under another name
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, status) values ('person', 'Rvdnc', 'lead', 'unknown', 'do_not_contact') returning id into a1;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'mobile', '021 000 0745', true, 'lead', 'given');
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvann","phone":"021 000 0745"}');
  CHECK(r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = (r->>'contact_id')::uuid), 'r5 do not contact on the same number');
  -- themselves: a way to reach them ticked opted out
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvout","address":"35 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'email', 'rvout@example.test', true, 'lead', 'given') returning id into lk; perform public.contact_method_optout(a1, lk, true);
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","sit":["Happy to get updates"],"name":"Rvout","address":"35 Rbchip Street, Rbvale"}');
  CHECK(r->>'contact_id' = a1::text and r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = a1), 'r5 their own email ticked opted out');
  update public.crm_contact_methods set opted_out_at = null where id = lk; update public.crm_contacts set status = 'do_not_contact' where id = a1;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","sit":["Happy to get updates"],"name":"Rvout","address":"35 Rbchip Street, Rbvale"}');
  CHECK(r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = a1), 'r5 marked do not contact themselves');
  -- two others with that first name: the second one said no, by each of the three ways
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, created_at) values ('person', 'Rvtwin', 'lead', 'unknown', now() - interval '2 days'); insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, created_at) values ('person', 'Rvtwin', 'lead', 'opted_out', now() - interval '1 day') returning id into a2;
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvtwin"}');
  CHECK(r->>'doubt_contact' is distinct from a2::text and r->>'consent' = 'kept_out' and (select marketing_consent = 'unknown' from public.crm_contacts where id = (r->>'contact_id')::uuid), 'r5 the second of two with that name said no');
  update public.crm_contacts set marketing_consent = 'unknown', status = 'do_not_contact' where id = a2;
  CHECK(public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvtwin"}')->>'consent' = 'kept_out', 'r5 the second is do not contact');
  update public.crm_contacts set status = 'active' where id = a2; insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, opted_out_at) values (a2, 'email', 'rvtwin@example.test', true, 'lead', 'given', now());
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvtwin"}');
  CHECK(r->>'consent' = 'kept_out', 'r5 the second has an email opted out');
  update public.crm_contact_methods set opted_out_at = null where contact_id = a2;
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvtwin"}');
  CHECK(r->>'consent' = 'yes' and (select marketing_consent = 'opted_in' from public.crm_contacts where id = (r->>'contact_id')::uuid), 'r5 nobody said no: the yes is recorded');
  -- the same number on a record he archived: their no still counts; and the same rule at his desk
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvold2","phone":"021 000 0746"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_out","how":"Rb"}}'); perform public.agent_person_archive(a1);
  r := public.agent_met_save('{"how":"Event","who":"Just met","sit":["Happy to get updates"],"name":"Rvnew2","phone":"021 000 0746"}');
  CHECK(r->>'consent' = 'kept_out', 'r5 a no on an archived record with that number');
  update public.crm_contacts set marketing_consent = 'opted_out' where id = a2;
  r := public.agent_met_save('{"how":"Door knock","who":"Just met","phone":"021 000 0747"}'); r := public.agent_met_add((r->>'id')::uuid, '{"name":"Rvtwin","sit":["Happy to get updates"]}');
  CHECK(r->>'consent' = 'kept_out', 'r5 to tidy keeps the same rule');

  -- ── R6. done clears every meeting of that person ──
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rvdon', 'address', '36 Rbchip Street, Rbvale', 'at', now() - interval '3 days')); a1 := (r->>'contact_id')::uuid; t1 := (r->>'id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvdon","address":"36 Rbchip Street, Rbvale"}'); t2 := (r->>'id')::uuid;
  perform public.agent_met_tidied((select (q->>'id')::uuid from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = a1::text), true);
  CHECK(r->>'contact_id' = a1::text and not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = a1::text) and (select count(*) = 2 from public.crm_communications where id in (t1, t2) and met_tidied_at is not null), 'r6 one done clears both meetings');
  perform public.agent_met_tidied(t2, false);
  CHECK((select count(*) = 2 from public.crm_communications where id in (t1, t2) and met_tidied_at is null), 'r6 undone: both back');

  -- ══ part 2 (25 December 2026) ══
  -- ── P1. met living at a home, and later "They own it" there: the owner, and no longer "lives there" ──
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwown","address":"40 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  CHECK((select role = 'occupier' and is_current from public.crm_property_links where contact_id = a1) and jsonb_array_length(public.agent_met_about(a1)->'lives') = 1, 'p1 met living there');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwown","address":"40 Rbchip Street, Rbvale","owns":true}');
  CHECK(r->>'contact_id' = a1::text and (select is_current and source = 'relab_tim' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select not is_current and ended_on = today and source = 'met' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'occupier'), 'p1 they own it: the owner link made, the lives there link ended and kept');
  CHECK(jsonb_array_length(public.agent_met_about(a1)->'lives') = 0 and (select count(*) = 1 from jsonb_array_elements(public.agent_person_get(a1)->'owns') q where (q->>'is_current')::boolean), 'p1 their page says owns, not lives');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwown","address":"40 Rbchip Street, Rbvale"}');
  CHECK((select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'occupier') and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner'), 'p1 met again without the tick: still the owner only');
  -- another home of theirs, and somebody else living at this one, are left as they are
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwlodger","address":"40 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwown', 'property_id', pid, 'owns', true));
  CHECK(jsonb_array_length(public.agent_met_about(a2)->'lives') = 1, 'p1 somebody else living there still lives there');
  -- the same when they might sell it (the lead makes them the owner), and when he types on their page that they own it
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwsell","address":"41 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rwsell","address":"41 Rbchip Street, Rbvale"}');
  CHECK(r->>'contact_id' = a1::text and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'occupier'), 'p1 might sell where they were living: the owner only');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwpage","address":"42 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"42 Rbchip Street, Rbvale","current":true}');
  CHECK(jsonb_array_length(public.agent_met_about(a1)->'lives') = 0, 'p1 marked the owner on their page: not listed as living there');
  -- and when two records are joined, one living there and one owning it
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwjoin","phone":"021 000 0760","address":"43 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  r := public.agent_met_save('{"how":"Event","who":"Neighbour","name":"Rwjoin","phone":"021 000 0761","address":"43 Rbchip Street, Rbvale","owns":true}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; perform public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'occupier'), 'p1 joined onto the owner''s record: the owner only');
  -- ── P2. every list on Comparables and the First visit can be edited, and no home changes ──
  for x in select unnest(array['comp_lifted', 'comp_held', 'room_features', 'ideal_for', 'property_type', 'title_type', 'cladding', 'roofing', 'insulation', 'flooring', 'glazing', 'levels', 'extra_spaces', 'chattels_std', 'chattels_featured', 'chattels_removed', 'outdoor', 'outlook']) loop
    perform public.agent_tap_hide(x, 'Rb p2 standard', true); perform public.agent_tap_extra(x, 'Rb p2 own', true); perform public.agent_tap_rename(x, 'Rb p2 own', 'Rb p2 named');
  end loop;
  CHECK((select count(*) filter (where hidden and item = 'Rb p2 standard' and archived_at is null) = 18 and count(*) filter (where not hidden and item = 'Rb p2 named' and archived_at is null) = 18 and count(*) filter (where item = 'Rb p2 own' and archived_at is not null) = 18 from public.tap_list_extras where item like 'Rb p2 %'), 'p2 every list takes a hide, one of his own and a new name');
  REFUSED(perform public.agent_tap_hide('pType', 'House', true), 'Not a list', 'p2 a list name with a capital, as ever');

  -- ══ review 2 (25 December 2026) ══
  -- ── S1. same person never leaves a home with no owner ──
  -- Tim marked it no longer owned on the record he had; met again under another number, "They own it"
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwtim","phone":"021 000 0770","address":"50 Rbchip Street, Rbvale","owns":true}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"50 Rbchip Street, Rbvale","current":false,"notes":"Rb sold it"}');
  r := public.agent_met_save('{"how":"Event","who":"Neighbour","name":"Rwtim","phone":"021 000 0771","address":"50 Rbchip Street, Rbvale","owns":true}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; j := public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select archived_at is not null from public.crm_contacts where id = a2) and (select is_current and ended_on is null and source = 'relab_tim' and notes = 'Rb sold it' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner'), 's1 marked no longer owned, met as the owner: they own it again');
  CHECK((select count(*) = 1 from public.crm_property_links where property_id = pid and role = 'owner' and is_current) and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller') and j->'said' = '{"file_ended":[],"ended_since":[],"tag_off":false,"emails_no":false}'::jsonb, 's1 one owner, still a potential seller, nothing else to tell him');
  CHECK((select what = 'owns_add' and label like 'What they own changed: %' and not (before->>'is_current')::boolean and (after->>'is_current')::boolean from public.crm_contact_changes where contact_id = a1 order by at desc limit 1), 's1 and it is kept as a change');
  -- the same, when the newer one might sell it (the question is on the lead)
  perform public.agent_contact_owns(a1, '{"address":"50 Rbchip Street, Rbvale","current":false}');
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rwtim","phone":"021 000 0772","address":"50 Rbchip Street, Rbvale"}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; perform public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select count(*) = 1 from public.crm_property_links where property_id = pid and role = 'owner' and is_current) and (select contact_id = a1 from public.leads where id = (r->>'lead_id')::uuid), 's1 a might sell joined onto it: the owner, with the lead');
  -- a lead whose main person was changed to someone else
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rwmove","phone":"021 000 0773","address":"51 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid; lid := (r->>'lead_id')::uuid;
  perform public.agent_lead_person(lid, '{"as":"main","name":"Rwother"}');
  CHECK((select not is_current and source = 'lead' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner'), 's1 the lead went to someone else: their link ended');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwmove","phone":"021 000 0773","address":"51 Rbchip Street, Rbvale","owns":true}'); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; perform public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select archived_at is not null from public.crm_contacts where id = a2) and (select is_current and ended_on is null and source = 'relab_tim' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner'), 's1 met since as the owner: they own it, as Tim was told');
  CHECK((select contact_id <> a1 from public.leads where id = lid) and not exists (select 1 from public.lead_people where lead_id = lid and contact_id = a1), 's1 and the lead stays with the other person');
  -- the same without a join: met again on the record a lead had moved off
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwback","address":"52 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rwback","address":"52 Rbchip Street, Rbvale"}'); perform public.agent_lead_person((r->>'lead_id')::uuid, '{"as":"main","name":"Rwother"}');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rwback","address":"52 Rbchip Street, Rbvale","owns":true}');
  CHECK(r->>'contact_id' = a1::text and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner'), 's1 the same when the meeting goes straight onto their record');
  -- a property file ended it: it stays ended, no "Potential seller" from this meeting alone, and the answer says so
  insert into public.properties (address) values ('53 Rbchip Street, Rbvale') returning id into fpid;
  insert into public.property_people (property_id, legal_name, role, position) values (fpid, 'Rwfile', 'owner', 1) returning id, contact_id into t1, a1; update public.property_people set role = 'former' where id = t1;
  CHECK((select not is_current and source = 'property_people' from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner'), 's1 the file says they are a former owner');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0774', 'property_id', fpid, 'owns', true)); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; j := public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select archived_at is not null from public.crm_contacts where id = a2) and (select not is_current and ended_on is not null from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner'), 's1 a file ended it: joined, and it stays ended');
  CHECK(j->'said' = '{"file_ended":["53 Rbchip Street, Rbvale"],"ended_since":[],"tag_off":true,"emails_no":false}'::jsonb and not exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller') and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Neighbour'), 's1 the two disagree: said, and not a potential seller; the other chips come');
  -- met there again, on their own record
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0774', 'property_id', fpid, 'owns', true));
  CHECK(r->>'contact_id' = a1::text and r->'file_ended' = '["53 Rbchip Street, Rbvale"]'::jsonb and not (r->>'potential_seller')::boolean and not (select is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner')
    and not exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller'), 's1 met again as its owner: the file stands, and the answer says so');
  -- the same through a lead's question, whose own line would open it again
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Might sell', 'name', 'Rwfile', 'phone', '021 000 0775', 'property_id', fpid)); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; j := public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select contact_id = a1 from public.leads where id = (r->>'lead_id')::uuid) and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and j->'said'->'file_ended' = '["53 Rbchip Street, Rbvale"]'::jsonb, 's1 a might sell question there: the file stands, and it is said');
  -- the tag stays when it didn't come only from that meeting: another home, or one he had added himself
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0776', 'property_id', fpid, 'owns', true)); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  r := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0776', 'property_id', fpid)); update public.crm_communications set met = met || '{"place":"Rbvale"}', met_said = met_said || '{"potential_seller":true}' where id = (r->>'id')::uuid; update public.crm_communication_links set property_id = null where communication_id = (r->>'id')::uuid;
  j := public.agent_person_link_resolve(lk, true);
  CHECK(r->>'contact_id' = a2::text and not (j->'said'->>'tag_off')::boolean and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller'), 's1 they told him about another home too: still a potential seller');
  perform public.agent_person_tag(a1, 'Potential seller', false);
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwfile', 'phone', '021 000 0777', 'property_id', fpid, 'owns', true)); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  update public.crm_contact_tags set created_at = now() - interval '1 day' where contact_id = a2; j := public.agent_person_link_resolve(lk, true);
  CHECK(not (j->'said'->>'tag_off')::boolean and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller'), 's1 one he had added himself before the meeting: kept');
  -- Tim's own ended link where the file has them as a former owner
  insert into public.properties (address) values ('54 Rbchip Street, Rbvale') returning id into fpid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwform', 'phone', '021 000 0778', 'property_id', fpid, 'owns', true)); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_owns(a1, '{"address":"54 Rbchip Street, Rbvale","current":false}');
  insert into public.property_people (property_id, legal_name, role, position, name_from) values (fpid, 'Rwform', 'former', 1, 'appraisal') returning contact_id into a3;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Might sell', 'name', 'Rwform', 'phone', '021 000 0779', 'property_id', fpid)); a2 := (r->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'lead_id')::uuid; j := public.agent_person_link_resolve(lk, true);
  CHECK(a3 = a1 and a2 <> a1 and (select not is_current and source = 'relab_tim' from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and j->'said'->'file_ended' = '["54 Rbchip Street, Rbvale"]'::jsonb, 's1 his own ended link, and the file says former: it stays ended');

  -- ── S2. someone with no name is known by a home they own or live in, never by one they only looked at ──
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","address":"55 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, source, created_at) values (a1, fpid, 'enquirer', true, 'tim', now() + interval '1 minute'), (a1, fpid, 'open_home_attendee', true, 'tim', now() + interval '2 minutes');
  CHECK((select q->>'place' = '55 Rbchip Street, Rbvale' from jsonb_array_elements(public.agent_people()) q where q->>'id' = a1::text), 's2 a viewing since never names them');
  r := public.agent_met_save('{"how":"Event","who":"Buyer","place":"Rbvale"}'); insert into public.crm_property_links (contact_id, property_id, role, is_current, source) values ((r->>'contact_id')::uuid, fpid, 'enquirer', true, 'tim');
  CHECK((select q->>'place' = 'Rbvale' from jsonb_array_elements(public.agent_people()) q where q->>'id' = r->>'contact_id'), 's2 only a viewing: the place they gave him');

  -- ── S3. a question from a property file, about someone who was also met: all of them joined, or refused and still asked ──
  insert into public.properties (address) values ('56 Rbchip Street, Rbvale') returning id into fpid; insert into public.properties (address) values ('57 Rbchip Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Rwhal Rbone', 'rwhal@example.test', 'owner', 1) returning contact_id into a1;
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rwsue Rbtwo', 'rwhal@example.test', 'owner', 1) returning id, contact_id into t1, a2;
  select id into lk from public.person_links where source = 'property_people' and source_id = t1;
  CHECK(a1 <> a2 and (select doubt like 'Same email as another person with a different name%' and doubt_contact_id = a1 from public.person_links where id = lk), 's3 a file''s question: the same email, a different name');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'sit', jsonb_build_array('Call back'), 'name', 'Rwsue Rbtwo', 'property_id', fpid));
  CHECK(r->>'contact_id' = a2::text, 's3 met on a run since, on the file''s record'); j := public.agent_person_link_resolve(lk, true);
  CHECK((select archived_at is not null and custom->>'joined_to' = a1::text from public.crm_contacts where id = a2) and not exists (select 1 from public.person_links where contact_id = a2) and (select contact_id = a1 from public.property_people where id = t1) and (select contact_id = a1 from public.crm_communication_links where communication_id = (r->>'id')::uuid), 's3 same person: one person, with the file''s row and the meeting');
  CHECK((select is_current and source = 'property_people' from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Call back') and (j->>'contact_id')::uuid = a1 and j->>'doubt' is null, 's3 the owner on the file, and the chips came');
  -- on another file as well: refused, and still asked
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rwann Rbthree', 'rwhal@example.test', 'owner', 2) returning id, contact_id into t1, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t1;
  perform public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rwann Rbthree', 'property_id', fpid));
  insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by) values (a2, 'prelisting', gen_random_uuid(), pid, 'contact', 'new') returning id into c3;
  REFUSED(perform public.agent_person_link_resolve(lk, true), 'The newer record is also on a Questions before we meet, so the two can''t be joined', 's3 also on something else of his');
  CHECK((select doubt is not null and contact_id = a2 and doubt_contact_id = a1 from public.person_links where id = lk) and (select contact_id = a2 from public.property_people where id = t1) and (select archived_at is null from public.crm_contacts where id = a2), 's3 nothing moved, and it is still asked');
  -- with no meeting anywhere, a file's question is answered exactly as today: one file is one person, and what else they are on stays
  delete from public.person_links where id = c3;
  insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Rwdan Rbsix', 'rwdan@example.test', 'owner', 2) returning contact_id into a1; -- an email of their own: only one record it can ask about
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rwbob Rbfour', 'rwdan@example.test', 'owner', 3) returning id, contact_id into t1, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t1;
  j := public.agent_person_link_resolve(lk, true);
  CHECK((select archived_at is not null and not (coalesce(custom, '{}'::jsonb) ? 'joined_to') from public.crm_contacts where id = a2) and not (j ? 'said') and (select contact_id = a1 from public.property_people where id = t1), 's3 no meeting: joined as today, the same answer');
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rwcat Rbfive', 'rwdan@example.test', 'owner', 4) returning id, contact_id into t1, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t1;
  insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by) values (a2, 'prelisting', gen_random_uuid(), pid, 'contact', 'new'); perform public.agent_person_link_resolve(lk, true);
  CHECK((select archived_at is null from public.crm_contacts where id = a2) and (select contact_id = a1 and doubt is null from public.person_links where id = lk), 's3 no meeting, on two things: as today');

  -- ── S5. a no that comes across on an address: the headline never says yes ──
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwyes","phone":"021 000 0780"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwyes","phone":"021 000 0780"}'); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, opted_out_at) values (a2, 'email', 'rwyes@example.test', true, 'lead', 'given', now() - interval '3 days');
  j := public.agent_person_link_resolve(lk, true);
  CHECK((select marketing_consent = 'opted_out' and consent_source like 'From the record joined on %: no to emails at rwyes@example.test' and (consent_at at time zone 'Pacific/Auckland')::date = ((now() - interval '3 days') at time zone 'Pacific/Auckland')::date from public.crm_contacts where id = a1) and (j->'said'->>'emails_no')::boolean, 's5 a no at an address over a yes: the headline is no, and it is said');
  CHECK((select opted_out_at is not null from public.crm_contact_methods where contact_id = a1 and kind = 'email') and exists (select 1 from public.crm_contact_changes where contact_id = a1 and what = 'consent' and label like 'Emails from you: Yes to No%'), 's5 the address keeps its own no, and the change is kept');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwdnc","phone":"021 000 0781"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwdnc","phone":"021 000 0781"}'); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; update public.crm_contacts set status = 'do_not_contact' where id = a2; perform public.agent_person_link_resolve(lk, true);
  CHECK((select marketing_consent = 'opted_out' and status = 'do_not_contact' from public.crm_contacts where id = a1), 's5 do not contact over a yes: the headline is no');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwtxt","phone":"021 000 0782"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rwtxt","phone":"021 000 0782"}'); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid; update public.crm_contact_methods set opted_out_at = now() where contact_id = a2; j := public.agent_person_link_resolve(lk, true);
  CHECK((select marketing_consent = 'opted_in' from public.crm_contacts where id = a1) and (select opted_out_at is not null from public.crm_contact_methods where contact_id = a1) and not (j->'said'->>'emails_no')::boolean, 's5 a no to a number only: their yes to emails stands');

  -- ══ review 3 (25 December 2026) ══
  -- ── T1. an owner link Tim ended opens again only when the ownership was said after he ended it ──
  -- he marked it sold after the newer meeting (minutes, the same day), and the buyers are on record: still one owner
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxsold","phone":"021 000 0790","address":"60 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"60 Rbchip Street, Rbvale"}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxsold', 'phone', '021 000 0791', 'property_id', pid, 'owns', true, 'at', clock_timestamp())); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_contact_owns(a1, jsonb_build_object('address', '60 Rbchip Street, Rbvale', 'current', false, 'ended_on', today - 2, 'notes', 'Rb sold'));
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxbuyer', 'phone', '021 000 0792', 'property_id', pid, 'owns', true)); a3 := (r->>'contact_id')::uuid;
  j := public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select not is_current and ended_on = today - 2 and notes = 'Rb sold' from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select count(*) = 1 and bool_and(contact_id = a3) from public.crm_property_links where property_id = pid and role = 'owner' and is_current), 't1 sold after that meeting: it stays ended as he left it, and the buyers are the only owners');
  CHECK((select archived_at is not null from public.crm_contacts where id = a2) and j->'said' = '{"file_ended":[],"ended_since":["60 Rbchip Street, Rbvale"],"tag_off":true,"emails_no":false}'::jsonb and not exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller'), 't1 joined, he is told, and not a potential seller');
  -- the newer meeting reached the records after he ended it, but took place before: kept on the phone. Its own time counts
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxlate","phone":"021 000 0793","address":"61 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"61 Rbchip Street, Rbvale"}'); perform public.agent_contact_owns(a1, '{"address":"61 Rbchip Street, Rbvale","current":false}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxlate', 'phone', '021 000 0794', 'property_id', pid, 'owns', true, 'at', now() - interval '3 hours')); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  j := public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and j->'said'->'ended_since' = '["61 Rbchip Street, Rbvale"]'::jsonb, 't1 a kept meeting from before he ended it: it stays ended, and it is said');
  -- the same meeting straight onto his record, late: stays ended, said, no tag; sent twice, the same answer
  r := public.agent_met_save(jsonb_build_object('client_key', 'rb-late-owner', 'how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxlate', 'phone', '021 000 0793', 'property_id', pid, 'owns', true, 'at', now() - interval '2 hours'));
  CHECK(r->>'contact_id' = a1::text and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and r->'ended_since' = '["61 Rbchip Street, Rbvale"]'::jsonb and r->'file_ended' = '[]'::jsonb and not (r->>'potential_seller')::boolean and not exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller'), 't1 straight onto his record, late: the same');
  r := public.agent_met_save(jsonb_build_object('client_key', 'rb-late-owner', 'how', 'Door knock', 'who', 'Neighbour'));
  CHECK((r->>'already_saved')::boolean and r->'ended_since' = '["61 Rbchip Street, Rbvale"]'::jsonb, 't1 sent twice: the same answer');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxlate', 'phone', '021 000 0793', 'property_id', pid, 'owns', true, 'at', clock_timestamp()));
  CHECK((select is_current and ended_on is null from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and r->'ended_since' = '[]'::jsonb and (r->>'potential_seller')::boolean, 't1 told him again since: they own it again');
  -- nothing says when it was ended but the row itself, at the very same moment: it can''t be told, so it stays ended
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxtell","phone":"021 000 0795","address":"62 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  insert into public.crm_property_links (contact_id, property_id, role, is_current, ended_on, source) values (a1, pid, 'owner', false, today - 30, 'relab_tim');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxtell', 'phone', '021 000 0795', 'property_id', pid, 'owns', true, 'at', now()));
  CHECK((select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and jsonb_array_length(r->'ended_since') = 1, 't1 it can''t be told which came first: it stays ended');
  -- a sale he noted ahead (it ends next month): told before that day that they own it changes nothing
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxahead","phone":"021 000 0796","address":"63 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, jsonb_build_object('address', '63 Rbchip Street, Rbvale', 'ended_on', today + 30));
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxahead', 'phone', '021 000 0796', 'property_id', pid, 'owns', true));
  CHECK((select not is_current and ended_on = today + 30 from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner'), 't1 ends on a day still to come: it stays as he put it');
  -- Tim typed it on the newer record's page after he ended the kept one: that is the newer word, though they met long before
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxhand","phone":"021 000 0797","address":"64 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"64 Rbchip Street, Rbvale","current":false}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxhand', 'phone', '021 000 0798', 'property_id', pid, 'owns', true, 'at', now() - interval '9 days')); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_contact_owns(a2, '{"address":"64 Rbchip Street, Rbvale","notes":"Rb asked again"}'); j := public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and j->'said'->'ended_since' = '[]'::jsonb, 't1 typed on the newer record since: they own it');
  -- two joins in a row: opening a link again in the first is not a newer word in the second
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rxchain","phone":"021 000 0799","address":"65 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid; perform public.agent_contact_owns(a1, '{"address":"65 Rbchip Street, Rbvale"}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxchain', 'phone', '021 000 0800', 'property_id', pid)); a2 := (r->>'contact_id')::uuid; select id into c1 from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_contact_owns(a2, '{"address":"65 Rbchip Street, Rbvale","current":false}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxchain', 'phone', '021 000 0801', 'property_id', pid, 'owns', true, 'at', clock_timestamp())); a3 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"65 Rbchip Street, Rbvale","current":false}'); update public.person_links set doubt = 'Rb', doubt_contact_id = a2 where id = lk; update public.person_links set doubt = 'Rb', doubt_contact_id = a1 where id = c1;
  perform public.agent_person_link_resolve(lk, true); CHECK((select is_current from public.crm_property_links where contact_id = a2 and property_id = pid and role = 'owner'), 't1 the first join: said after that one ended, so it opens');
  j := public.agent_person_link_resolve(c1, true);
  CHECK((select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and j->'said'->'ended_since' = '["65 Rbchip Street, Rbvale"]'::jsonb, 't1 the second join: said before this one ended, so it stays');
  -- a might sell met before the kept record's lead went to someone else: the lead's own join would open a lead's link again
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rxlead","phone":"021 000 0802","address":"66 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid; perform public.agent_lead_person((r->>'lead_id')::uuid, '{"as":"main","name":"Rwother"}');
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Might sell', 'name', 'Rxlead', 'phone', '021 000 0802', 'property_id', pid, 'at', now() - interval '4 days')); a2 := (r->>'contact_id')::uuid; lid := (r->>'lead_id')::uuid; select id into lk from public.person_links where source = 'lead' and source_id = lid;
  if a1 = a2 or lk is null or (select doubt is null from public.person_links where id = lk) then raise exception 'STOPPED: t1 needs a question on that lead'; end if;
  j := public.agent_person_link_resolve(lk, true);
  CHECK((select not is_current from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'owner') and (select contact_id = a1 from public.leads where id = lid) and j->'said'->'ended_since' = '["66 Rbchip Street, Rbvale"]'::jsonb, 't1 a might sell from before: the lead comes, the link stays ended');

  -- ── T5. "Potential seller" stays while they own another home now, on either record ──
  for x in select unnest(array['newer', 'kept', 'none']) loop
    n := case x when 'newer' then 70 when 'kept' then 72 else 74 end;
    insert into public.properties (address) values (n || ' Rbchip Street, Rbvale') returning id into fpid; insert into public.property_people (property_id, legal_name, role, position) values (fpid, 'Rxtwo' || x, 'owner', 1) returning id, contact_id into t1, a1; update public.property_people set role = 'former' where id = t1;
    r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxtwo' || x, 'phone', '021 000 08' || (n - 60), 'property_id', fpid, 'owns', true)); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
    perform public.agent_contact_owns(case x when 'kept' then a1 else a2 end, jsonb_build_object('address', (n + 1) || ' Rbchip Street, Rbvale', 'current', x <> 'none')); j := public.agent_person_link_resolve(lk, true);
    CHECK(a1 <> a2 and (select not is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and (j->'said'->>'tag_off')::boolean = (x = 'none') and (x <> 'none') = exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Potential seller'), 't5 another home owned now, on the newer, on the kept, then on neither');
  end loop;

  -- ── T4. a link a property file holds is never an undoable change ──
  insert into public.properties (address) values ('76 Rbchip Street, Rbvale') returning id into fpid;
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rxhal Rbone', 'rxhal@example.test', 'owner', 1) returning id, contact_id into t1, a1; update public.property_people set role = 'former' where id = t1;
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rxsue Rbtwo', 'rxhal@example.test', 'owner', 2) returning id, contact_id into t2, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t2;
  perform public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxsue Rbtwo', 'property_id', fpid, 'owns', true)); j := public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select is_current and source = 'property_people' from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and not exists (select 1 from public.crm_contact_changes where contact_id = a1 and what = 'owns_add') and j->'said'->'file_ended' = '[]'::jsonb and j->'said'->'ended_since' = '[]'::jsonb, 't4 the file says they own it: open again, with nothing to undo');
  -- the same where the ended link was Tim's own, and where the newer record's own link was typed by him: the file's question holds the home
  for x in select unnest(array['file', 'typed']) loop
    n := case x when 'file' then 77 else 78 end; insert into public.properties (address) values (n || ' Rbchip Street, Rbvale') returning id into fpid;
    r := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Neighbour', 'name', 'Rxeve' || x)); a1 := (r->>'contact_id')::uuid; insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'email', 'rxeve' || x || '@example.test', true, 'lead', 'given');
    insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rxivy Rb' || x, 'rxeve' || x || '@example.test', 'owner', 1) returning id, contact_id into t2, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t2;
    update public.crm_property_links set source = 'relab_tim' where contact_id = a2 and property_id = fpid and x = 'typed'; perform public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rxivy Rb' || x, 'property_id', fpid));
    perform public.agent_contact_owns(a1, jsonb_build_object('address', n || ' Rbchip Street, Rbvale')); perform public.agent_contact_owns(a1, jsonb_build_object('address', n || ' Rbchip Street, Rbvale', 'current', false)); j := public.agent_person_link_resolve(lk, true);
    CHECK(a1 <> a2 and (select is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and (select count(*) = 2 from public.crm_contact_changes where contact_id = a1 and what = 'owns_add') and not exists (select 1 from public.crm_contact_changes where contact_id = a1 and what = 'owns_add' and public.contact_change_can_undo(id)) and j->'said'->'ended_since' = '[]'::jsonb, 't4 a file''s question at a home he had ended: the file''s word, and no undo that would end it');
  end loop;

  -- ── T2. a no to emails, when only the record he already had was met ──
  for x in select unnest(array['said no', 'do not contact', 'address', 'nobody met', 'nothing said']) loop
    n := (case x when 'said no' then 20 when 'do not contact' then 21 when 'address' then 22 when 'nobody met' then 23 else 24 end);
    if x = 'nobody met' then j2 := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'place', 'Rbvale', 'name', 'Rxno' || n, 'phone', '021 000 08' || n)); a1 := (j2->'person'->>'contact_id')::uuid;
    else r := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Just met', 'name', 'Rxno' || n, 'phone', '021 000 08' || n)); a1 := (r->>'contact_id')::uuid; end if;
    perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}'); insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'email', 'rxno' || n || '@example.test', true, 'lead', 'given');
    j2 := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'place', 'Rbvale', 'source', 'letter', 'name', 'Rxno' || n, 'phone', '021 000 08' || n)); a2 := (j2->'person'->>'contact_id')::uuid; select id into lk from public.person_links where source = 'lead' and source_id = (j2->>'id')::uuid;
    insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got, opted_out_at) values (a2, 'email', 'rxno' || n || '@example.test', true, 'lead', 'given', case when x = 'address' then now() - interval '3 days' end);
    if x in ('said no', 'nobody met') then perform public.agent_contact_save(a2, '{"consent":{"state":"opted_out","how":"Rb told you no"}}'); elsif x = 'do not contact' then update public.crm_contacts set status = 'do_not_contact' where id = a2; end if;
    j := public.agent_person_link_resolve(lk, true);
    if x = 'nothing said' then
      CHECK(a1 <> a2 and (select marketing_consent = 'opted_in' and status <> 'do_not_contact' from public.crm_contacts where id = a1) and not (j ? 'said'), 't2 nothing to carry: their yes stands, and nothing is said');
    else
      CHECK(a1 <> a2 and (select marketing_consent = 'opted_out' and (x <> 'do not contact' or status = 'do_not_contact') from public.crm_contacts where id = a1) and (j->'said'->>'emails_no')::boolean and (select archived_at is not null from public.crm_contacts where id = a2) and (x <> 'address' or (select opted_out_at is not null from public.crm_contact_methods where contact_id = a1 and kind = 'email')), 't2 only the kept record was met, or neither was (083): said no, do not contact, or opted out at an address, each turns their yes into a no');
    end if;
  end loop;
  -- a file's question about someone never met, and a kept record he has archived: the no is never lost there either
  insert into public.properties (address) values ('79 Rbchip Street, Rbvale') returning id into fpid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rxfred"}'); a1 := (r->>'contact_id')::uuid; insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a1, 'email', 'rxfred@example.test', true, 'lead', 'given'); perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  insert into public.property_people (property_id, legal_name, email, role, position) values (fpid, 'Rxgail Rbone', 'rxfred@example.test', 'owner', 1) returning id, contact_id into t1, a2; select id into lk from public.person_links where source = 'property_people' and source_id = t1; update public.crm_contacts set status = 'do_not_contact', how_met = 'letter' where id = a2; update public.crm_contacts set how_met = null, met_on = null, how_met_note = null where id = a1;
  j := public.agent_person_link_resolve(lk, true);
  CHECK(a1 <> a2 and (select marketing_consent = 'opted_out' and status = 'do_not_contact' and how_met is null from public.crm_contacts where id = a1) and j->'said' = '{"emails_no":true}'::jsonb and (select contact_id = a1 from public.property_people where id = t1), 't2 a file''s question: only the no comes across, and it is said');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rxarch","phone":"021 000 0830"}'); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  j2 := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rxarch","phone":"021 000 0830"}'); a2 := (j2->'person'->>'contact_id')::uuid; select id into lk from public.person_links where source = 'lead' and source_id = (j2->>'id')::uuid; perform public.agent_contact_save(a2, '{"consent":{"state":"opted_out","how":"Rb told you no"}}'); perform public.agent_person_archive(a1);
  j := public.agent_person_link_resolve(lk, true);
  CHECK((select marketing_consent = 'opted_out' and archived_at is not null from public.crm_contacts where id = a1) and (select contact_id = a1 from public.leads where id = (j2->>'id')::uuid) and exists (select 1 from public.crm_contact_changes where contact_id = a1 and what = 'consent' and label like 'Emails from you: Yes to No%'), 't2 the kept one is archived: joined as today, and the no comes');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rxarc2","phone":"021 000 0831"}'); a1 := (r->>'contact_id')::uuid;
  j2 := public.agent_lead_create('{"kind":"seller","place":"Rbvale","name":"Rxarc2","phone":"021 000 0831"}'); a2 := (j2->'person'->>'contact_id')::uuid; select id into lk from public.person_links where source = 'lead' and source_id = (j2->>'id')::uuid; update public.crm_contacts set status = 'do_not_contact' where id = a2; perform public.agent_person_archive(a1);
  j := public.agent_person_link_resolve(lk, true); perform public.agent_person_restore(a1);
  CHECK((select marketing_consent = 'opted_out' and consent_source like '%: do not contact' and archived_at is null from public.crm_contacts where id = a1) and not (j ? 'said'), 't2 the kept one was archived and never asked: do not contact is still a no once they are back');

  -- ── U. beside the check for doubles (097) and the tiles (099) ──
  insert into public.properties (address, profile_only) values ('80 Rbchip Street, Rbvale', false) returning id into fpid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Ruone Rbdbl', 'phone', '021 000 0840', 'property_id', fpid, 'owns', true)); a1 := (r->>'contact_id')::uuid; perform public.agent_contact_save(a1, '{"consent":{"state":"opted_in","how":"Rb asked"}}');
  r := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Buyer', 'name', 'Ruone Rbdbl', 'phone', '021 000 0841', 'property_id', fpid, 'sit', jsonb_build_array('Call back'))); a2 := (r->>'contact_id')::uuid;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source, got) values (a2, 'email', 'ruone@example.test', true, 'lead', 'given'); insert into public.properties (address) values ('83 Rbchip Street, Rbvale') returning id into pid; insert into public.property_people (property_id, legal_name, email, role, position) values (pid, 'Ruone Rbdbl', 'ruone@example.test', 'owner', 1) returning id, contact_id into t1, c3; perform public.agent_contact_save(a2, '{"consent":{"state":"opted_out","how":"Rb told you no"}}');
  select count(*) into n from public.person_links where contact_id = a2; CHECK(a1 <> a2 and n >= 2 and c3 = a2, 'u1 two records of one person, the second on a file as well');
  select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  REFUSED(perform public.agent_person_link_resolve(lk, true), 'property file, so the two can', 'u1 the meeting''s own question');
  j := public.agent_person_double_join(a1, a2, public.agent_double_get('person', a1, a2)->>'seen');
  CHECK(j->>'state' = 'joined' and (select archived_at is not null and custom->>'joined_to' = a1::text from public.crm_contacts where id = a2), 'u1 the check for doubles joins them all the same');
  CHECK(not exists (select 1 from public.person_links where contact_id = a2 or doubt_contact_id = a2 or (contact_id = a1 and doubt is not null)) and (select contact_id = a1 from public.property_people where id = t1) and (select contact_id = a1 from public.crm_communication_links where communication_id = (r->>'id')::uuid), 'u1 the meeting, the file and the question went with them');
  CHECK((select marketing_consent = 'opted_out' from public.crm_contacts where id = a1) and exists (select 1 from public.crm_contact_tags c join public.crm_tags k on k.id = c.tag_id where c.contact_id = a1 and k.name = 'Call back'), 'u1 the no and the chips too');
  CHECK((select is_current from public.crm_property_links where contact_id = a1 and property_id = fpid and role = 'owner') and public.agent_met_about(a1)->'lives' = '[]'::jsonb and not exists (select 1 from jsonb_array_elements(public.agent_met_tidy()) q where q->>'contact_id' = a2::text), 'u1 one owner there, never also living there');
  -- "Same person" from a meeting carries an interest in a home, and 099's picture rule is left to 099
  insert into public.properties (address, profile_only) values ('81 Rbchip Street, Rbvale', false) returning id into pid;
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rutwo","phone":"021 000 0842"}'); a1 := (r->>'contact_id')::uuid; r := public.agent_met_save('{"how":"Open home","who":"Buyer","name":"Rutwo","phone":"021 000 0842"}'); a2 := (r->>'contact_id')::uuid; select id into lk from public.person_links where source = 'met' and source_id = (r->>'id')::uuid;
  if a2 <> a1 then perform public.agent_person_interest(a2, jsonb_build_object('how', 'open_home', 'property_id', pid)); perform public.agent_person_link_resolve(lk, true); end if;
  CHECK(a1 <> a2 and exists (select 1 from public.crm_property_links where contact_id = a1 and property_id = pid and role = 'open_home_attendee' and is_current) and (select archived_at is not null from public.crm_contacts where id = a2), 'u2 the open home they came to is on the one kept');
  -- on People's tiles: no name, so where or a number says who, and search finds them by it
  r := public.agent_met_save('{"how":"Event","who":"Just met","place":"Rbvale Flat"}'); r2 := public.agent_met_save('{"how":"Event","who":"Just met","phone":"021 000 0843"}');
  CHECK((select q->>'name' = '' and q->>'place' = 'Rbvale Flat' and q->>'how' = 'event' and q->>'find' like '%rbvale flat%' and q->>'find' like '%name not known%' from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = r->>'contact_id'), 'u3 a tile with no name says the suburb, and is found by it');
  CHECK((select q->>'number' = '021 000 0843' and q->>'find' like '%0210000843%' from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = r2->>'contact_id'), 'u3 and one with only a number, by that');
  CHECK((select not (q ? 'place') and not (q ? 'number') and q->>'find' not like '%name not known%' from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = a1::text), 'u3 anyone with a name: the tile is as 099 makes it');
  -- a might sell met at the door is a lead whose source is door knocking, as his other leads are counted
  r := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Ruthree","phone":"021 000 0844","address":"82 Rbchip Street, Rbvale"}');
  CHECK((select source = 'door_knocking' from public.leads where id = (r->>'lead_id')::uuid), 'u4 its lead came from door knocking');

  -- ── V. review 4: what the join of the two jobs left ──
  insert into public.properties (address, profile_only) values ('84 Rbchip Street, Rbvale', false) returning id into pid;
  r := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Neighbour', 'name', 'Rvten Rbone', 'phone', '021 000 0845', 'property_id', pid)); a1 := (r->>'contact_id')::uuid;
  r2 := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Might sell', 'name', 'Rvsell Rbone', 'phone', '021 000 0848', 'property_id', pid)); a2 := (r2->>'contact_id')::uuid;
  r2 := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', 'Just met', 'name', 'Rvowns Rbone', 'phone', '021 000 0849', 'property_id', pid, 'owns', true)); a3 := (r2->>'contact_id')::uuid;
  perform public.agent_property_shelve(pid, 'remove');
  CHECK(exists (select 1 from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = a2::text), 'v1 and a might sell met there');
  perform public.agent_person_archive(a3); CHECK((select archived_at is not null from public.crm_contacts where id = a3), 'v1 an owner met there can be archived once the file is removed');
  CHECK(public.property_is_removed(pid) and exists (select 1 from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = a1::text) and exists (select 1 from jsonb_array_elements(public.agent_people()) q where q->>'id' = a1::text), 'v1 someone he met stays on People when the file at that address is removed');
  r := public.agent_met_save('{"how":"Door knock","who":"Neighbour","name":"Rvown Rbone","phone":"021 000 0846","address":"85 Rbchip Street, Rbvale"}'); a1 := (r->>'contact_id')::uuid; pid := (r->>'property_id')::uuid;
  perform public.agent_contact_owns(a1, '{"address":"85 Rbchip Street, Rbvale"}');
  CHECK((select jsonb_array_length(q->'homes') = 1 and q->'homes'->0->>'role' = 'owner' from jsonb_array_elements(public.agent_people_cards()) q where q->>'id' = a1::text), 'v2 a home they live in and own is on the tile once');
  r := public.agent_met_save('{"how":"Someone told me","who":"Might sell","name":"Rvtold","place":"Rbvale"}'); r2 := public.agent_met_save('{"how":"Door knock","who":"Might sell","name":"Rvdoor","place":"Rbvale"}');
  CHECK(public.lead_tile_json((r->>'lead_id')::uuid)->>'last_touch' is null and public.lead_tile_json((r2->>'lead_id')::uuid)->>'last_touch' is not null, 'v3 only told about them: never in touch; at the door: in touch');
  r := public.agent_met_save('{"how":"Event","who":"Just met","phone":"021 000 0847"}'); r2 := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvnum","phone":"021 000 0847"}');
  CHECK(r2->>'doubt' = 'Same number as someone with no name, already on record. Check whether they are the same person.', 'v4 the question about someone with no name says so');
  r := public.agent_met_save('{"how":"Event","who":"Just met","name":"Rvnamed Q","phone":"021 000 0850"}'); r2 := public.agent_met_save('{"how":"Event","who":"Just met","phone":"021 000 0850"}');
  CHECK(r2->>'doubt' = 'Same number as Rvnamed Q, already on record. Check whether they are the same person.', 'v4 and when it is the new one with no name');

  perform set_config('request.jwt.claims', '', true);
  CHECK(md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534', 'the signing guard unchanged');
  raise exception 'ROLLBACK %', case when bad = 0 then 'all ' || good || ' checks passed' else 'PROBLEMS: ' || bad || ' of ' || (good + bad) end || E'\n' || out;
end $t$;
