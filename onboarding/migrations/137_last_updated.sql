-- 137: Leads, Arrange by "Last updated" (Tim, 1 January 2027, 8:50pm: "Yes please. All while maintaining tile, list, or gannt view"). Goes on after 121; it needs
-- nothing from 122 to 136. Written and tested on the local stand-in only (tests/last-updated-rollback.js); NOT applied.
--
-- UPDATED means something done on the lead by Tim, or filed for him by Claude: an edit, note, call, message, visit, step, photo. Never an automatic change, such as
-- somebody opening or signing up on the sales report. leads.updated_at can't say which it was (touch_updated moves it for everything), so it is not used.
--
-- Two halves:
--   what already has its own day and writer is READ where it is kept: diary entries and notes of every kind, changes to a person, notes on a place, facts about a
--   home, homes tied together, steps set and ticked, photos and files, what Claude filed, first visits, appraisals, and the events on a property, appraisal or
--   agreement where the one acting was Tim. So leads worked on before today count too.
--   what keeps no such day is STAMPED from now on: an edit to the lead itself, its steps, its people, what they want, the home's record and its timeline. lead_worked
--   holds one row for a lead, a home or a person, {id, at}, and only when is_agent() says the one signed in is Tim: the sales report and the timed jobs never stamp.
-- LockedOn never counts, whether by its feed or a file he brings in (which runs under his sign-in, a hundred rows at a time): lockedon_run says so for the stamp, and
-- its changes to a person say so in their label.
-- Nothing is kept twice: lead_worked holds no name, no words and no copy of anything. It points at nothing by a foreign key, on purpose: claude_seen (111) and the
-- joining of doubles (097) read every table that points at a lead, and a stamp must not stop an Undo or a join.
-- A stamp never waits and never stops a save: where another tap is stamping the same one at that moment, this one leaves it to that.
-- Additive: one table, two functions, seven triggers. No column, no policy and no other function is made or changed. Undo: 137_last_updated_undo.sql.

set local lock_timeout = '5s';
do $$ begin
  if to_regprocedure('public.agent_lead_tracks()') is null then raise exception 'STOPPED: 137 goes on after 121 (Leads, Timeline, People), and 121 is not here. Nothing was changed'; end if;
  if to_regclass('public.claude_filings') is null then raise exception 'STOPPED: 137 goes on after 111 (Tell Claude), and 111 is not here. Nothing was changed'; end if;
end $$;

create table public.lead_worked (id uuid primary key, at timestamptz not null);
comment on table public.lead_worked is '137: when Tim last did something to a lead or a home that keeps no day of its own. id: a lead''s, a property''s or a person''s. Written only by lead_worked_on().';
alter table public.lead_worked enable row level security;
revoke all on public.lead_worked from public, anon, authenticated;

-- the stamp. Its arguments are the columns that say what the row is about: the first that is filled in
create function public.lead_worked_on() returns trigger language plpgsql security definer set search_path = public as $$
declare n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end; o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end; k uuid;
begin
  if coalesce(current_setting('app.lockedon_run', true), '') = 'on' or not public.is_agent() then return null; end if;
  -- a save that changed nothing is not one
  if tg_op = 'UPDATE' and n - 'updated_at' = o - 'updated_at' then return null; end if;
  if tg_table_name = 'timeline_steps' then select t.property_id into k from public.property_timelines t where t.id = (coalesce(n, o)->>'timeline_id')::uuid;
  else for i in 0 .. tg_nargs - 1 loop k := coalesce(k, (coalesce(n, o)->>tg_argv[i])::uuid); end loop; end if;
  if k is null then return null; end if;
  -- the follow-up steps the sales report sets itself (069): setting one is automatic, and so is ticking one off because its lead is closed, a file or connected.
  -- His own tick on one counts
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

-- {leads: {<lead id>: time}, homes: {<property id>: time}}, the homes being the property files. One with nothing done on it yet is left out, and the page counts that
-- one from the day it was added. A lead has what was done on it, on its home and with its people; a home what was done on it, on its selling leads and with its owners
create function public.agent_lead_updates() returns jsonb language plpgsql stable security definer set search_path = public set jit = off as $$
declare js jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with me as materialized (select lower(email) mail from public.agents),
  -- everything done, each on what it names: a lead, a home or a person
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
  -- (an agreement: never its appraisal's link, which 135 puts in by itself as he opens one, or as a newer version goes, and notes under his name)
  -- (a fact: only one he put in himself. The council lookup runs by itself when he opens a lead's home, and files what it finds under his name)
  -- notes on a place are kept by its address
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
