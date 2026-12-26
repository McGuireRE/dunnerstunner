-- 108: Every home's timeline at once, touch points, and homes tied together (onboarding/PIPELINE-PLAN.md, part B). Goes on last,
-- after 107_pipeline_map (and so after 099, leads and people as tiles, 101, Contact chips, and 103, Outreach), and stops by itself without it.
-- Tim's go-ahead to build: his tap, 25 December 2026, 9:56am, "Yes, build all three parts". Written and tested on the local stand-in only
-- (tests/pipeline-time-rollback.js, tests/pipeline-time-race.js); NOT applied.
--
-- Additive. No existing trigger, policy, table or stored row is changed, and three functions gain lines marked 108 (section 5):
--   property_ties           new: two homes Tim has tied together, in his own words, for what no other record says ("a neighbour who said they
--                           would sell after them"). One row per pair, whichever home it was written on. Taking a tie off ends the row, it is
--                           never deleted, and Undo opens it again.
--   agent_home_timelines    new: every open home on Leads with its stages, target, touch points ahead and ties, in one call.
--   agent_home_ties         new: one home's ties with the reason for each, its open tasks, and the calls and visits made.
--   agent_home_tie          new: add a tie, take one off, or undo that.
--   property_ties_follow    new trigger on leads: when a lead at a place kept only for it is joined to the record already at that address
--                           (agent_lead_use_record), the ties written on the old place go with the lead. It can never stop a lead being saved.
--   double_known, double_plan, agent_home_double_join   097's (the first and last as 107 left them, the second as 103 did), whole, with only the lines marked 108
--                           added:
--                           joining two records of one home on the doubles page takes the ties along too, one row a pair, never a tie of a
--                           home to itself, and the page says so first.
-- No date is kept here: stages, dates and targets are the shared timeline's (073, 075), read and never written. Nothing here sends anything.
-- Only Tim reads any of it, and no function a seller may call returns a touch point, a tie or this list.
--
-- Interest is not owning (099): each reader below names the roles it means.

-- if a table it touches is busy, the whole migration gives up after 5 seconds rather than holding up the live site. Try again if so.
set local lock_timeout = '5s';
do $$ begin if to_regclass('public.map_points') is null then raise exception 'STOPPED: 108 goes on after 107 (the pipeline on a map), and 107 is not here. Nothing was changed. Put 107 on first'; end if; end $$;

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
comment on table public.property_ties is '108: two homes tied together by Tim, in his words, for what no other record says. One row per pair. property_id: the home the words were written on. A tie taken off is ended, never deleted. Ties the portal can read from its own records are not kept here (property_tie_rows).';
create unique index property_ties_pair on public.property_ties (least(property_id, other_id), greatest(property_id, other_id));
create index property_ties_property on public.property_ties (property_id);
create index property_ties_other on public.property_ties (other_id);
alter table public.property_ties enable row level security;
create policy "property_ties_agent_read" on public.property_ties for select to authenticated using (public.is_agent());
revoke all on public.property_ties from public, anon, authenticated;
grant select on public.property_ties to authenticated;
create trigger touch_property_ties before update on public.property_ties for each row execute function public.touch_updated();

-- ── 2. Reading (internal) ────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- who owns which home: the people on its file, and its owners. Never an interest, and never someone archived. A home that has settled still has its
-- seller here, so the calls, visits and tasks on its page stay; that it is no longer theirs counts only for ties (own, in property_tie_rows)
create function public.property_owners_now() returns table (property_id uuid, contact_id uuid) language sql stable set search_path = public as $$
  select o.property_id, o.contact_id from (
    select x.property_id, x.contact_id from public.crm_property_links x where x.is_current and x.role in ('owner', 'vendor')
    union
    select y.property_id, y.contact_id from public.property_people y where y.role = 'owner') o
    join public.crm_contacts c on c.id = o.contact_id and c.archived_at is null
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
  -- (once a home has settled the seller on that file has moved out, so it ties to nothing through them. Sold but not settled is still theirs)
  with own as materialized (select o.property_id, o.contact_id from public.property_owners_now() o join public.properties p on p.id = o.property_id and (p.profile_only or p.stage <> 'settled')),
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
  -- whose task it is: the home's, its seller lead's, or its people's when it is for no home and no lead (107's rule)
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
   where p.id in (y.property_id, y.other_id) and y.ended_at is not null and not public.property_is_removed(o.id)
     and (o.address <> '' or exists (select 1 from public.leads l where l.property_id = o.id and l.kind = 'seller'));   -- (not a place left empty when its lead was joined to another record)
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
    if exists (select 1 from public.properties o where o.id in (t.property_id, t.other_id) and o.address = '' and not exists (select 1 from public.leads l where l.property_id = o.id and l.kind = 'seller')) then raise exception 'That home is not on record now'; end if;
    update public.property_ties set ended_at = null, ended_by = null where id = t.id;
  end if;
  return jsonb_build_object('id', t.id);
end $$;

