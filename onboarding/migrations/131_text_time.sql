-- 131: readers choose the time of their Saturday Sales Summary (Tim, by voice, 1 January 2027, 12:50pm: "give the user the ability to change
-- the time of the text ... they could text back a number, or they can enter it in on their profile"; the drawing's "Yes to all three", 1:18pm).
-- NEEDS 130.
--
-- Always a Saturday: 9am, 11am, 1pm, 3pm or 5pm, NZ time. 11am for everyone who chooses nothing. By replying to one of the sale texts with the
-- number (9, 11, 1, 3 or 5), or with a tap on their own page. A STOP is always read first; any other reply goes to Tim's email as before.
-- The choice belongs to the number: the newest one counts, whichever sign-up made it. It sends one text that says so, at most three a day.
-- Someone who changes to a time already gone by that Saturday gets that week's sales the next Saturday. Nobody gets two in a week (130).
--
-- Changed (only the lines marked 131): report_texts_weekly, report_text_confirm, report_text_first, report_public_texts, report_texts_state,
-- report_texts_reply, text_log_result, agent_report_signups, report_texts_run, and the job report-texts-daily. New: two columns on
-- report_texts and seven functions. No row is changed. It stops if any of them has changed on live since.
-- Undo: 131_text_time_undo.sql.
set local lock_timeout = '5s';
do $x$ begin
  if md5(pg_get_functiondef('public.report_texts_weekly(timestamptz)'::regprocedure)) <> '88cba01be967c172fd0de19e8b100761'
     or md5(pg_get_functiondef('public.report_text_confirm(text[],text)'::regprocedure)) <> 'a608451b516fff5f2b13627020c775f5'
     or md5(pg_get_functiondef('public.report_text_first(uuid,uuid)'::regprocedure)) <> 'fcd6da404549e775b07471ef7039601d'
     or md5(pg_get_functiondef('public.report_public_texts(text,text,jsonb)'::regprocedure)) <> 'ab4e8485b4dc7d5523275eafa7d82673'
     or md5(pg_get_functiondef('public.report_texts_state(uuid)'::regprocedure)) <> '4f44ed76be2d5eae4335c4a485d5d552'
     or md5(pg_get_functiondef('public.report_texts_reply(text,text,text,text,text)'::regprocedure)) <> '72c90ea16a9188aeba533c0fb66ce25d'
     or md5(pg_get_functiondef('public.text_log_result(uuid,text,text,boolean)'::regprocedure)) <> '14bbde5d7e53dccebe3425f92a3d2402'
     or md5(pg_get_functiondef('public.agent_report_signups(uuid)'::regprocedure)) <> '9d69c31c7987c5114c830e8f25732962'
     or md5(pg_get_functiondef('public.report_texts_run()'::regprocedure)) <> 'dc5175d80407dbac2d6c1e956d5a409d' then
    raise exception 'One of the sale texts'' functions has changed since this was written. Nothing was changed';
  end if;
end $x$;

alter table public.report_texts add column if not exists text_hour smallint check (text_hour in (9, 11, 13, 15, 17)), add column if not exists text_hour_at timestamptz;
comment on column public.report_texts.text_hour is '131: the hour they chose for the Saturday text (NZ time); null: never chosen, so 11. The newest choice of any sign-up with the number counts (report_text_hour)';

-- is it one of the hours the week's texts go? Saturday, NZ time, summer and winter. And: is it this one?
create or replace function public.report_texts_weekly(p_at timestamptz) returns boolean language sql stable set search_path to 'public' as $$
  select extract(isodow from p_at at time zone 'Pacific/Auckland') = 6 and extract(hour from p_at at time zone 'Pacific/Auckland') in (9, 11, 13, 15, 17) $$;
create function public.report_texts_weekly(p_at timestamptz, p_hour int) returns boolean language sql stable set search_path to 'public' as $$
  select extract(isodow from p_at at time zone 'Pacific/Auckland') = 6 and extract(hour from p_at at time zone 'Pacific/Auckland') = p_hour $$;
-- the hour a number's Saturday text comes: its newest choice, from any of its sign-ups, else 11. Once the number is checked on one, only checked
-- ones count, so someone who only typed it never moves its time
create function public.report_text_hour(p_e164 text) returns int language sql stable security definer set search_path to 'public' as $$
  select coalesce((select x.text_hour::int from public.report_texts x where x.mobile_e164 = p_e164 and x.kind = 'sold' and x.text_hour is not null
    and (x.status = 'checked' or not exists (select 1 from public.report_texts y where y.mobile_e164 = p_e164 and y.kind = 'sold' and y.status = 'checked')) order by x.text_hour_at desc nulls last, x.id limit 1), 11) $$;
create function public.report_text_hour_say(p_hour int) returns text language sql immutable set search_path to 'public' as $$
  select case when p_hour > 12 then p_hour - 12 || 'pm' else p_hour || 'am' end $$;
-- the times to reply with: 9, 11, 1, 3 or 5, without the one they have now when p_but names it
create function public.report_text_hour_list(p_but int) returns text language sql immutable set search_path to 'public' as $$
  select array_to_string(a[1:cardinality(a) - 1], ', ') || ' or ' || a[cardinality(a)]
    from (select array_agg((case when h > 12 then h - 12 else h end)::text order by h) a from unnest(array[9, 11, 13, 15, 17]) h where h is distinct from p_but) z $$;
-- a whole reply that is one of the times: "5", "5.", "5pm", "5 PM". Anything else ("7", "5am", "1 bedroom?", "9 or 11") is null, and goes to Tim
create function public.report_text_hour_words(p_words text) returns int language sql immutable set search_path to 'public' as $$
  select case when m is null then null when m[1]::int in (9, 11) and coalesce(m[2], 'am') = 'am' then m[1]::int when m[1]::int in (1, 3, 5) and coalesce(m[2], 'pm') = 'pm' then m[1]::int + 12 end
    from (select regexp_match(lower(btrim(regexp_replace(coalesce(p_words, ''), '\s+', ' ', 'g'))), '^(9|11|1|3|5) ?(am|pm)?[.!]?$') m) z $$;
-- the first text, with the other times while it all fits in two texts' length
create function public.report_text_confirm(p_entries text[], p_link text, p_hour int) returns text language sql stable set search_path to 'public' as $$
  select case when length(a || o || c) <= 306 then a || o || c else a || c end from (select
    'You''re signed up for the Saturday Sales Summary for ' || public.report_text_names(p_entries) || ', at about ' || public.report_text_hour_say(p_hour) || '.' a,
    ' Another time? Reply ' || public.report_text_hour_list(p_hour) || '.' o,
    ' Tap to confirm: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.' c) z $$;
-- the text that answers a reply with a time (p_log: that reply's row). Queued for the door to send, or null: the number has stopped since,
-- texts are off or held, or it has had three of these today. The time is kept whatever this says. It counts in the day's limit
create function public.report_text_time_send(p_log uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare g public.text_log; r public.report_texts; cap jsonb; lid uuid; b text;
begin
  select * into g from public.text_log where id = p_log and status = 'reply' and error like 'TIME: %';
  if g.id is null or g.to_norm is null then return null; end if;
  perform pg_advisory_xact_lock(hashtext('text-stop:' || g.to_norm));   -- as text_stop_number: a STOP being kept just now is seen
  if public.text_stopped(g.to_norm) or not coalesce((select texts_on from public.offer_settings limit 1), false) or public.report_texts_held() then return null; end if;
  select * into r from public.report_texts x where x.mobile_e164 = g.to_norm and x.kind = 'sold' and x.status <> 'stopped' order by x.status = 'checked' desc, x.created_at desc, x.id limit 1;
  if r.id is null or (select count(*) from public.text_log x where x.to_norm = g.to_norm and x.purpose = 'report_time' and x.status <> 'failed' and x.created_at > now() - interval '1 day') >= 3 then return null; end if;
  cap := public.report_text_cap();
  if cap is not null then return cap; end if;
  b := case when r.status = 'checked' then 'Done. Your Saturday Sales Summary will come at about ' || public.report_text_hour_say(public.report_text_hour(g.to_norm)) || '. To change it, reply ' || public.report_text_hour_list(null) || '.'
    else 'Thanks. Your Saturday Sales Summary will come at about ' || public.report_text_hour_say(public.report_text_hour(g.to_norm)) || ', once you tap the link in our first text to confirm.' end
    || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id) values (g.to_norm, b, 'report_time', 'report_texts', r.id) returning id into lid;
  return jsonb_build_object('log_id', lid, 'to', g.to_norm, 'body', b);
end $$;
revoke all on function public.report_texts_weekly(timestamptz,int), public.report_text_hour(text), public.report_text_hour_say(int), public.report_text_hour_list(int), public.report_text_hour_words(text), public.report_text_confirm(text[],text,int), public.report_text_time_send(uuid) from public, anon, authenticated;
grant execute on function public.report_texts_weekly(timestamptz,int), public.report_text_hour(text), public.report_text_hour_say(int), public.report_text_hour_list(int), public.report_text_hour_words(text), public.report_text_confirm(text[],text,int), public.report_text_time_send(uuid) to service_role;

CREATE OR REPLACE FUNCTION public.report_text_confirm(p_entries text[], p_link text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$ select public.report_text_confirm(p_entries, p_link, 11) $function$;

CREATE OR REPLACE FUNCTION public.report_text_first(p_signup uuid, p_req uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; code text := public.report_text_code(); snd jsonb;
begin
  update public.report_signups set last_sent_at = now() where id = p_signup;
  update public.report_texts set status = 'waiting', asked_at = now() where id = p_req returning * into r;
  snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_confirm(r.suburbs, public.report_text_link(code), public.report_text_hour(r.mobile_e164)), 'report_first', code, null);
  update public.text_log set lands = r.suburb where id = (snd->>'log_id')::uuid;
  return snd || jsonb_build_object('purpose', 'report_first');
end $function$
;

CREATE OR REPLACE FUNCTION public.report_public_texts(p_token text, p_net text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s public.report_signups; r public.report_texts; c public.report_texts; e164 text; mo text; ent text; on_ boolean; code text; body text; snd jsonb; cap jsonb;
  newnum boolean; owed boolean; again boolean; first_ boolean; fname text; w jsonb := public.report_texts_ask(); nhits int; pv text;
  proven boolean; recent boolean;   -- (third review)
  ents text[];   -- 077: every suburb they chose, in their order
  mail_ boolean; sig text;   -- 110: asked with the emailed link; whose 3 a day
  o public.report_signups; ids uuid[]; rid uuid; was text[]; call_ boolean := coalesce(p->>'call', '') = 'true'; quiet boolean;   -- 110: the sign-up whose code this is; the rows of its person; the row this is about; a number its holder has stopped
  n text := public.offer_net(p_net); nw text := case when coalesce(btrim(p->>'wide'), '') <> '' then public.offer_net('wide:' || (p->>'wide')) end;   -- 110: the network, and an IPv6 caller's /48 (the door gives it)
  hid jsonb := '{}';   -- 078: hidden, when the page must not be told this number (it is for Tim's email only)
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  -- 110: another phone that has opened the emailed link since, with nothing left of its own: it is their report's
  if public.report_joined(s) and not exists (select 1 from public.report_texts x where x.signup_id = s.id) then return public.report_public_texts(public.report_mail_code(s), p_net, p); end if;
  if coalesce(p->>'stop', '') <> 'true' then perform pg_advisory_xact_lock(hashtext('report-net:' || n)); end if;   -- 110: the network's, for report_net_text: before any row, as the forms take it
  -- (fourth review) the lock order (the top of this file): the sign-up row first (a new request row takes a key-share lock on it, so
  -- an opened link holding it while it waits for the advisory lock below would otherwise deadlock with this), then the advisory lock
  select * into s from public.report_signups where id = s.id for update;   -- 110: read again, now it is held
  o := s; ids := public.report_texts_rows(p_token, s);
  mail_ := s.token_hash <> public.report_token_hash(p_token); sig := 'sig:' || s.id::text || case when mail_ then ':mail' else '' end;   -- 110: each code its own 3 a day, so neither hears of the other's
  perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text));
  -- their own stop: always honoured. 078: and once more while stopped already (a page left open), so Tim's button never undoes one he hasn't seen. 110: every
  -- request of theirs (report_texts_rows), and every one for a checked number of theirs, on any sign-up: nothing goes on behind a card that says
  -- stopped. The numbers' locks before any request row, as text_stop_number and Tim's "turn back on" do
  if coalesce(p->>'stop', '') = 'true' then
    perform pg_advisory_xact_lock(hashtext('text-stop:' || q.m)) from (select distinct x.mobile_e164 m from public.report_texts x where x.signup_id = any (ids) and x.kind = 'sold' order by 1) q;
    rid := public.report_texts_row(p_token, s);
    update public.report_texts x set status = 'stopped', stopped_at = now(), stop_how = 'page', pending_to = null where x.kind = 'sold' and (x.signup_id = rid or (x.status <> 'stopped' and (x.signup_id = any (ids)
      or exists (select 1 from public.report_texts y where y.signup_id = any (ids) and y.kind = 'sold' and y.checked_at is not null and y.mobile_e164 = x.mobile_e164))));
    return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, s), 'send', null);   -- 078
  end if;
  -- from here ids is where a number may be proven already. One given by a phone that never opened its emailed link counts for that phone only: it may
  -- be someone else's, who typed the wrong email. (instant_at empty with an emailed code: a sale texts sign-up from before 110, where it isn't known)
  ids := array(select x.id from public.report_signups x join public.report_signups b on b.id = coalesce(x.repeat_of, x.id) where x.id = any (ids) and (public.report_phone_only(p_token, o) or (x.id = o.id and not mail_) or (b.phone_says is null and (b.instant_at is not null or b.email_token_hash is null))
    or x.id not in (b.id, coalesce(b.texts_row, b.id)) or exists (select 1 from public.report_texts t where t.signup_id = x.id and t.by_mail)));
  if public.report_texts_hidden(p_token, s, call_) then hid := jsonb_build_object('hidden', true); end if;   -- 078. 110: in one place
  rid := public.report_texts_row(p_token, s, call_);
  if rid <> s.id then select * into s from public.report_signups where id = rid for update; perform pg_advisory_xact_lock(hashtext('report-texts:' || s.id::text)); end if;   -- 110: the companion row (report_texts_apart)
  select * into r from public.report_texts where signup_id = s.id and kind = 'sold' for update;
  select * into c from public.report_texts where signup_id = s.id and kind = 'call' for update;
  on_ := coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held();   -- (third review) held: as off
  -- 131: the time their Saturday text comes, picked on their page: only while their texts are on. It sends nothing
  if p ? 'hour' then
    if r.id is null or r.status <> 'checked' or public.text_stopped(r.mobile_e164) or coalesce(p->>'hour', '') !~ '^(9|11|13|15|17)$' then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
    update public.report_texts set text_hour = (p->>'hour')::smallint, text_hour_at = clock_timestamp() where id = r.id;
    return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, o), 'send', null);
  end if;
  -- 078: behind the wall, or with the emailed code, only the number their text proved: a mobile typed is not looked at. (A mistyped email is
  -- someone else's: whoever opens it must not be able to move the texts, or Tim's call, to another number. Their phone's own link can.
  -- A stop is always honoured, whichever link asks, above; only their phone's own link turns them back on.)
  mo := case when public.report_signup_wall(s) or hid ? 'hidden' then '' else btrim(coalesce(p->>'mobile', '')) end;
  if mail_ and mo <> '' then perform public.report_texts_apart(o.id); end if;   -- 110
  -- "Ask Tim to call me": the call's own row only (never the sold request)
  if call_ then
    if mo = '' then
      -- a number of theirs already proven by a text link; else the one they gave last, not checked (or the old form's: nothing said)
      select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1;
      if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null) || hid; end if;
      return jsonb_build_object('ok', true, 'mobile', coalesce(c.mobile, r.mobile, s.mobile), 'checked', case when c.id is not null or r.id is not null then false end, 'send', null) || hid;
    end if;
    e164 := public.report_text_e164(mo);
    if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
    select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.mobile_e164 = e164 and x.checked_at is not null order by x.checked_at desc limit 1;
    if pv is null and exists (select 1 from unnest(ids) x where public.report_text_proven_by(x, e164)) then pv := mo; end if;   -- (third review) proven by an earlier link of theirs. 110: on any of their phones
    if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null); end if;   -- already proven: nothing sent
    if s.repeat_of is not null then perform public.report_known_note(s, 'gave the mobile ' || mo || ' for a call, not checked.'); end if;   -- 110: for Tim; it is on this row either way, which he sees on the lead
    quiet := public.report_text_quiet(e164);   -- 110: someone else's, stopped
    nhits := public.offer_hit_count('report_texts', sig, null, interval '1 day');   -- (review) counted toward the 3 a day
    perform public.report_hit('report_texts', sig);
    if c.id is null then
      insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status, by_mail) values (s.id, 'call', null, mo, e164, 'waiting', mail_ and o.phone_says is not null) returning * into c;   -- 110: by_mail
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
       and not exists (select 1 from public.text_log x join public.report_texts rt on rt.id = x.ref_id where x.ref_kind = 'report_texts' and rt.signup_id = s.id and x.to_norm = e164
                         and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and (x.status <> 'note' or quiet))   -- 110: a note
       and not exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and (x.status <> 'note' or quiet) and x.created_at > now() - interval '1 day') then   -- 110: a note
      -- (fifth review) the site's cap: its answer kept, so the day's first refusal hands the door Tim's email (tell_tim, tim_email)
      cap := public.report_text_cap();
      if cap is null and not public.report_net_text(o, n, nw) then null;   -- 110: the network's limits (the forms' own): the call is still kept for Tim, with no text
      elsif cap is null and quiet then perform public.report_text_unsent(c.id, e164, 'report_call');   -- 110
      elsif cap is null then
        code := public.report_text_code();
        fname := public.report_text_gsm(coalesce(public.report_greet(p_token, o), ''));   -- 110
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
  if hid ? 'hidden' and r.status = 'stopped' then return jsonb_build_object('ok', false, 'reason', 'phone_only'); end if;   -- 078: the emailed code can stop the texts, never turn them back on
  if public.offer_hit_count('report_texts', sig, null, interval '1 day') >= 3 then return jsonb_build_object('ok', false, 'reason', 'too_many_texts'); end if;
  if mo = '' and r.id is not null then mo := r.mobile; end if;
  e164 := public.report_text_e164(mo);
  if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
  if public.text_stopped(e164) then return jsonb_build_object('ok', false, 'reason', 'number_stopped'); end if;   -- (review) for good, from any sign-up
  was := r.suburbs;   -- 110
  ents := public.report_text_pick(p, r.suburbs);   -- 078: 077's checks, shared with the sale texts' sign-up
  ent := ents[1];
  newnum := r.id is null or r.mobile_e164 <> e164;
  -- (third review) a number this sign-up has already proven (any of its text links opened): on at once, no text
  proven := (not newnum and r.checked_at is not null) or exists (select 1 from unnest(ids) x where public.report_text_proven_by(x, e164));   -- 110: or on any other phone of theirs
  quiet := not proven and public.report_text_quiet(e164);   -- 110: someone else's, stopped
  -- (third review) a first text from this request to that number whose link still works (under 30 days old, not failed)
  recent := r.id is not null and exists (select 1 from public.text_log x where x.ref_kind = 'report_texts' and x.ref_id = r.id and x.to_norm = e164
    and x.purpose = 'report_first' and x.status <> 'failed' and (x.status <> 'note' or quiet) and x.created_at > now() - interval '30 days');   -- 110: a note
  -- a first text is owed: a new request or number, one stopped or unchecked, or one whose first text never went (a failed send) or whose
  -- link has expired (third review)
  owed := newnum or r.status in ('stopped', 'unchecked') or (r.status = 'waiting' and not recent);
  -- (second review) never a second first text from this request to a number it has already texted, whatever happened between; (third
  -- review) while that text's link still works (30 days), and never to a number already proven (on at once instead)
  again := owed and not proven and recent;
  first_ := owed and not proven and not recent;
  if first_ then
    if exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call') and x.status <> 'failed' and (x.status <> 'note' or quiet) and x.created_at > now() - interval '1 day') then   -- 110: a note
      return jsonb_build_object('ok', false, 'reason', 'texted_today');
    end if;
    cap := public.report_text_cap();
    if cap is not null then return jsonb_build_object('ok', false, 'reason', 'busy_texts') || cap; end if;
    if not public.report_net_text(o, n, nw) then return jsonb_build_object('ok', false, 'reason', 'busy_texts'); end if;   -- 110: the network's limits, the forms' own: "try again tomorrow"
  end if;
  if s.repeat_of is not null and newnum then perform public.report_known_note(s, 'gave the mobile ' || mo || ' for sale texts, not checked yet.'); end if;   -- 110: as above; again, checked, in report_text_proven
  perform public.report_hit('report_texts', sig);
  -- (third review) a proven number is on at once: checked now (written as a checked mobile by report_text_proven, or by the daily run)
  if r.id is null then
    insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, checked_at, consent_words, consent_at, seen_to, by_mail)
    values (s.id, 'sold', ent, ents, mo, e164, case when proven then 'checked' else 'waiting' end, case when proven then now() end, w->>'words', now(), now(), mail_ and o.phone_says is not null) returning * into r;   -- (third review) proven
  elsif newnum then
    -- 110: the old number's stop is kept (report_text_page_stopped), with what they had said yes to
    if r.status = 'stopped' and r.checked_at is not null then insert into public.text_log (to_norm, body, purpose, status, created_at) values (r.mobile_e164,
      left('Stopped on their report, which has given another mobile since.' || coalesce(' Said yes ' || to_char(r.consent_at at time zone 'Pacific/Auckland', 'FMDD Mon YYYY, HH24:MI') || ': ' || r.consent_words, ''), 1600), 'page_stop', 'note', r.stopped_at); end if;
    update public.report_texts set text_hour = null, text_hour_at = null,   -- 131: a time goes with the number it was chosen for
      suburb = ent, suburbs = ents, mobile = mo, mobile_e164 = e164, status = case when proven then 'checked' else 'waiting' end, asked_at = now(),   -- (third review) proven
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
  -- 110: what the phone that only typed the email knows of its suburbs: as it last had them, until it changes them itself or opens the link
  if not newnum and mail_ and o.phone_says is not null and not r.by_mail and not o.phone_says ? 'tx_suburbs' then update public.report_signups set phone_says = phone_says || jsonb_build_object('tx_suburbs', to_jsonb(was)) where id = o.id;
  elsif not mail_ and o.phone_says ? 'tx_suburbs' then update public.report_signups set phone_says = phone_says - 'tx_suburbs' where id = o.id; end if;
  if first_ and quiet then perform public.report_text_unsent(r.id, e164, 'report_first');   -- 110
  elsif first_ then
    -- 077: the first text only confirms the sign-up (no sale and no price); its link proves the number and opens their first suburb
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, e164, public.report_text_confirm(ents, public.report_text_link(code), public.report_text_hour(e164)), 'report_first', code, null);
    update public.text_log set lands = ent where id = (snd->>'log_id')::uuid;
  end if;
  select * into o from public.report_signups where id = o.id;   -- 110: as it is now
  return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, o), 'send', snd, 'already_texted', again and r.status = 'waiting');   -- 078
