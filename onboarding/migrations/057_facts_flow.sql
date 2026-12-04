-- 057: Facts flow, part A (walk-through findings 1 to 4; Tim, 4 December 2026, 2:01pm "facts first", and 2:20pm on the room step
-- pictures: "1 yes 2 yes 3 yes - although allow for open plan and separate, or both 4 yes. Ok").
--
-- What changes:
--   * property_rooms gets one new column, cars: how many cars a garage takes (Tim's answer 2); first_visits gets own_counts, the counts
--     Tim set by hand on that visit. Nothing else on either table changes.
--   * The counts and extra spaces are worked out from the rooms (findings 1 and 2): bathrooms, ensuites, toilets, living and dining
--     areas (living, dining, family room, lounge and open plan, each one area: answer 3), garaging (the cars of each garage) and the
--     extra spaces. They are recorded as the visit's own entry, named "First visit: from your rooms". A count Tim set by hand on the
--     visit (named "First visit", as every hand tap has been since 031) always wins, until he presses Clear on it.
--   * Construction, Parking and Heating and insulation (the older boxes the property file and the agency agreement use: finding 4) are
--     put together from the visit's taps and the rooms' heating features, named "First visit: from your taps".
--   * Neither ever replaces what Tim typed on the property file, his draft agreement or his disclosures check answer: then the
--     worked-out value is only kept beside it (as profile_record's 'never'). A value from a record (the council, sales data) gives way,
--     as it does to a hand tap at the visit; an official figure from a title stays, as fv_record already ensures.
--   * Bedrooms are unchanged: still only Tim's call on each room (27 November 2026). Picking "Bedroom" as a room's sort is that call
--     (answer 1); the page sends it as tim_class, as before.
--
-- Additive: one column, new functions, and new versions of fv_rooms_profile, agent_fv_room and agent_fv_fact that keep everything they
-- did and add the above. Applying it writes nothing: values are worked out only when a room or a tap is next saved on a visit.

alter table public.property_rooms add column if not exists cars smallint check (cars between 0 and 20);
-- the counts Tim set by hand on this visit (so his own count holds even when it happens to match what the rooms say; review, 4 Dec)
alter table public.first_visits add column if not exists own_counts text[] not null default '{}';

-- what a room's sort makes it, as his call. His call decides what a room counts as (review, 4 December 2026): a room he calls a bedroom,
-- study, office, studio or sleepout when its sort doesn't make it one counts as that only (never also a living area or an extra space);
-- a room he calls Living counts as a living area (not also an extra space); a flexible room keeps its sort. fv_room_keeps says which.
create or replace function public.fv_sort_call(p_base text) returns text language sql immutable as $$
  select '{"bedroom": "bedroom", "living": "living", "open_plan": "living", "family_room": "living", "lounge": "living", "study": "study",
           "office": "office", "studio": "studio", "sleepout": "sleepout"}'::jsonb ->> p_base
$$;
create or replace function public.fv_room_keeps(p_base text, p_call text) returns boolean language sql immutable as $$
  select p_call is null or p_call = 'flexible' or p_call = public.fv_sort_call(p_base)
$$;
-- which rooms make which count (the page's FVC.roomDerived says the same)
create or replace function public.fv_room_counts_map() returns jsonb language sql immutable as $$
  select '{"pBath": ["bathroom"], "ensuites": ["ensuite"], "toilets": ["toilet"],
           "living_dining": ["living", "dining", "family_room", "lounge", "open_plan"]}'::jsonb
$$;
-- a room's sort, as the extra space it is (the Extra spaces tap list's own words)
create or replace function public.fv_room_extra_map() returns jsonb language sql immutable as $$
  select '{"flat": "Flat", "conservatory": "Conservatory or sunroom", "guest_house": "Guest house", "study": "Study", "gym": "Gym",
           "workshop": "Workshop", "rumpus": "Rumpus", "sleepout": "Sleepout", "sauna": "Sauna", "cinema": "Cinema", "games_room": "Games room",
           "studio": "Studio", "storage": "Storage", "attic": "Attic", "office": "Office", "library": "Library", "media_room": "Media room",
           "basement": "Basement", "cellar": "Cellar", "wine_cellar": "Wine cellar"}'::jsonb
$$;
-- the keys worked out from the rooms, and the older boxes put together from the taps
create or replace function public.fv_derived_keys() returns text[] language sql immutable as $$ select array['pBath', 'ensuites', 'toilets', 'living_dining', 'garaging', 'extra_spaces'] $$;
create or replace function public.fv_composed_keys() returns text[] language sql immutable as $$ select array['pBuild', 'pPark', 'pHeat'] $$;