-- ── 4. A lead joined to the record already at its address takes its ties with it ─────────────────────────────────────────────────────
-- the ties of one home, on another from now on: ended ones too, so each can still be put back. One row a pair: where the other home is tied to the
-- new one already, the row that stands is kept (one that was off there opens with the words that came) and this one ends. A tie between the two ends
create function public.property_ties_move(p_old uuid, p_new uuid) returns void language plpgsql security definer set search_path = public as $$
declare t public.property_ties; k public.property_ties; o uuid;
begin
  if p_old is null or p_new is null or p_old = p_new then return; end if;
  for t in select * from public.property_ties where p_old in (property_id, other_id) order by id for update loop
    o := case when t.property_id = p_old then t.other_id else t.property_id end;
    select * into k from public.property_ties where id <> t.id and least(property_id, other_id) = least(o, p_new) and greatest(property_id, other_id) = greatest(o, p_new) for update;
    if o = p_new or k.id is not null then
      if k.id is not null and k.ended_at is not null and t.ended_at is null then update public.property_ties set words = t.words, made_at = t.made_at, made_by = t.made_by, ended_at = null, ended_by = null,
          property_id = case when t.property_id = o then o else p_new end, other_id = case when t.property_id = o then p_new else o end where id = k.id; end if;
      update public.property_ties set ended_at = now(), ended_by = public.timeline_me() where id = t.id and ended_at is null;
    else
      update public.property_ties set property_id = case when property_id = p_old then p_new else property_id end, other_id = case when other_id = p_old then p_new else other_id end where id = t.id;
    end if;
  end loop;
end $$;
-- the old place is left with no address and no lead (agent_lead_use_record), so a tie on it would never be seen again. It catches its own errors, as 073's do.
create function public.property_ties_follow() returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    if new.kind = 'seller' and old.property_id is not null and new.property_id is not null and new.property_id <> old.property_id
      and exists (select 1 from public.properties q where q.id = old.property_id and q.profile_only) and not exists (select 1 from public.leads l where l.property_id = old.property_id) then
      perform public.property_ties_move(old.property_id, new.property_id);
    end if;
  exception when others then
    insert into public.shared_record_log (what, detail) values ('property_ties_follow', jsonb_build_object('lead', new.id, 'error', sqlerrm));
  end;
  return null;
end $$;
create trigger property_ties_follow after update of property_id on public.leads for each row execute function public.property_ties_follow();

-- ── 5. Two records of one home joined on the doubles page (097) ──────────────────────────────────────────────────────────────────────
-- 097 lists every column that points at a home and refuses to join when it meets one it doesn't know. So its list gains the two of property_ties: a
-- join then holds the ties still, sees one changed since he looked, and writes which it moved on the file that went, as it does for everything
-- else (double_take, double_mark and double_moving all go by the list, so they need no line). The page says what will move (double_plan), and joining moves them. There is no tap to undo a join, here
-- as for the rest. double_plan is 103's and the other
-- two are 107's, whole, with only the lines marked 108 added.
do $guard$ declare x record; begin   -- (compared without their whole-line comments)
  for x in select * from (values ('double_known(text)', 'cbb09b1643e2f440ed82495648bebde1'), ('double_plan(text,uuid,uuid)', '9c3b8825fb415ba85f6b1d563b9389ae'), ('agent_home_double_join(uuid,uuid,text)', '88c09590253ae6ac2b909d4018b88de6')) q(f, m) loop
    if (select md5(regexp_replace(p.prosrc, E'\n[ \t]*--[^\n]*', '', 'g')) from pg_proc p where p.oid = to_regprocedure('public.' || x.f)) is distinct from x.m then
      raise exception 'STOPPED: % is not the one the migrations before this left, so 108 would undo a change to it. Nothing was changed. Read it again and put 108''s marked lines into it', x.f; end if;
  end loop;
