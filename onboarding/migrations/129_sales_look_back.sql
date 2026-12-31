-- 129: the Sales library update looks back three months (Tim, 1 January 2027, 9:28am: "Look back 3 months"). REINZ keeps adding late sales:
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
 where closed_month >= (date_trunc('month', now() at time zone 'Pacific/Auckland') - interval '3 months')::date;
