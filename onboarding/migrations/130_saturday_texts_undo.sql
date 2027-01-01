-- Undo of 130: the four functions and the job as they were (129 live), and the new function taken away. No row is touched: a sale already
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

select cron.schedule('report-texts-daily', '0 21 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts)$cron$);

drop function public.report_texts_weekly(timestamptz);
