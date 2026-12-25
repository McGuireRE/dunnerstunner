-- Rollback test for migration 084 (every home's timeline at once, touch points, ties). Run with onboarding/tests/pipeline-time-rollback.js,
-- which puts the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing
-- is kept: no table, index, function, trigger or row.
-- Each check ends "true" when it is right; "false", or words in CAPITALS, mean something was wrong; the first line counts them.
-- Needs 082 applied first. Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as on
-- the local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the
-- block (names Rbsomething, emails at example.com, addresses "9nnn Rbtime Street, Rbvale"), all undone by the final raise. Nothing is emailed
-- or texted. It prints true or false only: never a name, number, address or email from a real row.
do $t$
declare out text := ''; j jsonb; j2 jsonb; x text; n int; ok boolean; t text; td date;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-pt-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  tims text[] := array['agent_home_timelines', 'agent_home_ties', 'agent_home_tie'];
  inner_ text[] := array['property_owners_now', 'property_touch_people', 'property_homes_open', 'property_place_key', 'property_tie_rows', 'property_ties_follow'];
  held text[] := array['properties', 'leads', 'crm_contacts', 'crm_property_links', 'crm_relationships', 'crm_tasks', 'crm_communications', 'property_timelines', 'timeline_steps', 'property_people', 'agreements', 'signatures'];
  fns_before text; trg_before text; pol_before text; before_ jsonb := '{}';
  a uuid; b uuid; c uuid; d uuid; f uuid; g uuid; la uuid; lb uuid; lc uuid; ld uuid; ca uuid; cb uuid; cc uuid; ta uuid; tie_ uuid; tie1 uuid; tie2 uuid; ev uuid; ld2 uuid; h1 uuid;
  s1 uuid; n1 uuid; n2 uuid; l1 uuid; l2 uuid; ce uuid; cz uuid; cy uuid; w1 uuid;
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)); end if;
  if to_regclass('public.map_points') is null then raise exception 'STOPPED: 082 is not here, so 084 was not run'; end if;
  if to_regclass('public.property_ties') is not null then raise exception 'STOPPED: 084 is already applied here'; end if;

  -- ── before 084 ──
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || tgenabled::text, ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  foreach t in array held loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x; before_ := before_ || jsonb_build_object(t, x);
  end loop;

  execute $mig$do $$ begin if to_regclass('public.map_points') is null then raise exception '084 needs 082 first'; end if; end $$;
set local lock_timeout = '5s';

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

create function public.property_owners_now() returns table (property_id uuid, contact_id uuid) language sql stable set search_path = public as $$
  select o.property_id, o.contact_id from (
    select x.property_id, x.contact_id from public.crm_property_links x where x.is_current and x.role in ('owner', 'vendor')
    union
    select y.property_id, y.contact_id from public.property_people y where y.role = 'owner') o
    join public.crm_contacts c on c.id = o.contact_id and c.archived_at is null
    join public.properties p on p.id = o.property_id and (p.profile_only or p.stage <> 'settled')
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
   where p.id in (y.property_id, y.other_id) and y.ended_at is not null and not public.property_is_removed(o.id);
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
    update public.property_ties set ended_at = null, ended_by = null where id = t.id;
  end if;
  return jsonb_build_object('id', t.id);
end $$;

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

revoke all on function public.agent_home_timelines(), public.agent_home_ties(uuid), public.agent_home_tie(jsonb) from public, anon;
grant execute on function public.agent_home_timelines(), public.agent_home_ties(uuid), public.agent_home_tie(jsonb) to authenticated;
revoke all on function public.property_owners_now(), public.property_touch_people(), public.property_homes_open(), public.property_place_key(uuid), public.property_tie_rows(uuid), public.property_ties_follow() from public, anon, authenticated;$mig$;

  -- ── applying 084 changes nothing already here ──
  foreach t in array held loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x;
    out := out || 'no row of ' || t || ' changed: ' || (x = before_->>t) || '; ';
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (tims || inner_);
  out := out || 'no other function, or its grants, changed: ' || (x = fns_before) || '; ';
  out := out || 'the functions 084 makes are the ones named: ' || ((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_)) = cardinality(tims || inner_)) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)) || tgenabled::text, ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname not in ('touch_property_ties', 'property_ties_follow');
  out := out || 'no other trigger changed: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename <> 'property_ties';
  out := out || 'no other policy changed: ' || (x = pol_before) || '; ';
  out := out || 'Tim''s functions: definer, search path public, signed-in only: ' || (select bool_and(p.prosecdef and 'search_path=public' = any (p.proconfig) and has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims)) || '; ';
  out := out || 'the inner ones: nobody, search path public: ' || (select bool_and('search_path=public' = any (p.proconfig) and not has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (inner_)) || '; ';
  out := out || 'nothing 084 makes is open to everyone: ' || (not exists (select 1 from pg_proc p, aclexplode(p.proacl) q where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_) and q.grantee = 0)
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
    update public.properties set stage = 'settled' where id = s1;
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

  -- ── a lead joined to the record already at its address (its own function, 081) ──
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

  -- ── reading changes nothing, and nobody else reads it ──
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.property_timelines q; perform public.agent_home_timelines(), public.agent_home_ties(a);
  out := out || 'asking moves no date and no stage: ' || (x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.property_timelines q)) || '; ';
  perform set_config('request.jwt.claims', stranger, true); set local role authenticated;
  select count(*) into n from public.property_ties; reset role;
  out := out || 'someone else signed in reads no tie: ' || (n = 0) || '; ';
  perform set_config('request.jwt.claims', agent, true); set local role authenticated;
  select count(*) into n from public.property_ties; x := ''; begin insert into public.property_ties (property_id, other_id, words) values (a, f, 'x'); exception when insufficient_privilege then x := 'no'; end; reset role;
  out := out || 'Tim reads them, and only the function writes: ' || (n > 0 and x = 'no') || '; ';
  out := out || 'no function a seller may call reads a tie: ' || (not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (tims || inner_) and pg_get_functiondef(p.oid) ~ 'property_ties|property_tie_rows|agent_home_tie')) || '; ';

  -- ── signed records ──
  out := out || 'the signing guard is the same: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534') || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.signatures q;
  out := out || 'no signature changed: ' || (x = before_->>'signatures') || '; ';

  n := (select count(*) from regexp_matches(out, ': true;', 'g'));
  raise exception 'ROLLBACK % right, % wrong. %', n, (select count(*) from regexp_matches(out, ': false;', 'g')) + (select count(*) from regexp_matches(out, '(^|; )[A-Z][A-Z ]{8,}', 'g')), out;
end $t$;