-- one worked-out value for the visit. p_hand: whether a value Tim set by hand on this visit stands (then nothing changes). Recorded
-- through fv_record (chosen, the file following) only when nothing is chosen yet or what is chosen is this visit's own; otherwise it is
-- kept beside. A null clears the visit's own value where it is still the chosen one.
create or replace function public.fv_derive(p_property uuid, p_key text, p_value jsonb, p_visit uuid, p_name text, p_hand boolean) returns void
language plpgsql security definer set search_path = public as $$
declare last public.property_fact_values; cv public.property_fact_values; mine boolean;
begin
  if p_hand and exists (select 1 from public.first_visits where id = p_visit and p_key = any (own_counts)) then return; end if;   -- his own count holds
  if p_hand then
    -- a hand count saved before 057 (no own_counts yet): the visit's newest entry is his own tap
    select * into last from public.property_fact_values where property_id = p_property and key = p_key and source = 'tim' and source_ref = p_visit order by recorded_at desc, id desc limit 1;
    if last.id is not null and last.source_name = 'First visit' and last.value is not null then return; end if;   -- his own count holds
  end if;
  cv := public.fv_chosen(p_property, p_key);
  -- free to set: nothing chosen, this visit's own value, or a value from a record (council, sales data, the document reader), as a hand
  -- tap at the visit would replace it. What Tim typed on the file, his draft agreement or his disclosures check answer stays.
  mine := cv.id is null or (cv.source = 'tim' and cv.source_ref is not distinct from p_visit) or cv.source not in ('tim', 'agreement', 'inspection');
  if public.jblank(p_value) then
    if mine then perform public.fv_clear(p_property, p_key, p_visit, p_name); end if;
    return;
  end if;
  if mine then perform public.fv_record(p_property, p_key, p_value, p_visit, p_name);
  else
    select * into last from public.property_fact_values where property_id = p_property and key = p_key and source = 'tim' and source_ref = p_visit order by recorded_at desc, id desc limit 1;
    if last.id is null or (last.value #>> '{}') is distinct from (p_value #>> '{}') then
      perform public.profile_record(p_property, p_key, p_value, 'tim', p_visit, public.fv_today(), p_name, null, null, coalesce(auth.jwt()->>'email', 'agent'), 'never');
    end if;
  end if;
end $$;

-- "Brick and weatherboard; decramastic roof", "Double garage, 2 off-street parks", "2 heat pumps, woodburner; ceiling and underfloor
-- insulation; double glazing": the older boxes, from the visit's taps (whatever the profile has chosen for them) and the rooms' features
create or replace function public.fv_cap(s text) returns text language sql immutable as $$ select case when coalesce(s, '') = '' then null else upper(left(s, 1)) || substr(s, 2) end $$;
create or replace function public.fv_and(a text[]) returns text language sql immutable as $$
  select case when coalesce(array_length(a, 1), 0) = 0 then null when array_length(a, 1) = 1 then a[1]
              else array_to_string(a[1:array_length(a, 1) - 1], ', ') || ' and ' || a[array_length(a, 1)] end
$$;
create or replace function public.fv_list(p_property uuid, p_key text) returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array(select lower(e) from jsonb_array_elements_text(case when jsonb_typeof(f.value) = 'array' then f.value else '[]'::jsonb end) e), '{}')
    from (select (public.fv_chosen(p_property, p_key)).value) f
