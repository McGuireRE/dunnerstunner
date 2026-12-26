-- Rollback test for migration 097 (the check for doubles). Built by tests/data-care-2-rollback.js 097, which puts the whole migration inside
-- the block, so one statement applies it, runs the checks and then raises, which undoes it all. Needs 096 first. The output is one line:
-- "all N checks passed" or "PROBLEMS: ...". Invented data only: streets "Rbdb ...", emails at example.com, numbers 021 000 0xxx. Of the rows
-- already there it only counts and compares; it prints none of them. Nothing is emailed or texted.
do $t$
declare n int := 0; bad text := ''; x text; j jsonb; j2 jsonb; k int; r record; u uuid; it text; seen text;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e3","email":"rb-db-agent@example.com","role":"authenticated"}';
  other text := '{"sub":"00000000-0000-4000-8000-0000000000e4","email":"rb-db-owner@example.com","role":"authenticated"}';
  guards text; sealed0 text; events0 text; mail0 bigint; h1 uuid; h2 uuid; h3 uuid; h4 uuid; h5 uuid; f1 uuid; f2 uuid; ka uuid; go uuid; c3 uuid; c4 uuid; fr uuid; g1 uuid; g2 uuid; g3 uuid; g4 uuid;
  m1 uuid; m2 uuid; m3 uuid; d1 uuid; d2 uuid; v1 uuid := gen_random_uuid(); v2 uuid := gen_random_uuid(); tg uuid; ag uuid; pp uuid; pp2 uuid; pp3 uuid; su uuid; tl uuid; ap uuid; lk uuid;
begin
  perform set_config('lock_timeout', '5s', true);
  insert into public.agents (email, name) values ('rb-db-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);
  select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) into guards from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal;
  -- everything signed, sent or sealed that is already there: compared again at the very end
  select md5(concat_ws('|', (select string_agg(md5(t::text), '' order by t.id) from public.agreements t where t.status <> 'draft'), (select string_agg(md5(t::text), '' order by t.id) from public.signatures t),
    (select string_agg(md5(t::text), '' order by t.id) from public.appraisal_snapshots t), (select string_agg(md5(t::text), '' order by t.id) from public.aml_files t), (select string_agg(md5(t::text), '' order by t.id) from public.property_forms t))) into sealed0;
  select count(*) into mail0 from public.email_log;

