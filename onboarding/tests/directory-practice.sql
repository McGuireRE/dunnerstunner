-- Rollback test for the directory migration (lawyers and agents; tests/directory-rollback.js puts the migration inside the block). One
-- statement applies it, runs the checks and then raises, which undoes it all: nothing is kept. Each check ends "true"; "false" means
-- something was wrong; the first line counts them. Everything in it is invented (people, firms and agencies named Rb..., emails at
-- example.com, phones 03 999 9xxx, licence numbers 999xxxxx). It reads the agents table (who may sign in) for one email and writes to
-- no table that was there before. It prints true or false only. On live it waits at most 3 seconds for any lock, then stops with
-- everything as it was.
do $t$
declare out text := ''; j jsonb; j2 jsonb; b jsonb; ok boolean; snap text; snap2 text; r record; n integer; t0 timestamptz; ms integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; d1 date; d2 date; d3 date; d4 date;
  la uuid; lb uuid; lc uuid; ld uuid; fa uuid; fb uuid; pa uuid; pb uuid; ag uuid; x uuid; rows_ jsonb; e text;
  tabs text[] := array['law_firms', 'lawyers', 'agencies', 'licensees', 'directory_corrections', 'directory_runs'];
  tims text[] := array['agent_directory', 'agent_directory_refresh', 'agent_directory_correct', 'agent_directory_uncorrect'];
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  others_before text; others_after text; rels_before text; rels_after text; ag_before text; ag_after text;
begin
  perform set_config('lock_timeout', '3s', true);
  if to_regclass('public.lawyers') is not null or to_regclass('public.licensees') is not null then raise exception 'STOPPED: the directory is here already, so nothing was run'; end if;
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S')), '')
    || coalesce((select string_agg(to_jsonb(y)::text, ',' order by y.schemaname, y.tablename, y.policyname) from pg_policies y), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal), '')) into rels_before;
  select md5(coalesce(string_agg(to_jsonb(a)::text, ',' order by to_jsonb(a)::text), '')) into ag_before from public.agents a;

  create function public.directory_fold(t text) returns text language sql immutable set search_path = public as $$
  select coalesce(nullif(btrim(regexp_replace(regexp_replace(replace(lower(regexp_replace(normalize(coalesce(t, ''), NFD), U&'[\0300-\036F]', '', 'g')), '&', ' and '),
    U&'[''`\00B4\2018\2019\02BB\02BC]', '', 'g'), '[^a-z0-9]+', ' ', 'g')), ''), lower(btrim(coalesce(t, ''))))
$$;
create function public.directory_company(p_company text) returns text language sql immutable set search_path = public as $$
  select regexp_replace(public.directory_fold(p_company), '\mltd$', 'limited')
$$;
create function public.directory_own(p_company text) returns boolean language sql immutable set search_path = public as $$
  select public.directory_company(p_company) = 'mcguire real estate limited'
$$;
create function public.directory_name_fits(a text, b text) returns boolean language sql immutable set search_path = public as $$
  select a = b or (least(cardinality(x), cardinality(y)) >= 2 and (x <@ y or y <@ x))
    from (select string_to_array(a, ' ') x, string_to_array(b, ' ') y) q
$$;
create function public.directory_property(p_areas text[], p_section boolean, p_accredited boolean) returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_section, false) or coalesce(p_accredited, false) or exists (select 1 from unnest(p_areas) a(t), public.directory_fold(a.t) k(f)
    where k.f ~ '\mproperty\M' and k.f !~ '\m(relationships?|matrimonial|intellectual)\M')
