-- 084: Every home's timeline at once, touch points, and homes tied together (onboarding/PIPELINE-PLAN.md, part B). Goes on last of the
-- four: 083, then 081, 082 and this.
-- Tim's go-ahead to build: his tap, 25 December 2026, 9:56am, "Yes, build all three parts". Written and tested on the local stand-in only
-- (tests/pipeline-time-rollback.js, tests/pipeline-time-race.js); NOT applied. 084 is a holding number.
--
-- Additive. No existing function, trigger, policy, table or stored row is changed:
--   property_ties           new: two homes Tim has tied together, in his own words, for what no other record says ("a neighbour who said they
--                           would sell after them"). One row per pair, whichever home it was written on. Taking a tie off ends the row, it is
--                           never deleted, and Undo opens it again.
--   agent_home_timelines    new: every open home on Leads with its stages, target, touch points ahead and ties, in one call.
--   agent_home_ties         new: one home's ties with the reason for each, its open tasks, and the calls and visits made.
--   agent_home_tie          new: add a tie, take one off, or undo that.
--   property_ties_follow    new trigger on leads: when a lead at a place kept only for it is joined to the record already at that address
--                           (agent_lead_use_record), the ties written on the old place go with the lead. It can never stop a lead being saved.
-- No date is kept here: stages, dates and targets are the shared timeline's (073, 075), read and never written. Nothing here sends anything.
-- Only Tim reads any of it, and no function a seller may call returns a touch point, a tie or this list.
--
-- Interest is not owning (081): each reader below names the roles it means.
do $$ begin if to_regclass('public.map_points') is null then raise exception '084 needs 082 first'; end if; end $$;
set local lock_timeout = '5s';

-- ── 1. Ties ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
create table public.property_ties (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties(id) on delete cascade,
  other_id uuid not null references public.properties(id) on delete cascade,
  words text not null check (length(btrim(words)) between 1 and 300),
  made_at timestamptz not null default now(),
  made_by text not null default '' check (length(made_by) <= 254),
  ended_at timestamptz,
  ended_by text check (ended_by is null or length(ended_by) <= 254),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (property_id <> other_id),
  check (ended_by is null or ended_at is not null)
);
comment on table public.property_ties is '084: two homes tied together by Tim, in his words, for what no other record says. One row per pair. property_id: the home the words were written on. A tie taken off is ended, never deleted. Ties the portal can read from its own records are not kept here (property_tie_rows).';
create unique index property_ties_pair on public.property_ties (least(property_id, other_id), greatest(property_id, other_id));
create index property_ties_property on public.property_ties (property_id);
create index property_ties_other on public.property_ties (other_id);
alter table public.property_ties enable row level security;
create policy "property_ties_agent_read" on public.property_ties for select to authenticated using (public.is_agent());
revoke all on public.property_ties from public, anon, authenticated;
grant select on public.property_ties to authenticated;
create trigger touch_property_ties before update on public.property_ties for each row execute function public.touch_updated();

-- ── 2. Reading (internal) ────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- who owns which home now: the people on its file, and its owners. Never an interest, never someone archived, and never at a home that has
-- settled: the seller on that file has moved out. Sold but not settled is still the seller's
create function public.property_owners_now() returns table (property_id uuid, contact_id uuid) language sql stable set search_path = public as $$
  select o.property_id, o.contact_id from (
    select x.property_id, x.contact_id from public.crm_property_links x where x.is_current and x.role in ('owner', 'vendor')
    union
    select y.property_id, y.contact_id from public.property_people y where y.role = 'owner') o
    join public.crm_contacts c on c.id = o.contact_id and c.archived_at is null
    join public.properties p on p.id = o.property_id and (p.profile_only or p.stage <> 'settled')
$$;
-- whose the touch points of a home are: its owners now, and those on its open seller lead as an owner or selling together. Never an adviser, a
-- neighbour, a developer, family or anyone else on that lead: what is noted with them alone may be about another home
create function public.property_touch_people() returns table (property_id uuid, contact_id uuid) language sql stable set search_path = public as $$
  select o.property_id, o.contact_id from public.property_owners_now() o
  union
  select l.property_id, lp.contact_id from public.leads l join public.lead_people lp on lp.lead_id = l.id and lp.part in ('owner', 'co_owner') where l.kind = 'seller' and l.status = 'open' and l.property_id is not null
$$;
-- the homes on Leads: an open seller lead's place, and a property file at Appraisal or Coming to market. The colour (pk) by agent_pipeline's own
-- rule: a file by its agreement; a lead by the stage Tim chose for LockedOn's status word, else a lead
create function public.property_homes_open() returns table (property_id uuid, pk text) language sql stable set search_path = public as $$
  select p.id, case when f.has then case when exists (select 1 from public.agreements g where g.property_id = p.id and g.status = 'countersigned') then 'list' else 'appr' end
      else coalesce((select q.stage from public.leads l
          cross join lateral (select x.stage from public.lockedon_records x where x.lead_id = l.id and x.kind = 'property' and x.stage in ('lead', 'appr', 'list') order by x.said_at desc, x.id limit 1) q
         where l.property_id = p.id and l.kind = 'seller' and l.status = 'open' and l.became_file_at is null order by array_position(array['list', 'appr', 'lead'], q.stage) limit 1), 'lead') end
    from public.properties p cross join lateral (select not p.profile_only and p.stage in ('appraisal', 'questionnaire', 'plan', 'accepted', 'agreement', 'signed') as has) f
   where not public.property_is_removed(p.id)
     and (f.has or exists (select 1 from public.leads l where l.property_id = p.id and l.kind = 'seller' and l.status = 'open' and l.became_file_at is null))
$$;
-- the key a home is on the map by, as agent_pipeline gives it: its address, else its open seller lead's words for the place
create function public.property_place_key(p_id uuid) returns text language sql stable set search_path = public as $$
  select coalesce(public.map_key((select p.address from public.properties p where p.id = p_id)),
    (select public.map_key(l.place) from public.leads l where l.property_id = p_id and l.kind = 'seller' and l.status = 'open' and l.became_file_at is null order by l.created_at desc, l.id limit 1))
$$;
-- every tie there is, or those of one home, each with what says so. kind:
--   wants    who owns a and is interested in b (word: enquired, open_home or viewing; day)
--   owns     who owns both
--   people   who owns a, who2 owns b, and they are linked on the person record (word: what who2 is to who)
--   told     who owns a and told Tim about the lead at b
--   hand     Tim's own tie, in his words, written on a
create function public.property_tie_rows(p_one uuid default null) returns table (a uuid, b uuid, kind text, who uuid, who2 uuid, word text, day date, tie uuid) language sql stable set search_path = public as $$
  with own as materialized (select o.property_id, o.contact_id from public.property_owners_now() o),
  t as (
    select o.property_id a, x.property_id b, 'wants' kind, o.contact_id who, null::uuid who2, case x.role when 'enquirer' then 'enquired' when 'open_home_attendee' then 'open_home' else 'viewing' end as word, x.started_on as day, null::uuid as tie
      from own o join public.crm_property_links x on x.contact_id = o.contact_id and x.is_current and x.role in ('enquirer', 'open_home_attendee', 'viewing')
     where x.property_id <> o.property_id and not exists (select 1 from own z where z.property_id = x.property_id and z.contact_id = o.contact_id)
    union all
    select o.property_id, z.property_id, 'owns', o.contact_id, null, null, null, null from own o join own z on z.contact_id = o.contact_id and z.property_id > o.property_id
    union all
    select o.property_id, z.property_id, 'people', o.contact_id, z.contact_id, r.relationship, null, null
      from public.crm_relationships r join own o on o.contact_id = r.from_contact_id join own z on z.contact_id = r.to_contact_id
     where z.property_id <> o.property_id and (r.ended_on is null or r.ended_on > public.timeline_today())
       and not exists (select 1 from own m join own n on n.contact_id = m.contact_id where m.property_id = o.property_id and n.property_id = z.property_id)
    union all
    select o.property_id, l.property_id, 'told', o.contact_id, null, null, null, null
      from public.leads l join own o on o.contact_id = l.told_by_contact_id
     where l.kind = 'seller' and (l.status = 'open' or l.became_file_at is not null) and l.property_id <> o.property_id and not exists (select 1 from own z where z.property_id = l.property_id and z.contact_id = o.contact_id)
    union all
    select y.property_id, y.other_id, 'hand', null, null, y.words, public.timeline_nzday(y.made_at), y.id from public.property_ties y where y.ended_at is null
  )
  select distinct t.a, t.b, t.kind, t.who, t.who2, t.word, t.day, t.tie from t
   where (p_one is null or p_one in (t.a, t.b)) and not public.property_is_removed(t.a) and not public.property_is_removed(t.b)
$$;

-- ── 3. Tim's functions ───────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- every open home at once: its stages with a date, target, touch points from today on (open tasks and the timeline's own steps not done), and
-- the pairs tied together. lengths: how long each whole template's stages usually are, for the ghosts, as on the one home's chart
create function public.agent_home_timelines() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare td date := public.timeline_today(); hs jsonb; ts jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with h as materialized (select o.property_id, o.pk from public.property_homes_open() o),
  who as materialized (select o.property_id, o.contact_id from public.property_touch_people() o join h on h.property_id = o.property_id),
  tk as materialized (select k.id, k.title, k.property_id, k.lead_id, k.contact_id, public.timeline_nzday(k.due_at) d from public.crm_tasks k where k.done_at is null and k.due_at is not null and public.timeline_nzday(k.due_at) >= td),
  -- whose task it is: the home's, its seller lead's, or its people's when it is for no home and no lead (082's rule)
  tch as (select h.property_id, k.d, k.title, 'task' kind, k.id from tk k join h on h.property_id = k.property_id
      union select l.property_id, k.d, k.title, 'task', k.id from tk k join public.leads l on l.id = k.lead_id and l.kind = 'seller' join h on h.property_id = l.property_id
      union select w.property_id, k.d, k.title, 'task', k.id from tk k join who w on w.contact_id = k.contact_id where k.property_id is null and k.lead_id is null
      union select t.property_id, s.on_date, s.title, 'step', s.id from public.timeline_steps s join public.property_timelines t on t.id = s.timeline_id and t.closed_at is null join h on h.property_id = t.property_id where s.done_at is null and s.on_date >= td)
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('property_id', h.property_id, 'pk', h.pk, 'id', t.id, 'stage', t.stage, 'target_kind', nullif(t.target_kind, 'none'), 'target_date', t.target_date,
      'open_ended', nullif(t.open_ended, false), 'template_key', t.template_key,
      'stages', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('stage', s.stage, 'starts_on', s.starts_on, 'ends_on', s.ends_on, 'start_confirmed', nullif(s.start_confirmed, false), 'end_confirmed', nullif(s.end_confirmed, false))) order by s.stage)
          from public.timeline_stages s where s.timeline_id = t.id and (s.starts_on is not null or s.ends_on is not null)),
      'touches', x.j)) order by h.property_id), '[]'::jsonb) into hs
    from h left join public.property_timelines t on t.property_id = h.property_id and t.closed_at is null
    left join (select c.property_id, jsonb_agg(jsonb_build_object('day', c.d, 'title', c.title, 'kind', c.kind) order by c.d, c.title, c.id) j from tch c group by c.property_id) x on x.property_id = h.property_id;
  with h as materialized (select o.property_id from public.property_homes_open() o)
  select coalesce(jsonb_agg(distinct jsonb_build_array(least(r.a, r.b), greatest(r.a, r.b))), '[]'::jsonb) into ts
    from public.property_tie_rows() r join h x on x.property_id = r.a join h y on y.property_id = r.b;
  return jsonb_build_object('today', td, 'homes', hs, 'ties', ts,
    'lengths', (select coalesce(jsonb_object_agg(g.key, g.lengths), '{}'::jsonb) from public.timeline_templates g where g.kind = 'whole'));
