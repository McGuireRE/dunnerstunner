-- 081: Lawyers and Agents tables, part 1 (onboarding/DIRECTORY-PLAN.md; Tim, 10 December 2026: "The lawyers and competing agents
-- spreadsheets should be available site wide as tables that can be accessed for various tasks"). The number is provisional: nothing
-- outside this header and the file's name depends on it. Written and tested on the local stand-in only (tests/directory-rollback.js,
-- tests/directory-race.js); NOT applied.
--
-- Additive. Six new tables and their functions. No existing table, function, trigger, policy or grant is replaced or altered, and no
-- stored row changes. The table public.agents (who may sign in) is not touched: a real estate agent here is a "licensee". Every table
-- starts empty: the real rows are loaded at go-live and never pass through the repository, which is public.
--
--   law_firms, lawyers      the NZ Law Society register's side: a firm once, and each lawyer with the firm they are at.
--   agencies, licensees     the REA register's side: an agency's office once (agency + office is its identity), and each licensee.
--                           agencies.own is worked out from the licensed company: McGuire Real Estate Limited, never a competitor.
--                           Every row: source (nzls, rea, tim), first_seen, last_seen (the day the register was read), and gone_at once
--                           a full refresh of the register they came from no longer finds it (so never someone Tim added himself).
--                           Nothing is ever deleted.
--   directory_corrections   Tim's corrections, kept beside the register's value as sale_corrections (054) does: his value holds through
--                           every refresh, and a cleared one is kept, marked. One open per record and field.
--   directory_runs          one row per finished refresh. A refused one leaves nothing.
--
--   agent_directory_refresh(batch)      files a batch (format mre.directory/1), all of it or none of it
--   agent_directory(list, q, opts)      the one reader for the page
--   agent_directory_correct / _uncorrect
--   directory_lawyers_read(gone), directory_licensees_read(gone)   internal: what every later job (sales contracts, prospecting) reads
--                           through, never the tables. Corrections applied; gone rows only when asked for.
--
-- Locks: one advisory lock (public.directory) for a refresh, a correction and taking one off, held to the end of the transaction. Two
-- refreshes at once: the second waits, then meets the first one's finished run.

-- ═══════════════ how names are compared ═══════════════
-- case, macrons and other accents, punctuation and spacing folded: "Mary-Anne  O'Rbtest" and "mary anne orbtest" are one name. A name with
-- no plain letters at all is compared as it is written.
create function public.directory_fold(t text) returns text language sql immutable set search_path = public as $$
  select coalesce(nullif(btrim(regexp_replace(regexp_replace(replace(lower(regexp_replace(normalize(coalesce(t, ''), NFD), U&'[\0300-\036F]', '', 'g')), '&', ' and '),
    U&'[''`\00B4\2018\2019\02BB\02BC]', '', 'g'), '[^a-z0-9]+', ' ', 'g')), ''), lower(btrim(coalesce(t, ''))))
$$;
-- a licensed company, "Ltd" and "Limited" alike
create function public.directory_company(p_company text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(public.directory_fold(p_company), '\mltd$', 'limited')
$$;
-- the name on the licence of Tim's own agency
create function public.directory_own(p_company text) returns boolean language sql immutable set search_path = public as $$
  select public.directory_company(p_company) = 'mcguire real estate limited'
$$;
-- one name inside the other, a middle name given or left out: every word of the shorter (two at least) is in the longer
create function public.directory_name_fits(a text, b text) returns boolean language sql immutable set search_path = public as $$
  select a = b or (least(cardinality(x), cardinality(y)) >= 2 and (x <@ y or y <@ x))
    from (select string_to_array(a, ' ') x, string_to_array(b, ' ') y) q
$$;
-- a property lawyer: lists Property (not relationship or intellectual property), or is in the Property Law Section, or accredited
create function public.directory_property(p_areas text[], p_section boolean, p_accredited boolean) returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_section, false) or coalesce(p_accredited, false) or exists (select 1 from unnest(p_areas) a(t), public.directory_fold(a.t) k(f)
    where k.f ~ '\mproperty\M' and k.f !~ '\m(relationships?|matrimonial|intellectual)\M')
$$;

