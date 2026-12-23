-- 077: the sale alert texts, changed after Tim's own try (Tim, 6:00pm NZDT 23 December 2026). NOT applied. Written and tested on the local
-- stand-in only (tests/texts-suburbs-rollback.js).
--   "The first text should not be a sale, just a confirmation that they signed up."   report_text_confirm, in report_public_texts
--   "i do not want the price texted out. It should state the address and invite them to go onto the sales report to see it."
--                                                                                     report_text_sales, in report_texts_run
--   "the user should be able to select text notifications for multiple suburbs."       report_texts.suburbs
-- Still one text a day at most to a request (and to a number), now covering every suburb chosen; still 50 a day across the site.
--
-- New columns:
--   report_texts.suburbs   every suburb entry they chose, in their order. suburb (071) stays and is always the first of them, so what reads
--                          only suburb still works. Filled from suburb for the requests there now.
--   text_log.sale_ids      the sales a sale text covered (Sales library ids), so no number is texted the same sale twice
--                          (one taken out of the library and added again counts as new, as in 071).
--   text_log.lands         the suburb a text's link opens their report on (the first chosen, or the newest sale's). Null: as before.
-- New functions (nobody may call them directly): report_text_subs_all, report_text_hit, report_text_names, report_text_confirm,
--   report_text_sales. report_text_sold (071, the words with the price) is dropped, so nothing can write a price into a text.
-- Changed from 071, everything else word for word (create or replace keeps owner, grants, security definer and search_path):
--   report_texts_ask (the card's line and the consent words), report_texts_state and agent_report_signups (also suburbs),
--   report_public_texts, report_public_text_open (also the suburb to open on), report_texts_run.
-- The door (fn/sales_report_handler.ts) passes suburbs on and hands the page the suburb to open on: deploy it after this. An older page
-- or door still works: it sends one suburb.
-- Undo: first drop the check report_texts_suburbs_check (071's functions write only suburb), then the six functions (as create or replace)
-- and report_text_sold from 071, with report_text_sold's revoke; the three columns can stay. Before
-- applying this file again later: update public.report_texts set suburbs = array[suburb] where suburb is not null (someone may have asked
-- again since, for one suburb only).

-- (written so that it can be applied again after an undo: a list left behind by an undo is filled again where the one suburb has moved on)
alter table public.report_texts add column if not exists suburbs text[];
update public.report_texts set suburbs = array[suburb] where suburb is not null and suburbs[1] is distinct from suburb;
-- (review) the one suburb may be as long as an area's name can be (120, 071 said 60), so whichever is chosen first is taken
alter table public.report_texts drop constraint report_texts_suburb_check;
alter table public.report_texts add constraint report_texts_suburb_check check (length(suburb) between 1 and 120);
alter table public.report_texts drop constraint if exists report_texts_suburbs_check;
alter table public.report_texts add constraint report_texts_suburbs_check
  check ((suburb is null) = (suburbs is null) and (suburbs is null or (cardinality(suburbs) between 1 and 200 and suburbs[1] = suburb and array_position(suburbs, null) is null)));
alter table public.text_log add column if not exists lands text check (length(lands) between 1 and 120);   -- 120: the longest an area's name can be
alter table public.text_log add column if not exists sale_ids uuid[];   -- (second review) the sales a sale text covered

-- the suburbs (as the Sales library names them) that these entries of the report cover
-- (second review) the areas are read once a call, never once an entry
create or replace function public.report_text_subs_all(p_entries text[]) returns text[] language sql stable security definer set search_path = public as $$
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x)
  select coalesce(array_agg(distinct z), '{}') from unnest(p_entries) y,
    lateral jsonb_array_elements_text(coalesce((select g.ss from g where g.nm = y limit 1), jsonb_build_array(y))) z
$$;
-- the entries, in their order, that these sales (report rows) are in
create or replace function public.report_text_hit(p_entries text[], p_sales jsonb) returns text[] language sql stable security definer set search_path = public as $$
  with g as materialized (select x->>'name' nm, x->'suburbs' ss from jsonb_array_elements(public.report_groups()) x),
       s as materialized (select distinct e->>2 sub from jsonb_array_elements(coalesce(p_sales, '[]'::jsonb)) e)
  select coalesce(array_agg(u.y order by u.o), '{}') from unnest(p_entries) with ordinality u(y, o)
   where exists (select 1 from s where coalesce((select g.ss from g where g.nm = u.y limit 1), jsonb_build_array(u.y)) ? s.sub)
$$;
-- "Mornington", "Mornington and Roslyn", "Mornington, Roslyn and Maori Hill", "Mornington, Roslyn and 4 more": at most 100 characters, plain
create or replace function public.report_text_names(p_entries text[]) returns text language plpgsql stable set search_path = public as $$
declare n int := coalesce(cardinality(p_entries), 0); a text[]; t text;
begin
  if n = 0 then return ''; end if;
  select array_agg(left(public.report_text_gsm(x), 60) order by o) into a from unnest(p_entries) with ordinality u(x, o);
  if n = 1 then return a[1]; end if;
  t := case n when 2 then a[1] || ' and ' || a[2] when 3 then a[1] || ', ' || a[2] || ' and ' || a[3] else a[1] || ', ' || a[2] || ' and ' || (n - 2) || ' more' end;
  if length(t) > 100 and n = 3 then t := a[1] || ', ' || a[2] || ' and 1 more'; end if;
  if length(t) > 100 then t := a[1] || ' and ' || (n - 1) || ' more'; end if;
  return t;
end $$;
-- the first text: the sign-up confirmed, nothing about a sale
create or replace function public.report_text_confirm(p_entries text[], p_link text) returns text language sql stable set search_path = public as $$
  select 'You''re signed up for home sale texts in ' || public.report_text_names(p_entries) || '. Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$$;
-- a sale text: p_sales are report rows ([id, address, suburb, date, price, ...]), newest first, at least one. The address and an
-- invitation to the report; never a price. One: "Just sold in Mornington: 21 Example Street. See the price in your sales report: <link>".
-- More: "3 homes just sold in Mornington and Roslyn: 21 Example Street, Mornington; 4 Sample Lane, Roslyn and 1 more. See the prices in
-- your sales report: <link>". Only the suburbs with a sale in this text are named. At most two SMS parts (306 GSM characters): an address
-- is cut at 40 characters, and fewer are named when it is still longer.
create or replace function public.report_text_sales(p_entries text[], p_sales jsonb, p_link text) returns text language plpgsql stable set search_path = public as $$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; ad text[] := '{}';
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := ' See the price' || case when n > 1 then 's' else '' end || ' in your sales report: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  for i in 0 .. least(n, 2) - 1 loop
    ad := ad || left(public.report_text_gsm(p_sales->i->>1 || case when many then ', ' || (p_sales->i->>2) else '' end), 40);
  end loop;
  if n = 1 then return 'Just sold in ' || en || ': ' || ad[1] || '.' || tail; end if;
  for k in reverse 2 .. 0 loop
    t := n || ' homes just sold in ' || en || case when k = 0 then '.' else ': ' || array_to_string(ad[1:k], '; ') || case when n > k then ' and ' || (n - k) || ' more.' else '.' end end;
    exit when length(t || tail) <= 306;
  end loop;
  return t || tail;
end $$;
drop function if exists public.report_text_sold(text, jsonb, text, boolean);

-- the card's words (the page shows them exactly), and the consent words kept with a yes
create or replace function public.report_texts_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('heading', 'Know the moment a home sells near you', 'line', 'A short text when a home sells in the suburbs you choose, with a link to see it in your report.',
    'button', 'Text me when a home sells',
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$$;

-- the card's state (071): also every suburb chosen
create or replace function public.report_texts_state(p_signup uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('on', coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held(), 'ask', public.report_texts_ask(),
    'state', case when r.id is null then 'none' when r.status = 'stopped' then 'stopped' when r.status = 'unchecked' then 'none'
      when r.status = 'checked' then 'on' else 'waiting' end,
    'unchecked', coalesce(r.status = 'unchecked', false), 'suburb', r.suburb, 'suburbs', to_jsonb(r.suburbs), 'mobile', coalesce(r.mobile, c.mobile, s.mobile), 'checked', coalesce(r.checked_at is not null and r.status <> 'stopped', false),
    'texted', coalesce((select true from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = r.id and g.to_norm = r.mobile_e164 and g.purpose = 'report_first'
      and g.status <> 'failed' limit 1), false),
    'number_stopped', coalesce(public.text_stopped(r.mobile_e164), false),   -- (review) their number asked us to stop (a STOP reply, or Tim)
    'call_mobile', coalesce((select x.mobile from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1), c.mobile, r.mobile, s.mobile),
    'call_checked', exists (select 1 from public.report_texts x where x.signup_id = s.id and x.checked_at is not null))
    from public.report_signups s left join public.report_texts r on r.signup_id = s.id and r.kind = 'sold' left join public.report_texts c on c.signup_id = s.id and c.kind = 'call'
   where s.id = p_signup
$$;

-- the card (071): one or more suburbs, and a first text that only confirms
create or replace function public.report_public_texts(p_token text, p_net text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; r public.report_texts; c public.report_texts; e164 text; mo text; ent text; on_ boolean; rows_ jsonb; code text; body text; snd jsonb; cap jsonb;
  newnum boolean; owed boolean; again boolean; first_ boolean; fname text; w jsonb := public.report_texts_ask(); nhits int; pv text;
  proven boolean; recent boolean;   -- (third review)
  ents text[];   -- 077: every suburb they chose, in their order
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  -- (fourth review) the lock order (the top of this file): the sign-up row first (a new request row takes a key-share lock on it, so
  -- an opened link holding it while it waits for the advisory lock below would otherwise deadlock with this), then the advisory lock
  perform 1 from public.report_signups where id = s.id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  select * into r from public.report_texts where signup_id = s.id and kind = 'sold' for update;
  select * into c from public.report_texts where signup_id = s.id and kind = 'call' for update;
  on_ := coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held();   -- (third review) held: as off
  -- their own stop: always honoured
  if coalesce(p->>'stop', '') = 'true' then
    if r.id is not null and r.status <> 'stopped' then
      update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'page', pending_to = null where id = r.id;
    end if;
    return jsonb_build_object('ok', true, 'texts', public.report_texts_state(s.id), 'send', null);
  end if;
  mo := btrim(coalesce(p->>'mobile', ''));
  -- "Ask Tim to call me": the call's own row only (never the sold request)
  if coalesce(p->>'call', '') = 'true' then
    if mo = '' then
      -- a number of theirs already proven by a text link; else the one they gave last, not checked (or the old form's: nothing said)
      select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1;
      if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null); end if;
      return jsonb_build_object('ok', true, 'mobile', coalesce(c.mobile, r.mobile, s.mobile), 'checked', case when c.id is not null or r.id is not null then false end, 'send', null);
    end if;
    e164 := public.report_text_e164(mo);
    if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
    select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.mobile_e164 = e164 and x.checked_at is not null order by x.checked_at desc limit 1;
    if pv is null and public.report_text_proven_by(s.id, e164) then pv := mo; end if;   -- (third review) proven by an earlier link of theirs
    if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null); end if;   -- already proven: nothing sent
    nhits := public.offer_hit_count('report_texts', 'sig:' || s.id::text, null, interval '1 day');   -- (review) counted toward the 3 a day
    perform public.report_hit('report_texts', 'sig:' || s.id::text);
    if c.id is null then
      insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status) values (s.id, 'call', null, mo, e164, 'waiting') returning * into c;
    elsif c.mobile_e164 <> e164 then
      update public.report_texts set mobile = mo, mobile_e164 = e164, asked_at = now(), checked_at = null, proven_at = null, pending_to = null,
        status = 'waiting', stopped_at = null, stop_how = null,
        call_words = null, call_words_at = null   -- (third review) the words went with the old number's text
       where id = c.id returning * into c;
    end if;
    -- one text, when it can go: texts on (and the door's texting set up: ready), the number not asked to stop, the sign-up under its 3 a
    -- day, never to a number this sign-up has already texted (a first or call text, any day: a wrong number is texted once only), one
    -- first or call text a number a day, the site's cap
    if on_ and coalesce(p->>'ready', '') <> 'false' and c.status in ('waiting', 'unchecked') and nhits < 3 and not public.text_stopped(e164)   -- 071 (third review): ready
       and not exists (select 1 from public.text_log x join public.report_texts o on o.id = x.ref_id where x.ref_kind = 'report_texts' and o.signup_id = s.id and x.to_norm = e164
                         and x.purpose in ('report_first', 'report_call') and x.status <> 'failed')
       and not exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and x.created_at > now() - interval '1 day') then
      -- (fifth review) the site's cap: its answer kept, so the day's first refusal hands the door Tim's email (tell_tim, tim_email)
      cap := public.report_text_cap();
      if cap is null then
        code := public.report_text_code();
        fname := public.report_text_gsm(s.first_name);
        fname := case when fname = '' or fname ~ '\.[A-Za-z]' or length(fname) > 20 then '' else ' ' || fname end;
        snd := public.report_text_queue(c.id, e164, 'Thanks' || fname || '. Tim McGuire, McGuire Real Estate, will call you on this number soon. Your report: ' || public.report_text_link(code) || ' Reply STOP to end.',
          'report_call', code, null);
        -- (review) the words under the mobile field, kept with the call; (third review) only when its text is queued (a failed text lets
        -- them go again: text_log_result)
        update public.report_texts set call_words = w->>'call_words', call_words_at = now() where id = c.id returning * into c;
      end if;
    end if;
    -- (fifth review) the cap's answer goes with it: the call is still kept for Tim, with no text
    return jsonb_build_object('ok', true, 'mobile', c.mobile, 'checked', false, 'send', snd) || coalesce(cap, '{}'::jsonb);
  end if;
  -- the card: ask, change the suburb or the number (the sold request)
  if not on_ then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  if public.offer_hit_count('report_texts', 'sig:' || s.id::text, null, interval '1 day') >= 3 then return jsonb_build_object('ok', false, 'reason', 'too_many_texts'); end if;
  if mo = '' and r.id is not null then mo := r.mobile; end if;
  e164 := public.report_text_e164(mo);
  if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
  if public.text_stopped(e164) then return jsonb_build_object('ok', false, 'reason', 'number_stopped'); end if;   -- (review) for good, from any sign-up
  perform public.report_cache_fresh();
  select c2.rows into rows_ from public.report_cache c2 where c2.id = 1;
  -- 077: one or more suburbs (suburbs, a list), each once and each from the report's own list; an older page still sends one (suburb)
  if jsonb_typeof(p->'suburbs') = 'array' then
    if jsonb_array_length(p->'suburbs') > 200 then raise exception 'Please choose a suburb from the list'; end if;
    select array_agg(q.v order by q.o) into ents from (select btrim(x.v) v, min(x.o) o from jsonb_array_elements_text(p->'suburbs') with ordinality x(v, o) group by 1) q;
  else
    ents := array[btrim(coalesce(p->>'suburb', ''))];
  end if;
  -- (second review) one they already have stays welcome when no home has sold there for a year (it has left the report's list)
  if coalesce(cardinality(ents), 0) = 0 or not (ents <@ (public.report_text_entries(rows_) || coalesce(r.suburbs, '{}'))) or array_position(ents, null) is not null then raise exception 'Please choose a suburb from the list'; end if;
  ent := ents[1];
  newnum := r.id is null or r.mobile_e164 <> e164;
  -- (third review) a number this sign-up has already proven (any of its text links opened): on at once, no text
  proven := (not newnum and r.checked_at is not null) or public.report_text_proven_by(s.id, e164);
  -- (third review) a first text from this request to that number whose link still works (under 30 days old, not failed)
  recent := r.id is not null and exists (select 1 from public.text_log x where x.ref_kind = 'report_texts' and x.ref_id = r.id and x.to_norm = e164
    and x.purpose = 'report_first' and x.status <> 'failed' and x.created_at > now() - interval '30 days');
  -- a first text is owed: a new request or number, one stopped or unchecked, or one whose first text never went (a failed send) or whose
  -- link has expired (third review)
  owed := newnum or r.status in ('stopped', 'unchecked') or (r.status = 'waiting' and not recent);
  -- (second review) never a second first text from this request to a number it has already texted, whatever happened between; (third
  -- review) while that text's link still works (30 days), and never to a number already proven (on at once instead)
  again := owed and not proven and recent;
  first_ := owed and not proven and not recent;
  if first_ then
    if exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and x.created_at > now() - interval '1 day') then
      return jsonb_build_object('ok', false, 'reason', 'texted_today');
    end if;
    cap := public.report_text_cap();
    if cap is not null then return jsonb_build_object('ok', false, 'reason', 'busy_texts') || cap; end if;
  end if;
  perform public.report_hit('report_texts', 'sig:' || s.id::text);
  -- (third review) a proven number is on at once: checked now (written as a checked mobile by report_text_proven, or by the daily run)
  if r.id is null then
    insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, checked_at, consent_words, consent_at, seen_to)
    values (s.id, 'sold', ent, ents, mo, e164, case when proven then 'checked' else 'waiting' end, case when proven then now() end, w->>'words', now(), now()) returning * into r;   -- (third review) proven
  elsif newnum then
    update public.report_texts set suburb = ent, suburbs = ents, mobile = mo, mobile_e164 = e164, status = case when proven then 'checked' else 'waiting' end, asked_at = now(),   -- (third review) proven
      checked_at = case when proven then now() end, proven_at = null,   -- (third review) proven
      stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(), seen_to = now(), pending_to = null where id = r.id returning * into r;
  elsif owed then
    -- the same number again: on at once when it is already checked (third review: or proven by any of their links), else waiting for this
    -- (or, already texted, the earlier) text's link
    update public.report_texts set suburb = ent, suburbs = ents, status = case when proven then 'checked' else 'waiting' end,   -- (third review) proven
      checked_at = case when proven then coalesce(checked_at, now()) end, proven_at = case when proven then proven_at end,   -- (third review)
      asked_at = case when proven then asked_at else now() end, stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(),
      seen_to = now(), pending_to = null where id = r.id returning * into r;
  else
    -- a change of suburbs only: no new first text. 077 (review): one added is a fresh yes to the words now on the card, kept with its time
    update public.report_texts set suburb = ent, suburbs = ents, consent_words = case when ents <@ suburbs then consent_words else w->>'words' end,
      consent_at = case when ents <@ suburbs then consent_at else now() end where id = r.id returning * into r;
  end if;
  if first_ then
    -- 077: the first text only confirms the sign-up (no sale and no price); its link proves the number and opens their first suburb
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, e164, public.report_text_confirm(ents, public.report_text_link(code)), 'report_first', code, null);
    update public.text_log set lands = ent where id = (snd->>'log_id')::uuid;
  end if;
  return jsonb_build_object('ok', true, 'texts', public.report_texts_state(s.id), 'send', snd, 'already_texted', again and r.status = 'waiting');
