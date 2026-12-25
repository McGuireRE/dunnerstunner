-- 082: The pipeline on a map, suburbs, What's nearby and LockedOn (onboarding/PIPELINE-PLAN.md, part A2). Goes on after 083 and
-- then 081, in that order.
-- Tim's go-ahead to build: his tap, 25 December 2026, 9:56am, "Yes, build all three parts". Written and tested on the local stand-in only
-- (tests/pipeline-map-rollback.js, tests/pipeline-map-race.js, tests/pipeline-map-random.js); NOT applied.
--
-- Additive. No existing trigger, policy, table or stored row is changed, and no existing function but two of 081's, the two steps of "Same person":
--   person_join_carry      replaced: 081's text and one line marked 082. What LockedOn has said of the record put away, and its do-not-contact mark, go
--                          to the one kept.
--   person_join_take       replaced: 081's text and the lines marked 082. LockedOn's rows are taken with the rest, at once and without waiting.
--                          This migration stops by itself, with nothing changed, when either is not as 081 left it.
--   map_points             new: one row per address, keyed by the portal's own address key (map_key), so an address is looked up once.
--                          Filled first from the lookups already in council_lookups (status ok, wkid 4326), and kept up by one new trigger
--                          on that table, which can never stop a lookup being kept. A point put in by hand is never overwritten.
--   lockedon_records       new: one row per LockedOn id and kind (property, client, inspection): the few fields used, when LockedOn said
--                          it, what became of it, and the home, person or lead it belongs to. A name, email and number are kept here only
--                          while a row waits in "To check"; once settled they come off. A do-not-contact mark stays: against their LockedOn id, and
--                          against their email or number (or, with neither, the name), kept only as a code nobody can read back.
--   lockedon_runs          new: one row per file part brought in, with what it made, so each can be taken back out by itself.
--   app_secrets            three rows. lockedon_feed is made here, by the database: the secret the Zaps send. lockedon_codes is too: the key
--                          the codes are made with, never to be changed. map_tiles (the background map's
--                          address and key) is NOT made here: it goes in when the map goes live, and until then the map draws plain.
--   agent_pipeline, agent_map_point, agent_lockedon, agent_lockedon_check, agent_lockedon_import, agent_lockedon_undo,
--   agent_lockedon_settle  new, Tim's (security definer, is_agent first, closed to PUBLIC and anon).
--   lockedon_feed          new: the service role only, called by the edge function lockedon-feed, and only with the right secret.
-- Nothing here sends anything, nothing is written back to LockedOn, and no function a vendor may call returns any of it.
--
-- What a LockedOn row may do: fill a blank, never change a filled value; make a seller lead (never a property file) when the home and the
-- person are both certain; carry a do-not-contact mark across, never lift one (one Tim lifts
-- himself comes back with LockedOn's next message about them: the safe side). Anything else waits in "To check" for Tim's tap. A home that is
-- sold, settled, live, for sale or under offer never makes a lead (lockedon_never), whatever is chosen for its word.
--
-- Locks. Everything that writes LockedOn's rows holds one lock ('lockedon'), so two never run at once. Then, in order: the address locks, the
-- leads already at those homes, the email locks (each set sorted, and each the same locks 059 and 060 take, in the same order), then a
-- person's own rows without waiting (072's contact_take). "Same person" tries for the first of them and never waits for it, holding nothing meanwhile.

-- ── 1. The address key ───────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- The key the matching already uses (sales_prop_key), with one addition: an address with no comma has no sales_prop_key, but it does have
-- the same words, and the portal's own matching (appraisal_addr_match) calls the two the same home. Null with no number or no street.
create function public.map_key(p_address text) returns text language plpgsql immutable set search_path = public as $$
declare p jsonb := public.appraisal_addr_parts(public.sales_addr_fold(p_address));
begin
  if coalesce(p->>'num', '') = '' or coalesce(p->>'street', '') = '' then return null; end if;
  return left((p->>'num') || ' ' || (p->>'toks'), 300);
end $$;
comment on function public.map_key(text) is '082: one home''s key, from the portal''s own address matching: the same words as sales_prop_key, and an address written without a comma has one too.';
-- number and street alone: what a suburb left out or written another way still shares
create function public.map_key_street(p_address text) returns text language plpgsql immutable set search_path = public as $$
declare p jsonb := public.appraisal_addr_parts(public.sales_addr_fold(p_address));
begin
  if coalesce(p->>'num', '') = '' or coalesce(p->>'street', '') = '' then return null; end if;
  return left((p->>'num') || ' ' || (p->>'street'), 300);
end $$;

-- ── 2. Map points ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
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

-- keep one point. A pin put in by hand stays unless this is another by hand; an unsure or empty answer never takes away a point already kept.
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

-- a point is only a home's when what was found has the same house number (013's own reading of an address: "Flat 2, 14" is number 14, and
-- 14A is not 14B). A match on the street, or on the house next door, is one to look at.
create function public.map_same_house(p_asked text, p_matched text) returns boolean language sql immutable set search_path = public as $$
  select coalesce((public.council_addr_key(p_asked)->>'number') = (public.council_addr_key(p_matched)->>'number'), false)
$$;

-- each property lookup kept from now on gives its point: found on the same house number, else one to check. It can never stop the lookup being kept.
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

-- the points already here: the newest good lookup of each address that matched its own house number, else one to check
insert into public.map_points (addr_key, address, state, lon, lat, came_from, matched, looked_at)
select distinct on (q.k) q.k, left(public.lead_addr(q.asked), 300), case when q.same then 'found' else 'check' end, case when q.same then q.x end, case when q.same then q.y end, 'lookup', left(coalesce(q.matched_address, ''), 300), q.created_at
  from (select public.map_key(c.asked) k, c.asked, c.matched_address, c.created_at, c.id, (c.result->'point'->>'x')::double precision x, (c.result->'point'->>'y')::double precision y, public.map_same_house(c.asked, c.matched_address) same
          from public.council_lookups c
         where c.status = 'ok' and c.result->'point'->>'wkid' = '4326' and jsonb_typeof(c.result->'point'->'x') = 'number' and jsonb_typeof(c.result->'point'->'y') = 'number') q
 where q.k is not null and q.x between 165 and 180 and q.y between -48 and -34
 order by q.k, q.same desc, q.created_at desc, q.id;

-- Tim's: what the finder said (the edge function, as him), the one he picked, or a pin he dropped. {address, forget: true} takes the row
-- off, so it is looked for again.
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

-- ── 3. What LockedOn has told the portal ─────────────────────────────────────────────────────────────────────────────────────────────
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
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (kind, lockedon_id)
);
comment on table public.lockedon_records is '082: what LockedOn has told the portal, one row per LockedOn id and kind. fields: the few used; a name, email or number is here only while state is check. A client''s do-not-contact mark (fields.dnc) stays for good, against their LockedOn id, or against email: or phone: and a code (lockedon_code) when nobody here is them. key: and a code stands in for a file with no ids. fields.ak: the address Tim said is this home, though written another way. stage: Tim''s choice for LockedOn''s own status word (lead, appr, list) or out. run_id: the import that first made this row, until Tim settles it.';
create index lockedon_records_lead on public.lockedon_records (lead_id) where lead_id is not null;
create index lockedon_records_property on public.lockedon_records (property_id) where property_id is not null;
create index lockedon_records_contact on public.lockedon_records (contact_id) where contact_id is not null;
create index lockedon_records_run on public.lockedon_records (run_id) where run_id is not null;
create index lockedon_records_check on public.lockedon_records (state) where state = 'check';
create index lockedon_records_left on public.lockedon_records (kind) where fields ? 'by';
create index crm_contacts_lockedon_client on public.crm_contacts (lockedon_client_id) where lockedon_client_id is not null;
alter table public.lockedon_records enable row level security;
create policy "lockedon_records_agent_read" on public.lockedon_records for select to authenticated using (public.is_agent());
revoke all on public.lockedon_records from public, anon, authenticated;
grant select on public.lockedon_records to authenticated;
create trigger touch_lockedon_records before update on public.lockedon_records for each row execute function public.touch_updated();

-- each import, and what it made, for Undo. A later import never writes over an earlier one's.
create table public.lockedon_runs (
  id uuid primary key,
  n bigint generated always as identity,
  at timestamptz not null default now(),
  rows integer not null check (rows > 0),
  leads integer not null default 0 check (leads >= 0),
  made jsonb not null default '[]'::jsonb check (jsonb_typeof(made) = 'array'),
  undone_at timestamptz
);
comment on table public.lockedon_runs is '082: one row per file part brought in from LockedOn. made: for each line that did something, the lead, place and person it made, the blanks it filled as it left them, and the LockedOn row as it was before (no name, email or number: codes only). n: the order they were brought in, for Undo, newest first. Emptied once undone; the row stays, so an earlier import knows that moment was LockedOn''s and not Tim''s.';
alter table public.lockedon_runs enable row level security;
create policy "lockedon_runs_agent_read" on public.lockedon_runs for select to authenticated using (public.is_agent());
revoke all on public.lockedon_runs from public, anon, authenticated;
grant select on public.lockedon_runs to authenticated;

-- A sold, settled or live listing never makes a lead, whatever is chosen for its word. Plain English only: LockedOn's own list of status
-- words is not known, so "not sold", "pre live" and "not yet listed" are read as saying not, and any other word is Tim's to choose.
create function public.lockedon_never(p_status text) returns boolean language sql immutable set search_path = public as $$
  select regexp_replace(lower(coalesce(p_status, '')), '(not yet|not|never|pre)[ -]+(sold|settled|live|on the market|for sale|unconditional)', '', 'g')
    ~ '\m(sold|settled|live|for sale|on the market|under offer|under contract|unconditional|conditional)\M'
$$;
-- one text field of a row: spaces tidied, no control characters, cut to its length
create function public.lockedon_text(r jsonb, k text, n int) returns text language sql immutable set search_path = public as $$
  select left(btrim(regexp_replace(coalesce(case when jsonb_typeof(r->k) in ('string', 'number') then r->>k end, ''), '[[:cntrl:][:space:]]+', ' ', 'g')), n)
$$;
-- a do-not-contact field: anything written there is a mark unless it is a plain no. LockedOn's words for it are not known, so "Yes - do not
-- contact", "Unsubscribed", a tick or a date all count; blank, a dash, no, n, false, f and 0 do not.
create function public.lockedon_marked(r jsonb, k text) returns boolean language sql immutable set search_path = public as $$
  select case coalesce(jsonb_typeof(r->k), 'null') when 'null' then false when 'string' then btrim(lower(r->>k), E' \t\r\n.-–—') not in ('', 'no', 'n', 'false', 'f', '0') else r->>k not in ('false', '0') end
$$;
-- a code for something that has to be known again but never read: keyed with a secret only the database has, so nobody can work back from it
create function public.lockedon_code(p text) returns text language plpgsql stable security definer set search_path = public as $$
declare s text;
begin
  select a.value into s from public.app_secrets a where a.name = 'lockedon_codes';
  if s is null then raise exception 'The key LockedOn''s codes are made with is missing, so nothing was saved'; end if;
  return left(encode(extensions.hmac(p, s, 'sha256'), 'hex'), 40);
end $$;
-- the person in a row, as one code: the same details give the same code
create function public.lockedon_details(r jsonb) returns text language sql stable set search_path = public as $$
  select public.lockedon_code(lower(concat_ws('|', public.lockedon_text(r, 'name', 200), public.lockedon_text(r, 'email', 200), public.lockedon_text(r, 'phone', 40))))
$$;
-- an email or number as it is compared, or '' when it is not one
create function public.lockedon_reach(p_kind text, p_value text) returns text language sql immutable set search_path = public as $$
  select case when p_kind = 'email' then case when v ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then v else '' end when length(regexp_replace(v, '[^0-9]', '', 'g')) >= 7 then v else '' end from (select coalesce(public.crm_norm_value(p_kind, p_value), '') v) q