-- ═══════════════ the records ═══════════════
create table public.law_firms (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity,          -- the order they were filed in, so two alike are always taken in the same order
  name text not null check (length(name) between 1 and 200),
  name_key text generated always as (public.directory_fold(name)) stored,
  phone text not null default '' check (length(phone) <= 60),
  address text not null default '' check (length(address) <= 300),
  postal_address text not null default '' check (length(postal_address) <= 300),
  source text not null check (source in ('nzls', 'rea', 'tim')),
  first_seen date not null,
  last_seen date not null check (last_seen >= first_seen),
  gone_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()      -- when a value changed (a refresh that only sees it again leaves this alone)
);
create unique index law_firms_name_idx on public.law_firms (name_key);
create table public.lawyers (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity,
  name text not null check (length(name) between 1 and 200),
  name_key text generated always as (public.directory_fold(name)) stored,
  firm_id uuid references public.law_firms(id),
  areas text[] not null default '{}',
  property_section boolean not null default false,
  accredited boolean not null default false,
  phone text not null default '' check (length(phone) <= 60),
  email text not null default '' check (length(email) <= 254),
  address text not null default '' check (length(address) <= 300),
  postal_address text not null default '' check (length(postal_address) <= 300),
  source text not null check (source in ('nzls', 'rea', 'tim')),
  first_seen date not null,
  last_seen date not null check (last_seen >= first_seen),
  gone_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index lawyers_name_idx on public.lawyers (name_key);
create index lawyers_firm_idx on public.lawyers (firm_id);
create table public.agencies (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity,
  agency text not null check (length(agency) between 1 and 200),
  office text not null default '' check (length(office) <= 200),
  company text not null default '' check (length(company) <= 200),
  agency_key text generated always as (public.directory_fold(agency)) stored,
  office_key text generated always as (public.directory_fold(office)) stored,
  own boolean generated always as (public.directory_own(company)) stored,
  source text not null check (source in ('nzls', 'rea', 'tim')),
  first_seen date not null,
  last_seen date not null check (last_seen >= first_seen),
  gone_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index agencies_office_idx on public.agencies (agency_key, office_key);
create table public.licensees (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity,
  name text not null check (length(name) between 1 and 200),
  name_key text generated always as (public.directory_fold(name)) stored,
  agency_id uuid references public.agencies(id),
  licence_number text not null default '' check (length(licence_number) <= 40),
  licence_key text generated always as (replace(public.directory_fold(licence_number), ' ', '')) stored,
  source text not null check (source in ('nzls', 'rea', 'tim')),
  first_seen date not null,
  last_seen date not null check (last_seen >= first_seen),
  gone_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index licensees_name_idx on public.licensees (name_key);
create index licensees_licence_idx on public.licensees (licence_key) where licence_key <> '';
create index licensees_agency_idx on public.licensees (agency_id);

create table public.directory_corrections (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('firm', 'lawyer', 'agency', 'licensee')),
  record_id uuid not null,
  field text not null check (length(field) <= 40),
  value jsonb not null,                              -- Tim's value ("" or []: left blank)
  value_key text generated always as (case when jsonb_typeof(value) = 'string' then public.directory_fold(value #>> '{}') end) stored,
  was jsonb not null,                                -- what the register said when he corrected it
  was_source text not null,
  was_seen date not null,
  set_by text not null check (length(set_by) <= 254),
  set_at timestamptz not null default now(),
  cleared_at timestamptz,
  cleared_by text check (length(cleared_by) <= 254)
);
create unique index directory_corrections_one_idx on public.directory_corrections (kind, record_id, field) where cleared_at is null;
create index directory_corrections_value_idx on public.directory_corrections (kind, field, value_key) where cleared_at is null;

create table public.directory_runs (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity,
  list text not null check (list in ('lawyers', 'agents')),
  source text not null check (source in ('nzls', 'rea', 'tim')),
  gathered_on date not null,
  is_full boolean not null,
  allowed_fewer boolean not null default false,
  run_by text not null check (length(run_by) <= 254),
  run_at timestamptz not null default now(),
  rows integer not null check (rows >= 0),
  added integer not null, changed integer not null, same integer not null, gone integer not null, back integer not null,   -- people
  places jsonb not null default '{}'::jsonb,         -- the same five counts for the firms or the agencies' offices
  skipped jsonb not null default '[]'::jsonb,        -- [{ n, name, why }]: rows not filed
  batch_key text not null default '',                -- the rows filed, in one fixed order, and the record each was filed to, so the very
  batch_ids uuid[] not null default '{}',            --   same batch sent again, in any order, finds the very same people, however alike they are
  notes jsonb not null default '[]'::jsonb           -- [{ n, name, note }]: rows filed with something to say; an office, with no n
);
create index directory_runs_list_idx on public.directory_runs (list, gathered_on desc, run_at desc);

do $$ declare t text; begin
  foreach t in array array['law_firms', 'lawyers', 'agencies', 'licensees', 'directory_corrections', 'directory_runs'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_agent())', t || '_agent_read', t);
    -- everything off first (all: PostgreSQL 17's MAINTAIN too), then the one right meant: read, through the policy above
    execute format('revoke all on public.%I from public, anon, authenticated, service_role', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
  -- the five with a filing order: their number sequences are nobody's either
  foreach t in array array['law_firms', 'lawyers', 'agencies', 'licensees', 'directory_runs'] loop
    execute format('revoke all on sequence %s from public, anon, authenticated, service_role', pg_get_serial_sequence('public.' || t, 'seq'));
  end loop;
end $$;

-- ═══════════════ reading: Tim's corrections over the register's values ═══════════════
-- Tim's value and the register's say the same thing: phones by their digits, emails whatever the case, lists in any order; anything else
-- letter for letter (a macron he added is a difference)
create function public.directory_same(p_field text, a jsonb, b jsonb) returns boolean language sql immutable set search_path = public as $$
  select case when p_field = 'phone' then regexp_replace(coalesce(a #>> '{}', ''), '[^0-9+]', '', 'g') = regexp_replace(coalesce(b #>> '{}', ''), '[^0-9+]', '', 'g')
    when p_field = 'email' then lower(coalesce(a #>> '{}', '')) = lower(coalesce(b #>> '{}', ''))
    when p_field = 'areas' then a @> b and b @> a
    else a = b end
$$;
-- { v: every value as shown, c: { field: { value, register, differs, by, at } } } for one record
create function public.directory_shown(p_kind text, p_id uuid, p_raw jsonb) returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('v', p_raw || coalesce(jsonb_object_agg(c.field, c.value) filter (where c.field is not null), '{}'::jsonb),
    'c', coalesce(jsonb_object_agg(c.field, jsonb_build_object('value', c.value, 'register', p_raw->c.field, 'differs', not public.directory_same(c.field, p_raw->c.field, c.value),
      'by', c.set_by, 'at', c.set_at)) filter (where c.field is not null), '{}'::jsonb))
    from public.directory_corrections c where c.kind = p_kind and c.record_id = p_id and c.cleared_at is null
$$;
create function public.directory_raw(f public.law_firms) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('name', f.name, 'phone', f.phone, 'address', f.address, 'postal_address', f.postal_address) $$;
create function public.directory_raw(l public.lawyers) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('name', l.name, 'areas', to_jsonb(l.areas), 'property_section', l.property_section, 'accredited', l.accredited, 'phone', l.phone, 'email', l.email,
    'address', l.address, 'postal_address', l.postal_address) $$;
create function public.directory_raw(a public.agencies) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('agency', a.agency, 'office', a.office, 'company', a.company) $$;
create function public.directory_raw(p public.licensees) returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('name', p.name, 'licence_number', p.licence_number) $$;

create function public.directory_lawyers_read(p_gone boolean default false) returns table (id uuid, name text, firm_id uuid, firm text, firm_phone text, firm_address text, firm_postal_address text,
  areas text[], property_section boolean, accredited boolean, property boolean, phone text, email text, address text, postal_address text, source text, first_seen date, last_seen date,
  gone_at timestamptz, corrected jsonb, firm_corrected jsonb)
language sql stable security definer set search_path = public as $$
  with fm as materialized (select f.id, s.j->'v' v, s.j->'c' c from public.law_firms f cross join lateral (select public.directory_shown('firm', f.id, public.directory_raw(f)) j) s),
  lw as (select l.*, s.j->'v' v, s.j->'c' c, array(select jsonb_array_elements_text(s.j->'v'->'areas')) ar from public.lawyers l
          cross join lateral (select public.directory_shown('lawyer', l.id, public.directory_raw(l)) j) s where p_gone or l.gone_at is null)
  select lw.id, lw.v->>'name', lw.firm_id, coalesce(fm.v->>'name', ''), coalesce(fm.v->>'phone', ''), coalesce(fm.v->>'address', ''), coalesce(fm.v->>'postal_address', ''),
    lw.ar, (lw.v->>'property_section')::boolean, (lw.v->>'accredited')::boolean, public.directory_property(lw.ar, (lw.v->>'property_section')::boolean, (lw.v->>'accredited')::boolean),
    lw.v->>'phone', lw.v->>'email', lw.v->>'address', lw.v->>'postal_address', lw.source, lw.first_seen, lw.last_seen, lw.gone_at, lw.c, coalesce(fm.c, '{}'::jsonb)
  from lw left join fm on fm.id = lw.firm_id
$$;
-- own: Tim's own agency, by the register's company or by the company as he corrected it, so its people are never taken for competitors
create function public.directory_licensees_read(p_gone boolean default false) returns table (id uuid, name text, agency_id uuid, agency text, office text, company text, own boolean,
  licence_number text, source text, first_seen date, last_seen date, gone_at timestamptz, corrected jsonb, agency_corrected jsonb)
language sql stable security definer set search_path = public as $$
  with ag as materialized (select a.id, a.own, s.j->'v' v, s.j->'c' c from public.agencies a cross join lateral (select public.directory_shown('agency', a.id, public.directory_raw(a)) j) s),
  pe as (select p.*, s.j->'v' v, s.j->'c' c from public.licensees p cross join lateral (select public.directory_shown('licensee', p.id, public.directory_raw(p)) j) s where p_gone or p.gone_at is null)
  select pe.id, pe.v->>'name', pe.agency_id, coalesce(ag.v->>'agency', ''), coalesce(ag.v->>'office', ''), coalesce(ag.v->>'company', ''),
    coalesce(ag.own or public.directory_own(ag.v->>'company'), false), pe.v->>'licence_number', pe.source, pe.first_seen, pe.last_seen, pe.gone_at, pe.c, coalesce(ag.c, '{}'::jsonb)
  from pe left join ag on ag.id = pe.agency_id
$$;

-- the one reader for the page. p_opts: { property_only, include_gone, limit (50, at most 200), offset }
create function public.agent_directory(p_list text, p_q text default '', p_opts jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare o jsonb := case when jsonb_typeof(p_opts) = 'object' then p_opts else '{}'::jsonb end; words text[]; lim integer := 50; off integer := 0; gone boolean; prop boolean; res jsonb; tot integer; lst jsonb; st jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_list, '') not in ('lawyers', 'agents') then raise exception 'Say which list: lawyers or agents'; end if;
  if length(coalesce(p_q, '')) > 200 then raise exception 'That search is too long'; end if;
  words := array_remove(string_to_array(public.directory_fold(p_q), ' '), '');
  if coalesce(o->>'limit', '') ~ '^[0-9]{1,6}$' then lim := greatest(1, least(200, (o->>'limit')::integer)); end if;
  if coalesce(o->>'offset', '') ~ '^[0-9]{1,6}$' then off := (o->>'offset')::integer; end if;
  gone := coalesce(o->'include_gone' = 'true'::jsonb, false); prop := coalesce(o->'property_only' = 'true'::jsonb, false);
  if p_list = 'lawyers' then
    with r as materialized (select x.*, public.directory_fold(x.name) nk, public.directory_fold(x.name) || ' ' || public.directory_fold(x.firm) hay from public.directory_lawyers_read(gone) x),
    hit as (select r.* from r where (not prop or r.property) and (select coalesce(bool_and(position(w in r.hay) > 0), true) from unnest(words) w)),
    n as (select x.firm_id, count(*) c from public.lawyers x where x.gone_at is null group by x.firm_id),
    pg as (select hit.*, coalesce(n.c, 0) firm_people from hit left join n on n.firm_id = hit.firm_id order by hit.nk, hit.id limit lim offset off)
    select (select count(*) from hit), coalesce((select jsonb_agg(to_jsonb(pg) - array['nk', 'hay'] order by pg.nk, pg.id) from pg), '[]'::jsonb) into tot, res;
    select jsonb_build_object('people', (select count(*) from public.lawyers where gone_at is null), 'gone', (select count(*) from public.lawyers where gone_at is not null),
      'places', (select count(distinct firm_id) from public.lawyers where gone_at is null)) into st;
  else
    with r as materialized (select x.*, public.directory_fold(x.name) nk, public.directory_fold(x.name) || ' ' || public.directory_fold(x.agency) || ' ' || public.directory_fold(x.office) hay
        from public.directory_licensees_read(gone) x),
    hit as (select r.* from r where (select coalesce(bool_and(position(w in r.hay) > 0), true) from unnest(words) w)),
    n as (select x.agency_id, count(*) c from public.licensees x where x.gone_at is null group by x.agency_id),
    pg as (select hit.*, coalesce(n.c, 0) agency_people from hit left join n on n.agency_id = hit.agency_id order by hit.nk, hit.id limit lim offset off)
    select (select count(*) from hit), coalesce((select jsonb_agg(to_jsonb(pg) - array['nk', 'hay'] order by pg.nk, pg.id) from pg), '[]'::jsonb) into tot, res;
    select jsonb_build_object('people', (select count(*) from public.licensees where gone_at is null), 'gone', (select count(*) from public.licensees where gone_at is not null),
      'places', (select count(distinct agency_id) from public.licensees where gone_at is null)) into st;
  end if;
  -- the last whole register filed; before there is one, the last run of any kind
  select to_jsonb(d) - array['seq', 'batch_key', 'batch_ids'] into lst from public.directory_runs d where d.list = p_list order by (d.is_full and d.source <> 'tim') desc, d.gathered_on desc, d.seq desc limit 1;
  return jsonb_build_object('list', p_list, 'total', tot, 'limit', lim, 'offset', off, 'stored', st, 'last', lst, 'rows', res);
end $$;

-- ═══════════════ Tim's corrections ═══════════════
-- (internal) one record's register values, where they came from and when they were last seen; null when there is no such record or field
create function public.directory_record(p_kind text, p_id uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare j jsonb;
begin
  case p_kind
    when 'firm' then select jsonb_build_object('raw', public.directory_raw(x), 'source', x.source, 'seen', x.last_seen) into j from public.law_firms x where x.id = p_id;
    when 'lawyer' then select jsonb_build_object('raw', public.directory_raw(x), 'source', x.source, 'seen', x.last_seen) into j from public.lawyers x where x.id = p_id;
    when 'agency' then select jsonb_build_object('raw', public.directory_raw(x), 'source', x.source, 'seen', x.last_seen) into j from public.agencies x where x.id = p_id;
    when 'licensee' then select jsonb_build_object('raw', public.directory_raw(x), 'source', x.source, 'seen', x.last_seen) into j from public.licensees x where x.id = p_id;
    else raise exception 'Say what is being corrected: firm, lawyer, agency or licensee';
  end case;
  if j is null then raise exception 'That record isn''t in the directory'; end if;
  return j;
end $$;
-- (internal) a list of areas tidied: blanks and repeats out, in one order, so the same list always reads the same
create function public.directory_areas(p jsonb) returns text[] language sql immutable set search_path = public as $$
  select coalesce(array_agg(q.t order by q.k, q.t), '{}') from (select distinct on (public.directory_fold(z.t)) z.t, public.directory_fold(z.t) k
    from (select btrim(regexp_replace(e #>> '{}', '\s+', ' ', 'g')) t, o from jsonb_array_elements(case when jsonb_typeof(p) = 'array' then p else '[]'::jsonb end) with ordinality x(e, o)
           where jsonb_typeof(e) = 'string') z where z.t <> '' order by public.directory_fold(z.t), z.o) q
$$;
create function public.directory_email_ok(t text) returns boolean language sql immutable set search_path = public as $$
  select t ~ '^[^\s@<>,;]+@[^\s@<>,;.]+(\.[^\s@<>,;.]+)+$' $$;

create function public.agent_directory_correct(p_kind text, p_id uuid, p_field text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare rec jsonb; reg jsonb; v jsonb; t text; ar text[]; hi integer; cur jsonb; who text := left(coalesce(auth.jwt()->>'email', 'agent'), 254);
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.directory'));
  rec := public.directory_record(p_kind, p_id);
  reg := rec->'raw'->p_field;
  if reg is null then raise exception 'That field can''t be corrected'; end if;
  if p_field in ('property_section', 'accredited') then
    if jsonb_typeof(p_value) is distinct from 'boolean' then raise exception 'That must be yes or no'; end if;
    v := p_value;
  elsif p_field = 'areas' then
    if coalesce(jsonb_typeof(p_value), 'null') not in ('array', 'null') then raise exception 'The areas must be a list'; end if;
    ar := public.directory_areas(p_value);
    if cardinality(ar) > 60 or exists (select 1 from unnest(ar) a where length(a) > 100) then raise exception 'That list of areas is too long'; end if;
    v := to_jsonb(ar);
  else
    if coalesce(jsonb_typeof(p_value), 'null') not in ('string', 'null') then raise exception 'That must be words'; end if;
    t := btrim(regexp_replace(coalesce(p_value #>> '{}', ''), '\s+', ' ', 'g'));
    hi := case p_field when 'phone' then 60 when 'email' then 254 when 'address' then 300 when 'postal_address' then 300 when 'licence_number' then 40 else 200 end;
    if length(t) > hi then raise exception 'That is too long: % letters at most', hi; end if;
    if t = '' and p_field in ('name', 'agency') then raise exception 'A name can''t be left blank'; end if;
    if p_field = 'email' and t <> '' and not public.directory_email_ok(t) then raise exception 'That doesn''t look like an email address'; end if;
    if p_field = 'phone' and t <> '' and t !~ '[0-9]' then raise exception 'That doesn''t look like a phone number'; end if;
    v := to_jsonb(t);
  end if;
  select c.value into cur from public.directory_corrections c where c.kind = p_kind and c.record_id = p_id and c.field = p_field and c.cleared_at is null;
  -- the correction already there, saved again: left as it is. Typing the register's own value takes an open correction off.
  if cur is null or cur <> v then
    update public.directory_corrections set cleared_at = now(), cleared_by = who where kind = p_kind and record_id = p_id and field = p_field and cleared_at is null;
    if v <> reg then
      insert into public.directory_corrections (kind, record_id, field, value, was, was_source, was_seen, set_by)
        values (p_kind, p_id, p_field, v, reg, rec->>'source', (rec->>'seen')::date, who);
    end if;
  end if;
  return public.directory_shown(p_kind, p_id, rec->'raw') || jsonb_build_object('kind', p_kind, 'id', p_id);
end $$;
create function public.agent_directory_uncorrect(p_kind text, p_id uuid, p_field text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare rec jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.directory'));
  rec := public.directory_record(p_kind, p_id);
  update public.directory_corrections set cleared_at = now(), cleared_by = left(coalesce(auth.jwt()->>'email', 'agent'), 254)
   where kind = p_kind and record_id = p_id and field = p_field and cleared_at is null;
  if not found then raise exception 'There is no correction there to take off'; end if;
  return public.directory_shown(p_kind, p_id, rec->'raw') || jsonb_build_object('kind', p_kind, 'id', p_id);
end $$;

-- ═══════════════ the refresh ═══════════════
-- (internal) one row read: { v: its values, tidied, blanks left out; clear: [fields to empty]; notes: [..]; why: why it can't be filed }
create function public.directory_row(p_list text, e jsonb) returns jsonb language plpgsql immutable set search_path = public as $$
declare v jsonb := '{}'::jsonb; notes jsonb := '[]'::jsonb; clr jsonb := '[]'::jsonb; k text; x jsonb; t text; hi integer; ar text[];
  words text[] := case p_list when 'lawyers' then array['name', 'firm', 'phone', 'email', 'address', 'postal_address', 'firm_phone', 'firm_address', 'firm_postal_address']
    else array['name', 'agency', 'office', 'company', 'licence_number'] end;
  flags text[] := case p_list when 'lawyers' then array['property_section', 'accredited'] else '{}'::text[] end;
begin
  if e is null or jsonb_typeof(e) <> 'object' then return jsonb_build_object('why', 'not a row'); end if;
  for k, x in select key, value from jsonb_each(e) loop
    if k = 'clear' then
      if jsonb_typeof(x) <> 'array' then notes := notes || to_jsonb('clear must be a list, so nothing was cleared'::text); continue; end if;
      for t in select coalesce(q #>> '{}', '') from jsonb_array_elements(x) q loop
        if t = any (words || flags || case p_list when 'lawyers' then array['areas'] else '{}'::text[] end) and t not in ('name', 'agency') then clr := clr || to_jsonb(t);
        else notes := notes || to_jsonb('can''t clear ' || left(t, 40)); end if;
      end loop;
    elsif k = any (words) then
      if jsonb_typeof(x) = 'null' then continue; end if;
      if jsonb_typeof(x) <> 'string' then
        if k = 'licence_number' and jsonb_typeof(x) = 'number' then null; else notes := notes || to_jsonb(k || ' wasn''t words, so it was left as it was'); continue; end if;
      end if;
      t := btrim(regexp_replace(x #>> '{}', '\s+', ' ', 'g')); if t = '' then continue; end if;
      hi := case when k in ('phone', 'firm_phone') then 60 when k = 'email' then 254 when k like '%address' then 300 when k = 'licence_number' then 40 else 200 end;
      if length(t) > hi then
        if k = 'name' then return jsonb_build_object('why', 'the name is too long'); end if;
        notes := notes || to_jsonb(k || ' was too long, so it was left as it was'); continue;
      end if;
      if k = 'email' and not public.directory_email_ok(t) then notes := notes || to_jsonb('the email didn''t look like one, so it was left as it was'::text); continue; end if;
      v := v || jsonb_build_object(k, t);
    elsif k = any (flags) then
      if jsonb_typeof(x) = 'boolean' then v := v || jsonb_build_object(k, x); elsif jsonb_typeof(x) <> 'null' then notes := notes || to_jsonb(k || ' must be true or false, so it was left as it was'); end if;
    elsif k = 'areas' and p_list = 'lawyers' then
      if jsonb_typeof(x) = 'null' then continue; end if;
      if jsonb_typeof(x) <> 'array' then notes := notes || to_jsonb('areas must be a list, so they were left as they were'::text); continue; end if;
      ar := public.directory_areas(x); if cardinality(ar) = 0 then continue; end if;
      if cardinality(ar) > 60 or exists (select 1 from unnest(ar) a where length(a) > 100) then notes := notes || to_jsonb('areas were too long, so they were left as they were'::text); continue; end if;
      v := v || jsonb_build_object('areas', ar);
    else notes := notes || to_jsonb('nothing reads "' || left(k, 40) || '"'); end if;
  end loop;
  if not v ? 'name' then return jsonb_build_object('why', 'no name'); end if;
  -- an office with only its licensed company named goes by the company
  if p_list = 'agents' and not v ? 'agency' and v ? 'company' then v := v || jsonb_build_object('agency', v->>'company'); end if;
  -- an office or company with no agency says nothing about where they are
  if p_list = 'agents' and not v ? 'agency' and v ? 'office' then v := v - 'office'; notes := notes || to_jsonb('an office with no agency, so it was left as it was'::text); end if;
  -- a value given is never cleared as well
  select coalesce(jsonb_agg(distinct q), '[]'::jsonb) into clr from jsonb_array_elements(clr) q where not v ? (q #>> '{}');
  return jsonb_build_object('v', v, 'clear', clr, 'notes', notes);
end $$;

-- (internal) a record already says everything a row says (what it gives, and what it clears)
create function public.directory_says(p_raw jsonb, v jsonb, clr jsonb) returns boolean language sql immutable set search_path = public as $$
  select not exists (select 1 from jsonb_each(v) q where p_raw ? q.key and p_raw->q.key is distinct from q.value)
    and not exists (select 1 from jsonb_array_elements_text(clr) q where p_raw ? q and p_raw->q not in ('""'::jsonb, '[]'::jsonb, 'false'::jsonb)) $$;
-- (internal) the refusal of a full batch that finds too few of the people now on the list
create function public.directory_enough(p_what text, p_found integer, p_now integer) returns void language plpgsql immutable set search_path = public as $$
begin
  if p_found * 100 < p_now * 80 then
    raise exception 'That batch finds only % of the % % on the list now, under 80 per cent, so it looks half read. Nothing was changed. Read the whole register again, or send allow_fewer if it really is that short.', p_found, p_now, p_what;
  end if;
end $$;

-- (internal) the row has one email and this record of the same name another, so it may be someone else: always, when the record is off the
-- register (someone else of that name may have come since); for one still current, only when someone else of that name is about too (another
-- record, on the register or off it, or another row). Such a record is never handed over. The email Tim corrected theirs to counts as theirs.
create function public.directory_email_clash(a public.lawyers, p_name text, p_email text, p_names text[]) returns boolean language sql stable set search_path = public as $$
  select case when coalesce(p_email, '') = '' or lower(p_email) = any (q.m) then false
    when a.gone_at is not null then cardinality(q.m) > 0
    when a.email = '' then false
    else (select count(*) from unnest(p_names) n where n = any (q.k)) > 1
      or exists (select 1 from public.lawyers b where b.id <> a.id and b.name_key = any (q.k))
      or exists (select 1 from public.directory_corrections d where d.kind = 'lawyer' and d.field = 'name' and d.cleared_at is null and d.record_id <> a.id and d.value_key = any (q.k)) end
    from (select array[p_name, a.name_key] || array(select d.value_key from public.directory_corrections d where d.kind = 'lawyer' and d.record_id = a.id and d.field = 'name' and d.cleared_at is null) k,
      array_remove(array[lower(a.email)] || array(select lower(d.value #>> '{}') from public.directory_corrections d where d.kind = 'lawyer' and d.record_id = a.id and d.field = 'email' and d.cleared_at is null), '') m) q
$$;

-- (internal) the lawyers in a batch. p_rows: the rows with a name, each once, from directory_row,
-- in agent_directory_refresh's one fixed order. Everything is matched before anything is written, the
-- surest matches first over the whole batch, and a record is taken once.
create function public.directory_refresh_lawyers(p_rows jsonb[], p_on date, p_source text, p_full boolean, p_fewer boolean, p_ids uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n integer := coalesce(cardinality(p_rows), 0); i integer; ps integer; sb integer; ord integer[]; v jsonb; clr jsonb; k text; x uuid; rid uuid[]; fid uuid[]; nk text[]; oc text[]; nt text[]; l public.lawyers; o public.lawyers; f public.law_firms; f2 public.law_firms;
  fk text[]; fids uuid[]; fnew boolean[]; j integer; nc integer; nr integer; c jsonb := '{"added":0,"changed":0,"same":0,"back":0,"gone":0}'; p jsonb := '{"added":0,"changed":0,"same":0,"back":0,"gone":0}'; w text; fv jsonb; fclr text[]; g integer;
begin
  rid := array_fill(null::uuid, array[greatest(n, 1)]); fid := rid; oc := array_fill(null::text, array[greatest(n, 1)]); nt := oc; nk := oc;
  if p_ids is not null then rid := p_ids; end if;   -- the last batch, sent again
  for i in 1..n loop if p_rows[i] ? 'v' then nk[i] := public.directory_fold(p_rows[i]->'v'->>'name'); end if; end loop;
  -- the firms named, each once: by the register's own name first, then by the name Tim corrected one to (the register may have caught up)
  select array_agg(q.k order by q.i) into fk from (select public.directory_fold(r->'v'->>'firm') k, min(o_) i from unnest(p_rows) with ordinality u(r, o_) where r->'v' ? 'firm' group by 1) q;
  fk := coalesce(fk, '{}'); fids := array_fill(null::uuid, array[greatest(cardinality(fk), 1)]);
  for j in 1..cardinality(fk) loop select a.id into x from public.law_firms a where a.name_key = fk[j]; if found then fids[j] := x; end if; end loop;
  for j in 1..cardinality(fk) loop if fids[j] is null then
    select a.id into x from public.directory_corrections d join public.law_firms a on a.id = d.record_id where d.kind = 'firm' and d.field = 'name' and d.cleared_at is null and d.value_key = fk[j]
      and not coalesce(a.id = any (fids), false) order by a.gone_at is not null, a.seq limit 1;
    if found then fids[j] := x; end if; end if; end loop;
  for i in 1..n loop if p_rows[i]->'v' ? 'firm' then fid[i] := fids[array_position(fk, public.directory_fold(p_rows[i]->'v'->>'firm'))]; end if; end loop;

  -- 0: the same email with a name that fits (theirs or the one Tim corrected it to), at any firm, when one record and one row have it: two
  -- people of one name who move or swap firms keep their own. A shared mailbox proves less, so there the name must be the same.
  for i, x in
    with rw as (select z.i::integer i, z.k, lower(p_rows[z.i]->'v'->>'email') e from unnest(nk) with ordinality z(k, i) where z.k is not null and p_rows[z.i]->'v' ? 'email'),
    rc as (select q.id, q.e, b.name_key k, d.value_key ck from (select a.id, lower(a.email) e from public.lawyers a where a.email <> ''
          union select c.record_id, lower(c.value #>> '{}') from public.directory_corrections c where c.kind = 'lawyer' and c.field = 'email' and c.cleared_at is null and c.value <> '""') q
        join public.lawyers b on b.id = q.id left join public.directory_corrections d on d.kind = 'lawyer' and d.record_id = q.id and d.field = 'name' and d.cleared_at is null),
    pr as (select rw.i, rc.id, rw.e, rw.k = rc.k or coalesce(rw.k = rc.ck, false) same, count(*) over (partition by rw.i) a, count(*) over (partition by rc.id) b
        from rw join rc on rc.e = rw.e and (public.directory_name_fits(rc.k, rw.k) or coalesce(public.directory_name_fits(rc.ck, rw.k), false)))
    select pr.i, pr.id from pr where pr.a = 1 and pr.b = 1 and (pr.same or ((select count(*) from rw where rw.e = pr.e) = 1 and (select count(*) from rc where rc.e = pr.e) = 1))
  loop continue when rid[i] is not null or coalesce(x = any (rid), false); rid[i] := x; end loop;
  -- 1 to 3: the same name at the same firm (the email, then the phone, telling two apart); 4: the name Tim corrected theirs to, at that firm
  -- (in each, first the record that already says what the row says, fullest rows first)
  select array_agg(q.i::integer order by q.k desc, q.i) into ord from (select z.i, (select count(*) from jsonb_object_keys(z.r->'v')) + jsonb_array_length(z.r->'clear') k from unnest(p_rows) with ordinality z(r, i) where z.r ? 'v') q;
  for ps in 1..4 loop for sb in 1..2 loop foreach i in array case when sb = 1 then ord else array(select generate_series(1, n)) end loop
    continue when nk[i] is null or rid[i] is not null or (p_rows[i]->'v' ? 'firm' and fid[i] is null);
    v := p_rows[i]->'v'; continue when (ps = 1 and not v ? 'email') or (ps = 2 and not v ? 'phone');
    select a.id into x from public.lawyers a where a.id in (select b.id from public.lawyers b where ps < 4 and b.name_key = nk[i]
        union all select d.record_id from public.directory_corrections d where ps = 4 and d.kind = 'lawyer' and d.field = 'name' and d.cleared_at is null and d.value_key = nk[i])
      and a.firm_id is not distinct from fid[i] and not coalesce(a.id = any (rid), false)
      and (ps <> 1 or public.directory_same('email', to_jsonb(a.email), v->'email')) and (ps <> 2 or public.directory_same('phone', to_jsonb(a.phone), v->'phone'))
      and (sb = 2 or (a.gone_at is null and public.directory_says(public.directory_raw(a), v, p_rows[i]->'clear')))
      and not public.directory_email_clash(a, nk[i], v->>'email', nk)
      order by a.gone_at is not null, a.seq limit 1;
    if found then rid[i] := x; end if;
  end loop; end loop; end loop;
  -- 5 and 6: the same name anywhere (they changed firm), when one is left on each side; more than one: can't tell, so added
  for ps in 5..6 loop for i in 1..n loop
    continue when nk[i] is null or rid[i] is not null;
    select count(*) filter (where a.gone_at is null), count(*), (array_agg(a.id order by a.gone_at is not null, a.seq))[1] into nc, g, x from public.lawyers a
     where a.id in (select b.id from public.lawyers b where ps = 5 and b.name_key = nk[i]
        union all select d.record_id from public.directory_corrections d where ps = 6 and d.kind = 'lawyer' and d.field = 'name' and d.cleared_at is null and d.value_key = nk[i])
       and not coalesce(a.id = any (rid), false);
    continue when g = 0;
    select count(*) into nr from unnest(nk, rid) q(a, b) where q.a = nk[i] and q.b is null;
    if nr = 1 and (nc = 1 or (nc = 0 and g = 1)) then
      select * into l from public.lawyers where id = x;
      -- off the register, and at another firm now: only the email says it is them (the register's, or the one Tim corrected theirs to)
      if public.directory_email_clash(l, nk[i], p_rows[i]->'v'->>'email', nk) or (l.gone_at is not null and p_rows[i]->'v' ? 'firm' and not (p_rows[i]->'v' ? 'email' and (public.directory_same('email', to_jsonb(l.email), p_rows[i]->'v'->'email')
          or exists (select 1 from public.directory_corrections d where d.kind = 'lawyer' and d.record_id = l.id and d.field = 'email' and d.cleared_at is null and public.directory_same('email', d.value, p_rows[i]->'v'->'email'))))) then
        nt[i] := case when l.gone_at is null then 'more than one with this name, and this email is new here, so it couldn''t tell which: added'
          else 'someone with this name was here before at another firm or with another email and is off the register, so it couldn''t tell if it is them: added' end;
      else rid[i] := x; nt[i] := null; end if;
    else nt[i] := 'more than one with this name and not at the same firm, so it couldn''t tell which: added'; end if;
  end loop; end loop;

  -- a whole list speaks only for the people who came from it: Tim's own are not the register's to lose, nor the register's his
  select count(*) into g from public.lawyers a where a.gone_at is null and a.source = p_source;
  if p_full and not p_fewer then select count(*) into nc from public.lawyers a where a.gone_at is null and a.source = p_source and a.id = any (rid); perform public.directory_enough('lawyers', nc, g); end if;

  -- the firms: the first value given for each, in that fixed order
  for j in 1..cardinality(fk) loop
    select jsonb_build_object('name', (array_agg(r->'v'->>'firm' order by o_))[1], 'phone', (array_agg(r->'v'->>'firm_phone' order by o_) filter (where r->'v' ? 'firm_phone'))[1],
        'address', (array_agg(r->'v'->>'firm_address' order by o_) filter (where r->'v' ? 'firm_address'))[1],
        'postal_address', (array_agg(r->'v'->>'firm_postal_address' order by o_) filter (where r->'v' ? 'firm_postal_address'))[1]),
      array_agg(z.c) filter (where z.c is not null) into fv, fclr
      from unnest(p_rows) with ordinality u(r, o_) left join lateral (select y #>> '{}' c from jsonb_array_elements(r->'clear') y) z on true
     where r->'v' ? 'firm' and public.directory_fold(r->'v'->>'firm') = fk[j];
    fclr := coalesce(fclr, '{}');
    if fids[j] is null then
      insert into public.law_firms (name, phone, address, postal_address, source, first_seen, last_seen)
        values (fv->>'name', coalesce(fv->>'phone', ''), coalesce(fv->>'address', ''), coalesce(fv->>'postal_address', ''), p_source, p_on, p_on) returning id into x;
      fids[j] := x; w := 'added';
    else
      select * into f2 from public.law_firms where id = fids[j]; f := f2;
      f.name := fv->>'name'; f.phone := coalesce(fv->>'phone', case when 'firm_phone' = any (fclr) then '' else f.phone end);
      f.address := coalesce(fv->>'address', case when 'firm_address' = any (fclr) then '' else f.address end);
      f.postal_address := coalesce(fv->>'postal_address', case when 'firm_postal_address' = any (fclr) then '' else f.postal_address end);
      w := case when f2.gone_at is not null then 'back' when (f.name, f.phone, f.address, f.postal_address) is distinct from (f2.name, f2.phone, f2.address, f2.postal_address) then 'changed' else 'same' end;
      if w <> 'same' then update public.law_firms set name = f.name, phone = f.phone, address = f.address, postal_address = f.postal_address, source = case when p_source = 'tim' and gone_at is not null then 'tim' else source end, gone_at = null, updated_at = now() where id = f.id; end if;
    end if;
    p := jsonb_set(p, array[w], to_jsonb((p->>w)::integer + 1));
  end loop;
  for i in 1..n loop if p_rows[i]->'v' ? 'firm' then fid[i] := fids[array_position(fk, public.directory_fold(p_rows[i]->'v'->>'firm'))]; end if; end loop;

  -- the lawyers: a blank leaves what the register gave before, unless the row says to clear it
  for i in 1..n loop
    continue when nk[i] is null;
    v := p_rows[i]->'v'; clr := p_rows[i]->'clear';
    if rid[i] is null then
      insert into public.lawyers (name, firm_id, areas, property_section, accredited, phone, email, address, postal_address, source, first_seen, last_seen)
        values (v->>'name', fid[i], array(select jsonb_array_elements_text(coalesce(v->'areas', '[]'::jsonb))), coalesce((v->>'property_section')::boolean, false), coalesce((v->>'accredited')::boolean, false),
          coalesce(v->>'phone', ''), coalesce(v->>'email', ''), coalesce(v->>'address', ''), coalesce(v->>'postal_address', ''), p_source, p_on, p_on) returning id into x;
      rid[i] := x; w := 'added';
    else
      select * into o from public.lawyers where id = rid[i]; l := o;
      l.name := v->>'name'; l.firm_id := case when v ? 'firm' then fid[i] when clr ? 'firm' then null else l.firm_id end;
      l.areas := case when v ? 'areas' then array(select jsonb_array_elements_text(v->'areas')) when clr ? 'areas' then '{}' else l.areas end;
      l.property_section := coalesce((v->>'property_section')::boolean, case when clr ? 'property_section' then false else l.property_section end);
      l.accredited := coalesce((v->>'accredited')::boolean, case when clr ? 'accredited' then false else l.accredited end);
      l.phone := coalesce(v->>'phone', case when clr ? 'phone' then '' else l.phone end); l.email := coalesce(v->>'email', case when clr ? 'email' then '' else l.email end);
      l.address := coalesce(v->>'address', case when clr ? 'address' then '' else l.address end);
      l.postal_address := coalesce(v->>'postal_address', case when clr ? 'postal_address' then '' else l.postal_address end);
      w := case when o.gone_at is not null then 'back' when (public.directory_raw(l), l.firm_id) is distinct from (public.directory_raw(o), o.firm_id) then 'changed' else 'same' end;
      if w <> 'same' then
        update public.lawyers set name = l.name, firm_id = l.firm_id, areas = l.areas, property_section = l.property_section, accredited = l.accredited, phone = l.phone, email = l.email,
          address = l.address, postal_address = l.postal_address, source = case when p_source = 'tim' and gone_at is not null then 'tim' else source end, gone_at = null, updated_at = now() where id = l.id;
      end if;
    end if;
    oc[i] := w; c := jsonb_set(c, array[w], to_jsonb((c->>w)::integer + 1));
  end loop;
  update public.lawyers set last_seen = p_on where id = any (rid) and last_seen < p_on;
  -- someone Tim added whom the register lists is the register's from now on, whatever else changed or didn't; so is their firm
  if p_source <> 'tim' then
    update public.lawyers set source = p_source where id = any (rid) and source <> p_source;
    update public.law_firms set source = p_source where source <> p_source and id in (select a.firm_id from public.lawyers a where a.id = any (rid));
  end if;
  update public.law_firms set last_seen = p_on where last_seen < p_on and (id = any (fids) or id in (select a.firm_id from public.lawyers a where a.id = any (rid)));
  -- someone came back with no firm given: the firm kept for them is current again
  update public.law_firms set gone_at = null, updated_at = now() where gone_at is not null and id in (select a.firm_id from public.lawyers a where a.id = any (rid));
  get diagnostics g = row_count; p := jsonb_set(p, '{back}', to_jsonb((p->>'back')::integer + g));
  if p_full then
    update public.lawyers set gone_at = now(), updated_at = now() where gone_at is null and source = p_source and not coalesce(id = any (rid), false);
    get diagnostics g = row_count; c := jsonb_set(c, '{gone}', to_jsonb(g));
    update public.law_firms set gone_at = now(), updated_at = now() where gone_at is null and not exists (select 1 from public.lawyers a where a.firm_id = law_firms.id and a.gone_at is null);
    get diagnostics g = row_count; p := jsonb_set(p, '{gone}', to_jsonb(g));
  end if;
  return jsonb_build_object('people', c, 'places', p, 'ids', to_jsonb(rid), 'outcomes', to_jsonb(oc), 'notes', to_jsonb(nt));
end $$;

-- (internal) an office is that agency's: by the register's name for it, or by the one Tim corrected it to
create function public.directory_at_agency(p_office uuid, p_key text) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.agencies a where a.id = p_office and a.agency_key = p_key)
    or exists (select 1 from public.directory_corrections d where d.kind = 'agency' and d.record_id = p_office and d.field = 'agency' and d.cleared_at is null and d.value_key = p_key)
$$;

-- (internal) the office that shows as that agency and office, by Tim's correction of either: a current one first
create function public.directory_office_shown(p_agency text, p_office text, p_taken uuid[]) returns uuid language sql stable set search_path = public as $$
  select b.id from public.agencies b left join public.directory_corrections d1 on d1.kind = 'agency' and d1.record_id = b.id and d1.field = 'agency' and d1.cleared_at is null
      left join public.directory_corrections d2 on d2.kind = 'agency' and d2.record_id = b.id and d2.field = 'office' and d2.cleared_at is null
   where coalesce(d1.value_key, d2.value_key) is not null and coalesce(d1.value_key, b.agency_key) = p_agency and coalesce(d2.value_key, b.office_key) = p_office
     and not coalesce(b.id = any (p_taken), false) order by b.gone_at is not null, b.seq limit 1
$$;

-- (internal) the licensees in a batch, the same way. A row that names its agency and its office (or clears the office) names that office. A row
-- with an agency and no office ("loose") names none: it is put somewhere once the people are matched, and never gives an office its name. So
-- no two offices can ever be given one name: an office takes only the name its own rows were looked up by, which no other office had.
create function public.directory_refresh_licensees(p_rows jsonb[], p_on date, p_source text, p_full boolean, p_fewer boolean, p_ids uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n integer := coalesce(cardinality(p_rows), 0); i integer; ps integer; sb integer; ord integer[]; v jsonb; clr jsonb; x uuid; rid uuid[]; aid uuid[]; nk text[]; lk text[]; pk text[]; loose boolean[]; ok_ text[]; oc text[]; nt text[]; l public.licensees; o public.licensees;
  a2 public.agencies; ak text[]; ids uuid[]; aw text[]; j integer; cos jsonb; pn jsonb := '[]'; g integer; nr integer; c jsonb := '{"added":0,"changed":0,"same":0,"back":0,"gone":0}'; p jsonb := '{"added":0,"changed":0,"same":0,"back":0,"gone":0}'; w text; ag text; off text; co text;
begin
  rid := array_fill(null::uuid, array[greatest(n, 1)]); aid := rid; oc := array_fill(null::text, array[greatest(n, 1)]); nt := oc; nk := oc; lk := oc; pk := oc; ok_ := oc; loose := array_fill(false, array[greatest(n, 1)]);
  if p_ids is not null then rid := p_ids; end if;   -- the last batch, sent again
  for i in 1..n loop
    v := p_rows[i]->'v'; nk[i] := public.directory_fold(v->>'name'); lk[i] := replace(public.directory_fold(v->>'licence_number'), ' ', '');
    if v ? 'agency' then
      pk[i] := public.directory_fold(v->>'agency'); loose[i] := not v ? 'office' and not p_rows[i]->'clear' ? 'office';
      if not loose[i] then ok_[i] := jsonb_build_array(pk[i], public.directory_fold(v->>'office'))::text; end if;
    end if;
  end loop;
  -- the offices named, each once: by the register's own name, else the one Tim corrected to that (the register may have caught up)
  select array_agg(q.k order by q.i) into ak from (select z.k, min(z.i) i from unnest(ok_) with ordinality z(k, i) where z.k is not null group by z.k) q;
  ak := coalesce(ak, '{}'); ids := array(select null::uuid from unnest(ak));
  for j in 1..cardinality(ak) loop select b.id into x from public.agencies b where b.agency_key = ak[j]::jsonb->>0 and b.office_key = ak[j]::jsonb->>1; if found then ids[j] := x; end if; end loop;
  for j in 1..cardinality(ak) loop if ids[j] is null then
    x := public.directory_office_shown(ak[j]::jsonb->>0, ak[j]::jsonb->>1, ids); if x is not null then ids[j] := x; end if; end if; end loop;
  for i in 1..n loop if ok_[i] is not null then aid[i] := ids[array_position(ak, ok_[i])]; end if; end loop;

  -- 1 and 2: the licence number, when the name fits too (the same, then a middle name more or less, or the name Tim corrected theirs to);
  -- 3 and 4: the name, or Tim's corrected name, at the same agency's office
  -- (in each, first the record that already says what the row says, as for lawyers)
  select array_agg(q.i::integer order by q.k desc, q.i) into ord from (select z.i, (select count(*) from jsonb_object_keys(z.r->'v')) + jsonb_array_length(z.r->'clear') k from unnest(p_rows) with ordinality z(r, i) where z.r ? 'v') q;
  for ps in 1..4 loop for sb in 1..2 loop foreach i in array case when sb = 1 then ord else array(select generate_series(1, n)) end loop
    continue when nk[i] is null or rid[i] is not null; v := p_rows[i]->'v'; clr := p_rows[i]->'clear';
    if ps <= 2 then
      continue when lk[i] = '';
      select b.id into x from public.licensees b left join public.directory_corrections d on d.kind = 'licensee' and d.record_id = b.id and d.field = 'name' and d.cleared_at is null
        left join public.agencies s on s.id = b.agency_id
       where b.id in (select e.id from public.licensees e where e.licence_key = lk[i] and e.licence_key <> ''
           union all select q.record_id from public.directory_corrections q where q.kind = 'licensee' and q.field = 'licence_number' and q.cleared_at is null and replace(q.value_key, ' ', '') = lk[i])
         and not coalesce(b.id = any (rid), false) and (b.name_key = nk[i] or (ps = 2 and (public.directory_name_fits(b.name_key, nk[i]) or coalesce(public.directory_name_fits(d.value_key, nk[i]), false))))
         and (sb = 2 or (b.gone_at is null and public.directory_says(public.directory_raw(b), v, clr) and (not v ? 'agency' or b.agency_id = aid[i]
           or (loose[i] and public.directory_at_agency(b.agency_id, pk[i])))))
       order by coalesce(sb = 1 and s.company = v->>'company', false) desc, b.name_key = nk[i] desc, b.gone_at is not null, b.seq limit 1;
    else
      select b.id into x from public.licensees b left join public.agencies s on s.id = b.agency_id
       where b.id in (select e.id from public.licensees e where ps = 3 and e.name_key = nk[i]
           union all select q.record_id from public.directory_corrections q where ps = 4 and q.kind = 'licensee' and q.field = 'name' and q.cleared_at is null and q.value_key = nk[i])
         and not coalesce(b.id = any (rid), false)
         and case when not v ? 'agency' then b.agency_id is null when v ? 'office' then b.agency_id = aid[i] else public.directory_at_agency(b.agency_id, pk[i]) end
         and (sb = 2 or (b.gone_at is null and public.directory_says(public.directory_raw(b), v, clr) and (not v ? 'agency' or b.agency_id = aid[i]
           or (loose[i] and public.directory_at_agency(b.agency_id, pk[i])))))
       order by coalesce(sb = 1 and s.company = v->>'company', false) desc, lk[i] <> '' and b.licence_key <> '' and b.licence_key <> lk[i], b.gone_at is not null, b.seq limit 1;
    end if;
    if found then rid[i] := x; end if;
  end loop; end loop; end loop;
  -- 5 and 6: one current person left with that name, and one row; never one whose licence number is another
  for ps in 5..6 loop for i in 1..n loop
    continue when nk[i] is null or rid[i] is not null;
    select count(*), (array_agg(b.id order by b.seq))[1] into g, x from public.licensees b
     where b.id in (select e.id from public.licensees e where ps = 5 and e.name_key = nk[i]
         union all select q.record_id from public.directory_corrections q where ps = 6 and q.kind = 'licensee' and q.field = 'name' and q.cleared_at is null and q.value_key = nk[i])
       and b.gone_at is null and not coalesce(b.id = any (rid), false);
    continue when g = 0;
    select count(*) into nr from unnest(nk, rid) q(k, r) where q.k = nk[i] and q.r is null;
    if g = 1 and nr = 1 then
      select * into l from public.licensees where id = x;
      if lk[i] <> '' and l.licence_key <> '' and l.licence_key <> lk[i] then nt[i] := 'the same name is here with another agency and another licence number, so it was taken as someone else: added';
      else rid[i] := x; nt[i] := null; end if;
    else nt[i] := 'more than one with this name and not at the same agency, so it couldn''t tell which: added'; end if;
  end loop; end loop;
  for i in 1..n loop
    if rid[i] is not null and lk[i] <> '' and exists (select 1 from public.licensees b where b.id = rid[i] and b.licence_key not in ('', lk[i])) and not exists (select 1 from public.directory_corrections d
         where d.kind = 'licensee' and d.record_id = rid[i] and d.field = 'licence_number' and d.cleared_at is null and replace(d.value_key, ' ', '') = lk[i]) then
      nt[i] := 'the same name at the same office, now with another licence number: taken as the same person'; end if;
    if nk[i] is not null and rid[i] is null and nt[i] is null then
      if lk[i] <> '' and exists (select 1 from public.licensees b where b.licence_key = lk[i]) then nt[i] := 'that licence number is here under another name: added';
      elsif exists (select 1 from public.licensees b where b.name_key = nk[i] and b.gone_at is not null and not coalesce(b.id = any (rid), false)) then
        nt[i] := 'someone with this name was here before at another agency and is off the register, so it couldn''t tell if it is them: added'; end if;
    end if;
  end loop;

  select count(*) into g from public.licensees b where b.gone_at is null and b.source = p_source;   -- as for lawyers
  if p_full and not p_fewer then select count(*) into nr from public.licensees b where b.gone_at is null and b.source = p_source and b.id = any (rid); perform public.directory_enough('agents', nr, g); end if;

  -- a loose row leaves someone where they are when that office is that agency's, as the names stood before this batch; the last batch sent
  -- again leaves them there whatever it has been named since
  for i in 1..n loop if loose[i] and rid[i] is not null then
    select b.agency_id into x from public.licensees b where b.id = rid[i];
    if x is not null and (p_ids[i] is not null or public.directory_at_agency(x, pk[i])) then aid[i] := x; end if;
  end if; end loop;
  -- the offices named are made, or take the name as the register now writes it: from their own rows only
  aw := array(select 'same'::text from unnest(ak));
  for j in 1..cardinality(ak) loop
    select (array_agg(u.r->'v'->>'agency' order by u.o_))[1], coalesce((array_agg(u.r->'v'->>'office' order by u.o_))[1], '') into ag, off from unnest(p_rows, ok_) with ordinality u(r, k, o_) where u.k = ak[j];
    if ids[j] is null then
      insert into public.agencies (agency, office, source, first_seen, last_seen) values (ag, off, p_source, p_on, p_on) returning id into x; ids[j] := x; aw[j] := 'added';
    else
      update public.agencies set agency = ag, office = off where id = ids[j] and (agency, office) is distinct from (ag, off); if found then aw[j] := 'changed'; end if;
    end if;
  end loop;
  -- any other loose row, by the names as they now are: that agency's office with no name, else its one current office, else a new one with no name
  for i in 1..n loop
    if ok_[i] is not null then aid[i] := ids[array_position(ak, ok_[i])]; end if;
    continue when not loose[i];
    if aid[i] is null then
      select b.id into x from public.agencies b where b.agency_key = pk[i] and b.office_key = '';
      if not found then x := public.directory_office_shown(pk[i], '', null); end if;
      if x is null then select case when count(*) = 1 then (array_agg(b.id))[1] end into x from public.agencies b where (b.gone_at is null or b.id = any (ids)) and public.directory_at_agency(b.id, pk[i]); end if;
      if x is null then insert into public.agencies (agency, source, first_seen, last_seen) values (p_rows[i]->'v'->>'agency', p_source, p_on, p_on) returning id into x; ids := ids || x; aw := aw || 'added'::text; end if;
      aid[i] := x;
    end if;
    if array_position(ids, aid[i]) is null then ids := ids || aid[i]; aw := aw || 'same'::text; end if;
  end loop;
  -- each office's company is the one most of the rows for it name, loose ones too (then the first by name); two companies for one are said on the run
  for j in 1..cardinality(ids) loop
    select jsonb_agg(t.c order by t.m desc, t.g collate "C") into cos from (select distinct on (q.g) q.g, q.c, q.m from (select z.g, z.c, count(*) k, sum(count(*)) over (partition by z.g) m
        from (select u.r->'v'->>'company' c, public.directory_company(u.r->'v'->>'company') g from unnest(p_rows, aid) u(r, k) where u.k = ids[j] and u.r->'v' ? 'company') z group by z.g, z.c) q
      order by q.g, q.k desc, q.c collate "C") t;
    select * into a2 from public.agencies where id = ids[j]; w := aw[j];
    co := coalesce(cos->>0, case when exists (select 1 from unnest(p_rows, aid) u(r, k) where u.k = ids[j] and u.r->'clear' ? 'company') then '' else a2.company end);
    if a2.gone_at is not null then w := 'back'; elsif w = 'same' and co <> a2.company then w := 'changed'; end if;
    if w <> 'same' then update public.agencies set company = co, source = case when p_source = 'tim' and gone_at is not null then 'tim' else source end, gone_at = null, updated_at = now() where id = a2.id; end if;
    p := jsonb_set(p, array[w], to_jsonb((p->>w)::integer + 1));
    if jsonb_array_length(cos) > 1 then
      pn := pn || jsonb_build_object('n', null, 'name', concat_ws(', ', a2.agency, nullif(a2.office, '')), 'note', 'the rows for this office name ' || jsonb_array_length(cos) || ' licensed companies ('
        || (select string_agg(q.c, '; ' order by q.o) from jsonb_array_elements_text(cos) with ordinality q(c, o)) || '): "' || (cos->>0) || '" was used');
    end if;
  end loop;

  for i in 1..n loop
    continue when nk[i] is null;
    v := p_rows[i]->'v'; clr := p_rows[i]->'clear';
    if rid[i] is null then
      insert into public.licensees (name, agency_id, licence_number, source, first_seen, last_seen) values (v->>'name', aid[i], coalesce(v->>'licence_number', ''), p_source, p_on, p_on) returning id into x;
      rid[i] := x; w := 'added';
    else
      select * into o from public.licensees where id = rid[i]; l := o;
      l.name := v->>'name'; l.agency_id := case when v ? 'agency' then aid[i] else l.agency_id end;
      l.licence_number := coalesce(v->>'licence_number', case when clr ? 'licence_number' then '' else l.licence_number end);
      w := case when o.gone_at is not null then 'back' when (l.name, l.agency_id, l.licence_number) is distinct from (o.name, o.agency_id, o.licence_number) then 'changed' else 'same' end;
      if w <> 'same' then update public.licensees set name = l.name, agency_id = l.agency_id, licence_number = l.licence_number, source = case when p_source = 'tim' and gone_at is not null then 'tim' else source end, gone_at = null, updated_at = now() where id = l.id; end if;
    end if;
    oc[i] := w; c := jsonb_set(c, array[w], to_jsonb((c->>w)::integer + 1));
  end loop;
  update public.licensees set last_seen = p_on where id = any (rid) and last_seen < p_on;
  if p_source <> 'tim' then   -- as for lawyers
    update public.licensees set source = p_source where id = any (rid) and source <> p_source;
    update public.agencies set source = p_source where source <> p_source and id in (select b.agency_id from public.licensees b where b.id = any (rid));
  end if;
  -- an office with someone at it is current: seen today, and back if it had gone
  update public.agencies set last_seen = p_on where last_seen < p_on and id in (select b.agency_id from public.licensees b where b.id = any (rid));
  update public.agencies set gone_at = null, updated_at = now() where gone_at is not null and id in (select b.agency_id from public.licensees b where b.id = any (rid));
  get diagnostics g = row_count; p := jsonb_set(p, '{back}', to_jsonb((p->>'back')::integer + g));
  if p_full then
    update public.licensees set gone_at = now(), updated_at = now() where gone_at is null and source = p_source and not coalesce(id = any (rid), false);
    get diagnostics g = row_count; c := jsonb_set(c, '{gone}', to_jsonb(g));
    update public.agencies set gone_at = now(), updated_at = now() where gone_at is null and not exists (select 1 from public.licensees b where b.agency_id = agencies.id and b.gone_at is null);
    get diagnostics g = row_count; p := jsonb_set(p, '{gone}', to_jsonb(g));
  end if;
  return jsonb_build_object('people', c, 'places', p, 'ids', to_jsonb(rid), 'outcomes', to_jsonb(oc), 'notes', to_jsonb(nt), 'place_notes', pn);
end $$;

create function public.agent_directory_refresh(p_batch jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare lst text; src text; d date; td date := (now() at time zone 'Pacific/Auckland')::date; n integer; rows_ jsonb[]; e jsonb; r jsonb; i integer := 0; res jsonb; run public.directory_runs; last_on date;
  full_ boolean; fewer boolean; skipped jsonb := '[]'::jsonb; notes jsonb := '[]'::jsonb; outs jsonb; bkey text; ids uuid[]; ord integer[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_batch is null or jsonb_typeof(p_batch) <> 'object' or p_batch->>'format' is distinct from 'mre.directory/1' then raise exception 'That isn''t a directory batch (format mre.directory/1)'; end if;
  lst := coalesce(p_batch->>'list', ''); src := coalesce(p_batch->>'source', '');
  if lst not in ('lawyers', 'agents') then raise exception 'Say which list: lawyers or agents'; end if;
  if not ((lst = 'lawyers' and src in ('nzls', 'tim')) or (lst = 'agents' and src in ('rea', 'tim'))) then raise exception 'Say where the % came from: % or tim', lst, case lst when 'lawyers' then 'nzls' else 'rea' end; end if;
  if jsonb_typeof(p_batch->'full') is distinct from 'boolean' then raise exception 'Say whether the batch is the whole register (full: true or false)'; end if;
  full_ := (p_batch->>'full')::boolean;
  if coalesce(jsonb_typeof(p_batch->'allow_fewer'), 'null') not in ('boolean', 'null') then raise exception 'allow_fewer must be true or false'; end if;
  fewer := coalesce((p_batch->>'allow_fewer')::boolean, false);
  if coalesce(p_batch->>'gathered_on', '') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'Say the day the register was read (gathered_on, YYYY-MM-DD)'; end if;
  begin d := (p_batch->>'gathered_on')::date; exception when others then raise exception 'That isn''t a date: %', p_batch->>'gathered_on'; end;
  if d > td then raise exception 'The register can''t have been read in the future (%)', d; end if;
  if jsonb_typeof(p_batch->'rows') is distinct from 'array' then raise exception 'The batch has no list of rows'; end if;
  n := jsonb_array_length(p_batch->'rows');
  if n = 0 then raise exception 'The batch has no rows, so nothing was changed'; end if;
  if n > 2000 then raise exception 'At most 2,000 rows in one batch'; end if;

  perform pg_advisory_xact_lock(hashtext('public.directory'));
  select max(x.gathered_on) into last_on from public.directory_runs x where x.list = lst;
  if d < last_on then raise exception 'That batch was read on %, before the last one filed (%). Nothing was changed.', d, last_on; end if;

  for e in select q.x from jsonb_array_elements(p_batch->'rows') with ordinality q(x, o) order by q.o loop
    i := i + 1; r := public.directory_row(lst, e);
    if r ? 'why' then skipped := skipped || jsonb_build_object('n', i, 'name', left(coalesce(case when jsonb_typeof(e) = 'object' then e->>'name' end, ''), 200), 'why', r->>'why'); end if;
    rows_[i] := r;
  end loop;
  -- the very same row twice (a page read twice) is one row
  for i in select q.i from (select z.i, row_number() over (partition by z.r->'v', z.r->'clear' order by z.i) k from unnest(rows_) with ordinality z(r, i) where z.r ? 'v') q where q.k > 1 order by q.i loop
    skipped := skipped || jsonb_build_object('n', i, 'name', rows_[i]->'v'->>'name', 'why', 'the same row is in the batch already'); rows_[i] := jsonb_build_object('why', 'repeat');
  end loop;
  -- the rows are taken in one fixed order, whatever order they came in, so their order never matters; ord says which row each was
  select array_agg(z.i::integer order by (z.r->'v')::text collate "C", (z.r->'clear')::text collate "C"), md5(string_agg((z.r->'v')::text || (z.r->'clear')::text, ',' order by (z.r->'v')::text collate "C", (z.r->'clear')::text collate "C"))
    into ord, bkey from unnest(rows_) with ordinality z(r, i) where z.r ? 'v';
  if ord is null then raise exception 'None of the rows has a name, so nothing was changed'; end if;
  -- the last batch sent again: each row goes to the record it was filed to, where that is still there
  select case when x.batch_key = bkey then array(select case when lst = 'lawyers' then (select a.id from public.lawyers a where a.id = q.y) else (select a.id from public.licensees a where a.id = q.y) end from unnest(x.batch_ids) with ordinality q(y, o) order by q.o) end
    into ids from public.directory_runs x where x.list = lst order by x.seq desc limit 1;

  -- the refusals are in words already; anything else the database says is put in words too, and nothing is kept
  begin
    if lst = 'lawyers' then res := public.directory_refresh_lawyers(array(select rows_[q.i] from unnest(ord) with ordinality q(i, o) order by q.o), d, src, full_, fewer, ids); else res := public.directory_refresh_licensees(array(select rows_[q.i] from unnest(ord) with ordinality q(i, o) order by q.o), d, src, full_, fewer, ids); end if;
  exception when raise_exception then raise;
    when others then raise exception 'That batch couldn''t be filed (the database said %). Nothing was changed. Send nothing more, and tell Claude.', sqlstate;
  end;

  select coalesce(jsonb_agg(jsonb_build_object('n', q.i, 'name', q.nm, 'note', q.t) order by q.i, q.o), '[]'::jsonb) into notes from (
    select z.i, z.r->'v'->>'name' nm, y.t, y.o from unnest(rows_) with ordinality z(r, i) cross join lateral jsonb_array_elements_text(z.r->'notes') with ordinality y(t, o) where z.r ? 'v'
    union all select ord[z.i], rows_[ord[z.i]]->'v'->>'name', z.t, 1000 from jsonb_array_elements_text(res->'notes') with ordinality z(t, i) where z.t is not null) q;
  notes := notes || coalesce(res->'place_notes', '[]'::jsonb);   -- about an office, not a row, so with no n
  select jsonb_agg(case when rows_[z.i] ? 'v' then jsonb_build_object('n', z.i, 'id', res->'ids'->(z.k - 1), 'outcome', res->'outcomes'->(z.k - 1)) else jsonb_build_object('n', z.i, 'outcome', 'skipped') end order by z.i)
    into outs from (select g i, array_position(ord, g) k from generate_series(1, n) g) z;
  insert into public.directory_runs (list, source, gathered_on, is_full, allowed_fewer, run_by, rows, added, changed, same, gone, back, places, batch_key, batch_ids, skipped, notes)
    values (lst, src, d, full_, fewer, left(coalesce(auth.jwt()->>'email', 'agent'), 254), n, (res->'people'->>'added')::integer, (res->'people'->>'changed')::integer, (res->'people'->>'same')::integer,
      (res->'people'->>'gone')::integer, (res->'people'->>'back')::integer, res->'places', bkey, array(select (q.x #>> '{}')::uuid from jsonb_array_elements(res->'ids') with ordinality q(x, o) order by q.o), skipped, notes) returning * into run;
  return to_jsonb(run) - array['seq', 'batch_key', 'batch_ids'] || jsonb_build_object('outcomes', outs);
end $$;

-- ═══════════════ privileges ═══════════════
revoke all on function public.directory_fold(text), public.directory_company(text), public.directory_own(text), public.directory_name_fits(text, text), public.directory_property(text[], boolean, boolean), public.directory_same(text, jsonb, jsonb),
  public.directory_shown(text, uuid, jsonb), public.directory_raw(public.law_firms), public.directory_raw(public.lawyers), public.directory_raw(public.agencies), public.directory_raw(public.licensees),
  public.directory_lawyers_read(boolean), public.directory_licensees_read(boolean), public.directory_record(text, uuid), public.directory_areas(jsonb), public.directory_email_ok(text), public.directory_row(text, jsonb),
  public.directory_says(jsonb, jsonb, jsonb), public.directory_enough(text, integer, integer), public.directory_email_clash(public.lawyers, text, text, text[]),
  public.directory_at_agency(uuid, text), public.directory_office_shown(text, text, uuid[]),
  public.directory_refresh_lawyers(jsonb[], date, text, boolean, boolean, uuid[]), public.directory_refresh_licensees(jsonb[], date, text, boolean, boolean, uuid[])
  from public, anon, authenticated, service_role;
revoke all on function public.agent_directory(text, text, jsonb), public.agent_directory_correct(text, uuid, text, jsonb), public.agent_directory_uncorrect(text, uuid, text), public.agent_directory_refresh(jsonb) from public, anon;
grant execute on function public.agent_directory(text, text, jsonb), public.agent_directory_correct(text, uuid, text, jsonb), public.agent_directory_uncorrect(text, uuid, text), public.agent_directory_refresh(jsonb) to authenticated;
