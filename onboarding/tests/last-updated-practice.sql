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

set local lock_timeout = '5s';
do $$ begin
  if to_regprocedure('public.agent_lead_tracks()') is null then raise exception 'STOPPED: 137 goes on after 121 (Leads, Timeline, People), and 121 is not here. Nothing was changed'; end if;
  if to_regclass('public.claude_filings') is null then raise exception 'STOPPED: 137 goes on after 111 (Tell Claude), and 111 is not here. Nothing was changed'; end if;
end $$;

create table public.lead_worked (id uuid primary key, at timestamptz not null);
comment on table public.lead_worked is '137: when Tim last did something to a lead or a home that keeps no day of its own. id: a lead''s, a property''s or a person''s. Written only by lead_worked_on().';
alter table public.lead_worked enable row level security;
revoke all on public.lead_worked from public, anon, authenticated;

create function public.lead_worked_on() returns trigger language plpgsql security definer set search_path = public as $$
declare n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end; o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end; k uuid;
begin
  if coalesce(current_setting('app.lockedon_run', true), '') = 'on' or not public.is_agent() then return null; end if;
  if tg_op = 'UPDATE' and n - 'updated_at' = o - 'updated_at' then return null; end if;
  if tg_table_name = 'timeline_steps' then select t.property_id into k from public.property_timelines t where t.id = (coalesce(n, o)->>'timeline_id')::uuid;
  else for i in 0 .. tg_nargs - 1 loop k := coalesce(k, (coalesce(n, o)->>tg_argv[i])::uuid); end loop; end if;
  if k is null then return null; end if;
  if tg_table_name = 'crm_tasks' and coalesce(n, o)->>'source' like 'report\_trail:%' and (tg_op <> 'UPDATE'
    or exists (select 1 from public.leads l where l.id = k and (l.status <> 'open' or l.became_file_at is not null or l.connected_at is not null))) then return null; end if;
  if pg_try_advisory_xact_lock(hashtextextended('lead_worked:' || k, 0)) then
    insert into public.lead_worked as w (id, at) values (k, now()) on conflict (id) do update set at = greatest(w.at, excluded.at);
  end if;
  return null;
end $$;
revoke all on function public.lead_worked_on() from public, anon, authenticated;
create trigger lead_worked_on after update on public.leads for each row execute function public.lead_worked_on('id');
create trigger lead_worked_on after insert or update or delete on public.crm_tasks for each row execute function public.lead_worked_on('lead_id', 'property_id', 'contact_id');
create trigger lead_worked_on after insert or update or delete on public.crm_profiles for each row execute function public.lead_worked_on('lead_id', 'property_id', 'contact_id');
create trigger lead_worked_on after insert or update or delete on public.lead_people for each row execute function public.lead_worked_on('lead_id');
create trigger lead_worked_on after update on public.properties for each row execute function public.lead_worked_on('id');
create trigger lead_worked_on after update on public.property_timelines for each row execute function public.lead_worked_on('property_id');
create trigger lead_worked_on after insert or update or delete on public.timeline_steps for each row execute function public.lead_worked_on();