__MIGRATION__
  CHECK((select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal) = guards, 'a guard changed');

  -- ═══ every foreign key is on the list, and the list names only what is there ═══
  for r in select e.kind, c.relname || '.' || a.attname col from (values ('person'), ('home'), ('goal')) e(kind) join pg_constraint o on o.contype = 'f' and o.confrelid = public.double_table(e.kind) join pg_class c on c.oid = o.conrelid
      join pg_attribute a on a.attrelid = c.oid and a.attnum = any (o.conkey) where not exists (select 1 from public.double_known(e.kind) d where d.col = c.relname || '.' || a.attname) and c.relname || '.' || a.attname <> 'properties.replaced_by' loop
    n := n + 1; bad := bad || 'not on the list for a ' || r.kind || ': ' || r.col || '; '; end loop;
  select count(*) into k from (values ('person'), ('home'), ('goal')) e(kind), public.double_known(e.kind) d where not exists (select 1 from pg_attribute a join pg_class c on c.oid = a.attrelid where c.relnamespace = 'public'::regnamespace and c.relname || '.' || a.attname = d.col and not a.attisdropped);
  CHECK(k = 0, 'the list names a column that is not there');
  CHECK((select bool_and(d.does in ('moves', 'stays', 'stops') and d.note <> '') from (values ('person'), ('home'), ('goal')) e(kind), public.double_known(e.kind) d), 'each line says what happens');
  CHECK(not exists (select 1 from public.crm_contacts c where public.double_strangers('person', c.id) <> '') and not exists (select 1 from public.properties p where public.double_strangers('home', p.id) <> '')
    and not exists (select 1 from public.leads l where public.double_strangers('goal', l.id) <> ''), 'a record already there is used by a column not on the list');

  -- ═══ people: what counts as a possible double ═══
  insert into public.properties (address) values ('1 Rbdb Street, Rbton') returning id into h1;
  insert into public.properties (address) values ('2 Rbdb Street, Rbton') returning id into h2;
  insert into public.properties (address) values ('3 Rbdb Street, Rbton') returning id into h3;
  insert into public.crm_contacts (display_name, first_name, relationship, notes, marketing_consent) values ('Sam Rbdb', 'Sam', 'lead', 'Kept note.', 'unknown') returning id into ka;
  insert into public.crm_contacts (display_name, legal_name, relationship, notes, marketing_consent, consent_source, how_met, temperature) values ('Sam Rbdb-Test', 'Samuel Rbdb', 'contact', 'Likes the sun.', 'opted_out', 'Said so by phone', 'open_home', 'timeframe') returning id into go;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (ka, 'mobile', '021 000 0101', true, 'lead'), (ka, 'email', 'rb-db-a@example.com', true, 'lead'), (go, 'phone', '021 0000101', true, 'lead'), (go, 'email', 'rb-db-b@example.com', true, 'lead');
  update public.crm_contact_methods set opted_out_at = now() where contact_id = go and kind = 'phone';
  CHECK((select d.why from public.doubles_pairs() d where d.kind = 'person' and d.a = least(ka, go) and d.b = greatest(ka, go)) = 'Same phone number', 'the same mobile, one kept as a phone');
  insert into public.crm_contacts (display_name) values ('Robin Rbdb') returning id into c3; insert into public.crm_contacts (display_name) values ('Robin  RBDB') returning id into c4;
  insert into public.crm_contacts (display_name) values ('Robin') returning id into u;
  CHECK(public.person_join_words(u, c3) = '' and public.person_join_words(c3, u) = 'saved as Robin Rbdb', 'a name already inside the one kept is no difference, and a fuller one is: ' || public.person_join_words(c3, u));
  delete from public.crm_contacts where id = u; u := null;
  CHECK(not exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b)), 'the same name alone is not a double');
  insert into public.crm_property_links (contact_id, property_id, role) values (c3, h3, 'owner'), (c4, h3, 'owner');
  CHECK((select d.why from public.doubles_pairs() d where d.kind = 'person' and c3 in (d.a, d.b)) = 'Same name, same home', 'the same full name at the same home');
  update public.crm_contacts set display_name = 'Robin' where id in (c3, c4);
  CHECK(not exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b)), 'a first name alone is not a full name');
  update public.crm_contacts set display_name = 'Robin Rbdb' where id in (c3, c4);
  update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = 'rb' where id = c4;
  CHECK(not exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b)), 'an archived person is not a double');
  update public.crm_contacts set archived_at = null, status = 'active', archived_by = null, kind = 'company' where id = c4;
  CHECK(not exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b)), 'a company is not a double of a person');
  update public.crm_contacts set kind = 'person' where id = c4;

  -- ═══ Not the same, and back ═══
  j := public.agent_doubles();
  CHECK(exists (select 1 from jsonb_array_elements(j->'pairs') e where e->>'kind' = 'person' and e->>'a' = least(c3, c4)::text and e->>'a_name' ilike 'Robin%' and e->>'why' = 'Same name, same home'), 'the list names both and why');
  perform public.agent_double_tell('person', c4, c3, true); perform public.agent_double_tell('person', c3, c4, true);
  CHECK((select count(*) from public.doubles_told_apart t where t.kind = 'person' and t.a = least(c3, c4) and t.b = greatest(c3, c4) and t.told_by = 'rb-db-agent@example.com') = 1, 'kept once, smaller first, with who and when');
  j := public.agent_doubles();
  CHECK(not exists (select 1 from jsonb_array_elements(j->'pairs') e where e->>'a' = least(c3, c4)::text) and exists (select 1 from jsonb_array_elements(j->'told') e where e->>'a' = least(c3, c4)::text), 'told apart: off the list, and in the fold');
  CHECK(public.agent_double_get('person', c3, c4)->>'state' = 'gone', 'a pair told apart is not opened');
  j2 := public.agent_person_double_join(c3, c4, 'x'); CHECK(j2->>'state' = 'gone', 'and is never joined');
  perform public.agent_double_tell('person', c3, c4, false);
  CHECK(exists (select 1 from public.doubles_pairs() d where c3 in (d.a, d.b)), 'his undo brings it back');
  REFUSED(perform public.agent_double_tell('street', c3, c4, true), 'Unknown kind', 'an unknown kind');
  REFUSED(perform public.agent_double_tell('person', c3, c3, true), 'Nothing to save', 'one record twice');
  perform set_config('request.jwt.claims', other, true);
  REFUSED(perform public.agent_doubles(), 'Agent only', 'the list, not Tim');
  REFUSED(perform public.agent_double_get('person', c3, c4), 'Agent only', 'a pair, not Tim');
  REFUSED(perform public.agent_double_tell('person', c3, c4, true), 'Agent only', 'not the same, not Tim');
  REFUSED(perform public.agent_person_double_join(c3, c4, ''), 'Agent only', 'a join of people, not Tim');
  REFUSED(perform public.agent_home_double_join(h1, h2, ''), 'Agent only', 'a join of homes, not Tim');
  REFUSED(perform public.agent_goal_double_join(h1, h2, ''), 'Agent only', 'a join of goals, not Tim');
  perform public.agent_double_tell('person', c3, c4, true) from (select set_config('request.jwt.claims', agent, true)) q;
  set local role authenticated; perform set_config('request.jwt.claims', other, true);
  select count(*) into k from public.doubles_told_apart; CHECK(k = 0, 'a client reads no pair');
  perform set_config('request.jwt.claims', agent, true);
  select count(*) into k from public.doubles_told_apart; CHECK(k >= 1, 'Tim reads them');
  REFUSED(insert into public.doubles_told_apart (kind, a, b) values ('person', least(c3, ka), greatest(c3, ka)), 'permission denied', 'a write that is not the function');
  REFUSED(delete from public.doubles_told_apart, 'permission denied', 'a delete that is not the function');
  REFUSED(perform public.double_mark('person', c3), 'permission denied', 'the inner parts are not for the page');
  reset role;
  CHECK(not has_function_privilege('anon', 'public.agent_doubles()', 'execute') and not has_function_privilege('anon', 'public.agent_person_double_join(uuid, uuid, text)', 'execute') and not has_function_privilege('anon', 'public.agent_home_double_join(uuid, uuid, text)', 'execute')
    and not has_function_privilege('anon', 'public.agent_goal_double_join(uuid, uuid, text)', 'execute') and not has_function_privilege('authenticated', 'public.person_join_rest(uuid, uuid, uuid)', 'execute') and not has_function_privilege('authenticated', 'public.double_take(text, uuid, uuid)', 'execute'), 'who may call what');

  -- ═══ joining two people, with something of every kind on the one that goes ═══
  insert into public.crm_contacts (display_name) values ('Alex Rbdb-Friend') returning id into fr;
  insert into public.crm_relationships (from_contact_id, to_contact_id, relationship) values (go, fr, 'friend');
  insert into public.crm_tags (name) values ('rb-db-tag') returning id into tg; insert into public.crm_contact_tags (contact_id, tag_id) values (go, tg);
  insert into public.crm_profiles (contact_id, profile_type, motivation, source) values (go, 'seller', 'Moving north', 'lead');
  insert into public.crm_property_links (contact_id, property_id, role, is_current, source) values (go, h1, 'owner', true, 'relab_tim'), (go, h2, 'vendor', true, 'lead');
  insert into public.crm_property_links (contact_id, property_id, role, is_current, ended_on, source) values (ka, h2, 'vendor', false, current_date - 9, 'property_people');
  -- goals: one of theirs alone, one with both of them, one the kept person has, one they told Tim about
  insert into public.leads (kind, place, property_id) values ('seller', '1 Rbdb Street', h1) returning id into g1; update public.leads set contact_id = go where id = g1;
  insert into public.person_links (contact_id, source, source_id, property_id, matched_by) values (go, 'lead', g1, h1, 'record'); perform public.lead_people_put(g1, go, 'owner', true);
  insert into public.leads (kind, place) values ('buyer', 'Rbvale') returning id into g2; update public.leads set contact_id = ka where id = g2;
  insert into public.person_links (contact_id, source, source_id, matched_by) values (ka, 'lead', g2, 'record'); perform public.lead_people_put(g2, ka, 'buyer', true); perform public.lead_people_put(g2, go, 'family', false);
  insert into public.leads (kind, place, told_by_contact_id) values ('buyer', 'Rbtown', go) returning id into g3;
  insert into public.crm_tasks (title, contact_id, lead_id) values ('RB ring', go, g1), ('RB post', go, null);
  insert into public.crm_communications (channel, summary) values ('call', 'RB one') returning id into m1; insert into public.crm_communications (channel, summary) values ('call', 'RB both') returning id into m2;
  insert into public.crm_communication_links (communication_id, contact_id, role) values (m1, go, 'about'), (m2, go, 'about'), (m2, ka, 'about');
  insert into public.property_documents (contact_id, kind, name, path, bucket, source, created_by) values (go, 'Photo', 'rb.jpg', 'people/' || go || '/photos/rb.jpg', 'property-files', 'uploaded', 'rb-db-agent@example.com') returning id into d1;
  insert into public.property_people (property_id, position, legal_name, email, role) values (h3, 1, 'Samuel Rbdb', 'rb-db-b@example.com', 'owner') returning id into pp;
  if (select l.contact_id from public.person_links l where l.source = 'property_people' and l.source_id = pp) is distinct from go then
    update public.person_links set contact_id = go, doubt = null, doubt_contact_id = null where source = 'property_people' and source_id = pp; update public.property_people set contact_id = go where id = pp; end if;
  insert into public.first_visits (id, property_id, started_from) values (v1, h3, 'address'); insert into public.first_visit_people (id, first_visit_id, contact_id) values (gen_random_uuid(), v1, go);
  insert into public.qa_answers (question_key, contact_id, value, source, by_vendor) select q.key, go, '"RB"'::jsonb, 'appointment_confirmation', false from public.qa_questions q limit 1;
  insert into public.report_signups (token_hash, first_name, last_name, email, via, tag, net_hash, contact_id) values (repeat('db', 32), 'Sam', 'Rbdb', 'rb-db-b@example.com', 'online', '', repeat('db', 32), go) returning id into su;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (fr, 'lawyer_link', gen_random_uuid(), 'name', 'Same name', go) returning id into lk;
  x := (select md5(t::text) from public.property_people t where t.id = pp);

  j := public.agent_double_get('person', ka, go);
  j2 := case when j->'a'->>'id' = ka::text then j->'a' else j->'b' end;
  CHECK(j->>'state' = 'ready' and j->>'stop' = '' and j2->'keep'->>'ok' = 'true', 'the pair can be joined');
  CHECK(j2->'keep'->'emails' = '["rb-db-a@example.com", "rb-db-b@example.com"]'::jsonb, 'the screen names the emails the kept record will have');
  CHECK(j2->'keep'->'moves' @> '["the note", "1 email", "2 goals", "2 calls and visits", "1 next step", "what they want", "1 photo or document", "1 person around them", "the sales report sign-up"]'::jsonb, 'what moves is told: ' || (j2->'keep'->'moves')::text);
  CHECK(exists (select 1 from jsonb_array_elements_text(j2->'keep'->'stays') s where s like 'Where the two differ, Sam Rbdb keeps%saved as Sam Rbdb-Test%') and exists (select 1 from jsonb_array_elements_text(j2->'keep'->'stays') s where s like '%no to emails%'), 'what differs, and the opt-out, are told');
  CHECK((case when j->'a'->>'id' = go::text then j->'a' else j->'b' end)->'lines' @> '["Owns 3 homes", "1 note", "No emails from you"]'::jsonb, 'the lines on a side: ' || ((case when j->'a'->>'id' = go::text then j->'a' else j->'b' end)->'lines')::text);
  -- a change between looking and tapping: nothing is joined and the pair comes back
  update public.crm_contacts set notes = 'Likes the sun and the sea.' where id = go;
  j2 := public.agent_person_double_join(ka, go, j->>'seen');
  CHECK(j2->>'state' = 'changed' and j2->'now'->>'state' = 'ready' and (select archived_at from public.crm_contacts where id = go) is null, 'a change since he looked: nothing is joined');
  insert into public.crm_communications (channel, summary) values ('call', 'RB late') returning id into m3; seen := j2->'now'->>'seen'; insert into public.crm_communication_links (communication_id, contact_id, role) values (m3, go, 'about');
  j2 := public.agent_person_double_join(ka, go, seen); CHECK(j2->>'state' = 'changed', 'a new call since counts as a change');
  REFUSED(perform public.agent_person_double_join(ka, ka, seen), 'Choose the one to keep', 'one person with themself');
  seen := j2->'now'->>'seen';

  -- something newer that joining does not know: with a key, and without one
  create table public.rb_db_newer (id uuid primary key default gen_random_uuid(), who uuid references public.crm_contacts(id)); insert into public.rb_db_newer (who) values (go);
  j2 := public.agent_double_get('person', ka, go); j2 := case when j2->'a'->>'id' = ka::text then j2->'a' else j2->'b' end;
  CHECK(j2->'keep'->>'ok' = 'false' and j2->'keep'->>'why' like '%something newer%(rb db newer)%', 'a new key with a row for them stops it, in plain words');
  j2 := public.agent_person_double_join(ka, go, public.agent_double_get('person', ka, go)->>'seen'); CHECK(j2->>'state' = 'changed' and (select who from public.rb_db_newer) = go, 'and nothing is moved by guess');
  alter table public.rb_db_newer drop constraint rb_db_newer_who_fkey; j2 := public.agent_double_get('person', ka, go); j2 := case when j2->'a'->>'id' = ka::text then j2->'a' else j2->'b' end; CHECK(j2->'keep'->>'ok' = 'false', 'and so does a column with no key');
  drop table public.rb_db_newer; create table public.rb_db_newer (id uuid primary key default gen_random_uuid(), who uuid[]); insert into public.rb_db_newer (who) values (array[go]);
  j2 := public.agent_double_get('person', ka, go); j2 := case when j2->'a'->>'id' = ka::text then j2->'a' else j2->'b' end; CHECK(j2->'keep'->>'ok' = 'false', 'and a list of ids'); drop table public.rb_db_newer;

  select count(*) into k from public.crm_communication_links; perform set_config('rb.links', k::text, true);
  j := public.agent_double_get('person', ka, go); CHECK(j->>'seen' = seen, 'the same rows give the same mark');
  j2 := public.agent_person_double_join(ka, go, seen);
  CHECK(j2->>'state' = 'joined' and j2->>'id' = ka::text, 'joined: ' || j2::text);
  select * into r from public.crm_contacts where id = ka;
  CHECK(r.display_name = 'Sam Rbdb' and r.legal_name = 'Samuel Rbdb' and r.relationship = 'contact' and r.how_met = 'open_home', 'blanks are filled and the kept name stays');
  CHECK(r.marketing_consent = 'opted_out' and r.consent_source = 'Said so by phone', 'an opt-out on either stays an opt-out');
  CHECK(r.notes like 'Kept note.%' and r.notes like '%From the record joined on%saved as Sam Rbdb-Test%' and r.notes like '%their notes: Likes the sun and the sea.%' and r.notes !~ 'Joined to another record', 'the notes are kept, each with its date');
  CHECK((length(r.notes) - length(replace(r.notes, 'Likes the sun', ''))) = length('Likes the sun'), 'and written once');
  CHECK((select count(*) from public.crm_contact_methods m where m.contact_id = ka) = 4 and (select bool_and(m.opted_out_at is not null) from public.crm_contact_methods m where m.contact_id = ka and m.kind in ('mobile', 'phone')), 'every way to reach them, and the opted out number is out in both spellings');
  CHECK((select count(*) from public.crm_contact_methods m where m.contact_id = ka and m.is_primary and m.kind = 'email') = 1, 'one main email');
  CHECK((select contact_id from public.leads where id = g1) = ka and (select contact_id from public.lead_people where lead_id = g1) = ka and (select contact_id from public.person_links where source = 'lead' and source_id = g1) = ka, 'their goal follows');
  CHECK((select count(*) from public.lead_people where lead_id = g2) = 1 and (select contact_id from public.lead_people where lead_id = g2) = ka and (select connect_first and part = 'buyer' from public.lead_people where lead_id = g2), 'a goal with both of them has one of them');
  CHECK((select told_by_contact_id from public.leads where id = g3) = ka and (select connected_at from public.leads where id = g1) is not null, 'who told him, and a goal connected already stays connected');
  CHECK((select count(*) from public.crm_tasks where contact_id = ka and title like 'RB %') = 2, 'steps follow');
  CHECK((select count(*) from public.crm_communication_links where contact_id = ka and communication_id in (m1, m2, m3)) = 3 and (select count(*)::text from public.crm_communication_links) = current_setting('rb.links'), 'calls and visits follow, none lost and none repeated');
  CHECK((select contact_id from public.property_documents where id = d1) = ka and (select path from public.property_documents where id = d1) = 'people/' || go || '/photos/rb.jpg', 'their photo follows, and stays where it is kept');
  CHECK((select to_contact_id from public.crm_relationships where from_contact_id = ka) = fr and exists (select 1 from public.crm_contact_tags where contact_id = ka and tag_id = tg) and exists (select 1 from public.crm_profiles where contact_id = ka and motivation = 'Moving north'), 'people around them, tags and what they want follow');
  CHECK((select is_current from public.crm_property_links where contact_id = ka and property_id = h1 and role = 'owner') and not (select is_current from public.crm_property_links where contact_id = ka and property_id = h2 and role = 'vendor'), 'the places follow, and a link a file ended is not started again');
  CHECK(not exists (select 1 from public.crm_property_links where contact_id = go and is_current), 'the archived record owns nothing now');
  CHECK((select contact_id from public.property_people where id = pp) = ka and (select legal_name || email from public.property_people where id = pp) = 'Samuel Rbdbrb-db-b@example.com', 'the row on the file is them, with the name and email as typed');
  CHECK((select contact_id from public.first_visit_people where first_visit_id = v1) = ka and (select contact_id from public.report_signups where id = su) = ka and not exists (select 1 from public.qa_answers where contact_id = go), 'the visit, the sign-up and the answers follow');
  CHECK((select doubt_contact_id from public.person_links where id = lk) = ka and (select doubt from public.person_links where id = lk) = 'Same name', 'a question about them now names the one kept');
  CHECK(not exists (select 1 from public.person_links where contact_id = go or doubt_contact_id = go), 'nothing still points at the one that went');
  select * into r from public.crm_contacts where id = go;
  CHECK(r.archived_at is not null and r.status = 'archived' and r.archived_by is null and r.custom->>'joined_to' = ka::text and public.person_kept(go) = ka, 'the other is archived and says which it joined');
  CHECK(r.custom->'joined'->'moved'->'leads.contact_id' = jsonb_build_array(g1) and r.custom->'joined'->'moved' ? 'crm_communication_links.contact_id' and r.custom->'joined'->'kept_before'->'record'->>'notes' = 'Kept note.' and r.custom->'joined'->>'by' = 'rb-db-agent@example.com' and jsonb_array_length(r.custom->'joined'->'kept_before'->'shared_goals') = 1, 'it holds what moved and from where');
  CHECK((select count(*) from public.crm_contact_methods where contact_id = go) = 2, 'its own numbers and emails are still on it');
  REFUSED(perform public.agent_person_restore(go), 'stays archived', 'bringing a joined person back');
  CHECK(not exists (select 1 from public.doubles_pairs() d where go in (d.a, d.b)), 'and the pair is gone');
  CHECK((select count(*) from public.email_log) = mail0, 'nothing was emailed');

  -- ═══ what is formal: one side must be the one kept, and both can't be joined ═══
  perform public.agent_double_tell('person', c3, c4, false);
  insert into public.agreements (address, status, property_id) values ('3 Rbdb Street, Rbton', 'draft', h3) returning id into ag;
  insert into public.agreement_people (agreement_id, position, legal_name, email) values (ag, 1, 'Robin Rbdb', 'rb-db-c@example.com') returning id into u; update public.agreement_people set contact_id = c4 where id = u;
  j := public.agent_double_get('person', c3, c4); j2 := case when j->'a'->>'id' = c3::text then j->'a' else j->'b' end; CHECK(j2->'keep'->>'ok' = 'true', 'a draft agreement is not formal');
  update public.agreements set status = 'sent', sent_at = now() where id = ag;
  j := public.agent_double_get('person', c3, c4); j2 := case when j->'a'->>'id' = c3::text then j->'a' else j->'b' end;
  CHECK(j->>'stop' = '' and j2->'keep'->>'ok' = 'false' and j2->'keep'->>'why' = 'The other record is on an agreement that was sent or signed, so that one must be kept', 'a sent agreement: that one must be kept: ' || (j2->'keep'->>'why'));
  CHECK((case when j->'a'->>'id' = c4::text then j->'a' else j->'b' end)->'keep'->>'ok' = 'true', 'and it can be');
  j2 := public.agent_person_double_join(c3, c4, j->>'seen'); CHECK(j2->>'state' = 'changed' and (select archived_at from public.crm_contacts where id = c4) is null, 'the database holds to it');
  update public.crm_contacts set aml_status = 'verified' where id = c3;
  j := public.agent_double_get('person', c3, c4); CHECK(j->>'stop' like 'These two can''t be joined, because both have something that has to stay as it is.%', 'both formal: refused, and it says why: ' || (j->>'stop'));
  j2 := public.agent_person_double_join(c4, c3, j->>'seen'); CHECK(j2->>'state' = 'changed' and (select count(*) from public.crm_contacts where id in (c3, c4) and archived_at is null) = 2, 'both formal: the database refuses either way');
  update public.crm_contacts set aml_status = 'none' where id = c3; x := (select md5(t::text) from public.agreement_people t where t.id = u);
  j := public.agent_double_get('person', c3, c4); j2 := public.agent_person_double_join(c4, c3, j->>'seen'); CHECK(j2->>'state' = 'joined' and (select md5(t::text) from public.agreement_people t where t.id = u) = x, 'kept the right way round, and the sent row is untouched');

  -- ═══ homes ═══
  insert into public.properties (address) values ('14 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('14 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
  CHECK((select d.why from public.doubles_pairs() d where d.kind = 'home' and f1 in (d.a, d.b)) = 'Same address, written two ways', 'one address written two ways');
  insert into public.properties (address) values ('15 Rbdb Rd, Rbvale, Dunedin') returning id into h4; CHECK(not exists (select 1 from public.doubles_pairs() d where h4 in (d.a, d.b)), 'the house next door is not a double');
  insert into public.property_events (property_id, actor, kind, detail) values (f2, 'rb', 'filed_as_different', jsonb_build_object('like', jsonb_build_array(jsonb_build_object('id', f1)))) returning id into k;
  CHECK(not exists (select 1 from public.doubles_pairs() d where f1 in (d.a, d.b)), 'filed as a different home: never shown');
  insert into public.properties (address) values ('16 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address, found) values ('16 Rbdb Rd, Rbvale, Dunedin', '{}') returning id into f2;
  insert into public.crm_contacts (display_name) values ('Pat Rbdb') returning id into c3; insert into public.crm_contacts (display_name) values ('Kim Rbdb') returning id into c4;
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (f2, 'Photo', 'a.jpg', 'properties/' || f2 || '/photos/a.jpg', 'property-files', 'uploaded', 'rb-db-agent@example.com') returning id into d1;
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (f2, 'LIM report', 'l.pdf', 'properties/' || f2 || '/docs/l.pdf', 'property-files', 'uploaded', 'rb-db-agent@example.com') returning id into d2;
  insert into public.property_people (property_id, position, legal_name, email) values (f1, 1, 'Pat Rbdb', 'rb-db-pat@example.com') returning id into pp;
  insert into public.property_people (property_id, position, legal_name, email) values (f2, 1, 'Pat Rbdb', 'rb-db-pat@example.com') returning id into pp2;
  insert into public.property_people (property_id, position, legal_name, email) values (f2, 2, 'Kim Rbdb', 'rb-db-kim@example.com') returning id into pp3;
  insert into public.leads (kind, place, property_id) values ('seller', '16 Rbdb Rd', f2) returning id into g1; update public.leads set contact_id = c3 where id = g1; perform public.lead_people_put(g1, c3, 'owner', true);
  insert into public.crm_tasks (title, lead_id, property_id) values ('RB home step', g1, f2); insert into public.crm_communications (channel, summary) values ('call', 'RB home') returning id into m1; insert into public.crm_communication_links (communication_id, property_id, role) values (m1, f2, 'about');
  insert into public.appraisal_views (property_id, address, title) values (f2, '16 Rbdb Rd, Rbvale, Dunedin', 'RB draft') returning id into ap;
  insert into public.prelistings (address, contact_name, contact_email, property_id, status) values ('16 Rbdb Rd, Rbvale, Dunedin', 'Kim Rbdb', 'rb-db-kim@example.com', f2, 'appraisal') returning id into u;
  insert into public.crm_property_links (contact_id, property_id, role) values (c4, f2, 'occupier') on conflict do nothing;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  CHECK(j2->>'ok' = 'true' and j2->'moves' @> '["1 photo", "1 document", "1 goal", "1 person", "1 call or visit", "1 draft appraisal", "the appointment"]'::jsonb, 'what moves with a home: ' || (j2->'moves')::text);
  CHECK(exists (select 1 from jsonb_array_elements_text(j2->'stays') s where s = 'Pat Rbdb is already on the one you keep, so is not added again.') and j2->'emails' = '["rb-db-kim@example.com", "rb-db-pat@example.com"]'::jsonb, 'the person on both is told, and the emails that will open it');
  select md5(string_agg(e::text, '' order by e.id)) into events0 from public.property_document_events e where e.property_id = f2;
  if exists (select 1 from pg_attribute a where a.attrelid = 'public.properties'::regclass and a.attname = 'replaced_by' and not a.attisdropped) then
    execute 'update public.properties set replaced_by = $1 where id = $2' using f2, h3; end if;
  j2 := public.agent_home_double_join(f1, f2, j->>'seen');
  CHECK(j2->>'state' = 'joined', 'the homes are joined: ' || j2::text);
  -- the Diary's pointer, only where its migration is on (locally: a copy of dj_tpl with the column added, see data-care-2-rollback.js)
  if exists (select 1 from pg_attribute a where a.attrelid = 'public.properties'::regclass and a.attname = 'replaced_by' and not a.attisdropped) then
    execute 'select replaced_by from public.properties where id = $1' into lk using f2; CHECK(lk = f1, 'the home that went points at the one kept');
    execute 'select replaced_by from public.properties where id = $1' into lk using f1; CHECK(lk is null, 'and the one kept points nowhere');
    execute 'select replaced_by from public.properties where id = $1' into lk using h3; CHECK(lk = f1, 'and one that went before follows on');
  end if;
  CHECK((select count(*) from public.property_documents where property_id = f1) = 2 and (select path from public.property_documents where id = d1) = 'properties/' || f2 || '/photos/a.jpg', 'photos and documents move, and stay where they are kept');
  CHECK((select md5(string_agg(e::text, '' order by e.id)) from public.property_document_events e where e.property_id = f2) = events0 and (select count(*) from public.property_document_events where document_id = d1 and property_id = f1 and kind = 'changed' and detail->'home'->>'from' = f2::text) = 1, 'the history stays as it was, with a line for the move');
  CHECK((select property_id from public.property_people where id = pp3) = f1 and (select property_id from public.property_people where id = pp2) = f2 and (select count(*) from public.property_people where property_id = f1) = 2 and (select position from public.property_people where id = pp3) = 2 and (select role from public.property_people where id = pp3) = 'owner', 'Kim comes across, Pat is not added twice');
  CHECK((select property_id = f1 and place = '16 Rbdb Road, Rbvale, Dunedin' and became_file_at is not null and status = 'open' from public.leads where id = g1) and (select property_id from public.crm_tasks where title = 'RB home step') = f1 and (select property_id from public.crm_communication_links where communication_id = m1) = f1, 'goal, step and call follow');
  CHECK((select property_id from public.appraisal_views where id = ap) = f1 and (select property_id from public.prelistings where id = u) = f1, 'the draft appraisal and the appointment follow');
  CHECK((select is_current from public.crm_property_links where contact_id = c4 and property_id = f1 and role = 'occupier') and not exists (select 1 from public.crm_property_links where property_id = f2 and is_current), 'who lives there follows, and ends on the one that went');
  select * into r from public.record_shelf where kind = 'property' and record_id = f2;
  CHECK(r.state = 'removed' and r.kept->>'joined_to' = f1::text and r.kept->>'address' = '16 Rbdb Rd, Rbvale, Dunedin' and r.kept->'joined'->'moved'->'property_documents.property_id' @> to_jsonb(array[d1, d2]) and (select address from public.properties where id = f2) = '', 'the other is in Removed and holds what moved');
  REFUSED(perform public.agent_property_shelve(f2, 'restore'), 'This file was joined to 16 Rbdb Road, Rbvale, Dunedin, so it stays in Removed', 'Bring it back on a joined file');
  REFUSED(insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (f2, 'Photo', 'b.jpg', 'properties/' || f2 || '/photos/b.jpg', 'property-files', 'uploaded', 'rb'), 'This property file was joined to 16 Rbdb Road', 'a late photo for a joined file');
  update public.property_documents set caption = 'RB caption' where id = d1; CHECK((select caption from public.property_documents where id = d1) = 'RB caption', 'a moved photo can still be captioned');
  REFUSED(update public.property_documents set property_id = h1 where id = d1, 'can''t change', 'a document moved by anything but a join');
  perform set_config('app.home_join', 'on', true);
  REFUSED(update public.property_documents set path = 'properties/' || f1 || '/photos/a.jpg' where id = d1, 'can''t change', 'a path, even while joining');
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by) values (h1, 'Agency agreement', 's.pdf', 'properties/' || h1 || '/generated/s.pdf', 'property-files', 'generated', 'system') returning id into u;
  REFUSED(update public.property_documents set property_id = f1 where id = u, 'A signed document is kept exactly as it was filed', 'a signed document, even while joining');
  perform set_config('app.home_join', 'off', true);
  -- only one of each: the kept home keeps its own, and it is said before he taps
  insert into public.properties (address) values ('18 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('18 Rbdb Rd, Rbvale, Dunedin') returning id into f2; v1 := gen_random_uuid(); v2 := gen_random_uuid();
  insert into public.first_visits (id, property_id, started_from) values (v1, f1, 'address'), (v2, f2, 'address');
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  CHECK(exists (select 1 from jsonb_array_elements_text(j2->'stays') s where s like 'Both have a First visit or rooms.%'), 'two First visits: said first');
  j2 := public.agent_home_double_join(f1, f2, j->>'seen'); CHECK(j2->>'state' = 'joined' and (select property_id from public.first_visits where id = v2) = f2 and (select property_id from public.first_visits where id = v1) = f1, 'and each stays where it was');
  declare f1 uuid; f2 uuid; u uuid; ag uuid; c3 uuid; c4 uuid; x text; begin
  -- who could open the one he keeps: an appointment's email opens its file too, so it is said, even with nobody to add
  insert into public.properties (address, title_ref) values ('24 Rbdb Road, Rbvale, Dunedin', 'RB24/1') returning id into f1; insert into public.properties (address) values ('24 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
  insert into public.property_people (property_id, position, legal_name) values (f1, 1, 'Pat Rbdb');
  insert into public.property_people (property_id, position, legal_name, email, phone) values (f2, 1, 'Pat Rbdb', 'rb-db-pat2@example.com', '021 000 0777');
  insert into public.prelistings (address, contact_name, contact_email, property_id, status) values ('24 Rbdb Rd, Rbvale, Dunedin', 'Pat Rbdb', 'RB-db-pat2@example.com', f2, 'appraisal') returning id into u;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  CHECK(j2->'emails' = '["rb-db-pat2@example.com"]'::jsonb and j2->'moves' @> '["the appointment"]'::jsonb, 'the email that comes with an appointment is told: ' || j2::text);
  CHECK(j2->'stays' @> '["For Pat Rbdb, the one you keep has no email or phone number. The other one has rb-db-pat2@example.com and 021 000 0777: add it yourself if you want it there."]'::jsonb, 'a way to reach them left behind is told: ' || (j2->'stays')::text);
  -- the same, but Tim took that person off the one he keeps: the appointment stays behind, and says why
  update public.property_people set role = 'former', email = 'rb-db-pat2@example.com' where property_id = f1;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  CHECK(j2->'emails' = '[]'::jsonb and not j2->'moves' @> '["the appointment"]'::jsonb and j2->'stays' @> '["Pat Rbdb was taken off the one you keep, so is not added again.", "The other one''s appointment is with Pat Rbdb, who was taken off the one you keep, so it stays on the file in Removed."]'::jsonb, 'someone taken off is told truly: ' || j2::text);
  -- taken off under another email, or with none: the same person still, so the appointment stays behind
  update public.property_people set email = 'rb-db-old@example.com' where property_id = f1;
  CHECK(public.home_appointment_off(f1, f2) = 'Pat Rbdb', 'someone taken off, known by name');
  update public.property_people set email = '' where property_id = f1; CHECK(public.home_appointment_off(f1, f2) = 'Pat Rbdb', 'someone taken off, with no email there');
  -- the whole of it, by the plan and the join: taken off under an old email, back on the double under a new one
  declare f1 uuid; f2 uuid; u uuid; ag uuid; begin
    insert into public.properties (address) values ('26 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('26 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
    insert into public.property_people (property_id, position, legal_name, email, role) values (f1, 1, 'Ari Rbdb', 'rb-db-ari-old@example.com', 'former');
    insert into public.prelistings (address, contact_name, contact_email, property_id, status) values ('26 Rbdb Rd, Rbvale, Dunedin', 'Ari Rbdb', 'rb-db-ari-new@example.com', f2, 'appraisal');
    j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
    x := (j2->'emails')::text || (j2->'moves')::text || (public.agent_home_double_join(f1, f2, j->>'seen')->>'state');
    x := x || (select count(*) from public.property_people y where y.property_id = f1 and y.role <> 'former') || (select count(*) from public.prelistings y where y.property_id = f1);
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  CHECK(x = '[][]joined00', 'someone taken off never comes back by a join: ' || x);
  -- a First visit, its rooms or a disclosures check writes onto its own file as it is saved, so none of them moves: that file is kept
  declare f1 uuid; f2 uuid; u uuid := gen_random_uuid(); begin
    insert into public.properties (address) values ('28 Rbdb Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('28 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
    insert into public.first_visits (id, property_id, started_from) values (u, f2, 'address');
    j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
    x := (j2->>'why') || '|' || (j->>'stop') || '|' || (public.agent_home_double_join(f1, f2, j->>'seen')->>'state') || '|' || (public.agent_home_double_join(f2, f1, j->>'seen')->>'state');
    delete from public.first_visits where id = u;
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  CHECK(x = 'The other one has a First visit or rooms, so that one must be kept||changed|joined', 'the file with the First visit is kept: ' || x);
  declare f1 uuid; f2 uuid; begin
    insert into public.properties (address) values ('30 Rbdc Road, Rbvale, Dunedin') returning id into f1; insert into public.properties (address) values ('30 Rbdc Rd, Rbvale, Dunedin') returning id into f2;
    insert into public.property_inspections (property_id, created_by) values (f2, 'rb-db-agent@example.com');
    x := public.double_plan('home', f1, f2)->>'why'; insert into public.first_visits (id, property_id, started_from) values (gen_random_uuid(), f1, 'address');
    x := x || '|' || (public.agent_double_get('home', f1, f2)->>'stop');
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  CHECK(x like 'The other one has a disclosures check, so that one must be kept|These two can''t be joined. To keep the first: the other one has a %', 'a check on one and a visit on the other: it says why: ' || x);
  -- an appointment on the one kept that opens nothing (closed, or before this time round) never hides an email that will
  update public.property_people set role = 'owner' where property_id = f1; insert into public.prelistings (address, contact_name, contact_email, property_id, status) values ('24 Rbdb Road, Rbvale, Dunedin', 'Kim Rbdb', 'rb-db-kim2@example.com', f1, 'closed') returning id into c3;
  delete from public.property_people where property_id = f1 and email = 'rb-db-kim2@example.com';   -- the file made them from the appointment
  insert into public.property_people (property_id, position, legal_name, email) values (f2, 2, 'Kim Rbdb', 'rb-db-kim2@example.com');
  CHECK(public.double_plan('home', f1, f2)->'emails' = '["rb-db-kim2@example.com"]'::jsonb, 'a closed appointment does not count as already able to: ' || (public.double_plan('home', f1, f2)->'emails')::text);
  delete from public.prelistings where id = c3;
  -- a draft agreement never moves: the file with one is kept, and where neither can go it says why
  insert into public.agreements (address, property_id, answers) values ('24 Rbdb Rd, Rbvale, Dunedin', f2, '{"pBed": "5", "pBath": "9"}') returning id into ag;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f1::text then j->'a' else j->'b' end)->'keep';
  CHECK(j2->>'ok' = 'false' and j2->>'why' = 'The other one has a draft agreement, so that one must be kept' and j->>'stop' = '', 'the file with the draft must be kept: ' || (j2->>'why') || (j->>'stop'));
  j2 := public.agent_home_double_join(f1, f2, j->>'seen'); CHECK(j2->>'state' = 'changed' and (select property_id from public.agreements where id = ag) = f2, 'and the database holds to it');
  update public.properties set stage = 'signed' where id = f1;
  j := public.agent_double_get('home', f1, f2); CHECK(j->>'stop' like 'These two can''t be joined. To keep the first: %', 'neither can go: it says why, both ways: ' || (j->>'stop'));
  -- the kept person's own stop covers the same number arriving under another kind
  insert into public.crm_contacts (display_name) values ('Lee Rbdb') returning id into c3; insert into public.crm_contacts (display_name) values ('Lee Rbdb') returning id into c4;
  insert into public.crm_contact_methods (contact_id, kind, value, opted_out_at) values (c3, 'phone', '021 000 0888', now()); insert into public.crm_contact_methods (contact_id, kind, value) values (c4, 'mobile', '021 000 0888');
  j := public.agent_double_get('person', c3, c4); j2 := public.agent_person_double_join(c3, c4, j->>'seen');
  CHECK(j2->>'state' = 'joined' and (select count(*) = 2 and bool_and(m.opted_out_at is not null) from public.crm_contact_methods m where m.contact_id = c3), 'a stop on the one kept covers the number both ways it is written');
  -- 083's one rule, for two people no question links: they said yes on the one kept, and stopped emails at an address on the one that goes
  insert into public.crm_contacts (display_name, marketing_consent, consent_source, consent_at) values ('Jay Rbdb', 'opted_in', 'Sign-up', now() - interval '9 days') returning id into c3; insert into public.crm_contacts (display_name) values ('Jay Rbdb') returning id into c4;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c3, 'mobile', '021 000 0889'), (c4, 'mobile', '021 000 0889'); insert into public.crm_contact_methods (contact_id, kind, value, opted_out_at) values (c4, 'email', 'rbdb.jay@example.com', now() - interval '1 day');
  -- and a row on the one that goes that still asks him to split a name
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c4, 'lawyer_link', gen_random_uuid(), 'name', 'This name looks like more than one person (Jay and Kay). Split it into one record each.', null) returning id into lk;
  j := public.agent_double_get('person', c3, c4); CHECK(j::text ~ 'said no to emails from you, so that stays a no', 'the page says the no stays: ' || left(j::text, 900));
  j2 := public.agent_person_double_join(c3, c4, j->>'seen');
  CHECK(j2->>'state' = 'joined' and (select x.marketing_consent = 'opted_out' and x.consent_source like 'From the record joined on %: no to emails at rbdb.jay@example.com' from public.crm_contacts x where x.id = c3), 'a no at an address on the one that went wins over a yes here');
  CHECK((select count(*) from public.crm_contact_changes x where x.contact_id = c3 and x.what = 'consent' and x.label like 'Emails from you: Yes to No%') = 1, 'once in their history');
  CHECK((select x.contact_id = c3 and x.doubt like 'This name looks like more than one person%' and x.doubt_contact_id is null and x.resolved_at is null from public.person_links x where x.id = lk), 'a name to split is still asked about');
  -- a goal's question whether the two are one, when the row for them on that goal is taken first: answered by the join, never left asking about themself
  insert into public.crm_contacts (display_name) values ('Kay Rbdb') returning id into c3; insert into public.crm_contacts (display_name) values ('Kay Rbdb') returning id into c4;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c3, 'mobile', '021 000 0890'), (c4, 'mobile', '021 000 0890');
  insert into public.leads (kind, place) values ('buyer', 'Rbvale') returning id into u; update public.leads set contact_id = c4 where id = u; perform public.lead_people_put(u, c4, 'buyer', true);
  delete from public.person_links x where x.contact_id = c4;
  insert into public.person_links (contact_id, source, source_id, matched_by, created_at) select c4, 'lead_person', x.id, 'new', now() - interval '1 minute' from public.lead_people x where x.lead_id = u and x.contact_id = c4;
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (c4, 'lead', u, 'name', 'Same phone number', c3) returning id into lk;
  j := public.agent_double_get('person', c3, c4); j2 := public.agent_person_double_join(c3, c4, j->>'seen');
  CHECK(j2->>'state' = 'joined' and (select x.contact_id = c3 and x.doubt is null and x.doubt_contact_id is null and x.resolved_at is not null from public.person_links x where x.id = lk), 'the question on their goal is answered by the join');
  end;
  -- formal: the one that goes must be one he could remove
  insert into public.properties (address, stage) values ('20 Rbdb Road, Rbvale, Dunedin', 'signed') returning id into f1; insert into public.properties (address) values ('20 Rbdb Rd, Rbvale, Dunedin') returning id into f2;
  insert into public.property_people (property_id, position, legal_name, email) values (f2, 1, 'Kim Rbdb', 'rb-db-kim@example.com') returning id into pp;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f2::text then j->'a' else j->'b' end)->'keep';
  CHECK(j->>'stop' = '' and j2->>'ok' = 'false' and j2->>'why' = 'This file has been through signing (the other one), so that one must be kept', 'a signed home must be kept: ' || (j2->>'why'));
  j2 := public.agent_home_double_join(f2, f1, j->>'seen'); CHECK(j2->>'state' = 'changed' and not public.property_is_removed(f1), 'the database holds to it');
  j2 := public.agent_home_double_join(f1, f2, j->>'seen'); CHECK(j2->>'state' = 'joined' and (select role = 'contact' and property_id = f1 from public.property_people where id = pp), 'the right way round, and a person joins a signed file as a contact');
  insert into public.properties (address, stage) values ('20 Rbdb Rd, Rbvale, Dunedin', 'live') returning id into f2; j := public.agent_double_get('home', f1, f2);
  CHECK(j->>'stop' like 'These two can''t be joined, because both have something signed or sent.%' and public.agent_home_double_join(f1, f2, j->>'seen')->>'state' = 'changed', 'both signed: refused either way');
  -- a goal's place that isn't a file: the file is kept; two places can be joined
  insert into public.properties (address) values ('22 Rbdb Road, Rbvale, Dunedin') returning id into f1;
  perform set_config('app.lead_make', 'on', true); insert into public.properties (address, profile_only) values ('22 Rbdb Rd, Rbvale, Dunedin', true) returning id into f2; perform set_config('app.lead_make', 'off', true);
  insert into public.leads (kind, place, property_id) values ('seller', '22 Rbdb Rd', f2) returning id into g1;
  j := public.agent_double_get('home', f1, f2); j2 := (case when j->'a'->>'id' = f2::text then j->'a' else j->'b' end)->'keep'; CHECK(j2->>'ok' = 'false' and j2->>'why' like 'The other one is a property file%', 'a file beside a goal''s place: the file is kept');
  j2 := public.agent_home_double_join(f1, f2, j->>'seen'); CHECK(j2->>'state' = 'joined' and (select property_id from public.leads where id = g1) = f1 and public.property_is_removed(f2), 'the goal moves to the file');

  -- ═══ goals ═══
  insert into public.properties (address) values ('30 Rbdb Road, Rbvale, Dunedin') returning id into f1;
  insert into public.leads (kind, place, property_id, notes, said, came_from) values ('seller', '30 Rbdb Road', f1, 'Kept.', 'Might sell', 'Rbbook') returning id into g1; insert into public.leads (kind, place, property_id, notes, said, link, lockedon_added_at) values ('seller', '30 Rbdb Road', f1, 'Wants a quick sale.', 'Will sell', 'https://example.com/rb', now()) returning id into g2;
  update public.leads set contact_id = c3 where id in (g1, g2); perform public.lead_people_put(g1, c3, 'owner', true); perform public.lead_people_put(g2, c3, 'owner', true); perform public.lead_people_put(g2, c4, 'family', false);
  CHECK((select d.why from public.doubles_pairs() d where d.kind = 'goal' and g1 in (d.a, d.b)) = 'Same person, same home', 'two open goals of one kind, one person, one home');
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'no_reply' where id = g2; CHECK(not exists (select 1 from public.doubles_pairs() d where g1 in (d.a, d.b)), 'a closed goal beside an open one is not a double');
  update public.leads set status = 'open', closed_at = null, closed_reason = null where id = g2;
  insert into public.leads (kind, place, contact_id) values ('buyer', 'Rbvale', c3) returning id into g3; insert into public.leads (kind, place, contact_id) values ('buyer', 'Rbtown', c3) returning id into g4;
  CHECK(not exists (select 1 from public.doubles_pairs() d where g3 in (d.a, d.b) or g4 in (d.a, d.b)), 'buying in two places is two goals, and buying is not selling');
  insert into public.crm_tasks (title, lead_id, due_at) values ('RB kept step', g1, now()), ('RB other step', g2, timestamptz '2027-01-03 12:00+13'); insert into public.crm_tasks (title, lead_id, done_at) values ('RB done step', g2, now());
  insert into public.crm_communications (channel, summary) values ('call', 'RB goal') returning id into m1; insert into public.crm_communication_links (communication_id, lead_id, contact_id, role) values (m1, g2, c3, 'about');
  insert into public.crm_profiles (contact_id, profile_type, motivation, source, lead_id) values (c3, 'seller', 'Downsizing', 'lead', g2); insert into public.property_notes (prop_key, body, audience, created_by, lead_id) values ('rb-db-key', 'RB home note', 'private', 'rb', g2);
  j := public.agent_double_get('goal', g1, g2); j2 := (case when j->'a'->>'id' = g1::text then j->'a' else j->'b' end)->'keep';
  CHECK(j2->'moves' @> '["the notes", "1 note about the home", "1 call or visit", "1 step done", "1 more person", "what they want"]'::jsonb and exists (select 1 from jsonb_array_elements_text(j2->'stays') s where s like 'Both have a next step.%'), 'what moves with a goal: ' || (j2->'moves')::text);
  j2 := public.agent_goal_double_join(g1, g2, j->>'seen'); CHECK(j2->>'state' = 'joined', 'the goals are joined: ' || j2::text);
  select * into r from public.leads where id = g1;
  CHECK(r.status = 'open' and r.said = 'Might sell' and r.link = 'https://example.com/rb' and r.notes like 'Kept.%From the goal joined on%next step RB other step, due 3 Jan 2027; what was said: Will sell; its notes: Wants a quick sale.%', 'the kept goal keeps its own, with the rest in dated notes: ' || r.notes);
  CHECK((select count(*) from public.crm_tasks where lead_id = g1 and done_at is null) = 1 and exists (select 1 from public.crm_tasks where lead_id = g1 and title = 'RB done step') and (select lead_id from public.crm_communication_links where communication_id = m1) = g1 and (select lead_id from public.crm_profiles where motivation = 'Downsizing') = g1 and (select lead_id from public.property_notes where prop_key = 'rb-db-key') = g1, 'steps, calls, wants and notes move');
  CHECK((select count(*) from public.lead_people where lead_id = g1) = 2 and (select contact_id from public.lead_people where lead_id = g1 and connect_first) = c3, 'the other person joins it, and who to connect with first stays');
  select * into r from public.leads where id = g2;
  CHECK(r.status = 'closed' and r.closed_reason = 'joined' and r.closed_at is not null and r.joined->>'to' = g1::text and r.joined->'kept_before'->>'notes' = 'Kept.' and jsonb_array_length(r.joined->'moved'->'crm_tasks.lead_id') = 2 and r.contact_id = c3, 'the other closes as joined, holding what moved');
  REFUSED(perform public.agent_lead_reopen(g2), 'This goal was joined to another one, so it stays closed', 'opening a joined goal');
  REFUSED(perform public.agent_lead_close(g1, 'joined', ''), 'Choose why', 'closing a goal as joined by hand');
  -- two people joined, each with the same goal, are asked about next
  insert into public.crm_contacts (display_name) values ('Pat Rbdb') returning id into u; insert into public.crm_property_links (contact_id, property_id, role) values (u, f1, 'owner'), (c3, f1, 'owner') on conflict do nothing;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '30 Rbdb Road', f1, u) returning id into g4;
  j := public.agent_double_get('person', c3, u); j2 := public.agent_person_double_join(c3, u, j->>'seen'); CHECK(j2->>'state' = 'joined' and exists (select 1 from public.doubles_pairs() d where d.kind = 'goal' and g1 in (d.a, d.b) and g4 in (d.a, d.b)), 'joining two people brings their two goals up as a pair');

  -- ═══ what the jobs ahead of this one add: buyer plans (085), area reports (086), appraisals shared or withdrawn (092) ═══
  insert into public.properties (address) values ('50 Rbdb Road, Rbton') returning id into h1; insert into public.properties (address) values ('50 Rbdb Rd, Rbton') returning id into h2;
  insert into public.crm_contacts (display_name) values ('Kit Rbdb') returning id into c4; insert into public.crm_contacts (display_name) values ('Kit Rbdb') returning id into u;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c4, 'mobile', '021 000 0951'), (u, 'mobile', '021 000 0951');
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '50 Rbdb Rd', h2, u) returning id into g1;
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '50 Rbdb Road', h1, c4) returning id into g2;
  insert into public.area_reports (kind, own_listing, contact_id, lead_id, property_id, started_from, for_name, typed, gave, subject, status, slug, token_hash, sent_at, sent_how)
    values ('seller', false, u, g1, h2, 'lead', 'Kit', '{bedrooms}', '{"floor_m2": 90}', '{"address":"50 Rbdb Rd, Rbton","bedrooms":3,"floor_m2":90}', 'sent', 'rbton', repeat('ab', 32), now() - interval '2 days', 'text') returning id into d1;
  perform public.area_report_mark(g1); update public.crm_contacts set last_contacted_at = now() - interval '20 days' where id = c4; update public.crm_contacts set last_contacted_at = (select sent_at from public.area_reports where id = d1) where id = u;
  perform public.agent_buyers_save(h2, 0, gen_random_uuid(), '{"summary":"RB plan"}', jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'kind', 'tim', 'name', 'RB family')));
  perform public.agent_buyers_words(h2, null, 'RB a young family');
  CHECK(exists (select 1 from public.qa_answers where question_key = 'wd_in_mind' and property_id = h2 and source_ref = h2), 'the test has no words kept under the home itself');
  -- the person: their report comes with them
  j := public.agent_double_get('person', c4, u); j2 := (case when j->'a'->>'id' = c4::text then j->'a' else j->'b' end)->'keep';
  CHECK(j2->>'ok' = 'true' and j2->'moves' @> '["1 area report"]', 'an area report is not said for a person: ' || j2::text);
  j := public.agent_person_double_join(c4, u, j->>'seen'); CHECK(j->>'state' = 'joined' and (select contact_id from public.area_reports where id = d1) = c4, 'a person''s area report does not move: ' || j::text);
  -- the home with the buyer plan is the one kept, unless both have one
  j := public.agent_double_get('home', h1, h2); j2 := (case when j->'a'->>'id' = h1::text then j->'a' else j->'b' end)->'keep';
  CHECK(j->>'stop' = '' and j2->>'ok' = 'false' and j2->>'why' like 'The other one has a buyer plan%', 'a home with a buyer plan could go: ' || j::text);
  j2 := public.agent_home_double_join(h1, h2, j->>'seen'); CHECK(j2->>'state' = 'changed', 'a home with a buyer plan was joined away');
  perform public.agent_buyers_save(h1, 0, gen_random_uuid(), '{"summary":"RB kept plan"}', '[]');
  j := public.agent_double_get('home', h1, h2); j2 := (case when j->'a'->>'id' = h1::text then j->'a' else j->'b' end)->'keep';
  CHECK(j2->>'ok' = 'true' and j2->'stays' @> '["Both have a buyer plan. The other one''s stays on the file in Removed."]' and j2->'moves' @> '["1 area report"]', 'both with a buyer plan: ' || j2::text);
  perform public.agent_buyers_save(h2, 1, gen_random_uuid(), '{"summary":"RB plan again"}', '[]');
  CHECK(public.agent_home_double_join(h1, h2, j->>'seen')->>'state' = 'changed', 'a buyer plan changed since he looked is not seen');
  j := public.agent_double_get('home', h1, h2); j2 := public.agent_home_double_join(h1, h2, j->>'seen'); CHECK(j2->>'state' = 'joined', 'two homes with buyer plans are not joined: ' || j2::text);
  CHECK((select summary from public.buyer_plans where property_id = h1) = 'RB kept plan' and (select summary from public.buyer_plans where property_id = h2) = 'RB plan again' and (select count(*) from public.buyer_profiles where property_id = h2) = 1, 'a buyer plan moved or was lost');
  select * into r from public.area_reports where id = d1;
  CHECK(r.property_id = h1 and r.gave = '{}'::jsonb and r.typed = '{bedrooms}' and r.subject->>'address' = '50 Rbdb Rd, Rbton' and r.status = 'sent', 'a home''s area report is not moved as a save would move it');
  CHECK(public.agent_buyers_get(h1)->'words'->0->>'text' = 'RB a young family', 'who they had in mind is lost from the home kept: ' || (public.agent_buyers_get(h1)->'words')::text);
  -- the goal: its report and "Prospective seller"
  CHECK((select prospective_seller_at from public.leads where id = g1) is not null and (select prospective_seller_at from public.leads where id = g2) is null, 'the test has no prospective seller');
  j := public.agent_double_get('goal', g2, g1); j2 := (case when j->'a'->>'id' = g2::text then j->'a' else j->'b' end)->'keep';
  CHECK(j2->'moves' @> '["1 area report"]', 'an area report is not said for a goal: ' || j2::text);
  j2 := public.agent_goal_double_join(g2, g1, j->>'seen');
  CHECK(j2->>'state' = 'joined' and (select lead_id from public.area_reports where id = d1) = g2 and (select prospective_seller_at from public.leads where id = g2) = r.sent_at and (select prospective_seller_at from public.leads where id = g1) is null, 'a goal''s area report, or its standing, does not move: ' || j2::text);
  -- and Tim can still work it from where it landed
  j := public.agent_area_report_sent(d1, 'text', false);
  CHECK((select status from public.area_reports where id = d1) = 'ready' and (select prospective_seller_at from public.leads where id = g2) is null, 'a moved report cannot be taken back as not sent: ' || j::text);
  CHECK((select last_contacted_at from public.crm_contacts where id = c4) = now() - interval '20 days', 'taking a send back after a join loses the last contact');
  -- who they had in mind, written under a person on both files, a person who moves, and a First visit: seen on the home kept each time
  insert into public.properties (address) values ('60 Rbdb Road, Rbton') returning id into h3; insert into public.properties (address) values ('60 Rbdb Rd, Rbton') returning id into h4;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (h3, 1, 'Jo Rbdb', 'rb-db-jo@example.com', 'owner', 'agent') returning id into pp;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (h4, 1, 'Jo Rbdb', 'rb-db-jo@example.com', 'owner', 'agent') returning id into pp2;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (h4, 2, 'Lee Rbdb', '', 'contact', 'agent') returning id into pp3;
  v1 := gen_random_uuid(); v2 := gen_random_uuid(); insert into public.first_visits (id, property_id, started_from, created_by) values (v1, h3, 'address', 'rb-db-agent@example.com'), (v2, h4, 'address', 'rb-db-agent@example.com');
  insert into public.first_visit_people (id, first_visit_id, property_person_id) values (gen_random_uuid(), v2, pp3);
  perform public.agent_buyers_words(h4, pp2, 'RB for Jo'); perform public.agent_buyers_words(h4, pp3, 'RB for Lee'); perform public.agent_buyers_words(h4, null, 'RB for the home');
  CHECK((select count(distinct source_ref) from public.qa_answers where property_id = h4 and question_key = 'wd_in_mind' and source_ref not in (h4, pp3)) = 3, 'the test''s words are not where 085 keeps them');
  j := public.agent_double_get('home', h3, h4); j2 := public.agent_home_double_join(h3, h4, j->>'seen');
  select string_agg((e->>'text') || case when e->>'person' = pp::text then '=Jo' when e->>'person' = pp3::text then '=Lee' when e->>'person' is null then '=home' else '=?' end, ', ' order by e->>'text') into x from jsonb_array_elements(public.agent_buyers_get(h3)->'words') e;
  CHECK(j2->>'state' = 'joined' and x = 'RB for Jo=Jo, RB for Lee=Lee, RB for the home=home', 'who they had in mind, after a join: ' || coalesce(x, 'nothing'));

  -- both had a call, then a report sent: joined, then both sends taken back, the later call is the last contact again
  insert into public.crm_contacts (display_name, last_contacted_at) values ('Ash Rbdb', now() - interval '2 days') returning id into c4; insert into public.crm_contacts (display_name, last_contacted_at) values ('Ash Rbdb', now() - interval '5 days') returning id into u;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c4, 'mobile', '021 000 0952'), (u, 'mobile', '021 000 0952');
  insert into public.area_reports (kind, own_listing, contact_id, started_from, status, slug, token_hash, sent_at, sent_how, sent_prev) values
    ('buyer', false, c4, 'person', 'sent', 'rbton', repeat('01', 32), now() - interval '2 days', 'text', now() - interval '10 days') returning id into d1;
  insert into public.area_reports (kind, own_listing, contact_id, started_from, status, slug, token_hash, sent_at, sent_how, sent_prev) values
    ('buyer', false, u, 'person', 'sent', 'rbton', repeat('02', 32), now() - interval '5 days', 'text', now() - interval '30 days') returning id into d2;
  j := public.agent_double_get('person', c4, u); j2 := public.agent_person_double_join(c4, u, j->>'seen'); perform public.agent_area_report_sent(d1, 'text', false); perform public.agent_area_report_sent(d2, 'text', false);
  CHECK(j2->>'state' = 'joined' and (select last_contacted_at from public.crm_contacts where id = c4) = now() - interval '10 days', 'two sends taken back after a join lose the later call: ' || (select last_contacted_at from public.crm_contacts where id = c4)::text);
  -- older words beneath newer ones, for one person: the newer are the ones shown
  insert into public.properties (address) values ('70 Rbdb Road, Rbton') returning id into h3; insert into public.properties (address) values ('70 Rbdb Rd, Rbton') returning id into h4;
  insert into public.property_people (property_id, position, legal_name, email, role, source) values (h4, 1, 'Max Rbdb', 'rb-db-max@example.com', 'owner', 'agent') returning id into pp;
  insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor, answered_at) values ('wd_in_mind', h4, '"RB old words"', 'tim', pp, false, now() - interval '9 days');
  v1 := gen_random_uuid(); m1 := gen_random_uuid(); v2 := gen_random_uuid(); insert into public.first_visits (id, property_id, started_from, created_by) values (v1, h4, 'address', 'rb-db-agent@example.com'), (v2, h3, 'address', 'rb-db-agent@example.com');
  insert into public.first_visit_people (id, first_visit_id, property_person_id) values (m1, v1, pp); insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor, answered_at) values ('wd_in_mind', h4, '"RB new words"', 'first_visit', m1, false, now());
  j := public.agent_double_get('home', h3, h4); j2 := public.agent_home_double_join(h3, h4, j->>'seen');
  CHECK(j2->>'state' = 'joined' and public.agent_buyers_get(h3)->'words'->0->>'text' = 'RB new words' and jsonb_array_length(public.agent_buyers_get(h3)->'words') = 1, 'older words won: ' || (public.agent_buyers_get(h3)->'words')::text);

  -- joined, given newer words at its own First visit, then joined into a third home: the newer words show, and nothing clashes
  select x.id into pp2 from public.property_people x where x.property_id = h3 and x.role <> 'former'; m2 := gen_random_uuid(); insert into public.first_visit_people (id, first_visit_id, property_person_id) values (m2, v2, pp2);
  insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor, answered_at) values ('wd_in_mind', h3, '"RB newest words"', 'first_visit', m2, false, now() + interval '1 minute');
  insert into public.properties (address) values ('70 Rbdb Road') returning id into h5; insert into public.first_visits (id, property_id, started_from, created_by) values (gen_random_uuid(), h5, 'address', 'rb-db-agent@example.com');
  j := public.agent_double_get('home', h5, h3); j2 := public.agent_home_double_join(h5, h3, j->>'seen');
  CHECK(j2->>'state' = 'joined' and public.agent_buyers_get(h5)->'words'->0->>'text' = 'RB newest words' and jsonb_array_length(public.agent_buyers_get(h5)->'words') = 1, 'words after a second join: ' || coalesce(public.agent_buyers_get(h5)->'words', '[]')::text);
  -- three sends between two people, joined and all taken back: the first call is the last contact again
  insert into public.crm_contacts (display_name, last_contacted_at) values ('Bay Rbdb', now() - interval '1 day') returning id into c4; insert into public.crm_contacts (display_name, last_contacted_at) values ('Bay Rbdb', now() - interval '2 days') returning id into u;
  insert into public.crm_contact_methods (contact_id, kind, value) values (c4, 'mobile', '021 000 0953'), (u, 'mobile', '021 000 0953');
  insert into public.area_reports (kind, own_listing, contact_id, started_from, status, slug, token_hash, sent_at, sent_how, sent_prev) values
    ('buyer', false, c4, 'person', 'sent', 'rbton', repeat('03', 32), now() - interval '3 days', 'text', null), ('buyer', false, u, 'person', 'sent', 'rbton', repeat('04', 32), now() - interval '2 days', 'text', now() - interval '4 days'),
    ('buyer', false, c4, 'person', 'sent', 'rbton', repeat('05', 32), now() - interval '1 day', 'text', now() - interval '3 days');
  j := public.agent_double_get('person', c4, u); j2 := public.agent_person_double_join(c4, u, j->>'seen');
  foreach x in array array['05', '03', '04'] loop perform public.agent_area_report_sent((select y.id from public.area_reports y where y.token_hash = repeat(x, 32)), 'text', false); end loop;
  CHECK(j2->>'state' = 'joined' and (select last_contacted_at from public.crm_contacts where id = c4) = now() - interval '4 days', 'three sends taken back after a join lose the first call: ' || coalesce((select last_contacted_at from public.crm_contacts where id = c4)::text, 'blank'));

  -- ═══ the whole of it: nothing sealed changed, nothing was sent ═══
  CHECK((select md5(concat_ws('|', (select string_agg(md5(t::text), '' order by t.id) from public.agreements t where t.status <> 'draft' and t.id <> ag), (select string_agg(md5(t::text), '' order by t.id) from public.signatures t),
    (select string_agg(md5(t::text), '' order by t.id) from public.appraisal_snapshots t), (select string_agg(md5(t::text), '' order by t.id) from public.aml_files t), (select string_agg(md5(t::text), '' order by t.id) from public.property_forms t)))) = sealed0, 'a signed, sent or sealed row changed');
  CHECK((select count(*) from public.email_log) = mail0, 'nothing was emailed at all');
  raise exception 'ROLLBACK %', case when bad = '' then 'all ' || n || ' checks passed' else 'PROBLEMS (' || n || ' checks): ' || bad end;
end $t$;
