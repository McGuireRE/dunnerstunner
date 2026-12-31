-- Rollback test for migration 129 (the Sales library update looks back three months). tests/sales-look-back-rollback.js puts the migration and its undo inside
-- the block, so one statement applies them, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong. It only counts
-- what is already there and prints nothing from a real row. Every row it adds is invented (an agent, update runs, sales in Rbvale and Rbhill and two readers
-- on 029 9999 numbers) and undone with the rest. No email, and nothing is texted: the database only hands texts to the door, which never sees these.
-- Written for a run in January or February 2027: from March, 129 no longer opens November again, and two checks in piece 2 would say so in capitals.
-- On live, keep away from 9:45 to 10:30am (the day's texts) and from each quarter hour (the replies are read then): five minutes past one is a good time.
-- The two functions' "today" is read from a setting inside the test, so every day of the month can be tried on any day.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n_ok int := 0; msg text; j jsonb; agent text; f0 text; g0 text; r0 text; k0 text; s0 text; x text; id1 uuid; d text; seeded boolean := false; n_shut int; td date := (now() at time zone 'Pacific/Auckland')::date; id2 uuid; t0 timestamptz;
  z constant text := $q$(now() at time zone 'Pacific/Auckland')$q$; zt constant text := $q$(current_setting('t129.now')::timestamp)$q$; sig regprocedure;
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from public.sales_runs where status = 'running') then raise exception 'STOPPED: an update is running just now. Try again once it has finished'; end if;
  insert into public.agents (email, name) values ('rb-look-agent@example.com', 'RB Agent');
  agent := jsonb_build_object('sub', '00000000-0000-4000-8000-0000000000f1', 'email', 'rb-look-agent@example.com', 'role', 'authenticated', 'aal', 'aal2')::text;
  -- an empty copy gets the runs live holds in kind: November closed off on 10 December by the first run, a second run after it, and one on 1 January
  if not exists (select 1 from public.sales_runs) then
    seeded := true;
    insert into public.sales_runs (trigger, status, started_at, finished_at, created_at, from_month, to_month, added, months, closed_month, closed_at) values
      ('hand', 'finished', '2026-12-10 17:38+13', '2026-12-10 17:47+13', '2026-12-10 17:38+13', '2026-11-01', '2026-12-01', 5, '[{"month":"2026-11","agrees":true,"library_count":5,"reinz_total":5,"left_out":0,"removed":0,"left_out_why":""}]', '2026-11-01', '2026-12-10 17:47+13'),
      ('saturday', 'finished', '2026-12-13 16:29+13', '2026-12-13 16:35+13', '2026-12-13 16:29+13', '2026-11-01', '2026-12-01', 0, '[{"month":"2026-11","agrees":true,"library_count":5,"reinz_total":5,"left_out":0,"removed":0,"left_out_why":""}]', null, null),
      ('saturday', 'finished', '2027-01-01 08:26+13', '2027-01-01 08:32+13', '2027-01-01 08:26+13', '2026-12-01', '2027-01-01', 0, '[{"month":"2026-12","agrees":true,"library_count":5,"reinz_total":5,"left_out":0,"removed":0,"left_out_why":""}]', null, null);
  end if;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into g0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('agent_sales_run_start', 'agent_sales_run_finish', 'report_texts_run');
  select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into r0 from public.sales_runs q;
  select md5(string_agg((to_jsonb(q) - 'closed_month' - 'closed_at')::text, '|' order by q.id)) into k0 from public.sales_runs q;
  select md5(concat_ws('#', (select count(*) || ':' || md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.market_sales q), (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.sale_corrections q),
    (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.sale_removals q), (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.property_notes q))) into s0;

  -- ═══ piece 1: on, then off again: everything as it was ═══
  begin
    execute $mig$-- 129: the Sales library update looks back three months (Tim, 1 January 2027, 9:28am: "Look back 3 months"). REINZ keeps adding late sales:
-- 20 from October and November were missing on 1 January. Every update now re-reads this month and the three before it (it was this month and
-- last month, 062), and a month closes off after the 7th only once no later month's updates will re-read it: October in January, November in
-- February. The steps the run follows are in onboarding/SALES-UPDATE-RUN.md, changed with this.
--
-- With it, so a longer look-back never sends old news: a sale more than five weeks old is left out of the sale texts (Tim, 1 January 2027,
-- 11:11am, "yes, good on both", to "shall I leave sales more than five weeks old out of the sale texts?"). Counted from the sale's date, the one
-- the text gives, to the NZ day it was filed in the library: 35 days is texted, 36 is not. The day it was filed, not the day of the text, so a
-- text held up (the daily limit, or texts paused) still goes when it can. A sale filed with a wrong old date and corrected after that morning's
-- texts isn't texted later. Any sale, REINZ's or one added by hand. It is still in the library and in every report.
--
-- Three functions replaced, same arguments and grants: agent_sales_run_start (095's text), agent_sales_run_finish (062's text) and
-- report_texts_run (078's text), each with only the lines marked 129 changed. It stops if any has changed on live since. No new table, column
-- or function.
-- No sale, correction, note or removal is touched. One thing is written, in the run log only: a month closed off under the old rule that is
-- now being re-read again (November 2026, closed 10 December) is opened again, so the page doesn't call it closed while it still changes. Its
-- counts stay on that run's row, and it closes off again when its time comes. Undo: 129_sales_look_back_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.agent_sales_run_start(text)'::regprocedure)) <> 'e2ecb69b6bb6ccbf0cec46f85ba71c81'
     or md5(pg_get_functiondef('public.agent_sales_run_finish(uuid,jsonb)'::regprocedure)) <> '1f9f08aed6de471e0550bad7b701f0b1'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> 'a4dad9c9f8b418ba5c263e2cd119de5d' then
    raise exception 'agent_sales_run_start, agent_sales_run_finish or report_texts_run has changed since this was written. Nothing was changed';
  end if;
end $x$;

create or replace function public.agent_sales_run_start(p_trigger text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_trigger, '') not in ('saturday', 'request', 'hand') then raise exception 'Say how the update started: saturday, request or hand'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  if exists (select 1 from public.sales_runs where status = 'running') then
    raise exception 'An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).';
  end if;
  tm := date_trunc('month', td)::date; lm := (tm - interval '3 months')::date;   -- 129: this month and the three before it
  lm := least(lm, coalesce((select max(o.to_month) from public.sales_runs o where o.status = 'finished'), lm));   -- 095
  update public.sales_runs set status = 'running', started_at = now(), from_month = lm, to_month = tm
   where id = (select id from public.sales_runs where status = 'requested' order by created_at limit 1) returning * into r;
  if not found then
    insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values (p_trigger, 'running', now(), lm, tm) returning * into r;
  end if;
  return to_jsonb(r);
end $$;

create or replace function public.agent_sales_run_finish(p_id uuid, p_result jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; m jsonb; mo date; got date[] := '{}'; mj jsonb := '[]'::jsonb; tot integer; lo integer; why text; lib integer; rem integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; lm date; closes boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  select * into r from public.sales_runs where id = p_id for update;
  if not found then raise exception 'That update isn''t on record'; end if;
  -- a run the 3-hour sweep failed may still finish (an honest slow run), while no newer run has started and Tim hasn't ticked it
  if not (r.status = 'running' or (r.status = 'failed' and r.swept and r.seen_at is null
            and not exists (select 1 from public.sales_runs o where o.id <> r.id and o.started_at > r.started_at))) then
    raise exception 'That update isn''t running, so it can''t be finished';
  end if;
  if p_result is null or jsonb_typeof(p_result) <> 'object' then raise exception 'The result must be an object'; end if;
  if jsonb_typeof(p_result->'months') is distinct from 'array' then raise exception 'The result needs its list of months'; end if;
  for m in select x from jsonb_array_elements(p_result->'months') q(x) loop
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'month', '') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Each month needs its month, written YYYY-MM'; end if;
    mo := to_date(m->>'month' || '-01', 'YYYY-MM-DD');
    if mo < r.from_month or mo > r.to_month then raise exception 'The month % isn''t one this update re-read', m->>'month'; end if;
    if mo = any (got) then raise exception 'The month % is given twice', m->>'month'; end if;
    got := got || mo;
    tot := public.sales_run_int(m->'reinz_total', 'reinz_total', 100000, true);
    lo := coalesce(public.sales_run_int(m->'left_out', 'left_out', 100000, false), 0);
    if lo > tot then raise exception 'left_out can''t be more than reinz_total'; end if;
    why := left(btrim(regexp_replace(coalesce(case when jsonb_typeof(m->'left_out_why') = 'string' then m->>'left_out_why' end, ''), '\s+', ' ', 'g')), 300);
    select count(*) into lib from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= mo and s.sold_on < (mo + interval '1 month')::date;
    select count(*) into rem from public.sale_removals x where x.restored_at is null and x.sold_on >= mo and x.sold_on < (mo + interval '1 month')::date;
    mj := mj || jsonb_build_object('month', m->>'month', 'reinz_total', tot, 'left_out', lo, 'left_out_why', why, 'removed', rem, 'library_count', lib, 'agrees', lib = tot - lo - rem);
  end loop;
  -- after the 7th, the oldest month re-read closes off once (agree or not): next month's updates no longer re-read it
  lm := (date_trunc('month', td) - interval '3 months')::date;   -- 129: was last month; the same three months as agent_sales_run_start
  closes := extract(day from td) > 7 and lm = any (got) and not exists (select 1 from public.sales_runs o where o.status = 'finished' and o.closed_month = lm);
  update public.sales_runs set status = 'finished', finished_at = now(), months = mj, error = '',
      added = coalesce(public.sales_run_int(p_result->'added', 'added', 100000, false), 0),
      updated = coalesce(public.sales_run_int(p_result->'updated', 'updated', 100000, false), 0),
      unchanged = coalesce(public.sales_run_int(p_result->'unchanged', 'unchanged', 100000, false), 0),
      skipped = coalesce(public.sales_run_int(p_result->'skipped', 'skipped', 100000, false), 0),
      photos = coalesce(public.sales_run_int(p_result->'photos', 'photos', 1000000, false), 0),
      closed_month = case when closes then lm end, closed_at = case when closes then now() end
    where id = p_id returning * into r;
  return to_jsonb(r);