$$;
create or replace function public.fv_num(p_property uuid, p_key text) returns int language sql stable security definer set search_path = public as $$
  select case when (f.value #>> '{}') ~ '^\d{1,3}$' then (f.value #>> '{}')::int end from (select (public.fv_chosen(p_property, p_key)).value) f
$$;
create or replace function public.fv_compose(p_property uuid, p_visit uuid) returns void
language plpgsql security definer set search_path = public as $$
declare cl text[]; rf text[]; ins text[]; gl text[]; heat text[] := '{}'; g int; ps int; b text; pk text; h text; n int; f text; parts text[];
begin
  -- Construction
  cl := public.fv_list(p_property, 'cladding'); rf := public.fv_list(p_property, 'roofing');
  b := concat_ws('; ', public.fv_and(cl), case when array_length(rf, 1) > 0 then public.fv_and(rf) || ' roof' end);
  perform public.fv_derive(p_property, 'pBuild', to_jsonb(public.fv_cap(nullif(b, ''))), p_visit, 'First visit: from your taps', false);
  -- Parking
  g := public.fv_num(p_property, 'garaging'); ps := public.fv_num(p_property, 'parking_spaces');
  pk := concat_ws(', ', case when g = 1 then 'single garage' when g = 2 then 'double garage' when g > 2 then g || '-car garage' end,
                        case when ps = 1 then '1 off-street park' when ps > 1 then ps || ' off-street parks' end);
  perform public.fv_derive(p_property, 'pPark', to_jsonb(public.fv_cap(nullif(pk, ''))), p_visit, 'First visit: from your taps', false);
  -- Heating and insulation
  foreach f in array array['Heat pump', 'Woodburner', 'Fireplace', 'Panel heater', 'Underfloor heating'] loop
    select count(*) into n from public.property_rooms where property_id = p_property and archived_at is null and features ? f;
    if n = 1 or (n > 1 and f = 'Underfloor heating') then heat := heat || lower(f); elsif n > 1 then heat := heat || (n || ' ' || lower(f) || 's'); end if;
  end loop;
  ins := public.fv_list(p_property, 'insulation'); gl := public.fv_list(p_property, 'glazing');
  parts := array_remove(array[
    public.fv_and(heat),
    case when 'none seen' = any (ins) then 'no insulation seen'
         when array(select x from unnest(ins) x where x in ('ceiling', 'underfloor', 'walls')) <> '{}'
           then public.fv_and(array(select case x when 'walls' then 'wall' else x end from unnest(ins) x where x in ('ceiling', 'underfloor', 'walls'))) || ' insulation'
         when 'partial' = any (ins) then 'partial insulation' end,
    case when array_length(gl, 1) > 0 then public.fv_and(gl) || ' glazing' end], null);
  h := array_to_string(parts, '; ');
  perform public.fv_derive(p_property, 'pHeat', to_jsonb(public.fv_cap(nullif(h, ''))), p_visit, 'First visit: from your taps', false);
end $$;

-- the bedroom count and the room wording (as 031, unchanged), then the counts and extra spaces from the rooms, then the older boxes
create or replace function public.fv_rooms_profile(p_property uuid, p_visit uuid) returns void
language plpgsql security definer set search_path = public as $$
declare nb int; open_beds int; extras text; words text; parts text[]; m jsonb := public.fv_room_counts_map(); k text; n int; ex jsonb; cars int;
begin
  select count(*) filter (where tim_class = 'bedroom'), count(*) filter (where base = 'bedroom' and tim_class is null)
    into nb, open_beds from public.property_rooms where property_id = p_property and archived_at is null;
  if nb = 0 and (open_beds > 0 or not exists (select 1 from public.property_rooms where property_id = p_property and archived_at is null and (base = 'bedroom' or tim_class is not null))) then
    -- no call stands any more (every room taken off, or his call cleared): the visit's own count and wording go, unless Tim chose since
    perform public.fv_clear(p_property, 'pBed', p_visit, 'First visit: your call on each room');
    perform public.fv_clear(p_property, 'rooms_summary', p_visit, 'First visit: your call on each room');
  else
    select array_agg(case when s.n > 1 then s.n || ' ' || s.pl else s.one end order by s.o) into parts
      from (select tim_class, count(*) n, min(position) o,
                   case tim_class when 'flexible' then 'flexible room' else tim_class end one,
                   case tim_class when 'flexible' then 'flexible rooms' when 'study' then 'studies' when 'office' then 'offices' when 'studio' then 'studios' else 'sleepouts' end pl
              from public.property_rooms where property_id = p_property and archived_at is null and tim_class in ('study', 'office', 'studio', 'sleepout', 'flexible')
             group by tim_class) s;
    extras := case when parts is null then null when array_length(parts, 1) = 1 then parts[1]
                   else array_to_string(parts[1:array_length(parts, 1) - 1], ', ') || ' and ' || parts[array_length(parts, 1)] end;
    words := nb || ' bedroom' || case when nb = 1 then '' else 's' end || coalesce(' plus ' || extras, '');
    perform public.fv_record(p_property, 'pBed', to_jsonb(nb::text), p_visit, 'First visit: your call on each room');
    perform public.fv_record(p_property, 'rooms_summary', to_jsonb(words), p_visit, 'First visit: your call on each room');
  end if;
  -- the counts (none yet is left unsaid, never written as 0)
  for k in select jsonb_object_keys(m) loop
    select count(*) into n from public.property_rooms where property_id = p_property and archived_at is null
       and ((base in (select jsonb_array_elements_text(m -> k)) and public.fv_room_keeps(base, tim_class)) or (k = 'living_dining' and tim_class = 'living'));
    perform public.fv_derive(p_property, k, case when n > 0 then to_jsonb(n::text) end, p_visit, 'First visit: from your rooms', true);
  end loop;
  select sum(r.cars) into cars from public.property_rooms r where r.property_id = p_property and r.archived_at is null and r.base = 'garage' and r.cars > 0;
  perform public.fv_derive(p_property, 'garaging', case when cars > 0 then to_jsonb(cars::text) end, p_visit, 'First visit: from your rooms', true);
  select jsonb_agg(x.label order by x.o) into ex from (
    select public.fv_room_extra_map() ->> r.base as label, min(r.position) o from public.property_rooms r
     where r.property_id = p_property and r.archived_at is null and public.fv_room_extra_map() ? r.base
       and public.fv_room_keeps(r.base, r.tim_class) group by 1) x;
  perform public.fv_derive(p_property, 'extra_spaces', ex, p_visit, 'First visit: from your rooms', true);
  perform public.fv_compose(p_property, p_visit);
end $$;

-- one room, saved whole: as 031, with a garage's cars
create or replace function public.agent_fv_room(p_visit uuid, p_room jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v public.first_visits; r public.property_rooms; rid uuid; keys uuid[]; feats jsonb; cls text; nc int;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_room is null or jsonb_typeof(p_room) <> 'object' then raise exception 'Nothing to save'; end if;
  select * into v from public.first_visits where id = p_visit;
  if v.id is null then raise exception 'Visit not found'; end if;
  begin rid := (p_room->>'id')::uuid; exception when others then rid := null; end;
  if rid is null then raise exception 'The room needs its own key'; end if;
  select * into r from public.property_rooms where id = rid for update;
  if r.id is not null and r.property_id <> v.property_id then raise exception 'That room is on another property'; end if;
  cls := nullif(p_room->>'tim_class', '');
  if not public.room_class_ok(cls) then raise exception 'Choose bedroom, study, office, living, studio, sleepout or flexible room'; end if;
  feats := coalesce(p_room->'features', '[]'::jsonb);
  if jsonb_typeof(feats) <> 'array' or jsonb_array_length(feats) > 100 or exists (select 1 from jsonb_array_elements(feats) e where jsonb_typeof(e) <> 'string' or length(e #>> '{}') > 80) then raise exception 'Check the features'; end if;
  begin keys := coalesce(array(select (jsonb_array_elements_text(coalesce(p_room->'photo_keys', '[]'::jsonb)))::uuid), '{}'); exception when others then raise exception 'Check the photos'; end;
  if coalesce(array_length(keys, 1), 0) > 200 then raise exception 'Up to 200 photos a room'; end if;
  nc := null;
  if nullif(p_room->>'cars', '') is not null then
    if (p_room->>'cars') !~ '^\d{1,2}$' or (p_room->>'cars')::int > 20 then raise exception 'Cars: a number up to 20'; end if;
    nc := (p_room->>'cars')::int;
  end if;
  insert into public.property_rooms as x (id, property_id, first_visit_id, base, label, position, notes, measurements, features, use_now, tim_class, tim_note, vendor_view, photo_keys, cars, archived_at, created_by, updated_by)
  values (rid, v.property_id, v.id, coalesce(nullif(p_room->>'base', ''), 'other'), coalesce(nullif(left(trim(coalesce(p_room->>'label', '')), 60), ''), 'Room'),
          coalesce((p_room->>'position')::int, 0), nullif(left(p_room->>'notes', 20000), ''), nullif(left(p_room->>'measurements', 500), ''), feats,
          nullif(left(p_room->>'use_now', 500), ''), cls, nullif(left(p_room->>'tim_note', 4000), ''), nullif(left(p_room->>'vendor_view', 4000), ''), keys, nc,
          case when coalesce((p_room->>'archived')::boolean, false) then now() end, coalesce(auth.jwt()->>'email', 'agent'), coalesce(auth.jwt()->>'email', 'agent'))
  on conflict (id) do update set base = excluded.base, label = excluded.label, position = excluded.position, notes = excluded.notes, measurements = excluded.measurements,
    features = excluded.features, use_now = excluded.use_now, tim_class = excluded.tim_class, tim_note = excluded.tim_note, vendor_view = excluded.vendor_view,
    photo_keys = excluded.photo_keys, cars = case when p_room ? 'cars' then excluded.cars else x.cars end,
    archived_at = case when excluded.archived_at is null then null else coalesce(x.archived_at, excluded.archived_at) end,
    updated_at = now(), updated_by = excluded.updated_by;
  perform public.fv_rooms_profile(v.property_id, v.id);
  select * into r from public.property_rooms where id = rid;
  return to_jsonb(r);
end $$;

-- a fact from the tap lists: as 031. Then: a count he cleared goes back to what the rooms say, and the older boxes follow his taps.
create or replace function public.agent_fv_fact(p_visit uuid, p_key text, p_value jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v public.first_visits; vid uuid; val jsonb := p_value; cl boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_key = 'pBed' then raise exception 'Bedrooms come only from your call on each room'; end if;
  if not (p_key = any (public.fv_fact_keys())) then raise exception 'Not a fact the first visit records'; end if;
  if val is not null and (length(val::text) > 6000 or jsonb_typeof(val) not in ('string', 'number', 'array')) then raise exception 'Check the value'; end if;
  if val is not null and jsonb_typeof(val) = 'array' and exists (select 1 from jsonb_array_elements(val) e where jsonb_typeof(e) <> 'string' or length(e #>> '{}') > 120) then raise exception 'Check the list'; end if;
  if val is not null and jsonb_typeof(val) = 'number' then val := to_jsonb(val #>> '{}'); end if;   -- counts are kept as the file keeps them, as text
  select * into v from public.first_visits where id = p_visit;
  if v.id is null then raise exception 'Visit not found'; end if;
  perform 1 from public.properties where id = v.property_id for update;
  if public.jblank(val) or (jsonb_typeof(val) = 'array' and jsonb_array_length(val) = 0) or (jsonb_typeof(val) = 'string' and trim(val #>> '{}') = '') then
    cl := public.fv_clear(v.property_id, p_key, v.id, 'First visit');
    if p_key = any (public.fv_derived_keys()) then update public.first_visits set own_counts = array_remove(own_counts, p_key) where id = v.id; end if;
    if p_key in ('chattels_std', 'chattels_featured', 'chattels_removed') then perform public.fv_chattels_profile(v.property_id, v.id); end if;
    if p_key = any (public.fv_derived_keys()) and exists (select 1 from public.property_rooms where property_id = v.property_id) then perform public.fv_rooms_profile(v.property_id, v.id);
    elsif p_key in ('cladding', 'roofing', 'insulation', 'glazing', 'garaging', 'parking_spaces') then perform public.fv_compose(v.property_id, v.id); end if;
    return jsonb_build_object('key', p_key, 'cleared', cl);
  end if;
  vid := public.fv_record(v.property_id, p_key, val, v.id, 'First visit');
  if p_key = any (public.fv_derived_keys()) then
    update public.first_visits set own_counts = array_append(array_remove(own_counts, p_key), p_key) where id = v.id;
  end if;
  if p_key in ('chattels_std', 'chattels_featured', 'chattels_removed') then perform public.fv_chattels_profile(v.property_id, v.id); end if;   -- one chattels list
  if p_key in ('cladding', 'roofing', 'insulation', 'glazing', 'garaging', 'parking_spaces') then perform public.fv_compose(v.property_id, v.id); end if;
  return jsonb_build_object('key', p_key, 'value_id', vid,
    'chosen', exists (select 1 from public.property_profile where property_id = v.property_id and key = p_key and value_id = vid));
end $$;

revoke execute on function public.fv_sort_call(text), public.fv_room_keeps(text, text), public.fv_room_counts_map(), public.fv_room_extra_map(), public.fv_derived_keys(), public.fv_composed_keys(),
  public.fv_derive(uuid, text, jsonb, uuid, text, boolean), public.fv_cap(text), public.fv_and(text[]), public.fv_list(uuid, text), public.fv_num(uuid, text),
  public.fv_compose(uuid, uuid), public.fv_rooms_profile(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.agent_fv_room(uuid, jsonb), public.agent_fv_fact(uuid, text, jsonb) from public, anon;
grant execute on function public.agent_fv_room(uuid, jsonb), public.agent_fv_fact(uuid, text, jsonb) to authenticated;
