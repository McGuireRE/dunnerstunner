-- 073: One timeline per property (job 2(a), onboarding/TIMELINE-PLAN.md). Tim, 22 December 2026: 7:44am "1 yes 2 yes 3 yes 4 yes 5 yes
-- 6 yes" with his notes on sale methods, offer dates and the calendar view; 8:32am templates and drag and stretch; 8:33am "make the grey
-- ghost show anything from an appraisal onwards"; 1:42pm "Yes, build it with that change in place". Written and tested on the local
-- stand-in only (tests/timeline-rollback.js); NOT applied. Live is read only for this job until Tim says "ready" and "put it live".
--
-- Additive. Nothing is dropped, no existing function, trigger or policy is replaced, and no stored row changes:
--   property_timelines   new: one timeline per property per round of owners (cycle). Stage 1 to 9, the "sold by" or "settled by" target,
--                        an open time frame, the template segments on it, the suggestion Tim said "Not yet" to, closed_at for an old round.
--   timeline_stages      new: nine rows per timeline: start and end dates, each an estimate or confirmed, Tim's own note, hidden from the
--                        seller. Negotiate (6) never holds a date (offers can't be promised).
--   timeline_methods     new: the sale methods a campaign ran, in order. A finish date only for deadline, auction, tender and timed sale,
--                        with how it was set (specified, proposed, agreed). An ended run stays on the line; the next may wait for a pause.
--   timeline_steps       new: the steps in each stage: title, day, time, ticked, hidden from the seller, which template segment it came
--                        from (null: Tim's own). Negotiate's steps never hold a date.
--   timeline_templates   new: Tim's list. Seeded with the starting segments (Nurture, Sale by deadline, Auction campaign, Conditions,
--                        Settlement) and whole-home templates (Residential home, Larger or high-end, Section).
--   timeline_comments    new: a seller's comment on their timeline; Tim marks it seen.
--   property_events      unchanged: every stage move, forward or back, is a row of kind 'timeline_stage' (the table has no kind check).
--                        Starting a timeline writes no event, so a new file stays removable (058's property_remove_block).
-- Who sees what: Tim reads everything through agent_* functions (is_agent()); RLS on every new table with one agent read policy; nobody
-- writes any of them directly; every writer is a security definer function closed to PUBLIC and anon. A seller reads only through
-- vendor_timeline_read (is_property_party, and only this round's sellers: timeline_party): stages 3 to 8, never Tim's notes, never a
-- hidden stage or step, never a date on Negotiate, and Conditions and Settlement dates only once an offer is accepted.
-- properties.stage (the legal stage after signing) and its triggers, agent_set_stage, agreements, sent appraisals, signatures and every
-- guard on signed records are untouched. A signed agreement's Schedule 7 is only ever read (agent_timeline_from_schedule).
-- No function here locks a lead or a person.
-- The triggers need a moment's lock on properties and leads: give up after 5 seconds rather than let other work queue behind it.
set local lock_timeout = '5s';

-- ── 1. Tables ──────────────────────────────────────────────────────────────────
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

-- Row Level Security: Tim reads; nobody writes directly; vendors and anon see nothing (vendor_timeline_read is their door)
do $$ declare t text; begin
  foreach t in array array['property_timelines', 'timeline_stages', 'timeline_methods', 'timeline_steps', 'timeline_templates', 'timeline_comments'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from anon', t);
    -- everything off first (all: PostgreSQL 17's MAINTAIN too), then the one right meant: read, through the policy above
    execute format('revoke all on public.%I from authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

-- ── 2. Guards ──────────────────────────────────────────────────────────────────
-- an old round's timeline (closed) is kept read only: nothing on it changes or is added
create function public.timeline_guard_closed() returns trigger language plpgsql security definer set search_path = public as $$
declare tid uuid; c timestamptz;
begin
  if tg_table_name = 'property_timelines' then
    if old.closed_at is not null then raise exception 'This timeline is from an earlier round of owners, so it is kept as it was'; end if;
    if tg_op = 'UPDATE' and (new.property_id <> old.property_id or new.cycle <> old.cycle) then raise exception 'A timeline stays with its property'; end if;
    return new;
  end if;
  -- a row of a closed timeline can't be added, changed or deleted while that timeline is there; once the timeline itself is gone (the
  -- property's delete cascades through it) its rows go with it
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

-- ── 3. Helpers (internal: nobody may call them directly) ─────────────────────────
create function public.timeline_today() returns date language sql stable set search_path = public as $$
  select (now() at time zone 'Pacific/Auckland')::date $$;
create function public.timeline_nzday(t timestamptz) returns date language sql stable set search_path = public as $$
  select (t at time zone 'Pacific/Auckland')::date $$;
create function public.timeline_me() returns text language sql stable set search_path = public as $$
  select coalesce(nullif(auth.jwt()->>'email', ''), 'agent') $$;
create function public.timeline_is_ult(m text) returns boolean language sql immutable as $$ select m in ('deadline', 'auction', 'tender', 'timed') $$;

-- a date from a page value: 'YYYY-MM-DD', or null for a JSON null or an empty string; anything else is refused in plain words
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
-- on or off from a page value: null for a missing value or a JSON null; anything but true or false is refused in the words given
create function public.timeline_bool(v jsonb, words text) returns boolean language plpgsql immutable set search_path = public as $$
begin
  if v is null or jsonb_typeof(v) = 'null' then return null; end if;
  if jsonb_typeof(v) <> 'boolean' then raise exception '%', words; end if;
  return (v #>> '{}')::boolean;
end $$;
-- a whole number from lo to hi from a page value: null for a missing value or a JSON null; anything else is refused in the words given
create function public.timeline_int(v jsonb, lo int, hi int, words text) returns int language plpgsql immutable set search_path = public as $$
declare x numeric;
begin
  if v is null or jsonb_typeof(v) = 'null' then return null; end if;
  if jsonb_typeof(v) <> 'number' then raise exception '%', words; end if;
  x := (v #>> '{}')::numeric;
  if x <> round(x) or x < lo or x > hi then raise exception '%', words; end if;
  return x::int;
end $$;
-- the number of entries when a value is a list, else null (safe inside a WHERE: never raises on an object or a string)
create function public.timeline_len(v jsonb) returns int language sql immutable as $$
  select case when jsonb_typeof(v) = 'array' then jsonb_array_length(v) end $$;

-- the round of owners a record belongs to: made at or after the property's cycle_at
create function public.timeline_in_cycle(p_property uuid, t timestamptz) returns boolean language sql stable set search_path = public as $$
  select t >= coalesce((select cycle_at from public.properties where id = p_property), '-infinity'::timestamptz) $$;

-- is the signed-in person one of this round's sellers? is_property_party, and then: a current (not former) owner on the file, or a party to
-- an agreement, or the person on questions before we meet, made in this round (at or after cycle_at). Past owners keep their own records
-- through is_property_party but never read or comment on the new owners' timeline.
create function public.timeline_party(p_property uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(public.is_property_party(p_property), false) and (
    exists (select 1 from public.property_people pp where pp.property_id = p_property and pp.role <> 'former'
      and (pp.user_id = auth.uid() or (pp.email <> '' and lower(pp.email) = lower(coalesce(auth.jwt()->>'email', '')))))
    or exists (select 1 from public.agreements a where a.property_id = p_property and a.status not in ('ended', 'cancelled')
      and public.timeline_in_cycle(p_property, a.created_at) and public.is_party(a.id))
    or exists (select 1 from public.prelistings pl where pl.property_id = p_property and pl.status <> 'closed' and public.timeline_in_cycle(p_property, pl.created_at)
      and (pl.user_id = auth.uid() or lower(pl.contact_email) = lower(coalesce(auth.jwt()->>'email', ''))))) $$;

-- every sign the records give, as rows (stage it points to, its key, words for Tim, when): the starting stage and the suggestions read this
create function public.timeline_signs(p_property uuid) returns table (to_stage int, sign text, words text, at timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare p public.properties; ca timestamptz;
begin
  select * into p from public.properties where id = p_property;
  if not found then return; end if;
  ca := coalesce(p.cycle_at, '-infinity'::timestamptz);
  -- the legal stage counts only when it was reached in this round (after cycle_at): new owners start afresh, not at the old sale. Strictly
  -- after: agent_reopen_property sets cycle_at before it puts the stage back, so the starting trigger still sees the old stage then.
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

-- where a property really is, from its records (the starting trigger and the backfill)
create function public.timeline_real_stage(p_property uuid) returns int language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from public.properties where id = p_property and stage = 'withdrawn' and stage_at > coalesce(cycle_at, '-infinity'::timestamptz)) then 2
    else coalesce((select max(to_stage) from public.timeline_signs(p_property)), 1) end $$;

-- the suggestion for an open timeline: the furthest sign past where it is, or back to Warm when withdrawn; none when Tim said "Not yet"
-- to that same sign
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

-- a template step's day on a stage that has dates (null when the stage has none, and always on Negotiate)
create function public.timeline_step_day(p_stage int, s date, e date, d int, f text) returns date language sql immutable as $$
  select case when p_stage = 6 or d is null then null when coalesce(f, 'start') = 'end' then case when e is null then null else e + d end
    when s is null then null else s + d end $$;

-- start a timeline for a property's current round, at the stage it is really at (once: an open one is returned as it is)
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
  -- the dates of what has really happened, from the records (Capture from the lead or the file itself; the rest from each first sign)
  d := timeline_nzday(greatest(coalesce((select min(l.created_at) from public.leads l where l.property_id = p_property and l.kind = 'seller' and l.created_at >= ca), p.created_at), case when p.cycle_at is null then '-infinity'::timestamptz else p.cycle_at end));
  update public.timeline_stages set starts_on = d, start_confirmed = true where timeline_id = tid and stage = 1;
  for s in select x.to_stage, min(x.at) as sat from public.timeline_signs(p_property) x where x.to_stage <= st and x.to_stage <> 6 group by x.to_stage order by x.to_stage loop
    update public.timeline_stages set starts_on = greatest(timeline_nzday(s.sat), coalesce((select max(starts_on) from public.timeline_stages where timeline_id = tid and stage < s.to_stage), timeline_nzday(s.sat))), start_confirmed = true
      where timeline_id = tid and stage = s.to_stage;
  end loop;
  if st = 2 and p.stage = 'withdrawn' and p.stage_at > ca then update public.timeline_stages set starts_on = timeline_nzday(p.stage_at), start_confirmed = true where timeline_id = tid and stage = 2; end if;
  if st not in (1, 6) then update public.timeline_stages set starts_on = coalesce(starts_on, timeline_today()), start_confirmed = true where timeline_id = tid and stage = st; end if;
  -- each stage that has passed ends where the next dated one starts
  update public.timeline_stages a set ends_on = (select min(b.starts_on) from public.timeline_stages b where b.timeline_id = tid and b.stage > a.stage and b.stage <= st and b.starts_on is not null),
      end_confirmed = true
    where a.timeline_id = tid and a.stage < st and a.stage <> 6 and a.starts_on is not null
      and exists (select 1 from public.timeline_stages b where b.timeline_id = tid and b.stage > a.stage and b.stage <= st and b.starts_on is not null);
  return tid;
end $$;

-- the triggers that start one: a property file (not a profile-only place), a seller lead on a place, a place that becomes a file; and a new
-- round of owners (cycle_at changed) closes the old timeline, kept read only, and starts a fresh one. Each catches its own errors and
-- records them in shared_record_log, so a slip here never stops a lead, a file or a reopening.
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

-- a timeline as Tim's screens read it (one call: the timeline, its nine stages, steps, method runs, segments, comments, the suggestion,
-- the earlier rounds, the signed schedule there is to start from, and whether an offer is accepted)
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

-- the open timeline, locked for a change by Tim; a closed one is refused in plain words
create function public.timeline_take(p_timeline uuid) returns public.property_timelines language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  select * into t from public.property_timelines where id = p_timeline for update;
  if not found then raise exception 'That timeline isn''t here'; end if;
  if t.closed_at is not null then raise exception 'This timeline is from an earlier round of owners, so it is kept as it was'; end if;
  return t;
end $$;

-- date a stage's template steps from its bar, after its start or end changed: each step from a template that Tim hasn't ticked or changed
-- takes its day from the start or the end again (a stretched end takes the end-counted steps with it). A step's date moves only because the
-- date it counts from really changed (p_start, p_end: which of the two did), or because the home really went back: leaving Campaign ends it
-- that day and leaves its steps where they were, so a save that changes no date never puts them on that end. Until Negotiate, a step with
-- no date yet takes its day whenever either changed or the stage is entered (a Campaign step put in after the campaign stopped). A stage with no start (or no end,
-- for the steps counted from the end) leaves them with no date: a grey ghost carries none. A Campaign step put in after the campaign
-- stopped (after_campaign) takes only a day still to come while the home is at Negotiate or later: today or earlier, it never happened.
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

-- a bar moved by p_days: Tim's own steps and the ones he changed move with it (template steps take their day from the bar instead)
create function public.timeline_shift_steps(p_timeline uuid, p_stage int, p_days int) returns void language sql security definer set search_path = public as $$
  update public.timeline_steps set on_date = on_date + p_days
    where timeline_id = p_timeline and stage = p_stage and coalesce(p_days, 0) <> 0 and on_date is not null and done_at is null and (tpl_day is null or edited) $$;

-- Campaign's dates changed. The running method takes Campaign's start (or loses it with Campaign's) when it had none or sat on the old
-- start. A proposed finish date that sat on the end follows it; when the end is cleared ("No date yet", a grey ghost), a proposed
-- finish date goes too; when the end had no date and now has one, a run from a template with a deadline, auction, tender or timed sale
-- and no finish date takes one from the template (its day, counted from the start or the end, and its time), as timeline_segment_put
-- does. A specified or agreed finish date is never touched. From Negotiate on, Campaign's end can be only the day the campaign stopped, so
-- no finish is worked out from it that lands today (or before it): the seller would read a sale planned for this morning, or not, by the
-- hour. A finish worked out for a campaign that ended on an earlier day is Tim's record and stays. p_stage: the stage a move is going
-- to (the timeline still holds the one it leaves); a jump over a Campaign that had started ends it today and leaves its finish as it was,
-- as an ordinary move to Negotiate does.
create function public.timeline_follow_finish(p_timeline uuid, p_old date, p_new date, p_old_start date default null, p_stage int default null) returns void language plpgsql security definer set search_path = public as $$
declare c public.timeline_stages; m public.timeline_methods; g public.timeline_templates; d int; tm text; fin timestamptz; td date := public.timeline_today(); st int;
begin
  select * into c from public.timeline_stages where timeline_id = p_timeline and stage = 5;
  -- never on or before the day an earlier run ended (timeline_run_start), so no two runs overlap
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
    -- a proposed finish never comes before the run started
    if fin is not null and m.starts_on is not null and timeline_nzday(fin) < m.starts_on then fin := null; end if;
    st := coalesce(p_stage, (select stage from public.property_timelines where id = p_timeline));
    if fin is not null and st >= 6 and timeline_nzday(fin) <= td and td in (p_new, timeline_nzday(fin)) then fin := null; end if;
    if fin is not null then update public.timeline_methods set finish_at = fin, finish_basis = 'proposed' where id = m.id; end if;
  end if;
end $$;

-- a template's open sale method comes off (a swap, a segment taken off, Clear all steps, the signed schedule; p_segment null: whichever
-- template it came from). Whether it has really run is judged from the run itself, not where the home is now (a back move leaves the
-- stage below Campaign): it started before today, and Campaign really started (the home is at Campaign or later, or Campaign's start is
-- confirmed on or before today). A back move below Campaign ends every run that started before that day and plans again one that only
-- started that day, so an open run below Campaign that started before today has not run unless Campaign's start is confirmed (a mis-tap
-- into Campaign, undone the same day, is not taken as a run the next day). One that has really run stays on
-- the line as it ran (Tim's rule 8): from Conditions on (the home sold on it) it is only untied from the template; before that it is
-- ended on its finish day or today, whichever is first, never before it started, marked as changed, and a proposed finish still to come
-- goes with it. One that hasn't run is deleted. A run with a finish date Tim specified or agreed is never touched here.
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

-- a run's start: never on or before the day an earlier run ended (as "What next" starts the next one the day after); a new run that
-- follows one that ended (p_new: a template, a method chosen, the signed schedule) is chosen today, so it never starts before today
create function public.timeline_run_start(p_timeline uuid, p_day date, p_new boolean default true) returns date language sql stable security definer set search_path = public as $$
  select case when p_day is null then null else greatest(p_day, e.last_end + 1, case when p_new and e.last_end is not null then public.timeline_today() end) end
    from (select max(ended_on) last_end from public.timeline_methods where timeline_id = p_timeline) e $$;

-- put a segment's steps (and its sale method, when the campaign has none running) on a timeline. From Negotiate on the campaign has
-- stopped, so a Campaign step put in now that would land today or earlier (an "Auction day" counted from an end the move set to today) never
-- happened: it stays on Tim's list with no date. One landing after today keeps its date
create function public.timeline_segment_put(t public.property_timelines, p_key text, p_by text) returns int language plpgsql security definer set search_path = public as $$
declare g public.timeline_templates; s jsonb; st int; n int := 0; sr public.timeline_stages; m text; fin timestamptz; d int; tm text; sd int; so date; dy date; late boolean;
begin
  select * into g from public.timeline_templates where key = p_key and kind = 'segment' and archived_at is null;
  if not found then raise exception 'That template isn''t on your list'; end if;
  if p_key = any (t.segments) then return 0; end if;
  -- the template was checked when saved; read each value through the plain-words checks all the same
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
    -- a new run's proposed finish is still to come and never before the run starts (after a swap at Negotiate the template's day can
    -- already be gone). From Negotiate on, Campaign's end is only the day the campaign stopped, so a finish landing today is not
    -- proposed either, whatever the hour
    so := public.timeline_run_start(t.id, sr.starts_on);
    if fin is not null and (fin <= now() or (t.stage >= 6 and timeline_nzday(fin) <= timeline_today()) or (so is not null and timeline_nzday(fin) < so)) then fin := null; end if;
    insert into public.timeline_methods (timeline_id, position, method, starts_on, finish_at, finish_basis, segment, created_by)
      values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, m, so, fin,
        case when fin is not null then 'proposed' end, p_key, p_by);
  end if;
  update public.property_timelines set segments = segments || p_key where id = t.id;
  return n;
end $$;

-- take a segment off: only the steps that came from it and that Tim hasn't ticked or changed; its method run while it hasn't ended and
-- carries no finish date Tim specified or agreed (such a run stays, no longer tied to the segment)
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

-- a template's steps and method, checked (Settings)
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

-- ── 4. Tim's functions ───────────────────────────────────────────────────────────
create function public.agent_timeline_get(p_property uuid, p_timeline uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_timeline is not null then select * into t from public.property_timelines where id = p_timeline and property_id = p_property;
  else select * into t from public.property_timelines where property_id = p_property and closed_at is null; end if;
  if not found then return null; end if;
  return public.timeline_json(t);
end $$;

-- every open timeline in brief (Needs you, the person page): stage, suggestion and unseen comments; p_properties narrows it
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

-- move a stage, forward or back (back needs a reason); every move is written to property_events with from, to, reason and who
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
  -- going back: the sign that would point straight forward again from where it lands is put aside, as Not yet does, until a new one
  if not fwd then t2 := t; t2.stage := p_to; t2.snoozed := null; sug := public.timeline_suggestion(t2); end if;
  if fwd then
    select * into c0 from public.timeline_stages where timeline_id = t.id and stage = 5;
    -- the stage it left ends today and the new one starts today (Negotiate never takes a date)
    update public.timeline_stages set ends_on = greatest(td, coalesce(starts_on, td)), end_confirmed = true
      where timeline_id = t.id and stage = t.stage and stage <> 6 and (ends_on is null or not end_confirmed or ends_on > td);
    -- a stage jumped over: one that had started ends today; one that never started loses its dates, so nothing behind the stage it is at
    -- stays planned in the future
    update public.timeline_stages set ends_on = td, end_confirmed = true
      where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and starts_on <= td and (ends_on is null or ends_on > td);
    update public.timeline_stages set starts_on = null, ends_on = null, start_confirmed = false, end_confirmed = false
      where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and (starts_on is null or starts_on > td) and (starts_on is not null or ends_on is not null);
    -- the steps of one that never started lose their days with it; those of one that had started stay as they were, as in an ordinary move
    for k in select stage from public.timeline_stages where timeline_id = t.id and stage > t.stage and stage < p_to and stage <> 6 and starts_on is null loop perform public.timeline_date_steps(t.id, k); end loop;
    select ends_on into e0 from public.timeline_stages where timeline_id = t.id and stage = p_to;
    update public.timeline_stages set starts_on = td, start_confirmed = true, ends_on = case when ends_on < td then null else ends_on end
      where timeline_id = t.id and stage = p_to and p_to <> 6 returning ends_on into e1;
    -- the stage it enters starts today, so its template steps take their days from that, and those counted from its end only when an end gone
    -- by was cleared (the stage it left keeps its steps as they were)
    if p_to <> 6 then perform public.timeline_date_steps(t.id, p_to, true, e1 is distinct from e0); end if;
    -- Campaign's dates changed on the way into it or over it: the sale method follows them as a drag would. Leaving Campaign (for
    -- Negotiate, often before the deadline) never moves the method: its finish date stays where it was set
    select * into c1 from public.timeline_stages where timeline_id = t.id and stage = 5;
    if t.stage < 5 and (c1.starts_on is distinct from c0.starts_on or c1.ends_on is distinct from c0.ends_on) then
      perform public.timeline_follow_finish(t.id, c0.ends_on, c1.ends_on, c0.starts_on, p_to);
    end if;
    -- a jump over Campaign: a template's run that never started and that Tim hasn't touched (no start, no finish he set) comes off, so the
    -- seller sees no method "running" that never ran
    if t.stage < 5 and p_to > 5 then
      delete from public.timeline_methods where timeline_id = t.id and ended_on is null and segment is not null and starts_on is null
        and finish_basis is distinct from 'specified' and finish_basis is distinct from 'agreed';
    end if;
    if p_to = 5 then
      -- the campaign runs from today: a method planned to start later starts now, and a pause still ahead ends today (Tim's move says
      -- the home is back on the market); a proposed finish date already gone by is not shown as one to come: it is worked out again from
      -- its template when Campaign has an end, or cleared
      update public.timeline_methods x set starts_on = public.timeline_run_start(t.id, td, false),
          pause_until = case when x.pause_until is null or x.pause_until <= td then x.pause_until
            when exists (select 1 from public.timeline_methods e where e.timeline_id = t.id and e.ended_on >= td) then null else td end
        where x.timeline_id = t.id and x.ended_on is null and x.starts_on > td;
      update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = t.id and ended_on is null and finish_basis = 'proposed' and finish_at < now();
      if c1.ends_on is not null then perform public.timeline_follow_finish(t.id, null, c1.ends_on); end if;
      update public.timeline_methods set finish_at = null, finish_basis = null where timeline_id = t.id and ended_on is null and finish_basis = 'proposed' and finish_at < now();
    end if;
  else
    -- a back move from Campaign or later to below it (withdrawn, back to Warm): a run that has been running since before today stops
    -- today (on its finish day if that came first), so it stays on the line as it ran, marked as changed and untied from its template; a
    -- proposed finish still to come goes. A run that only started today (a mis-tap into Campaign, undone the same day) keeps today as
    -- its start, its template and its finish ("No date yet" clears the start, below). A run planned to start later, or with no start, is
    -- left as planned
    if t.stage >= 5 and p_to < 5 then
      update public.timeline_methods set ended_on = greatest(starts_on, least(coalesce(timeline_nzday(finish_at), td), td)), ended_how = 'changed', segment = null,
          finish_at = case when finish_basis = 'proposed' and finish_at > now() then null else finish_at end,
          finish_basis = case when finish_basis = 'proposed' and finish_at > now() then null else finish_basis end
        where timeline_id = t.id and ended_on is null and starts_on < td;
    end if;
    -- the stages after it become estimates again; the one it goes back to runs on, from today if it had no start (a stage jumped over
    -- lost its dates), so the seller reads it as where the home is now and Tim's Gantt shows its bar (Negotiate never takes a date)
    update public.timeline_stages set start_confirmed = false, end_confirmed = false where timeline_id = t.id and stage > p_to;
    select starts_on is null and p_to <> 6 into nostart from public.timeline_stages where timeline_id = t.id and stage = p_to;
    update public.timeline_stages set ends_on = null, end_confirmed = false, starts_on = case when nostart then td else starts_on end,
        start_confirmed = start_confirmed or coalesce(nostart, false)
      where timeline_id = t.id and stage = p_to;
    -- back to Campaign or earlier: the campaign is to run (again), so the Campaign steps a template put in after it stopped are ordinary
    -- steps from here. Back onto Campaign they take their days now; back below it, when Campaign is dated or entered
    if t.stage >= 6 and p_to <= 5 then
      update public.timeline_steps x set after_campaign = false,
          on_date = case when p_to = 5 and x.done_at is null and x.tpl_day is not null and not x.edited then timeline_step_day(5, s.starts_on, s.ends_on, x.tpl_day, x.tpl_from) else x.on_date end
        from public.timeline_stages s where x.timeline_id = t.id and x.after_campaign and s.timeline_id = t.id and s.stage = 5;
    end if;
    if nostart then perform public.timeline_date_steps(t.id, p_to); end if;
    -- back onto Campaign, dated just now: a running method with no start (a jump over Campaign cleared both) takes Campaign's, so a later
    -- withdrawal ends it as it ran
    if nostart and p_to = 5 then perform public.timeline_follow_finish(t.id, null, null, null); end if;
    -- "No date yet" (rule 12): a stage after it that only started today (a mis-tap, undone the same day) hasn't really happened, so it is a
    -- dateless grey ghost again, its template steps with it; back below Campaign, a run that only started today loses its start and keeps
    -- its template and finish. Back to Conditions or Negotiate, Conditions and Settle keep an end today or still to come, as an estimate,
    -- and the steps counted from it. At Negotiate that is Tim's record only (an offer may have fallen over): vendor_timeline_read shows the
    -- seller no such date until the home is at Conditions again. An end that is today on a stage already left is the day the move out of it
    -- put there, not a settlement day, so it goes. A stage that started before today keeps its dates, Tim's record of what ran
    -- (vendor_timeline_read shows the seller no such date). A timeline with a date is left as above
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

-- "Not yet": the suggestion is put aside until a new sign
create function public.agent_timeline_snooze(p_timeline uuid, p_sign text) returns void language plpgsql security definer set search_path = public as $$
declare t public.property_timelines;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  if p_sign is null or length(p_sign) not between 3 and 200 then raise exception 'That sign doesn''t look right'; end if;
  update public.property_timelines set snoozed = p_sign where id = t.id;
end $$;

-- one stage's dates, confirmations, note and "Hide from seller"; the template steps take their days from a date that changed; shift_steps
-- moves Tim's own and changed steps by as many days as the start moved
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

-- many stages at once (plan from a date, drag and stretch, undo): [{stage, starts_on, ends_on, shift}], and the target
-- {kind none|sold|settled, date, open_ended}. A changed date becomes an estimate. A stretched Campaign end carries a proposed finish
-- date that sat on it, and a cleared one clears a proposed finish date. Template steps take their days from the dates that changed.
-- Undo puts back exactly what was there, or is refused. The bars alone can't do it (a finish that didn't sit on the campaign's end before
-- the drag may sit on it after; once the home has left Campaign its steps no longer sit on its end), so Undo sends with each stage what
-- there was before: steps: [{id, on_date}], the template steps' days; start_confirmed and end_confirmed, the two ticks; on Campaign,
-- method: {id, starts_on, finish_at}, the running method; and stage_at, when the home got to the stage it was at: an Undo from before a
-- stage move is refused (it could give the stage the home is at now a start still to come).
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
    -- Tim's own and changed steps move by the shift; the template steps take their days from the bar again (the start or the end, whichever
    -- changed), and lose them when the bar has none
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
    -- Undo: the running method as it was, put back last. Only a run on this home that is still running; a finish date Tim has specified or
    -- agreed since stays (a run that had one already gets only its start back), and a sale with no finish date is never given one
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

-- a step: add, edit (title, day, time, stage, hidden), tick or untick, remove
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

-- the campaign's sale method: set the running one; or end it with no sale and start the next, straight away or after a pause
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
    -- never on or before the day an earlier run ended, so no two runs overlap; a new run after one that ended starts today at the earliest
    so := public.timeline_run_start(t.id, so, cur.id is null);
    if cur.id is not null then
      -- another method, or a finish date Tim specified or agreed, is no longer the segment's: taking the segment off then leaves it on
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
    -- a run ends on its finish day or today, whichever is first, and never before it started; one that hasn't started yet is changed, not ended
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

-- a segment on or off this home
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

-- a whole-home template: its segments go on (a segment of another template that isn't in this one comes off, keeping Tim's own, ticked
-- and changed steps)
create function public.agent_timeline_whole(p_timeline uuid, p_key text) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; g public.timeline_templates; k text; me text := public.timeline_me(); n int := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  select * into g from public.timeline_templates where key = p_key and kind = 'whole' and archived_at is null;
  if not found then raise exception 'That template isn''t on your list'; end if;
  -- the method the template it replaces brought itself (a section's priced sale) comes off (ended as it ran when it has really run),
  -- unless Tim specified or agreed a finish date for it
  if t.template_key is not null then perform public.timeline_run_off(t.id, t.template_key); end if;
  foreach k in array t.segments loop
    if not (k = any (g.parts)) and k <> 'signed_schedule' then perform public.timeline_segment_off(t.id, k); end if;
  end loop;
  foreach k in array g.parts loop
    select * into t from public.property_timelines where id = t.id;
    if exists (select 1 from public.timeline_templates where key = k and kind = 'segment' and archived_at is null) then n := n + public.timeline_segment_put(t, k, me); end if;
  end loop;
  -- a whole template's own method (a section: priced) when the campaign has none running, tied to the template so a swap or Clear all
  -- steps takes it off again
  if g.method ? 'method' and g.method->>'method' in ('priced', 'negotiation') and not exists (select 1 from public.timeline_methods where timeline_id = t.id and ended_on is null) then
    insert into public.timeline_methods (timeline_id, position, method, starts_on, segment, created_by)
      values (t.id, coalesce((select max(position) from public.timeline_methods where timeline_id = t.id), 0) + 1, g.method->>'method',
        public.timeline_run_start(t.id, (select starts_on from public.timeline_stages where timeline_id = t.id and stage = 5)), p_key, me);
  end if;
  update public.property_timelines set template_key = p_key where id = t.id;
  return jsonb_build_object('ok', true, 'steps', n);
end $$;

-- "Clear all steps": every step that came from a template and that Tim hasn't ticked or changed; his own steps stay, and so does a
-- running method with a finish date he specified or agreed
create function public.agent_timeline_clear_steps(p_timeline uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.property_timelines; n int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  t := public.timeline_take(p_timeline);
  delete from public.timeline_steps where timeline_id = t.id and segment is not null and done_at is null and not edited;
  get diagnostics n = row_count;
  -- a running method with a finish date Tim specified or agreed stays (no longer tied to a template); the template's own run comes off
  -- (ended as it ran when it has really run, timeline_run_off)
  update public.timeline_methods set segment = null where timeline_id = t.id and segment is not null and ended_on is null and finish_basis in ('specified', 'agreed');
  perform public.timeline_run_off(t.id, null);
  update public.property_timelines set segments = '{}', template_key = null where id = t.id;
  return jsonb_build_object('ok', true, 'steps', n);
end $$;

-- "Start from the signed schedule": the newest countersigned agreement's campaign schedule (Schedule 7) copied in as the working plan.
-- The agreement is only read, never written. List runs from its pre-listing period to the marketing period; Campaign from the marketing
-- period to its last key date; each key date becomes a Campaign step; a deadline, auction, tender or timed sale named in the agreement
-- becomes the running method, its finish taken from the key date that names it, as agreed.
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
  -- the template's own campaign steps make way (ticked or changed ones stay); the schedule's key dates come in once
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
    -- a template's own run makes way (ended as it ran, if it has run); the schedule's own run, from an earlier start, is updated below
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
  -- a template with none of its steps left here (and no method running from it) is no longer on this home, so the Templates list can
  -- offer it again
  update public.property_timelines x set segments = coalesce((select array_agg(k order by o) from unnest(x.segments) with ordinality as u(k, o)
      where k = 'signed_schedule' or exists (select 1 from public.timeline_steps s where s.timeline_id = x.id and s.segment = u.k)
        or exists (select 1 from public.timeline_methods m where m.timeline_id = x.id and m.segment = u.k and m.ended_on is null)), '{}')
    where x.id = t.id;
  return jsonb_build_object('ok', true, 'steps', n, 'agreement', a.ref);
end $$;

-- Tim has read these comments (and the email notice that went with each)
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

-- Settings: a template on Tim's list (new when p_key is null; its key made from the name), or archived and back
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
    -- signed_schedule marks the steps and run copied from the signed schedule, so a template never takes it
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

-- ── 5. The seller's functions ──────────────────────────────────────────────────────
-- their timeline, Appraise to Settle only: no Capture, Warm or Re-circle, no notes, nothing Tim hid, no date on Negotiate, and Conditions
-- and Settlement dates only once an offer is accepted and the home is at Conditions or later: an accepted offer's record is never changed or
-- withdrawn, so after one falls over and the home goes back to Negotiate or Campaign, its dates are not shown. A grey ghost (a stage not reached, with no start and no end) shows its steps with no
-- date, even Tim's own or changed ones that kept theirs. With "No date yet" (rule 12), a stage after where the home is whose unconfirmed
-- date has gone by (it ran before a withdrawal) reads as a grey ghost too: never "from around" a day already past. Its dates stay stored.
-- At Conditions with an accepted offer, a Settle whose unconfirmed start has gone by loses only that start, and the day of any step not
-- done that has gone by: an end today or still to come (the settlement date) and the other steps' days stay. A step with no date shows no time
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

-- the homes whose timeline this person may see
create function public.vendor_timelines_mine() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('property_id', p.id, 'address', p.address) order by p.address), '[]'::jsonb)
  from public.properties p join public.property_timelines t on t.property_id = p.id and t.closed_at is null
  where auth.uid() is not null and public.timeline_party(p.id) $$;

-- a seller's comment: kept for Tim (property file and Needs you), and sent on to him through "Send a message" (038's contact_send, which
-- notify's existing "contact" email reads) so he is emailed; when that is refused (five messages a day), the comment is still kept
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

-- ── 6. Grants ──────────────────────────────────────────────────────────────────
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

-- ── 7. The starting templates (Tim's list; he edits them in Settings). Plain NZ English; days count from the stage's start, or its end
-- ("from": "end"). Steps the sellers see speak to them; Tim's own checklist items are hidden from them ("hidden": true). The Sale by
-- deadline steps are today's campaign schedule (PHASE_TEMPLATE in app.js and its default key dates: photos, live, two open homes, the
-- deadline 20 days after going live at 4pm).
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

-- ── 8. Backfill: every property file, and every place with a seller lead, starts at the stage it is really at. Profile-only places
-- someone owns (with no lead) get none, nor do comparables, Sales library homes, homes for sale or Prospecting addresses (not properties).
select public.timeline_start(p.id, 'migration 073') from public.properties p
  where not p.profile_only or exists (select 1 from public.leads l where l.property_id = p.id and l.kind = 'seller')
  order by p.created_at;
