-- 078: the sale texts' own sign-up (Tim, 8:32pm NZDT 23 December 2026: "1-6 as recommended. Build it"). NOT applied. Written and tested on
-- the local stand-in only (tests/text-signup-rollback.js, text-signup-race.js, text-signup-practice.sql). The brief: TEXT-SIGNUP-PLAN.md.
--   Name and mobile, no email. One text (077's report_text_confirm). Its link checks the number, turns the texts on and opens the report;
--   the person and lead are made then, never before. 200 texts a day, not 50.
--
-- New columns:
--   report_signups.way_in      report (the emailed report, as before), texts_page (/sale-texts/), texts_panel (the panel on the public report).
--                              via (print, online) stays what it was.
--   report_signups.email       may now be empty, only with a mobile and one of the two new ways in. One sign-up a mobile among those.
-- New functions:
--   report_public_text_signup  the sign-up (service role only; the door's action text_signup)
--   report_texts_tell          tells Tim once a day at 160 texts and once at 200 (service role only; the door asks after it has sent)
--   report_signup_guard, report_names_check, report_tag_clean, report_text_pick   068's, 071's and 077's own checks, moved out of
--                              report_public_signup and report_public_texts word for word, so the new sign-up asks the same ones
--   report_texts_limit         200, in one place. report_text_cap(interval) and report_text_cap() ask it.
--   report_text_already        the words to a number whose texts are already on
--   report_signup_reach        whose record is it after a "Same person" (the proven email, or the proven mobile)
-- Changed, everything else word for word (create or replace keeps owner, grants, security definer and search_path): report_public_signup,
--   report_public_texts, report_signup_join, report_public_more, report_public_open, report_public_report, report_text_cap,
--   report_text_proven, report_texts_run, text_log_result, agent_report_relab_tick, agent_report_signups, agent_report_waiting.
--
-- AN ANONYMOUS FORM NEVER CHANGES ANYTHING ALREADY ON RECORD, and its answer never says whether a number is known:
--   number                                                          what happens                                        the page
--   new                                                             sign-up, request and first text                     Check your phone
--   waiting, its first text's link still works (30 days)            nothing                                             the same
--   waiting, its first text failed or is still owed, never opened   a first text on the same sign-up, its words kept    the same
--   already on                                                      one text a day at most, carrying their own link     the same
--   stopped (a STOP reply, Tim, or on their report)                 nothing                                             the same
--   any of these, the day's 200 texts used                          nothing new is texted until the morning             "in the morning", the same for all
--
-- LOCK ORDER (071's, with one more in front): the number's advisory lock (report-text-signup:<number>), then the sign-up row, the advisory
-- lock report-texts:<sign-up>, the request rows, the log rows, and the day's limit (report-text-cap) last. The sign-up form never waits for
-- a row: one held just now is being opened or sent, and is left to that.
-- Undo: put back the thirteen functions above from the last migration that wrote each (077: report_public_texts, report_texts_run,
-- agent_report_signups; 071: report_public_signup, report_public_report, report_text_cap, report_text_proven, text_log_result; 069:
-- agent_report_relab_tick; 068: the rest), then drop the ones new here. Leave the columns, the checks and every row: a sign-up with no
-- email still opens under the older functions (tried on the stand-in). Email can only be made not null again once none has none.

alter table public.report_signups add column if not exists way_in text not null default 'report';
alter table public.report_signups drop constraint if exists report_signups_way_in_check;
alter table public.report_signups add constraint report_signups_way_in_check check (way_in in ('report', 'texts_page', 'texts_panel'));
alter table public.report_signups alter column email drop not null;
alter table public.report_signups drop constraint if exists report_signups_reach_check;
alter table public.report_signups add constraint report_signups_reach_check check (email is not null or (way_in <> 'report' and mobile is not null and mobile_norm is not null));
create unique index if not exists report_signups_mobile_no_email on public.report_signups (mobile_norm) where email is null;
-- the marks: one more kind, "Tim told at 160"
alter table public.offer_hits drop constraint if exists offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind in ('info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change', 'report_info',
  'report_signup', 'report_send', 'report_spam', 'report_bad', 'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide', 'report_texts', 'report_text_open',
  'report_text_cap', 'report_text_warn'));

-- 068's guards, moved here word for word from report_public_signup so both sign-ups ask the same ones: old marks and unopened sign-ups
-- cleared, the network's limits, the site's 100 sign-ups a day (both ways in together), the hidden field and the form's stamp. Null: go on.
create or replace function public.report_signup_guard(n text, nw text, p_stamp text, p_spam boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare age interval;
begin
  delete from public.offer_hits where at < now() - interval '2 days' and kind like 'report%';
  -- a sign-up never opened goes 30 days after its last email (its link stops working; nothing was made from it)
  delete from public.report_signups where opened_at is null and coalesce(last_sent_at, created_at) < now() - interval '30 days';
  if public.offer_hit_count('report_signup', n, null, interval '10 minutes') + public.offer_hit_count('report_spam', n, null, interval '10 minutes') >= 5
     or public.offer_hit_count('report_signup', n, null, interval '1 day') + public.offer_hit_count('report_spam', n, null, interval '1 day') >= 10
     or (nw is not null and public.offer_hit_count('report_wide', nw, null, interval '1 day') >= 20) then   -- and 20 a day from one IPv6 /48, whichever /64 in it
    return jsonb_build_object('ok', false, 'reason', 'busy_network');
  end if;
  if public.offer_hit_count('report_signup', null, null, interval '1 day') >= 100 then
    -- the site's cap: Tim hears once a day (the first refusal hands the door his email; the mark is kept, so the next ones don't)
    perform pg_advisory_xact_lock(hashtext('report-cap'));
    if public.offer_hit_count('report_cap', null, null, interval '1 day') = 0 then
      perform public.report_hit('report_cap', 'site');
      return jsonb_build_object('ok', false, 'reason', 'busy_site', 'tell_tim', true, 'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id));
    end if;
    return jsonb_build_object('ok', false, 'reason', 'busy_site');
  end if;
  -- the robot guard: the hidden field, or a form posted with no stamp, a forged one, under 3 seconds after it was given out, or a day
  -- later. The page is told it went (so a robot learns nothing); nothing is kept and nothing is sent.
  age := public.report_stamp_age(p_stamp);
  if coalesce(p_spam, false) or age is null or age < interval '3 seconds' or age > interval '1 day' then
    perform public.report_hit('report_spam', n);
    if nw is not null then perform public.report_hit('report_wide', nw); end if;
    return jsonb_build_object('ok', true, 'send', false, 'reason', 'spam');
  end if;
  return null;
end $$;

-- 068's and 071's name checks, moved here word for word
create or replace function public.report_names_check(fn text, ln text) returns void language plpgsql immutable set search_path = public as $$
begin
  if fn = '' or ln = '' then raise exception 'Please add your first and last name'; end if;
  if length(fn) > 60 or length(ln) > 60 or fn !~ '^[[:alpha:]][[:alpha:] .''-]*$' or ln !~ '^[[:alpha:]][[:alpha:] .''-]*$' then raise exception 'Please check your name: letters only'; end if;
  -- 071: each name at least 2 letters (letters counted, not characters: "Jo", "Ng" and "O'Neill" pass; "J" and "J." do not)
  if length(regexp_replace(fn, '[^[:alpha:]]', '', 'g')) < 2 or length(regexp_replace(ln, '[^[:alpha:]]', '', 'g')) < 2 then raise exception 'Please write your first and last name in full'; end if;   -- 071
end $$;
-- 068's rule for the ?from= tag: letters, numbers and hyphens, at most 30, else none
create or replace function public.report_tag_clean(t text) returns text language sql immutable set search_path = public as $$
  select case when lower(coalesce(t, '')) ~ '^[a-z0-9-]{0,30}$' then lower(coalesce(t, '')) else '' end
$$;

-- 068's sign-up by email: the same as before, asking the shared guards above
CREATE OR REPLACE FUNCTION public.report_public_signup(p jsonb, p_net text, p_spam boolean DEFAULT false, p_wide text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); fn text; ln text; em text; mo text; mn text; ml text; vi text; tg text; wants boolean; g jsonb;   -- 078: age moved to the guard
  nw text := case when coalesce(btrim(p_wide), '') <> '' then public.offer_net('wide:' || p_wide) end;   -- an IPv6 caller's /48 (the door gives it), else none
  s public.report_signups; nid uuid; mailn text;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Please fill in the form'; end if;
  g := public.report_signup_guard(n, nw, p->>'stamp', p_spam);   -- 078: 068's guards, shared with the sale texts' sign-up
  if g is not null then return g; end if;   -- 078
  fn := public.report_name_clean(p->>'first_name'); ln := public.report_name_clean(p->>'last_name');   -- O’Neill typed on a phone is O'Neill
  em := lower(btrim(coalesce(p->>'email', ''))); mo := btrim(coalesce(p->>'mobile', ''));
  perform public.report_names_check(fn, ln);   -- 078: the same checks, shared
  -- one strict shape, as the table's check, the door and the page ("a@b.co," or "a@b.co;x.y" would be more than one address to the sender)
  if length(em) > 254 or em !~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$' then raise exception 'Please check your email address'; end if;
  mn := case when mo = '' then null else public.crm_norm_value('mobile', mo) end;   -- 071: the form no longer asks for a mobile (an old page may still send one)
  -- a NZ mobile (02...), or one from overseas: + and the country code (+61 ..., +44 ...): its shape only
  if mo <> '' and (length(mo) > 20 or mn !~ '^(02[0-9]{7,9}|\+[1-9][0-9]{7,14})$') then raise exception 'Please check your mobile number (for example 021 123 4567, or + and the country code from overseas)'; end if;   -- 071: only when one is sent
  mo := nullif(mo, '');   -- 071
  ml := nullif(coalesce(p->>'mainly', ''), '');
  if ml is not null and ml not in ('buying', 'selling', 'curious') then ml := null; end if;
  vi := case when p->>'via' = 'print' then 'print' else 'online' end;
  tg := public.report_tag_clean(p->>'tag');   -- 078: shared
  wants := coalesce(p->>'wants', '') = 'true';   -- the form's tick: wanted, never consent (that is given on the report)
  -- one email at a time
  perform pg_advisory_xact_lock(hashtext('report-signup:' || em));
  mailn := public.offer_net('mail:' || em);
  if public.offer_hit_count('report_send', mailn, null, interval '1 day') >= 3 then return jsonb_build_object('ok', true, 'send', false, 'reason', 'already_sent'); end if;
  select * into s from public.report_signups where email = em for update;
  if s.id is null then
    nid := gen_random_uuid();
    insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, mainly, wants_update, via, tag, net_hash)
    values (nid, public.report_token_hash(public.report_token(nid)), fn, ln, em, mo, mn, ml, wants, vi, tg, n)
    returning * into s;
  end if;
  perform public.report_hit('report_signup', n);
  if nw is not null then perform public.report_hit('report_wide', nw); end if;
  perform public.report_hit('report_send', mailn);
  return jsonb_build_object('ok', true, 'send', true, 'id', s.id, 'token', public.report_token(s.id), 'first_name', s.first_name, 'email', s.email,
    'contact', public.report_look()->'contact');
end $function$;

-- 077's suburb checks, moved here word for word from report_public_texts: the suburbs chosen, each once, in their order, each from the
-- report's own list or one they already have (p_have)
create or replace function public.report_text_pick(p jsonb, p_have text[]) returns text[] language plpgsql security definer set search_path = public as $$
declare rows_ jsonb; ents text[];
begin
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
  if coalesce(cardinality(ents), 0) = 0 or not (ents <@ (public.report_text_entries(rows_) || coalesce(p_have, '{}'))) or array_position(ents, null) is not null then raise exception 'Please choose a suburb from the list'; end if;
  return ents;
end $$;

-- the day's limit on texts across the site (071 said 50; Tim, 23 December 2026: 200), and when Tim hears first (four fifths of it: 160)
create or replace function public.report_texts_limit() returns int language sql immutable set search_path = public as $$ select 200 $$;
create or replace function public.report_texts_used(p_window interval) returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.text_log where created_at > now() - p_window and status in ('queued', 'sent', 'unknown')
$$;
-- is there room for one more text in this window: null when there is. Else the day's first refusal hands over Tim's email, as 071's.
-- The window is 24 hours, but the morning's run asks with 23 and a half: it goes at the same minute every day, so with 24 hours yesterday's
-- run would count against today's or not by a few seconds' chance.
create or replace function public.report_text_cap(p_window interval) returns jsonb language plpgsql security definer set search_path = public as $$
declare t jsonb;
begin
  if public.report_texts_used(p_window) < public.report_texts_limit() then return null; end if;
  t := public.report_texts_mark('cap');
  return jsonb_build_object('tell_tim', t is not null) || coalesce(t, '{}'::jsonb);
end $$;
create or replace function public.report_text_cap() returns jsonb language sql security definer set search_path = public as $$ select public.report_text_cap(interval '1 day') $$;
-- Tim's one email a day for each: the limit reached (cap), or nearly (warn; not after the other). Null: he has been told today.
create or replace function public.report_texts_mark(p_kind text) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform pg_advisory_xact_lock(hashtext('report-text-cap'));
  if public.offer_hit_count('report_text_cap', null, null, interval '1 day') > 0
     or (p_kind = 'warn' and public.offer_hit_count('report_text_warn', null, null, interval '1 day') > 0) then return null; end if;
  perform public.report_hit(case when p_kind = 'warn' then 'report_text_warn' else 'report_text_cap' end, 'site');
  return jsonb_build_object('tell_tim', true, 'tell', p_kind, 'limit', public.report_texts_limit(), 'used', public.report_texts_used(interval '1 day'),
    'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id));
end $$;
-- asked by the door each time it has sent: tells Tim once at 160 and once at 200
create or replace function public.report_texts_tell() returns jsonb language plpgsql security definer set search_path = public as $$
declare n int := public.report_texts_used(interval '1 day'); lim int := public.report_texts_limit();
begin
  if n < lim * 4 / 5 then return jsonb_build_object('tell_tim', false); end if;
  return coalesce(public.report_texts_mark(case when n >= lim then 'cap' else 'warn' end), jsonb_build_object('tell_tim', false));
end $$;

-- the card in the report: the same as before, asking the shared suburb checks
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
  ents := public.report_text_pick(p, r.suburbs);   -- 078: 077's checks, shared with the sale texts' sign-up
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
end $function$;

-- the text to a number whose texts are already on, when someone fills in the form with it: their own link and nothing else
create or replace function public.report_text_already(p_entries text[], p_link text) returns text language sql stable set search_path = public as $$
  select 'You''re already getting home sale texts in ' || public.report_text_names(p_entries) || '. Change your suburbs in your report: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
$$;

-- the sale texts' own sign-up: first and last name, a New Zealand mobile and the suburbs. p: first_name, last_name, mobile, suburbs (a list),
-- via, tag, stamp, panel ("true": the panel on the public report). The answer is the same for every number (see the top of this file):
-- ok, later (the day's texts are used up: theirs comes in the morning), send (a text for the door to send now, or null).
create or replace function public.report_public_text_signup(p jsonb, p_net text, p_spam boolean default false, p_wide text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); fn text; ln text; mo text; mn text; e164 text; ents text[]; g jsonb; act text := 'none'; code text; snd jsonb; cap jsonb; nid uuid;
  nw text := case when coalesce(btrim(p_wide), '') <> '' then public.offer_net('wide:' || p_wide) end;
  s public.report_signups; r public.report_texts;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Please fill in the form'; end if;
  g := public.report_signup_guard(n, nw, p->>'stamp', p_spam);
  if g is not null then return g; end if;
  -- texts off, or held (071): nothing is kept, and the page points to the emailed report
  if not coalesce((select texts_on from public.offer_settings limit 1), false) or public.report_texts_held() then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  fn := public.report_name_clean(p->>'first_name'); ln := public.report_name_clean(p->>'last_name');
  perform public.report_names_check(fn, ln);
  mo := btrim(coalesce(p->>'mobile', '')); e164 := public.report_text_e164(mo);
  if e164 is null or length(mo) > 20 then raise exception 'Please check your mobile number (a New Zealand mobile, for example 021 123 4567)'; end if;
  mn := '0' || substr(e164, 4);   -- as crm_norm_value keeps it (02...), however it was typed
  ents := public.report_text_pick(p, null);
  -- every number counts the same from here, whatever comes of it
  perform public.report_hit('report_signup', n);
  if nw is not null then perform public.report_hit('report_wide', nw); end if;
  perform pg_advisory_xact_lock(hashtext('report-text-signup:' || e164));   -- one at a time for a number
  if not public.text_stopped(e164) then
    select * into r from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = e164 and x.status = 'checked' order by x.checked_at desc, x.id limit 1;
    if r.id is not null then
      -- already on: nothing changes; one text a day at most, carrying their own link
      if not exists (select 1 from public.text_log x where x.to_norm = e164 and x.ref_kind = 'report_texts' and x.status in ('queued', 'sent', 'unknown') and x.created_at > now() - interval '1 day') then act := 'again'; end if;
    elsif exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = e164 and (x.status = 'stopped'
            or exists (select 1 from public.text_log l where l.ref_kind = 'report_texts' and l.ref_id = x.id and l.to_norm = e164 and l.purpose = 'report_first' and l.status <> 'failed'
                         and l.created_at > now() - interval '30 days'))) then
      null;   -- stopped on their report, or still waiting with a link that works: no text
    else
      select * into s from public.report_signups x where x.email is null and x.mobile_norm = mn;
      if s.id is not null then
        -- signed up this way before, and no first text of theirs has gone: it failed, or it is owed since a day the texts were used up.
        -- Theirs is taken without waiting (held just now: the morning's run is sending it); nothing they gave is changed.
        select * into s from public.report_signups x where x.id = s.id and x.email is null and x.mobile_norm = mn and x.opened_at is null for update skip locked;
        if s.id is not null and pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then
          select * into r from public.report_texts x where x.signup_id = s.id and x.kind = 'sold' and x.mobile_e164 = e164 and x.status in ('waiting', 'unchecked') for update skip locked;
          if r.id is not null then act := 'first'; end if;
        end if;
      else
        nid := gen_random_uuid();
        insert into public.report_signups (id, token_hash, first_name, last_name, email, mobile, mobile_norm, via, way_in, tag, net_hash)
        values (nid, public.report_token_hash(public.report_token(nid)), fn, ln, null, mo, mn, case when p->>'via' = 'print' then 'print' else 'online' end,
          case when p->>'panel' = 'true' then 'texts_panel' else 'texts_page' end, public.report_tag_clean(p->>'tag'), n) returning * into s;
        insert into public.report_texts (signup_id, kind, suburb, suburbs, mobile, mobile_e164, status, consent_words, consent_at, seen_to)
        values (s.id, 'sold', ents[1], ents, mo, e164, 'waiting', public.report_texts_ask()->>'words', now(), now()) returning * into r;
        act := 'first';
      end if;
      -- 071: one first or call text a number a day (its call text went today: the morning's run sends this one)
      if act = 'first' and exists (select 1 from public.text_log x where x.to_norm = e164 and x.purpose in ('report_first', 'report_call', 'report_again') and x.status <> 'failed'
            and x.created_at > now() - interval '1 day') then act := 'none'; end if;
    end if;
  end if;
  cap := public.report_text_cap();
  if cap is null and act <> 'none' then
    code := public.report_text_code();
    if act = 'again' then
      snd := public.report_text_queue(r.id, e164, public.report_text_already(r.suburbs, public.report_text_link(code)), 'report_again', code, null) || jsonb_build_object('purpose', 'report_again');
    else
      snd := public.report_text_first(s.id, r.id);
    end if;
    if act = 'again' then update public.text_log set lands = r.suburb where id = (snd->>'log_id')::uuid; end if;
  end if;
  return jsonb_build_object('ok', true, 'later', cap is not null, 'send', snd) || coalesce(cap, '{}'::jsonb);
end $$;
-- a sign-up's first text, queued now: 077's words with its link, and its clocks started (7 days to unchecked, 30 days to being cleared).
-- The caller holds the sign-up row, its advisory lock and the request row.
create or replace function public.report_text_first(p_signup uuid, p_req uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.report_texts; code text := public.report_text_code(); snd jsonb;
begin
  update public.report_signups set last_sent_at = now() where id = p_signup;
  update public.report_texts set status = 'waiting', asked_at = now() where id = p_req returning * into r;
  snd := public.report_text_queue(r.id, r.mobile_e164, public.report_text_confirm(r.suburbs, public.report_text_link(code)), 'report_first', code, null);
  update public.text_log set lands = r.suburb where id = (snd->>'log_id')::uuid;
  return snd || jsonb_build_object('purpose', 'report_first');
end $$;

-- 068's first open: the person and the lead
CREATE OR REPLACE FUNCTION public.report_signup_join(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s public.report_signups; nm text; cid uuid; mb text; dbt text; dc uuid; lid uuid; cf text; sd text; ml text; cid2 uuid; mb2 text;
  dt text := to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY');
begin
  select * into s from public.report_signups where id = p_id for update;
  if s.id is null then raise exception 'Not found'; end if;
  if s.lead_id is not null and s.contact_id is not null then return jsonb_build_object('contact_id', s.contact_id, 'lead_id', s.lead_id, 'again', true); end if;
  nm := btrim(s.first_name || ' ' || s.last_name);
  if s.email is not null then   -- 078
  -- the email (proven by this open), by the registered matching (person_find, which takes the email's lock): the same email and a
  -- name that fits is that person; the same email with a name that doesn't fit is a separate person, flagged for Tim; no one with the
  -- email is a new person
  select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, s.email, null, true, 'sales_report') x;
  if cid is null then raise exception 'No person'; end if;
  else
    -- 078: signed up for the sale texts with a mobile and no email. Always a NEW person (person_find with no email and no property only
    -- makes one): the same mobile, or the same name, never joins anyone by itself; it is asked as "Same person?" below. Only with a number
    -- proven by its text's link: their token is only ever in that text, so this never stops anyone.
    if not coalesce(public.report_text_proven_by(s.id, public.report_text_e164(s.mobile)), false) then raise exception 'Their number is not checked'; end if;
    select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid, mb, dbt, dc from public.person_find(nm, null, null, null, true, 'sales_report') x;
    if cid is null or mb <> 'new' then raise exception 'No person'; end if;
  end if;
  if mb = 'new' then
    update public.crm_contacts set relationship = 'lead', first_name = s.first_name, last_name = s.last_name where id = cid;
  end if;
  -- (seventh review) the rows of Tim's records this changes, taken without waiting, before anything is changed on them: the person
  -- (lead_stamp_connected may stamp them), their email's row (lead_method marks it given) and their open sales report lead (its words
  -- may take the mobile line). Tim's lead screens take a lead first and then the email's lock (person_find), an email's row or the
  -- person; this has the email's lock already (person_find, above), so it must not then wait for the lead. If one is held, this stops
  -- at once (lock_not_available) and report_public_report, which calls it inside its own block, lets go of everything it took here
  -- (the email's lock too, and any person person_find made), waits a moment and tries again from the top, person_find included (or
  -- answers "busy").
  perform 1 from public.crm_contacts where id = cid for no key update nowait;
  -- (eighth review) person_find chose this person from a read taken before the lock. Now that the person and their email's row are
  -- held (so neither can change), it is asked again: if the record was archived meanwhile, no longer holds the email, no longer fits
  -- the name, or another record would now be chosen, this is treated as busy (lock_not_available), so the retry runs person_find
  -- afresh. Asking again only reads (its email lock is already held here), so it never waits on Tim. A new person is this open's own
  -- row, not yet seen by anyone else, so there is nothing to ask again.
  if mb <> 'new' then
    perform 1 from public.crm_contact_methods m where m.contact_id = cid and m.kind = 'email' and m.value_norm = s.email for update nowait;
    if not found or exists (select 1 from public.crm_contacts x where x.id = cid and x.archived_at is not null) then
      raise exception using errcode = 'lock_not_available', message = 'The person changed';
    end if;
    select x.contact_id, x.matched_by, x.doubt, x.doubt_contact into cid2, mb2, dbt, dc from public.person_find(nm, null, s.email, null, true, 'sales_report') x;
    if cid2 is distinct from cid or mb2 is distinct from mb then
      raise exception using errcode = 'lock_not_available', message = 'The person changed';   -- (a person person_find made is undone with it)
    end if;
  end if;
  -- (eighth review) their open sales report lead: its id read first, then that row taken by its id without waiting and checked again
  -- (open, not a file, a sales report lead, this person's), then checked to be still the newest such lead. A lead changed by Tim
  -- between the read and the lock (closed, made a file, given another person, deleted) or a newer one now there is treated as busy,
  -- so the retry looks again: a lead that drops out this way never leads to a second one being made.
  select l.id into lid from public.leads l where l.contact_id = cid and l.status = 'open' and l.became_file_at is null and l.came_from like 'Dunedin sales report%'
   order by l.created_at desc, l.id desc limit 1;
  if lid is not null then
    perform 1 from public.leads l where l.id = lid and l.contact_id = cid and l.status = 'open' and l.became_file_at is null and l.came_from like 'Dunedin sales report%'
     for no key update nowait;
    if not found then raise exception using errcode = 'lock_not_available', message = 'The lead changed'; end if;
  end if;
  if lid is distinct from (select l.id from public.leads l where l.contact_id = cid and l.status = 'open' and l.became_file_at is null and l.came_from like 'Dunedin sales report%'
                           order by l.created_at desc, l.id desc limit 1) then
    raise exception using errcode = 'lock_not_available', message = 'The lead changed';
  end if;
  if s.email is not null then perform public.lead_method(cid, 'email', s.email, null, 'given', null, null); end if;   -- 078: only when there is one
  -- the mobile is typed, never proven (078: proven, when it came from the sale texts' own sign-up): it goes on a NEW person only. A person found by the proven email never gets it on their record
  -- (anyone can type someone else's email and their own mobile); it is kept in the lead's own words for Tim instead, unless their record
  -- already has that number
  if mb = 'new' then
    perform public.lead_method(cid, 'phone', s.mobile, null, 'given', null, null);   -- a NZ mobile is kept as a mobile (lead_method)
  elsif not exists (select 1 from public.crm_contact_methods m where m.contact_id = cid and m.kind in ('mobile', 'phone') and m.value_norm = s.mobile_norm) then
    ml := 'Gave the mobile ' || s.mobile || ' on the form.';
  end if;
  -- a new person who may be someone already on record (the same name, or the same mobile): the doubt waits for Tim's "Same person?"
  if mb = 'new' and dbt is null then
    select x.contact_id, x.words into dc, dbt from public.lead_possible_same(cid) x;
  end if;
  -- the lead: their open sales report lead if they have one (found and taken above), else a new one
  if lid is null then
    -- 078: still starting "Dunedin sales report", which every reader of came_from looks for
    cf := 'Dunedin sales report, ' || case s.way_in when 'texts_page' then 'sale texts page' || case when s.via = 'print' then ', printed QR code' else '' end
        when 'texts_panel' then 'sale texts panel' else case when s.via = 'print' then 'printed QR code' else 'online' end end || case when s.tag <> '' then ' (' || s.tag || ')' else '' end;
    -- 078: said in their own way in's words
    sd := case when s.way_in = 'report' then 'Asked for the Dunedin sales report on ' || dt || '.'
        else 'Signed up for home sale texts on ' || dt || coalesce((select ', for ' || public.report_text_names(x.suburbs) from public.report_texts x where x.signup_id = s.id and x.kind = 'sold'), '') || '.' end || case s.mainly when 'buying' then ' Mainly buying.' when 'selling' then ' Mainly selling.' when 'curious' then ' Just curious.' else '' end
      || coalesce(' ' || ml, '');
    insert into public.leads (kind, place, came_from, said, created_by) values ('buyer', '', left(cf, 200), left(sd, 4000), 'sales report') returning id into lid;
    update public.leads set contact_id = cid where id = lid;
    insert into public.person_links (contact_id, source, source_id, property_id, role, matched_by, doubt, doubt_contact_id)
    values (cid, 'lead', lid, null, null, mb, dbt, dc) on conflict (source, source_id) do nothing;
    perform public.lead_people_put(lid, cid, 'buyer', true);
    perform public.lead_stamp_connected(lid);
  elsif ml is not null then
    -- their open sales report lead: the mobile in its words once
    update public.leads set said = left(btrim(said || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ': ' || ml), 4000)
     where id = lid and position(ml in coalesce(said, '')) = 0;
  end if;
  update public.report_signups set contact_id = cid, lead_id = lid where id = s.id;
  return jsonb_build_object('contact_id', cid, 'lead_id', lid, 'matched_by', mb, 'doubt', dbt is not null);
end $function$;

-- does this person's record hold what this sign-up proved: its email, or (signed up for the texts with no email) its mobile
create or replace function public.report_signup_reach(s public.report_signups, p_contact uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.crm_contact_methods m where m.contact_id = p_contact
    and ((s.email is not null and m.kind = 'email' and m.value_norm = s.email)
      or (s.email is null and m.kind in ('mobile', 'phone') and m.value_norm = s.mobile_norm)))
$$;
-- 068's answers on the report
CREATE OR REPLACE FUNCTION public.report_public_more(p_token text, p_net text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); s public.report_signups; l public.leads; a text; tm text; pid uuid; made boolean; isfile boolean; callnew boolean := false;
  t public.crm_tasks; lines text := ''; prof uuid; profwho uuid; c public.crm_contacts; why text; onlead boolean; note text; mo boolean; mb boolean;
  stepok boolean := false; k public.crm_contacts; hops int := 0; onrec boolean; ask text; tf text;
  pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Nothing to save'; end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null or s.lead_id is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if public.offer_hit_count('report_more', 'sig:' || s.id::text, null, interval '1 hour') >= 20 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_more', 'sig:' || s.id::text);
  select * into s from public.report_signups where id = s.id for update;
  -- their answers are checked first (nothing is locked or changed for an answer that can't be taken)
  a := public.lead_addr(p->>'address'); tm := nullif(coalesce(p->>'timing', ''), '');
  if length(a) > 300 then raise exception 'That address is too long'; end if;
  if a <> '' and (length(a) < 5 or a !~ '[0-9]' or a !~ '[[:alpha:]]{2}') then raise exception 'Please add your street address, for example 12 Sample Street, Mornington'; end if;
  if tm is not null and tm not in ('soon', 'year', 'watching') then raise exception 'Please choose one'; end if;
  -- (seventh review) Every row of Tim's records that these steps change or point at is taken in one go, WITHOUT WAITING: the lead,
  -- its people (lead_people), their person_links rows, its open step (crm_tasks), its want (crm_profiles), the sign-up's own person
  -- and the records a "Same person" join kept (followed by joined_to, at most 5), the lead's person to connect with first and its
  -- place (held only against being removed or rekeyed: a new step points at them), and the address's lock (lead_property_for's).
  -- Tim's own taps take these in different orders (his "Same person" takes a person_links row, then the people, then the lead's
  -- other rows and the lead; his lead screens and "I've connected" take the lead first, then its rows or the person), so no one order
  -- here could agree with all of them. Instead: if any one is held by someone else, the block stops at once (lock_not_available),
  -- every lock the block took goes with it, and it tries again after a short pause (0.05, 0.1, 0.2, then 0.4 s, each give or take a
  -- fifth; 8 tries, at most about 2.4 s of pauses, well under the 8 s statement limit). So these steps never wait on Tim while holding
  -- a row he may be waiting for: if Tim has the rows first, he finishes and the steps go ahead on a later try; if the steps have them
  -- first, Tim waits a moment for them. After the block every row changed is one already held here, or a new one (the place, the
  -- owner link, the want, the step). "no key update" is the strength an ordinary update takes, so Tim adding a record that only
  -- points at one of these rows is never held up. If the rows are still busy after the last try, none of their answers is kept and the
  -- page is told "busy" (it tries once more by itself, then asks them to try again; an address and timing typed stay on the form).
  for i in 1 .. 8 loop
    begin
      select * into l from public.leads where id = s.lead_id for no key update nowait;
      perform 1 from public.lead_people y where y.lead_id = s.lead_id for no key update nowait;
      perform 1 from public.person_links x
       where (x.source = 'lead' and x.source_id = s.lead_id) or (x.source = 'lead_person' and x.source_id in (select y.id from public.lead_people y where y.lead_id = s.lead_id))
       for no key update of x nowait;
      perform 1 from public.crm_tasks x where x.lead_id = s.lead_id and x.done_at is null for no key update nowait;
      perform 1 from public.crm_profiles x where x.lead_id = s.lead_id for no key update nowait;
      -- the sign-up's own person (the one its proven email made or found), never the lead's person to connect with first, whom Tim can
      -- change: the yes, the owner link and the goal's want go only to them, and only while they are still one of the lead's people.
      -- (fifth review) Tim's own "Same person" archives the record it joins to another and writes the record kept on it (custom
      -- joined_to, lead_person_join). The sign-up's person is then found by following that pointer, at most 5 joins, to a record not
      -- archived that is one of this lead's people and holds the proven email (the join copies the email across); the sign-up points
      -- at it from then on. Never "anyone on the lead holding the email": a household can share one email, and a partner is never opted
      -- in by someone else's tap. With no pointer (a record archived by hand) or no such record, no one is changed and the note says
      -- their record was joined or removed.
      c := null; hops := 0;
      select * into k from public.crm_contacts where id = s.contact_id for no key update nowait;
      if k.id is not null and k.archived_at is null then
        c := k;
      else
        while k.id is not null and k.archived_at is not null and hops < 5
          and coalesce(k.custom->>'joined_to', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and (k.custom->>'joined_to')::uuid <> k.id loop
          select * into k from public.crm_contacts where id = (k.custom->>'joined_to')::uuid for no key update nowait;
          hops := hops + 1;
        end loop;
      end if;
      if l.contact_id is not null then perform 1 from public.crm_contacts where id = l.contact_id for key share nowait; end if;
      if l.property_id is not null then perform 1 from public.properties where id = l.property_id for key share nowait; end if;
      if a <> '' and s.address = '' and not pg_try_advisory_xact_lock(hashtext('lw1-address:' || lower(public.lead_addr(a)))) then
        raise exception using errcode = 'lock_not_available', message = 'The address is busy';
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;   -- none of their answers kept: the page asks them to try again
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  if c.id is null and k.id is not null and k.archived_at is null and k.id is distinct from s.contact_id
     and exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id = k.id)
     and public.report_signup_reach(s, k.id) then   -- 078: the proven email, or the proven mobile when there is no email
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id returning * into s;
  end if;
  onlead := c.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  -- the market update: their own yes, with the button on their report (this door is reached only with their emailed link)
  if coalesce(p->>'consent', '') = 'true' and not s.consent and s.email is not null then   -- 078: the update is an email, so never without one
    update public.report_signups set consent = true, consent_at = now(), consent_words = public.report_consent_words() where id = s.id returning * into s;
    -- (fifth review) their email: unsubscribed or bounced on ANY record that has it means no yes is recorded on the person, and so does
    -- the email no longer being on their own record (Tim took it off)
    select coalesce(bool_or(m.opted_out_at is not null), false), coalesce(bool_or(m.bounced_at is not null), false), coalesce(bool_or(m.contact_id = c.id), false)
      into mo, mb, onrec from public.crm_contact_methods m where m.kind = 'email' and m.value_norm = s.email;
    ask := 'Check with them.';
    if c.id is null then
      why := 'their record was joined or removed, so no one was changed';
    elsif not onlead then
      why := 'they are no longer one of the people on this lead, so no one was changed';
    elsif c.status = 'do_not_contact' then why := 'they are marked do not contact, so nothing was changed'; ask := 'Check who is using this email.';
    elsif coalesce(c.status, '') <> 'active' then
      why := 'their record is marked ' || coalesce(nullif(c.status, ''), 'not active') || ', so nothing was changed'; ask := 'Check who is using this email.';
    elsif not onrec then why := 'their email is no longer on their record, so nothing was changed'; ask := 'Check who is using this email.';
    elsif mo then why := 'their email was unsubscribed before, so nothing was changed';
    elsif mb then why := 'emails to them have bounced before, so nothing was changed';
    elsif c.marketing_consent = 'opted_out' then why := 'they had opted out before, so they are still opted out';
    elsif c.marketing_consent is distinct from 'opted_in' then
      update public.crm_contacts set marketing_consent = 'opted_in', consent_source = 'Dunedin sales report', consent_at = s.consent_at where id = c.id;
    end if;
    if why is not null then
      note := concat_ws(E'\n', note, pre || 'said "' || s.consent_words || '", but ' || why || '. ' || ask);
    end if;
    lines := lines || ' Said yes to your monthly market update.';
  end if;
  -- the address: given once. The lead becomes a seller lead at a NEW place on Tim's leads (profile only), with them as its owner from
  -- the lead. An address already on Tim's records (another lead's place, a property file, or Removed) is never joined and nobody is
  -- made its owner: it stays in their words for Tim.
  -- Only while the lead is still as the report made it: open, buyer-style with no property, and not yet connected (once Tim has
  -- connected, the lead is his to shape: the address stays in their words), with the sign-up's own person still one of its people.
  if a <> '' and s.address = '' then
    update public.report_signups set address = a where id = s.id;
    if l.id is null or l.kind <> 'buyer' or l.property_id is not null or l.status <> 'open' or l.connected_at is not null or not onlead then
      lines := lines || ' Their address: ' || a || '.';
      if l.id is not null and not onlead then
        note := concat_ws(E'\n', note, pre || 'gave the address ' || a || ', but ' || case when c.id is null then 'their record was joined or removed'
          else 'they are no longer one of the people on this lead' end || ', so no one was made its owner.');
      end if;
    else
      select x.property_id, x.made into pid, made from public.lead_property_for(a) x;
      select not profile_only into isfile from public.properties where id = pid;
      if made and not coalesce(isfile, true) and not public.property_is_removed(pid) then
        lines := lines || ' Their address: ' || a || '.';
        -- the place's words only when the lead has none (Tim's own words are never written over)
        update public.leads set kind = 'seller', property_id = pid, place = case when coalesce(btrim(place), '') = '' then left(a, 300) else place end where id = l.id;
        -- the owner is the sign-up's own person; the lead's link says owner only when that is who it is for
        update public.person_links set property_id = pid, role = case when contact_id = c.id then 'owner' else role end, updated_at = now() where source = 'lead' and source_id = l.id;
        update public.person_links set property_id = pid, updated_at = now() where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id);
        update public.lead_people set part = 'owner' where lead_id = l.id and contact_id = c.id;
        insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
        values (c.id, pid, 'owner', true, current_date, 'lead')
        on conflict (contact_id, property_id, role) do update set is_current = case when x.source = 'lead' then true else x.is_current end,
          ended_on = case when x.source = 'lead' then null else x.ended_on end;
        update public.crm_tasks set property_id = pid where lead_id = l.id and done_at is null;
      elsif coalesce(isfile, true) or public.property_is_removed(pid) then
        lines := lines || ' Gave the address ' || a || ', already a property file or in Removed, so this lead was not joined to it.';
      else
        lines := lines || ' Gave the address ' || a || ', already on your leads.';
      end if;
    end if;
  elsif a <> '' and lower(a) <> lower(s.address) then
    lines := lines || ' Also gave the address ' || a || '.';
  end if;
  if tm is not null and tm is distinct from s.timing then
    update public.report_signups set timing = tm where id = s.id returning * into s;
    lines := lines || ' Thinking of moving: ' || case tm when 'soon' then 'in the next 6 months' when 'year' then 'in 6 to 12 months' else 'just keeping an eye on things' end || '.';
  end if;
  -- a seller lead (they gave their address) keeps the timing on the goal's own want too (061's goal-level want; a buyer goal has no
  -- timeframe, so a buyer's timing is in the lead's words only). Tim's own timeframe is never written over (eighth review: see below).
  -- (fourth review) The want is data about a person (qa_from_profile makes it their timing answer), so it is written only for the
  -- sign-up's own person, while they are one of the lead's people and the lead is still as the report made it (open, not a file, not
  -- yet connected): a new want is theirs (never the lead's person to connect with first), and a want already on the goal is changed
  -- only when it is theirs. Otherwise the timing stays in the lead's words only.
  select * into l from public.leads where id = l.id;
  if l.kind = 'seller' and s.timing is not null and onlead and l.status = 'open' and l.became_file_at is null and l.connected_at is null then
    select id, contact_id into prof, profwho from public.crm_profiles where lead_id = l.id for no key update;   -- (seventh review) already held
    tf := case s.timing when 'soon' then 'Next 6 months' when 'year' then '6 to 12 months' else 'Keeping an eye on things' end;
    -- (eighth review) the report marks the timeframe it writes as its own, in the want's criteria (timeframe_by and the words it wrote;
    -- a seller want keeps nothing else there). Tim's own want screen (agent_lead_want) clears a seller want's criteria whenever he saves
    -- it, so once he has set the timeframe the mark is gone, even when his words are the same as one of the report's. The report then
    -- changes the timeframe only when it is empty or is still exactly the words the report itself last wrote.
    if prof is null then
      insert into public.crm_profiles (contact_id, profile_type, source, property_id, lead_id, timeframe, criteria) values (c.id, 'seller', 'sales_report', null, l.id, tf,
        jsonb_build_object('timeframe_by', 'sales_report', 'timeframe', tf));
    elsif profwho = c.id then
      update public.crm_profiles set timeframe = tf, criteria = coalesce(criteria, '{}'::jsonb) || jsonb_build_object('timeframe_by', 'sales_report', 'timeframe', tf)
       where id = prof and profile_type = 'seller'
         and (coalesce(btrim(timeframe), '') = '' or (criteria->>'timeframe_by' = 'sales_report' and timeframe = criteria->>'timeframe'));
    end if;
  end if;
  if coalesce(p->>'call', '') = 'true' then
    if s.call_asked_at is null then
      callnew := true;
      update public.report_signups set call_asked_at = now() where id = s.id;
      lines := lines || ' Asked Tim to call them.';
    end if;
    -- Needs you: the lead's next step due now (Tim's own step keeps its words and comes forward). Only on an open lead that is not a
    -- file yet: a lead Tim has closed or made a file gets no step (Tim's email still goes, says so, and the lead's words say they asked).
    -- (fourth review) The step stays with the lead and its person to connect with first: it is Tim's task on the goal, not something
    -- recorded about a person, so it follows whoever Tim has chosen to call.
    stepok := l.status = 'open' and l.became_file_at is null;
    if stepok then
      select * into t from public.crm_tasks where lead_id = l.id and done_at is null for no key update;   -- (seventh review) already held
      if t.id is null then
        insert into public.crm_tasks (title, due_at, contact_id, property_id, source, lead_id) values ('Call them: they asked from the sales report', now(), l.contact_id,
          l.property_id, 'sales_report', l.id);
      elsif t.due_at is null or t.due_at > now() then
        update public.crm_tasks set due_at = now() where id = t.id;
      end if;
    end if;
  end if;
  if note is not null then
    update public.leads set notes = left(concat_ws(E'\n', nullif(notes, ''), note), 20000) where id = l.id;   -- a line for Tim in the lead's notes
  end if;
  if lines <> '' then
    update public.leads set said = left(btrim(said || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ':' || lines), 4000) where id = l.id;
  end if;
  update public.report_signups set more_at = now() where id = s.id returning * into s;
  return jsonb_build_object('ok', true, 'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', s.call_asked_at is not null,
      'consent', s.consent, 'wants', s.wants_update))
    || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', s.lead_id,
         'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
         'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', s.email, 'mobile', s.mobile, 'via', s.via, 'tag', s.tag, 'mainly', s.mainly,
           'address', s.address, 'timing', s.timing, 'consent', s.consent, 'wants', s.wants_update,
           'step', stepok, 'connected', l.connected_at is not null)) else '{}'::jsonb end;   -- (fourth review) so Tim's email says what happened
