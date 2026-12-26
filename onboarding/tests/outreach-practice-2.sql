set local statement_timeout = '20s';
-- Rollback test for the outreach migration (Prospecting; tests/outreach-rollback.js puts the migration inside the block). One statement
-- applies it, runs the checks and then raises, which undoes it all: nothing is kept. Each check ends "true"; "false" means something was
-- wrong; the first line counts them. Everything in it is invented (people and streets named Rb..., emails at example.com, phones
-- 021 000 9xxx). It reads the agents table (who may sign in) for one email. It prints true or false only. On live it waits at most 3
-- seconds for any lock, then stops with everything as it was.
-- LIVE BEFORE IT, or it stops in words with nothing run: 072, 083 ("Same person" never loses a no), 097 (the check for doubles), 082 (photos), 098
-- (Your campaign), 081_directory (lawyers and agents), 099 (Leads and People as picture tiles) and 101 (Contact chips), each as it is in the repository: the migration
-- itself stops when one of the eight functions it replaces isn't the text it was written from.
do $t$
declare out text := ''; j jsonb; j2 jsonb; b jsonb; ok boolean; n integer; m integer; e text; t0 timestamptz; ms integer; fast text;
  td date := (now() at time zone 'Pacific/Auckland')::date; ba uuid; bb uuid; bc uuid; bd uuid; r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r6 uuid; r7 uuid; r8 uuid; x uuid; y uuid; c1 uuid; c2 uuid; l1 uuid; s1 uuid; p1 uuid; ag uuid; ag2 uuid;
  tabs text[] := array['outreach_batches', 'outreach_rows', 'outreach_events', 'outreach_stops'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  others_before text; others_after text; rels_before text; rels_after text; made_before text; made_after text; bad text; st text; wh text; ac text; a1 text; k text; fns0 jsonb; many boolean := false; joins text[] := array['double_known', 'double_take', 'double_side', 'double_plan', 'agent_person_double_join', 'agent_goal_double_join', 'person_join_take', 'agent_person_link_resolve'];
begin
  perform set_config('lock_timeout', '3s', true);
  if to_regclass('public.licensees') is null or to_regclass('public.lawyers') is null then raise exception 'STOPPED: the lawyers and agents tables are not here yet, so nothing was run'; end if;
  if to_regprocedure('public.person_join_take(uuid)') is null then raise exception 'STOPPED: 099 (Leads and People as picture tiles) goes live before this, so nothing was run'; end if;
  if to_regprocedure('public.met_person_join(uuid,uuid,uuid)') is null then raise exception 'STOPPED: 101 (Contact chips) goes live before this, so nothing was run'; end if;
  if to_regclass('public.outreach_rows') is not null then raise exception 'STOPPED: outreach is here already, so nothing was run'; end if;
  t0 := clock_timestamp();
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (joins);
  select jsonb_object_agg(p.proname, jsonb_build_object('t', pg_get_functiondef(p.oid), 'a', p.proacl::text)) into fns0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins);
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S')), '')
    || coalesce((select string_agg(to_jsonb(y1)::text, ',' order by y1.schemaname, y1.tablename, y1.policyname) from pg_policies y1), '')
    || coalesce((select string_agg(pg_get_constraintdef(k.oid), ',' order by k.oid) from pg_constraint k where k.connamespace = 'public'::regnamespace), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal), '')) into rels_before;

  do $guard$ declare f text; begin
  if to_regclass('public.licensees') is null or to_regclass('public.lawyers') is null then raise exception 'STOPPED: outreach goes on after the directory (lawyers and agents), and that is not here. Nothing was changed'; end if;
  if to_regprocedure('public.person_join_take(uuid)') is null then raise exception 'STOPPED: outreach goes on after 099 (Leads and People as picture tiles), and 099 is not here. Nothing was changed. Put 099 on first'; end if;
  if to_regprocedure('public.met_person_join(uuid,uuid,uuid)') is null then raise exception 'STOPPED: outreach goes on after 101 (Contact chips), and 101 is not here. Nothing was changed. Put 101 on first'; end if;
  select string_agg(v.f, ', ' order by v.f) into f from (values
    ('double_known', 'text', '480d135a2e9214f76c9259b3dc8f7fed'),
    ('double_take', 'text,uuid,uuid', '770448dbabb5ce308f3b68278ff8cdbe'),
    ('double_side', 'text,uuid', '1c803d224d0e4f17d8e46d3a80b677ed'),
    ('double_plan', 'text,uuid,uuid', '35757aa94809e7f0b9d52de58993c891'),
    ('agent_person_double_join', 'uuid,uuid,text', '56e55e22675ea54ccfacbe2b7a961e56'),
    ('agent_goal_double_join', 'uuid,uuid,text', '4ca8de2566cf2e6efd20c1761bef5393'),
    ('person_join_take', 'uuid', 'cae29092b830b80ef4ae3bd292ded7fa'),   -- 101's
    ('agent_person_link_resolve', 'uuid,boolean', 'edc0f179ca53aa72847689eef5f179f5')) v(f, a, h)   -- 101's
    where v.h is distinct from (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.' || v.f || '(' || v.a || ')'));
  if f is not null then raise exception 'STOPPED: not the text outreach was written from, so it would undo a change to: %. Nothing was changed. Read each one again and put the lines marked 103 into it', f; end if;
end $guard$;

create function public.outreach_uuid(t text) returns uuid language plpgsql immutable set search_path = public as $$
begin return nullif(btrim(t), '')::uuid; exception when others then return null; end $$;
create function public.outreach_date(t text) returns date language plpgsql immutable set search_path = public as $$
begin if coalesce(t, '') !~ '^\d{4}-\d{2}-\d{2}$' then return null; end if; return t::date; exception when others then return null; end $$;
create function public.outreach_today() returns date language sql stable set search_path = public as $$ select (now() at time zone 'Pacific/Auckland')::date $$;
create function public.outreach_at(t text) returns timestamptz language plpgsql stable set search_path = public as $$
declare v timestamptz;
begin
  if coalesce(t, '') !~ '^\d{4}-\d{2}-\d{2}T' then return now(); end if;
  begin v := t::timestamptz; exception when others then return now(); end;
  return least(v, now());
end $$;
create function public.outreach_body(t text) returns boolean language sql immutable set search_path = public as $$
  select public.directory_fold(t) ~ '\m(limited|ltd|trust|trusts|trustee|trustees|incorporated|inc|council|society|partnership|board|company|corporation|holdings|properties|investments|kainga ora|parish of|church (of|property))\M|^the .*\mchurch$'
$$;
create function public.outreach_aside(p_people text[], p_lawyers text[], p_agents text[]) returns jsonb language sql immutable set search_path = public as $$
  select coalesce(jsonb_object_agg(x.t, w.why), '{}'::jsonb) from unnest(p_people) x(t), lateral (select case when public.outreach_body(x.t) then 'company' when x.t = any (p_lawyers) then 'lawyer' when x.t = any (p_agents) then 'agent' end why) w where w.why is not null
$$;
create function public.outreach_askers(p_people text[], p_aside jsonb, p_names text default null) returns text[] language sql immutable set search_path = public as $$
  select case when cardinality(q.a) = 0 then p_people else q.a end from (select array(select x.t from unnest(p_people) with ordinality x(t, o)
    where not p_aside ? x.t or (p_names = 'all' and p_aside->>x.t = 'lawyer') order by x.o) a) q
$$;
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
create function public.outreach_fits(a text, b text) returns boolean language sql immutable set search_path = public as $$
  select position(' ' in a) > 0 and position(' ' in b) > 0 and public.directory_name_fits(a, b)
$$;
create function public.outreach_folds(p text[]) returns text[] language sql immutable set search_path = public as $$
  select coalesce(array_agg(public.directory_fold(x.t) order by x.o), '{}') from unnest(p) with ordinality x(t, o) where public.directory_fold(x.t) <> ''
$$;
create function public.outreach_any_fits(a text[], b text[]) returns boolean language sql immutable set search_path = public as $$
  select exists (select 1 from unnest(a) x(t), unnest(b) y(t) where public.outreach_fits(x.t, y.t))
$$;
create function public.outreach_join(t text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(replace(t || ' ', ' ltd ', ' limited '), '\m(o|mc|mac|fitz|van|von|de|den|der|del|della|di|da|dos|du|la|le|st|te|ten|ter) (?=[a-z]{2})| $', '\1', 'g')
$$;
create function public.outreach_same(a text, b text) returns boolean language sql immutable set search_path = public as $$
  select public.outreach_fits(a, b) or (position(' ' in a) > 0 and position(' ' in b) > 0 and (replace(a, ' ', '') = replace(b, ' ', '')
    or public.outreach_fits(public.outreach_join(a), public.outreach_join(b))))
$$;
create function public.outreach_maybe(a text, b text) returns boolean language sql immutable set search_path = public as $$
  select exists (select 1 from (values (a, b), (public.outreach_join(a), public.outreach_join(b))) v(a, b), lateral (select string_to_array(v.a, ' ') x, string_to_array(v.b, ' ') y) z
    where case when cardinality(x) < 2 or cardinality(y) < 2 then x && y and length(v.a) > 1 and length(v.b) > 1
      else exists (select 1 from unnest(x) w(t) where length(w.t) > 1 and w.t = any (y) and (w.t = x[cardinality(x)] or w.t = y[cardinality(y)])
        and exists (select 1 from unnest(x) with ordinality p(t, o), unnest(y) with ordinality q(t, o) where p.t <> w.t and q.t <> w.t and (starts_with(p.t, q.t) or starts_with(q.t, p.t))
          and (p.o = 1 or position(' ' in public.outreach_join(p.t || ' aa')) > 0) and (q.o = 1 or position(' ' in public.outreach_join(q.t || ' aa')) > 0))) end)
    and not public.outreach_body(a) and not public.outreach_body(b)
$$;
create function public.outreach_clean(t text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(public.lead_addr(translate(coalesce(t, ''), U&'\2010\2011\2012\2013\2014\2212', '------')), '([0-9][a-z]?)\s*([/-])\s*(?=[0-9])', '\1\2', 'gi')
$$;
create function public.outreach_key(p_address text, p_suburb text) returns text language plpgsql immutable set search_path = public as $$
declare k text := public.sales_addr_key(public.outreach_clean(p_address), p_suburb); w text[]; sb text; n int; i int;
begin
  if k is null then return null; end if;
  w := string_to_array(split_part(k, '|', 1), ' '); sb := replace(split_part(k, '|', 2), ' ', ''); n := cardinality(w);
  for i in reverse n..3 loop if array_to_string(w[i:n], '') = sb then w := w[1:i - 1]; exit; end if; end loop;
  return array_to_string(w, ' ') || '|' || sb;
end $$;
create function public.outreach_place(p_key text) returns text language sql immutable set search_path = public as $$ select split_part(p_key, '|', 1) $$;
create function public.outreach_house(p_key text) returns int language sql immutable set search_path = public as $$
  select case when split_part(p_key, ' ', 1) ~ '^(lot)?([a-z]/)?[0-9]+[a-z]?([/-][0-9]+[a-z]?)*$' then substring(split_part(p_key, ' ', 1) from '([0-9]{1,7})[a-z]?$')::int end
$$;
create function public.outreach_words(p_names text, p_folds text[]) returns text[] language sql immutable set search_path = public as $$
  select coalesce(array_agg(distinct x), '{}') from unnest(string_to_array(public.directory_fold(p_names), ' ') || string_to_array(array_to_string(p_folds, ' '), ' ') || p_folds
    || string_to_array(public.outreach_join(array_to_string(p_folds, ' | ')), ' ') || array(select replace(f.t, ' ', '') from unnest(p_folds) f(t))) x where x not in ('', '|')
$$;
create function public.outreach_street(t text) returns text language sql immutable set search_path = public as $$
  select btrim(split_part(regexp_replace(public.outreach_clean(t), '^((flat|unit|apartment|apt|lot)\.?\s*([0-9]+[a-z]?|[a-z])\y\s*[,/]?\s*)?(([a-z]/)?[0-9]+[a-z]?([/-][0-9]+[a-z]?)*\s+([a-z]\s+)?)?', '', 'i'), ',', 1))
$$;
create function public.outreach_full(p_address text, p_suburb text) returns text language sql immutable set search_path = public as $$
  select case when p_suburb = '' or position(public.directory_fold(p_suburb) in public.directory_fold(p_address)) > 0 then p_address else p_address || ', ' || p_suburb end
$$;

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
  why text not null default '' check (why in ('', 'agent', 'trustee', 'lately', 'twice', 'stop', 'maybe', 'died', 'tim')),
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
  kind text not null default 'asked' check (kind in ('asked', 'status', 'died')),   -- they asked; or People says "do not contact"; or People says they have died, which is never a request
  from_stop uuid references public.outreach_stops(id),   -- put on for the same person's other name when that one was linked to them: comes off if the link does
  asked_on date not null,
  created_at timestamptz not null default now(),
  created_by text not null check (length(created_by) <= 254),
  lifted_at timestamptz,
  lifted_by text check (length(lifted_by) <= 254),
  unmarked_at timestamptz                          -- one from People (status, died): when the sweep found that person no longer marked so. Marked again, they get a new one
);
create unique index outreach_stops_row_idx on public.outreach_stops (row_id, folds) where lifted_at is null;
create index outreach_stops_contact_idx on public.outreach_stops (contact_id);
create trigger outreach_stops_keep before delete on public.outreach_stops for each row execute function public.no_change();

do $$ declare t text; begin
  foreach t in array array['outreach_batches', 'outreach_rows', 'outreach_events', 'outreach_stops'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    execute format('revoke all on public.%I from public, anon, authenticated, service_role', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

create function public.outreach_by() returns text language sql stable set search_path = public as $$ select left(coalesce(auth.jwt()->>'email', ''), 254) $$;
create function public.outreach_event(p_row uuid, p_kind text, p_at timestamptz, p_on date, p_data jsonb, p_key text, p_dev text default null, p_no bigint default null) returns boolean
language plpgsql security definer set search_path = public as $$
declare n bigint;
begin
  insert into public.outreach_events (row_id, kind, at, on_date, data, client_key, by_email, device, tap_no) values (p_row, p_kind, least(p_at, now()), p_on, coalesce(p_data, '{}'::jsonb), p_key, public.outreach_by(), p_dev, p_no)
  on conflict (client_key) do nothing returning seq into n;
  return n is not null;
end $$;
create function public.outreach_tap_at(p_row uuid, p_at timestamptz, p_seen timestamptz, p_dev text, p_no bigint) returns timestamptz language plpgsql stable set search_path = public as $$
declare v timestamptz := least(greatest(p_at, p_seen), now()); lo timestamptz; hi timestamptz;
begin
  if p_dev is not null and p_no is not null then
    select max(e.at) filter (where e.tap_no < p_no), min(e.at) filter (where e.tap_no > p_no) into lo, hi from public.outreach_events e where e.row_id = p_row and e.device = p_dev;
    v := greatest(v, lo); if hi is not null then v := least(v, hi - interval '1 microsecond'); end if;
  end if;
  return v;
end $$;
create function public.outreach_seen(p_key text, p_row uuid) returns boolean language plpgsql stable set search_path = public as $$
declare r uuid;
begin
  select e.row_id into r from public.outreach_events e where e.client_key = p_key;
  if r is not null and r <> p_row then raise exception 'That tap was already saved on another address'; end if;
  return r is not null;
end $$;
create function public.outreach_send(p_flags jsonb, p_send text, p_names text, out send text, out why text) language plpgsql immutable set search_path = public as $$
declare c text[] := array(select f->>'code' from jsonb_array_elements(p_flags) f where not coalesce((f->>'ok')::boolean, false));
begin
  if 'stop' = any (c) then send := 'left_out'; why := 'stop'; return; end if;
  why := case when 'maybe' = any (c) then 'maybe' when 'died' = any (c) then 'died' when 'agent' = any (c) then 'agent' when 'lately' = any (c) then 'lately' when 'twice' = any (c) then 'twice' else '' end;
  if p_send = 'leave_out' then send := 'left_out'; why := coalesce(nullif(why, ''), 'tim'); return; end if;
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
create function public.outreach_to_walk(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select r.send = 'send' and r.delivered_on is null and r.undelivered = '' and r.came_back_on is null and r.outcome is null and r.replied_at is null
$$;
create function public.outreach_not_sent(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select coalesce(r.outcome = 'closed', false) and r.delivered_on is null and r.undelivered = '' and r.came_back_on is null and r.replied_at is null
$$;
create function public.outreach_held_words(r public.outreach_rows) returns text language sql immutable set search_path = public as $$
  select case when exists (select 1 from jsonb_array_elements(r.flags) f where f->>'code' = 'stop' and not coalesce((f->>'ok')::boolean, false) and not f ? 'marked') then 'They have asked not to be contacted' else 'They are marked do not contact in People' end
$$;
create function public.outreach_refused(r public.outreach_rows) returns text language sql immutable set search_path = public as $$
  select case when r.why = 'stop' then public.outreach_held_words(r) || ', so this one is left out' when r.send = 'check' then 'Check this one first' else 'This one is left out' end
$$;
create function public.outreach_held(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select exists (select 1 from jsonb_array_elements(r.flags) f where f->>'code' = 'stop' and not coalesce((f->>'ok')::boolean, false))
$$;
create function public.outreach_to_check(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select r.send = 'check' and r.delivered_on is null and r.outcome is null
$$;
create function public.outreach_needs_next(r public.outreach_rows) returns boolean language sql immutable set search_path = public as $$
  select r.replied_at is not null and r.outcome is null and not public.outreach_held(r)
$$;
create function public.outreach_settle(p_batches uuid[]) returns void language plpgsql security definer set search_path = public as $$
declare b uuid; fin boolean;
begin
  for b in select distinct x from unnest(p_batches) x where x is not null order by x loop
    perform 1 from public.outreach_batches where id = b for no key update;
    select count(*) filter (where r.send <> 'left_out' or r.delivered_on is not null) > 0 and count(*) filter (where public.outreach_to_walk(r) or public.outreach_to_check(r)) = 0 into fin from public.outreach_rows r where r.batch_id = b;
    update public.outreach_batches set finished_at = case when fin then coalesce(finished_at, now()) end where id = b and (finished_at is not null) is distinct from fin;
  end loop;
end $$;
create function public.outreach_stop_level(p_stop text[], p_stop_key text, p_folds text[], p_words text[], p_key text) returns int language sql immutable set search_path = public as $$
  select case when exists (select 1 from unnest(p_folds) a(t), unnest(p_stop) b(t) where public.outreach_same(a.t, b.t)) or (p_key = p_stop_key and p_folds && p_stop) then 2
    when public.outreach_place(p_key) = public.outreach_place(p_stop_key) then 1
    when exists (select 1 from unnest(p_folds) a(t), unnest(p_stop) b(t) where public.outreach_maybe(a.t, b.t)) then 1
    when exists (select 1 from unnest(p_stop) b(t) where position(' ' in b.t) > 0 and string_to_array(b.t, ' ') <@ p_words) then 1
    else 0 end
$$;
create function public.outreach_stop_flag(s public.outreach_stops, p_key text, p_level int) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('code', case when s.kind = 'died' then 'died' when p_level = 2 then 'stop' else 'maybe' end, 'stop', s.id, 'who', jsonb_build_array(s.names), 'on', s.asked_on, 'here', p_key is not distinct from s.addr_key)
    || case when p_key is distinct from s.addr_key and public.outreach_place(p_key) = public.outreach_place(s.addr_key) then jsonb_build_object('near', s.address) else '{}'::jsonb end
    || case when s.kind = 'status' then '{"marked": true}'::jsonb when s.kind = 'died' and p_level < 2 then '{"maybe": true}'::jsonb else '{}'::jsonb end
$$;
create function public.outreach_stop_rows(p_folds text[], p_key text, p_row uuid) returns table (id uuid, lv int) language sql stable security definer set search_path = public as $$
  select z.id, z.lv from (select x.id, case when x.id = p_row then 2 else public.outreach_stop_level(p_folds, p_key, x.folds, x.name_words, x.addr_key) end lv
    from public.outreach_rows x where x.id = p_row or x.name_words && (select public.outreach_words('', p_folds)) or split_part(x.addr_key, '|', 1) = split_part(p_key, '|', 1)) z where z.lv > 0
$$;
create function public.outreach_stop_hold(p_folds text[], p_key text, p_row uuid, p_contacts uuid[] default '{}', p_off uuid[] default '{}') returns void language plpgsql security definer set search_path = public as $$
declare ids uuid[] := array(select h.id from public.outreach_stop_rows(p_folds, p_key, p_row) h);
begin
  ids := ids || array(select h.id from unnest(p_contacts) c(t), public.outreach_stop_rows(public.outreach_folds(public.outreach_person_names(public.outreach_person_all(public.outreach_person_now(c.t)))), null, null) h where c.t is not null);
  if cardinality(p_off) > 0 then ids := ids || array(select x.id from public.outreach_rows x where exists (select 1 from unnest(p_off) o(t) where x.flags @> jsonb_build_array(jsonb_build_object('stop', o.t)))); end if;
  perform 1 from public.outreach_rows x where x.id = any (ids) order by x.id for update; end $$;
create function public.outreach_stop_apply(p_stop uuid, p_row uuid) returns uuid[] language plpgsql security definer set search_path = public as $$
declare s public.outreach_stops; r public.outreach_rows; q record; now_ text; bs uuid[] := '{}'; mk jsonb;
begin
  select * into s from public.outreach_stops where id = p_stop; mk := case when s.kind = 'status' then '{"marked": true}' else '{}' end;
  for q in select h.id, h.lv from public.outreach_stop_rows(s.folds, s.addr_key, p_row) h order by h.id loop
    select * into r from public.outreach_rows where id = q.id for update;
    if r.flags @> jsonb_build_array(jsonb_build_object('stop', s.id)) then
      if q.id is distinct from p_row or exists (select 1 from jsonb_array_elements(r.flags) f where f->>'stop' = s.id::text and f->>'code' = 'stop' and not coalesce((f->>'ok')::boolean, false)) then continue; end if;
      update public.outreach_rows set flags = coalesce((select jsonb_agg(f order by o) from jsonb_array_elements(flags) with ordinality z(f, o) where f->>'stop' is distinct from s.id::text), '[]'::jsonb) where id = r.id;
    end if;
    update public.outreach_rows set flags = flags || public.outreach_stop_flag(s, r.addr_key, q.lv), send_choice = case when s.kind = 'died' then nullif(send_choice, 'send') else send_choice end where id = r.id;
    perform public.outreach_send_set(r.id); bs := bs || r.batch_id;
    if r.delivered_on is null and r.outcome is null then
      select x.why into now_ from public.outreach_rows x where x.id = r.id;
      if now_ = 'stop' and r.why <> 'stop' then perform public.outreach_event(r.id, 'left_out', now(), public.outreach_today(), jsonb_build_object('why', 'stop', 'who', s.names) || mk, null);
      elsif now_ = 'maybe' and r.why <> 'maybe' then perform public.outreach_event(r.id, 'decided', now(), public.outreach_today(), '{"do": "maybe"}'::jsonb || mk, null);
      elsif now_ = 'died' and r.why <> 'died' then perform public.outreach_event(r.id, 'decided', now(), public.outreach_today(), jsonb_build_object('do', 'died', 'who', s.names), null); end if;
    end if;
  end loop;
  return bs;
end $$;
create function public.outreach_stop_folds(p_names text, p_people text[]) returns text[] language sql immutable set search_path = public as $$
  select case when cardinality(q.f) = 0 then array[public.directory_fold(p_names)] else q.f end from (select array(select distinct x from unnest(public.outreach_folds(p_people)) x order by x) f) q
$$;
create function public.outreach_stop_put(p_names text, p_people text[], p_address text, p_key text, p_contact uuid, p_row uuid, p_why text, p_on date, p_kind text default 'asked') returns uuid
language plpgsql security definer set search_path = public as $$
declare f text[] := public.outreach_stop_folds(p_names, p_people); s public.outreach_stops; sid uuid;
begin
  if p_contact is not null then p_contact := public.outreach_person_now(p_contact); end if;   -- joined into another record meanwhile: theirs is the one kept
  select x.* into s from public.outreach_stops x where x.lifted_at is null and x.kind = p_kind and x.folds = f and x.addr_key is not distinct from p_key and (p_contact is null or x.contact_id is null or x.contact_id = p_contact or x.row_id = p_row)
    order by (x.contact_id is not distinct from p_contact) desc, x.created_at, x.id limit 1;
  if s.id is not null then
    update public.outreach_stops set contact_id = coalesce(contact_id, p_contact), unmarked_at = null where id = s.id and ((contact_id is null and p_contact is not null) or unmarked_at is not null);
    return s.id;
  end if;
  insert into public.outreach_stops (names, folds, name_words, address, addr_key, contact_id, row_id, why, kind, asked_on, created_by)
  values (left(p_names, 500), f, public.outreach_words('', f), p_address, p_key, p_contact, p_row, p_why, p_kind, coalesce(p_on, public.outreach_today()), public.outreach_by()) returning id into sid;
  return sid;
end $$;
create function public.outreach_stop_lift(p_stops uuid[]) returns uuid[] language plpgsql security definer set search_path = public as $$
declare s public.outreach_stops; q public.outreach_rows; bs uuid[] := '{}';
begin
  for s in select x.* from public.outreach_stops x where x.id = any (p_stops) and x.lifted_at is null order by x.id loop
    update public.outreach_stops set lifted_at = now(), lifted_by = public.outreach_by() where id = s.id;
    for q in select x.* from public.outreach_rows x where x.id = s.row_id or x.flags @> jsonb_build_array(jsonb_build_object('stop', s.id)) order by x.id loop
      update public.outreach_rows set flags = coalesce((select jsonb_agg(f order by o) from jsonb_array_elements(flags) with ordinality z(f, o) where f->>'stop' is distinct from s.id::text), '[]'::jsonb) where id = q.id;
      perform public.outreach_send_set(q.id); bs := bs || q.batch_id;
      if q.id = s.row_id or (q.delivered_on is null and q.outcome is null and q.why in ('stop', 'maybe', 'died')) then perform public.outreach_event(q.id, 'decided', now(), public.outreach_today(), '{"do": "lifted"}'::jsonb || case when s.kind = 'died' then '{"died": true}' else '{}' end::jsonb, null); end if;
    end loop;
  end loop;
  return bs;
end $$;

create function public.outreach_said_ok(t text) returns boolean language sql immutable set search_path = public as $$ select t in ('offer', 'later', 'appraisal', 'not_selling', 'came_back', 'stop') $$;
create function public.agent_outreach_file(p_batch jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare bk text; nm text; k text; sb text; pr date; b public.outreach_batches; again boolean := false; skipped jsonb := '[]'::jsonb; x jsonb; h jsonb; n int := 0; todo jsonb := '[]'::jsonb; seen jsonb := '{}'::jsonb;
  ad text; rsb text; ky text; nms text; ppl text[]; sd text; nt text; w int; e text; same int := 0; added int := 0; sps uuid[] := '{}'; i int; bs uuid[] := '{}';
  rec record; fl jsonb; rid uuid; offs uuid[]; parts jsonb; srow uuid[] := '{}'; sids uuid[]; alone jsonb := '[]'::jsonb; d date; hon date; hsaid text; hhow text; bad text; f text; td date := public.outreach_today(); hist boolean; t0 timestamptz;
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
  select p.p_on, p.p_off into sps, offs from public.outreach_status_put() p; srow := array_fill(null::uuid, array[cardinality(sps)]);
  select * into b from public.outreach_batches where batch_key = bk;
  if b.id is not null then
    again := true;
    if b.kind <> k then raise exception 'A batch with that key is here already as %, not %', case b.kind when 'letter' then 'letters' else 'a flyer drop' end, case k when 'letter' then 'letters' else 'a flyer drop' end; end if;
  else
    insert into public.outreach_batches (batch_key, name, kind, suburb, printed_on, created_by) values (bk, nm, k, sb, pr, public.outreach_by()) returning * into b;
  end if;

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

  for rec in
    with r as materialized (select (t->>'n')::int n, t, coalesce(t->'history'->>'delivered_on', '') <> '' hist, array(select jsonb_array_elements_text(t->'people')) ppl from jsonb_array_elements(todo) t),
    who as materialized (select r.n, p.t nm, public.directory_fold(p.t) fo from r, unnest(r.ppl) p(t)),
    wd as materialized (select distinct who.fo, w.t from who, unnest(string_to_array(who.fo, ' ')) w(t) where position(' ' in who.fo) > 0),
    ag as materialized (select public.directory_fold(l.name) fo, min(l.agency) agency from public.directory_licensees_read() l where not l.own group by 1),
    lw as materialized (select distinct public.directory_fold(l.name) fo from public.directory_lawyers_read() l),
    agh as materialized (select q.fo, min(q.agency) agency from (select wd.fo, ag.fo ao, ag.agency from ag, unnest(string_to_array(ag.fo, ' ')) w(t) join wd on wd.t = w.t group by 1, 2, 3 having count(distinct w.t) >= 2) q where public.outreach_fits(q.fo, q.ao) group by q.fo),
    lwh as materialized (select distinct q.fo from (select wd.fo, lw.fo lo from lw, unnest(string_to_array(lw.fo, ' ')) w(t) join wd on wd.t = w.t group by 1, 2 having count(distinct w.t) >= 2) q where public.outreach_fits(q.fo, q.lo)),
    st as materialized (select s2 from public.outreach_stops s2 where s2.lifted_at is null and s2.id <> all (offs)),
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
      case when not r.hist and k = 'letter' then (select jsonb_build_object('code', 'twice', 'batch', ob.name) from public.outreach_rows o join public.outreach_batches ob on ob.id = o.batch_id
         where o.addr_key = r.t->>'key' and o.batch_id <> b.id and ob.kind = 'letter' and ob.finished_at is null and (public.outreach_to_walk(o) or (public.outreach_to_check(o) and o.undelivered = '')) order by ob.created_at, ob.id limit 1) end tw
      from r order by r.n
  loop
    x := rec.t; h := case when jsonb_typeof(x->'history') = 'object' then x->'history' end; hist := rec.hist; ad := x->>'address';
    fl := coalesce(rec.st, '[]'::jsonb); foreach parts in array array[rec.ag, rec.lt, rec.tw, rec.lw] loop if parts is not null then fl := fl || jsonb_build_array(parts); end if; end loop;
    if not hist then select alone || coalesce(jsonb_agg(jsonb_build_object('n', rec.n, 'address', ad, 'name', y.t) order by y.o), '[]'::jsonb) into alone from unnest(rec.ppl) with ordinality y(t, o) where position(' ' in public.directory_fold(y.t)) = 0; end if;
    insert into public.outreach_rows (batch_id, walk, address, suburb, street, house_no, side, addr_key, names, people, aside, folds, name_words, names_on_letter, note, flags)
    values (b.id, (x->>'walk')::int, ad, x->>'suburb', public.outreach_street(ad), public.outreach_house(x->>'key'), x->>'side', x->>'key', x->>'names', rec.ppl, rec.aside, rec.fo, rec.wo, x->>'names', x->>'note', fl) returning id into rid;
    perform public.outreach_send_set(rid); added := added + 1;
    t0 := case when h is not null and coalesce(b.printed_on, pr) is not null then (least(coalesce(b.printed_on, pr), td) + time '06:00') at time zone 'Pacific/Auckland' else now() end;
    perform public.outreach_event(rid, 'added', least(t0, now()), least(coalesce(case when h is not null then b.printed_on end, td), td), '{}'::jsonb, null);
    if h is null then continue; end if;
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
  if cardinality(sps || offs) > 0 then
    sids := array(select distinct h.id from public.outreach_stops y, public.outreach_stop_rows(y.folds, y.addr_key, null) h where y.id = any (sps || offs));
    perform 1 from public.outreach_rows x3 where x3.id = any (sids || srow) order by x3.id for update;
    bs := public.outreach_stop_lift(offs); for i in 1..cardinality(sps) loop bs := bs || public.outreach_stop_apply(sps[i], srow[i]); end loop;
  end if;
  perform public.outreach_settle(bs || b.id);
  return (select jsonb_build_object('batch_id', b.id, 'name', b.name, 'already', again, 'added', added, 'same', same, 'skipped', skipped, 'rows', count(*), 'to_check', count(*) filter (where public.outreach_to_check(r)),
    'left_out', count(*) filter (where r.send = 'left_out' and r.delivered_on is null), 'one_word', alone) from public.outreach_rows r where r.batch_id = b.id);
end $$;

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
create function public.agent_outreach(p_q text default '', p_opts jsonb default '{}'::jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare words text[]; dig text := regexp_replace(coalesce(p_q, ''), '[^0-9]', '', 'g'); lim int := 60; o jsonb := case when jsonb_typeof(p_opts) = 'object' then p_opts else '{}'::jsonb end; res jsonb := '[]'::jsonb; tot int := 0; num_ boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if length(coalesce(p_q, '')) > 200 then raise exception 'That search is too long'; end if;
  if coalesce(o->>'limit', '') ~ '^[0-9]{1,4}$' then lim := greatest(1, least(200, (o->>'limit')::int)); end if;
  words := array_remove(string_to_array(public.directory_fold(p_q), ' '), '');
  num_ := length(dig) >= 5 and btrim(p_q) ~ '^[0-9+() -]+$';
  if cardinality(words) > 0 then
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
    'stops', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'names', s.names, 'asked_on', s.asked_on, 'contact_id', s.contact_id, 'kind', s.kind, 'here', s.addr_key is not distinct from r.addr_key,
        'ask', s.contact_id is null and r.contact_id is not null and (not public.outreach_not_theirs(r, s.folds) or public.outreach_theirs(s.folds, array[r.contact_id]))) order by s.asked_on desc, s.id), '[]'::jsonb)
      from public.outreach_stops s where s.lifted_at is null and exists (select 1 from jsonb_array_elements(r.flags) f where f->>'stop' = s.id::text and f->>'code' = 'stop' and not coalesce((f->>'ok')::boolean, false))),
    'lead', (select jsonb_build_object('id', l.id, 'place', coalesce(nullif(p.address, ''), l.place), 'status', l.status) from public.leads l left join public.properties p on p.id = l.property_id where l.id = r.lead_id),
    'contact', (select jsonb_build_object('id', c.id, 'name', public.contact_who(c), 'archived', c.archived_at is not null) from public.crm_contacts c where c.id = r.contact_id),
    'matches', jsonb_build_object(
      'people', (select coalesce(jsonb_agg(jsonb_build_object('id', q.contact_id, 'name', q.name, 'by_name', q.by_name) order by q.by_name desc, q.name, q.contact_id), '[]'::jsonb) from public.outreach_people_like(r.people, r.phone, r.email) q),
      'homes', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'address', p.address, 'file', not p.profile_only) order by p.created_at, p.id), '[]'::jsonb) from public.properties p where p.address <> '' and public.appraisal_addr_same(p.address, fa) and not public.property_is_removed(p.id)),
      'leads', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'place', coalesce(nullif(p.address, ''), l.place)) order by l.created_at desc), '[]'::jsonb) from public.leads l join public.properties p on p.id = l.property_id
        where l.status = 'open' and l.id is distinct from r.lead_id and p.address <> '' and public.appraisal_addr_same(p.address, fa) and not public.property_is_removed(p.id))));
