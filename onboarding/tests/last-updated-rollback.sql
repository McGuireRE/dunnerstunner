-- Rollback test for migration 137 (Leads, Arrange by Last updated). The whole migration goes inside the block, so one statement applies it, runs the checks and then
-- raises, which undoes it all. Build it: node onboarding/tests/people-time-rollback.js 137_last_updated.sql last-updated-rollback.sql > onboarding/tests/last-updated-practice.sql
-- A line in CAPITALS means something was wrong. It prints no name, address or number from a real row, and writes invented rows of its own ("Rb...", example.com).
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n_ok int := 0; agent text; stranger text; reader text; funcs text; tab text; trg text; pol text; real_ text; r jsonb; t0 timestamptz; ms int; i int; k text;
  h1 uuid; h2 uuid; h3 uuid; ca uuid; cb uuid; cc uuid; la uuid; lb uuid; lc uuid; ld uuid; le uuid; m1 uuid; tk uuid; w uuid; u0 timestamptz;
begin
  perform set_config('lock_timeout', '3s', true);
  if to_regclass('public.lead_worked') is not null then raise exception 'STOPPED: 137 is already applied here'; end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'RB-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  stranger := '{"email":"rb-stranger@example.com","sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","aal":"aal1"}'; reader := '{"role":"anon"}';
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into tab from information_schema.columns c where c.table_schema = 'public';
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into trg from pg_trigger where not tgisinternal;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into pol from pg_policies q where schemaname = 'public';

