-- Rollback test for migration 051 (Tim's standard documents, and batched emails to Tim when a vendor opens a document: look 9). Run with
-- onboarding/tests/standard-documents-rollback.js, which puts the whole migration inside the block, so one statement applies it, runs the
-- checks and then raises, which undoes it all. Nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong. Needs
-- the stand-in chain to 049, tests/priorities-standin.sql and 050 (local PostgreSQL only, never live). Invented data only (marked RB).
do $t$
declare out text := ''; x text; j jsonb; j0 jsonb; pid uuid; aid uuid; sid uuid; lid uuid := '5d5d5d5d-1111-4111-8111-00000000d001'; n int;
  others_before text; sb_before text; items_before text; seal_before text; snaps_before text; trg_before text;
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-owner@example.com","role":"authenticated"}';
  stranger text := '{"sub":"00000000-0000-4000-8000-0000000000e2","email":"rb-stranger@example.com","role":"authenticated"}';
  agentj text := '{"sub":"00000000-0000-4000-8000-0000000000e3","email":"rb-agent@example.com","role":"authenticated"}';
  f1 jsonb; f2 jsonb;
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  insert into public.properties (address) values ('RB 6 Library Lane, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, email, role) values (pid, 1, 'Robin Rbowner', 'rb-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB lib', 'RB 6 Library Lane, Rbvale', 'draft', '2026-11-20', '{"v":1,"header":"own"}', '{"ranges":[{"key":"A","option":"Your home","low":500000,"high":540000}]}', '[]') returning id into aid;
  j0 := public.appraisal_snapshot_build(aid, null);
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'ap_docs_items', 'ap_docs_seal');
  sb_before := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  items_before := pg_get_functiondef('public.ap_docs_items(jsonb)'::regprocedure);
  seal_before := pg_get_functiondef('public.ap_docs_seal(jsonb,uuid,jsonb)'::regprocedure);
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;

  $mig$__MIGRATION__$mig$;

  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'ap_docs_items', 'ap_docs_seal', 'guard_std_doc_kept', 'std_doc_file_ok', 'std_doc_title_problem', 'agent_std_doc_add', 'agent_std_doc_version', 'agent_std_doc_rename', 'agent_std_doc_archive',
      'appraisal_doc_opens_claim', 'appraisal_doc_opens_due', 'vendor_doc_opens_mine');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger
   where not tgisinternal and tgname not in ('std_documents_kept', 'std_document_versions_kept', 'appraisal_doc_mail_kept');
  if x is distinct from trg_before then out := out || 'A TRIGGER CHANGED; '; else out := out || 'every other trigger unchanged; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), '''v'', 1, ''look'', 9, ''title''', '''v'', 1, ''look'', 8, ''title''');
  if x = sb_before then out := out || 'the snapshot build: 050 plus only look 9; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 051; '; end if;
  x := replace(pg_get_functiondef('public.ap_docs_items(jsonb)'::regprocedure), $b1$__B1__$b1$, '');
  if x = items_before then out := out || 'the list clean: 049 plus only the lib kind; '; else out := out || 'THE LIST CLEAN CHANGED BEYOND 051; '; end if;
  x := replace(replace(pg_get_functiondef('public.ap_docs_seal(jsonb,uuid,jsonb)'::regprocedure), $b2$__B2__$b2$, ''), $d2$__D2__$d2$ || ' lv int; lb bigint; lp text;', $d2$__D2__$d2$);
  if x = seal_before then out := out || 'the seal: 049 plus only the lib block; '; else out := out || 'THE SEAL CHANGED BEYOND 051; '; end if;
  if exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'std_docs_agent_add' and with_check like '%library%' and with_check like '%is_agent%')
    then out := out || 'Tim may upload into library/ only; '; else out := out || 'LIBRARY UPLOAD POLICY MISSING; '; end if;

  -- ── the library, as Tim ──
  perform set_config('request.jwt.claims', agentj, true);
  f1 := jsonb_build_object('path', 'library/' || lid || '/v1-rb-guide.pdf', 'name', 'RB guide.pdf', 'size', 2048, 'sha256', repeat('a', 64));
  begin perform public.agent_std_doc_add(lid, 'RB Selling guide', f1); out := out || 'A FILE NOT IN STORAGE WAS FILED; '; exception when others then out := out || 'a file not yet in storage refused; '; end;
  insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'library/' || lid || '/v1-rb-guide.pdf', '{"mimetype":"application/pdf","size":2048}');
  begin perform public.agent_std_doc_add(lid, 'RB Selling guide', f1 || '{"path":"library/x/v1-a.pdf"}'); out := out || 'A WRONG PATH WAS FILED; '; exception when others then out := out || 'a path outside its folder refused; '; end;
  begin perform public.agent_std_doc_add(lid, 'RB Selling guide', f1 || '{"size":9}'); out := out || 'A WRONG SIZE WAS FILED; '; exception when others then out := out || 'a size that doesn''t match refused; '; end;
  begin perform public.agent_std_doc_add(lid, 'RB our fee schedule', f1); out := out || 'A FEE TITLE WAS FILED; '; exception when others then out := out || 'a fee title refused; '; end;
  j := public.agent_std_doc_add(lid, '  RB   Selling guide ', f1);
  if j->>'title' = 'RB Selling guide' then out := out || 'filed, title tidied; '; else out := out || 'ADD WRONG; '; end if;
  begin perform public.agent_std_doc_version(lid, f1); out := out || 'A VERSION REUSED V1; '; exception when others then out := out || 'a new version needs its own v2 path; '; end;
  -- ── an appraisal holding it: not yet copied at Send, left out and listed ──
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'docs', 'items', jsonb_build_array(jsonb_build_object('kind', 'lib', 'lib', lid, 'title', 'RB the guide', 'x', 1)))) where id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  if (j->'content'->>'look') = '9' and (select count(*) from jsonb_array_elements(j->'left_out') l where l->>'what' = 'document' and l->>'why' like '%couldn''t be copied%') = 1
    then out := out || 'look 9; a library document not copied is left out and listed; '; else out := out || 'NOT-COPIED WRONG: ' || j::text || '; '; end if;
  insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'properties/' || pid || '/docs/lib-' || lid || '-v1.pdf', '{"mimetype":"application/pdf","size":2048}');
  j := public.appraisal_snapshot_build(aid, null);
  select s into j0 from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'docs';
  if j0->'items'->2 = jsonb_build_object('id', 'g-' || lid, 'kind', 'lib', 'lib', lid::text, 'title', 'RB the guide', 'version', 1, 'path', 'properties/' || pid || '/docs/lib-' || lid || '-v1.pdf', 'bytes', 2048)
     and j->'paths' @> jsonb_build_array(jsonb_build_object('bucket', 'property-files', 'path', 'properties/' || pid || '/docs/lib-' || lid || '-v1.pdf')) and position('library/' in j::text) = 0
    then out := out || 'sealed as the copy of version 1 in the property''s own folder, never the library file; '; else out := out || 'LIB SEAL WRONG: ' || coalesce(j0::text, 'none') || '; '; end if;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, seal_sha256)
    values (aid, aid, pid, 1, j->'content', j->'paths', '[{"email":"rb-owner@example.com"}]', 'rb-agent@example.com', repeat('e', 64)) returning id into sid;
  -- a replace: version 2; the sent copy is unchanged and still names version 1
  f2 := jsonb_build_object('path', 'library/' || lid || '/v2-rb-guide.pdf', 'name', 'RB guide 2.pdf', 'size', 4096, 'sha256', repeat('b', 64));
  insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'library/' || lid || '/v2-rb-guide.pdf', '{"mimetype":"application/pdf","size":4096}');
  j := public.agent_std_doc_version(lid, f2);
  if (j->>'version') = '2' and (select content::text from public.appraisal_snapshots where id = sid) like '%-v1.pdf%' then out := out || 'replaced as version 2; the sent copy still offers version 1; '; else out := out || 'REPLACE WRONG; '; end if;
  j := public.appraisal_snapshot_build(aid, null);
  if position('-v2.pdf' in (j->'left_out')::text) = 0 and (select count(*) from jsonb_array_elements(j->'left_out') l where l->>'what' = 'document') = 1 then out := out || 'a new Send wants the version 2 copy; '; else out := out || 'V2 SEND WRONG; '; end if;
  j := public.agent_std_doc_rename(lid, 'RB Your selling guide');
  j := public.agent_std_doc_archive(lid, true);
  j := public.appraisal_snapshot_build(aid, null);
  if (select count(*) from jsonb_array_elements(j->'left_out') l where l->>'why' like '%archived%') = 1 then out := out || 'renamed; archived, it is left out of a new Send; '; else out := out || 'ARCHIVE WRONG; '; end if;
  begin perform public.agent_std_doc_version(lid, f2); out := out || 'AN ARCHIVED ONE WAS REPLACED; '; exception when others then out := out || 'an archived one can''t be replaced until it is back; '; end;
  j := public.agent_std_doc_archive(lid, false);
  begin delete from public.std_documents where id = lid; out := out || 'A DOCUMENT WAS DELETED; '; exception when others then out := out || 'never deleted; '; end;
  begin update public.std_document_versions set sha256 = repeat('c', 64); out := out || 'A VERSION CHANGED; '; exception when others then out := out || 'a version never changes; '; end;
  -- ── nobody else ──
  perform set_config('request.jwt.claims', vendor, true); execute 'set local role authenticated';
  select count(*) into n from public.std_documents;
  if n = 0 then out := out || 'a vendor reads none of the library; '; else out := out || 'A VENDOR READ THE LIBRARY; '; end if;
  begin perform public.agent_std_doc_rename(lid, 'RB'); out := out || 'A VENDOR RENAMED; '; exception when others then out := out || 'only Tim changes it; '; end;
  if public.vendor_doc_opens_mine(sid) then out := out || 'the vendor may ask about their own opens; '; else out := out || 'VENDOR MINE WRONG; '; end if;
  begin perform public.appraisal_doc_opens_claim(sid, 'rb-owner@example.com'); out := out || 'A VENDOR CLAIMED; '; exception when others then out := out || 'claiming is the service role''s alone; '; end;
  perform set_config('request.jwt.claims', stranger, true);
  if not public.vendor_doc_opens_mine(sid) then out := out || 'a stranger may not; '; else out := out || 'A STRANGER MAY; '; end if;
  execute 'reset role'; perform set_config('request.jwt.claims', agentj, true);
  if not public.vendor_doc_opens_mine(sid) then out := out || 'nor Tim (his opens are never emailed); '; else out := out || 'TIM COUNTED; '; end if;

  -- ── the batched email ──
  insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor, at) values
    (sid, aid, pid, 'rea_agency', 'REA Agency Agreement Guide', 'rb-owner@example.com', now() - interval '11 minutes'),
    (sid, aid, pid, 'g-' || lid, 'RB the guide', 'rb-owner@example.com', now() - interval '6 minutes');
  j := public.appraisal_doc_opens_claim(sid, 'rb-owner@example.com');
  if jsonb_array_length(j->'opens') = 2 and j->'opens'->0->>'title' = 'REA Agency Agreement Guide' and j->>'address' = 'RB 6 Library Lane, Rbvale' and j->>'email' = 'rb-owner@example.com'
    then out := out || 'opens within ten minutes claimed together for one email; '; else out := out || 'CLAIM WRONG: ' || coalesce(j::text, 'null') || '; '; end if;
  if public.appraisal_doc_opens_claim(sid, 'rb-owner@example.com') is null then out := out || 'never claimed twice; '; else out := out || 'CLAIMED TWICE; '; end if;
  insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor) values (sid, aid, pid, 'packages', 'Marketing packages', 'rb-owner@example.com');
  if public.appraisal_doc_opens_claim(sid, 'rb-owner@example.com') is null and public.appraisal_doc_opens_due() = '[]'::jsonb then out := out || 'a fresh open waits for its ten minutes; '; else out := out || 'A FRESH OPEN WENT AT ONCE; '; end if;
  insert into public.appraisal_doc_opens (snapshot_id, chain_id, property_id, item, title, actor, at) values (sid, aid, pid, 'rea_sale', 'REA Sale and Purchase Agreement Guide', 'rb-co@example.com', now() - interval '12 minutes');
  if public.appraisal_doc_opens_due() = jsonb_build_array(jsonb_build_object('snapshot_id', sid, 'actor', 'rb-co@example.com')) then out := out || 'the sweep finds each batch that is due; '; else out := out || 'DUE WRONG: ' || public.appraisal_doc_opens_due()::text || '; '; end if;
  begin update public.appraisal_doc_mail set actor = 'x'; out := out || 'A MAIL ROW CHANGED; '; exception when others then out := out || 'mail rows are kept as they are; '; end;
  raise exception 'ROLLBACK %', out;
end $t$;