$$;
-- a record "Same person" joined to another and put away (nobody archived it by hand, so it can't be brought back): it is nobody any more, so
-- nothing is asked about it, and what it holds is free
create function public.lockedon_away(p_contact uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.crm_contacts c where c.id = p_contact and c.archived_at is not null and c.archived_by is null)
$$;
-- everyone here with an email or a number, archived people too
create function public.lockedon_holders(p_email text, p_phone text) returns uuid[] language sql stable set search_path = public as $$
  select array(select distinct m.contact_id from public.crm_contact_methods m where ((m.kind = 'email' and m.value_norm = nullif(public.lockedon_reach('email', p_email), '')) or (m.kind in ('mobile', 'phone') and m.value_norm = nullif(public.lockedon_reach('mobile', p_phone), ''))) and not public.lockedon_away(m.contact_id))
$$;
-- does a row have nothing to know its person by but a name
create function public.lockedon_nameless(r jsonb) returns boolean language sql immutable set search_path = public as $$
  select public.lockedon_text(r, 'client_id', 200) = '' and public.lockedon_reach('email', public.lockedon_text(r, 'email', 200)) = '' and public.lockedon_reach('mobile', public.lockedon_text(r, 'phone', 40)) = ''
$$;
-- what someone Tim left out is known again by, as codes: their name with their email, and with their phone number (someone else here may have
-- either, so neither is enough alone); the name alone only when LockedOn gave nothing else
create function public.lockedon_by(r jsonb) returns text[] language sql stable set search_path = public as $$
  select array_remove(array[case when em <> '' then public.lockedon_code('by|' || nm || '|' || em) end, case when ph <> '' then public.lockedon_code('by|' || nm || '|' || ph) end, case when nm <> '' and public.lockedon_nameless(r) then public.lockedon_code('by|' || nm) end], null)
    from (select public.norm_name(public.lockedon_text(r, 'name', 200)) nm, public.lockedon_reach('email', public.lockedon_text(r, 'email', 200)) em, public.lockedon_reach('mobile', public.lockedon_text(r, 'phone', 40)) ph) q
$$;
-- is a do-not-contact mark kept for the person in a row, whether or not it is on anybody here. Held: by their LockedOn number, their email or their
-- phone number (one that is on someone here: when the name is theirs too, as with someone he archived and typed in again, or once nobody here has
-- that email or number any more), or by just these details. Left out by Tim: by the name with the email or the number. Still waiting in To check: by the
-- LockedOn number, or by the email or number when the name fits too or nobody here has it (someone here who does may be the very one he is
-- being asked about, and only he can say)
create function public.lockedon_flagged(r jsonb) returns boolean language plpgsql stable set search_path = public as $$
declare cl text := public.lockedon_text(r, 'client_id', 200); nm text := public.norm_name(public.lockedon_text(r, 'name', 200)); em text := public.lockedon_reach('email', public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_reach('mobile', public.lockedon_text(r, 'phone', 40)); x record; free_e boolean; free_p boolean;
begin
  if exists (select 1 from public.lockedon_records q where q.kind = 'client' and q.fields->>'dnc' = 'true' and q.lockedon_id in (nullif(cl, ''), 'mark:' || public.lockedon_details(r))) then return true; end if;
  for x in select q.state, q.contact_id, q.lockedon_id like 'email:%' as mail from public.lockedon_records q where q.kind = 'client' and q.fields->>'dnc' = 'true' and q.lockedon_id in ('email:' || public.lockedon_code(nullif(em, '')), 'phone:' || public.lockedon_code(nullif(ph, ''))) loop
    if x.state <> 'matched' or cardinality(case when x.mail then public.lockedon_holders(em, null) else public.lockedon_holders(null, ph) end) = 0
      or (nm <> '' and public.lockedon_marked_by(x.contact_id) and public.person_name_fits(x.contact_id, public.lockedon_text(r, 'name', 200), true)) then return true; end if;
  end loop;
  if exists (select 1 from public.lockedon_records q where q.kind = 'client' and q.fields ? 'by' and q.fields->>'dnc' = 'true' and q.fields->'by' ?| public.lockedon_by(r)) then return true; end if;
  for x in select public.lockedon_text(q.fields, 'client_id', 200) cl, public.norm_name(public.lockedon_text(q.fields, 'name', 200)) nm, public.lockedon_reach('email', public.lockedon_text(q.fields, 'email', 200)) em, public.lockedon_reach('mobile', public.lockedon_text(q.fields, 'phone', 40)) ph
      from public.lockedon_records q where q.state = 'check' and q.fields->>'dnc' = 'true'   -- (then the ones that could be, plainly, so a long list waiting stays quick)
        and ((cl <> '' and position(cl in q.fields->>'client_id') > 0) or (em <> '' and position(em in lower(q.fields->>'email')) > 0) or (ph <> '' and right(regexp_replace(q.fields->>'phone', '[^0-9]', '', 'g'), 6) = right(regexp_replace(ph, '[^0-9]', '', 'g'), 6))) loop
    if cl <> '' and x.cl = cl then return true; end if;
    if not ((em <> '' and x.em = em) or (ph <> '' and x.ph = ph)) then continue; end if;
    if nm = '' or x.nm = '' or x.nm = nm or public.person_short_same(x.nm, nm) then return true; end if;
    free_e := coalesce(free_e, cardinality(public.lockedon_holders(em, null)) = 0); free_p := coalesce(free_p, cardinality(public.lockedon_holders(null, ph)) = 0);
    if (em <> '' and x.em = em and free_e) or (ph <> '' and x.ph = ph and free_p) then return true; end if;
  end loop;
  return false;
end $$;
-- the stage chosen for a status word last time Tim chose one
create function public.lockedon_word_stage(p_status text) returns text language sql stable set search_path = public as $$
  select x.stage from public.lockedon_records x where x.kind = 'property' and x.stage is not null and lower(x.status) = lower(btrim(coalesce(p_status, ''))) order by x.updated_at desc, x.id limit 1
$$;
create function public.lockedon_name(p_contact uuid) returns text language sql stable set search_path = public as $$
  select coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, 'Name not known') from public.crm_contacts c where c.id = p_contact
$$;

-- every home on record, by its key and by its number and street: {"k": {key: [ids]}, "s": {number street: [ids]}}
create function public.lockedon_homes() returns jsonb language sql stable set search_path = public as $$
  with h as materialized (select p.id, public.map_key(p.address) k, public.map_key_street(p.address) s from public.properties p where p.address <> '')
  select jsonb_build_object('k', (select coalesce(jsonb_object_agg(q.k, q.i), '{}'::jsonb) from (select h.k, jsonb_agg(h.id) i from h where h.k is not null group by h.k) q),
                            's', (select coalesce(jsonb_object_agg(q.s, q.i), '{}'::jsonb) from (select h.s, jsonb_agg(h.id) i from h where h.s is not null group by h.s) q))
$$;

-- who a row's person is. {is: none | known | new | check, id, by, why, options: [ids]}
--   known: the one record with this LockedOn id, or the one holder of the email (else of the number) with a name that fits (059's person_name_fits),
--          or someone of the same name already on this very lead.
--   check: anything less: a name on its own, an email or number shared or under another name, two people in one name, an archived record.
create function public.lockedon_person_is(r jsonb, p_lead uuid) returns jsonb language plpgsql stable set search_path = public as $$
declare nm text := public.lockedon_text(r, 'name', 200); em text := public.lockedon_reach('email', public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_reach('mobile', public.lockedon_text(r, 'phone', 40));
  cl text := public.lockedon_text(r, 'client_id', 200); ch text := coalesce(r->'choices'->>'person', ''); e uuid[]; h uuid[]; f uuid[]; s uuid[]; one uuid; by_ text;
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
      if nm <> '' and not public.person_name_fits(s[1], nm, true) then return jsonb_build_object('is', 'check', 'why', 'LockedOn has another name for ' || public.lockedon_name(s[1]), 'options', to_jsonb(s)); end if;
      return jsonb_build_object('is', 'known', 'id', s[1], 'by', 'record');
    end if;
  end if;
  if nm = '' and em = '' and ph = '' then return '{"is":"none"}'; end if;
  if public.person_joint(nm) then return jsonb_build_object('is', 'check', 'why', 'This looks like more than one person', 'options', '[]'::jsonb); end if;
  -- (always in the same order, the email's before the phone's, so the check list and Bring them in ask the same question and name the same person)
  e := array(select c.id from public.crm_contacts c where em <> '' and c.archived_at is null and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.value_norm = em) order by c.created_at, c.id);
  h := array(select c.id from public.crm_contacts c where ph <> '' and c.archived_at is null and exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and m.value_norm = ph) order by c.created_at, c.id);
  if cardinality(e) = 0 and cardinality(h) = 0 then
    f := array(select c.id from public.crm_contacts c where c.archived_at is not null and c.id = any (public.lockedon_holders(em, ph)) order by exists (select 1 from public.crm_contact_methods m where em <> '' and m.contact_id = c.id and m.kind = 'email' and m.value_norm = em) desc, c.created_at, c.id);
    if cardinality(f) > 0 then return jsonb_build_object('is', 'check', 'why', 'You archived ' || public.lockedon_name(f[1]) || ', who has this email or number', 'options', to_jsonb(f)); end if;
  end if;
  -- a name that fits means a name on both sides: a record known only by its email or number is not a name that fits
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
    -- (the surname is looked for first, plainly, so a long list of people stays quick)
    s := array(select c.id from public.crm_contacts c where c.archived_at is null and position(regexp_replace(public.norm_name(nm), '^.* ', '') in lower(concat_ws(' ', c.display_name, c.legal_name, c.preferred_name))) > 0 and (public.norm_name(nm) in (public.norm_name(c.display_name), public.norm_name(c.legal_name), public.norm_name(c.preferred_name))
      or public.person_short_same(coalesce(nullif(c.legal_name, ''), c.display_name), nm)) order by c.created_at, c.id limit 6);
    if cardinality(s) > 0 then return jsonb_build_object('is', 'check', 'why', 'Same name as ' || public.lockedon_name(s[1]) || ', and only the name', 'options', to_jsonb(s)); end if;
  end if;
  return '{"is":"new"}';
end $$;

-- a person this very import made (two rows for one new person), or one an import made that nobody has touched since, while a file is brought
-- in or taken out: there is nothing of theirs from before to keep a change about, and Undo can still take them out whole
create function public.lockedon_just_made(p_contact uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.crm_contacts c where c.id = p_contact and c.lead_source = 'lockedon'
    and (c.created_at = now() or (current_setting('app.lockedon_run', true) = 'on' and not exists (select 1 from public.crm_contact_changes h where h.contact_id = c.id))))
$$;

-- ── a do-not-contact mark ──
-- One rule: a mark LockedOn has given is always in at least one of three places, and nothing here, no message, no Undo and no "Same person", takes
-- it out of the last of them. It is on the person (lockedon_no_contact), or it waits in To check for Tim to say whose it is, or, when nobody here is
-- them, it is held (lockedon_mark_hold) by whatever it came with: their LockedOn number, their email, their phone number. The last two are codes.
-- A row that comes with any of them, now or while the mark still waits, is marked (lockedon_flagged). lockedon_mark looks for the person,
-- lockedon_mark_put finds the mark its place. One with nothing but a name has nothing to be held by, so while it waits it becomes a question of its
-- own when its row goes or says something else (lockedon_mark_own); it leaves only with Tim's own answer, once the page has told him it does.
-- A mark Tim lifts himself is put back by LockedOn's next message about them: that is the safe side, and meant.

-- hold one, by each thing it came with: the LockedOn number always, an email or number only while nobody here has it (else it is theirs to be
-- asked about). True when something holds it
create function public.lockedon_mark_hold(p_client text, p_emails text[], p_phones text[], p_contact uuid) returns boolean language plpgsql security definer set search_path = public as $$
declare k text; ks text[] := '{}'; v text;
begin
  if coalesce(p_client, '') <> '' then ks := ks || p_client; end if;
  foreach v in array coalesce(p_emails, '{}') loop if public.lockedon_reach('email', v) <> '' and cardinality(public.lockedon_holders(v, null)) = 0 then ks := ks || ('email:' || public.lockedon_code(public.lockedon_reach('email', v))); end if; end loop;
  foreach v in array coalesce(p_phones, '{}') loop if public.lockedon_reach('mobile', v) <> '' and cardinality(public.lockedon_holders(null, v)) = 0 then ks := ks || ('phone:' || public.lockedon_code(public.lockedon_reach('mobile', v))); end if; end loop;
  foreach k in array ks loop
    insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, contact_id, came)
    values ('client', k, '{"dnc":true}', 'epoch', case when p_contact is null then 'out' else 'matched' end, case when p_contact is null then 'Not in the portal' else '' end, p_contact, 'file')
    on conflict (kind, lockedon_id) do update set fields = q.fields || '{"dnc":true}', state = case when q.state = 'out' then excluded.state else q.state end, reason = case when q.state = 'out' then excluded.reason else q.reason end, contact_id = coalesce(q.contact_id, excluded.contact_id);
  end loop;
  return cardinality(ks) > 0;
