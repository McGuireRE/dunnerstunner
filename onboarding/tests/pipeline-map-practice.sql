-- Rollback test for migration 082 (the pipeline on a map, suburbs, What's nearby, LockedOn). Run with
-- onboarding/tests/pipeline-map-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. Nothing is kept: no table, index, function, trigger, secret or row.
-- Each check ends "true" when it is right; "false", or words in CAPITALS, mean something was wrong; the first line counts them.
-- Needs 081 applied first. Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as
-- on the local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the
-- block (names Rbsomething, emails at example.com, addresses "9nnn Rbmap Street, Rbvale", numbers 021 000 00xx), all undone by the final
-- raise. Nothing is emailed or texted, and nothing calls LockedOn or LINZ. It prints true or false only: never a name, number, address, email
-- or secret from a real row.
do $t$
declare out text := ''; j jsonb; j2 jsonb; x text; y text; n int; fnn text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-pm-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  tims text[] := array['agent_pipeline', 'agent_map_point', 'agent_lockedon', 'agent_lockedon_check', 'agent_lockedon_import', 'agent_lockedon_undo', 'agent_lockedon_settle'];
  inner_ text[] := array['map_key', 'map_key_street', 'map_point_put', 'map_point_json', 'map_point_from_lookup', 'lockedon_never', 'lockedon_text', 'lockedon_word_stage', 'lockedon_name', 'lockedon_just_made', 'lockedon_homes', 'lockedon_person_is', 'lockedon_no_contact',
    'lockedon_person_fill', 'lockedon_person_make', 'lockedon_lead_person', 'lockedon_property_put', 'lockedon_take', 'lockedon_run', 'lockedon_touched'];
  fns_before text; trg_before text; pol_before text; sig_before text; before_ jsonb := '{}'; t text; sec text;
  p1 uuid; p2 uuid; p3 uuid; p4 uuid; p5 uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; ag uuid; run_ uuid; rid uuid; rid2 uuid; req jsonb; words jsonb := '{"prospect":"lead","appraised":"appr","signed up":"list","old":"out","sold":"lead"}';
  counts_before jsonb; said timestamptz := now() - interval '1 day';
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)); end if;
  if to_regprocedure('public.agent_people_cards()') is null then raise exception 'STOPPED: 081 is not here, so 082 was not run'; end if;
  if to_regclass('public.map_points') is not null then raise exception 'STOPPED: 082 is already applied here'; end if;

  -- ── before 082 ──
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  foreach t in array array['properties', 'leads', 'crm_contacts', 'crm_contact_methods', 'crm_property_links', 'council_lookups', 'property_timelines', 'agreements', 'signatures', 'person_links'] loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x; before_ := before_ || jsonb_build_object(t, x);
  end loop;

  execute $mig$create function public.map_key(p_address text) returns text language plpgsql immutable set search_path = public as $$
declare p jsonb := public.appraisal_addr_parts(public.sales_addr_fold(p_address));
begin
  if coalesce(p->>'num', '') = '' or coalesce(p->>'street', '') = '' then return null; end if;
  return left((p->>'num') || ' ' || (p->>'toks'), 300);
end $$;
comment on function public.map_key(text) is '082: one home''s key, from the portal''s own address matching: the same words as sales_prop_key, and an address written without a comma has one too.';
create function public.map_key_street(p_address text) returns text language plpgsql immutable set search_path = public as $$
declare p jsonb := public.appraisal_addr_parts(public.sales_addr_fold(p_address));
begin
  if coalesce(p->>'num', '') = '' or coalesce(p->>'street', '') = '' then return null; end if;
  return left((p->>'num') || ' ' || (p->>'street'), 300);
end $$;

create table public.map_points (
  addr_key text primary key check (length(addr_key) between 3 and 300),
  address text not null check (length(address) <= 300),
  state text not null check (state in ('found', 'check', 'none')),
  lon double precision check (lon between 165 and 180),
  lat double precision check (lat between -48 and -34),
  came_from text not null check (came_from in ('lookup', 'finder', 'hand')),
  matched text not null default '' check (length(matched) <= 300),
  options jsonb not null default '[]'::jsonb check (jsonb_typeof(options) = 'array' and jsonb_array_length(options) <= 12),
  looked_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((state = 'found') = (lon is not null and lat is not null)),
  check (came_from <> 'hand' or state = 'found')
);
comment on table public.map_points is '082: where an address is, one row per address (map_key). lon and lat in wkid 4326. came_from: lookup (the property lookup kept it), finder (asked for the map), hand (Tim''s pin, never overwritten). state check: the finder was not sure, and options are what it offered.';
alter table public.map_points enable row level security;
create policy "map_points_agent_read" on public.map_points for select to authenticated using (public.is_agent());
revoke all on public.map_points from public, anon, authenticated;
grant select on public.map_points to authenticated;
create trigger touch_map_points before update on public.map_points for each row execute function public.touch_updated();

create function public.map_point_put(p_address text, p_state text, p_lon double precision, p_lat double precision, p_from text, p_matched text, p_options jsonb)
returns public.map_points language plpgsql security definer set search_path = public as $$
declare k text := public.map_key(p_address); r public.map_points;
begin
  if k is null then return null; end if;
  insert into public.map_points as m (addr_key, address, state, lon, lat, came_from, matched, options)
  values (k, left(public.lead_addr(p_address), 300), p_state, case when p_state = 'found' then p_lon end, case when p_state = 'found' then p_lat end, p_from,
          left(coalesce(p_matched, ''), 300), case when p_state = 'check' then coalesce(p_options, '[]'::jsonb) else '[]'::jsonb end)
  on conflict (addr_key) do update set address = excluded.address, state = excluded.state, lon = excluded.lon, lat = excluded.lat, came_from = excluded.came_from,
      matched = excluded.matched, options = excluded.options, looked_at = now()
    where excluded.came_from = 'hand' or (m.came_from <> 'hand' and (excluded.state = 'found' or m.state <> 'found'))
  returning * into r;
  if r.addr_key is null then select * into r from public.map_points where addr_key = k; end if;
  return r;
end $$;

create function public.map_point_from_lookup() returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    if new.status = 'ok' and new.result->'point'->>'wkid' = '4326' and jsonb_typeof(new.result->'point'->'x') = 'number' and jsonb_typeof(new.result->'point'->'y') = 'number'
       and (new.result->'point'->>'x')::double precision between 165 and 180 and (new.result->'point'->>'y')::double precision between -48 and -34 then
      perform public.map_point_put(new.asked, 'found', (new.result->'point'->>'x')::double precision, (new.result->'point'->>'y')::double precision, 'lookup', new.matched_address, null);
    end if;
  exception when others then
    insert into public.shared_record_log (what, detail) values ('map_point_from_lookup', jsonb_build_object('lookup', new.id, 'error', sqlerrm));
  end;
  return null;
end $$;
create trigger map_point_from_lookup after insert on public.council_lookups for each row execute function public.map_point_from_lookup();

insert into public.map_points (addr_key, address, state, lon, lat, came_from, matched, looked_at)
select distinct on (q.k) q.k, left(public.lead_addr(q.asked), 300), 'found', q.x, q.y, 'lookup', left(coalesce(q.matched_address, ''), 300), q.created_at
  from (select public.map_key(c.asked) k, c.asked, c.matched_address, c.created_at, c.id, (c.result->'point'->>'x')::double precision x, (c.result->'point'->>'y')::double precision y
          from public.council_lookups c
         where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and jsonb_typeof(c.result->'point'->'x') = 'number' and jsonb_typeof(c.result->'point'->'y') = 'number') q
 where q.k is not null and q.x between 165 and 180 and q.y between -48 and -34
 order by q.k, q.created_at desc, q.id;

create function public.agent_map_point(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare k text; st text; lo double precision; la double precision; fr text; op jsonb := '[]'::jsonb; r public.map_points;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  k := public.map_key(p->>'address');
  if k is null or length(public.lead_addr(p->>'address')) > 300 then raise exception 'That address needs a street number and a street'; end if;
  if coalesce(public.contact_bool(p, 'forget'), false) then
    delete from public.map_points where addr_key = k;
    return jsonb_build_object('key', k, 'forgotten', true);
  end if;
  st := coalesce(p->>'state', 'found'); fr := coalesce(p->>'from', 'finder');
  if st not in ('found', 'check', 'none') or fr not in ('finder', 'hand') then raise exception 'Nothing to save'; end if;
  if st = 'found' then
    if jsonb_typeof(p->'lon') is distinct from 'number' or jsonb_typeof(p->'lat') is distinct from 'number' then raise exception 'That spot has no place on the map'; end if;
    lo := (p->>'lon')::double precision; la := (p->>'lat')::double precision;
    if lo not between 165 and 180 or la not between -48 and -34 then raise exception 'That spot is not in New Zealand'; end if;
  elsif fr = 'hand' then raise exception 'Nothing to save'; end if;
  if st = 'check' and jsonb_typeof(p->'options') = 'array' then
    select coalesce(jsonb_agg(jsonb_build_object('index', q.i, 'label', left(q.l, 200), 'finder', left(q.f, 10)) order by q.o), '[]'::jsonb) into op
      from (select (x->>'index')::int i, x->>'label' l, coalesce(x->>'finder', '') f, o from jsonb_array_elements(p->'options') with ordinality as z(x, o)
             where jsonb_typeof(x) = 'object' and coalesce(x->>'index', '') ~ '^[0-9]{1,3}$' and coalesce(x->>'label', '') <> '' and o <= 12) q;
  end if;
  r := public.map_point_put(p->>'address', st, lo, la, fr, p->>'matched', op);
  return public.map_point_json(r);
end $$;
create function public.map_point_json(r public.map_points) returns jsonb language sql immutable set search_path = public as $$
  select case when r.addr_key is null then null else jsonb_build_object('key', r.addr_key, 'address', r.address, 'state', r.state, 'lon', r.lon, 'lat', r.lat, 'from', r.came_from, 'matched', r.matched, 'options', r.options, 'looked_at', r.looked_at) end
$$;

create table public.lockedon_records (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('property', 'client', 'inspection')),
  lockedon_id text not null check (length(lockedon_id) between 1 and 200),
  fields jsonb not null default '{}'::jsonb check (jsonb_typeof(fields) = 'object' and length(fields::text) <= 6000),
  status text not null default '' check (length(status) <= 100),
  stage text check (stage in ('lead', 'appr', 'list', 'out')),
  said_at timestamptz not null,
  state text not null check (state in ('new', 'matched', 'added', 'check', 'out')),
  reason text not null default '' check (length(reason) <= 400),
  asks jsonb not null default '[]'::jsonb check (jsonb_typeof(asks) = 'array'),
  property_id uuid references public.properties(id) on delete set null,
  lead_id uuid references public.leads(id) on delete set null,
  contact_id uuid references public.crm_contacts(id) on delete set null,
  came text not null check (came in ('file', 'feed')),
  digest text not null default '',
  run_id uuid,
  made jsonb not null default '{}'::jsonb check (jsonb_typeof(made) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (kind, lockedon_id)
);
comment on table public.lockedon_records is '082: what LockedOn has told the portal, one row per LockedOn id and kind. fields: the few used; a name, email or number is here only while state is check. stage: Tim''s choice for LockedOn''s own status word (lead, appr, list) or out. made: what this row made or filled, for Undo.';
create index lockedon_records_lead on public.lockedon_records (lead_id) where lead_id is not null;
create index lockedon_records_property on public.lockedon_records (property_id) where property_id is not null;
create index lockedon_records_contact on public.lockedon_records (contact_id) where contact_id is not null;
create index lockedon_records_run on public.lockedon_records (run_id) where run_id is not null;
create index lockedon_records_check on public.lockedon_records (state) where state = 'check';
create index crm_contacts_lockedon_client on public.crm_contacts (lockedon_client_id) where lockedon_client_id is not null;
alter table public.lockedon_records enable row level security;
create policy "lockedon_records_agent_read" on public.lockedon_records for select to authenticated using (public.is_agent());
revoke all on public.lockedon_records from public, anon, authenticated;
grant select on public.lockedon_records to authenticated;
create trigger touch_lockedon_records before update on public.lockedon_records for each row execute function public.touch_updated();

create function public.lockedon_never(p_status text) returns boolean language sql immutable set search_path = public as $$
  select regexp_replace(lower(coalesce(p_status, '')), '(not yet|not|never|pre)[ -]+(sold|settled|live|on the market|for sale|unconditional)', '', 'g')
    ~ '\m(sold|settled|live|for sale|on the market|under offer|under contract|unconditional|conditional)\M'
$$;
create function public.lockedon_text(r jsonb, k text, n int) returns text language sql immutable set search_path = public as $$
  select left(btrim(regexp_replace(coalesce(case when jsonb_typeof(r->k) in ('string', 'number') then r->>k end, ''), '[[:cntrl:][:space:]]+', ' ', 'g')), n)
$$;
create function public.lockedon_word_stage(p_status text) returns text language sql stable set search_path = public as $$
  select x.stage from public.lockedon_records x where x.kind = 'property' and x.stage is not null and lower(x.status) = lower(btrim(coalesce(p_status, ''))) order by x.updated_at desc, x.id limit 1
$$;
create function public.lockedon_name(p_contact uuid) returns text language sql stable set search_path = public as $$
  select coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, 'Name not known') from public.crm_contacts c where c.id = p_contact
