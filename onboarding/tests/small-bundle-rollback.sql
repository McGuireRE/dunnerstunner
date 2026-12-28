-- Rollback test for migration 112 (the contact card, the reminder's words, and "Same person" keeping "I've connected"). Run with
-- onboarding/tests/small-bundle-rollback.js, which puts the migration inside the block, runs the checks and then raises, which undoes it all.
-- The answer is the message: "ok" and a count, or "WRONG" and what failed. Made-up people only (Rbsb names, example.com emails, 021 000 numbers).
-- Nothing sends an email or a text.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n int := 0; f text; r jsonb; x text; agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated', 'aal', 'aal2')::text;
  stranger text := '{"email":"rbsb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated","aal":"aal2"}';
  names text[] := array['lead_person_join', 'person_join_take', 'double_plan', 'agent_site_profile_save', 'report_look']; base jsonb; now0 jsonb; pub jsonb; prof jsonb; keep jsonb;
  k uuid; d uuid; lk uuid; ld uuid; l2 uuid; l3 uuid; ln uuid; day timestamptz := date_trunc('day', now()) - interval '40 days'; day2 timestamptz := date_trunc('day', now()) - interval '10 days'; i int := 0; c public.crm_contacts;
begin
  base := jsonb_build_object('people', (select md5(coalesce(string_agg(to_jsonb(q)::text, ',' order by q.id), '')) from public.crm_contacts q), 'goals', (select md5(coalesce(string_agg(to_jsonb(q)::text, ',' order by q.id), '')) from public.leads q),
    'fns', (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('site_card_line', 'contact_card_public') and not p.proname = any (names)),
    'acl', (select jsonb_object_agg(p.oid::regprocedure::text, coalesce(p.proacl::text, '') || p.proowner) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (names)),
    'pol', (select md5(string_agg(p::text, ',' order by p::text)) from pg_policies p where p.schemaname = 'public'), 'trg', (select md5(string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid)) from pg_trigger t where not t.tgisinternal));
  pub := public.site_profile_public(); select to_jsonb(s) into prof from public.site_profile s where s.id;
  execute $mig$__MIGRATION__$mig$;
  now0 := jsonb_build_object('people', (select md5(coalesce(string_agg(to_jsonb(q)::text, ',' order by q.id), '')) from public.crm_contacts q), 'goals', (select md5(coalesce(string_agg(to_jsonb(q)::text, ',' order by q.id), '')) from public.leads q),
    'fns', (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('site_card_line', 'contact_card_public') and not p.proname = any (names)),
    'acl', (select jsonb_object_agg(p.oid::regprocedure::text, coalesce(p.proacl::text, '') || p.proowner) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (names)),
    'pol', (select md5(string_agg(p::text, ',' order by p::text)) from pg_policies p where p.schemaname = 'public'), 'trg', (select md5(string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid)) from pg_trigger t where not t.tgisinternal));
  n := n + 1; if base <> now0 then bad := bad || 'applying it changed something else: ' || (select string_agg(e.key, ' ') from jsonb_each(base) e where now0->e.key <> e.value) || '; '; end if;

  -- ── 1. the card ──
  if to_regprocedure('public.contact_card_public()') is not null then
    n := n + 1; if public.site_profile_public() <> pub or (select to_jsonb(s) - 'role' - 'company' - 'office' - 'website' - 'facebook' from public.site_profile s where s.id) <> prof then bad := bad || 'the public profile changed; '; end if;
    n := n + 1; if (select row(role, company, office, website, facebook)::text from public.site_profile where id) <> row('Real Estate Agent', 'McGuire Real Estate', 'Ground Floor, 49 Water Street, Central Dunedin 9016', 'mcguire.co.nz', 'mcguirerealestatenz')::text then bad := bad || 'the five boxes; '; end if;
    foreach f in array array['public.contact_card_public()', 'public.site_card_line(text)'] loop
      n := n + 1; if has_function_privilege('anon', f, 'execute') or has_function_privilege('authenticated', f, 'execute') then bad := bad || f || ' is open to be called; '; end if; end loop;
    n := n + 1; if not has_function_privilege('service_role', 'public.contact_card_public()', 'execute') then bad := bad || 'the function can''t read the card; '; end if;
    perform set_config('request.jwt.claims', stranger, true);
    n := n + 1; begin perform public.agent_site_profile_save('{}'); bad := bad || 'a stranger could save; '; exception when others then if sqlerrm <> 'Agent only' then bad := bad || 'stranger: ' || sqlerrm || '; '; end if; end;
    perform set_config('request.jwt.claims', agent, true);
    keep := '{"name":"Rbsb Agent","licence":"Rbsb licence","phone":"021 000 0111","email":"rbsb@example.com","channels":[{"key":"call","on":true},{"key":"email","on":true},{"key":"whatsapp","on":true,"value":"+64210000111"}]}';
    perform public.agent_site_profile_save(keep);   -- a page from before 112
    n := n + 1; if (select office from public.site_profile where id) <> 'Ground Floor, 49 Water Street, Central Dunedin 9016' or (select company from public.site_profile where id) <> 'McGuire Real Estate' then bad := bad || 'an old page wiped the new boxes; '; end if;
    r := public.contact_card_public();
    n := n + 1; if r->>'name' <> 'Rbsb Agent' or r->>'phone' <> '021 000 0111' or r->>'email' <> 'rbsb@example.com' or r->>'role' <> 'Real Estate Agent' or not r->'channels' @> '[{"key":"whatsapp"}]' then bad := bad || 'the card: ' || r::text || '; '; end if;
    n := n + 1; if public.report_look()->'contact'->'card' <> '{"role":"Real Estate Agent","company":"McGuire Real Estate","office":true,"whatsapp":true}' then bad := bad || 'the report''s card: ' || coalesce((public.report_look()->'contact'->'card')::text, 'none') || '; '; end if;
    perform public.agent_site_profile_save(keep || jsonb_build_object('role', '  Rbsb' || chr(10) || 'role ', 'company', 'Rb & Co', 'office', '', 'website', 'https://www.example.com/me', 'facebook', 'rbsb.page'));
    n := n + 1; if (select row(role, company, office, website, facebook)::text from public.site_profile where id) <> row('Rbsb role', 'Rb & Co', '', 'https://www.example.com/me', 'rbsb.page')::text or public.report_look()->'contact'->'card'->>'office' <> 'false' then bad := bad || 'saving the boxes; '; end if;
    foreach f in array array['{"website":"javascript:alert(1)"}', '{"website":"not a website"}', '{"website":"example.com/\"x"}', '{"facebook":"a page"}', '{"facebook":"https://facebook.com/x"}', '{"facebook":"profile.php"}', '{"facebook":"people"}', '{"facebook":"www.facebook.com"}', '{"facebook":"fb.com"}', '{"facebook":"photo.php"}', '{"facebook":"..."}'] loop
      n := n + 1; begin perform public.agent_site_profile_save(keep || f::jsonb); bad := bad || 'took ' || f || '; '; exception when others then if sqlerrm not like '%does not look right' then bad := bad || f || ' said ' || sqlerrm || '; '; end if; end; end loop;
    foreach f in array array['', '  ', null] loop
      n := n + 1; begin perform public.agent_site_profile_save(keep || jsonb_build_object('facebook', f, 'website', f)); exception when others then bad := bad || 'an empty box stopped the save: ' || sqlerrm || '; '; end; if (select facebook || website from public.site_profile where id) <> '' then bad := bad || 'an empty box kept what was there; '; end if; end loop;
    foreach f in array array['role', 'company', 'office'] loop
      n := n + 1; begin perform public.agent_site_profile_save(keep || jsonb_build_object(f, repeat('x', 201))); bad := bad || 'too long ' || f || '; '; exception when others then if sqlerrm not like 'That is too long%' then bad := bad || f || ' said ' || sqlerrm || '; '; end if; end; end loop;
    perform public.agent_site_profile_save(keep || '{"channels":[{"key":"email","on":true}]}');   -- phone and WhatsApp off
    r := public.contact_card_public(); n := n + 1; if coalesce(r->>'phone', '') <> '' or r->'channels' @> '[{"key":"whatsapp"}]' or r->>'email' <> 'rbsb@example.com' then bad := bad || 'off isn''t off: ' || r::text || '; '; end if;
    perform public.agent_site_profile_save(keep || '{"channels":[]}');
    n := n + 1; if public.contact_card_public() is not null or public.report_look()->'contact'->'card' <> 'null' then bad := bad || 'a card with nothing on it; '; end if;
  end if;
  perform set_config('request.jwt.claims', agent, true);

  -- ── 3. "Same person" on a lead: each way round, from the goal and from a person on it ──
  foreach f in array array['new connected', 'new a client', 'kept connected', 'both, the new one earlier', 'neither', 'by lead_person', 'met', 'the newer one stays'] loop
    i := i + 1;
    r := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'address', i || ' Rbsb Kept Road, Dunedin', 'name', 'Rbsb Kept ' || i)); l2 := (r->>'id')::uuid; k := (r->'person'->>'contact_id')::uuid;
    r := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'address', i || ' Rbsb Second Road, Dunedin', 'name', 'Rbsb Second ' || i)); l3 := (r->>'id')::uuid; update public.leads set contact_id = k where id = l3; update public.lead_people set contact_id = k where lead_id = l3; update public.person_links set contact_id = k where source = 'lead' and source_id = l3; update public.leads set status = 'closed', closed_at = now() where id = l3;
    r := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'address', i || ' Rbsb New Road, Dunedin', 'name', 'Rbsb New ' || i)); ld := (r->>'id')::uuid; d := (r->'person'->>'contact_id')::uuid;
    if f in ('new connected', 'by lead_person', 'both, the new one earlier', 'new a client', 'met', 'the newer one stays') then perform public.agent_person_connect(d); update public.crm_contacts set contact_since = day where id = d; update public.leads set connected_at = day where contact_id = d; end if;
    if f = 'new a client' then update public.crm_contacts set relationship = 'client' where id = d; end if;
    if f in ('kept connected', 'both, the new one earlier') then perform public.agent_person_connect(k); update public.crm_contacts set contact_since = day2 where id = k; update public.leads set connected_at = day2 where contact_id = k and status = 'open'; end if;
    update public.crm_contacts set temperature = 'warming' where id = k;
    select id into lk from public.person_links where contact_id = d and (case when f = 'by lead_person' then source = 'lead_person' else source = 'lead' and source_id = ld end) limit 1;
    if lk is null and f = 'by lead_person' then insert into public.person_links (contact_id, source, source_id, matched_by) select d, 'lead_person', y.id, 'new' from public.lead_people y where y.lead_id = ld and y.contact_id = d returning id into lk; end if;
    if f = 'met' then update public.person_links set source = 'met', source_id = gen_random_uuid() where id = lk; end if;
    if lk is null then bad := bad || f || ': the test has no question to answer; '; continue; end if;
    update public.person_links set doubt = 'Same name as Rbsb Kept', doubt_contact_id = k where id = lk;
    if f = 'the newer one stays' then insert into public.person_links (contact_id, source, source_id, matched_by) values (d, 'offer_signer', gen_random_uuid(), 'new'); end if;
    begin perform public.agent_person_link_resolve(lk, true); exception when others then bad := bad || f || ' stopped: ' || sqlerrm || '; '; continue; end;
    select * into c from public.crm_contacts where id = k;
    n := n + 1; if c.relationship <> (case f when 'new a client' then 'client' when 'neither' then 'lead' else 'contact' end) then bad := bad || f || ': they are now a ' || c.relationship || '; '; end if;
    n := n + 1; if c.contact_since is distinct from (case f when 'neither' then null when 'kept connected' then day2 else day end) then bad := bad || f || ': since ' || coalesce(c.contact_since::text, 'never') || '; '; end if;
    n := n + 1; if (select count(*) from public.leads where id in (ld, l2) and contact_id = k and connected_at is not distinct from c.contact_since) <> 2 then bad := bad || f || ': a goal and its person disagree; '; end if;
    n := n + 1; if (select connected_at from public.leads where id = l3) is not null then bad := bad || f || ': a goal closed while they were a lead changed; '; end if;
    n := n + 1; if c.temperature <> 'warming' or (select archived_at is null from public.crm_contacts where id = d) <> (f = 'the newer one stays') then bad := bad || f || ': the rest of the join; '; end if;
  end loop;

  -- ── two leads, both connected once and put back since: only the earlier day moves, and a goal closed while connected keeps its own ──
  r := public.agent_lead_create('{"kind":"seller","address":"50 Rbsb Kept Road, Dunedin","name":"Rbsb Back One"}'); l2 := (r->>'id')::uuid; k := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","address":"51 Rbsb New Road, Dunedin","name":"Rbsb Back Two"}'); ld := (r->>'id')::uuid; d := (r->'person'->>'contact_id')::uuid;
  update public.crm_contacts set contact_since = day2 where id = k; update public.crm_contacts set contact_since = day where id = d; update public.leads set status = 'closed', closed_at = now(), connected_at = day2 where id = l2; update public.leads set status = 'closed', closed_at = now(), connected_at = day where id = ld;
  update public.person_links set doubt = 'Same name', doubt_contact_id = k where source = 'lead' and source_id = ld returning id into lk; perform public.agent_person_link_resolve(lk, true);
  n := n + 1; if (select relationship || contact_since::text from public.crm_contacts where id = k) is distinct from 'lead' || day::text or (select connected_at from public.leads where id = l2) is distinct from day2 or (select connected_at from public.leads where id = ld) is distinct from day then bad := bad || 'two leads: a closed goal lost its day; '; end if;
  -- ── a closed goal older than the day that comes across keeps its own ──
  r := public.agent_lead_create('{"kind":"seller","address":"52 Rbsb Kept Road, Dunedin","name":"Rbsb Early One"}'); l2 := (r->>'id')::uuid; k := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","address":"53 Rbsb New Road, Dunedin","name":"Rbsb Early Two"}'); ld := (r->>'id')::uuid; d := (r->'person'->>'contact_id')::uuid;
  update public.leads set status = 'closed', closed_at = day, connected_at = day where id = l2; perform public.agent_person_connect(d); update public.crm_contacts set contact_since = day2 where id = d;
  update public.person_links set doubt = 'Same name', doubt_contact_id = k where source = 'lead' and source_id = ld returning id into lk; perform public.agent_person_link_resolve(lk, true);
  n := n + 1; if (select relationship || contact_since::text from public.crm_contacts where id = k) is distinct from 'contact' || day2::text or (select connected_at from public.leads where id = l2) is distinct from day then bad := bad || 'an older closed goal moved; '; end if;
  -- ── the newer one's goal closed while they were a lead stays with no day, though they were connected on another since ──
  r := public.agent_lead_create('{"kind":"seller","address":"56 Rbsb Kept Road, Dunedin","name":"Rbsb Late One"}'); k := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","address":"57 Rbsb New Road, Dunedin","name":"Rbsb Late Two"}'); ld := (r->>'id')::uuid; d := (r->'person'->>'contact_id')::uuid;
  update public.leads set status = 'closed', closed_at = now() where id = ld; perform public.agent_person_connect(d); update public.crm_contacts set contact_since = day2, relationship = 'contact' where id = d;
  update public.person_links set doubt = 'Same name', doubt_contact_id = k where source = 'lead' and source_id = ld returning id into lk; perform public.agent_person_link_resolve(lk, true);
  n := n + 1; if (select relationship || contact_since::text from public.crm_contacts where id = k) is distinct from 'contact' || day2::text or (select connected_at from public.leads where id = ld) is not null then bad := bad || 'a goal closed before was given a day; '; end if;
  -- ── someone only met, a person on another's goal: the lead kept stays a lead, and their reminder stays ──
  r := public.agent_lead_create('{"kind":"seller","address":"54 Rbsb Kept Road, Dunedin","name":"Rbsb Met One"}'); l2 := (r->>'id')::uuid; k := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","address":"55 Rbsb New Road, Dunedin","name":"Rbsb Met Host"}'); ld := (r->>'id')::uuid;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent) values ('person', 'Rbsb Met Two', 'met', 'unknown') returning id into d;
  insert into public.lead_people (lead_id, contact_id, part) values (ld, d, 'owner') returning id into ln; delete from public.crm_tasks where lead_id = l2; insert into public.crm_tasks (title, due_at, lead_id, source) values ('Rbsb reminder', now() + interval '1 day', l2, 'report_trail:30');
  insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (d, 'lead_person', ln, 'new', 'Same name', k) returning id into lk; perform public.agent_person_link_resolve(lk, true);
  n := n + 1; if (select relationship from public.crm_contacts where id = k) <> 'lead' or (select connected_at from public.leads where id = l2) is not null or not exists (select 1 from public.crm_tasks where lead_id = l2 and done_at is null) then bad := bad || 'only met, and the lead is off; '; end if;

  -- ── Possible doubles: as it was ──
  r := public.agent_lead_create('{"kind":"seller","address":"60 Rbsb Kept Road, Dunedin","name":"Rbsb Twin"}'); l2 := (r->>'id')::uuid; k := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","address":"61 Rbsb New Road, Dunedin","name":"Rbsb Twin"}'); ld := (r->>'id')::uuid; d := (r->'person'->>'contact_id')::uuid;
  perform public.agent_person_connect(d); update public.crm_contacts set contact_since = day where id = d; update public.leads set connected_at = day where id = ld;
  insert into public.crm_contact_methods (contact_id, kind, value, source) select y, 'email', 'rbsb-twin@example.com', 'tim' from unnest(array[k, d]) y;
  x := public.agent_double_get('person', k, d)->>'seen'; perform public.agent_person_double_join(k, d, x);
  n := n + 1; if (select relationship || contact_since::text from public.crm_contacts where id = k) is distinct from 'contact' || day::text or (select count(*) from public.leads where id in (ld, l2) and contact_id = k and connected_at = day) <> 2 then bad := bad || 'Possible doubles: ' || (select relationship || coalesce(contact_since::text, ' never') from public.crm_contacts where id = k) || (select string_agg(coalesce(contact_id::text = k::text, false) || coalesce(connected_at::text, ' none'), ',') from public.leads where id in (ld, l2)) || '; '; end if;

  -- ── 2. what the page says about the step on the one that goes ──
  r := public.agent_lead_create('{"kind":"seller","address":"70 Rbsb Step Road, Dunedin","name":"Rbsb Step"}'); l2 := (r->>'id')::uuid; k := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","address":"71 Rbsb Step Road, Dunedin","name":"Rbsb Other"}'); ld := (r->>'id')::uuid;
  delete from public.crm_tasks where lead_id in (l2, ld);
  insert into public.crm_tasks (title, due_at, lead_id, source) values ('Rbsb kept step', now() + interval '1 day', l2, 'tim');
  foreach f in array array['report_trail:30', 'tim'] loop
    delete from public.crm_tasks where lead_id = ld; insert into public.crm_tasks (title, due_at, lead_id, source) values ('Rbsb other step', now() + interval '2 days', ld, f);
    select string_agg(s, ' | ') into x from jsonb_array_elements_text(public.double_plan('goal', l2, ld)->'stays') s where s like 'Both have a next step%';
    n := n + 1; if x is distinct from (case when f = 'tim' then 'Both have a next step. The one you keep stays, and the other goes in the notes.' else 'Both have a next step. The one you keep stays. The other is an automatic reminder, so it is ticked off.' end) then bad := bad || f || ' says: ' || coalesce(x, 'nothing') || '; '; end if;
  end loop;
  raise exception '%', case when bad = '' then 'ok, ' || n || ' checks' else 'WRONG of ' || n || ': ' || bad end;
end $t$;
