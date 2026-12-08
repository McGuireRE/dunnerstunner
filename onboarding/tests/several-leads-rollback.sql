-- Rollback test for migration 061 (Several leads, one contact). Run with onboarding/tests/several-leads-rollback.js, which puts the whole
-- migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. Needs 059 and 060 applied first (on
-- live they are; on the local stand-in chain: tests/leads-standin.sql, then 058, 059, 060 and tests/several-leads-standin.sql). The output
-- is the exception message: values in lower case; a line in CAPITALS means a value was wrong or something that should have been refused
-- was allowed. The agent is simulated with request.jwt.claims. Made-up names and addresses only ("Mary Sample", "12 Goal Road"); nothing
-- sends email.
do $t$
declare out text := ''; r jsonb; r2 jsonb; n int; f record; bad text := ''; chg text := '';
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; g0 text; g1 text; with0 int; b0 jsonb; b1 jsonb; dbt0 text; lc0 int; pc0 int; cc0 int;
  mary uuid; ned uuid; dev uuid; dup uuid; old uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; pid uuid; v uuid; lk uuid; tg uuid; otto uuid;
begin
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g0;
  select jsonb_object_agg(p.proname, md5(p.prosrc)) into b0 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname like any (array['agent_lead%', 'agent_person%', 'agent_people%', 'agent_contact_save', 'person_find', 'person_link']);
  -- the doubts that are not on leads, and the counts, before anything
  select md5(coalesce(string_agg(id::text || coalesce(doubt, '') || coalesce(doubt_contact_id::text, ''), ',' order by id), '')), count(*) into dbt0, n from public.person_links where doubt is not null and source <> 'lead';
  out := out || 'before: leads ' || (select count(*) from public.leads) || ', with a person ' || (select count(*) from public.leads where contact_id is not null) || ', people ' || (select count(*) from public.crm_contacts) || ', doubts not on leads ' || n || '; ';
  -- a lead made before 061 (so the backfill is exercised even where there are none yet); the expected figure is read from the data
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_create('{"kind":"seller","address":"1 Before Street, Kenmure, Dunedin","name":"Bea Before"}');
  select count(*) into with0 from public.leads where contact_id is not null;
  select count(*) into lc0 from public.leads; select count(*) into pc0 from public.person_links; select count(*) into cc0 from public.crm_contacts;

  execute $mig$__MIGRATION__$mig$;

  -- every function is the file's; the seven replaced from live differ only by the lines marked 061
  for f in select * from jsonb_each_text($j$__BODIES__$j$::jsonb) loop
    if (select md5(prosrc) from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = f.key) is distinct from f.value then bad := bad || f.key || ' '; end if;
  end loop;
  if bad <> '' then out := out || 'NOT THE FILE''S: ' || bad || '; '; end if;
  for f in select * from jsonb_each_text($j$__STRIPPED__$j$::jsonb) loop
    if f.value <> (b0->>f.key) then out := out || upper(f.key) || ' CHANGED MORE THAN ITS 061 LINES; '; end if;
  end loop;
  select jsonb_object_agg(p.proname, md5(p.prosrc)) into b1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname like any (array['agent_lead%', 'agent_person%', 'agent_people%', 'agent_contact_save', 'person_find', 'person_link']);
  for f in select * from jsonb_each_text(b1) loop if (b0->>f.key) is distinct from f.value then chg := chg || f.key || ' ' || coalesce(left(b0->>f.key, 8), 'new') || '>' || left(f.value, 8) || ', '; end if; end loop;
  out := out || 'changed bodies: ' || chg || '; ';
  if b1->>'person_find' <> b0->>'person_find' or b1->>'person_link' <> b0->>'person_link' then out := out || 'PERSON_FIND OR PERSON_LINK CHANGED; '; end if;
  for f in select p.proname::text key, p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname in ('agent_person_connect', 'agent_lead_people_add', 'agent_lead_people_set',
      'agent_lead_use_record', 'agent_person_archive', 'agent_person_restore', 'agent_people_archived', 'agent_lead_want') loop
    if not (select prosecdef and proconfig = array['search_path=public'] and prosrc like '%if not public.is_agent() then raise exception%' from pg_proc where oid = f.oid)
       or has_function_privilege('anon', f.oid, 'execute') or not has_function_privilege('authenticated', f.oid, 'execute') then out := out || upper(f.key) || ' SECURITY WRONG; '; end if;
  end loop;
  if has_function_privilege('authenticated', 'public.lead_people_put(uuid,uuid,text,boolean)', 'execute') or has_function_privilege('authenticated', 'public.lead_person_join(uuid,uuid,uuid)', 'execute') then out := out || 'A HELPER IS OPEN; '; end if;
  if has_table_privilege('authenticated', 'public.lead_people', 'insert') or has_table_privilege('anon', 'public.lead_people', 'select') or not (select relrowsecurity from pg_class where oid = 'public.lead_people'::regclass) then out := out || 'LEAD_PEOPLE IS OPEN; '; end if;
  -- the backfill, and the counts after applying
  select count(*) into n from public.lead_people where connect_first;
  out := out || 'backfill ' || n || ' of ' || with0 || ' (lead_people rows ' || (select count(*) from public.lead_people) || ', lead_person links ' || (select count(*) from public.person_links) - pc0 || ', leads ' || (select count(*) from public.leads) - lc0 || ' and people ' || (select count(*) from public.crm_contacts) - cc0 || ' made); ';
  if n <> with0 or (select count(*) from public.person_links) - pc0 <> with0 or exists (select 1 from public.leads l where l.contact_id is not null and not exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = l.contact_id and x.connect_first)) then out := out || 'BACKFILL WRONG; '; end if;
  if (select md5(coalesce(string_agg(id::text || coalesce(doubt, '') || coalesce(doubt_contact_id::text, ''), ',' order by id), '')) from public.person_links where doubt is not null and source <> 'lead') <> dbt0 then out := out || 'A DOUBT NOT ON A LEAD CHANGED; '; end if;

  perform set_config('request.jwt.claims', json_build_object('email', 'owner.one@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text, true);
  begin perform public.agent_person_connect(gen_random_uuid()); out := out || 'A STRANGER CONNECTED; '; exception when others then null; end;
  begin perform public.agent_lead_want(gen_random_uuid(), '{}'); out := out || 'A STRANGER SAVED A WANT; '; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);

  -- 1. one person, several goals, one record; each goal keeps its own wants (F4)
  r := public.agent_lead_create('{"kind":"seller","address":"12 Goal Road, Brighton, Dunedin","name":"Mary Sample","phone":"021 555 0101"}'); l1 := (r->>'id')::uuid; mary := (r->'person'->>'contact_id')::uuid;
  n := (select count(*) from public.crm_contacts);
  l2 := (public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Mosgiel', 'contact_id', mary))->>'id')::uuid;
  l3 := (public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Roslyn', 'contact_id', mary))->>'id')::uuid;
  if (select count(*) from public.crm_contacts) <> n or (select count(*) from public.lead_people where contact_id = mary) <> 3 then out := out || 'TWO GOALS MADE A SECOND PERSON; '; end if;
  perform public.agent_contact_save(mary, '{"want":{"type":"buyer","price_max":"500000"}}');
  perform public.agent_lead_want(l2, '{"price_max":"700000","note":"Garage"}');
  perform public.agent_lead_want(l3, '{"price_max":"900000","note":"View"}');
  perform public.agent_lead_want(l1, '{"motivation":"Downsizing"}');
  if (select price_max from public.crm_profiles where lead_id = l2) <> 700000 or (select price_max from public.crm_profiles where lead_id = l3) <> 900000
     or (select price_max from public.crm_profiles where contact_id = mary and lead_id is null) <> 500000 or (public.agent_lead_get(l1)->'want'->>'motivation') <> 'Downsizing'
     or jsonb_array_length(public.agent_person_get(mary)->'wants') <> 1 then out := out || 'A GOAL''S WANTS TOUCHED ANOTHER''S; '; end if;
  perform public.agent_contact_save(mary, '{"want":{"type":"buyer","price_max":"550000"}}');
  if (select price_max from public.crm_profiles where lead_id = l2) <> 700000 then out := out || 'THE PERSON''S WANT CHANGED A GOAL''S; '; end if;
  if exists (select 1 from public.qa_answers a where a.source = 'seller_profile' and a.property_id is not null) then out := out || 'A WANT REACHED A PROPERTY''S ANSWERS; '; end if;
  -- a touch from one goal shows on the others and once on the person
  perform public.agent_lead_close(l3, 'other', '');
  perform public.agent_lead_touch(l1, '{"channel":"call","summary":"Left a message"}');
  if jsonb_array_length(public.agent_lead_get(l2)->'touches') <> 1 or jsonb_array_length(public.agent_person_get(mary)->'touches') <> 1 then out := out || 'A TOUCH DOES NOT SHOW ON EVERY GOAL; '; end if;

  -- 2. working together; connecting a person who is not connect first leaves the goal unconnected (F5)
  ned := (public.agent_lead_people_add(l1, '{"name":"Ned Neighbour","phone":"021 555 0102","part":"neighbour"}')->>'contact_id')::uuid;
  dev := (public.agent_lead_people_add(l1, '{"name":"Dev Builder","part":"developer"}')->>'contact_id')::uuid;
  perform public.agent_person_connect(ned);
  if (select connected_at from public.leads where id = l1) is not null then out := out || 'CONNECTING NED MARKED THE SHARED GOAL CONNECTED; '; end if;
  perform public.agent_lead_touch(l1, jsonb_build_object('channel', 'door_knock', 'contact_id', ned));
  if jsonb_array_length(public.agent_lead_get(l2)->'touches') <> 1 then out := out || 'A TOUCH WITH NED SHOWS ON MARY''S OTHER GOAL; '; end if;
  perform public.agent_person_connect(mary);
  if (select relationship from public.crm_contacts where id = dev) <> 'lead' or (select connected_at from public.leads where id = l1) is null or (select connected_at from public.leads where id = l2) is null then out := out || 'CONNECT WRONG; '; end if;
  perform public.agent_lead_people_set(l1, dev, '{"connect_first":true}');
  if (select connected_at from public.leads where id = l1) is not null then out := out || 'A GOAL STAYS CONNECTED WITH A LEAD TO CONNECT FIRST; '; end if;
  perform public.agent_lead_people_set(l1, mary, '{"connect_first":true}');
  -- the old button and another owner the old way; the First visit files that owner by their record
  r := public.agent_lead_create('{"kind":"seller","address":"4 Together Lane, Kenmure, Dunedin","name":"Olive Owner"}'); l4 := (r->>'id')::uuid;
  otto := (public.agent_lead_person(l4, '{"as":"owner","name":"Otto Owner"}')->>'contact_id')::uuid;
  perform public.agent_lead_connect(l4);
  if (select relationship from public.crm_contacts where id = otto) <> 'lead' then out := out || 'AGENT_LEAD_CONNECT CONNECTS THE OTHER OWNER; '; end if;
  select property_id into pid from public.leads where id = l4; v := gen_random_uuid();
  perform public.agent_fv_start(v, pid, null, 'address', null, now());
  n := (select count(*) from public.crm_contacts);
  perform public.agent_fv_person(v, gen_random_uuid(), 'Otto Owner', '', '', true, null, true);
  if (select count(*) from public.crm_contacts) <> n or not exists (select 1 from public.property_people where property_id = pid and contact_id = otto) then out := out || 'THE FIRST VISIT MADE A SECOND RECORD FOR ANOTHER OWNER; '; end if;

  -- 3. "Same person?" (F2): same name whatever the details; a shared value with a different name; on the main path too
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Dora Double', 'other', 'unknown') returning id into old;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (old, 'email', 'dora.double@example.com', true, 'tim');
  r := public.agent_lead_create('{"kind":"seller","place":"Behind Ross Creek","name":"Dora Double","phone":"021 555 0199"}'); dup := (r->'person'->>'contact_id')::uuid;
  if dup = old or (r->'person'->>'doubt_contact')::uuid is distinct from old or (r->'person'->>'doubt') not like 'Same name as Dora Double%' then out := out || 'NO NAME DOUBT: ' || r::text || '; '; end if;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Robert Brown', 'other', 'unknown') returning id into v;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (v, 'mobile', '021 555 0300', true, 'tim');
  r2 := public.agent_lead_create('{"kind":"buyer","place":"Opoho","name":"Bob Brown","phone":"0215550300"}');
  if (r2->'person'->>'doubt') not like 'Same number as Robert Brown%' then out := out || 'NO NUMBER DOUBT: ' || r2::text || '; '; end if;
  r2 := public.agent_lead_person((public.agent_lead_create('{"kind":"buyer","place":"Waikouaiti"}')->>'id')::uuid, '{"as":"main","name":"Ned Neighbour"}');
  if r2->>'doubt' is null then out := out || 'NO DOUBT ON THE MAIN PATH; '; end if;
  -- "Same person" carries everything typed on the duplicate (F1): partners, wants, notes, tags
  perform public.agent_lead_person((r->>'id')::uuid, '{"as":"partner","name":"Pat Partner"}');
  perform public.agent_contact_save(dup, '{"notes":"Met at the school gate","want":{"type":"seller","motivation":"Moving north"}}');
  insert into public.crm_tags (name) values ('Practice tag') returning id into tg; insert into public.crm_contact_tags (contact_id, tag_id) values (dup, tg);
  perform public.agent_lead_step((r->>'id')::uuid, '{"title":"Call Dora","due_on":"2026-12-10"}');
  perform public.agent_lead_touch((r->>'id')::uuid, '{"channel":"call"}');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve(lk, true);
  if (select contact_id from public.leads where id = (r->>'id')::uuid) <> old or exists (select 1 from public.crm_tasks where contact_id = dup) or exists (select 1 from public.crm_communication_links where contact_id = dup)
     or (select archived_at from public.crm_contacts where id = dup) is null then out := out || 'SAME PERSON LEFT THE GOAL, STEP OR TOUCH; '; end if;
  if not exists (select 1 from public.crm_relationships where from_contact_id = old and relationship = 'partner') or (select motivation from public.crm_profiles where contact_id = old and lead_id is null and profile_type = 'seller') <> 'Moving north'
     or (select notes from public.crm_contacts where id = old) not like '%Met at the school gate%' or not exists (select 1 from public.crm_contact_tags where contact_id = old and tag_id = tg)
     or (public.agent_person_get(dup)->'joined_to'->>'id')::uuid is distinct from old then out := out || 'SAME PERSON LOST SOMETHING TYPED: ' || coalesce((select notes from public.crm_contacts where id = old), '') || '; '; end if;
  out := out || 'same person: partner, want, notes, tag carried; ';
  -- (R1) never refused: both hold a seller want of their own and the goal has its own too: joined, and the duplicate's want is written
  -- into the kept person's notes in plain words; (R5) a relationship between the two stays on the archived record
  r := public.agent_lead_create('{"kind":"seller","place":"Pine Hill","name":"Dora Double","phone":"021 555 0298"}'); dup := (r->'person'->>'contact_id')::uuid;
  perform public.agent_contact_save(dup, '{"want":{"type":"seller","motivation":"Other plans","price_expectation":"640000"}}'); perform public.agent_lead_want((r->>'id')::uuid, '{"motivation":"Goal plan"}');
  insert into public.crm_relationships (from_contact_id, to_contact_id, relationship) values (dup, old, 'family');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid;
  begin perform public.agent_person_link_resolve(lk, true); exception when others then out := out || 'SAME PERSON REFUSED: ' || sqlerrm || '; '; end;
  if (select archived_at from public.crm_contacts where id = dup) is null or (select notes from public.crm_contacts where id = old) not like '%From the record joined on %, what they want as a seller: motivation Other plans; price hopes $640,000.%'
     or (select notes from public.crm_contacts where id = old) like '%Dora Double%' or (select motivation from public.crm_profiles where lead_id = (r->>'id')::uuid) <> 'Goal plan' then out := out || 'R1 WANT NOT WRITTEN OUT: ' || coalesce((select notes from public.crm_contacts where id = old), '') || '; '; end if;
  if exists (select 1 from jsonb_array_elements(public.agent_person_get(old)->'around') x where (x->>'other_id')::uuid in (dup, old)) then out := out || 'THE KEPT PERSON IS IN THEIR OWN PEOPLE AROUND THEM; '; end if;
  -- (R2) "Same person" onto a record already a contact: the goal is connected; (R4) the date is the day they became one
  update public.crm_contacts set relationship = 'contact', contact_since = '2026-10-01T00:00:00Z' where id = old;
  r := public.agent_lead_create('{"kind":"buyer","place":"Saint Clair","name":"Dora Double","phone":"021 555 0297"}');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve(lk, true);
  if (select connected_at from public.leads where id = (r->>'id')::uuid) is distinct from '2026-10-01T00:00:00Z'::timestamptz then out := out || 'R2 A GOAL JOINED ONTO A CONTACT IS NOT CONNECTED; '; end if;
  v := (public.agent_lead_create(jsonb_build_object('kind', 'seller', 'contact_id', old))->>'id')::uuid;
  if (select connected_at from public.leads where id = v) is null then out := out || 'R2 ADD A GOAL FOR A CONTACT IS NOT CONNECTED; '; end if;
  v := (public.agent_lead_create('{"kind":"buyer","place":"Corstorphine"}')->>'id')::uuid; perform public.agent_lead_person(v, jsonb_build_object('as', 'main', 'contact_id', old));
  if (select connected_at from public.leads where id = v) is null then out := out || 'R2 THE MAIN PATH TO A CONTACT IS NOT CONNECTED; '; end if;
  perform public.agent_lead_people_add(v, '{"name":"Lia Lead","part":"co_buyer"}');
  perform public.agent_lead_people_set(v, (select contact_id from public.lead_people where lead_id = v and not connect_first), '{"connect_first":true}');
  if (select connected_at from public.leads where id = v) is not null then out := out || 'R4 CONNECT FIRST TO A LEAD LEFT IT CONNECTED; '; end if;
  perform public.agent_lead_people_set(v, old, '{"connect_first":true}');
  if (select connected_at from public.leads where id = v) is distinct from '2026-10-01T00:00:00Z'::timestamptz then out := out || 'R4 THE DATE WAS LOST; '; end if;
  out := out || 'R1 joined and written out, R2 three routes connected, R4 date kept; ';
  -- (T1) a goal reopened after its person connected through another goal is connected
  r := public.agent_lead_create('{"kind":"seller","place":"Kew","name":"Tia Twogoals"}'); v := (r->'person'->>'contact_id')::uuid;
  r2 := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Kew', 'contact_id', v));
  perform public.agent_lead_close((r->>'id')::uuid, 'other', ''); perform public.agent_person_connect(v); perform public.agent_lead_reopen((r->>'id')::uuid);
  if (select connected_at from public.leads where id = (r->>'id')::uuid) is null then out := out || 'T1 A REOPENED GOAL IS NOT CONNECTED; '; end if;
  -- (T2) two long notes joined: the kept notes can be saved again unchanged or shorter, never longer
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, notes) values ('person', 'Lena Longnotes', 'other', 'unknown', repeat('a', 15000)) returning id into old;
  r := public.agent_lead_create('{"kind":"buyer","place":"Roslyn","name":"Lena Longnotes"}'); dup := (r->'person'->>'contact_id')::uuid;
  perform public.agent_contact_save(dup, jsonb_build_object('notes', repeat('b', 15000)));
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid; perform public.agent_person_link_resolve(lk, true);
  n := length((select notes from public.crm_contacts where id = old));
  begin perform public.agent_contact_save(old, jsonb_build_object('notes', (select notes from public.crm_contacts where id = old))); exception when others then out := out || 'T2 UNCHANGED LONG NOTES REFUSED: ' || sqlerrm || '; '; end;
  begin perform public.agent_contact_save(old, jsonb_build_object('notes', left((select notes from public.crm_contacts where id = old), n - 100))); exception when others then out := out || 'T2 SHORTER LONG NOTES REFUSED; '; end;
  begin perform public.agent_contact_save(old, jsonb_build_object('notes', (select notes from public.crm_contacts where id = old) || ' more')); out := out || 'T2 NOTES GREW PAST THE LIMIT; '; exception when others then if sqlerrm not like 'That is too long%' then out := out || 'T2: ' || sqlerrm || '; '; end if; end;
  if (select notes from public.crm_contacts where id = old) not like '%From the record joined on %, their notes: bbb%' then out := out || 'T2 JOINED NOTES LINE WRONG; '; end if;
  out := out || 'T1 reopened goal connected, T2 long notes saved (' || n || ' characters); ';
  -- F3: a duplicate co-owner who has another goal: their owner link at the place ends, the First visit lists each person once
  r := public.agent_lead_create('{"kind":"seller","address":"9 Twice Road, Kenmure, Dunedin","name":"Cara Coowner"}');
  r2 := public.agent_lead_people_add((r->>'id')::uuid, '{"name":"Ned Neighbour","part":"co_owner"}'); dup := (r2->>'contact_id')::uuid;
  perform public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Mosgiel', 'contact_id', dup));
  select x.id into lk from public.person_links x join public.lead_people y on y.id = x.source_id where x.source = 'lead_person' and y.lead_id = (r->>'id')::uuid and y.contact_id = dup;
  perform public.agent_person_link_resolve(lk, true);
  select property_id into pid from public.leads where id = (r->>'id')::uuid;
  if exists (select 1 from public.crm_property_links where contact_id = dup and property_id = pid and is_current) or (select archived_at from public.crm_contacts where id = dup) is not null
     or (select count(*) from jsonb_array_elements(public.agent_lead_people_for(pid)) x where x->>'name' = 'Ned Neighbour') <> 1 then out := out || 'THE DUPLICATE CO-OWNER IS STILL ON THE PLACE; '; end if;

  -- 4. "Use that record"
  perform public.agent_contact_owns(ned, '{"address":"30 Record Street, Mosgiel, Dunedin"}');
  l3 := (public.agent_lead_create(jsonb_build_object('kind', 'seller', 'contact_id', mary))->>'id')::uuid;
  begin perform public.agent_lead_save(l3, '{"address":"30 Record St, Mosgiel, Dunedin"}'); out := out || 'NOT OFFERED; ';
  exception when others then if sqlerrm not like '%Use that record%' then out := out || 'USE RECORD: ' || sqlerrm || '; '; end if; end;
  select id into pid from public.properties where address = '30 Record Street, Mosgiel, Dunedin';
  perform public.agent_lead_use_record(l3, pid, '30 Record St, Mosgiel, Dunedin');
  if (select property_id from public.leads where id = l3) <> pid then out := out || 'USE THAT RECORD DID NOT MOVE THE LEAD; '; end if;
  begin perform public.agent_lead_use_record(l1, (select property_id from public.leads where id = l4), '4 Together Lane, Kenmure, Dunedin'); out := out || 'MOVED ONTO A FILE; '; exception when others then null; end;

  -- 5. archive and bring back, and the edges (F6)
  begin perform public.agent_person_archive(mary); out := out || 'ARCHIVED WITH AN OPEN GOAL; '; exception when others then null; end;
  r := public.agent_lead_create('{"kind":"buyer","place":"Liberton","name":"Gina Gone"}'); v := (r->'person'->>'contact_id')::uuid;
  perform public.agent_lead_person(l2, jsonb_build_object('as', 'told_by', 'contact_id', v));
  perform public.agent_lead_close((r->>'id')::uuid, 'no_reply', '');
  begin perform public.agent_person_archive(v); out := out || 'ARCHIVED WHO TOLD YOU ABOUT AN OPEN LEAD; '; exception when others then null; end;
  update public.leads set told_by_contact_id = null where id = l2;
  perform public.agent_person_archive(v);
  begin perform public.agent_lead_reopen((r->>'id')::uuid); out := out || 'REOPENED WITH AN ARCHIVED PERSON; '; exception when others then if sqlerrm <> 'Bring Gina Gone back from Archived first' then out := out || 'REOPEN: ' || sqlerrm || '; '; end if; end;
  perform public.agent_person_restore(v); perform public.agent_lead_reopen((r->>'id')::uuid);
  begin perform public.agent_person_restore(old); out := out || 'NOT ARCHIVED BROUGHT BACK; '; exception when others then null; end;

  -- 6. what the live page reads is still there (fields only added)
  r := public.agent_leads()->0; r2 := public.agent_lead_get(l1);
  if not (r ?& array['id', 'kind', 'status', 'place', 'property_id', 'address', 'profile_only', 'contact_id', 'name', 'connected_at', 'lockedon_added_at', 'became_file_at', 'closed_at', 'closed_reason', 'created_at', 'updated_at', 'step', 'people', 'doubts'])
     or not (r2 ?& array['property', 'person', 'told_by_person', 'owners', 'around', 'touches', 'steps', 'place_notes', 'note_key', 'people', 'doubts', 'want'])
     or not (public.agent_person_get(mary) ?& array['id', 'name', 'methods', 'archived', 'around', 'owns', 'wants', 'touches', 'leads', 'goals']) then out := out || 'A FIELD THE LIVE PAGE READS IS GONE; '; end if;

  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig1, sigsha1 from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g1;
  -- the doubts that were there before, not on leads, are exactly as they were
  if (select md5(coalesce(string_agg(id::text || coalesce(doubt, '') || coalesce(doubt_contact_id::text, ''), ',' order by id), '')) from public.person_links
       where doubt is not null and source not in ('lead', 'lead_person') and created_at < now()) is distinct from dbt0 then out := out || 'A DOUBT NOT ON A LEAD CHANGED (END); '; end if;
  out := out || 'doubts not on leads untouched; guard ' || g1 || '; ';
  if sig1 <> sig0 or sigsha1 <> sigsha or g1 <> g0 then out := out || 'A SIGNED RECORD OR GUARD CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
