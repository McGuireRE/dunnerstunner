-- Rollback test for migration 045 (the price evidence as a scatter: new sends carry look 4). Run with
-- onboarding/tests/scatter-look-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the
-- checks and then raises, which undoes it all. Nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong.
-- Needs 033 to 044 and their stand-ins (local PostgreSQL only, never live). Self-contained, invented data only (every name and
-- address marked RB).
do $t$
declare out text := ''; x text; j jsonb; j0 jsonb; pid uuid; aid uuid; c1 uuid; c2 uuid;
  others_before text; acl_before text; sb_before text; snaps_before text;
begin
  insert into public.properties (address) values ('RB 9 Scatter Street, Rbvale') returning id into pid;
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB scatter', 'RB 9 Scatter Street, Rbvale', 'draft', '2026-11-20', '{"v":1,"header":"own"}',
     '{"ranges":[{"key":"A","option":"As it is","low":555000,"high":595000},{"key":"B","option":"Renovated","low":585000,"high":625000}]}',
     '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_comps (appraisal_id, position, status, address, price, sold_on) values (aid, 1, 'sold', 'RB 1 Dot Road, Rbvale', 560000, '2026-08-01') returning id into c1;
  insert into public.appraisal_comps (appraisal_id, position, status, address, price, listed_on) values (aid, 2, 'listed', 'RB 2 Square Road, Rbvale', 579000, null) returning id into c2;
  insert into public.appraisal_comps (appraisal_id, position, status, address, price, sold_on, shown) values (aid, 3, 'sold', 'RB-HIDDEN 3 Ghost Lane, Rbvale', 999000, '2026-09-01', false);
  j0 := public.appraisal_snapshot_build(aid, null);
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_snapshot_build';
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_before from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  sb_before := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;

  $mig$__MIGRATION__$mig$;

  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_snapshot_build';
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  if x is distinct from acl_before then out := out || 'GRANTS OR SETTINGS CHANGED; '; else out := out || 'grants and settings kept; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), '''v'', 1, ''look'', 4, ''title''', '''v'', 1, ''look'', 3, ''title''');
  if x = sb_before then out := out || 'the snapshot build: only look 4 changed from 044; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 045; '; end if;
  j := public.appraisal_snapshot_build(aid, null);
  if (j0->'content'->>'look') = '3' and (j->'content'->>'look') = '4' then out := out || 'look 3 before, look 4 now; '; else out := out || 'LOOK WRONG: ' || coalesce(j->'content'->>'look', 'none') || '; '; end if;
  if (j->'content') - 'look' = (j0->'content') - 'look' and j->'paths' = j0->'paths' and j->'left_out' = j0->'left_out' then out := out || 'everything else sealed exactly as 044 sealed it; ';
    else out := out || 'THE CONTENT CHANGED BEYOND THE LOOK; '; end if;
  -- what the scatter draws is all sealed: the two ranges, the appraisal's date, each shown comparable's status, price and dates
  if jsonb_array_length(j->'content'->'fields'->'ranges') = 2 and (j->'content'->'fields'->'ranges'->1->>'high') = '625000' and (j->'content'->>'prepared_on') = '2026-11-20'
     and jsonb_array_length(j->'content'->'comps') = 2 and (j->'content'->'comps'->0->>'sold_on') = '2026-08-01' and (j->'content'->'comps'->0->>'price') = '560000'
     and (j->'content'->'comps'->1->>'status') = 'listed' and not ((j->'content'->'comps'->1) ? 'listed_on') and position('RB-HIDDEN' in (j->'content')::text) = 0
    then out := out || 'the scatter''s figures sealed: both ranges, the date, the shown two (never the hidden one); ';
    else out := out || 'SCATTER FIGURES WRONG: ' || (j->'content'->'comps')::text || '; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
