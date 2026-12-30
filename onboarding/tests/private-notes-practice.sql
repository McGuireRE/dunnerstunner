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
  if coalesce(( (select config->>'agent_notes' = 'RB before' from public.agreements where id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('before: the owner can read his notes'); end if; if coalesce(( (select agent_notes = 'RB said earlier' from public.cancellation_requests where id = r1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('before: and what he wrote about their request'); end if;
  execute 'reset role'; perform set_config('request.jwt.claims', agent, true);

  set local lock_timeout = '5s';

create table public.agreement_notes (
  agreement_id uuid primary key references public.agreements(id) on delete cascade,
  notes text not null check (length(notes) <= 50000),
  updated_at timestamptz not null default now());
alter table public.agreement_notes enable row level security;
revoke all on public.agreement_notes from public, anon, authenticated;
grant select, insert, update, delete on public.agreement_notes to authenticated;
create policy agreement_notes_agent on public.agreement_notes for all to authenticated using (public.is_agent()) with check (public.is_agent());

create function public.agreement_notes_apart() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.config ? 'agent_notes' then
    if tg_op = 'UPDATE' and btrim(coalesce(new.config->>'agent_notes', '')) <> '' then
      insert into public.agreement_notes as n (agreement_id, notes) values (new.id, left(new.config->>'agent_notes', 50000))
        on conflict (agreement_id) do update set updated_at = now(), notes = case when btrim(n.notes) = '' or position(n.notes in excluded.notes) > 0 then excluded.notes
          when position(excluded.notes in n.notes) > 0 then n.notes else left(n.notes || E'\n\n' || excluded.notes, 50000) end; end if;
    new.config := new.config - 'agent_notes';
  end if;
  return new;
end $$;
revoke all on function public.agreement_notes_apart() from public, anon, authenticated;
create trigger agreement_notes_apart before insert or update of config on public.agreements for each row execute function public.agreement_notes_apart();
update public.agreements set config = config where config ? 'agent_notes';

do $x$ declare d text; a text := 'outcome = p_outcome, agent_notes = p_notes, processed_at'; begin
  if md5((select prosrc from pg_proc where oid = 'public.agent_process_cancellation(uuid,text,text)'::regprocedure)) <> '13f5c28113924d1b8701c23196df6c40' then
    raise exception 'agent_process_cancellation has changed since 124 was written. Bring its new lines in first'; end if;
  d := pg_get_functiondef('public.agent_process_cancellation(uuid,text,text)'::regprocedure);
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception '124: agent_process_cancellation isn''t as expected'; end if;
  execute replace(d, a, 'outcome = p_outcome, processed_at');
  if exists (select 1 from public.cancellation_requests r where btrim(coalesce(r.agent_notes, '')) <> '' and not exists (select 1 from public.agreement_events e
    where e.agreement_id = r.agreement_id and e.kind in ('cancelled', 'cancellation_withdrawn') and e.detail->>'notes' = r.agent_notes)) then raise exception '124: a note about a request to cancel isn''t in the history'; end if;
  update public.cancellation_requests set agent_notes = null where agent_notes is not null;
end $x$;

  if coalesce(( (select config = '{"flat":"1"}' and answers = '{"pBed":"3"}' from public.agreements where id = a1) and (select notes = 'RB before' from public.agreement_notes where agreement_id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('what was there has gone across, and the terms are as they were'); end if;
  if coalesce(( (select config = '{"flat":"2"}' from public.agreements where id = a2) and not exists (select 1 from public.agreement_notes where agreement_id = a2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an empty one is no note'); end if;
  if coalesce(( not exists (select 1 from public.agreements where config ? 'agent_notes') and not exists (select 1 from public.cancellation_requests where agent_notes is not null)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor is any left on any agreement or request'); end if;
  if coalesce(( sigs = (select md5(coalesce(string_agg(s.id::text || s.snapshot::text, ',' order by s.id), '')) from public.signatures s)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('no signature changed'); end if;

  -- Tim, as his page does it
  execute 'set local role authenticated';
  select updated_at into was from public.agreements where id = a1;
  insert into public.agreement_notes (agreement_id, notes, updated_at) values (a1, 'RB new', now()) on conflict (agreement_id) do update set notes = excluded.notes, updated_at = excluded.updated_at;
  if coalesce(( (select notes = 'RB new' from public.agreement_notes where agreement_id = a1) and (select config = '{"flat":"1"}' from public.agreements where id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('he saves and reads them'); end if;
  -- a page opened before this, still saving them the old way, on a signed agreement
  update public.agreements set config = config || '{"agent_notes":"RB old page"}' where id = a1; if coalesce(( (select config = '{"flat":"1"}' from public.agreements where id = a1) and (select notes = E'RB new\n\nRB old page' from public.agreement_notes where agreement_id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an old page''s notes land in the right place, under what was there'); end if;
  update public.agreements set config = config || '{"agent_notes":"RB old page"}' where id = a1; if coalesce(( (select notes = E'RB new\n\nRB old page' from public.agreement_notes where agreement_id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('sent twice: there once'); end if;
  update public.agreements set config = config || jsonb_build_object('agent_notes', E'RB new\n\nRB old page, and more') where id = a1; if coalesce(( (select notes = E'RB new\n\nRB old page, and more' from public.agreement_notes where agreement_id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the same with more on the end is that'); end if;
  update public.agreement_notes set notes = 'RB old page' where agreement_id = a1;
  update public.agreements set config = config || '{"agent_notes":""}' where id = a1; if coalesce(( (select config = '{"flat":"1"}' from public.agreements where id = a1) and (select notes = 'RB old page' from public.agreement_notes where agreement_id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('an old page''s empty box takes nothing away'); end if;
  begin execute  format('update public.agreements set config = config || ''{"agent_notes":"x","flat":"9"}'' where id = %L', a1); bad := bad || E'\n' || upper('its terms are still fixed') || ' WAS ALLOWED'; exception when others then if position('has been signed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('its terms are still fixed') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; if coalesce(( (select notes = 'RB old page' from public.agreement_notes where agreement_id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and that left his notes alone'); end if;
  update public.agreements set config = config || '{"flat":"3"}' where id = a2; if coalesce(( (select config = '{"flat":"3"}' from public.agreements where id = a2)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('a draft saves as before'); end if;
  update public.agreement_notes set notes = '' where agreement_id = a1; if coalesce(( (select notes = '' from public.agreement_notes where agreement_id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('he can clear them'); end if; update public.agreement_notes set notes = 'RB private' where agreement_id = a1;

  -- the owner, signed in on their own phone
  perform set_config('request.jwt.claims', owner1, true);
  if coalesce(( (select config = '{"flat":"1"}' from public.agreements where id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner still reads the agreement, without them'); end if; if coalesce(( not exists (select 1 from public.agreement_notes)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and can''t see the notes at all'); end if;
  begin execute  format('insert into public.agreement_notes (agreement_id, notes) values (%L, ''x'')', a2); bad := bad || E'\n' || upper('nor write any') || ' WAS ALLOWED'; exception when others then if position('row-level security' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor write any') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; update public.agreement_notes set notes = 'x' where agreement_id = a1; get diagnostics n = row_count; if coalesce(( n = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor change them'); end if; delete from public.agreement_notes where agreement_id = a1; get diagnostics n = row_count; if coalesce(( n = 0), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor remove them'); end if;
  execute 'reset role'; execute 'set local role anon'; perform set_config('request.jwt.claims', '', true); begin execute  'select 1 from public.agreement_notes'; bad := bad || E'\n' || upper('nobody signed in') || ' WAS ALLOWED'; exception when others then if position('permission denied' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nobody signed in') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; execute 'reset role';

  -- a request to cancel: what he writes about the talk is his, in the history, and the rest is as it was
  perform set_config('request.jwt.claims', agent, true);
  insert into public.cancellation_requests (agreement_id, person_id, requested_by, acks, within_cooling_off) values (a1, p1, 'Robin Rbowner', '{}', false) returning id into r2; insert into public.cancellation_requests (agreement_id, person_id, requested_by, acks, within_cooling_off) values (a1, p1, 'Robin Rbowner', '{}', true) returning id into r3;
  execute 'set local role authenticated'; perform public.agent_process_cancellation(r2, 'continuing', 'RB happy again');
  if coalesce(( (select status = 'processed' and outcome = 'continuing' and agent_notes is null and processed_by = 'rb-agent@example.com' from public.cancellation_requests where id = r2) and (select status = 'signed' from public.agreements where id = a1)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('continuing: done, with nothing of his on their row'); end if;
  if coalesce(( exists (select 1 from public.agreement_events e join public.cancellation_requests r on r.id = r2 where e.agreement_id = a1 and e.kind = 'cancellation_withdrawn' and e.at = r.processed_at and e.detail->>'notes' = 'RB happy again')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and in his history, at the same moment, which is how his page finds it'); end if;
  perform public.agent_process_cancellation(r3, 'cancelled', 'RB moving away'); if coalesce(( (select status = 'cancelled' and ended_at is not null from public.agreements where id = a1) and (select agent_notes is null and outcome = 'cancelled' from public.cancellation_requests where id = r3) and exists (select 1 from public.agreement_events where agreement_id = a1 and kind = 'cancelled' and detail->>'notes' = 'RB moving away' and detail->>'within_cooling_off' = 'true')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('cancelled: the same'); end if;
  begin execute  format('select public.agent_process_cancellation(%L, ''cancelled'', ''x'')', r3); bad := bad || E'\n' || upper('twice') || ' WAS ALLOWED'; exception when others then if position('already processed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('twice') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end;
  perform set_config('request.jwt.claims', owner1, true); if coalesce(( (select count(*) = 3 and bool_and(agent_notes is null) from public.cancellation_requests)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the owner reads their own requests, and none of his notes'); end if; if coalesce(( not exists (select 1 from public.agreement_events)), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('and none of his history'); end if;
  begin execute  format('select public.agent_process_cancellation(%L, ''cancelled'', ''x'')', r3); bad := bad || E'\n' || upper('nor decides one') || ' WAS ALLOWED'; exception when others then if position('Not allowed' in sqlerrm) > 0 then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('nor decides one') || ' FAILED IN OTHER WORDS: ' || sqlerrm; end if; end; execute 'reset role';
  if coalesce(( not has_function_privilege('authenticated', 'public.agreement_notes_apart()', 'execute') and not has_function_privilege('anon', 'public.agreement_notes_apart()', 'execute')), false) then n_ok := n_ok + 1; else bad := bad || E'\n' || upper('the trigger''s function is nobody''s to call'); end if;

  if bad <> '' then raise exception 'ROLLBACK, SOMETHING IS WRONG (% right): %', n_ok, bad; end if;
  raise exception 'ROLLBACK % checks as expected, nothing kept.', n_ok;
end $t$;
