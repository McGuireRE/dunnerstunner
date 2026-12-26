-- Rollback test for migration 096 (removing a property file that has guff on it). Built by tests/data-care-2-rollback.js 096, which puts
-- the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all. The output is
-- one line: "all N checks passed" or "PROBLEMS: ...". Invented data only: streets "Rbrf ...", emails at example.com, numbers 021 000 0xxx.
-- Of the rows already there it only counts and compares; it prints none of them. Nothing is emailed or texted.
do $t$
declare n int := 0; bad text := ''; x text; j jsonb; j2 jsonb; k int; b bigint; b2 bigint; r record; u uuid; it text;
  agent text := '{"sub":"00000000-0000-4000-8000-0000000000e1","email":"rb-rf-agent@example.com","role":"authenticated"}';
  other text := '{"sub":"00000000-0000-4000-8000-0000000000e2","email":"rb-rf-owner@example.com","role":"authenticated"}';
  p1 uuid; p2 uuid; p3 uuid; v1 uuid := gen_random_uuid(); a1 uuid; a2 uuid; d1 uuid; d2 uuid; c1 uuid; m1 uuid; m2 uuid; g1 uuid; tl uuid; s1 uuid;
  tags0 bigint; tagsum text; was0 jsonb; guards text; blocked0 jsonb;
begin
  perform set_config('lock_timeout', '5s', true);
  insert into public.agents (email, name) values ('rb-rf-agent@example.com', 'RB Agent') on conflict do nothing;
  perform set_config('request.jwt.claims', agent, true);
  -- what the files already there say today: 096 may only ever let more of them go, never fewer, and only for a document or history line
  select jsonb_object_agg(p.id::text, public.property_remove_block(p.id)) into blocked0 from public.properties p;
  select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) into guards from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal;

