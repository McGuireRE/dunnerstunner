-- Rollback test for migration 044 (header clips play as supplied: each sealed header file carries its size, and the copy look 3). Run
-- with onboarding/tests/header-clip-play-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs
-- the checks and then raises, which undoes it all. Nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong.
-- Needs 033 to 043 and their stand-ins. Self-contained, invented data only (every name and address marked RB; the "clips" are a few
-- storage rows, never a library file).
do $t$
declare out text := ''; x text; j jsonb; pid uuid; aid uuid; bid uuid; ca uuid; ha uuid;
  others_before text; acl_before text; sb_before text; snaps_before text;
begin
  insert into public.properties (address) values ('RB 9 Clip Street, Rbvale') returning id into pid;
  insert into storage.objects (bucket_id, name, metadata) values ('header-library', 'clips/rb-big.mp4', '{"mimetype":"video/mp4","size":15000000}');
  insert into public.header_clips (title, path) values ('RB big aerial', 'clips/rb-big.mp4') returning id into ca;
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB library', 'RB 9 Clip Street, Rbvale', 'draft', jsonb_build_object('v', 1, 'header', 'claude', 'headerOpt', jsonb_build_object('clip', ca)), '{}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into storage.objects (bucket_id, name, metadata) values ('appraisal-video', 'appraisals/' || aid || '/header/library-' || ca || '.mp4', '{"mimetype":"video/mp4","size":15000000}');
  insert into public.appraisal_views (property_id, title, address, status, setup, fields, sections) values
    (pid, 'RB own', 'RB 9 Clip Street, Rbvale', 'draft', '{"v":1,"header":"own"}', '{}', '[]') returning id into bid;
  insert into storage.objects (bucket_id, name, metadata) values ('appraisal-video', 'appraisals/' || bid || '/header/rb-own.mp4', '{"mimetype":"video/mp4","size":4200000}');
  insert into public.appraisal_assets (appraisal_id, role, kind, bucket, path, file_name, mime_type) values (bid, 'header', 'video', 'appraisal-video', 'appraisals/' || bid || '/header/rb-own.mp4', 'rb-own.mp4', 'video/mp4') returning id into ha;
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'asset', 'asset', ha, 'kind', 'video', 'speed', 0.6)) where id = bid;
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', ca, 'kind', 'video', 'credit', 'DunedinNZ', 'speed', 0.6)) || sections where id = aid;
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
  x := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  x := replace(x, ', ''role'', a.role, ''bytes'', a.size_bytes)));', ', ''role'', a.role)));');
  x := replace(x, E'''role'', ''header'',\n        ''bytes'', (select hc.size_bytes from public.header_clips hc where hc.id = x::uuid))));', '''role'', ''header'')));');
  x := replace(x, '''v'', 1, ''look'', 3, ''title''', '''v'', 1, ''look'', 2, ''title''');
  if x = sb_before then out := out || 'the snapshot build: only the sizes and look 3 added; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 044; '; end if;
  j := public.appraisal_snapshot_build(aid, null);
  if (j->'content'->'assets'->(ca::text)->>'bytes') = '15000000' and (j->'content'->>'look') = '3' then out := out || 'a library clip: sealed with its size, look 3; ';
    else out := out || 'LIBRARY CLIP WRONG: ' || coalesce((j->'content'->'assets')::text, 'none') || '; '; end if;
  j := public.appraisal_snapshot_build(bid, null);
  if (j->'content'->'assets'->(ha::text)->>'bytes') = '4200000' then out := out || 'Tim''s own header: sealed with its size, read from storage; ';
    else out := out || 'OWN HEADER WRONG: ' || coalesce((j->'content'->'assets')::text, 'none') || '; '; end if;
  if (j->'content'->'sections'->0->>'speed') = '0.6' then out := out || 'the section''s own speed kept as stored (the page plays look 3 at 1x); '; else out := out || 'THE SECTION CHANGED; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