end $$;
-- and against each way to reach someone marked, and the email and number the mark came with (p_r), so it is still known when Tim has changed or
-- taken off that email or number, or archived them. Each counts only while nobody here has it (lockedon_flagged)
create function public.lockedon_mark_ways(p_contact uuid, p_r jsonb) returns void language sql security definer set search_path = public as $$
  insert into public.lockedon_records (kind, lockedon_id, fields, said_at, state, contact_id, came)
  select 'client', q.k || public.lockedon_code(q.v), '{"dnc":true}', 'epoch', 'matched', p_contact, 'file'
    from (select 'email:' k, public.lockedon_reach('email', public.lockedon_text(p_r, 'email', 200)) v union select 'phone:', public.lockedon_reach('mobile', public.lockedon_text(p_r, 'phone', 40))
      union select case when m.kind = 'email' then 'email:' else 'phone:' end, public.lockedon_reach(case when m.kind = 'email' then 'email' else 'mobile' end, m.value) from public.crm_contact_methods m where m.contact_id = p_contact and m.kind in ('email', 'mobile', 'phone')) q
   where q.v <> '' order by 2 on conflict (kind, lockedon_id) do nothing
$$;
-- put one on a person, archived or not, and against what it came with (p_client, p_r). True when it was new to them
create function public.lockedon_no_contact(p_contact uuid, p_client text, p_r jsonb default null) returns boolean language plpgsql security definer set search_path = public as $$
declare b jsonb; a jsonb; did boolean := false;
begin
  perform public.lockedon_mark_hold(p_client, null, null, p_contact);
  perform public.lockedon_mark_ways(p_contact, p_r);
  if not exists (select 1 from public.crm_contacts c where c.id = p_contact and (c.marketing_consent <> 'opted_out' or c.status in ('active', 'inactive', 'archived')
       or exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is null))) then return false; end if;
  perform public.contact_take(p_contact, false);
  b := public.contact_change_state(p_contact, 'consent', null);
  -- (archived is archived_at: someone brought back later is still marked)
  update public.crm_contacts c set status = case when c.status in ('active', 'inactive', 'archived') then 'do_not_contact' else c.status end,
      consent_source = case when c.marketing_consent = 'opted_out' then c.consent_source else 'LockedOn: do not contact' end,
      consent_at = case when c.marketing_consent = 'opted_out' then c.consent_at else now() end, marketing_consent = 'opted_out' where c.id = p_contact;
  update public.crm_contact_methods set opted_out_at = now() where contact_id = p_contact and opted_out_at is null;
  a := public.contact_change_state(p_contact, 'consent', null);
  if a is distinct from b then did := true; if not public.lockedon_just_made(p_contact) then perform public.contact_change_put(p_contact, 'consent', null, 'LockedOn says do not contact', b, a); end if; end if;
  return did;
end $$;

-- fill a person's blanks from a row: their LockedOn number, a name, an email or a number where they have none. A filled one never changes.
-- An email or number someone else has is left alone. A mark kept against their LockedOn id is carried, and one filled on a person marked do
-- not contact is opted out too. Returns what was filled, for Undo: a name only as a code.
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
    if not public.lockedon_just_made(c.id) then perform public.contact_change_put(c.id, 'names', null, 'Name from LockedOn: ' || public.contact_lbl(nm), b, public.contact_change_state(c.id, 'names', null)); end if; out_ := out_ || jsonb_build_object('name', public.lockedon_code(nm));
  end if;
  foreach k in array array['email', 'phone'] loop
    v := case when k = 'email' then em else ph end;
    if public.lockedon_reach(case when k = 'email' then 'email' else 'mobile' end, v) = '' then continue; end if;
    if exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and (m.kind = k or (k = 'phone' and m.kind = 'mobile'))) then continue; end if;
    if exists (select 1 from public.crm_contact_methods m where m.contact_id <> c.id and m.value_norm = public.crm_norm_value(case when k = 'email' then 'email' else 'mobile' end, v) and not public.lockedon_away(m.contact_id)) then continue; end if;
    -- "found", in LockedOn: the portal cannot know they gave it to Tim, and only his own tap makes it given
    mid := public.lead_method(c.id, k, v, null, 'found', 'LockedOn', null);
    if not public.lockedon_just_made(c.id) then perform public.contact_change_put(c.id, 'method_add', mid, 'Added from LockedOn: ' || public.contact_lbl(v), '{}'::jsonb, public.contact_change_state(c.id, 'method_add', mid)); end if;
    ms := ms || to_jsonb(mid);
  end loop;
  if jsonb_array_length(ms) > 0 then out_ := out_ || jsonb_build_object('methods', ms); end if;
  if public.lockedon_marked(r, 'dnc') or public.lockedon_flagged(r) or public.lockedon_flagged(jsonb_build_object('client_id', c.lockedon_client_id)) then perform public.lockedon_no_contact(c.id, cl, r);
  elsif c.status = 'do_not_contact' then update public.crm_contact_methods set opted_out_at = now() where opted_out_at is null and id in (select x::uuid from jsonb_array_elements_text(ms) x);
    if public.lockedon_marked_by(c.id) then perform public.lockedon_mark_ways(c.id, r); end if; end if;
  return out_;
end $$;

-- the email or number in a row that someone here already has, in words, or null: one is never given to two people
create function public.lockedon_held(r jsonb) returns text language plpgsql stable set search_path = public as $$
declare em text := lower(public.lockedon_text(r, 'email', 200)); ph text := public.crm_norm_value('mobile', public.lockedon_text(r, 'phone', 40)); e uuid; h uuid;
begin
  if em <> '' then select m.contact_id into e from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where m.kind = 'email' and m.value_norm = em and not public.lockedon_away(c.id) order by c.archived_at nulls first, c.created_at, c.id limit 1; end if;
  if length(regexp_replace(ph, '[^0-9]', '', 'g')) >= 7 then select m.contact_id into h from public.crm_contact_methods m join public.crm_contacts c on c.id = m.contact_id where m.kind in ('mobile', 'phone') and m.value_norm = ph and not public.lockedon_away(c.id) order by c.archived_at nulls first, c.created_at, c.id limit 1; end if;
  return case when e is not null and e = h then 'The email and number are ' || public.lockedon_name(e) || '''s here, so they were left off'
    when e is not null and h is not null then 'The email is ' || public.lockedon_name(e) || '''s here and the number is ' || public.lockedon_name(h) || '''s, so they were left off'
    when e is not null then 'The email is ' || public.lockedon_name(e) || '''s here, so it was left off' when h is not null then 'The number is ' || public.lockedon_name(h) || '''s here, so it was left off' end;
end $$;

-- a person made from a row (only after lockedon_person_is says nobody here is them, or Tim says so). An email or number someone else has is left off
create function public.lockedon_person_make(r jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare cid uuid; nm text := public.lockedon_text(r, 'name', 200); em text := lower(public.lockedon_text(r, 'email', 200)); ph text := public.lockedon_text(r, 'phone', 40); cl text := nullif(public.lockedon_text(r, 'client_id', 200), '');
  mark boolean := public.lockedon_marked(r, 'dnc') or public.lockedon_flagged(r);
begin
  if exists (select 1 from public.crm_contact_methods m where em <> '' and m.kind = 'email' and m.value_norm = em and not public.lockedon_away(m.contact_id)) then em := ''; end if;
  if exists (select 1 from public.crm_contact_methods m where ph <> '' and m.kind in ('mobile', 'phone') and m.value_norm = public.crm_norm_value('mobile', ph) and not public.lockedon_away(m.contact_id)) then ph := ''; end if;
  if nm = '' and em = '' and ph = '' then raise exception 'There is no name, and the email or number is someone else''s, so there is nobody new to make'; end if;
  -- a LockedOn number someone else here already has stays theirs
  if cl is not null and exists (select 1 from public.crm_contacts c where c.lockedon_client_id = cl and not public.lockedon_away(c.id)) then cl := null; end if;
  insert into public.crm_contacts (kind, display_name, lead_source, marketing_consent, relationship, lockedon_client_id) values ('person', nm, 'lockedon', 'unknown', 'lead', cl) returning id into cid;
  if em ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then perform public.lead_method(cid, 'email', em, null, 'found', 'LockedOn', null); end if;
  if length(regexp_replace(ph, '[^0-9]', '', 'g')) >= 7 then perform public.lead_method(cid, 'phone', ph, null, 'found', 'LockedOn', null); end if;
  if mark then perform public.lockedon_no_contact(cid, public.lockedon_text(r, 'client_id', 200), r); end if;
  return cid;
end $$;

-- the names in a row: "Ana and Ben Sample" is Ana Sample and Ben Sample
create function public.lockedon_names(p_name text) returns text[] language sql immutable set search_path = public as $$
  select case when not public.person_joint(p_name) then array[p_name] else (select array_agg(case when position(' ' in btrim(x)) > 0 then btrim(x) else btrim(x) || ' ' || regexp_replace(btrim(p_name), '^.*\s', '') end order by o) from regexp_split_to_table(p_name, '\s+(?:and|&)\s+|\s*[&+]\s*', 'i') with ordinality z(x, o) where btrim(x) <> '') end
$$;
-- who a person Tim is asked about may be: those the question offered, everyone here with the email or number, archived people too, and, for two
-- people in one name or for a mark with nothing but a name, anyone of that name. likely: the name fits
create function public.lockedon_who(r jsonb, p_options jsonb) returns table (id uuid, likely boolean) language sql stable set search_path = public as $$
  with n as (select public.lockedon_names(public.lockedon_text(r, 'name', 200)) ns, public.person_joint(public.lockedon_text(r, 'name', 200)) or (public.lockedon_nameless(r) and public.lockedon_text(r, 'name', 200) <> '') two)
  select c.id, public.lockedon_text(r, 'name', 200) <> '' and exists (select 1 from unnest(n.ns) x where public.person_name_fits(c.id, x, true))
    from public.crm_contacts c, n where (c.archived_at is null or c.archived_by is not null) and (coalesce(p_options, '[]'::jsonb) ? c.id::text or c.id = any (public.lockedon_holders(public.lockedon_text(r, 'email', 200), public.lockedon_text(r, 'phone', 40)))
      or (n.two and exists (select 1 from unnest(n.ns) x where public.norm_name(x) in (public.norm_name(c.display_name), public.norm_name(c.legal_name), public.norm_name(c.preferred_name)))))
$$;

-- what LockedOn says of one person, as one row: matched, to check, or (not in the portal) their LockedOn number and nothing else but a mark.
-- One Tim has left out is not asked about again, unless a mark is new
create function public.lockedon_client_put(r jsonb, p_lid text, p_dnc boolean, p_who jsonb, p_said timestamptz, p_came text) returns text language plpgsql security definer set search_path = public as $$
declare rec public.lockedon_records; who jsonb := p_who; dnc boolean; de text := public.lockedon_details(r); i text;
begin
  select * into rec from public.lockedon_records where kind = 'client' and lockedon_id = p_lid for update;
  dnc := p_dnc or coalesce(rec.fields->>'dnc' = 'true', false);
  -- the same details, and he has said before who they are
  if who->>'is' = 'check' and rec.state = 'matched' and rtrim(rec.digest, '!') = de and exists (select 1 from public.crm_contacts c where c.id = rec.contact_id and (c.archived_at is null or dnc)) then
    who := jsonb_build_object('is', 'known', 'id', rec.contact_id); if dnc then perform public.lockedon_no_contact(rec.contact_id, null, r); end if; end if;
  -- a question with nobody to pick is no question: they are not here (someone archived is only asked about for a mark)
  if who->>'is' = 'check' and not exists (select 1 from public.lockedon_who(r, who->'options') q join public.crm_contacts c on c.id = q.id where dnc or c.archived_at is null) then who := '{"is":"none"}'; end if;
  if who->>'is' = 'check' and rec.fields->>'left' = 'true' and (rec.fields->>'dnc' = 'true' or not dnc) then return 'left'; end if;
  i := case who->>'is' when 'known' then 'known' when 'check' then 'check' else 'out' end;
  insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, asks, contact_id, came, digest)
  values ('client', p_lid, case when i = 'check' then jsonb_strip_nulls(jsonb_build_object('name', nullif(public.lockedon_text(r, 'name', 200), ''), 'email', nullif(public.lockedon_text(r, 'email', 200), ''), 'phone', nullif(public.lockedon_text(r, 'phone', 40), ''),
        'client_id', nullif(public.lockedon_text(r, 'client_id', 200), ''))) when rec.fields->>'left' = 'true' and i = 'out' then '{"left":true}'::jsonb || case when rec.fields ? 'by' then jsonb_build_object('by', rec.fields->'by') else '{}'::jsonb end else '{}'::jsonb end || case when dnc then '{"dnc":true}'::jsonb else '{}'::jsonb end,
      p_said, case i when 'known' then 'matched' else i end, left(case i when 'known' then '' when 'check' then case when dnc then 'LockedOn says do not contact. ' else '' end || (who->>'why') else 'Not in the portal' end, 400),
      case when i = 'check' then jsonb_build_array(jsonb_build_object('ask', 'person', 'options', coalesce(who->'options', '[]'::jsonb))) else '[]'::jsonb end, case when i = 'known' then (who->>'id')::uuid end, p_came,
      case when i = 'out' then '' else de || case when dnc then '!' else '' end end)
  on conflict (kind, lockedon_id) do update set fields = excluded.fields, said_at = greatest(q.said_at, excluded.said_at), state = excluded.state, reason = excluded.reason, asks = excluded.asks, contact_id = coalesce(excluded.contact_id, q.contact_id), digest = excluded.digest;
  if i = 'out' and dnc then perform public.lockedon_mark_hold(null, array[public.lockedon_text(r, 'email', 200)], array[public.lockedon_text(r, 'phone', 40)], null); end if;
  return i;