end $$;

create function public.agent_outreach_mark(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare t jsonb; ts jsonb; jobs jsonb := '[]'::jsonb; ids uuid[]; n int := 0; what text; ck text; rid uuid; bid uuid; r public.outreach_rows; at_ timestamptz; on_ date; td date := public.outreach_today(); why text; done jsonb := '[]'::jsonb; hit uuid[] := '{}'; about uuid[] := '{}'; dev text; no_ bigint; seen timestamptz; eff timestamptz; had boolean; bs uuid[]; only_ uuid[]; k int; kd text; dat jsonb; sk jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  ts := case when jsonb_typeof(p->'ticks') = 'array' then p->'ticks' when jsonb_typeof(p) = 'object' and p ? 'what' then jsonb_build_array(p) end;
  if ts is null or jsonb_array_length(ts) = 0 then raise exception 'Nothing to tick'; end if;
  if jsonb_array_length(ts) > 500 then raise exception 'At most 500 ticks at once'; end if;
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
      had := false;
      for rid in select e.row_id from public.outreach_rows x join public.outreach_events e on e.client_key = ck || ':' || x.id::text where x.batch_id = bid loop had := true; about := about || rid; end loop;
      if only_ is not null then about := about || array(select x.id from public.outreach_rows x where x.batch_id = bid and x.id = any (only_)); end if;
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

create function public.agent_outreach_reply(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare rid uuid := public.outreach_uuid(p->>'row'); r public.outreach_rows; ck text := coalesce(p->>'client_key', ''); h text := coalesce(p->>'how', ''); s text := coalesce(p->>'said', ''); nt text; ph text; em text; ap date; at_ timestamptz := public.outreach_at(p->>'at'); on_ date; who text[]; whom text; sid uuid; cid uuid; held boolean; bs uuid[] := '{}'; td date := public.outreach_today();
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
    if r.id is not null then
      cid := public.outreach_whose(r, public.outreach_stop_folds(whom, who));
      perform public.outreach_stop_hold(public.outreach_stop_folds(whom, who), r.addr_key, r.id, array[cid]);
    end if;
  end if;
  select * into r from public.outreach_rows where id = rid for update;
  if r.id is null then raise exception 'That address isn''t here'; end if;
  if public.outreach_seen(ck, r.id) then return public.agent_outreach_row(r.id) || jsonb_build_object('already_saved', true); end if;
  if s = 'came_back' then
    perform public.outreach_event(r.id, 'came_back', at_, on_, jsonb_strip_nulls(jsonb_build_object('note', nullif(nt, ''))), ck); perform public.outreach_fold_row(r.id);
    update public.outreach_rows set phone = coalesce(nullif(ph, ''), phone), email = coalesce(nullif(em, ''), email) where id = r.id;
  else
    perform public.outreach_event(r.id, 'reply', at_, on_, jsonb_strip_nulls(jsonb_build_object('how', h, 'said', s, 'note', nullif(nt, ''), 'phone', nullif(ph, ''), 'email', nullif(em, ''))), ck);
    held := public.outreach_held(r);
    if r.outcome = 'closed' and s <> 'stop' and not held then perform public.outreach_event(r.id, 'reopened', at_, on_, '{}'::jsonb, null); end if;
    update public.outreach_rows set replied_at = greatest(at_, replied_at), how = case when replied_at is null or at_ >= replied_at then h else how end, said = case when replied_at is null or at_ >= replied_at then s else said end,
      phone = coalesce(nullif(ph, ''), phone), email = coalesce(nullif(em, ''), email), outcome = case when outcome = 'closed' and not held then null else outcome end, closed_at = case when held then closed_at end where id = r.id;
    if ap is not null then perform public.outreach_event(r.id, 'appointment_set', at_, ap, '{}'::jsonb, null); perform public.outreach_fold_row(r.id); end if;
    if s = 'stop' then
      sid := public.outreach_stop_put(whom, who, public.outreach_full(r.address, r.suburb), r.addr_key, cid, r.id, nt, on_);
      perform public.outreach_event(r.id, 'closed', at_, on_, '{"why": "stop"}'::jsonb, null);
      update public.outreach_rows set outcome = coalesce(outcome, 'closed'), closed_at = case when coalesce(outcome, 'closed') = 'closed' then coalesce(closed_at, now()) end where id = r.id;
      bs := public.outreach_stop_apply(sid, r.id) || public.outreach_person_cover(cid, sid, 'infinity');
    end if;
  end if;
  perform public.outreach_settle(bs || r.batch_id);
  return public.agent_outreach_row(r.id);
end $$;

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
  if d = 'send' and public.outreach_held(r) then raise exception '%. Lift that first', public.outreach_held_words(r); end if;
  if d = 'different' then
    select coalesce(jsonb_agg(f order by o), '[]'::jsonb) into open_ from jsonb_array_elements(r.flags) with ordinality q(f, o) where f->>'code' in ('stop', 'maybe', 'died') and not coalesce((f->>'ok')::boolean, false) and (coalesce(p->>'stop', '') = '' or f->>'stop' = p->>'stop');
    if jsonb_array_length(open_) = 0 then raise exception 'Nobody named here is holding this one back'; end if;
    if jsonb_array_length(open_) > 1 then raise exception 'More than one person is holding this one back. Say which one is somebody else'; end if;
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
    if public.outreach_held(r) then raise exception '%. Lift that first', public.outreach_held_words(r); end if;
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
  if public.outreach_held(r) then raise exception '%. Lift that first', public.outreach_held_words(r); end if;

  if nullif(p->>'lead_id', '') is not null then   -- a lead for this home is there already: this row points at it, and the lead itself doesn't change
    lid := public.outreach_uuid(p->>'lead_id');
    if d <> 'lead' or not exists (select 1 from public.leads l join public.properties q on q.id = l.property_id where l.id = lid and public.appraisal_addr_same(q.address, public.outreach_full(r.address, r.suburb))) then raise exception 'That lead isn''t for this address'; end if;
    select l.contact_id into cid from public.leads l where l.id = lid;
  else
    people := array(select x.t from unnest(r.people) with ordinality x(t, o) where not public.outreach_body(x.t)
      and not (coalesce(r.name_choice, '') = 'off' and exists (select 1 from jsonb_array_elements(r.flags) f, jsonb_array_elements_text(f->'who') w(t) where f->>'code' = 'trustee' and public.directory_fold(w.t) = public.directory_fold(x.t))) order by x.o);
    nm := public.lead_text(p, 'name', 200); if nm = '' then nm := coalesce(people[1], ''); end if;
    gone := nullif(p->>'contact_id', '') is not null and public.outreach_uuid(p->>'contact_id') = r.contact_id and exists (select 1 from public.crm_contacts where id = r.contact_id and archived_at is not null);
    if nullif(p->>'contact_id', '') is not null and not gone then
      cid := public.outreach_uuid(p->>'contact_id'); given := true;
      if cid is null or not exists (select 1 from public.crm_contacts where id = cid and archived_at is null) then raise exception 'Person not found'; end if;
    elsif not coalesce(p->'someone_else' = 'true'::jsonb, false) then
      select q.* into m from public.outreach_people_like(case when nm = '' then '{}' else array[nm] end, r.phone, r.email) q limit 1;
      if m.contact_id is not null then raise exception using message = format('%s is already in People. Use that record, or say it is someone else', coalesce(nullif(m.name, ''), 'Someone with that number or email')), detail = 'person:' || m.contact_id::text; end if;
    end if;
    if public.lead_text(p, 'name', 200) = '' and (select count(*) from unnest(public.outreach_askers(r.people, r.aside, r.name_choice)) x(t) where not public.outreach_body(x.t)) > 1 then r.phone := ''; r.email := ''; end if;
    if cid is null and r.email <> '' and exists (select 1 from public.crm_contact_methods x join public.crm_contacts c on c.id = x.contact_id where x.kind = 'email' and x.value_norm = r.email and c.archived_at is null and (nm = '' or public.person_name_fits(c.id, nm, true))) then
      raise exception 'That email is already on someone''s record in People. Use that record'; end if;
    from_ := case b.kind when 'letter' then 'Golden Letter' else 'Flyer drop' end;
    select string_agg(concat_ws(' ', to_char(e.on_date, 'FMDD Mon') || ',', case e.data->>'how' when 'called' then 'called.' when 'texted' then 'texted.' when 'emailed' then 'emailed.' when 'in_person' then 'in person.' end,
        case e.data->>'said' when 'offer' then 'Open to an offer.' when 'later' then 'Maybe later.' when 'appraisal' then 'Wants an appraisal.' when 'not_selling' then 'Not selling.' when 'stop' then 'Do not contact.' end, e.data->>'note'), ' ' order by e.at, e.seq)
      into sd from public.outreach_events e where e.row_id = r.id and e.kind = 'reply';
    if d = 'lead' then
      nt := concat_ws('. ', case when r.names <> '' then 'Names on the title: ' || r.names end, nullif(r.note, ''));
      made := public.agent_lead_create(jsonb_strip_nulls(jsonb_build_object('kind', 'seller', 'address', public.outreach_full(r.address, r.suburb), 'property_id', nullif(p->>'property_id', ''),
        'different', case when p->'different_home' = 'true'::jsonb then true end, 'contact_id', cid, 'name', case when cid is null then nullif(nm, '') end, 'phone', case when cid is null then nullif(r.phone, '') end, 'email', case when cid is null then nullif(r.email, '') end,
        'came_from', left(from_ || ', ' || b.name, 200), 'source', case b.kind when 'letter' then 'letter' else 'other' end, 'said', left(coalesce(sd, ''), 4000), 'notes', left(nt, 20000), 'client_key', 'outreach-' || r.id::text)));
      lid := (made->>'id')::uuid;
      select l.contact_id into cid from public.leads l where l.id = lid;
      if not coalesce((made->>'already_saved')::boolean, false) then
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
        if mb = 'new' then update public.crm_contacts set display_name = case when nm = '' then '' else display_name end, how_met = case b.kind when 'letter' then 'letter' else 'other' end, met_on = (r.replied_at at time zone 'Pacific/Auckland')::date, how_met_note = left(from_ || ', ' || b.name, 200),
          notes = left(concat_ws('. ', from_ || ' to ' || public.outreach_full(r.address, r.suburb), nullif(sd, '')), 20000) where id = cid; end if;
        perform public.lead_method(cid, 'email', r.email, null, 'given', null, null); perform public.lead_method(cid, 'phone', r.phone, null, 'given', null, null);
      end if;
    end if;
  end if;
  if lid is not null or given then perform public.outreach_reach(r, lid, cid, public.lead_text(p, 'name', 200), given); end if;
  if lid is not null then lid := public.outreach_lead_now(lid); select l.contact_id into cid from public.leads l where l.id = lid; end if;
  if cid is not null then cid := public.outreach_person_now(cid); end if;
  update public.outreach_rows set outcome = d, closed_at = null, lead_id = coalesce(lid, lead_id), contact_id = cid where id = r.id;
  perform public.outreach_event(r.id, d, now(), td, jsonb_strip_nulls(jsonb_build_object('lead_id', lid, 'contact_id', cid)), null);
  perform public.outreach_settle(array[r.batch_id]);
  return public.agent_outreach_row(r.id) || jsonb_strip_nulls(jsonb_build_object('maybe_same', dbt));
end $$;

create function public.agent_outreach_stop(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.outreach_stops; r public.outreach_rows; cid uuid; ids uuid[]; bs uuid[] := '{}'; ky text; ppl text[]; nm text; ad text; sb text; on_ date;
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
        perform public.outreach_stop_hold('{}', null, s.row_id, '{}', array[s.id]);
        perform public.outreach_settle(public.outreach_stop_lift(array[s.id]));
      end if;
    elsif p ? 'contact_id' then
      if cid is not null then cid := public.outreach_person_now(cid); end if;
      if s.lifted_at is null then
        ids := array(select x.id from public.outreach_stops x where x.from_stop = s.id and x.lifted_at is null and x.contact_id is distinct from cid);
        perform public.outreach_stop_hold('{}', null, null, array[cid, s.contact_id], ids);
        bs := public.outreach_stop_lift(ids); update public.outreach_stops set contact_id = null where id = any (ids);
        update public.outreach_stops set contact_id = cid where id = s.id;
        bs := bs || public.outreach_person_cover(cid, s.id);
        if s.contact_id is distinct from cid then
          for ky in select x.id::text from public.outreach_stops x where x.contact_id = s.contact_id and x.lifted_at is null order by x.from_stop is not null, x.created_at, x.id loop bs := bs || public.outreach_person_cover(s.contact_id, ky::uuid); end loop;
        end if;
        perform public.outreach_settle(bs);
      end if;
    else raise exception 'Nothing to change'; end if;
  else
    if p ? 'row' then
      select * into r from public.outreach_rows where id = public.outreach_uuid(p->>'row'); if r.id is null then raise exception 'That address isn''t here'; end if;
      ppl := public.outreach_askers(r.people, r.aside, r.name_choice); nm := coalesce(nullif(array_to_string(ppl, ' and '), ''), nullif(r.names, ''), r.address); ad := r.address; sb := r.suburb; ky := r.addr_key;
      if cid is null then cid := public.outreach_whose(r, public.outreach_stop_folds(nm, ppl)); end if;
    else
      nm := public.lead_text(p, 'names', 500); ppl := public.outreach_people(to_jsonb(nm)); ad := public.lead_text(p, 'address', 300); sb := public.lead_text(p, 'suburb', 120);
      if nm = '' or not exists (select 1 from unnest(ppl) x(t) where position(' ' in public.directory_fold(x.t)) > 0) then raise exception 'Add their full name'; end if;
      ppl := public.outreach_askers(ppl, public.outreach_aside(ppl, '{}', '{}')); nm := array_to_string(ppl, ' and ');
      if ad <> '' then ky := public.outreach_key(ad, sb); if ky is null then raise exception 'Add the street and suburb, or leave the address out'; end if; end if;
    end if;
    on_ := case when coalesce(p->>'on', '') = '' then public.outreach_today() else public.outreach_date(p->>'on') end; if on_ is null or on_ > public.outreach_today() then raise exception 'Check the day'; end if;
    perform public.outreach_stop_hold(public.outreach_stop_folds(nm, ppl), ky, r.id, array[cid]);
    s.id := public.outreach_stop_put(nm, ppl, public.outreach_full(ad, sb), ky, cid, r.id, public.lead_text(p, 'why', 1000), on_);
    bs := public.outreach_stop_apply(s.id, r.id) || public.outreach_person_cover(cid, s.id, 'infinity'); perform public.outreach_settle(bs);
  end if;
  return (select jsonb_build_object('id', x.id, 'names', x.names, 'address', x.address, 'asked_on', x.asked_on, 'contact_id', x.contact_id, 'lifted_at', x.lifted_at) from public.outreach_stops x where x.id = s.id);
end $$;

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

create function public.outreach_person_now(p_contact uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare cur uuid := p_contact; nxt uuid;
begin
  for i in 1 .. 10 loop
    perform 1 from public.crm_contacts where id = cur for key share;
    select k.id into nxt from public.crm_contacts c join public.crm_contacts k on k.id = public.outreach_uuid(coalesce(c.custom->>'joined_to', c.custom->>'outreach_to')) where c.id = cur and c.archived_at is not null and k.id <> c.id;
    if nxt is null then return cur; end if;
    cur := nxt;
  end loop;
  return cur;
end $$;
create function public.outreach_lead_now(p_lead uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare cur uuid := p_lead; nxt uuid;
begin
  for i in 1 .. 10 loop
    perform 1 from public.leads where id = cur for key share;
    select k.id into nxt from public.leads l join public.leads k on k.id = public.outreach_uuid(l.joined->>'to') where l.id = cur and k.id <> l.id;
    if nxt is null then return cur; end if;
    cur := nxt;
  end loop;
  return cur;
end $$;
create function public.outreach_person_all(p_contact uuid) returns uuid[] language sql stable security definer set search_path = public as $$
  with recursive t(id) as (select p_contact where p_contact is not null
    union select c.id from t join public.crm_contacts c on coalesce(c.custom->>'joined_to', c.custom->>'outreach_to') = t.id::text and c.archived_at is not null)
  select coalesce(array_agg(t.id order by t.id <> p_contact, t.id), '{}') from t
$$;
create function public.outreach_joint(c public.crm_contacts) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from unnest(array[c.display_name, c.legal_name, c.first_name]) v(t) where public.person_joint(v.t) and cardinality(public.outreach_people(to_jsonb(array[v.t]))) > 1)
$$;
create function public.outreach_person_names(p_ids uuid[]) returns text[] language sql stable security definer set search_path = public as $$
  with c as (select x.*, array_position(p_ids, x.id) o, public.outreach_joint(x) j from public.crm_contacts x where x.id = any (p_ids)),
  w as (select v.t, c.o * 10 + v.k o, c.id, c.j from c, lateral (values (1, c.display_name), (2, c.legal_name), (3, case when c.j then concat_ws(' ', nullif(btrim(c.first_name), ''), nullif(btrim(c.last_name), '')) end)) v(k, t) where btrim(coalesce(v.t, '')) <> ''),
  f as (select v.t, c.o, c.id from c, lateral (values (c.first_name), (c.preferred_name), (case when btrim(c.display_name) !~ '\s' then c.display_name end)) v(t) where not c.j and btrim(coalesce(v.t, '')) <> ''),
  t as (select w.t, w.o, w.id from w where not w.j
    union all select f.t || ' ' || l.last_name, 100 + f.o * 10 + l.o, case when f.id = l.id then f.id end from f, c l where not l.j and btrim(l.last_name) <> ''),
  jn as (select w.id, w.o, n.t, n.o n, public.directory_fold(n.t) fo from w, lateral unnest(public.outreach_people(to_jsonb(array[w.t]))) with ordinality n(t, o) where w.j),
  jx as (select jn.*, exists (select 1 from t where t.id <> jn.id and public.outreach_same(jn.fo, public.directory_fold(t.t))) or exists (select 1 from jn z where z.id <> jn.id and public.outreach_same(jn.fo, z.fo)) hit,
      exists (select 1 from f where f.id <> jn.id and split_part(public.directory_fold(f.t), ' ', 1) = split_part(jn.fo, ' ', 1)) or exists (select 1 from t where t.id <> jn.id and split_part(public.directory_fold(t.t), ' ', 1) = split_part(jn.fo, ' ', 1)) fst from jn),
  k as (select t.t, t.o, 0::bigint n from t union all select jx.t, jx.o, jx.n from jx where (select count(*) from c) = 1 or jx.hit or (jx.fst and not exists (select 1 from jx z where z.id = jx.id and z.hit))),
  p as (select public.outreach_people(coalesce(to_jsonb(array(select btrim(k.t) from k order by k.o, k.n, k.t)), '[]'::jsonb)) a)
  select coalesce(array_agg(x.t order by x.o), '{}') from p, unnest(public.outreach_askers(p.a, public.outreach_aside(p.a, '{}', '{}'))) with ordinality x(t, o) where position(' ' in public.directory_fold(x.t)) > 0
$$;
create function public.outreach_theirs(p_folds text[], p_ids uuid[]) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from unnest(p_folds) s(t), unnest(public.outreach_folds(public.outreach_person_names(p_ids))) n(t) where public.outreach_same(s.t, n.t) or (position(' ' in s.t) = 0 and s.t = split_part(n.t, ' ', 1)))
    or exists (select 1 from public.crm_contacts c, unnest(p_folds) s(t) where c.id = any (p_ids) and btrim(coalesce(c.last_name, '')) = '' and position(' ' in public.directory_fold(c.display_name)) = 0 and public.directory_fold(c.display_name) = split_part(s.t, ' ', 1) and s.t <> '')
$$;
create function public.outreach_not_theirs(r public.outreach_rows, p_folds text[]) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from unnest(public.outreach_folds(r.people)) x(t) where x.t <> all (p_folds) and public.outreach_theirs(array[x.t], array[r.contact_id]))
$$;
create function public.outreach_whose(r public.outreach_rows, p_folds text[]) returns uuid language sql stable security definer set search_path = public as $$
  select case when not public.outreach_not_theirs(r, p_folds) and public.outreach_theirs(p_folds, array[r.contact_id]) then r.contact_id end
$$;
create function public.outreach_names_left(p_ids uuid[], p_names text[], p_own uuid default null, p_since timestamptz default null) returns text[] language sql stable security definer set search_path = public as $$
  with y as (select s.contact_id, s.lifted_at, z.t from public.outreach_stops s, unnest(s.folds) z(t) where s.contact_id = any (p_ids) and s.kind <> 'died'),
  h as (select x.o, y.contact_id, y.lifted_at from unnest(p_names) with ordinality x(t, o) join y on public.outreach_same(y.t, public.directory_fold(x.t)))
  select coalesce(array_agg(x.t order by x.o), '{}') from unnest(p_names) with ordinality x(t, o)
    where not exists (select 1 from h where h.o = x.o and h.lifted_at is null and (p_own is null or h.contact_id = p_own))
      and not exists (select 1 from h where h.o = x.o and h.lifted_at is not null and not coalesce(h.lifted_at < p_since, false)
        and not exists (select 1 from public.outreach_stops l where l.contact_id = any (p_ids) and l.kind <> 'died' and l.lifted_at is null and l.created_at > h.lifted_at and public.outreach_theirs(l.folds, p_ids)))
$$;
create function public.outreach_name_put(p_who uuid, p_names text[], s public.outreach_stops, p_from uuid default null) returns uuid[] language plpgsql security definer set search_path = public as $$
declare f text[] := case when cardinality(p_names) = 0 then s.folds else public.outreach_folds(p_names) end; sid uuid;
begin
  insert into public.outreach_stops (names, folds, name_words, address, addr_key, contact_id, why, kind, from_stop, asked_on, created_at, created_by)
  values (left(coalesce(nullif(array_to_string(p_names, ' and '), ''), s.names), 500), f, public.outreach_words('', f), case when cardinality(p_names) = 0 then s.address else '' end, case when cardinality(p_names) = 0 then s.addr_key end, p_who,
    left('The same person as ' || s.names || case s.kind when 'status' then ', who is marked do not contact in People' else ', who asked not to be contacted' end, 1000), s.kind, p_from, s.asked_on, s.created_at, public.outreach_by()) returning id into sid;
  return public.outreach_stop_apply(sid, null);
end $$;
create function public.outreach_person_cover(p_contact uuid, p_stop uuid, p_since timestamptz default null) returns uuid[] language plpgsql security definer set search_path = public as $$
declare s public.outreach_stops; ids uuid[]; nms text[];
begin
  if p_contact is null then return '{}'; end if;
  select * into s from public.outreach_stops where id = p_stop; if s.id is null or s.lifted_at is not null or s.kind = 'died' then return '{}'; end if;
  p_contact := public.outreach_person_now(p_contact); ids := public.outreach_person_all(p_contact);
  if exists (select 1 from public.crm_contacts c where c.id = any (ids) and public.outreach_joint(c)) and cardinality(s.folds) < 2 and not public.outreach_body(s.names) and (cardinality(ids) = 1 or not public.outreach_theirs(s.folds, ids)) then return '{}'; end if;
  nms := public.outreach_names_left(ids, public.outreach_person_names(ids), null, coalesce(p_since, s.created_at)); if cardinality(nms) = 0 then return '{}'; end if;
  return public.outreach_name_put(p_contact, nms, s, s.id);
end $$;

create function public.outreach_status_left(p_ids uuid[] default null) returns table (id uuid, kind text, names text[], since timestamptz) language sql stable security definer set search_path = public as $$
  with m as materialized (select c.id, k.kind, h.n, h.since from public.crm_contacts c, lateral (select case c.status when 'deceased' then 'died' else 'status' end kind) k,
      lateral (select count(*) n, min(x.created_at) filter (where x.lifted_at is null) since, max(x.created_at) last from public.outreach_stops x where x.contact_id = c.id and x.kind = k.kind and x.unmarked_at is null) h
     where c.status in ('do_not_contact', 'deceased') and (p_ids is null or c.id = any (p_ids)) and not coalesce(c.custom, '{}'::jsonb) ? 'outreach_to' and not (c.archived_at is not null and coalesce(c.custom, '{}'::jsonb) ? 'joined_to')
       and (h.n = 0 or (h.since is not null and c.updated_at > h.last - interval '1 day'))),   -- (not saved since: no name can have changed. The day is for a save under way as it was put on)
  a as materialized (select m.*, public.outreach_person_all(m.id) ids from m), b as materialized (select a.*, public.outreach_person_names(a.ids) al from a)
  select b.id, b.kind, q.names, b.since from b, lateral (select case when b.n = 0 then b.al when b.kind = 'status' then public.outreach_names_left(b.ids, b.al)
      else array(select x.t from unnest(b.al) with ordinality x(t, o) where not exists (select 1 from public.outreach_stops y, unnest(y.folds) z(t) where y.contact_id = any (b.ids) and y.kind = 'died' and y.unmarked_at is null and public.outreach_same(z.t, public.directory_fold(x.t))) order by x.o) end names) q
   where cardinality(q.names) > 0 order by b.id
$$;
create function public.outreach_status_gone(p_ids uuid[] default null) returns setof uuid language sql stable security definer set search_path = public as $$
  select s.id from public.outreach_stops s join public.crm_contacts c on c.id = s.contact_id where s.kind <> 'asked' and s.unmarked_at is null and (p_ids is null or c.id = any (p_ids))
    and case when s.kind = 'status' then c.status <> 'do_not_contact' else c.status not in ('deceased', 'archived')
      and not exists (select 1 from public.crm_contacts z where z.id = any (public.outreach_person_all(c.id)) and z.id <> c.id and not coalesce(z.custom, '{}'::jsonb) ? 'joined') end
$$;
create function public.outreach_status_put(p_ids uuid[] default null, out p_on uuid[], out p_off uuid[]) language plpgsql security definer set search_path = public as $$
declare q record; z record; cid uuid; sid uuid;
begin
  p_on := '{}'; p_off := array(select public.outreach_status_gone(p_ids));
  update public.outreach_stops set unmarked_at = now() where id = any (p_off);
  p_off := array(select x.id from public.outreach_stops x where x.id = any (p_off) and x.kind = 'died' and x.lifted_at is null);
  for q in select * from public.outreach_status_left(p_ids) loop
    cid := public.outreach_person_now(q.id);   -- held, then read again: joined or changed a moment ago
    select * into z from public.outreach_status_left(array[cid]) l where l.kind = q.kind; if not found then continue; end if;
    sid := public.outreach_stop_put(z.names[1], z.names, '', null, cid, null, case z.kind when 'died' then 'Marked as having died in People' else 'Marked do not contact in People' end, null, z.kind);
    if z.since is not null then update public.outreach_stops set created_at = z.since where id = sid; end if;
    p_on := p_on || sid;
  end loop;
end $$;
create function public.outreach_status_run(p_ids uuid[] default null) returns int language plpgsql security definer set search_path = public as $$
declare p record; ids uuid[]; sid uuid; bs uuid[];
begin
  select * into p from public.outreach_status_put(p_ids); if cardinality(p.p_on || p.p_off) = 0 then return 0; end if;
  ids := array(select h.id from public.outreach_stops y, public.outreach_stop_rows(y.folds, y.addr_key, null) h where y.id = any (p.p_on || p.p_off));
  perform 1 from public.outreach_rows x where x.id = any (ids) order by x.id for update;
  bs := public.outreach_stop_lift(p.p_off); foreach sid in array p.p_on loop bs := bs || public.outreach_stop_apply(sid, null); end loop;
  perform public.outreach_settle(bs);
  return cardinality(p.p_on || p.p_off);
end $$;
create function public.outreach_status_sweep() returns int language plpgsql security definer set search_path = public as $$
begin perform pg_advisory_xact_lock(hashtext('public.outreach')); return public.outreach_status_run(); end $$;
create function public.agent_outreach_sweep() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object('added', case when exists (select 1 from public.outreach_status_left()) or exists (select 1 from public.outreach_status_gone()) then public.outreach_status_sweep() else 0 end);
end $$;

create function public.outreach_join_words(p_go uuid, p_keep uuid) returns text language plpgsql stable security definer set search_path = public as $$
declare ids uuid[] := array[p_go, p_keep]; nms text[]; off_ text[] := '{}'; k text; new_ boolean := exists (select 1 from public.outreach_status_left(ids) l where l.kind = 'status' and l.since is null);
begin
  select y.kind into k from public.outreach_stops y where y.contact_id = any (ids) and y.lifted_at is null and y.kind <> 'died' and public.outreach_theirs(y.folds, ids) order by y.kind limit 1;   -- asked before status
  if k is null and not new_ then return ''; end if;
  if not new_ then   -- (marked since he last lifted one: it holds for every name)
    nms := public.outreach_person_names(ids);
    off_ := array(select x.t from unnest(nms) with ordinality x(t, o) where x.t <> all (public.outreach_names_left(ids, nms))
      and not exists (select 1 from public.outreach_stops y, unnest(y.folds) z(t) where y.contact_id = any (ids) and y.lifted_at is null and y.kind <> 'died' and public.outreach_same(z.t, public.directory_fold(x.t))) order by x.o);
  end if;
  return case when k = 'asked' then 'They asked not to be contacted' else 'Marked do not contact in People' end || ', so letters and flyers stay held back, '
    || case when cardinality(off_) = 0 then 'under either name.' else 'but not for ' || array_to_string(off_, ' or ') || ', as you lifted that one.' end;
end $$;
create function public.outreach_join_take(p_go uuid, p_keep uuid) returns void language plpgsql security definer set search_path = public as $$
declare ids uuid[]; nms text[];
begin
  perform 1 from public.outreach_stops where contact_id in (p_go, p_keep) order by id for update nowait;
  ids := array(select r.id from public.outreach_rows r where r.contact_id in (p_go, p_keep));
  if exists (select 1 from public.outreach_stops where contact_id in (p_go, p_keep) and lifted_at is null) or exists (select 1 from public.outreach_status_left(array[p_go, p_keep])) then
    if not pg_try_advisory_xact_lock(hashtext('public.outreach')) then raise exception using errcode = 'lock_not_available', message = 'A batch is being filed'; end if;
    nms := public.outreach_person_names(array[p_go, p_keep]);
    ids := ids || array(select h.id from public.outreach_stop_rows(public.outreach_folds(nms), null, null) h)
      || array(select h.id from public.outreach_stops s, public.outreach_stop_rows(s.folds, s.addr_key, null) h where s.contact_id in (p_go, p_keep) and s.lifted_at is null)
      || array(select h.id from public.outreach_status_left(array[p_go, p_keep]) l, public.outreach_stop_rows(public.outreach_folds(l.names), null, null) h);
  end if;
  perform 1 from public.outreach_rows where id = any (ids) order by id for update nowait;
  perform 1 from public.outreach_batches where id in (select r.batch_id from public.outreach_rows r where r.id = any (ids)) order by id for no key update nowait;
end $$;
create function public.outreach_person_join(p_go uuid, p_keep uuid, p_gone boolean) returns void language plpgsql security definer set search_path = public as $$
declare gone boolean; s public.outreach_stops; who uuid; ids uuid[] := array[p_go, p_keep]; al text[]; own text[]; nms text[]; bs uuid[] := '{}';
begin
  if p_go is null or p_keep is null or p_go = p_keep then return; end if;
  gone := p_gone or exists (select 1 from public.crm_contacts where id = p_go and custom->>'joined_to' = p_keep::text);
  if gone then
    update public.outreach_rows set contact_id = p_keep where contact_id = p_go;
    update public.outreach_stops set contact_id = p_keep where contact_id = p_go;
    update public.crm_contacts set custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('outreach_to', p_keep) where id = p_go and not coalesce(custom, '{}'::jsonb) ? 'joined_to';
  else
    update public.outreach_rows r set contact_id = p_keep where r.contact_id = p_go and exists (select 1 from public.leads l where l.id = r.lead_id and l.contact_id = p_keep);
  end if;
  select x.* into s from public.outreach_stops x where x.contact_id = any (ids) and x.lifted_at is null and x.kind <> 'died' and public.outreach_theirs(x.folds, ids) order by (x.kind = 'asked') desc, x.asked_on desc, x.created_at desc, x.id limit 1;
  if s.id is null then return; end if;
  al := public.outreach_person_names(ids);
  for who in select v.w from unnest(case when gone then array[p_keep] else array[p_keep, p_go] end) v(w) order by exists (select 1 from public.outreach_stops y where y.contact_id = v.w and y.lifted_at is null and y.kind <> 'died'), v.w = p_go loop
    nms := public.outreach_names_left(ids, al);
    if cardinality(nms) = 0 then
      if exists (select 1 from public.outreach_stops y where y.contact_id = who and y.lifted_at is null and y.kind <> 'died' and public.outreach_theirs(y.folds, ids)) then continue; end if;
      own := public.outreach_person_names(array[who]);
      if cardinality(own) > 0 then   -- the names on its own record that are this person's
        nms := public.outreach_names_left(ids, array(select x.t from unnest(own) with ordinality x(t, o) where exists (select 1 from unnest(al) a(t) where public.outreach_same(public.directory_fold(a.t), public.directory_fold(x.t))) order by x.o), who);
        if cardinality(nms) = 0 then continue; end if;
      elsif exists (select 1 from public.outreach_stops y where y.contact_id = who and y.folds = s.folds and y.kind <> 'died' and y.lifted_at > s.created_at) then continue; end if;   -- he took it off here since
    end if;
    bs := bs || public.outreach_name_put(who, nms, s);
  end loop;
  perform public.outreach_settle(bs);
end $$;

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
    ('goal', 'area_reports.lead_id', 'moves', 'area reports made for it; a copy already sent never changes'),
    ('goal', 'crm_communication_links.lead_id', 'moves', 'calls and visits'),
    ('goal', 'crm_profiles.lead_id', 'moves', 'what they want; where the goal kept already has it, it goes into the notes'),
    ('goal', 'crm_tasks.lead_id', 'moves', 'steps; a goal has one open step, so where both do, the second goes into the notes'),
    ('goal', 'lead_people.lead_id', 'moves', 'people not already on the goal kept'),
    ('goal', 'outreach_rows.lead_id', 'moves', 'the letter or flyer the goal came from'),   -- 103
    ('goal', 'property_notes.lead_id', 'moves', 'notes about the home'),
    ('goal', 'report_signups.lead_id', 'moves', 'the sign-up the goal came from; nothing is sent'),
    ('home', 'record_shelf.record_id', 'stays', 'the shelf itself: the file that goes is put on it'),
    ('home', 'qa_answers.source_ref', 'moves', 'who they had in mind for the home, kept under the home itself; it goes with its answer'),
    ('home', 'offer_hits.property_id', 'stops', 'an offer form that was opened'),
    ('goal', 'person_links.source_id', 'stays', 'the row that says whose goal it was; the closed goal keeps its person'),
    ('person', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('person', 'doubles_told_apart.b', 'stays', 'a pair already told apart'),
    ('home', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('home', 'doubles_told_apart.b', 'stays', 'a pair already told apart'),
    ('goal', 'doubles_told_apart.a', 'stays', 'a pair already told apart'), ('goal', 'doubles_told_apart.b', 'stays', 'a pair already told apart')
  ) x(kind, col, does, note) where x.kind = p_kind
$$;

create or replace function public.double_take(p_kind text, p_keep uuid, p_go uuid) returns void
language plpgsql security definer set search_path = public as $$
declare r record; k text;
begin
  for i in 1 .. 8 loop
    begin
      for k in
        select 'lw0-person:' || q.value_norm from public.crm_contact_methods q where p_kind = 'person' and q.contact_id in (p_keep, p_go) and q.kind = 'email' and coalesce(q.value_norm, '') <> ''
        union select 'shelf:property:' || q.id from public.properties q where p_kind = 'home' and q.id in (p_keep, p_go)
        union select 'buyers:' || q.id from public.properties q where p_kind = 'home' and q.id in (p_keep, p_go)   -- 085: a plan being saved finishes first
        union select 'lw1-address:' || lower(public.lead_addr(q.address)) from public.properties q where p_kind = 'home' and q.id in (p_keep, p_go) order by 1
      loop
        if not pg_try_advisory_xact_lock(hashtext(k)) then raise exception using errcode = 'lock_not_available', message = 'Being used'; end if;
      end loop;
      execute format('select 1 from %s t where t.id in ($1, $2) order by t.id for update nowait', public.double_table(p_kind)) using p_keep, p_go;
      for r in select split_part(n.col, '.', 1) t, split_part(n.col, '.', 2) f from public.double_known(p_kind) n where n.col !~ '^(doubles_told_apart|record_shelf)\.' order by n.col loop
        execute format('select 1 from public.%I t where t.%I in ($1, $2) for no key update nowait', r.t, r.f) using p_keep, p_go;
      end loop;
      if p_kind = 'person' then
        perform 1 from public.leads l where l.id in (select x.lead_id from public.lead_people x where x.contact_id in (p_keep, p_go)) for no key update nowait;
        perform 1 from public.lead_people x where x.lead_id in (select y.lead_id from public.lead_people y where y.contact_id = p_go) for no key update nowait;
        perform 1 from public.agreements g where g.id in (select x.agreement_id from public.agreement_people x where x.contact_id = p_go) for no key update nowait;
        perform public.outreach_join_take(p_go, p_keep);   -- 103: their letters and any "do not contact", with every letter it will hold back
      elsif p_kind = 'home' then
        perform 1 from public.agreement_people x where x.agreement_id in (select g.id from public.agreements g where g.property_id = p_go) for no key update nowait;
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;

create or replace function public.double_side(p_kind text, p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.crm_contacts; p public.properties; l public.leads; o text[] := '{}'; w int := 0; n int; k int; f text := ''; s text; t record;
begin
  if p_kind = 'person' then
    select * into c from public.crm_contacts where id = p_id;
    for t in select m.value, m.kind, m.opted_out_at from public.crm_contact_methods m where m.contact_id = p_id and m.kind in ('mobile', 'phone') order by m.is_primary desc, m.created_at, m.id loop o := o || (t.value || case when t.opted_out_at is not null then ' (opted out)' else '' end); w := w + 1; end loop;
    if w = 0 then o := o || 'No phone number'::text; end if; n := w;
    for t in select m.value, m.opted_out_at from public.crm_contact_methods m where m.contact_id = p_id and m.kind = 'email' order by m.is_primary desc, m.created_at, m.id loop o := o || (t.value || case when t.opted_out_at is not null then ' (opted out)' else '' end); w := w + 1; end loop;
    if w = n then o := o || 'No email'::text; end if;
    select count(distinct x.property_id), min(split_part(q.address, ',', 1)) into n, s from public.crm_property_links x join public.properties q on q.id = x.property_id where x.contact_id = p_id and x.is_current and x.role in ('owner', 'vendor') and btrim(q.address) <> '';
    if n > 0 then o := o || (case when n = 1 then 'Owns ' || btrim(s) else 'Owns ' || n || ' homes' end); w := w + n; end if;
    select count(distinct x.property_id), min(split_part(q.address, ',', 1)) into n, s from public.property_people x join public.properties q on q.id = x.property_id where x.role <> 'former' and x.contact_id = p_id and not public.property_is_removed(x.property_id);
    if n > 0 then o := o || (case when n = 1 then 'On the file for ' || coalesce(nullif(btrim(s), ''), 'a home with no address yet') else 'On ' || n || ' property files' end); w := w + n * 2; end if;
    select count(*) into n from public.person_links x where x.contact_id = p_id and x.source = 'lawyer_link'; if n > 0 then o := o || ('Lawyer on ' || public.double_n(n, 'file', 'files')); w := w + n; end if;
    select count(*) filter (where g.status = 'open'), count(*) into n, k from public.leads g where g.contact_id = p_id or g.id in (select x.lead_id from public.lead_people x where x.contact_id = p_id);
    if n > 0 then o := o || public.double_n(n, 'open goal', 'open goals'); end if; if k > n then o := o || public.double_n(k - n, 'closed goal', 'closed goals'); end if; w := w + k * 2;
    select count(distinct x.communication_id) into n from public.crm_communication_links x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
    if btrim(coalesce(c.notes, '')) <> '' then o := o || '1 note'::text; w := w + 1; end if;
    select count(*) into n from public.property_documents x where x.contact_id = p_id and x.archived_at is null; if n > 0 then o := o || public.double_n(n, 'photo or document', 'photos and documents'); w := w + n; end if;
    if exists (select 1 from public.report_signups x where x.contact_id = p_id) then o := o || 'Signed up on the sales report'::text; w := w + 1; end if;
    select count(*) into n from public.area_reports x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
    select count(*) into n from public.outreach_rows x where x.contact_id = p_id; if n > 0 then o := o || public.double_n(n, 'letter or flyer', 'letters and flyers'); w := w + n; end if;   -- 103
    select public.contact_day(max(x.asked_on)) into s from public.outreach_stops x where x.contact_id = p_id and x.lifted_at is null and x.kind = 'asked' and public.outreach_theirs(x.folds, array[p_id]); if s is not null then o := o || ('Asked not to be contacted, ' || s); w := w + 1; end if;   -- 103
    if c.marketing_consent = 'opted_out' then o := o || 'No emails from you'::text; end if;
    if c.status = 'do_not_contact' then o := o || 'Do not contact'::text; elsif c.status = 'deceased' then o := o || 'Has died'::text; end if;
    f := public.person_formal(p_id); if f <> '' then o := o || (upper(left(f, 1)) || substr(f, 2)); w := w + 5; end if;
    return jsonb_build_object('id', p_id, 'name', public.person_shown(p_id), 'lines', to_jsonb(o), 'weight', w, 'formal', f);
  elsif p_kind = 'home' then
    select * into p from public.properties where id = p_id;
    if p.profile_only then o := o || 'From a goal, not a property file yet'::text; else w := w + 2; end if;
    select count(*) filter (where d.kind = 'Photo'), count(*) filter (where d.kind is distinct from 'Photo') into n, k from public.property_documents d where d.property_id = p_id and d.archived_at is null;
    o := o || (case when n = 0 then 'No photos' else public.double_n(n, 'photo', 'photos') end); if k > 0 then o := o || public.double_n(k, 'document', 'documents'); end if; w := w + n + k;
    select count(*) into n from public.property_people x where x.property_id = p_id and x.role <> 'former'; if n > 0 then o := o || public.double_n(n, 'person', 'people'); w := w + n; end if;
    select count(*) filter (where g.status = 'open'), count(*) into n, k from public.leads g where g.property_id = p_id;
    if n > 0 then o := o || public.double_n(n, 'open goal', 'open goals'); end if; if k > n then o := o || public.double_n(k - n, 'closed goal', 'closed goals'); end if; w := w + k * 2;
    select count(*) into n from public.first_visits x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'First visit', 'First visits'); w := w + n * 3; end if;
    select count(*) into n from public.appraisal_views x where x.property_id = p_id and x.status <> 'sent' and not exists (select 1 from public.record_shelf r where r.kind = 'appraisal' and r.record_id = x.id and r.state = 'removed'); if n > 0 then o := o || public.double_n(n, 'draft appraisal', 'draft appraisals'); w := w + n * 2; end if;
    select count(*) into n from public.agreements x where x.property_id = p_id and x.status = 'draft' and x.sent_at is null; if n > 0 then o := o || public.double_n(n, 'draft agreement', 'draft agreements'); w := w + n * 2; end if;
    if public.home_holds(p_id, 'buyers') then o := o || 'Buyer plan'::text; w := w + 2; end if;
    if public.campaign_package_there(p_id) then o := o || 'Marketing package'::text; w := w + 2; end if;   -- 098
    select count(*) into n from public.area_reports x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
    select count(distinct x.communication_id) into n from public.crm_communication_links x where x.property_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
    f := public.home_block_short(p_id); if f <> '' then o := o || f; w := w + 20; end if;
    return jsonb_build_object('id', p_id, 'name', btrim(p.address), 'lines', to_jsonb(o), 'weight', w, 'formal', f, 'file', not p.profile_only);
  end if;
  select * into l from public.leads where id = p_id;
  o := o || ('Started ' || public.shelf_day(l.created_at));
  if btrim(l.came_from) <> '' then o := o || left(l.came_from, 80); end if;
  select x.title, x.due_at into t from public.crm_tasks x where x.lead_id = p_id and x.done_at is null;
  if found then o := o || ('Next step: ' || left(t.title, 80) || coalesce(', ' || public.shelf_day(t.due_at), '')); w := w + 2; else o := o || 'No next step'::text; end if;
  select count(*) into n from public.lead_people x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'person', 'people'); w := w + n; end if;
  select count(distinct x.communication_id) into n from public.crm_communication_links x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'call or visit', 'calls and visits'); w := w + n; end if;
  select count(*) into n from public.crm_tasks x where x.lead_id = p_id and x.done_at is not null; if n > 0 then o := o || public.double_n(n, 'step done', 'steps done'); w := w + n; end if;
  select count(*) + case when btrim(l.notes) <> '' then 1 else 0 end into n from public.property_notes x where x.lead_id = p_id and x.removed_at is null; if n > 0 then o := o || public.double_n(n, 'note', 'notes'); w := w + n; end if;
  select count(*) into n from public.area_reports x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'area report', 'area reports'); w := w + n; end if;
  select count(*) into n from public.outreach_rows x where x.lead_id = p_id; if n > 0 then o := o || public.double_n(n, 'letter or flyer', 'letters and flyers'); w := w + n; end if;   -- 103
  if exists (select 1 from public.crm_profiles x where x.lead_id = p_id and public.want_words(x) <> '') then o := o || 'What they want is filled in'::text; w := w + 2; end if;
  if l.lockedon_added_at is not null then o := o || 'Added to LockedOn'::text; w := w + 1; end if;
  return jsonb_build_object('id', p_id, 'name', public.person_shown(l.contact_id), 'goal', l.kind, 'place', coalesce(nullif(btrim((select q.address from public.properties q where q.id = l.property_id)), ''), btrim(l.place)), 'lines', to_jsonb(o), 'weight', w, 'formal', '');
