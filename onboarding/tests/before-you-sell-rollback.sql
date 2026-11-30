-- Rollback test for migration 047 (Before you sell, and the "as it is" estimate: new sends carry look 6, and a "prep" section is
-- sealed with only its items' vendor fields). Run with onboarding/tests/before-you-sell-rollback.js, which puts the whole migration
-- inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept. Lower case
-- reads as expected; CAPITALS mean something was wrong. Needs 033 to 046 and their stand-ins (local PostgreSQL only, never live).
-- Self-contained, invented data only (every name and address marked RB).
do $t$
declare out text := ''; x text; j jsonb; j0 jsonb; pid uuid; aid uuid; p jsonb;
  others_before text; acl_before text; acl_clean_before text; sb_before text; clean_before text; snaps_before text;
begin
  insert into public.properties (address) values ('RB 7 Prep Street, Rbvale') returning id into pid;
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB prep', 'RB 7 Prep Street, Rbvale', 'draft', '2026-11-20',
     '{"v":1,"header":"own","prep":[{"what":"RB paint the door","why":"RB first look","cost":"About $500","who":"RB painter","tag":"plan","secret":"RB-SETUP-ONLY"}]}',
     '{"ranges":[{"key":"A","option":"As it is","low":500000,"high":540000},{"key":"B","option":"With the work done","low":560000,"high":600000}]}',
     '[{"type":"prep","items":[{"what":"RB paint the door","why":"RB first look","cost":"About $500","who":"RB painter","tag":"plan","private":"RB-TIM-ONLY"},
        {"what":"RB tidy the garden","tag":"odd"},{"what":"  ","why":"RB no what, left out"},{"why":"RB missing what, left out"},"RB not an item",
        {"what":"RB clean windows","why":null,"cost":12,"who":"","tag":"rec"}]},
       {"type":"heading","text":"The price opinion"},{"type":"opinion"}]') returning id into aid;
  j0 := public.appraisal_snapshot_build(aid, null);
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean');
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_before from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_clean_before from pg_proc p where p.oid = 'public.appraisal_section_clean(jsonb)'::regprocedure;
  sb_before := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  clean_before := pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure);
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;

  $mig$__MIGRATION__$mig$;

  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  if x is distinct from acl_before then out := out || 'GRANTS OR SETTINGS CHANGED (BUILD); '; else out := out || 'build grants and settings kept; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_section_clean(jsonb)'::regprocedure;
  if x is distinct from acl_clean_before then out := out || 'GRANTS OR SETTINGS CHANGED (CLEAN); '; else out := out || 'clean grants and settings kept; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), '''v'', 1, ''look'', 6, ''title''', '''v'', 1, ''look'', 5, ''title''');
  if x = sb_before then out := out || 'the snapshot build: only look 6 changed from 046; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 047; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure), $b1$__B1__$b1$, '');
  if x = clean_before then out := out || 'the section clean: 041 plus only the prep block; '; else out := out || 'THE SECTION CLEAN CHANGED BEYOND 047; '; end if;
  j := public.appraisal_snapshot_build(aid, null);
  if (j0->'content'->>'look') = '5' and (j->'content'->>'look') = '6' then out := out || 'look 5 before, look 6 now; '; else out := out || 'LOOK WRONG: ' || coalesce(j->'content'->>'look', 'none') || '; '; end if;
  -- before 047 the prep section never reached a sealed copy; now it does, with only the vendor's fields
  if not exists (select 1 from jsonb_array_elements(j0->'content'->'sections') s where s->>'type' = 'prep') then out := out || 'before: no prep sealed; '; else out := out || 'PREP SEALED BEFORE 047; '; end if;
  select s into p from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'prep';
  if p = '{"type":"prep","items":[{"what":"RB paint the door","why":"RB first look","cost":"About $500","who":"RB painter","tag":"plan"},{"what":"RB tidy the garden","tag":"rec"},{"what":"RB clean windows","who":"","tag":"rec"}]}'::jsonb
    then out := out || 'prep sealed: the vendor''s fields only, no what left out, an odd tag as recommended; '; else out := out || 'PREP WRONG: ' || coalesce(p::text, 'none') || '; '; end if;
  if position('RB-TIM-ONLY' in (j->'content')::text) = 0 and position('RB-SETUP-ONLY' in (j->'content')::text) = 0 and position('missing what' in (j->'content')::text) = 0
    then out := out || 'nothing private sealed; '; else out := out || 'PRIVATE DATA SEALED; '; end if;
  -- the sections in order: prep directly above the price heading; the rest exactly as 046 sealed it
  if (j->'content'->'sections'->0->>'type') = 'prep' and (j->'content'->'sections'->1->>'text') = 'The price opinion'
     and ((j->'content') - 'look' - 'sections') = ((j0->'content') - 'look' - 'sections') and (j->'content'->'sections') - 0 = (j0->'content'->'sections')
     and j->'paths' = j0->'paths' and j->'left_out' = j0->'left_out'
    then out := out || 'everything else sealed as 046 sealed it, both ranges included; '; else out := out || 'THE CONTENT CHANGED BEYOND PREP AND LOOK; '; end if;
  -- the wording and contact checks reach the recommendations
  update public.appraisal_views set sections = '[{"type":"prep","items":[{"what":"RB call 021 555 1234 to book"}]}]' where id = aid;
  begin perform public.appraisal_snapshot_build(aid, null); out := out || 'A PHONE NUMBER IN PREP WAS SEALED; ';
  exception when others then if sqlerrm like '%phone number%' then out := out || 'a phone number in prep refused; '; else out := out || 'PREP CONTACT ERROR: ' || sqlerrm || '; '; end if; end;
  raise exception 'ROLLBACK %', out;
end $t$;
