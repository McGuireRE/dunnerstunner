-- 081: Prospecting, the Outreach side (onboarding/PROSPECTING-PLAN.md; Tim, 25 December 2026, 8:34am NZDT, "Build it, all as
-- recommended"). The number is provisional: nothing outside this header and the file's name depends on it. Needs the directory migration
-- (lawyers and agents) before it. Written and tested on the local stand-in only (tests/outreach-rollback.js, tests/outreach-race.js);
-- NOT applied.
--
-- Additive. Four new tables and their functions. No existing table, function, trigger, policy, constraint or grant is replaced or
-- altered, and no stored row changes. Every table starts empty: the real batches and the one-off tracker load come in at go-live and
-- never pass through the repository, which is public. Nothing here emails, texts or sends anything anywhere. Only Tim sees any of it.
--
--   outreach_batches   one walk: a run of letters or a flyer drop. batch_key makes filing the same one again find it.
--   outreach_rows      one address in a batch, in walking order. It makes no property, person, lead or timeline: lead_id and contact_id
--                      are filled only when Tim says so (agent_outreach_next). addr_key is the portal's own address matching
--                      (sales_addr_key: appraisal_addr_parts under it), so "19 B Rb Rd" and "19b Rb Road" are one address.
--   outreach_events    everything that happened to a row, append only (no_change). A row's delivered, came back and later-on dates are
--                      worked out from its events by when each was TAPPED, so ticks may arrive late, twice or out of order.
--   outreach_stops     do not contact. Lifted, never deleted.
--
--   agent_outreach_file(batch)   files a batch (format mre.outreach/1), all of it or none; again, it changes nothing that is there
--   agent_outreach(q, opts)      the batches with their counts, what needs a next step, and the search across every batch
--   agent_outreach_batch(id), agent_outreach_row(id)
--   agent_outreach_mark(p)       ticks, and "mark the rest"
--   agent_outreach_reply(p), agent_outreach_decide(row, p), agent_outreach_next(row, p), agent_outreach_stop(p), agent_outreach_results(kind)
--
-- Lock order, one everywhere: the advisory lock public.outreach (filing, a stop, lifting one: anything that reads or changes who may be
-- written to across batches), then rows in id order, then the leads side's own locks (agent_lead_create and the rest never touch a row
-- here, so they can't wait for one), then batches in id order (outreach_settle). A tick takes no advisory lock, so walking never waits
-- for a batch being filed.

-- ═══════════════ small helpers (internal) ═══════════════
create function public.outreach_uuid(t text) returns uuid language plpgsql immutable set search_path = public as $$
begin return nullif(btrim(t), '')::uuid; exception when others then return null; end $$;
create function public.outreach_date(t text) returns date language plpgsql immutable set search_path = public as $$
begin if coalesce(t, '') !~ '^\d{4}-\d{2}-\d{2}$' then return null; end if; return t::date; exception when others then return null; end $$;
create function public.outreach_today() returns date language sql stable set search_path = public as $$ select (now() at time zone 'Pacific/Auckland')::date $$;
-- when something was tapped, as the phone said; a phone whose clock is fast is held to now
create function public.outreach_at(t text) returns timestamptz language plpgsql stable set search_path = public as $$
declare v timestamptz;
begin
  if coalesce(t, '') !~ '^\d{4}-\d{2}-\d{2}T' then return now(); end if;
  begin v := t::timestamptz; exception when others then return now(); end;
  return least(v, now());
end $$;
-- a company, trust or other body: never made a person, and never split up into people
create function public.outreach_body(t text) returns boolean language sql immutable set search_path = public as $$
  select public.directory_fold(t) ~ '\m(limited|ltd|trust|trusts|trustee|trustees|incorporated|inc|council|society|partnership|church|board|company|corporation|holdings|properties|investments|kainga ora)\M'
$$;
-- the people named on a title, one each: "A and B Example" is A Example and B Example; "Sample and Sons Limited" stays whole
create function public.outreach_people(p jsonb) returns text[] language plpgsql immutable set search_path = public as $$
declare src text[]; s text; c text; w text[]; part text; sur text; got text[] := '{}'; hold text[]; k text;
begin
  if jsonb_typeof(p) = 'array' then src := array(select jsonb_array_elements_text(p)); else src := array[coalesce(p #>> '{}', '')]; end if;
  foreach s in array src loop
    s := regexp_replace(regexp_replace(coalesce(s, ''), '\([^)]*\)', ' ', 'g'), '\s+as\s+(an?\s+|the\s+)?(sole\s+)?(trustee|executor|administrator)s?\y.*$', '', 'i');
    foreach c in array regexp_split_to_array(s, '\s*[;,\n]\s*') loop
      c := btrim(regexp_replace(c, '\s+', ' ', 'g')); c := btrim(regexp_replace(c, '^(and|&)\s+', '', 'i'));
      if c = '' then continue; end if;
      w := regexp_split_to_array(c, '\s+(and|&)\s+', 'i');
      -- a body's own "and" ("Sample and Sons Limited"): kept whole, unless a full name stands before it ("Ann Example and Sample Trustees Limited")
      if array_length(w, 1) > 1 and public.outreach_body(c) and (w[1] !~ '\s' or public.outreach_body(w[1]) or w[array_length(w, 1)] ~* '^(sons?|daughters?|co|company|partners|associates)\y') then w := array[c]; end if;
      hold := '{}';
      foreach part in array w loop
        part := btrim(regexp_replace(btrim(part), '^((mr|mrs|ms|miss|mx|dr|prof|sir|dame|rev)\.?\s+)+', '', 'i'));
        if part = '' then continue; end if;
        if part ~ '\s' then   -- a full name: it lends its surname to the single names before it
          sur := case when public.outreach_body(part) then null else regexp_replace(part, '^.*\s', '') end;
          foreach k in array hold loop got := got || (case when sur is null then k else k || ' ' || sur end); end loop;
          hold := '{}'; got := got || part;
        else hold := hold || part; end if;
      end loop;
      got := got || hold;
    end loop;
  end loop;
  return coalesce((select array_agg(left(q.t, 200) order by q.o) from (select distinct on (public.directory_fold(x.t)) x.t, x.o from unnest(got) with ordinality x(t, o) order by public.directory_fold(x.t), x.o) q), '{}');
end $$;
-- one name is another, by the directory's own rule, and never on one word: a surname alone (or an initial and a surname that isn't
-- written the same) says nothing. Both sides already folded.
create function public.outreach_fits(a text, b text) returns boolean language sql immutable set search_path = public as $$
  select position(' ' in a) > 0 and position(' ' in b) > 0 and public.directory_name_fits(a, b)
$$;
create function public.outreach_folds(p text[]) returns text[] language sql immutable set search_path = public as $$
  select coalesce(array_agg(public.directory_fold(x.t) order by x.o), '{}') from unnest(p) with ordinality x(t, o) where public.directory_fold(x.t) <> ''
$$;
create function public.outreach_any_fits(a text[], b text[]) returns boolean language sql immutable set search_path = public as $$
  select exists (select 1 from unnest(a) x(t), unnest(b) y(t) where public.outreach_fits(x.t, y.t))
$$;
-- the street as it was written, without the number: "2/14 Sample Street, Hilltop" is "Sample Street"
create function public.outreach_street(t text) returns text language sql immutable set search_path = public as $$
  select btrim(split_part(regexp_replace(public.lead_addr(t), '^((flat|unit|apartment|apt|lot)\.?\s*[0-9]+[a-z]?\s*[,/]?\s*)?([0-9]+[a-z]?\s*([/-]\s*[0-9]+[a-z]?)?\s+([a-z]\s+)?)?', '', 'i'), ',', 1))
$$;
-- the address with its suburb, as a lead's address is written
create function public.outreach_full(p_address text, p_suburb text) returns text language sql immutable set search_path = public as $$
  select case when p_suburb = '' or position(public.directory_fold(p_suburb) in public.directory_fold(p_address)) > 0 then p_address else p_address || ', ' || p_suburb end
$$;

-- ═══════════════ the records ═══════════════
create table public.outreach_batches (
  id uuid primary key default gen_random_uuid(),
  batch_key text not null unique check (batch_key ~ '^[A-Za-z0-9._:-]{3,80}$'),
  name text not null check (length(name) between 1 and 120),
  kind text not null check (kind in ('letter', 'flyer')),
  suburb text not null default '' check (length(suburb) <= 120),
  printed_on date,
  finished_at timestamptz,                         -- the last letterbox ticked (worked out by outreach_settle)
  created_at timestamptz not null default now(),
  created_by text not null check (length(created_by) <= 254)
);
create table public.outreach_rows (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.outreach_batches(id),
  walk integer not null,
  address text not null check (length(address) between 3 and 300),
  suburb text not null default '' check (length(suburb) <= 120),
  street text not null default '',
  house_no integer,
  side text not null default '' check (length(side) <= 60),
  addr_key text not null,                          -- sales_addr_key: the portal's own matching
  names text not null default '' check (length(names) <= 500),   -- as on the title
  people text[] not null default '{}',             -- the same, one each
  names_on_letter text not null default '',
  note text not null default '' check (length(note) <= 2000),
  send text not null default 'send' check (send in ('send', 'check', 'left_out')),
  why text not null default '' check (why in ('', 'agent', 'trustee', 'lately', 'stop', 'tim')),
  flags jsonb not null default '[]'::jsonb check (jsonb_typeof(flags) = 'array'),
  send_choice text check (send_choice in ('send', 'leave_out')),
  name_choice text check (name_choice in ('off', 'all')),
  send_at timestamptz not null default now(),      -- when send last changed
  delivered_on date,
  undelivered text not null default '' check (length(undelivered) <= 300),
  came_back_on date,
  replied_at timestamptz,
  how text not null default '',
  said text not null default '' check (said in ('', 'offer', 'later', 'appraisal', 'not_selling', 'stop')),
  phone text not null default '' check (length(phone) <= 40),
  email text not null default '' check (length(email) <= 200),
  appointment_on date, appointment_run_on date, listed_on date, sold_on date,
  outcome text check (outcome in ('lead', 'contact', 'closed')),
  closed_at timestamptz,
  lead_id uuid references public.leads(id) on delete set null,
  contact_id uuid references public.crm_contacts(id) on delete set null,
  hay text generated always as (' ' || public.directory_fold(address || ' ' || suburb || ' ' || names || ' ' || replace(replace(addr_key, '|', ' '), '/', ' '))) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (batch_id, addr_key),
  check ((outcome = 'closed') = (closed_at is not null))
);
create index outreach_rows_addr_idx on public.outreach_rows (addr_key);
create index outreach_rows_batch_idx on public.outreach_rows (batch_id, walk);
create index outreach_rows_lead_idx on public.outreach_rows (lead_id) where lead_id is not null;
create index outreach_rows_contact_idx on public.outreach_rows (contact_id) where contact_id is not null;
create trigger outreach_rows_touch before update on public.outreach_rows for each row execute function public.touch_updated();

create table public.outreach_events (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity,
  row_id uuid not null references public.outreach_rows(id),
  kind text not null check (kind in ('added', 'delivered', 'not_delivered', 'undone', 'came_back', 'called', 'reply', 'appointment_set', 'appointment_run',
    'listed', 'sold', 'lead', 'contact', 'closed', 'reopened', 'decided', 'left_out')),
  at timestamptz not null,                         -- when it was tapped (or, for the tracker's history, the day it happened)
  on_date date,                                    -- the day it is about
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object'),
  client_key text unique check (length(client_key) <= 120),
  by_email text not null check (length(by_email) <= 254),
  created_at timestamptz not null default now()
);
create index outreach_events_row_idx on public.outreach_events (row_id, at, seq);
create trigger outreach_events_keep before update or delete on public.outreach_events for each row execute function public.no_change();

create table public.outreach_stops (
  id uuid primary key default gen_random_uuid(),
  names text not null check (length(names) between 1 and 500),
  folds text[] not null check (cardinality(folds) >= 1),
  address text not null default '' check (length(address) <= 300),
  addr_key text,
  contact_id uuid references public.crm_contacts(id) on delete set null,
  row_id uuid references public.outreach_rows(id),
  why text not null default '' check (length(why) <= 1000),
  asked_on date not null,
  created_at timestamptz not null default now(),
  created_by text not null check (length(created_by) <= 254),
  lifted_at timestamptz,
  lifted_by text check (length(lifted_by) <= 254)
);
create unique index outreach_stops_row_idx on public.outreach_stops (row_id, folds) where lifted_at is null;
create index outreach_stops_contact_idx on public.outreach_stops (contact_id) where lifted_at is null;
create trigger outreach_stops_keep before delete on public.outreach_stops for each row execute function public.no_change();

do $$ declare t text; begin
  foreach t in array array['outreach_batches', 'outreach_rows', 'outreach_events', 'outreach_stops'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from public, anon, authenticated, service_role', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

-- ═══════════════ working things out (internal) ═══════════════
create function public.outreach_by() returns text language sql stable set search_path = public as $$ select left(coalesce(auth.jwt()->>'email', ''), 254) $$;
create function public.outreach_event(p_row uuid, p_kind text, p_at timestamptz, p_on date, p_data jsonb, p_key text) returns boolean
language plpgsql security definer set search_path = public as $$
declare n bigint;
begin
  insert into public.outreach_events (row_id, kind, at, on_date, data, client_key, by_email) values (p_row, p_kind, least(p_at, now()), p_on, coalesce(p_data, '{}'::jsonb), p_key, public.outreach_by())
  on conflict (client_key) do nothing returning seq into n;
  return n is not null;
end $$;
-- a phone's own key: true when it is already on this row (sent again), false when new; on another row it is refused
create function public.outreach_seen(p_key text, p_row uuid) returns boolean language plpgsql stable set search_path = public as $$
declare r uuid;
begin
  select e.row_id into r from public.outreach_events e where e.client_key = p_key;
  if r is not null and r <> p_row then raise exception 'That tap was already saved on another address'; end if;
  return r is not null;
end $$;
-- send, check or left out, from what was found at filing and what Tim chose. Asked not to be contacted comes before anything else.
create function public.outreach_send(p_flags jsonb, p_send text, p_names text, out send text, out why text) language plpgsql immutable set search_path = public as $$
declare c text[] := array(select f->>'code' from jsonb_array_elements(p_flags) f);
begin
  if exists (select 1 from jsonb_array_elements(p_flags) f where f->>'code' = 'stop' and not coalesce((f->>'ok')::boolean, false)) then send := 'left_out'; why := 'stop'; return; end if;
  why := case when 'agent' = any (c) then 'agent' when 'lately' = any (c) then 'lately' else '' end;
  if p_send = 'leave_out' then send := 'left_out'; why := coalesce(nullif(why, ''), 'tim'); return; end if;
  if why <> '' and p_send is null then send := 'check'; return; end if;
  if 'trustee' = any (c) and p_names is null then send := 'check'; why := 'trustee'; return; end if;
  send := 'send'; why := '';
end $$;
create function public.outreach_send_set(p_row uuid) returns void language sql security definer set search_path = public as $$
  update public.outreach_rows r set send = s.send, why = s.why, send_at = case when r.send <> s.send then now() else r.send_at end,
    names_on_letter = case when r.name_choice = 'off' then coalesce((select string_agg(x.t, ' and ' order by x.o) from unnest(r.people) with ordinality x(t, o)
        where public.directory_fold(x.t) <> all (array(select public.directory_fold(w.t) from jsonb_array_elements(r.flags) f, jsonb_array_elements_text(f->'who') w(t) where f->>'code' = 'trustee'))), r.names) else r.names end
    from public.outreach_rows q, public.outreach_send(q.flags, q.send_choice, q.name_choice) s where q.id = p_row and r.id = q.id
$$;
-- a row's ticks, worked out again from its events in the order they were tapped: the newest wins, whenever it arrived
create function public.outreach_fold_row(p_row uuid) returns void language plpgsql security definer set search_path = public as $$
declare e record; d date; u text := ''; b date; m jsonb;
begin
  for e in select x.kind, x.on_date, x.data from public.outreach_events x where x.row_id = p_row and x.kind in ('delivered', 'not_delivered', 'undone', 'came_back') order by x.at, x.seq loop
    if e.kind = 'delivered' then d := e.on_date; u := ''; b := null;
    elsif e.kind = 'not_delivered' then d := null; u := coalesce(nullif(e.data->>'why', ''), 'Couldn''t deliver'); b := null;
    elsif e.kind = 'undone' then d := null; u := ''; b := null;
    else b := e.on_date; end if;
  end loop;
  select coalesce(jsonb_object_agg(q.kind, q.on_date), '{}'::jsonb) into m from (select distinct on (x.kind) x.kind, case when coalesce((x.data->>'off')::boolean, false) then null else x.on_date end on_date
    from public.outreach_events x where x.row_id = p_row and x.kind in ('appointment_set', 'appointment_run', 'listed', 'sold') order by x.kind, x.at desc, x.seq desc) q;
  update public.outreach_rows set delivered_on = d, undelivered = u, came_back_on = b, appointment_on = (m->>'appointment_set')::date, appointment_run_on = (m->>'appointment_run')::date,
    listed_on = (m->>'listed')::date, sold_on = (m->>'sold')::date where id = p_row;
end $$;
-- still to walk
create function public.outreach_to_walk(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select r.send = 'send' and r.delivered_on is null and r.undelivered = '' and r.came_back_on is null and r.outcome is null
$$;
-- a reply Tim hasn't said what to do with
create function public.outreach_needs_next(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select r.replied_at is not null and r.outcome is null
$$;
-- a batch is finished once nothing is left to walk or to check (always the last lock taken, in id order)
create function public.outreach_settle(p_batches uuid[]) returns void language plpgsql security definer set search_path = public as $$
declare b uuid; fin boolean;
begin
  for b in select distinct x from unnest(p_batches) x where x is not null order by x loop
    perform 1 from public.outreach_batches where id = b for no key update;
    select count(*) filter (where r.send <> 'left_out') > 0 and count(*) filter (where public.outreach_to_walk(r) or (r.send = 'check' and r.delivered_on is null and r.outcome is null)) = 0 into fin from public.outreach_rows r where r.batch_id = b;
    update public.outreach_batches set finished_at = case when fin then coalesce(finished_at, now()) end where id = b and (finished_at is not null) is distinct from fin;
  end loop;
end $$;
-- a stop holds for that person everywhere: every letter not yet delivered with a name that fits is left out, and one at that very address
-- with no name on it. "here" says it is the same address. Called with the advisory lock held.
create function public.outreach_stop_hit(s public.outreach_stops, p_people text[], p_key text) returns boolean language sql immutable set search_path = public as $$
  select public.outreach_any_fits(public.outreach_folds(p_people), s.folds)
    or (p_key is not distinct from s.addr_key and (cardinality(p_people) = 0 or public.outreach_folds(p_people) && s.folds))
$$;
create function public.outreach_stop_flag(s public.outreach_stops, p_key text) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('code', 'stop', 'stop', s.id, 'who', jsonb_build_array(s.names), 'on', s.asked_on, 'here', p_key is not distinct from s.addr_key)
$$;
create function public.outreach_stop_apply(p_stop uuid) returns uuid[] language plpgsql security definer set search_path = public as $$
declare s public.outreach_stops; r public.outreach_rows; ids uuid[]; bs uuid[] := '{}';
begin
  select * into s from public.outreach_stops where id = p_stop;
  ids := array(select x.id from public.outreach_rows x where x.delivered_on is null and x.undelivered = '' and x.outcome is null and x.id is distinct from s.row_id and public.outreach_stop_hit(s, x.people, x.addr_key));
  for r in select x.* from public.outreach_rows x where x.id = any (ids) order by x.id for update loop
    if r.delivered_on is not null or r.outcome is not null or r.flags @> jsonb_build_array(jsonb_build_object('stop', s.id)) then continue; end if;
    update public.outreach_rows set flags = flags || public.outreach_stop_flag(s, r.addr_key) where id = r.id;
    perform public.outreach_send_set(r.id); perform public.outreach_event(r.id, 'left_out', now(), public.outreach_today(), jsonb_build_object('why', 'stop', 'who', s.names), null);
    bs := bs || r.batch_id;
  end loop;
  return bs;
end $$;
-- a stop put on (the same names from the same row once only)
create function public.outreach_stop_put(p_names text, p_people text[], p_address text, p_key text, p_contact uuid, p_row uuid, p_why text, p_on date) returns uuid
language plpgsql security definer set search_path = public as $$
declare f text[] := array(select distinct x from unnest(public.outreach_folds(p_people)) x order by x); sid uuid;
begin
  if cardinality(f) = 0 then f := array[public.directory_fold(p_names)]; end if;
  select s.id into sid from public.outreach_stops s where s.lifted_at is null and s.folds = f and s.addr_key is not distinct from p_key and s.contact_id is not distinct from coalesce(p_contact, s.contact_id) limit 1;
  if sid is not null then return sid; end if;
  insert into public.outreach_stops (names, folds, address, addr_key, contact_id, row_id, why, asked_on, created_by)
  values (p_names, f, p_address, p_key, p_contact, p_row, p_why, coalesce(p_on, public.outreach_today()), public.outreach_by()) returning id into sid;
  return sid;
end $$;

-- ═══════════════ filing a batch ═══════════════
create function public.outreach_said_ok(t text) returns boolean language sql immutable set search_path = public as $$ select t in ('offer', 'later', 'appraisal', 'not_selling', 'came_back', 'stop') $$;
create function public.agent_outreach_file(p_batch jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare bk text; nm text; k text; sb text; pr date; b public.outreach_batches; again boolean := false; skipped jsonb := '[]'::jsonb; x jsonb; h jsonb; n int := 0; todo jsonb := '[]'::jsonb; seen jsonb := '{}'::jsonb;
  ad text; rsb text; ky text; nms text; ppl text[]; sd text; nt text; w int; e text; same int := 0; added int := 0; sps uuid[] := '{}'; s uuid; bs uuid[] := '{}';
  rec record; fl jsonb; rid uuid; parts jsonb; d date; hon date; hsaid text; hhow text; bad text; f text; td date := public.outreach_today(); hist boolean; t0 timestamptz;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p_batch) is distinct from 'object' or p_batch->>'format' is distinct from 'mre.outreach/1' then raise exception 'That isn''t an outreach batch (format mre.outreach/1)'; end if;
  bk := btrim(coalesce(p_batch->>'batch', '')); nm := public.lead_text(p_batch, 'name', 120); k := coalesce(p_batch->>'kind', ''); sb := public.lead_text(p_batch, 'suburb', 120);
  if bk !~ '^[A-Za-z0-9._:-]{3,80}$' then raise exception 'The batch needs its key (3 to 80 letters, numbers, dots or dashes)'; end if;
  if nm = '' then raise exception 'Name the batch'; end if;
  if k not in ('letter', 'flyer') then raise exception 'Say whether it is a letter or a flyer batch'; end if;
  if coalesce(p_batch->>'printed_on', '') <> '' then pr := public.outreach_date(p_batch->>'printed_on'); if pr is null or pr > td + 31 then raise exception 'Check the printed date'; end if; end if;
  if jsonb_typeof(p_batch->'rows') is distinct from 'array' or jsonb_array_length(p_batch->'rows') = 0 then raise exception 'The batch has no addresses'; end if;
  if jsonb_array_length(p_batch->'rows') > 1000 then raise exception 'At most 1,000 addresses in one batch'; end if;
  perform pg_advisory_xact_lock(hashtext('public.outreach'));
  select * into b from public.outreach_batches where batch_key = bk;
  if b.id is not null then
    again := true;
    if b.kind <> k then raise exception 'A batch with that key is here already as %, not %', case b.kind when 'letter' then 'letters' else 'a flyer drop' end, case k when 'letter' then 'letters' else 'a flyer drop' end; end if;
  else
    insert into public.outreach_batches (batch_key, name, kind, suburb, printed_on, created_by) values (bk, nm, k, sb, pr, public.outreach_by()) returning * into b;
  end if;

  -- each row read and checked; one that can't be filed is named with why, and the rest go on
  for x in select e2 from jsonb_array_elements(p_batch->'rows') with ordinality q(e2, o) order by q.o loop
    n := n + 1; bad := null;
    if jsonb_typeof(x) <> 'object' then skipped := skipped || jsonb_build_object('n', n, 'address', '', 'why', 'Not an address'); continue; end if;
    begin
      ad := public.lead_addr(public.lead_text(x, 'address', 300)); rsb := coalesce(nullif(public.lead_text(x, 'suburb', 120), ''), sb); sd := public.lead_text(x, 'side', 60); nt := public.lead_text(x, 'note', 2000);
      ppl := public.outreach_people(x->'names');
      nms := btrim(regexp_replace(case when jsonb_typeof(x->'names') = 'array' then array_to_string(array(select jsonb_array_elements_text(x->'names')), ', ') else coalesce(x->>'names', '') end, '\s+', ' ', 'g'));
    exception when raise_exception then bad := sqlerrm; end;
    ky := case when bad is null and length(ad) >= 3 then public.sales_addr_key(ad, rsb) end;
    h := case when jsonb_typeof(x->'history') = 'object' then x->'history' end;
    if bad is not null then null;
    elsif length(ad) < 3 then bad := 'No address';
    elsif ky is null then bad := 'The street or suburb is missing';
    elsif length(nms) > 500 then bad := 'The names are too long';
    elsif seen ? ky then bad := 'The same address as row ' || (seen->>ky);
    elsif h is not null then
      foreach f in array array['delivered_on', 'came_back_on', 'called_on', 'replied_on', 'appointment_set_on', 'appointment_run_on', 'listed_on', 'sold_on', 'closed_on'] loop
        if coalesce(h->>f, '') <> '' and (public.outreach_date(h->>f) is null or (f <> 'appointment_set_on' and public.outreach_date(h->>f) > td)) then bad := 'Check the date in ' || f; end if;
      end loop;
      if coalesce(h->>'said', '') <> '' and not public.outreach_said_ok(h->>'said') then bad := 'What they said isn''t one of the choices: ' || left(h->>'said', 60); end if;
      if coalesce(h->>'how', '') not in ('', 'called', 'texted', 'emailed', 'in_person') then bad := 'How they replied isn''t one of the choices: ' || left(h->>'how', 60); end if;
      if length(coalesce(h->>'phone', '')) > 40 or length(coalesce(h->>'email', '')) > 200 or length(coalesce(h->>'note', '')) > 4000 or length(coalesce(h->>'not_delivered', '')) > 300 then bad := 'Something in its history is too long'; end if;
    end if;
    if bad is not null then skipped := skipped || jsonb_build_object('n', n, 'address', left(coalesce(x->>'address', ''), 300), 'why', bad); continue; end if;
    seen := seen || jsonb_build_object(ky, n);
    if exists (select 1 from public.outreach_rows r where r.batch_id = b.id and r.addr_key = ky) then same := same + 1; continue; end if;   -- filed before: nothing about it changes
    w := case when coalesce(x->>'walk', '') ~ '^[0-9]{1,6}$' then (x->>'walk')::int else n end;
    todo := todo || jsonb_build_object('n', n, 'walk', w, 'address', ad, 'suburb', rsb, 'side', sd, 'key', ky, 'names', nms, 'people', to_jsonb(ppl), 'note', nt, 'history', h);
  end loop;
  if jsonb_array_length(todo) = 0 and same = 0 then raise exception 'None of those addresses could be filed: %', skipped->0->>'why'; end if;

  -- everyone named, held against the lists in one go. People already delivered to are never screened.
  for rec in
    with r as materialized (select (t->>'n')::int n, t, coalesce(t->'history'->>'delivered_on', '') <> '' hist, array(select jsonb_array_elements_text(t->'people')) ppl from jsonb_array_elements(todo) t),
    who as materialized (select r.n, p.t nm, public.directory_fold(p.t) fo from r, unnest(r.ppl) p(t) where not r.hist),
    wd as materialized (select distinct who.fo, w.t from who, unnest(string_to_array(who.fo, ' ')) w(t) where position(' ' in who.fo) > 0),
    ag as materialized (select public.directory_fold(l.name) fo, min(l.agency) agency from public.directory_licensees_read() l where not l.own group by 1),
    lw as materialized (select distinct public.directory_fold(l.name) fo from public.directory_lawyers_read() l),
    agh as materialized (select q.fo, min(q.agency) agency from (select wd.fo, ag.fo ao, ag.agency from ag, unnest(string_to_array(ag.fo, ' ')) w(t) join wd on wd.t = w.t group by 1, 2, 3 having count(distinct w.t) >= 2) q where public.outreach_fits(q.fo, q.ao) group by q.fo),
    lwh as materialized (select distinct q.fo from (select wd.fo, lw.fo lo from lw, unnest(string_to_array(lw.fo, ' ')) w(t) join wd on wd.t = w.t group by 1, 2 having count(distinct w.t) >= 2) q where public.outreach_fits(q.fo, q.lo)),
    st as materialized (select s2 from public.outreach_stops s2 where s2.lifted_at is null)
    select r.n, r.t, r.hist, r.ppl,
      (select jsonb_build_object('code', 'agent', 'who', jsonb_agg(who.nm order by who.nm)) from who join agh on agh.fo = who.fo where who.n = r.n having count(*) > 0) ag,
      case when cardinality(r.ppl) >= 3 then (select jsonb_build_object('code', 'trustee', 'who', jsonb_agg(who.nm order by who.nm), 'others', cardinality(r.ppl) - count(*)) from who join lwh on lwh.fo = who.fo where who.n = r.n having count(*) > 0) end lw,
      case when not r.hist then (select jsonb_agg(public.outreach_stop_flag(st.s2, r.t->>'key') order by (st.s2).asked_on, (st.s2).id) from st where public.outreach_stop_hit(st.s2, r.ppl, r.t->>'key')) end st,
      case when not r.hist and k = 'letter' then (select jsonb_build_object('code', 'lately', 'on', o.delivered_on, 'batch', ob.name) from public.outreach_rows o join public.outreach_batches ob on ob.id = o.batch_id
         where o.addr_key = r.t->>'key' and o.batch_id <> b.id and ob.kind = 'letter' and o.came_back_on is null and o.delivered_on > (td - interval '6 months')::date order by o.delivered_on desc limit 1) end lt
      from r order by r.n
  loop
    x := rec.t; h := case when jsonb_typeof(x->'history') = 'object' then x->'history' end; hist := rec.hist; ad := x->>'address';
    fl := coalesce(rec.st, '[]'::jsonb); foreach parts in array array[rec.ag, rec.lt, rec.lw] loop if parts is not null then fl := fl || jsonb_build_array(parts); end if; end loop;
    parts := public.appraisal_addr_parts(public.sales_addr_fold(ad));
    insert into public.outreach_rows (batch_id, walk, address, suburb, street, house_no, side, addr_key, names, people, names_on_letter, note, flags)
    values (b.id, (x->>'walk')::int, ad, x->>'suburb', public.outreach_street(ad), substring(parts->>'num' from '([0-9]{1,7})[a-z]?$')::int, x->>'side', x->>'key', x->>'names', rec.ppl, x->>'names', x->>'note', fl) returning id into rid;
    perform public.outreach_send_set(rid); added := added + 1;
    t0 := case when h is not null and coalesce(b.printed_on, pr) is not null then (least(coalesce(b.printed_on, pr), td) + time '06:00') at time zone 'Pacific/Auckland' else now() end;
    perform public.outreach_event(rid, 'added', least(t0, now()), least(coalesce(case when h is not null then b.printed_on end, td), td), '{}'::jsonb, null);
    if h is null then continue; end if;
    -- the tracker's history, each on its own day, in the order things happen
    d := public.outreach_date(h->>'delivered_on'); if d is not null then perform public.outreach_event(rid, 'delivered', (d + time '09:00') at time zone 'Pacific/Auckland', d, '{}'::jsonb, null); end if;
    if d is null and coalesce(btrim(h->>'not_delivered'), '') <> '' then perform public.outreach_event(rid, 'not_delivered', now(), td, jsonb_build_object('why', btrim(h->>'not_delivered')), null); end if;
    hsaid := coalesce(h->>'said', ''); hhow := coalesce(h->>'how', ''); hon := coalesce(public.outreach_date(h->>'replied_on'), public.outreach_date(h->>'called_on'), d, b.printed_on, td);
    d := coalesce(public.outreach_date(h->>'came_back_on'), case when hsaid = 'came_back' then hon end); if d is not null then perform public.outreach_event(rid, 'came_back', (d + time '10:00') at time zone 'Pacific/Auckland', d, '{}'::jsonb, null); end if;
    d := public.outreach_date(h->>'called_on'); if d is not null then perform public.outreach_event(rid, 'called', (d + time '11:00') at time zone 'Pacific/Auckland', d, '{}'::jsonb, null); end if;
    if hsaid = 'came_back' then hsaid := ''; hhow := ''; end if;
    if hsaid <> '' or hhow <> '' or coalesce(h->>'replied_on', '') <> '' then
      perform public.outreach_event(rid, 'reply', (hon + time '12:00') at time zone 'Pacific/Auckland', hon, jsonb_strip_nulls(jsonb_build_object('how', nullif(hhow, ''), 'said', nullif(hsaid, ''), 'note', nullif(btrim(h->>'note'), ''),
        'phone', nullif(btrim(h->>'phone'), ''), 'email', nullif(btrim(h->>'email'), ''))), null);
      update public.outreach_rows set replied_at = (hon + time '12:00') at time zone 'Pacific/Auckland', how = hhow, said = hsaid where id = rid;
    end if;
    update public.outreach_rows set phone = coalesce(btrim(h->>'phone'), ''), email = lower(coalesce(btrim(h->>'email'), '')), note = case when coalesce(btrim(h->>'note'), '') <> '' and hsaid = '' and hhow = '' and coalesce(h->>'replied_on', '') = '' then left(concat_ws('. ', nullif(note, ''), btrim(h->>'note')), 2000) else note end where id = rid;
    for f, e in select * from (values ('appointment_set_on', 'appointment_set'), ('appointment_run_on', 'appointment_run'), ('listed_on', 'listed'), ('sold_on', 'sold')) v(a, z) loop
      d := public.outreach_date(h->>f); if d is not null then perform public.outreach_event(rid, e, (least(d, td) + time '13:00') at time zone 'Pacific/Auckland', d, '{}'::jsonb, null); end if;
    end loop;
    perform public.outreach_fold_row(rid);
    d := public.outreach_date(h->>'closed_on');
    if hsaid = 'stop' then sps := sps || public.outreach_stop_put(coalesce(nullif(x->>'names', ''), ad), rec.ppl, public.outreach_full(ad, x->>'suburb'), x->>'key', null, rid, coalesce(btrim(h->>'note'), ''), hon); d := coalesce(d, hon); end if;
    if d is not null then
      perform public.outreach_event(rid, 'closed', least((d + time '14:00') at time zone 'Pacific/Auckland', now()), d, '{}'::jsonb, null);
      update public.outreach_rows set outcome = 'closed', closed_at = least((d + time '14:00') at time zone 'Pacific/Auckland', now()) where id = rid;
    end if;
  end loop;
  -- anyone in this load who asked not to be contacted holds for every letter still to go, this batch's too
  foreach s in array sps loop bs := bs || public.outreach_stop_apply(s); end loop;
  perform public.outreach_settle(bs || b.id);
  return (select jsonb_build_object('batch_id', b.id, 'name', b.name, 'already', again, 'added', added, 'same', same, 'skipped', skipped, 'rows', count(*), 'to_check', count(*) filter (where r.send = 'check'),
    'left_out', count(*) filter (where r.send = 'left_out')) from public.outreach_rows r where r.batch_id = b.id);
end $$;

-- ═══════════════ reading ═══════════════
create function public.outreach_row_json(r public.outreach_rows) returns jsonb language sql stable set search_path = public as $$
  select to_jsonb(r) - array['hay', 'people', 'send_choice', 'name_choice', 'send_at', 'created_at', 'updated_at', 'addr_key']
    || jsonb_build_object('people', to_jsonb(r.people), 'to_walk', public.outreach_to_walk(r), 'needs_next', public.outreach_needs_next(r), 'send_choice', r.send_choice, 'name_choice', r.name_choice)
$$;
create function public.outreach_batch_json(b public.outreach_batches) returns jsonb language sql stable set search_path = public as $$
  select to_jsonb(b) - array['created_by', 'batch_key'] || (select jsonb_build_object('total', count(*) filter (where r.send = 'send' or r.delivered_on is not null), 'delivered', count(*) filter (where r.delivered_on is not null),
      'to_walk', count(*) filter (where public.outreach_to_walk(r)), 'undelivered', count(*) filter (where r.undelivered <> ''), 'came_back', count(*) filter (where r.came_back_on is not null),
      'replies', count(*) filter (where r.replied_at is not null), 'to_check', count(*) filter (where r.send = 'check' and r.delivered_on is null and r.outcome is null), 'left_out', count(*) filter (where r.send = 'left_out'))
    from public.outreach_rows r where r.batch_id = b.id)
$$;
-- p_opts: { limit (60, at most 200) }. With words: every letter that matches them all, any order, by the start of a word, across every
-- batch (a phone number by its digits). "4 samp" is number 4 before number 40.
create function public.agent_outreach(p_q text default '', p_opts jsonb default '{}'::jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare words text[]; dig text := regexp_replace(coalesce(p_q, ''), '[^0-9]', '', 'g'); lim int := 60; o jsonb := case when jsonb_typeof(p_opts) = 'object' then p_opts else '{}'::jsonb end; res jsonb := '[]'::jsonb; tot int := 0; num_ boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if length(coalesce(p_q, '')) > 200 then raise exception 'That search is too long'; end if;
  if coalesce(o->>'limit', '') ~ '^[0-9]{1,4}$' then lim := greatest(1, least(200, (o->>'limit')::int)); end if;
  words := array_remove(string_to_array(public.directory_fold(p_q), ' '), '');
  num_ := length(dig) >= 5 and btrim(p_q) ~ '^[0-9+() -]+$';
  if cardinality(words) > 0 then
    -- "street" finds a letter filed as "St" and the other way round: the address matching's own short forms
    with w as materialized (select t, split_part(public.appraisal_addr_parts('1 x ' || t)->>'street', ' ', 2) c from unnest(words) t),
    hit as materialized (select r.id, coalesce(r.house_no::text = words[1], false) num from public.outreach_rows r
        where (not num_ and (select bool_and(position(' ' || w.t in r.hay) > 0 or position(' ' || w.c || ' ' in r.hay || ' ') > 0) from w)) or (num_ and position(dig in regexp_replace(r.phone, '[^0-9]', '', 'g')) > 0)),
    pg as (select r.*, hit.num, b.name bn, b.kind bk, b.printed_on bp, b.created_at bc from hit join public.outreach_rows r on r.id = hit.id join public.outreach_batches b on b.id = r.batch_id
        order by hit.num desc, r.suburb, r.street, r.house_no nulls last, r.address, b.created_at desc, r.id limit lim)
    select (select count(*) from hit), coalesce((select jsonb_agg(public.outreach_row_json(r) || jsonb_build_object('batch', pg.bn, 'kind', pg.bk) order by pg.num desc, pg.suburb, pg.street, pg.house_no nulls last, pg.address, pg.bc desc, pg.id)
      from pg join public.outreach_rows r on r.id = pg.id), '[]'::jsonb) into tot, res;
    return jsonb_build_object('q', p_q, 'total', tot, 'rows', res);
  end if;
  return jsonb_build_object('q', '', 'batches', (select coalesce(jsonb_agg(public.outreach_batch_json(b) order by (b.finished_at is not null), coalesce(b.printed_on, b.created_at::date) desc, b.created_at desc, b.id), '[]'::jsonb) from public.outreach_batches b),
    'next', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'batch_id', r.batch_id, 'address', r.address, 'said', r.said, 'replied_at', r.replied_at) order by r.replied_at desc, r.id), '[]'::jsonb)
      from public.outreach_rows r where public.outreach_needs_next(r)));
end $$;
create function public.agent_outreach_batch(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare b public.outreach_batches;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into b from public.outreach_batches where id = p_id;
  if b.id is null then raise exception 'That batch isn''t here'; end if;
  return public.outreach_batch_json(b) || jsonb_build_object('rows', (select coalesce(jsonb_agg(public.outreach_row_json(r) order by r.walk, r.house_no nulls last, r.address, r.id), '[]'::jsonb) from public.outreach_rows r where r.batch_id = b.id));
end $$;
-- people in People this could be: the same name (by the directory's rule), or the same number or email. Offered, never joined.
create function public.outreach_people_like(p_names text[], p_phone text, p_email text) returns table (contact_id uuid, name text, by_name boolean) language sql stable security definer set search_path = public as $$
  with f as (select public.outreach_folds(p_names) fo), c as (select k.id, public.contact_who(k) nm, exists (select 1 from f, unnest(array[k.display_name, k.legal_name]) v(t) where coalesce(v.t, '') <> '' and public.outreach_any_fits(f.fo, array[public.directory_fold(v.t)])) bn,
      exists (select 1 from public.crm_contact_methods m where m.contact_id = k.id and ((coalesce(p_email, '') <> '' and m.kind = 'email' and m.value_norm = lower(btrim(p_email)))
        or (coalesce(p_phone, '') <> '' and m.kind in ('mobile', 'phone') and m.value_norm in (public.crm_norm_value('mobile', p_phone), public.crm_norm_value('phone', p_phone))))) bv
    from public.crm_contacts k where k.archived_at is null)
  select c.id, c.nm, c.bn from c where c.bn or c.bv order by (c.bn and c.bv) desc, c.bn desc, c.nm, c.id limit 6
$$;
create function public.agent_outreach_row(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r public.outreach_rows; b public.outreach_batches; fa text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  select * into r from public.outreach_rows where id = p_id;
  if r.id is null then raise exception 'That address isn''t here'; end if;
  select * into b from public.outreach_batches where id = r.batch_id; fa := public.outreach_full(r.address, r.suburb);
  return public.outreach_row_json(r) || jsonb_build_object('batch', b.name, 'kind', b.kind, 'printed_on', b.printed_on, 'full', fa,
    'events', (select coalesce(jsonb_agg(to_jsonb(e) - array['by_email', 'client_key', 'created_at', 'row_id'] order by e.at desc, e.seq desc), '[]'::jsonb) from public.outreach_events e where e.row_id = r.id),
    'letters', (select coalesce(jsonb_agg(public.outreach_row_json(o) || jsonb_build_object('batch', ob.name, 'kind', ob.kind, 'printed_on', ob.printed_on,
        'events', (select coalesce(jsonb_agg(to_jsonb(e) - array['by_email', 'client_key', 'created_at', 'row_id'] order by e.at desc, e.seq desc), '[]'::jsonb) from public.outreach_events e where e.row_id = o.id))
        order by coalesce(o.delivered_on, ob.printed_on, ob.created_at::date) desc, ob.created_at desc), '[]'::jsonb)
      from public.outreach_rows o join public.outreach_batches ob on ob.id = o.batch_id where o.addr_key = r.addr_key and o.id <> r.id),
    'stops', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'names', s.names, 'asked_on', s.asked_on, 'contact_id', s.contact_id, 'here', s.addr_key is not distinct from r.addr_key) order by s.asked_on desc, s.id), '[]'::jsonb)
      from public.outreach_stops s where s.lifted_at is null and (s.row_id = r.id or public.outreach_stop_hit(s, r.people, r.addr_key))),
    'lead', (select jsonb_build_object('id', l.id, 'place', coalesce(nullif(p.address, ''), l.place), 'status', l.status) from public.leads l left join public.properties p on p.id = l.property_id where l.id = r.lead_id),
    'contact', (select jsonb_build_object('id', c.id, 'name', public.contact_who(c), 'archived', c.archived_at is not null) from public.crm_contacts c where c.id = r.contact_id),
    'matches', jsonb_build_object(
      'people', (select coalesce(jsonb_agg(jsonb_build_object('id', q.contact_id, 'name', q.name, 'by_name', q.by_name) order by q.by_name desc, q.name, q.contact_id), '[]'::jsonb) from public.outreach_people_like(r.people, r.phone, r.email) q),
      'homes', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'address', p.address, 'file', not p.profile_only) order by p.created_at, p.id), '[]'::jsonb) from public.properties p where p.address <> '' and public.appraisal_addr_same(p.address, fa) and not public.property_is_removed(p.id)),
      'leads', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'place', coalesce(nullif(p.address, ''), l.place)) order by l.created_at desc), '[]'::jsonb) from public.leads l join public.properties p on p.id = l.property_id
        where l.status = 'open' and l.id is distinct from r.lead_id and p.address <> '' and public.appraisal_addr_same(p.address, fa) and not public.property_is_removed(p.id))));
