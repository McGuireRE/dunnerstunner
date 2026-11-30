-- Rollback test for migration 046 (the wording about the seller: new sends carry look 5, and the words the set-up wrote before are
-- sealed with the new words). Run with onboarding/tests/wording-look-rollback.js, which puts the whole migration inside the block, so
-- one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept. Lower case reads as expected;
-- CAPITALS mean something was wrong. Needs 033 to 045 and their stand-ins (local PostgreSQL only, never live). Self-contained,
-- invented data only (every name and address marked RB).
do $t$
declare out text := ''; x text; j jsonb; j0 jsonb; pid uuid; aid uuid; hid uuid; k text; want text; mt text;
  others_before text; acl_before text; sb_before text; snaps_before text;
begin
  insert into public.properties (address) values ('RB 5 Wording Street, Rbvale') returning id into pid;
  -- written from its set-up before 046: every stored old phrase, and Tim's own words beside them
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB wording', 'RB 5 Wording Street, Rbvale', 'draft', '2026-11-20', '{"v":1,"header":"own"}',
     '{"ranges":[{"key":"A","option":"Your home","low":555000,"high":595000}],"method":{"name":"Deadline sale","key":"deadline","text":"I''d recommend a deadline sale, with offers due after the third open home, once the first wave of buyers has been through."}}',
     '[{"type":"heading","text":"My opinion of price"},{"type":"opinion","wording":"My job is to keep every genuine buyer RB."},{"type":"heading","text":"  my OPINION of price "},
       {"type":"list","ordered":true,"items":["Your home goes to market RB","Offers any time: I bring every one to you","RB Tim''s own step: I bring every one to you myself"]},
       {"type":"list","ordered":false,"items":[]},
       {"type":"heading","text":"Every way to sell, explained"},{"type":"para","text":"Whichever way you choose, you should know how each one works. My recommendation is marked."},
       {"type":"para","text":"RB My recommendation is marked, in Tim''s own words."},{"type":"heading","text":"My opinion of price, RB own"},
       {"type":"home","stage":2,"label":"A mockup of how your listing could look, to show you how I would present your home. It is not live, and nothing has been advertised.","photos":[],"details":[],"ad":{"title":"RB ad","paras":["RB para"]}}]') returning id into aid;
  -- hand-loaded (no set-up): Tim's own words, never changed
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB hand', 'RB 5 Wording Street, Rbvale', 'draft', '2026-11-20', '{}',
     '{"method":{"name":"Auction","key":"auction","text":"I''d recommend an auction in week 4, while the first wave of buyers is at its strongest."}}',
     '[{"type":"heading","text":"My opinion of price"},{"type":"para","text":"Whichever way you choose, you should know how each one works. My recommendation is marked."}]') returning id into hid;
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
  x := replace(replace(replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), $b1$__B1__$b1$, ''), $b2$__B2__$b2$, ''),
    '''v'', 1, ''look'', 5, ''title''', '''v'', 1, ''look'', 4, ''title''');
  if x = sb_before then out := out || 'the snapshot build: 045 plus only the two 046 blocks and look 5; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 046; '; end if;
  j := public.appraisal_snapshot_build(aid, null);
  if (j0->'content'->>'look') = '4' and (j->'content'->>'look') = '5' then out := out || 'look 4 before, look 5 now; '; else out := out || 'LOOK WRONG: ' || coalesce(j->'content'->>'look', 'none') || '; '; end if;
  -- the stored old words, sealed with the new; Tim's own words kept
  x := (j->'content'->'sections')::text;
  if (j->'content'->'sections'->0->>'text') = 'The price opinion' and (j->'content'->'sections'->2->>'text') = 'The price opinion'
     and (j->'content'->'sections'->3->'items') = '["Your home goes to market RB", "Offers any time: every one is brought to you", "RB Tim''s own step: I bring every one to you myself"]'::jsonb
     and (j->'content'->'sections'->4->'items') = '[]'::jsonb
     and (j->'content'->'sections'->6->>'text') = 'Whichever way you choose, you should know how each one works. The recommended method is marked.'
     and (j->'content'->'sections'->7->>'text') = 'RB My recommendation is marked, in Tim''s own words.' and (j->'content'->'sections'->8->>'text') = 'My opinion of price, RB own'
     and (j->'content'->'sections'->9->>'label') = 'A mockup of how your listing could look, to show how your home could be presented. It is not live, and nothing has been advertised.'
     and (j->'content'->'sections'->1->>'wording') = 'My job is to keep every genuine buyer RB.'
    then out := out || 'stored words sealed new, Tim''s own and My job kept; '; else out := out || 'STORED WORDS WRONG: ' || x || '; '; end if;
  if (j->'content'->'fields'->'method'->>'text') = 'A deadline sale is recommended, with offers due after the third open home, once the first wave of buyers has been through.'
    then out := out || 'deadline sentence sealed new; '; else out := out || 'DEADLINE WRONG: ' || coalesce(j->'content'->'fields'->'method'->>'text', 'none') || '; '; end if;
  -- everything else exactly as 045 sealed it
  if ((j->'content') - 'look' - 'sections' - 'fields') = ((j0->'content') - 'look' - 'sections' - 'fields') and (j->'content'->'fields'->'ranges') = (j0->'content'->'fields'->'ranges')
     and jsonb_array_length(j->'content'->'sections') = jsonb_array_length(j0->'content'->'sections') and j->'paths' = j0->'paths' and j->'left_out' = j0->'left_out'
    then out := out || 'everything else sealed as 045 sealed it; '; else out := out || 'THE CONTENT CHANGED BEYOND THE WORDS; '; end if;
  -- each method's set-up sentence, and Tim's own sentence never changed
  for k, mt, want in values
    ('tender', 'I''d recommend a tender, closing in week 4, once the first wave of buyers has been through.', 'A tender is recommended, closing in week 4, once the first wave of buyers has been through.'),
    ('auction', 'I''d recommend an auction in month 2, while the first wave of buyers is at its strongest.', 'An auction is recommended in month 2, while the first wave of buyers is at its strongest.'),
    ('eoi', 'I''d recommend expressions of interest, closing after the second open home, so we can work with the best of the buyers on the terms.', 'Expressions of interest are recommended, closing after the second open home, so we can work with the best of the buyers on the terms.'),
    ('negotiation', 'I''d recommend selling by negotiation, so buyers can make offers as soon as they are ready.', 'Selling by negotiation is recommended, so buyers can make offers as soon as they are ready.'),
    ('deadline', 'I''d recommend a deadline sale, with offers due RB Friday, because Tim says so.', 'I''d recommend a deadline sale, with offers due RB Friday, because Tim says so.'),
    ('auction', 'I''d recommend an auction in week 4, while the first wave of buyers is at its strongest. RB more.', 'I''d recommend an auction in week 4, while the first wave of buyers is at its strongest. RB more.')
  loop
    update public.appraisal_views set fields = jsonb_set(fields, '{method}', jsonb_build_object('name', k, 'key', k, 'text', mt)) where id = aid;
    x := public.appraisal_snapshot_build(aid, null)->'content'->'fields'->'method'->>'text';
    if x is distinct from want then out := out || 'METHOD ' || k || ' WRONG: ' || coalesce(x, 'none') || '; '; end if;
  end loop;
  out := out || 'each method checked; ';
  -- hand-loaded: Tim's own words, as stored
  j := public.appraisal_snapshot_build(hid, null);
  if (j->'content'->'sections'->0->>'text') = 'My opinion of price' and (j->'content'->'sections'->1->>'text') like '%My recommendation is marked.'
     and (j->'content'->'fields'->'method'->>'text') like 'I''d recommend an auction%' and (j->'content'->>'look') = '5'
    then out := out || 'hand-loaded kept as Tim wrote it; '; else out := out || 'HAND-LOADED CHANGED: ' || (j->'content')::text || '; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
