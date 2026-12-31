-- Rollback test for migration 128 (the questions between an appraisal's pages). tests/asks-rollback.js puts the migration (and 127, if it isn't on yet) and the undo inside
-- the block, so one statement applies them, runs the checks and then raises, which undoes it all. Invented homes, people and figures only; no email.
do $t$
declare bad text := ''; n_ok int := 0; j jsonb; s jsonb; f jsonb; td date := (now() at time zone 'Pacific/Auckland')::date; pid uuid; pid2 uuid; aid uuid; aid0 uuid; a2 uuid; chain uuid; sid uuid; sid0 uuid; rid uuid; n int; u uuid[]; k text; fset jsonb;
  agent text; owner1 text; owner2 text; stranger text; b_snaps text; b_views text; b_pri text; b_ans text; b_ev text; b_set text; b_funcs text; copy0 text; note constant text := E'Hello Robin,\n\nYour appraisal is ready.\n\n[the appraisal link]\n\nTim';
begin
  select array_agg(id) into u from (select id from auth.users order by id limit 2) q;
  if coalesce(cardinality(u), 0) < 2 then u := array['00000000-0000-4000-8000-0000000000e4', '00000000-0000-4000-8000-0000000000e5']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'); end if;
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000e6', 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text; owner2 := jsonb_build_object('sub', u[2], 'email', 'rb-other@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  stranger := replace(owner1, 'rb-owner', 'rb-stranger');
__M127__
  insert into public.properties (address) values ('9 Rbask Street, Rbvale') returning id into pid;
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) values (pid, 'RB', '9 Rbask Street, Rbvale', 'Robin', 'draft', td, jsonb_build_object('v', 1, 'priorities', public.ap_pri_set(null)),
     '{"ranges":[{"key":"A","option":"Your home","low":520000,"high":575000}]}', '[]') returning id into aid0;
  perform set_config('request.jwt.claims', agent, true);
  j := public.agent_appraisal_send(aid0, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', note); sid0 := (j->>'snapshot_id')::uuid;
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_priorities_save(sid0, 'pri_prompt', '{"text":"RB an old answer"}'); f := public.vendor_priorities_read(sid0);
  perform set_config('request.jwt.claims', '', true);
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_snaps from public.appraisal_snapshots q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_views from public.appraisal_views q;
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_pri from public.appraisal_priorities q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_ans from public.qa_answers q;
  select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) into b_ev from public.appraisal_events q; select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into b_set from public.signup_settings q;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into b_funcs from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';

