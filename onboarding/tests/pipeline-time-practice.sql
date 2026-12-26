set local statement_timeout = '20s';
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

  execute $mig$set local lock_timeout = '5s';
do $$ begin if to_regclass('public.map_points') is null then raise exception 'STOPPED: 108 goes on after 107 (the pipeline on a map), and 107 is not here. Nothing was changed. Put 107 on first'; end if; end $$;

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

create function public.property_owners_now() returns table (property_id uuid, contact_id uuid) language sql stable set search_path = public as $$
  select o.property_id, o.contact_id from (
    select x.property_id, x.contact_id from public.crm_property_links x where x.is_current and x.role in ('owner', 'vendor')
    union
    select y.property_id, y.contact_id from public.property_people y where y.role = 'owner') o
    join public.crm_contacts c on c.id = o.contact_id and c.archived_at is null
$$;
create function public.property_touch_people() returns table (property_id uuid, contact_id uuid) language sql stable set search_path = public as $$
  select o.property_id, o.contact_id from public.property_owners_now() o
  union
  select l.property_id, lp.contact_id from public.leads l join public.lead_people lp on lp.lead_id = l.id and lp.part in ('owner', 'co_owner') where l.kind = 'seller' and l.status = 'open' and l.property_id is not null
$$;
create function public.property_homes_open() returns table (property_id uuid, pk text) language sql stable set search_path = public as $$
  select p.id, case when f.has then case when exists (select 1 from public.agreements g where g.property_id = p.id and g.status = 'countersigned') then 'list' else 'appr' end
      else coalesce((select q.stage from public.leads l
          cross join lateral (select x.stage from public.lockedon_records x where x.lead_id = l.id and x.kind = 'property' and x.stage in ('lead', 'appr', 'list') order by x.said_at desc, x.id limit 1) q
         where l.property_id = p.id and l.kind = 'seller' and l.status = 'open' and l.became_file_at is null order by array_position(array['list', 'appr', 'lead'], q.stage) limit 1), 'lead') end
    from public.properties p cross join lateral (select not p.profile_only and p.stage in ('appraisal', 'questionnaire', 'plan', 'accepted', 'agreement', 'signed') as has) f
   where not public.property_is_removed(p.id)
     and (f.has or exists (select 1 from public.leads l where l.property_id = p.id and l.kind = 'seller' and l.status = 'open' and l.became_file_at is null))
$$;
create function public.property_place_key(p_id uuid) returns text language sql stable set search_path = public as $$
  select coalesce(public.map_key((select p.address from public.properties p where p.id = p_id)),
    (select public.map_key(l.place) from public.leads l where l.property_id = p_id and l.kind = 'seller' and l.status = 'open' and l.became_file_at is null order by l.created_at desc, l.id limit 1))
$$;
create function public.property_tie_rows(p_one uuid default null) returns table (a uuid, b uuid, kind text, who uuid, who2 uuid, word text, day date, tie uuid) language sql stable set search_path = public as $$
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

create function public.agent_home_timelines() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare td date := public.timeline_today(); hs jsonb; ts jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with h as materialized (select o.property_id, o.pk from public.property_homes_open() o),
  who as materialized (select o.property_id, o.contact_id from public.property_touch_people() o join h on h.property_id = o.property_id),
  tk as materialized (select k.id, k.title, k.property_id, k.lead_id, k.contact_id, public.timeline_nzday(k.due_at) d from public.crm_tasks k where k.done_at is null and k.due_at is not null and public.timeline_nzday(k.due_at) >= td),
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

