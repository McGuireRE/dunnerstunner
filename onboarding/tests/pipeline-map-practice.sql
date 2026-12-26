-- Rollback test for migration 107 (the pipeline on a map, suburbs, What's nearby, LockedOn). Run with
-- onboarding/tests/pipeline-map-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. Nothing is kept: no table, index, function, trigger, secret or row.
-- Each check ends "true" when it is right; "false", or words in CAPITALS, mean something was wrong; the first line counts them.
-- Needs 099 applied first. Written to run as the practice run on LIVE (once Tim says "ready", by the thread, never the builder) as well as
-- on the local stand-in. It only reads what is already there (to show nothing stored changes) and writes invented rows of its own inside the
-- block (names Rbsomething, emails at example.com, addresses "9nnn Rbmap Street, Rbvale", numbers 021 000 00xx), all undone by the final
-- raise. Nothing is emailed or texted, and nothing calls LockedOn or LINZ. It prints true or false only: never a name, number, address, email
-- or secret from a real row.
do $t$
declare out text := ''; j jsonb; j2 jsonb; j3 jsonb; x text; y text; n int; fnn text; ok boolean;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-pm-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  tims text[] := array['agent_pipeline', 'agent_map_point', 'agent_lockedon', 'agent_lockedon_check', 'agent_lockedon_import', 'agent_lockedon_undo', 'agent_lockedon_settle', 'agent_lockedon_mark', 'agent_lockedon_lift'];
  inner_ text[] := array['map_keys', 'map_key', 'map_key_street', 'map_point_put', 'map_point_json', 'map_point_from_lookup', 'lockedon_never', 'lockedon_text', 'lockedon_word_stage', 'lockedon_name', 'lockedon_just_made', 'lockedon_homes', 'lockedon_person_is', 'lockedon_no_contact',
    'lockedon_person_fill', 'lockedon_person_make', 'lockedon_lead_person', 'lockedon_property_put', 'lockedon_take', 'lockedon_run', 'lockedon_touched',
    'map_same_house', 'lockedon_marked', 'lockedon_flagged', 'lockedon_not_for', 'lockedon_off_them', 'lockedon_details', 'lockedon_held', 'lockedon_client_put', 'lockedon_mark_key', 'lockedon_mark', 'lockedon_mark_done', 'lockedon_fit_all', 'lockedon_gave', 'lockedon_gave_rest', 'lockedon_number_moved', 'lockedon_mark_put', 'lockedon_mark_move', 'lockedon_mark_hold', 'lockedon_code', 'lockedon_reach', 'lockedon_holders', 'lockedon_names', 'lockedon_who', 'lockedon_as_left', 'lockedon_method_left', 'lockedon_hold', 'lockedon_his',
    'lockedon_not_theirs', 'lockedon_all', 'lockedon_more', 'lockedon_with', 'lockedon_each', 'lockedon_holding', 'lockedon_number', 'lockedon_own_number', 'lockedon_mark_others', 'lockedon_named', 'lockedon_back', 'lockedon_added',
    'lockedon_away', 'lockedon_nameless', 'lockedon_by', 'lockedon_mark_ways', 'lockedon_mark_own', 'lockedon_alone', 'lockedon_marked_by', 'lockedon_join',
    'lockedon_fit', 'lockedon_fits', 'lockedon_fit_of', 'lockedon_nm', 'lockedon_flag', 'lockedon_alike', 'lockedon_couple', 'lockedon_would', 'lockedon_shut', 'lockedon_settle', 'lockedon_waiting', 'lockedon_keys', 'lockedon_marks_of', 'lockedon_asked', 'lockedon_others', 'lockedon_wins', 'lockedon_said', 'lockedon_name_way', 'lockedon_flag_row', 'lockedon_on', 'lockedon_why', 'lockedon_close', 'lockedon_ask', 'lockedon_open', 'lockedon_not_them', 'lockedon_left', 'lockedon_carry', 'lockedon_repoint'];
  joins_ text[] := array['person_join_carry', 'person_join_take', 'person_carry_no', 'double_known', 'double_take', 'agent_home_double_join', 'agent_goal_double_join', 'agent_lead_people_for'];   -- 099's, 083's, 097's and 061's, with lines marked 107 added (compared without their whole-line comments, which the practice run leaves out)
  fns_before text; join_before text; trg_before text; pol_before text; sig_before text; before_ jsonb := '{}'; t text; sec text;
  p1 uuid; p2 uuid; p3 uuid; p4 uuid; p5 uuid; l1 uuid; l2 uuid; l3 uuid; l4 uuid; c1 uuid; c2 uuid; c3 uuid; c4 uuid; c5 uuid; ag uuid; run_ uuid; rid uuid; rid2 uuid; req jsonb; words jsonb := '{"prospect":"lead","appraised":"appr","signed up":"list","old":"out","sold":"lead"}';
  counts_before jsonb; said timestamptz := now() - interval '1 day';
begin
  if md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) is distinct from '760e3d102c39745128881f89f0bf8534' then
    raise exception 'STOPPED: the signing guard is not the one expected (md5 %), so nothing was run', md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)); end if;
  if to_regprocedure('public.agent_people_cards()') is null then raise exception 'STOPPED: 099 is not here, so 107 was not run'; end if;
  if to_regclass('public.map_points') is not null then raise exception 'STOPPED: 107 is already applied here'; end if;

  -- ── before 107 ──
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into fns_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (joins_);
  select string_agg(p.proname || ':' || regexp_replace(regexp_replace(pg_get_functiondef(p.oid), '\n(\s*--|\s*''email'', \(select m.value from)[^\n]*', '', 'g'), '\s+', ' ', 'g') || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into join_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins_);
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into pol_before from pg_policies q;
  foreach t in array array['properties', 'leads', 'crm_contacts', 'crm_contact_methods', 'crm_property_links', 'council_lookups', 'property_timelines', 'agreements', 'signatures', 'person_links'] loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x; before_ := before_ || jsonb_build_object(t, x);
  end loop;

  execute $mig$create function public.map_keys(p_address text) returns text[] language plpgsql immutable set search_path = public as $$   -- [the key, number and street alone], from reading the address once
declare p jsonb := public.appraisal_addr_parts(public.sales_addr_fold(p_address));
begin
  if coalesce(p->>'num', '') = '' or coalesce(p->>'street', '') = '' then return array[null, null]::text[]; end if;
  return array[left((p->>'num') || ' ' || (p->>'toks'), 300), left((p->>'num') || ' ' || (p->>'street'), 300)];
end $$;
create function public.map_key(p_address text) returns text language sql immutable set search_path = public as $$ select (public.map_keys(p_address))[1] $$;
comment on function public.map_key(text) is '107: one home''s key, from the portal''s own address matching: the same words as sales_prop_key, and an address written without a comma has one too.';
create function public.map_key_street(p_address text) returns text language sql immutable set search_path = public as $$ select (public.map_keys(p_address))[2] $$;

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
comment on table public.map_points is '107: where an address is, one row per address (map_key). lon and lat in wkid 4326. came_from: lookup (the property lookup kept it), finder (asked for the map), hand (Tim''s pin, never overwritten). state check: the finder was not sure, and options are what it offered.';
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

create function public.map_same_house(p_asked text, p_matched text) returns boolean language sql immutable set search_path = public as $$
  select coalesce((public.council_addr_key(p_asked)->>'number') = (public.council_addr_key(p_matched)->>'number'), false)
$$;

create function public.map_point_from_lookup() returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    if new.status = 'ok' and new.result->'point'->>'wkid' = '4326' and jsonb_typeof(new.result->'point'->'x') = 'number' and jsonb_typeof(new.result->'point'->'y') = 'number'
       and (new.result->'point'->>'x')::double precision between 165 and 180 and (new.result->'point'->>'y')::double precision between -48 and -34 then
      perform public.map_point_put(new.asked, case when public.map_same_house(new.asked, new.matched_address) then 'found' else 'check' end, (new.result->'point'->>'x')::double precision, (new.result->'point'->>'y')::double precision, 'lookup', new.matched_address, null);
    end if;
  exception when others then
    insert into public.shared_record_log (what, detail) values ('map_point_from_lookup', jsonb_build_object('lookup', new.id, 'error', sqlerrm));
  end;
  return null;
end $$;
create trigger map_point_from_lookup after insert on public.council_lookups for each row execute function public.map_point_from_lookup();

insert into public.map_points (addr_key, address, state, lon, lat, came_from, matched, looked_at)
select distinct on (q.k) q.k, left(public.lead_addr(q.asked), 300), case when q.same then 'found' else 'check' end, case when q.same then q.x end, case when q.same then q.y end, 'lookup', left(coalesce(q.matched_address, ''), 300), q.created_at
  from (select public.map_key(c.asked) k, c.asked, c.matched_address, c.created_at, c.id, (c.result->'point'->>'x')::double precision x, (c.result->'point'->>'y')::double precision y, public.map_same_house(c.asked, c.matched_address) same
          from public.council_lookups c
         where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and jsonb_typeof(c.result->'point'->'x') = 'number' and jsonb_typeof(c.result->'point'->'y') = 'number') q
 where q.k is not null and q.x between 165 and 180 and q.y between -48 and -34
 order by q.k, q.same desc, q.created_at desc, q.id;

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
  kind text not null check (kind in ('property', 'client', 'inspection', 'mark')),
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
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (kind, lockedon_id)
);
comment on table public.lockedon_records is '107: what LockedOn has told the portal, one row per LockedOn id and kind. fields: the few used; a name, email or number is here only while state is check. A client''s do-not-contact mark (fields.dnc) stays for good, against their LockedOn id, or against email: or phone: and a code (lockedon_code) when nobody here is them. key: and a code stands in for a file with no ids. fields.ak: the address Tim said is this home, though written another way. kind mark is the portal''s own: a contact''s id for a mark that is on them (or that he is being asked about) with each address it closed, or not: and a code for people he has said are not the marked one. stage: Tim''s choice for LockedOn''s own status word (lead, appr, list) or out. run_id: the import that first made this row, until Tim settles it.';
create index lockedon_records_lead on public.lockedon_records (lead_id) where lead_id is not null;
create index lockedon_records_property on public.lockedon_records (property_id) where property_id is not null;
create index lockedon_records_contact on public.lockedon_records (contact_id) where contact_id is not null;
create index lockedon_records_run on public.lockedon_records (run_id) where run_id is not null;
create index lockedon_records_check on public.lockedon_records (state) where state = 'check';
create index lockedon_records_left on public.lockedon_records (kind) where fields ? 'by';
create index crm_contacts_lockedon_client on public.crm_contacts (lockedon_client_id) where lockedon_client_id is not null;
create index crm_contact_methods_norm on public.crm_contact_methods (value_norm) where value_norm <> '';   -- whose an email or a number is, looked up for every row
alter table public.lockedon_records enable row level security;
create policy "lockedon_records_agent_read" on public.lockedon_records for select to authenticated using (public.is_agent());
revoke all on public.lockedon_records from public, anon, authenticated;
grant select on public.lockedon_records to authenticated;
create trigger touch_lockedon_records before update on public.lockedon_records for each row execute function public.touch_updated();

create table public.lockedon_runs (
  id uuid primary key,
  n bigint generated always as identity,
  at timestamptz not null default now(),
  rows integer not null check (rows > 0),
  leads integer not null default 0 check (leads >= 0),
  made jsonb not null default '[]'::jsonb check (jsonb_typeof(made) = 'array'),
  undone_at timestamptz,
  his uuid[] not null default '{}'
);
comment on table public.lockedon_runs is '107: one row per file part brought in from LockedOn. his: the leads, people and homes of earlier imports that Tim had changed before this one, or its Undo, wrote on them, so neither hides it. made: for each line that did something, the lead, place and person it made, the blanks it filled as it left them, and the LockedOn row as it was before (no name, email or number: codes only). n: the order they were brought in, for Undo, newest first. Emptied once undone; the row stays, so an earlier import knows that moment was LockedOn''s and not Tim''s.';
alter table public.lockedon_runs enable row level security;
create policy "lockedon_runs_agent_read" on public.lockedon_runs for select to authenticated using (public.is_agent());
revoke all on public.lockedon_runs from public, anon, authenticated;
grant select on public.lockedon_runs to authenticated;

create function public.lockedon_never(p_status text) returns boolean language sql immutable set search_path = public as $$
  select regexp_replace(lower(coalesce(p_status, '')), '(not yet|not|never|pre)[ -]+(sold|settled|live|on the market|for sale|unconditional)', '', 'g')
    ~ '\m(sold|settled|live|for sale|on the market|under offer|under contract|unconditional|conditional)\M'
$$;
create function public.lockedon_text(r jsonb, k text, n int) returns text language sql immutable set search_path = public as $$
  select left(btrim(regexp_replace(coalesce(case when jsonb_typeof(r->k) in ('string', 'number') then r->>k end, ''), '[[:cntrl:][:space:]]+', ' ', 'g')), n)
$$;
create function public.lockedon_marked(r jsonb, k text) returns boolean language sql immutable set search_path = public as $$
  select case coalesce(jsonb_typeof(r->k), 'null') when 'null' then false when 'string' then btrim(lower(r->>k), E' \t\r\n.-–—') not in ('', 'no', 'n', 'false', 'f', '0') else r->>k not in ('false', '0') end
$$;
create function public.lockedon_code(p text) returns text language plpgsql stable security definer set search_path = public as $$
declare s text;
begin
  select a.value into s from public.app_secrets a where a.name = 'lockedon_codes';
  if s is null then raise exception 'The key LockedOn''s codes are made with is missing, so nothing was saved'; end if;
  return left(encode(extensions.hmac(p, s, 'sha256'), 'hex'), 40);
end $$;
create function public.lockedon_details(r jsonb) returns text language sql stable set search_path = public as $$
  select public.lockedon_code(lower(concat_ws('|', public.lockedon_text(r, 'name', 200), public.lockedon_text(r, 'email', 200), public.lockedon_text(r, 'phone', 40))))
$$;
create function public.lockedon_reach(p_kind text, p_value text) returns text language sql immutable set search_path = public as $$
  select case when p_kind = 'email' then case when v ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then v else '' end when length(regexp_replace(v, '[^0-9]', '', 'g')) >= 7 then v else '' end from (select coalesce(public.crm_norm_value(p_kind, p_value), '') v) q
$$;
create function public.lockedon_away(p_contact uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.crm_contacts c where c.id = p_contact and c.archived_at is not null and c.archived_by is null)
$$;
create function public.lockedon_all(r jsonb, k text) returns text[] language sql immutable set search_path = public as $$
  select coalesce(array_agg(z.v order by z.o), '{}') from (select q.v, min(q.o) o from (select public.lockedon_reach(case when k = 'email' then 'email' else 'mobile' end, public.lockedon_text(r, k, case when k = 'email' then 200 else 40 end)) v, 0 o
    union all select public.lockedon_reach(case when k = 'email' then 'email' else 'mobile' end, left(e.x, 200)), e.o from jsonb_array_elements_text(case when jsonb_typeof(r->'more'->k) = 'array' then r->'more'->k else '[]' end) with ordinality e(x, o) where e.o <= 6) q where q.v <> '' group by q.v) z
$$;
create function public.lockedon_more(r jsonb) returns jsonb language sql immutable set search_path = public as $$
  select case when z.e || z.p = '{}' then '{}'::jsonb else jsonb_build_object('more', jsonb_strip_nulls(jsonb_build_object('email', case when z.e <> '{}' then to_jsonb(z.e) end, 'phone', case when z.p <> '{}' then to_jsonb(z.p) end))) end
    from (select array_remove(public.lockedon_all(r, 'email'), public.lockedon_reach('email', public.lockedon_text(r, 'email', 200))) e, array_remove(public.lockedon_all(r, 'phone'), public.lockedon_reach('mobile', public.lockedon_text(r, 'phone', 40))) p) z
$$;
create function public.lockedon_with(r jsonb, p_other jsonb) returns jsonb language sql immutable set search_path = public as $$
  select case when p_other ? 'more' then (r - 'more') || public.lockedon_more(r || jsonb_build_object('more', jsonb_build_object('email', coalesce(r->'more'->'email', '[]'::jsonb) || coalesce(p_other->'more'->'email', '[]'::jsonb),
    'phone', coalesce(r->'more'->'phone', '[]'::jsonb) || coalesce(p_other->'more'->'phone', '[]'::jsonb)))) else r end
$$;
create function public.lockedon_each(r jsonb) returns setof jsonb language sql immutable set search_path = public as $$
  select r - 'more' union all select (r - array['more', 'email', 'phone']) || jsonb_build_object(w.k, v) from (values ('email'), ('phone')) w(k) cross join lateral jsonb_array_elements_text(coalesce(public.lockedon_more(r)->'more'->w.k, '[]'::jsonb)) v
$$;
create function public.lockedon_holders(p_email text, p_phone text) returns uuid[] language sql stable set search_path = public as $$
  select array(select distinct m.contact_id from public.crm_contact_methods m where ((m.kind = 'email' and m.value_norm = nullif(public.lockedon_reach('email', p_email), '')) or (m.kind in ('mobile', 'phone') and m.value_norm = nullif(public.lockedon_reach('mobile', p_phone), ''))) and not public.lockedon_away(m.contact_id))
$$;
create function public.lockedon_holding(r jsonb) returns uuid[] language sql stable set search_path = public as $$
  select array(select h from unnest(public.lockedon_all(r, 'email')) v cross join lateral unnest(public.lockedon_holders(v, null)) h union select h from unnest(public.lockedon_all(r, 'phone')) v cross join lateral unnest(public.lockedon_holders(null, v)) h)
$$;
create function public.lockedon_nameless(r jsonb) returns boolean language sql immutable set search_path = public as $$
  select public.lockedon_text(r, 'client_id', 200) = '' and cardinality(public.lockedon_all(r, 'email')) = 0 and cardinality(public.lockedon_all(r, 'phone')) = 0
$$;
create function public.lockedon_names(p_name text) returns text[] language sql immutable set search_path = public as $$
  select case when not public.person_joint(p_name) then array[p_name] else (select array_agg(case when position(' ' in btrim(x)) > 0 then btrim(x) else btrim(x) || ' ' || regexp_replace(btrim(p_name), '^.*\s', '') end order by o) from regexp_split_to_table(p_name, '\s+(?:and|&)\s+|\s*[&+]\s*', 'i') with ordinality z(x, o) where btrim(x) <> '') end
$$;
create function public.lockedon_fit(p_names text[]) returns jsonb language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('f', case when b <> '' then left(public.lockedon_code('fit|' || a || '|' || b), 16) end,
      'p', case when b <> '' then (select jsonb_agg(left(public.lockedon_code('fit|' || left(a, g) || '|' || b), 16)) from generate_series(3, least(length(a) - 1, 14)) g) end,
      'o', left(public.lockedon_code('fit|' || a), 16), 'q', (select jsonb_agg(left(public.lockedon_code('fit|' || left(a, g)), 16)) from generate_series(3, least(length(a) - 1, 14)) g), 'one', case when b = '' then true end))), '[]'::jsonb)
    from (select distinct split_part(y.n, ' ', 1) a, case when position(' ' in y.n) > 0 then regexp_replace(y.n, '^.* ', '') else '' end b
            from (select public.norm_name(x) n from unnest(p_names) z cross join lateral unnest(public.lockedon_names(z)) x where z is not null) y where y.n <> '' and position('@' in y.n) = 0) q
$$;
create function public.lockedon_alike(p_names text[]) returns table (n int, id uuid) language sql stable set search_path = public as $$
  with n as materialized (select z.o::int o, public.norm_name(x) w, regexp_replace(public.norm_name(x), '^.* ', '') s from unnest(p_names) with ordinality z(v, o) cross join lateral unnest(public.lockedon_names(z.v)) x where btrim(coalesce(z.v, '')) <> ''),
  c as materialized (select c.id, c.display_name d, c.legal_name l, c.preferred_name p from public.crm_contacts c where (c.archived_at is null or c.archived_by is not null) and exists (select 1 from n where position(n.s in lower(concat_ws(' ', c.display_name, c.legal_name, c.preferred_name))) > 0)),
  k as materialized (select c.id, public.norm_name(x) w, regexp_replace(public.norm_name(x), '^.* ', '') s from c cross join lateral (values (c.d), (c.l), (c.p)) v(v) cross join lateral unnest(public.lockedon_names(v.v)) x where btrim(coalesce(v.v, '')) <> '')
  select distinct n.o, k.id from n join k on k.s = n.s and (k.w = n.w or public.person_short_same(k.w, n.w))
$$;
create function public.lockedon_couple(p_contact uuid, p_name text) returns boolean language sql stable set search_path = public as $$
  select public.person_joint(p_name) and exists (select 1 from public.crm_contacts c cross join lateral (values (c.display_name), (c.legal_name), (c.preferred_name)) v(v) where c.id = p_contact and public.person_joint(v.v)
    and (select array_agg(public.norm_name(x) order by public.norm_name(x)) from unnest(public.lockedon_names(v.v)) x) = (select array_agg(public.norm_name(x) order by public.norm_name(x)) from unnest(public.lockedon_names(p_name)) x))
$$;
create function public.lockedon_fits(p_a jsonb, p_b jsonb) returns boolean language sql immutable set search_path = public as $$
  select case when jsonb_array_length(coalesce(p_a, '[]'::jsonb)) = 0 or jsonb_array_length(coalesce(p_b, '[]'::jsonb)) = 0 then null else
    exists (select 1 from jsonb_array_elements(p_a) a cross join jsonb_array_elements(p_b) b
     where (a ? 'f' and b ? 'f' and (a->>'f' = b->>'f' or coalesce(b->'p' ? (a->>'f'), false) or coalesce(a->'p' ? (b->>'f'), false)))
        or ((a ? 'one' or b ? 'one') and (a->>'o' = b->>'o' or coalesce(b->'q' ? (a->>'o'), false) or coalesce(a->'q' ? (b->>'o'), false)))) end
$$;
create function public.lockedon_fit_of(p_contact uuid) returns jsonb language sql stable set search_path = public as $$
  select coalesce((select public.lockedon_fit(array[c.display_name, c.legal_name, c.preferred_name]) from public.crm_contacts c where c.id = p_contact), '[]'::jsonb)
$$;
create function public.lockedon_fit_all(p_contact uuid) returns jsonb language sql stable set search_path = public as $$
  select coalesce(jsonb_agg(distinct z), '[]'::jsonb) from public.crm_contacts c cross join lateral jsonb_array_elements(public.lockedon_fit_of(c.id)) z where c.id = p_contact or (c.archived_at is not null and c.custom->>'joined_to' = p_contact::text)
$$;
create function public.lockedon_nm(p_fields jsonb, p_fit jsonb, p_mark text default null) returns jsonb language sql immutable set search_path = public as $$
  select p_fields || case when p_mark is null then '{}'::jsonb else jsonb_build_object('m', coalesce(p_fields->'m', '{}'::jsonb) || case when not coalesce(p_fields->'m' ? p_mark, false) and (select count(*) from jsonb_object_keys(coalesce(p_fields->'m', '{}'::jsonb))) >= 6 then '{"+":[]}'::jsonb
      else jsonb_build_object(p_mark, (select case when count(*) > 6 then '["+"]'::jsonb else coalesce(jsonb_agg(w order by w), '[]'::jsonb) end from (select jsonb_array_elements_text(coalesce(p_fields->'m'->p_mark, '[]'::jsonb)) w union select coalesce(z->>'f', z->>'o') from jsonb_array_elements(coalesce(p_fit, '[]'::jsonb)) z) q)) end) end
    || case when p_fields ? 'any' or jsonb_array_length(coalesce(p_fit, '[]'::jsonb)) = 0 or q.long then '{"any":true}'::jsonb else '{}'::jsonb end
    || case when jsonb_array_length(coalesce(p_fit, '[]'::jsonb)) = 0 or q.long then '{}'::jsonb else jsonb_build_object('nm', (select jsonb_agg(distinct x) from jsonb_array_elements(coalesce(p_fields->'nm', '[]'::jsonb) || p_fit) x)) end
    from (select length((coalesce(p_fields->'nm', '[]'::jsonb) || p_fit)::text) > 3500 long) q
$$;
create function public.lockedon_others(p_fields jsonb, p_mark text, p_fit jsonb) returns boolean language sql immutable set search_path = public as $$
  select exists (select 1 from jsonb_array_elements_text(p_fields->'m'->p_mark) w where not exists (select 1 from jsonb_array_elements(p_fields->'nm') z where coalesce(z->>'f', z->>'o') = w and public.lockedon_fits(jsonb_build_array(z), p_fit)))
$$;
create function public.lockedon_gave(p_fields jsonb, r jsonb) returns jsonb language sql stable set search_path = public as $$
  select case when jsonb_array_length(a) = 0 then '{}'::jsonb else jsonb_build_object('gave', a) end from (select coalesce(jsonb_agg(z), '[]'::jsonb) a from (select distinct z from jsonb_array_elements(coalesce(p_fields->'gave', '[]'::jsonb)
    || case when not public.lockedon_marked(r, 'dnc') then '[]'::jsonb when public.lockedon_text(r, 'name', 200) = '' then '[{"o":"?"}]'::jsonb else public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)]) end) z limit 12) y) q
$$;
create function public.lockedon_gave_rest(p_fields jsonb, p_fit jsonb, p_theirs boolean) returns jsonb language sql stable set search_path = public as $$
  select jsonb_agg(z) from jsonb_array_elements(p_fields->'gave') z where not (case when z->>'o' = '?' then p_theirs else coalesce(public.lockedon_fits(jsonb_build_array(z), p_fit), p_theirs) end)
$$;
create function public.lockedon_by(r jsonb) returns text[] language sql stable set search_path = public as $$
  select array(select public.lockedon_code('by|' || v) from unnest(public.lockedon_all(r, 'email') || public.lockedon_all(r, 'phone')) v) || case when nm <> '' and public.lockedon_nameless(r) then array[public.lockedon_code('by||' || nm)] else '{}' end
    from (select public.norm_name(public.lockedon_text(r, 'name', 200)) nm) q
$$;
create function public.lockedon_name_way(p_name text) returns text language sql stable set search_path = public as $$ select 'name:' || public.lockedon_code('by||' || public.norm_name(p_name)) $$;
create function public.lockedon_not_for(p_key text, r jsonb) returns boolean language sql stable set search_path = public as $$
  select r ? 'for' and exists (select 1 from public.lockedon_records n where n.kind = 'mark' and n.lockedon_id = 'not:' || p_key and n.fields->'who' ? (r->>'for'))
$$;
create function public.lockedon_number(r jsonb) returns text language plpgsql stable set search_path = public as $$
declare cl text := public.lockedon_text(r, 'client_id', 200); fit jsonb; ns jsonb; x record; ask boolean := false;
begin
  if cl = '' then return null; end if;
  for x in select q.fields, q.state, q.contact_id from public.lockedon_records q where q.kind = 'client' and q.lockedon_id = cl and q.fields->>'dnc' = 'true' and not public.lockedon_not_for(cl, r)
      union all select q.fields, q.state, null from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true' and public.lockedon_text(q.fields, 'client_id', 200) = cl loop
    fit := coalesce(fit, public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)]));
    ns := coalesce(x.fields->'gave', '[]'::jsonb) || coalesce(x.fields->'nm', '[]'::jsonb) || public.lockedon_fit(array[public.lockedon_text(x.fields, 'name', 200)]) || public.lockedon_fit_of(x.contact_id);
    if x.fields ? 'any' or ns @> '[{"o":"?"}]' or coalesce(public.lockedon_fits(ns, fit), true) then return 'yes'; end if;
    ask := true;
  end loop;
  if ask and not public.lockedon_not_for('number:' || cl, r) and not exists (select 1 from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = 'not:number:' || cl and public.lockedon_fits(q.fields->'nm', fit)) then return 'ask'; end if;
  return null;
end $$;
create function public.lockedon_flag(r jsonb) returns text language plpgsql stable set search_path = public as $$
declare cl text := public.lockedon_text(r, 'client_id', 200); raw text := public.lockedon_text(r, 'name', 200); nm text := public.norm_name(raw); em text := public.lockedon_reach('email', public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_reach('mobile', public.lockedon_text(r, 'phone', 40));
  ke text := 'email:' || public.lockedon_code(nullif(em, '')); kh text := 'phone:' || public.lockedon_code(nullif(ph, '')); fit jsonb; x record; f boolean; free_ boolean; free_e boolean; free_p boolean; two boolean := r ? 'two'; no_ boolean := r ? 'nobody'; an boolean; any_ boolean; ae boolean := false; ap boolean := false; nu text;
begin
  if r ? 'more' then   -- (every email and number it gives, one at a time)
    for x in select public.lockedon_flag(z) says from public.lockedon_each(r) z loop if x.says = 'yes' then return 'yes'; end if; nu := coalesce(nu, x.says); end loop;
    return nu;
  end if;
  nu := public.lockedon_number(r); if nu = 'yes' then return 'yes'; end if;
  if (em <> '' or ph <> '') and exists (select 1 from public.lockedon_records q where q.kind = 'client' and q.fields->>'dnc' = 'true' and q.lockedon_id = 'mark:' || public.lockedon_details(r) and not public.lockedon_not_for(q.lockedon_id, r)) then return 'yes'; end if;
  an := nm <> '' and em = '' and ph = '' and exists (select 1 from public.lockedon_records q where q.kind = 'client' and q.fields->>'dnc' = 'true' and q.state <> 'check' and q.lockedon_id = 'mark:' || public.lockedon_details(jsonb_build_object('name', raw)));
  if em = '' and ph = '' and nm = '' then return null; end if;
  for x in select q.state, q.contact_id, q.lockedon_id = ke as mail, q.fields from public.lockedon_records q where q.kind = 'client' and q.fields->>'dnc' = 'true' and q.lockedon_id in (ke, kh) and not public.lockedon_not_for(q.lockedon_id, r) loop
    free_ := x.state <> 'matched' or cardinality(case when x.mail then public.lockedon_holders(em, null) else public.lockedon_holders(null, ph) end) = 0;
    if nm <> '' then fit := coalesce(fit, public.lockedon_fit(array[raw])); end if;
    f := (nm = '' and not (no_ and x.fields ? 'nm')) or coalesce(public.lockedon_fits(x.fields->'nm', fit), false) or (nm <> '' and jsonb_array_length(public.lockedon_fit_of(x.contact_id)) > 0 and coalesce(public.person_name_fits(x.contact_id, raw, true), false));
    any_ := not two and (x.fields ? 'any' or (public.lockedon_fits(x.fields->'nm', fit) is null and not (no_ and x.fields ? 'nm')));
    if free_ and (f or any_) then return 'yes'; end if;
    if not free_ then   -- somebody here has it, and the mark is on them: theirs when the name fits; when it came with no name, only Tim can say
      if nm <> '' and (f or any_) and public.lockedon_marked_by(x.contact_id) then if f then return 'yes'; end if; if x.mail then ae := true; else ap := true; end if; end if;
    elsif x.mail then ae := true; else ap := true; end if;
  end loop;
  for x in select q.fields from public.lockedon_records q where q.kind = 'client' and q.fields ? 'by' and q.fields->>'dnc' = 'true' and q.fields->'by' ?| public.lockedon_by(r) and not public.lockedon_not_for(q.lockedon_id, r) loop
    if nm <> '' then fit := coalesce(fit, public.lockedon_fit(array[raw])); end if;
    if em = '' and ph = '' then an := true; continue; end if;
    if (nm = '' and not (no_ and x.fields ? 'nm')) or (x.fields ? 'any' and not two) or coalesce(public.lockedon_fits(x.fields->'nm', fit), not two and not no_) then return 'yes'; end if;
    if em <> '' and x.fields->'by' ? public.lockedon_code('by|' || em) then ae := true; end if; if ph <> '' and x.fields->'by' ? public.lockedon_code('by|' || ph) then ap := true; end if;
  end loop;
  for x in select public.lockedon_text(q.fields, 'name', 200) nm, z.e1 em, z.p1 ph from public.lockedon_records q
      cross join lateral (select case when em = any (public.lockedon_all(q.fields, 'email')) then em else '' end e1, case when ph = any (public.lockedon_all(q.fields, 'phone')) then ph else '' end p1) z where q.state = 'check' and q.fields->>'dnc' = 'true'   -- (then the ones that could be, plainly, so a long list waiting stays quick)
        and ((em <> '' and position(em in lower(q.fields->>'email')) > 0) or (ph <> '' and right(regexp_replace(q.fields->>'phone', '[^0-9]', '', 'g'), 6) = right(regexp_replace(ph, '[^0-9]', '', 'g'), 6)) or q.fields ? 'more') loop
    if not ((em <> '' and x.em = em) or (ph <> '' and x.ph = ph)) then continue; end if;
    if nm <> '' and x.nm <> '' then
      if public.norm_name(x.nm) = nm or public.person_short_same(x.nm, raw) then return 'yes'; end if;
      fit := coalesce(fit, public.lockedon_fit(array[raw])); f := coalesce(public.lockedon_fits(public.lockedon_fit(array[x.nm]), fit), not two); if f then return 'yes'; end if;
    end if;
    free_e := coalesce(free_e, cardinality(public.lockedon_holders(em, null)) = 0); free_p := coalesce(free_p, cardinality(public.lockedon_holders(null, ph)) = 0);
    if not ((em <> '' and x.em = em and free_e) or (ph <> '' and x.ph = ph and free_p)) then continue; end if;
    if (nm = '' and not (no_ and x.nm <> '')) or (x.nm = '' and not two) then return 'yes'; end if;   -- (no name on one side, and nobody here has it: nothing says it is anyone else)
    if em <> '' and x.em = em and free_e then ae := true; end if; if ph <> '' and x.ph = ph and free_p then ap := true; end if;
  end loop;
  if ae and exists (select 1 from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = 'not:' || ke and public.lockedon_fits(q.fields->'nm', fit)) then ae := false; end if;
  if ap and exists (select 1 from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = 'not:' || kh and public.lockedon_fits(q.fields->'nm', fit)) then ap := false; end if;
  return case when ae or ap or an or nu = 'ask' then 'ask' end;
end $$;
create function public.lockedon_asked(r jsonb) returns text[] language sql stable set search_path = public as $$
  select case when z.a = '{}' then array[public.lockedon_name_way(public.lockedon_text(r, 'name', 200))] else z.a end
    from (select array(select 'email:' || public.lockedon_code(v) from unnest(public.lockedon_all(r, 'email')) v) || array(select 'phone:' || public.lockedon_code(v) from unnest(public.lockedon_all(r, 'phone')) v) a) z
$$;
create function public.lockedon_said(r jsonb, p_contact uuid) returns jsonb language sql stable set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object('for', p_contact)) || case when public.lockedon_text(r, 'name', 200) = '' or public.person_joint(public.lockedon_text(r, 'name', 200)) then r || coalesce((select jsonb_build_object('name', n, 'two', true) from (select coalesce(nullif(c.display_name, ''), nullif(c.legal_name, ''), c.preferred_name) n from public.crm_contacts c where c.id = p_contact) q where n <> '' and position('@' in n) = 0), case when p_contact is null or public.lockedon_text(r, 'name', 200) <> '' then '{}'::jsonb else '{"nobody":true}'::jsonb end) else r end
$$;
create function public.lockedon_flag_row(r jsonb) returns text language sql stable set search_path = public as $$
  select case when (public.lockedon_text(r, 'name', 200) = '' or public.person_joint(public.lockedon_text(r, 'name', 200))) and coalesce(r->'choices'->>'person', 'none') = 'none' then public.lockedon_flag(jsonb_build_object('client_id', public.lockedon_text(r, 'client_id', 200)))
    else public.lockedon_flag(public.lockedon_said(r, (select c.id from public.crm_contacts c where c.id::text = r->'choices'->>'person'))) end
$$;
create function public.lockedon_flagged(r jsonb) returns boolean language sql stable set search_path = public as $$ select coalesce(public.lockedon_flag(r) = 'yes', false) $$;
create function public.lockedon_own_number(p_contact uuid) returns text language sql stable set search_path = public as $$
  select public.lockedon_number(jsonb_build_object('client_id', c.lockedon_client_id, 'for', c.id, 'name', coalesce(nullif(c.display_name, ''), nullif(c.legal_name, ''), c.preferred_name))) from public.crm_contacts c where c.id = p_contact and c.lockedon_client_id is not null
$$;
create function public.lockedon_would(r jsonb, p_contact uuid) returns text language sql stable set search_path = public as $$
  select case when public.lockedon_marked(r, 'dnc') or 'yes' in (q.fl, q.own) then 'yes'
    when q.own = 'ask' or (q.fl = 'ask' and (public.lockedon_number(public.lockedon_said(r, p_contact)) = 'ask' or exists (select 1 from unnest(public.lockedon_asked(r)) w where not exists (select 1 from public.lockedon_records k where k.kind = 'mark' and k.fields->'who' ? p_contact::text and (k.lockedon_id = 'not:' || w or (w like 'name:%' and k.lockedon_id = 'not:' || public.lockedon_name_way(public.lockedon_text(public.lockedon_said(r, p_contact), 'name', 200)))))))) then 'ask' end
    from (select public.lockedon_flag(public.lockedon_said(r, p_contact)) fl, public.lockedon_own_number(p_contact) own) q
$$;
create function public.lockedon_word_stage(p_status text) returns text language sql stable set search_path = public as $$
  select x.stage from public.lockedon_records x where x.kind = 'property' and x.stage is not null and lower(x.status) = lower(btrim(coalesce(p_status, ''))) order by x.updated_at desc, x.id limit 1
$$;
create function public.lockedon_name(p_contact uuid) returns text language sql stable set search_path = public as $$
  select coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, 'Name not known') from public.crm_contacts c where c.id = p_contact
$$;

create function public.lockedon_named(p_ids jsonb) returns jsonb language sql stable set search_path = public as $$
  select jsonb_agg(public.lockedon_name(i::uuid) order by o) from jsonb_array_elements_text(coalesce(p_ids, '[]'::jsonb)) with ordinality z(i, o)
$$;

create function public.lockedon_homes() returns jsonb language sql stable set search_path = public as $$
  with h as materialized (select q.id, q.w[1] k, q.w[2] s from (select p.id, public.map_keys(p.address) w from public.properties p where p.address <> '' offset 0) q)   -- (each address read once)
  select jsonb_build_object('k', (select coalesce(jsonb_object_agg(q.k, q.i), '{}'::jsonb) from (select h.k, jsonb_agg(h.id) i from h where h.k is not null group by h.k) q),
                            's', (select coalesce(jsonb_object_agg(q.s, q.i), '{}'::jsonb) from (select h.s, jsonb_agg(h.id) i from h where h.s is not null group by h.s) q))
$$;

create function public.lockedon_person_is(r jsonb, p_lead uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare nm text := public.lockedon_text(r, 'name', 200); em text := public.lockedon_reach('email', public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_reach('mobile', public.lockedon_text(r, 'phone', 40));
  cl text := public.lockedon_text(r, 'client_id', 200); ch text := coalesce(r->'choices'->>'person', ''); e uuid[]; h uuid[]; f uuid[]; s uuid[]; one uuid; by_ text; ems text[] := array[em]; phs text[] := array[ph];
begin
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
      if nm <> '' and not public.person_name_fits(s[1], nm, true) and not public.lockedon_couple(s[1], nm) then return jsonb_build_object('is', 'check', 'why', 'LockedOn has another name for ' || public.lockedon_name(s[1]), 'options', to_jsonb(s)); end if;
      return jsonb_build_object('is', 'known', 'id', s[1], 'by', 'record');
    end if;
  end if;
  if nm = '' and em = '' and ph = '' then return '{"is":"none"}'; end if;
  if public.person_joint(nm) then return jsonb_build_object('is', 'check', 'why', 'This looks like more than one person', 'options', '[]'::jsonb); end if;
  for i in 1 .. 2 loop
    e := array(select c.id from public.crm_contacts c where c.archived_at is null and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.value_norm <> '' and m.value_norm = any (ems)) order by c.created_at, c.id);
    h := array(select c.id from public.crm_contacts c where c.archived_at is null and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and m.value_norm <> '' and m.value_norm = any (phs)) order by c.created_at, c.id);
    exit when cardinality(e) + cardinality(h) > 0 or not r ? 'more' or not public.lockedon_marked(r, 'dnc');
    ems := public.lockedon_all(r, 'email'); phs := public.lockedon_all(r, 'phone');
  end loop;
  if cardinality(e) = 0 and cardinality(h) = 0 then
    f := array(select c.id from public.crm_contacts c where c.archived_at is not null and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.value_norm <> '' and ((m.kind = 'email' and m.value_norm = any (ems)) or (m.kind in ('mobile', 'phone') and m.value_norm = any (phs)))) and not public.lockedon_away(c.id)
      order by exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.value_norm <> '' and m.value_norm = any (ems)) desc, c.created_at, c.id);
    if cardinality(f) > 0 then return jsonb_build_object('is', 'check', 'why', 'You archived ' || public.lockedon_name(f[1]) || ', who has this email or number', 'options', to_jsonb(f)); end if;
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
    s := e || array(select u from unnest(h) with ordinality z(u, o) where not u = any (e) order by o);
    return jsonb_build_object('is', 'check', 'options', to_jsonb(s), 'why', case when cardinality(e) > 1 then 'More than one person here has this email' when cardinality(e) = 0 and cardinality(h) > 1 then 'More than one person here has this number'
      when nm = '' then 'LockedOn gives no name, and the email or number is ' || public.lockedon_name(s[1]) || '''s' else 'Same ' || case when cardinality(e) > 0 then 'email' else 'number' end || ' as ' || public.lockedon_name(s[1]) || ', and the names do not match' end);
  end if;
  if nm <> '' then
    s := array(select c.id from public.lead_people lp join public.crm_contacts c on c.id = lp.contact_id where lp.lead_id = p_lead and c.archived_at is null and public.norm_name(nm) in (public.norm_name(c.display_name), public.norm_name(c.legal_name)));
    if cardinality(s) = 1 then return jsonb_build_object('is', 'known', 'id', s[1], 'by', 'name'); end if;
    s := array(select c.id from public.lockedon_alike(array[nm]) q join public.crm_contacts c on c.id = q.id where c.archived_at is null order by c.created_at, c.id limit 6);
    if cardinality(s) > 0 then return jsonb_build_object('is', 'check', 'why', 'Same name as ' || public.lockedon_name(s[1]) || ', and only the name', 'options', to_jsonb(s)); end if;
  end if;
  return '{"is":"new"}';
end $$;

create function public.lockedon_just_made(p_contact uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.crm_contacts c where c.id = p_contact and c.lead_source = 'lockedon'
    and (c.created_at = now() or (current_setting('app.lockedon_run', true) = 'on' and not exists (select 1 from public.crm_contact_changes h where h.contact_id = c.id))))
$$;


create function public.lockedon_on(p_contact uuid) returns public.lockedon_records language sql stable set search_path = public as $$
  select x from public.lockedon_records x where x.kind = 'mark' and x.lockedon_id = p_contact::text
$$;
create function public.lockedon_shut(m public.crm_contact_methods) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.lockedon_records x cross join lateral jsonb_to_recordset(x.fields->'closed') z(id uuid, at timestamptz) where x.kind = 'mark' and x.lockedon_id = m.contact_id::text and x.state <> 'out' and z.id = m.id and z.at = m.opted_out_at)
$$;
create function public.lockedon_marked_by(p_contact uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.crm_contacts c join public.lockedon_records x on x.kind = 'mark' and x.lockedon_id = c.id::text and x.state = 'matched' where c.id = p_contact and c.marketing_consent = 'opted_out')
$$;
create function public.lockedon_why(p_ask boolean) returns text language sql immutable set search_path = public as $$ select case when p_ask then 'LockedOn: off until you say if it is them' else 'LockedOn: do not contact' end $$;

create function public.lockedon_not_theirs(p_way text, p_has uuid[], p_fit jsonb) returns boolean language sql stable set search_path = public as $$
  select not exists (select 1 from unnest(p_has) h where coalesce(public.lockedon_fits(p_fit, public.lockedon_fit_of(h)), true)
    or not exists (select 1 from public.lockedon_records n where n.kind = 'mark' and n.lockedon_id = 'not:' || p_way and (n.fields->'who' ? h::text or public.lockedon_fits(n.fields->'nm', public.lockedon_fit_of(h)))))
$$;
create function public.lockedon_mark_hold(p_client text, p_emails text[], p_phones text[], p_contact uuid, p_fit jsonb, p_mark text default null) returns boolean language plpgsql security definer set search_path = public as $$
declare k text; ks text[] := '{}'; v text;
begin
  if coalesce(p_client, '') <> '' then ks := ks || p_client; end if;
  foreach v in array coalesce(p_emails, '{}') loop k := 'email:' || public.lockedon_code(public.lockedon_reach('email', v)); if public.lockedon_reach('email', v) <> '' and public.lockedon_not_theirs(k, public.lockedon_holders(v, null), p_fit) then ks := ks || k; end if; end loop;
  foreach v in array coalesce(p_phones, '{}') loop k := 'phone:' || public.lockedon_code(public.lockedon_reach('mobile', v)); if public.lockedon_reach('mobile', v) <> '' and public.lockedon_not_theirs(k, public.lockedon_holders(null, v), p_fit) then ks := ks || k; end if; end loop;
  foreach k in array ks loop
    insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, contact_id, came)
    values ('client', k, case when k = p_client then '{"dnc":true}'::jsonb else public.lockedon_nm('{"dnc":true}', p_fit, p_mark) end, 'epoch', case when p_contact is null then 'out' else 'matched' end, case when p_contact is null then 'Not in the portal' else '' end, p_contact, 'file')
    on conflict (kind, lockedon_id) do update set fields = case when k = p_client then q.fields || '{"dnc":true}' else public.lockedon_nm(q.fields || '{"dnc":true}', p_fit, p_mark) end,
      state = case when q.state = 'out' then excluded.state else q.state end, reason = case when q.state = 'out' then excluded.reason else q.reason end, contact_id = coalesce(q.contact_id, excluded.contact_id);
  end loop;
  return cardinality(ks) > 0;
end $$;
create function public.lockedon_mark_ways(p_contact uuid, p_r jsonb) returns void language plpgsql security definer set search_path = public as $$
declare k text; f jsonb := public.lockedon_fit_of(p_contact); mk text := case when p_r is not null and public.lockedon_text(p_r, 'client_id', 200) || public.lockedon_text(p_r, 'email', 200) || public.lockedon_text(p_r, 'phone', 40) <> '' then public.lockedon_mark_key(p_r) end;
begin
  if jsonb_array_length(f) = 0 or (public.lockedon_marked(p_r, 'dnc') and public.lockedon_fits(public.lockedon_fit(array[public.lockedon_text(p_r, 'name', 200)]), f) = false) or (not public.person_joint(public.lockedon_text(p_r, 'name', 200)) and (public.lockedon_marked(p_r, 'dnc') or public.lockedon_fits(public.lockedon_fit(array[public.lockedon_text(p_r, 'name', 200)]), f))) then f := f || public.lockedon_fit(array[public.lockedon_text(p_r, 'name', 200)]); end if;
  for k in select q.k || public.lockedon_code(q.v) from (select 'email:' k, unnest(public.lockedon_all(p_r, 'email')) v union select 'phone:', unnest(public.lockedon_all(p_r, 'phone'))
      union select case when m.kind = 'email' then 'email:' else 'phone:' end, public.lockedon_reach(case when m.kind = 'email' then 'email' else 'mobile' end, m.value) from public.crm_contact_methods m where m.contact_id = p_contact and m.kind in ('email', 'mobile', 'phone')) q where q.v <> '' order by 1 loop
    insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, contact_id, came) values ('client', k, public.lockedon_nm('{"dnc":true}', f, mk), 'epoch', 'matched', p_contact, 'file')
    on conflict (kind, lockedon_id) do update set fields = public.lockedon_nm(q.fields, f, mk), contact_id = coalesce(q.contact_id, p_contact) where q.contact_id is null or q.fields <> public.lockedon_nm(q.fields, f, mk);
  end loop;
end $$;
create function public.lockedon_close(p_contact uuid, p_ways text[]) returns boolean language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; g public.lockedon_records; ask boolean := p_ways is not null; b jsonb; a jsonb; shut jsonb; ch uuid; same boolean; nm boolean := not exists (select 1 from unnest(p_ways) w where w not like 'name:%'); nu boolean := not exists (select 1 from unnest(p_ways) w where w not like 'number:%');
begin
  g := public.lockedon_on(p_contact);
  if ask and g.state = 'matched' then ask := false; end if;   -- (marked already: there is nothing to ask)
  select * into c from public.crm_contacts where id = p_contact; if c.id is null then return false; end if;
  same := g.state in ('matched', 'check') and (g.state = 'matched') = (not ask) and c.marketing_consent = 'opted_out' and (ask or c.status not in ('active', 'inactive', 'archived')) and (not ask or g.fields->'ways' ?& p_ways)
    and not exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is null);
  if same then return false; end if;
  perform public.contact_take(p_contact, false);
  select * into c from public.crm_contacts where id = p_contact;
  b := public.contact_change_state(p_contact, 'consent', null);
  update public.crm_contacts x set status = case when not ask and x.status in ('active', 'inactive', 'archived') then 'do_not_contact' else x.status end,
      consent_source = case when x.marketing_consent = 'opted_out' and x.consent_source is distinct from public.lockedon_why(true) then x.consent_source else public.lockedon_why(ask) end,
      consent_at = case when x.marketing_consent = 'opted_out' then x.consent_at else now() end, marketing_consent = 'opted_out' where x.id = p_contact;
  with u as (update public.crm_contact_methods set opted_out_at = now() where contact_id = p_contact and opted_out_at is null returning id) select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'at', now())), '[]'::jsonb) into shut from u;
  a := public.contact_change_state(p_contact, 'consent', null);
  if a is distinct from b and not public.lockedon_just_made(p_contact) then
    ch := public.contact_change_put(p_contact, 'consent', null, case when ask then 'LockedOn has a do-not-contact mark with their ' || case when nm then 'name' when nu then 'LockedOn number' else 'email or number' end || ': off until you say if it is them' else 'LockedOn says do not contact' end, b, a); end if;
  insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, asks, contact_id, came)
  values ('mark', p_contact::text, jsonb_strip_nulls(jsonb_build_object('closed', shut, 'was', c.status, 'change', case when c.marketing_consent <> 'opted_out' then ch end, 'ways', case when ask then to_jsonb(p_ways) end)), now(), case when ask then 'check' else 'matched' end,
      case when ask and nm then 'LockedOn says do not contact for someone of this name, with only the name to go by' when ask and nu then 'LockedOn says do not contact for someone with the same LockedOn number, under another name' when ask then 'LockedOn says do not contact for someone with the same email or phone number, under another name' else '' end, case when ask then '[{"ask":"marked"}]'::jsonb else '[]'::jsonb end, p_contact, 'file')
  on conflict (kind, lockedon_id) do update set state = excluded.state, reason = excluded.reason, asks = excluded.asks, contact_id = excluded.contact_id, said_at = excluded.said_at,
    fields = jsonb_strip_nulls(jsonb_build_object('closed', case when q.state = 'out' then '[]'::jsonb else coalesce(q.fields->'closed', '[]'::jsonb) end || shut, 'was', case when q.state = 'out' then excluded.fields->'was' else q.fields->'was' end,
      'change', coalesce(excluded.fields->'change', case when q.state <> 'out' then q.fields->'change' end), 'by', q.fields->'by', 'ways', case when ask then (select jsonb_agg(distinct w) from jsonb_array_elements(coalesce(q.fields->'ways', '[]'::jsonb) || to_jsonb(p_ways)) w) end));
  return a is distinct from b;
end $$;
create function public.lockedon_no_contact(p_contact uuid, p_client text, p_r jsonb default null) returns boolean language plpgsql security definer set search_path = public as $$
declare new_ boolean;
begin
  perform public.lockedon_mark_hold(p_client, null, null, p_contact, null);
  if p_client <> '' and public.lockedon_text(p_r, 'name', 200) <> '' then update public.lockedon_records set fields = fields || public.lockedon_gave(fields, p_r) where kind = 'client' and lockedon_id = p_client
    and (public.lockedon_fits(public.lockedon_fit(array[public.lockedon_text(p_r, 'name', 200)]), public.lockedon_fit_of(p_contact)) or public.lockedon_fits(fields->'gave', public.lockedon_fit_of(p_contact))); end if;
  perform public.lockedon_mark_ways(p_contact, p_r);
  new_ := public.lockedon_close(p_contact, null);
  update public.lockedon_records q set fields = q.fields || jsonb_build_object('by', z.a) from (select jsonb_agg(distinct k) a from (select k from public.lockedon_records m cross join lateral jsonb_array_elements_text(m.fields->'by') k where m.kind = 'mark' and m.lockedon_id = p_contact::text union select unnest(public.lockedon_asked(p_r)) union select p_client union select public.lockedon_mark_key(p_r)) y where k <> '' and k not like 'name:%') z
    where q.kind = 'mark' and q.lockedon_id = p_contact::text and z.a is not null and q.fields->'by' is distinct from z.a;
  return new_;
end $$;
create function public.lockedon_ask(p_contact uuid, r jsonb) returns boolean language sql security definer set search_path = public as $$
  select public.lockedon_close(p_contact, case when z.n = '{}' then public.lockedon_asked(r) when public.lockedon_flag(public.lockedon_said(r, p_contact) - 'client_id') is distinct from 'ask' then z.n else public.lockedon_asked(r) || z.n end)
    from (select array(select 'number:' || public.lockedon_text(r, 'client_id', 200) where public.lockedon_number(public.lockedon_said(r, p_contact)) = 'ask'
      union select 'number:' || c.lockedon_client_id from public.crm_contacts c where c.id = p_contact and public.lockedon_own_number(c.id) = 'ask') n) z
$$;
create function public.lockedon_open(p_contact uuid, p_label text) returns int language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; g public.lockedon_records; b jsonb; was jsonb; n int; own boolean;
begin
  g := public.lockedon_on(p_contact);
  if g.id is null or g.state = 'out' then raise exception 'There is no do-not-contact mark of LockedOn''s on them now'; end if;
  perform public.contact_take(p_contact, false);
  select * into c from public.crm_contacts where id = p_contact;
  own := c.marketing_consent = 'opted_out' and coalesce(c.consent_source, '') not in (public.lockedon_why(true), public.lockedon_why(false));
  b := public.contact_change_state(p_contact, 'consent', null);
  select h.before into was from public.crm_contact_changes h where h.id::text = g.fields->>'change' and h.contact_id = p_contact;
  delete from public.lockedon_records where id = g.id;   -- (first: while it is there, nothing it closed opens: lockedon_wins)
  update public.crm_contacts x set status = case when x.status <> 'do_not_contact' then x.status when x.archived_at is not null then 'archived' else coalesce(nullif(g.fields->>'was', 'archived'), 'active') end,
      marketing_consent = case when own or x.marketing_consent <> 'opted_out' then x.marketing_consent else coalesce(was->>'state', 'unknown') end,
      consent_source = case when own or x.marketing_consent <> 'opted_out' then x.consent_source else was->>'how' end, consent_at = case when own or x.marketing_consent <> 'opted_out' then x.consent_at else (was->>'at')::timestamptz end where x.id = p_contact;
  update public.crm_contact_methods m set opted_out_at = null from jsonb_to_recordset(g.fields->'closed') z(id uuid, at timestamptz) where m.id = z.id and m.contact_id = p_contact and m.opted_out_at = z.at; get diagnostics n = row_count;
  perform public.contact_change_put(p_contact, 'consent', null, p_label || case when own then ', and their own no to emails stays' else '' end, b, public.contact_change_state(p_contact, 'consent', null));
  return n;
end $$;
create function public.lockedon_wins() returns trigger language plpgsql security definer set search_path = public as $$
declare g public.lockedon_records := public.lockedon_on(coalesce(to_jsonb(new)->>'contact_id', to_jsonb(new)->>'id')::uuid);
begin
  if g.state = 'matched' and public.is_agent() then raise exception 'LockedOn says do not contact them, and that wins. Take it off first, under Emails from you on their page, then save this'; end if;
  if g.state = 'check' and public.is_agent() then raise exception 'LockedOn may mean them by a do-not-contact mark. Say in To check, on the LockedOn page, if it is them, then save this'; end if;
  return new;
end $$;
create trigger lockedon_wins before update on public.crm_contacts for each row when (old.marketing_consent = 'opted_out' and new.marketing_consent is distinct from 'opted_out') execute function public.lockedon_wins();
create trigger lockedon_wins before update on public.crm_contact_methods for each row when (old.opted_out_at is not null and new.opted_out_at is null) execute function public.lockedon_wins();
create function public.lockedon_back() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if (public.lockedon_on(new.id)).state = 'matched' then new.status := 'do_not_contact'; end if;
  return new;
end $$;
create trigger lockedon_back before update on public.crm_contacts for each row when (old.archived_at is not null and new.archived_at is null) execute function public.lockedon_back();
create function public.lockedon_added() returns trigger language plpgsql security definer set search_path = public as $$
declare g public.lockedon_records; at_ timestamptz;
begin
  if new.opted_out_at is not null or not public.is_agent() or (tg_op = 'UPDATE' and new.value_norm = old.value_norm) then return null; end if;
  g := public.lockedon_on(new.contact_id);
  if g.state in ('matched', 'check') then
    at_ := coalesce((select max(z.at) from jsonb_to_recordset(g.fields->'closed') z(id uuid, at timestamptz) where z.id = new.id), now());
    update public.crm_contact_methods set opted_out_at = at_ where id = new.id;
    update public.lockedon_records q set fields = q.fields || jsonb_build_object('closed', (select coalesce(jsonb_agg(z), '[]'::jsonb) from jsonb_array_elements(coalesce(q.fields->'closed', '[]'::jsonb)) z where z->>'id' <> new.id::text) || jsonb_build_object('id', new.id, 'at', at_)) where q.id = g.id;
  elsif new.kind in ('email', 'mobile', 'phone') and (tg_op = 'UPDATE' or new.source = 'lead') and new.found_where is distinct from 'LockedOn' and pg_try_advisory_xact_lock(hashtext('lockedon')) then
    if exists (select 1 from public.crm_contact_methods m join public.lockedon_records n on n.kind = 'mark' and n.lockedon_id = 'not:' || case when new.kind = 'email' then 'email:' else 'phone:' end || public.lockedon_code(new.value_norm) and n.fields->'who' ? m.contact_id::text
        where m.contact_id <> new.contact_id and m.value_norm = new.value_norm and public.lockedon_fits(public.lockedon_fit_of(m.contact_id), public.lockedon_fit_of(new.contact_id))) then return null; end if;
    if public.lockedon_would(jsonb_build_object('name', (select coalesce(nullif(c.display_name, ''), nullif(c.legal_name, ''), c.preferred_name) from public.crm_contacts c where c.id = new.contact_id), case when new.kind = 'email' then 'email' else 'phone' end, new.value), new.contact_id) = 'yes' then
      perform public.lockedon_no_contact(new.contact_id, null); end if;
  end if;
  return null;
end $$;
create trigger lockedon_added after insert or update of value on public.crm_contact_methods for each row execute function public.lockedon_added();
create function public.lockedon_not_them(p_ways text[], p_contact uuid) returns void language plpgsql security definer set search_path = public as $$
declare k text; who boolean; f jsonb := public.lockedon_fit_of(p_contact);
begin
  foreach k in array coalesce(p_ways, '{}') loop
    who := k like 'name:%' or jsonb_array_length(f) = 0;
    insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, came) values ('mark', 'not:' || k, case when who then jsonb_build_object('who', jsonb_build_array(p_contact)) else jsonb_build_object('nm', f) end, now(), 'out', 'file')
    on conflict (kind, lockedon_id) do update set fields = q.fields || case when who then jsonb_build_object('who', coalesce(q.fields->'who', '[]'::jsonb) - p_contact::text || jsonb_build_array(p_contact))
      else jsonb_build_object('nm', (select jsonb_agg(z.x) from (select y.x from (select distinct x from jsonb_array_elements(coalesce(q.fields->'nm', '[]'::jsonb) || (excluded.fields->'nm')) x) y limit 12) z)) end;
  end loop;
end $$;

create function public.lockedon_person_fill(p_contact uuid, r jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; nm text := public.lockedon_text(r, 'name', 200); em text := lower(public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_text(r, 'phone', 40); cl text := public.lockedon_text(r, 'client_id', 200);
  mid uuid; b jsonb; out_ jsonb := '{}'::jsonb; ms jsonb := '[]'::jsonb; v text; k text; fl text := public.lockedon_would(r, p_contact);
begin
  perform public.contact_take(p_contact, false);
  select * into c from public.crm_contacts where id = p_contact;
  if c.id is null or c.archived_at is not null then raise exception 'Person not found'; end if;
  if cl <> '' and c.lockedon_client_id is null then update public.crm_contacts set lockedon_client_id = cl where id = c.id; out_ := out_ || jsonb_build_object('client_id', cl); end if;
  if nm <> '' and not public.person_joint(nm) and coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name) is null then
    b := public.contact_change_state(c.id, 'names', null);
    update public.crm_contacts set display_name = nm where id = c.id;
    if not public.lockedon_just_made(c.id) then perform public.contact_change_put(c.id, 'names', null, 'Name from LockedOn: ' || public.contact_lbl(nm), b, public.contact_change_state(c.id, 'names', null)); end if; out_ := out_ || jsonb_build_object('name', public.lockedon_code(nm));
  end if;
  foreach k in array array['email', 'phone'] loop
    v := case when k = 'email' then em else ph end;
    if public.lockedon_reach(case when k = 'email' then 'email' else 'mobile' end, v) = '' then continue; end if;
    if exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and (m.kind = k or (k = 'phone' and m.kind = 'mobile'))) then continue; end if;
    if exists (select 1 from public.crm_contact_methods m where m.contact_id <> c.id and m.value_norm = public.crm_norm_value(case when k = 'email' then 'email' else 'mobile' end, v) and not public.lockedon_away(m.contact_id)) then continue; end if;
    mid := public.lead_method(c.id, k, v, null, 'found', 'LockedOn', null);
    if not public.lockedon_just_made(c.id) then perform public.contact_change_put(c.id, 'method_add', mid, 'Added from LockedOn: ' || public.contact_lbl(v), '{}'::jsonb, public.contact_change_state(c.id, 'method_add', mid)); end if;
    ms := ms || to_jsonb(mid);
  end loop;
  if jsonb_array_length(ms) > 0 then out_ := out_ || jsonb_build_object('methods', ms); end if;
  if fl = 'yes' or public.lockedon_marked_by(c.id) then perform public.lockedon_no_contact(c.id, cl, r);
  elsif fl = 'ask' or (public.lockedon_on(c.id)).state = 'check' then perform public.lockedon_ask(c.id, r);   -- (or he is being asked already, and what was filled just now closes too)
  elsif c.status = 'do_not_contact' then update public.crm_contact_methods set opted_out_at = now() where opted_out_at is null and id in (select x::uuid from jsonb_array_elements_text(ms) x); end if;
  return out_;
end $$;

create function public.lockedon_held(r jsonb) returns text language plpgsql stable set search_path = public as $$
declare em text := lower(public.lockedon_text(r, 'email', 200)); ph text := public.crm_norm_value('mobile', public.lockedon_text(r, 'phone', 40)); e uuid; h uuid;
begin
  if em <> '' then select m.contact_id into e from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where m.kind = 'email' and m.value_norm = em and not public.lockedon_away(c.id) order by c.archived_at nulls first, c.created_at, c.id limit 1; end if;
  if length(regexp_replace(ph, '[^0-9]', '', 'g')) >= 7 then select m.contact_id into h from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where m.kind in ('mobile', 'phone') and m.value_norm = ph and not public.lockedon_away(c.id) order by c.archived_at nulls first, c.created_at, c.id limit 1; end if;
  return case when e is not null and e = h then 'The email and number are ' || public.lockedon_name(e) || '''s here, so they were left off'
    when e is not null and h is not null then 'The email is ' || public.lockedon_name(e) || '''s here and the number is ' || public.lockedon_name(h) || '''s, so they were left off'
    when e is not null then 'The email is ' || public.lockedon_name(e) || '''s here, so it was left off' when h is not null then 'The number is ' || public.lockedon_name(h) || '''s here, so it was left off' end;
end $$;

create function public.lockedon_person_make(r jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare cid uuid; nm text := public.lockedon_text(r, 'name', 200); em text := lower(public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_text(r, 'phone', 40); cl text := nullif(public.lockedon_text(r, 'client_id', 200), '');
  fl text := case when public.lockedon_marked(r, 'dnc') then 'yes' else public.lockedon_flag(r) end;
begin
  if exists (select 1 from public.crm_contact_methods m where em <> '' and m.kind = 'email' and m.value_norm = em and not public.lockedon_away(m.contact_id)) then em := ''; end if;
  if exists (select 1 from public.crm_contact_methods m where ph <> '' and m.kind in ('mobile', 'phone') and m.value_norm = public.crm_norm_value('mobile', ph) and not public.lockedon_away(m.contact_id)) then ph := ''; end if;
  if nm = '' and em = '' and ph = '' then raise exception 'There is no name, and the email or number is someone else''s, so there is nobody new to make'; end if;
  if cl is not null and exists (select 1 from public.crm_contacts c where c.lockedon_client_id = cl and not public.lockedon_away(c.id)) then cl := null; end if;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship, lockedon_client_id) values ('person', nm, 'lockedon', 'unknown', 'lead', cl) returning id into cid;
  if em ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then perform public.lead_method(cid, 'email', em, null, 'found', 'LockedOn', null); end if;
  if length(regexp_replace(ph, '[^0-9]', '', 'g')) >= 7 then perform public.lead_method(cid, 'phone', ph, null, 'found', 'LockedOn', null); end if;
  if fl = 'yes' then perform public.lockedon_no_contact(cid, public.lockedon_text(r, 'client_id', 200), r); elsif fl = 'ask' then perform public.lockedon_ask(cid, r); end if;
  return cid;
end $$;

create function public.lockedon_who(r jsonb, p_options jsonb) returns table (id uuid, likely boolean) language sql stable set search_path = public as $$
  with n as materialized (select public.lockedon_names(public.lockedon_text(r, 'name', 200)) ns, public.lockedon_text(r, 'name', 200) nm, public.person_joint(public.lockedon_text(r, 'name', 200)) or (public.lockedon_nameless(r) and public.lockedon_text(r, 'name', 200) <> '') two),
  a as materialized (select distinct q.id from public.lockedon_alike((select array[n.nm] from n)) q),
  k as materialized (select o::uuid id from jsonb_array_elements_text(coalesce(p_options, '[]'::jsonb)) o union select h from unnest((select public.lockedon_holding(r))::uuid[]) h
    union select a.id from a where (select n.two from n))
  select c.id, n.nm <> '' and (exists (select 1 from a where a.id = c.id) or exists (select 1 from unnest(n.ns) x where public.person_name_fits(c.id, x, true)))
    from k join public.crm_contacts c on c.id = k.id cross join n where c.archived_at is null or c.archived_by is not null
$$;

create function public.lockedon_client_put(r jsonb, p_lid text, p_dnc boolean, p_who jsonb, p_said timestamptz, p_came text) returns text language plpgsql security definer set search_path = public as $$
declare rec public.lockedon_records; who jsonb := p_who; dnc boolean; de text := public.lockedon_details(r); i text; j jsonb;
begin
  select * into rec from public.lockedon_records where kind = 'client' and lockedon_id = p_lid for update;
  if public.lockedon_number_moved(rec, r) then select * into rec from public.lockedon_records where id = rec.id for update; end if;
  if rec.state = 'check' and rec.fields->>'dnc' = 'true' then
    r := public.lockedon_with(r, rec.fields);
    perform public.lockedon_mark_hold(null, array[case when public.lockedon_text(r, 'email', 200) <> '' and public.lockedon_reach('email', rec.fields->>'email') <> public.lockedon_reach('email', r->>'email') then rec.fields->>'email' end],
      array[case when public.lockedon_text(r, 'phone', 40) <> '' and public.lockedon_reach('mobile', rec.fields->>'phone') <> public.lockedon_reach('mobile', r->>'phone') then rec.fields->>'phone' end], null, public.lockedon_fit(array[public.lockedon_text(rec.fields, 'name', 200)]), p_lid);
    r := r || (select coalesce(jsonb_object_agg(z.key, z.value), '{}'::jsonb) from jsonb_each(rec.fields) z where z.key in ('name', 'email', 'phone') and public.lockedon_text(r, z.key, 200) = '');
    if coalesce(who->>'is', 'none') in ('none', 'new') and (exists (select 1 from unnest(public.lockedon_all(r, 'email')) v where not public.lockedon_not_theirs('email:' || public.lockedon_code(v), public.lockedon_holders(v, null), public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)])))
        or exists (select 1 from unnest(public.lockedon_all(r, 'phone')) v where not public.lockedon_not_theirs('phone:' || public.lockedon_code(v), public.lockedon_holders(null, v), public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)])))) then
      j := public.lockedon_person_is((r - 'choices') || '{"dnc":"Yes"}', null); if j->>'is' = 'check' then who := j; end if; end if;
  end if;
  dnc := p_dnc or coalesce(rec.fields->>'dnc' = 'true', false);
  if who->>'is' = 'check' and rec.state = 'matched' and rtrim(rec.digest, '!') = de and exists (select 1 from public.crm_contacts c where c.id = rec.contact_id and (c.archived_at is null or dnc)) then
    who := jsonb_build_object('is', 'known', 'id', rec.contact_id); if dnc then perform public.lockedon_no_contact(rec.contact_id, null, r); end if; end if;
  if who->>'is' = 'check' and not who ? 'sure' and not exists (select 1 from public.lockedon_who(r, who->'options') q join public.crm_contacts c on c.id = q.id where dnc or c.archived_at is null) then who := '{"is":"none"}'; end if;
  if who->>'is' = 'check' and rec.fields->>'left' = 'true' and (rec.fields->>'dnc' = 'true' or not dnc) then
    if p_dnc and p_lid not like 'mark:%' and public.lockedon_fits(rec.fields->'nm', public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)])) = false then
      update public.lockedon_records set fields = fields || public.lockedon_gave(fields, r) where id = rec.id;
      return public.lockedon_client_put(r - 'client_id', public.lockedon_mark_key(r - 'client_id'), true, p_who, p_said, p_came); end if;
    return 'left'; end if;
  i := case who->>'is' when 'known' then 'known' when 'check' then 'check' else 'out' end;
  insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, asks, contact_id, came, digest)
  values ('client', p_lid, case when i = 'check' then jsonb_strip_nulls(jsonb_build_object('name', nullif(public.lockedon_text(r, 'name', 200), ''), 'email', nullif(public.lockedon_text(r, 'email', 200), ''), 'phone', nullif(public.lockedon_text(r, 'phone', 40), ''),
        'client_id', nullif(public.lockedon_text(r, 'client_id', 200), ''))) || public.lockedon_more(r) when rec.fields->>'left' = 'true' and i = 'out' then jsonb_strip_nulls(jsonb_build_object('left', true, 'by', rec.fields->'by', 'nm', rec.fields->'nm', 'any', rec.fields->'any'))
        when i = 'known' and dnc and rec.fields ? 'by' then jsonb_strip_nulls(jsonb_build_object('by', rec.fields->'by', 'nm', rec.fields->'nm', 'any', rec.fields->'any')) else '{}'::jsonb end || case when dnc then '{"dnc":true}'::jsonb || case when p_lid like 'mark:%' then '{}'::jsonb else public.lockedon_gave(rec.fields, r) end else '{}'::jsonb end,
      p_said, case i when 'known' then 'matched' else i end, left(case i when 'known' then '' when 'check' then case when dnc then 'LockedOn says do not contact. ' else '' end || (who->>'why') else 'Not in the portal' end, 400),
      case when i = 'check' then jsonb_build_array(jsonb_build_object('ask', 'person', 'options', coalesce(who->'options', '[]'::jsonb))) else '[]'::jsonb end, case when i = 'known' then (who->>'id')::uuid end, p_came,
      case when i = 'out' then '' else de || case when dnc then '!' else '' end end)
  on conflict (kind, lockedon_id) do update set fields = excluded.fields, said_at = greatest(q.said_at, excluded.said_at), state = excluded.state, reason = excluded.reason, asks = excluded.asks, contact_id = case when excluded.state = 'out' then null else coalesce(excluded.contact_id, q.contact_id) end, digest = excluded.digest;
  if i = 'out' and dnc then perform public.lockedon_mark_hold(null, public.lockedon_all(r, 'email'), public.lockedon_all(r, 'phone'), null, public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)]), p_lid); end if;
  return i;
end $$;
create function public.lockedon_mark_key(r jsonb) returns text language sql stable set search_path = public as $$
  select coalesce(nullif(public.lockedon_text(r, 'client_id', 200), ''), 'mark:' || public.lockedon_details(r))
$$;
create function public.lockedon_off_them(r jsonb, p_contact uuid) returns boolean language sql stable set search_path = public as $$
  select not public.lockedon_marked(r, 'dnc') and case public.lockedon_flag(public.lockedon_said(r, p_contact) - 'for') when 'yes' then public.lockedon_would(r, p_contact) is distinct from 'yes' when 'ask' then public.lockedon_would(r, p_contact) is null else false end   -- (only a question is left of it for them: then it is asked, never marked)
$$;
create function public.lockedon_mark_others(r jsonb, p_contact uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare nm text := public.lockedon_text(r, 'name', 200); x record; on_ uuid[] := array[p_contact]; as_ uuid[] := '{}'; ks text[];
begin
  if nm = '' or public.person_joint(nm) then return jsonb_build_object('on', on_, 'asks', as_); end if;
  for x in select c.id, c.archived_at is null here, jsonb_array_length(public.lockedon_fit_of(c.id)) > 0 and public.person_name_fits(c.id, nm, true) fits from public.crm_contacts c where c.id = any (public.lockedon_holding(r)) and c.id <> p_contact order by 3 desc, c.created_at, c.id loop
    ks := array(select k from unnest(public.lockedon_asked(r)) k where k = any (public.lockedon_keys(x.id)) and not public.lockedon_not_for(k, jsonb_build_object('for', x.id))
      and (x.fits or (not exists (select 1 from unnest(on_) o where k = any (public.lockedon_keys(o))) and not exists (select 1 from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = 'not:' || k and public.lockedon_fits(q.fields->'nm', public.lockedon_fit_of(x.id))))));
    if cardinality(ks) = 0 then continue; end if;
    if x.fits then perform public.lockedon_no_contact(x.id, null, r); on_ := on_ || x.id;
    elsif x.here and public.lockedon_marked(r, 'dnc') and not public.lockedon_marked_by(x.id) then perform public.lockedon_close(x.id, ks); as_ := as_ || x.id; end if;
  end loop;
  return jsonb_build_object('on', on_, 'asks', as_);
end $$;
create function public.lockedon_mark(r jsonb, p_lead uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare who jsonb := public.lockedon_person_is(case when r->'choices'->>'person' = 'none' then r - 'choices' else r end, p_lead); cl text := public.lockedon_text(r, 'client_id', 200); cid uuid;
begin
  if who->>'is' = 'known' then cid := (who->>'id')::uuid; if not public.lockedon_off_them(r, cid) then perform public.lockedon_mark_done(r, cid); end if;
  else select x.contact_id into cid from public.lockedon_records x where x.kind = 'client' and x.lockedon_id = cl and x.state = 'matched' and cl <> ''
    and ((public.lockedon_marked(r, 'dnc') and (x.fields->>'dnc' = 'true' or public.lockedon_asked(r) && public.lockedon_keys(x.contact_id)))
      or coalesce(public.lockedon_fits(public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)]), public.lockedon_fit_of(x.contact_id)), true)); end if;
  if cid is null then return who; end if;
  if public.lockedon_off_them(r, cid) then return who || '{"off":true}'; end if;
  perform public.lockedon_no_contact(cid, cl, r);
  if who->>'is' = 'known' and who->>'by' <> 'tim' then who := who || public.lockedon_mark_others(r, cid); end if;
  return who || '{"carried":true}';
end $$;
create function public.lockedon_number_moved(x public.lockedon_records, r jsonb) returns boolean language plpgsql security definer set search_path = public as $$
declare w jsonb := public.lockedon_fit(array[public.lockedon_text(x.fields, 'name', 200)]); rest jsonb; ob jsonb := x.fields - array['choices', 'client_id', 'gave'];
begin
  if x.kind is distinct from 'client' or x.state <> 'check' or x.fields->>'dnc' is distinct from 'true' or public.lockedon_nameless(ob) or x.lockedon_id like 'mark:%'
    or coalesce(public.lockedon_fits(w, public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)])), true) then return false; end if;
  rest := public.lockedon_gave_rest(x.fields, w, true);
  update public.lockedon_records set fields = case when rest is null then '{}'::jsonb else jsonb_build_object('dnc', true, 'gave', rest) end, state = 'out', reason = 'Not in the portal', asks = '[]'::jsonb, digest = '' where id = x.id;
  perform public.lockedon_mark_put(ob, public.lockedon_mark(ob, null), x.said_at, x.came, 'ask');
  return true;
end $$;
create function public.lockedon_mark_done(r jsonb, p_contact uuid) returns void language sql security definer set search_path = public as $$
  update public.lockedon_records set state = 'matched', reason = '', asks = '[]'::jsonb, fields = '{"dnc":true}'::jsonb || public.lockedon_gave(fields, r), contact_id = p_contact where kind = 'client' and lockedon_id = public.lockedon_mark_key(r) and state = 'check' and fields->>'dnc' = 'true'
    and coalesce(public.lockedon_fits(public.lockedon_fit(array[public.lockedon_text(fields, 'name', 200)]), public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)])), true)
$$;
create function public.lockedon_left(r jsonb) returns jsonb language sql stable set search_path = public as $$
  select public.lockedon_nm(jsonb_build_object('dnc', true, 'left', true, 'by', to_jsonb(public.lockedon_by(r))), public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)]))
$$;
create function public.lockedon_mark_own(r jsonb, p_said timestamptz, p_came text, p_how text) returns text language plpgsql security definer set search_path = public as $$
declare x public.lockedon_records; k text := public.lockedon_mark_key(r); f jsonb := jsonb_strip_nulls(jsonb_build_object('name', nullif(public.lockedon_text(r, 'name', 200), ''), 'email', nullif(public.lockedon_text(r, 'email', 200), ''), 'phone', nullif(public.lockedon_text(r, 'phone', 40), ''), 'client_id', nullif(public.lockedon_text(r, 'client_id', 200), ''))) || public.lockedon_more(r);
begin
  if f = '{}'::jsonb then return null; end if;
  select * into x from public.lockedon_records where kind = 'client' and lockedon_id = k for update;
  if x.state = 'matched' and x.contact_id is not null then perform public.lockedon_no_contact(x.contact_id, null, r); return 'carried'; end if;
  if x.fields->>'left' = 'true' and x.fields->>'dnc' = 'true' then return 'kept'; end if;
  if x.state = 'check' and p_how = 'held' then return 'asks'; end if;
  insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, asks, came, digest)
  values ('client', k, case p_how when 'left' then public.lockedon_left(r) when 'held' then '{"dnc":true}'::jsonb else f || '{"dnc":true}'::jsonb end || case when k like 'mark:%' then '{}'::jsonb else public.lockedon_gave(x.fields, r) end, p_said, case when p_how = 'ask' then 'check' else 'out' end,
      case p_how when 'left' then 'You left this out' when 'held' then 'Not in the portal' else case when public.lockedon_nameless(r) then 'LockedOn says do not contact, with only a name to go by' else 'LockedOn says do not contact' end end, case when p_how = 'ask' then '[{"ask":"person","options":[]}]'::jsonb else '[]'::jsonb end, p_came, case when p_how <> 'ask' then '' else public.lockedon_details(r) || '!' end)
  on conflict (kind, lockedon_id) do update set fields = excluded.fields, said_at = greatest(q.said_at, excluded.said_at), state = excluded.state, reason = excluded.reason, asks = excluded.asks, digest = excluded.digest;
  return case when p_how = 'ask' then 'asks' else 'kept' end;
end $$;
create function public.lockedon_mark_put(r jsonb, p_who jsonb, p_said timestamptz, p_came text, p_else text default null) returns text language plpgsql security definer set search_path = public as $$
declare i text; cl text := public.lockedon_text(r, 'client_id', 200); ns uuid[];
begin
  if p_who ? 'carried' then return 'carried'; end if;
  if p_who ? 'off' then return 'kept'; end if;   -- (kept as it was, for whoever else it is)
  if p_who->>'is' <> 'check' and public.lockedon_nameless(r) then
    ns := array(select w.id from public.lockedon_who(r, '[]') w order by w.id limit 6);
    if cardinality(ns) > 0 then p_who := jsonb_build_object('is', 'check', 'why', 'Same name as ' || public.lockedon_name(ns[1]) || ', and only the name', 'options', to_jsonb(ns)); end if;
  end if;
  if p_who->>'is' = 'check' and exists (select 1 from public.lockedon_who(r, p_who->'options')) then
    i := public.lockedon_client_put(r, public.lockedon_mark_key(r), true, p_who, p_said, p_came);
    return case i when 'check' then 'asks' when 'known' then 'carried' else 'kept' end;
  end if;
  if cl <> '' then perform public.lockedon_client_put(r, cl, true, '{"is":"none"}', p_said, p_came); return 'kept'; end if;
  if public.lockedon_mark_hold(null, public.lockedon_all(r, 'email'), public.lockedon_all(r, 'phone'), null, public.lockedon_fit(array[public.lockedon_text(r, 'name', 200)]), public.lockedon_mark_key(r)) then return 'kept'; end if;
  return coalesce(case when p_else is not null or p_came = 'feed' then public.lockedon_mark_own(r, p_said, p_came, coalesce(p_else, 'held')) end, 'none');
end $$;
create function public.lockedon_mark_move(x public.lockedon_records, p_else text) returns text language plpgsql security definer set search_path = public as $$
begin
  if x.state <> 'check' or x.fields->>'dnc' is distinct from 'true' then return null; end if;
  return public.lockedon_mark_put(x.fields - 'choices', public.lockedon_mark(x.fields, case when not x.asks @> '[{"ask":"property"}]' and x.fields->'choices'->>'property' is distinct from 'different' then x.lead_id end), x.said_at, x.came, p_else);
end $$;
create function public.lockedon_alone(x public.lockedon_records) returns boolean language sql stable set search_path = public as $$
  select x.state = 'check' and coalesce(x.fields->>'dnc' = 'true', false) and public.lockedon_nameless(x.fields) and (x.kind = 'client' or not exists (select 1 from public.lockedon_who(x.fields, '[]')))
$$;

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

create function public.lockedon_as_left(x public.lockedon_records) returns text language sql stable set search_path = public as $$
  select public.lockedon_code(concat_ws('|', x.state, x.digest, x.status, x.stage, x.property_id, x.lead_id, x.contact_id, x.fields))
$$;

create function public.lockedon_property_put(r jsonb, p_said timestamptz, p_homes jsonb, p_came text, p_run uuid, p_settling boolean) returns jsonb language plpgsql security definer set search_path = public as $$
<<b>> declare lid text := public.lockedon_text(r, 'id', 200); st text := public.lockedon_text(r, 'status', 100); ch jsonb := coalesce(r->'choices', '{}'::jsonb); ad text; k text; ks text; sg text; never_ boolean;
  rec public.lockedon_records; dg text; pid uuid; pr public.properties; l public.leads; gone boolean; n int; ex uuid[]; nr uuid[]; w jsonb; who jsonb; cid uuid; made jsonb := '{}'::jsonb; f jsonb; res text; why text := ''; asks jsonb := '[]'::jsonb;
  own_ boolean := public.lockedon_marked(r, 'dnc'); fl text; dnc boolean; mk jsonb; cr public.lockedon_records; mark_ text; else_ text; has_person boolean; keep boolean := false; ak text; hk text; clash boolean := false; was jsonb; hl text; dp text; same boolean; old_ uuid;
begin
  if public.lockedon_text(r, 'client_id', 200) <> '' then
    select * into cr from public.lockedon_records where kind = 'client' and lockedon_id = public.lockedon_text(r, 'client_id', 200) for update;
    if cr.said_at <= p_said then perform public.lockedon_number_moved(cr, r); end if;
  end if;
  fl := public.lockedon_flag_row(r); dnc := own_ or coalesce(fl = 'yes', false);
  ad := public.lead_addr(public.lockedon_text(case when ch ? 'address' then ch else r end, 'address', 300));
  k := public.map_key(ad); ks := public.map_key_street(ad);
  never_ := public.lockedon_never(st) or public.lockedon_never(r->>'sub_status');
  sg := case when never_ then 'out' else coalesce(ch->>'stage', nullif(r->>'stage', '')) end;
  if sg is not null and sg not in ('lead', 'appr', 'list', 'out') then sg := null; end if;
  hl := 'key:' || public.lockedon_code(coalesce(k, lower(ad) || '|' || public.lockedon_details(r)));
  if lid = '' then lid := hl; end if;
  select * into rec from public.lockedon_records where kind = 'property' and lockedon_id = lid for update;
  if rec.id is null and k is not null and lid not like 'key:%' then
    select * into rec from public.lockedon_records where kind = 'property' and lockedon_id = hl for update;
  end if;
  if rec.state in ('matched', 'added') and rec.property_id is null and rec.lead_id is null then rec.said_at := '-infinity'; rec.digest := ''; end if;
  was := case when rec.state = 'check' then jsonb_build_object('id', rec.id, 'state', 'check') when rec.id is not null then to_jsonb(rec) - case when rec.state = 'out' then '-' else 'reason' end end;
  has_person := public.lockedon_text(r, 'name', 200) <> '' or public.lockedon_text(r, 'email', 200) <> '' or public.lockedon_text(r, 'phone', 40) <> '' or public.lockedon_text(r, 'client_id', 200) <> '';
  dg := md5(concat_ws('|', lower(st), never_, sg, ad, own_, has_person)); dp := dg || ':' || public.lockedon_code(public.lockedon_details(r) || public.lockedon_text(r, 'client_id', 200) || coalesce(nullif(public.lockedon_more(r)::text, '{}'), ''));
  ak := coalesce(case when p_settling then r->>'ak' end, case when ad <> '' then public.lockedon_code(coalesce(k, lower(ad))) end);
  if rec.property_id is not null and not ch ? 'property' then
    select public.map_key(p.address) into hk from public.properties p where p.id = rec.property_id;
    if ad = '' or coalesce(k = hk, false) then pid := rec.property_id;
    elsif coalesce(ak = rec.fields->>'ak' and (rec.state <> 'check' or rec.fields->'choices'->>'property' = rec.property_id::text), false) then
      pid := rec.property_id; ch := ch || jsonb_build_object('property', pid);   -- Tim has said this address is that home
    else clash := true; end if;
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
      select * into l from public.leads where property_id = pid and kind = 'seller' order by (status = 'open' and became_file_at is null) desc, (id is not distinct from rec.lead_id) desc, created_at desc, id limit 1 for update;
    end if;
  end if;

  if not clash and ch->>'property' is distinct from 'different' then old_ := rec.lead_id; end if;
  if dnc then mk := public.lockedon_mark(r || jsonb_build_object('choices', ch), coalesce(l.id, old_)); mark_ := case when mk ? 'carried' then 'carried' end; if mk ? 'off' then dnc := false; mk := null; end if; end if;   -- (off: one he took off them, that only somebody else still has)
  if rec.id is not null and not p_settling then
    same := rec.digest = dp or (rec.digest = dg and (rec.state = 'out' or rec.fields->>'keep' = 'true' or public.lockedon_person_is(r, rec.lead_id)->>'is' <> 'known'));
    if rec.said_at > p_said or same then
      if dnc and mark_ is null then
        if rec.state = 'check' and (same or (rec.fields->>'dnc' = 'true' and public.lockedon_details(rec.fields) = public.lockedon_details(r) and public.lockedon_text(r, 'client_id', 200) in ('', public.lockedon_text(rec.fields, 'client_id', 200)) and public.lockedon_asked(rec.fields) @> public.lockedon_asked(r))) then mark_ := 'waits'; update public.lockedon_records set fields = fields || '{"dnc":true}' where id = rec.id and fields->>'dnc' is distinct from 'true';
        else mark_ := public.lockedon_mark_put(r, mk, p_said, p_came); end if;
      end if;
      if rec.said_at > p_said then return jsonb_strip_nulls(jsonb_build_object('is', 'here', 'why', 'LockedOn has said something newer', 'record', rec.id, 'old', true, 'dnc', mark_, 'marked', case when jsonb_array_length(mk->'on') > 1 then public.lockedon_named(mk->'on') end, 'asking', public.lockedon_named(mk->'asks'))); end if;
      update public.lockedon_records set said_at = p_said where id = rec.id and said_at < p_said;
      return jsonb_strip_nulls(jsonb_build_object('is', case rec.state when 'check' then 'check' when 'out' then 'out' else 'here' end, 'why', case when rec.state = 'check' then rec.reason else 'Nothing new' end, 'record', rec.id, 'asks', rec.asks, 'same', true, 'dnc', mark_, 'marked', case when jsonb_array_length(mk->'on') > 1 then public.lockedon_named(mk->'on') end, 'asking', public.lockedon_named(mk->'asks')));
    end if;
    if rec.state = 'check' and rec.fields->>'dnc' = 'true' then
      if (public.lockedon_details(rec.fields) = public.lockedon_details(r) and public.lockedon_text(rec.fields, 'client_id', 200) in ('', public.lockedon_text(r, 'client_id', 200)))
         or (public.lockedon_nameless(rec.fields) and public.lockedon_text(r, 'name', 200) <> '' and public.norm_name(public.lockedon_text(rec.fields, 'name', 200)) = public.norm_name(public.lockedon_text(r, 'name', 200))) then
        dnc := true; r := public.lockedon_with(r, rec.fields) || '{"dnc":true}'; else_ := 'ask';
        if public.lockedon_nameless(rec.fields) and not public.lockedon_nameless(r) then perform public.lockedon_mark_own(rec.fields - 'choices', rec.said_at, rec.came, 'held'); end if;
        if mk is null then mk := public.lockedon_mark(r || jsonb_build_object('choices', ch), coalesce(l.id, old_)); mark_ := case when mk ? 'carried' then 'carried' end; end if;
      else perform public.lockedon_mark_move(rec, 'ask'); end if;
    end if;
  end if;
  if p_settling then else_ := case when r->>'gone' = 'true' then 'left' else 'ask' end; end if;

  if clash then
    res := 'check'; why := 'LockedOn gave this same number to ' || coalesce((select nullif(p.address, '') from public.properties p where p.id = rec.property_id), 'another home') || ' before. Check whether it is the same home';
    ex := array(select p.id from public.properties p where p.id <> rec.property_id and p.id in (select x::uuid from jsonb_array_elements_text(coalesce(p_homes->'s'->ks, '[]'::jsonb) || coalesce(p_homes->'k'->k, '[]'::jsonb)) x) order by p.created_at, p.id limit 5);
    asks := jsonb_build_array(jsonb_build_object('ask', 'property', 'options', to_jsonb(rec.property_id || ex)));
  elsif pid is not null and gone then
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
    end if;   -- (a property file keeps its own people)
    if res = 'here' then
      cid := case when who->>'is' = 'known' then (who->>'id')::uuid end;
      if cid is not null then made := made || jsonb_build_object('filled', public.lockedon_person_fill(cid, r)); end if;
      if pr.profile_only then
        if who->>'is' = 'new' then why := concat_ws('. ', nullif(why, ''), public.lockedon_held(r)); cid := public.lockedon_person_make(r); made := made || jsonb_build_object('contact', cid); end if;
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
        if coalesce(ch->>'property', '') = 'different' and exists (select 1 from public.properties p where lower(public.lead_addr(p.address)) = lower(ad)) then raise exception 'That address is on record. Choose that home'; end if;
        select x.property_id, x.made into pid, gone from public.lead_property_for(ad) x; if gone then made := made || jsonb_build_object('property', pid); end if;
      end if;
      insert into public.leads (kind, place, property_id, notes, lockedon_added_at) values ('seller', left(ad, 300), pid,
        'LockedOn' || case when st <> '' then ': ' || st else '' end || '. Brought in ' || public.contact_day((now() at time zone 'Pacific/Auckland')::date) || '.'
          || case when public.lockedon_text(r, 'appraisal_on', 10) ~ '^\d{4}-\d{2}-\d{2}$' then ' Appraisal ' || public.contact_day((r->>'appraisal_on')::date) || '.' else '' end, now()) returning * into l;
      made := made || jsonb_build_object('lead', l.id);
      if who->>'is' = 'known' then cid := (who->>'id')::uuid; made := made || jsonb_build_object('filled', public.lockedon_person_fill(cid, r));
      elsif who->>'is' = 'new' then why := coalesce(public.lockedon_held(r), ''); cid := public.lockedon_person_make(r); made := made || jsonb_build_object('contact', cid); end if;
      if cid is not null then perform public.lockedon_lead_person(l.id, cid, case who->>'by' when 'email' then 'email' when 'tim' then 'tim' when 'record' then 'record' else 'new' end); end if;
    end if;
  end if;
  if cid is not null and fl = 'ask' and not dnc and (public.lockedon_on(cid)).state = 'check' then
    why := concat_ws('. ', nullif(why, ''), 'LockedOn says do not contact for someone ' || case when public.lockedon_number(r) = 'ask' then 'else with this LockedOn number' when public.lockedon_nameless(r - 'client_id') then 'of this name' else 'else with this email or number' end || ', so nothing goes to them until you say in To check if it is them'); end if;
  if ch->>'person' = 'none' then keep := true; end if;   -- "Leave the person off", said once, holds for this home too
  if dnc and mark_ is null then
    if cid is not null then perform public.lockedon_mark_done(r, cid); mark_ := 'carried'; elsif res = 'check' then mark_ := 'waits'; else mark_ := public.lockedon_mark_put(r, coalesce(mk, public.lockedon_mark(r, null)), p_said, p_came, else_); end if;
  end if;
  if mark_ is null and cid is not null and public.lockedon_marked_by(cid) then mark_ := 'carried'; end if;
  if rec.id is null and res = 'out' and ad = '' and lid = hl then return jsonb_strip_nulls(jsonb_build_object('is', res, 'why', why, 'dnc', mark_, 'marked', case when jsonb_array_length(mk->'on') > 1 then public.lockedon_named(mk->'on') end, 'asking', public.lockedon_named(mk->'asks'))); end if;   -- no address and no number: nothing to know it by again

  f := jsonb_strip_nulls(jsonb_build_object('appraisal_on', nullif(public.lockedon_text(r, 'appraisal_on', 10), ''), 'listed_on', nullif(public.lockedon_text(r, 'listed_on', 10), ''), 'keep', case when keep then true end,
      'ak', case when res = 'check' or (pid is not null and (ch ? 'address' or ch ? 'property')) then ak end));
  if res = 'check' then f := f || jsonb_strip_nulls(jsonb_build_object('address', nullif(ad, ''), 'name', nullif(public.lockedon_text(r, 'name', 200), ''), 'email', nullif(public.lockedon_text(r, 'email', 200), ''), 'phone', nullif(public.lockedon_text(r, 'phone', 40), ''),
      'client_id', nullif(public.lockedon_text(r, 'client_id', 200), ''), 'dnc', case when dnc and mark_ is distinct from 'carried' then true end, 'stage', nullif(r->>'stage', ''), 'status', case when clash then nullif(st, '') end, 'choices', case when ch <> '{}'::jsonb then ch end)) || public.lockedon_more(r); end if;
  made := case when made ? 'filled' and made->'filled' = '{}'::jsonb then made - 'filled' else made end;
  if p_settling then dp := rec.digest; end if;
  if cid is null and res <> 'check' then dp := split_part(dp, ':', 1); end if;
  if rec.id is null then
    insert into public.lockedon_records (kind, lockedon_id, fields, status, stage, said_at, state, reason, asks, property_id, lead_id, contact_id, came, digest, run_id)
    values ('property', lid, f, st, sg, p_said, case res when 'here' then 'matched' when 'new' then 'added' else res end, left(why, 400), asks, pid, l.id, cid, p_came, dp, p_run) returning * into rec;
  else
    update public.lockedon_records x set lockedon_id = case when x.lockedon_id like 'key:%' then lid else x.lockedon_id end, fields = f, status = case when clash then x.status else st end, stage = case when clash then x.stage else sg end, said_at = greatest(x.said_at, p_said),
        state = case res when 'here' then case when x.state = 'added' then 'added' else 'matched' end when 'new' then 'added' else res end, reason = left(why, 400), asks = b.asks, property_id = coalesce(pid, x.property_id),
        lead_id = case when pid is distinct from x.property_id and pid is not null then l.id else coalesce(l.id, x.lead_id) end, contact_id = case when pid is distinct from x.property_id and pid is not null then cid else coalesce(cid, x.contact_id) end,
        digest = dp, run_id = case when p_settling or p_came = 'feed' then null else x.run_id end
     where x.id = rec.id returning * into rec;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('is', res, 'why', nullif(why, ''), 'asks', case when res = 'check' then asks end, 'record', rec.id, 'person', who->>'is', 'dnc', mark_, 'marked', case when jsonb_array_length(mk->'on') > 1 then public.lockedon_named(mk->'on') end, 'asking', public.lockedon_named(mk->'asks'), 'homes', case when made ? 'property' then jsonb_build_object('id', pid, 'k', k, 's', ks) end,
    'entry', jsonb_build_object('record', rec.id, 'made', made, 'home', pid, 'lead', l.id, 'person', cid, 'after', public.lockedon_as_left(rec), 'was', was)));
end $$;

create function public.lockedon_take(p_rows jsonb, p_homes jsonb) returns void language plpgsql security definer set search_path = public as $$
declare a text;
begin
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  for a in select distinct 'lw1-address:' || lower(public.lead_addr(public.lockedon_text(x, 'address', 300))) q from jsonb_array_elements(p_rows) x where length(public.lead_addr(public.lockedon_text(x, 'address', 300))) >= 3 order by q loop perform pg_advisory_xact_lock(hashtext(a)); end loop;
  perform 1 from public.leads l where l.property_id in (select i::uuid from jsonb_array_elements(p_rows) x cross join lateral jsonb_array_elements_text(coalesce(p_homes->'k'->public.map_key(public.lockedon_text(x, 'address', 300)), '[]'::jsonb)) i) order by l.id for update;
  for a in select distinct 'lw0-person:' || lower(public.lockedon_text(x, 'email', 200)) q from jsonb_array_elements(p_rows) x where public.lockedon_text(x, 'email', 200) <> '' order by q loop perform pg_advisory_xact_lock(hashtext(a)); end loop;
end $$;

create function public.lockedon_method_left(m public.crm_contact_methods) returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('id', m.id, 'as', public.lockedon_code(jsonb_build_array(m.contact_id, m.value, m.label, m.is_primary, m.opted_out_at, m.got)::text))
$$;
create function public.lockedon_his() returns uuid[] language sql stable set search_path = public as $$
  with ok as (select array(select r.at from public.lockedon_runs r) || array(select r.undone_at from public.lockedon_runs r where r.undone_at is not null) a),
    ids as materialized (select distinct v.id::uuid id from public.lockedon_runs r cross join lateral jsonb_array_elements(r.made) z cross join lateral (values (z->'made'->>'lead'), (z->'made'->>'contact'), (z->'made'->>'property')) v(id) where r.undone_at is null and v.id is not null)
  select array(select l.id from public.leads l join ids using (id) where l.updated_at <> all ((select a from ok)::timestamptz[])
    union select c.id from public.crm_contacts c join ids using (id) where c.updated_at <> all ((select a from ok)::timestamptz[])
    union select p.id from public.properties p join ids using (id) where p.updated_at <> all ((select a from ok)::timestamptz[]))
$$;
create function public.lockedon_run(p jsonb, p_run uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare rows_ jsonb := p->'rows'; w jsonb := coalesce(p->'words', '{}'::jsonb); x jsonb; r jsonb; hs jsonb; res jsonb := '[]'::jsonb; cn jsonb := '{"here":0,"new":0,"check":0,"out":0}'; mk jsonb := '{"found":0,"carried":0,"waits":0,"asks":0,"kept":0,"none":0}'; es jsonb := '[]'::jsonb; said timestamptz; one text; s text; i int := 0; left_ jsonb := '[]'::jsonb; ea jsonb := '[]'::jsonb; ids uuid[]; his_ uuid[] := public.lockedon_his();
begin
  if jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(rows_) is distinct from 'array' or jsonb_array_length(rows_) = 0 then raise exception 'There are no rows to look at'; end if;
  if jsonb_array_length(rows_) > 100 then raise exception 'That is too many rows at once. Bring in 100 at a time'; end if;   -- a call has 8 seconds: 100 rows take about two with 1,500 people and 1,000 homes here (tests/pipeline-map-speed.js), 250 did not fit, and the page sends no more
  if p ? 'marks' and (jsonb_typeof(p->'marks') <> 'array' or jsonb_array_length(p->'marks') > 200) then raise exception 'There are too many do-not-contact marks with only a name. Give them an email or a phone number in LockedOn first'; end if;
  if jsonb_typeof(w) <> 'object' then raise exception 'Choose what each status word means'; end if;
  begin said := (p->>'said_at')::timestamptz; exception when others then raise exception 'Say when the file was made'; end;
  if said is null or said > now() + interval '1 day' then raise exception 'Say when the file was made'; end if;
  said := least(said, now());
  for x in select jsonb_array_elements(rows_) loop if jsonb_typeof(x) <> 'object' then raise exception 'A row could not be read'; end if; end loop;
  perform set_config('app.lockedon_run', 'on', true);
  hs := public.lockedon_homes();
  perform public.lockedon_take(rows_, hs);
  hs := public.lockedon_homes();   -- again: another session may have added one while this waited
  for x in select jsonb_array_elements(rows_) loop
    s := w->>lower(public.lockedon_text(x, 'status', 100));
    x := (x - array['choices', 'stage', 'ak', 'more']) || public.lockedon_more(x) || jsonb_build_object('stage', s, 'dnc', public.lockedon_marked(x, 'dnc'));
    foreach one in array array['appraisal_on', 'listed_on'] loop
      if x ? one then begin perform (x->>one)::date; if x->>one !~ '^\d{4}-\d{2}-\d{2}$' then x := x - one; end if; exception when others then x := x - one; end; end if;
    end loop;
    r := public.lockedon_property_put(x, said, hs, 'file', p_run, false);
    if r ? 'homes' then hs := jsonb_set(jsonb_set(hs, array['k', r->'homes'->>'k'], coalesce(hs->'k'->(r->'homes'->>'k'), '[]'::jsonb) || (r->'homes'->'id')), array['s', r->'homes'->>'s'], coalesce(hs->'s'->(r->'homes'->>'s'), '[]'::jsonb) || (r->'homes'->'id')); end if;
    cn := jsonb_set(cn, array[r->>'is'], to_jsonb((cn->>(r->>'is'))::int + 1));
    if x->'dnc' = 'true'::jsonb and coalesce(r->>'dnc', 'none') = 'none' and public.lockedon_text(x, 'name', 200) <> '' then left_ := left_ || jsonb_build_array(jsonb_build_object('i', i, 'name', public.lockedon_text(x, 'name', 200))); end if; i := i + 1;
    if x->'dnc' = 'true'::jsonb then mk := jsonb_set(jsonb_set(mk, '{found}', to_jsonb((mk->>'found')::int + 1)), array[coalesce(r->>'dnc', 'none')], to_jsonb((mk->>coalesce(r->>'dnc', 'none'))::int + 1)); end if;
    if r ? 'entry' then es := es || (r->'entry'); end if;
    res := res || (jsonb_build_object('n', x->'n') || (r - array['homes', 'record', 'asks', 'entry']));
  end loop;
  left_ := left_ || coalesce((select jsonb_agg(jsonb_build_object('name', left(z, 200))) from jsonb_array_elements_text(p->'marks') z where btrim(z) <> ''), '[]'::jsonb);
  for x, ids in select q.x, k.ids from jsonb_array_elements(left_) with ordinality q(x, o)
      left join (select y.n, (array_agg(c.id order by c.archived_at nulls first, c.created_at, c.id))[1:6] ids from public.lockedon_alike(array(select z->>'name' from jsonb_array_elements(left_) with ordinality v(z, o) order by o)) y join public.crm_contacts c on c.id = y.id group by y.n) k on k.n = q.o order by q.o loop
    s := case when ids is null then 'none' else case public.lockedon_client_put(x - 'i', public.lockedon_mark_key(x - 'i'), true, jsonb_build_object('is', 'check', 'why', 'Same name as ' || public.lockedon_name(ids[1]) || ', and only the name', 'options', to_jsonb(ids), 'sure', true), said, 'file') when 'check' then 'asks' when 'known' then 'carried' else 'kept' end end;
    if not x ? 'i' then ea := ea || jsonb_build_array(jsonb_build_object('name', x->'name', 'dnc', s));
    elsif s <> 'none' then res := jsonb_set(res, array[x->>'i', 'dnc'], to_jsonb(s)); mk := jsonb_set(jsonb_set(mk, '{none}', to_jsonb((mk->>'none')::int - 1)), array[s], to_jsonb((mk->>s)::int + 1)); end if;
  end loop;
  if jsonb_array_length(es) > 0 then
    insert into public.lockedon_runs (id, at, rows, leads, his, made)
    select p_run, now(), jsonb_array_length(rows_), count(*) filter (where q.e->'made' ? 'lead'), his_,
           jsonb_agg(case when q.e->'made'->'filled' ? 'methods' then jsonb_set(q.e, '{made,filled,methods}', (select coalesce(jsonb_agg(public.lockedon_method_left(m) order by m.id), '[]'::jsonb) from public.crm_contact_methods m where q.e->'made'->'filled'->'methods' ? m.id::text)) else q.e end order by q.o)
      from jsonb_array_elements(es) with ordinality q(e, o);
  end if;
  return jsonb_build_object('rows', res, 'counts', cn, 'marks', mk, 'earlier', ea, 'mark', md5(ea::text || (select string_agg(concat_ws(':', q->>'n', q->>'is', q->>'person', q->>'why', q->>'dnc', q->>'marked', q->>'asking'), '|' order by o) from jsonb_array_elements(res) with ordinality z(q, o))));
end $$;
create function public.agent_lockedon_check(p jsonb) returns jsonb language plpgsql security definer set search_path = public set jit = off as $$
declare r jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  begin
    r := public.lockedon_run(p, gen_random_uuid());
    raise exception using errcode = 'LO001', message = 'only looking';
  exception when sqlstate 'LO001' then null; end;
  return r;
end $$;
create function public.agent_lockedon_import(p jsonb) returns jsonb language plpgsql security definer set search_path = public set jit = off as $$
declare r jsonb; run uuid := gen_random_uuid();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p->>'mark', '') = '' then raise exception 'Look at the check list first'; end if;
  r := public.lockedon_run(p, run);
  if r->>'mark' is distinct from p->>'mark' then raise exception 'Something changed since the check list. Look at it again, then bring them in'; end if;
  return r || jsonb_build_object('run', run);
end $$;

create function public.lockedon_touched(p_table regclass, p_id uuid, p_ok timestamptz[]) returns boolean language plpgsql stable security definer set search_path = public as $$
declare c record; hit boolean; t uuid;
begin
  if exists (select 1 from public.lockedon_runs r where p_id = any (r.his)) then return true; end if;
  execute format('select exists (select 1 from %s x where x.id = $1 and coalesce((to_jsonb(x)->>''updated_at'')::timestamptz, ''-infinity'') <> all ($2))', p_table) into hit using p_id, p_ok;
  if hit then return true; end if;
  for c in select k.conrelid::regclass t, a.attname from pg_constraint k join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1] where k.contype = 'f' and k.confrelid = p_table and k.conrelid <> 'public.lockedon_records'::regclass loop
    execute format('select exists (select 1 from %s x where x.%I = $1 and (coalesce(to_jsonb(x)->>''updated_at'', to_jsonb(x)->>''created_at'', to_jsonb(x)->>''at'', ''-infinity'')::timestamptz <> all ($2) or ((to_jsonb(x)->>''created_at'')::timestamptz > $2[1] and (to_jsonb(x)->>''created_at'')::timestamptz <> all ($2))))', c.t, c.attname) into hit using p_id, p_ok;
    if hit then return true; end if;
    if c.t = 'public.property_timelines'::regclass then
      for t in select id from public.property_timelines where property_id = p_id loop if public.lockedon_touched('public.property_timelines', t, p_ok) then return true; end if; end loop;
    end if;
  end loop;
  return false;
end $$;
create function public.lockedon_hold(p_table regclass, p_id uuid, p_ok timestamptz[], p_later timestamptz[], p_where text) returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.lockedon_touched(p_table, p_id, p_ok) then return; end if;
  if not public.lockedon_touched(p_table, p_id, p_ok || p_later) then raise exception 'A later import has added % too. Undo that one first', p_where; end if;
  raise exception 'Something has been added % since, so this import stays', p_where;
end $$;

create function public.agent_lockedon_undo(p_run uuid) returns jsonb language plpgsql security definer set search_path = public set jit = off as $$
declare rn public.lockedon_runs; e jsonb; m jsonb; q jsonb; ok_ timestamptz[]; later timestamptz[]; leads_ uuid[]; people_ uuid[]; homes_ uuid[]; u uuid; cid uuid; lid uuid; mt public.crm_contact_methods; x public.lockedon_records; w public.lockedon_records; b jsonb;
  marks jsonb := '[]'::jsonb; holds jsonb := '[]'::jsonb; names_ text[]; no_ boolean; v text; his_ uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  select * into rn from public.lockedon_runs where id = p_run for update;
  if rn.id is null or rn.undone_at is not null then raise exception 'That import is not there now'; end if;
  his_ := public.lockedon_his();
  perform set_config('app.lockedon_run', 'on', true);
  leads_ := array(select distinct (z->'made'->>'lead')::uuid from jsonb_array_elements(rn.made) z where z->'made' ? 'lead');
  people_ := array(select distinct (z->'made'->>'contact')::uuid from jsonb_array_elements(rn.made) z where z->'made' ? 'contact');
  homes_ := array(select distinct (z->'made'->>'property')::uuid from jsonb_array_elements(rn.made) z where z->'made' ? 'property');
  perform 1 from public.leads l where l.id = any (leads_) or l.id in (select (z->>'lead')::uuid from jsonb_array_elements(rn.made) z) order by l.id for update;
  perform 1 from public.crm_contacts c where c.id = any (people_) order by c.id for update;
  perform 1 from public.properties c where c.id = any (homes_) order by c.id for update;
  select z into e from public.lockedon_runs r cross join lateral jsonb_array_elements(r.made) z
   where r.n > rn.n and r.undone_at is null and (z->>'record' in (select y->>'record' from jsonb_array_elements(rn.made) y) or (z->>'home')::uuid = any (homes_) or (z->>'lead')::uuid = any (leads_) or (z->>'person')::uuid = any (people_)) limit 1;
  if found then raise exception 'A later import has % in it too. Undo that one first', coalesce((select nullif(p.address, '') from public.properties p where p.id = (e->>'home')::uuid), (select nullif(q.fields->>'address', '') from public.lockedon_records q where q.id = (e->>'record')::uuid), 'one of the same rows'); end if;
  ok_ := rn.at || array(select r.at from public.lockedon_runs r where r.undone_at is not null) || array(select r.undone_at from public.lockedon_runs r where r.undone_at is not null);
  later := array(select r.at from public.lockedon_runs r where r.undone_at is null and r.n > rn.n);
  foreach u in array leads_ loop perform public.lockedon_hold('public.leads', u, ok_, later, 'at ' || coalesce((select place from public.leads where id = u), 'a lead')); end loop;
  foreach u in array people_ loop perform public.lockedon_hold('public.crm_contacts', u, ok_, later, 'to ' || coalesce(public.lockedon_name(u), 'someone')); end loop;
  foreach u in array homes_ loop perform public.lockedon_hold('public.properties', u, ok_, later, 'at ' || coalesce((select address from public.properties where id = u), 'a home')); end loop;
  for e in select z from jsonb_array_elements(rn.made) z loop
    m := e->'made'; cid := (e->>'person')::uuid; lid := (e->>'lead')::uuid;
    if m ? 'person_on_lead' and exists (select 1 from public.leads l where l.id = lid and l.updated_at <> all (ok_)) then
      raise exception '%', case when exists (select 1 from public.leads l where l.id = lid and l.updated_at <> all (ok_ || later)) then 'Something has been added at ' || (select place from public.leads where id = lid) || ' since, so this import stays'
        else 'A later import has added at ' || (select place from public.leads where id = lid) || ' too. Undo that one first' end; end if;
    if m ? 'filled' and not cid = any (people_) then
      perform public.contact_take(cid, false);
      for q in select z from jsonb_array_elements(coalesce(m->'filled'->'methods', '[]'::jsonb)) z loop
        select * into mt from public.crm_contact_methods y where y.id = (q->>'id')::uuid;
        if mt.id is not null and public.lockedon_method_left(mt) <> q then raise exception 'What this import filled on % has been changed since, so this import stays', public.lockedon_name(cid); end if;
      end loop;
    end if;
    select * into x from public.lockedon_records where id = (e->>'record')::uuid for update;
    if e->'was'->>'state' = 'check' and x.state <> 'check' and public.lockedon_as_left(x) = e->>'after' then
      raise exception 'This import answered a question that was waiting for you%, so it stays', coalesce(' at ' || (select nullif(p.address, '') from public.properties p where p.id = x.property_id), ''); end if;
  end loop;
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('name', nullif(c.display_name, ''), 'client_id', c.lockedon_client_id,
      'email', (select y.value from public.crm_contact_methods y where y.contact_id = c.id and y.kind = 'email' order by y.created_at, y.id limit 1), 'phone', (select y.value from public.crm_contact_methods y where y.contact_id = c.id and y.kind <> 'email' order by y.created_at, y.id limit 1))) order by c.id), '[]'::jsonb)
    into marks from public.crm_contacts c where c.id = any (people_) and c.status = 'do_not_contact';
  names_ := array(select x_->>'name' from jsonb_array_elements(marks) x_ where x_ ? 'name');
  for e in select z from jsonb_array_elements(rn.made) with ordinality y(z, o) order by o desc loop
    m := e->'made'; lid := (e->>'lead')::uuid; cid := (e->>'person')::uuid;
    if m ? 'person_on_lead' then   -- a lead that was here before: the person comes off it again
      u := (m->>'person_on_lead')::uuid;
      delete from public.person_links where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = lid and contact_id = u and created_at = rn.at);
      delete from public.lead_people where lead_id = lid and contact_id = u and created_at = rn.at;
      delete from public.person_links where source = 'lead' and source_id = lid and contact_id = u and created_at = rn.at;
      update public.leads set contact_id = null, connected_at = null where id = lid and contact_id = u and not exists (select 1 from public.lead_people lp where lp.lead_id = lid and lp.contact_id = u);
      delete from public.crm_property_links where contact_id = u and property_id = (e->>'home')::uuid and role = 'owner' and source = 'lead' and created_at = rn.at;
    end if;
    if m ? 'stamp' then update public.leads set lockedon_added_at = null where id = lid and lockedon_added_at = rn.at; end if;
    if m ? 'filled' and not cid = any (people_) then
      m := m->'filled'; no_ := exists (select 1 from public.crm_contacts c where c.id = cid and c.status = 'do_not_contact');   -- (what comes off a marked person still holds their mark)
      if m ? 'client_id' then
        update public.crm_contacts set lockedon_client_id = null where id = cid and lockedon_client_id = m->>'client_id';
        update public.lockedon_records set state = 'out', reason = 'Not in the portal', digest = '', contact_id = null where kind = 'client' and lockedon_id = m->>'client_id' and state = 'matched' and contact_id = cid;
        if no_ then holds := holds || jsonb_build_object('c', m->'client_id'); end if;
      end if;
      if m ? 'name' then b := public.contact_change_state(cid, 'names', null); update public.crm_contacts set display_name = '' where id = cid and display_name <> '' and public.lockedon_code(display_name) = m->>'name';
        if found and not public.lockedon_just_made(cid) then perform public.contact_change_put(cid, 'names', null, 'LockedOn import undone', b, public.contact_change_state(cid, 'names', null)); end if; end if;
      for q in select z from jsonb_array_elements(coalesce(m->'methods', '[]'::jsonb)) z loop
        delete from public.crm_contact_methods where id = (q->>'id')::uuid and contact_id = cid returning * into mt;
        if mt.id is null then continue; end if;
        if no_ then holds := holds || jsonb_build_object(case when mt.kind = 'email' then 'e' else 'p' end, mt.value, 'fit', public.lockedon_fit_of(cid), 'k', m->'client_id'); end if;
        if not public.lockedon_just_made(cid) then perform public.contact_change_put(cid, 'method_remove', mt.id, 'LockedOn import undone: removed ' || public.contact_lbl(mt.value), to_jsonb(mt), '{}'::jsonb); end if;
      end loop;
    end if;
    if e->'made' ? 'lead' then delete from public.crm_property_links where property_id = (e->>'home')::uuid and source = 'lead' and role = 'owner' and created_at = rn.at; end if;
    select * into x from public.lockedon_records where id = (e->>'record')::uuid for update;
    if x.id is null or e->'was'->>'state' = 'check' then null;
    elsif not e ? 'was' then
      if x.run_id = rn.id then
        if x.state = 'check' and x.fields->>'dnc' = 'true' then marks := marks || (x.fields - 'choices'); end if;
        delete from public.lockedon_records where id = x.id; end if;
    elsif public.lockedon_as_left(x) = e->>'after' then
      if x.state = 'check' and x.fields->>'dnc' = 'true' then marks := marks || (x.fields - 'choices'); end if;   -- a mark this import left waiting in a row that was here before
      w := jsonb_populate_record(null::public.lockedon_records, e->'was');
      update public.lockedon_records set lockedon_id = case when exists (select 1 from public.lockedon_records o where o.kind = x.kind and o.lockedon_id = w.lockedon_id and o.id <> x.id) then x.lockedon_id else w.lockedon_id end, fields = w.fields, status = w.status, stage = w.stage, said_at = w.said_at, state = w.state, reason = coalesce(w.reason, ''), asks = w.asks, digest = w.digest, run_id = w.run_id,
        property_id = (select p.id from public.properties p where p.id = w.property_id), lead_id = (select l.id from public.leads l where l.id = w.lead_id), contact_id = (select c.id from public.crm_contacts c where c.id = w.contact_id) where id = x.id;
    end if;
  end loop;
  delete from public.person_links where source = 'lead' and source_id = any (leads_);
  delete from public.person_links where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = any (leads_));
  delete from public.lead_people where lead_id = any (leads_);
  delete from public.leads where id = any (leads_);
  delete from public.crm_contacts where id = any (people_);
  delete from public.lockedon_records where kind = 'mark' and lockedon_id in (select y::text from unnest(people_) y);   -- (their marks find their place below, and a question about one has nobody left to ask about)
  delete from public.properties where id = any (homes_);
  delete from public.lockedon_records where kind = 'property' and state in ('matched', 'added') and property_id is null and lead_id is null;
  update public.lockedon_records set state = 'out', reason = 'Not in the portal', digest = '' where kind = 'client' and state = 'matched' and contact_id is null;
  for x in select * from public.lockedon_records k where k.kind = 'client' and k.state = 'check' and not (k.fields->>'dnc' = 'true' and public.lockedon_nameless(k.fields)) and not exists (select 1 from public.lockedon_who(k.fields, k.asks->0->'options')) for update loop
    if x.fields->>'dnc' = 'true' then marks := marks || x.fields; end if;
    if x.lockedon_id like 'mark:%' then delete from public.lockedon_records where id = x.id;
    else update public.lockedon_records set state = 'out', reason = 'Not in the portal', digest = '', asks = '[]'::jsonb, fields = fields - array['name', 'email', 'phone', 'more', 'client_id'] where id = x.id; end if;
  end loop;
  for b in select z from jsonb_array_elements(marks) z loop
    if public.lockedon_mark_put(b, public.lockedon_mark(b, null), rn.at, 'file') = 'none' then raise exception '% is marked do not contact, with only their name to go by. Taking this import out would lose the mark, so it stays', coalesce(nullif(b->>'name', ''), 'Someone'); end if;
  end loop;
  foreach v in array names_ loop perform public.lockedon_mark_own(jsonb_build_object('name', v), rn.at, 'file', 'held'); end loop;
  for b in select z from jsonb_array_elements(holds) z loop perform public.lockedon_mark_hold(b->>'c', array[b->>'e'], array[b->>'p'], null, b->'fit', b->>'k'); end loop;
  update public.lockedon_runs set undone_at = now(), made = '[]'::jsonb, his = array(select unnest(his) union select unnest(his_)) where id = rn.id;
  return jsonb_build_object('undone', rn.rows, 'leads', cardinality(leads_), 'people', cardinality(people_), 'homes', cardinality(homes_));
end $$;

create function public.agent_lockedon() returns jsonb language plpgsql stable security definer set search_path = public set jit = off as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object(
    'checks', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'kind', x.kind, 'status', coalesce(x.fields->>'status', x.status), 'stage', x.stage, 'alone', public.lockedon_alone(x),
        'person', case when x.kind = 'mark' then jsonb_build_object('id', x.contact_id, 'label', public.lockedon_name(x.contact_id)) end,
        'reason', case when x.reason ~ '^(Close to an address on record|LockedOn gave this same number to )' and not exists (select 1 from jsonb_array_elements(x.asks) a cross join lateral jsonb_array_elements_text(a->'options') i join public.properties p on p.id::text = i where a->>'ask' = 'property')
          then 'The home this was like is not here any more' else x.reason end, 'said_at', x.said_at, 'came', x.came, 'fields', x.fields - array['choices', 'ak', 'status', 'gave'], 'lead_id', x.lead_id, 'property_id', x.property_id,
        'asks', (select coalesce(jsonb_agg(a || jsonb_build_object('options', case a->>'ask'
            when 'person' then (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'label', public.lockedon_name(c.id) || case when c.archived_at is null then '' else ' (archived)' end, 'likely', w.likely, 'dnc', public.lockedon_would(x.fields, c.id) = 'yes', 'on', public.lockedon_marked_by(c.id)) order by w.likely desc, c.created_at, c.id), '[]'::jsonb)
                from public.lockedon_who(x.fields, a->'options') w join public.crm_contacts c on c.id = w.id where c.archived_at is null or x.fields->>'dnc' = 'true')
            when 'property' then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'label', p.address) order by p.created_at, p.id), '[]'::jsonb) from public.properties p where a->'options' ? p.id::text)
            else '[]'::jsonb end) || case when a->>'ask' = 'person' then jsonb_build_object('new_dnc', coalesce(x.fields->>'dnc' = 'true', false) or public.lockedon_flagged(x.fields - 'choices')) else '{}'::jsonb end order by o), '[]'::jsonb) from jsonb_array_elements(x.asks) with ordinality z(a, o)),
        'says', x.kind <> 'mark' and (coalesce(x.fields->>'dnc' = 'true', false) or coalesce(public.lockedon_flag_row(x.fields) = 'yes', false)
          or (not x.asks @> '[{"ask":"person"}]' and coalesce(x.fields->'choices'->>'person', '') in ('', 'new') and public.lockedon_flagged(x.fields - 'choices')))) order by x.said_at desc, x.created_at, x.id), '[]'::jsonb)
      from public.lockedon_records x where x.id in (select k.id from public.lockedon_records k where k.state = 'check' order by k.said_at desc, k.created_at, k.id limit 200)),
    'waiting', (select count(*) from public.lockedon_records where state = 'check'),
    'words', (select coalesce(jsonb_object_agg(q.w, q.stage), '{}'::jsonb) from (select distinct on (lower(x.status)) lower(x.status) w, x.stage from public.lockedon_records x where x.kind = 'property' and x.stage is not null and not public.lockedon_never(x.status) order by lower(x.status), x.updated_at desc, x.id) q),
    'runs', (select coalesce(jsonb_agg(jsonb_build_object('run', q.id, 'at', q.at, 'rows', q.rows, 'made', q.leads) order by q.n desc), '[]'::jsonb) from public.lockedon_runs q where q.undone_at is null));
end $$;

create function public.lockedon_settle(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public set jit = off as $$
declare x public.lockedon_records; ch jsonb; r jsonb; hs jsonb; k text; v text; cid uuid; dnc boolean; out_ boolean; ms uuid[];
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  select * into x from public.lockedon_records where id = p_id for update;
  if x.id is null or x.state <> 'check' then raise exception 'That one is settled already'; end if;
  if x.kind = 'mark' then   -- someone who only shares a marked person's email or number: are they that person
    if jsonb_typeof(p->'same') is distinct from 'boolean' then raise exception 'Choose one'; end if;
    if (p->>'same')::boolean then perform public.lockedon_no_contact(x.contact_id, null);
    else
      perform public.lockedon_not_them(array(select jsonb_array_elements_text(x.fields->'ways')), x.contact_id);
      perform public.lockedon_open(x.contact_id, 'You said they are not the person LockedOn marked do not contact'); end if;
    return jsonb_build_object('is', 'here', 'left', (select count(*) from public.lockedon_records where state = 'check'));
  end if;
  if x.fields->>'dnc' = 'true' and jsonb_typeof(p) = 'object' and (p ? 'mark' or p ? 'out' or p ? 'seen' or p ? 'person') then
    for cid in select w.id from public.lockedon_who(x.fields, coalesce((select a->'options' from jsonb_array_elements(x.asks) a where a->>'ask' = 'person' limit 1), '[]'::jsonb)) w where not w.likely and not coalesce(p->'mark' ? w.id::text, false) and p->>'person' is distinct from w.id::text loop
      perform public.lockedon_not_them(array(select w_ from unnest(public.lockedon_asked(x.fields)) w_ where w_ not like 'name:%'), cid);
    end loop;
  end if;
  if coalesce(public.contact_bool(p, 'out'), false) or coalesce(public.contact_bool(p, 'seen'), false) then
    dnc := coalesce(x.fields->>'dnc' = 'true', false); out_ := coalesce(public.contact_bool(p, 'out'), false);
    if x.kind = 'property' then perform public.lockedon_mark_move(x, case when coalesce(public.contact_bool(p, 'gone'), false) then 'left' else 'ask' end); elsif dnc then perform public.lockedon_mark(x.fields, null); end if;
    update public.lockedon_records set state = case when out_ and not (x.property_id is not null and x.asks @> '[{"ask":"property"}]') then 'out' else 'matched' end, reason = case when out_ then 'You left this out' else 'You have seen this' end, asks = '[]'::jsonb,
      fields = case when x.kind = 'client' then case when dnc then public.lockedon_left(x.fields) || public.lockedon_gave(x.fields, x.fields - 'dnc') else '{"left":true}'::jsonb end else x.fields - array['name', 'email', 'phone', 'more', 'client_id', 'address', 'dnc', 'choices', 'stage', 'status', 'ak'] end, digest = split_part(case when x.kind = 'client' then '' else digest end, ':', 1), run_id = null where id = x.id and state = 'check';
    return jsonb_build_object('is', case when coalesce(public.contact_bool(p, 'out'), false) then 'out' else 'here' end);
  end if;
  if p ? 'mark' then
    if x.fields->>'dnc' is distinct from 'true' or jsonb_typeof(p->'mark') is distinct from 'array' or jsonb_array_length(p->'mark') not between 1 and 20 then raise exception 'Choose one'; end if;
    ms := array(select c.id from public.crm_contacts c where p->'mark' ? c.id::text order by (c.archived_at is not null), c.created_at, c.id);
    if cardinality(ms) <> jsonb_array_length(p->'mark') then raise exception 'That person is not on record now'; end if;
    foreach cid in array ms loop perform public.lockedon_no_contact(cid, public.lockedon_text(x.fields, 'client_id', 200), x.fields); end loop;
    select c.id into cid from public.crm_contacts c where c.id = ms[1] and c.archived_at is null;
    if x.kind = 'property' then x.fields := x.fields - 'dnc'; update public.lockedon_records set fields = fields - 'dnc' where id = x.id;
      if public.lockedon_mark_key(x.fields) like 'mark:%' then
        insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, contact_id, came, digest) values ('client', public.lockedon_mark_key(x.fields), '{"dnc":true}', x.said_at, 'matched', ms[1], x.came, public.lockedon_details(x.fields) || '!')
        on conflict (kind, lockedon_id) do update set fields = excluded.fields, state = excluded.state, reason = '', asks = '[]'::jsonb, contact_id = excluded.contact_id, digest = excluded.digest;
      end if;
      if not p ? 'person' then p := p || jsonb_build_object('person', coalesce(cid::text, 'none')); end if;
    else
      if cardinality(ms) = 1 and cid is not null then perform public.lockedon_person_fill(cid, x.fields); end if;
      update public.lockedon_records set state = 'matched', reason = '', asks = '[]'::jsonb, contact_id = ms[1], fields = '{"dnc":true}'::jsonb || public.lockedon_gave(x.fields, x.fields - 'dnc') where id = x.id;
      return jsonb_build_object('is', 'here', 'left', (select count(*) from public.lockedon_records where state = 'check'));
    end if;
  end if;
  if x.kind = 'client' and p ? 'person' then
    select c.id into cid from public.crm_contacts c where c.id::text = p->>'person' and c.archived_at is null; if cid is null then raise exception 'That person is not on record now'; end if;
    perform public.lockedon_person_fill(cid, x.fields);   -- (and the mark, when it has one)
    update public.lockedon_records set state = 'matched', reason = '', asks = '[]'::jsonb, contact_id = cid, fields = case when x.fields->>'dnc' = 'true' then '{"dnc":true}'::jsonb || public.lockedon_gave(x.fields, x.fields - 'dnc') else '{}'::jsonb end where id = x.id;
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
  if ch->>'stage' = 'out' then return public.lockedon_settle(p_id, '{"out":true}'::jsonb || case when coalesce(public.contact_bool(p, 'gone'), false) then '{"gone":true}'::jsonb else '{}'::jsonb end); end if;
  r := x.fields || jsonb_build_object('id', x.lockedon_id, 'status', coalesce(x.fields->>'status', x.status), 'choices', ch, 'gone', coalesce(public.contact_bool(p, 'gone'), false));
  hs := public.lockedon_homes();
  perform public.lockedon_take(jsonb_build_array(r || case when ch ? 'address' then jsonb_build_object('address', ch->>'address') else '{}'::jsonb end), hs);
  hs := public.lockedon_homes();
  r := public.lockedon_property_put(r, x.said_at, hs, x.came, x.run_id, true);
  return (r - array['homes', 'entry']) || jsonb_build_object('left', (select count(*) from public.lockedon_records where state = 'check'), 'lead_id', (select lead_id from public.lockedon_records where id = p_id));
end $$;

create function public.agent_lockedon_settle(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public set jit = off as $$
declare was jsonb; r jsonb;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  was := (select coalesce(jsonb_object_agg(q.contact_id, q.state), '{}'::jsonb) from public.lockedon_records q where q.kind = 'mark' and q.contact_id is not null);
  r := public.lockedon_settle(p_id, p);
  return r || (select jsonb_build_object('marked', coalesce(jsonb_agg(q.nm) filter (where q.state = 'matched'), '[]'::jsonb), 'asking', coalesce(jsonb_agg(q.nm) filter (where q.state = 'check'), '[]'::jsonb))
    from (select public.lockedon_name(q.contact_id) nm, q.state from public.lockedon_records q where q.kind = 'mark' and q.contact_id is not null and was->>q.contact_id::text is distinct from q.state order by q.contact_id) q);
end $$;

create function public.lockedon_keys(p_contact uuid) returns text[] language sql stable set search_path = public as $$
  select array(select (case when m.kind = 'email' then 'email:' else 'phone:' end) || public.lockedon_code(m.value_norm) from public.crm_contact_methods m where m.contact_id = p_contact and m.kind in ('email', 'mobile', 'phone') and public.lockedon_reach(m.kind, m.value) <> '')
$$;
create function public.lockedon_marks_of(p_contact uuid) returns text[] language plpgsql stable set search_path = public as $$
declare f jsonb := public.lockedon_fit_all(p_contact); ks text[] := public.lockedon_keys(p_contact); old text[]; own jsonb := coalesce((select q.fields->'by' from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = p_contact::text), '[]'::jsonb); ns text[] := array(select c.lockedon_client_id from public.crm_contacts c where c.id = p_contact and c.lockedon_client_id is not null
    union select q.lockedon_id from public.lockedon_records q where q.kind = 'client' and q.contact_id = p_contact and q.lockedon_id !~ '^(email|phone):');
begin
  loop   -- (one of theirs may have come with an email or number that another in their name came with too. One with no name is theirs only by what they have themselves)
    old := ns;
    ns := array(with z as materialized (select distinct k from public.lockedon_records q cross join lateral jsonb_object_keys(q.fields->'m') k where q.kind = 'client' and q.state <> 'check' and k <> '+' and k <> all (old) and (q.contact_id = p_contact or q.lockedon_id = any (ks) or (q.fields->'m' ?| old and q.fields->'m'->k <> '[]')))
      select unnest(old) union select z.k from z where not exists (select 1 from public.lockedon_records o where o.kind = 'client' and ((o.fields->'m' ? z.k and public.lockedon_others(o.fields, z.k, f)) or (o.lockedon_id = z.k and o.contact_id <> p_contact)))
        and (own ? z.k or not exists (select 1 from public.lockedon_records o where o.kind = 'mark' and o.state = 'matched' and o.lockedon_id <> p_contact::text and o.fields->'by' ? z.k)
          or exists (select 1 from public.lockedon_records n where n.kind = 'client' and jsonb_array_length(n.fields->'m'->z.k) > 0)));   -- (one with no name that is on somebody else here is theirs)
    exit when cardinality(ns) = cardinality(old);
  end loop;
  return ns;
end $$;
create function public.lockedon_waiting(p_contact uuid) returns setof public.lockedon_records language sql stable set search_path = public as $$
  select q from public.crm_contacts c cross join lateral (select public.lockedon_fit_all(c.id) fit, public.lockedon_marks_of(c.id) ns offset 0) z   -- (worked out once, not for every row)
    cross join lateral (select public.lockedon_keys(c.id) || array(select h.lockedon_id from public.lockedon_records h where h.kind = 'client' and h.lockedon_id ~ '^(email|phone):' and h.fields->>'dnc' = 'true' and (h.contact_id = c.id or h.fields->'m' ?| z.ns)) w offset 0) k
    join public.lockedon_records q on q.state = 'check' and q.fields->>'dnc' = 'true'
   where c.id = p_contact and (q.fields->'choices'->>'person' = c.id::text or public.lockedon_text(q.fields, 'client_id', 200) = any (z.ns) or (q.kind = 'client' and q.lockedon_id = any (z.ns))
      or (public.lockedon_asked(q.fields) && k.w
        and coalesce(public.lockedon_fits(public.lockedon_fit(array[public.lockedon_text(q.fields, 'name', 200)]), z.fit), true)))
$$;
create function public.agent_lockedon_mark(p_contact uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare g public.lockedon_records;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  g := public.lockedon_on(p_contact);
  if g.id is null or g.state = 'out' then return null; end if;
  return (select jsonb_build_object('on', g.state = 'matched', 'ask', g.state = 'check', 'own', c.marketing_consent = 'opted_out' and coalesce(c.consent_source, '') not in (public.lockedon_why(true), public.lockedon_why(false)),
    'ways', (select count(*) from public.crm_contact_methods m join jsonb_to_recordset(g.fields->'closed') z(id uuid, at timestamptz) on m.id = z.id and m.opted_out_at = z.at where m.contact_id = c.id),
    'waits', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('name', nullif(public.lockedon_text(w.fields, 'name', 200), ''), 'address', nullif(public.lockedon_text(w.fields, 'address', 300), ''))) order by w.said_at, w.id), '[]'::jsonb) from public.lockedon_waiting(c.id) w where g.state = 'matched')) from public.crm_contacts c where c.id = p_contact);
end $$;
create function public.agent_lockedon_lift(p_contact uuid, p_waiting int default 0) returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.crm_contacts; g public.lockedon_records; x public.lockedon_records; f jsonb; rest jsonb; ks text[]; bs text[]; n int; own boolean; ws uuid[]; wk text[]; ns text[]; mine boolean; more jsonb; theirs jsonb; part_ text[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  g := public.lockedon_on(p_contact);
  select * into c from public.crm_contacts where id = p_contact and archived_at is null;
  if c.id is null then raise exception 'Person not found'; end if;
  if g.state = 'check' then raise exception 'Say in To check, on the LockedOn page, if they are the person LockedOn means'; end if;
  own := coalesce((public.agent_lockedon_mark(p_contact)->>'own')::boolean, false);
  ws := array(select w.id from public.lockedon_waiting(p_contact) w); wk := array(select distinct k from public.lockedon_waiting(p_contact) w cross join lateral unnest(public.lockedon_asked(w.fields)) k);   -- (wk: the emails and numbers those rows give)
  ns := public.lockedon_marks_of(p_contact);
  if g.id is not null and cardinality(ws) <> coalesce(p_waiting, 0) then raise exception 'What waits in To check about them has changed. Look at it again, then take the mark off'; end if;
  for x in select * from public.lockedon_records q where q.id = any (ws) order by q.id for update loop
    if x.kind = 'client' and x.lockedon_id like 'mark:%' then delete from public.lockedon_records where id = x.id;
    elsif x.kind = 'client' and public.lockedon_gave_rest(x.fields, public.lockedon_fit_all(p_contact), true) is not null then
      update public.lockedon_records set fields = jsonb_build_object('dnc', true, 'gave', public.lockedon_gave_rest(fields, public.lockedon_fit_all(p_contact), true)), state = 'out', reason = 'Not in the portal', asks = '[]', digest = '' where id = x.id;
    else update public.lockedon_records set fields = fields - array['dnc', 'gave'], digest = case when kind = 'client' then '' else digest end, reason = coalesce(nullif(regexp_replace(reason, '^LockedOn says do not contact(, with only a name to go by)?[. ]*', ''), ''), 'Whose LockedOn number this is') where id = x.id; end if;
  end loop;
  n := public.lockedon_open(p_contact, 'You took LockedOn''s do not contact off');
  f := public.lockedon_fit_all(p_contact);
  ks := public.lockedon_keys(p_contact);
  bs := array(select public.lockedon_code('by|' || m.value_norm) from public.crm_contact_methods m where m.contact_id = p_contact and m.kind in ('email', 'mobile', 'phone') and public.lockedon_reach(m.kind, m.value) <> '');
  part_ := array(select distinct k.key from public.lockedon_records q cross join lateral jsonb_each(q.fields->'m') k cross join lateral jsonb_array_elements(q.fields->'nm') z where q.kind = 'client' and q.state <> 'check' and (q.contact_id = p_contact or q.lockedon_id = any (ks))
    and k.key <> all (ns) and k.value ? coalesce(z->>'f', z->>'o') and public.lockedon_fits(jsonb_build_array(z), f));
  for x in select * from public.lockedon_records q where q.kind = 'client' and q.state <> 'check' and q.fields->>'dnc' = 'true' and (q.contact_id = p_contact or q.lockedon_id = c.lockedon_client_id or q.lockedon_id = any (ks) or q.fields->'by' ?| bs
      or (q.contact_id is null and (q.lockedon_id = any (ns) or q.fields->'m' ?| (ns || part_)))) order by q.id for update loop
    mine := x.contact_id is not distinct from p_contact or x.lockedon_id = any (ks || ns) or coalesce(x.fields->'by' ?| bs, false);
    more := (select coalesce(jsonb_object_agg(y.key, y.value - coalesce(o.gone, '{}')), '{}') from jsonb_each((x.fields->'m') - ns) y left join lateral (select array_agg(coalesce(z->>'f', z->>'o')) gone from jsonb_array_elements(x.fields->'nm') z where y.key = any (part_) and public.lockedon_fits(jsonb_build_array(z), f)) o on true
      where y.value = '[]' or y.value - coalesce(o.gone, '{}') <> '[]');
    rest := (select jsonb_agg(z) from jsonb_array_elements(x.fields->'nm') z where not ((mine or x.fields->'m' ?| part_) and coalesce(public.lockedon_fits(jsonb_build_array(z), f), not exists (select 1 from jsonb_each(more) y where y.value ? coalesce(z->>'f', z->>'o'))))
      and (exists (select 1 from jsonb_each(more) y where y.value ? coalesce(z->>'f', z->>'o')) or not exists (select 1 from jsonb_each(x.fields->'m') y where y.value ? coalesce(z->>'f', z->>'o'))));
    theirs := (select jsonb_object_agg(y.key, y.value) from jsonb_each(more) y where y.value = '[]' and exists (select 1 from public.lockedon_records o where o.kind = 'mark' and o.state = 'matched' and o.lockedon_id <> p_contact::text and o.fields->'by' ? y.key));
    if rest is null and not mine and more <> '{}'::jsonb then update public.lockedon_records set fields = fields || jsonb_build_object('m', more) where id = x.id;
    elsif rest is not null then   -- somebody else's too: it stays theirs
      update public.lockedon_records set fields = (fields - 'nm') || jsonb_strip_nulls(jsonb_build_object('nm', rest, 'm', more)), contact_id = case when contact_id = p_contact then null else contact_id end, state = case when contact_id = p_contact then 'out' else state end,
        reason = case when contact_id = p_contact then 'Not in the portal' else reason end where id = x.id;
    elsif x.lockedon_id ~ '^(email|phone):' and theirs is not null then
      update public.lockedon_records set fields = jsonb_build_object('dnc', true, 'any', true, 'm', theirs), state = 'out', reason = 'Not in the portal', contact_id = null where id = x.id;
    elsif x.lockedon_id ~ '^(email|phone|mark):' then delete from public.lockedon_records where id = x.id;
    elsif public.lockedon_gave_rest(x.fields, f, x.contact_id is not distinct from p_contact or x.lockedon_id = c.lockedon_client_id) is not null then
      update public.lockedon_records set fields = jsonb_build_object('dnc', true, 'gave', public.lockedon_gave_rest(fields, f, x.contact_id is not distinct from p_contact or x.lockedon_id = c.lockedon_client_id)),
        state = 'out', reason = 'Not in the portal', contact_id = null, digest = '' where id = x.id;
    else update public.lockedon_records set fields = fields - array['dnc', 'nm', 'any', 'by', 'gave'], digest = '' where id = x.id; end if;
  end loop;
  for x in select * from public.lockedon_records q where q.kind = 'client' and q.fields->>'dnc' = 'true' and (q.id = any (ws) or q.lockedon_id = c.lockedon_client_id or g.fields->'by' ? q.lockedon_id or q.lockedon_id = any (ks || ns || part_ || wk) or q.fields->'m' ?| (ns || part_) or q.fields->'by' ?| bs) loop
    insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, came) values ('mark', 'not:' || x.lockedon_id, jsonb_build_object('who', jsonb_build_array(p_contact)), now(), 'out', 'file')
    on conflict (kind, lockedon_id) do update set fields = q.fields || jsonb_build_object('who', coalesce(q.fields->'who', '[]'::jsonb) - p_contact::text || jsonb_build_array(p_contact));
  end loop;
  perform public.lockedon_not_them(array(select public.lockedon_name_way(v.v) from (values (c.display_name), (c.legal_name), (c.preferred_name)) v(v) where btrim(v.v) <> ''), p_contact);   -- (and a mark with only their name is not theirs again, though it may be somebody else's)
  return jsonb_build_object('ways', coalesce(n, 0), 'own', own, 'waiting', cardinality(ws), 'consent', (select marketing_consent from public.crm_contacts where id = p_contact));
end $$;

do $guard$ declare x record; begin   -- (compared without their whole-line comments)
  for x in select * from (values ('person_join_carry(uuid,uuid)', '261b0eb20211333171f888d76c415961'), ('person_join_take(uuid)', '3823b2edfa3f6644f82090555e9834c0'), ('person_carry_no(uuid,uuid)', '6ab53378adfafd9d187822c28250b3c1'),
      ('double_known(text)', '931990ae445403138ba90c0881d88a63'), ('double_take(text,uuid,uuid)', 'e25ecebb74329fa24ec3953e9b277e3f'), ('agent_home_double_join(uuid,uuid,text)', '0189edd448b7689a2bb90b5205372485'),
      ('agent_goal_double_join(uuid,uuid,text)', 'aa22523fb519c9d4b091baac9e31e846'), ('agent_lead_people_for(uuid)', 'f1b07e4965cb384784fad9fd4ff1c336')) q(f, m) loop
    if (select md5(regexp_replace(p.prosrc, E'\n[ \t]*--[^\n]*', '', 'g')) from pg_proc p where p.oid = to_regprocedure('public.' || x.f)) is distinct from x.m then
      raise exception 'STOPPED: % is not the one the migrations before this left, so 107 would undo a change to it. Nothing was changed. Read it again and put 107''s marked lines into it', x.f; end if;
  end loop;
end $guard$;
create function public.lockedon_carry(p_dup uuid, p_target uuid) returns boolean language plpgsql security definer set search_path = public as $$
declare d public.crm_contacts; t public.crm_contacts; gd public.lockedon_records := public.lockedon_on(p_dup); gt public.lockedon_records := public.lockedon_on(p_target); b jsonb; own_ jsonb;
begin
  if coalesce(gd.state, 'out') = 'out' and coalesce(gt.state, 'out') = 'out' then
    update public.lockedon_records set fields = fields || jsonb_build_object('who', (fields->'who') || jsonb_build_array(p_target)) where kind = 'mark' and lockedon_id like 'not:%' and fields->'who' ? p_dup::text and not fields->'who' ? p_target::text; end if;
  if gd.id is null and gt.id is null then return false; end if;
  select * into d from public.crm_contacts where id = p_dup; select * into t from public.crm_contacts where id = p_target;
  own_ := (select jsonb_agg(m.value_norm) from public.crm_contact_methods m where m.contact_id = p_dup and m.opted_out_at is not null and not exists (select 1 from jsonb_to_recordset(gd.fields->'closed') z(id uuid) where z.id = m.id));
  if gd.state = 'matched' or gt.state = 'matched' then perform public.lockedon_no_contact(p_target, null);
  elsif 'check' in (gd.state, gt.state) then   -- (he is being asked about either: what came across just now closes too)
    perform public.lockedon_close(p_target, array(select distinct w from jsonb_array_elements_text(coalesce(gd.fields->'ways', '[]'::jsonb) || coalesce(gt.fields->'ways', '[]'::jsonb)) w order by 1)); end if;
  if gd.fields ? 'was' and gt.id is null and t.status = 'do_not_contact' then update public.lockedon_records set fields = fields || jsonb_build_object('was', gd.fields->'was') where kind = 'mark' and lockedon_id = p_target::text; end if;
  update public.lockedon_records g set fields = g.fields || jsonb_build_object('closed', (select coalesce(jsonb_agg(z), '[]'::jsonb) from (
      select z from jsonb_array_elements(g.fields->'closed') z where not exists (select 1 from public.crm_contact_methods m where m.id::text = z->>'id' and own_ ? m.value_norm)
      union select jsonb_build_object('id', m.id, 'at', m.opted_out_at) from public.crm_contact_methods m join public.crm_contact_methods o on o.contact_id = p_dup and o.value_norm = m.value_norm and o.opted_out_at = m.opted_out_at
        join jsonb_to_recordset(gd.fields->'closed') y(id uuid) on y.id = o.id where m.contact_id = p_target) q)) where g.kind = 'mark' and g.lockedon_id = p_target::text and g.state <> 'out';
  if d.marketing_consent = 'opted_out' and coalesce(d.consent_source, '') not in (public.lockedon_why(true), public.lockedon_why(false)) then
    b := public.contact_change_state(p_target, 'consent', null);
    update public.crm_contacts set consent_source = coalesce(nullif(btrim(d.consent_source), ''), 'Said no, on the record joined'), consent_at = coalesce(d.consent_at, now()) where id = p_target and consent_source in (public.lockedon_why(true), public.lockedon_why(false));
    if found then perform public.contact_change_put(p_target, 'consent', null, 'Their own no to emails, from the record joined', b, public.contact_change_state(p_target, 'consent', null)); end if;
  end if;
  return t.marketing_consent = 'opted_in' and (select x.marketing_consent = 'opted_out' from public.crm_contacts x where x.id = p_target);
end $$;
create function public.lockedon_join(p_dup uuid, p_target uuid) returns void language plpgsql set search_path = public as $$
declare d public.crm_contacts; x public.lockedon_records; y public.lockedon_records; m public.crm_contact_methods; o public.crm_contact_methods; rn record; e jsonb; f jsonb; q jsonb; es jsonb; ms jsonb; was_ text; mark text := case when 'matched' in ((public.lockedon_on(p_dup)).state, (public.lockedon_on(p_target)).state) then 'yes' end; moved boolean := false; t text := p_target::text;
begin
  select * into d from public.crm_contacts where id = p_dup;
  for x in select * from public.lockedon_records where (kind <> 'mark' or lockedon_id like 'not:%') and (contact_id = p_dup or position(p_dup::text in asks::text || fields::text) > 0) order by id for update loop
    was_ := public.lockedon_as_left(x);
    update public.lockedon_records set contact_id = case when contact_id = p_dup then p_target else contact_id end, asks = replace(asks::text, p_dup::text, t)::jsonb, fields = replace(fields::text, p_dup::text, t)::jsonb where id = x.id returning * into y;
    update public.lockedon_runs set made = replace(made::text, was_, public.lockedon_as_left(y))::jsonb where undone_at is null and position(was_ in made::text) > 0;
  end loop;
  if d.lockedon_client_id is not null then
    update public.crm_contacts set lockedon_client_id = d.lockedon_client_id where id = p_target and lockedon_client_id is null;
    moved := exists (select 1 from public.crm_contacts where id = p_target and lockedon_client_id = d.lockedon_client_id);   -- (the doubles page has filled it already)
    if moved then update public.crm_contacts set lockedon_client_id = null where id = p_dup; end if;
  end if;
  perform public.lockedon_carry(p_dup, p_target);   -- (again: what has come across since is closed too)
  if mark = 'yes' then perform public.lockedon_no_contact(p_target, null); end if;
  update public.lockedon_records set state = 'out', reason = '', asks = '[]'::jsonb, contact_id = null where kind = 'mark' and lockedon_id = p_dup::text and state <> 'out';
  for rn in select r.id, r.made from public.lockedon_runs r where r.undone_at is null and position(p_dup::text in r.made::text) + position(t in r.made::text) > 0 order by r.n for update loop
    es := '[]'::jsonb;
    for e in select z from jsonb_array_elements(rn.made) with ordinality y_(z, n) order by n loop
      if e ? 'was' then e := e || jsonb_build_object('was', replace((e->'was')::text, p_dup::text, t)::jsonb); end if;
      if e->>'person' in (p_dup::text, t) and not e->'made' ? 'contact' then
        f := e->'made'->'filled';
        if f is not null then
          ms := '[]'::jsonb;
          for q in select z from jsonb_array_elements(coalesce(f->'methods', '[]'::jsonb)) z loop
            select * into m from public.crm_contact_methods where id = (q->>'id')::uuid;
            if m.id is null then continue; end if;
            if e->>'person' = p_dup::text then
              select * into o from public.crm_contact_methods where contact_id = p_target and kind = m.kind and value_norm = m.value_norm and created_at = now();
              if o.id is not null then m.opted_out_at := null; ms := ms || case when q = public.lockedon_method_left(m) or q = public.lockedon_method_left((select z_ from public.crm_contact_methods z_ where z_.id = m.id)) then public.lockedon_method_left(o) else jsonb_build_object('id', o.id, 'as', 'changed') end; end if;
            else   -- the one kept: only opted out by the join is still as the import left it
              o := m; o.opted_out_at := null; ms := ms || case when q <> public.lockedon_method_left(m) and q = public.lockedon_method_left(o) then public.lockedon_method_left(m) else q end;
            end if;
          end loop;
          f := case when jsonb_array_length(ms) > 0 then f || jsonb_build_object('methods', ms) else f - 'methods' end;
          if e->>'person' = p_dup::text then f := case when moved then f - 'name' else f - array['name', 'client_id'] end; end if;   -- (their name stays on the record put away)
          e := jsonb_set(e, '{made}', case when f = '{}'::jsonb then (e->'made') - 'filled' else (e->'made') || jsonb_build_object('filled', f) end);
        end if;
        if e->'made'->>'person_on_lead' = p_dup::text then e := jsonb_set(e, '{made,person_on_lead}', to_jsonb(t)); end if;
        e := e || jsonb_build_object('person', p_target);
      end if;
      es := es || jsonb_build_array(e);
    end loop;
    update public.lockedon_runs set made = es where id = rn.id and made is distinct from es;
  end loop;
end $$;
create or replace function public.person_join_carry(p_dup uuid, p_target uuid) returns void language plpgsql set search_path = public as $$
begin
  if p_dup is null or p_target is null or p_dup = p_target then return; end if;
  insert into public.crm_contact_tags (contact_id, tag_id) select p_target, x.tag_id from public.crm_contact_tags x where x.contact_id = p_dup on conflict do nothing;
  insert into public.crm_property_links as y (contact_id, property_id, role, is_current, started_on, notes, source)
  select p_target, x.property_id, x.role, true, x.started_on, x.notes, x.source from public.crm_property_links x where x.contact_id = p_dup and x.role in ('enquirer', 'open_home_attendee', 'viewing') and x.is_current
  on conflict (contact_id, property_id, role) do update set started_on = case when y.is_current then greatest(y.started_on, excluded.started_on) else excluded.started_on end, is_current = true, ended_on = null;
  update public.crm_contacts t set card_doc_id = d.card_doc_id from public.crm_contacts d where t.id = p_target and d.id = p_dup and t.card_doc_id is null and public.person_card_fits(p_target, d.card_doc_id);
  perform public.lockedon_join(p_dup, p_target);   -- 107: and what LockedOn has said of them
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
      if not pg_try_advisory_xact_lock(hashtext('lockedon')) then raise exception using errcode = 'lock_not_available', message = 'LockedOn is busy'; end if;   -- 107
      perform 1 from public.lockedon_records where contact_id = any (who) or position(l.contact_id::text in asks::text || fields::text) > 0 for update nowait;   -- 107
      perform 1 from public.lockedon_runs where undone_at is null and position(l.contact_id::text in made::text) + position(l.doubt_contact_id::text in made::text) > 0 for update nowait;   -- 107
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
end 
$$;

create function public.lockedon_repoint(p_col text, p_go uuid, p_keep uuid) returns void language plpgsql security definer set search_path = public as $$
declare x public.lockedon_records; y public.lockedon_records; rn record; es jsonb; was_ text; g text := p_go::text; k text := p_keep::text; ak text; w text := case p_col when 'lead_id' then 'lead' else 'home' end; m text := case p_col when 'lead_id' then 'lead' else 'property' end;
begin
  if p_col = 'property_id' then select public.lockedon_code(public.map_key(p.address)) into ak from public.properties p where p.id = p_go and public.map_key(p.address) is distinct from (select public.map_key(q.address) from public.properties q where q.id = p_keep); end if;
  for x in select * from public.lockedon_records q where case p_col when 'lead_id' then q.lead_id else q.property_id end = p_go or position(g in q.asks::text || q.fields::text) > 0 order by q.id for update loop
    was_ := public.lockedon_as_left(x);
    update public.lockedon_records q set property_id = case when p_col = 'property_id' and q.property_id = p_go then p_keep else q.property_id end, lead_id = case when p_col = 'lead_id' and q.lead_id = p_go then p_keep else q.lead_id end,
      asks = replace(q.asks::text, g, k)::jsonb, fields = replace(q.fields::text, g, k)::jsonb || case when ak is not null and q.property_id = p_go and q.kind = 'property' and q.state <> 'check' and not q.fields ? 'ak' then jsonb_build_object('ak', ak) else '{}'::jsonb end
     where q.id = x.id returning * into y;
    update public.lockedon_runs set made = replace(made::text, was_, public.lockedon_as_left(y))::jsonb where undone_at is null and position(was_ in made::text) > 0;
  end loop;
  for rn in select r.id, r.made from public.lockedon_runs r where r.undone_at is null and position(g in r.made::text) > 0 order by r.n for update loop
    select jsonb_agg(z.e || case when z.e->>w = g and coalesce(z.e->'made'->>m, '') <> g then jsonb_build_object(w, p_keep) else '{}'::jsonb end
        || case when z.e ? 'was' then jsonb_build_object('was', replace((z.e->'was')::text, g, k)::jsonb) else '{}'::jsonb end order by z.o) into es from jsonb_array_elements(rn.made) with ordinality z(e, o);
    update public.lockedon_runs set made = es where id = rn.id and made is distinct from es;
  end loop;
end $$;
CREATE OR REPLACE FUNCTION public.person_carry_no(p_dup uuid, p_target uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare d public.crm_contacts; t public.crm_contacts; c public.crm_contacts; em public.crm_contact_methods; how text; ts timestamptz;
  lo boolean;   -- 107
begin
  if p_dup is null or p_target is null or p_dup = p_target then return false; end if;
  perform public.contact_take(p_dup, true);
  perform public.contact_take(p_target, false);
  lo := public.lockedon_carry(p_dup, p_target);   -- 107: a mark of LockedOn's on either closes every way to reach the one kept, whether or not the newer record is put away
  select * into d from public.crm_contacts where id = p_dup; select * into t from public.crm_contacts where id = p_target;
  if d.id is null or t.id is null then return false; end if;
  update public.crm_contact_methods m set opted_out_at = q.at
    from (select x.kind, x.value_norm, min(x.opted_out_at) as at from public.crm_contact_methods x where x.contact_id = d.id and x.opted_out_at is not null and x.value_norm <> '' group by x.kind, x.value_norm) q
   where m.contact_id = t.id and m.opted_out_at is null and m.value_norm = q.value_norm and (m.kind = q.kind or (m.kind in ('mobile', 'phone') and q.kind in ('mobile', 'phone')));
  update public.crm_contacts set status = 'do_not_contact' where id = t.id and d.status = 'do_not_contact' and status in ('active', 'inactive');
  if lo then return true; end if;   -- 107: their yes became a no just now, by that
  if t.marketing_consent = 'opted_out' then return false; end if;
  select * into em from public.crm_contact_methods x where x.contact_id = d.id and x.kind = 'email' and x.opted_out_at is not null order by x.opted_out_at limit 1;
  if d.marketing_consent = 'opted_out' then how := nullif(btrim(d.consent_source), ''); ts := d.consent_at;
  elsif (t.marketing_consent = 'opted_in' and (em.id is not null or d.status = 'do_not_contact')) or (d.status = 'do_not_contact' and t.status not in ('active', 'inactive', 'do_not_contact')) then
    how := 'From the record joined on ' || public.contact_day((now() at time zone 'Pacific/Auckland')::date) || ': ' || case when em.id is not null then 'no to emails at ' || em.value else 'do not contact' end;
    ts := em.opted_out_at;
  else return false; end if;
  update public.crm_contacts set marketing_consent = 'opted_out', consent_source = left(how, 200), consent_at = coalesce(ts, now()) where id = t.id returning * into c;
  perform public.contact_change_put(t.id, 'consent', null, 'Emails from you: ' || case t.marketing_consent when 'opted_in' then 'Yes' else 'Not asked' end || ' to No' || coalesce(', ' || c.consent_source, '') || ', ' || public.contact_day((c.consent_at at time zone 'Pacific/Auckland')::date),
    jsonb_build_object('state', t.marketing_consent, 'how', t.consent_source, 'at', t.consent_at), jsonb_build_object('state', c.marketing_consent, 'how', c.consent_source, 'at', c.consent_at));
  return t.marketing_consent = 'opted_in';
end $function$;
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
create or replace function public.double_take(p_kind text, p_keep uuid, p_go uuid) returns void
language plpgsql security definer set search_path = public as $$
declare r record; k text;
begin
  for i in 1 .. 8 loop
    begin
      for k in
        select 'lw0-person:' || q.value_norm from public.crm_contact_methods q where p_kind = 'person' and q.contact_id in (p_keep, p_go) and q.kind = 'email' and coalesce(q.value_norm, '') <> ''
        union select 'lockedon'   -- 107: no import, message or answer about LockedOn is under way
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
end 
$$;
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
  perform public.lockedon_repoint('lead_id', p_go, p_keep);   -- 107: what LockedOn has said of it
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
end 
$$;
CREATE OR REPLACE FUNCTION public.agent_lead_people_for(p_property uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('contact_id', c.id, 'name', coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''),
      'email', (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.got is distinct from 'found' and (m.opted_out_at is null or public.lockedon_shut(m)) order by m.is_primary desc, m.created_at limit 1),   -- 107: one only LockedOn's mark closed is still theirs
      'no', case when c.status = 'do_not_contact' or (public.lockedon_on(c.id)).state = 'matched' then 'contact' when (public.lockedon_on(c.id)).state = 'check' then 'ask' when c.marketing_consent = 'opted_out' then 'emails' end,   -- 107: what the page says beside it: do not contact, asked about in To check, or no to marketing emails
      'phone', (select m.value from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') order by m.is_primary desc, m.created_at limit 1),
      'lead_id', q.lead_id, 'part', q.part) order by q.first), '[]'::jsonb)
    from (select y.contact_id, min(y.lead_id::text)::uuid lead_id, min(y.at) first, min(y.part) filter (where y.part is not null) part from (
            select x.contact_id, l.id lead_id, x.created_at at, null::text part from public.leads l
              join public.crm_property_links x on x.property_id = l.property_id and x.role = 'owner' and x.is_current and x.source = 'lead'
             where l.property_id = p_property and l.status = 'open'
            union all
            select lp.contact_id, l.id, lp.created_at, lp.part from public.leads l join public.lead_people lp on lp.lead_id = l.id
             where l.property_id = p_property and l.status = 'open') y group by y.contact_id) q
    join public.crm_contacts c on c.id = q.contact_id where c.archived_at is null);
end $function$;

insert into public.app_secrets (name, value) values ('lockedon_feed', encode(extensions.gen_random_bytes(32), 'hex')) on conflict (name) do nothing;
insert into public.app_secrets (name, value) values ('lockedon_codes', encode(extensions.gen_random_bytes(32), 'hex')) on conflict (name) do nothing;

create function public.lockedon_feed(p_secret text, p jsonb) returns jsonb language plpgsql security definer set search_path = public set jit = off as $$
declare ty text := p->>'type'; lid text := public.lockedon_text(p, 'id', 200); said timestamptz; hs jsonb; r jsonb; who jsonb; rec public.lockedon_records; cid uuid; pid uuid; d date; ad text; k text; hk text; dnc boolean := public.lockedon_marked(p, 'dnc'); gone boolean := public.lockedon_marked(p, 'deleted'); clash boolean := false; mk text; lk uuid; ob jsonb; nb jsonb; x uuid[]; dg text;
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
    if gone then
      if dnc then who := public.lockedon_mark(p - 'choices', (select l.id from public.leads l where l.id = rec.lead_id and coalesce(public.map_key(public.lockedon_text(p, 'address', 300)) = public.map_key(l.place), false))); perform public.lockedon_mark_put(p - 'choices', who, said, 'feed'); end if;
      if rec.id is null or rec.said_at > said or rec.state = 'out' then return '{"is":"out"}'; end if;
      if rec.lead_id is not null and exists (select 1 from public.leads l where l.id = rec.lead_id and l.status = 'open' and l.became_file_at is null) then
        update public.lockedon_records set state = 'check', reason = 'LockedOn has deleted this property, and your lead here is still open', asks = '[{"ask":"seen"}]', said_at = said, digest = 'deleted' where id = rec.id and digest <> 'deleted';
        return '{"is":"check"}'; end if;
      perform public.lockedon_mark_move(rec, 'ask');
      update public.lockedon_records set state = 'out', reason = 'Deleted in LockedOn', asks = '[]', fields = '{}', said_at = said, digest = 'deleted' where id = rec.id;
      return '{"is":"out"}';
    end if;
    r := p - array['choices', 'stage', 'type', 'said_at', 'deleted', 'ak'];
    r := public.lockedon_property_put(r || jsonb_build_object('stage', public.lockedon_word_stage(p->>'status')), said, hs, 'feed', null, false);
    return jsonb_build_object('is', r->>'is');
  end if;

  if ty = 'client' then
    if rec.said_at <= said and public.lockedon_number_moved(rec, p) then select * into rec from public.lockedon_records where id = rec.id for update;
    elsif rec.state = 'matched' and rec.fields->>'dnc' = 'true' and rec.contact_id is not null and rec.said_at <= said and not dnc and coalesce(not public.lockedon_fits(public.lockedon_fit_of(rec.contact_id), public.lockedon_fit(array[public.lockedon_text(p, 'name', 200)])), false) then
      who := public.lockedon_person_is((p - 'choices') || jsonb_build_object('client_id', lid), null);
      if who->>'is' = 'known' and (who->>'id')::uuid <> rec.contact_id then update public.lockedon_records set fields = case when fields ? 'by' then fields else fields - 'dnc' end, digest = '', state = 'out', contact_id = null where id = rec.id; select * into rec from public.lockedon_records where id = rec.id for update; end if;
    end if;
    ob := (p - 'choices') || jsonb_build_object('client_id', lid); dnc := dnc or coalesce(public.lockedon_flag_row(ob) = 'yes', false);
    who := case when dnc then public.lockedon_mark(ob, null) else public.lockedon_person_is(ob, null) end; if who ? 'off' then dnc := false; end if; dg := public.lockedon_details(ob) || case when dnc then '!' else '' end;
    if gone or (rec.id is not null and rec.said_at > said) then
      if dnc and not who ? 'carried' and rec.state = 'check' and coalesce(public.lockedon_fits(public.lockedon_fit(array[public.lockedon_text(rec.fields, 'name', 200)]), public.lockedon_fit(array[public.lockedon_text(ob, 'name', 200)])), true) then
        update public.lockedon_records set fields = fields || '{"dnc":true}' where id = rec.id;
        if not public.lockedon_nameless(ob - 'client_id') and not public.lockedon_asked(rec.fields) @> public.lockedon_asked(ob) then perform public.lockedon_mark_put(ob - 'client_id', who, said, 'feed'); end if;
      elsif dnc and rec.state = 'check' and not public.lockedon_nameless(ob - 'client_id') then perform public.lockedon_mark_put(ob - 'client_id', who, said, 'feed');
      elsif dnc then perform public.lockedon_mark_put(ob, who, said, 'feed'); end if;
      return case when gone then '{"is":"out"}' else '{"is":"here","old":true}' end::jsonb;
    end if;
    if rec.id is not null and rec.digest = dg and rec.state <> 'out' and not (rec.state = 'matched' and rec.contact_id is null) then return '{"is":"here","same":true}'; end if;
    if who->>'is' = 'known' then perform public.lockedon_person_fill((who->>'id')::uuid, ob); end if;
    mk := public.lockedon_client_put(ob, lid, dnc, who, said, 'feed');
    return jsonb_build_object('is', case mk when 'known' then 'here' when 'check' then 'check' else 'out' end);
  end if;

  ob := p - 'choices'; dnc := dnc or coalesce(public.lockedon_flag_row(ob) = 'yes', false);
  who := case when dnc then public.lockedon_mark(ob, null) else public.lockedon_person_is(ob, null) end; if who ? 'off' then dnc := false; end if;
  if dnc then mk := public.lockedon_mark_put(ob, who, said, 'feed'); end if;
  if gone then return '{"is":"out"}'; end if;
  if who->>'is' <> 'known' then return jsonb_build_object('is', case when mk = 'asks' then 'check' else 'dropped' end); end if;
  cid := (who->>'id')::uuid; ad := public.lead_addr(public.lockedon_text(p, 'address', 300)); k := public.map_key(ad);
  begin d := (p->>'on')::date; exception when others then d := null; end;
  if d is null or d > (now() at time zone 'Pacific/Auckland')::date then return '{"refused":"on"}'; end if;
  if rec.id is not null and (rec.said_at > said or rec.digest = md5(concat_ws('|', cid, d, ad, p->>'property_id'))) then return '{"is":"here","same":true}'; end if;
  select q.property_id, public.map_key(h.address), not coalesce(ad = '' or k = public.map_key(h.address) or (q.state <> 'check' and q.fields->>'ak' = public.lockedon_code(coalesce(k, lower(ad)))), false) or q.asks @> '[{"ask":"property"}]' into pid, hk, clash
    from public.lockedon_records q join public.properties h on h.id = q.property_id where q.kind = 'property' and q.lockedon_id = public.lockedon_text(p, 'property_id', 200);
  clash := coalesce(clash, false); if clash then pid := null; end if;
  if pid is null and not clash and k is not null then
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
  end if;
  insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, asks, property_id, contact_id, came, digest)
  values ('inspection', lid, jsonb_strip_nulls(jsonb_build_object('on', d, 'address', case when pid is null then nullif(ad, '') end)), said, case when pid is null then 'check' else 'matched' end, case when pid is null then 'An open home visit by ' || left(public.lockedon_name(cid), 80) || ', at a home that could not be placed for certain' else '' end,
    case when pid is null then '[{"ask":"visit"}]'::jsonb else '[]'::jsonb end, pid, cid, 'feed', dg)
  on conflict (kind, lockedon_id) do update set fields = excluded.fields, said_at = greatest(q.said_at, excluded.said_at), state = excluded.state, reason = excluded.reason, asks = excluded.asks, property_id = excluded.property_id, contact_id = excluded.contact_id, digest = excluded.digest;
  return jsonb_build_object('is', case when pid is null then 'check' else 'here' end);
end $$;

create function public.agent_pipeline(p_near uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare hs jsonb; ls jsonb; nr jsonb; ks text[]; t text; ss jsonb; st jsonb;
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
  select coalesce(jsonb_agg(q.s order by q.s), '[]'::jsonb) into ss from (select btrim(m.suburb) s from public.market_sales m union select btrim(u) from public.suburb_groups g cross join lateral unnest(g.suburbs) u) q where q.s <> '';
  select coalesce(jsonb_agg(distinct a.k), '[]'::jsonb) into st
    from (select public.map_key(z.d) k, regexp_replace(public.map_key_street(z.d), '^\S+ ', '') s from (select x->>'address' d from jsonb_array_elements(hs) x union select nr->>'address'
            union select coalesce(nullif(p.address, ''), l.place) from public.leads l left join public.properties p on p.id = l.property_id where l.kind = 'seller' and l.status = 'open' and l.became_file_at is null) z) a
    join (select distinct regexp_replace(split_part(m.addr_key, '|', 1), '^\S+ ', '') s from public.market_sales m where m.addr_key like '%|%') b on b.s = a.s where a.k is not null;
  return jsonb_build_object('homes', hs, 'leads', ls, 'near', nr, 'points', (select coalesce(jsonb_object_agg(m.addr_key, public.map_point_json(m)), '{}'::jsonb) from public.map_points m where m.addr_key = any (ks)), 'tiles', t, 'suburbs', ss, 'streets', st,
    'waiting', (select count(*) from public.lockedon_records where state = 'check'));
end $$;

revoke all on function public.agent_pipeline(uuid), public.agent_map_point(jsonb), public.agent_lockedon(), public.agent_lockedon_check(jsonb), public.agent_lockedon_import(jsonb), public.agent_lockedon_undo(uuid), public.agent_lockedon_settle(uuid, jsonb), public.agent_lockedon_mark(uuid), public.agent_lockedon_lift(uuid, int) from public, anon;
grant execute on function public.agent_pipeline(uuid), public.agent_map_point(jsonb), public.agent_lockedon(), public.agent_lockedon_check(jsonb), public.agent_lockedon_import(jsonb), public.agent_lockedon_undo(uuid), public.agent_lockedon_settle(uuid, jsonb), public.agent_lockedon_mark(uuid), public.agent_lockedon_lift(uuid, int) to authenticated;
revoke all on function public.lockedon_feed(text, jsonb) from public, anon, authenticated;
grant execute on function public.lockedon_feed(text, jsonb) to service_role;
revoke all on function public.map_keys(text), public.map_key(text), public.map_key_street(text), public.map_point_put(text, text, double precision, double precision, text, text, jsonb), public.map_point_json(public.map_points), public.map_same_house(text, text), public.map_point_from_lookup(),
  public.lockedon_never(text), public.lockedon_text(jsonb, text, int), public.lockedon_word_stage(text), public.lockedon_name(uuid), public.lockedon_just_made(uuid), public.lockedon_homes(), public.lockedon_person_is(jsonb, uuid), public.lockedon_no_contact(uuid, text, jsonb), public.lockedon_mark_ways(uuid, jsonb),
  public.lockedon_person_fill(uuid, jsonb), public.lockedon_person_make(jsonb), public.lockedon_lead_person(uuid, uuid, text), public.lockedon_property_put(jsonb, timestamptz, jsonb, text, uuid, boolean), public.lockedon_take(jsonb, jsonb),
  public.lockedon_run(jsonb, uuid), public.lockedon_his(), public.lockedon_touched(regclass, uuid, timestamptz[]), public.lockedon_hold(regclass, uuid, timestamptz[], timestamptz[], text), public.lockedon_marked(jsonb, text), public.lockedon_flagged(jsonb), public.lockedon_not_for(text, jsonb), public.lockedon_off_them(jsonb, uuid), public.lockedon_code(text), public.lockedon_reach(text, text), public.lockedon_holders(text, text), public.lockedon_names(text), public.lockedon_who(jsonb, jsonb), public.lockedon_details(jsonb),
  public.lockedon_held(jsonb), public.lockedon_client_put(jsonb, text, boolean, jsonb, timestamptz, text), public.lockedon_mark_key(jsonb), public.lockedon_mark(jsonb, uuid), public.lockedon_mark_done(jsonb, uuid), public.lockedon_fit_all(uuid), public.lockedon_gave(jsonb, jsonb), public.lockedon_gave_rest(jsonb, jsonb, boolean), public.lockedon_number_moved(public.lockedon_records, jsonb), public.lockedon_mark_put(jsonb, jsonb, timestamptz, text, text), public.lockedon_mark_move(public.lockedon_records, text), public.lockedon_mark_own(jsonb, timestamptz, text, text), public.lockedon_alone(public.lockedon_records), public.lockedon_away(uuid), public.lockedon_nameless(jsonb), public.lockedon_by(jsonb), public.lockedon_marked_by(uuid), public.lockedon_join(uuid, uuid), public.lockedon_mark_hold(text, text[], text[], uuid, jsonb, text), public.lockedon_fit(text[]), public.lockedon_fits(jsonb, jsonb), public.lockedon_fit_of(uuid), public.lockedon_nm(jsonb, jsonb, text), public.lockedon_flag(jsonb), public.lockedon_said(jsonb, uuid), public.lockedon_name_way(text), public.lockedon_flag_row(jsonb), public.lockedon_alike(text[]), public.lockedon_couple(uuid, text), public.lockedon_would(jsonb, uuid), public.lockedon_shut(public.crm_contact_methods), public.lockedon_settle(uuid, jsonb), public.lockedon_waiting(uuid), public.lockedon_keys(uuid), public.lockedon_marks_of(uuid), public.lockedon_asked(jsonb), public.lockedon_others(jsonb, text, jsonb), public.lockedon_wins(), public.lockedon_on(uuid), public.lockedon_why(boolean), public.lockedon_close(uuid, text[]), public.lockedon_ask(uuid, jsonb), public.lockedon_open(uuid, text), public.lockedon_not_them(text[], uuid), public.lockedon_left(jsonb), public.lockedon_carry(uuid, uuid), public.lockedon_repoint(text, uuid, uuid),
  public.lockedon_not_theirs(text, uuid[], jsonb), public.lockedon_all(jsonb, text), public.lockedon_more(jsonb), public.lockedon_with(jsonb, jsonb), public.lockedon_each(jsonb), public.lockedon_holding(jsonb), public.lockedon_number(jsonb), public.lockedon_own_number(uuid), public.lockedon_mark_others(jsonb, uuid), public.lockedon_named(jsonb), public.lockedon_back(), public.lockedon_added(),
  public.lockedon_as_left(public.lockedon_records), public.lockedon_method_left(public.crm_contact_methods) from public, anon, authenticated;$mig$;

  -- ── applying 107 changes nothing already here ──
  foreach t in array array['properties', 'leads', 'crm_contacts', 'crm_contact_methods', 'crm_property_links', 'council_lookups', 'property_timelines', 'agreements', 'signatures', 'person_links'] loop
    execute format('select md5(coalesce(string_agg(to_jsonb(q)::text, ''|'' order by q.id), '''')) from public.%I q', t) into x;
    out := out || 'no row of ' || t || ' changed: ' || (x = before_->>t) || '; ';
  end loop;
  select string_agg(p.proname || ':' || md5(pg_get_functiondef(p.oid)) || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and not p.proname = any (tims || inner_ || joins_ || 'lockedon_feed'::text);
  out := out || 'no other function, or its grants, changed: ' || (x = fns_before) || '; ';
  select string_agg(p.proname || ':' || regexp_replace(regexp_replace(pg_get_functiondef(p.oid), '\n(\s*--|[^\n]*-- 107)[^\n]*', '', 'g'), '\s+', ' ', 'g') || ':' || coalesce(p.proacl::text, ''), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (joins_);
  out := out || 'the eight it replaces are as they were, but for lines marked 107: ' || (x = join_before) || '; ';
  out := out || 'the functions 107 makes are the ones named: ' || ((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text)) = cardinality(tims || inner_) + 1) || '; ';
  select string_agg(tgrelid::regclass::text || '.' || tgname || ':' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname not in ('map_point_from_lookup', 'touch_map_points', 'touch_lockedon_records', 'lockedon_wins', 'lockedon_back', 'lockedon_added');
  out := out || 'no other trigger changed: ' || (x = trg_before) || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.schemaname, q.tablename, q.policyname), '')) into x from pg_policies q where q.tablename not in ('map_points', 'lockedon_records', 'lockedon_runs');
  out := out || 'no other policy changed: ' || (x = pol_before) || '; ';
  out := out || 'Tim''s functions: definer, search path public, signed-in only: ' || (select bool_and(p.prosecdef and 'search_path=public' = any (p.proconfig) and has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims)) || '; ';
  out := out || 'the inner ones: nobody, search path public: ' || (select bool_and('search_path=public' = any (p.proconfig) and not has_function_privilege('authenticated', p.oid, 'EXECUTE') and not has_function_privilege('anon', p.oid, 'EXECUTE'))
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (inner_)) || '; ';
  out := out || 'the feed: the service role only: ' || (has_function_privilege('service_role', 'public.lockedon_feed(text,jsonb)', 'EXECUTE') and not has_function_privilege('authenticated', 'public.lockedon_feed(text,jsonb)', 'EXECUTE') and not has_function_privilege('anon', 'public.lockedon_feed(text,jsonb)', 'EXECUTE')) || '; ';
  out := out || 'nothing 107 makes is open to everyone: ' || (not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text) and a.grantee = 0)
      and (select bool_and(p.proacl is not null) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = any (tims || inner_ || 'lockedon_feed'::text))) || '; ';
  out := out || 'the three tables: row security on, read only: ' || (select bool_and(c.relrowsecurity and has_table_privilege('authenticated', c.oid, 'SELECT') and not has_table_privilege('authenticated', c.oid, 'INSERT') and not has_table_privilege('authenticated', c.oid, 'UPDATE') and not has_table_privilege('authenticated', c.oid, 'DELETE') and not has_table_privilege('anon', c.oid, 'SELECT'))
      from pg_class c where c.oid in ('public.map_points'::regclass, 'public.lockedon_records'::regclass, 'public.lockedon_runs'::regclass)) || '; ';
  out := out || 'the feed''s secret is made, and no map setting is: ' || ((select length(value) from public.app_secrets where name = 'lockedon_feed') = 64 and not exists (select 1 from public.app_secrets where name = 'map_tiles')) || '; ';
  out := out || 'every point comes from a good lookup, one a home: ' || (not exists (select 1 from public.map_points m where m.came_from <> 'lookup' or m.state = 'none' or not exists (select 1 from public.council_lookups c where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and public.map_key(c.asked) = m.addr_key))) || '; ';
  out := out || 'and none was missed: ' || (not exists (select 1 from public.council_lookups c where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and public.map_key(c.asked) is not null and not exists (select 1 from public.map_points m where m.addr_key = public.map_key(c.asked)))) || '; ';

  out := out || 'a dot only where the lookup matched the same house number, else one to check: ' || (not exists (select 1 from public.map_points m where (m.state = 'found') <> public.map_same_house(m.address, m.matched))) || '; ';
  out := out || 'the same house: a flat is at its number, next door and 14A for 14 are not: ' || (public.map_same_house('Flat 2, 14 Rbmap Street, Rbvale', '14 Rbmap Street, Rbvale') and public.map_same_house('14a Rbmap St', '14A RBMAP STREET') and not public.map_same_house('14 Rbmap Street', '16 Rbmap Street')
    and not public.map_same_house('14 Rbmap Street', '14A Rbmap Street') and not public.map_same_house('14 Rbmap Street', '') and not public.map_same_house('Rbmap Street', 'Rbmap Street')) || '; ';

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
    ('9003 Rbmap Street, Rbvale', null, 'ok', '{"point":{"x":1406000,"y":4917000,"wkid":2193}}', 'rb'), ('9004 Rbmap Street, Rbvale', null, 'weak', '{"point":{"x":170.52,"y":-45.92,"wkid":4326}}', 'rb'), ('9005 Rbmap Street, Rbvale', null, 'ok', '{"point":{"x":"no","y":{},"wkid":4326}}', 'rb'),
    ('9007 Rbmap Street, Rbvale', '9009 Rbmap Street, Rbvale', 'ok', '{"point":{"x":170.53,"y":-45.92,"wkid":4326}}', 'rb');
  out := out || 'a lookup that matched next door is one to check, never a dot: ' || ((select state = 'check' and lon is null and matched = '9009 Rbmap Street, Rbvale' from public.map_points where addr_key = public.map_key('9007 Rbmap Street, Rbvale'))) || '; ';
  out := out || 'a pin by hand is never written over: ' || ((select lon from public.map_points where addr_key = public.map_key('9001 Rbmap Street, Rbvale')) = 170.51) || '; ';
  out := out || 'a new lookup gives its point, and one not in 4326, unsure or broken gives none, and is still kept: ' || (exists (select 1 from public.map_points where addr_key = public.map_key('9002 Rbmap Street, Rbvale') and came_from = 'lookup' and lat = -45.92)
    and not exists (select 1 from public.map_points where addr_key in (public.map_key('9003 Rbmap Street, Rbvale'), public.map_key('9004 Rbmap Street, Rbvale'), public.map_key('9005 Rbmap Street, Rbvale'))) and (select count(*) from public.council_lookups where created_by = 'rb') = 6) || '; ';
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
  insert into public.market_sales (suburb, sold_on, price, address, source_ref) values ('Rbvale', current_date - 30, 500000, '7 Rbmap Street', 'rb-pm-1');
  insert into public.suburb_groups (name, suburbs) values ('Rb group', array['Rblisted']);
  j2 := public.agent_pipeline();
  out := out || 'the suburbs and streets Buyer-safe may say are the Sales library''s and his lists'', and never a word typed in an address: ' || (j2->'suburbs' @> '["Rbvale","Rblisted"]'::jsonb and not j2->'suburbs' ? 'Rbhill' and j2->'streets' ? public.map_key('9014 Rbmap Street, Rbvale') and jsonb_array_length(j->'streets') < jsonb_array_length(j2->'streets')) || '; ';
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

  -- ── one LockedOn id, two addresses ──
  perform set_config('request.jwt.claims', agent, true);
  words := '{"rb prospect":"lead","rb gone":"out"}';
  req := jsonb_build_object('said_at', now() - interval '20 minutes', 'words', words, 'rows', '[{"n":1,"id":"RBX1","status":"Rb prospect","address":"9050 Rbmap Street, Rbvale","name":"Una Rbmapfirst","email":"rb-pm-una@example.com"},
    {"n":2,"id":"RBX1","status":"Rb prospect","address":"9051 Rbmap Street, Rbvale","name":"Vic Rbmapsecond","email":"rb-pm-vic@example.com"}]'::jsonb);
  j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark'));
  select l.id, l.property_id into l4, p5 from public.leads l where l.place = '9050 Rbmap Street, Rbvale';
  out := out || 'one id on two addresses in a file: the second is asked about, and nobody is put on the first: ' || (j2->'counts' = '{"here":0,"new":1,"check":1,"out":0}'::jsonb and l4 is not null and (select count(*) from public.lead_people where lead_id = l4) = 1
    and not exists (select 1 from public.crm_contacts where display_name = 'Vic Rbmapsecond') and (select asks->0->>'ask' = 'property' and asks->0->'options' ? p5::text from public.lockedon_records where kind = 'property' and lockedon_id = 'RBX1')) || '; ';
  out := out || 'and the first home''s lead keeps LockedOn''s stage while he is asked: ' || (public.agent_pipeline()->'leads'->(l4::text)->>'lo' = 'lead') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'inspection', 'id', 'RBXI', 'said_at', now(), 'on', '2026-12-01', 'property_id', 'RBX1', 'name', 'Una Rbmapfirst', 'email', 'rb-pm-una@example.com'));
  out := out || 'a visit under that id is not put on either home: ' || (j->>'is' = 'check' and not exists (select 1 from public.crm_property_links where role = 'open_home_attendee' and property_id = p5)) || '; ';
  select id into rid from public.lockedon_records where kind = 'property' and lockedon_id = 'RBX1';
  j := public.agent_lockedon_settle(rid, '{"property":"different"}');
  out := out || 'another home, said by Tim: its own lead and person, and the first is as it was: ' || (j->>'is' = 'new' and exists (select 1 from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.place = '9051 Rbmap Street, Rbvale' and c.display_name = 'Vic Rbmapsecond') and (select count(*) from public.lead_people where lead_id = l4) = 1
    and (select r.lead_id <> l4 and r.property_id <> p5 from public.lockedon_records r where r.id = rid)) || '; ';
  -- the same through the feed; and an address written another way that Tim says is the same home is not asked about again
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBX2', 'said_at', now() - interval '9 minutes', 'status', 'Rb prospect', 'address', '9052 Rbmap Street, Rbvale', 'name', 'Una Rbmapfirst', 'email', 'rb-pm-una@example.com'));
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBX2', 'said_at', now() - interval '8 minutes', 'status', 'Rb prospect', 'address', '9053 Rbmap Street, Rbvale', 'name', 'Wyn Rbmapthird', 'email', 'rb-pm-wyn@example.com'));
  out := out || 'the feed asks too: ' || (j->>'is' = 'check' and not exists (select 1 from public.crm_contacts where display_name = 'Wyn Rbmapthird') and (select count(*) from public.crm_property_links l join public.properties p on p.id = l.property_id where p.address = '9052 Rbmap Street, Rbvale') = 1) || '; ';
  select id, property_id into rid, p5 from public.lockedon_records where kind = 'property' and lockedon_id = 'RBX2';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('property', p5));
  out := out || 'the same home, said by Tim: the next question is the person: ' || (j->>'is' = 'check' and j->'asks'->0->>'ask' = 'other') || '; ';
  j := public.agent_lockedon_settle(rid, '{"other":"skip"}');
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBX2', 'said_at', now() - interval '7 minutes', 'status', 'Rb prospect', 'address', '9053 Rbmap Street, Rbvale', 'name', 'Wyn Rbmapthird', 'email', 'rb-pm-wyn@example.com', 'phone', '021 000 0090'));
  out := out || 'and is not asked again: ' || (j->>'is' = 'here') || '; ';
  j := public.lockedon_feed(sec, jsonb_build_object('type', 'property', 'id', 'RBX2', 'said_at', now() - interval '6 minutes', 'status', 'Rb prospect', 'name', 'Una Rbmapfirst', 'email', 'rb-pm-una@example.com', 'phone', '021 000 0091'));
  out := out || 'a message with no address is still that home''s: ' || (j->>'is' = 'here' and (select property_id from public.lockedon_records where id = rid) = p5) || '; ';

  -- ── do not contact ──
  out := out || 'anything written there is a mark but a plain no: ' || ((select bool_and(public.lockedon_marked(jsonb_build_object('d', v), 'd')) from unnest(array['Yes - do not contact', 'Do not call', 'Unsubscribed', 'opt-out', '12/03/2026', 'Y', '1', 'TRUE', '✓']) v)
    and not (select bool_or(public.lockedon_marked(jsonb_build_object('d', v), 'd')) from unnest(array['', ' ', '-', 'No', 'n', 'FALSE', '0', 'no.']) v) and public.lockedon_marked('{"d":true}', 'd') and not public.lockedon_marked('{"d":false}', 'd') and not public.lockedon_marked('{"d":null}', 'd') and not public.lockedon_marked('{}', 'd')) || '; ';
  -- people of his own, each to be marked another way; and a lead with someone on it
  for n in 1..7 loop
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Mark' || n || ' Rbmapmark' || n, 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-mark' || n || '@example.com', 'rb');
  end loop;
  l1 := (public.agent_lead_create('{"kind":"seller","address":"9060 Rbmap Street, Rbvale","name":"Own Rbmapown","email":"rb-pm-own@example.com"}')->>'id')::uuid;
  j := public.lockedon_feed(sec, '{"type":"property","id":"RBD1","status":"Rb prospect","address":"9060 Rbmap Street, Rbvale","name":"Mark1 Rbmapmark1","email":"rb-pm-mark1@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '5 minutes'));
  out := out || '(e) someone certain is marked at once, though the row waits: ' || (j->>'is' = 'check' and (select status from public.crm_contacts where display_name = 'Mark1 Rbmapmark1') = 'do_not_contact') || '; ';
  select id into rid from public.lockedon_records where kind = 'property' and lockedon_id = 'RBD1';
  j := public.agent_lockedon_settle(rid, '{"other":"skip"}');
  j := public.lockedon_feed(sec, '{"type":"property","id":"RBD1","status":"Rb prospect","address":"9060 Rbmap Street, Rbvale","name":"Mark2 Rbmapmark2","email":"rb-pm-mark2@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '4 minutes'));
  out := out || '(a) after Keep just yours, a later mark is still carried, and nobody joins the lead: ' || (j->>'is' = 'here' and (select status from public.crm_contacts where display_name = 'Mark2 Rbmapmark2') = 'do_not_contact' and (select count(*) from public.lead_people where lead_id = l1) = 1) || '; ';
  j := public.lockedon_feed(sec, '{"type":"inspection","id":"RBD2","on":"2026-12-01","address":"Somewhere Rbmap","name":"Mark3 Rbmapmark3","email":"rb-pm-mark3@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
  out := out || '(b) a visit whose home is not placed carries it: ' || (j->>'is' = 'check' and (select status from public.crm_contacts where display_name = 'Mark3 Rbmapmark3') = 'do_not_contact') || '; ';
  j := public.lockedon_feed(sec, '{"type":"inspection","id":"RBD3","on":"2026-12-01","address":"9010 Rbmap Street, Rbvale","name":"Mark4 Rbmapmark4","email":"rb-pm-mark4@example.com"}'::jsonb || jsonb_build_object('said_at', now()));
  j := public.lockedon_feed(sec, '{"type":"inspection","id":"RBD3","on":"2026-12-01","address":"9010 Rbmap Street, Rbvale","name":"Mark4 Rbmapmark4","email":"rb-pm-mark4@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
  out := out || '(c) the same visit sent again, marked now, carries it: ' || ((select status from public.crm_contacts where display_name = 'Mark4 Rbmapmark4') = 'do_not_contact') || '; ';
  req := jsonb_build_object('said_at', now() - interval '3 minutes', 'words', words, 'rows', '[{"n":1,"id":"RBD4","status":"Rb gone","address":"9061 Rbmap Street, Rbvale","name":"Other Rbmapnotfive","email":"rb-pm-mark5@example.com","dnc":"Unsubscribed"},
    {"n":2,"id":"RBD5","status":"Sold","address":"9062 Rbmap Street, Rbvale","name":"Mark6 Rbmapmark6","email":"rb-pm-mark6@example.com","dnc":"3/02/2026"},
    {"n":3,"id":"RBD6","status":"Sold","address":"9063 Rbmap Street, Rbvale","name":"Nobody Rbmaphere","email":"rb-pm-nobody@example.com","dnc":"Do not call","client_id":"RBDC6"},
    {"n":4,"id":"RBD7","status":"Sold","address":"9064 Rbmap Street, Rbvale","name":"Mark7 Rbmapmark7","email":"rb-pm-mark7@example.com","dnc":"No"}]'::jsonb);
  j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark'));
  out := out || 'the check list counts the marks, and what became of them: ' || (j->'marks' = '{"found":3,"carried":1,"waits":0,"asks":1,"kept":1,"none":0}'::jsonb and j->'counts'->>'out' = '4' and j2->'marks' = j->'marks') || '; ';
  out := out || 'a mark on a home left out is carried, and a plain No is none: ' || ((select status from public.crm_contacts where display_name = 'Mark6 Rbmapmark6') = 'do_not_contact' and (select status from public.crm_contacts where display_name = 'Mark7 Rbmapmark7') = 'active') || '; ';
  select id into rid from public.lockedon_records where state = 'check' and kind = 'client' and fields->>'email' = 'rb-pm-mark5@example.com';
  out := out || '(d) a marked person he must be asked about waits in To check, though the home is left out: ' || (rid is not null and (select reason like 'LockedOn says do not contact.%' and fields->>'dnc' = 'true' from public.lockedon_records where id = rid) and (select status from public.crm_contacts where display_name = 'Mark5 Rbmapmark5') = 'active') || '; ';
  j := public.agent_lockedon_check(req); out := out || 'the same file asks nothing twice: ' || (j->'marks'->>'found' = '3' and (select count(*) from public.lockedon_records where fields->>'email' = 'rb-pm-mark5@example.com') = 1) || '; ';
  j := public.agent_lockedon_settle(rid, jsonb_build_object('person', (select id from public.crm_contacts where display_name = 'Mark5 Rbmapmark5')));
  out := out || 'answered, it is carried, and no name or email is left: ' || ((select status from public.crm_contacts where display_name = 'Mark5 Rbmapmark5') = 'do_not_contact' and (select fields - 'gave' = '{"dnc":true}'::jsonb from public.lockedon_records where id = rid)) || '; ';
  -- (f) not in the portal: only the flag, against their LockedOn id, never lifted, and read the day they come in
  j := public.lockedon_feed(sec, '{"type":"client","id":"RBDC1","name":"Zed Rbmaplater","email":"rb-pm-zed@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '3 minutes'));
  j2 := public.lockedon_feed(sec, '{"type":"client","id":"RBDC1","name":"Zed Rbmaplater","email":"rb-pm-zed@example.com","dnc":false}'::jsonb || jsonb_build_object('said_at', now() - interval '2 minutes'));
  out := out || '(f) a client not in the portal leaves only the flag, and a later message does not lift it: ' || (j->>'is' = 'out' and (select state = 'out' and fields - 'gave' = '{"dnc":true}'::jsonb from public.lockedon_records where kind = 'client' and lockedon_id = 'RBDC1') and (select fields - 'gave' = '{"dnc":true}'::jsonb from public.lockedon_records where kind = 'client' and lockedon_id = 'RBDC6')) || '; ';
  j := public.lockedon_feed(sec, '{"type":"property","id":"RBD8","status":"Rb prospect","address":"9065 Rbmap Street, Rbvale","name":"Zed Rbmaplater","email":"rb-pm-zed@example.com","client_id":"RBDC1"}'::jsonb || jsonb_build_object('said_at', now()));
  out := out || 'made later from an unmarked row, they are do not contact: ' || (j->>'is' = 'new' and (select status || marketing_consent from public.crm_contacts where display_name = 'Zed Rbmaplater') = 'do_not_contactopted_out' and not exists (select 1 from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where c.display_name = 'Zed Rbmaplater' and m.opted_out_at is null)) || '; ';
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Nobody Rbmaphere', 'rb', 'unknown', 'contact') returning id into c1;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-nobody@example.com', 'rb');
  j := public.lockedon_feed(sec, '{"type":"client","id":"RBDC6","name":"Nobody Rbmaphere","email":"rb-pm-nobody@example.com","phone":"021 000 0092"}'::jsonb || jsonb_build_object('said_at', now()));
  out := out || 'put in by hand and then matched, they are too, with the number it filled opted out: ' || (j->>'is' = 'here' and (select status from public.crm_contacts where id = c1) = 'do_not_contact' and (select count(*) = 2 and bool_and(opted_out_at is not null) from public.crm_contact_methods where contact_id = c1)) || '; ';

  -- ── Someone new, with an email someone else has ──
  j := public.lockedon_feed(sec, '{"type":"property","id":"RBN1","status":"Rb prospect","address":"9066 Rbmap Street, Rbvale","name":"Fresh Rbmapfresh","email":"rb-pm-mark7@example.com","phone":"021 000 0093"}'::jsonb || jsonb_build_object('said_at', now()));
  select id into rid from public.lockedon_records where kind = 'property' and lockedon_id = 'RBN1';
  j := public.agent_lockedon_settle(rid, '{"person":"new"}');
  out := out || 'someone new never takes another''s email, and it says whose: ' || (j->>'is' = 'new' and j->>'why' = 'The email is Mark7 Rbmapmark7''s here, so it was left off' and (select count(*) from public.crm_contact_methods where value_norm = 'rb-pm-mark7@example.com') = 1
    and (select count(*) from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where c.display_name = 'Fresh Rbmapfresh') = 1) || '; ';

  -- ── two imports, each undone by itself ──
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Twice Rbmaptwice', 'rb', 'unknown', 'contact') returning id into c2;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c2, 'email', 'rb-pm-twice@example.com', 'rb');
  req := jsonb_build_object('said_at', now() - interval '2 minutes', 'words', words, 'rows', '[{"n":1,"id":"RBU1","status":"Rb prospect","address":"9070 Rbmap Street, Rbvale","name":"Twice Rbmaptwice","email":"rb-pm-twice@example.com","phone":"021 000 0094"}]'::jsonb);
  j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark')); run_ := (j2->>'run')::uuid;
  j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark'));
  out := out || 'the same file again leaves nothing to undo: ' || (not exists (select 1 from public.lockedon_runs where id = (j2->>'run')::uuid)) || '; ';
  select id into rid from public.crm_contact_methods where contact_id = c2 and value_norm = '0210000094';
  foreach t in array array['{"edit":{"id":"%s","value":"021 000 0095"}}', '{"edit":{"id":"%s","value":"021 000 0094","label":"Work"}}', '{"opt_out":{"id":"%s","on":true}}', '{"id":"%s","given_now":true}'] loop
    begin
      perform public.agent_contact_method(c2, format(t, rid)::jsonb);
      begin perform public.agent_lockedon_undo(run_); out := out || 'AN IMPORT WAS UNDONE OVER HIS OWN CHANGE; '; exception when others then
        out := out || 'a number he has changed since holds the import: ' || (sqlerrm = 'What this import filled on Twice Rbmaptwice has been changed since, so this import stays' and exists (select 1 from public.crm_contact_methods where id = rid)) || '; '; end;
      raise exception using errcode = 'LO002', message = 'put back';
    exception when sqlstate 'LO002' then null; end;
  end loop;
  insert into public.crm_contact_methods (contact_id, kind, value, source) values (c2, 'mobile', '021 000 0096', 'rb') returning id into rid2;
  begin perform public.contact_method_main(c2, rid2); perform public.agent_lockedon_undo(run_); out := out || 'AN IMPORT WAS UNDONE THOUGH HE HAD MADE ANOTHER NUMBER THE MAIN ONE; '; exception when others then out := out || 'one that is no longer the main one holds it too: ' || (sqlerrm like 'What this import filled%') || '; '; end;
  delete from public.crm_contact_methods where id = rid2;
  j := public.agent_lockedon_undo(run_);
  out := out || 'as the import left it, it comes off: ' || (j->>'leads' = '1' and (select count(*) from public.crm_contact_methods where contact_id = c2) = 1) || '; ';
  begin perform public.agent_lockedon_undo(run_); out := out || 'UNDONE TWICE; '; exception when others then null; end;

  -- ── the second review: a mark outlives every Undo, held by whatever it came with ──
  -- (rows brought in as the page does it: the check list, then its mark. In pg_temp, so it goes with everything else)
  execute $f$create function pg_temp.rb_in(p_rows jsonb, p_words jsonb default '{"rb prospect":"lead","rb gone":"out"}') returns jsonb language plpgsql as $g$
    declare q jsonb := jsonb_build_object('said_at', now(), 'words', p_words, 'rows', p_rows); j jsonb;
    begin j := public.agent_lockedon_check(q); return public.agent_lockedon_import(q || jsonb_build_object('mark', j->>'mark')); end $g$$f$;
  -- who a row makes now: their name and whether they are marked
  execute $f$create function pg_temp.rb_who(p_row jsonb) returns text language plpgsql as $g$
    declare s text;
    begin perform pg_temp.rb_in(jsonb_build_array(p_row || '{"n":1,"status":"Rb prospect"}'::jsonb)); select c.status || ' ' || c.marketing_consent into s from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.place = p_row->>'address'; return coalesce(s, 'nobody'); end $g$$f$;
  begin   -- a marked row still waiting when its import is undone, with an email and a number and no LockedOn number
    j := pg_temp.rb_in('[{"n":1,"id":"RBS1","status":"Rb not a word yet","address":"9101 Rbmap Street, Rbvale","name":"Ada Rbsone","email":"rb-pm-ada@example.com","phone":"021 000 0101","dnc":"Yes"},{"n":2,"id":"RBS1b","status":"Rb gone","address":"9102 Rbmap Street, Rbvale","name":"Abe Rbsone","phone":"021 000 0102","dnc":"Yes"}]'::jsonb);
    out := out || 'a marked row waits, and a marked person left out is held: ' || (j->'marks' = '{"found":2,"carried":0,"waits":1,"asks":0,"kept":1,"none":0}'::jsonb) || '; ';
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. a marked row still waiting is taken out, and the mark is held by its email: ' || (not exists (select 1 from public.lockedon_records where lockedon_id = 'RBS1') and pg_temp.rb_who('{"id":"RBS1c","address":"9103 Rbmap Street, Rbvale","name":"Ada Rbsone","email":"RB-PM-Ada@example.com"}') = 'do_not_contact opted_out') || '; ';
    out := out || '1. and one with a number alone, by the number: ' || (pg_temp.rb_who('{"id":"RBS1d","address":"9104 Rbmap Street, Rbvale","name":"Abe Rbsone","phone":"+64 21 000 0102"}') = 'do_not_contact opted_out') || '; ';
  exception when others then out := out || 'A MARKED ROW TAKEN OUT WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- one from the feed, waiting, that an import then touches
    perform public.lockedon_feed(sec, '{"type":"property","id":"RBS2","status":"Rb not a word yet","address":"9105 Rbmap Street, Rbvale","name":"Bea Rbstwo","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '1 hour'));
    j := pg_temp.rb_in('[{"n":1,"id":"RBS2","status":"Rb another word","address":"9105 Rbmap Street, Rbvale","name":"Bea Rbstwo","email":"rb-pm-bea@example.com","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. a row that was waiting still waits after the Undo, with its question, name and mark: ' || (select state = 'check' and fields->>'dnc' = 'true' and fields->>'name' = 'Bea Rbstwo' and jsonb_array_length(asks) > 0 from public.lockedon_records where lockedon_id = 'RBS2') || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBS2","status":"Rb prospect","address":"9105 Rbmap Street, Rbvale","name":"Bea Rbstwo","email":"rb-pm-bea@example.com","dnc":"Yes"}]'::jsonb);
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'AN IMPORT THAT ANSWERED A QUESTION WAS UNDONE; ';
    exception when others then out := out || '1. an import that answered it is not undone, and says why: ' || (sqlerrm = 'This import answered a question that was waiting for you at 9105 Rbmap Street, Rbvale, so it stays') || '; '; end;
  exception when others then out := out || 'A WAITING ROW WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- one import makes them, the next gives them their LockedOn number and the mark
    j := pg_temp.rb_in('[{"n":1,"id":"RBS3","status":"Rb prospect","address":"9106 Rbmap Street, Rbvale","name":"Cal Rbsthree","email":"rb-pm-cal@example.com"}]'::jsonb);
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBS3b","status":"Rb prospect","address":"9107 Rbmap Street, Rbvale","name":"Cal Rbsthree","email":"rb-pm-cal@example.com","phone":"021 000 0103","client_id":"RBSC3","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_undo((j2->>'run')::uuid); perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. both undone, nobody is left, and the mark is held by the LockedOn number: ' || (not exists (select 1 from public.crm_contacts where display_name = 'Cal Rbsthree') and pg_temp.rb_who('{"id":"RBS3c","address":"9108 Rbmap Street, Rbvale","name":"Cal","client_id":"RBSC3"}') = 'do_not_contact opted_out') || '; ';
    out := out || '1. by the email: ' || (pg_temp.rb_who('{"id":"RBS3d","address":"9109 Rbmap Street, Rbvale","name":"Cal Rbsthree","email":"rb-pm-cal@example.com"}') = 'do_not_contact opted_out')
      || '; 1. and by the number the second one filled: ' || (public.lockedon_flag('{"name":"Callum Rbsthree","phone":"021 000 0103"}') = 'yes' and public.lockedon_flag('{"name":"Cass Rbsthree","phone":"021 000 0103"}') = 'ask') || '; ';
  exception when others then out := out || 'TWO UNDONE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- a name and nothing else
    j := pg_temp.rb_in('[{"n":1,"id":"RBS4","status":"Rb prospect","address":"9111 Rbmap Street, Rbvale","name":"Dot Rbsfour","dnc":"Yes"}]'::jsonb);
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'A MARK WITH ONLY A NAME WAS LOST; ';
    exception when others then out := out || '1. a mark that came with a name alone holds the import, and it says so: ' || (sqlerrm = 'Dot Rbsfour is marked do not contact, with only their name to go by. Taking this import out would lose the mark, so it stays' and exists (select 1 from public.leads where place = '9111 Rbmap Street, Rbvale')) || '; '; end;
  exception when others then out := out || 'A NAME ALONE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- the runs themselves
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', '', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-dee@example.com', 'rb');
    update public.crm_contacts set lockedon_client_id = 'RBSC5' where id = c1;
    j := pg_temp.rb_in('[{"n":1,"id":"RBS5","status":"Rb prospect","address":"9112 Rbmap Street, Rbvale","name":"Dee Rbsfive","email":"rb-pm-dee@example.com","phone":"021 000 0105","client_id":"RBSC5"},{"n":2,"id":"RBS5b","status":"Rb prospect","address":"9113 Rbmap Street, Rbvale","name":"Eli Rbsfive","email":"rb-pm-dee@example.com"}]'::jsonb);
    out := out || 'their name and number are filled: ' || ((select display_name from public.crm_contacts where id = c1) = 'Dee Rbsfive') || '; ';
    out := out || '1. no import holds a name, an email, a number or an address: ' || (not exists (select 1 from public.lockedon_runs r where r.made::text ~* 'rbs[a-z]|rbmap|rb-pm|@|000 ?01|00001')) || '; ';
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || 'and they come off again: ' || ((select display_name = '' from public.crm_contacts where id = c1) and (select count(*) from public.crm_contact_methods where contact_id = c1) = 1) || '; ';
  exception when others then out := out || 'WHAT A RUN HOLDS WENT WRONG (' || sqlerrm || '); '; end;

  -- ── undone out of order ──
  begin
    req := '[{"n":1,"id":"RBS6","status":"Rb prospect","address":"9114 Rbmap Street, Rbvale","name":"Fay Rbssix","email":"rb-pm-fay@example.com"}]'::jsonb;
    j := pg_temp.rb_in(req); j2 := pg_temp.rb_in(jsonb_set(req, '{0,phone}', '"021 000 0106"'));
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'THE OLDER ONE WAS UNDONE FIRST; ';
    exception when others then out := out || '3. the older import is refused while a later one names the same row: ' || (sqlerrm = 'A later import has 9114 Rbmap Street, Rbvale in it too. Undo that one first') || '; '; end;
    j3 := public.agent_lockedon_check(jsonb_build_object('said_at', now(), 'words', '{"rb prospect":"lead"}'::jsonb, 'rows', jsonb_set(req, '{0,phone}', '"021 000 0106"')));
    out := out || '3. and the file is never answered "Nothing new" for a home that is not there: ' || (exists (select 1 from public.leads where place = '9114 Rbmap Street, Rbvale') or j3->'rows'->0->>'is' = 'new') || '; ';
    perform public.agent_lockedon_undo((j2->>'run')::uuid); perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '3. newest first, both come out, and LockedOn''s row with them: ' || (not exists (select 1 from public.leads where place = '9114 Rbmap Street, Rbvale') and not exists (select 1 from public.lockedon_records where lockedon_id = 'RBS6')) || '; ';
    j := pg_temp.rb_in(req);
    out := out || '3. and the file brings it in again: ' || (j->'counts'->>'new' = '1') || '; ';
    -- the same home under another of LockedOn's numbers, in a later import
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBS6b","status":"Rb prospect","address":"9114 Rbmap Street, Rbvale","name":"Fay Rbssix","email":"rb-pm-fay@example.com"}]'::jsonb);
    begin perform public.agent_lockedon_undo((j->>'run')::uuid); out := out || 'UNDONE UNDER A LATER IMPORT; '; exception when others then out := out || '3. the same home under another number holds it too: ' || (sqlerrm like 'A later import has%Undo that one first') || '; '; end;
    -- a row left pointing at nothing, however it came about
    update public.lockedon_records set property_id = null, lead_id = null where lockedon_id = 'RBS6b';
    j3 := public.agent_lockedon_check('{"words":{"rb prospect":"lead"},"rows":[{"n":1,"id":"RBS6b","status":"Rb prospect","address":"9114 Rbmap Street, Rbvale","name":"Fay Rbssix","email":"rb-pm-fay@example.com"}]}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '3. one whose home and lead are gone is read afresh, not "Nothing new": ' || (j3->'rows'->0->>'is' = 'here' and not coalesce((j3->'rows'->0->>'same')::boolean, false)) || '; ';
  exception when others then out := out || 'OUT OF ORDER WENT WRONG (' || sqlerrm || '); '; end;

  -- ── a marked couple, and someone he archived ──
  begin
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Gil Rbsseven', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Hui Rbsseven', 'rb', 'unknown', 'contact') returning id into c2;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Ira Rbsother', 'rb', 'unknown', 'contact') returning id into c3;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-gil@example.com', 'rb'), (c3, 'mobile', '021 000 0107', 'rb');
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC7","name":"Gil and Hui Rbsseven","email":"rb-pm-gil@example.com","phone":"021 000 0107","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q join public.lockedon_records r on r.id::text = q->>'id' where r.lockedon_id = 'RBSC7';
    out := out || '5. a marked couple is asked about with both of them to pick, and whoever has the number: ' || (coalesce(jsonb_array_length(j2->'asks'->0->'options'), 0) = 3 and (select array_agg((o->>'id')::uuid order by o->>'label') = array[c1, c2] from jsonb_array_elements(j2->'asks'->0->'options') o where (o->>'likely')::boolean)) || '; ';
    j := public.agent_lockedon_settle((j2->>'id')::uuid, jsonb_build_object('mark', jsonb_build_array(c1, c2)));
    out := out || '5. both are marked in one go, and nobody else: ' || ((select count(*) from public.crm_contacts where id in (c1, c2) and status = 'do_not_contact' and marketing_consent = 'opted_out') = 2 and (select status from public.crm_contacts where id = c3) = 'active' and (select fields - 'gave' = '{"dnc":true}'::jsonb and state = 'matched' from public.lockedon_records where lockedon_id = 'RBSC7')) || '; ';
  exception when others then out := out || 'A MARKED COUPLE WENT WRONG (' || sqlerrm || '); '; end;
  begin
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Jan Rbseight', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-jan@example.com', 'rb');
    update public.crm_contacts set archived_at = now(), status = 'archived', archived_by = 'rb' where id = c1;
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC8b","name":"Jan Rbseight","email":"rb-pm-jan@example.com"}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || 'someone he archived is not asked about without a mark: ' || (j->>'is' = 'out') || '; ';
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC8","name":"Jan Rbseight","email":"rb-pm-jan@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q join public.lockedon_records r on r.id::text = q->>'id' where r.lockedon_id = 'RBSC8';
    out := out || '5. marked, they are offered, said to be archived: ' || coalesce(j2->'asks'->0->'options' = jsonb_build_array(jsonb_build_object('id', c1, 'label', 'Jan Rbseight (archived)', 'likely', true, 'dnc', true, 'on', false)), false) || '; ';
    j := public.agent_lockedon_settle((j2->>'id')::uuid, jsonb_build_object('mark', jsonb_build_array(c1)));
    out := out || '5. and stay archived, and marked: ' || ((select status || marketing_consent from public.crm_contacts where id = c1 and archived_at is not null) = 'do_not_contactopted_out') || '; ';
    perform public.agent_person_restore(c1);
    out := out || '5. brought back, they are still marked: ' || ((select status from public.crm_contacts where id = c1 and archived_at is null) = 'do_not_contact') || '; ';
    -- the same on a home's row: the mark goes on both, one is the lead's person, and nothing is asked again
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Kay Rbsnine', 'rb', 'unknown', 'contact') returning id into c2;
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Len Rbsnine', 'rb', 'unknown', 'contact') returning id into c3;
    j := pg_temp.rb_in('[{"n":1,"id":"RBS9","status":"Rb prospect","address":"9115 Rbmap Street, Rbvale","name":"Kay & Len Rbsnine","email":"rb-pm-kay@example.com","dnc":"Yes"}]'::jsonb);
    select id into rid from public.lockedon_records where lockedon_id = 'RBS9';
    j := public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c2, c3)));
    out := out || '5. on a home''s row the lead is made with one of them, and both are marked: ' || (j->>'is' = 'new' and (select contact_id in (c2, c3) from public.leads where place = '9115 Rbmap Street, Rbvale') and (select count(*) from public.crm_contacts where id in (c2, c3) and status = 'do_not_contact') = 2) || '; ';
    begin perform public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c2))); out := out || 'MARKED FROM A SETTLED ROW; '; exception when others then null; end;
  exception when others then out := out || 'SOMEONE ARCHIVED WENT WRONG (' || sqlerrm || '); '; end;

  -- ── an older message, marked, about someone matched since ──
  begin
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Mia Rbsten', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-mia@example.com', 'rb');
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC10","name":"M Rbsmarried","email":"rb-pm-mia@example.com"}'::jsonb || jsonb_build_object('said_at', now() - interval '1 minute'));
    select id into rid from public.lockedon_records where lockedon_id = 'RBSC10';
    perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c1));
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC10","name":"M Rbsmarried","email":"rb-pm-mia@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now() - interval '1 day'));
    out := out || '6. an older marked message is carried to the one matched since: ' || (j->>'old' = 'true' and (select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
    -- 10: lifted by Tim, it comes back when LockedOn says it again, and the notes say so
    perform public.agent_lockedon_lift(c1);
    j := public.lockedon_feed(sec, '{"type":"client","id":"RBSC10","name":"M Rbsmarried","email":"rb-pm-mia@example.com","phone":"021 000 0110","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '10. one he lifted himself is put back when LockedOn says it again: ' || ((select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
  exception when others then out := out || 'AN OLDER MESSAGE WENT WRONG (' || sqlerrm || '); '; end;

  -- ── what is kept of people who are not here ──
  begin
    j := pg_temp.rb_in('[{"n":1,"status":"Rb gone","address":"9116 Rbmap Street, Rbvale","name":"Ned Rbsnothere","email":"rb-pm-ned@example.com","phone":"021 000 0111"},{"n":2,"status":"Rb gone","address":"","name":"Oli Rbsnothere","email":"rb-pm-oli@example.com"}]'::jsonb);
    j2 := public.lockedon_feed(sec, '{"type":"client","id":"RBSC11","name":"Pat Rbsnothere","email":"rb-pm-pat@example.com"}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '7. no address is in any row''s number: ' || (not exists (select 1 from public.lockedon_records where lockedon_id ~* 'rbmap|rbvale|street')) || '; ';
    out := out || '7. someone not here leaves no digest, and a left-out home none of them: ' || ((select digest = '' from public.lockedon_records where lockedon_id = 'RBSC11') and (select r.digest !~ ':' and r.fields = '{}'::jsonb from public.lockedon_records r where r.lockedon_id like 'key:%' and r.state = 'out' order by r.created_at desc, r.updated_at desc limit 1)
      and (select count(*) from public.lockedon_records where lockedon_id like 'key:%') = 1) || '; ';
    j := pg_temp.rb_in('[{"n":1,"status":"Rb gone","address":"9116 Rbmap St, Rbvale","name":"Ned Rbsnothere","email":"rb-pm-ned@example.com","phone":"021 000 0111"}]'::jsonb);
    out := out || '7. and the same home is still known again: ' || ((select count(*) from public.lockedon_records where lockedon_id like 'key:%') = 1) || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBS12","status":"Rb gone","address":"9116 Rbmap Street, Rbvale"}]'::jsonb);
    out := out || '7. a row LockedOn''s number was given to later is still found by it: ' || (j->'counts'->>'out' = '1' and exists (select 1 from public.lockedon_records where lockedon_id = 'RBS12') and not exists (select 1 from public.lockedon_records where lockedon_id like 'key:%')) || '; ';
    out := out || '9. every import that can be undone is listed, however many: ' || (jsonb_array_length(public.agent_lockedon()->'runs') = (select count(*) from public.lockedon_runs where undone_at is null) and (select count(*) from public.lockedon_runs where undone_at is null) > 6) || '; ';
  exception when others then out := out || 'PEOPLE NOT HERE WENT WRONG (' || sqlerrm || '); '; end;

  -- ── the third review: no waiting mark is lost, and the same person elsewhere is not an ordinary lead ──
  begin   -- 1. two imports: someone at a home, then a marked person at it, and the second undone
    j := pg_temp.rb_in('[{"n":1,"id":"RBT1","status":"Rb prospect","address":"9301 Rbmap Street, Rbvale","name":"Ann Rbtone","email":"rb-pm-ann@example.com"}]'::jsonb);
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBT1","status":"Rb prospect","address":"9301 Rbmap Street, Rbvale","name":"Bob Rbttwo","email":"rb-pm-bob@example.com","phone":"021 000 0301","client_id":"RBTC1","dnc":"Yes"}]'::jsonb);
    out := out || '1. a marked person waits in the row of someone else''s home: ' || (j2->'marks'->>'waits' = '1') || '; ';
    perform public.agent_lockedon_undo((j2->>'run')::uuid);
    out := out || '1. undone, the row is as it was, and the mark is held by the LockedOn number: ' || ((select state = 'added' and fields = '{}'::jsonb from public.lockedon_records where lockedon_id = 'RBT1') and pg_temp.rb_who('{"id":"RBT1b","address":"9302 Rbmap Street, Rbvale","name":"Bob","client_id":"RBTC1"}') = 'do_not_contact opted_out') || '; ';
    out := out || '1. and by the email and the number: ' || (pg_temp.rb_who('{"id":"RBT1c","address":"9303 Rbmap Street, Rbvale","name":"Bobby Rbttwo","email":"rb-pm-bob@example.com"}') = 'do_not_contact opted_out' and public.lockedon_flag('{"name":"Bob Rbttwo","phone":"021 000 0301"}') = 'yes' and public.lockedon_flag('{"name":"Bert Rbttwo","phone":"021 000 0301"}') = 'ask') || '; ';
    -- one file, two rows for one home, the second marked
    j := pg_temp.rb_in('[{"n":1,"id":"RBT2","status":"Rb prospect","address":"9305 Rbmap Street, Rbvale","name":"Cat Rbtthree","email":"rb-pm-cat@example.com"},{"n":2,"id":"RBT2","status":"Rb prospect","address":"9305 Rbmap Street, Rbvale","name":"Dan Rbtfour","email":"rb-pm-dan@example.com","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    out := out || '1. two rows for one home in one file, the second marked: undone, all gone but the mark: ' || (not exists (select 1 from public.lockedon_records where lockedon_id = 'RBT2') and not exists (select 1 from public.leads where place = '9305 Rbmap Street, Rbvale') and pg_temp.rb_who('{"id":"RBT2b","address":"9306 Rbmap Street, Rbvale","name":"Dan Rbtfour","email":"rb-pm-dan@example.com"}') = 'do_not_contact opted_out') || '; ';
  exception when others then out := out || 'UNDO WITH A MARK WAITING WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 2. while a marked row waits, the same person on another row
    j := pg_temp.rb_in('[{"n":1,"id":"RBT3","status":"Rb prospect","address":"9307 Rbmap Street","name":"Eve Rbtfive","email":"rb-pm-eve@example.com","phone":"021 000 0302","client_id":"RBTC3","dnc":"Yes"}]'::jsonb);
    out := out || '2. a marked row waits for its address: ' || (j->'marks'->>'waits' = '1') || '; ';
    out := out || '2. the same person elsewhere is marked, by the LockedOn number, the email and the number: ' || (pg_temp.rb_who('{"id":"RBT3b","address":"9308 Rbmap Street, Rbvale","name":"Eve","client_id":"RBTC3"}') = 'do_not_contact opted_out' and pg_temp.rb_who('{"id":"RBT3c","address":"9309 Rbmap Street, Rbvale","name":"Eve Rbtfive","email":"rb-pm-eve@example.com"}') = 'do_not_contact opted_out'
      and public.lockedon_flag('{"name":"Eve Rbtfive","phone":"021 000 0302"}') = 'yes' and public.lockedon_flag('{"name":"Evie Rbtodd","phone":"021 000 0302"}') = 'ask') || '; ';
    -- someone here who has the email, under another name, is who he is being asked about: only he can say
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Fred Rbtsix', 'rb', 'unknown', 'contact') returning id into c1;
    insert into public.crm_contact_methods (contact_id, kind, value, source) values (c1, 'email', 'rb-pm-shared@example.com', 'rb');
    j := pg_temp.rb_in('[{"n":1,"id":"RBT4","status":"Rb prospect","address":"9311 Rbmap Street, Rbvale","name":"Gwen Rbtseven","email":"rb-pm-shared@example.com","dnc":"Yes"},{"n":2,"id":"RBT4b","status":"Rb prospect","address":"9312 Rbmap Street, Rbvale","name":"Fred Rbtsix","email":"rb-pm-shared@example.com"}]'::jsonb);
    out := out || '2. but nobody here is marked while he is still being asked whether it is them: ' || ((select status from public.crm_contacts where id = c1) = 'active' and (select state from public.lockedon_records where lockedon_id = 'RBT4') = 'check') || '; ';
    -- 8. he leaves her out; she comes again with less than before
    select id into rid from public.lockedon_records where lockedon_id = 'RBT4'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    select id into rid from public.lockedon_records where state = 'check' and fields->>'name' = 'Gwen Rbtseven'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    out := out || '8. a mark he left out keeps no name or email: ' || (not exists (select 1 from public.lockedon_records where fields::text ~* 'gwen|rb-pm-shared')) || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBT5","status":"Rb prospect","address":"9313 Rbmap Street, Rbvale","name":"Gwen Rbtseven","email":"rb-pm-shared@example.com","phone":"021 000 0303"}]'::jsonb);
    select id into rid from public.lockedon_records where lockedon_id = 'RBT5'; j := public.agent_lockedon_settle(rid, '{"person":"new"}');
    out := out || '8. and is still read: sent again with no mark, she is marked: ' || (j->>'is' = 'new' and (select c.status from public.leads l join public.crm_contacts c on c.id = l.contact_id where l.place = '9313 Rbmap Street, Rbvale') = 'do_not_contact' and (select status from public.crm_contacts where id = c1) = 'active') || '; ';
  exception when others then out := out || 'A WAITING MARK ELSEWHERE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. a waiting mark with nothing but a name
    j := pg_temp.rb_in('[{"n":1,"id":"RBT6","status":"Rb odd word","address":"9314 Rbmap Street, Rbvale","name":"Hal Rbteight","dnc":"Yes"},{"n":2,"id":"RBT7","status":"Rb odd word","address":"9315 Rbmap Street, Rbvale","name":"Ivy Rbtnine","dnc":"Yes"},{"n":3,"id":"RBT8","status":"Rb odd word","address":"9316 Rbmap Street, Rbvale","name":"Jim Rbtten","dnc":"Yes"},{"n":4,"id":"RBT9","status":"Rb odd word","address":"9317 Rbmap Street, Rbvale","name":"Kim Rbteleven","dnc":"Yes"},{"n":5,"id":"RBT10","status":"Rb odd word","address":"9318 Rbmap Street, Rbvale","name":"Lyn Rbttwelve","dnc":"Yes"}]'::jsonb);
    out := out || '3. he is told before he taps that such a mark goes with his answer: ' || ((select count(*) from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'name' ~ 'Rbt(eight|nine|ten|eleven|twelve)$' and (q->>'alone')::boolean) = 5) || '; ';
    perform public.lockedon_feed(sec, '{"type":"property","id":"RBT6","status":"Rb odd word","address":"9314 Rbmap Street, Rbvale","name":"Moe Rbtother"}'::jsonb || jsonb_build_object('said_at', now()));
    perform public.lockedon_feed(sec, '{"type":"property","id":"RBT7","deleted":true}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '3. LockedOn names someone else there, or deletes it: the mark is its own question: ' || ((select count(*) from public.lockedon_records where kind = 'client' and state = 'check' and fields in ('{"dnc": true, "name": "Hal Rbteight"}'::jsonb, '{"dnc": true, "name": "Ivy Rbtnine"}'::jsonb)) = 2 and not coalesce((select fields->>'dnc' = 'true' from public.lockedon_records where lockedon_id = 'RBT6'), false)) || '; ';
    select id into rid from public.lockedon_records where lockedon_id = 'RBT8'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    out := out || '3. his own answer without having been told: kept as its own question too: ' || (exists (select 1 from public.lockedon_records where kind = 'client' and state = 'check' and fields->>'name' = 'Jim Rbtten')) || '; ';
    select id into rid from public.lockedon_records where lockedon_id = 'RBT9'; perform public.agent_lockedon_settle(rid, '{"out":true,"gone":true}');
    select id into rid from public.lockedon_records where lockedon_id = 'RBT10'; perform public.agent_lockedon_settle(rid, '{"stage":"lead","person":"none","gone":true}');
    out := out || '3. told, it goes with his answer, and no name is kept: ' || (not exists (select 1 from public.lockedon_records where fields::text ~ 'Kim Rbteleven|Lyn Rbttwelve')) || '; ';
    insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship) values ('person', 'Hal Rbteight', 'rb', 'unknown', 'contact') returning id into c1;
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'client' and q->'fields'->>'name' = 'Hal Rbteight';
    out := out || '3. someone of that name put in since is there to pick: ' || coalesce(j2->'asks'->0->'options'->0->>'id' = c1::text, false) || '; ';
    perform public.agent_lockedon_settle((j2->>'id')::uuid, jsonb_build_object('mark', jsonb_build_array(c1)));
    out := out || '3. and takes the mark: ' || ((select status from public.crm_contacts where id = c1) = 'do_not_contact') || '; ';
  exception when others then out := out || 'A WAITING NAME ALONE WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 4. "Same person" with LockedOn's mark on the newer record
    j := public.agent_lead_create('{"kind":"seller","address":"9320 Rbmap Street, Rbvale","name":"Ned Rbtjoin","phone":"021 000 0304"}'::jsonb); c1 := (select contact_id from public.leads where id = (j->>'id')::uuid);
    j := public.agent_lead_create('{"kind":"seller","address":"9321 Rbmap Street, Rbvale","name":"Ned Rbtjoin","email":"rb-pm-ned2@example.com"}'::jsonb); c2 := (select contact_id from public.leads where id = (j->>'id')::uuid);
    perform public.lockedon_feed(sec, '{"type":"client","id":"RBTC20","name":"Ned Rbtjoin","email":"rb-pm-ned2@example.com","dnc":true}'::jsonb || jsonb_build_object('said_at', now()));
    out := out || '4. the newer record is marked and has the LockedOn number: ' || ((select status = 'do_not_contact' and lockedon_client_id = 'RBTC20' from public.crm_contacts where id = c2) and (select status from public.crm_contacts where id = c1) = 'active') || '; ';
    select id into rid from public.person_links where doubt is not null and contact_id = c2 and doubt_contact_id = c1; perform public.agent_person_link_resolve(rid, true);
    out := out || '4. joined, the one kept is do not contact, on every way to reach them: ' || ((select status = 'do_not_contact' and marketing_consent = 'opted_out' from public.crm_contacts where id = c1) and (select count(*) = 2 and bool_and(opted_out_at is not null) from public.crm_contact_methods where contact_id = c1)) || '; ';
    out := out || '4. LockedOn''s row and number are theirs: ' || ((select contact_id = c1 and state = 'matched' and fields->>'dnc' = 'true' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBTC20') and (select lockedon_client_id = 'RBTC20' from public.crm_contacts where id = c1) and (select lockedon_client_id is null and archived_at is not null from public.crm_contacts where id = c2) and not exists (select 1 from public.lockedon_records where contact_id = c2)) || '; ';
  exception when others then out := out || 'SAME PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 7. an email that is one person's and a number that is another's
    n := 0; for i in 1 .. 8 loop
      j := pg_temp.rb_in(jsonb_build_array(jsonb_build_object('n', 1, 'id', 'RBT30' || i, 'status', 'Rb prospect', 'address', '933' || i || ' Rbmap Street, Rbvale', 'name', 'Oda Rbtmail' || i, 'email', 'rb-pm-oda' || i || '@example.com'), jsonb_build_object('n', 2, 'id', 'RBT31' || i, 'status', 'Rb prospect', 'address', '934' || i || ' Rbmap Street, Rbvale', 'name', 'Pam Rbtcall' || i, 'phone', '021 000 031' || i),
        jsonb_build_object('n', 3, 'id', 'RBT32' || i, 'status', 'Rb prospect', 'address', '935' || i || ' Rbmap Street, Rbvale', 'name', 'Quin Rbtboth' || i, 'email', 'rb-pm-oda' || i || '@example.com', 'phone', '021 000 031' || i)));
      if j->'rows'->2->>'why' = 'Same email as Oda Rbtmail' || i || ', and the names do not match' then n := n + 1; end if;
    end loop;
    out := out || '7. the email''s holder is always named, and what the check list said always holds: ' || (n = 8) || '; ';
  exception when others then out := out || 'THE ORDER OF TWO HOLDERS WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 9. a home it was like, gone with an Undo
    j := pg_temp.rb_in('[{"n":1,"id":"RBT40","status":"Rb prospect","address":"9360 Rbmap Street, Rbvale"}]'::jsonb);
    perform public.lockedon_feed(sec, '{"type":"property","id":"RBT41","status":"Rb prospect","address":"9360 Rbmap Street, Rbtelsewhere"}'::jsonb || jsonb_build_object('said_at', now()));
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'address' = '9360 Rbmap Street, Rbtelsewhere';
    out := out || '9. a home close to another is asked about: ' || coalesce(jsonb_array_length(jsonb_path_query_first(j2, '$.asks[*] ? (@.ask == "property")')->'options') = 1, false) || '; ';
    perform public.agent_lockedon_undo((j->>'run')::uuid);
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'address' = '9360 Rbmap Street, Rbtelsewhere';
    out := out || '9. that one gone, the question says so: ' || coalesce(jsonb_array_length(jsonb_path_query_first(j2, '$.asks[*] ? (@.ask == "property")')->'options') = 0 and j2->>'reason' = 'The home this was like is not here any more', false) || '; ';
    j := public.agent_lockedon_settle((j2->>'id')::uuid, '{"property":"different","stage":"lead"}');
    out := out || '9. and it can come in as its own: ' || (j->>'is' = 'new') || '; ';
  exception when others then out := out || 'A HOME GONE WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- a home's row with no LockedOn number is given one, the same home comes again with none, and the one that gave it is undone
    j := pg_temp.rb_in('[{"n":1,"status":"Rb prospect","address":"9370 Rbmap Street, Rbvale"}]'::jsonb);
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBT50","status":"Rb odd word","address":"9370 Rbmap Street, Rbvale"}]'::jsonb);
    j := pg_temp.rb_in('[{"n":1,"status":"Rb another odd word","address":"9370 Rbmap Street, Rbvale"}]'::jsonb);
    n := (select count(*) from public.lockedon_records r join public.properties p on p.id = r.property_id where p.address = '9370 Rbmap Street, Rbvale');
    perform public.agent_lockedon_undo((j2->>'run')::uuid);
    out := out || 'an import that gave a home''s row its number is undone, though the home came again with none: ' || (n = 2 and exists (select 1 from public.lockedon_records r where r.lockedon_id = 'RBT50' and r.state = 'added') and (select count(*) from public.leads where place = '9370 Rbmap Street, Rbvale') = 1) || '; ';
  exception when others then out := out || 'A NUMBER GIVEN AND TAKEN BACK WENT WRONG (' || sqlerrm || '); '; end;

  -- ── the fourth review: nobody is marked without Tim being told, a mark can be taken off, and both roads of a join carry it ──
  -- (one person's state in a line: status, answer, how many ways are open, and what their mark is)
  execute $f$create function pg_temp.rb_ok(b boolean) returns boolean language sql as $g$ select coalesce(b, false) $g$$f$;
  execute $f$create function pg_temp.rb_p(p uuid) returns text language sql as $g$
    select c.status || ' ' || c.marketing_consent || ' ' || (select count(*) from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is null) || coalesce(' ' || (select x.state from public.lockedon_records x where x.kind = 'mark' and x.lockedon_id = c.id::text), '') from public.crm_contacts c where c.id = p $g$$f$;
  execute $f$create function pg_temp.rb_at(p text) returns uuid language sql as $g$ select l.contact_id from public.leads l where l.place = p order by l.created_at desc limit 1 $g$$f$;
  execute $f$create function pg_temp.rb_lead(p_at text, p_who text, p_email text, p_phone text) returns uuid language plpgsql as $g$ begin
    perform public.agent_lead_create(jsonb_strip_nulls(jsonb_build_object('kind', 'seller', 'address', p_at, 'name', p_who, 'email', p_email, 'phone', p_phone))); return pg_temp.rb_at(p_at); end $g$$f$;
  execute $f$create function pg_temp.rb_feed(p jsonb) returns void language plpgsql as $g$ begin perform public.lockedon_feed((select value from public.app_secrets where name = 'lockedon_feed'), '{"type":"client"}'::jsonb || jsonb_build_object('said_at', clock_timestamp()) || p); end $g$$f$;
  begin   -- 3. somebody else with a marked person's phone or email
    j := pg_temp.rb_in('[{"n":1,"id":"RBU1","status":"Rb gone","address":"9401 Rbmap Street, Rbvale","name":"Una Rbuone","email":"rb-pmu-share@example.com","phone":"021 000 0601","dnc":"Yes"}]'::jsonb);
    j := pg_temp.rb_in('[{"n":1,"id":"RBU2","status":"Rb prospect","address":"9402 Rbmap Street, Rbvale","name":"Vic Rbuone","phone":"021 000 0601"},{"n":2,"id":"RBU3","status":"Rb prospect","address":"9403 Rbmap Street, Rbvale","name":"Wes Rbutwo","email":"rb-pmu-share@example.com"}]'::jsonb);
    c1 := pg_temp.rb_at('9402 Rbmap Street, Rbvale'); c2 := pg_temp.rb_at('9403 Rbmap Street, Rbvale');
    out := out || '3. another name with a marked person''s number comes in, not marked, with nothing open until he answers: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_out 0 check' and pg_temp.rb_p(c2) = 'active opted_out 0 check') || '; ';
    out := out || '3. and the check list says so: ' || pg_temp.rb_ok(j->'rows'->0->>'why' like '%do not contact for someone else with this email or number%' and j->'marks'->>'found' = '0') || '; ';
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text;
    out := out || '3. To check asks if it is them, by name: ' || pg_temp.rb_ok(j2->'asks'->0->>'ask' = 'marked' and j2->'person'->>'label' = 'Vic Rbuone') || '; ';
    begin perform public.agent_lockedon_settle((j2->>'id')::uuid, '{"out":true}'); out := out || 'THAT QUESTION WAS LEFT OUT; '; exception when others then out := out || '3. it takes a yes or a no and nothing else: ' || pg_temp.rb_ok(sqlerrm = 'Choose one') || '; '; end;
    begin perform public.agent_lockedon_lift(c1); out := out || 'A QUESTION WAS LIFTED; '; exception when others then out := out || '3. a question is answered in To check, not lifted: ' || pg_temp.rb_ok(sqlerrm like 'Say in To check%') || '; '; end;
    perform public.agent_lockedon_settle((j2->>'id')::uuid, '{"same":false}');
    out := out || '3. not them: everything opens again, and nothing of the question is left: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1') || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBU2b","status":"Rb prospect","address":"9404 Rbmap Street, Rbvale","name":"Victor Rbuone","phone":"021 000 0601"}]'::jsonb);
    out := out || '3. and he is not asked again: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1' and pg_temp.rb_at('9404 Rbmap Street, Rbvale') = c1) || '; ';
    out := out || '3. while the marked one is still marked when she comes, under a shorter name too: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBU1b","address":"9405 Rbmap Street, Rbvale","name":"Una Jane Rbuone","email":"rb-pmu-una9@example.com","phone":"021 000 0601"}') is distinct from 'active unknown') || '; ';
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c2::text;
    perform public.agent_lockedon_settle(rid, '{"same":true}');
    out := out || '3. it is them: marked, everything closed: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    -- two people, one after the other, who both are not the marked one: both are remembered
    perform pg_temp.rb_in('[{"n":1,"id":"RBU20","status":"Rb gone","address":"9490 Rbmap Street, Rbvale","name":"Una Rbutwice","phone":"021 000 0620","dnc":"Yes"}]'::jsonb);
    foreach x in array array['Ida Rbuone', 'Jo Rbutwo'] loop
      perform pg_temp.rb_in(jsonb_build_array(jsonb_build_object('n', 1, 'id', 'RBU21' || x, 'status', 'Rb prospect', 'address', case when x like 'Ida%' then '9491' else '9492' end || ' Rbmap Street, Rbvale', 'name', x, 'phone', '021 000 0620')));
      c1 := pg_temp.rb_at(case when x like 'Ida%' then '9491' else '9492' end || ' Rbmap Street, Rbvale');
      select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text;
      if rid is not null then perform public.agent_lockedon_settle(rid, '{"same":false}'); end if;
      delete from public.crm_contact_methods where contact_id = c1;
    end loop;
    out := out || '3. two said not to be them, one after the other, are both remembered, and nothing breaks: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Ida Rbuone","phone":"021 000 0620"}') is null and public.lockedon_flag('{"name":"Jo Rbutwo","phone":"021 000 0620"}') is null
      and public.lockedon_flag('{"name":"Kim Rbuthree","phone":"021 000 0620"}') = 'ask' and public.lockedon_flag('{"name":"Una Rbutwice","phone":"021 000 0620"}') = 'yes') || '; ';
    -- a marked name under a home's number that he says is another home now: somebody of that name at the first home is asked about, never marked
    perform pg_temp.rb_in('[{"n":1,"id":"RBU29","status":"Rb prospect","address":"9493 Rbmap Street, Rbvale","name":"Vic Rbumoved","email":"rb-pmu-vic@example.com"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU29","status":"Rb prospect","address":"9494 Rbmap Street, Rbvale","name":"Vic Rbumoved","dnc":"Yes"}]'::jsonb);
    c1 := pg_temp.rb_at('9493 Rbmap Street, Rbvale');
    select id into rid from public.lockedon_records where kind = 'property' and lockedon_id = 'RBU29';
    j := public.agent_lockedon_settle(rid, '{"property":"different"}');
    out := out || '3. another home under the same number: somebody of just that name is asked about, not marked: ' || pg_temp.rb_ok(j->>'is' = 'check' and j->>'dnc' = 'waits' and pg_temp.rb_p(c1) not like 'do_not_contact%') || '; ';
    j := public.agent_lockedon_settle(rid, '{"person":"new"}');
    out := out || '3. and once he says it is somebody new, only they are marked: ' || pg_temp.rb_ok(j->>'dnc' = 'carried' and pg_temp.rb_p(c1) not like 'do_not_contact%' and pg_temp.rb_p(pg_temp.rb_at('9494 Rbmap Street, Rbvale')) like 'do_not_contact%') || '; ';
  exception when others then out := out || 'SOMEBODY ELSE WITH THEIR NUMBER WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. somebody here already, and a mark that waits
    c1 := pg_temp.rb_lead('9410 Rbmap Street, Rbvale', 'Xan Rbuthree', 'rb-pmu-xan@example.com', null);
    perform public.agent_contact_save(c1, '{"consent":{"state":"opted_in","how":"At the door","on":"2026-11-02"}}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBU5","status":"Rb gone","address":"9411 Rbmap Street, Rbvale","name":"Yan Rbufour","phone":"021 000 0602","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU6","status":"Rb prospect","address":"9410 Rbmap Street, Rbvale","name":"Xan Rbuthree","email":"rb-pmu-xan@example.com","phone":"021 000 0602"}]'::jsonb);
    out := out || '3. someone here already is asked about too, and closed meanwhile: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_out 0 check') || '; ';
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text;
    perform public.agent_lockedon_settle(rid, '{"same":false}');
    out := out || '3. not them: their yes is a yes again, with how they said it: ' || pg_temp.rb_ok((select marketing_consent = 'opted_in' and consent_source = 'At the door' from public.crm_contacts where id = c1)) || '; ';
    -- an ordinary person is never touched by a mark for somebody with other details
    c2 := pg_temp.rb_lead('9412 Rbmap Street, Rbvale', 'Yan Rbufour', 'rb-pmu-yan@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7","status":"Rb prospect","address":"9412 Rbmap Street, Rbvale","name":"Yan Rbufour","email":"rb-pmu-yan@example.com"}]'::jsonb);
    out := out || '3. the same name with nothing else the same is nobody''s mark: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'active unknown 1') || '; ';
  exception when others then out := out || 'SOMEONE HERE ALREADY WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. nobody is marked by a name, or by half of a couple, without him being asked (found by the random test)
    c1 := pg_temp.rb_lead('9413 Rbmap Street, Rbvale', 'Ola Rbuname', null, null); c2 := pg_temp.rb_lead('9414 Rbmap Street, Rbvale', 'Pam Rbucouple', 'rb-pmu-pam@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7a","status":"Rb prospect","address":"9415 Rbmap Street, Rbvale","name":"Ola Rbuname","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7b","status":"Rb prospect","address":"9416 Rbmap Street, Rbvale","name":"Ola Rbuname"}]'::jsonb);
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'property' and q->'fields'->>'address' = '9416 Rbmap Street, Rbvale';
    perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c1));
    out := out || '3. saying who one row is does not answer another row''s mark, when a name is all either has: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 0' and exists (select 1 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'dnc' = 'true' and q->'fields'->>'name' = 'Ola Rbuname')) || '; ';
    perform pg_temp.rb_in('[{"n":2,"id":"RBU7d","status":"Rb prospect","address":"9418 Rbmap Street, Rbvale","name":"Quin and Pam Rbucouple","email":"rb-pmu-quin@example.com"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7c","status":"Rb gone","address":"9417 Rbmap Street, Rbvale","name":"Quin Rbucouple","email":"rb-pmu-quin@example.com","dnc":"Yes"}]'::jsonb);
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'property' and q->'fields'->>'address' = '9418 Rbmap Street, Rbvale';
    perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c2));
    out := out || '3. half of a couple is asked about, not marked, when the mark is the other half''s: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'active opted_out 0 check') || '; ';
    -- LockedOn's number of this lead's home on another address, with only the name of who is on the lead here
    c1 := pg_temp.rb_lead('9419 Rbmap Street, Rbvale', 'Ray Rbunumber', null, null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7e","status":"Rb prospect","address":"9419 Rbmap Street, Rbvale"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU7e","status":"Rb prospect","address":"9430 Rbmap Street, Rbvale","name":"Ray Rbunumber","client_id":"RBUC9","dnc":"Yes"}]'::jsonb);
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'property' and q->'fields'->>'address' = '9430 Rbmap Street, Rbvale';
    perform public.agent_lockedon_settle(rid, '{"out":true}');
    out := out || '3. a name on another home''s lead is not taken for them, and the mark is kept: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 0' and (public.lockedon_flag('{"client_id":"RBUC9"}') = 'yes' or exists (select 1 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'client_id' = 'RBUC9' and q->'fields'->>'dnc' = 'true'))) || '; ';
  exception when others then out := out || 'NAMES AND COUPLES WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. taking a mark off, and only what it closed opens
    c1 := pg_temp.rb_lead('9420 Rbmap Street, Rbvale', 'Zed Rbufive', 'rb-pmu-zedd@example.com', '021 000 0603');
    select id into rid from public.crm_contact_methods where contact_id = c1 and kind <> 'email'; perform public.agent_contact_method(c1, jsonb_build_object('opt_out', jsonb_build_object('id', rid, 'on', true)));
    perform pg_temp.rb_feed('{"id":"RBUC1","name":"Zed Rbufive","email":"rb-pmu-zedd@example.com","dnc":true}');
    out := out || '3. marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and public.agent_lockedon_mark(c1) = '{"on":true,"ask":false,"own":false,"ways":1,"waits":[]}'::jsonb) || '; ';
    j := public.agent_lockedon_lift(c1);
    out := out || '3. taken off: the email it closed is open, the number they had said no to is not: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1' and (select opted_out_at is not null from public.crm_contact_methods where id = rid) and j->>'ways' = '1' and public.agent_lockedon_mark(c1) is null) || '; ';
    out := out || '3. it is on their page, with how it was: ' || pg_temp.rb_ok(exists (select 1 from public.crm_contact_changes h where h.contact_id = c1 and h.what = 'consent' and h.label like 'You took LockedOn%')) || '; ';
    perform pg_temp.rb_feed('{"id":"RBUC1","name":"Zed Rbufive","email":"rb-pmu-zedd@example.com"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBU8","status":"Rb prospect","address":"9421 Rbmap Street, Rbvale","name":"Zed Rbufive","email":"rb-pmu-zedd@example.com","client_id":"RBUC1"}]'::jsonb);
    out := out || '3. what LockedOn says of them next does not put it back by itself: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1') || '; ';
    perform pg_temp.rb_feed('{"id":"RBUC1","name":"Zed Rbufive","email":"rb-pmu-zedd@example.com","dnc":true}');
    out := out || '3. LockedOn saying do not contact again does: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    begin perform public.agent_lockedon_lift(c1); perform public.agent_lockedon_lift(c1); out := out || 'A MARK WAS LIFTED TWICE; '; exception when others then out := out || '3. twice is refused: ' || pg_temp.rb_ok(sqlerrm like 'There is no do-not-contact mark%') || '; '; end;
    -- said no themselves
    c2 := pg_temp.rb_lead('9422 Rbmap Street, Rbvale', 'Abi Rbusix', 'rb-pmu-abi@example.com', '021 000 0604');
    perform public.agent_contact_save(c2, '{"consent":{"state":"opted_out","how":"On the phone","on":"2026-11-02"}}');
    perform pg_temp.rb_feed('{"id":"RBUC2","name":"Abi Rbusix","email":"rb-pmu-abi@example.com","dnc":true}');
    x := pg_temp.rb_p(c2); j := public.agent_lockedon_lift(c2);
    out := out || '3. someone who said no to emails themselves: the mark comes off, what it closed opens, and their own no stays: ' || pg_temp.rb_ok(x = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'active opted_out 2' and j->>'own' = 'true' and (select consent_source from public.crm_contacts where id = c2) = 'On the phone') || '; ';
    -- a no said after the mark counts as their own
    c3 := pg_temp.rb_lead('9423 Rbmap Street, Rbvale', 'Bea Rbuseven', 'rb-pmu-bea@example.com', null);
    perform pg_temp.rb_feed('{"id":"RBUC3","name":"Bea Rbuseven","email":"rb-pmu-bea@example.com","dnc":true}');
    perform public.agent_contact_save(c3, '{"consent":{"state":"opted_out","how":"Told me herself","on":"2026-12-02"}}'); perform public.agent_lockedon_lift(c3);
    out := out || '3. and one who said it after the mark: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) = 'active opted_out 1') || '; ';
    -- a mark kept for somebody of another name with the same number stays when hers comes off
    perform pg_temp.rb_in('[{"n":1,"id":"RBU9","status":"Rb gone","address":"9424 Rbmap Street, Rbvale","name":"Cam Rbueight","phone":"021 000 0605","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9425 Rbmap Street, Rbvale', 'Deb Rbunine', 'rb-pmu-deb@example.com', '021 000 0605'); perform pg_temp.rb_feed('{"id":"RBUC4","name":"Deb Rbunine","email":"rb-pmu-deb@example.com","dnc":true}');
    perform public.agent_lockedon_lift(c4);
    out := out || '3. taking one person''s mark off leaves another''s with the same number: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cam Rbueight","phone":"021 000 0605"}') = 'yes' and public.lockedon_flag('{"name":"Deb Rbunine","email":"rb-pmu-deb@example.com"}') is null) || '; ';
  exception when others then out := out || 'TAKING A MARK OFF WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 4. a mark with only a name
    j := pg_temp.rb_in('[{"n":1,"id":"RBU20","status":"Rb gone","address":"9430 Rbmap Street, Rbvale","name":"Eli Rbuten","dnc":"Yes"},{"n":2,"id":"RBU21","status":"Rb gone","address":"9431 Rbmap Street, Rbvale","name":"Fay Rbunobody","dnc":"Yes"},{"n":3,"id":"RBU22","status":"Rb prospect","address":"9432 Rbmap Street, Rbvale","name":"Eli Rbuten","email":"rb-pmu-eli@example.com"}]'::jsonb);
    out := out || '4. a mark with only a name, whose person comes in later in the file, is a question: ' || pg_temp.rb_ok(j->'rows'->0->>'dnc' = 'asks' and j->'rows'->1->>'dnc' = 'none' and j->'marks' = '{"found":2,"carried":0,"waits":0,"asks":1,"kept":0,"none":1}'::jsonb) || '; ';
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'name' = 'Eli Rbuten';
    out := out || '4. and it offers them: ' || pg_temp.rb_ok(j2->'asks'->0->'options'->0->>'label' = 'Eli Rbuten' and (j2->'asks'->0->'options'->0->>'likely')::boolean) || '; ';
    -- the next part, which the page sends the names of the last one with
    req := jsonb_build_object('said_at', now(), 'words', '{"rb prospect":"lead"}'::jsonb, 'marks', '["Fay Rbunobody","Nobody Rbuatall"]'::jsonb, 'rows', '[{"n":4,"id":"RBU23","status":"Rb prospect","address":"9433 Rbmap Street, Rbvale","name":"Fay Rbunobody","phone":"021 000 0606"}]'::jsonb);
    j := public.agent_lockedon_check(req); j2 := public.agent_lockedon_import(req || jsonb_build_object('mark', j->>'mark'));
    out := out || '4. and in a later part of it: ' || pg_temp.rb_ok(j->'earlier' = '[{"dnc":"asks","name":"Fay Rbunobody"},{"dnc":"none","name":"Nobody Rbuatall"}]'::jsonb and j2->'earlier' = j->'earlier' and exists (select 1 from public.lockedon_records where state = 'check' and fields->>'name' = 'Fay Rbunobody')) || '; ';
    -- somebody of that name he has archived is somebody here
    c1 := pg_temp.rb_lead('9434 Rbmap Street, Rbvale', 'Gil Rbueleven', null, '021 000 0607'); perform public.agent_lead_close((select id from public.leads where place = '9434 Rbmap Street, Rbvale'), 'other', ''); perform public.agent_person_archive(c1);
    j := pg_temp.rb_in('[{"n":1,"id":"RBU24","status":"Rb gone","address":"9435 Rbmap Street, Rbvale","name":"Gil Rbueleven","dnc":"Yes"}]'::jsonb);
    out := out || '4. one of the name of someone he archived is a question too: ' || pg_temp.rb_ok(j->'rows'->0->>'dnc' = 'asks') || '; ';
  exception when others then out := out || 'A MARK WITH ONLY A NAME WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 5. one he leaves out, and the same person under a shorter name
    perform pg_temp.rb_lead('9440 Rbmap Street, Rbvale', 'Hew Rbutwelve', 'rb-pmu-hew@example.com', null);
    perform pg_temp.rb_feed('{"id":"RBUC10","name":"Isabel Rbuthirteen","email":"rb-pmu-hew@example.com","dnc":true}');
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'name' = 'Isabel Rbuthirteen'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    out := out || '5. a mark left out is known by the email with a name that fits, a short form too, and is not anybody else''s: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Isa Rbuthirteen","email":"rb-pmu-hew@example.com"}') = 'yes' and public.lockedon_flag('{"name":"Isabel Anne Rbuthirteen","email":"rb-pmu-hew@example.com"}') = 'yes'
      and public.lockedon_flag('{"name":"Ivan Rbuthirteen","email":"rb-pmu-hew@example.com"}') = 'ask' and public.lockedon_flag('{"name":"Hew Rbutwelve","email":"rb-pmu-hew@example.com"}') is null) || '; ';
    out := out || '5. and no name is kept to do it with: ' || pg_temp.rb_ok(not exists (select 1 from public.lockedon_records r where r.state <> 'check' and (r.fields - 'm' - case when r.kind = 'mark' then 'by' else '' end)::text || r.reason ~* 'rbu|@')) || '; ';
  exception when others then out := out || 'ONE LEFT OUT WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 2. "Same person" where the newer record is still used elsewhere and stays
    c1 := pg_temp.rb_lead('9450 Rbmap Street, Rbvale', 'Jan Rbujoin', 'rb-pmu-jan@example.com', '021 000 0610'); update public.crm_contact_methods set got = 'given' where contact_id = c1;
    c2 := pg_temp.rb_lead('9451 Rbmap Street, Rbvale', 'Jan Rbujoin', 'rb-pmu-jan2@example.com', null); insert into public.person_links (contact_id, source, source_id, matched_by) values (c2, 'ql_seller_lead', gen_random_uuid(), 'new');
    perform pg_temp.rb_feed('{"id":"RBUC20","name":"Jan Rbujoin","email":"rb-pmu-jan2@example.com","dnc":true}');
    j := public.agent_lead_people_for((select property_id from public.leads where place = '9450 Rbmap Street, Rbvale'));
    update public.person_links set doubt = 'Rb', doubt_contact_id = c1 where contact_id = c2 and source = 'lead' returning id into rid;
    perform public.agent_person_link_resolve(rid, true);
    out := out || '2. the newer one stays, and the one kept is closed at every address of their own: ' || pg_temp.rb_ok((select archived_at is null from public.crm_contacts where id = c2) and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    j2 := public.agent_lead_people_for((select property_id from public.leads where place = '9450 Rbmap Street, Rbvale'));
    out := out || '2. First visit still gives their email, and says do not contact beside it: ' || pg_temp.rb_ok(j->0->>'email' = 'rb-pmu-jan@example.com' and j->0->>'no' is null and j2->0->>'email' = 'rb-pmu-jan@example.com' and j2->0->>'no' = 'contact') || '; ';
    perform public.agent_lockedon_lift(c1);
    out := out || '2. taken off the one kept, their own ways open again: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'active unknown %' and (select count(*) from public.crm_contact_methods where contact_id = c1 and value_norm in ('rb-pmu-jan@example.com', public.crm_norm_value('mobile', '021 000 0610')) and opted_out_at is null) = 2) || '; ';
    c3 := pg_temp.rb_lead('9452 Rbmap Street, Rbvale', 'Kay Rbuno', 'rb-pmu-kay@example.com', null); update public.crm_contact_methods set got = 'given' where contact_id = c3;
    perform public.agent_contact_save(c3, '{"consent":{"state":"opted_out","how":"On the phone","on":"2026-11-02"}}');
    out := out || '2. and for someone who has said no to marketing emails, says that: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) = 'active opted_out 1' and (select q->>'email' = 'rb-pmu-kay@example.com' and q->>'no' = 'emails' from jsonb_array_elements(public.agent_lead_people_for((select property_id from public.leads where place = '9452 Rbmap Street, Rbvale'))) q)) || '; ';
    -- (hidden before 107: one only found, and one they said no to by itself. The mark on top of either changes nothing)
    update public.crm_contact_methods set opted_out_at = '2026-11-03' where contact_id = c3; perform pg_temp.rb_feed('{"id":"RBUC21","name":"Kay Rbuno","email":"rb-pmu-kay@example.com","dnc":true}');
    out := out || '2. an address that was hidden before stays hidden, marked or not: ' || pg_temp.rb_ok((select q->>'email' is null and q->>'no' = 'contact' from jsonb_array_elements(public.agent_lead_people_for((select property_id from public.leads where place = '9452 Rbmap Street, Rbvale'))) q)) || '; ';
  exception when others then out := out || 'SAME PERSON WHERE THE NEWER ONE STAYS WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- the doubles page: people
    c1 := pg_temp.rb_lead('9460 Rbmap Street, Rbvale', 'Lou Rbudouble', 'rb-pmu-lou@example.com', null); c2 := pg_temp.rb_lead('9461 Rbmap Street, Rbvale', 'Lou Rbudouble', 'rb-pmu-lou2@example.com', null);
    insert into public.crm_property_links (contact_id, property_id, role, is_current) select c2, property_id, 'occupier', true from public.leads where place = '9460 Rbmap Street, Rbvale';
    j := pg_temp.rb_in('[{"n":1,"id":"RBU30","status":"Rb prospect","address":"9461 Rbmap Street, Rbvale","name":"Lou Rbudouble","email":"rb-pmu-lou2@example.com"}]'::jsonb);
    out := out || 'doubles: two records of one person: ' || pg_temp.rb_ok(c1 <> c2 and exists (select 1 from public.lockedon_records where lockedon_id = 'RBU30' and contact_id = c2)) || '; ';
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBU30","status":"Rb prospect","address":"9461 Rbmap Street, Rbvale","name":"Lou Rbudouble","email":"rb-pmu-lou2@example.com","phone":"021 000 0611","client_id":"RBUC30","dnc":"Yes"}]'::jsonb);
    j3 := public.agent_double_get('person', c1, c2); out := out || 'doubles: LockedOn''s rows are among what it knows to move: ' || pg_temp.rb_ok(coalesce(j3->>'stop', '') = '') || '; ';
    j3 := public.agent_person_double_join(c1, c2, j3->>'seen');
    out := out || 'doubles: joined, the mark is on the one kept, at every address of both: ' || pg_temp.rb_ok(j3->>'state' = 'joined' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and (select count(*) from public.crm_contact_methods where contact_id = c1) = 3) || '; ';
    out := out || 'doubles: and so is its LockedOn number, and only there: ' || pg_temp.rb_ok((select lockedon_client_id = 'RBUC30' from public.crm_contacts where id = c1) and (select lockedon_client_id is null from public.crm_contacts where id = c2)) || '; ';
    out := out || 'doubles: and LockedOn''s rows: ' || pg_temp.rb_ok(not exists (select 1 from public.lockedon_records where contact_id = c2) and exists (select 1 from public.lockedon_records where kind = 'property' and lockedon_id = 'RBU30' and contact_id = c1)) || '; ';
    perform public.agent_lockedon_undo((j2->>'run')::uuid);
    out := out || 'doubles: the import that brought the mark is undone after it, and the mark stays on them: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and (select lockedon_client_id is null from public.crm_contacts where id = c1)) || '; ';
    out := out || 'doubles: and is still known by the number and the phone it took back: ' || pg_temp.rb_ok(public.lockedon_flag('{"client_id":"RBUC30"}') = 'yes' and public.lockedon_flag('{"name":"Lou Rbudouble","phone":"021 000 0611"}') = 'yes') || '; ';
    perform public.agent_lockedon_lift(c1);
    out := out || 'doubles: taken off, what it closed on either opens: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 2') || '; ';
    -- a no of the newer one's own is theirs, not LockedOn's, on the one kept
    c3 := pg_temp.rb_lead('9462 Rbmap Street, Rbvale', 'Max Rbudouble', 'rb-pmu-max@example.com', null); c4 := pg_temp.rb_lead('9463 Rbmap Street, Rbvale', 'Max Rbudouble', 'rb-pmu-max2@example.com', null);
    insert into public.crm_property_links (contact_id, property_id, role, is_current) select c4, property_id, 'occupier', true from public.leads where place = '9462 Rbmap Street, Rbvale';
    perform public.agent_contact_save(c4, '{"consent":{"state":"opted_out","how":"On the phone","on":"2026-11-02"}}'); perform pg_temp.rb_feed('{"id":"RBUC31","name":"Max Rbudouble","email":"rb-pmu-max@example.com","dnc":true}');
    j3 := public.agent_double_get('person', c3, c4); perform public.agent_person_double_join(c3, c4, j3->>'seen'); perform public.agent_lockedon_lift(c3);
    out := out || 'doubles: the no the newer one gave stays when the mark is taken off: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) = 'active opted_out 2' and (select consent_source from public.crm_contacts where id = c3) = 'On the phone') || '; ';
  exception when others then out := out || 'DOUBLES OF A PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- the doubles page: somebody he is being asked about, joined with somebody nobody has marked
    perform pg_temp.rb_in('[{"n":1,"id":"RBU50","status":"Rb gone","address":"9480 Rbmap Street, Rbvale","name":"Una Rbumarked","phone":"021 000 0650","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBU51","status":"Rb prospect","address":"9481 Rbmap Street, Rbvale","name":"Val Rbuasked","phone":"021 000 0650"}]'::jsonb);
    c1 := pg_temp.rb_at('9481 Rbmap Street, Rbvale'); c2 := pg_temp.rb_lead('9482 Rbmap Street, Rbvale', 'Val Rbuasked', 'rb-pmu-val@example.com', '021 000 0650');
    if c2 = c1 then   -- (one record already: a second one, beside it)
      insert into public.crm_contacts (kind, display_name, relationship) values ('person', 'Val Rbuasked', 'lead') returning id into c2; perform public.lead_method(c2, 'email', 'rb-pmu-val2@example.com', null, 'given', null, null);
      insert into public.crm_property_links (contact_id, property_id, role, is_current) select c2, property_id, 'occupier', true from public.leads where place = '9481 Rbmap Street, Rbvale'; end if;
    j3 := public.agent_double_get('person', c1, c2); j3 := public.agent_person_double_join(c1, c2, j3->>'seen');
    out := out || 'doubles: what comes across to somebody he is being asked about is closed too: ' || pg_temp.rb_ok(j3->>'state' = 'joined' and pg_temp.rb_p(c1) = 'active opted_out 0 check') || '; ';
    select (q->>'id')::uuid into rid from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'mark' and q->'person'->>'id' = c1::text; perform public.agent_lockedon_settle(rid, '{"same":false}');
    out := out || 'doubles: and opens again when he says it is not them: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'active unknown _' and pg_temp.rb_p(c1) <> 'active unknown 0' and not exists (select 1 from public.crm_contact_methods where contact_id = c1 and opted_out_at is not null)) || '; ';
  exception when others then out := out || 'DOUBLES OF SOMEBODY HE IS ASKED ABOUT WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- the doubles page: homes and goals
    j := pg_temp.rb_in('[{"n":1,"id":"RBU40","status":"Rb prospect","address":"9470 Rbmap Street, Rbvale","name":"Nat Rbuhome","email":"rb-pmu-natt@example.com"}]'::jsonb);
    l1 := (select id from public.leads where place = '9470 Rbmap Street, Rbvale'); p1 := (select property_id from public.leads where id = l1);
    select x.property_id into p2 from public.lead_property_for('9470 Rbmap Street') x; insert into public.leads (kind, place, property_id, contact_id) values ('seller', '9470 Rbmap Street', p2, (select contact_id from public.leads where id = l1)) returning id into l2;
    j2 := pg_temp.rb_in('[{"n":1,"id":"RBU41","status":"Rb not a word","address":"9470 Rbmap Street, Rbother","name":"Oz Rbuwaits","email":"rb-pmu-oz@example.com","dnc":"Yes"}]'::jsonb);
    j3 := public.agent_double_get('home', p2, p1); j3 := public.agent_home_double_join(p2, p1, j3->>'seen');
    out := out || 'doubles: a home joined takes LockedOn''s row with it, and the question that named it: ' || pg_temp.rb_ok(j3->>'state' = 'joined' and (select property_id = p2 from public.lockedon_records where lockedon_id = 'RBU40') and not exists (select 1 from public.lockedon_records where asks::text like '%' || p1 || '%') and exists (select 1 from public.lockedon_records where lockedon_id = 'RBU41' and state = 'check' and fields->>'dnc' = 'true')) || '; ';
    j3 := pg_temp.rb_in('[{"n":1,"id":"RBU40","status":"Rb prospect","address":"9470 Rbmap St, Rbvale","name":"Nat Rbuhome","email":"rb-pmu-natt@example.com"}]'::jsonb);
    out := out || 'doubles: LockedOn going on writing the old address asks nothing, and makes nothing: ' || pg_temp.rb_ok(j3->'counts' = '{"here":1,"new":0,"check":0,"out":0}'::jsonb and (select count(*) from public.leads where place like '9470 Rbmap%') = 2) || case when j3->'counts' = '{"here":1,"new":0,"check":0,"out":0}'::jsonb then '' else ' ' || (j3->'rows')::text end || '; ';
    perform public.agent_lockedon_undo((j3->>'run')::uuid);
    j3 := public.agent_double_get('goal', l2, l1); 
    if j3->>'state' <> 'gone' and coalesce(j3->>'stop', '') = '' then j3 := public.agent_goal_double_join(l2, l1, j3->>'seen');
      out := out || 'doubles: a goal joined takes LockedOn''s row with it: ' || pg_temp.rb_ok(j3->>'state' = 'joined' and (select lead_id = l2 from public.lockedon_records where lockedon_id = 'RBU40')) || '; ';
    else out := out || 'THE TWO GOALS WERE NOT OFFERED; '; end if;
  exception when others then out := out || 'DOUBLES OF A HOME WENT WRONG (' || sqlerrm || '); '; end;

  -- ── the fifth review: one rule for every mark (the table in 000_schema_reference.md), and each case that broke it ──
  begin   -- 1. a marked record with no name of its own fits nobody's name
    insert into public.crm_contacts (kind, display_name, relationship) values ('person', '', 'lead') returning id into c1; perform public.lead_method(c1, 'phone', '021 000 0700', null, 'given', null, null);
    perform public.lockedon_no_contact(c1, null, '{"name":"Ana Rbwone","phone":"021 000 0700"}');
    out := out || 'F1. somebody else in the family with the marked one''s phone is not marked by it: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Bob Rbwother","phone":"021 000 0700"}') is null) || '; ';
    out := out || 'F1. the marked one still is: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Ana Rbwone","phone":"021 000 0700"}') = 'yes') || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBW1","status":"Rb prospect","address":"9500 Rbmap Street, Rbvale","name":"Bob Rbwother","phone":"021 000 0700"}]'::jsonb);
    select id into rid from public.lockedon_records where lockedon_id = 'RBW1'; j2 := public.agent_lockedon_settle(rid, '{"person":"new"}');
    out := out || 'F1. nor when he says it is someone new: ' || pg_temp.rb_ok((select status = 'active' and marketing_consent <> 'opted_out' from public.crm_contacts where id = pg_temp.rb_at('9500 Rbmap Street, Rbvale')) and j2->'marked' = '[]'::jsonb) || '; ';
    -- a mark that came with no name, on somebody here: whoever else gives that number is asked about, never marked
    insert into public.crm_contacts (kind, display_name, relationship) values ('person', '', 'lead') returning id into c2; perform public.lead_method(c2, 'phone', '021 000 0701', null, 'given', null, null);
    perform public.lockedon_no_contact(c2, null, '{"phone":"021 000 0701"}');
    out := out || 'F1. a mark with no name at all, on somebody here, is asked about for anyone else: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cy Rbwthird","phone":"021 000 0701"}') = 'ask') || '; ';
  exception when others then out := out || 'A MARKED RECORD WITH NO NAME WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 2 and 4. the same marked row again, after he took the mark off; and another row that waits and says the same
    c1 := pg_temp.rb_lead('9501 Rbmap Street, Rbvale', 'Dee Rbwfour', 'rb-pmw-dee@example.com', '021 000 0702');
    req := '[{"n":1,"id":"RBW2","status":"Rb not a word","address":"9502 Rbmap Street, Rbvale","name":"Dee Rbwfour","email":"rb-pmw-dee@example.com","dnc":"Yes"}]'::jsonb;
    perform pg_temp.rb_in(req); select id into rid from public.lockedon_records where lockedon_id = 'RBW2';
    -- (she is certain, so she is marked at once, and the row waits for its word. A second one gives her email with no name)
    perform pg_temp.rb_in('[{"n":1,"id":"RBW3","status":"Rb not a word","address":"9503 Rbmap Street, Rbvale","email":"rb-pmw-dee@example.com","dnc":"Yes"}]'::jsonb); select id into rid2 from public.lockedon_records where lockedon_id = 'RBW3';
    j := public.agent_lockedon_mark(c1);
    out := out || 'F4. before he takes it off, her page names the row in To check that says the same: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and j->'waits' = '[{"address":"9503 Rbmap Street, Rbvale"}]'::jsonb) || '; ';
    begin perform public.agent_lockedon_lift(c1); out := out || 'TAKEN OFF WITHOUT A WORD; '; exception when others then out := out || 'F4. it is not taken off until he has been told of it: ' || pg_temp.rb_ok(sqlerrm like 'What waits in To check about them has changed%' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; '; end;
    j := public.agent_lockedon_lift(c1, 1);
    out := out || 'F4. taken off for both: hers opens, and the row waits on for its word, with no mark: ' || pg_temp.rb_ok(j->>'waiting' = '1' and pg_temp.rb_p(c1) = 'active unknown 2' and (select state = 'check' and not fields ? 'dnc' from public.lockedon_records where id = rid2)) || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBW4","status":"Rb prospect","address":"9501 Rbmap Street, Rbvale","name":"Dee Rbwfour","email":"rb-pmw-dee@example.com"}]'::jsonb); perform pg_temp.rb_feed('{"id":"RBWC4","name":"Dee Rbwfour","email":"rb-pmw-dee@example.com"}');
    out := out || 'F4. and a file and a message with no marks leave it off: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 2') || '; ';
    j := pg_temp.rb_in('[{"n":1,"id":"RBW3","status":"Rb not a word","address":"9503 Rbmap Street, Rbvale","email":"rb-pmw-dee@example.com","dnc":"Yes"}]'::jsonb);
    out := out || 'F2. the same marked row again: the mark is on the row that waits, not nowhere: ' || pg_temp.rb_ok(j->'rows'->0->>'dnc' = 'waits' and (select fields->>'dnc' = 'true' from public.lockedon_records where id = rid2)) || '; ';
    j := pg_temp.rb_in(req);
    out := out || 'F2. and one that names her is on her again: ' || pg_temp.rb_ok(j->'rows'->0->>'dnc' = 'carried' and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- a LockedOn number that waits, marked: it waits on for whose it is, and the same message again marks it again
    c2 := pg_temp.rb_lead('9504 Rbmap Street, Rbvale', 'Eli Rbwfive', 'rb-pmw-eli@example.com', '021 000 0703'); perform pg_temp.rb_feed('{"id":"RBWC5","name":"Eli Rbwfive","email":"rb-pmw-eli@example.com","dnc":true}');
    perform pg_temp.rb_feed('{"id":"RBWC6","phone":"021 000 0703","dnc":true}'); n := jsonb_array_length(public.agent_lockedon_mark(c2)->'waits'); perform public.agent_lockedon_lift(c2, 1);
    out := out || 'F4. a LockedOn number that waited with a mark waits on without it: ' || pg_temp.rb_ok(n = 1 and pg_temp.rb_p(c2) = 'active unknown 2' and (select state = 'check' and not fields ? 'dnc' and reason not like '%do not contact%' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC6')) || '; ';
    perform pg_temp.rb_feed('{"id":"RBWC6","phone":"021 000 0703","dnc":true}');
    out := out || 'F4. and is marked again when LockedOn says so again: ' || pg_temp.rb_ok((select state = 'check' and fields->>'dnc' = 'true' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC6')) || '; ';
  exception when others then out := out || 'A MARK SAID AGAIN AFTER IT WAS TAKEN OFF WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 3. a couple saved here under one name
    c1 := pg_temp.rb_lead('9510 Rbmap Street, Rbvale', 'Ana and Ben Rbwsix', 'rb-pmw-ab@example.com', null);
    j := pg_temp.rb_in('[{"n":1,"id":"RBW10","status":"Rb gone","address":"9511 Rbmap Street, Rbvale","name":"Ben & Ana Rbwsix","dnc":"Yes"},{"n":2,"id":"RBW11","status":"Rb gone","address":"9512 Rbmap Street, Rbvale","name":"Ana Rbwsix","dnc":"Yes"},{"n":3,"id":"RBW12","status":"Rb gone","address":"9515 Rbmap Street, Rbvale","name":"Ben Rbwsix","dnc":"Yes"}]'::jsonb);
    out := out || 'F3. a mark with only the couple''s name, or either of them, is asked about, not lost: ' || pg_temp.rb_ok(j->'marks' = '{"found":3,"carried":0,"waits":0,"asks":3,"kept":0,"none":0}'::jsonb) || '; ';
    select q into j2 from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->'fields'->>'name' = 'Ben & Ana Rbwsix';
    out := out || 'F3. with the couple there to pick, ticked: ' || pg_temp.rb_ok(jsonb_array_length(j2->'asks'->0->'options') = 1 and j2->'asks'->0->'options'->0->>'id' = c1::text and (j2->'asks'->0->'options'->0->>'likely')::boolean) || '; ';
    j := public.agent_lockedon_settle((j2->>'id')::uuid, jsonb_build_object('mark', jsonb_build_array(c1)));
    out := out || 'F3. and marked when he says so, and it says who: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and j->'marked' = '["Ana and Ben Rbwsix"]'::jsonb) || '; ';
    -- with a LockedOn number that is theirs here
    c2 := pg_temp.rb_lead('9513 Rbmap Street, Rbvale', 'Cat and Dan Rbwseven', 'rb-pmw-cd@example.com', null); update public.crm_contacts set lockedon_client_id = 'RBWC7' where id = c2;
    perform pg_temp.rb_feed('{"id":"RBWC7","name":"Dan and Cat Rbwseven","dnc":true}');
    out := out || 'F3. a couple known by their LockedOn number, whichever is named first, is certain: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    -- and with one nobody here has
    c3 := pg_temp.rb_lead('9514 Rbmap Street, Rbvale', 'Eve and Fay Rbweight', null, null); perform pg_temp.rb_feed('{"id":"RBWC8","name":"Eve and Fay Rbweight","dnc":true}');
    out := out || 'F3. by a number nobody here has, it is asked about: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) like 'active unknown%' and (select state = 'check' and fields->>'dnc' = 'true' from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC8')) || '; ';
  exception when others then out := out || 'A COUPLE UNDER ONE NAME WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 5. nobody is marked without a word: before he taps, and in the answer
    perform pg_temp.rb_in('[{"n":1,"id":"RBW20","status":"Rb gone","address":"9520 Rbmap Street, Rbvale","name":"Gus Rbwnine","email":"rb-pmw-gus@example.com","dnc":"Yes"}]'::jsonb);
    c1 := pg_temp.rb_lead('9521 Rbmap Street, Rbvale', 'Gus Rbwnine', null, '021 000 0705'); c2 := pg_temp.rb_lead('9522 Rbmap Street, Rbvale', 'Hal Rbwnine', null, '021 000 0705');
    perform pg_temp.rb_feed('{"id":"RBWC9","name":"Gus and Hal Rbwnine","email":"rb-pmw-gus@example.com","phone":"021 000 0705"}');
    select q into j from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'kind' = 'client' and q->'fields'->>'name' = 'Gus and Hal Rbwnine';
    out := out || 'F5. a waiting row with no mark says which of those to pick the mark would go on: ' || pg_temp.rb_ok(not (j->'fields') ? 'dnc' and pg_temp.rb_p(c1) = 'active unknown 1' and (select bool_and((o->>'dnc')::boolean = (o->>'id' = c1::text)) and count(*) >= 2 from jsonb_array_elements(j->'asks'->0->'options') o)) || '; ';
    j2 := public.agent_lockedon_settle((j->>'id')::uuid, jsonb_build_object('person', c1));
    out := out || 'F5. and his answer says it did: ' || pg_temp.rb_ok(j2->'marked' = '["Gus Rbwnine"]'::jsonb and pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    -- Keep just yours, on a row whose person is somebody else here
    c3 := pg_temp.rb_lead('9523 Rbmap Street, Rbvale', 'Ida Rbwten', 'rb-pmw-ida@example.com', null); c4 := pg_temp.rb_lead('9524 Rbmap Street, Rbvale', 'Jim Rbweleven', 'rb-pmw-jim@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW21","status":"Rb prospect","address":"9523 Rbmap Street, Rbvale","name":"Jim Rbweleven","email":"rb-pmw-jim@example.com","client_id":"RBWC10"}]'::jsonb); select id into rid from public.lockedon_records where lockedon_id = 'RBW21';
    select (q->>'says')::boolean into ok from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'id' = rid::text; out := out || 'F5. a row nobody has marked says nothing of it: ' || pg_temp.rb_ok(not ok) || '; ';
    -- (a mark for his number, that nobody could be told was his: it is his only by this row)
    perform public.lockedon_mark_hold('RBWC10', null, null, null, null);
    select (q->>'says')::boolean into ok from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'id' = rid::text;
    j2 := public.agent_lockedon_settle(rid, '{"other":"skip"}');
    out := out || 'F5. Keep just yours: the row said do not contact before, and the answer names whoever it marked: ' || pg_temp.rb_ok(ok and j2->'marked' = '["Jim Rbweleven"]'::jsonb and pg_temp.rb_p(c4) like 'do_not_contact%' and pg_temp.rb_p(c3) like 'active%') || '; ';
  exception when others then out := out || 'MARKED WITHOUT A WORD WENT WRONG (' || sqlerrm || '); '; end;
  begin   -- 8. their own no to emails, and the phone the mark closed
    c1 := pg_temp.rb_lead('9530 Rbmap Street, Rbvale', 'Kit Rbwtwelve', 'rb-pmw-kit@example.com', '021 000 0706'); perform public.agent_contact_save(c1, '{"consent":{"state":"opted_out","how":"By letter","on":"2026-11-02"}}');
    perform pg_temp.rb_feed('{"id":"RBWC11","name":"Kit Rbwtwelve","email":"rb-pmw-kit@example.com","dnc":true}'); x := pg_temp.rb_p(c1); j := public.agent_lockedon_mark(c1); j2 := public.agent_lockedon_lift(c1);
    out := out || 'F8. their own no to emails: the phone the mark closed opens, and their no stays theirs: ' || pg_temp.rb_ok(x = 'do_not_contact opted_out 0 matched' and j->>'own' = 'true' and j->>'ways' = '2' and j2->>'ways' = '2' and pg_temp.rb_p(c1) = 'active opted_out 2' and (select consent_source from public.crm_contacts where id = c1) = 'By letter') || '; ';
  exception when others then out := out || 'THEIR OWN NO WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- 9. a yes he records while the mark is on: the mark wins, and he is told so, by whichever road
    c1 := pg_temp.rb_lead('9540 Rbmap Street, Rbvale', 'Lea Rbwthirteen', 'rb-pmw-lea@example.com', '021 000 0707'); perform pg_temp.rb_feed('{"id":"RBWC12","name":"Lea Rbwthirteen","email":"rb-pmw-lea@example.com","dnc":true}'); select id into rid from public.crm_contact_methods where contact_id = c1 and kind = 'email';
    begin perform public.agent_contact_save(c1, '{"consent":{"state":"opted_in","how":"On the phone","on":"2026-12-02"}}'); out := out || 'A YES WAS SAVED UNDER A MARK; '; exception when others then out := out || 'F9. a yes while the mark is on is refused, and says how to take it off: ' || pg_temp.rb_ok(sqlerrm like 'LockedOn says do not contact them, and that wins. Take it off first%') || '; '; end;
    begin perform public.agent_contact_method(c1, jsonb_build_object('opt_out', jsonb_build_object('id', rid, 'on', false))); out := out || 'ONE ADDRESS WAS OPENED UNDER A MARK; '; exception when others then out := out || 'F9. so is opening one address: ' || pg_temp.rb_ok(sqlerrm like 'LockedOn says do not contact them%') || '; '; end;
    select id into rid2 from public.crm_contact_changes where contact_id = c1 and what = 'consent' order by at desc, id limit 1;
    begin perform public.agent_person_change_undo(rid2, false); out := out || 'A MARK WAS UNDONE FROM THE HISTORY; '; exception when others then out := out || 'F9. and Undo beside it in their history: ' || pg_temp.rb_ok(sqlerrm like 'LockedOn says do not contact them%') || '; '; end;
    perform public.agent_lockedon_lift(c1); perform public.agent_contact_save(c1, '{"consent":{"state":"opted_in","how":"On the phone","on":"2026-12-02"}}'); perform pg_temp.rb_feed('{"id":"RBWC12","name":"Lea Rbwthirteen","email":"rb-pmw-lea@example.com"}');
    out := out || 'F9. taken off first, the yes is saved, and a message that says nothing of a mark leaves it: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active opted_in 2') || '; ';
  exception when others then out := out || 'A YES UNDER A MARK WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- what checking every function against the table found besides
    insert into public.crm_contacts (kind, display_name, relationship, lockedon_client_id) values ('person', '', 'lead', 'RBWC20') returning id into c1; perform public.lead_method(c1, 'email', 'rb-pmw-noname@example.com', null, 'given', null, null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW30","status":"Rb prospect","address":"9550 Rbmap Street, Rbvale","name":"Mel Rbwtwenty","email":"rb-pmw-noname@example.com","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_feed('{"id":"RBWC20","email":"rb-pmw-noname@example.com"}');
    out := out || 'T1. somebody here with no name, whom he is being asked about, is not marked by a message about them that says nothing: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'active unknown 1' and (select state = 'check' and fields->>'dnc' = 'true' from public.lockedon_records where lockedon_id = 'RBW30')) || '; ';
    -- a mark that is only a name is anybody's of that name: taken off one of them, it is still kept for another
    c2 := pg_temp.rb_lead('9551 Rbmap Street, Rbvale', 'Ned Rbwtwentyone', 'rb-pmw-ned@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC21","name":"Ned Rbwtwentyone","email":"rb-pmw-ned@example.com","dnc":true}');
    perform public.lockedon_mark_own('{"name":"Ned Rbwtwentyone"}', now(), 'feed', 'held'); perform public.agent_lockedon_lift(c2);
    out := out || 'T2. taken off one person, a mark with only that name still asks about another, and never about them again: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Ned Rbwtwentyone"}') = 'ask' and public.lockedon_would('{"name":"Ned Rbwtwentyone"}', c2) is null) || '; ';
    -- two people in one name, and he says it is only the one
    c3 := pg_temp.rb_lead('9552 Rbmap Street, Rbvale', 'Oli Rbwtwentytwo', 'rb-pmw-oli@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC22","name":"Oli and Pam Rbwtwentytwo","email":"rb-pmw-oli@example.com","dnc":true}');
    select id into rid from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC22'; perform public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c3)));
    out := out || 'T3. a mark for two that he says is one of them is not the other''s: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) like 'do_not_contact%' and public.lockedon_flag('{"name":"Pam Rbwtwentytwo","email":"rb-pmw-oli@example.com"}') is distinct from 'yes') || '; ';
    -- a row with an email and no name, waiting for its word, when a mark comes for that email
    perform pg_temp.rb_in('[{"n":1,"id":"RBW31","status":"Rb not a word","address":"9553 Rbmap Street, Rbvale","email":"rb-pmw-quin@example.com"}]'::jsonb); perform pg_temp.rb_in('[{"n":1,"id":"RBW32","status":"Rb gone","address":"9554 Rbmap Street, Rbvale","name":"Quin Rbwtwentythree","email":"rb-pmw-quin@example.com","dnc":"Yes"}]'::jsonb);
    select id into rid2 from public.lockedon_records where lockedon_id = 'RBW31'; select q into j from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'id' = rid2::text;
    j2 := public.agent_lockedon_settle(rid2, '{"stage":"lead"}');
    out := out || 'T4. a row with no name says do not contact too, before he answers: ' || pg_temp.rb_ok((j->>'says')::boolean and not (j->'fields') ? 'dnc' and jsonb_array_length(j2->'marked') = 1) || '; ';
  exception when others then out := out || 'THE CASES BESIDES WENT WRONG (' || sqlerrm || '); '; end;

  begin   -- a mark taken off goes from all that it was held by, an email or number they do not have here too, and nobody else's goes with it
    perform pg_temp.rb_in('[{"n":1,"id":"RBW40","status":"Rb gone","address":"9560 Rbmap Street, Rbvale","name":"Rae Rbwthirty","email":"rb-pmw-rae@example.com","phone":"021 000 0710","client_id":"RBWC40","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW41","status":"Rb prospect","address":"9561 Rbmap Street, Rbvale","name":"Rae Rbwthirty","email":"rb-pmw-rae@example.com"}]'::jsonb); c1 := pg_temp.rb_at('9561 Rbmap Street, Rbvale'); x := pg_temp.rb_p(c1); perform public.agent_lockedon_lift(c1);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW41","status":"Rb prospect","address":"9561 Rbmap Street, Rbvale","name":"Rae Rbwthirty","email":"rb-pmw-rae@example.com","phone":"021 000 0710","client_id":"RBWC40"}]'::jsonb);
    out := out || 'L1. the LockedOn number and the phone their mark came with do not put it back: ' || pg_temp.rb_ok(x like 'do_not_contact%' and pg_temp.rb_p(c1) like 'active unknown%' and not exists (select 1 from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC40' and fields ? 'dnc')) || '; ';
    -- two people with one phone, each with a mark
    perform pg_temp.rb_in('[{"n":1,"id":"RBW42","status":"Rb gone","address":"9562 Rbmap Street, Rbvale","name":"Sam Rbwthirtyone","email":"rb-pmw-sam@example.com","phone":"021 000 0711","client_id":"RBWC41","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW43","status":"Rb prospect","address":"9563 Rbmap Street, Rbvale","name":"Tui Rbwthirtytwo","email":"rb-pmw-tui@example.com","dnc":"Yes"},{"n":2,"id":"RBW44","status":"Rb gone","address":"9564 Rbmap Street, Rbvale","name":"Tui Rbwthirtytwo","email":"rb-pmw-tui@example.com","phone":"021 000 0711","dnc":"Yes"}]'::jsonb);
    c2 := pg_temp.rb_at('9563 Rbmap Street, Rbvale'); x := pg_temp.rb_p(c2); perform public.agent_lockedon_lift(c2);
    out := out || 'L2. taken off one of two with the same phone, hers goes from it: ' || pg_temp.rb_ok(x like 'do_not_contact%' and public.lockedon_flag('{"name":"Tui Rbwthirtytwo","email":"rb-pmw-tui@example.com","phone":"021 000 0711"}') is distinct from 'yes') || '; ';
    out := out || 'L2. and his stays, by each thing it came with: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Sam Rbwthirtyone","phone":"021 000 0711"}') = 'yes' and public.lockedon_flag('{"name":"Sam Rbwthirtyone","email":"rb-pmw-sam@example.com"}') = 'yes' and public.lockedon_flag('{"client_id":"RBWC41"}') = 'yes') || '; ';
    -- LockedOn's number for him once came with her email and no name
    perform pg_temp.rb_in('[{"n":1,"id":"RBW45","status":"Rb gone","address":"9565 Rbmap Street, Rbvale","email":"rb-pmw-una@example.com","client_id":"RBWC41"}]'::jsonb); c3 := pg_temp.rb_lead('9566 Rbmap Street, Rbvale', 'Una Rbwthirtythree', 'rb-pmw-una@example.com', null);
    perform pg_temp.rb_feed('{"id":"RBWC42","name":"Una Rbwthirtythree","email":"rb-pmw-una@example.com","dnc":true}'); perform public.agent_lockedon_lift(c3);
    out := out || 'L3. a mark that has somebody else''s name anywhere is not taken off with hers: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) like 'active%' and public.lockedon_flag('{"client_id":"RBWC41"}') = 'yes' and public.lockedon_flag('{"name":"Sam Rbwthirtyone","email":"rb-pmw-sam@example.com"}') = 'yes') || '; ';
    -- the row that waits has an email that their mark came with, and they do not have here
    c4 := pg_temp.rb_lead('9567 Rbmap Street, Rbvale', 'Val Rbwthirtyfour', null, null);
    perform pg_temp.rb_feed('{"id":"RBWC43","name":"Val Rbwthirtyfour","email":"rb-pmw-val@example.com","dnc":true}'); select id into rid from public.lockedon_records where kind = 'client' and lockedon_id = 'RBWC43'; perform public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c4)));
    delete from public.crm_contact_methods where contact_id = c4;
    perform pg_temp.rb_in('[{"n":1,"id":"RBW46","status":"Rb not a word","address":"9568 Rbmap Street, Rbvale","name":"Val Rbwthirtyfour","email":"rb-pmw-val@example.com","dnc":"Yes"}]'::jsonb);
    out := out || 'L4. he is told of a waiting row with an email their mark came with: ' || pg_temp.rb_ok(jsonb_array_length(public.agent_lockedon_mark(c4)->'waits') = 1) || '; '; perform public.agent_lockedon_lift(c4, 1);
    -- (a mark with only their name, kept for another of that name, and a row that has their LockedOn number too)
    perform public.lockedon_mark_own('{"name":"Val Rbwthirtyfour"}', now(), 'feed', 'held');
    out := out || 'L5. not asked about for the name alone after that, with their LockedOn number beside it: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Val Rbwthirtyfour"}') = 'ask' and public.lockedon_would('{"name":"Val Rbwthirtyfour","client_id":"RBWC43"}', c4) is null) || '; ';
    -- LockedOn has somebody else on that number now, and a mark for them
    perform pg_temp.rb_feed('{"id":"RBWC43","name":"Val Rbwthirtyfour"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW47","status":"Rb gone","address":"9569 Rbmap Street, Rbvale","name":"Wes Rbwthirtyfive","email":"rb-pmw-wes@example.com","dnc":"Yes"}]'::jsonb); update public.crm_contacts set lockedon_client_id = null where id = c4; update public.lockedon_records set state = 'matched', contact_id = c4, fields = '{}' where kind = 'client' and lockedon_id = 'RBWC43';
    perform pg_temp.rb_feed('{"id":"RBWC43","name":"Wes Rbwthirtyfive","email":"rb-pmw-wes@example.com"}');
    out := out || 'L6. somebody else''s mark does not go on who had that LockedOn number before: ' || pg_temp.rb_ok(pg_temp.rb_p(c4) like 'active%' and public.lockedon_flag('{"client_id":"RBWC43"}') = 'yes') || '; ';
    -- somebody here with no name, and a row about them, by their LockedOn number, that has no name and the email of a mark that has one
    insert into public.crm_contacts (kind, display_name, relationship, lockedon_client_id) values ('person', '', 'lead', 'RBWC44') returning id into c1;
    perform pg_temp.rb_in('[{"n":1,"id":"RBW48","status":"Rb gone","address":"9570 Rbmap Street, Rbvale","name":"Xan Rbwthirtysix","email":"rb-pmw-xan@example.com","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_feed('{"id":"RBWC44","email":"rb-pmw-xan@example.com"}'); select r.id into rid from public.lockedon_records r where r.kind = 'mark' and r.lockedon_id = c1::text and r.state = 'check';
    out := out || 'L7. with no name on either, he is asked if it is them, and they are not marked: ' || pg_temp.rb_ok(rid is not null and pg_temp.rb_p(c1) like 'active opted_out 0 check%') || '; ';
    perform public.agent_lockedon_settle(rid, '{"same":false}'); perform pg_temp.rb_feed('{"id":"RBWC44","email":"rb-pmw-xan@example.com","phone":""}');
    out := out || 'L7. and not again once he has said it is not: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'active unknown%' and not exists (select 1 from public.lockedon_records r where r.kind = 'mark' and r.lockedon_id = c1::text)) || '; ';
    -- two marks with one phone, both in their name, and he has taken the phone off them since
    perform pg_temp.rb_in('[{"n":1,"id":"RBW49","status":"Rb gone","address":"9571 Rbmap Street, Rbvale","name":"Yan Rbwthirtyseven","phone":"021 000 0712","dnc":"Yes"}]'::jsonb); c2 := pg_temp.rb_lead('9572 Rbmap Street, Rbvale', 'Yan Rbwthirtyseven', null, '021 000 0712');
    perform pg_temp.rb_feed('{"id":"RBWC45","name":"Yan Rbwthirtyseven","phone":"021 000 0712","dnc":true}'); delete from public.crm_contact_methods where contact_id = c2; perform public.agent_lockedon_lift(c2);
    out := out || 'L8. taken off, neither puts it back by the phone he has taken off them: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Yan Rbwthirtyseven","phone":"021 000 0712"}') is distinct from 'yes') || '; ';
    -- a row with no mark, in another name, that he says is somebody marked: the other name is not a marked one
    c3 := pg_temp.rb_lead('9573 Rbmap Street, Rbvale', 'Zed Rbwthirtyeight', 'rb-pmw-zed@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC46","name":"Zed Rbwthirtyeight","email":"rb-pmw-zed@example.com","dnc":true}');
    perform pg_temp.rb_feed('{"id":"RBWC47","name":"Abe Rbwthirtynine","email":"rb-pmw-zed@example.com","phone":"021 000 0713"}'); select r.id into rid from public.lockedon_records r where r.kind = 'client' and r.lockedon_id = 'RBWC47'; perform public.agent_lockedon_settle(rid, jsonb_build_object('person', c3)); x := pg_temp.rb_p(c3); perform public.agent_lockedon_lift(c3);
    out := out || 'L9. taken off, the other name is not left marked: ' || pg_temp.rb_ok(x like 'do_not_contact%' and public.lockedon_flag('{"name":"Abe Rbwthirtynine","email":"rb-pmw-zed@example.com","phone":"021 000 0713"}') is null) || '; ';
    -- a phone held for somebody else's mark first, that he then says is him too, and changes since
    perform pg_temp.rb_in('[{"n":1,"id":"RBW50","status":"Rb gone","address":"9574 Rbmap Street, Rbvale","name":"Bea Rbwforty","phone":"021 000 0714","dnc":"Yes"}]'::jsonb); c4 := pg_temp.rb_lead('9575 Rbmap Street, Rbvale', 'Cam Rbwfortyone', null, '021 000 0714');
    perform pg_temp.rb_feed('{"id":"RBWC48","name":"Cam Rbwfortyone","phone":"021 000 0714"}'); select r.id into rid from public.lockedon_records r where r.kind = 'mark' and r.lockedon_id = c4::text and r.state = 'check'; perform public.agent_lockedon_settle(rid, '{"same":true}'); delete from public.crm_contact_methods where contact_id = c4; perform public.agent_lockedon_lift(c4);
    out := out || 'L10. a phone he has changed since, kept for somebody else first, does not put it back, and the other''s stays: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cam Rbwfortyone","phone":"021 000 0714"}') is distinct from 'yes' and public.lockedon_flag('{"name":"Bea Rbwforty","phone":"021 000 0714"}') = 'yes') || '; ';
    -- one mark that is also somebody else's stays theirs, and is not put back on the one it was taken off, until LockedOn marks that one again
    c5 := pg_temp.rb_lead('9576 Rbmap Street, Rbvale', 'Benjamin Rbwfortytwo', 'rbw-ben42@example.com', null); c4 := pg_temp.rb_lead('9577 Rbmap Street, Rbvale', 'Ben Rbwfortytwo', null, null);
    perform pg_temp.rb_feed('{"id":"RBWC51","name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com","dnc":"Yes"}'); perform public.lockedon_person_fill(c4, '{"name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com"}'); x := (select k.status from public.crm_contacts k where k.id = c4); perform public.agent_lockedon_lift(c4);
    out := out || 'L11. one mark on two records, taken off one: the other keeps it, and the same row does not put it back: ' || pg_temp.rb_ok(x = 'do_not_contact' and public.lockedon_marked_by(c5) and public.lockedon_would('{"name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com"}', c4) is null and public.lockedon_would('{"name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com","dnc":"Yes"}', c4) = 'yes' and public.lockedon_flag('{"name":"Benjamin Rbwfortytwo","email":"rbw-ben42@example.com"}') = 'yes') || '; ';
    c4 := pg_temp.rb_lead('9578 Rbmap Street, Rbvale', 'Dee Rbwfortythree', null, '021 000 0743'); perform pg_temp.rb_feed('{"id":"RBWC52","name":"Dee Rbwfortythree","phone":"021 000 0743"}');
    perform pg_temp.rb_feed('{"id":"RBWC52","name":"Moana Rbwfortyfour","email":"rbw-moana44@example.com","dnc":"Yes"}'); select r.id into rid from public.lockedon_records r where r.kind = 'client' and r.lockedon_id = 'RBWC52' and r.state = 'check'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW53","status":"Rb gone","address":"9579 Rbmap Street, Rbvale","name":"Dee Rbwfortythree","phone":"021 000 0743","client_id":"RBWC52","dnc":"Yes"}]'::jsonb); x := (select k.status from public.crm_contacts k where k.id = c4); perform public.agent_lockedon_lift(c4);
    out := out || 'L12. a LockedOn number that also has a mark for somebody else he left out does not put it back: ' || pg_temp.rb_ok(x = 'do_not_contact' and rid is not null and public.lockedon_would('{"email":"rbw-dee43@example.com","client_id":"RBWC52"}', c4) is null and public.lockedon_flag('{"name":"Moana Rbwfortyfour","email":"rbw-moana44@example.com"}') = 'yes') || '; ';
    perform pg_temp.rb_feed('{"id":"RBWC52","name":"Dee Rbwfortythree","phone":"021 000 0743"}');
    out := out || 'L12. nor does a later message on that number that says nothing of a mark: ' || pg_temp.rb_ok((select k.status from public.crm_contacts k where k.id = c4) = 'active' and public.lockedon_flag('{"name":"Moana Rbwfortyfour","email":"rbw-moana44@example.com"}') = 'yes') || '; ';
    perform pg_temp.rb_feed('{"id":"RBWC54","name":"Zac Rbwfortyfive","phone":"021 000 0745","dnc":"Yes"}'); perform pg_temp.rb_feed('{"id":"RBWC54","name":"Ana Rbwfortysix","email":"rbw-ana46@example.com","phone":"021 000 0746","dnc":"Yes"}');
    c4 := pg_temp.rb_lead('9580 Rbmap Street, Rbvale', 'Ana Rbwfortysix', 'rbw-ana46@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC55","name":"Ana Rbwfortysix","email":"rbw-ana46@example.com"}'); x := (select k.status from public.crm_contacts k where k.id = c4); perform public.agent_lockedon_lift(c4);
    out := out || 'L13. a phone her mark came with goes with it, though LockedOn had used the number on that mark for another: ' || pg_temp.rb_ok(x = 'do_not_contact' and public.lockedon_flag('{"name":"Ana Rbwfortysix","phone":"021 000 0746"}') is null and public.lockedon_flag('{"name":"Zac Rbwfortyfive","phone":"021 000 0745"}') = 'yes') || '; ';
    -- a LockedOn number that waited with a marked person, and is another's now
    c4 := pg_temp.rb_lead('9581 Rbmap Street, Rbvale', 'Ana Rbwfortyseven', 'rbw-ana47@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC57","name":"Ana Rbwfortyseven","email":"rbw-ana47@example.com","dnc":"Yes"}'); update public.crm_contacts set archived_at = now(), archived_by = 'rb' where id = c4;
    perform pg_temp.rb_feed('{"id":"RBWC56","name":"Ana Rbwfortyseven","email":"rbw-ana47@example.com"}'); ok := exists (select 1 from public.lockedon_records r where r.kind = 'client' and r.lockedon_id = 'RBWC56' and r.fields->>'dnc' = 'true');
    c5 := pg_temp.rb_lead('9582 Rbmap Street, Rbvale', 'Cal Rbwfortyeight', 'rbw-cal48@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC56","name":"Cal Rbwfortyeight","email":"rbw-cal48@example.com"}'); x := (select k.status from public.crm_contacts k where k.id = c5);
    out := out || 'L14. a number a marked person had, that is somebody of another name here now: not marked, and the mark is still theirs: ' || pg_temp.rb_ok(ok and x = 'active' and public.lockedon_marked_by(c4) and public.lockedon_flag('{"name":"Ana Rbwfortyseven","email":"rbw-ana47@example.com"}') = 'yes') || '; ';
    -- a LockedOn number one person here has, that a marked row under another name gives now
    c4 := pg_temp.rb_lead('9583 Rbmap Street, Rbvale', 'Ben Rbwfortynine', 'rbw-ben49@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC58","name":"Ben Rbwfortynine","email":"rbw-ben49@example.com"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW59","status":"Rb gone","address":"9584 Rbmap Street, Rbvale","name":"Eve Rbwfifty","email":"rbw-eve50@example.com","client_id":"RBWC58","dnc":"Yes"}]'::jsonb);
    out := out || 'L15. a marked row under another name, with the LockedOn number of somebody here: not put on them, and the mark is kept: ' || pg_temp.rb_ok((select k.status from public.crm_contacts k where k.id = c4) = 'active' and public.lockedon_flag('{"name":"Eve Rbwfifty","email":"rbw-eve50@example.com"}') = 'yes') || '; ';
    -- a mark that came with nobody's name, on a home somebody is named on later
    perform pg_temp.rb_in('[{"n":1,"id":"RBW60","status":"Rb odd word","address":"9585 Rbmap Street, Rbvale","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9586 Rbmap Street, Rbvale', 'Hana Rbwfiftyone', 'rbw-hana51@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW60","status":"Rb odd word","address":"9585 Rbmap Street, Rbvale","email":"rbw-hana51@example.com"}]'::jsonb);
    select r.id into rid from public.lockedon_records r where r.kind = 'property' and r.lockedon_id = 'RBW60' and r.fields->>'dnc' is distinct from 'true';
    out := out || 'L16. a mark with nobody''s name is not passed on to whoever that home gives an email for later: ' || pg_temp.rb_ok(rid is not null and (select k.status from public.crm_contacts k where k.id = c4) = 'active' and public.lockedon_flag('{"name":"Hana Rbwfiftyone","email":"rbw-hana51@example.com"}') is null) || '; ';
    -- a LockedOn number held for one person, that two more names come with after
    perform pg_temp.rb_in('[{"n":1,"id":"RBW61","status":"Rb gone","address":"9587 Rbmap Street, Rbvale","name":"Eve Rbwfiftytwo","client_id":"RBWC61","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9588 Rbmap Street, Rbvale', 'Ana Rbwfiftythree', 'rbw-ana53@example.com', null);
    perform pg_temp.rb_feed('{"id":"RBWC61","name":"Ana and Ben Rbwfiftythree","email":"rbw-ana53@example.com"}'); ok := exists (select 1 from public.lockedon_records r where r.lockedon_id = 'RBWC61' and r.state = 'check' and r.fields->>'dnc' = 'true');
    perform pg_temp.rb_feed('{"id":"RBWC61","name":"Cal Rbwfiftyfour"}');
    out := out || 'L17. a mark held by the LockedOn number alone stays there when two other names have come with the number: ' || pg_temp.rb_ok(ok and public.lockedon_flag('{"name":"Eve Rbwfiftytwo","client_id":"RBWC61"}') = 'yes') || '; ';
    -- (and when one of those names is left out, and their own mark is taken off)
    c4 := pg_temp.rb_lead('9589 Rbmap Street, Rbvale', 'Eve Rbwfiftyfive', 'rbw-eve55@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC63","name":"Eve Rbwfiftyfive","email":"rbw-eve55@example.com","dnc":"Yes"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW62","status":"Rb gone","address":"9590 Rbmap Street, Rbvale","name":"Cal Rbwfiftysix","client_id":"RBWC62","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_feed('{"id":"RBWC62","name":"Eve Rbwfiftyfive","email":"rbw-eve55@example.com"}'); select r.id into rid from public.lockedon_records r where r.lockedon_id = 'RBWC62' and r.state = 'check'; ok := rid is not null;
    begin perform public.agent_lockedon_settle(rid, '{"out":true}'); perform public.agent_lockedon_lift(c4); x := (public.lockedon_flag('{"name":"Cal Rbwfiftysix","client_id":"RBWC62"}') = 'yes' and public.lockedon_would('{"name":"Eve Rbwfiftyfive","email":"rbw-eve55@example.com"}', c4) is null)::text; raise exception 'RBUNDO'; exception when others then if sqlerrm <> 'RBUNDO' then x := sqlerrm; end if; end;
    n := (select count(*) from public.lockedon_waiting(c4)); perform public.agent_lockedon_lift(c4, n);
    out := out || 'L18. a mark held by the LockedOn number alone stays when a marked person came with that number after, and theirs is taken off: ' || pg_temp.rb_ok(ok and x = 'true') || '; ';
    out := out || 'L18. and the same while that row waits: ' || pg_temp.rb_ok(n = 1 and public.lockedon_flag('{"name":"Cal Rbwfiftysix","client_id":"RBWC62"}') = 'yes' and public.lockedon_would('{"name":"Eve Rbwfiftyfive","email":"rbw-eve55@example.com"}', c4) is null and not exists (select 1 from public.lockedon_waiting(c4))) || '; ';
    -- a row with nothing but a name, that he has said is somebody and that still waits for another answer
    c5 := pg_temp.rb_lead('9591 Rbmap Street, Rbvale', 'Kim Rbwfiftyseven', null, null); c4 := pg_temp.rb_lead('9592 Rbmap Street, Rbvale', 'Lou Rbwfiftyeight', null, null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW63","status":"Rb prospect","address":"9591 Rbmap Street, Rbvale","name":"Lou Rbwfiftyeight","dnc":"Yes"}]'::jsonb); select r.id into rid from public.lockedon_records r where r.lockedon_id = 'RBW63' and r.state = 'check';
    perform public.agent_lockedon_settle(rid, jsonb_build_object('mark', jsonb_build_array(c4))); perform pg_temp.rb_in('[{"n":1,"id":"RBW63","status":"Rb prospect","address":"9591 Rbmap Street, Rbvale","name":"Lou Rbwfiftyeight","dnc":"Yes"}]'::jsonb);
    x := public.agent_lockedon_mark(c4)->>'waits'; begin perform public.agent_lockedon_lift(c4); ok := false; exception when others then ok := sqlerrm like 'What waits%'; end; perform public.agent_lockedon_lift(c4, 1);
    out := out || 'L19. a row that waits, and that he has said is them, is told of before he takes the mark off: ' || pg_temp.rb_ok(ok and x like '%Lou Rbwfiftyeight%' and not exists (select 1 from public.lockedon_records r where r.id = rid and r.fields->>'dnc' = 'true')) || '; ';
    -- a number held for one person, that LockedOn gives later with a marked person's email and no name
    perform pg_temp.rb_in('[{"n":1,"id":"RBW70","status":"Rb gone","address":"9593 Rbmap Street, Rbvale","name":"Cal Rbwfiftynine","client_id":"RBWC70","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9594 Rbmap Street, Rbvale', 'Ana Rbwsixty', 'rbw-ana60@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC71","name":"Ana Rbwsixty","email":"rbw-ana60@example.com","dnc":"Yes"}');
    perform pg_temp.rb_feed('{"id":"RBWC71","name":"Ana Rbwsixty","email":"rbw-ana60b@example.com"}'); perform pg_temp.rb_feed('{"id":"RBWC70","email":"rbw-ana60b@example.com"}'); perform public.agent_lockedon_lift(c4, (select count(*)::int from public.lockedon_waiting(c4)));
    out := out || 'L20. a number held for somebody else, that came with a marked person''s email once, stays held when theirs is taken off: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cal Rbwfiftynine","client_id":"RBWC70"}') = 'yes' and public.lockedon_would('{"name":"Ana Rbwsixty","email":"rbw-ana60@example.com"}', c4) is null) || '; ';
    -- somebody here with no name, marked by a phone that another mark came with too
    perform pg_temp.rb_in('[{"n":1,"id":"RBW72","status":"Rb gone","address":"9595 Rbmap Street, Rbvale","name":"Ben Rbwsixtyone","phone":"021 000 0761","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW73","status":"Rb prospect","address":"9596 Rbmap Street, Rbvale","email":"rbw-ana61@example.com","client_id":"RBWC73"}]'::jsonb); c4 := pg_temp.rb_at('9596 Rbmap Street, Rbvale');
    perform pg_temp.rb_in('[{"n":1,"id":"RBW74","status":"Rb gone","address":"9597 Rbmap Street, Rbvale","name":"Ana Rbwsixtyone","phone":"021 000 0761","client_id":"RBWC73","dnc":"Yes"}]'::jsonb); x := (select k.status from public.crm_contacts k where k.id = c4);
    perform public.agent_lockedon_lift(c4, (select count(*)::int from public.lockedon_waiting(c4)));
    out := out || 'L21. a mark taken off somebody with no name leaves another name''s mark on that phone: ' || pg_temp.rb_ok(x = 'do_not_contact' and public.lockedon_flag('{"name":"Ben Rbwsixtyone","phone":"021 000 0761"}') = 'yes') || '; ';
    -- a marked couple waits on a number LockedOn then gives for somebody else it marks too
    c4 := pg_temp.rb_lead('9598 Rbmap Street, Rbvale', 'Ana Rbwsixtytwo', 'rbw-ana62@example.com', null); perform pg_temp.rb_feed('{"id":"RBWC75","name":"Ana and Ben Rbwsixtytwo","email":"rbw-ana62@example.com","phone":"021 000 0762","dnc":"Yes"}');
    ok := exists (select 1 from public.lockedon_records r where r.lockedon_id = 'RBWC75' and r.state = 'check'); perform pg_temp.rb_feed('{"id":"RBWC75","name":"Cal Rbwsixtythree","email":"rbw-cal63@example.com","dnc":"Yes"}');
    out := out || 'L22. a couple''s mark that waited on a number is not written over by another marked name on it: ' || pg_temp.rb_ok(ok and exists (select 1 from public.lockedon_records r where r.state = 'check' and r.fields->>'dnc' = 'true' and r.fields->>'name' = 'Ana and Ben Rbwsixtytwo') and public.lockedon_flag('{"name":"Cal Rbwsixtythree","email":"rbw-cal63@example.com"}') = 'yes') || '; ';
    -- a number marked for one person, that comes with another's name and a mark, and that one is marked and lifted
    perform pg_temp.rb_in('[{"n":1,"id":"RBW76","status":"Rb gone","address":"9599 Rbmap Street, Rbvale","name":"Cal Rbwsixtyfour","client_id":"RBWC76","dnc":"Yes"}]'::jsonb);
    c4 := pg_temp.rb_lead('9600 Rbmap Street, Rbvale', 'Dee Rbwsixtyfive', 'rbw-dee65@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBW77","status":"Rb gone","address":"9601 Rbmap Street, Rbvale","name":"Dee Rbwsixtyfive","email":"rbw-dee65@example.com","client_id":"RBWC76","dnc":"Yes"}]'::jsonb);
    x := (select k.status from public.crm_contacts k where k.id = c4); if x = 'do_not_contact' then perform public.agent_lockedon_lift(c4, (select count(*)::int from public.lockedon_waiting(c4))); end if;
    out := out || 'L23. a mark taken off somebody whom a LockedOn number came to later stays on that number for the one it was given for: ' || pg_temp.rb_ok(x = 'do_not_contact' and public.lockedon_flag('{"name":"Cal Rbwsixtyfour","client_id":"RBWC76"}') = 'yes' and public.lockedon_would('{"name":"Dee Rbwsixtyfive","email":"rbw-dee65@example.com","client_id":"RBWC76"}', c4) is null) || '; ';
    -- a marked row that waits, and an older one of the same person with a LockedOn number as well
    perform pg_temp.rb_in('[{"n":1,"id":"RBW80","status":"Rb odd word","address":"9602 Rbmap Street, Rbvale","name":"Cal Rbwsixtysix","dnc":"Yes"}]'::jsonb);
    j := public.agent_lockedon_check('{"said_at":"2020-01-01T00:00:00Z","words":{},"rows":[{"n":1,"id":"RBW80","status":"Rb odd word","address":"9602 Rbmap Street, Rbvale","name":"Cal Rbwsixtysix","client_id":"RBWC80","dnc":"Yes"}]}'::jsonb);
    perform public.agent_lockedon_import(jsonb_build_object('mark', j->>'mark') || '{"said_at":"2020-01-01T00:00:00Z","words":{},"rows":[{"n":1,"id":"RBW80","status":"Rb odd word","address":"9602 Rbmap Street, Rbvale","name":"Cal Rbwsixtysix","client_id":"RBWC80","dnc":"Yes"}]}'::jsonb);
    out := out || 'L24. the same marked name again, older, with a LockedOn number: the number is held too: ' || pg_temp.rb_ok(public.lockedon_flag('{"client_id":"RBWC80"}') = 'yes') || '; ';
    -- a marked question that waits, and the same number again with less, or with another phone
    c4 := pg_temp.rb_lead('9603 Rbmap Street, Rbvale', 'Cal Rbwsixtyseven', null, null); perform pg_temp.rb_feed('{"id":"RBWC81","name":"Cal Rbwsixtyseven","phone":"021 000 0767","dnc":"Yes"}'); ok := exists (select 1 from public.lockedon_records r where r.lockedon_id = 'RBWC81' and r.state = 'check');
    perform pg_temp.rb_feed('{"id":"RBWC81","name":"Cal Rbwsixtyseven"}'); x := public.lockedon_flag('{"name":"Cal Rbwsixtyseven","phone":"021 000 0767"}'); perform pg_temp.rb_feed('{"id":"RBWC81","name":"Cal Rbwsixtyseven","phone":"021 000 0768"}');
    out := out || 'L25. a marked question keeps the phone it had, when LockedOn says less or another: ' || pg_temp.rb_ok(ok and x = 'yes' and public.lockedon_flag('{"name":"Cal Rbwsixtyseven","phone":"021 000 0767"}') = 'yes' and public.lockedon_flag('{"name":"Cal Rbwsixtyseven","phone":"021 000 0768"}') = 'yes') || '; ';
    -- a marked person joined to one of another name, and the mark taken off the one kept
    c5 := pg_temp.rb_lead('9605 Rbmap Street, Rbvale', 'Dee Rbwsixtynine', 'rbw-dee69@example.com', '021 000 0769'); c4 := pg_temp.rb_lead('9604 Rbmap Street, Rbvale', 'Eve Rbwsixtyeight', 'rbw-dee69@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW82","status":"Rb gone","address":"9606 Rbmap Street, Rbvale","name":"Dee Rbwsixtynine","phone":"021 000 0769","dnc":"Yes"}]'::jsonb); x := (select k.status from public.crm_contacts k where k.id = c5);
    j := public.agent_double_get('person', c4, c5); j := public.agent_person_double_join(c4, c5, j->>'seen'); ok := j->>'state' = 'joined' and public.lockedon_marked_by(c4); perform public.agent_lockedon_lift(c4, (select count(*)::int from public.lockedon_waiting(c4)));
    out := out || 'L26. a mark that came to them with a joined record goes, in that record''s name too, when he takes it off: ' || pg_temp.rb_ok(ok and x = 'do_not_contact' and public.lockedon_flag('{"name":"Dee Rbwsixtynine","phone":"021 000 0769"}') is null) || '; ';
    -- somebody with no name here, a waiting row with their LockedOn number that says the same and gives a phone kept for a couple, and the mark taken off both
    perform pg_temp.rb_feed('{"id":"RBWC83","name":"Fay and Gus Rbwseventy","phone":"021 000 0770","dnc":"Yes"}');
    c5 := pg_temp.rb_lead('9608 Rbmap Street, Rbvale', 'Hal Rbwseventyone', null, null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW84","status":"Rb prospect","address":"9608 Rbmap Street, Rbvale","name":"Fay Rbwseventy","phone":"021 000 0770","client_id":"RBWC84","dnc":"Yes"}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW83","status":"Rb prospect","address":"9607 Rbmap Street, Rbvale","email":"rbw-fay70@example.com","client_id":"RBWC84"}]'::jsonb);
    c4 := (select k.id from public.crm_contacts k where k.lockedon_client_id = 'RBWC84'); n := (select count(*) from public.lockedon_waiting(c4)); ok := public.lockedon_marked_by(c4) and n = 1; perform public.agent_lockedon_lift(c4, n);
    perform pg_temp.rb_in('[{"n":1,"id":"RBW84","status":"Rb prospect","address":"9608 Rbmap Street, Rbvale","name":"Fay Rbwseventy","phone":"021 000 0770","client_id":"RBWC84"}]'::jsonb);
    out := out || 'L27. taken off them and a row that waited, it stays off by the phone that row gave, kept for a couple: ' || pg_temp.rb_ok(ok and not public.lockedon_marked_by(c4) and public.lockedon_flag('{"name":"Gus Rbwseventy","phone":"021 000 0770"}') = 'yes') || '; ';
  exception when others then out := out || 'ALL A MARK IS HELD BY WENT WRONG (' || sqlerrm || '); '; end;

  -- ── one marked row, more than one person or more than one way (the fifth review) ──
  begin
    -- M1. the row's email is on one record and its phone on another, and both have the name
    c1 := pg_temp.rb_lead('9701 Rbmap Street, Rbvale', 'Ana Rbxone', 'rbx-ana1@example.com', null); c2 := pg_temp.rb_lead('9702 Rbmap Street, Rbvale', 'Ana Rbxone', null, '021 000 1701');
    j := pg_temp.rb_in('[{"n":1,"id":"RBX1","status":"Rb gone","address":"9703 Rbmap Street, Rbvale","name":"Ana Rbxone","email":"rbx-ana1@example.com","phone":"021 000 1701","dnc":"Yes"}]'::jsonb);
    out := out || 'M1. two records of one name, one with the email and one with the phone, are both marked: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    out := out || 'M1. and the answer says both: ' || pg_temp.rb_ok(j->'rows'->0->'marked' = '["Ana Rbxone","Ana Rbxone"]'::jsonb and j->'marks'->>'carried' = '1') || '; ';
    -- only one of the names fits: the other is asked about
    c1 := pg_temp.rb_lead('9704 Rbmap Street, Rbvale', 'Ana Rbxtwo', 'rbx-ana2@example.com', null); c2 := pg_temp.rb_lead('9705 Rbmap Street, Rbvale', 'Ben Rbxthree', null, '021 000 1702');
    j2 := public.agent_lockedon_check(jsonb_build_object('said_at', now()) || '{"words":{"rb gone":"out"},"rows":[{"n":1,"id":"RBX2","status":"Rb gone","address":"9706 Rbmap Street, Rbvale","name":"Ana Rbxtwo","email":"rbx-ana2@example.com","phone":"021 000 1702","dnc":"Yes"}]}'::jsonb);
    j := pg_temp.rb_in('[{"n":1,"id":"RBX2","status":"Rb gone","address":"9706 Rbmap Street, Rbvale","name":"Ana Rbxtwo","email":"rbx-ana2@example.com","phone":"021 000 1702","dnc":"Yes"}]'::jsonb);
    out := out || 'M1. when only one of the names fits, that one is marked and the other is asked about: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c2) = 'active opted_out 0 check') || '; ';
    out := out || 'M1. and the check list and the answer both name them: ' || pg_temp.rb_ok(j->'rows'->0->'asking' = '["Ben Rbxthree"]'::jsonb and j2->'rows'->0->'asking' = '["Ben Rbxthree"]'::jsonb) || '; ';
    -- and not them, said once, is not asked again
    select q.id into rid from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = c2::text; perform public.agent_lockedon_settle(rid, '{"same":false}');
    j := pg_temp.rb_in('[{"n":1,"id":"RBX2","status":"Rb gone","address":"9706 Rbmap Street, Rbvale","name":"Ana Rbxtwo","email":"rbx-ana2@example.com","phone":"021 000 1702","dnc":"Yes"}]'::jsonb);
    out := out || 'M1. and once he has said it is not them, the same row does not ask again: ' || pg_temp.rb_ok((select k.status = 'active' and k.marketing_consent is distinct from 'opted_out' from public.crm_contacts k where k.id = c2) and not exists (select 1 from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = c2::text and q.state <> 'out') and pg_temp.rb_p(c1) like 'do_not_contact%') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M2. a marked row with more than one number, or more than one email
    c1 := pg_temp.rb_lead('9707 Rbmap Street, Rbvale', 'Cal Rbxfour', null, '03 000 1703');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX3","status":"Rb gone","address":"9708 Rbmap Street, Rbvale","name":"Cal Rbxfour","phone":"021 000 1703","more":{"phone":["03 000 1703","021 000 1704"],"email":["rbx-cal4@example.com"]},"dnc":"Yes"}]'::jsonb);
    out := out || 'M2. a marked row finds the person here by its second number: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched') || '; ';
    out := out || 'M2. and every number and email in it is held: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Cal Rbxfour","phone":"021 000 1703"}') = 'yes' and public.lockedon_flag('{"name":"Cal Rbxfour","phone":"+64 21 000 1704"}') = 'yes' and public.lockedon_flag('{"name":"Cal Rbxfour","email":"RBX-cal4@example.com"}') = 'yes') || '; ';
    perform pg_temp.rb_in('[{"n":1,"id":"RBX4","status":"Rb gone","address":"9709 Rbmap Street, Rbvale","name":"Dee Rbxfive","phone":"021 000 1705","more":{"phone":["03 000 1705"]},"dnc":"Yes"},{"n":2,"id":"RBX4b","status":"Rb gone","address":"9732 Rbmap Street, Rbvale","name":"Dee Rbxfivea","phone":"03 000 1715","dnc":"Yes"}]'::jsonb);
    out := out || 'M2. nobody here yet: they come in marked by the second number alone: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBX5","address":"9710 Rbmap Street, Rbvale","name":"Dee Rbxfive","phone":"03 000 1705"}') = 'do_not_contact opted_out') || '; ';
    out := out || 'M2. and a row with no mark whose second number is held comes in marked too: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBX6","address":"9711 Rbmap Street, Rbvale","name":"Dee Rbxfivea","phone":"021 000 1799","more":{"phone":["03 000 1715"]}}') = 'do_not_contact opted_out') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- an email of the message that an older one has more of than the row that waits
    c1 := pg_temp.rb_lead('9712 Rbmap Street, Rbvale', 'Eve Rbxsix', null, null); perform pg_temp.rb_feed('{"id":"RBXC6","name":"Eve Rbxsix","phone":"021 000 1706"}'); 
    perform pg_temp.rb_feed('{"id":"RBXC6","name":"Eve Rbxsix","email":"rbx-eve6@example.com","dnc":"Yes","said_at":"2020-01-01T00:00:00Z"}');
    out := out || 'M2. an older message with a mark, for a row that waits, is held by the email only it gave: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Eve Rbxsix","email":"rbx-eve6@example.com"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M4. LockedOn gives a number to somebody else
    perform pg_temp.rb_in('[{"n":1,"id":"RBX10","status":"Rb gone","address":"9713 Rbmap Street, Rbvale","name":"Fay Rbxseven","email":"rbx-fay7@example.com","client_id":"RBXC10","dnc":"Yes"}]'::jsonb);
    out := out || 'M4. a marked LockedOn number under another name asks, and under a name that fits is a mark: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Gus Rbxeight","client_id":"RBXC10"}') = 'ask' and public.lockedon_flag('{"name":"Fay Rbxseven","client_id":"RBXC10"}') = 'yes') || '; ';
    out := out || 'M4. somebody else brought in with it is asked about, not marked: ' || pg_temp.rb_ok(pg_temp.rb_who('{"id":"RBX11","address":"9714 Rbmap Street, Rbvale","name":"Gus Rbxeight","email":"rbx-gus8@example.com","client_id":"RBXC10"}') = 'active opted_out' and pg_temp.rb_p(pg_temp.rb_at('9714 Rbmap Street, Rbvale')) = 'active opted_out 0 check') || '; ';
    out := out || 'M4. To check says it is the LockedOn number: ' || pg_temp.rb_ok((select q.reason from public.lockedon_records q where q.kind = 'mark' and q.lockedon_id = pg_temp.rb_at('9714 Rbmap Street, Rbvale')::text) like '%same LockedOn number, under another name') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- the property road: a couple's mark waits on a LockedOn number, and a home's row gives that number for somebody else it marks
    c1 := pg_temp.rb_lead('9715 Rbmap Street, Rbvale', 'Hal Rbxnine', 'rbx-hal9@example.com', null); perform pg_temp.rb_feed('{"id":"RBXC12","name":"Hal and Gil Rbxnine","email":"rbx-hal9@example.com","phone":"021 000 1709","dnc":"Yes"}'); ok := exists (select 1 from public.lockedon_records q where q.lockedon_id = 'RBXC12' and q.state = 'check');
    c2 := pg_temp.rb_lead('9716 Rbmap Street, Rbvale', 'Ivy Rbxten', 'rbx-ivy10@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBX12","status":"Rb prospect","address":"9716 Rbmap Street, Rbvale","name":"Ivy Rbxten","email":"rbx-ivy10@example.com","client_id":"RBXC12","dnc":"Yes"}]'::jsonb);
    out := out || 'M4. a couple''s mark that waited on a number is not written over by a home''s row for somebody else on it: ' || pg_temp.rb_ok(ok and pg_temp.rb_p(c2) like 'do_not_contact%' and exists (select 1 from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true' and q.fields->>'name' = 'Hal and Gil Rbxnine') and public.lockedon_flag('{"name":"Gil Rbxnine","phone":"021 000 1709"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- a marked question that waits on a number, and an older file that marks somebody else on it
    c1 := pg_temp.rb_lead('9717 Rbmap Street, Rbvale', 'Jo Rbxeleven', 'rbx-jo11@example.com', null); perform pg_temp.rb_feed('{"id":"RBXC13","name":"Jo and Lee Rbxeleven","email":"rbx-jo11@example.com","phone":"021 000 1711","dnc":"Yes"}'); select q.id into rid from public.lockedon_records q where q.lockedon_id = 'RBXC13' and q.state = 'check';
    c2 := pg_temp.rb_lead('9718 Rbmap Street, Rbvale', 'Kim Rbxtwelve', 'rbx-kim12@example.com', null);
    j2 := '{"said_at":"2020-01-01T00:00:00Z","words":{"rb gone":"out"},"rows":[{"n":1,"id":"RBX13","status":"Rb gone","address":"9718 Rbmap Street, Rbvale","name":"Kim Rbxtwelve","email":"rbx-kim12@example.com","client_id":"RBXC13","dnc":"Yes"}]}'::jsonb; j := public.agent_lockedon_check(j2); perform public.agent_lockedon_import(j2 || jsonb_build_object('mark', j->>'mark'));
    out := out || 'M4. a mark on somebody else with the number does not answer for the ones whose question waits on it: ' || pg_temp.rb_ok(rid is not null and pg_temp.rb_p(c2) like 'do_not_contact%' and exists (select 1 from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true' and q.fields->>'name' = 'Jo and Lee Rbxeleven') and public.lockedon_flag('{"name":"Lee Rbxeleven","phone":"021 000 1711"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a number marked for two people, taken off the one here, and then a row with the number, no name and no mark
    c1 := pg_temp.rb_lead('9732 Rbmap Street, Rbvale', 'Rae Rbxnineteen', null, '021 000 1719');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX60","status":"Rb gone","address":"9733 Rbmap Street, Rbvale","name":"Sid Rbxtwenty","client_id":"RBXC60","dnc":"Yes"}]'::jsonb); perform pg_temp.rb_in('[{"n":1,"id":"RBX61","status":"Rb prospect","address":"9732 Rbmap Street, Rbvale","name":"Rae Rbxnineteen","phone":"021 000 1719","client_id":"RBXC60","dnc":"Yes"}]'::jsonb); x := pg_temp.rb_p(c1);
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    perform pg_temp.rb_feed('{"id":"RBXC60","email":"rbx-rae19@example.com"}'); perform pg_temp.rb_in('[{"n":1,"id":"RBX62","status":"Rb prospect","address":"9734 Rbmap Street, Rbvale","email":"rbx-rae19@example.com","client_id":"RBXC60"}]'::jsonb);
    out := out || 'M4. a mark on that number for somebody else does not come back on the one he took it off: ' || pg_temp.rb_ok(x like 'do_not_contact%' and (select k.status = 'active' and k.lockedon_client_id = 'RBXC60' from public.crm_contacts k where k.id = c1)) || '; ';
    out := out || 'M4. and it still holds for them: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Sid Rbxtwenty","client_id":"RBXC60"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) he left one name's question on a number out, and the same number then comes marked for somebody else, by an email somebody here has
    c1 := pg_temp.rb_lead('9735 Rbmap Street, Rbvale', 'Una Rbxtwentyone', 'rbx-una21@example.com', null); perform pg_temp.rb_feed('{"id":"RBXC61","name":"Vic Rbxtwentytwo","email":"rbx-una21@example.com","dnc":"Yes"}');
    select q.id into rid from public.lockedon_records q where q.lockedon_id = 'RBXC61' and q.state = 'check'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    c2 := pg_temp.rb_lead('9736 Rbmap Street, Rbvale', 'Wes Rbxtwentythree', 'rbx-wes23@example.com', null); perform pg_temp.rb_feed('{"id":"RBXC61","name":"Xan Rbxtwentyfour","email":"rbx-wes23@example.com","dnc":"Yes"}');
    out := out || 'M4. a number left out for one name still asks about a mark for another name on it: ' || pg_temp.rb_ok(rid is not null and exists (select 1 from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true' and q.fields->>'name' = 'Xan Rbxtwentyfour') and public.lockedon_flag('{"name":"Xan Rbxtwentyfour","client_id":"RBXC61"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a marked row with a second number somebody else here has, and he says it is not them: the second number is held as well
    perform pg_temp.rb_in('[{"n":1,"id":"RBX63","status":"Rb a word not chosen","address":"9738 Rbmap Street, Rbvale","name":"Zed Rbxtwentysix","email":"rbx-zed26@example.com","phone":"021 000 1726","client_id":"RBXC63","dnc":"Yes","more":{"phone":["021 000 1725"]}}]'::jsonb);
    c1 := pg_temp.rb_lead('9737 Rbmap Street, Rbvale', 'Yve Rbxtwentyfive', null, '021 000 1725'); select q.id into rid from public.lockedon_records q where q.state = 'check' and q.fields->>'name' = 'Zed Rbxtwentysix'; perform public.agent_lockedon_settle(rid, '{"out":true}');
    perform pg_temp.rb_feed('{"id":"RBXC63","name":"Zed Rbxtwentysix","dnc":"Yes"}');
    out := out || 'M2. a second number of a marked row is held once he says it is not whoever has it here: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Zed Rbxtwentysix","phone":"021 000 1725"}') = 'yes' and pg_temp.rb_p(c1) not like 'do_not_contact%') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a marked row waits because its second number is somebody's here, and the next row with its LockedOn number leaves that number out
    c1 := pg_temp.rb_lead('9739 Rbmap Street, Rbvale', 'Abe Rbxtwentyseven', null, '021 000 1727');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX64","status":"Rb gone","address":"9740 Rbmap Street, Rbvale","name":"Bea Rbxtwentyeight","email":"rbx-bea28@example.com","client_id":"RBXC64","dnc":"Yes","more":{"phone":["021 000 1727"]}}]'::jsonb); ok := exists (select 1 from public.lockedon_records q where q.lockedon_id = 'RBXC64' and q.state = 'check');
    perform pg_temp.rb_feed('{"id":"RBXC64","email":"rbx-bea28@example.com"}');
    out := out || 'M2. a question about a second number is not lost to a later row that leaves the number out: ' || pg_temp.rb_ok(ok and exists (select 1 from public.lockedon_records q where q.lockedon_id = 'RBXC64' and q.state = 'check' and q.asks->0->'options' ? c1::text and q.fields->>'name' = 'Bea Rbxtwentyeight')) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) two marked rows share a second email, one of them with no name: taking the mark off one leaves the other's whole
    perform pg_temp.rb_in('[{"n":1,"id":"RBX65","status":"Rb prospect","address":"9741 Rbmap Street, Rbvale","name":"Cy Rbxtwentynine","email":"rbx-cy29@example.com","client_id":"RBXC65","dnc":"Yes","more":{"email":["rbx-both@example.com"]}}]'::jsonb);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX66","status":"Rb prospect","address":"9742 Rbmap Street, Rbvale","email":"rbx-noname30@example.com","dnc":"Yes","more":{"email":["rbx-both@example.com"]}}]'::jsonb);
    c1 := pg_temp.rb_at('9741 Rbmap Street, Rbvale'); c2 := pg_temp.rb_at('9742 Rbmap Street, Rbvale'); ok := public.lockedon_marks_of(c1) = array['RBXC65']; x := pg_temp.rb_p(c2);
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    out := out || 'M2. a mark with no name on somebody else is not taken off with this one''s, though they share a second email: ' || pg_temp.rb_ok(ok and x like 'do_not_contact%' and pg_temp.rb_p(c2) = x and pg_temp.rb_p(c1) like 'active%' and public.lockedon_flag('{"email":"rbx-both@example.com"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a LockedOn number that was somebody else's too: an email of theirs that also came marked with no name is not this one's
    perform pg_temp.rb_feed('{"id":"RBXC67","name":"Di Rbxthirtyone","email":"rbx-di31@example.com","dnc":"Yes"}'); c1 := pg_temp.rb_lead('9743 Rbmap Street, Rbvale', 'Flo Rbxthirtytwo', 'rbx-flo32@example.com', null);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX67","status":"Rb gone","address":"9744 Rbmap Street, Rbvale","name":"Flo Rbxthirtytwo","email":"rbx-flo32@example.com","client_id":"RBXC67","dnc":"Yes"}]'::jsonb); perform pg_temp.rb_feed('{"id":"RBXC68","email":"rbx-di31@example.com","dnc":"Yes"}'); x := pg_temp.rb_p(c1);
    ok := not public.lockedon_marks_of(c1) @> array['RBXC68']; perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    out := out || 'M4. a mark with no name, on an email of somebody else who had the same LockedOn number, stays when this one''s is taken off: ' || pg_temp.rb_ok(ok and x like 'do_not_contact%' and pg_temp.rb_p(c1) like 'active%' and public.lockedon_flag('{"client_id":"RBXC68"}') = 'yes' and public.lockedon_flag('{"email":"rbx-di31@example.com"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) taken off somebody by one email, and a row with no mark then gives that email and another that is marked under another name
    c1 := pg_temp.rb_lead('9745 Rbmap Street, Rbvale', 'Gil Rbxthirtythree', 'rbx-gil33@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBX69","status":"Rb gone","address":"9746 Rbmap Street, Rbvale","name":"Gil Rbxthirtythree","email":"rbx-gil33@example.com","client_id":"RBXC69","dnc":"Yes"}]'::jsonb);
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1))); insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came) values ('client', 'email:' || public.lockedon_code('rbx-gil33@example.com'), '{"dnc":true,"any":true}', 'epoch', 'out', 'file');
    insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, came) values ('mark', 'not:email:' || public.lockedon_code('rbx-gil33@example.com'), jsonb_build_object('who', jsonb_build_array(c1)), now(), 'out', 'file') on conflict (kind, lockedon_id) do nothing;
    perform pg_temp.rb_feed('{"id":"RBXC70","name":"Hana Rbxthirtyfour","email":"rbx-hana34@example.com","dnc":"Yes"}');
    j := '{"name":"Gil Rbxthirtythree","email":"rbx-gil33@example.com","client_id":"RBXC69","more":{"email":["rbx-hana34@example.com"]}}'::jsonb;
    out := out || 'M4. only a question is left for somebody it was taken off: it is asked, never marked: ' || pg_temp.rb_ok(public.lockedon_flag(j) = 'yes' and public.lockedon_would(j, c1) = 'ask' and public.lockedon_mark(j, null) ? 'off' and pg_temp.rb_p(c1) like 'active%') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a mark for one name on a LockedOn number goes on somebody of another name who has that number, and an Undo then takes them out
    perform pg_temp.rb_in('[{"n":1,"id":"RBX71","status":"Rb prospect","address":"9747 Rbmap Street, Rbvale","name":"Ike Rbxthirtyfive","email":"rbx-ike35@example.com","client_id":"RBXC71","dnc":"Yes"},{"n":2,"id":"RBX72","status":"Rb gone","address":"9748 Rbmap Street, Rbvale","name":"Joy Rbxthirtysix","client_id":"RBXC71","dnc":"Yes"}]'::jsonb);
    c1 := pg_temp.rb_at('9747 Rbmap Street, Rbvale'); ok := pg_temp.rb_p(c1) like 'do_not_contact%'; perform public.agent_lockedon_undo((select r.id from public.lockedon_runs r where r.undone_at is null order by r.n desc limit 1));
    out := out || 'M4. a LockedOn number keeps every name it was marked for, when the person it was on is taken out again: ' || pg_temp.rb_ok(ok and not exists (select 1 from public.crm_contacts c where c.id = c1) and public.lockedon_flag('{"name":"Joy Rbxthirtysix","client_id":"RBXC71"}') = 'yes' and public.lockedon_flag('{"name":"Ike Rbxthirtyfive","client_id":"RBXC71"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) a couple's mark goes on somebody of neither name, by a LockedOn number that is marked and theirs: the couple's names stay on their numbers
    perform pg_temp.rb_in('[{"n":1,"id":"RBX73","status":"Rb prospect","address":"9749 Rbmap Street, Rbvale","name":"Kay Rbxthirtyseven","email":"rbx-kay37@example.com","client_id":"RBXC73","dnc":"Yes"}]'::jsonb); c1 := pg_temp.rb_at('9749 Rbmap Street, Rbvale');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX74","status":"Rb gone","address":"9750 Rbmap Street, Rbvale","name":"Lyn and Max Rbxthirtyeight","phone":"021 000 1738","client_id":"RBXC73","dnc":"Yes","more":{"phone":["021 000 1739"]}}]'::jsonb);
    out := out || 'M4. a couple''s mark that went on somebody of neither name still knows the couple by each number: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) like 'do_not_contact%' and public.lockedon_flag('{"name":"Lyn Rbxthirtyeight","phone":"021 000 1738"}') = 'yes' and public.lockedon_flag('{"name":"Max Rbxthirtyeight","phone":"021 000 1739"}') = 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) taken off one record of somebody, and the email then goes on their other record, by a join; the email is held for somebody with no name
    perform pg_temp.rb_feed('{"id":"RBXC75","email":"rbx-nan42@example.com","dnc":"Yes"}');
    perform pg_temp.rb_in('[{"n":1,"id":"RBX75","status":"Rb prospect","address":"9751 Rbmap Street, Rbvale","email":"rbx-noname41@example.com","dnc":"Yes","more":{"email":["rbx-nan42@example.com"]}}]'::jsonb);
    c1 := pg_temp.rb_lead('9752 Rbmap Street, Rbvale', 'Nan Rbxfortytwo', 'rbx-nan42@example.com', null); x := pg_temp.rb_p(c1); perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    c2 := pg_temp.rb_lead('9753 Rbmap Street, Rbvale', 'Nan Rbxfortytwo', null, null); insert into public.crm_contact_methods (contact_id, kind, value, source) select c2, m.kind, m.value, m.source from public.crm_contact_methods m where m.contact_id = c1;   -- (as a join brings it)
    out := out || 'M7. an email he took the mark off, on one record of somebody, does not mark their other record: ' || pg_temp.rb_ok(x like 'do_not_contact%' and c1 <> c2 and exists (select 1 from public.crm_contact_methods m where m.contact_id = c2) and pg_temp.rb_p(c2) like 'active%') || '; ';
    perform public.lockedon_carry(c1, c2);
    out := out || 'M7. and joined, it stays off the one kept: ' || pg_temp.rb_ok(public.lockedon_would('{"name":"Nan Rbxfortytwo","email":"rbx-nan42@example.com"}', c2) is null) || '; ';
    -- (a mark with only their name, taken off, and a row for two people that he says is them)
    c3 := pg_temp.rb_lead('9754 Rbmap Street, Rbvale', 'Oli Rbxfortythree', 'rbx-oli43@example.com', null); perform public.agent_lockedon_mark(c3);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX76","status":"Rb gone","address":"9755 Rbmap Street, Rbvale","name":"Oli Rbxfortythree","email":"rbx-oli43@example.com","dnc":"Yes"}]'::jsonb); perform public.agent_lockedon_lift(c3, (select count(*)::int from public.lockedon_waiting(c3)));
    perform public.lockedon_mark_own('{"name":"Oli Rbxfortythree"}', now(), 'file', 'held');
    out := out || 'M4. a couple''s row he says is them does not ask again by a name he has taken the mark off: ' || pg_temp.rb_ok(public.lockedon_flag('{"name":"Oli Rbxfortythree"}') = 'ask' and public.lockedon_would('{"name":"Oli and Pat Rbxfortythree","client_id":"RBXC76"}', c3) is null) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- (found by the random test) somebody here with no name, and a number held in a marked person's name: only he can say
    perform pg_temp.rb_feed('{"id":"RBXC77","name":"Quin Rbxfortyfour","phone":"021 000 1744","dnc":"Yes"}'); c1 := pg_temp.rb_lead('9756 Rbmap Street, Rbvale', 'Quin Rbxfortyfour', null, '021 000 1744'); x := pg_temp.rb_p(c1);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX78","status":"Rb prospect","address":"9757 Rbmap Street, Rbvale","email":"rbx-noname45@example.com","client_id":"RBXC78"}]'::jsonb); c2 := pg_temp.rb_at('9757 Rbmap Street, Rbvale');
    out := out || 'M7. a blank name is not a name that fits: ' || pg_temp.rb_ok(x like 'do_not_contact%' and pg_temp.rb_p(c2) like 'active%' and public.lockedon_would('{"phone":"021 000 1744"}', c2) is distinct from 'yes') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M5. a marked person archived and brought back
    c1 := pg_temp.rb_lead('9719 Rbmap Street, Rbvale', 'Lou Rbxthirteen', 'rbx-lou13@example.com', '021 000 1713'); perform public.agent_lockedon_mark(c1);
    perform pg_temp.rb_in('[{"n":1,"id":"RBX20","status":"Rb gone","address":"9720 Rbmap Street, Rbvale","name":"Lou Rbxthirteen","email":"rbx-lou13@example.com","dnc":"Yes"}]'::jsonb); x := pg_temp.rb_p(c1);
    perform public.agent_lead_close((select l.id from public.leads l where l.place = '9719 Rbmap Street, Rbvale'), 'other', ''); perform public.agent_person_archive(c1); perform public.agent_person_restore(c1);
    out := out || 'M5. a marked person brought back from the archive is still do not contact: ' || pg_temp.rb_ok(x = 'do_not_contact opted_out 0 matched' and pg_temp.rb_p(c1) = x and (select k.archived_at is null from public.crm_contacts k where k.id = c1)) || '; ';
    c2 := pg_temp.rb_lead('9721 Rbmap Street, Rbvale', 'Mia Rbxfourteen', 'rbx-mia14@example.com', null); perform public.agent_lead_close((select l.id from public.leads l where l.place = '9721 Rbmap Street, Rbvale'), 'other', ''); perform public.agent_person_archive(c2); perform public.agent_person_restore(c2);
    out := out || 'M5. and anyone else comes back active, as before: ' || pg_temp.rb_ok(pg_temp.rb_p(c2) like 'active %1') || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M6. his Undo of a removed number on a marked person
    c1 := pg_temp.rb_lead('9722 Rbmap Street, Rbvale', 'Ned Rbxfifteen', 'rbx-ned15@example.com', '021 000 1715'); select m.id into rid from public.crm_contact_methods m where m.contact_id = c1 and m.kind <> 'email';
    perform public.agent_contact_method(c1, jsonb_build_object('remove', true, 'id', rid)); select h.id into rid2 from public.crm_contact_changes h where h.contact_id = c1 and h.what = 'method_remove';
    perform pg_temp.rb_in('[{"n":1,"id":"RBX21","status":"Rb gone","address":"9723 Rbmap Street, Rbvale","name":"Ned Rbxfifteen","email":"rbx-ned15@example.com","dnc":"Yes"}]'::jsonb); perform public.agent_person_change_undo(rid2, false);
    out := out || 'M6. a number put back by Undo on a marked person comes back closed: ' || pg_temp.rb_ok((select count(*) = 2 and bool_and(m.opted_out_at is not null) from public.crm_contact_methods m where m.contact_id = c1 and m.kind in ('email', 'mobile', 'phone'))) || '; ';
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    out := out || 'M6. and opens with the rest when he takes the mark off: ' || pg_temp.rb_ok((select bool_and(m.opted_out_at is null) from public.crm_contact_methods m where m.contact_id = c1)) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M7. somebody added by hand, or an email added to them, that a held mark covers
    perform pg_temp.rb_in('[{"n":1,"id":"RBX30","status":"Rb gone","address":"9724 Rbmap Street, Rbvale","name":"Ola Rbxsixteen","email":"rbx-ola16@example.com","phone":"021 000 1716","dnc":"Yes"}]'::jsonb);
    c1 := pg_temp.rb_lead('9725 Rbmap Street, Rbvale', 'Ola Rbxsixteen', 'rbx-ola16@example.com', null); j := public.agent_lockedon_mark(c1);
    out := out || 'M7. somebody he adds with a marked email is added with emails off, and the page can say so: ' || pg_temp.rb_ok(pg_temp.rb_p(c1) = 'do_not_contact opted_out 0 matched' and j->>'on' = 'true') || '; ';
    c2 := pg_temp.rb_lead('9726 Rbmap Street, Rbvale', 'Ola Rbxsixteen', null, null); x := (select k.status from public.crm_contacts k where k.id = c2); perform public.agent_contact_method(c2, '{"kind":"mobile","value":"021 000 1716","got":"given"}'::jsonb);
    out := out || 'M7. and so is a marked phone number he adds to somebody: ' || pg_temp.rb_ok(x = 'active' and pg_temp.rb_p(c2) = 'do_not_contact opted_out 0 matched') || '; ';
    c3 := pg_temp.rb_lead('9727 Rbmap Street, Rbvale', 'Pip Rbxseventeen', 'rbx-ola16@example.com', null);
    out := out || 'M7. the same email under another name is left as he typed it: ' || pg_temp.rb_ok(pg_temp.rb_p(c3) not like 'do_not_contact%') || '; ';
    perform public.agent_lockedon_lift(c1, (select count(*)::int from public.lockedon_waiting(c1)));
    out := out || 'M7. and the mark comes off the same way as any: ' || pg_temp.rb_ok((select k.status = 'active' from public.crm_contacts k where k.id = c1) and (select m.opted_out_at is null from public.crm_contact_methods m where m.contact_id = c1)) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;
  begin
    -- M10. someone he can pick who is marked already
    c1 := pg_temp.rb_lead('9728 Rbmap Street, Rbvale', 'Quin Rbxeighteen', 'rbx-quin18@example.com', null); perform pg_temp.rb_in('[{"n":1,"id":"RBX40","status":"Rb gone","address":"9729 Rbmap Street, Rbvale","name":"Quin Rbxeighteen","email":"rbx-quin18@example.com","dnc":"Yes"}]'::jsonb);
    c2 := pg_temp.rb_lead('9730 Rbmap Street, Rbvale', 'Quin Rbxeighteen', null, null); perform pg_temp.rb_in('[{"n":1,"id":"RBX41","status":"Rb prospect","address":"9731 Rbmap Street, Rbvale","name":"Quin Rbxeighteen"}]'::jsonb);
    select q into j from jsonb_array_elements(public.agent_lockedon()->'checks') q where q->>'lockedon_id' = 'RBX41' or q->'fields'->>'address' = '9731 Rbmap Street, Rbvale';
    out := out || 'M10. a choice in To check says when it is marked already: ' || pg_temp.rb_ok((select bool_or(o->>'id' = c1::text and o->>'on' = 'true') and bool_or(o->>'id' = c2::text and o->>'on' = 'false') from jsonb_array_elements(j->'asks') a, jsonb_array_elements(a->'options') o where a->>'ask' = 'person')) || '; ';
  exception when others then out := out || 'ONE ROW AND MORE THAN ONE PERSON WENT WRONG (' || sqlerrm || '); '; end;

  -- ── signed records ──
  out := out || 'the signing guard is the same: ' || (md5(pg_get_functiondef('public.guard_signed_agreement'::regproc)) = '760e3d102c39745128881f89f0bf8534') || '; ';
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into x from public.signatures q;
  out := out || 'no signature changed: ' || (x = before_->>'signatures') || '; ';

  n := (select count(*) from regexp_matches(out, ': true;', 'g')); 
  raise exception 'ROLLBACK % right, % wrong. %', n, (select count(*) from regexp_matches(out, ': false;', 'g')) + (select count(*) from regexp_matches(out, '(^|; )[A-Z][A-Z ]{8,}', 'g')), out;
end $t$;
