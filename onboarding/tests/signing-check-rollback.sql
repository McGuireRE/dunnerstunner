-- Rollback test for migration 126 (the signing check). tests/signing-check-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes and people only; no email.
do $t$
declare bad text := ''; n_ok int := 0; u uuid[]; agent text; owner1 text; owner2 text; pid uuid; ag uuid; p1 uuid; p2 uuid; s1 jsonb; s2 jsonb; ids jsonb; base jsonb; sigs text; fns text; r record; way int; said text; j jsonb; n int;
begin
  u := array['00000000-0000-4000-8000-000000001260', '00000000-0000-4000-8000-000000001261', '00000000-0000-4000-8000-000000001262']::uuid[];
  insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com'), (u[3], 'rb-u3@example.com');
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', u[1], 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text; owner1 := jsonb_build_object('sub', u[2], 'email', 'rb-one@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  owner2 := jsonb_build_object('sub', u[3], 'email', 'rb-two@example.com', 'role', 'authenticated', 'aal', 'aal1')::text; perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.agreements (ref, property_id, address, status, sent_at, legal, config, answers) values ('RB-PRACTICE-126', pid, '9 Rbhome Street, Rbvale', 'sent', now(), '{"choice":"have"}',
    '{"pct":"1.11","flat":"100","ask":"1,000","half":0.5,"mktMode":"now","campaign":{"items":{"photos":1},"snapshot":{"total":10,"lines":[{"n":"Rb photos","amt":10}]}},"schedule":null,"start":""}',
    '{"guide":["0","1","2","3","4","5","6","7"],"acks":["0","1","2","3","4","5","6","7","8","9","10"],"pBed":"3","pNotes":"Line one\nM\u0101ori, \u201cquoted\u201d","interested":[{"name":"Rb Buyer","exclude":true}],"_step":9}') returning id into ag;
  insert into public.agreement_people (agreement_id, legal_name, email, position, user_id) values (ag, 'Robin Rbone', 'rb-one@example.com', 1, u[2]) returning id into p1;
  insert into public.agreement_people (agreement_id, legal_name, email, position, user_id) values (ag, 'Riley Rbtwo', 'rb-two@example.com', 2, u[3]) returning id into p2;
  select md5(coalesce(string_agg(s.id::text || s.snapshot::text || s.snapshot_sha256, ',' order by s.id), '')) into sigs from public.signatures s;
  select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid::regprocedure::text)) into fns from pg_proc p where p.pronamespace = 'public'::regnamespace;

  -- as it is today: the agreement changes under a signature, and nobody is told
  select jsonb_build_object('config', a.config, 'answers', a.answers, 'people', (select jsonb_agg(jsonb_build_object('legal_name', p.legal_name, 'email', p.email) order by p.position) from public.agreement_people p where p.agreement_id = a.id)) into base from public.agreements a where a.id = ag;
  begin update public.agreements set answers = answers || '{"pBed":"9"}' where id = ag; perform set_config('request.jwt.claims', owner1, true); perform public.vendor_sign(ag, 'x', base || '{"signer":{"name":"Robin Rbone"}}', 'RB');
    CHECK('before: signed to what it no longer says', (select s.snapshot->'answers'->>'pBed' = '3' from public.signatures s where s.agreement_id = ag) and (select answers->>'pBed' = '9' from public.agreements where id = ag)); raise exception 'rb undo';
  exception when others then if sqlerrm <> 'rb undo' then bad := bad || E'\nTHE CHECK BEFORE STOPPED: ' || sqlerrm; end if; end;
  n_ok := n_ok + 1;   -- the count inside was undone with it
  perform set_config('request.jwt.claims', agent, true); set local lock_timeout = '5s';