end $guard$;
create or replace function public.double_known(p_kind text) returns table (col text, does text, note text)
language sql immutable set search_path = public as $$
  select x.col, x.does, x.note from (values
    -- people: every foreign key to crm_contacts
    ('person', 'agreement_people.contact_id', 'moves', 'only on a draft nobody has signed; a sent or signed one makes that person the one to keep'),
    ('person', 'aml_files.contact_id', 'stops', 'an ID check'),
    ('person', 'area_reports.contact_id', 'moves', 'area reports made for them; a copy already sent never changes'),
    ('person', 'appraisal_priorities.contact_id', 'stops', 'answers given while signed in'),
    ('person', 'crm_communication_links.contact_id', 'moves', 'calls and visits; one already on the person kept is not repeated'),
    ('person', 'crm_contact_changes.contact_id', 'stays', 'the change history of the record that went, and it never changes'),
    ('person', 'crm_contact_methods.contact_id', 'stays', 'numbers and emails are copied to the person kept, with any opt-out; the record that went keeps its own'),
    ('person', 'crm_contact_tags.contact_id', 'stays', 'tags are copied to the person kept'),
    ('person', 'crm_profiles.contact_id', 'moves', 'what they want; where the person kept already has one, it goes into the notes'),
    ('person', 'crm_property_links.contact_id', 'stays', 'places are copied to the person kept, and end on the record that went'),
    ('person', 'crm_relationships.from_contact_id', 'moves', 'the people around them; never one already there'),
    ('person', 'crm_relationships.to_contact_id', 'moves', 'the people around them; never one already there'),
    ('person', 'crm_tasks.contact_id', 'moves', 'next steps'),
    ('person', 'first_visit_people.contact_id', 'moves', 'who was at a First visit'),
    ('person', 'lead_people.contact_id', 'moves', 'their goals; on a goal with both, the two rows become one'),
    ('person', 'leads.contact_id', 'moves', 'their goals'),
    ('person', 'leads.told_by_contact_id', 'moves', 'who told Tim'),
    ('person', 'outreach_rows.contact_id', 'moves', 'letters and flyers they answered; what happened to each stays in its own history'),   -- 103
    ('person', 'outreach_stops.contact_id', 'moves', 'a "do not contact": every one goes with them and holds as it did, and it then holds for both names'),   -- 103
    ('person', 'person_links.contact_id', 'moves', 'which row in the portal is them'),
    ('person', 'person_links.doubt_contact_id', 'moves', 'a "Same person?" waiting on them'),
    ('person', 'property_document_events.contact_id', 'stays', 'history, and it never changes'),
    ('person', 'property_documents.contact_id', 'moves', 'their photos and documents; where each file is kept never changes'),
    ('person', 'property_people.contact_id', 'moves', 'the people on a property file; the name and email on the file stay as typed'),
    ('person', 'qa_answers.contact_id', 'moves', 'their answers to the portal''s questions'),
    ('person', 'ql_listings.vendor_contact_id', 'moves', 'a Quiet List home they are selling'),
    ('person', 'report_signups.contact_id', 'moves', 'the sales report and sale texts sign-up; the sign-up itself is not touched, so nobody is texted twice'),
    ('person', 'lockedon_records.contact_id', 'moves', 'what LockedOn has said of them; its do-not-contact mark is on the person kept'),   -- 107
    -- homes: every foreign key to properties
    ('home', 'agreements.property_id', 'stays', 'a draft never moves: its address, facts and people would go onto the home kept at its next save. So the home with one is kept, unless both have one'),
    ('home', 'appraisal_doc_opens.property_id', 'stops', 'a sent appraisal that was opened'),
    ('home', 'appraisal_events.property_id', 'stops', 'a sent appraisal'),
    ('home', 'appraisal_priorities.property_id', 'stops', 'answers given while signed in'),
    ('home', 'appraisal_snapshots.property_id', 'stops', 'a sent appraisal'),
    ('home', 'appraisal_vendor_plans.property_id', 'stops', 'what the owner planned on a sent appraisal'),
    ('home', 'appraisal_views.property_id', 'moves', 'draft appraisals; a sent one stops the join'),
    ('home', 'appraisal_withdrawals.property_id', 'stops', 'a sent appraisal'),
    ('home', 'area_reports.property_id', 'moves', 'area reports made for that home; a copy already sent never changes'),
    ('home', 'buyer_feedback.property_id', 'stops', 'marketing has started'),
    ('home', 'buyer_plans.property_id', 'stays', 'a home holds one buyer plan: the home with one is kept, unless both have one'),
    ('home', 'buyer_profiles.property_id', 'stays', 'with the buyer plan'),
    ('home', 'campaign_stats.property_id', 'stops', 'marketing has started'),
    ('home', 'council_lookups.property_id', 'stays', 'a public record looked up for that file; it can be looked up again'),
    ('home', 'council_use_log.property_id', 'stays', 'a history of lookups, and it never changes'),
    ('home', 'crm_communication_links.property_id', 'moves', 'calls and visits; one already on the home kept is not repeated'),
    ('home', 'crm_profiles.property_id', 'moves', 'what a person wants for that home'),
    ('home', 'crm_property_links.property_id', 'stays', 'who owns it is copied to the home kept, and ends on the file that went'),
    ('home', 'crm_tasks.property_id', 'moves', 'next steps'),
    ('home', 'first_visits.property_id', 'stays', 'a First visit writes its facts onto its own file at each save, so it never moves: the home with one is kept, unless both have one'),
    ('home', 'leads.property_id', 'moves', 'goals'),
    ('home', 'named_shares.property_id', 'stops', 'a sent appraisal that was shared'),
    ('home', 'offer_agreements.property_id', 'stops', 'an offer'),
    ('home', 'offer_blanks.property_id', 'stops', 'an offer form'),
    ('home', 'offer_confirm_holds.property_id', 'stops', 'an offer'),
    ('home', 'offer_deposit_holders.property_id', 'stops', 'an offer'),
    ('home', 'offer_documents.property_id', 'stops', 'an offer'),
    ('home', 'offer_drafts.property_id', 'stops', 'an offer'),
    ('home', 'offer_events.property_id', 'stops', 'an offer'),
    ('home', 'offer_holds.property_id', 'stops', 'an offer'),
    ('home', 'offer_links.property_id', 'stops', 'an offer'),
    ('home', 'offer_mail_drafts.property_id', 'stops', 'an offer'),
    ('home', 'offer_mail_log.property_id', 'stops', 'an offer'),
    ('home', 'offer_requests.property_id', 'stops', 'an offer'),
    ('home', 'offer_rounds.property_id', 'stops', 'an offer'),
    ('home', 'offer_signings.property_id', 'stops', 'an offer'),
    ('home', 'person_links.property_id', 'moves', 'with the row each one is about'),
    ('home', 'prelistings.property_id', 'moves', 'an appointment, only when the home kept has none; one that was sent stops the join'),
    ('home', 'property_document_events.property_id', 'stays', 'history, and it never changes'),
    ('home', 'property_documents.property_id', 'moves', 'photos and documents Tim filed; where each file is kept never changes'),
    ('home', 'property_events.property_id', 'stays', 'history, and it never changes'),
    ('home', 'property_fact_values.property_id', 'stays', 'what each source said about the home, and it never changes'),
    ('home', 'property_forms.property_id', 'stops', 'a document after signing'),
    ('home', 'property_inspections.property_id', 'stays', 'as a First visit; one that was sent stops the join'),
    ('home', 'property_offers.property_id', 'stops', 'an offer'),
    ('home', 'property_people.property_id', 'moves', 'people on the file; one already on the home kept, or taken off a file, stays'),
    ('home', 'property_profile.property_id', 'stays', 'the facts chosen for that file; the home kept keeps its own'),
    ('home', 'property_rooms.property_id', 'stays', 'with the First visit'),
    ('home', 'property_timelines.property_id', 'stays', 'a home holds one timeline, and the home kept has its own'),
    ('home', 'qa_answers.property_id', 'moves', 'answers Tim filled in, where the home kept has none to that question'),
    ('home', 'ql_listings.property_id', 'stops', 'marketing has started'),
    ('home', 'lockedon_records.property_id', 'moves', 'what LockedOn has said of the home'),   -- 107
    ('home', 'property_ties.property_id', 'moves', 'homes he tied to it; one row a pair, so one already on the home kept stands'),   -- 108
    ('home', 'property_ties.other_id', 'moves', 'homes he tied to it, written on the other one'),   -- 108
    -- goals: every foreign key to leads
    ('goal', 'area_reports.lead_id', 'moves', 'area reports made for it; a copy already sent never changes'),
    ('goal', 'crm_communication_links.lead_id', 'moves', 'calls and visits'),
    ('goal', 'crm_profiles.lead_id', 'moves', 'what they want; where the goal kept already has it, it goes into the notes'),
    ('goal', 'crm_tasks.lead_id', 'moves', 'steps; a goal has one open step, so where both do, the second goes into the notes'),
    ('goal', 'lead_people.lead_id', 'moves', 'people not already on the goal kept'),
    ('goal', 'outreach_rows.lead_id', 'moves', 'the letter or flyer the goal came from'),   -- 103
    ('goal', 'property_notes.lead_id', 'moves', 'notes about the home'),
    ('goal', 'report_signups.lead_id', 'moves', 'the sign-up the goal came from; nothing is sent'),
    ('goal', 'lockedon_records.lead_id', 'moves', 'what LockedOn has said of it'),   -- 107
    -- columns that point at one of the three without a key
    ('home', 'record_shelf.record_id', 'stays', 'the shelf itself: the file that goes is put on it'),
    ('home', 'qa_answers.source_ref', 'moves', 'who they had in mind for the home, kept under the home itself; it goes with its answer'),
    ('home', 'offer_hits.property_id', 'stops', 'an offer form that was opened'),
    ('goal', 'person_links.source_id', 'stays', 'the row that says whose goal it was; the closed goal keeps its person'),
    ('person', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('person', 'doubles_told_apart.b', 'stays', 'a pair already told apart'),
    ('home', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('home', 'doubles_told_apart.b', 'stays', 'a pair already told apart'),
    ('goal', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('goal', 'doubles_told_apart.b', 'stays', 'a pair already told apart')
  ) x(kind, col, does, note) where x.kind = p_kind
$$;

create or replace function public.double_plan(p_kind text, p_keep uuid, p_go uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare m text[] := '{}'; s text[] := '{}'; e text[] := '{}'; no text := ''; x text; n int; k int; kn text; gc public.crm_contacts; kc public.crm_contacts; kp public.properties; gp public.properties; gl public.leads; kl public.leads; r record; formal boolean; came text[]; had text[];
begin
  if p_kind = 'person' then
    kn := public.person_shown(p_keep);
    if public.person_formal(p_go) <> '' then no := 'The other record ' || public.person_formal(p_go) || ', so that one must be kept'; end if;
    select * into gc from public.crm_contacts where id = p_go; select * into kc from public.crm_contacts where id = p_keep;
    if btrim(coalesce(gc.notes, '')) <> '' then m := m || 'the note'::text; end if;
    select count(*) filter (where q.kind in ('mobile', 'phone')), count(*) filter (where q.kind = 'email') into n, k from public.crm_contact_methods q where q.contact_id = p_go
       and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.value_norm = q.value_norm and (z.kind = q.kind or (z.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone'))));
    if n > 0 then m := m || public.double_n(n, 'number', 'numbers'); end if; if k > 0 then m := m || public.double_n(k, 'email', 'emails'); end if;
    select count(*) into n from public.leads g where g.contact_id = p_go or g.id in (select y.lead_id from public.lead_people y where y.contact_id = p_go); if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.contact_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.contact_id = p_go and y.lead_id is null and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.property_documents y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'photo or document', 'photos and documents'); end if;
    select count(distinct y.property_id) into n from public.crm_property_links y where y.contact_id = p_go and y.is_current; if n > 0 then m := m || public.double_n(n, 'home they are linked to', 'homes they are linked to'); end if;
    select count(*) into n from public.crm_relationships y where (y.from_contact_id = p_go and y.to_contact_id <> p_keep) or (y.to_contact_id = p_go and y.from_contact_id <> p_keep); if n > 0 then m := m || public.double_n(n, 'person around them', 'people around them'); end if;
    select count(*) into n from public.area_reports y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    select count(*) into n from public.outreach_rows y where y.contact_id = p_go; if n > 0 then m := m || public.double_n(n, 'letter or flyer', 'letters and flyers'); end if;   -- 103
    select count(*) into n from public.outreach_stops y where y.contact_id = p_go and y.lifted_at is null and y.kind = 'asked'; if n > 0 then m := m || public.double_n(n, 'request not to be contacted', 'requests not to be contacted'); end if;   -- 103
    if public.outreach_join_words(p_go, p_keep) <> '' then s := s || public.outreach_join_words(p_go, p_keep); end if;   -- 103
    if exists (select 1 from public.report_signups y where y.contact_id = p_go) then m := m || 'the sales report sign-up'::text; end if;
    if public.person_join_words(p_go, p_keep) <> '' then s := s || ('Where the two differ, ' || kn || ' keeps what is there and the other goes in the notes: ' || public.person_join_words(p_go, p_keep) || '.'); end if;
    if gc.marketing_consent = 'opted_out' or kc.marketing_consent = 'opted_out' or (kc.marketing_consent = 'opted_in' and (gc.status = 'do_not_contact' or exists (select 1 from public.crm_contact_methods y where y.contact_id = p_go and y.kind = 'email' and y.opted_out_at is not null))) or (gc.status = 'do_not_contact' and kc.status = 'deceased') then s := s || 'One of them said no to emails from you, so that stays a no.'::text; end if;
    if 'deceased' in (gc.status, kc.status) then s := s || 'Stays marked as having died.'::text; elsif 'do_not_contact' in (gc.status, kc.status) then s := s || 'Stays marked do not contact.'::text; end if;
    for r in select split_part(q.address, ',', 1) ad from public.property_people y join public.property_people z on z.property_id = y.property_id and z.contact_id = p_keep and z.role <> 'former' join public.properties q on q.id = y.property_id where y.contact_id = p_go and y.role <> 'former' group by q.address order by q.address loop
      s := s || ('Both are on the file for ' || coalesce(nullif(btrim(r.ad), ''), 'a home with no address yet') || ', so it lists the same person twice until you take one off there.'); end loop;
    e := array(select distinct q.value_norm from public.crm_contact_methods q where q.contact_id in (p_go, p_keep) and q.kind = 'email' and coalesce(q.value_norm, '') <> '' and q.got is distinct from 'found' order by 1);   -- as qa_mine reads them
  elsif p_kind = 'home' then
    select * into gp from public.properties where id = p_go; select * into kp from public.properties where id = p_keep;
    x := public.home_block_short(p_go);
    if x <> '' then no := x || ' (the other one), so that one must be kept';
    elsif kp.profile_only and not gp.profile_only then no := 'The other one is a property file, so that one must be kept';
    elsif public.home_holds(p_go, 'agreement') and not public.home_holds(p_keep, 'agreement') then no := 'The other one has a draft agreement, so that one must be kept';   -- these three write onto their own file as they are saved
    elsif public.home_holds(p_go, 'visit') and not public.home_holds(p_keep, 'visit') then no := 'The other one has a First visit or rooms, so that one must be kept';
    elsif public.home_holds(p_go, 'check') and not public.home_holds(p_keep, 'check') then no := 'The other one has a disclosures check, so that one must be kept';
    elsif public.home_holds(p_go, 'buyers') and not public.home_holds(p_keep, 'buyers') then no := 'The other one has a buyer plan, so that one must be kept'; end if;
    formal := public.property_remove_block(p_keep) <> '';
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_go;
    if n > 0 then m := m || public.double_n(n, 'photo', 'photos'); end if; if k > 0 then m := m || public.double_n(k, 'document', 'documents'); end if;
    select count(*) into n from public.leads g where g.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'goal', 'goals'); end if;
    select count(*) into n from public.property_people y where y.property_id = p_go and y.role <> 'former' and not public.home_person_there(p_keep, y.id);
    if n > 0 then m := m || public.double_n(n, 'person', 'people'); if formal then s := s || 'People come across as a contact, not an owner, because this file has something signed or sent.'::text; end if; end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' is already on the one you keep, so is not added again.' else ' are already on the one you keep, so are not added again.' end); end if;
    select string_agg(coalesce(nullif(btrim(y.legal_name), ''), nullif(btrim(y.pref_name), ''), y.email), ' and ' order by y.position), count(*) into x, n from public.property_people y where y.property_id = p_go and y.role <> 'former' and public.home_person_there(p_keep, y.id) and not public.home_person_there(p_keep, y.id, true);
    if x is not null then s := s || (x || case when n = 1 then ' was taken off the one you keep, so is not added again.' else ' were taken off the one you keep, so are not added again.' end); end if;
    -- a way to reach someone that only the other file has is said, never added for him: an email on a file opens it
    for r in select coalesce(nullif(btrim(g.legal_name), ''), nullif(btrim(g.pref_name), ''), 'Someone on both') nm, case when btrim(coalesce(g.email, '')) <> '' and not bool_or(btrim(coalesce(z.email, '')) <> '') then btrim(g.email) end em,
               case when btrim(coalesce(g.phone, '')) <> '' and not bool_or(btrim(coalesce(z.phone, '')) <> '') then btrim(g.phone) end ph
               from public.property_people g join public.property_people z on z.property_id = p_keep and z.role <> 'former' and ((g.contact_id is not null and z.contact_id = g.contact_id) or (btrim(g.email) <> '' and lower(btrim(z.email)) = lower(btrim(g.email)))
                 or (btrim(g.legal_name) <> '' and public.norm_name(z.legal_name) = public.norm_name(g.legal_name) and (btrim(g.email) = '' or btrim(z.email) = '')))
              where g.property_id = p_go and g.role <> 'former' group by g.id, g.legal_name, g.pref_name, g.email, g.phone, g.position order by g.position, g.id loop
      if r.em is not null or r.ph is not null then s := s || ('For ' || r.nm || ', the one you keep has no ' || concat_ws(' or ', case when r.em is not null then 'email' end, case when r.ph is not null then 'phone number' end) || '. The other one has ' || concat_ws(' and ', r.em, r.ph) || ': add it yourself if you want it there.'); end if;
    end loop;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.property_id = p_go and y.lead_id is null and y.done_at is null; if n > 0 then m := m || public.double_n(n, 'next step', 'next steps'); end if;
    if exists (select 1 from public.crm_profiles y where y.property_id = p_go and public.want_words(y) <> '') then m := m || 'what they want'::text; end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then m := m || public.double_n(n, 'answer you filled in', 'answers you filled in'); end if;
    select count(*) into n from public.qa_answers x1 where x1.property_id = p_go and exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x1.question_key and y.contact_id is not distinct from x1.contact_id);
    if n > 0 then s := s || (case when n = 1 then 'One answer is on both. The other one''s stays' else n || ' answers are on both. The other one''s stay' end || ' on the file in Removed.'); end if;
    select count(*) into n from public.appraisal_views y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'draft appraisal', 'draft appraisals'); end if;
    select count(*) into n from public.area_reports y where y.property_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    -- 108: the homes he tied to it. One both are tied to is said with the words that come off, since the ones on the home kept stand
    select count(*) into n from public.property_ties y cross join lateral (select case when y.property_id = p_go then y.other_id else y.property_id end o) q where y.ended_at is null and p_go in (y.property_id, y.other_id) and q.o <> p_keep and not public.property_is_removed(q.o)   -- 108
       and not exists (select 1 from public.property_ties z where z.ended_at is null and p_keep in (z.property_id, z.other_id) and q.o in (z.property_id, z.other_id)); if n > 0 then m := m || public.double_n(n, 'tie to another home', 'ties to other homes'); end if;   -- 108
    for r in select q.w, coalesce(nullif(btrim(h.address), ''), 'a home with no address yet') ad from public.property_ties y cross join lateral (select case when y.property_id = p_go then y.other_id else y.property_id end o, rtrim(y.words, '. ') w) q join public.properties h on h.id = q.o where y.ended_at is null and p_go in (y.property_id, y.other_id) and not public.property_is_removed(q.o)   -- 108
               and exists (select 1 from public.property_ties z where z.ended_at is null and p_keep in (z.property_id, z.other_id) and q.o in (z.property_id, z.other_id) and q.o <> p_keep) order by h.address, y.id loop   -- 108
      s := s || ('Both are tied to ' || r.ad || '. The words on the one you keep stay, and the other one''s come off: ' || r.w || '.'); end loop;   -- 108
    if exists (select 1 from public.property_ties y where y.ended_at is null and p_go in (y.property_id, y.other_id) and p_keep in (y.property_id, y.other_id)) then s := s || 'The two are tied to each other. That tie comes off.'::text; end if;   -- 108
    -- only one of these to a home: the one kept keeps its own
    if no = '' and public.home_holds(p_go, 'buyers') then s := s || 'Both have a buyer plan. The other one''s stays on the file in Removed.'::text; end if;
    if no = '' and public.campaign_package_there(p_go) then s := s || (case when public.campaign_package_there(p_keep) then 'Both have a marketing package. The other one''s stays on the file in Removed.'
      else 'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.' end); end if;   -- 098
    if no = '' and public.home_holds(p_go, 'visit') then s := s || 'Both have a First visit or rooms. The other one''s stay on the file in Removed.'::text; end if;
    if no = '' and exists (select 1 from public.agreements y where y.property_id = p_go) then s := s || 'Both have an agreement started. The other one''s draft stays on the file in Removed.'::text; end if;
    if exists (select 1 from public.prelistings y where y.property_id = p_go) then
      if public.home_holds(p_keep, 'appointment') then s := s || 'Both have an appointment. The other one''s stays on the file in Removed.'::text;
      elsif public.home_appointment_off(p_keep, p_go) <> '' then s := s || ('The other one''s appointment is with ' || public.home_appointment_off(p_keep, p_go) || ', who was taken off the one you keep, so it stays on the file in Removed.');
      else m := m || 'the appointment'::text; came := array(select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_go and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity')); end if; end if;
    -- who could open the one he keeps once signed in: said whenever the join adds an email to it, by a person or by the appointment
    had := array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_keep and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' union select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_keep and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity'));
    came := coalesce(came, '{}') || array(select lower(btrim(y.email)) from public.property_people y where y.property_id = p_go and y.role <> 'former' and btrim(coalesce(y.email, '')) <> '' and not public.home_person_there(p_keep, y.id));
    if not came <@ had then e := array(select distinct x1 from unnest(had || came) x1 order by 1); end if;
    if no = '' and public.home_holds(p_go, 'check') then s := s || 'Both have a disclosures check. The other one''s stays on the file in Removed.'::text; end if;
    select count(*) into n from public.timeline_steps t join public.property_timelines tl on tl.id = t.timeline_id where tl.property_id = p_go;
    if n > 0 then s := s || ('Each has its own timeline. The other one''s, with ' || public.double_n(n, 'step', 'steps') || ', stays on the file in Removed.'); end if;
    if exists (select 1 from public.property_fact_values y where y.property_id = p_go) or exists (select 1 from public.council_lookups y where y.property_id = p_go) or gp.found <> '{}'::jsonb
       or gp.description <> '{}'::jsonb or gp.disclosures <> '{}'::jsonb or btrim(coalesce(gp.title_ref, '')) <> '' then
      s := s || 'The facts about the home (rooms, title, council details) stay as they are on the one you keep. The other one''s stay on the file in Removed.'::text; end if;
    if public.sales_prop_key(gp.address) is not null and public.sales_prop_key(kp.address) is null and exists (select 1 from public.property_notes y where y.prop_key = public.sales_prop_key(gp.address) and y.removed_at is null) then
      s := s || 'The one you keep has no suburb. Its notes are kept under the full address, so add the suburb to see them there.'::text; end if;
  else
    select * into gl from public.leads where id = p_go; select * into kl from public.leads where id = p_keep;
    if btrim(gl.notes) <> '' or btrim(gl.said) <> '' then m := m || 'the notes'::text; end if;
    select count(*) into n from public.property_notes y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'note about the home', 'notes about the home'); end if;
    select count(distinct y.communication_id) into n from public.crm_communication_links y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'call or visit', 'calls and visits'); end if;
    select count(*) into n from public.crm_tasks y where y.lead_id = p_go and y.done_at is not null; if n > 0 then m := m || public.double_n(n, 'step done', 'steps done'); end if;
    if exists (select 1 from public.crm_tasks y where y.lead_id = p_go and y.done_at is null) then
      if exists (select 1 from public.crm_tasks y where y.lead_id = p_keep and y.done_at is null) then s := s || 'Both have a next step. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'the next step'::text; end if; end if;
    select count(*) into n from public.lead_people y where y.lead_id = p_go and not exists (select 1 from public.lead_people z where z.lead_id = p_keep and z.contact_id = y.contact_id); if n > 0 then m := m || public.double_n(n, 'more person', 'more people'); end if;
    if exists (select 1 from public.crm_profiles y where y.lead_id = p_go and public.want_words(y) <> '') then
      if exists (select 1 from public.crm_profiles y where y.lead_id = p_keep) then s := s || 'Both say what they want. The one you keep stays, and the other goes in the notes.'::text; else m := m || 'what they want'::text; end if; end if;
    select count(*) into n from public.area_reports y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'area report', 'area reports'); end if;
    select count(*) into n from public.outreach_rows y where y.lead_id = p_go; if n > 0 then m := m || public.double_n(n, 'letter or flyer', 'letters and flyers'); end if;   -- 103
    if gl.lockedon_added_at is not null then s := s || 'Nothing on LockedOn changes.'::text; end if;
  end if;
  if no = '' then
    x := public.double_strangers(p_kind, p_go);
    if x <> '' then no := 'The other one is also used by something newer that joining doesn''t know about yet (' || x || '), so it can''t be joined into this one'; end if;
  end if;
  return jsonb_build_object('ok', no = '', 'why', no, 'moves', to_jsonb(m), 'stays', to_jsonb(s), 'emails', to_jsonb(e));