end $function$;

-- 069's tick of a home Relab found
CREATE OR REPLACE FUNCTION public.agent_report_relab_tick(p_signup uuid, p_choice integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s public.report_signups; l public.leads; c public.crm_contacts; k public.crm_contacts; hops int; a text; pid uuid; made boolean; isfile boolean;
  onlead boolean; note text; linked boolean := false;
  pre text := 'Relab, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if p_choice is null or p_choice < -1 or p_choice > 4 then raise exception 'Choose one of the homes, or None of these'; end if;
  for i in 1 .. 8 loop
    begin
      -- everything is read after its lock, inside the block (a retry reads it all afresh)
      select * into s from public.report_signups where id = p_signup for no key update nowait;
      if s.id is null then raise exception 'That sign-up isn''t there any more'; end if;
      if s.relab_state is null then raise exception 'Relab hasn''t been looked at for them yet'; end if;
      if s.relab_pick is not null then
        if s.relab_pick = p_choice then return jsonb_build_object('ok', true, 'again', true, 'lives', public.report_lives_in(s)); end if;
        raise exception 'You have already ticked for them';
      end if;
      if p_choice >= jsonb_array_length(s.relab_finds) then raise exception 'That home isn''t one of Relab''s finds for them'; end if;
      a := case when p_choice >= 0 then concat_ws(', ', nullif(s.relab_finds->p_choice->>'address', ''), nullif(s.relab_finds->p_choice->>'suburb', '')) end;
      l := null; c := null; k := null; hops := 0;
      if s.lead_id is not null then
        select * into l from public.leads where id = s.lead_id for no key update nowait;
        perform 1 from public.lead_people y where y.lead_id = s.lead_id for no key update nowait;
        perform 1 from public.person_links x
         where (x.source = 'lead' and x.source_id = s.lead_id) or (x.source = 'lead_person' and x.source_id in (select y.id from public.lead_people y where y.lead_id = s.lead_id))
         for no key update of x nowait;
        perform 1 from public.crm_tasks x where x.lead_id = s.lead_id and x.done_at is null for no key update nowait;
      end if;
      -- the sign-up's own person, as 068 finds them (never the lead's person to connect with first): their record, or the record a
      -- "Same person" join kept (joined_to, at most 5 joins)
      select * into k from public.crm_contacts where id = s.contact_id for no key update nowait;
      if k.id is not null and k.archived_at is null then
        c := k;
      else
        while k.id is not null and k.archived_at is not null and hops < 5
          and coalesce(k.custom->>'joined_to', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and (k.custom->>'joined_to')::uuid <> k.id loop
          select * into k from public.crm_contacts where id = (k.custom->>'joined_to')::uuid for no key update nowait;
          hops := hops + 1;
        end loop;
      end if;
      if l.contact_id is not null then perform 1 from public.crm_contacts where id = l.contact_id for key share nowait; end if;
      if l.property_id is not null then perform 1 from public.properties where id = l.property_id for key share nowait; end if;
      if a is not null and s.address = '' and not pg_try_advisory_xact_lock(hashtext('lw1-address:' || lower(public.lead_addr(a)))) then
        raise exception using errcode = 'lock_not_available', message = 'The address is busy';
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  -- (068) after a "Same person" join, the record it kept, while it is on this lead and holds the proven email
  if c.id is null and k.id is not null and k.archived_at is null and k.id is distinct from s.contact_id and l.id is not null
     and exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id = k.id)
     and public.report_signup_reach(s, k.id) then   -- 078: or the proven mobile, when there is no email
    c := k;
    update public.report_signups set contact_id = c.id where id = s.id;
  end if;
  update public.report_signups set relab_pick = p_choice, relab_ticked_at = now() where id = s.id returning * into s;
  onlead := c.id is not null and l.id is not null and exists (select 1 from public.lead_people x where x.lead_id = l.id and x.contact_id = c.id);
  -- the typed address wins: a ticked home is only kept on the sign-up (Lives in shows the typed one, with a note when they differ)
  if a is not null and s.address = '' and l.id is not null then
    if l.kind <> 'buyer' or l.property_id is not null or l.status <> 'open' or l.connected_at is not null or not onlead then
      note := pre || 'you ticked ' || a || ' as their home. It was not linked to them, because ' || case
        when not onlead then case when c.id is null then 'their record was joined or removed' else 'they are no longer one of the people on this lead' end
        when l.status <> 'open' then 'this lead is closed'
        when l.connected_at is not null then 'you have connected with them, so the lead is yours to shape'
        else 'this lead already has a place' end || '.';
    else
      -- exactly 068's path for an address given on the report
      select x.property_id, x.made into pid, made from public.lead_property_for(a) x;
      select not profile_only into isfile from public.properties where id = pid;
      if made and not coalesce(isfile, true) and not public.property_is_removed(pid) then
        update public.leads set kind = 'seller', property_id = pid, place = case when coalesce(btrim(place), '') = '' then left(a, 300) else place end where id = l.id;
        update public.person_links set property_id = pid, role = case when contact_id = c.id then 'owner' else role end, updated_at = now() where source = 'lead' and source_id = l.id;
        update public.person_links set property_id = pid, updated_at = now() where source = 'lead_person' and source_id in (select id from public.lead_people where lead_id = l.id);
        update public.lead_people set part = 'owner' where lead_id = l.id and contact_id = c.id;
        insert into public.crm_property_links as x (contact_id, property_id, role, is_current, started_on, source)
        values (c.id, pid, 'owner', true, current_date, 'lead')
        on conflict (contact_id, property_id, role) do update set is_current = case when x.source = 'lead' then true else x.is_current end,
          ended_on = case when x.source = 'lead' then null else x.ended_on end;
        update public.crm_tasks set property_id = pid where lead_id = l.id and done_at is null;
        note := pre || 'you ticked ' || a || ' as their home, so they are its owner on this lead.';
        linked := true;
      elsif coalesce(isfile, true) or public.property_is_removed(pid) then
        note := pre || 'you ticked ' || a || ' as their home. It is already a property file or in Removed, so this lead was not joined to it.';
      else
        note := pre || 'you ticked ' || a || ' as their home. It is already on your leads, so this lead was not joined to it.';
      end if;
    end if;
  end if;
  if note is not null then
    update public.leads set notes = left(concat_ws(E'\n', nullif(notes, ''), note), 20000) where id = l.id;
  end if;
  return jsonb_build_object('ok', true, 'linked', linked, 'lives', public.report_lives_in(s));