end $$;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  s public.report_signups; day interval := interval '23 hours 30 minutes';   -- 078: see report_text_cap
begin
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then return jsonb_build_object('on', false, 'texts', '[]'::jsonb); end if;
  -- (fourth review) the lock order (the top of this file): the run never waits for a row. Each update takes only the rows nobody holds
  -- (skip locked); a row held just now (an opened link, the card) is done by the next run.
  update public.report_texts set status = 'unchecked' where id in (select id from public.report_texts where status = 'waiting' and asked_at < now() - interval '7 days'
    for update skip locked);
  get diagnostics nunchecked = row_count;
  update public.text_log set status = 'unknown', error = 'No answer from the sender within an hour: it may have gone'   -- (review)
   where id in (select id from public.text_log where status = 'queued' and created_at < now() - interval '1 hour' for update skip locked);   -- (fourth review) skip locked
  update public.report_texts x set seen_to = greatest(x.seen_to, x.pending_to), last_text_at = coalesce(x.last_text_at, now()), pending_to = null   -- (review) as if it went
   where x.id in (select id from public.report_texts where pending_to is not null for update skip locked)   -- (fourth review) skip locked
     and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = x.id and g.status = 'queued');
  -- each proven write its own step: report_text_proven takes the sign-up and request rows (and Tim's) without waiting, so a busy one is
  -- skipped (fourth review: the run holds request rows from the updates above, and never waits here for a sign-up an opened link holds)
  for r in select * from public.report_texts where status = 'checked' and proven_at is null loop
    begin
      if public.report_text_proven(r.id) then nproven := nproven + 1; end if;
    exception when lock_not_available then null;   -- Tim is on that lead, or the link is being opened, just now: tomorrow's run tries again
    end;
  end loop;
  -- (third review) held (the replies read last were starved: a STOP may be missed): nothing is sent until a read comes back clean.
  -- (fourth review) Or held as stale (no clean read in 2 hours): Tim's email handed over once a day (stale), and why (hold).
  if public.report_texts_held() then
    return jsonb_build_object('on', true, 'held', true, 'hold', public.report_texts_hold(), 'texts', '[]'::jsonb, 'unchecked', nunchecked, 'proven', nproven)
      || case when public.report_texts_hold() = 'stale' then jsonb_build_object('stale', public.report_texts_stale_tell()) else '{}'::jsonb end;
  end if;
  perform public.report_cache_fresh();
  select c.rows, c.built_at into rows_, built from public.report_cache c where c.id = 1;
  -- 078: first texts owed to the sale texts' own sign-ups, before the day's sale texts: kept while the day's texts were used up, or their
  -- text did not go (the last one tried failed; at most 3 tries that failed at the sender). A sign-up held just now is left for the next run; never waits for a row.
  for s in select x.* from public.report_signups x where x.email is null and x.opened_at is null
      and exists (select 1 from public.report_texts t where t.signup_id = x.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked')
        and coalesce((select g.status from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' order by g.created_at desc, g.status = 'failed' limit 1), 'failed') = 'failed'
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3)
      order by x.created_at, x.id for update of x skip locked loop
    if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;
    select * into r from public.report_texts t where t.signup_id = s.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked') for update skip locked;
    -- read again now theirs is held: the number asked us to stop, or meanwhile stopped or turned its texts on through another sign-up
    if r.id is null or public.text_stopped(r.mobile_e164)
       or public.report_text_page_stopped(r.mobile_e164)
       or exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = r.mobile_e164 and x.status = 'checked') then continue; end if;
    if not public.report_text_first_ok(r.mobile_e164, day) then continue; end if;
    cap := public.report_text_cap(day);
    if cap is not null then tell := cap; exit; end if;
    out := out || public.report_text_first(s.id, r.id);
  end loop;
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- (review) one daily text a number a day
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    subs := public.report_text_subs_all(r.suburbs);   -- 077 (review): every suburb they chose, worked out once (in the query below it ran again for every sale)
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > r.seen_to and m.created_at <= built
             -- 129: never a sale that was already more than five weeks old on the day it was filed here (the date the text gives, NZ days)
             and (m.created_at at time zone 'Pacific/Auckland')::date - (e->>3)::date <= 35
             -- 077 (second review): never a sale this number has been texted already (from any sign-up)
             and not exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and m.id = any (g.sale_ids))) q;
    if jsonb_array_length(sales) = 0 then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;
      continue;
    end if;
    cap := public.report_text_cap(day);   -- 078
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(r.suburbs, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(r.suburbs, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$;

-- the months being re-read again are open again
update public.sales_runs set closed_month = null, closed_at = null
 where closed_month >= (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '3 months')::date;$mig$;
    if exists (select 1 from public.sales_runs where closed_month >= (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '3 months')::date) then bad := bad || 'A MONTH STILL RE-READ IS CALLED CLOSED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg((to_jsonb(q) - 'closed_month' - 'closed_at')::text, '|' order by q.id)) into x from public.sales_runs q;
    if x is distinct from k0 then bad := bad || 'A RUN CHANGED IN MORE THAN ITS CLOSED MONTH; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname not in ('agent_sales_run_start', 'agent_sales_run_finish', 'report_texts_run');
    if x is distinct from g0 then bad := bad || 'ANOTHER FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    if has_function_privilege('anon', 'public.agent_sales_run_start(text)', 'execute') or has_function_privilege('anon', 'public.agent_sales_run_finish(uuid,jsonb)', 'execute')
       or not has_function_privilege('authenticated', 'public.agent_sales_run_start(text)', 'execute') or not has_function_privilege('authenticated', 'public.agent_sales_run_finish(uuid,jsonb)', 'execute')
       or has_function_privilege('anon', 'public.report_texts_run()', 'execute') or has_function_privilege('authenticated', 'public.report_texts_run()', 'execute') or not has_function_privilege('service_role', 'public.report_texts_run()', 'execute') then bad := bad || 'WHO MAY RUN THEM CHANGED; '; else n_ok := n_ok + 1; end if;
    begin execute $mig$-- 129: the Sales library update looks back three months (Tim, 1 January 2027, 9:28am: "Look back 3 months"). REINZ keeps adding late sales:
-- 20 from October and November were missing on 1 January. Every update now re-reads this month and the three before it (it was this month and
-- last month, 062), and a month closes off after the 7th only once no later month's updates will re-read it: October in January, November in
-- February. The steps the run follows are in onboarding/SALES-UPDATE-RUN.md, changed with this.
--
-- With it, so a longer look-back never sends old news: a sale more than five weeks old is left out of the sale texts (Tim, 1 January 2027,
-- 11:11am, "yes, good on both", to "shall I leave sales more than five weeks old out of the sale texts?"). Counted from the sale's date, the one
-- the text gives, to the NZ day it was filed in the library: 35 days is texted, 36 is not. The day it was filed, not the day of the text, so a
-- text held up (the daily limit, or texts paused) still goes when it can. A sale filed with a wrong old date and corrected after that morning's
-- texts isn't texted later. Any sale, REINZ's or one added by hand. It is still in the library and in every report.
--
-- Three functions replaced, same arguments and grants: agent_sales_run_start (095's text), agent_sales_run_finish (062's text) and
-- report_texts_run (078's text), each with only the lines marked 129 changed. It stops if any has changed on live since. No new table, column
-- or function.
-- No sale, correction, note or removal is touched. One thing is written, in the run log only: a month closed off under the old rule that is
-- now being re-read again (November 2026, closed 10 December) is opened again, so the page doesn't call it closed while it still changes. Its
-- counts stay on that run's row, and it closes off again when its time comes. Undo: 129_sales_look_back_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.agent_sales_run_start(text)'::regprocedure)) <> 'e2ecb69b6bb6ccbf0cec46f85ba71c81'
     or md5(pg_get_functiondef('public.agent_sales_run_finish(uuid,jsonb)'::regprocedure)) <> '1f9f08aed6de471e0550bad7b701f0b1'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> 'a4dad9c9f8b418ba5c263e2cd119de5d' then
    raise exception 'agent_sales_run_start, agent_sales_run_finish or report_texts_run has changed since this was written. Nothing was changed';
  end if;
end $x$;

create or replace function public.agent_sales_run_start(p_trigger text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_trigger, '') not in ('saturday', 'request', 'hand') then raise exception 'Say how the update started: saturday, request or hand'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  if exists (select 1 from public.sales_runs where status = 'running') then
    raise exception 'An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).';
  end if;
  tm := date_trunc('month', td)::date; lm := (tm - interval '3 months')::date;   -- 129: this month and the three before it
  lm := least(lm, coalesce((select max(o.to_month) from public.sales_runs o where o.status = 'finished'), lm));   -- 095
  update public.sales_runs set status = 'running', started_at = now(), from_month = lm, to_month = tm
   where id = (select id from public.sales_runs where status = 'requested' order by created_at limit 1) returning * into r;
  if not found then
    insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values (p_trigger, 'running', now(), lm, tm) returning * into r;
  end if;
  return to_jsonb(r);
end $$;

create or replace function public.agent_sales_run_finish(p_id uuid, p_result jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; m jsonb; mo date; got date[] := '{}'; mj jsonb := '[]'::jsonb; tot integer; lo integer; why text; lib integer; rem integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; lm date; closes boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  select * into r from public.sales_runs where id = p_id for update;
  if not found then raise exception 'That update isn''t on record'; end if;
  -- a run the 3-hour sweep failed may still finish (an honest slow run), while no newer run has started and Tim hasn't ticked it
  if not (r.status = 'running' or (r.status = 'failed' and r.swept and r.seen_at is null
            and not exists (select 1 from public.sales_runs o where o.id <> r.id and o.started_at > r.started_at))) then
    raise exception 'That update isn''t running, so it can''t be finished';
  end if;
  if p_result is null or jsonb_typeof(p_result) <> 'object' then raise exception 'The result must be an object'; end if;
  if jsonb_typeof(p_result->'months') is distinct from 'array' then raise exception 'The result needs its list of months'; end if;
  for m in select x from jsonb_array_elements(p_result->'months') q(x) loop
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'month', '') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Each month needs its month, written YYYY-MM'; end if;
    mo := to_date(m->>'month' || '-01', 'YYYY-MM-DD');
    if mo < r.from_month or mo > r.to_month then raise exception 'The month % isn''t one this update re-read', m->>'month'; end if;
    if mo = any (got) then raise exception 'The month % is given twice', m->>'month'; end if;
    got := got || mo;
    tot := public.sales_run_int(m->'reinz_total', 'reinz_total', 100000, true);
    lo := coalesce(public.sales_run_int(m->'left_out', 'left_out', 100000, false), 0);
    if lo > tot then raise exception 'left_out can''t be more than reinz_total'; end if;
    why := left(btrim(regexp_replace(coalesce(case when jsonb_typeof(m->'left_out_why') = 'string' then m->>'left_out_why' end, ''), '\s+', ' ', 'g')), 300);
    select count(*) into lib from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= mo and s.sold_on < (mo + interval '1 month')::date;
    select count(*) into rem from public.sale_removals x where x.restored_at is null and x.sold_on >= mo and x.sold_on < (mo + interval '1 month')::date;
    mj := mj || jsonb_build_object('month', m->>'month', 'reinz_total', tot, 'left_out', lo, 'left_out_why', why, 'removed', rem, 'library_count', lib, 'agrees', lib = tot - lo - rem);
  end loop;
  -- after the 7th, the oldest month re-read closes off once (agree or not): next month's updates no longer re-read it
  lm := (date_trunc('month', td) - interval '3 months')::date;   -- 129: was last month; the same three months as agent_sales_run_start
  closes := extract(day from td) > 7 and lm = any (got) and not exists (select 1 from public.sales_runs o where o.status = 'finished' and o.closed_month = lm);
  update public.sales_runs set status = 'finished', finished_at = now(), months = mj, error = '',
      added = coalesce(public.sales_run_int(p_result->'added', 'added', 100000, false), 0),
      updated = coalesce(public.sales_run_int(p_result->'updated', 'updated', 100000, false), 0),
      unchanged = coalesce(public.sales_run_int(p_result->'unchanged', 'unchanged', 100000, false), 0),
      skipped = coalesce(public.sales_run_int(p_result->'skipped', 'skipped', 100000, false), 0),
      photos = coalesce(public.sales_run_int(p_result->'photos', 'photos', 1000000, false), 0),
      closed_month = case when closes then lm end, closed_at = case when closes then now() end
    where id = p_id returning * into r;
  return to_jsonb(r);
end $$;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  s public.report_signups; day interval := interval '23 hours 30 minutes';   -- 078: see report_text_cap
begin
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then return jsonb_build_object('on', false, 'texts', '[]'::jsonb); end if;
  -- (fourth review) the lock order (the top of this file): the run never waits for a row. Each update takes only the rows nobody holds
  -- (skip locked); a row held just now (an opened link, the card) is done by the next run.
  update public.report_texts set status = 'unchecked' where id in (select id from public.report_texts where status = 'waiting' and asked_at < now() - interval '7 days'
    for update skip locked);
  get diagnostics nunchecked = row_count;
  update public.text_log set status = 'unknown', error = 'No answer from the sender within an hour: it may have gone'   -- (review)
   where id in (select id from public.text_log where status = 'queued' and created_at < now() - interval '1 hour' for update skip locked);   -- (fourth review) skip locked
  update public.report_texts x set seen_to = greatest(x.seen_to, x.pending_to), last_text_at = coalesce(x.last_text_at, now()), pending_to = null   -- (review) as if it went
   where x.id in (select id from public.report_texts where pending_to is not null for update skip locked)   -- (fourth review) skip locked
     and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = x.id and g.status = 'queued');
  -- each proven write its own step: report_text_proven takes the sign-up and request rows (and Tim's) without waiting, so a busy one is
  -- skipped (fourth review: the run holds request rows from the updates above, and never waits here for a sign-up an opened link holds)
  for r in select * from public.report_texts where status = 'checked' and proven_at is null loop
    begin
      if public.report_text_proven(r.id) then nproven := nproven + 1; end if;
    exception when lock_not_available then null;   -- Tim is on that lead, or the link is being opened, just now: tomorrow's run tries again
    end;
  end loop;
  -- (third review) held (the replies read last were starved: a STOP may be missed): nothing is sent until a read comes back clean.
  -- (fourth review) Or held as stale (no clean read in 2 hours): Tim's email handed over once a day (stale), and why (hold).
  if public.report_texts_held() then
    return jsonb_build_object('on', true, 'held', true, 'hold', public.report_texts_hold(), 'texts', '[]'::jsonb, 'unchecked', nunchecked, 'proven', nproven)
      || case when public.report_texts_hold() = 'stale' then jsonb_build_object('stale', public.report_texts_stale_tell()) else '{}'::jsonb end;
  end if;
  perform public.report_cache_fresh();
  select c.rows, c.built_at into rows_, built from public.report_cache c where c.id = 1;
  -- 078: first texts owed to the sale texts' own sign-ups, before the day's sale texts: kept while the day's texts were used up, or their
  -- text did not go (the last one tried failed; at most 3 tries that failed at the sender). A sign-up held just now is left for the next run; never waits for a row.
  for s in select x.* from public.report_signups x where x.email is null and x.opened_at is null
      and exists (select 1 from public.report_texts t where t.signup_id = x.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked')
        and coalesce((select g.status from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' order by g.created_at desc, g.status = 'failed' limit 1), 'failed') = 'failed'
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3)
      order by x.created_at, x.id for update of x skip locked loop
    if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;
    select * into r from public.report_texts t where t.signup_id = s.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked') for update skip locked;
    -- read again now theirs is held: the number asked us to stop, or meanwhile stopped or turned its texts on through another sign-up
    if r.id is null or public.text_stopped(r.mobile_e164)
       or public.report_text_page_stopped(r.mobile_e164)
       or exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = r.mobile_e164 and x.status = 'checked') then continue; end if;
    if not public.report_text_first_ok(r.mobile_e164, day) then continue; end if;
    cap := public.report_text_cap(day);
    if cap is not null then tell := cap; exit; end if;
    out := out || public.report_text_first(s.id, r.id);
  end loop;
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- (review) one daily text a number a day
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    subs := public.report_text_subs_all(r.suburbs);   -- 077 (review): every suburb they chose, worked out once (in the query below it ran again for every sale)
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > r.seen_to and m.created_at <= built
             -- 129: never a sale that was already more than five weeks old on the day it was filed here (the date the text gives, NZ days)
             and (m.created_at at time zone 'Pacific/Auckland')::date - (e->>3)::date <= 35
             -- 077 (second review): never a sale this number has been texted already (from any sign-up)
             and not exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and m.id = any (g.sale_ids))) q;
    if jsonb_array_length(sales) = 0 then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;
      continue;
    end if;
    cap := public.report_text_cap(day);   -- 078
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(r.suburbs, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(r.suburbs, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$;

-- the months being re-read again are open again
update public.sales_runs set closed_month = null, closed_at = null
 where closed_month >= (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '3 months')::date;$mig$; bad := bad || 'IT WENT ON TWICE; '; exception when others then if sqlerrm like '%Nothing was changed%' then n_ok := n_ok + 1; else bad := bad || 'TWICE: ' || sqlerrm || '; '; end if; end;
    execute $und$-- Undo of 129: updates re-read this month and last month again, and last month closes off after the 7th, and the sale texts take any newly
-- filed sale, however old. The three functions go back to their text before 129 (095's, 062's and 078's). No sale is touched: late sales already filed stay. Then the months the old rule would have closed by now
-- are closed again, each on the first finished run after the 7th of the next month that re-read it, as the old rule did (November 2026: the
-- run of 10 December), so the page reads as it did. A run that has closed a month under 129 keeps that one.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.agent_sales_run_start(text)'::regprocedure)) <> '02357e6632fe6f513a76970bc465eb64'
     or md5(pg_get_functiondef('public.agent_sales_run_finish(uuid,jsonb)'::regprocedure)) <> '966277af3fd002da0714796a4427c230'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> '2f942cd4c1bf2565b54f37d6921ae04f' then
    raise exception 'agent_sales_run_start, agent_sales_run_finish or report_texts_run has changed again since 129. Nothing was undone: take it out by hand';
  end if;
end $x$;

create or replace function public.agent_sales_run_start(p_trigger text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_trigger, '') not in ('saturday', 'request', 'hand') then raise exception 'Say how the update started: saturday, request or hand'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  if exists (select 1 from public.sales_runs where status = 'running') then
    raise exception 'An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).';
  end if;
  tm := date_trunc('month', td)::date; lm := (tm - interval '1 month')::date;
  lm := least(lm, coalesce((select max(o.to_month) from public.sales_runs o where o.status = 'finished'), lm));   -- 095
  update public.sales_runs set status = 'running', started_at = now(), from_month = lm, to_month = tm
   where id = (select id from public.sales_runs where status = 'requested' order by created_at limit 1) returning * into r;
  if not found then
    insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values (p_trigger, 'running', now(), lm, tm) returning * into r;
  end if;
  return to_jsonb(r);
end $$;

create or replace function public.agent_sales_run_finish(p_id uuid, p_result jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; m jsonb; mo date; got date[] := '{}'; mj jsonb := '[]'::jsonb; tot integer; lo integer; why text; lib integer; rem integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; lm date; closes boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  select * into r from public.sales_runs where id = p_id for update;
  if not found then raise exception 'That update isn''t on record'; end if;
  -- a run the 3-hour sweep failed may still finish (an honest slow run), while no newer run has started and Tim hasn't ticked it
  if not (r.status = 'running' or (r.status = 'failed' and r.swept and r.seen_at is null
            and not exists (select 1 from public.sales_runs o where o.id <> r.id and o.started_at > r.started_at))) then
    raise exception 'That update isn''t running, so it can''t be finished';
  end if;
  if p_result is null or jsonb_typeof(p_result) <> 'object' then raise exception 'The result must be an object'; end if;
  if jsonb_typeof(p_result->'months') is distinct from 'array' then raise exception 'The result needs its list of months'; end if;
  for m in select x from jsonb_array_elements(p_result->'months') q(x) loop
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'month', '') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Each month needs its month, written YYYY-MM'; end if;
    mo := to_date(m->>'month' || '-01', 'YYYY-MM-DD');
    if mo < r.from_month or mo > r.to_month then raise exception 'The month % isn''t one this update re-read', m->>'month'; end if;
    if mo = any (got) then raise exception 'The month % is given twice', m->>'month'; end if;
    got := got || mo;
    tot := public.sales_run_int(m->'reinz_total', 'reinz_total', 100000, true);
    lo := coalesce(public.sales_run_int(m->'left_out', 'left_out', 100000, false), 0);
    if lo > tot then raise exception 'left_out can''t be more than reinz_total'; end if;
    why := left(btrim(regexp_replace(coalesce(case when jsonb_typeof(m->'left_out_why') = 'string' then m->>'left_out_why' end, ''), '\s+', ' ', 'g')), 300);
    select count(*) into lib from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= mo and s.sold_on < (mo + interval '1 month')::date;
    select count(*) into rem from public.sale_removals x where x.restored_at is null and x.sold_on >= mo and x.sold_on < (mo + interval '1 month')::date;
    mj := mj || jsonb_build_object('month', m->>'month', 'reinz_total', tot, 'left_out', lo, 'left_out_why', why, 'removed', rem, 'library_count', lib, 'agrees', lib = tot - lo - rem);
  end loop;
  -- after the 7th, last month closes off once (agree or not): the next re-read is the last one REINZ's late entries get
  lm := (date_trunc('month', td) - interval '1 month')::date;
  closes := extract(day from td) > 7 and lm = any (got) and not exists (select 1 from public.sales_runs o where o.status = 'finished' and o.closed_month = lm);
  update public.sales_runs set status = 'finished', finished_at = now(), months = mj, error = '',
      added = coalesce(public.sales_run_int(p_result->'added', 'added', 100000, false), 0),
      updated = coalesce(public.sales_run_int(p_result->'updated', 'updated', 100000, false), 0),
      unchanged = coalesce(public.sales_run_int(p_result->'unchanged', 'unchanged', 100000, false), 0),
      skipped = coalesce(public.sales_run_int(p_result->'skipped', 'skipped', 100000, false), 0),
      photos = coalesce(public.sales_run_int(p_result->'photos', 'photos', 1000000, false), 0),
      closed_month = case when closes then lm end, closed_at = case when closes then now() end
    where id = p_id returning * into r;
  return to_jsonb(r);
end $$;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  s public.report_signups; day interval := interval '23 hours 30 minutes';   -- 078: see report_text_cap
begin
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then return jsonb_build_object('on', false, 'texts', '[]'::jsonb); end if;
  -- (fourth review) the lock order (the top of this file): the run never waits for a row. Each update takes only the rows nobody holds
  -- (skip locked); a row held just now (an opened link, the card) is done by the next run.
  update public.report_texts set status = 'unchecked' where id in (select id from public.report_texts where status = 'waiting' and asked_at < now() - interval '7 days'
    for update skip locked);
  get diagnostics nunchecked = row_count;
  update public.text_log set status = 'unknown', error = 'No answer from the sender within an hour: it may have gone'   -- (review)
   where id in (select id from public.text_log where status = 'queued' and created_at < now() - interval '1 hour' for update skip locked);   -- (fourth review) skip locked
  update public.report_texts x set seen_to = greatest(x.seen_to, x.pending_to), last_text_at = coalesce(x.last_text_at, now()), pending_to = null   -- (review) as if it went
   where x.id in (select id from public.report_texts where pending_to is not null for update skip locked)   -- (fourth review) skip locked
     and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = x.id and g.status = 'queued');
  -- each proven write its own step: report_text_proven takes the sign-up and request rows (and Tim's) without waiting, so a busy one is
  -- skipped (fourth review: the run holds request rows from the updates above, and never waits here for a sign-up an opened link holds)
  for r in select * from public.report_texts where status = 'checked' and proven_at is null loop
    begin
      if public.report_text_proven(r.id) then nproven := nproven + 1; end if;
    exception when lock_not_available then null;   -- Tim is on that lead, or the link is being opened, just now: tomorrow's run tries again
    end;
  end loop;
  -- (third review) held (the replies read last were starved: a STOP may be missed): nothing is sent until a read comes back clean.
  -- (fourth review) Or held as stale (no clean read in 2 hours): Tim's email handed over once a day (stale), and why (hold).
  if public.report_texts_held() then
    return jsonb_build_object('on', true, 'held', true, 'hold', public.report_texts_hold(), 'texts', '[]'::jsonb, 'unchecked', nunchecked, 'proven', nproven)
      || case when public.report_texts_hold() = 'stale' then jsonb_build_object('stale', public.report_texts_stale_tell()) else '{}'::jsonb end;
  end if;
  perform public.report_cache_fresh();
  select c.rows, c.built_at into rows_, built from public.report_cache c where c.id = 1;
  -- 078: first texts owed to the sale texts' own sign-ups, before the day's sale texts: kept while the day's texts were used up, or their
  -- text did not go (the last one tried failed; at most 3 tries that failed at the sender). A sign-up held just now is left for the next run; never waits for a row.
  for s in select x.* from public.report_signups x where x.email is null and x.opened_at is null
      and exists (select 1 from public.report_texts t where t.signup_id = x.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked')
        and coalesce((select g.status from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' order by g.created_at desc, g.status = 'failed' limit 1), 'failed') = 'failed'
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3)
      order by x.created_at, x.id for update of x skip locked loop
    if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;
    select * into r from public.report_texts t where t.signup_id = s.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked') for update skip locked;
    -- read again now theirs is held: the number asked us to stop, or meanwhile stopped or turned its texts on through another sign-up
    if r.id is null or public.text_stopped(r.mobile_e164)
       or public.report_text_page_stopped(r.mobile_e164)
       or exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = r.mobile_e164 and x.status = 'checked') then continue; end if;
    if not public.report_text_first_ok(r.mobile_e164, day) then continue; end if;
    cap := public.report_text_cap(day);
    if cap is not null then tell := cap; exit; end if;
    out := out || public.report_text_first(s.id, r.id);
  end loop;
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- (review) one daily text a number a day
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    subs := public.report_text_subs_all(r.suburbs);   -- 077 (review): every suburb they chose, worked out once (in the query below it ran again for every sale)
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > r.seen_to and m.created_at <= built
             -- 077 (second review): never a sale this number has been texted already (from any sign-up)
             and not exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and m.id = any (g.sale_ids))) q;
    if jsonb_array_length(sales) = 0 then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;
      continue;
    end if;
    cap := public.report_text_cap(day);   -- 078
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(r.suburbs, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(r.suburbs, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$;

do $x$ declare mo date; tm date := date_trunc('month', now() at time zone 'Pacific/Auckland')::date; begin
  for i in reverse 3..1 loop
    mo := (tm - make_interval(months => i))::date;
    if exists (select 1 from public.sales_runs where closed_month = mo) then continue; end if;
    update public.sales_runs set closed_month = mo, closed_at = finished_at where id = (
      select r.id from public.sales_runs r where r.status = 'finished' and r.closed_month is null and r.months @> jsonb_build_array(jsonb_build_object('month', to_char(mo, 'YYYY-MM')))
         and date_trunc('month', r.finished_at at time zone 'Pacific/Auckland')::date = (mo + interval '1 month')::date and extract(day from r.finished_at at time zone 'Pacific/Auckland') > 7
       order by r.finished_at, r.id limit 1);
  end loop;
end $x$;$und$;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
    if x is distinct from f0 then bad := bad || 'THE UNDO LEFT A FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) into x from public.sales_runs q;
    if x is distinct from r0 then bad := bad || 'THE UNDO LEFT THE RUN LOG CHANGED; '; else n_ok := n_ok + 1; end if;
    begin execute $und$-- Undo of 129: updates re-read this month and last month again, and last month closes off after the 7th, and the sale texts take any newly
-- filed sale, however old. The three functions go back to their text before 129 (095's, 062's and 078's). No sale is touched: late sales already filed stay. Then the months the old rule would have closed by now
-- are closed again, each on the first finished run after the 7th of the next month that re-read it, as the old rule did (November 2026: the
-- run of 10 December), so the page reads as it did. A run that has closed a month under 129 keeps that one.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.agent_sales_run_start(text)'::regprocedure)) <> '02357e6632fe6f513a76970bc465eb64'
     or md5(pg_get_functiondef('public.agent_sales_run_finish(uuid,jsonb)'::regprocedure)) <> '966277af3fd002da0714796a4427c230'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> '2f942cd4c1bf2565b54f37d6921ae04f' then
    raise exception 'agent_sales_run_start, agent_sales_run_finish or report_texts_run has changed again since 129. Nothing was undone: take it out by hand';
  end if;
end $x$;

create or replace function public.agent_sales_run_start(p_trigger text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_trigger, '') not in ('saturday', 'request', 'hand') then raise exception 'Say how the update started: saturday, request or hand'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  if exists (select 1 from public.sales_runs where status = 'running') then
    raise exception 'An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).';
  end if;
  tm := date_trunc('month', td)::date; lm := (tm - interval '1 month')::date;
  lm := least(lm, coalesce((select max(o.to_month) from public.sales_runs o where o.status = 'finished'), lm));   -- 095
  update public.sales_runs set status = 'running', started_at = now(), from_month = lm, to_month = tm
   where id = (select id from public.sales_runs where status = 'requested' order by created_at limit 1) returning * into r;
  if not found then
    insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values (p_trigger, 'running', now(), lm, tm) returning * into r;
  end if;
  return to_jsonb(r);
end $$;

create or replace function public.agent_sales_run_finish(p_id uuid, p_result jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; m jsonb; mo date; got date[] := '{}'; mj jsonb := '[]'::jsonb; tot integer; lo integer; why text; lib integer; rem integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; lm date; closes boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  select * into r from public.sales_runs where id = p_id for update;
  if not found then raise exception 'That update isn''t on record'; end if;
  -- a run the 3-hour sweep failed may still finish (an honest slow run), while no newer run has started and Tim hasn't ticked it
  if not (r.status = 'running' or (r.status = 'failed' and r.swept and r.seen_at is null
            and not exists (select 1 from public.sales_runs o where o.id <> r.id and o.started_at > r.started_at))) then
    raise exception 'That update isn''t running, so it can''t be finished';
  end if;
  if p_result is null or jsonb_typeof(p_result) <> 'object' then raise exception 'The result must be an object'; end if;
  if jsonb_typeof(p_result->'months') is distinct from 'array' then raise exception 'The result needs its list of months'; end if;
  for m in select x from jsonb_array_elements(p_result->'months') q(x) loop
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'month', '') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Each month needs its month, written YYYY-MM'; end if;
    mo := to_date(m->>'month' || '-01', 'YYYY-MM-DD');
    if mo < r.from_month or mo > r.to_month then raise exception 'The month % isn''t one this update re-read', m->>'month'; end if;
    if mo = any (got) then raise exception 'The month % is given twice', m->>'month'; end if;
    got := got || mo;
    tot := public.sales_run_int(m->'reinz_total', 'reinz_total', 100000, true);
    lo := coalesce(public.sales_run_int(m->'left_out', 'left_out', 100000, false), 0);
    if lo > tot then raise exception 'left_out can''t be more than reinz_total'; end if;
    why := left(btrim(regexp_replace(coalesce(case when jsonb_typeof(m->'left_out_why') = 'string' then m->>'left_out_why' end, ''), '\s+', ' ', 'g')), 300);
    select count(*) into lib from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= mo and s.sold_on < (mo + interval '1 month')::date;
    select count(*) into rem from public.sale_removals x where x.restored_at is null and x.sold_on >= mo and x.sold_on < (mo + interval '1 month')::date;
    mj := mj || jsonb_build_object('month', m->>'month', 'reinz_total', tot, 'left_out', lo, 'left_out_why', why, 'removed', rem, 'library_count', lib, 'agrees', lib = tot - lo - rem);
  end loop;
  -- after the 7th, last month closes off once (agree or not): the next re-read is the last one REINZ's late entries get
  lm := (date_trunc('month', td) - interval '1 month')::date;
  closes := extract(day from td) > 7 and lm = any (got) and not exists (select 1 from public.sales_runs o where o.status = 'finished' and o.closed_month = lm);
  update public.sales_runs set status = 'finished', finished_at = now(), months = mj, error = '',
      added = coalesce(public.sales_run_int(p_result->'added', 'added', 100000, false), 0),
      updated = coalesce(public.sales_run_int(p_result->'updated', 'updated', 100000, false), 0),
      unchanged = coalesce(public.sales_run_int(p_result->'unchanged', 'unchanged', 100000, false), 0),
      skipped = coalesce(public.sales_run_int(p_result->'skipped', 'skipped', 100000, false), 0),
      photos = coalesce(public.sales_run_int(p_result->'photos', 'photos', 1000000, false), 0),
      closed_month = case when closes then lm end, closed_at = case when closes then now() end
    where id = p_id returning * into r;
  return to_jsonb(r);
end $$;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  s public.report_signups; day interval := interval '23 hours 30 minutes';   -- 078: see report_text_cap
begin
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then return jsonb_build_object('on', false, 'texts', '[]'::jsonb); end if;
  -- (fourth review) the lock order (the top of this file): the run never waits for a row. Each update takes only the rows nobody holds
  -- (skip locked); a row held just now (an opened link, the card) is done by the next run.
  update public.report_texts set status = 'unchecked' where id in (select id from public.report_texts where status = 'waiting' and asked_at < now() - interval '7 days'
    for update skip locked);
  get diagnostics nunchecked = row_count;
  update public.text_log set status = 'unknown', error = 'No answer from the sender within an hour: it may have gone'   -- (review)
   where id in (select id from public.text_log where status = 'queued' and created_at < now() - interval '1 hour' for update skip locked);   -- (fourth review) skip locked
  update public.report_texts x set seen_to = greatest(x.seen_to, x.pending_to), last_text_at = coalesce(x.last_text_at, now()), pending_to = null   -- (review) as if it went
   where x.id in (select id from public.report_texts where pending_to is not null for update skip locked)   -- (fourth review) skip locked
     and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = x.id and g.status = 'queued');
  -- each proven write its own step: report_text_proven takes the sign-up and request rows (and Tim's) without waiting, so a busy one is
  -- skipped (fourth review: the run holds request rows from the updates above, and never waits here for a sign-up an opened link holds)
  for r in select * from public.report_texts where status = 'checked' and proven_at is null loop
    begin
      if public.report_text_proven(r.id) then nproven := nproven + 1; end if;
    exception when lock_not_available then null;   -- Tim is on that lead, or the link is being opened, just now: tomorrow's run tries again
    end;
  end loop;
  -- (third review) held (the replies read last were starved: a STOP may be missed): nothing is sent until a read comes back clean.
  -- (fourth review) Or held as stale (no clean read in 2 hours): Tim's email handed over once a day (stale), and why (hold).
  if public.report_texts_held() then
    return jsonb_build_object('on', true, 'held', true, 'hold', public.report_texts_hold(), 'texts', '[]'::jsonb, 'unchecked', nunchecked, 'proven', nproven)
      || case when public.report_texts_hold() = 'stale' then jsonb_build_object('stale', public.report_texts_stale_tell()) else '{}'::jsonb end;
  end if;
  perform public.report_cache_fresh();
  select c.rows, c.built_at into rows_, built from public.report_cache c where c.id = 1;
  -- 078: first texts owed to the sale texts' own sign-ups, before the day's sale texts: kept while the day's texts were used up, or their
  -- text did not go (the last one tried failed; at most 3 tries that failed at the sender). A sign-up held just now is left for the next run; never waits for a row.
  for s in select x.* from public.report_signups x where x.email is null and x.opened_at is null
      and exists (select 1 from public.report_texts t where t.signup_id = x.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked')
        and coalesce((select g.status from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' order by g.created_at desc, g.status = 'failed' limit 1), 'failed') = 'failed'
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3)
      order by x.created_at, x.id for update of x skip locked loop
    if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;
    select * into r from public.report_texts t where t.signup_id = s.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked') for update skip locked;
    -- read again now theirs is held: the number asked us to stop, or meanwhile stopped or turned its texts on through another sign-up
    if r.id is null or public.text_stopped(r.mobile_e164)
       or public.report_text_page_stopped(r.mobile_e164)
       or exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = r.mobile_e164 and x.status = 'checked') then continue; end if;
    if not public.report_text_first_ok(r.mobile_e164, day) then continue; end if;
    cap := public.report_text_cap(day);
    if cap is not null then tell := cap; exit; end if;
    out := out || public.report_text_first(s.id, r.id);
  end loop;
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- (review) one daily text a number a day
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    subs := public.report_text_subs_all(r.suburbs);   -- 077 (review): every suburb they chose, worked out once (in the query below it ran again for every sale)
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > r.seen_to and m.created_at <= built
             -- 077 (second review): never a sale this number has been texted already (from any sign-up)
             and not exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and m.id = any (g.sale_ids))) q;
    if jsonb_array_length(sales) = 0 then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;
      continue;
    end if;
    cap := public.report_text_cap(day);   -- 078
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(r.suburbs, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(r.suburbs, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$;

do $x$ declare mo date; tm date := date_trunc('month', now() at time zone 'Pacific/Auckland')::date; begin
  for i in reverse 3..1 loop
    mo := (tm - make_interval(months => i))::date;
    if exists (select 1 from public.sales_runs where closed_month = mo) then continue; end if;
    update public.sales_runs set closed_month = mo, closed_at = finished_at where id = (
      select r.id from public.sales_runs r where r.status = 'finished' and r.closed_month is null and r.months @> jsonb_build_array(jsonb_build_object('month', to_char(mo, 'YYYY-MM')))
         and date_trunc('month', r.finished_at at time zone 'Pacific/Auckland')::date = (mo + interval '1 month')::date and extract(day from r.finished_at at time zone 'Pacific/Auckland') > 7
       order by r.finished_at, r.id limit 1);
  end loop;
end $x$;$und$; bad := bad || 'IT CAME OFF TWICE; '; exception when others then if sqlerrm like '%Nothing was undone%' then n_ok := n_ok + 1; else bad := bad || 'OFF TWICE: ' || sqlerrm || '; '; end if; end;
    raise exception 'PIECE1';
  exception when others then if sqlerrm <> 'PIECE1' then bad := bad || 'PIECE 1 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 2: the months it re-reads and closes, day by day ═══
  begin
    execute $mig$-- 129: the Sales library update looks back three months (Tim, 1 January 2027, 9:28am: "Look back 3 months"). REINZ keeps adding late sales:
-- 20 from October and November were missing on 1 January. Every update now re-reads this month and the three before it (it was this month and
-- last month, 062), and a month closes off after the 7th only once no later month's updates will re-read it: October in January, November in
-- February. The steps the run follows are in onboarding/SALES-UPDATE-RUN.md, changed with this.
--
-- With it, so a longer look-back never sends old news: a sale more than five weeks old is left out of the sale texts (Tim, 1 January 2027,
-- 11:11am, "yes, good on both", to "shall I leave sales more than five weeks old out of the sale texts?"). Counted from the sale's date, the one
-- the text gives, to the NZ day it was filed in the library: 35 days is texted, 36 is not. The day it was filed, not the day of the text, so a
-- text held up (the daily limit, or texts paused) still goes when it can. A sale filed with a wrong old date and corrected after that morning's
-- texts isn't texted later. Any sale, REINZ's or one added by hand. It is still in the library and in every report.
--
-- Three functions replaced, same arguments and grants: agent_sales_run_start (095's text), agent_sales_run_finish (062's text) and
-- report_texts_run (078's text), each with only the lines marked 129 changed. It stops if any has changed on live since. No new table, column
-- or function.
-- No sale, correction, note or removal is touched. One thing is written, in the run log only: a month closed off under the old rule that is
-- now being re-read again (November 2026, closed 10 December) is opened again, so the page doesn't call it closed while it still changes. Its
-- counts stay on that run's row, and it closes off again when its time comes. Undo: 129_sales_look_back_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.agent_sales_run_start(text)'::regprocedure)) <> 'e2ecb69b6bb6ccbf0cec46f85ba71c81'
     or md5(pg_get_functiondef('public.agent_sales_run_finish(uuid,jsonb)'::regprocedure)) <> '1f9f08aed6de471e0550bad7b701f0b1'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> 'a4dad9c9f8b418ba5c263e2cd119de5d' then
    raise exception 'agent_sales_run_start, agent_sales_run_finish or report_texts_run has changed since this was written. Nothing was changed';
  end if;
end $x$;

create or replace function public.agent_sales_run_start(p_trigger text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_trigger, '') not in ('saturday', 'request', 'hand') then raise exception 'Say how the update started: saturday, request or hand'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  if exists (select 1 from public.sales_runs where status = 'running') then
    raise exception 'An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).';
  end if;
  tm := date_trunc('month', td)::date; lm := (tm - interval '3 months')::date;   -- 129: this month and the three before it
  lm := least(lm, coalesce((select max(o.to_month) from public.sales_runs o where o.status = 'finished'), lm));   -- 095
  update public.sales_runs set status = 'running', started_at = now(), from_month = lm, to_month = tm
   where id = (select id from public.sales_runs where status = 'requested' order by created_at limit 1) returning * into r;
  if not found then
    insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values (p_trigger, 'running', now(), lm, tm) returning * into r;
  end if;
  return to_jsonb(r);
end $$;

create or replace function public.agent_sales_run_finish(p_id uuid, p_result jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; m jsonb; mo date; got date[] := '{}'; mj jsonb := '[]'::jsonb; tot integer; lo integer; why text; lib integer; rem integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; lm date; closes boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  select * into r from public.sales_runs where id = p_id for update;
  if not found then raise exception 'That update isn''t on record'; end if;
  -- a run the 3-hour sweep failed may still finish (an honest slow run), while no newer run has started and Tim hasn't ticked it
  if not (r.status = 'running' or (r.status = 'failed' and r.swept and r.seen_at is null
            and not exists (select 1 from public.sales_runs o where o.id <> r.id and o.started_at > r.started_at))) then
    raise exception 'That update isn''t running, so it can''t be finished';
  end if;
  if p_result is null or jsonb_typeof(p_result) <> 'object' then raise exception 'The result must be an object'; end if;
  if jsonb_typeof(p_result->'months') is distinct from 'array' then raise exception 'The result needs its list of months'; end if;
  for m in select x from jsonb_array_elements(p_result->'months') q(x) loop
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'month', '') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Each month needs its month, written YYYY-MM'; end if;
    mo := to_date(m->>'month' || '-01', 'YYYY-MM-DD');
    if mo < r.from_month or mo > r.to_month then raise exception 'The month % isn''t one this update re-read', m->>'month'; end if;
    if mo = any (got) then raise exception 'The month % is given twice', m->>'month'; end if;
    got := got || mo;
    tot := public.sales_run_int(m->'reinz_total', 'reinz_total', 100000, true);
    lo := coalesce(public.sales_run_int(m->'left_out', 'left_out', 100000, false), 0);
    if lo > tot then raise exception 'left_out can''t be more than reinz_total'; end if;
    why := left(btrim(regexp_replace(coalesce(case when jsonb_typeof(m->'left_out_why') = 'string' then m->>'left_out_why' end, ''), '\s+', ' ', 'g')), 300);
    select count(*) into lib from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= mo and s.sold_on < (mo + interval '1 month')::date;
    select count(*) into rem from public.sale_removals x where x.restored_at is null and x.sold_on >= mo and x.sold_on < (mo + interval '1 month')::date;
    mj := mj || jsonb_build_object('month', m->>'month', 'reinz_total', tot, 'left_out', lo, 'left_out_why', why, 'removed', rem, 'library_count', lib, 'agrees', lib = tot - lo - rem);
  end loop;
  -- after the 7th, the oldest month re-read closes off once (agree or not): next month's updates no longer re-read it
  lm := (date_trunc('month', td) - interval '3 months')::date;   -- 129: was last month; the same three months as agent_sales_run_start
  closes := extract(day from td) > 7 and lm = any (got) and not exists (select 1 from public.sales_runs o where o.status = 'finished' and o.closed_month = lm);
  update public.sales_runs set status = 'finished', finished_at = now(), months = mj, error = '',
      added = coalesce(public.sales_run_int(p_result->'added', 'added', 100000, false), 0),
      updated = coalesce(public.sales_run_int(p_result->'updated', 'updated', 100000, false), 0),
      unchanged = coalesce(public.sales_run_int(p_result->'unchanged', 'unchanged', 100000, false), 0),
      skipped = coalesce(public.sales_run_int(p_result->'skipped', 'skipped', 100000, false), 0),
      photos = coalesce(public.sales_run_int(p_result->'photos', 'photos', 1000000, false), 0),
      closed_month = case when closes then lm end, closed_at = case when closes then now() end
    where id = p_id returning * into r;
  return to_jsonb(r);
end $$;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  s public.report_signups; day interval := interval '23 hours 30 minutes';   -- 078: see report_text_cap
begin
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then return jsonb_build_object('on', false, 'texts', '[]'::jsonb); end if;
  -- (fourth review) the lock order (the top of this file): the run never waits for a row. Each update takes only the rows nobody holds
  -- (skip locked); a row held just now (an opened link, the card) is done by the next run.
  update public.report_texts set status = 'unchecked' where id in (select id from public.report_texts where status = 'waiting' and asked_at < now() - interval '7 days'
    for update skip locked);
  get diagnostics nunchecked = row_count;
  update public.text_log set status = 'unknown', error = 'No answer from the sender within an hour: it may have gone'   -- (review)
   where id in (select id from public.text_log where status = 'queued' and created_at < now() - interval '1 hour' for update skip locked);   -- (fourth review) skip locked
  update public.report_texts x set seen_to = greatest(x.seen_to, x.pending_to), last_text_at = coalesce(x.last_text_at, now()), pending_to = null   -- (review) as if it went
   where x.id in (select id from public.report_texts where pending_to is not null for update skip locked)   -- (fourth review) skip locked
     and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = x.id and g.status = 'queued');
  -- each proven write its own step: report_text_proven takes the sign-up and request rows (and Tim's) without waiting, so a busy one is
  -- skipped (fourth review: the run holds request rows from the updates above, and never waits here for a sign-up an opened link holds)
  for r in select * from public.report_texts where status = 'checked' and proven_at is null loop
    begin
      if public.report_text_proven(r.id) then nproven := nproven + 1; end if;
    exception when lock_not_available then null;   -- Tim is on that lead, or the link is being opened, just now: tomorrow's run tries again
    end;
  end loop;
  -- (third review) held (the replies read last were starved: a STOP may be missed): nothing is sent until a read comes back clean.
  -- (fourth review) Or held as stale (no clean read in 2 hours): Tim's email handed over once a day (stale), and why (hold).
  if public.report_texts_held() then
    return jsonb_build_object('on', true, 'held', true, 'hold', public.report_texts_hold(), 'texts', '[]'::jsonb, 'unchecked', nunchecked, 'proven', nproven)
      || case when public.report_texts_hold() = 'stale' then jsonb_build_object('stale', public.report_texts_stale_tell()) else '{}'::jsonb end;
  end if;
  perform public.report_cache_fresh();
  select c.rows, c.built_at into rows_, built from public.report_cache c where c.id = 1;
  -- 078: first texts owed to the sale texts' own sign-ups, before the day's sale texts: kept while the day's texts were used up, or their
  -- text did not go (the last one tried failed; at most 3 tries that failed at the sender). A sign-up held just now is left for the next run; never waits for a row.
  for s in select x.* from public.report_signups x where x.email is null and x.opened_at is null
      and exists (select 1 from public.report_texts t where t.signup_id = x.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked')
        and coalesce((select g.status from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' order by g.created_at desc, g.status = 'failed' limit 1), 'failed') = 'failed'
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3)
      order by x.created_at, x.id for update of x skip locked loop
    if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;
    select * into r from public.report_texts t where t.signup_id = s.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked') for update skip locked;
    -- read again now theirs is held: the number asked us to stop, or meanwhile stopped or turned its texts on through another sign-up
    if r.id is null or public.text_stopped(r.mobile_e164)
       or public.report_text_page_stopped(r.mobile_e164)
       or exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = r.mobile_e164 and x.status = 'checked') then continue; end if;
    if not public.report_text_first_ok(r.mobile_e164, day) then continue; end if;
    cap := public.report_text_cap(day);
    if cap is not null then tell := cap; exit; end if;
    out := out || public.report_text_first(s.id, r.id);
  end loop;
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- (review) one daily text a number a day
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    subs := public.report_text_subs_all(r.suburbs);   -- 077 (review): every suburb they chose, worked out once (in the query below it ran again for every sale)
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > r.seen_to and m.created_at <= built
             -- 129: never a sale that was already more than five weeks old on the day it was filed here (the date the text gives, NZ days)
             and (m.created_at at time zone 'Pacific/Auckland')::date - (e->>3)::date <= 35
             -- 077 (second review): never a sale this number has been texted already (from any sign-up)
             and not exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and m.id = any (g.sale_ids))) q;
    if jsonb_array_length(sales) = 0 then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;
      continue;
    end if;
    cap := public.report_text_cap(day);   -- 078
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(r.suburbs, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(r.suburbs, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$;

-- the months being re-read again are open again
update public.sales_runs set closed_month = null, closed_at = null
 where closed_month >= (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '3 months')::date;$mig$;
    foreach sig in array array['public.agent_sales_run_start(text)'::regprocedure, 'public.agent_sales_run_finish(uuid,jsonb)'::regprocedure] loop
      d := pg_get_functiondef(sig); if position(z in d) = 0 then raise exception 'no clock in %', sig; end if; execute replace(d, z, zt);
    end loop;
    perform set_config('request.jwt.claims', agent, true);
    create temp table t129 (n int, today text, first text, last text, shuts text) on commit drop;
    insert into t129 values
      (1, '2027-01-05 19:00', '2026-10-01', '2027-01-01', null),          -- before the 7th nothing closes
      (2, '2027-01-07 19:00', '2026-10-01', '2027-01-01', null),
      (3, '2027-01-08 00:30', '2026-10-01', '2027-01-01', '2026-10-01'),  -- the first after it closes October, not December
      (4, '2027-01-16 19:00', '2026-10-01', '2027-01-01', null),          -- once only
      (5, '2027-01-31 23:59', '2026-10-01', '2027-01-01', null),
      (6, '2027-02-01 00:01', '2026-11-01', '2027-02-01', null),          -- November is opened again by 129, and still open here
      (7, '2027-02-13 19:00', '2026-11-01', '2027-02-01', '2026-11-01'),  -- and closes in its turn
      (8, '2027-03-13 19:00', '2026-12-01', '2027-03-01', '2026-12-01'),
      (9, '2027-04-10 19:00', '2027-01-01', '2027-04-01', '2027-01-01'),
      (10, '2027-09-11 19:00', '2027-04-01', '2027-09-01', '2027-06-01'), -- nothing finished since April: it starts from April (095), so no month is missed
      (11, '2028-02-29 19:00', '2027-09-01', '2028-02-01', '2027-11-01');
    for j in select to_jsonb(q) from t129 q order by q.n loop
      perform set_config('t129.now', j->>'today', true);
      msg := (j->>'today') || ': ';
      select to_jsonb(q) into strict j from (select j->>'first' as first, j->>'last' as last, j->>'shuts' as shuts, public.agent_sales_run_start('hand') as run) q;
      id1 := (j->'run'->>'id')::uuid;
      if j->'run'->>'from_month' is distinct from j->>'first' or j->'run'->>'to_month' is distinct from j->>'last' then bad := bad || msg || 'RE-READS ' || (j->'run'->>'from_month') || ' TO ' || (j->'run'->>'to_month') || '; '; else n_ok := n_ok + 1; end if;
      begin perform public.agent_sales_run_finish(id1, jsonb_build_object('months', jsonb_build_array(jsonb_build_object('month', to_char((j->>'first')::date - 1, 'YYYY-MM'), 'reinz_total', 1)))); bad := bad || msg || 'A MONTH BEFORE IT WAS TAKEN; ';
      exception when others then if sqlerrm like '%isn''t one this update re-read' then n_ok := n_ok + 1; else bad := bad || msg || sqlerrm || '; '; end if; end;
      j := j || jsonb_build_object('fin', public.agent_sales_run_finish(id1, jsonb_build_object('added', 0, 'months', (select jsonb_agg(jsonb_build_object('month', to_char(m, 'YYYY-MM'), 'reinz_total', 0)) from generate_series((j->>'first')::date, (j->>'last')::date, interval '1 month') m))));
      if j->'fin'->>'closed_month' is distinct from j->>'shuts' then bad := bad || msg || 'CLOSED ' || coalesce(j->'fin'->>'closed_month', 'none') || ', not ' || coalesce(j->>'shuts', 'none') || '; '; else n_ok := n_ok + 1; end if;
      if jsonb_array_length(j->'fin'->'months') < 4 then bad := bad || msg || 'NOT ALL ITS MONTHS COUNTED; '; else n_ok := n_ok + 1; end if;
      -- one transaction, one now(): moved a day back each time, so the next is the newer
      update public.sales_runs set started_at = started_at - interval '1 day', finished_at = finished_at - interval '1 day', created_at = created_at - interval '1 day' where id = id1;
    end loop;
    -- a run that didn't read the month due leaves it open for the next one
    perform set_config('t129.now', '2028-03-11 19:00', true);
    j := public.agent_sales_run_start('hand'); j := public.agent_sales_run_finish((j->>'id')::uuid, '{"months":[{"month":"2028-03","reinz_total":0}]}');
    if j->>'closed_month' is not null then bad := bad || 'CLOSED A MONTH IT DIDN''T READ; '; else n_ok := n_ok + 1; end if;
    j := public.agent_sales_run_start('hand'); j := public.agent_sales_run_finish((j->>'id')::uuid, '{"months":[{"month":"2027-12","reinz_total":0}]}');
    if j->>'closed_month' is distinct from '2027-12-01' then bad := bad || 'THE NEXT RUN DIDN''T CLOSE IT; '; else n_ok := n_ok + 1; end if;
    -- the page's list: the closed months, newest first, November once and by its new closing
    j := public.agent_sales_runs()->'closed'; select count(*) into n_shut from jsonb_array_elements(j) e where e->>'month' = '2026-11';
    if n_shut <> 1 or (select e->>'reinz_total' from jsonb_array_elements(j) e where e->>'month' = '2026-11') <> '0' or j->0->>'month' <> '2027-12' then bad := bad || 'THE PAGE''S LIST OF CLOSED MONTHS IS WRONG; '; else n_ok := n_ok + 1; end if;
    perform set_config('request.jwt.claims', '{"email":"rb-look-stranger@example.com","sub":"33333333-3333-4333-8333-333333333333","role":"authenticated","aal":"aal1"}', true);
    begin perform public.agent_sales_run_start('hand'); bad := bad || 'A STRANGER STARTED ONE; '; exception when others then if sqlerrm = 'Agent only' then n_ok := n_ok + 1; else bad := bad || 'STRANGER: ' || sqlerrm || '; '; end if; end;
    raise exception 'PIECE2';
  exception when others then if sqlerrm <> 'PIECE2' then bad := bad || 'PIECE 2 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 3: the morning's texts leave out a sale more than five weeks old when it was filed ═══
  begin
    execute $mig$-- 129: the Sales library update looks back three months (Tim, 1 January 2027, 9:28am: "Look back 3 months"). REINZ keeps adding late sales:
-- 20 from October and November were missing on 1 January. Every update now re-reads this month and the three before it (it was this month and
-- last month, 062), and a month closes off after the 7th only once no later month's updates will re-read it: October in January, November in
-- February. The steps the run follows are in onboarding/SALES-UPDATE-RUN.md, changed with this.
--
-- With it, so a longer look-back never sends old news: a sale more than five weeks old is left out of the sale texts (Tim, 1 January 2027,
-- 11:11am, "yes, good on both", to "shall I leave sales more than five weeks old out of the sale texts?"). Counted from the sale's date, the one
-- the text gives, to the NZ day it was filed in the library: 35 days is texted, 36 is not. The day it was filed, not the day of the text, so a
-- text held up (the daily limit, or texts paused) still goes when it can. A sale filed with a wrong old date and corrected after that morning's
-- texts isn't texted later. Any sale, REINZ's or one added by hand. It is still in the library and in every report.
--
-- Three functions replaced, same arguments and grants: agent_sales_run_start (095's text), agent_sales_run_finish (062's text) and
-- report_texts_run (078's text), each with only the lines marked 129 changed. It stops if any has changed on live since. No new table, column
-- or function.
-- No sale, correction, note or removal is touched. One thing is written, in the run log only: a month closed off under the old rule that is
-- now being re-read again (November 2026, closed 10 December) is opened again, so the page doesn't call it closed while it still changes. Its
-- counts stay on that run's row, and it closes off again when its time comes. Undo: 129_sales_look_back_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.agent_sales_run_start(text)'::regprocedure)) <> 'e2ecb69b6bb6ccbf0cec46f85ba71c81'
     or md5(pg_get_functiondef('public.agent_sales_run_finish(uuid,jsonb)'::regprocedure)) <> '1f9f08aed6de471e0550bad7b701f0b1'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> 'a4dad9c9f8b418ba5c263e2cd119de5d' then
    raise exception 'agent_sales_run_start, agent_sales_run_finish or report_texts_run has changed since this was written. Nothing was changed';
  end if;
end $x$;

create or replace function public.agent_sales_run_start(p_trigger text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; td date := (now() at time zone 'Pacific/Auckland')::date; tm date; lm date;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if coalesce(p_trigger, '') not in ('saturday', 'request', 'hand') then raise exception 'Say how the update started: saturday, request or hand'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  perform public.sales_runs_sweep();
  if exists (select 1 from public.sales_runs where status = 'running') then
    raise exception 'An update is already running. Let it finish first (one left running for 3 hours is stopped by itself).';
  end if;
  tm := date_trunc('month', td)::date; lm := (tm - interval '3 months')::date;   -- 129: this month and the three before it
  lm := least(lm, coalesce((select max(o.to_month) from public.sales_runs o where o.status = 'finished'), lm));   -- 095
  update public.sales_runs set status = 'running', started_at = now(), from_month = lm, to_month = tm
   where id = (select id from public.sales_runs where status = 'requested' order by created_at limit 1) returning * into r;
  if not found then
    insert into public.sales_runs (trigger, status, started_at, from_month, to_month) values (p_trigger, 'running', now(), lm, tm) returning * into r;
  end if;
  return to_jsonb(r);
end $$;

create or replace function public.agent_sales_run_finish(p_id uuid, p_result jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare r public.sales_runs; m jsonb; mo date; got date[] := '{}'; mj jsonb := '[]'::jsonb; tot integer; lo integer; why text; lib integer; rem integer;
  td date := (now() at time zone 'Pacific/Auckland')::date; lm date; closes boolean;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform pg_advisory_xact_lock(hashtext('public.sales_runs'));
  select * into r from public.sales_runs where id = p_id for update;
  if not found then raise exception 'That update isn''t on record'; end if;
  -- a run the 3-hour sweep failed may still finish (an honest slow run), while no newer run has started and Tim hasn't ticked it
  if not (r.status = 'running' or (r.status = 'failed' and r.swept and r.seen_at is null
            and not exists (select 1 from public.sales_runs o where o.id <> r.id and o.started_at > r.started_at))) then
    raise exception 'That update isn''t running, so it can''t be finished';
  end if;
  if p_result is null or jsonb_typeof(p_result) <> 'object' then raise exception 'The result must be an object'; end if;
  if jsonb_typeof(p_result->'months') is distinct from 'array' then raise exception 'The result needs its list of months'; end if;
  for m in select x from jsonb_array_elements(p_result->'months') q(x) loop
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'month', '') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Each month needs its month, written YYYY-MM'; end if;
    mo := to_date(m->>'month' || '-01', 'YYYY-MM-DD');
    if mo < r.from_month or mo > r.to_month then raise exception 'The month % isn''t one this update re-read', m->>'month'; end if;
    if mo = any (got) then raise exception 'The month % is given twice', m->>'month'; end if;
    got := got || mo;
    tot := public.sales_run_int(m->'reinz_total', 'reinz_total', 100000, true);
    lo := coalesce(public.sales_run_int(m->'left_out', 'left_out', 100000, false), 0);
    if lo > tot then raise exception 'left_out can''t be more than reinz_total'; end if;
    why := left(btrim(regexp_replace(coalesce(case when jsonb_typeof(m->'left_out_why') = 'string' then m->>'left_out_why' end, ''), '\s+', ' ', 'g')), 300);
    select count(*) into lib from public.market_sales s where not s.from_comps and (s.source = 'reinz' or s.field_sources->'price'->>'source' = 'reinz') and s.sold_on >= mo and s.sold_on < (mo + interval '1 month')::date;
    select count(*) into rem from public.sale_removals x where x.restored_at is null and x.sold_on >= mo and x.sold_on < (mo + interval '1 month')::date;
    mj := mj || jsonb_build_object('month', m->>'month', 'reinz_total', tot, 'left_out', lo, 'left_out_why', why, 'removed', rem, 'library_count', lib, 'agrees', lib = tot - lo - rem);
  end loop;
  -- after the 7th, the oldest month re-read closes off once (agree or not): next month's updates no longer re-read it
  lm := (date_trunc('month', td) - interval '3 months')::date;   -- 129: was last month; the same three months as agent_sales_run_start
  closes := extract(day from td) > 7 and lm = any (got) and not exists (select 1 from public.sales_runs o where o.status = 'finished' and o.closed_month = lm);
  update public.sales_runs set status = 'finished', finished_at = now(), months = mj, error = '',
      added = coalesce(public.sales_run_int(p_result->'added', 'added', 100000, false), 0),
      updated = coalesce(public.sales_run_int(p_result->'updated', 'updated', 100000, false), 0),
      unchanged = coalesce(public.sales_run_int(p_result->'unchanged', 'unchanged', 100000, false), 0),
      skipped = coalesce(public.sales_run_int(p_result->'skipped', 'skipped', 100000, false), 0),
      photos = coalesce(public.sales_run_int(p_result->'photos', 'photos', 1000000, false), 0),
      closed_month = case when closes then lm end, closed_at = case when closes then now() end
    where id = p_id returning * into r;
  return to_jsonb(r);
end $$;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  s public.report_signups; day interval := interval '23 hours 30 minutes';   -- 078: see report_text_cap
begin
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then return jsonb_build_object('on', false, 'texts', '[]'::jsonb); end if;
  -- (fourth review) the lock order (the top of this file): the run never waits for a row. Each update takes only the rows nobody holds
  -- (skip locked); a row held just now (an opened link, the card) is done by the next run.
  update public.report_texts set status = 'unchecked' where id in (select id from public.report_texts where status = 'waiting' and asked_at < now() - interval '7 days'
    for update skip locked);
  get diagnostics nunchecked = row_count;
  update public.text_log set status = 'unknown', error = 'No answer from the sender within an hour: it may have gone'   -- (review)
   where id in (select id from public.text_log where status = 'queued' and created_at < now() - interval '1 hour' for update skip locked);   -- (fourth review) skip locked
  update public.report_texts x set seen_to = greatest(x.seen_to, x.pending_to), last_text_at = coalesce(x.last_text_at, now()), pending_to = null   -- (review) as if it went
   where x.id in (select id from public.report_texts where pending_to is not null for update skip locked)   -- (fourth review) skip locked
     and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = x.id and g.status = 'queued');
  -- each proven write its own step: report_text_proven takes the sign-up and request rows (and Tim's) without waiting, so a busy one is
  -- skipped (fourth review: the run holds request rows from the updates above, and never waits here for a sign-up an opened link holds)
  for r in select * from public.report_texts where status = 'checked' and proven_at is null loop
    begin
      if public.report_text_proven(r.id) then nproven := nproven + 1; end if;
    exception when lock_not_available then null;   -- Tim is on that lead, or the link is being opened, just now: tomorrow's run tries again
    end;
  end loop;
  -- (third review) held (the replies read last were starved: a STOP may be missed): nothing is sent until a read comes back clean.
  -- (fourth review) Or held as stale (no clean read in 2 hours): Tim's email handed over once a day (stale), and why (hold).
  if public.report_texts_held() then
    return jsonb_build_object('on', true, 'held', true, 'hold', public.report_texts_hold(), 'texts', '[]'::jsonb, 'unchecked', nunchecked, 'proven', nproven)
      || case when public.report_texts_hold() = 'stale' then jsonb_build_object('stale', public.report_texts_stale_tell()) else '{}'::jsonb end;
  end if;
  perform public.report_cache_fresh();
  select c.rows, c.built_at into rows_, built from public.report_cache c where c.id = 1;
  -- 078: first texts owed to the sale texts' own sign-ups, before the day's sale texts: kept while the day's texts were used up, or their
  -- text did not go (the last one tried failed; at most 3 tries that failed at the sender). A sign-up held just now is left for the next run; never waits for a row.
  for s in select x.* from public.report_signups x where x.email is null and x.opened_at is null
      and exists (select 1 from public.report_texts t where t.signup_id = x.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked')
        and coalesce((select g.status from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' order by g.created_at desc, g.status = 'failed' limit 1), 'failed') = 'failed'
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3)
      order by x.created_at, x.id for update of x skip locked loop
    if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;
    select * into r from public.report_texts t where t.signup_id = s.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked') for update skip locked;
    -- read again now theirs is held: the number asked us to stop, or meanwhile stopped or turned its texts on through another sign-up
    if r.id is null or public.text_stopped(r.mobile_e164)
       or public.report_text_page_stopped(r.mobile_e164)
       or exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = r.mobile_e164 and x.status = 'checked') then continue; end if;
    if not public.report_text_first_ok(r.mobile_e164, day) then continue; end if;
    cap := public.report_text_cap(day);
    if cap is not null then tell := cap; exit; end if;
    out := out || public.report_text_first(s.id, r.id);
  end loop;
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- (review) one daily text a number a day
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    subs := public.report_text_subs_all(r.suburbs);   -- 077 (review): every suburb they chose, worked out once (in the query below it ran again for every sale)
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > r.seen_to and m.created_at <= built
             -- 129: never a sale that was already more than five weeks old on the day it was filed here (the date the text gives, NZ days)
             and (m.created_at at time zone 'Pacific/Auckland')::date - (e->>3)::date <= 35
             -- 077 (second review): never a sale this number has been texted already (from any sign-up)
             and not exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and m.id = any (g.sale_ids))) q;
    if jsonb_array_length(sales) = 0 then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;
      continue;
    end if;
    cap := public.report_text_cap(day);   -- 078
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(r.suburbs, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(r.suburbs, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$;

-- the months being re-read again are open again
update public.sales_runs set closed_month = null, closed_at = null
 where closed_month >= (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '3 months')::date;$mig$;
    update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
    update public.report_texts set last_text_at = now() where kind = 'sold' and status = 'checked';   -- nobody real is looked at: as if today's text had gone
    -- times filed: an hour ago unless said; one is at half past midnight here yesterday, when the world clock still says the day before
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in) values
      ('Rbvale', '1 Rblate Street', td - 3, now() - interval '1 second', 500001, 'House', 'reinz', false, false),
      ('Rbvale', '2 Rblate Street', (((now() - interval '1 second') at time zone 'Pacific/Auckland')::date) - 35, now() - interval '1 second', 500002, 'House', 'reinz', false, false),   -- five weeks to the day
      ('Rbvale', '3 Rblate Street', (((now() - interval '1 second') at time zone 'Pacific/Auckland')::date) - 36, now() - interval '1 second', 500003, 'House', 'reinz', false, false),   -- a day over
      ('Rbvale', '4 Rblate Street', td - 100, now() - interval '1 second', 500004, 'House', 'reinz', false, false),
      ('Rbvale', '5 Rblate Street', td - 38, ((td - 3) + time '12:00') at time zone 'Pacific/Auckland', 500005, 'House', 'reinz', false, false),   -- 35 days old when filed, 38 today: held up, not lost
      ('Rbvale', '6 Rblate Street', td - 37, ((td - 1) + time '00:30') at time zone 'Pacific/Auckland', 500006, 'House', 'reinz', false, false),   -- 36 days here, 35 by the world clock
      ('Rbvale', '7 Rblate Street', td - 90, now() - interval '1 second', 500007, 'House', 'tim', true, true),   -- added by hand and ticked for the year's sales
      ('Rbvale', '8 Rblate Street', td - 5, now() - interval '1 second', 500008, 'House', 'reinz', false, false),   -- corrected below to 60 days: the date the text would give
      ('Rbhill', '9 Rblate Street', td - 80, now() - interval '1 second', 500009, 'House', 'reinz', false, false);
    insert into public.sale_corrections (prop_key, sale_id, sold_on, field, value, set_by) select m.addr_key, m.id, m.sold_on, 'sold_on', to_jsonb((td - 60)::text), 'rb-look-agent@example.com' from public.market_sales m where m.address = '8 Rblate Street' and m.suburb = 'Rbvale';
    insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash) values ('Rbtest', 'Rblate', 'rb-look-one@example.com', encode(sha256('rb-look-1'), 'hex'), 'online', repeat('b', 64)) returning id into id1;
    insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash) values ('Rbtest', 'Rbolder', 'rb-look-two@example.com', encode(sha256('rb-look-2'), 'hex'), 'online', repeat('b', 64)) returning id into id2;
    insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to, checked_at, proven_at) values
      (id1, 'sold', 'checked', '029 9999 9291', '+642999999291', 'Rbvale', array['Rbvale'], 'RB', now(), now() - interval '10 days', now() - interval '20 days', now()),
      (id2, 'sold', 'checked', '029 9999 9292', '+642999999292', 'Rbhill', array['Rbhill'], 'RB', now(), now() - interval '10 days', now() - interval '20 days', now());
    delete from public.report_cache where id = 1;
    t0 := clock_timestamp(); j := public.report_texts_run();
    select string_agg(split_part(m.address, ' ', 1), ',' order by m.address) into x from public.text_log g join public.market_sales m on m.id = any (g.sale_ids) where g.to_norm = '+642999999291' and g.purpose = 'report_sold';
    if x is distinct from '1,2,5' then bad := bad || 'TEXTED ABOUT ' || coalesce(x, 'none') || ', not 1,2,5; '; else n_ok := n_ok + 1; end if;
    select e->>'body' into x from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999291';
    if x is null or x not like '3 sales published in Rbvale: 1 Rblate Street, sold %' then bad := bad || 'THE TEXT READS ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.text_log g where g.to_norm = '+642999999292') or (select seen_to from public.report_texts where signup_id = id2) < t0 - interval '1 minute' then bad := bad || 'ONLY OLD SALES, AND A TEXT WENT OR THEY WAIT FOR THE NEXT DAY; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.text_log g where g.purpose = 'report_sold' and g.created_at >= now() and g.to_norm <> '+642999999291') then bad := bad || 'SOMEONE ELSE WAS TEXTED A SALE; '; else n_ok := n_ok + 1; end if;
    -- left out of the texts only: the report still has every one of them
    if (select count(*) from public.report_cache c, jsonb_array_elements(c.rows) e where e->>1 like '_ Rblate Street') <> 9 then bad := bad || 'THE REPORT LOST A SALE; '; else n_ok := n_ok + 1; end if;
    -- the next day, with that text gone and nothing new: the old ones don't come back
    update public.text_log set status = 'sent', sent_at = now() - interval '21 hours', created_at = now() - interval '21 hours' where to_norm = '+642999999291';
    update public.report_texts set seen_to = pending_to, pending_to = null, last_text_at = now() - interval '21 hours' where signup_id = id1;
    j := public.report_texts_run();
    if exists (select 1 from jsonb_array_elements(j->'texts') e where e->>'to' in ('+642999999291', '+642999999292')) then bad := bad || 'AN OLD SALE CAME BACK THE NEXT DAY; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE3';
  exception when others then if sqlerrm <> 'PIECE3' then bad := bad || 'PIECE 3 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  select md5(concat_ws('#', (select count(*) || ':' || md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.market_sales q), (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.sale_corrections q),
    (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.sale_removals q), (select md5(string_agg(to_jsonb(q)::text, '|' order by q.id)) from public.property_notes q))) into x;
  if x is distinct from s0 then bad := bad || 'A SALE, CORRECTION, REMOVAL OR NOTE CHANGED; '; else n_ok := n_ok + 1; end if;
  raise exception 'ROLLBACK 129: % checks passed%. %', n_ok, case when seeded then ' (on invented runs)' else '' end, case when bad = '' then 'NONE failed' else 'FAILED: ' || bad end;
end $t$;
