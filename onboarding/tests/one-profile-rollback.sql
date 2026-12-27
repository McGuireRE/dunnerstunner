-- Rollback test for migrations 105 (one profile) and 106 (the circle and header pictures). Run with onboarding/tests/one-profile-rollback.js, which
-- puts both migrations inside the block, runs the checks and then raises, which undoes it all. Needs 099 and 082 applied first (locally:
-- tests/one-profile-build.sh makes op_tpl). The answer is the message: "ok" and a count; anything after "WRONG" is a check that failed.
-- Made-up people only (Rbop names, example.com emails, 021 000 numbers). Nothing sends email or texts; a row in storage.objects stands in for a file.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n int := 0; r jsonb; r2 jsonb; x text; i int; js text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rbop-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  sha text := repeat('ab', 32); base jsonb; after0 jsonb;
  l1 uuid; l2 uuid; l3 uuid; p1 uuid; p2 uuid; mere uuid; sam uuid; ana uuid; kept uuid; dup uuid; s1 uuid; s2 uuid; t1 uuid; t2 uuid; t3 uuid; f uuid; pf uuid;
  k uuid[] := array(select gen_random_uuid() from generate_series(1, 8)); d uuid[] := '{}'; dd3 uuid[]; kk3 uuid[]; clip uuid := gen_random_uuid(); dd uuid; upd timestamptz;