end $$;

CREATE OR REPLACE FUNCTION public.agent_home_double_join(p_keep uuid, p_go uuid, p_seen text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare back jsonb; kp public.properties; gp public.properties; moved jsonb; formal boolean; r record; pin jsonb; lk uuid; n int; k0 text; k1 text; me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254); held boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform public.double_take('home', p_keep, p_go);
  back := public.double_ready('home', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into kp from public.properties where id = p_keep; select * into gp from public.properties where id = p_go;
  formal := public.property_remove_block(p_keep) <> '';
  moved := public.double_moving('home', p_go);
  held := public.home_holds(p_keep, 'appointment');   -- read once, before anything moves
  -- photos and documents Tim filed (a signed one would have stopped the join): the row moves, the file stays where it is
  perform set_config('app.home_join', 'on', true);
  update public.property_documents set property_id = p_keep where property_id = p_go;
  perform set_config('app.home_join', 'off', true);
  -- drafts
  update public.appraisal_views set property_id = p_keep where property_id = p_go and status <> 'sent';
  update public.record_shelf set kept = kept - 'with_property' where kind = 'appraisal' and record_id in (select v.id from public.appraisal_views v where v.property_id = p_keep) and kept->>'with_property' = p_go::text;
  if not held and public.home_appointment_off(p_keep, p_go) = '' then update public.prelistings set property_id = p_keep where property_id = p_go; end if;
  -- people not already on the one kept, and never one taken off a file. Each row's link to its person is held still while the file changes (072)
  select coalesce(max(x.position), 0) into n from public.property_people x where x.property_id = p_keep;
  for r in select x.id, x.role from public.property_people x where x.property_id = p_go and x.role <> 'former' and not public.home_person_there(p_keep, x.id) order by x.position, x.id loop
    n := n + 1; select x.id into lk from public.person_links x where x.source = 'property_people' and x.source_id = r.id;
    pin := public.contact_pin(lk);
    update public.property_people set property_id = p_keep, position = n, role = case when formal then 'contact' else r.role end where id = r.id;
    perform public.contact_unpin(pin, (select x.contact_id from public.person_links x where x.id = lk));
  end loop;
  update public.person_links x set property_id = p_keep, updated_at = now() where x.property_id = p_go
     and not (x.source = 'property_people' and exists (select 1 from public.property_people y where y.id = x.source_id and y.property_id = p_go))
     and not (x.source = 'prelisting' and exists (select 1 from public.prelistings y where y.id = x.source_id and y.property_id = p_go))
     and not (x.source = 'agreement_people' and exists (select 1 from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = x.source_id and a.property_id = p_go));
  update public.crm_property_links y set started_on = case when y.is_current then greatest(y.started_on, x.started_on) else x.started_on end, is_current = true, ended_on = null from public.crm_property_links x   -- 099: someone interested in both, the same how: one interest, the later date
   where x.property_id = p_go and x.is_current and x.role in ('enquirer', 'open_home_attendee', 'viewing') and y.property_id = p_keep and y.contact_id = x.contact_id and y.role = x.role;   -- 099
  -- who owns it, and was: copied where the home kept doesn't have that person in that part already, then ended on the one that goes
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
    select x.contact_id, p_keep, x.role, x.is_current, x.started_on, x.ended_on, x.notes, x.source from public.crm_property_links x where x.property_id = p_go on conflict (contact_id, property_id, role) do nothing;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = p_go and is_current;
  -- goals, steps, calls and visits, what people want, and answers Tim filled in
  update public.leads set property_id = p_keep, place = left(btrim(kp.address), 300), became_file_at = case when not kp.profile_only and became_file_at is null and status = 'open' then now() else became_file_at end where property_id = p_go;
  perform public.lockedon_repoint('property_id', p_go, p_keep);   -- 107: what LockedOn has said of it
  perform public.property_ties_move(p_go, p_keep);   -- 108: the homes he tied to it. The leads moved just above may have taken them already (property_ties_follow), and then there is nothing left to do
  update public.crm_tasks set property_id = p_keep where property_id = p_go;
  update public.crm_communication_links x set property_id = p_keep where x.property_id = p_go
     and not exists (select 1 from public.crm_communication_links y where y.communication_id = x.communication_id and y.property_id = p_keep and y.contact_id is not distinct from x.contact_id and y.role = x.role);
  update public.crm_profiles set property_id = p_keep where property_id = p_go;
  update public.qa_answers x set property_id = p_keep, source_ref = case when x.source_ref = p_go then p_keep else x.source_ref end where x.property_id = p_go and not exists (select 1 from public.qa_answers y where y.property_id = p_keep and y.question_key = x.question_key and y.contact_id is not distinct from x.contact_id)
     and (x.question_key <> 'wd_in_mind' or x.by_vendor or x.id in (select (public.buyers_words_row(p_go, q.who)).id from (select null::uuid who union all select y.id from public.property_people y where y.property_id in (p_go, p_keep) and y.role <> 'former') q))
     and not (x.source_ref = p_go and exists (select 1 from public.qa_answers y where y.question_key = x.question_key and y.source = x.source and y.source_ref = p_keep));   -- 085: the words its page shows, not older ones beneath them, nor a second answer kept under the home itself
  -- 085 finds who they had in mind through the person or the visit it was written under. Where that stays on the file that goes, it is kept
  -- under the same person on the home kept, else under the home itself; if there are words there already, it stays with its file
  for r in select a.id, vp.first_visit_id fv, g.id gid, g.property_id gp, g.contact_id gc, btrim(g.email) ge, public.norm_name(g.legal_name) gn from public.qa_answers a
             left join public.first_visit_people vp on vp.id = a.source_ref left join public.property_people g on g.id = coalesce(vp.property_person_id, a.source_ref)
            where a.property_id = p_keep and a.question_key = 'wd_in_mind' and not a.by_vendor
              and (g.property_id = p_go or exists (select 1 from public.first_visits f where f.property_id = p_go and f.id in (vp.first_visit_id, a.source_ref))) order by a.answered_at desc, a.id loop
    lk := case when r.gp = p_keep then r.gid else (select k.id from public.property_people k where k.property_id = p_keep and k.role <> 'former' and ((r.gc is not null and k.contact_id = r.gc) or (r.ge <> '' and lower(btrim(k.email)) = lower(r.ge))
       or (r.gn <> '' and public.norm_name(k.legal_name) = r.gn and (r.ge = '' or btrim(k.email) = ''))) order by k.position, k.id limit 1) end;
    if (public.buyers_words_row(p_keep, lk)).id is not null then
      update public.qa_answers set property_id = p_go where id = r.id;
    else
      -- older words on the file that goes may still hold that place (an earlier join left them): they stay there without it
      update public.qa_answers y set source_ref = null from public.qa_answers a where a.id = r.id and y.id <> r.id and y.question_key = a.question_key and y.source = a.source and y.source_ref = coalesce(lk, p_keep) and y.property_id is distinct from p_keep;
      update public.qa_answers set source_ref = coalesce(lk, p_keep) where id = r.id;
    end if;
  end loop;
  -- area reports, as a save that points one at another home does it (086): what it gave the other profile is forgotten, so it only ever fills a blank here
  update public.area_reports set property_id = p_keep, gave = '{}'::jsonb where property_id = p_go;
  -- notes about the home are kept by address: under the kept home's own when it has a whole one
  k0 := public.sales_prop_key(gp.address); k1 := public.sales_prop_key(kp.address);
  if k0 is not null and k1 is not null and k0 <> k1 and not exists (select 1 from public.properties o where o.id <> p_go and public.sales_prop_key(o.address) = k0) then update public.property_notes set prop_key = k1 where prop_key = k0; end if;
  -- a goal's place that isn't a file yet is made one first (059 keeps a goal's place off the shelf); then Removed, by the one way there is
  if gp.profile_only then update public.properties set profile_only = false where id = p_go; end if;
  perform public.agent_property_shelve(p_go, 'remove');
  -- the Diary's pointer, when its migration is there: a note written with no signal for the home that went lands on the one kept
  if exists (select 1 from pg_attribute a where a.attrelid = 'public.properties'::regclass and a.attname = 'replaced_by' and not a.attisdropped) then
    execute 'update public.properties set replaced_by = null where id = $1 and replaced_by = $2' using p_keep, p_go;
    execute 'update public.properties set replaced_by = $1 where id = $2 or replaced_by = $2' using p_keep, p_go;   -- and one that went before follows on, so there is never a chain
  end if;
  update public.record_shelf set kept = kept || jsonb_build_object('joined_to', p_keep, 'joined_address', btrim(kp.address), 'joined', jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'profile_only', gp.profile_only, 'notes_key', k0, 'moved', moved)) where kind = 'property' and record_id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', btrim(kp.address));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $function$;

-- ── 6. Grants ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
revoke all on function public.agent_home_timelines(), public.agent_home_ties(uuid), public.agent_home_tie(jsonb) from public, anon;
grant execute on function public.agent_home_timelines(), public.agent_home_ties(uuid), public.agent_home_tie(jsonb) to authenticated;
-- internal: nobody calls these directly
revoke all on function public.property_owners_now(), public.property_touch_people(), public.property_homes_open(), public.property_place_key(uuid), public.property_tie_rows(uuid), public.property_ties_move(uuid, uuid), public.property_ties_follow() from public, anon, authenticated;