end $$;
-- the row a mark waits in when its person is not certain: their LockedOn number, or their details as a code when LockedOn gave none
create function public.lockedon_mark_key(r jsonb) returns text language sql stable set search_path = public as $$
  select coalesce(nullif(public.lockedon_text(r, 'client_id', 200), ''), 'mark:' || public.lockedon_details(r))
$$;
-- who the marked person is. The mark goes on them when they are certain, or when Tim has said before whose LockedOn number it is; any question
-- about it that waited is then answered. carried: true when it did
create function public.lockedon_mark(r jsonb, p_lead uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare who jsonb := public.lockedon_person_is(case when r->'choices'->>'person' = 'none' then r - 'choices' else r end, p_lead); cl text := public.lockedon_text(r, 'client_id', 200); cid uuid;
begin
  if who->>'is' = 'known' then cid := (who->>'id')::uuid; perform public.lockedon_mark_done(r, cid);
  else select x.contact_id into cid from public.lockedon_records x where x.kind = 'client' and x.lockedon_id = cl and x.state = 'matched' and cl <> ''; end if;
  if cid is null then return who; end if;
  perform public.lockedon_no_contact(cid, cl, r);
  return who || '{"carried":true}';
end $$;
create function public.lockedon_mark_done(r jsonb, p_contact uuid) returns void language sql security definer set search_path = public as $$
  update public.lockedon_records set state = 'matched', reason = '', asks = '[]'::jsonb, fields = '{"dnc":true}'::jsonb, contact_id = p_contact where kind = 'client' and lockedon_id = public.lockedon_mark_key(r) and state = 'check' and fields->>'dnc' = 'true'
$$;
-- a mark with nobody here to ask about and nothing but a name to hold it by. p_how:
-- a question of its own in To check ('ask'); when Tim has been told the mark goes with his answer, left out with its row ('left'); or, from the
-- feed, where nobody is there to be told, held ('held'). The last two are known again only by just that name. Null when there is no name either
create function public.lockedon_mark_own(r jsonb, p_said timestamptz, p_came text, p_how text) returns text language plpgsql security definer set search_path = public as $$
declare x public.lockedon_records; k text := public.lockedon_mark_key(r); f jsonb := jsonb_strip_nulls(jsonb_build_object('name', nullif(public.lockedon_text(r, 'name', 200), ''), 'email', nullif(public.lockedon_text(r, 'email', 200), ''), 'phone', nullif(public.lockedon_text(r, 'phone', 40), ''), 'client_id', nullif(public.lockedon_text(r, 'client_id', 200), '')));
begin
  if f = '{}'::jsonb then return null; end if;
  select * into x from public.lockedon_records where kind = 'client' and lockedon_id = k for update;
  -- (he has answered for just these details before)
  if x.state = 'matched' and x.contact_id is not null then perform public.lockedon_no_contact(x.contact_id, null, r); return 'carried'; end if;
  if x.fields->>'left' = 'true' and x.fields->>'dnc' = 'true' then return 'kept'; end if;
  if x.state = 'check' and p_how = 'held' then return 'asks'; end if;
  insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, reason, asks, came, digest)
  values ('client', k, case p_how when 'left' then jsonb_build_object('dnc', true, 'left', true, 'by', to_jsonb(public.lockedon_by(r))) when 'held' then '{"dnc":true}'::jsonb else f || '{"dnc":true}'::jsonb end, p_said, case when p_how = 'ask' then 'check' else 'out' end,
      case p_how when 'left' then 'You left this out' when 'held' then 'Not in the portal' else case when public.lockedon_nameless(r) then 'LockedOn says do not contact, and gave only a name' else 'LockedOn says do not contact' end end, case when p_how = 'ask' then '[{"ask":"person","options":[]}]'::jsonb else '[]'::jsonb end, p_came, case when p_how <> 'ask' then '' else public.lockedon_details(r) || '!' end)
  on conflict (kind, lockedon_id) do update set fields = excluded.fields, said_at = greatest(q.said_at, excluded.said_at), state = excluded.state, reason = excluded.reason, asks = excluded.asks, digest = excluded.digest;
  return case when p_how = 'ask' then 'asks' else 'kept' end;
end $$;
-- the mark's place once lockedon_mark has looked (p_who is its answer). carried: on a person. asks: it waits for him, there being someone here to
-- ask about. kept: held. none: it came with a name alone and nobody here is them, so there is nothing to hold it by. That is only ever the answer for
-- one just said in a file (the check list counts it, and says so). One that was waiting (p_else) is never dropped: 'ask' gives it its own question, 'left' keeps it out with his answer
create function public.lockedon_mark_put(r jsonb, p_who jsonb, p_said timestamptz, p_came text, p_else text default null) returns text language plpgsql security definer set search_path = public as $$
declare i text; cl text := public.lockedon_text(r, 'client_id', 200);
begin
  if p_who ? 'carried' then return 'carried'; end if;
  if p_who->>'is' = 'check' and exists (select 1 from public.lockedon_who(r, p_who->'options')) then
    i := public.lockedon_client_put(r, public.lockedon_mark_key(r), true, p_who, p_said, p_came);
    return case i when 'check' then 'asks' when 'known' then 'carried' else 'kept' end;
  end if;
  if cl <> '' then perform public.lockedon_client_put(r, cl, true, '{"is":"none"}', p_said, p_came); return 'kept'; end if;
  if public.lockedon_mark_hold(null, array[public.lockedon_text(r, 'email', 200)], array[public.lockedon_text(r, 'phone', 40)], null) then return 'kept'; end if;
  return coalesce(case when p_else is not null or p_came = 'feed' then public.lockedon_mark_own(r, p_said, p_came, coalesce(p_else, 'held')) end, 'none');
end $$;
-- a waiting row's mark, found its place before that row goes or says something else. Null when it had none
create function public.lockedon_mark_move(x public.lockedon_records, p_else text) returns text language plpgsql security definer set search_path = public as $$
begin
  if x.state <> 'check' or x.fields->>'dnc' is distinct from 'true' then return null; end if;
  return public.lockedon_mark_put(x.fields - 'choices', public.lockedon_mark(x.fields, x.lead_id), x.said_at, x.came, p_else);
end $$;
-- would his answer take the mark with it: a waiting row's, with nothing but a name to know them by, and (a home's row) nobody here of that name to ask
-- about. The page tells him before he taps
create function public.lockedon_alone(x public.lockedon_records) returns boolean language sql stable set search_path = public as $$
  select x.state = 'check' and coalesce(x.fields->>'dnc' = 'true', false) and public.lockedon_nameless(x.fields) and (x.kind = 'client' or not exists (select 1 from public.lockedon_who(x.fields, '[]')))
$$;

-- put a person on a seller lead, as agent_lead_person does: first to connect with when the lead has nobody, else another owner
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

-- a LockedOn row as a run left it, as a code, so Undo knows whether anything has changed it since
create function public.lockedon_as_left(x public.lockedon_records) returns text language sql stable set search_path = public as $$
  select public.lockedon_code(concat_ws('|', x.state, x.digest, x.status, x.stage, x.property_id, x.lead_id, x.contact_id, x.fields))
$$;