begin
  -- what must be exactly as it was once both are applied
  base := jsonb_build_object('contacts', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.crm_contacts c), 'homes', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.properties c),
    'docs', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.property_documents c), 'leads', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.leads c),
    'fns', (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('double_known', 'agent_people_cards')),
    'pol', (select md5(string_agg(p::text, ',' order by p::text)) from pg_policies p where p.schemaname = 'public'), 'trg', (select md5(string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid)) from pg_trigger t where not t.tgisinternal));
  x := (select max(oid)::text from pg_proc); upd := null;
  execute $mig$__MIGRATION__$mig$;
  after0 := jsonb_build_object('contacts', (select md5(coalesce(string_agg((to_jsonb(c) - 'picture_look')::text, ',' order by c.id), '')) from public.crm_contacts c), 'homes', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.properties c),
    'docs', (select md5(coalesce(string_agg((to_jsonb(c) - 'video_path' - 'video_mime' - 'video_bytes')::text, ',' order by c.id), '')) from public.property_documents c), 'leads', (select md5(coalesce(string_agg(to_jsonb(c)::text, ',' order by c.id), '')) from public.leads c),
    'fns', (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.oid <= x::oid and p.proname not in ('double_known', 'agent_people_cards')),
    'pol', (select md5(string_agg(p::text, ',' order by p::text)) from pg_policies p where p.schemaname = 'public'), 'trg', (select md5(string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid)) from pg_trigger t where not t.tgisinternal and t.tgname not in ('guard_photo_video', 'person_card_look')));
  n := n + 1; if base <> after0 then bad := bad || 'applying it changed something already there: ' || (select string_agg(e.key, ' ') from jsonb_each(base) e where after0->e.key <> e.value) || '; '; end if;
  -- who may call what
  n := n + 1; select string_agg(p.proname, ' ') into x from pg_proc p where p.oid in ('public.property_people_all(uuid)'::regprocedure, 'public.home_pics(uuid)'::regprocedure, 'public.person_pics(uuid)'::regprocedure, 'public.person_circle(uuid)'::regprocedure, 'public.person_pic_homes(uuid)'::regprocedure,
      'public.home_pic_fits(uuid,uuid)'::regprocedure, 'public.pic_json(uuid,jsonb,boolean)'::regprocedure, 'public.pic_clip_json(uuid,jsonb)'::regprocedure, 'public.guard_photo_video()'::regprocedure, 'public.person_card_look()'::regprocedure) and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'));
  if x is not null then bad := bad || 'open to be called: ' || x || '; '; end if;
  n := n + 1; select string_agg(p.proname, ' ') into x from pg_proc p where p.proname in ('agent_person_reach', 'agent_person_signups', 'agent_person_lead', 'agent_home_profile', 'agent_home_cards', 'agent_photo_video', 'agent_profile_pics', 'agent_profile_picture', 'agent_profile_circles', 'agent_profile_kept') and (has_function_privilege('anon', p.oid, 'execute') or not has_function_privilege('authenticated', p.oid, 'execute'));
  if x is not null then bad := bad || 'grants: ' || x || '; '; end if;
  perform set_config('request.jwt.claims', stranger, true);
  for js in select unnest(array['select public.agent_person_signups(gen_random_uuid())', 'select public.agent_person_lead(gen_random_uuid())', 'select public.agent_home_profile(gen_random_uuid())', 'select public.agent_home_cards()', 'select public.agent_photo_video(gen_random_uuid(), ''x'')',
      'select public.agent_profile_pics(gen_random_uuid(), null)', 'select public.agent_profile_picture(gen_random_uuid(), null, ''circle'', ''{}'')', 'select public.agent_profile_circles()', 'select public.agent_profile_kept(''home'', gen_random_uuid())']) loop
    n := n + 1; begin execute js; bad := bad || 'a stranger could: ' || js || '; '; exception when others then if sqlerrm <> 'Agent only' then bad := bad || js || ' said ' || sqlerrm || '; '; end if; end;
  end loop;
  perform set_config('request.jwt.claims', agent, true);
  -- the people cards' goals say why they closed, once, and nothing else about that function moved
  n := n + 1; select pg_get_functiondef('public.agent_people_cards()'::regprocedure) into x;
  if (length(x) - length(replace(x, '''closed_reason'', l.closed_reason,', ''))) <> length('''closed_reason'', l.closed_reason,') then bad := bad || 'closed_reason on the people cards; '; end if;
  -- what 097 must know about: every new pointer at a person, home or goal is on its list
  if to_regprocedure('public.double_known(text)') is not null then
    n := n + 1; select string_agg(c.relname || '.' || a.attname, ' ') into x from pg_constraint q join pg_class c on c.oid = q.conrelid join pg_attribute a on a.attrelid = c.oid and a.attnum = any (q.conkey) where q.contype = 'f' and c.relname in ('home_looks', 'crm_contacts', 'property_documents')
      and q.confrelid = 'public.properties'::regclass and not exists (select 1 from public.double_known('home') z where z.col = c.relname || '.' || a.attname);
    if x is not null then bad := bad || 'double_known doesn''t know ' || x || '; '; end if;
  end if;
  -- the video bucket: private, videos only, Tim only
  if exists (select 1 from storage.buckets) then n := n + 1; if (select public or file_size_limit <> 52428800 or allowed_mime_types <> array['video/mp4', 'video/webm', 'video/quicktime'] from storage.buckets where id = 'profile-video') then bad := bad || 'the video bucket; '; end if; end if;
  if not (select relrowsecurity from pg_class where oid = 'storage.objects'::regclass) then execute 'alter table storage.objects enable row level security'; execute 'grant usage on schema storage to authenticated'; execute 'grant select, insert on storage.objects to authenticated'; end if;
  x := 'people/' || gen_random_uuid() || '/photos/' || gen_random_uuid() || '.mp4';
  foreach js in array array[agent, stranger] loop
    perform set_config('request.jwt.claims', js, true); set local role authenticated; n := n + 3;
    begin insert into storage.objects (bucket_id, name, metadata) values ('profile-video', case when js = agent then x else replace(x, 'people', 'properties') end, '{"mimetype":"video/mp4","size":5}'); if js = stranger then bad := bad || 'a stranger filed a video; '; end if;
    exception when others then if js = agent then bad := bad || 'Tim can''t file a video: ' || sqlerrm || '; '; end if; end;
    begin insert into storage.objects (bucket_id, name, metadata) values ('profile-video', 'elsewhere/' || x, '{"mimetype":"video/mp4","size":5}'); bad := bad || 'a video filed anywhere; '; exception when others then null; end;
    if (select count(*) from storage.objects where bucket_id = 'profile-video') <> (case when js = agent then 1 else 0 end) then bad := bad || 'who sees videos; '; end if;
    begin perform 1 from public.home_looks; bad := bad || 'home_looks can be read; '; exception when insufficient_privilege then null; end;
    reset role;
  end loop;
  perform set_config('request.jwt.claims', agent, true);

  -- ── the people and homes: Mere and Sam own 1; Mere also buys; Ana owns a home with only a description ──
  r := public.agent_lead_create('{"kind":"seller","address":"1 Rbop Street, Kenmure, Dunedin","name":"Mere Rbop","phone":"021 000 7001"}'); l1 := (r->>'id')::uuid; mere := (r->'person'->>'contact_id')::uuid;
  select property_id into p1 from public.leads where id = l1;
  sam := (public.agent_lead_people_add(l1, '{"name":"Sam Rbop","phone":"021 000 7002","part":"owner"}')->>'contact_id')::uuid;
  l2 := (public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Mornington', 'contact_id', mere))->>'id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","place":"Rbop villa by the park","name":"Ana Rbop"}'); l3 := (r->>'id')::uuid; ana := (r->'person'->>'contact_id')::uuid;
  select property_id into p2 from public.leads where id = l3;

  -- ── 105: sign-ups go with the person who made them ──
  insert into public.report_signups (token_hash, first_name, last_name, email, mobile, mobile_norm, consent, via, net_hash, contact_id, lead_id, way_in) values (md5('rbop1') || md5('a'), 'Mere', 'Rbop', 'mere.rbop@example.com', '021 000 7001', '0210007001', false, 'online', repeat('c', 64), mere, l1, 'texts_page') returning id into s1;
  insert into public.report_signups (token_hash, first_name, last_name, email, mobile, mobile_norm, consent, via, net_hash, contact_id, lead_id, way_in) values (md5('rbop2') || md5('b'), 'Sam', 'Rbop', 'sam.rbop@example.com', '021 000 7002', '0210007002', false, 'online', repeat('d', 64), sam, l1, 'texts_page') returning id into s2;
  r := public.agent_person_signups(mere); n := n + 1; if jsonb_array_length(r) <> 1 or r->0->>'id' <> s1::text or r->0->>'lead_id' <> l1::text then bad := bad || 'Mere''s sign-ups ' || r::text || '; '; end if;
  r := public.agent_person_signups(sam); n := n + 1; if jsonb_array_length(r) <> 1 or r->0->>'id' <> s2::text then bad := bad || 'Sam''s sign-ups; '; end if;
  n := n + 1; if public.agent_person_signups(ana) <> '[]'::jsonb then bad := bad || 'Ana has sign-ups; '; end if;
  -- a sign-up that still names a record joined to someone is that someone's
  insert into public.crm_contacts (display_name, relationship) values ('Rbop Old', 'lead') returning id into dup;
  update public.report_signups set contact_id = dup where id = s1; update public.crm_contacts set archived_at = now(), custom = jsonb_build_object('joined_to', mere) where id = dup;
  r := public.agent_person_signups(mere); n := n + 1; if jsonb_array_length(r) <> 1 or r->0->>'id' <> s1::text then bad := bad || 'a joined record''s sign-up is lost; '; end if;
  n := n + 1; begin perform public.agent_person_signups(dup); bad := bad || 'an archived person opened; '; exception when others then null; end;

  -- ── 105: "I've connected", and back ──
  set constraints all immediate;
  insert into public.crm_tasks (title, due_at, lead_id, contact_id, source) values ('Rbop reminder', now() + interval '3 days', l1, mere, 'report_trail:7') returning id into t1;
  insert into public.crm_tasks (title, due_at, done_at, lead_id, contact_id, source) values ('Rbop reminder done before', now() - interval '3 days', now() - interval '2 days', l1, mere, 'report_trail:1') returning id into t2;
  update public.crm_contacts set temperature = 'warming' where id = mere;
  perform public.agent_person_connect(mere);
  n := n + 1; if (select relationship from public.crm_contacts where id = mere) = 'lead' or (select done_at from public.crm_tasks where id = t1) is null then bad := bad || 'connecting didn''t (the test''s own footing); '; end if;
  r := public.agent_person_lead(mere, '{"temperature":"warming"}');
  n := n + 1; if (select (relationship, temperature, contact_since is null)::text from public.crm_contacts where id = mere) <> '(lead,warming,t)' or r->>'undone' <> 'true' then bad := bad || 'undo left them ' || (select to_jsonb(c)::text from public.crm_contacts c where id = mere) || '; '; end if;
  n := n + 1; if (select connected_at from public.leads where id = l1) is not null or (select connected_at from public.leads where id = l2) is not null then bad := bad || 'a goal still says connected; '; end if;
  n := n + 1; if (select done_at from public.crm_tasks where id = t1) is not null then bad := bad || 'the reminder didn''t come back; '; end if;
  n := n + 1; if (select done_at from public.crm_tasks where id = t2) is null then bad := bad || 'a reminder done earlier came back; '; end if;
  n := n + 1; r := public.agent_person_lead(mere); if r->>'again' <> 'true' then bad := bad || 'a second tap: ' || r::text || '; '; end if;
  n := n + 1; if (select relationship from public.crm_contacts where id = sam) <> 'lead' then bad := bad || 'Sam changed with Mere; '; end if;
  -- a contact of old, tagged by Tim himself: the day they became one stays
  perform public.agent_person_connect(sam); update public.crm_contacts set contact_since = now() - interval '40 days' where id = sam;
  r := public.agent_person_lead(sam); n := n + 1; if r->>'undone' <> 'false' or (select contact_since from public.crm_contacts where id = sam) is null then bad := bad || 'an old contact lost the day; '; end if;
  -- ... and connected again, the reminder open when he tapped comes back though they were a contact long before; one that wasn't named doesn't
  insert into public.crm_tasks (title, due_at, lead_id, contact_id, source) values ('Rbop reminder two', now() + interval '3 days', l3, ana, 'report_trail:30') returning id into t3;
  update public.crm_contacts set relationship = 'contact', contact_since = now() - interval '40 days' where id = ana; perform public.agent_person_lead(ana);
  perform public.agent_person_connect(ana); r := public.agent_person_lead(ana, '{}'); n := n + 1; if (select done_at from public.crm_tasks where id = t3) is null then bad := bad || 'a reminder nobody named came back; '; end if;
  perform public.agent_person_connect(ana); r := public.agent_person_lead(ana, jsonb_build_object('tasks', jsonb_build_array(t3, t2)));
  n := n + 1; if (select done_at from public.crm_tasks where id = t3) is not null or (select contact_since from public.crm_contacts where id = ana) is null then bad := bad || 'an old contact''s reminder didn''t come back; '; end if;
  n := n + 1; if (select done_at from public.crm_tasks where id = t2) is null then bad := bad || 'someone else''s reminder came back; '; end if;
  -- two named on one goal: the later one only
  update public.crm_tasks set done_at = now() - interval '1 hour' where id = t3; insert into public.crm_tasks (title, due_at, done_at, lead_id, contact_id, source) values ('Rbop reminder three', now(), now() - interval '2 hours', l3, ana, 'report_trail:7') returning id into f;
  perform public.agent_person_connect(ana); perform public.agent_person_lead(ana, jsonb_build_object('tasks', jsonb_build_array(t3, f))); n := n + 1; if (select string_agg(title, ',') from public.crm_tasks where lead_id = l3 and done_at is null) is distinct from 'Rbop reminder two' then bad := bad || 'two named reminders; '; end if;
  -- never while another step is open on that goal, and never one done days ago
  update public.crm_tasks set done_at = now() where id = t3; insert into public.crm_tasks (title, due_at, lead_id, contact_id) values ('Rbop own step', now() + interval '1 day', l3, ana) returning id into f;
  perform public.agent_person_connect(ana); perform public.agent_person_lead(ana, jsonb_build_object('tasks', jsonb_build_array(t3))); n := n + 1; if (select done_at from public.crm_tasks where id = t3) is null then bad := bad || 'two next steps on one goal; '; end if;
  update public.crm_tasks set done_at = now() where id = f; update public.crm_tasks set done_at = now() - interval '3 days' where id = t3;
  perform public.agent_person_connect(ana); perform public.agent_person_lead(ana, jsonb_build_object('tasks', jsonb_build_array(t3))); n := n + 1; if (select done_at from public.crm_tasks where id = t3) is null then bad := bad || 'an old reminder came back; '; end if;
  -- who can't be
  if exists (select 1 from public.agreements) or to_regclass('public.agreements') is not null then
    begin   -- on an agreement: the row goes with this inner block
      insert into public.agreements (property_id) values (p1) returning id into f; insert into public.agreement_people (agreement_id, contact_id, legal_name, position) values (f, sam, 'Sam Rbop', 1); update public.agreement_people set contact_id = sam where agreement_id = f;
      begin perform public.agent_person_lead(sam); x := 'tagged'; exception when others then x := sqlerrm; end; raise exception 'undo %', x;
    exception when others then n := n + 1; if sqlerrm <> 'undo They are on an agreement, so they stay a contact' then bad := bad || 'someone on an agreement: ' || sqlerrm || '; '; end if; end;
  end if;
  foreach x in array array['customer', 'client'] loop
    update public.crm_contacts set relationship = x where id = sam; n := n + 1;
    begin perform public.agent_person_lead(sam); bad := bad || 'a ' || x || ' became a lead; '; exception when others then if sqlerrm not like 'They are a ' || x || '%' then bad := bad || sqlerrm || '; '; end if; end;
  end loop;
  insert into public.crm_contacts (display_name, relationship) values ('Rbop Nogoal', 'contact') returning id into kept;
  n := n + 1; begin perform public.agent_person_lead(kept); bad := bad || 'tagged with no goal; '; exception when others then if sqlerrm <> 'Add a goal for them first' then bad := bad || sqlerrm || '; '; end if; end;
  update public.crm_contacts set relationship = 'contact' where id = sam;
  n := n + 1; begin perform public.agent_person_lead(sam, '{"temperature":"boiling"}'); bad := bad || 'any warmth goes; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_person_lead(dup); bad := bad || 'an archived person tagged; '; exception when others then null; end;

  -- ── 105: a home's profile ──
  insert into public.crm_property_links (contact_id, property_id, role) values (kept, p1, 'open_home_attendee');
  insert into public.crm_property_links (contact_id, property_id, role, is_current) values (ana, p1, 'enquirer', false);   -- asked once, not now
  insert into public.property_people (property_id, legal_name, position) values (p1, 'Zed Rbop Norecord', 9); update public.property_people set contact_id = null where property_id = p1 and legal_name = 'Zed Rbop Norecord'; delete from public.crm_property_links where property_id = p1 and contact_id in (select id from public.crm_contacts where display_name = 'Zed Rbop Norecord' or legal_name = 'Zed Rbop Norecord');
  r := public.agent_home_profile(p1);
  n := n + 1; if (select string_agg(e->>'name', ',') from jsonb_array_elements(r->'people') e) <> 'Mere Rbop,Zed Rbop Norecord,Sam Rbop' or not (r->'people'->0->>'connect_first')::boolean then bad := bad || 'who is on it: ' || (r->'people')::text || '; '; end if;
  n := n + 1; if jsonb_array_length(r->'goals') <> 1 or r->'goals'->0->>'id' <> l1::text or jsonb_array_length(r->'interested') <> 1 or r->'interested'->0->>'name' <> 'Rbop Nogoal' then bad := bad || 'its goals or who asked: ' || r::text || '; '; end if;
  -- an owner who has gone shows last, and not as here now; a name on a file with no record still shows
  update public.crm_property_links set is_current = false where contact_id = sam and property_id = p1; delete from public.lead_people where lead_id = l1 and contact_id = sam;
  insert into public.crm_property_links (contact_id, property_id, role, is_current) select sam, p1, 'owner', false where not exists (select 1 from public.crm_property_links where contact_id = sam and property_id = p1 and role = 'owner');
  r := public.agent_home_profile(p1); n := n + 1; if r->'people'->2->>'name' <> 'Sam Rbop' or (r->'people'->2->>'now')::boolean then bad := bad || 'a past owner: ' || (r->'people')::text || '; '; end if;
  -- the list
  r := public.agent_home_cards();
  select e into r2 from jsonb_array_elements(r) e where e->>'id' = p1::text;
  n := n + 1; if not (r2->>'listed')::boolean or r2->>'find' not like '%mere rbop%' or r2->>'find' not like '%0210007001%' or r2->>'find' not like '%1 rbop street%' then bad := bad || 'finding a home: ' || coalesce(r2->>'find', 'none') || '; '; end if;
  select e into r2 from jsonb_array_elements(r) e where e->>'id' = p2::text; n := n + 1; if r2->>'find' not like '%rbop villa by the park%' or not (r2->>'listed')::boolean then bad := bad || 'a home with only a description; '; end if;
  perform set_config('app.lead_make', 'on', true);   insert into public.properties (address, profile_only) values ('9 Rbop Lookedat Road, Dunedin', true) returning id into pf; insert into public.crm_property_links (contact_id, property_id, role) values (kept, pf, 'open_home_attendee');
  select e into r2 from jsonb_array_elements(public.agent_home_cards()) e where e->>'id' = pf::text; n := n + 1; if (r2->>'listed')::boolean then bad := bad || 'a home only looked at fills the list; '; end if;
  -- a home someone used to own isn't one of his to work on
  insert into public.crm_property_links (contact_id, property_id, role, is_current) values (kept, pf, 'owner', false); select e into r2 from jsonb_array_elements(public.agent_home_cards()) e where e->>'id' = pf::text; n := n + 1; if (r2->>'listed')::boolean then bad := bad || 'a past owner lists a home; '; end if;
  -- joined records (097): a goal joined to another is on no list, and an old address finds the one kept, twice joined too
  if exists (select 1 from pg_attribute where attrelid = 'public.leads'::regclass and attname = 'joined' and not attisdropped) then
    insert into public.leads (kind, status, property_id, contact_id, closed_at, closed_reason) values ('seller', 'closed', p1, mere, now(), 'joined') returning id into f; execute 'update public.leads set joined = jsonb_build_object(''to'', $1) where id = $2' using l1, f;
    insert into public.leads (kind, status, property_id, contact_id, closed_at, closed_reason) values ('seller', 'closed', p1, mere, now(), 'joined') returning id into dd; execute 'update public.leads set joined = jsonb_build_object(''to'', $1) where id = $2' using f, dd;
    n := n + 2; if public.agent_profile_kept('goal', dd) <> l1 or public.agent_profile_kept('goal', l1) <> l1 then bad := bad || 'a joined goal''s address; '; end if;
    if jsonb_array_length(public.agent_home_profile(p1)->'goals') <> 1 or exists (select 1 from jsonb_array_elements(public.agent_home_cards()) e, jsonb_array_elements(e->'goals') g where g->>'id' in (f::text, dd::text)) then bad := bad || 'a joined goal is listed; '; end if;
  end if;
  n := n + 2; if public.agent_profile_kept('person', dup) <> mere or public.agent_profile_kept('home', p1) <> p1 then bad := bad || 'a joined person''s address; '; end if;
  begin perform public.agent_profile_kept('cat', p1); bad := bad || 'kept, of anything; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_home_profile(gen_random_uuid()); bad := bad || 'no such home opened; '; exception when others then null; end;

  -- ── the quick buttons: never for someone who said no ──
  r := public.agent_person_reach(mere); n := n + 1; if r <> '{"ok":true,"email":true,"text_no":[]}'::jsonb then bad := bad || 'reach, nothing said: ' || r::text || '; '; end if;
  update public.crm_contacts set marketing_consent = 'opted_out' where id = mere; r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' or r->>'email' <> 'false' then bad := bad || 'reach, a no to emails: ' || r::text || '; '; end if;
  update public.crm_contacts set status = 'do_not_contact' where id = mere; r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' or r->>'email' <> 'false' then bad := bad || 'reach, do not contact: ' || r::text || '; '; end if;
  n := n + 1; begin perform public.agent_person_lead(mere, '{}'); bad := bad || 'someone marked do not contact put back on Leads; '; exception when others then if sqlerrm not like 'They are marked do not contact%' then bad := bad || 'in other words: ' || sqlerrm || '; '; end if; end;
  update public.crm_contacts set status = 'active', marketing_consent = 'unknown' where id = mere;
  dd := public.outreach_stop_put('Rbop Someone', array['Rbop Someone'], '1 Rbop Way', null, mere, null, 'Asked at the door', current_date);
  r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, a stop from Prospecting: ' || r::text || '; '; end if;
  perform public.outreach_stop_lift(array[dd]); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' then bad := bad || 'reach, the stop lifted: ' || r::text || '; '; end if;
  -- DNC put on by hand and taken off (107): nothing while it is on; off, the buttons are back though their letters stay stopped. The same mark on another
  -- name of theirs still counts
  perform public.agent_contact_dnc(mere, true); perform public.agent_outreach_sweep(); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, marked DNC: ' || r::text || '; '; end if;
  perform public.agent_contact_dnc(mere, false); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' or not exists (select 1 from public.outreach_stops s where s.contact_id = mere and s.kind = 'status' and s.lifted_at is null) then bad := bad || 'reach, DNC off, letters still stopped: ' || r::text || '; '; end if;
  update public.outreach_stops set why = 'The same person as Rbop Other, who is marked do not contact in People' where contact_id = mere and kind = 'status'; r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, marked under another name: ' || r::text || '; '; end if;
  update public.outreach_stops set lifted_at = now() where contact_id = mere and lifted_at is null; update public.crm_contacts set marketing_consent = 'unknown' where id = mere;
  -- his Undo of taking it off puts back their no, not the mark: still hidden, till he marks them and takes it off again
  perform public.agent_person_change_undo((select h.id from public.crm_contact_changes h where h.contact_id = mere and h.label like 'You took %' order by h.at desc limit 1)); update public.outreach_stops set lifted_at = now() where contact_id = mere and lifted_at is null;
  r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' or (select marketing_consent from public.crm_contacts where id = mere) <> 'opted_out' then bad := bad || 'reach, taking it off undone: ' || r::text || '; '; end if;
  perform public.agent_contact_dnc(mere, true); perform public.agent_contact_dnc(mere, false); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' then bad := bad || 'reach, marked and taken off after that: ' || r::text || '; '; end if;
  -- the same, with their own no there first; then a yes brings the buttons back, and a later no to emails alone leaves them
  update public.crm_contacts set marketing_consent = 'opted_out', consent_source = 'They told me', consent_at = now() where id = mere; perform public.agent_contact_dnc(mere, true); perform public.agent_contact_dnc(mere, false);
  perform public.agent_person_change_undo((select h.id from public.crm_contact_changes h where h.contact_id = mere and h.label like 'You took %' order by h.at desc limit 1)); update public.outreach_stops set lifted_at = now() where contact_id = mere and lifted_at is null;
  r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, undone with their own no: ' || r::text || '; '; end if;
  update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'They rang', consent_at = now() where id = mere; perform public.contact_change_put(mere, 'consent', null, 'Said yes', '{"state":"opted_out"}', '{"state":"opted_in"}');
  update public.crm_contacts set marketing_consent = 'opted_out', consent_source = 'They told me', consent_at = now() where id = mere; perform public.contact_change_put(mere, 'consent', null, 'Said no', '{"state":"opted_in"}', '{"state":"opted_out"}');
  r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' or r->>'email' <> 'false' then bad := bad || 'reach, a yes and then a no to emails: ' || r::text || '; '; end if;
  -- LockedOn's question answered "not them", and that undone: hidden, by the source of the no
  update public.crm_contacts set consent_source = public.lockedon_why(true) where id = mere; r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, a no of the mark''s come back: ' || r::text || '; '; end if;
  -- the whole way round, with their own no there first: asked, "not them", undone
  update public.crm_contacts set marketing_consent = 'opted_out', consent_source = 'They told me', consent_at = now() where id = mere;
  perform public.lockedon_close(mere, array(select (case when m.kind = 'email' then 'email|' else 'phone|' end) || m.value_norm from public.crm_contact_methods m where m.contact_id = mere and m.value_norm is not null)); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, asked about: ' || r::text || '; '; end if;
  perform public.agent_lockedon_settle((select g.id from public.lockedon_records g where g.kind = 'mark' and g.lockedon_id = mere::text), '{"same": false}'); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'true' then bad := bad || 'reach, not them: ' || r::text || '; '; end if;
  perform public.agent_person_change_undo((select h.id from public.crm_contact_changes h where h.contact_id = mere and h.label like 'You said they are not%' order by h.at desc limit 1)); r := public.agent_person_reach(mere); n := n + 1; if r->>'ok' <> 'false' then bad := bad || 'reach, not them, undone: ' || r::text || '; '; end if;
  update public.crm_contacts set marketing_consent = 'unknown', consent_source = null, consent_at = null where id = mere;
  -- a mark from before 107, with nothing behind it, wiped by archiving: their stop still says so
  insert into public.crm_contacts (display_name, status) values ('Rbop Older', 'do_not_contact') returning id into dd; perform public.agent_outreach_sweep(); perform public.agent_person_archive(dd); perform public.agent_person_restore(dd);
  r := public.agent_person_reach(dd); n := n + 1; if r->>'ok' <> 'false' or (select status from public.crm_contacts where id = dd) <> 'active' then bad := bad || 'reach, an old mark wiped by archiving: ' || r::text || '; '; end if;
  update public.outreach_stops set lifted_at = now() where contact_id = dd and lifted_at is null; r := public.agent_person_reach(dd); n := n + 1; if r->>'ok' <> 'true' then bad := bad || 'reach, and its letters let go: ' || r::text || '; '; end if;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (mere, 'mobile', '021 000 7788', 'tim') returning id into dd;
  perform public.text_stop_number(public.report_text_e164('021 000 7788'), 'tim', 'STOP'); r := public.agent_person_reach(mere); n := n + 1; if r->'text_no' <> jsonb_build_array(dd) or r->>'ok' <> 'true' then bad := bad || 'reach, a number that asked the texts to stop: ' || r::text || '; '; end if;
  -- written a way that can't be checked against the stops: no Text to it, but only for a mobile
  update public.crm_contact_methods set value = '64 21 000 7799' where id = dd; r := public.agent_person_reach(mere); n := n + 1; if r->'text_no' <> jsonb_build_array(dd) then bad := bad || 'reach, a mobile that can''t be checked: ' || r::text || '; '; end if;
  update public.crm_contact_methods set value = '+64 21 000 7799' where id = dd; r := public.agent_person_reach(mere); n := n + 1; if r->'text_no' <> '[]'::jsonb then bad := bad || 'reach, a mobile written another way: ' || r::text || '; '; end if;

  -- ── 106: pictures ──
  n := n + 1; if public.agent_profile_pics(null, p1) - 'none' <> '{"circle":null,"header":null}'::jsonb or public.agent_profile_pics(mere, null)->'header' <> 'null'::jsonb then bad := bad || 'a picture from nowhere: ' || public.agent_profile_pics(mere, null)::text || '; '; end if;
  -- three photos on the home, one of Mere, one on Ana's home, one on the looked-at home
  for i in 1 .. 6 loop
    x := case when i <= 3 then 'properties/' || p1 when i = 4 then 'people/' || mere when i = 5 then 'properties/' || p2 else 'properties/' || pf end || '/photos/' || k[i];
    insert into storage.objects (bucket_id, name, metadata) values ('property-files', x || '.jpg', '{"mimetype":"image/jpeg","size":2048}'), ('property-files', x || '.thumb.jpg', '{"mimetype":"image/jpeg","size":200}');
    r := jsonb_build_object('key', k[i], 'kind', 'Photo', 'name', i || '.jpg', 'path', x || '.jpg', 'thumb_path', x || '.thumb.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha, 'taken_at', '2026-01-0' || i || 'T10:00:00Z');
    d := d || ((case when i = 4 then public.agent_repo_add_person(mere, r) else public.agent_repo_add(case when i <= 3 then p1 when i = 5 then p2 else pf end, r) end)->>'id')::uuid;
  end loop;
  -- filed in one go, so all at one instant, when their ids decide (real ones have a time each): the home's three are named here in that order
  select array_agg(z.id order by z.id), array_agg(z.key order by z.id) into dd3, kk3 from unnest(d[1:3], k[1:3]) z(id, key); d := dd3 || d[4:6]; k := kk3 || k[4:8];
  n := n + 1; perform public.agent_profile_picture(null, p2, 'header', '{}'); if exists (select 1 from public.home_looks where property_id = p2) then bad := bad || '"Choose for me" kept an empty row; '; end if;
  r := public.agent_profile_pics(null, p1); n := n + 1; if r->'circle'->>'doc' <> d[1]::text or r->'header'->>'doc' <> d[2]::text or r->'circle'->>'auto' <> 'true' then bad := bad || 'first and second: ' || r::text || '; '; end if;
  r := public.agent_profile_pics(null, p2); n := n + 1; if r->'circle'->>'doc' <> d[5]::text or r->'header'->>'doc' <> d[5]::text then bad := bad || 'one photo does both; '; end if;
  r := public.agent_profile_pics(mere, null); n := n + 1; if r->'circle'->>'doc' <> d[4]::text or r->'header'->>'doc' <> d[2]::text or r->'header'->>'home' <> p1::text then bad := bad || 'a person''s: ' || r::text || '; '; end if;
  -- his order moves them (082 saves it with app.photo_order on)
  perform set_config('app.photo_order', 'on', true); update public.property_documents set position = 1 where id = d[3]; update public.property_documents set position = 2 where id = d[1]; perform set_config('app.photo_order', 'off', true);
  r := public.agent_profile_pics(null, p1); n := n + 1; if r->'circle'->>'doc' <> d[3]::text or r->'header'->>'doc' <> d[1]::text then bad := bad || 'his order isn''t followed; '; end if;
  -- a screenshot is only a picture if he picks it; the card's picture (063) comes before the first photo
  x := 'properties/' || p2 || '/docs/' || k[7] || '-post.png'; insert into storage.objects (bucket_id, name, metadata) values ('property-files', x, '{"mimetype":"image/png","size":2048}'), ('property-files', 'properties/' || p2 || '/docs/' || k[7] || '.thumb.jpg', '{"mimetype":"image/jpeg","size":200}');
  dd := (public.agent_repo_add(p2, jsonb_build_object('key', k[7], 'kind', 'Post or listing screenshot', 'name', 'post.png', 'path', x, 'thumb_path', 'properties/' || p2 || '/docs/' || k[7] || '.thumb.jpg', 'mime_type', 'image/png', 'size_bytes', 2048, 'sha256', sha, 'taken_at', '2020-01-01T10:00:00Z'))->>'id')::uuid;
  r := public.agent_profile_pics(null, p2); n := n + 1; if r->'circle'->>'doc' <> d[5]::text or r->'header'->>'doc' <> d[5]::text then bad := bad || 'a screenshot shows by itself; '; end if;
  perform public.agent_lead_card(l3, dd); r := public.agent_profile_pics(null, p2); n := n + 1; if r->'circle'->>'doc' <> dd::text or r->'header'->>'doc' <> d[5]::text then bad := bad || 'the card''s picture isn''t in the circle; '; end if;
  n := n + 1; begin perform public.agent_photo_video(dd, 'properties/' || p2 || '/docs/x.mp4'); bad := bad || 'a video on a screenshot; '; exception when others then if sqlerrm <> 'A video goes with its own still photo' then bad := bad || sqlerrm || '; '; end if; end; perform public.agent_lead_card(l3, null);
  -- whose home heads a person: not a past owner's, nor a neighbour's though they are the one to connect with
  n := n + 1; if public.agent_profile_pics(sam, null)->'header' <> 'null'::jsonb then bad := bad || 'a past owner''s old home heads them; '; end if;
  update public.lead_people set part = 'neighbour' where lead_id = l3 and contact_id = ana; update public.crm_property_links set is_current = false where contact_id = ana and property_id = p2; n := n + 1; if public.agent_profile_pics(ana, null)->'header' <> 'null'::jsonb then bad := bad || 'a neighbour is given the home; '; end if;
  update public.lead_people set part = 'co_owner' where lead_id = l3 and contact_id = ana; n := n + 1; if public.agent_profile_pics(ana, null)->'header'->>'home' is distinct from p2::text then bad := bad || 'a co-owner isn''t; '; end if;
  n := n + 1; if public.agent_profile_pics(null, p2)->'none' <> '{"circle":false,"header":false}'::jsonb then bad := bad || 'none, never set; '; end if;
  -- picking, moving, choosing for him, none
  r := public.agent_profile_picture(null, p1, 'circle', jsonb_build_object('doc', d[2], 'x', 20.126, 'y', 80, 'zoom', 1.5, 'rude', 'x')); n := n + 1; if r->'circle'->>'doc' <> d[2]::text or r->'circle'->>'x' <> '20.13' or r->'circle' ? 'rude' or r->'header'->>'doc' <> d[3]::text then bad := bad || 'a pick: ' || r::text || '; '; end if;
  r := public.agent_profile_picture(null, p1, 'header', '{"none":true}'); n := n + 1; if r->'header' <> 'null'::jsonb or r->'circle'->>'doc' <> d[2]::text or not (public.agent_profile_pics(null, p1)->'none'->>'header')::boolean then bad := bad || 'show none; '; end if;
  n := n + 1; if public.agent_profile_pics(mere, null)->'header' <> 'null'::jsonb then bad := bad || 'a home showing none still heads its owner; '; end if;
  r := public.agent_profile_picture(null, p1, 'header', null); r := public.agent_profile_picture(null, p1, 'circle', '{}'); n := n + 1; if (select look from public.home_looks where property_id = p1) <> '{}'::jsonb or r->'circle'->>'doc' <> d[3]::text then bad := bad || 'choose for me; '; end if;
  -- the same pick twice writes nothing
  perform public.agent_profile_picture(null, p1, 'circle', jsonb_build_object('doc', d[2])); select ctid::text into x from public.home_looks where property_id = p1; perform public.agent_profile_picture(null, p1, 'circle', jsonb_build_object('doc', d[2]));
  n := n + 1; if x <> (select ctid::text from public.home_looks where property_id = p1) then bad := bad || 'the same pick is written twice; '; end if;
  -- a removed photo stops showing, and comes back when it is restored
  update public.property_documents set archived_at = now() where id = d[2]; n := n + 1; if public.agent_profile_pics(null, p1)->'circle'->>'doc' <> d[3]::text then bad := bad || 'a removed photo still shows; '; end if;
  update public.property_documents set archived_at = null where id = d[2]; n := n + 1; if public.agent_profile_pics(null, p1)->'circle'->>'doc' <> d[2]::text then bad := bad || 'a restored pick is lost; '; end if;
  -- what can't be picked
  for r in select unnest(array[jsonb_build_object('s', 'circle', 'p', jsonb_build_object('doc', d[4])), jsonb_build_object('s', 'circle', 'p', jsonb_build_object('doc', d[5])), jsonb_build_object('s', 'circle', 'p', jsonb_build_object('doc', d[1], 'zoom', 9)), jsonb_build_object('s', 'header', 'p', jsonb_build_object('doc', d[1], 'x', -1)),
      jsonb_build_object('s', 'top', 'p', '{}'::jsonb), jsonb_build_object('s', 'circle', 'p', '{"doc":"nonsense"}'::jsonb), jsonb_build_object('s', 'header', 'p', '[]'::jsonb), jsonb_build_object('s', 'header', 'p', jsonb_build_object('clip', gen_random_uuid()))]) loop
    n := n + 1; begin perform public.agent_profile_picture(null, p1, r->>'s', r->'p'); bad := bad || 'could pick ' || r::text || '; '; exception when others then null; end;
  end loop;
  n := n + 1; begin perform public.agent_profile_picture(mere, p1, 'circle', '{}'); bad := bad || 'two profiles at once; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_profile_picture(null, null, 'circle', '{}'); bad := bad || 'no profile; '; exception when others then null; end;
  -- a person: the circle is 099's picture, with Undo; the header can be a photo of their home, never of someone else's
  r := public.agent_profile_picture(mere, null, 'circle', jsonb_build_object('doc', d[4], 'zoom', 2)); n := n + 1; if (select card_doc_id from public.crm_contacts where id = mere) is distinct from d[4] or r->'circle'->>'zoom' <> '2.00' or r->'circle'->>'auto' <> 'false' then bad := bad || 'a person''s circle: ' || r::text || '; '; end if;
  n := n + 1; select count(*) into i from public.crm_contact_changes where contact_id = mere and what = 'picture'; perform public.agent_profile_picture(mere, null, 'circle', jsonb_build_object('doc', d[4], 'zoom', 2.5)); if i <> 1 or i <> (select count(*) from public.crm_contact_changes where contact_id = mere and what = 'picture') then bad := bad || 'moving a picture fills their history; '; end if;
  r := public.agent_profile_picture(mere, null, 'circle', '{"none":true}'); n := n + 1; if r->'circle' <> 'null'::jsonb or (select card_doc_id from public.crm_contacts where id = mere) is not null then bad := bad || 'a person showing none; '; end if;
  perform public.agent_person_card(mere, d[4]); n := n + 1; if public.agent_profile_pics(mere, null)->'circle'->>'doc' <> d[4]::text or (public.agent_profile_pics(mere, null)->'none'->>'circle')::boolean then bad := bad || '"Use as their picture" doesn''t show after Show none; '; end if;
  update public.property_documents set archived_at = now() where id = d[4]; perform public.agent_profile_pics(mere, null); n := n + 1; if (public.agent_profile_pics(mere, null)->'none'->>'circle')::boolean then bad := bad || 'an old Show none came back; '; end if; update public.property_documents set archived_at = null where id = d[4];
  r := public.agent_profile_picture(mere, null, 'header', jsonb_build_object('doc', d[1])); n := n + 1; if r->'header'->>'doc' <> d[1]::text or r->'header' ? 'home' then bad := bad || 'their home''s photo as a header; '; end if;
  n := n + 1; begin perform public.agent_profile_picture(mere, null, 'header', jsonb_build_object('doc', d[5])); bad := bad || 'someone else''s home as a header; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_profile_picture(mere, null, 'circle', jsonb_build_object('doc', d[1])); bad := bad || 'a home in a person''s circle; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_profile_picture(ana, null, 'circle', jsonb_build_object('doc', d[4])); bad := bad || 'another person''s photo; '; exception when others then null; end;
  -- a clip from the Header library, header only
  js := 'clips/rbop-' || clip || '.mp4'; if to_regclass('storage.buckets') is not null then insert into storage.objects (bucket_id, name, metadata) values ('header-library', js, '{"mimetype":"video/mp4","size":9000}'); end if;
  insert into public.header_clips (id, title, path) values (clip, 'Rbop clip', js);
  r := public.agent_profile_picture(mere, null, 'header', jsonb_build_object('clip', clip, 'bright', 1.2)); n := n + 1; if r->'header'->>'clip' <> clip::text or r->'header'->>'credit' <> 'DunedinNZ' or r->'header'->>'bright' <> '1.20' then bad := bad || 'a clip: ' || r::text || '; '; end if;
  n := n + 1; begin perform public.agent_profile_picture(mere, null, 'circle', jsonb_build_object('clip', clip)); bad := bad || 'a clip in the circle; '; exception when others then null; end;

  update public.header_clips set is_default = false, archived_at = now() where id = clip; n := n + 2; if public.agent_profile_pics(mere, null)->'header'->>'clip' <> clip::text then bad := bad || 'a clip in use stopped when it was archived; '; end if;
  begin perform public.agent_profile_picture(null, p2, 'header', jsonb_build_object('clip', clip)); bad := bad || 'an archived clip picked; '; exception when others then null; end;

  -- ── 106: a video beside its photo ──
  x := 'properties/' || p1 || '/photos/' || k[1];
  n := n + 1; begin perform public.agent_photo_video(d[1], x || '.mp4'); bad := bad || 'a video not there yet; '; exception when others then if sqlerrm <> 'The video hasn''t arrived yet' then bad := bad || sqlerrm || '; '; end if; end;
  insert into storage.objects (bucket_id, name, metadata) values ('profile-video', x || '.mp4', '{"mimetype":"video/mp4","size":15000000}'), ('profile-video', x || '.webm', '{"mimetype":"video/webm","size":60000000}'), ('profile-video', 'properties/' || p1 || '/photos/' || k[3] || '.mp4', '{"mimetype":"video/mp4","size":99}');
  n := n + 1; begin perform public.agent_photo_video(d[1], 'properties/' || p1 || '/photos/' || k[3] || '.mp4'); bad := bad || 'another photo''s video; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_photo_video(d[1], x || '.webm'); bad := bad || 'a video over 50 MB; '; exception when others then if sqlerrm <> 'Videos can be up to 50 MB' then bad := bad || sqlerrm || '; '; end if; end;
  r := public.agent_photo_video(d[1], x || '.mp4'); r2 := public.agent_photo_video(d[1], x || '.mp4'); n := n + 1; if r->>'existing' <> 'false' or r2->>'existing' <> 'true' then bad := bad || 'a video sent twice; '; end if;
  n := n + 1; if (select video_mime || video_bytes from public.property_documents where id = d[1]) <> 'video/mp415000000' then bad := bad || 'its type and size; '; end if;
  r := public.agent_profile_picture(null, p1, 'header', jsonb_build_object('doc', d[1])); n := n + 1; if r->'header'->>'video' <> x || '.mp4' or r->'header'->>'video_bytes' <> '15000000' or r->'header'->>'path' <> x || '.jpg' then bad := bad || 'a video header: ' || r::text || '; '; end if;
  n := n + 1; begin update public.property_documents set video_path = null where id = d[1]; bad := bad || 'a filed video taken off; '; exception when others then null; end;
  n := n + 1; begin update public.property_documents set video_bytes = 1 where id = d[1]; bad := bad || 'a filed video''s size changed; '; exception when others then null; end;
  update public.property_documents set video_bytes = 1 where id = d[3]; n := n + 1; if (select video_bytes from public.property_documents where id = d[3]) is not null then bad := bad || 'a size with no video; '; end if;
  -- the tiles
  r := public.agent_profile_circles(); n := n + 1; if r->'people'->mere::text->>'doc' <> d[4]::text or r->'homes'->p1::text->>'doc' <> d[2]::text or r->'people' ? ana::text or r->'homes'->p2::text->>'doc' <> d[5]::text then bad := bad || 'the tiles'' circles; '; end if;
  -- Removed: a home there heads nobody, and opens for nobody
  perform public.agent_profile_picture(mere, null, 'header', null);
  update public.properties set profile_only = false where id = p1;
  insert into public.record_shelf (kind, record_id, state) values ('property', p1, 'removed') on conflict (kind, record_id) do update set state = 'removed';
  n := n + 1; if public.agent_profile_pics(mere, null)->'header' <> 'null'::jsonb or public.agent_profile_circles()->'homes' ? p1::text or exists (select 1 from jsonb_array_elements(public.agent_home_cards()) e where e->>'id' = p1::text) then bad := bad || 'a home in Removed still shows; '; end if;
  n := n + 1; begin perform public.agent_profile_picture(null, p1, 'circle', '{}'); bad := bad || 'a home in Removed changed; '; exception when others then null; end;
  n := n + 1; begin perform public.agent_home_profile(p1); bad := bad || 'a home in Removed opened; '; exception when others then null; end;
  update public.record_shelf q set kept = coalesce(q.kept, '{}'::jsonb) || jsonb_build_object('joined_to', p2) where kind = 'property' and record_id = p1; n := n + 1; if public.agent_profile_kept('home', p1) <> p2 then bad := bad || 'a joined home''s address; '; end if;
  raise exception 'ROLLBACK % checks: %', n, case when bad = '' then 'ok' else 'WRONG ' || bad end;
end $t$;