end $$;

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

create or replace function public.person_join_take(p_link uuid) returns void language plpgsql set search_path = public as $$
declare l public.person_links; who uuid[]; them uuid[]; pps uuid[]; pls uuid[]; pid uuid; nm text;
begin
  for i in 1 .. 8 loop
    begin
      select * into l from public.person_links where id = p_link for update nowait;
      if l.id is null or l.doubt is null or l.doubt_contact_id is null then return; end if;   -- nothing to join: agent_person_link_resolve says why
      who := array[l.contact_id, l.doubt_contact_id]; them := '{}'; pid := null; nm := null;
      perform 1 from public.crm_contacts where id = any (who) for update nowait;
      perform 1 from public.person_links where contact_id = any (who) or (doubt_contact_id = l.contact_id and doubt is not null) for update nowait;
      perform 1 from public.crm_contact_methods where contact_id = any (who) for update nowait;
      perform 1 from public.crm_property_links where contact_id = any (who) for no key update nowait;
      perform 1 from public.crm_profiles where contact_id = any (who) for no key update nowait;
      perform 1 from public.qa_answers where contact_id = any (who) for no key update nowait;
      perform public.outreach_join_take(l.contact_id, l.doubt_contact_id);   -- 103: their letters and any "do not contact", with every letter it will hold back
      perform 1 from public.properties where id = l.property_id or id in (select x.property_id from public.crm_property_links x where x.contact_id = l.contact_id) for key share nowait;
      perform 1 from public.property_documents d where d.id = (select c.card_doc_id from public.crm_contacts c where c.id = l.contact_id) for key share nowait;
      pps := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'property_people');
      pls := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'prelisting');
      perform 1 from public.prelistings where id = any (pls) for no key update nowait;
      perform 1 from public.properties where id in (select pl.property_id from public.prelistings pl where pl.id = any (pls)) for no key update nowait;
      if l.source = 'agreement_people' then
        perform 1 from public.agreement_people where id = l.source_id for no key update nowait;
        select a.property_id, y.legal_name into pid, nm from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = l.source_id;
        pps := pps || array(select x.id from public.property_people x where x.property_id = pid);
        perform 1 from public.property_timelines where property_id = pid and closed_at is null for no key update nowait;   -- 098's campaign_person_off notes there when that save gives a row on the file another name
      elsif l.source = 'ql_listing' then perform 1 from public.ql_listings where id = l.source_id for no key update nowait;
      elsif l.source in ('lead', 'lead_person') then
        perform 1 from public.leads x where x.contact_id = any (who) or x.told_by_contact_id = any (who) or (l.source = 'lead' and x.id = l.source_id)
          or x.id in (select y.lead_id from public.lead_people y where y.contact_id = any (who) or y.id = l.source_id) for no key update nowait;
        perform 1 from public.lead_people where contact_id = any (who) or id = l.source_id for update nowait;
        perform 1 from public.crm_relationships where from_contact_id = any (who) or to_contact_id = any (who) for no key update nowait;
        perform 1 from public.crm_tasks where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_communication_links where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.property_documents where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.area_reports where contact_id = l.contact_id for no key update nowait;   -- 086's, moved by 097's person_join_rest
      end if;
      if l.source = 'met' or exists (select 1 from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = l.contact_id and m.met is not null) then   -- 101: from here to its end, what met_person_join writes, wherever the question came from
        perform 1 from public.leads x where x.contact_id = l.contact_id or x.told_by_contact_id = l.contact_id or x.id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id) for no key update nowait;
        perform 1 from public.lead_people where lead_id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id) for update nowait;
        perform 1 from public.crm_relationships where from_contact_id = any (who) or to_contact_id = any (who) for no key update nowait;
        perform 1 from public.crm_tasks where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_communication_links where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.property_documents where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.area_reports where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_contacts where id in (select x.contact_id from public.leads x where x.contact_id is not null and x.id in (select y.lead_id from public.lead_people y where y.contact_id = l.contact_id)) for update nowait;
      end if;   -- 101
      perform 1 from public.property_people where id = any (pps) for no key update nowait;
      perform 1 from public.person_links where source = 'property_people' and source_id = any (pps) for update nowait;
      if l.source in ('agreement_people', 'lead', 'lead_person') then
        if l.source = 'agreement_people' then them := array(select x.contact_id from public.person_links x where x.source = 'property_people' and x.source_id = any (pps) union select x.contact_id from public.property_people x where x.id = any (pps) and x.contact_id is not null);
        else them := array(select x.contact_id from public.leads x where x.contact_id is not null and x.id = case when l.source = 'lead' then l.source_id else (select y.lead_id from public.lead_people y where y.id = l.source_id) end); end if;
        perform 1 from public.crm_contacts where id = any (them) for update nowait;
        perform 1 from public.crm_property_links where contact_id = any (them) for no key update nowait;
      end if;
      if exists (select 1 from (select pg_try_advisory_xact_lock(hashtext('lw0-person:' || k.v)) as got from (
              select m.value_norm as v from public.crm_contact_methods m where m.contact_id = any (who || them) and m.kind = 'email'
              union select lower(trim(y.email)) from public.agreement_people y where l.source = 'agreement_people' and y.id = l.source_id and trim(coalesce(y.email, '')) <> ''
              union select lower(trim(x.email)) from public.property_people x where x.id = any (pps) and trim(coalesce(x.email, '')) <> ''
              union select pid::text || ':' || public.norm_name(nm) where pid is not null and trim(coalesce(nm, '')) <> '') k offset 0) q where not q.got) then
        raise exception using errcode = 'lock_not_available', message = 'An email is busy';
      end if;
      return;
    exception when lock_not_available then
      if i = 8 then raise exception 'Busy, try again'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
