-- 130: the sale texts go once a week, Saturday at 11am (Tim, by voice, 1 January 2027, 12:48pm: "to be done once a week at the same time ...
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

select cron.schedule('report-texts-daily', '0,30 22,23 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts) and extract(hour from now() at time zone 'Pacific/Auckland') = 11
    and (extract(minute from now()) < 30 or public.report_texts_weekly(now()))$cron$);