__MIGRATION__
  CHECK((select md5(string_agg(pg_get_triggerdef(t.oid), '|' order by c.relname, t.tgname)) from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal) = guards, 'a guard changed');
  select count(*) into k from public.properties p where coalesce(blocked0->>p.id::text, '') = '' and public.property_remove_block(p.id) <> ''
     and not exists (select 1 from public.property_documents d where d.property_id = p.id) and not exists (select 1 from public.property_timelines t join public.timeline_comments c on c.timeline_id = t.id where t.property_id = p.id);
  CHECK(k = 0, 'a file that could be removed now cannot');
  select count(*) into k from public.properties p where coalesce(blocked0->>p.id::text, '') <> '' and public.property_remove_block(p.id) = '' and blocked0->>p.id::text !~ '^(A document is filed|This file has a recorded history)';
  CHECK(k = 0, 'a file kept for something formal can now be removed');

  -- ═══ a file with only his own guff: a First visit, a draft appraisal, a document he filed, six photos, notes of calls ═══
  insert into public.properties (address) values ('14 Rbrf Street, Rbton') returning id into p1;
  insert into public.crm_contacts (display_name, legal_name) values ('Robin Rbrf', 'Robin Rbrf') returning id into c1;
  insert into public.first_visits (id, property_id, started_from, created_by) values (v1, p1, 'address', 'rb-rf-agent@example.com');
  insert into public.property_rooms (id, property_id, first_visit_id, base, label) values (gen_random_uuid(), p1, v1, 'kitchen', 'Kitchen');
  insert into public.appraisal_views (property_id, address, title) values (p1, '14 Rbrf Street, Rbton', 'RB draft') returning id into a1;
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by, mime_type) values
    (p1, 'Record of title', 'rb-title.pdf', 'properties/' || p1 || '/docs/rb-title.pdf', 'property-files', 'uploaded', 'rb-rf-agent@example.com', 'application/pdf') returning id into d1;
  for k in 1..6 loop
    insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by, mime_type) values
      (p1, 'Photo', 'rb' || k || '.jpg', 'properties/' || p1 || '/photos/rb' || k || '.jpg', 'property-files', 'uploaded', 'rb-rf-agent@example.com', 'image/jpeg') returning id into d2;
  end loop;
  insert into public.property_events (property_id, actor, kind) values (p1, 'rb-rf-agent@example.com', 'filed_as_different');
  insert into public.property_events (property_id, actor, kind) values (p1, 'rb-rf-agent@example.com', 'timeline_stage');
  insert into public.crm_property_links (contact_id, property_id, role) values (c1, p1, 'owner');
  insert into public.leads (kind, place, property_id, contact_id) values ('seller', '14 Rbrf Street', p1, c1) returning id into g1;
  insert into public.crm_communications (channel, summary) values ('call', 'RB rang about the garden') returning id into m1;
  insert into public.crm_communication_links (communication_id, contact_id, property_id, role) values (m1, c1, p1, 'about');
  insert into public.crm_communications (channel, summary) values ('meeting', 'RB called round') returning id into m2;
  insert into public.crm_communication_links (communication_id, lead_id, contact_id, role) values (m2, g1, c1, 'about');
  select count(*), md5(string_agg(to_jsonb(l)::text, '|' order by l.id)) into tags0, tagsum from public.crm_communication_links l;
  select to_jsonb(p) - 'updated_at' into was0 from public.properties p where p.id = p1;

  j := public.agent_property_removable(p1);
  CHECK(j->>'ok' = 'true' and j->>'why' = '', 'a file with only his own things can be removed');
  CHECK((select string_agg(e->>'text', '|') from jsonb_array_elements(j->'goes') e) = '1 First visit|1 draft appraisal|1 document you filed|6 photos', 'the list counts and names what goes');
  CHECK((select e->'names' from jsonb_array_elements(j->'goes') e where e->>'key' = 'documents') = '["Record of title"]'::jsonb, 'the document is named');
  CHECK((j->>'touches')::int = 2 and (j->>'goals')::int = 1, 'the notes of calls and visits and the goal are told as staying');
  CHECK(not exists (select 1 from jsonb_array_elements(j->'goes') e where e->>'key' not in ('visits', 'rooms', 'appraisals', 'agreements', 'appointments', 'checks', 'steps', 'documents', 'photos')), 'nothing else is on the list');

  -- a person named on it, a fact, or a goal added since: each is on the list or in the mark, and an old list removes nothing
  begin
    insert into public.property_people (property_id, position, legal_name, email) values (p1, 1, 'Pat Rbrf', 'rb-rf-pat@example.com');
    j2 := public.agent_property_remove(p1, j->>'seen'); it := (j2->>'state') || '|' || coalesce((select (e->>'text') || (e->'names')::text from jsonb_array_elements(j2->'now'->'goes') e where e->>'key' = 'people'), '');
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  CHECK(it = 'changed|1 person named on it["Pat Rbrf (rb-rf-pat@example.com)"]', 'a person on the file is told, with the email that opens it: ' || it);
  begin
    update public.properties set title_ref = 'RB1/1' where id = p1;
    j2 := public.agent_property_remove(p1, j->>'seen'); it := (j2->>'state') || '|' || (j2->'now'->'goes' @> '[{"key": "facts"}]'::jsonb)::text;
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  CHECK(it = 'changed|true', 'and what is recorded about the home: ' || it);
  begin
    insert into public.leads (kind, place, property_id) values ('seller', '14 Rbrf Street', p1);
    it := public.agent_property_remove(p1, j->>'seen')->>'state';
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  CHECK(it = 'changed', 'and a goal: ' || it);
  -- a formal paper by its name, whoever filed it
  foreach it in array array['Written appraisal given to owner', 'Authority to list', 'S&P', 'CDD form', 'trust_deed', 'deed of family trust', 'cdd_form', 'S and P', 'Listing authority'] loop
    begin
      update public.property_documents set title = it where id = d1; x := public.property_doc_block(d1);
      raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
    CHECK(x like '%is a formal paper', 'a formal paper by its name: ' || it);
  end loop;
  begin
    update public.property_documents set title = 'Cross lease plan' where id = d1; x := public.property_doc_block(d1);
    raise exception using errcode = 'RB001'; exception when sqlstate 'RB001' then null; end;
  CHECK(x = '', 'a cross lease plan is an ordinary title paper: ' || x);
  -- something is added between looking and tapping: refused, nothing changes, the list comes back
  insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by, mime_type) values
    (p1, 'LIM report', 'rb-lim.pdf', 'properties/' || p1 || '/docs/rb-lim.pdf', 'property-files', 'uploaded', 'rb-rf-agent@example.com', 'application/pdf') returning id into d2;
  j2 := public.agent_property_remove(p1, j->>'seen');
  CHECK(j2->>'state' = 'changed' and not public.property_is_removed(p1), 'a tap on an old list removes nothing');
  CHECK((select e->>'text' from jsonb_array_elements(j2->'now'->'goes') e where e->>'key' = 'documents') = '2 documents you filed', 'and the new list comes back');
  j2 := public.agent_property_remove(p1, null);
  CHECK(j2->>'state' = 'changed', 'no list looked at, nothing removed');
  j2 := public.agent_property_remove(p1, public.agent_property_removable(p1)->>'seen');
  CHECK(j2->>'state' = 'removed' and public.property_is_removed(p1), 'the tap on the list as it is removes it');
  select s.* into r from public.record_shelf s where s.kind = 'property' and s.record_id = p1;
  CHECK((select string_agg(coalesce(e->>'short', e->>'text'), ', ') from jsonb_array_elements(r.kept->'went') e) = '1 First visit, 1 draft appraisal, 2 documents, 6 photos', 'Removed can say what went with it');
  j2 := public.agent_property_remove(p1, 'x');
  CHECK(j2->>'state' = 'removed', 'a second tap says it is removed already');

  -- Tim's diary rule: no touch and no tag is lost, or changed
  CHECK((select count(*) from public.crm_communication_links) = tags0 and (select md5(string_agg(to_jsonb(l)::text, '|' order by l.id)) from public.crm_communication_links l) = tagsum, 'every tag on a call or visit is exactly as it was');
  CHECK((select count(*) from public.crm_communications where id in (m1, m2)) = 2, 'the calls and visits are kept');
  CHECK((select l.status from public.leads l where l.id = g1) = 'open', 'the goal stays open');

  -- while it is in Removed its documents and photos are read nowhere, and nothing of it was wiped
  set local role authenticated;
  select count(*) into k from public.property_documents where property_id = p1;
  reset role;
  CHECK(k = 0, 'Tim''s own pages read none of a removed file''s documents and photos');
  CHECK((select count(*) from public.property_documents where property_id = p1) = 8 and exists (select 1 from public.first_visits where id = v1) and exists (select 1 from public.appraisal_views where id = a1), 'nothing was wiped');
  perform public.agent_property_shelve(p1, 'restore');
  set local role authenticated;
  select count(*) into k from public.property_documents where property_id = p1;
  reset role;
  CHECK(k = 8 and not public.property_is_removed(p1), 'brought back whole: the documents and photos');
  CHECK((select to_jsonb(p) - 'updated_at' from public.properties p where p.id = p1) = was0, 'and the file itself, word for word');
  CHECK(not exists (select 1 from public.record_shelf where record_id in (p1, a1)), 'and its draft appraisal');

  -- ═══ what still keeps a file ═══
  -- a document: shared once (and unshared since), made by the system, formal, or by someone who can't be told
  update public.property_documents set shared_at = now() where id = d2;
  CHECK(public.property_remove_block(p1) = '"LIM report" has been shared with the owner, so this file can''t be removed', 'a shared document keeps the file, and is named');
  update public.property_documents set shared_at = null where id = d2;
  CHECK(public.property_remove_block(p1) like '"LIM report" has been shared%', 'shared once and unshared since still keeps it');
  insert into public.properties (address) values ('15 Rbrf Street, Rbton') returning id into p2;
  foreach x in array array['generated|system|Other|rb.pdf|came from a signing', 'uploaded|agent|Other|rb.pdf|can''t be told who filed', 'uploaded||Photo|rb.jpg|can''t be told who filed', 'uploaded|rb-rf-owner@example.com|Other|rb.pdf|can''t be told who filed',
      'uploaded|rb-rf-agent@example.com|Sale and purchase agreement|rb.pdf|is a formal paper', 'uploaded|rb-rf-agent@example.com|Identity document|rb.pdf|is a formal paper', 'dropped|rb-rf-agent@example.com|Signed listing form|rb.pdf|is a formal paper',
      'dropped|rb-rf-agent@example.com||Smith passport.pdf|is a formal paper'] loop
    begin
      insert into public.property_documents (property_id, kind, name, path, bucket, source, created_by, mime_type) values
        (p2, nullif(split_part(x, '|', 3), ''), split_part(x, '|', 4), 'properties/' || p2 || '/docs/x' || md5(x) || '.pdf', case when split_part(x, '|', 1) = 'uploaded' then 'property-files' else 'private' end,
         split_part(x, '|', 1), nullif(split_part(x, '|', 2), ''), 'application/pdf');
      it := public.property_remove_block(p2);
      raise exception 'undo_one';
    exception when others then if sqlerrm <> 'undo_one' then it := 'ERROR ' || sqlerrm; end if; end;
    CHECK(position(split_part(x, '|', 5) in it) > 0 and it like '%, so this file can''t be removed', 'a document that must keep the file did not');
  end loop;
  -- a document the page says is Tim's, filed under another sign-in: the history line tells, and it keeps the file
  perform set_config('request.jwt.claims', other, true);
  insert into public.property_documents (property_id, kind, name, path, source, created_by) values (p2, 'Rates notice', 'rb.pdf', 'agreements/x/rb.pdf', 'dropped', 'rb-rf-agent@example.com') returning id into d2;
  perform set_config('request.jwt.claims', agent, true);
  CHECK(public.property_doc_block(d2) like 'It can''t be told who filed%', 'the history line has the last word on who filed it');
  -- what was in Tim's own drop box, read by the reader, is his own
  insert into public.properties (address) values ('16 Rbrf Street, Rbton') returning id into p3;
  insert into public.property_documents (property_id, kind, name, path, source, created_by) values (p3, 'Past marketing proposal', 'rb.pdf', 'inbox/x/rb.pdf', 'dropped', 'rb-rf-agent@example.com') returning id into d2;
  CHECK(public.property_remove_block(p3) = '', 'a paper he dropped in to be read goes with the file');
  -- removed from the file already, but shared before that: still keeps it
  insert into public.property_document_events (property_id, document_id, actor, kind) values (p3, d2, 'rb-rf-agent@example.com', 'exported');
  CHECK(public.property_remove_block(p3) like '%has been used or sent%', 'an export handed on keeps the file');

  -- history: a kind not known today, or his own kind by someone else
  foreach x in array array['stage_changed|rb-rf-agent@example.com', 'something_new|rb-rf-agent@example.com', 'timeline_stage|rb-rf-owner@example.com', 'timeline_stage|system'] loop
    begin
      insert into public.property_events (property_id, actor, kind) values (p1, split_part(x, '|', 2), split_part(x, '|', 1));
      delete from public.property_documents where false;
      it := (select string_agg(e.kind, ',') from public.property_events e where e.property_id = p1);
      -- p1 also has the once-shared document, so ask on a clean file
      insert into public.properties (address) values ('17 Rbrf Street, Rbton') returning id into u;
      insert into public.property_events (property_id, actor, kind) values (u, split_part(x, '|', 2), split_part(x, '|', 1));
      it := public.property_remove_block(u);
      raise exception 'undo_one';
    exception when others then if sqlerrm <> 'undo_one' then it := 'ERROR ' || sqlerrm; end if; end;
    CHECK(it like 'This file has a recorded history%so this file can''t be removed', 'a history line that must keep the file did not');
  end loop;

  -- signing, agreements, questions, sign-ins, appraisals, offers, checks, a client's words: each on its own clean file, each names the thing
  for x, it in select * from (values
      ('update public.properties set stage = ''live'' where id = $1', 'been through signing'),
      ('update public.properties set stage = ''withdrawn'' where id = $1', 'been through signing'),
      ('insert into public.agreements (property_id, address, status, sent_at) values ($1, ''RB'', ''sent'', ''2025-12-03 10:00+13'')', 'An agreement was sent for this file on 3 December 2025'),
      ('insert into public.prelistings (property_id, address, contact_email, status, invited_at) values ($1, ''RB'', ''rb-rf-owner@example.com'', ''appraisal'', now())', 'Questions before we meet were sent for this file on'),
      ('insert into public.property_people (property_id, legal_name, email, user_id) values ($1, ''RB Owner'', '''', (select id from auth.users limit 1))', 'sign-in'),
      ('insert into public.property_inspections (property_id, created_by, sent_at) values ($1, ''rb'', now())', 'A disclosures check went to the owners on'),
      ('insert into public.timeline_comments (timeline_id, from_email, words) select id, ''rb-rf-owner@example.com'', ''RB hello'' from public.property_timelines where property_id = $1', 'written on this file''s timeline'),
      ('insert into public.campaign_stats (property_id, period_start, period_end) values ($1, current_date, current_date)', 'Marketing has started'),
      ('insert into public.buyer_feedback (property_id, feedback) values ($1, ''RB liked it'')', 'Marketing has started')
    ) as t(st, words) loop
    begin
      insert into public.properties (address) values ('18 Rbrf Street, Rbton') returning id into u;
      if x like '%auth.users%' and not exists (select 1 from auth.users) then raise exception 'skip_one'; end if;
      execute x using u;
      j := public.agent_property_removable(u);
      raise exception 'undo_one';
    exception when others then if sqlerrm = 'skip_one' then continue; elsif sqlerrm <> 'undo_one' then j := jsonb_build_object('why', 'ERROR ' || sqlerrm); end if; end;
    CHECK(j->>'ok' = 'false' and position(it in j->>'why') > 0 and j->>'why' ~ ', so (it|this file) can''t be removed$' and not j ? 'goes', 'something formal did not keep the file, or was not named');
    if right(bad, 40) like '%was not named; ' then bad := bad || '[' || left(x, 60) || ' gave ' || coalesce(j->>'why', '') || '] '; end if;
  end loop;
  -- a sent appraisal is named with its day
  insert into public.appraisal_views (property_id, address, title) values (p3, '16 Rbrf Street, Rbton', 'RB sent') returning id into a2;
  begin
    perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a2; perform set_config('app.appraisal_send', '', true);
    it := public.property_remove_block(p3); raise exception 'undo_one';
  exception when others then if sqlerrm <> 'undo_one' then it := 'ERROR ' || sqlerrm; end if; end;
  CHECK(it like 'An appraisal was sent to the owner%so this file can''t be removed', 'a sent appraisal keeps the file');

  -- ═══ a buyer plan (085) goes with its file, is counted, and a change to it is seen ═══
  insert into public.properties (address) values ('40 Rbrf Street, Rbton') returning id into p3;
  j2 := public.agent_buyers_save(p3, 0, gen_random_uuid(), '{"summary":"RB summary"}', jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'kind', 'tim', 'name', 'RB family')));
  j := public.agent_property_removable(p3);
  CHECK(j->>'ok' = 'true' and j->'goes' @> '[{"key":"buyers","n":1,"text":"1 buyer plan"}]', 'a buyer plan is not counted: ' || j::text);
  perform public.agent_buyers_save(p3, 1, gen_random_uuid(), '{"summary":"RB changed"}', '[]');
  CHECK(public.agent_property_remove(p3, j->>'seen')->>'state' = 'changed', 'a buyer plan changed since he looked is not seen');
  CHECK(public.agent_property_remove(p3, public.agent_property_removable(p3)->>'seen')->>'state' = 'removed' and exists (select 1 from public.buyer_plans where property_id = p3), 'a file with a buyer plan is not removed, or its plan is lost');
  CHECK(j->>'reports' = '0', 'an area report is counted where there is none');
  REFUSED(perform public.agent_buyers_save(p3, 2, gen_random_uuid(), '{"summary":"RB late"}', '[]'), 'in Removed', 'a buyer plan saved on a removed file');
  insert into public.properties (address) values ('41 Rbrf Street, Rbton') returning id into p2; perform public.agent_buyers_save(p2, 0, gen_random_uuid(), '{}', '[]');
  insert into public.area_reports (kind, own_listing, property_id, started_from, status, slug, token_hash) values ('seller', false, p2, 'property', 'ready', 'rbton', repeat('cd', 32));
  j := public.agent_property_removable(p2); CHECK(not j->'goes' @> '[{"key":"buyers"}]' and j->>'reports' = '1', 'an empty buyer plan is counted, or an area report is not said: ' || j::text);
  perform public.agent_property_shelve(p3, 'restore'); CHECK((select summary from public.buyer_plans where property_id = p3) = 'RB changed', 'brought back, its buyer plan is not as it was');

  -- ═══ who may call it ═══
  perform set_config('request.jwt.claims', other, true);
  REFUSED(perform public.agent_property_removable(p1), 'Agent only', 'a client asking what can be removed');
  REFUSED(perform public.agent_property_remove(p1, 'x'), 'Agent only', 'a client removing a file');
  perform set_config('request.jwt.claims', agent, true);
  foreach x in array array['shelf_day(timestamptz)', 'property_doc_block(uuid)', 'property_goes_with(uuid)', 'property_remove_block(uuid)', 'buyer_plan_there(uuid)'] loop
    CHECK(not has_function_privilege('anon', ('public.' || x)::regprocedure, 'execute') and not has_function_privilege('authenticated', ('public.' || x)::regprocedure, 'execute'), 'a helper can be called from outside');
  end loop;
  foreach x in array array['agent_property_removable(uuid)', 'agent_property_remove(uuid, text)', 'agent_property_shelve(uuid, text)'] loop
    CHECK(not has_function_privilege('anon', ('public.' || x)::regprocedure, 'execute') and has_function_privilege('authenticated', ('public.' || x)::regprocedure, 'execute'), 'the grants on a function are wrong');
  end loop;

  if bad = '' then raise exception 'ROLLBACK all % checks passed', n; else raise exception 'ROLLBACK PROBLEMS (of % checks): %', n, bad; end if;
end $t$;