end $$;

create or replace function public.agent_person_link_resolve(p_link uuid, p_same boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare l public.person_links; target uuid;
  no boolean := false;   -- 083
  mt boolean := false; said jsonb := '{}'::jsonb;   -- 101
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_same then perform pg_advisory_xact_lock(hashtext('person-same')); end if;   -- 083: one join at a time, before anything is read: two taps at once can't deadlock, and the second sees what the first did
  if p_same then perform public.person_join_take(p_link); end if;   -- 099: then everything written below, 083's takes included, at once and without waiting
  select * into l from public.person_links where id = p_link for update;
  if l.id is null then raise exception 'Not found'; end if;
  if l.doubt is null then raise exception 'Nothing to check here'; end if;
  if p_same then
    target := l.doubt_contact_id;
    if target is null then raise exception 'There is no other person to join this to'; end if;
    perform public.outreach_status_run(array[l.contact_id, target]);   -- 103: either is marked "do not contact" and not swept yet: put on while the record still says so
    mt := (l.source = 'met' or exists (select 1 from public.crm_communication_links x join public.crm_communications m on m.id = x.communication_id where x.contact_id = l.contact_id and m.met is not null))   -- 101: about someone saved from a meeting, wherever the question came from: all of them is joined, or nothing is
      and (select c.custom->>'joined_to' from public.crm_contacts c where c.id = l.contact_id) is distinct from target::text;   -- 101: not from the check for doubles (097), which has joined the rest already and answers each link this way
    update public.person_links set contact_id = target, matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
    insert into public.crm_contact_methods (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
      select target, m.kind, m.label, m.value, m.value_norm, false, m.opted_out_at, m.bounced_at, m.source, m.got, m.found_where, m.found_on from public.crm_contact_methods m where m.contact_id = l.contact_id
      on conflict (contact_id, kind, value_norm) do nothing;
    if l.source = 'property_people' then update public.property_people set contact_id = target where id = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'agreement_people' then update public.agreement_people set contact_id = target where id = l.source_id and signed_at is null and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_listing' then update public.ql_listings set vendor_contact_id = target where id = l.source_id and vendor_contact_id is not distinct from l.contact_id;
    elsif l.source = 'prelisting' then update public.qa_answers set contact_id = target where source = 'questionnaire' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source = 'ql_seller_lead' then update public.qa_answers set contact_id = target where source = 'quiet_list_seller_form' and source_ref = l.source_id and contact_id is not distinct from l.contact_id;
    elsif l.source in ('lead', 'lead_person') and not mt then perform public.lead_person_join(case when l.source = 'lead' then l.source_id else (select x.lead_id from public.lead_people x where x.id = l.source_id) end, l.contact_id, target);   -- 061, 101: not mt
    end if;
    if mt then said := public.met_person_join(l.contact_id, target, case when l.source not in ('met', 'lead', 'lead_person') then l.id end); end if;   -- 101
    if l.property_id is not null and l.role is not null   -- 101: the line below
      and not (mt and l.source in ('lead', 'lead_person') and l.role = 'owner') then   -- 101: met_person_join has done their homes, and never opens a link a file ended
      insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, source) values (target, l.property_id, l.role, true, current_date, l.source)
      on conflict (contact_id, property_id, role) do update set is_current = true, ended_on = null;
      if not exists (select 1 from public.person_links x where x.contact_id = l.contact_id and x.property_id = l.property_id and x.role = l.role) then
        update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id and property_id = l.property_id and role = l.role;
      end if;
    end if;
    for i in 1 .. 8 loop   -- 083: any other question naming the newer record, taken without waiting (as contact_take) before the two records are: another tap on one of them ends first, or this one says Busy
      begin perform 1 from public.person_links where doubt_contact_id = l.contact_id and doubt is not null order by id for update nowait; exit;   -- 083
      exception when lock_not_available then if i = 8 then raise exception 'Busy, try again'; end if; end;   -- 083
      perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));   -- 083
    end loop;   -- 083
    no := public.person_carry_no(l.contact_id, target);   -- 083: a no to emails comes across first, whether or not the newer one is then archived
    if not exists (select 1 from public.person_links where contact_id = l.contact_id) and not exists (select 1 from public.aml_files where contact_id = l.contact_id) then
      perform public.person_join_carry(l.contact_id, target);   -- 099: their tags, interests and picture, before their links end, whatever the question came from
      update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = l.contact_id;
      update public.crm_contacts set archived_at = now(), status = 'archived', notes = concat_ws(E'\n', notes, 'Joined to another record by Tim on ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY')) where id = l.contact_id;
      update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null and contact_id = target and doubt not like 'This name looks like more than one person%';   -- 083: the kept one's own question about the record now archived is the same pair, so it is answered
      update public.person_links set doubt_contact_id = null, updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null and contact_id = target;   -- 083: but one that asks him to split a name stays, asking about nobody else
      update public.person_links set doubt_contact_id = target, updated_at = now() where doubt_contact_id = l.contact_id and doubt is not null;   -- 083: any other question about it asks about the kept one, so a later no lands there
      perform public.outreach_person_join(l.contact_id, target, true);   -- 103: their letters, and every "do not contact", which then holds for both names
    else   -- 103: the newer record stays, as something else still names it: they are one person, so a "do not contact" on either holds on both
      perform public.outreach_person_join(l.contact_id, target, false);   -- 103
    end if;
  else
    update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = auth.jwt()->>'email', updated_at = now() where id = l.id;
  end if;
  if mt then return (select to_jsonb(x) from public.person_links x where x.id = l.id) || jsonb_build_object('said', said || case when no then jsonb_build_object('emails_no', true) else '{}'::jsonb end); end if;   -- 101: with what the join has to tell him
  if no then return (select to_jsonb(x) from public.person_links x where x.id = l.id) || jsonb_build_object('said', jsonb_build_object('emails_no', true)); end if;   -- 083: their yes became a no, so he is told
  return (select to_jsonb(x) from public.person_links x where x.id = l.id);
