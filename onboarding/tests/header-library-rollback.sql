-- Rollback test for migration 041 (the header library). Run with onboarding/tests/header-library-rollback.js, which puts the whole
-- migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. Nothing is kept. The
-- output is the exception message: lower case reads as expected; a line in CAPITALS means something was wrong. Needs 033 to 040 and
-- their stand-ins (tests/appraisal-send-standin.sql says how the stand-in is built; then 037, 039 and 040). Self-contained: it makes
-- every row it needs (invented data only, every name and address marked RB; the "clips" are a few invented bytes' worth of storage
-- rows, never a library file). The agent is the first row of public.agents, as in 032's to 040's tests.
do $t$
declare out text := ''; x text; x2 text; j jsonb; ss jsonb; r record; n int; pid uuid; aid uuid; aid2 uuid; aid3 uuid; ca uuid; cb uuid; cc uuid; sid uuid;
  build_before text; clean_before text; others_before text; acl_before text; views_before text; pols_before text; buckets_before text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  vendor text := json_build_object('email', 'rb-owner@example.com', 'sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text;
  body text := E'Hello Robin,\n\n[the appraisal link]\n\nTim';
begin
  insert into public.properties (address) values ('RB 9 Header Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role, source) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner', 'agreement');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB header', 'RB 9 Header Street, Rbvale', 'Robin', 'draft', '{"v":1,"header":"claude"}', '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[{"type":"opinion","wording":"How buyers set the price. RB words."}]') returning id into aid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB own', 'RB 9 Header Street, Rbvale', 'Robin', 'draft', '{"v":1,"header":"own"}', '{}', '[]') returning id into aid2;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, setup, fields, sections) values
    (pid, 'RB hand', 'RB 9 Header Street, Rbvale', 'Robin', 'draft', '{}', '{}', '[]') returning id into aid3;
  select pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure) into build_before;
  select pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure) into clean_before;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean');
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text, ' ' order by p.proname) into acl_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('appraisal_snapshot_build', 'appraisal_section_clean');
  select string_agg(to_jsonb(v)::text, '|' order by id) into views_before from public.appraisal_views v;
  select string_agg(policyname || cmd || coalesce(qual, '') || coalesce(with_check, ''), '|' order by policyname) into pols_before from pg_policies where schemaname = 'storage' and tablename = 'objects';
  select string_agg(to_jsonb(b)::text, '|' order by id) into buckets_before from storage.buckets b;

  $mig$__MIGRATION__$mig$;

  -- ── nothing already there changed ──
  select string_agg(to_jsonb(v)::text, '|' order by id) into x from public.appraisal_views v;
  if x is distinct from views_before then out := out || 'AN APPRAISAL CHANGED; '; else out := out || 'appraisals unchanged (none is written a header); '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean', 'guard_header_clip', 'agent_header_clip_default', 'agent_header_clip_archive', 'ap_clip_copy');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged (agent_appraisal_send included); '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text, ' ' order by p.proname) into x
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('appraisal_snapshot_build', 'appraisal_section_clean');
  if x is distinct from acl_before then out := out || 'REPLACED FUNCTIONS'' GRANTS OR SETTINGS CHANGED: ' || x || '; '; else out := out || 'the two replaced functions keep their grants and settings; '; end if;
  select string_agg(policyname || cmd || coalesce(qual, '') || coalesce(with_check, ''), '|' order by policyname) into x from pg_policies where schemaname = 'storage' and tablename = 'objects'
     and policyname not in ('header_library_agent_read', 'header_library_agent_add', 'header_library_agent_remove');
  if x is distinct from pols_before then out := out || 'AN EXISTING STORAGE POLICY CHANGED; '; else out := out || 'storage policies: only added; '; end if;
  select string_agg(to_jsonb(b)::text, '|' order by id) into x from storage.buckets b where id <> 'header-library';
  if x is distinct from buckets_before then out := out || 'AN EXISTING BUCKET CHANGED; '; end if;
  select public::text || '|' || file_size_limit || '|' || array_to_string(allowed_mime_types, ',') into x from storage.buckets where id = 'header-library';
  if x = 'false|52428800|video/mp4,image/jpeg,image/png,image/webp' then out := out || 'header-library: private, 50 MB, MP4 and photos; '; else out := out || 'BUCKET WRONG: ' || coalesce(x, 'none') || '; '; end if;
  -- the replaced functions: word for word as before, outside what 041 adds
  x := replace(pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure), ', ''clip'', public.ap_s(s->''clip'')', '');
  if x = clean_before then out := out || 'the cleaner: only ''clip'' added; '; else out := out || 'THE CLEANER CHANGED BEYOND CLIP; '; end if;
  x := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  x := replace(x, E'  dclip uuid; cp jsonb;\n', '');
  x := left(x, position('  -- 041: an appraisal written from its set-up with no header' in x) - 1) || substr(x, position('  -- the figures' in x));
  x := replace(x, ' - ''photos'' - ''clip'')', ' - ''photos'')');
  x := left(x, position('  -- 041: a header from the library' in x) - 1) || substr(x, position(E'\n  -- the mockup''s photos' in x));
  if x = build_before then out := out || 'the snapshot build: only the default, the contact check''s clip and the clip''s files added; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 041''S BLOCKS; '; end if;
  select string_agg(p.proname || '=' || coalesce(p.proacl::text, '') || '/' || p.prosecdef::text, ' ' order by p.proname) into x from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_header_clip_default', 'agent_header_clip_archive', 'ap_clip_copy', 'guard_header_clip');
  if x = 'agent_header_clip_archive={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true agent_header_clip_default={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}/true'
       || ' ap_clip_copy={postgres=X/postgres,service_role=X/postgres}/true guard_header_clip={postgres=X/postgres,service_role=X/postgres}/true'
  then out := out || 'grants: Tim''s two functions for authenticated, the others for nobody; '; else out := out || 'GRANTS WRONG: ' || coalesce(x, 'none') || '; '; end if;

  -- ── the library: files in storage first, the first clip the default, one default at a time ──
  begin insert into public.header_clips (title, path) values ('RB missing', 'clips/rb-missing.mp4'); out := out || 'A CLIP WITH NO FILE WAS FILED; ';
  exception when others then out := out || 'a clip with no file: refused; '; end;
  insert into storage.objects (bucket_id, name, metadata) values
    ('header-library', 'clips/rb-a.mp4', '{"mimetype":"video/mp4","size":3000}'), ('header-library', 'stills/rb-a.jpg', '{"mimetype":"image/jpeg","size":300}'),
    ('header-library', 'clips/rb-b.mp4', '{"mimetype":"video/mp4","size":4200}'), ('header-library', 'clips/rb-c.mp4', '{"mimetype":"video/mp4","size":5100}'),
    ('header-library', 'clips/rb-mov.mp4', '{"mimetype":"video/quicktime","size":10}');
  begin insert into public.header_clips (title, path) values ('RB mov', 'clips/rb-mov.mp4'); out := out || 'A NON-MP4 WAS FILED; ';
  exception when others then out := out || 'not an MP4: refused (' || sqlerrm || '); '; end;
  -- the first clip's id holds digits that read like a phone number: an id, never checked as wording
  insert into public.header_clips (id, title, asset_ref, path, still_path, file_name) values ('00000000-0000-4000-8021-555019912345', 'RB Hill aerial', '100001', 'clips/rb-a.mp4', 'stills/rb-a.jpg', '100001-rb-hill-aerial-preview.mp4') returning id into ca;
  insert into public.header_clips (title, asset_ref, path) values ('RB Harbour', '100002', 'clips/rb-b.mp4') returning id into cb;
  insert into public.header_clips (title, path) values ('RB Spare', 'clips/rb-c.mp4') returning id into cc;
  select string_agg(title || '=' || is_default::text || '/' || coalesce(mime_type, '') || '/' || coalesce(size_bytes::text, '') || '/' || credit, ',' order by created_at, title) into x from public.header_clips;
  if (select count(*) from public.header_clips where is_default) = 1 and (select is_default from public.header_clips where id = ca) and x like '%RB Hill aerial=true/video/mp4/3000/DunedinNZ%'
  then out := out || 'the first clip the default, type and size read from storage, credited DunedinNZ; '; else out := out || 'LIBRARY WRONG: ' || coalesce(x, 'none') || '; '; end if;
  begin update public.header_clips set path = 'clips/rb-b.mp4' where id = ca; out := out || 'A CLIP''S FILE CHANGED; ';
  exception when others then out := out || 'a clip''s file never changes; '; end;
  begin update public.header_clips set is_default = true where id = cb; out := out || 'TWO DEFAULTS; ';
  exception when unique_violation then out := out || 'never two defaults; '; end;
  update public.header_clips set title = 'RB Hill aerial view' where id = ca;
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_header_clip_default(cb);
  begin perform public.agent_header_clip_archive(cb, true); out := out || 'THE DEFAULT WAS ARCHIVED; ';
  exception when others then out := out || 'the default can''t be archived; '; end;
  perform public.agent_header_clip_archive(cc, true);
  begin perform public.agent_header_clip_default(cc); out := out || 'AN ARCHIVED CLIP BECAME THE DEFAULT; ';
  exception when others then out := out || 'an archived clip can''t be the default; '; end;
  perform public.agent_header_clip_archive(cc, false);
  j := public.agent_header_clip_default(ca);
  execute 'reset role';
  if (select string_agg(title || '=' || is_default::text || '/' || (archived_at is not null)::text, ',' order by title) from public.header_clips) = 'RB Harbour=false/false,RB Hill aerial view=true/false,RB Spare=false/false'
  then out := out || 'Tim moves the default, archives and brings back; '; else out := out || 'DEFAULT OR ARCHIVE WRONG; '; end if;

  -- ── the sealed copy: the default drawn for an appraisal with no header, frozen from the copy made at Send ──
  ss := public.appraisal_snapshot_build(aid, null);
  if ss->'content'->'sections'->0 = jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', ca::text, 'kind', 'video', 'credit', 'DunedinNZ', 'focus', '{"x":50,"y":50}'::jsonb, 'zoom', 1, 'bright', 1, 'speed', 0.6)
  then out := out || 'no header of its own: the default first, exactly as the live page draws it (appraisal-core.js defaultHeader); '; else out := out || 'DEFAULT SECTION WRONG: ' || left((ss->'content'->'sections'->0)::text, 200) || '; '; end if;
  if not (ss->'content'->'assets' ? ca::text) and exists (select 1 from jsonb_array_elements(ss->'left_out') e where e->>'what' = 'header')
  then out := out || 'no copy made yet: left out and listed for Tim; '; else out := out || 'A CLIP WITH NO COPY WAS SEALED; '; end if;
  if (select count(*) from jsonb_array_elements(public.appraisal_snapshot_build(aid2, null)->'content'->'sections') e where e->>'type' = 'header') = 0
     and (select count(*) from jsonb_array_elements(public.appraisal_snapshot_build(aid3, null)->'content'->'sections') e where e->>'type' = 'header') = 0
  then out := out || '"Use my own" with nothing uploaded, and a hand-loaded appraisal: no default; '; else out := out || 'DEFAULT WHERE IT DOESN''T BELONG; '; end if;
  insert into storage.objects (bucket_id, name, metadata) values
    ('appraisal-video', 'appraisals/' || aid || '/header/library-' || ca || '.mp4', '{"mimetype":"video/mp4","size":3000,"eTag":"rb-etag-a"}'),
    ('appraisal-media', 'appraisals/' || aid || '/header/library-' || ca || '.jpg', '{"mimetype":"image/jpeg","size":300,"eTag":"rb-etag-s"}');
  ss := public.appraisal_snapshot_build(aid, null);
  if ss->'content'->'assets'->(ca::text) = jsonb_build_object('bucket', 'appraisal-video', 'path', 'appraisals/' || aid || '/header/library-' || ca || '.mp4', 'still_path', 'appraisals/' || aid || '/header/library-' || ca || '.jpg', 'mime', 'video/mp4', 'kind', 'video', 'role', 'header')
     and ss->'paths' @> jsonb_build_array(jsonb_build_object('bucket', 'appraisal-video', 'path', 'appraisals/' || aid || '/header/library-' || ca || '.mp4'), jsonb_build_object('bucket', 'appraisal-media', 'path', 'appraisals/' || aid || '/header/library-' || ca || '.jpg'))
     and position('header-library' in ss::text) = 0 and position('clips/' in ss::text) = 0
  then out := out || 'the copy frozen by path (the clip and its still), never a library address; '; else out := out || 'COPY NOT SEALED RIGHT: ' || left(coalesce((ss->'content'->'assets')::text, 'none'), 300) || '; '; end if;
  -- a clip picked on the Sections screen wins over the default
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'header', 'stage', 1, 'src', 'clip', 'clip', cb::text, 'kind', 'video', 'credit', 'DunedinNZ', 'speed', 0.8)) || sections where id = aid2;
  update public.appraisal_views set setup = '{"v":1,"header":"claude"}' where id = aid2;
  ss := public.appraisal_snapshot_build(aid2, null);
  if (select count(*) from jsonb_array_elements(ss->'content'->'sections') e where e->>'type' = 'header') = 1 and ss->'content'->'sections'->0->>'clip' = cb::text and (ss->'content'->'sections'->0->>'speed')::numeric = 0.8
  then out := out || 'a clip Tim picked: that one, with his speed, no default added; '; else out := out || 'PICKED CLIP WRONG; '; end if;

  -- ── archive versus delete ──
  begin delete from public.header_clips where id = cb; out := out || 'A CLIP ON A DRAFT WAS DELETED; ';
  exception when others then out := out || 'a clip on a draft: delete refused; '; end;
  begin delete from public.header_clips where id = ca; out := out || 'THE DEFAULT WAS DELETED; ';
  exception when others then out := out || 'the default: delete refused; '; end;
  delete from public.header_clips where id = cc;
  if not exists (select 1 from public.header_clips where id = cc) then out := out || 'an unused clip deleted; '; end if;

  -- ── through Send, as Tim: the sealed copy holds the clip ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com'], 'RB header', body);
  execute 'reset role';
  select * into r from public.appraisal_snapshots where id = (j->>'snapshot_id')::uuid;
  if r.content->'assets' ? ca::text and r.content->'sections'->0->>'clip' = ca::text
     and exists (select 1 from jsonb_array_elements(r.files) f where f->>'path' = 'appraisals/' || aid || '/header/library-' || ca || '.mp4' and f->>'size' = '3000')
     and exists (select 1 from jsonb_array_elements(r.files) f where f->>'path' = 'appraisals/' || aid || '/header/library-' || ca || '.jpg')
  then out := out || 'sent: the sealed copy holds the clip and its still, sealed by size and eTag; '; else out := out || 'SENT COPY WITHOUT THE CLIP: ' || left(coalesce(r.files::text, 'none'), 300) || '; '; end if;
  -- the library changes later: the sent copy doesn't, and its clip is never deleted
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
  perform public.agent_header_clip_default(cb);
  execute 'reset role';
  begin delete from public.header_clips where id = ca; out := out || 'A CLIP IN A SENT COPY WAS DELETED; ';
  exception when others then out := out || 'a clip in a sent copy: delete refused (' || sqlerrm || '); '; end;
  if (select content->'sections'->0->>'clip' from public.appraisal_snapshots where id = r.id) = ca::text then out := out || 'the sent copy unchanged by a new default; '; end if;

  -- ── vendors and anon: nothing ──
  execute 'set local role authenticated'; perform set_config('request.jwt.claims', vendor, true);
  select count(*) into n from public.header_clips;
  if n = 0 then out := out || 'vendor: reads no clips; '; else out := out || 'A VENDOR READ ' || n || ' CLIPS; '; end if;
  begin perform public.agent_header_clip_default(ca); out := out || 'A VENDOR SET THE DEFAULT; '; exception when others then out := out || 'vendor: default refused (' || sqlerrm || '); '; end;
  begin insert into storage.objects (bucket_id, name, metadata) values ('header-library', 'clips/rb-vendor.mp4', '{}'); out := out || 'A VENDOR ADDED A FILE; ';
  exception when others then out := out || 'vendor: no upload; '; end;
  select count(*) into n from storage.objects where bucket_id = 'header-library';
  if n = 0 then out := out || 'vendor: sees no library files; '; else out := out || 'A VENDOR SEES ' || n || ' LIBRARY FILES; '; end if;
  execute 'reset role';
  execute 'set local role anon'; perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  begin select count(*) into n from public.header_clips; out := out || 'ANON READ CLIPS; '; exception when insufficient_privilege then out := out || 'anon: no clips; '; end;
  begin perform public.agent_header_clip_archive(ca, true); out := out || 'ANON ARCHIVED; '; exception when insufficient_privilege then out := out || 'anon: no switch; '; end;
  execute 'reset role';

  raise exception 'ROLLBACK %', out;
end $t$;