__MIGRATION__

  -- ── what it leaves alone ──
  CHECK('no sent copy changed', b_snaps = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.appraisal_snapshots q));
  CHECK('no appraisal changed', b_views = (select md5(string_agg((to_jsonb(q) - 'asks')::text, '|' order by q.id)) from public.appraisal_views q) and not exists (select 1 from public.appraisal_views where asks is not null));
  CHECK('no one''s answers changed', b_pri = (select md5(string_agg((to_jsonb(q) - 'gates' - 'quote_at' - 'quote_done_at')::text, '|' order by q.id)) from public.appraisal_priorities q) and b_ans = (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.qa_answers q));
  CHECK('no event changed', b_ev = (select md5(coalesce(string_agg(to_jsonb(q)::text, '|' order by q.id), '')) from public.appraisal_events q));
  CHECK('his settings stay', b_set = (select md5(string_agg((to_jsonb(q) - 'asks')::text, '|' order by q.id)) from public.signup_settings q));
  CHECK('nobody signed out can call any of it', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'ask\_%' or p.proname like 'agent\_ask\_%' or p.proname in ('vendor_ask_gate', 'appraisal_asks_kept')) and has_function_privilege('anon', p.oid, 'execute')));
  CHECK('the working parts are for the database only', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'ask\_%' or p.proname = 'appraisal_asks_kept') and has_function_privilege('authenticated', p.oid, 'execute')));
  CHECK('the seven are his and the sellers''', (select count(*) = 8 from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'agent\_ask\_%' or p.proname = 'vendor_ask_gate') and p.prosecdef and has_function_privilege('authenticated', p.oid, 'execute')));
  CHECK('every standard question is in the bank', not exists (select 1 from jsonb_array_elements(public.ask_std()) e where e->'keep' = 'false'::jsonb and not exists (select 1 from public.qa_questions q where q.key = e->>'key')));

  -- ── a copy sent before this one ──
  perform set_config('request.jwt.claims', owner1, true);
  CHECK('an older copy reads as it did, with none of the new questions', public.vendor_priorities_read(sid0) = f || '{"asks":null,"gates":null}'::jsonb);
  perform public.vendor_priorities_save(sid0, 'pri_prompt', '{"text":"RB another"}'); CHECK('and still takes an answer', public.vendor_priorities_read(sid0)->'answers'->'pri_prompt'->>'text' = 'RB another');
  REFUSED('a popup on an older copy', format('select public.vendor_ask_gate(%L, %L)', sid0, '{"gate":"price"}'), 'Not found'); REFUSED('a new question on an older copy', format('select public.vendor_priorities_save(%L, %L, %L)', sid0, 'pri_goal', '{"choice":"Upsizing"}'), 'isn''t on this appraisal');
  REFUSED('the new way of asking for the fee on an older copy', format('select public.vendor_fee_ask(%L, %L)', sid0, '{"v":2,"ready":true,"everyone":true}'), 'Not found');
  CHECK('and the old way of asking still works', (public.vendor_fee_ask(sid0, '{"everyone":true,"choice":true,"ready":true,"when":"Within 3 months","here":[0]}')->>'yes')::boolean);

  -- ── his defaults ──
  perform set_config('request.jwt.claims', agent, true);
  s := public.agent_ask_defaults(); CHECK('the standard ones until he changes one', s->'qs' = public.ask_std() and s->>'mode' = 'skip');
  s := jsonb_set(s, '{qs,0,lead}', '"RB so that I know..."'); s := jsonb_set(s, '{qs,1,known}', '{"pick":"","note":"RB private"}'); s := jsonb_set(s, '{qs}', '[{"key":"pri_c_rbrbrb1","gate":"price","lead":"RB","text":"RB his own?","type":"choice","choices":["A","B"]}]'::jsonb || (s->'qs')); s := s || '{"mode":"must"}';
  s := public.agent_ask_defaults_save(s); CHECK('saved, and what he knows about one home left out', s = public.agent_ask_defaults() and s->'qs'->1->>'lead' = 'RB so that I know...' and s->>'mode' = 'must' and s::text not like '%RB private%' and s->'qs'->0->>'key' = 'pri_c_rbrbrb1');
  REFUSED('a phone number in a question', format('select public.agent_ask_defaults_save(%L)', jsonb_set(s, '{qs,0,text}', '"Call me on 021 123 4567?"')), 'can''t hold a link'); REFUSED('"as is" in one', format('select public.agent_ask_defaults_save(%L)', jsonb_set(s, '{qs,0,choices,0,t}', '"Sold as is"')), 'current condition'); REFUSED('not a set', 'select public.agent_ask_defaults_save(''[]'')', 'couldn''t be read');

  -- ── one appraisal's own ──
  insert into public.properties (address) values ('10 Rbask Street, Rbvale') returning id into pid;
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, 'RB', '10 Rbask Street, Rbvale', prepared_for, 'draft', prepared_on, setup, fields, sections from public.appraisal_views where id = aid0 returning id into aid;
  j := public.agent_ask_read(aid); CHECK('a draft follows his defaults', j->'face' = public.ask_face(s, true) and j->'answers' = '{}' and j->'gates' = '{}' and (select asks is null from public.appraisal_views where id = aid));
  -- presenting before any owner's email is on file (the fault he hit, 31 December 2026)
  j := public.agent_ask_answer(aid, 'pri_goal', '{"choice":"Downsizing"}'); CHECK('no owner''s email yet: it saves', (j->>'saved')::boolean and public.agent_ask_read(aid)->'answers'->'pri_goal'->>'choice' = 'Downsizing');
  CHECK('and is nobody''s to read but his', (select count(*) = 1 and bool_and(together and cardinality(members) = 0 and qset->>'v' = '2') from public.appraisal_priorities where property_id = pid));
  perform public.agent_ask_gate(aid, '{"gate":"price","skipped":["pri_hand","not one",7]}'); CHECK('what was skipped is kept', public.agent_ask_read(aid)->'gates'->'price'->'skipped' = '["pri_hand"]');
  insert into public.property_people (property_id, position, legal_name, pref_name, email, role) values (pid, 1, 'Robin Rbowner', 'Robin', 'rb-owner@example.com', 'owner'), (pid, 2, 'Casey Rbother', 'Casey', 'rb-other@example.com', 'owner');
  j := public.agent_ask_read(aid); CHECK('an email added after: nothing asked twice', j->'answers'->'pri_goal'->>'choice' = 'Downsizing' and j->'gates' ? 'price');
  perform public.agent_ask_answer(aid, 'pri_goal', '{"text":"RB something else"}'); CHECK('changed: the newest is the one read', public.agent_ask_read(aid)->'answers'->'pri_goal'->>'text' = 'RB something else' and not (public.agent_ask_read(aid)->'answers'->'pri_goal' ? 'choice'));
  perform public.agent_ask_answer(aid, 'pri_c_rbrbrb1', '{"choice":"B"}'); CHECK('his own question is answered', public.agent_ask_read(aid)->'answers'->'pri_c_rbrbrb1'->>'choice' = 'B');
  perform public.agent_ask_answer(aid, 'pri_close', '{"choice":"Not today"}'); REFUSED('a choice that isn''t there', format('select public.agent_ask_answer(%L, %L, %L)', aid, 'pri_close', '{"choice":"Maybe"}'), 'Add an answer first'); REFUSED('who''s here is not an answer', format('select public.agent_ask_answer(%L, %L, %L)', aid, 'pri_sign', '{"choice":"Yes"}'), 'isn''t on this appraisal');
  s := public.agent_ask_read(aid); fset := public.ask_defaults(); fset := jsonb_set(fset, '{qs}', (select jsonb_agg(case when e->>'key' = 'pri_urge' then e || '{"known":{"pick":"I want to sell","note":"RB told me on the phone"}}' when e->>'key' = 'pri_by' then e || '{"off":true}' else e end order by i) from jsonb_array_elements(fset->'qs') with ordinality as a(e, i)));
  s := public.agent_ask_save(aid, fset || '{"mode":"skip"}'); CHECK('its own set, with what he knows', (select asks = s from public.appraisal_views where id = aid) and s::text like '%RB told me on the phone%');
  f := public.agent_ask_read(aid)->'face'; CHECK('neither what he knows nor what he switched off is asked', f->>'mode' = 'skip' and not exists (select 1 from jsonb_array_elements(f->'qs') e where e->>'key' in ('pri_urge', 'pri_by')) and f::text not like '%RB told me%');
  CHECK('his defaults don''t change with it', public.agent_ask_defaults()->>'mode' = 'must');
  REFUSED('an email address in one', format('select public.agent_ask_save(%L, %L)', aid, jsonb_set(s, '{qs,0,text}', '"rb@example.com?"')), 'can''t hold a link');
  update public.appraisal_views set title = 'RB again' where id = aid; CHECK('saving the rest of the set-up leaves them', (select asks = s from public.appraisal_views where id = aid));
  CHECK('back to his defaults when he says so', public.agent_ask_save(aid, null) = public.ask_defaults()); CHECK('and follows them again', (select asks is null from public.appraisal_views where id = aid)); perform public.agent_ask_save(aid, s);
  insert into public.appraisal_views (property_id, title, address, prepared_for, status, prepared_on, setup, fields, sections) select pid, 'RB basic', address, prepared_for, 'draft', prepared_on, setup || '{"basic":true}', fields, sections from public.appraisal_views where id = aid returning id into a2;
  CHECK('a basic appraisal asks nothing', public.agent_ask_read(a2)->'face' = '{"mode":"none","still":false,"qs":[]}'); delete from public.appraisal_views where id = a2;

  -- ── not ready today: a quote, and a change of mind ──
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false,"everyone":true,"here":["Robin","A friend"]}'); perform public.agent_ask_gate(aid, '{"quote":true}');
  select id into rid from public.appraisal_priorities where property_id = pid and quote_at is not null; CHECK('a quote is owed, and it is his to tick off', rid is not null and (select quote_done_at is null and finished_at is not null and seen_at is not null from public.appraisal_priorities where id = rid) and public.agent_ask_quote_done(rid)); CHECK('ticked off', (select quote_done_at is not null from public.appraisal_priorities where id = rid));
  perform public.agent_ask_gate(aid, '{"quote":true}'); CHECK('asked for again: owed again', (select quote_done_at is null from public.appraisal_priorities where id = rid));
  perform public.agent_ask_gate(aid, '{"changed":true}'); CHECK('a change of mind: kept, and the quote he promised is still his to do', (select quote_done_at is null from public.appraisal_priorities where id = rid) and public.agent_ask_read(aid)->'gates' ? 'changed');
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":true,"everyone":false}'); CHECK('someone still away: owed yet', (select quote_done_at is null from public.appraisal_priorities where id = rid)); perform public.agent_ask_gate(aid, '{"gate":"fee","ready":true,"everyone":true,"changed":true}'); CHECK('everyone here and ready: nothing owed', (select quote_done_at is not null from public.appraisal_priorities where id = rid));
  perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false}'); CHECK('and back again', not (public.agent_ask_read(aid)->'gates' ? 'changed')); perform public.agent_ask_gate(aid, '{"changed":true}'); perform public.agent_ask_gate(aid, '{"changed":false}'); CHECK('a change of mind taken back', not (public.agent_ask_read(aid)->'gates' ? 'changed')); perform public.agent_ask_gate(aid, '{"changed":true}'); perform public.agent_ask_gate(aid, '{"gate":"fee","ready":false,"changed":true}'); CHECK('not ready beats a change of mind said with it', not (public.agent_ask_read(aid)->'gates' ? 'changed')); REFUSED('not a popup''s record', format('select public.agent_ask_gate(%L, %L)', aid, '[]'), 'couldn''t be read');

  -- ── sent ──
  j := public.agent_appraisal_send(aid, array['rb-owner@example.com', 'rb-other@example.com'], 'Your appraisal: RB', note); sid := (j->>'snapshot_id')::uuid; select chain_id, md5(content::text) into chain, copy0 from public.appraisal_snapshots where id = sid;
  CHECK('sent at look 20', (select (content->>'look')::int = 20 from public.appraisal_snapshots where id = sid)); CHECK('nothing of the questions in the sealed copy', (select content::text not like '%RB told me%' and not (content ? 'asks') and content::text not like '%pri_c_rbrbrb1%' from public.appraisal_snapshots where id = sid));
  CHECK('it keeps the set it was sent with', (select asks = s from public.appraisal_views where id = aid)); REFUSED('its questions changed after', format('select public.agent_ask_save(%L, %L)', aid, s), 'has been sent'); REFUSED('and not behind his back either', format('update public.appraisal_views set asks = null where id = %L', aid), '');
  REFUSED('a seller reads his side', format('select public.agent_ask_read(null)'), 'Not found');
  perform set_config('request.jwt.claims', owner1, true); foreach k in array array['select public.agent_ask_defaults()', 'select public.agent_ask_defaults_save(''{"qs":[]}'')', format('select public.agent_ask_read(%L)', aid), format('select public.agent_ask_save(%L, null)', aid), format('select public.agent_ask_answer(%L, ''pri_goal'', ''{"text":"x"}'')', aid), format('select public.agent_ask_gate(%L, ''{}'')', aid), format('select public.agent_ask_quote_done(%L)', rid)] loop REFUSED('a seller: ' || k, k, 'Agent only'); end loop;

  -- ── a seller's own link ──
  j := public.vendor_priorities_read(sid); f := j->'asks'; CHECK('they get the questions, in the words for a link, and none that are only for the room', f->>'mode' = 'skip' and not exists (select 1 from jsonb_array_elements(f->'qs') e where e->>'key' in ('pri_close', 'pri_o_sign', 'pri_urge', 'pri_by', 'pri_start')) and (select e->>'text' like 'who''s deciding%' from jsonb_array_elements(f->'qs') e where e->>'key' = 'pri_here'));
  CHECK('and nothing of his own', j::text not like '%RB told me%' and j::text not like '%"known"%' and j::text not like '%"counts"%' and j::text not like '%"meets"%'); CHECK('what they said together comes with it, and not who he noted was there', j->'shared'->'pri_goal'->>'text' = 'RB something else' and not (j->'gates'->'fee' ? 'here') and j->'gates' ? 'fee');
  perform public.vendor_priorities_save(sid, 'pri_hand', '{"amount":350000}'); CHECK('their answer', public.vendor_priorities_read(sid)->'answers'->'pri_hand' = '{"q":"how much do you need in the hand for your next step to work?","type":"money","text":"$350,000","amount":350000}');
  perform public.vendor_priorities_save(sid, 'pri_cover', '{"choices":["The next home","Repaying the mortgage","nonsense"]}'); CHECK('several at once, in the question''s order', public.vendor_priorities_read(sid)->'answers'->'pri_cover'->>'choice' = 'Repaying the mortgage, The next home');
  perform public.vendor_priorities_save(sid, 'pri_goal', '{"choice":"Upsizing"}'); CHECK('changing one given with him tells him once', (select count(*) = 1 from public.appraisal_events where snapshot_id = sid and kind = 'answer_changed' and detail->>'key' = 'pri_goal')); REFUSED('what he knows can''t be answered', format('select public.vendor_priorities_save(%L, %L, %L)', sid, 'pri_urge', '{"choice":"I want to sell"}'), 'isn''t on this appraisal');
  perform public.vendor_ask_gate(sid, '{"gate":"campaign","skipped":["pri_date"],"ready":true,"quote":true}'); j := public.vendor_priorities_read(sid)->'gates'; CHECK('what they skipped, and nothing else from it', j->'campaign'->'skipped' = '["pri_date"]' and not (j->'campaign' ? 'ready')); REFUSED('the fee is not a plain popup', format('select public.vendor_ask_gate(%L, %L)', sid, '{"gate":"fee"}'), 'couldn''t be read');
  j := public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":false,"here":[0,1],"quote":true}'); CHECK('not ready: asked, not a yes, and a quote owed', not (j->>'yes')::boolean and (select detail = '{"v":2,"yes":false,"here":["rb-owner@example.com","rb-other@example.com"],"quote":true,"ready":false,"sample":false,"changed":false,"version":1,"everyone":true}' from public.appraisal_events where id = (j->>'event_id')::bigint) and exists (select 1 from public.appraisal_priorities where chain_id = chain and email = 'rb-owner@example.com' and quote_at is not null and quote_done_at is null));
  j := public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":true,"here":[0,1],"changed":true}'); CHECK('a change of mind on the link', (j->>'yes')::boolean and public.vendor_priorities_read(sid)->'gates' ? 'changed' and exists (select 1 from public.appraisal_priorities where chain_id = chain and email = 'rb-owner@example.com' and quote_done_at is not null));
  j := public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":true,"here":[0],"changed":false}'); CHECK('asking again without saying so doesn''t take it back', public.vendor_priorities_read(sid)->'gates' ? 'changed'); j := public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":true,"here":[0,1],"changed":true}');
  select count(*) into n from public.appraisal_events where chain_id = chain and kind = 'fee_asked'; perform public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":true,"here":[0,1],"changed":true}'); CHECK('the same again is one, not two', n = (select count(*) from public.appraisal_events where chain_id = chain and kind = 'fee_asked'));
  j := public.vendor_fee_ask(sid, '{"v":2}'); CHECK('with nothing asked (his choice), he is still told', (j->>'event_id') is not null and not (j->>'yes')::boolean); REFUSED('not a yes or a no', format('select public.vendor_fee_ask(%L, %L)', sid, '{"v":2,"ready":"yes"}'), 'couldn''t be read');
  perform set_config('request.jwt.claims', stranger, true); REFUSED('a stranger reads', format('select public.vendor_priorities_read(%L)', sid), 'Not found'); REFUSED('a stranger skips', format('select public.vendor_ask_gate(%L, %L)', sid, '{"gate":"price"}'), 'Not found'); REFUSED('a stranger asks', format('select public.vendor_fee_ask(%L, %L)', sid, '{"v":2}'), 'Not found');
  perform set_config('request.jwt.claims', '', true); REFUSED('nobody signed in skips', format('select public.vendor_ask_gate(%L, %L)', sid, '{"gate":"price"}'), 'Not found'); REFUSED('nobody signed in reads his', 'select public.agent_ask_defaults()', 'Agent only');
  perform set_config('request.jwt.claims', owner2, true); j := public.vendor_priorities_read(sid); CHECK('the other owner sees none of the first''s own', j->'answers' = '{}' and not (j->'gates' ? 'changed') and j::text not like '%350,000%');
  perform set_config('request.jwt.claims', agent, true); j := public.agent_ask_read(aid); CHECK('presenting: which are one owner''s own, for his screen to leave out, and the room''s word before theirs', j->'alone' = '["pri_cover", "pri_hand"]' and j->'answers'->'pri_goal'->>'text' = 'RB something else' and not (j->'gates' ? 'campaign') and not (j->'gates' ? 'changed'));
  perform public.agent_ask_answer(aid, 'pri_hand', '{"amount":400000}'); j := public.agent_ask_read(aid); CHECK('said in the room after: no longer theirs alone', j->'alone' = '["pri_cover"]' and j->'answers'->'pri_hand'->>'amount' = '400000');
  perform set_config('request.jwt.claims', owner1, true); perform public.vendor_fee_ask(sid, '{"v":2,"everyone":true,"ready":false}'); CHECK('the last word on their own link', not (public.vendor_priorities_read(sid)->'gates' ? 'changed')); perform set_config('request.jwt.claims', agent, true); perform public.agent_ask_gate(aid, '{"changed":true}'); perform set_config('request.jwt.claims', owner1, true); CHECK('and a later one in the room counts for them too', public.vendor_priorities_read(sid)->'gates' ? 'changed');

  -- ── an updated version, and one sent while still following his defaults ──
  perform set_config('request.jwt.claims', agent, true); j := public.agent_appraisal_new_version(aid); a2 := (j->>'appraisal_id')::uuid; CHECK('an updated version takes its questions with it, and nobody is asked twice', (select asks = s from public.appraisal_views where id = a2) and public.agent_ask_read(a2)->'answers'->'pri_hand'->>'amount' = '400000');
  CHECK('and can have its own from here', public.agent_ask_save(a2, null) = public.ask_defaults()); perform public.agent_appraisal_send(a2, array['rb-owner@example.com'], 'Your appraisal: RB', note); CHECK('sent while following his defaults: it keeps that day''s', (select asks = public.ask_defaults() from public.appraisal_views where id = a2));
  perform public.agent_ask_defaults_save(public.ask_defaults() || '{"mode":"none"}'); CHECK('changing them after doesn''t change it', (select asks->>'mode' = 'must' from public.appraisal_views where id = a2)); CHECK('the first sent copy never changed', (select md5(content::text) = copy0 from public.appraisal_snapshots where id = sid));

  -- ── the undo ──
  begin
__UNDO__
    bad := bad || E'\nTHE UNDO DID NOT STOP FOR A COPY SENT AT LOOK 20';
  exception when others then if sqlerrm like '%sent at look 20, so 128 stays%' then n_ok := n_ok + 1; else bad := bad || E'\nTHE UNDO STOPPED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('app.asks_undo', 'the page still draws look 20', true);
__UNDO__
  CHECK('undone: every function is as it was', b_funcs = (select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'));

  raise exception 'ROLLBACK % checks right. WRONG: %', n_ok, case when bad = '' then 'none' else bad end;
end $t$;
