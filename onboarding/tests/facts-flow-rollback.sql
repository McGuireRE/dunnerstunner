-- Rollback test for migration 057 (Facts flow, part A). Run with onboarding/tests/facts-flow-rollback.js, which puts the whole
-- migration inside the block, runs the checks and then raises, which undoes it all. Nothing is kept. The output is the exception
-- message: values in lower case; a line in CAPITALS means a value was wrong or something that should have been refused was allowed.
-- The agent is simulated with request.jwt.claims. Test properties use made-up addresses only; nothing sends email.
do $t$
declare out text := ''; r jsonb; fv1 uuid := gen_random_uuid(); fv2 uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); p2 uuid := gen_random_uuid();
  sig0 bigint; sigsha text; sig1 bigint; sigsha1 text; x text; n int; b1 uuid := gen_random_uuid(); b3 uuid := gen_random_uuid(); g1 uuid := gen_random_uuid();
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  room jsonb;
begin
  select count(*), md5(string_agg(snapshot_sha256, ',' order by id)) into sig0, sigsha from public.signatures;
  -- a property already on file: Tim typed its construction on the file, and the council gives one bathroom
  insert into public.properties (id, address) values (p2, '5 Facts Flow Lane, Rollbackville');
  perform public.profile_record(p2, 'pBuild', '"Timber frame, iron roof"', 'tim', null, '4 Dec 2026', 'Property file', null, null, 'test', 'tim');
  perform public.profile_record(p2, 'pBath', '"1"', 'council', null, '2026-2027', 'Dunedin City Council rates', '1', null, 'test', 'auto');

  execute $mig$__MIGRATION__$mig$;

  perform set_config('request.jwt.claims', agent, true);   -- run as the owner, so the checks can read the helpers; is_agent() reads the claims
  r := public.agent_fv_start(fv1, p1, '9 Facts Flow Road, Rollbackville', 'address', null, now());
  -- rooms, each picked by its sort (bedrooms and the studio carry his call)
  for room in select * from jsonb_array_elements(jsonb_build_array(
      jsonb_build_object('id', b1, 'base', 'bedroom', 'label', 'Bedroom', 'position', 1, 'tim_class', 'bedroom', 'features', '["Heat pump"]'::jsonb),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'bedroom', 'label', 'Bedroom 2', 'position', 2, 'tim_class', 'bedroom'),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'bathroom', 'label', 'Bathroom', 'position', 3),
      jsonb_build_object('id', b3, 'base', 'bathroom', 'label', 'Bathroom 2', 'position', 4),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'ensuite', 'label', 'Ensuite', 'position', 5),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'toilet', 'label', 'Toilet', 'position', 6),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'open_plan', 'label', 'Open plan living', 'position', 7, 'tim_class', 'living', 'features', '["Heat pump", "Woodburner"]'::jsonb),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'lounge', 'label', 'Lounge', 'position', 8, 'tim_class', 'living'),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'family_room', 'label', 'Family room', 'position', 9, 'tim_class', 'living'),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'kitchen', 'label', 'Kitchen', 'position', 10),
      jsonb_build_object('id', g1, 'base', 'garage', 'label', 'Garage', 'position', 11, 'cars', 2),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'studio', 'label', 'Studio', 'position', 12, 'tim_class', 'studio'),
      jsonb_build_object('id', gen_random_uuid(), 'base', 'wine_cellar', 'label', 'Wine cellar', 'position', 13))) loop
    perform public.agent_fv_room(fv1, room);
  end loop;
  x := concat_ws(' ', 'beds=' || ((public.fv_chosen(p1, 'pBed')).value #>> '{}'), 'words=' || ((public.fv_chosen(p1, 'rooms_summary')).value #>> '{}'),
    'bath=' || ((public.fv_chosen(p1, 'pBath')).value #>> '{}'), 'ens=' || ((public.fv_chosen(p1, 'ensuites')).value #>> '{}'), 'wc=' || ((public.fv_chosen(p1, 'toilets')).value #>> '{}'),
    'living=' || ((public.fv_chosen(p1, 'living_dining')).value #>> '{}'), 'garage=' || ((public.fv_chosen(p1, 'garaging')).value #>> '{}'), 'extra=' || ((public.fv_chosen(p1, 'extra_spaces')).value::text));
  out := out || 'rooms: ' || x || '; ';
  if x <> 'beds=2 words=2 bedrooms plus studio bath=2 ens=1 wc=1 living=3 garage=2 extra=["Studio", "Wine cellar"]' then out := out || 'COUNTS WRONG; '; end if;
  if (select source_name from public.fv_chosen(p1, 'pBath')) <> 'First visit: from your rooms' then out := out || 'NOT MARKED FROM YOUR ROOMS; '; end if;
  if (select ticked from public.property_profile where property_id = p1 and key = 'pBath') is not true then out := out || 'COUNT NOT CHOSEN AS HIS; '; end if;
  -- the property file follows
  if (select description->>'pBath' from public.properties where id = p1) is distinct from '2' then out := out || 'FILE BATHROOMS NOT 2: ' || coalesce((select description->>'pBath' from public.properties where id = p1), 'null') || '; '; end if;

  -- his own count wins: toilets 3 by hand, then another toilet room: still 3; Clear: back to the rooms (2)
  perform public.agent_fv_fact(fv1, 'toilets', '"3"');
  perform public.agent_fv_room(fv1, jsonb_build_object('id', gen_random_uuid(), 'base', 'toilet', 'label', 'Toilet 2', 'position', 14));
  x := (public.fv_chosen(p1, 'toilets')).value #>> '{}'; out := out || 'hand toilets after a new room=' || x || '; ';
  if x <> '3' then out := out || 'HAND COUNT LOST; '; end if;
  perform public.agent_fv_fact(fv1, 'toilets', null);
  x := (public.fv_chosen(p1, 'toilets')).value #>> '{}'; out := out || 'after clear=' || coalesce(x, 'none') || '; ';
  if x is distinct from '2' then out := out || 'CLEAR DID NOT GO BACK TO THE ROOMS; '; end if;
  -- a bathroom taken off: 1; the other too: no count said (never 0)
  perform public.agent_fv_room(fv1, (select to_jsonb(r0) || '{"archived": true}'::jsonb from public.property_rooms r0 where id = b3));
  out := out || 'bath after one off=' || ((public.fv_chosen(p1, 'pBath')).value #>> '{}') || '; ';
  perform public.agent_fv_room(fv1, (select to_jsonb(r0) || '{"archived": true}'::jsonb from public.property_rooms r0 where base = 'bathroom' and property_id = p1 and archived_at is null));
  x := (public.fv_chosen(p1, 'pBath')).value #>> '{}'; out := out || 'bath after both off=' || coalesce(x, 'none') || '; ';
  if x is not null then out := out || 'A ZERO OR STALE BATHROOM COUNT STANDS; '; end if;
  -- cars kept when a later save leaves them out; a bad number refused
  perform public.agent_fv_room(fv1, (select to_jsonb(r0) - 'cars' from public.property_rooms r0 where id = g1));
  if (select cars from public.property_rooms where id = g1) is distinct from 2 then out := out || 'CARS LOST; '; end if;
  begin perform public.agent_fv_room(fv1, jsonb_build_object('id', gen_random_uuid(), 'base', 'garage', 'label', 'Garage 2', 'cars', 'lots')); out := out || 'BAD CARS ALLOWED; ';
  exception when others then out := out || 'bad cars refused (' || sqlerrm || '); '; end;

  -- review, 4 Dec: his count holds even when it matched the rooms when he set it
  perform public.agent_fv_fact(fv1, 'ensuites', '"1"');
  perform public.agent_fv_room(fv1, jsonb_build_object('id', gen_random_uuid(), 'base', 'ensuite', 'label', 'Ensuite 2', 'position', 15));
  x := (public.fv_chosen(p1, 'ensuites')).value #>> '{}'; out := out || 'hand ensuites (matched the rooms) after another=' || x || '; ';
  if x <> '1' then out := out || 'A MATCHING HAND COUNT WAS LOST; '; end if;
  -- a lounge he calls a bedroom counts as a bedroom only, never also as a living area or an extra space; a study he calls a bedroom likewise
  perform public.agent_fv_room(fv1, jsonb_build_object('id', gen_random_uuid(), 'base', 'lounge', 'label', 'Lounge 2', 'position', 16, 'tim_class', 'bedroom'));
  perform public.agent_fv_room(fv1, jsonb_build_object('id', gen_random_uuid(), 'base', 'study', 'label', 'Study', 'position', 17, 'tim_class', 'bedroom'));
  x := 'beds=' || ((public.fv_chosen(p1, 'pBed')).value #>> '{}') || ' living=' || ((public.fv_chosen(p1, 'living_dining')).value #>> '{}') || ' extra=' || ((public.fv_chosen(p1, 'extra_spaces')).value::text);
  out := out || 'called a bedroom: ' || x || '; ';
  if x <> 'beds=4 living=3 extra=["Studio", "Wine cellar"]' then out := out || 'A ROOM COUNTED TWICE; '; end if;
  -- a dining room he calls Living is still a living area; a rumpus he calls a flexible room stays an extra space (re-review, 4 Dec)
  perform public.agent_fv_room(fv1, jsonb_build_object('id', gen_random_uuid(), 'base', 'dining', 'label', 'Dining', 'position', 18, 'tim_class', 'living'));
  perform public.agent_fv_room(fv1, jsonb_build_object('id', gen_random_uuid(), 'base', 'rumpus', 'label', 'Rumpus', 'position', 19, 'tim_class', 'flexible'));
  x := 'living=' || ((public.fv_chosen(p1, 'living_dining')).value #>> '{}') || ' extra=' || ((public.fv_chosen(p1, 'extra_spaces')).value::text);
  out := out || 'living and flexible calls: ' || x || '; ';
  if x <> 'living=4 extra=["Studio", "Wine cellar", "Rumpus"]' then out := out || 'CALLS COUNTED WRONG; '; end if;

  -- the older boxes from his taps
  perform public.agent_fv_fact(fv1, 'cladding', '["Brick", "Weatherboard"]');
  perform public.agent_fv_fact(fv1, 'roofing', '["Decramastic"]');
  perform public.agent_fv_fact(fv1, 'parking_spaces', '"2"');
  perform public.agent_fv_fact(fv1, 'insulation', '["Ceiling", "Underfloor"]');
  perform public.agent_fv_fact(fv1, 'glazing', '["Double"]');
  x := concat_ws(' | ', (public.fv_chosen(p1, 'pBuild')).value #>> '{}', (public.fv_chosen(p1, 'pPark')).value #>> '{}', (public.fv_chosen(p1, 'pHeat')).value #>> '{}');
  out := out || 'boxes: ' || x || '; ';
  if x <> 'Brick and weatherboard; decramastic roof | Double garage, 2 off-street parks | 2 heat pumps and woodburner; ceiling and underfloor insulation; double glazing'
    then out := out || 'BOXES WRONG; '; end if;
  if (select description->>'pBuild' from public.properties where id = p1) is distinct from 'Brick and weatherboard; decramastic roof' then out := out || 'FILE CONSTRUCTION NOT FILLED; '; end if;
  -- his own edit on the file wins: he types Parking, then taps another park at the visit: his words stay, the visit's beside
  perform public.profile_record(p1, 'pPark', '"Double garage plus boat parking"', 'tim', null, '4 Dec 2026', 'Property file', null, null, 'test', 'tim');
  perform public.agent_fv_fact(fv1, 'parking_spaces', '"3"');
  x := (public.fv_chosen(p1, 'pPark')).value #>> '{}'; out := out || 'parking after his edit=' || x || '; ';
  if x <> 'Double garage plus boat parking' then out := out || 'HIS PARKING WAS REPLACED; '; end if;
  if not exists (select 1 from public.property_fact_values where property_id = p1 and key = 'pPark' and value #>> '{}' = 'Double garage, 3 off-street parks') then out := out || 'NOTHING KEPT BESIDE; '; end if;

  -- a property on file: what Tim typed stays; the council's bathroom count gives way to the rooms
  r := public.agent_fv_start(fv2, p2, '5 Facts Flow Lane, Rollbackville', 'address', null, now());
  perform public.agent_fv_fact(fv2, 'cladding', '["Brick"]');
  perform public.agent_fv_room(fv2, jsonb_build_object('id', gen_random_uuid(), 'base', 'bathroom', 'label', 'Bathroom', 'position', 1));
  perform public.agent_fv_room(fv2, jsonb_build_object('id', gen_random_uuid(), 'base', 'bathroom', 'label', 'Bathroom 2', 'position', 2));
  x := ((public.fv_chosen(p2, 'pBuild')).value #>> '{}') || ' / bath=' || ((public.fv_chosen(p2, 'pBath')).value #>> '{}');
  out := out || 'on file: ' || x || '; ';
  if x <> 'Timber frame, iron roof / bath=2' then out := out || 'ON-FILE RULES WRONG; '; end if;
  -- nothing on another property moved; signatures unchanged
  select count(*), md5(string_agg(snapshot_sha256, ',' order by id)) into sig1, sigsha1 from public.signatures;
  if sig1 <> sig0 or sigsha1 is distinct from sigsha then out := out || 'SIGNATURES CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