end $$;

create or replace function public.agent_person_double_join(p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare back jsonb; k public.crm_contacts; g public.crm_contacts; kept jsonb; moved jsonb; words text; l public.person_links; ld uuid; i int := 0; r record; best text; me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
  places jsonb; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform pg_advisory_xact_lock(hashtext('person-same'));   -- 083: one join of people at a time, taken before any row
  perform public.double_take('person', p_keep, p_go);
  back := public.double_ready('person', p_keep, p_go, p_seen); if back is not null then return back; end if;
  perform public.outreach_status_run(array[p_go, p_keep]);   -- 103: either is marked "do not contact" and not swept yet: put on while the record still says so
  select * into k from public.crm_contacts where id = p_keep; select * into g from public.crm_contacts where id = p_go;
  moved := public.double_moving('person', p_go);
  kept := jsonb_build_object('record', to_jsonb(k) - 'custom' - 'external_ids',
    'methods', (select jsonb_agg(to_jsonb(x)) from public.crm_contact_methods x where x.contact_id = p_keep), 'places', (select jsonb_agg(to_jsonb(x)) from public.crm_property_links x where x.contact_id = p_keep),
    'tags', (select jsonb_agg(x.tag_id) from public.crm_contact_tags x where x.contact_id = p_keep),
    'shared_goals', (select jsonb_agg(to_jsonb(x)) from public.lead_people x where x.contact_id = p_keep and x.lead_id in (select y.lead_id from public.lead_people y where y.contact_id = p_go)),
    'their_places', (select jsonb_agg(to_jsonb(x)) from public.crm_property_links x where x.contact_id = p_go));
  words := public.person_join_words(p_go, p_keep);
  select coalesce(jsonb_agg(jsonb_build_object('p', x.property_id, 'r', x.role, 'on', case when y.id is null then x.is_current when y.is_current then true else x.is_current and (coalesce(x.source, '') not in ('lead', 'relab_tim') or coalesce(y.source, '') in ('lead', 'relab_tim')) end,
      'started', least(x.started_on, y.started_on), 'ended', case when y.id is null then x.ended_on else y.ended_on end, 'notes', coalesce(nullif(y.notes, ''), x.notes), 'source', coalesce(y.source, x.source))), '[]'::jsonb) into places
    from public.crm_property_links x left join public.crm_property_links y on y.contact_id = p_keep and y.property_id = x.property_id and y.role = x.role where x.contact_id = p_go;
  places := (select coalesce(jsonb_agg(e), '[]'::jsonb) from jsonb_array_elements(places) e where e->>'r' not in ('enquirer', 'open_home_attendee', 'viewing'));   -- 099: an interest in a home goes with person_join_carry, below

  insert into public.crm_contact_methods as t (contact_id, kind, label, value, value_norm, is_primary, opted_out_at, bounced_at, source, got, found_where, found_on)
    select p_keep, x.kind, x.label, x.value, x.value_norm, false, x.opted_out_at, x.bounced_at, x.source, x.got, x.found_where, x.found_on from public.crm_contact_methods x where x.contact_id = p_go
    on conflict (contact_id, kind, value_norm) do update set opted_out_at = coalesce(t.opted_out_at, excluded.opted_out_at), bounced_at = coalesce(t.bounced_at, excluded.bounced_at) where (t.opted_out_at is null and excluded.opted_out_at is not null) or (t.bounced_at is null and excluded.bounced_at is not null);
  update public.crm_contact_methods t set got = x.got from public.crm_contact_methods x where t.contact_id = p_keep and x.contact_id = p_go and t.kind = 'email' and x.kind = 'email' and t.value_norm = x.value_norm and t.got = 'found' and x.got is distinct from 'found';
  update public.crm_contact_methods t set opted_out_at = (select min(z.opted_out_at) from public.crm_contact_methods z where z.contact_id in (p_keep, p_go) and z.value_norm = t.value_norm and z.kind in ('mobile', 'phone'))   -- a mobile kept as a phone is one number
   where t.contact_id = p_keep and t.kind in ('mobile', 'phone') and t.opted_out_at is null and exists (select 1 from public.crm_contact_methods z where z.contact_id in (p_keep, p_go) and z.value_norm = t.value_norm and z.kind in ('mobile', 'phone') and z.opted_out_at is not null);
  update public.crm_contact_methods t set is_primary = true where t.id in (select distinct on (case when x.kind in ('mobile', 'phone') then 'phone' else x.kind end) x.id from public.crm_contact_methods x where x.contact_id = p_keep
     and not exists (select 1 from public.crm_contact_methods z where z.contact_id = p_keep and z.is_primary and (z.kind = x.kind or (z.kind in ('mobile', 'phone') and x.kind in ('mobile', 'phone'))))
     and x.kind in ('email', 'mobile', 'phone') order by case when x.kind in ('mobile', 'phone') then 'phone' else x.kind end, x.created_at, x.id);

  best := case when array_position(array['lead', 'contact', 'customer', 'client'], g.relationship) > array_position(array['lead', 'contact', 'customer', 'client'], k.relationship) then g.relationship else k.relationship end;
  update public.crm_contacts set
    display_name = coalesce(nullif(btrim(k.display_name), ''), g.display_name, ''), first_name = coalesce(nullif(btrim(k.first_name), ''), g.first_name), last_name = coalesce(nullif(btrim(k.last_name), ''), g.last_name),
    preferred_name = coalesce(nullif(btrim(k.preferred_name), ''), g.preferred_name), legal_name = coalesce(nullif(btrim(k.legal_name), ''), g.legal_name), salutation = coalesce(nullif(btrim(k.salutation), ''), g.salutation),
    organisation_name = coalesce(nullif(btrim(k.organisation_name), ''), g.organisation_name), lead_source = coalesce(nullif(btrim(k.lead_source), ''), g.lead_source), primary_agent_email = coalesce(nullif(btrim(k.primary_agent_email), ''), g.primary_agent_email),
    summary = coalesce(nullif(btrim(k.summary), ''), g.summary), lockedon_client_id = coalesce(nullif(btrim(k.lockedon_client_id), ''), g.lockedon_client_id),
    how_met = coalesce(k.how_met, g.how_met), met_on = case when k.how_met is null then g.met_on else k.met_on end, how_met_note = case when k.how_met is null then g.how_met_note else k.how_met_note end,
    last_contacted_at = greatest(k.last_contacted_at, g.last_contacted_at), contact_since = least(k.contact_since, g.contact_since), relationship = best,
    status = case when 'deceased' in (g.status, k.status) then 'deceased' when 'do_not_contact' in (g.status, k.status) then 'do_not_contact' else k.status end,
    external_ids = coalesce(g.external_ids, '{}'::jsonb) || coalesce(k.external_ids, '{}'::jsonb),
    notes = case when words = '' then k.notes else concat_ws(E'\n', nullif(k.notes, ''), 'From the record joined on ' || dt || ': ' || rtrim(words, '. ') || '.') end
   where id = p_keep;

  perform public.person_carry_no(p_go, p_keep);

  for i in 1 .. 50 loop
    update public.area_reports x set sent_prev = y.sent_prev from public.area_reports y
     where x.contact_id in (p_go, p_keep) and y.contact_id in (p_go, p_keep) and y.sent_at = x.sent_prev and y.sent_at < x.sent_at and y.sent_prev is distinct from x.sent_prev;
    exit when not found;
  end loop;
  update public.area_reports x set sent_prev = greatest(x.sent_prev, (select max(v.at) from (select k.last_contacted_at union all select g.last_contacted_at
      union all select z.sent_prev from public.area_reports z where z.contact_id in (p_go, p_keep)) v(at)
     where v.at < x.sent_at and not exists (select 1 from public.area_reports y where y.contact_id in (p_go, p_keep) and y.sent_at = v.at)))
   where x.contact_id in (p_go, p_keep) and x.sent_at is not null;
  perform public.person_join_rest(null, p_go, p_keep);
  perform public.person_join_carry(p_go, p_keep);   -- 099: and as "Same person" does it: the homes they were interested in (the later date), and the picture picked for them, now its photo has come across
  perform public.outreach_person_join(p_go, p_keep, true);   -- 103: their letters, and every "do not contact", which then holds for both names
  loop
    i := i + 1; if i > 2000 then raise exception 'Too much on this record to join'; end if;
    select * into l from public.person_links where contact_id = p_go order by case when source in ('lead', 'lead_person') then 1 else 0 end, created_at, id limit 1; exit when not found;
    update public.person_links set doubt = coalesce(doubt, 'Joined by Tim'), doubt_contact_id = p_keep where id = l.id;
    perform public.agent_person_link_resolve(l.id, true);
    if l.doubt is not null and (l.doubt_contact_id <> p_keep or l.doubt like 'This name looks like more than one person%') then   -- 083: one that asks him to split a name stays
      update public.person_links set matched_by = l.matched_by, doubt = l.doubt, doubt_contact_id = nullif(l.doubt_contact_id, p_keep), resolved_at = null, resolved_by = null where id = l.id and contact_id = p_keep; end if;
  end loop;
  for ld in select x.lead_id from public.lead_people x where x.contact_id = p_go union select x.id from public.leads x where x.contact_id = p_go loop perform public.lead_person_join(ld, p_go, p_keep); end loop;
  for ld in select x.id from public.leads x where x.contact_id = p_keep loop perform public.lead_stamp_connected(ld); end loop;
  update public.person_links set matched_by = 'tim', doubt = null, doubt_contact_id = null, resolved_at = now(), resolved_by = me, updated_at = now() where contact_id = p_keep and doubt_contact_id in (p_go, p_keep) and doubt not like 'This name looks like more than one person%';
  update public.person_links set doubt_contact_id = null, updated_at = now() where contact_id = p_keep and doubt_contact_id in (p_go, p_keep);   -- 083: the one that asks him to split a name, asking about nobody else
  update public.person_links set doubt_contact_id = p_keep, updated_at = now() where doubt_contact_id = p_go;
  update public.first_visit_people x set contact_id = p_keep where x.contact_id = p_go and not exists (select 1 from public.first_visit_people y where y.first_visit_id = x.first_visit_id and y.contact_id = p_keep);
  update public.property_people set contact_id = p_keep where contact_id = p_go;
  update public.agreement_people x set contact_id = p_keep where x.contact_id = p_go and x.signed_at is null and exists (select 1 from public.agreements a where a.id = x.agreement_id and a.status = 'draft');
  update public.qa_answers set contact_id = p_keep where contact_id = p_go;
  update public.ql_listings set vendor_contact_id = p_keep where vendor_contact_id = p_go;
  update public.report_signups set contact_id = p_keep where contact_id = p_go;
  for r in select x.* from jsonb_to_recordset(places) x(p uuid, r text, "on" boolean, started date, ended date, notes text, source text) loop
    insert into public.crm_property_links (contact_id, property_id, role, is_current, started_on, ended_on, notes, source) values (p_keep, r.p, r.r, r."on", r.started, case when r."on" then null else coalesce(r.ended, current_date) end, r.notes, r.source)
    on conflict (contact_id, property_id, role) do update set is_current = excluded.is_current, started_on = excluded.started_on, ended_on = excluded.ended_on, notes = excluded.notes;
  end loop;
  update public.crm_property_links set is_current = false, ended_on = coalesce(ended_on, current_date) where contact_id = p_go and is_current;
  update public.crm_contacts set archived_at = coalesce(archived_at, now()), status = 'archived', archived_by = null,
    notes = case when archived_at is null then concat_ws(E'\n', nullif(notes, ''), 'Joined to another record by Tim on ' || dt) else notes end,
    custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', p_keep, 'joined', jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'status', g.status, 'moved', moved, 'kept_before', kept))
   where id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', public.person_shown(p_keep));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $$;

create or replace function public.agent_goal_double_join(p_keep uuid, p_go uuid, p_seen text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare back jsonb; k public.leads; g public.leads; moved jsonb; o text[] := '{}'; t public.crm_tasks; w public.crm_profiles; nt text; dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY'); me text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_keep is null or p_go is null or p_keep = p_go then raise exception 'Choose the one to keep'; end if;
  perform public.double_take('goal', p_keep, p_go);
  back := public.double_ready('goal', p_keep, p_go, p_seen); if back is not null then return back; end if;
  select * into k from public.leads where id = p_keep; select * into g from public.leads where id = p_go;
  moved := public.double_moving('goal', p_go);
  if exists (select 1 from public.crm_tasks x where x.lead_id = p_keep and x.done_at is null) then
    select * into t from public.crm_tasks x where x.lead_id = p_go and x.done_at is null;
    if found then
      if coalesce(t.source, '') not like 'report\_trail:%' then o := o || ('next step ' || rtrim(btrim(t.title), '. ') || coalesce(', due ' || public.contact_day((t.due_at at time zone 'Pacific/Auckland')::date), '') || coalesce(' (' || nullif(btrim(t.notes), '') || ')', '')); end if;
      update public.crm_tasks set lead_id = p_keep where lead_id = p_go and done_at is not null;
    else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  else update public.crm_tasks set lead_id = p_keep where lead_id = p_go; end if;
  update public.lead_people x set lead_id = p_keep, connect_first = false where x.lead_id = p_go and not exists (select 1 from public.lead_people y where y.lead_id = p_keep and y.contact_id = x.contact_id);
  update public.crm_communication_links set lead_id = p_keep where lead_id = p_go;
  update public.property_notes set lead_id = p_keep where lead_id = p_go;
  update public.report_signups set lead_id = p_keep where lead_id = p_go;
  update public.area_reports set lead_id = p_keep where lead_id = p_go;
  update public.outreach_rows set lead_id = p_keep where lead_id = p_go;   -- 103
  select * into w from public.crm_profiles x where x.lead_id = p_go;
  if found then
    if not exists (select 1 from public.crm_profiles x where x.lead_id = p_keep) then update public.crm_profiles set lead_id = p_keep where id = w.id;
    elsif public.want_words(w) <> '' then o := o || ('what they want: ' || public.want_words(w)); end if;
  end if;
  if btrim(g.said) <> '' and btrim(k.said) <> '' and public.norm_name(g.said) <> public.norm_name(k.said) then o := o || ('what was said: ' || btrim(g.said)); end if;
  if public.lead_source_read(k.source, k.came_from) <> public.lead_source_read(g.source, g.came_from) then o := o || ('source: ' || public.contact_how_word(public.lead_source_read(g.source, g.came_from))); end if;   -- 099: as each one reads, a sales report goal by its words
  if btrim(g.came_from) <> '' and btrim(k.came_from) <> '' and public.norm_name(g.came_from) <> public.norm_name(k.came_from) then o := o || ('came from ' || btrim(g.came_from)); end if;
  if btrim(g.link) <> '' and btrim(k.link) <> '' and g.link <> k.link then o := o || ('link ' || btrim(g.link)); end if;
  if g.told_by_contact_id is not null and k.told_by_contact_id is not null and g.told_by_contact_id <> k.told_by_contact_id then o := o || ('told by ' || public.person_shown(g.told_by_contact_id));
  elsif btrim(g.told_by) <> '' and btrim(k.told_by) <> '' and public.norm_name(g.told_by) <> public.norm_name(k.told_by) then o := o || ('told by ' || btrim(g.told_by)); end if;
  if btrim(g.notes) <> '' then o := o || ('its notes: ' || btrim(g.notes)); end if;
  nt := btrim(k.notes); if array_length(o, 1) > 0 then nt := concat_ws(E'\n', nullif(nt, ''), 'From the goal joined on ' || dt || ', ' || rtrim(array_to_string(o, '; '), '. ') || '.'); end if;
  if length(nt) > 20000 then raise exception 'The notes on these two are too long to go together. Shorten one first'; end if;
  update public.leads set source = case when public.lead_source_read(k.source, k.came_from) is not null then k.source when g.source is null and btrim(k.came_from) = '' then null else public.lead_source_read(g.source, g.came_from) end,   -- 099
    signs = public.lead_signs_in(to_jsonb(k.signs || g.signs)) where id = p_keep;   -- 099
  update public.leads set notes = nt, said = case when btrim(k.said) = '' then g.said else k.said end, came_from = case when btrim(k.came_from) = '' then g.came_from else k.came_from end,
    link = case when btrim(k.link) = '' then g.link else k.link end, told_by = case when btrim(k.told_by) = '' and k.told_by_contact_id is null then g.told_by else k.told_by end,
    told_by_contact_id = case when btrim(k.told_by) = '' or k.told_by_contact_id is not null then coalesce(k.told_by_contact_id, g.told_by_contact_id) else null end,
    place = case when btrim(k.place) = '' then g.place else k.place end, card_doc_id = coalesce(k.card_doc_id, g.card_doc_id),
    lockedon_added_at = least(k.lockedon_added_at, g.lockedon_added_at), became_file_at = least(k.became_file_at, g.became_file_at) where id = p_keep;
  perform public.lead_stamp_connected(p_keep);
  perform public.area_report_mark(p_keep); perform public.area_report_mark(p_go);   -- 086: "Prospective seller" goes with the reports
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'joined', closed_note = 'Joined to the goal you kept, on ' || dt,
    joined = jsonb_build_object('to', p_keep, 'at', now(), 'by', me, 'moved', moved, 'kept_before', to_jsonb(k)) where id = p_go;
  return jsonb_build_object('state', 'joined', 'id', p_keep, 'name', public.person_shown(k.contact_id));
exception when lock_not_available or deadlock_detected then raise exception 'Busy, try again';
end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure::text sig, p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'outreach\_%' or p.proname like 'agent\_outreach%') loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f.sig);
    if f.proname like 'agent\_outreach%' then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop;
