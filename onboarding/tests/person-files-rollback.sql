-- Rollback test for migration 063 (Lead photos and documents, part 2: a buyer's files with the person, and picking the card picture).
-- Run with onboarding/tests/person-files-rollback.js, which puts the whole migration inside the block, runs the checks and then raises,
-- which undoes it all. Nothing is kept. Needs 061 applied first (on live it is; on the local stand-in chain: tests/leads-standin.sql says
-- how it is built, then 058, 059, 060, tests/several-leads-standin.sql, 061). The output is the exception message: values in lower case;
-- a line in CAPITALS means a value was wrong or something that should have been refused was allowed. The agent is simulated with
-- request.jwt.claims. Made-up names only ("Rb Buyer One"); nothing sends email; no file is stored (a row in storage.objects stands in
-- for an uploaded file, and goes with everything else).
-- The local stand-in has no storage.foldername and no Row Level Security on storage.objects: the block makes the helper when it is
-- missing, and the storage rule's behaviour is only tried where storage.objects has Row Level Security (live).
do $t$
declare out text := ''; r jsonb; r2 jsonb; n int; n2 int; x text; ok boolean; fnn text; ln text; b0 text; b1 text;
  agent text := json_build_object('email', (select email from public.agents order by created_at limit 1), 'sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text;
  stranger text := '{"email":"rb-stranger@example.com","sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}';
  bodies jsonb := $j$__BODIES__$j$::jsonb; stripped jsonb := $j$__STRIPPED__$j$::jsonb; removed jsonb := $j$__REMOVED__$j$::jsonb; was jsonb := $j$__WAS__$j$::jsonb;
  before jsonb := '{}'::jsonb; acl0 jsonb := '{}'::jsonb;
  sig0 bigint; sigsha text; g0 text; docs0 text; ev0 text; leads0 text; ndocs0 bigint;
  sha text := repeat('ab', 32);
  k1 uuid := 'bbbbbbbb-0000-4000-8000-000000000001'; k2 uuid := 'bbbbbbbb-0000-4000-8000-000000000002'; k3 uuid := 'bbbbbbbb-0000-4000-8000-000000000003';
  k4 uuid := 'bbbbbbbb-0000-4000-8000-000000000004'; k5 uuid := 'bbbbbbbb-0000-4000-8000-000000000005'; k6 uuid := 'bbbbbbbb-0000-4000-8000-000000000006';
  k7 uuid := 'bbbbbbbb-0000-4000-8000-000000000007'; k8 uuid := 'bbbbbbbb-0000-4000-8000-000000000008';
  lb uuid; cb uuid; ls uuid; ps uuid; cs uuid; la uuid; ct uuid; l2 uuid; cd uuid; lk uuid;
  d1 uuid; d2 uuid; d3 uuid; d4 uuid; d5 uuid; d6 uuid; item jsonb; rls boolean;
begin
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into sig0, sigsha from public.signatures;
  select md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) into g0;
  select count(*), md5(coalesce(string_agg(to_jsonb(d)::text, ',' order by d.id), '')) into ndocs0, docs0 from public.property_documents d;
  select md5(coalesce(string_agg(to_jsonb(e)::text, ',' order by e.id), '')) into ev0 from public.property_document_events e;
  select md5(coalesce(string_agg(to_jsonb(l)::text, ',' order by l.id), '')) into leads0 from public.leads l;
  -- the five functions 063 replaces: their bodies and grants before
  for fnn in select jsonb_object_keys(was) loop
    select p.prosrc, coalesce(p.proacl::text, '') into b0, x from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = fnn;
    before := before || jsonb_build_object(fnn, b0); acl0 := acl0 || jsonb_build_object(fnn, x);
    if md5(b0) <> was->>fnn then out := out || upper(fnn) || ' HERE IS NOT THE BODY 063 WAS WRITTEN FROM; '; end if;
  end loop;
  if to_regprocedure('storage.foldername(text)') is null then
    execute 'create function storage.foldername(name text) returns text[] language sql immutable as $f$ select (string_to_array(name, ''/''))[1:greatest(array_length(string_to_array(name, ''/''), 1) - 1, 0)] $f$';
    out := out || '(stand-in: storage.foldername made for this run) ';
  end if;

  execute $mig$__MIGRATION__$mig$;

  -- each replaced function is the file's, and without the lines marked 063 it is the body from before without the lines 063 changed
  for fnn in select jsonb_object_keys(was) loop
    select p.prosrc into b1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = fnn;
    if md5(b1) <> bodies->>fnn then out := out || upper(fnn) || ' IS NOT THE FILE''S; '; end if;
    b0 := before->>fnn;
    for ln in select jsonb_array_elements_text(removed->fnn) loop b0 := replace(b0, E'\n' || ln, ''); end loop;
    if md5(b0) <> stripped->>fnn then out := out || upper(fnn) || ' CHANGED MORE THAN THE 063 LINES; '; end if;
    select p.prosecdef = (fnn <> 'guard_property_document') and p.proconfig = array['search_path=public'], coalesce(p.proacl::text, '') into ok, x from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = fnn;
    if not coalesce(ok, false) then out := out || upper(fnn) || ' SECURITY OR SEARCH PATH CHANGED; '; end if;
    if x <> acl0->>fnn then out := out || upper(fnn) || ' GRANTS CHANGED; '; end if;
  end loop;
  -- the two new functions: Tim's only
  for fnn in select unnest(array['public.agent_repo_add_person(uuid,jsonb)', 'public.agent_lead_card(uuid,uuid)']) loop
    select p.prosecdef and p.proconfig = array['search_path=public'] into ok from pg_proc p where p.oid = fnn::regprocedure;
    if not coalesce(ok, false) then out := out || upper(fnn) || ' IS NOT SECURITY DEFINER WITH ITS SEARCH PATH; '; end if;
    if has_function_privilege('anon', fnn, 'execute') or not has_function_privilege('authenticated', fnn, 'execute') then out := out || upper(fnn) || ' HAS THE WRONG GRANTS; '; end if;
  end loop;
  if has_function_privilege('anon', 'public.repo_person_kinds()', 'execute') then out := out || 'ANON CAN ASK THE PERSON KINDS; '; end if;
  -- applying it changed nothing that was there
  select count(*), md5(coalesce(string_agg((to_jsonb(d) - 'contact_id')::text, ',' order by d.id), '')) into n, x from public.property_documents d;
  if n <> ndocs0 or x <> docs0 or exists (select 1 from public.property_documents where contact_id is not null or property_id is null) then out := out || 'APPLYING IT CHANGED A STORED ITEM; '; end if;
  if (select md5(coalesce(string_agg((to_jsonb(e) - 'contact_id')::text, ',' order by e.id), '')) from public.property_document_events e) <> ev0 then out := out || 'APPLYING IT CHANGED THE STORE''S RECORD; '; end if;
  if (select md5(coalesce(string_agg((to_jsonb(l) - 'card_doc_id')::text, ',' order by l.id), '')) from public.leads l) <> leads0 or exists (select 1 from public.leads where card_doc_id is not null) then out := out || 'APPLYING IT CHANGED A LEAD; '; end if;
  if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'repo_agent_add_person' and cmd = 'INSERT') then out := out || 'NO STORAGE RULE FOR THE PEOPLE FOLDER; '; end if;
  out := out || 'applied: ' || n || ' items as before; ';

  -- ── set-up: a buyer goal with a person, a seller goal with a place ──
  perform set_config('request.jwt.claims', agent, true);
  r := public.agent_lead_create('{"kind":"buyer","place":"Rb Opoho","name":"Rb Buyer One","phone":"021 555 0111"}'); lb := (r->>'id')::uuid; cb := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_create('{"kind":"seller","address":"63 Rb Rollback Street, Kenmure, Dunedin","name":"Rb Owner One","phone":"021 555 0112"}'); ls := (r->>'id')::uuid; ps := (r->>'property_id')::uuid; cs := (r->'person'->>'contact_id')::uuid;
  if lb is null or cb is null or ls is null or ps is null then out := out || 'SET-UP FAILED: ' || coalesce(r::text, '') || '; '; end if;
  -- "uploaded" files (a row in storage.objects stands in for each; rolled back with everything else)
  insert into storage.objects (bucket_id, name, metadata) values
    ('property-files', 'people/' || cb || '/photos/' || k1 || '.jpg', '{"mimetype":"image/jpeg","size":2048}'), ('property-files', 'people/' || cb || '/photos/' || k1 || '.thumb.jpg', '{"mimetype":"image/jpeg","size":300}'),
    ('property-files', 'people/' || cb || '/docs/' || k2 || '-wish-list.pdf', '{"mimetype":"application/pdf","size":4096}'),
    ('property-files', 'people/' || cb || '/docs/' || k3 || '-post.jpg', '{"mimetype":"image/jpeg","size":1024}'), ('property-files', 'people/' || cb || '/docs/' || k3 || '.thumb.jpg', '{"mimetype":"image/jpeg","size":200}'),
    ('property-files', 'properties/' || ps || '/photos/' || k4 || '.jpg', '{"mimetype":"image/jpeg","size":2048}'), ('property-files', 'properties/' || ps || '/photos/' || k4 || '.thumb.jpg', '{"mimetype":"image/jpeg","size":300}');

  -- ── 1. filing with a person ──
  item := jsonb_build_object('key', k1, 'kind', 'Photo', 'name', 'front.jpg', 'path', 'people/' || cb || '/photos/' || k1 || '.jpg', 'thumb_path', 'people/' || cb || '/photos/' || k1 || '.thumb.jpg',
    'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha, 'caption', 'The kind of place they like', 'width', 1600, 'height', 1200);
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.agent_repo_add_person(cb, item); out := out || 'A STRANGER FILED WITH A PERSON; '; exception when others then null; end;
  begin perform public.agent_lead_card(lb, null); out := out || 'A STRANGER SET A CARD PICTURE; '; exception when others then null; end;
  perform set_config('request.jwt.claims', agent, true);
  r := public.agent_repo_add_person(cb, item); d1 := (r->>'id')::uuid;
  if (r->>'existing')::boolean or not exists (select 1 from public.property_documents where id = d1 and contact_id = cb and property_id is null and kind = 'Photo' and folder = 'photos'
      and bucket = 'property-files' and source = 'uploaded' and shared_at is null and client_key = k1 and caption = 'The kind of place they like') then out := out || 'THE PHOTO IS NOT FILED WITH THE PERSON AS SENT: ' || r::text || '; '; end if;
  if not exists (select 1 from public.property_document_events where document_id = d1 and kind = 'added' and contact_id = cb and property_id is null) then out := out || 'NO RECORD OF THE ADD WITH THE PERSON; '; end if;
  -- the same key again: the same row, nothing made
  select count(*) into n from public.property_documents;
  r2 := public.agent_repo_add_person(cb, item);
  if (r2->>'id')::uuid <> d1 or not (r2->>'existing')::boolean or (select count(*) from public.property_documents) <> n then out := out || 'THE REPEAT FILED AGAIN: ' || r2::text || '; '; end if;
  -- that key sent for a property: refused (before 063 an item with no property slipped through this check)
  begin perform public.agent_repo_add(ps, item); out := out || 'A PERSON''S ITEM WAS ANSWERED AS FILED ON A PROPERTY; '; exception when others then out := out || 'person''s key for a property: ' || sqlerrm || '; '; end;
  -- that key sent for someone else: refused (the same key is the same item, and it is not theirs)
  begin perform public.agent_repo_add_person(cs, item || jsonb_build_object('path', 'people/' || cs || '/photos/' || k1 || '.jpg', 'thumb_path', null));
    out := out || 'A KEY USED FOR ONE PERSON WAS ANSWERED FOR ANOTHER; '; exception when others then out := out || 'another person''s key: ' || sqlerrm || '; '; end;
  -- a document and a post screenshot
  r := public.agent_repo_add_person(cb, jsonb_build_object('key', k2, 'kind', 'Other', 'name', 'wish-list.pdf', 'title', 'Their wish list', 'path', 'people/' || cb || '/docs/' || k2 || '-wish-list.pdf',
    'mime_type', 'application/pdf', 'size_bytes', 4096, 'sha256', sha)); d2 := (r->>'id')::uuid;
  r := public.agent_repo_add_person(cb, jsonb_build_object('key', k3, 'kind', 'Post or listing screenshot', 'name', 'post.jpg', 'path', 'people/' || cb || '/docs/' || k3 || '-post.jpg',
    'thumb_path', 'people/' || cb || '/docs/' || k3 || '.thumb.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 1024, 'sha256', sha)); d3 := (r->>'id')::uuid;
  if (select count(*) from public.property_documents where contact_id = cb) <> 3 then out := out || 'NOT THREE ITEMS WITH THE PERSON; '; end if;
  -- (second review) a document whose own name has two dots in a row is an ordinary name, and files
  insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'people/' || cs || '/docs/' || k8 || '-Offer..notes.pdf', '{"mimetype":"application/pdf","size":512}');
  begin perform public.agent_repo_add_person(cs, jsonb_build_object('key', k8, 'kind', 'Other', 'name', 'Offer..notes.pdf', 'path', 'people/' || cs || '/docs/' || k8 || '-Offer..notes.pdf', 'mime_type', 'application/pdf', 'size_bytes', 512, 'sha256', sha));
  exception when others then out := out || 'A NAME WITH TWO DOTS WAS REFUSED: ' || sqlerrm || '; '; end;
  -- refused: another kind, another person's folder, a property's folder, nobody, a file that never arrived
  begin perform public.agent_repo_add_person(cb, item || jsonb_build_object('key', k7, 'kind', 'Record of title', 'path', 'people/' || cb || '/docs/' || k7 || '-title.pdf', 'thumb_path', null));
    out := out || 'A TITLE WAS FILED WITH A PERSON; '; exception when others then out := out || 'title with a person: ' || sqlerrm || '; '; end;
  begin perform public.agent_repo_add_person(cb, item || jsonb_build_object('key', k7, 'path', 'people/' || cs || '/photos/' || k7 || '.jpg', 'thumb_path', null));
    out := out || 'FILED IN ANOTHER PERSON''S FOLDER; '; exception when others then null; end;
  begin perform public.agent_repo_add_person(cb, item || jsonb_build_object('key', k7, 'path', 'properties/' || ps || '/photos/' || k7 || '.jpg', 'thumb_path', null));
    out := out || 'A PERSON''S FILE WENT IN A PROPERTY''S FOLDER; '; exception when others then null; end;
  begin perform public.agent_repo_add_person('99999999-9999-4999-8999-999999999999', item || jsonb_build_object('key', k7)); out := out || 'FILED WITH NOBODY; '; exception when others then null; end;
  begin perform public.agent_repo_add_person(cb, item || jsonb_build_object('key', k7, 'path', 'people/' || cb || '/photos/' || k7 || '.jpg', 'thumb_path', null));
    out := out || 'FILED BEFORE THE FILE ARRIVED; '; exception when others then out := out || 'not arrived: ' || sqlerrm || '; '; end;

  -- ── 2. what a person's file can never be ──
  begin perform public.agent_repo_share(d1, true); out := out || 'A PERSON''S FILE WAS SHARED; '; exception when others then out := out || 'share: ' || sqlerrm || '; '; end;
  begin update public.property_documents set shared_at = now() where id = d1; out := out || 'A PERSON''S FILE WAS SHARED BY A DIRECT WRITE; '; exception when others then null; end;
  begin update public.property_documents set property_id = ps, contact_id = null where id = d1; out := out || 'A PERSON''S FILE MOVED TO A PROPERTY; '; exception when others then null; end;
  begin update public.property_documents set property_id = ps where id = d1; out := out || 'A FILE HAD A PROPERTY AND A PERSON; '; exception when others then null; end;
  begin update public.property_documents set contact_id = cs where id = d1; out := out || 'A PERSON''S FILE MOVED TO ANOTHER PERSON BY A DIRECT WRITE; '; exception when others then out := out || 'move by hand: ' || sqlerrm || '; '; end;
  begin update public.property_documents set read_result = '{"fields":[]}' where id = d2; out := out || 'A PERSON''S FILE WAS READ; '; exception when others then null; end;
  begin update public.property_documents set kind = 'Record of title' where id = d2; out := out || 'A PERSON''S FILE BECAME A TITLE; '; exception when others then null; end;
  begin perform public.agent_repo_set(d2, '{"kind":"LIM report"}'); out := out || 'A PERSON''S FILE BECAME A LIM; '; exception when others then null; end;
  begin delete from public.property_documents where id = d1; out := out || 'A PERSON''S FILE WAS DELETED; '; exception when others then out := out || 'delete: ' || sqlerrm || '; '; end;
  begin insert into public.property_documents (contact_id, name, path, kind, bucket, source) values (cb, 'x', 'people/' || cb || '/../../properties/' || ps || '/docs/x', 'Other', 'property-files', 'uploaded'); out := out || 'A PERSON''S FILE WAS FILED OUTSIDE ITS FOLDER; '; exception when others then null; end;
  begin insert into public.property_documents (contact_id, name, path, kind, bucket, source) values (cb, 'x', 'people/' || cb || '/elsewhere/x', 'Other', 'property-files', 'uploaded'); out := out || 'A PERSON''S FILE WAS FILED OUTSIDE PHOTOS AND DOCS; '; exception when others then null; end;
  begin insert into public.property_documents (contact_id, name, path, kind, bucket, source) values (cb, 'x', 'people/' || cb || '/docs/..', 'Other', 'property-files', 'uploaded'); out := out || 'A PERSON''S FILE WAS NAMED AS ITS OWN FOLDER''S PARENT; '; exception when others then null; end;
  begin insert into public.property_documents (name, path, kind, bucket, source) values ('x', 'people/' || cb || '/docs/x', 'Other', 'property-files', 'uploaded'); out := out || 'A FILE WITH NO OWNER WAS FILED; '; exception when others then null; end;
  begin insert into public.property_documents (property_id, contact_id, name, path, kind, bucket, source) values (ps, cb, 'x', 'people/' || cb || '/docs/x', 'Other', 'property-files', 'uploaded'); out := out || 'A FILE WITH TWO OWNERS WAS FILED; '; exception when others then null; end;
  begin insert into public.property_documents (contact_id, name, path, kind, bucket, source) values (cb, 'x', 'people/' || cb || '/docs/x', 'Other', 'property-files', 'generated'); out := out || 'A GENERATED FILE WAS FILED WITH A PERSON; '; exception when others then null; end;
  if public.repo_vendor_can_read('people/' || cb || '/photos/' || k1 || '.jpg') then out := out || 'A VENDOR CHECK SAID YES TO A PERSON''S FILE; '; end if;
  -- title, caption, remove and restore work as on a property, each recorded with the person
  perform public.agent_repo_set(d2, '{"title":"Wish list, December","caption":"Sent by message"}');
  perform public.agent_repo_archive(d2, true);
  if not exists (select 1 from public.property_documents where id = d2 and title = 'Wish list, December' and archived_at is not null and contact_id = cb) then out := out || 'TITLE OR REMOVE DID NOT TAKE; '; end if;
  perform public.agent_repo_archive(d2, false);
  select count(*) into n from public.property_document_events where document_id = d2 and contact_id = cb and property_id is null;
  if n <> 4 then out := out || 'THE PERSON''S FILE HAS ' || n || ' RECORDS, NOT 4 (ADDED, CHANGED, ARCHIVED, RESTORED); '; end if;
  out := out || 'with the person: 3 items, 4 records on the document; ';

  -- ── 3. a property's files are as before ──
  r := public.agent_repo_add(ps, jsonb_build_object('key', k4, 'kind', 'Photo', 'name', 'street.jpg', 'path', 'properties/' || ps || '/photos/' || k4 || '.jpg', 'thumb_path', 'properties/' || ps || '/photos/' || k4 || '.thumb.jpg',
    'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha)); d4 := (r->>'id')::uuid;
  if not exists (select 1 from public.property_documents where id = d4 and property_id = ps and contact_id is null) then out := out || 'A PROPERTY PHOTO IS NOT ON ITS PROPERTY; '; end if;
  if not exists (select 1 from public.property_document_events where document_id = d4 and kind = 'added' and property_id = ps and contact_id is null) then out := out || 'NO RECORD OF THE PROPERTY ADD; '; end if;
  r2 := public.agent_repo_add(ps, jsonb_build_object('key', k4, 'kind', 'Photo', 'name', 'street.jpg', 'path', 'properties/' || ps || '/photos/' || k4 || '.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha));
  if (r2->>'id')::uuid <> d4 or not (r2->>'existing')::boolean then out := out || 'A PROPERTY REPEAT FILED AGAIN; '; end if;
  begin perform public.agent_repo_add_person(cb, jsonb_build_object('key', k4, 'kind', 'Photo', 'name', 'street.jpg', 'path', 'people/' || cb || '/photos/' || k4 || '.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha));
    out := out || 'A PROPERTY''S ITEM WAS ANSWERED AS FILED WITH A PERSON; '; exception when others then out := out || 'property''s key for a person: ' || sqlerrm || '; '; end;
  begin update public.property_documents set contact_id = cb where id = d4; out := out || 'A PROPERTY FILE GAINED A PERSON; '; exception when others then null; end;
  begin update public.property_documents set property_id = null, contact_id = cb where id = d4; out := out || 'A PROPERTY FILE MOVED TO A PERSON; '; exception when others then null; end;

  -- ── 4. the card picture ──
  r := public.agent_lead_card(lb, d1);
  if (select card_doc_id from public.leads where id = lb) is distinct from d1 then out := out || 'THE BUYER''S PICK DID NOT TAKE; '; end if;
  if not exists (select 1 from jsonb_array_elements(public.agent_leads()) e where e->>'id' = lb::text and e->>'card_doc_id' = d1::text) then out := out || 'THE LEADS LIST DOES NOT CARRY THE PICK; '; end if;
  if (public.agent_lead_get(lb)->>'card_doc_id') is distinct from d1::text then out := out || 'THE LEAD DOES NOT CARRY THE PICK; '; end if;
  perform public.agent_lead_card(lb, d3);   -- a post screenshot can be the card too
  begin perform public.agent_lead_card(lb, d2); out := out || 'A DOCUMENT BECAME A CARD PICTURE; '; exception when others then out := out || 'document as card: ' || sqlerrm || '; '; end;
  begin perform public.agent_lead_card(lb, d4); out := out || 'A BUYER GOAL PICKED A PLACE''S PICTURE; '; exception when others then out := out || 'other goal''s picture: ' || sqlerrm || '; '; end;
  begin perform public.agent_lead_card(ls, d1); out := out || 'A SELLER GOAL PICKED A PERSON''S PICTURE; '; exception when others then null; end;
  perform public.agent_lead_card(ls, d4);
  if (select card_doc_id from public.leads where id = ls) is distinct from d4 then out := out || 'THE SELLER''S PICK DID NOT TAKE; '; end if;
  perform public.agent_repo_archive(d4, true);
  -- a picked picture that is then removed: the pick stays on the goal but reads as none, so the card goes back to the newest
  if (select card_doc_id from public.leads where id = ls) is distinct from d4 or exists (select 1 from jsonb_array_elements(public.agent_leads()) e where e->>'id' = ls::text and e->>'card_doc_id' is not null) then out := out || 'A REMOVED PICK IS STILL ON THE LEADS LIST; '; end if;
  begin perform public.agent_lead_card(ls, d4); out := out || 'A REMOVED PICTURE WAS PICKED; '; exception when others then null; end;
  perform public.agent_lead_card(ls, null);
  if (select card_doc_id from public.leads where id = ls) is not null then out := out || 'THE PICK DID NOT CLEAR; '; end if;
  if (select card_doc_id from public.leads where id = lb) is distinct from d3 then out := out || 'CLEARING ONE GOAL''S PICK TOUCHED ANOTHER; '; end if;
  out := out || 'card: picked, changed, cleared; ';

  -- ── 5. "Same person": the duplicate's files come across, and a late one follows ──
  r := public.agent_lead_create('{"kind":"buyer","place":"Rb Maori Hill","name":"Rb Twin Buyer"}'); la := (r->>'id')::uuid; ct := (r->'person'->>'contact_id')::uuid;
  r := public.agent_lead_create('{"kind":"buyer","place":"Rb Roslyn","name":"Rb Twin Buyer"}'); l2 := (r->>'id')::uuid; cd := (r->'person'->>'contact_id')::uuid;
  if cd is null or cd = ct or (r->'person'->>'doubt_contact')::uuid is distinct from ct then out := out || 'NO SAME-PERSON DOUBT TO WORK WITH: ' || r::text || '; '; end if;
  insert into storage.objects (bucket_id, name, metadata) values
    ('property-files', 'people/' || cd || '/photos/' || k5 || '.jpg', '{"mimetype":"image/jpeg","size":2048}'), ('property-files', 'people/' || cd || '/photos/' || k5 || '.thumb.jpg', '{"mimetype":"image/jpeg","size":300}'),
    ('property-files', 'people/' || cd || '/photos/' || k6 || '.jpg', '{"mimetype":"image/jpeg","size":2048}');
  r := public.agent_repo_add_person(cd, jsonb_build_object('key', k5, 'kind', 'Photo', 'name', 'twin.jpg', 'path', 'people/' || cd || '/photos/' || k5 || '.jpg', 'thumb_path', 'people/' || cd || '/photos/' || k5 || '.thumb.jpg',
    'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha)); d5 := (r->>'id')::uuid;
  perform public.agent_lead_card(l2, d5);
  select id into lk from public.person_links where source = 'lead' and source_id = l2 and doubt is not null;
  if lk is null then select x2.id into lk from public.person_links x2 where x2.contact_id = cd and x2.doubt is not null order by x2.created_at limit 1; end if;
  perform public.agent_person_link_resolve(lk, true);
  if not exists (select 1 from public.crm_contacts where id = cd and archived_at is not null and custom->>'joined_to' = ct::text) then out := out || 'THE DUPLICATE WAS NOT JOINED AND ARCHIVED; '; end if;
  if not exists (select 1 from public.property_documents where id = d5 and contact_id = ct and path = 'people/' || cd || '/photos/' || k5 || '.jpg') then out := out || 'THE DUPLICATE''S FILE DID NOT COME ACROSS (OR ITS PATH CHANGED); '; end if;
  if not exists (select 1 from public.property_document_events where document_id = d5 and kind = 'changed' and contact_id = ct and detail->'person'->>'from' = cd::text and detail->'person'->>'to' = ct::text) then out := out || 'NO RECORD OF THE MOVE; '; end if;
  if (select card_doc_id from public.leads where id = l2) is distinct from d5 then out := out || 'THE JOIN LOST THE CARD PICK; '; end if;
  begin perform public.agent_lead_card(l2, d5); exception when others then out := out || 'THE MOVED PICTURE CAN NO LONGER BE PICKED: ' || sqlerrm || '; '; end;
  if coalesce(current_setting('app.person_join', true), '') = 'on' then out := out || 'THE MOVE SWITCH WAS LEFT ON; '; end if;
  begin update public.property_documents set contact_id = cb where id = d5; out := out || 'A FILE MOVED BY HAND AFTER A JOIN; '; exception when others then null; end;
  -- a photo that was waiting on the phone for the duplicate arrives after the join: filed, then with the kept person
  r := public.agent_repo_add_person(cd, jsonb_build_object('key', k6, 'kind', 'Photo', 'name', 'late.jpg', 'path', 'people/' || cd || '/photos/' || k6 || '.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha)); d6 := (r->>'id')::uuid;
  if not exists (select 1 from public.property_documents where id = d6 and contact_id = ct) then out := out || 'A LATE FILE DID NOT FOLLOW THE JOINED PERSON; '; end if;
  r2 := public.agent_repo_add_person(cd, jsonb_build_object('key', k6, 'kind', 'Photo', 'name', 'late.jpg', 'path', 'people/' || cd || '/photos/' || k6 || '.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha));
  if (r2->>'id')::uuid <> d6 or not (r2->>'existing')::boolean then out := out || 'A LATE REPEAT FILED AGAIN; '; end if;
  if (select count(*) from public.property_documents where contact_id = cd) <> 0 or (select count(*) from public.property_documents where contact_id = ct) <> 2 then out := out || 'THE KEPT PERSON DOES NOT HOLD BOTH FILES; '; end if;
  -- a chain of joins: the kept person is later joined to someone else (set by hand here); a late file for the first duplicate goes all the way
  update public.crm_contacts set archived_at = now(), status = 'archived', custom = coalesce(custom, '{}'::jsonb) || jsonb_build_object('joined_to', cb) where id = ct;
  insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'people/' || cd || '/photos/' || k7 || '.jpg', '{"mimetype":"image/jpeg","size":2048}');
  r := public.agent_repo_add_person(cd, jsonb_build_object('key', k7, 'kind', 'Photo', 'name', 'later.jpg', 'path', 'people/' || cd || '/photos/' || k7 || '.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha));
  if not exists (select 1 from public.property_documents where id = (r->>'id')::uuid and contact_id = cb) then out := out || 'A LATE FILE STOPPED AT AN ARCHIVED RECORD; '; end if;
  r2 := public.agent_repo_add_person(cd, jsonb_build_object('key', k7, 'kind', 'Photo', 'name', 'later.jpg', 'path', 'people/' || cd || '/photos/' || k7 || '.jpg', 'mime_type', 'image/jpeg', 'size_bytes', 2048, 'sha256', sha));
  if (r2->>'id') is distinct from (r->>'id') or not (r2->>'existing')::boolean then out := out || 'A REPEAT AFTER A CHAIN OF JOINS WAS REFUSED OR FILED AGAIN; '; end if;
  out := out || 'same person: 2 files came across, a late one followed two joins; ';

  -- ── 6. the storage rule (only where storage.objects has Row Level Security: live) ──
  select c.relrowsecurity into rls from pg_class c where c.oid = 'storage.objects'::regclass;
  if rls then
    execute 'set local role authenticated'; perform set_config('request.jwt.claims', agent, true);
    begin insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'people/' || cb || '/photos/' || k7 || '.jpg', '{"mimetype":"image/jpeg","size":1}');
    exception when others then out := out || 'TIM COULD NOT ADD UNDER THE PEOPLE FOLDER: ' || sqlerrm || '; '; end;
    begin insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'people/' || cb || '/elsewhere/' || k7 || '.jpg', '{"mimetype":"image/jpeg","size":1}');
      out := out || 'A FILE WENT OUTSIDE DOCS AND PHOTOS; '; exception when others then null; end;
    begin insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'persons/' || cb || '/photos/' || k7 || '.jpg', '{"mimetype":"image/jpeg","size":1}');
      out := out || 'A FILE WENT IN A FOLDER WITH NO RULE; '; exception when others then null; end;
    perform set_config('request.jwt.claims', stranger, true);
    begin insert into storage.objects (bucket_id, name, metadata) values ('property-files', 'people/' || cb || '/photos/' || k2 || '.jpg', '{"mimetype":"image/jpeg","size":1}');
      out := out || 'A STRANGER ADDED UNDER THE PEOPLE FOLDER; '; exception when others then null; end;
    select count(*) into n from public.property_documents where contact_id is not null;
    if n <> 0 then out := out || 'A STRANGER READ ' || n || ' OF A PERSON''S FILES; '; end if;
    execute 'reset role';
    out := out || 'storage rule: tried; ';
  else out := out || 'storage rule: made, not tried here (no row security on the stand-in); ';
  end if;
  perform set_config('request.jwt.claims', agent, true);

  -- ── nothing signed moved ──
  select count(*), md5(coalesce(string_agg(snapshot_sha256, ',' order by id), '')) into n, x from public.signatures;
  if n <> sig0 or x <> sigsha then out := out || 'A SIGNATURE CHANGED; '; end if;
  if md5(pg_get_functiondef('public.guard_signed_agreement()'::regprocedure)) <> g0 then out := out || 'THE SIGNED-AGREEMENT GUARD CHANGED; '; end if;
  out := out || 'guard ' || left(g0, 8) || '; signatures ' || sig0 || ';';
  raise exception 'ROLLBACK %', out;
end $t$;