-- ── 4. One row from LockedOn ─────────────────────────────────────────────────────────────────────────────────────────────────────────
-- r: {id, status, stage (Tim's choice for the word, or none), address, name, email, phone, dnc, client_id, appraisal_on, listed_on, choices}
-- Works out what the row is and does it: here (already in the portal), new (a lead made), check (waits for Tim), out (left out).
-- The check list and Bring them in are both this function; the check list's work is undone before it answers.
-- A LockedOn id is only trusted for a home while the address with it is that home's: LockedOn's id and another address is a question for Tim.
create function public.lockedon_property_put(r jsonb, p_said timestamptz, p_homes jsonb, p_came text, p_run uuid, p_settling boolean) returns jsonb language plpgsql security definer set search_path = public as $$
<<b>> declare lid text := public.lockedon_text(r, 'id', 200); st text := public.lockedon_text(r, 'status', 100); ch jsonb := coalesce(r->'choices', '{}'::jsonb); ad text; k text; ks text; sg text; never_ boolean;
  rec public.lockedon_records; dg text; pid uuid; pr public.properties; l public.leads; gone boolean; n int; ex uuid[]; nr uuid[]; w jsonb; who jsonb; cid uuid; made jsonb := '{}'::jsonb; f jsonb; res text; why text := ''; asks jsonb := '[]'::jsonb;
  own_ boolean := public.lockedon_marked(r, 'dnc'); dnc boolean; mk jsonb; mark_ text; else_ text; has_person boolean; keep boolean := false; ak text; hk text; clash boolean := false; was jsonb; hl text; dp text; same boolean;
begin
  dnc := own_ or public.lockedon_flagged(r);
  ad := public.lead_addr(public.lockedon_text(case when ch ? 'address' then ch else r end, 'address', 300));
  k := public.map_key(ad); ks := public.map_key_street(ad);
  never_ := public.lockedon_never(st) or public.lockedon_never(r->>'sub_status');
  sg := case when never_ then 'out' else coalesce(ch->>'stage', nullif(r->>'stage', '')) end;
  if sg is not null and sg not in ('lead', 'appr', 'list', 'out') then sg := null; end if;
  -- a file with no id column: the home's own key stands in, as a code, and gives way to LockedOn's id when one comes
  hl := 'key:' || public.lockedon_code(coalesce(k, lower(ad) || '|' || public.lockedon_details(r)));
  if lid = '' then lid := hl; end if;
  select * into rec from public.lockedon_records where kind = 'property' and lockedon_id = lid for update;
  if rec.id is null and k is not null and lid not like 'key:%' then
    select * into rec from public.lockedon_records where kind = 'property' and lockedon_id = hl for update;
  end if;
  -- (one whose home and lead are both gone was never brought in, as far as this can say: it is read afresh)
  if rec.state in ('matched', 'added') and rec.property_id is null and rec.lead_id is null then rec.said_at := '-infinity'; rec.digest := ''; end if;
  -- the row as it was, for Undo. One that waited only says so, and a reason that can name someone is left off: a run holds no name, email or number
  was := case when rec.state = 'check' then jsonb_build_object('id', rec.id, 'state', 'check') when rec.id is not null then to_jsonb(rec) - case when rec.state = 'out' then '-' else 'reason' end end;
  -- what was said of the home, and of the person: theirs is kept only for someone in the portal, or while the row waits
  has_person := public.lockedon_text(r, 'name', 200) <> '' or public.lockedon_text(r, 'email', 200) <> '' or public.lockedon_text(r, 'phone', 40) <> '' or public.lockedon_text(r, 'client_id', 200) <> '';
  dg := md5(concat_ws('|', lower(st), never_, sg, ad, own_, has_person)); dp := dg || ':' || public.lockedon_code(public.lockedon_details(r) || public.lockedon_text(r, 'client_id', 200));
  -- the address as LockedOn sent it, as a code: what Tim's answer about it is remembered by
  ak := coalesce(case when p_settling then r->>'ak' end, case when ad <> '' then public.lockedon_code(coalesce(k, lower(ad))) end);
  -- the home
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
      select * into l from public.leads where property_id = pid and kind = 'seller' order by (status = 'open' and became_file_at is null) desc, created_at desc, id limit 1 for update;
    end if;
  end if;

  -- the do-not-contact mark, before anything else can answer first
  if dnc then mk := public.lockedon_mark(r || jsonb_build_object('choices', ch), coalesce(l.id, case when not clash then rec.lead_id end)); mark_ := case when mk ? 'carried' then 'carried' end; end if;
  if rec.id is not null and not p_settling then
    same := rec.digest = dp or (rec.digest = dg and (rec.state = 'out' or rec.fields->>'keep' = 'true' or public.lockedon_person_is(r, rec.lead_id)->>'is' <> 'known'));
    if rec.said_at > p_said or same then
      if dnc and mark_ is null then mark_ := case when rec.state = 'check' and (same or (rec.fields->>'dnc' = 'true' and public.lockedon_details(rec.fields) = public.lockedon_details(r))) then 'waits' else public.lockedon_mark_put(r, mk, p_said, p_came) end; end if;
      if rec.said_at > p_said then return jsonb_strip_nulls(jsonb_build_object('is', 'here', 'why', 'LockedOn has said something newer', 'record', rec.id, 'old', true, 'dnc', mark_)); end if;
      update public.lockedon_records set said_at = p_said where id = rec.id and said_at < p_said;
      return jsonb_strip_nulls(jsonb_build_object('is', case rec.state when 'check' then 'check' when 'out' then 'out' else 'here' end, 'why', case when rec.state = 'check' then rec.reason else 'Nothing new' end, 'record', rec.id, 'asks', rec.asks, 'same', true, 'dnc', mark_));
    end if;
    -- a marked person waiting in this row. While the message still says just them (or their name, when that is all there was) the row stays
    -- marked, whatever it says of a mark; when it names someone else, their mark finds its own place
    if rec.state = 'check' and rec.fields->>'dnc' = 'true' then
      if (public.lockedon_details(rec.fields) = public.lockedon_details(r) and public.lockedon_text(rec.fields, 'client_id', 200) in ('', public.lockedon_text(r, 'client_id', 200)))
         or (public.lockedon_nameless(rec.fields) and public.norm_name(public.lockedon_text(rec.fields, 'name', 200)) = public.norm_name(public.lockedon_text(r, 'name', 200))) then
        dnc := true; r := r || '{"dnc":true}'; else_ := 'ask';
        -- (more is known of them now: it is still known by the name alone)
        if public.lockedon_nameless(rec.fields) and not public.lockedon_nameless(r) then perform public.lockedon_mark_own(rec.fields - 'choices', rec.said_at, rec.came, 'held'); end if;
        if mk is null then mk := public.lockedon_mark(r || jsonb_build_object('choices', ch), coalesce(l.id, case when not clash then rec.lead_id end)); mark_ := case when mk ? 'carried' then 'carried' end; end if;
      else perform public.lockedon_mark_move(rec, 'ask'); end if;
    end if;
  end if;
  -- Tim's own answer: he has been told the mark goes with it (gone), or it is kept as a question of its own
  if p_settling then else_ := case when r->>'gone' = 'true' then 'left' else 'ask' end; end if;

  if clash then
    res := 'check'; why := 'LockedOn gave this same number to ' || coalesce((select nullif(p.address, '') from public.properties p where p.id = rec.property_id), 'another home') || ' before. Check whether it is the same home';
    ex := array(select p.id from public.properties p where p.id <> rec.property_id and p.id in (select x::uuid from jsonb_array_elements_text(coalesce(p_homes->'s'->ks, '[]'::jsonb) || coalesce(p_homes->'k'->k, '[]'::jsonb)) x) order by p.created_at, p.id limit 5);
    asks := jsonb_build_array(jsonb_build_object('ask', 'property', 'options', to_jsonb(rec.property_id || ex)));
  elsif pid is not null and gone then
    res := case when sg = 'out' then 'out' else 'check' end; why := case when sg = 'out' then 'Left out' else 'That home is a property file in Removed' end; if res = 'check' then asks := '[{"ask":"out"}]'; end if;
  elsif pid is not null and (not pr.profile_only or (l.id is not null and l.status = 'open' and l.became_file_at is null)) then
    -- already here: LockedOn may only fill blanks
    res := 'here'; if not pr.profile_only then why := 'You have a property file here'; end if;
    if sg is null and not pr.profile_only then sg := rec.stage; elsif sg is null then sg := rec.stage; asks := asks || jsonb_build_object('ask', 'stage'); why := 'A status word you have not chosen for yet'; res := 'check'; end if;
    if never_ and pr.profile_only and (rec.id is null or rec.stage is distinct from 'out') then
      res := 'check'; why := 'LockedOn says "' || st || '", and your lead here is still open'; asks := '[{"ask":"seen"}]'; end if;
    -- "Keep just ours", said once, holds for this home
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
    -- not here yet: every doubt is settled before anything is made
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
      if who->>'is' = 'known' then cid := (who->>'id')::uuid; made := made || jsonb_build_object('filled', public.lockedon_person_fill(cid, r));
      elsif who->>'is' = 'new' then why := coalesce(public.lockedon_held(r), ''); cid := public.lockedon_person_make(r); made := made || jsonb_build_object('contact', cid); end if;
      if cid is not null then perform public.lockedon_lead_person(l.id, cid, case who->>'by' when 'email' then 'email' when 'tim' then 'tim' when 'record' then 'record' else 'new' end); end if;
    end if;
  end if;
  if ch->>'person' = 'none' then keep := true; end if;   -- "Leave the person off", said once, holds for this home too
  -- a mark whose person is not certain: on the person made just now, in this row while it waits, or found its own place
  if dnc and mark_ is null then
    if cid is not null then perform public.lockedon_mark_done(r, cid); mark_ := 'carried'; elsif res = 'check' then mark_ := 'waits'; else mark_ := public.lockedon_mark_put(r, coalesce(mk, public.lockedon_mark(r, null)), p_said, p_came, else_); end if;
  end if;
  if rec.id is null and res = 'out' and ad = '' and lid = hl then return jsonb_strip_nulls(jsonb_build_object('is', res, 'why', why, 'dnc', mark_)); end if;   -- no address and no number: nothing to know it by again

  -- what is kept: the details only while the row waits for Tim
  f := jsonb_strip_nulls(jsonb_build_object('appraisal_on', nullif(public.lockedon_text(r, 'appraisal_on', 10), ''), 'listed_on', nullif(public.lockedon_text(r, 'listed_on', 10), ''), 'keep', case when keep then true end,
      'ak', case when res = 'check' or (pid is not null and (ch ? 'address' or ch ? 'property')) then ak end));
  if res = 'check' then f := f || jsonb_strip_nulls(jsonb_build_object('address', nullif(ad, ''), 'name', nullif(public.lockedon_text(r, 'name', 200), ''), 'email', nullif(public.lockedon_text(r, 'email', 200), ''), 'phone', nullif(public.lockedon_text(r, 'phone', 40), ''),
      'client_id', nullif(public.lockedon_text(r, 'client_id', 200), ''), 'dnc', case when dnc then true end, 'stage', nullif(r->>'stage', ''), 'status', case when clash then nullif(st, '') end, 'choices', case when ch <> '{}'::jsonb then ch end)); end if;
  made := case when made ? 'filled' and made->'filled' = '{}'::jsonb then made - 'filled' else made end;
  if p_settling then dp := rec.digest; end if;
  if cid is null and res <> 'check' then dp := split_part(dp, ':', 1); end if;
  if rec.id is null then
    insert into public.lockedon_records (kind, lockedon_id, fields, status, stage, said_at, state, reason, asks, property_id, lead_id, contact_id, came, digest, run_id)
    values ('property', lid, f, st, sg, p_said, case res when 'here' then 'matched' when 'new' then 'added' else res end, left(why, 400), asks, pid, l.id, cid, p_came, dp, p_run) returning * into rec;
  else
    -- while two homes share one id, the row stays what it was to the first; when Tim says it is another, nothing of the first is left on it
    update public.lockedon_records x set lockedon_id = case when x.lockedon_id like 'key:%' then lid else x.lockedon_id end, fields = f, status = case when clash then x.status else st end, stage = case when clash then x.stage else sg end, said_at = greatest(x.said_at, p_said),
        state = case res when 'here' then case when x.state = 'added' then 'added' else 'matched' end when 'new' then 'added' else res end, reason = left(why, 400), asks = b.asks, property_id = coalesce(pid, x.property_id),
        lead_id = case when pid is distinct from x.property_id and pid is not null then l.id else coalesce(l.id, x.lead_id) end, contact_id = case when pid is distinct from x.property_id and pid is not null then cid else coalesce(cid, x.contact_id) end,
        digest = dp, run_id = case when p_settling or p_came = 'feed' then null else x.run_id end
     where x.id = rec.id returning * into rec;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('is', res, 'why', nullif(why, ''), 'asks', case when res = 'check' then asks end, 'record', rec.id, 'person', who->>'is', 'dnc', mark_, 'homes', case when made ? 'property' then jsonb_build_object('id', pid, 'k', k, 's', ks) end,
    -- for the run this is part of (lockedon_runs): what it made, and the row as it was, without a name, email or number
    'entry', jsonb_build_object('record', rec.id, 'made', made, 'home', pid, 'lead', l.id, 'person', cid, 'after', public.lockedon_as_left(rec), 'was', was)));
end $$;

-- the locks a set of rows needs, each set sorted: the addresses, the leads already at them, then the emails
create function public.lockedon_take(p_rows jsonb, p_homes jsonb) returns void language plpgsql security definer set search_path = public as $$
declare a text;
begin
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  for a in select distinct 'lw1-address:' || lower(public.lead_addr(public.lockedon_text(x, 'address', 300))) q from jsonb_array_elements(p_rows) x where length(public.lead_addr(public.lockedon_text(x, 'address', 300))) >= 3 order by q loop perform pg_advisory_xact_lock(hashtext(a)); end loop;
  perform 1 from public.leads l where l.property_id in (select i::uuid from jsonb_array_elements(p_rows) x cross join lateral jsonb_array_elements_text(coalesce(p_homes->'k'->public.map_key(public.lockedon_text(x, 'address', 300)), '[]'::jsonb)) i) order by l.id for update;
  for a in select distinct 'lw0-person:' || lower(public.lockedon_text(x, 'email', 200)) q from jsonb_array_elements(p_rows) x where public.lockedon_text(x, 'email', 200) <> '' order by q loop perform pg_advisory_xact_lock(hashtext(a)); end loop;
end $$;

-- ── 5. The one-off import ────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- a way to reach someone, as an import left it: whose, its value, label, whether it is the main one, opted out, and found or given, as a code
create function public.lockedon_method_left(m public.crm_contact_methods) returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('id', m.id, 'as', public.lockedon_code(jsonb_build_array(m.contact_id, m.value, m.label, m.is_primary, m.opted_out_at, m.got)::text))
$$;
-- marks in the answer: how many do-not-contact marks the rows had, and what became of them (carried, waits in its row, asks in a row of its
-- own, kept: held by their LockedOn number, email or phone number, or none: nobody here, and only a name)
-- p: {rows: [{n, id, status, address, name, email, phone, dnc, client_id, appraisal_on, listed_on}], words: {status in lower case: lead | appr | list | out}, said_at}
create function public.lockedon_run(p jsonb, p_run uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare rows_ jsonb := p->'rows'; w jsonb := coalesce(p->'words', '{}'::jsonb); x jsonb; r jsonb; hs jsonb; res jsonb := '[]'::jsonb; cn jsonb := '{"here":0,"new":0,"check":0,"out":0}'; mk jsonb := '{"found":0,"carried":0,"waits":0,"asks":0,"kept":0,"none":0}'; es jsonb := '[]'::jsonb; said timestamptz; one text; s text;
begin
  if jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(rows_) is distinct from 'array' or jsonb_array_length(rows_) = 0 then raise exception 'There are no rows to look at'; end if;
  if jsonb_array_length(rows_) > 250 then raise exception 'That is too many rows at once. Bring in 250 at a time'; end if;   -- well inside the 8 seconds a call has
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
    x := (x - array['choices', 'stage', 'ak']) || jsonb_build_object('stage', s, 'dnc', public.lockedon_marked(x, 'dnc'));
    foreach one in array array['appraisal_on', 'listed_on'] loop
      if x ? one then begin perform (x->>one)::date; if x->>one !~ '^\d{4}-\d{2}-\d{2}$' then x := x - one; end if; exception when others then x := x - one; end; end if;
    end loop;
    r := public.lockedon_property_put(x, said, hs, 'file', p_run, false);
    if r ? 'homes' then hs := jsonb_set(jsonb_set(hs, array['k', r->'homes'->>'k'], coalesce(hs->'k'->(r->'homes'->>'k'), '[]'::jsonb) || (r->'homes'->'id')), array['s', r->'homes'->>'s'], coalesce(hs->'s'->(r->'homes'->>'s'), '[]'::jsonb) || (r->'homes'->'id')); end if;
    cn := jsonb_set(cn, array[r->>'is'], to_jsonb((cn->>(r->>'is'))::int + 1));
    if x->'dnc' = 'true'::jsonb then mk := jsonb_set(jsonb_set(mk, '{found}', to_jsonb((mk->>'found')::int + 1)), array[coalesce(r->>'dnc', 'none')], to_jsonb((mk->>coalesce(r->>'dnc', 'none'))::int + 1)); end if;
    if r ? 'entry' then es := es || (r->'entry'); end if;
    res := res || (jsonb_build_object('n', x->'n') || (r - array['homes', 'record', 'asks', 'entry']));
  end loop;
  -- what it made, kept by run, each blank it filled as this run leaves it. A file that changed nothing leaves nothing to undo
  if jsonb_array_length(es) > 0 then
    insert into public.lockedon_runs (id, at, rows, leads, made)
    select p_run, now(), jsonb_array_length(rows_), count(*) filter (where q.e->'made' ? 'lead'),
           jsonb_agg(case when q.e->'made'->'filled' ? 'methods' then jsonb_set(q.e, '{made,filled,methods}', (select coalesce(jsonb_agg(public.lockedon_method_left(m) order by m.id), '[]'::jsonb) from public.crm_contact_methods m where q.e->'made'->'filled'->'methods' ? m.id::text)) else q.e end order by q.o)
      from jsonb_array_elements(es) with ordinality q(e, o);
  end if;
  return jsonb_build_object('rows', res, 'counts', cn, 'marks', mk, 'mark', md5((select string_agg(concat_ws(':', q->>'n', q->>'is', q->>'person', q->>'why', q->>'dnc'), '|' order by o) from jsonb_array_elements(res) with ordinality z(q, o))));
end $$;
-- the check list: the import itself, done and then undone, so what it says is what Bring them in will do. Nothing is kept.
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
-- Bring them in: all of it or none, and only what the check list said (mark)
create function public.agent_lockedon_import(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb; run uuid := gen_random_uuid();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p->>'mark', '') = '' then raise exception 'Look at the check list first'; end if;
  r := public.lockedon_run(p, run);
  if r->>'mark' is distinct from p->>'mark' then raise exception 'Something changed since the check list. Look at it again, then bring them in'; end if;
  return r || jsonb_build_object('run', run);
end $$;

-- something else has been added to a row this made: any row that points at it, or the row itself, last written at a moment that is not one of
-- p_ok (this run's, and those of later imports already taken back out: all LockedOn's, none of them Tim's).
-- Every table that points at it is read from the catalogue, so a table added later is looked at too.
create function public.lockedon_touched(p_table regclass, p_id uuid, p_ok timestamptz[]) returns boolean language plpgsql stable security definer set search_path = public as $$
declare c record; hit boolean; t uuid;
begin
  execute format('select exists (select 1 from %s x where x.id = $1 and coalesce((to_jsonb(x)->>''updated_at'')::timestamptz, ''-infinity'') <> all ($2))', p_table) into hit using p_id, p_ok;
  if hit then return true; end if;
  for c in select k.conrelid::regclass t, a.attname from pg_constraint k join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1] where k.contype = 'f' and k.confrelid = p_table and k.conrelid <> 'public.lockedon_records'::regclass loop
    execute format('select exists (select 1 from %s x where x.%I = $1 and coalesce(to_jsonb(x)->>''updated_at'', to_jsonb(x)->>''created_at'', to_jsonb(x)->>''at'', ''-infinity'')::timestamptz <> all ($2))', c.t, c.attname) into hit using p_id, p_ok;
    if hit then return true; end if;
    if c.t = 'public.property_timelines'::regclass then
      for t in select id from public.property_timelines where property_id = p_id loop if public.lockedon_touched('public.property_timelines', t, p_ok) then return true; end if; end loop;
    end if;
  end loop;
  return false;
end $$;
-- refuse, saying where, when something else has been added; when it was only a later import, say that one goes first
create function public.lockedon_hold(p_table regclass, p_id uuid, p_ok timestamptz[], p_later timestamptz[], p_where text) returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.lockedon_touched(p_table, p_id, p_ok) then return; end if;
  if not public.lockedon_touched(p_table, p_id, p_ok || p_later) then raise exception 'A later import has added % too. Undo that one first', p_where; end if;
  raise exception 'Something has been added % since, so this import stays', p_where;
end $$;

-- Undo a run: every lead, place and person it made, and every blank it filled, while nothing else has been added to any of them and what it
-- filled is still as it left it. The newest goes first: while a later import still standing names a row, home, lead or person of this one's, this
-- one is refused. A row that waited in To check before it still waits, or, when this import answered it, the Undo is refused: its question is gone.
-- Every do-not-contact mark it brought outlives it (section 3's rule): on whoever it was carried to, waiting, or held. One that came with a name
-- alone has nowhere else to go, so that Undo is refused. Rows Tim has settled since are his, and stay.
create function public.agent_lockedon_undo(p_run uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare rn public.lockedon_runs; e jsonb; m jsonb; q jsonb; ok_ timestamptz[]; later timestamptz[]; leads_ uuid[]; people_ uuid[]; homes_ uuid[]; u uuid; cid uuid; lid uuid; mt public.crm_contact_methods; x public.lockedon_records; w public.lockedon_records; b jsonb;
  marks jsonb := '[]'::jsonb; ems text[] := '{}'; phs text[] := '{}'; cls text[] := '{}'; names_ text[]; no_ boolean; v text;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  select * into rn from public.lockedon_runs where id = p_run for update;
  if rn.id is null or rn.undone_at is not null then raise exception 'That import is not there now'; end if;
  perform set_config('app.lockedon_run', 'on', true);
  leads_ := array(select distinct (z->'made'->>'lead')::uuid from jsonb_array_elements(rn.made) z where z->'made' ? 'lead');
  people_ := array(select distinct (z->'made'->>'contact')::uuid from jsonb_array_elements(rn.made) z where z->'made' ? 'contact');
  homes_ := array(select distinct (z->'made'->>'property')::uuid from jsonb_array_elements(rn.made) z where z->'made' ? 'property');
  -- everything it made or was put on is held first, so a step being added at this moment is either seen below or refused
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
    -- (one he has taken off already is his, and there is nothing left to take back)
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
  -- the marked people it made, with all their mark came with: it is found its place once they are gone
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
        if no_ then cls := cls || (m->>'client_id'); end if;
      end if;
      if m ? 'name' then b := public.contact_change_state(cid, 'names', null); update public.crm_contacts set display_name = '' where id = cid and display_name <> '' and public.lockedon_code(display_name) = m->>'name';
        if found and not public.lockedon_just_made(cid) then perform public.contact_change_put(cid, 'names', null, 'LockedOn import undone', b, public.contact_change_state(cid, 'names', null)); end if; end if;
      for q in select z from jsonb_array_elements(coalesce(m->'methods', '[]'::jsonb)) z loop
        delete from public.crm_contact_methods where id = (q->>'id')::uuid and contact_id = cid returning * into mt;
        if mt.id is null then continue; end if;
        if no_ and mt.kind = 'email' then ems := ems || mt.value; elsif no_ then phs := phs || mt.value; end if;
        if not public.lockedon_just_made(cid) then perform public.contact_change_put(cid, 'method_remove', mt.id, 'LockedOn import undone: removed ' || public.contact_lbl(mt.value), to_jsonb(mt), '{}'::jsonb); end if;
      end loop;
    end if;
    if e->'made' ? 'lead' then delete from public.crm_property_links where property_id = (e->>'home')::uuid and source = 'lead' and role = 'owner' and created_at = rn.at; end if;
    -- LockedOn's own row: gone when this run was the first to say it, else as it was before. One that waited then waits still, and one that Tim
    -- or a later message has changed since stays
    select * into x from public.lockedon_records where id = (e->>'record')::uuid for update;
    if x.id is null or e->'was'->>'state' = 'check' then null;
    elsif not e ? 'was' then
      if x.run_id = rn.id then
        if x.state = 'check' and x.fields->>'dnc' = 'true' then marks := marks || (x.fields - 'choices'); end if;
        delete from public.lockedon_records where id = x.id; end if;
    elsif public.lockedon_as_left(x) = e->>'after' then
      if x.state = 'check' and x.fields->>'dnc' = 'true' then marks := marks || (x.fields - 'choices'); end if;   -- a mark this import left waiting in a row that was here before
      w := jsonb_populate_record(null::public.lockedon_records, e->'was');
      -- (a row that had no LockedOn number before, only the home's code: when a later file with none has made another by that code, this one keeps the number)
      update public.lockedon_records set lockedon_id = case when exists (select 1 from public.lockedon_records o where o.kind = x.kind and o.lockedon_id = w.lockedon_id and o.id <> x.id) then x.lockedon_id else w.lockedon_id end, fields = w.fields, status = w.status, stage = w.stage, said_at = w.said_at, state = w.state, reason = coalesce(w.reason, ''), asks = w.asks, digest = w.digest, run_id = w.run_id,
        property_id = (select p.id from public.properties p where p.id = w.property_id), lead_id = (select l.id from public.leads l where l.id = w.lead_id), contact_id = (select c.id from public.crm_contacts c where c.id = w.contact_id) where id = x.id;
    end if;
  end loop;
  delete from public.person_links where source = 'lead' and source_id = any (leads_);
  delete from public.person_links where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = any (leads_));
  delete from public.lead_people where lead_id = any (leads_);
  delete from public.leads where id = any (leads_);
  delete from public.crm_contacts where id = any (people_);
  delete from public.properties where id = any (homes_);
  -- nothing LockedOn said is left pointing at what has gone: such a home's row goes, and such a person is not in the portal
  delete from public.lockedon_records where kind = 'property' and state in ('matched', 'added') and property_id is null and lead_id is null;
  update public.lockedon_records set state = 'out', reason = 'Not in the portal', digest = '' where kind = 'client' and state = 'matched' and contact_id is null;
  -- a question about someone with nobody left to pick goes too, and its mark with the others (one with only a name has nowhere else to go, and waits on)
  for x in select * from public.lockedon_records k where k.kind = 'client' and k.state = 'check' and not (k.fields->>'dnc' = 'true' and public.lockedon_nameless(k.fields)) and not exists (select 1 from public.lockedon_who(k.fields, k.asks->0->'options')) for update loop
    if x.fields->>'dnc' = 'true' then marks := marks || x.fields; end if;
    if x.lockedon_id like 'mark:%' then delete from public.lockedon_records where id = x.id;
    else update public.lockedon_records set state = 'out', reason = 'Not in the portal', digest = '', asks = '[]'::jsonb, fields = fields - array['name', 'email', 'phone', 'client_id'] where id = x.id; end if;
  end loop;
  for b in select z from jsonb_array_elements(marks) z loop
    if public.lockedon_mark_put(b, public.lockedon_mark(b, null), rn.at, 'file') = 'none' then raise exception '% is marked do not contact, and LockedOn gave only their name. Taking this import out would lose the mark, so it stays', coalesce(nullif(b->>'name', ''), 'Someone'); end if;
  end loop;
  -- (one of those marks may have come with the name alone, before another row said who they are)
  foreach v in array names_ loop perform public.lockedon_mark_own(jsonb_build_object('name', v), rn.at, 'file', 'held'); end loop;
  foreach v in array cls loop perform public.lockedon_mark_hold(v, null, null, null); end loop;
  perform public.lockedon_mark_hold(null, ems, phs, null);
  update public.lockedon_runs set undone_at = now(), made = '[]'::jsonb where id = rn.id;
  return jsonb_build_object('undone', rn.rows, 'leads', cardinality(leads_), 'people', cardinality(people_), 'homes', cardinality(homes_));
end $$;

-- ── 6. To check ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- what waits for Tim (with the names and addresses its questions offer), the words chosen before, and the imports that can be undone
create function public.agent_lockedon() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return jsonb_build_object(
    'checks', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'kind', x.kind, 'status', coalesce(x.fields->>'status', x.status), 'stage', x.stage, 'alone', public.lockedon_alone(x),
        -- (the home it was like can go, when an import is undone or Tim removes it: there is nothing to compare it with then)
        'reason', case when x.reason ~ '^(Close to an address on record|LockedOn gave this same number to )' and not exists (select 1 from jsonb_array_elements(x.asks) a cross join lateral jsonb_array_elements_text(a->'options') i join public.properties p on p.id::text = i where a->>'ask' = 'property')
          then 'The home this was like is not here any more' else x.reason end, 'said_at', x.said_at, 'came', x.came, 'fields', x.fields - array['choices', 'ak', 'status'], 'lead_id', x.lead_id, 'property_id', x.property_id,
        'asks', (select coalesce(jsonb_agg(a || jsonb_build_object('options', case a->>'ask'
            when 'person' then (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'label', public.lockedon_name(c.id) || case when c.archived_at is null then '' else ' (archived)' end, 'likely', w.likely) order by w.likely desc, c.created_at, c.id), '[]'::jsonb)
                from public.lockedon_who(x.fields, a->'options') w join public.crm_contacts c on c.id = w.id where c.archived_at is null or x.fields->>'dnc' = 'true')
            when 'property' then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'label', p.address) order by p.created_at, p.id), '[]'::jsonb) from public.properties p where a->'options' ? p.id::text)
            else '[]'::jsonb end) order by o), '[]'::jsonb) from jsonb_array_elements(x.asks) with ordinality z(a, o))) order by x.said_at desc, x.created_at, x.id), '[]'::jsonb)
      from public.lockedon_records x where x.id in (select k.id from public.lockedon_records k where k.state = 'check' order by k.said_at desc, k.created_at, k.id limit 200)),
    'waiting', (select count(*) from public.lockedon_records where state = 'check'),
    'words', (select coalesce(jsonb_object_agg(q.w, q.stage), '{}'::jsonb) from (select distinct on (lower(x.status)) lower(x.status) w, x.stage from public.lockedon_records x where x.kind = 'property' and x.stage is not null and not public.lockedon_never(x.status) order by lower(x.status), x.updated_at desc, x.id) q),
    'runs', (select coalesce(jsonb_agg(jsonb_build_object('run', q.id, 'at', q.at, 'rows', q.rows, 'made', q.leads) order by q.n desc), '[]'::jsonb) from public.lockedon_runs q where q.undone_at is null));