create function public.agent_lead_updates() returns jsonb language plpgsql stable security definer set search_path = public set jit = off as $$
declare js jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with me as materialized (select lower(email) mail from public.agents),
  did as materialized (
    select w.id, w.at from public.lead_worked w
    union all select u.id, greatest(m.created_at, m.edited_at) from public.crm_communications m join public.crm_communication_links x on x.communication_id = m.id
      cross join lateral (values (x.lead_id), (x.property_id), (x.contact_id)) u(id) where m.removed_at is null and u.id is not null
    union all select h.contact_id, h.at from public.crm_contact_changes h where lower(h.by) in (select mail from me) and h.label !~ '^(LockedOn |Name from LockedOn: |Added from LockedOn: |Open home, from LockedOn: )'
    union all select n.lead_id, greatest(n.created_at, n.updated_at, n.removed_at) from public.property_notes n where n.lead_id is not null
    union all select u.id, d.created_at from public.property_documents d cross join lateral (values (d.property_id), (d.contact_id)) u(id) where u.id is not null and lower(d.created_by) in (select mail from me)
    union all select (t->>'id')::uuid, greatest(f.at, case when f.state = 'done' then f.settled_at end) from public.claude_filings f cross join lateral jsonb_array_elements(f.tags) t where f.state in ('in', 'done')
    union all select coalesce(t.lead_id, t.property_id, t.contact_id), greatest(t.created_at, t.done_at) from public.crm_tasks t where coalesce(t.lead_id, t.property_id, t.contact_id) is not null and t.source in ('lead', 'diary')
    union all select t.property_id, greatest(case when lower(s.created_by) in (select mail from me) then s.created_at end, case when lower(s.done_by) in (select mail from me) then s.done_at end) from public.timeline_steps s join public.property_timelines t on t.id = s.timeline_id
    union all select v.property_id, v.recorded_at from public.property_fact_values v where v.source = 'tim' and lower(v.recorded_by) in (select mail from me)
    union all select v.property_id, greatest(case when lower(v.chosen_by) in (select mail from me) then v.chosen_at end, case when lower(v.ticked_by) in (select mail from me) then v.ticked_at end) from public.property_profile v
    union all select u.id, greatest(y.made_at, y.ended_at) from public.property_ties y cross join lateral (values (y.property_id), (y.other_id)) u(id)
    union all select e.property_id, e.at from public.property_events e where e.property_id is not null and lower(e.actor) in (select mail from me)
    union all select e.property_id, e.at from public.appraisal_events e where e.property_id is not null and e.kind <> 'opened' and lower(e.actor) in (select mail from me)
    union all select a.property_id, e.at from public.agreement_events e join public.agreements a on a.id = e.agreement_id where a.property_id is not null and e.kind <> 'appraisal_link' and lower(e.actor) in (select mail from me)
    union all select v.property_id, v.updated_at from public.appraisal_views v where v.property_id is not null
    union all select i.property_id, i.updated_at from public.property_inspections i),
  placed as materialized (select p.id, public.sales_prop_key(p.address) k from public.properties p where btrim(coalesce(p.address, '')) <> ''),
  done as materialized (select q.id, max(q.at) at from (select id, at from did union all select placed.id, greatest(n.created_at, n.updated_at, n.removed_at) from public.property_notes n join placed on placed.k = n.prop_key) q where q.at is not null group by q.id),
  mine as (select l.id lead, v.id from public.leads l cross join lateral (values (l.id), (l.property_id), (l.contact_id)) v(id) where v.id is not null
    union select lp.lead_id, lp.contact_id from public.lead_people lp),
  files as (select p.id home, p.id from public.properties p where not p.profile_only
    union select l.property_id, l.id from public.leads l join public.properties p on p.id = l.property_id and not p.profile_only where l.kind = 'seller'
    union select o.property_id, o.contact_id from public.property_touch_people() o join public.properties p on p.id = o.property_id and not p.profile_only)
  select jsonb_build_object('leads', (select coalesce(jsonb_object_agg(q.lead, q.at), '{}'::jsonb) from (select mine.lead, max(done.at) at from mine join done on done.id = mine.id group by mine.lead) q),
    'homes', (select coalesce(jsonb_object_agg(q.home, q.at), '{}'::jsonb) from (select files.home, max(done.at) at from files join done on done.id = files.id group by files.home) q)) into js;
  return js;