$$;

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
    execute format('revoke all on public.%I from public, anon, authenticated, service_role', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
  foreach t in array array['law_firms', 'lawyers', 'agencies', 'licensees', 'directory_runs'] loop
    execute format('revoke all on sequence %s from public, anon, authenticated, service_role', pg_get_serial_sequence('public.' || t, 'seq'));
  end loop;
end $$;

create function public.directory_same(p_field text, a jsonb, b jsonb) returns boolean language sql immutable set search_path = public as $$
  select case when p_field = 'phone' then regexp_replace(coalesce(a #>> '{}', ''), '[^0-9+]', '', 'g') = regexp_replace(coalesce(b #>> '{}', ''), '[^0-9+]', '', 'g')
    when p_field = 'email' then lower(coalesce(a #>> '{}', '')) = lower(coalesce(b #>> '{}', ''))
    when p_field = 'areas' then a @> b and b @> a
    else a = b end
$$;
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
create function public.directory_licensees_read(p_gone boolean default false) returns table (id uuid, name text, agency_id uuid, agency text, office text, company text, own boolean,
  licence_number text, source text, first_seen date, last_seen date, gone_at timestamptz, corrected jsonb, agency_corrected jsonb)
language sql stable security definer set search_path = public as $$
  with ag as materialized (select a.id, a.own, s.j->'v' v, s.j->'c' c from public.agencies a cross join lateral (select public.directory_shown('agency', a.id, public.directory_raw(a)) j) s),
  pe as (select p.*, s.j->'v' v, s.j->'c' c from public.licensees p cross join lateral (select public.directory_shown('licensee', p.id, public.directory_raw(p)) j) s where p_gone or p.gone_at is null)
  select pe.id, pe.v->>'name', pe.agency_id, coalesce(ag.v->>'agency', ''), coalesce(ag.v->>'office', ''), coalesce(ag.v->>'company', ''),
    coalesce(ag.own or public.directory_own(ag.v->>'company'), false), pe.v->>'licence_number', pe.source, pe.first_seen, pe.last_seen, pe.gone_at, pe.c, coalesce(ag.c, '{}'::jsonb)
  from pe left join ag on ag.id = pe.agency_id
$$;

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
  select to_jsonb(d) - array['seq', 'batch_key', 'batch_ids'] into lst from public.directory_runs d where d.list = p_list order by (d.is_full and d.source <> 'tim') desc, d.gathered_on desc, d.seq desc limit 1;
  return jsonb_build_object('list', p_list, 'total', tot, 'limit', lim, 'offset', off, 'stored', st, 'last', lst, 'rows', res);
end $$;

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
  if p_list = 'agents' and not v ? 'agency' and v ? 'company' then v := v || jsonb_build_object('agency', v->>'company'); end if;
  if p_list = 'agents' and not v ? 'agency' and v ? 'office' then v := v - 'office'; notes := notes || to_jsonb('an office with no agency, so it was left as it was'::text); end if;
  select coalesce(jsonb_agg(distinct q), '[]'::jsonb) into clr from jsonb_array_elements(clr) q where not v ? (q #>> '{}');
  return jsonb_build_object('v', v, 'clear', clr, 'notes', notes);
end $$;

create function public.directory_says(p_raw jsonb, v jsonb, clr jsonb) returns boolean language sql immutable set search_path = public as $$
  select not exists (select 1 from jsonb_each(v) q where p_raw ? q.key and p_raw->q.key is distinct from q.value)
    and not exists (select 1 from jsonb_array_elements_text(clr) q where p_raw ? q and p_raw->q not in ('""'::jsonb, '[]'::jsonb, 'false'::jsonb)) $$;
create function public.directory_enough(p_what text, p_found integer, p_now integer) returns void language plpgsql immutable set search_path = public as $$
begin
  if p_found * 100 < p_now * 80 then
    raise exception 'That batch finds only % of the % % on the list now, under 80 per cent, so it looks half read. Nothing was changed. Read the whole register again, or send allow_fewer if it really is that short.', p_found, p_now, p_what;
  end if;
end $$;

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

create function public.directory_refresh_lawyers(p_rows jsonb[], p_on date, p_source text, p_full boolean, p_fewer boolean, p_ids uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n integer := coalesce(cardinality(p_rows), 0); i integer; ps integer; sb integer; ord integer[]; v jsonb; clr jsonb; k text; x uuid; rid uuid[]; fid uuid[]; nk text[]; oc text[]; nt text[]; l public.lawyers; o public.lawyers; f public.law_firms; f2 public.law_firms;
  fk text[]; fids uuid[]; fnew boolean[]; j integer; nc integer; nr integer; c jsonb := '{"added":0,"changed":0,"same":0,"back":0,"gone":0}'; p jsonb := '{"added":0,"changed":0,"same":0,"back":0,"gone":0}'; w text; fv jsonb; fclr text[]; g integer;
begin
  rid := array_fill(null::uuid, array[greatest(n, 1)]); fid := rid; oc := array_fill(null::text, array[greatest(n, 1)]); nt := oc; nk := oc;
  if p_ids is not null then rid := p_ids; end if;   -- the last batch, sent again
  for i in 1..n loop if p_rows[i] ? 'v' then nk[i] := public.directory_fold(p_rows[i]->'v'->>'name'); end if; end loop;
  select array_agg(q.k order by q.i) into fk from (select public.directory_fold(r->'v'->>'firm') k, min(o_) i from unnest(p_rows) with ordinality u(r, o_) where r->'v' ? 'firm' group by 1) q;
  fk := coalesce(fk, '{}'); fids := array_fill(null::uuid, array[greatest(cardinality(fk), 1)]);
  for j in 1..cardinality(fk) loop select a.id into x from public.law_firms a where a.name_key = fk[j]; if found then fids[j] := x; end if; end loop;
  for j in 1..cardinality(fk) loop if fids[j] is null then
    select a.id into x from public.directory_corrections d join public.law_firms a on a.id = d.record_id where d.kind = 'firm' and d.field = 'name' and d.cleared_at is null and d.value_key = fk[j]
      and not coalesce(a.id = any (fids), false) order by a.gone_at is not null, a.seq limit 1;
    if found then fids[j] := x; end if; end if; end loop;
  for i in 1..n loop if p_rows[i]->'v' ? 'firm' then fid[i] := fids[array_position(fk, public.directory_fold(p_rows[i]->'v'->>'firm'))]; end if; end loop;

  for i, x in
    with rw as (select z.i::integer i, z.k, lower(p_rows[z.i]->'v'->>'email') e from unnest(nk) with ordinality z(k, i) where z.k is not null and p_rows[z.i]->'v' ? 'email'),
    rc as (select q.id, q.e, b.name_key k, d.value_key ck from (select a.id, lower(a.email) e from public.lawyers a where a.email <> ''
          union select c.record_id, lower(c.value #>> '{}') from public.directory_corrections c where c.kind = 'lawyer' and c.field = 'email' and c.cleared_at is null and c.value <> '""') q
        join public.lawyers b on b.id = q.id left join public.directory_corrections d on d.kind = 'lawyer' and d.record_id = q.id and d.field = 'name' and d.cleared_at is null),
    pr as (select rw.i, rc.id, rw.e, rw.k = rc.k or coalesce(rw.k = rc.ck, false) same, count(*) over (partition by rw.i) a, count(*) over (partition by rc.id) b
        from rw join rc on rc.e = rw.e and (public.directory_name_fits(rc.k, rw.k) or coalesce(public.directory_name_fits(rc.ck, rw.k), false)))
    select pr.i, pr.id from pr where pr.a = 1 and pr.b = 1 and (pr.same or ((select count(*) from rw where rw.e = pr.e) = 1 and (select count(*) from rc where rc.e = pr.e) = 1))
  loop continue when rid[i] is not null or coalesce(x = any (rid), false); rid[i] := x; end loop;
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
      if public.directory_email_clash(l, nk[i], p_rows[i]->'v'->>'email', nk) or (l.gone_at is not null and p_rows[i]->'v' ? 'firm' and not (p_rows[i]->'v' ? 'email' and (public.directory_same('email', to_jsonb(l.email), p_rows[i]->'v'->'email')
          or exists (select 1 from public.directory_corrections d where d.kind = 'lawyer' and d.record_id = l.id and d.field = 'email' and d.cleared_at is null and public.directory_same('email', d.value, p_rows[i]->'v'->'email'))))) then
        nt[i] := case when l.gone_at is null then 'more than one with this name, and this email is new here, so it couldn''t tell which: added'
          else 'someone with this name was here before at another firm or with another email and is off the register, so it couldn''t tell if it is them: added' end;
      else rid[i] := x; nt[i] := null; end if;
    else nt[i] := 'more than one with this name and not at the same firm, so it couldn''t tell which: added'; end if;
  end loop; end loop;

  select count(*) into g from public.lawyers a where a.gone_at is null and a.source = p_source;
  if p_full and not p_fewer then select count(*) into nc from public.lawyers a where a.gone_at is null and a.source = p_source and a.id = any (rid); perform public.directory_enough('lawyers', nc, g); end if;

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
  if p_source <> 'tim' then
    update public.lawyers set source = p_source where id = any (rid) and source <> p_source;
    update public.law_firms set source = p_source where source <> p_source and id in (select a.firm_id from public.lawyers a where a.id = any (rid));
  end if;
  update public.law_firms set last_seen = p_on where last_seen < p_on and (id = any (fids) or id in (select a.firm_id from public.lawyers a where a.id = any (rid)));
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

create function public.directory_at_agency(p_office uuid, p_key text) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.agencies a where a.id = p_office and a.agency_key = p_key)
    or exists (select 1 from public.directory_corrections d where d.kind = 'agency' and d.record_id = p_office and d.field = 'agency' and d.cleared_at is null and d.value_key = p_key)
$$;

create function public.directory_office_shown(p_agency text, p_office text, p_taken uuid[]) returns uuid language sql stable set search_path = public as $$
  select b.id from public.agencies b left join public.directory_corrections d1 on d1.kind = 'agency' and d1.record_id = b.id and d1.field = 'agency' and d1.cleared_at is null
      left join public.directory_corrections d2 on d2.kind = 'agency' and d2.record_id = b.id and d2.field = 'office' and d2.cleared_at is null
   where coalesce(d1.value_key, d2.value_key) is not null and coalesce(d1.value_key, b.agency_key) = p_agency and coalesce(d2.value_key, b.office_key) = p_office
     and not coalesce(b.id = any (p_taken), false) order by b.gone_at is not null, b.seq limit 1
$$;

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
  select array_agg(q.k order by q.i) into ak from (select z.k, min(z.i) i from unnest(ok_) with ordinality z(k, i) where z.k is not null group by z.k) q;
  ak := coalesce(ak, '{}'); ids := array(select null::uuid from unnest(ak));
  for j in 1..cardinality(ak) loop select b.id into x from public.agencies b where b.agency_key = ak[j]::jsonb->>0 and b.office_key = ak[j]::jsonb->>1; if found then ids[j] := x; end if; end loop;
  for j in 1..cardinality(ak) loop if ids[j] is null then
    x := public.directory_office_shown(ak[j]::jsonb->>0, ak[j]::jsonb->>1, ids); if x is not null then ids[j] := x; end if; end if; end loop;
  for i in 1..n loop if ok_[i] is not null then aid[i] := ids[array_position(ak, ok_[i])]; end if; end loop;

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

  for i in 1..n loop if loose[i] and rid[i] is not null then
    select b.agency_id into x from public.licensees b where b.id = rid[i];
    if x is not null and (p_ids[i] is not null or public.directory_at_agency(x, pk[i])) then aid[i] := x; end if;
  end if; end loop;
  aw := array(select 'same'::text from unnest(ak));
  for j in 1..cardinality(ak) loop
    select (array_agg(u.r->'v'->>'agency' order by u.o_))[1], coalesce((array_agg(u.r->'v'->>'office' order by u.o_))[1], '') into ag, off from unnest(p_rows, ok_) with ordinality u(r, k, o_) where u.k = ak[j];
    if ids[j] is null then
      insert into public.agencies (agency, office, source, first_seen, last_seen) values (ag, off, p_source, p_on, p_on) returning id into x; ids[j] := x; aw[j] := 'added';
    else
      update public.agencies set agency = ag, office = off where id = ids[j] and (agency, office) is distinct from (ag, off); if found then aw[j] := 'changed'; end if;
    end if;
  end loop;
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
  for i in select q.i from (select z.i, row_number() over (partition by z.r->'v', z.r->'clear' order by z.i) k from unnest(rows_) with ordinality z(r, i) where z.r ? 'v') q where q.k > 1 order by q.i loop
    skipped := skipped || jsonb_build_object('n', i, 'name', rows_[i]->'v'->>'name', 'why', 'the same row is in the batch already'); rows_[i] := jsonb_build_object('why', 'repeat');
  end loop;
  select array_agg(z.i::integer order by (z.r->'v')::text collate "C", (z.r->'clear')::text collate "C"), md5(string_agg((z.r->'v')::text || (z.r->'clear')::text, ',' order by (z.r->'v')::text collate "C", (z.r->'clear')::text collate "C"))
    into ord, bkey from unnest(rows_) with ordinality z(r, i) where z.r ? 'v';
  if ord is null then raise exception 'None of the rows has a name, so nothing was changed'; end if;
  select case when x.batch_key = bkey then array(select case when lst = 'lawyers' then (select a.id from public.lawyers a where a.id = q.y) else (select a.id from public.licensees a where a.id = q.y) end from unnest(x.batch_ids) with ordinality q(y, o) order by q.o) end
    into ids from public.directory_runs x where x.list = lst order by x.seq desc limit 1;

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

revoke all on function public.directory_fold(text), public.directory_company(text), public.directory_own(text), public.directory_name_fits(text, text), public.directory_property(text[], boolean, boolean), public.directory_same(text, jsonb, jsonb),
  public.directory_shown(text, uuid, jsonb), public.directory_raw(public.law_firms), public.directory_raw(public.lawyers), public.directory_raw(public.agencies), public.directory_raw(public.licensees),
  public.directory_lawyers_read(boolean), public.directory_licensees_read(boolean), public.directory_record(text, uuid), public.directory_areas(jsonb), public.directory_email_ok(text), public.directory_row(text, jsonb),
  public.directory_says(jsonb, jsonb, jsonb), public.directory_enough(text, integer, integer), public.directory_email_clash(public.lawyers, text, text, text[]),
  public.directory_at_agency(uuid, text), public.directory_office_shown(text, text, uuid[]),
  public.directory_refresh_lawyers(jsonb[], date, text, boolean, boolean, uuid[]), public.directory_refresh_licensees(jsonb[], date, text, boolean, boolean, uuid[])
  from public, anon, authenticated, service_role;
revoke all on function public.agent_directory(text, text, jsonb), public.agent_directory_correct(text, uuid, text, jsonb), public.agent_directory_uncorrect(text, uuid, text), public.agent_directory_refresh(jsonb) from public, anon;
grant execute on function public.agent_directory(text, text, jsonb), public.agent_directory_correct(text, uuid, text, jsonb), public.agent_directory_uncorrect(text, uuid, text), public.agent_directory_refresh(jsonb) to authenticated;

  -- ── additive, and who may do what ──
  select md5(string_agg(md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into others_after from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname !~ '^(agent_)?directory(_|$)';
  select md5(coalesce((select string_agg(c.oid::text || c.relname || coalesce(c.relacl::text, '') || c.relrowsecurity::text, ',' order by c.oid) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'S')
        and not (c.relname = any (tabs)) and c.relname not in (select u || '_seq_seq' from unnest(tabs) u)), '')
    || coalesce((select string_agg(to_jsonb(y)::text, ',' order by y.schemaname, y.tablename, y.policyname) from pg_policies y where not (y.schemaname = 'public' and y.tablename = any (tabs))), '')
    || coalesce((select string_agg(pg_get_triggerdef(t.oid), ',' order by t.oid) from pg_trigger t where not t.tgisinternal), '')) into rels_after;
  out := out || 'no other function, table, policy, trigger or grant changed: ' || (others_before = others_after and rels_before = rels_after) || '; ';
  select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'select') and not has_table_privilege('authenticated', c.oid, 'insert, update, delete, truncate, references, trigger')
      and not has_table_privilege('anon', c.oid, 'select, insert, update, delete, truncate, references, trigger') and not has_table_privilege('service_role', c.oid, 'insert, update, delete, truncate')
      and (select count(*) = 1 and bool_and(y.cmd = 'SELECT' and y.qual ~ 'is_agent') from pg_policies y where y.schemaname = 'public' and y.tablename = c.relname)) and count(*) = 6
    into ok from pg_class c where c.relnamespace = 'public'::regnamespace and c.relname = any (tabs);
  out := out || 'all six tables have row security, one read policy for Tim, and nobody writes to them directly: ' || ok || '; ';
  select count(*) = 4 and bool_and(p.prosecdef and p.proconfig = array['search_path=public'] and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')
      and p.prosrc ~ '^[^;]*(;[^;]*)*?begin\s+if not public\.is_agent\(\) then raise') into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims);
  out := out || 'Tim''s four functions: security definer, is_agent checked first, closed to anon: ' || ok || '; ';
  select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('service_role', p.oid, 'execute') and p.proconfig = array['search_path=public'])
    and count(*) = 24 into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^directory_';
  out := out || 'the twenty-four helpers are nobody''s to call: ' || ok || '; ';
  select count(*) = 15 and bool_and(not has_sequence_privilege(q.r, c.oid, 'usage, select, update')) into ok from pg_class c cross join unnest(array['anon', 'authenticated', 'service_role']) q(r)
   where c.relnamespace = 'public'::regnamespace and c.relkind = 'S' and c.relname in (select u || '_seq_seq' from unnest(tabs) u);
  out := out || 'nor are the five filing order sequences: ' || ok || '; ';
  foreach e in array array['', stranger] loop
    perform set_config('request.jwt.claims', e, true); n := 0;
    begin perform public.agent_directory('lawyers'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_directory_refresh('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_directory_correct('lawyer', gen_random_uuid(), 'phone', '"1"'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    begin perform public.agent_directory_uncorrect('lawyer', gen_random_uuid(), 'phone'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
    out := out || case when e = '' then 'nobody signed in' else 'someone who isn''t Tim' end || ' is refused by all four: ' || (n = 4) || '; ';
  end loop;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_directory('lawyers'); j2 := public.agent_directory('agents');
  out := out || 'empty at first, with no last refresh: ' || (j->'rows' = '[]' and j->'last' = 'null' and (j->'stored'->>'people')::int = 0 and j2->'rows' = '[]' and (j2->>'total')::int = 0) || '; ';
  out := out || 'names fold case, macrons, punctuation and spacing: ' || (public.directory_fold('  M' || U&'\0101' || 'ia-Jane   O' || U&'\2019' || 'RBTEST ') = public.directory_fold('maia jane orbtest') and public.directory_fold('Rb & Co.') = public.directory_fold('rb AND co')) || '; ';

  -- ── the lawyers: the first load ──
  d1 := td - 40; d2 := td - 30; d3 := td - 20; d4 := td - 10;
  rows_ := jsonb_build_array(
    jsonb_build_object('name', 'Anna Rbtest', 'firm', 'Rb & Partners', 'areas', jsonb_build_array('Trusts', 'Property'), 'phone', '03 999 9001', 'email', 'anna@example.com', 'address', '1 Rbtest Street', 'postal_address', 'PO Box 9991', 'firm_phone', '03 999 9000', 'firm_address', '1 Rbtest Street'),
    jsonb_build_object('name', 'Ben Rbtest', 'firm', 'RB and Partners', 'areas', jsonb_build_array('Relationship property'), 'property_section', false),
    jsonb_build_object('name', 'M' || U&'\0101' || 'ia O''Rbtest', 'firm', 'Rbvale Law', 'property_section', true, 'email', '', 'phone', null),
    jsonb_build_object('name', 'Sam Rbsame', 'firm', 'Rb & Partners', 'email', 'sam1@example.com'),
    jsonb_build_object('name', 'Sam Rbsame', 'firm', 'Rbvale Law', 'accredited', true),
    jsonb_build_object('name', 'Tess Rbtest'),
    jsonb_build_object('firm', 'Rbvale Law'));
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'gathered_on', d1, 'full', true, 'rows', rows_);
  j := public.agent_directory_refresh(b);
  out := out || 'six lawyers added, the two firms made once each from the same batch, and the row with no name skipped and said: ' || ((j->>'added')::int = 6 and (j->'places'->>'added')::int = 2 and (select count(*) from public.law_firms) = 2
    and jsonb_array_length(j->'skipped') = 1 and j->'skipped'->0->>'why' = 'no name' and (j->'skipped'->0->>'n')::int = 7 and jsonb_array_length(j->'outcomes') = 7 and j->'outcomes'->6->>'outcome' = 'skipped') || '; ';
  select id into la from public.lawyers where name = 'Anna Rbtest'; select id into lb from public.lawyers where name = 'Ben Rbtest';
  select id, firm_id into lc, fb from public.lawyers where name_key = 'maia orbtest'; select firm_id into fa from public.lawyers where id = la;
  out := out || 'each row carries its source, first seen and last seen: ' || (select bool_and(source = 'nzls' and first_seen = d1 and last_seen = d1 and gone_at is null) from public.lawyers) || '; ';
  out := out || 'the firm''s own details are its own, blank where not given: ' || (select phone = '03 999 9000' and address = '1 Rbtest Street' and postal_address = '' from public.law_firms where id = fa) || '; ';
  out := out || 'property lawyers: lists Property, in the section, or accredited; relationship property is not: ' || (select string_agg(name, ',' order by public.directory_fold(name), firm) = 'Anna Rbtest,M' || U&'\0101' || 'ia O''Rbtest,Sam Rbsame' from public.directory_lawyers_read() where property) || '; ';

  -- ── the same batch twice ──
  select md5(string_agg((to_jsonb(l) - 'last_seen')::text, ',' order by l.id)) || md5((select string_agg((to_jsonb(f) - 'last_seen')::text, ',' order by f.id) from public.law_firms f)) into snap from public.lawyers l;
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d2));
  select md5(string_agg((to_jsonb(l) - 'last_seen')::text, ',' order by l.id)) || md5((select string_agg((to_jsonb(f) - 'last_seen')::text, ',' order by f.id) from public.law_firms f)) into snap2 from public.lawyers l;
  out := out || 'the same batch again changes nothing but the last seen date and the run: ' || (snap = snap2 and (j->>'same')::int = 6 and (j->>'added')::int + (j->>'changed')::int + (j->>'gone')::int + (j->>'back')::int = 0 and (j->'places'->>'same')::int = 2
    and (select bool_and(last_seen = d2 and first_seen = d1) from public.lawyers) and (select bool_and(last_seen = d2) from public.law_firms) and (select count(*) from public.directory_runs) = 2) || '; ';
  j := public.agent_directory_refresh(jsonb_set(b, '{gathered_on}', to_jsonb(d2)) || jsonb_build_object('rows', (select jsonb_agg(q.x order by q.o desc) from jsonb_array_elements(rows_) with ordinality q(x, o))));
  select md5(string_agg((to_jsonb(l) - 'last_seen')::text, ',' order by l.id)) into snap2 from public.lawyers l;
  out := out || 'nor does it in another order: ' || (left(snap, 32) = snap2 and (j->>'same')::int = 6) || '; ';

  -- ── what is refused, with nothing changed ──
  select md5((select string_agg(to_jsonb(l)::text, ',' order by l.id) from public.lawyers l) || (select count(*) from public.directory_runs)) into snap;
  n := 0;
  begin perform public.agent_directory_refresh(b); exception when others then if sqlerrm ~ 'before the last one filed' then n := n + 1; end if; end;
  begin perform public.agent_directory_refresh(b || jsonb_build_object('full', false)); exception when others then if sqlerrm ~ 'before the last one filed' then n := n + 1; end if; end;
  out := out || 'an older batch than the last is refused, whole or part: ' || (n = 2) || '; ';
  ok := false; begin perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'rows', jsonb_build_array(rows_->0, rows_->1, rows_->2, rows_->3)));
    exception when others then ok := sqlerrm = 'That batch finds only 4 of the 6 lawyers on the list now, under 80 per cent, so it looks half read. Nothing was changed. Read the whole register again, or send allow_fewer if it really is that short.'; end;
  out := out || 'a whole register finding under 80 per cent of those here is refused in plain words: ' || ok || '; ';
  ok := false; begin perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'rows', (select jsonb_agg(jsonb_build_object('name', 'Rbother Number' || g)) from generate_series(1, 9) g))); exception when others then ok := sqlerrm ~ 'finds only 0 of the 6'; end;
  out := out || 'so is one with plenty of rows that are other people: ' || ok || '; ';
  n := 0;
  foreach j in array array['null'::jsonb, '[]', b - 'format', b || '{"list":"people"}', b || '{"source":"rea"}', b || '{"full":"yes"}', b - 'full', b || '{"gathered_on":"2026-02-31"}', b || '{"gathered_on":"soon"}',
      b || jsonb_build_object('gathered_on', td + 1), b || '{"rows":{}}', b || '{"rows":[]}', b || jsonb_build_object('gathered_on', td, 'rows', jsonb_build_array('{"firm":"Rb"}'::jsonb)), b || '{"allow_fewer":"yes"}'] loop
    begin perform public.agent_directory_refresh(j); exception when others then if sqlerrm !~ 'null|syntax|cast|operator|column' then n := n + 1; end if; end;
  end loop;
  out := out || 'a wrong shape, list, source, date (a day in the future, a day that isn''t one) or an empty batch is refused in words: ' || (n = 14) || '; ';
  select md5((select string_agg(to_jsonb(l)::text, ',' order by l.id) from public.lawyers l) || (select count(*) from public.directory_runs)) into snap2;
  out := out || 'and nothing refused left a mark: ' || (snap = snap2) || '; ';

  -- ── blanks, and clearing on purpose ──
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'ANNA  RBTEST', 'firm', 'Rb & Partners', 'phone', '', 'email', null, 'areas', '[]'::jsonb, 'address', '  ', 'firm_phone', ''))));
  out := out || 'a blank never wipes what the register gave before, for the lawyer or the firm: ' || (select l.phone = '03 999 9001' and l.email = 'anna@example.com' and l.areas = array['Property', 'Trusts'] and l.address = '1 Rbtest Street' and f.phone = '03 999 9000' and l.name = 'ANNA  RBTEST' is false
      and l.name = 'ANNA RBTEST' from public.lawyers l join public.law_firms f on f.id = l.firm_id where l.id = la) || '; ';
  out := out || 'a part batch marks nobody gone: ' || ((j->>'gone')::int = 0 and (select count(*) from public.lawyers where gone_at is not null) = 0 and (select last_seen = d2 from public.lawyers where id = lb) and (select last_seen = d3 from public.lawyers where id = la)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Anna Rbtest', 'email', 'new@example.com', 'clear', jsonb_build_array('phone', 'areas', 'email', 'name', 'shoes')))));
  out := out || 'a clear list empties what it names, never a value given in the same row, nor a name: ' || (select phone = '' and areas = '{}' and email = 'new@example.com' and address = '1 Rbtest Street' and firm_id = fa and name = 'Anna Rbtest' from public.lawyers where id = la)
    || '; what it couldn''t clear is said: ' || (jsonb_array_length(j->'notes') = 2 and j->'notes'->0->>'note' = 'can''t clear name') || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Anna Rbtest', 'firm', 'Rb & Partners', 'email', 'not an email', 'phone', repeat('9', 61), 'areas', 'Property', 'accredited', 'yes', 'fax', '1'))));
  out := out || 'a value that can''t be right is left as it was, and said, and the lawyer still counts as seen: ' || ((j->>'same')::int = 1 and jsonb_array_length(j->'notes') = 5 and (select email = 'new@example.com' and not accredited from public.lawyers where id = la)) || '; ';
  perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(rows_->0)));

  -- ── matching a lawyer ──
  perform public.agent_directory_correct('lawyer', lb, 'phone', '"03 999 9222"');
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ben Rbtest', 'firm', 'Rbnew Legal'))));
  out := out || 'a lawyer who changed firm keeps their row, and Tim''s correction with it: ' || ((j->>'changed')::int = 1 and (j->>'added')::int = 0 and (select firm = 'Rbnew Legal' and phone = '03 999 9222' from public.directory_lawyers_read() where id = lb)) || '; ';
  select l.id into x from public.lawyers l where l.name = 'Sam Rbsame' and l.firm_id = fb;
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'sam rbsame', 'firm', 'RBVALE  LAW', 'phone', '03 999 9333'))));
  out := out || 'two who share a name are told apart by their firm: ' || ((j->'outcomes'->0->>'id')::uuid = x and (select count(*) from public.lawyers where name_key = 'sam rbsame') = 2 and (select phone = '' from public.lawyers where name_key = 'sam rbsame' and firm_id = fa)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Sam Rbsame', 'firm', 'Rbthird Law'))));
  out := out || 'when it can''t tell which of two it is, it adds one and says so: ' || ((j->>'added')::int = 1 and j->'notes'->0->>'note' ~ 'couldn''t tell which' and (select count(*) from public.lawyers where name_key = 'sam rbsame') = 3) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(
    jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners'), jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'email', 'pat2@example.com'), jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'email', 'pat2@example.com'))));
  out := out || 'two rows never land on one record, and the very same row twice is one: ' || ((j->>'added')::int = 2 and j->'skipped'->0->>'why' = 'the same row is in the batch already' and j->'outcomes'->0->'id' <> j->'outcomes'->1->'id') || '; ';
  j2 := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(
    jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'email', 'pat2@example.com'), jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners'))));
  out := out || 'and each finds its own again, in either order: ' || ((j2->>'same')::int = 2 and j2->'outcomes'->0->'id' = j->'outcomes'->1->'id' and j2->'outcomes'->1->'id' = j->'outcomes'->0->'id') || '; ';

  j2 := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d3, 'full', false, 'rows', jsonb_build_array(
    jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'phone', '03 999 9401'), jsonb_build_object('name', 'Pat Rbtwin', 'firm', 'Rb & Partners', 'phone', '03 999 9402'))));
  out := out || 'with nothing to tell them apart they still take one record each: ' || ((j2->>'added')::int = 0 and (j2->>'changed')::int = 2 and j2->'outcomes'->0->'id' <> j2->'outcomes'->1->'id') || '; ';

  -- ── gone, and back ──
  select count(*) into n from public.lawyers where gone_at is null;   -- nine: the six, a third Sam and two Pats
  rows_ := (select jsonb_agg(jsonb_build_object('name', l.name, 'firm', l.firm, 'email', l.email)) from public.directory_lawyers_read() l where l.id <> lb);
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'rows', rows_));
  out := out || 'a whole register marks who it no longer finds as gone, and their firm once nobody is there: ' || (n = 9 and (j->>'gone')::int = 1 and (j->'places'->>'gone')::int = 1 and (select gone_at is not null and last_seen = d3 from public.lawyers where id = lb)
    and (select gone_at is not null from public.law_firms where name = 'Rbnew Legal') and (select count(*) from public.lawyers) = n) || '; ';
  out := out || 'someone gone is kept, left out unless asked for: ' || (not exists (select 1 from public.directory_lawyers_read() where id = lb) and (select count(*) = 1 from public.directory_lawyers_read(true) where id = lb)
    and (public.agent_directory('lawyers', 'ben')->>'total')::int = 0 and (public.agent_directory('lawyers', 'ben', '{"include_gone":true}')->>'total')::int = 1 and (public.agent_directory('lawyers')->'stored'->>'gone')::int = 1) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'rows', rows_ || jsonb_build_object('name', 'Ben Rbtest')));
  out := out || 'back on the register is the same record again, with its firm and Tim''s correction: ' || ((j->>'back')::int = 1 and (j->>'added')::int = 0 and (j->'places'->>'back')::int = 1 and (select firm = 'Rbnew Legal' and phone = '03 999 9222' and gone_at is null from public.directory_lawyers_read() where id = lb)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'allow_fewer', true, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ben Rbtest'), jsonb_build_object('name', 'Anna Rbtest'))));
  out := out || 'allow_fewer lets a short one through: ' || ((j->>'gone')::int = 7 and (j->>'allowed_fewer')::boolean and (select count(*) from public.lawyers where gone_at is null) = 2) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'full', false, 'rows', rows_));
  out := out || 'and a part batch brings back whoever it finds: ' || ((j->>'back')::int = 7 and (select count(*) from public.lawyers where gone_at is null) = 9) || '; ';

  -- ── Tim's corrections ──
  j := public.agent_directory_correct('lawyer', la, 'email', '" Tim.Rb@example.com "');
  out := out || 'a correction keeps his value, what the register said then, who and when: ' || (j->'v'->>'email' = 'Tim.Rb@example.com' and (select value = '"Tim.Rb@example.com"' and was = '"anna@example.com"' and was_source = 'nzls' and was_seen = d4 and length(set_by) > 0 and set_at = now() and cleared_at is null
    from public.directory_corrections where record_id = la and field = 'email')) || '; ';
  perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Anna Rbtest', 'firm', 'Rb & Partners', 'email', 'later@example.com'))));
  j := public.agent_directory('lawyers', 'anna')->'rows'->0;
  out := out || 'it holds through a refresh, with the register''s new value beside it in its own column: ' || (j->>'email' = 'Tim.Rb@example.com' and j->'corrected'->'email'->>'register' = 'later@example.com' and (j->'corrected'->'email'->>'differs')::boolean and (select email = 'later@example.com' from public.lawyers where id = la)
    and (select was = '"anna@example.com"' from public.directory_corrections where record_id = la and field = 'email' and cleared_at is null)) || '; ';
  perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Anna Rbtest', 'firm', 'Rb & Partners', 'email', 'tim.rb@EXAMPLE.com'))));
  j := public.agent_directory('lawyers', 'anna')->'rows'->0;
  out := out || 'once the register says the same the correction stays and is no longer a difference: ' || (j->'corrected' ? 'email' and not (j->'corrected'->'email'->>'differs')::boolean) || '; ';
  perform public.agent_directory_correct('lawyer', la, 'email', '"tim2@example.com"');
  out := out || 'one open correction a field, the earlier one kept as cleared: ' || (select count(*) = 2 and count(*) filter (where cleared_at is null) = 1 and bool_and(cleared_at is null or cleared_by is not null) from public.directory_corrections where record_id = la and field = 'email') || '; ';
  perform public.agent_directory_correct('lawyer', la, 'phone', null);
  out := out || 'he may say there is none: ' || (select l.phone = '' and l.corrected->'phone'->>'register' = '03 999 9001' from public.directory_lawyers_read() l where l.id = la) || '; ';
  j := public.agent_directory_uncorrect('lawyer', la, 'phone');
  out := out || 'the register''s value comes back when he takes it off, the correction kept: ' || (j->'v'->>'phone' = '03 999 9001' and not j->'c' ? 'phone' and (select count(*) = 1 and bool_and(cleared_at is not null) from public.directory_corrections where record_id = la and field = 'phone')) || '; ';
  ok := false; begin perform public.agent_directory_uncorrect('lawyer', la, 'phone'); exception when others then ok := sqlerrm = 'There is no correction there to take off'; end;
  perform public.agent_directory_correct('lawyer', la, 'address', '"1 Rbtest Street"');
  out := out || 'nothing to take off is said, and typing what the register says makes no correction: ' || (ok and not exists (select 1 from public.directory_corrections where record_id = la and field = 'address')) || '; ';
  perform public.agent_directory_correct('firm', fa, 'name', '"Rb Partners Rbgroup"'); perform public.agent_directory_correct('firm', fa, 'phone', '"0800 999 999"');
  select count(*) into n from public.lawyers where firm_id = fa and gone_at is null;
  out := out || 'a firm is corrected once and shows for all its people: ' || (n > 1 and (select count(*) = n and bool_and(firm_phone = '0800 999 999' and firm_corrected->'name'->>'register' = 'Rb & Partners') from public.directory_lawyers_read() where firm = 'Rb Partners Rbgroup')
    and (public.agent_directory('lawyers', 'rbgroup')->>'total')::int = n and (public.agent_directory('lawyers', 'rbgroup')->'rows'->0->>'firm_people')::int = n) || '; ';
  perform public.agent_directory_correct('lawyer', lb, 'name', '"Benjamin Rbtest"');
  select count(*) into n from public.lawyers;
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', d4, 'full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Benjamin Rbtest', 'firm', 'Rbnew Legal'), jsonb_build_object('name', 'Anna Rbtest', 'firm', 'RB PARTNERS RBGROUP'))));
  out := out || 'when the register catches up with a name he corrected, a person''s or a firm''s, it is the same record: ' || ((j->>'added')::int = 0 and (j->'places'->>'added')::int = 0 and (select count(*) from public.lawyers) = n and (select name = 'Benjamin Rbtest' and gone_at is null from public.lawyers where id = lb)
    and (select l.firm_id = fa from public.lawyers l where l.id = la) and not (select (corrected->'name'->>'differs')::boolean from public.directory_lawyers_read() where id = lb) and (select f.name = 'RB PARTNERS RBGROUP' from public.law_firms f where f.id = fa)) || '; ';
  perform public.agent_directory_correct('lawyer', lb, 'property_section', 'true'); perform public.agent_directory_correct('lawyer', lb, 'areas', '["Wills", " wills ", "", "Commercial property"]');
  out := out || 'yes or no and the areas can be corrected too: ' || (select property_section and property and areas = array['Commercial property', 'Wills'] from public.directory_lawyers_read() where id = lb) || '; ';
  n := 0;
  for r in select * from (values ('lawyer', la, 'email', '"nope"'::jsonb, 'doesn''t look like an email'), ('lawyer', la, 'email', '"a b@example.com"', 'doesn''t look like an email'), ('lawyer', la, 'phone', '"ring me"', 'doesn''t look like a phone'), ('lawyer', la, 'phone', to_jsonb(repeat('1', 61)), 'too long'),
      ('lawyer', la, 'name', '"  "', 'left blank'), ('lawyer', la, 'name', to_jsonb(repeat('a', 201)), 'too long'), ('lawyer', la, 'address', to_jsonb(repeat('a', 301)), 'too long'), ('lawyer', la, 'accredited', '"yes"', 'yes or no'), ('lawyer', la, 'areas', '"Property"', 'a list'),
      ('lawyer', la, 'firm_id', '"x"', 'can''t be corrected'), ('lawyer', la, 'phone', '[1]', 'must be words'), ('lawyer', la, null, '"x"', 'can''t be corrected'), ('firm', la, 'name', '"x"', 'isn''t in the directory'), ('agents', la, 'name', '"x"', 'Say what'), ('firm', fa, 'email', '"a@example.com"', 'can''t be corrected')) z(k, i, f, v, w) loop
    begin perform public.agent_directory_correct(r.k, r.i, r.f, r.v); exception when others then if position(r.w in sqlerrm) > 0 then n := n + 1; end if; end;
  end loop;
  out := out || 'a wrong or too long value, field or record is refused in words: ' || (n = 15) || '; ';

  -- ── the reader ──
  out := out || 'search: any part of a name or firm, words in any order, macrons, case and apostrophes ignored: ' || ((public.agent_directory('lawyers', 'orb MAIA')->'rows'->0->>'id')::uuid = lc and (public.agent_directory('lawyers', 'rbvale m' || U&'\0101' || 'ia')->>'total')::int = 1
    and (public.agent_directory('lawyers', 'O' || U&'\2019' || 'Rb')->>'total')::int = 1 and (public.agent_directory('lawyers', 'nobody rb')->>'total')::int = 0 and (public.agent_directory('lawyers', '%')->>'total')::int = 0) || '; ';
  j := public.agent_directory('lawyers', '', '{"limit":2,"offset":1}'); j2 := public.agent_directory('lawyers', '', '{"limit":100000}');
  out := out || 'a page at a time, in name order, with the total and the last refresh: ' || (jsonb_array_length(j->'rows') = 2 and (j->>'total')::int = 9 and j->'rows'->0 = j2->'rows'->1 and j->'rows'->1 = j2->'rows'->2 and (j2->>'limit')::int = 200 and j->'last'->>'gathered_on' = d4::text and j->'last'->>'source' = 'nzls'
    and (select string_agg(q.x->>'name', '|' order by q.o) = string_agg(q.x->>'name', '|' order by public.directory_fold(q.x->>'name'), q.o) from jsonb_array_elements(j2->'rows') with ordinality q(x, o))) || '; ';
  out := out || 'property lawyers only: ' || (select (public.agent_directory('lawyers', '', '{"property_only":true}')->>'total')::int = count(*) and count(*) between 1 and 8 from public.directory_lawyers_read() where property) || '; ';
  out := out || 'a wrong option is taken as none: ' || (jsonb_array_length(public.agent_directory('lawyers', '', '{"limit":"many","offset":-3,"property_only":"yes"}')->'rows') = 9 and jsonb_array_length(public.agent_directory('lawyers', null, null)->'rows') = 9) || '; ';

  -- ── the agents ──
  rows_ := jsonb_build_array(
    jsonb_build_object('name', 'Ada Rbagent', 'agency', 'Rb Realty', 'office', 'Rbhill', 'company', 'Rbgroup Realty Limited', 'licence_number', '99900001'),
    jsonb_build_object('name', 'Bo Rbagent', 'agency', 'Rb Realty', 'office', 'Rbvale', 'company', 'Rbgroup Realty Limited', 'licence_number', 99900002),
    jsonb_build_object('name', 'Cy Rbagent', 'agency', 'Rbother Homes', 'office', 'Rbhill', 'company', 'Rbgroup Realty Limited'),
    jsonb_build_object('name', 'Di Rbagent', 'agency', 'McGuire Real Estate', 'office', 'Dunedin', 'company', 'MCGUIRE REAL ESTATE LIMITED', 'licence_number', '99900004'),
    jsonb_build_object('name', 'Ed Rbagent', 'company', 'Rbalone Limited'));
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'gathered_on', d1, 'full', true, 'rows', rows_);
  j := public.agent_directory_refresh(b); j2 := public.agent_directory_refresh(b);
  out := out || 'the agents have their own dates and their own list; agency and office together are one office: ' || ((j->>'added')::int = 5 and (j->'places'->>'added')::int = 5 and (j2->>'same')::int = 5 and (j2->'places'->>'same')::int = 5
    and (select count(*) = 2 from public.agencies where agency = 'Rb Realty') and (select count(distinct agency) = 2 from public.agencies where company = 'Rbgroup Realty Limited') and (public.agent_directory('lawyers')->>'total')::int = 9) || '; ';
  out := out || 'an office with only its company named goes by the company: ' || exists (select 1 from public.agencies where agency = 'Rbalone Limited' and company = 'Rbalone Limited') || '; ';
  out := out || 'McGuire Real Estate Limited is Tim''s own, by the licensed company, and nobody else''s is: ' || (select string_agg(name, ',') = 'Di Rbagent' from public.directory_licensees_read() where own) || '; ';
  select p.id, p.agency_id into pa, ag from public.licensees p where p.name = 'Ada Rbagent'; select id into pb from public.licensees where name = 'Cy Rbagent';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ada Jane Rbagent', 'agency', 'Rbother Homes', 'office', 'Rbhill', 'licence_number', '999 000 01'))));
  out := out || 'the licence number finds them when the name fits, at another agency, with a middle name: ' || ((j->'outcomes'->0->>'id')::uuid = pa and (j->>'changed')::int = 1) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Zoe Rbelse', 'agency', 'Rb Realty', 'office', 'Rbhill', 'licence_number', '99900001'))));
  out := out || 'a licence number under another name is someone else, and said: ' || ((j->>'added')::int = 1 and j->'notes'->0->>'note' ~ 'under another name' and (select name = 'Ada Jane Rbagent' from public.licensees where id = pa)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'CY RBAGENT', 'agency', 'rbother homes', 'office', 'rbhill', 'licence_number', '99900003'))));
  out := out || 'with no licence number held, the name and agency find them: ' || ((j->'outcomes'->0->>'id')::uuid = pb and (select licence_number = '99900003' from public.licensees where id = pb)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Ed Rbagent', 'agency', 'Rb Realty', 'office', 'Rbvale'))));
  out := out || 'else the one current person with that name: ' || ((j->>'added')::int = 0 and (j->>'changed')::int = 1 and (select agency = 'Rb Realty' and office = 'Rbvale' from public.directory_licensees_read() where name = 'Ed Rbagent')) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Cy Rbagent', 'agency', 'Rb Realty', 'office', 'Rbvale', 'licence_number', '99900099'))));
  out := out || 'but not one whose licence number is another: that is someone else, and said: ' || ((j->>'added')::int = 1 and j->'notes'->0->>'note' ~ 'another licence number' and (select licence_number = '99900003' from public.licensees where id = pb)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Cy Rbagent', 'agency', 'Rbfar Homes', 'office', 'Rbhill'))));
  out := out || 'two with that name and no way to tell: added, and said: ' || ((j->>'added')::int = 1 and j->'notes'->0->>'note' ~ 'couldn''t tell which') || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Bo Rbagent', 'agency', 'Rb Realty', 'licence_number', ''))));
  out := out || 'an office left blank leaves them where they were, and makes no office: ' || ((j->>'same')::int = 1 and (j->'places'->>'added')::int = 0 and (select office = 'Rbvale' and licence_number = '99900002' from public.directory_licensees_read() where name = 'Bo Rbagent')) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Gil Rbagent', 'agency', 'Rbsame Homes', 'office', 'Rbhill', 'licence_number', '99900011'), jsonb_build_object('name', 'Gil Rbagent', 'agency', 'Rbsame Homes', 'office', 'Rbhill', 'licence_number', '99900012'))));
  j2 := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Gil Rbagent', 'agency', 'Rbsame Homes', 'office', 'Rbhill', 'licence_number', '99900012'), jsonb_build_object('name', 'Gil Rbagent', 'agency', 'Rbsame Homes', 'office', 'Rbhill', 'licence_number', '99900011'))));
  out := out || 'two of one name at one office stay two, each by their licence number: ' || ((j->>'added')::int = 2 and (j2->>'same')::int = 2 and j2->'outcomes'->0->'id' = j->'outcomes'->1->'id') || '; ';
  perform public.agent_directory_correct('agency', ag, 'office', '"Rbhill Central"'); perform public.agent_directory_correct('agency', ag, 'company', '"McGuire Real Estate Ltd"');
  out := out || 'an agency is corrected once for all its people, and his company makes it his own: ' || (select count(*) = 1 and bool_and(office = 'Rbhill Central' and own and agency_corrected->'office'->>'register' = 'Rbhill') from public.directory_licensees_read() where agency_id = ag) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('full', false, 'rows', jsonb_build_array(jsonb_build_object('name', 'Zoe Rbelse', 'agency', 'Rb Realty', 'office', 'Rbhill Central', 'licence_number', '99900001'))));
  out := out || 'and the register catching up with it is the same office: ' || ((j->'places'->>'added')::int = 0 and (select office = 'Rbhill Central' from public.agencies where id = ag)) || '; ';
  out := out || 'agents are found by name, agency or office: ' || ((public.agent_directory('agents', 'central zoe')->>'total')::int = 1 and (public.agent_directory('agents', 'rbsame')->>'total')::int = 2 and (public.agent_directory('agents', 'dunedin mcguire')->'rows'->0->>'own')::boolean) || '; ';
  ok := false; begin perform public.agent_directory_refresh(b || jsonb_build_object('gathered_on', td, 'rows', jsonb_build_array(rows_->0, rows_->1))); exception when others then ok := sqlerrm ~ 'finds only 2 of the 10 agents'; end;
  out := out || 'half a register of agents is refused too: ' || ok || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('gathered_on', td, 'allow_fewer', true, 'rows', rows_));
  out := out || 'and a whole one marks the gone, their offices with them, nothing deleted: ' || ((j->>'gone')::int = (select count(*) from public.licensees where gone_at is not null) and (select count(*) from public.licensees where gone_at is null) = 5 and (select count(*) from public.licensees) = 10
    and (select bool_and((g.gone_at is null) = exists (select 1 from public.licensees p where p.agency_id = g.id and p.gone_at is null)) from public.agencies g)) || '; ';
  select bool_and(p.prosrc !~* '\m(delete\s+from|truncate)\M') into ok from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '^(agent_)?directory(_|$)';
  out := out || 'no function deletes anything: ' || ok || '; ';

  -- ── one name, two people: the email goes with the person ──
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'gathered_on', td, 'full', true, 'allow_fewer', true);
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"one@example.com"},{"name":"Sam Rb","firm":"RbB","email":"two@example.com"}]}');
  la := (j->'outcomes'->0->>'id')::uuid; lb := (j->'outcomes'->1->>'id')::uuid;
  perform public.agent_directory_correct('lawyer', la, 'phone', '"03 999 9001"'); perform public.agent_directory_correct('lawyer', lb, 'phone', '"03 999 9002"');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"TWO@example.com"}]}');
  out := out || 'the first Sam retired and the second moved to that firm: the second keeps their record and Tim''s correction, the first is gone: ' || ((j->'outcomes'->0->>'id')::uuid = lb and (j->>'added')::int = 0 and (select gone_at is not null and email = 'one@example.com' from public.lawyers where id = la)
    and (select count(*) = 1 and bool_and(id = lb and phone = '03 999 9002' and firm = 'RbA') from public.directory_lawyers_read() where name = 'Sam Rb')) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"one@example.com"},{"name":"Sam Rb","firm":"RbB","email":"two@example.com"}]}');
  ok := (j->'outcomes'->0->>'id')::uuid = la and (j->'outcomes'->1->>'id')::uuid = lb;
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"two@example.com"},{"name":"Sam Rb","firm":"RbB","email":"one@example.com"}]}');
  out := out || 'the two swap firms, keeping their emails: each keeps their own record: ' || (ok and (j->'outcomes'->0->>'id')::uuid = lb and (j->'outcomes'->1->>'id')::uuid = la and (j->>'added')::int = 0 and (select phone = '03 999 9001' and firm = 'RbB' from public.directory_lawyers_read() where id = la)) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Jo Rb","firm":"RbC","email":"one@example.com"},{"name":"Sam Rb","firm":"RbB","email":"two@example.com"}]}');
  out := out || 'a middle name gained and a new firm at once, by the email: ' || ((j->'outcomes'->0->>'id')::uuid = la and (j->'outcomes'->1->>'id')::uuid = lb and (j->>'added')::int = 0 and (select name = 'Sam Jo Rb' from public.lawyers where id = la)) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbB","email":"one@example.com"},{"name":"Sam Rb","firm":"RbA","email":"two@example.com"}]}');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbB","email":"three@example.com"},{"name":"Sam Rb","firm":"RbA","email":"two@example.com"}]}');
  out := out || 'a new email at a firm where one of two Sams was: never handed that record: added, and said: ' || ((j->>'added')::int = 1 and (j->'outcomes'->0->>'id')::uuid not in (la, lb) and (j->'outcomes'->1->>'id')::uuid = lb and (select gone_at is not null and email = 'one@example.com' from public.lawyers where id = la)
    and jsonb_array_length(j->'notes') = 1 and j->'notes'->0->>'note' ~ 'this email is new here, so it couldn''t tell which: added') || '; ';
  x := (j->'outcomes'->0->>'id')::uuid; j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"two@example.com"},{"name":"Sam Rb","firm":"RbB","email":"three@example.com"}]}');
  out := out || 'and the next time the same two are the same: ' || ((j->>'same')::int = 2 and (j->'outcomes'->1->>'id')::uuid = x and jsonb_array_length(j->'notes') = 0) || '; ';
  perform public.agent_directory_correct('lawyer', x, 'email', '"four@example.com"');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Sam Rb","firm":"RbA","email":"four@example.com"},{"name":"Sam Rb","firm":"RbB","email":"two@example.com"}]}');
  out := out || 'the email Tim corrected theirs to is theirs too: ' || ((j->'outcomes'->0->>'id')::uuid = x and (j->'outcomes'->1->>'id')::uuid = lb and (j->>'added')::int = 0) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Lone Rb","firm":"RbA","email":"lone@example.com"}]}'); x := (j->'outcomes'->0->>'id')::uuid;
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Lone Rb","firm":"RbA","email":"lone2@example.com"}]}');
  out := out || 'the only one of a name, at the same firm with a new email, is the same person: ' || ((j->'outcomes'->0->>'id')::uuid = x and (j->>'changed')::int = 1) || '; ';
  -- a lawyer off the register, then someone of that name with another email: never handed the old record, at any firm
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Una Rb","firm":"RbA","email":"una@example.com"},{"name":"Vic Rb","firm":"RbA","email":"vic@example.com"},{"name":"Wes Rb","firm":"RbA"},{"name":"Lone Rb","firm":"RbA","email":"lone2@example.com"}]}');
  la := (j->'outcomes'->0->>'id')::uuid; lb := (j->'outcomes'->1->>'id')::uuid; lc := (j->'outcomes'->2->>'id')::uuid; perform public.agent_directory_correct('lawyer', la, 'phone', '"03 999 9051"'); perform public.agent_directory_correct('lawyer', lb, 'email', '"vic.rb@example.com"');
  perform public.agent_directory_refresh(b || '{"rows":[{"name":"Lone Rb","firm":"RbA","email":"lone2@example.com"}]}');
  j2 := b || '{"rows":[{"name":"Una Rb","firm":"RbB","email":"una.new@example.com"},{"name":"Vic Rb","firm":"RbB","email":"vic.rb@example.com"},{"name":"Wes Rb","firm":"RbB","email":"wes@example.com"},{"name":"Lone Rb","firm":"RbB","email":"lone3@example.com"}]}';
  j := public.agent_directory_refresh(j2); x := (j->'outcomes'->0->>'id')::uuid;
  out := out || 'someone new with the name of a lawyer off the register, and another email, is added, and said; Tim''s correction stays with the old record: ' || (x <> la and (j->>'added')::int = 2 and (select gone_at is not null and email = 'una@example.com' from public.lawyers where id = la)
    and (select phone = '' from public.directory_lawyers_read() where id = x) and (select phone = '03 999 9051' from public.directory_lawyers_read(true) where id = la) and jsonb_array_length(j->'notes') = 2 and (j->'notes'->0->>'n')::int = 1 and (j->'notes'->1->>'n')::int = 3 and j->'notes'->1->'note' = j->'notes'->0->'note' and j->'notes'->0->>'note' = 'someone with this name was here before at another firm or with another email and is off the register, so it couldn''t tell if it is them: added') || '; ';
  out := out || 'but the same person comes back when the email is one Tim corrected theirs to, one who never had an email does not at another firm, and one still current with a new email is the same: ' || ((j->'outcomes'->1->>'id')::uuid = lb and (j->'outcomes'->2->>'id')::uuid <> lc and (j->>'back')::int = 1 and (j->>'changed')::int = 1) || '; ';
  j := public.agent_directory_refresh(j2); out := out || 'and the same again changes nobody: ' || ((j->>'same')::int = 4) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Kit Rb","firm":"RbA","email":"front@example.com"},{"name":"Kit Rb","firm":"RbB","email":"front@example.com"},{"name":"Lee Rb","firm":"RbA","email":"front@example.com"}]}');
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Lee Rb","firm":"RbB","email":"front@example.com"},{"name":"Kit Rb","firm":"RbB","email":"front@example.com"},{"name":"Kit Rb","firm":"RbA","email":"front@example.com"}]}');
  ok := (j2->>'same')::int + (j2->>'changed')::int = 3;
  b := b || '{"full":false}'; j := j || jsonb_build_object('late', public.agent_directory_refresh(b || '{"rows":[{"name":"Lee May Rb","firm":"RbA","email":"front@example.com"},{"name":"Kit Rb","firm":"RbB","email":"front@example.com"}]}')); b := b || '{"full":true}';
  out := out || 'an email several share tells nobody apart, and gives nobody a record under a longer name: ' || (ok and j->'late'->'outcomes'->0->>'outcome' = 'added' and j2->'outcomes'->0->'id' = j->'outcomes'->2->'id' and j2->'outcomes'->1->'id' = j->'outcomes'->1->'id' and j2->'outcomes'->2->'id' = j->'outcomes'->0->'id') || '; ';
  -- people nothing tells apart (one with no firm given), the very same batch sent again: each row finds the record it was filed to
  perform public.agent_directory_refresh(b || '{"rows":[{"name":"Pim Rb","firm":"RbC"},{"name":"Pim Rb","firm":"RbC","address":"1 Rbtest Street"}]}');
  j := b || '{"rows":[{"name":"Pim Rb","firm":"RbC","address":"1 Rbtest Street"},{"name":"Pim Rb","phone":"03 999 9041","address":"1 Rbtest Street"}]}';
  j2 := public.agent_directory_refresh(j); j := public.agent_directory_refresh(j);
  out := out || 'people nothing tells apart, in the very same batch sent again: each row finds its own: ' || ((j->>'same')::int = 2 and (select bool_and(j2->'outcomes'->g->'id' = j->'outcomes'->g->'id') from generate_series(0, 1) g) and not j ?| array['batch_ids', 'batch_key', 'seq']) || '; ';
  -- the email, then the phone, still tell two at one firm apart when the email is at two firms and something else changed as well
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Mo Rb","firm":"RbA"},{"name":"Mo Rb","firm":"RbA","email":"mo@example.com"},{"name":"Mo Rb","firm":"RbB","email":"mo@example.com"}]}');
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Mo Rb","firm":"RbA","email":"mo@example.com","address":"2 Rbtest Street"},{"name":"Mo Rb","firm":"RbA","address":"3 Rbtest Street"},{"name":"Mo Rb","firm":"RbB","email":"mo@example.com"}]}');
  out := out || 'at one firm the email tells two of a name apart: ' || (j2->'outcomes'->0->'id' = j->'outcomes'->1->'id' and j2->'outcomes'->1->'id' = j->'outcomes'->0->'id' and (j2->>'added')::int = 0) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Ned Rb","firm":"RbA","phone":"03 999 9011"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012"}]}');
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Ned Rb","firm":"RbA","phone":"(03) 999 9012","address":"2 Rbtest Street"},{"name":"Ned Rb","firm":"RbA","phone":"(03) 999 9011","address":"3 Rbtest Street"}]}');
  out := out || 'and so does the phone: ' || (j2->'outcomes'->0->'id' = j->'outcomes'->1->'id' and j2->'outcomes'->1->'id' = j->'outcomes'->0->'id' and (j2->>'added')::int = 0) || '; ';

  -- ── Tim's own people, and the day in the heading ──
  j := public.agent_directory_refresh(b || '{"source":"tim","full":false,"allow_fewer":false,"rows":[{"name":"Oz Rbown","firm":"Rbown Law","phone":"03 999 9021"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012","email":"ned@example.com"}]}');
  x := (j->'outcomes'->0->>'id')::uuid; lc := (j->'outcomes'->1->>'id')::uuid;
  out := out || 'someone Tim adds is his; one the register has stays the register''s: ' || ((select source = 'tim' from public.lawyers where id = x) and (select source = 'nzls' and email = 'ned@example.com' from public.lawyers where id = lc)) || '; ';
  out := out || 'the heading''s run is the last whole register, not the part list after it: ' || ((select d.is_full and d.source = 'nzls' from public.directory_runs d where d.id = (public.agent_directory('lawyers')->'last'->>'id')::uuid)
    and (public.agent_directory('agents')->'last'->>'is_full')::boolean) || '; ';
  j := public.agent_directory_refresh(b || '{"allow_fewer":false,"rows":[{"name":"Ned Rb","firm":"RbA","phone":"03 999 9011"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012"}]}');
  out := out || 'a whole register that doesn''t list him leaves him be, and he isn''t counted as missing: ' || ((j->>'gone')::int = 0 and (select gone_at is null and source = 'tim' from public.lawyers where id = x)) || '; ';
  select updated_at into t0 from public.lawyers where id = x;
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Oz Rbown","firm":"Rbown Law","phone":"03 999 9021"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9011"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012"}]}');
  out := out || 'once the register lists him, just as he was, he is the register''s, and his firm: ' || ((j->>'same')::int = 3 and (select l.source = 'nzls' and f.source = 'nzls' from public.lawyers l join public.law_firms f on f.id = l.firm_id where l.id = x)) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Ned Rb","firm":"RbA","phone":"03 999 9011"},{"name":"Ned Rb","firm":"RbA","phone":"03 999 9012"}]}');
  ok := (j->>'gone')::int = 1 and (select gone_at is not null from public.lawyers where id = x);
  j := public.agent_directory_refresh(b || '{"source":"tim","full":false,"rows":[{"name":"Oz Rbown"}]}');
  out := out || 'and can go off it like anyone; brought back by Tim he is Tim''s again: ' || (ok and (j->>'back')::int = 1 and (select source = 'tim' and gone_at is null from public.lawyers where id = x)) || '; ';

  -- ── offices: a corrected one, and two companies for one ──
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'gathered_on', td, 'full', true, 'allow_fewer', true);
  perform public.agent_directory_refresh(b || '{"source":"tim","full":false,"rows":[{"name":"Una Rbown","agency":"Rbown Realty","office":"Rbhill"}]}');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Rb","office":"Hill"},{"name":"K Rbk","agency":"Rc","office":"Hill"}]}');
  pa := (j->'outcomes'->0->>'id')::uuid; pb := (j->'outcomes'->1->>'id')::uuid; select p.agency_id into ag from public.licensees p where p.id = pa; select p.agency_id into fa from public.licensees p where p.id = pb;
  ok := (select gone_at is null and source = 'tim' from public.licensees where name = 'Una Rbown');
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Rb","office":"Hill"},{"name":"K Rbk","agency":"Rc","office":"Hill"},{"name":"Una Rbown","agency":"Rbown Realty","office":"Rbhill"}]}');
  out := out || 'an agent Tim adds is his until the register lists them: ' || (ok and (j->>'same')::int = 3 and (select p.source = 'rea' and a.source = 'rea' from public.licensees p join public.agencies a on a.id = p.agency_id where p.name = 'Una Rbown')) || '; ';
  perform public.agent_directory_correct('agency', ag, 'agency', '"Rc"'); perform public.agent_directory_correct('agency', ag, 'office', '""');
  begin j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Rc"},{"name":"K Rbk","agency":"Rc","office":"Hill"}]}'); e := ''; exception when others then e := sqlerrm; j := '{}'; end;
  out := out || 'an office Tim corrected to one that is there already is never made into it: Jo, sent as Rc with no office, stays where he is, and the office keeps the register''s own name: ' || (e = '' and coalesce((j->'outcomes'->0->>'id')::uuid = pa and (j->'outcomes'->1->>'id')::uuid = pb, false)
    and (select agency_id = ag from public.licensees where id = pa) and (select agency_id = fa from public.licensees where id = pb) and (select agency = 'Rb' and office = 'Hill' and gone_at is null from public.agencies where id = ag)) || '; ';
  -- the same, when the office it would become isn't in the batch
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Jo Rbjo","agency":"Rf","office":"Hill"}]}'); select p.agency_id into ag from public.licensees p where p.id = pa;
  perform public.agent_directory_correct('agency', ag, 'agency', '"Rc"'); perform public.agent_directory_correct('agency', ag, 'office', '""');
  begin j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Jo Rbjo","agency":"Rc"}]}'); e := ''; exception when others then e := sqlerrm; end;
  out := out || 'nor when only Jo is in the batch: ' || (e = '' and (select agency_id = ag from public.licensees where id = pa) and (select agency = 'Rf' and office = 'Hill' from public.agencies where id = ag)) || '; ';
  -- the same, with the other office new in the very same batch
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Rd","office":"Hill"}]}'); select p.agency_id into ag from public.licensees p where p.id = pa;
  perform public.agent_directory_correct('agency', ag, 'agency', '"Re"'); perform public.agent_directory_correct('agency', ag, 'office', '""');
  begin j := public.agent_directory_refresh(b || '{"rows":[{"name":"Jo Rbjo","agency":"Re"},{"name":"K Rbk","agency":"Re","office":"Hill"}]}'); e := ''; exception when others then e := sqlerrm; j := '{}'; end;
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"K Rbk","agency":"Re","office":"Hill"},{"name":"Jo Rbjo","agency":"Re"}]}');
  out := out || 'nor into one new in the same batch; and again, the other way round, nothing moves: ' || (e = '' and (j2->>'same')::int = 2 and (j2->'places'->>'added')::int + (j2->'places'->>'changed')::int = 0) || '; ';
  -- an office's agency and office names come only from the rows that name it, never from a row with no office
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Ann Rbn","agency":"Rb Realty","office":"Vale"},{"name":"Bea Rbn","agency":"Rb Realty","office":"Vale"},{"name":"Cy Rbn","agency":"Rb Realty","office":"Hill"}]}');
  pa := (j->'outcomes'->0->>'id')::uuid; pb := (j->'outcomes'->1->>'id')::uuid; x := (j->'outcomes'->2->>'id')::uuid; select p.agency_id into ag from public.licensees p where p.id = pa; select p.agency_id into fa from public.licensees p where p.id = x;
  perform public.agent_directory_correct('agency', ag, 'agency', '"Rb Homes"'); perform public.agent_directory_correct('agency', ag, 'office', '"Hill"');
  rows_ := '[{"name":"Ann Rbn","agency":"Rb Realty","company":"Rbco Limited"},{"name":"Bea Rbn","agency":"Rb Homes","office":"Hill"},{"name":"Cy Rbn","agency":"Rb Realty","office":"Hill"}]';
  begin j := public.agent_directory_refresh(b || jsonb_build_object('rows', rows_)); e := ''; exception when others then e := sqlerrm; j := '{}'; end;
  out := out || 'agency and office corrected together, and a row with no office: each office keeps its own name, and the row counts for the company only: ' || (e = '' and (select agency_id = ag from public.licensees where id = pa) and (select agency_id = ag from public.licensees where id = pb) and (select agency_id = fa from public.licensees where id = x)
    and (select agency = 'Rb Homes' and office = 'Hill' and company = 'Rbco Limited' from public.agencies where id = ag) and (select agency = 'Rb Realty' and office = 'Hill' and company = '' from public.agencies where id = fa)) || '; ';
  j := public.agent_directory_refresh(b || jsonb_build_object('rows', jsonb_build_array(rows_->2, rows_->0, rows_->1)));
  out := out || 'and again, in another order, nobody and no office moves: ' || ((j->>'same')::int = 3 and (j->'places'->>'same')::int = 2 and (j->'places'->>'gone')::int + (j->'places'->>'added')::int = 0) || '; ';
  -- someone with no office given stays where they are while the office is that agency's by either name, whatever the order of the rows
  ok := true;
  for n in 0..1 loop
    j := public.agent_directory_refresh(b || jsonb_build_object('rows', jsonb_build_array(jsonb_build_object('name', 'Ann Rbn' || n, 'agency', 'Rbs Realty' || n, 'office', 'Vale'), jsonb_build_object('name', 'Bea Rbn' || n, 'agency', 'Rbs Realty' || n, 'office', 'Vale'))));
    pa := (j->'outcomes'->0->>'id')::uuid; select p.agency_id into ag from public.licensees p where p.id = pa; perform public.agent_directory_correct('agency', ag, 'agency', to_jsonb('Rbs Homes' || n));
    rows_ := jsonb_build_array(jsonb_build_object('name', 'Bea Rbn' || n, 'agency', 'Rbs Homes' || n, 'office', 'Vale'), jsonb_build_object('name', 'Ann Rbn' || n, 'agency', 'Rbs Realty' || n));
    j := public.agent_directory_refresh(b || jsonb_build_object('rows', case n when 0 then rows_ else jsonb_build_array(rows_->1, rows_->0) end));
    ok := ok and (j->>'added')::int = 0 and (j->'places'->>'added')::int = 0 and (select agency_id = ag from public.licensees where id = pa) and (select agency = 'Rbs Homes' || n from public.agencies where id = ag);
    foreach j2 in array array[rows_, rows_, jsonb_build_array(rows_->1, rows_->0)] loop
      j := public.agent_directory_refresh(b || jsonb_build_object('rows', j2)); ok := ok and (j->>'same')::int = 2 and (j->'places'->>'same')::int = 1 and (j->'places'->>'added')::int + (j->'places'->>'gone')::int = 0 and (select agency_id = ag from public.licensees where id = pa);
    end loop;
  end loop;
  out := out || 'a row with no office leaves them at the office now under Tim''s name for it, in either order, and the same batch again moves nobody: ' || ok || '; ';
  -- someone new with no office: that agency's one office, by either name; with two, an office with no name; never one just renamed away from it
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Deb Rbn","agency":"Rbs Homes1"},{"name":"Eli Rbn","agency":"Rbnone"},{"name":"Fay Rbn","agency":"RBNONE"}]}');
  ok := (j->>'added')::int = 3 and (j->'places'->>'added')::int = 1 and (select agency_id = ag from public.licensees where name = 'Deb Rbn') and (select count(distinct agency_id) = 1 from public.licensees where name in ('Eli Rbn', 'Fay Rbn'));
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Gus Rbn","agency":"Rbn","office":"Hill"},{"name":"Hal Rbn","agency":"Rbn","office":"Vale"}]}'); select agency_id into ag from public.licensees where name = 'Gus Rbn';
  perform public.agent_directory_correct('agency', ag, 'agency', '"Rbnn"');
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Gus Rbn","agency":"Rbnn","office":"Hill"},{"name":"Ida Rbn","agency":"Rbn"},{"name":"Jan Rbn","agency":"Rbn"}]}');
  out := out || 'someone new with no office joins that agency''s one office, else one with no name: ' || (ok and (j->'places'->>'added')::int = 0 and (select bool_and(a.agency = 'Rbn' and a.office = 'Vale') and count(*) = 2 from public.licensees p join public.agencies a on a.id = p.agency_id where p.name in ('Ida Rbn', 'Jan Rbn'))) || '; ';
  -- the last batch again, when a record it filed is no longer there: nothing is said of a record that isn't
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Kay Rbn","agency":"Rbk","office":"Hill"},{"name":"Lil Rbn","agency":"Rbk","office":"Hill"}]}'); x := (j->'outcomes'->0->>'id')::uuid; pb := (j->'outcomes'->1->>'id')::uuid;
  delete from public.licensees where id = x;
  j := public.agent_directory_refresh(b || '{"full":false,"rows":[{"name":"Kay Rbn","agency":"Rbk","office":"Hill"},{"name":"Lil Rbn","agency":"Rbk","office":"Hill"}]}');
  ok := (j->>'added')::int = 1 and (j->>'same')::int = 1 and (j->>'changed')::int = 0 and j->'outcomes'->0->>'outcome' = 'added' and (select count(*) = 1 from public.licensees where id = (j->'outcomes'->0->>'id')::uuid and name = 'Kay Rbn') and (j->'outcomes'->1->>'id')::uuid = pb;
  j2 := b || '{"list":"lawyers","source":"nzls","full":false,"rows":[{"name":"Kay Rblaw","firm":"Rbk Law","email":"kay@example.com"}]}'; j := public.agent_directory_refresh(j2); x := (j->'outcomes'->0->>'id')::uuid; update public.lawyers set name = 'Kay Rbold' where id = x;
  delete from public.lawyers where id = x; insert into public.lawyers (name, email, source, first_seen, last_seen) values ('Kay Rblaw', 'kay@example.com', 'nzls', td, td) returning id into x;
  j := public.agent_directory_refresh(j2);
  out := out || 'the last batch again, a record it filed gone from the tables: that row is matched afresh, and says what it did: ' || (ok and (j->'outcomes'->0->>'id')::uuid = x and j->'outcomes'->0->>'outcome' = 'changed' and (select count(*) = 1 from public.lawyers where name = 'Kay Rblaw')) || '; ';
  -- an agency of signs only, with a bar in it, is one office however often it is read
  begin perform public.agent_directory_refresh(b || '{"rows":[{"name":"Vi Rbv","agency":"|","office":"|"}]}'); j := public.agent_directory_refresh(b || '{"rows":[{"name":"Vi Rbv","agency":"|","office":"|"}]}'); e := ''; exception when others then e := sqlerrm; end;
  out := out || 'an agency named only in signs is one office: ' || (e = '' and (j->>'same')::int = 1 and (j->'places'->>'same')::int = 1) || '; ';
  rows_ := '[{"name":"Wa Rbw","agency":"Rbw","office":"Hill","company":"Rbzed Limited"},{"name":"Wb Rbw","agency":"Rbw","office":"Hill","company":"Rbacme Limited"},{"name":"Wc Rbw","agency":"Rbw","office":"Hill","company":"RBZED Ltd"},
    {"name":"Wd Rbw","agency":"Rbw","office":"Vale","company":"Rbb Limited"},{"name":"We Rbw","agency":"Rbw","office":"Vale","company":"Rba Limited"},{"name":"Wf Rbw","agency":"Rbw","office":"Rise","company":"Rba Limited"},{"name":"Wg Rbw","agency":"Rbw","office":"Rise","company":"RBA LTD"}]';
  j := public.agent_directory_refresh(b || jsonb_build_object('rows', rows_));
  j2 := public.agent_directory_refresh(b || jsonb_build_object('rows', (select jsonb_agg(q.x order by q.o desc) from jsonb_array_elements(rows_) with ordinality q(x, o))));
  out := out || 'two companies for one office: the one most rows name, then the first by name, whatever the order: ' || ((select string_agg(office || '=' || company, ',' order by office) = 'Hill=RBZED Ltd,Rise=RBA LTD,Vale=Rba Limited' from public.agencies where agency = 'Rbw')
    and (j2->>'same')::int = 7 and (j2->'places'->>'same')::int = 3) || '; and the run names the office, "Ltd" and "Limited" being one: ' || (jsonb_array_length(j->'notes') = 2 and j->'notes'->0->>'name' = 'Rbw, Hill' and j->'notes'->0->'n' = 'null'
    and j->'notes'->0->>'note' = 'the rows for this office name 2 licensed companies (RBZED Ltd; Rbacme Limited): "RBZED Ltd" was used' and j->'notes'->1->>'name' = 'Rbw, Vale' and jsonb_array_length(j2->'notes') = 2) || '; ';
  j := public.agent_directory_refresh(b || '{"rows":[{"name":"Xi Rbx","agency":"Rbx","office":"Hill","licence_number":"99900051"}]}');
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Xi Rbx","agency":"Rbx","office":"Hill","licence_number":"99900052"}]}');
  ok := (j2->'outcomes'->0->'id' = j->'outcomes'->0->'id') and jsonb_array_length(j2->'notes') = 1 and j2->'notes'->0->>'note' = 'the same name at the same office, now with another licence number: taken as the same person';
  j2 := public.agent_directory_refresh(b || '{"rows":[{"name":"Xi Rbx","agency":"Rbx","office":"Hill","licence_number":"99900052"}]}');
  out := out || 'the same name at the same office with another licence number is said, once: ' || (ok and jsonb_array_length(j2->'notes') = 0) || '; ';
  n := 0;
  foreach e in array array['agents', 'lawyers'] loop begin perform public.agent_directory_refresh(b || jsonb_build_object('list', e, 'source', 'tim', 'full', false, 'rows', (select jsonb_agg(jsonb_build_object('name', 'Rbover ' || g)) from generate_series(1, 2001) g)));
    exception when others then if sqlerrm = 'At most 2,000 rows in one batch' then n := n + 1; end if; end; end loop;
  out := out || 'two thousand rows at most: ' || (n = 2) || '; ';

  -- ── a register's worth, and its time ──
  t0 := clock_timestamp();
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'gathered_on', td, 'full', true, 'allow_fewer', true, 'rows', (select jsonb_agg(jsonb_build_object('name', 'Rbmany Person' || g, 'agency', 'Rbmany ' || g % 60, 'office', 'Rboffice ' || g % 7,
    'company', 'Rbmany Limited', 'licence_number', (99910000 + g)::text)) from generate_series(1, 1500) g));
  j := public.agent_directory_refresh(b); ms := extract(epoch from clock_timestamp() - t0) * 1000; t0 := clock_timestamp();
  j2 := public.agent_directory_refresh(b); n := extract(epoch from clock_timestamp() - t0) * 1000;
  out := out || '1,500 agents load, and load again with nothing changed: ' || ((j->>'added')::int = 1500 and (j2->>'same')::int = 1500 and (j2->>'gone')::int = 0) || '; each inside 4 seconds (the site''s own limit is 8): ' || (ms < 4000 and n < 4000) || '; ';
  t0 := clock_timestamp(); j := public.agent_directory('agents', 'person77 rboffice'); n := extract(epoch from clock_timestamp() - t0) * 1000;
  out := out || 'and a search of them inside a second: ' || ((j->>'total')::int = 11 and n < 1000) || '; ';
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'gathered_on', td, 'full', true, 'allow_fewer', true, 'rows', (select jsonb_agg(jsonb_build_object('name', 'Rbmany Person' || g, 'firm', 'Rbmany Law ' || g % 90, 'areas', jsonb_build_array('Property'),
    'firm_phone', '03 999 9' || g % 90, 'email', 'rb' || g || '@example.com')) from generate_series(1, 700) g));
  t0 := clock_timestamp(); j := public.agent_directory_refresh(b); ms := extract(epoch from clock_timestamp() - t0) * 1000; t0 := clock_timestamp();
  j2 := public.agent_directory_refresh(b); n := extract(epoch from clock_timestamp() - t0) * 1000;
  out := out || '700 lawyers the same: ' || ((j->>'added')::int = 700 and (j->'places'->>'added')::int = 90 and (j2->>'same')::int = 700 and ms < 4000 and n < 4000) || '; ';
  -- two people told apart only by their office, or by their phone, sent the other way round: still nobody moves
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'agents', 'source', 'rea', 'gathered_on', td, 'full', false, 'rows', '[{"name":"Rbtwin Agent","agency":"Rbtwin Co","office":"Rbhill","licence_number":"99977001"},
    {"name":"Rbtwin Agent","agency":"Rbtwin Co","office":"Rbvale","licence_number":"99977001"}]'::jsonb);
  j := public.agent_directory_refresh(b); j2 := public.agent_directory_refresh(b || jsonb_build_object('rows', jsonb_build_array(b->'rows'->1, b->'rows'->0)));
  ok := (j->>'added')::int = 2 and (j2->>'same')::int = 2 and j->'outcomes'->0->'id' = j2->'outcomes'->1->'id';
  b := jsonb_build_object('format', 'mre.directory/1', 'list', 'lawyers', 'source', 'nzls', 'gathered_on', td, 'full', false, 'rows', '[{"name":"Rbtwin Lawyer","firm":"Rbtwin Law","email":"rbtwin@example.com","phone":"03 999 7001"},
    {"name":"Rbtwin Lawyer","firm":"Rbtwin Law","email":"rbtwin@example.com","phone":"03 999 7002"}]'::jsonb);
  j := public.agent_directory_refresh(b); j2 := public.agent_directory_refresh(b || jsonb_build_object('rows', jsonb_build_array(b->'rows'->1, b->'rows'->0)));
  out := out || 'two people alike but for the office or the phone, sent the other way round, stay themselves: ' || (ok and (j->>'added')::int = 2 and (j2->>'same')::int = 2 and j->'outcomes'->0->'id' = j2->'outcomes'->1->'id') || '; ';
  select md5(coalesce(string_agg(to_jsonb(a)::text, ',' order by to_jsonb(a)::text), '')) into ag_after from public.agents a;
  out := out || 'who may sign in is untouched: ' || (ag_before = ag_after) || '; ';

  -- ── as the site reaches it: signed in, never straight at the tables ──
  set local role authenticated;
  begin select count(*) into n from public.lawyers; exception when others then n := -1; end;
  out := out || 'Tim, signed in, can read the lists: ' || (n > 700) || '; ';
  ok := true;
  foreach e in array tabs loop
    begin execute format('update public.%I set id = id where false', e); ok := false; exception when insufficient_privilege then null; end;
    begin execute format('delete from public.%I where false', e); ok := false; exception when insufficient_privilege then null; end;
    begin execute format('insert into public.%I default values', e); ok := false; exception when insufficient_privilege then null; end;
  end loop;
  out := out || 'and even he can''t write to a table directly: ' || ok || '; ';
  begin perform 1 from public.directory_lawyers_read(); ok := false; exception when insufficient_privilege then ok := true; end;
  out := out || 'nor call the internal reader: ' || ok || '; ';
  perform set_config('request.jwt.claims', stranger, true); n := 0;
  foreach e in array tabs loop execute format('select count(*) from public.%I', e) into ms; n := n + ms; end loop;
  out := out || 'a vendor signed in reads nothing: ' || (n = 0) || '; ';
  reset role; set local role anon; n := 0;
  foreach e in array tabs loop begin execute format('select 1 from public.%I', e); exception when insufficient_privilege then n := n + 1; end; end loop;
  begin perform public.agent_directory('lawyers'); exception when insufficient_privilege then n := n + 1; end;
  out := out || 'nobody signed in reaches nothing: ' || (n = 7) || '; ';
  reset role;

  n := (length(out) - length(replace(out, ': false', ''))) / length(': false');
  if out is null then out := 'A CHECK CAME BACK EMPTY'; n := 1; end if;
  raise exception 'ROLLBACK % %', case when n = 0 then 'all checks passed. ' else n || ' CHECKS FAILED. ' end, out;
end $t$;
