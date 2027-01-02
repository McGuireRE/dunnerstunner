-- Rollback test for migration 138 (one short process). tests/one-process-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks and
-- then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; j2 jsonb; pid uuid; aid uuid; ag uuid; a2 uuid; p2 uuid; tp uuid; k uuid := gen_random_uuid(); n0 int; n1 int; v public.appraisal_views; cfg jsonb; ans jsonb; d0 jsonb;
  agent text; owner1 text; b_agr text; b_people text; b_pp text; b_sig text; b_snaps text; b_views text; b_funcs text; b_trg text; b_pol text; b_tab text; b_asks text; td text := to_char(now() at time zone 'Pacific/Auckland', 'YYYY-MM-DD');
begin
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e7', 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_people from public.agreement_people q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_pp from public.property_people q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_snaps from public.appraisal_snapshots q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_views from public.appraisal_views q;
  select md5(coalesce(string_agg(public.ask_for(q)::text, '|' order by q.id), '')) into b_asks from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('ask_for', 'appraisal_asks_kept', 'agreement_after');
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';
  select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) into b_tab from information_schema.columns c where c.table_schema = 'public';

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no agreement changed', b_agr = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreements q));
  CHECK('no person on an agreement changed', b_people = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.agreement_people q));
  CHECK('no person on a home changed', b_pp = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.property_people q));
  CHECK('no signature changed', b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q));
  CHECK('no sent copy changed', b_snaps = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_snapshots q));
  CHECK('no appraisal changed', b_views = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_views q));
  CHECK('every appraisal asks what it asked', b_asks = (select md5(coalesce(string_agg(public.ask_for(q)::text, '|' order by q.id), '')) from public.appraisal_views q));
  CHECK('no other function changed', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('ask_for', 'appraisal_asks_kept', 'agreement_after', 'agent_home_start', 'agent_home_agree', 'agreement_fee_first')));
  CHECK('no trigger changed', b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname <> 'agreements_offers_then_fee'));
  CHECK('no policy changed', b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public'));
  CHECK('no table and no column added', b_tab = (select md5(string_agg(c.table_name || c.column_name || c.data_type, ',' order by c.table_name, c.ordinal_position)) from information_schema.columns c where c.table_schema = 'public'));
  CHECK('nobody signed out can call them', (select bool_and(not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('authenticated', p.oid, 'execute') and p.prosecdef and p.proconfig = array['search_path=public']) and count(*) = 2 from pg_proc p where p.proname in ('agent_home_start', 'agent_home_agree')));
  CHECK('and the two it changed are still nobody''s to call', (select bool_and(not has_function_privilege('anon', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute') and p.prosecdef) and count(*) = 2 from pg_proc p where p.proname in ('ask_for', 'appraisal_asks_kept')));

  -- ── who, and what is refused before anything is made ──
  perform set_config('request.jwt.claims', owner1, true); select count(*) into n0 from public.properties; select count(*) into n1 from public.appraisal_views;
  REFUSED('a seller starting one', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner"}]'), 'Agent only');
  REFUSED('a seller going on to an agreement', format('select public.agent_home_agree(%L)', gen_random_uuid()), 'Agent only');
  perform set_config('request.jwt.claims', agent, true);
  REFUSED('no key', 'select public.agent_home_start(null, null, ''1 Rbone Street, Rbvale'', false, ''[{"legal_name":"Robin Rbowner"}]'')', 'couldn''t be read');
  REFUSED('nobody', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[]'), 'full legal name');
  REFUSED('no people at all', format('select public.agent_home_start(%L, null, %L, false, null)', gen_random_uuid(), '1 Rbone Street, Rbvale'), 'full legal name');
  REFUSED('people that aren''t a list', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '{}'), 'full legal name');
  REFUSED('an email with no name', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"","email":"rb-x@example.com"}]'), 'full legal name for rb-x');
  REFUSED('half an email', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner","email":"robin@"}]'), 'Check the email');
  REFUSED('one person twice', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner"},{"legal_name":" robin  RBOWNER "}]'), 'twice');
  REFUSED('one email for two', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner","email":"rb-owner@example.com"},{"legal_name":"Casey Rbother","email":"RB-owner@example.com"}]'), 'share an email');
  REFUSED('no address', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), ' ', '[{"legal_name":"Robin Rbowner"}]'), 'Add the address');
  REFUSED('a home that isn''t there', format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), gen_random_uuid(), '[{"legal_name":"Robin Rbowner"}]'), 'isn''t on file');
  REFUSED('a template that isn''t there', format('select public.agent_home_start(%L, null, %L, false, %L, %L)', gen_random_uuid(), '1 Rbone Street, Rbvale', '[{"legal_name":"Robin Rbowner"}]', gen_random_uuid()), 'template isn''t available');
  CHECK('nothing was made', n0 = (select count(*) from public.properties) and n1 = (select count(*) from public.appraisal_views));

  -- ── a new home ──
  insert into public.appraisal_templates (name, suburbs, setup, is_default) values ('RB words', array['Rbvale'], '{"v":1,"note":"Rb note.","method":"deadline","plan":"custom","header":"claude","headerOpt":{"bright":1},"home":{"on":true},"reviews":{"on":true},"prep":[{"what":"Rb paint"}]}', false) returning id into tp;
  j := public.agent_home_start(k, null, '  1  Rbone Street, Rbvale ', false, '[{"legal_name":"Robin Rbowner","email":"RB-Owner@example.com"},{"legal_name":"Casey Rbother"},{"legal_name":"","email":""}]', tp);
  pid := (j->>'property_id')::uuid; aid := (j->>'appraisal_id')::uuid; select * into v from public.appraisal_views where id = aid;
  CHECK('the home, tidied', (select address = '1 Rbone Street, Rbvale' and not profile_only from public.properties where id = pid) and j->'there' = 'false'::jsonb);
  CHECK('its owners, in order', (select string_agg(position || legal_name || role || email || source || name_from, '|' order by position) from public.property_people where property_id = pid) = '1Robin Rbownerownerrb-owner@example.comagentagent|2Casey Rbotherowneragentagent');
  CHECK('no agreement', not exists (select 1 from public.agreements where property_id = pid) and (select stage = 'appraisal' or stage is null or stage not in ('agreement', 'signed') from public.properties where id = pid));
  CHECK('a short appraisal, page one only', v.status = 'draft' and v.setup @> jsonb_build_object('basic', true, 'market', true, 'extras', '[]'::jsonb, 'header', 'own', 'reviews', '{"on":false}'::jsonb, 'home', '{"on":false}'::jsonb) and v.setup->'extras' = '[]'::jsonb and v.sections = '[]'::jsonb and v.fields = '{}'::jsonb);
  CHECK('his template''s words kept for when he adds them', v.setup @> '{"note":"Rb note.","method":"deadline","plan":"custom","headerOpt":{"bright":1}}' and v.setup->'prep'->0->>'what' = 'Rb paint' and v.setup->'template'->>'id' = tp::text);
  CHECK('how he inspected is asked', not (v.setup ? 'inspected'));
  CHECK('the same key gives the same answer', public.agent_home_start(k, null, '1 Rbone Street, Rbvale', false, '[{"legal_name":"Robin Rbowner"}]', tp) = j and (select count(*) from public.appraisal_views where property_id = pid) = 1 and (select count(*) from public.property_people where property_id = pid) = 2);
  REFUSED('the address again, typed', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 rbone street, rbvale', '[{"legal_name":"Robin Rbowner"}]'), 'already on file');
  REFUSED('the address another way', format('select public.agent_home_start(%L, null, %L, false, %L)', gen_random_uuid(), '1 Rbone St, Rbvale', '[{"legal_name":"Robin Rbowner"}]'), 'It''s a different property');
  j2 := public.agent_home_start(gen_random_uuid(), null, '1 Rbone St, Rbvale', true, '[{"legal_name":"Pat Rbthird"}]'); CHECK('a different property', j2->>'property_id' <> pid::text and (select setup->'template'->>'id' from public.appraisal_views where id = (j2->>'appraisal_id')::uuid) is not distinct from (select id::text from public.appraisal_templates where is_default and archived_at is null order by created_at limit 1));

  -- ── what it asks: nothing until he adds them ──
  d0 := public.ask_defaults(); CHECK('nothing asked', public.ask_for(v)->>'mode' = 'none' and public.ask_for(v) - 'mode' = d0 - 'mode');
  v.setup := v.setup || '{"extras":["ask"]}'; CHECK('added: his usual ones', public.ask_for(v) = d0);
  v.asks := public.ask_set(d0) || '{"mode":"none"}'; CHECK('added, with his own', public.ask_for(v) = public.ask_set(v.asks)); v.asks := public.ask_set(d0);
  v.setup := v.setup || '{"extras":["up"]}'; CHECK('taken off again: nothing, his own kept underneath', public.ask_for(v)->>'mode' = 'none' and public.ask_for(v)->'qs' = public.ask_set(d0)->'qs');
  v.setup := v.setup - 'extras'; v.asks := null; CHECK('a basic one from before', public.ask_for(v)->>'mode' = 'none'); v.setup := v.setup - 'basic'; CHECK('a full one', public.ask_for(v) = d0);

  -- ── the home again: the one he was part way through, and its owners ──
  j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, '[{"legal_name":"robin rbowner"},{"legal_name":"Casey Rbother","email":"rb-other@example.com","phone":"021 000 111"},{"legal_name":"Alex Rbfourth"}]');
  CHECK('the same appraisal', j2->>'appraisal_id' = aid::text and j2->'there' = 'true'::jsonb and (select count(*) from public.appraisal_views where property_id = pid) = 1);
  CHECK('nobody twice, an empty email filled, a name kept as it is written', (select string_agg(position || legal_name || email || phone, '|' order by position) from public.property_people where property_id = pid) = '1Robin Rbownerrb-owner@example.com|2Casey Rbotherrb-other@example.com021 000 111|3Alex Rbfourth');
  j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, '[]'); CHECK('with nobody typed, its owners are there', j2->>'appraisal_id' = aid::text and (select count(*) from public.property_people where property_id = pid) = 3);
  REFUSED('a different email for one of them', format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner","email":"rb-new@example.com"},{"legal_name":"Casey Rbother"},{"legal_name":"Alex Rbfourth"}]'), 'different email for Robin Rbowner');
  REFUSED('someone else with that email', format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Morgan Rbnew","email":"rb-owner@example.com"}]'), 'Robin Rbowner is on this home''s file with that email');
  REFUSED('an owner on file left off', format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), pid, '[{"legal_name":"Robin Rbowner"},{"legal_name":"Casey Rbother"}]'), 'Alex Rbfourth is on this home''s file as an owner');
  CHECK('and nothing was changed by any of it', (select count(*) = 3 and bool_and(role = 'owner') from public.property_people where property_id = pid) and (select count(*) from public.appraisal_views where property_id = pid) = 1);
  j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, '[{"legal_name":"Robin James Rbowner","email":"rb-owner@example.com"},{"legal_name":"Casey Rbother"},{"legal_name":"Alex Lee Rbfourth"}]');
  CHECK('the same people, their full names put right', (select string_agg(legal_name, '|' order by position) from public.property_people where property_id = pid) = 'Robin James Rbowner|Casey Rbother|Alex Lee Rbfourth');
  j2 := public.agent_home_start(gen_random_uuid(), null, '2 Rbone Street, Rbvale', false, '[{"legal_name":"John Alan Rbson"},{"legal_name":"John Brian Rbson"}]');
  CHECK('two people with much the same name stay two', (select string_agg(legal_name, '|' order by position) from public.property_people where property_id = (j2->>'property_id')::uuid) = 'John Alan Rbson|John Brian Rbson');
  j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, null, null, true); a2 := (j2->>'appraisal_id')::uuid; CHECK('another, when he asks for one', a2 <> aid and j2->'there' = 'false'::jsonb);
  delete from public.appraisal_views where id = a2;
  insert into public.properties (address) values ('3 Rbone Street, Rbvale') returning id into p2;
  REFUSED('a home with no owner on file', format('select public.agent_home_start(%L, %L, null, false, %L)', gen_random_uuid(), p2, '[]'), 'full legal name');
  insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB full', '{"v":1}') returning id into a2;
  j2 := public.agent_home_start(gen_random_uuid(), p2, null, false, '[{"legal_name":"Kim Rbfull"}]'); CHECK('a full one already begun is carried on with, and left as it is', j2->>'appraisal_id' = a2::text and (select setup = '{"v":1}' from public.appraisal_views where id = a2));
  update public.properties set cycle_at = clock_timestamp() + interval '1 second' where id = p2;
  j2 := public.agent_home_start(gen_random_uuid(), p2, null, false, '[{"legal_name":"Kim Rbfull"}]'); CHECK('one from before the home changed hands isn''t', j2->>'appraisal_id' <> a2::text and j2->'there' = 'false'::jsonb);
  -- begun before, and sent since: it can't go on to an agreement, so it isn't the one he is given either
  delete from public.appraisal_views where id = (j2->>'appraisal_id')::uuid; update public.properties set cycle_at = clock_timestamp() - interval '1 second' where id = p2; update public.appraisal_views set created_at = now() - interval '2 days' where id = a2;
  insert into public.appraisal_snapshots (appraisal_id, chain_id, version, property_id, content, recipients, sent_at, sent_by, seal_sha256) values (a2, a2, 1, p2, '{"valid_until":"2999-01-01"}', '[{"name":"Kim Rbfull","email":"rb-kim@example.com"}]', clock_timestamp(), 'rbo-agent@example.com', repeat('0', 64));
  j2 := public.agent_home_start(gen_random_uuid(), p2, null, false, '[{"legal_name":"Kim Rbfull"}]'); CHECK('nor one sent since, when it was begun before', j2->>'appraisal_id' <> a2::text and j2->'there' = 'false'::jsonb);
  REFUSED('nor can it go on to an agreement', format('select public.agent_home_agree(%L)', a2), 'before the home changed hands');

  -- ── on to the agreement ──
  insert into public.signup_settings (id, usual) values (true, '{"aboveType":"whole","pct":"9.9","min":"1111"}') on conflict (id) do update set usual = excluded.usual;
  update public.properties set title_ref = 'RB12/34', ownership = '{"capacity":"joint"}', disclosures = '{"hazards":"no","work":"yes"}' where id = pid;
  j := public.agent_home_agree(aid); ag := (j->>'agreement_id')::uuid; select config, answers into cfg, ans from public.agreements where id = ag;
  CHECK('a draft on the home', (select property_id = pid and status = 'draft' and address = '1 Rbone Street, Rbvale' and sent_at is null and signed_at is null from public.agreements where id = ag) and j->>'property_id' = pid::text and j->>'appraisal_id' = aid::text);
  CHECK('how it starts', cfg @> jsonb_build_object('appr', 'pending', 'mktMode', 'later', 'aml', 'Manual', 'approach', 'invited', 'title', 'RB12/34', 'quick', jsonb_build_object('v', 2, 'appraisal', aid)));
  CHECK('his fee isn''t on it, his usual one or any other', not (cfg ?| array['pct', 'min', 'aboveType', 'fixed', 'by']));
  CHECK('what the file says is on it, and nothing that only the sellers can say', ans @> '{"capacity":"joint","hazards":"no"}' and not (ans ?| array['work', 'wt', 'meth', 'def', 'titleOk', 'guide', 'acks']));
  CHECK('the owners, in order, none signed', (select string_agg(position || legal_name || email || (signed_at is null), '|' order by position) from public.agreement_people where agreement_id = ag) = '1Robin James Rbownerrb-owner@example.comtrue|2Casey Rbotherrb-other@example.comtrue|3Alex Lee Rbfourthtrue');
  CHECK('the home''s file is as it was', (select string_agg(legal_name || email || role || name_from, '|' order by position) from public.property_people where property_id = pid) = 'Robin James Rbownerrb-owner@example.comowneragreement|Casey Rbotherrb-other@example.comowneragreement|Alex Lee Rbfourthowneragreement');
  CHECK('one line in its history', (select string_agg(kind || (detail->>'via'), ',') from public.agreement_events where agreement_id = ag) = 'createdquick listing');
  CHECK('tapped again: the same one, and nothing said twice', public.agent_home_agree(aid) = j and (select count(*) from public.agreements where property_id = pid) = 1 and (select count(*) from public.agreement_people where agreement_id = ag) = 3 and (select count(*) from public.agreement_events where agreement_id = ag) = 1);
  update public.agreements set config = config || '{"pct":"8.8","ask":"640000"}', answers = answers || '{"work":"no"}' where id = ag; update public.agreement_people set email = 'rb-casey@example.com' where agreement_id = ag and position = 2;
  perform public.agent_home_agree(aid); CHECK('what he typed is still there', (select config @> '{"pct":"8.8","ask":"640000"}' and answers @> '{"work":"no"}' from public.agreements where id = ag) and (select email from public.agreement_people where agreement_id = ag and position = 2) = 'rb-casey@example.com' and (select count(*) from public.agreement_people where agreement_id = ag) = 3);
  perform set_config('request.jwt.claims', agent, true); j2 := public.agent_home_start(gen_random_uuid(), pid, null, false, null, null, true); a2 := (j2->>'appraisal_id')::uuid; j2 := public.agent_home_agree(a2);
  CHECK('from another appraisal of the home: the same draft, now going by that one', j2->>'agreement_id' = ag::text and (select config->'quick' = jsonb_build_object('v', 2, 'appraisal', a2) and config->>'pct' = '8.8' from public.agreements where id = ag));
  update public.agreements set config = jsonb_set(config, '{quick}', '{"v":2,"appraisal":"x","mk":true,"later":true}') where id = ag; perform public.agent_home_agree(a2); CHECK('"agree marketing later" is remembered, and "give it later" was about the one before', (select config->'quick' = jsonb_build_object('v', 2, 'appraisal', a2, 'mk', true) from public.agreements where id = ag));
  update public.agreements set config = config - 'quick' where id = ag; perform public.agent_home_agree(aid); CHECK('a draft begun another way has its own answer about the marketing', (select config->'quick' = jsonb_build_object('v', 2, 'appraisal', aid, 'mk', true) from public.agreements where id = ag));
  update public.agreements set config = jsonb_set(config, '{quick}', jsonb_build_object('v', 2, 'appraisal', a2)) where id = ag;
  update public.agreements set config = jsonb_set(config, '{quick,v}', '1') where id = ag; perform public.agent_home_agree(aid); CHECK('one the quick listing began keeps how it began', (select config->'quick' = jsonb_build_object('v', 1, 'appraisal', aid) from public.agreements where id = ag));
  update public.agreements set status = 'sent' where id = ag; REFUSED('one already with them', format('select public.agent_home_agree(%L)', aid), 'already with them to sign');
  insert into public.appraisal_views (title, setup) values ('RB no home', '{"v":1}') returning id into a2; REFUSED('an appraisal with no home', format('select public.agent_home_agree(%L)', a2), 'Choose the home'); REFUSED('one that isn''t there', format('select public.agent_home_agree(%L)', gen_random_uuid()), 'isn''t on file');
  insert into public.properties (address) values ('4 Rbone Street, Rbvale') returning id into p2; insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB full', '{"v":1}') returning id into a2; REFUSED('a home with no owner', format('select public.agent_home_agree(%L)', a2), 'full legal name');

  -- ── the package coming across by itself never puts old details back on the home's file ──
  insert into public.properties (address, title_ref, owners_on_title) values ('7 Rbone Street, Rbvale', 'RB1/1', 'Bo Rbold') returning id into p2; insert into public.property_people (property_id, position, legal_name) values (p2, 1, 'Bo Rbpack'); insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB pack', '{"v":1}') returning id into a2;
  ag := (public.agent_home_agree(a2)->>'agreement_id')::uuid; update public.properties set title_ref = 'RB2/2', owners_on_title = 'Bo Rbpack' where id = p2;
  -- as the page saves it: its price, its schedule and how it is signed go on in the same save
  j2 := public.agent_agreement_keep(ag, (select updated_at from public.agreements where id = ag), (select config || jsonb_build_object('campaign', '{"pkg":"digital"}'::jsonb, 'mktMode', 'build', 'pkg', 'Campaign|10000', 'schedule', null, 'custom', '', 'sign', 'On screen', 'quick', config->'quick' || '{"mk":"camp"}') from public.agreements where id = ag), (select answers from public.agreements where id = ag));
  CHECK('the package is on it, and the file keeps what was put right', j2->'ok' = 'true'::jsonb and (select config->'campaign'->>'pkg' = 'digital' and config->>'title' = 'RB1/1' and config->>'owners' = 'Bo Rbold' from public.agreements where id = ag) and (select title_ref = 'RB2/2' and owners_on_title = 'Bo Rbpack' and stage = 'agreement' from public.properties where id = p2));
  update public.agreements set config = config || '{"title":"RB3/3"}' where id = ag; CHECK('what he then types on it still goes to the file', (select title_ref = 'RB3/3' from public.properties where id = p2));
  update public.properties set title_ref = 'RB4/4' where id = p2; update public.agreements set config = jsonb_set(config, '{quick}', (config->'quick') - 'mk') || '{"mktMode":"later"}' where id = ag; update public.properties set title_ref = 'RB5/5' where id = p2;
  update public.agreements set config = config || jsonb_build_object('title', 'RB6/6', 'mktMode', 'build', 'quick', config->'quick' || '{"mk":"camp"}') where id = ag; CHECK('and so does anything that comes with the package', (select title_ref = 'RB6/6' from public.properties where id = p2));

  -- ── never out without its fee, and only one begun this way is asked ──
  CHECK('the fee check is nobody''s to call', not has_function_privilege('anon', 'public.agreement_fee_first()', 'execute') and not has_function_privilege('authenticated', 'public.agreement_fee_first()', 'execute'));
  insert into public.properties (address) values ('5 Rbone Street, Rbvale') returning id into p2; insert into public.property_people (property_id, position, legal_name, email) values (p2, 1, 'Ash Rbfee', 'rb-ash@example.com'); insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB quote', '{"v":1}') returning id into a2;
  ag := (public.agent_home_agree(a2)->>'agreement_id')::uuid;
  REFUSED('to a lawyer with no fee', format('select public.agent_send_to_lawyer(%L, %L, %L, %L)', ag, 'Rb Lawyer', '', 'rb-lawyer@example.com'), 'Proceed to quote');
  REFUSED('to their phones with no fee', format('update public.agreements set status = ''sent'' where id = %L', ag), 'Proceed to quote'); REFUSED('signed with no fee', format('update public.agreements set status = ''signed'' where id = %L', ag), 'Proceed to quote');
  update public.agreements set config = config || '{"aboveType":"whole","min":"1111"}' where id = ag; REFUSED('with only part of one', format('update public.agreements set status = ''sent'' where id = %L', ag), 'Proceed to quote');
  CHECK('still a draft, and with no lawyer', (select status = 'draft' from public.agreements where id = ag) and not exists (select 1 from public.lawyer_links where agreement_id = ag));
  update public.agreements set config = config || '{"pct":"8.8"}' where id = ag; update public.agreements set status = 'parked' where id = ag; CHECK('with its fee it goes', (select status = 'parked' from public.agreements where id = ag));
  update public.agreements set config = config - 'pct' where id = ag; update public.agreements set status = 'sent' where id = ag; CHECK('one already out is not asked again', (select status = 'sent' from public.agreements where id = ag));
  insert into public.agreements (property_id, address, status, config) values (p2, '5 Rbone Street, Rbvale', 'draft', '{"quick":{"v":1}}') returning id into ag; update public.agreements set status = 'sent' where id = ag;
  insert into public.agreements (property_id, address, status, config) values (p2, '5 Rbone Street, Rbvale', 'draft', '{}') returning id into ag; update public.agreements set status = 'sent' where id = ag; CHECK('nor one begun another way', (select status = 'sent' from public.agreements where id = ag));

  -- ── owners who share an email or a name, or have no name yet: said, never left off ──
  insert into public.properties (address) values ('6 Rbone Street, Rbvale') returning id into p2; insert into public.appraisal_views (property_id, title, setup) values (p2, 'RB pair', '{"v":1}') returning id into a2;
  insert into public.property_people (property_id, position, legal_name, email) values (p2, 1, 'Jo Rbpair', 'rb-pair@example.com'), (p2, 2, 'Lee Rbpair', 'rb-pair@example.com');
  REFUSED('two owners, one email', format('select public.agent_home_agree(%L)', a2), 'Jo Rbpair and Lee Rbpair share an email'); CHECK('and no agreement', not exists (select 1 from public.agreements where property_id = p2));
  update public.property_people set email = '' where property_id = p2 and position = 2; ag := (public.agent_home_agree(a2)->>'agreement_id')::uuid; CHECK('put right, both are on it', (select string_agg(legal_name || email, '|' order by position) from public.agreement_people where agreement_id = ag) = 'Jo Rbpairrb-pair@example.com|Lee Rbpair');
  insert into public.property_people (property_id, position, legal_name, email) values (p2, 3, 'Kit Rbpair', 'RB-pair@example.com'); REFUSED('one added later with the same email', format('select public.agent_home_agree(%L)', a2), 'share an email');
  update public.property_people set legal_name = '', email = 'rb-kit@example.com' where property_id = p2 and position = 3; REFUSED('an owner with an email and no name', format('select public.agent_home_agree(%L)', a2), 'full legal name for rb-kit@example.com');
  update public.property_people set email = '', pref_name = 'Kit' where property_id = p2 and position = 3; REFUSED('or with only what they go by', format('select public.agent_home_agree(%L)', a2), 'full legal name for Kit');
  update public.property_people set role = 'former' where property_id = p2 and position = 3; CHECK('not when they aren''t an owner', public.agent_home_agree(a2)->>'agreement_id' = ag::text and (select count(*) from public.agreement_people where agreement_id = ag) = 2);
  update public.agreement_people set legal_name = 'Jo Alex Rbpair' where agreement_id = ag and position = 1; CHECK('the same person, their name written in full on the agreement', public.agent_home_agree(a2)->>'agreement_id' = ag::text and (select count(*) from public.agreement_people where agreement_id = ag) = 2);
  -- already on the draft by email alone: never left without a name, because only people with one are asked to sign
  insert into public.agreement_people (agreement_id, position, legal_name, email) values (ag, 3, '', 'rb-noname@example.com'); insert into public.property_people (property_id, position, legal_name, email) select p2, 8, '', 'rb-noname@example.com' where not exists (select 1 from public.property_people where property_id = p2 and email = 'rb-noname@example.com');
  update public.property_people set role = 'owner' where property_id = p2 and email = 'rb-noname@example.com'; REFUSED('no name in either place', format('select public.agent_home_agree(%L)', a2), 'full legal name for rb-noname@example.com');
  update public.agreement_people set pref_name = 'Old', phone = '021 000 001' where agreement_id = ag and position = 3;
  update public.property_people set legal_name = 'Noa Rbpair', pref_name = 'Noa', phone = '021 000 002' where property_id = p2 and email = 'rb-noname@example.com'; perform public.agent_home_agree(a2);
  CHECK('named since on the home''s file: the name goes on the agreement', (select string_agg(legal_name, '|' order by position) from public.agreement_people where agreement_id = ag) = 'Jo Alex Rbpair|Lee Rbpair|Noa Rbpair' and (select count(*) from public.property_people where property_id = p2 and email = 'rb-noname@example.com') = 1);
  CHECK('and what the file calls them, and their phone, are as they were', (select pref_name || phone from public.property_people where property_id = p2 and email = 'rb-noname@example.com') = 'Noa021 000 002' and (select pref_name || phone from public.agreement_people where agreement_id = ag and position = 3) = 'Noa021 000 002');
  insert into public.property_people (property_id, position, legal_name, pref_name, email) values (p2, 9, '', 'Sol', 'rb-pair@example.com'); REFUSED('no name, and the email of one who is on it', format('select public.agent_home_agree(%L)', a2), 'full legal name for rb-pair@example.com');


  -- ── sent with its questions taken off: it goes saying nothing is asked ──
  insert into public.appraisal_views (property_id, title, setup, asks, sections) values (p2, 'RB sent', '{"v":1,"basic":true,"extras":["up"],"noSales":"None near."}', public.ask_set(public.ask_defaults()), '[{"type":"para","text":"Inspected in person."},{"type":"para","text":"None near."}]') returning id into a2;
  update public.appraisal_views set setup = setup || '{"inspected":"person"}' where id = a2; perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a2; perform set_config('app.appraisal_send', '', true);
  CHECK('nothing is asked on the sent one', (select asks->>'mode' = 'none' from public.appraisal_views where id = a2));
  insert into public.appraisal_views (property_id, title, setup, asks, sections) values (p2, 'RB sent', '{"v":1,"basic":true,"extras":["ask"],"noSales":"None near."}', public.ask_set(public.ask_defaults()), '[{"type":"para","text":"Inspected in person."},{"type":"para","text":"None near."}]') returning id into a2;
  update public.appraisal_views set setup = setup || '{"inspected":"person"}' where id = a2; perform set_config('app.appraisal_send', 'on', true); update public.appraisal_views set status = 'sent' where id = a2; perform set_config('app.appraisal_send', '', true);
  CHECK('and his are, on one that has them', (select asks->>'mode' is not distinct from public.ask_defaults()->>'mode' from public.appraisal_views where id = a2));

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
