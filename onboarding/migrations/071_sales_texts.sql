-- 071: the Dunedin Sales Report's real names, no mobile on the form, and "Text me when a home sells near me"
-- (onboarding/SALES-TEXTS-PLAN.md). Tim, 21 December 2026: "build it" (9:08am), card "Sign-up and texts now, profile later" (9:09am);
-- 20 December 9:09pm (names of at least 2 letters each); 21 December 8:57am (no mobile on the form; the mobile is given and proven by
-- text); 9:03am "1 please" (the hook: a text each time a home sells near them). Written and tested on the local stand-in only
-- (tests/sales-texts-rollback.js, tests/sales-texts-standin.sql); NOT applied.
--
-- Additive. Nothing is dropped and no stored row changes:
--   offer_settings.texts_on   (new column, default false) the off switch. While false: the card is not shown, nothing is sent, the
--                             daily run does nothing (the replies are still read and a STOP is always honoured). Tim's "put it live"
--                             turns it on as a separate, recorded step (not this file).
--                             (third review) texts_replies_starved_at (new column): when the replies job last found the replies to
--                             our texts possibly buried among other replies on the MessageNet account (a full page of replies that are
--                             not ours, or 10 pages in one run). While it is set, no new text of any kind goes (the card is off, no call
--                             text, the daily run sends nothing, the shared sender refuses); replies are still read, and the first read
--                             that comes back clean clears it. texts_starved_told_at (new column): when Tim was last emailed about it
--                             (once a day at most).
--                             (fourth review) texts_replies_clean_at (new column): when the replies job last read the whole list of
--                             replies waiting (a clean read). While texts_on is on and there has been no clean read in the last 2 hours
--                             (the job reads every 15 minutes), or none at all yet (a fresh switch-on), texts are held as when starved:
--                             so a replies read that keeps failing holds them too, and a fresh switch-on reads replies before any
--                             text goes. texts_stale_told_at (new column): when Tim was last emailed that texts are paused because
--                             replies could not be read (once a day at most).
--   report_signups           mobile and mobile_norm may now be empty (the form no longer asks; an old cached page may still send one,
--                             checked as 068 checks it). The 2-letter rule (letters counted, not characters) as a trigger,
--                             report_signups_names_full, on a new sign-up and on an update that changes a name only (an old row
--                             with a one-letter name keeps working: opened, "more", a checked mobile, Tim's taps). One new check,
--                             NOT VALID (rows already there keep whatever they have): report_signups_mobile_pair (both or neither).
--   offer_hits                its kind check widened (as 068 widened it; nothing removed) with report_texts (a request on the card or
--                             a call request with a mobile, per sign-up), report_text_open (a code link opened, per network) and
--                             report_text_cap (the day's site cap of texts reached: Tim told once).
--   text_log                  (new) the Texting engine's one log (Shared engines register "Texting (TEXTS)", Records map "Texts
--                             sent"): every text queued, sent or failed, and every reply (status 'reply', with the words). The link
--                             code of a report text is kept only as its SHA-256 (code_hash). Row Level Security on: Tim (is_agent)
--                             reads; only the security-definer functions below and the service role write.
--   report_texts              (new) Records map "Sold-near-me text requests": at most one row of each kind a sign-up. kind 'sold': the
--                             card's request, with the report's suburb entry, the consent with its exact words and time, and how far
--                             the Sales library has been texted (seen_to). kind 'call' (second review): the mobile given with "Ask Tim
--                             to call me", with the words under its field; it is never a sold request and never turns one on. Each
--                             has the mobile as typed and in E.164, the state (waiting, checked, unchecked, stopped), when the number
--                             was checked, and when and how it was stopped. Row Level Security on: Tim reads; only the functions
--                             below write.
--   app_secrets               (052) one more row, report_texts_cron, made here by the database: the cron jobs' secret header. It is
--                             never in this file, the repository or a test.
--   cron                      report-texts-daily (21:00 UTC: 10am NZDT, 9am NZST) and report-texts-replies (every 15 minutes), each
--                             posting to the sales-report function with the secret header (x-texts-secret, read at run time by
--                             report_texts_secret(), as 052 and 056 read theirs). The replies job posts only once a text has gone.
--
-- New functions (all security definer, search_path public; nobody may call the helpers; the report_public_* ones, report_texts_*
-- and text_log_* the service role only, as 068's):
--   report_text_e164(t)            a NZ mobile (02x and 7 to 9 more digits, or +642...) in E.164 (+6421...), else null
--   report_text_gsm(t)             words made plain for SMS: macrons and curly quotes and dashes made plain, anything outside the GSM
--                                  basic set taken out (so a text is never sent as Unicode, which would halve its length)
--   report_text_code()             12 random URL-safe characters (9 random bytes), made per text; only its SHA-256 is kept
--   report_text_link(code)         https://packages.dunnerstunner.co.nz/sales-report/?s=<code>
--   report_texts_ask()             the card's words, and the consent words kept with a yes
--   report_text_entries(rows)      the report's suburb entries (Tim's areas that open as one, and every other suburb with a sale)
--   report_text_subs(entry)        the suburbs of an entry
--   report_text_sold(...)          the words of a "sold" text (one sale; two or more; none in the year), at most two SMS parts
--   report_text_queue(...)         a text put in the log as queued (with its code's SHA-256), for the door to send
--   report_texts_state(signup)     the card's state for their report: none, waiting, on, stopped (and unchecked)
--   report_text_proven(request)    a mobile just checked, written as 068 writes a mobile: onto the sign-up; onto a NEW person made by this
--                                  sign-up (lead_method), with the "Same person?" question when lead_possible_same finds someone (061);
--                                  otherwise only a line in the lead's words. Never onto anyone else's record. Takes Tim's rows nowait
--                                  (068's rule): if one is busy it raises lock_not_available and the caller tries again later.
--   report_public_texts(...)       the door's "texts" (the card: ask, change suburb, stop) and the mobile of "Ask Tim to call me"
--   report_public_text_open(...)   the door's "text_open": a code from a text, worked out to their report's own link (token)
--   report_texts_run()             the daily run: waiting over 7 days becomes unchecked; checked requests get the sales that reached the
--                                  library since their last text (one text a day at most)
--   report_text_stop_words(words)  (fourth review) the stop rule in one place: 'bare', 'stop' or null
--   report_texts_reply(...)        one reply read from MessageMedia, only one to a text of ours (its message id or our reference): logged
--                                  once; STOP and its kin stop that number for good
--   report_texts_reply_told(id)    the door's mark once Tim's email about a reply has gone
--   report_texts_secret()          the cron jobs' secret, for the door to check (service role only)
--   text_log_queue(p)              the shared sender's own log row, for a text sent from elsewhere (service role only); (fifth
--                                  review) refused while texting is switched off, as while held
--   text_log_result(id, ...)       the shared sender's answer for a row: sent (with the provider's id), failed (with why), or unknown (a
--                                  timeout: it may still arrive, so it is never sent again by itself)
--   report_texts_held()            (third review) the replies read last were starved and no read since has come back clean: no new text;
--                                  (fourth review) or texts_on is on and no clean read in the last 2 hours (or none yet)
--   report_texts_hold()            (fourth review) why texts are held: 'starved', 'stale' (no clean read lately), or null
--   report_texts_stale_tell()      (fourth review) held as stale: Tim's email handed over once a day (null when not held as stale)
--   report_texts_replies_state(s)  (third review) the replies job's state after a read: starved (held, and Tim's email handed over once a
--                                  day), clean (held lifted), or unsent (his email did not go: the next starved read tells him);
--                                  (fourth review) unread (a fault or a read cut short: neither clean nor starved; Tim's email handed over
--                                  once a day when texts are held as stale) and stale_unsent (that email did not go)
--   report_text_proven_by(signup, number)  (third review) that number proven by one of this sign-up's own text links (opened)
--   text_stopped(number)           (review) the number asked us to stop (a STOP reply, or Tim's stop): never texted again until Tim lifts it
--                                  by a database note
--   text_stop_number(number, ...)  (review) a number's stop: noted once in text_log, every request with it stopped
--   agent_report_text_stop(signup) (review) Tim's "Stop texts to this number" on the lead (is_agent; noted with who tapped it)
--   report_signups_names_full()    (review) the trigger of the 2-letter rule (a new sign-up, or a name changed)
--
-- Replaced from their LIVE bodies (read with pg_get_functiondef on live, 21 December 2026; the same md5 as the local stand-in's), with
-- every changed or added line marked 071:
--   report_public_signup   the 2-letter rule ("Please write your first and last name in full"); the mobile optional (checked as 068
--                          when one is sent)
--   report_public_report   its answer carries the card's state (texts)
--   agent_report_signups   each sign-up carries its texts (the request's state and the 5 newest texts) for Tim's lead page
--
-- Limits: 3 requests a sign-up a day (the card's asks and changes, and call requests with a mobile); 1 first text (or call text) per
-- number a day; 50 texts a day across the site (the first refusal of a day hands the door Tim's email, so he hears once, as 068's
-- sign-up cap); a code link: 60 opens a network an hour (a code that isn't live is counted as 068 counts a bad token). A waiting
-- request not checked within 7 days becomes unchecked and gets nothing more (a wrong number is texted once only). Ongoing texts go only
-- to checked requests. A code works for 30 days.
-- Unsolicited Electronic Messages Act 2007: the consent is kept with its exact words and time; every text names the sender; STOP is free
-- and honoured at once, even with the off switch on.
--
-- (fourth review) One lock order for every function here, so two of them never wait on each other:
--   1. the sign-up row (report_signups, for update)
--   2. the sign-up's advisory lock (report-texts:<sign-up id>)
--   3. the request rows (report_texts)
--   4. the log rows (text_log)
-- A function may skip a step but never go back to an earlier one. report_public_texts and report_public_text_open take the sign-up row
-- first (inserting a request row takes a key-share lock on the sign-up row, so it must already be held). text_log_result takes the
-- request row before the text's log row. report_text_proven takes the sign-up and request rows (and Tim's rows) without waiting: it
-- raises lock_not_available and its caller tries again (report_public_text_open a few times, the daily run on its next run). The daily
-- run never waits for a row at all: its updates take only rows nobody holds (skip locked; the rest wait for the next run), and each
-- proven write is its own step that is skipped when busy. Two things are outside the order and never wait on anyone in it: the site's
-- texts cap (an advisory lock taken last and held only to count) and a number's stop (text_stop_number: its own advisory lock, then the
-- request rows with that number; the reply that leads to it holds only its own new log row and a key-share lock on the text it
-- answers, which an opened link's no-key update never waits for).

-- ═══════════════ the off switch ═══════════════
alter table public.offer_settings add column texts_on boolean not null default false;
-- (third review) the replies job found ours possibly buried (starved): no new text until a read comes back clean; Tim told once a day
alter table public.offer_settings add column texts_replies_starved_at timestamptz, add column texts_starved_told_at timestamptz;
-- (fourth review) the last clean read of the replies (none yet: a fresh switch-on is held until the first one), and when Tim was last told
-- that texts are paused because replies could not be read
alter table public.offer_settings add column texts_replies_clean_at timestamptz, add column texts_stale_told_at timestamptz;

-- ═══════════════ the sign-ups: real names, the mobile optional ═══════════════
alter table public.report_signups alter column mobile drop not null, alter column mobile_norm drop not null;
-- (review) the 2-letter rule as a trigger, not a check: a NOT VALID check still fires on every later update of an old row (live has an
-- opened sign-up with a one-letter name, and opening its report, "more" and Tim's own taps update it). The trigger looks only at a new
-- sign-up and at an update that changes a name, so an old row keeps working as it is.
create function public.report_signups_names_full() returns trigger language plpgsql set search_path = public as $$
begin
  if (tg_op = 'INSERT' or new.first_name is distinct from old.first_name or new.last_name is distinct from old.last_name)
     and (length(regexp_replace(coalesce(new.first_name, ''), '[^[:alpha:]]', '', 'g')) < 2 or length(regexp_replace(coalesce(new.last_name, ''), '[^[:alpha:]]', '', 'g')) < 2) then
    raise exception 'Please write your first and last name in full' using errcode = 'check_violation';
  end if;
  return new;
end $$;
create trigger report_signups_names_full before insert or update of first_name, last_name on public.report_signups for each row execute function public.report_signups_names_full();
alter table public.report_signups add constraint report_signups_mobile_pair check ((mobile is null) = (mobile_norm is null)) not valid;

-- ═══════════════ a widened check (nothing removed) ═══════════════
alter table public.offer_hits drop constraint offer_hits_kind_check;
alter table public.offer_hits add constraint offer_hits_kind_check check (kind = any (array['info', 'bad', 'submit', 'ai', 'sign_code', 'sign_try', 'sign_change',
  'report_info', 'report_signup', 'report_send', 'report_spam', 'report_bad', 'report_view', 'report_photos', 'report_more', 'report_cap', 'report_wide',
  'report_texts', 'report_text_open', 'report_text_cap']));

-- ═══════════════ the Texting engine's log ═══════════════
create table public.text_log (
  id uuid primary key default gen_random_uuid(),
  to_norm text check (to_norm ~ '^\+?[0-9]{3,20}$'),   -- the number texted (E.164), or the number a reply came from (none: a reply with no number)
  body text not null check (length(body) <= 1600),               -- the words sent (a link's code masked: ?s=…), the reply's words, or a note's
  purpose text not null check (purpose ~ '^[a-z_]{1,40}$'),      -- report_first, report_sold, report_call, reply, stop, stop_lifted, ...
  ref_kind text check (ref_kind ~ '^[a-z_]{1,40}$'),             -- what it is about (report_texts)
  ref_id uuid,
  provider_id text check (length(provider_id) <= 100),           -- MessageMedia's message id, or its reply id
  -- unknown: no answer from MessageMedia in time (it may still arrive), so it is never sent again by itself; note: a number's stop, or its lift
  status text not null default 'queued' check (status in ('queued', 'sent', 'failed', 'unknown', 'reply', 'note')),
  error text check (length(error) <= 300),
  code_hash text unique check (code_hash ~ '^[0-9a-f]{64}$'),    -- a report text's link code, as its SHA-256 only
  reply_to uuid references public.text_log(id),                  -- a reply: the text of ours it answers
  opened_at timestamptz,                                         -- (third review) a report text's link opened and its number checked: proof kept for good
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  check ((status = 'sent') = (sent_at is not null)),
  check (to_norm is not null or status = 'reply'),
  check (status <> 'note' or (purpose in ('stop', 'stop_lifted') and to_norm ~ '^\+642[0-9]{7,9}$'))
);
create unique index text_log_reply on public.text_log (provider_id) where status = 'reply';
create index text_log_ref on public.text_log (ref_kind, ref_id, created_at desc);
create index text_log_to on public.text_log (to_norm, created_at desc);
create index text_log_at on public.text_log (created_at);
create index text_log_provider on public.text_log (provider_id) where status <> 'reply';   -- a reply's original message, found by its id
alter table public.text_log enable row level security;
create policy text_log_agent_read on public.text_log for select to authenticated using (public.is_agent());
revoke all on public.text_log from anon;
revoke insert, update, delete, truncate, trigger, references on public.text_log from authenticated;

-- ═══════════════ the sold-near-me requests ═══════════════
-- (second review) two kinds, one row each a sign-up at most: 'sold', the sold-near-me request from the card; 'call', the mobile given with
-- "Ask Tim to call me". They are kept entirely apart: the call's number, its text, its code and its check never make, revive, move or
-- turn on a sold request, and opening a call text's link checks the mobile for Tim only.
create table public.report_texts (
  id uuid primary key default gen_random_uuid(),
  signup_id uuid not null references public.report_signups(id) on delete cascade,
  kind text not null default 'sold' check (kind in ('sold', 'call')),
  suburb text check (length(suburb) between 1 and 60),   -- a sold request: the report's entry (a suburb, or an area that opens as one); a call: none
  mobile text not null check (length(mobile) between 9 and 20),           -- as typed
  mobile_e164 text not null check (mobile_e164 ~ '^\+642[0-9]{7,9}$'),    -- a NZ mobile
  status text not null check (status in ('waiting', 'checked', 'unchecked', 'stopped')),
  consent_words text check (length(consent_words) <= 400),   -- the exact words under the button, kept with the yes
  consent_at timestamptz,
  asked_at timestamptz not null default now(),   -- when this number was given (a new number starts again)
  checked_at timestamptz,                        -- the number proven: a code link from a text to it opened
  proven_at timestamptz,                         -- the proven number written as 068 writes a mobile (report_text_proven)
  stopped_at timestamptz,
  stop_how text check (stop_how in ('reply', 'page', 'tim')),   -- a STOP reply, their own stop on the card, or Tim's stop on the lead
  seen_to timestamptz not null default now(),    -- sales that reached the Sales library up to here are texted, or were there before
  pending_to timestamptz,                        -- a text on its way covers the library up to here
  last_text_at timestamptz,
  call_words text check (length(call_words) <= 400),   -- a call: the words under its mobile field, kept with the call
  call_words_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (signup_id, kind),
  check ((kind = 'sold') = (suburb is not null)),
  check ((suburb is null) = (consent_at is null) and (consent_at is null) = (consent_words is null)),
  check ((call_words is null) = (call_words_at is null) and (kind = 'call' or call_words is null)),
  check ((status = 'stopped') = (stopped_at is not null) and (stopped_at is null) = (stop_how is null)),
  check (status <> 'checked' or checked_at is not null)
);
create index report_texts_mobile on public.report_texts (mobile_e164);
create trigger touch_report_texts before update on public.report_texts for each row execute function public.touch_updated();
alter table public.report_texts enable row level security;
create policy report_texts_agent_read on public.report_texts for select to authenticated using (public.is_agent());
revoke all on public.report_texts from anon;
revoke insert, update, delete, truncate, trigger, references on public.report_texts from authenticated;

-- ═══════════════ helpers (nobody may call them directly) ═══════════════
create function public.report_text_e164(t text) returns text language sql immutable set search_path = public as $$
  select case when d ~ '^02[0-9]{7,9}$' then '+64' || substr(d, 2) when d ~ '^\+642[0-9]{7,9}$' then d end
    from (select case when coalesce(t, '') ~ '^[0-9 +().-]{1,20}$' then regexp_replace(t, '[ ().-]', '', 'g') else '' end d) x
$$;
-- GSM basic characters only: macrons, curly quotes and dashes made plain; anything else outside the basic set taken out
create function public.report_text_gsm(t text) returns text language sql immutable set search_path = public as $$
  select btrim(regexp_replace(regexp_replace(
    translate(coalesce(t, ''), E'\u0101\u0113\u012B\u014D\u016B\u0100\u0112\u012A\u014C\u016A\u2018\u2019\u02BC\u201C\u201D\u2010\u2011\u2013\u2014\u00A0',
      'aeiouAEIOU''''''""---- '),
    '[^A-Za-z0-9 .,:;''!?()&%+/#@$"*=<>_-]', '', 'g'), ' {2,}', ' ', 'g'))
$$;
create function public.report_text_code() returns text language sql volatile set search_path = public as $$
  select translate(encode(extensions.gen_random_bytes(9), 'base64'), '+/', '-_')
$$;
create function public.report_text_link(p_code text) returns text language sql immutable set search_path = public as $$
  select 'https://packages.dunnerstunner.co.nz/sales-report/?s=' || p_code
$$;
-- the card's words (the page shows them exactly), and the consent words kept with a yes
create function public.report_texts_ask() returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object('heading', 'Know the moment a home sells near you', 'line', 'A short text each time a home in your suburb sells, with the price.',
    'button', 'Text me when a home sells',
    'words', 'By tapping, you agree to texts from Tim McGuire, McGuire Real Estate about home sales in that suburb. Reply STOP to end, free.',
    'call_words', 'We''ll text you to confirm. Reply STOP to end.')   -- (review) under the mobile field of "Ask Tim to call me", kept with the call
$$;
-- the report's suburb entries, as the page makes them: each of Tim's areas that open as one (with a sale in the rows), then every other
-- suburb with a sale
create function public.report_text_entries(p_rows jsonb) returns text[] language sql stable security definer set search_path = public as $$
  with subs as (select distinct e->>2 s from jsonb_array_elements(coalesce(p_rows, '[]'::jsonb)) e),
       g as (select x->>'name' nm, array(select jsonb_array_elements_text(x->'suburbs')) ss from jsonb_array_elements(public.report_groups()) x)
  select coalesce(array_agg(n order by n), '{}') from (
    select g.nm n from g where exists (select 1 from subs where subs.s = any (g.ss))
    union select subs.s from subs where not exists (select 1 from g where subs.s = any (g.ss))) q
$$;
create function public.report_text_subs(p_entry text) returns text[] language sql stable security definer set search_path = public as $$
  select coalesce((select array(select jsonb_array_elements_text(x->'suburbs')) from jsonb_array_elements(public.report_groups()) x where x->>'name' = p_entry limit 1), array[p_entry])
$$;
-- the words of a "sold" text: p_sales are report rows ([id, address, suburb, date, price, bedrooms, floor, land, days, photos]), newest
-- first. One: "Just sold in <entry>: <address>, $612,000, 24 days on the market." (the first text, when its sale is over 30 days old:
-- "Latest sale in <entry>: ..., sold 3 Dec."). Two or more: "3 more sales in <entry>: <address> $520,000; <address> $645,000 and 1 more."
-- None (the first text only): "No home has sold in <entry> in the past year. We'll text you when one does." Then the link and the
-- sender. At most two SMS parts (306 GSM characters): an address is cut at 40 characters, and fewer are named when it is still longer.
create function public.report_text_sold(p_entry text, p_sales jsonb, p_link text, p_first boolean) returns text language plpgsql stable set search_path = public as $$
declare n int := jsonb_array_length(coalesce(p_sales, '[]'::jsonb)); grp boolean := cardinality(public.report_text_subs(p_entry)) > 1;
  tail text := ' Details: ' || p_link || ' Tim McGuire, McGuire Real Estate. Reply STOP to end.'; en text := left(public.report_text_gsm(p_entry), 60);
  e jsonb; ad text; pr text; t text; k int;
begin
  if n = 0 then
    return 'No home has sold in ' || en || ' in the past year. We''ll text you when one does.' || tail;
  end if;
  if n = 1 then
    e := p_sales->0;
    ad := left(public.report_text_gsm(e->>1 || case when grp then ', ' || (e->>2) else '' end), 40);
    pr := to_char((e->>4)::numeric, 'FM$999,999,999');
    if p_first and (e->>3)::date < (now() at time zone 'Pacific/Auckland')::date - 30 then
      return 'Latest sale in ' || en || ': ' || ad || ', ' || pr || case when e->>8 is not null then ', ' || (e->>8) || case when (e->>8) = '1' then ' day' else ' days' end || ' on the market' else '' end
        || ', sold ' || to_char((e->>3)::date, 'FMDD Mon') || '.' || tail;
    end if;
    return 'Just sold in ' || en || ': ' || ad || ', ' || pr || case when e->>8 is not null then ', ' || (e->>8) || case when (e->>8) = '1' then ' day' else ' days' end || ' on the market' else '' end || '.' || tail;
  end if;
  for k in reverse 2 .. 0 loop
    t := n || ' more sales in ' || en || case when k = 0 then '.' else ': ' end;
    for i in 0 .. k - 1 loop
      e := p_sales->i;
      t := t || case when i > 0 then '; ' else '' end || left(public.report_text_gsm(e->>1 || case when grp then ', ' || (e->>2) else '' end), 40) || ' ' || to_char((e->>4)::numeric, 'FM$999,999,999');
    end loop;
    if k > 0 then t := t || case when n > k then ' and ' || (n - k) || ' more.' else '.' end; end if;
    if length(t || tail) <= 306 or k = 0 then return t || tail; end if;
  end loop;
  return t || tail;
end $$;
-- a text put in the log (queued), with its code's SHA-256, for the door to send; the request's library mark waits on it (pending_to).
-- (review) The log keeps the words with the link's code masked (?s=…): the real code goes only to the door, to send; Tim's lead page
-- shows the log, and a code there would open the person's report.
create function public.report_text_queue(p_req uuid, p_to text, p_body text, p_purpose text, p_code text, p_cut timestamptz) returns jsonb language plpgsql security definer set search_path = public as $$
declare lid uuid;
begin
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id, code_hash)
  values (p_to, replace(p_body, '?s=' || p_code, '?s=…'), p_purpose, 'report_texts', p_req, encode(extensions.digest(p_code, 'sha256'), 'hex')) returning id into lid;
  if p_cut is not null then update public.report_texts set pending_to = p_cut where id = p_req; end if;
  return jsonb_build_object('log_id', lid, 'to', p_to, 'body', p_body);
end $$;
-- the day's texts across the site (queued or sent; never replies or failures) and the site's cap: 50 a day. The first refusal of a day
-- hands back Tim's email so he hears once (a report_text_cap mark, as 068's sign-up cap).
create function public.report_text_cap() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.text_log where created_at > now() - interval '1 day' and status in ('queued', 'sent', 'unknown')) < 50 then return null; end if;
  perform pg_advisory_xact_lock(hashtext('report-text-cap'));
  if public.offer_hit_count('report_text_cap', null, null, interval '1 day') = 0 then
    perform public.report_hit('report_text_cap', 'site');
    return jsonb_build_object('tell_tim', true, 'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id));
  end if;
  return jsonb_build_object('tell_tim', false);
end $$;
-- (review) a number that asked to stop: a STOP reply (or its kin) from it, or Tim's "Stop texts to this number" on the lead. It is
-- never texted again from any sign-up (no first text, call text or daily text) until it is lifted, and only Tim lifts it: by a database
-- note on his say-so, a row written by hand, for example
--   insert into public.text_log (to_norm, body, purpose, status) values ('+6421...', 'Lifted on Tim''s say-so, <date>: <why>', 'stop_lifted', 'note');
-- The newest stop or lift for the number decides (a stop wins a tie).
create function public.text_stopped(p_to text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select g.purpose = 'stop' from public.text_log g where g.to_norm = p_to and g.status = 'note' and g.purpose in ('stop', 'stop_lifted')
    order by g.created_at desc, (g.purpose = 'stop') desc limit 1), false)
$$;
-- a number's stop: noted once (a 'stop' note with why: p_words), and every request with that number stopped at once (p_how: reply or
-- tim). Answers how many requests it stopped.
create function public.text_stop_number(p_to text, p_how text, p_words text) returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if coalesce(p_to, '') !~ '^\+642[0-9]{7,9}$' then return 0; end if;
  perform pg_advisory_xact_lock(hashtext('text-stop:' || p_to));
  if not public.text_stopped(p_to) then
    insert into public.text_log (to_norm, body, purpose, status) values (p_to, left(coalesce(p_words, 'Stopped'), 1600), 'stop', 'note');
  end if;
  update public.report_texts set status = 'stopped', stopped_at = now(), stop_how = p_how, pending_to = null where mobile_e164 = p_to and status <> 'stopped';
  get diagnostics n = row_count;
  return n;
end $$;
-- (third review) held: the replies read last were starved (ours may be buried among other replies on the MessageNet account, so a STOP
-- may be missed) and no read since has come back clean. While held, no new text of any kind goes; replies are still read.
-- (fourth review) Why: 'starved'; or 'stale', texting on (texts_on) and no clean read of the replies in the last 2 hours (the job reads
-- every 15 minutes), or none yet (a fresh switch-on is held until the first clean read). A read that keeps failing so holds texts too.
create function public.report_texts_hold() returns text language sql stable security definer set search_path = public as $$
  select (select case when texts_replies_starved_at is not null then 'starved'
      when texts_on and (texts_replies_clean_at is null or texts_replies_clean_at < now() - interval '2 hours') then 'stale' end
    from public.offer_settings limit 1)
$$;
create function public.report_texts_held() returns boolean language sql stable security definer set search_path = public as $$
  select public.report_texts_hold() is not null
$$;
-- (fourth review) held as stale (replies could not be read lately): Tim's email handed over once a day (the mark taken under the settings
-- row's lock, so two calls never both tell him), with when the replies were last read cleanly (since: null when never). Null when texts
-- are not held as stale (starved has its own email).
create function public.report_texts_stale_tell() returns jsonb language plpgsql security definer set search_path = public as $$
declare told timestamptz; at_ timestamptz;
begin
  if public.report_texts_hold() is distinct from 'stale' then return null; end if;
  update public.offer_settings set texts_stale_told_at = now() where texts_stale_told_at is null or texts_stale_told_at < now() - interval '1 day'
    returning texts_stale_told_at, texts_replies_clean_at into told, at_;
  if told is null then return jsonb_build_object('tell_tim', false); end if;
  return jsonb_build_object('tell_tim', true, 'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id),
    'since', case when at_ is not null then to_char(at_ at time zone 'Pacific/Auckland', 'FMHH12:MI') || lower(to_char(at_ at time zone 'Pacific/Auckland', 'AM'))
      || ' on ' || to_char(at_ at time zone 'Pacific/Auckland', 'FMDD Mon') end);
end $$;
-- (third review) the replies job's state after a read, from the door: 'starved' holds every new text and hands over Tim's email once a day
-- (the mark is taken under the settings row's lock, so two runs never both tell him); 'clean' (the whole list of replies waiting was read)
-- lifts the hold; 'unsent' (his email did not go) clears the day's mark, so the next starved read tells him.
-- (fourth review) 'clean' also keeps when (texts_replies_clean_at), which lifts a stale hold. 'unread' (a page could not be read, or
-- the read was cut short by its time): neither clean nor starved, nothing moves; when texts are held as stale, Tim's email is handed
-- over once a day (stale). 'stale_unsent' (that email did not go) clears its day's mark.
create function public.report_texts_replies_state(p_state text) returns jsonb language plpgsql security definer set search_path = public as $$
declare told timestamptz; st jsonb;
begin
  if p_state = 'clean' then
    update public.offer_settings set texts_replies_starved_at = null, texts_replies_clean_at = now();   -- (fourth review) clean_at
    return jsonb_build_object('ok', true, 'held', public.report_texts_held());
  elsif p_state = 'unread' then   -- (fourth review)
    st := public.report_texts_stale_tell();
    return jsonb_build_object('ok', true, 'held', public.report_texts_held(), 'hold', public.report_texts_hold()) || case when st is not null then jsonb_build_object('stale', st) else '{}'::jsonb end;
  elsif p_state = 'stale_unsent' then   -- (fourth review)
    update public.offer_settings set texts_stale_told_at = null where texts_stale_told_at > now() - interval '10 minutes';
    return jsonb_build_object('ok', true, 'held', public.report_texts_held());
  elsif p_state = 'starved' then
    update public.offer_settings set texts_replies_starved_at = coalesce(texts_replies_starved_at, now());
    update public.offer_settings set texts_starved_told_at = now() where texts_starved_told_at is null or texts_starved_told_at < now() - interval '1 day'
      returning texts_starved_told_at into told;
    if told is null then return jsonb_build_object('ok', true, 'held', true, 'tell_tim', false); end if;
    return jsonb_build_object('ok', true, 'held', true, 'tell_tim', true, 'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id));
  elsif p_state = 'unsent' then
    update public.offer_settings set texts_starved_told_at = null where texts_starved_told_at > now() - interval '10 minutes';
    return jsonb_build_object('ok', true, 'held', public.report_texts_held());
  end if;
  raise exception 'Not a replies state';
end $$;
-- (third review) a number this sign-up has proven: the link of one of its own texts to that number was opened (text_log.opened_at, kept
-- for good, whatever the request holds now), or one of its requests holds that number checked
create function public.report_text_proven_by(p_signup uuid, p_to text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.report_texts x where x.signup_id = p_signup and x.mobile_e164 = p_to and x.checked_at is not null)
      or exists (select 1 from public.text_log g join public.report_texts o on o.id = g.ref_id where g.ref_kind = 'report_texts' and o.signup_id = p_signup
                   and g.to_norm = p_to and g.opened_at is not null)
$$;

-- the card's state on their report (the sold request only): none (not asked; unchecked says a number went unanswered), waiting, on,
-- stopped. on: texts_on (the door also needs the texting secrets before it shows the card). mobile: as they typed it (their own report
-- only). checked: the request's mobile is proven. number_stopped: that number asked us to stop (text_stopped). (second review) texted: a
-- first text that did not fail (queued, sent, or unknown: it may have gone) has gone to the request's number; false after a failed first
-- text, so the page offers the form again. call_mobile and call_checked: for "Ask Tim to call me", a number of theirs proven by any of
-- their text links (then no field is shown), else the number they gave last (filled in, not checked). (third review) on is false while
-- texts are held (report_texts_held), as when the switch is off.
create function public.report_texts_state(p_signup uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('on', coalesce((select texts_on from public.offer_settings limit 1), false) and not public.report_texts_held(), 'ask', public.report_texts_ask(),
    'state', case when r.id is null then 'none' when r.status = 'stopped' then 'stopped' when r.status = 'unchecked' then 'none'
      when r.status = 'checked' then 'on' else 'waiting' end,
    'unchecked', coalesce(r.status = 'unchecked', false), 'suburb', r.suburb, 'mobile', coalesce(r.mobile, c.mobile, s.mobile), 'checked', coalesce(r.checked_at is not null and r.status <> 'stopped', false),
    'texted', coalesce((select true from public.text_log g where g.ref_kind = 'report_texts' and g.ref_id = r.id and g.to_norm = r.mobile_e164 and g.purpose = 'report_first'
      and g.status <> 'failed' limit 1), false),
    'number_stopped', coalesce(public.text_stopped(r.mobile_e164), false),   -- (review) their number asked us to stop (a STOP reply, or Tim)
    'call_mobile', coalesce((select x.mobile from public.report_texts x where x.signup_id = s.id and x.checked_at is not null order by x.checked_at desc limit 1), c.mobile, r.mobile, s.mobile),
    'call_checked', exists (select 1 from public.report_texts x where x.signup_id = s.id and x.checked_at is not null))
    from public.report_signups s left join public.report_texts r on r.signup_id = s.id and r.kind = 'sold' left join public.report_texts c on c.signup_id = s.id and c.kind = 'call'
   where s.id = p_signup
$$;

-- a mobile just checked (a code link from a text to it opened), written by 068's own rule for a mobile, now proven: onto the sign-up
-- (mobile, mobile_norm); onto a NEW person made by this sign-up (their record was made after the sign-up, is not archived, and is the
-- lead's person as matched new), with lead_method, and the "Same person?" question on the lead when lead_possible_same finds someone
-- (061) and the lead has none waiting; otherwise only a line in the lead's own words ("Gave and checked the mobile ... by text."),
-- unless their record already has that number. Never written onto someone else's record. 068's lock rule: the sign-up row, then every
-- row of Tim's it changes taken without waiting; if one is held this raises lock_not_available (the caller lets go and tries again).
-- (third review) A different mobile from the old form, not proven by one of their own text links, is never lost: it goes into the lead's
-- words first; with no lead or person to keep it (or the line could not be written), the sign-up keeps the old form's mobile as it is
-- and the checked one stays on the request only.
-- (fourth review) The sign-up row and the request row are taken without waiting too (the lock order at the top of this file), so the
-- daily run, which holds request rows, never waits here for a sign-up an opened link holds. The "Earlier mobile" line goes in only whole:
-- when it would not fit in the lead's words (4000 characters), the sign-up keeps the old form's mobile.
create function public.report_text_proven(p_req uuid) returns boolean language plpgsql security definer set search_path = public as $$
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
  if not keep_old then update public.report_signups set mobile = r.mobile, mobile_norm = mn where id = s.id; end if;
  update public.report_texts set proven_at = now() where id = r.id;
  return true;
end $$;

-- ═══════════════ the door (service role only: the sales-report edge function) ═══════════════
-- texts: the card on their report, with their own link (token), and the mobile of "Ask Tim to call me".
--   {suburb, mobile}   ask, or change the suburb or the number (the sold request). A first text is owed when there was no request, the
--                      number is new, or the request was stopped or unchecked; a change of suburb alone sends nothing. Same number already
--                      checked: on at once. (second review) A request never sends a second first text to a number it has already texted
--                      (on any day, whatever happened between: A, then B, then A again): it takes the number back with no text and answers
--                      already_texted (the page says "We've already texted that number. Tap the link in that text to turn it on.").
--                      (third review) Only while that text's link still works: once every earlier first text from this request to the
--                      number is over 30 days old (its link expired) and none was opened, one new first text may go (the rule then holds
--                      again for 30 days from it). A number this sign-up has already proven (any of its text links opened,
--                      report_text_proven_by) is on at once with no text, whatever happened between.
--   {stop: 'true'}    their own stop on the card: the sold request stopped now (always taken, even with the off switch on)
--   {call: 'true', mobile}   "Ask Tim to call me". (second review) Kept entirely apart from the sold request: the call's own row (kind
--                      'call'), its own text, code and check. It never makes, revives, moves or turns on a sold request; opening its
--                      link checks the mobile for Tim only. With no mobile, or a mobile of theirs already proven by any of their text
--                      links: {mobile, checked true}, nothing sent. Otherwise the mobile kept (with the words under its field, call_words,
--                      when texts are on), and one text ("Thanks <first name>. Tim McGuire, McGuire Real Estate, will call you on this
--                      number soon. Your report: <link> Reply STOP to end.") when texts are on and the limits allow; never refused for the
--                      limits (the call goes either way, with no text). (review) A call with a mobile counts toward the sign-up's 3 a day,
--                      and over it no text goes; (second review) a sign-up never sends a call text to a number it has already texted (a
--                      first or call text, any day); a number that asked to stop is never texted. Answers {mobile, checked} for Tim's
--                      email; checked is null for a mobile given on the old form (no row), so the email says nothing about checking.
--                      (third review) ready: 'false' from the door when its texting secrets are missing: no text, and the words under
--                      the field (call_words) are kept with the call only when its text is queued (and let go again if it fails).
-- (third review) While texts are held (report_texts_held: replies may be missed), it is as with the switch off: no text of any kind.
-- Answers {ok, texts (the card's state), send: {log_id, to, body} | null, already_texted} | {ok false, reason off | too_many_texts |
-- texted_today | number_stopped (that number asked us to stop) | busy_texts (with tell_tim and tim_email the first time in a day) | closed}.
create function public.report_public_texts(p_token text, p_net text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.report_signups; r public.report_texts; c public.report_texts; e164 text; mo text; ent text; on_ boolean; rows_ jsonb; code text; body text; snd jsonb; cap jsonb;
  newnum boolean; owed boolean; again boolean; first_ boolean; sales jsonb; fname text; w jsonb := public.report_texts_ask(); nhits int; pv text;
  proven boolean; recent boolean;   -- (third review)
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
  ent := btrim(coalesce(p->>'suburb', ''));
  if ent = '' or not (ent = any (public.report_text_entries(rows_))) then raise exception 'Please choose a suburb from the list'; end if;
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
    insert into public.report_texts (signup_id, kind, suburb, mobile, mobile_e164, status, checked_at, consent_words, consent_at, seen_to)
    values (s.id, 'sold', ent, mo, e164, case when proven then 'checked' else 'waiting' end, case when proven then now() end, w->>'words', now(), now()) returning * into r;   -- (third review) proven
  elsif newnum then
    update public.report_texts set suburb = ent, mobile = mo, mobile_e164 = e164, status = case when proven then 'checked' else 'waiting' end, asked_at = now(),   -- (third review) proven
      checked_at = case when proven then now() end, proven_at = null,   -- (third review) proven
      stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(), seen_to = now(), pending_to = null where id = r.id returning * into r;
  elsif owed then
    -- the same number again: on at once when it is already checked (third review: or proven by any of their links), else waiting for this
    -- (or, already texted, the earlier) text's link
    update public.report_texts set suburb = ent, status = case when proven then 'checked' else 'waiting' end,   -- (third review) proven
      checked_at = case when proven then coalesce(checked_at, now()) end, proven_at = case when proven then proven_at end,   -- (third review)
      asked_at = case when proven then asked_at else now() end, stopped_at = null, stop_how = null, consent_words = w->>'words', consent_at = now(),
      seen_to = now(), pending_to = null where id = r.id returning * into r;
  else
    update public.report_texts set suburb = ent where id = r.id returning * into r;   -- a new suburb only: no new first text
  end if;
  if first_ then
    -- the first text: the latest sale in that suburb from the report's own rows
    select coalesce(jsonb_agg(e order by (e->>3) desc, e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e where e->>2 = any (public.report_text_subs(ent)) order by (e->>3) desc, e->>1 limit 1) q;
    code := public.report_text_code();
    snd := public.report_text_queue(r.id, e164, public.report_text_sold(ent, sales, public.report_text_link(code), true), 'report_first', code, null);
  end if;
  return jsonb_build_object('ok', true, 'texts', public.report_texts_state(s.id), 'send', snd, 'already_texted', again and r.status = 'waiting');
end $$;

-- text_open: a code from a text (?s=<code>), worked out to their report's own link. The code is live for 30 days, on a text that was
-- not a failure. The first open from the number the request now has checks it (waiting or unchecked becomes checked) and writes the
-- proven mobile (report_text_proven, tried again by the daily run when Tim's rows are busy). A code that isn't live is counted per
-- network (as 068 counts a token that isn't live) and answers closed. (review) A code is live only while its text's number is still the
-- request's number, the request is not stopped and the number has not asked us to stop: otherwise it is like an expired code (no token,
-- and nothing checked). (second review) It checks only the row its text belongs to: a call text's link checks the call's mobile for Tim
-- and never turns on (or touches) the sold request; a sold text's link checks the sold request.
create function public.report_public_text_open(p_code text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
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
  return jsonb_build_object('ok', true, 'token', public.report_token(s.id));
end $$;

-- the daily run (cron, through the door with the secret header). Off: nothing. (third review) Held (report_texts_held): the checks below
-- are kept up, and no text is sent. On: a waiting request not checked within 7 days becomes
-- unchecked; a checked mobile whose writes were busy is written now (one try each, never waiting); then each checked request with a
-- suburb gets the sales in its suburb that reached the Sales library since its last text (by the library row's created time) and are
-- in the report's rows: none, nothing sent; one, the one-sale words; two or more, "N more sales". At most one text a request a day,
-- and 50 a day across the site (Tim told once). (review) A text still queued after an hour (no answer came) is marked unknown: it may
-- have gone, so it is never sent again by itself, and its request's library mark moves on as if it went. A number that asked us to stop
-- gets nothing. One daily text a number a day: a second request with that number waits for another day (with the same suburb, its sales
-- were in the first one's text, so its mark moves on); the request texted longest ago goes first.
create function public.report_texts_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.report_texts; rows_ jsonb; built timestamptz; sales jsonb; code text; out jsonb := '[]'::jsonb; cap jsonb; tell jsonb; nproven int := 0; nunchecked int;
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
    if exists (select 1 from public.text_log g join public.report_texts o on o.id = g.ref_id where g.ref_kind = 'report_texts' and g.to_norm = r.mobile_e164
                 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours' and o.suburb = r.suburb and o.id <> r.id) then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;   -- the same suburb's sales went to this number today
      continue;
    end if;
    if exists (select 1 from public.text_log g where g.to_norm = r.mobile_e164 and g.purpose = 'report_sold' and g.status <> 'failed' and g.created_at > now() - interval '20 hours') then continue; end if;
    select coalesce(jsonb_agg(q.e order by (q.e->>3) desc, q.e->>1), '[]'::jsonb) into sales from (
      select e from jsonb_array_elements(coalesce(rows_, '[]'::jsonb)) e join public.market_sales m on m.id = (e->>0)::uuid
       where e->>2 = any (public.report_text_subs(r.suburb)) and m.created_at > r.seen_to and m.created_at <= built) q;
    if jsonb_array_length(sales) = 0 then
      update public.report_texts set seen_to = greatest(seen_to, built) where id = r.id;
      continue;
    end if;
    cap := public.report_text_cap();
    if cap is not null then tell := cap; exit; end if;
    code := public.report_text_code();
    out := out || public.report_text_queue(r.id, r.mobile_e164, public.report_text_sold(r.suburb, sales, public.report_text_link(code), false), 'report_sold', code, built);
  end loop;
  return jsonb_build_object('on', true, 'texts', out, 'unchecked', nunchecked, 'proven', nproven) || coalesce(tell, '{}'::jsonb);
end $$;

-- (fourth review) the stop rule in one place: 'bare' (the reply, trimmed, lower-cased and with any punctuation at its end taken off, is
-- exactly stop, stop all, unsubscribe, end, cancel, quit or opt out, optout, opt-out), 'stop' (the whole word stop or unsubscribe in 40
-- characters or fewer, or "stop texting", "stop sending" or "no more texts"), else null
create function public.report_text_stop_words(p_words text) returns text language plpgsql immutable set search_path = public as $$
declare lw text := lower(btrim(regexp_replace(coalesce(p_words, ''), '\s+', ' ', 'g'))); lt text;
begin
  lt := btrim(regexp_replace(lw, '[[:punct:][:space:]]+$', ''));
  if lt in ('stop', 'stop all', 'unsubscribe', 'end', 'cancel', 'quit', 'opt out', 'optout', 'opt-out') then return 'bare'; end if;
  if (length(lw) <= 40 and lw ~ '\m(stop|unsubscribe)\M') or lw ~ '(stop texting|stop sending|no more texts)' then return 'stop'; end if;
  return null;
end $$;
-- one reply read from MessageMedia. (review) Only a reply to a text of ours is taken: its original message id (p_message, MessageMedia's
-- message_id) is a text we sent (text_log.provider_id), or the reference we gave it (p_ref, our log row's id, in the message's metadata)
-- is ours. Any other reply on Tim's account (his own web-to-text, LockedOn) is left untouched: {ours: false}, nothing logged, and the
-- door does not confirm it. Logged once (by its reply id), with the text it answers (reply_to). The number: the sender's when it is a
-- number, else the number we texted; none at all is logged with no number (never refused) and Tim is told. (second review) A stop:
-- the reply, trimmed, lower-cased and with any punctuation at its end taken off, is exactly stop, stop all, unsubscribe, end, cancel,
-- quit or opt out (optout, opt-out); or it holds the whole word "stop" or "unsubscribe" and is at most 40 characters; or it holds "stop
-- texting", "stop sending" or "no more texts" ("End of Jan suits for an appraisal" is not a stop; "pls stop" is). It stops the number
-- for good (text_stop_number: every request with it, now and later), off switch or not. A stop that holds anything more than the bare
-- word, and any other reply, hands the door what Tim's one email needs (tell_tim, with his email, the words and who has that number;
-- matched says the stop was done).
create function public.report_texts_reply(p_reply text, p_from text, p_words text, p_message text default null, p_ref text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare g public.text_log; o public.text_log; fr text; w text := left(coalesce(p_words, ''), 1600); lid uuid; stop_ boolean; bare boolean; n int := 0; nums text[];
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
  return jsonb_build_object('ok', true, 'stop', stop_, 'matched', stop_ and cardinality(nums) > 0, 'by_number', via_, 'stopped', n, 'tell_tim', true, 'log_id', lid,
    'tim_email', (select nullif(x.email, '') from public.site_profile x where x.id), 'from', coalesce(fr, ''), 'words', w,
    'who', (select coalesce(jsonb_agg(jsonb_build_object('name', s.first_name || ' ' || s.last_name, 'lead_id', s.lead_id) order by s.created_at), '[]'::jsonb)
              from public.report_signups s where exists (select 1 from public.report_texts r where r.signup_id = s.id
                and (r.mobile_e164 = fr or (o.ref_kind = 'report_texts' and r.id = o.ref_id)))));
end $$;

-- the door's mark once Tim's email about a reply has gone (so a reply read again after his email failed is told again, and only then)
create function public.report_texts_reply_told(p_id uuid) returns void language sql security definer set search_path = public as $$
  update public.text_log set error = case when error like '%; Tim to be told' then replace(error, '; Tim to be told', '; Tim told by email') else 'Tim told by email' end
   where id = p_id and status = 'reply' and (error is null or error like '%; Tim to be told')
$$;

-- the cron jobs' secret (made below by the database; never in the repository), for the door to check their header
insert into public.app_secrets (name, value)
  values ('report_texts_cron', replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
  on conflict (name) do nothing;
create function public.report_texts_secret() returns text language sql stable security definer set search_path = public as $$
  select value from public.app_secrets where name = 'report_texts_cron'
$$;

-- the shared sender's log (fn/texts.ts): a row for a text sent from elsewhere, and the answer for any row. A report text that went
-- moves its request on (seen_to, last_text_at); one that failed lets go of its library mark, so the next run tries again. (review) A
-- number that asked us to stop is refused here too (the sender sends nothing without its row). p_unknown: no answer from MessageMedia
-- in time (a timeout): the row says unknown, never failed, so nothing sends it again by itself; a report text's request moves on as if
-- it went. (third review) Nothing is queued while texts are held; a failed call text lets go of the words kept with its call. (fifth
-- review) Nothing is queued while texting is switched off (texts_on false) either.
create function public.text_log_queue(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare lid uuid;
begin
  if public.text_stopped(p->>'to') then raise exception 'That number has asked us to stop texting it'; end if;
  -- (fifth review) no text of any kind while texting is switched off (a STOP never sends, so it never comes here)
  if not coalesce((select texts_on from public.offer_settings limit 1), false) then raise exception 'Texts are switched off'; end if;
  if public.report_texts_held() then raise exception 'Texts are paused: replies to texts may be missed'; end if;   -- (third review) no text of any kind while held
  insert into public.text_log (to_norm, body, purpose, ref_kind, ref_id) values (p->>'to', p->>'body', p->>'purpose', nullif(p->>'ref_kind', ''), nullif(p->>'ref_id', '')::uuid)
  returning id into lid;
  return lid;
end $$;
create function public.text_log_result(p_id uuid, p_provider text, p_error text, p_unknown boolean default false) returns void language plpgsql security definer set search_path = public as $$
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
  if g.id is not null and g.ref_kind = 'report_texts' then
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
end $$;

-- (review) Tim's "Stop texts to this number" on the lead's texts: the number of that sign-up's request stopped for good, from every
-- sign-up (text_stop_number, noted in the texts log with who tapped it). (second review) Every number of the sign-up: its sold request's
-- and its call's, when they differ. Only Tim (is_agent). Lifted only by a database note (see text_stopped).
create function public.agent_report_text_stop(p_signup uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare v text; n int := 0; k int := 0;
begin
  if not public.is_agent() then raise exception 'Agent only'; end if;
  if not exists (select 1 from public.report_texts where signup_id = p_signup) then raise exception 'No texts for them to stop'; end if;
  for v in select distinct mobile_e164 from public.report_texts where signup_id = p_signup loop
    if not public.text_stopped(v) then
      n := n + public.text_stop_number(v, 'tim', 'Tim stopped texts to this number on the lead (' || left(coalesce(auth.jwt()->>'email', 'agent'), 254) || ')');
      k := k + 1;
    end if;
  end loop;
  if k = 0 then return jsonb_build_object('ok', true, 'again', true, 'stopped', 0); end if;
  return jsonb_build_object('ok', true, 'stopped', n);
end $$;

-- ═══════════════ replaced from their live bodies (lines marked 071) ═══════════════
-- report_public_signup (068): the 2-letter rule, and the mobile optional
create or replace function public.report_public_signup(p jsonb, p_net text, p_spam boolean default false, p_wide text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare n text := public.offer_net(p_net); fn text; ln text; em text; mo text; mn text; ml text; vi text; tg text; wants boolean; age interval;
  nw text := case when coalesce(btrim(p_wide), '') <> '' then public.offer_net('wide:' || p_wide) end;   -- an IPv6 caller's /48 (the door gives it), else none
  s public.report_signups; nid uuid; mailn text;
begin
  if jsonb_typeof(p) is distinct from 'object' then raise exception 'Please fill in the form'; end if;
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
  age := public.report_stamp_age(p->>'stamp');
  if coalesce(p_spam, false) or age is null or age < interval '3 seconds' or age > interval '1 day' then
    perform public.report_hit('report_spam', n);
    if nw is not null then perform public.report_hit('report_wide', nw); end if;
    return jsonb_build_object('ok', true, 'send', false, 'reason', 'spam');
  end if;
  fn := public.report_name_clean(p->>'first_name'); ln := public.report_name_clean(p->>'last_name');   -- O’Neill typed on a phone is O'Neill
  em := lower(btrim(coalesce(p->>'email', ''))); mo := btrim(coalesce(p->>'mobile', ''));
  if fn = '' or ln = '' then raise exception 'Please add your first and last name'; end if;
  if length(fn) > 60 or length(ln) > 60 or fn !~ '^[[:alpha:]][[:alpha:] .''-]*$' or ln !~ '^[[:alpha:]][[:alpha:] .''-]*$' then raise exception 'Please check your name: letters only'; end if;
  -- 071: each name at least 2 letters (letters counted, not characters: "Jo", "Ng" and "O'Neill" pass; "J" and "J." do not)
  if length(regexp_replace(fn, '[^[:alpha:]]', '', 'g')) < 2 or length(regexp_replace(ln, '[^[:alpha:]]', '', 'g')) < 2 then raise exception 'Please write your first and last name in full'; end if;   -- 071
  -- one strict shape, as the table's check, the door and the page ("a@b.co," or "a@b.co;x.y" would be more than one address to the sender)
  if length(em) > 254 or em !~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,}$' then raise exception 'Please check your email address'; end if;
  mn := case when mo = '' then null else public.crm_norm_value('mobile', mo) end;   -- 071: the form no longer asks for a mobile (an old page may still send one)
  -- a NZ mobile (02...), or one from overseas: + and the country code (+61 ..., +44 ...): its shape only
  if mo <> '' and (length(mo) > 20 or mn !~ '^(02[0-9]{7,9}|\+[1-9][0-9]{7,14})$') then raise exception 'Please check your mobile number (for example 021 123 4567, or + and the country code from overseas)'; end if;   -- 071: only when one is sent
  mo := nullif(mo, '');   -- 071
  ml := nullif(coalesce(p->>'mainly', ''), '');
  if ml is not null and ml not in ('buying', 'selling', 'curious') then ml := null; end if;
  vi := case when p->>'via' = 'print' then 'print' else 'online' end;
  tg := lower(coalesce(p->>'tag', '')); if tg !~ '^[a-z0-9-]{0,30}$' then tg := ''; end if;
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
end $$;

-- report_public_report (068): its answer also carries the card's state (texts)
create or replace function public.report_public_report(p_token text, p_net text) returns jsonb language plpgsql security definer set search_path = public as $$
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
    'more', jsonb_build_object('address', s.address <> '', 'timing', s.timing, 'call', s.call_asked_at is not null, 'consent', s.consent, 'wants', s.wants_update, 'off', s.lead_id is null),   -- 071: a comma, not the end
    'texts', public.report_texts_state(s.id));   -- 071: the card "Know the moment a home sells near you"
end $$;

-- agent_report_signups (069): each sign-up also carries its texts, for Tim's lead page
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
      || jsonb_build_object('texts', (select case when t.id is not null or c.id is not null then jsonb_build_object('suburb', t.suburb, 'status', t.status, 'mobile', t.mobile,   -- 071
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

-- ═══════════════ the cron jobs (as 052 and 056: the secret is read at run time, never written here) ═══════════════
-- 21:00 UTC is 10am in Dunedin in summer and 9am in winter. The daily run posts only once there is a request; the replies job every
-- 15 minutes once a text has gone, or (fourth review) while texting is switched on (texts_on), so a fresh switch-on reads the replies
-- once (a clean read) before any text goes.
select cron.unschedule(jobid) from cron.job where jobname in ('report-texts-daily', 'report-texts-replies');
select cron.schedule('report-texts-daily', '0 21 * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_run'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 120000)
  where exists (select 1 from public.report_texts)$cron$);
select cron.schedule('report-texts-replies', '*/15 * * * *', $cron$select net.http_post(
  url := 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/sales-report',
  body := jsonb_build_object('action', 'texts_replies'),
  headers := jsonb_build_object('content-type', 'application/json', 'apikey', 'sb_publishable_luFnpeEPhaXWotpQiwVcVw_Yhkii6-1', 'x-texts-secret', public.report_texts_secret()),
  timeout_milliseconds := 60000)
  where exists (select 1 from public.text_log where status in ('sent', 'unknown')) or coalesce((select texts_on from public.offer_settings limit 1), false)$cron$);
  -- (second review) a text that timed out may have gone too; (fourth review) or texting is on: its first clean read lifts a fresh switch-on's hold

-- ═══════════════ privileges ═══════════════
revoke all on function public.report_text_e164(text), public.report_text_gsm(text), public.report_text_code(), public.report_text_link(text), public.report_texts_ask(),
  public.report_text_entries(jsonb), public.report_text_subs(text), public.report_text_sold(text, jsonb, text, boolean),
  public.report_text_queue(uuid, text, text, text, text, timestamptz), public.report_text_cap(), public.report_texts_state(uuid), public.report_text_proven(uuid),
  public.text_stopped(text), public.text_stop_number(text, text, text), public.report_signups_names_full(),
  public.report_texts_held(), public.report_text_proven_by(uuid, text),   -- (third review)
  public.report_texts_hold(), public.report_texts_stale_tell(), public.report_text_stop_words(text)   -- (fourth review)
  from public, anon, authenticated;
revoke all on function public.report_public_texts(text, text, jsonb), public.report_public_text_open(text, text), public.report_texts_run(),
  public.report_texts_reply(text, text, text, text, text), public.report_texts_reply_told(uuid), public.report_texts_secret(), public.text_log_queue(jsonb), public.text_log_result(uuid, text, text, boolean),
  public.report_texts_replies_state(text)   -- (third review)
  from public, anon, authenticated;
grant execute on function public.report_public_texts(text, text, jsonb), public.report_public_text_open(text, text), public.report_texts_run(),
  public.report_texts_reply(text, text, text, text, text), public.report_texts_reply_told(uuid), public.report_texts_secret(), public.text_log_queue(jsonb), public.text_log_result(uuid, text, text, boolean),
  public.report_texts_replies_state(text)   -- (third review)
  to service_role;
revoke all on function public.agent_report_text_stop(uuid) from public, anon;
grant execute on function public.agent_report_text_stop(uuid) to authenticated;
