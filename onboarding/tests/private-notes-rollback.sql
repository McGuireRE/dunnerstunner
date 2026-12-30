-- Rollback test for migration 124 (Tim's private notes). tests/private-notes-rollback.js puts the whole migration inside the block, so one statement applies it, runs the checks
-- and then raises, which undoes it all. A line in CAPITALS means something was wrong. Invented homes and people only; no email.
do $t$
declare bad text := ''; n_ok int := 0; u uuid[]; agent text; owner1 text; pid uuid; a1 uuid; a2 uuid; p1 uuid; r1 uuid; r2 uuid; r3 uuid; had jsonb; was timestamptz; sigs text; n int; at0 timestamptz;
begin
  u := array['00000000-0000-4000-8000-0000000001e4', '00000000-0000-4000-8000-0000000001e5']::uuid[]; insert into auth.users (id, email) values (u[1], 'rb-u1@example.com'), (u[2], 'rb-u2@example.com');
  insert into public.agents (email, name) values ('rb-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', u[2], 'email', 'rb-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text; owner1 := jsonb_build_object('sub', u[1], 'email', 'rb-owner@example.com', 'role', 'authenticated', 'aal', 'aal1')::text;
  perform set_config('request.jwt.claims', agent, true);
  insert into public.properties (address) values ('9 Rbhome Street, Rbvale') returning id into pid;
  insert into public.agreements (ref, property_id, address, config, answers, status) values ('RB-PRACTICE-124-1', pid, '9 Rbhome Street, Rbvale', '{"flat":"1","agent_notes":"RB before"}', '{"pBed":"3"}', 'signed') returning id into a1;
  insert into public.agreements (ref, property_id, address, config, status) values ('RB-PRACTICE-124-2', pid, '9 Rbhome Street, Rbvale', '{"flat":"2","agent_notes":"  "}', 'draft') returning id into a2;
  insert into public.agreement_people (agreement_id, legal_name, email, position, user_id, signed_at) values (a1, 'Robin Rbowner', 'rb-owner@example.com', 1, u[1], now()) returning id into p1;
  insert into public.cancellation_requests (agreement_id, person_id, requested_by, acks, within_cooling_off, status, agent_notes) values (a1, p1, 'Robin Rbowner', '{}', true, 'processed', 'RB said earlier') returning id into r1;
  insert into public.agreement_events (agreement_id, actor, kind, detail) values (a1, 'rb-agent@example.com', 'cancellation_withdrawn', '{"notes":"RB said earlier"}');
  select md5(coalesce(string_agg(s.id::text || s.snapshot::text, ',' order by s.id), '')) into sigs from public.signatures s;
  -- as it is today: the owner's own page is sent them
  perform set_config('request.jwt.claims', owner1, true); execute 'set local role authenticated';
  CHECK('before: the owner can read his notes', (select config->>'agent_notes' = 'RB before' from public.agreements where id = a1)); CHECK('before: and what he wrote about their request', (select agent_notes = 'RB said earlier' from public.cancellation_requests where id = r1));
  execute 'reset role'; perform set_config('request.jwt.claims', agent, true);

  __MIGRATION__

  CHECK('what was there has gone across, and the terms are as they were', (select config = '{"flat":"1"}' and answers = '{"pBed":"3"}' from public.agreements where id = a1) and (select notes = 'RB before' from public.agreement_notes where agreement_id = a1));
  CHECK('an empty one is no note', (select config = '{"flat":"2"}' from public.agreements where id = a2) and not exists (select 1 from public.agreement_notes where agreement_id = a2));
  CHECK('nor is any left on any agreement or request', not exists (select 1 from public.agreements where config ? 'agent_notes') and not exists (select 1 from public.cancellation_requests where agent_notes is not null));
  CHECK('no signature changed', sigs = (select md5(coalesce(string_agg(s.id::text || s.snapshot::text, ',' order by s.id), '')) from public.signatures s));

  -- Tim, as his page does it
  execute 'set local role authenticated';
  select updated_at into was from public.agreements where id = a1;
  insert into public.agreement_notes (agreement_id, notes, updated_at) values (a1, 'RB new', now()) on conflict (agreement_id) do update set notes = excluded.notes, updated_at = excluded.updated_at;
  CHECK('he saves and reads them', (select notes = 'RB new' from public.agreement_notes where agreement_id = a1) and (select config = '{"flat":"1"}' from public.agreements where id = a1));
  -- a page opened before this, still saving them the old way, on a signed agreement
  update public.agreements set config = config || '{"agent_notes":"RB old page"}' where id = a1; CHECK('an old page''s notes land in the right place, under what was there', (select config = '{"flat":"1"}' from public.agreements where id = a1) and (select notes = E'RB new\n\nRB old page' from public.agreement_notes where agreement_id = a1));
  update public.agreements set config = config || '{"agent_notes":"RB old page"}' where id = a1; CHECK('sent twice: there once', (select notes = E'RB new\n\nRB old page' from public.agreement_notes where agreement_id = a1));
  update public.agreements set config = config || jsonb_build_object('agent_notes', E'RB new\n\nRB old page, and more') where id = a1; CHECK('the same with more on the end is that', (select notes = E'RB new\n\nRB old page, and more' from public.agreement_notes where agreement_id = a1));
  update public.agreement_notes set notes = 'RB old page' where agreement_id = a1;
  update public.agreements set config = config || '{"agent_notes":""}' where id = a1; CHECK('an old page''s empty box takes nothing away', (select config = '{"flat":"1"}' from public.agreements where id = a1) and (select notes = 'RB old page' from public.agreement_notes where agreement_id = a1));
  REFUSED('its terms are still fixed', format('update public.agreements set config = config || ''{"agent_notes":"x","flat":"9"}'' where id = %L', a1), 'has been signed'); CHECK('and that left his notes alone', (select notes = 'RB old page' from public.agreement_notes where agreement_id = a1));
  update public.agreements set config = config || '{"flat":"3"}' where id = a2; CHECK('a draft saves as before', (select config = '{"flat":"3"}' from public.agreements where id = a2));
  update public.agreement_notes set notes = '' where agreement_id = a1; CHECK('he can clear them', (select notes = '' from public.agreement_notes where agreement_id = a1)); update public.agreement_notes set notes = 'RB private' where agreement_id = a1;

  -- the owner, signed in on their own phone
  perform set_config('request.jwt.claims', owner1, true);
  CHECK('the owner still reads the agreement, without them', (select config = '{"flat":"1"}' from public.agreements where id = a1)); CHECK('and can''t see the notes at all', not exists (select 1 from public.agreement_notes));
  REFUSED('nor write any', format('insert into public.agreement_notes (agreement_id, notes) values (%L, ''x'')', a2), 'row-level security'); update public.agreement_notes set notes = 'x' where agreement_id = a1; get diagnostics n = row_count; CHECK('nor change them', n = 0); delete from public.agreement_notes where agreement_id = a1; get diagnostics n = row_count; CHECK('nor remove them', n = 0);
  execute 'reset role'; execute 'set local role anon'; perform set_config('request.jwt.claims', '', true); REFUSED('nobody signed in', 'select 1 from public.agreement_notes', 'permission denied'); execute 'reset role';

  -- a request to cancel: what he writes about the talk is his, in the history, and the rest is as it was
  perform set_config('request.jwt.claims', agent, true);
  insert into public.cancellation_requests (agreement_id, person_id, requested_by, acks, within_cooling_off) values (a1, p1, 'Robin Rbowner', '{}', false) returning id into r2; insert into public.cancellation_requests (agreement_id, person_id, requested_by, acks, within_cooling_off) values (a1, p1, 'Robin Rbowner', '{}', true) returning id into r3;
  execute 'set local role authenticated'; perform public.agent_process_cancellation(r2, 'continuing', 'RB happy again');
  CHECK('continuing: done, with nothing of his on their row', (select status = 'processed' and outcome = 'continuing' and agent_notes is null and processed_by = 'rb-agent@example.com' from public.cancellation_requests where id = r2) and (select status = 'signed' from public.agreements where id = a1));
  CHECK('and in his history, at the same moment, which is how his page finds it', exists (select 1 from public.agreement_events e join public.cancellation_requests r on r.id = r2 where e.agreement_id = a1 and e.kind = 'cancellation_withdrawn' and e.at = r.processed_at and e.detail->>'notes' = 'RB happy again'));
  perform public.agent_process_cancellation(r3, 'cancelled', 'RB moving away'); CHECK('cancelled: the same', (select status = 'cancelled' and ended_at is not null from public.agreements where id = a1) and (select agent_notes is null and outcome = 'cancelled' from public.cancellation_requests where id = r3) and exists (select 1 from public.agreement_events where agreement_id = a1 and kind = 'cancelled' and detail->>'notes' = 'RB moving away' and detail->>'within_cooling_off' = 'true'));
  REFUSED('twice', format('select public.agent_process_cancellation(%L, ''cancelled'', ''x'')', r3), 'already processed');
  perform set_config('request.jwt.claims', owner1, true); CHECK('the owner reads their own requests, and none of his notes', (select count(*) = 3 and bool_and(agent_notes is null) from public.cancellation_requests)); CHECK('and none of his history', not exists (select 1 from public.agreement_events));
  REFUSED('nor decides one', format('select public.agent_process_cancellation(%L, ''cancelled'', ''x'')', r3), 'Not allowed'); execute 'reset role';
  CHECK('the trigger''s function is nobody''s to call', not has_function_privilege('authenticated', 'public.agreement_notes_apart()', 'execute') and not has_function_privilege('anon', 'public.agreement_notes_apart()', 'execute'));

  if bad <> '' then raise exception 'ROLLBACK, SOMETHING IS WRONG (% right): %', n_ok, bad; end if;
  raise exception 'ROLLBACK % checks as expected, nothing kept.', n_ok;
end $t$;
