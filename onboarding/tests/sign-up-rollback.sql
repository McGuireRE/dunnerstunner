-- Rollback test for migration 119 (the sign-up page). tests/sign-up-rollback.js puts the whole migration inside the block, so one statement applies it,
-- runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; pid2 uuid; aid uuid; aid2 uuid; k text;  sid uuid; sid2 uuid; ag uuid; ag2 uuid; p1 uuid; p2 uuid; px uuid; oid1 uuid; snap jsonb; ts bigint; u uuid[];
  ag3 uuid; p3 uuid; p4 uuid; two jsonb; fa jsonb; fb jsonb; at0 timestamptz; agent text; owner1 text; owner2 text; seen text; stale text; stranger text; b_agr text; b_sig text; b_ev text; b_snaps text; b_funcs text; b_trg text; b_pol text; b_views text; b_pri text;
  fee jsonb := '{"flat":"10,000","thr":"400000","aboveType":"pct","pct":"2","thr2":"600000","pct2":"1.5","min":"9000"}'; shown jsonb := '{"button":"I agree and sign","front_page":{"rb":"words"},"signing_method":"forged","config":{"flat":"1"},"tap":{"x":1},"rea_guides":[{"guide":"agency","version":"RB1","file":"a.pdf"},{"guide":"sale_purchase","version":"RB1","file":"b.pdf"}]}';