end $$;

-- a text's link (071): also the suburb to open on
create or replace function public.report_public_text_open(p_code text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); g public.text_log; r public.report_texts; s public.report_signups;
begin
  if public.offer_hit_count('report_text_open', n, null, interval '1 hour') >= 60 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  if coalesce(p_code, '') ~ '^[A-Za-z0-9_-]{12}$' then
    select * into g from public.text_log where code_hash = encode(extensions.digest(p_code, 'sha256'), 'hex') and ref_kind = 'report_texts' and status <> 'failed'
       and created_at > now() - interval '30 days';
  end if;
  if g.id is not null then select * into r from public.report_texts where id = g.ref_id; end if;
  if r.id is not null and (g.to_norm is distinct from r.mobile_e164 or r.status = 'stopped' or public.text_stopped(r.mobile_e164)) then r := null; end if;   -- (review)
  if r.id is not null then select * into s from public.report_signups where id = r.signup_id; end if;
  if s.id is null then
    if public.offer_hit_count('report_bad', n, null, interval '1 hour') < 30 then perform public.report_hit('report_bad', n); end if;
    return jsonb_build_object('ok', false, 'reason', 'closed');
  end if;
  perform public.report_hit('report_text_open', n);
  -- one order for every function here (the top of this file): the sign-up row, then the request's advisory lock, then the request's row,
  -- then the log row
  perform 1 from public.report_signups where id = s.id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  select * into r from public.report_texts where id = r.id for update;
  -- (review) read again under the lock: changed or stopped meanwhile, it is closed as above
  if g.to_norm is distinct from r.mobile_e164 or r.status = 'stopped' then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if g.to_norm = r.mobile_e164 and r.status in ('waiting', 'unchecked') then
    update public.report_texts set status = 'checked', checked_at = coalesce(checked_at, now()) where id = r.id returning * into r;
  end if;
  update public.text_log set opened_at = coalesce(opened_at, now()) where id = g.id;   -- (third review) the number proven by this text, kept for good
  if r.checked_at is not null and r.proven_at is null and g.to_norm = r.mobile_e164 then
    -- 068's rule: Tim's rows taken without waiting, tried again shortly (8 tries); still busy, the daily run writes it later
    for i in 1 .. 8 loop
      begin
        perform public.report_text_proven(r.id);
        exit;
      exception when lock_not_available then
        if i = 8 then exit; end if;
      end;
      perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
    end loop;
  end if;
  return jsonb_build_object('ok', true, 'token', public.report_token(s.id), 'suburb', g.lands);   -- 077: the suburb the text was about, for the page to open on