create function public.agent_home_ties(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p public.properties; ps uuid[]; ls uuid[]; tj jsonb; ej jsonb; kj jsonb; mj jsonb; sj jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into p from public.properties where id = p_property;
  if p.id is null or public.property_is_removed(p.id) then raise exception 'That home is not on record'; end if;
  ls := array(select l.id from public.leads l where l.property_id = p.id and l.kind = 'seller');
  ps := array(select o.contact_id from public.property_touch_people() o where o.property_id = p.id);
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

do $guard$ declare x record; begin   -- (compared without their whole-line comments)
  for x in select * from (values ('double_known(text)', 'cbb09b1643e2f440ed82495648bebde1'), ('double_plan(text,uuid,uuid)', '9c3b8825fb415ba85f6b1d563b9389ae'), ('agent_home_double_join(uuid,uuid,text)', '88c09590253ae6ac2b909d4018b88de6')) q(f, m) loop
    if (select md5(regexp_replace(p.prosrc, E'\n[ \t]*--[^\n]*', '', 'g')) from pg_proc p where p.oid = to_regprocedure('public.' || x.f)) is distinct from x.m then
      raise exception 'STOPPED: % is not the one the migrations before this left, so 108 would undo a change to it. Nothing was changed. Read it again and put 108''s marked lines into it', x.f; end if;
  end loop;
end $guard$;
create or replace function public.double_known(p_kind text) returns table (col text, does text, note text)
language sql immutable set search_path = public as $$
  select x.col, x.does, x.note from (values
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
    ('goal', 'area_reports.lead_id', 'moves', 'area reports made for it; a copy already sent never changes'),
    ('goal', 'crm_communication_links.lead_id', 'moves', 'calls and visits'),
    ('goal', 'crm_profiles.lead_id', 'moves', 'what they want; where the goal kept already has it, it goes into the notes'),
    ('goal', 'crm_tasks.lead_id', 'moves', 'steps; a goal has one open step, so where both do, the second goes into the notes'),
    ('goal', 'lead_people.lead_id', 'moves', 'people not already on the goal kept'),
    ('goal', 'outreach_rows.lead_id', 'moves', 'the letter or flyer the goal came from'),   -- 103
    ('goal', 'property_notes.lead_id', 'moves', 'notes about the home'),
    ('goal', 'report_signups.lead_id', 'moves', 'the sign-up the goal came from; nothing is sent'),
    ('goal', 'lockedon_records.lead_id', 'moves', 'what LockedOn has said of it'),   -- 107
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
    select count(*) into n from public.property_ties y cross join lateral (select case when y.property_id = p_go then y.other_id else y.property_id end o) q where y.ended_at is null and p_go in (y.property_id, y.other_id) and q.o <> p_keep and not public.property_is_removed(q.o)   -- 108
       and not exists (select 1 from public.property_ties z where z.ended_at is null and p_keep in (z.property_id, z.other_id) and q.o in (z.property_id, z.other_id)); if n > 0 then m := m || public.double_n(n, 'tie to another home', 'ties to other homes'); end if;   -- 108
    for r in select q.w, coalesce(nullif(btrim(h.address), ''), 'a home with no address yet') ad from public.property_ties y cross join lateral (select case when y.property_id = p_go then y.other_id else y.property_id end o, rtrim(y.words, '. ') w) q join public.properties h on h.id = q.o where y.ended_at is null and p_go in (y.property_id, y.other_id) and not public.property_is_removed(q.o)   -- 108
               and exists (select 1 from public.property_ties z where z.ended_at is null and p_keep in (z.property_id, z.other_id) and q.o in (z.property_id, z.other_id) and q.o <> p_keep) order by h.address, y.id loop   -- 108
      s := s || ('Both are tied to ' || r.ad || '. The words on the one you keep stay, and the other one''s come off: ' || r.w || '.'); end loop;   -- 108
    if exists (select 1 from public.property_ties y where y.ended_at is null and p_go in (y.property_id, y.other_id) and p_keep in (y.property_id, y.other_id)) then s := s || 'The two are tied to each other. That tie comes off.'::text; end if;   -- 108
    if no = '' and public.home_holds(p_go, 'buyers') then s := s || 'Both have a buyer plan. The other one''s stays on the file in Removed.'::text; end if;
    if no = '' and public.campaign_package_there(p_go) then s := s || (case when public.campaign_package_there(p_keep) then 'Both have a marketing package. The other one''s stays on the file in Removed.'
      else 'The marketing package chosen on the other one stays on the file in Removed. Choose it again on the one you keep.' end); end if;   -- 098
    if no = '' and public.home_holds(p_go, 'visit') then s := s || 'Both have a First visit or rooms. The other one''s stay on the file in Removed.'::text; end if;
    if no = '' and exists (select 1 from public.agreements y where y.property_id = p_go) then s := s || 'Both have an agreement started. The other one''s draft stays on the file in Removed.'::text; end if;
    if exists (select 1 from public.prelistings y where y.property_id = p_go) then
      if public.home_holds(p_keep, 'appointment') then s := s || 'Both have an appointment. The other one''s stays on the file in Removed.'::text;
      elsif public.home_appointment_off(p_keep, p_go) <> '' then s := s || ('The other one''s appointment is with ' || public.home_appointment_off(p_keep, p_go) || ', who was taken off the one you keep, so it stays on the file in Removed.');
      else m := m || 'the appointment'::text; came := array(select lower(btrim(y.contact_email)) from public.prelistings y where y.property_id = p_go and btrim(coalesce(y.contact_email, '')) <> '' and y.status <> 'closed' and y.created_at >= coalesce(kp.cycle_at, '-infinity')); end if; end if;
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
  perform set_config('app.home_join', 'on', true);
  update public.property_documents set property_id = p_keep where property_id = p_go;
  perform set_config('app.home_join', 'off', true);
  update public.appraisal_views set property_id = p_keep where property_id = p_go and status <> 'sent';
  update public.record_shelf set kept = kept - 'with_property' where kind = 'appraisal' and record_id in (select v.id from public.appraisal_views v where v.property_id = p_keep) and kept->>'with_property' = p_go::text;
  if not held and public.home_appointment_off(p_keep, p_go) = '' then update public.prelistings set property_id = p_keep where property_id = p_go; end if;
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
  insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source)
    select x.contact_id, p_keep, x.role, x.is_current, x.started_on, x.ended_on, x.notes, x.source from public.crm_property_links x where x.property_id = p_go on conflict (contact_id, property_id, role) do nothing;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where property_id = p_go and is_current;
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
  for r in select a.id, vp.first_visit_id fv, g.id gid, g.property_id gp, g.contact_id gc, btrim(g.email) ge, public.norm_name(g.legal_name) gn from public.qa_answers a
             left join public.first_visit_people vp on vp.id = a.source_ref left join public.property_people g on g.id = coalesce(vp.property_person_id, a.source_ref)
            where a.property_id = p_keep and a.question_key = 'wd_in_mind' and not a.by_vendor
              and (g.property_id = p_go or exists (select 1 from public.first_visits f where f.property_id = p_go and f.id in (vp.first_visit_id, a.source_ref))) order by a.answered_at desc, a.id loop
    lk := case when r.gp = p_keep then r.gid else (select k.id from public.property_people k where k.property_id = p_keep and k.role <> 'former' and ((r.gc is not null and k.contact_id = r.gc) or (r.ge <> '' and lower(btrim(k.email)) = lower(r.ge))
       or (r.gn <> '' and public.norm_name(k.legal_name) = r.gn and (r.ge = '' or btrim(k.email) = ''))) order by k.position, k.id limit 1) end;
    if (public.buyers_words_row(p_keep, lk)).id is not null then
      update public.qa_answers set property_id = p_go where id = r.id;
    else
      update public.qa_answers y set source_ref = null from public.qa_answers a where a.id = r.id and y.id <> r.id and y.question_key = a.question_key and y.source = a.source and y.source_ref = coalesce(lk, p_keep) and y.property_id is distinct from p_keep;
      update public.qa_answers set source_ref = coalesce(lk, p_keep) where id = r.id;
    end if;
  end loop;
  update public.area_reports set property_id = p_keep, gave = '{}'::jsonb where property_id = p_go;
  k0 := public.sales_prop_key(gp.address); k1 := public.sales_prop_key(kp.address);
  if k0 is not null and k1 is not null and k0 <> k1 and not exists (select 1 from public.properties o where o.id <> p_go and public.sales_prop_key(o.address) = k0) then update public.property_notes set prop_key = k1 where prop_key = k0; end if;
  if gp.profile_only then update public.properties set profile_only = false where id = p_go; end if;
  perform public.agent_property_shelve(p_go, 'remove');
  if exists (select 1 from pg_attribute a where a.attrelid = 'public.properties'::regclass and a.attname = 'replaced_by' and not a.attisdropped) then
    execute 'update public.properties set replaced_by = null where id = $1 and replaced_by = $2' using p_keep, p_go;
    execute 'update public.properties set replaced_by = $1 where id = $2 or replaced_by = $2' using p_keep, p_go;   -- and one that went before follows on, so there is never a chain
  end if;
  update public.record_shelf set kept = kept || jsonb_build_object('joined_to', p_keep, 'joined_address', btrim(kp.address), 'joined', jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'profile_only', gp.profile_only, 'notes_key', k0, 'moved', moved)) where kind = 'property' and record_id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', btrim(kp.address));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $function$;

revoke all on function public.agent_home_timelines(), public.agent_home_ties(uuid), public.agent_home_tie(jsonb) from public, anon;
grant execute on function public.agent_home_timelines(), public.agent_home_ties(uuid), public.agent_home_tie(jsonb) to authenticated;
revoke all on function public.property_owners_now(), public.property_touch_people(), public.property_homes_open(), public.property_place_key(uuid), public.property_tie_rows(uuid), public.property_ties_move(uuid, uuid), public.property_ties_follow() from public, anon, authenticated;$mig$;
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
