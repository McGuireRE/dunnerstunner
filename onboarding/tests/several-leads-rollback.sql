-- Rollback test for migration 061 (Several leads, one contact). Run with onboarding/tests/several-leads-rollback.js, which puts the whole
-- migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. Needs 059 and 060 applied first (on
-- live they are; on the local stand-in chain: tests/leads-standin.sql, then 058, 059 and 060). The output is the exception message: values
-- in lower case; a line in CAPITALS means a value was wrong or something that should have been refused was allowed. The agent is simulated
-- with request.jwt.claims. Made-up names and addresses only ("Mary Sample", "12 Goal Road"); nothing sends email.
do $t$
declare out text := ''; r jsonb; r2 jsonb; n int; m int; ok boolean; f record; bad text := '';
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; g0 text; g1 text; with0 int; b0 jsonb; b1 jsonb;
  mary uuid; ned uuid; dev uuid; dup uuid; old uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; pid uuid; v uuid; lk uuid; pp uuid;
begin
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g0;
  select jsonb_object_agg(p.proname, md5(p.prosrc)) into b0 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname like any (array['agent_lead%', 'agent_person%', 'agent_people%', 'person_find', 'person_link']);
  -- a lead made before 061 (so the backfill is exercised even where there are none yet)
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_lead_create('{"kind":"seller","address":"1 Before Street, Kenmure, Dunedin","name":"Bea Before"}');
  select count(*) into with0 from public.leads where contact_id is not null;

  execute $mig$__MIGRATION__$mig$;

  -- every function is the file's; the five replaced from live differ only by the lines marked 061 (comment lines aside)
  for f in select * from jsonb_each_text($j$__BODIES__$j$::jsonb) loop
    if (select md5(prosrc) from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = f.key) is distinct from f.value then bad := bad || f.key || ' '; end if;
  end loop;
  if bad <> '' then out := out || 'NOT THE FILE''S: ' || bad || '; '; end if;
  for f in select * from jsonb_each_text($j$__STRIPPED__$j$::jsonb) loop
    if f.value <> (b0->>f.key) then out := out || upper(f.key) || ' CHANGED MORE THAN ITS 061 LINES; '; end if;
  end loop;
  select jsonb_object_agg(p.proname, md5(p.prosrc)) into b1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname like any (array['agent_lead%', 'agent_person%', 'agent_people%', 'person_find', 'person_link']);
  out := out || 'bodies before ' || b0::text || '; after ' || b1::text || '; ';
  if b1->>'person_find' <> b0->>'person_find' or b1->>'person_link' <> b0->>'person_link' then out := out || 'PERSON_FIND OR PERSON_LINK CHANGED; '; end if;
  -- security: definer, search path, agent check, closed to anon; the table read by Tim only
  for f in select p.proname::text key, p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname in ('agent_person_connect', 'agent_lead_people_add', 'agent_lead_people_set',
      'agent_lead_use_record', 'agent_person_archive', 'agent_person_restore', 'agent_people_archived') loop
    if not (select prosecdef and proconfig = array['search_path=public'] and prosrc like '%if not public.is_agent() then raise exception%' from pg_proc where oid = f.oid)
       or has_function_privilege('anon', f.oid, 'execute') or not has_function_privilege('authenticated', f.oid, 'execute') then out := out || upper(f.key) || ' SECURITY WRONG; '; end if;
  end loop;
  if has_function_privilege('authenticated', 'public.lead_people_put(uuid,uuid,text,boolean)', 'execute') or has_function_privilege('authenticated', 'public.lead_person_join(uuid,uuid,uuid)', 'execute') then out := out || 'A HELPER IS OPEN; '; end if;
  if has_table_privilege('authenticated', 'public.lead_people', 'insert') or has_table_privilege('anon', 'public.lead_people', 'select') or not (select relrowsecurity from pg_class where oid = 'public.lead_people'::regclass) then out := out || 'LEAD_PEOPLE IS OPEN; '; end if;
  -- the backfill: one row per lead with a person, connect first, the same person as leads.contact_id
  select count(*) into n from public.lead_people where connect_first;
  out := out || 'backfill ' || n || ' of ' || with0 || '; ';
  if n <> with0 or exists (select 1 from public.leads l where l.contact_id is not null and not exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = l.contact_id and x.connect_first)) then out := out || 'BACKFILL WRONG; '; end if;

  perform set_config('request.jwt.claims', json_build_object('email', 'owner.one@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text, true);
  begin perform public.agent_person_connect(gen_random_uuid()); out := out || 'A STRANGER CONNECTED; '; exception when others then null; end;
  begin perform public.agent_lead_people_add(gen_random_uuid(), '{}'); out := out || 'A STRANGER ADDED; '; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);

  -- 1. one person, two goals, one record; the second goal by their record, a place-only one with "Address not known yet"
  r := public.agent_lead_create('{"kind":"seller","address":"12 Goal Road, Brighton, Dunedin","name":"Mary Sample","phone":"021 555 0101"}'); l1 := (r->>'id')::uuid; mary := (r->'person'->>'contact_id')::uuid;
  n := (select count(*) from public.crm_contacts);
  r := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Mosgiel, 3 bedrooms', 'contact_id', mary)); l2 := (r->>'id')::uuid;
  r := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'contact_id', mary)); l3 := (r->>'id')::uuid;
  if (select count(*) from public.crm_contacts) <> n or (select count(*) from public.lead_people where contact_id = mary) <> 3 or (select contact_id from public.leads where id = l3) <> mary
     or (select property_id from public.leads where id = l3) is null then out := out || 'TWO GOALS MADE A SECOND PERSON: ' || r::text || '; '; end if;
  out := out || 'mary goals ' || (select count(*) from public.lead_people where contact_id = mary) || '; ';
  -- closing one leaves the others open; a touch from one shows on the others and once on the person
  perform public.agent_lead_close(l3, 'other', '');
  perform public.agent_lead_touch(l1, '{"channel":"call","summary":"Left a message"}');
  if jsonb_array_length(public.agent_lead_get(l2)->'touches') <> 1 or jsonb_array_length(public.agent_person_get(mary)->'touches') <> 1
     or (select status from public.leads where id = l2) <> 'open' then out := out || 'A TOUCH DOES NOT SHOW ON EVERY GOAL; '; end if;
  if jsonb_array_length(public.agent_person_get(mary)->'goals') <> 3 or (public.agent_person_get(mary)->'goals'->2->>'id')::uuid <> l3 then out := out || 'GOALS NOT LISTED OPEN FIRST; '; end if;

  -- 2. working together: three people with parts; connect first moves; connecting one leaves the others leads
  r := public.agent_lead_people_add(l1, '{"name":"Ned Neighbour","phone":"021 555 0102","part":"neighbour"}'); ned := (r->>'contact_id')::uuid;
  r := public.agent_lead_people_add(l1, '{"name":"Dev Builder","part":"developer"}'); dev := (r->>'contact_id')::uuid;
  perform public.agent_lead_people_set(l1, mary, '{"part":"co_owner"}');
  if (select count(*) from public.lead_people where lead_id = l1) <> 3 or (select part from public.lead_people where lead_id = l1 and contact_id = mary) <> 'co_owner' then out := out || 'PARTS WRONG; '; end if;
  begin perform public.agent_lead_people_set(l1, mary, '{"remove":true}'); out := out || 'THE PERSON TO CONNECT FIRST WAS TAKEN OFF; '; exception when others then null; end;
  perform public.agent_lead_people_set(l1, ned, '{"connect_first":true}');
  if (select contact_id from public.leads where id = l1) <> ned or (select count(*) from public.lead_people where lead_id = l1 and connect_first) <> 1
     or (select contact_id from public.person_links where source = 'lead' and source_id = l1) <> ned then out := out || 'CONNECT FIRST DID NOT MOVE; '; end if;
  perform public.agent_lead_people_set(l1, mary, '{"connect_first":true}');
  r := public.agent_person_connect(mary);
  if (select relationship from public.crm_contacts where id = mary) <> 'contact' or (select relationship from public.crm_contacts where id = ned) <> 'lead'
     or (select relationship from public.crm_contacts where id = dev) <> 'lead' or (select connected_at from public.leads where id = l2) is null then out := out || 'CONNECTING ONE CONNECTED OTHERS OR MISSED A GOAL; '; end if;
  out := out || 'connect mary: ned ' || (select relationship from public.crm_contacts where id = ned) || ', dev ' || (select relationship from public.crm_contacts where id = dev) || '; ';
  -- the old button: only the person to connect with first, even with another owner added the old way
  r := public.agent_lead_create('{"kind":"seller","address":"4 Together Lane, Kenmure, Dunedin","name":"Olive Owner"}'); l4 := (r->>'id')::uuid;
  r := public.agent_lead_person(l4, '{"as":"owner","name":"Otto Owner"}');
  if (select part from public.lead_people where lead_id = l4 and contact_id = (r->>'contact_id')::uuid) <> 'co_owner' then out := out || 'ANOTHER OWNER IS NOT ON THE LEAD; '; end if;
  perform public.agent_lead_connect(l4);
  if (select relationship from public.crm_contacts where id = (r->>'contact_id')::uuid) <> 'lead' then out := out || 'AGENT_LEAD_CONNECT STILL CONNECTS THE OTHER OWNER; '; end if;
  -- the First visit files that other owner by their existing record (item b)
  select property_id into pid from public.leads where id = l4; v := gen_random_uuid();
  perform public.agent_fv_start(v, pid, null, 'address', null, now());
  n := (select count(*) from public.crm_contacts);
  perform public.agent_fv_person(v, gen_random_uuid(), 'Otto Owner', '', '', true, null, true);
  if (select count(*) from public.crm_contacts) <> n or not exists (select 1 from public.property_people where property_id = pid and contact_id = (r->>'contact_id')::uuid) then out := out || 'THE FIRST VISIT MADE A SECOND RECORD FOR ANOTHER OWNER; '; end if;
  if jsonb_array_length(public.agent_lead_people_for(pid)) < 2 then out := out || 'FROM YOUR LEAD MISSES SOMEONE; '; end if;

  -- 3. "Same person?": same name and number raises a doubt and joins nothing; "Same person" moves the goal, step and touch
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Dora Double', 'other', 'unknown') returning id into old;
  insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (old, 'mobile', '021 555 0199', true, 'tim');
  r := public.agent_lead_create('{"kind":"seller","place":"Behind Ross Creek","name":"Dora Double","phone":"0215550199"}'); dup := (r->'person'->>'contact_id')::uuid;
  if dup = old or (r->'person'->>'doubt_contact')::uuid is distinct from old then out := out || 'NO DOUBT RAISED: ' || r::text || '; '; end if;
  perform public.agent_lead_step((r->>'id')::uuid, '{"title":"Call Dora","due_on":"2026-12-10"}');
  perform public.agent_lead_touch((r->>'id')::uuid, '{"channel":"call"}');
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve(lk, true);
  if (select contact_id from public.leads where id = (r->>'id')::uuid) <> old or not exists (select 1 from public.lead_people where lead_id = (r->>'id')::uuid and contact_id = old)
     or exists (select 1 from public.crm_tasks where lead_id = (r->>'id')::uuid and contact_id = dup) or exists (select 1 from public.crm_communication_links where lead_id = (r->>'id')::uuid and contact_id = dup)
     or (select archived_at from public.crm_contacts where id = dup) is null then out := out || 'SAME PERSON LEFT SOMETHING ON THE DUPLICATE; '; end if;
  out := out || 'same person: ' || (select count(*) from public.lead_people where contact_id = old) || ' goal, duplicate archived ' || ((select archived_at from public.crm_contacts where id = dup) is not null) || '; ';
  r := public.agent_lead_create('{"kind":"buyer","place":"Roslyn","name":"Dora Double","phone":"021 555 0199"}'); dup := (r->'person'->>'contact_id')::uuid;
  select id into lk from public.person_links where source = 'lead' and source_id = (r->>'id')::uuid;
  perform public.agent_person_link_resolve(lk, false);
  if (select doubt from public.person_links where id = lk) is not null or (select archived_at from public.crm_contacts where id = dup) is not null or dup = old then out := out || 'SOMEONE ELSE DID NOT KEEP TWO PEOPLE; '; end if;

  -- 4. "Use that record": a place on someone's profile at the address typed on a place-only goal
  perform public.agent_contact_owns(ned, '{"address":"30 Record Street, Mosgiel, Dunedin"}');
  begin perform public.agent_lead_save(l3, '{"address":"30 Record St, Mosgiel, Dunedin"}'); out := out || 'NOT OFFERED; ';
  exception when others then if sqlerrm not like '%Use that record%' then out := out || 'USE RECORD: ' || sqlerrm || '; '; end if; end;
  select id into pid from public.properties where address = '30 Record Street, Mosgiel, Dunedin';
  perform public.agent_lead_use_record(l3, pid, '30 Record St, Mosgiel, Dunedin');
  if (select property_id from public.leads where id = l3) <> pid then out := out || 'USE THAT RECORD DID NOT MOVE THE LEAD; '; end if;
  begin perform public.agent_lead_use_record(l1, (select property_id from public.leads where id = l4), '4 Together Lane, Kenmure, Dunedin'); out := out || 'MOVED ONTO A FILE; '; exception when others then null; end;

  -- 5. archive and bring back: refused while on a file or an open goal; allowed after
  begin perform public.agent_person_archive(mary); out := out || 'ARCHIVED WITH AN OPEN GOAL; '; exception when others then null; end;
  begin perform public.agent_person_archive((r->'person'->>'contact_id')::uuid); out := out || 'ARCHIVED WITH AN OPEN GOAL (2); '; exception when others then null; end;
  perform public.agent_lead_close((r->>'id')::uuid, 'no_reply', '');
  perform public.agent_person_archive(dup);
  if (select archived_by from public.crm_contacts where id = dup) is null or jsonb_array_length(public.agent_people_archived()) < 1 then out := out || 'NOT ARCHIVED; '; end if;
  perform public.agent_person_restore(dup);
  if (select archived_at from public.crm_contacts where id = dup) is not null then out := out || 'NOT BROUGHT BACK; '; end if;
  begin perform public.agent_person_restore((select contact_id from public.person_links where source = 'lead' and resolved_at is not null limit 1)); exception when others then null; end;
  if exists (select 1 from public.crm_contacts c where c.archived_at is null and c.notes like '%Joined to another record%' and c.archived_by is null and c.status = 'archived') then out := out || 'A JOINED RECORD CAME BACK; '; end if;

  -- 6. what the live page reads is still there (fields only added)
  r := public.agent_leads()->0; r2 := public.agent_lead_get(l1);
  if not (r ?& array['id', 'kind', 'status', 'place', 'property_id', 'address', 'profile_only', 'contact_id', 'name', 'connected_at', 'lockedon_added_at', 'became_file_at', 'closed_at', 'closed_reason', 'created_at', 'updated_at', 'step', 'people', 'doubts'])
     or not (r2 ?& array['property', 'person', 'told_by_person', 'owners', 'around', 'touches', 'steps', 'place_notes', 'note_key', 'people', 'doubts'])
     or not (public.agent_person_get(mary) ?& array['id', 'name', 'methods', 'archived', 'around', 'owns', 'wants', 'touches', 'leads', 'goals']) then out := out || 'A FIELD THE LIVE PAGE READS IS GONE; '; end if;

  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig1, sigsha1 from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g1;
  out := out || 'guard ' || g1 || '; ';
  if sig1 <> sig0 or sigsha1 <> sigsha or g1 <> g0 then out := out || 'A SIGNED RECORD OR GUARD CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
