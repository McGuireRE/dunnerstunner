-- 078: the sale texts' own sign-up (Tim, 8:32pm NZDT 23 December 2026: "1-6 as recommended. Build it"). NOT applied. Written and tested on
-- the local stand-in only (tests/text-signup-rollback.js, text-signup-race.js, text-signup-practice.sql). The brief: TEXT-SIGNUP-PLAN.md.
--   Name and mobile, no email. One text (077's report_text_confirm). Its link checks the number and turns the texts on; the person and
--   lead are made then, never before. 200 texts a day, not 50.
-- Second part (Tim, 7:15am NZDT 24 December 2026: "Yes to all seven"): every sale text's link opens one home with its price, the first
--   text's link opens "Your texts are on", and the full report is sent by email.
--
-- THE WALL. A sign-up is behind it while it has no email and has proven none (report_signup_wall). Behind it, whatever asks:
--   report_public_report    who they are, their texts and the public figures: no rows, no price, no address
--   report_public_photos    only the first home of a sale text sent to that sign-up in the last 30 days
--   report_public_text_open that one home, and the other homes of that text by address and suburb only
--   report_public_texts     a mobile typed is not looked at (nor, once it is open, one typed with the emailed link): their texts and a call go only to the number their text's link proved
--   report_public_more      an address, a time or a call may be left for Tim (as before); the answer says only which are kept
-- It opens when the link in an email they asked for is opened. That link has a code of its own (report_email_token), never the one the text
-- gave their phone, so holding the phone proves nothing about the email. A link opened with the email's code is never shown their mobile.
--
-- WHEN THE EMAIL IS OPENED (report_email_proven): on the same sign-up, person and lead. When another sign-up has that email already, it
--   stays with that one (this one only marks its own as proven, and the report opens); when another person has it, both keep it and Tim is
--   asked "Same person?". Nothing joins anyone by itself. The last email asked for is the only one whose link works, for 30 days.
--
-- New columns:
--   report_signups.way_in      report (the emailed report, as before), texts_page (/sale-texts/), texts_panel (the panel on the public report).
--                              via (print, online) stays what it was.
--   report_signups.email       may now be empty, only with a mobile and one of the two new ways in. One sign-up a mobile among those that have
--                              proven none either (behind the wall).
--   report_signups.email_ask, email_token_hash, email_asked_at   the email last asked for from the texts' pages, its link's code (scrambled)
--                              and when. Cleared after 30 days when never opened.
--   report_signups.email_proven_at   when that link was opened.
-- New functions:
--   report_public_text_signup  the sign-up (service role only; the door's action text_signup)
--   report_texts_tell          tells Tim once a day at 160 texts and once at 200 (service role only; the door asks after it has sent)
--   report_texts_refused       tells Tim once a day when the texting company refuses a text (service role only; the door asks when one is refused)
--   report_public_report_kept  the report, opened with an emailed link on a phone that keeps that same sign-up's own code (service role only;
--                              the door's action report, when the page says which code it keeps): the phone goes on with its own code
--   agent_report_text_start    Tim's "Turn texts back on" on the lead, for a checked number that stopped (is_agent; noted with who tapped it).
--                              It lifts only the stop his page was showing: agent_report_signups' stop_mark
--   report_text_stop_mark, report_text_last_stop   which stops stand behind a request, as one value, and when the newest came (Tim's lead page)
--   report_texts_used, report_texts_mark, report_text_first, report_texts_page   small parts of the functions here (nobody can call them)
--   report_text_page_stopped   has this number's own holder stopped the texts on their report (a number never checked: anyone may have typed it)
--   report_signup_guard, report_names_check, report_tag_clean, report_text_pick   068's, 071's and 077's own checks, moved out of
--                              report_public_signup and report_public_texts word for word, so the new sign-up asks the same ones
--   report_text_first_ok       may a first text go to this number now: one a day, and 3 in 30 days
--   report_call_open           is their ask to be called still with Tim: while its step is open, or 14 days when there is none to read
--   report_texts_limit         200, in one place. report_text_cap(interval) and report_text_cap() ask it.
--   report_text_already        the words to a number whose texts are already on
--   report_signup_reach        whose record is it after a "Same person" (the proven email, or the proven mobile)
--   report_public_text_email   "Email me the report" (service role only; the door's action text_email)
--   report_email_proven        the emailed link's first open, called by report_public_report
--   report_text_checked        077's own steps of a text's opened link (the number checked, the text opened), in one place
--   report_signup_wall, report_signup_email, report_email_token, report_texts_shown   small rules, each in one place
--   report_email_ok            068's one strict email shape, moved out of report_public_signup word for word
-- Changed, everything else word for word (create or replace keeps owner, grants, security definer and search_path): report_public_signup,
--   report_public_texts, report_signup_join, report_public_more, report_public_open, report_public_report, report_text_cap,
--   report_text_proven, report_texts_run, text_log_result, agent_report_relab_tick, agent_report_signups, agent_report_waiting,
--   report_by_token, report_public_photos, report_public_text_open, report_text_sales and report_texts_ask (these two: words only), and
--   report_text_link (071's: a text's link opens on portal.dunnerstunner.co.nz, the site the sign-up page is on. A browser keeps a person's link
--   for one site only, so on packages the sign-up page never knew them. Links already sent to packages.dunnerstunner.co.nz work as before).
--
-- AN ANONYMOUS FORM NEVER CHANGES ANYTHING ALREADY ON RECORD, and its answer never says whether a number is known:
--   number                                                          what happens                                        the page
--   new                                                             sign-up, request and first text                     Check your phone
--   waiting, its first text's link still works (30 days)            one more first text once the last is a day old, at most 3 in 30 days    the same
--   waiting, its first text failed or is still owed, never opened   a first text on the same sign-up, its words kept    the same
--   waiting only on the report of someone with an email and another name  a sign-up of their own (never put into that person's)  the same
--   already on                                                      one text in 7 days at most, carrying their own link the same
--   stopped (a STOP reply, Tim, or on their report)                 nothing                                             the same
--   stopped on a report that never checked it                       as new: whoever typed it there may not hold it      the same
--   any of these, the day's 200 texts used                          nothing new is texted until the morning             "in the morning", the same for all
--
-- LOCK ORDER (071's, with one more in front): the number's advisory lock (report-text-signup:<number>), then the sign-up row, the advisory
-- lock report-texts:<sign-up>, the request rows, the log rows, and the day's limit (report-text-cap) last. The sign-up form never waits for
-- a row: one held just now is being opened or sent, and is left to that.
-- An email asked for: the sign-up row, then the email's lock (report-signup:<email>), as nothing that holds that lock waits for such a row.
-- The two opened links (report_public_text_open, report_email_proven) take Tim's rows, and the emails' locks, without waiting, inside a
-- block that lets go of everything and tries again (8 tries, at most about 2.4 s of pauses), then answer "busy".
-- Undo (the whole order, pages and door too, is in TEXT-SIGNUP-PLAN.md, "Go-live"): turn texts off first (offer_settings.texts_on), then put
-- back the nineteen functions above from the last migration that wrote each:
--   077: report_public_texts, report_texts_run, agent_report_signups, report_public_text_open, report_text_sales, report_texts_ask
--   071: report_public_signup, report_public_report, report_text_cap (its one with no arguments), report_text_proven, text_log_result,
--        report_text_link (texts sent from then on open on packages again; those already sent to portal work while the report page is there)
--   069: agent_report_relab_tick, agent_report_waiting
--   068: report_signup_join, report_public_more, report_public_open, report_by_token, report_public_photos
-- 068, 069 and 071 say "create function" for most of these: write "create or replace function" there, or it fails because the function is
-- here (and never drop one first: its grants would go with it). Then drop the functions new here. Leave the columns, the checks, the new
-- kinds of mark and every row. TAKE CARE: under the older functions a sign-up with no email opens the whole report (there is no wall then),
-- so leave texts off. Email can only be made not null again once none has none.

alter table public.report_signups add column if not exists way_in text not null default 'report';
alter table public.report_signups drop constraint if exists report_signups_way_in_check;
alter table public.report_signups add constraint report_signups_way_in_check check (way_in in ('report', 'texts_page', 'texts_panel'));
alter table public.report_signups alter column email drop not null;
alter table public.report_signups drop constraint if exists report_signups_reach_check;
alter table public.report_signups add constraint report_signups_reach_check check (email is not null or (way_in <> 'report' and mobile is not null and mobile_norm is not null));
-- the email asked for from the texts' pages: the same strict shape as email's own check, its link's code only scrambled
alter table public.report_signups add column if not exists email_ask text;
alter table public.report_signups add column if not exists email_token_hash text;
alter table public.report_signups add column if not exists email_asked_at timestamptz;
alter table public.report_signups add column if not exists email_proven_at timestamptz;
create unique index if not exists report_signups_mobile_no_email on public.report_signups (mobile_norm) where email is null and email_proven_at is null;
alter table public.report_signups drop constraint if exists report_signups_email_ask_check;
alter table public.report_signups add constraint report_signups_email_ask_check check (length(email_ask) <= 254 and email_ask = lower(email_ask)
  and email_ask ~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$');
alter table public.report_signups drop constraint if exists report_signups_email_token_check;
alter table public.report_signups add constraint report_signups_email_token_check check (email_token_hash ~ '^[0-9a-f]{64}$');
alter table public.report_signups drop constraint if exists report_signups_email_ask_pair;
alter table public.report_signups add constraint report_signups_email_ask_pair check ((email_ask is null) = (email_token_hash is null) and (email_ask is null) = (email_asked_at is null)
  and (email_proven_at is null or email_ask is not null));
create unique index if not exists report_signups_email_token on public.report_signups (email_token_hash);
-- the marks: two more kinds, "Tim told at 160" and "Tim told a text was refused"
alter table public.offer_hits drop constraint if exists offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind in ('info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change', 'report_info',
  'report_signup', 'report_send', 'report_spam', 'report_bad', 'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide', 'report_texts', 'report_text_open',
  'report_text_cap', 'report_text_warn', 'report_text_refused'));

-- behind the wall: no email of theirs, given or proven (the top of this file)
create or replace function public.report_signup_wall(s public.report_signups) returns boolean language sql immutable set search_path = public as $$
  select s.email is null and s.email_proven_at is null
$$;
-- the email this sign-up has shown is theirs: its own, or the one its emailed link proved while another sign-up holds it
create or replace function public.report_signup_email(s public.report_signups) returns text language sql immutable set search_path = public as $$
  select coalesce(s.email, case when s.email_proven_at is not null then s.email_ask end)
$$;
-- 068's one strict email shape, as the table's check, the door and the page
create or replace function public.report_email_ok(em text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(length(em) <= 254 and em ~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$', false)
$$;
-- the emailed link's own code: made from the sign-up and the email, so the same email asked for again is the same link, and another email
-- another. As report_token: never kept, only its hash is.
create or replace function public.report_email_token(p_id uuid, p_email text) returns text language sql stable security definer set search_path = public as $$
  select rtrim(translate(encode(extensions.hmac(p_id::text || ':' || p_email || ':sales-report-email', (select net_salt from public.offer_settings), 'sha256'), 'base64'), '+/', '-_'), '=')
$$;
-- 068's reading of a link: also the emailed one of a sale texts' sign-up, once it has been opened (report_public_report opens it)
create or replace function public.report_by_token(p_token text) returns public.report_signups language sql stable security definer set search_path = public as $$
  select s.* from public.report_signups s where coalesce(p_token, '') ~ '^[A-Za-z0-9_-]{43}$'
    and (s.token_hash = public.report_token_hash(p_token) or (s.email_token_hash = public.report_token_hash(p_token) and s.email_proven_at is not null))   -- 078
$$;
-- the texts' state for a page: with the emailed code of a sale texts' sign-up, never their mobile (a mistyped email is someone else's)
create or replace function public.report_texts_shown(p_token text, s public.report_signups) returns jsonb language sql stable security definer set search_path = public as $$
  select x || case when s.token_hash = public.report_token_hash(p_token) then '{}'::jsonb else jsonb_build_object('mobile', null, 'call_mobile', null, 'hidden', true) end from public.report_texts_state(s.id) x
$$;

-- 068's guards, moved here word for word from report_public_signup so both sign-ups ask the same ones: old marks and unopened sign-ups
-- cleared, the network's limits, the site's 100 sign-ups a day (both ways in together), the hidden field and the form's stamp. Null: go on.
create or replace function public.report_signup_guard(n text, nw text, p_stamp text, p_spam boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare age interval;
begin
  delete from public.offer_hits where at < now() - interval '2 days' and kind like 'report%';
  -- a sign-up never opened goes 30 days after its last email (its link stops working; nothing was made from it)
  delete from public.report_signups where opened_at is null and coalesce(last_sent_at, created_at) < now() - interval '30 days';
  -- the full report asked for by email and never opened: that link stops working after 30 days and the email is let go (078)
  update public.report_signups set email_ask = null, email_token_hash = null, email_asked_at = null
   where id = any (array(select x.id from public.report_signups x where x.email_proven_at is null and x.email_asked_at < now() - interval '30 days' for update skip locked));   -- (once, not for each row)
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
  if not public.report_email_ok(em) then raise exception 'Please check your email address'; end if;   -- 078: the same check, shared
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
  -- 078: a sale texts' sign-up keeps its phone's own code off every email (the top of this file)
  return jsonb_build_object('ok', true, 'send', true, 'id', s.id, 'token', case when s.email_token_hash is null then public.report_token(s.id) else public.report_email_token(s.id, s.email_ask) end,
    'first_name', s.first_name, 'email', s.email,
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
-- Tim's one email a day for each: the limit reached (cap), or nearly (warn; not after the other), or a text refused. Null: he has been told today.
create or replace function public.report_texts_mark(p_kind text) returns jsonb language plpgsql security definer set search_path = public as $$
declare k text := case p_kind when 'warn' then 'report_text_warn' when 'refused' then 'report_text_refused' else 'report_text_cap' end;
begin
  perform pg_advisory_xact_lock(hashtext('report-text-cap'));
  -- a text refused: 23 and a half hours, as the morning's run goes at the same minute every day (report_text_cap)
  if public.offer_hit_count(k, null, null, case when p_kind = 'refused' then interval '23 hours 30 minutes' else interval '1 day' end) > 0
     or (p_kind = 'warn' and public.offer_hit_count('report_text_cap', null, null, interval '1 day') > 0) then return null; end if;
  perform public.report_hit(k, 'site');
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

-- asked by the door when the texting company refuses a text (the page never says so): tells Tim once a day, with how many in the last day.
-- Never who, or which number. ("Not sent:" is ours: the run out of time, or a call that wasn't kept.)
create or replace function public.report_texts_refused() returns jsonb language sql security definer set search_path = public as $$
  select coalesce(public.report_texts_mark('refused') || jsonb_build_object('refused', (select count(*) from public.text_log
    where ref_kind = 'report_texts' and status = 'failed' and created_at > now() - interval '1 day' and coalesce(error, '') not like 'Not sent:%')), jsonb_build_object('tell_tim', false))
$$;

-- a text's link (071's words, another site): the top of this file
create or replace function public.report_text_link(p_code text) returns text language sql immutable set search_path = public as $$
  select 'https://portal.dunnerstunner.co.nz/sales-report/?s=' || p_code
$$;
-- texts to this number stopped on a report by someone who had checked it (its text's link opened). A stop on a number never checked is only
-- that report's: whoever typed the number there may not hold it, so it never keeps the number's own holder out. (A STOP reply, or Tim, stops a
-- number everywhere: text_stopped.)
create or replace function public.report_text_page_stopped(p_e164 text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.report_texts x where x.kind = 'sold' and x.mobile_e164 = p_e164 and x.status = 'stopped' and x.checked_at is not null)
$$;

-- which stops stand behind a request now, as one value for Tim's lead page to hand back: every STOP kept for its number (its notes, and each
-- STOP reply, as one sent while the number is stopped already makes no new note) and when the request was stopped, to the microsecond. Any
-- stop since makes another value. Only ever compared whole.
create or replace function public.report_text_stop_mark(p_e164 text, p_stopped_at timestamptz) returns text language sql stable security definer set search_path = public as $$
  select md5(coalesce(extract(epoch from p_stopped_at)::text, '') || ':' || coalesce((select string_agg(g.id::text, ',' order by g.id) from public.text_log g
    where (g.status = 'note' and g.purpose = 'stop' and g.to_norm = p_e164)
       or (g.status = 'reply' and public.report_text_stop_words(g.body) is not null
           and (g.to_norm = p_e164 or g.reply_to in (select o.id from public.text_log o where o.to_norm = p_e164)))), ''))
$$;

-- the time of the newest of those stops, which his lead page shows: a STOP sent while the number is stopped already changes nothing else he can see
create or replace function public.report_text_last_stop(p_e164 text, p_stopped_at timestamptz) returns timestamptz language sql stable security definer set search_path = public as $$
  select greatest(p_stopped_at, (select max(g.created_at) from public.text_log g
    where (g.status = 'note' and g.purpose = 'stop' and g.to_norm = p_e164)
       or (g.status = 'reply' and public.report_text_stop_words(g.body) is not null
           and (g.to_norm = p_e164 or g.reply_to in (select o.id from public.text_log o where o.to_norm = p_e164)))))
$$;

-- Tim's "Turn texts back on" on the lead, for someone who has asked him to: that sign-up's own request, only when its number was checked. It
-- lifts a stop from the page, a STOP reply and Tim's own stop, as 071 says to (a 'stop_lifted' note for the number, with who tapped it and
-- when), and sends nothing. Sales since the stop are not texted. Another sign-up stopped with the same number stays so.
-- Only the stop his page was showing is lifted: p_stop is agent_report_signups' stop_mark, compared once every lock is held. A stop he had not
-- seen, or no value, is refused. The note is dated a microsecond after the stop it lifts, never now: a STOP that began before his tap and
-- comes after it is dated before now, and must still be the newest (text_stopped). The real time is in the note's words.
-- The lock order at the top of this file, with the number's own stop lock (text_stop_number) before the request row, as a stop takes them.
-- going: false while texting is off or held, so his page doesn't promise a text.
create or replace function public.agent_report_text_start(p_signup uuid, p_stop text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.report_texts; going boolean := coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held();
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  perform 1 from public.report_signups where id = p_signup for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || p_signup::text));
  select * into r from public.report_texts where signup_id = p_signup and kind = 'sold';
  perform pg_advisory_xact_lock(hashtext('text-stop:' || r.mobile_e164));
  select * into r from public.report_texts where id = r.id for update;
  if r.checked_at is null then raise exception 'Their number was never checked, so there are no texts to turn back on'; end if;
  if r.status <> 'stopped' then return jsonb_build_object('ok', true, 'again', true, 'going', going); end if;
  if coalesce(p_stop, '') = '' then raise exception 'This page is out of date. Reload it, then try again.'; end if;
  if p_stop is distinct from public.report_text_stop_mark(r.mobile_e164, r.stopped_at) then raise exception 'They''ve stopped again since you opened this. Reload the page to see it.'; end if;
  insert into public.text_log (to_norm, body, purpose, status, created_at) values (r.mobile_e164,
    'Tim turned texts back on for this number on the lead at ' || to_char(clock_timestamp() at time zone 'Pacific/Auckland', 'FMHH12:MIam, FMDD Mon YYYY')
      || ', as they asked him to (' || left(coalesce(auth.jwt()->>'email', 'agent'), 254) || ')', 'stop_lifted', 'note',
    greatest(r.stopped_at, (select max(g.created_at) from public.text_log g where g.to_norm = r.mobile_e164 and g.status = 'note' and g.purpose = 'stop')) + interval '1 microsecond');
  update public.report_texts set status = 'checked', stopped_at = null, stop_how = null, seen_to = now(), pending_to = null where id = r.id;
  return jsonb_build_object('ok', true, 'going', going);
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
  hid jsonb := '{}';   -- 078: hidden, when the page must not be told this number (it is for Tim's email only)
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
  if s.token_hash is distinct from public.report_token_hash(p_token) then hid := jsonb_build_object('hidden', true); end if;   -- 078
  -- their own stop: always honoured. 078: and once more while stopped already (a page left open), so Tim's button never undoes one he hasn't seen
  if coalesce(p->>'stop', '') = 'true' then
    if r.id is not null then
      update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = 'page', pending_to = null where id = r.id;
    end if;
    return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, s), 'send', null);   -- 078
  end if;
  -- 078: behind the wall, or with the emailed code, only the number their text proved: a mobile typed is not looked at. (A mistyped email is
  -- someone else's: whoever opens it must not be able to move the texts, or Tim's call, to another number. Their phone's own link can.
  -- A stop is always honoured, whichever link asks, above; only their phone's own link turns them back on.)
  mo := case when public.report_signup_wall(s) or hid ? 'hidden' then '' else btrim(coalesce(p->>'mobile', '')) end;
  -- "Ask Tim to call me": the call's own row only (never the sold request)
  if coalesce(p->>'call', '') = 'true' then
    if mo = '' then
      -- a number of theirs already proven by a text link; else the one they gave last, not checked (or the old form's: nothing said)
      select x.mobile into pv from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1;
      if pv is not null then return jsonb_build_object('ok', true, 'mobile', pv, 'checked', true, 'send', null) || hid; end if;
      return jsonb_build_object('ok', true, 'mobile', coalesce(c.mobile, r.mobile, s.mobile), 'checked', case when c.id is not null or r.id is not null then false end, 'send', null) || hid;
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
  if hid ? 'hidden' and r.status = 'stopped' then return jsonb_build_object('ok', false, 'reason', 'phone_only'); end if;   -- 078: the emailed code can stop the texts, never turn them back on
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
  return jsonb_build_object('ok', true, 'texts', public.report_texts_shown(p_token, s), 'send', snd, 'already_texted', again and r.status = 'waiting');   -- 078
end $function$;

-- the text to a number whose texts are already on, when someone fills in the form with it: their own link and nothing else
create or replace function public.report_text_already(p_entries text[], p_link text) returns text language sql stable set search_path = public as $$
  select 'You''re already getting home sale texts in ' || public.report_text_names(p_entries) || '. Change your suburbs here: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'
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
      -- already on: nothing changes; a text carrying their own link once in 7 days at most, and never on a day another text of ours went
      if not exists (select 1 from public.text_log x where x.to_norm = e164 and x.ref_kind = 'report_texts' and x.status in ('queued', 'sent', 'unknown')
            and (x.created_at > now() - interval '1 day' or (x.purpose = 'report_again' and x.created_at > now() - interval '7 days'))) then act := 'again'; end if;
    elsif public.report_text_page_stopped(e164) then
      null;   -- stopped on their report: no text
    else
      -- still waiting, with a first text whose link works (30 days): one more, on the same request, with what was first given
      -- (report_text_first_ok, below: a day after the last, 3 in 30 days). Theirs is taken without waiting, as below. A sign-up with an
      -- email, its own or one it has proven (report_signup_wall), only when the name is the same, and only when the number has none
      -- without one: its report is that person's
      select x.* into r from public.report_texts x join public.report_signups y on y.id = x.signup_id where x.kind = 'sold' and x.mobile_e164 = e164 and x.status in ('waiting', 'unchecked')
          and exists (select 1 from public.text_log l where l.ref_kind = 'report_texts' and l.ref_id = x.id and l.to_norm = e164 and l.purpose = 'report_first' and l.status <> 'failed' and l.created_at > now() - interval '30 days')
          and (public.report_signup_wall(y) or (lower(y.first_name) = lower(fn) and lower(y.last_name) = lower(ln) and not exists (select 1 from public.report_signups z where public.report_signup_wall(z) and z.mobile_norm = mn)))
        order by public.report_signup_wall(y) desc, x.asked_at desc, x.id limit 1;
      if r.id is not null then
        if public.report_text_first_ok(e164, interval '1 day') then
          select * into s from public.report_signups x where x.id = r.signup_id for update skip locked;
          if s.id is not null and pg_try_advisory_xact_lock(hashtext('report-texts:' || s.id::text)) then
            select * into r from public.report_texts x where x.id = r.id and x.mobile_e164 = e164 and x.status in ('waiting', 'unchecked') for update skip locked;
            if r.id is not null then act := 'first'; end if;
          end if;
        end if;
      else
        select * into s from public.report_signups x where public.report_signup_wall(x) and x.mobile_norm = mn;
        if s.id is not null then
          -- signed up this way before, and no first text of theirs has gone: it failed, or it is owed since a day the texts were used up.
          -- Theirs is taken without waiting (held just now: the morning's run is sending it); nothing they gave is changed.
          select * into s from public.report_signups x where x.id = s.id and public.report_signup_wall(x) and x.mobile_norm = mn and x.opened_at is null for update skip locked;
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
      end if;
      -- (its call text went today: the morning's run sends this one)
      if act = 'first' and not public.report_text_first_ok(e164, interval '1 day') then act := 'none'; end if;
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
-- may a first text go to this number now: 071's one first or call text a number a day (p_day: the morning's run asks with a little less, as
-- the day's limit does), and at most 3 first texts to one number in 30 days, whoever filled in the form. Counted: every text that went or may
-- have ("unknown": the send was lost midway, so it is never sent again by itself). Not counted: one the texting company refused (the
-- morning's run tries that again, 3 refusals at most).
create or replace function public.report_text_first_ok(p_e164 text, p_day interval) returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.text_log g where g.to_norm = p_e164 and g.purpose in ('report_first', 'report_call', 'report_again') and g.status <> 'failed' and g.created_at > now() - p_day)
    and (select count(*) from public.text_log g where g.to_norm = p_e164 and g.purpose = 'report_first' and g.status <> 'failed' and g.created_at > now() - interval '30 days') < 3
$$;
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

-- does this person's record hold what this sign-up proved: its email, or (signed up for the sale texts) the mobile its text's link checked
create or replace function public.report_signup_reach(s public.report_signups, p_contact uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.crm_contact_methods m where m.contact_id = p_contact
    and ((m.kind = 'email' and m.value_norm = public.report_signup_email(s))
      or (s.way_in <> 'report' and m.kind in ('mobile', 'phone') and m.value_norm = s.mobile_norm)))
$$;
-- is their ask to be called (the report's "Ask Tim to call me" and the texts' "Ask Tim for a free appraisal", one record) still with Tim?
-- The step it made, or brought forward, was there when they asked, so it is the lead's step made no later than the ask: a step that comes
-- after it (069's trail, Tim's own next one) is never read as it. Open: while that step is, on a lead that is open and not a file (on any
-- other he has no step in front of him). Not open: once he has ticked it done. No step to read: for 14 days from the ask.
create or replace function public.report_call_open(s public.report_signups) returns boolean language sql stable security definer set search_path = public as $$
  select s.call_asked_at is not null and (
    exists (select 1 from public.crm_tasks t join public.leads l on l.id = t.lead_id where t.lead_id = s.lead_id and t.done_at is null and t.created_at <= s.call_asked_at and l.status = 'open' and l.became_file_at is null)
    or (s.call_asked_at > now() - interval '14 days'
      and not exists (select 1 from public.crm_tasks t where t.lead_id = s.lead_id and t.created_at <= s.call_asked_at and t.done_at >= s.call_asked_at)))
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
  if coalesce(p->>'consent', '') = 'true' and not s.consent and public.report_signup_email(s) is not null then   -- 078: the update is an email, so never without one
    update public.report_signups set consent = true, consent_at = now(), consent_words = public.report_consent_words() where id = s.id returning * into s;
    -- (fifth review) their email: unsubscribed or bounced on ANY record that has it means no yes is recorded on the person, and so does
    -- the email no longer being on their own record (Tim took it off)
    select coalesce(bool_or(m.opted_out_at is not null), false), coalesce(bool_or(m.bounced_at is not null), false), coalesce(bool_or(m.contact_id = c.id), false)
      into mo, mb, onrec from public.crm_contact_methods m where m.kind = 'email' and m.value_norm = public.report_signup_email(s);   -- 078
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
    if not public.report_call_open(s) then   -- 078: asked for the first time, or again once the last ask is finished (068 took one ask ever)
      callnew := true;
      update public.report_signups set call_asked_at = now(), call_mailed_at = null, call_mail_error = null where id = s.id;   -- 078: the email about this ask, not the last one's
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
  return jsonb_build_object('ok', true, 'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_open(s),   -- 078
      'consent', s.consent, 'wants', s.wants_update))
    || case when callnew then jsonb_build_object('call_new', true, 'id', s.id, 'lead_id', s.lead_id,
         'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
         'person', jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'email', public.report_signup_email(s), 'mobile', s.mobile, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'mainly', s.mainly,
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

-- the report: behind the wall, who they are and their texts, never a row of it; and an emailed link of theirs opened for the first time
CREATE OR REPLACE FUNCTION public.report_public_report(p_token text, p_net text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n text := public.offer_net(p_net); s public.report_signups; w record; r jsonb; eid uuid; was text;   -- 078
begin
  if public.offer_hit_count('report_view', n, null, interval '1 hour') >= 120 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  s := public.report_by_token(p_token);
  -- 078: an emailed link of a sale texts' sign-up, opened for the first time: the email is theirs
  if s.id is null and coalesce(p_token, '') ~ '^[A-Za-z0-9_-]{43}$' then
    select x.id into eid from public.report_signups x where x.email_token_hash = public.report_token_hash(p_token);
    if eid is not null then
      was := public.report_email_proven(eid, public.report_token_hash(p_token));
      if was = 'busy' then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;
      s := public.report_by_token(p_token);
    end if;
  end if;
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
  -- 078: behind the wall the rows are never even read; what goes is what anyone is told on the public page
  if public.report_signup_wall(s) then
    return jsonb_build_object('ok', true, 'limited', true, 'first_name', s.first_name, 'from', w.from_on, 'to', w.to_on) || public.report_texts_page(s);
  end if;
  select c.rows into r from public.report_cache c where c.id = 1;
  return jsonb_build_object('ok', true, 'first_name', s.first_name, 'from', w.from_on, 'to', w.to_on, 'rows', coalesce(r, '[]'::jsonb), 'groups', public.report_groups(),
    'look', public.report_look(), 'consent_ask', public.report_consent_ask(),
    'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', public.report_call_open(s), 'consent', s.consent, 'wants', s.wants_update, 'off', s.lead_id is null, 'email', public.report_signup_email(s) is not null),   -- 071: a comma, not the end
    'texts', public.report_texts_shown(p_token, s));   -- 071: the card "Know the moment a home sells near you"
end $function$;

-- the same, for a phone that keeps a code already (p_kept) and has just opened an emailed link. When that code is this same sign-up's own, the
-- page is told so (mine) and keeps it: once the email is proven it opens the same report, and only it can turn the texts back on. Any other
-- code (another sign-up's, or none of ours) changes nothing and nothing is said of it.
create or replace function public.report_public_report_kept(p_token text, p_net text, p_kept text) returns jsonb language plpgsql security definer set search_path = public as $$
declare j jsonb := public.report_public_report(p_token, p_net); s public.report_signups := public.report_by_token(p_token);
begin
  if j->>'ok' = 'true' and s.token_hash = public.report_token_hash(p_kept) then j := j || jsonb_build_object('mine', true, 'texts', public.report_texts_shown(p_kept, s)); end if;
  return j;
end $$;

-- what the texts' own pages need, behind the wall or not: their texts, the suburbs there are to choose from (with the public page's counts),
-- Tim's contact card, and whether a call has been asked for. Nothing of any sale.
create or replace function public.report_texts_page(s public.report_signups) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('texts', public.report_texts_state(s.id), 'suburbs', coalesce((select c.teaser->'suburbs' from public.report_cache c where c.id = 1), '{}'::jsonb), 'groups', public.report_groups(),
    'look', jsonb_build_object('contact', public.report_look()->'contact'),
    'more', jsonb_build_object('call', public.report_call_open(s), 'off', s.lead_id is null, 'email', public.report_signup_email(s) is not null))
$$;

-- 077's steps of a text's opened link: the number is checked (their texts are on) and the text marked opened. False: changed or stopped
-- meanwhile. The lock order at the top of this file: the sign-up row, the request's advisory lock, the request's row, then the log row.
create or replace function public.report_text_checked(p_log uuid, p_req uuid) returns boolean language plpgsql security definer set search_path = public as $$
declare g public.text_log; r public.report_texts;
begin
  select * into g from public.text_log where id = p_log; select * into r from public.report_texts where id = p_req;
  perform 1 from public.report_signups where id = r.signup_id for update;
  perform pg_advisory_xact_lock(hashtext('report-texts:' || r.signup_id::text));
  select * into r from public.report_texts where id = p_req for update;
  -- (review) read again under the lock: changed or stopped meanwhile, it is closed
  if r.id is null or g.to_norm is distinct from r.mobile_e164 or r.status = 'stopped' then return false; end if;
  if r.status in ('waiting', 'unchecked') then update public.report_texts set status = 'checked', checked_at = coalesce(checked_at, now()) where id = r.id; end if;
  update public.text_log set opened_at = coalesce(opened_at, now()) where id = g.id;   -- (third review) the number proven by this text, kept for good
  return true;
end $$;

-- a text's link. 077's checks as they were; now it also makes the person and the lead (068's first open, no longer left to the report, which
-- the page may never ask for) and says which page it opens (view):
--   home     a sale text: its first home, with the price, and the text's other homes by address and suburb only
--   on       "Your texts are on": the first text, an "already on" text, or a sale text whose home isn't on record to show any more (gone)
--   report   a call text's link, for someone whose email is proven
create or replace function public.report_public_text_open(p_code text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); g public.text_log; r public.report_texts; s public.report_signups; rows_ jsonb; home jsonb; others jsonb := '[]'::jsonb; vw text := 'on'; wall boolean;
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
  -- 068's rule: Tim's rows taken without waiting. When one is held, everything this took is let go and it tries again shortly (8 tries)
  for i in 1 .. 8 loop
    begin
      if not public.report_text_checked(g.id, r.id) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
      select * into r from public.report_texts where id = r.id; select * into s from public.report_signups where id = s.id;
      if r.proven_at is null then perform public.report_text_proven(r.id); end if;
      if s.opened_at is null then perform public.report_signup_join(s.id); end if;
      exit;
    exception when lock_not_available then
      if i = 8 then
        -- still busy: their number's proof is kept (the daily run writes it onto Tim's records later). Someone already on record goes on to
        -- their page; someone new is told "busy" with nothing made yet, so their next tap makes it
        if not public.report_text_checked(g.id, r.id) then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
        select * into s from public.report_signups where id = s.id;
        if s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'busy'); end if;
        exit;
      end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  select * into s from public.report_signups where id = s.id;
  wall := public.report_signup_wall(s);
  perform public.report_cache_fresh();
  if g.purpose = 'report_sold' and coalesce(cardinality(g.sale_ids), 0) > 0 then
    select c.rows into rows_ from public.report_cache c where c.id = 1;
    select e into home from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e where e->>0 = g.sale_ids[1]::text limit 1;
    if home is not null then
      vw := 'home';
      select coalesce(jsonb_agg(jsonb_build_object('address', e->>1, 'suburb', e->>2) order by x.o), '[]'::jsonb) into others
        from unnest(g.sale_ids) with ordinality x(id, o) join jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e on e->>0 = x.id::text where x.o > 1;
    end if;
  elsif g.purpose = 'report_call' and not wall then vw := 'report';
  end if;
  if vw <> 'report' then   -- counted as an open here (the report counts its own)
    update public.report_signups set dismissed_at = case when opened_at is not null and lead_id is null then coalesce(dismissed_at, now()) else dismissed_at end,
      opened_at = coalesce(opened_at, now()), last_opened_at = now(), open_count = open_count + 1 where id = s.id returning * into s;
  end if;
  return jsonb_build_object('ok', true, 'token', public.report_token(s.id), 'suburb', g.lands,   -- 077: the suburb the text was about, for the page to open on
    'view', vw, 'open', not wall, 'first_name', s.first_name, 'home', home, 'others', others, 'gone', g.purpose = 'report_sold' and home is null) || public.report_texts_page(s);
end $$;

-- 068's photos: behind the wall, only of the first home of a sale text sent to this sign-up, while that text's link works (30 days)
create or replace function public.report_public_photos(p_token text, p_net text, p_ids uuid[], p_suburb text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); s public.report_signups; w record; r jsonb; sb text := lower(coalesce(p_suburb, '')); ids uuid[] := coalesce(p_ids, '{}');   -- 078: ids
begin
  if public.offer_hit_count('report_photos', n, null, interval '1 hour') >= 300 then return jsonb_build_object('ok', false, 'reason', 'busy_network'); end if;
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if coalesce(cardinality(p_ids), 0) > 24 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
  perform public.report_hit('report_photos', n);
  if sb ~ '^[a-z0-9-]{1,60}$' and not (sb = any (s.suburbs_viewed)) and cardinality(s.suburbs_viewed) < 40 then
    update public.report_signups set suburbs_viewed = suburbs_viewed || sb where id = s.id;
  end if;
  if public.report_signup_wall(s) then   -- 078
    ids := array(select i from unnest(ids) i where exists (select 1 from public.text_log g join public.report_texts t on t.id = g.ref_id
      where g.ref_kind = 'report_texts' and t.signup_id = s.id and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '30 days' and g.sale_ids[1] = i));
  end if;
  select * into w from public.report_window();
  select coalesce(jsonb_object_agg(x.id, (select coalesce(jsonb_agg(e->>'path' order by (e->>'position')::int nulls last, o), '[]'::jsonb)
           from jsonb_array_elements(x.photos) with ordinality as q(e, o) where coalesce(e->>'path', '') ~ '^sales/[A-Za-z0-9/._-]{1,250}$' and e->>'path' !~ '\.\.')), '{}'::jsonb)
    into r from public.sales_library_read('prospects', ids) x
   where x.sold_on >= w.from_on and x.sold_on <= w.to_on and x.home and x.counts and not x.left_out and x.price > 0;
  return jsonb_build_object('ok', true, 'photos', r);
end $$;

-- "Email me the report", from the texts' pages: the email is only asked for here. It becomes theirs when the link in it is opened
-- (report_email_proven), never before. The answer is the same whether or not the email is already known, and says nothing about whether one was sent.
--   open (true)   their report is open already: nothing to send, the page goes straight to it
--   068's 3 emails a day to one address (silently, as there), and 3 a day asked for from one sign-up (said plainly: it is their own doing)
create or replace function public.report_public_text_email(p_token text, p_net text, p_email text) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; em text := lower(btrim(coalesce(p_email, ''))); mailn text; tk text;
begin
  s := public.report_by_token(p_token);
  if s.id is null or s.opened_at is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if not public.report_signup_wall(s) then return jsonb_build_object('ok', true, 'open', true, 'send', false); end if;
  if not public.report_email_ok(em) then raise exception 'Please check your email address'; end if;
  select * into s from public.report_signups where id = s.id for update;
  if s.id is null then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if not public.report_signup_wall(s) then return jsonb_build_object('ok', true, 'open', true, 'send', false); end if;   -- opened meanwhile
  if public.offer_hit_count('report_send', 'sig:' || s.id::text, null, interval '1 day') >= 3 then return jsonb_build_object('ok', false, 'reason', 'too_many_emails'); end if;
  perform public.report_hit('report_send', 'sig:' || s.id::text);
  perform pg_advisory_xact_lock(hashtext('report-signup:' || em));
  mailn := public.offer_net('mail:' || em);
  if public.offer_hit_count('report_send', mailn, null, interval '1 day') >= 3 then return jsonb_build_object('ok', true, 'send', false, 'reason', 'already_sent'); end if;
  perform public.report_hit('report_send', mailn);
  tk := public.report_email_token(s.id, em);
  update public.report_signups set email_ask = em, email_token_hash = public.report_token_hash(tk), email_asked_at = now() where id = s.id;
  return jsonb_build_object('ok', true, 'send', true, 'id', s.id, 'token', tk, 'first_name', s.first_name, 'email', em, 'contact', public.report_look()->'contact');
end $$;

-- the emailed link's first open: the email goes on the same sign-up, person and lead as the mobile (the top of this file). Answers done,
-- closed (another email was asked for since, or 30 days have gone) or busy.
create or replace function public.report_email_proven(p_id uuid, p_hash text) returns text language plpgsql security definer set search_path = public as $$
declare s public.report_signups; l public.leads; c public.crm_contacts; k public.crm_contacts; x public.person_links; hops int; em text; nm text; other uuid; onm text; osame boolean; words text; ml text; note text;
  onlead boolean := false; pre text := 'Sales report, ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon YYYY') || ': ';
begin
  for i in 1 .. 8 loop
    begin
      -- everything is read after its lock, inside the block (a retry reads it all afresh); none of these waits (see report_public_more)
      select * into s from public.report_signups where id = p_id for update nowait;
      if s.id is null or s.email_token_hash is distinct from p_hash then return 'closed'; end if;
      if s.email_proven_at is not null then return 'done'; end if;
      if s.email_asked_at < now() - interval '30 days' then return 'closed'; end if;
      em := s.email_ask;
      -- the email's own locks: the sign-up form's (068) and person_find's, so no one else is given this email meanwhile by either
      if not pg_try_advisory_xact_lock(hashtext('report-signup:' || em)) or not pg_try_advisory_xact_lock(hashtext('lw0-person:' || em)) then
        raise exception using errcode = 'lock_not_available', message = 'The email is busy';
      end if;
      l := null; c := null; k := null; x := null; hops := 0; other := null; onlead := false;
      if s.lead_id is not null then
        select * into l from public.leads where id = s.lead_id for no key update nowait;
        perform 1 from public.lead_people y where y.lead_id = s.lead_id for no key update nowait;
        perform 1 from public.person_links z
         where (z.source = 'lead' and z.source_id = s.lead_id) or (z.source = 'lead_person' and z.source_id in (select y.id from public.lead_people y where y.lead_id = s.lead_id))
         for no key update of z nowait;
      end if;
      -- the sign-up's own person, as report_public_more finds them: their record, or the one a "Same person" join kept (joined_to, at most 5)
      select * into k from public.crm_contacts where id = s.contact_id for no key update nowait;
      if k.id is not null and k.archived_at is null then
        c := k;
      else
        while k.id is not null and k.archived_at is not null and hops < 5
          and coalesce(k.custom->>'joined_to', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and (k.custom->>'joined_to')::uuid <> k.id loop
          select * into k from public.crm_contacts where id = (k.custom->>'joined_to')::uuid for no key update nowait;
          hops := hops + 1;
        end loop;
        if k.id is not null and k.archived_at is null and public.report_signup_reach(s, k.id) then c := k; end if;
      end if;
      onlead := c.id is not null and exists (select 1 from public.lead_people y where y.lead_id = l.id and y.contact_id = c.id);
      if onlead then
        perform 1 from public.crm_contact_methods m where m.contact_id = c.id and m.kind = 'email' and m.value_norm = em for update nowait;
        -- someone else on record with this email: the one with the same name first. Held only against being removed (a question will point at them)
        nm := public.norm_name(coalesce(nullif(c.display_name, ''), c.legal_name, c.preferred_name, ''));
        select o.id, coalesce(nullif(o.display_name, ''), o.legal_name, o.preferred_name, ''),
            coalesce(nm, '') <> '' and nm in (coalesce(public.norm_name(o.display_name), ''), coalesce(public.norm_name(o.legal_name), ''), coalesce(public.norm_name(o.preferred_name), ''))
          into other, onm, osame
          from public.crm_contacts o where o.id <> c.id and o.archived_at is null and exists (select 1 from public.crm_contact_methods m where m.contact_id = o.id and m.kind = 'email' and m.value_norm = em)
         order by 3 desc, o.created_at, o.id limit 1;
        if other is not null then
          perform 1 from public.crm_contacts o where o.id = other and o.archived_at is null for key share nowait;
          if not found then raise exception using errcode = 'lock_not_available', message = 'The person changed'; end if;
        end if;
        select * into x from public.person_links z where z.contact_id = c.id and ((z.source = 'lead' and z.source_id = l.id)
            or (z.source = 'lead_person' and z.source_id in (select y.id from public.lead_people y where y.lead_id = l.id))) order by z.source = 'lead' desc, z.created_at limit 1;
      end if;
      exit;
    exception when lock_not_available then
      if i = 8 then return 'busy'; end if;
    end;
    perform pg_sleep(least(0.05 * 2 ^ (i - 1), 0.4) * (0.8 + random() * 0.4));
  end loop;
  -- on the sign-up: unless another sign-up has this email already, which then keeps it
  update public.report_signups set email = case when exists (select 1 from public.report_signups o where o.email = em and o.id <> s.id) then null else em end, email_proven_at = now(),
    contact_id = case when onlead then c.id else contact_id end where id = s.id;
  if l.id is null then return 'done'; end if;
  if onlead then
    perform public.lead_method(c.id, 'email', em, null, 'given', null, null);
    ml := 'Asked for the full report by email and opened it: ' || em || '.';
    if other is not null then
      words := case when osame then 'Same name and the same email as ' || onm || ', already on record.' else 'Same email as ' || onm || ', already on record with a different name.' end || ' Check whether they are the same person.';
      if x.id is not null and x.doubt is null then
        update public.person_links set doubt = words, doubt_contact_id = other, resolved_at = null, resolved_by = null, updated_at = now() where id = x.id;
      elsif x.doubt_contact_id is distinct from other then
        note := pre || 'gave the email ' || em || '. ' || words;   -- a question about someone else is already waiting on this lead: this one goes in the notes
      end if;
    end if;
  else
    note := pre || 'opened the full report from the email ' || em || ', but ' || case when c.id is null then 'their record was joined or removed' else 'they are no longer one of the people on this lead' end
      || ', so the email was not added to anyone.';
  end if;
  update public.leads set said = case when ml is null then said else left(btrim(coalesce(said, '') || ' ' || to_char(now() at time zone 'Pacific/Auckland', 'FMDD Mon') || ': ' || ml), 4000) end,
    notes = case when note is null then notes else left(concat_ws(E'\n', nullif(notes, ''), note), 20000) end where id = l.id;
  return 'done';
end $$;

-- 077's day's text, its last words changed: the link opens the one home (the first named). Never a price.
create or replace function public.report_text_sales(p_entries text[], p_sales jsonb, p_link text) returns text language plpgsql stable set search_path = public as $$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); hit text[] := public.report_text_hit(p_entries, p_sales); en text; many boolean;
  tail text; t text; k int; ad text[] := '{}';
begin
  if n = 0 then raise exception 'No sale to text'; end if;
  if cardinality(hit) = 0 then hit := p_entries; end if;
  en := public.report_text_names(hit);
  many := cardinality(public.report_text_subs_all(hit)) > 1;   -- more than one suburb named: each address says which
  tail := case when n > 1 then ' See the first one and its price: ' else ' See the home and its price: ' end || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.';   -- 078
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
-- 077's words to ask with: the line only (what the link opens). The consent words are the same.
create or replace function public.report_texts_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('heading', 'Know the moment a home sells near you', 'line', 'A short text when a home sells in the suburbs you choose, with a link to see the home and its price.',   -- 078
    'button', 'Text me when a home sells',
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in the suburbs you choose. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$$;

-- the lead page: also which way they came in, the email once it is proven, and one asked for and not opened yet
CREATE OR REPLACE FUNCTION public.agent_report_signups(p_lead uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'email', public.report_signup_email(s), 'mobile', s.mobile, 'mainly', s.mainly,
      'wants_update', s.wants_update, 'consent', s.consent, 'consent_at', s.consent_at, 'consent_words', s.consent_words, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'created_at', s.created_at,
      'opened_at', s.opened_at, 'last_opened_at', s.last_opened_at, 'open_count', s.open_count, 'suburbs_viewed', to_jsonb(s.suburbs_viewed), 'address', s.address,
      'timing', s.timing, 'call_asked_at', s.call_asked_at, 'call_mailed_at', s.call_mailed_at, 'call_mail_error', s.call_mail_error,
      'dismissed_at', s.dismissed_at,
      'email_asked_at', case when s.email_proven_at is null then s.email_asked_at end)   -- 078: asked for the full report by email, not opened yet (the email itself is not shown until it is)
      -- 069: Relab's finds and Tim's tick, and Lives in
      || jsonb_build_object('relab_state', s.relab_state, 'relab_finds', s.relab_finds, 'relab_looked_at', s.relab_looked_at, 'relab_pick', s.relab_pick,
           'relab_ticked_at', s.relab_ticked_at, 'lives', public.report_lives_in(s, (select public.report_suburb_lib())))   -- 071: the texts follow (this line no longer closes the list)
      -- 071: the sold-near-me texts: the request (suburb, state, mobile, checked, stopped and how), the call's mobile (second review: its own
      -- row, kind 'call'), and the 5 newest texts of both, newest first; null when neither was asked for
      || jsonb_build_object('texts', (select case when t.id is not null or c.id is not null then jsonb_build_object('suburb', t.suburb, 'suburbs', to_jsonb(t.suburbs), 'status', t.status, 'mobile', t.mobile,   -- 071
           'asked_at', t.asked_at, 'checked_at', t.checked_at, 'stopped_at', t.stopped_at, 'stop_how', t.stop_how, 'consent_at', t.consent_at, 'consent_words', t.consent_words,   -- 071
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
      order by s.created_at), '[]'::jsonb)   -- 071
    from public.report_signups s where s.lead_id = p_lead);
end $function$;

-- Waiting to open: also which way they came in, and when no first text of theirs has gone, why (first_text): owed (the day's texts were used
-- up, or the run ran out of time: the morning's run sends it), refused (by the texting company: the run tries again), gave_up (3 refusals)
-- or stopped (the number has stopped since, so none goes)
CREATE OR REPLACE FUNCTION public.agent_report_waiting()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'first_name', s.first_name, 'last_name', s.last_name, 'created_at', s.created_at,
      'last_sent_at', s.last_sent_at, 'via', s.via, 'way_in', s.way_in, 'tag', s.tag, 'goes_at', coalesce(s.last_sent_at, s.created_at) + interval '30 days',
      'first_text', case when s.email is null then (select case when bool_or(g.status <> 'failed') then null when bool_or(public.text_stopped(t.mobile_e164) or public.report_text_page_stopped(t.mobile_e164)) then 'stopped'   -- 078
          when count(*) filter (where g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') >= 3 then 'gave_up' when bool_or(g.status = 'failed' and coalesce(g.error, '') not like 'Not sent:%') then 'refused' else 'owed' end   -- 078
        from public.report_texts t left join public.text_log g on g.ref_kind = 'report_texts' and g.ref_id = t.id and g.purpose = 'report_first' where t.signup_id = s.id and t.kind = 'sold') end) order by s.created_at desc), '[]'::jsonb)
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

-- ═══════════════ privileges ═══════════════
revoke all on function public.report_signup_guard(text, text, text, boolean), public.report_names_check(text, text), public.report_tag_clean(text), public.report_text_pick(jsonb, text[]),
  public.report_texts_limit(), public.report_texts_used(interval), public.report_text_cap(interval), public.report_texts_mark(text), public.report_text_already(text[], text),
  public.report_text_first(uuid, uuid), public.report_signup_reach(public.report_signups, uuid), public.report_signup_wall(public.report_signups),
  public.report_signup_email(public.report_signups), public.report_email_ok(text), public.report_email_token(uuid, text), public.report_texts_shown(text, public.report_signups),
  public.report_call_open(public.report_signups), public.report_text_first_ok(text, interval), public.report_text_page_stopped(text), public.report_text_stop_mark(text, timestamptz), public.report_text_last_stop(text, timestamptz), public.report_texts_page(public.report_signups), public.report_email_proven(uuid, text), public.report_text_checked(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.report_public_text_signup(jsonb, text, boolean, text), public.report_texts_tell(), public.report_texts_refused(), public.report_public_text_email(text, text, text), public.report_public_report_kept(text, text, text) from public, anon, authenticated;
grant execute on function public.report_public_text_signup(jsonb, text, boolean, text), public.report_texts_tell(), public.report_texts_refused(), public.report_public_text_email(text, text, text), public.report_public_report_kept(text, text, text) to service_role;
revoke all on function public.agent_report_text_start(uuid, text) from public, anon;
grant execute on function public.agent_report_text_start(uuid, text) to authenticated;