__MIGRATION__

  CHECK('nothing else in the database changed', (select md5(string_agg(p.oid::regprocedure::text || md5(p.prosrc), ',' order by p.oid::regprocedure::text)) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname not in ('signed_terms', 'guard_signature_same')) = fns);
  CHECK('nobody can call the two new functions', not has_function_privilege('anon', 'public.signed_terms(jsonb)', 'execute') and not has_function_privilege('authenticated', 'public.signed_terms(jsonb)', 'execute') and not has_function_privilege('anon', 'public.guard_signature_same()', 'execute') and not has_function_privilege('authenticated', 'public.guard_signature_same()', 'execute'));
  CHECK('what means nothing is left out', public.signed_terms('{"a":"","b":null,"c":[],"d":{},"_step":4,"agent_notes":"x","e":false,"f":0,"g":" ","h":[""],"i":"1"}') = '{"e":false,"f":0,"g":" ","h":[""],"i":"1"}' and public.signed_terms(null) = '{}' and public.signed_terms('[1]') = '{}');

  ids := jsonb_build_object('type', 'passport', 'checked', true, 'by', 'RB Agent', 'at', now());
  s1 := base || jsonb_build_object('address', '9 Rbhome Street, Rbvale', 'legal_choice', 'have', 'signer', jsonb_build_object('name', 'Robin Rbone', 'email', 'rb-one@example.com'), 'id_check', ids);
  s2 := s1 || jsonb_build_object('signer', jsonb_build_object('name', 'Riley Rbtwo', 'email', 'rb-two@example.com'));

  -- each of these happens on another device in the last moment, both ways of signing: refused where it counts, and nothing at all is left behind
  for r in select * from (values
      ('an answer changed', $q$update public.agreements set answers = answers || '{"pBed":"9"}' where id = $1$q$, true), ('an answer added', $q$update public.agreements set answers = answers || '{"pBath":"2"}' where id = $1$q$, true),
      ('an answer taken off', $q$update public.agreements set answers = answers - 'pNotes' where id = $1$q$, true), ('part of an answer', $q$update public.agreements set answers = jsonb_set(answers, '{interested,0,exclude}', 'false') where id = $1$q$, true),
      ('a tick taken off elsewhere', $q$update public.agreements set answers = jsonb_set(answers, '{guide}', '["0","1","2","3","4","5","6","7","8"]') where id = $1$q$, true),
      ('the fee', $q$update public.agreements set config = config || '{"pct":"1.12"}' where id = $1$q$, true), ('part of the campaign', $q$update public.agreements set config = jsonb_set(config, '{campaign,snapshot,lines,0,amt}', '11') where id = $1$q$, true),
      ('the steps', $q$update public.agreements set config = config || '{"schedule":[{"d":"2030-01-01"}]}' where id = $1$q$, true), ('the address', $q$update public.agreements set address = '8 Rbhome Street, Rbvale' where id = $1$q$, true),
      ('legal advice', $q$update public.agreements set legal = legal || '{"choice":"waive"}' where id = $1$q$, true), ('the signer''s name', $q$update public.agreement_people set legal_name = 'Robyn Rbone' where agreement_id = $1 and position = 1$q$, true),
      ('the other one''s name', $q$update public.agreement_people set legal_name = 'Ryley Rbtwo' where agreement_id = $1 and position = 2$q$, true), ('an email', $q$update public.agreement_people set email = 'rb-other@example.com' where agreement_id = $1 and position = 2$q$, true),
      ('an owner added', $q$insert into public.agreement_people (agreement_id, legal_name, email, position) values ($1, 'Rory Rbthree', 'rb-three@example.com', 3)$q$, true), ('an owner taken off', $q$delete from public.agreement_people where agreement_id = $1 and position = 2$q$, true),
      ('how far someone has got', $q$update public.agreements set answers = answers || '{"_step":3,"_reaSaleAt":"2030-01-01"}' where id = $1$q$, false), ('an empty box', $q$update public.agreements set answers = answers || '{"pLove":"","pWho":null,"priorAgencies":[]}', config = config - 'start' - 'schedule' where id = $1$q$, false),
      ('Tim''s private notes', $q$update public.agreements set config = config || '{"agent_notes":"RB mine"}' where id = $1$q$, false), ('a space, and a capital in an email', $q$update public.agreement_people set legal_name = 'Riley Rbtwo ', email = 'RB-Two@example.com' where agreement_id = $1 and position = 2$q$, false),
      ('an empty row', $q$insert into public.agreement_people (agreement_id, position) values ($1, 4)$q$, false), ('where they come in the list', $q$update public.agreement_people set position = 3 - position where agreement_id = $1$q$, false), ('nothing at all', $q$select $1$q$, false)
    ) x(what, upd, counts) loop
    for way in 1..2 loop said := null;
      begin
        perform set_config('request.jwt.claims', agent, true); execute r.upd using ag;
        if way = 1 then perform set_config('request.jwt.claims', owner1, true); execute 'set local role authenticated'; j := public.vendor_sign(ag, 'agreements/' || ag || '/signatures/rb.png', s1 - 'id_check', 'RB');
        else execute 'set local role authenticated'; j := public.agent_sign_in_person(ag, p1, 'agreements/' || ag || '/signatures/rb.png', s1, 'RB'); end if;
        execute 'reset role'; raise exception 'rb signed %', (select count(*) from public.signatures where agreement_id = ag);
      exception when others then said := sqlerrm; end;
      execute 'reset role';
      CHECK(r.what || case way when 1 then ', on their phone: ' else ', in person: ' end || coalesce(said, 'nothing said'), case when r.counts then said = 'This agreement changed just now, so nothing was signed. Read it again, then sign.' else said = 'rb signed 1' end);
    end loop; end loop;
  perform set_config('request.jwt.claims', agent, true);
  CHECK('and all of that left nothing', not exists (select 1 from public.signatures where agreement_id = ag) and not exists (select 1 from public.agreement_people where agreement_id = ag and signed_at is not null) and not exists (select 1 from public.agreement_events where agreement_id = ag and kind = 'signed'));
  -- the page is told which of the two it is
  perform set_config('request.jwt.claims', owner1, true);
  begin perform public.vendor_sign(ag, 'x', s1 || '{"legal_choice":"waive"}', 'RB'); exception when others then get stacked diagnostics said = pg_exception_hint; end; CHECK('the hint for one that changed', said = 'agreement_moved'); said := null;
  begin perform public.vendor_sign(ag, 'x', base, 'RB'); exception when others then get stacked diagnostics said = pg_exception_hint; end; CHECK('and for an older page', said = 'signing_page_old');

  -- what a page could send that isn't so
  REFUSED('an older page, no address', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 - 'address', 'RB'), 'out of date'); REFUSED('an older page, no answer about advice', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 - 'legal_choice', 'RB'), 'out of date');
  REFUSED('no people', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 - 'people', 'RB'), 'out of date'); REFUSED('people that aren''t a list', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 || '{"people":{"a":1}}', 'RB'), 'out of date');
  REFUSED('people that aren''t people', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 || '{"people":["Robin Rbone", 4, null]}', 'RB'), 'changed just now'); REFUSED('no terms', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 - 'config', 'RB'), 'changed just now');
  REFUSED('no answers', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 - 'answers', 'RB'), 'changed just now'); REFUSED('somebody else''s name on it', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s2, 'RB'), 'changed just now');
  REFUSED('nothing', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', '{}', 'RB'), 'out of date'); REFUSED('text', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', '"x"', 'RB'), 'out of date');
  REFUSED('saying it was tapped doesn''t get past it', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 || '{"tap":{"button":"I agree"},"address":"1 Elsewhere"}', 'RB'), 'couldn''t be read');
  REFUSED('nor tapped with the agreement right', format('select public.vendor_sign(%L, %L, %L, %L)', ag, 'x', s1 || '{"tap":{"button":"I agree"}}', 'RB'), 'couldn''t be read');

  -- and nothing changed: the two of them sign, one each way, and Tim countersigns as he does now
  execute 'set local role authenticated'; j := public.vendor_sign(ag, 'agreements/' || ag || '/signatures/rb1.png', s1 - 'id_check', 'RB'); execute 'reset role'; CHECK('the first signs on their phone', (j->>'remaining')::int = 1);
  CHECK('what is kept is what the page sent', (select s.snapshot = s1 - 'id_check' and s.snapshot_sha256 = encode(extensions.digest((s1 - 'id_check')::text, 'sha256'), 'hex') from public.signatures s where s.agreement_id = ag and s.person_id = p1));
  perform set_config('request.jwt.claims', agent, true); execute 'set local role authenticated'; j := public.agent_sign_in_person(ag, p2, 'agreements/' || ag || '/signatures/rb2.png', s2, 'RB'); execute 'reset role';
  CHECK('the second signs with Tim', (j->>'remaining')::int = 0 and (select status = 'signed' and signed_at is not null and cooling_off_until is not null from public.agreements where id = ag) and (select snapshot->>'signing_method' = 'In person, on the licensee''s device' from public.signatures where agreement_id = ag and person_id = p2));
  execute 'set local role authenticated'; insert into public.signatures (agreement_id, signer_role, signer_name, image_path, snapshot, snapshot_sha256) values (ag, 'agent', 'RB Agent', 'x', '{"config":{},"answers":{}}', 'x'); execute 'reset role'; CHECK('his own signature isn''t looked at', (select count(*) = 3 from public.signatures where agreement_id = ag));
  REFUSED('a signature still can''t be changed', format('update public.signatures set snapshot = ''{}'' where agreement_id = %L', ag), '');
  CHECK('no signature there before has changed', sigs = (select md5(coalesce(string_agg(s.id::text || s.snapshot::text || s.snapshot_sha256, ',' order by s.id), '')) from public.signatures s where s.agreement_id <> ag));

  raise exception 'ROLLBACK ok=% wrong=[%]', n_ok, bad;
end $t$;
