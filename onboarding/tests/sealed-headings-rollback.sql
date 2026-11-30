-- Rollback test for migration 043 (a sent copy looks exactly as sealed: the headings). Run with
-- onboarding/tests/sealed-headings-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the
-- checks and then raises, which undoes it all. Nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong. Needs
-- 033 to 042 and their stand-ins. Self-contained, invented data only (every name and address marked RB).
do $t$
declare out text := ''; x text; j jsonb; pid uuid; aid uuid; hid uuid; old_snap uuid;
  others_before text; acl_before text; sb_before text; snaps_before text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  body text := E'Hello Robin,\n\n[the appraisal link]\n\nTim';
  secs jsonb := '[{"type":"heading","text":"  How I would SELL it "},{"type":"para","text":"RB words."},{"type":"heading","text":"How I would sell it, step by step"},{"type":"opinion","wording":"How buyers set the price. RB words."}]';
begin
  insert into public.properties (address) values ('RB 9 Heading Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB set-up', 'RB 9 Heading Street, Rbvale', 'Robin', 'draft', '{"v":1,"header":"own"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', secs) returning id into aid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB hand', 'RB 9 Heading Street, Rbvale', 'Robin', 'draft', '{}', '{}', secs) returning id into hid;
  -- a copy sealed before 043: its content never changes
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'RB before', body); old_snap := (j->>'snapshot_id')::uuid;
  execute 'reset role';
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_snapshot_build';
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_before from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  sb_before := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  select string_agg(to_jsonb(s)::text, '|' order by id) into snaps_before from public.appraisal_snapshots s;

  $mig$__MIGRATION__$mig$;

  select string_agg(to_jsonb(s)::text, '|' order by id) into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select content->'sections'->0->>'text' || '/' || coalesce(content->>'look', 'none') into x from public.appraisal_snapshots where id = old_snap;
  if x = '  How I would SELL it /none' then out := out || 'the copy sealed before 043 keeps its heading and has no look 2; '; else out := out || 'OLD COPY WRONG: ' || coalesce(x, '') || '; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> 'appraisal_snapshot_build';
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  if x is distinct from acl_before then out := out || 'GRANTS OR SETTINGS CHANGED; '; else out := out || 'grants and settings kept; '; end if;
  x := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  x := left(x, position('  -- 043: the headings about the seller' in x) - 1) || substr(x, position(E'  end if;\n  -- 041: an appraisal written' in x) + 10);
  x := replace(x, '''v'', 1, ''look'', 2, ''title''', '''v'', 1, ''title''');
  if x = sb_before then out := out || 'the snapshot build: only the heading and look 2 added; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 043; '; end if;
  -- built now: a set-up appraisal seals the new words, look 2; Tim's own heading that only contains the words is left alone
  j := public.appraisal_snapshot_build((select id from public.appraisal_views where title = 'RB set-up' and status = 'sent' limit 1), null);
  select string_agg(s->>'text', '|' order by i) into x from jsonb_array_elements(j->'content'->'sections') with ordinality as e(s, i) where s->>'type' = 'heading';
  if x = 'Recommended marketing method|How I would sell it, step by step' and (j->'content'->>'look') = '2' then out := out || 'set-up: sealed as Recommended marketing method, look 2; ';
    else out := out || 'SET-UP WRONG: ' || coalesce(x, '') || ' look ' || coalesce(j->'content'->>'look', 'none') || '; '; end if;
  j := public.appraisal_snapshot_build(hid, null);
  select string_agg(s->>'text', '|' order by i) into x from jsonb_array_elements(j->'content'->'sections') with ordinality as e(s, i) where s->>'type' = 'heading';
  if x = '  How I would SELL it |How I would sell it, step by step' then out := out || 'hand-loaded: Tim''s own wording kept; '; else out := out || 'HAND-LOADED CHANGED: ' || coalesce(x, '') || '; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
