-- Rollback test for migration 108 (every home's timeline at once, touch points, ties). Run with onboarding/tests/pipeline-time-rollback.js,
-- which puts the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing
-- is kept: no table, index, function, trigger or row.
-- Each check ends "true" when it is right; "false", or words in CAPITALS, mean something was wrong; the first line counts them.
-- Needs 099, 101, 103 and 107 applied first. On live it waits at most 3 seconds for any lock, then stops with everything as it was. Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on
-- the local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the
-- block (names Rbsomething, emails at example.com, addresses "9nnn Rbtime Street, Rbvale"), all undone by the final raise. Nothing is emailed
-- or texted. It prints true or false only: never a name, number, address or email from a real row.
do $t$
declare out text := ''; j jsonb; j2 jsonb; x text; n int; ok boolean; t text; td date;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-pt-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  tims text[] := array['agent_home_timelines', 'agent_home_ties', 'agent_home_tie'];
  inner_ text[] := array['property_owners_now', 'property_touch_people', 'property_homes_open', 'property_place_key', 'property_tie_rows', 'property_ties_move', 'property_ties_follow'];
  joins_ text[] := array['double_known', 'double_plan', 'agent_home_double_join'];   -- 097's, two of them as 107 left them and double_plan as 103 did, with lines marked 108 added (compared without their whole-line comments, which the practice run leaves out)
  held text[] := array['properties', 'leads', 'crm_contacts', 'crm_property_links', 'crm_relationships', 'crm_tasks', 'crm_communications', 'property_timelines', 'timeline_steps', 'property_people', 'agreements', 'signatures'];
  fns_before text; join_before text; trg_before text; pol_before text; before_ jsonb := '{}';
  a uuid; b uuid; c uuid; d uuid; f uuid; g uuid; la uuid; lb uuid; lc uuid; ld uuid; ca uuid; cb uuid; cc uuid; ta uuid; tie_ uuid; tie1 uuid; tie2 uuid; ev uuid; ld2 uuid; h1 uuid;
  s1 uuid; n1 uuid; n2 uuid; l1 uuid; l2 uuid; ce uuid; cz uuid; cy uuid; w1 uuid; k1 uuid; k2 uuid; o1 uuid; o2 uuid; o3 uuid; o4 uuid; lz uuid; seen text;
begin
  perform set_config('lock_timeout', '3s', true);
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)); end if;
  if to_regprocedure('public.agent_people_cards()') is null then raise exception 'STOPPED: 099 is not here, so 108 was not run'; end if;
  if to_regprocedure('public.met_person_join(uuid,uuid,uuid)') is null then raise exception 'STOPPED: 101 (Contact chips) goes live before this, so nothing was run'; end if;
  if to_regclass('public.outreach_rows') is null then raise exception 'STOPPED: 103 (Prospecting) goes live before this, so nothing was run'; end if;
  if to_regclass('public.map_points') is null then raise exception 'STOPPED: 107 (the pipeline on a map) goes live before this, so nothing was run'; end if;
  if to_regclass('public.property_ties') is not null then raise exception 'STOPPED: 108 is already applied here'; end if;

  -- ── before 108 ──
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (joins_);
  select string_agg(p.proname || ':' || regexp_replace(regexp_replace(pg_get_functiondef(p.oid), '\n\s*--[^\n]*', '', 'g'), '\s+', ' ', 'g') || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into join_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins_);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || tgenabled::text, ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  foreach t in array held loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x; before_ := before_ || jsonb_build_object(t, x);
  end loop;

  execute $mig$__MIGRATION__$mig$;
  perform set_config('lock_timeout', '3s', true);   -- (the migration has its own, 5 seconds)

  -- ── applying 108 changes nothing already here ──
  foreach t in array held loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x;
    out := out || 'no row of ' || t || ' changed: ' || (x = before_->>t) || '; ';
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (tims || inner_ || joins_);
  out := out || 'no other function, or its grants, changed: ' || (x = fns_before) || '; ';
  select string_agg(p.proname || ':' || regexp_replace(regexp_replace(pg_get_functiondef(p.oid), '\n(\s*--|[^\n]*-- 108)[^\n]*', '', 'g'), '\s+', ' ', 'g') || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins_);
  out := out || 'the three it replaces are as they were, but for lines marked 108: ' || (x = join_before) || '; ';
  out := out || 'the functions 108 makes are the ones named: ' || ((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_)) = cardinality(tims || inner_)) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || tgenabled::text, ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname not in ('touch_property_ties', 'property_ties_follow');
  out := out || 'no other trigger changed: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename <> 'property_ties';
  out := out || 'no other policy changed: ' || (x = pol_before) || '; ';
  out := out || 'Tim''s functions: definer, search path public, signed-in only: ' || (select bool_and(p.prosecdef and 'search_path=public' = any (p.proconfig) and has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims)) || '; ';
  out := out || 'the inner ones: nobody, search path public: ' || (select bool_and('search_path=public' = any (p.proconfig) and not has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (inner_)) || '; ';
  out := out || 'nothing 108 makes is open to everyone: ' || (not exists (select 1 from pg_proc p, aclexplode(p.proacl) q where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_) and q.grantee = 0)
      and (select bool_and(p.proacl is not null) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_))) || '; ';
  out := out || 'the table: row security on, read only: ' || (select c0.relrowsecurity and has_table_privilege('authenticated', c0.oid, 'SELECT') and not has_table_privilege('authenticated', c0.oid, 'INSERT') and not has_table_privilege('authenticated', c0.oid, 'UPDATE') and not has_table_privilege('authenticated', c0.oid, 'DELETE') and not has_table_privilege('anon', c0.oid, 'SELECT')
      from pg_class c0 where c0.oid = 'public.property_ties'::regclass) || '; ';
  out := out || 'nothing is tied yet: ' || (not exists (select 1 from public.property_ties)) || '; ';

  -- ── who may ask ──
  foreach x in array array['', stranger] loop
    perform set_config('request.jwt.claims', x, true); n := 0;
    begin perform public.agent_home_timelines(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_home_ties(gen_random_uuid()); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_home_tie('{"do":"add"}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    out := out || case when x = '' then 'nobody signed in' else 'someone else signed in' end || ' is refused all three: ' || (n = 3) || '; ';
  end loop;
  perform set_config('request.jwt.claims', agent, true); td := public.timeline_today();

  -- ── the rows it needs ──
  j := public.agent_lead_create('{"kind":"seller","address":"9001 Rbtime Street, Rbvale","name":"Ann Rbtimeone","email":"rb-pt-ann@example.com"}'); la := (j->>'id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","address":"9002 Rbtime Street, Rbvale","name":"Bob Rbtimetwo","email":"rb-pt-bob@example.com"}'); lb := (j->>'id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","address":"9003 Rbtime Street, Rbvale","name":"Cat Rbtimethree","email":"rb-pt-cat@example.com"}'); lc := (j->>'id')::uuid;
  j := public.agent_lead_create('{"kind":"seller","address":"9004 Rbtime Street, Rbvale"}'); ld := (j->>'id')::uuid;
  select property_id, contact_id into a, ca from public.leads where id = la; select property_id, contact_id into b, cb from public.leads where id = lb;
  select property_id, contact_id into c, cc from public.leads where id = lc; select property_id into d from public.leads where id = ld;
  insert into public.properties (address, stage, profile_only) values ('9005 Rbtime Street, Rbvale', 'signed', false) returning id into f;
  insert into public.properties (address, stage, profile_only) values ('9006 Rbtime Street, Rbvale', 'sold', false) returning id into g;
  insert into public.crm_property_links (contact_id, property_id, role) values (ca, a, 'owner'), (cb, b, 'owner'), (cc, c, 'vendor') on conflict do nothing;
  select id into ta from public.property_timelines where property_id = a and closed_at is null;
  out := out || 'a new lead has a timeline already (073): ' || (ta is not null) || '; ';

  -- ── every open home ──
  insert into public.timeline_stages (timeline_id, stage, starts_on, ends_on, start_confirmed) values (ta, 5, td + 40, td + 60, false) on conflict (timeline_id, stage) do update set starts_on = excluded.starts_on, ends_on = excluded.ends_on;
  insert into public.timeline_steps (timeline_id, stage, title, on_date) values (ta, 5, 'Rb open home', td + 44), (ta, 5, 'Rb past step', td - 3);
  insert into public.timeline_steps (timeline_id, stage, title, on_date, done_at) values (ta, 5, 'Rb done step', td + 41, now());
  perform public.agent_lead_step(la, jsonb_build_object('title', 'Rb ring Ann', 'due_on', td + 5));
  insert into public.crm_tasks (title, due_at, contact_id) values ('Rb card for Bob', (td + 6)::timestamp at time zone 'Pacific/Auckland', cb);
  insert into public.crm_tasks (title, due_at, contact_id, property_id) values ('Rb Bob at another home', (td + 7)::timestamp at time zone 'Pacific/Auckland', cb, g);
  insert into public.crm_tasks (title, due_at, property_id) values ('Rb overdue', (td - 2)::timestamp at time zone 'Pacific/Auckland', a);
  j := public.agent_home_timelines();
  select q into j2 from jsonb_array_elements(j->'homes') q where q->>'property_id' = a::text;
  out := out || 'a home has its stage, and only stages with a date: ' || (j2->>'stage' is not null and jsonb_array_length(j2->'stages') >= 1 and not exists (select 1 from jsonb_array_elements(j2->'stages') s where s->>'starts_on' is null and s->>'ends_on' is null)
      and exists (select 1 from jsonb_array_elements(j2->'stages') s where s->>'stage' = '5' and s->>'starts_on' = (td + 40)::text and s->'start_confirmed' is null)) || '; ';
  out := out || 'touch points ahead: the task and the undone step, not the past one, the done one or an overdue task: ' || ((select string_agg(q->>'title', ',' order by q->>'day') from jsonb_array_elements(j2->'touches') q) = 'Rb ring Ann,Rb open home') || '; ';
  out := out || 'a person''s own task shows at their home, one for another home does not: ' || ((select string_agg(k->>'title', ',') from jsonb_array_elements(j->'homes') q, jsonb_array_elements(q->'touches') k where q->>'property_id' = b::text) = 'Rb card for Bob') || '; ';
  out := out || 'a file at Coming to market is there, a sold one is not: ' || (exists (select 1 from jsonb_array_elements(j->'homes') q where q->>'property_id' = f::text and q->>'pk' in ('appr', 'list')) and not exists (select 1 from jsonb_array_elements(j->'homes') q where q->>'property_id' = g::text)) || '; ';
  out := out || 'the same homes as the pipeline''s own list: ' || (not exists (select 1 from public.leads l where l.kind = 'seller' and l.status = 'open' and l.became_file_at is null and not public.property_is_removed(l.property_id) and not exists (select 1 from jsonb_array_elements(j->'homes') q where q->>'property_id' = l.property_id::text))
      and not exists (select 1 from jsonb_array_elements(public.agent_pipeline()->'homes') h where not exists (select 1 from jsonb_array_elements(j->'homes') q where q->>'property_id' = h->>'property_id'))
      and jsonb_array_length(j->'homes') = (select count(distinct q->>'property_id') from jsonb_array_elements(j->'homes') q)) || '; ';
  out := out || 'the usual lengths come too: ' || (jsonb_typeof(j->'lengths') = 'object' and j->>'today' = td::text) || '; ';
  out := out || 'none of these is tied: ' || (not exists (select 1 from jsonb_array_elements(j->'ties') q where q ?| array[a::text, b::text, c::text, d::text, f::text])) || '; ';

  -- ── ties read from the records ──
  out := out || 'an owner of one interested in the other: ';
  insert into public.crm_property_links (contact_id, property_id, role, started_on) values (ca, b, 'open_home_attendee', td - 9);
  j := public.agent_home_ties(a)->'ties'; j2 := public.agent_home_ties(b)->'ties';
  out := out || (jsonb_array_length(j) = 1 and j->0->>'property_id' = b::text and j->0->'why'->0 @> jsonb_build_object('kind', 'wants', 'mine', true, 'who', 'Ann Rbtimeone', 'word', 'open_home', 'day', td - 9)
      and jsonb_array_length(j2) = 1 and j2->0->>'property_id' = a::text and j2->0->'why'->0->>'mine' = 'false') || '; ';
  out := out || 'an interest is not owning, so a task of Ann''s is not shown at the home she looked at: ' || (not exists (select 1 from jsonb_array_elements(public.agent_home_ties(b)->'tasks') q where q->>'title' = 'Rb ring Ann')) || '; ';
  update public.crm_property_links set is_current = false where contact_id = ca and property_id = b;
  out := out || 'an interest that is over ties nothing: ' || (jsonb_array_length(public.agent_home_ties(a)->'ties') = 0) || '; ';
  insert into public.crm_relationships (from_contact_id, to_contact_id, relationship) values (cb, ca, 'neighbour');
  j := public.agent_home_ties(a)->'ties';
  out := out || 'two owners linked on their records: ' || (j->0->>'property_id' = b::text and j->0->'why'->0 @> '{"kind":"people","word":"neighbour","who":"Bob Rbtimetwo","who2":"Ann Rbtimeone"}') || '; ';
  update public.crm_relationships set ended_on = td - 1 where from_contact_id = cb and to_contact_id = ca;
  out := out || 'and not once that ended: ' || (jsonb_array_length(public.agent_home_ties(a)->'ties') = 0) || '; ';
  update public.leads set told_by_contact_id = cc where id = ld;
  j := public.agent_home_ties(d)->'ties';
  out := out || 'a lead told by the owner of another: ' || (j->0->>'property_id' = c::text and j->0->'why'->0 @> '{"kind":"told","who":"Cat Rbtimethree","mine":false}') || '; ';
  insert into public.crm_property_links (contact_id, property_id, role) values (cc, f, 'owner');
  j := public.agent_home_ties(f)->'ties';
  out := out || 'one person owning both: ' || (exists (select 1 from jsonb_array_elements(j) q, jsonb_array_elements(q->'why') w where q->>'property_id' = c::text and w->>'kind' = 'owns')) || '; ';
  update public.crm_contacts set archived_at = now() where id = cc;
  out := out || 'someone archived ties nothing: ' || (jsonb_array_length(public.agent_home_ties(f)->'ties') = 0) || '; ';
  update public.crm_contacts set archived_at = null where id = cc;

  -- ── a home that has settled, and a seller with a new lead ──
  begin
    j := public.agent_lead_create('{"kind":"seller","address":"9021 Rbtime Street, Rbvale","name":"Eve Rbtimefive","email":"rb-pt-eve@example.com"}'); l1 := (j->>'id')::uuid; select property_id, contact_id into n1, ce from public.leads where id = l1;
    insert into public.properties (address, stage, profile_only) values ('9022 Rbtime Street, Rbvale', 'sold', false) returning id into s1;
    insert into public.crm_property_links (contact_id, property_id, role) values (ce, s1, 'vendor'); insert into public.property_people (property_id, contact_id, position, legal_name, role) values (s1, ce, 1, 'Eve Rbtimefive', 'owner');
    insert into public.crm_property_links (contact_id, property_id, role) values (ce, b, 'enquirer');
    out := out || 'sold but not settled is still the seller''s, so the two are tied: ' || (exists (select 1 from jsonb_array_elements(public.agent_home_ties(n1)->'ties') q, jsonb_array_elements(q->'why') w where q->>'property_id' = s1::text and w->>'kind' = 'owns')
      and exists (select 1 from jsonb_array_elements(public.agent_home_ties(b)->'ties') q where q->>'property_id' = s1::text)) || '; ';
    insert into public.crm_tasks (title, due_at, contact_id) values ('Rb Eve after settling', (td + 3)::timestamp at time zone 'Pacific/Auckland', ce);
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('call', 'out', now() - interval '1 day', 'Rb rang Eve about nothing else') returning id into w1; insert into public.crm_communication_links (communication_id, contact_id, role) values (w1, ce, 'about');
    j := public.agent_home_ties(s1);
    update public.properties set stage = 'settled' where id = s1;
    j2 := public.agent_home_ties(s1);
    out := out || 'the day it settles its page keeps the seller''s own task and call: ' || (exists (select 1 from jsonb_array_elements(j2->'tasks') q where q->>'title' = 'Rb Eve after settling') and exists (select 1 from jsonb_array_elements(j2->'made') q where q->>'summary' = 'Rb rang Eve about nothing else') and j2->'tasks' = j->'tasks' and j2->'made' = j->'made') || '; ';
    delete from public.crm_tasks where title = 'Rb Eve after settling' and contact_id = ce;
    out := out || 'once settled it is not theirs: not tied to their new lead, nor to a home they asked about: ' || (not exists (select 1 from jsonb_array_elements(public.agent_home_ties(n1)->'ties') q where q->>'property_id' = s1::text)
      and jsonb_array_length(public.agent_home_ties(s1)->'ties') = 0 and not exists (select 1 from jsonb_array_elements(public.agent_home_ties(b)->'ties') q where q->>'property_id' = s1::text)
      and exists (select 1 from jsonb_array_elements(public.agent_home_ties(b)->'ties') q where q->>'property_id' = n1::text)) || '; ';
    update public.crm_property_links set is_current = false where contact_id = ce and property_id = b;
  exception when others then out := out || 'A SETTLED HOME WENT WRONG (' || sqlerrm || '); '; end;

  -- ── whose the touch points are: an adviser on two leads, and a call that names another home ──
  begin
    j := public.agent_lead_create('{"kind":"seller","address":"9023 Rbtime Street, Rbvale","name":"Fay Rbtimesix","email":"rb-pt-fay@example.com"}'); l2 := (j->>'id')::uuid; select property_id into n2 from public.leads where id = l2;
    insert into public.crm_contacts (kind, display_name) values ('person', 'Zed Rbtimeadviser') returning id into cz; insert into public.crm_contacts (kind, display_name) values ('person', 'Yan Rbtimetogether') returning id into cy;
    perform public.lead_people_put(l1, cz, 'adviser', false), public.lead_people_put(l2, cz, 'adviser', true), public.lead_people_put(l1, cy, 'co_owner', false); update public.leads set contact_id = cz where id = l2;
    insert into public.crm_tasks (title, due_at, contact_id) values ('Rb ask the adviser', (td + 8)::timestamp at time zone 'Pacific/Auckland', cz), ('Rb ask the co-owner', (td + 9)::timestamp at time zone 'Pacific/Auckland', cy);
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('call', 'out', now() - interval '3 days', 'Rb adviser rang') returning id into w1; insert into public.crm_communication_links (communication_id, contact_id, role) values (w1, cz, 'about');
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('call', 'out', now() - interval '4 days', 'Rb co-owner rang') returning id into w1; insert into public.crm_communication_links (communication_id, contact_id, role) values (w1, cy, 'about');
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('meeting', 'out', now() - interval '5 days', 'Rb met Eve at another home') returning id into w1; insert into public.crm_communication_links (communication_id, contact_id, role) values (w1, ce, 'about'); insert into public.crm_communication_links (communication_id, property_id, role) values (w1, c, 'about');
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('call', 'out', now() - interval '6 days', 'Rb Eve about another lead') returning id into w1; insert into public.crm_communication_links (communication_id, contact_id, lead_id, role) values (w1, ce, lc, 'about');
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('call', 'out', now() - interval '7 days', 'Rb Eve about her own') returning id into w1; insert into public.crm_communication_links (communication_id, contact_id, lead_id, role) values (w1, ce, l1, 'about');
    j := public.agent_home_ties(n1); j2 := public.agent_home_ties(n2);
    out := out || 'an adviser''s own task and call are at neither home they advise on: ' || (not exists (select 1 from jsonb_array_elements((j->'tasks') || (j2->'tasks')) q where q->>'title' = 'Rb ask the adviser') and not exists (select 1 from jsonb_array_elements((j->'made') || (j2->'made')) q where q->>'summary' = 'Rb adviser rang')) || '; ';
    out := out || 'one selling together has theirs: ' || (exists (select 1 from jsonb_array_elements(j->'tasks') q where q->>'title' = 'Rb ask the co-owner') and exists (select 1 from jsonb_array_elements(j->'made') q where q->>'summary' = 'Rb co-owner rang')) || '; ';
    out := out || 'a call or visit that names another home or lead is not here, one that names this one is: ' || (not exists (select 1 from jsonb_array_elements(j->'made') q where q->>'summary' in ('Rb met Eve at another home', 'Rb Eve about another lead')) and exists (select 1 from jsonb_array_elements(j->'made') q where q->>'summary' = 'Rb Eve about her own')
      and exists (select 1 from jsonb_array_elements(public.agent_home_ties(c)->'made') q where q->>'summary' = 'Rb met Eve at another home') and exists (select 1 from jsonb_array_elements(public.agent_home_ties(c)->'made') q where q->>'summary' = 'Rb Eve about another lead')) || '; ';
    select jsonb_agg(k) into j from jsonb_array_elements(public.agent_home_timelines()->'homes') q, jsonb_array_elements(q->'touches') k;
    out := out || 'and the same on every home at once: ' || (not exists (select 1 from jsonb_array_elements(j) k where k->>'title' = 'Rb ask the adviser') and (select count(*) from jsonb_array_elements(j) k where k->>'title' = 'Rb ask the co-owner') = 1) || '; ';
  exception when others then out := out || 'WHOSE TOUCH POINTS WENT WRONG (' || sqlerrm || '); '; end;

  -- ── the colour: LockedOn's stage counts, as on the map ──
  begin
    insert into public.lockedon_records (kind, lockedon_id, status, stage, said_at, state, property_id, lead_id, came) values ('property', 'rb-pt-1', 'Rb appraised', 'appr', now() - interval '2 days', 'added', n1, l1, 'file'), ('property', 'rb-pt-2', 'Rb signed up', 'list', now() - interval '1 day', 'matched', n1, l1, 'file'), ('property', 'rb-pt-3', 'Rb appraised', 'appr', now(), 'added', n2, l2, 'file');
    j := public.agent_home_timelines()->'homes'; j2 := public.agent_pipeline();
    out := out || 'a lead LockedOn has further along has that stage''s colour: ' || ((select q->>'pk' from jsonb_array_elements(j) q where q->>'property_id' = n1::text) = 'list' and (select q->>'pk' from jsonb_array_elements(j) q where q->>'property_id' = n2::text) = 'appr' and (select q->>'pk' from jsonb_array_elements(j) q where q->>'property_id' = a::text) = 'lead') || '; ';
    out := out || 'every home''s colour is the pipeline''s own: ' || (not exists (select 1 from jsonb_array_elements(j) q where q->>'pk' is distinct from coalesce((select h->>'pk' from jsonb_array_elements(j2->'homes') h where h->>'property_id' = q->>'property_id'),
      (select coalesce(j2->'leads'->(l.id::text)->>'lo', 'lead') from public.leads l where l.property_id::text = q->>'property_id' and l.kind = 'seller' and l.status = 'open' and l.became_file_at is null order by array_position(array['list', 'appr', 'lead'], coalesce(j2->'leads'->(l.id::text)->>'lo', 'lead')) limit 1)))) || '; ';
    perform public.agent_home_tie(jsonb_build_object('do', 'add', 'property', n1, 'other', n2, 'words', 'Rb colours'));
    out := out || 'and so on a tie''s dot: ' || ((select q->>'pk' from jsonb_array_elements(public.agent_home_ties(n1)->'ties') q where q->>'property_id' = n2::text) = 'appr') || '; ';
  exception when others then out := out || 'THE COLOURS WENT WRONG (' || sqlerrm || '); '; end;

  -- ── two records at one address ──
  begin
    out := out || 'one record at an address names no other: ' || (public.agent_home_ties(n2)->'same' = '[]'::jsonb) || '; ';
    insert into public.properties (address, stage, profile_only) values ('9023 Rbtime St, Rbvale', 'appraisal', false) returning id into h1;
    insert into public.timeline_steps (timeline_id, stage, title, on_date) select t.id, 3, 'Rb second record''s step', td + 11 from public.property_timelines t where t.property_id = h1 and t.closed_at is null;
    j := public.agent_home_ties(n2)->'same'; j2 := public.agent_home_ties(h1)->'same';
    out := out || 'two at one address, each names the other with its dated steps: ' || (jsonb_array_length(j) = 1 and j->0->>'property_id' = h1::text and (select count(*) from jsonb_array_elements(j->0->'steps') q where q->>'title' = 'Rb second record''s step' and q->>'on_date' = (td + 11)::text) = 1 and jsonb_array_length(j2) = 1 and j2->0->>'property_id' = n2::text) || '; ';
    update public.properties set stage = 'settled' where id = h1;
    out := out || 'but not one that is not on Leads: ' || (public.agent_home_ties(n2)->'same' = '[]'::jsonb and public.agent_home_ties(h1)->'same' = '[]'::jsonb) || '; ';
  exception when others then out := out || 'TWO RECORDS WENT WRONG (' || sqlerrm || '); '; end;

  -- ── a tie in Tim's words ──
  begin
    tie_ := (public.agent_home_tie(jsonb_build_object('do', 'add', 'property', a, 'other', b, 'words', '  Said they would sell   after them '))->>'id')::uuid;
    j := public.agent_home_ties(a); j2 := public.agent_home_ties(b);
    out := out || 'his tie shows on both, tidied, with which home it was written on: ' || (j->'ties'->0->'why'->0 @> jsonb_build_object('kind', 'hand', 'word', 'Said they would sell after them', 'mine', true, 'tie', tie_) and j2->'ties'->0->'why'->0 @> jsonb_build_object('kind', 'hand', 'mine', false, 'tie', tie_)) || '; ';
    out := out || 'and once in the one call for all: ' || ((select count(*) from jsonb_array_elements(public.agent_home_timelines()->'ties') q where q = jsonb_build_array(least(a, b), greatest(a, b))) = 1) || '; ';
    out := out || 'who made it is kept: ' || (select t0.made_by <> '' and t0.ended_at is null from public.property_ties t0 where t0.id = tie_) || '; ';
    x := ''; begin perform public.agent_home_tie(jsonb_build_object('do', 'add', 'property', b, 'other', a, 'words', 'Again')); exception when others then x := sqlerrm; end;
    out := out || 'the same pair the other way round is refused: ' || (x = 'Those two homes are tied already') || '; ';
    x := ''; begin insert into public.property_ties (property_id, other_id, words) values (b, a, 'Rb second row'); exception when unique_violation then x := 'one row'; end;
    out := out || 'one row a pair, held by the table: ' || (x = 'one row') || '; ';
    n := 0;
    foreach j in array array[jsonb_build_object('do', 'add', 'property', a, 'other', a, 'words', 'x'), jsonb_build_object('do', 'add', 'property', a, 'other', c, 'words', '  '), jsonb_build_object('do', 'add', 'property', a, 'other', c, 'words', repeat('x', 301)),
        jsonb_build_object('do', 'add', 'property', a, 'words', 'x'), jsonb_build_object('do', 'add', 'property', a, 'other', gen_random_uuid(), 'words', 'x'), jsonb_build_object('do', 'remove', 'id', gen_random_uuid()), '{"do":"nonsense"}'::jsonb, '{}'::jsonb] loop
      begin perform public.agent_home_tie(j); exception when raise_exception then n := n + 1; end;
    end loop;
    out := out || 'the same home, no words, too many, no other home, one not here, a tie not here, nothing asked: each refused: ' || (n = 8) || '; ';
    perform public.agent_home_tie(jsonb_build_object('do', 'remove', 'id', tie_));
    j := public.agent_home_ties(b);
    out := out || 'taken off: ended, not deleted, on both homes: ' || (jsonb_array_length(j->'ties') = 0 and j->'ended'->0->>'id' = tie_::text and j->'ended'->0->>'words' = 'Said they would sell after them' and (select ended_at is not null and ended_by <> '' from public.property_ties where id = tie_)) || '; ';
    x := ''; begin perform public.agent_home_tie(jsonb_build_object('do', 'remove', 'id', tie_)); exception when others then x := sqlerrm; end;
    out := out || 'taking it off twice is refused: ' || (x = 'That tie is off already') || '; ';
    select md5((to_jsonb(t0) - 'updated_at' - 'ended_at' - 'ended_by')::text) into x from public.property_ties t0 where t0.id = tie_;
    perform public.agent_home_tie(jsonb_build_object('do', 'undo', 'id', tie_));
    out := out || 'Undo puts it back exactly: ' || (select x = md5((to_jsonb(t0) - 'updated_at' - 'ended_at' - 'ended_by')::text) and t0.ended_at is null and t0.ended_by is null from public.property_ties t0 where t0.id = tie_) || '; ';
    perform public.agent_home_tie(jsonb_build_object('do', 'remove', 'id', tie_));
    tie2 := (public.agent_home_tie(jsonb_build_object('do', 'add', 'property', b, 'other', a, 'words', 'Moving in together'))->>'id')::uuid;
    out := out || 'tying an ended pair again opens the same row, with the new words: ' || (tie2 = tie_ and (select words = 'Moving in together' and property_id = b and ended_at is null from public.property_ties where id = tie_)) || '; ';
  exception when others then out := out || 'HIS OWN TIE WENT WRONG (' || sqlerrm || '); '; end;

  -- ── removed homes ──
  begin
    perform public.agent_home_tie(jsonb_build_object('do', 'add', 'property', a, 'other', f, 'words', 'Rb to be removed'));
    insert into public.record_shelf (kind, record_id, state) values ('property', f, 'removed');
    j := public.agent_home_timelines(); j2 := public.agent_home_ties(a);
    out := out || 'a removed home is in no list and no tie: ' || (not exists (select 1 from jsonb_array_elements(j->'homes') q where q->>'property_id' = f::text) and not exists (select 1 from jsonb_array_elements(j->'ties') q where q ? f::text)
      and not exists (select 1 from jsonb_array_elements(j2->'ties') q where q->>'property_id' = f::text)) || '; ';
    x := ''; begin perform public.agent_home_ties(f); exception when others then x := sqlerrm; end;
    out := out || 'nor can it be asked about: ' || (x = 'That home is not on record') || '; ';
    x := ''; begin perform public.agent_home_tie(jsonb_build_object('do', 'add', 'property', c, 'other', f, 'words', 'x')); exception when others then x := sqlerrm; end;
    out := out || 'nor tied: ' || (x = 'That home is not on record now') || '; ';
    delete from public.record_shelf where kind = 'property' and record_id = f;
    out := out || 'brought back, its tie is there again: ' || (exists (select 1 from jsonb_array_elements(public.agent_home_ties(a)->'ties') q where q->>'property_id' = f::text)) || '; ';
  exception when others then out := out || 'REMOVED HOMES WENT WRONG (' || sqlerrm || '); '; end;

  -- ── what has been done ──
  begin
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('call', 'out', now() - interval '2 days', 'Rb rang') returning id into ev;
    insert into public.crm_communication_links (communication_id, contact_id, property_id, role) values (ev, ca, a, 'about');
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('note', 'internal', now() - interval '1 day', 'Rb note') returning id into ev;
    insert into public.crm_communication_links (communication_id, property_id, role) values (ev, a, 'about');
    insert into public.crm_communications (channel, direction, occurred_at, summary) values ('meeting', 'out', now() + interval '3 days', 'Rb to come') returning id into ev;
    insert into public.crm_communication_links (communication_id, property_id, role) values (ev, a, 'about');
    j := public.agent_home_ties(a);
    out := out || 'calls and visits made, not a note, nor one still to come: ' || (jsonb_array_length(j->'made') = 1 and j->'made'->0 @> '{"channel":"call","summary":"Rb rang","who":"Ann Rbtimeone"}') || '; ';
    out := out || 'open tasks, overdue first: ' || ((select string_agg(q->>'title', ',' order by o) from jsonb_array_elements(j->'tasks') with ordinality z(q, o)) = 'Rb overdue,Rb ring Ann') || '; ';
    update public.properties set cycle_at = now() - interval '1 day' where id = a;
    out := out || 'a call to the owners before is not this round''s: ' || (jsonb_array_length(public.agent_home_ties(a)->'made') = 0) || '; ';
  exception when others then out := out || 'WHAT WAS DONE WENT WRONG (' || sqlerrm || '); '; end;

  -- ── a lead joined to the record already at its address (its own function, 099) ──
  begin
    j := public.agent_lead_create('{"kind":"seller","address":"9007 Rbtime Street, Rbvale"}'); ld2 := (j->>'id')::uuid; select property_id into g from public.leads where id = ld2;
    perform public.agent_lead_close(ld2, 'other', '');
    tie1 := (public.agent_home_tie(jsonb_build_object('do', 'add', 'property', d, 'other', a, 'words', 'Rb goes along'))->>'id')::uuid;
    tie2 := (public.agent_home_tie(jsonb_build_object('do', 'add', 'property', c, 'other', d, 'words', 'Rb goes too'))->>'id')::uuid;
    perform public.agent_home_tie(jsonb_build_object('do', 'remove', 'id', tie2));
    perform public.agent_lead_use_record(ld, g, '9007 Rbtime Street, Rbvale');
    out := out || 'its ties go with it, ended ones too: ' || (exists (select 1 from public.property_ties where id = tie1 and property_id = g and other_id = a and words = 'Rb goes along' and ended_at is null) and exists (select 1 from public.property_ties where id = tie2 and property_id = c and other_id = g and ended_at is not null)
      and not exists (select 1 from public.property_ties where d in (property_id, other_id))) || '; ';
    -- the new place is tied to the same home already, and to the old place itself
    j := public.agent_lead_create('{"kind":"seller","address":"9008 Rbtime Street, Rbvale"}'); select property_id into h1 from public.leads where id = (j->>'id')::uuid;
    perform public.agent_home_tie(jsonb_build_object('do', 'add', 'property', h1, 'other', a, 'words', 'Rb second words')); perform public.agent_home_tie(jsonb_build_object('do', 'add', 'property', h1, 'other', g, 'words', 'Rb each other'));
    perform public.agent_home_tie(jsonb_build_object('do', 'add', 'property', h1, 'other', c, 'words', 'Rb opens the ended one'));
    perform public.agent_lead_use_record((j->>'id')::uuid, g, '9007 Rbtime Street, Rbvale');
    out := out || 'a pair already there is kept once, with the words that stood: ' || ((select words = 'Rb goes along' and ended_at is null from public.property_ties where id = tie1) and (select ended_at is not null from public.property_ties where words = 'Rb second words')) || '; ';
    -- the words that were not needed stay ended at the place the lead left empty: not offered back at the other home, nor put back
    select id into tie_ from public.property_ties where words = 'Rb second words'; x := ''; begin perform public.agent_home_tie(jsonb_build_object('do', 'undo', 'id', tie_)); exception when others then x := sqlerrm; end;
    out := out || 'a tie to a place left empty is not offered back, nor put back: ' || (x = 'That home is not on record now' and (select address = '' from public.properties where id = h1) and not exists (select 1 from jsonb_array_elements(public.agent_home_ties(a)->'ended') q where q->>'id' = tie_::text)) || '; ';
    out := out || 'one that was off there is opened with the words that came: ' || ((select words = 'Rb opens the ended one' and ended_at is null from public.property_ties where id = tie2)) || '; ';
    out := out || 'and the two places are not tied to themselves: ' || ((select ended_at is not null from public.property_ties where words = 'Rb each other')) || '; ';
    out := out || 'nothing went wrong unseen: ' || (not exists (select 1 from public.shared_record_log where what = 'property_ties_follow')) || '; ';
  exception when others then out := out || 'JOINING A RECORD WENT WRONG (' || sqlerrm || '); '; end;
  -- a fault in it never stops the lead being saved
  begin
    j := public.agent_lead_create('{"kind":"seller","address":"9009 Rbtime Street, Rbvale"}');
    alter table public.property_ties rename to property_ties_away;
    perform public.agent_lead_use_record((j->>'id')::uuid, g, '9007 Rbtime Street, Rbvale');
    alter table public.property_ties_away rename to property_ties;
    out := out || 'a fault there is logged and the lead is still saved: ' || ((select property_id = g from public.leads where id = (j->>'id')::uuid) and exists (select 1 from public.shared_record_log where what = 'property_ties_follow')) || '; ';
  exception when others then out := out || 'A FAULT STOPPED THE LEAD (' || sqlerrm || '); '; end;

  -- ── two records of one home joined on the doubles page (097) ──
  out := out || 'doubles: both columns are on its list, and no column that points at a home is missing: ' || coalesce(((select count(*) from public.double_known('home') q where q.col in ('property_ties.property_id', 'property_ties.other_id') and q.does = 'moves') = 2
    and public.double_strangers('home', a) = '' and public.double_strangers('home', b) = ''), false) || '; ';
  for n in 1..2 loop   -- two files; then the one that goes is a place kept only for its lead, so the trigger on leads moves the ties first
    begin
      delete from public.shared_record_log where what = 'property_ties_follow';
      insert into public.properties (address, stage, profile_only) values ((9030 + n) || ' Rbtime Street, Rbvale', 'appraisal', false) returning id into k1;
      if n = 1 then insert into public.properties (address, stage, profile_only) values ((9030 + n) || ' Rbtime St, Rbvale', 'appraisal', false) returning id into k2;
      else select x0.property_id into k2 from public.lead_property_for((9030 + n) || ' Rbtime St') x0; insert into public.leads (kind, place, property_id) values ('seller', (9030 + n) || ' Rbtime St', k2) returning id into lz; end if;
      insert into public.properties (address, stage, profile_only) select (9040 + n * 5 + g0) || ' Rbtime Street, Rbvale', 'appraisal', false from generate_series(1, 4) g0;
      select id into o1 from public.properties where address = (9041 + n * 5) || ' Rbtime Street, Rbvale'; select id into o2 from public.properties where address = (9042 + n * 5) || ' Rbtime Street, Rbvale';
      select id into o3 from public.properties where address = (9043 + n * 5) || ' Rbtime Street, Rbvale'; select id into o4 from public.properties where address = (9044 + n * 5) || ' Rbtime Street, Rbvale';
      insert into public.property_ties (property_id, other_id, words, ended_at) values (k2, o1, 'Rbj comes', null), (o2, k2, 'Rbj comes, written on the other', null), (k2, o3, 'Rbj twice, goes', null), (o3, k1, 'Rbj twice, stands', null), (k2, k1, 'Rbj itself', null),
        (k2, o4, 'Rbj opens it', null), (k1, o4, 'Rbj was off', now()), (a, k2, 'Rbj off already', now());
      j := public.agent_double_get('home', k1, k2); seen := j->>'seen'; j := (case when j->'a'->>'id' = k1::text then j->'a' else j->'b' end)->'keep';
      out := out || 'doubles ' || n || ': the page says what moves, and the words that come off: ' || coalesce(j->'moves' ? '3 ties to other homes' and (select string_agg(q, ' ' order by o) from jsonb_array_elements_text(j->'stays') with ordinality z(q, o) where q ~ 'tied')
        = 'Both are tied to ' || (9043 + n * 5) || ' Rbtime Street, Rbvale. The words on the one you keep stay, and the other one''s come off: Rbj twice, goes. The two are tied to each other. That tie comes off.', false) || '; ';
      update public.property_timelines set campaign_package = '{"base":"premium"}' where property_id = k2 and closed_at is null;
      if not found then insert into public.property_timelines (property_id, stage, campaign_package) values (k2, 3, '{"base":"premium"}'); end if;
      j := public.agent_double_get('home', k1, k2); seen := j->>'seen'; j := (case when j->'a'->>'id' = k1::text then j->'a' else j->'b' end)->'keep';
      out := out || 'doubles ' || n || ': and a marketing package (098) and the ties are both said: ' || coalesce(j->'moves' ? '3 ties to other homes' and j->'stays' ? 'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.' and j->'stays' ? 'The two are tied to each other. That tie comes off.', false) || '; ';
      update public.property_ties set words = 'Rbj comes over' where words = 'Rbj comes' and property_id = k2;
      j := public.agent_home_double_join(k1, k2, seen);
      out := out || 'doubles ' || n || ': a tie changed since he looked is seen, and nothing is joined: ' || coalesce((j->>'state' = 'changed' and exists (select 1 from public.property_ties where property_id = k2 and words = 'Rbj comes over')), false) || '; ';
      j := public.agent_home_double_join(k1, k2, public.agent_double_get('home', k1, k2)->>'seen');
      out := out || 'doubles ' || n || ': joined, and its ties are on the home kept, each written on the home it was: ' || coalesce((j->>'state' = 'joined' and exists (select 1 from public.property_ties where property_id = k1 and other_id = o1 and words = 'Rbj comes over' and ended_at is null) and exists (select 1 from public.property_ties where property_id = o2 and other_id = k1 and ended_at is null)), false) || '; ';
      out := out || 'doubles ' || n || ': one row for a pair both had, with the words that stood: ' || coalesce(((select count(*) = 1 and bool_and(words = 'Rbj twice, stands' and ended_at is null) from public.property_ties where k1 in (property_id, other_id) and o3 in (property_id, other_id))), false) || '; ';
      out := out || 'doubles ' || n || ': one that was off on the home kept opens with the words that came: ' || coalesce(((select count(*) = 1 and bool_and(words = 'Rbj opens it' and ended_at is null) from public.property_ties where k1 in (property_id, other_id) and o4 in (property_id, other_id))), false) || '; ';
      out := out || 'doubles ' || n || ': one taken off before goes too, still off: ' || coalesce((exists (select 1 from public.property_ties where property_id = a and other_id = k1 and words = 'Rbj off already' and ended_at is not null)), false) || '; ';
      out := out || 'doubles ' || n || ': no tie of a home to itself, and none open on the one that went: ' || coalesce((not exists (select 1 from public.property_ties where k2 in (property_id, other_id) and ended_at is null) and (select ended_at is not null from public.property_ties where words = 'Rbj itself' and k2 in (property_id, other_id))), false) || '; ';
      out := out || 'doubles ' || n || ': what moved is kept with the file that went, as for the rest: ' || coalesce(((select jsonb_array_length(s0.kept->'joined'->'moved'->'property_ties.property_id') = 4 and jsonb_array_length(s0.kept->'joined'->'moved'->'property_ties.other_id') = 2 from public.record_shelf s0 where s0.kind = 'property' and s0.record_id = k2)), false) || '; ';
      out := out || 'doubles ' || n || ': its page shows them, and nothing went wrong unseen: ' || coalesce((jsonb_array_length(public.agent_home_ties(k1)->'ties') = 4 and jsonb_array_length(public.agent_home_ties(k1)->'ended') = 1 and not exists (select 1 from public.shared_record_log where what = 'property_ties_follow')), false) || '; ';
      x := ''; begin perform public.agent_home_tie(jsonb_build_object('do', 'undo', 'id', (select id from public.property_ties where words = 'Rbj itself' and k2 in (property_id, other_id)))); exception when others then x := sqlerrm; end;
      out := out || 'doubles ' || n || ': a tie left on the file that went can''t be opened: ' || coalesce((x = 'One of the two homes is in Removed. Bring it back first'), false) || '; ';
    exception when others then out := out || 'DOUBLES WENT WRONG ' || n || ' (' || sqlerrm || '); '; end;
  end loop;

  -- ── two people, and two goals, joined on the doubles page: his own ties are of homes, so none moves, and what the records say follows them ──
  begin
    insert into public.properties (address, stage, profile_only) values ('9061 Rbtime Street, Rbvale', 'appraisal', false) returning id into o1; insert into public.properties (address, stage, profile_only) values ('9062 Rbtime Street, Rbvale', 'appraisal', false) returning id into o2;
    insert into public.crm_contacts (kind, display_name) values ('person', 'Gil Rbtimeseven') returning id into cy; insert into public.crm_contacts (kind, display_name) values ('person', 'Gil Rbtimeseven') returning id into cz;
    insert into public.crm_contact_methods (contact_id, kind, value) values (cy, 'email', 'rb-pt-gil@example.com'), (cz, 'email', 'rb-pt-gil@example.com');
    insert into public.crm_property_links (contact_id, property_id, role) values (cy, o1, 'owner'), (cz, o2, 'owner');
    tie1 := (public.agent_home_tie(jsonb_build_object('do', 'add', 'property', o1, 'other', c, 'words', 'Rb stays put'))->>'id')::uuid;
    select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.property_ties q;
    j := public.agent_home_ties(o1)->'ties';
    j2 := public.agent_person_double_join(cy, cz, public.agent_double_get('person', cy, cz)->>'seen');
    out := out || 'two people joined: his own ties are as they were, and their two homes are tied by them: ' || coalesce(j2->>'state' = 'joined' and not exists (select 1 from jsonb_array_elements(j) q where q->>'property_id' = o2::text) and x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.property_ties q)
      and exists (select 1 from jsonb_array_elements(public.agent_home_ties(o1)->'ties') q, jsonb_array_elements(q->'why') w where q->>'property_id' = o2::text and w->>'kind' = 'owns'), false) || '; ';
    insert into public.leads (kind, place, property_id, contact_id) values ('seller', '9061 Rbtime Street, Rbvale', o1, cy) returning id into l1; insert into public.leads (kind, place, property_id, contact_id) values ('seller', '9061 Rbtime Street, Rbvale', o1, cy) returning id into l2;
    select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.property_ties q;
    j2 := public.agent_goal_double_join(l1, l2, public.agent_double_get('goal', l1, l2)->>'seen');
    out := out || 'two goals joined: the home''s ties are as they were: ' || coalesce(j2->>'state' = 'joined' and x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.property_ties q) and exists (select 1 from jsonb_array_elements(public.agent_home_ties(o1)->'ties') q where q->>'property_id' = c::text), false) || '; ';
  exception when others then out := out || 'JOINING PEOPLE OR GOALS WENT WRONG (' || sqlerrm || '); '; end;

  -- ── someone met on a run (101): by the rule there already, a door knock at a home is one of its visits; an event is not ──
  begin
    perform public.agent_met_save('{"how":"Door knock","who":"Just met","name":"Hal Rbtimeeight","address":"9023 Rbtime Street, Rbvale","at":"2026-12-20T02:00:00Z","note":"Rb at the door"}');
    perform public.agent_met_save('{"how":"Event","who":"Just met","name":"Ida Rbtimenine","address":"9023 Rbtime Street, Rbvale","at":"2026-12-20T03:00:00Z","note":"Rb at the fair"}');
    j := public.agent_home_ties(n2)->'made';
    out := out || 'someone met at the door is a visit at that home, someone met at an event is not: ' || ((select count(*) from jsonb_array_elements(j) q where q->>'channel' = 'door_knock' and q->>'summary' = 'Rb at the door' and q->>'who' = 'Hal Rbtimeeight') = 1 and not exists (select 1 from jsonb_array_elements(j) q where q->>'summary' like '%Rb at the fair%')) || '; ';
  exception when others then out := out || 'SOMEONE MET WENT WRONG (' || sqlerrm || '); '; end;

  -- ── reading changes nothing, and nobody else reads it ──
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.property_timelines q; perform public.agent_home_timelines(), public.agent_home_ties(a);
  out := out || 'asking moves no date and no stage: ' || (x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.property_timelines q)) || '; ';
  perform set_config('request.jwt.claims', stranger, true); set local role authenticated;
  select count(*) into n from public.property_ties; reset role;
  out := out || 'someone else signed in reads no tie: ' || (n = 0) || '; ';
  perform set_config('request.jwt.claims', agent, true); set local role authenticated;
  select count(*) into n from public.property_ties; x := ''; begin insert into public.property_ties (property_id, other_id, words) values (a, f, 'x'); exception when insufficient_privilege then x := 'no'; end; reset role;
  out := out || 'Tim reads them, and only the function writes: ' || (n > 0 and x = 'no') || '; ';
  out := out || 'no function a seller may call reads a tie or a touch point (Your campaign''s are among them): ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (tims || inner_ || joins_) and pg_get_functiondef(p.oid) ~ 'property_ties|property_tie_rows|agent_home_tie|agent_home_timelines|property_touch_people|property_owners_now|property_homes_open|property_place_key')
    and to_regprocedure('public.campaign_seller_view(public.property_timelines)') is not null) || '; ';

  -- ── signed records ──
  out := out || 'the signing guard is the same: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534') || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.signatures q;
  out := out || 'no signature changed: ' || (x = before_->>'signatures') || '; ';

  n := (select count(*) from regexp_matches(out, ': true;', 'g'));
  raise exception 'ROLLBACK % right, % wrong. %', n, (select count(*) from regexp_matches(out, ': false;', 'g')) + (select count(*) from regexp_matches(out, '(^|; )[A-Z][A-Z ]{8,}', 'g')), out;
end $t$;