__MIGRATION__

  CHECK('only the two new functions', funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('lead_worked_on', 'agent_lead_updates')));
  CHECK('no policy changed, and the new table has none', pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public'));
  CHECK('the seven triggers', (select count(*) from pg_trigger where tgname = 'lead_worked_on' and not tgisinternal) = 7);
  CHECK('the table is shut to everyone', (select relrowsecurity from pg_class where oid = 'public.lead_worked'::regclass) and not has_table_privilege('authenticated', 'public.lead_worked', 'select') and not has_table_privilege('anon', 'public.lead_worked', 'select') and not has_table_privilege('authenticated', 'public.lead_worked', 'insert'));
  CHECK('the read is for the signed in only, the stamp for nobody', has_function_privilege('authenticated', 'public.agent_lead_updates()', 'execute') and not has_function_privilege('anon', 'public.agent_lead_updates()', 'execute') and not has_function_privilege('authenticated', 'public.lead_worked_on()', 'execute'));
  CHECK('nothing points at a lead from it', not exists (select 1 from pg_constraint where conrelid = 'public.lead_worked'::regclass and contype = 'f'));
  perform set_config('request.jwt.claims', stranger, true); REFUSED('a stranger', 'select public.agent_lead_updates()', 'Agent only');
  perform set_config('request.jwt.claims', reader, true); REFUSED('nobody signed in', 'select public.agent_lead_updates()', 'Agent only');

  -- as it stands, how long it takes, with Tim's own sign-in replaced by the test agent's
  perform set_config('request.jwt.claims', agent, true); t0 := clock_timestamp(); r := public.agent_lead_updates(); ms := extract(milliseconds from clock_timestamp() - t0);
  CHECK('as it stands it reads, and quickly', jsonb_typeof(r->'leads') = 'object' and jsonb_typeof(r->'homes') = 'object' and ms < 2000);
  CHECK('no time still to come', not exists (select 1 from jsonb_each_text(r->'leads') x where x.value::timestamptz > now() + interval '1 second') and not exists (select 1 from jsonb_each_text(r->'homes') x where x.value::timestamptz > now() + interval '1 second'));

  -- invented rows, put there by nobody: nothing is stamped
  perform set_config('request.jwt.claims', reader, true);
  insert into public.crm_contacts (display_name, relationship) values ('Ana Rbsample', 'lead') returning id into ca; insert into public.crm_contacts (display_name, relationship) values ('Ben Rbinvented', 'lead') returning id into cb; insert into public.crm_contacts (display_name, relationship) values ('Cy Rbmadeup', 'lead') returning id into cc;
  perform set_config('app.lead_make', 'on', true);
  insert into public.properties (address, profile_only) values ('9001 Rbway Street, Rbvale', true) returning id into h1; insert into public.properties (address, profile_only) values ('9002 Rbway Street, Rbvale', true) returning id into h2; insert into public.properties (address, profile_only, stage) values ('9003 Rbway Street, Rbvale', false, 'appraisal') returning id into h3;
  insert into public.leads (kind, property_id, contact_id, place, created_at) values ('seller', h1, ca, '9001 Rbway Street', now() - interval '40 days') returning id into la; insert into public.leads (kind, property_id, contact_id, place, created_at) values ('seller', h2, cb, '9002 Rbway Street', now() - interval '30 days') returning id into lb;
  insert into public.leads (kind, contact_id, place, created_by) values ('buyer', cc, '', 'sales report') returning id into lc; insert into public.leads (kind, contact_id, place) values ('buyer', cb, 'A place to find') returning id into ld; insert into public.leads (kind, property_id, place, created_at) values ('seller', h3, 'x', now() - interval '9 days') returning id into le;
  insert into public.crm_profiles (contact_id, profile_type, lead_id) values (cc, 'buyer', lc) returning id into w;
  insert into public.crm_tasks (title, due_at, source, lead_id) values ('Rb follow up', now(), 'report_trail:1', lc) returning id into tk;
  select updated_at into u0 from public.leads where id = lc; update public.leads set said = 'Rb words the report added' where id = lc; update public.crm_profiles set notes = 'Rb' where id = w; update public.crm_tasks set due_at = now() + interval '1 day' where id = tk; update public.properties set legal_description = 'Rb' where id = h3;
  CHECK('the sales report, or anything not signed in as Tim, stamps nothing', not exists (select 1 from public.lead_worked x where x.id in (la, lb, lc, ld, le, h1, h2, h3)));
  perform set_config('request.jwt.claims', stranger, true); update public.leads set said = 'Rb again' where id = lc; perform set_config('request.jwt.claims', agent, true);
  CHECK('nor does an owner signed in', not exists (select 1 from public.lead_worked x where x.id = lc));
  r := public.agent_lead_updates();
  CHECK('so none of them has been updated', not r->'leads' ?| array[la::text, lb::text, lc::text, ld::text] and not r->'homes' ? h3::text);

  -- ── each thing he does ──
  update public.leads set place = place where id = la; CHECK('a save that changes nothing is not one', not exists (select 1 from public.lead_worked where id = la));
  update public.leads set notes = 'Rb note' where id = la; CHECK('an edit on the lead', (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now());
  CHECK('and only that lead', not public.agent_lead_updates()->'leads' ? lb::text);
  perform public.agent_lead_step(lb, jsonb_build_object('title', 'Rb call', 'due_on', '2031-01-05')); CHECK('a step set', (public.agent_lead_updates()->'leads'->>lb::text)::timestamptz = now());
  delete from public.lead_worked; update public.crm_tasks set created_at = now() - interval '5 days' where lead_id = lb; delete from public.lead_worked;
  CHECK('a step from before today is read from its own day', (public.agent_lead_updates()->'leads'->>lb::text)::timestamptz = now() - interval '5 days');
  perform public.agent_lead_step(lb, '{"done":true}'); CHECK('a step ticked', exists (select 1 from public.lead_worked where id = lb) and (public.agent_lead_updates()->'leads'->>lb::text)::timestamptz = now());

  -- the sales report's own follow-up steps
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = lc; delete from public.lead_worked;
  update public.crm_tasks set done_at = now() where id = tk; CHECK('a follow-up step ticked off because its lead is closed is automatic', not exists (select 1 from public.lead_worked where id = lc));
  perform set_config('request.jwt.claims', reader, true); update public.leads set status = 'open', closed_at = null, closed_reason = null where id = lc; update public.crm_tasks set done_at = null where lead_id = lc; delete from public.crm_tasks where lead_id = lc; perform set_config('request.jwt.claims', agent, true);
  insert into public.crm_tasks (title, due_at, source, lead_id) values ('Rb follow up', now(), 'report_trail:7', lc) returning id into tk; CHECK('the next one setting itself is automatic', not exists (select 1 from public.lead_worked where id = lc));
  CHECK('and none of it reads as his', not public.agent_lead_updates()->'leads' ? lc::text);
  update public.crm_tasks set done_at = now() where id = tk; CHECK('his own tick on one counts', exists (select 1 from public.lead_worked where id = lc));
  delete from public.lead_worked; perform public.agent_lead_want(lc, '{"suburbs":["Rbvale"]}'); CHECK('what they want', exists (select 1 from public.lead_worked where id = lc));

  -- people on a lead
  delete from public.lead_worked; insert into public.lead_people (lead_id, contact_id, part) values (la, cb, 'adviser'); CHECK('someone added', exists (select 1 from public.lead_worked where id = la));
  delete from public.lead_worked; delete from public.lead_people where lead_id = la and contact_id = cb; CHECK('someone taken off', exists (select 1 from public.lead_worked where id = la)); delete from public.lead_worked;

  -- what keeps its own day is read: an entry on the lead, on its home, on its person; written down now about last week is updated now
  foreach k in array array['lead', 'home', 'person'] loop
    insert into public.crm_communications (channel, direction, occurred_at, summary, created_at) values (case k when 'lead' then 'note' else 'call' end, case k when 'lead' then 'internal' else 'out' end, now() - interval '20 days', 'Rb', now() - interval '3 days') returning id into m1;
    insert into public.crm_communication_links (communication_id, lead_id, property_id, contact_id) values (m1, case k when 'lead' then ld end, case k when 'home' then h1 end, case k when 'person' then ca end);
    CHECK('an entry on the ' || k, (public.agent_lead_updates()->'leads'->>(case k when 'lead' then ld else la end)::text)::timestamptz >= now());   -- the day it was written down, never the day it says
    delete from public.crm_communication_links where communication_id = m1; CHECK('taken off again: ' || k, not public.agent_lead_updates()->'leads' ? (case k when 'lead' then ld else la end)::text);
  end loop;
  insert into public.crm_contact_changes (contact_id, at, by, what, label, before, after) values (ca, now() - interval '7 days', 'someone@example.com', 'names', 'rb', '{}', '{}'), (ca, now() - interval '6 days', '', 'names', 'rb', '{}', '{}');
  CHECK('a change to them by anyone else is not his', not public.agent_lead_updates()->'leads' ? la::text);
  insert into public.crm_contact_changes (contact_id, at, by, what, label, before, after) values (ca, now() - interval '8 days', 'rb-agent@example.com', 'names', 'rb', '{}', '{}');
  CHECK('a change to them by him', (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now() - interval '8 days');
  insert into public.property_notes (prop_key, body, audience, created_by, created_at, updated_at) values (public.sales_prop_key('9001 Rbway Street, Rbvale'), 'Rb', 'private', 'rb-agent@example.com', now() - interval '4 days', now() - interval '4 days');
  CHECK('a note on the place', (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now() - interval '4 days');
  insert into public.claude_filings (at, kind, state, words, print, tags) values (now() - interval '2 days', 'ask', 'waiting', 'Rb', gen_random_uuid()::text, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', la))), (now() - interval '1 day', 'note', 'undone', 'Rb', gen_random_uuid()::text, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', la)));
  CHECK('what Claude only asked, or he undid, is not', (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now() - interval '4 days');
  insert into public.claude_filings (at, kind, state, words, print, tags) values (now() - interval '3 hours', 'note', 'in', 'Rb', gen_random_uuid()::text, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ca)));
  CHECK('what Claude filed for him is', (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now() - interval '3 hours');

  -- a property file
  r := public.agent_lead_updates()->'homes'; CHECK('a home that is only a lead is not among the files', not r ? h1::text and not r ? h3::text);
  insert into public.property_events (property_id, at, actor, kind) values (h3, now() - interval '2 days', 'owner@example.com', 'rb'); CHECK('an owner''s doing on a file is not his', not public.agent_lead_updates()->'homes' ? h3::text);
  insert into public.property_events (property_id, at, actor, kind) values (h3, now() - interval '3 days', 'rb-agent@example.com', 'rb'); CHECK('his is, on the home and on its lead', (public.agent_lead_updates()->'homes'->>h3::text)::timestamptz = now() - interval '3 days' and (public.agent_lead_updates()->'leads'->>le::text)::timestamptz = now() - interval '3 days');
  perform set_config('request.jwt.claims', reader, true); insert into public.agreements (ref, property_id, address, status) values ('RB-137', h3, '9003 Rbway Street, Rbvale', 'draft') returning id into w; delete from public.agreement_events where agreement_id = w; delete from public.lead_worked where id = h3; perform set_config('request.jwt.claims', agent, true);
  insert into public.agreement_events (agreement_id, at, actor, kind) values (w, now(), 'rb-agent@example.com', 'appraisal_link'); CHECK('the appraisal''s link going into an agreement by itself is not his', (public.agent_lead_updates()->'homes'->>h3::text)::timestamptz = now() - interval '3 days');
  insert into public.agreement_events (agreement_id, at, actor, kind) values (w, now() - interval '1 day', 'rb-agent@example.com', 'edited'); CHECK('what he does on an agreement is', (public.agent_lead_updates()->'homes'->>h3::text)::timestamptz = now() - interval '1 day');
  update public.properties set legal_description = 'Rb two' where id = h3; CHECK('an edit on the file', (public.agent_lead_updates()->'homes'->>h3::text)::timestamptz = now());

  -- LockedOn, by his own import: no stamp, and its lines on a person don't count
  delete from public.lead_worked where id in (la, lb, h2, cb); delete from public.crm_tasks where lead_id = lb; delete from public.lead_worked where id = lb;
  perform set_config('app.lockedon_run', 'on', true); update public.leads set lockedon_added_at = now() where id = lb; perform public.contact_change_put(cb, 'method_add', null, 'Added from LockedOn: rb', '{}', '{}'); perform public.contact_change_put(cb, 'consent', null, 'LockedOn says do not contact', '{}', '{}'); perform set_config('app.lockedon_run', '', true);
  CHECK('a LockedOn import is not his', not public.agent_lead_updates()->'leads' ? lb::text);

  -- on a lead's home: a step on its timeline, a fact, a tie, a job with no lead
  foreach k in array array['step', 'tie', 'job'] loop
    if k = 'step' then insert into public.property_timelines (property_id) select h2 where not exists (select 1 from public.property_timelines where property_id = h2 and closed_at is null); delete from public.lead_worked where id = h2;
      insert into public.timeline_steps (timeline_id, stage, title, created_by) select t.id, 1, 'Rb', 'RB-agent@example.com' from public.property_timelines t where t.property_id = h2 and t.closed_at is null returning id into w;
      CHECK('a timeline step is stamped', exists (select 1 from public.lead_worked where id = h2)); delete from public.lead_worked where id = h2; CHECK('and read', public.agent_lead_updates()->'leads' ? lb::text); delete from public.timeline_steps where id = w;
    elsif k = 'tie' then insert into public.property_ties (property_id, other_id, words, made_at, made_by) values (h3, h2, 'Rb', now(), 'rb-agent@example.com') returning id into w; CHECK('a home tied in', public.agent_lead_updates()->'leads' ? lb::text); delete from public.property_ties where id = w;
    else insert into public.crm_tasks (title, source, property_id) values ('Rb', 'diary', h2); delete from public.lead_worked where id = h2; CHECK('a job on the home with no lead', public.agent_lead_updates()->'leads' ? lb::text); delete from public.crm_tasks where property_id = h2 and lead_id is null; end if;
    delete from public.lead_worked where id in (lb, h2); CHECK('and with that gone it is not: ' || k, not public.agent_lead_updates()->'leads' ? lb::text);
  end loop;
  insert into public.property_fact_values (property_id, key, value, source, recorded_by) values (h1, 'cv', '1', 'council', 'rb-agent@example.com'); CHECK('what the council lookup files by itself is not his', (public.agent_lead_updates()->'leads'->>la::text)::timestamptz < now());
  insert into public.property_fact_values (property_id, key, value, source, recorded_by) values (h1, 'cv', '1', 'tim', 'rb-agent@example.com'); CHECK('a fact about the home', (public.agent_lead_updates()->'leads'->>la::text)::timestamptz >= now());
  insert into public.claude_filings (at, kind, state, words, print, tags, settled_at, settled_by) values (now() - interval '20 days', 'ask', 'done', 'Rb', gen_random_uuid()::text, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', lb)), now() - interval '1 hour', 'tim');
  CHECK('what Claude asked goes by the day he said yes', (public.agent_lead_updates()->'leads'->>lb::text)::timestamptz = now() - interval '1 hour');

  -- a stamp never gets in the way of Claude's Undo
  k := public.claude_seen(ld, null); insert into public.lead_worked values (ld, now()); CHECK('Claude''s Undo reads a lead the same with a stamp or without', k = public.claude_seen(ld, null));

  -- many at once
  for i in 1..400 loop insert into public.properties (address, profile_only) values ((10000 + i) || ' Rbmany Street, Rbvale', true) returning id into h2; insert into public.leads (kind, property_id, contact_id, place) values ('seller', h2, cb, 'Rb') returning id into lb; insert into public.crm_communications (channel, direction, occurred_at) values ('call', 'out', now()) returning id into m1; insert into public.crm_communication_links (communication_id, lead_id) select m1, lb; end loop;
  execute 'discard plans'; t0 := clock_timestamp(); r := public.agent_lead_updates(); i := extract(milliseconds from clock_timestamp() - t0);
  CHECK('400 more leads in under two seconds', i < 2000 and (select count(*) from jsonb_object_keys(r->'leads')) >= 400);

__UNDO__
  CHECK('the undo leaves nothing', funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')
    and trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal) and tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public'));
  raise exception 'ROLLBACK % right, % wrong. As it stands % ms, with 400 more leads % ms.%', n_ok, (length(bad) - length(replace(bad, E'\n', ''))), ms, i, bad;
end $t$;
