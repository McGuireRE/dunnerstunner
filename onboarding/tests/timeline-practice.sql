-- Rollback test for migration 073 (One timeline per property). Run with onboarding/tests/timeline-rollback.js, which puts the whole
-- migration inside the block (so one statement applies it, runs the checks and then raises, which undoes it all) and expands the two
-- shorthands: CHECK (condition, label) and REFUSED (statement, label). Nothing is kept: no table, function, trigger, policy or row.
-- Lower case reads as expected; a line in CAPITALS means a value was wrong or something that should have been refused was allowed; the
-- first line counts them.
-- Needs 072 applied first (on live it is; on the local stand-in: tests/contact-profiles-standin.sql's chain to 071, then that file and
-- 072, then tests/timeline-standin.sql).
-- Written to run as the practice run on LIVE too (once Tim says "ready", by the thread, never the builder; it reads
-- tests/timeline-practice.sql, this output kept in the repository). It only reads what is already there (counts and fingerprints, to
-- show nothing stored changes but the new tables) and writes invented rows of its own inside the block (addresses "RB n Rbtimeline
-- Street, Rbvale", emails at example.com, and one made-up auth.users id with no email, for a party to an agreement), all undone by
-- the final raise. Nothing is emailed (no function here sends anything: the seller's comment makes a contact_messages row; the email
-- would be the page's later call to notify). It prints counts and true or false only: never a name, address or email from a real row.
do $t$
declare out text := ''; bad int := 0; j jsonb; j2 jsonb; n int; n2 int; x text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  owner_c text := '{"email":"rb-tl-owner@example.com","sub":"44444444-4444-4444-4444-444444444401","role":"authenticated"}';
  stranger text := '{"email":"rb-tl-stranger@example.com","sub":"44444444-4444-4444-4444-444444444402","role":"authenticated"}';
  guard_before text; trg_before text; pol_before text; props_before text; ags_before text; sig_before text; pev_before int; fns_before text;
  real_props int; real_files int; real_leadplaces int;
  pa uuid; pb uuid; pc uuid; pd uuid; pe uuid; pf uuid; pg uuid; ph uuid; ag uuid; lead1 jsonb; lid uuid; ta uuid; tb uuid; tc uuid; td uuid; te uuid; tf uuid; tg uuid; th uuid;
  s1 uuid; s2 uuid; s3 uuid; own uuid; cid uuid; mid uuid; today date := (now() at time zone 'Pacific/Auckland')::date; addr text;
  p19 uuid; t19 uuid; k19 text; pq uuid; tq uuid; tq2 uuid; pr uuid; px uuid; tx uuid; s4 uuid; ag2 uuid; py uuid; ty uuid;
  owner_sub uuid := '44444444-4444-4444-4444-444444444401';
  u13 jsonb; snaps jsonb[]; undos jsonb[]; i13 int; g13 int; k13 int; f13 int; d13 date; e13 date;
  o1 uuid; o2 uuid; o3 uuid; o4 uuid; o5 uuid; o6 uuid; o7 uuid; o8 uuid; h64 text := repeat('a1', 32);
  new_c text := '{"email":"rb-tl-new@example.com","sub":"44444444-4444-4444-4444-444444444403","role":"authenticated"}';
  eight_c text := '{"email":"rb-tl-eight@example.com","sub":"44444444-4444-4444-4444-444444444404","role":"authenticated"}';
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  end if;
  if to_regclass('public.property_timelines') is not null then raise exception 'STOPPED: 073 is already applied here'; end if;
  -- what must not change
  guard_before := md5(pg_get_functiondef('public.guard_signed_agreement'::regproc));
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into sig_before from public.signatures q;
  select count(*) into pev_before from public.property_events;
  -- invented homes already on file before 073, at different points, for the backfill
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address, created_at) values ('RB 11 Rbtimeline Street, Rbvale', now() - interval '30 days') returning id into pf;
  insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), pf, 'address', now() - interval '20 days');
  insert into public.properties (address, created_at) values ('RB 12 Rbtimeline Street, Rbvale', now() - interval '60 days') returning id into pg;
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (pg, 'RB 12 Rbtimeline Street, Rbvale', 'countersigned', now() - interval '30 days', now() - interval '10 days');
  insert into public.properties (address, stage) values ('RB 13 Rbtimeline Street, Rbvale', 'withdrawn') returning id into ph;
  lead1 := public.agent_lead_create('{"kind":"seller","address":"RB 14 Rbtimeline Street, Rbvale","name":"Rb Timeline Fourteen","email":"rb-tl-fourteen@example.com"}'::jsonb);
  update public.leads set connected_at = now() - interval '5 days' where id = (lead1->>'id')::uuid;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into props_before from public.properties q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into ags_before from public.agreements q where q.address not like 'RB % Rbtimeline Street, Rbvale';
  select count(*), count(*) filter (where not profile_only), count(*) filter (where profile_only and exists (select 1 from public.leads l where l.property_id = p.id and l.kind = 'seller'))
    into real_props, real_files, real_leadplaces from public.properties p;

  -- ── apply 073 ──
  execute $mig$set local lock_timeout = '5s';

create table public.property_timelines (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties(id) on delete cascade,
  cycle integer not null default 1 check (cycle between 1 and 1000),
  stage smallint not null check (stage between 1 and 9),
  stage_at timestamptz not null default now(),
  target_kind text not null default 'none' check (target_kind in ('none', 'sold', 'settled')),
  target_date date,
  open_ended boolean not null default false,
  template_key text check (template_key is null or template_key ~ '^[a-z0-9_]{2,40}$'),
  segments text[] not null default '{}' check (cardinality(segments) <= 20),
  snoozed text check (snoozed is null or length(snoozed) <= 200),
  closed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by text not null default '' check (length(created_by) <= 254),
  unique (property_id, cycle),
  check ((target_kind = 'none') = (target_date is null)),
  check (not (open_ended and target_kind <> 'none'))
);
create unique index property_timelines_one_open on public.property_timelines (property_id) where closed_at is null;

create table public.timeline_stages (
  timeline_id uuid not null references public.property_timelines(id) on delete cascade,
  stage smallint not null check (stage between 1 and 9),
  starts_on date,
  ends_on date,
  start_confirmed boolean not null default false,
  end_confirmed boolean not null default false,
  note text not null default '' check (length(note) <= 2000),
  hidden boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (timeline_id, stage),
  check (ends_on is null or starts_on is null or ends_on >= starts_on),
  check (stage <> 6 or (starts_on is null and ends_on is null)),
  check (not hidden or stage between 3 and 8)
);

create table public.timeline_methods (
  id uuid primary key default gen_random_uuid(),
  timeline_id uuid not null references public.property_timelines(id) on delete cascade,
  position integer not null check (position between 1 and 100),
  method text not null check (method in ('deadline', 'auction', 'tender', 'timed', 'priced', 'negotiation')),
  starts_on date,
  finish_at timestamptz,
  finish_basis text check (finish_basis is null or finish_basis in ('specified', 'proposed', 'agreed')),
  ended_on date,
  ended_how text check (ended_how is null or ended_how in ('no_sale', 'changed')),
  pause_until date,
  segment text,
  created_at timestamptz not null default now(),
  created_by text not null default '' check (length(created_by) <= 254),
  unique (timeline_id, position),
  check (method in ('deadline', 'auction', 'tender', 'timed') or (finish_at is null and finish_basis is null)),
  check ((ended_on is null) = (ended_how is null))
);
create unique index timeline_methods_one_open on public.timeline_methods (timeline_id) where ended_on is null;

create table public.timeline_steps (
  id uuid primary key default gen_random_uuid(),
  timeline_id uuid not null references public.property_timelines(id) on delete cascade,
  stage smallint not null check (stage between 1 and 9),
  title text not null check (length(btrim(title)) between 1 and 200),
  on_date date,
  at_time text not null default '' check (length(at_time) <= 20),
  done_at timestamptz,
  done_by text,
  hidden boolean not null default false,
  segment text check (segment is null or segment ~ '^[a-z0-9_]{2,40}$'),
  tpl_day integer check (tpl_day is null or tpl_day between -400 and 400),
  tpl_from text check (tpl_from is null or tpl_from in ('start', 'end')),
  edited boolean not null default false,
  after_campaign boolean not null default false,  -- a Campaign step a template put in once the campaign had stopped (timeline_segment_put)
  position integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by text not null default '' check (length(created_by) <= 254),
  check (stage <> 6 or on_date is null)
);
create index timeline_steps_timeline on public.timeline_steps (timeline_id, stage, on_date);

create table public.timeline_templates (
  key text primary key check (key ~ '^[a-z0-9_]{2,40}$'),
  kind text not null check (kind in ('segment', 'whole')),
  name text not null check (length(btrim(name)) between 1 and 80),
  blurb text not null default '' check (length(blurb) <= 200),
  stages smallint[] not null default '{}',
  parts text[] not null default '{}',
  lengths jsonb not null default '{}'::jsonb check (jsonb_typeof(lengths) = 'object'),
  steps jsonb not null default '[]'::jsonb check (jsonb_typeof(steps) = 'array' and jsonb_array_length(steps) <= 80),
  method jsonb check (method is null or jsonb_typeof(method) = 'object'),
  position integer not null default 0,
  archived_at timestamptz,
  updated_at timestamptz not null default now(),
  updated_by text not null default '' check (length(updated_by) <= 254),
  check (kind = 'segment' or cardinality(parts) >= 1)
);

create table public.timeline_comments (
  id uuid primary key default gen_random_uuid(),
  timeline_id uuid not null references public.property_timelines(id) on delete cascade,
  stage smallint check (stage is null or stage between 3 and 8),
  from_email text not null check (length(from_email) between 3 and 254),
  name text not null default '' check (length(name) <= 80),
  words text not null check (length(btrim(words)) between 1 and 1000),
  message_id uuid,
  at timestamptz not null default now(),
  seen_at timestamptz,
  seen_by text
);
create index timeline_comments_timeline on public.timeline_comments (timeline_id, at desc);
create index timeline_comments_from on public.timeline_comments (lower(from_email), at);

do $$ declare t text; begin
  foreach t in array array['property_timelines', 'timeline_stages', 'timeline_methods', 'timeline_steps', 'timeline_templates', 'timeline_comments'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('revoke all on public.%I from authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

create function public.timeline_guard_closed() returns trigger language plpgsql security definer set search_path = public as $$
declare tid uuid; c timestamptz;
begin
  if tg_table_name = 'property_timelines' then
    if old.closed_at is not null then raise exception 'This timeline is from an earlier round of owners, so it is kept as it was'; end if;
    if tg_op = 'UPDATE' and (new.property_id <> old.property_id or new.cycle <> old.cycle) then raise exception 'A timeline stays with its property'; end if;
    return new;
  end if;
  tid := case when tg_op = 'DELETE' then old.timeline_id else new.timeline_id end;
  select closed_at into c from public.property_timelines where id = tid;
  if c is not null then raise exception 'This timeline is from an earlier round of owners, so it is kept as it was'; end if;
  if tg_op = 'UPDATE' and new.timeline_id <> old.timeline_id then raise exception 'A row stays on its timeline'; end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
create trigger property_timelines_closed before update on public.property_timelines for each row execute function public.timeline_guard_closed();
create trigger timeline_stages_closed before insert or update or delete on public.timeline_stages for each row execute function public.timeline_guard_closed();
create trigger timeline_methods_closed before insert or update or delete on public.timeline_methods for each row execute function public.timeline_guard_closed();
create trigger timeline_steps_closed before insert or update or delete on public.timeline_steps for each row execute function public.timeline_guard_closed();
create trigger timeline_comments_closed before insert or delete on public.timeline_comments for each row execute function public.timeline_guard_closed();
create trigger property_timelines_touch before update on public.property_timelines for each row execute function public.touch_updated();
create trigger timeline_steps_touch before update on public.timeline_steps for each row execute function public.touch_updated();
create trigger timeline_stages_touch before update on public.timeline_stages for each row execute function public.touch_updated();

create function public.timeline_today() returns date language sql stable set search_path = public as $$
  select (now() at time zone 'Pacific/Auckland')::date $$;
create function public.timeline_nzday(t timestamptz) returns date language sql stable set search_path = public as $$
  select (t at time zone 'Pacific/Auckland')::date $$;
create function public.timeline_me() returns text language sql stable set search_path = public as $$
  select coalesce(nullif(auth.jwt()->>'email', ''), 'agent') $$;
create function public.timeline_is_ult(m text) returns boolean language sql immutable as $$ select m in ('deadline', 'auction', 'tender', 'timed') $$;

create function public.timeline_date(v jsonb) returns date language plpgsql immutable set search_path = public as $$
declare s text; d date;
begin
  if v is null or jsonb_typeof(v) = 'null' then return null; end if;
  if jsonb_typeof(v) <> 'string' then raise exception 'That date doesn''t look right'; end if;
  s := v #>> '{}';
  if s = '' then return null; end if;
  if s !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'That date doesn''t look right'; end if;
  begin d := s::date; exception when others then raise exception 'That date doesn''t look right'; end;
  if d < date '2000-01-01' or d > date '2100-12-31' then raise exception 'That date doesn''t look right'; end if;
  return d;
end $$;
create function public.timeline_ts(v jsonb) returns timestamptz language plpgsql stable set search_path = public as $$
declare s text; t timestamptz;
begin
  if v is null or jsonb_typeof(v) = 'null' then return null; end if;
  if jsonb_typeof(v) <> 'string' then raise exception 'That date and time don''t look right'; end if;
  s := v #>> '{}';
  if s = '' then return null; end if;
  if s !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}' then raise exception 'That date and time don''t look right'; end if;
  begin t := s::timestamptz; exception when others then raise exception 'That date and time don''t look right'; end;
  return t;
end $$;
create function public.timeline_bool(v jsonb, words text) returns boolean language plpgsql immutable set search_path = public as $$
begin
  if v is null or jsonb_typeof(v) = 'null' then return null; end if;
  if jsonb_typeof(v) <> 'boolean' then raise exception '%', words; end if;
  return (v #>> '{}')::boolean;
end $$;
create function public.timeline_int(v jsonb, lo int, hi int, words text) returns int language plpgsql immutable set search_path = public as $$
declare x numeric;
begin
  if v is null or jsonb_typeof(v) = 'null' then return null; end if;
  if jsonb_typeof(v) <> 'number' then raise exception '%', words; end if;
  x := (v #>> '{}')::numeric;
  if x <> round(x) or x < lo or x > hi then raise exception '%', words; end if;
  return x::int;
end $$;
create function public.timeline_len(v jsonb) returns int language sql immutable as $$
  select case when jsonb_typeof(v) = 'array' then jsonb_array_length(v) end $$;

create function public.timeline_in_cycle(p_property uuid, t timestamptz) returns boolean language sql stable set search_path = public as $$
  select t >= coalesce((select cycle_at from public.properties where id = p_property), '-infinity'::timestamptz) $$;

create function public.timeline_party(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.is_property_party(p_property), false) and (
    exists (select 1 from public.property_people pp where pp.property_id = p_property and pp.role <> 'former'
      and (pp.user_id = auth.uid() or (pp.email <> '' and lower(pp.email) = lower(coalesce(auth.jwt()->>'email', '')))))
    or exists (select 1 from public.agreements a where a.property_id = p_property and a.status not in ('ended', 'cancelled')
      and public.timeline_in_cycle(p_property, a.created_at) and public.is_party(a.id))
    or exists (select 1 from public.prelistings pl where pl.property_id = p_property and pl.status <> 'closed' and public.timeline_in_cycle(p_property, pl.created_at)
      and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email', ''))))) $$;

create function public.timeline_signs(p_property uuid) returns table (to_stage int, sign text, words text, at timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare p public.properties; ca timestamptz;
begin
  select * into p from public.properties where id = p_property;
  if not found then return; end if;
  ca := coalesce(p.cycle_at, '-infinity'::timestamptz);
  if p.stage_at > ca then
    if p.stage = 'settled' then return query select 9, 'settled:' || extract(epoch from p.stage_at)::bigint, 'Settled ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
    if p.stage = 'sold' then return query select 8, 'sold:' || extract(epoch from p.stage_at)::bigint, 'Sold (unconditional) ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
    if p.stage = 'under_offer' then return query select 7, 'under_offer:' || extract(epoch from p.stage_at)::bigint, 'Under offer with conditions since ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), p.stage_at; end if;
  end if;
  return query select 6, 'offer:' || o.id::text, 'First offer in ' || to_char(timeline_nzday(o.created_at), 'FMDD Mon'), o.created_at
    from public.property_offers o where o.property_id = p_property and not coalesce(o.suspected_spam, false) and o.created_at >= ca order by o.created_at limit 1;
  return query select 5, 'countersigned:' || a.id::text, 'Agency agreement countersigned ' || to_char(timeline_nzday(a.countersigned_at), 'FMDD Mon'), a.countersigned_at
    from public.agreements a where a.property_id = p_property and a.countersigned_at is not null and a.status not in ('ended', 'cancelled') and a.created_at >= ca
    order by a.countersigned_at limit 1;
  return query select 4, 'agreement:' || a.id::text, 'Agency agreement drafted ' || to_char(timeline_nzday(a.created_at), 'FMDD Mon'), a.created_at
    from public.agreements a where a.property_id = p_property and a.status not in ('ended', 'cancelled') and a.created_at >= ca order by a.created_at limit 1;
  return query select 4, 'prelisting:' || l.id::text, 'Questions before we meet started ' || to_char(timeline_nzday(l.created_at), 'FMDD Mon'), l.created_at
    from public.prelistings l where l.property_id = p_property and l.status <> 'closed' and l.created_at >= ca order by l.created_at limit 1;
  return query select 3, 'first_visit:' || f.id::text, 'First visit ' || to_char(timeline_nzday(f.started_at), 'FMDD Mon'), f.started_at
    from public.first_visits f where f.property_id = p_property and f.started_at >= ca order by f.started_at limit 1;
  return query select 3, 'appraisal:' || v.id::text, 'Appraisal started ' || to_char(timeline_nzday(v.created_at), 'FMDD Mon'), v.created_at
    from public.appraisal_views v where v.property_id = p_property and v.created_at >= ca order by v.created_at limit 1;
  return query select 2, 'connected:' || l.id::text, 'Marked connected ' || to_char(timeline_nzday(l.connected_at), 'FMDD Mon'), l.connected_at
    from public.leads l where l.property_id = p_property and l.kind = 'seller' and l.connected_at is not null and l.connected_at >= ca order by l.connected_at limit 1;
end $$;

create function public.timeline_real_stage(p_property uuid) returns int language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from public.properties where id = p_property and stage = 'withdrawn' and stage_at > coalesce(cycle_at, '-infinity'::timestamptz)) then 2
    else coalesce((select max(to_stage) from public.timeline_signs(p_property)), 1) end $$;

create function public.timeline_suggestion(t public.property_timelines) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s record; p public.properties; k text;
begin
  if t.closed_at is not null then return null; end if;
  select * into p from public.properties where id = t.property_id;
  if p.stage = 'withdrawn' and p.stage_at > coalesce(p.cycle_at, '-infinity'::timestamptz) then
    if t.stage between 3 and 8 then
      k := 'withdrawn:' || extract(epoch from p.stage_at)::bigint;
      if k is distinct from t.snoozed then return jsonb_build_object('to', 2, 'sign', k, 'words', 'Withdrawn ' || to_char(timeline_nzday(p.stage_at), 'FMDD Mon'), 'back', true, 'reason', 'withdrawn'); end if;
    end if;
    return null;
  end if;
  select * into s from public.timeline_signs(t.property_id) x order by x.to_stage desc, x.at limit 1;
  if not found or s.to_stage <= t.stage or s.sign is not distinct from t.snoozed then return null; end if;
  return jsonb_build_object('to', s.to_stage, 'sign', s.sign, 'words', s.words, 'at', s.at, 'back', false);
end $$;

create function public.timeline_step_day(p_stage int, s date, e date, d int, f text) returns date language sql immutable as $$
  select case when p_stage = 6 or d is null then null when coalesce(f, 'start') = 'end' then case when e is null then null else e + d end
    when s is null then null else s + d end $$;

create function public.timeline_start(p_property uuid, p_by text) returns uuid language plpgsql security definer set search_path = public as $$
declare tid uuid; st int; n int; cyc int; ca timestamptz; p public.properties; d date; s record;
begin
  select id into tid from public.property_timelines where property_id = p_property and closed_at is null;
  if found then return tid; end if;
  select * into p from public.properties where id = p_property;
  if not found then return null; end if;
  ca := coalesce(p.cycle_at, '-infinity'::timestamptz);
  st := public.timeline_real_stage(p_property);
  select coalesce(max(cycle), 0) + 1 into cyc from public.property_timelines where property_id = p_property;
  insert into public.property_timelines (property_id, cycle, stage, stage_at, created_by)
    values (p_property, cyc, st, now(), left(coalesce(p_by, ''), 254)) returning id into tid;
  for n in 1..9 loop insert into public.timeline_stages (timeline_id, stage) values (tid, n); end loop;
  d := timeline_nzday(greatest(coalesce((select min(l.created_at) from public.leads l where l.property_id = p_property and l.kind = 'seller' and l.created_at >= ca), p.created_at), case when p.cycle_at is null then '-infinity'::timestamptz else p.cycle_at end));
  update public.timeline_stages set starts_on = d, start_confirmed = true where timeline_id = tid and stage = 1;
  for s in select x.to_stage, min(x.at) as sat from public.timeline_signs(p_property) x where x.to_stage <= st and x.to_stage <> 6 group by x.to_stage order by x.to_stage loop
    update public.timeline_stages set starts_on = greatest(timeline_nzday(s.sat), coalesce((select max(starts_on) from public.timeline_stages where timeline_id = tid and stage < s.to_stage), timeline_nzday(s.sat))), start_confirmed = true
      where timeline_id = tid and stage = s.to_stage;
  end loop;
  if st = 2 and p.stage = 'withdrawn' and p.stage_at > ca then update public.timeline_stages set starts_on = timeline_nzday(p.stage_at), start_confirmed = true where timeline_id = tid and stage = 2; end if;
  if st not in (1, 6) then update public.timeline_stages set starts_on = coalesce(starts_on, timeline_today()), start_confirmed = true where timeline_id = tid and stage = st; end if;
  update public.timeline_stages a set ends_on = (select min(b.starts_on) from public.timeline_stages b where b.timeline_id = tid and b.stage > a.stage and b.stage <= st and b.starts_on is not null),
      end_confirmed = true
    where a.timeline_id = tid and a.stage < st and a.stage <> 6 and a.starts_on is not null
      and exists (select 1 from public.timeline_stages b where b.timeline_id = tid and b.stage > a.stage and b.stage <= st and b.starts_on is not null);
  return tid;
end $$;

create function public.timeline_on_property() returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    if tg_op = 'INSERT' then
      if not new.profile_only then perform public.timeline_start(new.id, public.timeline_me()); end if;
    elsif new.cycle_at is distinct from old.cycle_at and new.cycle_at is not null then
      update public.property_timelines set closed_at = now() where property_id = new.id and closed_at is null;
      perform public.timeline_start(new.id, public.timeline_me());
    elsif old.profile_only and not new.profile_only then
      perform public.timeline_start(new.id, public.timeline_me());
    end if;
  exception when others then
    insert into public.shared_record_log (what, detail) values ('timeline_on_property', jsonb_build_object('property', new.id, 'error', sqlerrm));
  end;
  return null;
end $$;
create trigger timeline_on_property after insert or update of cycle_at, profile_only on public.properties for each row execute function public.timeline_on_property();

create function public.timeline_on_lead() returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    if new.kind = 'seller' and new.property_id is not null then perform public.timeline_start(new.property_id, public.timeline_me()); end if;
  exception when others then
    insert into public.shared_record_log (what, detail) values ('timeline_on_lead', jsonb_build_object('lead', new.id, 'error', sqlerrm));
  end;
  return null;
end $$;
create trigger timeline_on_lead after insert or update of property_id on public.leads for each row execute function public.timeline_on_lead();

create function public.timeline_json(t public.property_timelines) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'timeline', to_jsonb(t),
    'address', p.address, 'profile_only', p.profile_only, 'property_stage', p.stage, 'today', timeline_today(),
    'stages', (select coalesce(jsonb_agg(to_jsonb(s) order by s.stage), '[]'::jsonb) from public.timeline_stages s where s.timeline_id = t.id),
    'steps', (select coalesce(jsonb_agg(to_jsonb(x) order by x.stage, x.on_date nulls last, x.position, x.created_at), '[]'::jsonb) from public.timeline_steps x where x.timeline_id = t.id),
    'methods', (select coalesce(jsonb_agg(to_jsonb(m) order by m.position), '[]'::jsonb) from public.timeline_methods m where m.timeline_id = t.id),
    'comments', (select coalesce(jsonb_agg(to_jsonb(c) order by c.at desc), '[]'::jsonb) from public.timeline_comments c where c.timeline_id = t.id),
    'suggestion', public.timeline_suggestion(t),
    'cycles', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'cycle', o.cycle, 'stage', o.stage, 'closed_at', o.closed_at, 'created_at', o.created_at) order by o.cycle), '[]'::jsonb)
      from public.property_timelines o where o.property_id = t.property_id),
    'schedule', (select jsonb_build_object('agreement_id', a.id, 'ref', a.ref, 'countersigned_at', a.countersigned_at, 'method', a.config->>'method',
        'phases', timeline_len(a.config->'schedule'->'phases'), 'events', coalesce(timeline_len(a.config->'schedule'->'events'), 0))
      from public.agreements a where a.property_id = t.property_id and a.status = 'countersigned' and timeline_in_cycle(t.property_id, a.created_at)
        and timeline_len(a.config->'schedule'->'phases') >= 3
      order by a.countersigned_at desc limit 1),
    'accepted', (select jsonb_build_object('agreement_date', g.agreement_date, 'accepted_at', g.accepted_at, 'settlement', g.terms->'settlement')
      from public.offer_agreements g where g.property_id = t.property_id and timeline_in_cycle(t.property_id, g.accepted_at) order by g.accepted_at desc limit 1))
  from public.properties p where p.id = t.property_id $$;

create function public.timeline_take(p_timeline uuid) returns public.property_timelines language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  select * into t from public.property_timelines where id = p_timeline for update;
  if not found then raise exception 'That timeline isn''t here'; end if;
  if t.closed_at is not null then raise exception 'This timeline is from an earlier round of owners, so it is kept as it was'; end if;
  return t;
end $$;

create function public.timeline_date_steps(p_timeline uuid, p_stage int, p_start boolean default true, p_end boolean default true) returns void language sql security definer set search_path = public as $$
  update public.timeline_steps x set on_date = v.d
    from (select y.id, case when y.after_campaign and t.stage >= 6 and a.d <= timeline_today() then null else a.d end as d
        from public.timeline_steps y
          join public.timeline_stages s on s.timeline_id = y.timeline_id and s.stage = y.stage
          join public.property_timelines t on t.id = y.timeline_id
          cross join lateral (select timeline_step_day(y.stage, s.starts_on, s.ends_on, y.tpl_day, y.tpl_from) as d) a
        where y.timeline_id = p_timeline and y.stage = p_stage and y.done_at is null and y.tpl_day is not null and not y.edited
          and (case when y.tpl_from = 'end' then p_end else p_start end or (y.on_date is null and t.stage <= 5 and (p_start or p_end)))) v
    where x.id = v.id and x.on_date is distinct from v.d $$;

create function public.timeline_shift_steps(p_timeline uuid, p_stage int, p_days int) returns void language sql security definer set search_path = public as $$
  update public.timeline_steps set on_date = on_date + p_days
    where timeline_id = p_timeline and stage = p_stage and coalesce(p_days, 0) <> 0 and on_date is not null and done_at is null and (tpl_day is null or edited) $$;

