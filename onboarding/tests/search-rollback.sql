-- The rollback test for 114 (one search bar). Built into one block by search-rollback.js; raises at the end, so nothing is kept.
-- Every place that is searched has one made-up word of its own planted in it (qz...), and so has every place that is not. All names are made up.
do $t$
declare out text := ''; good int := 0; bad int := 0; agent text; j jsonb; j2 jsonb; x text; r record; n0 bigint; n1 bigint; t0 timestamptz; part int; parts int; ldu uuid; ldr uuid; fu uuid; hj uuid;
  h1 uuid; h2 uuid; hgone uuid; hold uuid; hblank uuid; p1 uuid; p2 uuid; pold uuid; parch uuid; pgone uuid; ld uuid; ld2 uuid; ld3 uuid; ldj uuid; e1 uuid; e2 uuid; e3 uuid; e4 uuid; e5 uuid; v1 uuid := gen_random_uuid(); v2 uuid := gen_random_uuid(); ins uuid; pre uuid;
  a1 uuid; a2 uuid; a3 uuid; a4 uuid; ag uuid; ofr uuid; tg uuid; sl uuid; law uuid; lic uuid; fv uuid; ag2 uuid; rm uuid := gen_random_uuid();
begin
  -- in pieces, for live, where the whole of it is too slow for one go: `set local qz.part = '3/8'` before this block runs the third of eight
  -- (every place and everything left out shared over the first six, how words match in the seventh, the rest in the eighth). Unset: all of it.
  parts := coalesce(nullif(split_part(current_setting('qz.part', true), '/', 2), '')::int, 1); part := coalesce(nullif(split_part(current_setting('qz.part', true), '/', 1), '')::int, 1);
  if parts not in (1, 8) or part not between 1 and parts then raise exception 'qz.part is not a piece of eight'; end if;
  __MIGRATION__
  select jsonb_build_object('role', 'authenticated', 'aal', 'aal2', 'email', a.email, 'sub', gen_random_uuid())::text into agent from public.agents a order by a.created_at limit 1;
  -- found(word, h or p or o, id, line, only): is that profile found, with a line of that sort (and, with only, in the search of just that one)?
  create function pg_temp.qzf(w text, k text, id uuid, line text, opts jsonb default '{}') returns jsonb language sql as $f$
    select e.v || jsonb_build_object('line', l.v) from jsonb_array_elements(public.agent_search(w, opts)->'found') e(v) left join lateral (select z.v from jsonb_array_elements(e.v->'lines') z(v) where line is null or z.v->>'k' = line limit 1) l on true
     where e.v->>'k' = k and e.v->>'id' = id::text and (line is null or l.v is not null) $f$;
  create function pg_temp.qzn(w text, opts jsonb default '{}') returns boolean language sql as $f$
    select a->'found' = '[]'::jsonb and a->'total' = '{"h":0,"p":0,"o":0}'::jsonb and coalesce(a->'people'->>'n', '0') = '0' and coalesce(a->'also'->>'letters', '0') = '0' and coalesce(a->'also'->>'sales', '0') = '0' from (select public.agent_search(w, opts) a) z $f$;

  -- ── who may ask ──
  perform set_config('request.jwt.claims', '', true);
  REFUSED(perform public.agent_search('sample'), 'Agent only', 'not signed in');
  perform set_config('request.jwt.claims', '{"role":"authenticated","aal":"aal2","email":"qz-nobody@example.com","sub":"00000000-0000-4000-8000-000000000001"}', true);
  REFUSED(perform public.agent_search('sample'), 'Agent only', 'signed in, but not the agent');
  -- (somebody with a code set up: live has one already; only the stand-in needs one made)
  select f.user_id into law from auth.mfa_factors f where f.status::text = 'verified' limit 1;
  if law is null then law := gen_random_uuid(); insert into auth.mfa_factors (user_id, status) values (law, 'verified'); end if;
  perform set_config('request.jwt.claims', (agent::jsonb || jsonb_build_object('aal', 'aal1', 'sub', law))::text, true);
  REFUSED(perform public.agent_search('sample'), 'Agent only', 'the agent without his code');
  CHECK(not has_function_privilege('anon', 'public.agent_search(text,jsonb)', 'execute') and has_function_privilege('authenticated', 'public.agent_search(text,jsonb)', 'execute'), 'only somebody signed in may call it');
  CHECK((select count(*) = 4 and bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('search_words', 'search_walk', 'search_rows', 'search_snip')), 'nobody may call the four helpers');
  CHECK((select count(*) = 5 and bool_and(p.provolatile in ('s', 'i')) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('agent_search', 'search_words', 'search_walk', 'search_rows', 'search_snip')), 'all five are read only by their making');
  perform set_config('request.jwt.claims', agent, true);

  -- ── made-up records, a word in each place ──
  insert into public.properties (address, stage) values ('12 Qzexample Street, Qzville', 'live') returning id into h1;
  insert into public.properties (address, stage) values ('120 Qzexample Street, Qzville', 'appraisal') returning id into h2;
  insert into public.properties (address, stage) values ('9 Qzgone Road, Qzville', 'live') returning id into hgone;
  insert into public.properties (address, replaced_by) values ('', h1) returning id into hold;
  insert into public.properties (address) values ('') returning id into hblank;
  update public.properties set owners_on_title = 'Qztitleowner' where id = h1;
  insert into public.crm_contacts (display_name, first_name, last_name, legal_name, preferred_name, organisation_name, notes, summary, how_met_note) values ('Jo Qzsample', 'Jo', 'Qzsample', 'Joanna Qzlegal', 'Qzpref', 'Qzorganisation', 'Has a heat pump. Qzpersonnote.', 'Qzsummary', 'Qzhowmet') returning id into p1;
  insert into public.crm_contacts (display_name, notes) values ('Wiremu Qzwhānau', 'nothing much') returning id into p2;
  insert into public.crm_contacts (display_name, notes, archived_at, custom) values ('Josephine Qzoldname', 'Qzoldpersonnote', now(), jsonb_build_object('joined_to', p1)) returning id into pold;
  insert into public.crm_contacts (display_name, notes, archived_at) values ('Qzarchived Person', 'Qzarchivednote', now()) returning id into parch;
  insert into public.crm_contacts (display_name, notes) values ('Qzremoved Person', 'Qzremovedpersonnote') returning id into pgone;
  insert into public.crm_contact_methods (contact_id, kind, value) values (p1, 'mobile', '021 555 01 47'), (p1, 'email', 'qzemail@example.com'), (pold, 'phone', '(03) 555-0199');
  insert into public.crm_tags (name) values ('Qztag') returning id into tg; insert into public.crm_contact_tags (contact_id, tag_id) values (p1, tg);
  insert into public.crm_profiles (contact_id, profile_type, motivation, suburbs, criteria) values (p1, 'buyer', 'Qzmotivation', array['Qzsuburbwanted'], '{"timeframe":"Qztimeframe","timeframe_by":"Qzplumbing"}');
  insert into public.crm_property_links (contact_id, property_id, role, is_current) values (p1, h1, 'owner', true), (pgone, hgone, 'owner', true);
  insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by) values (pgone, 'property_people', gen_random_uuid(), hgone, 'owner', 'tim');
  insert into public.property_people (property_id, role, legal_name, pref_name) values (h2, 'owner', 'Sam Qztypedowner', 'Sam');
  insert into public.property_fact_values (property_id, key, value, display, label, source, recorded_at) values (h1, 'pHeat', '"Qzoldheat"', 'Qzoldheat', 'Heating', 'council', now() - interval '2 days'), (h1, 'pHeat', '"Qznewheat"', 'Qznewheat', 'Heating', 'council', now());
  insert into public.property_rooms (id, property_id, base, label, notes, tim_note, features) values (rm, hold, 'kitchen', 'Qzscullery', 'Qzroomnotes under the window', 'Qzroomtim', '["Qzfeature"]');
  insert into public.property_rooms (id, property_id, base, label, notes, archived_at) values (gen_random_uuid(), h1, 'lounge', 'Lounge', 'Qzroomgone', now());
  insert into public.property_inspections (property_id, created_by, notes) values (h1, 'tim', '{"roof":"Qzdisclosure"}') returning id into ins;
  insert into public.property_notes (prop_key, body, created_by, audience) values (public.sales_prop_key('12 Qzexample Street, Qzville'), 'Qzhomeprivate', 'tim', 'private'), (public.sales_prop_key('12 Qzexample Street, Qzville'), 'Qzhomeprospects', 'tim', 'prospects');
  insert into public.property_notes (prop_key, body, created_by, audience, removed_at) values (public.sales_prop_key('12 Qzexample Street, Qzville'), 'Qzhomenotegone', 'tim', 'private', now());
  insert into public.leads (kind, property_id, contact_id, said, notes, told_by, signs) values ('seller', h1, p1, 'Qzsaid', 'Qzleadnotes', 'Qztoldby', array['scaffolding']) returning id into ld;
  insert into public.leads (kind, contact_id, place, notes) values ('buyer', p2, 'Qzplacewanted', 'Qzbuyernotes') returning id into ld2;
  insert into public.lead_people (lead_id, contact_id, part) values (ld, p2, 'co_owner');
  insert into public.leads (kind, notes) values ('buyer', 'Qznobodylead') returning id into ld3;
  insert into public.leads (kind, property_id, notes, status, closed_at, closed_reason) values ('seller', h1, 'Qzjoinedlead', 'closed', now(), 'joined') returning id into ldj;
  insert into public.crm_communications (channel, summary, subject, occurred_at) values ('call', 'Talked about the heat pumps and Qzdiarywords', 'Qzdiarysubject', now() - interval '3 days') returning id into e1;
  insert into public.crm_communication_links (communication_id, contact_id) values (e1, p1); insert into public.crm_communication_links (communication_id, contact_id) values (e1, p2); insert into public.crm_communication_links (communication_id, property_id) values (e1, h1);
  insert into public.diary_answers (communication_id, batch, n, question, answer, by) values (e1, gen_random_uuid(), 1, 'Which?', 'Qzdiaryanswer', 'tim');
  insert into public.diary_accounts (communication_id, version, made_by, body, basis) values (e1, 1, 'tim', 'Qzapproved account', 'x'); update public.diary_accounts set approved_at = now(), approved_by = 'tim' where communication_id = e1;
  insert into public.diary_accounts (communication_id, version, made_by, body, basis) values (e1, 2, 'ai', 'Qznotapproved', 'x');
  insert into public.diary_personal (communication_id, client_key, body, by) values (e1, gen_random_uuid(), 'Qzkeptapart', 'tim');
  insert into public.claude_filings (kind, state, words, tags, print) values ('note', 'in', 'Qzclaudenote', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', p1), jsonb_build_object('kind', 'property', 'id', h1)), 'qz1'), ('note', 'undone', 'Qzclaudeundone', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', p1)), 'qz2'), ('entry', 'waiting', 'Qzclaudewaiting', jsonb_build_array(jsonb_build_object('kind', 'person', 'id', p1)), 'qz3');
  -- a lead Claude started and he took back, as 111's undo leaves it; and one he took back and then opened again
  insert into public.leads (kind, property_id, contact_id, said, notes, status, closed_at, closed_reason, closed_note) values ('seller', h2, p2, 'Qztookbacksaid', 'Qztookbacknotes', 'closed', now(), 'other', 'Undone: Claude had started it') returning id into ldu;
  insert into public.leads (kind, property_id, contact_id, said) values ('seller', h2, p2, 'Qzopenedagain') returning id into ldr;
  insert into public.claude_filings (kind, state, words, made, print) values ('lead', 'undone', 'x', jsonb_build_object('lead', ldu), 'qz4'), ('lead', 'undone', 'x', jsonb_build_object('lead', ldr), 'qz5');
  insert into public.claude_filings (kind, state, words, tags, print) values ('note', 'in', 'Qztookbackclaude', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', ldu)), 'qz6'), ('note', 'in', 'Qzleadclaude', jsonb_build_array(jsonb_build_object('kind', 'lead', 'id', ld)), 'qz7');
  insert into public.crm_tasks (title, lead_id, due_at, source) values ('Qztookbackstep', ldu, now(), 'lead');
  insert into public.crm_contact_methods (contact_id, kind, value) values (p2, 'mobile', '0225550123');
  -- a home joined to another by the portal's own join, which takes its address off it
  insert into public.properties (address) values ('31 Qzkeeper Street') returning id into hj;
  foreach x in array array['31 Qzkeeper Street, Qzoldaddress', '31 Qzkeeper St'] loop
    insert into public.properties (address) values (x) returning id into ldr; j := public.agent_double_get('home', hj, ldr); j := public.agent_home_double_join(hj, ldr, j->>'seen');
    if j->>'state' is distinct from 'joined' or (select btrim(address) <> '' or replaced_by <> hj from public.properties where id = ldr) then raise exception 'the join in the test did not go: % %', x, j; end if;
  end loop;
  -- taken back, opened again, worked, and closed by himself: his, so it is found
  insert into public.leads (kind, contact_id, property_id, said, status, closed_at, closed_reason, closed_note) values ('seller', p2, h2, 'Qzhisagain', 'closed', now(), 'other', 'Qzhisown closing words') returning id into ldr;
  insert into public.claude_filings (kind, state, words, made, print) values ('lead', 'undone', 'x', jsonb_build_object('lead', ldr), 'qz8');
  insert into public.property_documents (property_id, name, title, path, kind) values (h1, 'AML_qzunderaml_x.pdf', 'Scan', 'x/1.pdf', 'Other'), (h1, 'Qzscan ID.pdf', 'Scan', 'x/2.pdf', 'Other'), (h1, 'x.pdf', 'Qzbirth birth certificate', 'x/3.pdf', 'Other'), (h1, 'x.pdf', 'Qzcdd customer due diligence', 'x/4.pdf', 'Other'), (h1, 'x.pdf', 'Qzkindid', 'x/5.pdf', 'ID'),
    (h1, 'x.pdf', 'Qzofferfile $777,000', 'x/6.pdf', 'Offer'), (h1, 'Offer_qzamountname_777,000.pdf', 'Scan', 'x/7.pdf', 'Other'), (h1, 'photoID_qzrunid.jpg', 'Scan', 'x/9.pdf', 'Other'), (h1, 'AMLform qzrunaml.pdf', 'Scan', 'x/10.pdf', 'Other'), (h1, 'x.pdf', 'Qzdotid I.D. scan', 'x/11.pdf', 'Other'), (h1, 'photoid qzlowid.jpg', 'Scan', 'x/15.pdf', 'Other'), (h1, 'amlform qzlowaml.pdf', 'Scan', 'x/16.pdf', 'Other'), (h1, 'BirthCert qzruncert.pdf', 'Scan', 'x/12.pdf', 'Other'), (h1, '750k offer qzamountfirst.pdf', 'Scan', 'x/13.pdf', 'Other'), (h1, 'Counteroffer 1.2mil qzamountcounter.pdf', 'Scan', 'x/14.pdf', 'Other'), (h1, 'x.pdf', 'Qzplainfile of the midden', 'x/8.pdf', 'Other');
  insert into public.crm_communications (channel, summary, occurred_at) values ('call', repeat('Lorem ipsum dolor ', 40) || 'Ring them on 021 555 0777', now() - interval '9 days') returning id into fu; insert into public.crm_communication_links (communication_id, contact_id) values (fu, p2);
  insert into public.crm_communications (channel, summary, corrects) values ('call', 'Qzcorrection', e1) returning id into e2;
  insert into public.crm_communications (channel, summary, met) values ('door_knock', 'Qzmetwords', '{"who":"Qzwho","place":"Qzplacemet","how":"Knocked","sit":["Qzchip"]}') returning id into e3;
  insert into public.crm_communications (channel, summary) values ('call', 'Qzstillshown') returning id into e4;
  insert into public.crm_communication_links (communication_id, property_id) values (e4, hgone); insert into public.crm_communication_links (communication_id, contact_id) values (e4, p2);
  insert into public.first_visits (id, property_id, notes, next_note) values (v1, h1, 'Qzvisitnotes', 'Qzvisitnext'), (v2, hblank, 'Qzunfiled', '');
  insert into public.property_rooms (id, property_id, base, label, notes, first_visit_id) values (gen_random_uuid(), hblank, 'lounge', 'Lounge', 'Qzunfiledroom', v2);
  insert into public.prelistings (address, contact_email, property_id) values ('12 Qzexample Street, Qzville', 'qz@example.com', h1) returning id into pre;
  insert into public.qa_answers (question_key, property_id, value, source, source_ref, by_vendor) values ('best_of_home', h1, '"Qzvisitanswer"', 'first_visit', v1, false),  ('client_heart', h1, '"Qzheartwords"', 'first_visit', v1, false), ('story_use', h1, '["Qzformanswer"]', 'questionnaire', pre, true),
    ('goals', h1, '{"q":"What matters most?","type":"triangle","text":"Qztriangle","choice":"Price","email":"Qzpristray"}', 'appraisal_priorities', gen_random_uuid(), true);
  insert into public.crm_tasks (title, notes, contact_id, due_at) values ('Qzstep', 'Qzstepnotes', p1, now() + interval '9 days'); insert into public.crm_tasks (title, contact_id, done_at) values ('Qzdonestep', p1, now() - interval '9 days');
  insert into public.appraisal_views (property_id, title, address, prepared_for, sections, fields, private_notes) values (h1, 'Qzapptitle', '12 Qzexample Street, Qzville', 'Qzpreparedfor',
    '[{"type":"heading","text":"Qzheading","key":"Qzkeyname"},{"type":"para","text":"Qzpara with **bold** and {{Qztoken}} and [a page](https://qzlink.example.com/x)"},{"type":"list","items":["Qzlistitem"]},{"type":"table","rows":[["Qzcell","1"]]},{"type":"methodcards","items":[{"name":"Auction","how":"Qzmethodhow","key":"Qzmkey"}]},{"type":"video","src":"https://qzvideo.example.com","title":"Qzvideo"},{"type":"closer","heading":"Qzcloser","feeBlurb":"Qzcommission"},{"type":"home","label":"1","photos":[{"src":"qzpath/qzphoto.jpg"}]}]',
    '{"method":{"key":"Qzfkey","name":"Qzmethodname","text":"x"},"ranges":[{"option":"Qzoption","involves":"Qzinvolves","key":"Qzrkey"}]}', 'Qzpricing one') returning id into a1;
  insert into public.appraisal_comps (appraisal_id, address, suburb, ad_text, compare_text, private_note) values (a1, '5 Qzcomp Road', 'Qzville', 'Qzadvert', 'Qzcompare', 'Qzcompprivate');
  insert into public.appraisal_views (property_id, title, address, sections, fields) values (h1, 'Second', '12 Qzexample Street, Qzville', '[{"type":"para","text":"Qzversions two"}]', '{}') returning id into a2;
  update public.appraisal_views set sections = sections || '[{"type":"para","text":"Qzversions one"}]', created_at = now() - interval '5 days' where id = a1;
  insert into public.appraisal_versions (appraisal_id, previous_id, chain_id, made_by) values (a2, a1, a1, 'tim');
  insert into public.appraisal_views (property_id, title, address, sections, fields, private_notes) values (h1, 'Qzremovedapp', '12 Qzexample Street, Qzville', '[]', '{}', 'Qzremovedpricing') returning id into a3;
  insert into public.appraisal_comps (appraisal_id, address, private_note) values (a3, '5 Qzremovedcomp Road', 'Qzremovedcompnote');
  insert into public.record_shelf (kind, record_id, state) values ('appraisal', a3, 'removed');
  insert into public.appraisal_views (title, address, sections, fields) values ('Qznohomeapp', '1 Qznohome Road', '[]', '{}') returning id into a4;
  insert into public.property_documents (property_id, name, title, path, kind) values (h1, 'qzfilename.pdf', 'Qzfiletitle', 'qzstoredpath/a.pdf', 'LIM report'), (h1, 'qzidfile.pdf', 'Qzidtitle', 'x/b.pdf', 'Identity document'), (h1, 'qzamlfile.pdf', 'Qzamltitle', 'x/c.pdf', 'AML record'), (h1, 'Qzpassport passport scan.pdf', 'Passport', 'x/d.pdf', 'Other');
  insert into public.property_documents (contact_id, name, title, path, kind, bucket, source) values (p1, 'qzpersonfile.pdf', 'Qzpersonfile', 'people/' || p1 || '/docs/e.pdf', 'Other', 'property-files', 'uploaded');
  perform set_config('offers.fn', 'on', true);
  insert into public.property_offers (property_id, buyer_ref, amount, conditions, notes, submission, details) values (h1, 'Qzbuyerref', 777123, 'Qzoffercondition', 'Qzoffernotes', '{"purchasers":[{"first":"Pat","last":"Qzpurchaser","email":"qzoffermail@example.com"}],"entity":"Qzentity Limited","message":"Qzoffermessage"}', '{"terms":"Qzofferterms"}') returning id into ofr;
  perform set_config('offers.fn', '', true);
  insert into public.agreements (address, property_id, status, config, answers, legal) values ('12 Qzexample Street, Qzville', h1, 'draft', '{"commission":"Qzagcommission"}', '{"fee":"Qzagfee"}', '{"text":"Qzaglegal"}') returning id into ag;
  insert into public.agreement_people (agreement_id, position, legal_name, pref_name) values (ag, 1, 'Qzsigner Legal', 'Qzsignerpref');
  insert into public.aml_files (agreement_id, data) values (ag, '{"notes":"Qzamldata"}');
  insert into public.property_rooms (id, property_id, base, label, notes) values (gen_random_uuid(), hgone, 'lounge', 'Lounge', 'Qzgoneroom');
  insert into public.record_shelf (kind, record_id, state) values ('property', hgone, 'removed');
  insert into public.market_sales (suburb, sold_on, price, address, source, source_ref, ad_text) values ('Qzsaletown', current_date - 9, 500000, '3 Qzsale Road', 'other', 'QZ-1', 'Qzsaleadvert'), ('Qzsaletown', current_date - 8, 500000, '4 Qzsale Road', 'other', 'QZ-2', '');
  insert into public.lawyers (name, email, phone, source, first_seen, last_seen) values ('Lee Qzlawyer', 'qzl@example.com', '03 555 0188', 'nzls', current_date, current_date) returning id into law;
  insert into public.lawyers (name, email, source, first_seen, last_seen, gone_at) values ('Lee Qzgonelawyer', 'qzg@example.com', 'nzls', current_date, current_date, now());
  insert into public.licensees (name, licence_number, source, first_seen, last_seen) values ('Max Qzagent', '99887766', 'rea', current_date, current_date) returning id into lic;

  select sum(s.n_tup_ins + s.n_tup_upd + s.n_tup_del) into n0 from pg_stat_xact_all_tables s;
  -- ── every place: the word, whose profile, the sort of line, where it opens ──
  for r in select v.* from (select u.*, row_number() over () n_ from (values
      ('qzsample', 'p', p1, null, null), ('qzlegal', 'p', p1, null, null), ('qzpref', 'p', p1, null, null), ('qzorganisation', 'p', p1, null, null), ('qzpersonnote', 'p', p1, 'notes', 'people/' || p1), ('qzsummary', 'p', p1, 'notes', null), ('qzhowmet', 'p', p1, 'met', null),
      ('0215550147', 'p', p1, 'reach', null), ('021 555-0147', 'p', p1, 'reach', null), ('+64 21 555 0147', 'p', p1, 'reach', null), ('55501', 'p', p1, 'reach', null), ('qzemail', 'p', p1, 'reach', null), ('5550199', 'p', p1, 'reach', null), ('qztag', 'p', p1, 'tag', null), ('qzmotivation', 'p', p1, 'want', null), ('qzsuburbwanted', 'p', p1, 'want', null), ('qztimeframe', 'p', p1, 'want', null), ('qzoldname', 'p', p1, 'aka', null),
      ('qzexample', 'h', h1, null, null), ('qztitleowner', 'h', h1, 'title', null), ('qztypedowner', 'h', h2, null, null), ('qznewheat', 'h', h1, 'fact', null), ('qzroomnotes', 'h', h1, 'room', null), ('qzroomtim', 'h', h1, 'room', null), ('qzfeature', 'h', h1, 'room', null), ('qzscullery', 'h', h1, 'room', null), ('qzdisclosure', 'h', h1, 'check', 'properties/' || h1 || '/inspection/' || ins), ('qzhomeprivate', 'h', h1, 'homenote', null), ('qzhomeprospects', 'h', h1, 'homenote', null),
      ('qzsaid', 'h', h1, 'lead', 'leads/' || ld), ('qzsaid', 'p', p1, 'lead', 'people/' || p1 || '/goals/' || ld), ('qzleadnotes', 'p', p2, 'lead', null), ('qztoldby', 'h', h1, 'lead', null), ('scaffolding', 'h', h1, 'lead', null), ('qzbuyernotes', 'p', p2, 'lead', 'people/' || p2 || '/goals/' || ld2), ('qzplacewanted', 'p', p2, 'lead', null), ('qznobodylead', 'o', ld3, 'lead', 'leads/' || ld3),
      ('qzdiarywords', 'p', p1, 'diary', 'diary/' || e1), ('qzdiarywords', 'p', p2, 'diary', null), ('qzdiarywords', 'h', h1, 'diary', null), ('qzdiarysubject', 'h', h1, 'diary', null), ('qzdiaryanswer', 'h', h1, 'diary', null), ('qzapproved', 'h', h1, 'diary', null), ('qzcorrection', 'h', h1, 'diary', 'diary/' || e1), ('qzmetwords', 'o', e3, 'diary', 'diary/' || e3), ('qzwho', 'o', e3, 'diary', null), ('qzplacemet', 'o', e3, 'diary', null), ('qzchip', 'o', e3, 'diary', null), ('qzstillshown', 'p', p2, 'diary', null),
      ('qzvisitnotes', 'h', h1, 'visit', 'properties/' || h1 || '/first-visit/' || v1), ('qzvisitnext', 'h', h1, 'visit', null), ('qzunfiled', 'o', v2, 'visit', 'processes/first-visit/' || v2), ('qzunfiledroom', 'o', v2, 'room', 'processes/first-visit/' || v2 || '/rooms'), ('qzvisitanswer', 'h', h1, 'answer:first_visit', 'properties/' || h1 || '/first-visit/' || v1), ('qzformanswer', 'h', h1, 'answer:questionnaire', 'properties/' || h1 || '/appraisal/' || pre), ('qztriangle', 'h', h1, 'answer:appraisal_priorities', null),
      ('qzstep', 'p', p1, 'step', null), ('qzstepnotes', 'p', p1, 'step', null), ('qzdonestep', 'p', p1, 'step', null),
      ('qzapptitle', 'h', h1, 'appraisal', 'appraisals/' || a1), ('qzpreparedfor', 'h', h1, 'appraisal', null), ('qzheading', 'h', h1, 'appraisal', null), ('qzpara', 'h', h1, 'appraisal', null), ('qzlistitem', 'h', h1, 'appraisal', null), ('qzcell', 'h', h1, 'appraisal', null), ('qzmethodhow', 'h', h1, 'appraisal', null), ('qzcloser', 'h', h1, 'appraisal', null), ('qzmethodname', 'h', h1, 'appraisal', null), ('qzoption', 'h', h1, 'appraisal', null), ('qzinvolves', 'h', h1, 'appraisal', null), ('qznohomeapp', 'o', a4, 'appraisal', 'appraisals/' || a4),
      ('qzopenedagain', 'h', h2, 'lead', null), ('qzhisagain', 'p', p2, 'lead', null), ('qzhisown', 'p', p2, 'lead', null), ('qzleadclaude', 'h', h1, 'claude', null), ('qzleadclaude', 'p', p1, 'claude', null), ('qzoldaddress', 'h', hj, 'aka', 'properties/' || hj), ('qzplainfile', 'h', h1, 'file', null), ('qzwhanau 022 555 0123', 'p', p2, 'reach', null), ('0215550777', 'p', p2, 'diary', null),
      ('qzclaudenote', 'h', h1, 'claude', 'properties/' || h1), ('qzclaudenote', 'p', p1, 'claude', 'people/' || p1), ('qzheartwords', 'h', h1, 'answer:first_visit', null),
      ('qzcomp', 'h', h1, 'comp', 'appraisals/' || a1 || '/comps'), ('qzcompare', 'h', h1, 'comp', null), ('qzadvert', 'h', h1, 'comp', null), ('qzpricing', 'h', h1, 'pricing', null), ('qzcompprivate', 'h', h1, 'comppricing', null),
      ('qzfiletitle', 'h', h1, 'file', 'properties/' || h1 || '/documents'), ('qzfilename', 'h', h1, 'file', null), ('qzpersonfile', 'p', p1, 'file', 'people/' || p1), ('qzpurchaser', 'h', h1, 'offer', 'properties/' || h1 || '/offers/' || ofr), ('qzsigner', 'h', h1, 'agreement', 'properties/' || h1 || '/agreement/' || ag), ('qzsignerpref', 'h', h1, 'agreement', null)) u(w, k, id, line, go)) v where parts = 1 or (part < 7 and v.n_ % 6 = part - 1) loop
    j := pg_temp.qzf(r.w, r.k, r.id, r.line);
    if j is null or (r.go is not null and j->'line'->>'to' is distinct from r.go) then bad := bad + 1; out := out || 'NOT FOUND, OR OPENS THE WRONG PAGE: ' || r.w || ' ' || r.k || ' ' || coalesce(r.line, '') || ' ' || coalesce(j::text, 'none') || '; '; else good := good + 1; end if;
  end loop;
  out := out || 'every place looked in, one word each; ';

  -- ── everything left out ──
  for r in select v.w, v.why from (select u.*, row_number() over () n_ from (values ('qzkeptapart', 'what he keeps apart'), ('qznotapproved', 'an account he hasn''t approved'), ('qzamldata', 'an aml file'), ('qzidtitle', 'an identity document'), ('qzidfile', 'its name'), ('qzamltitle', 'an aml record'), ('qzamlfile', 'its name'), ('qzpassport', 'a passport filed as other'),
      ('777123', 'an offer''s amount'), ('qzoffercondition', 'its conditions'), ('qzoffernotes', 'its notes'), ('qzoffermessage', 'its message'), ('qzofferterms', 'its terms'), ('qzoffermail', 'its email'), ('qzagcommission', 'commission'), ('qzagfee', 'a fee'), ('qzaglegal', 'an agreement''s wording'), ('qzcommission', 'the fee blurb in an appraisal'),
      ('qztoken', 'a token'), ('qzlink', 'a link'), ('qzvideo', 'a clip'), ('qzphoto', 'a photo''s place'), ('qzkeyname', 'a key'), ('qzmkey', 'a method''s key'), ('qzfkey', 'a field''s key'), ('qzrkey', 'an option''s key'), ('qzstoredpath', 'a stored path'), ('qzplumbing', 'who set a time frame'), ('qzpristray', 'the rest of a priorities answer'),
      ('qztookback', 'all of a lead Claude started and he took back'), ('qzunderaml', 'an aml file by its name'), ('qzscan', 'an id by its name'), ('qzbirth', 'a birth certificate'), ('qzrunid', 'photoID'), ('qzlowid', 'photoid'), ('qzlowaml', 'amlform'), ('qzrunaml', 'AMLform'), ('qzdotid', 'I.D.'), ('qzruncert', 'BirthCert'), ('qzamountfirst', 'an amount before the word'), ('qzamountcounter', 'a counteroffer'), ('qzcdd', 'due diligence'), ('qzkindid', 'a file kept as ID'), ('qzofferfile', 'an offer''s own file'), ('qzamountname', 'an offer''s amount in a name'), ('777,000', 'that amount'),
      ('qzgone', 'a home in removed'), ('qzclaudeundone', 'a claude note taken back'), ('qzclaudewaiting', 'a claude entry still waiting for him'), ('qzgoneroom', 'its rooms'), ('qzremoved', 'a person only on it'), ('qzremovedpersonnote', 'their notes'), ('qzremovedapp', 'an appraisal in removed'), ('qzremovedpricing', 'its pricing notes'), ('qzremovedcomp', 'its comparables'), ('qzremovedcompnote', 'their private notes'), ('qzarchived', 'a person put away'), ('qzarchivednote', 'their notes'),
      ('qzjoinedlead', 'a lead joined to another'), ('qzoldpersonnote', 'an old record''s own notes'), ('qzroomgone', 'a room taken off'), ('qzhomenotegone', 'a note removed'), ('qzoldheat', 'a fact replaced'), ('qzgonelawyer', 'a lawyer off the register'), ('qzsaleadvert', 'a sale''s advert'), (h1::text, 'an id'), ('qznosuchword', 'nothing')) u(w, why)) v where parts = 1 or (part < 7 and v.n_ % 6 = part - 1) loop
    if pg_temp.qzn(r.w) and (parts > 1 or pg_temp.qzn(r.w, jsonb_build_object('home', h1)) and pg_temp.qzn(r.w, jsonb_build_object('person', p1))) then good := good + 1; else bad := bad + 1; out := out || 'FOUND WHAT STAYS OUT: ' || r.w || ' (' || r.why || ') ' || left((public.agent_search(r.w)->'found')::text, 400) || '; '; end if;
  end loop;
  out := out || 'nothing found of all that stays out; ';
  x := (public.agent_search('qzpurchaser'))::text || (public.agent_search('qzexample'))::text || (public.agent_search('qzexample', jsonb_build_object('home', h1)))::text;
  CHECK(x !~* '(777123|qzoffer(condition|notes|message|terms|mail)|qzag(fee|commission|legal)|qzkeptapart)', 'an offer found by its buyer says nothing else about it');
  CHECK((pg_temp.qzf('qzpurchaser', 'h', h1, 'offer')->'line'->>'t') = 'Offer from Pat Qzpurchaser', 'it says only who it is from');

  if parts = 1 or part = 7 then
  -- ── how words match ──
  x := pg_temp.qzf('0215550777', 'p', p2, 'diary')->'line'->>'t';
  CHECK(position('021 555 0777' in x) > 0 and length(x) < 260, 'a number deep in a long note is in the words shown');
  CHECK(pg_temp.qzf('heat pump', 'p', p1, 'diary') is not null and pg_temp.qzf('PUMPS, heat!', 'p', p1, 'notes') is not null, 'any order, capitals, commas and a plain s');
  CHECK(pg_temp.qzf('qzwhanau', 'p', p2, null)->>'top' = 'true' and pg_temp.qzf('qzwhānau', 'p', p2, null) is not null, 'with or without a macron');
  CHECK(pg_temp.qzn('zroomnotes') and pg_temp.qzf('qzroomn', 'h', h1, 'room') is not null, 'from the start of a word, not its middle');
  CHECK(pg_temp.qzf('12 qzexample st', 'h', h1, null)->>'top' = 'true' and pg_temp.qzf('qzexample street', 'h', h1, null) is not null, 'st and street are one');
  CHECK((select count(*) from public.search_rows() z where z.k = 'aka' and z.pid is not null and z.t[1] ~ 'Qzkeeper') = 1, 'an old address the one kept already says is not said again');
  CHECK(array_to_string(public.search_words('02/12/2024 9:30'), ' ') !~ '[0-9]{5}' and array_to_string(public.search_words('jo 02-12-2024 9'), ' ') !~ '[0-9]{5}' and array_to_string(public.search_words('02-12-2024'), ' ') !~ '[0-9]{5}' and array_to_string(public.search_words('jo +64 21 555 0147'), ' ') ~ '64215550147', 'a date is not a phone number');
  CHECK(public.agent_search('12 Qzexample Street')->'found'->0->>'id' = h1::text, 'number 12 comes before number 120');
  CHECK(pg_temp.qzf('jo qzroomnotes', 'h', h1, 'room') is not null and pg_temp.qzf('qzsample qzdiarywords', 'p', p1, 'diary') is not null, 'a name and a word together');
  CHECK(pg_temp.qzn('qzroomnotes qzdisclosure'), 'two words in two different lines are not one find');
  CHECK((public.agent_search('q'))->'found' = '[]'::jsonb and (public.agent_search(null))->'found' = '[]'::jsonb and (public.agent_search('  !! '))->'found' = '[]'::jsonb and (public.agent_search('%_'))->'found' = '[]'::jsonb, 'under two letters, it doesn''t look');
  CHECK(jsonb_typeof(public.agent_search('a.b*c(d[e]{2}\1|$^ ''" <b>')->'found') = 'array', 'odd marks are only marks');
  REFUSED(perform public.agent_search(repeat('a', 201)), 'too long', 'over 200 letters');
  j := public.agent_search('qz');
  CHECK((select bool_and(t.ok) from (select (e.v->>'top')::boolean <= lag((e.v->>'top')::boolean, 1, true) over (partition by e.v->>'k' order by e.n) ok from jsonb_array_elements(j->'found') with ordinality e(v, n)) t), 'names first');
  CHECK((j->'total'->>'h')::int >= 2 and jsonb_array_length((select e.v->'lines' from jsonb_array_elements(j->'found') e(v) where e.v->>'id' = h1::text)) = 12 and (select (e.v->>'n')::int from jsonb_array_elements(j->'found') e(v) where e.v->>'id' = h1::text) > 12, 'twelve lines come, and how many there are');

  -- ── one thing, once; the versions of an appraisal; the one kept ──
  j := pg_temp.qzf('qzversions', 'h', h1, 'appraisal');
  CHECK((j->>'n')::int = 1 and j->'line'->>'to' = 'appraisals/' || a2, 'an appraisal with two versions is there once, its newest');
  CHECK(pg_temp.qzf('qzpara', 'h', h1, 'appraisal')->'line'->>'to' = 'appraisals/' || a1, 'and an older one where only it has the words');
  CHECK(pg_temp.qzf('qzpara', 'h', h1, 'appraisal')->'line'->>'a' = 'Qzheading', 'it says which heading');
  CHECK(pg_temp.qzf('qzdiarywords', 'p', p1, 'diary')->'line'->'w' = '["Wiremu Qzwhānau"]'::jsonb and jsonb_array_length(pg_temp.qzf('qzdiarywords', 'h', h1, 'diary')->'line'->'w') = 2, 'a diary line says who with');
  CHECK((select count(*) from jsonb_array_elements(public.agent_search('qzoldname')->'found')) = 1 and (select count(*) from jsonb_array_elements(public.agent_search('qzroomnotes')->'found')) = 1, 'a joined person or home is only ever the one kept');
  CHECK(position('Qzremoved' in public.agent_search('qzstillshown')::text) = 0 and position('Qzgone Road' in public.agent_search('qzstillshown')::text) = 0, 'an entry about a removed home doesn''t name it');

  insert into public.crm_communications (channel, summary, occurred_at) values ('call', 'Qzrang, no answer', now() - interval '6 days') returning id into e5; insert into public.crm_communication_links (communication_id, contact_id) values (e5, p1);
  insert into public.crm_communications (channel, summary, occurred_at) values ('call', 'Qzrang, no answer', now() - interval '5 days') returning id into e5; insert into public.crm_communication_links (communication_id, contact_id) values (e5, p1);
  CHECK((pg_temp.qzf('qzrang', 'p', p1, 'diary')->>'n')::int = 2, 'the same words on two days are two lines');
  select sum(s.n_tup_ins + s.n_tup_upd + s.n_tup_del) into n0 from pg_stat_xact_all_tables s;

  end if;
  if parts = 1 or part = 8 then
  -- ── only this one ──
  j := public.agent_search('qzdiarywords', jsonb_build_object('person', pold));
  CHECK(j->'only'->>'id' = p1::text and jsonb_array_length(j->'found') = 1 and j->'found'->0->>'id' = p1::text and not (j ? 'people') and not (j ? 'also'), 'only this person, even by an old record''s id, and no lawyers or counts');
  j := public.agent_search('qzpricing', jsonb_build_object('home', h1));
  CHECK(j->'found'->0->'lines'->0->>'private' = 'true' and j->'only'->>'k' = 'h', 'a pricing note in a search of one home is marked private');
  CHECK(pg_temp.qzf('qzcompprivate', 'h', h1, 'comppricing')->'line'->>'private' = 'true' and pg_temp.qzf('qzhomeprivate', 'h', h1, 'homenote')->'line'->>'private' = 'true', 'so are a comparable''s, and a property note only he sees');
  CHECK(pg_temp.qzf('qzheartwords', 'h', h1, 'answer:first_visit')->'line'->>'private' = 'true' and pg_temp.qzf('qzvisitanswer', 'h', h1, 'answer:first_visit')->'line'->>'private' = 'false', 'the client heart is private, another answer isn''t');
  CHECK(public.agent_search('qzgone', jsonb_build_object('home', hgone))->'only' = 'null'::jsonb and public.agent_search('qzroom', jsonb_build_object('home', hgone))->'found' = '[]'::jsonb, 'nothing for a home in removed');
  REFUSED(perform public.agent_search('sample', jsonb_build_object('Home', h1)), 'from the list', 'a choice it doesn''t know');
  REFUSED(perform public.agent_search('sample', '{"home":null}'), 'from the list', 'a home with no id');
  REFUSED(perform public.agent_search('sample', '[1]'), 'from the list', 'not a choice at all');
  REFUSED(perform public.agent_search('sample', '{"home":"12"}'), 'from the list', 'a broken id is refused, never everything');
  REFUSED(perform public.agent_search('sample', jsonb_build_object('home', h1, 'person', p1)), 'from the list', 'both at once');

  -- ── lawyers and agents, letters, sales ──
  j := public.agent_search('qzlawyer');
  CHECK(j->'people'->>'n' = '1' and j->'people'->'rows'->0->>'list' = 'lawyers' and j->'people'->'rows'->0->>'id' = law::text and (j->'people'->'rows'->0->>'top')::boolean, 'a lawyer by name');
  CHECK(public.agent_search('qzagent')->'people'->'rows'->0->>'list' = 'agents' and public.agent_search('035550188')->'people'->>'n' = '1', 'an agent by name, a lawyer by phone');
  CHECK(public.agent_search('qzsale')->'also'->>'sales' = '2' and (public.agent_search('qzsale')->'also'->>'sales')::int = (public.agent_sales_library('{"q":"qzsale"}')->>'total')::int, 'sales: the same number as the sales library''s own');
  CHECK((public.agent_search('street')->'also'->>'letters')::int = (public.agent_outreach('street', '{"limit":1}')->>'total')::int, 'letters: the same number as prospecting''s own');
  CHECK(length(public.search_snip(repeat('Lorem ipsum dolor ', 60) || 'the Qzsnīp word ' || repeat('sit amet elit ', 60), public.search_words('qzsnip'))) between 100 and 240 and position('Qzsnīp' in public.search_snip(repeat('Lorem ipsum dolor ', 60) || 'the Qzsnīp word ' || repeat('sit amet elit ', 60), public.search_words('qzsnip'))) > 0, 'long words are cut round what was found');
  CHECK(position('O''Qzbrien' in public.search_snip(repeat('Lorem ipsum dolor ', 60) || 'the O''Qzbrien roof ' || repeat('sit amet elit ', 60), public.search_words('oqzbrien'))) > 0, 'an apostrophe too');

  end if;
  select sum(s.n_tup_ins + s.n_tup_upd + s.n_tup_del) into n1 from pg_stat_xact_all_tables s;
  CHECK(n1 = n0, 'nothing was written');
  t0 := clock_timestamp(); perform public.agent_search('heat pump'); out := out || 'one search: ' || round(extract(epoch from clock_timestamp() - t0) * 1000) || ' ms; ';
  raise exception 'ROLLBACK % good, % WRONG: %', good, bad, out;
end $t$;