end $$;

-- the daily run (071): one text for every suburb chosen, with no price
create or replace function public.report_texts_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
  snd jsonb; subs text[];   -- 077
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
  for r in select * from public.report_texts where kind = 'sold' and status = 'checked' and suburb is not null and pending_to is null   -- (second review) never a call's row
      and (last_text_at is null or last_text_at < now() - interval '20 hours') order by coalesce(last_text_at, '-infinity'), checked_at, id for update skip locked loop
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
    cap := public.report_text_cap();
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_sales(r.suburbs, sales, public.report_text_link(code)), 'report_sold', code, built);   -- 077: no price
    update public.text_log set sale_ids = array(select (e->>0)::uuid from jsonb_array_elements(sales) e),   -- 077 (second review)
      lands = (public.report_text_hit(r.suburbs, jsonb_build_array(sales->0)))[1] where id = (snd->>'log_id')::uuid;   -- 077: the newest sale's suburb
    out := out || snd;
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $$;

-- Tim's lead page (071): also every suburb chosen
create or replace function public.agent_report_signups(p_lead uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', s.email, 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at)
      -- 069: Relab's finds and Tim's tick, and Lives in
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())))   -- 071: the texts follow (this line no longer closes the list)
      -- 071: the sold-near-me texts: the request (suburb, state, mobile, checked, stopped and how), the call's mobile (second review: its own
      -- row, kind 'call'), and the 5 newest texts of both, newest first; null when neither was asked for
      || jsonb_build_object('texts', (select case when t.id is not null or c.id is not null then jsonb_build_object('suburb', t.suburb, 'suburbs', to_jsonb(t.suburbs), 'status', t.status, 'mobile', t.mobile,   -- 071
           'asked_at', t.asked_at, 'checked_at', t.checked_at, 'stopped_at', t.stopped_at, 'stop_how', t.stop_how, 'consent_at', t.consent_at, 'consent_words', t.consent_words,   -- 071
           'number_stopped', public.text_stopped(t.mobile_e164),   -- 071 (review): the number asked to stop
           'texts_on', coalesce((select x.texts_on from public.offer_settings x limit 1), false),   -- 071 (third review): the off switch, so "on" says texting is off
           'held', public.report_texts_held(),   -- 071 (fourth review): texts held (replies starved, or not read cleanly lately), so "on" says texting is paused
           'call', case when c.id is not null then jsonb_build_object('mobile', c.mobile, 'status', c.status, 'asked_at', c.asked_at, 'checked_at', c.checked_at, 'stopped_at', c.stopped_at,   -- 071
             'stop_how', c.stop_how, 'number_stopped', public.text_stopped(c.mobile_e164), 'call_words', c.call_words, 'call_words_at', c.call_words_at) end,   -- 071 (second review)
           'sent', (select coalesce(jsonb_agg(jsonb_build_object('at', g.created_at, 'status', g.status, 'purpose', g.purpose, 'body', g.body, 'error', g.error) order by g.created_at desc), '[]'::jsonb)   -- 071
                      from (select * from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id in (t.id, c.id) order by g.created_at desc limit 5) g)) end   -- 071
           from (select 1) one left join public.report_texts t on t.signup_id = s.id and t.kind = 'sold' left join public.report_texts c on c.signup_id = s.id and c.kind = 'call'))   -- 071
      order by s.created_at), '[]'::jsonb)   -- 071
    from public.report_signups s where s.lead_id = p_lead);
end $$;

revoke all on function public.report_text_subs_all(text[]), public.report_text_hit(text[], jsonb), public.report_text_names(text[]),
  public.report_text_confirm(text[], text), public.report_text_sales(text[], jsonb, text) from public, anon, authenticated, service_role;
