-- 099: Prospecting, the Outreach side (onboarding/PROSPECTING-PLAN.md; Tim, 25 December 2026, 8:34am NZDT, "Build it, all as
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
--                      (sales_addr_key: appraisal_addr_parts under it), so "19 B Rb Rd" and "19b Rb Road" are one address; the spacings
--                      of "9/9 - 9" and of a suburb ("Rb Vale", "Rbvale") are folded first (outreach_key).
--   outreach_events    everything that happened to a row, append only (no_change). A row's delivered, came back and later-on dates are
--                      worked out from its events by when each was TAPPED, so ticks may arrive late, twice or out of order; one
--                      phone's own taps keep the order it counted them in, whatever its clock says (outreach_tap_at).
--   outreach_stops     do not contact. Lifted, never deleted. EVERY row it could mean carries its flag, whatever has happened to that row
--                      (delivered, couldn't deliver, closed, the row they asked on), so nothing that opens a row again can send to them:
--                      "stop" (the name fits: left out) or "maybe" (their address under another name or none, or a name that could be
--                      theirs: to check). A letter already delivered still counts as delivered.
--
--   agent_outreach_file(batch)   files a batch (format mre.outreach/1), all of it or none; again, it changes nothing that is there
--   agent_outreach(q, opts)      the batches with their counts, what needs a next step, and the search across every batch
--   agent_outreach_batch(id), agent_outreach_row(id)
--   agent_outreach_mark(p)       ticks, and "mark the rest"
--   agent_outreach_reply(p), agent_outreach_decide(row, p), agent_outreach_next(row, p), agent_outreach_stop(p), agent_outreach_results(kind)
--
-- Lock order, one everywhere: the advisory lock public.outreach (filing, a stop, lifting one: anything that reads or changes who may be
-- written to across batches), then rows in id order, every one the work will touch held before any is written (a stop holds the row they
-- asked on and all its matches together: outreach_stop_hold), then the leads side's own locks (agent_lead_create and the rest never touch a row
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
-- a company, trust or other body: never made a person, and never split up into people ("Church" or "Parish" alone is somebody's surname)
create function public.outreach_body(t text) returns boolean language sql immutable set search_path = public as $$
  select public.directory_fold(t) ~ '\m(limited|ltd|trust|trusts|trustee|trustees|incorporated|inc|council|society|partnership|board|company|corporation|holdings|properties|investments|kainga ora|parish of|church (of|property))\M|^the .*\mchurch$'
$$;
-- the names on a title that aren't ticked by themselves when somebody asks not to be contacted, each with why: a company or trust, or
-- somebody on the lawyers list (looked for when three or more are named) or the agents list. They are on many families' titles.
create function public.outreach_aside(p_people text[], p_lawyers text[], p_agents text[]) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(x.t, w.why), '{}'::jsonb) from unnest(p_people) x(t), lateral (select case when public.outreach_body(x.t) then 'company' when x.t = any (p_lawyers) then 'lawyer' when x.t = any (p_agents) then 'agent' end why) w where w.why is not null
$$;
-- who a "do not contact" is for unless Tim says otherwise: everyone else, or all of them when nobody else is named. Once he has chosen
-- "Keep all names" on that letter, its lawyer is an owner like the others.
create function public.outreach_askers(p_people text[], p_aside jsonb, p_names text default null) returns text[] language sql immutable set search_path = public as $$
  select case when cardinality(q.a) = 0 then p_people else q.a end from (select array(select x.t from unnest(p_people) with ordinality x(t, o)
    where not p_aside ? x.t or (p_names = 'all' and p_aside->>x.t = 'lawyer') order by x.o) a) q
$$;
-- the people named on a title, one each: "A and B Example" is A Example and B Example; "Sample and Sons Limited" stays whole;
-- "Example, Ann" is one person, surname first, and "A, B and C Example" three. Where a list can be read two ways the words are all kept,
-- so the check against "do not contact" (outreach_stop_level reads the whole of the names too) still meets them.
create function public.outreach_people(p jsonb) returns text[] language plpgsql immutable set search_path = public as $$
declare src text[]; s text; g text; c text; segs text[]; one boolean[]; n int; i int; runs jsonb; run jsonb; w text[]; part text; sur text; got text[] := '{}'; hold text[]; k text;
  title constant text := '^((mr|mrs|ms|miss|mx|dr|prof|sir|dame|rev)\.?(\s+|$))+';
begin
  if jsonb_typeof(p) = 'array' then src := array(select jsonb_array_elements_text(p)); else src := array[coalesce(p #>> '{}', '')]; end if;
  foreach s in array src loop
    s := regexp_replace(regexp_replace(coalesce(s, ''), '\([^)]*\)', ' ', 'g'), '\s+as\s+(an?\s+|the\s+)?(sole\s+)?(trustee|executor|administrator)s?\y.*$', '', 'i');
    foreach g in array regexp_split_to_array(s, '\s*[;\n]\s*') loop
      segs := '{}'; one := '{}';
      foreach c in array regexp_split_to_array(g, '\s*,\s*') loop
        c := btrim(regexp_replace(c, '\s+', ' ', 'g')); c := btrim(regexp_replace(c, '^(and|&)\s+', '', 'i'));
        if btrim(regexp_replace(c, title, '', 'i')) = '' then continue; end if;
        segs := segs || c; one := one || (btrim(regexp_replace(c, title, '', 'i')) !~ '\s' and not public.outreach_body(c));
      end loop;
      n := cardinality(segs); runs := '[]'::jsonb;
      -- each run is the names read together: the first full name in it lends its surname to the single names before it
      if n >= 2 and n % 2 = 0 and not (false = any (one)) then   -- "Example, Ann, Sample, Ben"
        for i in 1..n / 2 loop runs := runs || jsonb_build_array(jsonb_build_array(regexp_replace(segs[2 * i], title, '', 'i') || ' ' || regexp_replace(segs[2 * i - 1], title, '', 'i'))); end loop;
      elsif n = 2 and one[1] and not public.outreach_body(segs[2]) and not (segs[2] ~* '\s(and|&)\s' and regexp_replace(segs[2], '^.*\s(and|&)\s+', '', 'i') ~ '\s') then   -- "Example, Ann Mary" and "Example, Ann and Ben"
        foreach part in array regexp_split_to_array(segs[2], '\s+(and|&)\s+', 'i') loop
          part := btrim(regexp_replace(part, title, '', 'i')); if part <> '' then runs := runs || jsonb_build_array(jsonb_build_array(part || ' ' || regexp_replace(segs[1], title, '', 'i'))); end if;
        end loop;
      elsif n >= 2 and not (false = any (one[1:n-1])) and not one[n] and not public.outreach_body(segs[n]) then   -- "A, B and C Example"
        w := '{}'; foreach c in array segs loop w := w || regexp_split_to_array(c, '\s+(and|&)\s+', 'i'); end loop; runs := jsonb_build_array(to_jsonb(w));
      else
        foreach c in array segs loop
          w := regexp_split_to_array(c, '\s+(and|&)\s+', 'i');
          -- a body's own "and" ("Sample and Sons Limited"): kept whole, unless a full name stands before it ("Ann Example and Sample Trustees Limited")
          if array_length(w, 1) > 1 and public.outreach_body(c) and (w[1] !~ '\s' or public.outreach_body(w[1]) or w[array_length(w, 1)] ~* '^(sons?|daughters?|co|company|partners|associates)\y') then w := array[c]; end if;
          runs := runs || jsonb_build_array(to_jsonb(w));
        end loop;
      end if;
      for run in select e from jsonb_array_elements(runs) with ordinality q(e, o) order by q.o loop
        hold := '{}';
        for part in select e from jsonb_array_elements_text(run) with ordinality q(e, o) order by q.o loop
          part := btrim(regexp_replace(btrim(part), title, '', 'i'));   -- "Mr & Mrs J Example": the "Mr" by itself is nobody's name
          if part = '' then continue; end if;
          if part ~ '\s' then
            sur := case when public.outreach_body(part) then null else regexp_replace(part, '^.*\s', '') end;
            foreach k in array hold loop got := got || (case when sur is null then k else k || ' ' || sur end); end loop;
            hold := '{}'; got := got || part;
          else hold := hold || part; end if;
        end loop;
        got := got || hold;
      end loop;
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
-- a surname in two or three parts as one word: "ann te whata" is "ann tewhata", "o connor" is "oconnor" (and a company's "ltd" is "limited")
create function public.outreach_join(t text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(replace(t || ' ', ' ltd ', ' limited '), '\m(o|mc|mac|fitz|van|von|de|den|der|del|della|di|da|dos|du|la|le|st|te|ten|ter) (?=[a-z]{2})| $', '\1', 'g')
$$;
-- plainly the same name, for "do not contact": as above, or the same letters spaced another way ("Van Dyke", "Vandyke"; "Mary Ann", "Maryann")
create function public.outreach_same(a text, b text) returns boolean language sql immutable set search_path = public as $$
  select public.outreach_fits(a, b) or (position(' ' in a) > 0 and position(' ' in b) > 0 and (replace(a, ' ', '') = replace(b, ' ', '')
    or public.outreach_fits(public.outreach_join(a), public.outreach_join(b))))
$$;
-- could be the same name: one word that is one of the other's (a surname alone, a first name alone), or the same surname with an initial or a
-- short form for the first name ("J Example", "Jon Example", "Jonathan Example"), however the surname is spaced. The "van" of a surname (a word
-- outreach_join would join on) is never read as a first name, so Peter Van Dyke isn't Maria Van Dyke. Never decided by itself: Tim is asked. Two bodies, or a body and a person, are never a "maybe": "Family Trust" is nobody's surname.
create function public.outreach_maybe(a text, b text) returns boolean language sql immutable set search_path = public as $$
  select exists (select 1 from (values (a, b), (public.outreach_join(a), public.outreach_join(b))) v(a, b), lateral (select string_to_array(v.a, ' ') x, string_to_array(v.b, ' ') y) z
    where case when cardinality(x) < 2 or cardinality(y) < 2 then x && y and length(v.a) > 1 and length(v.b) > 1
      else exists (select 1 from unnest(x) w(t) where length(w.t) > 1 and w.t = any (y) and (w.t = x[cardinality(x)] or w.t = y[cardinality(y)])
        and exists (select 1 from unnest(x) with ordinality p(t, o), unnest(y) with ordinality q(t, o) where p.t <> w.t and q.t <> w.t and (starts_with(p.t, q.t) or starts_with(q.t, p.t))
          and (p.o = 1 or position(' ' in public.outreach_join(p.t || ' aa')) > 0) and (q.o = 1 or position(' ' in public.outreach_join(q.t || ' aa')) > 0))) end)
    and not public.outreach_body(a) and not public.outreach_body(b)
$$;
-- an address ready for the portal's own matching: every dash one dash, and no spaces inside "9/9 - 9" or "9 / 11-13"
create function public.outreach_clean(t text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(public.lead_addr(translate(coalesce(t, ''), U&'\2010\2011\2012\2013\2014\2212', '------')), '([0-9][a-z]?)\s*([/-])\s*(?=[0-9])', '\1\2', 'gi')
$$;
-- one address however it is spaced: the portal's own key (sales_addr_key), the suburb without its spaces ("Rb Vale" and "Rbvale") and
-- never left on the end of the street. Before the "|" is the number and street alone (outreach_place).
create function public.outreach_key(p_address text, p_suburb text) returns text language plpgsql immutable set search_path = public as $$
declare k text := public.sales_addr_key(public.outreach_clean(p_address), p_suburb); w text[]; sb text; n int; i int;
begin
  if k is null then return null; end if;
  w := string_to_array(split_part(k, '|', 1), ' '); sb := replace(split_part(k, '|', 2), ' ', ''); n := cardinality(w);
  for i in reverse n..3 loop if array_to_string(w[i:n], '') = sb then w := w[1:i - 1]; exit; end if; end loop;
  return array_to_string(w, ' ') || '|' || sb;
end $$;
create function public.outreach_place(p_key text) returns text language sql immutable set search_path = public as $$ select split_part(p_key, '|', 1) $$;
-- the house number an address is walked by: the last of "2/14", "9/9-9"
create function public.outreach_house(p_key text) returns int language sql immutable set search_path = public as $$
  select case when split_part(p_key, ' ', 1) ~ '^(lot)?([a-z]/)?[0-9]+[a-z]?([/-][0-9]+[a-z]?)*$' then substring(split_part(p_key, ' ', 1) from '([0-9]{1,7})[a-z]?$')::int end
$$;
-- every word the names on a title hold, folded, and every whole name: as it is, with its surname joined, and with no spaces at all. Two names
-- that could be the same person always share one of these, so this is what a stop's rows are found by.
create function public.outreach_words(p_names text, p_folds text[]) returns text[] language sql immutable set search_path = public as $$
  select coalesce(array_agg(distinct x), '{}') from unnest(string_to_array(public.directory_fold(p_names), ' ') || string_to_array(array_to_string(p_folds, ' '), ' ') || p_folds
    || string_to_array(public.outreach_join(array_to_string(p_folds, ' | ')), ' ') || array(select replace(f.t, ' ', '') from unnest(p_folds) f(t))) x where x not in ('', '|')
$$;
-- the street as it was written, without the number: "2/14 Sample Street, Hilltop" is "Sample Street"
create function public.outreach_street(t text) returns text language sql immutable set search_path = public as $$
  select btrim(split_part(regexp_replace(public.outreach_clean(t), '^((flat|unit|apartment|apt|lot)\.?\s*([0-9]+[a-z]?|[a-z])\y\s*[,/]?\s*)?(([a-z]/)?[0-9]+[a-z]?([/-][0-9]+[a-z]?)*\s+([a-z]\s+)?)?', '', 'i'), ',', 1))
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
  addr_key text not null,                          -- outreach_key: the portal's own matching
  names text not null default '' check (length(names) <= 500),   -- as on the title
  people text[] not null default '{}',             -- the same, one each
  aside jsonb not null default '{}'::jsonb,        -- the ones a "do not contact" isn't for unless he says so, each with why (outreach_aside)
  folds text[] not null default '{}',              -- the same folded, and every word of the names as given: what a stop is held against
  name_words text[] not null default '{}',
  names_on_letter text not null default '',
  note text not null default '' check (length(note) <= 2000),
  send text not null default 'send' check (send in ('send', 'check', 'left_out')),
  why text not null default '' check (why in ('', 'agent', 'trustee', 'lately', 'twice', 'stop', 'maybe', 'tim')),
  flags jsonb not null default '[]'::jsonb check (jsonb_typeof(flags) = 'array'),
  send_choice text check (send_choice in ('send', 'leave_out')),
  name_choice text check (name_choice in ('off', 'all')),
  send_at timestamptz not null default now(),      -- when send last changed
  delivered_on date,
  undelivered text not null default '' check (length(undelivered) <= 300),
  came_back_on date,
  ticked_at timestamptz,                           -- the newest tap on it, so a page can say which one it had seen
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
  device text check (length(device) <= 64),        -- which phone or computer, and its own count of its taps
  tap_no bigint,
  by_email text not null check (length(by_email) <= 254),
  created_at timestamptz not null default now()
);
create index outreach_events_row_idx on public.outreach_events (row_id, at, seq);
create trigger outreach_events_keep before update or delete on public.outreach_events for each row execute function public.no_change();

create table public.outreach_stops (
  id uuid primary key default gen_random_uuid(),
  names text not null check (length(names) between 1 and 500),
  folds text[] not null check (cardinality(folds) >= 1),
  name_words text[] not null default '{}',         -- outreach_words of them, as on a row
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
create function public.outreach_event(p_row uuid, p_kind text, p_at timestamptz, p_on date, p_data jsonb, p_key text, p_dev text default null, p_no bigint default null) returns boolean
language plpgsql security definer set search_path = public as $$
declare n bigint;
begin
  insert into public.outreach_events (row_id, kind, at, on_date, data, client_key, by_email, device, tap_no) values (p_row, p_kind, least(p_at, now()), p_on, coalesce(p_data, '{}'::jsonb), p_key, public.outreach_by(), p_dev, p_no)
  on conflict (client_key) do nothing returning seq into n;
  return n is not null;
end $$;
-- when a tap counts from. The phone says when, but its clock may be slow or put right between two taps: a tap is never before what that
-- phone had already seen on the row (p_seen), and one phone's own taps are kept in the order it counted them, whichever arrives first.
create function public.outreach_tap_at(p_row uuid, p_at timestamptz, p_seen timestamptz, p_dev text, p_no bigint) returns timestamptz language plpgsql stable set search_path = public as $$
declare v timestamptz := least(greatest(p_at, p_seen), now()); lo timestamptz; hi timestamptz;
begin
  if p_dev is not null and p_no is not null then
    select max(e.at) filter (where e.tap_no < p_no), min(e.at) filter (where e.tap_no > p_no) into lo, hi from public.outreach_events e where e.row_id = p_row and e.device = p_dev;
    v := greatest(v, lo); if hi is not null then v := least(v, hi - interval '1 microsecond'); end if;
  end if;
  return v;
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
declare c text[] := array(select f->>'code' from jsonb_array_elements(p_flags) f where not coalesce((f->>'ok')::boolean, false));
begin
  if 'stop' = any (c) then send := 'left_out'; why := 'stop'; return; end if;
  why := case when 'maybe' = any (c) then 'maybe' when 'agent' = any (c) then 'agent' when 'lately' = any (c) then 'lately' when 'twice' = any (c) then 'twice' else '' end;
  if p_send = 'leave_out' then send := 'left_out'; why := coalesce(nullif(why, ''), 'tim'); return; end if;
  -- "send anyway" was about an agent or an earlier letter: it never answers for someone who may have asked not to be contacted
  if why = 'maybe' or (why <> '' and p_send is null) then send := 'check'; return; end if;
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
    else b := case when coalesce((e.data->>'off')::boolean, false) then null else e.on_date end; end if;   -- it didn't come back after all: as it was before
  end loop;
  select coalesce(jsonb_object_agg(q.kind, q.on_date), '{}'::jsonb) into m from (select distinct on (x.kind) x.kind, case when coalesce((x.data->>'off')::boolean, false) then null else x.on_date end on_date
    from public.outreach_events x where x.row_id = p_row and x.kind in ('appointment_set', 'appointment_run', 'listed', 'sold') order by x.kind, x.at desc, x.seq desc) q;
  update public.outreach_rows set delivered_on = d, undelivered = u, came_back_on = b, appointment_on = (m->>'appointment_set')::date, appointment_run_on = (m->>'appointment_run')::date,
    listed_on = (m->>'listed')::date, sold_on = (m->>'sold')::date,
    ticked_at = (select max(x.at) from public.outreach_events x where x.row_id = p_row and x.kind in ('delivered', 'not_delivered', 'undone', 'came_back', 'appointment_set', 'appointment_run', 'listed', 'sold')) where id = p_row;
end $$;
-- still to walk (and to print). One who has replied has had it, or doesn't need it, whether or not it was ever ticked
create function public.outreach_to_walk(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select r.send = 'send' and r.delivered_on is null and r.undelivered = '' and r.came_back_on is null and r.outcome is null and r.replied_at is null
$$;
-- closed without going, or without anyone knowing it went (the tracker's "not_sent"): not a letter sent, in any count
create function public.outreach_not_sent(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select coalesce(r.outcome = 'closed', false) and r.delivered_on is null and r.undelivered = '' and r.came_back_on is null and r.replied_at is null
$$;
-- why one that is held back can't be ticked
create function public.outreach_refused(r public.outreach_rows) returns text language sql immutable set search_path = public as $$
  select case when r.why = 'stop' then 'They have asked not to be contacted, so this one is left out' when r.send = 'check' then 'Check this one first' else 'This one is left out' end
$$;
-- held back: someone on it asked not to be contacted, and it stands (what the flags say, never what was said last on the row)
create function public.outreach_held(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select exists (select 1 from jsonb_array_elements(r.flags) f where f->>'code' = 'stop' and not coalesce((f->>'ok')::boolean, false))
$$;
-- waiting for Tim to check it
create function public.outreach_to_check(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select r.send = 'check' and r.delivered_on is null and r.outcome is null
$$;
-- a reply Tim hasn't said what to do with
create function public.outreach_needs_next(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select r.replied_at is not null and r.outcome is null and not public.outreach_held(r)
$$;
-- a batch is finished once nothing is left to walk or to check (always the last lock taken, in id order)
create function public.outreach_settle(p_batches uuid[]) returns void language plpgsql security definer set search_path = public as $$
declare b uuid; fin boolean;
begin
  for b in select distinct x from unnest(p_batches) x where x is not null order by x loop
    perform 1 from public.outreach_batches where id = b for no key update;
    select count(*) filter (where r.send <> 'left_out' or r.delivered_on is not null) > 0 and count(*) filter (where public.outreach_to_walk(r) or public.outreach_to_check(r)) = 0 into fin from public.outreach_rows r where r.batch_id = b;
    update public.outreach_batches set finished_at = case when fin then coalesce(finished_at, now()) end where id = b and (finished_at is not null) is distinct from fin;
  end loop;
end $$;
-- how a stop bears on an address and the names on it: 2, it is them (left out); 1, it could be (to check); 0, nothing to do with them.
--   2  a name that is plainly the same (outreach_same), at any address; or the same single word at the same address
--   1  their number and street, whatever the name and however the suburb was typed (another suburb is for Tim to say); a name that could be
--      theirs (outreach_maybe); or every word of their name somewhere in the names as given, however those were split up
create function public.outreach_stop_level(p_stop text[], p_stop_key text, p_folds text[], p_words text[], p_key text) returns int language sql immutable set search_path = public as $$
  select case when exists (select 1 from unnest(p_folds) a(t), unnest(p_stop) b(t) where public.outreach_same(a.t, b.t)) or (p_key = p_stop_key and p_folds && p_stop) then 2
    when public.outreach_place(p_key) = public.outreach_place(p_stop_key) then 1
    when exists (select 1 from unnest(p_folds) a(t), unnest(p_stop) b(t) where public.outreach_maybe(a.t, b.t)) then 1
    when exists (select 1 from unnest(p_stop) b(t) where position(' ' in b.t) > 0 and string_to_array(b.t, ' ') <@ p_words) then 1
    else 0 end
$$;
-- what a row carries for it. here: the same address; near: the same number and street with the suburb another way.
create function public.outreach_stop_flag(s public.outreach_stops, p_key text, p_level int) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('code', case p_level when 2 then 'stop' else 'maybe' end, 'stop', s.id, 'who', jsonb_build_array(s.names), 'on', s.asked_on, 'here', p_key is not distinct from s.addr_key)
    || case when p_key is distinct from s.addr_key and public.outreach_place(p_key) = public.outreach_place(s.addr_key) then jsonb_build_object('near', s.address) else '{}'::jsonb end
$$;
-- the rows those names and that address bear on, and the row they asked on (theirs whatever name is on it). Only a row that shares a word
-- of the name (outreach_words), or the number and street, is looked at closely.
create function public.outreach_stop_rows(p_folds text[], p_key text, p_row uuid) returns table (id uuid, lv int) language sql stable security definer set search_path = public as $$
  select z.id, z.lv from (select x.id, case when x.id = p_row then 2 else public.outreach_stop_level(p_folds, p_key, x.folds, x.name_words, x.addr_key) end lv
    from public.outreach_rows x where x.id = p_row or x.name_words && (select public.outreach_words('', p_folds)) or split_part(x.addr_key, '|', 1) = split_part(p_key, '|', 1)) z where z.lv > 0
$$;
-- all of them held in id order before any is written. Called with the advisory lock held, so no batch can add one meanwhile.
create function public.outreach_stop_hold(p_folds text[], p_key text, p_row uuid) returns void language plpgsql security definer set search_path = public as $$
declare ids uuid[] := array(select h.id from public.outreach_stop_rows(p_folds, p_key, p_row) h);
begin perform 1 from public.outreach_rows x where x.id = any (ids) order by x.id for update; end $$;
-- the stop put on every one of them, whatever has happened to it: delivered, not delivered, closed or a lead. p_row: the row they asked
-- on. The rows are held already (outreach_stop_hold, or the filing's own).
create function public.outreach_stop_apply(p_stop uuid, p_row uuid) returns uuid[] language plpgsql security definer set search_path = public as $$
declare s public.outreach_stops; r public.outreach_rows; q record; now_ text; bs uuid[] := '{}';
begin
  select * into s from public.outreach_stops where id = p_stop;
  for q in select h.id, h.lv from public.outreach_stop_rows(s.folds, s.addr_key, p_row) h order by h.id loop
    select * into r from public.outreach_rows where id = q.id for update;
    -- flagged already: left as it is, except that the row they asked on is never only a "maybe" or "a different person"
    if r.flags @> jsonb_build_array(jsonb_build_object('stop', s.id)) then
      if q.id is distinct from p_row or exists (select 1 from jsonb_array_elements(r.flags) f where f->>'stop' = s.id::text and f->>'code' = 'stop' and not coalesce((f->>'ok')::boolean, false)) then continue; end if;
      update public.outreach_rows set flags = coalesce((select jsonb_agg(f order by o) from jsonb_array_elements(flags) with ordinality z(f, o) where f->>'stop' is distinct from s.id::text), '[]'::jsonb) where id = r.id;
    end if;
    update public.outreach_rows set flags = flags || public.outreach_stop_flag(s, r.addr_key, q.lv) where id = r.id;
    perform public.outreach_send_set(r.id); bs := bs || r.batch_id;
    if r.delivered_on is null and r.outcome is null then
      select x.why into now_ from public.outreach_rows x where x.id = r.id;
      if now_ = 'stop' and r.why <> 'stop' then perform public.outreach_event(r.id, 'left_out', now(), public.outreach_today(), jsonb_build_object('why', 'stop', 'who', s.names), null);
      elsif now_ = 'maybe' and r.why <> 'maybe' then perform public.outreach_event(r.id, 'decided', now(), public.outreach_today(), '{"do": "maybe"}'::jsonb, null); end if;
    end if;
  end loop;
  return bs;
end $$;
-- the names a stop is kept under
create function public.outreach_stop_folds(p_names text, p_people text[]) returns text[] language sql immutable set search_path = public as $$
  select case when cardinality(q.f) = 0 then array[public.directory_fold(p_names)] else q.f end from (select array(select distinct x from unnest(public.outreach_folds(p_people)) x order by x) f) q
$$;
-- a stop put on (the same names at the same address once only; whose record it is is added when he says)
create function public.outreach_stop_put(p_names text, p_people text[], p_address text, p_key text, p_contact uuid, p_row uuid, p_why text, p_on date) returns uuid
language plpgsql security definer set search_path = public as $$
declare f text[] := public.outreach_stop_folds(p_names, p_people); s public.outreach_stops; sid uuid;
begin
  select x.* into s from public.outreach_stops x where x.lifted_at is null and x.folds = f and x.addr_key is not distinct from p_key and (p_contact is null or x.contact_id is null or x.contact_id = p_contact or x.row_id = p_row)
    order by (x.contact_id is not distinct from p_contact) desc, x.created_at, x.id limit 1;
  if s.id is not null then
    if s.contact_id is null and p_contact is not null then update public.outreach_stops set contact_id = p_contact where id = s.id; end if;
    return s.id;
  end if;
  insert into public.outreach_stops (names, folds, name_words, address, addr_key, contact_id, row_id, why, asked_on, created_by)
  values (left(p_names, 500), f, public.outreach_words('', f), p_address, p_key, p_contact, p_row, p_why, coalesce(p_on, public.outreach_today()), public.outreach_by()) returning id into sid;
  return sid;
end $$;

-- ═══════════════ filing a batch ═══════════════
create function public.outreach_said_ok(t text) returns boolean language sql immutable set search_path = public as $$ select t in ('offer', 'later', 'appraisal', 'not_selling', 'came_back', 'stop') $$;
create function public.agent_outreach_file(p_batch jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare bk text; nm text; k text; sb text; pr date; b public.outreach_batches; again boolean := false; skipped jsonb := '[]'::jsonb; x jsonb; h jsonb; n int := 0; todo jsonb := '[]'::jsonb; seen jsonb := '{}'::jsonb;
  ad text; rsb text; ky text; nms text; ppl text[]; sd text; nt text; w int; e text; same int := 0; added int := 0; sps uuid[] := '{}'; i int; bs uuid[] := '{}';
  rec record; fl jsonb; rid uuid; parts jsonb; srow uuid[] := '{}'; sids uuid[]; alone jsonb := '[]'::jsonb; d date; hon date; hsaid text; hhow text; bad text; f text; td date := public.outreach_today(); hist boolean; t0 timestamptz;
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
    ky := case when bad is null and length(ad) >= 3 then public.outreach_key(ad, rsb) end;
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
      if coalesce(h->'not_sent', 'true') <> 'true' then bad := 'not_sent is true, or left out'; end if;
      if h ? 'not_sent' and concat(h->>'delivered_on', h->>'came_back_on', btrim(h->>'not_delivered'), h->>'replied_on', h->>'how', h->>'said') <> '' then bad := 'It can''t be not sent when it was delivered or answered'; end if;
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

  -- everyone named, held against the lists in one go. A letter already delivered is flagged only for "do not contact": should its tick ever
  -- come off, it is still left out. (Who is an agent or a lawyer is still looked up for it, so a reply later asks for the right people.)
  for rec in
    with r as materialized (select (t->>'n')::int n, t, coalesce(t->'history'->>'delivered_on', '') <> '' hist, array(select jsonb_array_elements_text(t->'people')) ppl from jsonb_array_elements(todo) t),
    who as materialized (select r.n, p.t nm, public.directory_fold(p.t) fo from r, unnest(r.ppl) p(t)),
    wd as materialized (select distinct who.fo, w.t from who, unnest(string_to_array(who.fo, ' ')) w(t) where position(' ' in who.fo) > 0),
    ag as materialized (select public.directory_fold(l.name) fo, min(l.agency) agency from public.directory_licensees_read() l where not l.own group by 1),
    lw as materialized (select distinct public.directory_fold(l.name) fo from public.directory_lawyers_read() l),
    agh as materialized (select q.fo, min(q.agency) agency from (select wd.fo, ag.fo ao, ag.agency from ag, unnest(string_to_array(ag.fo, ' ')) w(t) join wd on wd.t = w.t group by 1, 2, 3 having count(distinct w.t) >= 2) q where public.outreach_fits(q.fo, q.ao) group by q.fo),
    lwh as materialized (select distinct q.fo from (select wd.fo, lw.fo lo from lw, unnest(string_to_array(lw.fo, ' ')) w(t) join wd on wd.t = w.t group by 1, 2 having count(distinct w.t) >= 2) q where public.outreach_fits(q.fo, q.lo)),
    st as materialized (select s2 from public.outreach_stops s2 where s2.lifted_at is null),
    -- only a stop that shares a word of a name, or the number and street, can bear on a row
    ro as materialized (select q.n, q.fo, public.outreach_words(q.nm, q.fo) wo from (select r.n, r.t->>'names' nm, public.outreach_folds(r.ppl) fo from r) q),
    rw as materialized (select ro.n, w.t from ro, unnest(ro.wo) w(t)),
    sw as materialized (select distinct (st.s2).id sid, w.t from st, unnest((st.s2).name_words) w(t)),
    near as materialized (select rw.n, sw.sid from rw join sw on sw.t = rw.t union select r.n, (st.s2).id from r join st on public.outreach_place((st.s2).addr_key) = public.outreach_place(r.t->>'key')),
    hits as materialized (select z.n, jsonb_agg(public.outreach_stop_flag(z.s2, z.k2, z.lv) order by (z.s2).asked_on, (z.s2).id) fl from (select r.n, st.s2, r.t->>'key' k2, public.outreach_stop_level((st.s2).folds, (st.s2).addr_key, ro.fo, ro.wo, r.t->>'key') lv
        from near join r on r.n = near.n join ro on ro.n = near.n join st on (st.s2).id = near.sid) z where z.lv > 0 group by z.n)
    select r.n, r.t, r.hist, r.ppl, (select ro.fo from ro where ro.n = r.n) fo, (select ro.wo from ro where ro.n = r.n) wo,
      case when not r.hist then (select jsonb_build_object('code', 'agent', 'who', jsonb_agg(who.nm order by who.nm)) from who join agh on agh.fo = who.fo where who.n = r.n having count(*) > 0) end ag,
      case when not r.hist and cardinality(r.ppl) >= 3 then (select jsonb_build_object('code', 'trustee', 'who', jsonb_agg(who.nm order by who.nm), 'others', cardinality(r.ppl) - count(*)) from who join lwh on lwh.fo = who.fo where who.n = r.n having count(*) > 0) end lw,
      public.outreach_aside(r.ppl, array(select who.nm from who where who.n = r.n and cardinality(r.ppl) >= 3 and who.fo in (select lwh.fo from lwh)), array(select who.nm from who where who.n = r.n and who.fo in (select agh.fo from agh))) aside,
      (select hits.fl from hits where hits.n = r.n) st,
      case when not r.hist and k = 'letter' then (select jsonb_build_object('code', 'lately', 'on', o.delivered_on, 'batch', ob.name) from public.outreach_rows o join public.outreach_batches ob on ob.id = o.batch_id
         where o.addr_key = r.t->>'key' and o.batch_id <> b.id and ob.kind = 'letter' and o.came_back_on is null and o.delivered_on > (td - interval '6 months')::date order by o.delivered_on desc limit 1) end lt,
      -- a letter to the same address still to go in another batch: he would leave two in one letterbox
      case when not r.hist and k = 'letter' then (select jsonb_build_object('code', 'twice', 'batch', ob.name) from public.outreach_rows o join public.outreach_batches ob on ob.id = o.batch_id
         where o.addr_key = r.t->>'key' and o.batch_id <> b.id and ob.kind = 'letter' and ob.finished_at is null and (public.outreach_to_walk(o) or (public.outreach_to_check(o) and o.undelivered = '')) order by ob.created_at, ob.id limit 1) end tw
      from r order by r.n
  loop
    x := rec.t; h := case when jsonb_typeof(x->'history') = 'object' then x->'history' end; hist := rec.hist; ad := x->>'address';
    fl := coalesce(rec.st, '[]'::jsonb); foreach parts in array array[rec.ag, rec.lt, rec.tw, rec.lw] loop if parts is not null then fl := fl || jsonb_build_array(parts); end if; end loop;
    -- a name of one word can't be held against anyone: it is named in the answer, so it is never passed over in silence
    if not hist then select alone || coalesce(jsonb_agg(jsonb_build_object('n', rec.n, 'address', ad, 'name', y.t) order by y.o), '[]'::jsonb) into alone from unnest(rec.ppl) with ordinality y(t, o) where position(' ' in public.directory_fold(y.t)) = 0; end if;
    insert into public.outreach_rows (batch_id, walk, address, suburb, street, house_no, side, addr_key, names, people, aside, folds, name_words, names_on_letter, note, flags)
    values (b.id, (x->>'walk')::int, ad, x->>'suburb', public.outreach_street(ad), public.outreach_house(x->>'key'), x->>'side', x->>'key', x->>'names', rec.ppl, rec.aside, rec.fo, rec.wo, x->>'names', x->>'note', fl) returning id into rid;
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
    if hsaid = 'stop' then ppl := public.outreach_askers(rec.ppl, rec.aside); srow := srow || rid; sps := sps || public.outreach_stop_put(coalesce(nullif(array_to_string(ppl, ' and '), ''), nullif(x->>'names', ''), ad), ppl, public.outreach_full(ad, x->>'suburb'), x->>'key', null, rid, coalesce(btrim(h->>'note'), ''), hon); d := coalesce(d, hon); end if;
    if h ? 'not_sent' then d := coalesce(d, least(coalesce(b.printed_on, td), td)); end if;
    if d is not null then
      perform public.outreach_event(rid, 'closed', least((d + time '14:00') at time zone 'Pacific/Auckland', now()), d, case when h ? 'not_sent' then '{"why": "not_sent"}' else '{}' end::jsonb, null);
      update public.outreach_rows set outcome = 'closed', closed_at = least((d + time '14:00') at time zone 'Pacific/Auckland', now()) where id = rid;
    end if;
  end loop;
  -- anyone in this load who asked not to be contacted holds for every letter still to go, this batch's too
  -- and every one of those letters is held first, in id order, before any is written
  if cardinality(sps) > 0 then
    sids := array(select distinct h.id from public.outreach_stops y, public.outreach_stop_rows(y.folds, y.addr_key, null) h where y.id = any (sps));
    perform 1 from public.outreach_rows x3 where x3.id = any (sids || srow) order by x3.id for update;
    for i in 1..cardinality(sps) loop bs := bs || public.outreach_stop_apply(sps[i], srow[i]); end loop;
  end if;
  perform public.outreach_settle(bs || b.id);
  return (select jsonb_build_object('batch_id', b.id, 'name', b.name, 'already', again, 'added', added, 'same', same, 'skipped', skipped, 'rows', count(*), 'to_check', count(*) filter (where public.outreach_to_check(r)),
    'left_out', count(*) filter (where r.send = 'left_out' and r.delivered_on is null), 'one_word', alone) from public.outreach_rows r where r.batch_id = b.id);
end $$;

-- ═══════════════ reading ═══════════════
create function public.outreach_row_json(r public.outreach_rows) returns jsonb language sql stable set search_path = public as $$
  select to_jsonb(r) - array['hay', 'people', 'folds', 'name_words', 'send_choice', 'name_choice', 'send_at', 'created_at', 'updated_at', 'addr_key']
    || jsonb_build_object('people', to_jsonb(r.people), 'askers', to_jsonb(public.outreach_askers(r.people, r.aside, r.name_choice)), 'to_walk', public.outreach_to_walk(r), 'needs_next', public.outreach_needs_next(r), 'not_sent', public.outreach_not_sent(r), 'send_choice', r.send_choice, 'name_choice', r.name_choice)
$$;
create function public.outreach_batch_json(b public.outreach_batches) returns jsonb language sql stable set search_path = public as $$
  select to_jsonb(b) - array['created_by', 'batch_key'] || (select jsonb_build_object('total', count(*) filter (where (r.send = 'send' and not public.outreach_not_sent(r)) or r.delivered_on is not null), 'delivered', count(*) filter (where r.delivered_on is not null),
      'to_walk', count(*) filter (where public.outreach_to_walk(r)), 'undelivered', count(*) filter (where r.undelivered <> ''), 'came_back', count(*) filter (where r.came_back_on is not null),
      'replies', count(*) filter (where r.replied_at is not null), 'to_check', count(*) filter (where public.outreach_to_check(r)), 'left_out', count(*) filter (where r.send = 'left_out' and r.delivered_on is null))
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
    'events', (select coalesce(jsonb_agg(to_jsonb(e) - array['by_email', 'client_key', 'created_at', 'row_id', 'device', 'tap_no'] order by e.at desc, e.seq desc), '[]'::jsonb) from public.outreach_events e where e.row_id = r.id),
    'letters', (select coalesce(jsonb_agg(public.outreach_row_json(o) || jsonb_build_object('batch', ob.name, 'kind', ob.kind, 'printed_on', ob.printed_on,
        'events', (select coalesce(jsonb_agg(to_jsonb(e) - array['by_email', 'client_key', 'created_at', 'row_id', 'device', 'tap_no'] order by e.at desc, e.seq desc), '[]'::jsonb) from public.outreach_events e where e.row_id = o.id))
        order by coalesce(o.delivered_on, ob.printed_on, ob.created_at::date) desc, ob.created_at desc), '[]'::jsonb)
      from public.outreach_rows o join public.outreach_batches ob on ob.id = o.batch_id where o.addr_key = r.addr_key and o.id <> r.id),
    'stops', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'names', s.names, 'asked_on', s.asked_on, 'contact_id', s.contact_id, 'here', s.addr_key is not distinct from r.addr_key) order by s.asked_on desc, s.id), '[]'::jsonb)
      from public.outreach_stops s where s.lifted_at is null and exists (select 1 from jsonb_array_elements(r.flags) f where f->>'stop' = s.id::text and f->>'code' = 'stop' and not coalesce((f->>'ok')::boolean, false))),
    'lead', (select jsonb_build_object('id', l.id, 'place', coalesce(nullif(p.address, ''), l.place), 'status', l.status) from public.leads l left join public.properties p on p.id = l.property_id where l.id = r.lead_id),
    'contact', (select jsonb_build_object('id', c.id, 'name', public.contact_who(c), 'archived', c.archived_at is not null) from public.crm_contacts c where c.id = r.contact_id),
    'matches', jsonb_build_object(
      'people', (select coalesce(jsonb_agg(jsonb_build_object('id', q.contact_id, 'name', q.name, 'by_name', q.by_name) order by q.by_name desc, q.name, q.contact_id), '[]'::jsonb) from public.outreach_people_like(r.people, r.phone, r.email) q),
      'homes', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'address', p.address, 'file', not p.profile_only) order by p.created_at, p.id), '[]'::jsonb) from public.properties p where p.address <> '' and public.appraisal_addr_same(p.address, fa) and not public.property_is_removed(p.id)),
      'leads', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'place', coalesce(nullif(p.address, ''), l.place)) order by l.created_at desc), '[]'::jsonb) from public.leads l join public.properties p on p.id = l.property_id
        where l.status = 'open' and l.id is distinct from r.lead_id and p.address <> '' and public.appraisal_addr_same(p.address, fa) and not public.property_is_removed(p.id))));
end $$;

-- ═══════════════ ticks ═══════════════
-- { ticks: [{ row, what, on, at, why, off, client_key, device, n, seen }] }. what: delivered, undo, not_delivered (why), came_back,
-- appointment_run, appointment_set, listed, sold (off: true takes one of those five off); or { what: 'rest', batch, rows, on, at, client_key }:
-- the letters in rows (the ones his page showed) are delivered, or every one still to walk when rows is left out. Each tick answers for itself, so
-- one that is refused never holds up the others. The newest tap for a row wins by when it was tapped (outreach_fold_row); device and n (its
-- own count) and seen (the row's ticked_at on his page) keep that true on a phone whose clock is wrong (outreach_tap_at).
-- rows: every row the list was about as it is now, whether the tick was new, sent again or refused, so his page is always put right.
create function public.agent_outreach_mark(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare t jsonb; ts jsonb; jobs jsonb := '[]'::jsonb; ids uuid[]; n int := 0; what text; ck text; rid uuid; bid uuid; r public.outreach_rows; at_ timestamptz; on_ date; td date := public.outreach_today(); why text; done jsonb := '[]'::jsonb; hit uuid[] := '{}'; about uuid[] := '{}'; dev text; no_ bigint; seen timestamptz; eff timestamptz; had boolean; bs uuid[]; only_ uuid[]; k int; kd text; dat jsonb; sk jsonb;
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
    dev := null; no_ := null; if coalesce(t->>'device', '') ~ '^[A-Za-z0-9_-]{1,64}$' and coalesce(t->>'n', '') ~ '^[0-9]{1,15}$' then dev := t->>'device'; no_ := (t->>'n')::bigint; end if;
    seen := case when coalesce(t->>'seen', '') <> '' then public.outreach_at(t->>'seen') end;
    if what = 'rest' then
      bid := public.outreach_uuid(t->>'batch');
      if not exists (select 1 from public.outreach_batches where id = bid) then done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', false, 'why', 'That batch isn''t here'); continue; end if;
      only_ := case when jsonb_typeof(t->'rows') = 'array' then array(select public.outreach_uuid(e #>> '{}') from jsonb_array_elements(t->'rows') e) end;
      -- sent again (its answer was lost): the letters it marked the first time have its key already, and come back in the answer
      had := false;
      for rid in select e.row_id from public.outreach_rows x join public.outreach_events e on e.client_key = ck || ':' || x.id::text where x.batch_id = bid loop had := true; about := about || rid; end loop;
      if only_ is not null then about := about || array(select x.id from public.outreach_rows x where x.batch_id = bid and x.id = any (only_)); end if;
      -- the letters his page showed are each marked by the same rule as a tick of their own. A newer tap on one stays; one that is held back, or
      -- couldn't be delivered, is named in the answer (skipped), so none he had put in a letterbox goes missing without a word
      sk := '[]'::jsonb;
      for r in select x.* from public.outreach_rows x where x.batch_id = bid and (x.id = any (only_) or (only_ is null and public.outreach_to_walk(x) and x.send_at <= at_)) order by x.walk, x.id loop
        eff := public.outreach_tap_at(r.id, at_, seen, dev, no_);
        if r.delivered_on is not null or r.came_back_on is not null or exists (select 1 from public.outreach_events e where e.row_id = r.id and ((e.kind in ('delivered', 'not_delivered', 'undone', 'came_back') and e.at > eff) or e.client_key = ck || ':' || r.id::text)) then continue; end if;
        why := case when r.send <> 'send' and at_ >= r.send_at then public.outreach_refused(r) when r.undelivered <> '' then 'It is marked "couldn''t deliver"' end;
        if why is not null then sk := sk || jsonb_build_object('row', r.id, 'address', r.address, 'why', why); continue; end if;
        if public.outreach_event(r.id, 'delivered', eff, on_, '{"rest": true}'::jsonb, ck || ':' || r.id::text, dev, no_) then hit := hit || r.id; k := k + 1; perform public.outreach_fold_row(r.id); end if;
      end loop;
      done := done || (jsonb_build_object('n', n, 'client_key', ck, 'ok', true, 'marked', k) || case when had then '{"already": true}'::jsonb else '{}'::jsonb end || case when sk <> '[]' then jsonb_build_object('skipped', sk) else '{}'::jsonb end); continue;
    end if;
    rid := public.outreach_uuid(t->>'row'); select * into r from public.outreach_rows where id = rid;
    kd := case what when 'undo' then 'undone' else what end; dat := '{}'::jsonb; if r.id is not null then about := about || r.id; end if;
    if r.id is null then why := 'That address isn''t here';
    elsif kd is null or kd not in ('delivered', 'undone', 'not_delivered', 'came_back', 'appointment_set', 'appointment_run', 'listed', 'sold') then why := 'That isn''t something to tick';
    elsif exists (select 1 from public.outreach_events e where e.client_key = ck and e.row_id = r.id) then done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', true, 'already', true); continue;
    elsif exists (select 1 from public.outreach_events e where e.client_key = ck) then why := 'That tap was already saved on another address';
    -- left out since is no reason to lose a letter that had already gone in the letterbox
    elsif kd in ('delivered', 'not_delivered') and r.send <> 'send' and at_ >= r.send_at then why := public.outreach_refused(r);
    elsif kd = 'not_delivered' and length(coalesce(t->>'why', '')) > 300 then why := 'That is too long';
    end if;
    if why is not null then done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', false, 'why', why); continue; end if;
    if kd = 'not_delivered' then dat := jsonb_build_object('why', btrim(regexp_replace(coalesce(t->>'why', ''), '[[:cntrl:]]', ' ', 'g'))); end if;
    if kd in ('came_back', 'appointment_set', 'appointment_run', 'listed', 'sold') and coalesce(t->'off' = 'true'::jsonb, false) then dat := '{"off": true}'::jsonb; end if;
    perform public.outreach_event(r.id, kd, public.outreach_tap_at(r.id, at_, seen, dev, no_), on_, dat, ck, dev, no_); perform public.outreach_fold_row(r.id); hit := hit || r.id;
    done := done || jsonb_build_object('n', n, 'client_key', ck, 'ok', true);
  end loop;
  bs := array(select distinct x.batch_id from public.outreach_rows x where x.id = any (hit)); perform public.outreach_settle(bs);
  return jsonb_build_object('done', done, 'rows', (select coalesce(jsonb_agg(public.outreach_row_json(x) order by x.id), '[]'::jsonb) from public.outreach_rows x where x.id = any (hit || about)));
end $$;

-- ═══════════════ someone replies ═══════════════
-- { row, how (called, texted, emailed, in_person), said (offer, later, appraisal, not_selling, came_back, stop), note, phone, email, appointment
-- (the day), on, who (for "Do not contact": the names it is for, any on the title; left out, the ones outreach_askers says), client_key }
create function public.agent_outreach_reply(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare rid uuid := public.outreach_uuid(p->>'row'); r public.outreach_rows; ck text := coalesce(p->>'client_key', ''); h text := coalesce(p->>'how', ''); s text := coalesce(p->>'said', ''); nt text; ph text; em text; ap date; at_ timestamptz := public.outreach_at(p->>'at'); on_ date; who text[]; whom text; sid uuid; held boolean; bs uuid[] := '{}'; td date := public.outreach_today();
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
  if s = 'stop' then   -- who it is for (a row's names never change), then this row and every one it will touch, held together
    perform pg_advisory_xact_lock(hashtext('public.outreach')); select * into r from public.outreach_rows where id = rid;
    who := case when jsonb_typeof(p->'who') = 'array' and jsonb_array_length(p->'who') > 0 then array(select x.t from unnest(r.people) with ordinality x(t, o) where p->'who' ? x.t order by x.o) else '{}' end;
    if cardinality(who) = 0 then who := public.outreach_askers(r.people, r.aside, r.name_choice); end if;
    whom := coalesce(nullif(array_to_string(who, ' and '), ''), nullif(r.names, ''), r.address);
    if r.id is not null then perform public.outreach_stop_hold(public.outreach_stop_folds(whom, who), r.addr_key, r.id); end if;
  end if;
  select * into r from public.outreach_rows where id = rid for update;
  if r.id is null then raise exception 'That address isn''t here'; end if;
  if public.outreach_seen(ck, r.id) then return public.agent_outreach_row(r.id) || jsonb_build_object('already_saved', true); end if;
  if s = 'came_back' then
    perform public.outreach_event(r.id, 'came_back', at_, on_, jsonb_strip_nulls(jsonb_build_object('note', nullif(nt, ''))), ck); perform public.outreach_fold_row(r.id);
    update public.outreach_rows set phone = coalesce(nullif(ph, ''), phone), email = coalesce(nullif(em, ''), email) where id = r.id;
  else
    perform public.outreach_event(r.id, 'reply', at_, on_, jsonb_strip_nulls(jsonb_build_object('how', h, 'said', s, 'note', nullif(nt, ''), 'phone', nullif(ph, ''), 'email', nullif(em, ''))), ck);
    -- someone he had closed gets in touch again: it is open again, and asks for a next step. One already a lead or a contact stays so, and
    -- while a "do not contact" stands it stays closed, whatever they say now: Tim lifts that first.
    held := public.outreach_held(r);
    if r.outcome = 'closed' and s <> 'stop' and not held then perform public.outreach_event(r.id, 'reopened', at_, on_, '{}'::jsonb, null); end if;
    update public.outreach_rows set replied_at = greatest(at_, replied_at), how = case when replied_at is null or at_ >= replied_at then h else how end, said = case when replied_at is null or at_ >= replied_at then s else said end,
      phone = coalesce(nullif(ph, ''), phone), email = coalesce(nullif(em, ''), email), outcome = case when outcome = 'closed' and not held then null else outcome end, closed_at = case when held then closed_at end where id = r.id;
    if ap is not null then perform public.outreach_event(r.id, 'appointment_set', at_, ap, '{}'::jsonb, null); perform public.outreach_fold_row(r.id); end if;
    if s = 'stop' then
      sid := public.outreach_stop_put(whom, who, public.outreach_full(r.address, r.suburb), r.addr_key, r.contact_id, r.id, nt, on_);
      perform public.outreach_event(r.id, 'closed', at_, on_, '{"why": "stop"}'::jsonb, null);
      update public.outreach_rows set outcome = coalesce(outcome, 'closed'), closed_at = case when coalesce(outcome, 'closed') = 'closed' then coalesce(closed_at, now()) end where id = r.id;
      bs := public.outreach_stop_apply(sid, r.id);
    end if;
  end if;
  perform public.outreach_settle(bs || r.batch_id);
  return public.agent_outreach_row(r.id);
end $$;

-- ═══════════════ checking before the letters are printed ═══════════════
-- p.do: leave_out, send, lawyer_off, all_names, different (the one who asked not to be contacted, p.stop, is somebody else: that one only)
create function public.agent_outreach_decide(p_row uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.outreach_rows; d text := coalesce(p->>'do', ''); open_ jsonb; f0 jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if d not in ('leave_out', 'send', 'lawyer_off', 'all_names', 'different') then raise exception 'Choose what to do with it'; end if;
  select * into r from public.outreach_rows where id = p_row for update;
  if r.id is null then raise exception 'That address isn''t here'; end if;
  if r.delivered_on is not null then raise exception 'This letter is already delivered'; end if;
  if r.outcome is not null then raise exception 'This one is closed'; end if;
  if d in ('lawyer_off', 'all_names') and not r.flags @> '[{"code": "trustee"}]' then raise exception 'No lawyer was found on this one'; end if;
  if d = 'send' and public.outreach_held(r) then raise exception 'They asked not to be contacted. Lift that first'; end if;
  if d = 'different' then
    select coalesce(jsonb_agg(f order by o), '[]'::jsonb) into open_ from jsonb_array_elements(r.flags) with ordinality q(f, o) where f->>'code' in ('stop', 'maybe') and not coalesce((f->>'ok')::boolean, false) and (coalesce(p->>'stop', '') = '' or f->>'stop' = p->>'stop');
    if jsonb_array_length(open_) = 0 then raise exception 'Nobody here asked not to be contacted'; end if;
    if jsonb_array_length(open_) > 1 then raise exception 'More than one person asked. Say which one is somebody else'; end if;
    f0 := open_->0;
    if f0->>'code' = 'stop' and coalesce((f0->>'here')::boolean, false) then raise exception 'They asked at this very address. Lift it instead, if they have changed their mind'; end if;
    update public.outreach_rows set flags = (select jsonb_agg(case when f->>'stop' = f0->>'stop' then f || '{"ok": true}'::jsonb else f end order by o) from jsonb_array_elements(flags) with ordinality q(f, o)), send_choice = nullif(send_choice, 'leave_out') where id = r.id;
  elsif d in ('leave_out', 'send') then update public.outreach_rows set send_choice = d where id = r.id;
  else update public.outreach_rows set name_choice = case d when 'lawyer_off' then 'off' else 'all' end where id = r.id; end if;
  perform public.outreach_send_set(r.id);
  if (select (x.send, x.names_on_letter, x.flags) is distinct from (r.send, r.names_on_letter, r.flags) or x.send_choice is distinct from r.send_choice or x.name_choice is distinct from r.name_choice from public.outreach_rows x where x.id = r.id) then
    perform public.outreach_event(r.id, 'decided', now(), public.outreach_today(), jsonb_build_object('do', d), null);
  end if;
  perform public.outreach_settle(array[r.batch_id]);
  return (select public.outreach_row_json(x) from public.outreach_rows x where x.id = r.id);
end $$;

-- the number and email on a letter, put on the record in People (the one used, or someone on the lead) of whoever got in touch, through the
-- person page's own function: never twice, and nothing there is changed. Nobody's record fits that name: the one used, when the title names
-- just one ordinary person and Tim picked that record himself (p_given), or its name could be theirs (a lead that was there already may be
-- with a tenant or an earlier owner); otherwise they stay on the letter, where they show. One that somebody else on the title has already is left too.
create function public.outreach_reach(p_row public.outreach_rows, p_lead uuid, p_contact uuid, p_who text, p_given boolean) returns void language plpgsql security definer set search_path = public as $$
declare who text := public.directory_fold(p_who); ppl text[] := array(select x.t from unnest(p_row.people) x(t) where not public.outreach_body(x.t)); cid uuid; m record;
begin
  select c.id into cid from public.crm_contacts c, lateral (select coalesce(max(case when v.t = who then 2 when public.outreach_fits(v.t, who) then 1 end), 0) fit,
      p_given or coalesce(bool_or(public.outreach_fits(v.t, public.directory_fold(ppl[1])) or public.outreach_maybe(v.t, public.directory_fold(ppl[1]))), false) sole from unnest(public.outreach_folds(array[c.display_name, c.legal_name])) v(t)) f
    where c.archived_at is null and (c.id = p_contact or c.id in (select l.contact_id from public.lead_people l where l.lead_id = p_lead)) and (f.fit > 0 or (c.id = p_contact and cardinality(ppl) = 1 and f.sole))
    order by f.fit desc, (c.id = p_contact) desc, c.id limit 1;
  if cid is null then return; end if;
  if cardinality(ppl) = 1 then ppl := '{}'; end if;   -- nobody else to have it
  for m in select v.k, v.t, array[public.crm_norm_value(case v.k when 'email' then 'email' else 'mobile' end, v.t), public.crm_norm_value(v.k, v.t)] norm from (values ('phone', p_row.phone), ('email', p_row.email)) v(k, t)
      where v.t <> '' and (v.k = 'phone' or v.t ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$') loop
    if not exists (select 1 from public.crm_contact_methods x join public.crm_contacts c on c.id = x.contact_id where (x.kind = 'email') = (m.k = 'email') and x.kind in ('email', 'mobile', 'phone') and x.value_norm = any (m.norm) and c.archived_at is null
        and (c.id = cid or public.outreach_any_fits(array(select public.directory_fold(o.t) from unnest(ppl) o(t) where not public.outreach_fits(public.directory_fold(o.t), who)), public.outreach_folds(array[c.display_name, c.legal_name]))))
      then perform public.agent_contact_method(cid, jsonb_build_object('kind', m.k, 'value', m.t, 'got', 'given')); end if;
  end loop;
end $$;

-- ═══════════════ what happens next (Tim's choice, one at a time) ═══════════════
-- p.do lead: { name (which of them got in touch; none, with two or more owners: their number stays on the letter), contact_id or someone_else, property_id or different_home, lead_id (a lead that is there already), step, step_on }
--      contact: { name, contact_id or someone_else }     close: {}     reopen: {}
-- A lead goes through agent_lead_create: its matching, its refusals and its own key, so twice is once.
create function public.agent_outreach_next(p_row uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.outreach_rows; b public.outreach_batches; d text := coalesce(p->>'do', ''); nm text; cid uuid; lid uuid; made jsonb; sd text; other text; people text[]; m record; st text; so date; from_ text; dup uuid; mb text; dbt text; td date := public.outreach_today(); nt text; given boolean := false; gone boolean := false; self text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if d not in ('lead', 'contact', 'close', 'reopen') then raise exception 'Choose what happens next'; end if;
  select * into r from public.outreach_rows where id = p_row for update;
  if r.id is null then raise exception 'That address isn''t here'; end if;
  select * into b from public.outreach_batches where id = r.batch_id;
  if d = 'reopen' then
    if r.outcome is distinct from 'closed' then return public.agent_outreach_row(r.id); end if;
    if public.outreach_held(r) then raise exception 'They asked not to be contacted. Lift that first'; end if;
    update public.outreach_rows set outcome = null, closed_at = null where id = r.id;
    perform public.outreach_event(r.id, 'reopened', now(), td, '{}'::jsonb, null); perform public.outreach_settle(array[r.batch_id]);
    return public.agent_outreach_row(r.id);
  end if;
  if d = 'close' then
    if r.outcome = 'closed' then return public.agent_outreach_row(r.id) || jsonb_build_object('already', true); end if;
    if r.outcome is not null then raise exception 'This one has moved on already'; end if;
    update public.outreach_rows set outcome = 'closed', closed_at = now() where id = r.id;
    perform public.outreach_event(r.id, 'closed', now(), td, '{}'::jsonb, null); perform public.outreach_settle(array[r.batch_id]);
    return public.agent_outreach_row(r.id);
  end if;
  if (d = 'lead' and r.lead_id is not null) or (d = 'contact' and r.outcome = 'contact' and r.contact_id is not null) then return public.agent_outreach_row(r.id) || jsonb_build_object('already', true); end if;
  if d = 'contact' and r.lead_id is not null then raise exception 'This one is a lead already'; end if;
  if public.outreach_held(r) then raise exception 'They asked not to be contacted. Lift that first'; end if;

  if nullif(p->>'lead_id', '') is not null then   -- a lead for this home is there already: this row points at it, and the lead itself doesn't change
    lid := public.outreach_uuid(p->>'lead_id');
    if d <> 'lead' or not exists (select 1 from public.leads l join public.properties q on q.id = l.property_id where l.id = lid and public.appraisal_addr_same(q.address, public.outreach_full(r.address, r.suburb))) then raise exception 'That lead isn''t for this address'; end if;
    select l.contact_id into cid from public.leads l where l.id = lid;
  else
    people := array(select x.t from unnest(r.people) with ordinality x(t, o) where not public.outreach_body(x.t)
      and not (coalesce(r.name_choice, '') = 'off' and exists (select 1 from jsonb_array_elements(r.flags) f, jsonb_array_elements_text(f->'who') w(t) where f->>'code' = 'trustee' and public.directory_fold(w.t) = public.directory_fold(x.t))) order by x.o);
    nm := public.lead_text(p, 'name', 200); if nm = '' then nm := coalesce(people[1], ''); end if;
    -- the person this row was kept as, since put away in People, is no longer anyone to use: it is asked again, as if none were given
    gone := nullif(p->>'contact_id', '') is not null and public.outreach_uuid(p->>'contact_id') = r.contact_id and exists (select 1 from public.crm_contacts where id = r.contact_id and archived_at is not null);
    if nullif(p->>'contact_id', '') is not null and not gone then
      cid := public.outreach_uuid(p->>'contact_id'); given := true;
      if cid is null or not exists (select 1 from public.crm_contacts where id = cid and archived_at is null) then raise exception 'Person not found'; end if;
    elsif not coalesce(p->'someone_else' = 'true'::jsonb, false) then
      select q.* into m from public.outreach_people_like(case when nm = '' then '{}' else array[nm] end, r.phone, r.email) q limit 1;
      if m.contact_id is not null then raise exception using message = format('%s is already in People. Use that record, or say it is someone else', coalesce(nullif(m.name, ''), 'Someone with that number or email')), detail = 'person:' || m.contact_id::text; end if;
    end if;
    -- two or more owners and he didn't say which: the number and email aren't put on the first one's record. They stay on the letter
    if public.lead_text(p, 'name', 200) = '' and (select count(*) from unnest(public.outreach_askers(r.people, r.aside, r.name_choice)) x(t) where not public.outreach_body(x.t)) > 1 then r.phone := ''; r.email := ''; end if;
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
        -- the others on the title, selling together. The one the lead is with already is left out of them: the name he chose when that made
        -- the person, or, when he used a record in People, the one name on the title that is theirs. Anyone else goes on, the name he chose too.
        if not given then self := public.directory_fold(nm);
        else select public.directory_fold(x.t) into self from public.crm_contacts c, unnest(people) with ordinality x(t, o), unnest(array[c.display_name, c.legal_name]) v(t) where c.id = cid and coalesce(v.t, '') <> ''
             and (public.directory_fold(x.t) = public.directory_fold(v.t) or public.outreach_fits(public.directory_fold(x.t), public.directory_fold(v.t)))
             order by (public.directory_fold(x.t) = public.directory_fold(v.t)) desc, (public.directory_fold(x.t) = public.directory_fold(nm)) desc, x.o limit 1; end if;
        for other in select x.t from unnest(people) with ordinality x(t, o) where public.directory_fold(x.t) is distinct from self order by x.o loop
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
      end if;
    end if;
  end if;
  if lid is not null or given then perform public.outreach_reach(r, lid, cid, public.lead_text(p, 'name', 200), given); end if;
  update public.outreach_rows set outcome = d, closed_at = null, lead_id = coalesce(lid, lead_id), contact_id = cid where id = r.id;
  perform public.outreach_event(r.id, d, now(), td, jsonb_strip_nulls(jsonb_build_object('lead_id', lid, 'contact_id', cid)), null);
  perform public.outreach_settle(array[r.batch_id]);
  return public.agent_outreach_row(r.id) || jsonb_strip_nulls(jsonb_build_object('maybe_same', dbt));
end $$;

-- ═══════════════ do not contact ═══════════════
-- { row, who, why } or { names, address, suburb, contact_id, why, on }: put one on. { stop, lift: true }: take it off. { stop, contact_id }: whose
-- record in People it is (his tap, never by itself; contact_id "" takes it off).
create function public.agent_outreach_stop(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.outreach_stops; r public.outreach_rows; cid uuid; ids uuid[]; bs uuid[] := '{}'; q public.outreach_rows; ky text; ppl text[]; nm text; ad text; sb text; on_ date;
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
        -- everything it was holding back is asked about again on its own merits
        for q in select x.* from public.outreach_rows x where x.id = any (ids) order by x.id loop
          update public.outreach_rows set flags = coalesce((select jsonb_agg(f order by o) from jsonb_array_elements(flags) with ordinality z(f, o) where f->>'stop' is distinct from s.id::text), '[]'::jsonb) where id = q.id;
          perform public.outreach_send_set(q.id); bs := bs || q.batch_id;
          if q.id = s.row_id or (q.delivered_on is null and q.outcome is null and q.why in ('stop', 'maybe')) then perform public.outreach_event(q.id, 'decided', now(), public.outreach_today(), '{"do": "lifted"}'::jsonb, null); end if;
        end loop;
        perform public.outreach_settle(bs);
      end if;
    elsif p ? 'contact_id' then update public.outreach_stops set contact_id = cid where id = s.id and lifted_at is null;
    else raise exception 'Nothing to change'; end if;
  else
    if p ? 'row' then
      select * into r from public.outreach_rows where id = public.outreach_uuid(p->>'row'); if r.id is null then raise exception 'That address isn''t here'; end if;
      ppl := public.outreach_askers(r.people, r.aside, r.name_choice); nm := coalesce(nullif(array_to_string(ppl, ' and '), ''), nullif(r.names, ''), r.address); ad := r.address; sb := r.suburb; ky := r.addr_key; cid := coalesce(cid, r.contact_id);
    else
      nm := public.lead_text(p, 'names', 500); ppl := public.outreach_people(to_jsonb(nm)); ad := public.lead_text(p, 'address', 300); sb := public.lead_text(p, 'suburb', 120);
      if nm = '' or not exists (select 1 from unnest(ppl) x(t) where position(' ' in public.directory_fold(x.t)) > 0) then raise exception 'Add their full name'; end if;
      ppl := public.outreach_askers(ppl, public.outreach_aside(ppl, '{}', '{}')); nm := array_to_string(ppl, ' and ');
      if ad <> '' then ky := public.outreach_key(ad, sb); if ky is null then raise exception 'Add the street and suburb, or leave the address out'; end if; end if;
    end if;
    on_ := case when coalesce(p->>'on', '') = '' then public.outreach_today() else public.outreach_date(p->>'on') end; if on_ is null or on_ > public.outreach_today() then raise exception 'Check the day'; end if;
    perform public.outreach_stop_hold(public.outreach_stop_folds(nm, ppl), ky, r.id);
    s.id := public.outreach_stop_put(nm, ppl, public.outreach_full(ad, sb), ky, cid, r.id, public.lead_text(p, 'why', 1000), on_);
    bs := public.outreach_stop_apply(s.id, r.id); perform public.outreach_settle(bs);
  end if;
  return (select jsonb_build_object('id', x.id, 'names', x.names, 'address', x.address, 'asked_on', x.asked_on, 'contact_id', x.contact_id, 'lifted_at', x.lifted_at) from public.outreach_stops x where x.id = s.id);
end $$;

-- ═══════════════ what's working ═══════════════
-- a letter that came back was never read, so it isn't in "delivered" here; per100: replies for every 100 delivered
create function public.agent_outreach_results(p_kind text default 'letter') returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_kind, '') not in ('letter', 'flyer') then raise exception 'Say which: letter or flyer'; end if;
  return (with q as (select b.id, min(b.name) name, min(coalesce(b.printed_on, b.created_at::date)) as day, min(b.created_at) as made, count(*) filter (where (r.send = 'send' and not public.outreach_not_sent(r)) or r.delivered_on is not null) sent, count(*) filter (where r.delivered_on is not null and r.came_back_on is null) delivered,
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