end $function$;

-- the public page's figures: also whether texts are on and the words to ask with (077's), for the panel and the sign-up page
CREATE OR REPLACE FUNCTION public.report_public_open(p_net text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); w record; r jsonb;
begin
  delete from public.offer_hits where at < now() - interval '2 days' and kind like 'report%';
  if public.offer_hit_count('report_info', n, null, interval '10 minutes') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  perform public.report_hit('report_info', n);
  select * into w from public.report_window();
  perform public.report_cache_fresh();
  select c.teaser into r from public.report_cache c where c.id = 1;   -- the figures of the report's own rows, kept up to five minutes
  return jsonb_build_object('ok', true, 'from', w.from_on, 'to', w.to_on) || coalesce(r, '{}'::jsonb)
    || jsonb_build_object('groups', public.report_groups(), 'look', public.report_look(),
         'texts', jsonb_build_object('on', coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held(), 'ask', public.report_texts_ask()),   -- 078
         'stamp', public.report_stamp((extract(epoch from clock_timestamp()) * 1000)::bigint));
end $function$;

-- the report: also whether they gave an email (no email, no market update card)
CREATE OR REPLACE FUNCTION public.report_public_report(p_token text, p_net text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); s public.report_signups; w record; r jsonb;
begin
  if public.offer_hit_count('report_view', n, null, interval '1 hour') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  s := public.report_by_token(p_token);
  if s.id is null then
    if public.offer_hit_count('report_bad', n, null, interval '1 hour') < 30 then perform public.report_hit('report_bad', n); end if;
    return jsonb_build_object('ok', false, 'reason', 'closed');
  end if;
  perform public.report_hit('report_view', n);
  if s.opened_at is null then
    -- (seventh review) the join takes the rows of Tim's records it changes without waiting (see report_signup_join); when one is held
    -- it stops, this block lets go of everything the join took, and it tries again after a short pause (as report_public_more does:
    -- 8 tries, at most about 2.4 s of pauses). Still busy: "busy", with nothing made yet, so their next open makes it.
    for i in 1 .. 8 loop
      begin
        perform public.report_signup_join(s.id);
        exit;
      exception when lock_not_available then
        if i = 8 then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;
      end;
      perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
    end loop;
  elsif s.lead_id is null and s.dismissed_at is null then update public.report_signups set dismissed_at = now() where id = s.id;
  end if;
  update public.report_signups set opened_at = coalesce(opened_at, now()), last_opened_at = now(), open_count = open_count + 1 where id = s.id returning * into s;
  select * into w from public.report_window();
  perform public.report_cache_fresh();
  select c.rows into r from public.report_cache c where c.id = 1;
  return jsonb_build_object('ok', true, 'first_name', s.first_name, 'from', w.from_on, 'to', w.to_on, 'rows', coalesce(r, '[]'::jsonb), 'groups', public.report_groups(),
    'look', public.report_look(), 'consent_ask', public.report_consent_ask(),
    'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', s.call_asked_at is not null, 'consent', s.consent, 'wants', s.wants_update, 'off', s.lead_id is null, 'email', s.email is not null),   -- 071: a comma, not the end
    'texts', public.report_texts_state(s.id));   -- 071: the card "Know the moment a home sells near you"