end $$;

-- ═══════════════ ticks ═══════════════
-- { ticks: [{ row, what, on, at, why, off, client_key }] }. what: delivered, undo, not_delivered (why), came_back, appointment_run, appointment_set,
-- listed, sold (off: true takes one of those four off); or { what: 'rest', batch, rows, on, at, client_key }: every letter of the batch still
-- to walk is delivered, kept to rows (the ones his page showed) when given. Each tick answers for itself, so one that is refused never holds up
-- the others. The newest tap for a row wins by when it was tapped (outreach_fold_row).
create function public.agent_outreach_mark(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare t jsonb; ts jsonb; jobs jsonb := '[]'::jsonb; ids uuid[]; n int := 0; what text; ck text; rid uuid; bid uuid; r public.outreach_rows; at_ timestamptz; on_ date; td date := public.outreach_today(); why text; done jsonb := '[]'::jsonb; hit uuid[] := '{}'; bs uuid[]; only_ uuid[]; k int; kd text; dat jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  ts := case when jsonb_typeof(p->'ticks') = 'array' then p->'ticks' when jsonb_typeof(p) = 'object' and p ? 'what' then jsonb_build_array(p) end;
  if ts is null or jsonb_array_length(ts) = 0 then raise exception 'Nothing to tick'; end if;
  if jsonb_array_length(ts) > 500 then raise exception 'At most 500 ticks at once'; end if;
  -- every row the list touches, held in id order before anything is written
  ids := array(select public.outreach_uuid(e->>'row') from jsonb_array_elements(ts) e where jsonb_typeof(e) = 'object')
    || array(select x.id from jsonb_array_elements(ts) e join public.outreach_rows x on x.batch_id = public.outreach_uuid(e->>'batch') where jsonb_typeof(e) = 'object' and e->>'what' = 'rest');
  perform 1 from public.outreach_rows x where x.id = any (ids) order by x.id for update;
  for t in select e from jsonb_array_elements(ts) with ordinality q(e, o) order by q.o loop
    n := n + 1; why := null; k := 0; ck := case when jsonb_typeof(t) = 'object' then coalesce(t->>'client_key', '') else '' end; what := t->>'what';
    if ck !~ '^[A-Za-z0-9_-]{8,64}$' then done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', false, 'why', 'That tap has no key'); continue; end if;
    at_ := public.outreach_at(t->>'at'); on_ := case when coalesce(t->>'on', '') = '' then (at_ at time zone 'Pacific/Auckland')::date else public.outreach_date(t->>'on') end;
    if on_ is null or (on_ > td and what is distinct from 'appointment_set') or on_ < date '2000-01-01' or on_ > td + 730 then done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', false, 'why', 'Check the day'); continue; end if;
    if what = 'rest' then
      bid := public.outreach_uuid(t->>'batch');
      if not exists (select 1 from public.outreach_batches where id = bid) then done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', false, 'why', 'That batch isn''t here'); continue; end if;
      only_ := case when jsonb_typeof(t->'rows') = 'array' then array(select public.outreach_uuid(e #>> '{}') from jsonb_array_elements(t->'rows') e) end;
      -- sent again: the letters it marked the first time have its key already; a letter ticked, undone or added since is newer and stays
      for r in select x.* from public.outreach_rows x where x.batch_id = bid and public.outreach_to_walk(x) and x.send_at <= greatest(at_, case when only_ is not null then now() end) and (only_ is null or x.id = any (only_)) order by x.walk, x.id loop
        if exists (select 1 from public.outreach_events e where e.row_id = r.id and e.kind in ('delivered', 'not_delivered', 'undone', 'came_back') and e.at > at_) then continue; end if;
        if public.outreach_event(r.id, 'delivered', at_, on_, '{"rest": true}'::jsonb, ck || ':' || r.id::text) then hit := hit || r.id; k := k + 1; perform public.outreach_fold_row(r.id); end if;
      end loop;
      done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', true, 'marked', k); continue;
    end if;
    rid := public.outreach_uuid(t->>'row'); select * into r from public.outreach_rows where id = rid;
    kd := case what when 'undo' then 'undone' else what end; dat := '{}'::jsonb;
    if r.id is null then why := 'That address isn''t here';
    elsif kd is null or kd not in ('delivered', 'undone', 'not_delivered', 'came_back', 'appointment_set', 'appointment_run', 'listed', 'sold') then why := 'That isn''t something to tick';
    elsif exists (select 1 from public.outreach_events e where e.client_key = ck and e.row_id = r.id) then done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', true, 'already', true); continue;
    elsif exists (select 1 from public.outreach_events e where e.client_key = ck) then why := 'That tap was already saved on another address';
    -- left out since is no reason to lose a letter that had already gone in the letterbox
    elsif kd in ('delivered', 'not_delivered') and r.send <> 'send' and at_ >= r.send_at then why := case r.send when 'check' then 'Check this one first' else 'This one is left out' end;
    elsif kd = 'not_delivered' and length(coalesce(t->>'why', '')) > 300 then why := 'That is too long';
    end if;
    if why is not null then done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', false, 'why', why); continue; end if;
    if kd = 'not_delivered' then dat := jsonb_build_object('why', btrim(regexp_replace(coalesce(t->>'why', ''), '[[:cntrl:]]', ' ', 'g'))); end if;
    if kd in ('appointment_set', 'appointment_run', 'listed', 'sold') and coalesce(t->'off' = 'true'::jsonb, false) then dat := '{"off": true}'::jsonb; end if;
    perform public.outreach_event(r.id, kd, at_, on_, dat, ck); perform public.outreach_fold_row(r.id); hit := hit || r.id;
    done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', true);
  end loop;
  bs := array(select distinct x.batch_id from public.outreach_rows x where x.id = any (hit)); perform public.outreach_settle(bs);
  return jsonb_build_object('done', done, 'rows', (select coalesce(jsonb_agg(public.outreach_row_json(x) order by x.id), '[]'::jsonb) from public.outreach_rows x where x.id = any (hit)));
end $$;

-- ═══════════════ someone replies ═══════════════
-- { row, how (called, texted, emailed, in_person), said (offer, later, appraisal, not_selling, came_back, stop), note, phone, email, appointment
-- (the day), on, who (for "Do not contact": the names it is for, all of them when left out), client_key }
create function public.agent_outreach_reply(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare rid uuid := public.outreach_uuid(p->>'row'); r public.outreach_rows; ck text := coalesce(p->>'client_key', ''); h text := coalesce(p->>'how', ''); s text := coalesce(p->>'said', ''); nt text; ph text; em text; ap date; at_ timestamptz := public.outreach_at(p->>'at'); on_ date; who text[]; sid uuid; bs uuid[] := '{}'; td date := public.outreach_today();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  if ck !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'That reply has no key'; end if;
  if not public.outreach_said_ok(s) then raise exception 'Choose what they said'; end if;
  if s <> 'came_back' and h not in ('called', 'texted', 'emailed', 'in_person') then raise exception 'Choose how they got in touch'; end if;
  nt := public.lead_text(p, 'note', 4000); ph := public.lead_text(p, 'phone', 40); em := lower(public.lead_text(p, 'email', 200));
  if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Check the email address'; end if;
  on_ := case when coalesce(p->>'on', '') = '' then (at_ at time zone 'Pacific/Auckland')::date else public.outreach_date(p->>'on') end;
  if on_ is null or on_ > td then raise exception 'Check the day'; end if;
  if coalesce(p->>'appointment', '') <> '' then ap := public.outreach_date(p->>'appointment'); if ap is null or ap > td + 730 or ap < td - 730 then raise exception 'Check the day of the appointment'; end if; end if;
  if s = 'stop' then perform pg_advisory_xact_lock(hashtext('public.outreach')); end if;
  select * into r from public.outreach_rows where id = rid for update;
  if r.id is null then raise exception 'That address isn''t here'; end if;
  if public.outreach_seen(ck, r.id) then return public.agent_outreach_row(r.id) || jsonb_build_object('already_saved', true); end if;
  if s = 'came_back' then
    perform public.outreach_event(r.id, 'came_back', at_, on_, jsonb_strip_nulls(jsonb_build_object('note', nullif(nt, ''))), ck); perform public.outreach_fold_row(r.id);
    update public.outreach_rows set phone = coalesce(nullif(ph, ''), phone), email = coalesce(nullif(em, ''), email) where id = r.id;
  else
    perform public.outreach_event(r.id, 'reply', at_, on_, jsonb_strip_nulls(jsonb_build_object('how', h, 'said', s, 'note', nullif(nt, ''), 'phone', nullif(ph, ''), 'email', nullif(em, ''))), ck);
    -- someone he had closed gets in touch again: it is open again, and asks for a next step. One already a lead or a contact stays so.
    if r.outcome = 'closed' and s <> 'stop' then perform public.outreach_event(r.id, 'reopened', at_, on_, '{}'::jsonb, null); end if;
    update public.outreach_rows set replied_at = greatest(at_, replied_at), how = case when replied_at is null or at_ >= replied_at then h else how end, said = case when replied_at is null or at_ >= replied_at then s else said end,
      phone = coalesce(nullif(ph, ''), phone), email = coalesce(nullif(em, ''), email), outcome = case when outcome = 'closed' then null else outcome end, closed_at = null where id = r.id;
    if ap is not null then perform public.outreach_event(r.id, 'appointment_set', at_, ap, '{}'::jsonb, null); perform public.outreach_fold_row(r.id); end if;
    if s = 'stop' then
      who := case when jsonb_typeof(p->'who') = 'array' and jsonb_array_length(p->'who') > 0 then array(select x.t from unnest(r.people) with ordinality x(t, o) where p->'who' ? x.t order by x.o) else r.people end;
      if cardinality(who) = 0 then who := r.people; end if;
      sid := public.outreach_stop_put(coalesce(nullif(array_to_string(who, ' and '), ''), nullif(r.names, ''), r.address), who, public.outreach_full(r.address, r.suburb), r.addr_key, r.contact_id, r.id, nt, on_);
      perform public.outreach_event(r.id, 'closed', at_, on_, '{"why": "stop"}'::jsonb, null);
      update public.outreach_rows set outcome = coalesce(nullif(outcome, 'closed'), 'closed'), closed_at = case when coalesce(nullif(outcome, 'closed'), 'closed') = 'closed' then now() end where id = r.id;
      bs := public.outreach_stop_apply(sid);
    end if;
  end if;
  perform public.outreach_settle(bs || r.batch_id);
  return public.agent_outreach_row(r.id);
end $$;

-- ═══════════════ checking before the letters are printed ═══════════════
-- p.do: leave_out, send, lawyer_off, all_names, different (the one who asked not to be contacted is somebody else of the same name)
create function public.agent_outreach_decide(p_row uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.outreach_rows; d text := coalesce(p->>'do', '');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if d not in ('leave_out', 'send', 'lawyer_off', 'all_names', 'different') then raise exception 'Choose what to do with it'; end if;
  select * into r from public.outreach_rows where id = p_row for update;
  if r.id is null then raise exception 'That address isn''t here'; end if;
  if r.delivered_on is not null then raise exception 'This letter is already delivered'; end if;
  if r.outcome is not null then raise exception 'This one is closed'; end if;
  if d in ('lawyer_off', 'all_names') and not r.flags @> '[{"code": "trustee"}]' then raise exception 'No lawyer was found on this one'; end if;
  if d = 'send' and r.flags @> '[{"code": "stop"}]' and r.why = 'stop' then raise exception 'They asked not to be contacted. Lift that first'; end if;
  if d = 'different' then
    if not r.flags @> '[{"code": "stop"}]' then raise exception 'Nobody here asked not to be contacted'; end if;
    if exists (select 1 from jsonb_array_elements(r.flags) f where f->>'code' = 'stop' and coalesce((f->>'here')::boolean, false)) then raise exception 'They asked at this very address. Lift it instead, if they have changed their mind'; end if;
    update public.outreach_rows set flags = (select jsonb_agg(case when f->>'code' = 'stop' then f || '{"ok": true}'::jsonb else f end order by o) from jsonb_array_elements(flags) with ordinality q(f, o)) where id = r.id;
  elsif d in ('leave_out', 'send') then update public.outreach_rows set send_choice = d where id = r.id;
  else update public.outreach_rows set name_choice = case d when 'lawyer_off' then 'off' else 'all' end where id = r.id; end if;
  perform public.outreach_send_set(r.id);
  if (select (x.send, x.names_on_letter, x.flags) is distinct from (r.send, r.names_on_letter, r.flags) or x.send_choice is distinct from r.send_choice or x.name_choice is distinct from r.name_choice from public.outreach_rows x where x.id = r.id) then
    perform public.outreach_event(r.id, 'decided', now(), public.outreach_today(), jsonb_build_object('do', d), null);
  end if;
  perform public.outreach_settle(array[r.batch_id]);
  return (select public.outreach_row_json(x) from public.outreach_rows x where x.id = r.id);
end $$;

-- ═══════════════ what happens next (Tim's choice, one at a time) ═══════════════
-- p.do lead: { name (which of them), contact_id or someone_else, property_id or different_home, lead_id (a lead that is there already), step, step_on }
--      contact: { name, contact_id or someone_else }     close: {}     reopen: {}
-- A lead goes through agent_lead_create: its matching, its refusals and its own key, so twice is once.
create function public.agent_outreach_next(p_row uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.outreach_rows; b public.outreach_batches; d text := coalesce(p->>'do', ''); nm text; cid uuid; lid uuid; made jsonb; sd text; other text; people text[]; m record; st text; so date; from_ text; dup uuid; mb text; dbt text; td date := public.outreach_today(); nt text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if d not in ('lead', 'contact', 'close', 'reopen') then raise exception 'Choose what happens next'; end if;
  select * into r from public.outreach_rows where id = p_row for update;
  if r.id is null then raise exception 'That address isn''t here'; end if;
  select * into b from public.outreach_batches where id = r.batch_id;
  if d = 'reopen' then
    if r.outcome is distinct from 'closed' then return public.agent_outreach_row(r.id); end if;
    if r.said = 'stop' and exists (select 1 from public.outreach_stops s where s.row_id = r.id and s.lifted_at is null) then raise exception 'They asked not to be contacted. Lift that first'; end if;
    update public.outreach_rows set outcome = null, closed_at = null where id = r.id;
    perform public.outreach_event(r.id, 'reopened', now(), td, '{}'::jsonb, null); perform public.outreach_settle(array[r.batch_id]);
    return public.agent_outreach_row(r.id);
  end if;
  if r.outcome = 'closed' and r.said = 'stop' and d <> 'close' then raise exception 'They asked not to be contacted. Lift that first'; end if;
  if d = 'close' then
    if r.outcome = 'closed' then return public.agent_outreach_row(r.id) || jsonb_build_object('already', true); end if;
    if r.outcome is not null then raise exception 'This one has moved on already'; end if;
    update public.outreach_rows set outcome = 'closed', closed_at = now() where id = r.id;
    perform public.outreach_event(r.id, 'closed', now(), td, '{}'::jsonb, null); perform public.outreach_settle(array[r.batch_id]);
    return public.agent_outreach_row(r.id);
  end if;
  if (d = 'lead' and r.lead_id is not null) or (d = 'contact' and r.outcome = 'contact' and r.contact_id is not null) then return public.agent_outreach_row(r.id) || jsonb_build_object('already', true); end if;
  if d = 'contact' and r.lead_id is not null then raise exception 'This one is a lead already'; end if;

  if nullif(p->>'lead_id', '') is not null then   -- a lead for this home is there already: this row points at it, and nothing on it changes
    lid := public.outreach_uuid(p->>'lead_id');
    if d <> 'lead' or not exists (select 1 from public.leads l join public.properties q on q.id = l.property_id where l.id = lid and public.appraisal_addr_same(q.address, public.outreach_full(r.address, r.suburb))) then raise exception 'That lead isn''t for this address'; end if;
    select l.contact_id into cid from public.leads l where l.id = lid;
  else
    people := array(select x.t from unnest(r.people) with ordinality x(t, o) where not public.outreach_body(x.t)
      and not (coalesce(r.name_choice, '') = 'off' and exists (select 1 from jsonb_array_elements(r.flags) f, jsonb_array_elements_text(f->'who') w(t) where f->>'code' = 'trustee' and public.directory_fold(w.t) = public.directory_fold(x.t))) order by x.o);
    nm := public.lead_text(p, 'name', 200); if nm = '' then nm := coalesce(people[1], ''); end if;
    if nullif(p->>'contact_id', '') is not null then
      cid := public.outreach_uuid(p->>'contact_id');
      if cid is null or not exists (select 1 from public.crm_contacts where id = cid and archived_at is null) then raise exception 'Person not found'; end if;
    elsif not coalesce(p->'someone_else' = 'true'::jsonb, false) then
      select q.* into m from public.outreach_people_like(case when nm = '' then '{}' else array[nm] end, r.phone, r.email) q limit 1;
      if m.contact_id is not null then raise exception using message = format('%s is already in People. Use that record, or say it is someone else', coalesce(nullif(m.name, ''), 'Someone with that number or email')), detail = 'person:' || m.contact_id::text; end if;
    end if;
    -- "someone else" is never quietly joined to the person who has that email (person_find would, when the names fit)
    if cid is null and r.email <> '' and exists (select 1 from public.crm_contact_methods x join public.crm_contacts c on c.id = x.contact_id where x.kind = 'email' and x.value_norm = r.email and c.archived_at is null and (nm = '' or public.person_name_fits(c.id, nm, true))) then
      raise exception 'That email is already on someone''s record in People. Use that record'; end if;
    from_ := case b.kind when 'letter' then 'Golden Letter' else 'Flyer drop' end;
    -- everything they said, oldest first, in words
    select string_agg(concat_ws(' ', to_char(e.on_date, 'FMDD Mon') || ',', case e.data->>'how' when 'called' then 'called.' when 'texted' then 'texted.' when 'emailed' then 'emailed.' when 'in_person' then 'in person.' end,
        case e.data->>'said' when 'offer' then 'Open to an offer.' when 'later' then 'Maybe later.' when 'appraisal' then 'Wants an appraisal.' when 'not_selling' then 'Not selling.' when 'stop' then 'Do not contact.' end, e.data->>'note'), ' ' order by e.at, e.seq)
      into sd from public.outreach_events e where e.row_id = r.id and e.kind = 'reply';
    if d = 'lead' then
      nt := concat_ws('. ', case when r.names <> '' then 'Names on the title: ' || r.names end, nullif(r.note, ''));
      made := public.agent_lead_create(jsonb_strip_nulls(jsonb_build_object('kind', 'seller', 'address', public.outreach_full(r.address, r.suburb), 'property_id', nullif(p->>'property_id', ''),
        'different', case when p->'different_home' = 'true'::jsonb then true end, 'contact_id', cid, 'name', case when cid is null then nullif(nm, '') end, 'phone', case when cid is null then nullif(r.phone, '') end, 'email', case when cid is null then nullif(r.email, '') end,
        'came_from', left(from_ || ', ' || b.name, 200), 'source', case b.kind when 'letter' then 'letter' else 'flyer' end, 'said', left(coalesce(sd, ''), 4000), 'notes', left(nt, 20000), 'client_key', 'outreach-' || r.id::text)));
      lid := (made->>'id')::uuid;
      select l.contact_id into cid from public.leads l where l.id = lid;
      if not coalesce((made->>'already_saved')::boolean, false) then
        -- the others on the title, selling together
        for other in select x.t from unnest(people) x(t) where public.directory_fold(x.t) <> public.directory_fold(nm)
             and not exists (select 1 from public.crm_contacts c where c.id = cid and (public.outreach_fits(public.directory_fold(x.t), public.directory_fold(c.display_name)) or public.outreach_fits(public.directory_fold(x.t), public.directory_fold(coalesce(c.legal_name, ''))))) limit 6 loop
          perform public.agent_lead_person(lid, jsonb_build_object('as', 'owner', 'name', other));
        end loop;
        st := public.lead_text(p, 'step', 200);
        if st = '' then st := case when r.appointment_on >= td then 'Appraisal' when r.said = 'appraisal' then 'Book the appraisal' else 'Call back' end; end if;
        so := public.outreach_date(p->>'step_on'); if coalesce(p->>'step_on', '') <> '' and so is null then raise exception 'Choose the day'; end if;
        perform public.agent_lead_step(lid, jsonb_build_object('title', st, 'due_on', coalesce(so, case when r.appointment_on >= td then r.appointment_on end, td + 1)));
      end if;
    else
      if cid is null then
        if nm = '' and r.email = '' then raise exception 'Add their name first'; end if;
        if nm <> '' and public.person_joint(nm) then raise exception 'One person''s name only'; end if;
        select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dup from public.person_find(nm, null, r.email, null, true, 'outreach') x;
        if cid is null then raise exception 'Add their name first'; end if;
        if mb = 'new' then update public.crm_contacts set display_name = case when nm = '' then '' else display_name end, how_met = 'letter', met_on = (r.replied_at at time zone 'Pacific/Auckland')::date, how_met_note = left(from_ || ', ' || b.name, 200),
          notes = left(concat_ws('. ', from_ || ' to ' || public.outreach_full(r.address, r.suburb), nullif(sd, '')), 20000) where id = cid; end if;
        perform public.lead_method(cid, 'email', r.email, null, 'given', null, null); perform public.lead_method(cid, 'phone', r.phone, null, 'given', null, null);
      else
        -- someone already in People: a number or email they just gave goes on through the person page's own function, with its checks and its history
        if r.phone <> '' and not exists (select 1 from public.crm_contact_methods m2 where m2.contact_id = cid and m2.kind in ('mobile', 'phone') and m2.value_norm in (public.crm_norm_value('mobile', r.phone), public.crm_norm_value('phone', r.phone))) then
          perform public.agent_contact_method(cid, jsonb_build_object('kind', 'phone', 'value', r.phone, 'got', 'given')); end if;
        if r.email <> '' and not exists (select 1 from public.crm_contact_methods m2 where m2.contact_id = cid and m2.kind = 'email' and m2.value_norm = r.email) then
          perform public.agent_contact_method(cid, jsonb_build_object('kind', 'email', 'value', r.email, 'got', 'given')); end if;
      end if;
    end if;
  end if;
  update public.outreach_rows set outcome = d, closed_at = null, lead_id = coalesce(lid, lead_id), contact_id = cid where id = r.id;
  perform public.outreach_event(r.id, d, now(), td, jsonb_strip_nulls(jsonb_build_object('lead_id', lid, 'contact_id', cid)), null);
  perform public.outreach_settle(array[r.batch_id]);
  return public.agent_outreach_row(r.id) || jsonb_strip_nulls(jsonb_build_object('maybe_same', dbt));
end $$;

-- ═══════════════ do not contact ═══════════════
-- { row, who, why } or { names, address, suburb, contact_id, why, on }: put one on. { stop, lift: true }: take it off. { stop, contact_id }: whose
-- record in People it is (his tap, never by itself; contact_id "" takes it off).
create function public.agent_outreach_stop(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.outreach_stops; r public.outreach_rows; cid uuid; ids uuid[]; bs uuid[] := '{}'; q record; ppl text[]; nm text; ad text; sb text; on_ date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  perform pg_advisory_xact_lock(hashtext('public.outreach'));
  if nullif(p->>'contact_id', '') is not null then
    cid := public.outreach_uuid(p->>'contact_id'); if cid is null or not exists (select 1 from public.crm_contacts where id = cid) then raise exception 'Person not found'; end if;
  end if;
  if p ? 'stop' then
    select * into s from public.outreach_stops where id = public.outreach_uuid(p->>'stop');
    if s.id is null then raise exception 'That isn''t here'; end if;
    if coalesce(p->'lift' = 'true'::jsonb, false) then
      if s.lifted_at is null then
        ids := array(select x.id from public.outreach_rows x where x.flags @> jsonb_build_array(jsonb_build_object('stop', s.id)) or x.id = s.row_id);
        perform 1 from public.outreach_rows x where x.id = any (ids) order by x.id for update;
        update public.outreach_stops set lifted_at = now(), lifted_by = public.outreach_by() where id = s.id;
        -- letters it was holding back that haven't gone yet are asked about again on their own merits
        for q in select x.id, x.batch_id from public.outreach_rows x where x.id = any (ids) and x.delivered_on is null and x.flags @> jsonb_build_array(jsonb_build_object('stop', s.id)) order by x.id loop
          update public.outreach_rows set flags = coalesce((select jsonb_agg(f order by o) from jsonb_array_elements(flags) with ordinality z(f, o) where f->>'stop' is distinct from s.id::text), '[]'::jsonb) where id = q.id;
          perform public.outreach_send_set(q.id); perform public.outreach_event(q.id, 'decided', now(), public.outreach_today(), '{"do": "lifted"}'::jsonb, null); bs := bs || q.batch_id;
        end loop;
        perform public.outreach_settle(bs);
      end if;
    elsif p ? 'contact_id' then update public.outreach_stops set contact_id = cid where id = s.id and lifted_at is null;
    else raise exception 'Nothing to change'; end if;
  else
    if p ? 'row' then
      select * into r from public.outreach_rows where id = public.outreach_uuid(p->>'row') for update; if r.id is null then raise exception 'That address isn''t here'; end if;
      ppl := r.people; nm := coalesce(nullif(r.names, ''), r.address); ad := r.address; sb := r.suburb; cid := coalesce(cid, r.contact_id);
    else
      nm := public.lead_text(p, 'names', 500); ppl := public.outreach_people(to_jsonb(nm)); ad := public.lead_text(p, 'address', 300); sb := public.lead_text(p, 'suburb', 120);
      if nm = '' or not exists (select 1 from unnest(ppl) x(t) where position(' ' in public.directory_fold(x.t)) > 0) then raise exception 'Add their full name'; end if;
    end if;
    on_ := case when coalesce(p->>'on', '') = '' then public.outreach_today() else public.outreach_date(p->>'on') end; if on_ is null or on_ > public.outreach_today() then raise exception 'Check the day'; end if;
    s.id := public.outreach_stop_put(nm, ppl, public.outreach_full(ad, sb), case when ad <> '' then public.sales_addr_key(ad, sb) end, cid, r.id, public.lead_text(p, 'why', 1000), on_);
    if r.id is not null and r.delivered_on is null and r.outcome is null then
      update public.outreach_rows set flags = flags || public.outreach_stop_flag((select x from public.outreach_stops x where x.id = s.id), r.addr_key) where id = r.id and not flags @> jsonb_build_array(jsonb_build_object('stop', s.id));
      perform public.outreach_send_set(r.id); perform public.outreach_event(r.id, 'left_out', now(), public.outreach_today(), jsonb_build_object('why', 'stop', 'who', nm), null); bs := bs || r.batch_id;
    end if;
    bs := bs || public.outreach_stop_apply(s.id); perform public.outreach_settle(bs);
  end if;
  return (select jsonb_build_object('id', x.id, 'names', x.names, 'address', x.address, 'asked_on', x.asked_on, 'contact_id', x.contact_id, 'lifted_at', x.lifted_at) from public.outreach_stops x where x.id = s.id);
end $$;

-- ═══════════════ what's working ═══════════════
-- a letter that came back was never read, so it isn't in "delivered" here; per100: replies for every 100 delivered
create function public.agent_outreach_results(p_kind text default 'letter') returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_kind, '') not in ('letter', 'flyer') then raise exception 'Say which: letter or flyer'; end if;
  return (with q as (select b.id, min(b.name) name, min(coalesce(b.printed_on, b.created_at::date)) as day, min(b.created_at) as made, count(*) filter (where r.send = 'send' or r.delivered_on is not null) sent, count(*) filter (where r.delivered_on is not null and r.came_back_on is null) delivered,
        count(*) filter (where r.came_back_on is not null) came_back, count(*) filter (where r.replied_at is not null) replies, count(*) filter (where r.outcome = 'lead') leads, count(*) filter (where r.appointment_on is not null) appointments, count(*) filter (where r.appointment_run_on is not null) run,
        count(*) filter (where r.listed_on is not null) listed, count(*) filter (where r.sold_on is not null) sold
      from public.outreach_batches b join public.outreach_rows r on r.batch_id = b.id where b.kind = p_kind group by b.id)
    select jsonb_build_object('kind', p_kind, 'batches', coalesce(jsonb_agg(to_jsonb(q) - 'made' || jsonb_build_object('per100', case when delivered > 0 then round(100.0 * replies / delivered) end) order by day, made, id), '[]'::jsonb),
      'all', jsonb_build_object('sent', coalesce(sum(sent), 0), 'delivered', coalesce(sum(delivered), 0), 'came_back', coalesce(sum(came_back), 0), 'replies', coalesce(sum(replies), 0), 'leads', coalesce(sum(leads), 0), 'appointments', coalesce(sum(appointments), 0), 'run', coalesce(sum(run), 0),
        'listed', coalesce(sum(listed), 0), 'sold', coalesce(sum(sold), 0), 'per100', case when sum(delivered) > 0 then round(100.0 * sum(replies) / sum(delivered)) end)) from q);
end $$;

-- ═══════════════ who may call what ═══════════════
do $$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'outreach\_%' or p.proname like 'agent\_outreach%') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f.sig);
    if f.proname like 'agent\_outreach%' then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop;
end $$;