$$;

create function public.lockedon_homes() returns jsonb language sql stable set search_path = public as $$
  with h as materialized (select p.id, public.map_key(p.address) k, public.map_key_street(p.address) s from public.properties p where p.address <> '')
  select jsonb_build_object('k', (select coalesce(jsonb_object_agg(q.k, q.i), '{}'::jsonb) from (select h.k, jsonb_agg(h.id) i from h where h.k is not null group by h.k) q),
                            's', (select coalesce(jsonb_object_agg(q.s, q.i), '{}'::jsonb) from (select h.s, jsonb_agg(h.id) i from h where h.s is not null group by h.s) q))
$$;

create function public.lockedon_person_is(r jsonb, p_lead uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare nm text := public.lockedon_text(r, 'name', 200); em text := lower(public.lockedon_text(r, 'email', 200)); ph text := public.crm_norm_value('mobile', public.lockedon_text(r, 'phone', 40));
  cl text := public.lockedon_text(r, 'client_id', 200); ch text := coalesce(r->'choices'->>'person', ''); e uuid[]; h uuid[]; f uuid[]; s uuid[]; one uuid; by_ text;
begin
  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then em := ''; end if;
  if length(regexp_replace(ph, '[^0-9]', '', 'g')) < 7 then ph := ''; end if;
  if ch = 'none' then return '{"is":"none"}'; end if;
  if ch = 'new' then return case when nm = '' and em = '' and ph = '' then '{"is":"none"}' else '{"is":"new"}' end; end if;
  if ch <> '' then
    select c.id into one from public.crm_contacts c where c.id::text = ch and c.archived_at is null;
    if one is null then return jsonb_build_object('is', 'check', 'why', 'That person is not on record now', 'options', '[]'::jsonb); end if;
    return jsonb_build_object('is', 'known', 'id', one, 'by', 'tim');
  end if;
  if nm = '' and em = '' and ph = '' and cl = '' then return '{"is":"none"}'; end if;
  if cl <> '' then
    s := array(select c.id from public.crm_contacts c where c.lockedon_client_id = cl and c.archived_at is null order by c.created_at, c.id);
    if cardinality(s) > 1 then return jsonb_build_object('is', 'check', 'why', 'More than one person here has this LockedOn number', 'options', to_jsonb(s)); end if;
    if cardinality(s) = 1 then
      if nm <> '' and not public.person_name_fits(s[1], nm, true) then return jsonb_build_object('is', 'check', 'why', 'LockedOn has another name for ' || public.lockedon_name(s[1]), 'options', to_jsonb(s)); end if;
      return jsonb_build_object('is', 'known', 'id', s[1], 'by', 'record');
    end if;
  end if;
  if nm = '' and em = '' and ph = '' then return '{"is":"none"}'; end if;
  if public.person_joint(nm) then return jsonb_build_object('is', 'check', 'why', 'This looks like more than one person', 'options', '[]'::jsonb); end if;
  e := array(select distinct m.contact_id from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where em <> '' and m.kind = 'email' and m.value_norm = em and c.archived_at is null);
  h := array(select distinct m.contact_id from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where ph <> '' and m.kind in ('mobile', 'phone') and m.value_norm = ph and c.archived_at is null);
  if cardinality(e) = 0 and cardinality(h) = 0 then
    f := array(select distinct m.contact_id from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where c.archived_at is not null and ((em <> '' and m.kind = 'email' and m.value_norm = em) or (ph <> '' and m.kind in ('mobile', 'phone') and m.value_norm = ph)));
    if cardinality(f) > 0 then return jsonb_build_object('is', 'check', 'why', 'You archived ' || public.lockedon_name(f[1]) || ', who has this email or number', 'options', '[]'::jsonb); end if;
  end if;
  if nm <> '' then
    f := array(select c.id from public.crm_contacts c where c.id = any (case when cardinality(e) > 0 then e else h end) and coalesce(nullif(c.legal_name, ''), nullif(c.display_name, ''), nullif(c.preferred_name, '')) is not null
      and position('@' in coalesce(nullif(c.legal_name, ''), nullif(c.display_name, ''), c.preferred_name)) = 0 and public.person_name_fits(c.id, nm, true));
    by_ := case when cardinality(e) > 0 then 'email' else 'record' end;
    if cardinality(f) = 1 and cardinality(case when cardinality(e) > 0 then e else h end) = 1 then
      if cl <> '' and exists (select 1 from public.crm_contacts c where c.id = f[1] and c.lockedon_client_id is not null and c.lockedon_client_id <> cl) then
        return jsonb_build_object('is', 'check', 'why', public.lockedon_name(f[1]) || ' already has another LockedOn number', 'options', to_jsonb(f)); end if;
      return jsonb_build_object('is', 'known', 'id', f[1], 'by', by_);
    end if;
  end if;
  if cardinality(e) + cardinality(h) > 0 then
    s := array(select distinct u from unnest(e || h) u);
    return jsonb_build_object('is', 'check', 'options', to_jsonb(s), 'why', case when cardinality(e) > 1 then 'More than one person here has this email' when cardinality(e) = 0 and cardinality(h) > 1 then 'More than one person here has this number'
      when nm = '' then 'LockedOn gives no name, and the email or number is ' || public.lockedon_name(s[1]) || '''s' else 'Same ' || case when cardinality(e) > 0 then 'email' else 'number' end || ' as ' || public.lockedon_name(s[1]) || ', and the names do not match' end);
  end if;
  if nm <> '' then
    s := array(select c.id from public.lead_people lp join public.crm_contacts c on c.id = lp.contact_id where lp.lead_id = p_lead and c.archived_at is null and public.norm_name(nm) in (public.norm_name(c.display_name), public.norm_name(c.legal_name)));
    if cardinality(s) = 1 then return jsonb_build_object('is', 'known', 'id', s[1], 'by', 'name'); end if;
    s := array(select c.id from public.crm_contacts c where c.archived_at is null and position(regexp_replace(public.norm_name(nm), '^.* ', '') in lower(concat_ws(' ', c.display_name, c.legal_name, c.preferred_name))) > 0 and (public.norm_name(nm) in (public.norm_name(c.display_name), public.norm_name(c.legal_name), public.norm_name(c.preferred_name))
      or public.person_short_same(coalesce(nullif(c.legal_name, ''), c.display_name), nm)) order by c.created_at, c.id limit 6);
    if cardinality(s) > 0 then return jsonb_build_object('is', 'check', 'why', 'Same name as ' || public.lockedon_name(s[1]) || ', and only the name', 'options', to_jsonb(s)); end if;
  end if;
  return '{"is":"new"}';
end $$;

create function public.lockedon_just_made(p_contact uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.crm_contacts c where c.id = p_contact and c.lead_source = 'lockedon' and c.created_at = now())
$$;

create function public.lockedon_no_contact(p_contact uuid) returns boolean language plpgsql security definer set search_path = public as $$
declare b jsonb; a jsonb; did boolean := false;
begin
  if not exists (select 1 from public.crm_contacts c where c.id = p_contact and (c.marketing_consent <> 'opted_out' or c.status in ('active', 'inactive')
       or exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is null))) then return false; end if;
  perform public.contact_take(p_contact, false);
  b := public.contact_change_state(p_contact, 'consent', null);
  update public.crm_contacts c set status = case when c.status in ('active', 'inactive') then 'do_not_contact' else c.status end,
      consent_source = case when c.marketing_consent = 'opted_out' then c.consent_source else 'LockedOn: do not contact' end,
      consent_at = case when c.marketing_consent = 'opted_out' then c.consent_at else now() end, marketing_consent = 'opted_out' where c.id = p_contact;
  update public.crm_contact_methods set opted_out_at = now() where contact_id = p_contact and opted_out_at is null;
  a := public.contact_change_state(p_contact, 'consent', null);
  if a is distinct from b then did := true; if not public.lockedon_just_made(p_contact) then perform public.contact_change_put(p_contact, 'consent', null, 'LockedOn says do not contact', b, a); end if; end if;
  return did;
end $$;

create function public.lockedon_person_fill(p_contact uuid, r jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; nm text := public.lockedon_text(r, 'name', 200); em text := lower(public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_text(r, 'phone', 40); cl text := public.lockedon_text(r, 'client_id', 200);
  mid uuid; b jsonb; out_ jsonb := '{}'::jsonb; ms jsonb := '[]'::jsonb; v text; k text;
begin
  perform public.contact_take(p_contact, false);
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  if cl <> '' and c.lockedon_client_id is null then update public.crm_contacts set lockedon_client_id = cl where id = c.id; out_ := out_ || jsonb_build_object('client_id', cl); end if;
  if nm <> '' and not public.person_joint(nm) and coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name) is null then
    b := public.contact_change_state(c.id, 'names', null);
    update public.crm_contacts set display_name = nm where id = c.id;
    if not public.lockedon_just_made(c.id) then perform public.contact_change_put(c.id, 'names', null, 'Name from LockedOn: ' || public.contact_lbl(nm), b, public.contact_change_state(c.id, 'names', null)); end if; out_ := out_ || jsonb_build_object('name', nm);
  end if;
  foreach k in array array['email', 'phone'] loop
    v := case when k = 'email' then em else ph end;
    if v = '' or (k = 'email' and v !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$') or (k = 'phone' and length(regexp_replace(v, '[^0-9]', '', 'g')) < 7) then continue; end if;
    if exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and (m.kind = k or (k = 'phone' and m.kind = 'mobile'))) then continue; end if;
    if exists (select 1 from public.crm_contact_methods m where m.contact_id <> c.id and m.value_norm = public.crm_norm_value(case when k = 'email' then 'email' else 'mobile' end, v)) then continue; end if;
    mid := public.lead_method(c.id, k, v, null, 'found', 'LockedOn', null);
    if not public.lockedon_just_made(c.id) then perform public.contact_change_put(c.id, 'method_add', mid, 'Added from LockedOn: ' || public.contact_lbl(v), '{}'::jsonb, public.contact_change_state(c.id, 'method_add', mid)); end if;
    ms := ms || to_jsonb(mid);
  end loop;
  if jsonb_array_length(ms) > 0 then out_ := out_ || jsonb_build_object('methods', ms); end if;
  return out_;
end $$;

create function public.lockedon_person_make(r jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare cid uuid; nm text := public.lockedon_text(r, 'name', 200); em text := lower(public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_text(r, 'phone', 40); cl text := nullif(public.lockedon_text(r, 'client_id', 200), '');
begin
  if cl is not null and exists (select 1 from public.crm_contacts where lockedon_client_id = cl) then cl := null; end if;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship, lockedon_client_id) values ('person', nm, 'lockedon', 'unknown', 'lead', cl) returning id into cid;
  if em ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then perform public.lead_method(cid, 'email', em, null, 'found', 'LockedOn', null); end if;
  if length(regexp_replace(ph, '[^0-9]', '', 'g')) >= 7 then perform public.lead_method(cid, 'phone', ph, null, 'found', 'LockedOn', null); end if;
  if coalesce((r->>'dnc')::boolean, false) then
    update public.crm_contacts set status = 'do_not_contact', marketing_consent = 'opted_out', consent_source = 'LockedOn: do not contact', consent_at = now() where id = cid;
    update public.crm_contact_methods set opted_out_at = now() where contact_id = cid;
  end if;
  return cid;
end $$;

create function public.lockedon_lead_person(p_lead uuid, p_contact uuid, p_by text) returns void language plpgsql security definer set search_path = public as $$
declare l public.leads;
begin
  select * into l from public.leads where id = p_lead;
  perform public.lead_people_put(l.id, p_contact, case when l.contact_id is null then null else 'co_owner' end, l.contact_id is null);
  if l.contact_id is null then
    update public.leads set contact_id = p_contact where id = l.id;
    perform public.lead_stamp_connected(l.id);
    insert into public.person_links as x (contact_id, source, source_id, property_id, role, matched_by) values (p_contact, 'lead', l.id, l.property_id, 'owner', p_by)
    on conflict (source, source_id) do update set contact_id = excluded.contact_id, property_id = excluded.property_id, role = excluded.role, matched_by = excluded.matched_by, updated_at = now();
  end if;
  insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source) values (p_contact, l.property_id, 'owner', true, (now() at time zone 'Pacific/Auckland')::date, 'lead')
  on conflict (contact_id, property_id, role) do update set is_current = case when x.source = 'lead' then true else x.is_current end, ended_on = case when x.source = 'lead' then null else x.ended_on end;
end $$;

create function public.lockedon_property_put(r jsonb, p_said timestamptz, p_homes jsonb, p_came text, p_run uuid, p_settling boolean) returns jsonb language plpgsql security definer set search_path = public as $$
<<b>> declare lid text := public.lockedon_text(r, 'id', 200); st text := public.lockedon_text(r, 'status', 100); ch jsonb := coalesce(r->'choices', '{}'::jsonb); ad text; k text; ks text; sg text; never_ boolean;
  rec public.lockedon_records; dg text; pid uuid; pr public.properties; l public.leads; gone boolean; n int; ex uuid[]; nr uuid[]; w jsonb; who jsonb; cid uuid; made jsonb := '{}'::jsonb; f jsonb; res text; why text := ''; asks jsonb := '[]'::jsonb;
  dnc boolean := coalesce((r->>'dnc')::boolean, false); has_person boolean; keep boolean := false;
begin
  ad := public.lead_addr(public.lockedon_text(case when ch ? 'address' then ch else r end, 'address', 300));
  k := public.map_key(ad); ks := public.map_key_street(ad);
  never_ := public.lockedon_never(st) or public.lockedon_never(r->>'sub_status');
  sg := case when never_ then 'out' else coalesce(ch->>'stage', nullif(r->>'stage', '')) end;
  if sg is not null and sg not in ('lead', 'appr', 'list', 'out') then sg := null; end if;
  if lid = '' then lid := 'key:' || coalesce(k, md5(lower(concat_ws('|', ad, r->>'name', r->>'email', r->>'phone')))); end if;
  select * into rec from public.lockedon_records where kind = 'property' and lockedon_id = lid for update;
  if rec.id is null and k is not null and lid not like 'key:%' then
    select * into rec from public.lockedon_records where kind = 'property' and lockedon_id = 'key:' || k for update;
  end if;
  dg := md5(concat_ws('|', lower(st), never_, sg, ad, r->>'name', r->>'email', r->>'phone', r->>'client_id', dnc));
  has_person := public.lockedon_text(r, 'name', 200) <> '' or public.lockedon_text(r, 'email', 200) <> '' or public.lockedon_text(r, 'phone', 40) <> '' or public.lockedon_text(r, 'client_id', 200) <> '';
  if rec.id is not null and not p_settling then
    if rec.said_at > p_said then
      if dnc then who := public.lockedon_person_is(r, rec.lead_id); if who->>'is' = 'known' then perform public.lockedon_no_contact((who->>'id')::uuid); end if; end if;
      return jsonb_build_object('is', 'here', 'why', 'LockedOn has said something newer', 'record', rec.id, 'old', true);
    end if;
    if rec.digest = dg then
      update public.lockedon_records set said_at = p_said where id = rec.id and said_at < p_said;
      return jsonb_build_object('is', case rec.state when 'check' then 'check' when 'out' then 'out' else 'here' end, 'why', case when rec.state = 'check' then rec.reason else 'Nothing new' end, 'record', rec.id, 'asks', rec.asks, 'same', true);
    end if;
  end if;

  if rec.property_id is not null and not ch ? 'property' then pid := rec.property_id;
  elsif ch ? 'property' and ch->>'property' <> 'different' then
    select p.id into pid from public.properties p where p.id::text = ch->>'property';
    if pid is null then raise exception 'That home is not on record now'; end if;
  elsif k is not null then
    ex := array(select x::uuid from jsonb_array_elements_text(coalesce(p_homes->'k'->k, '[]'::jsonb)) x where exists (select 1 from public.properties p where p.id = x::uuid));
    if cardinality(ex) > 1 then   -- the same home on record more than once: the property file is the one, if only one is
      nr := array(select p.id from public.properties p where p.id = any (ex) and not p.profile_only and not public.property_is_removed(p.id));
      if cardinality(nr) = 1 then ex := nr; end if;
    end if;
    if cardinality(ex) = 1 then pid := ex[1]; end if;
  end if;
  if pid is not null then
    select * into pr from public.properties where id = pid;
    gone := public.property_is_removed(pid);
    if pr.profile_only then
      select * into l from public.leads where property_id = pid and kind = 'seller' order by (status = 'open' and became_file_at is null) desc, created_at desc, id limit 1 for update;
    end if;
  end if;

  if pid is not null and gone then
    res := case when sg = 'out' then 'out' else 'check' end; why := case when sg = 'out' then 'Left out' else 'That home is a property file in Removed' end; if res = 'check' then asks := '[{"ask":"out"}]'; end if;
  elsif pid is not null and (not pr.profile_only or (l.id is not null and l.status = 'open' and l.became_file_at is null)) then
    res := 'here'; if not pr.profile_only then why := 'You have a property file here'; end if;
    if sg is null and not pr.profile_only then sg := rec.stage; elsif sg is null then sg := rec.stage; asks := asks || jsonb_build_object('ask', 'stage'); why := 'A status word you have not chosen for yet'; res := 'check'; end if;
    if never_ and pr.profile_only and (rec.id is null or rec.stage is distinct from 'out') then
      res := 'check'; why := 'LockedOn says "' || st || '", and your lead here is still open'; asks := '[{"ask":"seen"}]'; end if;
    who := case when rec.fields->>'keep' = 'true' and not (ch ? 'other' or ch ? 'person') then '{"is":"none"}'::jsonb else public.lockedon_person_is(r, l.id) end;
    if ch->>'other' = 'skip' or ch->>'person' = 'none' then keep := true; elsif rec.fields->>'keep' = 'true' and not (ch ? 'other' or ch ? 'person') then keep := true; end if;
    if pr.profile_only and has_person then
      if who->>'is' = 'check' then res := 'check'; why := who->>'why'; asks := asks || jsonb_build_object('ask', 'person', 'options', coalesce(who->'options', '[]'::jsonb));
      elsif who->>'is' in ('known', 'new') and l.contact_id is not null and not (who->>'is' = 'known' and exists (select 1 from public.lead_people lp where lp.lead_id = l.id and lp.contact_id = (who->>'id')::uuid)) then
        if ch->>'other' = 'skip' then who := '{"is":"none"}';
        elsif coalesce(ch->>'other', '') <> 'add' then res := 'check'; why := 'You have ' || public.lockedon_name(l.contact_id) || ' here, and LockedOn has someone else'; asks := asks || jsonb_build_object('ask', 'other'); end if;
      end if;
    elsif who->>'is' = 'check' then
      if dnc then res := 'check'; why := 'LockedOn says do not contact. ' || (who->>'why'); asks := asks || jsonb_build_object('ask', 'person', 'options', coalesce(who->'options', '[]'::jsonb)); end if;
    end if;
    if res = 'here' then
      cid := case when who->>'is' = 'known' then (who->>'id')::uuid end;
      if cid is not null then made := made || jsonb_build_object('filled', public.lockedon_person_fill(cid, r)); if dnc then perform public.lockedon_no_contact(cid); end if; end if;
      if pr.profile_only then
        if who->>'is' = 'new' then cid := public.lockedon_person_make(r); made := made || jsonb_build_object('contact', cid); end if;
        if cid is not null and not exists (select 1 from public.lead_people lp where lp.lead_id = l.id and lp.contact_id = cid) then
          perform public.lockedon_lead_person(l.id, cid, case who->>'by' when 'email' then 'email' when 'tim' then 'tim' when 'record' then 'record' else 'new' end); made := made || jsonb_build_object('person_on_lead', cid); end if;
        if l.lockedon_added_at is null then update public.leads set lockedon_added_at = now() where id = l.id; made := made || jsonb_build_object('stamp', true); end if;
      end if;
    end if;
  elsif sg = 'out' then res := 'out'; why := case when never_ then 'Sold, settled or already on the market' else 'You chose Leave out for "' || coalesce(nullif(st, ''), 'no status') || '"' end;
  else
    res := 'new';
    if ad = '' then res := 'out'; why := 'No address';
    else
      if k is null or not coalesce((public.appraisal_addr_parts(public.sales_addr_fold(ad))->>'known')::boolean, false) then asks := asks || jsonb_build_object('ask', 'address'); why := 'The address needs a number, a street and a suburb'; end if;
      nr := array(select p.id from public.properties p where p.id in (select x::uuid from jsonb_array_elements_text(coalesce(p_homes->'s'->ks, '[]'::jsonb) || coalesce(p_homes->'k'->k, '[]'::jsonb)) x) and p.id is distinct from pid order by p.created_at, p.id limit 6);
      if pid is null and cardinality(nr) > 0 and coalesce(ch->>'property', '') <> 'different' then asks := asks || jsonb_build_object('ask', 'property', 'options', to_jsonb(nr)); why := 'Close to an address on record. Check whether it is the same home'; end if;
      if pid is not null and l.id is not null and coalesce(ch->>'closed', '') <> 'new' then asks := asks || jsonb_build_object('ask', 'closed', 'lead', l.id); why := 'You had a lead here, and it is closed now'; end if;
      if sg is null then asks := asks || jsonb_build_object('ask', 'stage'); why := 'A status word you have not chosen for yet'; end if;
      who := public.lockedon_person_is(r, null);
      if who->>'is' = 'check' then asks := asks || jsonb_build_object('ask', 'person', 'options', coalesce(who->'options', '[]'::jsonb)); why := who->>'why'; end if;
      if jsonb_array_length(asks) > 0 then res := 'check'; end if;
    end if;
    if res = 'new' then
      if pid is null then
        if ch->>'property' = 'different' and exists (select 1 from public.properties p where lower(public.lead_addr(p.address)) = lower(ad)) then raise exception 'That address is on record. Choose that home'; end if;
        select x.property_id, x.made into pid, gone from public.lead_property_for(ad) x; if gone then made := made || jsonb_build_object('property', pid); end if;
      end if;
      insert into public.leads (kind, place, property_id, notes, lockedon_added_at) values ('seller', left(ad, 300), pid,
        'LockedOn' || case when st <> '' then ': ' || st else '' end || '. Brought in ' || public.contact_day((now() at time zone 'Pacific/Auckland')::date) || '.'
          || case when public.lockedon_text(r, 'appraisal_on', 10) ~ '^\d{4}-\d{2}-\d{2}$' then ' Appraisal ' || public.contact_day((r->>'appraisal_on')::date) || '.' else '' end, now()) returning * into l;
      made := made || jsonb_build_object('lead', l.id);
      if who->>'is' = 'known' then cid := (who->>'id')::uuid; made := made || jsonb_build_object('filled', public.lockedon_person_fill(cid, r)); if dnc then perform public.lockedon_no_contact(cid); end if;
      elsif who->>'is' = 'new' then cid := public.lockedon_person_make(r); made := made || jsonb_build_object('contact', cid); end if;
      if cid is not null then perform public.lockedon_lead_person(l.id, cid, case who->>'by' when 'email' then 'email' when 'tim' then 'tim' when 'record' then 'record' else 'new' end); end if;
    end if;
  end if;
  if res = 'out' and dnc then who := public.lockedon_person_is(r, null); if who->>'is' = 'known' then perform public.lockedon_no_contact((who->>'id')::uuid); end if; end if;

  f := jsonb_strip_nulls(jsonb_build_object('appraisal_on', nullif(public.lockedon_text(r, 'appraisal_on', 10), ''), 'listed_on', nullif(public.lockedon_text(r, 'listed_on', 10), ''), 'keep', case when keep then true end));
  if res = 'check' then f := f || jsonb_strip_nulls(jsonb_build_object('address', nullif(ad, ''), 'name', nullif(public.lockedon_text(r, 'name', 200), ''), 'email', nullif(public.lockedon_text(r, 'email', 200), ''), 'phone', nullif(public.lockedon_text(r, 'phone', 40), ''),
      'client_id', nullif(public.lockedon_text(r, 'client_id', 200), ''), 'dnc', case when dnc then true end, 'stage', nullif(r->>'stage', ''), 'choices', case when ch <> '{}'::jsonb then ch end)); end if;
  made := case when made ? 'filled' and made->'filled' = '{}'::jsonb then made - 'filled' else made end;
  if made <> '{}'::jsonb then made := made || jsonb_build_object('at', now()); end if;
  if rec.id is null then
    insert into public.lockedon_records (kind, lockedon_id, fields, status, stage, said_at, state, reason, asks, property_id, lead_id, contact_id, came, digest, run_id, made)
    values ('property', lid, f, st, sg, p_said, case res when 'here' then 'matched' when 'new' then 'added' else res end, left(why, 400), asks, pid, l.id, cid, p_came, dg, p_run, made) returning * into rec;
  else
    update public.lockedon_records x set lockedon_id = case when x.lockedon_id like 'key:%' then lid else x.lockedon_id end, fields = f, status = st, stage = sg, said_at = greatest(x.said_at, p_said),
        state = case res when 'here' then case when x.state = 'added' then 'added' else 'matched' end when 'new' then 'added' else res end, reason = left(why, 400), asks = b.asks,
        property_id = coalesce(pid, x.property_id), lead_id = coalesce(l.id, x.lead_id), contact_id = coalesce(cid, x.contact_id), digest = dg, made = x.made || b.made,
        run_id = case when p_settling then null when res = 'new' then p_run else x.run_id end
     where x.id = rec.id returning * into rec;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('is', res, 'why', nullif(why, ''), 'asks', case when res = 'check' then asks end, 'record', rec.id, 'person', who->>'is', 'homes', case when made ? 'property' then jsonb_build_object('id', pid, 'k', k, 's', ks) end));
end $$;

create function public.lockedon_take(p_rows jsonb, p_homes jsonb) returns void language plpgsql security definer set search_path = public as $$
declare a text;
begin
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  for a in select distinct 'lw1-address:' || lower(public.lead_addr(public.lockedon_text(x, 'address', 300))) q from jsonb_array_elements(p_rows) x where length(public.lead_addr(public.lockedon_text(x, 'address', 300))) >= 3 order by q loop perform pg_advisory_xact_lock(hashtext(a)); end loop;
  perform 1 from public.leads l where l.property_id in (select i::uuid from jsonb_array_elements(p_rows) x cross join lateral jsonb_array_elements_text(coalesce(p_homes->'k'->public.map_key(public.lockedon_text(x, 'address', 300)), '[]'::jsonb)) i) order by l.id for update;
  for a in select distinct 'lw0-person:' || lower(public.lockedon_text(x, 'email', 200)) q from jsonb_array_elements(p_rows) x where public.lockedon_text(x, 'email', 200) <> '' order by q loop perform pg_advisory_xact_lock(hashtext(a)); end loop;
end $$;

create function public.lockedon_run(p jsonb, p_run uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare rows_ jsonb := p->'rows'; w jsonb := coalesce(p->'words', '{}'::jsonb); x jsonb; r jsonb; hs jsonb; res jsonb := '[]'::jsonb; cn jsonb := '{"here":0,"new":0,"check":0,"out":0}'; said timestamptz; one text; s text;
begin
  if jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(rows_) is distinct from 'array' or jsonb_array_length(rows_) = 0 then raise exception 'There are no rows to look at'; end if;
  if jsonb_array_length(rows_) > 250 then raise exception 'That is too many rows at once. Bring in 250 at a time'; end if;   -- well inside the 8 seconds a call has
  if jsonb_typeof(w) <> 'object' then raise exception 'Choose what each status word means'; end if;
  begin said := (p->>'said_at')::timestamptz; exception when others then raise exception 'Say when the file was made'; end;
  if said is null or said > now() + interval '1 day' then raise exception 'Say when the file was made'; end if;
  said := least(said, now());
  for x in select jsonb_array_elements(rows_) loop if jsonb_typeof(x) <> 'object' then raise exception 'A row could not be read'; end if; end loop;
  hs := public.lockedon_homes();
  perform public.lockedon_take(rows_, hs);
  hs := public.lockedon_homes();   -- again: another session may have added one while this waited
  for x in select jsonb_array_elements(rows_) loop
    s := w->>lower(public.lockedon_text(x, 'status', 100));
    x := (x - 'choices' - 'stage') || jsonb_build_object('stage', s, 'dnc', lower(public.lockedon_text(x, 'dnc', 10)) in ('true', 'yes', 'y', '1') or x->'dnc' = 'true'::jsonb);
    foreach one in array array['appraisal_on', 'listed_on'] loop
      if x ? one then begin perform (x->>one)::date; if x->>one !~ '^\d{4}-\d{2}-\d{2}$' then x := x - one; end if; exception when others then x := x - one; end; end if;
    end loop;
    r := public.lockedon_property_put(x, said, hs, 'file', p_run, false);
    if r ? 'homes' then hs := jsonb_set(jsonb_set(hs, array['k', r->'homes'->>'k'], coalesce(hs->'k'->(r->'homes'->>'k'), '[]'::jsonb) || (r->'homes'->'id')), array['s', r->'homes'->>'s'], coalesce(hs->'s'->(r->'homes'->>'s'), '[]'::jsonb) || (r->'homes'->'id')); end if;
    cn := jsonb_set(cn, array[r->>'is'], to_jsonb((cn->>(r->>'is'))::int + 1));
    res := res || (jsonb_build_object('n', x->'n') || (r - 'homes' - 'record' - 'asks'));
  end loop;
  return jsonb_build_object('rows', res, 'counts', cn, 'mark', md5((select string_agg(concat_ws(':', q->>'n', q->>'is', q->>'person', q->>'why'), '|' order by o) from jsonb_array_elements(res) with ordinality z(q, o))));
end $$;
create function public.agent_lockedon_check(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  begin
    r := public.lockedon_run(p, gen_random_uuid());
    raise exception using errcode = 'LO001', message = 'only looking';
  exception when sqlstate 'LO001' then null; end;
  return r;
end $$;
create function public.agent_lockedon_import(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb; run uuid := gen_random_uuid();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p->>'mark', '') = '' then raise exception 'Look at the check list first'; end if;
  r := public.lockedon_run(p, run);
  if r->>'mark' is distinct from p->>'mark' then raise exception 'Something changed since the check list. Look at it again, then bring them in'; end if;
  return r || jsonb_build_object('run', run);
end $$;

create function public.lockedon_touched(p_table regclass, p_id uuid, p_at timestamptz) returns boolean language plpgsql stable security definer set search_path = public as $$
declare c record; hit boolean; t uuid;
begin
  execute format('select exists (select 1 from %s x where x.id = $1 and coalesce((to_jsonb(x)->>''updated_at'')::timestamptz, ''-infinity'') <> $2)', p_table) into hit using p_id, p_at;
  if hit then return true; end if;
  for c in select k.conrelid::regclass t, a.attname from pg_constraint k join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1] where k.contype = 'f' and k.confrelid = p_table and k.conrelid <> 'public.lockedon_records'::regclass loop
    execute format('select exists (select 1 from %s x where x.%I = $1 and coalesce(to_jsonb(x)->>''updated_at'', to_jsonb(x)->>''created_at'', to_jsonb(x)->>''at'', ''-infinity'')::timestamptz <> $2)', c.t, c.attname) into hit using p_id, p_at;
    if hit then return true; end if;
    if c.t = 'public.property_timelines'::regclass then
      for t in select id from public.property_timelines where property_id = p_id loop if public.lockedon_touched('public.property_timelines', t, p_at) then return true; end if; end loop;
    end if;
  end loop;
  return false;
end $$;

create function public.agent_lockedon_undo(p_run uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare x public.lockedon_records; at_ timestamptz; leads_ uuid[] := '{}'; people_ uuid[] := '{}'; homes_ uuid[] := '{}'; u uuid; m jsonb; mt public.crm_contact_methods; n int := 0; b jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  if not exists (select 1 from public.lockedon_records where run_id = p_run) then raise exception 'That import is not there now'; end if;
  perform 1 from public.leads l where l.id in (select q.lead_id from public.lockedon_records q where q.run_id = p_run) order by l.id for update;
  perform 1 from public.crm_contacts c where c.id::text in (select q.made->>'contact' from public.lockedon_records q where q.run_id = p_run) order by c.id for update;
  perform 1 from public.properties c where c.id::text in (select q.made->>'property' from public.lockedon_records q where q.run_id = p_run) order by c.id for update;
  for x in select * from public.lockedon_records where run_id = p_run order by created_at, id for update loop
    n := n + 1; at_ := (x.made->>'at')::timestamptz; if at_ is null then continue; end if;
    if x.made ? 'lead' then u := (x.made->>'lead')::uuid; leads_ := leads_ || u; if public.lockedon_touched('public.leads', u, at_) then raise exception 'Something has been added at % since, so this import stays', (select place from public.leads where id = u); end if; end if;
    if x.made ? 'contact' then u := (x.made->>'contact')::uuid; people_ := people_ || u; if public.lockedon_touched('public.crm_contacts', u, at_) then raise exception 'Something has been added to % since, so this import stays', public.lockedon_name(u); end if; end if;
    if x.made ? 'person_on_lead' and exists (select 1 from public.leads l where l.id = x.lead_id and l.updated_at <> at_) then raise exception 'Something has been added at % since, so this import stays', (select place from public.leads where id = x.lead_id); end if;
    if x.made ? 'property' then u := (x.made->>'property')::uuid; homes_ := homes_ || u; if public.lockedon_touched('public.properties', u, at_) then raise exception 'Something has been added at % since, so this import stays', (select address from public.properties where id = u); end if; end if;
  end loop;
  for x in select * from public.lockedon_records where run_id = p_run order by created_at, id loop
    at_ := (x.made->>'at')::timestamptz; if at_ is null then continue; end if;
    if x.made ? 'person_on_lead' and x.lead_id is not null then   -- a lead that was here before: the person comes off it again
      u := (x.made->>'person_on_lead')::uuid;
      delete from public.person_links where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = x.lead_id and contact_id = u and created_at = at_);
      delete from public.lead_people where lead_id = x.lead_id and contact_id = u and created_at = at_;
      delete from public.person_links where source = 'lead' and source_id = x.lead_id and contact_id = u and created_at = at_;
      update public.leads set contact_id = null, connected_at = null where id = x.lead_id and contact_id = u and not exists (select 1 from public.lead_people lp where lp.lead_id = x.lead_id and lp.contact_id = u);
      delete from public.crm_property_links where contact_id = u and property_id = x.property_id and role = 'owner' and source = 'lead' and created_at = at_;
    end if;
    if x.made ? 'stamp' then update public.leads set lockedon_added_at = null where id = x.lead_id and lockedon_added_at = at_; end if;
    m := x.made->'filled';
    if m is not null and x.contact_id is not null and not x.contact_id = any (people_) then
      perform public.contact_take(x.contact_id, false);
      if m ? 'client_id' then update public.crm_contacts set lockedon_client_id = null where id = x.contact_id and lockedon_client_id = m->>'client_id'; end if;
      if m ? 'name' then b := public.contact_change_state(x.contact_id, 'names', null); update public.crm_contacts set display_name = '' where id = x.contact_id and display_name = m->>'name';
        if found then perform public.contact_change_put(x.contact_id, 'names', null, 'LockedOn import undone', b, public.contact_change_state(x.contact_id, 'names', null)); end if; end if;
      for u in select q::uuid from jsonb_array_elements_text(coalesce(m->'methods', '[]'::jsonb)) q loop
        select * into mt from public.crm_contact_methods where id = u and contact_id = x.contact_id and created_at = at_ and got = 'found';
        if mt.id is not null then
          delete from public.crm_contact_methods where id = mt.id;
          perform public.contact_change_put(x.contact_id, 'method_remove', mt.id, 'LockedOn import undone: removed ' || public.contact_lbl(mt.value), to_jsonb(mt), '{}'::jsonb);
        end if;
      end loop;
    end if;
  end loop;
  delete from public.person_links where source = 'lead' and source_id = any (leads_);
  delete from public.person_links where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = any (leads_));
  delete from public.lead_people where lead_id = any (leads_);
  delete from public.crm_property_links l using public.lockedon_records r where r.run_id = p_run and r.made ? 'lead' and l.property_id = r.property_id and l.source = 'lead' and l.role = 'owner' and l.created_at = (r.made->>'at')::timestamptz;
  delete from public.lockedon_records where run_id = p_run;
  delete from public.leads where id = any (leads_);
  delete from public.crm_contacts where id = any (people_);
  delete from public.properties where id = any (homes_);
  return jsonb_build_object('undone', n, 'leads', cardinality(leads_), 'people', cardinality(people_), 'homes', cardinality(homes_));
end $$;

create function public.agent_lockedon() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object(
    'checks', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'kind', x.kind, 'status', x.status, 'stage', x.stage, 'reason', x.reason, 'said_at', x.said_at, 'came', x.came, 'fields', x.fields - 'choices', 'lead_id', x.lead_id, 'property_id', x.property_id,
        'asks', (select coalesce(jsonb_agg(a || jsonb_build_object('options', case a->>'ask'
            when 'person' then (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'label', public.lockedon_name(c.id)) order by c.created_at, c.id), '[]'::jsonb) from public.crm_contacts c where a->'options' ? c.id::text and c.archived_at is null)
            when 'property' then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'label', p.address) order by p.created_at, p.id), '[]'::jsonb) from public.properties p where a->'options' ? p.id::text)
            else '[]'::jsonb end) order by o), '[]'::jsonb) from jsonb_array_elements(x.asks) with ordinality z(a, o))) order by x.said_at desc, x.created_at, x.id), '[]'::jsonb)
      from (select * from public.lockedon_records where state = 'check' order by said_at desc, created_at, id limit 200) x),
    'waiting', (select count(*) from public.lockedon_records where state = 'check'),
    'words', (select coalesce(jsonb_object_agg(q.w, q.stage), '{}'::jsonb) from (select distinct on (lower(x.status)) lower(x.status) w, x.stage from public.lockedon_records x where x.kind = 'property' and x.stage is not null and not public.lockedon_never(x.status) order by lower(x.status), x.updated_at desc, x.id) q),
    'runs', (select coalesce(jsonb_agg(jsonb_build_object('run', q.run_id, 'at', q.at, 'rows', q.n, 'made', q.made) order by q.at desc), '[]'::jsonb) from (select x.run_id, min(x.created_at) at, count(*) n, count(*) filter (where x.made ? 'lead') made from public.lockedon_records x where x.run_id is not null group by x.run_id order by 2 desc limit 5) q));
end $$;

create function public.agent_lockedon_settle(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare x public.lockedon_records; ch jsonb; r jsonb; hs jsonb; k text; v text; cid uuid;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  select * into x from public.lockedon_records where id = p_id for update;
  if x.id is null or x.state <> 'check' then raise exception 'That one is settled already'; end if;
  if coalesce(public.contact_bool(p, 'out'), false) or coalesce(public.contact_bool(p, 'seen'), false) then
    if coalesce((x.fields->>'dnc')::boolean, false) then r := public.lockedon_person_is(x.fields, x.lead_id); if r->>'is' = 'known' then perform public.lockedon_no_contact((r->>'id')::uuid); end if; end if;
    update public.lockedon_records set state = case when coalesce(public.contact_bool(p, 'out'), false) then 'out' else 'matched' end, reason = case when coalesce(public.contact_bool(p, 'out'), false) then 'You left this out' else 'You have seen this' end, asks = '[]'::jsonb,
      fields = x.fields - array['name', 'email', 'phone', 'client_id', 'address', 'dnc', 'choices', 'stage'], run_id = null where id = x.id;
    return jsonb_build_object('is', case when coalesce(public.contact_bool(p, 'out'), false) then 'out' else 'here' end);
  end if;
  if x.kind = 'client' and p ? 'person' then
    select c.id into cid from public.crm_contacts c where c.id::text = p->>'person' and c.archived_at is null; if cid is null then raise exception 'That person is not on record now'; end if;
    perform public.lockedon_person_fill(cid, x.fields); if coalesce((x.fields->>'dnc')::boolean, false) then perform public.lockedon_no_contact(cid); end if;
    update public.lockedon_records set state = 'matched', reason = '', asks = '[]'::jsonb, contact_id = cid, fields = '{}'::jsonb where id = x.id;
    return jsonb_build_object('is', 'here', 'left', (select count(*) from public.lockedon_records where state = 'check'));
  end if;
  if x.kind <> 'property' then raise exception 'Leave that one out, or put it in by hand'; end if;
  ch := coalesce(x.fields->'choices', '{}'::jsonb);
  foreach k in array array['address', 'property', 'closed', 'stage', 'person', 'other'] loop
    if p ? k then
      v := public.lockedon_text(p, k, 300);
      if v = '' or (k = 'stage' and v not in ('lead', 'appr', 'list', 'out')) or (k = 'closed' and v <> 'new') or (k = 'other' and v not in ('add', 'skip')) then raise exception 'Choose one'; end if;
      ch := ch || jsonb_build_object(k, v);
      if k = 'address' then ch := ch - 'property'; end if;
    end if;
  end loop;
  if ch->>'stage' = 'out' then return public.agent_lockedon_settle(p_id, '{"out":true}'); end if;
  r := x.fields || jsonb_build_object('id', x.lockedon_id, 'status', x.status, 'choices', ch);
  hs := public.lockedon_homes();
  perform public.lockedon_take(jsonb_build_array(r || case when ch ? 'address' then jsonb_build_object('address', ch->>'address') else '{}'::jsonb end), hs);
  hs := public.lockedon_homes();
  r := public.lockedon_property_put(r, x.said_at, hs, x.came, x.run_id, true);
  return (r - 'homes') || jsonb_build_object('left', (select count(*) from public.lockedon_records where state = 'check'), 'lead_id', (select lead_id from public.lockedon_records where id = p_id));
end $$;

insert into public.app_secrets (name, value) values ('lockedon_feed', encode(extensions.gen_random_bytes(32), 'hex')) on conflict (name) do nothing;

create function public.lockedon_feed(p_secret text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare ty text := p->>'type'; lid text := public.lockedon_text(p, 'id', 200); said timestamptz; hs jsonb; r jsonb; who jsonb; rec public.lockedon_records; cid uuid; pid uuid; d date; ad text; k text; dnc boolean := coalesce((p->>'dnc')::boolean, false); lk uuid; ob jsonb; nb jsonb; x uuid[]; dg text;
begin
  if coalesce(p_secret, '') = '' or sha256(convert_to(p_secret, 'UTF8')) is distinct from (select sha256(convert_to(s.value, 'UTF8')) from public.app_secrets s where s.name = 'lockedon_feed') then return '{"refused":"secret"}'; end if;
  if ty not in ('property', 'client', 'inspection') or lid = '' then return '{"refused":"fields"}'; end if;
  begin said := (p->>'said_at')::timestamptz; exception when others then said := null; end;
  if said is null or said > now() + interval '1 day' then return '{"refused":"said_at"}'; end if;
  said := least(said, now());
  hs := public.lockedon_homes();
  perform public.lockedon_take(jsonb_build_array(p), hs);
  hs := public.lockedon_homes();
  select * into rec from public.lockedon_records where kind = ty and lockedon_id = lid for update;

  if ty = 'property' then
    if coalesce((p->>'deleted')::boolean, false) then
      if rec.id is null or rec.said_at > said or rec.state = 'out' then return '{"is":"out"}'; end if;
      if rec.lead_id is not null and exists (select 1 from public.leads l where l.id = rec.lead_id and l.status = 'open' and l.became_file_at is null) then
        update public.lockedon_records set state = 'check', reason = 'LockedOn has deleted this property, and your lead here is still open', asks = '[{"ask":"seen"}]', said_at = said, digest = 'deleted' where id = rec.id and digest <> 'deleted';
        return '{"is":"check"}'; end if;
      update public.lockedon_records set state = 'out', reason = 'Deleted in LockedOn', asks = '[]', fields = '{}', said_at = said, digest = 'deleted' where id = rec.id;
      return '{"is":"out"}';
    end if;
    r := p - array['choices', 'stage', 'type', 'said_at', 'deleted'];
    r := public.lockedon_property_put(r || jsonb_build_object('stage', public.lockedon_word_stage(p->>'status')), said, hs, 'feed', null, false);
    return jsonb_build_object('is', r->>'is');
  end if;

  if ty = 'client' then
    dg := md5(concat_ws('|', p->>'name', p->>'email', p->>'phone', dnc));
    if rec.id is not null and rec.said_at > said and not dnc then return '{"is":"here","old":true}'; end if;
    if rec.id is not null and rec.digest = dg and rec.state <> 'out' then return '{"is":"here","same":true}'; end if;
    if coalesce((p->>'deleted')::boolean, false) then return '{"is":"out"}'; end if;
    who := public.lockedon_person_is((p - 'choices') || jsonb_build_object('client_id', lid), null);
    if who->>'is' = 'known' then
      cid := (who->>'id')::uuid; r := public.lockedon_person_fill(cid, p || jsonb_build_object('client_id', lid)); if dnc then perform public.lockedon_no_contact(cid); end if;
    end if;
    insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, asks, contact_id, came, digest)
    values ('client', lid, case when who->>'is' = 'check' then jsonb_strip_nulls(jsonb_build_object('name', nullif(public.lockedon_text(p, 'name', 200), ''), 'email', nullif(public.lockedon_text(p, 'email', 200), ''), 'phone', nullif(public.lockedon_text(p, 'phone', 40), ''), 'client_id', lid, 'dnc', case when dnc then true end)) else '{}'::jsonb end,
      said, case who->>'is' when 'known' then 'matched' when 'check' then 'check' else 'out' end, left(case who->>'is' when 'known' then '' when 'check' then who->>'why' else 'Not in the portal' end, 400),
      case when who->>'is' = 'check' then jsonb_build_array(jsonb_build_object('ask', 'person', 'options', coalesce(who->'options', '[]'::jsonb))) else '[]'::jsonb end, cid, 'feed', dg)
    on conflict (kind, lockedon_id) do update set fields = excluded.fields, said_at = greatest(q.said_at, excluded.said_at), state = excluded.state, reason = excluded.reason, asks = excluded.asks, contact_id = coalesce(excluded.contact_id, q.contact_id), digest = excluded.digest;
    return jsonb_build_object('is', case who->>'is' when 'known' then 'here' when 'check' then 'check' else 'out' end);
  end if;

  if coalesce((p->>'deleted')::boolean, false) then return '{"is":"out"}'; end if;
  who := public.lockedon_person_is(p - 'choices', null);
  if who->>'is' <> 'known' then return '{"is":"dropped"}'; end if;
  cid := (who->>'id')::uuid; ad := public.lead_addr(public.lockedon_text(p, 'address', 300)); k := public.map_key(ad);
  begin d := (p->>'on')::date; exception when others then d := null; end;
  if d is null or d > (now() at time zone 'Pacific/Auckland')::date then return '{"refused":"on"}'; end if;
  if rec.id is not null and (rec.said_at > said or rec.digest = md5(concat_ws('|', cid, d, ad, p->>'property_id'))) then return '{"is":"here","same":true}'; end if;
  select q.property_id into pid from public.lockedon_records q where q.kind = 'property' and q.lockedon_id = public.lockedon_text(p, 'property_id', 200) and q.property_id is not null;
  if pid is null and k is not null then
    x := array(select i::uuid from jsonb_array_elements_text(coalesce(hs->'k'->k, '[]'::jsonb)) i);
    if cardinality(x) = 1 then pid := x[1]; end if;
    if cardinality(x) = 0 and not (coalesce(hs->'s', '{}'::jsonb) ? public.map_key_street(ad)) and coalesce((public.appraisal_addr_parts(public.sales_addr_fold(ad))->>'known')::boolean, false) then select z.property_id into pid from public.lead_property_for(ad) z; end if;
  end if;
  if pid is not null and public.property_is_removed(pid) then return '{"is":"out"}'; end if;
  dg := md5(concat_ws('|', cid, d, ad, p->>'property_id'));
  if pid is not null then
    perform public.contact_take(cid, true);
    select public.contact_own_state(z.id) into ob from public.crm_property_links z where z.contact_id = cid and z.property_id = pid and z.role = 'open_home_attendee';
    insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, source) values (cid, pid, 'open_home_attendee', true, d, 'lockedon')
    on conflict (contact_id, property_id, role) do update set started_on = case when y.is_current then greatest(y.started_on, excluded.started_on) else y.started_on end returning id into lk;
    nb := public.contact_own_state(lk);
    if nb is distinct from coalesce(ob, '{}'::jsonb) then
      perform public.contact_change_put(cid, 'interest_add', lk, 'Open home, from LockedOn: ' || public.contact_lbl((select address from public.properties where id = pid)) || ' (' || public.contact_day(d) || ')', coalesce(ob, '{}'::jsonb), nb); end if;
    if dnc then perform public.lockedon_no_contact(cid); end if;
  end if;
  insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, asks, property_id, contact_id, came, digest)
  values ('inspection', lid, jsonb_strip_nulls(jsonb_build_object('on', d, 'address', case when pid is null then nullif(ad, '') end)), said, case when pid is null then 'check' else 'matched' end, case when pid is null then 'An open home visit by ' || left(public.lockedon_name(cid), 80) || ', at a home that could not be placed for certain' else '' end,
    case when pid is null then '[{"ask":"visit"}]'::jsonb else '[]'::jsonb end, pid, cid, 'feed', dg)
  on conflict (kind, lockedon_id) do update set fields = excluded.fields, said_at = greatest(q.said_at, excluded.said_at), state = excluded.state, reason = excluded.reason, asks = excluded.asks, property_id = excluded.property_id, contact_id = excluded.contact_id, digest = excluded.digest;
  return jsonb_build_object('is', case when pid is null then 'check' else 'here' end);
end $$;

create function public.agent_pipeline(p_near uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare hs jsonb; ls jsonb; nr jsonb; ks text[]; t text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  with h as (select p.*, exists (select 1 from public.agreements g where g.property_id = p.id and g.status = 'countersigned') cs from public.properties p
        where not p.profile_only and p.stage in ('appraisal', 'questionnaire', 'plan', 'accepted', 'agreement', 'signed') and not public.property_is_removed(p.id))
  select coalesce(jsonb_agg(jsonb_build_object('property_id', h.id, 'address', h.address, 'key', public.map_key(h.address), 'pk', case when h.cs then 'list' else 'appr' end, 'stage', h.stage, 'created_at', h.created_at, 'updated_at', h.updated_at,
      'lead_id', (select l.id from public.leads l where l.property_id = h.id and l.kind = 'seller' order by (l.status = 'open') desc, l.created_at desc, l.id limit 1), 'people', o.j, 'target', tl.target_date, 'timeframe', tf.timeframe,
      'tags', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name) order by lower(g.name), g.id), '[]'::jsonb) from public.crm_tags g where g.id in (select x.tag_id from public.crm_contact_tags x where x.contact_id = any (o.ids))),
      'interests', (select coalesce(jsonb_agg(i || jsonb_build_object('contact_id', u) order by i->>'on' desc nulls last), '[]'::jsonb) from unnest(o.ids) u cross join lateral jsonb_array_elements(public.person_interests_json(u)) i),
      'tasks_open', cardinality(k.ids), 'tasks_overdue', cardinality(k.late), 'task_ids', to_jsonb(k.ids), 'task_late_ids', to_jsonb(k.late),
      'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.id = any (k.ids) order by t.due_at nulls last, t.id limit 1),
      'last_touch', (select max(m.occurred_at) from public.crm_communications m where m.channel not in ('note', 'sighting') and m.id in (select x.communication_id from public.crm_communication_links x where x.property_id = h.id or x.lead_id = any (o.lids) or x.contact_id = any (o.ids))),
      'find', lower(h.address) || coalesce((select ' ' || string_agg(public.person_find_text(u), ' ') from unnest(o.ids) u), '')) order by h.created_at desc, h.id), '[]'::jsonb) into hs
    from h
    cross join lateral (select array(select q.id from (select c.id, min(x.a) a from (select y.contact_id, y.created_at a from public.crm_property_links y where y.property_id = h.id and y.is_current and y.role in ('owner', 'vendor')
          union all select y.contact_id, y.created_at from public.property_people y where y.property_id = h.id and y.role = 'owner') x join public.crm_contacts c on c.id = x.contact_id where c.archived_at is null group by c.id) q order by q.a, q.id) ids, array(select l.id from public.leads l where l.property_id = h.id and l.kind = 'seller') lids) w
    cross join lateral (select w.ids, w.lids, (select coalesce(jsonb_agg(jsonb_build_object('contact_id', u, 'name', public.lockedon_name(u)) order by z), '[]'::jsonb) from unnest(w.ids) with ordinality q(u, z)) j) o
    cross join lateral (select array(select t.id from public.crm_tasks t where t.done_at is null and (t.property_id = h.id or t.lead_id = any (o.lids) or (t.property_id is null and t.lead_id is null and t.contact_id = any (o.ids))) order by t.id) ids,
      array(select t.id from public.crm_tasks t where t.done_at is null and (t.property_id = h.id or t.lead_id = any (o.lids) or (t.property_id is null and t.lead_id is null and t.contact_id = any (o.ids))) and (t.due_at at time zone 'Pacific/Auckland')::date < (now() at time zone 'Pacific/Auckland')::date order by t.id) late) k
    left join lateral (select x.target_date from public.property_timelines x where x.property_id = h.id and x.closed_at is null limit 1) tl on true
    left join lateral (select x.timeframe from public.crm_profiles x where (x.property_id = h.id or x.lead_id in (select l.id from public.leads l where l.property_id = h.id)) and coalesce(x.timeframe, '') <> '' order by x.updated_at desc, x.id limit 1) tf on true;
  select coalesce(jsonb_object_agg(l.id, jsonb_strip_nulls(jsonb_build_object('key', coalesce(public.map_key(p.address), public.map_key(l.place)), 'lo', lo.stage, 'note', nullif(left(l.notes, 240), ''), 'timeframe', nullif(w.timeframe, ''), 'target', tl.target_date,
      'suburbs', case when l.kind = 'buyer' and cardinality(w.suburbs) > 0 then to_jsonb(w.suburbs) end))), '{}'::jsonb) into ls
    from public.leads l left join public.properties p on p.id = l.property_id
    left join public.crm_profiles w on w.lead_id = l.id
    left join lateral (select x.target_date from public.property_timelines x where l.kind = 'seller' and x.property_id = l.property_id and x.closed_at is null limit 1) tl on true
    left join lateral (select x.stage from public.lockedon_records x where x.lead_id = l.id and x.kind = 'property' and x.stage in ('lead', 'appr', 'list') order by x.said_at desc, x.id limit 1) lo on true
   where l.status = 'open' and l.became_file_at is null;
  if p_near is not null then
    select jsonb_build_object('property_id', p.id, 'address', p.address, 'key', public.map_key(p.address), 'stage', p.stage, 'profile_only', p.profile_only) into nr from public.properties p where p.id = p_near and not public.property_is_removed(p.id);
    if nr is null then raise exception 'That home is not on record'; end if;
  end if;
  ks := array(select distinct q.k from (select x->>'key' k from jsonb_array_elements(hs) x union all select v->>'key' from jsonb_each(ls) e(i, v) union all select nr->>'key') q where q.k is not null);
  select s.value into t from public.app_secrets s where s.name = 'map_tiles';
  return jsonb_build_object('homes', hs, 'leads', ls, 'near', nr, 'points', (select coalesce(jsonb_object_agg(m.addr_key, public.map_point_json(m)), '{}'::jsonb) from public.map_points m where m.addr_key = any (ks)), 'tiles', t,
    'waiting', (select count(*) from public.lockedon_records where state = 'check'));
end $$;

revoke all on function public.agent_pipeline(uuid), public.agent_map_point(jsonb), public.agent_lockedon(), public.agent_lockedon_check(jsonb), public.agent_lockedon_import(jsonb), public.agent_lockedon_undo(uuid), public.agent_lockedon_settle(uuid, jsonb) from public, anon;
grant execute on function public.agent_pipeline(uuid), public.agent_map_point(jsonb), public.agent_lockedon(), public.agent_lockedon_check(jsonb), public.agent_lockedon_import(jsonb), public.agent_lockedon_undo(uuid), public.agent_lockedon_settle(uuid, jsonb) to authenticated;
revoke all on function public.lockedon_feed(text, jsonb) from public, anon, authenticated;
grant execute on function public.lockedon_feed(text, jsonb) to service_role;
revoke all on function public.map_key(text), public.map_key_street(text), public.map_point_put(text, text, double precision, double precision, text, text, jsonb), public.map_point_json(public.map_points), public.map_point_from_lookup(),
  public.lockedon_never(text), public.lockedon_text(jsonb, text, int), public.lockedon_word_stage(text), public.lockedon_name(uuid), public.lockedon_just_made(uuid), public.lockedon_homes(), public.lockedon_person_is(jsonb, uuid), public.lockedon_no_contact(uuid),
  public.lockedon_person_fill(uuid, jsonb), public.lockedon_person_make(jsonb), public.lockedon_lead_person(uuid, uuid, text), public.lockedon_property_put(jsonb, timestamptz, jsonb, text, uuid, boolean), public.lockedon_take(jsonb, jsonb),
  public.lockedon_run(jsonb, uuid), public.lockedon_touched(regclass, uuid, timestamptz) from public, anon, authenticated;$mig$;

  -- ── applying 082 changes nothing already here ──
  foreach t in array array['properties', 'leads', 'crm_contacts', 'crm_contact_methods', 'crm_property_links', 'council_lookups', 'property_timelines', 'agreements', 'signatures', 'person_links'] loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x;
    out := out || 'no row of ' || t || ' changed: ' || (x = before_->>t) || '; ';
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (tims || inner_ || 'lockedon_feed'::text);
  out := out || 'no other function, or its grants, changed: ' || (x = fns_before) || '; ';
  out := out || 'the functions 082 makes are the ones named: ' || ((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text)) = cardinality(tims || inner_) + 1) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname not in ('map_point_from_lookup', 'touch_map_points', 'touch_lockedon_records');
  out := out || 'no other trigger changed: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename not in ('map_points', 'lockedon_records');
  out := out || 'no other policy changed: ' || (x = pol_before) || '; ';
  out := out || 'Tim''s functions: definer, search path public, signed-in only: ' || (select bool_and(p.prosecdef and 'search_path=public' = any (p.proconfig) and has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims)) || '; ';
  out := out || 'the inner ones: nobody, search path public: ' || (select bool_and('search_path=public' = any (p.proconfig) and not has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (inner_)) || '; ';
  out := out || 'the feed: the service role only: ' || (has_function_privilege('service_role', 'public.lockedon_feed(text,jsonb)', 'EXECUTE') and not has_function_privilege('authenticated', 'public.lockedon_feed(text,jsonb)', 'EXECUTE') and not has_function_privilege('anon', 'public.lockedon_feed(text,jsonb)', 'EXECUTE')) || '; ';
  out := out || 'nothing 082 makes is open to everyone: ' || (not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text) and a.grantee = 0)
      and (select bool_and(p.proacl is not null) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text))) || '; ';
  out := out || 'both tables: row security on, read only: ' || (select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'SELECT') and not has_table_privilege('authenticated', c.oid, 'INSERT') and not has_table_privilege('authenticated', c.oid, 'UPDATE') and not has_table_privilege('authenticated', c.oid, 'DELETE') and not has_table_privilege('anon', c.oid, 'SELECT'))
      from pg_class c where c.oid in ('public.map_points'::regclass, 'public.lockedon_records'::regclass)) || '; ';
  out := out || 'the feed''s secret is made, and no map setting is: ' || ((select length(value) from public.app_secrets where name = 'lockedon_feed') = 64 and not exists (select 1 from public.app_secrets where name = 'map_tiles')) || '; ';
  out := out || 'every point comes from a good lookup, one a home: ' || (not exists (select 1 from public.map_points m where m.came_from <> 'lookup' or m.state <> 'found' or not exists (select 1 from public.council_lookups c where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and public.map_key(c.asked) = m.addr_key))) || '; ';
  out := out || 'and none was missed: ' || (not exists (select 1 from public.council_lookups c where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and public.map_key(c.asked) is not null and not exists (select 1 from public.map_points m where m.addr_key = public.map_key(c.asked)))) || '; ';

  -- ── the key ──
  out := out || 'the key is the portal''s own: ' || (public.map_key('9001 Rbmap Street, Rbvale') = replace(public.sales_prop_key('9001 Rbmap Street, Rbvale'), '|', ' ') and public.map_key('9001 rbmap st, Rbvale, Dunedin 9012') = public.map_key('9001 Rbmap Street, Rbvale')
    and public.map_key('9001 Rbmap Street Rbvale') = public.map_key('9001 Rbmap Street, Rbvale') and public.map_key('Unit 2, 9001 Rbmap Street, Rbvale') <> public.map_key('9001 Rbmap Street, Rbvale') and public.map_key('Rbmap Street, Rbvale') is null and public.map_key('') is null) || '; ';

  -- ── who may ask ──
  perform set_config('request.jwt.claims', stranger, true);
  n := 0;
  begin perform public.agent_pipeline(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale"}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon(); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon_check('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon_import('{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon_undo(gen_random_uuid()); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  begin perform public.agent_lockedon_settle(gen_random_uuid(), '{}'); exception when others then if sqlerrm = 'Agent only' then n := n + 1; end if; end;
  out := out || 'anyone else is refused by all seven: ' || (n = 7) || '; ';
  perform set_config('request.jwt.claims', agent, true);

  -- ── points ──
  j := public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","state":"check","from":"finder","options":[{"index":0,"label":"9001 Rbmap Street","finder":"orc"},{"index":"x","label":"no"}]}');
  out := out || 'an unsure answer is kept as one to pick from: ' || (j->>'state' = 'check' and jsonb_array_length(j->'options') = 1 and j->>'lon' is null) || '; ';
  j := public.agent_map_point('{"address":"9001 rbmap st, Rbvale","state":"found","lon":170.5,"lat":-45.9,"matched":"9001 Rbmap Street"}');
  out := out || 'the one picked is its point, still one row: ' || (j->>'state' = 'found' and (j->>'lon')::float = 170.5 and (select count(*) from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale')) = 1) || '; ';
  perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","state":"none"}');
  out := out || 'a later empty answer does not take it away: ' || ((select state from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale')) = 'found') || '; ';
  perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","from":"hand","lon":170.51,"lat":-45.91}');
  perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","state":"found","lon":170.6,"lat":-45.8}');
  insert into public.council_lookups (asked, matched_address, status, result, created_by) values ('9001 Rbmap Street, Rbvale', '9001 Rbmap Street', 'ok', '{"point":{"x":170.7,"y":-45.7,"wkid":4326}}', 'rb'), ('9002 Rbmap Street, Rbvale', '9002 Rbmap Street', 'ok', '{"point":{"x":170.52,"y":-45.92,"wkid":4326}}', 'rb'),
    ('9003 Rbmap Street, Rbvale', null, 'ok', '{"point":{"x":1406000,"y":4917000,"wkid":2193}}', 'rb'), ('9004 Rbmap Street, Rbvale', null, 'weak', '{"point":{"x":170.52,"y":-45.92,"wkid":4326}}', 'rb'), ('9005 Rbmap Street, Rbvale', null, 'ok', '{"point":{"x":"no","y":{},"wkid":4326}}', 'rb');
  out := out || 'a pin by hand is never written over: ' || ((select lon from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale')) = 170.51) || '; ';
  out := out || 'a new lookup gives its point, and one not in 4326, unsure or broken gives none, and is still kept: ' || (exists (select 1 from public.map_points where addr_key = public.map_key('9002 Rbmap Street, Rbvale') and came_from = 'lookup' and lat = -45.92)
    and not exists (select 1 from public.map_points where addr_key in (public.map_key('9003 Rbmap Street, Rbvale'), public.map_key('9004 Rbmap Street, Rbvale'), public.map_key('9005 Rbmap Street, Rbvale'))) and (select count(*) from public.council_lookups where created_by = 'rb') = 5) || '; ';
  n := 0;
  begin perform public.agent_map_point('{"address":"Rbmap Street, Rbvale","lon":170.5,"lat":-45.9}'); exception when others then n := n + 1; end;
  begin perform public.agent_map_point('{"address":"9006 Rbmap Street, Rbvale","lon":10,"lat":50}'); exception when others then n := n + 1; end;
  begin perform public.agent_map_point('{"address":"9006 Rbmap Street, Rbvale","from":"hand","state":"none"}'); exception when others then n := n + 1; end;
  begin perform public.agent_map_point('{"address":"9006 Rbmap Street, Rbvale","from":"lookup","lon":170.5,"lat":-45.9}'); exception when others then n := n + 1; end;
  out := out || 'no number, not in New Zealand, an empty pin and a made-up source are refused: ' || (n = 4) || '; ';
  perform public.agent_map_point('{"address":"9001 Rbmap Street, Rbvale","forget":true}');
  out := out || 'look again takes the row off: ' || (not exists (select 1 from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale'))) || '; ';

  -- ── the pipeline ──
  insert into public.properties (address, stage) values ('9010 Rbmap Street, Rbvale', 'questionnaire') returning id into p1;
  insert into public.properties (address, stage) values ('9011 Rbmap Street, Rbvale', 'agreement') returning id into p2;
  insert into public.properties (address, stage) values ('9012 Rbmap Street, Rbvale', 'live') returning id into p3;
  insert into public.properties (address, stage) values ('9013 Rbmap Street, Rbvale', 'appraisal') returning id into p4;
  insert into public.record_shelf (kind, record_id, state, label) values ('property', p4, 'removed', 'rb');
  insert into public.agreements (property_id, address, status, countersigned_at) values (p2, '9011 Rbmap Street, Rbvale', 'countersigned', now()) returning id into ag;
  update public.properties set stage = 'signed' where id = p2 and stage <> 'signed';
  insert into public.property_people (property_id, legal_name, email) values (p1, 'Ana Rbmapowner', 'rb-pm-ana@example.com');
  l1 := (public.agent_lead_create('{"kind":"seller","address":"9014 Rbmap Street, Rbvale","notes":"Rb note"}')->>'id')::uuid;
  l2 := (public.agent_lead_create('{"kind":"buyer","place":"Rb buyer","name":"Bo Rbmapbuyer","email":"rb-pm-bo@example.com"}')->>'id')::uuid;
  select contact_id into c1 from public.leads where id = l2;
  insert into public.crm_tasks (title, due_at, property_id) values ('Rb later', now() + interval '9 days', p1), ('Rb first', now() - interval '3 days', p1);
  with m as (insert into public.crm_communications (channel, occurred_at, summary) values ('call', now() - interval '2 days', 'rb') returning id) insert into public.crm_communication_links (communication_id, property_id) select id, p1 from m;
  insert into public.crm_profiles (contact_id, profile_type, lead_id, suburbs) values (c1, 'buyer', l2, array['Rbvale', 'Rbhill']);
  j := public.agent_pipeline();
  select h into j2 from jsonb_array_elements(j->'homes') h where h->>'property_id' = p1::text;
  out := out || 'a file with no countersigned agreement is an Appraisal, with its owner: ' || (j2->>'pk' = 'appr' and j2->'people'->0->>'name' = 'Ana Rbmapowner' and position('rb-pm-ana@example.com' in j2->>'find') > 0) || '; ';
  out := out || 'its first thing due, its tasks and the last time in touch come with it: ' || (j2->'step'->>'title' = 'Rb first' and (j2->>'tasks_open')::int = 2 and (j2->>'tasks_overdue')::int = 1 and (j2->>'last_touch')::timestamptz = now() - interval '2 days') || '; ';
  out := out || 'a countersigned agreement not live is Coming to market: ' || (exists (select 1 from jsonb_array_elements(j->'homes') h where h->>'property_id' = p2::text and h->>'pk' = 'list')) || '; ';
  out := out || 'live and removed files are not in it: ' || (not exists (select 1 from jsonb_array_elements(j->'homes') h where h->>'property_id' in (p3::text, p4::text))) || '; ';
  out := out || 'an open seller lead has its key and note: ' || (j->'leads'->l1::text->>'key' = public.map_key('9014 Rbmap Street, Rbvale') and j->'leads'->l1::text->>'note' = 'Rb note') || '; ';
  out := out || 'a buyer has only the suburbs recorded: ' || (j->'leads'->l2::text->'suburbs' = '["Rbvale","Rbhill"]'::jsonb) || '; ';
  out := out || 'the background map is not set: ' || (j->'tiles' = 'null'::jsonb) || '; ';
  out := out || 'looking around from a live file works, from a removed one does not: ' || (public.agent_pipeline(p3)->'near'->>'key' = public.map_key('9012 Rbmap Street, Rbvale')) || '; ';
  begin perform public.agent_pipeline(p4); out := out || 'A REMOVED FILE WAS LOOKED AROUND FROM; '; exception when others then null; end;

  -- ── the import: the check list keeps nothing ──
  c2 := (public.agent_lead_person(l1, '{"as":"main","name":"Cy Rbmapone","phone":"021 000 0071"}')->>'contact_id')::uuid;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Di Rbmapmail', 'rb', 'opted_in', 'contact') returning id into c3;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c3, 'email', 'rb-pm-di@example.com', 'rb');
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Ed Rbmapshare', 'rb', 'unknown', 'lead') returning id into c4;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Flo Rbmapshare', 'rb', 'unknown', 'lead') returning id into c5;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c4, 'mobile', '021 000 0072', 'rb'), (c5, 'mobile', '021 000 0072', 'rb');
  req := jsonb_build_object('said_at', said, 'words', words, 'rows', '[
    {"n":1,"id":"RB1","status":"Prospect","address":"9020 Rbmap Street, Rbvale","name":"Gus Rbmapnew","email":"rb-pm-gus@example.com","phone":"021 000 0073","client_id":"RBC1"},
    {"n":2,"id":"RB2","status":"Appraised","address":"9021 Rbmap Street, Rbvale","name":"Di Rbmapmail","email":"rb-pm-di@example.com","phone":"021 000 0074","dnc":"Yes","client_id":"RBC2"},
    {"n":3,"id":"RB3","status":"Prospect","address":"9022 Rbmap Street, Rbvale","name":"Ed Rbmapshare","phone":"021 000 0072"},
    {"n":4,"id":"RB4","status":"Prospect","address":"9023 Rbmap Street, Rbvale","name":"Di Rbmapmail"},
    {"n":5,"id":"RB5","status":"Sold","address":"9024 Rbmap Street, Rbvale","name":"Hal Rbmapsold","email":"rb-pm-hal@example.com"},
    {"n":6,"id":"RB6","status":"Old","address":"9025 Rbmap Street, Rbvale"},
    {"n":7,"id":"RB7","status":"Prospect","address":"9014 Rbmap Street, Rbvale","name":"Cy Rbmapone","phone":"+64 21 000 0071","email":"rb-pm-cy@example.com"},
    {"n":8,"id":"RB8","status":"Prospect","address":"9010 Rbmap Street, Rbvale","name":"Someone Rbmapelse"},
    {"n":9,"id":"RB9","status":"Prospect","address":"Rbmap Street"},
    {"n":10,"id":"RB10","status":"Unheard of","address":"9026 Rbmap Street, Rbvale"},
    {"n":11,"id":"RB11","status":"Signed up","address":"9027 Rbmap Street, Rbvale","name":"Gus Rbmapnew","email":"rb-pm-gus@example.com"},
    {"n":12,"id":"RB12","status":"Prospect","address":"9028 Rbmap Street, Rbvale","name":"Ivy and Jo Rbmaptwo","email":"rb-pm-two@example.com"},
    {"n":13,"id":"RB13","status":"Prospect","address":"9013 Rbmap Street, Rbvale"},
    {"n":14,"id":"RB14","status":"Prospect","address":"9010 Rbmap Street, Rbother"},
    {"n":15,"id":"RB15","status":"Prospect","address":"9029 Rbmap Street, Rbvale","name":"Di Rbmapother","email":"rb-pm-di@example.com"}]'::jsonb);
  counts_before := jsonb_build_object('l', (select count(*) from public.leads), 'p', (select count(*) from public.properties), 'c', (select count(*) from public.crm_contacts), 'm', (select count(*) from public.crm_contact_methods), 'h', (select count(*) from public.crm_contact_changes), 'r', (select count(*) from public.lockedon_records));
  j := public.agent_lockedon_check(req);
  out := out || 'the check list keeps nothing: ' || (counts_before = jsonb_build_object('l', (select count(*) from public.leads), 'p', (select count(*) from public.properties), 'c', (select count(*) from public.crm_contacts), 'm', (select count(*) from public.crm_contact_methods), 'h', (select count(*) from public.crm_contact_changes), 'r', (select count(*) from public.lockedon_records))) || '; ';
  select string_agg((q->>'n') || (q->>'is'), ' ' order by (q->>'n')::int) into x from jsonb_array_elements(j->'rows') q;
  if x <> '1new 2new 3check 4check 5out 6out 7here 8here 9check 10check 11new 12check 13check 14check 15check' then out := out || 'THE CHECK LIST SAID ' || x || '; '; end if;
  out := out || 'new, here, to check and left out, with counts: ' || (j->'counts' = '{"here":2,"new":3,"check":8,"out":2}'::jsonb) || '; ';
  begin perform public.agent_lockedon_import(req); out := out || 'BROUGHT IN WITHOUT A CHECK LIST; '; exception when others then null; end;
  begin perform public.agent_lockedon_import(req || '{"mark":"0"}'); out := out || 'BROUGHT IN AGAINST ANOTHER CHECK LIST; '; exception when others then out := out || 'a list that has changed since is refused: ' || (sqlerrm like 'Something changed%') || '; '; end;

  -- ── Bring them in ──
  j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark')); run_ := (j2->>'run')::uuid;
  out := out || 'it does what the check list said: ' || (j2->'rows' = j->'rows') || '; ';
  select l.id into l3 from public.leads l where l.place = '9020 Rbmap Street, Rbvale';
  out := out || 'a new prospect is a seller lead with LockedOn in its note and the date set, at a place and not a property file: ' || (exists (select 1 from public.leads l join public.properties p on p.id = l.property_id where l.id = l3 and l.kind = 'seller' and l.status = 'open' and l.notes like 'LockedOn: Prospect.%' and l.lockedon_added_at is not null and p.profile_only and l.became_file_at is null)) || '; ';
  select contact_id into c1 from public.leads where id = l3;
  out := out || 'its person is new, their details marked found in LockedOn: ' || (exists (select 1 from public.crm_contacts c where c.id = c1 and c.relationship = 'lead' and c.lockedon_client_id = 'RBC1') and (select count(*) from public.crm_contact_methods m where m.contact_id = c1 and m.got = 'found' and m.found_where = 'LockedOn') = 2) || '; ';
  out := out || 'the same new person on two homes is one record: ' || ((select contact_id from public.leads where place = '9027 Rbmap Street, Rbvale') = c1 and (select count(*) from public.crm_contacts where display_name = 'Gus Rbmapnew') = 1) || '; ';
  out := out || 'someone here is matched, their blank number filled, their email kept: ' || ((select contact_id from public.leads where place = '9021 Rbmap Street, Rbvale') = c3 and (select count(*) from public.crm_contact_methods where contact_id = c3) = 2 and (select lockedon_client_id from public.crm_contacts where id = c3) = 'RBC2') || '; ';
  out := out || 'do not contact is carried across, on every way to reach them: ' || ((select status || marketing_consent from public.crm_contacts where id = c3) = 'do_not_contactopted_out' and not exists (select 1 from public.crm_contact_methods where contact_id = c3 and opted_out_at is null) and exists (select 1 from public.crm_contact_changes where contact_id = c3 and what = 'consent')) || '; ';
  out := out || 'a lead already here keeps its person and gains only the blank email: ' || ((select contact_id from public.leads where id = l1) = c2 and (select count(*) from public.crm_contact_methods where contact_id = c2) = 2 and (select notes from public.leads where id = l1) = 'Rb note' and (select count(*) from public.leads where property_id = (select property_id from public.leads where id = l1)) = 1) || '; ';
  out := out || 'a property file is never changed, and gets no lead or person: ' || (not exists (select 1 from public.leads where property_id = p1) and not exists (select 1 from public.crm_contacts where display_name = 'Someone Rbmapelse') and (select stage from public.properties where id = p1) = 'questionnaire') || '; ';
  out := out || 'a sold home makes no lead, though its word was given Lead, and keeps no name: ' || (not exists (select 1 from public.leads where place = '9024 Rbmap Street, Rbvale') and (select state = 'out' and fields = '{}'::jsonb from public.lockedon_records where lockedon_id = 'RB5')) || '; ';
  out := out || 'nothing to check was made or joined: ' || (not exists (select 1 from public.properties where address in ('9022 Rbmap Street, Rbvale', '9023 Rbmap Street, Rbvale', '9026 Rbmap Street, Rbvale', '9028 Rbmap Street, Rbvale', '9010 Rbmap Street, Rbother', '9029 Rbmap Street, Rbvale'))) || '; ';
  out := out || 'a settled row keeps no name, email or number: ' || (not exists (select 1 from public.lockedon_records where state <> 'check' and (fields ? 'name' or fields ? 'email' or fields ? 'phone' or fields ? 'address'))) || '; ';
  out := out || 'LockedOn''s stage is read with the lead: ' || (public.agent_pipeline()->'leads'->((select id from public.leads where place = '9021 Rbmap Street, Rbvale')::text)->>'lo' = 'appr') || '; ';
  j := public.agent_lockedon_check(req);
  out := out || 'the same file again brings in nothing: ' || (j->'counts'->>'new' = '0' and (j->'counts'->>'here')::int = 5) || '; ';
  j := public.agent_lockedon();
  out := out || 'eight wait, with the people and homes to choose from, and one run to undo: ' || (j->>'waiting' = '8' and jsonb_array_length(j->'checks') = 8 and j->'runs'->0->>'run' = run_::text
    and exists (select 1 from jsonb_array_elements(j->'checks') q, jsonb_array_elements(q->'asks') a where a->>'ask' = 'person' and a->'options' @> jsonb_build_array(jsonb_build_object('id', c4, 'label', 'Ed Rbmapshare')))
    and exists (select 1 from jsonb_array_elements(j->'checks') q, jsonb_array_elements(q->'asks') a where a->>'ask' = 'property' and a->'options' @> jsonb_build_array(jsonb_build_object('id', p1, 'label', '9010 Rbmap Street, Rbvale')))) || '; ';
  out := out || 'the words chosen are remembered, never one for sold: ' || (j->'words'->>'prospect' = 'lead' and j->'words'->>'signed up' = 'list' and not j->'words' ? 'sold') || '; ';

  -- ── settling ──
  select id into rid from public.lockedon_records where lockedon_id = 'RB3';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('person', c4));
  out := out || 'the person chosen: the lead is made with them: ' || (j->>'is' = 'new' and (select contact_id from public.leads where place = '9022 Rbmap Street, Rbvale') = c4 and (select run_id is null and not fields ? 'phone' from public.lockedon_records where id = rid)) || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RB9';
  j := public.agent_lockedon_settle(rid, '{"address":"9030 Rbmap Street, Rbvale"}');
  out := out || 'the address put right: ' || (j->>'is' = 'new' and exists (select 1 from public.leads where place = '9030 Rbmap Street, Rbvale')) || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RB14';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('property', p1));
  out := out || 'the same home, said by Tim: ' || (j->>'is' = 'here' and (select property_id from public.lockedon_records where id = rid) = p1) || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RB10';
  j := public.agent_lockedon_settle(rid, '{"stage":"appr"}');
  out := out || 'a word chosen, and remembered: ' || (j->>'is' = 'new' and public.lockedon_word_stage('unheard OF') = 'appr') || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RB4';
  j := public.agent_lockedon_settle(rid, '{"out":true}');
  out := out || 'left out, with nothing of them kept: ' || (j->>'is' = 'out' and (select state = 'out' and fields = '{}'::jsonb from public.lockedon_records where id = rid)) || '; ';
  begin perform public.agent_lockedon_settle(rid, '{"out":true}'); out := out || 'SETTLED TWICE; '; exception when others then null; end;
  select id into rid from public.lockedon_records where lockedon_id = 'RB15';
  j := public.agent_lockedon_settle(rid, '{"person":"new"}');
  out := out || 'someone else with the same email, said by Tim: ' || (j->>'is' = 'new' and (select count(*) from public.crm_contacts where display_name = 'Di Rbmapother') = 1) || '; ';

  -- ── Undo ──
  insert into public.crm_tasks (title, lead_id, created_at, updated_at) values ('Rb call', l3, now() + interval '1 minute', now() + interval '1 minute') returning id into rid2;
  begin perform public.agent_lockedon_undo(run_); out := out || 'UNDONE THOUGH A TASK HAD BEEN ADDED; '; exception when others then out := out || 'a step added since holds the import, and it says where: ' || (sqlerrm like 'Something has been added at 9020%') || '; '; end;
  delete from public.crm_tasks where id = rid2;
  j := public.agent_lockedon_undo(run_);
  out := out || 'undone: its leads, places and new person gone: ' || (not exists (select 1 from public.leads where place in ('9020 Rbmap Street, Rbvale', '9021 Rbmap Street, Rbvale', '9027 Rbmap Street, Rbvale')) and not exists (select 1 from public.properties where address in ('9020 Rbmap Street, Rbvale', '9021 Rbmap Street, Rbvale', '9027 Rbmap Street, Rbvale'))
    and not exists (select 1 from public.crm_contacts where id = c1) and not exists (select 1 from public.lockedon_records where run_id = run_)) || '; ';
  out := out || 'the blanks it filled are blank again: ' || ((select count(*) from public.crm_contact_methods where contact_id = c3) = 1 and (select lockedon_client_id is null from public.crm_contacts where id = c3) and (select count(*) from public.crm_contact_methods where contact_id = c2) = 1 and (select lockedon_added_at is null and contact_id = c2 from public.leads where id = l1)) || '; ';
  out := out || 'do not contact stays: ' || ((select status || marketing_consent from public.crm_contacts where id = c3) = 'do_not_contactopted_out') || '; ';
  out := out || 'what Tim settled himself stays: ' || (exists (select 1 from public.leads where place = '9022 Rbmap Street, Rbvale') and exists (select 1 from public.leads where place = '9030 Rbmap Street, Rbvale')) || '; ';

  -- ── the feed ──
  select value into sec from public.app_secrets where name = 'lockedon_feed';
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  out := out || 'the wrong secret, or none, is refused: ' || (public.lockedon_feed('no', '{"type":"property","id":"RBF1"}')->>'refused' = 'secret' and public.lockedon_feed('', '{}')->>'refused' = 'secret' and public.lockedon_feed(null, '{}')->>'refused' = 'secret') || '; ';
  out := out || 'a message with no id, kind or time is refused: ' || (public.lockedon_feed(sec, '{"type":"property"}')->>'refused' = 'fields' and public.lockedon_feed(sec, '{"type":"offer","id":"1"}')->>'refused' = 'fields' and public.lockedon_feed(sec, '{"type":"property","id":"RBF1"}')->>'refused' = 'said_at') || '; ';
  -- (the words come from what Tim has chosen before: here, on a row of his own)
  insert into public.lockedon_records (kind, lockedon_id, status, stage, said_at, state, came, updated_at) values ('property', 'RBW1', 'Rb prospect', 'lead', said, 'out', 'file', now());
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now() - interval '2 hours', 'status', 'Rb prospect', 'address', '9040 Rbmap Street, Rbvale', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com'));
  select l.id, l.contact_id into l4, c1 from public.leads l where l.place = '9040 Rbmap Street, Rbvale';
  out := out || 'a new prospect with a word he has chosen is a lead: ' || (j->>'is' = 'new' and l4 is not null and c1 is not null) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now() - interval '2 hours', 'status', 'Rb prospect', 'address', '9040 Rbmap Street, Rbvale', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com'));
  out := out || 'the same message again does nothing: ' || (j->>'is' = 'here' and (select count(*) from public.leads where place = '9040 Rbmap Street, Rbvale') = 1) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now() - interval '3 hours', 'status', 'Sold', 'address', '9040 Rbmap Street, Rbvale'));
  out := out || 'an older message never overwrites a newer one: ' || ((select status || state from public.lockedon_records where lockedon_id = 'RBF1') = 'Rb prospectadded') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now() - interval '1 hour', 'status', 'Sold', 'address', '9040 Rbmap Street, Rbvale', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com'));
  out := out || 'sold, with the lead still open: one to check, and the lead is not touched: ' || (j->>'is' = 'check' and (select status from public.leads where id = l4) = 'open') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF2', 'said_at', now(), 'status', 'Rb brand new word', 'address', '9041 Rbmap Street, Rbvale'));
  out := out || 'a word nobody has chosen for waits: ' || (j->>'is' = 'check' and not exists (select 1 from public.properties where address = '9041 Rbmap Street, Rbvale')) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'client', 'id', 'RBC9', 'said_at', now(), 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com', 'phone', '021 000 0079', 'dnc', true));
  out := out || 'a client here: number filled, LockedOn id kept, do not contact carried: ' || (j->>'is' = 'here' and (select lockedon_client_id || status from public.crm_contacts where id = c1) = 'RBC9do_not_contact' and exists (select 1 from public.crm_contact_methods where contact_id = c1 and value_norm = '0210000079')) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'client', 'id', 'RBC9', 'said_at', now() + interval '1 second', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com', 'phone', '021 000 0079', 'dnc', false));
  out := out || 'and is never lifted by a later one: ' || ((select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
  n := (select count(*) from public.crm_contacts);
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'client', 'id', 'RBC10', 'said_at', now(), 'name', 'Lee Rbmapnobody', 'email', 'rb-pm-lee@example.com'));
  out := out || 'a client the portal does not have is not brought in, and nothing of them is kept: ' || (j->>'is' = 'out' and (select count(*) from public.crm_contacts) = n and (select fields = '{}'::jsonb from public.lockedon_records where lockedon_id = 'RBC10')) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'client', 'id', 'RBC11', 'said_at', now(), 'name', 'Moe Rbmapwrong', 'email', 'rb-pm-kit@example.com', 'dnc', true));
  out := out || 'a client whose name does not match the email waits: ' || (j->>'is' = 'check') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'inspection', 'id', 'RBI1', 'said_at', now(), 'on', to_char((now() at time zone 'Pacific/Auckland')::date - 1, 'YYYY-MM-DD'), 'address', '9010 Rbmap Street, Rbvale', 'name', 'Kit Rbmapfeed', 'email', 'rb-pm-kit@example.com'));
  out := out || 'an open home visit by someone certain is Interested in, Open home, with its date, and never an owner: ' || (j->>'is' = 'here' and exists (select 1 from public.crm_property_links where contact_id = c1 and property_id = p1 and role = 'open_home_attendee' and started_on = (now() at time zone 'Pacific/Auckland')::date - 1) and not exists (select 1 from public.crm_property_links where contact_id = c1 and property_id = p1 and role = 'owner')) || '; ';
  n := (select count(*) from public.lockedon_records);
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'inspection', 'id', 'RBI2', 'said_at', now(), 'on', '2026-12-01', 'address', '9010 Rbmap Street, Rbvale', 'name', 'Nat Rbmapvisitor', 'email', 'rb-pm-nat@example.com', 'phone', '021 000 0088'));
  j2 := public.lockedon_feed(sec, jsonb_build_object('type', 'inspection', 'id', 'RBI3', 'said_at', now(), 'on', '2026-12-01', 'address', '9010 Rbmap Street, Rbvale', 'name', 'Ed Rbmapshare', 'phone', '021 000 0072'));
  out := out || 'anyone else''s visit is dropped, and nothing of it is kept: ' || (j->>'is' = 'dropped' and j2->>'is' = 'dropped' and (select count(*) from public.lockedon_records) = n and not exists (select 1 from public.crm_contacts where display_name = 'Nat Rbmapvisitor')) || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBF1', 'said_at', now(), 'deleted', true));
  out := out || 'deleted in LockedOn, with a lead here: one to check, nothing deleted: ' || (j->>'is' = 'check' and exists (select 1 from public.leads where id = l4)) || '; ';

  -- ── settling what the feed left ──
  perform set_config('request.jwt.claims', agent, true);
  select id into rid from public.lockedon_records where lockedon_id = 'RBF1';
  j := public.agent_lockedon_settle(rid, '{"seen":true}');
  out := out || 'seen, and nothing changed: ' || (j->>'is' = 'here' and (select status from public.leads where id = l4) = 'open') || '; ';
  select id into rid from public.lockedon_records where lockedon_id = 'RBC11';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('person', c4));
  out := out || 'a client put with the person chosen, do not contact with it: ' || (j->>'is' = 'here' and (select status from public.crm_contacts where id = c4) = 'do_not_contact') || '; ';

  -- ── signed records ──
  out := out || 'the signing guard is the same: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534') || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.signatures q;
  out := out || 'no signature changed: ' || (x = before_->>'signatures') || '; ';

  n := (select count(*) from regexp_matches(out, ': true;', 'g')); 
  raise exception 'ROLLBACK % right, % wrong. %', n, (select count(*) from regexp_matches(out, ': false;', 'g')) + (select count(*) from regexp_matches(out, '(^|; )[A-Z][A-Z ]{8,}', 'g')), out;
end $t$;