end $$;
comment on function public.agent_lead_updates() is '137: Tim''s read for Leads, Arrange by Last updated: when something was last done on each lead and each property file, by him or filed for him, never an automatic change.';
revoke all on function public.agent_lead_updates() from public, anon;
grant execute on function public.agent_lead_updates() to authenticated;

  if coalesce(( funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('lead_worked_on', 'agent_lead_updates'))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('only the two new functions'); end if;
  if coalesce(( pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no policy changed, and the new table has none'); end if;
  if coalesce(( (select count(*) from pg_trigger where tgname = 'lead_worked_on' and not tgisinternal) = 7), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the seven triggers'); end if;
  if coalesce(( (select relrowsecurity from pg_class where oid = 'public.lead_worked'::regclass) and not has_table_privilege('authenticated', 'public.lead_worked', 'select') and not has_table_privilege('anon', 'public.lead_worked', 'select') and not has_table_privilege('authenticated', 'public.lead_worked', 'insert')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the table is shut to everyone'); end if;
  if coalesce(( has_function_privilege('authenticated', 'public.agent_lead_updates()', 'execute') and not has_function_privilege('anon', 'public.agent_lead_updates()', 'execute') and not has_function_privilege('authenticated', 'public.lead_worked_on()', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the read is for the signed in only, the stamp for nobody'); end if;
  if coalesce(( not exists (select 1 from pg_constraint where conrelid = 'public.lead_worked'::regclass and contype = 'f')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nothing points at a lead from it'); end if;
  perform set_config('request.jwt.claims', stranger, true); begin execute  'select public.agent_lead_updates()'; bad := bad || E'\n' || upper('a stranger') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a stranger') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', reader, true); begin execute  'select public.agent_lead_updates()'; bad := bad || E'\n' || upper('nobody signed in') || ' WAS ALLOWED'; exception when others then if position('Agent only' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;

  -- as it stands, how long it takes, with Tim's own sign-in replaced by the test agent's
  perform set_config('request.jwt.claims', agent, true); t0 := clock_timestamp(); r := public.agent_lead_updates(); ms := extract(milliseconds from clock_timestamp() - t0);
  if coalesce(( jsonb_typeof(r->'leads') = 'object' and jsonb_typeof(r->'homes') = 'object' and ms < 2000), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('as it stands it reads, and quickly'); end if;
  if coalesce(( not exists (select 1 from jsonb_each_text(r->'leads') x where x.value::timestamptz > now() + interval '1 second') and not exists (select 1 from jsonb_each_text(r->'homes') x where x.value::timestamptz > now() + interval '1 second')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no time still to come'); end if;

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
  if coalesce(( not exists (select 1 from public.lead_worked x where x.id in (la, lb, lc, ld, le, h1, h2, h3))), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the sales report, or anything not signed in as Tim, stamps nothing'); end if;
  perform set_config('request.jwt.claims', stranger, true); update public.leads set said = 'Rb again' where id = lc; perform set_config('request.jwt.claims', agent, true);
  if coalesce(( not exists (select 1 from public.lead_worked x where x.id = lc)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor does an owner signed in'); end if;
  r := public.agent_lead_updates();
  if coalesce(( not r->'leads' ?| array[la::text, lb::text, lc::text, ld::text] and not r->'homes' ? h3::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('so none of them has been updated'); end if;

  -- ── each thing he does ──
  update public.leads set place = place where id = la; if coalesce(( not exists (select 1 from public.lead_worked where id = la)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a save that changes nothing is not one'); end if;
  update public.leads set notes = 'Rb note' where id = la; if coalesce(( (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an edit on the lead'); end if;
  if coalesce(( not public.agent_lead_updates()->'leads' ? lb::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and only that lead'); end if;
  perform public.agent_lead_step(lb, jsonb_build_object('title', 'Rb call', 'due_on', '2031-01-05')); if coalesce(( (public.agent_lead_updates()->'leads'->>lb::text)::timestamptz = now()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a step set'); end if;
  delete from public.lead_worked; update public.crm_tasks set created_at = now() - interval '5 days' where lead_id = lb; delete from public.lead_worked;
  if coalesce(( (public.agent_lead_updates()->'leads'->>lb::text)::timestamptz = now() - interval '5 days'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a step from before today is read from its own day'); end if;
  perform public.agent_lead_step(lb, '{"done":true}'); if coalesce(( exists (select 1 from public.lead_worked where id = lb) and (public.agent_lead_updates()->'leads'->>lb::text)::timestamptz = now()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a step ticked'); end if;

  -- the sales report's own follow-up steps
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where id = lc; delete from public.lead_worked;
  update public.crm_tasks set done_at = now() where id = tk; if coalesce(( not exists (select 1 from public.lead_worked where id = lc)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a follow-up step ticked off because its lead is closed is automatic'); end if;
  perform set_config('request.jwt.claims', reader, true); update public.leads set status = 'open', closed_at = null, closed_reason = null where id = lc; update public.crm_tasks set done_at = null where lead_id = lc; delete from public.crm_tasks where lead_id = lc; perform set_config('request.jwt.claims', agent, true);
  insert into public.crm_tasks (title, due_at, source, lead_id) values ('Rb follow up', now(), 'report_trail:7', lc) returning id into tk; if coalesce(( not exists (select 1 from public.lead_worked where id = lc)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the next one setting itself is automatic'); end if;
  if coalesce(( not public.agent_lead_updates()->'leads' ? lc::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and none of it reads as his'); end if;
  update public.crm_tasks set done_at = now() where id = tk; if coalesce(( exists (select 1 from public.lead_worked where id = lc)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his own tick on one counts'); end if;
  delete from public.lead_worked; perform public.agent_lead_want(lc, '{"suburbs":["Rbvale"]}'); if coalesce(( exists (select 1 from public.lead_worked where id = lc)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what they want'); end if;

  -- people on a lead
  delete from public.lead_worked; insert into public.lead_people (lead_id, contact_id, part) values (la, cb, 'adviser'); if coalesce(( exists (select 1 from public.lead_worked where id = la)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone added'); end if;
  delete from public.lead_worked; delete from public.lead_people where lead_id = la and contact_id = cb; if coalesce(( exists (select 1 from public.lead_worked where id = la)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('someone taken off'); end if; delete from public.lead_worked;

  -- what keeps its own day is read: an entry on the lead, on its home, on its person; written down now about last week is updated now
  foreach k in array array['lead', 'home', 'person'] loop
    insert into public.crm_communications (channel, direction, occurred_at, summary, created_at) values (case k when 'lead' then 'note' else 'call' end, case k when 'lead' then 'internal' else 'out' end, now() - interval '20 days', 'Rb', now() - interval '3 days') returning id into m1;
    insert into public.crm_communication_links (communication_id, lead_id, property_id, contact_id) values (m1, case k when 'lead' then ld end, case k when 'home' then h1 end, case k when 'person' then ca end);
    if coalesce(( (public.agent_lead_updates()->'leads'->>(case k when 'lead' then ld else la end)::text)::timestamptz >= now()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an entry on the ' || k); end if;   -- the day it was written down, never the day it says
    delete from public.crm_communication_links where communication_id = m1; if coalesce(( not public.agent_lead_updates()->'leads' ? (case k when 'lead' then ld else la end)::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('taken off again: ' || k); end if;
  end loop;
  insert into public.crm_contact_changes (contact_id, at, by, what, label, before, after) values (ca, now() - interval '7 days', 'someone@example.com', 'names', 'rb', '{}', '{}'), (ca, now() - interval '6 days', '', 'names', 'rb', '{}', '{}');
  if coalesce(( not public.agent_lead_updates()->'leads' ? la::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a change to them by anyone else is not his'); end if;
  insert into public.crm_contact_changes (contact_id, at, by, what, label, before, after) values (ca, now() - interval '8 days', 'rb-agent@example.com', 'names', 'rb', '{}', '{}');
  if coalesce(( (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now() - interval '8 days'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a change to them by him'); end if;
  insert into public.property_notes (prop_key, body, audience, created_by, created_at, updated_at) values (public.sales_prop_key('9001 Rbway Street, Rbvale'), 'Rb', 'private', 'rb-agent@example.com', now() - interval '4 days', now() - interval '4 days');
  if coalesce(( (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now() - interval '4 days'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a note on the place'); end if;
  insert into public.claude_filings (at, kind, state, words, print, tags) values (now() - interval '2 days', 'ask', 'waiting', 'Rb', gen_random_uuid()::text, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', la))), (now() - interval '1 day', 'note', 'undone', 'Rb', gen_random_uuid()::text, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', la)));
  if coalesce(( (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now() - interval '4 days'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what Claude only asked, or he undid, is not'); end if;
  insert into public.claude_filings (at, kind, state, words, print, tags) values (now() - interval '3 hours', 'note', 'in', 'Rb', gen_random_uuid()::text, jsonb_build_array(jsonb_build_object('kind', 'person', 'id', ca)));
  if coalesce(( (public.agent_lead_updates()->'leads'->>la::text)::timestamptz = now() - interval '3 hours'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what Claude filed for him is'); end if;

  -- a property file
  r := public.agent_lead_updates()->'homes'; if coalesce(( not r ? h1::text and not r ? h3::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home that is only a lead is not among the files'); end if;
  insert into public.property_events (property_id, at, actor, kind) values (h3, now() - interval '2 days', 'owner@example.com', 'rb'); if coalesce(( not public.agent_lead_updates()->'homes' ? h3::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an owner''s doing on a file is not his'); end if;
  insert into public.property_events (property_id, at, actor, kind) values (h3, now() - interval '3 days', 'rb-agent@example.com', 'rb'); if coalesce(( (public.agent_lead_updates()->'homes'->>h3::text)::timestamptz = now() - interval '3 days' and (public.agent_lead_updates()->'leads'->>le::text)::timestamptz = now() - interval '3 days'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('his is, on the home and on its lead'); end if;
  perform set_config('request.jwt.claims', reader, true); insert into public.agreements (ref, property_id, address, status) values ('RB-137', h3, '9003 Rbway Street, Rbvale', 'draft') returning id into w; delete from public.agreement_events where agreement_id = w; delete from public.lead_worked where id = h3; perform set_config('request.jwt.claims', agent, true);
  insert into public.agreement_events (agreement_id, at, actor, kind) values (w, now(), 'rb-agent@example.com', 'appraisal_link'); if coalesce(( (public.agent_lead_updates()->'homes'->>h3::text)::timestamptz = now() - interval '3 days'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the appraisal''s link going into an agreement by itself is not his'); end if;
  insert into public.agreement_events (agreement_id, at, actor, kind) values (w, now() - interval '1 day', 'rb-agent@example.com', 'edited'); if coalesce(( (public.agent_lead_updates()->'homes'->>h3::text)::timestamptz = now() - interval '1 day'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what he does on an agreement is'); end if;
  update public.properties set legal_description = 'Rb two' where id = h3; if coalesce(( (public.agent_lead_updates()->'homes'->>h3::text)::timestamptz = now()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an edit on the file'); end if;

  -- LockedOn, by his own import: no stamp, and its lines on a person don't count
  delete from public.lead_worked where id in (la, lb, h2, cb); delete from public.crm_tasks where lead_id = lb; delete from public.lead_worked where id = lb;
  perform set_config('app.lockedon_run', 'on', true); update public.leads set lockedon_added_at = now() where id = lb; perform public.contact_change_put(cb, 'method_add', null, 'Added from LockedOn: rb', '{}', '{}'); perform public.contact_change_put(cb, 'consent', null, 'LockedOn says do not contact', '{}', '{}'); perform set_config('app.lockedon_run', '', true);
  if coalesce(( not public.agent_lead_updates()->'leads' ? lb::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a LockedOn import is not his'); end if;

  -- on a lead's home: a step on its timeline, a fact, a tie, a job with no lead
  foreach k in array array['step', 'tie', 'job'] loop
    if k = 'step' then insert into public.property_timelines (property_id) select h2 where not exists (select 1 from public.property_timelines where property_id = h2 and closed_at is null); delete from public.lead_worked where id = h2;
      insert into public.timeline_steps (timeline_id, stage, title, created_by) select t.id, 1, 'Rb', 'RB-agent@example.com' from public.property_timelines t where t.property_id = h2 and t.closed_at is null returning id into w;
      if coalesce(( exists (select 1 from public.lead_worked where id = h2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a timeline step is stamped'); end if; delete from public.lead_worked where id = h2; if coalesce(( public.agent_lead_updates()->'leads' ? lb::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and read'); end if; delete from public.timeline_steps where id = w;
    elsif k = 'tie' then insert into public.property_ties (property_id, other_id, words, made_at, made_by) values (h3, h2, 'Rb', now(), 'rb-agent@example.com') returning id into w; if coalesce(( public.agent_lead_updates()->'leads' ? lb::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a home tied in'); end if; delete from public.property_ties where id = w;
    else insert into public.crm_tasks (title, source, property_id) values ('Rb', 'diary', h2); delete from public.lead_worked where id = h2; if coalesce(( public.agent_lead_updates()->'leads' ? lb::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a job on the home with no lead'); end if; delete from public.crm_tasks where property_id = h2 and lead_id is null; end if;
    delete from public.lead_worked where id in (lb, h2); if coalesce(( not public.agent_lead_updates()->'leads' ? lb::text), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and with that gone it is not: ' || k); end if;
  end loop;
  insert into public.property_fact_values (property_id, key, value, source, recorded_by) values (h1, 'cv', '1', 'council', 'rb-agent@example.com'); if coalesce(( (public.agent_lead_updates()->'leads'->>la::text)::timestamptz < now()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what the council lookup files by itself is not his'); end if;
  insert into public.property_fact_values (property_id, key, value, source, recorded_by) values (h1, 'cv', '1', 'tim', 'rb-agent@example.com'); if coalesce(( (public.agent_lead_updates()->'leads'->>la::text)::timestamptz >= now()), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a fact about the home'); end if;
  insert into public.claude_filings (at, kind, state, words, print, tags, settled_at, settled_by) values (now() - interval '20 days', 'ask', 'done', 'Rb', gen_random_uuid()::text, jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', lb)), now() - interval '1 hour', 'tim');
  if coalesce(( (public.agent_lead_updates()->'leads'->>lb::text)::timestamptz = now() - interval '1 hour'), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what Claude asked goes by the day he said yes'); end if;

  -- a stamp never gets in the way of Claude's Undo
  k := public.claude_seen(ld, null); insert into public.lead_worked values (ld, now()); if coalesce(( k = public.claude_seen(ld, null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('Claude''s Undo reads a lead the same with a stamp or without'); end if;

  -- many at once
  for i in 1..400 loop insert into public.properties (address, profile_only) values ((10000 + i) || ' Rbmany Street, Rbvale', true) returning id into h2; insert into public.leads (kind, property_id, contact_id, place) values ('seller', h2, cb, 'Rb') returning id into lb; insert into public.crm_communications (channel, direction, occurred_at) values ('call', 'out', now()) returning id into m1; insert into public.crm_communication_links (communication_id, lead_id) select m1, lb; end loop;
  execute 'discard plans'; t0 := clock_timestamp(); r := public.agent_lead_updates(); i := extract(milliseconds from clock_timestamp() - t0);
  if coalesce(( i < 2000 and (select count(*) from jsonb_object_keys(r->'leads')) >= 400), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('400 more leads in under two seconds'); end if;

set local lock_timeout = '5s';
drop function if exists public.agent_lead_updates();
drop trigger if exists lead_worked_on on public.leads;
drop trigger if exists lead_worked_on on public.crm_tasks;
drop trigger if exists lead_worked_on on public.crm_profiles;
drop trigger if exists lead_worked_on on public.lead_people;
drop trigger if exists lead_worked_on on public.properties;
drop trigger if exists lead_worked_on on public.property_timelines;
drop trigger if exists lead_worked_on on public.timeline_steps;
drop function if exists public.lead_worked_on();
drop table if exists public.lead_worked;
  if coalesce(( funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')
    and trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal) and tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the undo leaves nothing'); end if;
  raise exception 'ROLLBACK % right, % wrong. As it stands % ms, with 400 more leads % ms.%', n_ok, (length(bad) - length(replace(bad, E'\n', ''))), ms, i, bad;
end $t$;