begin
  ts := extract(epoch from now())::bigint;
  select array_agg(id) into u from (select id from auth.users order by id limit 2) q;
  if coalesce(cardinality(u), 0) < 2 then u := array['00000000-0000-4000-8000-0000000000e4', '00000000-0000-4000-8000-0000000000e5']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1', 'amr', jsonb_build_array(jsonb_build_object('method', 'otp', 'timestamp', ts + 1)))::text;
  owner2 := jsonb_build_object('sub', u[2], 'email', 'rb-other@example.com', 'role', 'authenticated', 'aal', 'aal1', 'amr', jsonb_build_array(jsonb_build_object('method', 'otp', 'timestamp', ts + 1)))::text;
  stale := replace(owner1, (ts + 1)::text, (ts - 60)::text); stranger := replace(owner1, 'rb-owner', 'rb-stranger');
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid; insert into public.properties (address) values ('10 Rbhome Street, Rbvale') returning id into pid2;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbhome Street, Rbvale', 'Robin', 'draft', td, jsonb_build_object('v', 1, 'priorities', public.ap_pri_set(null), 'fee', fee || '{"flat":"77,777"}'),
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim'); sid := (j->>'snapshot_id')::uuid;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-1', pid, '9 Rbhome Street, Rbvale', '{"agent_notes":"RB private"}', 'draft') returning id into ag;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-2', pid2, '10 Rbhome Street, Rbvale', fee, 'draft') returning id into ag2;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p1;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag, 'Casey Rbother', 'rb-other@example.com', 2) returning id into p2;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag2, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into px;
  perform set_config('request.jwt.claims', '', true);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_agr from public.agreements q; select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_sig from public.signatures q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_ev from public.appraisal_events q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_snaps from public.appraisal_snapshots q;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_views from public.appraisal_views q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('appraisal_snapshot_build', 'ap_pri_set');
  select md5(pg_get_functiondef(oid)) || coalesce(proacl::text, '') into b_pri from pg_proc where oid = 'public.ap_pri_set(jsonb)'::regprocedure;
  select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) into b_trg from pg_trigger where not tgisinternal; select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) into b_pol from pg_policies q where schemaname = 'public';

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no agreement changed', b_agr = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.agreements q));
  CHECK('no signature changed', b_sig = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.signatures q));
  CHECK('no event changed', b_ev = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q));
  CHECK('no sent copy changed', b_snaps = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q));
  CHECK('no appraisal changed', b_views = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_views q));
  CHECK('no function that was there changed', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('fee_num', 'fee_missing', 'fee_pick', 'fee_put', 'signup_chosen', 'signup_choices', 'signup_settle', 'fee_offered', 'signup_unsettled', 'fee_begun', 'signup_offers_hold', 'signup_people_moved', 'agent_fee_set', 'agent_fee_together', 'vendor_fee_choose', 'agent_signup_settings_save', 'agent_agreement_summary', 'vendor_fee_ask', 'agent_fee_offer', 'agent_signup_open', 'agent_signup_close', 'signup_code_claim', 'signin_code_at', 'signup_live', 'signup_seen', 'signup_agreed', 'guard_tapped_signature', 'vendor_signup_state', 'vendor_signup_read', 'vendor_signup_tick', 'vendor_signup_agree', 'appraisal_snapshot_build', 'ap_pri_set', 'ap_blurb_17')));
  -- ap_pri_set changes in two phrases only: put them back, and it is the one that was there
  CHECK('the standard question set changed in its two phrases and nothing else', b_pri = md5(replace(replace(pg_get_functiondef('public.ap_pri_set(jsonb)'::regprocedure), 'Have you spoken to all the agents you plan to?', 'Have you met with everyone you planned to?'), 'Still one or two to go', 'Still one or two to see')) || coalesce((select proacl::text from pg_proc where oid = 'public.ap_pri_set(jsonb)'::regprocedure), ''));
  CHECK('no trigger changed', b_trg = (select md5(string_agg(md5(pg_get_triggerdef(oid)), ',' order by oid)) from pg_trigger where not tgisinternal and tgname not in ('signatures_tapped', 'agreements_offers', 'agreement_people_offers')));
  CHECK('no policy changed', b_pol = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.tablename, q.policyname)) from pg_policies q where schemaname = 'public' and tablename not in ('signup_settings', 'agreement_summaries', 'signup_opens', 'signup_offers')));
  CHECK('nobody signed out can call any of it', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like '%signup%' or p.proname like 'fee\_%' or p.proname in ('vendor_fee_ask', 'vendor_fee_choose', 'agent_fee_offer', 'agent_fee_set', 'agent_fee_together', 'signin_code_at', 'agent_agreement_summary')) and has_function_privilege('anon', p.oid, 'execute')));
  CHECK('the inner ones are for the database only', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('signup_live', 'signup_chosen', 'signup_choices', 'signup_settle', 'fee_offered', 'signup_unsettled', 'fee_begun', 'signup_offers_hold', 'signup_people_moved', 'fee_put', 'signup_agreed', 'guard_tapped_signature', 'signup_seen', 'signin_code_at', 'fee_num', 'fee_missing', 'fee_pick') and has_function_privilege('authenticated', p.oid, 'execute')));
  CHECK('nobody writes the new tables by hand', not exists (select 1 from unnest(array['signup_settings', 'agreement_summaries', 'signup_opens', 'signup_offers']) t, unnest(array['insert', 'update', 'delete', 'truncate']) v, unnest(array['anon', 'authenticated']) r where has_table_privilege(r, 'public.' || t, v)) and not exists (select 1 from unnest(array['signup_settings', 'agreement_summaries', 'signup_opens', 'signup_offers']) t where has_table_privilege('anon', 'public.' || t, 'select')));
  CHECK('row security is on for each', (select bool_and(relrowsecurity) and count(*) = 4 from pg_class where oid in ('public.signup_offers'::regclass, 'public.signup_settings'::regclass, 'public.agreement_summaries'::regclass, 'public.signup_opens'::regclass)));

  -- ── the fee's rules, the same as fee-core.js ──
  CHECK('a whole fee', public.fee_missing(fee) is null and public.fee_missing('{"flat":"9000","aboveType":"none"}') is null);
  CHECK('what is missing, in words', public.fee_missing('{}') = 'the fee' and public.fee_missing(null) = 'the fee' and public.fee_missing('{"flat":"1"}') = 'the price it covers' and public.fee_missing('{"flat":"1","thr":"2"}') = 'the rate above that price'
    and public.fee_missing('{"flat":"1","thr":"2","aboveType":"amount"}') = 'the amount above that price' and public.fee_missing(fee - 'pct2') = 'the second rate' and public.fee_missing(fee - 'thr2') = 'the price the second rate starts at' and public.fee_missing(fee || '{"thr2":"300000"}') = 'a second price above the first');
  CHECK('odd figures are read, never an error', public.fee_num('"$1,250.50"') = 1250.50 and public.fee_num('"1.2.3"') = 1.2 and public.fee_num('"."') = 0 and public.fee_num('"abc"') = 0 and public.fee_num('7') = 7 and public.fee_num(null) = 0);

  -- the shapes with no set amount in them: a percentage of the whole price, and the kicker's two rows
  CHECK('a percentage of the whole price', public.fee_missing('{"aboveType":"whole","pct":"3"}') is null and public.fee_missing('{"aboveType":"whole","flat":"900"}') = 'the percentage');
  CHECK('the kicker needs all three', public.fee_missing('{"aboveType":"split","pct":"1","thr":"400,000","pct2":"9"}') is null and public.fee_missing('{"aboveType":"split","thr":"1","pct2":"9"}') = 'the first percentage'
    and public.fee_missing('{"aboveType":"split","pct":"1","pct2":"9"}') = 'the price it goes up to' and public.fee_missing('{"aboveType":"split","pct":"1","thr":"4"}') = 'the second percentage');
  CHECK('the question about other agents, reworded: only what a set with no list of its own starts with', (select q->>'text' = 'Have you spoken to all the agents you plan to?' and q->'choices' = '["Yes","Still one or two to go"]' from jsonb_array_elements(public.ap_pri_set(null)->'qs') q where q->>'key' = 'pri_met_all')
    and jsonb_array_length(public.ap_pri_set(null)->'qs') = 9 and public.ap_pri_set('{"qs":[{"key":"pri_met_all","text":"RB as sent","type":"choice","choices":["Yes","RB no"]}]}')->'qs'->0->>'text' = 'RB as sent');

  -- ── Tim's own figures and summaries ──
  perform set_config('request.jwt.claims', owner1, true);
  REFUSED('a seller saves his figures', $q$select public.agent_signup_settings_save('{}', '{}')$q$, 'Agent only');
  REFUSED('a seller writes a summary', $q$select public.agent_agreement_summary('v', 0, 'x', '', true)$q$, 'Agent only');
  REFUSED('a seller opens the page', format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, p1, 'distance', fee), 'Agent only');
  REFUSED('a seller offers a fee chat', format('select public.agent_fee_offer(%L, %L)', sid, 'rb-owner@example.com'), 'Agent only');
  execute 'set local role authenticated';
  CHECK('a seller reads no figure, summary or unlock', (select count(*) from public.signup_settings) = 0 and (select count(*) from public.agreement_summaries) = 0 and (select count(*) from public.signup_opens) = 0 and (select count(*) from public.signup_offers) = 0);
  execute 'reset role';
  perform set_config('request.jwt.claims', agent, true);
  perform public.agent_signup_settings_save(fee || '{"thr2":" "}', '{"low":"1","high":"9","from":"80"}');
  CHECK('his figures are kept, blanks left out', (select usual = public.fee_pick(fee - 'thr2') and kicker = '{"low":"1","high":"9","from":"80"}' from public.signup_settings));
  REFUSED('a field that isn''t a figure of the fee', $q$select public.agent_signup_settings_save('{"flat":"1","note":"x"}', '{}')$q$, 'couldn''t be read');
  perform public.agent_agreement_summary((select agreement_version from public.agreements where id = ag), 0, 'RB ticked', 'RB more', true); perform public.agent_agreement_summary((select agreement_version from public.agreements where id = ag), 1, 'RB not ticked', '', false);

  -- ── asking for a fee discussion ──
  perform set_config('request.jwt.claims', owner1, true);
  REFUSED('a question left out', format('select public.vendor_fee_ask(%L, %L)', sid, '{"when":"Not sure yet","everyone":true,"choice":true}'), 'answer each question');
  j := public.vendor_fee_ask(sid, '{"when":"Within 3 months","everyone":true,"choice":true,"ready":false,"here":[0,7,"rb-other@example.com"]}');
  CHECK('two yeses are not three', j->'yes' = 'false' and (select detail->'here' = '["rb-owner@example.com"]' from public.appraisal_events where id = (j->>'event_id')::bigint));
  CHECK('when they''d like to be on the market is kept', (select detail->>'when' = 'Within 3 months' from public.appraisal_events where id = (j->>'event_id')::bigint));
  REFUSED('a time that isn''t one of the four', format('select public.vendor_fee_ask(%L, %L)', sid, '{"when":"RB","everyone":true,"choice":true,"ready":true}'), 'answer each question');
  CHECK('the same again is the same request', public.vendor_fee_ask(sid, '{"when":"Within 3 months","everyone":true,"choice":true,"ready":false,"here":[0]}') = j);
  j := public.vendor_fee_ask(sid, '{"when":"Within 3 months","everyone":true,"choice":true,"ready":true,"yes":false}'); CHECK('three yeses', j->'yes' = 'true' and public.appraisal_event_mine((j->>'event_id')::bigint));
  CHECK('three yeses open nothing, and it names who it was sent to, no emails', public.vendor_signup_state(sid) - 'names' = '{"open":false,"id":null,"code":false,"ends_at":null,"agreed":null}' and jsonb_array_length(public.vendor_signup_state(sid)->'names') = 2 and public.vendor_signup_state(sid)::text !~ '@');
  perform set_config('request.jwt.claims', stranger, true);
  REFUSED('someone it wasn''t sent to asks', format('select public.vendor_fee_ask(%L, %L)', sid, '{"when":"Within 3 months","everyone":true,"choice":true,"ready":true}'), 'Not found');

  -- ── the lock ──
  perform set_config('request.jwt.claims', agent, true);
  CHECK('Tim offers one himself', public.agent_fee_offer(sid, 'RB-owner@example.com') is not null);
  REFUSED('opened with no fee', format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, p1, 'distance', '{}'), 'Fill in the fee first');
  update public.agreements set config = config || fee where id = ag;
  REFUSED('opened on another fee than his screen shows', format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, p1, 'distance', fee || '{"pct":"3"}'), 'has changed');
  REFUSED('another home''s agreement', format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag2, px, 'distance', fee), 'isn''t for this home');
  REFUSED('someone who isn''t on it', format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, px, 'distance', fee), 'name and email');
  j := public.agent_signup_open(sid, ag, p1, 'distance', fee); oid1 := (j->>'id')::uuid;
  CHECK('an hour at most', (j->>'ends_at')::timestamptz = (j->>'opened_at')::timestamptz + interval '1 hour');
  perform set_config('request.jwt.claims', stale, true);
  CHECK('an old sign-in is asked for its code', public.vendor_signup_state(sid)->'open' = 'true' and public.vendor_signup_state(sid)->'code' = 'true');
  REFUSED('an old sign-in reads the page', format('select public.vendor_signup_read(%L)', sid), 'locked');
  REFUSED('an old sign-in ticks', format('select public.vendor_signup_tick(%L, %L, %L)', sid, 'legal', '"have"'), 'locked');
  REFUSED('an old sign-in agrees', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'locked');
  perform set_config('request.jwt.claims', (owner1::jsonb - 'amr')::text, true); REFUSED('no sign-in time at all', format('select public.vendor_signup_read(%L)', sid), 'locked');
  perform set_config('request.jwt.claims', replace(owner1, '"otp"', '"password"'), true); REFUSED('a password isn''t the emailed code', format('select public.vendor_signup_read(%L)', sid), 'locked');
  perform set_config('request.jwt.claims', owner2, true); CHECK('open for one owner is not open for another', public.vendor_signup_state(sid)->'open' = 'false'); REFUSED('the other owner reads it', format('select public.vendor_signup_read(%L)', sid), 'locked');
  perform set_config('request.jwt.claims', stranger, true); CHECK('someone holding the link hears only that it is locked', public.vendor_signup_state(sid) = '{"open":false,"id":null,"code":false,"ends_at":null,"names":null,"agreed":null}'); REFUSED('someone holding the link reads it', format('select public.vendor_signup_read(%L)', sid), 'locked');
  REFUSED('someone holding the link asks for a code', format('select public.signup_code_claim(%L)', oid1), 'Not found');
  perform set_config('request.jwt.claims', owner2, true); REFUSED('the other owner asks for this one''s code', format('select public.signup_code_claim(%L)', oid1), 'Not found');
  perform set_config('request.jwt.claims', stale, true); CHECK('a code goes to that owner''s own email', public.signup_code_claim(oid1) = '{"email":"rb-owner@example.com","name":"Robin","address":"9 Rbhome Street, Rbvale"}');
  REFUSED('two codes at once', format('select public.signup_code_claim(%L)', oid1), 'wait a few seconds');
  update public.signup_opens set codes = 6, code_at = null where id = oid1; REFUSED('codes without end', format('select public.signup_code_claim(%L)', oid1), 'a lot of codes'); update public.signup_opens set codes = 0 where id = oid1;
  perform set_config('request.jwt.claims', agent, true); CHECK('Tim asks for it when they are beside him', public.signup_code_claim(oid1)->>'email' = 'rb-owner@example.com');
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_signup_read(sid);
  CHECK('the page: the fee, the agreement, only the ticked summary, and never his private notes', j->'fee' = public.fee_pick(fee) and j->'agreement'->>'id' = ag::text and jsonb_array_length(j->'summaries') = 1 and j->'summaries'->0->>'gist' = 'RB ticked' and position('RB private' in j::text) = 0 and jsonb_array_length(j->'people') = 2);
  CHECK('nobody else''s email is on it', position('rb-other@example.com' in j::text) = 0);
  CHECK('a draft is still not theirs to open anywhere else', not exists (select 1 from public.claim_my_agreements()));
  perform set_config('request.jwt.claims', agent, true); perform public.agent_signup_close(oid1);
  perform set_config('request.jwt.claims', owner1, true); REFUSED('no code once it is locked', format('select public.signup_code_claim(%L)', oid1), 'locked'); REFUSED('locked by Tim', format('select public.vendor_signup_read(%L)', sid), 'locked');
  perform set_config('request.jwt.claims', agent, true); j := public.agent_signup_open(sid, ag, p1, 'distance', fee); oid1 := (j->>'id')::uuid; update public.signup_opens set opened_at = opened_at - interval '61 minutes', ends_at = ends_at - interval '61 minutes' where id = oid1;
  perform set_config('request.jwt.claims', owner1, true); REFUSED('after the hour', format('select public.vendor_signup_read(%L)', sid), 'locked');
  perform set_config('request.jwt.claims', agent, true); j := public.agent_signup_open(sid, ag, p1, 'distance', fee); CHECK('one open page for each person', (select count(*) = 1 from public.signup_opens where email = 'rb-owner@example.com' and ended_at is null));
  update public.agreements set config = config || '{"pct":"2.5"}' where id = ag; perform set_config('request.jwt.claims', owner1, true); REFUSED('a fee he changed since is never shown until he opens it again', format('select public.vendor_signup_read(%L)', sid), 'locked');
  update public.agreements set config = config || fee where id = ag;

  -- ── agreeing ──
  perform set_config('request.jwt.claims', owner1, true); seen := public.vendor_signup_read(sid)->>'seen';
  REFUSED('agreed without the mark of what was shown', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'agreement has changed');
  shown := shown || jsonb_build_object('seen', seen, 'legal_choice', 'waive');
  REFUSED('agreed before the legal advice question', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'legal advice');
  perform public.vendor_signup_tick(sid, 'legal', '"waive"');
  REFUSED('agreed before the parts', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'each part');
  perform public.vendor_signup_tick(sid, 'guide', '["0","1","2","3","4","5","6","7"]'); perform public.vendor_signup_tick(sid, 'acks', '["0","1","2","3","4","5","6","7","8","9"]');
  REFUSED('agreed with a tick missing', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'tick each item');
  REFUSED('a tick that isn''t one', format('select public.vendor_signup_tick(%L, %L, %L)', sid, 'acks', '["99"]'), 'couldn''t be read');
  REFUSED('anything else on the agreement', format('select public.vendor_signup_tick(%L, %L, %L)', sid, 'config', '{"flat":"1"}'), 'couldn''t be read');
  perform public.vendor_signup_tick(sid, 'acks', '["0","1","2","3","4","5","6","7","8","9","10"]');
  REFUSED('agreed to another fee', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee || '{"flat":"1"}', shown, 'RB'), 'fee has changed');
  CHECK('nothing was signed or sent on the way', (select status = 'draft' from public.agreements where id = ag) and not exists (select 1 from public.signatures where agreement_id = ag));
  REFUSED('another owner''s legal advice answer', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown || '{"legal_choice":"have"}', 'RB'), 'legal advice answer has changed');
  REFUSED('one guide never loaded', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown || '{"rea_guides":[{"guide":"agency","version":"RB1","file":"a.pdf"}]}', 'RB'), 'guides didn');
  REFUSED('a guide with no edition', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown || '{"rea_guides":[{"guide":"agency","version":"RB1","file":"a.pdf"},{"guide":"sale_purchase","version":" ","file":"b.pdf"}]}', 'RB'), 'guides didn');
  update public.agreements set config = config || '{"ask":"1"}' where id = ag; REFUSED('a term changed since it was opened', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'agreement has changed'); update public.agreements set config = config - 'ask' where id = ag;
  update public.agreement_summaries set gist = 'RB other' where gist = 'RB ticked'; REFUSED('a summary changed since it was opened', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'agreement has changed'); update public.agreement_summaries set gist = 'RB ticked' where gist = 'RB other';
  update public.agreements set config = config || '{"agent_notes":"RB newer"}' where id = ag; CHECK('his private note isn''t a change to them', public.vendor_signup_read(sid)->>'seen' = seen);
  j := public.vendor_signup_agree(sid, fee, shown, 'RB device');
  perform set_config('request.jwt.claims', owner2, true); perform public.claim_my_agreements(); execute 'set local role authenticated';
  CHECK('the agreement stays shut to the next owner after the first agrees', not exists (select 1 from public.agreements where id = ag)); CHECK('so do its signatures', not exists (select 1 from public.signatures where agreement_id = ag)); CHECK('and its people', not exists (select 1 from public.agreement_people where agreement_id = ag));
  execute 'reset role'; CHECK('and it isn''t theirs yet', (select user_id is null from public.agreement_people where id = p2)); REFUSED('nor by the other way of signing', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x.png', '{}', 'RB'), 'Not your agreement');
  perform set_config('request.jwt.claims', owner1, true);
  CHECK('one agreed, one to go', (j->>'remaining')::int = 1 and (select status = 'draft' and sent_at is null and signed_at is null from public.agreements where id = ag) and (select signed_at is not null and user_id is null from public.agreement_people where id = p1) and (select signed_at is null from public.agreement_people where id = p2));
  select snapshot into snap from public.signatures where agreement_id = ag;
  CHECK('sealed from the database, never from the page', snap->>'signing_method' = 'Agreed by tapping' and snap->'config'->>'flat' = '10,000' and not (snap->'config' ? 'agent_notes') and snap->'tap'->>'button' = 'I agree and sign' and not (snap->'tap' ? 'x') and snap->'tap'->>'code_sent_by' = 'email' and (snap->'tap'->>'code_used_at') is not null and snap->'front_page'->>'rb' = 'words' and jsonb_array_length(snap->'tap'->'summaries') = 1);
  CHECK('no drawing, and the seal matches', (select image_path is null and signer_name = 'Robin Rbowner' and snapshot_sha256 = encode(extensions.digest(snapshot::text, 'sha256'), 'hex') from public.signatures where agreement_id = ag));
  CHECK('their page, still open, says they have agreed', (public.vendor_signup_state(sid)->'agreed'->>'remaining')::int = 1 and public.vendor_signup_state(sid)->'open' = 'true');
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-3', pid, '9 Rbhome Street, Rbvale', fee, 'draft') returning id into ag3; insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p3;
  select id into oid1 from public.signup_opens where agreement_id = ag and email = 'rb-owner@example.com' and ended_at is null; update public.signup_opens set ended_at = now() where id = oid1;
  insert into public.signup_opens (chain_id, snapshot_id, property_id, agreement_id, person_id, email, mode, fee, opened_by, ends_at) select chain_id, snapshot_id, property_id, ag3, p3, x.email, x.mode, x.fee, x.opened_by, now() + interval '30 minutes' from public.signup_opens x where id = oid1;
  CHECK('a page opened for a newer agreement comes before the one they agreed to', public.vendor_signup_state(sid)->'agreed' = 'null' and public.vendor_signup_state(sid)->'open' = 'true');
  delete from public.agreements where id = ag3; CHECK('with it shut, agreed again', public.vendor_signup_state(sid)->'open' = 'false' and public.vendor_signup_state(sid)->'agreed'->>'agreement_id' = ag::text); update public.signup_opens set ended_at = null where id = oid1;
  CHECK('tapped twice counts once, and says what is left', public.vendor_signup_agree(sid, fee, shown, 'RB') = jsonb_build_object('agreement_id', ag, 'remaining', 1, 'cooling_off_until', null, 'already', true) and (select count(*) = 1 from public.signatures where agreement_id = ag));
  execute 'set local role authenticated'; CHECK('a draft isn''t tied to the first owner''s sign-in, so nothing else of it opens', not exists (select 1 from public.agreements where id = ag)); execute 'reset role';
  REFUSED('the fee changed after someone agreed', format('update public.agreements set config = config || %L where id = %L', '{"pct":"9"}', ag), 'can no longer be changed');
  REFUSED('a signature changed', format('update public.signatures set signer_name = %L where agreement_id = %L', 'x', ag), '');
  perform public.vendor_signup_tick(sid, 'legal', '"have"'); CHECK('the legal choice is fixed once anyone has agreed', (select legal->>'choice' = 'waive' from public.agreements where id = ag));
  perform set_config('request.jwt.claims', agent, true); perform public.agent_signup_open(sid, ag, p2, 'in_person', fee); REFUSED('opened for someone who has agreed', format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag, p1, 'distance', fee), 'already signed');
  perform set_config('request.jwt.claims', owner2, true); shown := shown || jsonb_build_object('seen', public.vendor_signup_read(sid)->>'seen');
  REFUSED('the next owner leans on the first one''s ticks', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'happened for you too');
  j := public.vendor_signup_agree(sid, fee, shown || '{"confirmed":true}', 'RB device');
  CHECK('everyone has agreed: signed, with its day to cool off', (j->>'remaining')::int = 0 and (j->>'cooling_off_until') is not null and (select status = 'signed' and sent_at is not null and signed_at is not null from public.agreements where id = ag) and not exists (select 1 from public.signup_opens where agreement_id = ag and ended_at is null));
  CHECK('their own word is sealed with it', exists (select 1 from public.signatures where person_id = p2 and snapshot->'confirmed' = 'true'));
  CHECK('the last owner''s tap sent again, its reply lost: still agreed, never locked', public.vendor_signup_agree(sid, fee, shown || '{"confirmed":true}', 'RB') @> jsonb_build_object('agreement_id', ag, 'remaining', 0, 'already', true) and (select count(*) = 2 from public.signatures where agreement_id = ag) and (public.vendor_signup_state(sid)->'agreed'->>'remaining')::int = 0 and public.vendor_signup_state(sid)->'open' = 'false');
  perform public.vendor_signup_tick(sid, 'legal', '"have"'); CHECK('and a tick sent with it changes nothing', (select legal->>'choice' = 'waive' from public.agreements where id = ag));
  perform set_config('request.jwt.claims', stranger, true); CHECK('nobody else is told anyone agreed', public.vendor_signup_state(sid)->'agreed' = 'null'); REFUSED('nor can tap', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fee, shown, 'RB'), 'locked');
  perform set_config('request.jwt.claims', owner1, true); perform public.claim_my_agreements(); CHECK('the first owner''s is theirs once everyone has agreed', (select user_id = u[1] from public.agreement_people where id = p1));
  REFUSED('a signature saying it was tapped when it wasn''t', format('insert into public.signatures (agreement_id, person_id, signer_role, signer_name, snapshot, snapshot_sha256) values (%L, %L, %L, %L, %L, %L)', ag2, px, 'client', 'RB', '{"signing_method":"Agreed by tapping","tap":{"code_used_at":"x"}}', 'x'), 'couldn''t be read');
  CHECK('in person is said so', exists (select 1 from public.signatures where person_id = p2 and snapshot->'tap'->>'where' = 'With Tim, on his device'));
  perform set_config('request.jwt.claims', owner1, true); REFUSED('locked once it is signed', format('select public.vendor_signup_read(%L)', sid), 'locked');
  -- ── more than one fee to choose from (a second agreement for the same home) ──
  perform set_config('request.jwt.claims', agent, true);
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-4', pid, '9 Rbhome Street, Rbvale', '{"agent_notes":"RB private","ask":"1"}'::jsonb || fee, 'draft') returning id into ag3;
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Robin Rbowner', 'rb-owner@example.com', 1) returning id into p3; insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Casey Rbother', 'rb-other@example.com', 2) returning id into p4;
  two := '{"offers":[{"aboveType":"whole","pct":"3","min":"9000"},{"aboveType":"split","pct":"1","thr":"400,000","pct2":"9","min":"9000"}]}'; fa := two->'offers'->0; fb := two->'offers'->1;
  j := public.agent_signup_open(sid, ag3, p3, 'distance', fee); at0 := (select updated_at from public.agreements where id = ag3);
  REFUSED('fees set on an old look at the agreement', format('select public.agent_fee_set(%L, %L, %L)', ag3, at0 - interval '1 second', two), 'changed somewhere else');
  REFUSED('one of them not finished', format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, jsonb_set(two, '{offers,1,pct2}', '" "')), 'Fill in the second percentage first');
  REFUSED('the same fee twice', format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, jsonb_build_object('offers', jsonb_build_array(fa, fa))), 'couldn''t be read');
  REFUSED('two different minimums', format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, jsonb_set(two, '{offers,1,min}', '"1"')), 'couldn''t be read');
  REFUSED('a word that isn''t a figure of the fee', format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, fa || '{"note":"x"}'), 'couldn''t be read');
  REFUSED('none at all', format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, '{"offers":[]}'), 'couldn''t be read');
  REFUSED('offered on one everyone has signed', format('select public.agent_fee_set(%L, %L, %L)', ag, (select updated_at from public.agreements where id = ag), two), 'can no longer be changed');
  perform set_config('request.jwt.claims', owner1, true); REFUSED('a seller sets the fees', format('select public.agent_fee_set(%L, %L, %L)', ag3, at0, two), 'Agent only'); REFUSED('a seller chooses for everyone', format('select public.agent_fee_together(%L, %L, %L, false)', ag3, at0, fa), 'Agent only');
  REFUSED('a choice where there''s one fee', format('select public.vendor_fee_choose(%L, %L)', sid, fee), 'isn''t one of those offered');
  perform set_config('request.jwt.claims', agent, true); j := public.agent_fee_set(ag3, at0, two); at0 := (j->>'updated_at')::timestamptz;
  CHECK('offering a few takes the one fee off, and nothing else', j->'config' = '{"agent_notes":"RB private","ask":"1"}' and (select offers = two->'offers' and picks = '{}' from public.signup_offers where agreement_id = ag3));
  CHECK('and any page open on the old one is shut', not exists (select 1 from public.signup_opens where agreement_id = ag3 and ended_at is null));
  REFUSED('opened as if there were one', format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag3, p3, 'distance', fa), 'has changed');
  perform public.agent_signup_open(sid, ag3, p3, 'distance', two); perform public.agent_signup_open(sid, ag3, p4, 'distance', two);
  perform set_config('request.jwt.claims', stale, true); CHECK('no fee, and no mark, before their code', not (public.vendor_signup_state(sid) ? 'mark') and public.vendor_signup_state(sid)->'code' = 'true'); REFUSED('an old sign-in chooses', format('select public.vendor_fee_choose(%L, %L)', sid, fa), 'locked');
  perform set_config('request.jwt.claims', owner1, true); j := public.vendor_signup_read(sid); k := public.vendor_signup_state(sid)->>'mark';
  CHECK('they see each fee, and that nobody has chosen', j->'offers' = two->'offers' and j->'fee' = 'null' and j->'mine' = 'null' and j->'others' = jsonb_build_array(jsonb_build_object('id', p4, 'chosen', false, 'same', false)) and position('RB private' in j::text) = 0 and k is not null);
  perform public.vendor_signup_tick(sid, 'legal', '"have"'); perform public.vendor_signup_tick(sid, 'guide', '["0","1","2","3","4","5","6","7"]'); perform public.vendor_signup_tick(sid, 'acks', '["0","1","2","3","4","5","6","7","8","9","10"]');
  shown := shown || jsonb_build_object('seen', j->>'seen', 'legal_choice', 'have');
  REFUSED('agreed before anyone chose', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fa, shown, 'RB'), 'choose the same fee first');
  REFUSED('a fee that wasn''t offered', format('select public.vendor_fee_choose(%L, %L)', sid, fa || '{"pct":"1"}'), 'isn''t one of those offered');
  perform public.vendor_fee_choose(sid, fa); j := public.vendor_signup_read(sid);
  CHECK('one has chosen: the agreement still has no fee', j->'mine' = fa and j->'fee' = 'null' and (select public.fee_pick(config) = '{}' from public.agreements where id = ag3) and public.vendor_signup_state(sid)->>'mark' <> k);
  REFUSED('agreed before the other owner chose', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fa, shown || jsonb_build_object('seen', j->>'seen'), 'RB'), 'choose the same fee first');
  perform set_config('request.jwt.claims', owner2, true); perform public.vendor_fee_choose(sid, fb); j := public.vendor_signup_read(sid);
  CHECK('a different one: told so, never which', j->'others' = jsonb_build_array(jsonb_build_object('id', p3, 'chosen', true, 'same', false)) and j->'fee' = 'null'); REFUSED('agreed on different ones', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fb, shown || jsonb_build_object('seen', j->>'seen'), 'RB'), 'choose the same fee first');
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_fee_choose(sid, fb); j := public.vendor_signup_read(sid);
  CHECK('all the same: it goes on the agreement', j->'fee' = fb and (select public.fee_pick(config) = fb and config->>'ask' = '1' and status = 'draft' from public.agreements where id = ag3) and j->'others'->0->'same' = 'true');
  update public.agreements set config = public.fee_put(config, '{}') where id = ag3; CHECK('taken off again by an old page: nobody can agree to it', public.vendor_signup_read(sid)->'fee' = 'null'); REFUSED('agreed with no fee on it', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fb, shown || jsonb_build_object('seen', public.vendor_signup_read(sid)->>'seen'), 'RB'), 'choose the same fee first');
  perform public.vendor_fee_choose(sid, fb); CHECK('chosen once more, it is back', public.vendor_signup_read(sid)->'fee' = fb);
  perform public.vendor_fee_choose(sid, fa); CHECK('a change of mind takes it off again', (select public.fee_pick(config) = '{}' from public.agreements where id = ag3)); perform public.vendor_fee_choose(sid, fb); perform public.vendor_fee_choose(sid, fb);
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Rb Third', 'rb-third@example.com', 3) returning id into px; j := public.vendor_signup_read(sid);
  CHECK('an owner added since hasn''t chosen: the fee comes off, and the choice is on again', j->'fee' = 'null' and jsonb_array_length(j->'others') = 2 and (select public.fee_pick(config) = '{}' from public.agreements where id = ag3) and public.vendor_signup_state(sid)->>'mark' <> k);
  REFUSED('agreed before the new owner chose', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fb, shown || jsonb_build_object('seen', j->>'seen'), 'RB'), 'choose the same fee first');
  k := public.vendor_signup_state(sid)->>'mark'; delete from public.agreement_people where id = px; CHECK('taken off again: the rest had all chosen, so it is back, and their page is told', public.vendor_signup_read(sid)->'fee' = fb and public.vendor_signup_state(sid)->>'mark' <> k);
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, '', '', 3) returning id into px; CHECK('a row with no name yet is nobody', public.vendor_signup_read(sid)->'fee' = fb); update public.agreement_people set legal_name = 'Rb Third' where id = px; CHECK('until it has one', public.vendor_signup_read(sid)->'fee' = 'null'); delete from public.agreement_people where id = px;
  -- one of the fees put there by an old page, and part of one he is typing: neither is settled, neither is shown
  update public.agreements set config = public.fee_put(config, fa) where id = ag3; j := public.vendor_signup_read(sid); CHECK('one of them they didn''t choose is not the fee', j->'fee' = 'null' and public.fee_pick(j->'agreement'->'config') = '{}'); REFUSED('nor agreed to', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fa, shown || jsonb_build_object('seen', j->>'seen'), 'RB'), 'choose the same fee first');
  REFUSED('nor sent to be signed', format('update public.agreements set status = ''sent'' where id = %L', ag3), 'haven''t all chosen');
  update public.agreements set config = public.fee_put(config, '{"aboveType":"split","pct":"77"}') where id = ag3; j := public.vendor_signup_read(sid); CHECK('part of a fee Tim is typing never reaches them', j->'fee' = 'null' and position('77' in (j->'agreement'->'config')::text) = 0 and (select config->>'pct' = '77' from public.agreements where id = ag3));
  perform public.vendor_fee_choose(sid, fb); CHECK('and an owner''s tap leaves it as he typed it', (select public.fee_pick(config) = '{"aboveType":"split","pct":"77"}' from public.agreements where id = ag3) and public.vendor_signup_read(sid)->'fee' = 'null');
  insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Rb Third', 'rb-third@example.com', 3) returning id into px; delete from public.agreement_people where id = px; CHECK('and so does an owner added or taken off', (select config->>'pct' = '77' from public.agreements where id = ag3));
  update public.agreements set config = public.fee_put(config, '{"aboveType":"pct","thr":"250000"}') where id = ag3; perform public.vendor_fee_choose(sid, fb); CHECK('what his page fills in by itself is no fee of his', (select public.fee_pick(config) = fb from public.agreements where id = ag3));
  update public.agreements set config = public.fee_put(config, '{"min":"12,000"}') where id = ag3; update public.agreement_people set legal_name = legal_name where id = p4; perform public.vendor_fee_choose(sid, fb); CHECK('a minimum typed first is his too', (select public.fee_pick(config) = '{"min":"12,000"}' from public.agreements where id = ag3)); update public.agreements set config = public.fee_put(config, fb) where id = ag3;
  -- the same row, somebody else
  begin update public.agreement_people set legal_name = 'Rb New', email = 'rb-new@example.com' where id = p4; CHECK('an owner changed for another hasn''t chosen', public.vendor_signup_read(sid)->'fee' = 'null' and not (select picks ? p4::text from public.signup_offers where agreement_id = ag3)); REFUSED('and nobody agrees until they have', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fb, shown || jsonb_build_object('seen', public.vendor_signup_read(sid)->>'seen'), 'RB'), 'choose the same fee first'); raise exception 'back'; exception when others then if sqlerrm <> 'back' then CHECK('an owner changed for another: ' || sqlerrm, false); end if; end;
  update public.agreement_people set phone = '1', legal_name = legal_name || ' ' where id = p4; CHECK('a phone number, or a space, changes nothing', public.vendor_signup_read(sid)->'fee' = fb); update public.agreement_people set legal_name = btrim(legal_name) where id = p4;
  -- once it has gone out the fee is fixed, for an owner added since too
  begin update public.agreements set status = 'sent' where id = ag3; insert into public.agreement_people (agreement_id, legal_name, email, position) values (ag3, 'Rb Third', 'rb-third@example.com', 3); j := public.vendor_signup_read(sid); CHECK('gone out, and an owner added: the one fee, in full, and nothing to choose', j->'fee' = fb and public.fee_pick(j->'agreement'->'config') = fb and not (j ? 'offers'));
    j := public.vendor_signup_agree(sid, fb, shown || jsonb_build_object('seen', j->>'seen'), 'RB'); CHECK('they can agree to it, and only those who chose are sealed as choosing', (select jsonb_array_length(snapshot->'tap'->'chosen') = 2 from public.signatures where agreement_id = ag3)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then CHECK('gone out, and an owner added: ' || sqlerrm, false); end if; end;
  update public.agreements set config = config || '{"pct2":"8"}' where id = ag3; CHECK('a fee Tim types himself is the fee: the choice shuts', public.vendor_signup_state(sid)->'open' = 'false'); update public.agreements set config = public.fee_put(config, fb) where id = ag3;
  -- together, on his device: an owner who chose it for themselves keeps their own, and one who chose another is said first
  perform set_config('request.jwt.claims', agent, true); at0 := (select updated_at from public.agreements where id = ag3);
  REFUSED('together, on one that isn''t offered', format('select public.agent_fee_together(%L, %L, %L, false)', ag3, at0, fee), 'isn''t one of those offered'); REFUSED('together, on an old look at it', format('select public.agent_fee_together(%L, %L, %L, false)', ag3, at0 - interval '1 second', fb), 'changed somewhere else');
  REFUSED('together, over what somebody chose themselves', format('select public.agent_fee_together(%L, %L, %L, false)', ag3, at0, fa), 'chose a different one'); REFUSED('and with nothing said either way', format('select public.agent_fee_together(%L, %L, %L, null)', ag3, at0, fa), 'chose a different one');
  j := public.agent_fee_together(ag3, at0, fa, true); CHECK('told, and tapped again: it is changed', public.fee_pick(j->'config') = fa and (select picks->(p3::text)->>'how' = 'together' from public.signup_offers where agreement_id = ag3)); perform set_config('request.jwt.claims', owner1, true); perform public.vendor_fee_choose(sid, fb); perform set_config('request.jwt.claims', agent, true);
  update public.signup_offers set picks = picks - p4::text where agreement_id = ag3; update public.agreements set config = public.fee_put(config, '{}') where id = ag3;
  -- by hand, before it is settled
  update public.agreements set answers = answers || '{"guide":["0","1","2","3","4","5","6","7"],"acks":["0","1","2","3","4","5","6","7","8","9","10"]}', legal = '{"choice":"have"}' where id = ag3; REFUSED('signed by hand on Tim''s device with no fee', format('select public.agent_sign_in_person(%L, %L, %L, %L, %L)', ag3, p3, 'agreements/' || ag3 || '/signatures/x.png', '{"config":{}}', 'RB'), 'haven''t all chosen');
  j := public.agent_fee_together(ag3, (select updated_at from public.agreements where id = ag3), fb, false);
  CHECK('together: on the agreement for them all', public.fee_pick(j->'config') = fb and (select picks->(p3::text)->>'how' = 'own' and picks->(p4::text)->>'how' = 'together' from public.signup_offers where agreement_id = ag3) and not exists (select 1 from public.signatures where agreement_id = ag3));
  REFUSED('signed by hand on a page showing another fee', format('select public.agent_sign_in_person(%L, %L, %L, %L, %L)', ag3, p3, 'agreements/' || ag3 || '/signatures/x.png', jsonb_build_object('config', fa, 'id_check', jsonb_build_object('type', 'none', 'warned', true, 'by', 'RB', 'at', now(), 'note', 'Signed in person without an identity check')), 'RB'), 'fee has changed');
  begin perform public.agent_sign_in_person(ag3, p3, 'agreements/' || ag3 || '/signatures/x.png', jsonb_build_object('config', fb, 'id_check', jsonb_build_object('type', 'none', 'warned', true, 'by', 'RB', 'at', now(), 'note', 'Signed in person without an identity check')), 'RB'); CHECK('by hand once it is settled, as ever', exists (select 1 from public.signatures where agreement_id = ag3)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then CHECK('by hand once it is settled: ' || sqlerrm, false); end if; end;
  perform set_config('request.jwt.claims', owner1, true); shown := shown || jsonb_build_object('seen', public.vendor_signup_read(sid)->>'seen'); REFUSED('agreed to the one not chosen', format('select public.vendor_signup_agree(%L, %L, %L, %L)', sid, fa, shown, 'RB'), 'fee has changed');
  j := public.vendor_signup_agree(sid, fb, shown, 'RB'); CHECK('agreed, with what was offered and who chose it sealed beside the fee', (j->>'remaining')::int = 1 and (select public.fee_pick(snapshot->'config') = fb and snapshot->'tap'->'fee' = fb and snapshot->'tap'->'offered' = two->'offers' and jsonb_array_length(snapshot->'tap'->'chosen') = 2 and snapshot->'tap'->'chosen'->1->>'how' = 'together' from public.signatures where agreement_id = ag3));
  perform set_config('request.jwt.claims', owner2, true); REFUSED('changed after someone agreed', format('select public.vendor_fee_choose(%L, %L)', sid, fa), 'fee is fixed'); perform set_config('request.jwt.claims', agent, true);
  REFUSED('Tim changes it after someone agreed', format('select public.agent_fee_set(%L, %L, %L)', ag3, (select updated_at from public.agreements where id = ag3), fa), 'fee is fixed'); REFUSED('or chooses for them', format('select public.agent_fee_together(%L, %L, %L, false)', ag3, (select updated_at from public.agreements where id = ag3), fa), 'is fixed');
  begin update public.agreement_people set legal_name = 'Rb New', email = 'rb-new@example.com' where id = p4; CHECK('changed for another after the first agreed: the choice was never theirs, and the fee stays', not (select picks ? p4::text from public.signup_offers where agreement_id = ag3) and (select public.fee_pick(config) = fb from public.agreements where id = ag3)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then CHECK('changed for another after the first agreed: ' || sqlerrm, false); end if; end;
  -- the second owner's turn: opened again after the first agreed, there is one fee, and it is the one they chose
  CHECK('the first has agreed: the page open to the second stays open', (select ended_at is null from public.signup_opens where agreement_id = ag3 and person_id = p4 order by opened_at desc limit 1)); REFUSED('opened for the second as if still choosing', format('select public.agent_signup_open(%L, %L, %L, %L, %L)', sid, ag3, p4, 'in_person', two), 'has changed');
  perform set_config('request.jwt.claims', owner2, true); j := public.vendor_signup_read(sid); CHECK('and shows the one fee, with nothing to choose', j->'fee' = fb and not (j ? 'offers'));
  begin perform set_config('request.jwt.claims', agent, true); perform public.agent_signup_open(sid, ag3, p4, 'in_person', fb); perform set_config('request.jwt.claims', owner2, true); j := public.vendor_signup_read(sid);
    perform public.vendor_signup_agree(sid, fb, shown || jsonb_build_object('confirmed', true, 'seen', j->>'seen'), 'RB'); CHECK('the second owner''s turn on his device', j->'fee' = fb and (select status = 'signed' from public.agreements where id = ag3) and (select snapshot->'tap'->'offered' = two->'offers' and snapshot->'tap'->'fee' = fb from public.signatures where agreement_id = ag3 and person_id = p4)); raise exception 'back'; exception when others then if sqlerrm <> 'back' then CHECK('the second owner''s turn on his device: ' || sqlerrm, false); end if; end;
  perform set_config('request.jwt.claims', owner2, true); perform public.vendor_signup_agree(sid, fb, shown || jsonb_build_object('confirmed', true, 'seen', public.vendor_signup_read(sid)->>'seen'), 'RB'); CHECK('and the last owner agrees to the same', (select status = 'signed' and public.fee_pick(config) = fb from public.agreements where id = ag3));
  CHECK('an agreement with one fee is sealed as it always was', not exists (select 1 from public.signatures where agreement_id = ag and (snapshot->'tap' ? 'offered' or snapshot->'tap' ? 'chosen')));
  -- one fee again: the choice is gone
  perform set_config('request.jwt.claims', agent, true); insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-119-5', pid, '9 Rbhome Street, Rbvale', '{}', 'draft') returning id into ag3; perform public.agent_fee_set(ag3, (select updated_at from public.agreements where id = ag3), two); j := public.agent_fee_set(ag3, (select updated_at from public.agreements where id = ag3), fa);
  CHECK('back to one fee: nothing is left of the others', j->'config' = fa and not exists (select 1 from public.signup_offers where agreement_id = ag3));
  update public.agreements set status = 'sent' where id = ag3; REFUSED('a few fees on one that has gone out', format('select public.agent_fee_set(%L, %L, %L)', ag3, (select updated_at from public.agreements where id = ag3), two), 'needs one fee');

  -- ── the fee never travels ──
  perform set_config('request.jwt.claims', owner1, true);
  CHECK('his private figure is in no sent copy', not exists (select 1 from public.appraisal_snapshots where content::text like '%77,777%') and position('77,777' in public.vendor_appraisal_read(sid, null)::text) = 0);

  -- ── the closing words, look 17 ──
  perform set_config('request.jwt.claims', agent, true); insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select property_id, 'RB three', address, prepared_for, 'draft', td, setup, fields, sections from public.appraisal_views where id = (select appraisal_id from public.appraisal_snapshots where id = sid) returning id into aid2;
  j := public.appraisal_snapshot_build(aid2, '{}')->'content'; CHECK('a copy is sealed at look 17', j->'look' = '17');
  foreach k in array array[public.ap_blurb_old(), public.ap_blurb_new(), 'RB his own words'] loop
    update public.appraisal_views set sections = (select coalesce(jsonb_agg(x), '[]') from jsonb_array_elements(sections) x where x->>'type' <> 'closer') || jsonb_build_array(jsonb_build_object('type', 'closer', 'heading', 'H', 'feeBlurb', k, 'button', case when k like 'RB%' then 'RB button' else public.ap_closer_button_16() end, 'signoff', 'S')) where id = aid2;
    select x into j from jsonb_array_elements(public.appraisal_snapshot_build(aid2, '{}')->'content'->'sections') x where x->>'type' = 'closer';
    CHECK('the closing words: ' || left(k, 12), j->>'feeBlurb' = case when k like 'RB%' then k else public.ap_blurb_17() end and j->>'button' = case when k like 'RB%' then 'RB button' else public.ap_closer_button_16() end);
  end loop;

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