end $function$;

-- the lead page: also which way they came in
CREATE OR REPLACE FUNCTION public.agent_report_signups(p_lead uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', s.email, 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'created_at', s.created_at,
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
end $function$;

-- Waiting to open: also which way they came in
CREATE OR REPLACE FUNCTION public.agent_report_waiting()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'created_at', s.created_at,
      'last_sent_at', s.last_sent_at, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'goes_at', coalesce(s.last_sent_at, s.created_at) + interval '30 days') order by s.created_at desc), '[]'::jsonb)
    from public.report_signups s where s.opened_at is null and coalesce(s.last_sent_at, s.created_at) >= now() - interval '30 days');
end $function$;

-- a checked number written onto its sign-up
CREATE OR REPLACE FUNCTION public.report_text_proven(p_req uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.report_texts; s public.report_signups; c public.crm_contacts; l public.leads; mn text; isnew boolean; dc uuid; dbt text; ml text; keep_old boolean;
begin
  select * into r from public.report_texts where id = p_req;
  if r.id is null then return false; end if;
  -- (fourth review) the lock order (the top of this file): the sign-up row, then the request row, both without waiting (a busy one raises
  -- lock_not_available: the caller tries again)
  select * into s from public.report_signups where id = r.signup_id for update nowait;
  select * into r from public.report_texts where id = p_req for update nowait;
  if r.checked_at is null or r.proven_at is not null or r.status = 'stopped' then return false; end if;
  mn := public.crm_norm_value('mobile', r.mobile);
  -- (third review) the old form's different mobile, not one of theirs proven by a text link: kept somewhere before it is replaced
  keep_old := s.mobile is not null and s.mobile_norm is distinct from mn
    and not coalesce(public.report_text_proven_by(s.id, public.report_text_e164(s.mobile)), false);
  if s.lead_id is not null and s.contact_id is not null then
    select * into l from public.leads where id = s.lead_id for no key update nowait;
    select * into c from public.crm_contacts where id = s.contact_id for no key update nowait;
    perform 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id for no key update nowait;
    isnew := c.id is not null and c.archived_at is null and c.created_at >= s.created_at
      and exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id and x.contact_id = c.id and x.matched_by = 'new');
    if isnew then
      perform public.lead_method(c.id, 'phone', r.mobile, null, 'given', null, null);   -- a NZ mobile is kept as a mobile (lead_method)
      if not exists (select 1 from public.person_links x where x.source = 'lead' and x.source_id = s.lead_id and x.doubt is not null) then
        select x.contact_id, x.words into dc, dbt from public.lead_possible_same(c.id) x;
        if dc is not null then
          update public.person_links set doubt = dbt, doubt_contact_id = dc, updated_at = now() where source = 'lead' and source_id = s.lead_id and contact_id = c.id;
        end if;
      end if;
    elsif l.id is not null and not exists (select 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind in ('mobile', 'phone') and m.value_norm = mn) then
      ml := 'Gave and checked the mobile ' || r.mobile || ' by text.';
      update public.leads set said = left(btrim(coalesce(said, '') || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ': ' || ml), 4000)
       where id = l.id and position(ml in coalesce(said, '')) = 0;
    end if;
    -- (second review) the sign-up holds a different mobile from the old form: kept as a line in the lead's words before it is replaced
    -- below (unless the lead's words already have that number, or it is a number already proven by one of their text links)
    if l.id is not null and keep_old then   -- 071 (third review): proven by any of their text links, kept for good (report_text_proven_by)
      if position(s.mobile in coalesce(l.said, '')) = 0 then
        ml := 'Earlier mobile on the form: ' || s.mobile || '.';
        -- (fourth review) only when the whole line fits in the lead's words (4000 characters): a line cut short would lose the number,
        -- so then the sign-up keeps the old form's mobile as it is
        update public.leads set said = btrim(coalesce(said, '') || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ': ' || ml)
         where id = l.id and position(ml in coalesce(said, '')) = 0
           and length(btrim(coalesce(said, '') || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ': ' || ml)) <= 4000;
        if found then keep_old := false; end if;   -- (fourth review) kept in the lead's words now
      else
        keep_old := false;   -- (third review) already in the lead's words
      end if;
    end if;
  end if;
  -- (third review) with no lead or person to keep it, the old form's different mobile stays on the sign-up (never lost)
  if not keep_old then
    begin   -- 078: with no email, one sign-up a number: when another holds this number, this one keeps the number it had (the request has the new one)
      update public.report_signups set mobile = r.mobile, mobile_norm = mn where id = s.id;
    exception when unique_violation then null;
    end;
  end if;
  update public.report_texts set proven_at = now() where id = r.id;
  return true;
end $function$;

-- a text's answer from the sender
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
  if g.id is not null and g.ref_kind = 'report_texts' and g.purpose <> 'report_again' then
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
end $function$;

-- the morning's run: the first texts the day's limit held back go first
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
  -- text did not go (at most 3 tries that failed at the sender). A sign-up held just now is left for the next run; never waits for a row.
  for s in select x.* from public.report_signups x where x.email is null and x.opened_at is null
      and exists (select 1 from public.report_texts t where t.signup_id = x.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked')
        and not exists (select 1 from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' and g.status <> 'failed')
        and (select count(*) from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = t.id and g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') < 3)
      order by x.created_at, x.id for update of x skip locked loop
    if not pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then continue; end if;
    select * into r from public.report_texts t where t.signup_id = s.id and t.kind = 'sold' and t.status in ('waiting', 'unchecked') for update skip locked;
    if r.id is null or public.text_stopped(r.mobile_e164) then continue; end if;
    -- 071: one first or call text a number a day
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose in ('report_first', 'report_call', 'report_again') and g.status <> 'failed' and g.created_at > now() - day) then continue; end if;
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

-- ═══════════════ privileges ═══════════════
revoke all on function public.report_signup_guard(text, text, text, boolean), public.report_names_check(text, text), public.report_tag_clean(text), public.report_text_pick(jsonb, text[]),
  public.report_texts_limit(), public.report_texts_used(interval), public.report_text_cap(interval), public.report_texts_mark(text), public.report_text_already(text[], text),
  public.report_text_first(uuid, uuid), public.report_signup_reach(public.report_signups, uuid) from public, anon, authenticated, service_role;
revoke all on function public.report_public_text_signup(jsonb, text, boolean, text), public.report_texts_tell() from public, anon, authenticated;
grant execute on function public.report_public_text_signup(jsonb, text, boolean, text), public.report_texts_tell() to service_role;
