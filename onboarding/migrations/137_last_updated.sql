-- 137: Leads, Arrange by "Last updated" (Tim, 1 January 2027, 8:50pm: "Yes please. All while maintaining tile, list, or gannt view"). Goes on after 121; it needs
-- nothing from 122 to 136. Written and tested on the local stand-in only (tests/last-updated-rollback.js); NOT applied.
--
-- UPDATED means something done on the lead by Tim, or filed for him by Claude: an edit, note, call, message, visit, step, photo. Never an automatic change, such as
-- somebody opening or signing up on the sales report. leads.updated_at can't say which it was (touch_updated moves it for everything), so it is not used.
--
-- Two halves:
--   what already has its own day and writer is READ where it is kept: diary entries and notes of every kind, changes to a person, notes on a place, photos and
--   files, what Claude filed, first visits, appraisals, and the events on a property, appraisal or agreement where the one acting was Tim. So leads worked on before today count too.
--   what keeps no such day is STAMPED from now on: the lead itself, its steps, its people, what they want, the home's record and its timeline. lead_worked holds one
--   row for a lead or a home, {id, at}, and only when is_agent() says the one signed in is Tim: the sales report, the LockedOn feed and the timed jobs never stamp.
-- Nothing is kept twice: lead_worked holds no name, no words and no copy of anything. It points at nothing by a foreign key, on purpose: claude_seen (111) and the
-- joining of doubles (097) read every table that points at a lead, and a stamp must not stop an Undo or a join.
-- A stamp never waits and never stops a save: where another tap is stamping the same one at that moment, this one leaves it to that.
-- Additive: one table, two functions, six triggers. No column, no policy and no other function is made or changed. Undo: 137_last_updated_undo.sql.

set local lock_timeout = '5s';
do $$ begin
  if to_regprocedure('public.agent_lead_tracks()') is null then raise exception 'STOPPED: 137 goes on after 121 (Leads, Timeline, People), and 121 is not here. Nothing was changed'; end if;
  if to_regclass('public.claude_filings') is null then raise exception 'STOPPED: 137 goes on after 111 (Tell Claude), and 111 is not here. Nothing was changed'; end if;
end $$;

create table public.lead_worked (id uuid primary key, at timestamptz not null);
comment on table public.lead_worked is '137: when Tim last did something to a lead or a home that keeps no day of its own. id: a lead''s or a property''s. Written only by lead_worked_on().';
alter table public.lead_worked enable row level security;
revoke all on public.lead_worked from public, anon, authenticated;

-- the stamp. Its argument is the column that says which lead or home the row is about
create function public.lead_worked_on() returns trigger language plpgsql security definer set search_path = public as $$
declare n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end; o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end; k uuid;
begin
  if not public.is_agent() then return null; end if;
  -- a save that changed nothing is not one
  if tg_op = 'UPDATE' and n - 'updated_at' = o - 'updated_at' then return null; end if;
  k := (coalesce(n, o)->>tg_argv[0])::uuid; if k is null then return null; end if;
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
create trigger lead_worked_on after insert or update or delete on public.crm_tasks for each row execute function public.lead_worked_on('lead_id');
create trigger lead_worked_on after insert or update or delete on public.crm_profiles for each row execute function public.lead_worked_on('lead_id');
create trigger lead_worked_on after insert or update or delete on public.lead_people for each row execute function public.lead_worked_on('lead_id');
create trigger lead_worked_on after update on public.properties for each row execute function public.lead_worked_on('id');
create trigger lead_worked_on after update on public.property_timelines for each row execute function public.lead_worked_on('property_id');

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
    union all select h.contact_id, h.at from public.crm_contact_changes h where lower(h.by) in (select mail from me)
    union all select n.lead_id, greatest(n.created_at, n.updated_at, n.removed_at) from public.property_notes n where n.lead_id is not null
    union all select u.id, d.created_at from public.property_documents d cross join lateral (values (d.property_id), (d.contact_id)) u(id) where u.id is not null and lower(d.created_by) in (select mail from me)
    union all select (t->>'id')::uuid, f.at from public.claude_filings f cross join lateral jsonb_array_elements(f.tags) t where f.state in ('in', 'done')
    union all select t.lead_id, greatest(t.created_at, t.done_at) from public.crm_tasks t where t.lead_id is not null and t.source in ('lead', 'diary')
    union all select e.property_id, e.at from public.property_events e where e.property_id is not null and lower(e.actor) in (select mail from me)
    union all select e.property_id, e.at from public.appraisal_events e where e.property_id is not null and e.kind <> 'opened' and lower(e.actor) in (select mail from me)
    union all select a.property_id, e.at from public.agreement_events e join public.agreements a on a.id = e.agreement_id where a.property_id is not null and lower(e.actor) in (select mail from me)
    union all select v.property_id, v.updated_at from public.appraisal_views v where v.property_id is not null
    union all select i.property_id, i.updated_at from public.property_inspections i),
  -- notes on a place are kept by its address
  placed as materialized (select p.id, public.sales_prop_key(p.address) k from public.properties p where btrim(coalesce(p.address, '')) <> ''),
  done as materialized (select q.id, max(q.at) at from (select id, at from did union all select placed.id, greatest(n.created_at, n.updated_at, n.removed_at) from public.property_notes n join placed on placed.k = n.prop_key) q group by q.id),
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
