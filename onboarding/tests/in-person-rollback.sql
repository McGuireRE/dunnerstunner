-- Rollback test for migration 053 (the softer standard blurb on the closing panel, look 10, and Your priorities answered with Tim in
-- person). Run with onboarding/tests/in-person-rollback.js, which puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. Nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong.
-- Needs the stand-in chain to 052 with tests/cron-standin.sql (local PostgreSQL only, never live). Invented data only (marked RB).
do $t$
declare out text := ''; x text; j jsonb; pid uuid; aid uuid; aid2 uuid; aid3 uuid; sid uuid; cid uuid; tid1 uuid; tid2 uuid; rid uuid; tr uuid; tr2 uuid; tr3 uuid; n int; qtext text;
  dana text := '{"sub":"00000000-0000-4000-8000-0000000000f5","email":"rb-dana@example.com","role":"authenticated"}';
  others_before text; sb_before text; inp_before text; sug_before text; snaps_before text; trg_before text; pol_before text;
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000f1","email":"rb-owner@example.com","role":"authenticated"}';
  other text := '{"sub":"00000000-0000-4000-8000-0000000000f2","email":"rb-co-owner@example.com","role":"authenticated"}';
  stranger text := '{"sub":"00000000-0000-4000-8000-0000000000f3","email":"rb-stranger@example.com","role":"authenticated"}';
  agentj text := '{"sub":"00000000-0000-4000-8000-0000000000f4","email":"rb-agent@example.com","role":"authenticated"}';
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  insert into public.properties (address) values ('RB 9 Together Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'),
    (pid, 2, 'Casey Rbowner', '', 'rb-co-owner@example.com', 'owner'), (pid, 3, 'Sam Rbcontact', '', 'rb-contact@example.com', 'contact'), (pid, 4, 'Nomail Rbowner', '', '', 'owner');
  -- both owners share one contact record (so 028's qa_vendor would let each read the other's: 050's restrictive policy must stop it)
  insert into public.crm_contacts (display_name) values ('RB Robin and Casey') returning id into cid;
  insert into public.person_links (contact_id, source, source_id, property_id) select cid, 'property_people', pp.id, pid from public.property_people pp where pp.email in ('rb-owner@example.com', 'rb-co-owner@example.com');
  insert into public.crm_contact_methods (contact_id, kind, value_norm) values (cid, 'email', 'rb-owner@example.com'), (cid, 'email', 'rb-co-owner@example.com');
  -- a draft written from its set-up with the earlier standard blurb, one with Tim's own blurb, and one already sent (holding the earlier words)
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB std', 'RB 9 Together Street, Rbvale', 'draft', '2026-11-20', jsonb_build_object('v', 1, 'header', 'own', 'closer', jsonb_build_object('feeBlurb', '__OLD__')),
     '{"ranges":[{"key":"A","option":"Your home","low":500000,"high":540000}],"method":{"name":"Deadline sale","key":"deadline","text":"RB."}}',
     jsonb_build_array(jsonb_build_object('type', 'closer', 'heading', 'RB ready', 'feeBlurb', '  __OLD__  ', 'button', 'RB go', 'signoff', 'RB bye'))) returning id into aid;
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB own', 'RB 9 Together Street, Rbvale', 'draft', '2026-11-20', '{"v":1,"header":"own","closer":{"feeBlurb":"RB my own words about the fee."}}',
     '{"ranges":[{"key":"A","option":"Your home","low":500000,"high":540000}]}', '[{"type":"closer","feeBlurb":"RB my own words about the fee."}]') returning id into aid2;
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB sent', 'RB 9 Together Street, Rbvale', 'draft', '2026-11-20', jsonb_build_object('v', 1, 'header', 'own', 'closer', jsonb_build_object('feeBlurb', '__OLD__')),
     '{"ranges":[{"key":"A","option":"Your home","low":500000,"high":540000}]}', jsonb_build_array(jsonb_build_object('type', 'closer', 'feeBlurb', '__OLD__'))) returning id into aid3;
  j := public.appraisal_snapshot_build(aid3, null);
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, seal_sha256)
    values (aid3, aid3, pid, 1, j->'content', j->'paths', '[{"email":"rb-owner@example.com"},{"email":"rb-co-owner@example.com"}]', 'rb-agent@example.com', repeat('f', 64)) returning id into sid;
  perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = aid3; perform set_config('app.appraisal_send', '', true);
  insert into public.appraisal_templates (name, setup) values ('RB tpl std', jsonb_build_object('v', 1, 'closer', jsonb_build_object('feeBlurb', '__OLD__', 'heading', 'RB keep'))) returning id into tid1;
  insert into public.appraisal_templates (name, setup) values ('RB tpl own', '{"v":1,"closer":{"feeBlurb":"RB a template of my own."}}') returning id into tid2;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'appraisal_priorities_inputs', 'appraisal_priorities_suggest_save', 'qa_priorities_mine');
  sb_before := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  inp_before := pg_get_functiondef('public.appraisal_priorities_inputs(uuid)'::regprocedure);
  sug_before := pg_get_functiondef('public.appraisal_priorities_suggest_save(uuid,text,jsonb,text)'::regprocedure);
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;
  select string_agg(tablename || '.' || policyname || '.' || permissive || '.' || md5(coalesce(qual, '')), ',' order by tablename, policyname) into pol_before from pg_policies where schemaname = 'public';

  $mig$__MIGRATION__$mig$;

  -- ── what changed, and only that ──
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'appraisal_priorities_inputs', 'appraisal_priorities_suggest_save', 'qa_priorities_mine', 'ap_blurb_old', 'ap_blurb_new', 'ap_pri_words', 'ap_pri_owners',
      'ap_pri_view', 'ap_pri_chain', 'ap_pri_who', 'ap_pri_row_tim', 'ap_pri_group', 'ap_pri_group_key', 'guard_pri_members', 'agent_priorities_people', 'agent_priorities_together_read', 'agent_priorities_in_person_save', 'agent_priorities_in_person_finish');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal and tgname <> 'appraisal_priorities_members_kept';
  if x is distinct from trg_before then out := out || 'A TRIGGER CHANGED; '; else out := out || 'every earlier trigger unchanged (one new: a shared set''s owners never change); '; end if;
  select string_agg(tablename || '.' || policyname || '.' || permissive || '.' || md5(coalesce(qual, '')), ',' order by tablename, policyname) into x from pg_policies where schemaname = 'public' and policyname <> 'qa_answers_priorities_shared';
  if x is distinct from pol_before then out := out || 'A POLICY CHANGED; '; else out := out || 'every earlier policy unchanged; '; end if;
  x := replace(replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), $b$__B__$b$, ''), '''v'', 1, ''look'', 10, ''title''', '''v'', 1, ''look'', 9, ''title''');
  if x = sb_before then out := out || 'the snapshot build: 051 plus only the blurb block and look 10; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 053; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_priorities_inputs(uuid)'::regprocedure), $b2$__B2__$b2$, '');
  if x = inp_before then out := out || 'the inputs: 050 plus only the in-person block; '; else out := out || 'THE INPUTS CHANGED BEYOND 053; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_priorities_suggest_save(uuid,text,jsonb,text)'::regprocedure), ', ''heard'', ''in_person'')', ', ''heard'')');
  if x = sug_before then out := out || 'suggest save: 050 plus only the in_person kind; '; else out := out || 'SUGGEST SAVE CHANGED BEYOND 053; '; end if;

  -- ── 1. the softer standard blurb ──
  if public.ap_blurb_old() = '__OLD__' and public.ap_blurb_new() = '__NEW__' then out := out || 'the database''s two blurbs match the page''s word for word; '; else out := out || 'BLURBS DIFFER FROM THE PAGE; '; end if;
  if (select setup->'closer'->>'feeBlurb' from public.appraisal_templates where id = tid1) = '__NEW__' and (select setup->'closer'->>'heading' from public.appraisal_templates where id = tid1) = 'RB keep'
    then out := out || 'a template holding the earlier standard blurb takes the new one (its other words kept); '; else out := out || 'TEMPLATE NOT UPDATED; '; end if;
  if (select setup->'closer'->>'feeBlurb' from public.appraisal_templates where id = tid2) = 'RB a template of my own.' then out := out || 'an edited template is left alone; '; else out := out || 'EDITED TEMPLATE CHANGED; '; end if;
  if (select setup->'closer'->>'feeBlurb' from public.appraisal_views where id = aid) = '__NEW__' and (select s->>'feeBlurb' from public.appraisal_views v, jsonb_array_elements(v.sections) s where v.id = aid and s->>'type' = 'closer') = '__NEW__'
     and (select s->>'heading' from public.appraisal_views v, jsonb_array_elements(v.sections) s where v.id = aid and s->>'type' = 'closer') = 'RB ready'
    then out := out || 'an unsent appraisal with the earlier words takes the new ones (set-up and its written panel); '; else out := out || 'UNSENT APPRAISAL NOT UPDATED; '; end if;
  if (select setup->'closer'->>'feeBlurb' from public.appraisal_views where id = aid2) = 'RB my own words about the fee.' then out := out || 'Tim''s own blurb is kept; '; else out := out || 'OWN BLURB CHANGED; '; end if;
  if (select setup->'closer'->>'feeBlurb' from public.appraisal_views where id = aid3) = '__OLD__' and (select s->>'feeBlurb' from public.appraisal_views v, jsonb_array_elements(v.sections) s where v.id = aid3 and s->>'type' = 'closer') = '__OLD__'
     and (select s->>'feeBlurb' from public.appraisal_snapshots z, jsonb_array_elements(z.content->'sections') s where z.id = sid and s->>'type' = 'closer') = '__OLD__' and (select (content->>'look')::int from public.appraisal_snapshots where id = sid) = 9
    then out := out || 'a sent appraisal and its sealed look 9 copy keep the earlier words; '; else out := out || 'A SENT APPRAISAL CHANGED; '; end if;
  -- sealing: look 10; earlier standard words (however spaced) sealed as the new; Tim's own kept; a panel with no words stays wordless
  update public.appraisal_views set sections = jsonb_build_array(jsonb_build_object('type', 'closer', 'feeBlurb', E'__OLD__\n')) where id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  if (j->'content'->>'look')::int = 10 and (select s->>'feeBlurb' from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'closer') = '__NEW__' then out := out || 'sealed at look 10 with the new standard words; '; else out := out || 'SEAL WRONG: ' || coalesce(j->'content'->>'look', '?') || '; '; end if;
  j := public.appraisal_snapshot_build(aid2, null);
  if (select s->>'feeBlurb' from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'closer') = 'RB my own words about the fee.' then out := out || 'Tim''s own words sealed as they are; '; else out := out || 'OWN WORDS CHANGED AT SEAL; '; end if;
  update public.appraisal_views set sections = '[{"type":"opinion"}]' where id = aid2;
  j := public.appraisal_snapshot_build(aid2, null);
  if (select s from jsonb_array_elements(j->'content'->'sections') s where s->>'type' = 'closer') = '{"type":"closer"}'::jsonb then out := out || 'the default panel is sealed wordless (the page draws the words for its look); '; else out := out || 'DEFAULT PANEL WRONG; '; end if;

  -- ── 2. answered with Tim in person ──
  -- a vendor can't call any of Tim's functions
  perform set_config('request.jwt.claims', vendor, true); execute 'set local role authenticated';
  begin perform public.agent_priorities_in_person_save(aid, 'rb-owner@example.com', 'pri_prompt', '{"text":"RB sneaky"}'); out := out || 'A VENDOR SAVED AS TIM; '; exception when others then
    if sqlerrm = 'Agent only' then out := out || 'a vendor can''t save as Tim; '; else out := out || 'VENDOR SAVE ERR ' || sqlerrm || '; '; end if; end;
  begin perform public.agent_priorities_people(aid); out := out || 'A VENDOR LISTED THE OWNERS; '; exception when others then out := out || 'nor list the owners; '; end;
  begin perform public.agent_priorities_together_read(aid, 'together'); out := out || 'A VENDOR READ AS TIM; '; exception when others then out := out || 'nor read as Tim; '; end;
  begin perform public.agent_priorities_in_person_finish(aid, 'together'); out := out || 'A VENDOR FINISHED AS TIM; '; exception when others then out := out || 'nor finish as Tim; '; end;
  execute 'set local role anon';
  begin perform public.agent_priorities_in_person_save(aid, 'together', 'pri_prompt', '{"text":"x"}'); out := out || 'ANON SAVED; '; exception when insufficient_privilege then out := out || 'anon can''t call it at all; '; end;
  execute 'reset role';
  select q->>'text' into qtext from jsonb_array_elements(public.ap_pri_for(aid)->'qs') q where q->>'key' = 'pri_prompt';
  -- Tim
  perform set_config('request.jwt.claims', agentj, true); execute 'set local role authenticated';
  j := public.agent_priorities_people(aid);
  if (select jsonb_agg(p->>'email' order by p->>'email') from jsonb_array_elements(j->'people') p) = '["rb-co-owner@example.com", "rb-owner@example.com"]'::jsonb
     and (select p->>'name' from jsonb_array_elements(j->'people') p where p->>'email' = 'rb-owner@example.com') = 'Robin' and not (j ? 'contact_id') and position('contact_id' in j::text) = 0
    then out := out || 'who''s answering: the owners with an email (never a contact), by the name they go by; '; else out := out || 'PEOPLE WRONG: ' || j::text || '; '; end if;
  begin perform public.agent_priorities_in_person_save(aid, 'rb-contact@example.com', 'pri_prompt', '{"text":"x"}'); out := out || 'A CONTACT WAS CHOSEN; '; exception when others then out := out || 'only an owner (or together) can be chosen; '; end;
  begin perform public.agent_priorities_in_person_save(aid, 'rb-stranger@example.com', 'pri_prompt', '{"text":"x"}'); out := out || 'A STRANGER WAS CHOSEN; '; exception when others then out := out || 'never a stranger; '; end;
  j := public.agent_priorities_in_person_save(aid, 'RB-Owner@example.com', 'pri_prompt', '{"text":"RB moving north","confirmed":true}');
  select id into rid from public.appraisal_priorities where chain_id = aid and email = 'rb-owner@example.com';
  if (select value from public.qa_answers where source = 'appraisal_priorities' and source_ref = rid and question_key = 'pri_prompt') = jsonb_build_object('q', qtext, 'type', 'text', 'text', 'RB moving north', 'with_tim', true)
     and (select recorded_by from public.qa_answers where source_ref = rid and question_key = 'pri_prompt') = 'rb-agent@example.com'
     and (select contact_id from public.qa_answers where source_ref = rid and question_key = 'pri_prompt') = cid
     and (select with_tim_by from public.appraisal_priorities where id = rid) = 'rb-agent@example.com' and not (select together from public.appraisal_priorities where id = rid)
    then out := out || 'an answer saves for that person, marked with Tim in person, recorded by Tim, on their contact (a confirm flag dropped); '; else out := out || 'IN-PERSON SAVE WRONG; '; end if;
  perform public.agent_priorities_in_person_save(aid, 'together', 'pri_prompt', '{"text":"RB we all want a quiet sale"}');
  select id into tr from public.appraisal_priorities where chain_id = aid and together;
  if (select together and members = array['rb-co-owner@example.com', 'rb-owner@example.com'] and contact_id is null from public.appraisal_priorities where id = tr)
    then out := out || 'all of us together: one shared set linked to every owner on file; '; else out := out || 'TOGETHER ROW WRONG; '; end if;
  j := public.agent_priorities_together_read(aid, 'together');
  if j->'answers'->'pri_prompt'->>'text' = 'RB we all want a quiet sale' and position('"counts"' in (j->'set')::text) = 0 then out := out || 'Tim carries on where the set was; '; else out := out || 'TOGETHER READ WRONG; '; end if;
  perform public.agent_priorities_in_person_finish(aid, 'together');
  if (select finished_at is not null and seen_at is not null from public.appraisal_priorities where id = tr) then out := out || 'finishing with Tim needs nothing on Needs you; '; else out := out || 'FINISH WRONG; '; end if;
  begin perform public.agent_priorities_in_person_save(aid, 'together', 'not_a_question', '{"text":"x"}'); out := out || 'A STRAY KEY SAVED; '; exception when others then out := out || 'only a question on this appraisal; '; end;
  execute 'reset role';
  -- privacy: each owner reads only their own, or the shared set they are in
  perform set_config('request.jwt.claims', vendor, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref = rid;
  if n = 1 then out := out || 'Robin reads their own in-person answers; '; else out := out || 'ROBIN CAN''T READ OWN (' || n || '); '; end if;
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref = tr;
  if n = 1 then out := out || 'and the shared set; '; else out := out || 'ROBIN CAN''T READ THE SHARED SET (' || n || '); '; end if;
  perform set_config('request.jwt.claims', other, true);
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref = rid;
  if n = 0 then out := out || 'Casey can''t read Robin''s in-person answers, though they share a contact; '; else out := out || 'CASEY READ ROBIN''S ANSWERS; '; end if;
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref = tr;
  if n = 1 then out := out || 'Casey reads the shared set; '; else out := out || 'CASEY CAN''T READ THE SHARED SET; '; end if;
  perform set_config('request.jwt.claims', stranger, true);
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref in (rid, tr);
  if n = 0 then out := out || 'a stranger reads none; '; else out := out || 'A STRANGER READ ANSWERS; '; end if;
  begin perform 1 from public.appraisal_priorities limit 1; select count(*) into n from public.appraisal_priorities; if n = 0 then out := out || 'and no rows; '; else out := out || 'A STRANGER SEES ROWS; '; end if;
    exception when insufficient_privilege then out := out || 'and no rows; '; end;
  execute 'reset role';
  -- Robin can carry on on their own page with what they answered in person (it is their own row)
  perform set_config('request.jwt.claims', vendor, true); execute 'set local role authenticated';
  j := public.vendor_priorities_read(sid);
  execute 'reset role';
  -- the suggestions: Robin's own in-person answers feed Robin's, never Casey's and never the shared set's
  j := public.appraisal_priorities_inputs(aid);
  if exists (select 1 from jsonb_array_elements(j) p, jsonb_array_elements(p->'sources') s where p->>'email' = 'rb-owner@example.com' and s->>'kind' = 'in_person' and s->>'text' = 'RB moving north')
     and not exists (select 1 from jsonb_array_elements(j) p, jsonb_array_elements(p->'sources') s where s->>'text' like '%quiet sale%')
     and not exists (select 1 from jsonb_array_elements(j) p, jsonb_array_elements(p->'sources') s where p->>'email' = 'rb-co-owner@example.com' and s->>'kind' = 'in_person')
    then out := out || 'in-person answers feed only that person''s suggestions; '; else out := out || 'INPUTS WRONG: ' || j::text || '; '; end if;
  n := public.appraisal_priorities_suggest_save(aid, 'rb-owner@example.com', '{"pri_date":{"answer":{"text":"RB by March"},"sources":[{"kind":"in_person","question":"Q","text":"RB moving north"}]}}', 'rb-model');
  if n = 1 then out := out || 'a suggestion may rest on an in-person answer; '; else out := out || 'IN-PERSON SOURCE REFUSED; '; end if;
  n := public.appraisal_priorities_suggest_save(aid, 'rb-owner@example.com', '{"pri_price":{"answer":{"text":"RB x"},"sources":[{"kind":"tims_notes","question":"Q","text":"x"}]}}', 'rb-model');
  if n = 0 then out := out || 'never on anything else; '; else out := out || 'OTHER SOURCE KEPT; '; end if;
  -- the shared-set row can't pretend to be a person, nor a person's row be shared
  begin update public.appraisal_priorities set together = true where id = rid; out := out || 'A PERSON''S ROW BECAME SHARED; '; exception when others then out := out || 'a person''s row can''t become shared; '; end;
  begin update public.appraisal_priorities set members = members || array['rb-stranger@example.com'] where id = tr; out := out || 'A SHARED SET GAINED A MEMBER; '; exception when others then out := out || 'a shared set''s owners never change; '; end;

  -- ── a shared set belongs to exactly the owners there when it was made ──
  -- Casey is removed from the property; Tim then starts "All of us together" with Robin alone: a new set, never merged into the first
  delete from public.person_links where source = 'property_people' and source_id = (select id from public.property_people where property_id = pid and email = 'rb-co-owner@example.com');
  delete from public.property_people where property_id = pid and email = 'rb-co-owner@example.com';
  perform set_config('request.jwt.claims', agentj, true); execute 'set local role authenticated';
  perform public.agent_priorities_in_person_save(aid, 'together', 'pri_prompt', '{"text":"RB after Casey left"}');
  execute 'reset role';
  select id into tr2 from public.appraisal_priorities where chain_id = aid and together and id <> tr;
  if tr2 is not null and (select members from public.appraisal_priorities where id = tr2) = array['rb-owner@example.com'] and (select members from public.appraisal_priorities where id = tr) = array['rb-co-owner@example.com', 'rb-owner@example.com']
     and (select value->>'text' from public.qa_answers where source_ref = tr and question_key = 'pri_prompt') = 'RB we all want a quiet sale'
    then out := out || 'with an owner gone, together starts a new set (the first set and its owners untouched); '; else out := out || 'NO NEW SET AFTER A REMOVAL; '; end if;
  perform set_config('request.jwt.claims', other, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref in (tr, tr2);
  if n = 0 then out := out || 'the removed owner reads neither set, at once; '; else out := out || 'THE REMOVED OWNER STILL READS (' || n || '); '; end if;
  execute 'reset role';
  -- Dana is added later; together again: a third set, and Dana reads only that one
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 5, 'Dana Rbowner', 'Dana', 'rb-dana@example.com', 'owner');
  perform set_config('request.jwt.claims', agentj, true); execute 'set local role authenticated';
  j := public.agent_priorities_people(aid);
  if not (j->'together_started')::boolean then out := out || 'a new group starts afresh; '; else out := out || 'A NEW GROUP SEES AN OLD SET AS STARTED; '; end if;
  j := public.agent_priorities_together_read(aid, 'together');
  if j->'answers' = '{}'::jsonb then out := out || 'and Tim sees none of an earlier group''s answers under it; '; else out := out || 'AN EARLIER GROUP''S ANSWERS CARRIED OVER; '; end if;
  perform public.agent_priorities_in_person_save(aid, 'together', 'pri_prompt', '{"text":"RB with Dana now"}');
  execute 'reset role';
  select id into tr3 from public.appraisal_priorities where chain_id = aid and together and id not in (tr, tr2);
  if tr3 is not null and (select members from public.appraisal_priorities where id = tr3) = array['rb-dana@example.com', 'rb-owner@example.com'] and (select count(*) from public.appraisal_priorities where chain_id = aid and together) = 3
    then out := out || 'an owner added later makes a new set; '; else out := out || 'NO NEW SET AFTER AN ADDITION; '; end if;
  perform set_config('request.jwt.claims', dana, true); execute 'set local role authenticated';
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref in (tr, tr2);
  if n = 0 then out := out || 'the new owner never sees an earlier set; '; else out := out || 'THE NEW OWNER READ AN EARLIER SET; '; end if;
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref = tr3;
  if n = 1 then out := out || 'only the set they were part of; '; else out := out || 'THE NEW OWNER CAN''T READ THEIR SET; '; end if;
  perform set_config('request.jwt.claims', vendor, true);
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and source_ref in (tr, tr2, tr3);
  if n = 3 then out := out || 'the owner who stayed reads every set they were in; '; else out := out || 'THE REMAINING OWNER READS ' || n || ' OF 3; '; end if;
  execute 'reset role';
  raise exception 'ROLLBACK %', out;
end $t$;