end $function$
;

CREATE OR REPLACE FUNCTION public.report_texts_state(p_signup uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('on', coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held(), 'ask', public.report_texts_ask(),
    'state', case when r.id is null then 'none' when r.status = 'stopped' then 'stopped' when r.status = 'unchecked' then 'none'
      when r.status = 'checked' then 'on' else 'waiting' end,
    'unchecked', coalesce(r.status = 'unchecked', false), 'suburb', r.suburb, 'suburbs', to_jsonb(r.suburbs), 'mobile', coalesce(r.mobile, c.mobile, s.mobile), 'checked', coalesce(r.checked_at is not null and r.status <> 'stopped', false),
    'texted', coalesce((select true from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = r.id and g.to_norm = r.mobile_e164 and g.purpose = 'report_first'
      and g.status <> 'failed' limit 1), false),
    'hour', case when r.status = 'checked' then public.report_text_hour(r.mobile_e164) else 11 end, 'hours', jsonb_build_array(9, 11, 13, 15, 17),   -- 131: when it comes, and the times to pick from
    'number_stopped', coalesce(public.text_stopped(r.mobile_e164), false),   -- (review) their number asked us to stop (a STOP reply, or Tim)
    'call_mobile', coalesce((select x.mobile from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1), c.mobile, r.mobile, s.mobile),
    'call_checked', exists (select 1 from public.report_texts x where x.signup_id = s.id and x.checked_at is not null))
    from public.report_signups s left join public.report_texts r on r.signup_id = s.id and r.kind = 'sold' left join public.report_texts c on c.signup_id = s.id and c.kind = 'call'
   where s.id = p_signup
$function$
;

CREATE OR REPLACE FUNCTION public.report_texts_reply(p_reply text, p_from text, p_words text, p_message text DEFAULT NULL::text, p_ref text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare g public.text_log; o public.text_log; fr text; w text := left(coalesce(p_words, ''), 1600); lid uuid; stop_ boolean; bare boolean; n int := 0; nums text[];
  hr int;   -- 131
  via_ boolean := false;   -- (sixth review) matched only by its number (the fallback below)
  ids_ boolean := btrim(coalesce(p_message, '')) <> '' or btrim(coalesce(p_ref, '')) <> '';   -- (sixth review) it carried an id or reference
  ref_ uuid;   -- (practice run on live) our reference as a uuid, cast only once it is one: inside a query PostgreSQL 17 may cast it first and fail
begin
  if coalesce(p_reply, '') !~ '^[A-Za-z0-9._:-]{1,100}$' then raise exception 'Not a reply id'; end if;
  if coalesce(p_ref, '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then ref_ := p_ref::uuid; end if;
  select * into o from public.text_log x where x.status not in ('reply', 'note')
     and ((coalesce(p_message, '') ~ '^[A-Za-z0-9._:-]{1,100}$' and x.provider_id = p_message)
       or (ref_ is not null and x.id = ref_))
   order by x.created_at desc limit 1;
  select * into g from public.text_log where provider_id = p_reply and status = 'reply';
  -- (fourth review) a stop that matched none of our texts (some replies carry neither MessageMedia's id of our message nor our reference;
  -- (fifth review) or carry an id or reference we don't hold): ours when its sender is a number we texted in the last 30 days (a text
  -- that went, or may have: sent or unknown). Any other reply that matched none of ours is left alone, as before. (sixth review) One that
  -- carried an id or reference we don't hold answers someone else's text (Tim's own, LockedOn): taken only when it is the bare word
  -- ("Can you stop by Saturday?" is left alone). A reply matched this way hands Tim's email over too (tell_tim, by_number): the stop
  -- may have been meant for his own texts as well, and the door's confirm takes it off his account's list.
  if o.id is null and g.id is null and public.report_text_e164(p_from) is not null then
    if (ids_ and public.report_text_stop_words(w) is not distinct from 'bare') or (not ids_ and public.report_text_stop_words(w) is not null) then
      select * into o from public.text_log x where x.to_norm = public.report_text_e164(p_from) and x.status in ('sent', 'unknown') and x.created_at > now() - interval '30 days'
       order by x.created_at desc limit 1;
      via_ := o.id is not null;
    end if;
  end if;
  if o.id is null and g.id is null then return jsonb_build_object('ok', true, 'ours', false); end if;   -- not ours: untouched
  fr := coalesce(public.report_text_e164(p_from), case when coalesce(p_from, '') ~ '^\+?[0-9]{3,20}$' then p_from end, o.to_norm);
  insert into public.text_log (to_norm, body, purpose, provider_id, status, reply_to) values (fr, w, 'reply', p_reply, 'reply', o.id)
  on conflict (provider_id) where status = 'reply' do nothing returning id into lid;
  if lid is null then
    -- read before: done when it was a bare stop or Tim was told; else (his email failed) he is told now
    select * into g from public.text_log where provider_id = p_reply and status = 'reply';
    if g.error is not null and g.error not like '%; Tim to be told' then return jsonb_build_object('ok', true, 'again', true); end if;
    lid := g.id; w := g.body; fr := g.to_norm;
    if o.id is null and g.reply_to is not null then select * into o from public.text_log where id = g.reply_to; end if;
    via_ := coalesce(g.error like '%; matched by number only;%', false);   -- (sixth review) kept in its row for a retold email
  end if;
  bare := public.report_text_stop_words(w) is not distinct from 'bare';   -- (fourth review) the stop rule in one place
  stop_ := public.report_text_stop_words(w) is not null;
  -- the numbers it stops: the sender's and the one we texted (the same in practice)
  select coalesce(array_agg(distinct x), '{}') into nums from unnest(array[public.report_text_e164(fr), o.to_norm]) x where x ~ '^\+642[0-9]{7,9}$';
  if stop_ and cardinality(nums) > 0 then
    for i in 1 .. cardinality(nums) loop
      n := n + public.text_stop_number(nums[i], 'reply', 'Replied: ' || left(w, 200));
    end loop;
    if bare and not via_ then
      update public.text_log set error = 'STOP: ' || n || ' stopped' where id = lid;
      return jsonb_build_object('ok', true, 'stop', true, 'stopped', n);
    end if;
    -- (second review) more than the bare word: stopped, and Tim is emailed the words too (marked told by the door once he is).
    -- (sixth review) So is any stop matched only by its number, bare or not (it may have been meant for his own texts too).
    update public.text_log set error = 'STOP: ' || n || ' stopped' || case when via_ then '; matched by number only' else '' end || '; Tim to be told'
     where id = lid and error is null;
  end if;
  -- 131: not a stop, and the whole reply is one of the times we offer: their Saturday text comes then. Only in answer to one of the sale
  -- texts (by our own id or reference, never by the number alone), from the number it went to, while that number hasn't stopped. The door
  -- sends the text that says so once the whole list is read (report_text_time_send), so a STOP further down it comes first
  hr := public.report_text_hour_words(w);
  if not stop_ and hr is not null and not via_ and o.purpose in ('report_first', 'report_again', 'report_sold', 'report_time') and fr = o.to_norm and not public.text_stopped(fr) then
    perform 1 from public.report_texts x where x.mobile_e164 = fr and x.kind = 'sold' and x.status <> 'stopped' order by x.id for update;
    if found then
      update public.report_texts set text_hour = hr, text_hour_at = clock_timestamp() where mobile_e164 = fr and kind = 'sold' and status <> 'stopped';
      update public.text_log set error = 'TIME: ' || hr where id = lid;
      return jsonb_build_object('ok', true, 'time', true, 'log_id', lid);
    end if;
  end if;
  return jsonb_build_object('ok', true, 'stop', stop_, 'matched', stop_ and cardinality(nums) > 0, 'by_number', via_, 'stopped', n, 'tell_tim', true, 'log_id', lid,
    'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id), 'from', coalesce(fr, ''), 'words', w,
    'who', (select coalesce(jsonb_agg(jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'lead_id', s.lead_id) order by s.created_at), '[]'::jsonb)
              from public.report_signups s where exists (select 1 from public.report_texts r where r.signup_id = s.id
                and (r.mobile_e164 = fr or (o.ref_kind = 'report_texts' and r.id = o.ref_id)))));
end $function$
;

CREATE OR REPLACE FUNCTION public.text_log_result(p_id uuid, p_provider text, p_error text, p_unknown boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare g public.text_log;
begin
  -- (fourth review) the lock order (the top of this file): a report text's request row before its log row (an opened link holds the
  -- request row and then marks the text opened)
  select * into g from public.text_log where id = p_id;
  if g.ref_kind = 'report_texts' and g.ref_id is not null then perform 1 from public.report_texts where id = g.ref_id for update; end if;
  g := null;
  update public.text_log set status = case when coalesce(p_unknown, false) then 'unknown' when p_error is null then 'sent' else 'failed' end, provider_id = left(p_provider, 100), error = left(p_error, 300),
    sent_at = case when p_error is null and not coalesce(p_unknown, false) then now() end
   where id = p_id and status = 'queued' returning * into g;
  -- 078: the text that only carries someone's own link again (report_again: an anonymous form asked) never touches their request, so nobody
  -- else can put their next sale text off or move its marks
  if g.id is not null and g.ref_kind = 'report_texts' and g.purpose not in ('report_again', 'report_time') then   -- 131: nor does the text that confirms a new time
    if g.status in ('sent', 'unknown') then
      update public.report_texts set last_text_at = now(), seen_to = greatest(seen_to, coalesce(pending_to, seen_to)), pending_to = null where id = g.ref_id;
    else
      update public.report_texts set pending_to = null where id = g.ref_id;
      -- (third review) a call text that did not go: the words under its field are let go with it
      if g.purpose = 'report_call' then
        update public.report_texts set call_words = null, call_words_at = null where id = g.ref_id and kind = 'call' and mobile_e164 = g.to_norm;
      end if;
    end if;
  end if;
end $function$
;

CREATE OR REPLACE FUNCTION public.agent_report_signups(p_lead uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', case when s.repeat_of is null then public.report_signup_email(s) end, 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'own_home', s.own_home, 'own_away', s.own_away,   -- 079
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at,
      'email_asked_at', case when s.email_proven_at is null then s.email_asked_at end)   -- 078: asked for the full report by email, not opened yet (the email itself is not shown until it is)
      || jsonb_build_object('email_typed', case when s.repeat_of is null then public.report_email_typed(s) else s.email_ask end,   -- 110: typed, not confirmed: to read, never to send to
           'email_elsewhere', case when s.repeat_of is null and s.email is null and s.email_proven_at is null and s.instant_at is not null and public.report_email_typed(s) is null then s.email_ask end,   -- 110: confirmed on another sign-up of this lead (two goals joined)
           'another', s.repeat_of is not null, 'companion', exists (select 1 from public.report_signups k where k.texts_row = s.id), 'same', public.report_joined(s), 'other_name', public.report_other(s), 'confirmed', s.email_proven_at is not null)   -- 110: another phone with this email; confirmed: it has opened the link; same: under the same name too; companion: no other phone, but another number from the phone that signed up
      -- 069: Relab's finds and Tim's tick, and Lives in
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())))   -- 071: the texts follow (this line no longer closes the list)
      -- 071: the sold-near-me texts: the request (suburb, state, mobile, checked, stopped and how), the call's mobile (second review: its own
      -- row, kind 'call'), and the 5 newest texts of both, newest first; null when neither was asked for
      || jsonb_build_object('texts', (select case when t.id is not null or c.id is not null then jsonb_build_object('suburb', t.suburb, 'suburbs', to_jsonb(t.suburbs), 'status', t.status, 'mobile', t.mobile,   -- 071
           'asked_at', t.asked_at, 'checked_at', t.checked_at, 'stopped_at', t.stopped_at, 'stop_how', t.stop_how, 'consent_at', t.consent_at, 'consent_words', t.consent_words,   -- 071
           'hour', case when t.status <> 'stopped' then public.report_text_hour(t.mobile_e164) end,   -- 131: when their Saturday text comes
           'number_stopped', public.text_stopped(t.mobile_e164),   -- 071 (review): the number asked to stop
           'stop_mark', case when t.status = 'stopped' then public.report_text_stop_mark(t.mobile_e164, t.stopped_at) end,   -- 078: the stop shown, for "Turn texts back on"
           'last_stop_at', case when t.status = 'stopped' then public.report_text_last_stop(t.mobile_e164, t.stopped_at) end,   -- 078: and when they last asked
           'texts_on', coalesce((select x.texts_on from public.offer_settings x limit 1), false),   -- 071 (third review): the off switch, so "on" says texting is off
           'held', public.report_texts_held(),   -- 071 (fourth review): texts held (replies starved, or not read cleanly lately), so "on" says texting is paused
           'call', case when c.id is not null then jsonb_build_object('mobile', c.mobile, 'status', c.status, 'asked_at', c.asked_at, 'checked_at', c.checked_at, 'stopped_at', c.stopped_at,   -- 071
             'stop_how', c.stop_how, 'number_stopped', public.text_stopped(c.mobile_e164), 'call_words', c.call_words, 'call_words_at', c.call_words_at) end,   -- 071 (second review)
           'sent', (select coalesce(jsonb_agg(jsonb_build_object('at', g.created_at, 'status', g.status, 'purpose', g.purpose, 'body', g.body, 'error', g.error) order by g.created_at desc), '[]'::jsonb)   -- 071
                      from (select * from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id in (t.id, c.id) order by g.created_at desc limit 5) g)) end   -- 071
           from (select 1) one left join public.report_texts t on t.signup_id = s.id and t.kind = 'sold' left join public.report_texts c on c.signup_id = s.id and c.kind = 'call'))   -- 071
      order by s.repeat_of is not null, s.created_at), '[]'::jsonb)   -- 071. 110: other phones last
    from public.report_signups s where s.lead_id = p_lead
      or (s.repeat_of in (select k.id from public.report_signups k where k.lead_id = p_lead) and (public.report_other(s) or s.more_at is not null or exists (select 1 from public.report_texts x where x.signup_id = s.id))));   -- 110: another phone: at once under another name, else once it has given anything
end $function$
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
      and (public.report_texts_weekly(now(), 11) or not public.report_texts_weekly(now()))   -- 131: on a Saturday at 11 only, as on any other day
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
  -- 131: each number at the time it chose, 11am when it chose none
  for r in select * from public.report_texts where public.report_texts_weekly(now()) and kind = 'sold' and status = 'checked' and public.report_texts_weekly(now(), public.report_text_hour(mobile_e164)) and suburb is not null and pending_to is null   -- (second review) never a call's row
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

select cron.schedule('report-texts-daily', '0,30 0-5,20-23 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts) and ((extract(hour from now() at time zone 'Pacific/Auckland') = 11
    and extract(minute from now()) < 30) or public.report_texts_weekly(now()))$cron$);
