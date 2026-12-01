-- Rollback test for migration 050 (the closing panel and Your priorities: look 8). Run with onboarding/tests/priorities-rollback.js,
-- which puts the whole migration inside the block, so one statement applies it, runs the checks and then raises, which undoes it all.
-- Nothing is kept. Lower case reads as expected; CAPITALS mean something was wrong. Needs the stand-in chain to 049 plus
-- tests/priorities-standin.sql (local PostgreSQL only, never live). Self-contained, invented data only (every name marked RB).
do $t$
declare out text := ''; x text; j jsonb; j0 jsonb; pid uuid; aid uuid; aid2 uuid; sid uuid; sid2 uuid; rid uuid; cid uuid; plid uuid; n int; ok boolean;
  others_before text; acl_wp text; acl_build text; acl_clean text; acl_tcl text; sb_before text; clean_before text; tcl_before text; snaps_before text; trg_before text;
  wp_cases jsonb := '["plain words", {"a": ["the fee is low"]}, "sold as is", {"x": {"y": "commission"}}, 12, null, {"note": "fees"}, ["as-is"], {"feeBlurbX": "fee"}]';
  wp_before text[];
  vendor text := '{"sub":"00000000-0000-4000-8000-0000000000c1","email":"rb-owner@example.com","role":"authenticated"}';
  other text := '{"sub":"00000000-0000-4000-8000-0000000000c2","email":"rb-co-owner@example.com","role":"authenticated"}';
  stranger text := '{"sub":"00000000-0000-4000-8000-0000000000c3","email":"rb-stranger@example.com","role":"authenticated"}';
  agentj text := '{"sub":"00000000-0000-4000-8000-0000000000c4","email":"rb-agent@example.com","role":"authenticated"}';
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent') on conflict do nothing;
  insert into public.properties (address) values ('RB 5 Panel Road, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, email, role) values (pid, 1, 'Robin Rbowner', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbowner', 'rb-co-owner@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections) values
    (pid, 'RB panel', 'RB 5 Panel Road, Rbvale', 'draft', '2026-11-20', '{"v":1,"header":"own"}',
     '{"ranges":[{"key":"A","option":"Your home","low":500000,"high":540000}],"method":{"name":"Deadline sale","key":"deadline","text":"RB."}}', '[{"type":"heading","text":"The price opinion"},{"type":"opinion"}]') returning id into aid;
  j0 := public.appraisal_snapshot_build(aid, null);
  select array_agg(public.appraisal_wording_problem(c) order by i) into wp_before from jsonb_array_elements(wp_cases) with ordinality as e(c, i);
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into others_before from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean', 'appraisal_template_clean', 'appraisal_wording_problem');
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_wp from pg_proc p where p.oid = 'public.appraisal_wording_problem(jsonb)'::regprocedure;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_build from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_clean from pg_proc p where p.oid = 'public.appraisal_section_clean(jsonb)'::regprocedure;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into acl_tcl from pg_proc p where p.oid = 'public.appraisal_template_clean(jsonb)'::regprocedure;
  sb_before := pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure);
  clean_before := pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure);
  tcl_before := pg_get_functiondef('public.appraisal_template_clean(jsonb)'::regprocedure);
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into snaps_before from public.appraisal_snapshots s;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into trg_before from pg_trigger where not tgisinternal;

  $mig$__MIGRATION__$mig$;

  -- ── what changed, and only that ──
  select coalesce(string_agg(to_jsonb(s)::text, '|' order by id), '') into x from public.appraisal_snapshots s;
  if x is distinct from snaps_before then out := out || 'A SEALED COPY CHANGED; '; else out := out || 'sealed copies unchanged; '; end if;
  select string_agg(md5(pg_get_functiondef(p.oid)), ',' order by p.oid) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('appraisal_snapshot_build', 'appraisal_section_clean', 'appraisal_template_clean', 'appraisal_wording_problem', 'ap_one', 'ap_pri_set', 'ap_pri_for', 'ap_pri_answer', 'ap_pri_row',
      'vendor_priorities_read', 'vendor_priorities_save', 'vendor_priorities_finish', 'qa_priorities_mine', 'agent_priorities_corner', 'agent_priorities_show', 'agent_priorities_seen', 'appraisal_priorities_inputs', 'appraisal_priorities_suggest_save');
  if x is distinct from others_before then out := out || 'ANOTHER FUNCTION CHANGED; '; else out := out || 'every other function unchanged; '; end if;
  select string_agg(tgrelid::regclass::text || '.' || tgname || '.' || md5(pg_get_triggerdef(oid)), ',' order by tgrelid::regclass::text, tgname) into x from pg_trigger where not tgisinternal;
  if x is distinct from trg_before then out := out || 'A TRIGGER CHANGED; '; else out := out || 'every trigger unchanged; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_wording_problem(jsonb)'::regprocedure;
  if x is distinct from acl_wp then out := out || 'GRANTS CHANGED (WORDING); '; else out := out || 'wording grants kept; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure;
  if x is distinct from acl_build then out := out || 'GRANTS CHANGED (BUILD); '; else out := out || 'build grants kept; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_section_clean(jsonb)'::regprocedure;
  if x is distinct from acl_clean then out := out || 'GRANTS CHANGED (CLEAN); '; else out := out || 'clean grants kept; '; end if;
  select coalesce(p.proacl::text, '') || '/' || p.prosecdef::text || '/' || coalesce(array_to_string(p.proconfig, ','), '') || '/' || p.provolatile::text into x from pg_proc p where p.oid = 'public.appraisal_template_clean(jsonb)'::regprocedure;
  if x is distinct from acl_tcl then out := out || 'GRANTS CHANGED (TEMPLATE CLEAN); '; else out := out || 'template clean grants kept; '; end if;
  x := replace(replace(pg_get_functiondef('public.appraisal_snapshot_build(uuid,jsonb)'::regprocedure), $b2$__B2__$b2$, ''), '''v'', 1, ''look'', 8, ''title''', '''v'', 1, ''look'', 7, ''title''');
  if x = sb_before then out := out || 'the snapshot build: 049 plus only the closer block and look 8; '; else out := out || 'THE SNAPSHOT BUILD CHANGED BEYOND 050; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_section_clean(jsonb)'::regprocedure), $b1$__B1__$b1$, '');
  if x = clean_before then out := out || 'the section clean: 049 plus only the closer block; '; else out := out || 'THE SECTION CLEAN CHANGED BEYOND 050; '; end if;
  x := replace(pg_get_functiondef('public.appraisal_template_clean(jsonb)'::regprocedure), $b4$__B4__$b4$, '');
  if x = tcl_before then out := out || 'the template clean: 049 plus only the closer and priorities block; '; else out := out || 'THE TEMPLATE CLEAN CHANGED BEYOND 050; '; end if;
  -- the wording rule: the same answer for anything without the two keys
  select bool_and(public.appraisal_wording_problem(c) is not distinct from wp_before[i]) into ok from jsonb_array_elements(wp_cases) with ordinality as e(c, i);
  if ok then out := out || 'the wording rule answers as before without the two keys; '; else out := out || 'THE WORDING RULE CHANGED; '; end if;
  if public.appraisal_wording_problem('{"closer":{"feeBlurb":"Until you have decided, the fee can wait."},"pri":{"feePreamble":"We will talk about fees and commission when you are ready."}}') = ''
     and public.appraisal_wording_problem('{"feeBlurb":"a fee of 2%"}') like '%never a figure%' and public.appraisal_wording_problem('{"feeBlurb":"$500 fee"}') like '%never a figure%'
     and public.appraisal_wording_problem('{"feePreamble":"three per cent"}') like '%never a figure%' and public.appraisal_wording_problem('{"feeBlurb":"sold as is"}') like '%as is%'
     and public.appraisal_wording_problem('{"feeBlurb":"fine","button":"talk fees"}') like 'Fees and commission%' and public.appraisal_wording_problem('{"feeBlurb":{"deep":["1 thing"]}}') like '%never a figure%'
    then out := out || 'the blurb and opening line may name the fee in words, never a figure; "as is" refused there; the fee refused everywhere else; '; else out := out || 'FEE WORDING RULE WRONG; '; end if;

  -- ── the panel, sealed at look 8 ──
  j := public.appraisal_snapshot_build(aid, null);
  if (j0->'content'->>'look') = '7' and (j->'content'->>'look') = '8' then out := out || 'look 7 before, look 8 now; '; else out := out || 'LOOK WRONG; '; end if;
  if (j->'content'->'sections'->-1) = '{"type":"closer"}'::jsonb and (j->'content'->'sections') - (-1) = (j0->'content'->'sections') and ((j->'content') - 'look' - 'sections') = ((j0->'content') - 'look' - 'sections')
     and j->'paths' = j0->'paths' then out := out || 'no panel of its own: the standard one last; everything else sealed as 049 sealed it; '; else out := out || 'DEFAULT PANEL WRONG: ' || (j->'content'->'sections'->-1)::text || '; '; end if;
  update public.appraisal_views set sections = sections || '[{"type":"closer","heading":"RB ready","feeBlurb":"RB the fee can wait.","button":"RB talk","signoff":"RB soon","start":"2027-02-01","secret":"RB-TIM-ONLY","pri":{"feePreamble":"RB"}}]'::jsonb,
    setup = setup || '{"closer":{"feeBlurb":"RB the fee can wait."},"priorities":{"feePreamble":"RB fees later."}}'::jsonb where id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  if (select c from jsonb_array_elements(j->'content'->'sections') c where c->>'type' = 'closer') = '{"type":"closer","heading":"RB ready","feeBlurb":"RB the fee can wait.","button":"RB talk","signoff":"RB soon","start":"2027-02-01"}'::jsonb and position('RB-TIM-ONLY' in j::text) = 0 and position('RB fees later' in j::text) = 0
    then out := out || 'the panel sealed with its words and start date only; the question set never sealed; the guard lets the fee words through; '; else out := out || 'PANEL WRONG: ' || j::text || '; '; end if;
  begin update public.appraisal_views set sections = sections || '[{"type":"closer","feeBlurb":"RB a 3% fee"}]'::jsonb where id = aid; out := out || 'A FIGURE IN THE BLURB WAS SAVED; ';
  exception when others then if sqlerrm like '%never a figure%' then out := out || 'a figure in the blurb refused on save; '; else out := out || 'FIGURE ERROR: ' || sqlerrm || '; '; end if; end;
  update public.appraisal_views set sections = sections - (-1) || '[{"type":"closer","signoff":"RB call 021 555 1234"}]'::jsonb where id = aid;
  begin perform public.appraisal_snapshot_build(aid, null); out := out || 'A PHONE NUMBER IN THE PANEL WAS SEALED; ';
  exception when others then if sqlerrm like '%phone number%' then out := out || 'a phone number in the panel refused at Send; '; else out := out || 'PANEL CONTACT ERROR: ' || sqlerrm || '; '; end if; end;
  update public.appraisal_views set sections = (select jsonb_agg(s) from jsonb_array_elements(sections) s where s->>'type' <> 'closer') || '[{"type":"closer","start":"next week"}]'::jsonb where id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  if (select c from jsonb_array_elements(j->'content'->'sections') c where c->>'type' = 'closer') = '{"type":"closer"}'::jsonb then out := out || 'a start that isn''t a date left out; '; else out := out || 'BAD START KEPT; '; end if;

  -- ── the question set, cleaned (the same rule as qa-core.js priSet) ──
  j := public.ap_pri_set(null);
  if jsonb_array_length(j->'qs') = 9 and j->>'title' = 'Your priorities' and j->>'feePreamble' like 'You''ll be well looked after.%' and position('commission' in j::text) = 0 and j->>'thanks' = 'Thank you. Tim will be in touch shortly to talk through the next step.'
     and (select string_agg(q->>'key' || ':' || (q->>'counts'), ',' order by i) from jsonb_array_elements(j->'qs') with ordinality as e(q, i)) = 'pri_prompt:motivation,pri_date:time,pri_price:price,pri_most_or_sooner:none,pri_other_props:none,pri_ready:time,pri_met_all:none,pri_deciders:none,pri_preferred:none'
    then out := out || 'none: the standard nine, with their corners, and no word of commission; '; else out := out || 'STANDARD SET WRONG: ' || j::text || '; '; end if;
  j := public.ap_pri_set('{"title":"  RB  title ","qs":[{"key":"pri_preferred","text":"RB who?","type":"choice","choices":["RB Agency A","RB Agency B"]},{"key":"pri_c_abc123","text":"RB custom","type":"choice","choices":["Only one"],"counts":"time","off":true},
     {"key":"pri_c_abc123","text":"RB repeat"},{"key":"BAD key","text":"RB bad"},{"key":"pri_c_tick99","text":"RB tick","type":"tick","tick":""},{"key":"pri_ready","text":"","type":"choice"},{"key":"pri_date","text":"RB d","type":"date","choices":["x","y"],"help":"RB help","counts":"odd"}]}');
  if j->>'title' = 'RB title' and (select string_agg(q->>'key' || '/' || (q->>'type') || '/' || (q->'choices')::text || '/' || (q->>'off') || '/' || (q->>'counts') || '/' || (q->>'tick'), '|' order by i) from jsonb_array_elements(j->'qs') with ordinality as e(q, i))
       = 'pri_preferred/text/[]/false/none/|pri_c_abc123/text/[]/true/time/|pri_c_tick99/tick/[]/false/none/Happy to be guided by the market|pri_date/date/[]/false/none/'
    then out := out || 'the preferred agent is always open text; one choice is open text; repeats, bad keys and blank wording dropped; the tick label defaulted; '; else out := out || 'SET CLEAN WRONG: ' || j::text || '; '; end if;
  j := public.appraisal_template_clean('{"closer":{"heading":"RB h","feeBlurb":"RB fee words","odd":"x","button":5},"priorities":{"qs":[{"key":"pri_prompt","text":"RB why?","counts":"motivation","secret":"x"}]}}');
  if j->'closer' = '{"heading":"RB h","feeBlurb":"RB fee words"}'::jsonb and j->'priorities'->'qs'->0->>'text' = 'RB why?' and not (j->'priorities'->'qs'->0 ? 'secret')
    then out := out || 'a template keeps the panel words and the question set, cleaned; '; else out := out || 'TEMPLATE WRONG: ' || j::text || '; '; end if;

  -- ── the vendor answers on a sent copy ──
  update public.appraisal_views set setup = setup || '{"priorities":{"qs":[{"key":"pri_prompt","text":"RB why move?","counts":"motivation"},{"key":"pri_ready","text":"RB ready?","type":"choice","choices":["Yes","Not yet"],"counts":"time"},
    {"key":"pri_c_extra1","text":"RB your own question","type":"date"},{"key":"pri_met_all","text":"RB switched off","off":true},{"key":"pri_c_phone1","text":"RB call 021 555 1234"}]}}'::jsonb,
    sections = (select jsonb_agg(s) from jsonb_array_elements(sections) s where s->>'type' <> 'closer') where id = aid;
  j := public.appraisal_snapshot_build(aid, null);
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, seal_sha256)
    values (aid, aid, pid, 1, j->'content', j->'paths', '[{"email":"rb-owner@example.com"},{"email":"rb-co-owner@example.com"}]', 'rb-agent@example.com', repeat('c', 64)) returning id into sid;
  insert into public.crm_contacts (display_name) values ('RB Robin') returning id into cid;
  -- the two owners share one contact record (as a couple often does), with both emails on it
  insert into public.person_links (contact_id, source, source_id, property_id) select cid, 'property_people', pp.id, pid from public.property_people pp where pp.email in ('rb-owner@example.com', 'rb-co-owner@example.com');
  insert into public.crm_contact_methods (contact_id, kind, value_norm) values (cid, 'email', 'rb-owner@example.com'), (cid, 'email', 'rb-co-owner@example.com');
  insert into public.qa_answers (question_key, property_id, contact_id, value, source, source_ref, by_vendor, recorded_by) values ('timing_when', pid, cid, '"RB-OWN-QUESTIONNAIRE-WORDS"', 'questionnaire', gen_random_uuid(), true, 'rb-owner@example.com');
  perform set_config('request.jwt.claims', vendor, true);
  execute 'set local role authenticated';
  j := public.vendor_priorities_read(sid);
  if (select string_agg(q->>'key', ',' order by i) from jsonb_array_elements(j->'set'->'qs') with ordinality as e(q, i)) = 'pri_prompt,pri_ready,pri_c_extra1,pri_met_all' and j->'answers' = '{}'::jsonb and (j->>'finished') = 'false' and position('counts' in j::text) = 0
    then out := out || 'the set read from the sent appraisal (without what counts toward Tim''s triangle), a question with a phone number left out; '; else out := out || 'READ WRONG: ' || j::text || '; '; end if;
  j := public.vendor_priorities_save(sid, 'pri_prompt', '{"text":"  RB we need room for the grandchildren  ","choice":"x","secret":"y"}');
  begin perform public.vendor_priorities_save(sid, 'pri_ready', '{"choice":"Yes","confirmed":true}'); out := out || 'A CONFIRMATION WITH NO SUGGESTION SAVED; ';
  exception when others then if sqlerrm like '%no suggestion to confirm%' then out := out || 'a confirmation with no suggestion refused; '; else out := out || 'CONFIRM ERROR: ' || sqlerrm || '; '; end if; end;
  j := public.vendor_priorities_save(sid, 'pri_ready', '{"choice":"Yes"}');
  j := public.vendor_priorities_save(sid, 'pri_c_extra1', '{"date":"2027-03-01","text":"RB settlement"}');
  begin perform public.vendor_priorities_save(sid, 'pri_met_all', '{"choice":"Yes"}'); out := out || 'A SWITCHED-OFF QUESTION SAVED; '; exception when others then out := out || 'a question switched off refused; '; end;
  begin perform public.vendor_priorities_save(sid, 'pri_ready', '{"choice":"Maybe"}'); out := out || 'A CHOICE NOT OFFERED SAVED; '; exception when others then out := out || 'a choice not offered refused; '; end;
  begin perform public.vendor_priorities_save(sid, 'pri_nope', '{"text":"x"}'); out := out || 'AN UNKNOWN QUESTION SAVED; '; exception when others then out := out || 'an unknown question refused; '; end;
  begin perform public.vendor_priorities_save(sid, 'pri_prompt', jsonb_build_object('text', repeat('x', 2001))); out := out || 'A LONG ANSWER SAVED; '; exception when others then out := out || 'a long answer refused; '; end;
  j := public.vendor_priorities_read(sid);
  if j->'answers'->'pri_prompt' = '{"q":"RB why move?","type":"text","text":"RB we need room for the grandchildren"}'::jsonb and j->'answers'->'pri_ready' = '{"q":"RB ready?","type":"choice","choice":"Yes"}'::jsonb
     and j->'answers'->'pri_c_extra1' = '{"q":"RB your own question","type":"date","date":"2027-03-01","text":"RB settlement"}'::jsonb
    then out := out || 'answers saved as they go, each with the wording they saw and only what its type allows; '; else out := out || 'ANSWERS WRONG: ' || (j->'answers')::text || '; '; end if;
  begin perform 1 from public.appraisal_priorities; select count(*) into n from public.appraisal_priorities; if n = 0 then out := out || 'a vendor reads none of Tim''s rows (the triangle, ticks, suggestions); '; else out := out || 'A VENDOR READ TIM''S ROWS; '; end if;
  exception when others then out := out || 'a vendor reads none of Tim''s rows; '; end;
  begin update public.appraisal_priorities set corners = '{}'; out := out || 'A VENDOR WROTE A ROW; '; exception when others then out := out || 'a vendor writes no row directly; '; end;
  begin insert into public.qa_answers (question_key, value, source, by_vendor) values ('pri_prompt', '"x"', 'appraisal_priorities', true); out := out || 'A VENDOR WROTE AN ANSWER DIRECTLY; '; exception when others then out := out || 'no direct answer writes; '; end;
  begin perform public.appraisal_priorities_inputs(aid); out := out || 'A VENDOR READ THE AI INPUTS; '; exception when others then out := out || 'the AI inputs are not for signed-in users; '; end;
  begin perform public.agent_priorities_corner((select id from public.appraisal_priorities limit 1), 'time', true); out := out || 'A VENDOR TICKED A CORNER; '; exception when others then out := out || 'only Tim ticks a corner; '; end;
  -- another owner on the same copy sees only their own (none yet)
  perform set_config('request.jwt.claims', other, true);
  j := public.vendor_priorities_read(sid);
  if j->'answers' = '{}'::jsonb then out := out || 'another owner never sees the first owner''s answers; '; else out := out || 'ANOTHER OWNER SAW ANSWERS; '; end if;
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities';
  if n = 0 then out := out || 'nor reads them in the bank, though they share a contact record; '; else out := out || 'ANOTHER OWNER READ ' || n || ' ANSWERS THROUGH THE SHARED CONTACT; '; end if;
  -- the policy leaves every other source as it was: through the shared contact, 028's qa_vendor still shows the questionnaire answer
  select count(*) into n from public.qa_answers where source = 'questionnaire' and question_key = 'timing_when';
  if n = 1 then out := out || 'other sources read as before; '; else out := out || 'OTHER SOURCES CHANGED (' || n || '); '; end if;
  perform set_config('request.jwt.claims', vendor, true);
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities';
  if n = 3 then out := out || 'the owner reads their own three; '; else out := out || 'OWNER READS ' || n || '; '; end if;
  perform set_config('request.jwt.claims', other, true);
  j := public.vendor_priorities_save(sid, 'pri_prompt', '{"text":"RB-CO-PRIORITY-WORDS"}');
  perform set_config('request.jwt.claims', vendor, true);
  select count(*) into n from public.qa_answers where source = 'appraisal_priorities' and value::text like '%RB-CO-PRIORITY%';
  if n = 0 then out := out || 'and the owner never reads the co-owner''s; '; else out := out || 'THE OWNER READ THE CO-OWNER''S; '; end if;
  perform set_config('request.jwt.claims', other, true);
  perform set_config('request.jwt.claims', stranger, true);
  begin perform public.vendor_priorities_read(sid); out := out || 'A STRANGER READ; '; exception when others then out := out || 'a stranger refused; '; end;
  begin perform public.vendor_priorities_save(sid, 'pri_prompt', '{"text":"x"}'); out := out || 'A STRANGER SAVED; '; exception when others then out := out || 'a stranger can''t save; '; end;
  perform set_config('request.jwt.claims', vendor, true);
  j := public.vendor_priorities_finish(sid); j := public.vendor_priorities_finish(sid);
  execute 'reset role';
  select id into rid from public.appraisal_priorities where email = 'rb-owner@example.com';
  select count(*) into n from public.appraisal_priorities where id = rid and finished_at is not null and contact_id = cid and jsonb_array_length(qset->'qs') = 4 and seen_at is null;
  if n = 1 then out := out || 'finished once, the set they saw kept with their row, filed to their contact; '; else out := out || 'ROW WRONG; '; end if;
  if exists (select 1 from public.qa_questions where key = 'pri_c_extra1' and grp = 'priorities' and text = 'RB your own question') and (select count(*) from public.qa_answers where source = 'appraisal_priorities' and source_ref = rid and property_id = pid and contact_id = cid and by_vendor) = 3
    then out := out || 'the answers in the question bank for the person and property, Tim''s own question added to the bank; '; else out := out || 'BANK WRONG; '; end if;

  -- ── the AI inputs: only what they told Tim in writing, and the What I heard lines he ticked ──
  insert into public.prelistings (address, contact_email, contact_name, status, property_id) values ('RB 5 Panel Road, Rbvale', 'rb-owner@example.com', 'Robin', 'appraisal', pid) returning id into plid;
  insert into public.qa_answers (question_key, property_id, contact_id, value, source, source_ref, by_vendor) values
    ('reason_selling', pid, null, '"RB we are moving to be near family"', 'questionnaire', plid, true),
    ('price_thoughts', pid, cid, '"RB about 520k"', 'appointment_confirmation', null, true),
    ('reason_selling', pid, cid, '"RB-CO-OWNER-WORDS on the shared contact"', 'appointment_confirmation', null, true),
    ('tim_notes', pid, cid, '"RB-TIM-NOTE"', 'tim', null, false),
    ('client_heart', pid, cid, '"RB-HEART"', 'first_visit', null, false),
    ('timing_when', pid, cid, '"RB-FIRST-VISIT-WORDS"', 'first_visit', null, true),
    ('agent_choice_same_fee', pid, null, '"RB-OTHER-PERSON"', 'questionnaire', gen_random_uuid(), true);
  insert into public.appraisal_views (property_id, title, address, status, prepared_on, setup, fields, sections)
    select property_id, title, address, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid returning id into aid2;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, property_id, version, content, paths, recipients, sent_by, seal_sha256)
    select aid2, aid, pid, 2, jsonb_set(content, '{sections}', (content->'sections') || '[{"type":"heard","items":["RB you want a quiet sale"]}]'::jsonb), paths, recipients, sent_by, repeat('d', 64) from public.appraisal_snapshots where id = sid returning id into sid2;
 update public.qa_answers set recorded_by = 'rb-owner@example.com' where value = '"RB about 520k"'::jsonb;
  update public.qa_answers set recorded_by = 'rb-co-owner@example.com' where value::text like '%RB-CO-OWNER-WORDS%';
  j := public.appraisal_priorities_inputs(aid);
  x := (select string_agg(p->>'email' || '=' || (select string_agg(s->>'kind' || ':' || (s->>'text'), ';' order by (s->>'n')::int) from jsonb_array_elements(p->'sources') s), '|' order by p->>'email') from jsonb_array_elements(j) p);
  if x = 'rb-co-owner@example.com=appointment_confirmation:RB-CO-OWNER-WORDS on the shared contact;heard:RB you want a quiet sale|rb-owner@example.com=questionnaire:RB we are moving to be near family;appointment_confirmation:RB about 520k;heard:RB you want a quiet sale'
     and position('RB-CO-PRIORITY' in j::text) = 0
     and position('RB-TIM-NOTE' in j::text) = 0 and position('RB-HEART' in j::text) = 0 and position('RB-FIRST-VISIT' in j::text) = 0 and position('RB-OTHER-PERSON' in j::text) = 0
    then out := out || 'per person, never per contact: the co-owner''s words never reach the owner''s suggestions; the AI reads only each person''s own written answers and the ticked What I heard lines (never Tim''s notes, the client heart, a first-visit note or someone else''s); '; else out := out || 'INPUTS WRONG: ' || coalesce(x, 'none') || '; '; end if;
  n := public.appraisal_priorities_suggest_save(aid, 'rb-owner@example.com', '{"pri_prompt":{"answer":{"text":"RB to be near family"},"sources":[{"kind":"questionnaire","question":"q","text":"RB we are moving"}]},
    "pri_ready":{"answer":{"choice":"Yes"},"sources":[{"kind":"tim","text":"RB-TIM-NOTE"}]},"pri_met_all":{"answer":{"choice":"Yes"},"sources":[{"kind":"heard","text":"x"}]},"pri_nope":{"answer":{"text":"x"},"sources":[{"kind":"heard","text":"x"}]}}', 'claude-haiku');
  select suggestions into j from public.appraisal_priorities where id = rid;
  if n = 1 and (select array_agg(k order by k) from jsonb_object_keys(j) k) = array['pri_prompt'] and j->'pri_prompt'->'answer' = '{"text":"RB to be near family"}'::jsonb and (j->'pri_prompt'->>'shown') = 'false'
    then out := out || 'a suggestion kept only with an allowed source, for a question on show, unticked; '; else out := out || 'SUGGESTIONS WRONG: ' || j::text || '; '; end if;
  -- the vendor sees a suggestion only once Tim ticks it, and never its sources
  perform set_config('request.jwt.claims', vendor, true); execute 'set local role authenticated';
  j := public.vendor_priorities_read(sid2);
  if j->'suggestions' = '{}'::jsonb then out := out || 'an unticked suggestion never reaches the vendor; '; else out := out || 'AN UNTICKED SUGGESTION SHOWED; '; end if;
  execute 'reset role'; perform set_config('request.jwt.claims', agentj, true);
  j := public.agent_priorities_show(rid, 'pri_prompt', true);
  j := public.agent_priorities_corner(rid, 'motivation', true);
  begin perform public.agent_priorities_corner(rid, 'luck', true); out := out || 'AN ODD CORNER TICKED; '; exception when others then out := out || 'only Time, Motivation or Price; '; end;
  perform public.agent_priorities_seen(rid);
  perform set_config('request.jwt.claims', vendor, true); execute 'set local role authenticated';
  j := public.vendor_priorities_read(sid2);
  -- answered already, so even a ticked suggestion isn't offered for that question
  if j->'suggestions' = '{}'::jsonb and position('sources' in j::text) = 0 and position('corners' in j::text) = 0 and position('motivation' in (j - 'set')::text) = 0 then out := out || 'a ticked suggestion for a question already answered isn''t offered; nothing of Tim''s in the read; '; else out := out || 'READ LEAKED: ' || j::text || '; '; end if;
  execute 'reset role';
  delete from public.qa_answers where source = 'appraisal_priorities' and question_key = 'pri_prompt';
  perform set_config('request.jwt.claims', vendor, true); execute 'set local role authenticated';
  j := public.vendor_priorities_read(sid2);
  j0 := public.vendor_priorities_save(sid2, 'pri_prompt', '{"text":"RB to be near family","confirmed":true}');
  if j->'suggestions' = '{"pri_prompt":{"text":"RB to be near family"}}'::jsonb and (j0->>'saved') = 'true' then out := out || 'a ticked suggestion offered as its words only, and confirmed; '; else out := out || 'TICKED SUGGESTION WRONG: ' || (j->'suggestions')::text || '; '; end if;
  execute 'reset role';
  select * into j from (select to_jsonb(a) from public.appraisal_priorities a where id = rid) z;
  if (j->'corners'->'motivation'->>'on') = 'true' and j->>'seen_at' is not null then out := out || 'Tim''s tick and Needs you done recorded; '; else out := out || 'AGENT FUNCTIONS WRONG; '; end if;
  raise exception 'ROLLBACK %', out;
end $t$;
