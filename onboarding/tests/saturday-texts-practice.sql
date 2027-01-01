-- Rollback test for migration 130 (the sale texts go once a week, Saturday 11am). tests/saturday-texts-rollback.js puts 129 (when it isn't on yet), 130 and
-- its undo inside the block, so one statement applies them, runs the checks and then raises, which undoes it all. A line in CAPITALS means something was wrong.
-- It only counts what is already there and prints nothing from a real row. Every row it adds is invented (sales in Rcvale, Rchill and Rcbay, readers on
-- 029 9999 numbers) and undone with the rest. No email, and nothing is texted: the database only hands texts to the door, which never sees these.
-- On live, keep away from 9:45 to 11:45am and from each quarter hour, and never while a Sales library update is running: five minutes past one is a good time.
-- "Is it the hour?" is read from a setting inside the test, so Saturday can be tried on any day.
set local statement_timeout = '20s';
do $t$
declare bad text := ''; n_ok int := 0; f0 text; g0 text; c0 text; x text; y text; j jsonb; r record; cl text; b boolean; n int; n2 int; td date := (now() at time zone 'Pacific/Auckland')::date; t0 timestamptz; ids uuid[] := '{}'; id1 uuid;
  mine text[] := array['report_text_sales', 'report_text_confirm', 'report_texts_ask', 'report_texts_run', 'report_texts_weekly'];
  lk text := 'https://portal.dunnerstunner.co.nz/sales-report/?s=Abcdefgh1234'; dd text; one text; names text[]; longest int := 0;
begin
  perform set_config('lock_timeout', '3s', true);
  if exists (select 1 from public.sales_runs where status = 'running') then raise exception 'STOPPED: an update is running just now. Try again once it has finished'; end if;
  if md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) = 'a4dad9c9f8b418ba5c263e2cd119de5d' then execute $mig$-- 129: the Sales library update looks back three months (Tim, 1 January 2027, 9:28am: "Look back 3 months"). REINZ keeps adding late sales:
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
 where closed_month >= (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '3 months')::date;$mig$; end if;
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into f0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
  select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into g0 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
  select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into c0 from cron.job q;
  select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into y from cron.job q where q.jobname <> 'report-texts-daily';

  -- ═══ piece 1: on, then off again: everything as it was ═══
  begin
    execute $mig$-- 130: the sale texts go once a week, Saturday at 11am (Tim, by voice, 1 January 2027, 12:48pm: "to be done once a week at the same time ...
-- maybe about 11 a.m.?"; 12:49pm: "just one single text for those that sign up ... The single text can summarise everything that's happened
-- during the week"). Until now they went at 10am on any day there were new sales. NEEDS 129.
--
-- One text a number a week, with every new sale in all the suburbs it chose, also when it signed up more than once. No new sale, no text.
-- It is called the Saturday Sales Summary (Tim, 1:18pm the same day). Every home by address and sold date while they all fit; when they don't, how many in each suburb. Never a price.
-- The hour is NZ time, summer and winter: the job is called at 22:00, 22:30, 23:00 and 23:30 UTC and goes on only when it is 11 here. On a
-- Saturday it runs at 11:00 and again at 11:30, for a text the first run couldn't send; a number that had one gets no second.
-- Every other day it still runs once (11am, it was 10am), for what isn't a sale text: a first text the day's limit held back, and the
-- requests nobody confirmed. The first text answers a person's own tap, so it still goes at once, any hour.
-- Sales filed after 11am wait for the next Saturday. Over the day's 200 texts, those left wait for it too, and go first.
--
-- Changed: report_texts_run (129's text, only the lines marked 130), report_text_sales, report_text_confirm and report_texts_ask (the words
-- people see), and the job report-texts-daily. New: report_texts_weekly. No table, no column, and no row but the job's. It stops if any has changed on live since.
-- Undo: 130_saturday_texts_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.report_text_sales(text[],jsonb,text)'::regprocedure)) <> 'dffea43704d41c71095b311d4830df72'
     or md5(pg_get_functiondef('public.report_text_confirm(text[],text)'::regprocedure)) <> '490d13ea34d77f5feaeb29a8d009451c'
     or md5(pg_get_functiondef('public.report_texts_ask()'::regprocedure)) <> '6821b77d3078dcb2b5b5b44814df75b5'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> '2f942cd4c1bf2565b54f37d6921ae04f' then
    raise exception 'One of the sale texts'' functions has changed since this was written. Nothing was changed';
  end if;
end $x$;

-- the hour the week's sale texts go: Saturday, 11am to noon, NZ time, summer and winter. The one place that says so
create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $$
  select extract(isodow from p_at at time zone 'Pacific/Auckland') = 6 and extract(hour from p_at at time zone 'Pacific/Auckland') = 11 $$;
revoke all on function public.report_texts_weekly(timestamptz) from public, anon, authenticated;
grant execute on function public.report_texts_weekly(timestamptz) to service_role;

CREATE OR REPLACE FUNCTION public.report_text_sales(p_entries text[], p_sales jsonb, p_link text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; a text; d date; sold text; ads text[] := '{}'; cnt text[]; num int[]; m int; rest int;   -- 130
  nm constant text := 'Saturday Sales Summary. ';   -- 130: Tim's name for it (1 January 2027, 1:18pm)
  sign text := p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || sign;   -- 078
  -- every home by its address, while they all fit in the one text (130: all of them or none, so nobody wonders which was left out)
  for i in 0 .. least(n, 8) - 1 loop
    a := left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
    d := (p_sales->i->>3)::date;   -- 090: its sold date, with the year when it isn't this one
    sold := coalesce(', sold ' || to_char(d, 'FMDD FMMonth') || case when extract(year from d) <> extract(year from now() at time zone 'Pacific/Auckland') then to_char(d, ' YYYY') else '' end, '');
    ads := ads || (a || sold);
  end loop;
  t := nm || case when n = 1 then 'Sale' else n || ' sales' end || ' published' || case when n > 1 and cardinality(hit) > 1 then '' else ' in ' || en end;   -- 130: each address says its suburb
  if n <= 8 and length(t || ': ' || array_to_string(ads, '; ') || '.' || tail) <= 306 then return t || ': ' || array_to_string(ads, '; ') || '.' || tail; end if;
  if n = 1 then   -- 090: one home whose date doesn't fit, then not the address either
    return case when length(t || ': ' || a || '.' || tail) <= 306 then t || ': ' || a || '.' else t || '.' end || tail;
  end if;
  -- 130: more than fit: how many in each suburb they chose, the busiest first, as many suburbs as fit. A sale in two of their choices (a
  -- suburb, and a group it is in) counts once, in the suburb of that name
  tail := ' See the latest one and its price: ' || sign;
  if cardinality(hit) = 1 then return t || '.' || tail; end if;
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x),
       u as materialized (select z.y, z.o, coalesce((select g.ss from g where g.nm = z.y limit 1), jsonb_build_array(z.y)) ss from unnest(hit) with ordinality z(y, o)),
       s as materialized (select e->>2 sub, count(*)::int c from jsonb_array_elements(p_sales) e group by 1),
       f as (select s.c, (select u.o from u where u.ss ? s.sub order by u.y = s.sub desc, u.o limit 1) o from s),
       q as (select u.y, u.o, sum(f.c)::int c from f join u on u.o = f.o group by u.y, u.o)
  select array_agg(left(public.report_text_gsm(q.y), 60) || ' ' || q.c order by q.c desc, q.o), array_agg(q.c order by q.c desc, q.o) into cnt, num from q;
  m := coalesce(cardinality(cnt), 0);
  for k in reverse m .. 1 loop
    rest := n - (select sum(v) from unnest(num[1:k]) v);
    t := nm || n || ' sales published: ' || case when k = 1 then cnt[1] when rest > 0 then array_to_string(cnt[1:k], ', ') else array_to_string(cnt[1:k - 1], ', ') || ' and ' || cnt[k] end
      || case when rest > 0 then ', and ' || rest || ' more in your other suburbs' else '' end || '.';
    if length(t || tail) <= 306 then return t || tail; end if;
  end loop;
  return nm || n || ' sales published in your suburbs.' || tail;
end $function$;

CREATE OR REPLACE FUNCTION public.report_text_confirm(p_entries text[], p_link text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select 'You''re signed up for the Saturday Sales Summary for ' || public.report_text_names(p_entries) || ', at about 11am. Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_ask()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('heading', 'Know what''s sold near you', 'line', 'The Saturday Sales Summary: one text a week, at about 11am, with the new sales published in the suburbs you choose and a link to see one and its price.',   -- 130
    'note', 'No new sales, no text. Sales are published after the agent records them, so a text can come days or weeks after the sold sign.',   -- 130
    'button', 'Text me about sales near me',   -- 090
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  marks jsonb; ents text[]; w record; y text;   -- 130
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
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3
        and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%'
          and g.created_at > now() - interval '2 hours'))   -- 130: one refused at 11:00 on a Saturday isn't tried again at 11:30: its three tries are for three mornings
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
  -- 130: the sale texts go in the week's hour only (report_texts_weekly: Saturday 11am, NZ time). Everything above runs every day
  for r in select * from public.report_texts where public.report_texts_weekly(now()) and kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- 130: one sale text a number a week (it was one a day). Six days, so a text that went late in the hour never puts off the next Saturday's
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '6 days') then continue; end if;
    -- 130: a number that signed up more than once has every one of its suburbs in the one text. Each suburb keeps the day its own sign-up
    -- counts from (the earliest, when two chose it), so a later one never hides another's sales
    marks := '{}'::jsonb; ents := r.suburbs;
    for w in select x.suburbs, x.seen_to from public.report_texts x where x.kind = 'sold' and x.status = 'checked' and x.suburb is not null and x.mobile_e164 = r.mobile_e164
        order by x.id <> r.id, x.checked_at, x.id loop
      ents := ents || array(select z.v from unnest(w.suburbs) with ordinality z(v, o) where z.v <> all (ents) order by z.o);
      foreach y in array public.report_text_subs_all(w.suburbs) loop   -- 077 (review): worked out once, never inside the query below
        marks := marks || jsonb_build_object(y, least((marks->>y)::timestamptz, w.seen_to));
      end loop;
    end loop;
    subs := array(select jsonb_object_keys(marks));
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > (marks->>(e->>2))::timestamptz and m.created_at <= built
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
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(ents, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(ents, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$
;

do $mm$ begin
perform cron.schedule('report-texts-daily', '0,30 22,23 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts) and extract(hour from now() at time zone 'Pacific/Auckland') = 11
    and (extract(minute from now()) < 30 or public.report_texts_weekly(now()))$cron$);
end $mm$;$mig$;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.proname <> all (mine);
    if x is distinct from g0 then bad := bad || 'ANOTHER FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into x from cron.job q where q.jobname <> 'report-texts-daily';
    if x is distinct from y or (select count(*) from cron.job where jobname = 'report-texts-daily') <> 1 then bad := bad || 'ANOTHER JOB CHANGED, OR THE TEXTS'' JOB IS NOT THERE ONCE; '; else n_ok := n_ok + 1; end if;
    if has_function_privilege('anon', 'public.report_texts_run()', 'execute') or has_function_privilege('authenticated', 'public.report_texts_run()', 'execute') or not has_function_privilege('service_role', 'public.report_texts_run()', 'execute')
       or has_function_privilege('anon', 'public.report_texts_weekly(timestamptz)', 'execute') or has_function_privilege('authenticated', 'public.report_texts_weekly(timestamptz)', 'execute')
       or has_function_privilege('anon', 'public.report_text_sales(text[],jsonb,text)', 'execute') or has_function_privilege('authenticated', 'public.report_text_sales(text[],jsonb,text)', 'execute') then bad := bad || 'WHO MAY CALL THEM IS WRONG; '; else n_ok := n_ok + 1; end if;
    begin execute $mig$-- 130: the sale texts go once a week, Saturday at 11am (Tim, by voice, 1 January 2027, 12:48pm: "to be done once a week at the same time ...
-- maybe about 11 a.m.?"; 12:49pm: "just one single text for those that sign up ... The single text can summarise everything that's happened
-- during the week"). Until now they went at 10am on any day there were new sales. NEEDS 129.
--
-- One text a number a week, with every new sale in all the suburbs it chose, also when it signed up more than once. No new sale, no text.
-- It is called the Saturday Sales Summary (Tim, 1:18pm the same day). Every home by address and sold date while they all fit; when they don't, how many in each suburb. Never a price.
-- The hour is NZ time, summer and winter: the job is called at 22:00, 22:30, 23:00 and 23:30 UTC and goes on only when it is 11 here. On a
-- Saturday it runs at 11:00 and again at 11:30, for a text the first run couldn't send; a number that had one gets no second.
-- Every other day it still runs once (11am, it was 10am), for what isn't a sale text: a first text the day's limit held back, and the
-- requests nobody confirmed. The first text answers a person's own tap, so it still goes at once, any hour.
-- Sales filed after 11am wait for the next Saturday. Over the day's 200 texts, those left wait for it too, and go first.
--
-- Changed: report_texts_run (129's text, only the lines marked 130), report_text_sales, report_text_confirm and report_texts_ask (the words
-- people see), and the job report-texts-daily. New: report_texts_weekly. No table, no column, and no row but the job's. It stops if any has changed on live since.
-- Undo: 130_saturday_texts_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.report_text_sales(text[],jsonb,text)'::regprocedure)) <> 'dffea43704d41c71095b311d4830df72'
     or md5(pg_get_functiondef('public.report_text_confirm(text[],text)'::regprocedure)) <> '490d13ea34d77f5feaeb29a8d009451c'
     or md5(pg_get_functiondef('public.report_texts_ask()'::regprocedure)) <> '6821b77d3078dcb2b5b5b44814df75b5'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> '2f942cd4c1bf2565b54f37d6921ae04f' then
    raise exception 'One of the sale texts'' functions has changed since this was written. Nothing was changed';
  end if;
end $x$;

-- the hour the week's sale texts go: Saturday, 11am to noon, NZ time, summer and winter. The one place that says so
create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $$
  select extract(isodow from p_at at time zone 'Pacific/Auckland') = 6 and extract(hour from p_at at time zone 'Pacific/Auckland') = 11 $$;
revoke all on function public.report_texts_weekly(timestamptz) from public, anon, authenticated;
grant execute on function public.report_texts_weekly(timestamptz) to service_role;

CREATE OR REPLACE FUNCTION public.report_text_sales(p_entries text[], p_sales jsonb, p_link text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; a text; d date; sold text; ads text[] := '{}'; cnt text[]; num int[]; m int; rest int;   -- 130
  nm constant text := 'Saturday Sales Summary. ';   -- 130: Tim's name for it (1 January 2027, 1:18pm)
  sign text := p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || sign;   -- 078
  -- every home by its address, while they all fit in the one text (130: all of them or none, so nobody wonders which was left out)
  for i in 0 .. least(n, 8) - 1 loop
    a := left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
    d := (p_sales->i->>3)::date;   -- 090: its sold date, with the year when it isn't this one
    sold := coalesce(', sold ' || to_char(d, 'FMDD FMMonth') || case when extract(year from d) <> extract(year from now() at time zone 'Pacific/Auckland') then to_char(d, ' YYYY') else '' end, '');
    ads := ads || (a || sold);
  end loop;
  t := nm || case when n = 1 then 'Sale' else n || ' sales' end || ' published' || case when n > 1 and cardinality(hit) > 1 then '' else ' in ' || en end;   -- 130: each address says its suburb
  if n <= 8 and length(t || ': ' || array_to_string(ads, '; ') || '.' || tail) <= 306 then return t || ': ' || array_to_string(ads, '; ') || '.' || tail; end if;
  if n = 1 then   -- 090: one home whose date doesn't fit, then not the address either
    return case when length(t || ': ' || a || '.' || tail) <= 306 then t || ': ' || a || '.' else t || '.' end || tail;
  end if;
  -- 130: more than fit: how many in each suburb they chose, the busiest first, as many suburbs as fit. A sale in two of their choices (a
  -- suburb, and a group it is in) counts once, in the suburb of that name
  tail := ' See the latest one and its price: ' || sign;
  if cardinality(hit) = 1 then return t || '.' || tail; end if;
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x),
       u as materialized (select z.y, z.o, coalesce((select g.ss from g where g.nm = z.y limit 1), jsonb_build_array(z.y)) ss from unnest(hit) with ordinality z(y, o)),
       s as materialized (select e->>2 sub, count(*)::int c from jsonb_array_elements(p_sales) e group by 1),
       f as (select s.c, (select u.o from u where u.ss ? s.sub order by u.y = s.sub desc, u.o limit 1) o from s),
       q as (select u.y, u.o, sum(f.c)::int c from f join u on u.o = f.o group by u.y, u.o)
  select array_agg(left(public.report_text_gsm(q.y), 60) || ' ' || q.c order by q.c desc, q.o), array_agg(q.c order by q.c desc, q.o) into cnt, num from q;
  m := coalesce(cardinality(cnt), 0);
  for k in reverse m .. 1 loop
    rest := n - (select sum(v) from unnest(num[1:k]) v);
    t := nm || n || ' sales published: ' || case when k = 1 then cnt[1] when rest > 0 then array_to_string(cnt[1:k], ', ') else array_to_string(cnt[1:k - 1], ', ') || ' and ' || cnt[k] end
      || case when rest > 0 then ', and ' || rest || ' more in your other suburbs' else '' end || '.';
    if length(t || tail) <= 306 then return t || tail; end if;
  end loop;
  return nm || n || ' sales published in your suburbs.' || tail;
end $function$;

CREATE OR REPLACE FUNCTION public.report_text_confirm(p_entries text[], p_link text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select 'You''re signed up for the Saturday Sales Summary for ' || public.report_text_names(p_entries) || ', at about 11am. Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_ask()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('heading', 'Know what''s sold near you', 'line', 'The Saturday Sales Summary: one text a week, at about 11am, with the new sales published in the suburbs you choose and a link to see one and its price.',   -- 130
    'note', 'No new sales, no text. Sales are published after the agent records them, so a text can come days or weeks after the sold sign.',   -- 130
    'button', 'Text me about sales near me',   -- 090
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  marks jsonb; ents text[]; w record; y text;   -- 130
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
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3
        and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%'
          and g.created_at > now() - interval '2 hours'))   -- 130: one refused at 11:00 on a Saturday isn't tried again at 11:30: its three tries are for three mornings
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
  -- 130: the sale texts go in the week's hour only (report_texts_weekly: Saturday 11am, NZ time). Everything above runs every day
  for r in select * from public.report_texts where public.report_texts_weekly(now()) and kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- 130: one sale text a number a week (it was one a day). Six days, so a text that went late in the hour never puts off the next Saturday's
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '6 days') then continue; end if;
    -- 130: a number that signed up more than once has every one of its suburbs in the one text. Each suburb keeps the day its own sign-up
    -- counts from (the earliest, when two chose it), so a later one never hides another's sales
    marks := '{}'::jsonb; ents := r.suburbs;
    for w in select x.suburbs, x.seen_to from public.report_texts x where x.kind = 'sold' and x.status = 'checked' and x.suburb is not null and x.mobile_e164 = r.mobile_e164
        order by x.id <> r.id, x.checked_at, x.id loop
      ents := ents || array(select z.v from unnest(w.suburbs) with ordinality z(v, o) where z.v <> all (ents) order by z.o);
      foreach y in array public.report_text_subs_all(w.suburbs) loop   -- 077 (review): worked out once, never inside the query below
        marks := marks || jsonb_build_object(y, least((marks->>y)::timestamptz, w.seen_to));
      end loop;
    end loop;
    subs := array(select jsonb_object_keys(marks));
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > (marks->>(e->>2))::timestamptz and m.created_at <= built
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
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(ents, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(ents, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$
;

do $mm$ begin
perform cron.schedule('report-texts-daily', '0,30 22,23 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts) and extract(hour from now() at time zone 'Pacific/Auckland') = 11
    and (extract(minute from now()) < 30 or public.report_texts_weekly(now()))$cron$);
end $mm$;$mig$; bad := bad || 'IT WENT ON TWICE; '; exception when others then if sqlerrm like '%Nothing was changed%' then n_ok := n_ok + 1; else bad := bad || 'TWICE: ' || sqlerrm || '; '; end if; end;
    execute $und$-- Undo of 130: the four functions and the job as they were (129 live), and the new function taken away. No row is touched: a sale already
-- texted is never texted again. 129's own undo only after this one.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.report_text_sales(text[],jsonb,text)'::regprocedure)) <> '7e3b24ce6804b218dba5162526a30ade'
     or md5(pg_get_functiondef('public.report_text_confirm(text[],text)'::regprocedure)) <> 'a608451b516fff5f2b13627020c775f5'
     or md5(pg_get_functiondef('public.report_texts_ask()'::regprocedure)) <> '4b221984687c59726fe7432488132c52'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> 'dc5175d80407dbac2d6c1e956d5a409d' then
    raise exception 'One of the sale texts'' functions has changed since this was written. Nothing was undone';
  end if;
end $x$;

CREATE OR REPLACE FUNCTION public.report_text_sales(p_entries text[], p_sales jsonb, p_link text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; ad text[] := '{}';
  d date; sold text[] := '{}';   -- 090
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
  for i in 0 .. least(n, 2) - 1 loop
    ad := ad || left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
    d := (p_sales->i->>3)::date;   -- 090
    sold := sold || coalesce(', sold ' || to_char(d, 'FMDD FMMonth') || case when extract(year from d) <> extract(year from now() at time zone 'Pacific/Auckland') then to_char(d, ' YYYY') else '' end, '');   -- 090
  end loop;
  foreach k in array case when n = 1 then array[1, -1, 0] else array[2, 1, -1, 0] end loop   -- 090: two homes, one, one without its date (-1), none
    t := case when n = 1 then 'Sale' else n || ' sales' end || ' published in ' || en || case when k = 0 then '.' else ': ' || ad[1] || case when k > 0 then sold[1] else '' end   -- 090
      || case when k = 2 then '; ' || ad[2] || sold[2] else '' end || case when n > abs(k) then ' and ' || (n - abs(k)) || ' more.' else '.' end end;   -- 090
    exit when length(t || tail) <= 306;
  end loop;
  return t || tail;
end $function$
;

CREATE OR REPLACE FUNCTION public.report_text_confirm(p_entries text[], p_link text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select 'You''re signed up for home sale texts in ' || public.report_text_names(p_entries) || '. Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_ask()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('heading', 'Know what''s sold near you', 'line', 'A short text when a sale is published in the suburbs you choose, with a link to see the home and its price.',   -- 090
    'note', 'Sales are published after the agent records them, so a text can come days or weeks after the sold sign.',   -- 090
    'button', 'Text me about sales near me',   -- 090
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$function$
;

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
end $function$
;

do $mm$ begin
perform cron.schedule('report-texts-daily', '0 21 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts)$cron$);
end $mm$;
drop function public.report_texts_weekly(timestamptz);$und$;
    select md5(string_agg(p.oid::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid)) into x from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
    if x is distinct from f0 then bad := bad || 'THE UNDO LEFT A FUNCTION CHANGED; '; else n_ok := n_ok + 1; end if;
    select md5(string_agg(q.jobname || q.schedule || q.command, '|' order by q.jobname)) into x from cron.job q;
    if x is distinct from c0 then bad := bad || 'THE UNDO LEFT THE JOB CHANGED; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE1';
  exception when others then if sqlerrm <> 'PIECE1' then bad := bad || 'PIECE 1 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 2: the hour, all year round ═══
  begin
    execute $mig$-- 130: the sale texts go once a week, Saturday at 11am (Tim, by voice, 1 January 2027, 12:48pm: "to be done once a week at the same time ...
-- maybe about 11 a.m.?"; 12:49pm: "just one single text for those that sign up ... The single text can summarise everything that's happened
-- during the week"). Until now they went at 10am on any day there were new sales. NEEDS 129.
--
-- One text a number a week, with every new sale in all the suburbs it chose, also when it signed up more than once. No new sale, no text.
-- It is called the Saturday Sales Summary (Tim, 1:18pm the same day). Every home by address and sold date while they all fit; when they don't, how many in each suburb. Never a price.
-- The hour is NZ time, summer and winter: the job is called at 22:00, 22:30, 23:00 and 23:30 UTC and goes on only when it is 11 here. On a
-- Saturday it runs at 11:00 and again at 11:30, for a text the first run couldn't send; a number that had one gets no second.
-- Every other day it still runs once (11am, it was 10am), for what isn't a sale text: a first text the day's limit held back, and the
-- requests nobody confirmed. The first text answers a person's own tap, so it still goes at once, any hour.
-- Sales filed after 11am wait for the next Saturday. Over the day's 200 texts, those left wait for it too, and go first.
--
-- Changed: report_texts_run (129's text, only the lines marked 130), report_text_sales, report_text_confirm and report_texts_ask (the words
-- people see), and the job report-texts-daily. New: report_texts_weekly. No table, no column, and no row but the job's. It stops if any has changed on live since.
-- Undo: 130_saturday_texts_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.report_text_sales(text[],jsonb,text)'::regprocedure)) <> 'dffea43704d41c71095b311d4830df72'
     or md5(pg_get_functiondef('public.report_text_confirm(text[],text)'::regprocedure)) <> '490d13ea34d77f5feaeb29a8d009451c'
     or md5(pg_get_functiondef('public.report_texts_ask()'::regprocedure)) <> '6821b77d3078dcb2b5b5b44814df75b5'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> '2f942cd4c1bf2565b54f37d6921ae04f' then
    raise exception 'One of the sale texts'' functions has changed since this was written. Nothing was changed';
  end if;
end $x$;

-- the hour the week's sale texts go: Saturday, 11am to noon, NZ time, summer and winter. The one place that says so
create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $$
  select extract(isodow from p_at at time zone 'Pacific/Auckland') = 6 and extract(hour from p_at at time zone 'Pacific/Auckland') = 11 $$;
revoke all on function public.report_texts_weekly(timestamptz) from public, anon, authenticated;
grant execute on function public.report_texts_weekly(timestamptz) to service_role;

CREATE OR REPLACE FUNCTION public.report_text_sales(p_entries text[], p_sales jsonb, p_link text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; a text; d date; sold text; ads text[] := '{}'; cnt text[]; num int[]; m int; rest int;   -- 130
  nm constant text := 'Saturday Sales Summary. ';   -- 130: Tim's name for it (1 January 2027, 1:18pm)
  sign text := p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || sign;   -- 078
  -- every home by its address, while they all fit in the one text (130: all of them or none, so nobody wonders which was left out)
  for i in 0 .. least(n, 8) - 1 loop
    a := left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
    d := (p_sales->i->>3)::date;   -- 090: its sold date, with the year when it isn't this one
    sold := coalesce(', sold ' || to_char(d, 'FMDD FMMonth') || case when extract(year from d) <> extract(year from now() at time zone 'Pacific/Auckland') then to_char(d, ' YYYY') else '' end, '');
    ads := ads || (a || sold);
  end loop;
  t := nm || case when n = 1 then 'Sale' else n || ' sales' end || ' published' || case when n > 1 and cardinality(hit) > 1 then '' else ' in ' || en end;   -- 130: each address says its suburb
  if n <= 8 and length(t || ': ' || array_to_string(ads, '; ') || '.' || tail) <= 306 then return t || ': ' || array_to_string(ads, '; ') || '.' || tail; end if;
  if n = 1 then   -- 090: one home whose date doesn't fit, then not the address either
    return case when length(t || ': ' || a || '.' || tail) <= 306 then t || ': ' || a || '.' else t || '.' end || tail;
  end if;
  -- 130: more than fit: how many in each suburb they chose, the busiest first, as many suburbs as fit. A sale in two of their choices (a
  -- suburb, and a group it is in) counts once, in the suburb of that name
  tail := ' See the latest one and its price: ' || sign;
  if cardinality(hit) = 1 then return t || '.' || tail; end if;
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x),
       u as materialized (select z.y, z.o, coalesce((select g.ss from g where g.nm = z.y limit 1), jsonb_build_array(z.y)) ss from unnest(hit) with ordinality z(y, o)),
       s as materialized (select e->>2 sub, count(*)::int c from jsonb_array_elements(p_sales) e group by 1),
       f as (select s.c, (select u.o from u where u.ss ? s.sub order by u.y = s.sub desc, u.o limit 1) o from s),
       q as (select u.y, u.o, sum(f.c)::int c from f join u on u.o = f.o group by u.y, u.o)
  select array_agg(left(public.report_text_gsm(q.y), 60) || ' ' || q.c order by q.c desc, q.o), array_agg(q.c order by q.c desc, q.o) into cnt, num from q;
  m := coalesce(cardinality(cnt), 0);
  for k in reverse m .. 1 loop
    rest := n - (select sum(v) from unnest(num[1:k]) v);
    t := nm || n || ' sales published: ' || case when k = 1 then cnt[1] when rest > 0 then array_to_string(cnt[1:k], ', ') else array_to_string(cnt[1:k - 1], ', ') || ' and ' || cnt[k] end
      || case when rest > 0 then ', and ' || rest || ' more in your other suburbs' else '' end || '.';
    if length(t || tail) <= 306 then return t || tail; end if;
  end loop;
  return nm || n || ' sales published in your suburbs.' || tail;
end $function$;

CREATE OR REPLACE FUNCTION public.report_text_confirm(p_entries text[], p_link text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select 'You''re signed up for the Saturday Sales Summary for ' || public.report_text_names(p_entries) || ', at about 11am. Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_ask()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('heading', 'Know what''s sold near you', 'line', 'The Saturday Sales Summary: one text a week, at about 11am, with the new sales published in the suburbs you choose and a link to see one and its price.',   -- 130
    'note', 'No new sales, no text. Sales are published after the agent records them, so a text can come days or weeks after the sold sign.',   -- 130
    'button', 'Text me about sales near me',   -- 090
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  marks jsonb; ents text[]; w record; y text;   -- 130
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
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3
        and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%'
          and g.created_at > now() - interval '2 hours'))   -- 130: one refused at 11:00 on a Saturday isn't tried again at 11:30: its three tries are for three mornings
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
  -- 130: the sale texts go in the week's hour only (report_texts_weekly: Saturday 11am, NZ time). Everything above runs every day
  for r in select * from public.report_texts where public.report_texts_weekly(now()) and kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- 130: one sale text a number a week (it was one a day). Six days, so a text that went late in the hour never puts off the next Saturday's
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '6 days') then continue; end if;
    -- 130: a number that signed up more than once has every one of its suburbs in the one text. Each suburb keeps the day its own sign-up
    -- counts from (the earliest, when two chose it), so a later one never hides another's sales
    marks := '{}'::jsonb; ents := r.suburbs;
    for w in select x.suburbs, x.seen_to from public.report_texts x where x.kind = 'sold' and x.status = 'checked' and x.suburb is not null and x.mobile_e164 = r.mobile_e164
        order by x.id <> r.id, x.checked_at, x.id loop
      ents := ents || array(select z.v from unnest(w.suburbs) with ordinality z(v, o) where z.v <> all (ents) order by z.o);
      foreach y in array public.report_text_subs_all(w.suburbs) loop   -- 077 (review): worked out once, never inside the query below
        marks := marks || jsonb_build_object(y, least((marks->>y)::timestamptz, w.seen_to));
      end loop;
    end loop;
    subs := array(select jsonb_object_keys(marks));
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > (marks->>(e->>2))::timestamptz and m.created_at <= built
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
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(ents, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(ents, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$
;

do $mm$ begin
perform cron.schedule('report-texts-daily', '0,30 22,23 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts) and extract(hour from now() at time zone 'Pacific/Auckland') = 11
    and (extract(minute from now()) < 30 or public.report_texts_weekly(now()))$cron$);
end $mm$;$mig$;
    for r in select * from (values ('2027-01-08 22:00+00', true), ('2027-01-08 21:59:59+00', false), ('2027-01-08 22:59:59+00', true), ('2027-01-08 23:00+00', false), ('2027-01-09 22:00+00', false), ('2027-01-07 22:00+00', false),
        ('2027-07-09 23:00+00', true), ('2027-07-09 22:30+00', false), ('2027-04-02 22:00+00', true), ('2027-04-09 23:00+00', true), ('2027-04-09 22:00+00', false), ('2027-09-24 23:00+00', true), ('2027-10-01 22:00+00', true), ('2027-10-01 23:00+00', false)) v(t, want) loop
      if public.report_texts_weekly(r.t::timestamptz) is distinct from r.want then bad := bad || 'THE HOUR IS WRONG AT ' || r.t || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    -- the job's own times and its own condition, for two years: once a day at 11:00 here, and at 11:30 too on a Saturday
    select q.command, q.schedule into cl, x from cron.job q where q.jobname = 'report-texts-daily';
    if x <> '0,30 22,23 * * *' then bad := bad || 'THE JOB''S TIMES ARE ' || x || '; '; else n_ok := n_ok + 1; end if;
    cl := split_part(cl, 'from public.report_texts) and ', 2); if cl = '' or position('now()' in cl) = 0 then raise exception 'no condition in the job'; end if;
    n := null;
    for r in execute 'select extract(isodow from l) = 6 sat, count(*) filter (where ok) c, string_agg(to_char(l, ''HH24:MI''), '','' order by l) filter (where ok) at
        from (select t at time zone ''Pacific/Auckland'' l, (' || replace(cl, 'now()', 't') || ') ok from generate_series(timestamptz ''2027-01-01 00:00+00'', ''2028-12-30 23:30+00'', ''30 minutes'') t where extract(hour from t at time zone ''UTC'') in (22, 23)) q
        group by l::date, 1' loop
      n := coalesce(n, 0) + 1;
      if r.at is distinct from (case when r.sat then '11:00,11:30' else '11:00' end) then bad := bad || 'A DAY RUNS AT ' || coalesce(r.at, 'no time') || '; '; exit; end if;
    end loop;
    if n is distinct from 730 then bad := bad || 'DAYS LOOKED AT: ' || coalesce(n, 0) || '; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE2';
  exception when others then if sqlerrm <> 'PIECE2' then bad := bad || 'PIECE 2 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 3: the words, quiet week to very busy. A sale here is [id, address, suburb, date sold, price] ═══
  begin
    execute $mig$-- 130: the sale texts go once a week, Saturday at 11am (Tim, by voice, 1 January 2027, 12:48pm: "to be done once a week at the same time ...
-- maybe about 11 a.m.?"; 12:49pm: "just one single text for those that sign up ... The single text can summarise everything that's happened
-- during the week"). Until now they went at 10am on any day there were new sales. NEEDS 129.
--
-- One text a number a week, with every new sale in all the suburbs it chose, also when it signed up more than once. No new sale, no text.
-- It is called the Saturday Sales Summary (Tim, 1:18pm the same day). Every home by address and sold date while they all fit; when they don't, how many in each suburb. Never a price.
-- The hour is NZ time, summer and winter: the job is called at 22:00, 22:30, 23:00 and 23:30 UTC and goes on only when it is 11 here. On a
-- Saturday it runs at 11:00 and again at 11:30, for a text the first run couldn't send; a number that had one gets no second.
-- Every other day it still runs once (11am, it was 10am), for what isn't a sale text: a first text the day's limit held back, and the
-- requests nobody confirmed. The first text answers a person's own tap, so it still goes at once, any hour.
-- Sales filed after 11am wait for the next Saturday. Over the day's 200 texts, those left wait for it too, and go first.
--
-- Changed: report_texts_run (129's text, only the lines marked 130), report_text_sales, report_text_confirm and report_texts_ask (the words
-- people see), and the job report-texts-daily. New: report_texts_weekly. No table, no column, and no row but the job's. It stops if any has changed on live since.
-- Undo: 130_saturday_texts_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.report_text_sales(text[],jsonb,text)'::regprocedure)) <> 'dffea43704d41c71095b311d4830df72'
     or md5(pg_get_functiondef('public.report_text_confirm(text[],text)'::regprocedure)) <> '490d13ea34d77f5feaeb29a8d009451c'
     or md5(pg_get_functiondef('public.report_texts_ask()'::regprocedure)) <> '6821b77d3078dcb2b5b5b44814df75b5'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> '2f942cd4c1bf2565b54f37d6921ae04f' then
    raise exception 'One of the sale texts'' functions has changed since this was written. Nothing was changed';
  end if;
end $x$;

-- the hour the week's sale texts go: Saturday, 11am to noon, NZ time, summer and winter. The one place that says so
create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $$
  select extract(isodow from p_at at time zone 'Pacific/Auckland') = 6 and extract(hour from p_at at time zone 'Pacific/Auckland') = 11 $$;
revoke all on function public.report_texts_weekly(timestamptz) from public, anon, authenticated;
grant execute on function public.report_texts_weekly(timestamptz) to service_role;

CREATE OR REPLACE FUNCTION public.report_text_sales(p_entries text[], p_sales jsonb, p_link text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; a text; d date; sold text; ads text[] := '{}'; cnt text[]; num int[]; m int; rest int;   -- 130
  nm constant text := 'Saturday Sales Summary. ';   -- 130: Tim's name for it (1 January 2027, 1:18pm)
  sign text := p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || sign;   -- 078
  -- every home by its address, while they all fit in the one text (130: all of them or none, so nobody wonders which was left out)
  for i in 0 .. least(n, 8) - 1 loop
    a := left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
    d := (p_sales->i->>3)::date;   -- 090: its sold date, with the year when it isn't this one
    sold := coalesce(', sold ' || to_char(d, 'FMDD FMMonth') || case when extract(year from d) <> extract(year from now() at time zone 'Pacific/Auckland') then to_char(d, ' YYYY') else '' end, '');
    ads := ads || (a || sold);
  end loop;
  t := nm || case when n = 1 then 'Sale' else n || ' sales' end || ' published' || case when n > 1 and cardinality(hit) > 1 then '' else ' in ' || en end;   -- 130: each address says its suburb
  if n <= 8 and length(t || ': ' || array_to_string(ads, '; ') || '.' || tail) <= 306 then return t || ': ' || array_to_string(ads, '; ') || '.' || tail; end if;
  if n = 1 then   -- 090: one home whose date doesn't fit, then not the address either
    return case when length(t || ': ' || a || '.' || tail) <= 306 then t || ': ' || a || '.' else t || '.' end || tail;
  end if;
  -- 130: more than fit: how many in each suburb they chose, the busiest first, as many suburbs as fit. A sale in two of their choices (a
  -- suburb, and a group it is in) counts once, in the suburb of that name
  tail := ' See the latest one and its price: ' || sign;
  if cardinality(hit) = 1 then return t || '.' || tail; end if;
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x),
       u as materialized (select z.y, z.o, coalesce((select g.ss from g where g.nm = z.y limit 1), jsonb_build_array(z.y)) ss from unnest(hit) with ordinality z(y, o)),
       s as materialized (select e->>2 sub, count(*)::int c from jsonb_array_elements(p_sales) e group by 1),
       f as (select s.c, (select u.o from u where u.ss ? s.sub order by u.y = s.sub desc, u.o limit 1) o from s),
       q as (select u.y, u.o, sum(f.c)::int c from f join u on u.o = f.o group by u.y, u.o)
  select array_agg(left(public.report_text_gsm(q.y), 60) || ' ' || q.c order by q.c desc, q.o), array_agg(q.c order by q.c desc, q.o) into cnt, num from q;
  m := coalesce(cardinality(cnt), 0);
  for k in reverse m .. 1 loop
    rest := n - (select sum(v) from unnest(num[1:k]) v);
    t := nm || n || ' sales published: ' || case when k = 1 then cnt[1] when rest > 0 then array_to_string(cnt[1:k], ', ') else array_to_string(cnt[1:k - 1], ', ') || ' and ' || cnt[k] end
      || case when rest > 0 then ', and ' || rest || ' more in your other suburbs' else '' end || '.';
    if length(t || tail) <= 306 then return t || tail; end if;
  end loop;
  return nm || n || ' sales published in your suburbs.' || tail;
end $function$;

CREATE OR REPLACE FUNCTION public.report_text_confirm(p_entries text[], p_link text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select 'You''re signed up for the Saturday Sales Summary for ' || public.report_text_names(p_entries) || ', at about 11am. Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_ask()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('heading', 'Know what''s sold near you', 'line', 'The Saturday Sales Summary: one text a week, at about 11am, with the new sales published in the suburbs you choose and a link to see one and its price.',   -- 130
    'note', 'No new sales, no text. Sales are published after the agent records them, so a text can come days or weeks after the sold sign.',   -- 130
    'button', 'Text me about sales near me',   -- 090
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  marks jsonb; ents text[]; w record; y text;   -- 130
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
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3
        and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%'
          and g.created_at > now() - interval '2 hours'))   -- 130: one refused at 11:00 on a Saturday isn't tried again at 11:30: its three tries are for three mornings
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
  -- 130: the sale texts go in the week's hour only (report_texts_weekly: Saturday 11am, NZ time). Everything above runs every day
  for r in select * from public.report_texts where public.report_texts_weekly(now()) and kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- 130: one sale text a number a week (it was one a day). Six days, so a text that went late in the hour never puts off the next Saturday's
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '6 days') then continue; end if;
    -- 130: a number that signed up more than once has every one of its suburbs in the one text. Each suburb keeps the day its own sign-up
    -- counts from (the earliest, when two chose it), so a later one never hides another's sales
    marks := '{}'::jsonb; ents := r.suburbs;
    for w in select x.suburbs, x.seen_to from public.report_texts x where x.kind = 'sold' and x.status = 'checked' and x.suburb is not null and x.mobile_e164 = r.mobile_e164
        order by x.id <> r.id, x.checked_at, x.id loop
      ents := ents || array(select z.v from unnest(w.suburbs) with ordinality z(v, o) where z.v <> all (ents) order by z.o);
      foreach y in array public.report_text_subs_all(w.suburbs) loop   -- 077 (review): worked out once, never inside the query below
        marks := marks || jsonb_build_object(y, least((marks->>y)::timestamptz, w.seen_to));
      end loop;
    end loop;
    subs := array(select jsonb_object_keys(marks));
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > (marks->>(e->>2))::timestamptz and m.created_at <= built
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
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(ents, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(ents, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$
;

do $mm$ begin
perform cron.schedule('report-texts-daily', '0,30 22,23 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts) and extract(hour from now() at time zone 'Pacific/Auckland') = 11
    and (extract(minute from now()) < 30 or public.report_texts_weekly(now()))$cron$);
end $mm$;$mig$;
    dd := ', sold ' || to_char(td - 9, 'FMDD FMMonth') || case when extract(year from td - 9) <> extract(year from td) then to_char(td - 9, ' YYYY') else '' end;
    create temp table t130 (n int, chosen text[], sold jsonb, want text) on commit drop;
    insert into t130 values
      (1, array['Rcvale'], '[["","12 Sample Street","Rcvale"]]', 'Saturday Sales Summary. Sale published in Rcvale: 12 Sample Street' || dd || '. See the home and its price: ' || lk),
      (2, array['Rcvale', 'Rchill'], '[["","12 Sample Street","Rcvale"],["","4 Sample Road","Rchill"]]', 'Saturday Sales Summary. 2 sales published: 12 Sample Street, Rcvale' || dd || '; 4 Sample Road, Rchill' || dd || '. See the first one and its price: ' || lk),
      (3, array['Rcvale'], '[["","1 Ash St","Rcvale"],["","2 Ash St","Rcvale"],["","3 Ash St","Rcvale"]]', 'Saturday Sales Summary. 3 sales published in Rcvale: 1 Ash St' || dd || '; 2 Ash St' || dd || '; 3 Ash St' || dd || '. See the first one and its price: ' || lk),
      (4, array['Rcvale'], (select jsonb_agg(jsonb_build_array('', i || ' Sample Street', 'Rcvale')) from generate_series(1, 7) i), 'Saturday Sales Summary. 7 sales published in Rcvale. See the latest one and its price: ' || lk),
      (5, array['Rcbay', 'Rcvale', 'Rchill', 'Rcnone'], (select jsonb_agg(jsonb_build_array('', i || ' Sample Street', case when i <= 5 then 'Rcvale' when i <= 9 then 'Rchill' else 'Rcbay' end)) from generate_series(1, 12) i),
        'Saturday Sales Summary. 12 sales published: Rcvale 5, Rchill 4 and Rcbay 3. See the latest one and its price: ' || lk);
    for r in select * from t130 order by n loop
      select jsonb_agg(e || jsonb_build_array(to_char(td - 9, 'YYYY-MM-DD'), 987654)) into j from jsonb_array_elements(r.sold) e;
      one := public.report_text_sales(r.chosen, j, lk);
      if one is distinct from r.want || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.' then bad := bad || 'WORDS ' || r.n || ' READ: ' || one || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    -- a suburb and a group it is in, both chosen: each sale once (only when a group is on record)
    select g into j from jsonb_array_elements(public.report_groups()) g where jsonb_array_length(g->'suburbs') > 1 limit 1;
    if j is not null then
      x := j->'suburbs'->>0;
      one := public.report_text_sales(array[j->>'name', x], (select jsonb_agg(jsonb_build_array('', i || ' A Very Long Sample Street Name', case when i <= 6 then x else j->'suburbs'->>1 end, to_char(td, 'YYYY-MM-DD'), 1)) from generate_series(1, 8) i), lk);
      if x <> j->>'name' and one not like 'Saturday Sales Summary. 8 sales published: ' || public.report_text_gsm(x) || ' 6 and ' || public.report_text_gsm(j->>'name') || ' 2.%' then bad := bad || 'A GROUP AND ITS SUBURB READ: ' || one || '; '; else n_ok := n_ok + 1; end if;
    end if;
    -- a great many suburbs with long names, every size of week: never longer than two texts, never a price, and the counts always add up
    names := array(select 'Rc ' || repeat(chr(97 + i % 26), 3 + (i * 7) % 24) || ' Bay ' || i from generate_series(1, 40) i);
    longest := 0;
    foreach n in array array[1, 2, 3, 4, 5, 8, 9, 15, 40, 100, 400] loop
      foreach n2 in array array[1, 2, 3, 5, 12, 40] loop
        one := public.report_text_sales(names[1:n2], (select jsonb_agg(jsonb_build_array('', i || ' Sample Street With A Very Long Name Indeed', names[1 + (i * i) % n2], to_char(td - 400, 'YYYY-MM-DD'), 987654)) from generate_series(1, n) i), lk);
        longest := greatest(longest, length(one));
        if length(one) > 306 or one ~ '987|\$|just sold' or position(lk in one) = 0 or one not like '% Reply STOP to end.' then bad := bad || 'WORDS FOR ' || n || ' IN ' || n2 || ': ' || one || '; '; end if;
        if one like '% sales published: %' and (select sum((z.m)[1]::int) from regexp_matches(split_part(split_part(one, ' published: ', 2), '. See', 1), '(?:Bay \d+ |and )(\d+)(?=,| and|$| more)', 'g') z(m)) <> n then bad := bad || 'THE COUNTS DON''T ADD UP: ' || one || '; '; end if;
      end loop;
    end loop;
    if bad = '' then n_ok := n_ok + 1; end if;
    one := public.report_text_confirm(array['Rcvale', 'Rchill'], lk);
    if one <> 'You''re signed up for the Saturday Sales Summary for Rcvale and Rchill, at about 11am. Tap to confirm: ' || lk || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.' then bad := bad || 'THE FIRST TEXT READS: ' || one || '; '; else n_ok := n_ok + 1; end if;
    if length(public.report_text_confirm(names, lk)) > 306 or length(public.report_text_confirm(array[repeat('a', 60), repeat('b', 60)], lk)) > 306 or length(public.report_text_confirm(array[repeat('a', 45), repeat('b', 45), 'c'], lk)) > 306 then bad := bad || 'THE FIRST TEXT IS TOO LONG; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE3';
  exception when others then if sqlerrm <> 'PIECE3' then bad := bad || 'PIECE 3 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  -- ═══ piece 4: who is texted, and when ═══
  begin
    execute $mig$-- 130: the sale texts go once a week, Saturday at 11am (Tim, by voice, 1 January 2027, 12:48pm: "to be done once a week at the same time ...
-- maybe about 11 a.m.?"; 12:49pm: "just one single text for those that sign up ... The single text can summarise everything that's happened
-- during the week"). Until now they went at 10am on any day there were new sales. NEEDS 129.
--
-- One text a number a week, with every new sale in all the suburbs it chose, also when it signed up more than once. No new sale, no text.
-- It is called the Saturday Sales Summary (Tim, 1:18pm the same day). Every home by address and sold date while they all fit; when they don't, how many in each suburb. Never a price.
-- The hour is NZ time, summer and winter: the job is called at 22:00, 22:30, 23:00 and 23:30 UTC and goes on only when it is 11 here. On a
-- Saturday it runs at 11:00 and again at 11:30, for a text the first run couldn't send; a number that had one gets no second.
-- Every other day it still runs once (11am, it was 10am), for what isn't a sale text: a first text the day's limit held back, and the
-- requests nobody confirmed. The first text answers a person's own tap, so it still goes at once, any hour.
-- Sales filed after 11am wait for the next Saturday. Over the day's 200 texts, those left wait for it too, and go first.
--
-- Changed: report_texts_run (129's text, only the lines marked 130), report_text_sales, report_text_confirm and report_texts_ask (the words
-- people see), and the job report-texts-daily. New: report_texts_weekly. No table, no column, and no row but the job's. It stops if any has changed on live since.
-- Undo: 130_saturday_texts_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.report_text_sales(text[],jsonb,text)'::regprocedure)) <> 'dffea43704d41c71095b311d4830df72'
     or md5(pg_get_functiondef('public.report_text_confirm(text[],text)'::regprocedure)) <> '490d13ea34d77f5feaeb29a8d009451c'
     or md5(pg_get_functiondef('public.report_texts_ask()'::regprocedure)) <> '6821b77d3078dcb2b5b5b44814df75b5'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> '2f942cd4c1bf2565b54f37d6921ae04f' then
    raise exception 'One of the sale texts'' functions has changed since this was written. Nothing was changed';
  end if;
end $x$;

-- the hour the week's sale texts go: Saturday, 11am to noon, NZ time, summer and winter. The one place that says so
create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $$
  select extract(isodow from p_at at time zone 'Pacific/Auckland') = 6 and extract(hour from p_at at time zone 'Pacific/Auckland') = 11 $$;
revoke all on function public.report_texts_weekly(timestamptz) from public, anon, authenticated;
grant execute on function public.report_texts_weekly(timestamptz) to service_role;

CREATE OR REPLACE FUNCTION public.report_text_sales(p_entries text[], p_sales jsonb, p_link text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; a text; d date; sold text; ads text[] := '{}'; cnt text[]; num int[]; m int; rest int;   -- 130
  nm constant text := 'Saturday Sales Summary. ';   -- 130: Tim's name for it (1 January 2027, 1:18pm)
  sign text := p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || sign;   -- 078
  -- every home by its address, while they all fit in the one text (130: all of them or none, so nobody wonders which was left out)
  for i in 0 .. least(n, 8) - 1 loop
    a := left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
    d := (p_sales->i->>3)::date;   -- 090: its sold date, with the year when it isn't this one
    sold := coalesce(', sold ' || to_char(d, 'FMDD FMMonth') || case when extract(year from d) <> extract(year from now() at time zone 'Pacific/Auckland') then to_char(d, ' YYYY') else '' end, '');
    ads := ads || (a || sold);
  end loop;
  t := nm || case when n = 1 then 'Sale' else n || ' sales' end || ' published' || case when n > 1 and cardinality(hit) > 1 then '' else ' in ' || en end;   -- 130: each address says its suburb
  if n <= 8 and length(t || ': ' || array_to_string(ads, '; ') || '.' || tail) <= 306 then return t || ': ' || array_to_string(ads, '; ') || '.' || tail; end if;
  if n = 1 then   -- 090: one home whose date doesn't fit, then not the address either
    return case when length(t || ': ' || a || '.' || tail) <= 306 then t || ': ' || a || '.' else t || '.' end || tail;
  end if;
  -- 130: more than fit: how many in each suburb they chose, the busiest first, as many suburbs as fit. A sale in two of their choices (a
  -- suburb, and a group it is in) counts once, in the suburb of that name
  tail := ' See the latest one and its price: ' || sign;
  if cardinality(hit) = 1 then return t || '.' || tail; end if;
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x),
       u as materialized (select z.y, z.o, coalesce((select g.ss from g where g.nm = z.y limit 1), jsonb_build_array(z.y)) ss from unnest(hit) with ordinality z(y, o)),
       s as materialized (select e->>2 sub, count(*)::int c from jsonb_array_elements(p_sales) e group by 1),
       f as (select s.c, (select u.o from u where u.ss ? s.sub order by u.y = s.sub desc, u.o limit 1) o from s),
       q as (select u.y, u.o, sum(f.c)::int c from f join u on u.o = f.o group by u.y, u.o)
  select array_agg(left(public.report_text_gsm(q.y), 60) || ' ' || q.c order by q.c desc, q.o), array_agg(q.c order by q.c desc, q.o) into cnt, num from q;
  m := coalesce(cardinality(cnt), 0);
  for k in reverse m .. 1 loop
    rest := n - (select sum(v) from unnest(num[1:k]) v);
    t := nm || n || ' sales published: ' || case when k = 1 then cnt[1] when rest > 0 then array_to_string(cnt[1:k], ', ') else array_to_string(cnt[1:k - 1], ', ') || ' and ' || cnt[k] end
      || case when rest > 0 then ', and ' || rest || ' more in your other suburbs' else '' end || '.';
    if length(t || tail) <= 306 then return t || tail; end if;
  end loop;
  return nm || n || ' sales published in your suburbs.' || tail;
end $function$;

CREATE OR REPLACE FUNCTION public.report_text_confirm(p_entries text[], p_link text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select 'You''re signed up for the Saturday Sales Summary for ' || public.report_text_names(p_entries) || ', at about 11am. Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_ask()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('heading', 'Know what''s sold near you', 'line', 'The Saturday Sales Summary: one text a week, at about 11am, with the new sales published in the suburbs you choose and a link to see one and its price.',   -- 130
    'note', 'No new sales, no text. Sales are published after the agent records them, so a text can come days or weeks after the sold sign.',   -- 130
    'button', 'Text me about sales near me',   -- 090
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_run()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
  marks jsonb; ents text[]; w record; y text;   -- 130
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
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3
        and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%'
          and g.created_at > now() - interval '2 hours'))   -- 130: one refused at 11:00 on a Saturday isn't tried again at 11:30: its three tries are for three mornings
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
  -- 130: the sale texts go in the week's hour only (report_texts_weekly: Saturday 11am, NZ time). Everything above runs every day
  for r in select * from public.report_texts where public.report_texts_weekly(now()) and kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
    if tell is not null then exit; end if;   -- 078: the day's texts already used up by the first texts
    if public.text_stopped(r.mobile_e164) then continue; end if;   -- (review) that number asked us to stop
    -- 130: one sale text a number a week (it was one a day). Six days, so a text that went late in the hour never puts off the next Saturday's
    -- 077 (second review): another sign-up's text today no longer moves this one's mark on (it could lose a sale); what that number has
    -- had is known sale by sale (text_log.sale_ids, below)
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '6 days') then continue; end if;
    -- 130: a number that signed up more than once has every one of its suburbs in the one text. Each suburb keeps the day its own sign-up
    -- counts from (the earliest, when two chose it), so a later one never hides another's sales
    marks := '{}'::jsonb; ents := r.suburbs;
    for w in select x.suburbs, x.seen_to from public.report_texts x where x.kind = 'sold' and x.status = 'checked' and x.suburb is not null and x.mobile_e164 = r.mobile_e164
        order by x.id <> r.id, x.checked_at, x.id loop
      ents := ents || array(select z.v from unnest(w.suburbs) with ordinality z(v, o) where z.v <> all (ents) order by z.o);
      foreach y in array public.report_text_subs_all(w.suburbs) loop   -- 077 (review): worked out once, never inside the query below
        marks := marks || jsonb_build_object(y, least((marks->>y)::timestamptz, w.seen_to));
      end loop;
    end loop;
    subs := array(select jsonb_object_keys(marks));
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (subs) and   -- 077: every suburb they chose, in the one text
             m.created_at > (marks->>(e->>2))::timestamptz and m.created_at <= built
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
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(ents, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(ents, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $function$
;

do $mm$ begin
perform cron.schedule('report-texts-daily', '0,30 22,23 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts) and extract(hour from now() at time zone 'Pacific/Auckland') = 11
    and (extract(minute from now()) < 30 or public.report_texts_weekly(now()))$cron$);
end $mm$;$mig$;
    create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $q$ select current_setting('t130.open') = 'yes' $q$;
    perform set_config('t130.open', 'no', true);
    update public.offer_settings set texts_on = true, texts_replies_clean_at = now(), texts_replies_starved_at = null where id;
    -- nobody real is looked at: as if this week's text had gone to them
    insert into public.text_log (to_norm, body, purpose, status, sent_at) select distinct q.mobile_e164, 'RC', 'report_sold', 'sent', now() from public.report_texts q where q.kind = 'sold' and q.status = 'checked';
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in) values
      ('Rcvale', '1 Rcweek Street', td - 3, now() - interval '6 days', 500001, 'House', 'reinz', false, false), ('Rcvale', '2 Rcweek Street', td - 9, now() - interval '3 days', 500002, 'House', 'reinz', false, false),
      ('Rchill', '3 Rcweek Street', td - 4, now() - interval '1 second', 500003, 'House', 'reinz', false, false), ('Rcbay', '4 Rcweek Street', td - 5, now() - interval '2 days', 500004, 'House', 'reinz', false, false),
      ('Rcbay', '5 Rcweek Street', td - 6, now() - interval '20 days', 500005, 'House', 'reinz', false, false), ('Rcvale', '6 Rcweek Street', td - 90, now() - interval '1 day', 500006, 'House', 'reinz', false, false);
    -- 1: two suburbs. 2 and 3: one number, two sign-ups. 4: a suburb with nothing new. 5: stopped. 6: a first text went yesterday (it must not put Saturday's off)
    for n in 1 .. 6 loop
      insert into public.report_signups (first_name, last_name, email, token_hash, via, net_hash) values ('Rctest', 'Rcweek', 'rc-week-' || n || '@example.com', encode(sha256(('rc-week-' || n)::bytea), 'hex'), 'online', repeat('c', 64)) returning id into id1;
      ids := ids || id1; names := case n when 1 then array['Rcvale', 'Rchill'] when 2 then array['Rcvale'] when 3 then array['Rcbay', 'Rcvale'] when 4 then array['Rcnone'] when 5 then array['Rcvale'] else array['Rchill'] end;
      insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to, checked_at, proven_at, last_text_at) values
        (id1, 'sold', 'checked', '029 9999 939' || case n when 3 then 2 else n end, '+64299999939' || case n when 3 then 2 else n end, names[1], names, 'RC', now(), now() - interval '8 days', now() - interval '20 days', now(), case when n = 6 then now() - interval '19 hours' end);
    end loop;
    perform public.text_stop_number('+642999999395', 'reply', 'RC');
    delete from public.report_cache where id = 1;
    j := public.report_texts_run();
    if jsonb_array_length(j->'texts') <> 0 or exists (select 1 from public.report_texts q where q.signup_id = any (ids) and (q.pending_to is not null or q.seen_to > now() - interval '7 days')) then bad := bad || 'NOT THE HOUR, AND A SALE TEXT WENT OR A MARK MOVED; '; else n_ok := n_ok + 1; end if;
    if (j->>'on') is distinct from 'true' then bad := bad || 'THE DAILY RUN SAYS TEXTS ARE OFF; '; else n_ok := n_ok + 1; end if;
    perform set_config('t130.open', 'yes', true);
    j := public.report_texts_run();
    if (select count(*) from jsonb_array_elements(j->'texts')) <> 3 or (select count(distinct e->>'to') from jsonb_array_elements(j->'texts') e) <> 3 then bad := bad || 'TEXTS ON THE SATURDAY: ' || (select coalesce(string_agg(e->>'to', ','), 'none') from jsonb_array_elements(j->'texts') e) || '; '; else n_ok := n_ok + 1; end if;
    for r in select * from (values ('+642999999391', '1,2,3', 'Saturday Sales Summary. 3 sales published:'), ('+642999999392', '1,2,4', 'Saturday Sales Summary. 3 sales published:%Rcvale%Rcbay'), ('+642999999396', '3', 'Saturday Sales Summary. Sale published in Rchill: 3 Rcweek Street')) v(t, homes, says) loop
      select string_agg(split_part(m.address, ' ', 1), ',' order by m.address) into x from public.text_log g join public.market_sales m on m.id = any (g.sale_ids) where g.to_norm = r.t and g.purpose = 'report_sold';
      select e->>'body' into y from jsonb_array_elements(j->'texts') e where e->>'to' = r.t;
      if x is distinct from r.homes or y not like r.says || '%' or y ~ '50000|\$' or length(y) > 306 then bad := bad || right(r.t, 1) || ' GOT ' || coalesce(x, 'none') || ': ' || coalesce(y, 'no text') || '; '; else n_ok := n_ok + 1; end if;
    end loop;
    if (select q.seen_to from public.report_texts q where q.signup_id = ids[4]) < now() - interval '1 hour' then bad := bad || 'NOTHING NEW, AND THE MARK DIDN''T MOVE; '; else n_ok := n_ok + 1; end if;
    -- half past: nobody gets a second; the one the texting company refused, and the one the first run had no time for, go again
    for r in select g.id, g.to_norm from public.text_log g where g.to_norm in ('+642999999391', '+642999999392', '+642999999396') and g.purpose = 'report_sold' loop
      perform public.text_log_result(r.id, case when right(r.to_norm, 1) = '1' then 'rc-1' end, case right(r.to_norm, 1) when '2' then 'MessageMedia said 400' when '6' then 'Not sent: the day''s run ran out of time, so the next run sends it' end);
    end loop;
    update public.text_log set created_at = now() - interval '30 minutes' where to_norm like '+64299999939_';
    j := public.report_texts_run();
    select string_agg(right(e->>'to', 1), ',' order by e->>'to') into x from jsonb_array_elements(j->'texts') e;
    if x is distinct from '2,6' then bad := bad || 'HALF PAST WENT TO ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    for r in select g.id from public.text_log g where g.to_norm like '+64299999939_' and g.status = 'queued' loop perform public.text_log_result(r.id, 'rc-' || r.id, null); end loop;
    -- midweek, with sales waiting: one a number a week, whatever the hour says
    update public.text_log set created_at = now() - interval '3 days' where to_norm like '+64299999939_';
    update public.report_texts set seen_to = now() - interval '8 days' where signup_id = any (ids);
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in) values ('Rchill', '9 Rcweek Street', td - 2, now() - interval '2 hours', 500009, 'House', 'reinz', false, false);
    delete from public.report_cache where id = 1;
    j := public.report_texts_run();
    if jsonb_array_length(j->'texts') <> 0 then bad := bad || 'A SECOND TEXT IN THE WEEK; '; else n_ok := n_ok + 1; end if;
    -- the Saturday after: only what is new since, and a busy week reads as counts
    update public.text_log set created_at = now() - interval '7 days', sent_at = sent_at - interval '7 days' where to_norm like '+64299999939_';
    update public.report_texts set seen_to = now() - interval '1 minute' where signup_id = any (ids);   -- one transaction has one now()
    insert into public.market_sales (suburb, address, sold_on, created_at, price, property_type, source, from_comps, past_year_in)
      select case when i <= 6 then 'Rcvale' else 'Rchill' end, (100 + i) || ' Rcbusy Avenue', td - 2 - i, now() - interval '1 second' + i * interval '1 millisecond', 600000 + i, 'House', 'reinz', false, false from generate_series(1, 10) i;
    delete from public.report_cache where id = 1;
    j := public.report_texts_run();
    select e->>'body' into y from jsonb_array_elements(j->'texts') e where e->>'to' = '+642999999391';
    if y is null or y not like 'Saturday Sales Summary. 10 sales published: Rcvale 6 and Rchill 4. See the latest one and its price: https://%' then bad := bad || 'THE BUSY WEEK READS: ' || coalesce(y, 'no text') || '; '; else n_ok := n_ok + 1; end if;
    select string_agg(split_part(m.address, ' ', 1), ',' order by m.address) into x from public.text_log g join public.market_sales m on m.id = any (g.sale_ids) where g.to_norm = '+642999999392' and g.status = 'queued';
    if x is distinct from '101,102,103,104,105,106' then bad := bad || 'THE NUMBER WITH TWO SIGN-UPS GOT ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    select left(m.address, 3) into x from public.text_log g join public.market_sales m on m.id = g.sale_ids[1] where g.to_norm = '+642999999391' and g.status = 'queued';
    if x is distinct from '101' then bad := bad || 'THE LINK OPENS ' || coalesce(x, 'none') || ', not the latest; '; else n_ok := n_ok + 1; end if;
    -- a first text refused at 11:00 waits for the next day, one that ran out of time doesn't (report_signups here: no email, never opened)
    for n in 7 .. 8 loop
      insert into public.report_signups (first_name, last_name, mobile, mobile_norm, token_hash, via, net_hash, way_in) values ('Rctest', 'Rcfirst', '029 9999 939' || n, public.crm_norm_value('mobile', '029 9999 939' || n), encode(sha256(('rc-week-' || n)::bytea), 'hex'), 'online', repeat('c', 64), 'texts_page') returning id into id1;
      ids := ids || id1;
      insert into public.report_texts (signup_id, kind, status, mobile, mobile_e164, suburb, suburbs, consent_words, consent_at, seen_to) values (id1, 'sold', 'waiting', '029 9999 939' || n, '+64299999939' || n, 'Rcvale', array['Rcvale'], 'RC', now(), now()) returning id into id1;
      insert into public.text_log (to_norm, body, purpose, status, error, ref_kind, ref_id, created_at) values ('+64299999939' || n, 'RC', 'report_first', 'failed', case n when 7 then 'MessageMedia said 400' else 'Not sent: the day''s run ran out of time, so the next run sends it' end, 'report_texts', id1, now() - interval '30 minutes');
    end loop;
    j := public.report_texts_run(); select string_agg(right(e->>'to', 1), ',' order by e->>'to') into x from jsonb_array_elements(j->'texts') e where e->>'purpose' = 'report_first';
    if x is distinct from '8' then bad := bad || 'HALF PAST, FIRST TEXTS WENT TO ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    update public.text_log set created_at = now() - interval '24 hours' where to_norm in ('+642999999397', '+642999999398');
    j := public.report_texts_run(); select string_agg(right(e->>'to', 1), ',' order by e->>'to') into x from jsonb_array_elements(j->'texts') e where e->>'purpose' = 'report_first';
    if x is distinct from '7' then bad := bad || 'THE NEXT MORNING, FIRST TEXTS WENT TO ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    delete from public.text_log where to_norm in ('+642999999397', '+642999999398'); update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'reply' where mobile_e164 in ('+642999999397', '+642999999398');
    -- the day's limit: nothing goes, no mark moves, and those left are first the next time
    update public.text_log set status = 'failed' where to_norm like '+64299999939_' and status = 'queued';
    update public.report_texts set pending_to = null where signup_id = any (ids);
    insert into public.text_log (to_norm, body, purpose, status, sent_at) select '+6429999940' || lpad(i::text, 2, '0'), 'RC', 'report_first', 'sent', now() from generate_series(1, greatest(0, public.report_texts_limit() - public.report_texts_used(interval '23 hours 30 minutes') - 1)) i;
    update public.report_texts set last_text_at = now() - interval '7 days' where signup_id = any (ids); update public.report_texts set last_text_at = now() - interval '14 days' where signup_id = ids[6];
    j := public.report_texts_run();
    select string_agg(right(e->>'to', 1), ',') into x from jsonb_array_elements(j->'texts') e;
    if x is distinct from '6' or j->'tell_tim' is null then bad := bad || 'AT THE LIMIT IT WENT TO ' || coalesce(x, 'none') || '; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.report_texts q where q.signup_id = any (ids[1:2]) and q.pending_to is not null) then bad := bad || 'LEFT OVER AT THE LIMIT, AND THE MARK MOVED; '; else n_ok := n_ok + 1; end if;
    if exists (select 1 from public.text_log g where g.purpose = 'report_sold' and g.created_at >= now() and g.body <> 'RC' and g.to_norm not like '+64299999939_') then bad := bad || 'SOMEONE ELSE WAS TEXTED A SALE; '; else n_ok := n_ok + 1; end if;
    raise exception 'PIECE4';
  exception when others then if sqlerrm <> 'PIECE4' then bad := bad || 'PIECE 4 STOPPED: ' || sqlerrm || '; '; end if;
  end;

  raise exception 'ROLLBACK 130: % checks passed, longest text %. %', n_ok, longest, case when bad = '' then 'NONE failed' else 'FAILED: ' || bad end;
end $t$;