end $$;

-- one home: what it is tied in with and why, the ties taken off, its open tasks, and the calls and visits made in this round of owners. same: any
-- other open home on record at this very address (the map's key), with its timeline's steps, so its touch points can be shown here too
create function public.agent_home_ties(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p public.properties; ps uuid[]; ls uuid[]; tj jsonb; ej jsonb; kj jsonb; mj jsonb; sj jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into p from public.properties where id = p_property;
  if p.id is null or public.property_is_removed(p.id) then raise exception 'That home is not on record'; end if;
  ls := array(select l.id from public.leads l where l.property_id = p.id and l.kind = 'seller');
  ps := array(select o.contact_id from public.property_touch_people() o where o.property_id = p.id);
  -- mine: this home is a (the owner's home, or the one the words were written on)
  select coalesce(jsonb_agg(jsonb_build_object('property_id', o.id, 'address', o.address, 'place', (select l.place from public.leads l where l.property_id = o.id and l.kind = 'seller' order by (l.status = 'open') desc, l.created_at desc, l.id limit 1),
      'pk', (select h.pk from public.property_homes_open() h where h.property_id = o.id), 'file_stage', case when not o.profile_only then o.stage end,
      'stage', t.stage, 'go', s.starts_on, 'go_confirmed', coalesce(s.start_confirmed, false), 'why', q.why) order by q.hand desc, o.address, o.id), '[]'::jsonb) into tj
    from (select case when r.a = p.id then r.b else r.a end oid, bool_or(r.kind = 'hand') hand,
        jsonb_agg(jsonb_strip_nulls(jsonb_build_object('kind', r.kind, 'mine', r.a = p.id, 'who', nullif(public.lockedon_name(r.who), ''), 'who2', nullif(public.lockedon_name(r.who2), ''), 'word', r.word, 'day', r.day, 'tie', r.tie))
          order by (r.kind = 'hand') desc, array_position(array['wants', 'owns', 'told', 'people'], r.kind), r.day desc nulls last, r.who, r.who2, r.word) why
      from public.property_tie_rows(p.id) r group by 1) q
    join public.properties o on o.id = q.oid
    left join public.property_timelines t on t.property_id = o.id and t.closed_at is null
    left join public.timeline_stages s on s.timeline_id = t.id and s.stage = 5;
  select coalesce(jsonb_agg(jsonb_build_object('id', y.id, 'property_id', o.id, 'address', o.address, 'words', y.words, 'ended_at', y.ended_at) order by y.ended_at desc, y.id), '[]'::jsonb) into ej
    from public.property_ties y join public.properties o on o.id = case when y.property_id = p.id then y.other_id else y.property_id end
   where p.id in (y.property_id, y.other_id) and y.ended_at is not null and not public.property_is_removed(o.id);
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', k.id, 'title', k.title, 'day', public.timeline_nzday(k.due_at), 'lead_id', k.lead_id, 'contact_id', k.contact_id)) order by k.due_at nulls last, k.id), '[]'::jsonb) into kj
    from public.crm_tasks k where k.done_at is null and (k.property_id = p.id or k.lead_id = any (ls) or (k.property_id is null and k.lead_id is null and k.contact_id = any (ps)));
  -- calls and visits: a call, a meeting, a knock on the door or an open home. Not a note, a sighting or a message. One noted with a person only
  -- counts at their home, one that names a home or a lead only there (the rule tasks have)
  select coalesce(jsonb_agg(j order by d desc, i), '[]'::jsonb) into mj from (select m.id i, public.timeline_nzday(m.occurred_at) d,
      jsonb_strip_nulls(jsonb_build_object('id', m.id, 'channel', m.channel, 'day', public.timeline_nzday(m.occurred_at), 'summary', nullif(left(m.summary, 300), ''),
        'who', (select nullif(public.lockedon_name(x.contact_id), '') from public.crm_communication_links x where x.communication_id = m.id and x.contact_id is not null order by x.created_at, x.id limit 1))) j
      from public.crm_communications m where m.channel in ('call', 'meeting', 'door_knock', 'open_home') and m.occurred_at <= now() and (p.cycle_at is null or m.occurred_at >= p.cycle_at)
        and m.id in (select x.communication_id from public.crm_communication_links x where x.property_id = p.id or x.lead_id = any (ls)
          or (x.contact_id = any (ps) and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and (y.property_id is not null or y.lead_id is not null))))
      order by m.occurred_at desc, m.id limit 60) q;
  select coalesce(jsonb_agg(jsonb_build_object('property_id', o.id, 'steps', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', s.id, 'stage', s.stage, 'title', s.title, 'on_date', s.on_date, 'at_time', nullif(s.at_time, ''), 'done_at', s.done_at)) order by s.on_date, s.id), '[]'::jsonb)
      from public.timeline_steps s join public.property_timelines t on t.id = s.timeline_id and t.closed_at is null where t.property_id = o.id and s.on_date is not null)) order by o.id), '[]'::jsonb) into sj
    from public.property_homes_open() o(id, pk) where o.id <> p.id and exists (select 1 from public.property_homes_open() h where h.property_id = p.id) and public.property_place_key(o.id) = public.property_place_key(p.id);
  return jsonb_build_object('property_id', p.id, 'ties', tj, 'ended', ej, 'tasks', kj, 'made', mj, 'same', sj);
end $$;

-- a tie: {do: add, property, other, words} | {do: remove, id} | {do: undo, id}. Undo opens again a tie taken off, exactly as it was.
-- Adding a pair he once took off opens the same row with the new words, so there is only ever one row a pair.
-- Locks: the two homes for key share, never waiting for them (agent_lead_use_record holds two places in its own order, then their ties, so
-- waiting could tangle with it), then the one row. An ordinary save of a home does not hold that lock, so this is hardly ever refused.
create function public.agent_home_tie(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare x uuid; y uuid; w text := btrim(regexp_replace(coalesce(p->>'words', ''), '\s+', ' ', 'g')); i uuid; t public.property_ties; what text := p->>'do';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if what = 'add' then
    x := nullif(p->>'property', '')::uuid; y := nullif(p->>'other', '')::uuid;
    if x is null or y is null then raise exception 'Choose the other home'; end if;
    if x = y then raise exception 'That is the same home'; end if;
    if length(w) < 1 then raise exception 'Say how the two are tied, in a few words'; end if;
    if length(w) > 300 then raise exception 'Keep it under 300 characters'; end if;
    begin perform 1 from public.properties where id in (x, y) order by id for key share nowait;
    exception when lock_not_available then raise exception 'One of the two homes is being changed just now. Try again'; end;
    if (select count(*) from public.properties o where o.id in (x, y) and not public.property_is_removed(o.id)
        and (o.address <> '' or exists (select 1 from public.leads l where l.property_id = o.id and l.kind = 'seller'))) <> 2 then raise exception 'That home is not on record now'; end if;
    insert into public.property_ties as z (property_id, other_id, words, made_by) values (x, y, w, public.timeline_me())
      on conflict (least(property_id, other_id), greatest(property_id, other_id)) do update set property_id = excluded.property_id, other_id = excluded.other_id, words = excluded.words, made_at = now(), made_by = excluded.made_by, ended_at = null, ended_by = null
      where z.ended_at is not null returning z.id into i;
    if i is null then raise exception 'Those two homes are tied already'; end if;
    return jsonb_build_object('id', i);
  end if;
  if what is distinct from 'remove' and what is distinct from 'undo' then raise exception 'Nothing to do'; end if;
  select * into t from public.property_ties where id = nullif(p->>'id', '')::uuid for update;
  if t.id is null then raise exception 'That tie is not there now'; end if;
  if what = 'remove' then
    if t.ended_at is not null then raise exception 'That tie is off already'; end if;
    update public.property_ties set ended_at = now(), ended_by = public.timeline_me() where id = t.id;
  else
    if t.ended_at is null then raise exception 'That tie is back already'; end if;
    if public.property_is_removed(t.property_id) or public.property_is_removed(t.other_id) then raise exception 'One of the two homes is in Removed. Bring it back first'; end if;
    update public.property_ties set ended_at = null, ended_by = null where id = t.id;
  end if;
  return jsonb_build_object('id', t.id);
end $$;

-- ── 4. A lead joined to the record already at its address takes its ties with it ─────────────────────────────────────────────────────
-- the old place is left with no address and no lead (agent_lead_use_record), so a tie on it would never be seen again. A tie between the two
-- places themselves ends; one to a home the new place is already tied to keeps the row that stands. It catches its own errors, as 073's do.
create function public.property_ties_follow() returns trigger language plpgsql security definer set search_path = public as $$
declare t public.property_ties; k public.property_ties; o uuid;
begin
  begin
    if new.kind = 'seller' and old.property_id is not null and new.property_id is not null and new.property_id <> old.property_id
      and exists (select 1 from public.properties q where q.id = old.property_id and q.profile_only) and not exists (select 1 from public.leads l where l.property_id = old.property_id) then
      for t in select * from public.property_ties where old.property_id in (property_id, other_id) order by id for update loop
        o := case when t.property_id = old.property_id then t.other_id else t.property_id end;
        select * into k from public.property_ties where id <> t.id and least(property_id, other_id) = least(o, new.property_id) and greatest(property_id, other_id) = greatest(o, new.property_id) for update;
        if o = new.property_id or k.id is not null then
          if k.id is not null and k.ended_at is not null and t.ended_at is null then update public.property_ties set words = t.words, made_at = t.made_at, made_by = t.made_by, ended_at = null, ended_by = null,
              property_id = case when t.property_id = o then o else new.property_id end, other_id = case when t.property_id = o then new.property_id else o end where id = k.id; end if;
          update public.property_ties set ended_at = now(), ended_by = public.timeline_me() where id = t.id and ended_at is null;
        else
          update public.property_ties set property_id = case when property_id = old.property_id then new.property_id else property_id end, other_id = case when other_id = old.property_id then new.property_id else other_id end where id = t.id;
        end if;
      end loop;
    end if;
  exception when others then
    insert into public.shared_record_log (what, detail) values ('property_ties_follow', jsonb_build_object('lead', new.id, 'error', sqlerrm));
  end;
  return null;
end $$;
create trigger property_ties_follow after update of property_id on public.leads for each row execute function public.property_ties_follow();

-- ── 5. Grants ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
revoke all on function public.agent_home_timelines(), public.agent_home_ties(uuid), public.agent_home_tie(jsonb) from public, anon;
grant execute on function public.agent_home_timelines(), public.agent_home_ties(uuid), public.agent_home_tie(jsonb) to authenticated;
-- internal: nobody calls these directly
revoke all on function public.property_owners_now(), public.property_touch_people(), public.property_homes_open(), public.property_place_key(uuid), public.property_tie_rows(uuid), public.property_ties_follow() from public, anon, authenticated;