end $$;

-- Tim's answers on one waiting row: {address, property (an id, or "different"), closed: "new", stage, person (an id, "new" or "none"), other
-- ("add" or "skip")}, one or more at a time; {seen: true}: noted, nothing to change; {out: true}: leave it out. On a marked row, {mark: [ids]}
-- says everyone the mark is for, archived or not: it goes on each, and one of them who is not archived is the row's person. {gone: true} beside
-- any of them: he has been told that the mark, with only a name, goes with this answer. Without it such a mark is kept as a question of its own.
create function public.agent_lockedon_settle(p_id uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare x public.lockedon_records; ch jsonb; r jsonb; hs jsonb; k text; v text; cid uuid; dnc boolean; out_ boolean; ms uuid[];
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  perform pg_advisory_xact_lock(hashtext('lockedon'));
  select * into x from public.lockedon_records where id = p_id for update;
  if x.id is null or x.state <> 'check' then raise exception 'That one is settled already'; end if;
  if coalesce(public.contact_bool(p, 'out'), false) or coalesce(public.contact_bool(p, 'seen'), false) then
    -- a mark waiting in it is carried when the person is certain now, and else keeps its own question, or its flag
    dnc := coalesce(x.fields->>'dnc' = 'true', false); out_ := coalesce(public.contact_bool(p, 'out'), false);
    if x.kind = 'property' then perform public.lockedon_mark_move(x, case when coalesce(public.contact_bool(p, 'gone'), false) then 'left' else 'ask' end); elsif dnc then perform public.lockedon_mark(x.fields, null); end if;
    -- (another address under a home's own id, left out: the row is still that home's)
    update public.lockedon_records set state = case when out_ and not (x.property_id is not null and x.asks @> '[{"ask":"property"}]') then 'out' else 'matched' end, reason = case when out_ then 'You left this out' else 'You have seen this' end, asks = '[]'::jsonb,
      fields = case when x.kind = 'client' then case when dnc then jsonb_build_object('dnc', true, 'left', true, 'by', to_jsonb(public.lockedon_by(x.fields))) else '{"left":true}'::jsonb end else x.fields - array['name', 'email', 'phone', 'client_id', 'address', 'dnc', 'choices', 'stage', 'status', 'ak'] end, digest = split_part(case when x.kind = 'client' then '' else digest end, ':', 1), run_id = null where id = x.id and state = 'check';
    return jsonb_build_object('is', case when coalesce(public.contact_bool(p, 'out'), false) then 'out' else 'here' end);
  end if;
  if p ? 'mark' then
    if x.fields->>'dnc' is distinct from 'true' or jsonb_typeof(p->'mark') is distinct from 'array' or jsonb_array_length(p->'mark') not between 1 and 20 then raise exception 'Choose one'; end if;
    ms := array(select c.id from public.crm_contacts c where p->'mark' ? c.id::text order by (c.archived_at is not null), c.created_at, c.id);
    if cardinality(ms) <> jsonb_array_length(p->'mark') then raise exception 'That person is not on record now'; end if;
    foreach cid in array ms loop perform public.lockedon_no_contact(cid, public.lockedon_text(x.fields, 'client_id', 200), x.fields); end loop;
    select c.id into cid from public.crm_contacts c where c.id = ms[1] and c.archived_at is null;
    if x.kind = 'property' then x.fields := x.fields - 'dnc'; update public.lockedon_records set fields = fields - 'dnc' where id = x.id;
      -- (with no LockedOn number, his answer is kept by just these details, so the same row again asks nothing)
      if public.lockedon_mark_key(x.fields) like 'mark:%' then
        insert into public.lockedon_records as q (kind, lockedon_id, fields, said_at, state, contact_id, came, digest) values ('client', public.lockedon_mark_key(x.fields), '{"dnc":true}', x.said_at, 'matched', ms[1], x.came, public.lockedon_details(x.fields) || '!')
        on conflict (kind, lockedon_id) do update set fields = excluded.fields, state = excluded.state, reason = '', asks = '[]'::jsonb, contact_id = excluded.contact_id, digest = excluded.digest;
      end if;
      if not p ? 'person' then p := p || jsonb_build_object('person', coalesce(cid::text, 'none')); end if;
    else
      if cardinality(ms) = 1 and cid is not null then perform public.lockedon_person_fill(cid, x.fields); end if;
      update public.lockedon_records set state = 'matched', reason = '', asks = '[]'::jsonb, contact_id = ms[1], fields = '{"dnc":true}'::jsonb where id = x.id;
      return jsonb_build_object('is', 'here', 'left', (select count(*) from public.lockedon_records where state = 'check'));
    end if;
  end if;
  if x.kind = 'client' and p ? 'person' then
    select c.id into cid from public.crm_contacts c where c.id::text = p->>'person' and c.archived_at is null; if cid is null then raise exception 'That person is not on record now'; end if;
    perform public.lockedon_person_fill(cid, x.fields);   -- (and the mark, when it has one)
    update public.lockedon_records set state = 'matched', reason = '', asks = '[]'::jsonb, contact_id = cid, fields = case when x.fields->>'dnc' = 'true' then '{"dnc":true}'::jsonb else '{}'::jsonb end where id = x.id;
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
  if ch->>'stage' = 'out' then return public.agent_lockedon_settle(p_id, '{"out":true}'::jsonb || case when coalesce(public.contact_bool(p, 'gone'), false) then '{"gone":true}'::jsonb else '{}'::jsonb end); end if;
  r := x.fields || jsonb_build_object('id', x.lockedon_id, 'status', coalesce(x.fields->>'status', x.status), 'choices', ch, 'gone', coalesce(public.contact_bool(p, 'gone'), false));
  hs := public.lockedon_homes();
  perform public.lockedon_take(jsonb_build_array(r || case when ch ? 'address' then jsonb_build_object('address', ch->>'address') else '{}'::jsonb end), hs);
  hs := public.lockedon_homes();
  r := public.lockedon_property_put(r, x.said_at, hs, x.came, x.run_id, true);
  return (r - array['homes', 'entry']) || jsonb_build_object('left', (select count(*) from public.lockedon_records where state = 'check'), 'lead_id', (select lead_id from public.lockedon_records where id = p_id));
end $$;

-- ── 7. "Same person" ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- 081's person_join_carry and person_join_take, with only the lines marked 082 added: when the newer record is put away, what LockedOn has said of
-- it goes to the one kept, and an import that filled the newer one can still be undone.
do $guard$ begin   -- (compared without their whole-line comments)
  if (select md5(regexp_replace(p.prosrc, E'\n[ \t]*--[^\n]*', '', 'g')) from pg_proc p where p.oid = to_regprocedure('public.person_join_carry(uuid,uuid)')) is distinct from '261b0eb20211333171f888d76c415961'
     or (select md5(regexp_replace(p.prosrc, E'\n[ \t]*--[^\n]*', '', 'g')) from pg_proc p where p.oid = to_regprocedure('public.person_join_take(uuid)')) is distinct from '31b7926c91a7576d649555350a5d5bd2' then
    raise exception 'STOPPED: person_join_carry or person_join_take is not the one 081 left, so 082 would undo a change to it. Nothing was changed. Read them again and put 082''s marked lines into them';
  end if;
end $guard$;
-- is a do-not-contact mark of LockedOn's on this person now (one Tim has lifted is not)
create function public.lockedon_marked_by(p_contact uuid) returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.crm_contacts c where c.id = p_contact and c.marketing_consent = 'opted_out' and (c.consent_source = 'LockedOn: do not contact'
    or exists (select 1 from public.lockedon_records x where x.kind = 'client' and x.contact_id = c.id and x.fields->>'dnc' = 'true')
    or exists (select 1 from public.crm_contact_changes h where h.contact_id = c.id and h.what = 'consent' and h.label = 'LockedOn says do not contact')))