create function public.timeline_follow_finish(p_timeline uuid, p_old date, p_new date, p_old_start date default null, p_stage int default null) returns void language plpgsql security definer set search_path = public as $$
declare c public.timeline_stages; m public.timeline_methods; g public.timeline_templates; d int; tm text; fin timestamptz; td date := public.timeline_today(); st int;
begin
  select * into c from public.timeline_stages where timeline_id = p_timeline and stage = 5;
  update public.timeline_methods set starts_on = public.timeline_run_start(p_timeline, c.starts_on, false)
    where timeline_id = p_timeline and ended_on is null and (starts_on is null or starts_on = p_old_start)
      and starts_on is distinct from public.timeline_run_start(p_timeline, c.starts_on, false);
  if p_new is not distinct from p_old then return; end if;
  if p_new is null then
    update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = p_timeline and ended_on is null and finish_basis = 'proposed';
  elsif p_stage >= 6 then
    return;
  elsif p_old is not null then
    update public.timeline_methods set finish_at = ((finish_at at time zone 'Pacific/Auckland') + make_interval(days => p_new - p_old)) at time zone 'Pacific/Auckland'
      where timeline_id = p_timeline and ended_on is null and finish_basis = 'proposed' and finish_at is not null and timeline_nzday(finish_at) = p_old;
  else
    select * into m from public.timeline_methods
      where timeline_id = p_timeline and ended_on is null and finish_at is null and segment is not null and timeline_is_ult(method) for update;
    if not found then return; end if;
    select * into g from public.timeline_templates where key = m.segment and kind = 'segment' and jsonb_typeof(method) = 'object';
    if not found then return; end if;
    d := coalesce(public.timeline_int(g.method->'day', -400, 400, 'The method''s day is a whole number of days, up to 400'), 0); tm := coalesce(g.method->>'time', '16:00');
    if coalesce(g.method->>'from', 'end') = 'end' then fin := ((p_new + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland';
    elsif c.starts_on is not null then fin := ((c.starts_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland'; end if;
    if fin is not null and m.starts_on is not null and timeline_nzday(fin) < m.starts_on then fin := null; end if;
    st := coalesce(p_stage, (select stage from public.property_timelines where id = p_timeline));
    if fin is not null and st >= 6 and timeline_nzday(fin) <= td and td in (p_new, timeline_nzday(fin)) then fin := null; end if;
    if fin is not null then update public.timeline_methods set finish_at = fin, finish_basis = 'proposed' where id = m.id; end if;
  end if;
end $$;

create function public.timeline_run_off(p_timeline uuid, p_segment text) returns void language plpgsql security definer set search_path = public as $$
declare m public.timeline_methods; st int; td date := public.timeline_today(); endd date; ran boolean;
begin
  select * into m from public.timeline_methods where timeline_id = p_timeline and ended_on is null and segment is not null
    and (p_segment is null or segment = p_segment) and finish_basis is distinct from 'specified' and finish_basis is distinct from 'agreed' for update;
  if not found then return; end if;
  select stage into st from public.property_timelines where id = p_timeline;
  ran := coalesce(m.starts_on < td, false) and (st >= 5
    or exists (select 1 from public.timeline_stages where timeline_id = p_timeline and stage = 5 and start_confirmed and starts_on <= td));
  if ran and st >= 7 then
    update public.timeline_methods set segment = null where id = m.id;
  elsif ran then
    endd := least(coalesce(timeline_nzday(m.finish_at), td), td);
    if endd < m.starts_on then endd := m.starts_on; end if;
    update public.timeline_methods set ended_on = endd, ended_how = 'changed', segment = null,
        finish_at = case when finish_at > now() then null else finish_at end, finish_basis = case when finish_at > now() then null else finish_basis end
      where id = m.id;
  else
    delete from public.timeline_methods where id = m.id;
  end if;
end $$;

create function public.timeline_run_start(p_timeline uuid, p_day date, p_new boolean default true) returns date language sql stable security definer set search_path = public as $$
  select case when p_day is null then null else greatest(p_day, e.last_end + 1, case when p_new and e.last_end is not null then public.timeline_today() end) end
    from (select max(ended_on) last_end from public.timeline_methods where timeline_id = p_timeline) e $$;

create function public.timeline_segment_put(t public.property_timelines, p_key text, p_by text) returns int language plpgsql security definer set search_path = public as $$
declare g public.timeline_templates; s jsonb; st int; n int := 0; sr public.timeline_stages; m text; fin timestamptz; d int; tm text; sd int; so date; dy date; late boolean;
begin
  select * into g from public.timeline_templates where key = p_key and kind = 'segment' and archived_at is null;
  if not found then raise exception 'That template isn''t on your list'; end if;
  if p_key = any (t.segments) then return 0; end if;
  perform public.timeline_template_check('segment', jsonb_build_object('steps', g.steps, 'method', g.method));
  for s in select value from jsonb_array_elements(g.steps) loop
    st := public.timeline_int(s->'stage', 1, 9, 'Each step sits in one of the nine stages');
    sd := public.timeline_int(s->'day', -400, 400, 'A step''s day is a whole number of days, up to 400');
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = st;
    dy := timeline_step_day(st, sr.starts_on, sr.ends_on, sd, s->>'from'); late := st = 5 and t.stage >= 6;
    if late and dy <= timeline_today() then dy := null; end if;
    insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, hidden, segment, tpl_day, tpl_from, after_campaign, position, created_by)
      values (t.id, st, left(btrim(s->>'title'), 200), dy,
        left(coalesce(s->>'time', ''), 20), coalesce(public.timeline_bool(s->'hidden', 'Hide from seller is on or off'), false) and st between 3 and 8,
        p_key, sd, coalesce(s->>'from', 'start'), late, n, p_by);
    n := n + 1;
  end loop;
  m := g.method->>'method';
  if m is not null and not exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
    select * into sr from public.timeline_stages where timeline_id = t.id and stage = 5;
    fin := null; d := coalesce(public.timeline_int(g.method->'day', -400, 400, 'The method''s day is a whole number of days, up to 400'), 0); tm := coalesce(g.method->>'time', '16:00');
    if timeline_is_ult(m) then
      if coalesce(g.method->>'from', 'end') = 'end' and sr.ends_on is not null then fin := ((sr.ends_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland';
      elsif coalesce(g.method->>'from', 'end') = 'start' and sr.starts_on is not null then fin := ((sr.starts_on + d)::text || ' ' || tm)::timestamp at time zone 'Pacific/Auckland'; end if;
    end if;
    so := public.timeline_run_start(t.id, sr.starts_on);
    if fin is not null and (fin <= now() or (t.stage >= 6 and timeline_nzday(fin) <= timeline_today()) or (so is not null and timeline_nzday(fin) < so)) then fin := null; end if;
    insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
      values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, so, fin,
        case when fin is not null then 'proposed' end, p_key, p_by);
  end if;
  update public.property_timelines set segments = segments || p_key where id = t.id;
  return n;
end $$;

create function public.timeline_segment_off(p_timeline uuid, p_key text) returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from public.timeline_steps where timeline_id = p_timeline and segment = p_key and done_at is null and not edited;
  get diagnostics n = row_count;
  update public.timeline_methods set segment = null where timeline_id = p_timeline and segment = p_key and ended_on is null and finish_basis in ('specified', 'agreed');
  perform public.timeline_run_off(p_timeline, p_key);
  update public.property_timelines set segments = array_remove(segments, p_key) where id = p_timeline;
  return n;
end $$;

create function public.timeline_template_check(p_kind text, p jsonb) returns void language plpgsql immutable set search_path = public as $$
declare s jsonb; st int; k text; v jsonb;
begin
  if jsonb_typeof(coalesce(p->'steps', '[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(p->'steps', '[]'::jsonb)) > 80 then raise exception 'A template holds up to 80 steps'; end if;
  for s in select value from jsonb_array_elements(coalesce(p->'steps', '[]'::jsonb)) loop
    if jsonb_typeof(s) <> 'object' or jsonb_typeof(s->'stage') is distinct from 'number' or jsonb_typeof(s->'title') is distinct from 'string' then raise exception 'Each step needs a stage and words'; end if;
    st := public.timeline_int(s->'stage', 1, 9, 'Each step sits in one of the nine stages');
    if length(btrim(s->>'title')) not between 1 and 200 then raise exception 'Each step needs words (up to 200 letters)'; end if;
    perform public.timeline_int(s->'day', -400, 400, 'A step''s day is a whole number of days, up to 400');
    if s ? 'from' and jsonb_typeof(s->'from') <> 'null' and (jsonb_typeof(s->'from') <> 'string' or s->>'from' not in ('start', 'end')) then
      raise exception 'A step counts from the start or the end of its stage'; end if;
    if s ? 'time' and jsonb_typeof(s->'time') <> 'null' and (jsonb_typeof(s->'time') <> 'string' or length(s->>'time') > 20) then raise exception 'A step''s time is short, like 11am'; end if;
    perform public.timeline_bool(s->'hidden', 'Hide from seller is on or off');
  end loop;
  if jsonb_typeof(coalesce(p->'lengths', '{}'::jsonb)) <> 'object' then raise exception 'The stage lengths don''t look right'; end if;
  for k, v in select key, value from jsonb_each(coalesce(p->'lengths', '{}'::jsonb)) loop
    if k !~ '^[1-9]$' or k = '6' then raise exception 'Each stage''s length is a whole number of days, 1 to 400 (Negotiate has none)'; end if;
    if public.timeline_int(v, 1, 400, 'Each stage''s length is a whole number of days, 1 to 400 (Negotiate has none)') is null then
      raise exception 'Each stage''s length is a whole number of days, 1 to 400 (Negotiate has none)'; end if;
  end loop;
  if p ? 'method' and jsonb_typeof(p->'method') = 'object' then
    if jsonb_typeof(p->'method'->'method') is distinct from 'string' or p->'method'->>'method' not in ('deadline', 'auction', 'tender', 'timed', 'priced', 'negotiation') then raise exception 'Choose a sale method'; end if;
    perform public.timeline_int(p->'method'->'day', -400, 400, 'The method''s day is a whole number of days, up to 400');
    if p->'method' ? 'from' and (jsonb_typeof(p->'method'->'from') is distinct from 'string' or p->'method'->>'from' not in ('start', 'end')) then
      raise exception 'The finish counts from the start or the end of the campaign'; end if;
    if p->'method' ? 'time' and (jsonb_typeof(p->'method'->'time') is distinct from 'string' or p->'method'->>'time' !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$') then
      raise exception 'The finish time looks like 16:00'; end if;
  end if;
end $$;

create function public.agent_timeline_get(p_property uuid, p_timeline uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_timeline is not null then select * into t from public.property_timelines where id = p_timeline and property_id = p_property;
  else select * into t from public.property_timelines where property_id = p_property and closed_at is null; end if;
  if not found then return null; end if;
  return public.timeline_json(t);
end $$;

create function public.agent_timelines_brief(p_properties uuid[] default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('timeline_id', t.id, 'property_id', t.property_id, 'address', p.address, 'stage', t.stage,
      'profile_only', p.profile_only, 'suggestion', public.timeline_suggestion(t),
      'comments', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'words', c.words, 'stage', c.stage, 'at', c.at) order by c.at), '[]'::jsonb)
        from public.timeline_comments c where c.timeline_id = t.id and c.seen_at is null)) order by p.address), '[]'::jsonb)
    from public.property_timelines t join public.properties p on p.id = t.property_id
    where t.closed_at is null and (p_properties is null or t.property_id = any (p_properties))
      and not exists (select 1 from public.record_shelf r where r.kind = 'property' and r.record_id = t.property_id and r.state = 'removed'));
end $$;

create function public.agent_timeline_move(p_timeline uuid, p_to int, p_reason text default null, p_sign text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; t2 public.property_timelines; me text := public.timeline_me(); fwd boolean; td date := public.timeline_today(); sug jsonb; r text := btrim(coalesce(p_reason, ''));
  c0 public.timeline_stages; c1 public.timeline_stages; e0 date; e1 date; k int; nostart boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_to is null or p_to not between 1 and 9 then raise exception 'Choose one of the nine stages'; end if;
  if p_to = t.stage then raise exception 'It is at that stage already'; end if;
  fwd := p_to > t.stage;
  if not fwd and length(r) < 3 then raise exception 'Going back needs a reason'; end if;
  if length(r) > 300 then raise exception 'Keep the reason short (up to 300 letters)'; end if;
  if p_sign is not null and length(p_sign) > 200 then raise exception 'That sign doesn''t look right'; end if;
  if not fwd then t2 := t; t2.stage := p_to; t2.snoozed := null; sug := public.timeline_suggestion(t2); end if;
  if fwd then
    select * into c0 from public.timeline_stages where timeline_id = t.id and stage = 5;
    update public.timeline_stages set ends_on = greatest(td, coalesce(starts_on, td)), end_confirmed = true
      where timeline_id = t.id and stage = t.stage and stage <> 6 and (ends_on is null or not end_confirmed or ends_on > td);
    update public.timeline_stages set ends_on = td, end_confirmed = true
      where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and starts_on <= td and (ends_on is null or ends_on > td);
    update public.timeline_stages set starts_on = null, ends_on = null, start_confirmed = false, end_confirmed = false
      where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and (starts_on is null or starts_on > td) and (starts_on is not null or ends_on is not null);
    for k in select stage from public.timeline_stages where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and starts_on is null loop perform public.timeline_date_steps(t.id, k); end loop;
    select ends_on into e0 from public.timeline_stages where timeline_id = t.id and stage = p_to;
    update public.timeline_stages set starts_on = td, start_confirmed = true, ends_on = case when ends_on < td then null else ends_on end
      where timeline_id = t.id and stage = p_to and p_to <> 6 returning ends_on into e1;
    if p_to <> 6 then perform public.timeline_date_steps(t.id, p_to, true, e1 is distinct from e0); end if;
    select * into c1 from public.timeline_stages where timeline_id = t.id and stage = 5;
    if t.stage < 5 and (c1.starts_on is distinct from c0.starts_on or c1.ends_on is distinct from c0.ends_on) then
      perform public.timeline_follow_finish(t.id, c0.ends_on, c1.ends_on, c0.starts_on, p_to);
    end if;
    if t.stage < 5 and p_to > 5 then
      delete from public.timeline_methods where timeline_id = t.id and ended_on is null and segment is not null and starts_on is null
        and finish_basis is distinct from 'specified' and finish_basis is distinct from 'agreed';
    end if;
    if p_to = 5 then
      update public.timeline_methods x set starts_on = public.timeline_run_start(t.id, td, false),
          pause_until = case when x.pause_until is null or x.pause_until <= td then x.pause_until
            when exists (select 1 from public.timeline_methods e where e.timeline_id = t.id and e.ended_on >= td) then null else td end
        where x.timeline_id = t.id and x.ended_on is null and x.starts_on > td;
      update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = t.id and ended_on is null and finish_basis = 'proposed' and finish_at < now();
      if c1.ends_on is not null then perform public.timeline_follow_finish(t.id, null, c1.ends_on); end if;
      update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = t.id and ended_on is null and finish_basis = 'proposed' and finish_at < now();
    end if;
  else
    if t.stage >= 5 and p_to < 5 then
      update public.timeline_methods set ended_on = greatest(starts_on, least(coalesce(timeline_nzday(finish_at), td), td)), ended_how = 'changed', segment = null,
          finish_at = case when finish_basis = 'proposed' and finish_at > now() then null else finish_at end,
          finish_basis = case when finish_basis = 'proposed' and finish_at > now() then null else finish_basis end
        where timeline_id = t.id and ended_on is null and starts_on < td;
    end if;
    update public.timeline_stages set start_confirmed = false, end_confirmed = false where timeline_id = t.id and stage > p_to;
    select starts_on is null and p_to <> 6 into nostart from public.timeline_stages where timeline_id = t.id and stage = p_to;
    update public.timeline_stages set ends_on = null, end_confirmed = false, starts_on = case when nostart then td else starts_on end,
        start_confirmed = start_confirmed or coalesce(nostart, false)
      where timeline_id = t.id and stage = p_to;
    if t.stage >= 6 and p_to <= 5 then
      update public.timeline_steps x set after_campaign = false,
          on_date = case when p_to = 5 and x.done_at is null and x.tpl_day is not null and not x.edited then timeline_step_day(5, s.starts_on, s.ends_on, x.tpl_day, x.tpl_from) else x.on_date end
        from public.timeline_stages s where x.timeline_id = t.id and x.after_campaign and s.timeline_id = t.id and s.stage = 5;
    end if;
    if nostart then perform public.timeline_date_steps(t.id, p_to); end if;
    if nostart and p_to = 5 then perform public.timeline_follow_finish(t.id, null, null, null); end if;
    if t.open_ended then
      for k in select stage from public.timeline_stages where timeline_id = t.id and stage > p_to and starts_on = td loop
        update public.timeline_stages set starts_on = null, ends_on = case when p_to >= 6 and k in (7, 8) and ends_on >= td and (ends_on > td or k >= t.stage) then ends_on end
          where timeline_id = t.id and stage = k returning ends_on into e1;
        perform public.timeline_date_steps(t.id, k, true, e1 is null);   -- an end kept keeps its steps
      end loop;
      if p_to < 5 then update public.timeline_methods set starts_on = null where timeline_id = t.id and ended_on is null and starts_on = td; end if;
    end if;
  end if;
  update public.property_timelines set stage = p_to, stage_at = now(),
      snoozed = case when not fwd and sug is not null and not coalesce((sug->>'back')::boolean, false) then sug->>'sign' when fwd then null else snoozed end
    where id = t.id;
  insert into public.property_events (property_id, actor, kind, detail)
    values (t.property_id, me, 'timeline_stage', jsonb_build_object('timeline', t.id, 'cycle', t.cycle, 'from', t.stage, 'to', p_to,
      'direction', case when fwd then 'forward' else 'back' end, 'reason', nullif(r, ''), 'sign', p_sign));
  return jsonb_build_object('ok', true, 'stage', p_to);
end $$;

create function public.agent_timeline_snooze(p_timeline uuid, p_sign text) returns void language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_sign is null or length(p_sign) not between 3 and 200 then raise exception 'That sign doesn''t look right'; end if;
  update public.property_timelines set snoozed = p_sign where id = t.id;
end $$;

create function public.agent_timeline_stage_set(p_timeline uuid, p_stage int, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; s public.timeline_stages; ns date; ne date; sh int := 0; hd boolean; sc boolean; ec boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_stage is null or p_stage not between 1 and 9 then raise exception 'Choose one of the nine stages'; end if;
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  select * into s from public.timeline_stages where timeline_id = t.id and stage = p_stage for update;
  ns := case when p ? 'starts_on' then public.timeline_date(p->'starts_on') else s.starts_on end;
  ne := case when p ? 'ends_on' then public.timeline_date(p->'ends_on') else s.ends_on end;
  if p_stage = 6 and (ns is not null or ne is not null) then raise exception 'Offers can''t be promised, so Negotiate never takes a date'; end if;
  if ns is not null and ne is not null and ne < ns then raise exception 'The end can''t come before the start'; end if;
  if p ? 'note' and (jsonb_typeof(p->'note') <> 'string' or length(p->>'note') > 2000) then raise exception 'Keep the note under 2,000 letters'; end if;
  hd := public.timeline_bool(p->'hidden', 'Hide from seller is on or off');
  sc := public.timeline_bool(p->'start_confirmed', 'Confirmed is on or off');
  ec := public.timeline_bool(p->'end_confirmed', 'Confirmed is on or off');
  if coalesce(hd, false) and p_stage not between 3 and 8 then raise exception 'The seller never sees this stage anyway'; end if;
  if coalesce(public.timeline_bool(p->'shift_steps', 'Move the steps is on or off'), false) and s.starts_on is not null and ns is not null then sh := ns - s.starts_on; end if;
  update public.timeline_stages set starts_on = ns, ends_on = ne,
      start_confirmed = case when p ? 'start_confirmed' then coalesce(sc, false) when ns is distinct from s.starts_on then false else start_confirmed end,
      end_confirmed = case when p ? 'end_confirmed' then coalesce(ec, false) when ne is distinct from s.ends_on then false else end_confirmed end,
      note = case when p ? 'note' then p->>'note' else note end,
      hidden = case when p ? 'hidden' then coalesce(hd, false) else hidden end
    where timeline_id = t.id and stage = p_stage;
  perform public.timeline_shift_steps(t.id, p_stage, sh);
  perform public.timeline_date_steps(t.id, p_stage, ns is distinct from s.starts_on, ne is distinct from s.ends_on);
  if p_stage = 5 then perform public.timeline_follow_finish(t.id, s.ends_on, ne, s.starts_on); end if;
  update public.property_timelines set updated_at = now() where id = t.id;
  return (select to_jsonb(x) from public.timeline_stages x where x.timeline_id = t.id and x.stage = p_stage);
end $$;

create function public.agent_timeline_dates(p_timeline uuid, p_stages jsonb, p_target jsonb default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; x jsonb; st int; ns date; ne date; sh int; s public.timeline_stages; tk text; tdt date; oe boolean; sc boolean; ec boolean; mid uuid; mst date; mfin timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if jsonb_typeof(coalesce(p_stages, '[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(p_stages, '[]'::jsonb)) > 9 then raise exception 'Nothing to save'; end if;
  for x in select value from jsonb_array_elements(coalesce(p_stages, '[]'::jsonb)) loop
    if jsonb_typeof(x) <> 'object' or jsonb_typeof(x->'stage') is distinct from 'number' then raise exception 'Each stage needs its number'; end if;
    st := public.timeline_int(x->'stage', 1, 9, 'Choose one of the nine stages');
    select * into s from public.timeline_stages where timeline_id = t.id and stage = st for update;
    ns := case when x ? 'starts_on' then public.timeline_date(x->'starts_on') else s.starts_on end;
    ne := case when x ? 'ends_on' then public.timeline_date(x->'ends_on') else s.ends_on end;
    if st = 6 then if ns is not null or ne is not null then raise exception 'Offers can''t be promised, so Negotiate never takes a date'; end if; continue; end if;
    if ns is not null and ne is not null and ne < ns then raise exception 'The end can''t come before the start'; end if;
    sh := 0;
    if x ? 'shift' and jsonb_typeof(x->'shift') = 'number' then sh := public.timeline_int(x->'shift', -800, 800, 'That move is too far'); end if;
    if x ? 'stage_at' and timeline_ts(x->'stage_at') is distinct from t.stage_at then raise exception 'The home has moved stage since, so this can''t be undone'; end if;
    sc := public.timeline_bool(x->'start_confirmed', 'Confirmed is on or off');
    ec := public.timeline_bool(x->'end_confirmed', 'Confirmed is on or off');
    update public.timeline_stages set starts_on = ns, ends_on = ne,
        start_confirmed = coalesce(sc, case when ns is distinct from s.starts_on then false else start_confirmed end),
        end_confirmed = coalesce(ec, case when ne is distinct from s.ends_on then false else end_confirmed end)
      where timeline_id = t.id and stage = st;
    perform public.timeline_shift_steps(t.id, st, sh);
    perform public.timeline_date_steps(t.id, st, ns is distinct from s.starts_on, ne is distinct from s.ends_on);
    if x ? 'steps' then
      if coalesce(timeline_len(x->'steps'), 1000) > 400 then raise exception 'Nothing to save'; end if;
      perform timeline_date(e->'on_date') from jsonb_array_elements(x->'steps') e;   -- each day checked, even for a step it leaves alone
      update public.timeline_steps y set on_date = v.d
        from (select e->>'id' as id, timeline_date(e->'on_date') as d from jsonb_array_elements(x->'steps') e) v
        where y.timeline_id = t.id and y.stage = st and y.id::text = v.id and y.done_at is null and y.tpl_day is not null and not y.edited;
    end if;
    if st = 5 then perform public.timeline_follow_finish(t.id, s.ends_on, ne, s.starts_on); end if;
    if st = 5 and x ? 'method' and jsonb_typeof(x->'method') <> 'null' then
      if jsonb_typeof(x->'method') <> 'object' then raise exception 'That sale method doesn''t look right'; end if;
      begin mid := (x->'method'->>'id')::uuid; exception when others then raise exception 'That sale method isn''t here'; end;
      mst := public.timeline_date(x->'method'->'starts_on'); mfin := public.timeline_ts(x->'method'->'finish_at');
      update public.timeline_methods z set starts_on = mst,
          finish_at = mfin, finish_basis = case when mfin is null then null when z.finish_basis in ('specified', 'agreed') then z.finish_basis else 'proposed' end
        where z.id = mid and z.timeline_id = t.id and z.ended_on is null and (mfin is null or timeline_is_ult(z.method))
          and (coalesce(z.finish_basis, 'proposed') = 'proposed' or z.finish_at is not distinct from mfin);
    end if;
  end loop;
  if p_target is not null then
    if jsonb_typeof(p_target) <> 'object' then raise exception 'The target doesn''t look right'; end if;
    tk := coalesce(p_target->>'kind', 'none');
    if tk not in ('none', 'sold', 'settled') then raise exception 'Choose sold, settled, or no date yet'; end if;
    tdt := public.timeline_date(p_target->'date');
    if tk <> 'none' and tdt is null then raise exception 'Pick their date'; end if;
    if tk = 'none' then tdt := null; end if;
    oe := tk = 'none' and coalesce(public.timeline_bool(p_target->'open_ended', 'No date yet is on or off'), false);
    update public.property_timelines set target_kind = tk, target_date = tdt, open_ended = oe where id = t.id;
  end if;
  update public.property_timelines set updated_at = now() where id = t.id;
  return public.timeline_json((select x2 from public.property_timelines x2 where x2.id = t.id));
end $$;

create function public.agent_timeline_step(p_timeline uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; a text := coalesce(p->>'action', ''); x public.timeline_steps; st int; d date; me text := public.timeline_me(); sid uuid; dn boolean; hd boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if a = 'add' then
    if jsonb_typeof(p->'stage') is distinct from 'number' then raise exception 'Choose the stage for the step'; end if;
    st := public.timeline_int(p->'stage', 1, 9, 'Choose one of the nine stages');
    if length(btrim(coalesce(p->>'title', ''))) not between 1 and 200 then raise exception 'Write the step (up to 200 letters)'; end if;
    d := public.timeline_date(p->'on_date');
    if st = 6 and d is not null then raise exception 'Offers can''t be promised, so Negotiate''s steps have no date'; end if;
    if length(coalesce(p->>'at_time', '')) > 20 then raise exception 'Keep the time short, like 11am'; end if;
    insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, hidden, position, created_by)
      values (t.id, st, btrim(p->>'title'), d, coalesce(p->>'at_time', ''), coalesce(public.timeline_bool(p->'hidden', 'Hide from seller is on or off'), false) and st between 3 and 8,
        coalesce((select max(position) + 1 from public.timeline_steps where timeline_id = t.id and stage = st), 0), me) returning * into x;
    return to_jsonb(x);
  end if;
  begin sid := (p->>'id')::uuid; exception when others then raise exception 'That step isn''t here'; end;
  select * into x from public.timeline_steps where id = sid and timeline_id = t.id for update;
  if not found then raise exception 'That step isn''t here'; end if;
  if a = 'tick' then
    dn := coalesce(public.timeline_bool(p->'done', 'Ticked is on or off'), false);
    update public.timeline_steps set done_at = case when dn then coalesce(done_at, now()) end,
        done_by = case when dn then coalesce(done_by, me) end where id = x.id returning * into x;
    return to_jsonb(x);
  elsif a = 'remove' then
    delete from public.timeline_steps where id = x.id;
    return jsonb_build_object('removed', x.id);
  elsif a = 'edit' then
    st := case when p ? 'stage' then public.timeline_int(p->'stage', 1, 9, 'Choose one of the nine stages') else x.stage end;
    if st is null then raise exception 'Choose one of the nine stages'; end if;
    hd := public.timeline_bool(p->'hidden', 'Hide from seller is on or off');
    d := case when p ? 'on_date' then public.timeline_date(p->'on_date') else x.on_date end;
    if st = 6 and d is not null then raise exception 'Offers can''t be promised, so Negotiate''s steps have no date'; end if;
    if p ? 'title' and length(btrim(coalesce(p->>'title', ''))) not between 1 and 200 then raise exception 'Write the step (up to 200 letters)'; end if;
    if p ? 'at_time' and length(coalesce(p->>'at_time', '')) > 20 then raise exception 'Keep the time short, like 11am'; end if;
    update public.timeline_steps set stage = st, on_date = d,
        title = case when p ? 'title' then btrim(p->>'title') else title end,
        at_time = case when p ? 'at_time' then coalesce(p->>'at_time', '') else at_time end,
        hidden = case when p ? 'hidden' then coalesce(hd, false) and st between 3 and 8 else hidden and st between 3 and 8 end,
        edited = true
      where id = x.id returning * into x;
    return to_jsonb(x);
  end if;
  raise exception 'Choose add, edit, tick or remove';
end $$;

create function public.agent_timeline_method(p_timeline uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; a text := coalesce(p->>'action', ''); m text := p->>'method'; cur public.timeline_methods; fin timestamptz; fb text;
  pu date; so date; endd date; ns boolean; me text := public.timeline_me(); td date := public.timeline_today();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if m is null or m not in ('deadline', 'auction', 'tender', 'timed', 'priced', 'negotiation') then raise exception 'Choose a sale method'; end if;
  fin := public.timeline_ts(p->'finish_at'); fb := nullif(p->>'finish_basis', '');
  if not timeline_is_ult(m) then
    if fin is not null then raise exception 'A priced sale or one by negotiation has no finish date'; end if;
    fb := null;
  else
    if fb is not null and fb not in ('specified', 'proposed', 'agreed') then raise exception 'Say whether the date was specified, proposed or agreed'; end if;
    if fin is null then fb := null; else fb := coalesce(fb, 'proposed'); end if;
  end if;
  select * into cur from public.timeline_methods where timeline_id = t.id and ended_on is null for update;
  if a = 'set' then
    so := case when p ? 'starts_on' then public.timeline_date(p->'starts_on') else coalesce(cur.starts_on, (select starts_on from public.timeline_stages where timeline_id = t.id and stage = 5)) end;
    so := public.timeline_run_start(t.id, so, cur.id is null);
    if cur.id is not null then
      update public.timeline_methods set method = m, finish_at = fin, finish_basis = fb, starts_on = so,
          segment = case when method = m and coalesce(fb, 'proposed') = 'proposed' then segment end
        where id = cur.id returning * into cur;
    else
      insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, created_by)
        values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, so, fin, fb, me) returning * into cur;
    end if;
    return to_jsonb(cur);
  elsif a = 'next' then
    if cur.id is null then raise exception 'There is no method running to follow on from'; end if;
    ns := coalesce(public.timeline_bool(p->'no_sale', 'No sale is on or off'), true);
    if cur.starts_on > td then raise exception 'This method hasn''t started yet, so it can''t end. Change the method instead'; end if;
    endd := least(coalesce(timeline_nzday(cur.finish_at), td), td);
    if cur.starts_on is not null and endd < cur.starts_on then endd := cur.starts_on; end if;
    pu := public.timeline_date(p->'pause_until');
    if pu is not null and pu <= endd then raise exception 'The pause ends after the campaign stopped'; end if;
    update public.timeline_methods set ended_on = endd, ended_how = case when ns then 'no_sale' else 'changed' end where id = cur.id;
    insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, pause_until, created_by)
      values (t.id, cur.position + 1, m, coalesce(pu, endd + 1), fin, fb, pu, me) returning * into cur;
    return to_jsonb(cur);
  end if;
  raise exception 'Choose set or next';
end $$;

create function public.agent_timeline_segment(p_timeline uuid, p_key text, p_on boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; n int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_on then n := public.timeline_segment_put(t, p_key, public.timeline_me());
  else
    if not (p_key = any (t.segments)) then raise exception 'That segment isn''t on this home'; end if;
    n := public.timeline_segment_off(t.id, p_key);
  end if;
  return jsonb_build_object('ok', true, 'steps', n);
end $$;

create function public.agent_timeline_whole(p_timeline uuid, p_key text) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; g public.timeline_templates; k text; me text := public.timeline_me(); n int := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  select * into g from public.timeline_templates where key = p_key and kind = 'whole' and archived_at is null;
  if not found then raise exception 'That template isn''t on your list'; end if;
  if t.template_key is not null then perform public.timeline_run_off(t.id, t.template_key); end if;
  foreach k in array t.segments loop
    if not (k = any (g.parts)) and k <> 'signed_schedule' then perform public.timeline_segment_off(t.id, k); end if;
  end loop;
  foreach k in array g.parts loop
    select * into t from public.property_timelines where id = t.id;
    if exists (select 1 from public.timeline_templates where key = k and kind = 'segment' and archived_at is null) then n := n + public.timeline_segment_put(t, k, me); end if;
  end loop;
  if g.method ? 'method' and g.method->>'method' in ('priced', 'negotiation') and not exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
    insert into public.timeline_methods (timeline_id, position, method, starts_on, segment, created_by)
      values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, g.method->>'method',
        public.timeline_run_start(t.id, (select starts_on from public.timeline_stages where timeline_id = t.id and stage = 5)), p_key, me);
  end if;
  update public.property_timelines set template_key = p_key where id = t.id;
  return jsonb_build_object('ok', true, 'steps', n);
end $$;

create function public.agent_timeline_clear_steps(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; n int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  delete from public.timeline_steps where timeline_id = t.id and segment is not null and done_at is null and not edited;
  get diagnostics n = row_count;
  update public.timeline_methods set segment = null where timeline_id = t.id and segment is not null and ended_on is null and finish_basis in ('specified', 'agreed');
  perform public.timeline_run_off(t.id, null);
  update public.property_timelines set segments = '{}', template_key = null where id = t.id;
  return jsonb_build_object('ok', true, 'steps', n);
end $$;

create function public.agent_timeline_from_schedule(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; a public.agreements; ph jsonb; ev jsonb; e jsonb; ls date; cs date; ce date; d date; m text; fin timestamptz; tm text; n int := 0; me text := public.timeline_me(); mt text; l0 public.timeline_stages; l1 public.timeline_stages;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  select * into a from public.agreements where property_id = t.property_id and status = 'countersigned' and timeline_in_cycle(t.property_id, created_at)
    and timeline_len(config->'schedule'->'phases') >= 3 order by countersigned_at desc limit 1;
  if not found then raise exception 'There is no signed campaign schedule to start from'; end if;
  ph := a.config->'schedule'->'phases'; ev := coalesce(a.config->'schedule'->'events', '[]'::jsonb);
  if jsonb_typeof(ev) <> 'array' then ev := '[]'::jsonb; end if;
  begin ls := (ph->0->>'start')::date; cs := (ph->2->>'start')::date; exception when others then raise exception 'The signed schedule''s dates can''t be read'; end;
  ce := null;
  for e in select value from jsonb_array_elements(ev) loop
    begin d := (e->>'date')::date; exception when others then d := null; end;
    if d is not null and (ce is null or d > ce) then ce := d; end if;
  end loop;
  if ce is null or ce < cs then begin ce := (ph->3->>'start')::date; exception when others then ce := null; end; end if;
  if ce is not null and ce < cs then ce := cs; end if;
  select * into l0 from public.timeline_stages where timeline_id = t.id and stage = 4;
  if ls is not null and cs is not null and ls <= cs then
    update public.timeline_stages set starts_on = ls, ends_on = cs, start_confirmed = true, end_confirmed = true where timeline_id = t.id and stage = 4;
  end if;
  update public.timeline_stages set starts_on = cs, ends_on = ce, start_confirmed = true, end_confirmed = ce is not null where timeline_id = t.id and stage = 5;
  select * into l1 from public.timeline_stages where timeline_id = t.id and stage = 4;
  perform public.timeline_date_steps(t.id, 4, l1.starts_on is distinct from l0.starts_on, l1.ends_on is distinct from l0.ends_on);
  delete from public.timeline_steps where timeline_id = t.id and stage = 5 and segment is not null and segment <> 'signed_schedule' and done_at is null and not edited;
  if not exists (select 1 from public.timeline_steps where timeline_id = t.id and segment = 'signed_schedule') then
    for e in select value from jsonb_array_elements(ev) loop
      if length(btrim(coalesce(e->>'title', ''))) between 1 and 200 then
        begin d := (e->>'date')::date; exception when others then d := null; end;
        insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, segment, edited, position, created_by)
          values (t.id, 5, btrim(e->>'title'), d, left(coalesce(e->>'time', ''), 20), 'signed_schedule', false, n, me);
        n := n + 1;
      end if;
    end loop;
    if not ('signed_schedule' = any (t.segments)) then update public.property_timelines set segments = segments || 'signed_schedule'::text where id = t.id; end if;
  end if;
  mt := lower(coalesce(a.config->>'method', ''));
  m := case when mt ~ 'deadline' then 'deadline' when mt ~ 'auction' then 'auction' when mt ~ 'tender' then 'tender' when mt ~ 'timed' then 'timed'
    when mt ~ 'negotiat' then 'negotiation' when mt ~ '(price|asking)' then 'priced' end;
  if m is not null then
    fin := null;
    if timeline_is_ult(m) then
      e := null;
      select e2.value into e from jsonb_array_elements(ev) as e2(value) where lower(e2.value->>'title') ~ (case m when 'timed' then 'timed|ends' when 'deadline' then 'deadline' else m end) order by e2.value->>'date' desc limit 1;
      if e is not null then
        tm := coalesce(e->>'time', '');
        begin
          fin := ((e->>'date') || ' ' || case when tm ~* '^[0-9]{1,2}(:[0-9]{2})?\s*(am|pm)$' then
              lpad(((substring(tm from '^([0-9]{1,2})')::int % 12) + case when tm ~* 'pm' then 12 else 0 end)::text, 2, '0') || ':' || coalesce(substring(tm from ':([0-9]{2})'), '00')
            else '16:00' end)::timestamp at time zone 'Pacific/Auckland';
        exception when others then fin := null; end;
      end if;
    end if;
    if exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null and segment is not null and segment <> 'signed_schedule') then
      perform public.timeline_run_off(t.id, null);
    end if;
    if exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
      update public.timeline_methods set method = m, finish_at = fin, finish_basis = case when fin is not null then 'agreed' end, starts_on = public.timeline_run_start(t.id, cs, false) where timeline_id = t.id and ended_on is null;
    else
      insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
        values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, public.timeline_run_start(t.id, cs), fin, case when fin is not null then 'agreed' end, 'signed_schedule', me);
    end if;
  end if;
  update public.property_timelines x set segments = coalesce((select array_agg(k order by o) from unnest(x.segments) with ordinality as u(k, o)
      where k = 'signed_schedule' or exists (select 1 from public.timeline_steps s where s.timeline_id = x.id and s.segment = u.k)
        or exists (select 1 from public.timeline_methods m where m.timeline_id = x.id and m.segment = u.k and m.ended_on is null)), '{}')
    where x.id = t.id;
  return jsonb_build_object('ok', true, 'steps', n, 'agreement', a.ref);
end $$;

create function public.agent_timeline_comments_seen(p_ids uuid[]) returns int language plpgsql security definer set search_path = public as $$
declare n int; me text := public.timeline_me();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.contact_messages set done_at = now(), done_by = me
    where id in (select message_id from public.timeline_comments where id = any (coalesce(p_ids, '{}')) and seen_at is null and message_id is not null) and done_at is null;
  update public.timeline_comments set seen_at = now(), seen_by = me where id = any (coalesce(p_ids, '{}')) and seen_at is null;
  get diagnostics n = row_count;
  return n;
end $$;

create function public.agent_timeline_template_save(p_key text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare g public.timeline_templates; k text := p_key; tkind text; nm text; base text; i int := 1; prt text[]; stg smallint[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p is null or jsonb_typeof(p) <> 'object' then raise exception 'Nothing to save'; end if;
  if k is not null then
    select * into g from public.timeline_templates where key = k for update;
    if not found then raise exception 'That template isn''t on your list'; end if;
    tkind := g.kind;
  else
    tkind := coalesce(p->>'kind', 'segment');
    if tkind not in ('segment', 'whole') then raise exception 'A template is a segment or a whole home'; end if;
  end if;
  nm := btrim(coalesce(p->>'name', g.name, ''));
  if length(nm) not between 1 and 80 then raise exception 'Give the template a name (up to 80 letters)'; end if;
  if p ? 'blurb' and length(coalesce(p->>'blurb', '')) > 200 then raise exception 'Keep the description under 200 letters'; end if;
  perform public.timeline_template_check(tkind, p);
  if tkind = 'segment' and p ? 'steps' then
    select coalesce(array_agg(distinct v order by v), '{}') into stg
      from (select public.timeline_int(s->'stage', 1, 9, 'Each step sits in one of the nine stages')::smallint v from jsonb_array_elements(p->'steps') s) z;
  end if;
  if tkind = 'whole' and p ? 'parts' then
    if jsonb_typeof(p->'parts') <> 'array' then raise exception 'Choose the segments'; end if;
    select coalesce(array_agg(v order by o), '{}') into prt from jsonb_array_elements_text(p->'parts') with ordinality as x(v, o);
    if cardinality(prt) < 1 or exists (select 1 from unnest(prt) v where not exists (select 1 from public.timeline_templates s where s.key = v and s.kind = 'segment')) then
      raise exception 'Choose at least one segment from your list'; end if;
  end if;
  if k is null then
    base := left(regexp_replace(lower(nm), '[^a-z0-9]+', '_', 'g'), 30); base := btrim(base, '_'); if length(base) < 2 then base := 'template'; end if;
    if base = 'signed_schedule' then base := 'signed_schedule_template'; end if;
    k := base;
    while exists (select 1 from public.timeline_templates where key = k) loop i := i + 1; k := base || '_' || i; end loop;
    if tkind = 'whole' and prt is null then raise exception 'Choose at least one segment from your list'; end if;
    insert into public.timeline_templates (key, kind, name, blurb, stages, parts, lengths, steps, method, position, updated_by)
      values (k, tkind, nm, coalesce(p->>'blurb', ''), coalesce(stg, '{}'), coalesce(prt, '{}'), coalesce(p->'lengths', '{}'::jsonb),
        case when tkind = 'segment' then coalesce(p->'steps', '[]'::jsonb) else '[]'::jsonb end,
        case when jsonb_typeof(p->'method') = 'object' then p->'method' end,
        coalesce((select max(position) + 1 from public.timeline_templates), 0), public.timeline_me()) returning * into g;
  else
    update public.timeline_templates set name = nm,
        blurb = case when p ? 'blurb' then coalesce(p->>'blurb', '') else blurb end,
        stages = coalesce(stg, stages), parts = coalesce(prt, parts),
        lengths = case when p ? 'lengths' then coalesce(p->'lengths', '{}'::jsonb) else lengths end,
        steps = case when tkind = 'segment' and p ? 'steps' then coalesce(p->'steps', '[]'::jsonb) else steps end,
        method = case when p ? 'method' then case when jsonb_typeof(p->'method') = 'object' then p->'method' end else method end,
        updated_at = now(), updated_by = public.timeline_me()
      where key = k returning * into g;
  end if;
  return to_jsonb(g);
end $$;

create function public.agent_timeline_template_archive(p_key text, p_on boolean) returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  update public.timeline_templates set archived_at = case when p_on then coalesce(archived_at, now()) end, updated_at = now(), updated_by = public.timeline_me() where key = p_key;
  if not found then raise exception 'That template isn''t on your list'; end if;
end $$;

create function public.vendor_timeline_read(p_property uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines; acc boolean; p public.properties;
begin
  if p_property is null or not public.timeline_party(p_property) then raise exception 'Not found'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then raise exception 'Not found'; end if;
  select * into p from public.properties where id = p_property;
  acc := t.stage >= 7 and exists (select 1 from public.offer_agreements g where g.property_id = p_property and timeline_in_cycle(p_property, g.accepted_at));
  return jsonb_build_object('property_id', p_property, 'address', p.address, 'today', timeline_today(), 'offer_accepted', acc,
    'stage', greatest(least(t.stage, 8), 3), 'at_stage', case when t.stage between 3 and 8 then t.stage end,
    'stages', (select coalesce(jsonb_agg(jsonb_build_object('stage', s.stage,
        'starts_on', case when g.ghost or l0.late or (s.stage in (7, 8) and not acc) then null else s.starts_on end,
        'ends_on', case when g.ghost or (s.stage in (7, 8) and not acc) then null else s.ends_on end,
        'start_confirmed', s.start_confirmed, 'end_confirmed', s.end_confirmed,
        'happened', s.stage <= t.stage, 'by_offer', s.stage in (7, 8) and not acc,
        'steps', (select coalesce(jsonb_agg(jsonb_build_object('title', x.title,
              'on_date', case when x.stage = 6 or (x.stage in (7, 8) and not acc) or g.ghost or lx.gone then null else x.on_date end,
              'at_time', case when x.stage = 6 or (x.stage in (7, 8) and not acc) or g.ghost or lx.gone or x.on_date is null then '' else x.at_time end, 'done', x.done_at is not null)
            order by x.on_date nulls last, x.position, x.created_at), '[]'::jsonb)
          from public.timeline_steps x cross join lateral (select l0.late and x.done_at is null and coalesce(x.on_date < timeline_today(), false) as gone) lx
          where x.timeline_id = t.id and x.stage = s.stage and not x.hidden)) order by s.stage), '[]'::jsonb)
      from public.timeline_stages s
        cross join lateral (select coalesce(t.open_ended and acc and s.stage > t.stage and s.stage in (7, 8)
          and s.starts_on < timeline_today() and not s.start_confirmed and s.ends_on >= timeline_today(), false) as late) l0
        cross join lateral (select not l0.late and s.stage > t.stage and ((s.starts_on is null and s.ends_on is null)
          or (t.open_ended and coalesce(s.starts_on, s.ends_on) < timeline_today() and not case when s.starts_on is not null then s.start_confirmed else s.end_confirmed end)) as ghost) g
      where s.timeline_id = t.id and s.stage between 3 and 8 and not s.hidden),
    'methods', (select coalesce(jsonb_agg(jsonb_build_object('method', m.method, 'starts_on', m.starts_on,
        'finish_at', case when timeline_is_ult(m.method) then m.finish_at end, 'ended_on', m.ended_on, 'pause_until', m.pause_until) order by m.position), '[]'::jsonb)
      from public.timeline_methods m where m.timeline_id = t.id and not exists (select 1 from public.timeline_stages h where h.timeline_id = t.id and h.stage = 5 and h.hidden)));
end $$;

create function public.vendor_timelines_mine() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('property_id', p.id, 'address', p.address) order by p.address), '[]'::jsonb)
  from public.properties p join public.property_timelines t on t.property_id = p.id and t.closed_at is null
  where auth.uid() is not null and public.timeline_party(p.id) $$;

create function public.vendor_timeline_comment(p_property uuid, p_stage int, p_words text) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; me text := lower(coalesce(auth.jwt()->>'email', '')); nm text; w text := btrim(coalesce(p_words, '')); cid uuid; mid uuid; ad text; msg text;
begin
  if me = '' or p_property is null or not public.timeline_party(p_property) then raise exception 'Not found'; end if;
  select * into t from public.property_timelines where property_id = p_property and closed_at is null;
  if not found then raise exception 'Not found'; end if;
  if length(w) not between 1 and 1000 then raise exception 'Write your comment (up to 1,000 letters)'; end if;
  if p_stage is not null and (p_stage not between 3 and 8 or exists (select 1 from public.timeline_stages s where s.timeline_id = t.id and s.stage = p_stage and s.hidden)) then
    raise exception 'Choose a part of your timeline'; end if;
  perform pg_advisory_xact_lock(hashtext('timeline_comment:' || me));
  if (select count(*) from public.timeline_comments c where lower(c.from_email) = me and c.at > now() - interval '24 hours') >= 10 then
    raise exception 'You have sent ten comments today. Please call or text Tim instead'; end if;
  select coalesce(nullif(btrim(pp.pref_name), ''), nullif(btrim(pp.legal_name), '')) into nm from public.property_people pp
    where pp.property_id = p_property and pp.role <> 'former' and lower(pp.email) = me order by pp.position limit 1;
  nm := left(coalesce(nm, split_part(me, '@', 1)), 80);
  insert into public.timeline_comments (timeline_id, stage, from_email, name, words) values (t.id, p_stage, me, nm, w) returning id into cid;
  select address into ad from public.properties where id = p_property;
  msg := left('About the timeline for ' || coalesce(nullif(ad, ''), 'their home') || ': ' || w, 1000);
  begin
    mid := public.contact_send(nm, '', msg, 'email', null, 'Your timeline');
    update public.timeline_comments set message_id = mid where id = cid;
  exception when others then mid := null; end;
  return jsonb_build_object('id', cid, 'message_id', mid);
end $$;

do $$ declare f text; begin
  foreach f in array array['timeline_guard_closed()', 'timeline_today()', 'timeline_nzday(timestamptz)', 'timeline_me()', 'timeline_is_ult(text)', 'timeline_date(jsonb)', 'timeline_ts(jsonb)',
    'timeline_in_cycle(uuid,timestamptz)', 'timeline_signs(uuid)', 'timeline_real_stage(uuid)', 'timeline_suggestion(public.property_timelines)', 'timeline_step_day(integer,date,date,integer,text)',
    'timeline_start(uuid,text)', 'timeline_on_property()', 'timeline_on_lead()', 'timeline_json(public.property_timelines)', 'timeline_take(uuid)', 'timeline_date_steps(uuid,integer,boolean,boolean)',
    'timeline_segment_put(public.property_timelines,text,text)', 'timeline_segment_off(uuid,text)', 'timeline_template_check(text,jsonb)',
    'timeline_bool(jsonb,text)', 'timeline_int(jsonb,integer,integer,text)', 'timeline_len(jsonb)', 'timeline_party(uuid)', 'timeline_shift_steps(uuid,integer,integer)',
    'timeline_follow_finish(uuid,date,date,date,integer)', 'timeline_run_off(uuid,text)', 'timeline_run_start(uuid,date,boolean)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['agent_timeline_get(uuid,uuid)', 'agent_timelines_brief(uuid[])', 'agent_timeline_move(uuid,integer,text,text)', 'agent_timeline_snooze(uuid,text)',
    'agent_timeline_stage_set(uuid,integer,jsonb)', 'agent_timeline_dates(uuid,jsonb,jsonb)', 'agent_timeline_step(uuid,jsonb)', 'agent_timeline_method(uuid,jsonb)',
    'agent_timeline_segment(uuid,text,boolean)', 'agent_timeline_whole(uuid,text)', 'agent_timeline_clear_steps(uuid)', 'agent_timeline_from_schedule(uuid)',
    'agent_timeline_comments_seen(uuid[])', 'agent_timeline_template_save(text,jsonb)', 'agent_timeline_template_archive(text,boolean)',
    'vendor_timeline_read(uuid)', 'vendor_timelines_mine()', 'vendor_timeline_comment(uuid,integer,text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

insert into public.timeline_templates (key, kind, name, blurb, stages, parts, lengths, steps, method, position, updated_by) values
('nurture', 'segment', 'Nurture', 'Capture and Warm: a follow-up every 4 to 6 weeks', '{1,2}', '{}', '{}',
 '[{"stage":1,"title":"Note how you met and what they said","day":0},
   {"stage":2,"title":"Follow-up call or text","day":0},
   {"stage":2,"title":"Follow-up: a recent sale near them","day":35},
   {"stage":2,"title":"Follow-up call or text","day":70},
   {"stage":2,"title":"Follow-up: how the market is going","day":105},
   {"stage":2,"title":"Follow-up call or text","day":140},
   {"stage":2,"title":"Check in on their timing","day":175}]', null, 1, 'migration 073'),
('sale_deadline', 'segment', 'Sale by deadline', 'Campaign and Negotiate: a deadline 20 days after going live', '{5,6}', '{}', '{"5":20}',
 '[{"stage":5,"title":"Photos and media","day":-5},
   {"stage":5,"title":"Your listing words and proofs, approved by you","day":-2},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Every buyer who came through followed up for an offer","day":-3,"from":"end"},
   {"stage":5,"title":"Deadline closes","day":0,"from":"end","time":"4pm"},
   {"stage":6,"title":"All offers presented: you decide to accept, decline or counter"}]',
 '{"method":"deadline","from":"end","day":0,"time":"16:00"}', 2, 'migration 073'),
('auction', 'segment', 'Auction campaign', 'Campaign and Negotiate: auction at the end of the campaign', '{5,6}', '{}', '{"5":28}',
 '[{"stage":5,"title":"Photos and media","day":-5},
   {"stage":5,"title":"Your listing words and proofs, approved by you","day":-2},
   {"stage":5,"title":"Goes live online","day":0},
   {"stage":5,"title":"First open home","day":3,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":5},
   {"stage":5,"title":"Second open home","day":10,"time":"11am"},
   {"stage":5,"title":"Your weekly report","day":12},
   {"stage":5,"title":"Pre-auction offers explained to you","day":-14,"from":"end"},
   {"stage":5,"title":"Final open home","day":-4,"from":"end","time":"11am"},
   {"stage":5,"title":"Auction day","day":0,"from":"end","time":"11am"},
   {"stage":6,"title":"Bids and offers presented: you decide"}]',
 '{"method":"auction","from":"end","day":0,"time":"11:00"}', 3, 'migration 073'),
('conditions', 'segment', 'Conditions', 'The buyers'' conditions, to unconditional', '{7}', '{}', '{"7":14}',
 '[{"stage":7,"title":"Agreement sent to both lawyers","day":0},
   {"stage":7,"title":"The buyers'' building inspection","day":5},
   {"stage":7,"title":"The buyers'' finance and LIM checked","day":-4,"from":"end"},
   {"stage":7,"title":"The buyers'' conditions met or waived: your sale is unconditional","day":0,"from":"end"}]', null, 4, 'migration 073'),
('settlement', 'segment', 'Settlement', 'Your settlement checklist, unconditional to commission received', '{8}', '{}', '{"8":42}',
 '[{"stage":8,"title":"At unconditional: SOLD sign up, the sellers thanked, both lawyers told","day":0,"hidden":true},
   {"stage":8,"title":"Two weeks out: check in with both lawyers","day":-14,"from":"end","hidden":true},
   {"stage":8,"title":"About a week out: the buyers'' pre-settlement inspection","day":-7,"from":"end"},
   {"stage":8,"title":"Settlement day: your sale is complete","day":0,"from":"end"},
   {"stage":8,"title":"Keys handed to the buyers","day":0,"from":"end"},
   {"stage":8,"title":"Commission received","day":1,"from":"end","hidden":true}]', null, 5, 'migration 073'),
('residential', 'whole', 'Residential home', 'Nurture, Sale by deadline, Conditions, Settlement', '{}', '{nurture,sale_deadline,conditions,settlement}',
 '{"3":14,"4":21,"5":20,"7":14,"8":42}', '[]', null, 6, 'migration 073'),
('larger', 'whole', 'Larger or high-end', '6 to 8 week campaign, auction or tender', '{}', '{nurture,auction,conditions,settlement}',
 '{"3":14,"4":28,"5":49,"7":14,"8":56}', '[]', null, 7, 'migration 073'),
('section', 'whole', 'Section', 'Campaign up to 6 months', '{}', '{nurture,conditions,settlement}',
 '{"3":14,"4":21,"5":180,"7":14,"8":42}', '[]', '{"method":"priced"}', 8, 'migration 073');

select public.timeline_start(p.id, 'migration 073') from public.properties p
  where not p.profile_only or exists (select 1 from public.leads l where l.property_id = p.id and l.kind = 'seller')
  order by p.created_at;$mig$;

  -- 1. the backfill: every file and every place with a seller lead has one timeline; no profile-only place without a lead has one
  if coalesce(((select count(*) from public.property_timelines) = real_files + real_leadplaces), false) then out := out || 'backfill: one timeline per file and lead place; '; else bad := bad + 1; out := out || 'BACKFILL: ONE TIMELINE PER FILE AND LEAD PLACE IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.property_timelines t join public.properties p on p.id = t.property_id where p.profile_only and not exists (select 1 from public.leads l where l.property_id = p.id and l.kind = 'seller'))), false) then out := out || 'backfill: no timeline for a place with no lead; '; else bad := bad + 1; out := out || 'BACKFILL: NO TIMELINE FOR A PLACE WITH NO LEAD IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.property_timelines t where (select count(*) from public.timeline_stages s where s.timeline_id = t.id) <> 9)), false) then out := out || 'backfill: nine stages each; '; else bad := bad + 1; out := out || 'BACKFILL: NINE STAGES EACH IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.timeline_stages where stage = 6 and (starts_on is not null or ends_on is not null))), false) then out := out || 'backfill: no date on negotiate; '; else bad := bad + 1; out := out || 'BACKFILL: NO DATE ON NEGOTIATE IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.property_timelines t where t.stage <> public.timeline_real_stage(t.property_id))), false) then out := out || 'backfill: each at its real stage; '; else bad := bad + 1; out := out || 'BACKFILL: EACH AT ITS REAL STAGE IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where property_id = pf) = 3 and (select starts_on from public.timeline_stages s join public.property_timelines t on t.id = s.timeline_id where t.property_id = pf and s.stage = 3) = today - 20), false) then out := out || 'backfill: a first visit is appraise, dated; '; else bad := bad + 1; out := out || 'BACKFILL: A FIRST VISIT IS APPRAISE, DATED IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where property_id = pg) = 5 and (select ends_on from public.timeline_stages s join public.property_timelines t on t.id = s.timeline_id where t.property_id = pg and s.stage = 4) = today - 10), false) then out := out || 'backfill: countersigned is campaign, list ends then; '; else bad := bad + 1; out := out || 'BACKFILL: COUNTERSIGNED IS CAMPAIGN, LIST ENDS THEN IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where property_id = ph) = 2), false) then out := out || 'backfill: withdrawn is warm; '; else bad := bad + 1; out := out || 'BACKFILL: WITHDRAWN IS WARM IS WRONG; '; end if;
  if coalesce(((select t.stage from public.property_timelines t join public.leads l on l.property_id = t.property_id where l.id = (lead1->>'id')::uuid) = 2), false) then out := out || 'backfill: a connected lead is warm; '; else bad := bad + 1; out := out || 'BACKFILL: A CONNECTED LEAD IS WARM IS WRONG; '; end if;
  out := out || 'stages backfilled: ' || coalesce((select string_agg(s || '=' || c, ' ' order by s) from (select stage s, count(*) c from public.property_timelines group by 1) z), 'none') || '; ';
  if coalesce(((select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.properties q) = props_before), false) then out := out || 'backfill: no property row changed; '; else bad := bad + 1; out := out || 'BACKFILL: NO PROPERTY ROW CHANGED IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_events) = pev_before), false) then out := out || 'backfill: no event written; '; else bad := bad + 1; out := out || 'BACKFILL: NO EVENT WRITTEN IS WRONG; '; end if;
  if coalesce(((select count(*) from public.timeline_templates where kind = 'segment') = 5 and (select count(*) from public.timeline_templates where kind = 'whole') = 3), false) then out := out || 'eight starting templates; '; else bad := bad + 1; out := out || 'EIGHT STARTING TEMPLATES IS WRONG; '; end if;

  -- 2. the starting triggers
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('RB 1 Rbtimeline Street, Rbvale') returning id into pa;
  select id into ta from public.property_timelines where property_id = pa and closed_at is null;
  if coalesce((ta is not null and (select stage from public.property_timelines where id = ta) = 1), false) then out := out || 'a new file starts at capture; '; else bad := bad + 1; out := out || 'A NEW FILE STARTS AT CAPTURE IS WRONG; '; end if;
  if coalesce(((select starts_on from public.timeline_stages where timeline_id = ta and stage = 1) = today), false) then out := out || 'capture dated today; '; else bad := bad + 1; out := out || 'CAPTURE DATED TODAY IS WRONG; '; end if;
  if coalesce((public.timeline_start(pa, 'again') = ta and (select count(*) from public.property_timelines where property_id = pa) = 1), false) then out := out || 'starting twice keeps one; '; else bad := bad + 1; out := out || 'STARTING TWICE KEEPS ONE IS WRONG; '; end if;
  lead1 := public.agent_lead_create('{"kind":"seller","address":"RB 2 Rbtimeline Street, Rbvale","name":"Rb Timeline Two","email":"rb-tl-two@example.com"}'::jsonb);
  lid := (lead1->>'id')::uuid; select property_id into pb from public.leads where id = lid;
  if coalesce((pb is not null and (select profile_only from public.properties where id = pb)), false) then out := out || 'a lead''s place is profile only; '; else bad := bad + 1; out := out || 'A LEAD''S PLACE IS PROFILE ONLY IS WRONG; '; end if;
  select id into tb from public.property_timelines where property_id = pb and closed_at is null;
  if coalesce((tb is not null and (select stage from public.property_timelines where id = tb) = 1), false) then out := out || 'a lead''s place gets a timeline at capture; '; else bad := bad + 1; out := out || 'A LEAD''S PLACE GETS A TIMELINE AT CAPTURE IS WRONG; '; end if;
  -- a place someone owns, recorded on their profile only (no lead): none
  select contact_id into cid from public.leads where id = lid;
  j := public.agent_contact_owns(cid, '{"address":"RB 3 Rbtimeline Street, Rbvale","current":true}'::jsonb); pc := (j->>'property_id')::uuid;
  if coalesce((pc is not null and (select profile_only from public.properties where id = pc) and not exists (select 1 from public.property_timelines where property_id = pc)), false) then out := out || 'a place someone owns gets none; '; else bad := bad + 1; out := out || 'A PLACE SOMEONE OWNS GETS NONE IS WRONG; '; end if;

  -- 3. suggestions, from the records only, never moving by themselves
  update public.leads set connected_at = now() where id = lid;
  j := public.agent_timeline_get(pb);
  if coalesce(((j->'suggestion'->>'to')::int = 2 and j->'suggestion'->>'sign' = 'connected:' || lid), false) then out := out || 'connected suggests warm; '; else bad := bad + 1; out := out || 'CONNECTED SUGGESTS WARM IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where id = tb) = 1), false) then out := out || 'a suggestion never moves it; '; else bad := bad + 1; out := out || 'A SUGGESTION NEVER MOVES IT IS WRONG; '; end if;
  perform public.agent_timeline_snooze(tb, j->'suggestion'->>'sign');
  if coalesce((public.agent_timeline_get(pb)->'suggestion' = 'null'::jsonb), false) then out := out || 'not yet hides it; '; else bad := bad + 1; out := out || 'NOT YET HIDES IT IS WRONG; '; end if;
  insert into public.first_visits (id, property_id, started_from) values (gen_random_uuid(), pb, 'address');
  if coalesce((public.agent_timeline_get(pb)->'suggestion'->>'to' = '3'), false) then out := out || 'a first visit, a new sign, suggests appraise again; '; else bad := bad + 1; out := out || 'A FIRST VISIT, A NEW SIGN, SUGGESTS APPRAISE AGAIN IS WRONG; '; end if;
  if coalesce((not (select profile_only from public.properties where id = pb) and (select count(*) from public.property_timelines where property_id = pb) = 1), false) then out := out || 'the place became a file and keeps its one timeline; '; else bad := bad + 1; out := out || 'THE PLACE BECAME A FILE AND KEEPS ITS ONE TIMELINE IS WRONG; '; end if;

  -- 4. moves, forward and back, each written to property_events
  j := public.agent_timeline_move(tb, 3, null, public.agent_timeline_get(pb)->'suggestion'->>'sign');
  if coalesce(((select stage from public.property_timelines where id = tb) = 3), false) then out := out || 'moved to appraise; '; else bad := bad + 1; out := out || 'MOVED TO APPRAISE IS WRONG; '; end if;
  if coalesce(((select starts_on from public.timeline_stages where timeline_id = tb and stage = 3) = today and (select start_confirmed from public.timeline_stages where timeline_id = tb and stage = 3)), false) then out := out || 'appraise starts today, confirmed; '; else bad := bad + 1; out := out || 'APPRAISE STARTS TODAY, CONFIRMED IS WRONG; '; end if;
  if coalesce(((select count(*) from public.property_events where property_id = pb and kind = 'timeline_stage' and detail->>'direction' = 'forward' and (detail->>'from')::int = 1 and (detail->>'to')::int = 3) = 1), false) then out := out || 'forward move recorded; '; else bad := bad + 1; out := out || 'FORWARD MOVE RECORDED IS WRONG; '; end if;
  begin perform public.agent_timeline_move(tb, 2, '', null); bad := bad + 1; out := out || 'GOING BACK WITHOUT A REASON WAS ALLOWED; '; exception when others then out := out || 'going back without a reason: refused; '; end;
  perform public.agent_timeline_move(tb, 2, 'Not ready after the appraisal', null);
  if coalesce(((select count(*) from public.property_events where property_id = pb and kind = 'timeline_stage' and detail->>'direction' = 'back' and detail->>'reason' = 'Not ready after the appraisal') = 1), false) then out := out || 'back move recorded with its reason; '; else bad := bad + 1; out := out || 'BACK MOVE RECORDED WITH ITS REASON IS WRONG; '; end if;
  if coalesce(((select stage from public.properties where id = pb) = 'appraisal'), false) then out := out || 'the legal stage is untouched; '; else bad := bad + 1; out := out || 'THE LEGAL STAGE IS UNTOUCHED IS WRONG; '; end if;
  if coalesce((public.agent_timeline_get(pb)->'suggestion' = 'null'::jsonb), false) then out := out || 'going back puts aside the sign that points forward again; '; else bad := bad + 1; out := out || 'GOING BACK PUTS ASIDE THE SIGN THAT POINTS FORWARD AGAIN IS WRONG; '; end if;
  begin perform public.agent_timeline_move(tb, 2, 'x', null); bad := bad + 1; out := out || 'MOVING TO WHERE IT IS WAS ALLOWED; '; exception when others then out := out || 'moving to where it is: refused; '; end;
  begin perform public.agent_timeline_move(tb, 10, null, null); bad := bad + 1; out := out || 'A TENTH STAGE WAS ALLOWED; '; exception when others then out := out || 'a tenth stage: refused; '; end;
  perform public.agent_timeline_move(tb, 3, null, null);

  -- 5. Negotiate never takes a date
  begin perform public.agent_timeline_stage_set(tb, 6, '{"starts_on":"2027-02-10"}'); bad := bad + 1; out := out || 'A DATE ON NEGOTIATE WAS ALLOWED; '; exception when others then out := out || 'a date on negotiate: refused; '; end;
  begin perform public.agent_timeline_dates(tb, '[{"stage":6,"starts_on":"2027-02-10","ends_on":"2027-02-12"}]'); bad := bad + 1; out := out || 'NEGOTIATE DATES IN A BATCH WAS ALLOWED; '; exception when others then out := out || 'negotiate dates in a batch: refused; '; end;
  begin perform public.agent_timeline_step(tb, '{"action":"add","stage":6,"title":"Offer day","on_date":"2027-02-10"}'); bad := bad + 1; out := out || 'A DATED NEGOTIATE STEP WAS ALLOWED; '; exception when others then out := out || 'a dated negotiate step: refused; '; end;
  begin perform public.agent_timeline_stage_set(tb, 5, '{"starts_on":"2027-02-10","ends_on":"2027-02-01"}'); bad := bad + 1; out := out || 'AN END BEFORE THE START WAS ALLOWED; '; exception when others then out := out || 'an end before the start: refused; '; end;
  begin perform public.agent_timeline_stage_set(tb, 5, '{"starts_on":"2027-13-40"}'); bad := bad + 1; out := out || 'A DATE THAT ISN''T ONE WAS ALLOWED; '; exception when others then out := out || 'a date that isn''t one: refused; '; end;
  begin perform public.agent_timeline_stage_set(tb, 2, '{"hidden":true}'); bad := bad + 1; out := out || 'HIDING A STAGE THE SELLER NEVER SEES WAS ALLOWED; '; exception when others then out := out || 'hiding a stage the seller never sees: refused; '; end;

  -- 6. plan from a date: whole template, stage dates, target
  perform public.agent_timeline_whole(tb, 'residential');
  j := public.agent_timeline_get(pb);
  if coalesce((j->'timeline'->'segments' = '["nurture","sale_deadline","conditions","settlement"]'::jsonb), false) then out := out || 'residential puts its four segments on; '; else bad := bad + 1; out := out || 'RESIDENTIAL PUTS ITS FOUR SEGMENTS ON IS WRONG; '; end if;
  if coalesce(((select count(*) from public.timeline_steps where timeline_id = tb and segment = 'sale_deadline') = 10), false) then out := out || 'sale by deadline has its ten steps; '; else bad := bad + 1; out := out || 'SALE BY DEADLINE HAS ITS TEN STEPS IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.timeline_steps where timeline_id = tb and stage = 5 and on_date is not null)), false) then out := out || 'campaign steps undated with no campaign dates (ghosts); '; else bad := bad + 1; out := out || 'CAMPAIGN STEPS UNDATED WITH NO CAMPAIGN DATES (GHOSTS) IS WRONG; '; end if;
  if coalesce(((select method from public.timeline_methods where timeline_id = tb and ended_on is null) = 'deadline' and (select finish_at from public.timeline_methods where timeline_id = tb and ended_on is null) is null), false) then out := out || 'deadline method, no finish date yet; '; else bad := bad + 1; out := out || 'DEADLINE METHOD, NO FINISH DATE YET IS WRONG; '; end if;
  j := public.agent_timeline_dates(tb, '[{"stage":3,"ends_on":"2027-02-01"},{"stage":4,"starts_on":"2027-02-01","ends_on":"2027-02-22"},{"stage":5,"starts_on":"2027-02-22","ends_on":"2027-03-14"},{"stage":7,"starts_on":"2027-03-14","ends_on":"2027-03-28"},{"stage":8,"starts_on":"2027-03-28","ends_on":"2027-05-09"}]',
    '{"kind":"sold","date":"2027-03-31"}');
  if coalesce(((j->'timeline'->>'target_kind') = 'sold' and (j->'timeline'->>'target_date') = '2027-03-31'), false) then out := out || 'target saved; '; else bad := bad + 1; out := out || 'TARGET SAVED IS WRONG; '; end if;
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tb and title = 'Goes live online') = date '2027-02-22'), false) then out := out || 'steps dated from the bar (start); '; else bad := bad + 1; out := out || 'STEPS DATED FROM THE BAR (START) IS WRONG; '; end if;
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tb and title = 'Deadline closes') = date '2027-03-14'), false) then out := out || 'steps dated from the bar (end); '; else bad := bad + 1; out := out || 'STEPS DATED FROM THE BAR (END) IS WRONG; '; end if;
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tb and title = 'Commission received') = date '2027-05-10'), false) then out := out || 'settlement checklist from its end; '; else bad := bad + 1; out := out || 'SETTLEMENT CHECKLIST FROM ITS END IS WRONG; '; end if;
  if coalesce((not (select start_confirmed from public.timeline_stages where timeline_id = tb and stage = 5)), false) then out := out || 'planned dates are estimates; '; else bad := bad + 1; out := out || 'PLANNED DATES ARE ESTIMATES IS WRONG; '; end if;
  -- drag: the campaign moves a week later, steps move with it; a proposed finish on its end follows a stretch
  perform public.agent_timeline_method(tb, '{"action":"set","method":"deadline","finish_at":"2027-03-14T16:00:00+13:00","finish_basis":"proposed"}');
  perform public.agent_timeline_dates(tb, '[{"stage":5,"starts_on":"2027-03-01","ends_on":"2027-03-21","shift":7}]');
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tb and title = 'Goes live online') = date '2027-03-01'), false) then out := out || 'steps move with the bar; '; else bad := bad + 1; out := out || 'STEPS MOVE WITH THE BAR IS WRONG; '; end if;
  if coalesce(((select (finish_at at time zone 'Pacific/Auckland')::date from public.timeline_methods where timeline_id = tb and ended_on is null) = date '2027-03-21'), false) then out := out || 'a proposed finish follows the end; '; else bad := bad + 1; out := out || 'A PROPOSED FINISH FOLLOWS THE END IS WRONG; '; end if;
  -- confirm a date
  perform public.agent_timeline_stage_set(tb, 5, '{"start_confirmed":true,"note":"Rb note only Tim reads","hidden":false}');
  if coalesce(((select start_confirmed from public.timeline_stages where timeline_id = tb and stage = 5)), false) then out := out || 'start confirmed; '; else bad := bad + 1; out := out || 'START CONFIRMED IS WRONG; '; end if;
  -- no date yet: an open time frame
  perform public.agent_timeline_dates(tb, '[]', '{"kind":"none","open_ended":true}');
  if coalesce(((select open_ended and target_date is null from public.property_timelines where id = tb)), false) then out := out || 'open time frame; '; else bad := bad + 1; out := out || 'OPEN TIME FRAME IS WRONG; '; end if;
  begin perform public.agent_timeline_dates(tb, '[]', '{"kind":"sold"}'); bad := bad + 1; out := out || 'SOLD BY WITH NO DATE WAS ALLOWED; '; exception when others then out := out || 'sold by with no date: refused; '; end;

  -- 7. steps: own, ticked and changed stay when a segment comes off; the rest go
  s1 := (public.agent_timeline_step(tb, '{"action":"add","stage":5,"title":"Rb own step","on_date":"2027-03-05","at_time":"10am"}')->>'id')::uuid;
  select id into s2 from public.timeline_steps where timeline_id = tb and title = 'First open home';
  perform public.agent_timeline_step(tb, jsonb_build_object('action', 'tick', 'id', s2, 'done', true));
  select id into s3 from public.timeline_steps where timeline_id = tb and title = 'Second open home';
  perform public.agent_timeline_step(tb, jsonb_build_object('action', 'edit', 'id', s3, 'on_date', '2027-03-13'));
  j := public.agent_timeline_segment(tb, 'sale_deadline', false);
  if coalesce(((j->>'steps')::int = 8), false) then out := out || 'removing the segment took its eight untouched steps; '; else bad := bad + 1; out := out || 'REMOVING THE SEGMENT TOOK ITS EIGHT UNTOUCHED STEPS IS WRONG; '; end if;
  if coalesce((exists (select 1 from public.timeline_steps where id = s1) and exists (select 1 from public.timeline_steps where id = s2) and exists (select 1 from public.timeline_steps where id = s3)), false) then out := out || 'own, ticked and changed steps stay; '; else bad := bad + 1; out := out || 'OWN, TICKED AND CHANGED STEPS STAY IS WRONG; '; end if;
  if coalesce((not exists (select 1 from public.timeline_methods where timeline_id = tb and ended_on is null and segment = 'sale_deadline')), false) then out := out || 'its method came off; '; else bad := bad + 1; out := out || 'ITS METHOD CAME OFF IS WRONG; '; end if;
  perform public.agent_timeline_segment(tb, 'auction', true);
  if coalesce(((select method from public.timeline_methods where timeline_id = tb and ended_on is null) = 'auction'), false) then out := out || 'auction segment brings its method; '; else bad := bad + 1; out := out || 'AUCTION SEGMENT BRINGS ITS METHOD IS WRONG; '; end if;
  begin perform public.agent_timeline_segment(tb, 'nope', true); bad := bad + 1; out := out || 'A TEMPLATE NOT ON THE LIST WAS ALLOWED; '; exception when others then out := out || 'a template not on the list: refused; '; end;
  j := public.agent_timeline_clear_steps(tb);
  if coalesce((exists (select 1 from public.timeline_steps where id = s1) and exists (select 1 from public.timeline_steps where id = s2) and not exists (select 1 from public.timeline_steps where timeline_id = tb and segment is not null and done_at is null and not edited)), false) then out := out || 'clear all steps keeps his own, ticked and changed; '; else bad := bad + 1; out := out || 'CLEAR ALL STEPS KEEPS HIS OWN, TICKED AND CHANGED IS WRONG; '; end if;
  perform public.agent_timeline_step(tb, jsonb_build_object('action', 'remove', 'id', s1));
  if coalesce((not exists (select 1 from public.timeline_steps where id = s1)), false) then out := out || 'a step removed; '; else bad := bad + 1; out := out || 'A STEP REMOVED IS WRONG; '; end if;

  -- 8. methods: finish date only for the ultimatum ones; no sale, then another method after a pause
  begin perform public.agent_timeline_method(tb, '{"action":"set","method":"priced","finish_at":"2027-03-14T16:00:00+13:00"}'); bad := bad + 1; out := out || 'A FINISH DATE ON A PRICED SALE WAS ALLOWED; '; exception when others then out := out || 'a finish date on a priced sale: refused; '; end;
  perform public.agent_timeline_method(tb, '{"action":"set","method":"deadline","starts_on":"2026-11-10","finish_at":"2026-12-01T16:00:00+13:00","finish_basis":"specified"}');
  j := public.agent_timeline_method(tb, '{"action":"next","method":"negotiation","pause_until":"2027-01-10"}');
  if coalesce((j->>'method' = 'negotiation' and j->>'finish_at' is null and (j->>'pause_until') = '2027-01-10' and (j->>'starts_on') = '2027-01-10'), false) then out := out || 'by negotiation after a pause; '; else bad := bad + 1; out := out || 'BY NEGOTIATION AFTER A PAUSE IS WRONG; '; end if;
  if coalesce(((select ended_how from public.timeline_methods where timeline_id = tb and method = 'deadline' and ended_on is not null order by position desc limit 1) = 'no_sale'), false) then out := out || 'the deadline stays on the line, ended with no sale; '; else bad := bad + 1; out := out || 'THE DEADLINE STAYS ON THE LINE, ENDED WITH NO SALE IS WRONG; '; end if;
  begin perform public.agent_timeline_method(tb, '{"action":"next","method":"auction","pause_until":"2020-01-01"}'); bad := bad + 1; out := out || 'A PAUSE THAT ENDS BEFORE WAS ALLOWED; '; exception when others then out := out || 'a pause that ends before: refused; '; end;

  -- 9. the signed schedule: copied in, never changed
  insert into public.properties (address) values ('RB 4 Rbtimeline Street, Rbvale') returning id into pd;
  select id into td from public.property_timelines where property_id = pd;
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (pd, 'RB 4 Rbtimeline Street, Rbvale', 'countersigned', now(),
    '{"method":"Deadline sale","schedule":{"phases":[{"title":"Pre-listing period","start":"2027-01-11","items":[]},{"title":"Pre-marketing period","start":"2027-01-12","items":[]},{"title":"Marketing period","start":"2027-01-20","items":[]},{"title":"Offer phase","start":"2027-02-09","items":[]},{"title":"Agreement phase","start":"2027-02-23","items":[]}],"events":[{"date":"2027-01-20","time":"","title":"Listing goes live online"},{"date":"2027-01-23","time":"11:00am","title":"First open home"},{"date":"2027-02-09","time":"4:00pm","title":"Deadline closes"}]}}')
    returning id into ag;
  x := (select md5(to_jsonb(a)::text) from public.agreements a where a.id = ag);
  if coalesce((public.agent_timeline_get(pd)->'suggestion'->>'to' = '5'), false) then out := out || 'countersigned suggests campaign; '; else bad := bad + 1; out := out || 'COUNTERSIGNED SUGGESTS CAMPAIGN IS WRONG; '; end if;
  if coalesce(((public.agent_timeline_get(pd)->'schedule'->>'events')::int = 3), false) then out := out || 'the signed schedule is offered; '; else bad := bad + 1; out := out || 'THE SIGNED SCHEDULE IS OFFERED IS WRONG; '; end if;
  perform public.agent_timeline_move(td, 5, null, null);
  j := public.agent_timeline_from_schedule(td);
  if coalesce(((select starts_on from public.timeline_stages where timeline_id = td and stage = 5) = date '2027-01-20' and (select ends_on from public.timeline_stages where timeline_id = td and stage = 5) = date '2027-02-09'), false) then out := out || 'campaign dates from schedule 7; '; else bad := bad + 1; out := out || 'CAMPAIGN DATES FROM SCHEDULE 7 IS WRONG; '; end if;
  if coalesce(((select count(*) from public.timeline_steps where timeline_id = td and segment = 'signed_schedule') = 3), false) then out := out || 'its three key dates as steps; '; else bad := bad + 1; out := out || 'ITS THREE KEY DATES AS STEPS IS WRONG; '; end if;
  if coalesce(((select method || ':' || finish_basis || ':' || to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') from public.timeline_methods where timeline_id = td and ended_on is null) = 'deadline:agreed:2027-02-09 16:00'), false) then out := out || 'deadline from the agreement, as agreed; '; else bad := bad + 1; out := out || 'DEADLINE FROM THE AGREEMENT, AS AGREED IS WRONG; '; end if;
  perform public.agent_timeline_from_schedule(td);
  if coalesce(((select count(*) from public.timeline_steps where timeline_id = td and segment = 'signed_schedule') = 3), false) then out := out || 'starting again doesn''t copy twice; '; else bad := bad + 1; out := out || 'STARTING AGAIN DOESN''T COPY TWICE IS WRONG; '; end if;
  if coalesce(((select md5(to_jsonb(a)::text) from public.agreements a where a.id = ag) = x), false) then out := out || 'the signed agreement is unchanged; '; else bad := bad + 1; out := out || 'THE SIGNED AGREEMENT IS UNCHANGED IS WRONG; '; end if;
  begin perform public.agent_timeline_from_schedule(ta); bad := bad + 1; out := out || 'NO SCHEDULE TO START FROM WAS ALLOWED; '; exception when others then out := out || 'no schedule to start from: refused; '; end;

  -- 10. the seller's view: stages 3 to 8, no notes, nothing hidden, no date on negotiate, conditions and settlement by the offer
  insert into public.properties (address) values ('RB 5 Rbtimeline Street, Rbvale') returning id into pe;
  select id into te from public.property_timelines where property_id = pe;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pe, 1, 'Rb Owner Five', 'Rb', 'rb-tl-owner@example.com', 'owner');
  -- they also signed this round's agency agreement (made up, no email; rolled back with the block): after new owners they stay a party to it
  insert into auth.users (id) values (owner_sub);
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (pe, 'RB 5 Rbtimeline Street, Rbvale', 'countersigned', now() - interval '40 days', now() - interval '30 days') returning id into ag2;
  insert into public.agreement_people (agreement_id, user_id, legal_name, position) values (ag2, owner_sub, 'Rb Owner Five', 1);
  perform public.agent_timeline_dates(te, '[{"stage":4,"starts_on":"2027-02-01","ends_on":"2027-02-22"},{"stage":5,"starts_on":"2027-02-22","ends_on":"2027-03-14"},{"stage":7,"starts_on":"2027-03-14","ends_on":"2027-03-28"},{"stage":8,"starts_on":"2027-03-28","ends_on":"2027-05-09"}]');
  perform public.agent_timeline_stage_set(te, 5, '{"note":"Rb secret note"}');
  perform public.agent_timeline_stage_set(te, 4, '{"hidden":true}');
  perform public.agent_timeline_step(te, '{"action":"add","stage":5,"title":"Rb hidden step","on_date":"2027-02-25","hidden":true}');
  perform public.agent_timeline_step(te, '{"action":"add","stage":5,"title":"Rb open home","on_date":"2027-02-27","at_time":"11am"}');
  perform public.agent_timeline_step(te, '{"action":"add","stage":8,"title":"Rb settlement day","on_date":"2027-05-09"}');
  perform public.agent_timeline_step(te, '{"action":"add","stage":2,"title":"Rb nurture call"}');
  perform public.agent_timeline_method(te, '{"action":"set","method":"priced"}');
  perform set_config('request.jwt.claims', owner_c, true);
  j := public.vendor_timeline_read(pe);
  if coalesce(((select array_agg((s->>'stage')::int order by (s->>'stage')::int) from jsonb_array_elements(j->'stages') s) = array[3,5,6,7,8]), false) then out := out || 'the seller sees 3, 5, 6, 7, 8 (4 hidden); '; else bad := bad + 1; out := out || 'THE SELLER SEES 3, 5, 6, 7, 8 (4 HIDDEN) IS WRONG; '; end if;
  if coalesce((position('Rb secret note' in j::text) = 0 and position('"note"' in j::text) = 0), false) then out := out || 'no note reaches the seller; '; else bad := bad + 1; out := out || 'NO NOTE REACHES THE SELLER IS WRONG; '; end if;
  if coalesce((position('Rb hidden step' in j::text) = 0 and position('Rb nurture call' in j::text) = 0), false) then out := out || 'no hidden or warm step; '; else bad := bad + 1; out := out || 'NO HIDDEN OR WARM STEP IS WRONG; '; end if;
  if coalesce((position('Rb open home' in j::text) > 0), false) then out := out || 'a visible step; '; else bad := bad + 1; out := out || 'A VISIBLE STEP IS WRONG; '; end if;
  if coalesce(((select s->>'starts_on' is null and (s->>'by_offer')::boolean from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)), false) then out := out || 'settlement: to be set by the offer; '; else bad := bad + 1; out := out || 'SETTLEMENT: TO BE SET BY THE OFFER IS WRONG; '; end if;
  if coalesce(((select st->>'on_date' is null from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where (s->>'stage')::int = 8)), false) then out := out || 'a settlement step undated before an accepted offer; '; else bad := bad + 1; out := out || 'A SETTLEMENT STEP UNDATED BEFORE AN ACCEPTED OFFER IS WRONG; '; end if;
  if coalesce(((select s->>'starts_on' is null and s->>'ends_on' is null from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 6)), false) then out := out || 'negotiate has no date; '; else bad := bad + 1; out := out || 'NEGOTIATE HAS NO DATE IS WRONG; '; end if;
  if coalesce(((select m->>'finish_at' is null from jsonb_array_elements(j->'methods') m limit 1)), false) then out := out || 'a priced sale shows no finish; '; else bad := bad + 1; out := out || 'A PRICED SALE SHOWS NO FINISH IS WRONG; '; end if;
  if coalesce((public.vendor_timelines_mine() @> jsonb_build_array(jsonb_build_object('property_id', pe))), false) then out := out || 'listed as theirs; '; else bad := bad + 1; out := out || 'LISTED AS THEIRS IS WRONG; '; end if;
  begin perform public.vendor_timeline_read(pa); bad := bad + 1; out := out || 'A SELLER READING ANOTHER HOME WAS ALLOWED; '; exception when others then out := out || 'a seller reading another home: refused; '; end;
  begin perform public.agent_timeline_get(pe); bad := bad + 1; out := out || 'A SELLER READING TIM''S VIEW WAS ALLOWED; '; exception when others then out := out || 'a seller reading tim''s view: refused; '; end;
  begin perform public.agent_timeline_move(te, 4, null, null); bad := bad + 1; out := out || 'A SELLER MOVING A STAGE WAS ALLOWED; '; exception when others then out := out || 'a seller moving a stage: refused; '; end;
  j := public.vendor_timeline_comment(pe, 5, 'Rb can we move the open home?');
  if coalesce((j->>'id' is not null and j->>'message_id' is not null), false) then out := out || 'the comment is kept and passed to send a message; '; else bad := bad + 1; out := out || 'THE COMMENT IS KEPT AND PASSED TO SEND A MESSAGE IS WRONG; '; end if;
  if coalesce(((select page from public.contact_messages where id = (j->>'message_id')::uuid) = 'Your timeline'), false) then out := out || 'its message names the timeline; '; else bad := bad + 1; out := out || 'ITS MESSAGE NAMES THE TIMELINE IS WRONG; '; end if;
  mid := (j->>'message_id')::uuid; cid := (j->>'id')::uuid;
  begin perform public.vendor_timeline_comment(pe, 4, 'Rb hidden stage'); bad := bad + 1; out := out || 'A COMMENT ON A HIDDEN STAGE WAS ALLOWED; '; exception when others then out := out || 'a comment on a hidden stage: refused; '; end;
  begin perform public.vendor_timeline_comment(pe, 2, 'Rb warm'); bad := bad + 1; out := out || 'A COMMENT ON WARM WAS ALLOWED; '; exception when others then out := out || 'a comment on warm: refused; '; end;
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.vendor_timeline_read(pe); bad := bad + 1; out := out || 'A STRANGER READING WAS ALLOWED; '; exception when others then out := out || 'a stranger reading: refused; '; end;
  begin perform public.vendor_timeline_comment(pe, null, 'Rb hi'); bad := bad + 1; out := out || 'A STRANGER COMMENTING WAS ALLOWED; '; exception when others then out := out || 'a stranger commenting: refused; '; end;
  if coalesce((public.vendor_timelines_mine() = '[]'::jsonb), false) then out := out || 'a stranger has none; '; else bad := bad + 1; out := out || 'A STRANGER HAS NONE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  if coalesce(((select jsonb_array_length(b->'comments') from jsonb_array_elements(public.agent_timelines_brief(array[pe])) b) = 1), false) then out := out || 'the comment on needs you; '; else bad := bad + 1; out := out || 'THE COMMENT ON NEEDS YOU IS WRONG; '; end if;
  n := public.agent_timeline_comments_seen(array[cid]);
  if coalesce((n = 1 and (select done_at is not null from public.contact_messages where id = mid)), false) then out := out || 'seen, and its message done; '; else bad := bad + 1; out := out || 'SEEN, AND ITS MESSAGE DONE IS WRONG; '; end if;

  -- 11. new owners: the old timeline is kept read only and a fresh one starts
  update public.properties set stage = 'settled' where id = pe;
  perform public.agent_reopen_property(pe, true);
  if coalesce(((select count(*) from public.property_timelines where property_id = pe) = 2 and (select closed_at is not null from public.property_timelines where id = te)), false) then out := out || 'new owners: old closed, a fresh one; '; else bad := bad + 1; out := out || 'NEW OWNERS: OLD CLOSED, A FRESH ONE IS WRONG; '; end if;
  if coalesce(((select cycle from public.property_timelines where property_id = pe and closed_at is null) = 2), false) then out := out || 'the fresh one is round 2; '; else bad := bad + 1; out := out || 'THE FRESH ONE IS ROUND 2 IS WRONG; '; end if;
  begin perform public.agent_timeline_move(te, 6, null, null); bad := bad + 1; out := out || 'MOVING AN OLD ROUND WAS ALLOWED; '; exception when others then out := out || 'moving an old round: refused; '; end;
  begin perform public.agent_timeline_step(te, '{"action":"add","stage":5,"title":"Rb late"}'); bad := bad + 1; out := out || 'A STEP ON AN OLD ROUND WAS ALLOWED; '; exception when others then out := out || 'a step on an old round: refused; '; end;
  begin update public.timeline_stages set note = 'x' where timeline_id = te and stage = 5; bad := bad + 1; out := out || 'CHANGING AN OLD ROUND DIRECTLY WAS ALLOWED; '; exception when others then out := out || 'changing an old round directly: refused; '; end;
  if coalesce((public.agent_timeline_get(pe, te)->'timeline'->>'closed_at' is not null), false) then out := out || 'the old round still reads; '; else bad := bad + 1; out := out || 'THE OLD ROUND STILL READS IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where property_id = pe and closed_at is null) = 1), false) then out := out || 'the fresh one starts at capture, not at the old settlement; '; else bad := bad + 1; out := out || 'THE FRESH ONE STARTS AT CAPTURE, NOT AT THE OLD SETTLEMENT IS WRONG; '; end if;
  begin delete from public.timeline_steps where timeline_id = te; bad := bad + 1; out := out || 'DELETING AN OLD ROUND''S STEPS WAS ALLOWED; '; exception when others then out := out || 'deleting an old round''s steps: refused; '; end;
  begin delete from public.timeline_stages where timeline_id = te; bad := bad + 1; out := out || 'DELETING AN OLD ROUND''S STAGES WAS ALLOWED; '; exception when others then out := out || 'deleting an old round''s stages: refused; '; end;
  begin delete from public.timeline_methods where timeline_id = te; bad := bad + 1; out := out || 'DELETING AN OLD ROUND''S METHODS WAS ALLOWED; '; exception when others then out := out || 'deleting an old round''s methods: refused; '; end;
  begin delete from public.timeline_comments where timeline_id = te; bad := bad + 1; out := out || 'DELETING AN OLD ROUND''S COMMENTS WAS ALLOWED; '; exception when others then out := out || 'deleting an old round''s comments: refused; '; end;
  -- the past owner is still a party to their own agreement, but never reads or comments on the new owners' timeline
  perform set_config('request.jwt.claims', owner_c, true);
  if coalesce((public.is_property_party(pe)), false) then out := out || 'the past owner still reaches their own agreement; '; else bad := bad + 1; out := out || 'THE PAST OWNER STILL REACHES THEIR OWN AGREEMENT IS WRONG; '; end if;
  begin perform public.vendor_timeline_read(pe); bad := bad + 1; out := out || 'A PAST OWNER READING THE NEW OWNERS'' TIMELINE WAS ALLOWED; '; exception when others then out := out || 'a past owner reading the new owners'' timeline: refused; '; end;
  begin perform public.vendor_timeline_comment(pe, null, 'Rb old owner'); bad := bad + 1; out := out || 'A PAST OWNER COMMENTING ON IT WAS ALLOWED; '; exception when others then out := out || 'a past owner commenting on it: refused; '; end;
  if coalesce((not (public.vendor_timelines_mine() @> jsonb_build_array(jsonb_build_object('property_id', pe)))), false) then out := out || 'not listed for the past owner; '; else bad := bad + 1; out := out || 'NOT LISTED FOR THE PAST OWNER IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  update public.properties set stage = 'appraisal' where id = pe;

  -- 12. templates in Settings
  j := public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb open homes","blurb":"Rb","steps":[{"stage":5,"title":"Rb open","day":2,"time":"11am"}],"lengths":{"5":21}}');
  if coalesce((j->>'key' = 'rb_open_homes' and j->'stages' = '[5]'::jsonb), false) then out := out || 'a new segment on his list; '; else bad := bad + 1; out := out || 'A NEW SEGMENT ON HIS LIST IS WRONG; '; end if;
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad","steps":[{"stage":12,"title":"x"}]}'); bad := bad + 1; out := out || 'A STEP IN A TENTH STAGE WAS ALLOWED; '; exception when others then out := out || 'a step in a tenth stage: refused; '; end;
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad","lengths":{"6":3}}'); bad := bad + 1; out := out || 'A LENGTH ON NEGOTIATE WAS ALLOWED; '; exception when others then out := out || 'a length on negotiate: refused; '; end;
  begin perform public.agent_timeline_template_save(null, '{"kind":"whole","name":"Rb bad","parts":["nope"]}'); bad := bad + 1; out := out || 'A WHOLE TEMPLATE OF UNKNOWN PARTS WAS ALLOWED; '; exception when others then out := out || 'a whole template of unknown parts: refused; '; end;
  perform public.agent_timeline_template_save('residential', '{"name":"Rb residential"}');
  if coalesce(((select name from public.timeline_templates where key = 'residential') = 'Rb residential' and (select cardinality(parts) from public.timeline_templates where key = 'residential') = 4), false) then out := out || 'renamed, parts kept; '; else bad := bad + 1; out := out || 'RENAMED, PARTS KEPT IS WRONG; '; end if;
  perform public.agent_timeline_template_archive('rb_open_homes', true);
  begin perform public.agent_timeline_segment(ta, 'rb_open_homes', true); bad := bad + 1; out := out || 'AN ARCHIVED TEMPLATE WAS ALLOWED; '; exception when others then out := out || 'an archived template: refused; '; end;

  -- 13. who may do what: nobody writes directly; anon runs nothing; a seller reads no table
  perform set_config('request.jwt.claims', agent, true);
  execute 'set local role authenticated';
  begin insert into public.property_timelines (property_id, stage) values (pa, 3); bad := bad + 1; out := out || 'TIM WRITING A TIMELINE DIRECTLY WAS ALLOWED; '; exception when others then out := out || 'tim writing a timeline directly: refused; '; end;
  begin update public.timeline_stages set note = 'x' where timeline_id = ta; bad := bad + 1; out := out || 'TIM WRITING A STAGE DIRECTLY WAS ALLOWED; '; exception when others then out := out || 'tim writing a stage directly: refused; '; end;
  begin delete from public.timeline_steps where timeline_id = tb; bad := bad + 1; out := out || 'TIM DELETING STEPS DIRECTLY WAS ALLOWED; '; exception when others then out := out || 'tim deleting steps directly: refused; '; end;
  begin perform public.timeline_start(pa, 'x'); bad := bad + 1; out := out || 'CALLING AN INTERNAL HELPER WAS ALLOWED; '; exception when others then out := out || 'calling an internal helper: refused; '; end;
  if coalesce(((select count(*) from public.property_timelines) > 0), false) then out := out || 'tim reads the timelines; '; else bad := bad + 1; out := out || 'TIM READS THE TIMELINES IS WRONG; '; end if;
  perform set_config('request.jwt.claims', owner_c, true);
  if coalesce(((select count(*) from public.property_timelines) = 0 and (select count(*) from public.timeline_steps) = 0 and (select count(*) from public.timeline_comments) = 0), false) then out := out || 'a seller reads no table; '; else bad := bad + 1; out := out || 'A SELLER READS NO TABLE IS WRONG; '; end if;
  execute 'reset role';
  execute 'set local role anon';
  begin perform public.vendor_timeline_read(pe); bad := bad + 1; out := out || 'ANON READING A TIMELINE WAS ALLOWED; '; exception when others then out := out || 'anon reading a timeline: refused; '; end;
  begin perform public.agent_timelines_brief(null); bad := bad + 1; out := out || 'ANON READING THE BRIEF WAS ALLOWED; '; exception when others then out := out || 'anon reading the brief: refused; '; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true);

  -- 15. new owners start afresh: nothing from the earlier round (the settlement, its offer, agreement, first visit) carries over
  insert into public.properties (address, created_at) values ('RB 7 Rbtimeline Street, Rbvale', now() - interval '200 days') returning id into pq;
  insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), pq, 'address', now() - interval '150 days');
  insert into public.agreements (property_id, address, status, created_at, countersigned_at) values (pq, 'RB 7 Rbtimeline Street, Rbvale', 'countersigned', now() - interval '140 days', now() - interval '130 days');
  insert into public.property_offers (property_id, created_at) values (pq, now() - interval '100 days');
  update public.properties set stage = 'settled', stage_at = now() - interval '20 days' where id = pq;
  select id into tq from public.property_timelines where property_id = pq and closed_at is null;
  if coalesce((public.timeline_real_stage(pq) = 9), false) then out := out || 'round 1: a settled home is at re-circle; '; else bad := bad + 1; out := out || 'ROUND 1: A SETTLED HOME IS AT RE-CIRCLE IS WRONG; '; end if;
  perform public.agent_reopen_property(pq, true);
  select id into tq2 from public.property_timelines where property_id = pq and closed_at is null;
  if coalesce((tq2 is not null and tq2 <> tq and (select closed_at is not null from public.property_timelines where id = tq)), false) then out := out || 'new owners: a fresh timeline; '; else bad := bad + 1; out := out || 'NEW OWNERS: A FRESH TIMELINE IS WRONG; '; end if;
  if coalesce(((select stage from public.property_timelines where id = tq2) = 1), false) then out := out || 'round 2 starts at capture, not re-circle; '; else bad := bad + 1; out := out || 'ROUND 2 STARTS AT CAPTURE, NOT RE-CIRCLE IS WRONG; '; end if;
  if coalesce(((select starts_on from public.timeline_stages where timeline_id = tq2 and stage = 1) = today and not exists (select 1 from public.timeline_stages where timeline_id = tq2 and stage > 1 and starts_on is not null)), false) then out := out || 'round 2: only capture dated (today); '; else bad := bad + 1; out := out || 'ROUND 2: ONLY CAPTURE DATED (TODAY) IS WRONG; '; end if;
  if coalesce((public.agent_timeline_get(pq)->'suggestion' = 'null'::jsonb), false) then out := out || 'round 2: no suggestion from the old round; '; else bad := bad + 1; out := out || 'ROUND 2: NO SUGGESTION FROM THE OLD ROUND IS WRONG; '; end if;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pq, 1, 'Rb New Owner', 'Rb', 'rb-tl-new@example.com', 'owner');
  perform set_config('request.jwt.claims', new_c, true);
  j := public.vendor_timeline_read(pq);
  if coalesce((j->'at_stage' = 'null'::jsonb and not exists (select 1 from jsonb_array_elements(j->'stages') s where (s->>'happened')::boolean)), false) then out := out || 'the new owners'' page is not all done; '; else bad := bad + 1; out := out || 'THE NEW OWNERS'' PAGE IS NOT ALL DONE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  insert into public.first_visits (id, property_id, started_from, started_at) values (gen_random_uuid(), pq, 'address', now());
  if coalesce((public.agent_timeline_get(pq)->'suggestion'->>'to' = '3'), false) then out := out || 'a first visit in the new round suggests appraise; '; else bad := bad + 1; out := out || 'A FIRST VISIT IN THE NEW ROUND SUGGESTS APPRAISE IS WRONG; '; end if;
  -- a property's delete still takes its timelines with it, the closed one too
  insert into public.properties (address) values ('RB 9 Rbtimeline Street, Rbvale') returning id into pr;
  update public.properties set stage = 'settled', stage_at = now() - interval '5 days' where id = pr;
  perform public.agent_reopen_property(pr, true);
  if coalesce(((select count(*) from public.property_timelines where property_id = pr and closed_at is not null) = 1), false) then out := out || 'a closed round to delete; '; else bad := bad + 1; out := out || 'A CLOSED ROUND TO DELETE IS WRONG; '; end if;
  begin delete from public.properties where id = pr; ok := true; exception when others then ok := false; out := out || 'delete said: ' || sqlerrm || '; '; end;
  if coalesce((ok and not exists (select 1 from public.property_timelines where property_id = pr) and not exists (select 1 from public.timeline_stages s where not exists (select 1 from public.property_timelines t where t.id = s.timeline_id))), false) then out := out || 'deleting the property takes its timelines, closed ones too; '; else bad := bad + 1; out := out || 'DELETING THE PROPERTY TAKES ITS TIMELINES, CLOSED ONES TOO IS WRONG; '; end if;

  -- 16. a home planned with the residential template: stretching, moving, no date yet, the seller's words, a finish date Tim set
  insert into public.properties (address) values ('RB 8 Rbtimeline Street, Rbvale') returning id into px;
  select id into tx from public.property_timelines where property_id = px;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (px, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(tx, 'residential');
  perform public.agent_timeline_dates(tx, '[{"stage":3,"starts_on":"2027-01-04","ends_on":"2027-01-18"},{"stage":4,"starts_on":"2027-01-18","ends_on":"2027-02-08"},{"stage":5,"starts_on":"2027-02-08","ends_on":"2027-02-28"},{"stage":7,"starts_on":"2027-02-28","ends_on":"2027-03-14"},{"stage":8,"starts_on":"2027-03-14","ends_on":"2027-04-25"}]', '{"kind":"sold","date":"2027-03-14"}');
  perform public.agent_timeline_method(tx, '{"action":"set","method":"deadline","finish_at":"2027-02-28T16:00:00+13:00","finish_basis":"proposed"}');
  if coalesce(((select segment from public.timeline_methods where timeline_id = tx and ended_on is null) = 'sale_deadline'), false) then out := out || 'a proposed date keeps the run with its segment; '; else bad := bad + 1; out := out || 'A PROPOSED DATE KEEPS THE RUN WITH ITS SEGMENT IS WRONG; '; end if;
  s4 := (public.agent_timeline_step(tx, '{"action":"add","stage":5,"title":"Rb own call","on_date":"2027-02-15"}')->>'id')::uuid;
  -- stretch the end (shift 0, as the page sends): the end-counted steps and the proposed finish go with it; the rest stay
  perform public.agent_timeline_dates(tx, '[{"stage":5,"starts_on":"2027-02-08","ends_on":"2027-03-07","shift":0}]');
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tx and title = 'Deadline closes') = date '2027-03-07'), false) then out := out || 'stretching the end takes deadline closes with it; '; else bad := bad + 1; out := out || 'STRETCHING THE END TAKES DEADLINE CLOSES WITH IT IS WRONG; '; end if;
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tx and title = 'Every buyer who came through followed up for an offer') = date '2027-03-04'), false) then out := out || 'and the step three days before the end; '; else bad := bad + 1; out := out || 'AND THE STEP THREE DAYS BEFORE THE END IS WRONG; '; end if;
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tx and title = 'Goes live online') = date '2027-02-08' and (select on_date from public.timeline_steps where id = s4) = date '2027-02-15'), false) then out := out || 'start-counted and tim''s own steps stay; '; else bad := bad + 1; out := out || 'START-COUNTED AND TIM''S OWN STEPS STAY IS WRONG; '; end if;
  if coalesce((to_char((select finish_at from public.timeline_methods where timeline_id = tx and ended_on is null) at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') = '2027-03-07 16:00'), false) then out := out || 'the proposed finish follows, same time of day; '; else bad := bad + 1; out := out || 'THE PROPOSED FINISH FOLLOWS, SAME TIME OF DAY IS WRONG; '; end if;
  -- move the bar a week: template steps from the bar, Tim's own by the shift, each once
  perform public.agent_timeline_dates(tx, '[{"stage":5,"starts_on":"2027-02-15","ends_on":"2027-03-14","shift":7}]');
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tx and title = 'Goes live online') = date '2027-02-15' and (select on_date from public.timeline_steps where id = s4) = date '2027-02-22'
    and (select on_date from public.timeline_steps where timeline_id = tx and title = 'Deadline closes') = date '2027-03-14'), false) then out := out || 'a moved bar: template steps from it, his own by the shift; '; else bad := bad + 1; out := out || 'A MOVED BAR: TEMPLATE STEPS FROM IT, HIS OWN BY THE SHIFT IS WRONG; '; end if;
  -- stretching the start with stage_set: the start-counted steps follow
  perform public.agent_timeline_stage_set(tx, 5, '{"starts_on":"2027-02-17"}');
  if coalesce(((select on_date from public.timeline_steps where timeline_id = tx and title = 'Goes live online') = date '2027-02-17' and (select on_date from public.timeline_steps where id = s4) = date '2027-02-22'), false) then out := out || 'a stage set: template steps from the new start, his own stay; '; else bad := bad + 1; out := out || 'A STAGE SET: TEMPLATE STEPS FROM THE NEW START, HIS OWN STAY IS WRONG; '; end if;
  -- the sellers' words: steps speak to them; Tim's own checklist is hidden from them
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(px);
  if coalesce((position('Your weekly report' in j::text) > 0 and position('Pre-auction' in j::text) = 0 and position('to the sellers' in j::text) = 0), false) then out := out || 'the seller''s steps speak to them; '; else bad := bad + 1; out := out || 'THE SELLER''S STEPS SPEAK TO THEM IS WRONG; '; end if;
  if coalesce((position('Commission received' in j::text) = 0 and position('SOLD sign up' in j::text) = 0 and position('check in with both lawyers' in j::text) = 0), false) then out := out || 'tim''s own checklist is hidden from the seller; '; else bad := bad + 1; out := out || 'TIM''S OWN CHECKLIST IS HIDDEN FROM THE SELLER IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- no date yet (as the Plan sheet sends it): the ghosts keep no dated template step and no proposed deadline
  perform public.agent_timeline_dates(tx, '[{"stage":3,"starts_on":null,"ends_on":null},{"stage":4,"starts_on":null,"ends_on":null},{"stage":5,"starts_on":null,"ends_on":null},{"stage":7,"starts_on":null,"ends_on":null},{"stage":8,"starts_on":null,"ends_on":null},{"stage":2,"ends_on":null}]',
    '{"kind":"none","date":null,"open_ended":true}');
  if coalesce((not exists (select 1 from public.timeline_steps where timeline_id = tx and tpl_day is not null and not edited and done_at is null and on_date is not null and stage between 3 and 8)), false) then out := out || 'no date yet: no template step in a ghost keeps a date; '; else bad := bad + 1; out := out || 'NO DATE YET: NO TEMPLATE STEP IN A GHOST KEEPS A DATE IS WRONG; '; end if;
  if coalesce(((select finish_at is null and finish_basis is null from public.timeline_methods where timeline_id = tx and ended_on is null)), false) then out := out || 'no date yet: the proposed deadline goes; '; else bad := bad + 1; out := out || 'NO DATE YET: THE PROPOSED DEADLINE GOES IS WRONG; '; end if;
  if coalesce(((select on_date from public.timeline_steps where id = s4) = date '2027-02-22'), false) then out := out || 'tim''s own dated step keeps the date he gave it; '; else bad := bad + 1; out := out || 'TIM''S OWN DATED STEP KEEPS THE DATE HE GAVE IT IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(px);
  if coalesce((not exists (select 1 from jsonb_array_elements(j->'stages') s where s->>'starts_on' is not null or s->>'ends_on' is not null)
    and not exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where st->>'on_date' is not null)
    and not exists (select 1 from jsonb_array_elements(j->'methods') m where m->>'finish_at' is not null)), false) then out := out || 'no date yet: the seller sees no date and no deadline; '; else bad := bad + 1; out := out || 'NO DATE YET: THE SELLER SEES NO DATE AND NO DEADLINE IS WRONG; '; end if;
  if coalesce((exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') st where st->>'title' = 'Rb own call' and st->>'on_date' is null and st->>'at_time' = '')), false) then out := out || 'tim''s own step in a ghost shows the seller no date; '; else bad := bad + 1; out := out || 'TIM''S OWN STEP IN A GHOST SHOWS THE SELLER NO DATE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_step(tx, jsonb_build_object('action', 'remove', 'id', s4));
  -- a finish date Tim specified is his: taking the segment off, clearing all steps or swapping the template leaves it running
  perform public.agent_timeline_method(tx, '{"action":"set","method":"deadline","finish_at":"2027-03-20T16:00:00+13:00","finish_basis":"specified"}');
  perform public.agent_timeline_segment(tx, 'sale_deadline', false);
  if coalesce(((select method || ':' || finish_basis from public.timeline_methods where timeline_id = tx and ended_on is null) = 'deadline:specified'), false) then out := out || 'a specified finish date stays when its segment comes off; '; else bad := bad + 1; out := out || 'A SPECIFIED FINISH DATE STAYS WHEN ITS SEGMENT COMES OFF IS WRONG; '; end if;
  perform public.agent_timeline_segment(tx, 'sale_deadline', true);
  perform public.agent_timeline_clear_steps(tx);
  if coalesce(((select method || ':' || finish_basis from public.timeline_methods where timeline_id = tx and ended_on is null) = 'deadline:specified'), false) then out := out || 'and when all steps are cleared; '; else bad := bad + 1; out := out || 'AND WHEN ALL STEPS ARE CLEARED IS WRONG; '; end if;
  perform public.agent_timeline_whole(tx, 'larger');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = tx and ended_on is null) = 1 and (select method || ':' || finish_basis from public.timeline_methods where timeline_id = tx and ended_on is null) = 'deadline:specified'), false) then out := out || 'and when the template is swapped; '; else bad := bad + 1; out := out || 'AND WHEN THE TEMPLATE IS SWAPPED IS WRONG; '; end if;

  -- 17. plain words, never a raw error: values of the wrong kind
  begin perform public.agent_timeline_step(tx, '{"action":"add","stage":5,"title":"Rb x","hidden":"yes"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Hide from seller is on or off'), false) then out := out || 'a step''s hide that isn''t on or off; '; else bad := bad + 1; out := out || 'A STEP''S HIDE THAT ISN''T ON OR OFF IS WRONG; '; end if;
  begin perform public.agent_timeline_step(tx, '{"action":"add","stage":5.5,"title":"Rb x"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Choose one of the nine stages'), false) then out := out || 'a step in stage 5.5; '; else bad := bad + 1; out := out || 'A STEP IN STAGE 5.5 IS WRONG; '; end if;
  s4 := (public.agent_timeline_step(tx, '{"action":"add","stage":5,"title":"Rb kind"}')->>'id')::uuid;
  begin perform public.agent_timeline_step(tx, jsonb_build_object('action', 'edit', 'id', s4, 'stage', '5')); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Choose one of the nine stages'), false) then out := out || 'a step moved to stage "5" (words); '; else bad := bad + 1; out := out || 'A STEP MOVED TO STAGE "5" (WORDS) IS WRONG; '; end if;
  begin perform public.agent_timeline_step(tx, jsonb_build_object('action', 'edit', 'id', s4, 'hidden', 'no')); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Hide from seller is on or off'), false) then out := out || 'an edit''s hide that isn''t on or off; '; else bad := bad + 1; out := out || 'AN EDIT''S HIDE THAT ISN''T ON OR OFF IS WRONG; '; end if;
  begin perform public.agent_timeline_step(tx, jsonb_build_object('action', 'tick', 'id', s4, 'done', 1)); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Ticked is on or off'), false) then out := out || 'a tick that isn''t on or off; '; else bad := bad + 1; out := out || 'A TICK THAT ISN''T ON OR OFF IS WRONG; '; end if;
  begin perform public.agent_timeline_dates(tx, '[{"stage":5.5,"starts_on":null}]'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Choose one of the nine stages'), false) then out := out || 'dates for stage 5.5; '; else bad := bad + 1; out := out || 'DATES FOR STAGE 5.5 IS WRONG; '; end if;
  begin perform public.agent_timeline_dates(tx, '[]', '{"kind":"none","open_ended":"yes"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'No date yet is on or off'), false) then out := out || 'an open time frame that isn''t on or off; '; else bad := bad + 1; out := out || 'AN OPEN TIME FRAME THAT ISN''T ON OR OFF IS WRONG; '; end if;
  begin perform public.agent_timeline_stage_set(tx, 5, '{"start_confirmed":"yes"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Confirmed is on or off'), false) then out := out || 'a confirmation that isn''t on or off; '; else bad := bad + 1; out := out || 'A CONFIRMATION THAT ISN''T ON OR OFF IS WRONG; '; end if;
  begin perform public.agent_timeline_stage_set(tx, 5, '{"shift_steps":1}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Move the steps is on or off'), false) then out := out || 'move the steps that isn''t on or off; '; else bad := bad + 1; out := out || 'MOVE THE STEPS THAT ISN''T ON OR OFF IS WRONG; '; end if;
  begin perform public.agent_timeline_method(tx, '{"action":"next","method":"priced","no_sale":"no"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'No sale is on or off' and (select count(*) from public.timeline_methods where timeline_id = tx and ended_on is null and method = 'deadline') = 1), false) then out := out || 'no sale that isn''t on or off (nothing ended); '; else bad := bad + 1; out := out || 'NO SALE THAT ISN''T ON OR OFF (NOTHING ENDED) IS WRONG; '; end if;
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad hide","steps":[{"stage":5,"title":"x","hidden":"yes"}]}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Hide from seller is on or off'), false) then out := out || 'a template step''s hide that isn''t on or off; '; else bad := bad + 1; out := out || 'A TEMPLATE STEP''S HIDE THAT ISN''T ON OR OFF IS WRONG; '; end if;
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad stage","steps":[{"stage":5.5,"title":"x"}]}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'Each step sits in one of the nine stages'), false) then out := out || 'a template step in stage 5.5; '; else bad := bad + 1; out := out || 'A TEMPLATE STEP IN STAGE 5.5 IS WRONG; '; end if;
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad time","method":{"method":"deadline","time":"4pm"}}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'The finish time looks like 16:00'), false) then out := out || 'a template finish time that isn''t like 16:00; '; else bad := bad + 1; out := out || 'A TEMPLATE FINISH TIME THAT ISN''T LIKE 16:00 IS WRONG; '; end if;
  begin perform public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb bad day","method":{"method":"deadline","day":"two"}}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'The method''s day is a whole number of days, up to 400'), false) then out := out || 'a template finish day in words; '; else bad := bad + 1; out := out || 'A TEMPLATE FINISH DAY IN WORDS IS WRONG; '; end if;
  -- a signed agreement whose schedule isn't a list: no error reading the timeline, and plain words starting from it
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (px, 'RB 8 Rbtimeline Street, Rbvale', 'countersigned', now(), '{"schedule":{"phases":{"a":1},"events":{"b":2}}}');
  begin j := public.agent_timeline_get(px); x := coalesce(j->>'schedule', 'none'); exception when others then x := sqlerrm; end;
  if coalesce((x = 'none'), false) then out := out || 'a schedule that isn''t a list reads as none; '; else bad := bad + 1; out := out || 'A SCHEDULE THAT ISN''T A LIST READS AS NONE IS WRONG; '; end if;
  begin perform public.agent_timeline_from_schedule(tx); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'There is no signed campaign schedule to start from'), false) then out := out || 'and starting from it says so plainly; '; else bad := bad + 1; out := out || 'AND STARTING FROM IT SAYS SO PLAINLY IS WRONG; '; end if;

  -- 18. review round 2: a template applied before Campaign has dates (the new-lead flow), then planned; no date yet, then a date again
  insert into public.properties (address) values ('RB 15 Rbtimeline Street, Rbvale') returning id into py;
  select id into ty from public.property_timelines where property_id = py;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (py, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(ty, 'residential');
  if coalesce(((select starts_on is null and finish_at is null and segment = 'sale_deadline' from public.timeline_methods where timeline_id = ty and ended_on is null)), false) then out := out || 'undated: the deadline run has no start and no finish yet; '; else bad := bad + 1; out := out || 'UNDATED: THE DEADLINE RUN HAS NO START AND NO FINISH YET IS WRONG; '; end if;
  perform public.agent_timeline_dates(ty, '[{"stage":3,"starts_on":"2027-01-04","ends_on":"2027-01-18"},{"stage":4,"starts_on":"2027-01-18","ends_on":"2027-02-08"},{"stage":5,"starts_on":"2027-02-08","ends_on":"2027-02-28"},{"stage":7,"starts_on":"2027-02-28","ends_on":"2027-03-14"},{"stage":8,"starts_on":"2027-03-14","ends_on":"2027-04-25"}]', '{"kind":"sold","date":"2027-03-14"}');
  if coalesce(((select to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') || ' ' || finish_basis || ' ' || starts_on from public.timeline_methods where timeline_id = ty and ended_on is null) = '2027-02-28 16:00 proposed 2027-02-08'), false) then out := out || 'planned: the deadline takes the template''s day and time, the run campaign''s start; '; else bad := bad + 1; out := out || 'PLANNED: THE DEADLINE TAKES THE TEMPLATE''S DAY AND TIME, THE RUN CAMPAIGN''S START IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(py);
  if coalesce((exists (select 1 from jsonb_array_elements(j->'methods') m where m->>'method' = 'deadline' and (m->>'finish_at')::timestamptz = '2027-02-28 16:00 Pacific/Auckland'::timestamptz)), false) then out := out || 'the seller sees the deadline; '; else bad := bad + 1; out := out || 'THE SELLER SEES THE DEADLINE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_dates(ty, '[{"stage":5,"starts_on":null,"ends_on":null}]', '{"kind":"none","open_ended":true}');
  if coalesce(((select finish_at is null from public.timeline_methods where timeline_id = ty and ended_on is null)), false) then out := out || 'no date yet: the proposed deadline goes; '; else bad := bad + 1; out := out || 'NO DATE YET: THE PROPOSED DEADLINE GOES IS WRONG; '; end if;
  perform public.agent_timeline_stage_set(ty, 5, '{"starts_on":"2027-03-01","ends_on":"2027-03-21"}');
  if coalesce(((select to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') || ' ' || finish_basis || ' ' || starts_on from public.timeline_methods where timeline_id = ty and ended_on is null) = '2027-03-21 16:00 proposed 2027-03-01'), false) then out := out || 'a date again: the deadline comes back from the template; '; else bad := bad + 1; out := out || 'A DATE AGAIN: THE DEADLINE COMES BACK FROM THE TEMPLATE IS WRONG; '; end if;
  -- a finish date Tim specified is never recomputed
  perform public.agent_timeline_method(ty, '{"action":"set","method":"deadline","finish_at":"2027-04-01T16:00:00+13:00","finish_basis":"specified"}');
  perform public.agent_timeline_dates(ty, '[{"stage":5,"starts_on":null,"ends_on":null}]');
  perform public.agent_timeline_dates(ty, '[{"stage":5,"starts_on":"2027-03-01","ends_on":"2027-03-14"}]');
  if coalesce(((select finish_basis || ' ' || to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') from public.timeline_methods where timeline_id = ty and ended_on is null) = 'specified 2027-04-01 16:00'), false) then out := out || 'a specified finish date stays as tim set it; '; else bad := bad + 1; out := out || 'A SPECIFIED FINISH DATE STAYS AS TIM SET IT IS WRONG; '; end if;
  -- ending a method: not one that hasn't started, and never before it started
  begin perform public.agent_timeline_method(ty, '{"action":"next","method":"priced"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'This method hasn''t started yet, so it can''t end. Change the method instead' and (select count(*) from public.timeline_methods where timeline_id = ty) = 1), false) then out := out || 'a method not started yet can''t be ended; '; else bad := bad + 1; out := out || 'A METHOD NOT STARTED YET CAN''T BE ENDED IS WRONG; '; end if;
  perform public.agent_timeline_method(ty, jsonb_build_object('action', 'set', 'method', 'deadline', 'starts_on', today - 3, 'finish_at', ((today - 10)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'specified'));
  j := public.agent_timeline_method(ty, '{"action":"next","method":"priced"}');
  if coalesce(((select ended_on from public.timeline_methods where timeline_id = ty and method = 'deadline' order by position desc limit 1) = today - 3 and (j->>'starts_on')::date = today - 2), false) then out := out || 'a run whose finish came before its start ends on its start, not before; '; else bad := bad + 1; out := out || 'A RUN WHOSE FINISH CAME BEFORE ITS START ENDS ON ITS START, NOT BEFORE IS WRONG; '; end if;
  -- a template step's stage written 5.0 is read as 5; the buyers' steps carry the apostrophe
  j := public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb decimal stage","steps":[{"stage":5.0,"title":"Rb x"}]}');
  if coalesce((j->'stages' = '[5]'::jsonb), false) then out := out || 'a stage of 5.0 saves as 5; '; else bad := bad + 1; out := out || 'A STAGE OF 5.0 SAVES AS 5 IS WRONG; '; end if;
  if coalesce(((select steps::text like '%The buyers'' building inspection%' and steps::text like '%The buyers'' finance and LIM checked%' and steps::text like '%The buyers'' conditions met%' from public.timeline_templates where key = 'conditions')
    and (select steps::text like '%the buyers'' pre-settlement inspection%' from public.timeline_templates where key = 'settlement')), false) then out := out || 'the buyers'' steps read with the apostrophe; '; else bad := bad + 1; out := out || 'THE BUYERS'' STEPS READ WITH THE APOSTROPHE IS WRONG; '; end if;

  -- 19. review round 3: moving into Campaign takes the sale method with it (late and early); a jump leaves nothing planned behind it;
  -- a whole template's own method goes when the template is swapped or cleared; a segment with no steps left comes off the list
  -- late: Campaign was planned to start a month ago and end ten days ago; the proposed deadline sat on that end
  insert into public.properties (address) values ('RB 16 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 30, 'ends_on', today - 10)));
  if coalesce(((select starts_on = today - 30 and timeline_nzday(finish_at) = today - 10 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'late: the run was planned a month ago, its deadline passed; '; else bad := bad + 1; out := out || 'LATE: THE RUN WAS PLANNED A MONTH AGO, ITS DEADLINE PASSED IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on = today and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 5)), false) then out := out || 'late: campaign starts today with no end yet; '; else bad := bad + 1; out := out || 'LATE: CAMPAIGN STARTS TODAY WITH NO END YET IS WRONG; '; end if;
  if coalesce(((select starts_on = today and finish_at is null and finish_basis is null from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'late: the run starts today and the passed deadline is not kept as one to come; '; else bad := bad + 1; out := out || 'LATE: THE RUN STARTS TODAY AND THE PASSED DEADLINE IS NOT KEPT AS ONE TO COME IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce((not exists (select 1 from jsonb_array_elements(j->'methods') m where m->>'finish_at' is not null)), false) then out := out || 'late: the seller sees no passed deadline; '; else bad := bad + 1; out := out || 'LATE: THE SELLER SEES NO PASSED DEADLINE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- late, the end still ahead but a proposed finish already gone by: worked out again from the template
  insert into public.properties (address) values ('RB 17 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 30, 'ends_on', today + 5)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', ((today - 2)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'proposed'));
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on = today and finish_basis = 'proposed' and to_char(finish_at at time zone 'Pacific/Auckland', 'YYYY-MM-DD HH24:MI') = (today + 5)::text || ' 16:00' from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'late: a passed proposed deadline is worked out again from the template; '; else bad := bad + 1; out := out || 'LATE: A PASSED PROPOSED DEADLINE IS WORKED OUT AGAIN FROM THE TEMPLATE IS WRONG; '; end if;
  -- early: Campaign planned to start in 20 days; moved in today, the run starts today and What next works
  insert into public.properties (address) values ('RB 18 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 20, 'ends_on', today + 40)));
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on = today and timeline_nzday(finish_at) = today + 40 and finish_basis = 'proposed' from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'early: the run starts today and keeps the deadline on campaign''s end; '; else bad := bad + 1; out := out || 'EARLY: THE RUN STARTS TODAY AND KEEPS THE DEADLINE ON CAMPAIGN''S END IS WRONG; '; end if;
  begin perform public.agent_timeline_method(t19, '{"action":"next","method":"priced"}'); x := 'allowed'; exception when others then x := sqlerrm; end;
  if coalesce((x = 'allowed'), false) then out := out || 'early: no sale? what next works once the campaign is running; '; else bad := bad + 1; out := out || 'EARLY: NO SALE? WHAT NEXT WORKS ONCE THE CAMPAIGN IS RUNNING IS WRONG; '; end if;
  -- early, a run set to start later than Campaign's planned start still starts today
  insert into public.properties (address) values ('RB 19 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 20, 'ends_on', today + 40)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'priced', 'starts_on', today + 25));
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on from public.timeline_methods where timeline_id = t19 and ended_on is null) = today), false) then out := out || 'early: a run planned to start later starts with the campaign; '; else bad := bad + 1; out := out || 'EARLY: A RUN PLANNED TO START LATER STARTS WITH THE CAMPAIGN IS WRONG; '; end if;
  -- leaving Campaign forward (review round 4): Tim moves to Negotiate when the first offer comes, often before the deadline; Campaign
  -- ends today but the proposed deadline stays where it was, so the seller never sees a second deadline of today
  insert into public.properties (address) values ('RB 20 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today, 'ends_on', today + 20)));
  perform public.agent_timeline_move(t19, 6, null, null);
  if coalesce(((select ends_on from public.timeline_stages where timeline_id = t19 and stage = 5) = today and (select timeline_nzday(finish_at) = today + 20 and finish_basis = 'proposed' and starts_on = today from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'leaving campaign: the proposed deadline is unchanged; '; else bad := bad + 1; out := out || 'LEAVING CAMPAIGN: THE PROPOSED DEADLINE IS UNCHANGED IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce(((select count(*) from jsonb_array_elements(j->'methods') m where m->>'finish_at' is not null) = 1 and not exists (select 1 from jsonb_array_elements(j->'methods') m where timeline_nzday((m->>'finish_at')::timestamptz) = today)), false) then out := out || 'leaving campaign: the seller sees one deadline, not today; '; else bad := bad + 1; out := out || 'LEAVING CAMPAIGN: THE SELLER SEES ONE DEADLINE, NOT TODAY IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- a jump from List to Conditions leaves Campaign behind the same way: a run that had started keeps its finish
  perform public.agent_timeline_move(t19, 7, null, null);
  if coalesce(((select timeline_nzday(finish_at) = today + 20 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'leaving negotiate: the deadline still unchanged; '; else bad := bad + 1; out := out || 'LEAVING NEGOTIATE: THE DEADLINE STILL UNCHANGED IS WRONG; '; end if;
  -- a jump from Warm to Campaign: Appraise and List never started, so they lose their planned dates; one that had started ends today
  insert into public.properties (address) values ('RB 21 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_move(t19, 2, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 3, 'starts_on', today + 5, 'ends_on', today + 19), jsonb_build_object('stage', 4, 'starts_on', today + 19, 'ends_on', today + 40), jsonb_build_object('stage', 5, 'starts_on', today + 40, 'ends_on', today + 60)));
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce((not exists (select 1 from public.timeline_stages where timeline_id = t19 and stage in (3, 4) and (starts_on is not null or ends_on is not null))), false) then out := out || 'a jump: stages never started lose their planned dates; '; else bad := bad + 1; out := out || 'A JUMP: STAGES NEVER STARTED LOSE THEIR PLANNED DATES IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce((not exists (select 1 from jsonb_array_elements(j->'stages') s where (s->>'stage')::int < 5 and (s->>'starts_on' > today::text or s->>'ends_on' > today::text))), false) then out := out || 'a jump: the seller sees nothing planned in the future behind campaign; '; else bad := bad + 1; out := out || 'A JUMP: THE SELLER SEES NOTHING PLANNED IN THE FUTURE BEHIND CAMPAIGN IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('RB 22 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 2, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 3, 'starts_on', today - 5, 'ends_on', today + 9), jsonb_build_object('stage', 4, 'starts_on', today + 9, 'ends_on', today + 30)));
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on = today - 5 and ends_on = today and end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 3)
    and (select starts_on is null and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 4)), false) then out := out || 'a jump: a stage that had started ends today, one that hadn''t loses its dates; '; else bad := bad + 1; out := out || 'A JUMP: A STAGE THAT HAD STARTED ENDS TODAY, ONE THAT HADN''T LOSES ITS DATES IS WRONG; '; end if;
  -- Section, then Residential: one open run, the deadline; Clear all steps takes a template's own run
  insert into public.properties (address) values ('RB 23 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'section');
  if coalesce(((select method || ':' || segment from public.timeline_methods where timeline_id = t19 and ended_on is null) = 'priced:section'), false) then out := out || 'section: its priced sale is the template''s own; '; else bad := bad + 1; out := out || 'SECTION: ITS PRICED SALE IS THE TEMPLATE''S OWN IS WRONG; '; end if;
  perform public.agent_timeline_whole(t19, 'residential');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19 and ended_on is null) = 1 and (select method || ':' || segment from public.timeline_methods where timeline_id = t19 and ended_on is null) = 'deadline:sale_deadline'), false) then out := out || 'section then residential: one open run, the deadline; '; else bad := bad + 1; out := out || 'SECTION THEN RESIDENTIAL: ONE OPEN RUN, THE DEADLINE IS WRONG; '; end if;
  perform public.agent_timeline_whole(t19, 'section');
  if coalesce(((select method || ':' || segment from public.timeline_methods where timeline_id = t19 and ended_on is null) = 'priced:section'), false) then out := out || 'residential then section: the priced sale; '; else bad := bad + 1; out := out || 'RESIDENTIAL THEN SECTION: THE PRICED SALE IS WRONG; '; end if;
  perform public.agent_timeline_clear_steps(t19);
  if coalesce((not exists (select 1 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'clear all steps takes the template''s own run; '; else bad := bad + 1; out := out || 'CLEAR ALL STEPS TAKES THE TEMPLATE''S OWN RUN IS WRONG; '; end if;
  -- a priced sale Tim set himself stays through a swap
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  perform public.agent_timeline_whole(t19, 'section');
  perform public.agent_timeline_whole(t19, 'residential');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19 and ended_on is null) = 1 and (select method || ':' || coalesce(segment, '-') from public.timeline_methods where timeline_id = t19 and ended_on is null) = 'priced:-'), false) then out := out || 'a priced sale tim set himself stays through a swap; '; else bad := bad + 1; out := out || 'A PRICED SALE TIM SET HIMSELF STAYS THROUGH A SWAP IS WRONG; '; end if;
  -- the signed schedule replaces a segment's Campaign steps: a segment with none left comes off the list, and can be added again
  insert into public.properties (address) values ('RB 24 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (p19, 'RB 24 Rbtimeline Street, Rbvale', 'countersigned', now(),
    '{"method":"Deadline sale","schedule":{"phases":[{"title":"Pre-listing period","start":"2027-01-11","items":[]},{"title":"Pre-marketing period","start":"2027-01-12","items":[]},{"title":"Marketing period","start":"2027-01-20","items":[]},{"title":"Offer phase","start":"2027-02-09","items":[]}],"events":[{"date":"2027-02-09","time":"4:00pm","title":"Deadline closes"}]}}');
  k19 := public.agent_timeline_template_save(null, '{"kind":"segment","name":"Rb campaign only","steps":[{"stage":5,"title":"Rb campaign step","day":1}]}')->>'key';
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_segment(t19, k19, true);
  perform public.agent_timeline_from_schedule(t19);
  if coalesce(((select not (k19 = any (segments)) and 'sale_deadline' = any (segments) and 'signed_schedule' = any (segments) from public.property_timelines where id = t19)), false) then out := out || 'the schedule: a segment with no steps left comes off, one with steps left stays; '; else bad := bad + 1; out := out || 'THE SCHEDULE: A SEGMENT WITH NO STEPS LEFT COMES OFF, ONE WITH STEPS LEFT STAYS IS WRONG; '; end if;
  if coalesce(((public.agent_timeline_segment(t19, k19, true)->>'steps')::int = 1), false) then out := out || 'and it can be added again; '; else bad := bad + 1; out := out || 'AND IT CAN BE ADDED AGAIN IS WRONG; '; end if;

  -- 20. review round 4: a paused run brought forward; a template run that has really run is ended, not deleted; a jump over Campaign
  -- leaves no untouched run with no start; a template can't take the signed schedule's key
  -- a paused run: the first run ended three days ago, the next one waits for a pause ten days ahead; Tim moves the home into Campaign
  insert into public.properties (address) values ('RB 25 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today + 20)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'starts_on', today - 20, 'finish_at', ((today - 3)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'specified'));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'next', 'method', 'priced', 'pause_until', today + 10));
  if coalesce(((select starts_on = today + 10 and pause_until = today + 10 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'paused: the next run waits ten days; '; else bad := bad + 1; out := out || 'PAUSED: THE NEXT RUN WAITS TEN DAYS IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on = today and pause_until = today from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'paused: moved into campaign, the run starts today and the pause ends today; '; else bad := bad + 1; out := out || 'PAUSED: MOVED INTO CAMPAIGN, THE RUN STARTS TODAY AND THE PAUSE ENDS TODAY IS WRONG; '; end if;
  if coalesce(((select ended_on = today - 3 and ended_how = 'no_sale' from public.timeline_methods where timeline_id = t19 and ended_on is not null)), false) then out := out || 'paused: the first run stays as it ran; '; else bad := bad + 1; out := out || 'PAUSED: THE FIRST RUN STAYS AS IT RAN IS WRONG; '; end if;
  -- swapping the template at Campaign: the deadline run that started ten days ago is ended today, changed, its proposed finish to come
  -- gone; the section's priced sale starts tomorrow; Clear all steps then deletes that priced sale, which hasn't started
  insert into public.properties (address) values ('RB 26 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  if coalesce(((select starts_on = today - 10 and timeline_nzday(finish_at) = today + 10 and segment = 'sale_deadline' from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'ran: the deadline run started ten days ago; '; else bad := bad + 1; out := out || 'RAN: THE DEADLINE RUN STARTED TEN DAYS AGO IS WRONG; '; end if;
  perform public.agent_timeline_whole(t19, 'section');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 2
    and (select method = 'deadline' and starts_on = today - 10 and ended_on = today and ended_how = 'changed' and finish_at is null and segment is null from public.timeline_methods where timeline_id = t19 and ended_on is not null)
    and (select method = 'priced' and starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'ran: a swap ends the run today as changed, and the next starts tomorrow; '; else bad := bad + 1; out := out || 'RAN: A SWAP ENDS THE RUN TODAY AS CHANGED, AND THE NEXT STARTS TOMORROW IS WRONG; '; end if;
  perform public.agent_timeline_clear_steps(t19);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and exists (select 1 from public.timeline_methods where timeline_id = t19 and method = 'deadline' and ended_on = today)), false) then out := out || 'ran: clear all steps deletes the run not started, keeps the one that ran; '; else bad := bad + 1; out := out || 'RAN: CLEAR ALL STEPS DELETES THE RUN NOT STARTED, KEEPS THE ONE THAT RAN IS WRONG; '; end if;
  -- Clear all steps and taking a segment off at Campaign: a run that has really run is ended today; one with a deadline Tim agreed stays
  insert into public.properties (address) values ('RB 27 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_clear_steps(t19);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19)), false) then out := out || 'ran: clear all steps ends it today; '; else bad := bad + 1; out := out || 'RAN: CLEAR ALL STEPS ENDS IT TODAY IS WRONG; '; end if;
  insert into public.properties (address) values ('RB 28 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_segment(t19, 'sale_deadline', false);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19)), false) then out := out || 'ran: taking its segment off ends it today; '; else bad := bad + 1; out := out || 'RAN: TAKING ITS SEGMENT OFF ENDS IT TODAY IS WRONG; '; end if;
  insert into public.properties (address) values ('RB 29 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', ((today + 10)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'agreed'));
  perform public.agent_timeline_clear_steps(t19);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select ended_on is null and finish_basis = 'agreed' from public.timeline_methods where timeline_id = t19)), false) then out := out || 'ran: an agreed deadline stays running; '; else bad := bad + 1; out := out || 'RAN: AN AGREED DEADLINE STAYS RUNNING IS WRONG; '; end if;
  -- starting from the signed schedule at Campaign: the template's run that ran is ended today; the schedule's agreed deadline starts after
  -- it; starting from the schedule again updates the schedule's own run in place
  insert into public.properties (address) values ('RB 34 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (p19, 'RB 34 Rbtimeline Street, Rbvale', 'countersigned', now(),
    '{"method":"Deadline sale","schedule":{"phases":[{"title":"Pre-listing period","start":"2027-01-11","items":[]},{"title":"Pre-marketing period","start":"2027-01-12","items":[]},{"title":"Marketing period","start":"2027-01-20","items":[]},{"title":"Offer phase","start":"2027-02-09","items":[]}],"events":[{"date":"2027-02-09","time":"4:00pm","title":"Deadline closes"}]}}');
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_from_schedule(t19);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 2
    and exists (select 1 from public.timeline_methods where timeline_id = t19 and ended_on = today and ended_how = 'changed' and starts_on = today - 10)
    and (select finish_basis = 'agreed' and segment = 'signed_schedule' and starts_on = greatest('2027-01-20'::date, today + 1) from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'ran: the signed schedule ends the template''s run today and its own starts after; '; else bad := bad + 1; out := out || 'RAN: THE SIGNED SCHEDULE ENDS THE TEMPLATE''S RUN TODAY AND ITS OWN STARTS AFTER IS WRONG; '; end if;
  perform public.agent_timeline_from_schedule(t19);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 2 and (select finish_basis = 'agreed' from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'ran: the schedule again updates its own run in place; '; else bad := bad + 1; out := out || 'RAN: THE SCHEDULE AGAIN UPDATES ITS OWN RUN IN PLACE IS WRONG; '; end if;
  -- before Campaign, a swap still deletes the template's run (it hasn't run)
  insert into public.properties (address) values ('RB 30 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_whole(t19, 'section');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select method = 'priced' and ended_on is null from public.timeline_methods where timeline_id = t19)), false) then out := out || 'not at campaign yet: a swap deletes the run; '; else bad := bad + 1; out := out || 'NOT AT CAMPAIGN YET: A SWAP DELETES THE RUN IS WRONG; '; end if;
  -- a jump from Capture to Conditions: the residential run never started, so it comes off and the seller sees no method
  insert into public.properties (address) values ('RB 31 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_whole(t19, 'residential');
  if coalesce(((select starts_on is null and finish_at is null from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'jump: an undated run before the jump; '; else bad := bad + 1; out := out || 'JUMP: AN UNDATED RUN BEFORE THE JUMP IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 7, null, null);
  if coalesce((not exists (select 1 from public.timeline_methods where timeline_id = t19)), false) then out := out || 'jump over campaign: the untouched run with no start comes off; '; else bad := bad + 1; out := out || 'JUMP OVER CAMPAIGN: THE UNTOUCHED RUN WITH NO START COMES OFF IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce((jsonb_array_length(coalesce(j->'methods', '[]'::jsonb)) = 0), false) then out := out || 'jump over campaign: the seller sees no method running; '; else bad := bad + 1; out := out || 'JUMP OVER CAMPAIGN: THE SELLER SEES NO METHOD RUNNING IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- a jump over a Campaign planned ahead: the run loses its start with Campaign's dates, and comes off too; one Tim set himself stays
  insert into public.properties (address) values ('RB 32 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 20, 'ends_on', today + 40)));
  perform public.agent_timeline_move(t19, 6, null, null);
  if coalesce((not exists (select 1 from public.timeline_methods where timeline_id = t19)), false) then out := out || 'jump over a planned campaign: its run comes off; '; else bad := bad + 1; out := out || 'JUMP OVER A PLANNED CAMPAIGN: ITS RUN COMES OFF IS WRONG; '; end if;
  insert into public.properties (address) values ('RB 33 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  perform public.agent_timeline_move(t19, 7, null, null);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19 and ended_on is null) = 1), false) then out := out || 'jump over campaign: a run tim set himself stays; '; else bad := bad + 1; out := out || 'JUMP OVER CAMPAIGN: A RUN TIM SET HIMSELF STAYS IS WRONG; '; end if;
  -- a template named "Signed schedule" takes another key
  k19 := public.agent_timeline_template_save(null, '{"kind":"segment","name":"Signed schedule","steps":[{"stage":5,"title":"Rb step","day":1}]}')->>'key';
  if coalesce((k19 is not null and k19 <> 'signed_schedule'), false) then out := out || 'a template named signed schedule takes another key; '; else bad := bad + 1; out := out || 'A TEMPLATE NAMED SIGNED SCHEDULE TAKES ANOTHER KEY IS WRONG; '; end if;

  -- 21. review round 5: a sale method that really ran stays on the line exactly as it ran (Tim's rule 8), and no two runs overlap
  -- withdrawn at Campaign, back to Warm: the deadline run that started ten days ago ends that day, changed, untied, its proposed finish
  -- to come gone; another template then starts its own run after it, and Clear all steps keeps the one that ran
  insert into public.properties (address) values ('RB 35 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_move(t19, 2, 'Rb withdrawn for now', null);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and (select method = 'deadline' and starts_on = today - 10 and ended_on = today and ended_how = 'changed' and segment is null and finish_at is null from public.timeline_methods where timeline_id = t19)), false) then out := out || 'back to warm: the run that ran ends on the day of the move; '; else bad := bad + 1; out := out || 'BACK TO WARM: THE RUN THAT RAN ENDS ON THE DAY OF THE MOVE IS WRONG; '; end if;
  perform public.agent_timeline_whole(t19, 'larger');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 2
    and exists (select 1 from public.timeline_methods where timeline_id = t19 and method = 'deadline' and starts_on = today - 10 and ended_on = today)
    and (select method = 'auction' and starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'back at warm: another template keeps the run that ran, and its own starts after it; '; else bad := bad + 1; out := out || 'BACK AT WARM: ANOTHER TEMPLATE KEEPS THE RUN THAT RAN, AND ITS OWN STARTS AFTER IT IS WRONG; '; end if;
  perform public.agent_timeline_clear_steps(t19);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and exists (select 1 from public.timeline_methods where timeline_id = t19 and method = 'deadline' and starts_on = today - 10 and ended_on = today)), false) then out := out || 'back at warm: clear all steps keeps the run that ran; '; else bad := bad + 1; out := out || 'BACK AT WARM: CLEAR ALL STEPS KEEPS THE RUN THAT RAN IS WRONG; '; end if;
  -- with Campaign undated, the next template's run waits for a date
  insert into public.properties (address) values ('RB 36 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_move(t19, 2, 'Rb withdrawn for now', null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', null, 'ends_on', null)));
  perform public.agent_timeline_whole(t19, 'larger');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 2 and (select starts_on is null from public.timeline_methods where timeline_id = t19 and ended_on is null)
    and (select ended_on = today from public.timeline_methods where timeline_id = t19 and ended_on is not null)), false) then out := out || 'back at warm, campaign undated: the new run has no start yet; '; else bad := bad + 1; out := out || 'BACK AT WARM, CAMPAIGN UNDATED: THE NEW RUN HAS NO START YET IS WRONG; '; end if;
  -- judged from the run, not the stage: the signed schedule's priced run started five days ago (Campaign's start confirmed), the home
  -- still at Listing; Clear all steps ends it as it ran instead of deleting it
  insert into public.properties (address) values ('RB 37 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.agreements (property_id, address, status, countersigned_at, config) values (p19, 'RB 37 Rbtimeline Street, Rbvale', 'countersigned', now(),
    jsonb_build_object('method', 'Priced', 'schedule', jsonb_build_object('phases', jsonb_build_array(
      jsonb_build_object('title', 'Pre-listing period', 'start', today - 12, 'items', '[]'::jsonb), jsonb_build_object('title', 'Pre-marketing period', 'start', today - 10, 'items', '[]'::jsonb),
      jsonb_build_object('title', 'Marketing period', 'start', today - 5, 'items', '[]'::jsonb), jsonb_build_object('title', 'Offer phase', 'start', today + 20, 'items', '[]'::jsonb)), 'events', '[]'::jsonb)));
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_from_schedule(t19);
  if coalesce(((select method = 'priced' and starts_on = today - 5 and segment = 'signed_schedule' from public.timeline_methods where timeline_id = t19 and ended_on is null)
    and (select stage from public.property_timelines where id = t19) = 4), false) then out := out || 'from the run: a priced run from the schedule started five days ago, the home at listing; '; else bad := bad + 1; out := out || 'FROM THE RUN: A PRICED RUN FROM THE SCHEDULE STARTED FIVE DAYS AGO, THE HOME AT LISTING IS WRONG; '; end if;
  perform public.agent_timeline_clear_steps(t19);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select starts_on = today - 5 and ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19)), false) then out := out || 'from the run: clear all steps ends it as it ran; '; else bad := bad + 1; out := out || 'FROM THE RUN: CLEAR ALL STEPS ENDS IT AS IT RAN IS WRONG; '; end if;
  -- Clear all steps at Campaign, then Priced: the new run starts after the ended one; a run with no start takes Campaign's start only
  -- after the ended one
  insert into public.properties (address) values ('RB 38 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_clear_steps(t19);
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 2 and (select starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'clear then priced: the new run starts the day after the old one ended; '; else bad := bad + 1; out := out || 'CLEAR THEN PRICED: THE NEW RUN STARTS THE DAY AFTER THE OLD ONE ENDED IS WRONG; '; end if;
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced","starts_on":null}');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 12, 'ends_on', today + 10)));
  if coalesce(((select starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'a dragged campaign start gives a run with no start a day after the old one ended; '; else bad := bad + 1; out := out || 'A DRAGGED CAMPAIGN START GIVES A RUN WITH NO START A DAY AFTER THE OLD ONE ENDED IS WRONG; '; end if;
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'priced', 'starts_on', today - 3));
  if coalesce(((select starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'a start chosen before the old run ended is moved after it; '; else bad := bad + 1; out := out || 'A START CHOSEN BEFORE THE OLD RUN ENDED IS MOVED AFTER IT IS WRONG; '; end if;
  -- a swap at Negotiate: the deadline ran to its finish five days ago and ends then; the new run starts today, not before, and the
  -- template's finish day already gone is not proposed
  insert into public.properties (address) values ('RB 39 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 6, null, null);
  if coalesce(((select timeline_nzday(finish_at) = today - 5 and starts_on = today - 20 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'negotiate: the deadline closed five days ago; '; else bad := bad + 1; out := out || 'NEGOTIATE: THE DEADLINE CLOSED FIVE DAYS AGO IS WRONG; '; end if;
  perform public.agent_timeline_whole(t19, 'larger');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 2
    and (select ended_on = today - 5 and ended_how = 'changed' and timeline_nzday(finish_at) = today - 5 from public.timeline_methods where timeline_id = t19 and ended_on is not null)
    and (select method = 'auction' and starts_on = today and finish_at is null from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'a swap at negotiate: the new run starts today with no finish already gone; '; else bad := bad + 1; out := out || 'A SWAP AT NEGOTIATE: THE NEW RUN STARTS TODAY WITH NO FINISH ALREADY GONE IS WRONG; '; end if;
  -- the same swap on a campaign that ends today by the move: neither template's day is today's, whatever the hour; and no finish lands
  -- today when Tim clears Campaign's end at Negotiate and sets it again, while a deadline that closed on an earlier day comes back
  if coalesce(((select ends_on = today from public.timeline_stages where timeline_id = t19 and stage = 5)), false) then out := out || 'a swap at negotiate: campaign ended today, the day of the move; '; else bad := bad + 1; out := out || 'A SWAP AT NEGOTIATE: CAMPAIGN ENDED TODAY, THE DAY OF THE MOVE IS WRONG; '; end if;
  perform public.agent_timeline_dates(t19, '[{"stage":5,"ends_on":null}]');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today)));
  if coalesce(((select method = 'auction' and finish_at is null and finish_basis is null from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'at negotiate: campaign''s end set to today proposes no auction today; '; else bad := bad + 1; out := out || 'AT NEGOTIATE: CAMPAIGN''S END SET TO TODAY PROPOSES NO AUCTION TODAY IS WRONG; '; end if;
  perform public.agent_timeline_dates(t19, '[{"stage":5,"ends_on":null}]');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today + 9)));
  if coalesce(((select timeline_nzday(finish_at) = today + 9 and finish_basis = 'proposed' from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'at negotiate: a campaign end still ahead proposes its finish as before; '; else bad := bad + 1; out := out || 'AT NEGOTIATE: A CAMPAIGN END STILL AHEAD PROPOSES ITS FINISH AS BEFORE IS WRONG; '; end if;
  insert into public.properties (address) values ('RB 56 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 6, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today - 5)));
  perform public.agent_timeline_dates(t19, '[{"stage":5,"ends_on":null}]');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today - 5)));
  if coalesce(((select timeline_nzday(finish_at) = today - 5 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'at negotiate: a cleared campaign end put back brings back the deadline that closed five days ago; '; else bad := bad + 1; out := out || 'AT NEGOTIATE: A CLEARED CAMPAIGN END PUT BACK BRINGS BACK THE DEADLINE THAT CLOSED FIVE DAYS AGO IS WRONG; '; end if;
  -- a jump from List over a Campaign that had started ends it today, as an ordinary move to Negotiate does: its finish, proposed or
  -- specified, and its steps stay where they were; none is moved to today, nor a finish worked out when it had no end
  for n in 1 .. 3 loop
    insert into public.properties (address) values ('RB ' || (56 + n) || ' Rbtimeline Street, Rbvale') returning id into p19;
    select id into t19 from public.property_timelines where property_id = p19;
    perform public.agent_timeline_move(t19, 4, null, null);
    perform public.agent_timeline_whole(t19, 'residential');
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 3, 'ends_on', case when n = 2 then null else today + 10 end)));
    if n = 3 then perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', ((today + 10)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'specified')); end if;
    select md5(string_agg(q.id::text || ':' || coalesce(q.on_date::text, ''), '|' order by q.id)) into x from public.timeline_steps q where q.timeline_id = t19 and q.stage = 5;
    perform public.agent_timeline_move(t19, 6, null, null);
    if coalesce((x = (select md5(string_agg(q.id::text || ':' || coalesce(q.on_date::text, ''), '|' order by q.id)) from public.timeline_steps q where q.timeline_id = t19 and q.stage = 5)
      and (select on_date is not distinct from case when n = 2 then null else today + 10 end from public.timeline_steps where timeline_id = t19 and title = 'Deadline closes')), false) then out := out || 'a jump over a started campaign: its steps keep their dates; '; else bad := bad + 1; out := out || 'A JUMP OVER A STARTED CAMPAIGN: ITS STEPS KEEP THEIR DATES IS WRONG; '; end if;
    select count(*) into n2 from public.timeline_stages where timeline_id = t19 and stage = 5 and ends_on = today;
    if n = 3 then
      if coalesce((n2 = 1 and (select timeline_nzday(finish_at) = today + 10 and finish_basis = 'specified' from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'a jump over a started campaign: a specified finish stays; '; else bad := bad + 1; out := out || 'A JUMP OVER A STARTED CAMPAIGN: A SPECIFIED FINISH STAYS IS WRONG; '; end if;
    elsif n = 2 then
      if coalesce((n2 = 1 and (select method = 'deadline' and finish_at is null from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'a jump over a started campaign with no end: no finish is proposed for today; '; else bad := bad + 1; out := out || 'A JUMP OVER A STARTED CAMPAIGN WITH NO END: NO FINISH IS PROPOSED FOR TODAY IS WRONG; '; end if;
    else
      if coalesce((n2 = 1 and (select method = 'deadline' and timeline_nzday(finish_at) = today + 10 and finish_basis = 'proposed' from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'a jump over a started campaign: its proposed finish stays where it was; '; else bad := bad + 1; out := out || 'A JUMP OVER A STARTED CAMPAIGN: ITS PROPOSED FINISH STAYS WHERE IT WAS IS WRONG; '; end if;
    end if;
  end loop;
  -- a home still in Campaign, ending today: the swapped template's finish is proposed while that time is still to come, as before
  insert into public.properties (address) values ('RB 60 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today)));
  perform public.agent_timeline_segment(t19, 'sale_deadline', true);
  ok := ((today::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland') > now();
  if coalesce(((select (finish_at is not null) = ok from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'in campaign: a deadline today is proposed only while 4pm is still to come; '; else bad := bad + 1; out := out || 'IN CAMPAIGN: A DEADLINE TODAY IS PROPOSED ONLY WHILE 4PM IS STILL TO COME IS WRONG; '; end if;
  -- a swap at Negotiate, each way: the new template's Campaign steps that would land today (the end the move set) or earlier have no date,
  -- for Tim or the seller; what was ticked before keeps its day; a changed Campaign date never puts a day gone by back on them
  foreach x in array array['residential', 'larger'] loop
    k19 := case x when 'residential' then 'larger' else 'residential' end;
    addr := case x when 'residential' then 'Auction day' else 'Deadline closes' end;
    insert into public.properties (address) values ('RB ' || case x when 'residential' then '61' else '62' end || ' Rbtimeline Street, Rbvale') returning id into p19;
    select id into t19 from public.property_timelines where property_id = p19;
    insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
    perform public.agent_timeline_whole(t19, x);
    perform public.agent_timeline_move(t19, 5, null, null);
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today + 10)));
    select id into s1 from public.timeline_steps where timeline_id = t19 and title = 'Goes live online';
    perform public.agent_timeline_step(t19, jsonb_build_object('action', 'tick', 'id', s1, 'done', true));
    perform public.agent_timeline_step(t19, jsonb_build_object('action', 'add', 'stage', 5, 'title', 'Rb own step', 'on_date', today - 4, 'at_time', '9am'));
    perform public.agent_timeline_move(t19, 6, null, null);
    select count(*) into n from public.timeline_steps where timeline_id = t19 and stage = 5 and on_date is not null;
    if coalesce((n = (select count(*) from public.timeline_steps where timeline_id = t19 and stage = 5) and n > 8), false) then out := out || 'at negotiate: the steps on the home before the move keep their dates; '; else bad := bad + 1; out := out || 'AT NEGOTIATE: THE STEPS ON THE HOME BEFORE THE MOVE KEEP THEIR DATES IS WRONG; '; end if;
    perform public.agent_timeline_whole(t19, k19);
    if coalesce(((select count(*) >= 9 and bool_and(on_date is null) and bool_and(after_campaign) from public.timeline_steps where timeline_id = t19 and stage = 5 and done_at is null and segment is not null)), false) then out := out || 'a swap at negotiate: the new campaign steps are on tim''s list with no date; '; else bad := bad + 1; out := out || 'A SWAP AT NEGOTIATE: THE NEW CAMPAIGN STEPS ARE ON TIM''S LIST WITH NO DATE IS WRONG; '; end if;
    if coalesce(((select count(*) = 1 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = addr and at_time <> '' and on_date is null)), false) then out := out || 'a swap at negotiate: the last day of the campaign has no date; '; else bad := bad + 1; out := out || 'A SWAP AT NEGOTIATE: THE LAST DAY OF THE CAMPAIGN HAS NO DATE IS WRONG; '; end if;
    if coalesce(((select on_date = today - 20 and not after_campaign from public.timeline_steps where id = s1) and (select on_date = today - 4 from public.timeline_steps where timeline_id = t19 and title = 'Rb own step')), false) then out := out || 'a swap at negotiate: the ticked step and tim''s own keep their dates; '; else bad := bad + 1; out := out || 'A SWAP AT NEGOTIATE: THE TICKED STEP AND TIM''S OWN KEEP THEIR DATES IS WRONG; '; end if;
    perform set_config('request.jwt.claims', eight_c, true);
    j := public.vendor_timeline_read(p19);
    perform set_config('request.jwt.claims', agent, true);
    if coalesce(((select count(*) >= 11 and count(*) filter (where y->>'title' = addr) = 1 and count(*) filter (where y->>'on_date' is not null) = 2 and count(*) filter (where y->>'at_time' <> '') = 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where (s->>'stage')::int = 5)), false) then out := out || 'a swap at negotiate: the seller reads no date and no time on the new steps; '; else bad := bad + 1; out := out || 'A SWAP AT NEGOTIATE: THE SELLER READS NO DATE AND NO TIME ON THE NEW STEPS IS WRONG; '; end if;
    -- Campaign saved again as it is, its start moved, its end cleared and set to today or five days ago: still no day gone by
    foreach n2 in array array[0, 1, 2, 3] loop
      perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - case n2 when 0 then 20 else 19 end, 'ends_on', case n2 when 2 then null when 3 then today - 5 else today end)));
      if coalesce(((select count(*) >= 9 and bool_and(on_date is null) from public.timeline_steps where timeline_id = t19 and stage = 5 and done_at is null and segment is not null)), false) then out := out || 'at negotiate: a changed campaign date puts no day gone by on the steps added after it stopped; '; else bad := bad + 1; out := out || 'AT NEGOTIATE: A CHANGED CAMPAIGN DATE PUTS NO DAY GONE BY ON THE STEPS ADDED AFTER IT STOPPED IS WRONG; '; end if;
    end loop;
    perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('ends_on', today + 9));
    if coalesce(((select on_date = today + 9 from public.timeline_steps where timeline_id = t19 and title = addr) and (select on_date is null from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home')), false) then out := out || 'at negotiate: campaign''s end set ahead dates the steps still to come only; '; else bad := bad + 1; out := out || 'AT NEGOTIATE: CAMPAIGN''S END SET AHEAD DATES THE STEPS STILL TO COME ONLY IS WRONG; '; end if;
    perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('ends_on', today));
    if coalesce(((select on_date is null from public.timeline_steps where timeline_id = t19 and title = addr)), false) then out := out || 'at negotiate: campaign''s end back to today takes the day off again; '; else bad := bad + 1; out := out || 'AT NEGOTIATE: CAMPAIGN''S END BACK TO TODAY TAKES THE DAY OFF AGAIN IS WRONG; '; end if;
    -- moved on to Conditions and Campaign saved again: the same
    perform public.agent_timeline_move(t19, 7, null, null);
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today)));
    if coalesce(((select bool_and(on_date is null) from public.timeline_steps where timeline_id = t19 and stage = 5 and done_at is null and segment is not null)), false) then out := out || 'at conditions: the steps added after the campaign stopped still have no date; '; else bad := bad + 1; out := out || 'AT CONDITIONS: THE STEPS ADDED AFTER THE CAMPAIGN STOPPED STILL HAVE NO DATE IS WRONG; '; end if;
    -- back to Campaign: ordinary steps again, dated from its start now and from its end once Tim sets one; then they really happened, so the
    -- next move to Negotiate, and a changed Campaign date there, leaves them dated
    perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
    if coalesce(((select on_date = today - 17 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home') and (select on_date is null from public.timeline_steps where timeline_id = t19 and title = addr)
      and not exists (select 1 from public.timeline_steps where timeline_id = t19 and after_campaign)), false) then out := out || 'back to campaign: the steps counted from its start have their days, those from its end wait for one; '; else bad := bad + 1; out := out || 'BACK TO CAMPAIGN: THE STEPS COUNTED FROM ITS START HAVE THEIR DAYS, THOSE FROM ITS END WAIT FOR ONE IS WRONG; '; end if;
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 2, 'ends_on', today + 12)));
    perform set_config('request.jwt.claims', eight_c, true);
    j := public.vendor_timeline_read(p19);
    perform set_config('request.jwt.claims', agent, true);
    if coalesce(((select count(*) = 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where y->>'title' = addr and y->>'on_date' = (today + 12)::text and y->>'at_time' in ('11am', '4pm'))
      and (select on_date = today + 1 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home')), false) then out := out || 'back in campaign and dated again: every step takes its day, and the seller reads the date and time; '; else bad := bad + 1; out := out || 'BACK IN CAMPAIGN AND DATED AGAIN: EVERY STEP TAKES ITS DAY, AND THE SELLER READS THE DATE AND TIME IS WRONG; '; end if;
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
    perform public.agent_timeline_move(t19, 6, null, null);
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today - 6)));
    if coalesce(((select on_date = today - 6 from public.timeline_steps where timeline_id = t19 and title = addr)), false) then out := out || 'at negotiate again: steps that were on the home in campaign follow its dates as before; '; else bad := bad + 1; out := out || 'AT NEGOTIATE AGAIN: STEPS THAT WERE ON THE HOME IN CAMPAIGN FOLLOW ITS DATES AS BEFORE IS WRONG; '; end if;
  end loop;
  -- one segment added at Negotiate: its Campaign steps have no date, the ones already there are untouched; with Campaign's end ahead, the
  -- steps still to come keep theirs. Taken back below Campaign, they wait until Campaign is entered again
  insert into public.properties (address) values ('RB 63 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 6, null, null);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.timeline_steps q where q.timeline_id = t19;
  perform public.agent_timeline_segment(t19, 'auction', true);
  if coalesce((x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.timeline_steps q where q.timeline_id = t19 and q.segment is distinct from 'auction')
    and (select count(*) = 10 and bool_and(on_date is null) from public.timeline_steps where timeline_id = t19 and segment = 'auction' and stage = 5)), false) then out := out || 'a segment added at negotiate: its campaign steps have no date, the steps already there are untouched; '; else bad := bad + 1; out := out || 'A SEGMENT ADDED AT NEGOTIATE: ITS CAMPAIGN STEPS HAVE NO DATE, THE STEPS ALREADY THERE ARE UNTOUCHED IS WRONG; '; end if;
  perform public.agent_timeline_segment(t19, 'auction', false);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today + 9)));
  perform public.agent_timeline_segment(t19, 'auction', true);
  if coalesce(((select count(*) = 10 and count(on_date) = 2 and bool_and(on_date is null or on_date = today + 9 or on_date = today + 5) from public.timeline_steps where timeline_id = t19 and segment = 'auction' and stage = 5)), false) then out := out || 'a segment added at negotiate with campaign''s end ahead: the steps after today keep their dates; '; else bad := bad + 1; out := out || 'A SEGMENT ADDED AT NEGOTIATE WITH CAMPAIGN''S END AHEAD: THE STEPS AFTER TODAY KEEP THEIR DATES IS WRONG; '; end if;
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'ends_on', today)));
  perform public.agent_timeline_move(t19, 4, 'Rb off the market for now', null);
  if coalesce(((select bool_and(on_date is null) from public.timeline_steps where timeline_id = t19 and segment = 'auction' and stage = 5)), false) then out := out || 'back below campaign: the steps added after it stopped still have no date; '; else bad := bad + 1; out := out || 'BACK BELOW CAMPAIGN: THE STEPS ADDED AFTER IT STOPPED STILL HAVE NO DATE IS WRONG; '; end if;
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 5, 'ends_on', today + 33)));
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select on_date = today + 33 from public.timeline_steps where timeline_id = t19 and title = 'Auction day') and (select on_date = today + 3 from public.timeline_steps where timeline_id = t19 and segment = 'auction' and title = 'First open home')), false) then out := out || 'into campaign again: they take their days; '; else bad := bad + 1; out := out || 'INTO CAMPAIGN AGAIN: THEY TAKE THEIR DAYS IS WRONG; '; end if;
  -- a home still in Campaign: a swap dates every step as before, days gone by and today too
  insert into public.properties (address) values ('RB 64 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today)));
  perform public.agent_timeline_whole(t19, 'larger');
  if coalesce(((select count(*) = 10 and count(on_date) = 10 and not bool_or(after_campaign) from public.timeline_steps where timeline_id = t19 and segment = 'auction' and stage = 5)
    and (select on_date = today from public.timeline_steps where timeline_id = t19 and title = 'Auction day') and (select on_date = today - 17 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home')), false) then out := out || 'in campaign: a swap dates every step as before; '; else bad := bad + 1; out := out || 'IN CAMPAIGN: A SWAP DATES EVERY STEP AS BEFORE IS WRONG; '; end if;
  -- review round 12: a step's date moves only because the date it counts from really changed. At Negotiate, Campaign ended today by the
  -- move, its steps still where they were: saving a note (the page sends both dates), or its dates again as they are, moves none; a changed
  -- start moves only the steps counted from the start; a changed end those counted from it, and Undo puts back the days they had
  insert into public.properties (address) values ('RB 65 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'larger');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today + 10)));
  perform public.agent_timeline_move(t19, 6, null, null);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.timeline_steps q where q.timeline_id = t19;
  perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('note', 'Rb note', 'starts_on', today - 20, 'ends_on', today, 'start_confirmed', false, 'end_confirmed', true, 'shift_steps', true, 'hidden', false));
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today, 'shift', 0)));
  if coalesce((x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.timeline_steps q where q.timeline_id = t19)
    and (select on_date = today + 10 from public.timeline_steps where timeline_id = t19 and title = 'Auction day')
    and (select note = 'Rb note' and ends_on = today from public.timeline_stages where timeline_id = t19 and stage = 5)), false) then out := out || 'a note saved at negotiate: no step moves; '; else bad := bad + 1; out := out || 'A NOTE SAVED AT NEGOTIATE: NO STEP MOVES IS WRONG; '; end if;
  perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('starts_on', today - 18, 'ends_on', today, 'shift_steps', true));
  if coalesce(((select on_date = today + 10 from public.timeline_steps where timeline_id = t19 and title = 'Auction day') and (select on_date = today + 6 from public.timeline_steps where timeline_id = t19 and title = 'Final open home')
    and (select on_date = today - 15 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home')), false) then out := out || 'campaign''s start changed at negotiate: only the steps counted from the start move; '; else bad := bad + 1; out := out || 'CAMPAIGN''S START CHANGED AT NEGOTIATE: ONLY THE STEPS COUNTED FROM THE START MOVE IS WRONG; '; end if;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)), jsonb_agg(jsonb_build_object('id', q.id, 'on_date', q.on_date)) filter (where q.stage = 5 and q.tpl_day is not null) into x, j from public.timeline_steps q where q.timeline_id = t19;
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 18, 'ends_on', today + 3)));
  if coalesce(((select on_date = today + 3 from public.timeline_steps where timeline_id = t19 and title = 'Auction day') and (select on_date = today - 1 from public.timeline_steps where timeline_id = t19 and title = 'Final open home')
    and (select on_date = today - 15 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home')), false) then out := out || 'campaign''s end changed at negotiate: only the steps counted from the end move; '; else bad := bad + 1; out := out || 'CAMPAIGN''S END CHANGED AT NEGOTIATE: ONLY THE STEPS COUNTED FROM THE END MOVE IS WRONG; '; end if;
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 18, 'ends_on', today, 'shift', 0, 'steps', j)));
  if coalesce((x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.timeline_steps q where q.timeline_id = t19)), false) then out := out || 'the end changed at negotiate, then undo: every step is back on the day it had; '; else bad := bad + 1; out := out || 'THE END CHANGED AT NEGOTIATE, THEN UNDO: EVERY STEP IS BACK ON THE DAY IT HAD IS WRONG; '; end if;
  -- Undo never touches a step ticked, changed or Tim's own since, nor another home's; one added after the campaign gets back the day it had
  select id into s1 from public.timeline_steps where timeline_id = t19 and title = 'Auction day';
  select id into s2 from public.timeline_steps where timeline_id = t19 and title = 'Final open home';
  select id into s3 from public.timeline_steps where timeline_id <> t19 and stage = 5 and done_at is null and tpl_day is not null and not edited order by id limit 1;
  select on_date::text into addr from public.timeline_steps where id = s3;
  perform public.agent_timeline_step(t19, jsonb_build_object('action', 'tick', 'id', s1, 'done', true));
  perform public.agent_timeline_step(t19, jsonb_build_object('action', 'edit', 'id', s2, 'on_date', today + 7));
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'steps', jsonb_build_array(jsonb_build_object('id', s1, 'on_date', today - 9), jsonb_build_object('id', s2, 'on_date', today - 9), jsonb_build_object('id', s3, 'on_date', today - 9), jsonb_build_object('id', 'not an id', 'on_date', null)))));
  if coalesce(((select on_date = today + 10 from public.timeline_steps where id = s1) and (select on_date = today + 7 from public.timeline_steps where id = s2) and addr is not distinct from (select on_date::text from public.timeline_steps where id = s3)), false) then out := out || 'undo leaves ticked and changed steps, and another home''s; '; else bad := bad + 1; out := out || 'UNDO LEAVES TICKED AND CHANGED STEPS, AND ANOTHER HOME''S IS WRONG; '; end if;
  begin perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'steps', 'x'))); bad := bad + 1; out := out || 'UNDO STEPS THAT AREN''T A LIST WAS ALLOWED; '; exception when others then out := out || 'undo steps that aren''t a list: refused; '; end;
  begin perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'steps', jsonb_build_array(jsonb_build_object('id', s1, 'on_date', 'soon'))))); bad := bad + 1; out := out || 'AN UNDO STEP DAY THAT ISN''T A DATE WAS ALLOWED; '; exception when others then out := out || 'an undo step day that isn''t a date: refused; '; end;
  perform public.agent_timeline_segment(t19, 'sale_deadline', true);
  select id into s3 from public.timeline_steps where timeline_id = t19 and title = 'Deadline closes';
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'steps', jsonb_build_array(jsonb_build_object('id', s3, 'on_date', today)))));
  if coalesce(((select on_date = today and after_campaign from public.timeline_steps where id = s3)), false) then out := out || 'undo puts a step added after the campaign stopped back on the day it had, though that day has come; '; else bad := bad + 1; out := out || 'UNDO PUTS A STEP ADDED AFTER THE CAMPAIGN STOPPED BACK ON THE DAY IT HAD, THOUGH THAT DAY HAS COME IS WRONG; '; end if;
  -- the same rule elsewhere. A mis-tap from Campaign to Negotiate, undone (the end goes, the steps stay), then a note at Campaign; back to
  -- List and into Campaign again that day; and a jump over a List that had started: the steps counted from an end stay where they were
  insert into public.properties (address) values ('RB 66 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'larger');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today, 'ends_on', today + 28)));
  perform public.agent_timeline_move(t19, 6, null, null);
  perform public.agent_timeline_move(t19, 5, 'Rb tapped the wrong stage', null);
  perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('note', 'Rb note', 'starts_on', today, 'ends_on', null));
  if coalesce(((select on_date = today + 28 from public.timeline_steps where timeline_id = t19 and title = 'Auction day')), false) then out := out || 'a mis-tap into negotiate undone, then a note: auction day stays; '; else bad := bad + 1; out := out || 'A MIS-TAP INTO NEGOTIATE UNDONE, THEN A NOTE: AUCTION DAY STAYS IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 6, null, null);
  perform public.agent_timeline_move(t19, 4, 'Rb off the market for now', null);
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select ends_on = today from public.timeline_stages where timeline_id = t19 and stage = 5) and (select on_date = today + 28 from public.timeline_steps where timeline_id = t19 and title = 'Auction day')), false) then out := out || 'into campaign again the same day, its end unchanged: auction day stays; '; else bad := bad + 1; out := out || 'INTO CAMPAIGN AGAIN THE SAME DAY, ITS END UNCHANGED: AUCTION DAY STAYS IS WRONG; '; end if;
  insert into public.properties (address) values ('RB 67 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.timeline_steps (timeline_id, stage, title, on_date, segment, tpl_day, tpl_from) values (t19, 4, 'Rb list end step', null, 'sale_deadline', -2, 'end'), (t19, 4, 'Rb list start step', null, 'sale_deadline', 1, null), (t19, 3, 'Rb ghost step', null, 'sale_deadline', 0, 'end');
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 3, 'starts_on', today + 1, 'ends_on', today + 2), jsonb_build_object('stage', 4, 'starts_on', today - 3, 'ends_on', today + 9)));
  if coalesce(((select bool_and(on_date = case title when 'Rb list end step' then today + 7 when 'Rb list start step' then today - 2 else today + 2 end) from public.timeline_steps where timeline_id = t19)), false) then out := out || 'dated: steps count from the end, or from the start when nothing is said; '; else bad := bad + 1; out := out || 'DATED: STEPS COUNT FROM THE END, OR FROM THE START WHEN NOTHING IS SAID IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select bool_and(on_date is not distinct from case title when 'Rb list end step' then today + 7 when 'Rb list start step' then today - 2 end) from public.timeline_steps where timeline_id = t19)), false) then out := out || 'a jump: the steps of a stage that had started stay, those of one that never did lose their day; '; else bad := bad + 1; out := out || 'A JUMP: THE STEPS OF A STAGE THAT HAD STARTED STAY, THOSE OF ONE THAT NEVER DID LOSE THEIR DAY IS WRONG; '; end if;
  -- a step put in at Negotiate, home back to List and into Campaign the same day: neither date changes, but the step takes its day at last
  insert into public.properties (address) values ('RB 68 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_move(t19, 6, null, null);
  perform public.agent_timeline_segment(t19, 'auction', true);
  perform public.agent_timeline_move(t19, 4, 'Rb off the market for now', null);
  perform public.agent_timeline_stage_set(t19, 5, jsonb_build_object('note', 'Rb note', 'starts_on', today, 'ends_on', today));
  if coalesce(((select on_date is null from public.timeline_steps where timeline_id = t19 and title = 'Goes live online') and (select on_date is null from public.timeline_steps where timeline_id = t19 and title = 'Auction day')), false) then out := out || 'back at list, a note on campaign dates no step; '; else bad := bad + 1; out := out || 'BACK AT LIST, A NOTE ON CAMPAIGN DATES NO STEP IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select on_date = today + 3 from public.timeline_steps where timeline_id = t19 and stage = 5 and title = 'First open home') and (select on_date = today from public.timeline_steps where timeline_id = t19 and title = 'Auction day')), false) then out := out || 'into campaign again the same day: the steps with no date take their days; '; else bad := bad + 1; out := out || 'INTO CAMPAIGN AGAIN THE SAME DAY: THE STEPS WITH NO DATE TAKE THEIR DAYS IS WRONG; '; end if;
  -- at Conditions (sold on it): Clear all steps, and taking the segment off, only untie the run; it stays as it ran
  insert into public.properties (address) values ('RB 40 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_clear_steps(t19);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and (select method = 'deadline' and ended_on is null and ended_how is null and segment is null and starts_on = today - 20 and timeline_nzday(finish_at) = today - 5 from public.timeline_methods where timeline_id = t19)), false) then out := out || 'at conditions: clear all steps leaves the run as it ran; '; else bad := bad + 1; out := out || 'AT CONDITIONS: CLEAR ALL STEPS LEAVES THE RUN AS IT RAN IS WRONG; '; end if;
  insert into public.properties (address) values ('RB 41 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 20, 'ends_on', today - 5)));
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_segment(t19, 'sale_deadline', false);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and (select ended_on is null and segment is null and timeline_nzday(finish_at) = today - 5 from public.timeline_methods where timeline_id = t19)), false) then out := out || 'at settlement: taking the segment off leaves the run as it ran; '; else bad := bad + 1; out := out || 'AT SETTLEMENT: TAKING THE SEGMENT OFF LEAVES THE RUN AS IT RAN IS WRONG; '; end if;
  -- 22. review round 6: a mis-tap into Campaign, undone the same day, leaves no ended run: the run that started today keeps today as its
  -- start (Campaign's start is today too), tied to its template, with its proposed finish; the next day a template swap takes it off as
  -- one that never ran
  insert into public.properties (address) values ('RB 42 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 5, 'ends_on', today + 25)));
  if coalesce(((select starts_on = today + 5 and finish_basis = 'proposed' and finish_at is not null from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'same-day undo: at listing the deadline is planned with a proposed finish; '; else bad := bad + 1; out := out || 'SAME-DAY UNDO: AT LISTING THE DEADLINE IS PLANNED WITH A PROPOSED FINISH IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on = today from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'same-day undo: the mis-tap into campaign starts the run today; '; else bad := bad + 1; out := out || 'SAME-DAY UNDO: THE MIS-TAP INTO CAMPAIGN STARTS THE RUN TODAY IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 4, 'Rb tapped the wrong stage', null);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and not exists (select 1 from public.timeline_methods where timeline_id = t19 and (ended_on is not null or ended_how is not null))
    and (select method = 'deadline' and segment is not null and starts_on = today and starts_on = (select starts_on from public.timeline_stages where timeline_id = t19 and stage = 5)
      and finish_basis = 'proposed' and timeline_nzday(finish_at) = today + 25 from public.timeline_methods where timeline_id = t19)), false) then out := out || 'same-day undo: the run keeps today as its start, tied to its template, with its proposed finish, and no ended run; '; else bad := bad + 1; out := out || 'SAME-DAY UNDO: THE RUN KEEPS TODAY AS ITS START, TIED TO ITS TEMPLATE, WITH ITS PROPOSED FINISH, AND NO ENDED RUN IS WRONG; '; end if;
  -- the next day (the stored dates a day back): the run never ran, so another template takes it off rather than ending it
  update public.timeline_stages set starts_on = starts_on - 1 where timeline_id = t19 and stage = 5;
  update public.timeline_methods set starts_on = starts_on - 1 where timeline_id = t19;
  perform public.agent_timeline_whole(t19, 'larger');
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and not exists (select 1 from public.timeline_methods where timeline_id = t19 and ended_on is not null)
    and (select method = 'auction' from public.timeline_methods where timeline_id = t19)), false) then out := out || 'the day after a same-day undo: another template replaces the run, no ended run; '; else bad := bad + 1; out := out || 'THE DAY AFTER A SAME-DAY UNDO: ANOTHER TEMPLATE REPLACES THE RUN, NO ENDED RUN IS WRONG; '; end if;
  -- 23. review round 7: a jump from Appraise to Campaign, then back to List: List (jumped over, so it lost its dates) starts today, so
  -- the seller reads it as now and Tim's Gantt has its bar; Appraise keeps its dates
  insert into public.properties (address) values ('RB 43 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_move(t19, 2, null, null);
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on is null and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 4)), false) then out := out || 'jump and back: list, jumped over, has no dates; '; else bad := bad + 1; out := out || 'JUMP AND BACK: LIST, JUMPED OVER, HAS NO DATES IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 4, 'Rb back to listing', null);
  if coalesce(((select starts_on = today and start_confirmed and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 4)), false) then out := out || 'jump and back: list starts today, confirmed, with no end; '; else bad := bad + 1; out := out || 'JUMP AND BACK: LIST STARTS TODAY, CONFIRMED, WITH NO END IS WRONG; '; end if;
  if coalesce(((select starts_on = today from public.timeline_stages where timeline_id = t19 and stage = 2)), false) then out := out || 'jump and back: appraise keeps its start; '; else bad := bad + 1; out := out || 'JUMP AND BACK: APPRAISE KEEPS ITS START IS WRONG; '; end if;
  if coalesce(((select stage = 4 from public.property_timelines where id = t19)), false) then out := out || 'jump and back: the home is at list; '; else bad := bad + 1; out := out || 'JUMP AND BACK: THE HOME IS AT LIST IS WRONG; '; end if;
  -- 24. review round 8: a back move onto Campaign dates its sale method too. At List with an agreed deadline (Campaign planned ahead); a
  -- jump to Conditions clears Campaign's dates and the run's start; back to Campaign, both start today; 20 days later (the stored dates
  -- 20 days back) withdrawn to Warm: the run ends that day, as it ran, and the seller sees no deadline still to come
  insert into public.properties (address) values ('RB 44 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_move(t19, 4, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 5, 'ends_on', today + 25)));
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', ((today + 25)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland', 'finish_basis', 'agreed'));
  perform public.agent_timeline_move(t19, 7, null, null);
  if coalesce(((select starts_on is null from public.timeline_stages where timeline_id = t19 and stage = 5) and (select starts_on is null and finish_basis = 'agreed' from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'back onto campaign: the jump cleared its start and the run''s; '; else bad := bad + 1; out := out || 'BACK ONTO CAMPAIGN: THE JUMP CLEARED ITS START AND THE RUN''S IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  if coalesce(((select starts_on = today and start_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5)
    and (select starts_on = today and finish_basis = 'agreed' and timeline_nzday(finish_at) = today + 25 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'back onto campaign: the run starts today with it, its agreed deadline kept; '; else bad := bad + 1; out := out || 'BACK ONTO CAMPAIGN: THE RUN STARTS TODAY WITH IT, ITS AGREED DEADLINE KEPT IS WRONG; '; end if;
  update public.timeline_stages set starts_on = starts_on - 20 where timeline_id = t19 and stage = 5;
  update public.timeline_methods set starts_on = starts_on - 20 where timeline_id = t19;
  perform public.agent_timeline_move(t19, 2, 'withdrawn', null);
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1
    and (select starts_on = today - 20 and ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19)), false) then out := out || 'back onto campaign, withdrawn 20 days later: the run ends that day; '; else bad := bad + 1; out := out || 'BACK ONTO CAMPAIGN, WITHDRAWN 20 DAYS LATER: THE RUN ENDS THAT DAY IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce((j->'methods'->0->>'ended_on' = today::text), false) then out := out || 'back onto campaign, withdrawn: the seller reads the deadline as ended; '; else bad := bad + 1; out := out || 'BACK ONTO CAMPAIGN, WITHDRAWN: THE SELLER READS THE DEADLINE AS ENDED IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- a home whose timeline starts at Conditions (under offer already), no Campaign date: a method Tim sets has no start; back to Campaign
  -- it starts today, and a later withdrawal ends it
  insert into public.properties (address, stage) values ('RB 45 Rbtimeline Street, Rbvale', 'under_offer') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  if coalesce(((select stage = 7 from public.property_timelines where id = t19) and (select starts_on is null from public.timeline_stages where timeline_id = t19 and stage = 5)), false) then out := out || 'starts at conditions: campaign has no date; '; else bad := bad + 1; out := out || 'STARTS AT CONDITIONS: CAMPAIGN HAS NO DATE IS WRONG; '; end if;
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  if coalesce(((select starts_on is null from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'starts at conditions: the method set has no start; '; else bad := bad + 1; out := out || 'STARTS AT CONDITIONS: THE METHOD SET HAS NO START IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  if coalesce(((select starts_on = today from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'starts at conditions, back to campaign: the method starts today; '; else bad := bad + 1; out := out || 'STARTS AT CONDITIONS, BACK TO CAMPAIGN: THE METHOD STARTS TODAY IS WRONG; '; end if;
  update public.timeline_stages set starts_on = starts_on - 20 where timeline_id = t19 and stage = 5;
  update public.timeline_methods set starts_on = starts_on - 20 where timeline_id = t19;
  perform public.agent_timeline_move(t19, 2, 'withdrawn', null);
  if coalesce(((select starts_on = today - 20 and ended_on = today from public.timeline_methods where timeline_id = t19)), false) then out := out || 'starts at conditions, back, withdrawn 20 days later: the method ends that day; '; else bad := bad + 1; out := out || 'STARTS AT CONDITIONS, BACK, WITHDRAWN 20 DAYS LATER: THE METHOD ENDS THAT DAY IS WRONG; '; end if;
  -- the same after an earlier run that ended today: the run waits for tomorrow, so the two never overlap
  insert into public.properties (address) values ('RB 46 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 10)));
  perform public.agent_timeline_move(t19, 4, 'Rb withdrawn for now', null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', null, 'ends_on', null)));
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  if coalesce(((select starts_on = today + 1 from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'back onto campaign after a run that ended today: the next starts tomorrow; '; else bad := bad + 1; out := out || 'BACK ONTO CAMPAIGN AFTER A RUN THAT ENDED TODAY: THE NEXT STARTS TOMORROW IS WRONG; '; end if;

  -- 25. review round 8: "No date yet" (rule 12). A mis-tap from Warm into Campaign, undone the same day to Appraise: Campaign is a dateless
  -- grey ghost again, its template steps too; the run loses its start and keeps its template; the seller reads no date
  insert into public.properties (address) values ('RB 47 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_move(t19, 2, null, null);
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_dates(t19, '[]', '{"kind":"none","date":null,"open_ended":true}');
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on = today from public.timeline_stages where timeline_id = t19 and stage = 5) and exists (select 1 from public.timeline_steps where timeline_id = t19 and stage = 5 and on_date is not null)
    and (select starts_on = today from public.timeline_methods where timeline_id = t19)), false) then out := out || 'no date yet: the mis-tap starts campaign, its steps and its run today; '; else bad := bad + 1; out := out || 'NO DATE YET: THE MIS-TAP STARTS CAMPAIGN, ITS STEPS AND ITS RUN TODAY IS WRONG; '; end if;
  perform public.agent_timeline_move(t19, 3, 'Rb tapped the wrong stage', null);
  if coalesce(((select starts_on is null and ends_on is null and not start_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5)
    and not exists (select 1 from public.timeline_steps where timeline_id = t19 and stage = 5 and on_date is not null)), false) then out := out || 'no date yet, same-day undo: campaign is a dateless ghost, its steps too; '; else bad := bad + 1; out := out || 'NO DATE YET, SAME-DAY UNDO: CAMPAIGN IS A DATELESS GHOST, ITS STEPS TOO IS WRONG; '; end if;
  if coalesce(((select count(*) from public.timeline_methods where timeline_id = t19) = 1 and (select starts_on is null and ended_on is null and segment = 'sale_deadline' from public.timeline_methods where timeline_id = t19)), false) then out := out || 'no date yet, same-day undo: the run has no start and keeps its template; '; else bad := bad + 1; out := out || 'NO DATE YET, SAME-DAY UNDO: THE RUN HAS NO START AND KEEPS ITS TEMPLATE IS WRONG; '; end if;
  if coalesce(((select starts_on = today and start_confirmed from public.timeline_stages where timeline_id = t19 and stage = 3)), false) then out := out || 'no date yet, same-day undo: appraise, where the home is, starts today; '; else bad := bad + 1; out := out || 'NO DATE YET, SAME-DAY UNDO: APPRAISE, WHERE THE HOME IS, STARTS TODAY IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce((not exists (select 1 from jsonb_array_elements(j->'stages') s where (s->>'stage')::int > 3 and (s->>'starts_on' is not null or s->>'ends_on' is not null))), false) then out := out || 'no date yet, same-day undo: the seller reads no date after appraisal; '; else bad := bad + 1; out := out || 'NO DATE YET, SAME-DAY UNDO: THE SELLER READS NO DATE AFTER APPRAISAL IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- it really goes to Campaign after that: the run starts with it
  perform public.agent_timeline_move(t19, 5, null, null);
  if coalesce(((select starts_on = today from public.timeline_methods where timeline_id = t19 and ended_on is null)), false) then out := out || 'no date yet: into campaign for real, the run starts again; '; else bad := bad + 1; out := out || 'NO DATE YET: INTO CAMPAIGN FOR REAL, THE RUN STARTS AGAIN IS WRONG; '; end if;
  -- a real withdrawal ten days on: Campaign keeps its dates for Tim and the run ends as it ran; a mis-tap into Conditions that day leaves
  -- none; the seller reads Campaign with no date (not "from around" ten days ago), its steps too, and the run as ended
  update public.timeline_stages set starts_on = starts_on - 10 where timeline_id = t19 and stage in (3, 5);
  update public.timeline_methods set starts_on = starts_on - 10 where timeline_id = t19;
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_move(t19, 2, 'withdrawn', null);
  if coalesce(((select starts_on = today - 10 from public.timeline_stages where timeline_id = t19 and stage = 5) and (select starts_on is null from public.timeline_stages where timeline_id = t19 and stage = 7)), false) then out := out || 'no date yet, withdrawn: campaign keeps the start tim recorded, conditions tapped that day has none; '; else bad := bad + 1; out := out || 'NO DATE YET, WITHDRAWN: CAMPAIGN KEEPS THE START TIM RECORDED, CONDITIONS TAPPED THAT DAY HAS NONE IS WRONG; '; end if;
  if coalesce(((select starts_on = today - 10 and ended_on = today and ended_how = 'changed' from public.timeline_methods where timeline_id = t19)), false) then out := out || 'no date yet, withdrawn: the run ends as it ran; '; else bad := bad + 1; out := out || 'NO DATE YET, WITHDRAWN: THE RUN ENDS AS IT RAN IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce((not exists (select 1 from jsonb_array_elements(j->'stages') s where s->>'starts_on' is not null or s->>'ends_on' is not null or exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' is not null))), false) then out := out || 'no date yet, withdrawn: the seller reads no past date as still to come; '; else bad := bad + 1; out := out || 'NO DATE YET, WITHDRAWN: THE SELLER READS NO PAST DATE AS STILL TO COME IS WRONG; '; end if;
  if coalesce((j->'methods'->0->>'ended_on' = today::text), false) then out := out || 'no date yet, withdrawn: the seller still reads the method as ended; '; else bad := bad + 1; out := out || 'NO DATE YET, WITHDRAWN: THE SELLER STILL READS THE METHOD AS ENDED IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- a timeline with a date is unchanged: the same withdrawal leaves the seller's read of Campaign's start as it was, and a same-day undo
  -- keeps Campaign's start
  perform public.agent_timeline_dates(t19, '[]', jsonb_build_object('kind', 'sold', 'date', today + 90));
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce(((select s->>'starts_on' = (today - 10)::text from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 5)), false) then out := out || 'with a date: the seller''s read of campaign is as before; '; else bad := bad + 1; out := out || 'WITH A DATE: THE SELLER''S READ OF CAMPAIGN IS AS BEFORE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_move(t19, 3, 'Rb tapped the wrong stage', null);
  if coalesce(((select starts_on = today from public.timeline_stages where timeline_id = t19 and stage = 5)), false) then out := out || 'with a date: a same-day undo keeps campaign''s start; '; else bad := bad + 1; out := out || 'WITH A DATE: A SAME-DAY UNDO KEEPS CAMPAIGN''S START IS WRONG; '; end if;

  -- 26. review round 9: "No date yet", at Conditions with an accepted offer, Settle planned with a confirmed end and dated steps. A mis-tap
  -- into Settle, undone the same day: Settle keeps its end (an estimate again, as every back move leaves it) and the step counted from it;
  -- the start and the step counted from it go. The offer falling over the same day (back to Campaign) still leaves a dateless ghost
  insert into public.properties (address) values ('RB 48 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (p19, 1, 'Rb Owner Eight', 'Rb', 'rb-tl-eight@example.com', 'owner');
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today + 3, 'ends_on', today + 30)), '{"kind":"none","date":null,"open_ended":true}');
  perform public.agent_timeline_stage_set(t19, 8, '{"end_confirmed":true}');
  insert into public.timeline_steps (timeline_id, stage, title, on_date, segment, tpl_day, tpl_from) values
    (t19, 8, 'Rb solicitor check', today + 3, 'rb_nine', 0, 'start'), (t19, 8, 'Rb final inspection', today + 28, 'rb_nine', -2, 'end');
  -- the accepted offer, written in the normal way with every guard and key live
  perform set_config('offers.fn', 'on', true);
  insert into public.property_documents (property_id, kind, name, path) values (p19, 'Other', 'Rb blank.pdf', 'rb-tl/blank.pdf') returning id into o1;
  insert into public.offer_blanks (property_id, document_id, sha256, size_bytes, file_name, pages, sizes, edition_checked, created_by) values (p19, o1, h64, 1, 'Rb blank.pdf', 1, '[]', true, 'rb') returning id into o2;
  insert into public.offer_blank_maps (blank_id, version, places, created_by) values (o2, 1, '[{"id":"chattels","page":1,"x":10,"y":10,"w":100,"h":40}]', 'rb') returning id into o3;
  insert into public.property_offers (property_id, source, status) values (p19, 'manual', 'accepted') returning id into o4;
  insert into public.offer_drafts (offer_id, property_id, number, blank_id, blank_sha256, map_id, details, placed, needs, path, sha256, size_bytes, created_by) values (o4, p19, 1, o2, h64, o3, '{}', '[]', '[]', 'rb-tl/draft.pdf', h64, 1, 'rb') returning id into o5;
  insert into public.offer_signings (offer_id, property_id, draft_id, draft_sha256, method, pages, places, places_sha256, released_by) values (o4, p19, o5, h64, 'in_person', '[]', '[]', h64, 'rb') returning id into o6;
  insert into public.offer_documents (offer_id, property_id, number, draft_id, draft_sha256) values (o4, p19, 1, o5, h64) returning id into o7;
  insert into public.offer_rounds (offer_id, property_id, signing_id, number, draft_id, draft_sha256, places_sha256, path, sha256, size_bytes, execution, chain_last, locked_by) values (o4, p19, o6, 1, o5, h64, h64, 'rb-tl/round.pdf', h64, 1, '{}', h64, 'rb') returning id into o8;
  insert into public.offer_agreements (offer_id, property_id, document_id, round_id, path, sha256, size_bytes, agreement_date, date_text, accepted_at, round_sha256, draw_version, terms, record, chain_last, confirmed_by)
    values (o4, p19, o7, o8, 'rb-tl/agreed.pdf', h64, 1, today, '22 December 2026', now(), h64, 'v1.0', '{}', '{}', h64, 'rb');
  perform set_config('offers.fn', '', true);
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_move(t19, 7, 'Rb tapped the wrong stage', null);
  if coalesce(((select starts_on is null and ends_on = today + 30 and not end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 8)), false) then out := out || 'no date yet, settle undone the same day: its end is kept, as an estimate, with no start; '; else bad := bad + 1; out := out || 'NO DATE YET, SETTLE UNDONE THE SAME DAY: ITS END IS KEPT, AS AN ESTIMATE, WITH NO START IS WRONG; '; end if;
  if coalesce(((select on_date = today + 28 from public.timeline_steps where timeline_id = t19 and title = 'Rb final inspection') and (select on_date is null from public.timeline_steps where timeline_id = t19 and title = 'Rb solicitor check')), false) then out := out || 'no date yet, settle undone: the step counted from the end keeps its day; '; else bad := bad + 1; out := out || 'NO DATE YET, SETTLE UNDONE: THE STEP COUNTED FROM THE END KEEPS ITS DAY IS WRONG; '; end if;
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce(((select s->>'starts_on' is null and s->>'ends_on' = (today + 30)::text and not (s->>'end_confirmed')::boolean
    and exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' = (today + 28)::text) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)), false) then out := out || 'no date yet, settle undone: the seller still reads the settlement date; '; else bad := bad + 1; out := out || 'NO DATE YET, SETTLE UNDONE: THE SELLER STILL READS THE SETTLEMENT DATE IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  if coalesce(((select starts_on is null and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 8)), false) then out := out || 'no date yet, the offer fell over that day: settle is a dateless ghost; '; else bad := bad + 1; out := out || 'NO DATE YET, THE OFFER FELL OVER THAT DAY: SETTLE IS A DATELESS GHOST IS WRONG; '; end if;
  -- 27. review round 9: the same home at Conditions again, Settle's estimated start yesterday and its end confirmed: the seller loses only
  -- the past start; an end gone by, a fall back to Negotiate or Campaign, or no accepted offer shows no date
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today - 1, 'ends_on', today + 30)));
  perform public.agent_timeline_stage_set(t19, 8, '{"end_confirmed":true}');
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce(((select s->>'starts_on' is null and s->>'ends_on' = (today + 30)::text and (s->>'end_confirmed')::boolean
    and exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' = (today + 28)::text) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)), false) then out := out || 'no date yet, settle''s estimated start gone by: the seller keeps the confirmed settlement date, not the past start; '; else bad := bad + 1; out := out || 'NO DATE YET, SETTLE''S ESTIMATED START GONE BY: THE SELLER KEEPS THE CONFIRMED SETTLEMENT DATE, NOT THE PAST START IS WRONG; '; end if;
  if coalesce(((select starts_on = today - 1 from public.timeline_stages where timeline_id = t19 and stage = 8)), false) then out := out || 'no date yet, start gone by: tim''s stored start is kept; '; else bad := bad + 1; out := out || 'NO DATE YET, START GONE BY: TIM''S STORED START IS KEPT IS WRONG; '; end if;
  update public.timeline_stages set ends_on = today - 1 where timeline_id = t19 and stage = 8;
  j := public.vendor_timeline_read(p19);
  if coalesce(((select s->>'starts_on' is null and s->>'ends_on' is null from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)), false) then out := out || 'no date yet, the end gone by too: a ghost; '; else bad := bad + 1; out := out || 'NO DATE YET, THE END GONE BY TOO: A GHOST IS WRONG; '; end if;
  update public.timeline_stages set ends_on = today where timeline_id = t19 and stage = 8;
  j := public.vendor_timeline_read(p19);
  if coalesce(((select s->>'starts_on' is null and s->>'ends_on' = today::text from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)), false) then out := out || 'no date yet, the end today: still shown; '; else bad := bad + 1; out := out || 'NO DATE YET, THE END TODAY: STILL SHOWN IS WRONG; '; end if;
  update public.timeline_stages set ends_on = today + 30 where timeline_id = t19 and stage = 8;
  update public.property_timelines set stage = 6 where id = t19;
  j := public.vendor_timeline_read(p19);
  if coalesce(((select s->>'starts_on' is null and s->>'ends_on' is null and (s->>'by_offer')::boolean and not exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' is not null) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)), false) then out := out || 'no date yet, at negotiate after an accepted offer: settle is to be set by the offer, no date; '; else bad := bad + 1; out := out || 'NO DATE YET, AT NEGOTIATE AFTER AN ACCEPTED OFFER: SETTLE IS TO BE SET BY THE OFFER, NO DATE IS WRONG; '; end if;
  update public.property_timelines set stage = 7 where id = t19;
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  if coalesce(((select s->>'starts_on' is null and s->>'ends_on' is null and not exists (select 1 from jsonb_array_elements(s->'steps') y where y->>'on_date' is not null) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)), false) then out := out || 'no date yet, back at campaign: settle is a ghost, its steps too; '; else bad := bad + 1; out := out || 'NO DATE YET, BACK AT CAMPAIGN: SETTLE IS A GHOST, ITS STEPS TOO IS WRONG; '; end if;
  perform set_config('request.jwt.claims', agent, true);
  -- 28. review round 10: an accepted offer's record stays for good, so after the offer falls over the seller reads none of its dates while
  -- the home is at Negotiate or Campaign, with "No date yet" on and then with a date; Tim's stored dates are kept, and the seller reads them
  -- again at Conditions
  insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time) values (t19, 7, 'Rb building report', today + 5, '11am');
  foreach x in array array['open', 'dated'] loop
    perform public.agent_timeline_move(t19, 7, null, null);
    perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 7, 'starts_on', today, 'ends_on', today + 12), jsonb_build_object('stage', 8, 'starts_on', today + 12, 'ends_on', today + 30)),
      case when x = 'open' then '{"kind":"none","date":null,"open_ended":true}'::jsonb else jsonb_build_object('kind', 'settled', 'date', today + 30) end);
    foreach n in array array[6, 5] loop
      perform set_config('request.jwt.claims', eight_c, true);
      j := public.vendor_timeline_read(p19);
      perform set_config('request.jwt.claims', agent, true);
      if coalesce(((j->>'offer_accepted')::boolean and (select s->>'starts_on' = (today + 12)::text and s->>'ends_on' = (today + 30)::text and not (s->>'by_offer')::boolean from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)
        and exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where y->>'title' = 'Rb building report' and y->>'on_date' = (today + 5)::text and y->>'at_time' = '11am')), false) then out := out || 'at conditions with an accepted offer: settle and the step dates show; '; else bad := bad + 1; out := out || 'AT CONDITIONS WITH AN ACCEPTED OFFER: SETTLE AND THE STEP DATES SHOW IS WRONG; '; end if;
      perform public.agent_timeline_move(t19, n, 'Rb the offer fell over', null);
      perform set_config('request.jwt.claims', eight_c, true);
      j := public.vendor_timeline_read(p19);
      perform set_config('request.jwt.claims', agent, true);
      if coalesce((not (j->>'offer_accepted')::boolean and (select count(*) = 2 and bool_and(s->>'starts_on' is null and s->>'ends_on' is null and (s->>'by_offer')::boolean) from jsonb_array_elements(j->'stages') s where (s->>'stage')::int in (7, 8))
        and not exists (select 1 from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where (s->>'stage')::int in (7, 8) and (y->>'on_date' is not null or y->>'at_time' <> ''))), false) then out := out || 'the offer fell over (negotiate, then campaign): no conditions or settlement date, or step day or time; '; else bad := bad + 1; out := out || 'THE OFFER FELL OVER (NEGOTIATE, THEN CAMPAIGN): NO CONDITIONS OR SETTLEMENT DATE, OR STEP DAY OR TIME IS WRONG; '; end if;
      if coalesce(((select starts_on = today + 12 and ends_on = today + 30 from public.timeline_stages where timeline_id = t19 and stage = 8)), false) then out := out || 'the offer fell over: tim''s stored dates are kept; '; else bad := bad + 1; out := out || 'THE OFFER FELL OVER: TIM''S STORED DATES ARE KEPT IS WRONG; '; end if;
      perform public.agent_timeline_move(t19, 7, null, null);
    end loop;
    perform set_config('request.jwt.claims', eight_c, true);
    j := public.vendor_timeline_read(p19);
    perform set_config('request.jwt.claims', agent, true);
    if coalesce(((select s->>'ends_on' = (today + 30)::text from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)), false) then out := out || 'back at conditions: the dates show again; '; else bad := bad + 1; out := out || 'BACK AT CONDITIONS: THE DATES SHOW AGAIN IS WRONG; '; end if;
    perform public.agent_timeline_move(t19, 5, 'Rb the offer fell over', null);
  end loop;
  -- Settle's estimated start gone by: a step not done whose day has gone by has no day or time for the seller; a done one keeps its day
  perform public.agent_timeline_move(t19, 7, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today - 2, 'ends_on', today + 30)), '{"kind":"none","date":null,"open_ended":true}');
  insert into public.timeline_steps (timeline_id, stage, title, on_date, at_time, done_at) values
    (t19, 8, 'Rb missed call', today - 1, '9am', null), (t19, 8, 'Rb made call', today - 1, '10am', now()), (t19, 8, 'Rb call today', today, '11am', null);
  perform set_config('request.jwt.claims', eight_c, true);
  j := public.vendor_timeline_read(p19);
  perform set_config('request.jwt.claims', agent, true);
  if coalesce(((select s->>'starts_on' is null and s->>'ends_on' = (today + 30)::text from jsonb_array_elements(j->'stages') s where (s->>'stage')::int = 8)
    and (select count(*) = 5 and count(*) filter (where y->>'title' in ('Rb missed call', 'Rb solicitor check') and y->>'on_date' is null and y->>'at_time' = '') = 2
      and count(*) filter (where y->>'title' = 'Rb made call' and y->>'on_date' = (today - 1)::text and y->>'at_time' = '10am') = 1
      and count(*) filter (where y->>'title' = 'Rb call today' and y->>'on_date' = today::text and y->>'at_time' = '11am') = 1
      and count(*) filter (where y->>'title' = 'Rb final inspection' and y->>'on_date' = (today + 28)::text) = 1
      from jsonb_array_elements(j->'stages') s, jsonb_array_elements(s->'steps') y where (s->>'stage')::int = 8)), false) then out := out || 'settle''s start gone by: steps not done and gone by lose their day and time, the rest keep theirs; '; else bad := bad + 1; out := out || 'SETTLE''S START GONE BY: STEPS NOT DONE AND GONE BY LOSE THEIR DAY AND TIME, THE REST KEEP THEIRS IS WRONG; '; end if;
  -- a mis-tap into Settle on settlement day itself keeps the end; an end the move out of Settle (to Re-circle) put on today does not stay
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today - 2, 'ends_on', today)));
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_move(t19, 7, 'Rb tapped the wrong stage', null);
  if coalesce(((select starts_on is null and ends_on = today from public.timeline_stages where timeline_id = t19 and stage = 8)), false) then out := out || 'settle undone on settlement day: its end, today, is kept; '; else bad := bad + 1; out := out || 'SETTLE UNDONE ON SETTLEMENT DAY: ITS END, TODAY, IS KEPT IS WRONG; '; end if;
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 8, 'starts_on', today, 'ends_on', today + 30)));
  perform public.agent_timeline_move(t19, 8, null, null);
  perform public.agent_timeline_move(t19, 9, null, null);
  perform public.agent_timeline_move(t19, 7, 'Rb tapped the wrong stage', null);
  if coalesce(((select starts_on is null and ends_on is null from public.timeline_stages where timeline_id = t19 and stage = 8)), false) then out := out || 're-circle undone the same day: today is not left as a settlement date; '; else bad := bad + 1; out := out || 'RE-CIRCLE UNDONE THE SAME DAY: TODAY IS NOT LEFT AS A SETTLEMENT DATE IS WRONG; '; end if;
  -- 29. review round 13: Undo on the Gantt puts back exactly what was there before the drag, or is refused. The three helpers (temporary,
  -- undone with the rest) do what the page does: rb_drag is TLC.drag, rb_before what the page keeps for Undo, rb_snap the whole timeline
  create function pg_temp.rb_snap(p uuid) returns jsonb language sql as $f$
    select jsonb_build_object('timeline', (select to_jsonb(t) - 'updated_at' from public.property_timelines t where t.id = p),
      'stages', (select jsonb_agg(to_jsonb(s) - 'updated_at' order by s.stage) from public.timeline_stages s where s.timeline_id = p),
      'steps', (select jsonb_agg(to_jsonb(y) - 'updated_at' order by y.id) from public.timeline_steps y where y.timeline_id = p),
      'methods', (select jsonb_agg(to_jsonb(m) order by m.position) from public.timeline_methods m where m.timeline_id = p)) $f$;
  create function pg_temp.rb_drag(p uuid, p_n int, p_mode text, p_days int, p_follow boolean) returns jsonb language plpgsql as $f$
  declare me public.timeline_stages; ns date; ne date; dd int := p_days; o jsonb; cur int;
  begin
    select stage into cur from public.property_timelines where id = p;
    select * into me from public.timeline_stages where timeline_id = p and stage = p_n;
    ns := me.starts_on; ne := me.ends_on;
    if p_n = 6 or p_days = 0 or (ns is null and p_mode <> 'end') or (ne is null and p_mode = 'end') then return '[]'; end if;
    if p_mode = 'move' then ns := ns + dd; ne := ne + dd;
    elsif p_mode = 'start' then ns := least(ns + dd, coalesce(ne, ns + dd)); dd := ns - me.starts_on;
    else ne := greatest(ne + dd, coalesce(ns, ne + dd)); dd := ne - me.ends_on; end if;
    o := jsonb_build_array(jsonb_build_object('stage', p_n, 'starts_on', ns, 'ends_on', ne, 'shift', case when p_mode = 'move' then dd else 0 end));
    if p_follow and dd <> 0 then
      o := o || coalesce((select jsonb_agg(jsonb_build_object('stage', s.stage, 'starts_on', s.starts_on + dd, 'ends_on', s.ends_on + dd, 'shift', case when s.starts_on is null then 0 else dd end) order by s.stage)
        from public.timeline_stages s where s.timeline_id = p and s.stage <> 6 and s.stage > cur and (s.starts_on is not null or s.ends_on is not null)
          and case when p_mode = 'start' then s.stage < p_n else s.stage > p_n end), '[]'::jsonb);
    end if;
    return o;
  end $f$;
  create function pg_temp.rb_before(p uuid, p_ch jsonb) returns jsonb language sql as $f$
    select jsonb_agg(jsonb_build_object('stage', s.stage, 'starts_on', s.starts_on, 'ends_on', s.ends_on, 'shift', -(c->>'shift')::int, 'start_confirmed', s.start_confirmed, 'end_confirmed', s.end_confirmed,
        'stage_at', t.stage_at, 'steps', (select coalesce(jsonb_agg(jsonb_build_object('id', y.id, 'on_date', y.on_date)), '[]'::jsonb) from public.timeline_steps y where y.timeline_id = p and y.stage = s.stage and y.tpl_day is not null and not y.edited and y.done_at is null))
      || case when s.stage = 5 and m.id is not null then jsonb_build_object('method', jsonb_build_object('id', m.id, 'starts_on', m.starts_on, 'finish_at', m.finish_at)) else '{}'::jsonb end order by s.stage)
    from jsonb_array_elements(p_ch) c join public.timeline_stages s on s.timeline_id = p and s.stage = (c->>'stage')::int
      join public.property_timelines t on t.id = p left join public.timeline_methods m on m.timeline_id = p and m.ended_on is null $f$;
  -- "Stretch the campaign to it" and Undo, at Campaign and at Negotiate (Campaign ended today by the move), the dates confirmed
  insert into public.properties (address) values ('RB 70 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 21), jsonb_build_object('stage', 7, 'starts_on', today + 21, 'ends_on', today + 35)));
  perform public.agent_timeline_stage_set(t19, 5, '{"start_confirmed":true,"end_confirmed":true}');
  perform public.agent_timeline_stage_set(t19, 7, '{"end_confirmed":true}');
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', (((today + 26)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland'), 'finish_basis', 'proposed'));
  j := pg_temp.rb_snap(t19);
  j2 := pg_temp.rb_drag(t19, 5, 'end', 5, true); u13 := pg_temp.rb_before(t19, j2);
  perform public.agent_timeline_dates(t19, j2);
  if coalesce(((select ends_on = today + 26 and start_confirmed and not end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5) and (select ends_on = today + 40 and not end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 7)), false) then out := out || 'stretched to the deadline: the changed ends are estimates; '; else bad := bad + 1; out := out || 'STRETCHED TO THE DEADLINE: THE CHANGED ENDS ARE ESTIMATES IS WRONG; '; end if;
  perform public.agent_timeline_dates(t19, u13);
  if coalesce((pg_temp.rb_snap(t19) = j and (select timeline_nzday(finish_at) = today + 26 from public.timeline_methods where timeline_id = t19) and (select start_confirmed and end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5)), false) then out := out || 'stretch then undo at campaign: the deadline and the confirmed ticks are as they were, and all else; '; else bad := bad + 1; out := out || 'STRETCH THEN UNDO AT CAMPAIGN: THE DEADLINE AND THE CONFIRMED TICKS ARE AS THEY WERE, AND ALL ELSE IS WRONG; '; end if;
  -- a run whose finish Tim agreed since keeps it; one he ended since, another home's run and a priced sale are left alone; odd values refused
  perform public.agent_timeline_dates(t19, j2);
  select id into s1 from public.timeline_methods where timeline_id = t19;
  perform public.agent_timeline_method(t19, jsonb_build_object('action', 'set', 'method', 'deadline', 'finish_at', (((today + 30)::text || ' 16:00')::timestamp at time zone 'Pacific/Auckland'), 'finish_basis', 'agreed'));
  perform public.agent_timeline_dates(t19, u13);
  if coalesce(((select timeline_nzday(finish_at) = today + 30 and finish_basis = 'agreed' from public.timeline_methods where id = s1)), false) then out := out || 'undo leaves a finish agreed since; '; else bad := bad + 1; out := out || 'UNDO LEAVES A FINISH AGREED SINCE IS WRONG; '; end if;
  perform public.agent_timeline_method(t19, '{"action":"set","method":"priced"}');
  perform public.agent_timeline_dates(t19, u13);
  if coalesce(((select finish_at is null and method = 'priced' from public.timeline_methods where id = s1)), false) then out := out || 'undo gives a priced sale no finish; '; else bad := bad + 1; out := out || 'UNDO GIVES A PRICED SALE NO FINISH IS WRONG; '; end if;
  perform public.agent_timeline_method(t19, '{"action":"next","method":"deadline"}');
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.timeline_methods q;
  select id into s2 from public.timeline_methods where timeline_id <> t19 and ended_on is null and timeline_is_ult(method) order by id limit 1;
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'method', jsonb_build_object('id', s1, 'starts_on', today - 3, 'finish_at', null))));
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'method', jsonb_build_object('id', s2, 'starts_on', today - 3, 'finish_at', null))));
  if coalesce((s2 is not null and x = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.timeline_methods q)), false) then out := out || 'undo leaves an ended run and another home''s; '; else bad := bad + 1; out := out || 'UNDO LEAVES AN ENDED RUN AND ANOTHER HOME''S IS WRONG; '; end if;
  begin perform public.agent_timeline_dates(t19, '[{"stage":5,"method":"x"}]'); bad := bad + 1; out := out || 'AN UNDO METHOD THAT ISN''T ONE WAS ALLOWED; '; exception when others then out := out || 'an undo method that isn''t one: refused; '; end;
  begin perform public.agent_timeline_dates(t19, '[{"stage":5,"method":{"id":"x"}}]'); bad := bad + 1; out := out || 'AN UNDO METHOD WITH NO SUCH ID WAS ALLOWED; '; exception when others then out := out || 'an undo method with no such id: refused; '; end;
  begin perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'method', jsonb_build_object('id', s1, 'finish_at', 'soon')))); bad := bad + 1; out := out || 'AN UNDO FINISH THAT ISN''T A TIME WAS ALLOWED; '; exception when others then out := out || 'an undo finish that isn''t a time: refused; '; end;
  begin perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'method', jsonb_build_object('id', s1, 'starts_on', 'soon')))); bad := bad + 1; out := out || 'AN UNDO METHOD START THAT ISN''T A DATE WAS ALLOWED; '; exception when others then out := out || 'an undo method start that isn''t a date: refused; '; end;
  begin perform public.agent_timeline_dates(t19, '[{"stage":5,"start_confirmed":"yes"}]'); bad := bad + 1; out := out || 'AN UNDO TICK THAT ISN''T ON OR OFF WAS ALLOWED; '; exception when others then out := out || 'an undo tick that isn''t on or off: refused; '; end;
  begin perform public.agent_timeline_dates(t19, '[{"stage":5,"stage_at":"soon"}]'); bad := bad + 1; out := out || 'AN UNDO STAGE TIME THAT ISN''T ONE WAS ALLOWED; '; exception when others then out := out || 'an undo stage time that isn''t one: refused; '; end;
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.agent_timeline_dates(t19, u13); bad := bad + 1; out := out || 'A STRANGER UNDOING WAS ALLOWED; '; exception when others then out := out || 'a stranger undoing: refused; '; end;
  perform set_config('request.jwt.claims', agent, true);
  -- at Negotiate
  insert into public.properties (address) values ('RB 71 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 5, null, null);
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today - 10, 'ends_on', today + 20)));
  perform public.agent_timeline_move(t19, 6, null, null);
  j := pg_temp.rb_snap(t19);
  j2 := pg_temp.rb_drag(t19, 5, 'end', 20, true); u13 := pg_temp.rb_before(t19, j2);
  perform public.agent_timeline_dates(t19, j2);
  perform public.agent_timeline_dates(t19, u13);
  if coalesce((pg_temp.rb_snap(t19) = j and (select timeline_nzday(finish_at) = today + 20 and finish_basis = 'proposed' from public.timeline_methods where timeline_id = t19) and (select ends_on = today and end_confirmed from public.timeline_stages where timeline_id = t19 and stage = 5)), false) then out := out || 'stretch then undo at negotiate: the deadline is as it was, never today; '; else bad := bad + 1; out := out || 'STRETCH THEN UNDO AT NEGOTIATE: THE DEADLINE IS AS IT WAS, NEVER TODAY IS WRONG; '; end if;
  -- an Undo from before a stage move is refused, so the stage the home is at never gets a start still to come
  insert into public.properties (address) values ('RB 72 Rbtimeline Street, Rbvale') returning id into p19;
  select id into t19 from public.property_timelines where property_id = p19;
  perform public.agent_timeline_whole(t19, 'residential');
  perform public.agent_timeline_move(t19, 4, null, null);
  update public.property_timelines set stage_at = now() - interval '1 hour' where id = t19;   -- (now() stands still inside this block)
  perform public.agent_timeline_dates(t19, jsonb_build_array(jsonb_build_object('stage', 5, 'starts_on', today + 10, 'ends_on', today + 30)));
  j2 := pg_temp.rb_drag(t19, 5, 'move', 7, true); u13 := pg_temp.rb_before(t19, j2);
  perform public.agent_timeline_dates(t19, j2);
  perform public.agent_timeline_move(t19, 5, null, null);
  j := pg_temp.rb_snap(t19);
  begin perform public.agent_timeline_dates(t19, u13); bad := bad + 1; out := out || 'AN UNDO FROM BEFORE A STAGE MOVE WAS ALLOWED; '; exception when others then out := out || 'an undo from before a stage move: refused; '; end;
  if coalesce((pg_temp.rb_snap(t19) = j and (select starts_on = today from public.timeline_stages where timeline_id = t19 and stage = 5)), false) then out := out || 'refused: campaign still starts today; '; else bad := bad + 1; out := out || 'REFUSED: CAMPAIGN STILL STARTS TODAY IS WRONG; '; end if;
  -- a randomised check: many homes with random dates, ticks, steps, sale methods (finishes on and off Campaign's end, proposed, specified
  -- and agreed) and stages; up to four random drags each, then Undo back through every one: the whole timeline is as it was each time.
  -- The same homes on every run (setseed)
  perform setseed(0.13);
  n := 0; n2 := 0; k13 := 0; f13 := 0;
  for i13 in 1..60 loop
    insert into public.properties (address) values ('RB ' || (1000 + i13) || ' Rbtimeline Street, Rbvale') returning id into p19;
    select id into t19 from public.property_timelines where property_id = p19;
    if random() < 0.8 then perform public.agent_timeline_whole(t19, (array['residential', 'larger', 'section'])[1 + floor(random() * 3)::int]); end if;
    if random() < 0.4 then perform public.agent_timeline_move(t19, 2 + floor(random() * 4)::int, null, null); end if;
    -- a date or none for each stage, one after another
    d13 := today - 40 + floor(random() * 60)::int; j := '[]';
    for g13 in 1..9 loop
      if g13 = 6 then continue; end if;
      e13 := d13 + floor(random() * 25)::int;
      j := j || jsonb_build_array(jsonb_build_object('stage', g13, 'starts_on', case when random() < 0.85 then d13 end, 'ends_on', case when random() < 0.85 then e13 end));
      d13 := e13 + floor(random() * 6)::int;
    end loop;
    perform public.agent_timeline_dates(t19, j, case when random() < 0.3 then '{"kind":"none","date":null,"open_ended":true}'::jsonb else jsonb_build_object('kind', 'sold', 'date', d13) end);
    -- a sale method: its finish on Campaign's end, a few days either side of it, or none
    if random() < 0.75 then
      select coalesce(ends_on, today + 20) + case when random() < 0.4 then 0 else floor(random() * 21)::int - 10 end into e13 from public.timeline_stages where timeline_id = t19 and stage = 5;
      x := (array['deadline', 'auction', 'tender', 'timed', 'priced', 'negotiation'])[1 + floor(random() * 6)::int];
      j := jsonb_build_object('action', case when random() < 0.3 and exists (select 1 from public.timeline_methods where timeline_id = t19 and ended_on is null and coalesce(starts_on, today) <= today) then 'next' else 'set' end, 'method', x);
      if timeline_is_ult(x) and random() < 0.85 then j := j || jsonb_build_object('finish_at', ((e13::text || ' ' || (9 + floor(random() * 9)::int) || ':30')::timestamp at time zone 'Pacific/Auckland'), 'finish_basis', (array['proposed', 'proposed', 'specified', 'agreed'])[1 + floor(random() * 4)::int]); end if;
      if random() < 0.3 then j := j || jsonb_build_object('starts_on', today - floor(random() * 30)::int); end if;
      perform public.agent_timeline_method(t19, j);
    end if;
    -- Tim's own steps, some with no day; some steps changed, some ticked
    for g13 in 1..4 loop
      perform public.agent_timeline_step(t19, jsonb_build_object('action', 'add', 'stage', case when g13 = 1 then 5 else (array[3, 4, 7, 8])[1 + floor(random() * 4)::int] end, 'title', 'Rb own ' || g13, 'on_date', case when random() < 0.8 then today + floor(random() * 40)::int end));
    end loop;
    for s3 in select id from public.timeline_steps where timeline_id = t19 and stage <> 6 order by position, title, id loop
      if random() < 0.15 then perform public.agent_timeline_step(t19, jsonb_build_object('action', 'edit', 'id', s3, 'on_date', today + floor(random() * 40)::int)); end if;
      if random() < 0.15 then perform public.agent_timeline_step(t19, jsonb_build_object('action', 'tick', 'id', s3, 'done', true)); end if;
    end loop;
    -- on to a later stage, now and then back a little; at Negotiate or later, perhaps another segment put in then
    select stage into g13 from public.property_timelines where id = t19;
    if random() < 0.8 and g13 < 8 then perform public.agent_timeline_move(t19, g13 + 1 + floor(random() * (8 - g13))::int, null, null); end if;
    select stage into g13 from public.property_timelines where id = t19;
    if random() < 0.15 and g13 > 3 then perform public.agent_timeline_move(t19, g13 - 1 - floor(random() * 2)::int, 'Rb a step back', null); end if;
    if random() < 0.4 then
      x := (array['sale_deadline', 'auction'])[1 + floor(random() * 2)::int];
      if not (x = any ((select segments from public.property_timelines where id = t19)::text[])) then perform public.agent_timeline_segment(t19, x, true); end if;
    end if;
    -- a step put in after the campaign stopped whose day has since gone by
    if random() < 0.5 then update public.timeline_steps set on_date = today - 2 where id = (select id from public.timeline_steps where timeline_id = t19 and after_campaign and done_at is null order by position, id limit 1); end if;
    for g13 in 1..9 loop
      if g13 <> 6 and random() < 0.6 then perform public.agent_timeline_stage_set(t19, g13, jsonb_build_object('start_confirmed', random() < 0.6, 'end_confirmed', random() < 0.6, 'note', 'Rb note ' || g13)); end if;
    end loop;
    -- the drags, then Undo through them all
    snaps := '{}'; undos := '{}';
    for g13 in 1..(1 + floor(random() * 4)::int) loop
      j2 := '[]';
      if random() < 0.25 then   -- the finish outside Campaign: stretch or move the campaign to it, as the page's two buttons do
        select pg_temp.rb_drag(t19, 5, case when timeline_nzday(m.finish_at) > s.ends_on then 'end' else 'move' end, timeline_nzday(m.finish_at) - s.ends_on, random() < 0.6) into j2
          from public.timeline_methods m join public.timeline_stages s on s.timeline_id = t19 and s.stage = 5 where m.timeline_id = t19 and m.ended_on is null and m.finish_at is not null and s.ends_on is not null;
      end if;
      if coalesce(jsonb_array_length(j2), 0) = 0 then
        j2 := pg_temp.rb_drag(t19, case when random() < 0.45 then 5 else 1 + floor(random() * 9)::int end, (array['move', 'start', 'end'])[1 + floor(random() * 3)::int], floor(random() * 41)::int - 20, random() < 0.6);
      end if;
      if jsonb_array_length(j2) = 0 then continue; end if;
      snaps := snaps || pg_temp.rb_snap(t19); undos := undos || pg_temp.rb_before(t19, j2);
      perform public.agent_timeline_dates(t19, j2);
      n := n + 1;
      if pg_temp.rb_snap(t19)->'methods' is distinct from snaps[cardinality(snaps)]->'methods' then f13 := f13 + 1; end if;
    end loop;
    for g13 in reverse cardinality(snaps)..1 loop
      perform public.agent_timeline_dates(t19, undos[g13]);
      if pg_temp.rb_snap(t19) is distinct from snaps[g13] then n2 := n2 + 1; end if;
      k13 := k13 + 1;
    end loop;
  end loop;
  if coalesce((n2 = 0 and n = k13 and n > 60 and f13 > 10), false) then out := out || 'random homes: every undo put back the whole timeline (stages, ticks, steps, methods); '; else bad := bad + 1; out := out || 'RANDOM HOMES: EVERY UNDO PUT BACK THE WHOLE TIMELINE (STAGES, TICKS, STEPS, METHODS) IS WRONG; '; end if;
  out := out || 'random homes: ' || n || ' drags undone, ' || f13 || ' of them had moved a sale method, ' || n2 || ' left a difference; ';
  -- the rights a signed-in user has on each new table: read, and nothing else; none for a page with no sign-in
  if coalesce(((select count(*) = 6 and bool_and(coalesce(r, '') = 'SELECT') from (select (select string_agg(a.privilege_type, ',' order by a.privilege_type) from aclexplode(c.relacl) a where a.grantee = 'authenticated'::regrole) r
      from pg_class c where c.oid in ('public.property_timelines'::regclass, 'public.timeline_stages'::regclass, 'public.timeline_methods'::regclass, 'public.timeline_steps'::regclass, 'public.timeline_templates'::regclass, 'public.timeline_comments'::regclass)) z)
    and not exists (select 1 from pg_class c, aclexplode(c.relacl) a where a.grantee in (0, 'anon'::regrole) and c.oid in ('public.property_timelines'::regclass, 'public.timeline_stages'::regclass, 'public.timeline_methods'::regclass, 'public.timeline_steps'::regclass, 'public.timeline_templates'::regclass, 'public.timeline_comments'::regclass))), false) then out := out || 'the new tables: signed in, read only; signed out, nothing; '; else bad := bad + 1; out := out || 'THE NEW TABLES: SIGNED IN, READ ONLY; SIGNED OUT, NOTHING IS WRONG; '; end if;
  -- every scenario above: no timeline ever has two runs that overlap
  if coalesce((not exists (select 1 from public.timeline_methods a join public.timeline_methods b on b.timeline_id = a.timeline_id and b.id <> a.id
    where a.starts_on is not null and b.starts_on is not null and (a.starts_on, a.id::text) <= (b.starts_on, b.id::text) and b.starts_on <= coalesce(a.ended_on, 'infinity'::date))), false) then out := out || 'no timeline has two runs that overlap; '; else bad := bad + 1; out := out || 'NO TIMELINE HAS TWO RUNS THAT OVERLAP IS WRONG; '; end if;

  -- 14. nothing else changed: the signing guard, every existing function, trigger and policy, signatures, the legal stage
  if coalesce((md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = guard_before), false) then out := out || 'the signing guard is unchanged; '; else bad := bad + 1; out := out || 'THE SIGNING GUARD IS UNCHANGED IS WRONG; '; end if;
  if coalesce((fns_before = (select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)), ',' order by p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not like 'timeline\_%' and p.proname not like 'agent\_timeline%' and p.proname not in ('vendor_timeline_read', 'vendor_timelines_mine', 'vendor_timeline_comment'))), false) then out := out || 'every existing function unchanged; '; else bad := bad + 1; out := out || 'EVERY EXISTING FUNCTION UNCHANGED IS WRONG; '; end if;
  if coalesce((trg_before = (select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) from pg_trigger where not tgisinternal and tgname not like 'timeline\_%' and tgname not like 'property\_timelines\_%')), false) then out := out || 'every existing trigger unchanged; '; else bad := bad + 1; out := out || 'EVERY EXISTING TRIGGER UNCHANGED IS WRONG; '; end if;
  if coalesce((pol_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) from pg_policies q where q.tablename not in ('property_timelines', 'timeline_stages', 'timeline_methods', 'timeline_steps', 'timeline_templates', 'timeline_comments'))), false) then out := out || 'every existing policy unchanged; '; else bad := bad + 1; out := out || 'EVERY EXISTING POLICY UNCHANGED IS WRONG; '; end if;
  if coalesce((sig_before = (select count(*)::text || ':' || md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q)), false) then out := out || 'signatures unchanged; '; else bad := bad + 1; out := out || 'SIGNATURES UNCHANGED IS WRONG; '; end if;
  if coalesce((ags_before = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q where q.address not like 'RB % Rbtimeline Street, Rbvale')), false) then out := out || 'agreements unchanged; '; else bad := bad + 1; out := out || 'AGREEMENTS UNCHANGED IS WRONG; '; end if;

  raise exception 'ROLLBACK %', (case when bad = 0 then 'all as expected' else bad || ' WRONG' end) || E'\n' || replace(out, '; ', E'\n');
end $t$;