end $$;

  -- ── additive, and who may do what ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?outreach(_|$)' and p.proname <> all (joins);
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S') and c.relname !~ '^outreach_'), '')
    || coalesce((select string_agg(to_jsonb(y1)::text, ',' order by y1.schemaname, y1.tablename, y1.policyname) from pg_policies y1 where not (y1.schemaname = 'public' and y1.tablename = any (tabs))), '')
    || coalesce((select string_agg(pg_get_constraintdef(k.oid), ',' order by k.oid) from pg_constraint k where k.connamespace = 'public'::regnamespace and k.conrelid::regclass::text !~ 'outreach_'), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal and t.tgrelid::regclass::text !~ 'outreach_'), '')) into rels_after;
  out := out || 'no other function, table, constraint, policy, trigger or grant changed: ' || (others_before = others_after and rels_before = rels_after) || '; ';
  select count(*) = 8 and bool_and(p.proacl::text is not distinct from fns0->p.proname->>'a' and (select string_agg(ln, E'\n' order by no1) from regexp_split_to_table(pg_get_functiondef(p.oid), E'\n') with ordinality q1(ln, no1) where ln !~ '-- 103' and ln !~ '^\s*--')
      = (select string_agg(ln, E'\n' order by no1) from regexp_split_to_table(fns0->p.proname->>'t', E'\n') with ordinality q1(ln, no1) where ln !~ '^\s*--')) into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins);
  out := out || 'the eight joining functions are as they were but for lines marked 103, who may call them too: ' || ok || '; ';
  select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert, update, delete, truncate, references, trigger')
      and not has_table_privilege('anon', c.oid, 'select, insert, update, delete, truncate, references, trigger') and not has_table_privilege('service_role', c.oid, 'select, insert, update, delete, truncate')
      and (select count(*) = 1 and bool_and(y1.cmd = 'SELECT' and y1.qual ~ 'is_agent') from pg_policies y1 where y1.schemaname = 'public' and y1.tablename = c.relname)) and count(*) = 4
    into ok from pg_class c where c.relnamespace = 'public'::regnamespace and c.relname = any (tabs);
  out := out || 'the four tables have row security, one read policy for Tim, and nobody writes to them directly: ' || ok || '; ';
  select count(*) = 11 and bool_and(p.prosecdef and p.proconfig = array['search_path=public'] and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')
      and p.prosrc ~ '^[^;]*(;[^;]*)*?begin\s+if not public\.is_agent\(\) then raise') into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^agent_outreach';
  out := out || 'Tim''s eleven functions: security definer, is_agent checked first, closed to anon: ' || ok || '; ';
  select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('service_role', p.oid, 'execute') and p.proconfig = array['search_path=public']) into ok
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^outreach_';
  out := out || 'the helpers are nobody''s to call: ' || ok || '; ';
  foreach e in array array['', stranger] loop
    perform set_config('request.jwt.claims', e, true); n := 0;
    begin perform public.agent_outreach(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_file('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_batch(gen_random_uuid()); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_row(gen_random_uuid()); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_mark('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_reply('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_decide(gen_random_uuid(), '{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_next(gen_random_uuid(), '{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_stop('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_results(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_outreach_sweep(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    out := out || case when e = '' then 'nobody signed in' else 'someone who isn''t Tim' end || ' is refused by all eleven: ' || (n = 11) || '; ';
  end loop;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_outreach();
  out := out || 'empty at first: ' || (j->'batches' = '[]' and j->'next' = '[]' and public.agent_outreach_results()->'batches' = '[]') || '; ';

  -- ── two records that are one person (the check for doubles, "Same person"), and two goals: the letters and every "do not contact" go along ──
  declare
    a uuid; b uuid; keep uuid; go uuid; sa uuid; sb uuid; la uuid; lb uuid; lk uuid; lk2 uuid; g1 uuid; g2 uuid; ra uuid; i int := 0; s text; src text; side text; ev text; evs uuid[]; pl jsonb; bads text := ''; both text := ''; sames text := ''; stays text := ''; goals text := ''; lifts text := ''; pairs text := ''; offs text := ''; joints text := ''; marks text := ''; mets text := '';
  begin
    -- a batch with one letter to each name: what became of each, in order
    create function pg_temp.rbj_send(p_key text, p_names text[]) returns text language plpgsql as $f$
    declare v jsonb; begin
      v := public.agent_outreach_file(jsonb_build_object('format', 'mre.outreach/1', 'batch', 'rbj-' || p_key, 'name', 'Rb join', 'kind', 'letter', 'suburb', 'Rbvale', 'rows', (select jsonb_agg(jsonb_build_object('address', x.o || ' Rbj' || p_key || ' Street', 'names', x.t) order by x.o) from unnest(p_names) with ordinality x(t, o))));
      return (select string_agg(r.send || case when r.why <> '' then ' ' || r.why else '' end, ', ' order by r.walk) from public.outreach_rows r where r.batch_id = (v->>'batch_id')::uuid); end $f$;
    -- someone in People with a number and, when p_letter, a letter they answered; p_stop: they then asked not to be contacted, on that letter or by itself
    create function pg_temp.rbj_person(p_name text, p_phone text, p_key text, p_letter boolean, p_stop boolean) returns uuid language plpgsql as $f$
    declare c uuid; r uuid; begin
      insert into public.crm_contacts (kind, display_name, first_name, lead_source, relationship) values ('person', p_name, split_part(p_name, ' ', 1), 'other', 'contact') returning id into c;
      insert into public.crm_contact_methods (contact_id, kind, value, is_primary, source) values (c, 'mobile', p_phone, true, 'tim');
      if p_letter then
        perform pg_temp.rbj_send(p_key, array[p_name]); select x.id into r from public.outreach_rows x join public.outreach_batches y on y.id = x.batch_id where y.batch_key = 'rbj-' || p_key;
        perform public.agent_outreach_reply(jsonb_build_object('row', r, 'how', 'called', 'said', 'offer', 'client_key', 'rbjreply-' || p_key)); perform public.agent_outreach_next(r, jsonb_build_object('do', 'contact', 'contact_id', c));
        if p_stop then perform public.agent_outreach_reply(jsonb_build_object('row', r, 'how', 'called', 'said', 'stop', 'client_key', 'rbjstopit-' || p_key)); end if;
      elsif p_stop then perform public.agent_outreach_stop(jsonb_build_object('names', p_name, 'contact_id', c));
      end if;
      return c; end $f$;

    -- the check for doubles, each way round. One was "Rbjo... Rbstop..." when they asked; the other record is under a married name, with a letter of its own
    foreach side in array array['keep the one who asked', 'keep the other', 'both asked'] loop
      i := i + 1; s := translate(i::text, '123456789', 'abcdefghi');
      a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 95' || (10 + i), 'askd' || s, true, true); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 95' || (10 + i), 'wedd' || s, true, side = 'both asked');
      perform pg_temp.rbj_send('early' || s, array['Rbjo' || s || ' Rbwed' || s]);
      select id into sa from public.outreach_stops where contact_id = a and lifted_at is null; select id into sb from public.outreach_stops where contact_id = b and lifted_at is null;
      select md5(string_agg(e1::text, '|' order by e1.id)) into ev from public.outreach_events e1; select array_agg(id) into evs from public.outreach_events;
      if side = 'keep the other' then keep := b; go := a; else keep := a; go := b; end if;
      j := public.agent_double_get('person', keep, go); pl := case when (j->'a'->>'id')::uuid = keep then j->'a' else j->'b' end;
      if not (pl->'keep'->>'ok' = 'true' and pl->'keep'->'moves' @> '["1 letter or flyer"]' and (pl->'keep'->'moves' @> '["1 request not to be contacted"]') = (side <> 'keep the one who asked')
          and pl->'keep'->'stays' @> '["They asked not to be contacted, so letters and flyers stay held back, under either name."]' and pl->'lines' @> '["1 letter or flyer"]' and (pl->'lines')::text ~ 'Asked not to be contacted, [0-9]' = (side <> 'keep the other')) then bads := bads || side || ', what he is shown: ' || pl::text || ' '; end if;
      if public.double_strangers('person', go) <> '' then bads := bads || side || ', a stranger: ' || public.double_strangers('person', go) || ' '; end if;
      j2 := public.agent_person_double_join(keep, go, j->>'seen');
      if j2->>'state' is distinct from 'joined' or exists (select 1 from public.outreach_rows where contact_id = go) or exists (select 1 from public.outreach_stops where contact_id = go) or (select count(*) from public.outreach_rows where contact_id = keep) <> 2
        or not exists (select 1 from public.outreach_stops x1 where x1.id = sa and x1.contact_id = keep and x1.lifted_at is null and x1.row_id is not null and x1.names = 'Rbjo' || s || ' Rbstop' || s)
        or (side = 'both asked' and (not exists (select 1 from public.outreach_stops x1 where x1.id = sb and x1.contact_id = keep and x1.lifted_at is null) or (select count(*) from public.outreach_stops where contact_id = keep) <> 2)) or (side <> 'both asked' and (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 2)
        or (select custom->'joined'->'moved' ? 'outreach_rows.contact_id' and (custom->'joined'->'moved' ? 'outreach_stops.contact_id') = (side <> 'keep the one who asked') from public.crm_contacts where id = go) is not true
        or (select md5(string_agg(e1::text, '|' order by e1.id)) from public.outreach_events e1 where e1.id = any (evs)) <> ev then bads := bads || side || ', where they went: ' || j2::text || ' '; end if;
      st := pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s, 'Rbzed Rbwed' || s, 'Ann Rbfree' || s || ' and Rbjo' || s || ' Rbwed' || s]);
      if st <> 'left_out stop, left_out stop, send, left_out stop' or (select r.send || ' ' || r.why from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s) <> 'left_out stop' then bads := bads || side || ', letters after: ' || st || ' '; end if;
      if side = 'both asked' then   -- one lifted: the other still holds the name it is for
        perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'lift', true)); lifts := pg_temp.rbj_send('lift' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]);
        if (select lifted_at from public.outreach_stops where id = sb) is not null then lifts := lifts || ' (the other was lifted too)'; end if; end if;
    end loop;
    out := out || 'doubles joined, each way round and with both asking: the letters and every "do not contact" go to the one kept, no history changes, and both names are held back, filed before or after: ' || (bads = '') || case when bads <> '' then ' [' || replace(bads, ';', ',') || ']' else '' end || '; ';
    out := out || 'both asked and one is lifted: the other stands: ' || (lifts = 'send, left_out stop') || case when lifts <> 'send, left_out stop' then ' [' || lifts || ']' else '' end || '; ';

    -- "Same person", every kind of question, the newer one asking and the one kept asking
    foreach src in array array['property_people', 'agreement_people', 'prelisting', 'offer_signer', 'lawyer_link', 'ql_listing', 'ql_seller_lead', 'lead', 'lead_person', 'named_share'] loop
      foreach side in array array['newer', 'kept'] loop
        i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); if not many and src in ('agreement_people', 'prelisting', 'ql_seller_lead', 'lead_person', 'offer_signer', 'lawyer_link', 'named_share') then continue; end if; if not many and (i / 2) % 2 = 0 and side = 'newer' or not many and (i / 2) % 2 = 1 and side = 'kept' then continue; end if;
        a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 96' || (10 + i), 'askd' || s, true, true); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 97' || (10 + i), 'wedd' || s, true, false);
        if side = 'newer' then keep := b; go := a; else keep := a; go := b; end if;
        insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (go, src, gen_random_uuid(), 'new', 'Same number as Rb', keep) returning id into lk;
        perform public.agent_person_link_resolve(lk, true);
        st := pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]);
        if st <> 'left_out stop, left_out stop' or (select archived_at from public.crm_contacts where id = go) is null or exists (select 1 from public.outreach_rows where contact_id = go) or exists (select 1 from public.outreach_stops where contact_id = go) or (select count(*) from public.outreach_rows where contact_id = keep) <> 2
          or (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 2 or public.outreach_person_now(go) <> keep then sames := sames || src || ', ' || side || ': ' || st || ' '; end if;
      end loop;
    end loop;
    out := out || '"Same person", ' || case when many then 'all ten' else 'three of the ten' end || ' kinds of question, whichever of them asked: the same: ' || (sames = '') || case when sames <> '' then ' [' || replace(sames, ';', ',') || ']' else '' end || '; ';
    -- a stop saved for the record that has gone (his page was open) goes on the one kept
    j := public.agent_outreach_stop(jsonb_build_object('names', 'Rblate Rbwed' || s, 'contact_id', go)); out := out || 'one put on for a record already joined goes on the one kept: ' || ((j->>'contact_id')::uuid = keep) || '; ';
    -- someone met (101): "Same person" on the meeting's own question, on the lead of one who might sell, and on a file's. Whichever of them asked, or is
    -- marked in People and not swept yet, joined by met_person_join: the meeting goes across, the letters and every "do not contact" with it, once each
    create function pg_temp.rbj_asks(p_c uuid, p_name text, p_key text) returns void language plpgsql as $f$ declare r uuid; begin
      perform pg_temp.rbj_send(p_key, array[p_name]); select x.id into r from public.outreach_rows x join public.outreach_batches y on y.id = x.batch_id where y.batch_key = 'rbj-' || p_key;
      perform public.agent_outreach_reply(jsonb_build_object('row', r, 'how', 'called', 'said', 'offer', 'client_key', 'rbjreply-' || p_key)); perform public.agent_outreach_next(r, jsonb_build_object('do', 'contact', 'contact_id', p_c)); end $f$;
    foreach src in array array['Just met', 'Might sell', 'a file'] loop
      foreach side in array array['newer', 'kept', 'newer marked', 'kept marked'] loop
        i := i + 1; s := 'q' || translate(i::text, '0123456789', 'jabcdefghi'); if not many and (src, side) not in (('Just met', 'newer marked'), ('Might sell', 'kept')) then continue; end if;   -- (every one of them on the stand-in)
        keep := pg_temp.rbj_person('Rbjo' || s || ' Rbhad' || s, '021 001 95' || (10 + i), 'had' || s, true, false);
        j := public.agent_met_save(jsonb_build_object('how', 'Door knock', 'who', case src when 'a file' then 'Just met' else src end, 'name', 'Rbjo' || s || ' Rbmet' || s, 'phone', case when src <> 'a file' then '021 001 95' || (10 + i) end, 'place', 'Rbvale')); go := (j->>'contact_id')::uuid;
        perform pg_temp.rbj_asks(go, 'Rbjo' || s || ' Rbmet' || s, 'met' || s);
        if src = 'a file' then insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (go, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rb', keep) returning id into lk;
        else select id into lk from public.person_links where contact_id = go and doubt_contact_id = keep and source = case src when 'Might sell' then 'lead' else 'met' end; end if;
        if lk is null then mets := mets || src || ', ' || side || ', not asked: ' || j::text || ' '; continue; end if;
        a := case when side like 'newer%' then go else keep end; select display_name into k from public.crm_contacts where id = a;
        if side like '%marked' then update public.crm_contacts set status = 'do_not_contact' where id = a; else perform public.agent_outreach_stop(jsonb_build_object('names', k, 'contact_id', a)); end if;
        perform public.agent_person_link_resolve(lk, true);
        st := pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbhad' || s, 'Rbjo' || s || ' Rbmet' || s, 'Rbzed Rbmet' || s]);
        if st <> 'left_out stop, left_out stop, send' or (select archived_at from public.crm_contacts where id = go) is null or exists (select 1 from public.outreach_rows where contact_id = go) or exists (select 1 from public.outreach_stops where contact_id = go) or (select count(*) from public.outreach_rows where contact_id = keep) <> 2
          or (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 2 or (select count(*) from public.outreach_stops where contact_id = keep) <> 2 or public.outreach_person_now(go) <> keep or (select custom->>'joined_to' from public.crm_contacts where id = go) is distinct from keep::text
          or not exists (select 1 from public.crm_communication_links where communication_id = (j->>'id')::uuid and contact_id = keep) or public.agent_outreach_sweep()->>'added' <> '0' then mets := mets || src || ', ' || side || ': ' || st || ' '; end if;
      end loop;
    end loop;
    -- one with no name (on the stand-in); and a join that is refused, which keeps nothing: not even the mark in People it started by putting on
    if many then i := i + 1; s := 'q' || translate(i::text, '0123456789', 'jabcdefghi'); keep := pg_temp.rbj_person('Rbjo' || s || ' Rbhad' || s, '021 001 95' || (10 + i), 'had' || s, true, true); j := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Just met', 'phone', '021 001 95' || (10 + i))); go := (j->>'contact_id')::uuid;
    perform public.agent_person_link_resolve((select id from public.person_links where contact_id = go and doubt_contact_id = keep), true);
    if (select archived_at from public.crm_contacts where id = go) is null or (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 1 then mets := mets || 'with no name '; end if; end if;
    i := i + 1; s := 'q' || translate(i::text, '0123456789', 'jabcdefghi'); keep := pg_temp.rbj_person('Rbjo' || s || ' Rbhad' || s, '021 001 95' || (10 + i), 'had' || s, true, false); j := public.agent_met_save(jsonb_build_object('how', 'Event', 'who', 'Just met', 'name', 'Rbjo' || s || ' Rbmet' || s, 'phone', '021 001 95' || (10 + i))); go := (j->>'contact_id')::uuid;
    insert into public.person_links (contact_id, source, source_id, matched_by) values (go, 'offer_signer', gen_random_uuid(), 'new'); update public.crm_contacts set status = 'do_not_contact' where id = go; ok := false;
    begin perform public.agent_person_link_resolve((select id from public.person_links where contact_id = go and doubt_contact_id = keep), true); exception when others then ok := sqlerrm like 'The newer record is on an offer, so the two can''t be joined%'; end;
    if not ok or exists (select 1 from public.outreach_stops where contact_id in (go, keep)) or (select count(*) from public.outreach_rows where contact_id = keep) <> 1 then mets := mets || 'refused '; end if;
    out := out || 'someone met, joined by ' || case when many then 'the meeting''s question, a lead''s or a file''s' else 'the meeting''s question or a lead''s' end || ', whichever of them asked: the letters and every "do not contact" go along, for both names, once each: ' || (mets = '') || case when mets <> '' then ' [' || replace(mets, ';', ',') || ']' else '' end || '; ';

    -- the newer record stays, as something else still names it: each page has its own, both names are held, nothing is put on twice; then the last question archives it
    foreach side in array array['newer', 'kept'] loop
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi');
      a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 96' || (10 + i), 'askd' || s, true, true); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 97' || (10 + i), 'wedd' || s, true, false);
      if side = 'newer' then keep := b; go := a; else keep := a; go := b; end if;
      insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (go, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rb', keep) returning id into lk; insert into public.person_links (contact_id, source, source_id, matched_by) values (go, 'lawyer_link', gen_random_uuid(), 'new') returning id into lk2;
      perform public.agent_person_link_resolve(lk, true);
      if (select archived_at from public.crm_contacts where id = go) is not null or (select count(*) from public.outreach_rows where contact_id = go) <> 1 or (select string_agg(q1.c, '|') from (select count(*)::text c from public.outreach_stops where contact_id in (keep, go) and lifted_at is null group by contact_id) q1) <> '1|1'
        or pg_temp.rbj_send('stay' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]) <> 'left_out stop, left_out stop' then stays := stays || side || ', while it stays '; end if;
      update public.person_links set doubt = 'Same name', doubt_contact_id = keep where id = lk2; perform public.agent_person_link_resolve(lk2, true);
      if (select archived_at from public.crm_contacts where id = go) is null or (select count(*) from public.outreach_stops where contact_id = keep and lifted_at is null) <> 2 or exists (select 1 from public.outreach_stops where contact_id = go) or exists (select 1 from public.outreach_rows where contact_id = go) then stays := stays || side || ', once it goes '; end if;
    end loop;
    out := out || 'when the newer record stays, "do not contact" is on both, and goes with it later: ' || (stays = '') || case when stays <> '' then ' [' || stays || ']' else '' end || '; ';
    -- nobody asked: the letters go along, and no "do not contact" comes from nowhere
    i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 9601', 'askd' || s, true, false); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 9601', 'wedd' || s, true, false);
    j := public.agent_double_get('person', a, b); perform public.agent_person_double_join(a, b, j->>'seen');
    out := out || 'nobody asked: the letters go, and nobody is held back: ' || ((select count(*) = 2 from public.outreach_rows where contact_id = a) and not exists (select 1 from public.outreach_stops where contact_id in (a, b)) and pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]) = 'send, send') || '; ';

    -- whose "do not contact" it is. A couple's letter with the first owner's record on it; only the second one asked: it isn't the first one's, and a join
    -- puts nothing on for the first. An older one that names somebody else moves with the record and makes no more either.
    foreach side in array array['reply', 'button'] loop if not many and side = 'button' then continue; end if;   -- (every one of them on the stand-in)
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbann' || s || ' Rbpair' || s, '021 000 98' || i, 'solo' || s, false, false); b := pg_temp.rbj_person('Rbann' || s || ' Rbwed' || s, '021 000 98' || i, 'solo' || s, false, false);
      perform pg_temp.rbj_send('pair' || s, array['Rbann' || s || ' Rbpair' || s || ' and Rbbob' || s || ' Rbpair' || s]); select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-pair' || s;
      update public.outreach_rows set contact_id = a where id = ra;
      if side = 'reply' then perform public.agent_outreach_reply(jsonb_build_object('row', ra, 'how', 'called', 'said', 'stop', 'who', jsonb_build_array('Rbbob' || s || ' Rbpair' || s), 'client_key', 'rbjpair-2' || s)); select id into sa from public.outreach_stops where row_id = ra;
        if (select contact_id from public.outreach_stops where id = sa) is not null then pairs := pairs || 'the second one''s is on the first one''s record '; end if;
        update public.outreach_stops set contact_id = a where id = sa;   -- as an older one was saved
      else update public.outreach_rows set aside = jsonb_build_object('Rbann' || s || ' Rbpair' || s, 'agent') where id = ra; j := public.agent_outreach_stop(jsonb_build_object('row', ra)); sa := (j->>'id')::uuid;
        if j->>'names' <> 'Rbbob' || s || ' Rbpair' || s or j->>'contact_id' is not null then pairs := pairs || 'the button: ' || j::text || ' '; end if;
      end if;
      j := public.agent_double_get('person', b, a);
      if j::text ~ 'They asked not to be contacted|Asked not to be contacted' then pairs := pairs || side || ', shown: ' || j::text || ' '; end if;
      perform public.agent_person_double_join(b, a, j->>'seen');
      if exists (select 1 from public.outreach_stops where id <> sa and contact_id in (a, b)) or (side = 'reply' and not exists (select 1 from public.outreach_stops where id = sa and contact_id = b and lifted_at is null))
        or pg_temp.rbj_send('paired' || s, array['Rbann' || s || ' Rbpair' || s, 'Rbann' || s || ' Rbwed' || s, 'Rbbob' || s || ' Rbpair' || s]) <> 'send, send, left_out stop' then pairs := pairs || side || ', after the join '; end if;
    end loop;
    out := out || 'only one of a couple asked: the other''s record says nothing, and a join holds nobody back who never asked: ' || (pairs = '') || case when pairs <> '' then ' [' || replace(pairs, ';', ',') || ']' else '' end || '; ';

    -- a name whose own "do not contact" Tim lifted stays lifted through a join, unless a newer one names it
    foreach side in array array['lifted', 'lifted, then asked again', 'lifted, both pages stay'] loop if not many and side = 'lifted, then asked again' then continue; end if;   -- (every one of them on the stand-in)
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 98' || i, 'askd' || s, false, true); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 98' || i, 'wedd' || s, false, true);
      select id into sb from public.outreach_stops where contact_id = b and lifted_at is null; perform public.agent_outreach_stop(jsonb_build_object('stop', sb, 'lift', true)); update public.outreach_stops set created_at = created_at - interval '1 minute' where id = sb;
      if side = 'lifted, then asked again' then perform public.agent_outreach_stop(jsonb_build_object('names', 'Rbjo' || s || ' Rbwed' || s, 'contact_id', b)); end if;
      if side = 'lifted, both pages stay' then
        insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (b, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rb', a) returning id into lk; insert into public.person_links (contact_id, source, source_id, matched_by) values (b, 'lawyer_link', gen_random_uuid(), 'new');
        perform public.agent_person_link_resolve(lk, true); if (select archived_at from public.crm_contacts where id = b) is not null then offs := offs || side || ': it went '; end if;
      else j := public.agent_double_get('person', a, b);
        if (j::text ~ ('but not for Rbjo' || s || ' Rbwed' || s || ', as you lifted that one')) <> (side = 'lifted') then offs := offs || side || ', shown: ' || j::text || ' '; end if;
        perform public.agent_person_double_join(a, b, j->>'seen'); end if;
      st := pg_temp.rbj_send('late' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s]);
      if st <> (case side when 'lifted, then asked again' then 'left_out stop, left_out stop' else 'left_out stop, send' end) then offs := offs || side || ': ' || st || ' '; end if;
    end loop;
    out := out || 'what Tim lifted isn''t brought back by a join, unless they asked again: ' || (offs = '') || case when offs <> '' then ' [' || replace(offs, ';', ',') || ']' else '' end || '; ';

    -- a "do not contact" put on somebody's record later holds for the names of records joined into theirs; taken off again, those go too
    i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbjo' || s || ' Rbstop' || s, '021 000 98' || i, 'askd' || s, false, false); b := pg_temp.rbj_person('Rbjo' || s || ' Rbwed' || s, '021 000 98' || i, 'wedd' || s, false, false);
    j := public.agent_double_get('person', a, b); perform public.agent_person_double_join(a, b, j->>'seen'); perform pg_temp.rbj_send('early' || s, array['Rbjo' || s || ' Rbstop' || s, 'Rbjo' || s || ' Rbwed' || s, 'Rbother' || s || ' Rbwed' || s]);
    sa := (public.agent_outreach_stop(jsonb_build_object('names', 'Rbjo' || s || ' Rbstop' || s))->>'id')::uuid; st := (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', a)); st := st || ' | ' || (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', a)); n := (select count(*) from public.outreach_stops where contact_id = a);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', '')); st := st || ' | ' || (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', a)); st := st || ' | ' || (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-early' || s);
    out := out || 'one put on a joined person''s record afterwards holds for both names, once, and off again with the link: ' || (n = 2 and st = 'left_out, send, send | left_out, left_out, send | left_out, send, send | left_out, left_out, send') || case when n = 2 and st = 'left_out, send, send | left_out, left_out, send | left_out, send, send | left_out, left_out, send' then '' else ' [' || n || ': ' || st || ']' end || '; ';

    -- a record under two people's names joined to one of them: the other isn't held back; and linked to it, only the one who asked is
    foreach side in array array['the joint one goes', 'the joint one stays', 'the other of the two asked'] loop if not many and side <> 'the other of the two asked' then continue; end if;   -- (every one of them on the stand-in)
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbann' || s || ' Rbstop' || s, '021 000 98' || i, 'askd' || s, false, side <> 'the other of the two asked'); b := pg_temp.rbj_person('Rbann' || s || ' and Rbbob' || s || ' Rbwed' || s, '021 000 98' || i, 'none' || s, false, false);
      if side = 'the other of the two asked' then sa := (public.agent_outreach_stop(jsonb_build_object('names', 'Rbbob' || s || ' Rbwed' || s))->>'id')::uuid; perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', b));
        if (select count(*) from public.outreach_stops where contact_id = b) <> 1 then joints := joints || 'linked to the joint one, it made more '; end if; end if;
      if side = 'the joint one goes' then keep := a; go := b; else keep := b; go := a; end if;
      j := public.agent_double_get('person', keep, go); perform public.agent_person_double_join(keep, go, j->>'seen'); st := pg_temp.rbj_send('late' || s, array['Rbann' || s || ' Rbstop' || s, 'Rbann' || s || ' Rbwed' || s, 'Rbbob' || s || ' Rbwed' || s]);
      if st <> (case side when 'the other of the two asked' then 'send, send, left_out stop' else 'left_out stop, left_out stop, send' end) then joints := joints || side || ': ' || st || ' '; end if;
    end loop;
    out := out || 'a record under two names joined to one of them never holds back the other: ' || (joints = '') || case when joints <> '' then ' [' || replace(joints, ';', ',') || ']' else '' end || '; ';

    -- marked in People: "do not contact" holds letters back, having died only asks him; once each, and a lift stands
    i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); a := pg_temp.rbj_person('Rbmark' || s || ' Rbdnc' || s, '021 000 9890', 'mark' || s, false, false); b := pg_temp.rbj_person('Rblate' || s || ' Rbgone' || s, '021 000 9891', 'gone' || s, false, false);
    st := pg_temp.rbj_send('before' || s, array['Rbmark' || s || ' Rbdnc' || s, 'R Rbdnc' || s, 'Rblate' || s || ' Rbgone' || s, 'Rbfree' || s || ' Rbgone' || s]); marks := '';
    update public.crm_contacts set status = 'do_not_contact' where id = a; update public.crm_contacts set status = 'deceased', archived_at = now() where id = b;
    j := public.agent_outreach_sweep(); st := st || ' | ' || (select string_agg(r.send || case when r.why <> '' then ' ' || r.why else '' end, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-before' || s);
    st := st || ' | ' || pg_temp.rbj_send('after' || s, array['Rbmark' || s || ' Rbdnc' || s, 'R Rbdnc' || s, 'Rblate' || s || ' Rbgone' || s, 'Rbfree' || s || ' Rbgone' || s]);
    if j->>'added' <> '2' or st <> 'send, send, send, send | left_out stop, check maybe, check died, send | left_out stop, check maybe, check died, send' then marks := marks || j::text || ': ' || st || ' '; end if;
    select id into sa from public.outreach_stops where contact_id = a and kind = 'status' and address = '' and addr_key is null and why = 'Marked do not contact in People'; select id into sb from public.outreach_stops where contact_id = b and kind = 'died';
    if sa is null or sb is null or public.agent_outreach_sweep()->>'added' <> '0' then marks := marks || 'not once each '; end if;
    select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-after' || s and r.walk = 3; j := public.agent_outreach_row(ra);
    if j->'stops' <> '[]' or not j->'flags' @> jsonb_build_array(jsonb_build_object('code', 'died', 'who', jsonb_build_array('Rblate' || s || ' Rbgone' || s))) or public.double_side('person', b)::text ~* 'asked not' or public.double_side('person', a)::text ~* 'asked not' then marks := marks || 'one who has died reads as a request: ' || j::text || ' '; end if;
    if public.agent_outreach_decide(ra, '{"do":"send"}')->>'send' <> 'send' or public.agent_outreach_decide(ra, '{"do":"leave_out"}')->>'send' <> 'left_out' or public.agent_outreach_decide(ra, '{"do":"different"}')->>'send' <> 'send' then marks := marks || 'he can''t say what to do with it '; end if;
    if (select x1->>'to_check' from jsonb_array_elements(public.agent_outreach()->'batches') x1 where x1->>'id' = (select batch_id::text from public.outreach_rows where id = ra)) is distinct from '1' then marks := marks || 'the count to check '; end if;
    -- lifted, and swept again: still lifted. A filing finds one marked since by itself, and holds back the letters filed before too
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'lift', true)); perform public.outreach_status_sweep();
    x := pg_temp.rbj_person('Rbnew' || s || ' Rbdnc' || s || 'x', '021 000 9892', 'new' || s, false, false); perform pg_temp.rbj_send('filed' || s, array['Rbnew' || s || ' Rbdnc' || s || 'x']); update public.crm_contacts set status = 'do_not_contact' where id = x;
    st := pg_temp.rbj_send('lifted' || s, array['Rbmark' || s || ' Rbdnc' || s, 'Rbnew' || s || ' Rbdnc' || s || 'x']); st := st || ' | ' || (select r.send from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-filed' || s);
    if st <> 'send, left_out stop | left_out' or (select lifted_at from public.outreach_stops where id = sa) is null then marks := marks || 'after a lift: ' || st || ' '; end if;
    out := out || 'marked in People: "do not contact" holds letters back, one who has died is only to check and never a request, once each, and what he lifts stays lifted: ' || (marks = '') || case when marks <> '' then ' [' || replace(marks, ';', ',') || ']' else '' end || '; ';

    -- ── what the sixth review found ──
    -- a letter kept as a person, who then asked: p_who are the ones ticked, one after the other. Whose it is, whether he is asked, and a new letter to each name
    create function pg_temp.rbj_ask(p_key text, p_title text, p_person text, p_who text[], p_ways text[]) returns text language plpgsql as $f$
    declare c uuid; r uuid; w text; v jsonb; begin
      insert into public.crm_contacts (kind, display_name, first_name, lead_source, relationship) values ('person', p_person, split_part(p_person, ' ', 1), 'other', 'contact') returning id into c;
      perform pg_temp.rbj_send('k' || p_key, array[p_title]); select x.id into r from public.outreach_rows x join public.outreach_batches y on y.id = x.batch_id where y.batch_key = 'rbj-k' || p_key;
      update public.outreach_rows set contact_id = c, outcome = 'contact' where id = r;
      foreach w in array p_who loop if w = '*' then perform public.agent_outreach_stop(jsonb_build_object('row', r)); continue; end if;   -- (*: the button on the letter, not a reply)
        perform public.agent_outreach_reply(jsonb_build_object('row', r, 'how', 'called', 'said', 'stop', 'client_key', 'rbjask-' || p_key || md5(w)) || case when w = '' then '{}'::jsonb else jsonb_build_object('who', jsonb_build_array(w)) end); end loop;
      v := public.agent_outreach_row(r);
      return (select count(*) filter (where contact_id = c) > 0 from public.outreach_stops) || ', ' || (v->'stops' @> '[{"ask":true}]') || ', ' || pg_temp.rbj_send('n' || p_key, p_ways); end $f$;
    -- "yes, it's them", as the page sends it, for the request under these names on that letter: whose is on the person's record then, and a new letter to each name
    create function pg_temp.rbj_yes(p_key text, p_names text, p_ways text[]) returns text language plpgsql as $f$
    declare v jsonb; q jsonb; begin
      select public.agent_outreach_row(x.id) into v from public.outreach_rows x join public.outreach_batches y on y.id = x.batch_id where y.batch_key = 'rbj-k' || p_key;
      select z into q from jsonb_array_elements(v->'stops') z where z->>'names' = p_names and z->'ask' = 'true'; if q is null then return 'not asked'; end if;
      perform public.agent_outreach_stop(jsonb_build_object('stop', q->>'id', 'contact_id', v->'contact'->>'id'));
      return (select string_agg(names, ' + ' order by names collate "C") from public.outreach_stops where contact_id = (v->'contact'->>'id')::uuid and lifted_at is null) || ', ' || pg_temp.rbj_send('y' || p_key, p_ways); end $f$;
    create function pg_temp.rbj_marked(p_name text, p_status text) returns uuid language sql as $f$ insert into public.crm_contacts (kind, display_name, lead_source, relationship, status) values ('person', p_name, 'other', 'contact', p_status) returning id $f$;
    create function pg_temp.rbj_same(p_go uuid, p_keep uuid) returns void language plpgsql as $f$ declare l uuid; begin
      insert into public.person_links (contact_id, source, source_id, matched_by, doubt, doubt_contact_id) values (p_go, 'offer_signer', gen_random_uuid(), 'new', 'Same number as Rb', p_keep) returning id into l; perform public.agent_person_link_resolve(l, true); end $f$;
    -- 1. the title has the name another way: only he can say it is them (outreach_whose), and when he does it holds for the record's own name too
    st := concat_ws(' | ', pg_temp.rbj_ask('a', 'J Rbsixa', 'Rbjane Rbsixa', '{""}', '{J Rbsixa,Rbjane Rbsixa}'), pg_temp.rbj_ask('b', 'Rbjane Rbsixbmaiden', 'Rbjane Rbsixbwed', '{""}', '{Rbjane Rbsixbmaiden,Rbjane Rbsixbwed}'), pg_temp.rbj_ask('c', 'Rbsixc Holdings Limited', 'Rbann Rbsixd', '{""}', '{Rbsixc Holdings Limited,Rbann Rbsixd}'),
      pg_temp.rbj_ask('d', 'R Rbsixe and M Rbsixe', 'Rbmia Rbsixe', '{""}', '{R Rbsixe and M Rbsixe,Rbmia Rbsixe}'), pg_temp.rbj_ask('e', 'R Rbsixf and M Rbsixf', 'Rbmia Rbsixf', '{R Rbsixf,M Rbsixf}', '{M Rbsixf,Rbmia Rbsixf}'));
    st := st || ' | ' || pg_temp.rbj_yes('b', 'Rbjane Rbsixbmaiden', '{Rbjane Rbsixbwed}'); e := 'false, true, left_out stop, send | false, true, left_out stop, send | false, true, left_out stop, send | false, true, left_out stop, check maybe | false, true, left_out stop, check maybe | Rbjane Rbsixbmaiden + Rbjane Rbsixbwed, left_out stop';
    out := out || 'the title has their name another way, or a company, or both of a couple asked: not on their record till he says so, and then for its name too: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_ask('f', 'R Rbsixg and M Rbsixg', 'Rbmia Rbsixgwed', '{M Rbsixg}', '{M Rbsixg,Rbmia Rbsixgwed}'), pg_temp.rbj_ask('g', 'Rbpam Rbsixh and Rbquin Rbsixh', 'Rbpam Rbsixh', '{Rbquin Rbsixh}', '{Rbpam Rbsixh,Rbquin Rbsixh}'), pg_temp.rbj_ask('h', 'Rbpam Rbsixi and Rbquin Rbsixi', 'Rbpam and Rbquin Rbsixi', '{""}', '{Rbpam Rbsixi,Rbquin Rbsixi}'));
    out := out || 'only one of a couple asked and no name says which: he is asked, not when they are plainly the other one, and both, on a record of the two, hold both: ' || (st = 'false, true, left_out stop, send | false, false, send, left_out stop | true, false, left_out stop, left_out stop') || case when st = 'false, true, left_out stop, send | false, false, send, left_out stop | true, false, left_out stop, left_out stop' then '' else ' [' || st || ']' end || '; ';
    -- (the seventh review) never on the record of somebody who didn't ask, and never silent: everyone on a title of two asked, and the record's name isn't plainly one of theirs
    -- (a short form, a married name, a tenant); and one of two whose names both fit the record asked
    st := pg_temp.rbj_ask('m', 'Rbann Rbsixm and Rbben Rbsixm', 'Rbtom Rbtenantm', '{""}', '{Rbtom Rbtenantm}');
    if many then st := concat_ws(' | ', st, pg_temp.rbj_ask('j', 'Rbben and Rbannie Rbsixj', 'Rbann Rbsixj', '{""}', '{Rbann Rbsixj}'), pg_temp.rbj_ask('k', 'Rbelizabeth Rbsixk and Rbron Rbsixk', 'Rbliz Rbsixk', '{""}', '{Rbron Rbsixk,Rbliz Rbsixk}'), pg_temp.rbj_ask('l', 'R Rbsixl and M Rbsixl', 'Rbmia Rbsixlwed', '{""}', '{M Rbsixl,Rbmia Rbsixlwed}'),
      pg_temp.rbj_ask('q', 'Rbann Rbsixq and Rbben Rbsixq', 'Rbtom Rbtenantq', '{Rbann Rbsixq,Rbben Rbsixq}', '{Rbtom Rbtenantq}')); end if;   -- (every one of them on the stand-in)
    e := 'false, true, send' || case when many then ' | false, true, check maybe | false, true, left_out stop, send | false, true, left_out stop, send | false, true, send' else '' end;
    out := out || 'both of a couple asked, and the record''s name is not plainly one of theirs, a tenant''s too: he is asked: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := pg_temp.rbj_ask('n', 'Rbsam John Rbsixn and Rbsam Mary Rbsixn', 'Rbsam Rbsixn', '{Rbsam Mary Rbsixn}', '{Rbsam Mary Rbsixn}');
    if many then st := concat_ws(' | ', st, pg_temp.rbj_ask('o', 'Rbsam Rbsixo and Rbsam Rbfoxo', 'Rbsam', '{Rbsam Rbfoxo}', '{Rbsam Rbfoxo,Rbsam Rbsixo}'), pg_temp.rbj_ask('p', 'Rbsam Rbsixp and Rbsam Rbfoxp', 'Rbsam Rbsixp', '{Rbsam Rbfoxp}', '{Rbsam Rbfoxp,Rbsam Rbsixp}')); end if;
    e := 'false, true, left_out stop' || case when many then ' | false, true, left_out stop, send | false, false, left_out stop, send' else '' end;
    out := out || 'one of two with the same first name asked: when the record could be either he is asked, and not when it is plainly the other one: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    -- (the eighth review) one owner, by a reply and by the button, an owner and a company, or a title with no names, and their tenant's record; a relative whose name starts the same;
    -- and one who could be the record asks, then the other owner. Nothing on the record, a letter to its name elsewhere never left out, and he is asked. Then he says yes, for one request each
    st := concat_ws(' | ', pg_temp.rbj_ask('ra', 'Rbann Rbevena', 'Rbtom Rbtenanta', '{""}', '{Rbtom Rbtenanta}'), pg_temp.rbj_ask('rb', 'Rbann Rbevenb', 'Rbtom Rbtenantb', '{*}', '{Rbtom Rbtenantb}'), pg_temp.rbj_ask('rc', 'Rbann Rbevenc and Rbevenc Holdings Limited', 'Rbtom Rbtenantc', '{""}', '{Rbtom Rbtenantc}'),
      pg_temp.rbj_ask('rd', '', 'Rbtom Rbtenantd', '{""}', '{Rbtom Rbtenantd}'), pg_temp.rbj_ask('re', 'Rbjohn Rbevene and Rbmary Rbevene', 'Rbjo Rbevene', '{""}', '{Rbjo Rbevene}'), pg_temp.rbj_ask('rf', 'Rbquin Rbevenf and Rbivy Rbevenf', 'Rbquinton Rbevenf', '{Rbquin Rbevenf,Rbivy Rbevenf}', '{Rbquinton Rbevenf}'));
    e := 'false, true, send | false, true, send | false, true, send | false, true, send | false, true, check maybe | false, true, check maybe';
    out := out || 'a tenant''s record, a relative''s, or one that could be the first who asked when the other asks next: nothing is on it, and he is asked: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_yes('ra', 'Rbann Rbevena', '{Rbtom Rbtenanta}'), pg_temp.rbj_yes('re', 'Rbjohn Rbevene and Rbmary Rbevene', '{Rbjo Rbevene}'), pg_temp.rbj_yes('rf', 'Rbquin Rbevenf', '{Rbquinton Rbevenf}'));
    e := 'Rbann Rbevena + Rbtom Rbtenanta, left_out stop | Rbjo Rbevene + Rbjohn Rbevene and Rbmary Rbevene, left_out stop | Rbquin Rbevenf + Rbquinton Rbevenf, left_out stop';
    out := out || 'and when he says it is them, that request and no other is on their record, and holds for their name: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    st := concat_ws(' | ', pg_temp.rbj_ask('rg', 'Rbann Rbeveng', 'Rbann Rbeveng', '{""}', '{Rbann Rbeveng}'), pg_temp.rbj_ask('rh', 'Rbann Rbevenh and Rbben Rbevenh', 'Rbann Rbevenh', '{Rbann Rbevenh}', '{Rbann Rbevenh,Rbben Rbevenh}'), pg_temp.rbj_ask('ri', 'Rbann Rbeveni and Rbben Rbeveni', 'Rbben Rbeveni', '{""}', '{Rbben Rbeveni}'));
    e := 'true, false, left_out stop | true, false, left_out stop, send | true, false, left_out stop';
    out := out || 'a name that is plainly theirs still goes on their record by itself: ' || (st = e) || case when st = e then '' else ' [' || st || ']' end || '; ';
    -- 2. asked again after he had lifted it, for a person with two names. 9. two requests on them, and one unlinked
    a := pg_temp.rbj_marked('Rbjo Rbsixold', 'active'); b := pg_temp.rbj_marked('Rbjo Rbsixnew', 'active'); perform pg_temp.rbj_same(b, a);
    perform public.agent_outreach_stop(jsonb_build_object('names', 'Rbjo Rbsixold', 'contact_id', a)); perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = a; update public.outreach_stops set created_at = created_at - interval '2 minutes', lifted_at = lifted_at - interval '1 minute' where contact_id = a;
    st := pg_temp.rbj_send('six2a', '{Rbjo Rbsixold,Rbjo Rbsixnew}'); sa := (public.agent_outreach_stop(jsonb_build_object('names', 'Rbjo Rbsixold', 'contact_id', a))->>'id')::uuid; st := st || ' | ' || pg_temp.rbj_send('six2b', '{Rbjo Rbsixold,Rbjo Rbsixnew}');
    -- (only the other name lifted: a third name joined on brings nothing back)
    perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = a and x1.lifted_at is null and x1.names = 'Rbjo Rbsixnew'; update public.outreach_stops set created_at = created_at - interval '1 minute' where contact_id = a and lifted_at is null; update public.outreach_stops set created_at = created_at - interval '1 minute', lifted_at = lifted_at - interval '30 seconds' where contact_id = a and lifted_at = now();
    perform pg_temp.rbj_same(pg_temp.rbj_marked('Rbjo Rbsixthree', 'active'), a); perform pg_temp.rbj_same(pg_temp.rbj_marked('Rbjo Rbsixfour', 'active'), a); st := st || ' | ' || pg_temp.rbj_send('six2c', '{Rbjo Rbsixold,Rbjo Rbsixnew,Rbjo Rbsixthree,Rbjo Rbsixfour}');
    out := out || 'asked again after a lift: both names are held, and a lift since stands through two more joins: ' || (st = 'send, send | left_out stop, left_out stop | left_out stop, send, left_out stop, left_out stop') || case when st = 'send, send | left_out stop, left_out stop | left_out stop, send, left_out stop, left_out stop' then '' else ' [' || st || ']' end || '; ';
    a := pg_temp.rbj_marked('Rbjo Rbsixuold', 'active'); b := pg_temp.rbj_marked('Rbjo Rbsixunew', 'active'); perform pg_temp.rbj_same(b, a);
    sa := (public.agent_outreach_stop('{"names":"Rbjo Rbsixuold"}')->>'id')::uuid; sb := (public.agent_outreach_stop('{"names":"Rbjo Rbsixuold","address":"9 Rbsix Street","suburb":"Rbvale"}')->>'id')::uuid; perform public.agent_outreach_stop(jsonb_build_object('stop', x1.t, 'contact_id', a)) from unnest(array[sa, sb]) x1(t);
    perform public.agent_outreach_stop(jsonb_build_object('stop', sa, 'contact_id', '')); st := pg_temp.rbj_send('six9a', '{Rbjo Rbsixuold,Rbjo Rbsixunew}'); perform public.agent_outreach_stop(jsonb_build_object('stop', sb, 'contact_id', '')); st := st || ' | ' || pg_temp.rbj_send('six9b', '{Rbjo Rbsixuold,Rbjo Rbsixunew}');
    out := out || 'one of two unlinked: the other still holds for both names, and off with it: ' || (st = 'left_out stop, left_out stop | left_out stop, send') || case when st = 'left_out stop, left_out stop | left_out stop, send' then '' else ' [' || st || ']' end || '; ';
    -- 3. marked, lifted, not marked any more, marked again. 7. a name changed since. 11. a name that can't be matched
    a := pg_temp.rbj_marked('Rbdes Rbsixm', 'do_not_contact'); st := public.outreach_status_sweep()::text; perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = a; st := st || public.outreach_status_sweep();
    update public.crm_contacts set status = 'active' where id = a; st := st || public.outreach_status_sweep(); st := st || case when exists (select 1 from public.outreach_status_gone()) then ' not noted' else '' end; update public.crm_contacts set status = 'do_not_contact' where id = a; st := st || ' ' || pg_temp.rbj_send('six3a', '{Rbdes Rbsixm}');
    update public.crm_contacts set status = 'active' where id = a; perform public.outreach_status_sweep(); st := st || ' ' || pg_temp.rbj_send('six3b', '{Rbdes Rbsixm}'); update public.crm_contacts set status = 'do_not_contact' where id = a; st := st || ' ' || public.outreach_status_sweep(); st := st || public.outreach_status_sweep() || (select count(*) from public.outreach_stops where contact_id = a);
    out := out || 'marked again in People after a lift and being unmarked: held again, once, and unmarked alone, it still holds: ' || (st = '100 left_out stop left_out stop 102') || case when st = '100 left_out stop left_out stop 102' then '' else ' [' || st || ']' end || '; ';
    a := pg_temp.rbj_marked('Rbfay Rbsixn', 'do_not_contact'); b := pg_temp.rbj_marked('Rbgus Rbsixo', 'deceased'); x := pg_temp.rbj_marked('Rbsixp (neighbour)', 'do_not_contact'); c1 := pg_temp.rbj_marked('Rbhal Rbsixq', 'do_not_contact'); st := public.outreach_status_sweep() || ' '; perform pg_temp.rbj_send('six7a', '{Rbfay Rbsixnwed,Rbgus Rbsixowed}');
    perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = c1; update public.crm_contacts set display_name = display_name || 'wed' where id in (a, b, c1); st := st || (select count(*) from public.outreach_status_left()) || public.outreach_status_sweep(); st := st || public.outreach_status_sweep() || ' ' || (select string_agg(r.send || ' ' || r.why, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six7a')
      || ' | ' || pg_temp.rbj_send('six7b', '{Rbfay Rbsixn,Rbfay Rbsixnwed,Rbgus Rbsixowed,Rbhal Rbsixqwed}');
    out := out || 'a name changed since they were swept is held too, once, not one whose mark he lifted, and a record with no name to match never asks for the lock: ' || (st = '3 220 left_out stop, check died | left_out stop, left_out stop, check died, send') || case when st = '3 220 left_out stop, check died | left_out stop, left_out stop, check died, send' then '' else ' [' || st || ']' end || '; ';
    -- marked and joined before any sweep, the kept one with a lift of its own. 12. what he is shown first
    st := ''; foreach side in array array['doubles', 'same, it goes', 'same, it stays'] loop if not many and side = 'same, it goes' then continue; end if; i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi');
      a := pg_temp.rbj_person('Rbeve Rbsixr' || s, '021 000 99' || i, 'sr' || s, false, false); b := pg_temp.rbj_person('Rbeve Rbsixs' || s, '021 000 99' || i, 'ss' || s, false, false); perform pg_temp.rbj_send('six3w' || s, array['Rbeve Rbsixr' || s, 'Rbeve Rbsixs' || s]);
      update public.crm_contacts set status = 'do_not_contact' where id = a; perform public.outreach_status_sweep(); perform public.agent_outreach_stop(jsonb_build_object('stop', x1.id, 'lift', true)) from public.outreach_stops x1 where x1.contact_id = a; update public.outreach_stops set lifted_at = lifted_at - interval '1 minute' where contact_id = a;
      update public.crm_contacts set status = case when id = b then 'do_not_contact' else 'active' end where id in (a, b); if side = 'same, it stays' then insert into public.person_links (contact_id, source, source_id, matched_by) values (b, 'lawyer_link', gen_random_uuid(), 'new'); end if;
      if side = 'doubles' then j := public.agent_double_get('person', a, b); if j::text !~ 'Marked do not contact in People, so letters and flyers stay held back, under either name' or j::text ~ 'asked not to be' then st := st || 'shown: ' || j::text || ' '; end if;
        if public.agent_person_double_join(a, b, j->>'seen')->>'state' <> 'joined' then st := st || 'not joined '; end if; else perform pg_temp.rbj_same(b, a); end if;
      e := (select string_agg(r.send, ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six3w' || s) || ' ' || (select count(*) from public.outreach_stops where contact_id = b and lifted_at is null); if e <> ('left_out, left_out ' || case when side = 'same, it stays' then 1 else 0 end) then st := st || side || ': ' || e || ' '; end if;
    end loop; out := out || 'marked and not swept yet, joined to one he had lifted: held under both names from the join itself, and said before it: ' || (st = '') || case when st = '' then '' else ' [' || replace(st, ';', ',') || ']' end || '; ';
    -- 6. a death taken off in People. Not when they are only put away, nor when the one who died was joined into another by "Same person". 13. a loose match. 4. a lawyer too
    insert into public.lawyers (name, source, first_seen, last_seen) values ('Rblex Rbsixlaw', 'nzls', td, td); a := pg_temp.rbj_marked('Rbida Rbsixt', 'deceased'); b := pg_temp.rbj_marked('Rbida Rbsixu', 'deceased'); c1 := pg_temp.rbj_marked('Rbida Rbsixv', 'deceased'); c2 := pg_temp.rbj_marked('Rbida Rbsixvwed', 'active');
    st := pg_temp.rbj_send('six6', '{Rbida Rbsixt,Rbida Rbsixu,Rbida Rbsixv,R Rbsixt,"Rbida Rbsixu, Rbuna Rbsixu and Rblex Rbsixlaw"}'); update public.crm_contacts set status = case when id = a then 'active' else 'archived' end where id in (a, b); perform pg_temp.rbj_same(c1, c2);
    select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six6' and r.walk = 4; ok := public.agent_outreach_row(ra)->'flags' @> '[{"code":"died","maybe":true}]'; select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six6' and r.walk = 1; ok := ok and not public.agent_outreach_row(ra)->'flags' @> '[{"maybe":true}]';
    st := st || ' | ' || (public.agent_outreach_sweep()->>'added'); st := st || (public.agent_outreach_sweep()->>'added') || ' ' || (select string_agg(concat_ws(' ', r.send, nullif(r.why, '')), ', ' order by r.walk) from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six6'); ok := ok and public.agent_outreach_row(ra)->'events' @> '[{"kind":"decided","data":{"do":"lifted","died":true}}]';
    out := out || 'a death taken off in People: its letters go again, and it never reads as a request, one put away, or joined by "Same person", is still to check, and a loose match says so: ' || (ok and st = 'check died, check died, check died, check died, check died | 10 send, check died, check died, send, check died') || case when ok and st = 'check died, check died, check died, check died, check died | 10 send, check died, check died, send, check died' then '' else ' [' || ok || ' ' || st || ']' end || '; ';
    select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six6' and r.walk = 5; j := public.agent_outreach_decide(ra, '{"do":"send"}'); st := (j->>'send') || ' ' || (j->>'why'); j := public.agent_outreach_decide(ra, '{"do":"lawyer_off"}'); st := st || ', ' || (j->>'send') || ' ' || (j->>'names_on_letter');
    out := out || 'one of them has died and a lawyer is a trustee: both can be answered: ' || (st = 'check trustee, send Rbida Rbsixu and Rbuna Rbsixu') || case when st = 'check trustee, send Rbida Rbsixu and Rbuna Rbsixu' then '' else ' [' || st || ']' end || '; ';
    -- 5. never "asked" for somebody only marked
    a := pg_temp.rbj_marked('Rbned Rbsixw', 'do_not_contact'); perform pg_temp.rbj_send('six5', '{Rbned Rbsixw,Rbold Rbsixx}'); select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six5' and r.walk = 1; st := public.agent_outreach_mark(jsonb_build_object('row', ra, 'what', 'delivered', 'client_key', 'rbjsix-tick'))->'done'->0->>'why';
    begin perform public.agent_outreach_decide(ra, '{"do":"send"}'); exception when raise_exception then st := st || '|' || sqlerrm; end; begin perform public.agent_outreach_next(ra, '{"do":"contact"}'); exception when raise_exception then st := st || '|' || sqlerrm; end; select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-six5' and r.walk = 2; begin perform public.agent_outreach_decide(ra, '{"do":"different"}'); exception when raise_exception then st := st || '|' || sqlerrm; end;
    out := out || 'somebody only marked in People is never said to have asked: ' || (st = 'They are marked do not contact in People, so this one is left out|They are marked do not contact in People. Lift that first|They are marked do not contact in People. Lift that first|Nobody named here is holding this one back') || case when st !~ 'asked' then '' else ' [' || st || ']' end || '; ';

    -- two goals, one made from a letter, each way round
    foreach side in array array['keep the letter''s', 'keep the other'] loop if not many and side = 'keep the letter''s' then continue; end if;   -- (both on the stand-in)
      i := i + 1; s := translate(i::text, '0123456789', 'jabcdefghi'); perform pg_temp.rbj_send('goal' || s, array['Rbjo' || s || ' Rbgoal' || s]); select r.id into ra from public.outreach_rows r join public.outreach_batches y on y.id = r.batch_id where y.batch_key = 'rbj-goal' || s;
      perform public.agent_outreach_reply(jsonb_build_object('row', ra, 'how', 'called', 'said', 'offer', 'client_key', 'rbjgoal-' || s)); j := public.agent_outreach_next(ra, '{"do":"lead"}'); g1 := (j->>'lead_id')::uuid; a := (j->>'contact_id')::uuid;
      insert into public.leads (kind, place, property_id, contact_id, came_from) select 'seller', l.place, l.property_id, l.contact_id, 'Rb rang' from public.leads l where l.id = g1 returning id into g2;
      if side = 'keep the other' then keep := g2; go := g1; else keep := g1; go := g2; end if;
      j := public.agent_double_get('goal', keep, go); pl := case when (j->'a'->>'id')::uuid = keep then j->'a' else j->'b' end;
      if j->>'state' is distinct from 'ready' or (pl->'keep'->'moves' @> '["1 letter or flyer"]') is distinct from (side = 'keep the other') or (pl->'lines' @> '["1 letter or flyer"]') is distinct from (side <> 'keep the other') or public.double_strangers('goal', go) <> '' then goals := goals || side || ', shown: ' || j::text || ' '; end if;
      j2 := public.agent_goal_double_join(keep, go, j->>'seen'); j := public.agent_outreach_row(ra);
      if j2->>'state' is distinct from 'joined' or (j->>'lead_id')::uuid is distinct from keep or (j->'lead'->>'id')::uuid is distinct from keep or (j->>'contact_id')::uuid <> a or j->>'outcome' <> 'lead' or public.outreach_lead_now(go) <> keep then goals := goals || side || ', after: ' || j2::text || ' '; end if;
    end loop;
    out := out || 'two goals joined, one made from a letter, each way round: the letter is on the goal kept: ' || (goals = '') || case when goals <> '' then ' [' || replace(goals, ';', ',') || ']' else '' end || '; ';
    -- the catalogue: every key and every bare id column of the outreach tables that could name a person, a home or a goal is on the list
    out := out || 'no column of these tables names a person, a home or a goal without the joins knowing: ' || (not exists (select 1 from (values ('person'), ('home'), ('goal')) v(kd) join pg_attribute at1 on at1.attnum > 0 and not at1.attisdropped join pg_class c1 on c1.oid = at1.attrelid
      where c1.relnamespace = 'public'::regnamespace and c1.relname like 'outreach\_%' and c1.relkind = 'r' and at1.attname <> 'id' and at1.atttypid in ('uuid'::regtype, 'uuid[]'::regtype) and not exists (select 1 from public.double_known(v.kd) n1 where n1.col = c1.relname || '.' || at1.attname)
        and not exists (select 1 from pg_constraint k1 where k1.contype = 'f' and k1.conrelid = c1.oid and at1.attnum = any (k1.conkey) and k1.confrelid is distinct from public.double_table(v.kd)))) || '; ';
  end;
  ms := extract(epoch from clock_timestamp() - t0) * 1000; out := out || 'with all of that, still inside 20 seconds: ' || (many or ms < 15000) || '; ';

  -- ── as each role ──
  set local role authenticated;
  select count(*) into n from public.outreach_rows; out := out || 'Tim, signed in, can read the rows: ' || (n > 20) || '; '; ok := true;
  foreach e in array tabs loop
    begin execute format('update public.%I set id = id where false', e); ok := false; exception when insufficient_privilege then null; end;
    begin execute format('delete from public.%I where false', e); ok := false; exception when insufficient_privilege then null; end;
    begin execute format('insert into public.%I default values', e); ok := false; exception when insufficient_privilege then null; end;
  end loop;
  out := out || 'and even he can''t write to a table directly: ' || ok || '; ';
  begin perform public.outreach_settle('{}'); ok := false; exception when insufficient_privilege then ok := true; end; out := out || 'nor call a helper: ' || ok || '; ';
  perform set_config('request.jwt.claims', stranger, true); n := 0; foreach e in array tabs loop execute format('select count(*) from public.%I', e) into m; n := n + m; end loop; out := out || 'a vendor signed in reads nothing: ' || (n = 0) || '; ';
  reset role; set local role anon; n := 0;
  foreach e in array tabs loop begin execute format('select 1 from public.%I', e); exception when insufficient_privilege then n := n + 1; end; end loop;
  begin perform public.agent_outreach(); exception when insufficient_privilege then n := n + 1; end; out := out || 'nobody signed in reaches nothing: ' || (n = 5) || '; ';
  reset role;

  n := (length(out) - length(replace(out, ': false', ''))) / length(': false');
  if out is null then out := 'A CHECK CAME BACK EMPTY'; n := 1; end if;
  raise exception 'ROLLBACK % %', case when n = 0 then 'all checks passed. ' else n || ' CHECKS FAILED. ' end, out;
end $t$;