$$;
-- "Same person", called by person_join_carry when the newer record is put away. LockedOn's rows about it, and the questions that offer it, are about the
-- one kept; its LockedOn number goes across when the one kept has none; a mark of LockedOn's on either is on the one kept, on every way to reach them (083
-- carries the answer itself, and an opt-out on an address both have). A run that filled the newer one now names the one kept, with what came
-- across at this very moment: what was there already is not the import's to take back. Someone a run made has been changed by the join, so that run stays
create function public.lockedon_join(p_dup uuid, p_target uuid) returns void language plpgsql set search_path = public as $$
declare d public.crm_contacts; x public.lockedon_records; y public.lockedon_records; m public.crm_contact_methods; o public.crm_contact_methods; rn record; e jsonb; f jsonb; q jsonb; es jsonb; ms jsonb; was_ text; mark boolean := public.lockedon_marked_by(p_dup) or public.lockedon_marked_by(p_target); moved boolean := false; t text := p_target::text;
begin
  select * into d from public.crm_contacts where id = p_dup;
  for x in select * from public.lockedon_records where contact_id = p_dup or position(p_dup::text in asks::text || fields::text) > 0 order by id for update loop
    was_ := public.lockedon_as_left(x);
    update public.lockedon_records set contact_id = case when contact_id = p_dup then p_target else contact_id end, asks = replace(asks::text, p_dup::text, t)::jsonb, fields = replace(fields::text, p_dup::text, t)::jsonb where id = x.id returning * into y;
    update public.lockedon_runs set made = replace(made::text, was_, public.lockedon_as_left(y))::jsonb where undone_at is null and position(was_ in made::text) > 0;
  end loop;
  if d.lockedon_client_id is not null then
    update public.crm_contacts set lockedon_client_id = d.lockedon_client_id where id = p_target and lockedon_client_id is null; moved := found;
    if moved then update public.crm_contacts set lockedon_client_id = null where id = p_dup; end if;
  end if;
  if mark then perform public.lockedon_no_contact(p_target, null); end if;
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
              -- one he has changed since the import still holds it (Undo says so)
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
  perform public.lockedon_join(p_dup, p_target);   -- 082: and what LockedOn has said of them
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
      -- their links, and the open questions that name the newer one (083 answers those, or has them name the one kept)
      perform 1 from public.person_links where contact_id = any (who) or (doubt_contact_id = l.contact_id and doubt is not null) for update nowait;
      perform 1 from public.crm_contact_methods where contact_id = any (who) for update nowait;
      perform 1 from public.crm_property_links where contact_id = any (who) for no key update nowait;
      perform 1 from public.crm_profiles where contact_id = any (who) for no key update nowait;
      perform 1 from public.qa_answers where contact_id = any (who) for no key update nowait;
      -- 082: LockedOn's rows about either, and the runs that name them (lockedon_join). Every import and message holds this lock from its start, so none is under way
      if not pg_try_advisory_xact_lock(hashtext('lockedon')) then raise exception using errcode = 'lock_not_available', message = 'LockedOn is busy'; end if;   -- 082
      perform 1 from public.lockedon_records where contact_id = any (who) or position(l.contact_id::text in asks::text || fields::text) > 0 for update nowait;   -- 082
      perform 1 from public.lockedon_runs where undone_at is null and position(l.contact_id::text in made::text) + position(l.doubt_contact_id::text in made::text) > 0 for update nowait;   -- 082
      -- the places the links are to (agent_lead_use_record holds a place, then its links), and the picture picked for the newer one
      perform 1 from public.properties where id = l.property_id or id in (select x.property_id from public.crm_property_links x where x.contact_id = l.contact_id) for key share nowait;
      perform 1 from public.property_documents d where d.id = (select c.card_doc_id from public.crm_contacts c where c.id = l.contact_id) for key share nowait;
      -- the newer one's own rows on files and Questions before we meet: person_carry_no (083) takes them for the archive, by contact_take (072)
      pps := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'property_people');
      pls := array(select x.source_id from public.person_links x where x.contact_id = l.contact_id and x.source = 'prelisting');
      perform 1 from public.prelistings where id = any (pls) for no key update nowait;
      perform 1 from public.properties where id in (select pl.property_id from public.prelistings pl where pl.id = any (pls)) for no key update nowait;
      -- the row the question is about, and for an agreement the file's rows its save writes too (agreement_person_after)
      if l.source = 'agreement_people' then
        perform 1 from public.agreement_people where id = l.source_id for no key update nowait;
        select a.property_id, y.legal_name into pid, nm from public.agreement_people y join public.agreements a on a.id = y.agreement_id where y.id = l.source_id;
        pps := pps || array(select x.id from public.property_people x where x.property_id = pid);
      elsif l.source = 'ql_listing' then perform 1 from public.ql_listings where id = l.source_id for no key update nowait;
      elsif l.source in ('lead', 'lead_person') then
        -- lead_person_join: this lead and any other either is on or told Tim about, and what goes with the duplicate
        perform 1 from public.leads x where x.contact_id = any (who) or x.told_by_contact_id = any (who) or (l.source = 'lead' and x.id = l.source_id)
          or x.id in (select y.lead_id from public.lead_people y where y.contact_id = any (who) or y.id = l.source_id) for no key update nowait;
        perform 1 from public.lead_people where contact_id = any (who) or id = l.source_id for update nowait;
        perform 1 from public.crm_relationships where from_contact_id = any (who) or to_contact_id = any (who) for no key update nowait;
        perform 1 from public.crm_tasks where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.crm_communication_links where contact_id = l.contact_id for no key update nowait;
        perform 1 from public.property_documents where contact_id = l.contact_id for no key update nowait;
      end if;
      perform 1 from public.property_people where id = any (pps) for no key update nowait;
      perform 1 from public.person_links where source = 'property_people' and source_id = any (pps) for update nowait;
      -- an agreement: whoever the file's rows are linked to, and their links to places (merge_property_person saves the file's row, and
      -- person_link_pp then writes its person: their names, a number, their link to the place). A goal: whoever it is connected with, who may be
      -- neither of the two (lead_stamp_connected writes the day they became a contact)
      if l.source in ('agreement_people', 'lead', 'lead_person') then
        if l.source = 'agreement_people' then them := array(select x.contact_id from public.person_links x where x.source = 'property_people' and x.source_id = any (pps) union select x.contact_id from public.property_people x where x.id = any (pps) and x.contact_id is not null);
        else them := array(select x.contact_id from public.leads x where x.contact_id is not null and x.id = case when l.source = 'lead' then l.source_id else (select y.lead_id from public.lead_people y where y.id = l.source_id) end); end if;
        perform 1 from public.crm_contacts where id = any (them) for update nowait;
        perform 1 from public.crm_property_links where contact_id = any (them) for no key update nowait;
      end if;
      -- person_find's own lock for each email of theirs (and for an agreement the emails on its rows, and its name): someone being found by it
      -- now is linked first, or is found after the join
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

