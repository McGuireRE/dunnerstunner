-- Migration 111 (Tell Claude) tried on made-up people, on the local copy only (tests/tell-claude-rollback.js says how). It raises at the end, so
-- nothing is kept. The answer it raises starts with ROLLBACK and lists any check that failed first.
do $t$
declare bad text[] := '{}'; n int := 0; r jsonb; r2 jsonb; ag text; uid uuid := gen_random_uuid(); lead1 uuid; who1 uuid; home1 uuid; who2 uuid; lead2 uuid; f uuid; x text; i int; v uuid; c0 int; c1 int; m uuid; hm2 uuid;
  P constant text := encode(sha256('pass-a'::bytea), 'hex'); RN constant text := encode(sha256('renew-a'::bytea), 'hex'); CD constant text := encode(sha256('code-a'::bytea), 'hex');
  CH constant text := repeat('a', 43); RD constant text := 'https://claude.ai/api/mcp/auth_callback'; h text;
begin
  execute $mig$__MIGRATION__$mig$;
  select email into ag from public.agents order by created_at limit 1;
  create temp table tcres (k text, ok boolean) on commit drop;
  create function pg_temp.ck(k text, ok boolean) returns void language sql as $q$ insert into tcres values ($1, coalesce($2, false)) $q$;
  -- what a call refuses with, or '' when it doesn't
  create function pg_temp.no(q text) returns text language plpgsql as $q$ begin execute q; return ''; exception when others then return sqlerrm; end $q$;
  create function pg_temp.tim(aal text, uid uuid, em text) returns void language sql as $q$ select set_config('request.jwt.claims', jsonb_build_object('email', em, 'role', 'authenticated', 'aal', aal, 'sub', uid)::text, true) $q$;
  create function pg_temp.go(w text, p jsonb) returns jsonb language sql as $q$ select public.claude_do(encode(sha256('pass-a'::bytea), 'hex'), w, p) $q$;

  -- 1. approving: only Tim, only with the code, only back to Claude
  insert into auth.mfa_factors (user_id, status) values (uid, 'verified');
  perform pg_temp.tim('aal1', uid, ag);
  perform pg_temp.ck('approve without the code', pg_temp.no(format('select public.agent_claude_approve(%L)', jsonb_build_object('redirect', RD, 'challenge', CH, 'print', CD))) = 'Agent only');
  perform pg_temp.tim('aal1', gen_random_uuid(), ag);
  perform pg_temp.ck('approve needs aal2 even with no factor', pg_temp.no(format('select public.agent_claude_approve(%L)', jsonb_build_object('redirect', RD, 'challenge', CH, 'print', CD))) like 'Sign in with your code%');
  perform pg_temp.tim('aal2', uid, 'someone@example.com');
  perform pg_temp.ck('approve by another', pg_temp.no(format('select public.agent_claude_approve(%L)', jsonb_build_object('redirect', RD, 'challenge', CH, 'print', CD))) = 'Agent only');
  perform pg_temp.tim('aal2', uid, ag);
  foreach x in array array['https://evil.example/cb', 'https://claude.com/api/mcp/auth_callback', 'https://claude.ai.evil.example/api/mcp/auth_callback', 'https://claude.ai/api/mcp/auth_callback?x=1', 'http://claude.ai/api/mcp/auth_callback', ''] loop
    perform pg_temp.ck('redirect ' || x, pg_temp.no(format('select public.agent_claude_approve(%L)', jsonb_build_object('redirect', x, 'challenge', CH, 'print', CD))) like 'That didn''t come from Claude%'); end loop;
  perform pg_temp.ck('short challenge', pg_temp.no(format('select public.agent_claude_approve(%L)', jsonb_build_object('redirect', RD, 'challenge', 'x', 'print', CD))) like 'That link is not complete%');
  perform public.agent_claude_approve(jsonb_build_object('redirect', RD, 'challenge', CH, 'print', CD));
  perform pg_temp.ck('not on before the swap', not (public.agent_claude_state()->>'on')::boolean);
  -- 2. the code: once, with the right challenge and redirect
  perform pg_temp.ck('unknown code', public.claude_pass_swap(repeat('0', 64), CH, RD, P, RN)->>'error' = 'invalid_grant');
  perform pg_temp.ck('swap', (public.claude_pass_swap(CD, CH, RD, P, RN)->>'ok')::boolean);
  perform pg_temp.ck('on', (public.agent_claude_state()->>'on')::boolean);
  perform pg_temp.ck('is_agent is Tim', public.is_agent());

  -- 3. made-up people and homes, made by Tim
  r := public.agent_lead_create('{"kind":"seller","address":"14 Rbtc Sample Street, Mosgiel, Dunedin","name":"Pat Rbtcexample","phone":"021 555 0101","email":"pat.rbtc@example.com"}'); lead1 := (r->>'id')::uuid; who1 := (r->'person'->>'contact_id')::uuid; home1 := (r->>'property_id')::uuid;
  r := public.agent_lead_create('{"kind":"buyer","place":"Rbtc Bay","name":"Kim Rbtcexample"}'); lead2 := (r->>'id')::uuid; who2 := (r->'person'->>'contact_id')::uuid;
  perform pg_temp.ck('the split create still works for Tim', lead1 is not null and who1 is not null and home1 is not null and lead2 is not null);
  perform pg_temp.ck('and says who made it', (select created_by from public.leads where id = lead1) = ag);

  -- 4. finding and reading
  r := pg_temp.go('find', '{"words":"pat rbtcexample"}'); perform pg_temp.ck('find by name ' || r::text, r->'ok'->'found'->0->>'ref' = 'lead:' || lead1 and jsonb_array_length(r->'ok'->'found') = 1);
  perform pg_temp.ck('who writes is Claude, and is_agent says no', auth.jwt()->>'email' = 'Claude' and not public.is_agent());
  r := pg_temp.go('find', '{"words":"rbtc sample"}'); perform pg_temp.ck('find by street ' || r::text, r->'ok'->'found' @> jsonb_build_array(jsonb_build_object('ref', 'lead:' || lead1), jsonb_build_object('ref', 'home:' || home1)));
  r := pg_temp.go('find', '{"words":"+64 21 555 0101"}'); perform pg_temp.ck('find by number ' || r::text, r->'ok'->'found'->0->>'ref' = 'lead:' || lead1);
  r := pg_temp.go('find', '{"words":"rbtcexample"}'); perform pg_temp.ck('two who match are both there', jsonb_array_length(r->'ok'->'found') = 2);
  perform pg_temp.ck('find shows no phone or email', r::text !~ '555|@');
  perform pg_temp.ck('find nothing', pg_temp.go('find', '{"words":"x"}')->>'error' = 'refused');
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || lead1)); perform pg_temp.ck('basics ' || r::text, r->'ok'->'phones' = '["021 555 0101"]' and r->'ok'->'emails' = '["pat.rbtc@example.com"]' and r->'ok'->>'address' like '14 Rbtc%');
  perform pg_temp.ck('a person is not read', pg_temp.go('read_lead', jsonb_build_object('lead', 'person:' || who1))->>'error' = 'refused');
  update public.leads set became_file_at = now() where id = lead2;
  perform pg_temp.ck('a file''s lead is not read', pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || lead2))->>'error' = 'refused');
  perform pg_temp.ck('nor found as a lead', pg_temp.go('find', '{"words":"kim rbtcexample"}')->'ok'->'found'->0->>'what' = 'person');
  update public.leads set became_file_at = null where id = lead2;

  -- 5. a note: in at once, said twice is one, shows on the lead, the person and the home, and undoes
  r := pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('lead:' || lead1), 'words', 'Roof redone in 2019')); f := (r->'ok'->>'id')::uuid;
  perform pg_temp.ck('note in ' || r::text, r->'ok'->>'state' = 'in' and jsonb_array_length(r->'ok'->'about') = 3);
  r2 := pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('lead:' || lead1), 'words', 'Roof redone in 2019')); perform pg_temp.ck('said twice is one', (r2->'ok'->>'id')::uuid = f and (r2->'ok'->>'already')::boolean);
  perform pg_temp.ck('the last note is read back', pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || lead1))->'ok'->>'last_note' = 'Roof redone in 2019');
  perform pg_temp.tim('aal2', uid, ag);
  perform pg_temp.ck('note on all three', jsonb_array_length(public.agent_claude_about('lead', lead1)) = 1 and jsonb_array_length(public.agent_claude_about('person', who1)) = 1 and jsonb_array_length(public.agent_claude_about('property', home1)) = 1 and jsonb_array_length(public.agent_claude_about('person', who2)) = 0);
  perform pg_temp.ck('note on Home', public.agent_claude_home()->'today'->0->>'id' = f::text);
  perform public.agent_claude_undo(f); perform pg_temp.ck('note undone', jsonb_array_length(public.agent_claude_about('lead', lead1)) = 0 and public.agent_claude_home()->'today'->0->>'state' = 'undone');
  perform public.agent_claude_undo(f, true); perform pg_temp.ck('note put back', jsonb_array_length(public.agent_claude_about('lead', lead1)) = 1);

  -- 6. a number and an email
  r := pg_temp.go('add_contact', jsonb_build_object('who', 'lead:' || lead1, 'how', 'phone', 'value', '027 555 0199')); f := (r->'ok'->>'id')::uuid; m := (r->'ok'->'made'->>'method')::uuid;
  perform pg_temp.ck('number added, the old one main ' || r::text, (select not is_primary and got = 'given' from public.crm_contact_methods where id = m) and (select count(*) from public.crm_contact_methods where contact_id = who1 and kind = 'mobile') = 2);
  perform pg_temp.ck('its line in the history is Claude''s', (select by from public.crm_contact_changes where target = m) = 'Claude');
  perform pg_temp.ck('there already', pg_temp.go('add_contact', jsonb_build_object('who', 'lead:' || lead1, 'how', 'phone', 'value', '+64 21 555 0101'))->>'words' = 'That is already on their record');
  perform pg_temp.ck('not a number', pg_temp.go('add_contact', jsonb_build_object('who', 'lead:' || lead1, 'how', 'phone', 'value', 'ring the office'))->>'error' = 'refused');
  r := pg_temp.go('undo', '{}'); perform pg_temp.ck('undo that ' || r::text, (r->'ok'->>'id')::uuid = f and not exists (select 1 from public.crm_contact_methods where id = m));
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_undo(f, true); perform pg_temp.ck('number put back', (select count(*) from public.crm_contact_methods where contact_id = who1 and kind = 'mobile') = 2);
  r := pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || who1, 'how', 'email', 'value', 'New.Rbtc@Example.com')); perform pg_temp.ck('an email is found, never given', (select got from public.crm_contact_methods where contact_id = who1 and value_norm = 'new.rbtc@example.com') = 'found');
  perform pg_temp.ck('someone else''s email', pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || who2, 'how', 'email', 'value', 'pat.rbtc@example.com'))->>'words' = 'That email is already on someone else''s record. Tim can sort that out on the portal');

  -- 7. a next step: one at a time; a second waits for him
  x := to_char((now() at time zone 'Pacific/Auckland')::date + 20, 'YYYY-MM-DD');
  r := pg_temp.go('add_step', jsonb_build_object('who', 'person:' || who1, 'words', 'Ring about a visit', 'due_on', x)); f := (r->'ok'->>'id')::uuid;
  perform pg_temp.ck('step in ' || r::text, r->'ok'->>'kind' = 'step' and (select title from public.crm_tasks where lead_id = lead1 and done_at is null) = 'Ring about a visit');
  perform pg_temp.ck('due', jsonb_array_length(pg_temp.go('due', '{"days":"30"}')->'ok'->'due') >= 1 and not pg_temp.go('due', '{"days":"3"}')::text like '%Ring about a visit%');
  r2 := pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || lead1, 'words', 'Send the letter', 'due_on', x)); perform pg_temp.ck('a second waits ' || r2::text, r2->'ok'->>'kind' = 'ask' and r2->'ok'->>'state' = 'waiting' and (select title from public.crm_tasks where lead_id = lead1 and done_at is null) = 'Ring about a visit');
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_yes((r2->'ok'->>'id')::uuid); perform pg_temp.ck('his yes changes it', (select title from public.crm_tasks where lead_id = lead1 and done_at is null) = 'Send the letter');
  perform pg_temp.ck('a step changed since stays', pg_temp.no(format('select public.agent_claude_undo(%L)', f)) like 'That step was changed since%');
  perform pg_temp.ck('a day gone', pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || lead2, 'words', 'x', 'due_on', '2020-01-01'))->>'error' = 'refused');
  r := pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || lead2, 'words', 'Send homes', 'due_on', x)); r2 := pg_temp.go('undo', jsonb_build_object('id', r->'ok'->>'id')); perform pg_temp.ck('step undone', not exists (select 1 from public.crm_tasks where lead_id = lead2));
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_undo((r->'ok'->>'id')::uuid, true); perform pg_temp.ck('step put back', (select count(*) from public.crm_tasks where lead_id = lead2 and done_at is null) = 1);

  -- 8. a new lead: asks before a double, never guesses, undoes and comes back
  select count(*) into c0 from public.leads;
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"pat  RBTCexample","address":"9 Rbtc Other Road, Mosgiel, Dunedin"}'); perform pg_temp.ck('asks about the same name ' || r::text, r->'ok'->'could_be'->0->>'ref' = 'person:' || who1 and r->'ok' ? 'ask');
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Alex Rbtc","phone":"+64215550101","address":"9 Rbtc Other Road, Mosgiel, Dunedin"}'); perform pg_temp.ck('asks about the same number', r->'ok'->'could_be'->0->>'same' = 'phone');
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Alex Rbtc","address":"14 Rbtc Sample St, Mosgiel, Dunedin"}'); perform pg_temp.ck('asks about the same home ' || r::text, r->'ok'->'could_be'->0->>'ref' = 'home:' || home1);
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Alex Rbtc","address":"14 Rbtc Sample Street, Mosgiel, Dunedin"}'); perform pg_temp.ck('a home with an open lead ' || r::text, r->>'words' like 'There is already an open lead%');
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Alex Rbtc","new_person":"true","email":"pat.rbtc@example.com","address":"9 Rbtc Other Road, Mosgiel, Dunedin"}'); perform pg_temp.ck('a new person can''t take an email', r->>'words' like 'That email is already%');
  select count(*) into c1 from public.leads; perform pg_temp.ck('nothing made while asking', c0 = c1);
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Alex Rbtc","phone":"021 555 0777","email":"alex.rbtc@example.com","address":"9 Rbtc Other Road, Mosgiel, Dunedin","how_met":"Met at the school fair","notes":"Might sell in winter"}'); f := (r->'ok'->>'id')::uuid; v := (r->'ok'->'made'->>'lead')::uuid;
  perform pg_temp.ck('new lead ' || r::text, (select status = 'open' and came_from = 'Met at the school fair' and notes = 'Might sell in winter' and created_by = 'Claude' from public.leads where id = v) and (r->'ok'->'made'->>'person_made')::boolean);
  perform pg_temp.ck('its email is found', (select got from public.crm_contact_methods where value_norm = 'alex.rbtc@example.com') = 'found');
  r2 := pg_temp.go('undo', '{}'); perform pg_temp.ck('lead undone, the person with it ' || r2::text, (select status from public.leads where id = v) = 'closed' and (select archived_by from public.crm_contacts where id = (r->'ok'->'made'->>'person')::uuid) = 'Claude');
  perform pg_temp.tim('aal2', uid, ag); r2 := public.agent_claude_undo(f, true); perform pg_temp.ck('lead put back', (select status from public.leads where id = v) = 'open' and (select archived_at is null from public.crm_contacts where id = (r->'ok'->'made'->>'person')::uuid));
  r := pg_temp.go('new_lead', jsonb_build_object('kind', 'buyer', 'person', 'person:' || who1, 'address', 'Rbtc Valley', 'phone', '021 555 0333')); perform pg_temp.ck('a goal for someone known, their number left alone ' || r::text, r->'ok' ? 'not_added' and not (r->'ok'->'made'->>'person_made')::boolean);
  r2 := pg_temp.go('undo', '{}'); perform pg_temp.ck('undone, and someone known is never archived', (select archived_at is null from public.crm_contacts where id = who1) and (select status from public.leads where id = (r->'ok'->'made'->>'lead')::uuid) = 'closed');

  -- 9. a call: a draft, nothing in the Diary until he keeps it
  select count(*) into c0 from public.crm_communications;
  r := pg_temp.go('log_entry', jsonb_build_object('about', jsonb_build_array('lead:' || lead1), 'how', 'call', 'words', 'Wants to be closer to family', 'next_step', 'Ring in autumn', 'next_step_due', x)); f := (r->'ok'->>'id')::uuid;
  select count(*) into c1 from public.crm_communications; perform pg_temp.ck('a draft only', c0 = c1 and r->'ok'->>'state' = 'waiting');
  perform pg_temp.ck('Claude can''t say yes', pg_temp.no(format('select public.agent_claude_yes(%L)', f)) = 'Agent only' and pg_temp.go('yes', jsonb_build_object('id', f))->>'error' = 'refused');
  perform pg_temp.tim('aal1', uid, ag); perform pg_temp.ck('nor Tim without the code', pg_temp.no(format('select public.agent_claude_yes(%L)', f)) = 'Agent only');
  perform pg_temp.tim('aal2', uid, ag); r2 := public.agent_claude_yes(f, '{"words":"Wants to be closer to family, he said"}');
  perform pg_temp.ck('locked, in his words ' || r2::text, (select summary = 'Wants to be closer to family, he said' and channel = 'call' and day_only from public.crm_communications where client_key = f::text) and (select count(*) from public.crm_communication_links where communication_id = (r2->'made'->>'entry')::uuid) = 2);
  perform public.agent_claude_yes(f); perform pg_temp.ck('locked once', (select count(*) from public.crm_communications where client_key = f::text) = 1);
  perform pg_temp.ck('a locked entry has no undo', pg_temp.no(format('select public.agent_claude_undo(%L)', f)) like 'That one is settled%');

  -- 10. what needs his yes
  r := pg_temp.go('ask_tim', jsonb_build_object('what', 'remove_contact', 'who', 'person:' || who1, 'value', '021 5550101')); f := (r->'ok'->>'id')::uuid;
  perform pg_temp.ck('removal waits ' || r::text, r->'ok'->>'words' = 'Remove 021 555 0101 from Pat Rbtcexample?' and exists (select 1 from public.crm_contact_methods where contact_id = who1 and value = '021 555 0101'));
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_yes(f); perform pg_temp.ck('his yes removes it', not exists (select 1 from public.crm_contact_methods where contact_id = who1 and value = '021 555 0101'));
  r := pg_temp.go('ask_tim', jsonb_build_object('what', 'change_contact', 'who', 'person:' || who1, 'value', '027 555 0199', 'new_value', '027 555 0200')); perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_yes((r->'ok'->>'id')::uuid); perform pg_temp.ck('his yes changes it', exists (select 1 from public.crm_contact_methods where contact_id = who1 and value = '027 555 0200'));
  r := pg_temp.go('ask_tim', jsonb_build_object('what', 'message', 'who', 'person:' || who1, 'how', 'text', 'words', 'See you Friday')); perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_no((r->'ok'->>'id')::uuid); perform pg_temp.ck('a no', (select state from public.claude_filings where id = (r->'ok'->>'id')::uuid) = 'no');
  update public.crm_contacts set status = 'do_not_contact' where id = who2; perform pg_temp.ck('no message to do not contact', pg_temp.go('ask_tim', jsonb_build_object('what', 'message', 'who', 'person:' || who2, 'how', 'text', 'words', 'Hi'))->>'error' = 'refused');
  perform pg_temp.ck('and read_lead says so', (pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || lead2))->'ok'->>'do_not_contact')::boolean);

  -- 11. what isn't there, and what is off limits
  foreach x in array array['delete', 'sign', 'send', 'sql', '', 'agent_diary_add'] loop perform pg_temp.ck('no such thing: ' || x, pg_temp.go(x, '{}')->>'error' = 'refused'); end loop;
  perform pg_temp.ck('a made-up ref', pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('offer:' || gen_random_uuid()), 'words', 'x'))->>'error' = 'refused' and pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('lead:' || gen_random_uuid()), 'words', 'x'))->>'error' = 'refused');
  r := pg_temp.go('photo_link', jsonb_build_object('home', 'lead:' || lead1)); perform pg_temp.ck('photo link', r->'ok'->>'home' = home1::text);
  perform pg_temp.ck('no home, no link', pg_temp.go('photo_link', jsonb_build_object('home', 'lead:' || lead2))->>'error' = 'refused');

  -- 12. joined records: what was filed follows
  perform pg_temp.tim('aal2', uid, ag);
  r := public.agent_lead_create('{"kind":"buyer","place":"Rbtc Hill","name":"Sam Rbtcjoin","phone":"021 555 0441"}'); v := (r->'person'->>'contact_id')::uuid; r2 := public.agent_lead_create('{"kind":"buyer","place":"Rbtc Dale","name":"Sam Rbtcjoin","phone":"021 555 0441"}'); hm2 := (r2->'person'->>'contact_id')::uuid;
  perform pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('person:' || hm2), 'words', 'Has a dog'));
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_person_double_join(v, hm2, public.agent_double_get('person', v, hm2)->>'seen');
  perform pg_temp.ck('people joined ' || left(r::text, 300), r->>'state' = 'joined');
  perform pg_temp.ck('the note follows', public.agent_claude_about('person', v)->0->>'words' = 'Has a dog' and public.agent_claude_about('person', v)->0->'about'->0->>'id' = v::text);

  -- 12b. LockedOn's do-not-contact marks count for what Claude adds, as they do for Tim's adds
  create function pg_temp.st(p uuid) returns text language sql as $q$ select c.status || ' ' || c.marketing_consent || ' ' || (select count(*) from public.crm_contact_methods m where m.contact_id = c.id and m.opted_out_at is null) from public.crm_contacts c where c.id = p $q$;
  perform pg_temp.tim('aal2', uid, ag); r := jsonb_build_object('said_at', now(), 'words', '{"rb gone":"out"}'::jsonb, 'rows', '[{"n":1,"id":"RBTC1","status":"Rb gone","address":"71 Rbtc Marked Road, Rbvale","name":"Noa Rbtcmarked","phone":"021 000 7711","client_id":"RBTCC1","dnc":"Yes"},{"n":2,"id":"RBTC2","status":"Rb gone","address":"72 Rbtc Marked Road, Rbvale","name":"Lou Rbtcmarkedtwo","email":"lou.rbtc@example.com","client_id":"RBTCC2","dnc":"Yes"}]'::jsonb);
  perform public.agent_lockedon_import(r || jsonb_build_object('mark', public.agent_lockedon_check(r)->>'mark')); update public.crm_contacts set archived_at = now(), archived_by = null where display_name like '% Rbtcmarked%';   -- only the file's own marks are left to tell
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Noa Rbtcmarked","phone":"0210007711","address":"73 Rbtc Marked Road, Rbvale","new_person":"true"}'); v := (r->'ok'->'made'->>'person')::uuid;
  perform pg_temp.ck('a new lead LockedOn marks is do not contact ' || r::text || pg_temp.st(v), pg_temp.st(v) = 'do_not_contact opted_out 0' and (r->'ok'->>'do_not_contact')::boolean);
  perform pg_temp.ck('due and read_lead say so, and give no number', pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r->'ok'->'made'->>'lead')))->'ok' @> '{"do_not_contact":true,"left_out":"1 number or email they asked not to be contacted on"}' and not pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r->'ok'->'made'->>'lead')))->'ok' ? 'phones');
  r := pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || v, 'how', 'phone', 'value', '021 000 7712')); perform pg_temp.ck('a number added to someone marked is off too ' || r::text, r ? 'ok' and pg_temp.st(v) = 'do_not_contact opted_out 0' and (r->'ok'->>'do_not_contact')::boolean);
  perform pg_temp.ck('no message to them', pg_temp.go('ask_tim', jsonb_build_object('what', 'message', 'who', 'person:' || v, 'how', 'text', 'words', 'Hi'))->>'words' like 'They are marked do not contact%');
  r := pg_temp.go('new_lead', '{"kind":"buyer","name":"Lou Rbtcmarkedtwo","address":"Rbtc Bay","new_person":"true"}'); v := (r->'ok'->'made'->>'person')::uuid; perform pg_temp.ck('a name alone is not marked ' || pg_temp.st(v), pg_temp.st(v) = 'active unknown 0' and not r->'ok' ? 'do_not_contact');
  r := pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || v, 'how', 'email', 'value', 'lou.rbtc@example.com')); perform pg_temp.ck('their marked email is what tells ' || pg_temp.st(v), pg_temp.st(v) = 'do_not_contact opted_out 0');
  f := (r->'ok'->>'id')::uuid; r := pg_temp.go('undo', jsonb_build_object('id', f)); perform pg_temp.ck('and it still undoes ' || r::text, r->'ok'->>'state' = 'undone' and not exists (select 1 from public.crm_contact_methods where contact_id = v));
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_undo(f, true); perform pg_temp.ck('put back, it is off again', pg_temp.st(v) = 'do_not_contact opted_out 0' and exists (select 1 from public.crm_contact_methods where contact_id = v));

  -- 12c. Undo of a lead never throws away what came after it
  h := 'kind":"seller","how_met":"Rbtc fair","notes":"First words","phone":"021 555 08'; i := 10;
  foreach x in array array['step', 'phone', 'notes', 'name', 'note', 'closed', 'nothing'] loop
    i := i + 1; r := pg_temp.go('new_lead', format('{"%s%s","name":"%s Rbtcundo","address":"%s Rbtc Undo Road, Rbvale"}', h, i, initcap(x) || 'o', i)::jsonb); f := (r->'ok'->>'id')::uuid; v := (r->'ok'->'made'->>'lead')::uuid; m := (r->'ok'->'made'->>'person')::uuid;
    perform pg_temp.tim('aal2', uid, ag);
    case x when 'step' then perform public.agent_lead_step(v, jsonb_build_object('title', 'Rbtc ring', 'due_on', (now() + interval '9 days')::date));
      when 'phone' then perform public.agent_contact_method(m, '{"kind":"phone","value":"021 555 0999","got":"given"}'); when 'notes' then update public.leads set notes = 'His own words' where id = v; when 'name' then perform public.agent_contact_save(m, '{"name":"Rbtc Othername"}');
      when 'closed' then perform public.agent_lead_close(v, 'other', ''); when 'note' then r2 := pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('lead:' || v), 'words', 'Later note')); else null; end case;
    perform pg_temp.tim('aal2', uid, ag);
    if x = 'nothing' then
      perform public.agent_claude_undo(f); perform pg_temp.ck('undo with nothing newer', (select status from public.leads where id = v) = 'closed' and (select archived_at is not null from public.crm_contacts where id = m) and not exists (select 1 from public.crm_property_links where contact_id = m and is_current));
      perform public.agent_claude_undo(f, true); perform pg_temp.ck('back, and theirs again', (select status from public.leads where id = v) = 'open' and exists (select 1 from public.crm_property_links where contact_id = m and is_current and role = 'owner'));
      perform public.agent_claude_undo(f); perform pg_temp.ck('undone a second time', (select status from public.leads where id = v) = 'closed');
      update public.crm_contacts set notes = 'Tim wrote here' where id = m; perform public.agent_claude_undo(f, true); perform pg_temp.ck('changed while it was away: stays after that', pg_temp.no(format('select public.agent_claude_undo(%L)', f)) like 'Something was added or changed%');
    else perform pg_temp.ck('newer work keeps the lead: ' || x || ' ' || pg_temp.no(format('select public.agent_claude_undo(%L)', f)), pg_temp.no(format('select public.agent_claude_undo(%L)', f)) ~ '^(Something was added or changed|More was filed|That lead is closed already)' and (select archived_at is null from public.crm_contacts where id = m) and pg_temp.go('undo', jsonb_build_object('id', f))->>'error' = 'refused'); end if;
  end loop;
  -- for someone known: a contact, and one who isn't. Only what the lead made goes
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"seller","address":"31 Rbtc Known Road, Rbvale","name":"Ngaio Rbtcknown"}'); who2 := (r->'person'->>'contact_id')::uuid; update public.crm_contacts set relationship = 'contact', contact_since = now() - interval '40 days' where id = who2;
  r := pg_temp.go('new_lead', jsonb_build_object('kind', 'seller', 'person', 'person:' || who2, 'address', '32 Rbtc Known Road, Rbvale')); v := (r->'ok'->'made'->>'lead')::uuid; perform pg_temp.ck('a contact''s lead is connected at once', (select connected_at is not null from public.leads where id = v));
  r2 := pg_temp.go('undo', '{}'); perform pg_temp.ck('and still undoes ' || r2::text, (select status from public.leads where id = v) = 'closed' and (select archived_at is null from public.crm_contacts where id = who2) and (select count(*) from public.crm_property_links where contact_id = who2 and is_current) = 1);
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_undo((r->'ok'->>'id')::uuid, true); perform pg_temp.ck('and comes back, the home with it', (select status from public.leads where id = v) = 'open' and (select count(*) from public.crm_property_links where contact_id = who2 and is_current) = 2);

  -- 12d. "undo that" twice takes back one thing
  r := pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('person:' || who2), 'words', 'Older one')); f := (r->'ok'->>'id')::uuid; r := pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('person:' || who2), 'words', 'Newer one'));
  r2 := pg_temp.go('undo', '{}'); r2 := pg_temp.go('undo', '{}'); perform pg_temp.ck('undo sent twice ' || r2::text, (r2->'ok'->>'already')::boolean and r2->'ok'->>'words' = 'Newer one' and r2->'ok'->'before_it'->>'id' = f::text and (select state from public.claude_filings where id = f) = 'in');
  r := pg_temp.go('ask_tim', jsonb_build_object('what', 'other', 'who', 'person:' || who2, 'words', 'Rbtc one to settle')); perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_no((r->'ok'->>'id')::uuid);
  r2 := pg_temp.go('undo', '{}'); perform pg_temp.ck('the last one settled: the older is left alone ' || r2::text, r2->>'words' like 'Tim has already settled%' and strpos(r2->>'words', f::text) > 0 and (select state from public.claude_filings where id = f) = 'in');
  perform pg_temp.ck('nothing named', pg_temp.go(null, '{}')->>'error' = 'refused');

  -- 12e. his yes is for what he was shown
  perform pg_temp.tim('aal2', uid, ag); m := (public.agent_contact_method(who2, '{"kind":"phone","value":"021 555 0661","got":"given"}')->>'id')::uuid;
  foreach x in array array['remove_contact', 'change_contact'] loop
    r := pg_temp.go('ask_tim', jsonb_build_object('what', x, 'who', 'person:' || who2, 'value', (select value from public.crm_contact_methods where id = m), 'new_value', '021 555 0662')); perform pg_temp.tim('aal2', uid, ag);
    perform public.agent_contact_method(who2, jsonb_build_object('edit', jsonb_build_object('id', m, 'value', case x when 'remove_contact' then '021 555 0663' else '021 555 0664' end)));
    h := pg_temp.no(format('select public.agent_claude_yes(%L)', r->'ok'->>'id')); perform pg_temp.ck(x || ' after it changed ' || h, h like 'That number or email was changed or removed%' and (select value from public.crm_contact_methods where id = m) in ('021 555 0663', '021 555 0664'));
  end loop;
  foreach x in array array['0800 and give them', 'ring@example.com', '021 555 0662 (and delete the rest?)'] loop perform pg_temp.ck('a new number has to be one: ' || x, pg_temp.go('ask_tim', jsonb_build_object('what', 'change_contact', 'who', 'person:' || who2, 'value', '021 555 0664', 'new_value', x))->>'words' = 'That does not look like a phone number'); end loop;
  x := to_char((now() at time zone 'Pacific/Auckland')::date + 20, 'YYYY-MM-DD'); perform pg_temp.tim('aal2', uid, ag); perform public.agent_lead_step(v, jsonb_build_object('title', 'Rbtc first', 'due_on', x));
  r := pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || v, 'words', 'Rbtc second', 'due_on', x)); perform pg_temp.ck('it says what it would replace', r->'ok'->'detail'->'was'->>'title' = 'Rbtc first');
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_lead_step(v, jsonb_build_object('title', 'Rbtc his own', 'due_on', x)); h := pg_temp.no(format('select public.agent_claude_yes(%L)', r->'ok'->>'id'));
  perform pg_temp.ck('a step he changed since stays ' || h, h like 'The next step on that lead was changed%' and (select title from public.crm_tasks where lead_id = v and done_at is null) = 'Rbtc his own');

  -- 12f. who it could be: nicknames, a first name alone, and someone archived
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"buyer","place":"Rbtc Bay","name":"Patrick Rbtclike"}'); v := (r->'person'->>'contact_id')::uuid;
  r := pg_temp.go('new_lead', '{"kind":"buyer","name":"Pat Rbtclike"}'); perform pg_temp.ck('a name like it ' || r::text, r->'ok'->'could_be' @> jsonb_build_array(jsonb_build_object('ref', 'person:' || v, 'same', 'a name like it')));
  r := pg_temp.go('new_lead', '{"kind":"buyer","name":"Patrick"}'); perform pg_temp.ck('a first name alone', r->'ok'->'could_be' @> jsonb_build_array(jsonb_build_object('ref', 'person:' || v)));
  perform pg_temp.ck('another surname is another person', pg_temp.go('new_lead', '{"kind":"buyer","name":"Patrick Rbtcsomebodyelse"}')->'ok'->>'kind' = 'lead');
  update public.leads set status = 'closed', closed_at = now(), closed_reason = 'other' where contact_id = v; update public.crm_contacts set archived_at = now(), archived_by = ag, status = 'do_not_contact' where id = v;
  r := pg_temp.go('new_lead', '{"kind":"buyer","name":"Patrick Rbtclike"}'); perform pg_temp.ck('someone archived is asked about ' || r::text, r->'ok'->'could_be' @> '[{"archived":true,"do_not_contact":true,"same":"name"}]' and not (r->'ok'->'could_be'->0) ? 'ref');
  -- someone who isn't a lead (Tim's limit, a lead's basics): only their name, never by street, and their home only when two share a name
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"seller","address":"71 Rbtc Quiet Lane, Rbvale","name":"Noa Rbtcquiet","phone":"021 555 0711","email":"noa.rbtc@example.com"}'); v := (r->'person'->>'contact_id')::uuid; m := (r->>'property_id')::uuid; perform public.agent_lead_close((r->>'id')::uuid, 'other', '');
  r := pg_temp.go('find', '{"words":"noa rbtcquiet"}'); perform pg_temp.ck('not a lead: the name and nothing more ' || r::text, r->'ok'->'found' = jsonb_build_array(jsonb_build_object('ref', 'person:' || v, 'what', 'person', 'name', 'Noa Rbtcquiet')));
  r := pg_temp.go('find', '{"words":"021 555 0711"}'); perform pg_temp.ck('nor by their number ' || r::text, r->'ok'->'found' = jsonb_build_array(jsonb_build_object('ref', 'person:' || v, 'what', 'person', 'name', 'Noa Rbtcquiet')));
  r := pg_temp.go('find', '{"words":"71 rbtc quiet lane"}'); perform pg_temp.ck('a street gives the home, not who lives there ' || r::text, r->'ok'->'found' = jsonb_build_array(jsonb_build_object('ref', 'home:' || m, 'what', 'home', 'place', '71 Rbtc Quiet Lane, Rbvale')));
  perform pg_temp.ck('nor name and street together', pg_temp.go('find', '{"words":"noa quiet lane"}')->'ok'->'found' = '[]');
  r := pg_temp.go('new_lead', '{"kind":"buyer","name":"Noa Rbtcquiet"}'); perform pg_temp.ck('could it be them: the name only ' || r::text, r->'ok'->'could_be' = jsonb_build_array(jsonb_build_object('ref', 'person:' || v, 'name', 'Noa Rbtcquiet', 'same', 'name')));
  r := pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('home:' || m), 'words', 'Rbtc gate is stiff')); perform pg_temp.ck('a note on the home doesn''t say who lives there ' || r::text, r::text !~ 'Noa');
  r := pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('person:' || v), 'words', 'Rbtc likes tea')); perform pg_temp.ck('nor a note on them where they live ' || r::text, r->'ok'->>'state' = 'in' and r::text !~ '(Quiet Lane|555|@)');
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"seller","address":"72 Rbtc Quiet Lane, Rbvale","name":"Noa Rbtcquiet","new_person":true}'); perform public.agent_lead_close((r->>'id')::uuid, 'other', '');
  perform pg_temp.ck('two of one name, made as two', (r->'person'->>'contact_id')::uuid <> v);
  r := pg_temp.go('find', '{"words":"noa rbtcquiet"}'); perform pg_temp.ck('two of one name: their homes tell him which ' || r::text, (select array_agg(q->>'place' order by q->>'place') from jsonb_array_elements(r->'ok'->'found') q) = array['71 Rbtc Quiet Lane, Rbvale', '72 Rbtc Quiet Lane, Rbvale']);
  r := pg_temp.go('new_lead', '{"kind":"buyer","name":"Noa Rbtcquiet"}'); perform pg_temp.ck('and when a new lead asks ' || r::text, (select array_agg(q->>'place' order by q->>'place') from jsonb_array_elements(r->'ok'->'could_be') q) = array['71 Rbtc Quiet Lane, Rbvale', '72 Rbtc Quiet Lane, Rbvale']);
  -- a lead Claude starts on somebody already there doesn't open what was kept before it
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"seller","address":"81 Rbtc Held Lane, Rbvale","name":"Ola Rbtcheld","phone":"021 555 0811","email":"ola.rbtc@example.com"}'); v := (r->'person'->>'contact_id')::uuid; perform public.agent_lead_close((r->>'id')::uuid, 'other', '');
  update public.leads set created_at = created_at - interval '1 day' where contact_id = v; update public.crm_contact_methods set created_at = created_at - interval '1 day' where contact_id = v;
  insert into public.property_notes (prop_key, body, created_by, created_at) values (public.sales_prop_key('81 Rbtc Held Lane, Rbvale'), 'Rbtc old gossip', ag, now() - interval '1 day');
  r2 := pg_temp.go('new_lead', jsonb_build_object('kind', 'seller', 'address', '81 Rbtc Held Lane, Rbvale', 'person', 'person:' || v)); m := (r2->'ok'->'made'->>'lead')::uuid;
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || m)); perform pg_temp.ck('Claude''s lead on somebody there: no phone, email or old note ' || r::text, r->'ok'->>'name' = 'Ola Rbtcheld' and r::text !~ '(555|@|gossip)' and r->'ok' ? 'on_the_portal');
  perform pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || m, 'words', 'Rbtc ring them', 'due_on', x)); r := pg_temp.go('due', '{"days":"99"}'); perform pg_temp.ck('nor in what is due ' || r::text, (select not q ? 'phone' from jsonb_array_elements(r->'ok'->'due') q where q->>'ref' = 'lead:' || m));
  perform pg_temp.go('add_contact', jsonb_build_object('who', 'lead:' || m, 'how', 'phone', 'value', '021 555 0812')); r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || m)); perform pg_temp.ck('a number added since is read ' || r::text, r->'ok'->'phones' = '["021 555 0812"]' and not r->'ok' ? 'emails');
  perform pg_temp.tim('aal2', uid, ag); r2 := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Rbtc Bay', 'contact_id', v));
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || m)); perform pg_temp.ck('once Tim has a lead of his own for them, their basics are read, not the old note ' || r::text, jsonb_array_length(r->'ok'->'phones') = 2 and r->'ok'->'emails' = '["ola.rbtc@example.com"]' and r::text !~ 'gossip');
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r2->>'id'))); perform pg_temp.ck('and from his own lead ' || r::text, r->'ok'->'emails' = '["ola.rbtc@example.com"]');
  -- a second person of the same name, made by Claude, tells nobody where the first one lives
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"seller","address":"82 Rbtc Held Lane, Rbvale","name":"Una Rbtctwin"}'); v := (r->'person'->>'contact_id')::uuid; perform public.agent_lead_close((r->>'id')::uuid, 'other', '');
  h := '{"kind":"buyer","name":"Una Rbtctwin","address":"Rbtc Bay","new_person":"true"}'; perform pg_temp.go('new_lead', h::jsonb); r := pg_temp.go('new_lead', h::jsonb); perform pg_temp.ck('a second Una is made ' || r::text, (r->'ok'->'made'->>'person_made')::boolean);
  r := pg_temp.go('find', '{"words":"una rbtctwin"}'); perform pg_temp.ck('and the first one''s home is not told ' || r::text, jsonb_array_length(r->'ok'->'found') = 2 and r::text !~ 'Held Lane');
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Una Rbtctwin","address":"99 Rbtc Held Lane, Rbvale"}'); perform pg_temp.ck('nor when a new lead asks ' || r::text, jsonb_array_length(r->'ok'->'could_be') = 2 and r::text !~ '82 Rbtc');
  -- no name, or an email where the name should be
  insert into public.crm_contacts (display_name) values ('kai.rbtczed@example.com') returning id into v; insert into public.crm_contact_methods (contact_id, kind, value, value_norm) values (v, 'mobile', '021 555 0899', public.crm_norm_value('mobile', '021 555 0899'));
  r := pg_temp.go('find', '{"words":"kai.rbtczed"}'); perform pg_temp.ck('an email for a name isn''t found by it ' || r::text, r->'ok'->'found' = '[]');
  r := pg_temp.go('find', '{"words":"021 555 0899"}'); perform pg_temp.ck('nor told ' || r::text, r->'ok'->'found'->0->>'name' = 'Name not known' and r::text !~ '@');
  insert into public.crm_contacts (display_name) values ('') returning id into m; insert into public.crm_property_links (contact_id, property_id, role, is_current) values (m, home1, 'owner', true);
  r := pg_temp.go('find', '{"words":"name not known"}'); perform pg_temp.ck('nobody''s home by having no name ' || r::text, not exists (select 1 from jsonb_array_elements(r->'ok'->'found') q where q->>'what' = 'person' and q ? 'place'));
  perform pg_temp.ck('a number is whole without its 0 or 64', pg_temp.go('find', '{"words":"6450899"}')->'ok'->'found' = '[]' and pg_temp.go('find', '{"words":"0 550899"}')->'ok'->'found' = '[]' and pg_temp.go('find', '{"words":"+64 21 555 0899"}')->'ok'->'found'->0->>'ref' = 'person:' || v);
  -- a lead whose home became a file is no longer a way in
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"seller","address":"83 Rbtc Held Lane, Rbvale","name":"Ivy Rbtcfile"}'); update public.leads set became_file_at = now() where id = (r->>'id')::uuid;
  perform pg_temp.ck('a file''s lead takes nothing', pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('lead:' || (r->>'id')), 'words', 'Rbtc'))->>'words' like 'That lead is closed, or%' and pg_temp.go('photo_link', jsonb_build_object('home', 'lead:' || (r->>'id')))->>'words' like 'That lead is closed, or%');
  -- a number for a name isn't told when their email is given to somebody else, nor found bit by bit
  insert into public.crm_contacts (display_name, legal_name) values ('021 555 0877', '021 555 0877') returning id into v; insert into public.crm_contact_methods (contact_id, kind, value) values (v, 'email', 'odd.rbtc@example.com');
  r := pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || who2, 'how', 'email', 'value', 'odd.rbtc@example.com')); perform pg_temp.ck('whose email it is isn''t told ' || r::text, r->>'words' like 'That email is already on someone else%' and r::text !~ '877');
  perform pg_temp.ck('nor their number bit by bit', pg_temp.go('find', '{"words":"0877"}')->'ok'->'found' = '[]');
  update public.claude_connections set writes = 0, reads = 0 where off_at is null;   -- not the hourly limit's turn yet
  -- (its own ref, so a practice run doesn't use up one of the real agreement numbers) an email Claude added that an agreement now uses: it stays, and Claude isn't told which home. Tim is
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"buyer","place":"Rbtc Bay","name":"Ari Rbtcagree"}'); v := (r->'person'->>'contact_id')::uuid; perform public.agent_lead_close((r->>'id')::uuid, 'other', '');
  r2 := pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || v, 'how', 'email', 'value', 'ari.rbtc@example.com')); f := (r2->'ok'->>'id')::uuid;
  insert into public.agreements (property_id, address, status, ref) values (home1, '14 Rbtc Sample Street, Mosgiel, Dunedin', 'sent', 'RBTC-1') returning id into m; insert into public.agreement_people (agreement_id, position, legal_name, email, contact_id) values (m, 1, 'Ari Rbtcagree', 'ari.rbtc@example.com', v);
  r := pg_temp.go('undo', jsonb_build_object('id', f)); perform pg_temp.ck('undo says nothing of the agreement ' || r::text, r->>'words' = 'That is in use on the portal now, so it stays. Tim can change it on their page');
  perform pg_temp.tim('aal2', uid, ag); h := pg_temp.no(format('select public.agent_claude_undo(%L)', f)); perform pg_temp.ck('Tim is told which ' || h, h like '%agreement in progress for 14 Rbtc%');
  -- two people joined into the one Claude made: what the first one had stays held back
  r := public.agent_lead_create('{"kind":"seller","address":"84 Rbtc Held Lane, Rbvale","name":"Joss Rbtcjoin","phone":"021 555 0841","email":"joss.rbtc@example.com"}'); v := (r->'person'->>'contact_id')::uuid; perform public.agent_lead_close((r->>'id')::uuid, 'other', '');
  update public.leads set created_at = created_at - interval '1 day' where contact_id = v; update public.crm_contact_methods set created_at = created_at - interval '1 day' where contact_id = v;
  h := '{"kind":"buyer","name":"Joss Rbtcjoin","address":"Rbtc Bay","phone":"021 555 0841","new_person":"true"}'; perform pg_temp.go('new_lead', h::jsonb); r2 := pg_temp.go('new_lead', h::jsonb); m := (r2->'ok'->'made'->>'person')::uuid;
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_person_double_join(m, v, public.agent_double_get('person', m, v)->>'seen'); perform pg_temp.ck('joined ' || left(r::text, 200), r->>'state' = 'joined' and (select count(*) from public.crm_contact_methods where contact_id = m) = 2);
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r2->'ok'->'made'->>'lead'))); perform pg_temp.ck('after a join, only the number Claude was given itself ' || r::text, r->'ok'->>'name' = 'Joss Rbtcjoin' and r->'ok'->'phones' = '["021 555 0841"]' and not r->'ok' ? 'emails' and r->'ok' ? 'on_the_portal');
  -- somebody Claude made, with a second lead: the number that came with the first is still read
  r2 := pg_temp.go('new_lead', '{"kind":"buyer","name":"Bex Rbtcboth","address":"Rbtc Bay","phone":"021 555 0843"}'); m := (r2->'ok'->'made'->>'person')::uuid; update public.leads set created_at = created_at - interval '1 hour' where contact_id = m; update public.crm_contacts set created_at = created_at - interval '1 hour' where id = m; update public.crm_contact_methods set created_at = created_at - interval '1 hour' where contact_id = m;
  r2 := pg_temp.go('new_lead', jsonb_build_object('kind', 'seller', 'address', '85 Rbtc Held Lane, Rbvale', 'person', 'person:' || m)); r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r2->'ok'->'made'->>'lead'))); perform pg_temp.ck('a second lead for them ' || r::text, r->'ok'->'phones' = '["021 555 0843"]');
  -- what Tim adds himself isn't read on a lead Claude started, nor what LockedOn fills in, nor a number Claude was given for somebody else
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_contact_method(m, '{"add":true,"kind":"mobile","value":"021 555 0844","got":"given"}'); insert into public.crm_contact_methods (contact_id, kind, value) values (m, 'phone', '021 555 0811');
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r2->'ok'->'made'->>'lead'))); perform pg_temp.ck('only what Claude was given ' || r::text, r->'ok'->'phones' = '["021 555 0843"]' and r->'ok' ? 'on_the_portal');
  perform pg_temp.go('add_contact', jsonb_build_object('who', 'lead:' || (r2->'ok'->'made'->>'lead'), 'how', 'phone', 'value', '+64 21 555 0845')); perform pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || m, 'how', 'email', 'value', 'Bex.Rbtc@example.com'));
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r2->'ok'->'made'->>'lead'))); perform pg_temp.ck('and what it is given later ' || r::text, r->'ok'->'phones' = '["021 555 0843", "+64 21 555 0845"]' and r->'ok'->'emails' = '["bex.rbtc@example.com"]');
  perform pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || (r2->'ok'->'made'->>'lead'), 'words', 'Rbtc ring Bex', 'due_on', x)); r := pg_temp.go('due', '{"days":"60"}');
  perform pg_temp.ck('what is due says there is another number ' || r::text, exists (select 1 from jsonb_array_elements(r->'ok'->'due') q where q->>'ref' = 'lead:' || (r2->'ok'->'made'->>'lead') and q ? 'phone' and q ? 'on_the_portal'));
  r := pg_temp.go('ask_tim', jsonb_build_object('what', 'change_contact', 'who', 'person:' || m, 'value', '021 555 0843', 'new_value', '021 555 0846')); perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_yes((r->'ok'->>'id')::uuid, '{}');
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r2->'ok'->'made'->>'lead'))); perform pg_temp.ck('a number put right through Claude is read back ' || r::text, r->'ok'->'phones' @> '["021 555 0846"]' and jsonb_array_length(r->'ok'->'phones') = 2);
  r2 := pg_temp.go('new_lead', '{"kind":"buyer","name":"Wyn Rbtcwords","address":"Rbtc Bay"}'); perform pg_temp.tim('aal2', uid, ag); perform public.agent_contact_method((r2->'ok'->'made'->>'person')::uuid, '{"add":true,"kind":"phone","value":"ask sister Ann","got":"given"}');
  r := pg_temp.go('read_lead', jsonb_build_object('lead', 'lead:' || (r2->'ok'->'made'->>'lead'))); perform pg_temp.ck('words he kept as a phone stay held ' || r::text, not r->'ok' ? 'phones' and r->'ok' ? 'on_the_portal');
  -- part of a number is nobody's; two of one name but for a macron are told apart
  perform pg_temp.ck('part of a number asks about nobody', not (pg_temp.go('new_lead', '{"kind":"buyer","name":"Zed Rbtcpart","phone":"0 550843"}')->'ok') ? 'could_be');
  perform pg_temp.tim('aal2', uid, ag); foreach h in array array[U&'Hemi Rbtcm\0101ori|86', 'Hemi Rbtcmaori|87'] loop r := public.agent_lead_create(jsonb_build_object('kind', 'seller', 'address', split_part(h, '|', 2) || ' Rbtc Held Lane, Rbvale', 'name', split_part(h, '|', 1))); perform public.agent_lead_close((r->>'id')::uuid, 'other', ''); end loop;
  r := pg_temp.go('find', '{"words":"hemi rbtcmaori"}'); perform pg_temp.ck('two of one name but for a macron: both homes ' || r::text, (select count(*) from jsonb_array_elements(r->'ok'->'found') q where q->>'place' like '8% Rbtc Held Lane%') = 2);
  -- find is by name, street or a whole number
  perform pg_temp.ck('an email finds nobody', pg_temp.go('find', '{"words":"rbtc@example"}')->'ok'->'found' = '[]' and pg_temp.go('find', '{"words":"555 06"}')->'ok'->'found' = '[]');

  -- 12g. the second review. The same name at the same home is never quietly the person already there
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"seller","address":"41 Rbtc Family Road, Rbvale","name":"Lee Rbtcfamily"}'); v := (r->'person'->>'contact_id')::uuid; perform public.agent_lead_close((r->>'id')::uuid, 'other', '');
  h := '{"kind":"seller","address":"41 Rbtc Family Road, Rbvale","name":"Lee Rbtcfamily","phone":"021 555 0411","new_person":"true"}'; select count(*) into c0 from public.leads;
  r := pg_temp.go('new_lead', h::jsonb); perform pg_temp.ck('somebody else, before anyone was asked: it asks ' || r::text, r->'ok'->'could_be'->0->>'ref' = 'person:' || v);
  r := pg_temp.go('new_lead', h::jsonb); perform pg_temp.ck('and then nothing is filed on them ' || r::text, r->>'words' like 'Someone of that name is already on that home%' and (select count(*) from public.leads) = c0 and not exists (select 1 from public.crm_contact_methods where contact_id = v) and (select is_current from public.crm_property_links where contact_id = v));
  r := pg_temp.go('new_lead', '{"kind":"seller","address":"42 Rbtc Family Road, Rbvale","name":"Lee Rbtcfamily","phone":"021 555 0411","new_person":"true"}'); perform pg_temp.ck('at another home it is a new person ' || r::text, (r->'ok'->'made'->>'person_made')::boolean and r->'ok'->'made'->>'person' <> v::text);
  -- a slip put right leaves nothing behind, so the lead still undoes
  f := (r->'ok'->>'id')::uuid; m := (r->'ok'->'made'->>'lead')::uuid; r2 := pg_temp.go('add_contact', jsonb_build_object('who', 'lead:' || m, 'how', 'phone', 'value', '021 555 0412')); perform pg_temp.go('undo', jsonb_build_object('id', r2->'ok'->>'id'));
  r2 := pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || m, 'words', 'Rbtc slip', 'due_on', x)); perform pg_temp.go('undo', jsonb_build_object('id', r2->'ok'->>'id'));
  r2 := pg_temp.go('undo', jsonb_build_object('id', f)); perform pg_temp.ck('undone after a slip put right ' || r2::text, r2->'ok'->>'state' = 'undone'); perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_undo(f, true);
  -- an edit to what the lead holds, not only something added
  update public.lead_people set part = 'family' where lead_id = m; perform pg_temp.ck('their part changed: it stays', pg_temp.no(format('select public.agent_claude_undo(%L)', f)) like 'Something was added or changed%'); update public.lead_people set part = 'owner' where lead_id = m;
  update public.crm_property_links set notes = 'Trust' where contact_id = (select contact_id from public.leads where id = m); perform pg_temp.ck('an owner line changed: it stays', pg_temp.no(format('select public.agent_claude_undo(%L)', f)) like 'Something was added or changed%'); update public.crm_property_links set notes = null where contact_id = (select contact_id from public.leads where id = m);
  perform pg_temp.ck('both put back as they were: it undoes', (public.agent_claude_undo(f)->>'state') = 'undone');
  -- the day an old ownership ended is put back
  update public.crm_property_links set is_current = false, ended_on = '2025-03-01' where contact_id = v; r := pg_temp.go('new_lead', jsonb_build_object('kind', 'seller', 'person', 'person:' || v, 'address', '41 Rbtc Family Road, Rbvale')); perform pg_temp.ck('theirs again for the lead ' || r::text, (select is_current from public.crm_property_links where contact_id = v));
  perform pg_temp.go('undo', '{}'); perform pg_temp.ck('and ended on its own day again', (select not is_current and ended_on = '2025-03-01' from public.crm_property_links where contact_id = v));
  -- macrons, and characters nobody can see
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create(jsonb_build_object('kind', 'buyer', 'place', 'Rbtc Bay', 'name', U&'Mere T\0101wharerbtc')); v := (r->'person'->>'contact_id')::uuid;
  perform pg_temp.ck('a macron left off is the same name', pg_temp.go('new_lead', '{"kind":"buyer","name":"Mere Tawharerbtc"}')->'ok'->'could_be'->0->>'ref' = 'person:' || v and pg_temp.go('find', '{"words":"mere tawharerbtc"}')->'ok'->'found'->0->>'name' = U&'Mere T\0101wharerbtc' and pg_temp.go('find', jsonb_build_object('words', U&'T\0101wharerbtc'))->'ok'->'found' <> '[]');
  foreach h in array array[U&'p\0430t@example.com', 'a b@example.com', 'pat@example', 'pat@exa"mple.com'] loop perform pg_temp.ck('not a plain email: ' || h, pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || v, 'how', 'email', 'value', h))->>'words' = 'That does not look like an email address'); end loop;
  r := pg_temp.go('add_note', jsonb_build_object('about', jsonb_build_array('person:' || v), 'words', U&'Fine\202E\200B words')); perform pg_temp.ck('nothing unseen is kept', r->'ok'->>'words' = 'Fine words');
  -- a day that has gone by the time he says yes
  perform pg_temp.tim('aal2', uid, ag); m := (select id from public.leads where contact_id = v); perform public.agent_lead_step(m, jsonb_build_object('title', 'Rbtc one', 'due_on', x)); r := pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || m, 'words', 'Rbtc two', 'due_on', x)); update public.claude_filings set detail = detail || '{"due_on":"2026-01-02"}' where id = (r->'ok'->>'id')::uuid;
  perform pg_temp.tim('aal2', uid, ag); perform pg_temp.ck('a day gone by', pg_temp.no(format('select public.agent_claude_yes(%L)', r->'ok'->>'id')) like 'That day has gone now%');

  update public.claude_connections set writes = 0 where off_at is null;   -- the hour's limit is tried in 13
  -- 12h. the third review. Two leads for one new person, undone newest first; and a second person of the same name
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Ida Rbtctwice","address":"51 Rbtc Twice Road, Rbvale"}'); f := (r->'ok'->>'id')::uuid; v := (r->'ok'->'made'->>'person')::uuid; lead2 := (r->'ok'->'made'->>'lead')::uuid;
  r2 := pg_temp.go('new_lead', jsonb_build_object('kind', 'buyer', 'person', 'person:' || v, 'address', 'Rbtc Bay')); perform pg_temp.ck('the first waits for the second', pg_temp.go('undo', jsonb_build_object('id', f))->>'words' like 'More was filed%');
  perform pg_temp.go('undo', '{}'); r := pg_temp.go('new_lead', '{"kind":"seller","name":"Ida Rbtctwice","address":"52 Rbtc Twice Road, Rbvale","new_person":"true"}'); r := pg_temp.go('new_lead', '{"kind":"seller","name":"Ida Rbtctwice","address":"52 Rbtc Twice Road, Rbvale","new_person":"true"}');
  perform pg_temp.ck('another of the same name ' || r::text, (r->'ok'->'made'->>'person_made')::boolean); perform pg_temp.go('undo', '{}');
  r := pg_temp.go('undo', jsonb_build_object('id', f)); perform pg_temp.ck('then the first undoes ' || r::text, r->'ok'->>'state' = 'undone');
  r := pg_temp.go('new_lead', '{"kind":"seller","name":"Una Rbtcother","address":"51 Rbtc Twice Road, Rbvale"}'); perform pg_temp.tim('aal2', uid, ag); perform pg_temp.ck('not back beside another lead there', pg_temp.no(format('select public.agent_claude_undo(%L, true)', f)) like 'Another lead is open for that home%');
  -- a lead of theirs that was undone, and that Tim has worked on since, is his work
  foreach h in array array['said', 'step', 'part', 'none'] loop
    r := pg_temp.go('new_lead', format('{"kind":"seller","name":"%s Rbtcworked","address":"%s Rbtc Worked Road, Rbvale"}', initcap(h) || 'a', 200 + ascii(right(h, 1)))::jsonb); f := (r->'ok'->>'id')::uuid; v := (r->'ok'->'made'->>'person')::uuid;
    r := pg_temp.go('new_lead', jsonb_build_object('kind', 'buyer', 'person', 'person:' || v, 'address', 'Rbtc Bay')); m := (r->'ok'->'made'->>'lead')::uuid; perform pg_temp.go('undo', '{}'); perform pg_temp.tim('aal2', uid, ag);
    case h when 'said' then update public.leads set said = 'They told him' where id = m; when 'step' then perform public.agent_lead_step(m, jsonb_build_object('title', 'Rbtc his', 'due_on', x)); when 'part' then update public.lead_people set part = 'family' where lead_id = m; else null; end case;
    perform pg_temp.ck('worked on since it was undone: ' || h, case when h = 'none' then pg_temp.no(format('select public.agent_claude_undo(%L)', f)) = '' else pg_temp.no(format('select public.agent_claude_undo(%L)', f)) like 'Something was added or changed%' and (select archived_at is null from public.crm_contacts where id = v) end);
  end loop;
  perform set_config('app.lead_make', 'on', true); update public.properties set profile_only = false where id = (select property_id from public.leads l join public.claude_filings z on z.made->>'lead' = l.id::text where z.id = f); perform set_config('app.lead_make', 'off', true);
  perform pg_temp.ck('not back onto a property file', pg_temp.no(format('select public.agent_claude_undo(%L, true)', f)) like 'That home is a property file now%');
  -- "somebody else" is for the people it was asked about, not for ever
  perform pg_temp.ck('a third is asked about again', pg_temp.go('new_lead', '{"kind":"buyer","name":"Una Rbtcother","new_person":"true"}')->'ok' ? 'ask');
  -- an owner Tim has said something about since is his
  perform pg_temp.tim('aal2', uid, ag); r := public.agent_lead_create('{"kind":"buyer","place":"Rbtc Bay","name":"Olive Rbtcowner"}'); v := (r->'person'->>'contact_id')::uuid; r := pg_temp.go('new_lead', jsonb_build_object('kind', 'seller', 'person', 'person:' || v, 'address', '53 Rbtc Twice Road, Rbvale'));
  update public.crm_property_links set notes = 'He said so' where contact_id = v; perform pg_temp.ck('his word on who owns it stays', pg_temp.go('undo', '{}')->>'words' like 'Something was added or changed%' and (select is_current from public.crm_property_links where contact_id = v));
  -- a step for a lead that has closed since
  perform pg_temp.tim('aal2', uid, ag); m := (r->'ok'->'made'->>'lead')::uuid; perform public.agent_lead_step(m, jsonb_build_object('title', 'Rbtc one', 'due_on', x)); r := pg_temp.go('add_step', jsonb_build_object('who', 'lead:' || m, 'words', 'Rbtc two', 'due_on', x)); perform pg_temp.tim('aal2', uid, ag); perform public.agent_lead_close(m, 'other', '');
  perform pg_temp.ck('a closed lead''s step is left', pg_temp.no(format('select public.agent_claude_yes(%L)', r->'ok'->>'id')) like 'That lead is closed now%');
  perform pg_temp.ck('a number pasted with odd spaces', pg_temp.go('add_contact', jsonb_build_object('who', 'person:' || v, 'how', 'phone', 'value', U&'021\00A0555\00A00533')) ? 'ok');

  -- 13. renewals, and turning it off
  h := encode(sha256('renew-b'::bytea), 'hex');
  perform pg_temp.ck('renew', (public.claude_pass_renew(RN, encode(sha256('pass-b'::bytea), 'hex'), h)->>'ok')::boolean);
  perform pg_temp.ck('asked again within two minutes', (public.claude_pass_renew(RN, encode(sha256('pass-c'::bytea), 'hex'), encode(sha256('renew-c'::bytea), 'hex'))->>'ok')::boolean);
  perform pg_temp.ck('both passes work', pg_temp.go('due', '{}') ? 'ok' and public.claude_do(encode(sha256('pass-b'::bytea), 'hex'), 'due', '{}') ? 'ok');
  perform pg_temp.ck('a renewal is not a pass', public.claude_do(h, 'due', '{}')->>'error' = 'sign_in' and public.claude_do(CD, 'due', '{}')->>'error' = 'sign_in' and public.claude_do(null, 'due', '{}')->>'error' = 'sign_in');
  update public.claude_connections set writes = 100 where off_at is null; perform pg_temp.ck('a limit an hour', pg_temp.go('add_note', '{}')->>'words' like 'That is a lot%');
  update public.claude_passes set used_at = now() - interval '3 minutes' where print = RN;
  perform pg_temp.ck('an old renewal used again ends it', public.claude_pass_renew(RN, repeat('1', 64), repeat('2', 64))->>'error' = 'invalid_grant' and pg_temp.go('due', '{}')->>'error' = 'sign_in');
  perform pg_temp.tim('aal2', uid, ag); perform pg_temp.ck('and says why', public.agent_claude_state()->>'off_why' = 'reused' and not (public.agent_claude_state()->>'on')::boolean);
  h := encode(sha256('code-b'::bytea), 'hex'); perform public.agent_claude_approve(jsonb_build_object('redirect', RD, 'challenge', CH, 'print', h));
  perform pg_temp.ck('wrong challenge burns the code', public.claude_pass_swap(h, repeat('b', 43), RD, repeat('3', 64), repeat('4', 64))->>'error' = 'invalid_grant' and public.claude_pass_swap(h, CH, RD, repeat('3', 64), repeat('4', 64))->>'error' = 'invalid_grant');
  h := encode(sha256('code-c'::bytea), 'hex'); perform public.agent_claude_approve(jsonb_build_object('redirect', RD, 'challenge', CH, 'print', h)); update public.claude_passes set ends_at = now() - interval '1 second' where print = h;
  perform pg_temp.ck('a code too late', public.claude_pass_swap(h, CH, RD, repeat('3', 64), repeat('4', 64))->>'error' = 'invalid_grant');
  h := encode(sha256('code-d'::bytea), 'hex'); perform public.agent_claude_approve(jsonb_build_object('redirect', RD, 'challenge', CH, 'print', h)); perform public.claude_pass_swap(h, CH, RD, repeat('5', 64), repeat('6', 64));
  perform pg_temp.ck('on again', (public.claude_do(repeat('5', 64), 'here', '{}')->>'ok')::boolean and public.claude_do(repeat('5', 64), 'due', '{}') ? 'ok');
  perform pg_temp.tim('aal1', uid, ag); perform pg_temp.ck('off needs him too', pg_temp.no('select public.agent_claude_off()') = 'Agent only');
  perform pg_temp.tim('aal2', uid, ag); perform public.agent_claude_off();
  perform pg_temp.ck('off is off', public.claude_do(repeat('5', 64), 'here', '{}')->>'error' = 'sign_in' and public.claude_do(repeat('5', 64), 'due', '{}')->>'error' = 'sign_in' and public.claude_pass_renew(repeat('6', 64), repeat('7', 64), repeat('8', 64))->>'error' = 'invalid_grant');

  -- 14. who can call what, and what they can see
  perform pg_temp.ck('nobody outside calls the inside ones', not exists (select 1 from pg_proc p, unnest(array['anon', 'authenticated']) g where p.pronamespace = 'public'::regnamespace and (p.proname like 'claude\_%' or p.proname in ('lead_create_do', 'lead_person_do', 'person_reach_do')) and has_function_privilege(g, p.oid, 'execute')));
  perform pg_temp.ck('anon calls none of it', not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'agent\_claude\_%' and has_function_privilege('anon', p.oid, 'execute')));
  perform pg_temp.ck('the service role has its four', (select array_agg(p.proname order by p.proname)::text from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like 'claude\_%' or p.proname in ('lead_create_do', 'lead_person_do', 'person_reach_do')) and has_function_privilege('service_role', p.oid, 'execute')) = '{claude_do,claude_pass_end,claude_pass_renew,claude_pass_swap}');
  perform pg_temp.ck('no table is open', not exists (select 1 from unnest(array['claude_connections', 'claude_passes', 'claude_filings']) t, unnest(array['anon', 'authenticated']) g where has_table_privilege(g, 'public.' || t, 'select, insert, update, delete')) and (select bool_and(relrowsecurity) from pg_class where oid in ('public.claude_connections'::regclass, 'public.claude_passes'::regclass, 'public.claude_filings'::regclass)));
  perform pg_temp.ck('the split ones keep their grants', has_function_privilege('authenticated', 'public.agent_lead_create(jsonb)', 'execute') and has_function_privilege('authenticated', 'public.agent_lead_person(uuid, jsonb)', 'execute') and has_function_privilege('authenticated', 'public.agent_person_reach(uuid)', 'execute') and not has_function_privilege('anon', 'public.agent_person_reach(uuid)', 'execute'));
  perform set_config('request.jwt.claims', '{"email":"nobody@example.com","role":"authenticated"}', true);
  perform pg_temp.ck('the split ones still check', pg_temp.no('select public.agent_lead_create(''{"kind":"buyer","place":"x"}'')') = 'Agent only' and pg_temp.no(format('select public.agent_lead_person(%L, ''{}'')', lead1)) = 'Agent only' and pg_temp.no(format('select public.agent_person_reach(%L)', who1)) = 'Agent only');

  select count(*), coalesce(array_agg(k) filter (where not ok), '{}') into n, bad from tcres;
  raise exception 'ROLLBACK % of % failed: %', cardinality(bad), n, bad;
end $t$;