-- ── 8. The feed ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- the secret the Zaps send, made here and never in the repository (052's app_secrets: no policies, nothing granted)
insert into public.app_secrets (name, value) values ('lockedon_feed', encode(extensions.gen_random_bytes(32), 'hex')) on conflict (name) do nothing;
-- and the key lockedon_code uses. Never change this one: the marks held by an email or a number could not be found again
insert into public.app_secrets (name, value) values ('lockedon_codes', encode(extensions.gen_random_bytes(32), 'hex')) on conflict (name) do nothing;

-- One message, from the edge function lockedon-feed (fn/lockedon_feed_handler.ts says each field, for whoever sets up the Zaps). The service
-- role only, and only with the secret. A repeat is harmless; an older message never overwrites a newer one.
create function public.lockedon_feed(p_secret text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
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
      if dnc then who := public.lockedon_mark(p - 'choices', rec.lead_id); perform public.lockedon_mark_put(p - 'choices', who, said, 'feed'); end if;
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
    ob := (p - 'choices') || jsonb_build_object('client_id', lid); dnc := dnc or public.lockedon_flagged(ob); dg := public.lockedon_details(ob) || case when dnc then '!' else '' end;
    -- a mark first, whatever else this message is
    who := case when dnc then public.lockedon_mark(ob, null) else public.lockedon_person_is(ob, null) end;
    if gone or (rec.id is not null and rec.said_at > said) then
      -- a row that waits already keeps what it says, and is marked
      if dnc and not who ? 'carried' and rec.state = 'check' then update public.lockedon_records set fields = fields || '{"dnc":true}' where id = rec.id;
      elsif dnc then perform public.lockedon_mark_put(ob, who, said, 'feed'); end if;
      return case when gone then '{"is":"out"}' else '{"is":"here","old":true}' end::jsonb;
    end if;
    if rec.id is not null and rec.digest = dg and rec.state <> 'out' and not (rec.state = 'matched' and rec.contact_id is null) then return '{"is":"here","same":true}'; end if;
    if who->>'is' = 'known' then perform public.lockedon_person_fill((who->>'id')::uuid, ob); end if;
    -- someone the portal does not have is not brought in by this: only the number is kept, with no name, email or phone, and their mark
    mk := public.lockedon_client_put(ob, lid, dnc, who, said, 'feed');
    return jsonb_build_object('is', case mk when 'known' then 'here' when 'check' then 'check' else 'out' end);
  end if;

  -- an open home visit: only for someone already here and certain. Anyone else's is dropped, and nothing of it is kept but a mark
  ob := p - 'choices'; dnc := dnc or public.lockedon_flagged(ob);
  who := case when dnc then public.lockedon_mark(ob, null) else public.lockedon_person_is(ob, null) end;
  if dnc then mk := public.lockedon_mark_put(ob, who, said, 'feed'); end if;
  if gone then return '{"is":"out"}'; end if;
  if who->>'is' <> 'known' then return jsonb_build_object('is', case when mk = 'asks' then 'check' else 'dropped' end); end if;
  cid := (who->>'id')::uuid; ad := public.lead_addr(public.lockedon_text(p, 'address', 300)); k := public.map_key(ad);
  begin d := (p->>'on')::date; exception when others then d := null; end;
  if d is null or d > (now() at time zone 'Pacific/Auckland')::date then return '{"refused":"on"}'; end if;
  if rec.id is not null and (rec.said_at > said or rec.digest = md5(concat_ws('|', cid, d, ad, p->>'property_id'))) then return '{"is":"here","same":true}'; end if;
  -- LockedOn's id for the home, trusted as a property's own message is: only with that home's address, or none, and never while Tim is being asked which home it is
  select q.property_id, public.map_key(h.address), not coalesce(ad = '' or k = public.map_key(h.address) or (q.state <> 'check' and q.fields->>'ak' = public.lockedon_code(coalesce(k, lower(ad)))), false) or q.asks @> '[{"ask":"property"}]' into pid, hk, clash
    from public.lockedon_records q join public.properties h on h.id = q.property_id where q.kind = 'property' and q.lockedon_id = public.lockedon_text(p, 'property_id', 200);
  clash := coalesce(clash, false); if clash then pid := null; end if;
  if pid is null and not clash and k is not null then
    x := array(select i::uuid from jsonb_array_elements_text(coalesce(hs->'k'->k, '[]'::jsonb)) i);
    if cardinality(x) = 1 then pid := x[1]; end if;
    -- a home the portal does not have: a place, as Interested in makes one (081), never a lead; only when the address is whole and like no other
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

-- ── 9. The pipeline, read once ───────────────────────────────────────────────────────────────────────────────────────────────────────
-- What the map, the suburbs and What's nearby need beyond agent_leads: the property files at Appraisal or Coming to market, each lead's timing,
-- LockedOn stage and address key, the points, the suburbs open buyers have recorded, and the background map's setting.
-- For Buyer-safe, which may only say a street or a suburb that is known to be one: suburbs, those in his Sales library and suburb lists; and
-- streets, the address keys of these homes whose street has a sale in the library.
--   appr: a property file with no countersigned agreement, up to its agreement. list: a countersigned agreement, not live yet.
-- p_near: a property, whatever its stage, to look around from.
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
      -- as a lead's tile says them (081): the first thing due, and the newest call, visit, message, email or letter
      'step', (select jsonb_build_object('id', t.id, 'title', t.title, 'due_at', t.due_at) from public.crm_tasks t where t.id = any (k.ids) order by t.due_at nulls last, t.id limit 1),
      'last_touch', (select max(m.occurred_at) from public.crm_communications m where m.channel not in ('note', 'sighting') and m.id in (select x.communication_id from public.crm_communication_links x where x.property_id = h.id or x.lead_id = any (o.lids) or x.contact_id = any (o.ids))),
      'find', lower(h.address) || coalesce((select ' ' || string_agg(public.person_find_text(u), ' ') from unnest(o.ids) u), '')) order by h.created_at desc, h.id), '[]'::jsonb) into hs
    from h
    -- whose home it is: the people on the file or its owners, never an interest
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

-- ── 10. Grants ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
revoke all on function public.agent_pipeline(uuid), public.agent_map_point(jsonb), public.agent_lockedon(), public.agent_lockedon_check(jsonb), public.agent_lockedon_import(jsonb), public.agent_lockedon_undo(uuid), public.agent_lockedon_settle(uuid, jsonb) from public, anon;
grant execute on function public.agent_pipeline(uuid), public.agent_map_point(jsonb), public.agent_lockedon(), public.agent_lockedon_check(jsonb), public.agent_lockedon_import(jsonb), public.agent_lockedon_undo(uuid), public.agent_lockedon_settle(uuid, jsonb) to authenticated;
revoke all on function public.lockedon_feed(text, jsonb) from public, anon, authenticated;
grant execute on function public.lockedon_feed(text, jsonb) to service_role;
-- internal: nobody calls these directly
revoke all on function public.map_key(text), public.map_key_street(text), public.map_point_put(text, text, double precision, double precision, text, text, jsonb), public.map_point_json(public.map_points), public.map_same_house(text, text), public.map_point_from_lookup(),
  public.lockedon_never(text), public.lockedon_text(jsonb, text, int), public.lockedon_word_stage(text), public.lockedon_name(uuid), public.lockedon_just_made(uuid), public.lockedon_homes(), public.lockedon_person_is(jsonb, uuid), public.lockedon_no_contact(uuid, text, jsonb), public.lockedon_mark_ways(uuid, jsonb),
  public.lockedon_person_fill(uuid, jsonb), public.lockedon_person_make(jsonb), public.lockedon_lead_person(uuid, uuid, text), public.lockedon_property_put(jsonb, timestamptz, jsonb, text, uuid, boolean), public.lockedon_take(jsonb, jsonb),
  public.lockedon_run(jsonb, uuid), public.lockedon_touched(regclass, uuid, timestamptz[]), public.lockedon_hold(regclass, uuid, timestamptz[], timestamptz[], text), public.lockedon_marked(jsonb, text), public.lockedon_flagged(jsonb), public.lockedon_code(text), public.lockedon_reach(text, text), public.lockedon_holders(text, text), public.lockedon_names(text), public.lockedon_who(jsonb, jsonb), public.lockedon_details(jsonb),
  public.lockedon_held(jsonb), public.lockedon_client_put(jsonb, text, boolean, jsonb, timestamptz, text), public.lockedon_mark_key(jsonb), public.lockedon_mark(jsonb, uuid), public.lockedon_mark_done(jsonb, uuid), public.lockedon_mark_put(jsonb, jsonb, timestamptz, text, text), public.lockedon_mark_move(public.lockedon_records, text), public.lockedon_mark_own(jsonb, timestamptz, text, text), public.lockedon_alone(public.lockedon_records), public.lockedon_away(uuid), public.lockedon_nameless(jsonb), public.lockedon_by(jsonb), public.lockedon_marked_by(uuid), public.lockedon_join(uuid, uuid), public.lockedon_mark_hold(text, text[], text[], uuid),
  public.lockedon_as_left(public.lockedon_records), public.lockedon_method_left(public.crm_contact_methods) from public, anon, authenticated;
